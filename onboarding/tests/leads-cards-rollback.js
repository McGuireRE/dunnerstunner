// Builds the rollback test for migration 080 (Leads and People as picture tiles: sources, signs, tags, interest, a person's picture):
// the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/leads-cards-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/contact-profiles-standin.sql's chain to 072, then tests/timeline-standin.sql, 073,
// tests/timeline2-standin.sql, 074 to 078) or, once Tim says "ready", as the practice run on live. It raises at the end, so nothing is
// kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice run reads tests/leads-cards-practice.sql, this output
// kept in the repository: rebuild it after any change to 080 or the rollback test
// (node onboarding/tests/leads-cards-rollback.js > onboarding/tests/leads-cards-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '080_leads_cards.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'leads-cards-rollback.sql'), 'utf8').replace('__MIGRATION__', () => mig));
