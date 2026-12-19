// Builds the rollback test for migration 069 (the sales report follow-up): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/report-follow-up-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/sales-report-standin.sql's chain, then 068) or, once Tim says "ready", as the
// practice run on live (068 is live there). It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't
// run it.) The live practice run reads tests/report-follow-up-practice.sql, this output kept in the repository: rebuild it after any
// change to 069 or the rollback test (node onboarding/tests/report-follow-up-rollback.js > onboarding/tests/report-follow-up-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '069_report_follow_up.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'report-follow-up-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
