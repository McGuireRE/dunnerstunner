// Builds the rollback test for migration 092 (share, update and withdraw a sent appraisal): the whole migration goes inside the test's DO
// block, word for word. Run:
//   node onboarding/tests/appraisal-sharing-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/appraisal-sharing-chain.sh <database>) or, once Tim says "ready", as the practice run
// on live. It raises at the end with one line, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice
// run reads tests/appraisal-sharing-practice.sql, this output kept in the repository: rebuild it after any change to 092 or the test
// (node onboarding/tests/appraisal-sharing-rollback.js > onboarding/tests/appraisal-sharing-practice.sql).
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '092_appraisal_sharing.sql'), 'utf8').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$', '$p$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'appraisal-sharing-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
