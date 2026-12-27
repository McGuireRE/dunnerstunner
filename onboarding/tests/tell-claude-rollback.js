// Builds the rollback test for migration 111 (Tell Claude): the migration goes inside the test's DO block, and it raises at the end, so nothing is kept.
//   bash onboarding/tests/one-profile-build.sh, then 105 and 106 and 100's is_agent() on that copy (tests/tell-claude-build.sh does all of it), then
//   node onboarding/tests/tell-claude-rollback.js | sudo -u postgres psql -d tc_tpl -v ON_ERROR_STOP=1 -f -
// or, only with Tim's "ready", as the practice run on live. It passes when the error says "ROLLBACK 0 of <n> failed". (Named .js, not .test.js, so
// run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '111_tell_claude.sql'), 'utf8');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'tell-claude-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
