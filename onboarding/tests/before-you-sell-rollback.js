// Builds the rollback test for migration 047 (Before you sell, and the "as it is" estimate: look 6): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/before-you-sell-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to 046),
// never on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '047_before_you_sell.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
// the block 047 adds to appraisal_section_clean, word for word, so the test can take it out again and compare with 041's
const a = mig.indexOf("    -- 047: Before you sell"), b = mig.indexOf("    else null end;", a);
if (a < 0 || b < 0) throw new Error('047 block not found');
const block = mig.slice(a, b);
for (const tag of ['$mig$', '$t$', '$b1$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'before-you-sell-rollback.sql'), 'utf8')
  .replace('$mig$__MIGRATION__$mig$', () => mig).replace('__B1__', () => block));
