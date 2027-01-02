// Builds the rollback test for migration 139 (the shorter list, every question his to change): the migration and its undo go inside the test's DO block. Run:
//   node onboarding/tests/short-rollback.js > onboarding/tests/short-practice.sql
// and execute the output on a local copy (tests/asks-short-local.js does) or, once Tim says "ready", as the practice run on live (138 must be on first). It raises at the end, so nothing is kept.
const fs = require('fs'), path = require('path'), { M, expand } = require('./asks-rollback.js');
const sql = fs.readFileSync(path.join(__dirname, 'short-rollback.sql'), 'utf8'), at = sql.indexOf('do $t$');
process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__MIGRATION__', () => M('139_shorter_questions.sql')).replace(/__UNDO__/g, () => `execute $u139$${M('139_shorter_questions_undo.sql')}$u139$;`));
