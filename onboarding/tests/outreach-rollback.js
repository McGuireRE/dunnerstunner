// Builds the rollback test for the outreach migration (Prospecting): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/outreach-rollback.js 1 > onboarding/tests/outreach-practice.sql
//   node onboarding/tests/outreach-rollback.js 2 > onboarding/tests/outreach-practice-2.sql
// (both, again after any change to either) and execute each, one after the other, on the local stand-in (tests/outreach-db.js makes it) or, once Tim says "ready" and
// 083, 097, 098, the directory, 099 and 101 are live, as the practice run on live. Each puts the whole migration
// on, runs its half of the checks and raises at the end, so nothing is kept: 1 the letters, the ticks and "do not contact", 2 everything about whose it is and joining.
// The output is the practice run: the two longest tables are sampled, to stay well inside live's 20 seconds. --all runs every line of them, and
// both halves in one go, is
// for the stand-in only (outreach-db.js runs that and the two practice files, and says when either is not this output).
// The migration is found by its name, whatever its number. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), DIR = path.join(__dirname, '..', 'migrations');
const files = fs.readdirSync(DIR).filter(f => /^\d{3}_outreach\.sql$/.test(f)); if (files.length !== 1) throw new Error('one outreach migration expected, found ' + files.length);
const mig = fs.readFileSync(path.join(DIR, files[0]), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const all = process.argv.includes('--all'), half = process.argv[2] === '2' ? 2 : 1, src = fs.readFileSync(path.join(__dirname, 'outreach-rollback.sql'), 'utf8'), cut = src.split(/^  -- @@(?:1|2|end)\n/m); if (cut.length !== 4) throw new Error('the two halves are not marked');
process.stdout.write((all ? '' : "set local statement_timeout = '20s';\n") + (all ? cut.join('') : cut[0] + cut[half] + cut[3]).replace('$mig$__MIGRATION__$mig$', () => mig).replace('__MANY__', String(all)));
