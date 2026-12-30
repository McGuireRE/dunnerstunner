// Race test for migration 123 (Doc signer), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at the same moment.
//   a   the same new address from two devices at once: one home, on record only, and no lead.
//   b   Make the draft tapped twice (one key): one offer, the same answer to both.
//   c   the offer from two devices (two keys): one offer, the other told there is none started.
//   d   two boxes of Home and sellers from two devices: both kept. The same box: the second is told what is there, and nothing of its is saved.
//   e   it goes to be signed while Home and sellers is saving: refused, and the title stays as it was signed.
//   f   a seller's name changes on the home's own page while the draft is being approved: whichever is first, a draft with the old name is never the approved one afterwards sent.
//   h   any other document put in twice (one key): one document. Sent twice at once: one signing, the same answer to both.
//   i   its boxes from two devices: the second is told what is there, and nothing of its is saved. Sent while a box is moving: refused, or the box is refused; never one sent that he didn't see.
//   j   a change saved as the round it would change is being locked, either way round: what is final is what went out, and no unsent change is left beside it.
//   g   the undo, after all that: refused while such a document is open, and once one was ever sent; with only one stopped before it was sent, every home, offer and record stays,
//       each shared function is word for word as it was, and an offer made here is an ordinary one.
// Control: a without lead_property_for's lock must make two homes, so the test sees it when there are two.
// Run: node onboarding/tests/doc-signer-race.js        (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), { randomUUID: id } = require('crypto');
const DB = 'docrace_' + process.pid, U = ['-u', 'postgres'], MIG = f => 'begin;' + fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8') + ';commit;';
const psql = sql => new Promise(res => { const p = spawn('sudo', [...U, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const race = async (...sqls) => { const ps = []; for (const s of sqls) { ps.push(psql(s)); await new Promise(r => setTimeout(r, 250)); } return Promise.all(ps); };
const one = async sql => { const r = await psql(sql); if (r.c) throw new Error(sql.slice(0, 200) + ': ' + r.e); return r.o; };
const ME = `select set_config('request.jwt.claims', json_build_object('email', 'rbd-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text, true) \\g /dev/null\n`;
const tx = (...s) => 'begin;\n' + ME + s.join('\n') + '\ncommit;\n', HOLD = 'select pg_sleep(0.8) \\g /dev/null', H = 'a1'.repeat(32), q = o => `'${JSON.stringify(o).replace(/'/g, "''")}'::jsonb`;
const DET = { email: 'rbd-buyer@example.com', phone: '021 555 0100', seen_docs: 'yes', sign: 'digital', price: '500000', settlement: { kind: 'relative', days: 20 }, conditions: [], purchasers: [{ first: 'Ana', last: 'Rbdbuyer', email: 'rbd-buyer@example.com', phone: '021 555 0100' }], kiwisaver: false, related: false, lawyer_approval: false, nominee: false, privacy: true };
const start = async a => JSON.parse(await one(tx(`select public.agent_doc_home(null, '${a}');`))), offer = (pid, key) => `select public.agent_doc_offer('${pid}', ${q(DET)}, '${key}');`;
const save = (pid, oid, p, was) => `select public.agent_doc_save('${pid}', ${oid ? `'${oid}'` : 'null'}, ${q(p)}, ${q(was)});`, homes = a => one(`select count(*) from public.properties where lower(address) = lower('${a}');`);
const clean = (rs, m) => rs.forEach((r, i) => ok(!r.c, `${m}: session ${i + 1} failed: ${r.e.slice(0, 300)}`));

(async () => {
  execFileSync('sudo', [...U, 'createdb', '-T', process.env.QR_TEMPLATE || 'sl_tpl', DB], { cwd: '/tmp' });
  try {
    const FN = `select string_agg(proname || md5(prosrc), ',' order by proname) from pg_proc where proname in ('guard_offer', 'is_property_party', 'timeline_signs', 'guard_offer_signing_chattels', 'offer_sign_do_tap', 'offer_sign_do_marks', 'offer_sign_do_change', 'offer_private_hit', 'offer_sign_required', 'offer_sign_open', 'offer_sign_state', 'offer_round_material', 'offer_doc_layers', 'offer_mail_allowed', 'person_link_after', 'timeline_json', 'timeline_seller_view', 'timeline_fell_clean', 'search_rows', 'diary_tags_json', 'property_remove_block');`, was = await one(FN), m = await psql(MIG('123_doc_signer.sql')); if (m.c) throw new Error('123 did not apply: ' + m.e);
    await one(`insert into public.agents (email, name) values ('rbd-agent@example.com', 'Rbd Agent') returning email;`);
    // a
    const home = a => `select public.agent_doc_home(null, '${a}')->>'property_id';`; let r = await race(tx(home('1 Rbd Road, Rbdvale'), HOLD), tx(home('1 rbd road, Rbdvale'))); clean(r, 'a');
    ok(r[0].o === r[1].o && await homes('1 Rbd Road, Rbdvale') === '1' && await one(`select profile_only from public.properties where id = '${r[0].o}';`) === 't' && await one(`select count(*) from public.leads where property_id = '${r[0].o}';`) === '0', 'a: ' + JSON.stringify(r)); out.a = 'one home, no lead';
    // control
    const d = await one(`select pg_get_functiondef('public.lead_property_for(text)'::regprocedure);`), L = "perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(a)));"; if (d.split(L).length !== 2) throw new Error('the lock was not found once');
    await one(d.replace(L, '') + ';'); await race(tx(home('2 Rbd Road, Rbdvale'), HOLD), tx(home('2 Rbd Road, Rbdvale'))); out.control = await homes('2 Rbd Road, Rbdvale') === '2' ? 'seen' : 'NOT SEEN'; ok(out.control === 'seen', 'control: without the lock there should have been two'); await one(d + ';');
    // b
    let j = await start('3 Rbd Road, Rbdvale'), p = j.property_id; const k = id(); r = await race(tx(offer(p, k), HOLD), tx(offer(p, k))); clean(r, 'b');
    ok(r[0].o === r[1].o && r[0].o.length === 36 && await one(`select count(*) from public.property_offers where property_id = '${p}';`) === '1', 'b: ' + JSON.stringify(r)); out.b = 'one offer, one answer'; const oid = r[0].o, pid = p;
    // c
    p = (await start('4 Rbd Road, Rbdvale')).property_id; r = await race(tx(offer(p, id()), HOLD), tx(offer(p, id())));
    ok(!r[0].c && r[1].c && /Start this one/.test(r[1].e) && await one(`select count(*) from public.property_offers where property_id = '${p}';`) === '1', 'c: ' + JSON.stringify(r)); out.c = 'one offer, the other told';
    // d
    j = await start('5 Rbd Road, Rbdvale'); p = j.property_id; r = await race(tx(save(p, null, { title: 'RBD5/1' }, j.now), HOLD), tx(save(p, null, { holder: 'nzret' }, j.now))); clean(r, 'd');
    let now = JSON.parse(r[1].o).now; ok(now.title === 'RBD5/1' && now.holder === 'nzret', 'd: ' + JSON.stringify(now));
    r = await race(tx(save(p, null, { title: 'RBD5/2' }, now), HOLD), tx(save(p, null, { title: 'RBD5/3' }, now))); clean(r, 'd2'); ok(JSON.parse(r[1].o).ok === false && JSON.parse(r[1].o).stale.title === 'RBD5/2' && await one(`select title_ref from public.properties where id = '${p}';`) === 'RBD5/2', 'd2: ' + JSON.stringify(r)); out.d = 'both boxes kept, the same box asked about';
    // e
    const draft = async (o, pr) => { const b = id(), mp = id(), dr = id(), f = await one(tx(`select public.agent_doc_read('${pr}', '${o}')->>'print';`)), kk = require('crypto').createHash('sha256').update(dr).digest('hex');
      await one(`begin; set local session_replication_role = replica; insert into public.offer_blanks (id, property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition, edition_checked, created_by) values ('${b}', '${pr}', gen_random_uuid(), '${H}', 1, 'rbd.pdf', 1, '[[595,842]]', 'RB', true, 'rb');
        insert into public.offer_blank_maps (id, blank_id, version, places, approved, created_by) values ('${mp}', '${b}', 1, '[]', true, 'rb');
        insert into public.offer_drafts (id, offer_id, property_id, number, blank_id, blank_sha256, map_id, details, edits, placed, needs, path, sha256, size_bytes, created_by) select '${dr}', id, '${pr}', 1, '${b}', '${H}', '${mp}', details, jsonb_build_object('items', jsonb_build_object('doc_print', '${f}'), 'term_last', 20), '[]', '[]', 'rbd-${dr}', '${kk}', 1, 'rb' from public.property_offers where id = '${o}'; commit;`); return { dr, kk }; };
    const D = await draft(oid, pid), cur = JSON.parse(await one(tx(`select public.agent_doc_read('${pid}', '${oid}');`))).now;
    const sign = `select 1 from public.property_offers where id = '${oid}' for update \\g /dev/null\nset local session_replication_role = replica;\ninsert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values ('${oid}', '${pid}', '${D.dr}', '${D.kk}', 'in_person', '[[595,842]]', '[]', '${H}', 'rb');`;
    r = await race(tx(sign, HOLD), tx(save(pid, oid, { title: 'RBD3/9' }, cur))); ok(!r[0].c && r[1].c && /gone to be signed/.test(r[1].e) && await one(`select doc->>'title' from public.property_offers where id = '${oid}';`) === '', 'e: ' + JSON.stringify(r)); out.e = 'refused, nothing changed';
    // f
    j = await start('6 Rbd Road, Rbdvale'); p = j.property_id; const s = id(); await one(tx(save(p, null, { sellers: [{ id: s, name: 'Rbd Robin', email: '' }] }, j.now))); const o6 = await one(tx(offer(p, id()))), D6 = await draft(o6, p);
    r = await race(tx(`update public.property_people set legal_name = 'Rbd Casey' where id = '${s}';`, HOLD), tx(`select public.agent_draft_approve('${D6.dr}', '${D6.kk}', '{}')->>'ok';`)); ok(!r[0].c, 'f: ' + r[0].e);
    const rel = await psql(tx(`select set_config('offers.fn', 'on', true) \\g /dev/null`, `insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values ('${o6}', '${p}', '${D6.dr}', '${D6.kk}', 'in_person', '[[595,842]]', '[]', '${H}', 'rb');`)); ok(rel.c && /have changed since this draft/.test(rel.e), 'f: it was released with the old name: ' + JSON.stringify(rel)); out.f = 'never sent with the old name';
    // h
    p = JSON.parse(await one(tx(`select public.agent_doc_home(null, '7 Rbd Road, Rbdvale', true);`))).property_id; const dd = id(), who = id(), k7 = id(), pth = `properties/${p}/docs/rbd.pdf`;
    await one(`begin; set local session_replication_role = replica; insert into public.property_documents (id, property_id, kind, name, title, path, bucket, source, created_by, mime_type, size_bytes, sha256) values ('${dd}', '${p}', 'Other', 'rbd.pdf', 'Rbd form', '${pth}', 'property-files', 'uploaded', 'rb', 'application/pdf', 1, '${H}'); insert into public.offer_file_hashes (path, sha256, size_bytes, confirmed_by) values ('${pth}', '${H}', 1, 'rb'); commit;`);
    const st = `select public.agent_doc_start('${p}', '${k7}', ${q({ name: 'Rbd form', document_id: dd, sizes: [[595, 842]], print: H, sides: [[{ id: who, name: 'Rbd Sam', email: '' }]] })})->>'offer_id';`;
    r = await race(tx(st, HOLD), tx(st)); clean(r, 'h'); ok(r[0].o === r[1].o && await one(`select count(*) from public.property_offers where property_id = '${p}';`) === '1', 'h: ' + JSON.stringify(r)); const o7 = r[0].o;
    const box = y => ({ id: 'sigsam1', who, kind: 'signature', page: 1, x: 60, y, w: 120, h: 22 }), put = (b, was) => `select public.agent_doc_places('${o7}', ${q({ boxes: b })}, ${q({ boxes: was })});`;
    // i
    r = await race(tx(put([box(300)], []), HOLD), tx(put([box(500)], []))); clean(r, 'i'); ok(JSON.parse(r[0].o).ok && !JSON.parse(r[1].o).ok && JSON.parse(r[1].o).stale.boxes[0].y === 300, 'i: ' + JSON.stringify(r));
    const seen = y => q({ name: 'Rbd form', sides: [[{ id: who, name: 'Rbd Sam', email: '' }]], boxes: [box(y)] }), send = y => `select public.agent_doc_release('${o7}', 'in_person', ${seen(y)})->>'id';`;
    r = await race(tx(put([box(320)], [box(300)]), HOLD), tx(send(300))); ok(!r[0].c && r[1].c && /since you opened it/.test(r[1].e), 'i2: ' + JSON.stringify(r)); out.i = 'the second told; not sent unseen';
    r = await race(tx(send(320), HOLD), tx(send(320))); clean(r, 'h2'); ok(r[0].o === r[1].o && await one(`select count(*) from public.offer_signings where offer_id = '${o7}';`) === '1' && await one(`select count(*) from public.offer_drafts where offer_id = '${o7}';`) === '1', 'h2: ' + JSON.stringify(r)); out.h = 'one document, one signing';
    // j: the round's own row put in as offer_round_lock puts it, under the offer's lock
    const lockIt = async (first, y) => {
      const s7 = await one(`select id from public.offer_signings where offer_id = '${o7}' and status = 'ready';`), lock = `select 1 from public.property_offers where id = '${o7}' for update \\g /dev/null
select set_config('session_replication_role', 'replica', true) \\g /dev/null
insert into public.offer_documents (id, offer_id, property_id, number, draft_id, draft_sha256) select '${s7}', offer_id, property_id, 1, draft_id, draft_sha256 from public.offer_signings where id = '${s7}';
select set_config('session_replication_role', 'origin', true), set_config('offers.fn', 'on', true) \\g /dev/null
insert into public.offer_rounds (offer_id, property_id, signing_id, number, draft_id, draft_sha256, places_sha256, path, sha256, size_bytes, execution, chain_last, locked_by, document_id, doc_round, side, changes, lifted, outstanding) select offer_id, property_id, id, 1, draft_id, draft_sha256, places_sha256, 'rbd-round', '${'c3'.repeat(32)}', 1, '{}', '${H}', 'rb', '${s7}', 1, 'purchaser', 0, '[]', '[]' from public.offer_signings where id = '${s7}';`, edit = put([box(y + 20)], [box(y)]);
      const rs = first === 'lock' ? await race(tx(lock, HOLD), tx(edit)) : await race(tx(edit, HOLD), tx(lock)); return rs; };
    r = await lockIt('edit', 320); clean(r, 'j'); const left = await one(`select (doc ? 'next')::text || (doc#>>'{boxes,0,y}') || status from public.property_offers where id = '${o7}';`); ok(left === 'false320.0accepted', 'j: ' + left);
    await one(`begin; set local session_replication_role = replica; delete from public.offer_agreements where offer_id = '${o7}'; delete from public.offer_rounds where offer_id = '${o7}'; delete from public.offer_documents where offer_id = '${o7}'; update public.property_offers set status = 'received' where id = '${o7}'; commit;`);
    r = await lockIt('lock', 320); const left2 = await one(`select (doc ? 'next')::text || (doc#>>'{boxes,0,y}') || status from public.property_offers where id = '${o7}';`); ok(!r[0].c && r[1].c && /signed this/.test(r[1].e) && left2 === 'false320.0accepted', 'j2: ' + left2 + JSON.stringify(r)); out.j = 'final as it went out, both ways round';
    // g
    const UNDO = () => psql(MIG('123_doc_signer_undo.sql')), NO = u => u.c && /open or already sent to sign/.test(u.e); ok(NO(await UNDO()), 'g: undone with one signed');
    await one(`begin; set local session_replication_role = replica; delete from public.offer_agreements where offer_id = '${o7}'; delete from public.offer_rounds where offer_id = '${o7}'; delete from public.offer_documents where offer_id = '${o7}'; update public.property_offers set status = 'withdrawn' where id = '${o7}'; update public.offer_signings set status = 'cancelled' where offer_id = '${o7}'; commit;`);
    ok(NO(await UNDO()), 'g: undone with one that was sent, then stopped');
    await one(`begin; set local session_replication_role = replica; delete from public.offer_signers where signing_id in (select id from public.offer_signings where offer_id = '${o7}'); delete from public.offer_signings where offer_id = '${o7}'; update public.property_offers set status = 'received' where id = '${o7}'; commit;`);
    ok(NO(await UNDO()), 'g: undone with one open and never sent'); await one(tx(`select public.agent_offer_status('${o7}', 'withdrawn', now());`));
    const COUNT = `select (select count(*) from public.properties) || '|' || (select count(*) from public.property_offers) || '|' || (select count(*) from public.offer_events) || '|' || (select count(*) from public.offer_signings) || '|' || (select count(*) from public.property_people);`, had = await one(COUNT), un = await psql(MIG('123_doc_signer_undo.sql')); ok(!un.c, 'g: ' + un.e);
    ok(await one(FN) === was && await one(COUNT) === had && await one(`select count(*) from pg_proc where proname like 'agent\\_doc\\_%' or proname like 'doc\\_%' or proname in ('guard_doc_facts', 'offer_sign_doc');`) === '0' && await one(`select count(*) from pg_trigger where tgname in ('guard_doc_facts', 'doc_any_final');`) === '0' && await one(`select count(*) from public.doc_forms;`) === '1', 'g: not as it was'); out.g = 'as before, nothing lost';
    const again = await psql(tx(`select public.agent_offer_correct('${o6}', ${q(Object.assign({}, DET, { price: '510000' }))}, 'By phone')->>'price';`)); ok(!again.c && again.o === '510000', 'g: an offer made here is not an ordinary one: ' + JSON.stringify(again));
  } finally { execFileSync('sudo', [...U, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify(out)); if (errs.length) { console.error('FAILED\n' + errs.join('\n')); process.exit(1); } console.log('PASS');
})().catch(e => { console.error(e); process.exit(1); });
