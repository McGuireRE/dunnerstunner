// Tests of the market-report edge function's request handling (fn/market_report_handler.ts, migration 140), with fakes for the database functions and
// email (nothing is ever sent). Covers: methods, body size, bad JSON, unknown actions; a badly shaped code never reaches the database and is answered as an
// unknown or turned-off one; a code that is there never falls back to part two; part two by a report link or a tag only; what an open passes on; a
// database fault hides its words; "Ask Tim to call me" (checks, the sales report's own sign-up with this report's tag, no email to the reader, one to Tim with
// the home described, a robot told it went, busy tried twice, a failed email kept); and the wording.
const path = require('path'), fs = require('fs');
(async () => {
  const errs = [], out = {}; const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const S = await import(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts')), H = await import(path.join(__dirname, '..', '..', 'fn', 'market_report_handler.ts'));
  const CODE = 'Rb3kX9aB4cD7eF', TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX', PHONE = 'P'.repeat(43), PAGE = { ok: true, figures: { from: '2025-12-01', to: '2026-12-31', rows: [[0, 500000, 'Rbvale', 3, 1, 100, 500, 'H', 20]], months: [] }, notes: { open: 'Rb words' }, contact: { name: 'Rb Agent' }, stamp: '1.a', secret: 'never' };
  let calls = [], mails = [], answer = {}, mailFail = false;
  const rpc = async (fn, a) => { calls.push([fn, a]); const w = answer[fn]; if (w instanceof Error) throw w; if (typeof w === 'function') return w(a); if (w) return w;
    if (fn === 'market_report_public_open') return { data: a.p_code === CODE ? PAGE : { ok: false, reason: 'off' }, error: null };
    if (fn === 'market_report_public_part') return { data: a.p_token === TOK || a.p_tag === 'newsletter' ? PAGE : { ok: false, reason: 'closed' }, error: null };
    if (fn === 'market_report_public_ok') return { data: a.p_code === CODE, error: null };
    if (fn === 'market_report_public_on') return { data: true, error: null };
    if (fn === 'report_public_signup') return { data: { ok: true, id: 'i1', phone: PHONE, token: PHONE }, error: null };
    if (fn === 'report_public_more') return { data: { ok: true, call_new: true, id: 'i1', lead_id: 'l1', tim_email: 'rb-agent@example.com', person: { name: 'Robin <b>Rbtest</b>', email: null, email_typed: 'robin@example.com', mobile: '021 000 0001', via: 'online', tag: 'market-report', mainly: 'selling', step: true } }, error: null };
    if (fn === 'report_public_mailed') return { data: null, error: null };
    return { data: null, error: { message: 'unknown ' + fn } }; };
  const h = H.makeHandler({ cors: () => ({ 'Access-Control-Allow-Origin': S.SITES[0] }), rpc, mail: async (k, m) => { mails.push([k, m]); if (mailFail) throw new Error('SMTP down'); }, floor: 0 });
  const post = async b => { calls = []; mails = []; const r = await h(new Request('https://x/f', { method: 'POST', headers: { 'x-forwarded-for': '6.6.6.6, 203.0.113.7' }, body: typeof b === 'string' ? b : JSON.stringify(b) })); const t = await r.text(); let j = null; try { j = JSON.parse(t); } catch (_) { } return { r, t, j }; };
  const names = () => calls.map(c => c[0]).join();

  expect((await h(new Request('https://x/f', { method: 'GET' }))).status === 405 && (await h(new Request('https://x/f', { method: 'OPTIONS' }))).status === 200, 'methods');
  for (const b of ['no', '[]', {}, { action: 'drop', code: CODE }]) expect((await post(b)).r.status === 400 && !calls.length, 'refused: ' + JSON.stringify(b));
  expect((await post('x'.repeat(S.MAX_BODY + 1))).r.status === 413, 'too big');
  const shut = '{"ok":false,"reason":"closed"}';
  for (const c of ['', 'short', CODE + 'x', "Rb' or 1=1 --x", 5, null]) expect((await post({ action: 'open', code: c })).t === shut && !calls.length, 'a badly shaped code stops at the door: ' + c);
  expect((await post({ action: 'open', code: 'Rb3kX9aB4cD7eZ' })).t === shut, 'an unknown code: the same answer');
  expect((await post({ action: 'open', code: 'bad', report: TOK })).t === shut && !calls.length, 'a bad code never falls back to part two');
  let o = await post({ action: 'open', code: CODE });
  expect(o.j.ok && o.j.figures.rows.length === 1 && o.j.notes.open === 'Rb words' && Object.keys(o.j).sort().join() === 'contact,figures,notes,ok,stamp' && calls[0][1].p_net === '203.0.113.7', 'open: what a reader is given, and no more: ' + o.t);
  expect(o.r.headers.get('Cache-Control') === 'no-store', 'never kept on the way');
  // part two
  o = await post({ action: 'open', report: TOK }); expect(o.j.ok && calls[0][0] === 'market_report_public_part' && calls[0][1].p_token === TOK, 'part two, by their own report link');
  o = await post({ action: 'open', report: '', from: 'newsletter' }); expect(o.j.ok && calls[0][1].p_token === '' && calls[0][1].p_tag === 'newsletter', 'part two, by the tag of one of Tim\'s emails');
  expect((await post({ action: 'open', report: 'x', from: '' })).t === shut && !calls.length, 'neither: closed, with no call');
  expect((await post({ action: 'open', report: 'Q'.repeat(43) })).t === shut, 'a report link that isn\'t one: closed');
  expect((await post({ action: 'part' })).t === '{"ok":true,"on":true}', 'part: yes'); answer.market_report_public_on = { data: null, error: { message: 'no such function' } }; expect((await post({ action: 'part' })).t === '{"ok":true,"on":false}', 'part: a fault is no'); answer = {};
  // faults
  for (const w of [{ data: null, error: { message: 'relation secret' } }, new Error('socket')]) { answer.market_report_public_open = w; o = await post({ action: 'open', code: CODE }); expect(o.t === '{"ok":false,"reason":"error"}', 'a fault hides its words: ' + o.t); }
  answer.market_report_public_open = { data: { ok: false, reason: 'busy_network' }, error: null }; expect((await post({ action: 'open', code: CODE })).j.reason === 'busy_network', 'busy'); answer = {};

  // the call
  const C = { action: 'call', code: CODE, first_name: ' Robin ', last_name: 'Rbtest', email: 'robin@example.com', mobile: '021 000 0001', stamp: '1.a', home: { s: 'Rbvale', k: 'H', b: 3, f: 120, l: 500 } };
  for (const [k, v, why] of [['first_name', 'R', 'name'], ['last_name', '', 'name'], ['email', 'nope', 'email'], ['mobile', '021', 'mobile']]) { o = await post(Object.assign({}, C, { [k]: v })); expect(o.j.reason === why && !calls.length, 'call: ' + k + ' checked first'); }
  o = await post(C); const p = (calls.find(c => c[0] === 'report_public_signup') || [0, { p: {} }])[1];
  expect(o.t === '{"ok":true}' && names() === 'market_report_public_ok,report_public_signup,report_public_more,report_public_mailed', 'call: the order, and only "it went" comes back: ' + o.t + names());
  expect(p.p.tag === 'market-report' && p.p.mainly === 'selling' && p.p.first_name === 'Robin' && p.p.wants === '' && p.p_spam === false, 'call: the sales report\'s own sign-up, with this report\'s tag and no yes to marketing: ' + JSON.stringify(p.p));
  expect(mails.length === 1 && mails[0][1].to === 'rb-agent@example.com' && mails[0][0] === 'sales_report_call', 'call: one email, to Tim only');
  expect(/^Sales analysis: /.test(mails[0][1].subject) && mails[0][1].html.includes('Home described') && mails[0][1].html.includes('House, 3 bedrooms, 120 m² floor, 500 m² land, Rbvale') && mails[0][1].html.includes('from the dunnerstunner sales analysis.') && !mails[0][1].html.includes('<b>Rbtest'), 'call: his email names the report and the home, escaped: ' + mails[0][1].subject);
  expect(calls[3][1].p_error === null && !/\u2014/.test(mails[0][1].html + mails[0][1].subject), 'call: kept as sent, no em dash');
  for (const [x, want] of [[{ s: '<img src=x>', k: 'Z', b: 99, f: 1e9, l: -1 }, ''], ['x', ''], [{ k: 'constructor' }, ''], [null, ''], [[1], ''], [{ s: 'Saint Rbclair', k: 'A', b: 1, f: 50, l: 900 }, 'Apartment, 1 bedroom, 50 m² floor, Saint Rbclair']]) expect(H.homeLine(x) === want, 'home: ' + JSON.stringify(x) + ' > ' + H.homeLine(x));
  o = await post(Object.assign({}, C, { code: 'Rb3kX9aB4cD7eZ' })); expect(o.t === shut && !names().includes('signup'), 'call: with a link that is off, nothing is made');
  o = await post(Object.assign({}, C, { code: undefined, from: 'newsletter' })); expect(o.t === '{"ok":true}' && names().startsWith('market_report_public_part,report_public_signup'), 'call: from part two, a reader of his emails');
  o = await post(Object.assign({}, C, { code: undefined, from: 'print' })); expect(o.t === shut && !names().includes('signup'), 'call: from nowhere, refused');
  answer.report_public_signup = { data: { ok: true, reason: 'spam' }, error: null }; o = await post(Object.assign({}, C, { website: 'x' })); expect(o.t === '{"ok":true}' && !mails.length && calls.find(c => c[0] === 'report_public_signup')[1].p_spam === true, 'call: a robot is told it went'); answer = {};
  answer.report_public_signup = { data: { ok: true, reason: 'spam' }, error: null }; o = await post(C); expect(o.t === '{"ok":false,"reason":"again"}' && !mails.length, 'call: a person whose page was open since yesterday is never told it went: ' + o.t); answer = {};
  answer.report_public_signup = { data: { ok: false, reason: 'busy_site', tell_tim: true, tim_email: 'rb-agent@example.com' }, error: null }; o = await post(C); expect(o.j.reason === 'busy_network' && mails.length === 1 && mails[0][0] === 'sales_report_cap' && !o.t.includes('example.com'), 'call: the site\'s limit reached, Tim is told once'); answer = {};
  answer.report_public_more = { data: { ok: true, call_new: true, id: 'i1', tim_email: 'rb-agent@example.com', person: { name: 'Robin', email_typed: 'robin@example.com', repeat: 'step', confirmed: false } }, error: null }; await post(C); expect(/form can't prove this is the same person/.test(mails[0][1].html) && !/link we emailed/.test(mails[0][1].html), 'call: a known email, said as it is from here'); answer = {};
  { const slow = H.makeHandler({ cors: () => ({}), rpc, mail: async () => { }, floor: 300 }), t0 = Date.now(); await slow(new Request('https://x/f', { method: 'POST', body: JSON.stringify(C) })); expect(Date.now() - t0 >= 295, 'call: its speed never says whether an email is known'); }
  answer.report_public_signup = { data: { ok: false, reason: 'busy_site' }, error: null }; expect((await post(C)).j.reason === 'busy_network' && !mails.length, 'call: over the limits'); answer = {};
  answer.report_public_signup = { data: null, error: { message: 'Please check your mobile number' } }; expect((await post(C)).j.reason === 'mobile', 'call: the database\'s own check'); answer = {};
  answer.report_public_more = { data: { ok: false, reason: 'busy' }, error: null }; o = await post(C); expect(o.j.reason === 'busy' && calls.filter(c => c[0] === 'report_public_more').length === 2 && !mails.length, 'call: busy is tried twice, then said'); answer = {};
  answer.report_public_more = { data: { ok: true, call_new: false }, error: null }; expect((await post(C)).j.ok && !mails.length, 'call: asked already, no second email'); answer = {};
  mailFail = true; o = await post(C); expect(o.j.ok && /SMTP down/.test(calls[calls.length - 1][1].p_error), 'call: a failed email is kept, and the step is there either way');
  const src = ['market_report_handler.ts', 'market_report.ts'].map(f => fs.readFileSync(path.join(__dirname, '..', '..', 'fn', f), 'utf8')).join(''); expect(!/\u2014/.test(src), 'no em dash in the door');
  out.errs = errs; console.log(JSON.stringify(out, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
