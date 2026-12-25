// Builds the rollback test for migration 099 (Leads and People as picture tiles: sources, signs, tags, interest, a person's picture):
// the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/leads-cards-rollback.js > <file>.sql
// and execute the output on the local stand-in lc_tpl, made by tests/leads-cards-build.sh (every job that goes live before 099, in that
// order: 085, 086, 089, 091, 092, 083, 095, 096, 097, 082_photos, 098, 081_directory), or, once Tim says "ready", as the practice run on live.
// 099 goes on last and stops without 083 and 097. It raises at the end, so nothing is kept.
// (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice run reads tests/leads-cards-practice.sql, this output
// kept in the repository: rebuild it after any change to 099 or the rollback test
// (node onboarding/tests/leads-cards-rollback.js > onboarding/tests/leads-cards-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '099_leads_cards.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
const guard = (mig.match(/do \$guard\$[\s\S]*?end \$guard\$;/) || [])[0]; if (!guard) throw new Error('the check that 083 is there was not found');
for (const tag of ['$mig$', '$m2$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write("set local statement_timeout = '20s';\n" + fs.readFileSync(path.join(__dirname, 'leads-cards-rollback.sql'), 'utf8').replace('__MIGRATION__', () => mig).replace('__GUARD__', () => guard));
