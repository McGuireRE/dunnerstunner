// Prints the SQL that takes migration 096 (removing a file) or 097 (the check for doubles) away again. Nothing here runs it: it is for the
// day it is needed.
//   node onboarding/tests/data-care-2-undo.js 096 > <file>.sql      (or 097; undo 097 before 096)
// Every function the migration replaced goes back to the body in the file that defined it last (checked against live by md5 before the
// migration was written); what it added is dropped. Files in Removed stay there and come back as before.
// Putting 097 back later is not the end of it once 082, 098 or 099 is live: DATA-CARE-PLAN.md, "Migration 097", says what goes on after it.
// Proved by tests/data-care-2-undo-check.js on the local copy. (Not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), M = path.join(__dirname, '..', 'migrations');
const PLAN = {
  '096': { first: ['drop policy if exists pd_agent_not_removed on public.property_documents;'],
    from: { '058': ['property_remove_block', 'agent_property_removable', 'agent_property_shelve'] },
    last: ['drop function if exists public.agent_property_remove(uuid, text);', 'drop function if exists public.property_goes_with(uuid);', 'drop function if exists public.buyer_plan_there(uuid);', 'drop function if exists public.property_doc_block(uuid);', 'drop function if exists public.shelf_day(timestamptz);'] },
  // Pairs told apart and what a joined goal holds are Tim's: the table and the column go only when they are empty. A goal closed as joined reads
  // "other", its note still saying it was joined. A photo that moved with a home sits in the folder it was filed in, which 063's guard would
  // refuse to let him caption or share, so once a home with photos has been joined 097's guard stays (it is as strict about everything else).
  // A person, home or goal already joined stays joined: what moved is on the one that went (crm_contacts.custom, record_shelf.kept, leads.joined).
  '097': { first: ["update public.leads set closed_reason = 'other' where closed_reason = 'joined';", 'alter table public.leads drop constraint leads_closed_reason_check;',
      "alter table public.leads add constraint leads_closed_reason_check check (closed_reason = any (array['sold_other', 'not_selling', 'no_reply', 'other']));"],
    from: { '063': ['lead_person_join', 'log_property_document'], '061': ['agent_lead_reopen'], '096': ['agent_property_shelve'] },
    maybe: { file: '063', fn: 'guard_property_document', unless: "select 1 from public.property_documents d where d.bucket = 'property-files' and d.property_id is not null and d.path not like 'properties/' || d.property_id::text || '/%'", then: 'drop function if exists public.home_joined_to(uuid);' },
    last: ['agent_person_double_join(uuid, uuid, text)', 'agent_home_double_join(uuid, uuid, text)', 'agent_goal_double_join(uuid, uuid, text)', 'agent_doubles()', 'agent_double_get(text, uuid, uuid)', 'agent_double_tell(text, uuid, uuid, boolean)',
      'double_ready(text, uuid, uuid, text)', 'double_take(text, uuid, uuid)', 'double_plan(text, uuid, uuid)', 'double_side(text, uuid)', 'double_live(text, uuid)', 'double_names(text, uuid, uuid)', 'doubles_pairs()', 'double_moving(text, uuid)', 'double_mark(text, uuid)',
      'double_strangers(text, uuid)', 'double_table(text)', 'double_known(text)', 'double_n(bigint, text, text)', 'person_join_rest(uuid, uuid, uuid)', 'person_join_words(uuid, uuid)', 'person_formal(uuid)', 'person_shown(uuid)', 'want_words(public.crm_profiles)',
      'home_person_there(uuid, uuid, boolean)', 'home_appointment_off(uuid, uuid)', 'home_block_short(uuid)', 'home_holds(uuid, text)'].map(f => 'drop function if exists public.' + f + ';').concat([
      'do $u$ begin if not exists (select 1 from public.doubles_told_apart) then drop table public.doubles_told_apart; end if; if not exists (select 1 from public.leads where joined is not null) then alter table public.leads drop column joined; end if; end $u$;']) },
};
const plan = PLAN[process.argv[2]]; if (!plan) { console.error('Which one: ' + Object.keys(PLAN).join(' or ') + '?'); process.exit(1); }
const out = ["set local statement_timeout = '20s';", '-- ' + process.argv[2] + ' undone', ...plan.first];
const body = (n, fn) => { const file = fs.readdirSync(M).find(f => f.startsWith(n + '_')), sql = fs.readFileSync(path.join(M, file), 'utf8');
  const at = [...sql.matchAll(new RegExp('^create (or replace )?function public\\.' + fn + '\\(', 'gim'))].pop(); if (!at) throw new Error(fn + ' is not in ' + file);
  const rest = sql.slice(at.index), tag = /\bas (\$[a-z_]*\$)/i.exec(rest), end = rest.indexOf(tag[1], tag.index + tag[0].length);
  return ['-- ' + fn + ' (' + file + ')', rest.slice(0, end + tag[1].length).replace(/^create function/i, 'create or replace function') + ';']; };
for (const [n, fns] of Object.entries(plan.from)) for (const fn of fns) out.push(...body(n, fn));
if (plan.maybe) { const y = plan.maybe, [note, sql] = body(y.file, y.fn); out.push(note, 'do $u$ begin if exists (' + y.unless + ') then return; end if;', 'execute $b$' + sql + '$b$;', y.then, 'end $u$;'); }
process.stdout.write(out.concat(plan.last).join('\n') + '\n');
