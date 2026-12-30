// Whole signings through the real database functions with 123 in place (tests/doc-signer-run.sql), on a LOCAL PostgreSQL stand-in only (never the live project):
//   1 a sale agreement on a home that isn't listed, both sides, one counteroffer, to the lock   2 any other document, two sides and a change   3 one signer   4 the refusals.
// It makes a copy of the template that holds the real functions (sl_tpl, or DR_TEMPLATE), puts 123 on it, runs the file and drops the copy.
// Run: node onboarding/tests/doc-signer-run.js        (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'docrun_' + process.pid, U = ['-u', 'postgres'], sh = (c, input) => execFileSync('sudo', [...U, ...c], { cwd: '/tmp', input, encoding: 'utf8', maxBuffer: 1 << 26 });
sh(['createdb', '-T', process.env.DR_TEMPLATE || 'sl_tpl', DB]);
let out = '', bad = '';
try {
  sh(['psql', '-d', DB, '-q', '-1', '-v', 'ON_ERROR_STOP=1', '-f', '-'], fs.readFileSync(path.join(__dirname, '..', 'migrations', '123_doc_signer.sql'), 'utf8'));
  out = sh(['psql', '-d', DB, '-q', '-f', '-'], fs.readFileSync(path.join(__dirname, 'doc-signer-run.sql'), 'utf8')).split('\n').map(l => l.trim()).filter(Boolean).join('\n');
} catch (e) { bad = String(e.stderr || e.message).slice(0, 3000); }
finally { if (!process.env.DR_KEEP) sh(['dropdb', '--force', DB]); else console.log('kept ' + DB); }
console.log(out); const m = /checks (\d+) of (\d+)/.exec(out);
if (bad || !m || m[1] !== m[2] || /WRONG/.test(out)) { console.error('FAILED\n' + bad); process.exit(1); } console.log('PASS');
