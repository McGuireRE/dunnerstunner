// Builds the rollback test for migration 116 (Diary entries stay open until Tim seals them): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/seal-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/seal-build.sh makes it) or, once Tim says "ready", as the practice run on live
// (tests/seal-practice.sql is this output kept in the repository: rebuild it after any change to 116 or to seal-rollback.sql). It raises at the
// end, so nothing is kept. The shorthands CHECK, REFUSED and REFUSED_SQL are diary-rollback.js's. (Named .js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), { expand } = require('./diary-rollback.js');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '116_seal_by_hand.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const sql = fs.readFileSync(path.join(__dirname, 'seal-rollback.sql'), 'utf8'), at = sql.indexOf('do $t$');
process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__MIGRATION__', () => mig));
