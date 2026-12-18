// Builds the rollback test for migration 068 (the Dunedin Sales Report): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/sales-report-rollback.js > <file>.sql
// and execute the output (tests/sales-report-rollback.sql says where: the local stand-in, tests/sales-report-standin.sql, or the practice
// run on live once Tim says so). It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
// The live practice run reads tests/sales-report-practice.sql, this output kept in the repository: rebuild it after any change to 068
// or the rollback test (node onboarding/tests/sales-report-rollback.js > onboarding/tests/sales-report-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '068_sales_report.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'sales-report-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
