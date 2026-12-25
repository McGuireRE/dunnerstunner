// Race test for migration 084 (homes tied together), on a LOCAL PostgreSQL stand-in only (never the live project). Two real sessions at the
// same moment; the first of each pair pauses 0.8 s with its work done but not kept, the second starts 0.3 s in.
//   pair      the same pair added from both homes at once: one row, the second is told they are tied already.
//   off       the same tie taken off twice at once: once done, once refused.
//   again     Undo against the pair being tied again, each way round: one open row, never two, no deadlock.
//   join      a tie being added at a place whose lead is being joined to the record already at its address, each way round: no deadlock, and
//             the tie is on the joined record or was refused, never left on the empty place.
// It also times the two readers with 300 open homes on the chart.
// Makes a scratch database from a stand-in with 083, 081 and 082 on, in that order (SR_TEMPLATE, default b1_base), applies 084, then invented rows, and drops it after.
// Run: TZ=Pacific/Auckland node onboarding/tests/pipeline-time-race.js   (SR_PREFIX, SR_PSQL, SR_CREATEDB, SR_DROPDB as in pipeline-map-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'b1_base', DB = (process.env.SR_PREFIX || 'b1_race_') + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, true);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const tx = (sql, hold) => `begin; ${AGENT} ${sql} select pg_sleep(${hold || 0}); commit;`;
const race = async (a, b) => { const p = psql(tx(a, 0.8)); await wait(300); const q = psql(tx(b)); return Promise.all([p, q]); };
const one = async sql => { const r = await psql(sql); if (r.c) errs.push('SQL: ' + r.e.slice(0, 300)); return r.o.split('\n').pop(); };
const as = sql => one(`begin; ${AGENT} ${sql} commit;`);
const said = r => (r.e.match(/ERROR: +([^\n]*)/) || [])[1] || '';
const home = async no => { const id = await as(`select public.agent_lead_create('{"kind":"seller","address":"${no} Rbrace Street, Rbvale"}')->>'id';`); return { lead: id, place: await one(`select property_id from public.leads where id = '${id}'`) }; };
const add = (x, y, w) => `select public.agent_home_tie('{"do":"add","property":"${x}","other":"${y}","words":"${w}"}')->>'id';`, does = (what, id) => `select public.agent_home_tie('{"do":"${what}","id":"${id}"}')->>'id';`;
(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql('begin;' + fs.readFileSync(path.join(__dirname, '..', 'migrations', '084_pipeline_timelines.sql'), 'utf8') + 'commit;'); if (m.c) throw new Error('084 did not apply: ' + m.e);
    const a = await home(9201), b = await home(9202), rows = () => one(`select count(*) || ' ' || count(*) filter (where ended_at is null) from public.property_ties where '${a.place}' in (property_id, other_id) and '${b.place}' in (property_id, other_id)`);
    let r = await race(add(a.place, b.place, 'One'), add(b.place, a.place, 'Two')); out.pair = `${await rows()}, ${said(r[1])}`; ok(r[0].c === 0 && out.pair === '1 1, Those two homes are tied already', 'pair: ' + out.pair);
    const id = await one(`select id from public.property_ties limit 1`);
    r = await race(does('remove', id), does('remove', id)); out.off = `${await rows()}, ${said(r[1])}`; ok(r[0].c === 0 && out.off === '1 0, That tie is off already', 'off: ' + out.off);
    for (const flip of [false, true]) { const U = does('undo', id), A = add(a.place, b.place, 'Again'); r = await race(flip ? A : U, flip ? U : A); const s = `${await rows()}, ${said(r[1])}`; out['again' + (flip ? 2 : '')] = s;
      ok(r[0].c === 0 && s === (flip ? '1 1, That tie is back already' : '1 1, Those two homes are tied already'), 'again: ' + s); await as(does('remove', id)); }
    // the order the two places are locked in must not matter: tried with each place first
    for (const flip of [false, true]) for (const to of [false, true]) { const n = 9210 + (flip ? 10 : 0) + (to ? 5 : 0), old = await home(n), tg = await home(n + 1), far = await home(n + 2);
      await as(`select public.agent_lead_close('${tg.lead}', 'other', '');`); const J = `select public.agent_lead_use_record('${old.lead}', '${tg.place}', '${n + 1} Rbrace Street, Rbvale');`, A = add(old.place, to ? tg.place : far.place, 'Race');
      r = await race(flip ? A : J, flip ? J : A); const left = await one(`select count(*) from public.property_ties where '${old.place}' in (property_id, other_id) and ended_at is null`), on = await one(`select count(*) from public.property_ties where '${tg.place}' in (property_id, other_id) and ended_at is null`);
      const key = `join${flip ? ', tie first' : ''}${to ? ', to the record itself' : ''}`; out[key] = `${on} on the record, ${left} left behind${said(r[1]) ? ', the second said: ' + said(r[1]) : ''}`;
      ok(!r.some(x => /deadlock/.test(x.e)) && left === '0' && r[flip ? 1 : 0].c === 0 && on === (flip && !to ? '1' : '0'), `${key}: ${out[key]} ${r.map(x => x.e.slice(0, 200)).join(' | ')}`); }
    // 300 homes, each with dates, steps and a task, one in three tied
    await as(`select count(public.agent_lead_create(jsonb_build_object('kind', 'seller', 'address', (20000 + g) || ' Rbmany Street, Rbvale', 'name', 'Rbmany P' || g || 'x', 'email', 'rb-many-' || g || '@example.com'))) from generate_series(1, 300) g;`);
    await one(`insert into public.timeline_stages (timeline_id, stage, starts_on, ends_on) select t.id, s, current_date + s * 20, current_date + s * 20 + 18 from public.property_timelines t, generate_series(2, 5) s where t.closed_at is null on conflict (timeline_id, stage) do update set starts_on = excluded.starts_on, ends_on = excluded.ends_on;
      insert into public.timeline_steps (timeline_id, stage, title, on_date) select t.id, 5, 'Rb step ' || s, current_date + 100 + s from public.property_timelines t, generate_series(1, 6) s;
      insert into public.crm_tasks (title, due_at, property_id) select 'Rb call', now() + interval '4 days', property_id from public.property_timelines;
      insert into public.property_ties (property_id, other_id, words) select x, y, 'Rb tied' from (select id x, lead(id) over (order by id) y, row_number() over (order by id) n from public.properties where address like '%Rbmany%') q where n % 3 = 0 and y is not null; analyze; select 1;`);
    const ms = async sql => { const x = await one(`do $$ begin perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, false); end $$; create temp table q as select clock_timestamp() t; ${sql} select round(extract(epoch from clock_timestamp() - t) * 1000) from q;`); return +x; };
    const run = `do $$ begin perform public.agent_home_timelines(); end $$;`, all = await ms(run.repeat(5)) / 5, p1 = await one(`select id from public.properties where address like '%Rbmany%' limit 1`), home_ = await ms(`do $$ begin perform public.agent_home_ties('${p1}'); end $$;`.repeat(5)) / 5;
    out.many = `${await as(`select jsonb_array_length(public.agent_home_timelines()->'homes') || ' homes, ' || jsonb_array_length(public.agent_home_timelines()->'ties') || ' ties, ' || length(public.agent_home_timelines()::text) / 1024 || ' KB';`)}, ${all} ms; one home ${home_} ms`;
    ok(all < 800 && home_ < 300, 'slow: ' + out.many);
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
