// Buyer development, the parts that need no page (onboarding/src/buyers-core.js and the appraisal's "ideal buyers" section), in Node with
// invented data only. Covers: the story word for word; words that say who a home suits, or promise a result, are flagged and nothing else
// is; the headline's hint; the record kept on this device (a send in the air, a lost reply, typing meanwhile, a stale answer kept or let
// go, two devices beginning the first card); what an appraisal and an agreement may carry, and that nothing private is ever in it; the
// section drawn from the plan; and every appraisal without a plan written, checked and drawn byte for byte as the core on main did
// (cb072b7). With BD_WHOLE=1 whole pages are compared too, at every sealed look (right for as long as nothing else in that core moves).
const fs = require('fs'), path = require('path'), vm = require('vm'), { execFileSync } = require('child_process');
const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); }, J = JSON.stringify;
const ROOT = path.join(__dirname, '..', '..'), SRC = path.join(__dirname, '..', 'src');
const B = require(path.join(SRC, 'buyers-core.js'));

// ── 1. the words Tim approved, as the plan has them ──
const plan = fs.readFileSync(path.join(__dirname, '..', 'BUYER-DEVELOPMENT-PLAN.md'), 'utf8').replace(/\s*\n>?\s*/g, ' ').replace(/[\u2018\u2019]/g, "'");
[['story', B.STORY], ['line under it', B.STORY_NOTE], ['question', B.ASK], ['help line', B.ASK_HELP], ['guide', B.GUIDE]].forEach(([n, t]) => expect(plan.includes(t), 'the ' + n + ' is the plan\'s, word for word: ' + t.slice(0, 80)));

// ── 2. what gets flagged, and what does not ──
[['Perfect for young families', 'age,family status'], ['Ideal for retirees', 'age'], ['Suits a professional couple', ''], ['Great for couples', 'family status'], ['Popular with Chinese buyers', 'ethnicity'], ['Close to church for Christian buyers', 'religion'],
  ['Not suitable for disabled buyers', 'disability'], ['Guaranteed to sell in a week', 'promise'], ['It will fetch top dollar', 'promise']].forEach(([t, want]) => { const got = B.flags(t).map(f => f.kind).join(); if (want) expect(got === want, 'flagged: "' + t + '" as ' + want + ', got ' + got); });
['To have space for the big jobs', 'A sunny family room off the kitchen', 'A family bathroom and a second living area', 'Someone who restores old trucks and wants the bench space', 'A builder, a mechanic or a potter', 'An old villa with a mature garden', ''].forEach(t => expect(!B.flags(t).length, 'not flagged: "' + t + '": ' + J(B.flags(t))));
expect(B.headlineHint('To have space for the big jobs') === '' && /start with "To"/.test(B.headlineHint('Space for the big jobs')) && /5 to 7 words \(this is 3\)/.test(B.headlineHint('To have space')) && B.headlineHint('') === '', 'the headline\'s hint');

