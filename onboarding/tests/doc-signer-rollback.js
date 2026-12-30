// Builds the rollback test for migration 123 (Doc signer): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/doc-signer-rollback.js > <file>.sql
// and execute the output on the local stand-in (sl_tpl) or, once Tim says "ready", as the practice run on live (tests/doc-signer-practice.sql is this output kept in the
// repository: rebuild it after any change to 123 or to doc-signer-rollback.sql). It raises at the end, so nothing is kept. The builder is quick-listing-rollback.js.
process.argv = process.argv.slice(0, 2).concat('123_doc_signer.sql', 'doc-signer-rollback.sql');
require('./quick-listing-rollback.js');
