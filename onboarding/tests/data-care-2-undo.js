// Prints the SQL that takes migration 096 (removing a file) or 097 (the check for doubles) away again. Nothing here runs it: it is for the
// day it is needed.
//   node onboarding/tests/data-care-2-undo.js 096 > <file>.sql      (or 097; undo 097 before 096)
// Every function the migration replaced goes back to the body in the file that defined it last (checked against live by md5 before the
// migration was written); what it added is dropped. Files in Removed stay there and come back as before.
// Proved by tests/data-care-2-undo-check.js on the local copy. (Not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), M = path.join(__dirname, '..', 'migrations');
const PLAN = {
  '096': { first: ['drop policy if exists pd_agent_not_removed on public.property_documents;'],
    from: { '058': ['property_remove_block', 'agent_property_removable', 'agent_property_shelve'] },
    last: ['drop function if exists public.agent_property_remove(uuid, text);', 'drop function if exists public.property_goes_with(uuid);', 'drop function if exists public.property_doc_block(uuid);', 'drop function if exists public.shelf_day(timestamptz);'] },
};
const plan = PLAN[process.argv[2]]; if (!plan) { console.error('Which one: ' + Object.keys(PLAN).join(' or ') + '?'); process.exit(1); }
const out = ["set local statement_timeout = '20s';", '-- ' + process.argv[2] + ' undone', ...plan.first];
for (const [n, fns] of Object.entries(plan.from)) { const file = fs.readdirSync(M).find(f => f.startsWith(n + '_')), sql = fs.readFileSync(path.join(M, file), 'utf8');
  for (const fn of fns) { const at = [...sql.matchAll(new RegExp('^create (or replace )?function public\\.' + fn + '\\(', 'gim'))].pop(); if (!at) throw new Error(fn + ' is not in ' + file);
    const rest = sql.slice(at.index), tag = /\bas (\$[a-z_]*\$)/i.exec(rest), end = rest.indexOf(tag[1], tag.index + tag[0].length);
    out.push('-- ' + fn + ' (' + file + ')', rest.slice(0, end + tag[1].length).replace(/^create function/i, 'create or replace function') + ';'); } }
process.stdout.write(out.concat(plan.last).join('\n') + '\n');
