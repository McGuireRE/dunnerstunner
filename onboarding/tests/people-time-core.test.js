// 121: the rules of the People chart (people-time-core.js), with no page: who is on it and who is not, the four steps and their bars, a home moved back to Warm,
// the groups and their order, the follow-up box, the names, and what the phone keeps. Everyone here is made up.
const fs = require('fs'), path = require('path'), vm = require('vm');
const errs = [], ok = (c, m) => { if (!c) errs.push(m); }, eq = (a, b, m) => ok(JSON.stringify(a) === JSON.stringify(b), `${m}: ${JSON.stringify(a)}`);
const ctx = vm.createContext({ Intl, Date, Math, JSON, console }); ctx.window = ctx; ctx.document = undefined;
const src = f => fs.readFileSync(path.join(__dirname, '..', 'src', f), 'utf8'); ['timeline-core.js', 'tiles-core.js', 'lead-tag-core.js', 'pipeline-core.js', 'people-time-core.js'].forEach(f => vm.runInContext(src(f), ctx));
const R = ctx.PTC, TL = ctx.TILES, T = '2027-01-10', on = n => ctx.TLC.add(T, n), at = n => on(n) + 'T00:00:00Z';
const who = (id, name) => ({ contact_id: id, name, relationship: 'lead' });
const goal = (id, x) => Object.assign({ id, kind: 'seller', status: 'open', pk: 'lead', property_id: 'H' + id, created_at: at(-60), people: [who('P' + id, 'Person ' + id)] }, x), step = n => ({ step: { title: 'Ring', due_at: at(n) } });
const rows = (gs, tracks, o) => R.rows(gs, Object.assign({ today: T, tracks: tracks || {}, dnc: () => false, homePk: () => '', nzDay: t => String(t).slice(0, 10) }, o)), one = (g, t, o) => rows([goal('1', g)], { 1: t || {} }, o).rows[0], bars = r => r.bars.map(b => [b.step, b.from, b.to]);

// who is on it
eq(rows([goal('1'), goal('2', { kind: 'buyer' }), goal('3', { status: 'closed' }), goal('4', { home: 'H4' }), goal('5', { became_file_at: at(-3) }), goal('6', { pk: 'appr' }), goal('7', { pk: 'list' }), goal('8')], { 8: { stage: 3, stage_at: at(-1) } }).rows.map(r => r.key), ['p:P1'], 'no buyers, none closed, no files, and nobody at Appraisal or beyond');
eq(rows([goal('1')], {}, { homePk: () => 'appr' }).rows.length, 0, 'nor one whose home is at Appraisal on another record');
const back = (stage, moved, file) => R.beyond(goal('1', { became_file_at: at(file), pk: 'appr' }), { stage, stage_at: at(moved) }, 'appr');
eq([back(2, -2, -20), back(1, -2, -20), back(2, -30, -20), back(3, -2, -20), back(0, -2, -20)], [false, false, true, true, true], 'moved back to Capture or Warm since it became a file: on it again, and only then');
eq(rows([goal('1'), goal('2', { people: [who('P1', 'Person 1')] })]).rows.map(r => [r.key, r.goals.length]), [['p:P1', 2]], 'several goals of one person are one row');
eq(rows([goal('1', { people: [] }), goal('2', { people: [], property_id: null })]).rows.map(r => [r.key, r.name]), [['h:H1', ''], ['w:2', '']], 'nobody on it: the home, or the lead');
{ const x = rows([goal('1'), goal('2'), goal('3', { people: [who('P3', 'Finn Nowhere'), who('P2', 'Gita Nowhere')] })], {}, { dnc: id => id === 'P2' }); eq([x.rows.map(r => r.name), x.dnc.map(r => r.key)], [['Person 1', 'Finn Nowhere'], ['p:P2']], 'do not contact: left out and counted, and not named beside another'); }
eq([['Finn Nowhere', 'Gita Nowhere'], ['Finn Nowhere', 'Gita Sample'], ['Finn', 'Gita'], ['A Bee', 'C Bee', 'D Bee'], ['  ', 'Finn'], []].map(R.names), ['Finn and Gita Nowhere', 'Finn Nowhere and Gita Sample', 'Finn and Gita', 'A, C and D Bee', 'Finn', ''], 'names');

// the steps
eq([bars(one()), one().step], [[[1, on(-60), T]], 1], 'New, to today');
let r = one({}, { touches: [[on(-50), 'letter'], [on(-10), 'call']] }); eq([bars(r), r.step, r.last, r.touches.length], [[[1, on(-60), on(-50)], [2, on(-50), T]], 2, on(-10), 2], 'a logged call alone is Reaching out');
r = one({}, { touches: [[on(-50), 'letter']], connected: on(-30) }); eq([bars(r), r.step], [[[1, on(-60), on(-50)], [2, on(-50), on(-30)], [3, on(-30), T]], 3], 'connected is In touch');
r = one({}, { touches: [[on(-30), 'call']], connected: on(-30) }); eq(bars(r).map(b => b[0]), [1, 3], 'a step skipped has no bar');
r = one({}, { connected: on(-90) }); eq(bars(r), [[3, on(-60), T]], 'a contact already: In touch from the day noted, never before it');
r = one({}, { connected: on(-30), touches: [[on(-5), 'call']] }); eq(bars(r).map(b => b[0]), [1, 3], 'a touch after connecting is a dot, not a step back');
r = one({}, { touches: [[on(-70), 'letter'], [on(3), 'call'], [on(-9), 'call'], [on(-9), 'call'], [on(-9), 'email']] }); eq([r.touches, bars(r)[0]], [[on(-70), on(-9), on(-9)], [2, on(-60), T]], 'never in the future, the same one once, and one before it was noted starts no earlier');
r = one({}, { connected: on(-30), target: on(40), target_on: on(-12) }); eq([r.step, bars(r).pop(), r.want.day], [4, [4, on(-12), T], on(40)], 'a target date: Timing given from the day it was put there');
eq([one({}, { words: 'Next autumn maybe', words_on: on(-8) }), one({}, { words: 'No idea yet', words_on: on(-8) }), one({}, { warm_on: on(-7) }), one({}, { target: on(9), target_on: on(5) })].map(x => [x.step, x.bars.length]), [[4, 2], [1, 1], [4, 2], [4, 1]], 'words with a time in them count, others do not, a timeframe does, and never after today');
eq(one({}, { words: 'After the wedding, say February', words_on: on(-8) }).want.day, null, 'words alone have no day, so no marker');
eq(one({}, { target: on(40), target_on: on(-12), words: 'x', warm_on: on(-20) }).bars.pop().from, on(-20), 'the earliest day the records give');

