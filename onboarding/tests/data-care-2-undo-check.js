// Proves tests/data-care-2-undo.js on a LOCAL PostgreSQL copy only (never the live project): 096 on, then its undo; 096 and 097 on, then
// both undone. Every function (its body, its arguments, who may call it), trigger, policy, check, table and index must be as it was. Run:
// bash onboarding/tests/data-care-build.sh, then node onboarding/tests/data-care-2-undo-check.js   (DJ_TEMPLATE names another copy)
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'djundo_' + process.pid, S = (c, a, input) => execFileSync('sudo', ['-u', 'postgres', c, ...a], { cwd: '/tmp', input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 1 << 27 });
const q = (sql, one) => S('psql', ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', ...(one ? ['-1'] : []), '-f', '-'], sql).trim();
const SHAPE = `select 'f ' || p.oid::regprocedure || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce((select string_agg(x, ',' order by x) from unnest(p.proacl::text[]) x), '-') from pg_proc p where pronamespace = 'public'::regnamespace and prokind = 'f'
 union all select 't ' || md5(pg_get_triggerdef(oid)) from pg_trigger where not tgisinternal union all select 'i ' || indexdef from pg_indexes where schemaname = 'public'
 union all select 'p ' || tablename || ' ' || policyname || ' ' || coalesce(qual, '') || coalesce(with_check, '') from pg_policies where schemaname = 'public'
 union all select 'c ' || conrelid::regclass || ' ' || conname || ' ' || pg_get_constraintdef(oid) from pg_constraint where connamespace = 'public'::regnamespace
 union all select 'r ' || relname || ' ' || coalesce((select string_agg(x, ',' order by x) from unnest(relacl::text[]) x), '-') from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'v') order by 1;`;
const mig = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', fs.readdirSync(path.join(__dirname, '..', 'migrations')).find(f => f.startsWith(n + '_'))), 'utf8');
const undo = n => execFileSync('node', [path.join(__dirname, 'data-care-2-undo.js'), n], { encoding: 'utf8' });
const bad = [], same = (was, what) => { const a = was.split('\n'), b = q(SHAPE).split('\n'); b.filter(x => !a.includes(x)).forEach(x => bad.push(what + ', not as before: ' + x.slice(0, 200))); a.filter(x => !b.includes(x)).forEach(x => bad.push(what + ', missing: ' + x.slice(0, 200))); return a.length; };
S('createdb', ['-T', process.env.DJ_TEMPLATE || 'dj_tpl', DB]);
try {
  const s0 = q(SHAPE); q(mig('096'), true); const s1 = q(SHAPE); if (s1 === s0) bad.push('096 changed nothing: the check sees nothing');
  q(undo('096'), true); let n = same(s0, '096 undone');
  if (fs.readdirSync(path.join(__dirname, '..', 'migrations')).some(f => f.startsWith('097_'))) {
    q(mig('096'), true); q(mig('097'), true); if (q(SHAPE) === s1) bad.push('097 changed nothing: the check sees nothing');
    q(undo('097'), true); same(s1, '097 undone'); q(undo('096'), true); same(s0, 'both undone');
  }
  console.log(bad.length ? 'PROBLEMS:\n' + bad.join('\n') : 'undo: ' + n + ' functions, triggers, policies, checks, tables and indexes as before');
} catch (e) { bad.push('x'); console.log(String(e.stderr || e.message).slice(0, 1200)); } finally { S('dropdb', ['--if-exists', DB]); }
process.exit(bad.length ? 1 : 0);
