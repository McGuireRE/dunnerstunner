// Builds the rollback test for migration 108 (every home's timeline at once, touch points, ties): the whole migration goes inside the test's
// DO block. Run:
//   node onboarding/tests/pipeline-time-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/leads-cards-build.sh makes it, then 099, 101, 103 and 107 on top) or, once Tim says
// "ready", as the practice run on live. It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The
// live practice run reads tests/pipeline-time-practice.sql, this output kept in the repository: rebuild it after any change to 108 or this
// test (node onboarding/tests/pipeline-time-rollback.js > onboarding/tests/pipeline-time-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '108_pipeline_timelines.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write("set local statement_timeout = '20s';\n" + fs.readFileSync(path.join(__dirname, 'pipeline-time-rollback.sql'), 'utf8').replace('__MIGRATION__', () => mig));
