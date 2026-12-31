// Builds the rollback test for migration 129: the migration and its undo go inside the test's DO block. Run:
//   node onboarding/tests/sales-look-back-rollback.js > onboarding/tests/sales-look-back-practice.sql
// The output is kept in the repository: build it again after any change to 129, its undo or the test. Execute it on the local copy with 095 on it
// (tests/data-care-build.sh, database dc_tpl, then 095) or, once Tim says "ready", as the practice run on live. It raises at the end, so nothing is kept.
const fs = require('fs'), path = require('path'), at = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8');
const mig = f => at('..', 'migrations', f).trim();   // its comments too: they are part of the functions' text, which the undo checks
const parts = { __MIGRATION__: mig('129_sales_look_back.sql'), __UNDO__: mig('129_sales_look_back_undo.sql') };
let out = at('sales-look-back-rollback.sql');
for (const [k, v] of Object.entries(parts)) { for (const tag of ['$mig$', '$und$', '$t$']) if (v.includes(tag)) throw new Error('tag clash ' + tag); out = out.split(k).join(v); }
process.stdout.write(out);
