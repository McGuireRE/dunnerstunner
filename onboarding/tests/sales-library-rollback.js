// Builds the rollback test for migration 054 (SL1, the Sales library): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/sales-library-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 053 (tests/sales-library-rollback.sql says how it is built), never on live
// (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '054_sales_library.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '').replace(/^select cron\./gm, 'perform cron.');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
// the migration's own DO block and cron command use $fill$ and $cron$; inside the test's block they run as plain statements
process.stdout.write(fs.readFileSync(path.join(__dirname, 'sales-library-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
