// Builds the rollback test for migration 065 (homes for sale now, look 11): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/for-sale-homes-rollback.js > <file>.sql
// and execute the output (tests/for-sale-homes-rollback.sql says where: the local stand-in chain to 064, or the practice run on live once
// Tim says so). It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '065_for_sale_homes.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'for-sale-homes-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
