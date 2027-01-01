// Builds the rollback test for migration 133 (insulation, heating and windows): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/warm-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/warm-local.js does it all) or, once Tim says "ready", as the practice run on live (tests/warm-practice.sql is this output
// kept in the repository: rebuild it after any change to 133 or to warm-rollback.sql). It raises at the end, so nothing is kept.
process.argv = process.argv.slice(0, 2).concat('133_heating_questions.sql', 'warm-rollback.sql');
require('./sign-up-rollback.js');