// ── 3. the record kept on this device ──
let n = 0; const nid = () => 's' + (++n);
const srv = v => ({ version: v, plan: { summary: 'S' + v, vision: 'V', agreed_at: '2026-12-01T00:00:00Z', private_note: '' }, buyers: [{ id: 'a', kind: 'ai', name: 'A', chosen: true, position: 1, uses: [] }], words: [{ person: null, text: 'Theirs' }] });
let r = B.read(B.recNew('p'), srv(3)); expect(r.base === 3 && !B.pending(r) && B.doc(r).plan.summary === 'S3', 'read: the newest is the base');
B.setPlan(r, 'summary', 'mine'); B.setBuyer(r, 'a', { who: 'typed' }); expect(B.pending(r) && B.doc(r).plan.summary === 'mine' && B.doc(r).buyers[0].who === 'typed' && B.doc(r).buyers[0].name === 'A', 'typed words lie over the database\'s copy');
let s = B.nextSend(r, nid); B.setPlan(r, 'summary', 'mine again');
expect(B.nextSend(r, nid) === s && s.id === 's1' && B.sendArgs(r, s).p_version === 3, 'the send in the air is sent again whole under its own id, so a lost reply counts once'); expect(B.doc(r).plan.summary === 'mine again', 'typing meanwhile shows');
r = JSON.parse(J(r)); s = r.send;   // the page reloaded
B.sent(r, 'other', { ok: true, version: 99 }); expect(r.send && r.base === 3, 'an answer for another send changes nothing');
B.sent(r, 's1', { ok: true, version: 4, plan: Object.assign(srv(4).plan, { summary: 'mine' }), buyers: srv(4).buyers }); expect(!r.send && r.base === 4 && B.pending(r) && B.doc(r).plan.summary === 'mine again', 'saved: what was typed meanwhile still waits');
s = B.nextSend(r, nid); B.sent(r, s.id, { ok: false, stale: true, version: 7, plan: srv(7).plan, buyers: srv(7).buyers });
expect(r.stale && r.stale.version === 7 && !r.send && B.doc(r).plan.summary === 'mine again', 'stale: nothing typed is lost, and it asks');
const r2 = JSON.parse(J(r)); B.keepMine(r); expect(r.base === 7 && !r.stale && B.doc(r).plan.summary === 'mine again' && B.pending(r), 'keep mine goes over the newest'); B.takeTheirs(r2); expect(r2.base === 7 && B.doc(r2).plan.summary === 'S7' && !B.pending(r2), 'use theirs lets it go');
r = B.recNew('p'); r.mirror = 'm-here'; B.read(r, { version: 0, plan: null, buyers: [], words: [] }); expect(B.doc(r).buyers.map(b => b.id + b.kind).join() === 'm-heremirror' && !B.pending(r), 'the first card is there before anything is saved');
B.setBuyer(r, 'm-here', { name: 'The maker' }); r.stale = { version: 2, plan: srv(2).plan, buyers: [{ id: 'm-there', kind: 'mirror', name: 'X', uses: [], position: 0 }] }; B.keepMine(r); s = B.nextSend(r, nid);
expect(J(Object.keys(s.buyers)) === '["m-there"]' && !s.buyers['m-there'].kind && B.doc(r).buyers.filter(b => b.kind === 'mirror').length === 1 && B.doc(r).buyers[0].name === 'The maker', 'both devices began the first card: one card, his words on it: ' + J(s.buyers));
r = B.read(B.recNew('p'), srv(3)); expect(B.agreed(B.doc(r)), 'agreed'); B.setPlan(r, 'vision', 'Another line'); expect(!B.agreed(B.doc(r)) && r.plan.agreed === '', 'another line is never the one that was agreed'); B.setAgreed(r, true); expect(B.agreed(B.doc(r)) && r.plan.agreed === 'Another line', 'agreed again, by its own words');
B.setWords(r, '', 'Mine'); B.wordsSent(r, '', 'Mine', { ok: false, text: 'Someone else\'s' }); expect(r.words[''].other === 'Someone else\'s' && B.doc(r).words[0].text === 'Mine', 'their words changed elsewhere: both are kept to choose from'); B.wordsPick(r, '', true); expect(r.words[''].was === 'Someone else\'s' && r.words[''].other === undefined, 'mine: sent over the one just seen');
expect(B.pending(B.recNew('p')) === false, 'an empty record has nothing to send');

// ── 4. what an appraisal and an agreement may carry ──
const P = 'TIM-ONLY-', D = { version: 9, words: [{ person: null, text: 'A joiner who never had enough bench space.' }], buyers: [
  { id: 'm', kind: 'mirror', name: '', who: '', why: P + 'why0', uses: [{ space: 'Garage', use: 'A bench along the back wall.' }, { space: 'Kitchen', use: ' ' }], chosen: true, position: 0, premium: 2, premium_why: P + 'premium0', note: P + 'note0' },
  { id: 'a', kind: 'ai', name: 'The weekend gardener', who: 'Beds in the sun.', why: P + 'why1', uses: [], chosen: true, position: 1, premium: 1, premium_why: P + 'premium1', note: P + 'note1' },
  { id: 'b', kind: 'tim', name: P + 'unchosen', who: P + 'unchosen', uses: [], chosen: false, position: 2 }],
  plan: { summary: 'A home for people who make things.', headline: P + 'headline', ad_line: P + 'adline', vision: 'To find the person who will use that garage every day.', agreed_at: '2026-12-01T01:00:00Z', shots: [P + 'shot'], tips: [P + 'tip'], targets: [P + 'target'], spaces: ['Garage'], private_note: P + 'private' } };
