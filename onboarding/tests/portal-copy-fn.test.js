// Tests of the portal-copy edge function's request handling (fn/portal_copy_handler.ts, migration 080), with a made-up GitHub key, a fake
// database and fake storage. No network. Covers: only GitHub's own signed token for the one private repository, its main branch and the
// right workflow is let in, and every other token gets the same refusal; the one-time password and its verifier (checked against
// PostgreSQL's own rule); links only while a copy is running; finish; the morning email, its secret and what it says; and that no
// password, token or reason ever shows in an error or the log.
const path = require('path'), crypto = require('crypto');
(async () => {
  const errs = [], out = {}, logs = [];
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  console.error = (...a) => logs.push(a.join(' '));
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'portal_copy_handler.ts'));
  const pair = () => crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const good = pair(), other = pair(), SECRET = 's'.repeat(64);
  const b = x => Buffer.from(JSON.stringify(x)).toString('base64url');
  const T0 = Date.parse('2026-12-27T13:20:00Z');
  const claims = x => Object.assign({ iss: H.ISSUER, aud: H.AUDIENCE, iat: T0 / 1000, nbf: T0 / 1000 - 5, exp: T0 / 1000 + 300, repository: 'McGuireRE/dunnerstunner-copy', repository_id: '1510528777', repository_owner_id: '192574038',
    repository_visibility: 'private', ref: 'refs/heads/main', ref_type: 'branch', event_name: 'schedule', workflow_ref: 'McGuireRE/dunnerstunner-copy/.github/workflows/nightly.yml@refs/heads/main', run_id: '77', run_attempt: '1' }, x || {});
  const token = (x, o) => { o = o || {}; const t = b(Object.assign({ alg: 'RS256', typ: 'JWT', kid: 'k1' }, o.head)) + '.' + b(claims(x)); return t + '.' + crypto.sign('RSA-SHA256', Buffer.from(t), (o.key || good).privateKey).toString('base64url'); };
  const mk = opt => { opt = opt || {}; const W = { clock: T0, calls: [], mails: [], keyAsks: 0, keys: [Object.assign(good.publicKey.export({ format: 'jwk' }), { kid: 'k1' })], due: opt.due || [] };
    const handler = H.makeHandler({ rpc: async (n, a) => { W.calls.push([n, a]); if (opt.fail === n) throw new Error('database'); return n === 'copy_running' ? !opt.stopped : n === 'copy_mail_claim' ? W.due : null; },
      keys: async () => { W.keyAsks++; return W.keys; }, now: () => W.clock, random: n => new Uint8Array(crypto.randomBytes(n)), cronSecret: async () => opt.noSecret ? null : SECRET,
      links: async (bucket, names) => names.map(n => ({ name: n, url: 'https://files.example/' + bucket + '/' + n })), mail: async (s, h) => { if (opt.mailFail) throw new Error('mail'); W.mails.push([s, h]); }, when: x => 'at ' + x.slice(0, 10) });
    const post = async (body, method) => { const r = await handler(new Request('https://x.example/', { method: method || 'POST', body: method === 'GET' ? undefined : typeof body === 'string' ? body : JSON.stringify(body) })); return { s: r.status, j: await r.json() }; };
    return { W, post }; };

  // ── who is let in ──
  { const { W, post } = mk();
    const r = await post({ action: 'open', token: token() });
    expect(r.s === 200 && r.j.user === 'portal_copy' && /^[A-Za-z0-9_-]{44}$/.test(r.j.password), 'the nightly copy is let in with a one-time password: ' + r.s);
    const a = W.calls[0][1];
    expect(W.calls.length === 1 && a.p_kind === 'copy' && a.p_run === 77 && a.p_attempt === 1 && !JSON.stringify(W.calls).includes(r.j.password), 'the database is given the run and the verifier, never the password');
    // the verifier is what PostgreSQL would have made itself
    const m = /^SCRAM-SHA-256\$4096:(.+)\$(.+):(.+)$/.exec(a.p_verifier), salted = crypto.pbkdf2Sync(r.j.password, Buffer.from(m[1], 'base64'), 4096, 32, 'sha256'), hm = t => crypto.createHmac('sha256', salted).update(t).digest();
    expect(crypto.createHash('sha256').update(hm('Client Key')).digest('base64') === m[2] && hm('Server Key').toString('base64') === m[3], 'the verifier is right');
    const r2 = await post({ action: 'open', token: token({ run_id: '78' }) }); expect(r2.j.password !== r.j.password, 'a new password each run');
    expect(W.keyAsks === 1, 'the keys are kept between calls'); }
  { const { W, post } = mk(), r = await post({ action: 'open', token: token({ event_name: 'workflow_dispatch', workflow_ref: 'McGuireRE/dunnerstunner-copy/.github/workflows/test-restore.yml@refs/heads/main' }) });
    expect(r.s === 200 && r.j.kind === 'test' && !('password' in r.j) && W.calls[0][1].p_verifier === null, 'a test restore gets no password');
    expect((await post({ action: 'links', token: token({ workflow_ref: 'McGuireRE/dunnerstunner-copy/.github/workflows/test-restore.yml@refs/heads/main' }), bucket: 'x', names: ['a'] })).s === 400, 'nor any file link'); }
  const bad = { 'another repository': [{ repository_id: '1' }], 'another owner': [{ repository_owner_id: '1' }], 'a public repository': [{ repository_visibility: 'public' }], 'no visibility': [{ repository_visibility: undefined }], 'another branch': [{ ref: 'refs/heads/x' }],
    'a tag called main': [{ ref_type: 'tag' }], 'a pull request': [{ event_name: 'pull_request' }], 'a push': [{ event_name: 'push' }], 'another workflow': [{ workflow_ref: 'McGuireRE/dunnerstunner-copy/.github/workflows/other.yml@refs/heads/main' }],
    'a workflow from another branch': [{ workflow_ref: 'McGuireRE/dunnerstunner-copy/.github/workflows/nightly.yml@refs/heads/x' }], 'a workflow from another repository': [{ workflow_ref: 'evil/x/.github/workflows/nightly.yml@refs/heads/main' }],
    'made for something else': [{ aud: 'sts.amazonaws.com' }], 'a list of audiences': [{ aud: [H.AUDIENCE] }], 'another issuer': [{ iss: 'https://evil.example' }], 'run out': [{ exp: T0 / 1000 - 60 }], 'no end': [{ exp: undefined }], 'from the future': [{ iat: T0 / 1000 + 900 }], 'an old one': [{ iat: T0 / 1000 - 1000 }], 'not yet': [{ nbf: T0 / 1000 + 900 }],
    'no run': [{ run_id: 'x' }], 'signed by someone else': [{}, { key: other }], 'an unknown key': [{}, { head: { kid: 'k9' } }], 'no signature kind': [{}, { head: { alg: 'none' } }], 'a shared-secret signature': [{}, { head: { alg: 'HS256' } }] };
  for (const k of Object.keys(bad)) { const { W, post } = mk(); for (const action of ['open', 'links', 'finish']) { const r = await post({ action, token: token(...bad[k]), bucket: 'x', names: ['a'], ok: true }); expect(r.s === 403 && JSON.stringify(r.j) === '{"error":"Not allowed"}' && !W.calls.length, `refused (${action}): ${k}: ${r.s} ${JSON.stringify(r.j)}`); } }
  { const { W, post } = mk(), t = token(), cut = t.split('.');
    for (const x of [undefined, null, 5, '', 'a.b', 'a.b.c', cut[0] + '.' + cut[1] + '.', cut[0] + '.' + b(claims({ run_id: '99' })) + '.' + cut[2], 'x'.repeat(9000)]) expect((await post({ action: 'open', token: x })).s === 403, 'refused: ' + String(x).slice(0, 20));
    expect(!W.calls.length, 'and nothing asked of the database');
    expect((await post({}, 'GET')).s === 405 && (await post('not json')).s === 400 && (await post('null')).s === 400 && (await post({ action: 'constructor', token: t })).s === 400 && (await post({ action: 'x', token: t })).s === 400 && (await post('x'.repeat(300001))).s === 413, 'nonsense is turned away'); }
  // GitHub changes its key: looked for again, but an unknown one asks at most once a minute
  { const { W, post } = mk(); await post({ action: 'open', token: token() }); const n = other.publicKey.export({ format: 'jwk' }); W.keys = [Object.assign(n, { kid: 'k2' })];
    const t2 = () => token({ iat: W.clock / 1000, exp: W.clock / 1000 + 300 }, { key: other, head: { kid: 'k2' } });
    expect((await post({ action: 'open', token: t2() })).s === 403 && W.keyAsks === 1, 'not asked again within the minute'); W.clock += 61000;
    expect((await post({ action: 'open', token: t2() })).s === 200 && W.keyAsks === 2, 'the new key is found'); }

  // ── links and finish ──
  { const { W, post } = mk(), t = token(), r = await post({ action: 'links', token: t, bucket: 'property-files', names: ['a/b.pdf', 'c'] });
    expect(r.s === 200 && r.j.links.length === 2 && r.j.links[0].name === 'a/b.pdf' && W.calls[0][0] === 'copy_running', 'links while the copy is running');
    for (const x of [{ bucket: '../x' }, { bucket: 5 }, { names: [] }, { names: 'a' }, { names: [5] }, { names: [''] }, { names: Array(201).fill('a') }]) expect((await post(Object.assign({ action: 'links', token: t, bucket: 'x', names: ['a'] }, x))).s === 400, 'a bad ask: ' + JSON.stringify(x).slice(0, 40)); }
  { const { post } = mk({ stopped: true }); expect((await post({ action: 'links', token: token(), bucket: 'x', names: ['a'] })).s === 403, 'no links once the copy has finished'); }
  { const { W, post } = mk(); expect((await post({ action: 'finish', token: token(), ok: true, keeper_ok: false, detail: { files: 3 } })).s === 200 && JSON.stringify(W.calls[0]) === JSON.stringify(['copy_finish', { p_kind: 'copy', p_run: 77, p_attempt: 1, p_ok: true, p_keeper_ok: false, p_detail: { files: 3 } }]), 'finish: ' + JSON.stringify(W.calls));
    expect((await post({ action: 'finish', token: token() })).s === 400 && (await post({ action: 'finish', token: token(), ok: true, detail: { x: 'y'.repeat(3600) } })).s === 400, 'finish must say how it went, briefly'); }
  { const { post } = mk({ fail: 'copy_open' }), r = await post({ action: 'open', token: token() }); expect(r.s === 500 && JSON.stringify(r.j) === '{"error":"It didn\'t work"}', 'a failure gives no reason and no password'); }

  // ── the morning email ──
  const DUE = [{ id: 'a', kind: 'copy', last_good_at: '2026-12-26T13:30:00Z' }, { id: 'b', kind: 'test', last_good_at: null }];
  { const { W, post } = mk({ due: DUE });
    for (const s of [undefined, '', 'x', SECRET.slice(1) + 'x', 5]) expect((await post({ action: 'watch', secret: s })).s === 403, 'the watch needs its secret');
    expect((await post({ action: 'watch', token: token() })).s === 403 && !W.calls.length, 'and a copy\'s token is not it');
    const r = await post({ action: 'watch', secret: SECRET });
    expect(r.j.sent === 2 && W.mails.length === 1 && W.mails[0][0] === "Last night's copy of the portal needs a look", 'one email for both');
    out.mail = W.mails[0][1]; expect(/last good copy is from at 2026-12-26/.test(out.mail) && /hasn't passed yet/.test(out.mail) && /check the nightly copy/.test(out.mail) && !/\u2014/.test(out.mail), 'in plain words: ' + out.mail); }
  { const { W, post } = mk(); expect((await post({ action: 'watch', secret: SECRET })).j.sent === 0 && !W.mails.length, 'nothing due, no email'); }
  { const { W, post } = mk({ due: DUE, mailFail: true }); expect((await post({ action: 'watch', secret: SECRET })).s === 500 && JSON.stringify(W.calls[1]) === '["copy_mail_undo",{"p_ids":["a","b"]}]', 'an email that did not go is tried again later'); }
  { const { post } = mk({ noSecret: true }); expect((await post({ action: 'watch', secret: 'null' })).s === 403, 'no secret set: nobody'); }
  expect(logs.length === 2 && logs.every(l => l.length < 60), 'the log names the action only: ' + JSON.stringify(logs));
  console.log(JSON.stringify({ out, errs }, null, 2));
})().catch(e => { console.log(JSON.stringify({ errs: ['crashed: ' + (e && e.stack || e)] }, null, 2)); });
