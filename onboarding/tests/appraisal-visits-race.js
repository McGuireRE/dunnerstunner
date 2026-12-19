// Race test for migration 070 (every visit to a sent appraisal recorded, once per person per appraisal per hour), on a LOCAL PostgreSQL
// stand-in only (never the live project): two reads by the vendor at the same moment, in two real sessions, make ONE visit. 070 drops
// 037's unique index (once per person per copy), so the advisory lock (the appraisal's chain and the person's lower-cased email) is what
// keeps two reads to one row; this shows it does.
//   same       the same person and copy: the first read's transaction holds 0.8 s; 0.3 s in, the second read. One row; the first gets
//              the event id, the second waits for it, then gets none.
//   versions   the same person, version 1 and version 2 of the same appraisal, the same timing: one row (a visit is per appraisal).
//   caps       the same person, the second signed in with their email in capitals: one row.
//   burst      eight reads by the same person fired together: one row, one event id among the eight.
//   people     two different people at the same moment: two rows, each their own visit 1, and the second never waits for the first.
//   control    a copy of the read with the advisory lock taken out, the "same" timing: TWO rows, so the test sees the race the lock stops.
// Makes a scratch database from the stand-in (AV_TEMPLATE, default apvisits: tests/appraisal-send-standin.sql's chain, then 037, then
// tests/appraisal-visits-standin.sql), applies 070, then one invented appraisal per case.
// Run: TZ=Pacific/Auckland node onboarding/tests/appraisal-visits-race.js   (AV_PSQL, AV_CREATEDB, AV_DROPDB default to the local
// postgres user's psql, createdb and dropdb). Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.AV_TEMPLATE || 'apvisits', DB = 'avrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('AV_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('AV_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('AV_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const wait = ms => new Promise(r => setTimeout(r, ms));
const who = (email, sub) => `set request.jwt.claims to '${JSON.stringify({ email, sub, role: 'authenticated' })}';`;
const OWNER = who('rb-race-owner@example.com', '33333333-3333-3333-3333-333333333371');
const OWNER_CAPS = who('RB-Race-Owner@Example.com', '33333333-3333-3333-3333-333333333371');
const CONTACT = who('rb-race-contact@example.com', '44444444-4444-4444-4444-444444444471');
const CASES = ['same', 'versions', 'caps', 'burst', 'people', 'control'];

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '070_appraisal_visits.sql'), 'utf8'));
    if (m.c) throw new Error('070 did not apply: ' + m.e);
    // the control: the same read with the advisory lock taken out
    const fn = (await psql(`select pg_get_functiondef('public.vendor_appraisal_read(uuid,integer)'::regprocedure)`)).o;
    const ctl = fn.replace('public.vendor_appraisal_read(', 'public.vendor_appraisal_read_ctl(').replace(/^\s*perform pg_advisory_xact_lock\(.*$/m, '');
    ok(ctl !== fn && !/pg_advisory_xact_lock/.test(ctl), 'the control copy was made without the lock');
    const mk = await psql(ctl + ';');
    if (mk.c) throw new Error('control copy: ' + mk.e);
    // one invented property with its owner and contact; per case one appraisal, sent as version 1 and version 2 (a chain)
    const setup = await psql(`
      create table public.rc (k text primary key, v text);
      do $s$ declare pid uuid; a1 uuid; a2 uuid; c text;
        rcp jsonb := '[{"email":"rb-race-owner@example.com","name":"Robin Rbrace"},{"email":"rb-race-contact@example.com","name":"Casey Rbrace"}]';
      begin
        insert into public.properties (address) values ('RB 5 Race Street, Rbvale') returning id into pid;
        insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values
          (pid, 1, 'Robin Rbrace', 'Robin', 'rb-race-owner@example.com', 'owner', 'agreement'), (pid, 2, 'Casey Rbrace', '', 'rb-race-contact@example.com', 'contact', 'appraisal');
        foreach c in array array[${CASES.map(c => `'${c}'`).join(', ')}] loop
          insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB race ' || c, 'RB 5 Race Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into a1;
          insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB race ' || c || ' 2', 'RB 5 Race Street, Rbvale', 'draft', '{}', '{}', '[]') returning id into a2;
          insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (a2, a1, a1, 'rb-test');
          insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256) values
            (a1, a1, pid, 1, '{"address":"RB 5 Race Street, Rbvale"}', rcp, 'rb-test', repeat('c', 64)), (a2, a1, pid, 2, '{"address":"RB 5 Race Street, Rbvale"}', rcp, 'rb-test', repeat('d', 64));
          insert into public.rc values (c, a1);
        end loop;
      end $s$;
      select count(*) from public.rc;`);
    if (setup.c) throw new Error('set-up failed: ' + setup.e);
    const rc = {}; (await psql('select k, v from public.rc')).o.split('\n').forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });
    const read = (as, chain, ver, fn, hold) => `${as} ${hold ? 'begin; ' : ''}select coalesce(public.${fn || 'vendor_appraisal_read'}('${chain}'${ver ? ', ' + ver : ''})->>'event_id', 'none');${hold ? ' select pg_sleep(0.8); commit;' : ''}`;
    const first = r => r.o.split('\n')[0];
    const pair = async (a, b) => {
      const t0 = Date.now(), at = () => Date.now() - t0;
      const pa = psql(a).then(r => Object.assign(r, { ms: at() }));
      await wait(300);
      const pb = psql(b).then(r => Object.assign(r, { ms: at() }));
      return Promise.all([pa, pb]);
    };
    const rows = async chain => (await psql(`select count(*) || '|' || coalesce(string_agg(actor || ':' || (detail->>'visit'), ',' order by actor), '') from public.appraisal_events where chain_id = '${chain}' and kind = 'opened'`)).o;

    for (const c of CASES) {
      const ch = rc[c]; let rs, rec;
      if (c === 'burst') {
        const t0 = Date.now();
        rs = await Promise.all(Array.from({ length: 8 }, (_, i) => psql(read(OWNER, ch, i % 2 ? 2 : 1)).then(r => Object.assign(r, { ms: Date.now() - t0 }))));
        const ids = rs.map(first).filter(x => x !== 'none');
        rec = { case: c, results: rs.map(r => [r.c, first(r)]), rows: await rows(ch), e: rs.map(r => r.e).filter(Boolean).join(' ').split('\n')[0] };
        ok(rs.every(r => r.c === 0) && !rec.e, `${c}: no error: ` + JSON.stringify(rec));
        ok(ids.length === 1 && rec.rows === '1|rb-race-owner@example.com:1', `${c}: eight reads together made one visit, one event id among them: ` + JSON.stringify(rec));
      } else {
        const [a, b] = c === 'same' ? await pair(read(OWNER, ch, 1, null, true), read(OWNER, ch, 1))
          : c === 'versions' ? await pair(read(OWNER, ch, 1, null, true), read(OWNER, ch, 2))
          : c === 'caps' ? await pair(read(OWNER, ch, 1, null, true), read(OWNER_CAPS, ch, 2))
          : c === 'people' ? await pair(read(OWNER, ch, 1, null, true), read(CONTACT, ch, 1))
          : await pair(read(OWNER, ch, 1, 'vendor_appraisal_read_ctl', true), read(OWNER, ch, 1, 'vendor_appraisal_read_ctl'));
        rec = { case: c, first: [a.c, first(a), a.ms], second: [b.c, first(b), b.ms], rows: await rows(ch), e: (a.e + ' ' + b.e).trim().split('\n')[0] };
        ok(a.c === 0 && b.c === 0 && !rec.e, `${c}: no error: ` + JSON.stringify(rec));
        if (c === 'people') {
          ok(first(a) !== 'none' && first(b) !== 'none' && rec.rows === '2|rb-race-contact@example.com:1,rb-race-owner@example.com:1', `${c}: two people, two visits, each their first: ` + JSON.stringify(rec));
          ok(b.ms < a.ms - 200, `${c}: the second person never waited for the first: ` + JSON.stringify(rec));
        } else if (c === 'control') {
          ok(first(a) !== 'none' && first(b) !== 'none' && /^2\|/.test(rec.rows), `control: without the lock the two reads make two rows (the race is real): ` + JSON.stringify(rec));
        } else {
          ok(first(a) !== 'none' && first(b) === 'none' && rec.rows === '1|rb-race-owner@example.com:1', `${c}: one visit, the first read's id, none for the second: ` + JSON.stringify(rec));
          ok(b.ms >= a.ms - 50 && b.ms >= 750, `${c}: the second read waited for the first: ` + JSON.stringify(rec));
        }
      }
      out.cases.push(rec);
    }
  } catch (e) { errs.push('crashed: ' + e.message); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('scratch database not dropped: ' + e.message); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exit(errs.length ? 1 : 0);
})();
