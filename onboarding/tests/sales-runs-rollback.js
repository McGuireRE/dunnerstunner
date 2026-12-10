// Builds the rollback test for migration 062 (SL2, the Sales library update run): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/sales-runs-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 055 (tests/sales-runs-rollback.sql says how it is built), never on live
// (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '062_sales_runs.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'sales-runs-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
