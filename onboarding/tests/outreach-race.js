// Race test for the outreach migration (Prospecting), on a LOCAL PostgreSQL stand-in only (tests/outreach-db.js makes it). Two real sessions
// at the same moment, as Tim's phone and laptop are; the first holds its transaction open 0.7 s once its work is done, the second starts 0.25 s in.
//   file      one batch filed twice at once: the second waits, then finds every address there. Nobody is there twice.
//   stopfile  someone asks not to be contacted while a batch with them in it is being filed, each way round: their letter is left out.
//   ticks     the phone ticks a letterbox and the laptop takes an older tick off, each way round: the newest tap wins.
//   rest      "mark the rest" and one of the same letters ticked as couldn't deliver a moment later: that one stays not delivered.
//   resthold  "mark the rest" while one of its letters is being stopped, each way round: that one is delivered, or named as not marked. Never neither.
//   lead      "Make a lead" tapped on both at once: one lead, one person, one next step.
//   order     ticks of one list in opposite orders, a stop that touches the same rows, and a choice, all at once, many times: no deadlock.
//   window    a "do not contact" and a list of ticks meet on the same two letters with the window held open: a third session holds the first
//             letter, the ticks wait for it, then the stop comes. Every one holds its letters in id order, so nobody deadlocks; the same with the
//             letter asked on held first, as it was, does (the control), and so does a filing whose load has two who asked.
//   control   filing through a copy with no lock: the stop is missed (the test sees the fault when it is there).
//   speed     5,000 rows in ten batches: how long each page's answer takes, and a stop, and a batch filed with 60 more stops standing.
// Run: node onboarding/tests/outreach-race.js. Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { make, drop, psql: run } = require('./outreach-db.js'), DB = 'outreachrace_' + process.pid, psql = s => run(DB, s);
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const AGENT = `select set_config('request.jwt.claims', '{"email":"agent@example.test","role":"authenticated"}', false) \\g /dev/null\n`;
const q = s => psql(AGENT + s), one = async s => (await q(s)).o, lit = o => `'${JSON.stringify(o).replace(/'/g, "''")}'::jsonb`;
const race = async (a, b) => { const x = psql(`${AGENT}begin; ${a} \\g /dev/null\nselect pg_sleep(0.7) \\g /dev/null\ncommit;`); await wait(250); const y = psql(`${AGENT}${b};`); const r = await Promise.all([x, y]); r.forEach((z, i) => { if (/deadlock/i.test(z.e)) errs.push('a deadlock, side ' + i); }); return r; };
const batch = (key, rows) => ({ format: 'mre.outreach/1', batch: key, name: 'Rb ' + key, kind: 'letter', suburb: 'Rbvale', rows }), file = (key, rows, fn) => `select public.${fn || 'agent_outreach_file'}(${lit(batch(key, rows))})`;
const rows = (n, st, nm) => Array.from({ length: n }, (_, i) => ({ address: `${i + 1} ${st} Street`, names: `${nm || 'Rbp'}${i} Rbsur${i}` })), idOf = a => one(`select id from public.outreach_rows where address = '${a}'`), mark = t => `select public.agent_outreach_mark(${lit({ ticks: t })})`;
let k = 0; const key = () => 'rbracekey' + String(++k).padStart(5, '0'), ago = s => new Date(Date.now() - s * 1000).toISOString();
(async () => {
  try {
    await make(DB, true);
    let r = await race(file('one', rows(40, 'Rbone')), file('one', rows(40, 'Rbone'))); out.file = [r[1].o && JSON.parse(r[1].o).same, await one('select count(*), count(distinct addr_key) from public.outreach_rows')];
    ok(out.file[0] === 40 && out.file[1] === '40|40', 'one batch filed twice at once: ' + JSON.stringify([out.file, r[1].e]));
    // someone asks not to be contacted while they are being filed
    const stopFor = async (a, nm) => `select public.agent_outreach_reply(${lit({ row: await idOf(a), how: 'called', said: 'stop', client_key: key() })})`;
    await race(await stopFor('1 Rbone Street'), file('two', [{ address: '1 Rbtwo Street', names: 'Rbp0 Rbsur0' }])); await race(file('three', [{ address: '1 Rbthree Street', names: 'Rbp1 Rbsur1' }]), await stopFor('2 Rbone Street'));
    out.stopfile = await one(`select string_agg(send, ',' order by address) from public.outreach_rows where address in ('1 Rbtwo Street', '1 Rbthree Street')`); ok(out.stopfile === 'left_out,left_out', 'a stop and a filing at once: ' + out.stopfile);
    const def = (await psql(`select pg_get_functiondef('public.agent_outreach_file(jsonb)'::regprocedure)`)).o, bare = def.replace('public.agent_outreach_file', 'public.rb_nolock').replace(/perform pg_advisory_xact_lock\([^;]*;/, ''); if (bare.includes('advisory')) throw new Error('the control still locks'); await psql(bare);
    await race(file('four', [{ address: '1 Rbfour Street', names: 'Rbp2 Rbsur2' }], 'rb_nolock'), await stopFor('3 Rbone Street')); out.control = await one(`select send from public.outreach_rows where address = '1 Rbfour Street'`); ok(out.control === 'send', 'the control shows the fault: ' + out.control);
    // the newest tap wins
    let a = await idOf('10 Rbone Street'), b = await idOf('11 Rbone Street'); const tick = (row, what, s) => mark([{ row, what, at: ago(s), client_key: key() }]);
    await race(tick(a, 'delivered', 5), tick(a, 'undo', 60)); await race(tick(b, 'undo', 60), tick(b, 'delivered', 5)); out.ticks = await one(`select count(*) from public.outreach_rows where id in ('${a}', '${b}') and delivered_on is not null`); ok(out.ticks === '2', 'the newest tap wins, either way round: ' + out.ticks);
    const bid = await one(`select id from public.outreach_batches where batch_key = 'one'`); a = await idOf('12 Rbone Street');
    await race(`select public.agent_outreach_mark(${lit({ what: 'rest', batch: bid, at: ago(1), client_key: key() })})`, tick(a, 'not_delivered', 0)); out.rest = await one(`select undelivered, (select count(*) from public.outreach_rows where batch_id = '${bid}' and public.outreach_to_walk(outreach_rows)) from public.outreach_rows where id = '${a}'`); ok(out.rest === "Couldn't deliver|0", 'the rest, and one couldn\'t be: ' + out.rest);
    // the rest, and one of them asking not to be contacted at the same moment
    out.resthold = []; for (const first of ['stop', 'rest']) { const f = JSON.parse(await one(file('hold-' + first, rows(3, 'Rbhold' + first, 'Rbh' + first)))).batch_id, L = (await one(`select string_agg(id::text, ',' order by walk) from public.outreach_rows where batch_id = '${f}'`)).split(','), rest = `select public.agent_outreach_mark(${lit({ what: 'rest', batch: f, rows: L, client_key: key() })})`, st = await stopFor('1 Rbhold' + first + ' Street');
      const x = await (first === 'stop' ? race(st, rest) : race(rest, st)), a2 = x[first === 'stop' ? 1 : 0].o; out.resthold.push([first, a2 ? (JSON.parse(a2).done[0].skipped || []).length : 'taken', await one(`select count(*) from public.outreach_rows where batch_id = '${f}' and delivered_on is not null`), await one(`select send from public.outreach_rows where id = '${L[0]}'`)].join()); }
    ok(out.resthold[0] === 'stop,1,2,left_out' && /^rest,(taken|0),3,left_out$/.test(out.resthold[1]), 'the rest and a stop at once: ' + out.resthold);
    // a lead tapped twice at once
    await q(`select public.agent_outreach_reply(${lit({ row: a, how: 'called', said: 'offer', client_key: key() })})`); const next = `select public.agent_outreach_next('${a}', '{"do":"lead"}')`; r = await race(next, next);
    out.lead = [r[1].o ? JSON.parse(r[1].o).already : r[1].e, await one('select (select count(*) from public.leads), (select count(*) from public.crm_contacts), (select count(*) from public.crm_tasks)')]; ok(out.lead[0] === true && out.lead[1] === '1|1|1', 'one lead from two taps: ' + JSON.stringify(out.lead));
    // the window held open: letter lo comes before letter hi in id order, and the stop is asked on hi and also means lo
    const window3 = async (nm, stop) => { await q(file('win-' + nm, [{ address: `1 Rbwin${nm} Street`, names: `Rbw${nm} Rbwin` }, { address: `2 Rbwin${nm} Street`, names: `Rbw${nm} Rbwin` }])); const [lo, hi] = (await one(`select string_agg(id::text, ',' order by id) from public.outreach_rows where address like '% Rbwin${nm} Street'`)).split(',');
      const holder = psql(`begin; select 1 from public.outreach_rows where id = '${lo}' for update \\g /dev/null\nselect pg_sleep(1.2) \\g /dev/null\ncommit;`); await wait(300);
      const ticks = q(mark([{ row: lo, what: 'delivered', client_key: key() }, { row: hi, what: 'delivered', client_key: key() }])); await wait(300); const st = q(stop(hi, `Rbw${nm} Rbwin`)); const R = await Promise.all([ticks, st, holder]);
      return [R.filter(x => /deadlock/i.test(x.e)).length, R.filter(x => x.c && !/deadlock/i.test(x.e)).map(x => x.e.slice(0, 200)).join(), await one(`select string_agg(send, ',') from public.outreach_rows where id in ('${lo}', '${hi}')`)]; };
    const reply = hi => `select public.agent_outreach_reply(${lit({ row: hi, how: 'called', said: 'stop', client_key: key() })})`;
    out.window = { reply: await window3('a', reply), stop: await window3('b', hi => `select public.agent_outreach_stop(${lit({ row: hi })})`),
      filing: await window3('c', (hi, nm) => file('win-load', [{ address: '8 Rbwinload Street', names: nm, history: { said: 'stop' } }, { address: '9 Rbwinload Street', names: 'Rbz Rbwinz', history: { said: 'stop' } }])), control: await window3('d', hi => `begin; select 1 from public.outreach_rows where id = '${hi}' for update \\g /dev/null\n${reply(hi)} \\g /dev/null\ncommit`) };
    ok(['reply', 'stop', 'filing'].every(x => out.window[x].join('|') === '0||left_out,left_out'), 'no deadlock with the window held open, and both held back: ' + JSON.stringify(out.window)); ok(out.window.control[0] === 1, 'the control shows the deadlock: ' + JSON.stringify(out.window.control));
    // everything at once, in opposite orders
    await q(file('big', rows(60, 'Rbbig', 'Rbz'))); await q(file('big2', rows(60, 'Rbbigger', 'Rbz'))); const ids = (await one(`select string_agg(id::text, ',') from public.outreach_rows where address ~ 'Rbbig'`)).split(',');
    const jobs = []; for (let i = 0; i < 12; i++) { const L = (i % 2 ? ids : ids.slice().reverse()).slice(0, 80); jobs.push(q(mark(L.map(x => ({ row: x, what: i % 3 ? 'delivered' : 'undo', client_key: key() }))))); if (i % 4 === 0) jobs.push(q(`select public.agent_outreach_reply(${lit({ row: ids[i * 7], how: 'called', said: 'stop', client_key: key() })})`)); if (i % 4 === 1) jobs.push(q(`select public.agent_outreach_decide('${ids[i * 5]}', '{"do":"leave_out"}')`)); if (i % 4 === 2) jobs.push(q(file('big3-' + i, rows(20, 'Rbmore' + i, 'Rbz')))); }
    const all = await Promise.all(jobs), bad = all.filter(x => x.c && !/already delivered|is closed|not to be contacted/.test(x.e)); out.order = [all.length, bad.map(x => x.e.slice(0, 200))]; ok(!bad.length, 'no deadlock: ' + JSON.stringify(out.order));
    // the speed: ten batches of 500, people and the lists as big as they will be
    await psql(`delete from public.outreach_stops where false; insert into public.licensees (name, source, first_seen, last_seen) select 'Rbf' || i || ' Rbl' || (i % 400), 'rea', '2026-12-01', '2026-12-01' from generate_series(1, 1500) i; insert into public.lawyers (name, source, first_seen, last_seen) select 'Rblw' || i || ' Rbl' || (i % 400), 'nzls', '2026-12-01', '2026-12-01' from generate_series(1, 900) i;
      insert into public.crm_contacts (kind, display_name) select 'person', 'Rbco' || i || ' Rbl' || (i % 300) from generate_series(1, 1500) i;`);
    const time = async s => { const t = Date.now(), x = await q(s); if (x.c) errs.push(x.e.slice(0, 300)); return Date.now() - t; }; let slow = 0;
    for (let i = 0; i < 10; i++) slow = Math.max(slow, await time(file('speed' + i, Array.from({ length: 500 }, (_, j) => ({ address: `${j % 60 + 1} Rbst${Math.floor(j / 60)} Road`, suburb: 'Rbsub' + i, names: `Rbf${j} and Rbg${j % 50} Rbl${j % 400 + 7}` })))));
    const sid = await one(`select id from public.outreach_batches where batch_key = 'speed3'`), rid = await one(`select id from public.outreach_rows where batch_id = '${sid}' limit 1`), base = await time('select 1');
    out.speed = { rows: +(await one('select count(*) from public.outreach_rows')), file_500: slow - base, list: await time('select public.agent_outreach()') - base, search: await time(`select public.agent_outreach('4 rbst3 rbsub')`) - base, batch_500: await time(`select public.agent_outreach_batch('${sid}')`) - base, address: await time(`select public.agent_outreach_row('${rid}')`) - base, results: await time('select public.agent_outreach_results()') - base };
    const rj = (await one(`select string_agg(id::text, ',') from (select id from public.outreach_rows where batch_id = '${sid}' limit 61) q`)).split(','); await psql(`select set_config('request.jwt.claims', '{"email":"agent@example.test","role":"authenticated"}', false); ${rj.slice(1).map(x => `select public.agent_outreach_stop('{"row":"${x}"}');`).join('\n')}`);
    out.speed.stop = await time(`select public.agent_outreach_stop('{"row":"${rj[0]}"}')`) - base; out.speed.stops = +(await one('select count(*) from public.outreach_stops where lifted_at is null')); out.speed.file_500_stops = await time(file('speed-stops', Array.from({ length: 500 }, (_, j) => ({ address: `${j % 60 + 1} Rblast${Math.floor(j / 60)} Road`, suburb: 'Rblast', names: `Rbf${j} and Rbg${j % 50} Rbl${j % 400 + 7}` })))) - base;
    ok(out.speed.stop < 1500 && out.speed.file_500_stops < 8000, 'a stop, and a filing with 60 more standing, fast enough: ' + JSON.stringify(out.speed));
    ok(out.speed.file_500 < 4000 && ['list', 'search', 'batch_500', 'address', 'results'].every(x => out.speed[x] < 600), 'fast enough: ' + JSON.stringify(out.speed));
  } catch (e) { errs.push(String(e.stack || e)); } finally { drop(DB); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
