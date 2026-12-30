// Runs the rollback test for migration 122 on a LOCAL PostgreSQL stand-in: a copy of sl_tpl (or QR_TEMPLATE), the two functions it lacks (quick-listing-standin.sql), then
// tests/quick-listing-rollback.js's own output, which raises at its end. Run: node onboarding/tests/quick-listing-local.js
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'quicklocal_' + process.pid, U = ['-u', 'postgres'], sh = (c, input) => execFileSync('sudo', [...U, ...c], { cwd: '/tmp', input, encoding: 'utf8', maxBuffer: 1 << 26, stdio: ['pipe', 'pipe', 'pipe'] });
sh(['createdb', '-T', process.env.QR_TEMPLATE || 'sl_tpl', DB]); let said = 'nothing was said';
try { sh(['psql', '-d', DB, '-q', '-v', 'ON_ERROR_STOP=1', '-f', '-'], fs.readFileSync(path.join(__dirname, 'quick-listing-standin.sql'), 'utf8'));
  sh(['psql', '-d', DB, '-q', '-v', 'ON_ERROR_STOP=1', '-f', '-'], execFileSync('node', [path.join(__dirname, 'quick-listing-rollback.js')], { encoding: 'utf8', maxBuffer: 1 << 26 })); }
catch (e) { said = String(e.stderr || e.message).slice(0, 4000); } finally { sh(['dropdb', '--force', DB]); }
console.log(said.split('CONTEXT')[0].trim()); if (!/ROLLBACK \d+ checks right\. WRONG: none/.test(said)) { console.error('FAILED'); process.exit(1); } console.log('PASS');
