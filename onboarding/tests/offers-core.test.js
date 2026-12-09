// Unit tests for onboarding/src/offers-core.js: working days as the agreement defines them (weekends, the national holidays and
// their Monday rule, the 24 December to 5 January period and its LIM variant to 15 January, the provincial anniversary, Matariki,
// Easter computed), counting, the clause 1.3 rule for a chosen date, the condition list, and every date check and warning.
const path = require('path');
const O = require(path.join(__dirname, '..', 'src', 'offers-core.js'));
const errs = [], out = {};
const eq = (a, b, msg) => { if (JSON.stringify(a) !== JSON.stringify(b)) errs.push(`${msg}: got ${JSON.stringify(a)}, expected ${JSON.stringify(b)}`); };
const ok = (c, msg) => { if (!c) errs.push(msg); };

// Easter Sunday, computed
eq(['2024', '2025', '2026', '2027', '2028', '2029', '2030', '2031', '2035'].map(y => O.easterSunday(+y)), ['2024-03-31', '2025-04-20', '2026-04-05', '2027-03-28', '2028-04-16', '2029-04-01', '2030-04-21', '2031-04-13', '2035-03-25'], 'Easter Sundays');
// Matariki held as data, one per year, always a Friday
Object.entries(O.MATARIKI).forEach(([y, d]) => { ok(d.startsWith(y + '-') && O.dow(d) === 5, 'Matariki ' + y + ' is a Friday in its year'); });
eq([2026, 2027, 2028, 2029, 2030].map(y => O.MATARIKI[y]), ['2026-07-10', '2027-06-25', '2028-07-14', '2029-07-06', '2030-06-21'], 'Matariki dates for the next several years');
ok(!O.isWorkingDay('2026-07-10') && !O.isWorkingDay('2027-06-25') && !O.isWorkingDay('2028-07-14'), 'Matariki is not a working day');
ok(O.yearKnown(2026) && O.yearKnown(2035) && !O.yearKnown(2036), 'years covered by the Matariki data');
// Otago Anniversary Day: the Monday nearest 23 March
eq([2026, 2027, 2028, 2029, 2030, 2031].map(y => O.PROVINCES.otago.day(y)), ['2026-03-23', '2027-03-22', '2028-03-20', '2029-03-26', '2030-03-25', '2031-03-24'], 'Otago Anniversary Days');
ok(!O.isWorkingDay('2027-03-22', { province: 'otago' }) && O.isWorkingDay('2027-03-22', { province: 'southland' }), 'the anniversary day belongs to the province');
eq(O.notWorkingBecause('2027-03-22', { province: 'otago' }), 'Otago Anniversary Day', 'named');
eq(O.PROVINCES.southland.day(2027), '2027-03-30', 'Southland: Easter Tuesday');
eq(O.PROVINCES.canterbury.day(2026), '2026-11-13', 'Christchurch Show Day 2026');
eq(O.PROVINCES.wellington.day(2027), '2027-01-25', 'Wellington Anniversary 2027');
eq(O.PROVINCES.auckland.day(2027), '2027-02-01', 'Auckland Anniversary 2027');
eq(O.PROVINCES.south_canterbury.day(2026), '2026-09-28', 'South Canterbury 2026');
// national days and the Monday rule (Waitangi and Anzac only)
eq(['2026-02-06', '2026-04-03', '2026-04-06', '2026-04-25', '2026-04-27', '2026-06-01', '2026-10-26'].map(d => O.isWorkingDay(d)), [false, false, false, false, false, false, false], 'national days 2026 (Anzac on a Saturday: Monday 27th too)');
ok(O.isWorkingDay('2026-04-28'), 'the Tuesday after the Anzac Monday is a working day');
ok(!O.isWorkingDay('2027-02-08') && !O.isWorkingDay('2027-04-26'), '2027: Waitangi (Saturday) and Anzac (Sunday) move to Monday');
eq(O.notWorkingBecause('2027-02-08'), 'Waitangi Day (Monday after)', 'Waitangi Monday named');
ok(O.isWorkingDay('2027-06-08') && !O.isWorkingDay('2027-06-07') && !O.isWorkingDay('2027-10-25'), "2027 Sovereign's Birthday and Labour Day");
ok(!O.isWorkingDay('2022-09-26'), 'a day the Government declared (2022 memorial day)');
// the Christmas and New Year period
['2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01', '2027-01-04', '2027-01-05'].forEach(d => ok(!O.isWorkingDay(d), 'holiday period: ' + d));
ok(O.isWorkingDay('2026-12-23') && O.isWorkingDay('2027-01-06'), 'the days either side are working days');
ok(O.isWorkingDay('2027-01-06') && !O.isWorkingDay('2027-01-06', { lim: true }) && !O.isWorkingDay('2027-01-15', { lim: true }) && O.isWorkingDay('2027-01-18', { lim: true }), 'for the LIM date the period runs to 15 January');
ok(!O.isWorkingDay('2026-11-21') && !O.isWorkingDay('2026-11-22'), 'weekends');
// counting
eq(O.addWorkingDays('2026-11-23', 15), '2026-12-14', '15 working days from Monday 23 November 2026');
eq(O.addWorkingDays('2026-12-18', 15), '2027-01-21', '15 working days across the summer break');
eq(O.addWorkingDays('2026-12-18', 10, { lim: true }), '2027-01-26', 'LIM: 10 working days across the summer break');
eq(O.addWorkingDays('2026-03-20', 1), '2026-03-24', 'Otago Anniversary Day skipped (default province)');
eq(O.addWorkingDays('2026-04-02', 2), '2026-04-08', 'Easter skipped');
eq(O.addWorkingDays('2026-11-23', 0), '2026-11-23', 'zero days');
eq(O.countWorkingDays('2026-11-23', '2026-12-14'), 15, 'counted back');
eq(O.countWorkingDays('2026-12-18', '2027-01-21'), 15, 'counted back across the break');
eq(O.countWorkingDays('2026-12-14', '2026-11-23'), 0, 'nothing when the end is earlier');
for (let i = 1; i <= 60; i += 7) { const d = O.addWorkingDays('2026-11-23', i); eq(O.countWorkingDays('2026-11-23', d), i, 'round trip ' + i); }
// clause 1.3: a chosen day that is not a working day becomes the last working day before it
eq(O.onOrBefore('2026-12-26'), '2026-12-23', 'Boxing Day becomes 23 December');
eq(O.onOrBefore('2026-11-22'), '2026-11-20', 'Sunday becomes Friday');
eq(O.onOrBefore('2027-01-12', { lim: true }), '2026-12-23', 'LIM date in early January');
eq(O.onOrBefore('2026-11-24'), '2026-11-24', 'a working day stays');
// province from the address
eq(['12 Pine Hill Road, Dunedin', '3 Elm St, Invercargill', '9 Main Rd, Timaru', '1 Queen St, Auckland', 'Arrowtown', '4 Thames St, Oamaru'].map(O.provinceFor), ['otago', 'southland', 'south_canterbury', 'auckland', 'otago', 'otago'], 'province guesses');

