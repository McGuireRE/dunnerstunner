// Writes marketing-list-practice.sql: marketing-list-rollback.sql with migration 132 and its undo put in. Run: node onboarding/tests/marketing-list-rollback.js
const fs = require('fs'), path = require('path'), at = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8');
const sql = at('marketing-list-rollback.sql').split('/*MIGRATION*/').join(at('..', 'migrations', '132_marketing_list.sql')).split('/*UNDO*/').join(at('..', 'migrations', '132_marketing_list_undo.sql'));
fs.writeFileSync(path.join(__dirname, 'marketing-list-practice.sql'), sql);
