// Builds the rollback test for migration 082 (photos on the appraisal): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/photos-rollback.js > onboarding/tests/photos-practice.sql
// and execute the output on the local stand-in (tests/photos-standin.sql) or, once Tim says "ready", as the practice run on live. It
// raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '082_photos.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'photos-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
