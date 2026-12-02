// Builds the rollback test for migration 055 (a house number's letter with or without a space): the read-only check and the whole
// migration go inside the test's DO block. Run:
//   node onboarding/tests/address-letter-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 054, never on live (it raises at the end, so nothing is kept).
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const strip = t => t.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
const mig = strip(fs.readFileSync(path.join(__dirname, '..', 'migrations', '055_address_letter_fold.sql'), 'utf8'));
const check = strip(fs.readFileSync(path.join(__dirname, 'address-letter-check.sql'), 'utf8'));
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag) || check.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'address-letter-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig).replace('__CHECK__', () => check));
