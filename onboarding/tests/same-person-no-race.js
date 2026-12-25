// Race test for migration 083 ("Same person" never loses a no), on a LOCAL PostgreSQL stand-in only (never the live project). Two real
// sessions at the same moment, each case on its own invented people. person_carry_no takes both records without waiting (contact_take).
//   tap     "Same person" on a lead's question, the newer one opted out at an address both have, while another tap holds that address on
//           the kept record and then wants the person: no deadlock; the tap lands, the join answers "Busy, try again" with nothing moved,
//           and the next tap joins them with the no.
//   late    "Same person" while Tim's No is being saved on the newer record (held 0.8 s, then kept): the join waits its turn and the no
//           comes across, though the join began before it was saved.
//   two     two newer records joined to one kept record at once, both with a no: both land, one line in their history.
//   question  a chain: C's question names B, B's names A, C said no. "Same person" on B while something holds C's question and then wants B:
//           no deadlock, the join waits its turn. Held longer than the tries: "Busy, try again" with nothing moved, and the next tap lands.
//   chain   the two real taps at once, from files and from leads, each one first: both land, and the no is on A whichever way round.
//   mutual  each record's question names the other, both on one goal, both tapped at once, also crossing: one is answered, and one record is kept.
//   pair    the same on two goals, at the very same moment: one lands, the other says it is answered; never a deadlock. And while a
//           save that already points at the kept person goes on to change them: both land.
// Controls, with the takes left out of a copy: "tap" and "question" deadlock, and "late" loses the no. With the three updates of the
// questions left out: "chain" loses the no, and "mutual" archives both records. Without the one-at-a-time line, "pair" and the
// crossing "mutual" deadlock. With both people taken early by contact_take, the save deadlocks.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default spno078: tests/text-signup-race.js's chain, with 078 applied), applies
// 083, then invented rows (Rnrace names, rnrace...@example.test). Nothing is sent.
// Run: TZ=Pacific/Auckland node onboarding/tests/same-person-no-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'spno078', DB = 'spnorace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], controls: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const dl = rs => rs.some(r => /deadlock/i.test(r.e));
const race = async (first, second, gap) => { const a = psql(first); await wait(gap || 300); const b = psql(second); return Promise.all([a, b]); };
const last = r => r.o.split('\n').pop(), res = r => ({ c: r.c, o: last(r).slice(0, 160), e: r.e.split('\n')[0].slice(0, 200) });
const copyFn = async (sig, name, edits) => {
  let def = (await psql(`select pg_get_functiondef('${sig}'::regprocedure)`)).o;
  def = def.replace(sig.slice(0, sig.indexOf('(')) + '(', 'public.' + name + '(');
  for (const [from, to] of edits) { if (!def.includes(from)) throw new Error(name + ': not found: ' + from); def = def.split(from).join(to); }
  const r = await psql(def + ';'); if (r.c) throw new Error(name + ': ' + r.e);
};
const join = (fn, link) => `${AGENT} select coalesce(public.${fn}('${link}', true)->'said'->>'emails_no', 'nothing said');`;

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '083_same_person_no.sql'), 'utf8'));
    if (m.c) throw new Error('083 did not apply: ' + m.e);
    const q1 = async s => { const r = await psql(s); if (r.c) throw new Error(r.e); return r.o; };
    await copyFn('public.person_carry_no(uuid,uuid)', 'rn_carry_ctl', [['perform public.contact_take(p_dup, true);', ''], ['perform public.contact_take(p_target, false);', '']]);
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rn_resolve_ctl', [['public.person_carry_no(', 'public.rn_carry_ctl(']]);
    const src = (await q1(`select prosrc from pg_proc where oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure`)).split('\n'), i0 = src.findIndex(x => x.includes('for i in 1 .. 8 loop   -- 083')), i1 = src.findIndex(x => x.includes('end loop;   -- 083'));
    if (i0 < 0 || i1 < i0) throw new Error('the take of the questions was not found');
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rn_notake_ctl', [[src.slice(i0, i1 + 1).join('\n') + '\n', '']]);
    const ups = src.filter(x => /^\s*update public\.person_links set .*where doubt_contact_id = l\.contact_id.*-- 083/.test(x)); if (ups.length !== 3) throw new Error('the three updates of the questions were not found');
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rn_noname_ctl', ups.map(x => [x + '\n', '']));
    const pause = ['    insert into public.crm_contact_methods', "    perform pg_sleep(0.3);\n    insert into public.crm_contact_methods"]; const gate = src.filter(x => /pg_advisory_xact_lock.*-- 083/.test(x)); if (gate.length !== 1) throw new Error('the line that runs joins one at a time was not found');
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rn_pair', [pause]); await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rn_pair_ctl', [pause, [gate[0] + '\n', '']]);
    await copyFn('public.agent_person_link_resolve(uuid,boolean)', 'rn_soft_ctl', [["There is no other person to join this to'; end if;", "There is no other person to join this to'; end if; perform public.contact_take(least(l.contact_id, target), false); perform public.contact_take(greatest(l.contact_id, target), false);"]]);
    const person = (name, consent) => q1(`insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', '${name}', 'other', '${consent}') returning id`);
    const ask = (b, a) => q1(`insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values ('${b}', 'offer_signer', gen_random_uuid(), 'new', 'Same name', '${a}') returning id`);

    // ── the no that comes across, against a tap that holds the address and then wants the person ──
    for (const [fn, k] of [['agent_person_link_resolve', '1'], ['rn_resolve_ctl', '2']]) {
      const a = await person('Rnrace Tap' + k, 'opted_in'), l = JSON.parse(last(await psql(`${AGENT} select public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnrace Tap${k}"}');`))), b = l.person.contact_id;
      const em = (await q1(`insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, opted_out_at) values ('${a}', 'email', 'rnrace${k}@example.test', true, 'tim', null), ('${b}', 'email', 'rnrace${k}@example.test', true, 'tim', now()) returning id`)).split('\n')[0];
      const link = await q1(`select id from public.person_links where source = 'lead' and source_id = '${l.id}' and doubt_contact_id = '${a}'`);
      const other = `begin; select 1 from public.crm_contact_methods where id = '${em}' for update; select pg_sleep(0.8); update public.crm_contacts set notes = 'rn' where id = '${a}'; commit; select 'other saved';`;
      const rs = await race(other, join(fn, link)), rec = { case: 'tap', fn, other: res(rs[0]), mine: res(rs[1]) };
      if (fn === 'rn_resolve_ctl') { ok(dl(rs), 'control tap: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      const after = () => q1(`select (select archived_at is not null from public.crm_contacts where id = '${b}') || '|' || (select marketing_consent from public.crm_contacts where id = '${a}') || '|' || (select opted_out_at is not null from public.crm_contact_methods where id = '${em}') || '|' || (select doubt is not null from public.person_links where id = '${link}')`);
      rec.after = [await after()]; const again = await psql(join(fn, link)); rec.after.push(last(again), await after());
      ok(!dl(rs) && !rs[0].c && /Busy, try again/.test(rs[1].e) && !again.c && rec.after.join() === 'false|opted_in|false|true,true,true|opted_out|true|false', 'tap: ' + JSON.stringify(rec)); out.cases.push(rec);
    }

    // ── a No being saved on the newer record as "Same person" is tapped ──
    for (const [fn, k] of [['agent_person_link_resolve', '3'], ['rn_resolve_ctl', '4']]) {
      const a = await person('Rnrace Late' + k, 'opted_in'), b = await person('Rnrace Late' + k, 'opted_in'), link = await ask(b, a);
      const other = `begin; ${AGENT} select public.agent_contact_save('${b}', '{"consent":{"state":"opted_out","how":"Rn told you no"}}')->>'id'; select pg_sleep(0.8); commit; select 'no saved';`;
      const rs = await race(other, join(fn, link)), rec = { case: 'late', fn, other: res(rs[0]), mine: res(rs[1]), after: await q1(`select (select marketing_consent from public.crm_contacts where id = '${a}') || '|' || (select marketing_consent || '|' || status from public.crm_contacts where id = '${b}')`) };
      if (fn === 'rn_resolve_ctl') { ok(!rs[1].c && rec.after === 'opted_in|opted_out|archived', 'control late: the no is lost: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      ok(!dl(rs) && !rs[0].c && !rs[1].c && last(rs[1]) === 'true' && rec.after === 'opted_out|opted_out|archived', 'late: ' + JSON.stringify(rec)); out.cases.push(rec);
    }

    // ── two newer records joined to one kept record at once ──
    const a = await person('Rnrace Two', 'opted_in'), b1 = await person('Rnrace Two', 'opted_out'), b2 = await person('Rnrace Two', 'opted_out'), l1 = await ask(b1, a), l2 = await ask(b2, a);
    const rs = await race(`begin; ${join('agent_person_link_resolve', l1)} select pg_sleep(0.8); commit; select 'first joined';`, join('agent_person_link_resolve', l2));
    const rec = { case: 'two', first: res(rs[0]), second: res(rs[1]), after: await q1(`select (select marketing_consent from public.crm_contacts where id = '${a}') || '|' || (select count(*) from public.crm_contacts where id in ('${b1}', '${b2}') and archived_at is not null) || '|' || (select count(*) from public.crm_contact_changes where contact_id = '${a}')`) };
    ok(!dl(rs) && !rs[0].c && !rs[1].c && last(rs[1]) === 'nothing said' && rec.after === 'opted_out|2|1', 'two: ' + JSON.stringify(rec)); out.cases.push(rec);

    // ── a chain, from files or from leads: C's question names B, B's names A, and only C said no ──
    const lead = async (name, email) => { const l = JSON.parse(last(await psql(`${AGENT} select public.agent_lead_create('${JSON.stringify({ kind: 'seller', place: 'Rnvale', name, email })}');`))); return l.person.contact_id; };
    const chain = async (k, leads) => {
      const a = await person('Rnraa Chain' + k, 'opted_in'); let b, c, l1, l2;
      if (leads) {
        await q1(`insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values ('${a}', 'email', 'rnraceq${k}@example.test', true, 'tim')`); b = await lead('Rnrbb Chainb' + k, `rnraceq${k}@example.test`);
        await q1(`insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values ('${b}', 'email', 'rnracer${k}@example.test', false, 'tim')`); c = await lead('Rnrcc Chainc' + k, `rnracer${k}@example.test`);
        await q1(`update public.crm_contacts set marketing_consent = 'opted_out' where id = '${c}'`);
        l1 = await q1(`select id from public.person_links where source = 'lead' and contact_id = '${b}' and doubt_contact_id = '${a}'`); l2 = await q1(`select id from public.person_links where source = 'lead' and contact_id = '${c}' and doubt_contact_id = '${b}'`);
      } else { b = await person('Rnrbb Chain' + k, 'unknown'); c = await person('Rnrcc Chain' + k, 'opted_out'); l1 = await ask(b, a); l2 = await ask(c, b); }
      const after = () => q1(`select (select marketing_consent from public.crm_contacts where id = '${a}') || '|' || (select marketing_consent || '|' || (archived_at is not null) from public.crm_contacts where id = '${b}') || '|' || (select archived_at is not null from public.crm_contacts where id = '${c}') || '|' || (select string_agg(case contact_id when '${a}' then 'a' when '${b}' then 'b' else 'c' end || case when doubt is null then '' when doubt_contact_id = '${a}' then '>a' else '>b' end, ',' order by id = '${l2}') from public.person_links where id in ('${l1}', '${l2}'))`);
      return { a, b, c, l1, l2, after };
    };
    let k = 10;
    // something holds C's question, then wants the newer record (as a tap on it does)
    for (const [fn, held] of [['agent_person_link_resolve', 0.8], ['agent_person_link_resolve', 4], ['rn_notake_ctl', 0.8]]) {
      const x = await chain(++k), other = `begin; select 1 from public.person_links where id = '${x.l2}' for update; select pg_sleep(${held}); update public.crm_contacts set notes = 'rn' where id = '${x.b}'; commit; select 'other saved';`;
      const rs = await race(other, join(fn, x.l1)), rec = { case: 'question', fn, held, other: res(rs[0]), mine: res(rs[1]), after: [await x.after()] };
      if (fn === 'rn_notake_ctl') { ok(dl(rs), 'control question: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      if (held > 2.5) { ok(/Busy, try again/.test(rs[1].e) && rec.after[0] === 'opted_in|unknown|false|false|b>a,c>b', 'question, held: Busy, nothing moved: ' + JSON.stringify(rec)); const g = await psql(join(fn, x.l1)); rec.after.push(await x.after()); ok(!g.c, 'question, held: the next tap lands: ' + g.e); }
      else ok(!rs[1].c, 'question: ' + JSON.stringify(rec));
      const t2 = await psql(join('agent_person_link_resolve', x.l2)); rec.then = last(t2); rec.after.push(await x.after());
      ok(!dl(rs) && !rs[0].c && rec.then === 'true' && rec.after.slice(-2).join() === 'opted_in|unknown|true|false|a,c>a,opted_out|unknown|true|true|a,a', 'question, then C: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    // the two real taps at once
    for (const leads of [false, true]) for (const [fn, bFirst] of [['agent_person_link_resolve', true], ['agent_person_link_resolve', false], ['rn_noname_ctl', true]]) {
      const x = await chain(++k, leads), slow = l => `begin; ${join(fn, l)} select pg_sleep(0.8); commit; select 'landed';`;
      const rs = await race(slow(bFirst ? x.l1 : x.l2), join(fn, bFirst ? x.l2 : x.l1)), rec = { case: 'chain', leads, fn, first: bFirst ? 'B' : 'C', one: res(rs[0]), two: res(rs[1]), after: await x.after() };
      if (fn === 'rn_noname_ctl') { ok(!rs[1].c && rec.after === 'opted_in|opted_out|true|true|a,b', 'control chain: the no is lost on the archived record: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      // C first: its file or goal points at B, so B stays as it does today, with the no on both
      ok(!dl(rs) && !rs[0].c && !rs[1].c && last(rs[1]) === 'true' && rec.after === (bFirst ? 'opted_out|unknown|true|true|a,a' : 'opted_out|opted_out|false|true|a,b'), 'chain: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    // each asks about the other, both on one goal
    for (const fn of ['agent_person_link_resolve', 'rn_noname_ctl', 'rn_pair', 'rn_pair_ctl']) {   // the pair copies pause, so the two taps cross, the kept one's own question first
      const l = JSON.parse(last(await psql(`${AGENT} select public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnraa Mutual${++k}"}');`))), a = l.person.contact_id;
      await q1(`insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values ('${a}', 'email', 'rnracem${k}@example.test', true, 'tim')`);
      const b = JSON.parse(last(await psql(`${AGENT} select public.agent_lead_people_add('${l.id}', '{"name":"Rnrbb Mutualb${k}","part":"co_owner","email":"rnracem${k}@example.test"}');`))).contact_id;
      const l1 = await q1(`select id from public.person_links where source = 'lead_person' and contact_id = '${b}' and doubt_contact_id = '${a}'`), l2 = await q1(`update public.person_links set doubt = 'Same name', doubt_contact_id = '${b}' where source = 'lead' and source_id = '${l.id}' returning id`);
      const cross = /^rn_pair/.test(fn), rs = cross ? await race(join(fn, l2), join(fn, l1), 20) : await race(`begin; ${join(fn, l1)} select pg_sleep(0.8); commit; select 'landed';`, join(fn, l2)), rec = { case: 'mutual', fn, one: res(rs[0]), two: res(rs[1]), archived: await q1(`select (select archived_at is not null from public.crm_contacts where id = '${a}') || '|' || (select archived_at is not null from public.crm_contacts where id = '${b}')`) };
      if (fn === 'rn_noname_ctl') { ok(rec.archived === 'true|true', 'control mutual: both archived: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      if (fn === 'rn_pair_ctl') { ok(dl(rs), 'control mutual, crossed: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      if (cross) { ok(!dl(rs) && rs.filter(x => !x.c).length === 1 && rs.some(x => /Nothing to check here|Not found/.test(x.e)) && /^(true\|false|false\|true)$/.test(rec.archived), 'mutual, crossed: ' + JSON.stringify(rec)); out.cases.push(rec); continue; }
      ok(!dl(rs) && !rs[0].c && /Nothing to check here/.test(rs[1].e) && rec.archived === 'false|true', 'mutual: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    // the same on two goals, at the very same moment (a pause in both, so they always cross)
    for (const fn of ['rn_pair', 'rn_pair_ctl']) {
      const la = JSON.parse(last(await psql(`${AGENT} select public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnraa Pair${++k}","email":"rnracep${k}@example.test"}');`))), a = la.person.contact_id, b = await lead('Rnrbb Pairb' + k, `rnracep${k}@example.test`);
      const l1 = await q1(`select id from public.person_links where source = 'lead' and contact_id = '${b}' and doubt_contact_id = '${a}'`), l2 = await q1(`update public.person_links set doubt = 'Same name', doubt_contact_id = '${b}' where source = 'lead' and source_id = '${la.id}' returning id`);
      const rs = await race(join(fn, l1), join(fn, l2), 20), rec = { case: 'pair', fn, one: res(rs[0]), two: res(rs[1]), archived: await q1(`select count(*) from public.crm_contacts where id in ('${a}', '${b}') and archived_at is not null`) };
      if (fn === 'rn_pair_ctl') { ok(dl(rs), 'control pair: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      ok(!dl(rs) && rs.filter(r => !r.c).length === 1 && rs.some(r => /Busy, try again|Nothing to check here/.test(r.e)) && rec.archived === '1', 'pair: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    // the same pair, while a save that already points at the kept person goes on to change them (a file being saved): both land
    for (const fn of ['agent_person_link_resolve', 'rn_soft_ctl']) {
      const la = JSON.parse(last(await psql(`${AGENT} select public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnraa Save${++k}","email":"rnraces${k}@example.test"}');`))), a = la.person.contact_id, b = await lead('Rnrbb Saveb' + k, `rnraces${k}@example.test`);
      const l1 = await q1(`select id from public.person_links where source = 'lead' and contact_id = '${b}' and doubt_contact_id = '${a}'`); await q1(`update public.person_links set doubt = 'Same name', doubt_contact_id = '${b}' where source = 'lead' and source_id = '${la.id}'`);
      const save = `begin; insert into public.person_links (contact_id, source, source_id, matched_by) values ('${a}', 'offer_signer', gen_random_uuid(), 'new'); select pg_sleep(0.8); update public.crm_contacts set notes = 'rn saved' where id = '${a}'; commit; select 'saved';`;
      const rs = await race(save, join(fn, l1)), rec = { case: 'pair, a save', fn, other: res(rs[0]), mine: res(rs[1]), after: await q1(`select (select notes like '%rn saved%' and archived_at is null from public.crm_contacts where id = '${a}') || '|' || (select archived_at is not null from public.crm_contacts where id = '${b}')`) };
      if (fn === 'rn_soft_ctl') { ok(dl(rs), 'control pair, a save: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      ok(!dl(rs) && !rs[0].c && !rs[1].c && rec.after === 'true|true', 'pair, a save: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
  } catch (e) { errs.push('crashed: ' + (e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
