// The shared timeline engine (073, src/timeline-core.js), on its own in Node: the nine stages and who sees them, the sale methods (a
// finish date only for deadline, auction, tender and timed sale), Tim's and the seller's words for each stage (estimates "about", ghosts
// with no date, Negotiate never dated, Conditions and Settlement set by the offer), planning backwards from "sold by" and "settled by"
// (Tim's "sold by 31 March"), drag and stretch with later bars moving with it or not (never a stage already reached), days past the
// target, the Gantt's bars and ghosts, the month calendar and the .ics file. Made-up dates only.
const fs = require('fs'), path = require('path');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
new Function(fs.readFileSync(path.join(__dirname, '..', 'src', 'timeline-core.js'), 'utf8'))();
const T = globalThis.TLC;

// stages and methods
expect(T.STAGES.map(s => s.name).join(',') === 'Capture,Warm,Appraise,Preparation,Campaign,Negotiate,Conditions,Settle,Re-circle', 'nine stages in order');
expect(T.STAGES[3].n === 4 && T.STAGES[3].key === 'list' && T.SELLER_NAMES[4] === 'Preparation' && T.name(4) === 'Preparation', 'stage 4 keeps its number and key, and is Preparation to Tim and the sellers (075)');
expect(T.STAGES.filter(s => s.seller).map(s => s.n).join(',') === '3,4,5,6,7,8', 'the seller sees 3 to 8');
expect(Object.keys(T.METHODS).filter(k => T.METHODS[k].ult).join(',') === 'deadline,auction,tender,timed', 'four ultimatum methods');
// days
expect(T.add('2027-03-31', -14) === '2027-03-17' && T.diff('2027-03-01', '2027-03-31') === 30, 'adding and counting days');
expect(T.fmt('2027-01-20') === 'Wed 20 Jan' && T.short('2027-02-09') === '9 Feb', 'day words');
expect(T.around('2027-01-13') === 'mid January' && T.around('2027-01-05') === 'early January' && T.around('2027-01-28') === 'late January', 'around');
expect(T.span('2027-02-15', '2027-03-16') === '4 weeks 1 day', 'span: ' + T.span('2027-02-15', '2027-03-16'));
expect(T.timeOf('2027-02-09T03:00:00Z') === '4pm' && T.dayOf('2027-02-09T03:00:00Z') === '2027-02-09', 'New Zealand time: ' + T.timeOf('2027-02-09T03:00:00Z'));

// Tim's words and the seller's
const tl = { timeline: { stage: 3, open_ended: false }, stages: [] };
expect(T.timWhen(tl, { stage: 6 }).text === 'when offers come', 'negotiate: when offers come');
expect(T.timWhen(tl, { stage: 7 }).text === 'set by the offer' && T.timWhen(tl, { stage: 8 }).text === 'set by the offer', 'conditions and settle: set by the offer');
expect(T.timWhen(tl, { stage: 9 }).text === 'after settlement', 're-circle');
const w4 = T.timWhen(tl, { stage: 4, starts_on: '2027-01-13', start_confirmed: false });
expect(w4.text === 'about 13 Jan' && w4.est, 'an estimate reads about: ' + w4.text);
expect(T.timWhen(tl, { stage: 8, ends_on: '2027-01-21' }).text === 'by about 21 Jan' && T.timWhen(tl, { stage: 8, ends_on: '2027-01-21' }).est && T.timWhen(tl, { stage: 8, ends_on: '2027-01-21', end_confirmed: true }).text === 'by 21 Jan', 'only an end: by about 21 Jan, confirmed by 21 Jan: ' + T.timWhen(tl, { stage: 8, ends_on: '2027-01-21' }).text);
expect(T.timWhen(tl, { stage: 3, starts_on: '2026-12-18', start_confirmed: true }).text === '18 Dec, now', 'the current stage');
expect(T.timWhen(tl, { stage: 5 }).text === 'no date yet' && T.ghost(tl, { stage: 5 }) && !T.ghost(tl, { stage: 2 }) && !T.ghost(tl, { stage: 3 }), 'ghosts from appraise on, not yet happened');
expect(T.timWhen({ timeline: { stage: 2, open_ended: true } }, { stage: 2, starts_on: '2026-11-10', start_confirmed: true }).text === '10 Nov, nurturing, no date yet', 'warm runs open-ended');
const v = { stage: 3 };
expect(T.sellerWhen(v, { stage: 3, happened: true, starts_on: '2026-12-18' }).text === 'Now, since 18 Dec', 'seller: now');
expect(T.sellerWhen({ stage: 4 }, { stage: 3, happened: true, starts_on: '2026-12-18' }).text === 'Done 18 Dec', 'seller: done');
expect(T.sellerWhen(v, { stage: 4, starts_on: '2027-01-13', start_confirmed: false }).text === 'around mid January', 'seller: around mid January');
expect(T.sellerWhen(v, { stage: 5, starts_on: '2027-01-20', start_confirmed: false }).text === 'from around 20 Jan', 'seller: campaign from around');
expect(T.sellerWhen(v, { stage: 6 }).text === 'as they come in', 'seller: offers as they come in');
expect(T.sellerWhen(v, { stage: 8, by_offer: true, starts_on: null }).text === 'to be set by the offer', 'seller: set by the offer');
expect(T.sellerWhen(v, { stage: 8, ends_on: '2027-01-21', end_confirmed: true }).text === 'by Thu 21 Jan' && T.sellerWhen(v, { stage: 7, ends_on: '2027-01-21' }).text === 'by around late January', 'seller: only an end reads "by", never as the start');
const g = T.sellerWhen(v, { stage: 5 }); expect(g.text === 'no date yet' && g.ghost, 'seller: a ghost has no date');

