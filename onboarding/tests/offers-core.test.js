// Unit tests for onboarding/src/offers-core.js: working days as the agreement defines them (weekends, the national holidays and
// their Monday rule, the 24 December to 5 January period and its LIM variant to 15 January, the provincial anniversary, Matariki,
// Easter computed), counting, refusing a chosen date that breaks the rules (never moved), the condition list, and every date check and warning.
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
// onOrBefore: the last working day on or before a date (only to find the earlier date a refusal offers; a chosen date is never moved)
eq(O.onOrBefore('2026-12-26'), '2026-12-23', 'Boxing Day: 23 December is the working day before');
eq(O.onOrBefore('2026-11-22'), '2026-11-20', 'Sunday: the Friday before');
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
eq([d.conditions[0].date, d.problems.filter(p => p.kind === 'cond_not_working').map(p => p.key)], ['2026-12-26', ['builders']], 'a chosen holiday is refused (a stop), never moved');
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
ok(O.breakNote === undefined, 'the unused break note is gone');
// ── Tim, 9 December 2026 (4:03pm to 4:06pm): chosen dates must be working days, and settlement later than the last condition date.
// A date that breaks either rule is refused (a stop): never moved, and the person picks from the nearest dates that work ──
const cd = (iso, key) => O.checkDates({ conditions: [{ key, date: iso }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' });
const refusedKeys = d => d.problems.filter(p => O.REFUSED.includes(p.kind)).map(p => p.kind + ':' + p.key);
// R1: a condition date that is not a working day for its own condition is refused
[['2027-01-30', 'finance', 'a Saturday'], ['2027-02-06', 'finance', 'Waitangi Day'], ['2027-02-08', 'finance', 'the Monday after Waitangi Day'], ['2027-03-22', 'finance', 'Otago Anniversary Day'],
  ['2026-12-30', 'finance', '30 December'], ['2027-01-06', 'lim', '6 January for the LIM'], ['2027-01-15', 'lim', '15 January for the LIM']].forEach(([iso, key, what]) => {
  const d = cd(iso, key); eq([refusedKeys(d), d.conditions[0].date], [['cond_not_working:' + key], iso], 'R1 refused, never moved: ' + what); });
eq(refusedKeys(cd('2027-01-06', 'finance')), [], 'R1: 6 January 2027 is accepted for finance');
eq(refusedKeys(cd('2027-01-18', 'lim')), [], 'R1: 18 January 2027 is accepted for the LIM');
// the refusal's words and options (the nearest working day after; the one before only when it is still after today)
let rf = cd('2027-01-06', 'lim').problems.find(p => p.kind === 'cond_not_working');
eq([rf.heading, rf.lines, rf.options, rf.text], ['Wednesday 6 January 2027 is not a working day for the LIM', ['For the LIM condition, the Christmas break runs from 24 December to 15 January.', 'Dates on the agreement need to be working days, so please choose another date.'],
  ['2027-01-18', '2026-12-23'], 'LIM: Wednesday 6 January 2027 is not a working day for the LIM. Please choose another date.'], 'the LIM refusal, in the approved words, with both nearest dates');
eq(rf.timText, 'LIM: Wednesday 6 January 2027 is not a working day for the LIM. Choose a working day before drafting: Monday 18 January 2027 or later, or Wednesday 23 December 2026 or earlier.', "Tim's line before drafting");
rf = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-06' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-23' }).problems.find(p => p.kind === 'cond_not_working');
eq(rf.options, ['2027-01-18'], 'no earlier option when it is not after today (23 December, as at 23 December)');
eq(cd('2027-02-08', 'finance').problems.find(p => p.kind === 'cond_not_working').lines[0], 'It is the Monday after Waitangi Day, a public holiday.', 'the Monday-after wording');
eq(cd('2027-03-22', 'finance').problems.find(p => p.kind === 'cond_not_working').options, ['2027-03-23', '2027-03-19'], 'Otago Anniversary Day: the Tuesday after, or the Friday before');
eq(['2027-01-06', '2027-01-15', '2027-01-09', '2026-12-29', '2027-01-02'].map(x => cd(x, 'lim').problems.find(p => p.kind === 'cond_not_working').heading),
  ['Wednesday 6 January 2027 is not a working day for the LIM', 'Friday 15 January 2027 is not a working day for the LIM', 'Saturday 9 January 2027 is not a working day', 'Tuesday 29 December 2026 is not a working day', 'Saturday 2 January 2027 is not a working day'], '"for the LIM" only on a LIM-only weekday');
eq(O.notWorkingBecause('2027-02-08'), 'Waitangi Day (Monday after)', 'the holiday label other code relies on is unchanged');
eq(O.fullDate('2027-01-06'), 'Wednesday 6 January 2027', 'full weekday and month');
// R1 settlement: a chosen settlement date that is not a working day is refused; options later than the last condition and today
let sd = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-11' }], settlement: { kind: 'date', date: '2027-01-30' } }, { asAt: '2026-12-09' });
rf = sd.problems.find(p => p.kind === 'settle_not_working');
eq([sd.settlement, rf.heading, rf.lines, rf.options], ['2027-01-30', 'Saturday 30 January 2027 is not a working day', ['It is a Saturday.', 'Settlement needs to be on a working day, so please choose another date.'], ['2027-02-01', '2027-01-29']], 'a Saturday settlement refused, with both options');
sd = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-29' }], settlement: { kind: 'date', date: '2027-01-30' } }, { asAt: '2026-12-09' });
eq([sd.problems.find(p => p.kind === 'settle_not_working').options, sd.problems.find(p => p.kind === 'settle_not_working').optionNotes], [['2027-02-05', '2027-02-01'], { '2027-02-01': 'Less than a week after your last condition date, so Tim will need to approve it.' }], 'no earlier option when it is not later than the last condition date; the week date first');
// R2: settlement must be later than the last condition date (on, before: refused; one day after: accepted, with the gap problem)
const r2 = s => O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-18' }], settlement: { kind: 'date', date: s } }, { asAt: '2026-12-09' });
eq([refusedKeys(r2('2027-01-18')), refusedKeys(r2('2027-01-15')), refusedKeys(r2('2027-01-19'))], [['settle_before:settlement'], ['settle_before:settlement'], []], 'R2: on and before refused, the day after accepted');
rf = r2('2027-01-18').problems.find(p => p.kind === 'settle_before');
eq([rf.heading, rf.lines, rf.options], ['Settlement needs to be after your last condition date', ['Your last condition date is Monday 18 January 2027. Settlement is usually at least a week after that.'], ['2027-01-25']], 'R2 refusal: the first working day at least a week after');
ok(!r2('2027-01-18').problems.some(p => p.kind === 'gap'), 'R2: no gap problem as well');
// R3 unchanged: 1 to 6 days is the gap problem (the help tick lets it through); 7 or more is clean
eq([1, 2, 3, 4].map(n => { const d = r2(O.addWorkingDays('2027-01-18', n)); return [d.gapDays, d.problems.map(p => p.kind).join()]; }), [[1, 'gap'], [2, 'gap'], [3, 'gap'], [4, 'gap']], 'R3: 1 to 4 days, the gap problem only');
eq([r2('2027-01-25').gapDays, r2('2027-01-25').problems.length], [7, 0], 'R3: a week is clean');
// R4: the help tick passes only the gap; never a refused date
const good2 = { email: 'b@example.com', phone: '021 555 0100', seen_docs: 'yes', sign: 'in_person', price: '650000', kiwisaver: false, related: false, purchasers: [{ first: 'A', last: 'B' }], privacy: true, date_help: true };
eq(O.validate(Object.assign({}, good2, { conditions: [{ key: 'lim', date: '2027-01-18' }], settlement: { kind: 'date', date: '2027-01-20' } }), { asAt: '2026-12-09' }), [], 'R4: the help tick lets a short gap through');
eq(O.validate(Object.assign({}, good2, { conditions: [{ key: 'lim', date: '2027-01-06' }], settlement: { kind: 'date', date: '2027-01-25' } }), { asAt: '2026-12-09' }).map(e => e.field), ['c_lim'], 'R4: but never a refused condition date');
eq(O.validate(Object.assign({}, good2, { conditions: [{ key: 'lim', date: '2027-01-18' }], settlement: { kind: 'date', date: '2027-01-30' } }), { asAt: '2026-12-09' }).map(e => e.field), ['settlement'], 'R4: nor a refused settlement date');
eq(O.validate(Object.assign({}, good2, { conditions: [{ key: 'lim', date: '2027-01-18' }], settlement: { kind: 'date', date: '2027-01-18' } }), { asAt: '2026-12-09' }).map(e => e.field), ['settlement'], 'R4: nor settlement on the last condition date');
// R6 line-up: one shared date must work for every ticked condition
const luR = O.lineUpRefusal([{ key: 'finance' }, { key: 'lim' }], '2027-01-06', { asAt: '2026-12-09' });
eq([luR.heading, luR.fails, luR.options], ['Wednesday 6 January 2027 is not a working day for the LIM', ['lim'], ['2027-01-18', '2026-12-23']], 'line-up: refused, naming the LIM, with dates that work for all');
eq([O.lineUpRefusal([{ key: 'finance' }, { key: 'builders' }], '2027-01-06', { asAt: '2026-12-09' }), O.lineUpRefusal([{ key: 'finance' }, { key: 'lim' }], '2027-01-18', { asAt: '2026-12-09' })], [null, null], 'line-up: a date that works for all is fine');
eq(O.lineUpRefusal([{ key: 'finance' }, { key: 'lim' }], '2027-01-09', { asAt: '2026-12-09' }).heading, 'Saturday 9 January 2027 is not a working day', 'line-up on a Saturday: headed plainly');
// R9: counts start from the chosen date, as on main; no switch, no "counted from", no treated-as
ok(O.COUNTING === undefined && O.countFrom === undefined && O.countFromIso === undefined, 'the counting switch is gone');
let w = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-18' }, { key: 'finance', after: 'lim', days: 2 }], settlement: { kind: 'relative', days: 10 }, kiwisaver: true }, { asAt: '2026-12-09' });
eq([w.conditions[1].date, w.conditions[1].countedFrom, w.lastCondition, w.settlement, w.settlementTreatedAs, w.gapDays, w.ksSettleDays], ['2027-01-20', undefined, '2027-01-20', '2027-02-03', undefined, 14, 10], 'counted from chosen working days, exactly as main');
w = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-22' }], settlement: { kind: 'date', date: '2027-01-27' }, kiwisaver: true }, { asAt: '2026-12-09' });
eq([w.gapDays, w.gapOk, w.ksSettleDays], [5, false, 3], 'the gap and the KiwiSaver count: latest condition date to settlement, as main');
// ── review round (9 December 2026): the offered dates never break another rule ──
// a condition with a chosen settlement date: only dates before it; one under a week before settlement says so, after any that leave a week
let rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-09' }], settlement: { kind: 'date', date: '2027-01-11' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'cond_not_working');
eq([rv.options, rv.optionNotes], [['2027-01-08'], { '2027-01-08': 'Less than a week before settlement, so Tim will need to approve it.' }], 'finance on Saturday 9 January with settlement Monday 11 January: never "Use Monday 11 January"; Friday 8 January, said to be under a week');
rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-09' }], settlement: { kind: 'date', date: '2027-02-10' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'cond_not_working');
eq([rv.options, rv.optionNotes], [['2027-01-11', '2027-01-08'], {}], 'with settlement well after: both, no note');
rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-09' }], settlement: { kind: 'date', date: '2027-01-08' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'cond_not_working');
eq([rv.options, rv.optionNotes], [['2027-01-07'], { '2027-01-07': 'Less than a week before settlement, so Tim will need to approve it.' }], 'nothing near qualifies: the last working day before settlement, said to be under a week (never on or after settlement)');
rv = O.checkDates({ conditions: [{ key: 'lim', date: '2027-01-09' }], settlement: { kind: 'date', date: '2027-01-11' } }, { asAt: '2026-12-23' }).problems.find(p => p.kind === 'cond_not_working');
eq([rv.options, rv.lines[2]], [[], 'No working day for the LIM condition falls between today and your settlement date (Monday 11 January 2027), so you need a later settlement date, or a different timing for this condition (working days, or after another condition).'], 'as at 23 December, LIM on Saturday 9 January, settlement 11 January: no button, and the box says plainly why');
rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-16' }], settlement: { kind: 'date', date: '2027-01-20' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'cond_not_working');
eq([rv.options, rv.optionNotes], [['2027-01-18', '2027-01-15'], { '2027-01-18': 'Less than a week before settlement, so Tim will need to approve it.', '2027-01-15': 'Less than a week before settlement, so Tim will need to approve it.' }], 'both under a week: both offered, both say so');
// settlement: the first working day a week after the last condition comes first when the nearest dates are under a week
rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-14' }], settlement: { kind: 'date', date: '2027-01-16' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'settle_not_working');
eq([rv.options, rv.optionNotes], [['2027-01-21', '2027-01-18', '2027-01-15'], { '2027-01-18': 'Less than a week after your last condition date, so Tim will need to approve it.', '2027-01-15': 'Less than a week after your last condition date, so Tim will need to approve it.' }], 'last condition 14 January, settlement Saturday 16 January: Thursday 21 January first, the nearer two said to be under a week');
rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-14' }], settlement: { kind: 'date', date: '2027-01-15' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'settle_not_working');
eq(rv, undefined, '15 January is a working day: not refused (the gap applies)');
rv = O.checkDates({ conditions: [{ key: 'finance', date: '2027-01-14' }], settlement: { kind: 'date', date: '2027-02-13' } }, { asAt: '2026-12-09' }).problems.find(p => p.kind === 'settle_not_working');
eq([rv.options, rv.optionNotes], [['2027-02-15', '2027-02-12'], {}], 'far from the last condition: the nearest two, no week option, no note');
// every option is after today and not itself refused
[['finance', '2027-01-09'], ['lim', '2027-01-06'], ['lim', '2027-01-09'], ['finance', '2027-03-22']].forEach(([k, iso]) => { const p = O.checkDates({ conditions: [{ key: k, date: iso }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' }).problems.find(x => x.kind === 'cond_not_working');
  ok(p.options.every(x => x > '2026-12-09' && O.isWorkingDay(x, { lim: k === 'lim' })), 'options work: ' + k + ' ' + iso); });
// heldRefusals: a held date that is not a working day is caught even after it has passed (the drafting backstop)
eq(O.heldRefusals({ conditions: [{ key: 'finance', date: '2026-12-05' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' }).map(p => p.kind + ':' + p.key + ':' + p.options.join()), ['cond_not_working:finance:2026-12-10'], 'a passed Saturday is still held, offering only a date after today');
eq(O.heldRefusals({ conditions: [{ key: 'finance', date: '2026-12-01' }], settlement: { kind: 'date', date: '2026-12-05' } }, { asAt: '2026-12-09' }).map(p => p.kind), ['settle_not_working'], 'a passed Saturday settlement too');
eq(O.heldRefusals({ conditions: [{ key: 'finance', date: '2026-12-04' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' }), [], 'a passed working day is not a held refusal');
eq(O.heldRefusals({ conditions: [{ key: 'lim', date: '2027-01-06' }], settlement: { kind: 'date', date: '2027-01-30' } }, { asAt: '2026-12-09' }).map(p => p.kind).sort(), ['cond_not_working', 'settle_not_working'], 'both held');
ok(/^LIM: Wednesday 6 January 2027 is not a working day\. Nothing has been changed; check it with the lawyers\.$/.test(O.heldRefusals({ conditions: [{ key: 'lim', date: '2027-01-06' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-09' })[0].note), 'the plain note for a closed offer');
// holidays in natural sentences
const hs = iso => O.whySentence(O.notWorkingInfo(iso));
eq([hs('2027-06-25'), hs('2027-06-07'), hs('2027-03-26'), hs('2027-10-25'), hs('2027-04-26')], ['It is the Matariki public holiday.', "It is the Sovereign's Birthday holiday.", 'It is Good Friday.', 'It is Labour Day.', 'It is the Monday after Anzac Day, a public holiday.'], 'each holiday reads naturally');
// calculated dates are unchanged
eq(O.conditionDate({ key: 'lim', days: 3 }, '2026-12-21', 'otago'), { date: '2027-01-18', days: 3, adjusted: false }, 'a LIM date from working days: still calculated across the break');
eq(O.conditionDate({ key: 'finance', days: 3 }, '2026-12-21', 'otago'), { date: '2027-01-06', days: 3, adjusted: false }, 'finance from working days: still calculated');
d = O.checkDates({ conditions: [{ key: 'finance', date: '2026-12-20' }], settlement: { kind: 'relative', days: 15 } }, { asAt: '2026-12-21' });
ok(d.problems.some(p => p.kind === 'cond_past' && p.text === 'The date for Finance needs to be after today.'), 'R10: a chosen date today or earlier keeps the plain stop');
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
// Doc signer: the deposit is stated, as a percentage of the price or in dollars of any size (Tim, 31 December 2026)
const dep = (kind, n, when) => ({ kind, n, when: when || '' }), DP = (k, n, p) => O.depositProblem(dep(k, n), p === undefined ? '650000' : p);
eq([DP('pct', '10'), DP('pct', '7.5'), DP('pct', '10%'), DP('pct', '100'), DP('amt', '50000'), DP('amt', '$1'), DP('amt', '65k'), DP('amt', '650000'), DP('amt', '20000', '')], Array(9).fill(''), 'a percentage or a dollar amount of any size');
ok([DP('pct', ''), DP('amt', ' '), DP('pct', '0'), DP('pct', 'ten'), DP('pct', '101'), DP('pct', '50000'), DP('amt', '0'), DP('amt', '10%'), DP('amt', 'lots'), DP('amt', '650001'), O.depositProblem(null, '1')].every(t => t.length > 10), 'nothing, nonsense, or more than the price is asked about');
eq([O.depositWords(dep('pct', '10')), O.depositWords(dep('pct', '7.5%', 'unconditional')), O.depositWords(dep('amt', '65k', 'signing')), O.depositWords(dep('amt', '1234.5')), O.depositWords(dep('pct', ''))], ['10% of the purchase price', '7.5% of the purchase price, paid once this agreement is unconditional', '$65,000, paid on signing', '$1,234.50', ''], 'its words on the agreement');
eq([O.depositComesTo(dep('pct', '10'), '655k'), O.depositComesTo(dep('amt', '5000'), '655000'), O.depositComesTo(dep('pct', '10'), '')], ['10% of $655,000 is $65,500.', '', ''], 'what a percentage comes to');
eq(['10%', 'Ten percent', 'Fifty thousand dollars', '$5,000', '$65k on signing', '7.5 per cent', '50,000 dollars'].map(O.depositAmount), [{ pct: 10 }, { pct: 10 }, { words: true }, { amt: 5000 }, { amt: 65000 }, { pct: 7.5 }, { amt: 50000 }], 'how much it says it is');
eq(['$2 million', '$1.2 million', 'Ten (10) percent', 'fifteen percent', 'ten per centum', '.5%', '2 thousand dollars', '$5,000 monthly'].map(O.depositAmount), [{ amt: 2e6 }, { amt: 1.2e6 }, { pct: 10 }, { pct: 15 }, { pct: 10 }, { pct: 0.5 }, { amt: 2000 }, { amt: 5000 }], 'and in the other ways people write it');
eq([['$1.2 million plus GST', '$1 200 000', '1.2 million', '655k', 'NZ$1,200,000', '$40,000 (forty thousand)', 'none', '$1.2 mill'].map(x => O.moneyIn(x)), O.depositAmount('$50\u00a0000')], [[1.2e6, 1.2e6, 1.2e6, 655000, 1.2e6, 40000, 0, 1.2e6], { amt: 50000 }], 'money written in words is read whole');
eq(['payable on confirmation', '', null, 'As clause 21.2 says', 'Payable within 3 working days', '$0', '0%', '$', 'Payable to trust account 02-1234 within 3 days', '10'].map(O.depositAmount), Array(10).fill(null), 'a number that is no amount doesn\'t count');
eq([O.chattelsIn({ chattels_listed: ['Heat pump', 'Heat pumps', 'Stove'] }), O.sameThing('Wh\u0101riki', 'wh\u0101riki'), O.sameThing('!!', '!!')], [['Heat pump', 'Stove'], true, false], 'near enough the same name is one chattel');
eq([O.chattelBase('Heat pump (2)'), O.chattelQty('Heat pump (2)'), O.chattelQty('Stove'), O.sameThing('Heat pumps (2)', 'heat pump'), O.sameThing('Stove', 'Rangehood'), O.sameThing('', '')], ['Heat pump', 2, 1, true, false, false], 'a chattel and how many');
eq(O.chattelsIn({ chattels_listed: ['Stove', 'Heat pump', 'Blinds'], chattels_add: ['Heat pump (2)', 'Spa'], chattels_exclude: ['Blinds'] }), ['Stove', 'Heat pump (2)', 'Spa'], 'every chattel in the sale, once');
eq(O.chattelsIn(null), [], 'none');
out.checked = 'done';
console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
