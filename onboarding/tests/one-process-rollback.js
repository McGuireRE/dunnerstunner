// Builds the rollback test for migration 138 (one short process): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/one-process-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/one-process-local.js does it all) or, once Tim says "ready", as the practice run on live
// (tests/one-process-practice.sql is this output kept in the repository: rebuild it after any change to 138 or to one-process-rollback.sql).
process.argv = process.argv.slice(0, 2).concat('138_one_process.sql', 'one-process-rollback.sql');
require('./quick-listing-rollback.js');