// the condition list
const keys = O.CONDITIONS.map(c => c.key);
eq(O.CONDITIONS.filter(c => c.group === 'typical').map(c => c.key), ['builders', 'finance', 'lim', 'lawyer', 'electrical', 'technical'], 'typical group, in order');
eq(O.CONDITIONS.filter(c => c.group === 'other').map(c => c.key), ['toxicology', 'oia', 'land_act', 'sale', 'sdd'], 'other group');
eq(O.CONDITIONS.filter(c => c.source === 'reinz').map(c => c.key + ' ' + c.clause), ['builders 9.4', 'finance 9.1', 'lim 9.3', 'toxicology 9.5', 'oia 9.6', 'land_act 9.7'], 'REINZ conditions refer to their clause numbers');
ok(O.CONDITIONS.every(c => c.summary && c.summary.length < 240 && !/[–—]/.test(c.summary)), 'every condition has a short plain summary with no dashes');
ok(new Set(keys).size === keys.length, 'keys are unique');
const sdd = O.condInfo('sdd'); ok(sdd.group === 'other' && /plant or complex tenancies/.test(sdd.summary) && /commercial, lifestyle and farm/.test(sdd.summary), 'Specified Due Diligence: folded group, described for commercial, lifestyle and farms');
eq(O.wordingFor(O.condInfo('finance'), { finance: 'anything' }).kind, 'ref', 'REINZ wording is never shown, even if a table held some');
eq(O.wordingFor(O.condInfo('electrical'), {}), { kind: 'pending', text: 'Tim will confirm the exact wording with you.' }, 'no wording held yet');
eq(O.wordingFor(O.condInfo('electrical'), { electrical: '  Tim words  ' }), { kind: 'tim', text: 'Tim words' }, "Tim's own wording");
// deposit
ok(/Public Trust for NZ Real Estate Trust/.test(O.depositText(false)) && /10%/.test(O.depositText(false)), 'no KiwiSaver: NZ Real Estate Trust');
ok(/lawyer's trust account/.test(O.depositText(true)) && /21\.3/.test(O.depositText(true)), "KiwiSaver: the vendor's lawyer's trust account");

// date checks
const asAt = '2026-11-23';
let d = O.checkDates({ conditions: [{ key: 'finance', days: 10 }, { key: 'lim', date: '2026-12-11' }], settlement: { kind: 'relative', days: 15 }, kiwisaver: false }, { asAt });
eq([d.conditions[0].date, d.conditions[1].date, d.conditions[1].days], ['2026-12-07', '2026-12-11', 14], 'condition dates from days and from a date (and both shown)');
eq([d.lastCondition, d.confirmation, d.settlement, d.gapOk, d.problems.length, d.warnings.length], ['2026-12-11', '2026-12-11', '2027-01-14', true, 0, 0], 'relative settlement from confirmation');
d = O.checkDates({ conditions: [{ key: 'builders', days: 10 }], settlement: { kind: 'date', date: '2026-12-10' } }, { asAt });
eq([d.lastCondition, d.settlement, d.gapDays, d.gapOk], ['2026-12-07', '2026-12-10', 3, false], 'gap under a week');
ok(d.problems.some(p => p.kind === 'gap'), 'gap is a problem');
d = O.checkDates({ conditions: [{ key: 'builders', days: 10 }], settlement: { kind: 'date', date: '2026-12-14' } }, { asAt });
eq([d.gapDays, d.gapOk], [7, true], 'exactly a week is fine');
d = O.checkDates({ conditions: [{ key: 'builders', date: '2026-12-26' }], settlement: { kind: 'date', date: '2027-02-01' } }, { asAt });
eq([d.conditions[0].date, d.conditions[0].adjusted, d.conditions[0].notWorking.treatedAs], ['2026-12-26', false, '2026-12-23'], 'a chosen holiday stays exactly as chosen; the date it would be treated as is told');
d = O.checkDates({ conditions: [{ key: 'finance' }], settlement: { kind: 'relative', days: 15 } }, { asAt });
ok(d.problems.some(p => p.kind === 'cond_missing'), 'a ticked condition needs days or a date');
d = O.checkDates({ conditions: [{ key: 'finance', date: '2026-11-20' }], settlement: { kind: 'relative', days: 15 } }, { asAt });
ok(d.problems.some(p => p.kind === 'cond_past'), 'a condition date in the past');
d = O.checkDates({ conditions: [], settlement: {} }, { asAt }); ok(d.problems.some(p => p.kind === 'settle_missing'), 'settlement needed');
// KiwiSaver warnings: settlement under the threshold (a setting, default 15 working days), and the deposit due on the unconditional date
d = O.checkDates({ conditions: [{ key: 'finance', days: 10 }], settlement: { kind: 'date', date: '2026-12-18' }, kiwisaver: true }, { asAt });
eq([d.ksSettleDays, d.ksWarnSettle, d.ksWarnDeposit], [9, true, true], 'KiwiSaver: settlement 9 working days after confirmation');
ok(d.warnings.some(w => w.kind === 'ks_settle') && d.warnings.some(w => w.kind === 'ks_deposit' && /21\.1/.test(w.text) && /interest/.test(w.text)), 'both KiwiSaver warnings, the deposit one citing clause 21.1');
ok(!d.problems.some(p => /ks/.test(p.kind)), 'warnings do not block');
d = O.checkDates({ conditions: [{ key: 'finance', days: 10 }], settlement: { kind: 'date', date: '2026-12-18' }, kiwisaver: true }, { asAt, ksDays: 5 });
eq([d.ksWarnSettle, d.ksWarnDeposit], [false, true], 'threshold is a setting');
d = O.checkDates({ conditions: [{ key: 'finance', days: 10 }], settlement: { kind: 'relative', days: 15 }, kiwisaver: true }, { asAt });
eq(d.ksWarnSettle, false, 'the usual 15 working days is not warned');
d = O.checkDates({ conditions: [{ key: 'finance', days: 10 }], settlement: { kind: 'date', date: '2026-12-18' }, kiwisaver: false }, { asAt });
eq([d.ksWarnSettle, d.ksWarnDeposit, d.warnings.length], [false, false, 0], 'no KiwiSaver, no KiwiSaver warnings');
d = O.checkDates({ conditions: [], settlement: { kind: 'relative', days: 15 }, kiwisaver: true }, { asAt });
ok(d.warnings.some(w => w.kind === 'ks_deposit' && /no conditions/i.test(w.text)), 'unconditional: deposit due on signing');

// validation
const good = { email: 'buyer@example.com', phone: '021 555 0100', seen_docs: 'yes', sign: 'in_person', price: '650,000', kiwisaver: false, related: false, purchasers: [{ first: 'Aroha Mere', last: 'Smith', email: '', phone: '' }], conditions: [{ key: 'finance', days: 10 }], settlement: { kind: 'relative', days: 15 }, privacy: true };
eq(O.validate(good, { asAt }), [], 'a good offer');
eq(O.validate(Object.assign({}, good, { conditions: [{ key: 'technical', days: 10 }] }), { asAt }).map(e => e.field), ['c_technical'], 'technical report needs its kind');
eq(O.validate(Object.assign({}, good, { conditions: [{ key: 'sale', days: 20 }] }), { asAt }).map(e => e.field), ['sale_address'], 'sale of another property needs its address');
const gap = Object.assign({}, good, { conditions: [{ key: 'builders', days: 10 }], settlement: { kind: 'date', date: '2026-12-10' } });
eq(O.validate(gap, { asAt }).map(e => e.field), ['gap'], 'gap stops sending');
eq(O.validate(Object.assign({}, gap, { date_help: true }), { asAt }), [], "I need Tim's help with dates lets it through");
eq(O.validate(Object.assign({}, good, { purchasers: Array.from({ length: 13 }, () => ({ first: 'A', last: 'B' })) }), { asAt }).map(e => e.field), ['purchasers'], 'purchaser cap');
eq(O.validate(Object.assign({}, good, { privacy: false, kiwisaver: null }), { asAt }).map(e => e.field).sort(), ['kiwisaver', 'privacy'], 'KiwiSaver answer and privacy tick needed');
eq(O.conditionsLine(good), 'Finance', 'conditions line'); eq(O.conditionsLine({ conditions: [] }), 'No conditions (unconditional)', 'unconditional line');
// the price: digits, $ and commas, or 650k and $1.2m; anything else is refused; shown back in words
eq(['650000', '$650,000', '650k', '650K', '$1.2m', '1.25M', ' 1 200 000 ', '650000.50', '6.5 hundred', 'lots', '1.2.3', ''].map(x => { const n = O.parsePrice(x); return isNaN(n) ? 'NaN' : n; }), [650000, 650000, 650000, 650000, 1200000, 1250000, 1200000, 650000.5, 'NaN', 'NaN', 'NaN', 'NaN'], 'price reading');
eq([650000, 1200000, 1, 101, 1000001, 999999999, 650000.5].map(O.priceWords), ['six hundred and fifty thousand dollars', 'one million, two hundred thousand dollars', 'one dollar', 'one hundred and one dollars', 'one million and one dollars', 'nine hundred and ninety-nine million, nine hundred and ninety-nine thousand nine hundred and ninety-nine dollars', 'six hundred and fifty thousand dollars and fifty cents'], 'price in words');
eq(O.validate(Object.assign({}, good, { price: '650k' }), { asAt }), [], '650k is read');
eq(O.validate(Object.assign({}, good, { price: 'six fifty' }), { asAt }).map(e => e.text), ['Please type the price in numbers, for example 650000 or 650k.'], 'letters refused with a plain request');
// a date in the Christmas break that moves back onto today or earlier
ok(/falls in the Christmas break/.test(O.breakNote('2026-12-28')) && /Wed, 6 January 2027/.test(O.breakNote('2026-12-28')), 'break note names the first working day after');
ok(/15 January for the LIM date/.test(O.breakNote('2027-01-10', { lim: true })) && /Mon, 18 January 2027/.test(O.breakNote('2027-01-10', { lim: true })), 'LIM break runs to 15 January');
eq(O.breakNote('2026-12-22'), '', 'no note outside the break');
d = O.checkDates({ conditions: [{ key: 'finance', date: '2026-12-29' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-23' });
eq(d.problems.filter(p => p.kind === 'cond_past').map(p => p.text), ['Finance: Tuesday 29 December 2026 is not a working day (Christmas break, 24 December to 5 January). The agreement would treat it as Wednesday 23 December 2026, which is today. Please choose Wednesday 6 January 2027 or later.'], 'the stop: a break date the agreement would treat as today asks for another date, naming the first working day');
eq(d.conditions[0].date, '2026-12-29', 'and the date itself is not moved');
d = O.checkDates({ conditions: [{ key: 'finance', date: '2026-12-31' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-24' });
eq(d.problems.filter(p => p.kind === 'cond_past').map(p => p.text), ['Finance: Thursday 31 December 2026 is not a working day (Christmas break, 24 December to 5 January). The agreement would treat it as Wednesday 23 December 2026, which has already passed. Please choose Wednesday 6 January 2027 or later.'], 'the stop in the approved voice (treated as a day already passed)');
ok(!d.warnings.some(w => w.kind === 'cond_not_working'), 'a stopped date is not also warned');
eq(O.validate({ email: 'b@example.com', phone: '021 555 0100', seen_docs: 'yes', sign: 'in_person', price: '650000', kiwisaver: false, related: false, purchasers: [{ first: 'A', last: 'B' }], conditions: [{ key: 'finance', date: '2026-12-31' }], settlement: { kind: 'relative', days: 15 }, privacy: true }, { asAt: '2026-12-24' }).map(e => e.field), ['c_finance'], 'the stop stops sending');
d = O.checkDates({ conditions: [{ key: 'finance', days: 5 }], settlement: { kind: 'date', date: '2026-12-26' } }, { asAt: '2026-12-23' });
ok(d.problems.some(p => p.kind === 'settle_past' && /^Settlement: Saturday 26 December 2026 is not a working day \(Christmas break, 24 December to 5 January\)\. The agreement would treat it as Wednesday 23 December 2026, which is today\. Please choose Wednesday 6 January 2027 or later\.$/.test(p.text)), 'settlement: the same stop');
d = O.checkDates({ conditions: [{ key: 'finance', date: '2026-12-20' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-21' });
ok(d.problems.some(p => p.kind === 'cond_past' && p.text === 'The date for Finance needs to be after today.'), 'a chosen date itself today or earlier keeps the plain stop');

// ── a chosen date is NEVER moved (Tim, 8 December 2026: "I don't want dates moved automatically at all, just strong warnings") ──
const nw = (iso, o) => O.conditionDate({ key: (o && o.lim) ? 'lim' : 'finance', date: iso }, '2026-12-09', 'otago');
[['2027-01-30', 'a Saturday'], ['2027-02-06', 'Waitangi Day'], ['2027-03-22', 'Otago Anniversary Day'], ['2026-12-31', 'the break (finance)'], ['2027-01-12', 'the break (LIM)', { lim: true }], ['2027-01-06', 'a LIM date after 5 January', { lim: true }]].forEach(([iso, what, o]) => {
  const r = nw(iso, o); eq([r.date, r.adjusted, r.chosen], [iso, false, iso], 'never moved: ' + what); ok(!!r.notWorking, 'warned: ' + what); });
eq(nw('2027-01-06').notWorking, undefined, '6 January 2027 is a working day for finance: no warning');
eq(Object.assign({}, nw('2027-01-06', { lim: true }).notWorking), { chosen: '2027-01-06', why: { kind: 'break', name: 'Christmas break', end: 15, lim: true, limOnly: true }, treatedAs: '2026-12-23', next: '2027-01-18' }, "the LIM's warning facts: the break to 15 January, treated as, the first working day after");
eq(nw('2027-03-22').notWorking.why, { kind: 'holiday', name: 'Otago Anniversary Day', lim: false, limOnly: false }, 'a named public holiday');
// wording: a Monday-after holiday reads naturally (the labels are unchanged); "for the LIM" only when the date is a working day for
// every other condition (a weekday from 6 to 15 January); a LIM date on a weekend, a holiday or 24 December to 5 January is headed plainly
eq(O.notWorkingBecause('2027-02-08'), 'Waitangi Day (Monday after)', 'the holiday label other code relies on is unchanged');
eq([O.whySentence(nw('2027-02-08').notWorking), O.whySentence(nw('2027-04-26').notWorking)], ['It is the Monday after Waitangi Day, a public holiday.', 'It is the Monday after Anzac Day, a public holiday.'], 'Monday-after holidays in a natural sentence');
ok(/\(the Monday after Waitangi Day, a public holiday\)/.test(O.checkDates({ conditions: [{ key: 'finance', date: '2027-02-08' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2027-02-05' }).problems.map(p => p.text).join()), 'and in the stop');
eq(['2027-01-06', '2027-01-15', '2027-01-09', '2026-12-29', '2027-01-02', '2027-03-22'].map(x => O.dateWarning(nw(x, { lim: true }).notWorking, 'condition').heading),
  ['Wednesday 6 January 2027 is not a working day for the LIM', 'Friday 15 January 2027 is not a working day for the LIM', 'Saturday 9 January 2027 is not a working day', 'Tuesday 29 December 2026 is not a working day', 'Saturday 2 January 2027 is not a working day', 'Monday 22 March 2027 is not a working day'], 'the LIM heading: "for the LIM" only on a LIM-only weekday');
eq([O.dateWarning(nw('2026-12-29', { lim: true }).notWorking, 'condition').lines[0], O.dateWarning(nw('2027-01-09', { lim: true }).notWorking, 'condition').lines[0]], ['For the LIM condition, the Christmas break runs from 24 December to 15 January.', 'For the LIM condition, the Christmas break runs from 24 December to 15 January.'], 'a LIM date in the break still says the break runs to 15 January');
eq(O.timDateItem(nw('2026-12-29', { lim: true }).notWorking, 'LIM', '29 December 2026').heading, 'LIM: the date is not a working day', "Tim's heading stays");
eq([nw('2027-03-22').notWorking.treatedAs, nw('2027-03-22').notWorking.next], ['2027-03-19', '2027-03-23'], 'Otago Anniversary Day: treated as the Friday, the Tuesday after');
eq(nw('2027-01-02').notWorking.why.kind, 'break', 'a weekend inside the break is named as the break');
// the buyer's warning, in the approved words
let w = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-06' }, { key: 'lim', date: '2027-01-06' }], settlement: { kind: 'date', date: '2027-01-30' } }, { asAt: '2026-12-09' });
eq(w.conditions.map(c => c.date), ['2027-01-06', '2027-01-06'], 'a shared line-up date stays the same for every condition');
const lw = w.warnings.find(x => x.kind === 'cond_not_working');
eq([w.warnings.filter(x => x.kind === 'cond_not_working').length, lw.key, lw.heading, lw.lines], [1, 'lim', 'Wednesday 6 January 2027 is not a working day for the LIM', ['For the LIM condition, the Christmas break runs from 24 December to 15 January.',
  'Your date stays exactly as you chose it. Under the agreement (clause 1.3), a date that is not a working day would be treated as the last working day before it: Wednesday 23 December 2026. That is earlier than you may expect.',
  'If you need longer, choose Monday 18 January 2027 or later. You can ask your lawyer about this before you sign.']], 'only the LIM is warned on the shared date, in the approved words');
const sw = w.warnings.find(x => x.kind === 'settle_not_working');
eq([w.settlement, sw.heading, sw.lines], ['2027-01-30', 'Saturday 30 January 2027 is not a working day', ['It is a Saturday.', 'Your settlement date stays exactly as you chose it. Under the agreement (clause 1.3), it would be treated as the last working day before it: Friday 29 January 2027.', 'If that is not what you want, choose Monday 1 February 2027 or later. You can ask your lawyer about this before you sign.']], 'settlement on a Saturday: kept, warned in the approved words');
eq([w.settlementNotWorking.treatedAs, w.settlementAdjusted, w.problems.length], ['2027-01-29', undefined, 0], 'no settlementAdjusted; warnings never block');
ok(/^It is Otago Anniversary Day\.$/.test(O.dateWarning(nw('2027-03-22').notWorking, 'condition').lines[0]) && /^It falls in the Christmas break, 24 December to 5 January\.$/.test(O.dateWarning(nw('2026-12-31').notWorking, 'condition').lines[0]), 'the other reasons');
eq(O.fullDate('2027-01-06'), 'Wednesday 6 January 2027', 'full weekday and month');
// the cautious reading: gap and KiwiSaver from the latest a condition could fall (chosen) to the earliest settlement could fall (treated as)
w = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-22' }], settlement: { kind: 'date', date: '2027-01-30' }, kiwisaver: true }, { asAt: '2026-12-09' });
eq([w.lastCondition, w.confirmation, w.settlement, w.settlementTreatedAs, w.gapDays, w.gapOk], ['2027-01-22', '2027-01-22', '2027-01-30', '2027-01-29', 7, true], 'gap: Friday to a Saturday settlement treated as the Friday after, exactly a week');
w = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-24' }], settlement: { kind: 'date', date: '2027-01-31' } }, { asAt: '2026-12-09' });
eq([w.lastCondition, w.gapDays, w.gapOk], ['2027-01-24', 5, false], 'gap: a Sunday condition (latest: as chosen) to a Sunday settlement (earliest: the Friday) is under a week');
ok(w.problems.some(p => p.kind === 'gap' && /which the agreement would treat as Fri, 29 January 2027/.test(p.text)), 'the gap problem says what settlement would be treated as');
w = O.checkDates({ conditions: [{ key: 'finance', days: 5 }], settlement: { kind: 'date', date: '2027-01-09' }, kiwisaver: true }, { asAt: '2026-12-21' });
eq([w.confirmation, w.settlementTreatedAs, w.ksSettleDays, w.ksWarnSettle], ['2027-01-08', '2027-01-08', 0, true], 'KiwiSaver: counted to the earliest settlement could fall');
// the counting base (one switch, COUNT_FROM_TREATED_AS): a date counted FROM a chosen date that is not a working day counts from the date
// the agreement would treat it as, exactly as main did (reviewer's measurements, 9 December 2026)
ok(O.COUNTING.fromTreatedAs === true, 'the counting base follows the clause 1.3 reading');
w = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-06' }, { key: 'finance', after: 'lim', days: 5 }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' });
eq([w.conditions[0].date, w.conditions[1].date, w.conditions[1].from], ['2027-01-06', '2027-01-12', '2027-01-06'], 'finance 5 working days after a LIM chosen for 6 January 2027: at the latest 12 January 2027 (as main), the LIM shown as chosen');
w = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-11' }], settlement: { kind: 'relative', days: 10 } }, { asAt: '2026-12-09' });
eq([w.lastCondition, w.confirmation, w.countBase, w.settlement, w.settlementTreatedAs], ['2027-01-11', '2027-01-11', '2026-12-23', '2027-01-19', '2027-01-19'], 'settlement 10 working days after unconditional, LIM chosen 11 January 2027: 19 January 2027 (as main); unconditional still shown as chosen');
eq([w.gapDays, w.gapOk], [27, true], 'a relative settlement: the gap runs from the base it was counted from (as main)');
eq([O.countFromIso('2027-01-06', { lim: true }), O.countFromIso('2027-01-06'), O.countFromIso('2027-01-30')], ['2026-12-23', '2027-01-06', '2027-01-29'], 'countFromIso: the treated-as date only when not a working day');
// a RELATIVE settlement: the gap and the KiwiSaver count are measured from the same base the settlement was counted from (reviewer, round 2)
const rel = days => O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-15' }], settlement: { kind: 'relative', days }, kiwisaver: true }, { asAt: '2026-12-09' });
w = rel(10); eq([w.settlement, w.countBase, w.gapDays, w.gapOk, w.ksSettleDays, w.ksWarnSettle, w.problems.length], ['2027-01-19', '2026-12-23', 27, true, 10, true, 0], 'LIM chosen Friday 15 January 2027, settlement 10 working days after: 19 January, gap 27 days and a count of 10 (as main), no stop');
ok(w.warnings.some(x => x.kind === 'ks_settle' && /^Settlement is 10 working days after/.test(x.text)), 'the KiwiSaver warning says the settlement\'s own 10 working days');
eq(w.settlementCountedFrom, 'Counted from Wednesday 23 December 2026, the date the agreement would treat the LIM date as.', 'and says what it was counted from');
w = rel(3); eq([w.settlement, w.gapDays, w.ksSettleDays, w.problems.some(p => p.kind === 'gap')], ['2027-01-08', 16, 3, false], 'with 3 working days: 8 January, gap 16 (never negative), count 3');
// a CHOSEN settlement date keeps the cautious reading: latest chosen condition date to the settlement's treated-as date
w = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-15' }], settlement: { kind: 'date', date: '2027-01-23' }, kiwisaver: true }, { asAt: '2026-12-09' });
eq([w.settlementTreatedAs, w.gapDays, w.gapOk, w.ksSettleDays], ['2027-01-22', 7, true, 5], 'a chosen Saturday settlement: from the chosen LIM date (15 January) to the Friday it would be treated as');
ok(w.settlementCountedFrom === undefined, 'no "counted from" line for a chosen settlement');
// "after" a chosen not-working date: the counted-from line
w = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-12' }, { key: 'finance', after: 'lim', days: 2 }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' });
eq([w.conditions[1].date, w.conditions[1].countedFrom], ['2027-01-07', 'Counted from Wednesday 23 December 2026, the date the agreement would treat the LIM date as.'], 'finance 2 working days after a LIM chosen for 12 January: 7 January, with the line saying why');
ok(O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-19' }, { key: 'finance', after: 'lim', days: 2 }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' }).conditions[1].countedFrom === undefined, 'no line when the base is a working day');
// the switch off: both readings coincide (chosen dates throughout); the switch is read at each call
O.COUNTING.fromTreatedAs = false;
try {
  w = rel(10); eq([w.settlement, w.countBase, w.gapDays, w.ksSettleDays, w.settlementCountedFrom], ['2027-01-29', '2027-01-15', 14, 10, undefined], 'switch off: counted from the chosen 15 January; gap and count from it too');
  w = rel(3); eq([w.settlement, w.gapDays, w.ksSettleDays, w.problems.some(p => p.kind === 'gap')], ['2027-01-20', 5, 3, true], 'switch off, 3 working days: gap 5, a gap problem');
  w = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-15' }], settlement: { kind: 'date', date: '2027-01-23' }, kiwisaver: true }, { asAt: '2026-12-09' });
  eq([w.gapDays, w.ksSettleDays], [7, 5], 'switch off: a chosen settlement reads the same');
  eq(O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-12' }, { key: 'finance', after: 'lim', days: 2 }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' }).conditions[1].date, '2027-01-14', 'switch off: "after" counts from the chosen date');
} finally { O.COUNTING.fromTreatedAs = true; }
// calculated dates are unchanged
eq(O.conditionDate({ key: 'lim', days: 3 }, '2026-12-21', 'otago'), { date: '2027-01-18', days: 3, adjusted: false }, 'a LIM date from working days: still calculated across the break');
eq(O.conditionDate({ key: 'finance', days: 3 }, '2026-12-21', 'otago'), { date: '2027-01-06', days: 3, adjusted: false }, 'finance from working days: still calculated');
// ── condition timing (Tim, 24 November 2026): working days, a date, or working days after another condition ──
// old offers ({days} and {date}) read exactly as before
eq(['days', 'date', 'after', 'days'].map((m, i) => O.condMode([{ key: 'finance', days: 10 }, { key: 'lim', date: '2026-12-11' }, { key: 'lim', after: 'finance', days: 3 }, { key: 'x', after: '', days: 2 }][i])), ['days', 'date', 'after', 'days'], 'the three modes (an empty after is working days)');
eq(O.conditionDate({ key: 'finance', days: 10 }, asAt, 'otago'), { date: '2026-12-07', days: 10, adjusted: false }, 'old {days}: unchanged');
eq(O.conditionDate({ key: 'lim', date: '2026-12-11' }, asAt, 'otago'), { date: '2026-12-11', days: 14, adjusted: false, chosen: '2026-12-11' }, 'old {date}: unchanged');
eq(O.conditionDate({ key: 'lim', after: 'finance', days: 3 }, asAt, 'otago'), null, 'after, without the other conditions: no date guessed');
// a chain: builders 10 working days, finance 5 after builders, LIM 3 after finance (the LIM rule runs to 15 January)
const chain = [{ key: 'builders', days: 10 }, { key: 'finance', after: 'builders', days: 5 }, { key: 'lim', after: 'finance', days: 3 }];
d = O.checkDates({ conditions: chain, settlement: { kind: 'relative', days: 15 }, kiwisaver: false }, { asAt: '2026-12-01' });
eq(d.conditions.map(c => [c.key, c.mode, c.date, !!c.latest]), [['builders', 'days', '2026-12-15', false], ['finance', 'after', '2026-12-22', true], ['lim', 'after', '2027-01-19', true]], 'after: the other condition\'s date (worst case) plus its own working days');
eq([d.conditions[2].n, d.conditions[2].after, d.conditions[2].from], [3, 'finance', '2026-12-22'], 'what it waits for, and from when');
eq([d.lastCondition, d.confirmation, d.settlement, d.problems.length], ['2027-01-19', '2027-01-19', '2027-02-10', 0], 'the last condition is the chain\'s end, and settlement counts from it');
// the LIM's own rule in a chain: 3 LIM working days after 22 December are 23 December, 18 and 19 January; finance after the LIM uses its own rule
eq(O.conditionDate({ key: 'lim', after: 'finance', days: 3 }, '2026-12-01', 'otago', [{ key: 'finance', date: '2026-12-22' }, { key: 'lim', after: 'finance', days: 3 }]).date, '2027-01-19', 'LIM after another: its working days run to 15 January');
eq(O.conditionDate({ key: 'finance', after: 'lim', days: 3 }, '2026-12-01', 'otago', [{ key: 'lim', date: '2026-12-22' }, { key: 'finance', after: 'lim', days: 3 }]).date, '2027-01-07', 'finance after the LIM: its own rule (23 December, then 6 and 7 January)');
// the one-week gap and the KiwiSaver warning follow the chain's end
d = O.checkDates({ conditions: chain, settlement: { kind: 'date', date: '2027-01-22' }, kiwisaver: true }, { asAt: '2026-12-01' });
eq([d.gapDays, d.gapOk, d.problems.some(p => p.kind === 'gap')], [3, false, true], 'the gap is measured from the latest date in the chain');
ok(d.ksWarnSettle && d.ksSettleDays === 3, 'KiwiSaver: settlement counted from the chain\'s end');
d = O.checkDates({ conditions: chain, settlement: { kind: 'date', date: '2027-01-26' } }, { asAt: '2026-12-01' }); eq([d.gapDays, d.gapOk], [7, true], 'a week after the chain\'s end is fine');
// chains that can't be: itself, not on the offer, loops, too long, no days
const kinds = cs => cs.map(c => (O.chainProblem(cs, c.key) || {}).kind || '');
eq(kinds([{ key: 'finance', after: 'finance', days: 2 }]), ['self'], 'waits for itself');
eq(kinds([{ key: 'finance', after: 'lim', days: 2 }]), ['missing'], 'waits for a condition not on the offer');
eq(kinds([{ key: 'finance', after: 'lim', days: 2 }, { key: 'lim', after: 'finance', days: 2 }]), ['loop', 'loop'], 'two waiting for each other');
eq(kinds([{ key: 'finance', after: 'lim', days: 2 }, { key: 'lim', after: 'builders', days: 2 }, { key: 'builders', after: 'finance', days: 2 }]), ['loop', 'loop', 'loop'], 'three in a ring');
ok(/Finance, LIM \(council report\) and Builder's report wait for each other/.test(O.chainProblem([{ key: 'finance', after: 'lim', days: 2 }, { key: 'lim', after: 'builders', days: 2 }, { key: 'builders', after: 'finance', days: 2 }], 'finance').text), 'a loop is named plainly');
const four = [{ key: 'builders', days: 4 }, { key: 'finance', after: 'builders', days: 1 }, { key: 'lim', after: 'finance', days: 1 }, { key: 'electrical', after: 'lim', days: 1 }, { key: 'technical', after: 'electrical', days: 1 }];
eq(kinds(four), ['', '', '', '', 'deep'], 'three steps in a row are fine, four are too many');
eq(O.MAX_CHAIN, 3, 'the longest chain');
d = O.checkDates({ conditions: [{ key: 'finance', after: 'lim', days: 2 }, { key: 'lim', after: 'finance', days: 2 }], settlement: { kind: 'relative', days: 15 } }, { asAt });
ok(d.problems.filter(p => p.kind === 'cond_chain' && p.chain === 'loop').length === 2 && d.conditions.every(c => !c.date), 'a loop: a problem for each, and no dates');
d = O.checkDates({ conditions: [{ key: 'builders' }, { key: 'finance', after: 'builders', days: 2 }], settlement: { kind: 'relative', days: 15 } }, { asAt });
ok(d.problems.some(p => p.key === 'finance' && p.kind === 'cond_chain' && /needs its own working days or a date first/.test(p.text)), 'waiting for a condition with no timing yet');
d = O.checkDates({ conditions: [{ key: 'builders', days: 3 }, { key: 'finance', after: 'builders' }], settlement: { kind: 'relative', days: 15 } }, { asAt });
ok(d.problems.some(p => p.key === 'finance' && p.kind === 'cond_missing' && /Add the working days for Finance/.test(p.text)), 'after needs its working days');
// validation: the chain is checked even when dates are skipped (the server's own check)
eq(O.validate(Object.assign({}, good, { conditions: chain }), { asAt }), [], 'a good chain passes');
eq(O.validate(Object.assign({}, good, { conditions: [{ key: 'finance', after: 'lim', days: 2 }, { key: 'lim', after: 'finance', days: 2 }] }), { asAt }).map(e => e.field), ['c_finance', 'c_lim'], 'a loop stops sending');
eq(O.validate(Object.assign({}, good, { conditions: [{ key: 'finance', after: 'lim', days: 2 }] }), { asAt, skipDates: true }).map(e => e.field), ['c_finance'], 'a missing target is refused without the dates');
eq(O.validate(Object.assign({}, good, { conditions: [{ key: 'builders', days: 3 }, { key: 'finance', after: 'builders' }] }), { asAt, skipDates: true }).map(e => e.text), ['Add the working days for Finance.'], 'after without days, without the dates');
eq(O.validate(Object.assign({}, good, { line_up: 'yes' }), { asAt }).map(e => e.field), ['conditions'], 'line_up is true or false');
// "Confirm all conditions on the same day": one timing for all, nothing else changed, and not forced
const mixed = [{ key: 'builders', days: 10, detail: '' }, { key: 'finance', after: 'builders', days: 5 }, { key: 'technical', date: '2026-12-11', detail: 'Roof' }];
const lu = O.lineUp(mixed, { days: 10 });
eq(lu.map(c => [c.key, c.days, c.date, 'after' in c]), [['builders', 10, '', false], ['finance', 10, '', false], ['technical', 10, '', false]], 'lined up on working days (a waiting condition no longer waits)');
eq(lu[2].detail, 'Roof', 'other details kept');
eq(O.lineUp(mixed, { date: '2026-12-18' }).map(c => c.date + '/' + c.days), ['2026-12-18/', '2026-12-18/', '2026-12-18/'], 'lined up on a date');
eq(mixed[1].after, 'builders', 'the offer given is not changed');
eq([O.sameTiming(lu), O.sameTiming(O.lineUp(mixed, { date: '2026-12-18' })), O.sameTiming(mixed), O.sameTiming([])], ['days:10', 'date:2026-12-18', '', ''], 'whether they are all on one timing');
const lu2 = O.lineUp(mixed, { days: 10 }); lu2[0].days = 12; eq(O.sameTiming(lu2), '', 'each can still be changed afterwards');
d = O.checkDates({ conditions: O.lineUp([{ key: 'finance' }, { key: 'lim' }], { days: 10 }), settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-10' });
eq(d.conditions.map(c => c.date), ['2027-01-06', '2027-01-18'], 'same working days over summer: the LIM date is later (its rule runs to 15 January)');
// the plain timing for the buyer, and the words for a condition in a sentence
eq([O.timingPlain({ key: 'finance', days: 10 }), O.timingPlain({ key: 'finance', days: 1 }), O.timingPlain({ key: 'finance', date: '2026-12-11' }), O.timingPlain({ key: 'lim', after: 'finance', days: 3 })],
  ['within 10 working days of the date of the agreement', 'within 1 working day of the date of the agreement', 'by Fri, 11 December 2026', 'within 3 working days after Finance is satisfied or waived'], 'timing in plain words');
eq([O.nounFor('finance'), O.nounFor('builders'), O.nounFor('custom')], ['finance condition', 'building report condition', "purchaser's own condition"], 'a condition named in a sentence');
ok(Object.values(O.NOUNS).concat(O.CONDITIONS.map(c => O.timingPlain({ key: 'x', after: c.key, days: 2 }))).every(t => !/[–—]/.test(t)), 'no dashes in the timing words');
out.checked = 'done';
console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
