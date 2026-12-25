// Race test for migration 100 (the Diary), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at the same moment.
//   a   the phone sends one note twice at once: one entry, the same answer to both.
//   b   a note about a person while Tim is saying "Same person" and joining them to another: no deadlock, and the note is on the kept person.
//   c   a note with a next step while Tim changes that lead's next step: no deadlock, neither step written over the other.
//   d   two notes about the same two people and place, tagged in opposite orders: no deadlock, both kept.
//   e   the AI's version saved while Tim adds an answer: it is refused, never kept as if it knew.
//   f   a person deleted while a note about them is being saved: the note is kept, and says the file was removed.
//   g   Tim fixes an entry's tags while the person on it is being joined: no deadlock.
//   h   an account approved while a correction to its entry is on its way in: refused.
//   i   the same, for an answer to a question on that correction.
//   j   the account of an area report's entry approved while "Not sent after all" is on its way in: refused.
//   k   "Not sent after all" on an entry whose tags he had put right, while something holding that person goes for the first: no deadlock.
//   l   the same on an entry that names both of two people since joined, while something holds the one that was joined.
//   m   two goals joined (097) while a note about both arrives, the other way round, and while an entry's tags are put right to the one that goes.
//   n   the same for two homes.
//   o   an entry's tags put right while a join holds them and then goes for the person he chose: no deadlock.
//   p   an area report marked sent while its lead moves to the record already kept: its entry is about the place kept.
// Control: a without the key's lock must fail, so the test sees it when there is one.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default tx097: dj_tpl from tests/data-care-build.sh with 096 and 097 on it), applies 100, then invented people (Rbd names).
// Run: node onboarding/tests/diary-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js). Named .js, not .test.js, so
// run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'tx097', DB = 'diaryrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const race = async (...sqls) => { const ps = []; for (const s of sqls) { ps.push(psql(s)); await new Promise(r => setTimeout(r, 250)); } return Promise.all(ps); };
const one = async sql => { const r = await psql(sql); if (r.c) throw new Error(sql.slice(0, 200) + ': ' + r.e); return r.o; };
const ME = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, true) \\g /dev/null\n`;
const tx = (...s) => 'begin;\n' + ME + s.join('\n') + '\ncommit;\n';
const add = (key, words, tags, more, fn) => `select public.${fn || 'agent_diary_add'}(jsonb_build_object('client_key', '${key}', 'channel', 'call', 'words', '${words}', 'tags', '${JSON.stringify(tags)}'::jsonb) || '${JSON.stringify(more || {})}'::jsonb)->>'id';`;
const id = () => require('crypto').randomUUID(), person = async n => one(`insert into public.crm_contacts (kind, display_name, legal_name) values ('person', '${n}', '${n}') returning id;`);
const clean = (rs, m) => { rs.forEach((r, i) => ok(!r.c, `${m}: session ${i + 1} failed: ${r.e.slice(0, 300)}`)); };
const HOLD = 'select pg_sleep(0.8) \\g /dev/null';

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql('begin;' + fs.readFileSync(path.join(__dirname, '..', 'migrations', '100_diary.sql'), 'utf8') + ';commit;');
    if (m.c) throw new Error('100 did not apply: ' + m.e);
    const mary = await person('Rbd Mary'), dup = await person('Rbd Mary S'), ned = await person('Rbd Ned'), pid = await one(`insert into public.properties (address) values ('1 Rbd Road') returning id;`);
    const lead = await one(`insert into public.leads (kind, place, property_id, contact_id) values ('seller', '1 Rbd Road', '${pid}', '${mary}') returning id;`);
    const P = i => ({ kind: 'person', id: i }), pl = { kind: 'property', id: pid }, L = { kind: 'lead', id: lead };
    // a
    let k = id(), r = await race(tx(add(k, 'Rbd a', [P(mary)]), HOLD), tx(add(k, 'Rbd a', [P(mary)])));
    clean(r, 'a'); ok(r[0].o && r[0].o === r[1].o && await one(`select count(*) from public.crm_communications where client_key = '${k}';`) === '1', 'a: one entry, one answer: ' + JSON.stringify(r)); out.a = 'one entry';
    let def = await one(`select pg_get_functiondef('public.agent_diary_add(jsonb)'::regprocedure);`); const lock = "perform pg_advisory_xact_lock(hashtext('diary:' || k));";
    if (def.split(lock).length !== 2) throw new Error('the lock was not found once');
    await one(def.replace('public.agent_diary_add(', 'public.rbd_add_nolock(').replace(lock, '') + ';');
    k = id(); r = await race(tx(add(k, 'Rbd a2', [], {}, 'rbd_add_nolock'), HOLD), tx(add(k, 'Rbd a2', [], {}, 'rbd_add_nolock')));
    ok(r.some(x => x.c), 'control a: without the lock it should fail'); out.control = r.some(x => x.c) ? 'seen' : 'NOT SEEN';
    // b
    r = await race(tx(`select public.lead_person_join('${lead}', '${dup}', '${mary}') \\g /dev/null`, HOLD, `update public.crm_contacts set archived_at = now() where id = '${dup}';`), tx(add(id(), 'Rbd b', [P(dup)])));
    clean(r, 'b'); ok(await one(`select string_agg(x.contact_id::text, ',') from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id where m.summary = 'Rbd b';`) === mary, 'b: the note is on the kept person'); out.b = 'on the kept person';
    // c
    r = await race(tx(`select public.agent_lead_step('${lead}', '{"title":"Rbd his step","due_on":"2027-01-05"}') \\g /dev/null`, HOLD), tx(add(id(), 'Rbd c', [L, P(mary)], { step: { title: 'Rbd note step', due_on: '2027-01-06' } })));
    clean(r, 'c'); ok(await one(`select string_agg(title || ':' || (lead_id is not null), ',' order by title) from public.crm_tasks where done_at is null and title like 'Rbd%';`) === 'Rbd his step:true,Rbd note step:false', 'c: both steps kept'); out.c = 'both steps kept';
    // d
    r = await race(tx(add(id(), 'Rbd d1', [P(mary), P(ned), pl, L]), HOLD), tx(add(id(), 'Rbd d2', [L, pl, P(ned), P(mary)]), HOLD));
    clean(r, 'd'); ok(await one(`select count(*) from public.crm_communications where summary like 'Rbd d%';`) === '2', 'd: both kept'); out.d = 'both kept';
    // e
    const e1 = await one(tx(add(id(), 'Rbd e', [P(mary)]))), basis = await one(`select public.diary_basis('${e1}');`);
    r = await race(tx(`select public.agent_diary_answer('${e1}', '${id()}', '[{"question":"Q","answer":"Rbd more"}]') \\g /dev/null`, HOLD), tx(`select public.diary_account_save('${e1}', '${basis}', 0, 'Old', '[]', '[]', 'm');`));
    ok(!r[0].c && r[1].c && /changed while this was being written/.test(r[1].e) && await one('select count(*) from public.diary_accounts;') === '0', 'e: refused: ' + r[1].e); out.e = 'refused';
    // h
    const acc = await one(`select public.diary_account_save('${e1}', public.diary_basis('${e1}'), 0, 'Rbd account', '[]', '[]', 'm');`);
    r = await race(tx(add(id(), 'Rbd h', [], { corrects: e1 }).replace("'channel', 'call'", "'channel', 'note'"), HOLD), tx(`select public.agent_diary_account_approve('${acc}');`));
    ok(!r[0].c && r[1].c && /You have added to this entry/.test(r[1].e), 'h: not approved past a correction on its way in: ' + r[1].e); out.h = 'refused';
    // i
    const e3 = await one(tx(add(id(), 'Rbd i', [P(mary)]))), cor = await one(tx(add(id(), 'Rbd i fix', [], { corrects: e3 }))), acc3 = await one(`select public.diary_account_save('${e3}', public.diary_basis('${e3}'), 0, 'Rbd account', '[]', '[]', 'm');`);
    r = await race(tx(`select public.agent_diary_answer('${cor}', '${id()}', '[{"question":"Q","answer":"Rbd more"}]') \\g /dev/null`, HOLD), tx(`select public.agent_diary_account_approve('${acc3}');`));
    ok(!r[0].c && r[1].c && /You have added to this entry/.test(r[1].e), 'i: not approved past an answer on a correction: ' + r[1].e); out.i = 'refused';
    // f
    const gone = await person('Rbd Gone');
    r = await race(tx(`delete from public.crm_contacts where id = '${gone}';`, HOLD), tx(add(id(), 'Rbd f', [{ ...P(gone), label: 'Rbd Gone' }])));
    clean(r, 'f'); ok(/Rbd Gone/.test(await one(`select string_agg(x.gone::text, ',') from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id where m.summary = 'Rbd f';`)), 'f: kept, and says removed'); out.f = 'kept, says removed';
    // g
    const dup2 = await person('Rbd Ned S'), e2 = await one(tx(add(id(), 'Rbd g', [P(dup2), pl])));
    r = await race(tx(`select public.lead_person_join('${lead}', '${dup2}', '${ned}') \\g /dev/null`, HOLD, `update public.crm_contacts set archived_at = now() where id = '${dup2}';`), tx(`select public.agent_diary_tags('${e2}', '${JSON.stringify([P(dup2), P(mary)])}') \\g /dev/null`));
    clean(r, 'g'); const g = await one(`select string_agg(contact_id::text, ',' order by contact_id::text) from public.crm_communication_links where communication_id = '${e2}';`);
    ok(g === [mary, ned].sort().join(), 'g: the fixed tags name the kept person: ' + g); out.g = 'names the kept person';
    // j
    const report = h => one(`insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', '${mary}', '${lead}', '${pid}', 'lead', false, 'ready', 'rbd', repeat('${h}', 32)) returning id;`);
    const sent = (i, on) => `select public.agent_area_report_sent('${i}', 'text', ${on}) \\g /dev/null`, touchOf = i => one(`select sent_touch from public.area_reports where id = '${i}';`);
    const r1 = await report('ab'); await one(tx(sent(r1, true))); const t1 = await touchOf(r1), acc4 = await one(`select public.diary_account_save('${t1}', public.diary_basis('${t1}'), 0, 'Rbd account', '[]', '[]', 'm');`);
    r = await race(tx(sent(r1, false), HOLD), tx(`select public.agent_diary_account_approve('${acc4}');`));
    ok(!r[0].c && r[1].c && /You have added to this entry/.test(r[1].e), 'j: not approved past "Not sent after all" on its way in: ' + r[0].e + r[1].e); out.j = 'refused';
    // k
    const r2 = await report('cd'); await one(tx(sent(r2, true))); const t2 = await touchOf(r2); await one(tx(`select public.agent_diary_tags('${t2}', '${JSON.stringify([P(ned)])}') \\g /dev/null`));
    r = await race(tx(`select 1 from public.crm_contacts where id = '${ned}' for update \\g /dev/null`, HOLD, `update public.crm_contacts set updated_at = now() where id = '${mary}';`), tx(sent(r2, false)));
    ok(!r[0].c && (!r[1].c || /Busy, try again/.test(r[1].e)), 'k: ' + r[0].e + r[1].e); if (r[1].c) await one(tx(sent(r2, false)));
    ok(await one(`select count(*) from public.crm_communications where corrects = '${t2}';`) === '1', 'k: one correction in the end'); out.k = r[1].c ? 'Busy, then taken back' : 'taken back';
    // l
    const dup3 = await person('Rbd Ned T'), r3 = await report('ef'); await one(tx(sent(r3, true))); const t3 = await touchOf(r3); await one(tx(`select public.agent_diary_tags('${t3}', '${JSON.stringify([P(dup3), P(ned)])}') \\g /dev/null`));
    await one(tx(`select public.lead_person_join('${lead}', '${dup3}', '${ned}') \\g /dev/null`, `update public.crm_contacts set archived_at = now() where id = '${dup3}';`));
    r = await race(tx(`select 1 from public.crm_contacts where id = '${dup3}' for update \\g /dev/null`, HOLD, `update public.crm_contacts set updated_at = now() where id = '${ned}';`), tx(sent(r3, false)));
    ok(!r[0].c && (!r[1].c || /Busy, try again/.test(r[1].e)), 'l: ' + r[0].e + r[1].e); if (r[1].c) await one(tx(sent(r3, false)));
    ok(await one(`select count(*) from public.crm_communications where corrects = '${t3}';`) === '1', 'l: one correction in the end'); out.l = r[1].c ? 'Busy, then taken back' : 'taken back';
    // m, n
    const ld2 = async p => one(`insert into public.leads (kind, place, contact_id) values ('buyer', '${p}', '${mary}') returning id;`), hm = async a => one(`insert into public.properties (address) values ('${a}') returning id;`);
    for (const [k, kind, tag, mk] of [['m', 'goal', 'lead', async i => [await ld2('Rbd area ' + i), await ld2('Rbd area ' + i)]], ['n', 'home', 'property', async i => [await hm(`${i} Rbd Street, Rbdville, Dunedin`), await hm(`${i} Rbd St, Rbdville, Dunedin`)]]]) {
      const G = i => ({ kind: tag, id: i }), col = tag === 'lead' ? 'lead_id' : 'property_id', left = [];
      const join = async (keep, go) => { const seen = await one(tx(`select public.agent_double_get('${kind}', '${keep}', '${go}')->>'seen';`)); return `select public.agent_${kind}_double_join('${keep}', '${go}', '${seen}')->>'state';`; };
      const on = async (w, keep, go) => { const x = await one(`select string_agg(x.${col}::text, ',') from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id where m.summary = '${w}';`); ok(x === keep, `${k}: ${w} is about the one kept, once: ${x} not ${keep}`);
        ok(await one(`select count(*) from public.crm_communication_links where ${col} = '${go}';`) === '0', `${k}: ${w} left a tag on the one that went`); };
      // the join held open, a note about both arriving
      let [a, b] = await mk(10); r = await race(tx(await join(a, b), HOLD), tx(add(id(), `Rbd ${k}1`, [G(a), G(b)]))); clean(r, k + '1'); await on(`Rbd ${k}1`, a, b);
      // the note held open, the join arriving; a join that found it says so or is refused, and lands the second time
      [a, b] = await mk(20); r = await race(tx(add(id(), `Rbd ${k}2`, [G(a), G(b)]), HOLD), tx(await join(a, b)));
      ok(!r[0].c && !/deadlock/.test(r[0].e + r[1].e), k + '2: ' + r[0].e + r[1].e); if (r[1].o.split('\n').pop() !== 'joined') { left.push(r[1].c ? 'Busy' : r[1].o); ok((await one(tx(await join(a, b)))).split('\n').pop() === 'joined', k + '2: joined the second time'); } await on(`Rbd ${k}2`, a, b);
      // tags being put right to the one that goes, as it goes
      [a, b] = await mk(30); await one(tx(add(id(), `Rbd ${k}3`, [G(a)]))); const e = await one(`select id from public.crm_communications where summary = 'Rbd ${k}3';`), j = await join(a, b);
      r = await race(tx(j, HOLD), tx(`select public.agent_diary_tags('${e}', '${JSON.stringify([G(b)])}') \\g /dev/null`)); clean(r, k + '3'); await on(`Rbd ${k}3`, a, b);
      out[k] = 'all on the one kept' + (left.length ? ' (join first said ' + left + ')' : '');
    }
    // o
    const e5 = await one(tx(add(id(), 'Rbd o', [P(ned)])));
    r = await race(tx(`select 1 from public.crm_communication_links where communication_id = '${e5}' for update \\g /dev/null`, HOLD, `update public.crm_contacts set updated_at = now() where id = '${mary}';`), tx(`select public.agent_diary_tags('${e5}', '${JSON.stringify([P(mary)])}') \\g /dev/null`));
    clean(r, 'o'); ok(await one(`select string_agg(contact_id::text, ',') from public.crm_communication_links where communication_id = '${e5}';`) === mary, 'o: the tags he put right'); out.o = 'put right, no deadlock';
    // p
    const q1 = await one(tx(`select set_config('app.lead_make', 'on', true) \\g /dev/null`, `insert into public.properties (address, profile_only) values ('50 Rbd Street', true) returning id;`)), q2 = await one(tx(`select set_config('app.lead_make', 'on', true) \\g /dev/null`, `insert into public.properties (address, profile_only) values ('50 Rbd Street, Rbdville', true) returning id;`));
    const l5 = await one(`insert into public.leads (kind, place, property_id, contact_id) values ('seller', '50 Rbd Street', '${q1}', '${mary}') returning id;`), r5 = await one(`insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', '${mary}', '${l5}', '${q1}', 'lead', false, 'ready', 'rbd', repeat('a9', 32)) returning id;`);
    r = await race(tx(`select public.agent_lead_use_record('${l5}', '${q2}', '50 Rbd Street, Rbdville') \\g /dev/null`, HOLD), tx(sent(r5, true)));
    clean(r, 'p'); ok(await one(`select property_id from public.crm_communication_links where communication_id = '${await touchOf(r5)}';`) === q2, 'p: the report is filed on the place kept'); out.p = 'on the place kept';
  } finally { execFileSync(D0, [...DA, '--force', DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ ...out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(String(e && e.stack || e)); process.exit(1); });
