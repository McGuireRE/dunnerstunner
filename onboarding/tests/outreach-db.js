// The LOCAL PostgreSQL stand-in for the outreach tests (Prospecting), never the live project: makes a scratch database with everything the
// outreach migration builds on, in the order the older stand-ins say (tests/leads-standin.sql, sales-report-standin.sql, sales-texts-standin.sql,
// contact-profiles-standin.sql), up to 072 and the directory. Used by outreach-race.js and outreach-parity.js. On its own:
//   node onboarding/tests/outreach-db.js            runs the rollback test in a scratch database and prints its answer
// SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = __dirname, M = path.join(T, '..', 'migrations'), cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const mig = re => fs.readFileSync(path.join(M, fs.readdirSync(M).find(f => re.test(f))), 'utf8'), n = x => mig(new RegExp('^' + x + '_')), t = f => fs.readFileSync(path.join(T, f), 'utf8');
const psql = (db, sql) => new Promise(res => { const p = spawn(P0, [...PA, '-d', db, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.setEncoding('utf8'); p.stderr.setEncoding('utf8'); p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const drop = db => execFileSync(D0, [...DA, '--if-exists', db], { cwd: '/tmp', stdio: 'ignore' });
async function make(db, outreach) {
  execFileSync(C0, [...CA, db], { cwd: '/tmp' });
  const steps = [t('pg-standin.sql'), n('010'), n('016').split('\n').slice(0, 435).join('\n')].concat(['018', '019', '021', '022', '023', '024', '025', '026'].map(n), t('pg-standin-signatures.sql'), n('029'), t('pg-standin-agency.sql'), n('030'), t('lw0-standin-030.sql'), n('028'), n('031'), t('leads-standin.sql'),
    n('058'), n('059'), n('060'), t('several-leads-standin.sql'), n('061'), "create schema if not exists storage; create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;", n('063'), t('sales-report-standin.sql'), n('068'), n('069'),
    t('cron-standin.sql'), t('sales-texts-standin.sql').replace(/^\\ir .*$/m, ''), n('071'), t('contact-profiles-standin.sql'), n('072'), mig(/^\d{3}_directory\.sql$/), outreach ? mig(/^\d{3}_outreach\.sql$/) : '');
  for (const [i, s] of steps.entries()) { const r = await psql(db, s); if (r.c) { drop(db); throw new Error('step ' + i + ' of the stand-in: ' + r.e.slice(0, 600)); } }
}
module.exports = { make, drop, psql };
if (require.main === module) (async () => {
  const db = 'outreachrb_' + process.pid; let r;
  try { await make(db, false); r = await psql(db, execFileSync('node', [path.join(T, 'outreach-rollback.js')], { encoding: 'utf8', maxBuffer: 1 << 26 })); const m = /ROLLBACK (.*)/.exec(r.e); const left = (await psql(db, "select to_regclass('public.outreach_rows')")).o; console.log(JSON.stringify({ answer: (m ? m[1] : r.e).slice(0, 12000), nothing_left: left === '', errs: m && /^all checks passed/.test(m[1]) && left === '' ? [] : ['failed'] }, null, 1)); process.exitCode = m && /^all checks passed/.test(m[1]) && left === '' ? 0 : 1; }
  finally { drop(db); }
})();
