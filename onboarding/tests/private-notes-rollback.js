// Builds the rollback test for migration 124 (Tim's private notes, kept apart from the agreement): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/private-notes-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/private-notes-local.js does it all) or, once Tim says "ready", as the practice run on live (tests/private-notes-practice.sql
// is this output kept in the repository: rebuild it after any change to 124 or to private-notes-rollback.sql). It raises at the end, so nothing is kept.
process.argv = process.argv.slice(0, 2).concat('124_private_notes.sql', 'private-notes-rollback.sql');
require('./sign-up-rollback.js');