// plan backwards: sold by 31 March from Appraise
const L = { 3: 14, 4: 21, 5: 20, 7: 14, 8: 42 };
let p = T.planBack({ kind: 'sold', date: '2027-03-31', lengths: L, current: 3, today: '2026-12-22', stages: [{ stage: 3, starts_on: '2026-12-18' }] });
const by = n => p.rows.find(r => r.stage === n) || {};
expect(by(7).ends_on === '2027-03-31' && by(7).starts_on === '2027-03-17', 'sold: conditions ends on their date');
expect(by(5).ends_on === '2027-03-17' && by(5).starts_on === '2027-02-25', 'campaign ends where conditions start');
expect(by(4).starts_on === '2027-02-04' && p.listBy === '2027-02-04', 'list must start by');
expect(by(3).starts_on === '2026-12-18' && by(3).ends_on === '2027-02-04', 'appraise keeps its real start');
expect(by(8).starts_on === '2027-03-31' && by(8).ends_on === '2027-05-12', 'settlement follows the sold date');
expect(!by(6).stage, 'negotiate is never placed');
expect(p.spare === T.diff('2026-12-22', '2027-02-04'), 'spare time to the listing: ' + p.spare);
p = T.planBack({ kind: 'settled', date: '2027-05-31', lengths: L, current: 2, today: '2026-12-22', stages: [] });
expect(by(8).ends_on === '2027-05-31' && by(7).ends_on === by(8).starts_on && by(3).starts_on, 'settled: settlement ends on their date, appraise placed');
out.plan = p.rows.map(r => r.stage + ':' + r.starts_on + '>' + r.ends_on).join(' ');

