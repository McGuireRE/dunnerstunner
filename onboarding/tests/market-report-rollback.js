// Builds the rollback test for migration 140 (the Dunedin market report): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/market-report-rollback.js > onboarding/tests/market-report-practice.sql
// and execute the output on the local copy (market-report-standin.sql says which), or as the practice run on live once Tim says so. It raises at the end,
// so nothing is kept. Rebuild the practice file after any change to 140 or the test. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '140_market_report.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'market-report-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
