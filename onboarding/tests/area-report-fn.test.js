// Tests of the area-report edge function's request handling (fn/area_report_handler.ts, migration 086), with fakes for the database
// functions, storage and email (nothing is ever sent). Covers: preflight and methods, body size, bad JSON, unknown actions; a badly
// shaped code never reaches the database and gets the same answer as an unknown or turned-off one; open passes the sealed copy on as it
// is, with the header as short-lived signed links and never a path, an id or who the visit is; Tim is emailed once a new visit and only
// when the database says so, and the result is kept; photos (of the copy the page shows, by its version: a missing or bad one is refused as closed; at most 24 tiles, only our own paths signed); a database fault is "error"
// and hides its words; the email's wording (plain, no em dashes); and that the sales report's own limits and network key are used.
const path = require('path'), fs = require('fs');
(async () => {
  const errs = [], out = {}; const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const S = await import(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts')), H = await import(path.join(__dirname, '..', '..', 'fn', 'area_report_handler.ts'));
  const CODE = 'Rb3kX9aB4cD7eF', VID = '11111111-1111-4111-8111-111111111111', RID = '22222222-2222-4222-8222-222222222222';
  const content = { v: 1, kind: 'seller', for: 'Rb Robin', rows: [['1 Rb Street', 'Rbvale', '2026-12-01', 600000, 3, 120, 500, 20, 'home', 2, false]], picked: [0], tiles: [0] };
  let calls = [], mails = [], signs = [], answer = {}, mailFail = false, tell = { visit_id: VID, visit: 1, report_id: RID, name: 'Rb Robin', about: '1 Rb Street', tim_email: 'rb-agent@example.com' };
  const db = async (fn, args) => {
    calls.push([fn, args]); if (answer[fn] instanceof Error) throw answer[fn]; if (answer[fn]) return answer[fn];
    if (fn === 'area_report_public_open') return { data: args.p_code === CODE ? Object.assign({ ok: true, version: 3, content, media: { path: 'clips/rb.mp4', still: 'stills/rb.jpg', credit: 'Rb Tourism' } }, tell ? { tell } : {}) : { ok: false, reason: 'closed' }, error: null };
    if (fn === 'area_report_public_photos') return { data: { ok: true, photos: { 0: ['sales/reinz/rb/a.jpg', '../secret.jpg', 'people/x.jpg', 'sales/../b.jpg'], 1: [] } }, error: null };
    if (fn === 'area_report_public_told') return { data: null, error: null };
    return { data: null, error: { message: 'unknown' } };
  };
  let bg = null;
  const deps = { cors: req => ({ 'Access-Control-Allow-Origin': S.SITES.includes(req.headers.get('Origin') || '') ? req.headers.get('Origin') : S.SITES[0] }), rpc: db,
    sign: async (bucket, paths, secs) => { signs.push([bucket, paths, secs]); return Object.fromEntries(paths.map(p => [p, 'https://rb.supabase.co/sign/' + bucket + '/' + p + '?token=t'])); },
    mail: async (kind, msg) => { mails.push([kind, msg]); if (mailFail) throw new Error('SMTP down'); }, now: () => Date.parse('2026-12-20T02:30:00Z') };
  const h = H.makeHandler(deps), post = async (body, headers) => { const r = await h(new Request('https://x.supabase.co/functions/v1/area-report', { method: 'POST', headers: Object.assign({ 'Content-Type': 'application/json', 'x-forwarded-for': '6.6.6.6, 203.0.113.7', Origin: 'https://portal.dunnerstunner.co.nz' }, headers || {}), body: typeof body === 'string' ? body : JSON.stringify(body) })); let j = null; try { j = await r.clone().json(); } catch (_) { } return { r, j, t: await r.text() }; };

  let x = await h(new Request('https://x/f', { method: 'OPTIONS', headers: { Origin: 'https://evil.example.com' } }));
  expect(x.status === 200 && x.headers.get('Access-Control-Allow-Origin') !== 'https://evil.example.com', 'another site is not let in');
  x = await h(new Request('https://x/f', { method: 'GET' })); expect(x.status === 405, 'a plain visit to the door does nothing');
  for (const b of ['not json', '[]', { action: 'drop' }, { action: 'more', code: CODE }]) expect((await post(b)).r.status === 400, 'refused: ' + JSON.stringify(b));
  expect((await post('x'.repeat(S.MAX_BODY + 1))).r.status === 413, 'too big');
  const bad = []; for (const c of ['', 'short', CODE + 'x', CODE.slice(0, 13) + '-', "Rb' or 1=1 --x", 5, null, { a: 1 }]) bad.push((await post({ action: 'open', code: c })).t);
  expect(!calls.length, 'a badly shaped code never reaches the database: ' + JSON.stringify(calls));
  let u = await post({ action: 'open', code: 'Rb3kX9aB4cD7eZ' });
  answer.area_report_public_open = { data: { ok: false, reason: 'off' }, error: null }; const off = await post({ action: 'open', code: CODE }); delete answer.area_report_public_open;
  expect(new Set([...bad, u.t, off.t]).size === 1 && u.t === '{"ok":false,"reason":"closed"}' && u.r.status === off.r.status, 'badly shaped, unknown and turned off: one answer for all three: ' + u.t + off.t);
  expect(!mails.length, 'none of those told Tim anything');

  calls = []; signs = []; let o = await post({ action: 'open', code: CODE });
  expect(o.j.ok === true && JSON.stringify(o.j.content) === JSON.stringify(content), 'open: the sealed copy exactly as it is kept');
  expect(calls[0][1].p_net === '203.0.113.7' && calls[0][1].p_net === S.reportNet(new Request('https://x/', { headers: { 'x-forwarded-for': '6.6.6.6, 203.0.113.7' } })), 'open: the sales report\'s own network key');
  expect(/\/header-library\/clips\/rb\.mp4/.test(o.j.header.video) && /stills\/rb\.jpg/.test(o.j.header.still) && o.j.header.credit === 'Rb Tourism' && signs[0][2] === S.HEADER_SECONDS, 'open: the header, signed for the same time as the sales report\'s');
  expect(o.j.version === 3 && Object.keys(o.j).sort().join() === 'content,header,ok,version' && !o.t.includes(VID) && !o.t.includes(RID) && !o.t.includes('rb-agent@example.com') && !o.t.includes('"clips/'), 'open: nothing about the visit, no id and no path in the answer: ' + o.t);
  expect(mails.length === 1 && mails[0][0] === 'area_report_visit' && mails[0][1].to === 'rb-agent@example.com', 'a new visit: one email to Tim');
  expect(calls[1][0] === 'area_report_public_told' && calls[1][1].p_visit === VID && calls[1][1].p_error === null, 'and the database is told it went');
  expect(o.r.headers.get('Cache-Control') === 'no-store' && o.r.headers.get('Referrer-Policy') === 'no-referrer', 'never kept by a browser on the way');
  tell = null; mails = []; await post({ action: 'open', code: CODE }); expect(!mails.length, 'the same visit again: no email');
  tell = { visit_id: VID, visit: 3, report_id: RID, name: '', about: '', tim_email: 'rb-agent@example.com' }; mailFail = true; calls = []; o = await post({ action: 'open', code: CODE });
  expect(o.j.ok === true && /SMTP down/.test(calls[1][1].p_error), 'an email that fails: the report still opens and the failure is kept');
  mailFail = false; tell.tim_email = ''; mails = []; calls = []; await post({ action: 'open', code: CODE }); expect(!mails.length && /No email/.test(calls[1][1].p_error), 'no email on the profile: said so');
  tell.tim_email = 'rb-agent@example.com'; const h2 = H.makeHandler(Object.assign({}, deps, { background: w => { bg = w; } })); mails = [];
  x = await h2(new Request('https://x/f', { method: 'POST', body: JSON.stringify({ action: 'open', code: CODE }) })); expect((await x.json()).ok && bg, 'with a background the answer need not wait'); await bg; expect(mails.length === 1, 'and the email still goes');
  answer.area_report_public_open = { data: { ok: true, content, media: { path: '../../etc', still: 'x' } }, error: null }; o = await post({ action: 'open', code: CODE }); expect(o.j.header === null, 'a path that is not a clip is never signed');
  answer.area_report_public_open = { data: null, error: { message: 'relation x does not exist' } }; o = await post({ action: 'open', code: CODE }); expect(o.j.reason === 'error' && !o.t.includes('relation'), 'a database fault: "error", never "closed", and its words stay hidden');
  answer.area_report_public_open = new Error('socket'); o = await post({ action: 'open', code: CODE }); expect(o.j.reason === 'error' && !o.t.includes('socket'), 'no database at all: the same');
  answer.area_report_public_open = { data: { ok: false, reason: 'busy_network' }, error: null }; o = await post({ action: 'open', code: CODE }); expect(o.j.reason === 'busy_network', 'busy'); delete answer.area_report_public_open;

  calls = []; signs = []; o = await post({ action: 'photos', code: CODE, version: 3, tiles: [0, 1, 'x', -1, 1.5, 2e9] });
  expect(calls[0][0] === 'area_report_public_photos' && JSON.stringify(calls[0][1].p_tiles) === '[0,1]' && calls[0][1].p_code === CODE && calls[0][1].p_version === 3, 'photos: only whole numbers pass, and the version goes with them: ' + JSON.stringify(calls[0]));
  expect(JSON.stringify(signs[0]) === JSON.stringify(['sales-library', ['sales/reinz/rb/a.jpg'], S.PHOTO_SECONDS]) && o.j.photos[0].length === 1 && o.j.photos[1].length === 0, 'photos: only our own paths are signed: ' + JSON.stringify(signs));
  o = await post({ action: 'photos', code: CODE, version: 3, tiles: Array.from({ length: 25 }, (_, i) => i) }); expect(o.j.reason === 'too_many' && calls.length === 1, 'photos: at most 24 a call');
  for (const v of [undefined, null, 0, -1, 1.5, '3', 'x', 2e9, [3]]) { o = await post({ action: 'photos', code: CODE, version: v, tiles: [0] }); expect(o.t === '{"ok":false,"reason":"closed"}' && calls.length === 1, 'photos: no good version, the same answer as a dead link, and nothing asked: ' + JSON.stringify(v) + o.t); }

  const e1 = H.visitEmail({ visit: 1, name: 'Rb <Robin>', about: '1 Rb Street', report_id: RID }, Date.parse('2026-12-20T02:30:00Z')), e2 = H.visitEmail({ visit: 2, name: 'Rb Robin' }, Date.parse('2026-12-20T02:30:00Z'));
  expect(e1.subject === 'Rb <Robin> opened their area report: 1 Rb Street' && e1.html.includes('Rb &lt;Robin&gt;') && e1.html.includes('Sunday, 20 December') && e1.html.includes('/area-reports/' + RID), 'the email says who, what, when and where: ' + e1.subject);
  expect(/came back to/.test(e2.subject) && /visit 2/.test(e2.html), 'a second visit says so');
  expect(![e1, e2].some(e => /\u2014|undefined|null/.test(e.subject + e.html)), 'no em dash, nothing missing');
  const entry = fs.readFileSync(path.join(__dirname, '..', '..', 'fn', 'area_report.ts'), 'utf8'); expect(/from "\.\/shared\.ts"/.test(entry) && !/sb_secret|eyJ/.test(entry), 'the entry uses the shared sender and database key, and holds none itself');
  out.subject = e1.subject; out.errs = errs; console.log(JSON.stringify(out, null, 1));
})();
