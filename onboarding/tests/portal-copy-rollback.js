// Builds the rollback test for migration 080 (the nightly portal copy, the portal's side). Run:
//   node onboarding/tests/portal-copy-rollback.js > onboarding/tests/portal-copy-practice.sql
// and execute the output on a local PostgreSQL (tests/portal-copy-standin.sql, then tests/cron-standin.sql) or, once Tim says "ready", as
// the practice run on live. It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const file = fs.readdirSync(path.join(__dirname, '..', 'migrations')).find(f => /_nightly_copy\.sql$/.test(f));
const m = fs.readFileSync(path.join(__dirname, '..', 'migrations', file), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '').replace(/^select cron\./gm, 'perform cron.');
for (const tag of ['$mig$', '$t$']) if (m.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'portal-copy-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => m));
