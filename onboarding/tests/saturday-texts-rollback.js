// Builds the rollback test for migration 130 (the sale texts go once a week): 129, 130 and 130's undo go inside the test's DO block. Run:
//   node onboarding/tests/saturday-texts-rollback.js > onboarding/tests/saturday-texts-practice.sql
// The output is kept in the repository: build it again after any change to 129, 130, its undo or the test. Execute it on the local copy with
// 090 and 095 on it (tests/data-care-build.sh, database dc_tpl, then 090 and 095; with or without 129) or, once Tim says "ready", as the
// practice run on live. It puts 129 on first when it isn't there yet. It raises at the end, so nothing is kept.
const fs = require('fs'), path = require('path'), at = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8');
const mig = f => at('..', 'migrations', f).trim().replace(/^select cron\./gm, 'perform cron.');   // comments too: they are part of the functions' text
const block = s => 'do $mm$ begin\n' + s + '\nend $mm$;';   // a migration's plain "select cron.schedule" becomes a perform, so it needs a block of its own
const cut = s => { const i = s.lastIndexOf('perform cron.schedule'); return i < 0 ? s : s.slice(0, i) + block(s.slice(i)); };
const undo = s => { const i = s.lastIndexOf('perform cron.schedule'), j = s.lastIndexOf('drop function'); return s.slice(0, i) + block(s.slice(i, j).trim()) + '\n' + s.slice(j); };
const parts = { __M129__: at('..', 'migrations', '129_sales_look_back.sql').trim(), __MIGRATION__: cut(mig('130_saturday_texts.sql')), __UNDO__: undo(mig('130_saturday_texts_undo.sql')) };
let out = at('saturday-texts-rollback.sql');
for (const [k, v] of Object.entries(parts)) { for (const tag of ['$mig$', '$und$', '$t$']) if (v.includes(tag)) throw new Error('tag clash ' + tag); out = out.split(k).join(v); }
process.stdout.write(out);
