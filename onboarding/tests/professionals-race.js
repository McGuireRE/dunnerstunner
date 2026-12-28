// Race test for migration 115 (Professionals), on a LOCAL PostgreSQL only (never the live project): two or more real sessions at the same moment.
//   star     one lawyer starred twice at once: one person, both told who it is.
//   key      the same Add sent twice at once: one person.
//   name     two Adds of one name, no key: the second is asked, and makes nobody.
//   join     a star or his line saved while the two people are being joined, each way round: nothing is lost and nothing deadlocks.
//   storm    60 taps at once (stars, orders in opposite directions, lines, a trade renamed): no deadlock, and one sensible state after.
//   grow     somebody who left and came back as a new register entry, taken as the same person or joined, against a register refresh, his own
//            correction, an idea ticked and a save, each way round: no deadlock, and what he typed is there after.
//   file     agents' details filed during a register refresh: it waits, then is kept as from the office it was read for.
//   control  agent_professional_make with its lock taken out makes two people of one name, to show the test would see it.
// Makes a scratch database from pro_tpl (tests/professionals-build.sh), or PR_TEMPLATE, and applies 115. Made-up people only. Nothing is emailed or texted.
// Run: node onboarding/tests/professionals-race.js   (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'prorace_' + process.pid, S = ['-u', 'postgres'], M = path.join(__dirname, '..', 'migrations'), errs = []; let n = 0;
const ok = (c, m) => { n++; if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const psql = sql => new Promise(res => { const p = spawn('sudo', [...S, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const AGENT = `do $a$ begin perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated', 'aal', 'aal2')::text, false); end $a$;\n`;
const one = async sql => { const r = await psql(AGENT + sql); if (r.c) throw new Error(sql + ': ' + r.e); return r.o; };
const race = async (a, b, gap = 300) => { const x = psql(AGENT + a); await wait(gap); return Promise.all([x, psql(AGENT + b)]); };
const slow = (sql, s = 0.8) => `begin; ${sql} select pg_sleep(${s}); commit;`, clean = rs => rs.every(r => r.c === 0), dead = rs => rs.some(r => /deadlock/i.test(r.e)), J = r => JSON.parse(r.o.split('\n').filter(x => x.startsWith('{'))[0]);
const make = (kind, id, p) => `select public.agent_professional_make('${kind}', ${id ? `'${id}'` : 'null'}, '${JSON.stringify(p)}');`;
const save = (id, p) => `select public.agent_professional_save('${id}', '${JSON.stringify(p)}');`;
(async () => {
  execFileSync('sudo', [...S, 'createdb', '-T', process.env.PR_TEMPLATE || 'pro_tpl', DB], { cwd: '/tmp' });
  try {
    const up = await psql('begin;\n' + fs.readFileSync(path.join(M, fs.readdirSync(M).find(f => /^\d{3}_professionals\.sql$/.test(f))), 'utf8') + '\ncommit;'); if (up.c) throw new Error(up.e);
    const today = await one(`select (now() at time zone 'Pacific/Auckland')::date;`);
    const batch = (list, source, rows) => `select public.agent_directory_refresh('${JSON.stringify({ format: 'mre.directory/1', list, source, full: false, gathered_on: today, rows })}');`;
    await one(batch('lawyers', 'nzls', Array.from({ length: 8 }, (_, i) => ({ name: 'Rbrace Lawyer' + 'abcdefgh'[i], firm: 'Rbrace Law', email: `l${i}.rbrace@example.com` }))));
    await one(batch('agents', 'rea', [{ name: 'Rbrace Agent', agency: 'Rbrace Realty', office: 'North', licence_number: '99911111' }]));
    const law = (await one(`select id from public.lawyers where name like 'Rbrace%' order by name;`)).split('\n'), count = nm => one(`select count(*) from public.crm_contacts where display_name = '${nm}';`);

    let r = await race(slow(make('lawyer', law[0], { starred: true })), make('lawyer', law[0], { starred: true }));
    ok(clean(r) && J(r[0]).contact_id === J(r[1]).contact_id && J(r[1]).state === 'there' && await count('Rbrace Lawyera') === '1', 'star: ' + r.map(x => x.e).join(''));
    const T = (nm, more = {}) => make('trade', null, { name: nm, trades: ['Builders'], ...more });
    r = await race(slow(T('Rbrace Key', { key: 'rbrace-key' })), T('Rbrace Key', { key: 'rbrace-key' })); ok(clean(r) && J(r[1]).state === 'there' && await count('Rbrace Key') === '1', 'key: ' + r.map(x => x.e).join(''));
    r = await race(slow(T('Rbrace Name')), T('Rbrace Name')); ok(clean(r) && J(r[1]).state === 'ask' && await count('Rbrace Name') === '1', 'name: ' + r.map(x => x.e + x.o).join(''));

    // joins: the check for doubles (same mobile), against a save on the one that goes and on the one kept
    const pair = async i => { const mk = async (nm, t) => J({ o: await one(T(nm, { trades: [t], fresh: true })) }).contact_id, a = await mk('Rbrace Pair ' + i, 'Builders'), b = await mk('Rbrace Pair ' + i, 'Painters');
      await one(`insert into public.crm_contact_methods (contact_id, kind, value) values ('${a}', 'mobile', '021 999 90${i}0'), ('${b}', 'mobile', '021 999 90${i}0');`); return { a, b }; };
    const join = p => `select public.agent_person_double_join('${p.a}', '${p.b}', public.agent_double_get('person', '${p.a}', '${p.b}')->>'seen');`, state = p => one(`select coalesce(string_agg(contact_id || ':' || array_to_string(trades, '+') || ':' || why || ':' || (starred_at is not null), ','), '') from public.professionals where contact_id in ('${p.a}', '${p.b}');`);
    let p = await pair(1); r = await race(slow(join(p)), save(p.b, { why: 'Neat' })); ok(!dead(r) && r[0].c === 0 && J(r[0]).state === 'joined' && (r[1].c === 0 || /Person not found|Busy/.test(r[1].e)) && await state(p) === `${p.a}:Builders+Painters::false`, 'join, then a save on the one that goes: ' + r.map(x => x.e).join('') + await state(p));
    p = await pair(2); r = await race(slow(save(p.b, { why: 'Neat', starred: true })), join(p)); ok(!dead(r) && r[0].c === 0 && (await state(p)).includes('Neat:true'), 'a save, then the join: ' + r.map(x => x.e).join('') + await state(p));
    if (J({ o: r[1].o || '{}' }).state === 'changed') await one(join(p)); ok(await state(p) === `${p.a}:Builders+Painters:Neat:true`, 'and joined with it: ' + await state(p));
    p = await pair(3); r = await race(slow(join(p)), save(p.a, { why: 'Tidy' })); ok(!dead(r) && clean(r) && await state(p) === `${p.a}:Builders+Painters:Tidy:false`, 'join, then a save on the one kept: ' + r.map(x => x.e).join('') + await state(p));
    p = await pair(4); r = await race(slow(save(p.a, { why: 'Tidy' }), 4), join(p)); ok(r[0].c === 0 && /Busy, try again/.test(r[1].e) && (await state(p)).split(',').length === 2, 'held too long: Busy, nothing kept: ' + r[1].e);

    // the storm
    const ids = []; for (const l of law.slice(1)) ids.push(J({ o: await one(make('lawyer', l, { starred: true })) }).contact_id);
    ids.push(J({ o: await one(T('Rbrace Storm', { starred: true })) }).contact_id); const arr = x => `array['${x.join("','")}']::uuid[]`, rev = [...ids].reverse();
    const acts = [`select public.agent_professional_order(${arr(ids)});`, `select public.agent_professional_order(${arr(rev)});`, save(ids[0], { starred: false }), save(ids[0], { starred: true }), save(ids[7], { why: 'Good' }), make('lawyer', law[1], { starred: true }),
      `select public.agent_trade_rename('Builders', 'Rbrace makers');`, `select public.agent_trade_rename('Rbrace makers', 'Builders');`, `select public.agent_contact_save('${ids[2]}', '{"notes":"x"}');`, 'select 1 from public.agent_professionals();', save(ids[7], { trades: ['Builders', 'Roofers'] }), `select public.agent_person_archive('${ids[3]}'); select public.agent_person_restore('${ids[3]}');`];
    for (let k = 0; k < 5; k++) { const rs = await Promise.all(Array.from({ length: 12 }, (_, i) => psql(AGENT + acts[(i + k) % acts.length]))); ok(!dead(rs), 'storm: a deadlock'); const other = rs.filter(x => x.c && !/busy|Already archived|not archived|Person not found|You already have/i.test(x.e)); ok(!other.length, 'storm: ' + other.map(x => x.e).join(' | ').slice(0, 400)); }
    ok(await one(`select count(*) || ',' || count(distinct lawyer_id) from public.professionals where lawyer_id is not null;`) === '8,8', 'storm: one row a lawyer');

    // a register entry that has gone and its new one: made one person, or joined, while the directory is being changed
    const grow = async (i, joined) => { const nm = 'Rbrace Grow ' + String.fromCharCode(97 + i), add = em => one(`insert into public.lawyers (name, email, source, first_seen, last_seen) values ('${nm}', '${em}', 'nzls', current_date - 1, current_date - 1) returning id;`);
      const a = await add(`g${i}.rbrace@example.com`), who = J({ o: await one(make('lawyer', a, { starred: true, fresh: true })) }).contact_id; await one(`select public.agent_directory_correct('lawyer', '${a}', 'phone', '"021 999 77${10 + i}"');`);
      await one(`insert into public.lawyer_area_ideas (lawyer_id, area, page_url, read_on, filed_by) values ('${a}', 'Tax', 'https://a.example.com', current_date - 1, 'x');`); await one(`update public.lawyers set gone_at = now() where id = '${a}';`); const b = await add(`h${i}.rbrace@example.com`);
      const other = joined ? J({ o: await one(make('lawyer', b, { fresh: true })) }).contact_id : null, idea = await one(`select id from public.lawyer_area_ideas where lawyer_id = '${a}';`); return { nm, a, b, who, i, act: joined ? `select 1 from public.crm_contacts where id in ('${who}', '${other}') order by id for update; select public.person_join_carry('${who}', '${other}');` : make('lawyer', b, { contact: who }), idea }; };
    const other = [g => batch('lawyers', 'nzls', [{ name: g.nm, firm: 'Rbrace New Law', email: `h${g.i}.rbrace@example.com` }]), g => `select public.agent_directory_correct('lawyer', '${g.b}', 'areas', '["Family"]');`, g => `select public.agent_area_idea('${g.idea}', true);`, g => save(g.who, { why: 'Good' })];
    for (let i = 0; i < 16; i++) { const g = await grow(i, i & 1), o = other[(i >> 1) & 3](g); r = await (i & 8 ? race(slow(o), slow(g.act, 0)) : race(slow(g.act), o)); const first = i & 8 ? r[1] : r[0];
      ok(!dead(r) && first.c === 0 && await one(`select (e->>'phone') || '|' || (e->>'starred') from jsonb_array_elements(public.agent_professionals()->'rows') e where e->>'lawyer_id' = '${g.b}';`) === `021 999 77${10 + i}|true`, `grow ${i}: ` + r.map(x => x.e).join('')); }

    // agents' details during a refresh that moves them
    const ag = await one(`select id from public.licensees where name = 'Rbrace Agent';`);
    const north = await one(`select agency_id from public.licensees where id = '${ag}';`); await one(`select public.agent_professional_site('example.com', true, '${today}', '');`);
    r = await race(slow(batch('agents', 'rea', [{ name: 'Rbrace Agent', agency: 'Rbrace Realty', office: 'South', licence_number: '99911111' }])), `select public.agent_details_file('${JSON.stringify({ format: 'mre.agents/1', rows: [{ licensee_id: ag, agency_id: north, phone: '021 999 9500', page: 'https://rbrace.example.com', read_on: today }] })}');`);
    ok(clean(r) && await one(`select e->>'office' || '|' || (e->>'phone') || '|' || (e->'details'->>'was_at') from jsonb_array_elements(public.agent_professionals()->'rows') e where e->>'licensee_id' = '${ag}';`) === 'South||Rbrace Realty, North', 'file: ' + r.map(x => x.e).join(''));

    // the control
    const def = (await one(`select pg_get_functiondef('public.agent_professional_make(text, uuid, jsonb)'::regprocedure);`)).replace('public.agent_professional_make(', 'public.rb_nolock(').replace(/perform pg_advisory_xact_lock\(hashtext\('public.professionals'\)\);/, ''); if (/xact_lock\(hashtext\('public\.prof/.test(def)) throw new Error('the control still locks'); await one(def);
    const C = `select public.rb_nolock('trade', null, '{"name":"Rbrace Control","trades":["Builders"]}');`; await race(slow(C), C); ok(await count('Rbrace Control') === '2', 'the control didn\'t show the fault, so this test proves nothing');
  } finally { execFileSync('sudo', [...S, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(errs.length ? 'FAILED ' + JSON.stringify(errs, null, 1) : 'ok, ' + n + ' checks'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
