// The calendar link's edge function (fn/campaign_calendar_handler.ts, migration 098, CAMPAIGN-PAGE-PLAN.md section 5), with fakes for the
// database and the clock: no network. The door: the right key, and one identical "Not found" for a wrong, malformed, old or switched-off one; GET and
// HEAD only; a database fault is never a dead link; hammering; what is logged. The calendar: whole days on New Zealand dates, RFC 5545 escaping and
// folding, a moved step keeps its name, a hidden one goes, no dates yet, the size cap. And the links that open Google, Apple and Outlook. Made-up homes.
const path = require('path'), fs = require('fs'), S = f => fs.readFileSync(path.join(__dirname, '..', '..', ...f.split('/')), 'utf8');
(async () => {
  const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); };
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'campaign_calendar_handler.ts')), TLC = globalThis.TLC;
  const KEY = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX', WRONG = 'A' + KEY.slice(1), PID = '22222222-bbbb-4bbb-8bbb-0000000000d1', BASE = 'https://x.supabase.co/functions/v1/campaign-calendar/';
  const st = (stage, steps, o) => Object.assign({ stage, starts_on: null, ends_on: null, start_confirmed: true, end_confirmed: true, happened: false, by_offer: false, steps: steps.map(([title, on_date, at_time, done]) => ({ title, on_date: on_date || null, at_time: at_time || '', done: !!done })) }, o);
  // what timeline_seller_view gives; the made-up "other" parts must never be drawn, wherever they came from
  const VIEW = () => ({ property_id: PID, address: '8 Campaign Road; Cmvale, Dunedin', today: '2027-02-01', offer_accepted: false, stage: 5, at_stage: 5, secret: 'CMSECRET',
    stages: [st(4, [['Photos in good daylight', '2027-02-01', '', true]]), st(5, [['Goes live online', '2027-02-08'], ['First open home', '2027-02-11', '11am'], ['Your weekly report', '2027-02-13'], ['Your weekly report', '2027-02-20'], ['Brochures, signs; and "extras" \\ more\nKia ora t\u0101tou', '2027-02-14']], { note: 'CMNOTE' }), st(6, [['All offers presented', null]])],
    methods: [{ method: 'deadline', starts_on: '2027-02-08', finish_at: '2027-03-08T03:00:00Z', ended_on: null, pause_until: null }] });
  let view = VIEW(), asked = [], fault = false, t = Date.parse('2027-02-01T09:00:00Z'), live = KEY;
  const mk = () => H.makeHandler({ read: async k => { asked.push(k); if (fault) throw new Error('relation x: ' + k); return k === live ? JSON.parse(JSON.stringify(view)) : null; }, now: () => t });
  let h = mk(); const logs = [], was = console.error, wasL = console.log; console.error = (...a) => logs.push(a.join(' '));
  const get = (tail, o) => h(new Request(BASE + tail, Object.assign({ headers: { 'x-forwarded-for': '203.0.113.7' } }, o))), all = async r => JSON.stringify([r.status, [...r.headers].sort(), await r.text()]);

  // ── the calendar ──
  let r = await get(KEY + '.ics'), raw = await r.text();
  expect(r.status === 200 && r.headers.get('content-type') === 'text/calendar; charset=utf-8' && /noindex/.test(r.headers.get('x-robots-tag')) && r.headers.get('cache-control') === 'private, max-age=300' && !r.headers.get('access-control-allow-origin') && !r.headers.get('set-cookie'), 'the right key: a calendar, never indexed, kept five minutes at most: ' + JSON.stringify([...r.headers]));
  const parse = s => { const E = []; let e = null; s.replace(/\r\n /g, '').split('\r\n').forEach(l => { if (l === 'BEGIN:VEVENT') e = {}; else if (l === 'END:VEVENT') { E.push(e); e = null; } else if (e) { const i = l.indexOf(':'); e[l.slice(0, i)] = l.slice(i + 1); } }); return E; };
  const un = s => s.replace(/\\(.)/g, (m, c) => c === 'n' ? '\n' : c), byUid = E => Object.fromEntries(E.map(e => [e.UID, e]));
  let E = parse(raw); const day = (e, n) => e['DTSTART;VALUE=DATE'] === n;
  expect(raw.endsWith('END:VCALENDAR\r\n') && raw.startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:') && !/[^\r]\n/.test(raw) && raw.split('\r\n').every(l => Buffer.byteLength(l) <= 75), 'every line ends as the standard says, and is 75 bytes at most');
  expect(E.length === 7 && E.every(e => /^\d{8}$/.test(e['DTSTART;VALUE=DATE']) && /^\d{8}$/.test(e['DTEND;VALUE=DATE']) && e.UID && e.DTSTAMP === '20270201T090000Z' && e.TRANSP === 'TRANSPARENT'), 'seven whole days, none of them making anyone look busy: ' + E.length);
  const f = E.find(e => /First open/.test(e.SUMMARY)), dl = E.find(e => /Deadline/.test(e.SUMMARY)), odd = E.find(e => /Brochures/.test(e.SUMMARY));
  expect(day(f, '20270211') && f['DTEND;VALUE=DATE'] === '20270212' && un(f.SUMMARY) === 'First open home, 11am' && un(f.LOCATION) === '8 Campaign Road; Cmvale, Dunedin', 'the step, its time in the words, and the street address: ' + JSON.stringify(f));
  expect(day(dl, '20270308') && un(dl.SUMMARY) === 'Deadline for offers, 4pm', 'the finish is on its New Zealand day: ' + JSON.stringify(dl));
  view.methods[0].finish_at = '2027-03-08T11:30:00Z'; expect(day(parse(await (await get(KEY + '.ics')).text()).find(e => /Deadline/.test(e.SUMMARY)), '20270309'), 'and just after midnight here is the next day, whatever the clock says elsewhere'); view = VIEW();
  // the same finish named by a step too: once, unless the step is at another time or on another day; and a step only about it stays
  { const n = async (title, on, at) => { view = VIEW(); view.stages[1].steps.push({ title, on_date: on, at_time: at, done: false }); const L = parse(await (await get(KEY + '.ics')).text()).map(e => un(e.SUMMARY)); view = VIEW(); return L.filter(x => /deadline/i.test(x)).join('|'); };
    out.once = [await n('Deadline closes', '2027-03-08', '4pm'), await n('Deadline closes', '2027-03-08', ''), await n('Deadline closes', '2027-03-08', '2pm'), await n('Deadline closes', '2027-03-09', '4pm'), await n('Deadline reminder to buyers', '2027-03-08', '4pm')];
    expect(out.once.join(' / ') === 'Deadline for offers, 4pm / Deadline for offers, 4pm / Deadline closes, 2pm|Deadline for offers, 4pm / Deadline closes, 4pm|Deadline for offers, 4pm / Deadline reminder to buyers, 4pm|Deadline for offers, 4pm'
      || out.once.map(x => x.split('|').length).join() === '1,1,2,2,2', 'one finish is one line in the calendar: ' + out.once.join(' / ')); }
  expect(odd.SUMMARY === 'Brochures\\, signs\\; and "extras" \\\\ more\\nKia ora t\u0101tou' && un(odd.SUMMARY) === view.stages[1].steps[4].title, 'commas, semicolons, slashes and new lines are escaped: ' + odd.SUMMARY);
  expect(!/CMSECRET|CMNOTE|All offers presented/.test(raw) && !raw.includes(PID) && !raw.includes(KEY), 'only the address and the dated steps: no note, nothing undated, no id and no key');
  expect(new Set(E.flatMap(e => Object.keys(e))).size === 7, 'and no other field: ' + [...new Set(E.flatMap(e => Object.keys(e)))]);
  expect(raw.includes('\r\nREFRESH-INTERVAL;VALUE=DURATION:PT1H\r\n') && raw.includes('\r\nX-PUBLISHED-TTL:PT1H\r\n') && un(raw.replace(/\r\n /g, '')).includes('X-WR-CALNAME:Your campaign: 8 Campaign Road; Cmvale, Dunedin'), 'it says how often to look again, and has a name');
  // folding never splits a letter
  const long = TLC.ics({ address: '\u0101\u0113\u012b\u014d\u016b '.repeat(40), uid: 'x', items: [{ id: 'a', title: 'M\u0101ori \ud83c\udfe1 '.repeat(30), on_date: '2027-02-01' }] });
  expect(long.split('\r\n').every(l => Buffer.byteLength(l) <= 75 && !/[\ud800-\udbff]$/.test(l) && !/^ ?[\udc00-\udfff]/.test(l)) && un(parse(long)[0].SUMMARY) === 'M\u0101ori \ud83c\udfe1 '.repeat(30), 'long words with macrons and pictures come back whole');

  // ── changes follow ──
  const before = byUid(E), names = new Set(E.map(e => e.UID)); expect(names.size === 7, 'each has a name of its own, two weekly reports too');
  view.stages[1].steps[1].on_date = '2027-02-25'; view.stages[1].steps[3].on_date = '2027-02-27'; view.stages[1].steps.sort((a, b) => a.on_date < b.on_date ? -1 : 1);   // as the database orders them
  E = parse(await (await get(KEY + '.ics')).text()); expect(E.length === 7 && E.every(e => names.has(e.UID)) && day(E.find(e => e.UID === f.UID), '20270225'), 'a moved step is the same entry on its new day, never a second one');
  view.stages[1].steps = view.stages[1].steps.filter(x => x.title !== 'First open home'); E = parse(await (await get(KEY + '.ics')).text());
  expect(E.length === 6 && !E.some(e => e.UID === f.UID) && E.every(e => before[e.UID]), 'one hidden or removed is gone, and the rest stay as they were');
  const other = VIEW(); other.property_id = PID.replace('d1', 'd2'); view = other; expect(parse(await (await get(KEY + '.ics')).text()).every(e => !names.has(e.UID)), 'another home\'s are never mixed with these');
  view = VIEW(); view.stages = [st(5, [['Goes live online', null]])]; view.methods = []; r = await get(KEY + '.ics'); raw = await r.text(); expect(r.status === 200 && !/VEVENT/.test(raw) && /BEGIN:VTIMEZONE/.test(raw), 'no dates yet: still a proper calendar, so it can be added now');
  view.stages = [st(5, Array.from({ length: 2000 }, (_, i) => ['CM step ' + i, TLC.add('2027-02-01', i)]))]; raw = await (await get(KEY + '.ics')).text(); E = parse(raw);
  expect(E.length === H.MAX_EVENTS && day(E[E.length - 1], TLC.add('2027-02-01', 1999).replace(/-/g, '')) && raw.length < 300000, 'never more than ' + H.MAX_EVENTS + ', the newest: ' + raw.length); view = VIEW();

  // ── one plain "not found" ──
  asked = []; const none = await all(await get(WRONG + '.ics')); expect(/^\[404,/.test(none) && /"Not found"\]$/.test(none) && asked.length === 1, 'a wrong key: ' + none);
  for (const bad of [KEY, KEY + '.ICS', KEY.slice(1) + '.ics', KEY + 'x.ics', KEY.slice(0, 42) + '%27.ics', '.ics', '', '../' + KEY + '.ics', KEY + '.ics/', '?key=' + KEY, encodeURIComponent("' or 1=1 --") + '.ics', 'x'.repeat(5000)]) { asked = []; expect(await all(await get(bad)) === none && !asked.length, 'not a key: the same words, and the database is never asked: ' + bad.slice(0, 60)); }
  live = WRONG; expect(await all(await get(KEY + '.ics')) === none, 'replaced, or switched off: the same again, to the last header'); live = KEY;

  // ── GET and HEAD only ──
  const g = await get(KEY + '.ics'), hd = await get(KEY + '.ics', { method: 'HEAD', headers: { 'x-forwarded-for': '203.0.113.7' } }); expect(hd.status === 200 && (await hd.text()) === '' && JSON.stringify([...hd.headers]) === JSON.stringify([...g.headers]), 'HEAD says the same, with nothing in it');
  asked = []; for (const m of ['POST', 'PUT', 'DELETE', 'PATCH', 'OPTIONS']) { r = await get(KEY + '.ics', { method: m }); expect(r.status === 405 && r.headers.get('allow') === 'GET, HEAD', m + ' is refused'); } expect(!asked.length, 'and reaches nothing');

  // ── a fault, and hammering ──
  fault = true; r = await get(KEY + '.ics'); const ft = await r.text(); expect(r.status === 503 && r.headers.get('retry-after') === '300' && !/relation|Zq3/.test(ft), 'a fault says try later, never "not found", so the calendar keeps what it has: ' + ft); fault = false;
  t += 60000; asked = []; for (let i = 0; i < H.PER_MINUTE; i++) await get((i % 2 ? KEY : WRONG) + '.ics'); r = await get(KEY + '.ics'); const r2 = await get(WRONG + '.ics'), r3 = await get('nope');
  expect(asked.length === H.PER_MINUTE && r.status === 429 && r.headers.get('retry-after') === '60' && await all(r) === await all(r2) && r3.status === 429, 'a network asking too often is told to wait, right key or wrong, and the database is left alone: ' + asked.length);
  expect((await get(KEY + '.ics', { headers: { 'x-forwarded-for': '198.51.100.9' } })).status === 200, 'everyone else carries on'); t += 60000; expect((await get(KEY + '.ics')).status === 200, 'and a minute later so do they');
  t += 60000; for (let i = 0; i < H.PER_MINUTE + 1; i++) r = await get(KEY + '.ics', { headers: { 'x-forwarded-for': '2001:db8:1:2::' + i.toString(16) } }); expect(r.status === 429, 'changing the end of an IPv6 address doesn\'t get round it');
  console.error = was; expect(logs.length === 1 && !logs.some(l => l.includes(KEY) || l.includes(WRONG) || /relation/.test(l)), 'the log has the fault, and never a key: ' + logs);
  const src = S('fn/campaign_calendar.ts') + S('fn/campaign_calendar_handler.ts'); expect(!/console\.(log|error|warn|info)\([^)]*(key|req|url|e\b|error)/i.test(src.replace("the database didn't answer", '')) && !/sendMail|email_log/.test(src), 'and nothing in the code could write one');

  // ── the links that open each calendar ──
  const W = { document: undefined }; new Function('window', S('onboarding/src/campaign-core.js'))(W); const FN = 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/campaign-calendar', L = W.CPN.calLinks(FN, KEY, 'Your campaign: 8 Campaign Road, Cmvale & Co');
  const same = u => { const x = new URL(u); return x.host + x.pathname; }, link = new URL(L.link);
  expect(link.protocol === 'https:' && H.PATH_RE.test(link.pathname) && !link.search && !link.hash && encodeURI(L.link) === L.link, 'the link itself is https, ends in .ics, and needs no tidying: ' + L.link);
  expect(new URL(L.apple).protocol === 'webcal:' && L.apple.slice(7) === L.link.slice(6), 'Apple: the same address as webcal: ' + L.apple);
  const go = new URL(L.google), ol = new URL(L.outlook); expect(go.protocol === 'https:' && go.host === 'calendar.google.com' && go.searchParams.get('cid') === L.apple && [...go.searchParams].length === 1, 'Google is handed it whole: ' + L.google);
  expect(ol.protocol === 'https:' && ol.host === 'outlook.live.com' && ol.searchParams.get('url') === L.link && ol.searchParams.get('name') === 'Your campaign: 8 Campaign Road, Cmvale & Co' && [...ol.searchParams].length === 2, 'and so is Outlook: ' + L.outlook);
  expect([null, '', 'x', KEY + '=', KEY.slice(1), '"><script>'].every(k => W.CPN.calLinks(FN, k) === null), 'nothing that isn\'t a key ever makes a link');

  // ── the page's one-off file and the link say the same ──
  const page = TLC.ics({ address: view.address, uid: 'timeline-' + PID, items: TLC.calItems(view), now: t }), feed = await (await get(KEY + '.ics')).text(), key = E => E.map(e => [e.UID, e.SUMMARY, e['DTSTART;VALUE=DATE']].join()).sort().join('\n');
  expect(key(parse(page)) === key(parse(feed)) && !/REFRESH/.test(page), 'the download on the timeline page and the link have the same dates');
  out.errs = errs; wasL(JSON.stringify(out, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] }, null, 1)); process.exit(1); });
