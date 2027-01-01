// Migration 136 on the local stand-in: the rollback test, then 136 and its undo for real, on a copy. Needs local PostgreSQL with sl_tpl (tests/seal-build.sh):
//   node onboarding/tests/kicker-beside-local.js
// It also writes tests/kicker-beside-practice.sql, which is what runs on live as the practice run once Tim says "ready": it raises at the end, so nothing is kept.
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), DB = 'kb_local', M = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8');
const sh = (a, input) => execFileSync('runuser', ['-u', 'postgres', '--', ...a], { input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }), q = (s, ...x) => sh(['psql', '-d', DB, '-qAt', '-v', 'ON_ERROR_STOP=1', ...x, '-f', '-'], s).trim(), need = (ok, what) => { if (!ok) { console.log('WRONG: ' + what); process.exitCode = 1; } };
try { sh(['dropdb', '--if-exists', DB]); sh(['createdb', '-T', 'sl_tpl', DB]);
  // sl_tpl stands just before 116: the sign-up page's own migrations go on first
  for (const f of fs.readdirSync(path.join(__dirname, '..', 'migrations')).filter(x => /^1(1[6-9]|2\d)_/.test(x) && !/_undo/.test(x) && +x.slice(0, 3) <= 120).sort()) sh(['env', 'PGOPTIONS=-c check_function_bodies=off', 'psql', '-d', DB, '-q', '-v', 'ON_ERROR_STOP=1', '-1', '-f', '-'], M(f));
  const sql = execFileSync('node', [path.join(__dirname, 'sign-up-rollback.js'), '136_kicker_beside.sql', 'kicker-beside-rollback.sql'], { encoding: 'utf8' }); fs.writeFileSync(path.join(__dirname, 'kicker-beside-practice.sql'), sql);
  let said = ''; try { q(sql); } catch (e) { said = String(e.stderr); } const m = said.match(/ROLLBACK[^]*?(?=\nCONTEXT|$)/); console.log(m ? m[0] : said); need(/ROLLBACK \d+ checks right\. WRONG: none/.test(said), 'the rollback test');
  const look = "select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), '|' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace = 'public'::regnamespace", before = q(look);
  q(M('136_kicker_beside.sql'), '-1'); need(q(look) !== before, '136 for real'); q(M('136_kicker_beside_undo.sql'), '-1'); need(q(look) === before, 'the undo puts it all back');
} catch (e) { console.log(String(e.stderr || e)); process.exitCode = 1; } finally { try { sh(['dropdb', '--if-exists', DB]); } catch (_) { } }
console.log(process.exitCode ? 'FAILED' : 'PASS');
