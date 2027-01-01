// Builds the rollback test for migration 134 (each question required, or can be skipped): the migration and its undo go inside the test's DO block. Run:
//   node onboarding/tests/required-rollback.js > onboarding/tests/required-practice.sql
// and execute the output on a local copy (tests/asks-local.js does) or, once Tim says "ready", as the practice run on live. It raises at the end, so nothing is kept.
const fs = require('fs'), path = require('path'), { M, expand } = require('./asks-rollback.js');
const sql = fs.readFileSync(path.join(__dirname, 'required-rollback.sql'), 'utf8'), at = sql.indexOf('do $t$');
process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__MIGRATION__', () => M('134_required_questions.sql')).replace('__UNDO__', () => `execute $u128$${M('134_required_questions_undo.sql')}$u128$;`));
