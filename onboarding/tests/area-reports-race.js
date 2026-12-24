// Race test for migration 080 (area reports) on a LOCAL PostgreSQL stand-in only, never the live project: two opens of one link at the same
// moment, in two real sessions, are ONE visit and one email to Tim (the advisory lock); eight together are one; with the lock taken out they
// are two, so the test sees the race the lock stops. And two taps of "Update it", or of "I've sent it", at once: two copies numbered in
// turn, and one touch. Two taps of "Make an area report" (and eight): one draft; without the advisory lock there are two. "Make the report"
// while something else holds the property: it waits a little, never for ever, and then says "Busy, try again" with nothing written. Two
// sends to one person taken back at the same moment: both go through and the last contact is the one before both. Scratch database from the
// stand-in up to 079 (AR_TEMPLATE, default ar: the chain sales-report-standin.sql describes).
// Run: TZ=Pacific/Auckland node onboarding/tests/area-reports-race.js. Named .js, not .test.js, so run-all.js doesn't run it.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'arrace_' + process.pid, U = ['-u', 'postgres'], cwd = '/tmp', errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const psql = sql => new Promise(res => { const p = spawn('sudo', [...U, 'psql', '-X', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const wait = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  execFileSync('sudo', [...U, 'createdb', '-T', process.env.AR_TEMPLATE || 'ar', DB], { cwd });
  try {
    const run = async s => { const r = await psql(s); if (r.c) throw new Error(r.e.slice(0, 400)); return r.o; };
    await run(fs.readFileSync(path.join(__dirname, '..', 'migrations', '080_area_reports.sql'), 'utf8'));
    const me = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents limit 1), 'role', 'authenticated')::text, false) \\g /dev/null\n`;
    await run(`insert into public.market_sales (address, suburb, sold_on, price, floor_m2, property_type, source) select i || ' Rbrace Road', 'Rbrace', current_date - i, 600000 + i, 100, 'Residence', 'reinz' from generate_series(1, 5) i;
      insert into public.crm_contacts (kind, display_name, status) values ('person', 'Robin Rbrace', 'active');`);
    const id = (await run(me + `select public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', (select id from public.crm_contacts where display_name = 'Robin Rbrace'), 'kind', 'buyer'))->>'id'`));
    await run(me + `select public.agent_area_report_save('${id}', '{"suburbs":["Rbrace"],"price_low":"1","price_high":"900000"}') \\g /dev/null`);
    const code = (await run(me + `select public.agent_area_report_make('${id}')->>'link'`)).slice(-14);
    const open = (fn, hold) => `begin; select (public.${fn}('${code}', 'rb-race') ? 'tell')::text; ${hold ? `select pg_sleep(${hold}) \\g /dev/null\n` : ''} commit;`;
    const n = () => run('select count(*) from public.area_report_visits'), clear = () => run('delete from public.area_report_visits where true');
    const pair = async fn => { const a = psql(open(fn, 0.8)); await wait(300); const [x, y] = await Promise.all([a, psql(open(fn))]); return [x.o, y.o, await n()]; };
    out.same = await pair('area_report_public_open'); ok(out.same.join() === 'true,false,1', 'two opens together: one visit, Tim told once: ' + out.same); await clear();
    const eight = await Promise.all(Array.from({ length: 8 }, () => psql(open('area_report_public_open')))); out.burst = [eight.filter(r => r.o === 'true').length, await n()]; ok(out.burst.join() === '1,1', 'eight together: one visit: ' + out.burst); await clear();
    // the control: the same function with the lock taken out, and the unique visit number that would also catch it
    const def = await run(`select pg_get_functiondef('public.area_report_public_open(text,text)'::regprocedure)`), ctl = def.replace('area_report_public_open(', 'area_report_open_ctl(').replace(/^\s*perform pg_advisory_xact_lock\(.*$/m, '');
    ok(ctl !== def && !/pg_advisory/.test(ctl), 'the control was made without the lock'); await run(ctl + ';\nalter table public.area_report_visits drop constraint area_report_visits_report_id_visit_key;');
    out.control = await pair('area_report_open_ctl'); ok(out.control[2] === '2', 'without the lock there are two, so this test sees the race: ' + out.control); await clear();
    const two = async (sql, hold) => { const a = psql(me + `begin; select ${sql} \\g /dev/null\nselect pg_sleep(${hold}) \\g /dev/null\ncommit;`); await wait(250); return Promise.all([a, psql(me + `select ${sql} \\g /dev/null`)]); };
    const mk = await two(`public.agent_area_report_make('${id}')`, 0.7); out.versions = await run('select string_agg(version::text, \',\' order by version) from public.area_report_copies'); ok(mk.every(r => !r.c) && out.versions === '1,2,3', 'two updates at once: numbered in turn: ' + out.versions + mk.map(r => r.e));
    const st = await two(`public.agent_area_report_sent('${id}', 'text')`, 0.7); out.touches = await run(`select count(*) from public.crm_communications where source = 'area_report'`); ok(st.every(r => !r.c) && out.touches === '1', 'two "I\'ve sent it" at once: one touch: ' + out.touches + st.map(r => r.e));

    // one draft, however many taps: the lock for the record it starts from
    const start = fn => `public.${fn}(jsonb_build_object('from', 'person', 'id', (select id from public.crm_contacts where display_name = 'Pat Rbrace'), 'kind', 'buyer'))`, drafts = () => run("select count(*) from public.area_reports where for_name = 'Pat Rbrace'"), none = () => run("delete from public.area_reports where for_name = 'Pat Rbrace'");
    await run("insert into public.crm_contacts (kind, display_name, status) values ('person', 'Pat Rbrace', 'active')");
    let nw = await two(start('agent_area_report_new'), 0.7); out.drafts = await drafts(); ok(nw.every(r => !r.c) && out.drafts === '1', 'two taps at once: one draft: ' + out.drafts + nw.map(r => r.e)); await none();
    nw = await Promise.all(Array.from({ length: 8 }, () => psql(me + `select ${start('agent_area_report_new')}->>'id'`))); out.drafts8 = [new Set(nw.map(r => r.o)).size, await drafts()]; ok(out.drafts8.join() === '1,1', 'eight taps: the same draft for all: ' + out.drafts8); await none();
    const def2 = await run(`select pg_get_functiondef('public.agent_area_report_new(jsonb)'::regprocedure)`), ctl2 = def2.replace('agent_area_report_new(', 'area_report_new_ctl(').replace(/^\s*perform pg_advisory_xact_lock\(.*$/m, '');
    ok(ctl2 !== def2 && !/pg_advisory/.test(ctl2), 'the control was made without the lock'); await run(ctl2); await two(start('area_report_new_ctl'), 0.7); out.draftsControl = await drafts(); ok(out.draftsControl === '2', 'without the lock there are two, so this test sees the race: ' + out.draftsControl);

    // the place is busy: "Make the report" with a fact to put on it
    const pid = await run("insert into public.properties (address) values ('9 Rbrace Road, Rbrace') returning id"), pr = await run(me + `select public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', '${pid}'))->>'id'`);
    await run(me + `select public.agent_area_report_save('${pr}', '{"price_low":"1","price_high":"900000","floor_m2":"120"}') \\g /dev/null`);
    const held = s => psql(`begin; select 1 from public.properties where id = '${pid}' for update; select pg_sleep(${s}); commit;`), facts = () => run(`select count(*) from public.property_fact_values where property_id = '${pid}'`), copies = () => run(`select count(*) from public.area_report_copies where report_id = '${pr}'`);
    let h = held(6); await wait(300); let t0 = Date.now(), mk2 = await psql(me + `select public.agent_area_report_make('${pr}') \\g /dev/null`); out.busy = [Date.now() - t0 < 4500, /Busy, try again/.test(mk2.e), await facts(), await copies()]; ok(out.busy.join() === 'true,true,0,0', 'a busy place: said so in a few seconds, nothing written: ' + out.busy + mk2.e); await h;
    h = held(0.8); await wait(300); mk2 = await psql(me + `select public.agent_area_report_make('${pr}') \\g /dev/null`); out.soon = [mk2.c, await facts(), await copies()]; ok(out.soon.join() === '0,1,1', 'busy for a moment: it waits and goes through: ' + out.soon + mk2.e); await h;

    // two sends to Robin taken back at the same moment
    const last = () => run("select coalesce(last_contacted_at::text, 'none') from public.crm_contacts where display_name = 'Robin Rbrace'"), sent = (i, on) => `public.agent_area_report_sent('${i}', 'text', ${on})`; await run(`update public.area_reports set contact_id = (select id from public.crm_contacts where display_name = 'Robin Rbrace') where id = '${pr}'`);
    out.undone = []; for (const [x, y] of [[id, pr], [pr, id], [id, pr], [pr, id]]) { await run(me + `select ${sent(id, false)}, ${sent(pr, false)} \\g /dev/null`); await run("update public.crm_contacts set last_contacted_at = '2026-01-02 03:04:05+13' where display_name = 'Robin Rbrace'"); const was = await last();
      await run(me + `select ${sent(id, true)} \\g /dev/null`); await run(me + `select ${sent(pr, true)} \\g /dev/null`); const u = await Promise.all([x, y].map(i => psql(me + `begin; select ${sent(i, false)} \\g /dev/null\nselect pg_sleep(0.3) \\g /dev/null\ncommit;`))); out.undone.push(u.every(r => !r.c) && await last() === was); if (u.some(r => r.c)) errs.push(u.map(r => r.e).join()); }
    ok(out.undone.every(Boolean), 'both taken back at once: the last contact is the one before both: ' + out.undone);
  } catch (e) { errs.push(e.message); } finally { execFileSync('sudo', [...U, 'dropdb', '--force', DB], { cwd }); }
  out.errs = errs; console.log(JSON.stringify(out, null, 1));
})();
