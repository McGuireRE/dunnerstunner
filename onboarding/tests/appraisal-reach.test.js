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
const one = t => { const h = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: [{ type: 'para', text: t }], fields: {} }, {}).replace(/<section class="apv-next[\s\S]*?<\/section>/, '').replace(/<div class="apv-page[^>]*data-page="3"[\s\S]*$/, ''); return (/<p>([\s\S]*?)<\/p>/.exec(h) || [])[1] || ''; };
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
// sentence edges, every way off: only the sentence holding the token goes; no stubs; empty lines and paragraphs vanish
A.brand.site = site(false, false, false);
const pp = t => A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: [{ type: 'para', text: t }], fields: {} }, {}).replace(/<p class="apv-kick[^>]*>[^<]*<\/p>/g, '').replace(/<section class="apv-next[\s\S]*?<\/section>/, '').replace(/<div class="apv-page[^>]*data-page="3"[\s\S]*$/, '');
const EDGE = [['Homes here sell above $1.2m, so {{reach}}.', ''], ['See www.mcguire.co.nz or {{reach}}.', ''], ['See [my site](https://example.nz) or {{reach}}.', ''], ['Price: $1,200,000.00 or {{reach}}', ''],
  ['For anything, e.g. the chattels, {{reach}}.', ''], ['Thanks. For help e.g. {{reach}}. Bye.', 'Thanks. Bye.'], ['Line one\nAny questions {{reach}}.', 'Line one'], ['Line one.\nAny questions {{reach}}.\nLine three.', 'Line one.\nLine three.'],
  ['I sold 3 Main St. last year. Questions, {{reach}}.', 'I sold 3 Main St. last year.'], ['Sold above $1.2m. Questions, {{reach}}.', 'Sold above $1.2m.'], ['**Questions?** {{reach}}.', '**Questions?**']];
for (const [t, want] of EDGE) { const h = pp(t), m = /<p>([\s\S]*?)<\/p>/.exec(h), got = m ? m[1].replace(/<\/?strong>/g, '**') : ''; expect(got === want, 'edge ' + JSON.stringify(t) + ' gave ' + JSON.stringify(got)); expect(!/\bso \.|or $|e\.g\. ?$/.test(got), 'no stub left: ' + JSON.stringify(got)); }
// the same in the other fields: a line break is a boundary in the ad; price wording, heard, buyers text and tags
const sx = { v: 1, method: 'deadline', plan: 'x', campaign: { kind: 'standard' }, suburb: 'X', preparedFor: 'R', note: 'Note at $1.2m, so {{reach}}.', priceWording: 'How buyers set the price. At $1.2m, {{reach}}.', methodText: 'M.', suburbLink: 'S.',
  heard: { lines: [{ text: 'Over $1.2m so {{reach}}', ticked: true }, { text: 'Kept. Ring {{reach}}.', ticked: true }] }, home: { on: true, ad: { title: 'Sunny', body: 'Over $1.2m. Call {{reach}}.\n\nSecond line\nCall {{reach}}', ticked: true }, details: [['Bedrooms', '3']] },
  buyers: { text: 'Families at $1.2m so {{reach}}.\n\nKept here.', tags: ['T {{reach}}', 'Real'], ticked: true }, reviews: { on: false }, tabs: {} };
const WX = A.writeStandard(sx, [{ key: 'A', option: 'Home', low: 1, high: 2 }], { address: '1 X', preparedOn: '2026-11-28', cat: { PACKAGES: {}, ITEMS: {}, CATALOGUE: [] } });
const hx = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: WX.sections, fields: WX.fields }, {});
expect(!/so \.|, \.|Call\s*<|Call\.|Ring\./.test(hx.replace(/<[^>]+>/g, '|')) && !/\{\{reach\}\}/.test(hx), 'no stubs in the note, price wording, heard, ad, buyers text and tags');
expect(/Second line/.test(hx) && /Over \$1\.2m\./.test(hx) && /Kept\./.test(hx) && /Kept here\./.test(hx) && />Real</.test(hx), 'the other sentences, lines and tags stay');
// "$" patterns in a phone or email are literal words
for (const [ph, em] of [['027 $` 1', 'a$&b@x.test'], ['027 $\' 1', "a$'b@x.test"], ['027 $1 1', 'a$$b@x.test']]) {
  A.brand.site = { name: 'Tim', phone: ph, email: em, channels: [{ key: 'call', on: true }, { key: 'text', on: false }, { key: 'email', on: true }] };
  const a = pp('Before {{reach}} after.'); expect(a.includes('call me on ' + ph + ' after.'), 'phone with $ patterns stays as typed: ' + a);
  A.brand.site = { name: 'Tim', phone: ph, email: em, channels: [{ key: 'call', on: false }, { key: 'text', on: false }, { key: 'email', on: true }] };
  const b = pp('Before {{reach}} after.'); expect(b.includes('email me at ' + em.replace(/&/g, '&amp;') + ' after.'), 'email with $ patterns stays as typed: ' + b);
}
A.brand.site = site(true, true, true);
// a heading or name with the token is refused, with the plain message
const MSG = 'Your contact line ({{reach}}) can go in your note and other paragraphs, but not in a heading or name.';
out.refuse = { part: A.checkSetup(Object.assign({}, setup, { campaign: { kind: 'standard' } }), [{ key: 'A', option: 'Home {{reach}}', low: 1, high: 2 }]), preparedFor: A.checkSetup(Object.assign({}, setup, { preparedFor: 'Robin {{reach}}' }), ranges),
  adTitle: A.checkSections(Object.assign({}, setup, { home: { ad: { title: 'Sunny {{reach}}', body: '', ticked: true } } })), note: A.checkSetup(setup, ranges), sections: A.checkSections(setup) };
