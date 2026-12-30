// Race test for migration 116 (Diary entries stay open until Tim seals them), on a LOCAL PostgreSQL stand-in only (never the live project). Real
// sessions at the same moment.
//   a   an edit on its way in while he seals the same entry: the seal waits, sees the words have changed, and leaves it open.
//   b   he seals while an edit is on its way: the edit is refused, and says the entry is sealed.
//   c   two devices change the same words at once: one is kept, the other is told, nothing is written over.
//   d   an account approved while an edit to its entry is on its way in: refused.
//   e   a correction on its way in while he seals its entry: the seal sees it has changed.
//   f   when it happened changed while the person on it is being joined to another: no deadlock, both done.
//   g   its tags put right while when it happened changes: no deadlock, both done.
//   h   deleted while a change to it is on its way in: the delete waits, sees it changed, and leaves it.
//   i   a change, a seal and a tag fix that arrive while it is being deleted: none goes in.
//   j   deleted while the person on it is being joined to another, and put back while they are: no deadlock, and it is about the one kept.
//   k   deleted by two devices at once, then put back by two at once: once each, its links once.
//   l   a correction on its way in while its entry is deleted: the delete sees it has changed.
// Control: a without the entry's lock must fail, so the test sees it when there is one.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default sl_tpl, from tests/seal-build.sh), applies 116, then invented people (Rbs names).
// Run: node onboarding/tests/seal-race.js        (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), { randomUUID: id } = require('crypto');
const T = process.env.SR_TEMPLATE || 'sl_tpl', DB = 'sealrace_' + process.pid, U = ['-u', 'postgres'];
const psql = sql => new Promise(res => { const p = spawn('sudo', [...U, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const race = async (...sqls) => { const ps = []; for (const s of sqls) { ps.push(psql(s)); await new Promise(r => setTimeout(r, 250)); } return Promise.all(ps); };
const one = async sql => { const r = await psql(sql); if (r.c) throw new Error(sql.slice(0, 200) + ': ' + r.e); return r.o; };
const ME = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated', 'aal', 'aal2')::text, true) \\g /dev/null\n`;
const tx = (...s) => 'begin;\n' + ME + s.join('\n') + '\ncommit;\n', HOLD = 'select pg_sleep(0.8) \\g /dev/null';
const person = n => one(`insert into public.crm_contacts (kind, display_name, legal_name) values ('person', '${n}', '${n}') returning id;`);
const add = (words, tags, more) => one(tx(`select public.agent_diary_add(jsonb_build_object('client_key', '${id()}', 'channel', 'call', 'words', '${words}', 'on', '2026-12-01', 'tags', '${JSON.stringify(tags || [])}'::jsonb) || '${JSON.stringify(more || {})}'::jsonb)->>'id';`));
const edit = (e, p, was, fn) => `select public.${fn || 'agent_diary_edit'}('${e}', '${JSON.stringify(p)}', '${JSON.stringify(was)}', '${id()}') ->> 'ok';`;
const seen = e => one(`select public.diary_seen('${e}');`), seal = (e, s) => `select public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', '${e}', 'seen', '${s}')));`;
const row = e => one(`select summary || '|' || (sealed_at is not null) from public.crm_communications where id = '${e}';`);
const clean = (rs, m) => rs.forEach((r, i) => ok(!r.c, `${m}: session ${i + 1} failed: ${r.e.slice(0, 300)}`));

(async () => {
  execFileSync('sudo', [...U, 'createdb', '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql('begin;' + fs.readFileSync(path.join(__dirname, '..', 'migrations', '116_seal_by_hand.sql'), 'utf8') + ';commit;'); if (m.c) throw new Error('116 did not apply: ' + m.e);
    const mary = await person('Rbs Mary'), ned = await person('Rbs Ned'), dup = await person('Rbs Mary S'), pid = await one(`insert into public.properties (address) values ('1 Rbs Road') returning id;`);
    const lead = await one(`insert into public.leads (kind, place, property_id, contact_id) values ('seller', '1 Rbs Road', '${pid}', '${dup}') returning id;`), P = i => ({ kind: 'person', id: i });
    // a
    let e = await add('Rbs a'), s = await seen(e), r = await race(tx(edit(e, { words: 'Rbs a two' }, { words: 'Rbs a' }), HOLD), tx(seal(e, s)));
    clean(r, 'a'); ok(await row(e) === 'Rbs a two|false' && /"sealed": 0/.test(r[1].o), 'a: ' + await row(e) + ' ' + r[1].o); out.a = 'left open';
    // control: the same with the entry's lock taken out of both
    const L = /perform pg_advisory_xact_lock\(hashtext\('diary-entry:'[^;]*;/; for (const [f, n] of [['agent_diary_edit(uuid,jsonb,jsonb,uuid)', 'rbs_edit'], ['agent_diary_seal(jsonb)', 'rbs_seal']]) {
      const d = await one(`select pg_get_functiondef('public.${f}'::regprocedure);`); if (d.split(L).length !== 2) throw new Error('the lock was not found once in ' + f); await one(d.replace('public.' + f.split('(')[0] + '(', `public.${n}(`).replace(L, '') + ';'); }
    e = await add('Rbs a3'); s = await seen(e); r = await race(tx(edit(e, { words: 'Rbs a four' }, { words: 'Rbs a3' }, 'rbs_edit'), HOLD), tx(seal(e, s).replace('agent_diary_seal', 'rbs_seal')));
    ok(await row(e) === 'Rbs a four|true', 'control a: without the lock, words he never saw should have been sealed: ' + await row(e)); out.control = await row(e) === 'Rbs a four|true' ? 'seen' : 'NOT SEEN';
    // b
    e = await add('Rbs b'); r = await race(tx(seal(e, await seen(e)), HOLD), tx(edit(e, { words: 'Rbs b two' }, { words: 'Rbs b' })));
    ok(!r[0].c && r[1].c && /This entry is sealed/.test(r[1].e) && await row(e) === 'Rbs b|true', 'b: ' + JSON.stringify(r)); out.b = 'refused, and says why';
    // c
    e = await add('Rbs c'); r = await race(tx(edit(e, { words: 'Rbs c phone' }, { words: 'Rbs c' }), HOLD), tx(edit(e, { words: 'Rbs c laptop' }, { words: 'Rbs c' })));
    clean(r, 'c'); ok(r[0].o === 'true' && r[1].o === 'false' && await row(e) === 'Rbs c phone|false', 'c: ' + JSON.stringify(r)); out.c = 'one kept, the other told';
    // d
    e = await add('Rbs d'); const a = await one(`select public.diary_account_save('${e}', public.diary_basis('${e}'), 0, 'Rbs account', '[]', '[]', 'x');`);
    r = await race(tx(edit(e, { words: 'Rbs d two' }, { words: 'Rbs d' }), HOLD), tx(`select public.agent_diary_account_approve('${a}');`)); ok(!r[0].c && r[1].c && /or changed it/.test(r[1].e), 'd: ' + JSON.stringify(r)); out.d = 'refused';
    // e
    e = await add('Rbs e'); s = await seen(e); r = await race(tx(`select public.agent_diary_add(jsonb_build_object('client_key', '${id()}', 'channel', 'note', 'words', 'Rbs e2', 'corrects', '${e}')) \\g /dev/null`, HOLD), tx(seal(e, s)));
    clean(r, 'e'); ok(await row(e) === 'Rbs e|false' && r[1].o.includes(e), 'e: ' + JSON.stringify(r)); out.e = 'left open';
    // f
    e = await add('Rbs f', [P(dup)]); r = await race(tx(`select public.lead_person_join('${lead}', '${dup}', '${mary}') \\g /dev/null`, HOLD, `update public.crm_contacts set archived_at = now() where id = '${dup}';`), tx(edit(e, { day: '2026-12-02' }, { day: '2026-12-01' })));
    clean(r, 'f'); ok(r[1].o === 'true', 'f: ' + JSON.stringify(r)); out.f = 'both done';
    // g
    e = await add('Rbs g', [P(mary)]); r = await race(tx(`select public.agent_diary_tags('${e}', '${JSON.stringify([P(ned), P(mary)])}') \\g /dev/null`, HOLD), tx(edit(e, { day: '2026-12-03' }, { day: '2026-12-01' })));
    clean(r, 'g'); ok(r[1].o === 'true', 'g: ' + JSON.stringify(r)); out.g = 'both done';
    // h
    const del = (e, s) => `select public.agent_diary_delete('${e}', '${s}') ->> 'deleted';`, back = e => `select public.agent_diary_put_back('${e}') ->> 'back';`, links = e => one(`select count(*) || ':' || count(distinct contact_id) from public.crm_communication_links where communication_id = '${e}';`), gone = e => one(`select removed_at is not null from public.crm_communications where id = '${e}';`);
    e = await add('Rbs h', [P(mary)]); s = await seen(e); r = await race(tx(edit(e, { words: 'Rbs h two' }, { words: 'Rbs h' }), HOLD), tx(del(e, s)));
    clean(r, 'h'); ok(r[1].o === 'false' && await gone(e) === 'f' && await row(e) === 'Rbs h two|false', 'h: ' + JSON.stringify(r)); out.h = 'left, to read again';
    // i
    e = await add('Rbs i', [P(mary)]); s = await seen(e); r = await race(tx(del(e, s), HOLD), tx(edit(e, { words: 'Rbs i two' }, { words: 'Rbs i' })), tx(seal(e, s)), tx(`select public.agent_diary_tags('${e}', '${JSON.stringify([P(ned)])}');`));
    ok(!r[0].c && r[1].c && /has been deleted/.test(r[1].e) && !r[2].c && /"sealed": 0/.test(r[2].o) && r[2].o.includes(e) && r[3].c && /has been deleted/.test(r[3].e) && await gone(e) === 't' && await links(e) === '0:0', 'i: ' + JSON.stringify(r)); out.i = 'none goes in';
    // j
    for (const w of ['deleted', 'put back']) {
      const go = await person('Rbs Go ' + w), l2 = await one(`insert into public.leads (kind, place, property_id, contact_id) values ('seller', '1 Rbs Road', '${pid}', '${go}') returning id;`); e = await add('Rbs j', [P(go), { kind: 'lead', id: l2 }]);
      if (w === 'put back') await one(tx(del(e, await seen(e))));
      r = await race(tx(`select public.lead_person_join('${l2}', '${go}', '${mary}') \\g /dev/null`, HOLD, `update public.crm_contacts set archived_at = now(), custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', '${mary}') where id = '${go}';`), tx(w === 'deleted' ? del(e, await seen(e)) : back(e)));
      clean(r, 'j ' + w); if (w === 'deleted') await one(tx(back(e))); ok(await one(`select string_agg(distinct contact_id::text, ',') from public.crm_communication_links where communication_id = '${e}' and contact_id is not null;`) === mary, 'j ' + w + ': ' + await links(e) + JSON.stringify(r)); }
    out.j = 'both done, about the one kept';
    // k
    e = await add('Rbs k', [P(mary), P(ned)]); s = await seen(e); r = await race(tx(del(e, s), HOLD), tx(del(e, s))); clean(r, 'k'); ok(r[1].o === 'true' && await gone(e) === 't', 'k: ' + JSON.stringify(r));
    r = await race(tx(back(e), HOLD), tx(back(e))); clean(r, 'k back'); ok(await gone(e) === 'f' && await links(e) === '2:2', 'k back: ' + await links(e)); out.k = 'once each';
    // l
    e = await add('Rbs l'); s = await seen(e); r = await race(tx(`select public.agent_diary_add(jsonb_build_object('client_key', '${id()}', 'channel', 'note', 'words', 'Rbs l2', 'corrects', '${e}')) \\g /dev/null`, HOLD), tx(del(e, s)));
    clean(r, 'l'); ok(r[1].o === 'false' && await gone(e) === 'f', 'l: ' + JSON.stringify(r)); out.l = 'left, to read again';
  } catch (x) { errs.push(String(x.message || x)); } finally { try { execFileSync('sudo', [...U, 'dropdb', '--force', DB], { cwd: '/tmp' }); } catch (_) { } }
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
