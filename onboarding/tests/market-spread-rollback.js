// Builds the rollback test for migration 064 (the market band): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/market-spread-rollback.js > <file>.sql
// and execute the output (tests/market-spread-rollback.sql says where: the local stand-in chain, or the owner's practice run on live).
// It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '064_market_spread.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'market-spread-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
