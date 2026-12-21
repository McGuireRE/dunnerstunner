// Builds the rollback test for migration 072 (Contact profiles: every contact fully editable, every change kept with Undo): the whole
// migration goes inside the test's DO block. Run:
//   node onboarding/tests/contact-profiles-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/sales-texts-standin.sql's chain to 071, then tests/contact-profiles-standin.sql)
// or, once Tim says "ready", as the practice run on live. It raises at the end, so nothing is kept. (Named .js, not .test.js, so
// run-all.js doesn't run it.) The live practice run reads tests/contact-profiles-practice.sql, this output kept in the repository:
// rebuild it after any change to 072 or the rollback test
// (node onboarding/tests/contact-profiles-rollback.js > onboarding/tests/contact-profiles-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '072_contact_profiles.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'contact-profiles-rollback.sql'), 'utf8').replace('__MIGRATION__', () => mig));
