// Builds the rollback test for migration 045 (the price evidence as a scatter: look 4): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/scatter-look-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to 044),
// never on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '045_scatter_look.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'scatter-look-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
