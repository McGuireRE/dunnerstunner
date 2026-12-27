// Tell Claude, end to end on this machine only: the real function (fn/tell_claude.ts, run by Deno) on a local copy of the database with migration 111, asked by
// the official client library, sign-in and all. A tiny stand-in answers for Supabase's address: /rest/v1/rpc runs the call as service_role, and
// /functions/v1/tell-claude goes to the function. Claude's return address and the site's /.well-known/ file are answered from here too. Made-up people.
// Needs: bash onboarding/tests/tell-claude-build.sh; deno; and npm install --prefix <dir> @modelcontextprotocol/sdk, given as CLIENT_DIR.
// Run: CLIENT_DIR=/tmp/cl node onboarding/tests/tell-claude-e2e.js     (named .js, not .test.js, so run-all.js doesn't run it)
const { spawn, spawnSync, execFileSync } = require('child_process'), http = require('http'), fs = require('fs'), path = require('path'), crypto = require('crypto');
const ROOT = path.join(__dirname, '..', '..'), DB = 'tce2e_' + process.pid, PORT = 8791, FP = 8792, S = ['-u', 'postgres'], errs = []; let n = 0;
const ok = (c, m) => { n++; if (!c) errs.push(m); }, q = s => "'" + String(s).replace(/'/g, "''") + "'", wait = ms => new Promise(r => setTimeout(r, ms));
const sql = s => { const r = spawnSync('sudo', [...S, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp', input: s }); if (r.status) throw new Error(String(r.stderr)); return String(r.stdout).trim(); };
const tim = s => sql(`select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated', 'aal', 'aal2', 'sub', gen_random_uuid())::text, false) \\g /dev/null\nset role authenticated;\n${s}`);
const dir = process.env.CLIENT_DIR || '/tmp/cl', imp = f => import(path.join(dir, 'node_modules', '@modelcontextprotocol', 'sdk', 'dist', 'esm', f));
(async () => {
  execFileSync('sudo', [...S, 'createdb', '-T', 'tc_tpl', DB], { cwd: '/tmp' }); let fn, srv;
  try {
    sql('begin;\n' + fs.readFileSync(path.join(ROOT, 'onboarding/migrations/111_tell_claude.sql'), 'utf8') + '\ncommit;');
    srv = http.createServer(async (req, res) => {
      let b = ''; for await (const c of req) b += c;
      const m = /^\/rest\/v1\/rpc\/(\w+)/.exec(req.url);
      if (m) { const a = Object.entries(JSON.parse(b)).map(([k, v]) => `${k} => ${v !== null && typeof v === 'object' ? q(JSON.stringify(v)) + '::jsonb' : v === null ? 'null' : q(v)}`).join(', ');
        try { const o = sql(`set role service_role; select to_jsonb(public.${m[1]}(${a}));`); res.writeHead(200, { 'content-type': 'application/json' }); res.end(o || 'null'); } catch (e) { res.writeHead(400, { 'content-type': 'application/json' }); res.end(JSON.stringify({ message: String(e.message) })); } return; }
      const h = { ...req.headers }; delete h.host; delete h['content-length']; delete h.connection;
      const r = await fetch(`http://127.0.0.1:${FP}` + req.url.replace('/functions/v1', ''), { method: req.method, headers: h, body: b || undefined, redirect: 'manual' });
      const hs = Object.fromEntries(r.headers); delete hs['content-encoding']; delete hs['content-length']; delete hs['transfer-encoding']; res.writeHead(r.status, hs); res.end(Buffer.from(await r.arrayBuffer()));
    }).listen(PORT);
    const main = path.join('/tmp', 'tce2e_' + process.pid + '.ts');
    fs.writeFileSync(main, `const serve = Deno.serve; (Deno as any).serve = (h: any) => serve({ port: ${FP}, hostname: "127.0.0.1", onListen() {} }, h); await import("${path.join(ROOT, 'fn/tell_claude.ts')}");`);
    fn = spawn('deno', ['run', '-A', '--no-check', main], { env: { ...process.env, SUPABASE_URL: `http://127.0.0.1:${PORT}`, SUPABASE_SERVICE_ROLE_KEY: 'local-stand-in' }, stdio: ['ignore', 'pipe', 'pipe'] }); let log = ''; fn.stdout.on('data', d => log += d); fn.stderr.on('data', d => log += d);
    for (let i = 0; i < 120; i++) { try { await fetch(`http://127.0.0.1:${FP}/tell-claude/x`); break; } catch (_) { await wait(500); } }
    const BASE = `http://127.0.0.1:${PORT}/functions/v1/tell-claude`, LIVE = 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/tell-claude', CB = 'https://claude.ai/api/mcp/auth_callback';
    // the site's file, sent the way GitHub Pages sends a file with no ending; its addresses are the live ones, so they come here instead
    const net = async (u, o) => { u = String(u); if (u === 'https://packages.dunnerstunner.co.nz/.well-known/oauth-authorization-server') return new Response(fs.readFileSync(path.join(ROOT, '.well-known/oauth-authorization-server')), { headers: { 'content-type': 'application/octet-stream' } }); if (u.startsWith('https://packages.')) return new Response('no', { status: 404 }); return fetch(u.replace(LIVE, BASE), o); };
    const { Client } = await imp('client/index.js'), { StreamableHTTPClientTransport: Tr } = await imp('client/streamableHttp.js');
    let kept = {}, to = null;
    const provider = { get redirectUrl() { return CB; }, get clientMetadata() { return { redirect_uris: [CB], client_name: 'Claude', grant_types: ['authorization_code', 'refresh_token'], response_types: ['code'], token_endpoint_auth_method: 'none' }; },
      state: () => 'st-1', clientInformation: () => kept.client, saveClientInformation: c => { kept.client = c; }, tokens: () => kept.tokens, saveTokens: t => { kept.tokens = t; }, redirectToAuthorization: u => { to = u; }, saveCodeVerifier: v => { kept.v = v; }, codeVerifier: () => kept.v };
    let tr = new Tr(new URL(BASE), { authProvider: provider, fetch: net }), k = new Client({ name: 'check', version: '1' });
    let e0 = ''; try { await k.connect(tr); } catch (e) { e0 = e.constructor.name; } ok(/Unauthorized/.test(e0) && to, 'the client is sent to sign in: ' + e0);
    const land = await fetch(String(to).replace(LIVE, BASE), { redirect: 'manual' }), page = new URL(land.headers.get('location')); ok(page.pathname === '/claude' && page.searchParams.get('state') === 'st-1', 'and lands on the portal: ' + page);
    // what the portal's page does when Tim says yes
    const approve = ch => { const code = crypto.randomBytes(32).toString('base64url'); tim(`select public.agent_claude_approve(${q(JSON.stringify({ redirect: CB, challenge: ch, print: crypto.createHash('sha256').update(code).digest('hex') }))});`); return code; };
    await tr.finishAuth(approve(page.searchParams.get('connect'))); ok(kept.tokens && kept.tokens.access_token && kept.tokens.refresh_token, 'signed in');
    tr = new Tr(new URL(BASE), { authProvider: provider, fetch: net }); k = new Client({ name: 'check', version: '1' }); await k.connect(tr);
    ok(/Tim McGuire/.test(k.getInstructions() || ''), 'it is told how to behave'); const tools = (await k.listTools()).tools; ok(tools.length === 11 && tools.every(t => t.description && t.annotations.destructiveHint === false), 'eleven tools: ' + tools.map(t => t.name));
    const call = async (name, a) => { const r = await k.callTool({ name, arguments: a }); return (r.isError ? 'ERR ' : '') + r.content[0].text; };
    let t = await call('new_lead', { kind: 'seller', name: 'Alex Tcsample', address: '9 Tcexample Road, Mosgiel, Dunedin', phone: '021 555 0142', how_met: "Met at the school's fair" }); ok(/^Filed on Alex Tcsample, 9 Tcexample Road/.test(t), t);
    t = await call('find', { words: 'alex' }); const ref = (/lead:[0-9a-f-]{36}/.exec(t) || [])[0]; ok(ref && !/555/.test(t), t);
    t = await call('add_note', { about: [ref], words: 'Roof redone in 2019' }); ok(/^Filed on Alex Tcsample/.test(t), t);
    t = await call('add_step', { who: ref, words: 'Ring to book a visit', due_on: new Date(Date.now() + 20 * 864e5).toISOString().slice(0, 10) }); ok(/^Filed/.test(t), t);
    t = await call('read_lead', { lead: ref }); ok(/021 555 0142/.test(t) && /Roof redone/.test(t) && /Ring to book/.test(t), t); t = await call('due', { days: 30 }); ok(/Ring to book/.test(t), t);
    t = await call('log_entry', { about: [ref], how: 'call', words: 'Closer to family' }); ok(/waiting on Tim's Home/.test(t), t); t = await call('ask_tim', { what: 'remove_contact', who: ref, value: '021 555 0142' }); ok(/^Not done yet/.test(t), t);
    t = await call('photo_link', { home: ref }); ok(/\/properties\/[0-9a-f-]{36}\/photos$/.test(t), t); t = await call('undo', {}); ok(/^Undone: Remove 021/.test(t), t); t = await call('add_note', { about: ['lead:nope'], words: 'x' }); ok(/^ERR Not done/.test(t), t);
    const bad = await k.callTool({ name: 'add_note', arguments: { about: [], words: '' } }).catch(e => e); ok(bad.isError || bad.message, 'a call with nothing in it');
    // the pass runs out: Claude renews it by itself, and carries on
    const old = kept.tokens.access_token; sql("update public.claude_passes set ends_at = now() - interval '1 second' where kind = 'access';"); t = await call('find', { words: 'alex' }); ok(/lead:/.test(t) && kept.tokens.access_token !== old, 'renewed by itself');
    tim('select public.agent_claude_off();'); let e1 = ''; try { t = await call('find', { words: 'alex' }); } catch (e) { e1 = e.constructor.name + ' ' + e.message; } ok(e1, 'Turn off ends it at once: ' + t);
    ok(!/Alex|Roof|555|Tcsample/.test(log), 'nothing said is in the log: ' + log.slice(0, 300));
    const pass = (await sql("select string_agg(print, '') from public.claude_passes;")); ok(!pass.includes(old), 'no pass is kept'); ok(sql("select count(*) from public.crm_communications where summary = 'Closer to family';") === '0', 'the draft never reached the Diary');
  } finally { if (fn) fn.kill(); if (srv) srv.close(); execFileSync('sudo', [...S, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(errs.length ? 'FAILED ' + JSON.stringify(errs, null, 1) : 'ok, ' + n + ' checks'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
