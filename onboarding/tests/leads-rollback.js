// Builds the rollback test for migration 059 (Leads pass 1): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/leads-rollback.js > <file>.sql
// and execute the output against the local stand-in chain (tests/leads-standin.sql says how it is built), or, for the master builder's
// practice run, on live with execute_sql as the owner (it raises at the end, so nothing is kept, and nothing sends email).
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '059_leads.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'leads-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