expect(out.refuse.part === MSG && out.refuse.preparedFor === MSG && out.refuse.note === '' && /^The mockup advertisement holds your contact line \(\{\{reach\}\}\)\. The advertisement doesn't say how to reach you\. End with a call to action instead, such as "Contact Tim, today\." Change it or take it out, then save\.$/.test(out.refuse.adTitle) && out.refuse.sections === out.refuse.adTitle, 'a heading or name with {{reach}} is refused plainly, and the advertisement (title or wording) refuses it too (16 Dec); paragraphs, lines and tags take it: ' + JSON.stringify(out.refuse));
// short forms at a real sentence end (Tim's rule, 29 November 2026), every way off
A.brand.site = site(false, false, false);
const SHORT = [['Call Dr. Smith or {{reach}}.', ''], ['Call Mrs. Jones, Ms. Lee or {{reach}}.', ''], ['Chattels, curtains etc. Any questions, {{reach}}.', 'Chattels, curtains etc.'], ['No. Call {{reach}}.', 'No.'],
  ['See No. 5 Main Rd or {{reach}}.', ''], ['Walk up Mt. Cargill or {{reach}}.', ''],
  // known: "St." and "Mt." never end a sentence, so a real end there takes the next sentence too; the set-up check below stops it for a vendor
  ['I live on Main St. Any questions, {{reach}}.', '']];
for (const [t, want] of SHORT) { const m = /<p>([\s\S]*?)<\/p>/.exec(pp(t)), got = m ? m[1] : ''; expect(got === want, 'short form ' + JSON.stringify(t) + ' gave ' + JSON.stringify(got)); expect(!/\b(Dr|Mrs|Ms|or|Call)\.?$/.test(got), 'no stub: ' + JSON.stringify(got)); }
// the guard: every way off and {{reach}} in Tim's wording is refused on the set-up, the sections and for a send; with one way on it is not
const OFF = 'Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
const base = Object.assign({}, setup, { note: 'Thank you.', priceWording: '', methodText: '', suburbLink: '', heard: { lines: [] }, home: { on: true, ad: { title: '', body: '', ticked: false }, details: [] }, buyers: { text: '', tags: [], ticked: false } });
const gOff = { note: A.checkSetup(Object.assign({}, base, { note: null }), ranges), price: A.checkSetup(Object.assign({}, base, { priceWording: 'Words. {{reach}}' }), ranges), sectionsHeard: A.checkSections(Object.assign({}, base, { heard: { lines: [{ text: 'Hi {{reach}}', ticked: true }] } })),
  sectionsBuyers: A.checkSections(Object.assign({}, base, { buyers: { text: 'x', tags: ['{{reach}}'], ticked: false } })), send: A.reachOffProblem(Object.assign({}, base, { note: 'Hi {{reach}}' })), clean: A.checkSetup(base, ranges), cleanSec: A.checkSections(base) };
expect(gOff.note === OFF && gOff.price === OFF && gOff.sectionsHeard === OFF && gOff.sectionsBuyers === OFF && gOff.send === OFF, 'every way off with {{reach}} in the wording (the default note too) is refused plainly: ' + JSON.stringify(gOff));
expect(gOff.clean === '' && gOff.cleanSec === '', 'no token, no refusal: ' + JSON.stringify([gOff.clean, gOff.cleanSec]));
for (const [c, t, e] of [[true, false, false], [false, true, false], [false, false, true]]) { A.brand.site = site(c, t, e); expect(A.checkSetup(Object.assign({}, base, { note: null }), ranges) === '' && A.checkSections(Object.assign({}, base, { heard: { lines: [{ text: 'Hi {{reach}}', ticked: true }] } })) === '' && A.reachOffProblem({ note: '{{reach}}' }) === '', 'with one way on the token is allowed (' + [c, t, e] + ')'); }
// a profile that has not loaded is not "all off"
A.brand.site = {}; expect(A.checkSetup(Object.assign({}, base, { note: null }), ranges) === '', 'no profile loaded: no refusal');
// Tim's own page still renders safely with the token and every way off (the drop is the backstop)
A.brand.site = site(false, false, false);
const hOff = A.render({ setup: { v: 1 }, title: 'T', status: 'draft', sections: A.writeStandard(Object.assign({}, base, { note: null }), ranges, { address: 'RB 1', preparedOn: '2026-11-28', cat: { PACKAGES: {}, ITEMS: {}, CATALOGUE: [] } }).sections, fields: {} }, {});
expect(!/\{\{reach\}\}/.test(hOff) && !hOff.includes(PHONE) && /Thank you for having me/.test(hOff), 'the default note still draws safely with every way off');
console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));

