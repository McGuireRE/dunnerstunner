// Migration 125 on the local stand-in: the rollback test, then 125 and its undo for real, on a copy. Needs local PostgreSQL with a template that matches live (tests/people-time-build.sh makes it):
//   node onboarding/tests/area-joined-local.js [template, pt_tpl] [sales to add, to time it at live's size]
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), T = process.argv[2] || 'pt_tpl', N = +process.argv[3] || 0, DB = 'aj_local', M = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8');
const sh = (a, input) => execFileSync('runuser', ['-u', 'postgres', '--', ...a], { input, encoding: 'utf8', cwd: '/tmp', stdio: ['pipe', 'pipe', 'pipe'] }), q = (s, ...x) => sh(['psql', '-d', DB, '-qAt', '-v', 'ON_ERROR_STOP=1', ...x, '-f', '-'], s).trim();
const need = (ok, what) => { if (!ok) { console.log('WRONG: ' + what); process.exitCode = 1; } };
try { sh(['dropdb', '--if-exists', DB]); sh(['createdb', '-T', T, DB]);
  if (N) q(`insert into public.market_sales (address, suburb, sold_on, price, floor_m2, land_m2, property_type, source, source_ref) select i || ' Rbseed Road', 'Rbseed ' || chr(65 + i % 26), current_date - (i % 700), 400000 + i, 120, 600, 'Residence', 'reinz', 'rb-seed-' || i from generate_series(1, ${N}) i; analyze;`);
  const look = `select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), '|' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace = 'public'::regnamespace`;
  let said = ''; const t = Date.now(), before = q(look); try { q(execFileSync('node', [path.join(__dirname, 'area-joined-rollback.js')], { encoding: 'utf8' })); } catch (e) { said = String(e.stderr); }
  const m = said.match(/ROLLBACK[^]*?(?=\nCONTEXT|$)/); console.log((m ? m[0] : said) + ' (' + (Date.now() - t) / 1000 + ' s)'); need(/ROLLBACK \d+ checks as expected/.test(said), 'the rollback test'); need(q(look) === before, 'nothing kept');
  q(M('125_area_report_joined.sql'), '-1'); need(q(look) !== before, '125 for real'); let twice = ''; try { q(M('125_area_report_joined.sql'), '-1'); } catch (e) { twice = String(e.stderr); } need(/have changed since 125 was written/.test(twice), 'a second time is refused');
  q(M('125_area_report_joined_undo.sql'), '-1'); need(q(look) === before, 'the undo puts both functions back'); q(M('125_area_report_joined.sql'), '-1');
} catch (e) { console.log(String(e.stderr || e)); process.exitCode = 1; } finally { try { sh(['dropdb', '--if-exists', DB]); } catch (_) { } }
