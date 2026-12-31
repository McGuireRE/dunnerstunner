// Writes page-endings-practice.sql: page-endings-rollback.sql with migration 127 and its undo put in. Run: node onboarding/tests/page-endings-rollback.js
const fs = require('fs'), path = require('path'), at = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8');
const sql = at('page-endings-rollback.sql').split('/*MIGRATION*/').join(at('..', 'migrations', '127_page_endings.sql')).split('/*UNDO*/').join(at('..', 'migrations', '127_page_endings_undo.sql'));
fs.writeFileSync(path.join(__dirname, 'page-endings-practice.sql'), sql); process.stdout.write(sql);
