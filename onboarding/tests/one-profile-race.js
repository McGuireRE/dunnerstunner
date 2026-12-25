// Race test for migrations 105 and 106, on a LOCAL PostgreSQL only (never the live project): two or more real sessions at the same moment.
//   lead    "I've connected" undone (agent_person_lead) while another tap holds a goal and then writes its person (the order agent_lead_person and
//           agent_lead_people_add take them in), each way round. Both must land, with no deadlock.
//   ticked  the same with a reminder held first instead of the goal.
//   busy    that tap holds the goal longer than the tries: agent_person_lead answers "That was busy for a moment" with nothing kept, then lands.
//   picture agent_profile_picture on the person against the same tap.
//   storm   60 taps at once on one person and home (connect, undo, a goal added to, both pictures): no deadlock, and one sensible state after.
//   control a copy of agent_person_lead with plain waiting locks must deadlock, to show the test would see one.
// Makes a scratch database from op_tpl (tests/one-profile-build.sh), applies 105 and 106. Made-up people only. Nothing is emailed or texted.
// Run: node onboarding/tests/one-profile-race.js   (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'oprace_' + process.pid, S = ['-u', 'postgres'], M = path.join(__dirname, '..', 'migrations'), errs = []; let n = 0;
const ok = (c, m) => { n++; if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const psql = sql => new Promise(res => { const p = spawn('sudo', [...S, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e })); p.stdin.end(sql); });
const AGENT = `do $a$ begin perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, false); end $a$;\n`;
const one = async sql => { const r = await psql(AGENT + sql); if (r.c) throw new Error(sql + ': ' + r.e); return r.o; };
const race = async (a, b, gap = 300) => { const x = psql(AGENT + a); await wait(gap); return Promise.all([x, psql(AGENT + b)]); };
const dead = rs => rs.some(r => /deadlock/i.test(r.e)), clean = rs => rs.every(r => r.c === 0);
(async () => {
  execFileSync('sudo', [...S, 'createdb', '-T', 'op_tpl', DB], { cwd: '/tmp' });
  try {
    const up = await psql('begin;\n' + ['105_one_profile.sql', '106_profile_pictures.sql'].map(f => fs.readFileSync(path.join(M, f), 'utf8')).join('\n') + '\ncommit;'); if (up.c) throw new Error(up.e);
    const make = async i => { const r = JSON.parse(await one(`select public.agent_lead_create('{"kind":"seller","address":"${i} Rbop Race Road, Dunedin","name":"Rbop Race ${i}"}');`)); return { lead: r.id, who: r.person.contact_id, home: await one(`select property_id from public.leads where id = '${r.id}';`) }; };
    const tap = (p, hold) => `begin; select 1 from public.leads where id = '${p.lead}' for update; select pg_sleep(${hold}); update public.crm_contacts set notes = 'Rbop note' where id = '${p.who}'; commit;`;
    const slowBack = (p, fn = 'agent_person_lead') => `begin; select public.${fn}('${p.who}'); select pg_sleep(0.8); commit;`;
    const state = async p => one(`select c.relationship || ',' || coalesce(c.notes, '') || ',' || (l.connected_at is null) from public.crm_contacts c join public.leads l on l.id = '${p.lead}' where c.id = '${p.who}';`);
    let p = await make(1); await one(`select public.agent_person_connect('${p.who}');`);
    let r = await race(tap(p, 0.8), `select public.agent_person_lead('${p.who}');`); ok(clean(r) && await state(p) === 'lead,Rbop note,true', 'lead, the tap first: ' + r.map(x => x.e).join('') + await state(p));
    p = await make(2); await one(`select public.agent_person_connect('${p.who}');`);
    r = await race(slowBack(p), tap(p, 0)); ok(clean(r) && await state(p) === 'lead,Rbop note,true', 'lead, undo first: ' + r.map(x => x.e).join('') + await state(p));
    p = await make(3); await one(`select public.agent_person_connect('${p.who}');`);
    r = await race(tap(p, 4), `select public.agent_person_lead('${p.who}');`); ok(r[0].c === 0 && /That was busy for a moment/.test(r[1].e) && /^contact,Rbop note,false/.test(await state(p)), 'busy: ' + r[1].e + await state(p));
    await one(`select public.agent_person_lead('${p.who}');`); ok(/^lead/.test(await state(p)), 'busy, then again');
    p = await make(7); await one(`select public.agent_person_connect('${p.who}');`); await one(`insert into public.crm_tasks (title, due_at, lead_id, contact_id, source) values ('Rbop reminder', now(), '${p.lead}', '${p.who}', 'report_trail:30');`);
    r = await race(`begin; select 1 from public.crm_tasks where lead_id = '${p.lead}' for update; select pg_sleep(0.8); update public.crm_contacts set notes = 'Rbop note' where id = '${p.who}'; commit;`, `select public.agent_person_lead('${p.who}');`); ok(clean(r) && await state(p) === 'lead,Rbop note,true', 'a reminder being ticked: ' + r.map(x => x.e).join('') + await state(p));
    p = await make(4); r = await race(tap(p, 0.8), `select public.agent_profile_picture('${p.who}', null, 'header', '{"none":true}');`); ok(clean(r) && await one(`select picture_look->'header' ? 'none' from public.crm_contacts where id = '${p.who}';`) === 't', 'picture: ' + r.map(x => x.e).join(''));
    p = await make(5); const acts = [`select public.agent_person_connect('${p.who}');`, `select public.agent_person_lead('${p.who}');`, `select public.agent_lead_people_add('${p.lead}', '{"name":"Rbop Helper","part":"neighbour"}');`,
      `select public.agent_profile_picture('${p.who}', null, 'header', '{"none":true}');`, `select public.agent_profile_picture(null, '${p.home}', 'circle', '{"none":true}');`, `select public.agent_home_profile('${p.home}');`];
    for (let k = 0; k < 5; k++) { const rs = await Promise.all(Array.from({ length: 12 }, (_, i) => psql(AGENT + acts[i % acts.length]))); ok(!dead(rs), 'storm: a deadlock'); const other = rs.filter(x => x.c && !/busy/i.test(x.e)); ok(!other.length, 'storm: ' + other.map(x => x.e).join('')); }
    ok(await one(`select (c.relationship = 'lead') = (l.connected_at is null) and (c.relationship = 'lead') = (c.contact_since is null) from public.crm_contacts c join public.leads l on l.id = '${p.lead}' where c.id = '${p.who}';`) === 't', 'storm: the person and their goal disagree: ' + await state(p));
    // the control
    const def = (await one(`select pg_get_functiondef('public.agent_person_lead(uuid, jsonb)'::regprocedure);`)).replace('public.agent_person_lead(', 'public.rbop_plain(').replace(/ nowait/g, '').replace('for update;', 'for update; perform pg_sleep(0.6);'); ok(/pg_sleep\(0\.6\)/.test(def), 'the control isn\'t made'); await one(def + ';');
    p = await make(6); await one(`select public.agent_person_connect('${p.who}');`); r = await race(tap(p, 0.8), `select public.rbop_plain('${p.who}');`); ok(dead(r), 'the control didn\'t deadlock, so this test proves nothing');
  } finally { execFileSync('sudo', [...S, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(errs.length ? 'FAILED ' + JSON.stringify(errs, null, 1) : 'ok, ' + n + ' checks'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
