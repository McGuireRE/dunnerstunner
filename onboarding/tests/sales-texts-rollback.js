// Builds the rollback test for migration 071 (the sales report's real names and sold-near-me texts): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/sales-texts-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/sales-report-standin.sql's chain, then 068, 069 and tests/sales-texts-standin.sql)
// or, once Tim says "ready", as the practice run on live (068, 069, pg_cron, pg_net and 052's app_secrets are there). It raises at the
// end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The live practice run reads
// tests/sales-texts-practice.sql, this output kept in the repository: rebuild it after any change to 071 or the rollback test
// (node onboarding/tests/sales-texts-rollback.js > onboarding/tests/sales-texts-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '071_sales_texts.sql'), 'utf8');
// whole-line comments are left out to keep the statement small; a bare "select cron." becomes "perform cron." inside the block (as 056's)
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '').replace(/^select cron\./gm, 'perform cron.');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'sales-texts-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
