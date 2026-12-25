// Builds the rollback test for the outreach migration (Prospecting): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/outreach-rollback.js > onboarding/tests/outreach-practice.sql
// (again after any change to either) and execute the output on the local stand-in (tests/outreach-db.js makes it) or, once Tim says "ready" and
// 083, 097, 098, the directory and 099 are live, as the practice run on live. It raises at the end, so nothing is kept.
// The output is the practice run: the two longest tables are sampled, to stay well inside live's 20 seconds. --all runs every line of them, and
// is for the stand-in only (outreach-db.js runs both, and says when outreach-practice.sql is not this output).
// The migration is found by its name, whatever its number. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), DIR = path.join(__dirname, '..', 'migrations');
const files = fs.readdirSync(DIR).filter(f => /^\d{3}_outreach\.sql$/.test(f)); if (files.length !== 1) throw new Error('one outreach migration expected, found ' + files.length);
const mig = fs.readFileSync(path.join(DIR, files[0]), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write("set local statement_timeout = '20s';\n".slice(process.argv.includes('--all') ? 99 : 0) + fs.readFileSync(path.join(__dirname, 'outreach-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig).replace('__MANY__', String(process.argv.includes('--all'))));
