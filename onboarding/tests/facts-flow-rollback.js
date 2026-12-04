// Builds the rollback test for migration 057 (Facts flow, part A): the whole migration goes inside the test's DO block. Run:
// node onboarding/tests/facts-flow-rollback.js > <file>.sql and execute the output against the live project (it raises at the end, so
// nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '057_facts_flow.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'facts-flow-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
