// Tests of the sold-near-me texts at the door (migration 071, onboarding/SALES-TEXTS-PLAN.md): the Texting engine (fn/texts.ts) against
// a fake MessageMedia API (no network: every call goes to the fake below), and the sales-report door's new actions with fakes for the
// database and email (nothing is ever sent). Covers: the sign-up's 2-letter rule and the mobile no longer needed; the card (off without
// the texting secrets, a stop always taken, only the card's fields passed, the first text sent with its log row, a failed send said
// plainly, the limits passed on, the day's cap emailing Tim once); text_open (codes that aren't codes never reach the database, the
// token back); the cron actions (no secret, a wrong or short secret, the run's texts sent, replies: a STOP confirmed, any other reply
// emailed to Tim then marked told, a failed email left for the next run); "Ask Tim to call me" with a mobile (kept first, texted after
// the call is saved, the text let go when it isn't, Tim's email says checked or not); and the practice block is the builder's output.
// (review) Also: a timeout is unknown (never failed, never resent), no text without its log row, replies only to a text of ours (Tim's own
// web-to-text and LockedOn replies left alone and unconfirmed), a stop with no number emails Tim once, a number that asked to stop is
// refused on the card, and an old form's mobile is given to Tim with nothing said about checking.
const path = require('path'), fs = require('fs');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const T = await import(path.join(__dirname, '..', '..', 'fn', 'texts.ts'));
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts'));
  const KEY = 'rbkey-not-real-0001', SEC = 'rbsecret-not-real-0002';
  const envOf = (o) => (n) => o[n];
  const goodEnv = envOf({ MESSAGENET_API_KEY: KEY, MESSAGENET_API_SECRET: SEC });

  // ---- a fake MessageMedia: records each call, answers as the API does
  let api = [], apiMode = 'ok', replies = [];
  const fakeFetch = async (url, init) => {
    const u = new URL(url), body = init && init.body ? JSON.parse(init.body) : null;
    api.push({ url: String(url), method: init.method, auth: init.headers.Authorization, body });
    if (apiMode === 'throw') throw new Error('network down ' + KEY);
    if (apiMode === 'hang') return new Promise((_, no) => init.signal.addEventListener('abort', () => no(Object.assign(new Error('The operation was aborted'), { name: 'AbortError' }))));
    if (apiMode === 'bad') return new Response(JSON.stringify({ message: 'Invalid destination ' + SEC }), { status: 400 });
    // (fourth review) a fault on MessageMedia's side, or an answer with no JSON body
    if (apiMode === 'e500') return new Response(JSON.stringify({ message: 'Internal error' }), { status: 500 });
    if (apiMode === 'e502') return new Response('<html>Bad gateway</html>', { status: 502 });
    if (apiMode === 'e400html') return new Response('<html>Bad request</html>', { status: 400 });
    if (apiMode === 'empty202' && u.pathname === '/v1/messages') return new Response('', { status: 202 });
    // MessageMedia answers each message with the metadata it was given (our reference)
    if (u.pathname === '/v1/messages' && init.method === 'POST') return new Response(JSON.stringify({ messages: body.messages.map(m => ({ message_id: 'rb-mm-' + api.length, status: 'queued', metadata: m.metadata })) }), { status: 202 });
    if (u.pathname === '/v1/replies' && init.method === 'GET') return new Response(JSON.stringify({ replies }), { status: 200 });
    if (u.pathname === '/v1/replies/confirmed' && init.method === 'POST') return new Response('{}', { status: 200 });
    return new Response('{}', { status: 404 });
  };
  let logs = [];
  let queueFail = false;
  const tdb = {
    queue: async (row) => { logs.push(['queue', row]); if (queueFail) throw new Error('That number has asked us to stop texting it'); return 'rb-log-' + logs.length; },
    result: async (id, pid, err, unknown) => { logs.push(['result', id, pid, err, unknown]); },
  };
  const client = (env) => ({ env: env || goodEnv, db: tdb, fetch: fakeFetch, timeoutMs: 50 });

  // ---- the engine on its own
  expect(T.nzMobile('029 9999 9901') === '+642999999901' && T.nzMobile('+64 29 9999 9901') === '+642999999901' && T.nzMobile('(029) 9999-990') === '+64299999990'
    && T.nzMobile('0299999') === null && T.nzMobile('09 999 9999') === null && T.nzMobile('+61 412 345 678') === null && T.nzMobile('029 9999 9901 x') === null && T.nzMobile(5) === null,
    'nzMobile: NZ mobiles only (02x with 7 to 9 more digits, or +642), as the database reads them');
  expect(T.gsm('Ōtepoti \u2018quoted\u2019 \u2014 dash\u00a0end \u{1F600}') === "Otepoti 'quoted' - dash end", 'gsm: macrons and curly quotes plain, a dash plain, anything else out');
  expect(T.textsReady(goodEnv) && !T.textsReady(envOf({ MESSAGENET_API_KEY: KEY })) && !T.textsReady(envOf({ MESSAGENET_API_KEY: ' ', MESSAGENET_API_SECRET: SEC })) && !T.textsReady(envOf({})),
    'textsReady: both secrets, or not set up');
  api = []; logs = [];
  let s = await T.sendText(client(), { to: '+642999999901', body: 'Just sold in Rbvale: 9 Rbsample Road, $655,000. Reply STOP to end.', purpose: 'report_first', ref_kind: 'report_texts', log_id: 'rb-log-a' });
  expect(s.ok === true && s.provider_id === 'rb-mm-1' && api.length === 1 && api[0].url === 'https://api.messagemedia.com/v1/messages' && api[0].method === 'POST'
    && api[0].auth === 'Basic ' + Buffer.from(KEY + ':' + SEC).toString('base64'), 'sendText: one POST to MessageMedia\'s messages, Basic auth with the key and secret');
  const m0 = api[0].body.messages[0];
  expect(api[0].body.messages.length === 1 && m0.destination_number === '+642999999901' && m0.format === 'SMS' && m0.delivery_report === true && /^Just sold in Rbvale/.test(m0.content)
    && m0.metadata.purpose === 'report_first' && m0.metadata.ref === 'rb-log-a', 'sendText: the message as MessageMedia takes it (E.164, SMS, a delivery report, its purpose)');
  expect(logs.length === 1 && logs[0][0] === 'result' && logs[0][1] === 'rb-log-a' && logs[0][2] === 'rb-mm-1' && logs[0][3] === null, 'sendText: an already queued row gets its answer (no second row)');
  api = []; logs = [];
  s = await T.sendText(client(envOf({ MESSAGENET_API_KEY: KEY, MESSAGENET_API_SECRET: SEC, MESSAGENET_BASE: 'https://au.app.api.sinch.com/' })), { to: '+642999999901', body: 'Rb', purpose: 'rb' });
  expect(s.ok && api[0].url === 'https://au.app.api.sinch.com/v1/messages' && logs[0][0] === 'queue' && logs[0][1].to === '+642999999901' && logs[1][1] === 'rb-log-1', 'sendText: MESSAGENET_BASE used; a row queued first when none was');
  api = []; logs = [];
  await T.sendText(client(envOf({ MESSAGENET_API_KEY: KEY, MESSAGENET_API_SECRET: SEC, MESSAGENET_BASE: 'http://evil.example.com' })), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'x' });
  expect(api[0].url.startsWith('https://api.messagemedia.com/'), 'sendText: a base that is not https is not used');
  api = []; logs = [];
  s = await T.sendText(client(envOf({})), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'rb-log-b' });
  expect(s.ok === false && s.error === T.NOT_SET_UP && !api.length && logs[0][3] === T.NOT_SET_UP && /not set up/.test(T.NOT_SET_UP), 'sendText: secrets missing: nothing sent, logged "not set up"');
  api = []; logs = [];
  s = await T.sendText(client(), { to: '029 9999 9901', body: 'Rb', purpose: 'rb', log_id: 'c' });
  const s2 = await T.sendText(client(), { to: '+642999999901', body: 'x'.repeat(307), purpose: 'rb', log_id: 'd' });
  const s3 = await T.sendText(client(), { to: '+642999999901', body: '\u{1F600}', purpose: 'rb', log_id: 'e' });
  expect(!s.ok && !s2.ok && !s3.ok && !api.length && logs.length === 3 && logs.every(l => l[3]), 'sendText: not E.164, over two texts, or nothing left: refused and logged, nothing sent');
  api = []; logs = []; apiMode = 'bad';
  s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'f' });
  expect(!s.ok && /MessageMedia said 400/.test(s.error) && !s.error.includes(SEC) && s.error.includes('[hidden]') && logs[0][3] === s.error, 'sendText: MessageMedia\'s refusal logged, the secret never in it');
  // (fourth review) only a 4xx with a JSON error is failed; a 5xx, or an answer with no JSON body, is unknown (never sent again by itself)
  for (const [mode, st] of [['e500', 500], ['e502', 502], ['e400html', 400], ['empty202', 202]]) {
    apiMode = mode; logs = [];
    s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'u-' + mode });
    expect(!s.ok && s.unknown === true && new RegExp('MessageMedia said ' + st).test(s.error) && s.error.includes(T.MAY_ARRIVE) && logs.length === 1 && logs[0][3] === s.error && logs[0][4] === true,
      '(fourth review) sendText: ' + mode + ' is unknown (it may still arrive), never failed: ' + JSON.stringify(s));
  }
  apiMode = 'bad'; logs = [];
  s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'f2' });
  expect(!s.ok && !s.unknown && logs[0][4] === false, '(fourth review) sendText: a 4xx with a JSON error is failed');
  apiMode = 'throw'; logs = [];
  s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'g' });
  expect(!s.ok && /network down/.test(s.error) && !s.error.includes(KEY) && logs[0][3] === s.error, 'sendText: a network fault logged (never throws), the key never in it');
  // (review) a timeout: unknown, never failed (MessageMedia may still deliver it)
  apiMode = 'hang'; logs = [];
  s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'h' });
  expect(!s.ok && s.unknown === true && s.error === T.TIMED_OUT && logs.length === 1 && logs[0][1] === 'h' && logs[0][3] === T.TIMED_OUT && logs[0][4] === true, 'sendText: a timeout is logged as unknown (not failed): ' + JSON.stringify(logs));
  apiMode = 'throw'; logs = [];
  s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb', log_id: 'i' });
  expect(!s.unknown && logs[0][4] === false, 'sendText: a network fault (not a timeout) is failed');
  // (review) no log row (the database refused it: that number asked to stop): nothing sent
  apiMode = 'ok'; api = []; logs = []; queueFail = true;
  s = await T.sendText(client(), { to: '+642999999901', body: 'Rb', purpose: 'rb' });
  queueFail = false;
  expect(!s.ok && s.error === T.NOT_LOGGED && !api.length, 'sendText: a text whose row could not be made is never sent');
  apiMode = 'ok'; api = [];
  replies = [{ reply_id: 'rb-r1', message_id: 'rb-mm-7', metadata: { ref: '11111111-2222-4333-8444-555555555555' }, content: 'Stop', source_number: '+642999999901', date_received: '2026-12-21T01:00:00Z' },
    { reply_id: 'rb-r2', content: 'Tim\'s own', source_number: '+642999999902', metadata: { ref: 'not ours' } }, { reply_id: 'bad id!', content: 'x', source_number: '+64' }, { content: 'no id' }];
  let rr = await T.readReplies(client());
  expect(rr.length === 2 && rr[0].id === 'rb-r1' && rr[0].from === '+642999999901' && rr[0].words === 'Stop' && rr[0].message_id === 'rb-mm-7' && rr[0].ref === '11111111-2222-4333-8444-555555555555'
    && rr[1].message_id === null && rr[1].ref === null && api[0].method === 'GET' && api[0].url.endsWith('/v1/replies'), 'readReplies: the replies waiting, only those with a proper id, each with the text it answers (message_id, our ref)');
  expect((await T.readReplies(client(envOf({})))).length === 0, 'readReplies: not set up: none (MessageMedia keeps them)');
  api = [];
  expect(await T.confirmReplies(client(), ['rb-r1', 'bad id!']) === true && api[0].url.endsWith('/v1/replies/confirmed') && JSON.stringify(api[0].body) === JSON.stringify({ reply_ids: ['rb-r1'] }), 'confirmReplies: only proper ids confirmed');
  apiMode = 'throw'; expect((await T.readReplies(client())).length === 0 && (await T.confirmReplies(client(), ['rb-r1'])) === false, 'a network fault: no replies, nothing confirmed'); apiMode = 'ok';

  // (second review) many texts at once: up to 100 in one POST, each row its own answer (matched by our reference), a timeout: all unknown
  {
    const keepF = fakeFetch;
    let posts = [];
    const batchFetch = async (url, init) => {
      const body = JSON.parse(init.body); posts.push(body.messages.length);
      if (apiMode === 'hang') return new Promise((_, no) => init.signal.addEventListener('abort', () => no(Object.assign(new Error('aborted'), { name: 'AbortError' }))));
      // answered in the reverse order, each with our reference: matched back by it, never by place
      return new Response(JSON.stringify({ messages: body.messages.map((m, n) => ({ message_id: 'rb-bm-' + m.metadata.ref, metadata: m.metadata })).reverse() }), { status: 202 });
    };
    const bc = { env: goodEnv, db: tdb, fetch: batchFetch, timeoutMs: 50 };
    const ms = Array.from({ length: 150 }, (_, i) => ({ to: i === 7 ? '029 not' : '+6429999' + String(10000 + i).slice(-5), body: 'Rb ' + i, purpose: 'report_sold', ref_kind: 'report_texts', log_id: 'rb-b-' + i }));
    logs = []; posts = [];
    const rs = await T.sendTexts(bc, ms);
    expect(JSON.stringify(posts) === JSON.stringify([100, 49]) && rs.length === 150 && rs.filter(r => r.ok).length === 149 && rs[7].ok === false && rs[7].error === 'Not a mobile number'
      && rs[0].provider_id === 'rb-bm-rb-b-0' && rs[149].provider_id === 'rb-bm-rb-b-149' && logs.filter(l => l[0] === 'result').length === 150
      && logs.every(l => l[0] !== 'result' || l[2] === 'rb-bm-' + l[1] || l[1] === 'rb-b-7'),
      '(second review) sendTexts: 149 good texts in two POSTs (100 and 49), each row answered with its own id (matched by our reference), the bad one failed alone: ' + JSON.stringify(posts));
    apiMode = 'hang'; logs = []; posts = [];
    const rh = await T.sendTexts(bc, ms.slice(0, 3));
    apiMode = 'ok';
    expect(rh.every(r => r.unknown === true && r.ok === false) && logs.length === 3 && logs.every(l => l[3] === T.TIMED_OUT && l[4] === true), '(second review) sendTexts: a batch with no answer: every text in it unknown, never failed');
    // a full page of replies says so (more may be waiting)
    const pageFetch = async () => new Response(JSON.stringify({ replies: Array.from({ length: 100 }, (_, i) => ({ reply_id: 'rb-p' + i, content: 'x', source_number: '+642999999901' })) }), { status: 200 });
    const pg = await T.readReplyPage({ env: goodEnv, db: tdb, fetch: pageFetch, timeoutMs: 50 });
    const pg2 = await T.readReplyPage(client());
    expect(pg.full === true && pg.replies.length === 100 && pg2.full === false, '(second review) readReplyPage: a page of 100 is full (more may wait), a shorter one is not');
    // (third review) answers matched by our reference only, never by place: answers that carry no reference leave each text unknown, with
    // no message id; one with the right reference is matched even among others
    const noRef = async (url, init) => { const body = JSON.parse(init.body); return new Response(JSON.stringify({ messages: body.messages.map((m, n) => ({ message_id: 'rb-pos-' + n })) }), { status: 202 }); };
    logs = [];
    const ru = await T.sendTexts({ env: goodEnv, db: tdb, fetch: noRef, timeoutMs: 50 }, ms.slice(0, 3));
    expect(ru.every(r => r.ok === false && r.unknown === true && r.error === T.UNMATCHED && !r.provider_id) && logs.length === 3 && logs.every(l => l[2] === null && l[3] === T.UNMATCHED && l[4] === true),
      '(third review) sendTexts: answers with no reference are never matched by place: each text unknown, no message id: ' + JSON.stringify(logs));
    const oneRef = async (url, init) => { const body = JSON.parse(init.body); return new Response(JSON.stringify({ messages: [{ message_id: 'rb-one', metadata: body.messages[1].metadata }, { message_id: 'rb-stray' }] }), { status: 202 }); };
    logs = [];
    const r1 = await T.sendTexts({ env: goodEnv, db: tdb, fetch: oneRef, timeoutMs: 50 }, ms.slice(0, 3));
    expect(r1[1].ok === true && r1[1].provider_id === 'rb-one' && r1[0].unknown === true && r1[2].unknown === true && !logs.some(l => l[2] === 'rb-stray'),
      '(third review) sendTexts: the one answer with its reference matched; the others unknown, the stray answer never given to anyone');
    // (third review) a reply page that could not be read says so (ok false), never taken for a clean read
    apiMode = 'throw';
    const pf = await T.readReplyPage(client());
    apiMode = 'bad';
    const pb = await T.readReplyPage(client());
    apiMode = 'ok';
    const pn = await T.readReplyPage(client(envOf({})));
    const pk = await T.readReplyPage(client());
    expect(pf.ok === false && pb.ok === false && pn.ok === false && pk.ok === true && pk.full === false, '(third review) readReplyPage: a fault, a refusal or no secrets: ok false; a page read: ok true');
    void keepF;
  }

  // ---- the door
  const TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX', SID = '33333333-3333-4333-8333-333333333333', CRON = 'a'.repeat(32) + 'b'.repeat(32);
  let calls = [], mails = [], answer = {}, mailFail = false, ready = true, sent = [], sendOk = true, confirmed = [], inbox = [];
  const state = (st, extra) => Object.assign({ on: true, ask: { heading: 'Know the moment a home sells near you' }, state: st, unchecked: false, suburb: st === 'none' ? null : 'Rbvale', mobile: '029 9999 9901', checked: st === 'on' }, extra || {});
  const db = async (fn, args) => {
    calls.push([fn, args]);
    if (answer[fn]) return typeof answer[fn] === 'function' ? answer[fn](args) : answer[fn];
    if (fn === 'report_public_signup') return { data: { ok: true, send: true, id: SID, token: TOK, first_name: 'Jo', email: 'rb-jo@example.com', contact: null }, error: null };
    if (fn === 'report_public_mailed' || fn === 'text_log_result' || fn === 'report_texts_reply_told') return { data: null, error: null };
    if (fn === 'report_public_report') return { data: { ok: true, first_name: 'Jo', rows: [], groups: [], look: {}, more: {}, texts: state('none') }, error: null };
    if (fn === 'report_public_texts') {
      if (args.p.stop) return { data: { ok: true, texts: state('stopped'), send: null }, error: null };
      if (args.p.call) return { data: { ok: true, mobile: args.p.mobile || null, checked: false, send: args.p.mobile && args.p.ready !== 'false' ? { log_id: 'rb-log-call', to: '+642999999902', body: 'Thanks Jo. Tim McGuire will call you on this number soon.' } : null }, error: null };
      return { data: { ok: true, texts: state('waiting'), send: { log_id: 'rb-log-1', to: '+642999999901', body: 'Just sold in Rbvale: 9 Rbsample Road, $655,000.' } }, error: null };
    }
    if (fn === 'report_public_text_open') return args.p_code === 'Rb_code-0001' ? { data: { ok: true, token: TOK }, error: null } : { data: { ok: false, reason: 'closed' }, error: null };
    if (fn === 'report_texts_secret') return { data: CRON, error: null };
    if (fn === 'report_texts_run') return { data: { on: true, texts: [{ log_id: 'rb-run-1', to: '+642999999901', body: 'Just sold in Rbvale' }, { log_id: 'rb-run-2', to: '+642999999903', body: '2 more sales in Rbhill' }], unchecked: 1, proven: 0 }, error: null };
    if (fn === 'report_texts_reply') {
      // (fourth review) a stop with neither id from a number we texted lately: ours (the database decides, by the number); (fifth review)
      // also one whose id matches none of our texts
      // (sixth review) with an id or reference given, only the bare word; matched this way, Tim's email is handed over too (by_number)
      if (args.p_message !== 'rb-mm-ours' && !args.p_ref && args.p_from === '+642999999931' && (args.p_message ? /^\s*stop\W*$/i : /stop/i).test(args.p_words))
        return { data: { ok: true, stop: true, matched: true, by_number: true, stopped: 1, tell_tim: true, log_id: 'rb-log-bn-' + args.p_reply, tim_email: 'rb-agent@example.com', from: args.p_from, words: args.p_words, who: [] }, error: null };
      if (args.p_message !== 'rb-mm-ours' && !args.p_ref) return { data: { ok: true, ours: false }, error: null };   // (review) not a text of ours
      if (args.p_reply === 'rb-stop-nonum') return { data: { ok: true, stop: true, tell_tim: true, log_id: 'rb-log-nonum', tim_email: 'rb-agent@example.com', from: '', words: 'STOP', who: [] }, error: null };
      if (/stop/i.test(args.p_words)) return { data: { ok: true, stop: true, stopped: 1 }, error: null };
      if (/^(5|9)$/.test(args.p_words)) return { data: { ok: true, time: true, log_id: 'rb-log-t-' + args.p_reply }, error: null };   // 131
      if (args.p_reply === 'rb-again') return { data: { ok: true, again: true }, error: null };
      if (args.p_reply === 'rb-dberr') return { data: null, error: { message: 'timeout' } };
      return { data: { ok: true, stop: false, tell_tim: true, log_id: 'rb-log-r-' + args.p_reply, tim_email: 'rb-agent@example.com', from: args.p_from, words: args.p_words, who: [{ name: 'Jo Rbtest', lead_id: SID }] }, error: null };
    }
    if (fn === 'report_public_more') return { data: { ok: true, more: { call: true }, call_new: true, id: SID, tim_email: 'rb-agent@example.com', person: { name: 'Jo Rbtest', email: 'rb-jo@example.com', mobile: null, step: true } }, error: null };
    return { data: null, error: { message: 'unknown' } };
  };
  const texts = {
    ready: () => ready,
    send: async (m) => { sent.push(m); return sendOk ? { ok: true, provider_id: 'rb-mm' } : { ok: false, error: 'MessageMedia said 500' }; },
    replies: async () => inbox,
    confirm: async (ids) => { confirmed.push(...ids); return true; },
  };
  const h = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (kind, msg) => { mails.push([kind, msg]); if (mailFail) throw new Error('SMTP down'); }, texts, signupMs: 0 });
  const post = (body, headers) => h(new Request('https://x.supabase.co/functions/v1/sales-report', { method: 'POST', headers: Object.assign({ 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.7' }, headers || {}), body: JSON.stringify(body) }));
  const reset = () => { calls = []; mails = []; sent = []; confirmed = []; };
  let r, j;

  // the sign-up: each name 2 letters at least; no mobile needed
  const form = { action: 'signup', first_name: 'Jo', last_name: 'Ng', email: 'rb-jo@example.com', mainly: 'buying', wants: false, via: 'online', stamp: 'st', website: '' };
  for (const [f, l] of [['J', 'Rbtest'], ['J.', 'Rbtest'], ['Jo', 'N'], ['Jo', 'N.'], ['  ', 'Rbtest'], ['1', 'Rbtest'], ['Jo', "'-"]]) {
    reset(); r = await post(Object.assign({}, form, { first_name: f, last_name: l })); j = await r.json();
    expect(r.status === 400 && j.error === 'Please write your first and last name in full' && !calls.length, 'signup: refused at the door: ' + JSON.stringify([f, l]));
  }
  for (const [f, l] of [['Jo', 'Ng'], ["O'Neill", 'Rbtest'], ['Ōma', 'Rb'], ['T J', 'Rbtest']]) {
    reset(); r = await post(Object.assign({}, form, { first_name: f, last_name: l })); j = await r.json();
    expect(j.ok === true && calls.some(c => c[0] === 'report_public_signup' && c[1].p.mobile === ''), 'signup: names with 2 letters pass, with no mobile: ' + JSON.stringify([f, l]));
  }
  reset(); r = await post(Object.assign({}, form, { first_name: 'J', website: 'http://spam' })); j = await r.json();
  expect(j.ok === true && calls.some(c => c[0] === 'report_public_signup' && c[1].p_spam === true), 'signup: a robot (the hidden field) still reaches the database to be counted');
  expect(H.nameFull('Jo') && H.nameFull("O'N") && !H.nameFull('J.') && !H.nameFull('') && !H.nameFull(null), 'nameFull: letters counted, not characters');

  // the report: the card on only when the switch is on AND texting is set up
  reset(); r = await post({ action: 'report', token: TOK }); j = await r.json();
  expect(j.ok && j.texts.on === true && j.texts.state === 'none' && j.texts.ask.heading === 'Know the moment a home sells near you', 'report: the card\'s state and words');
  ready = false; r = await post({ action: 'report', token: TOK }); j = await r.json(); ready = true;
  expect(j.ok && j.texts.on === false, 'report: texting secrets missing: the card is off');
  answer.report_public_report = { data: { ok: true, rows: [], look: {}, texts: state('none', { on: false }) }, error: null };
  r = await post({ action: 'report', token: TOK }); j = await r.json(); delete answer.report_public_report;
  expect(j.texts.on === false, 'report: the switch off: the card is off');

  // the card
  reset(); r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901', extra: 'x', call: true, stop: 'true' }); j = await r.json();
  const tc = calls.find(c => c[0] === 'report_public_texts');
  expect(tc && JSON.stringify(tc[1].p) === JSON.stringify({ suburb: 'Rbvale', mobile: '029 9999 9901' }) && tc[1].p_token === TOK && tc[1].p_net === '203.0.113.7', 'texts: only the suburb and mobile passed (a stop that is not exactly true is not a stop)');
  expect(j.ok === true && j.texts.state === 'waiting' && !('send' in j) && sent.length === 1 && sent[0].log_id === 'rb-log-1' && sent[0].to === '+642999999901' && sent[0].purpose === 'report_first' && sent[0].ref_kind === 'report_texts',
    'texts: the first text sent at once with its log row; the answer never carries the text or its code');
  // 077: several suburbs: a list, each cut as text, a flood cut to one past the database's limit (which refuses it)
  reset(); await post({ action: 'texts', token: TOK, suburb: 'Rbvale', suburbs: ['Rbvale', ' Rbhill ', 7, null, { a: 1 }, 'x'.repeat(130)], mobile: '029 9999 9901' });
  { const s = calls.find(c => c[0] === 'report_public_texts')[1].p.suburbs; expect(Array.isArray(s) && s.length === 6 && s[0] === 'Rbvale' && s[1].trim() === 'Rbhill' && s.every(x => typeof x === 'string' && x.length <= 120), '077: every suburb passed on, as text: ' + JSON.stringify(s)); }
  reset(); await post({ action: 'texts', token: TOK, suburb: 'Rbvale', suburbs: Array(300).fill('Rbvale'), mobile: '029 9999 9901' });
  expect(calls.find(c => c[0] === 'report_public_texts')[1].p.suburbs.length === 201, '077: a flood of suburbs is cut');
  reset(); sendOk = false; r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json(); sendOk = true;
  expect(j.ok === false && j.error === H.TEXT_FAILED && j.texts.state === 'waiting', 'texts: a send that failed is said plainly (they can try again)');
  { const keep = texts.send; texts.send = async (m) => { sent.push(m); return { ok: false, unknown: true, error: 'No answer' }; };
    reset(); r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json(); texts.send = keep;
    expect(j.ok === true && j.texts.state === 'waiting' && !j.error, 'texts: a timeout (unknown) is shown as texted, never as failed (so it is not sent again)'); }
  reset(); ready = false; r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json();
  expect(j.ok === false && j.reason === 'off' && !calls.length && !sent.length, 'texts: texting not set up: refused before the database');
  r = await post({ action: 'texts', token: TOK, stop: true }); j = await r.json(); ready = true;
  const st = calls.find(c => c[0] === 'report_public_texts');
  expect(j.ok === true && j.texts.state === 'stopped' && st && JSON.stringify(st[1].p) === JSON.stringify({ stop: 'true' }) && !sent.length, 'texts: a stop is always taken, set up or not');
  for (const reason of ['off', 'too_many_texts', 'texted_today', 'number_stopped', 'busy_texts', 'closed']) {
    answer.report_public_texts = { data: { ok: false, reason }, error: null };
    reset(); r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json();
    expect(j.ok === false && j.reason === reason && !sent.length && !mails.length, 'texts: refused: ' + reason);
  }
  answer.report_public_texts = { data: { ok: false, reason: 'busy_texts', tell_tim: true, tell: 'cap', limit: 200, used: 200, tim_email: 'rb-agent@example.com' }, error: null };
  reset(); r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json();
  expect(j.reason === 'busy_texts' && !('tim_email' in j) && mails.length === 1 && mails[0][0] === 'sales_report_texts_cap' && mails[0][1].to === 'rb-agent@example.com' && /sent 200 texts/.test(mails[0][1].html), 'texts: the day\'s cap: Tim emailed once');
  answer.report_public_texts = { data: null, error: { message: 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)' } };
  r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '9' }); j = await r.json();
  expect(r.status === 400 && /^Please check your mobile number/.test(j.error), 'texts: a refusal shown plainly');
  answer.report_public_texts = { data: null, error: { message: 'relation text_log does not exist' } };
  r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json();
  expect(!JSON.stringify(j).includes('relation'), 'texts: anything else hidden');
  delete answer.report_public_texts;
  reset(); r = await post({ action: 'texts', token: 'short', suburb: 'Rbvale' }); j = await r.json();
  expect(j.reason === 'closed' && !calls.length, 'texts: not a token: closed, never asked');

  // text_open
  reset();
  for (const c of ['', 'short', 'Rb_code-00011', 'Rb code 0001', 5, null, TOK]) { r = await post({ action: 'text_open', code: c }); j = await r.json(); expect(j.ok === false && j.reason === 'closed', 'text_open: not a code: ' + c); }
  expect(!calls.length, 'text_open: codes that aren\'t codes never reach the database');
  r = await post({ action: 'text_open', code: 'Rb_code-0001' }); j = await r.json();
  expect(j.ok === true && j.token === TOK && calls[0][1].p_net === '203.0.113.7', 'text_open: the person\'s own link back');
  r = await post({ action: 'text_open', code: 'Rb_code-0002' }); j = await r.json(); expect(j.ok === false && j.reason === 'closed', 'text_open: a code that isn\'t live: closed (the page shows the teaser)');
  answer.report_public_text_open = { data: { ok: false, reason: 'busy_network' }, error: null };
  r = await post({ action: 'text_open', code: 'Rb_code-0001' }); j = await r.json(); expect(j.reason === 'busy_network', 'text_open: busy');
  answer.report_public_text_open = { data: { ok: true, token: 'not a token' }, error: null };
  r = await post({ action: 'text_open', code: 'Rb_code-0001' }); j = await r.json(); expect(j.ok === false && j.reason === 'closed', 'text_open: an answer that is not a token is never passed on');
  answer.report_public_text_open = { data: null, error: { message: 'x' } };
  r = await post({ action: 'text_open', code: 'Rb_code-0001' }); j = await r.json(); expect(j.ok === false && j.reason === 'error', 'text_open: a database error is "error"');
  answer.report_public_text_open = { data: { ok: true, token: TOK, suburb: 'Rbhill' }, error: null };
  r = await post({ action: 'text_open', code: 'Rb_code-0001' }); j = await r.json(); expect(j.ok === true && j.suburb === 'Rbhill', '077: text_open: the suburb the text was about goes with it');
  delete answer.report_public_text_open;

  // the cron actions: the secret header
  for (const [hd, why] of [[{}, 'no header'], [{ 'x-texts-secret': 'wrong' }, 'a wrong secret'], [{ 'x-texts-secret': CRON.slice(0, 63) }, 'one character short'], [{ 'x-texts-secret': CRON + 'x' }, 'one too many']]) {
    for (const action of ['texts_run', 'texts_replies']) {
      reset(); r = await post({ action }, hd); j = await r.json();
      expect(r.status === 401 && !calls.some(c => c[0] === 'report_texts_run' || c[0] === 'report_texts_reply') && !sent.length, action + ': ' + why + ': not allowed');
    }
  }
  answer.report_texts_secret = { data: null, error: null };
  reset(); r = await post({ action: 'texts_run' }, { 'x-texts-secret': '' }); expect(r.status === 401, 'texts_run: an empty header with no secret kept: not allowed');
  r = await post({ action: 'texts_run' }, { 'x-texts-secret': 'null' }); expect(r.status === 401, 'texts_run: no secret in the database: not allowed');
  answer.report_texts_secret = { data: 'short', error: null };
  r = await post({ action: 'texts_run' }, { 'x-texts-secret': 'short' }); expect(r.status === 401, 'texts_run: a short secret is never enough');
  delete answer.report_texts_secret;
  expect(H.sameSecret(CRON, CRON) && !H.sameSecret(CRON, CRON.toUpperCase()) && !H.sameSecret('', '') && !H.sameSecret('x'.repeat(31), 'x'.repeat(31)), 'sameSecret: equal and 32 characters at least');
  const cron = { 'x-texts-secret': CRON };
  reset(); ready = false; r = await post({ action: 'texts_run' }, cron); j = await r.json(); ready = true;
  expect(j.ok === true && j.ready === false && !calls.some(c => c[0] === 'report_texts_run'), 'texts_run: texting not set up: the run is not started');
  reset(); r = await post({ action: 'texts_run' }, cron); j = await r.json();
  expect(j.ok === true && j.sent === 2 && j.failed === 0 && j.unchecked === 1 && sent.length === 2 && sent.every(m => m.purpose === 'report_sold') && sent[0].log_id === 'rb-run-1' && sent[1].to === '+642999999903', 'texts_run: the day\'s texts sent, each with its log row');
  let n = 0; texts.send = async (m) => { sent.push(m); return { ok: ++n === 1 }; };
  reset(); r = await post({ action: 'texts_run' }, cron); j = await r.json();
  expect(j.sent === 1 && j.failed === 1, 'texts_run: a failed send is counted (its row says why; the next run tries again)');
  n = 0; texts.send = async (m) => { sent.push(m); return ++n === 1 ? { ok: false, unknown: true, error: 'No answer' } : { ok: true }; };
  reset(); r = await post({ action: 'texts_run' }, cron); j = await r.json();
  expect(j.sent === 1 && j.unknown === 1 && j.failed === 0, 'texts_run: a timeout is counted as unknown, not failed (never sent again by itself)');
  texts.send = async (m) => { sent.push(m); return sendOk ? { ok: true } : { ok: false, error: 'x' }; };
  answer.report_texts_run = { data: { on: false, texts: [] }, error: null };
  reset(); r = await post({ action: 'texts_run' }, cron); j = await r.json();
  expect(j.ok === true && j.on === false && !sent.length, 'texts_run: the switch off: nothing sent');
  answer.report_texts_run = { data: { on: true, texts: [], unchecked: 0, proven: 0, tell_tim: true, tim_email: 'rb-agent@example.com' }, error: null };
  reset(); r = await post({ action: 'texts_run' }, cron); j = await r.json();
  expect(mails.length === 1 && mails[0][0] === 'sales_report_texts_cap', 'texts_run: the day\'s cap reached: Tim emailed once');
  delete answer.report_texts_run;

  // replies
  const ours = { message_id: 'rb-mm-ours', ref: null };
  inbox = [{ id: 'rb-1', from: '+642999999901', words: 'STOP', at: null, ...ours }, { id: 'rb-2', from: '+642999999903', words: 'Can <b>Tim</b> call me?', at: null, ...ours }, { id: 'rb-again', from: '+642999999901', words: 'hi', at: null, ...ours },
    { id: 'rb-dberr', from: '+642999999901', words: 'hi', at: null, ...ours },
    // (review) Tim's own web-to-text or LockedOn replies on the same account: one with no original id, one whose original isn't ours
    { id: 'rb-tim-1', from: '+642999999909', words: 'STOP', at: null, message_id: null, ref: null }, { id: 'rb-tim-2', from: '+642999999909', words: 'See you at 3', at: null, message_id: 'tims-own', ref: null }];
  reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
  expect(j.ok === true && j.read === 6 && j.stops === 1 && j.told === 1 && j.waiting === 1 && j.others === 2, 'texts_replies: a stop, a reply told, one read before, one the database could not take, two not ours: ' + JSON.stringify(j));
  expect(JSON.stringify(confirmed) === JSON.stringify(['rb-1', 'rb-2', 'rb-again']), 'texts_replies: only replies fully handled are confirmed (the database error comes again; replies not ours never)');
  expect(calls.some(c => c[0] === 'report_texts_reply' && c[1].p_reply === 'rb-tim-1' && c[1].p_message === null && c[1].p_ref === null) && calls.some(c => c[0] === 'report_texts_reply' && c[1].p_reply === 'rb-tim-2' && c[1].p_message === 'tims-own')
    && !confirmed.includes('rb-tim-1') && !confirmed.includes('rb-tim-2'),
    '(fourth review) texts_replies: a reply with no original id is asked about too (the database takes only a stop from a number we texted); not ours: left alone, unconfirmed');
  expect(calls.filter(c => c[0] === 'report_texts_reply').every(c => typeof c[1].p_reply === 'string' && 'p_from' in c[1] && 'p_words' in c[1] && 'p_message' in c[1] && 'p_ref' in c[1]) && calls.some(c => c[0] === 'report_texts_reply_told' && c[1].p_id === 'rb-log-r-rb-2'), 'texts_replies: each reply logged; the told one marked told');
  const re = mails.find(m => m[0] === 'sales_report_reply');
  expect(mails.length === 1 && re && re[1].to === 'rb-agent@example.com' && /Jo Rbtest/.test(re[1].subject) && re[1].html.includes('tel:+642999999903') && re[1].html.includes('Can &lt;b&gt;Tim&lt;/b&gt; call me?') && !re[1].html.includes('<b>Tim') && !/\u2014|\u2013/.test(re[1].html),
    'texts_replies: Tim\'s one email: the number, who, and the words (escaped), no dashes');
  // 131: replies that choose a time: kept, confirmed at MessageMedia, no email to Tim; answered once the list is read, so after a STOP further down it
  {
    const keep = inbox, tm = (id, from, words) => ({ id, from, words, at: null, ...ours });
    inbox = [tm('rb-t1', '+642999999901', '5'), tm('rb-t2', '+642999999903', '9'), tm('rb-t3', '+642999999903', 'STOP')];
    answer.report_texts_replies_state = a => ({ data: { ok: true, held: false }, error: null });
    answer.report_text_time_send = a => ({ data: a.p_log === 'rb-log-t-rb-t1' ? { log_id: 'rb-tq-1', to: '+642999999901', body: 'Done. 5pm' } : null, error: null });
    reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
    const k = calls.map(c => c[0]), order = k.indexOf('report_text_time_send') > k.lastIndexOf('report_texts_reply');
    expect(j.times === 2 && j.timed === 1 && j.stops === 1 && j.waiting === 0 && j.clean === true && !mails.length && confirmed.join() === 'rb-t1,rb-t2,rb-t3' && order && sent.length === 1 && sent[0].body === 'Done. 5pm' && sent[0].purpose === 'report_time' && sent[0].log_id === 'rb-tq-1',
      '131 texts_replies: two times kept, the STOP read before any answer, one answer sent (the stopped number gets none): ' + JSON.stringify([j, sent, confirmed]));
    // the newest of two times from one number is the one kept (whatever order the list has), and answered once
    inbox = [{ ...tm('rb-t7', '+642999999901', '9'), at: '2027-01-02T01:00:00Z' }, { ...tm('rb-t6', '+642999999901', '5'), at: '2027-01-02T00:00:00Z' }];
    const asked = []; answer.report_text_time_send = a => { asked.push(a.p_log); return { data: null, error: null }; };
    reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
    expect(calls.filter(c => c[0] === 'report_texts_reply').map(c => c[1].p_reply).join() === 'rb-t6,rb-t7' && asked.join() === 'rb-log-t-rb-t7', '131 texts_replies: oldest first, one answer a number: ' + asked);
    // never an answer when the read was not clean (a STOP may be unread), nor before its state is kept
    inbox = [tm('rb-t8', '+642999999901', '5'), tm('rb-dberr', '+642999999903', 'STOP it')]; const was = answer.report_texts_reply;
    answer.report_texts_reply = a => a.p_reply === 'rb-dberr' ? { data: null, error: { message: 'timeout' } } : { data: { ok: true, time: true, log_id: 'rb-log-t-' + a.p_reply }, error: null };
    asked.length = 0; reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
    expect(j.clean === false && j.times === 1 && j.timed === 0 && !asked.length && !sent.length, '131 texts_replies: a STOP that could not be kept: no answer goes: ' + JSON.stringify(j));
    if (was) answer.report_texts_reply = was; else delete answer.report_texts_reply;
    inbox = [tm('rb-t9', '+642999999901', '5')]; reset(); await post({ action: 'texts_replies' }, cron);
    { const k = calls.map(c => c[0]); expect(k.indexOf('report_texts_replies_state') > 0 && k.indexOf('report_text_time_send') > k.indexOf('report_texts_replies_state'), '131 texts_replies: the state is kept before any answer: ' + k); }
    answer.report_text_time_send = () => ({ data: { tell_tim: true, tim_email: 'rb-agent@example.com', limit: 200 }, error: null });
    inbox = [tm('rb-t4', '+642999999901', '5')]; reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
    expect(j.times === 1 && j.timed === 0 && !sent.length && mails.length === 1 && mails[0][0] === 'sales_report_texts_cap', '131 texts_replies: at the day\'s limit no answer goes, and Tim hears of the limit: ' + JSON.stringify([j, mails.map(m => m[0])]));
    answer.report_text_time_send = () => ({ data: null, error: { message: 'timeout' } });
    inbox = [tm('rb-t5', '+642999999901', '5')]; reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
    expect(j.ok === true && j.clean === true && confirmed.join() === 'rb-t5' && !sent.length, '131 texts_replies: an answer that could not be made stops nothing');
    answer.report_texts_replies_state = a => ({ data: { ok: true, held: true }, error: null }); answer.report_text_time_send = () => ({ data: { log_id: 'rb-tq-9', to: '+642999999901', body: 'Done' }, error: null });
    reset(); await post({ action: 'texts_replies' }, cron); expect(!sent.length, '131 texts_replies: texts held: no answer'); delete answer.report_texts_replies_state;
    delete answer.report_text_time_send; inbox = keep;
    // the page's tap: the hour alone goes to the database, and nothing is sent
    answer.report_public_texts = a => ({ data: { ok: true, texts: state('on', { hour: 17, hours: [9, 11, 13, 15, 17] }), send: null }, error: null });
    reset(); r = await post({ action: 'texts', token: TOK, hour: '17', suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json(); delete answer.report_public_texts;
    const c = calls.find(x => x[0] === 'report_public_texts');
    expect(j.ok === true && j.texts.hour === 17 && j.texts.hours.length === 5 && JSON.stringify(c[1].p) === '{"hour":"17"}' && !sent.length, '131 texts: a time picked on the page: ' + JSON.stringify([c && c[1].p, j]));
  }
  inbox = [{ id: 'rb-3', from: '+642999999903', words: 'Thanks', at: null, ...ours }];
  reset(); mailFail = true; r = await post({ action: 'texts_replies' }, cron); j = await r.json(); mailFail = false;
  expect(j.told === 0 && j.waiting === 1 && !confirmed.length && !calls.some(c => c[0] === 'report_texts_reply_told'), 'texts_replies: Tim\'s email failed: not marked told, not confirmed (told on the next run)');
  answer.report_texts_reply = { data: { ok: true, stop: false, tell_tim: true, log_id: 'rb-x', tim_email: null, from: '+642999999903', words: 'x', who: [] }, error: null };
  reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json(); delete answer.report_texts_reply;
  expect(j.waiting === 1 && !confirmed.length && !mails.length, 'texts_replies: no email on Tim\'s profile: kept for later');
  // (review) a stop that came with no number we could match: Tim told once, then confirmed
  inbox = [{ id: 'rb-stop-nonum', from: '', words: 'STOP', at: null, ...ours }];
  reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
  { const em = mails.find(m => m[0] === 'sales_report_reply');
    expect(j.told === 1 && JSON.stringify(confirmed) === '["rb-stop-nonum"]' && em && /Unknown number/.test(em[1].html) && /no number we could match/.test(em[1].html), 'texts_replies: a stop with no number: Tim emailed once, confirmed'); }
  // (fourth review) a STOP with neither its original message id nor our reference, from a number we texted lately: the database takes it
  inbox = [{ id: 'rb-noid-stop', from: '+642999999931', words: 'STOP', at: null, message_id: null, ref: null }, { id: 'rb-noid-hi', from: '+642999999931', words: 'Hi there', at: null, message_id: null, ref: null },
    { id: 'rb-unk-stop', from: '+642999999931', words: 'Stop', at: null, message_id: 'rb-mm-not-held', ref: null },   // (fifth review) an id we don't hold
    { id: 'rb-unk-by', from: '+642999999931', words: 'Can you stop by at 5?', at: null, message_id: 'rb-mm-not-held', ref: null }];   // (sixth review) not bare: left alone
  reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
  expect(j.stops === 2 && j.others === 2 && j.told === 2 && JSON.stringify(confirmed) === '["rb-noid-stop","rb-unk-stop"]' && mails.filter(m => m[0] === 'sales_report_reply').length === 2
    && ['rb-log-bn-rb-noid-stop', 'rb-log-bn-rb-unk-stop'].every(id => calls.some(c => c[0] === 'report_texts_reply_told' && c[1].p_id === id)) && calls.some(c => c[0] === 'report_texts_reply' && c[1].p_reply === 'rb-noid-stop' && c[1].p_message === null && c[1].p_ref === null)
    && calls.some(c => c[0] === 'report_texts_reply' && c[1].p_reply === 'rb-unk-stop' && c[1].p_message === 'rb-mm-not-held'),
    '(fourth review) texts_replies: a STOP with no ids from a number we texted: stopped and confirmed, (sixth review) Tim emailed and each marked told; any other reply with no ids, or more than the bare word with an id we don\'t hold, left alone: ' + JSON.stringify(j));
  reset(); ready = false; r = await post({ action: 'texts_replies' }, cron); j = await r.json(); ready = true;
  expect(j.ready === false && !calls.some(c => c[0] === 'report_texts_reply'), 'texts_replies: texting not set up: nothing read');
  inbox = [];

  // "Ask Tim to call me" with a mobile
  reset(); r = await post({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }); j = await r.json();
  const ci = calls.findIndex(c => c[0] === 'report_public_texts'), mi = calls.findIndex(c => c[0] === 'report_public_more');
  expect(ci >= 0 && mi > ci && JSON.stringify(calls[ci][1].p) === JSON.stringify({ call: 'true', mobile: '029 9999 9902', ready: 'true' }) && !('mobile' in calls[mi][1].p), 'more: the mobile kept first (report_public_texts, call), never passed to report_public_more');
  expect(j.ok === true && j.mobile.mobile === '029 9999 9902' && j.mobile.checked === false && sent.length === 1 && sent[0].purpose === 'report_call' && sent[0].log_id === 'rb-log-call', 'more: the call saved, then its one text sent');
  const cm = mails.find(m => m[0] === 'sales_report_call');
  expect(cm && cm[1].html.includes('tel:02999999902') && cm[1].html.includes('(not checked yet)'), 'more: Tim\'s email gives the number, "not checked yet"');
  // 110: a text to a number typed here counts with the forms: an IPv6 caller's /48 goes with it, as the forms send it; none for IPv4, or a stop
  { const was = [answer.report_public_texts, answer.report_public_more], v6 = { 'x-forwarded-for': '2001:db8:1:2::9' }, given = () => calls.find(c => c[0] === 'report_public_texts')[1];
    reset(); await post({ action: 'texts', token: TOK, suburbs: ['Rbvale'], mobile: '029 9999 9902' }, v6); expect(given().p.wide === '2001:db8:1::/48' && given().p_net === '2001:db8:1:2::/64', '110 the card: an IPv6 network\'s wider key: ' + JSON.stringify(given()));
    reset(); await post({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }, v6); expect(given().p.wide === '2001:db8:1::/48', '110 a call: the same: ' + JSON.stringify(given()));
    reset(); await post({ action: 'texts', token: TOK, stop: true }, v6); expect(JSON.stringify(given().p) === '{"stop":"true"}', '110 a stop: never counted');
    // a number that is sent nothing (its holder has stopped these texts) answers as one that is: the same words, no sooner
    const hq = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { }, texts, signupMs: 200 }), took = async b => { const t = Date.now(), x = await (await hq(new Request('https://x/f', { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.7' }, body: JSON.stringify(Object.assign({ token: TOK }, b)) }))).text(); return [x, Date.now() - t]; };
    const T = send => ({ data: { ok: true, texts: { on: true, state: 'waiting', mobile: '029 9999 9902', texted: true }, send, already_texted: false }, error: null }), C = send => ({ data: { ok: true, mobile: '029 9999 9902', checked: false, send }, error: null }), q_ = { log_id: 'rb-log-q', to: '+642999999902', body: 'rb', purpose: 'report_first' };
    for (const [b, make] of [[{ action: 'texts', suburbs: ['Rbvale'], mobile: '029 9999 9902' }, T], [{ action: 'more', call: true, mobile: '029 9999 9902' }, C]]) {
      reset(); answer.report_public_texts = make(q_); const a1 = await took(b), n1 = sent.length; reset(); answer.report_public_texts = make(null); const a2 = await took(b);
      expect(n1 === 1 && !sent.length && a1[0] === a2[0] && [a1, a2].every(x => x[1] >= 195 && x[1] < 390), '110 ' + b.action + ': a stopped number answers as any other, at the same time: ' + JSON.stringify([a1, a2])); }
    [answer.report_public_texts, answer.report_public_more] = was; }
  // (fifth review) the call's text refused by the site's cap: the call still goes to Tim, and the day's first refusal emails him the cap
  answer.report_public_texts = { data: { ok: true, mobile: '029 9999 9902', checked: false, send: null, tell_tim: true, tell: 'cap', limit: 200, used: 200, tim_email: 'rb-agent@example.com' }, error: null };
  reset(); r = await post({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }); j = await r.json();
  { const cap = mails.filter(m => m[0] === 'sales_report_texts_cap');
    expect(j.ok === true && j.mobile.mobile === '029 9999 9902' && !sent.length && cap.length === 1 && cap[0][1].to === 'rb-agent@example.com' && /sent 200 texts/.test(cap[0][1].html)
      && mails.some(m => m[0] === 'sales_report_call') && !('tell_tim' in j) && !('tim_email' in j),
      '(fifth review) more: the call\'s text refused by the cap: the call kept and Tim emailed, the cap email sent once: ' + JSON.stringify(mails.map(m => m[0]))); }
  answer.report_public_texts = { data: { ok: true, mobile: '029 9999 9902', checked: false, send: null, tell_tim: false }, error: null };
  reset(); r = await post({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }); j = await r.json();
  expect(j.ok === true && !mails.some(m => m[0] === 'sales_report_texts_cap') && mails.some(m => m[0] === 'sales_report_call'), '(fifth review) more: the cap refused again the same day: no second cap email');
  answer.report_public_texts = { data: { ok: true, mobile: '029 9999 9901', checked: true, send: null }, error: null };
  reset(); r = await post({ action: 'more', token: TOK, call: true }); j = await r.json();
  expect(j.ok && !sent.length && mails.find(m => m[0] === 'sales_report_call')[1].html.includes('(checked by text)'), 'more: a checked mobile: no text, Tim\'s email says "checked by text"');
  // (review) a mobile given on the old form (no request: checked null): the email says nothing about checking
  answer.report_public_texts = { data: { ok: true, mobile: '029 9999 9906', checked: null, send: null }, error: null };
  reset(); r = await post({ action: 'more', token: TOK, call: true }); j = await r.json();
  { const em = mails.find(m => m[0] === 'sales_report_call');
    expect(j.ok && em && em[1].html.includes('tel:02999999906') && !/checked/.test(em[1].html), 'more: an old form\'s mobile: Tim\'s email gives it with nothing about checking'); }
  answer.report_public_texts = { data: { ok: true, mobile: null, checked: false, send: null }, error: null };
  reset(); r = await post({ action: 'more', token: TOK, call: true }); j = await r.json();
  expect(r.status === 400 && /mobile/.test(j.error) && !calls.some(c => c[0] === 'report_public_more') && !mails.length, 'more: no mobile anywhere: asked for, nothing saved');
  delete answer.report_public_texts;
  answer.report_public_more = { data: { ok: false, reason: 'busy' }, error: null };
  reset(); r = await post({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }); j = await r.json(); delete answer.report_public_more;
  expect(j.reason === 'busy' && !sent.length && calls.some(c => c[0] === 'text_log_result' && c[1].p_id === 'rb-log-call' && /not saved/.test(c[1].p_error)), 'more: the call not saved (busy): its text not sent, its row let go');
  answer.report_public_texts = { data: null, error: { message: 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)' } };
  reset(); r = await post({ action: 'more', token: TOK, call: true, mobile: '12' }); j = await r.json(); delete answer.report_public_texts;
  expect(r.status === 400 && /^Please check your mobile number/.test(j.error) && !calls.some(c => c[0] === 'report_public_more'), 'more: a mobile that isn\'t one: said plainly, nothing saved');
  reset(); r = await post({ action: 'more', token: TOK, timing: 'soon' }); j = await r.json();
  expect(j.ok && !calls.some(c => c[0] === 'report_public_texts') && !('mobile' in j), 'more: no call: the mobile is not asked about');
  // no engine at all (an older deploy): the card is off, a queued text is let go
  const h0 = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { } });
  reset(); r = await h0(new Request('https://x/f', { method: 'POST', body: JSON.stringify({ action: 'report', token: TOK }) })); j = await r.json();
  expect(j.texts.on === false, 'no texting engine: the card is off');
  reset(); r = await h0(new Request('https://x/f', { method: 'POST', body: JSON.stringify({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }) })); j = await r.json();
  expect(j.ok && calls.some(c => c[0] === 'report_public_texts' && c[1].p.ready === 'false') && !calls.some(c => c[0] === 'text_log_result') && calls.some(c => c[0] === 'report_public_more'),
    '(third review) no texting engine: the call is saved, the database told texting is not ready (so no text is queued and no words are kept with the call)');
  // (third review) the secrets missing (ready false): the same, the call goes on with no text
  reset(); ready = false; r = await post({ action: 'more', token: TOK, call: true, mobile: '029 9999 9902' }); j = await r.json(); ready = true;
  expect(j.ok && calls.some(c => c[0] === 'report_public_texts' && c[1].p.ready === 'false') && !sent.length && !calls.some(c => c[0] === 'text_log_result') && j.mobile.mobile === '029 9999 9902',
    '(third review) more: texting secrets missing: the database is told not ready, no text, the call still goes to Tim');

  // (second review) the card: a number this request texted before (no second text): said so; a failed first text says no text went
  answer.report_public_texts = { data: { ok: true, texts: state('waiting', { texted: true }), send: null, already_texted: true }, error: null };
  reset(); r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json(); delete answer.report_public_texts;
  expect(j.ok === true && j.already_texted === true && !sent.length, '(second review) texts: already texted that number: no text, the page told');
  reset(); sendOk = false; r = await post({ action: 'texts', token: TOK, suburb: 'Rbvale', mobile: '029 9999 9901' }); j = await r.json(); sendOk = true;
  expect(j.ok === false && j.texts.texted === false && !('already_texted' in j), '(second review) texts: a failed first text: the state says no text went (as a reload says)');

  // (second review) the daily run in batches, against the clock: a slow sender; the batches that would end past the run's time are let
  // go (their rows say so), never marked unknown
  {
    const slow = { ready: () => true, send: async () => { throw new Error('one at a time is not used'); }, replies: async () => [], confirm: async () => true,
      sendMany: async (ms) => { sent.push(...ms); await new Promise(ok => setTimeout(ok, 100)); return ms.map(() => ({ ok: true, provider_id: 'rb-mm' })); } };
    const five = Array.from({ length: 5 }, (_, i) => ({ log_id: 'rb-run-' + i, to: '+64299999990' + i, body: 'Just sold in Rbvale ' + i }));
    answer.report_texts_run = { data: { on: true, texts: five, unchecked: 0, proven: 0 }, error: null };
    const hs = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { }, texts: slow, batchSize: 2, runBudgetMs: 150, sendWaitMs: 80 });
    reset(); r = await hs(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_run' }) })); j = await r.json();
    const lat = calls.filter(c => c[0] === 'text_log_result');
    expect(j.ok === true && j.sent === 2 && j.later === 3 && j.unknown === 0 && j.failed === 0 && sent.length === 2 && sent.every(m => m.purpose === 'report_sold' && /^rb-run-[01]$/.test(m.log_id))
      && lat.length === 3 && lat.every(c => c[1].p_error === H.RUN_LATER && !c[1].p_unknown && /^rb-run-[234]$/.test(c[1].p_id)),
      '(second review) texts_run: one batch of 2 in time, the other 3 let go for the next run (not unknown): ' + JSON.stringify(j));
    const fast = Object.assign({}, slow, { sendMany: async (ms) => { sent.push(...ms); return ms.map((_, n) => n === 0 ? { ok: false, unknown: true } : { ok: true }); } });
    const hf = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { }, texts: fast, batchSize: 100 });
    reset(); r = await hf(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_run' }) })); j = await r.json();
    expect(j.sent === 4 && j.unknown === 1 && j.later === 0 && sent.length === 5 && !calls.some(c => c[0] === 'text_log_result'), '(second review) texts_run: all five in one POST, one unknown');
    delete answer.report_texts_run;
  }

  // (second review) replies page after page; a full page with none of ours handled stops the run (starved); a stop with words: done, and
  // Tim emailed the words too
  {
    const mk = (n, pre, mine) => Array.from({ length: n }, (_, i) => ({ id: pre + i, from: '+642999999901', words: 'Thanks', at: null, message_id: mine ? 'rb-mm-ours' : 'tims-own', ref: null }));
    let pagesQ = [mk(100, 'rb-pa', true), mk(2, 'rb-pb', true)];
    const paged = { ready: () => true, send: async () => ({ ok: true }), replies: async () => [], confirm: async (ids) => { confirmed.push(...ids); return true; },
      replyPage: async () => { const p = pagesQ.shift() || []; return { replies: p, full: p.length >= 100 }; } };
    answer.report_texts_reply = (a) => ({ data: { ok: true, again: true }, error: null });
    const hp = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: paged });
    reset(); r = await hp(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    expect(j.pages === 2 && j.read === 102 && confirmed.length === 102 && j.starved === false, '(second review) texts_replies: a full page confirmed, then the next page read: ' + JSON.stringify(j));
    pagesQ = [mk(100, 'rb-pc', false), mk(2, 'rb-pd', true)];
    delete answer.report_texts_reply;
    reset(); r = await hp(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    expect(j.pages === 1 && j.starved === true && j.others === 100 && !confirmed.length, '(second review) texts_replies: a full page of replies that are not ours: stops, says starved (ours may be behind them)');

    // (third review) starved reaches Tim: the state kept in the database (texts held), his email once a day through the one sender; a clean
    // read lifts it; 10 full pages are starved too; a page that could not be read says nothing
    let told = true, stateCalls = [];
    answer.report_texts_replies_state = (a) => { stateCalls.push(a.p_state); return { data: a.p_state === 'starved' ? Object.assign({ ok: true, held: true, tell_tim: told }, told ? { tim_email: 'rb-agent@example.com' } : {}) : { ok: true, held: false }, error: null }; };
    pagesQ = [mk(100, 'rb-pe', false)];
    reset(); r = await hp(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    { const em = mails.find(m => m[0] === 'sales_report_texts_starved');
      expect(j.starved === true && j.held === true && j.told_starved === true && JSON.stringify(stateCalls) === '["starved"]' && mails.length === 1 && em && em[1].to === 'rb-agent@example.com'
        && /buried among the other replies on your MessageNet account/.test(em[1].html) && /a STOP from someone may be missed/.test(em[1].html) && /sub-account just for the portal/.test(em[1].html)
        && /sends no new texts until/.test(em[1].html) && /once a day at most/.test(em[1].html) && !/\u2014|\u2013/.test(em[1].html + em[1].subject),
        '(third review) texts_replies: starved: held in the database and Tim emailed in plain words (buried replies, a STOP may be missed, the sub-account fixes it): ' + JSON.stringify(j)); }
    told = false; stateCalls = []; pagesQ = [mk(100, 'rb-pf', false)];
    reset(); r = await hp(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    expect(j.starved === true && j.held === true && j.told_starved === false && !mails.length && JSON.stringify(stateCalls) === '["starved"]', '(third review) texts_replies: starved again the same day: held, no second email');
    told = true; stateCalls = []; pagesQ = [mk(100, 'rb-pg', false)];
    const hm = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); throw new Error('SMTP down'); }, texts: paged });
    reset(); r = await hm(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    expect(j.starved === true && j.told_starved === false && JSON.stringify(stateCalls) === '["starved","unsent"]', '(third review) texts_replies: Tim\'s email failed: the day\'s mark let go, so the next starved read tells him: ' + JSON.stringify(stateCalls));
    stateCalls = []; pagesQ = Array.from({ length: 12 }, (_, k) => mk(100, 'rb-ten' + k + '-', true));
    answer.report_texts_reply = (a) => ({ data: { ok: true, again: true }, error: null });
    reset(); r = await hp(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    delete answer.report_texts_reply;
    expect(j.pages === 10 && j.confirmed === 1000 && j.starved === true && JSON.stringify(stateCalls) === '["starved"]' && mails.some(m => m[0] === 'sales_report_texts_starved'),
      '(third review) texts_replies: ten full pages in one run: starved too (more wait behind them): ' + JSON.stringify(j));
    stateCalls = []; pagesQ = [mk(3, 'rb-ph', false)];
    reset(); r = await hp(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    expect(j.clean === true && j.starved === false && j.held === false && JSON.stringify(stateCalls) === '["clean"]' && !mails.length, '(third review) texts_replies: a read that reaches the end of the list is clean: the hold lifted');
    stateCalls = [];
    const broken = Object.assign({}, paged, { replyPage: async () => ({ replies: [], full: false, ok: false }) });
    const hb = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { }, texts: broken });
    reset(); r = await hb(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json();
    expect(j.clean === false && j.starved === false && j.fault === true && JSON.stringify(stateCalls) === '["unread"]', '(third review) texts_replies: a page that could not be read is neither clean nor starved (the hold stays as it is; fourth review: said as unread)');
    // (fourth review) a fake of report_texts_replies_state that keeps its state as 071 does: starved (Tim told once a day), clean (keeps
    // when), unread (held as stale when texting is on with no clean read: Tim told once a day), unsent and stale_unsent (a day's mark let go)
    const mkState = (o) => { const S = Object.assign({ starved: false, starvedTold: false, clean: false, staleTold: false, on: true, since: null, calls: [] }, o || {});
      const hold = () => S.starved ? 'starved' : S.on && !S.clean ? 'stale' : null;
      S.fn = (a) => { S.calls.push(a.p_state);
        if (a.p_state === 'clean') { S.starved = false; S.clean = true; return { data: { ok: true, held: !!hold() }, error: null }; }
        if (a.p_state === 'starved') { S.starved = true; const t = !S.starvedTold; S.starvedTold = true; return { data: Object.assign({ ok: true, held: true, tell_tim: t }, t ? { tim_email: 'rb-agent@example.com' } : {}), error: null }; }
        if (a.p_state === 'unsent') { S.starvedTold = false; return { data: { ok: true, held: !!hold() }, error: null }; }
        if (a.p_state === 'stale_unsent') { S.staleTold = false; return { data: { ok: true, held: !!hold() }, error: null }; }
        if (a.p_state === 'unread') { const h_ = hold(); let stale = null;
          if (h_ === 'stale') { stale = S.staleTold ? { tell_tim: false } : { tell_tim: true, tim_email: 'rb-agent@example.com', since: S.since }; S.staleTold = true; }
          return { data: Object.assign({ ok: true, held: !!h_, hold: h_ }, stale ? { stale } : {}), error: null }; }
        return { data: null, error: { message: 'Not a replies state' } };
      };
      return S; };
    const cronPost = (hx) => hx(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) }));

    // (fourth review) MUST: starved is decided by what could be confirmed. One of ours whose email to Tim fails (not confirmable) and 99
    // that are not ours fill a full page: nothing on it can be confirmed, so the next read gives the same page. Over 3 runs: held each
    // time, Tim told once (the reply email is tried each run)
    {
      const S = mkState({ clean: true });
      answer.report_texts_replies_state = S.fn;
      const page = (who) => [{ id: 'rb-m1-ours', from: '+642999999903', words: 'Can Tim call me?', at: null, message_id: 'rb-mm-ours', ref: null }].concat(mk(99, 'rb-m1-not', false)).map((x, n) => n === 0 && who ? Object.assign({}, x, { id: who }) : x);
      const pr = Object.assign({}, paged, { replyPage: async () => ({ replies: page(null), full: true, ok: true }) });
      const hr = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); if (k === 'sales_report_reply') throw new Error('SMTP down'); }, texts: pr });
      const runs = [];
      reset();
      for (let k = 0; k < 3; k++) { r = await cronPost(hr); runs.push(await r.json()); }
      expect(runs.every(x => x.starved === true && x.held === true && x.pages === 1 && x.confirmed === 0 && x.waiting === 1 && x.others === 99 && x.clean === false)
        && mails.filter(m => m[0] === 'sales_report_texts_starved').length === 1 && mails.filter(m => m[0] === 'sales_report_reply').length === 3 && !confirmed.length
        && JSON.stringify(S.calls) === '["starved","starved","starved"]',
        '(fourth review) texts_replies: one of ours whose email fails and 99 not ours: nothing on the full page can be confirmed: starved, held, Tim told once over 3 runs: ' + JSON.stringify(runs.map(x => [x.starved, x.held, x.told_starved])));
      // the same with one of ours the database could not take (an error)
      S.calls = [];
      const pd = Object.assign({}, paged, { replyPage: async () => ({ replies: page('rb-dberr'), full: true, ok: true }) });
      const hd = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: pd });
      reset(); r = await cronPost(hd); j = await r.json();
      expect(j.starved === true && j.waiting === 1 && j.others === 99 && !confirmed.length && JSON.stringify(S.calls) === '["starved"]', '(fourth review) texts_replies: one of ours the database could not take and 99 not ours: starved: ' + JSON.stringify(j));
      // a full page on which some could be confirmed: read on (the next page differs), then the end of the list: clean
      S.calls = []; let q = [[{ id: 'rb-m2-ours', from: '+642999999903', words: 'Thanks', at: null, message_id: 'rb-mm-ours', ref: null }].concat(mk(99, 'rb-m2-not', false)), mk(3, 'rb-m2-end', false)];
      const pc = Object.assign({}, paged, { replyPage: async () => { const x = q.shift() || []; return { replies: x, full: x.length >= 100, ok: true }; } });
      const hc = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: pc });
      reset(); r = await cronPost(hc); j = await r.json();
      expect(j.starved === false && j.clean === true && j.pages === 2 && j.confirmed === 1 && JSON.stringify(confirmed) === '["rb-m2-ours"]' && JSON.stringify(S.calls) === '["clean"]',
        '(fourth review) texts_replies: a full page with one confirmed reads on, and the end of the list is clean: ' + JSON.stringify(j));
      // a confirm that failed: a fault (neither clean nor starved)
      S.calls = [];
      answer.report_texts_reply = (a) => ({ data: { ok: true, again: true }, error: null });
      const pf2 = Object.assign({}, paged, { replyPage: async () => ({ replies: mk(100, 'rb-m3-', true), full: true, ok: true }), confirm: async () => false });
      const hf2 = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: pf2 });
      reset(); r = await cronPost(hf2); j = await r.json(); delete answer.report_texts_reply;
      expect(j.starved === false && j.clean === false && j.fault === true && j.confirmed === 0 && JSON.stringify(S.calls) === '["unread"]', '(fourth review) texts_replies: a confirm that failed is a fault: unread: ' + JSON.stringify(j));
      // (fifth review) the end of the list reached, but one of ours the database could not take (it comes again): not clean, unread;
      // the same when Tim's email about one of ours failed; with none waiting, clean
      S.calls = [];
      const endPg = (first) => Object.assign({}, paged, { replyPage: async () => ({ replies: [Object.assign({ from: '+642999999903', words: 'Can Tim call me?', at: null, message_id: 'rb-mm-ours', ref: null }, { id: first }), { id: 'rb-m4-ok', from: '+642999999903', words: 'STOP', at: null, message_id: 'rb-mm-ours', ref: null }].concat(mk(2, 'rb-m4-not', false)), full: false, ok: true }) });
      const hw = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: endPg('rb-dberr') });
      reset(); r = await cronPost(hw); j = await r.json();
      expect(j.clean === false && j.starved === false && j.fault === false && j.partial === false && j.waiting === 1 && j.stops === 1 && JSON.stringify(confirmed) === '["rb-m4-ok"]' && JSON.stringify(S.calls) === '["unread"]',
        '(fifth review) texts_replies: a page that is not full with one of ours the database could not take: not clean (unread), the rest confirmed: ' + JSON.stringify(j));
      S.calls = [];
      const hwm = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); if (k === 'sales_report_reply') throw new Error('SMTP down'); }, texts: endPg('rb-m4-call') });
      reset(); r = await cronPost(hwm); j = await r.json();
      expect(j.clean === false && j.waiting === 1 && j.told === 0 && JSON.stringify(confirmed) === '["rb-m4-ok"]' && JSON.stringify(S.calls) === '["unread"]',
        '(fifth review) texts_replies: a page that is not full with one of ours whose email to Tim failed: not clean (unread): ' + JSON.stringify(j));
      S.calls = [];
      const hwc = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: endPg('rb-m4-call') });
      reset(); r = await cronPost(hwc); j = await r.json();
      expect(j.clean === true && j.waiting === 0 && j.told === 1 && JSON.stringify(confirmed) === '["rb-m4-call","rb-m4-ok"]' && JSON.stringify(S.calls) === '["clean"]',
        '(fifth review) texts_replies: every reply of ours handled: clean: ' + JSON.stringify(j));
    }

    // (fourth review) SHOULD: a replies read that always faults holds texts (stale) and Tim is emailed once a day that they are paused;
    // the first clean read lifts it
    {
      const S = mkState({ since: '9:15am on 21 Dec' });
      answer.report_texts_replies_state = S.fn;
      const hb2 = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: broken });
      reset(); r = await cronPost(hb2); j = await r.json();
      const em = mails.find(m => m[0] === 'sales_report_texts_stale');
      expect(j.fault === true && j.held === true && j.told_stale === true && mails.length === 1 && em && em[1].to === 'rb-agent@example.com' && em[1].subject === 'Sales report: portal texts are paused'
        && em[1].html.includes('Portal texts are paused because replies to them could not be read since 9:15am on 21 Dec.') && /sends no new texts/.test(em[1].html) && /once a day at most/.test(em[1].html)
        && !/\u2014|\u2013/.test(em[1].html + em[1].subject), '(fourth review) texts_replies: a fault while no clean read in 2 hours: held, Tim emailed in plain words: ' + JSON.stringify(j));
      reset(); r = await cronPost(hb2); j = await r.json();
      expect(j.held === true && j.told_stale === false && !mails.length, '(fourth review) texts_replies: the same day again: held, no second email');
      S.staleTold = false; S.calls = [];
      const hbm = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); throw new Error('SMTP down'); }, texts: broken });
      reset(); r = await cronPost(hbm); j = await r.json();
      expect(j.told_stale === false && JSON.stringify(S.calls) === '["unread","stale_unsent"]', '(fourth review) texts_replies: the paused email failed: its day\'s mark let go, so the next read tells him: ' + JSON.stringify(S.calls));
      S.calls = [];
      const hok = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts: Object.assign({}, paged, { replyPage: async () => ({ replies: [], full: false, ok: true }) }) });
      reset(); r = await cronPost(hok); j = await r.json();
      expect(j.clean === true && j.held === false && JSON.stringify(S.calls) === '["clean"]' && !mails.length, '(fourth review) texts_replies: the first clean read lifts it (a fresh switch-on is lifted the same way)');
      expect(H.staleEmail(null).html.includes('could not be read since texting was switched on.') && H.staleEmail('<b>x</b>').html.includes('since texting was switched on.'), '(fourth review) the paused email: never read cleanly, said so; anything that is not a time is not shown');
      // the daily run while held as stale: nothing sent, and Tim told (the database hands over the email once a day)
      answer.report_texts_run = { data: { on: true, held: true, hold: 'stale', stale: { tell_tim: true, tim_email: 'rb-agent@example.com', since: null }, texts: [{ log_id: 'rb-run-s', to: '+642999999901', body: 'Just sold in Rbvale' }], unchecked: 0, proven: 0 }, error: null };
      reset(); S.calls = []; r = await post({ action: 'texts_run' }, cron); j = await r.json();
      expect(j.held === true && j.hold === 'stale' && j.told_stale === true && j.sent === 0 && !sent.length && mails.length === 1 && mails[0][0] === 'sales_report_texts_stale' && !S.calls.length,
        '(fourth review) texts_run: held as stale: nothing sent, Tim emailed that texts are paused: ' + JSON.stringify(j));
      mailFail = true; reset(); S.calls = []; r = await post({ action: 'texts_run' }, cron); j = await r.json(); mailFail = false;
      expect(j.told_stale === false && JSON.stringify(S.calls) === '["stale_unsent"]', '(fourth review) texts_run: the paused email failed: its day\'s mark let go');
      delete answer.report_texts_run;
    }

    // (fourth review) NOTE: the replies read has its own clock (it stops before 50 seconds, inside the cron's 60 second wait). A read cut
    // short is neither clean nor starved; what was handled is confirmed
    {
      const S = mkState({ clean: true });
      answer.report_texts_replies_state = S.fn;
      answer.report_texts_reply = (a) => ({ data: { ok: true, again: true }, error: null });
      let n7 = 0;
      const slowPg = Object.assign({}, paged, { replyPage: async () => { await new Promise(ok => setTimeout(ok, 100)); return { replies: mk(100, 'rb-slow' + (n7++) + '-', true), full: true, ok: true }; } });
      const h7 = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { }, texts: slowPg, repliesBudgetMs: 150 });
      reset(); r = await cronPost(h7); j = await r.json();
      expect(j.partial === true && j.clean === false && j.starved === false && j.pages === 2 && j.confirmed === 100 && confirmed.length === 100 && JSON.stringify(S.calls) === '["unread"]',
        '(fourth review) texts_replies: a slow read stops on its clock: the first page confirmed, the second cut short: neither clean nor starved: ' + JSON.stringify(j));
      S.calls = [];
      const slowEnd = Object.assign({}, paged, { replyPage: async () => { await new Promise(ok => setTimeout(ok, 200)); return { replies: mk(3, 'rb-slowend-', true), full: false, ok: true }; } });
      const h7b = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async () => { }, texts: slowEnd, repliesBudgetMs: 150 });
      reset(); r = await cronPost(h7b); j = await r.json();
      expect(j.partial === true && j.clean === false && !confirmed.length && JSON.stringify(S.calls) === '["unread"]', '(fourth review) texts_replies: the end of the list reached out of time is not clean (its replies were not handled): ' + JSON.stringify(j));
      expect(H.REPLIES_BUDGET_MS === 50000, '(fourth review) the replies read stops before 50 seconds');
      delete answer.report_texts_reply;
    }
    delete answer.report_texts_replies_state;
    // the daily run while held: nothing sent, even if texts came back
    answer.report_texts_run = { data: { on: true, held: true, texts: [{ log_id: 'rb-run-h', to: '+642999999901', body: 'Just sold in Rbvale' }], unchecked: 0, proven: 0 }, error: null };
    reset(); r = await post({ action: 'texts_run' }, cron); j = await r.json(); delete answer.report_texts_run;
    expect(j.ok === true && j.held === true && j.sent === 0 && !sent.length, '(third review) texts_run: held (replies starved): nothing sent');
  }
  answer.report_texts_reply = (a) => ({ data: { ok: true, stop: true, matched: true, stopped: 1, tell_tim: true, log_id: 'rb-log-w', tim_email: 'rb-agent@example.com', from: a.p_from, words: a.p_words, who: [{ name: 'Jo Rbtest', lead_id: SID }] }, error: null });
  inbox = [{ id: 'rb-w1', from: '+642999999901', words: 'Please stop texting me thanks', at: null, ...ours }];
  reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json(); delete answer.report_texts_reply;
  { const em = mails.find(m => m[0] === 'sales_report_reply');
    expect(j.stops === 1 && j.told === 1 && JSON.stringify(confirmed) === '["rb-w1"]' && em && em[1].html.includes('Please stop texting me thanks') && /read as a stop, so texts to this number have stopped/.test(em[1].html)
      && calls.some(c => c[0] === 'report_texts_reply_told' && c[1].p_id === 'rb-log-w'), '(second review) texts_replies: a stop with words: stopped, Tim emailed the words, marked told, confirmed'); }
  // (sixth review) a stop matched only by its number (no id of ours): Tim emailed once that it may be for his own texts too, marked told, confirmed
  answer.report_texts_reply = (a) => ({ data: { ok: true, stop: true, matched: true, by_number: true, stopped: 1, tell_tim: true, log_id: 'rb-log-n', tim_email: 'rb-agent@example.com', from: a.p_from, words: a.p_words, who: [] }, error: null });
  inbox = [{ id: 'rb-n1', from: '+642999999902', words: 'STOP', at: null, message_id: 'rb-not-ours' }];
  reset(); r = await post({ action: 'texts_replies' }, cron); j = await r.json();
  { const ems = mails.filter(m => m[0] === 'sales_report_reply'), em = ems[0];
    expect(j.stops === 1 && j.told === 1 && j.waiting === 0 && JSON.stringify(confirmed) === '["rb-n1"]' && ems.length === 1 && em[1].to === 'rb-agent@example.com'
      && /may be for your own texts too/.test(em[1].subject) && em[1].html.includes('STOP') && /may have been meant for your own texts too/.test(em[1].html)
      && /Check their words, and if they meant it, stop texting this number there as well/.test(em[1].html) && /couldn.t tell which text it answered/.test(em[1].html) && !/from your phone/.test(em[1].html) && !/\u2014|\u2013/.test(em[1].html + em[1].subject)
      && calls.filter(c => c[0] === 'report_texts_reply_told' && c[1].p_id === 'rb-log-n').length === 1
      && calls.some(c => c[0] === 'report_texts_reply' && c[1].p_message === 'rb-not-ours'),
      '(sixth review) texts_replies: a stop matched only by its number: Tim emailed once that it may be for his own texts too, marked told, confirmed: ' + JSON.stringify(j)); }
  // its email failing: not confirmed, not marked told, it comes again
  const hFail = H.makeHandler({ cors: {}, rpc: db, sign: async () => ({}), mail: async (k) => { if (k === 'sales_report_reply') throw new Error('rb mail down'); }, texts });
  reset(); r = await hFail(new Request('https://x/f', { method: 'POST', headers: cron, body: JSON.stringify({ action: 'texts_replies' }) })); j = await r.json(); delete answer.report_texts_reply;
  expect(j.told === 0 && j.waiting === 1 && !confirmed.length && !calls.some(c => c[0] === 'report_texts_reply_told'),
    '(sixth review) texts_replies: Tim\'s email about a stop matched by number failed: not confirmed, not marked told, it comes again: ' + JSON.stringify(j));
  inbox = [];

  // the email words
  const ce = H.textsCapEmail(), rpe = H.replyEmail({ from: '+642999999903', words: 'Hello', who: [] });
  expect(/have not been stopped/.test(rpe.html) && /could be stopped/.test(H.replyEmail({ from: '', words: 'STOP', stop: true }).html), 'the reply email: a stop with no number says nothing could be stopped');
  expect(!/\u2014|\u2013/.test(ce.html + ce.subject + rpe.html + rpe.subject) && /a text reply from \+642999999903/.test(rpe.subject), 'the cap and reply emails: plain, no dashes');

  // the files: no secret anywhere; the practice block is exactly what the builder makes
  const src = ['fn/texts.ts', 'fn/sales_report_handler.ts', 'fn/sales_report.ts'].map(f => fs.readFileSync(path.join(__dirname, '..', '..', f), 'utf8')).join('\n');
  const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '071_sales_texts.sql'), 'utf8');
  expect(!/Basic [A-Za-z0-9+/=]{12,}/.test(src) && /env\("MESSAGENET_API_KEY"\)/.test(src) && /Deno\.env\.get\(name\)/.test(src), 'the texting secrets are read from the environment only');
  expect(/'report_texts_cron', replace\(gen_random_uuid\(\)::text, '-', ''\) \|\| replace\(gen_random_uuid\(\)::text, '-', ''\)/.test(mig) && /'x-texts-secret', public\.report_texts_secret\(\)/.test(mig) && !/x-texts-secret', '[^']/.test(mig),
    '071: the cron secret is made by the database and read at run time, never written in the file');
  expect(require('child_process').execFileSync(process.execPath, [path.join(__dirname, 'sales-texts-rollback.js')], { encoding: 'utf8' }) === fs.readFileSync(path.join(__dirname, 'sales-texts-practice.sql'), 'utf8'),
    'tests/sales-texts-practice.sql is the block built from the final 071 and its rollback test (rebuild: node onboarding/tests/sales-texts-rollback.js > onboarding/tests/sales-texts-practice.sql)');
  const prac = fs.readFileSync(path.join(__dirname, 'sales-texts-practice.sql'), 'utf8');
  expect(/if md5\(pg_get_functiondef\('public\.guard_signed_agreement'::regproc\)\) is distinct from '760e3d102c39745128881f89f0bf8534' then/.test(prac) && /raise exception 'ROLLBACK %', out;|raise exception 'ROLLBACK/.test(prac), 'the practice block checks the signing guard first and always rolls back');
  expect(!/\u2014/.test(mig + src + prac), 'no em dashes in 071, the door, the engine or the practice block');

  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => console.log(JSON.stringify({ errs: ['crashed: ' + e.stack] })));
