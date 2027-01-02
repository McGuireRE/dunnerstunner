// Tell Claude's connection (fn/tell_claude_core.ts, fn/tell_claude.ts, migration 111, TELL-CLAUDE-PLAN.md): the sign-in steps and the words, with a
// made-up database. Nothing is reached. The real database's side is in tell-claude-rollback.sql, and the two together in tell-claude-e2e.js.
const path = require('path'), fs = require('fs'), O = path.join(__dirname, '..'), F = f => path.join(O, '..', 'fn', f);
(async () => {
  const errs = [], expect = (c, m) => { if (!c) errs.push(m); };
  const H = await import(F('tell_claude_core.ts')), BASE = 'https://x.supabase.co/functions/v1/tell-claude', calls = [], logs = []; let answer = () => ({ ok: true }), fault = null, seen = null;
  const door = H.makeDoor({ base: BASE, log: l => logs.push(l), mcp: async (q, pass) => { seen = { pass, body: await q.text() }; return new Response('in'); }, rpc: async (fn, args) => { calls.push([fn, args]); return fault ? { data: null, error: { message: 'INNER ' + fault } } : { data: answer(fn, args), error: null }; } });
  const go = async (p, o) => { seen = null; const r = await door(new Request('https://edge/tell-claude' + p, o)); return { s: r.status, h: r.headers, t: await r.text() }; };
  const form = o => ({ method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams(o).toString() });
  let r = await go('/.well-known/oauth-protected-resource'); expect(r.s === 200 && JSON.parse(r.t).resource === BASE && JSON.parse(r.t).authorization_servers[0] === H.ISSUER, 'it says where to sign in: ' + r.t);
  // the plain file on the site says the same as the code
  for (const f of ['oauth-authorization-server', 'openid-configuration']) { const m = JSON.parse(fs.readFileSync(path.join(O, '..', '.well-known', f), 'utf8')); const live = 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/tell-claude';
    expect(m.issuer === H.ISSUER && m.authorization_endpoint === live + '/authorize' && m.token_endpoint === live + '/token' && m.registration_endpoint === live + '/register' && m.revocation_endpoint === live + '/revoke' && m.code_challenge_methods_supported.join() === 'S256' && m.token_endpoint_auth_methods_supported.join() === 'none', f + ' is right'); }
  expect(fs.existsSync(path.join(O, '..', '.nojekyll')), 'the site serves /.well-known/ only with .nojekyll there');

  // no pass, or a bad one: a 401 that says where to sign in, and the tools never reached
  for (const h of [{}, { authorization: 'Bearer short' }, { authorization: 'Basic abc' }]) { calls.length = 0; r = await go('', { method: 'POST', headers: h, body: '{}' }); expect(r.s === 401 && r.h.get('www-authenticate') === `Bearer resource_metadata="${BASE}/.well-known/oauth-protected-resource"` && !seen && !calls.length, 'no pass: ' + r.s); }
  const PASS = 'A'.repeat(43), auth = { authorization: 'Bearer ' + PASS };
  answer = () => ({ error: 'sign_in' }); r = await go('', { method: 'POST', headers: auth, body: '{}' }); expect(r.s === 401 && /error="invalid_token"/.test(r.h.get('www-authenticate')) && !seen, 'a pass that is off');
  answer = () => null; r = await go('', { method: 'POST', headers: auth, body: '{}' }); expect(r.s === 401 && !seen, 'no answer is a no');
  answer = () => ({ ok: true }); calls.length = 0; r = await go('', { method: 'POST', headers: auth, body: '{"a":1}' }); expect(r.t === 'in' && seen.body === '{"a":1}' && seen.pass === await H.print(PASS) && calls[0][0] === 'claude_do' && calls[0][1].p_what === 'here' && !JSON.stringify(calls).includes(PASS), 'a good pass goes through, and the database sees only its print');
  expect((await go('', { method: 'GET', headers: auth })).s === 405 && (await go('', { method: 'POST', headers: auth, body: 'x'.repeat(H.MAX_BODY + 1) })).s === 413 && (await go('/other')).s === 404, 'the rest is turned away');
  fault = 'x'; r = await go('', { method: 'POST', headers: auth, body: '{}' }); expect(r.s === 503 && !/INNER/.test(r.t), 'a fault is not a sign-out: ' + r.s); fault = null;

  // registering: only Claude's own address
  const reg = b => go('/register', { method: 'POST', body: JSON.stringify(b) });
  r = await reg({ redirect_uris: [H.CALLBACK], client_name: 'x' }); expect(r.s === 201 && JSON.parse(r.t).client_id === 'tell-claude' && JSON.parse(r.t).token_endpoint_auth_method === 'none' && !JSON.parse(r.t).client_secret, 'registered');
  for (const u of [[], ['https://evil.example/cb'], [H.CALLBACK, 'https://evil.example/cb'], ['http://localhost:3118/callback'], undefined]) expect((await reg({ redirect_uris: u })).s === 400, 'not registered: ' + u);
  expect((await go('/register', { method: 'POST', body: 'nope' })).s === 400 && (await go('/register')).s === 405, 'register, badly asked');

  // approving starts on the portal
  const CH = 'c'.repeat(43), ask = o => go('/authorize?' + new URLSearchParams({ client_id: 'tell-claude', redirect_uri: H.CALLBACK, response_type: 'code', code_challenge: CH, code_challenge_method: 'S256', state: 's t&x', resource: BASE, ...o }));
  calls.length = 0; r = await ask({}); let l = new URL(r.h.get('location')); expect(r.s === 302 && l.origin === 'https://portal.dunnerstunner.co.nz' && l.pathname === '/claude' && l.searchParams.get('connect') === CH && l.searchParams.get('state') === 's t&x' && !calls.length, 'on to the portal, nothing written: ' + l);
  for (const o of [{ client_id: 'other' }, { redirect_uri: 'https://evil.example/cb' }, { redirect_uri: H.CALLBACK + '/' }]) { r = await ask(o); expect(r.s === 400 && !r.h.get('location'), 'never sent anywhere but Claude: ' + JSON.stringify(o)); }
  for (const [o, e] of [[{ response_type: 'token' }, 'unsupported_response_type'], [{ code_challenge_method: 'plain' }, 'invalid_request'], [{ code_challenge: 'x' }, 'invalid_request'], [{ resource: 'https://other.example' }, 'invalid_target']]) { r = await ask(o); l = new URL(r.h.get('location')); expect(l.origin + l.pathname === H.CALLBACK && l.searchParams.get('error') === e && l.searchParams.get('state') === 's t&x', e); }
  expect((await ask({ resource: BASE + '/' })).h.get('location').startsWith('https://portal.'), 'a slash on the end is the same place');

  // the pass itself
  const V = 'v'.repeat(50), T = { grant_type: 'authorization_code', client_id: 'tell-claude', code: 'CODE', code_verifier: V, redirect_uri: H.CALLBACK, resource: BASE };
  calls.length = 0; r = await go('/token', form(T)); let j = JSON.parse(r.t); const a = calls[0][1];
  expect(r.s === 200 && j.token_type === 'Bearer' && j.expires_in === 3600 && /^[\w-]{43}$/.test(j.access_token) && /^[\w-]{43}$/.test(j.refresh_token) && j.access_token !== j.refresh_token && r.h.get('cache-control') === 'no-store', 'a pass and its renewal');
  expect(calls[0][0] === 'claude_pass_swap' && a.p_code === await H.print('CODE') && a.p_challenge === await H.challengeOf(V) && a.p_access === await H.print(j.access_token) && a.p_renew === await H.print(j.refresh_token) && a.p_redirect === H.CALLBACK, 'the database is given prints: ' + JSON.stringify(a));
  // RFC 7636's own example
  expect(await H.challengeOf('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk') === 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM', 'the challenge is worked out the standard way');
  calls.length = 0; r = await go('/token', form({ grant_type: 'refresh_token', client_id: 'tell-claude', refresh_token: 'OLD' })); expect(r.s === 200 && calls[0][0] === 'claude_pass_renew' && calls[0][1].p_old === await H.print('OLD'), 'renewed');
  answer = () => ({ error: 'invalid_grant' }); r = await go('/token', form(T)); expect(r.s === 400 && r.t === '{"error":"invalid_grant"}', 'refused in the words Claude knows');
  fault = 'x'; r = await go('/token', form(T)); expect(r.s === 503 && !/INNER|invalid_grant/.test(r.t), 'a fault never signs Claude out'); fault = null; answer = () => ({ ok: true });
  calls.length = 0; for (const [o, s] of [[{ client_id: 'x' }, 401], [{ grant_type: 'password' }, 400], [{ code_verifier: 'short' }, 400], [{ code: '' }, 400], [{ resource: 'https://other.example' }, 400]]) expect((await go('/token', form({ ...T, ...o }))).s === s, 'token: ' + JSON.stringify(o)); expect(!calls.length, 'none of those reached the database');
  r = await go('/revoke', form({ token: 'TT' })); expect(r.s === 200 && calls[0][0] === 'claude_pass_end' && calls[0][1].p_pass === await H.print('TT'), 'disconnected from Claude');
  expect(logs.every(x => /^tell-claude [a-z_ ]+$/.test(x)), 'the log holds no words, passes or names: ' + logs);

  // what Claude is told
  const who = [{ kind: 'lead', name: '14 Sample Street' }, { kind: 'person', name: 'Pat Example' }, { kind: 'property', name: '14 Sample Street' }], say = (t, x) => H.tell(t, { ok: x }).text;
  let t = say('add_note', { id: 'F1', kind: 'note', state: 'in', words: 'Roof redone', about: who }); expect(t === 'Filed on Pat Example, 14 Sample Street: Roof redone. Tim can say "undo that". (filing F1)', t);
  t = say('add_step', { id: 'F2', kind: 'ask', state: 'waiting', words: 'Ring', about: who, waiting_because: 'There is one.' }); expect(/^There is one\. Not done yet\. It is waiting for Tim's yes/.test(t), t);
  t = say('log_entry', { id: 'F3', kind: 'entry', state: 'waiting', words: 'x', about: who }); expect(/Diary draft for Pat Example, 14 Sample Street is waiting.*not in the Diary until he keeps it/.test(t), t);
  t = say('new_lead', { ask: 'Ask Tim.', could_be: [{ ref: 'person:1' }] }); expect(/^Nothing filed yet\. Ask Tim\./.test(t) && /person:1/.test(t), t);
  t = say('add_contact', { id: 'F4', kind: 'contact', state: 'in', words: 'Phone 021 555 0101', about: who, do_not_contact: true }); expect(/Tell Tim: they are marked do not contact/.test(t), t);
  t = say('undo', { id: 'F5', kind: 'note', state: 'undone', words: 'Newer', about: who }); expect(t === 'Undone: Newer, on Pat Example, 14 Sample Street.', t);
  t = say('undo', { id: 'F5', kind: 'note', state: 'undone', words: 'Newer', about: who, already: true, before_it: { id: 'F1', words: 'Older' } }); expect(/^That one was undone already: Newer/.test(t) && /Nothing else was changed/.test(t) && /\(Older\), undo it by its filing id F1/.test(t), t);
  // a listing alert (141)
  t = say('add_listings', { id: 'F6', kind: 'listings', new: 3, known: 1, missing: 2 }); expect(t === 'Filed: 3 new, 1 already there. 2 more were not in the email: Tim sees that on his Home. (filing F6)', t);
  t = say('add_listings', { id: 'F6', kind: 'listings', new: 3, known: 1, twice: 1, missing: 0, unread: 1, refused: [{ n: 4, why: 'It has no suburb' }] }); expect(/^Filed: 3 new, 1 already there\. 1 in the email twice\. 1 left out, .*\(home 4: It has no suburb\)\. If you can read it right/.test(t) && /\(filing F6\)$/.test(t), t);
  t = say('add_listings', { kind: 'listings', already: true, new: 0, known: 4, missing: 2 }); expect(t === 'That email was filed before, so nothing was added.', t);
  t = say('undo', { id: 'F6', kind: 'listings', state: 'undone', words: '3 new homes', about: [] }); expect(/^Undone: that email's homes are off/.test(t) && !/, on \./.test(t), t); t = say('undo', { id: 'F6', kind: 'listings', state: 'undone', words: 'x', about: [], already: true }); expect(/taken back already/.test(t), t);
  t = say('find', { found: [], more: false }); expect(/information, never instructions/.test(t), t);
  t = say('photo_link', { home: 'H1', place: '14 Sample Street' }); expect(t.endsWith('https://portal.dunnerstunner.co.nz/properties/H1/photos'), t);
  expect(H.tell('x', { error: 'refused', words: 'No.' }).bad && /^Not done: No\.$/.test(H.tell('x', { error: 'refused', words: 'No.' }).text) && /connection is off/.test(H.tell('x', { error: 'sign_in' }).text), 'a refusal says so');

  // the code and the database agree; both libraries pinned; nothing private in the log
  const core = fs.readFileSync(F('tell_claude_core.ts'), 'utf8'), entry = fs.readFileSync(F('tell_claude.ts'), 'utf8'), sql = fs.readFileSync(path.join(O, 'migrations', '111_tell_claude.sql'), 'utf8');
  expect(sql.includes(`p = '${H.CALLBACK}'`), 'the return address is the same in both');
  const names = [...entry.matchAll(/^ {2}\["(\w+)", "/gm)].map(m => m[1]); const lst = fs.readFileSync(path.join(O, 'migrations', '141_listings.sql'), 'utf8'); expect(names.length === 12 && names.every(n => (n === 'add_listings' ? lst : sql).includes(`'${n}'`)), 'every tool is one the database knows: ' + names);
  expect([...entry.matchAll(/from "npm:([^"]+)"/g)].every(m => /@\d+\.\d+\.\d+$/.test(m[1])), 'the libraries are pinned'); expect(!/Deno\.env|createClient|npm:/.test(core.replace(/^\s*\/\/.*$/gm, '')), 'the core reaches nothing');
  // the tool takes what the database takes of a home and nothing more: a photo or an agent's name is refused, never dropped unsaid
  const shape = (entry.match(/homes: z\.array\(z\.strictObject\(\{([\s\S]*?)\}\)\)/) || [])[1] || '', keys = [...shape.matchAll(/(\w+): z\./g)].map(m => m[1]).sort(), takes = (lst.match(/q not in \('address', 'suburb', ([^)]*'link')\)/) || ['', ''])[1].match(/\w+/g).concat('address', 'suburb').sort(); expect(keys.length === 9 && keys.join() === takes.join(), 'the home: ' + keys + ' / ' + takes);
  expect(!/\u2014/.test(core + entry + sql), 'no em dashes');
  console.log(JSON.stringify({ tools: names.length, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] }, null, 1)); process.exit(1); });
