// Builds the rollback test for migration 050 (the closing panel and Your priorities: look 8): the whole migration goes inside the test's DO
// block. Run:
//   node onboarding/tests/priorities-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 049 plus tests/priorities-standin.sql, never on live (it raises at the end, so
// nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '050_your_priorities.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
const cut = (from, to) => { const a = mig.indexOf(from), b = mig.indexOf(to, a + 1); if (a < 0 || b < 0) throw new Error('block not found: ' + from.slice(0, 40)); return mig.slice(a, b); };
const B1 = cut("    -- 050: the closing panel: its four words", "    else null end;");
const B2 = cut("  -- 050: the closing panel (Tim, 1 December 2026)", "  -- the figures: each range");
const B4 = cut("  -- 050: the closing panel's words (the four known keys", "  if p ? 'header' then");
for (const tag of ['$mig$', '$t$', '$b1$', '$b2$', '$b4$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'priorities-rollback.sql'), 'utf8')
  .replace('$mig$__MIGRATION__$mig$', () => mig).replace('__B1__', () => B1).replace('__B2__', () => B2).replace('__B4__', () => B4));
