// Builds the rollback test for migration 043 (a sent copy looks exactly as sealed: the headings): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/sealed-headings-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to 042),
// or read-only on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '043_sealed_headings.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'sealed-headings-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
