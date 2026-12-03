// Builds the rollback test for migration 056 (the DwellHub connection): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/dwellhub-rollback.js > <file>.sql
// and execute the output read-only on live (it raises at the end, so nothing is kept, and no call leaves the database).
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '056_dwellhub_connection.sql'), 'utf8');
// whole-line comments are left out to keep the statement small; a bare "select cron." becomes "perform cron." inside the block
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '').replace(/^select cron\./gm, 'perform cron.');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'dwellhub-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