const copy = B.copyOf(D), s8 = B.schedule8(D);
expect(!(J(copy) + J(s8)).includes(P), 'nothing private, no premium order or reason, no targeting and no unchosen buyer is in either copy: ' + J(s8));
expect(copy.people.map(p => p.name).join() === 'Someone like you,The weekend gardener' && copy.people[0].who === D.words[0].text && copy.people[0].uses.length === 1, 'the chosen, in the order of the cards (never who would pay more), the first in their own words');
expect(J(Object.keys(s8).sort()) === '["agreed_at","buyers","summary","vision"]' && J(Object.keys(s8.buyers[0]).sort()) === '["name","uses","who"]', 'the schedule\'s shape'); expect(B.copyOf(null) === null && B.schedule8({ buyers: [], plan: {}, words: [] }) === null && !B.has8({}) && !B.has8([]) && B.has8(s8), 'nothing to say is no copy at all');
expect(B.same({ a: 1, b: [{ x: 1, y: 2 }] }, { b: [{ y: 2, x: 1 }], a: 1 }) && !B.same([1, 2], [2, 1]) && B.same(null, undefined), 'the same plan, whatever order the database keeps its keys in');
const h8 = B.schedule8HTML(Object.assign({}, s8, { summary: '<b>x</b>' }), { esc: t => String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;') }); expect(h8.includes('&lt;b>x') && h8.includes(B.GUIDE) && !/<b>x/.test(h8) && B.schedule8HTML({}, {}) === '', 'the schedule on the screens: its words are text, with the guide line');

// ── 5. the appraisal's section from the plan ──
const load = src => { const win = {}, ctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set }); vm.runInContext(fs.readFileSync(path.join(SRC, 'market-core.js'), 'utf8'), ctx); vm.runInContext(src, ctx); return win.APPR; };
const NEW = load(fs.readFileSync(path.join(SRC, 'appraisal-core.js'), 'utf8')), OLD = load(execFileSync('git', ['-C', ROOT, 'show', 'cb072b7:onboarding/src/appraisal-core.js'], { encoding: 'utf8', maxBuffer: 1 << 26 }));
const cat = { PACKAGES: { digital: { name: 'Digital', price: 1500, tagline: 'Online first.', items: { TM: 1 } }, premium: { name: 'Premium', price: 3000, tagline: 'More reach.', items: { TM: 1 } } }, ITEMS: {}, CATALOGUE: [{ items: [{ name: 'Professional photos' }] }] };
const ranges = [{ key: 'A', option: 'Your home', low: 510000, high: 560000 }], ctx = { address: 'RB 8 Maker Street, Rbvale', preparedOn: '2026-12-22', cat };
const SET = { v: 1, suburb: 'Rbvale', note: 'Thanks for having me.', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, home: { on: true, photos: [], details: [['Rooms', '3 bedrooms']], ad: { title: 'To wake up to the sun', body: 'Sun all day.', ticked: true } }, reviews: { on: true } };
const S = b => Object.assign({}, SET, b === undefined ? {} : { buyers: b });
const rec = (C, s, look) => { const w = C.writeStandard(s, ranges, ctx); return Object.assign({ title: w.title, address: ctx.address, prepared_on: ctx.preparedOn, setup: s, fields: w.fields, sections: w.sections }, look ? { look } : {}); };
const box = h => (/<section class="apv-buyers[\s\S]*?<\/section>/.exec(h) || [''])[0];
const TEXT = { text: 'People who garden.\n\nAnd people who build.', tags: ['Gardeners', 'Makers'], ticked: true };
let h = box(NEW.render(rec(NEW, S({ plan: true, ticked: true, copy, text: 'OLD-TEXT', tags: ['OLD-TAG'] })), {}));
expect(['apv-bdev', 'Someone like you', 'The weekend gardener', '<dt>Garage</dt><dd>A bench along the back wall.</dd>', 'A home for people who make things.', 'Our shared vision', 'To find the person'].every(t => h.includes(t)) && !/OLD-T|TIM-ONLY/.test(h), 'the section from the plan: ' + h.slice(0, 500));
expect(!box(NEW.render(rec(NEW, S({ plan: true, ticked: false, copy })), {})) && !box(NEW.render(rec(NEW, S({ plan: true, ticked: true, copy: null })), {})), 'not ticked, or nothing in it: no section');
expect(NEW.planPreview(copy).includes('The weekend gardener'), 'the preview is the same section');
const bad = JSON.parse(J(copy)); bad.people[1].uses = [{ space: 'Garden', use: 'Sold as is, no fees.' }]; expect(/The weekend gardener/.test(NEW.checkSections(S({ plan: true, ticked: true, copy: bad }))), 'the wording guard reads the plan\'s lines too: ' + NEW.checkSections(S({ plan: true, ticked: true, copy: bad })));
expect(!NEW.checkSections(S({ plan: true, ticked: true, copy, text: 'Sold as is, no fees.' })), 'the old text kept beside a plan is not checked while it isn\'t used');

// ── 6. every appraisal without a plan: written, checked and drawn as before ──
const looks = [0].concat(Array.from({ length: NEW.LOOK || 12 }, (_, i) => i + 1)); let same = 0;
[undefined, {}, TEXT, Object.assign({}, TEXT, { ticked: false }), { text: '', tags: ['One tag'], ticked: true }, { text: 'Only words.', tags: [], ticked: true }, { text: 'Sold as is, no fees.', tags: ['no fees'], ticked: true }, { text: '{{reach}} people', tags: [], ticked: true }].forEach((b, i) => {
  const a = rec(NEW, S(b)), o = rec(OLD, S(b)), sec = x => J(x.sections.filter(y => y.type === 'buyers'));
  expect(sec(a) === sec(o), 'written as before: case ' + i); expect(NEW.checkSections(S(b)) === OLD.checkSections(S(b)), 'checked as before: case ' + i);
  looks.forEach(L => { const x = Object.assign({}, o, L ? { look: L } : {}); same++; expect(box(NEW.render(x, {})) === box(OLD.render(x, {})), `drawn byte for byte as before: case ${i}, look ${L}`);
    if (process.env.BD_WHOLE) { expect(J(a) === J(o), 'the whole record: case ' + i); expect(NEW.render(x, {}) === OLD.render(x, {}), `the whole page byte for byte: case ${i}, look ${L}`); } });
});
expect(box(OLD.render(rec(OLD, S(TEXT)), {})).includes('Gardeners') && box(NEW.render(rec(NEW, S(TEXT)), {})) !== h, 'and there was something to compare');
out.compared = same; out.whole = !!process.env.BD_WHOLE;
console.log(J({ out, errs }, null, 1));
