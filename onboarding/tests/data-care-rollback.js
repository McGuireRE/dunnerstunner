// Builds the rollback test for migration 095 (data care, bundle A): the whole migration goes inside the test's DO block, word for word
// (comments kept, so each function body is exactly the one applied). Run:
//   node onboarding/tests/data-care-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/data-care-build.sh makes it) or, once Tim says "ready", as the practice run on
// live. It raises at the end with one line, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
// The practice run reads tests/data-care-practice.sql, this output kept in the repository: rebuild it after any change to 095 or the
// rollback test (node onboarding/tests/data-care-rollback.js > onboarding/tests/data-care-practice.sql).
//   --applied   the same checks with 095 already there (only its tidy-up of the spellings is run again, on the test's own rows)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '095_data_care.sql'), 'utf8').trim();
const mig = (process.argv.includes('--applied') ? src.slice(src.indexOf('do $tidy$'), src.indexOf('end $tidy$;') + 11) : src).replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write("set local statement_timeout = '20s';\n" + fs.readFileSync(path.join(__dirname, 'data-care-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
