// Race test for migration 095 (data care, bundle A), on a LOCAL PostgreSQL stand-in only (never the live project). Two real sessions at
// the same moment, each case with its control:
//   photo    item 14: two tabs file the same Sales library photo on one comparable. The first holds its row 0.8 s before it commits; the
//            second waits, then is refused with 23505 and the index's name, so there is one row. Control: without the index, two rows.
//   gone     the same, but the first tab's insert is undone: the second goes in, so a photo is never lost to a tab that failed.
//   redate   1b: two imports correct the same held sale's date at once (by its id): no deadlock, one sale, on one date.
//   file     two imports file the same new sale, with its listing number, at once: one sale. (Without a listing number nothing in the
//            database stops two imports that never saw each other's sale; that is so before 095 too, and only one update runs at a time.)
// Run: bash onboarding/tests/data-care-build.sh, then TZ=Pacific/Auckland node onboarding/tests/data-care-race.js
// (DC_TEMPLATE, default dc_tpl; SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js). Invented rows only ("Rbrace").
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.DC_TEMPLATE || 'dc_tpl', DB = 'dcrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=verbose', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const wait = ms => new Promise(r => setTimeout(r, ms));
const errs = [], out = {}; const ok = (c, m) => { if (!c) errs.push(m); };
const ME = `select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000d1","email":"rbrace-agent@example.com","role":"authenticated"}', false) \\g /dev/null\n`;
const must = async sql => { const r = await psql(ME + sql); if (r.c) throw new Error(r.e); return r.o; };
const race = async (first, second) => { const a = psql(ME + first); await wait(300); const t0 = Date.now(); const b = psql(ME + second); const r = await Promise.all([a, b]); return Object.assign(r, { ms: Date.now() - t0 }); };
(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '095_data_care.sql'), 'utf8')); if (m.c) throw new Error('095 did not apply: ' + m.e);
    await must(`insert into public.agents (email, name) values ('rbrace-agent@example.com', 'Rbrace Agent') on conflict do nothing;`);
    const [prop] = [await must(`insert into public.properties (address) values ('1 Rbrace Street, Rbvale') returning id`)];
    const av = await must(`insert into public.appraisal_views (property_id, title, address, status) values ('${prop}', 'Rbrace', '1 Rbrace Street, Rbvale', 'draft') returning id`);
    const comp = async n => must(`insert into public.appraisal_comps (appraisal_id, address, suburb, position) values ('${av}', '${n} Rbrace Street', 'Rbvale', ${n}) returning id`);
    // a file in storage behind each row, as the page puts it there first
    const put = (c, n) => `insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', 'appraisals/${av}/comps/${c}/${n}.jpg', '{"mimetype":"image/jpeg","size":"1000"}'); insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values ('${av}', '${c}', 'appraisals/${av}/comps/${c}/${n}.jpg', 'reinz_990001_ab01.jpg');`;
    const rows = async c => must(`select count(*) from public.appraisal_media where comp_id = '${c}'`);
    const c1 = await comp(1), c2 = await comp(2), c3 = await comp(3);
    let r = await race(`begin; ${put(c1, 'a')} select pg_sleep(0.8); commit;`, put(c1, 'b'));
    out.photo = { second: r[1].e.split('\n')[0], waited: r.ms > 400, rows: await rows(c1) };
    ok(!r[0].c && /23505: duplicate key value violates unique constraint "appraisal_media_library_once"/.test(r[1].e) && r.ms > 400 && out.photo.rows === '1', 'photo: ' + JSON.stringify(out.photo));
    r = await race(`begin; ${put(c2, 'a')} select pg_sleep(0.8); rollback;`, put(c2, 'b')); out.gone = { second: r[1].e || 'in', rows: await rows(c2) };
    ok(!r[1].c && out.gone.rows === '1', 'gone: ' + JSON.stringify(out.gone));
    await must('drop index public.appraisal_media_library_once'); r = await race(`begin; ${put(c3, 'a')} select pg_sleep(0.8); commit;`, put(c3, 'b')); out.photo_control = await rows(c3);
    ok(out.photo_control === '2', 'the control sees two rows: ' + out.photo_control);
    // the sales
    const imp = s => `select public.agent_sales_import('${JSON.stringify(s)}'::jsonb)`;
    const pack = x => ({ format: 'mre.sales/1', source: 'REINZ', sales: [Object.assign({ address: '7 Rbrace Street', suburb: 'Rbvale', price: 500000, listing_id: 'RBRACE-7' }, x)] });
    const none = () => must(`select set_config('x.y', '', false) \\g /dev/null\nselect count(*) || '|' || coalesce(min(sold_on)::text, '') || '|' || coalesce(max(sold_on)::text, '') from public.market_sales where address = '7 Rbrace Street'`);
    const day = await must(`select (now() at time zone 'Pacific/Auckland')::date - 40`), d2 = await must(`select date '${day}' + 3`), d3 = await must(`select date '${day}' + 5`);
    r = await race(`begin; ${imp(pack({ sold_on: day }))}; select pg_sleep(0.8); commit;`, imp(pack({ sold_on: day })));
    out.file = { codes: r.map(x => x.c), e: r.map(x => x.e.split('\n')[0]), held: await none() }; ok(out.file.held === `1|${day}|${day}` && !r.some(x => x.c), 'file: ' + JSON.stringify(out.file));
    const id = await must(`select id from public.market_sales where address = '7 Rbrace Street'`);
    r = await race(`begin; ${imp(pack({ sale_id: id, sold_on: d2 }))}; select pg_sleep(0.8); commit;`, imp(pack({ sale_id: id, sold_on: d3 })));
    out.redate = { codes: r.map(x => x.c), e: r.map(x => x.e.split('\n')[0]), held: await none() }; ok(out.redate.held === `1|${d3}|${d3}` && !r.some(x => /deadlock/i.test(x.e)), 'redate: ' + JSON.stringify(out.redate));
  } catch (e) { errs.push(e.message); }
  finally { execFileSync(D0, [...DA, '--if-exists', DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 2)); process.exit(errs.length ? 1 : 0);
})();
