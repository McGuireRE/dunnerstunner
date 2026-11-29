// Builds the rollback test for migration 039 (everything that sold in the past year, and suburbs joined as one suburb): the whole
// migration goes inside the test's DO block. Run:
//   node onboarding/tests/appraisal-suburb-year-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037), or read-only on
// live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
// whole-line comments are left out to keep the statement small; nothing else changes. Statements run in order inside the block.
// The function's own comment lines are kept as they are: the block compares its text before and after, and pg_get_functiondef keeps them.
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '039_appraisal_suburb_year.sql'), 'utf8');
const at = src.indexOf('create or replace function public.appraisal_snapshot_build(');
const strip = t => t.split('\n').filter(l => !/^\s*--/.test(l)).join('\n');
const mig = (strip(src.slice(0, at)) + '\n' + src.slice(at)).trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'appraisal-suburb-year-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
