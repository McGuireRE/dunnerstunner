// Race test for migration 072 (Contact profiles), on a LOCAL PostgreSQL stand-in only (never the live project). Two real sessions at
// the same moment. 072's writers take every row they will write in one go without waiting (contact_take; agent_person_around's own
// block for the email's matching lock), so they never wait on a row while holding one of Tim's rows. The other side of each race is a
// tap that takes the rows in the opposite order:
//   file    the property file page saving the owner's row (property_people, as the page writes it directly): it holds that row, then
//           its trigger (person_link) writes the person (a legal name filled, or a new phone added to them).
//   lead    agent_lead_person adding someone with the same email around the lead's person to connect with first (the lead, then the
//           email's matching lock in person_find, a 0.8 s pause in a copy, then the person, as the relationship points at them).
// Cases (each on its own invented person, property and rows):
//   names   agent_contact_save {names} with copies onto the file, against "file": the file first (it takes its row, pauses 0.8 s, then
//           saves; 0.3 s in, the names) and the names first (a copy that pauses 0.8 s once its rows are held; 0.3 s in, the file).
//   phone   agent_contact_method {edit} of the mobile, with its copy onto the file, against "file" (a phone added there), the file first.
//   undo    agent_person_change_undo of a names change with copies, against "file", the file first: once with the file filling the
//           person's empty preferred name (its trigger writes the person; the Undo then refuses as changed since), once with the file
//           saving only a phone (the Undo lands and puts the copy back).
//   around  agent_person_around (someone new by email) against "lead" with the same email, each way round: one person, both links.
//   busy    the file holds the row 3.5 s (longer than the tries): the names answer "Busy, try again" with nothing kept; then they land.
//   email   (review 3) agent_contact_method adding one new email to two people at once (the first a copy that pauses 0.8 s once it has
//           added it): the second waits for the first's hold on person_find's lock for that email, then is refused as "That email is on
//           <name>'s record"; one person holds it.
// Each must finish with no deadlock and no other error, and both sides' changes there afterwards. Controls (to show the test sees a
// deadlock when there is one): copies of the 072 functions with contact_take (or the around block) put back to plain waiting locks
// ("for update" on the person, then each row as it comes), run the file (or lead) first: each must deadlock. The email control takes
// round 2's contact_take (no lock for the email): both adds pass and two people hold the email.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default cp071: the chain to 071 plus tests/contact-profiles-standin.sql),
// applies 072, then invented rows (Rbrace names, example.com emails, 021 000 0xxx numbers). Nothing is emailed or texted.
// Run: TZ=Pacific/Auckland node onboarding/tests/contact-profiles-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'cp071', DB = 'cprace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], controls: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const dl = rs => rs.some(r => /deadlock/i.test(r.e));
const race = async (first, second, gap) => { const a = psql(first); await wait(gap || 300); const b = psql(second); return Promise.all([a, b]); };
const copyFn = async (sig, name, edits) => {
  let def = (await psql(`select pg_get_functiondef('${sig}'::regprocedure)`)).o;
  const old = sig.slice(0, sig.indexOf('('));
  def = def.replace(old + '(', 'public.' + name + '(');
  for (const [from, to] of edits) { if (!def.includes(from)) throw new Error(name + ': not found: ' + from); def = def.split(from).join(to); }
  const r = await psql(def + ';');
  if (r.c) throw new Error(name + ': ' + r.e);
};
// the property file page saving the owner's row: it takes the row, pauses, then writes it (its trigger then writes the person)
const fileSave = (pp, set, hold) => `begin; ${AGENT.replace(', false)', ', true)')}
  select 1 from public.property_people where id = '${pp}' for update; select pg_sleep(${hold || 0.8});
  update public.property_people set ${set} where id = '${pp}'; commit; select 'file saved';`;
