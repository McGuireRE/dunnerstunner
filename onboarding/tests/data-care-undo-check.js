// Proves tests/data-care-undo.js on a LOCAL PostgreSQL stand-in only (never the live project): a copy with invented sales under both
// spellings, 095 on, then the undo. Every function (its body, its arguments, who may call it), trigger and index must be as it was, and
// every sale's suburb. Run: bash onboarding/tests/data-care-build.sh, then node onboarding/tests/data-care-undo-check.js
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), os = require('os');
const DB = 'dcundo_' + process.pid, S = (c, a, input) => execFileSync('sudo', ['-u', 'postgres', c, ...a], { cwd: '/tmp', input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 1 << 26 });
const q = (sql, one) => S('psql', ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', ...(one ? ['-1'] : []), '-f', '-'], sql).trim();
const SHAPE = `select 'f ' || p.oid::regprocedure || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce((select string_agg(x, ',' order by x) from unnest(p.proacl::text[]) x), '-') from pg_proc p where pronamespace = 'public'::regnamespace and prokind = 'f'
 union all select 't ' || md5(pg_get_triggerdef(oid)) from pg_trigger where not tgisinternal union all select 'i ' || indexdef from pg_indexes where schemaname = 'public' order by 1;`;
const ROWS = "select string_agg(concat_ws('~', id, suburb, addr_key, sold_on, price, gathered_at, created_at), E'\\n' order by id) from public.market_sales;";
let bad = [];
S('createdb', ['-T', process.env.DC_TEMPLATE || 'dc_tpl', DB]);
try {
  q("insert into public.market_sales (suburb, sold_on, price, address, source) select (array['St Rbton','St. Rbton','Saint Rbton','Rbvale'])[1 + i % 4], current_date - i, 500000 + i, i || ' Rbundo Street', 'reinz' from generate_series(1, 40) i;");
  const shape = q(SHAPE), rows = q(ROWS), list = q("select coalesce(json_agg(json_build_object('id', id, 'suburb', suburb)), '[]') from public.market_sales where suburb is distinct from public.report_suburb(suburb);");
  q(fs.readFileSync(path.join(__dirname, '..', 'migrations', '095_data_care.sql'), 'utf8'), true);
  if (q(SHAPE) === shape) bad.push('095 changed nothing: the check sees nothing'); if (q(ROWS) === rows) bad.push('095 moved no spelling: the check sees nothing');
  const f = path.join(os.tmpdir(), DB + '.json'); fs.writeFileSync(f, list); const undo = execFileSync('node', [path.join(__dirname, 'data-care-undo.js'), f], { encoding: 'utf8' }); fs.unlinkSync(f);
  q(undo, true);
  const a = shape.split('\n'), b = q(SHAPE).split('\n'); b.filter(x => !a.includes(x)).forEach(x => bad.push('not as before: ' + x)); a.filter(x => !b.includes(x)).forEach(x => bad.push('missing: ' + x));
  if (q(ROWS) !== rows) bad.push('a sale is not as it was');
  console.log(bad.length ? 'PROBLEMS:\n' + bad.join('\n') : 'undo: ' + a.length + ' functions, triggers and indexes as before, 40 sales as before (' + JSON.parse(list).length + ' respelt and put back)');
} catch (e) { bad.push('x'); console.log(String(e.stderr || e.message).slice(0, 800)); } finally { S('dropdb', ['--if-exists', DB]); }
process.exit(bad.length ? 1 : 0);
