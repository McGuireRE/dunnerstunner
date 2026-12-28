// Builds the rollback test for migration 115 (Professionals): the migration goes inside the test's DO block, and it raises at the end, so nothing is kept.
//   bash onboarding/tests/professionals-build.sh       (makes pro_tpl, the local copy it runs on)
//   node onboarding/tests/professionals-rollback.js | sudo -u postgres psql -d pro_tpl -v ON_ERROR_STOP=1 -f -
// or, only with Tim's "ready", as the practice run on live. It passes when the error says "ROLLBACK 0 of <n> failed". (Named .js, not .test.js, so
// run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), DIR = path.join(__dirname, '..', 'migrations');
const files = fs.readdirSync(DIR).filter(f => /^\d{3}_professionals\.sql$/.test(f)); if (files.length !== 1) throw new Error('one professionals migration expected, found ' + files.length);
const mig = fs.readFileSync(path.join(DIR, files[0]), 'utf8');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'professionals-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
