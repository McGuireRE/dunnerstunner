// Builds the rollback test for migration 101 (the pipeline on a map, suburbs, What's nearby, LockedOn): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/pipeline-map-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/leads-cards-rollback.js says how it is built, then 083 and 081 on top, in that order) or, once Tim says "ready",
// as the practice run on live. It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The live
// practice run reads tests/pipeline-map-practice.sql, this output kept in the repository: rebuild it after any change to 101 or this test
// (node onboarding/tests/pipeline-map-rollback.js > onboarding/tests/pipeline-map-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '101_pipeline_map.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'pipeline-map-rollback.sql'), 'utf8').replace('__MIGRATION__', () => mig));
