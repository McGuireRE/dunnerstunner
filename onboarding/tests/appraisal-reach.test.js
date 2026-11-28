// {{reach}}, the token for how to reach Tim, run in Node with invented data only (the review of 89ee906). Covers: the token in every
// field Tim can type, written and drawn with every combination of the Call, Text and Email switches: it never shows as typed, and the
// phone never shows with Call and Text off (nor the email with Email off). The drawn page holds the print-only parts too, so this is the
// screen and the paper alike. With every way off only the sentence holding the token goes; the rest of the paragraph stays. A heading
// or name with the token is refused with a plain message.
const fs = require('fs'), path = require('path'), vm = require('vm');
const errs = [], out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
const SRC = path.join(__dirname, '..', 'src');
const win = {}; const ctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
vm.runInContext(fs.readFileSync(path.join(SRC, 'market-core.js'), 'utf8'), ctx);
vm.runInContext(fs.readFileSync(path.join(SRC, 'appraisal-core.js'), 'utf8'), ctx);
const A = win.APPR;
const PHONE = '027 000 0000', EMAIL = 'rb-tim@example.test';
const site = (call, text, email) => ({ name: 'Tim Tester', phone: PHONE, email: EMAIL, channels: [{ key: 'call', on: call }, { key: 'text', on: text }, { key: 'email', on: email }, { key: 'form', on: true }] });
const T = ' Any questions, {{reach}}.';
// every field Tim can type, each with the token (the headings and names get it only in the drawn sections below, as the checks refuse it)
const setup = { v: 1, method: 'deadline', plan: 'x', campaign: { kind: 'standard' }, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Thank you for having me. I loved the garden.' + T + '\n\nSecond paragraph.' + T,
  priceWording: 'How buyers set the price. Words.' + T, methodText: 'A deadline sale.' + T, suburbLink: 'I know Rbvale well.' + T,
  heard: { lines: [{ text: 'A quiet street.' + T, ticked: true }, { text: '{{reach}}', ticked: true }] }, home: { ad: { title: 'Sunny', body: 'Light all day.' + T, ticked: true }, details: [['Bedrooms', '3']] },
  buyers: { text: 'Families.' + T, tags: ['Families', 'Call {{reach}}'], ticked: true }, reviews: { on: false }, tabs: {} };
const ranges = [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }];
const W = A.writeStandard(setup, ranges, { address: 'RB 1 Reach Road, Rbvale', preparedOn: '2026-11-28', cat: { PACKAGES: {}, ITEMS: {}, CATALOGUE: [] } });
// and every drawn string, headings and labels included, with the token added (as if a check had been skipped)
const SKIP = ['type', 'cls', 'stage', 'key', 'provider', 'id', 'hash', 'asset', 'kind', 'url'];
const deep = JSON.parse(JSON.stringify(W.sections, (k, v) => typeof v === 'string' && !SKIP.includes(k) && !/^https?:/.test(v) ? v + ' Z {{reach}}' : v));
out.combos = {};
for (const call of [true, false]) for (const text of [true, false]) for (const email of [true, false]) {
  A.brand.site = site(call, text, email);
  for (const [n, secs] of [['written', W.sections], ['every field', deep]]) {
    const h = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: secs, fields: W.fields }, {});
    const k = [call ? 'call' : '', text ? 'text' : '', email ? 'email' : ''].filter(Boolean).join('+') || 'none';
    const r = { literal: (h.match(/\{\{reach\}\}/g) || []).length, phone: h.includes(PHONE), email: h.includes(EMAIL) };
    out.combos[k + ' ' + n] = r;
    expect(r.literal === 0, k + ', ' + n + ': {{reach}} never shows as typed (' + r.literal + ')');
    expect(r.phone === (call || text), k + ', ' + n + ': the phone shows only while Call or Text is on (' + r.phone + ')');
    if (!call && !text) expect(r.email === email, k + ', ' + n + ': the email shows only while Email is on (' + r.email + ')');
    else expect(!r.email || email, k + ', ' + n + ': no email with Email off');
  }
}
// with every way off, only the sentence holding the token goes
A.brand.site = site(false, false, false);
const one = t => { const h = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: [{ type: 'para', text: t }], fields: {} }, {}); return (/<p>([\s\S]*?)<\/p>/.exec(h) || [])[1] || ''; };
out.drop = { mid: one('Thank you for having me. I loved the garden. Any questions, {{reach}}.'), first: one('Any questions, {{reach}}. See you soon.'), only: one('Any questions, {{reach}}.'), two: one('One. Ring me: {{reach}}! Two.') };
expect(out.drop.mid === 'Thank you for having me. I loved the garden.' && out.drop.first === 'See you soon.' && out.drop.only === '' && out.drop.two === 'One. Two.', 'every way off: only the sentence holding {{reach}} goes: ' + JSON.stringify(out.drop));
expect(!/<p><\/p>/.test(A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: [{ type: 'para', text: 'Any questions, {{reach}}.' }], fields: {} }, {})), 'a paragraph left with nothing is not drawn');
A.brand.site = site(true, false, false); out.callOnly = one('Thanks. Any questions, {{reach}}.');
A.brand.site = site(false, false, true); out.emailOnly = one('Thanks. Any questions, {{reach}}.');
expect(out.callOnly === 'Thanks. Any questions, call me on ' + PHONE + '.' && out.emailOnly === 'Thanks. Any questions, email me at ' + EMAIL + '.', 'the wording follows the switches: ' + JSON.stringify([out.callOnly, out.emailOnly]));
// a list item keeps its other sentences; one that is only the token is not drawn; hostile contact details stay escaped everywhere
A.brand.site = site(false, false, false);
const li = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: [{ type: 'list', items: ['Keep this. Ring me: {{reach}}.', '{{reach}}'] }], fields: {} }, {});
expect((li.match(/<li>/g) || []).length === 1 && /<li>Keep this\.<\/li>/.test(li), 'a list item keeps its other sentences and an empty one goes: ' + li);
A.brand.site = { name: 'Tim', phone: '027 <b>1</b> & 2', email: 'a<i>@x.test', channels: [{ key: 'call', on: true }, { key: 'text', on: true }, { key: 'email', on: true }] };
const hs = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: deep, fields: W.fields }, {});
expect(!/<b>1<\/b>/.test(hs) && !/<i>@x/.test(hs) && hs.includes('&lt;b&gt;1&lt;/b&gt;'), 'contact details with markup stay escaped wherever the token lands');
// a heading or name with the token is refused, with the plain message
const MSG = 'Your contact line ({{reach}}) can go in your note and other paragraphs, but not in a heading.';
out.refuse = { part: A.checkSetup(Object.assign({}, setup, { campaign: { kind: 'standard' } }), [{ key: 'A', option: 'Home {{reach}}', low: 1, high: 2 }]), preparedFor: A.checkSetup(Object.assign({}, setup, { preparedFor: 'Robin {{reach}}' }), ranges),
  adTitle: A.checkSections(Object.assign({}, setup, { home: { ad: { title: 'Sunny {{reach}}', body: '', ticked: true } } })), note: A.checkSetup(setup, ranges), sections: A.checkSections(setup) };
expect(out.refuse.part === MSG && out.refuse.preparedFor === MSG && out.refuse.adTitle === MSG && out.refuse.note === '' && out.refuse.sections === '', 'a heading or name with {{reach}} is refused plainly; paragraphs, lines and tags take it: ' + JSON.stringify(out.refuse));
console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
