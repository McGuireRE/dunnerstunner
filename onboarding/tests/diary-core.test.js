// The Diary's shared rules (109, src/diary-core.js), on their own in Node: New Zealand days and times (daylight saving on both sides, whatever
// clock the machine keeps), a day with no time never showing one, "Recorded 2 days later", when the phone saved it, his words kept as typed,
// the 40 words, the headings, and who and where suggested from his words (a different house number is never suggested). Made-up people only.
const fs = require('fs'), path = require('path');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const eq = (a, b, m) => { if (JSON.stringify(a) !== JSON.stringify(b)) errs.push(`${m}: ${JSON.stringify(a)} not ${JSON.stringify(b)}`); };
new Function(fs.readFileSync(path.join(__dirname, '..', 'src', 'diary-core.js'), 'utf8'))();
const D = globalThis.DY;

// days and times: summer is UTC+13, winter UTC+12
eq(D.day('2027-01-24T02:40:00Z'), '2027-01-24', 'the New Zealand day'); eq(D.time('2027-01-24T02:40:00Z'), '3:40pm', 'the New Zealand clock');
eq(D.day('2027-01-24T11:30:00Z'), '2027-01-25', 'half past midnight is the next day'); eq(D.time('2027-01-24T11:30:00Z'), '12:30am', 'and says 12:30am');
eq(D.time('2027-07-01T00:00:00Z'), '12:00pm', 'noon in winter'); eq(D.clock('2027-01-24T20:05:00Z'), '09:05', 'the clock for a time box');
eq(D.dayText('2027-01-24', '2027-02-01'), 'Sun 24 Jan', 'a day this year'); eq(D.dayText('2026-12-31', '2027-01-01'), 'Thu 31 Dec 2026', 'last year says the year');
eq([D.dayHead('2027-01-24', '2027-01-24'), D.dayHead('2027-01-23', '2027-01-24'), D.dayHead('2027-01-22', '2027-01-24')], ['Today', 'Yesterday', 'Fri 22 Jan'], 'day headings');
eq(D.add('2027-02-28', 1), '2027-03-01', 'adding a day'); eq([D.okDay('2027-02-29'), D.okDay('2028-02-29'), D.okDay('soon')], [false, true, false], 'real days only');
// a clock time on a day, as an exact moment: summer, winter, and the days the clocks change (first Sunday in April, last in September)
eq(D.at('2027-01-24', '15:40'), '2027-01-24T02:40:00.000Z', 'a summer time'); eq(D.at('2027-07-01', '09:00'), '2027-06-30T21:00:00.000Z', 'a winter time');
eq(D.at('2027-09-26', '01:30'), '2027-09-25T13:30:00.000Z', 'before the clocks go forward'); eq(D.at('2027-09-26', '09:00'), '2027-09-25T20:00:00.000Z', 'after they go forward');
eq(D.at('2027-04-04', '09:00'), '2027-04-03T21:00:00.000Z', 'after they go back'); eq(D.at('2027-04-04', '01:00'), '2027-04-03T12:00:00.000Z', 'before they go back');
eq([D.at('2027-02-30', '09:00'), D.at('2027-01-01', '25:00'), D.at('2027-01-01', '')], [null, null, null], 'a day or time that isn\'t one');
let bad = 0; for (let i = 0; i < 366; i++) { const d = D.add('2027-01-01', i); if (D.day(D.at(d, '00:00')) !== d || D.clock(D.at(d, '23:59')) !== '23:59') bad++; } eq(bad, 0, 'every day of a year comes back as itself');
// what an entry says of itself
const e1 = { channel: 'call', happened_at: '2027-01-24T02:40:00Z', recorded_at: '2027-01-25T19:05:00Z', tags: [{ kind: 'person', id: 'a', label: 'Jo Sample' }, { kind: 'property', id: 'b', label: '12 Example Street' }] };
eq(D.happened(e1, '2027-02-01'), 'Sun 24 Jan, 3:40pm', 'happened'); eq(D.happened(Object.assign({}, e1, { day_only: true }), '2027-02-01'), 'Sun 24 Jan', 'a day with no time never shows one');
eq([D.late(0), D.late(1), D.late(2)], ['', 'Recorded 1 day later', 'Recorded 2 days later'], 'days late');
eq(D.phoneSaved(Object.assign({}, e1, { phone_at: '2027-01-25T18:56:00Z' })), '', 'nine minutes: nothing said'); eq(D.phoneSaved(Object.assign({}, e1, { phone_at: '2027-01-24T03:00:00Z' }), '2027-02-01'), 'Sun 24 Jan, 4:00pm', 'saved on the phone the day before');
// headings
const H = (ch, o) => { const h = D.head(Object.assign({ channel: ch, tags: e1.tags }, o)); return h.how + h.rest; };
eq([H('call'), H('meeting'), H('letter'), H('sms'), H('note'), H('door_knock'), H('call', { direction: 'in' }), H('open_home', { tags: [] }), H('nonsense', { tags: [] })],
  ['Call with Jo Sample', 'In person, Jo Sample', 'Letter to Jo Sample', 'Text with Jo Sample', 'Note to self about Jo Sample', 'Door knock, Jo Sample', 'Call from Jo Sample', 'Open home', 'Other'], 'headings');
