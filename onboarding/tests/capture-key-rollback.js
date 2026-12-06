// Builds the rollback test for migration 060 (Works with no signal: the capture key): the whole migration goes inside the test's DO
// block, exactly as the file has it (comments too, so the stored function body can be compared with the file's by md5). Run:
//   node onboarding/tests/capture-key-rollback.js > <file>.sql
// and execute the output against the local stand-in chain with 059 applied (tests/leads-standin.sql says how the chain is built; then
// 058 and 059), or, for the master builder's practice run, on live with execute_sql as the owner (it raises at the end, so nothing is
// kept, and nothing sends email). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '060_capture_key.sql'), 'utf8');
for (const tag of ['$mig$', '$t$', '$b$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
// the body the file gives agent_lead_create (between its $$ marks), for the test to compare with what is stored
const a = mig.indexOf('create or replace function public.agent_lead_create(p jsonb)'); if (a < 0) throw new Error('agent_lead_create is not in the file');
const s = mig.indexOf('$$', a) + 2, e = mig.indexOf('$$;', s), BODY = mig.slice(s, e);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'capture-key-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$')
  .replace('$b$__BODY__$b$', () => '$b$' + BODY + '$b$'));
