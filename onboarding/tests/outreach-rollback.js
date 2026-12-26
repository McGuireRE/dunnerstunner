// Builds the rollback test for the outreach migration (Prospecting): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/outreach-rollback.js 1 > onboarding/tests/outreach-practice.sql
//   node onboarding/tests/outreach-rollback.js 2 > onboarding/tests/outreach-practice-2.sql
//   node onboarding/tests/outreach-rollback.js 3 > onboarding/tests/outreach-practice-3.sql
//   node onboarding/tests/outreach-rollback.js 4 > onboarding/tests/outreach-practice-4.sql
// (all four, again after any change to either) and execute each, one after the other, on the local stand-in (tests/outreach-db.js makes it) or, once Tim says "ready" and
// 083, 097, 098, the directory, 099 and 101 are live, as the practice run on live. Each puts the whole migration
// on, runs its share of the checks and raises at the end, so nothing is kept: 1 the letters, the ticks and "do not contact", 2 two records
// joined, 3 whose it is, 4 asking again, and marks in People.
// (With the lawyers and agents live has, each takes about twice as long as on an empty copy: every batch filed is held against both lists.)
// The output is the practice run: the two longest tables are sampled, to stay well inside live's 20 seconds. --all runs every line of them, and
// every share in one go, is
// for the stand-in only (outreach-db.js runs that and the four practice files, and says when one is not this output).
// The migration is found by its name, whatever its number. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), DIR = path.join(__dirname, '..', 'migrations');
const files = fs.readdirSync(DIR).filter(f => /^\d{3}_outreach\.sql$/.test(f)); if (files.length !== 1) throw new Error('one outreach migration expected, found ' + files.length);
const mig = fs.readFileSync(path.join(DIR, files[0]), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const all = process.argv.includes('--all'), part = ['2', '3', '4'].includes(process.argv[2]) ? +process.argv[2] : 1, src = fs.readFileSync(path.join(__dirname, 'outreach-rollback.sql'), 'utf8'), cut = src.split(/^  -- @@(?:1|2|end)\n/m), two = (cut[2] || '').split(/^    -- @@[abcd]\n/m); if (cut.length !== 4 || two.length !== 5) throw new Error('the four parts are not marked');
const share = [cut[1], two[0] + two[1] + '  end;\n', two[0] + two[2] + two[3] + '  end;\n', two[0] + two[2] + two[4]];   // (2 to 4 begin with the same helpers)
process.stdout.write((all ? '' : "set local statement_timeout = '20s';\n") + (all ? cut[0] + cut[1] + two.join('') + cut[3] : cut[0] + share[part - 1] + cut[3]).replace('$mig$__MIGRATION__$mig$', () => mig).replace('__MANY__', String(all)));
