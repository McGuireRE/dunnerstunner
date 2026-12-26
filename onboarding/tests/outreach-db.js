// The LOCAL PostgreSQL stand-in for the outreach tests (Prospecting), never the live project: makes a scratch database with everything that is
// live before the outreach migration, in live's order: the copy tests/leads-cards-build.sh makes (the chain to 079, 085 to 092, 083, 095 to
// 097, 082, 098 and the directory), then 099 and 101. Used by outreach-rollback, outreach-race.js and outreach-parity.js. On its own:
//   node onboarding/tests/outreach-db.js            runs the rollback test in a scratch database, then the four practice files, and prints their answers
//   node onboarding/tests/outreach-db.js 097        puts outreach on, then runs the check for doubles' own tests (doubles-rollback.sql) on top of it
//   node onboarding/tests/outreach-db.js 101        the same with Contact chips' own tests (contact-chips-rollback.sql)
// The copy takes about 20 seconds to make, each time. To make it once for several runs: LC_PREFIX=or_ bash onboarding/tests/leads-cards-build.sh,
// then OR_TEMPLATE=or_lc_tpl in front of each run (make it again after any change to a migration before 099).
// SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = __dirname, M = path.join(T, '..', 'migrations'), cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const mig = re => fs.readFileSync(path.join(M, fs.readdirSync(M).find(f => re.test(f))), 'utf8');
const psql = (db, sql) => new Promise(res => { const p = spawn(P0, [...PA, '-d', db, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.setEncoding('utf8'); p.stderr.setEncoding('utf8'); p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const drop = db => execFileSync(D0, [...DA, '--if-exists', db], { cwd: '/tmp', stdio: 'ignore' });
async function make(db, outreach) {
  const px = 'or' + process.pid + '_', tpl = process.env.OR_TEMPLATE || px + 'lc_tpl';
  try {
    if (!process.env.OR_TEMPLATE) execFileSync('bash', [path.join(T, 'leads-cards-build.sh')], { env: { ...process.env, LC_PREFIX: px }, stdio: ['ignore', 'pipe', 'pipe'] });
    execFileSync(C0, [...CA, '-T', tpl, db], { cwd: '/tmp' });
  } catch (e) { throw new Error('the stand-in: ' + String(e.stdout || '') + String(e.stderr || e)); } finally { if (!process.env.OR_TEMPLATE) ['lc_pre', 'lc_tpl'].forEach(x => drop(px + x)); }
  for (const [n, s] of [['099', mig(/^099_/)], ['101', mig(/^101_/)], ['outreach', outreach ? mig(/^\d{3}_outreach\.sql$/) : '']]) { const r = await psql(db, 'begin;\n' + s + '\ncommit;'); if (r.c) { drop(db); throw new Error(n + ' on the stand-in: ' + r.e.slice(0, 600)); } }
}
module.exports = { make, drop, psql };
if (require.main === module) (async () => {
  const db = 'outreachrb_' + process.pid, dbl = ['097', '101'].includes(process.argv[2]), gen = (f, ...a) => execFileSync('node', [path.join(T, f), ...a], { encoding: 'utf8', maxBuffer: 1 << 26 }), errs = [], out = {};
  try {
    await make(db, dbl); const live = dbl ? [] : ['1', '2', '3', '4'].map(n => gen('outreach-rollback.js', n)); live.forEach((t, i) => { const f = ['outreach-practice.sql', 'outreach-practice-2.sql', 'outreach-practice-3.sql', 'outreach-practice-4.sql'][i], P = path.join(T, f); if (!fs.existsSync(P) || t !== fs.readFileSync(P, 'utf8')) errs.push(`${f} is not what outreach-rollback.js ${i + 1} makes now`); });
    for (const [k, sql] of dbl ? [process.argv[2] === '101' ? ['contact chips', gen('contact-chips-rollback.js', '--applied')] : ['doubles', gen('data-care-2-rollback.js', '097', '--applied')]] : [['all', gen('outreach-rollback.js', '--all')], ['practice', live[0]], ['practice 2', live[1]], ['practice 3', live[2]], ['practice 4', live[3]]]) {
      const t0 = Date.now(), r = await psql(db, /^practice/.test(k) ? 'begin;\n' + sql : sql), m = /(?:ROLLBACK |ERROR:\s+)(.*(?:\n.*(?:IS WRONG|WAS ALLOWED|OTHER WORDS).*)?)/.exec(r.e), said = (m ? m[1] : r.e).replace(/^ROLLBACK /, ''), left = (await psql(db, "select concat(to_regclass('public.outreach_rows'), (select count(*) from public.crm_contacts))")).o;
      out[k] = { answer: said.slice(0, 24000), seconds: Math.round((Date.now() - t0) / 100) / 10, nothing_left: left === (dbl ? 'outreach_rows0' : '0') }; if (!/^all (\d+ )?checks passed/.test(said) || !out[k].nothing_left) errs.push(k + ' failed');
    }
    console.log(JSON.stringify({ out, errs }, null, 1)); process.exitCode = errs.length ? 1 : 0;
  } finally { drop(db); }
})();
