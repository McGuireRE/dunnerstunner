// Prints the SQL that takes migration 095 (data care, bundle A) away again. Nothing here runs it: it is for the day it is needed.
//   node onboarding/tests/data-care-undo.js [<spellings file>] > <file>.sql
// Every function 095 replaced goes back to the body in the file that defined it last (checked against live by md5 before 095 was written);
// the triggers, the index and the new functions are dropped. The spellings file is the private list taken just before 095 goes live
// (DATA-CARE-PLAN.md, "To undo"): [{ "id": ..., "suburb": ... }], and puts each sale's old spelling back. It is never kept in the repository.
// Proved by tests/data-care-undo-check.js on the local copy. (Not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), M = path.join(__dirname, '..', 'migrations');
const FROM = { '040': ['appraisal_joined_suburbs'],
  '054': ['appraisal_suburb_sales', 'agent_market_sales_review', 'sales_medians', 'agent_sales_medians', 'agent_sales_library', 'appraisal_comp_library'],
  '067': ['for_sale_homes_rules', 'agent_for_sale_near', 'agent_for_sale_list'], '062': ['agent_sales_run_start'],
  '091': ['sales_file', 'sales_file_advert', 'agent_sales_import', 'sales_correct_set'], '092': ['agent_appraisal_send'] };
const out = ["set local statement_timeout = '20s';", '-- 095 undone: triggers and index first, so nothing below is folded again',
  'drop trigger if exists market_sales_one_spelling on public.market_sales;', 'drop trigger if exists suburb_groups_one_spelling on public.suburb_groups;', 'drop index if exists public.appraisal_media_library_once;'];
for (const [n, fns] of Object.entries(FROM)) { const file = fs.readdirSync(M).find(f => f.startsWith(n + '_')), sql = fs.readFileSync(path.join(M, file), 'utf8');
  for (const fn of fns) { const at = [...sql.matchAll(new RegExp('^create (or replace )?function public\\.' + fn + '\\(', 'gm'))].pop(); if (!at) throw new Error(fn + ' is not in ' + file);
    const rest = sql.slice(at.index), tag = /\bas (\$[a-z_]*\$)/.exec(rest), end = rest.indexOf(tag[1], tag.index + tag[0].length); 
    out.push('-- ' + fn + ' (' + file + ')', rest.slice(0, end + tag[1].length).replace(/^create function/, 'create or replace function') + rest.slice(end + tag[1].length).split('\n')[0]); } }
out.push('drop function if exists public.sales_advert_named(jsonb, text, timestamptz, uuid);', 'drop function if exists public.agent_sales_gaps(integer);', 'drop function if exists public.agent_sales_suburb_names(timestamptz);', 'drop function if exists public.suburb_one_spelling();');
if (process.argv[2]) { const rows = JSON.parse(fs.readFileSync(process.argv[2], 'utf8')); for (const r of rows) if (!/^[0-9a-f-]{36}$/i.test(r.id) || typeof r.suburb !== 'string' || !r.suburb) throw new Error('not a list of { id, suburb }');
  if (rows.length) out.push('-- the old spellings, only where the suburb is still the one 095 wrote', "update public.market_sales m set suburb = q.suburb from (values\n" + rows.map(r => "  ('" + r.id + "'::uuid, '" + r.suburb.replace(/'/g, "''") + "')").join(',\n') + ") q(id, suburb)\n where m.id = q.id and m.suburb = public.report_suburb(q.suburb) and m.suburb is distinct from q.suburb;"); }
process.stdout.write(out.join('\n') + '\n');
