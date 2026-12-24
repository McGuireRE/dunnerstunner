// Race test for migration 082 (the map's points and LockedOn), on a LOCAL PostgreSQL stand-in only (never the live project). Two real sessions
// at the same moment; the first of each pair pauses 0.8 s with its work done but not kept, the second starts 0.3 s in.
//   import    the same file brought in twice at once: the second waits, then is refused (its check list no longer holds), and each home has one lead.
//   page      the same new address captured on the page while a file brings it in, each way round: one place, no deadlock.
//   person    the same new email given to a lead on the page while a file brings it in at another home, each way round: one person, no deadlock.
//   feed      the same message twice at once: one lead. An older and a newer message at once, each way round: the newer one stands.
//   undo      Undo against a step being added to a lead it made: whichever is first, nothing is half undone.
//   settle    the same waiting row settled twice at once: once done, once refused.
//   point     a pin dropped by hand against the finder's answer, each way round: the pin stands.
//   later     (not a race) Undo in a later moment, across real transactions: a person put on a lead that was already here comes off it again.
// Makes a scratch database from a stand-in with 081 (SR_TEMPLATE, default a1chain, 081 applied here), applies 082, then invented rows.
// Run: TZ=Pacific/Auckland node onboarding/tests/pipeline-map-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'a1chain', DB = 'a2_race_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, true);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const tx = (sql, hold) => `begin; ${AGENT} ${sql} select pg_sleep(${hold || 0}); commit;`;
const race = async (a, b, hold) => { const p = psql(tx(a, hold || 0.8)); await wait(300); const q = psql(tx(b)); return Promise.all([p, q]); };
const one = async sql => { const r = await psql(sql); if (r.c) errs.push('SQL: ' + r.e.slice(0, 300)); return r.o.split('\n').pop(); };
const as = sql => one(`begin; ${AGENT} ${sql} commit;`);
const fine = (rs, what) => ok(rs.every(r => r.c === 0), what + ': ' + rs.map(r => r.e.slice(0, 200)).join(' | '));
const AT = '2026-12-20T00:00:00Z';
const file = (rows, words) => `'${JSON.stringify({ said_at: AT, words: words || { prospect: 'lead' }, rows })}'::jsonb`;
const IMPORT = (rows) => `select public.agent_lockedon_import(${file(rows)} || jsonb_build_object('mark', public.agent_lockedon_check(${file(rows)})->>'mark'));`;
const marked = async rows => { const m = await as(`select public.agent_lockedon_check(${file(rows)})->>'mark';`); return `select public.agent_lockedon_import(${file(rows)} || '{"mark":"${m}"}');`; };
const feed = (o) => `select public.lockedon_feed((select value from public.app_secrets where name = 'lockedon_feed'), '${JSON.stringify(o)}'::jsonb);`;
(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    for (const f of ['081_leads_cards.sql', '082_pipeline_map.sql']) { const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8')); if (m.c) throw new Error(f + ' did not apply: ' + m.e); }
    const row = (n, id, no, x) => Object.assign({ n, id, status: 'Prospect', address: `${no} Rbrace Street, Rbvale` }, x);
    const leadsAt = no => one(`select count(*) from public.leads l join public.properties p on p.id = l.property_id where p.address ilike '${no} Rbrace%'`), places = no => one(`select count(*) from public.properties where address ilike '${no} Rbrace%'`);
    // import
    const two = [row(1, 'R1', 9101, { name: 'Ann Rbraceone', email: 'rb-race-ann@example.com' }), row(2, 'R2', 9102)], I = await marked(two);
    let r = await race(I, I); ok(r[0].c === 0 && r[1].c && /Something changed/.test(r[1].e), 'import twice: ' + r.map(x => x.e.slice(0, 160)).join(' | '));
    out.import = `${await leadsAt(9101)},${await leadsAt(9102)},${await one(`select count(*) from public.crm_contacts where display_name = 'Ann Rbraceone'`)}`; ok(out.import === '1,1,1', 'import twice: ' + out.import);
    // page
    for (const flip of [false, true]) { const no = flip ? 9104 : 9103, A = await marked([row(1, 'R' + no, no, { name: 'Bea Rbrace' + (flip ? 'x' : 'y'), email: `rb-race-bea${no}@example.com` })]), B = `select public.agent_lead_create('{"kind":"seller","address":"${no} Rbrace Street, Rbvale","name":"Cal Rbrace${no}","email":"rb-race-cal${no}@example.com"}');`;
      r = await race(flip ? B : A, flip ? A : B); ok(!r.some(x => /deadlock/.test(x.e)), 'page: ' + r.map(x => x.e.slice(0, 200)).join(' | ')); const pl = await places(no); ok(pl === '1', `page ${no}: ${pl} places`); out['page' + (flip ? 2 : '')] = `${pl} place, ${await leadsAt(no)} lead(s)` + (r[1].c ? ', the second refused: ' + (r[1].e.match(/ERROR: +([^\n]*)/) || [])[1] : ''); }
    // person
    for (const flip of [false, true]) { const no = flip ? 9106 : 9105, em = `rb-race-dee${no}@example.com`, A = await marked([row(1, 'R' + no, no, { name: 'Dee Rbrace' + no, email: em })]), lead = await as(`select public.agent_lead_create('{"kind":"seller","address":"${no}1 Rbrace Street, Rbvale"}')->>'id';`), B = `select public.agent_lead_person('${lead}', '{"as":"main","name":"Dee Rbrace${no}","email":"${em}"}');`;
      r = await race(flip ? B : A, flip ? A : B); ok(!r.some(x => /deadlock/.test(x.e)), 'person: ' + r.map(x => x.e.slice(0, 200)).join(' | ')); const n = await one(`select count(distinct contact_id) from public.crm_contact_methods where value_norm = '${em}'`); ok(n === '1', `person ${no}: ${n} people`); out['person' + (flip ? 2 : '')] = n + ' person' + (r[1].c ? ', the second refused: ' + (r[1].e.match(/ERROR: +([^\n]*)/) || [])[1] : ''); }
    // feed
    const M = (at, st) => feed({ type: 'property', id: 'F1', said_at: at, status: st || 'Prospect', address: '9107 Rbrace Street, Rbvale', name: 'Eli Rbracefeed', email: 'rb-race-eli@example.com' });
    fine(await race(M(AT), M(AT)), 'feed twice'); out.feed = await leadsAt(9107); ok(out.feed === '1', 'feed twice: ' + out.feed);
    await psql(`insert into public.lockedon_records (kind, lockedon_id, status, stage, said_at, state, came) values ('property', 'W2', 'Appraised', 'appr', now(), 'out', 'file')`);
    for (const flip of [false, true]) { const O = M(flip ? '2026-12-20T05:00:00Z' : '2026-12-20T01:00:00Z', 'Prospect'), N = M(flip ? '2026-12-20T06:00:00Z' : '2026-12-20T02:00:00Z', 'Appraised'); fine(await race(flip ? N : O, flip ? O : N), 'feed, older and newer'); const s = await one(`select status || ' ' || stage from public.lockedon_records where lockedon_id = 'F1'`); ok(s === 'Appraised appr', 'feed, older and newer: ' + s); out['newer' + (flip ? 2 : '')] = s; }
    // undo
    for (const flip of [false, true]) { const no = flip ? 9109 : 9108, run = await as((await marked([row(1, 'R' + no, no, { name: 'Fay Rbrace' + no, email: `rb-race-fay${no}@example.com` })])).replace(/;$/, `->>'run';`)), lead = await one(`select lead_id from public.lockedon_records where lockedon_id = 'R${no}'`);
      const U = `select public.agent_lockedon_undo('${run}');`, S = `select public.agent_lead_step('${lead}', '{"title":"Rb call","due_on":"2027-01-05"}');`; r = await race(flip ? S : U, flip ? U : S);
      ok(r[0].c === 0 && r[1].c && !/deadlock/.test(r[1].e), 'undo: ' + r.map(x => x.c + ' ' + x.e.slice(0, 200)).join(' | ')); const n = await leadsAt(no); ok(n === (flip ? '1' : '0'), 'undo: leads left ' + n); out['undo' + (flip ? 2 : '')] = n + ' lead, the second refused: ' + (r[1].e.match(/ERROR: +([^\n]*)/) || [])[1]; }
    // settle
    await as(await marked([row(1, 'R9110', 9110, { status: 'Rb odd word' })])); const wid = await one(`select id from public.lockedon_records where lockedon_id = 'R9110' and state = 'check'`), S2 = `select public.agent_lockedon_settle('${wid}', '{"stage":"appr"}');`;
    r = await race(S2, S2); out.settle = await leadsAt(9110); ok(r[0].c === 0 && r[1].c && /settled already/.test(r[1].e) && out.settle === '1', 'settle: ' + out.settle + ' ' + r.map(x => x.e.slice(0, 200)).join(' | '));
    // point
    for (const flip of [false, true]) { const ad = `911${flip ? 2 : 1} Rbrace Street, Rbvale`, H = `select public.agent_map_point('{"address":"${ad}","from":"hand","lon":170.5,"lat":-45.9}');`, F = `select public.agent_map_point('{"address":"${ad}","state":"found","lon":170.6,"lat":-45.8}');`; fine(await race(flip ? F : H, flip ? H : F), 'point'); const s = await one(`select came_from || ' ' || lon from public.map_points where address = '${ad}'`); ok(s === 'hand 170.5', 'point: ' + s); out['point' + (flip ? 2 : '')] = s; }
    // later
    const old = await as(`select public.agent_lead_create('{"kind":"seller","address":"9113 Rbrace Street, Rbvale"}')->>'id';`), kept = await as(`select public.agent_lead_create('{"kind":"seller","address":"9114 Rbrace Street, Rbvale","name":"Gil Rbracekept","email":"rb-race-gil@example.com"}')->>'contact_id';`);
    const snap = `select md5(concat_ws('|', (select string_agg((to_jsonb(l) - 'updated_at')::text, '|' order by id) from public.leads l), (select string_agg((to_jsonb(c) - 'updated_at')::text, '|' order by id) from public.crm_contacts c), (select string_agg((to_jsonb(m))::text, '|' order by id) from public.crm_contact_methods m), (select string_agg(id::text, '|' order by id) from public.properties), (select string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by id) from public.crm_property_links x), (select string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by id) from public.person_links x), (select string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by id) from public.lead_people x)))`;
    const before = await one(snap), run = await as((await marked([row(1, 'R9113', 9113, { name: 'Hana Rbraceput', email: 'rb-race-hana@example.com' }), row(2, 'R9114', 9114, { name: 'Gil Rbracekept', email: 'rb-race-gil@example.com', phone: '021 000 0081', client_id: 'RC1' }), row(3, 'R9115', 9115, { name: 'Hana Rbraceput', email: 'rb-race-hana@example.com', phone: '021 000 0082' })])).replace(/;$/, `->>'run';`));
    ok(await one(`select c.display_name from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${old}'`) === 'Hana Rbraceput', 'later: the blank person was filled'); await wait(50); await as(`select public.agent_lockedon_undo('${run}');`);
    out.later = (await one(snap)) === before ? 'every row as it was' : 'NOT AS IT WAS'; ok(out.later === 'every row as it was', 'later: ' + out.later);
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
