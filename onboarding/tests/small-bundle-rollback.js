// Builds the rollback test for migration 112 (small bundle): the migration goes inside the test's DO block. Run:
//   node onboarding/tests/small-bundle-rollback.js > <file>.sql
// and execute the output, inside one transaction, on the local copy tests/small-bundle-build.sh makes (sb_tpl), or, only with Tim's "ready", as the
// practice run on live with execute_sql. It raises at the end, so nothing is kept. With --before the migration is left out, to show what was wrong.
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = process.argv.includes('--before') ? 'select 1' : fs.readFileSync(path.join(__dirname, '..', 'migrations', '112_small_bundle.sql'), 'utf8');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'small-bundle-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