eq(H('note', { corrects: 'x', tags: [] }), 'Correction', 'a correction');
// a meeting saved with chips (101)
eq([DY.kind({ channel: 'event', met: { how: 'Event' } }), DY.kind({ channel: 'other', met: { how: 'At the gym' } }), DY.kind({ channel: 'other' }), DY.kind({ channel: 'call', met: { how: 'Phone call' } })], ['Event', 'At the gym', 'Other', 'Call'], 'what a meeting is called');
eq([DY.chips({ met: { how: 'Event', who: 'Buyer', sit: ['Buyer', ' Two dogs ', ''] } }), DY.chips({ met: { how: 'Event' } }), DY.chips({}), DY.chips(null)], [['Buyer', 'Two dogs'], [], [], []], 'its chips, each once');
const many = n => ({ channel: 'call', tags: Array.from({ length: n }, (_, i) => ({ kind: 'person', id: 'p' + i, label: 'P' + i })) });
eq([D.head(many(2)).rest, D.head(many(3)).rest, D.head(many(5)).rest], [' with P0 and P1', ' with P0, P1 and P2', ' with P0, P1 and 3 others'], 'several people');
// his words
eq(D.clean('  One\r\nTwo\rThree \t\n\n'), '  One\nTwo\nThree \t\n\n', 'line endings alike, nothing trimmed'); eq(D.clean(' \n\t '), '', 'only spaces is nothing'); eq(D.clean('a\u0007b\u007fc'), 'abc', 'characters no keyboard types');
eq([D.len('a\u{1F600}b'), D.count('  one two\nthree ')], [3, 3], 'counting');
eq([D.isLong('w '.repeat(39)), D.isLong('w '.repeat(40))], [false, true], 'forty words');
const ex = D.excerpt('word '.repeat(109), 100); expect(ex.more && ex.text.length <= 100 && /word$/.test(ex.text), 'cut between words: ' + ex.text.slice(-12)); eq(D.excerpt('short\nnote'), { text: 'short\nnote', more: false }, 'a short one is whole');

// who and where
const P = (id, name, sub, links, more) => ({ kind: 'person', id, label: name, sub, names: [name].concat(more || []), links: links || [] }), Q = (id, ad) => ({ kind: 'property', id, label: ad, address: ad, sub: 'Property file', links: [] });
const pool = [P('jo', 'Jo Sample', 'Owner', ['property:12']), P('ari', 'Ari Example', 'Contact', [], ['Aroha Example']), P('will', 'Will Placeholder', 'Contact'), P('mere', 'Mēre O\'Test', 'Contact'), P('jo2', 'Jo Other', 'Contact'),
  Q('12', '12 Example Street, Testville'), Q('14', '14 Example Street, Testville'), Q('12r', '12 Example Road, Testville'), Q('u', '3/40 Sample Terrace, Testville'),
  { kind: 'lead', id: 'l', label: 'Wattle Way', sub: 'Buyer lead', names: ['Wattle Way'], links: ['person:ari'] }];
const S = (w, on) => D.suggest(w, pool, on).map(x => x.id);
eq(S('Rang Jo Sample about 12 Example Street')[0], 'jo', 'a full name first'); expect(S('Rang Jo Sample about 12 Example Street').includes('12'), 'and the place');
expect(!S('Rang about 12 Example Street').includes('14') && !S('Rang about 12 Example Street').includes('12r'), 'another number, or a road for a street, is never suggested: ' + S('Rang about 12 Example Street'));
eq(S('Went past 16 Example Street'), [], 'a number not on file suggests nothing');
expect(S('At 12 Example St today').includes('12') && S('At 12 Example St today').includes('jo'), 'St is Street, and its owner is suggested with it');
expect(S('Saw Example Street from the car').includes('12') && S('Saw Example Street from the car').includes('14'), 'a street with no number: both, to choose from');
eq(S('Jo called back').slice(0, 2).sort(), ['jo', 'jo2'], 'two people called Jo: both, never a guess'); eq(S('I will call tomorrow'), [], 'will is not Will'); expect(S('Met Will there').includes('will'), 'Will is');
expect(S('Mere\'s sister rang').includes('mere') && S('Mēre rang').includes('mere'), 'macrons and possessives'); expect(S('Aroha rang')[0] === 'ari', 'any of their names');
expect(S('40 Sample Terrace').includes('u') && S('3/40 Sample Tce').includes('u') && !S('2/40 Sample Terrace').includes('u'), 'a unit: another unit is not it');
expect(!S('Jo Sample', [{ kind: 'person', id: 'jo' }]).includes('jo'), 'ticked already: not suggested again'); eq(S(''), [], 'no words, nothing'); expect(S('Jo Sample Ari Example Will Mere 12 Example Street Example Road Sample Terrace Wattle Way').length <= 8, 'eight at the most');
expect(S('Ari Example rang').includes('l'), 'their lead with them');
eq(D.find('exam 14', pool, []).map(x => x.id), ['14'], 'the search: every word'); eq(D.find('', pool, []), [], 'an empty search'); eq(D.find('mere', pool, []).map(x => x.id), ['mere'], 'the search takes a name without its macron');
eq([D.clockOff(-10800), D.clockOff(3660), D.clockOff(null)], ['This phone\'s clock was 3 hours fast when it sent this, so the times it gave were put right. Check the day and time.', 'This phone\'s clock was 1 hour 1 minute slow when it sent this, so the times it gave were put right. Check the day and time.', ''], 'a phone clock that was out');
out.suggest = S('Rang Jo Sample about 12 Example Street');
console.log(JSON.stringify({ ...out, errs }, null, 2).replace(/"errs": \[\n\s*\]/, '"errs": []'));
