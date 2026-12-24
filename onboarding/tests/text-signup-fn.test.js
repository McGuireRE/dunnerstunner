// Tests of the sale texts' own sign-up at the door (migration 078, onboarding/TEXT-SIGNUP-PLAN.md): the sales-report door's text_signup
// action with fakes for the database, email and texting (no network, nothing is ever sent). Covers: only the form's fields passed (never an
// email), one text sent with its log row, the same answer whatever became of the number, the shortest time an answer takes, the robot's
// answer, names and body size refused before the database, texting not set up or off or held (nothing asked of the database, or "off"),
// the site's sign-up cap and the day's texts (Tim emailed with the database's own numbers, once at 160 and once at 200, never in the
// answer), a text or an email that failed (never told to the page, always recorded), the sending carried on after the answer (or waited for
// where the runtime can't) and the answer at one fixed time however long it takes, the public page told whether texts are on, the morning's run sending owed first texts as first texts, and
// that the practice block is the builder's output. Second part: what a text's link opens (view, the one home, the others by address only,
// nothing else passed on), the report behind the wall, "Email me the report" (one email, the same answer and time, never its link), and the
// appraisal line's call.
const path = require('path'), fs = require('fs'), { execFileSync } = require('child_process');
(async () => {
  const errs = [], out = {}; const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'sales_report_handler.ts'));
  let calls = [], mails = [], sent = [], answer = {}, mode = 'ok', ready = true;
  const rpc = async (fn, args) => { calls.push([fn, args]); const a = answer[fn]; return typeof a === 'function' ? a(args) : a || { data: { tell_tim: false }, error: null }; };
  const texts = { ready: () => ready, replies: async () => [], confirm: async () => true, send: async m => { sent.push(m); return mode === 'ok' ? { ok: true, provider_id: 'x' } : mode === 'unknown' ? { ok: false, unknown: true } : { ok: false, error: 'no' }; } };
  const make = o => H.makeHandler(Object.assign({ cors: { 'Access-Control-Allow-Origin': '*' }, rpc, sign: async () => ({}), mail: async (k, m) => { mails.push([k, m]); }, texts, signupMs: 0 }, o || {}));
  let h = make();
  const ask = async (body, hdr) => { const r = await h(new Request('https://x.example.com/', { method: 'POST', headers: Object.assign({ 'Content-Type': 'application/json', Origin: 'https://packages.dunnerstunner.co.nz', 'x-forwarded-for': '203.0.113.9' }, hdr || {}), body: typeof body === 'string' ? body : JSON.stringify(body) })); const j = await r.json(); return { status: r.status, j, text: JSON.stringify(j) }; };
  const reset = () => { calls = []; mails = []; sent = []; mode = 'ok'; ready = true; answer = {}; };
  const F = { action: 'text_signup', first_name: 'Rbtest', last_name: 'Rbdoor', mobile: '029 9999 9901', suburbs: ['Rbvale', 'Rbhill'], stamp: 'stamp', tag: 'facebook', via: 'online', website: '' };
  const SEND = { log_id: 'rb-log-1', to: '+642999999901', body: 'You\'re signed up for home sale texts in Rbvale and Rbhill. Tap to confirm: https://x', purpose: 'report_first' };
  const ok = (more) => ({ data: Object.assign({ ok: true, later: false, send: SEND }, more || {}), error: null });

  // ---- a sign-up
  reset(); answer.report_public_text_signup = ok();
  let r = await ask(Object.assign({}, F, { email: 'x@example.com', wants: true, token: 'x', id: 'y' }));
  const p = calls[0][1];
  expect(calls[0][0] === 'report_public_text_signup' && JSON.stringify(p.p) === JSON.stringify({ first_name: 'Rbtest', last_name: 'Rbdoor', mobile: '029 9999 9901', suburbs: ['Rbvale', 'Rbhill'], via: 'online', panel: 'false', tag: 'facebook', stamp: 'stamp' })
    && p.p_spam === false && typeof p.p_net === 'string' && p.p_net && p.p_wide === null, 'only the form\'s own fields go to the database: ' + JSON.stringify(p));
  expect(sent.length === 1 && sent[0].log_id === 'rb-log-1' && sent[0].to === '+642999999901' && sent[0].purpose === 'report_first' && sent[0].ref_kind === 'report_texts', 'one text, with its log row');
  expect(r.status === 200 && JSON.stringify(r.j) === '{"ok":true,"later":false}' && !mails.length && calls[1][0] === 'report_texts_tell', 'the answer says only that it went: ' + JSON.stringify(r.j));
  // the same answer for every number: known, on, stopped (nothing to send), or a robot
  for (const [name, a] of [['already on', ok({ send: Object.assign({}, SEND, { purpose: 'report_again' }) })], ['waiting or stopped', ok({ send: null })], ['a robot', { data: { ok: true, send: false, reason: 'spam' }, error: null }]]) {
    reset(); answer.report_public_text_signup = a; r = await ask(F);
    expect(JSON.stringify(r.j) === '{"ok":true,"later":false}' && r.status === 200, name + ': the same answer: ' + JSON.stringify(r.j));
    expect(name === 'already on' ? sent.length === 1 && sent[0].purpose === 'report_again' : !sent.length && calls.length === 1, name + ': ' + sent.length + ' texts');
  }
  // the same time too: an answer never comes sooner than the shortest
  reset(); h = make({ signupMs: 250 });
  const times = [];
  for (const a of [ok(), ok({ send: null }), { data: { ok: true, send: false, reason: 'spam' }, error: null }]) { answer.report_public_text_signup = a; const t = Date.now(); await ask(F); times.push(Date.now() - t); }
  expect(times.every(t => t >= 245 && t < 600) && H.SIGNUP_MS === 1500, 'answers take the same shortest time: ' + times); h = make();
  // the hidden field: told it went; the database only counts it
  reset(); answer.report_public_text_signup = { data: { ok: true, send: false, reason: 'spam' }, error: null };
  r = await ask(Object.assign({}, F, { website: 'https://spam.example.com', first_name: '' }));
  expect(r.j.ok === true && calls[0][1].p_spam === true && !sent.length, 'the hidden field: told it went, nothing sent');
  // an IPv6 caller's wider key, the panel, a printed code, junk
  reset(); answer.report_public_text_signup = ok();
  await ask(Object.assign({}, F, { panel: true, via: 'print', suburbs: ['Rbvale', 5, null, 'x'.repeat(200)], tag: 'x'.repeat(90) }), { 'x-forwarded-for': '2001:db8:1:2::9' });
  expect(calls[0][1].p.panel === 'true' && calls[0][1].p.via === 'print' && JSON.stringify(calls[0][1].p.suburbs) === JSON.stringify(['Rbvale', '', '', 'x'.repeat(120)]) && calls[0][1].p.tag.length === 40 && calls[0][1].p_wide, 'the panel, a printed code and junk: ' + JSON.stringify(calls[0][1]));
  reset(); answer.report_public_text_signup = ok(); await ask(Object.assign({}, F, { suburbs: Array.from({ length: 900 }, () => 'x') })); expect(calls[0][1].p.suburbs.length === 201, 'a flood of suburbs cut at 201 (the database refuses over 200)');
  reset(); await ask(Object.assign({}, F, { suburbs: 'Rbvale' })); expect(JSON.stringify(calls[0][1].p.suburbs) === '[]', 'suburbs that are not a list: none');

  // ---- refused before the database
  reset(); r = await ask(Object.assign({}, F, { first_name: 'R' })); expect(r.status === 400 && r.j.error === H.NAME_SHORT && !calls.length, 'one letter: refused at the door');
  reset(); r = await ask(JSON.stringify(Object.assign({}, F, { first_name: 'x'.repeat(5000) }))); expect(r.status === 413 && !calls.length, 'too big: refused at the door');
  reset(); ready = false; r = await ask(F); expect(r.j.ok === false && r.j.reason === 'off' && !calls.length && !sent.length, 'texting not set up: off, the database not asked');
  reset(); h = make({ texts: undefined }); r = await ask(F); expect(r.j.reason === 'off' && !calls.length, 'no texting at all: off'); h = make();
  // ---- refused by the database
  reset(); answer.report_public_text_signup = { data: { ok: false, reason: 'off' }, error: null }; r = await ask(F); expect(JSON.stringify(r.j) === '{"ok":false,"reason":"off"}' && !sent.length, 'off or held: said so');
  for (const [m, want] of [['Please check your mobile number (a New Zealand mobile, for example 021 123 4567)', 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'], ['relation "x" does not exist', 'Something went wrong. Please try again in a minute.']]) {
    reset(); answer.report_public_text_signup = { data: null, error: { message: m } }; r = await ask(F); expect(r.status === 400 && r.j.error === want && !sent.length, 'a plain refusal passed on, anything else hidden: ' + r.j.error);
  }
  reset(); answer.report_public_text_signup = { data: { ok: false, reason: 'busy_network' }, error: null }; r = await ask(F); expect(r.j.reason === 'busy_network' && !mails.length, 'busy network');
  reset(); answer.report_public_text_signup = { data: { ok: false, reason: 'busy_site', tell_tim: true, tim_email: 'rb-agent@example.com' }, error: null }; r = await ask(F);
  expect(JSON.stringify(r.j) === '{"ok":false,"reason":"busy_site"}' && mails.length === 1 && mails[0][0] === 'sales_report_cap' && /100 sign-ups/.test(mails[0][1].html) && /home sale texts together/.test(mails[0][1].html), 'the site\'s cap: Tim emailed, his address never in the answer');

  // ---- the day's texts
  reset(); answer.report_public_text_signup = ok({ later: true, send: null, tell_tim: true, tell: 'cap', limit: 200, used: 200, tim_email: 'rb-agent@example.com' }); r = await ask(F);
  expect(JSON.stringify(r.j) === '{"ok":true,"later":true}' && !sent.length && mails.length === 1 && mails[0][0] === 'sales_report_texts_cap' && mails[0][1].to === 'rb-agent@example.com' && /sent 200 texts/.test(mails[0][1].html) && /in the morning/.test(mails[0][1].html), 'the day\'s 200 used: kept, "in the morning", Tim told once: ' + JSON.stringify([r.j, mails.length]));
  reset(); answer.report_public_text_signup = ok(); answer.report_texts_tell = { data: { tell_tim: true, tell: 'warn', limit: 200, used: 160, tim_email: 'rb-agent@example.com' }, error: null }; r = await ask(F);
  expect(JSON.stringify(r.j) === '{"ok":true,"later":false}' && mails.length === 1 && mails[0][0] === 'sales_report_texts_warn' && mails[0][1].subject === "Sales report: 160 of the day's 200 texts have gone" && /sent 160 texts/.test(mails[0][1].html) && /in a day is 200/.test(mails[0][1].html), 'the 160th: Tim told: ' + JSON.stringify(mails));
  reset(); answer.report_public_text_signup = ok(); answer.report_texts_tell = { data: { tell_tim: true, tell: 'cap', limit: 200, used: 200, tim_email: 'rb-agent@example.com' }, error: null }; await ask(F);
  expect(mails.length === 1 && mails[0][0] === 'sales_report_texts_cap' && /sent 200 texts/.test(mails[0][1].html), 'the 200th: Tim told');
  reset(); answer.report_public_text_signup = ok(); answer.report_texts_tell = { data: null, error: { message: 'no such function' } }; r = await ask(F); expect(r.j.ok === true && !mails.length, 'the telling fails: the sign-up stands');
  for (const m of [H.textsCapEmail(200), H.textsWarnEmail(160, 200), H.capEmail()]) expect(!/[\u2014\u2013]|undefined|NaN|\b50\b/.test(m.subject + m.html), 'Tim\'s emails: no dashes, no wrong number: ' + m.subject);

  // ---- the text did not go, or may have
  reset(); answer.report_public_text_signup = ok(); mode = 'fail'; r = await ask(F); expect(r.status === 200 && JSON.stringify(r.j) === '{"ok":true,"later":false}' && sent.length === 1, 'a failed text: the same answer as any number (the morning\'s run sends it): ' + JSON.stringify(r.j));
  reset(); answer.report_public_text_signup = ok(); mode = 'unknown'; r = await ask(F); expect(r.j.ok === true, 'one that timed out may have gone');

  // ---- a text the texting company refused: the page is told nothing, Tim is told once a day (the database keeps the mark)
  { const REF = { data: { tell_tim: true, tell: 'refused', refused: 3, limit: 200, used: 9, tim_email: 'rb-agent@example.com' }, error: null }, TK2 = 'T'.repeat(43), told = () => mails.filter(m => m[0] === 'sales_report_texts_refused'), refusedAsks = () => calls.filter(c => c[0] === 'report_texts_refused').length;
    for (const purpose of ['report_first', 'report_again']) {
      reset(); mode = 'fail'; answer.report_public_text_signup = ok({ send: Object.assign({}, SEND, { purpose }) }); answer.report_texts_refused = REF; r = await ask(F);
      expect(told().length === 1 && told()[0][1].to === 'rb-agent@example.com' && /refused 3 texts from/.test(told()[0][1].html) && JSON.stringify(r.j) === '{"ok":true,"later":false}', 'refused, ' + purpose + ': Tim told, the page not: ' + JSON.stringify([r.j, mails]));
      expect(!/9901|Rbtest|Rbdoor|Rbvale/.test(JSON.stringify(told())), 'refused: no mobile, name or suburb in Tim\'s email');
    }
    reset(); mode = 'fail'; answer.report_public_text_signup = ok(); await ask(F); expect(refusedAsks() === 1 && !mails.length, 'refused again that day: nothing more to Tim');
    for (const m of ['ok', 'unknown']) { reset(); mode = m; answer.report_public_text_signup = ok(); answer.report_texts_refused = REF; await ask(F); expect(!refusedAsks() && !mails.length, 'not refused (' + m + '): Tim is not told'); }
    // the limit's email and this one are apart: both can go for the same text
    reset(); mode = 'fail'; answer.report_public_text_signup = ok(); answer.report_texts_refused = REF; answer.report_texts_tell = { data: { tell_tim: true, tell: 'warn', limit: 200, used: 160, tim_email: 'rb-agent@example.com' }, error: null }; await ask(F);
    expect(mails.map(m => m[0]).join() === 'sales_report_texts_warn,sales_report_texts_refused', 'both of the day\'s emails: ' + mails.map(m => m[0]));
    // the card in the report, which does tell its reader
    reset(); mode = 'fail'; answer.report_public_texts = { data: { ok: true, texts: { on: true, state: 'waiting' }, send: SEND }, error: null }; answer.report_texts_refused = REF; r = await ask({ action: 'texts', token: TK2, suburbs: ['Rbvale'], mobile: '029 9999 9901' }); expect(told().length === 1 && r.j.ok === false, 'refused, from the card: Tim told too');
    // the morning's run: one email for the lot, with the limit's own beside it
    for (const capped of [false, true]) {
      reset(); mode = 'fail'; const TOKEN = 'a'.repeat(40); answer.report_texts_secret = { data: TOKEN, error: null }; answer.report_texts_refused = REF;
      answer.report_texts_run = { data: Object.assign({ on: true, texts: [SEND, { log_id: 'rb-log-2', to: '+642999999902', body: 'Just sold in Rbvale' }] }, capped ? { tell_tim: true, tell: 'cap', limit: 200, tim_email: 'rb-agent@example.com' } : {}), error: null };
      r = await ask({ action: 'texts_run' }, { 'x-texts-secret': TOKEN }); expect(r.j.failed === 2 && told().length === 1 && refusedAsks() === 1 && mails.length === (capped ? 2 : 1), 'the morning\'s run, two refused' + (capped ? ', the limit reached' : '') + ': one email: ' + JSON.stringify(mails.map(m => m[0])));
    }
    // let go for want of time, or all sent: not refused
    reset(); { const TOKEN = 'a'.repeat(40); answer.report_texts_secret = { data: TOKEN, error: null }; answer.report_texts_refused = REF; answer.report_texts_run = { data: { on: true, texts: [SEND] }, error: null }; h = make({ runBudgetMs: 1 }); r = await ask({ action: 'texts_run' }, { 'x-texts-secret': TOKEN }); h = make(); expect(r.j.later === 1 && !refusedAsks(), 'out of time is not refused'); }
    reset(); mode = 'fail'; answer.report_public_text_signup = ok(); answer.report_texts_refused = { data: null, error: { message: 'no such function' } }; r = await ask(F); expect(r.j.ok === true && !mails.length, 'an older database: the sign-up stands');
    // the email is true for both ways of asking: the texts' own sign-up (not told, tried again, in Waiting to open), and inside the report (told, asks again)
    { const e = H.textsRefusedEmail(2).html; expect(/signed up on the home sale texts' own form is tried again the next morning, until it has been refused 3 times\. They are not told, and Leads, Sales report, Waiting to open shows them\./.test(e) && /asked for the texts from inside their report was told it didn't go, and can ask again\./.test(e) && !/The person is not told|A first text is tried again/.test(e), 'what happens next, by how they asked: ' + e); }
    const one = H.textsRefusedEmail(1), odd = H.textsRefusedEmail('x'); expect(/refused 1 text from .* so it did not go\./.test(one.html) && odd.html === one.html && !/[\u2014\u2013]|undefined|NaN/.test(one.subject + one.html + H.textsRefusedEmail(4).html), 'the email reads well for one: ' + one.html);
  }
  // a text's link opens on portal, where the sign-up page is: a site this door answers, and emails links for
  { const def = [...fs.readFileSync(path.join(__dirname, '..', 'migrations', '078_text_signup.sql'), 'utf8').matchAll(/select '(https:\/\/[^/']+)(\/sales-report\/)\?s=' \|\| p_code/g)].map(m => m.slice(1, 3)); const C = await import(path.join(__dirname, '..', '..', 'fn', 'cors_app.ts'));
    expect(def.length === 1 && def[0][0] === 'https://portal.dunnerstunner.co.nz' && def[0][1] === H.REPORT_PATH && C.APP_ORIGINS.includes(def[0][0]) && C.APP_ORIGINS.includes('https://packages.dunnerstunner.co.nz'), 'the text\'s link: a site of ours: ' + JSON.stringify(def));
    const from = o => new Request('https://x.example.com/', { method: 'POST', headers: { Origin: o } }); for (const o of C.APP_ORIGINS) expect(C.corsFor(from(o))['Access-Control-Allow-Origin'] === o && H.linkFor(from(o), 'x') === o + '/sales-report/#r=x', 'the door answers ' + o + ' and its emailed links stay there'); }
  // the emailed link can't turn stopped texts back on: the page is told why
  reset(); answer.report_public_texts = { data: { ok: false, reason: 'phone_only' }, error: null }; r = await ask({ action: 'texts', token: 'E'.repeat(43), suburbs: ['Rbvale'] }); expect(JSON.stringify(r.j) === '{"ok":false,"reason":"phone_only"}' && !sent.length, 'turned on from the emailed link: refused, with why: ' + JSON.stringify(r.j));

  // ---- the send after the answer, which goes at one fixed time whatever the send does
  const slow = ms => new Promise(f => setTimeout(f, ms)), wait = [], bg = p => { wait.push(p); };
  const timed = async b => { const t = Date.now(), x = await ask(b); return { ms: Date.now() - t, j: JSON.stringify(x.j), sent: sent.length, done: calls.map(c => c[0]) }; };
  const slowTexts = Object.assign({}, texts, { send: async m => { await slow(500); return texts.send(m); } });
  { const seen = [];
    for (const [n, a, how] of [['new', ok(), 'ok'], ['waiting or stopped', ok({ send: null }), 'ok'], ['the send fails', ok(), 'fail'], ['the send throws', ok(), 'throw'], ['a robot', { data: { ok: true, send: false, reason: 'spam' }, error: null }, 'ok']]) {
      reset(); mode = how; h = make({ signupMs: 200, background: bg, texts: how === 'throw' ? Object.assign({}, texts, { send: async () => { await slow(500); throw new Error('rb'); } }) : slowTexts }); answer.report_public_text_signup = a; const x = await timed(F); seen.push([n, x.ms, x.j]);
      if (n === 'new') { expect(x.sent === 0, 'the answer goes before the slow sender has finished'); await Promise.all(wait); expect(sent.length === 1 && calls.some(c => c[0] === 'report_texts_tell'), 'and the send, and what follows it, is finished after the answer'); }
      await Promise.all(wait);
    }
    expect(seen.every(s => s[1] >= 195 && s[1] < 330 && s[2] === '{"ok":true,"later":false}'), 'one time and one answer for every number, a slow or failed send too: ' + JSON.stringify(seen));
    // the database itself slower than that: the next full step, never as soon as it is done
    reset(); h = make({ signupMs: 200, background: bg, rpc: async (f, x) => { if (f === 'report_public_text_signup') await slow(240); return rpc(f, x); } }); answer.report_public_text_signup = ok(); const late = await timed(F); expect(late.ms >= 395 && late.ms < 530, 'a slow database: answered at the next full step: ' + late.ms);
    // no background in the runtime, or one that refuses: the answer waits, so the send is always finished and recorded
    for (const b of [{}, { background: () => { throw new Error('rb'); } }]) { reset(); h = make(Object.assign({ signupMs: 0, texts: slowTexts }, b)); answer.report_public_text_signup = ok(); const x = await timed(F); expect(x.sent === 1 && x.done.includes('report_texts_tell') && x.j === '{"ok":true,"later":false}', 'nowhere to carry on: waited for: ' + JSON.stringify(x)); }
    h = make();
    const entry = fs.readFileSync(path.join(__dirname, '..', '..', 'fn', 'sales_report.ts'), 'utf8'); expect(/EdgeRuntime\.waitUntil === "function"\) \? \{ background: /.test(entry), 'the deployed door carries the send on with the runtime\'s waitUntil when it has it');
  }

  // ---- the public page, and the other doors
  reset(); answer.report_public_open = { data: { ok: true, homes: 1, look: {}, texts: { on: true, ask: { button: 'b' } } }, error: null };
  r = await ask({ action: 'open' }); const on = r.j.texts; ready = false; r = await ask({ action: 'open' });
  expect(on.on === true && on.signup === true && on.ask.button === 'b' && r.j.texts.on === false, 'the page is told texts are on only when texting is set up here too, and that this door takes the sign-up');
  reset(); answer.report_public_open = { data: { ok: true, homes: 1, look: {} }, error: null }; r = await ask({ action: 'open' }); expect(!('texts' in r.j), 'an older database: nothing said of texts');

  // ---- the morning's run
  reset(); const TOKEN = 'a'.repeat(40); answer.report_texts_secret = { data: TOKEN, error: null };
  answer.report_texts_run = { data: { on: true, texts: [SEND, { log_id: 'rb-log-2', to: '+642999999902', body: 'Just sold in Rbvale' }], unchecked: 0, proven: 0 }, error: null };
  const many = []; h = make({ texts: Object.assign({}, texts, { sendMany: async ms => { many.push(...ms); return ms.map(() => ({ ok: true, provider_id: 'x' })); } }) });
  r = await ask({ action: 'texts_run' }, { 'x-texts-secret': TOKEN }); h = make();
  expect(r.j.sent === 2 && many.map(m => m.purpose).join() === 'report_first,report_sold' && calls.some(c => c[0] === 'report_texts_tell'), 'owed first texts go as first texts, then the day\'s: ' + many.map(m => m.purpose));

  // ---- a text's link: the page it opens
  const TK = 'T'.repeat(43), ETK = 'E'.repeat(43), CODE = 'abcdefghijkl', HOME = ['11111111-1111-4111-8111-111111111111', '12 Sample Street', 'Rbvale', '2026-12-18', 640000, 3, 110, 500, 24, 2];
  const opened = more => ({ data: Object.assign({ ok: true, token: TK, suburb: 'Rbvale', view: 'home', open: false, gone: false, first_name: 'Rbtest', home: HOME, others: [{ address: '3 Sample Road', suburb: 'Rbvale' }],
    texts: { on: true, state: 'on', suburbs: ['Rbvale'], mobile: '029 9999 9901' }, suburbs: { Rbvale: 4 }, groups: [], more: { call: false, off: false, email: false }, look: { contact: { name: 'Tim McGuire' } } }, more || {}), error: null });
  reset(); answer.report_public_text_open = opened(); r = await ask({ action: 'text_open', code: CODE });
  expect(r.j.ok && r.j.token === TK && r.j.view === 'home' && r.j.open === false && JSON.stringify(r.j.home) === JSON.stringify(HOME) && JSON.stringify(r.j.others) === '[{"address":"3 Sample Road","suburb":"Rbvale"}]' && r.j.texts.on === true && r.j.suburbs.Rbvale === 4
    && r.j.look.contact.name === 'Tim McGuire' && r.j.first_name === 'Rbtest' && r.j.more.off === false, 'one home: ' + JSON.stringify(r.j));
  reset(); ready = false; answer.report_public_text_open = opened({ others: [{ address: '3 Sample Road', suburb: 'Rbvale', price: 812812, id: 'x' }], rows: [HOME], secret: 1, look: { contact: null, review: { body: 'x' } } }); r = await ask({ action: 'text_open', code: CODE });
  expect(!/812812|"rows"|secret|review|"id"/.test(r.text) && r.j.texts.on === false, 'whatever the database hands over, the other homes carry an address and a suburb only, and nothing else goes: ' + r.text);
  reset(); answer.report_public_text_open = opened({ view: 'on', gone: true }); r = await ask({ action: 'text_open', code: CODE }); expect(r.j.view === 'on' && r.j.gone === true && r.j.home === null && r.j.others.length === 0, 'the home gone since: neither it nor the others: ' + r.text);
  reset(); answer.report_public_text_open = { data: { ok: true, token: TK, suburb: 'Rbvale' }, error: null }; r = await ask({ action: 'text_open', code: CODE }); expect(JSON.stringify(r.j) === JSON.stringify({ ok: true, token: TK, suburb: 'Rbvale' }), 'an older database: as before');
  for (const [a, want] of [[{ data: { ok: false, reason: 'busy' } }, 'busy'], [{ data: { ok: false, reason: 'busy_network' } }, 'busy_network'], [{ data: { ok: false, reason: 'closed' } }, 'closed'], [{ data: null, error: { message: 'x' } }, 'error']]) {
    reset(); answer.report_public_text_open = a; r = await ask({ action: 'text_open', code: CODE }); expect(r.j.ok === false && r.j.reason === want && !r.j.token, 'a text\'s link, ' + want + ': ' + r.text);
  }
  // behind the wall the door passes on what the database gives and adds nothing
  reset(); answer.report_public_report = { data: { ok: true, limited: true, first_name: 'Rbtest', texts: { on: true, state: 'on' }, suburbs: {}, groups: [], look: { contact: { name: 'Tim McGuire' } }, more: {} }, error: null };
  r = await ask({ action: 'report', token: TK }); expect(r.j.limited === true && !('rows' in r.j) && r.j.look.contact.name === 'Tim McGuire' && !r.j.look.review && !r.j.look.header, 'behind the wall: ' + r.text);

  // an emailed link opened where a code is kept already: the database is asked whether it is the same sign-up's own; a code that can't be one, or the same one, is not sent on
  { const REP = m => ({ data: Object.assign({ ok: true, first_name: 'Rbtest', rows: [], look: {}, texts: { on: true, state: 'stopped' } }, m || {}), error: null });
    reset(); answer.report_public_report_kept = REP({ mine: true }); r = await ask({ action: 'report', token: ETK, mine: TK });
    expect(calls.length === 1 && calls[0][0] === 'report_public_report_kept' && calls[0][1].p_token === ETK && calls[0][1].p_kept === TK && r.j.mine === true && r.j.texts.on === true, 'an emailed link on a phone that keeps a code: both asked about, and told when it is its own: ' + JSON.stringify([calls, r.j]));
    reset(); answer.report_public_report_kept = REP(); r = await ask({ action: 'report', token: ETK, mine: TK }); expect(r.j.ok === true && !('mine' in r.j), 'another sign-up\'s code: nothing said');
    for (const mine of ['', undefined, 'short', ETK, 5, { a: 1 }]) { reset(); answer.report_public_report = REP(); r = await ask({ action: 'report', token: ETK, mine }); expect(r.j.ok === true && calls.length === 1 && calls[0][0] === 'report_public_report' && !('p_kept' in calls[0][1]), 'no other code of ours: the report as before: ' + JSON.stringify(mine)); } }

  // ---- "Email me the report"
  const asked = more => ({ data: Object.assign({ ok: true, send: true, id: 'rb-id', token: ETK, first_name: 'Rbtest', email: 'reader@example.com', contact: { name: 'Tim McGuire' } }, more || {}), error: null });
  reset(); answer.report_public_text_email = asked(); r = await ask({ action: 'text_email', token: TK, email: ' Reader@example.com ', name: 'x' });
  expect(JSON.stringify(calls[0]) === JSON.stringify(['report_public_text_email', Object.assign({}, calls[0][1], { p_token: TK, p_email: 'Reader@example.com' })]) && Object.keys(calls[0][1]).sort().join() === 'p_email,p_net,p_token', 'the token and the email only: ' + JSON.stringify(calls[0]));
  expect(JSON.stringify(r.j) === '{"ok":true}' && mails.length === 1 && mails[0][0] === 'sales_report_link' && mails[0][1].to === 'reader@example.com' && mails[0][1].subject === 'Your Dunedin Sales Report' && mails[0][1].html.includes('https://packages.dunnerstunner.co.nz/sales-report/#r=' + ETK) && !mails[0][1].html.includes(TK)
    && calls[1][0] === 'report_public_mailed' && calls[1][1].p_kind === 'link' && calls[1][1].p_error === null, 'the report\'s usual email with the email\'s own link, never in the answer: ' + JSON.stringify([r.j, mails]));
  reset(); answer.report_public_text_email = { data: { ok: true, send: false, reason: 'already_sent' }, error: null }; r = await ask({ action: 'text_email', token: TK, email: 'reader@example.com' });
  expect(JSON.stringify(r.j) === '{"ok":true}' && !mails.length, 'nothing sent (three today to that address): the same answer');
  reset(); h = make({ signupMs: 250 }); const et = []; for (const a of [asked(), { data: { ok: true, send: false }, error: null }]) { answer.report_public_text_email = a; const t = Date.now(); await ask({ action: 'text_email', token: TK, email: 'reader@example.com' }); et.push(Date.now() - t); } h = make();
  expect(et.every(t => t >= 245 && t < 600), 'and in the same time: ' + et);
  reset(); answer.report_public_text_email = { data: { ok: true, open: true, send: false }, error: null }; r = await ask({ action: 'text_email', token: TK, email: 'reader@example.com' }); expect(JSON.stringify(r.j) === '{"ok":true,"open":true}' && !mails.length, 'open already: told so, nothing sent');
  reset(); answer.report_public_text_email = { data: { ok: false, reason: 'too_many_emails' }, error: null }; r = await ask({ action: 'text_email', token: TK, email: 'reader@example.com' }); expect(r.j.reason === 'too_many_emails' && !mails.length, 'asked three times today: said');
  for (const e of ['', 'nope', 'a@b', 'a@example.com,b@example.com', 'a@example.com;b@example.com', 'A <a@example.com>', 'x'.repeat(300) + '@example.com', { a: 1 }, null]) { reset(); r = await ask({ action: 'text_email', token: TK, email: e }); expect(r.status === 400 && r.j.error === 'Please check your email address' && !calls.length, 'not an email: refused before the database: ' + JSON.stringify(e)); }
  reset(); r = await ask({ action: 'text_email', token: 'short', email: 'reader@example.com' }); expect(r.j.reason === 'closed' && !calls.length, 'no link of theirs: closed');
  reset(); answer.report_public_text_email = asked(); h = make({ mail: async () => { throw new Error('down'); } }); r = await ask({ action: 'text_email', token: TK, email: 'reader@example.com' }); h = make();
  expect(JSON.stringify(r.j) === '{"ok":true}' && calls[1][0] === 'report_public_mailed' && calls[1][1].p_error === 'down', 'the email failed: the same answer, and kept on record: ' + JSON.stringify(r.j));
  { const seen = []; for (const [n, a, fails] of [['sent', asked(), false], ['fails', asked(), true], ['nothing to send', { data: { ok: true, send: false }, error: null }, false]]) {
      reset(); h = make({ signupMs: 200, background: bg, mail: async (k, m) => { await slow(500); if (fails) throw new Error('down'); mails.push([k, m]); } }); answer.report_public_text_email = a; const x = await timed({ action: 'text_email', token: TK, email: 'reader@example.com' }); seen.push([n, x.ms, x.j]); await Promise.all(wait);
      expect(n === 'nothing to send' ? calls.length === 1 : x.done.length === 1 && calls[1][0] === 'report_public_mailed' && calls[1][1].p_error === (fails ? 'down' : null), 'an email, ' + n + ': recorded after the answer: ' + JSON.stringify(calls)); }
    expect(seen.every(s => s[1] >= 195 && s[1] < 330 && s[2] === '{"ok":true}'), 'an email: one time and one answer, sent, failed or not: ' + JSON.stringify(seen)); h = make(); }

  // ---- "Ask Tim for a free appraisal": the call as it is, said in Tim's email
  const call = person => { reset(); answer.report_public_texts = { data: { ok: true, mobile: '029 9999 9901', checked: true, send: null }, error: null }; answer.report_public_more = { data: { ok: true, more: { call: true }, call_new: true, id: 'rb-id', tim_email: 'rb-agent@example.com', person: Object.assign({ name: 'Rbtest Rbdoor', email: null, via: 'online', way_in: 'texts_page', step: true }, person) }, error: null }; };
  call(); r = await ask({ action: 'more', token: TK, call: true, about: 'appraisal' });
  expect(mails.length === 1 && mails[0][0] === 'sales_report_call' && mails[0][1].subject === 'Sale texts: Rbtest Rbdoor asked you to call' && /about a free appraisal, from your home sale texts/.test(mails[0][1].html) && /029 9999 9901<\/a> \(checked by text\)/.test(mails[0][1].html) && /Came in<\/td><td[^>]*>the sale texts page</.test(mails[0][1].html)
    && !/>Email</.test(mails[0][1].html) && !sent.length && !('about' in calls[1][1].p) && JSON.stringify(calls[1][1].p) === '{"call":"true"}', 'an appraisal: one tap, one email, the same records: ' + JSON.stringify([mails, calls]));
  call({ way_in: 'texts_panel', via: 'print', tag: 'flyer' }); await ask({ action: 'more', token: TK, call: true }); expect(mails[0][1].subject === 'Sales report: Rbtest Rbdoor asked you to call' && /the sale texts panel on the report, from the printed QR code \(flyer\)/.test(mails[0][1].html) && /from the Dunedin Sales Report\./.test(mails[0][1].html), 'a call from the report: as before, with their way in: ' + mails[0][1].html);
  call(); answer.report_public_texts.data.hidden = true; r = await ask({ action: 'more', token: ETK, call: true }); expect(!/9901/.test(r.text) && r.j.mobile.checked === true && r.j.mobile.hidden === true && /9901/.test(mails[0][1].html), 'asked with an emailed link: the page is not told the mobile, Tim is: ' + r.text);

  // ---- 079: the address questions: each answer as it was tapped, a suburb only beside an answer, and nothing that isn't text
  const PM = { data: { ok: true, more: { call: false, own: 'here', away: null, address: false } }, error: null }, put = () => JSON.stringify((calls.find(c => c[0] === 'report_public_more') || [0, {}])[1].p);
  for (const [b, want] of [[{ own: 'here', own_in: 'Rbvale' }, '{"own":"here","own_in":"Rbvale"}'], [{ own: 'elsewhere' }, '{"own":"elsewhere"}'], [{ own: 'no' }, '{"own":"no"}'], [{ away: 'yes' }, '{"away":"yes"}'], [{ own: 'no', away: 'no' }, '{"own":"no","away":"no"}'],
    [{ own: 'here', own_in: 'Rbvale', address: '12 Rb Street' }, '{"address":"12 Rb Street","own":"here","own_in":"Rbvale"}'], [{ own_in: 'Rbvale' }, '{}'], [{ own: '', own_in: 'Rbvale', away: '' }, '{}'], [{ own: ['no'], away: true, own_in: { a: 1 } }, '{}'], [{ own: 'no', own_in: 7 }, '{"own":"no"}'],
    [{ own: 'x'.repeat(500), own_in: 'y'.repeat(500), away: 'z'.repeat(500) }, JSON.stringify({ own: 'x'.repeat(20), own_in: 'y'.repeat(120), away: 'z'.repeat(20) })]]) {
    reset(); answer.report_public_more = PM; r = await ask(Object.assign({ action: 'more', token: TK }, b));
    expect(put() === want && JSON.stringify(r.j) === '{"ok":true,"more":{"call":false,"own":"here","away":null,"address":false}}' && !mails.length && !sent.length && !calls.some(c => c[0] === 'report_public_texts'), 'the address questions: ' + JSON.stringify(b).slice(0, 80) + ' gives ' + String(put()).slice(0, 200) + ' ' + r.text.slice(0, 200));
  }
  reset(); answer.report_public_more = { data: null, error: { code: 'P0001', message: 'Please choose one' } }; r = await ask({ action: 'more', token: TK, own: 'maybe' }); expect(r.j.ok !== true && r.j.error === 'Please choose one', 'an answer that isn\'t one: said plainly: ' + r.text);
  // (078's own database, which takes neither answer: its "more" has none of these, and the page goes on)
  reset(); answer.report_public_more = { data: { ok: true, more: { call: false } }, error: null }; r = await ask({ action: 'more', token: TK, own: 'no' }); expect(r.text === '{"ok":true,"more":{"call":false}}', 'an older database: ' + r.text);

  // ---- the practice blocks are their builders' output
  const built9 = execFileSync('node', [path.join(__dirname, 'address-questions-rollback.js')], { encoding: 'utf8', maxBuffer: 1 << 26 });
  expect(built9 === fs.readFileSync(path.join(__dirname, 'address-questions-practice.sql'), 'utf8') && /raise exception 'ROLLBACK %', out;\s*end \$t\$;\s*$/.test(built9), '079\'s practice block is up to date and raises at the end');
  const built = execFileSync('node', [path.join(__dirname, 'text-signup-rollback.js')], { encoding: 'utf8', maxBuffer: 1 << 26 });
  expect(built === fs.readFileSync(path.join(__dirname, 'text-signup-practice.sql'), 'utf8') && /raise exception 'ROLLBACK %', out;\s*end \$t\$;\s*$/.test(built), 'the practice block is up to date and raises at the end');
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
