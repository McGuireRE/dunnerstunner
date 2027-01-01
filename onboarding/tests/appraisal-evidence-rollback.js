// Builds the rollback test for migration 135 (the written appraisal in the agreement): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/appraisal-evidence-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/appraisal-evidence-local.js does it all) or, once Tim says "ready", as the practice run on live
// (tests/appraisal-evidence-practice.sql is this output kept in the repository: rebuild it after any change to 135 or to appraisal-evidence-rollback.sql).
process.argv = process.argv.slice(0, 2).concat('135_appraisal_evidence.sql', 'appraisal-evidence-rollback.sql');
require('./sign-up-rollback.js');
