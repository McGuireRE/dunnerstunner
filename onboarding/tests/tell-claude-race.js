// Two things at the same moment (111): Turn off against a filing, two renewals of one pass, one code swapped twice, and the same thing said twice. On a
// local copy of the database, never live: bash onboarding/tests/tell-claude-build.sh first. Run: node onboarding/tests/tell-claude-race.js
const { spawn, spawnSync, execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), crypto = require('crypto');
const DB = 'tcrace_' + process.pid, S = ['-u', 'postgres'], errs = []; let n = 0; const ok = (c, m) => { n++; if (!c) errs.push(m); }, h = () => crypto.randomBytes(32).toString('hex'), wait = ms => new Promise(r => setTimeout(r, ms));
const sql = s => { const r = spawnSync('sudo', [...S, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp', input: s }); if (r.status) throw new Error(String(r.stderr)); return String(r.stdout).trim(); };
const go = s => new Promise(res => { const p = spawn('sudo', [...S, 'psql', '-d', DB, '-Atq', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', () => res({ o: o.trim(), e: e.trim() })); p.stdin.end(s); });
const TIM = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated', 'aal', 'aal2', 'sub', gen_random_uuid())::text, false) \\g /dev/null\n`;
const CB = 'https://claude.ai/api/mcp/auth_callback', CH = 'c'.repeat(43);
const approve = () => { const code = h(); sql(TIM + `select public.agent_claude_approve('${JSON.stringify({ redirect: CB, challenge: CH, print: code })}');`); return code; };
const swap = (code, a, r) => `select public.claude_pass_swap('${code}', '${CH}', '${CB}', '${a}', '${r}');`, note = (a, w, id) => `select public.claude_do('${a}', 'add_note', '${JSON.stringify({ about: ['person:' + id], words: w })}');`;
const on = () => { const code = approve(), a = h(), r = h(); const x = sql(swap(code, a, r)); if (!/"ok"/.test(x)) throw new Error('not connected ' + x); return { a, r }; };
(async () => {
  execFileSync('sudo', [...S, 'createdb', '-T', 'tc_tpl', DB], { cwd: '/tmp' });
  try {
    sql('begin;\n' + fs.readFileSync(path.join(__dirname, '..', 'migrations', '111_tell_claude.sql'), 'utf8') + '\ncommit;'); const id = crypto.randomUUID(); sql(`insert into public.crm_contacts (id, display_name) values ('${id}', 'Pat Tcrace');`);
    // a filing is under way when he turns it off: that one finishes first, and nothing after it
    let P = on(), f = go(`begin;\n${note(P.a, 'first', id)}\nselect pg_sleep(1.5);\ncommit;`); await wait(500); let t0 = Date.now(), off = go(TIM + 'select public.agent_claude_off();'), late = go(note(P.a, 'second', id)); const [r1, r2, r3] = await Promise.all([f, off, late]);
    ok(/"ok"/.test(r1.o) && /"on": false/.test(r2.o) && !r2.e, 'Turn off waits for the one under way: ' + r1.o + r2.o + r2.e); ok(/"ok"/.test(r3.o) || /sign_in/.test(r3.o), 'the late one is one or the other: ' + r3.o + r3.e); ok(Date.now() - t0 < 6000, 'nobody is stuck');
    ok(/sign_in/.test(sql(note(P.a, 'third', id))), 'nothing after it'); ok(/invalid_grant/.test(sql(`select public.claude_pass_renew('${P.r}', '${h()}', '${h()}');`)), 'nor a renewal');
    // he turns it off first, and holds: the filing waits, then is refused
    P = on(); off = go(TIM + 'begin;\nselect public.agent_claude_off();\nselect pg_sleep(1.2);\ncommit;'); await wait(400); f = go(note(P.a, 'too late', id)); await off; ok(/sign_in/.test((await f).o) && sql("select count(*) from public.claude_filings where words = 'too late';") === '0', 'off first: refused, nothing written ' + (await f).o);
    // a renewal against Turn off
    P = on(); const ends = await Promise.all([go(TIM + 'select public.agent_claude_off();'), go(`select public.claude_pass_renew('${P.r}', '${h()}', '${h()}');`)]); ok(!ends[0].e && sql('select count(*) from public.claude_connections where off_at is null and on_at is not null;') === '0', 'off whichever came first: ' + ends[0].e);
    // two renewals of the same pass at once (a phone and a computer): both work, and it stays on
    P = on(); const A = [h(), h(), h(), h()], rn = await Promise.all(A.map(a => go(`select public.claude_pass_renew('${P.r}', '${a}', '${h()}');`))); ok(rn.every(x => /"ok"/.test(x.o)), 'renewals at once: ' + rn.map(x => x.o + x.e)); ok(A.every(a => /"ok"/.test(sql(`select public.claude_do('${a}', 'here', '{}');`))), 'each pass works');
    // one code, swapped by two at once: one wins, and since it was used twice the connection ends
    const code = approve(), s2 = await Promise.all([go(swap(code, h(), h())), go(swap(code, h(), h()))]); ok(s2.filter(x => /"ok"/.test(x.o)).length === 1, 'one code, one pass: ' + s2.map(x => x.o + x.e)); ok(sql("select count(*) from public.claude_connections where off_why = 'reused';") === '1', 'and it is off, as someone else had it');
    // two approvals swapped at once: one connection at the end
    const c1 = approve(), c2 = approve(); const two = await Promise.all([go(swap(c1, h(), h())), go(swap(c2, h(), h()))]); ok(two.every(x => !x.e) && sql('select count(*) from public.claude_connections where off_at is null and on_at is not null;') === '1', 'one at a time: ' + two.map(x => x.o + x.e));
    // the same note twice at once: filed once
    P = on(); const same = await Promise.all([1, 2, 3, 4].map(() => go(note(P.a, 'said twice', id)))); ok(same.every(x => /"ok"/.test(x.o)) && sql("select count(*) from public.claude_filings where words = 'said twice';") === '1', 'said twice, filed once: ' + same.map(x => x.o + x.e));
    // he and Claude settle the same one at once: once only
    const e = JSON.parse(sql(`select public.claude_do('${P.a}', 'log_entry', '${JSON.stringify({ about: ['person:' + id], how: 'call', words: 'A race' })}');`)).ok.id, both = await Promise.all([go(TIM + `select public.agent_claude_yes('${e}', '{}');`), go(`select public.claude_do('${P.a}', 'undo', '{"id":"${e}"}');`)]);
    const st = sql(`select state from public.claude_filings where id = '${e}';`), k = +sql("select count(*) from public.crm_communications where summary = 'A race';"); ok((st === 'done' && k === 1) || (st === 'undone' && k === 0), 'locked or undone, never both: ' + st + k + both.map(x => x.o + x.e));
  } finally { execFileSync('sudo', [...S, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(errs.length ? 'FAILED ' + JSON.stringify(errs, null, 1) : 'ok, ' + n + ' checks'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
