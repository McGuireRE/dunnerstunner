// Race test for the directory migration (lawyers and agents), on a LOCAL PostgreSQL stand-in only (never the live project). Two real
// sessions at the same moment. A refresh, a correction and taking one off hold one advisory lock (public.directory) to the end of their
// transaction, so one waits for the other and none is ever half applied:
//   same     one batch sent twice at once: the second waits, then finds everyone the same. Nobody is there twice.
//   older    an older batch arriving while a newer one is being filed: it waits, then is refused, and leaves nothing.
//   short    a first load and a half read whole register at once: the half read one waits, then meets the full list and is refused.
//   correct  Tim corrects a phone while a refresh is changing it: he waits, and his correction notes the register's new value.
//   control  the same two loads through a copy with no lock: both add everybody (the test sees the fault when it is there).
// Makes its own scratch database from tests/pg-standin.sql and the migration, with invented rows. Run: node onboarding/tests/directory-race.js
// (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js). Named .js, not .test.js, so run-all.js doesn't run it.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'dirrace_' + process.pid, cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const AGENT = `select set_config('request.jwt.claims', '{"email":"agent@example.test","role":"authenticated"}', false) \\g /dev/null\n`;
const DIR = path.join(__dirname, '..', 'migrations'), MIG = fs.readFileSync(path.join(DIR, fs.readdirSync(DIR).find(f => /^\d{3}_directory\.sql$/.test(f))), 'utf8');
const batch = (n, day, x) => JSON.stringify(Object.assign({ format: 'mre.directory/1', list: 'lawyers', source: 'nzls', gathered_on: day, full: true, rows: Array.from({ length: n }, (_, i) => ({ name: 'Rbrace Lawyer' + i, firm: 'Rbrace Law ' + i % 5, phone: (x && x.phone) || '' })) }, (x && x.top) || {}));
const send = (b, fn) => `select j->>'added', j->>'same', j->>'changed' from (select public.${fn || 'agent_directory_refresh'}('${b}') j) q;`;
// the first holds its transaction open 0.8 s once its work is done; the second starts 0.3 s in
const race = async (a, b) => { const x = psql(`${AGENT}begin; ${a} select pg_sleep(0.8) \\g /dev/null\ncommit;`); await wait(300); const t = Date.now(), y = psql(AGENT + b); const r = await Promise.all([x, y]); r[1].ms = Date.now() - t; return r; };
const empty = 'delete from public.lawyers where true; delete from public.law_firms where true; delete from public.directory_corrections where true; delete from public.directory_runs where true;';
(async () => {
  execFileSync(C0, [...CA, DB], { cwd: '/tmp' });
  try {
    let r = await psql(fs.readFileSync(path.join(__dirname, 'pg-standin.sql'), 'utf8') + '\n' + MIG); if (r.c) throw new Error(r.e);
    r = await race(send(batch(20, '2026-12-01')), send(batch(20, '2026-12-01'))); out.same = [r.map(x => x.o || x.e), (await psql('select count(*), count(distinct name) from public.lawyers')).o];
    ok(r[0].o === '20|0|0' && r[1].o === '0|20|0' && out.same[1] === '20|20', 'the same batch twice at once: ' + JSON.stringify(out.same)); ok(r[1].ms > 400, 'the second waited');
    r = await race(send(batch(20, '2026-12-10', { phone: '03 999 9100' })), send(batch(20, '2026-12-05', { phone: '03 999 9055' }))); out.older = [r[0].o, r[1].e.split('\n')[0], (await psql(`select count(*) filter (where phone = '03 999 9100'), (select count(*) from public.directory_runs) from public.lawyers`)).o];
    ok(r[0].o === '0|0|20' && /before the last one filed/.test(r[1].e) && out.older[2] === '20|3', 'an older batch meets the newer one: ' + JSON.stringify(out.older));
    await psql(empty);
    r = await race(send(batch(20, '2026-12-11')), send(batch(5, '2026-12-11'))); out.short = [r[0].o, r[1].e.split('\n')[0], (await psql('select count(*) from public.lawyers where gone_at is null')).o];
    ok(r[0].o === '20|0|0' && /finds only 5 of the 20/.test(r[1].e) && out.short[2] === '20', 'a half read register meets the full list: ' + JSON.stringify(out.short));
    r = await race(send(batch(20, '2026-12-12', { phone: '03 999 9200' })), `select public.agent_directory_correct('lawyer', (select id from public.lawyers where name = 'Rbrace Lawyer0'), 'phone', '"03 999 9201"')->'c'->'phone'->>'register';`); out.correct = [r[0].o, r[1].o || r[1].e];
    ok(r[0].o === '0|0|20' && r[1].o === '03 999 9200', 'a correction during a refresh waits and notes the new value: ' + JSON.stringify(out.correct));
    const def = (await psql(`select pg_get_functiondef('public.agent_directory_refresh(jsonb)'::regprocedure)`)).o, bare = def.replace('public.agent_directory_refresh', 'public.rb_nolock').replace(/perform pg_advisory_xact_lock\([^;]*;/, '');
    if (bare.includes('advisory')) throw new Error('the control still locks'); await psql(bare); await psql(empty);
    const NF = { top: { full: false } }, firmless = b => b.replace(/,"firm":"[^"]*"/g, '');
    r = await race(send(firmless(batch(20, '2026-12-12', NF)), 'rb_nolock'), send(firmless(batch(20, '2026-12-12', NF)), 'rb_nolock')); out.control = (await psql('select count(*), count(distinct name) from public.lawyers')).o;
    ok(out.control === '40|20', 'the control shows the fault: ' + out.control);
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
