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
// macrons, however they are typed; the words about people that are easily missed; and the trees, tiles and suburbs that are not about people
[['For Pākehā buyers.', 'ethnicity'], ['For Pa\u0304keha\u0304 buyers.', 'ethnicity'], ['A Māori couple', 'family status,ethnicity'], ['The young Chinese family', 'age,family status,ethnicity'], ['An Indian household', 'ethnicity'], ['Polynesian', 'ethnicity'], ['Room for the whānau', 'family status'], ['An Islamic community', 'religion'],
  ['Older downsizers', 'age'], ['To retire by the sea', 'age'], ['Ideal for the 60-plus', 'age'], ['Buyers in their sixties', 'age'], ['Space for little ones', 'family status'], ['A yard for toddlers', 'family status'], ['Wheelchair users', 'disability'], ['Locals only', 'who is kept out'], ['No foreigners', 'ethnicity,who is kept out']]
  .forEach(([t, want]) => expect(B.flags(t).map(f => f.kind).join() === want, 'flagged: "' + t + '" as ' + want + ', got ' + B.flags(t).map(f => f.kind).join()));
[['No Asians here', 'ethnicity'], ['Perfect for the over 55s', 'age'], ['Great for the 55 plus crowd', 'age'], ['Perfect for 65+', 'age'], ['Suits thirty-somethings', 'age'], ['Ideal for tamariki', 'family status'], ['Popular with gay buyers', 'sex or sexuality'], ['Perfect for ladies', 'sex or sexuality'], ['Europeans love it', 'ethnicity'], ['Perfect for couples of all ages', 'family status'], ['The 60 plus age group', 'age'], ['For the over 60\u2019s', 'age'], ['Aged 50 years and over', 'age']].forEach(([t, want]) => expect(B.flags(t).map(f => f.kind).join() === want, 'flagged: "' + t + '" as ' + want + ', got ' + B.flags(t).map(f => f.kind).join()));
['A roof aged 25 years', 'A family-sized kitchen', 'A couple more sheds', 'Young fruit trees', 'An Asian supermarket down the road', 'Near the retirement village', 'A child-safe fence', 'A couple of sheds', 'A family home with a view', 'A baby grand piano', '80 plus roses', 'Off-street 40+ fruit trees', '$80 plus GST', 'Next to the Catholic church', 'A parents\u2019 retreat', 'A Japanese soaking tub', 'A men\u2019s shed', 'On Young Street', 'Young trees along the fence', 'A bachelor pad over the garage', 'Zoned for the Christian school', 'To look over Maori Hill', 'A walk to the Chinese garden', 'European appliances', 'A garage of 60 plus square metres', 'An older villa', 'A Japanese maple', 'A 90+ m2 workshop'].forEach(t => expect(!B.flags(t).length, 'not flagged: "' + t + '": ' + J(B.flags(t))));
expect(B.cardFlags({ name: 'The young family', who: 'Young and keen.', uses: [{ space: 'Garden', use: 'Somewhere for a Muslim household to grow food.' }] }).map(f => f.kind).join() === 'age,family status,religion' && /appraisal and agreement/.test(B.peopleFlags('A young buyer')[0].text) && !B.cardFlags({ name: 'The hands-on maker', uses: [] }).length, 'a buyer\'s card is read all through, each kind named once');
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
// two devices on the same buyer and the same lists: put together line by line; only the very same thing is his over theirs, and it is named first
const U = (...l) => l.map(([space, use]) => ({ space, use })), M0 = { version: 5, words: [], plan: { summary: 'Old', vision: '', shots: ['One', 'Two'], tips: [], targets: [], spaces: ['Attic'], private_note: '' }, buyers: [{ id: 'a', kind: 'ai', name: 'A', who: 'w', why: 'y', note: '', chosen: true, position: 0, uses: U(['Lounge', 'Read'], ['Hall', 'Boots']) }, { id: 'b', kind: 'tim', name: 'B', who: 'bw', why: '', note: 'bn', chosen: true, position: 1, uses: U(['Lounge', 'Rest']) }] };
const clash = (mine, theirs) => { const x = B.read(B.recNew('p'), JSON.parse(J(M0))), t = JSON.parse(J(M0)); mine(x); t.version = 6; theirs(t); B.nextSend(x, nid); B.sent(x, x.send.id, { ok: false, stale: true, version: 6, plan: t.plan, buyers: t.buyers }); const c = B.mergeOf(x).clashes; B.keepMine(x); return { x, c, d: B.doc(x), send: B.nextSend(x, nid) ? B.sendArgs(x, x.send) : { p_plan: {}, p_buyers: [] } }; };
let q = clash(x => { B.setBuyer(x, 'a', { uses: U(['Lounge', 'Read'], ['Hall', 'Boots'], ['Garage', 'Fix']) }); B.setPlan(x, 'spaces', ['Attic', 'Loft']); B.setPlan(x, 'shots', ['Two', 'Mine']); }, t => { t.buyers[0].uses.push({ space: 'Kitchen', use: 'Bake' }); t.buyers[0].uses[0].use = 'Read late'; t.plan.spaces.push('Shed'); t.plan.shots.push('Theirs'); });
expect(J(q.d.buyers[0].uses) === J(U(['Lounge', 'Read late'], ['Hall', 'Boots'], ['Kitchen', 'Bake'], ['Garage', 'Fix'])) && q.d.plan.spaces.join() === 'Attic,Shed,Loft' && q.d.plan.shots.join() === 'Two,Theirs,Mine' && !q.c.length, 'what each device added is kept, what one took off goes, and nothing needs naming: ' + J([q.d.buyers[0].uses, q.d.plan.spaces, q.d.plan.shots, q.c]));
expect(q.send.p_version === 6 && q.send.p_buyers.length === 1 && q.send.p_buyers[0].uses.length === 4, 'and that is what is sent');
q = clash(x => { B.setBuyer(x, 'a', { who: 'mine', uses: U(['Lounge', 'Mine'], ['Hall', 'Boots']) }); B.setPlan(x, 'summary', 'Mine'); }, t => { t.buyers[0].who = 'theirs'; t.buyers[0].uses[0].use = 'Theirs'; t.plan.summary = 'Theirs too'; });
expect(q.c.map(c => c.part + '=' + c.text).join() === 'summary=Theirs too,buyer_who=theirs,use:Lounge=Theirs' && q.d.plan.summary === 'Mine' && q.d.buyers[0].who === 'mine' && q.d.buyers[0].uses[0].use === 'Mine', 'the same thing changed on both is named with the other\'s words: ' + J(q.c));
q = clash(x => B.setBuyer(x, 'b', { who: 'typed here' }), t => { t.buyers.pop(); });
expect(q.c.map(c => c.part + c.name).join() === 'backB' && q.d.buyers.some(b => b.id === 'b' && b.who === 'typed here' && b.uses.length === 1 && b.note === 'bn') && q.send.p_buyers[0].removed === false && q.send.p_buyers[0].kind === 'tim', 'words typed about a buyer the other device took off bring them back whole, and it says so: ' + J([q.c, q.send.p_buyers]));
q = clash(x => { B.setBuyer(x, 'b', { position: 0 }); B.setBuyer(x, 'a', { position: 1 }); }, t => { t.buyers.pop(); }); expect(!q.c.length && q.d.buyers.map(b => b.id).join() === 'a', 'a new order alone doesn\'t bring one back');
q = clash(x => B.setBuyer(x, 'b', { removed: true }), t => { t.buyers[1].who = 'changed there'; }); expect(q.c.map(c => c.part + c.name).join() === 'offB' && !q.d.buyers.some(b => b.id === 'b'), 'taken off here, changed there: named');
// a part touched and left as it was is no change: the other device's newer words stand, whatever he tapped
q = clash(x => { B.setPlan(x, 'summary', 'Oldx'); B.setPlan(x, 'summary', 'Old'); B.setBuyer(x, 'a', Object.assign({}, x.server.buyers[0], { removed: false })); B.setBuyer(x, 'b', { chosen: true }); }, t => { t.plan.summary = 'Better'; t.buyers[0].who = 'better'; t.buyers[1].chosen = false; });
expect(q.d.plan.summary === 'Better' && q.d.buyers[0].who === 'better' && q.d.buyers.find(b => b.id === 'b').chosen === false && !q.c.length, 'taken off and put back, typed and untyped, ticked and unticked: the newer words stand: ' + J([q.d.plan.summary, q.d.buyers]));
q = clash(x => B.setPlan(x, 'summary', 'Old\n'), t => { t.plan.summary = 'Better'; }); expect(q.d.plan.summary === 'Better', 'a line break at the end is no change');
// the tick for the shared vision
const V1 = t => { t.plan.vision = 'New line'; t.plan.agreed_at = '2026-12-02T00:00:00Z'; }, base = M0.plan.vision; M0.plan.vision = 'Old line';
q = clash(x => B.setAgreed(x, true), V1); expect(q.c.map(c => c.part).join() === 'agreed_mine' && !('agreed' in q.send.p_plan) && B.agreed(q.d) && q.d.plan.vision === 'New line', 'his tick was for a line that has gone: named, and the tick made there stays: ' + J([q.c, q.send.p_plan]));
q = clash(x => B.setPlan(x, 'vision', 'My line'), t => { t.plan.agreed_at = '2026-12-02T00:00:00Z'; }); expect(q.c.map(c => c.part).join() === 'agreed_there' && !B.agreed(q.d), 'another line here takes off a tick made there, and says so');
q = clash(x => { B.setPlan(x, 'vision', 'My line'); B.setAgreed(x, true); }, t => { t.plan.agreed_at = '2026-12-02T00:00:00Z'; }); expect(q.c.map(c => c.part).join() === 'agreed_there' && B.agreed(q.d) && q.d.plan.vision === 'My line', 'the same when he agreed his own line');
q = clash(x => { B.setPlan(x, 'vision', 'x'); B.setPlan(x, 'vision', 'Old line'); }, V1); expect(!q.c.length && B.agreed(q.d) && q.d.plan.vision === 'New line', 'a line typed and put back takes nothing off'); M0.plan.vision = base;
// a first save whose reply was lost, then the buyer taken off there: what is typed since brings them back
{ const x = B.read(B.recNew('p'), JSON.parse(J(M0))); B.setBuyer(x, 'n', { kind: 'tim', name: 'New', chosen: true, position: 2 }); B.nextSend(x, nid); B.setBuyer(x, 'n', { who: 'typed since' }); const t = JSON.parse(J(M0)); B.sent(x, x.send.id, { ok: false, stale: true, version: 7, plan: t.plan, buyers: t.buyers }); B.keepMine(x); expect(B.sendArgs(x, B.nextSend(x, nid)).p_buyers[0].removed === false && B.doc(x).buyers.some(b => b.who === 'typed since'), 'a lost reply and a buyer taken off there: nothing typed is hidden'); }
{ const x = B.read(B.recNew('p'), JSON.parse(J(M0))); x.server.words = [{ person: null, text: 'The home\'s' }]; B.setWords(x, 'gone-person', 'Theirs'); B.wordsGone(x, 'gone-person'); const y = JSON.parse(J(x)); B.wordsPick(x, 'gone-person', true); B.wordsPick(y, 'gone-person', false); expect(x.words[''].v === 'The home\'s\n\nTheirs' && !x.words['gone-person'] && !B.pending(y), 'words for someone no longer on the file: kept as the home\'s, or let go'); }
// three devices, many turns: a field is only ever lost when it was named
{ let seed = 7, quiet = 0, runs = 0; const rnd = k => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % k; }, W = ['', 'p', 'q', 'r']; for (let i = 0; i < 4000; i++) { const t0 = {}; const x = clash(r0 => { for (let j = 0; j < 3; j++) { if (rnd(2)) B.setPlan(r0, ['summary', 'headline'][rnd(2)], W[rnd(4)]); else B.setBuyer(r0, ['a', 'b'][rnd(2)], { [['name', 'who', 'note'][rnd(3)]]: W[rnd(4)] }); } B.setPlan(r0, 'tips', []); }, t => { for (let j = 0; j < 3; j++) { if (rnd(2)) { const k = ['summary', 'headline'][rnd(2)]; t.plan[k] = W[rnd(4)]; } else t.buyers[rnd(2)][['name', 'who', 'note'][rnd(3)]] = W[rnd(4)]; } t0.t = JSON.parse(J(t)); }); runs++;
    const lost = (part, was, there, now, name) => { if ((there || '') !== (was || '') && (now || '') !== (there || '') && !x.c.some(c => c.part === part && c.text === (there || ''))) quiet++; };
    ['summary', 'headline'].forEach(k => lost(k, M0.plan[k], t0.t.plan[k], x.d.plan[k])); t0.t.buyers.forEach((b, n) => ['name', 'who', 'note'].forEach(k => lost('buyer_' + k, M0.buyers[n][k], b[k], x.d.buyers.find(z => z.id === b.id)[k]))); }
  expect(runs === 4000 && !quiet, 'nothing of the other device\'s goes without being named: ' + quiet + ' of ' + runs); }
// every page still opens on an iPhone before iOS 16.4: one lookbehind stops the whole script being read
['portal.js', 'index.html'].forEach(f => expect(!/\(\?<[=!]/.test(fs.readFileSync(path.join(__dirname, '..', f), 'utf8')), f + ' has no lookbehind'));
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

{ const m = who => ({ words: who ? [{ person: null, text: who }] : [], plan: {}, buyers: [{ id: 'm', kind: 'mirror', name: '', who: '', uses: [], chosen: true }] }), long = B.copyOf(m('word '.repeat(300))).people[0].who;
  expect(B.copyOf(m('')) === null, 'a first card nobody has said anything about is left out'); expect(long.length <= 1200 && /word\.\.\.$/.test(long), 'long words are cut between words: ' + long.slice(-12)); }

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