// drag and stretch
const rows = [{ stage: 3, starts_on: '2026-12-18', ends_on: '2027-02-04' }, { stage: 4, starts_on: '2027-02-04', ends_on: '2027-02-25' }, { stage: 5, starts_on: '2027-02-25', ends_on: '2027-03-17' }, { stage: 6 }, { stage: 7, starts_on: '2027-03-17', ends_on: '2027-03-31' }, { stage: 8, starts_on: '2027-03-31', ends_on: '2027-05-12' }];
let ch = T.drag(rows, 5, 'move', 7, true, 3);
expect(ch.map(c => c.stage).join(',') === '5,7,8' && ch[0].starts_on === '2027-03-04' && ch[0].shift === 7 && ch[1].starts_on === '2027-03-24', 'move with later bars');
ch = T.drag(rows, 5, 'move', 7, false, 3);
expect(ch.length === 1, 'move this bar only');
ch = T.drag(rows, 5, 'start', -7, true, 3);
expect(ch.find(c => c.stage === 5).starts_on === '2027-02-18' && ch.find(c => c.stage === 4).starts_on === '2027-01-28' && !ch.find(c => c.stage === 3), 'stretching the start earlier takes the list with it, never appraise (reached)');
ch = T.drag(rows, 5, 'end', 5, true, 3);
expect(ch.find(c => c.stage === 5).ends_on === '2027-03-22' && ch.find(c => c.stage === 7).ends_on === '2027-04-05', 'stretching the end moves later bars');
ch = T.drag(rows, 5, 'end', -40, false, 3);
expect(ch[0].ends_on === ch[0].starts_on, 'an end never goes before its start');
expect(T.drag(rows, 6, 'move', 3, true, 3).length === 0, 'negotiate never drags');
const tgt = { timeline: { target_kind: 'sold', target_date: '2027-03-31' } };
expect(T.over(rows, tgt) === 0 && T.over(rows.map(r => r.stage === 7 ? Object.assign({}, r, { ends_on: '2027-04-05' }) : r), tgt) === 5, 'days past their date');

// the Gantt: ghosts, a dot, today, target
const gm = { stages: [{ stage: 1, starts_on: '2026-11-03', ends_on: '2026-11-10', start_confirmed: true, end_confirmed: true }, { stage: 2, starts_on: '2026-11-10', start_confirmed: true }],
  current: 2, today: '2026-12-22', open_ended: true, lengths: L };
const bs = T.bars(gm, T.range(gm));
expect(bs.find(b => b.n === 2).kind === 'open', 'warm runs open');
expect([3, 4, 5, 7, 8].every(n => bs.find(b => b.n === n).kind === 'ghost') && bs.find(b => b.n === 6).ghost, 'appraise onwards are ghosts');
const html = T.gantt.html(Object.assign({}, gm, { editable: true, target_date: null }));
expect((html.match(/tlg-ghost/g) || []).length === 5 && /tlg-today/.test(html) && !/tlg-target/.test(html) && !/\d{1,2} (Jan|Feb|Mar)<\/small>/.test(html), 'ghost bars, no dates on them');
const h2 = T.gantt.html({ stages: rows.map(r => Object.assign({ start_confirmed: false }, r)), current: 3, today: '2026-12-22', target_kind: 'sold', target_date: '2027-03-31', editable: true });
expect(/tlg-target/.test(h2) && (h2.match(/class="tlg-bar/g) || []).length === 5 && /tlg-dot/.test(h2) && /tlg-h l/.test(h2), 'bars, the dot, the target line, handles');
// the seller's Gantt (quiet): no month axis while every stage from Appraise on is a ghost; with dates, the axis is back. Tim's always has one
const only = [3, 4, 5, 6, 7, 8];
expect(!/tlg-axis/.test(T.gantt.html(Object.assign({}, gm, { only, quiet: true }))) && /tlg-axis/.test(T.gantt.html(Object.assign({}, gm, { only }))), 'quiet: all ghosts, no month axis (Tim\'s keeps it)');
expect(/tlg-axis/.test(T.gantt.html({ stages: rows, current: 3, today: '2026-12-22', only, quiet: true })), 'quiet with dates: the axis shows');
// the calendar and the .ics
const mo = T.month('2027-02-10');
expect(mo.title === 'February 2027' && mo.weeks[0][0].iso === '2027-02-01' && mo.weeks.length === 4, 'February 2027 starts on a Monday: ' + mo.weeks.length);
const ic = T.ics({ address: 'RB 8 Kowhai Lane, Rbvale', uid: 'x', items: [{ title: 'First open home', on_date: '2027-01-23', at_time: '11am' }, { title: 'No date', on_date: null }] });
expect(/BEGIN:VCALENDAR/.test(ic) && (ic.match(/BEGIN:VEVENT/g) || []).length === 1 && /DTSTART;VALUE=DATE:20270123/.test(ic) && /SUMMARY:First open home\\, 11am/.test(ic) && /\r\n/.test(ic), 'an all-day event per dated step');
out.errs = errs; console.log(JSON.stringify(out, null, 1).replace('"errs": [\n ]', '"errs": []'));
