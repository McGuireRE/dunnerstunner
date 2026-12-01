// Builds the rollback test for migration 052 (the five-minute cron job for document-open emails): the whole migration goes inside the
// test's DO block. Run:
//   node onboarding/tests/doc-sweep-cron-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 051 plus tests/cron-standin.sql, never on live (it raises at the end, so
// nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '052_doc_sweep_cron.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '')
  // a DO block can't run a bare select: the two cron calls become perform
  .replace(/^select cron\./gm, 'perform cron.');
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'doc-sweep-cron-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => mig));
