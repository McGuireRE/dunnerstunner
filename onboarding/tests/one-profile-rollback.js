// Builds the rollback test for migrations 105 and 106 (one profile, and its pictures): both go inside the test's DO block. Run:
//   node onboarding/tests/one-profile-rollback.js > <file>.sql
// and execute the output, inside one transaction, on the local copy tests/one-profile-build.sh makes (op_tpl), or, only with Tim's "ready", as the
// practice run on live with execute_sql. It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const M = path.join(__dirname, '..', 'migrations'), mig = ['105_one_profile.sql', '106_profile_pictures.sql'].map(f => fs.readFileSync(path.join(M, f), 'utf8')).join('\n');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'one-profile-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$'));
