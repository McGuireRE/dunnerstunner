// Builds the rollback test for migration 074 (an appraisal valid until the date Tim sets): the whole migration goes inside the test's DO
// block, word for word (comments kept, so each function body is exactly the one applied). Run:
//   node onboarding/tests/appraisal-validity-rollback.js > <file>.sql
// and execute the output on the local stand-in chain to 070 (tests/for-sale-homes-rollback.sql says how the chain to 064 is built; then
// 065, 066 and 070) or, once Tim says "ready", as the practice run on live. It raises at the end with one line, so nothing is kept.
// (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice run reads tests/appraisal-validity-practice.sql, this output
// kept in the repository: rebuild it after any change to 074 or the rollback test
// (node onboarding/tests/appraisal-validity-rollback.js > onboarding/tests/appraisal-validity-practice.sql).
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '074_appraisal_validity.sql'), 'utf8').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'appraisal-validity-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
