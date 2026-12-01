// Builds the rollback test for migration 053 (the softer standard blurb, look 10, and Your priorities answered with Tim in person): the
// whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/in-person-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 052 (with tests/cron-standin.sql), never on live (it raises at the end, so
// nothing is kept). The two standard blurbs are read from appraisal-core.js, so the page and the database are checked to match word for
// word. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '053_softer_blurb_in_person.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
const cut = (from, to) => { const a = mig.indexOf(from), b = mig.indexOf(to, a + 1); if (a < 0 || b < 0) throw new Error('block not found: ' + from.slice(0, 40)); return mig.slice(a, b); };
const B = cut("  -- 053: the softer standard blurb (Tim, 2 December 2026)", "  -- the figures: each range");
const B2 = cut("    -- 053: what this person answered with Tim in person", "    src := src || (select coalesce(jsonb_agg(jsonb_build_object('kind', 'heard'");
const core = fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8');
const lit = re => { const m = re.exec(core); if (!m) throw new Error('blurb not found'); return m[1].replace(/\\'/g, "'"); };
const OLD = lit(/const CLOSER_BLURB_OLD = '((?:[^'\\]|\\.)*)';/), NEW = lit(/\n    feeBlurb: '((?:[^'\\]|\\.)*)',\n/);
const q = t => t.replace(/'/g, "''");
for (const tag of ['$mig$', '$t$', '$b$', '$b2$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'in-person-rollback.sql'), 'utf8')
  .replace('$mig$__MIGRATION__$mig$', () => mig).replace('__B__', () => B).replace('__B2__', () => B2).split('__OLD__').join(q(OLD)).split('__NEW__').join(q(NEW)));
