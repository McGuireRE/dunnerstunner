// Builds the rollback test for migration 080 (area reports): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/area-reports-rollback.js > <file>.sql
// and execute the output on the local stand-in, or as the practice run on live once Tim says so. It raises at the end, so nothing is kept.
// (Named .js, not .test.js, so run-all.js doesn't run it.) The practice run reads tests/area-reports-practice.sql, this output kept in the
// repository: rebuild it after any change to 080 or the rollback test (node onboarding/tests/area-reports-rollback.js > onboarding/tests/area-reports-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '080_area_reports.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'area-reports-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
