// Builds the rollback test for migration 126 (what is signed is what the agreement says): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/signing-check-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/signing-check-local.js does it all) or, once Tim says "ready", as the practice run on live (tests/signing-check-practice.sql
// is this output kept in the repository: rebuild it after any change to 126 or to signing-check-rollback.sql). It raises at the end, so nothing is kept.
process.argv = process.argv.slice(0, 2).concat('126_signing_check.sql', 'signing-check-rollback.sql');
require('./sign-up-rollback.js');
