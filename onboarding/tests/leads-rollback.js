// Builds the rollback test for migration 059 (Leads pass 1): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/leads-rollback.js > <file>.sql
// and execute the output against the local stand-in chain (tests/leads-standin.sql says how it is built), or, for the master builder's
// practice run, on live with execute_sql as the owner (it raises at the end, so nothing is kept, and nothing sends email).
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '059_leads.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
// the bodies the file gives the two existing functions it tightens (comment lines left out), for the test to compare with what is stored
const full = fs.readFileSync(path.join(__dirname, '..', 'migrations', '059_leads.sql'), 'utf8');
const body = name => { const a = full.indexOf('CREATE OR REPLACE FUNCTION public.' + name + '('); if (a < 0) throw new Error('not in the file: ' + name);
  const s = full.indexOf('AS $function$', a) + 'AS $function$'.length, e = full.indexOf('$function$', s); return full.slice(s, e).replace(/\n[ ]*--[^\n]*/g, ''); };
const QM = body('qa_mine'), RS = body('agent_person_link_resolve');
for (const t of [QM, RS]) if (t.includes('$b$')) throw new Error('tag clash $b$');
process.stdout.write(fs.readFileSync(path.join(__dirname, 'leads-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$')
  .replace('$b$__QA_MINE__$b$', () => '$b$' + QM + '$b$').replace('$b$__RESOLVE__$b$', () => '$b$' + RS + '$b$'));
