// Race test for migration 097 (the check for doubles), on a LOCAL PostgreSQL copy only (never the live project). Two real sessions at once:
//   opposite  the same two people joined at the same moment, each way round: one join, one person left, no deadlock (20 rounds, small gaps)
//   chain     A into B while B goes into C, at once: never a join into a record that has itself gone
//   save      a join against a save on the person who goes, each one first: what Tim typed is never lost without a word
//   found     a join against a file row being added with their email: the new row is never linked to the one that went
//   removal   two homes joined while the one that goes, or the one kept, is being removed: never a join into a removed file
//   photo     two homes joined while a photo is on its way to the one that goes: it lands on the one kept, or is refused in plain words
//   goals     the same two goals joined each way round, and a step saved on one meanwhile
//   control   opposite again with both locks taken out (its own, and 083's one join at a time): it goes wrong, so the test can see it
// Run: bash onboarding/tests/data-care-build.sh, then TZ=Pacific/Auckland node onboarding/tests/doubles-race.js   (DJ_TEMPLATE names another copy, DJ_PREFIX the scratch one;
// 096 is put on first when it isn't there). Invented rows only ("Rdrace"). Named .js, not .test.js, so run-all.js doesn't run it.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.DJ_TEMPLATE || 'dj_tpl', DB = (process.env.DJ_PREFIX || 'djrace_') + process.pid, S = (c, a) => execFileSync('sudo', ['-u', 'postgres', c, ...a], { cwd: '/tmp', stdio: ['ignore', 'pipe', 'pipe'] });
const psql = sql => new Promise(res => { const p = spawn('sudo', ['-u', 'postgres', 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=verbose', '-f', '-'], { cwd: '/tmp' }); let o = '', e = '';
  p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.split('\n').filter(l => /ERROR/.test(l)).join(' ').slice(0, 300) })); p.stdin.end(sql); });
const wait = ms => new Promise(r => setTimeout(r, ms)), errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const ME = `select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000d2","email":"rdrace-agent@example.com","role":"authenticated"}', false) \\g /dev/null\n`;
const must = async sql => { const r = await psql(ME + sql); if (r.c) throw new Error(r.e || 'failed'); return r.o; };
const race = async (a, b, gap = 300) => { const x = psql(ME + a); await wait(gap); const y = psql(ME + b); return Promise.all([x, y]); };
const join = (kind, keep, go) => `select public.agent_${kind}_double_join('${keep}', '${go}', public.agent_double_get('${kind}', '${keep}', '${go}')->>'seen')->>'state'`;
// the seen mark read first, as the page does, and the join held open so the other meets it halfway
const seen = async (kind, a, b) => must(`select public.agent_double_get('${kind}', '${a}', '${b}')->>'seen'`);
const held = (kind, keep, go, s, ms) => `begin; select public.agent_${kind}_double_join('${keep}', '${go}', '${s}')->>'state'; select pg_sleep(${ms / 1000}) \\g /dev/null\ncommit;`;
let nn = 0; const id = async sql => (await must(sql)).split('\n').pop();
const person = async (name, mob, email) => { const p = await id(`insert into public.crm_contacts (display_name) values ('${name}') returning id`); await must(`insert into public.crm_contact_methods (contact_id, kind, value) values ('${p}', 'mobile', '${mob}')${email ? `, ('${p}', 'email', '${email}')` : ''};`); return p; };
const pair = async n => { nn++; const mob = '021 001 ' + String(1000 + nn), a = await person('Rdrace One' + nn, mob), b = await person('Rdrace Two' + nn, mob, `rdrace${nn}@example.com`);
  if (n) for (const p of [a, b]) { const l = await id(`insert into public.leads (kind, place, contact_id) values ('buyer', 'Rd${nn}${p === a ? 'a' : 'b'}', '${p}') returning id`); await must(`select public.lead_people_put('${l}', '${p}', 'buyer', true) \\g /dev/null\ninsert into public.person_links (contact_id, source, source_id, matched_by) values ('${p}', 'lead', '${l}', 'record');`); } return [a, b]; };
