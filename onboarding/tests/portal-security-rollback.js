// Builds the rollback test for migration 100 (portal security): the migration and its undo go inside the test's DO block. Run:
//   node onboarding/tests/portal-security-rollback.js > <file>.sql
// and execute the output against a local stand-in (tests/pg-standin.sql, then tests/portal-security-standin.sql), never on live (it raises
// "ROLLBACK (0 bad) ..." at the end, so nothing is kept). With "timing" it prints the before and after timing of a large read instead.
// With "practice" it builds the live practice run (portal-security-practice.sql) from its own template; that one is made for live.
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = n => { const s = fs.readFileSync(path.join(__dirname, '..', 'migrations', n), 'utf8').split('\n').filter(l => !/^--( |$)/.test(l)).join('\n').trim(); if (s.includes('$mig$')) throw new Error('tag clash'); return s; };
const M = mig('100_portal_security.sql'), U = mig('100_portal_security_undo.sql');
if (process.argv[2] === 'timing') {
  const claims = JSON.stringify({ email: 'agent@example.test', sub: '11111111-1111-4111-8111-111111111111', aal: 'aal2' });
  const claims1 = claims.replace('aal2', 'aal1');
  const read = (label, c) => `select set_config('request.jwt.claims', '${c}', true) is not null as ok \\g /dev/null\nset local role authenticated;\n\\echo ${label}\n` + 'explain (analyze, costs off, timing off) select * from public.market_sales;\n'.repeat(6) + 'reset role;\n';
  process.stdout.write(`begin;\ninsert into public.agents (email) select 'x' || g || '@example.test' from generate_series(1, 2) g;\n${read('BEFORE', claims)}${M}\n${read('AFTER no code set up', claims1)}insert into auth.mfa_factors (user_id, status) values ('11111111-1111-4111-8111-111111111111', 'verified'), ('11111111-1111-4111-8111-111111111111', 'verified');\n${read('AFTER code given', claims)}rollback;\n`);
} else process.stdout.write(fs.readFileSync(path.join(__dirname, process.argv[2] === 'practice' ? 'portal-security-practice-template.sql' : 'portal-security-rollback.sql'), 'utf8').split('__MIGRATION__').join(M).split('__UNDO__').join(U));
