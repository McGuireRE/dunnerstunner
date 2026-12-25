// Builds the rollback test for migration 089 (pale dots for every suburb sale: look 13; the number is provisional): the whole migration
// goes inside the test's DO block, word for word. Run:
//   node onboarding/tests/pale-dots-rollback.js > <file>.sql
// and execute the output on the local stand-in chain to 074 (tests/for-sale-homes-rollback.sql says how the chain to 064 is built; then
// 065, 066, 070 and 074) or, once Tim says "ready", as the practice run on live. It raises at the end with one line, so nothing is kept.
// (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice run reads tests/pale-dots-practice.sql, this output kept in
// the repository: rebuild it after any change to the migration or the rollback test
// (node onboarding/tests/pale-dots-rollback.js > onboarding/tests/pale-dots-practice.sql).
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '089_pale_dots.sql'), 'utf8').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'pale-dots-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig + ';'));
