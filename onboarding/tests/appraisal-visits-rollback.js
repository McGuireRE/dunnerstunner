// Builds the rollback test for migration 070 (every visit to a sent appraisal recorded): the whole migration goes inside the test's DO
// block, word for word (comments kept, so the function body is exactly the one applied). Run:
//   node onboarding/tests/appraisal-visits-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/appraisal-send-standin.sql's chain, then 037) or, once Tim says "ready", as the
// practice run on live (037 is live there). It raises at the end with one line, so nothing is kept. (Named .js, not .test.js, so
// run-all.js doesn't run it.) The live practice run reads tests/appraisal-visits-practice.sql, this output kept in the repository:
// rebuild it after any change to 070 or the rollback test
// (node onboarding/tests/appraisal-visits-rollback.js > onboarding/tests/appraisal-visits-practice.sql).
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '070_appraisal_visits.sql'), 'utf8').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'appraisal-visits-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
