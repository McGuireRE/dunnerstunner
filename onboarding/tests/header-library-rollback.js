// Builds the rollback test for migration 041 (the header library): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/header-library-rollback.js > <file>.sql
// and execute the output against the local stand-in (tests/appraisal-send-standin.sql says how it is built, then 037, 039 and 040),
// or read-only on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
// whole-line comments are left out of the parts before the replaced functions; the replaced functions keep theirs (the block compares
// their text before and after, and pg_get_functiondef keeps them). Statements run in order inside the block.
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '041_header_library.sql'), 'utf8');
const at = src.indexOf('create or replace function public.appraisal_section_clean(');
const strip = t => t.split('\n').filter(l => !/^\s*--/.test(l)).join('\n');
const mig = (strip(src.slice(0, at)) + '\n' + src.slice(at).split('\n').filter((l, i, a) => !/^-- ═/.test(l)).join('\n')).trim().replace(/;\s*$/, '');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'header-library-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
