// Race test for migration 085 (Contact chips), on a LOCAL PostgreSQL stand-in only (never the live project). Two real sessions at the
// same moment, each case on its own invented people and places. agent_met_save takes a person already on record without waiting
// (contact_take), so it never waits on a person's row while it holds the address, the name or the key.
//   key      the same meeting sent twice at once (a kept copy and a second tap): the second waits on the key's lock and gets the first's
//            answer; one touch, one person, one lead.
//   key_new  the same, for a Might sell with no name (the person made by hand): one lead, one person.
//   name     two different meetings with one name at one address at once: one person, two touches, never two records.
//   same     "Same person" on a question while a second meeting finds the record being joined, each way round: the meeting ends on a
//            record that is not archived, and one record of them is left.
//   order    a session that holds the person and then wants the address, while a meeting holds the address and wants the person: no
//            deadlock; the meeting says "Busy, try again" with nothing kept, the other lands, and the meeting then lands with the same key.
//   two      (review 1) one name at one address with two different numbers at once: two people, and the second asks.
//   join     (review 1) "Same person" while a session holds the newer record's lead and then wants the person: no deadlock, both land.
//   file     (review 2) "Same person" on a property file's question about someone also met, while the file is saving that person's row (it
//            holds the row, then its trigger wants the question): no deadlock; the file saves, the answer says "Busy, try again" with nothing moved
//            and the question still there, and the next tap joins them.
//   no       (review 3) "Same person" on quick capture's own question, where only the record he already had was met and the newer one said no at
//            an address both have, while another tap holds that address and then wants the person: no deadlock; the tap lands, and the join does too, with
//            the no, now or (after "Busy, try again" with nothing moved) at the next tap.
// Controls: "join" and "file" with met_join_take put back to waiting locks deadlock, and so does "no" without contact_take.
// Control (to show the test sees a deadlock when there is one): "order" with contact_take put back to a plain waiting lock deadlocks.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default cc078: tests/contact-chips-standin.sql says how it is built), applies
// 085, then invented rows (Rcbrace names, 021 000 08xx numbers). Nothing is sent.
// Run: TZ=Pacific/Auckland node onboarding/tests/contact-chips-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'cc078', DB = 'ccrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], controls: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const dl = rs => rs.some(r => /deadlock/i.test(r.e));
const race = async (first, second, gap) => { const a = psql(first); await wait(gap || 300); const b = psql(second); return Promise.all([a, b]); };
const last = r => r.o.split('\n').pop(), res = r => ({ c: r.c, o: last(r).slice(0, 160), e: r.e.slice(0, 200) });
const copyFn = async (sig, name, edits) => {
  let def = (await psql(`select pg_get_functiondef('${sig}'::regprocedure)`)).o;
  def = def.replace(sig.slice(0, sig.indexOf('(')) + '(', 'public.' + name + '(');
  for (const [from, to] of edits) { if (!def.includes(from)) throw new Error(name + ': not found: ' + from); def = def.split(from).join(to); }
  const r = await psql(def + ';'); if (r.c) throw new Error(name + ': ' + r.e);
};
const met = (fn, p) => `${AGENT} select public.${fn}('${JSON.stringify(p).replace(/'/g, "''")}'::jsonb);`;
const J = r => { try { return JSON.parse(last(r)); } catch (_) { return {}; } };

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '085_contact_chips.sql'), 'utf8'));
    if (m.c) throw new Error('085 did not apply: ' + m.e);
    const q1 = async s => { const r = await psql(s); if (r.c) throw new Error(r.e); return r.o; };
    const END = "  return public.met_answer(tid) || jsonb_build_object('already_saved', false);";
    await copyFn('public.agent_met_save(jsonb)', 'rc_met_slow', [[END, '  perform pg_sleep(0.8);\n' + END]]);
    await copyFn('public.agent_met_save(jsonb)', 'rc_met_ctl', [['perform public.contact_take(cid, false);', 'perform 1 from public.crm_contacts where id = cid for update;']]);
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rc_resolve_slow', [['  if mt or mk then return (select', '  perform pg_sleep(0.8);\n  if mt or mk then return (select']]);

    // ── one key, twice at once ──
    let p = { client_key: 'rc-race-key-1', how: 'Door knock', who: 'Neighbour', name: 'Rcbrace One', address: '1 Rcbrace Street, Rbvale', phone: '021 000 0801' };
    let rs = await race(met('rc_met_slow', p), met('agent_met_save', p));
    let rec = { case: 'key', first: res(rs[0]), second: res(rs[1]), after: await q1(`select (select count(*) from public.crm_communications where client_key = 'rc-race-key-1') || '|' || (select count(*) from public.crm_contacts where display_name = 'Rcbrace One')`) };
    ok(!dl(rs) && !rs[0].c && !rs[1].c && J(rs[1]).already_saved === true && J(rs[0]).id === J(rs[1]).id && rec.after === '1|1', 'key: ' + JSON.stringify(rec)); out.cases.push(rec);
    p = { client_key: 'rc-race-key-2', how: 'Door knock', who: 'Might sell', address: '2 Rcbrace Street, Rbvale' };
    rs = await race(met('rc_met_slow', p), met('agent_met_save', p));
    rec = { case: 'key_new', first: res(rs[0]), second: res(rs[1]), after: await q1(`select (select count(*) from public.leads where client_key = 'rc-race-key-2') || '|' || (select count(*) from public.lead_people lp join public.leads l on l.id = lp.lead_id where l.client_key = 'rc-race-key-2')`) };
    ok(!dl(rs) && !rs[0].c && !rs[1].c && J(rs[1]).already_saved === true && J(rs[0]).lead_id === J(rs[1]).lead_id && rec.after === '1|1', 'key_new: ' + JSON.stringify(rec)); out.cases.push(rec);

    // ── one name at one address, two meetings at once ──
    const pn = k => ({ client_key: k, how: 'Door knock', who: 'Neighbour', name: 'Rcbrace Three', address: '3 Rcbrace Street, Rbvale' });
    rs = await race(met('rc_met_slow', pn('rc-race-key-3a')), met('agent_met_save', pn('rc-race-key-3b')));
    rec = { case: 'name', first: res(rs[0]), second: res(rs[1]), after: await q1(`select (select count(*) from public.crm_contacts where display_name = 'Rcbrace Three') || '|' || (select count(*) from public.crm_communications where client_key like 'rc-race-key-3%') || '|' || (select count(*) from public.properties where address = '3 Rcbrace Street, Rbvale')`) };
    ok(!dl(rs) && !rs[0].c && !rs[1].c && J(rs[0]).contact_id === J(rs[1]).contact_id && rec.after === '1|2|1', 'name: ' + JSON.stringify(rec)); out.cases.push(rec);

    // ── "Same person", while another meeting finds the record being joined ──
    for (const [k, way] of [['4', 'answer first'], ['5', 'meeting first']]) {
      const a = J(await psql(met('agent_met_save', { how: 'Event', who: 'Just met', name: 'Rcbrace ' + k, phone: '021 000 081' + k })));
      const b = J(await psql(met('agent_met_save', { how: 'Door knock', who: 'Neighbour', name: 'Rcbrace ' + k, phone: '021 000 081' + k, address: k + ' Rcbrace Lane, Rbvale' })));
      const link = await q1(`select id from public.person_links where source = 'met' and source_id = '${b.id}'`);
      const again = { client_key: 'rc-race-same-' + k, how: 'Phone call', who: 'Just met', name: 'Rcbrace ' + k, address: k + ' Rcbrace Lane, Rbvale' };
      const ans = fn => `${AGENT} select public.${fn}('${link}', true)->>'contact_id';`;
      rs = way === 'answer first' ? await race(ans('rc_resolve_slow'), met('agent_met_save', again)) : await race(met('rc_met_slow', again), ans('agent_person_link_resolve'));
      rec = { case: 'same, ' + way, first: res(rs[0]), second: res(rs[1]), after: await q1(`select coalesce((select c.archived_at is null from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id join public.crm_contacts c on c.id = x.contact_id where m.client_key = 'rc-race-same-${k}')::text, 'none') || '|' || (select count(*) from public.crm_contacts where display_name = 'Rcbrace ${k}' and archived_at is null)`) };
      ok(!dl(rs) && !rs[0].c && !rs[1].c && rec.after === 'true|1' && a.contact_id !== b.contact_id, 'same, ' + way + ': ' + JSON.stringify(rec)); out.cases.push(rec);
    }

    // ── one name at one address with two different numbers, at once: two people, and a question (review 1) ──
    const two = (k, ph, who) => ({ client_key: k, how: 'Door knock', who, name: 'Rcbtwo', address: '8 Rcbrace Street, Rbvale', phone: ph });
    rs = await race(met('rc_met_slow', two('rc-race-two-a', '021 000 0821', 'Neighbour')), met('agent_met_save', two('rc-race-two-b', '021 000 0822', 'Might sell')));
    rec = { case: 'two numbers', first: res(rs[0]), second: res(rs[1]), after: await q1(`select (select count(*) from public.crm_contacts where display_name = 'Rcbtwo') || '|' || (select count(*) from public.properties where address = '8 Rcbrace Street, Rbvale')`) };
    ok(!dl(rs) && !rs[0].c && !rs[1].c && J(rs[1]).doubt_contact === J(rs[0]).contact_id && J(rs[1]).new_person === true && rec.after === '2|1', 'two numbers: ' + JSON.stringify(rec)); out.cases.push(rec);

    // ── "Same person", while a lead screen holds the newer record's lead and then wants the person (review 1: their leads go across too) ──
    await copyFn('public.met_join_take(uuid,uuid)', 'rc_take_ctl', [[' nowait', '']]);
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rc_resolve_ctl', [['public.met_join_take(', 'public.rc_take_ctl(']]);
    for (const [fn, k] of [['agent_person_link_resolve', '9'], ['rc_resolve_ctl', '0']]) {
      const a = J(await psql(met('agent_met_save', { how: 'Event', who: 'Just met', name: 'Rcblead' + k, phone: '021 000 083' + k }))), b = J(await psql(met('agent_met_save', { how: 'Event', who: 'Just met', name: 'Rcblead' + k, phone: '021 000 083' + k })));
      const link = await q1(`select id from public.person_links where source = 'met' and source_id = '${b.id}'`), lead = J(await psql(met('agent_lead_create', { kind: 'buyer', contact_id: b.contact_id, place: 'Rbvale' }))).id;
      const other = `begin; ${AGENT.replace(', false)', ', true)')} update public.leads set notes = 'rc' where id = '${lead}'; select pg_sleep(0.8); update public.crm_contacts set notes = 'rc' where id = '${b.contact_id}'; commit; select 'other saved';`;
      rs = await race(other, `${AGENT} select public.${fn}('${link}', true)->>'contact_id';`);
      rec = { case: 'join against a lead screen', fn, other: res(rs[0]), mine: res(rs[1]) };
      if (fn === 'rc_resolve_ctl') { ok(dl(rs), 'control join: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      rec.after = await q1(`select (select archived_at is not null from public.crm_contacts where id = '${b.contact_id}') || '|' || (select contact_id = '${a.contact_id}' from public.leads where id = '${lead}')`);
      ok(!dl(rs) && !rs[0].c && !rs[1].c && rec.after === 'true|true', 'join against a lead screen: ' + JSON.stringify(rec)); out.cases.push(rec);
    }

    // ── "Same person" on a file's question about someone also met, while the file saves their row (review 2) ──
    for (const [fn, k] of [['agent_person_link_resolve', '1'], ['rc_resolve_ctl', '2']]) {
      const pids = (await q1(`insert into public.properties (address) values ('${k}0 Rcbrace Road, Rbvale'), ('${k}1 Rcbrace Road, Rbvale') returning id`)).split('\n');
      const pp = (pid, name) => q1(`insert into public.property_people (property_id, legal_name, email, role, position) values ('${pid}', '${name}', 'rcbfile${k}@example.test', 'owner', 1) returning id || ' ' || contact_id`);
      const [, a] = (await pp(pids[0], 'Rcbfile Rbkept' + k)).split(' '), [row, b] = (await pp(pids[1], 'Rcbnewer Rbmet' + k)).split(' ');
      const link = await q1(`select id from public.person_links where source = 'property_people' and source_id = '${row}' and doubt_contact_id = '${a}'`), m1 = J(await psql(met('agent_met_save', { how: 'Door knock', who: 'Neighbour', name: 'Rcbnewer Rbmet' + k, property_id: pids[1] })));
      const other = `begin; select 1 from public.property_people where id = '${row}' for update; select pg_sleep(0.8); update public.property_people set phone = '03 000 084${k}' where id = '${row}'; commit; select 'other saved';`;
      rs = await race(other, `${AGENT} select public.${fn}('${link}', true)->>'contact_id';`);
      rec = { case: 'join against the file', fn, met_on_it: m1.contact_id === b, other: res(rs[0]), mine: res(rs[1]) };
      if (fn === 'rc_resolve_ctl') { ok(dl(rs), 'control file: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      const after = () => q1(`select (select archived_at is not null from public.crm_contacts where id = '${b}') || '|' || (select contact_id = '${a}' and phone = '03 000 084${k}' from public.property_people where id = '${row}') || '|' || (select count(*) from public.person_links where contact_id = '${b}')`);
      rec.after = [await after()]; const again = await psql(`${AGENT} select public.${fn}('${link}', true)->>'contact_id';`); rec.after.push(await after());
      ok(!dl(rs) && !rs[0].c && /Busy, try again/.test(rs[1].e) && !again.c && rec.met_on_it && rec.after[0] === 'false|false|2' && rec.after[1] === 'true|true|0', 'join against the file: ' + JSON.stringify(rec)); out.cases.push(rec);
    }

    // ── only the kept record was met: the no that comes across, against a tap that holds the address and then wants the person (review 3) ──
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rc_resolve_ctl2', [['perform public.contact_take(target, false);', '']]);
    for (const [fn, k] of [['agent_person_link_resolve', '5'], ['rc_resolve_ctl2', '6']]) {
      const who = { name: 'Rcbno' + k, phone: '021 000 085' + k }, a = J(await psql(met('agent_met_save', { how: 'Event', who: 'Just met', ...who }))).contact_id, l = J(await psql(met('agent_lead_create', { kind: 'seller', place: 'Rbvale', ...who }))), b = l.person.contact_id;
      const em = (await q1(`insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values ('${a}', 'email', 'rcbno${k}@example.test', true, 'lead', 'given', null), ('${b}', 'email', 'rcbno${k}@example.test', true, 'lead', 'given', now()) returning id`)).split('\n')[0];
      const link = await q1(`update public.crm_contacts set marketing_consent = 'opted_in' where id = '${a}'; select id from public.person_links where source = 'lead' and source_id = '${l.id}' and doubt_contact_id = '${a}'`);
      const other = `begin; select 1 from public.crm_contact_methods where id = '${em}' for update; select pg_sleep(0.8); update public.crm_contacts set notes = 'rc' where id = '${a}'; commit; select 'other saved';`;
      rs = await race(other, `${AGENT} select public.${fn}('${link}', true)->'said'->>'emails_no';`);
      rec = { case: 'a no against a tap on the address', fn, other: res(rs[0]), mine: res(rs[1]) };
      if (fn === 'rc_resolve_ctl2') { ok(dl(rs), 'control no: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      const after = () => q1(`select (select archived_at is not null from public.crm_contacts where id = '${b}') || '|' || (select marketing_consent from public.crm_contacts where id = '${a}') || '|' || (select opted_out_at is not null from public.crm_contact_methods where id = '${em}')`);
      rec.after = [await after()]; const again = await psql(`${AGENT} select public.${fn}('${link}', true)->'said'->>'emails_no';`); rec.after.push(last(again), await after());
      ok(!dl(rs) && !rs[0].c && /Busy, try again/.test(rs[1].e) && !again.c && rec.after.join() === 'false|opted_in|false,true,true|opted_out|true', 'a no against a tap: ' + JSON.stringify(rec)); out.cases.push(rec);
    }

    // ── the person first, then the address, against a meeting that has the address first ──
    for (const fn of ['agent_met_save', 'rc_met_ctl']) {
      const n = fn === 'rc_met_ctl' ? '7' : '6', addr = n + ' Rcbrace Street, Rbvale';
      const a = J(await psql(met('agent_met_save', { how: 'Door knock', who: 'Neighbour', name: 'Rcbrace ' + n, address: addr })));
      const other = `begin; ${AGENT.replace(', false)', ', true)')} update public.crm_contacts set notes = 'rc' where id = '${a.contact_id}'; select pg_sleep(0.8); select property_id from public.lead_property_for('${addr}'); commit; select 'other saved';`;
      const mine = { client_key: 'rc-race-order-' + n, how: 'Phone call', who: 'Just met', name: 'Rcbrace ' + n, address: addr };
      rs = await race(other, met(fn, mine));
      rec = { case: 'order', fn, other: res(rs[0]), mine: res(rs[1]) };
      if (fn === 'rc_met_ctl') { ok(dl(rs), 'control order: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      const kept = await q1(`select count(*) from public.crm_communications where client_key = '${mine.client_key}'`), again = await psql(met(fn, mine));
      rec.after = [kept, res(again).c];
      ok(!dl(rs) && !rs[0].c && rs[1].c !== 0 && /Busy, try again/.test(rs[1].e) && kept === '0' && again.c === 0 && J(again).contact_id === a.contact_id, 'order: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
  } catch (e) { errs.push('crashed: ' + (e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
