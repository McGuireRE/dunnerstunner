// Builds the rollback test for migration 046 (the wording about the seller: look 5): the whole migration goes inside the test's DO
// block. Run:
//   node onboarding/tests/wording-look-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to 045),
// never on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '046_wording_look.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
// the two blocks 046 adds to 045's function, word for word, so the test can take them out again and compare with 045
const blocks = mig.split('\n  -- 046: ').slice(1).map(b => '  -- 046: ' + b.slice(0, b.indexOf('\n  end if;\n') + '\n  end if;\n'.length));
if (blocks.length !== 2) throw new Error('expected two 046 blocks, found ' + blocks.length);
for (const tag of ['$mig$', '$t$', '$b1$', '$b2$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'wording-look-rollback.sql'), 'utf8')
  .replace('$mig$__MIGRATION__$mig$', () => mig).replace('__B1__', () => blocks[0]).replace('__B2__', () => blocks[1]));
