// Builds the rollback test for migration 125 (an area report counts every suburb it names): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/area-joined-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/area-joined-local.js does it all) or, once Tim says "ready", as the practice run on live (tests/area-joined-practice.sql is
// this output kept in the repository: rebuild it after any change to 125 or to area-joined-rollback.sql). It raises at the end, so nothing is kept.
process.argv = process.argv.slice(0, 2).concat('125_area_report_joined.sql', 'area-joined-rollback.sql');
require('./sign-up-rollback.js');
