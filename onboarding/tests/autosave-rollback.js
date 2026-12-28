// Builds the rollback test for migration 113 (saving as you type): the migration goes inside the test's DO block, and it raises at the end, so nothing is
// kept.   bash onboarding/tests/tell-claude-build.sh, then 111 on a copy of tc_tpl (tests/autosave-build.sh does both), then
//   node onboarding/tests/autosave-rollback.js | sudo -u postgres psql -d as_tpl -v ON_ERROR_STOP=1 -f -
// or, only with Tim's "ready", as the practice run on live. It passes when the error says "ROLLBACK 0 of <n> failed". (Named .js, not .test.js, so
// run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), M = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', n), 'utf8');
const mig = M('113_autosave.sql'), undo = M('113_autosave_undo.sql');
for (const tag of ['$mig$', '$und$', '$t$', '$q$']) if ((mig + undo).includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'autosave-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$').replace('$und$__UNDO__$und$', () => '$und$' + undo + '$und$'));
