// Builds the rollback test for migration 107 (the pipeline on a map, suburbs, What's nearby, LockedOn): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/pipeline-map-rollback.js 1 > onboarding/tests/pipeline-map-practice.sql
//   node onboarding/tests/pipeline-map-rollback.js 2 > onboarding/tests/pipeline-map-practice-2.sql
//   node onboarding/tests/pipeline-map-rollback.js 3 > onboarding/tests/pipeline-map-practice-3.sql
//   node onboarding/tests/pipeline-map-rollback.js 4 > onboarding/tests/pipeline-map-practice-4.sql
// (all four, again after any change to 107 or to this test) and execute each, one after the other, on the local stand-in or, once Tim says "ready"
// and 099, 101 and 103 are live, as the practice run on live. Each puts the whole migration on, checks that nothing already there changed, runs its
// share of the checks and raises at the end, so nothing is kept: 1 the map, the pipeline, the import, the feed and the first three reviews, 2 the
// fourth review (nobody marked without Tim being told, and joins) and what the random sequences found, 3 the fifth review (one rule for every mark), 4 one
// row for more than one person, and somebody named, archived or saved after the mark was held.
// --all runs every piece in one go, for the stand-in only. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '107_pipeline_map.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const all = process.argv.includes('--all'), part = ['2', '3', '4'].includes(process.argv[2]) ? +process.argv[2] : 1;
const cut = fs.readFileSync(path.join(__dirname, 'pipeline-map-rollback.sql'), 'utf8').split(/^  -- @@(?:[1-4]|end)\n/m); if (cut.length !== 6) throw new Error('the four pieces are not marked');
process.stdout.write((all ? '' : "set local statement_timeout = '20s';\n") + (cut[0] + (all ? cut.slice(1, 5).join('') : cut[part]) + cut[5]).replace('__MIGRATION__', () => mig));
