// Builds the rollback test for migration 141 (new listings and the doors round them): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/listings-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/listings-local.js does it all) or, once Tim says "ready", as the practice run on live
// (tests/listings-practice.sql is this output kept in the repository: rebuild it after any change to 141 or to listings-rollback.sql).
process.argv = process.argv.slice(0, 2).concat('141_listings.sql', 'listings-rollback.sql');
// the ways a door is written are one list, which the page's reader is held to as well (listings-doors-core.test.js)
const w = process.stdout.write.bind(process.stdout); process.stdout.write = s => w(s.replace('__SPELLINGS__', () => JSON.stringify(require('./door-spellings.json'))));
require('./quick-listing-rollback.js');
