// Builds the rollback test for migration 091 (how a comparable was advertised): the whole migration goes inside the test's DO block, word
// for word (comments kept, so each function body is exactly the one applied). Run:
//   node onboarding/tests/comparable-adverts-rollback.js > <file>.sql
// and execute the output on the local stand-in chain to 074 (033 to 056, 062, 064 to 067, 070, 074; tests/for-sale-homes-rollback.sql
// says how the chain to 064 is built) or, once Tim says "ready" and 090 is on, as the practice run on live. It raises at the end with one
// line, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice run reads
// tests/comparable-adverts-practice.sql, this output kept in the repository: rebuild it after any change to 091 or the rollback test
// (node onboarding/tests/comparable-adverts-rollback.js > onboarding/tests/comparable-adverts-practice.sql).
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '091_comparable_adverts.sql'), 'utf8').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'comparable-adverts-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
