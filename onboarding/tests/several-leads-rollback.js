// Builds the rollback test for migration 061 (Several leads, one contact): the whole migration goes inside the test's DO block, exactly as
// the file has it (comments too, so each stored function body can be compared with the file's by md5). Run:
//   node onboarding/tests/several-leads-rollback.js > <file>.sql
// and execute the output against the local stand-in chain with 059 and 060 applied (tests/leads-standin.sql says how the chain is built;
// then 058, 059, 060), or, for the master builder's practice run, on live with execute_sql as the owner (it raises at the end, so nothing
// is kept, and nothing sends email). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '061_several_leads.sql'), 'utf8');
for (const tag of ['$mig$', '$t$', '$j$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const md5 = s => crypto.createHash('md5').update(s, 'utf8').digest('hex');
// every function the file makes or replaces, and the body between its dollar marks
const bodies = {}; const re = /create or replace function public\.([a-z_]+)\(/gi; let m;
while ((m = re.exec(mig))) {
  const name = m[1].toLowerCase(), asFn = mig.indexOf('AS $function$', m.index), dd = mig.indexOf('$$', m.index);
  let s, e; if (asFn >= 0 && (dd < 0 || asFn < dd)) { s = asFn + 'AS $function$'.length; e = mig.indexOf('$function$', s); } else { s = dd + 2; e = mig.indexOf('$$', s); }
  bodies[name] = mig.slice(s, e);
}
// the seven replaced from their live bodies: without the lines marked 061 they are the live bodies exactly (the test compares with the
// md5 stored before the migration)
const stripped = {}; for (const n of ['agent_lead_create', 'agent_lead_save', 'agent_lead_person', 'agent_lead_touch', 'agent_person_link_resolve', 'agent_contact_save', 'agent_lead_reopen'])
  stripped[n] = md5(bodies[n].split('\n').filter(l => !l.includes('-- 061')).join('\n'));
const B = {}; Object.keys(bodies).forEach(k => { B[k] = md5(bodies[k]); });
if (process.argv[2] === '--md5') { console.log(JSON.stringify({ bodies: B, without061: stripped }, null, 1)); process.exit(0); }
process.stdout.write(fs.readFileSync(path.join(__dirname, 'several-leads-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$')
  .replace('$j$__BODIES__$j$', () => '$j$' + JSON.stringify(B) + '$j$').replace('$j$__STRIPPED__$j$', () => '$j$' + JSON.stringify(stripped) + '$j$'));