const home = async () => { nn++; const a = await id(`insert into public.properties (address) values ('${nn} Rdrace Road, Rdvale, Dunedin') returning id`), b = await id(`insert into public.properties (address) values ('${nn} Rdrace Rd, Rdvale, Dunedin') returning id`); return [a, b]; };
const live = async (...p) => +(await must(`select count(*) from public.crm_contacts where id in (${p.map(x => `'${x}'`)}) and archived_at is null`));
const bad = r => r.some(x => /deadlock|40P01/i.test(x.e));
(async () => {
  S('createdb', ['-T', T, DB]);
  try {
    for (const [n, fn] of [['096', 'agent_property_remove'], ['097', 'agent_doubles']]) if ((await psql(`select count(*) from pg_proc where proname = '${fn}'`)).o === '0') { const f = fs.readdirSync(path.join(__dirname, '..', 'migrations')).find(x => x.startsWith(n + '_')); const m = await psql('begin;\n' + fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8') + '\ncommit;'); if (m.c) throw new Error(n + ' did not go on: ' + m.e); }
    await must(`insert into public.agents (email, name) values ('rdrace-agent@example.com', 'Rdrace') on conflict do nothing;`);
    let r, a, b, c, s, tally = {};
    const opposite = async () => { [a, b] = await pair(true); s = await seen('person', a, b); r = await race(held('person', a, b, s, 150), held('person', b, a, s, 150), Math.floor(Math.random() * 60)); return r; };
    for (let i = 0; i < 20; i++) { await opposite(); const st = r.map(x => x.c ? (/Busy/.test(x.e) ? 'busy' : 'error') : x.o).sort().join('+'); tally[st] = (tally[st] || 0) + 1;
      const n = await live(a, b), goals = await must(`select count(*) from public.leads where contact_id in ('${a}', '${b}') and contact_id in (select id from public.crm_contacts where archived_at is null)`);
      if (n !== 1 || bad(r) || goals !== '2' || r.filter(x => x.o === 'joined').length !== 1) errs.push('opposite: ' + JSON.stringify({ st, n, goals, e: r.map(x => x.e) })); }
    out.opposite = tally;

    [a, b] = await pair(true); c = await person('Rdrace Three', '021 001 ' + String(1000 + nn)); s = await seen('person', a, b); let s2 = await seen('person', b, c);
    r = await race(held('person', b, a, s, 600), `select public.agent_person_double_join('${c}', '${b}', '${s2}')->>'state'`); out.chain = r.map(x => x.o || x.e);
    const kept = await must(`select string_agg((custom->>'joined_to' is null or exists (select 1 from public.crm_contacts z where z.id = (x.custom->>'joined_to')::uuid and z.archived_at is null))::text, ',') from public.crm_contacts x where x.id in ('${a}', '${b}', '${c}')`);
    ok(r[0].o === 'joined' && r[1].o === 'changed' && kept === 'true,true,true' && !bad(r), 'chain: ' + JSON.stringify([out.chain, kept]));

    [a, b] = await pair(true); s = await seen('person', a, b); const save = (p, t, ms) => `begin; select public.agent_contact_save('${p}', '{"notes":"${t}"}'::jsonb)->>'notes'; select pg_sleep(${ms / 1000}) \\g /dev/null\ncommit;`;
    r = await race(save(b, 'Typed first', 500), `select public.agent_person_double_join('${a}', '${b}', '${s}')->>'state'`, 200); out.save_first = r.map(x => x.o || x.e);
    ok(r[0].o === 'Typed first' && r[1].o === 'changed' && await live(a, b) === 2, 'save first: ' + JSON.stringify(out.save_first));
    s = await seen('person', a, b); r = await race(held('person', a, b, s, 500), `select public.agent_contact_save('${b}', '{"notes":"Typed second"}'::jsonb)->>'notes'`, 200); out.save_second = r.map(x => x.o || x.e);
    ok(r[0].o === 'joined' && r[1].c && /Person not found|Busy/.test(r[1].e) && /Typed first/.test(await must(`select notes from public.crm_contacts where id = '${a}'`)), 'save second: ' + JSON.stringify(out.save_second));
    [a, b] = await pair(true); s = await seen('person', a, b); r = await race(held('person', a, b, s, 500), `select public.agent_contact_save('${a}', '{"temperature":"timeframe"}'::jsonb)->>'temperature'`, 200); out.save_kept = r.map(x => x.o || x.e);
    ok(r[0].o === 'joined' && r[1].o === 'timeframe' && !bad(r), 'save on the one kept: ' + JSON.stringify(out.save_kept));

    [a, b] = await pair(false); const h = await id(`insert into public.properties (address) values ('900 Rdrace Road') returning id`), em = `rdrace${nn}@example.com`; s = await seen('person', a, b);
    r = await race(held('person', a, b, s, 700), `insert into public.property_people (property_id, position, legal_name, email) values ('${h}', 1, 'Rdrace Two${nn}', '${em}') returning id`, 250); out.found = r.map(x => x.o ? 'in' : x.e);
    const who = await must(`select x.contact_id = '${a}', (select z.archived_at is null from public.crm_contacts z where z.id = x.contact_id) from public.property_people x where x.property_id = '${h}'`); out.found_link = who; ok(!bad(r) && /\|t$/.test(who), 'found: ' + JSON.stringify([out.found, who]));

    [a, b] = await home(); s = await seen('home', a, b); let rs = await must(`select public.agent_property_removable('${b}')->>'seen'`);
    const rm = (p, x, ms) => `begin; select public.agent_property_remove('${p}', '${x}')->>'state'; select pg_sleep(${ms / 1000}) \\g /dev/null\ncommit;`;
    r = await race(rm(b, rs, 500), `select public.agent_home_double_join('${a}', '${b}', '${s}')->>'state'`, 200); out.removal_go = r.map(x => x.o || x.e); ok(r[0].o === 'removed' && r[1].o === 'gone' && !bad(r), 'removal of the one that goes: ' + JSON.stringify(out.removal_go));
    [a, b] = await home(); s = await seen('home', a, b); rs = await must(`select public.agent_property_removable('${a}')->>'seen'`);
    r = await race(rm(a, rs, 500), `select public.agent_home_double_join('${a}', '${b}', '${s}')->>'state'`, 200); out.removal_keep = r.map(x => x.o || x.e);
    ok(r[0].o === 'removed' && r[1].o === 'gone' && await must(`select public.property_is_removed('${b}')`) === 'f', 'removal of the one kept: ' + JSON.stringify(out.removal_keep));
    [a, b] = await home(); s = await seen('home', a, b); rs = await must(`select public.agent_property_removable('${a}')->>'seen'`);
    r = await race(held('home', a, b, s, 500), `select public.agent_property_remove('${a}', '${rs}')->>'state'`, 200); out.removal_after = r.map(x => x.o || x.e); ok(r[0].o === 'joined' && /removed|changed/.test(r[1].o) && !bad(r), 'removal after a join: ' + JSON.stringify(out.removal_after));
    [a, b] = await home(); s = await seen('home', a, b); r = await race(held('home', a, b, s, 300), held('home', b, a, s, 10), 20); out.homes_opposite = r.map(x => x.o || x.e);
    ok(r.filter(x => x.o === 'joined').length === 1 && !bad(r) && await must(`select count(*) from public.record_shelf where record_id in ('${a}', '${b}')`) === '1', 'homes the opposite way round: ' + JSON.stringify(out.homes_opposite));

    const pic = p => `insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values ('${p}', 'Photo', 'p.jpg', 'properties/${p}/photos/p.jpg', 'property-files', 'uploaded', 'rdrace-agent@example.com') returning 'in'`;
    [a, b] = await home(); s = await seen('home', a, b); r = await race(held('home', a, b, s, 500), pic(b), 200); out.photo_after = r.map(x => x.o || x.e); let lost = await must(`select count(*) from public.property_documents where property_id = '${b}'`);
    ok(r[0].o === 'joined' && lost === '0' && /was joined to/.test(r[1].e), 'a photo after the join began: ' + JSON.stringify([out.photo_after, lost]));
    [a, b] = await home(); s = await seen('home', a, b); r = await race(`begin; ${pic(b)}; select pg_sleep(0.5) \\g /dev/null\ncommit;`, `select public.agent_home_double_join('${a}', '${b}', '${s}')->>'state'`, 200); out.photo_before = r.map(x => x.o || x.e); ok(r[0].o === 'in' && r[1].o === 'changed', 'a photo just before the join: ' + JSON.stringify(out.photo_before));

    const goals = async () => { nn++; const p = await person('Rdrace Goal' + nn, '021 001 ' + String(1000 + nn)); const g = []; for (const i of [1, 2]) { const l = await id(`insert into public.leads (kind, place, contact_id) values ('buyer', 'Rdg${nn}', '${p}') returning id`); await must(`select public.lead_people_put('${l}', '${p}', 'buyer', true) \\g /dev/null`); g.push(l); } return g; };
    tally = {}; for (let i = 0; i < 8; i++) { [a, b] = await goals(); s = await seen('goal', a, b); r = await race(held('goal', a, b, s, 100), held('goal', b, a, s, 100), Math.floor(Math.random() * 40)); const st = r.map(x => x.o || x.e).sort().join('+'); tally[st] = (tally[st] || 0) + 1;
      if (bad(r) || await must(`select count(*) from public.leads where id in ('${a}', '${b}') and status = 'open'`) !== '1') errs.push('goals: ' + st); } out.goals_opposite = tally;
    [a, b] = await goals(); s = await seen('goal', a, b); r = await race(`begin; insert into public.crm_tasks (title, lead_id) values ('Rd step', '${b}') returning 'in'; select pg_sleep(0.5) \\g /dev/null\ncommit;`, `select public.agent_goal_double_join('${a}', '${b}', '${s}')->>'state'`, 200); out.goal_step = r.map(x => x.o || x.e); ok(r[0].o === 'in' && r[1].o === 'changed', 'a step saved meanwhile: ' + JSON.stringify(out.goal_step));

    await must(`create or replace function public.double_take(p_kind text, p_keep uuid, p_go uuid) returns void language plpgsql as $$ begin end $$;
      do $$ declare d text := pg_get_functiondef('public.agent_person_double_join(uuid,uuid,text)'::regprocedure); n text; begin n := replace(d, 'perform pg_advisory_xact_lock(hashtext(''person-same''));', ''); if n = d then raise exception 'no person-same lock to take out'; end if; execute n; end $$;`); let wrong = 0;
    for (let i = 0; i < 6; i++) { await opposite(); if (await live(a, b) !== 1 || r.some(x => x.c) || r.filter(x => x.o === 'joined').length !== 1) wrong++; } out.control_wrong = wrong + ' of 6'; ok(wrong > 0, 'the control saw nothing go wrong');
  } catch (e) { errs.push(String(e.message)); } finally { try { S('dropdb', ['--if-exists', DB]); } catch (e) { errs.push('left ' + DB); } }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