const res = r => ({ c: r.c, o: r.o.split('\n').pop(), e: r.e.slice(0, 200) });

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '072_contact_profiles.sql'), 'utf8'));
    if (m.c) throw new Error('072 did not apply: ' + m.e);
    const TAKE_SAVE = "perform public.contact_take(c.id, p ? 'names');";
    await copyFn('public.agent_contact_save(uuid,jsonb)', 'rbrace_save_slow', [[TAKE_SAVE, TAKE_SAVE + ' perform pg_sleep(0.8);']]);
    await copyFn('public.agent_contact_save(uuid,jsonb)', 'rbrace_save_ctl', [[TAKE_SAVE, 'perform 1 from public.crm_contacts where id = c.id for update;']]);
    const TAKE_M = "perform public.contact_take(p_contact, coalesce(p ? 'edit', false) or rm, '{}'::uuid[], '{}'::uuid[], case when ky <> '' then 'lw0-person:' || ky end);";
    await copyFn('public.agent_contact_method(uuid,jsonb)', 'rbrace_method_ctl', [[TAKE_M, 'perform 1 from public.crm_contacts where id = p_contact for update;']]);
    // (review 3) one new email onto two people: the add pauses once its rows and the email's lock are held; the control takes no lock for
    // the email (round 2's take), so both pass the check on someone else's record
    const ADD_RET = "  return (select to_jsonb(x) || jsonb_build_object('kept_found', coalesce(kf, false)) from public.crm_contact_methods x where x.id = mid);";
    await copyFn('public.agent_contact_method(uuid,jsonb)', 'rbrace_method_slow', [[ADD_RET, '  perform pg_sleep(0.8);\n' + ADD_RET]]);
    await copyFn('public.agent_contact_method(uuid,jsonb)', 'rbrace_method_nokey', [[TAKE_M, "perform public.contact_take(p_contact, coalesce(p ? 'edit', false) or rm);"]]);
    await copyFn('public.agent_contact_method(uuid,jsonb)', 'rbrace_method_nokey_slow', [[TAKE_M, "perform public.contact_take(p_contact, coalesce(p ? 'edit', false) or rm);"], [ADD_RET, '  perform pg_sleep(0.8);\n' + ADD_RET]]);
    const TAKE_U = 'perform public.contact_take(c.id, true, oth, rels, ky, pp, pl);';
    await copyFn('public.agent_person_change_undo(uuid,boolean)', 'rbrace_undo_ctl', [[TAKE_U, 'perform 1 from public.crm_contacts where id = c.id for update;']]);
    // around: the slow copy pauses once its block has taken everything; the control takes the person and the email's lock waiting
    const AR_EXIT = "        exit;\n      exception when lock_not_available then";
    await copyFn('public.agent_person_around(uuid,jsonb)', 'rbrace_around_slow', [[AR_EXIT, "        perform pg_sleep(0.8);\n" + AR_EXIT]]);
    await copyFn('public.agent_person_around(uuid,jsonb)', 'rbrace_around_ctl', [
      ['perform 1 from public.crm_contacts where id = p_contact for no key update nowait;', 'perform 1 from public.crm_contacts where id = p_contact for update;'],
      ["if em <> '' and not pg_try_advisory_xact_lock(hashtext('lw0-person:' || em)) then raise exception using errcode = 'lock_not_available', message = 'The email is busy'; end if;", "if em <> '' then perform pg_advisory_xact_lock(hashtext('lw0-person:' || em)); end if;"]]);
    // agent_lead_person, paused once person_find holds the email's lock and before its link takes the person to connect with first
    const LP_FOUND = "if cid is null then raise exception 'Add a name or an email'; end if;";
    await copyFn('public.agent_lead_person(uuid,jsonb)', 'rbrace_lead_person_slow', [[LP_FOUND, LP_FOUND + ' perform pg_sleep(0.8);']]);

    // one person a case: on a property file (their owner row linked to them as Tim's), with a mobile; legal name empty on the person
    const CASES = ['names_file_first', 'names_mine_first', 'phone', 'undo', 'undo_quiet', 'busy', 'around_lead_first', 'around_mine_first', 'ctl_names', 'ctl_phone', 'ctl_undo', 'ctl_around',
      'email_a', 'email_b', 'ctl_email_a', 'ctl_email_b'];
    const setup = await psql(`${AGENT}
      create table public.rc (k text primary key, v text);
      do $s$ declare k text; i int := 0; pid uuid; ppid uuid; cid uuid; lid uuid; mid uuid;
      begin
        foreach k in array array[${CASES.map(c => `'${c}'`).join(',')}] loop
          i := i + 1;
          insert into public.properties (address) values ('RB ' || i || ' Rbrace Street, Rbvale') returning id into pid;
          insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role)
          values (pid, 1, 'Rbrace Owner' || chr(64 + i), '', 'rb-cprace-' || i || '@example.com', '021 000 0' || lpad(i::text, 3, '0'), 'owner') returning id into ppid;
          select contact_id into cid from public.person_links where source = 'property_people' and source_id = ppid;
          update public.person_links set matched_by = 'tim' where source = 'property_people' and source_id = ppid;
          -- (review 3) the Undo cases keep the legal name the file gave them: an Undo that empties a legal name a file row would fill again is refused
          if k not in ('undo', 'undo_quiet', 'ctl_undo') then update public.crm_contacts set legal_name = null where id = cid; end if;
          select id into mid from public.crm_contact_methods where contact_id = cid and kind = 'mobile';
          -- a lead with them as the person to connect with first (the around cases)
          insert into public.leads (kind, place, contact_id, created_by) values ('buyer', 'Rbrace', cid, 'rb') returning id into lid;
          insert into public.lead_people (lead_id, contact_id, part, connect_first) values (lid, cid, 'buyer', true);
          insert into public.rc values (k || ':pp', ppid::text), (k || ':c', cid::text), (k || ':lead', lid::text), (k || ':m', mid::text), (k || ':i', i::text);
        end loop;
      end $s$;`);
    if (setup.c) throw new Error('setup: ' + setup.e);
    const rc = {}; (await psql('select k, v from public.rc')).o.split('\n').forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });
    const q1 = async s => (await psql(s)).o;
    const names = (cid, fn, legal) => `${AGENT} select (public.${fn}('${cid}', '{"names":{"first":"Rbrace","last":"Ours","legal":"${legal}"}}')->>'display_name');`;
    // the undo case: a names change with copies to undo
    await psql(`${AGENT} select public.agent_contact_save('${rc['undo:c']}', '{"names":{"first":"Rbrace","last":"Undo","legal":"Rbrace Undo Legal"}}');
      select public.agent_contact_save('${rc['undo_quiet:c']}', '{"names":{"first":"Rbrace","last":"Undo","legal":"Rbrace Undo Legal"}}');
      select public.agent_contact_save('${rc['ctl_undo:c']}', '{"names":{"first":"Rbrace","last":"Undo","legal":"Rbrace Undo Legal"}}');`);
    const chOf = async k => q1(`select id from public.crm_contact_changes where contact_id = '${rc[k + ':c']}' and what = 'names' order by at desc limit 1`);

    // ── names: the file first ──
    let k = 'names_file_first', rs = await race(fileSave(rc[k + ':pp'], "legal_name = 'Rbrace Theirs', name_from = 'agent'"), names(rc[k + ':c'], 'agent_contact_save', 'Rbrace Ours Legal'));
    let rec = { case: k, file: res(rs[0]), mine: res(rs[1]) };
    rec.after = await q1(`select (select legal_name from public.property_people where id = '${rc[k + ':pp']}') || '|' || (select legal_name from public.crm_contacts where id = '${rc[k + ':c']}')`);
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c === 0 && rec.after === 'Rbrace Ours Legal|Rbrace Ours Legal', 'names, the file first: no deadlock, the file saved, then the names and their copy: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // ── names: mine first (held 0.8 s once taken) ──
    k = 'names_mine_first'; rs = await race(names(rc[k + ':c'], 'rbrace_save_slow', 'Rbrace Ours Legal'), fileSave(rc[k + ':pp'], "legal_name = 'Rbrace Theirs', name_from = 'agent'", 0.1));
    rec = { case: k, mine: res(rs[0]), file: res(rs[1]) };
    rec.after = await q1(`select (select legal_name from public.property_people where id = '${rc[k + ':pp']}') || '|' || (select legal_name from public.crm_contacts where id = '${rc[k + ':c']}')`);
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c === 0 && rec.after === 'Rbrace Theirs|Rbrace Ours Legal', 'names first: no deadlock, the names and their copy, then the file\'s own save: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // ── a mobile changed, with its copy, the file first (adding a phone there) ──
    k = 'phone'; rs = await race(fileSave(rc[k + ':pp'], "phone = '03 000 0999'"), `${AGENT} select (public.agent_contact_method('${rc[k + ':c']}', jsonb_build_object('edit', jsonb_build_object('id', '${rc[k + ':m']}', 'value', '021 000 0888')))->>'value');`);
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) };
    rec.after = await q1(`select (select phone from public.property_people where id = '${rc[k + ':pp']}') || '|' || (select string_agg(value, ',' order by value) from public.crm_contact_methods where contact_id = '${rc[k + ':c']}' and kind in ('mobile', 'phone'))`);
    // the file's phone replaced the mobile there before the change, so the copy (of the old mobile) finds no row to follow: both kept on the person
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c === 0 && rec.after === '03 000 0999|021 000 0888,03 000 0999', 'phone, the file first: no deadlock, both kept: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // ── Undo of names with copies, the file first: the file's save fills the person's empty preferred name (its trigger writes the person) ──
    k = 'undo'; const ch = await chOf(k);
    rs = await race(fileSave(rc[k + ':pp'], "pref_name = 'Rbrace Pref'"), `${AGENT} select (public.agent_person_change_undo('${ch}')->>'ok');`);
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) };
    rec.after = await q1(`select (select legal_name || '/' || pref_name from public.property_people where id = '${rc[k + ':pp']}') || '|' || (select coalesce(legal_name, '-') || '/' || coalesce(preferred_name, '-') || '/' || display_name from public.crm_contacts where id = '${rc[k + ':c']}')`);
    // the names changed again under it (the preferred name was filled), so the Undo waits, then refuses plainly; nothing of it is kept
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c !== 0 && /This was changed again since/.test(rs[1].e) && rec.after === 'Rbrace Undo Legal/Rbrace Pref|Rbrace Undo Legal/Rbrace Pref/Rbrace Undo', 'undo, the file first (it writes the person): no deadlock, the Undo refused as changed since: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // ── Undo of names with copies, the file first, its save not touching the names ──
    k = 'undo_quiet'; const chq = await chOf(k);
    rs = await race(fileSave(rc[k + ':pp'], "phone = '03 000 0997'"), `${AGENT} select (public.agent_person_change_undo('${chq}')->>'ok');`);
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) };
    rec.after = await q1(`select (select legal_name || '/' || phone from public.property_people where id = '${rc[k + ':pp']}') || '|' || (select coalesce(legal_name, '-') || '/' || display_name from public.crm_contacts where id = '${rc[k + ':c']}')`);
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c === 0 && res(rs[1]).o === 'true' && rec.after === 'Rbrace OwnerE/03 000 0997|Rbrace OwnerE/Rbrace OwnerE', 'undo, the file first (names untouched): no deadlock, the copy put back and the file\'s own save kept: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // ── busy: the file holds the row longer than the tries ──
    k = 'busy'; rs = await race(fileSave(rc[k + ':pp'], "phone = phone", 3.5), names(rc[k + ':c'], 'agent_contact_save', 'Rbrace Busy Legal'));
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) };
    const kept = await q1(`select count(*) from public.crm_contact_changes where contact_id = '${rc[k + ':c']}'`);
    const again = await psql(names(rc[k + ':c'], 'agent_contact_save', 'Rbrace Busy Legal'));
    rec.after = [kept, res(again)];
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c !== 0 && /Busy, try again/.test(rs[1].e) && kept === '0' && again.c === 0, 'busy: answered "Busy, try again" with nothing kept, then it lands: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // ── around: someone new by email, against adding the same email around the lead's person ──
    const around = (k, fn) => `${AGENT} select (public.${fn}('${rc[k + ':c']}', '{"as":"friend","name":"Rbrace Pat ${rc[k + ':i']}","email":"rb-cprace-pat-${rc[k + ':i']}@example.com"}')->>'contact_id');`;
    const leadAdd = (k, fn) => `${AGENT} select (public.${fn}('${rc[k + ':lead']}', '{"as":"partner","name":"Rbrace Pat ${rc[k + ':i']}","email":"rb-cprace-pat-${rc[k + ':i']}@example.com"}')->>'contact_id');`;
    for (const [k2, first] of [['around_lead_first', 'lead'], ['around_mine_first', 'mine']]) {
      rs = first === 'lead' ? await race(leadAdd(k2, 'rbrace_lead_person_slow'), around(k2, 'agent_person_around')) : await race(around(k2, 'rbrace_around_slow'), leadAdd(k2, 'agent_lead_person'));
      rec = { case: k2, first: res(rs[0]), second: res(rs[1]) };
      rec.after = await q1(`select (select count(*) from public.crm_contacts c where exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.value_norm = 'rb-cprace-pat-${rc[k2 + ':i']}@example.com'))
        || '|' || (select count(*) from public.crm_relationships where from_contact_id = '${rc[k2 + ':c']}')`);
      ok(!dl(rs) && rs[0].c === 0 && rs[1].c === 0 && res(rs[0]).o === res(rs[1]).o && rec.after === '1|2', k2 + ': no deadlock, one person, both links: ' + JSON.stringify(rec));
      out.cases.push(rec);
    }

    // ── (review 3) one new email onto two people at once: the second waits for the first's lock on that email, then is refused ──
    const addEm = (k, fn, em) => `${AGENT} select (public.${fn}('${rc[k + ':c']}', '{"kind":"email","value":"${em}","got":"given"}')->>'contact_id');`;
    const holders = async em => q1(`select count(distinct contact_id) from public.crm_contact_methods where value_norm = '${em}'`);
    rs = await race(addEm('email_a', 'rbrace_method_slow', 'rb-cprace-shared@example.com'), addEm('email_b', 'agent_contact_method', 'rb-cprace-shared@example.com'));
    rec = { case: 'email', first: res(rs[0]), second: res(rs[1]) }; rec.after = await holders('rb-cprace-shared@example.com');
    ok(!dl(rs) && rs[0].c === 0 && rs[1].c !== 0 && /That email is on Rbrace OwnerM's record/.test(rs[1].e) && rec.after === '1', 'email, two people at once: the first lands, the second refused as on someone else\'s record, one holder: ' + JSON.stringify(rec));
    out.cases.push(rec);
    // control: without the email's lock both pass
    rs = await race(addEm('ctl_email_a', 'rbrace_method_nokey_slow', 'rb-cprace-shared2@example.com'), addEm('ctl_email_b', 'rbrace_method_nokey', 'rb-cprace-shared2@example.com'));
    rec = { case: 'ctl_email', first: res(rs[0]), second: res(rs[1]) }; rec.after = await holders('rb-cprace-shared2@example.com');
    ok(rs[0].c === 0 && rs[1].c === 0 && rec.after === '2', 'control email: without the lock both pass, two holders: ' + JSON.stringify(rec)); out.controls.push(rec);

    // ── controls: plain waiting locks deadlock ──
    k = 'ctl_names'; rs = await race(fileSave(rc[k + ':pp'], "legal_name = 'Rbrace Theirs', name_from = 'agent'"), names(rc[k + ':c'], 'rbrace_save_ctl', 'Rbrace Ours Legal'));
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) }; ok(dl(rs), 'control names: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec);
    k = 'ctl_phone'; rs = await race(fileSave(rc[k + ':pp'], "phone = '03 000 0998'"), `${AGENT} select (public.rbrace_method_ctl('${rc[k + ':c']}', jsonb_build_object('edit', jsonb_build_object('id', '${rc[k + ':m']}', 'value', '021 000 0887')))->>'value');`);
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) }; ok(dl(rs), 'control phone: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec);
    k = 'ctl_undo'; const ch2 = await chOf(k);
    rs = await race(fileSave(rc[k + ':pp'], "pref_name = 'Rbrace Pref'"), `${AGENT} select (public.rbrace_undo_ctl('${ch2}')->>'ok');`);
    rec = { case: k, file: res(rs[0]), mine: res(rs[1]) }; ok(dl(rs), 'control undo: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec);
    k = 'ctl_around'; rs = await race(leadAdd(k, 'rbrace_lead_person_slow'), around(k, 'rbrace_around_ctl'));
    rec = { case: k, lead: res(rs[0]), mine: res(rs[1]) }; ok(dl(rs), 'control around: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec);
  } catch (e) {
    errs.push('crashed: ' + (e.stack || e));
  } finally {
    try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); }
  }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
