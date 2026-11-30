// Builds the rollback test for migration 042 (living areas on the comparables): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/living-areas-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037, 039, 040 and
// 041), or read-only on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
// whole-line comments are left out of the parts before the replaced functions; the replaced functions keep theirs (the block compares
// their text before and after, and pg_get_functiondef keeps them). Statements run in order inside the block.
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '042_living_areas.sql'), 'utf8');
const at = src.indexOf('create or replace function public.agent_comps_import(');
const strip = t => t.split('\n').filter(l => !/^\s*--/.test(l)).join('\n');
const mig = (strip(src.slice(0, at)) + '\n' + src.slice(at).split('\n').filter(l => !/^-- ═/.test(l)).join('\n')).trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'living-areas-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