// what is next
r = rows([goal('1', step(12)), goal('2', Object.assign({ people: [who('P1', 'Person 1')] }, step(-3)))]).rows[0]; eq([r.goal.id, r.next.day, r.late], ['2', on(-3), 3], 'the soonest step of all the person\'s goals');
eq([one({}, { connected: on(-50), touches: [[on(-45), 'call']] }), one({}, { connected: on(-50) }), one(step(3), { connected: on(-50) }), one({}, { touches: [[on(-45), 'call']] })].map(x => x.follow), [[on(-17), on(-3)], [on(-22), on(-8)], null, null], 'follow-up 4 to 6 weeks after the last touch, or connecting, only with no next step and only In touch');

// the groups
const set = [['a', step(-1)], ['b', step(-9)], ['c', step(0)], ['d', step(6)], ['e', step(7)], ['f', {}, { touches: [[on(-20), 'call']] }], ['g', { created_at: at(-40) }], ['h', { created_at: at(-4) }], ['i', step(30), { connected: on(-3) }], ['j', {}, { warm_on: on(-1) }]], all = rows(set.map(([id, x]) => goal(id, x)), Object.fromEntries(set.map(([id, , t]) => [id, t || {}]))).rows, say = by => R.groups(all, by, T).map(([h, l]) => h + ' ' + l.map(x => x.goal.id).join(''));
eq(say('urgency'), ['Overdue ba', 'Due this week cd', 'No next step jgfh', 'Coming up ei'], 'urgency: the longest overdue first, today to 6 days on, the quietest first, then the rest');
eq(say('progress'), ['Timing given j', 'In touch i', 'Reaching out f', 'New bacdegh'], 'progress: the furthest first, soonest step first, none last'); eq(R.groups([all[0]], 'urgency', T).map(x => x[0]), ['Overdue'], 'an empty group has no heading'); eq(R.groups([], 'progress', T), [], 'and nobody, none');
const L = (id, by) => R.line(all.find(x => x.goal.id === id), by, T); eq([L('a', 'urgency'), L('g', 'urgency'), L('f', 'urgency'), L('a', 'progress'), L('b', 'progress'), L('g', 'progress'), L('c', 'progress')], ['New', 'New, no contact yet', 'Reaching out, 3 weeks ago', 'Overdue 1 day', 'Overdue 9 days', 'No next step', '10 Jan: Ring'], 'the line under the name');
eq([0, 1, 2, 13, 14, 46].map(n => R.ago(on(-n), T)), ['today', 'yesterday', '2 days ago', '13 days ago', '2 weeks ago', '7 weeks ago'], 'how long ago');
eq([one({}, { connected: on(-50), warm_on: on(-9) }).follow, one({}, { target_on: on(-5) }).step, one({}, { target_on: on(-20), warm_on: on(-5) }).bars.pop().from], [null, 1, on(-5)], 'no follow-up box once a time is given, and the day of a target date counts only with one');
// the days it covers
let s = R.span([one()], T); eq([s.from, s.to >= on(98)], ['2026-11-01', true], 'from the month noted, 14 weeks ahead'); s = R.span([one({ created_at: at(-900) }, { target: on(4000), target_on: on(-1) })], T); eq([s.from, s.to], [on(-92).slice(0, 8) + '01', on(1095)], 'three months back and three years on at most');
// what the phone keeps
eq([TL.leadNone().rows, TL.leadNone().order], ['people', 'urgency'], 'People and Urgency first'); let k = TL.readBack(TL.leadNone, '{"view":"timeline","rows":"property","order":"progress"}'); eq([k.view, k.rows, k.order, TL.panelOn(k, TL.leadNone)], ['timeline', 'property', 'progress', []], 'the last used is kept, and the Filter dot stays off');
k = TL.readBack(TL.leadNone, '{"rows":"x","order":"y"}'); eq([k.rows, k.order], ['people', 'urgency'], 'an unknown one is not');
{ const m = src('unsaved-core.js').match(/const READS = (\/.*\/)\w*[;,]/); ok(m && new RegExp(m[1].slice(1, -1)).test('agent_lead_tracks'), 'the read is not taken for something being saved'); }
ok(!/\u2014/.test(src('people-time-core.js') + src('people-time.js')), 'no em dashes');
console.log(JSON.stringify({ checked: 'people chart rules', errs }, null, 1)); process.exit(errs.length ? 1 : 0);
