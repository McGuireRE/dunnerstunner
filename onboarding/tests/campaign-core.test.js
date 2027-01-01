// Your campaign's plain rules (098), in Node with no browser: the four parts and their templates, the lengths to plan back with, when the buyers
// step opens, the programme by week, a comment's words; and that the page and the database say the same (where each question sits, the button).
const fs = require('fs'), path = require('path'), S = f => fs.readFileSync(path.join(__dirname, '..', ...f.split('/')), 'utf8');
const errs = [], expect = (c, m) => { if (!c) errs.push(m); }, J = JSON.stringify;
const W = { document: undefined }; const load = f => new Function('window', S('src/' + f))(W); load('qa-core.js'); load('campaign-core.js'); const { QA: Q, CPN: C } = W;
const mig = S('migrations/098_your_campaign.sql'), core = S('src/appraisal-core.js');

// ── the page and the database ──
const set = Q.priSet({ qs: Q.STANDARD().qs ? Q.STANDARD().qs : Q.STANDARD() }), sql = mig.slice(mig.indexOf('function public.ap_pri_places'), mig.indexOf('revoke all on function public.ap_pri_places'));
const pairs = [...sql.matchAll(/when q->>'(key|counts)' = '([a-z_]+)' then '([a-z]+)'/g)].map(m => [m[1], m[2], m[3]]);
const sqlPlace = q => (pairs.find(([f, v]) => q[f] === v) || [0, 0, 'close'])[2];
const all = set.qs.concat(['motivation', 'price', 'time', 'none'].map(k => ({ key: 'pri_c_' + k, counts: k })));
expect(pairs.length === 7 && all.every(q => sqlPlace(q) === Q.placeOf(q)), 'where each question sits is the same in both: ' + J(all.map(q => [q.key, sqlPlace(q), Q.placeOf(q)]).filter(x => x[1] !== x[2])));
expect(set.qs.map(q => q.key + '=' + Q.placeOf(q)).join(' ') === 'pri_prompt=heard pri_date=campaign pri_price=price pri_most_or_sooner=price pri_other_props=close pri_ready=campaign pri_met_all=close pri_deciders=heard pri_preferred=close', 'motivation with what I heard, price with the price, timing with the campaign, the rest at the end: ' + set.qs.map(q => q.key + '=' + Q.placeOf(q)).join(' '));
const words = n => { const m = new RegExp(n + "\\(\\)[\\s\\S]*?\\$\\$\\s*select '((?:[^']|'')*)'").exec(mig); return m && m[1].replace(/''/g, "'"); };
const mig118 = S('migrations/118_seller_plans.sql'); expect(/ap_closer_button_16\(\)[^$]*\$\$ select 'Let''s talk about next steps'/.test(mig118) && core.includes("button: 'Let\\'s talk about next steps'"), 'look 16\'s button is the same in both');
expect(core.includes("CLOSER_BUTTON_OLD = '" + words('ap_closer_button_old').replace(/'/g, "\\'") + "'") && core.includes("CLOSER_BUTTON_14 = '" + words('ap_closer_button_new').replace(/'/g, "\\'") + "'"), 'the two standard buttons are the same in both: ' + J([words('ap_closer_button_old'), words('ap_closer_button_new')]));
expect(/'look', 14/.test(mig) && /'''look'', 14,', '''look'', 15,'/.test(fs.readFileSync(path.join(__dirname, '..', 'migrations', '117_tenure.sql'), 'utf8')) && /'look', 16,/.test(mig118) && /'''look'', 19,'/.test(S('migrations/127_page_endings.sql')) && /\$b\$'look', 20,\$b\$/.test(S('migrations/128_appraisal_questions.sql')) && /'\{content,look\}', '21'/.test(S('migrations/132_marketing_list.sql')) && /const LOOK = 21/.test(core), 'and so is the look a copy is sealed at');
// an answer's comment
const q1 = set.qs.find(q => q.key === 'pri_ready'); expect(Q.answerOf(q1, { choice: 'Yes', comment: ' CM soon ' }).comment === 'CM soon' && Q.answerOf(q1, { comment: 'CM only' }).comment === 'CM only' && Q.answerOf(q1, { comment: '  ' }) === null && Q.answerOf(q1, { choice: 'Yes', comment: 'x'.repeat(600) }).comment.length === 500, 'a comment is kept trimmed, alone or with an answer, to 500 letters');
expect(Q.answerWords({ choice: 'Yes', comment: 'CM soon' }) === 'Yes. CM soon', 'and read out with it');

// ── the four parts, from his list as the change seeds it ──
const L = [{ key: 'residential', kind: 'whole', position: 6, lengths: { 3: 14, 4: 21, 5: 20, 7: 14, 8: 42 } }, { key: 'sale_deadline', kind: 'segment', part: 'market', name: 'Sale by deadline', position: 2, lengths: { 5: 20 } }, { key: 'light_tidy', kind: 'segment', part: 'prep', name: 'Light tidy', position: 9, lengths: { 4: 10 } },
  { key: 'repairs_first', kind: 'segment', part: 'prep', name: 'Repairs first', position: 8, lengths: { 4: 35 } }, { key: 'gone', kind: 'segment', part: 'prep', name: 'Gone', position: 1, archived_at: '2026-01-01', lengths: {} }, { key: 'deadline_4wk', kind: 'segment', part: 'market', name: '4-week deadline', position: 15, lengths: { 5: 28 } }, { key: 'mine', kind: 'segment', part: null, name: 'Mine', position: 3 }, { key: 'day_shoot', kind: 'segment', part: 'photos', name: 'Day shoot', position: 12, lengths: {} }];
expect(C.templates(L, 'prep').map(g => g.key).join() === 'repairs_first,light_tidy' && C.templates(L, 'settle').length === 0, 'a part offers his own templates for it, in his order, none archived');
expect(C.label(L[2]) === 'Light tidy (10 days)' && C.label(L[3]) === 'Repairs first (5 weeks)' && C.label(L[5]) === '4-week deadline' && C.label(L[7]) === 'Day shoot', 'each says how long it is, once: ' + J([C.label(L[2]), C.label(L[3]), C.label(L[5])]));
const T = { timeline: { template_key: 'residential', segments: ['light_tidy', 'deadline_4wk', 'mine'] } };
expect(C.on(T, L, 'market').key === 'deadline_4wk' && C.on(T, L, 'settle') === null && J(C.lengths(T, L)) === J({ 3: 14, 4: 10, 5: 28, 7: 14, 8: 42 }), 'the lengths are the whole home\'s, then each part\'s own: ' + J(C.lengths(T, L)));
{ const D = C.theirDates([{ value: { text: 'soon' }, at: '3', who: 'Alex' }, { value: { date: '2027-03-28' }, at: '1', who: 'Alex and Sam', with: ['a', 's'] }, { value: { date: '2027-04-18' }, at: '2', who: 'Sam' }, { value: { date: '2027-04-18' }, at: '0', who: 'Alex' }]);
  expect(J(D) === J([{ date: '2027-04-18', who: 'Sam and Alex', together: false }, { date: '2027-03-28', who: 'Alex and Sam', together: true }]) && J(C.theirDates([])) === '[]', 'the dates they gave: newest first, each once, with whose it is: ' + J(D)); }

// ── when the buyers step opens ──
const g = o => C.gate(Object.assign({ today: '2027-01-10', stage: 3 }, o));
expect(g({ start: '2027-02-10' }).ok && !g({ start: '2027-02-11' }).ok && g({ start: '2027-02-11' }).why === 'later' && !g({}).ok && g({ ready: true }).ok && g({ stage: 4 }).ok && g({ begun: true }).ok && g({ start: '2027-01-01' }).ok, 'within a month of the start, ready now, started, or already begun');

// ── the programme by week ──
const v = { stages: [{ stage: 4, steps: [{ title: 'Photos in good daylight', on_date: '2027-02-07', at_time: '' }, { title: 'Declutter', on_date: '2027-02-01', at_time: '', done: true }, { title: 'Photos ready for you to look over', on_date: '2027-02-09' }] }, { stage: 5, steps: [{ title: 'First open home', on_date: '2027-02-20', at_time: '11am' }] }, { stage: 6, steps: [{ title: 'All offers presented', on_date: null }] }] };
const w = C.weeks(v, ['CM the deck at dusk']);
expect(w.weeks.map(x => x.week).join() === '2027-02-01,2027-02-08,2027-02-15,' && w.weeks[0].items.map(x => x.title).join() === 'Declutter,Photos in good daylight' && w.weeks[0].items[1].shots[0] === 'CM the deck at dusk' && !w.shots.length && w.weeks[3].items[0].title === 'All offers presented', 'Monday to Sunday, in order, the shot list with the photos, what has no date last: ' + J(w.weeks.map(x => [x.week, x.items.length])));
expect(C.weeks({ stages: [] }, ['CM x']).shots.length === 1, 'with no photo step the shot list still shows');
expect(C.about(' First  open home ', ' CM Can it be Sunday? ') === 'About "First open home": CM Can it be Sunday?' && C.about('x', 'y'.repeat(2000)).length === 1000, 'a comment says which line it is about, within the timeline\'s own limit');
// ── page code and wording ──
const src = ['src/campaign-core.js', 'src/qa-core.js', 'src/app.js'].map(S).join('\n'); expect(!/\(\?<[=!]/.test(src), 'no lookbehind in page code');
expect(!/—/.test(S('src/campaign-core.js') + S('src/qa-core.js') + mig), 'no em dash'); expect(!/098/.test((/as \$\$[\s\S]*?\$\$/g[Symbol.match](mig) || []).join('').replace(/--.*$/gm, '')), 'the provisional number is in no function body');
expect(S('src/build.py').includes("read('campaign-core.js')"), 'the page is built with it');
console.log(JSON.stringify({ checks: 'done', errs }, null, 1));
