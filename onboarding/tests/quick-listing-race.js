// Race test for migration 122 (the quick listing), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at the same moment.
//   a   a double tap: the same key twice at once. One home, one agreement, one appraisal, and the same answer to both.
//   b   the same new address from two devices (two keys): the second is told it is on file. One home.
//   c   the same home on file from two devices: both get the one agreement and the one appraisal, nobody on it twice.
//   d   the home's agreement goes to be signed while Next is on its way: refused, and nobody is added to it.
//   g   the second owner changes the legal advice answer, or sends it to a lawyer, as the first is signing: refused, and the answer is the one that was signed.
//   e   the undo, after all that: everything made stays, and the sealing function and the owners' own functions are as they were before 122.
//   f   the draft saves itself on his computer (agent_agreement_keep) while Next is on its way from his phone: both finish, and both changes are there.
// Control of f: without the agreement's own lock first, the two must wait for each other for ever (deadlock detected), so the test sees it when they do.
// Control: c without the lock on the home must make two agreements, so the test sees it when there is one.
// Makes a scratch database from the stand-in (QR_TEMPLATE, default sl_tpl: tests/seal-build.sh, then 116 to 120), applies 122, then invented people (Rbq names).
// Run: node onboarding/tests/quick-listing-race.js        (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), { randomUUID: id } = require('crypto');
const DB = 'quickrace_' + process.pid, U = ['-u', 'postgres'], MIG = f => 'begin;' + fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8') + ';commit;';
const psql = sql => new Promise(res => { const p = spawn('sudo', [...U, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const race = async (...sqls) => { const ps = []; for (const s of sqls) { ps.push(psql(s)); await new Promise(r => setTimeout(r, 250)); } return Promise.all(ps); };
const one = async sql => { const r = await psql(sql); if (r.c) throw new Error(sql.slice(0, 200) + ': ' + r.e); return r.o; };
const ME = `select set_config('request.jwt.claims', json_build_object('email', 'rbq-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text, true) \\g /dev/null\n`;
const tx = (...s) => 'begin;\n' + ME + s.join('\n') + '\ncommit;\n', HOLD = 'select pg_sleep(0.8) \\g /dev/null', WHO = '[{"legal_name":"Rbq Robin","email":"rbq-robin@example.com"}]';
const go = (key, pid, addr, fn) => `select public.${fn || 'agent_quick_list'}('${key}', ${pid ? `'${pid}'` : 'null'}, ${addr ? `'${addr}'` : 'null'}, false, '${WHO}');`;
const count = async pid => one(`select (select count(*) from public.agreements where property_id = '${pid}') || '|' || (select count(*) from public.appraisal_views where property_id = '${pid}') || '|' || (select count(*) from public.agreement_people p join public.agreements a on a.id = p.agreement_id where a.property_id = '${pid}');`);
const home = a => one(`insert into public.properties (address) values ('${a}') returning id;`), clean = (rs, m) => rs.forEach((r, i) => ok(!r.c, `${m}: session ${i + 1} failed: ${r.e.slice(0, 300)}`));

(async () => {
  execFileSync('sudo', [...U, 'createdb', '-T', process.env.QR_TEMPLATE || 'sl_tpl', DB], { cwd: '/tmp' });
  try {
    await one(fs.readFileSync(path.join(__dirname, 'quick-listing-standin.sql'), 'utf8')); const FN = `select string_agg(md5(prosrc), ',' order by oid::regprocedure::text) from pg_proc where proname in ('appraisal_snapshot_build', 'vendor_set_legal', 'vendor_send_to_lawyer', 'vendor_upsert_person');`, was = await one(FN), m = await psql(MIG('122_quick_listing.sql')); if (m.c) throw new Error('122 did not apply: ' + m.e);
    await one(`insert into public.agents (email, name) values ('rbq-agent@example.com', 'Rbq Agent') returning email;`);
    // a
    const k = id(); let r = await race(tx(go(k, '', '1 Rbq Road, Rbqvale'), HOLD), tx(go(k, '', '1 Rbq Road, Rbqvale'))); clean(r, 'a');
    const a = JSON.parse(r[0].o || '{}'); ok(r[0].o === r[1].o && await count(a.property_id) === '1|1|1' && await one(`select count(*) from public.properties where address = '1 Rbq Road, Rbqvale';`) === '1', 'a: ' + JSON.stringify(r)); out.a = 'one of each, one answer';
    // b
    r = await race(tx(go(id(), '', '2 Rbq Road, Rbqvale'), HOLD), tx(go(id(), '', '2 Rbq Road, Rbqvale')));
    ok(!r[0].c && r[1].c && /already on file/.test(r[1].e) && await one(`select count(*) from public.properties where address = '2 Rbq Road, Rbqvale';`) === '1', 'b: ' + JSON.stringify(r)); out.b = 'one home, the other told';
    // c
    let p = await home('3 Rbq Road, Rbqvale'); r = await race(tx(go(id(), p), HOLD), tx(go(id(), p))); clean(r, 'c');
    ok(JSON.parse(r[0].o).agreement_id === JSON.parse(r[1].o).agreement_id && JSON.parse(r[0].o).appraisal_id === JSON.parse(r[1].o).appraisal_id && await count(p) === '1|1|1', 'c: ' + await count(p)); out.c = 'one agreement, one appraisal';
    // control: c again with the home's lock taken out
    const d = await one(`select pg_get_functiondef('public.agent_quick_list(uuid,uuid,text,boolean,jsonb)'::regprocedure);`), L = 'from public.properties where id = pid for update;'; if (d.split(L).length !== 2) throw new Error('the lock was not found once');
    await one(d.replace('public.agent_quick_list(', 'public.rbq_list(').replace(L, 'from public.properties where id = pid;') + ';'); p = await home('4 Rbq Road, Rbqvale'); await race(tx(go(id(), p, '', 'rbq_list'), HOLD), tx(go(id(), p, '', 'rbq_list')));
    out.control = (await count(p)).startsWith('2|') ? 'seen' : 'NOT SEEN ' + await count(p); ok(out.control === 'seen', 'control c: without the lock there should have been two: ' + out.control);
    // d
    p = await home('5 Rbq Road, Rbqvale'); const ag = JSON.parse((await psql(tx(go(id(), p)))).o).agreement_id;
    r = await race(tx(`select 1 from public.properties where id = '${p}' for update \\g /dev/null`, `update public.agreements set status = 'sent' where id = '${ag}';`, HOLD), tx(go(id(), p).replace('Rbq Robin', 'Rbq Casey').replace('rbq-robin', 'rbq-casey')));
    ok(!r[0].c && r[1].c && /with them to sign/.test(r[1].e) && await count(p) === '1|1|1', 'd: ' + JSON.stringify(r) + await count(p)); out.d = 'refused, nobody added';
    // f. The autosave has the agreement and is about to touch the home; the listing starts in between
    const keep = (ag, bed) => `select (public.agent_agreement_keep('${ag}', (select updated_at from public.agreements where id = '${ag}'), (select config from public.agreements where id = '${ag}') || '{"pct":"7.7"}', (select answers from public.agreements where id = '${ag}') || '{"pBed":"${bed}"}')->>'ok');`;
    const held = ag => `select 1 from public.agreements where id = '${ag}' for update \\g /dev/null`, both = async (h, fn) => { const pp = await home(h), g = JSON.parse((await psql(tx(go(id(), pp)))).o).agreement_id;
      const q = await race(tx(held(g), HOLD, keep(g, 5)), tx(go(id(), pp, '', fn).replace('Rbq Robin', 'Rbq Casey').replace('rbq-robin', 'rbq-casey'))); return { q, pp, g }; };
    const f = await both('6 Rbq Road, Rbqvale'); clean(f.q, 'f');
    ok(f.q[0].o === 'true' && await count(f.pp) === '1|1|2' && await one(`select (config->>'pct') || (answers->>'pBed') from public.agreements where id = '${f.g}';`) === '7.75' && await one(`select description->>'pBed' from public.properties where id = '${f.pp}';`) === '5', 'f: ' + JSON.stringify(f.q) + await count(f.pp)); out.f = 'both done, nothing lost';
    const A = 'if gid is not null then perform 1 from public.agreements where id = gid for update; perform 1 from public.agreement_people where agreement_id = gid order by id for update; end if;'; if (d.split(A).length !== 2) throw new Error('the agreement\'s lock was not found once');
    await one(d.replace('public.agent_quick_list(', 'public.rbq_back(').replace(A, '') + ';'); const fc = await both('7 Rbq Road, Rbqvale', 'rbq_back');
    out.controlF = fc.q.some(x => /deadlock detected/.test(x.e)) ? 'seen' : 'NOT SEEN'; ok(out.controlF === 'seen', 'control f: the old order should have deadlocked: ' + JSON.stringify(fc.q));
    // g
    p = await home('8 Rbq Road, Rbqvale'); const g8 = JSON.parse((await psql(tx(go(id(), p)))).o).agreement_id, u8 = id(); await one(`insert into auth.users (id, email) values ('${u8}', 'rbq-second@example.com'); update public.agreements set status = 'sent', legal = '{"choice":"have"}' where id = '${g8}'; insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values ('${g8}', 2, 'Rbq Second', 'rbq-second@example.com', '${u8}');`);
    const signs = `begin; select 1 from public.agreements where id = '${g8}' for update \\g /dev/null\nupdate public.agreement_people set signed_at = now() where agreement_id = '${g8}' and position = 1; select pg_sleep(0.8) \\g /dev/null\ncommit;`, second = s => `begin; select set_config('request.jwt.claims', '{"sub":"${u8}","email":"rbq-second@example.com","role":"authenticated"}', true) \\g /dev/null\nselect ${s}; commit;`;
    r = await Promise.all([psql(signs), ...[`public.vendor_set_legal('${g8}', 'waive')`, `public.vendor_send_to_lawyer('${g8}', 'Rbq Law', '', 'rbq@law.example', null)`].map(x => new Promise(z => setTimeout(z, 250)).then(() => psql(second(x))))]);
    ok(!r[0].c && r[1].c && /can't change now/.test(r[1].e) && r[2].c && /already signed/.test(r[2].e) && await one(`select (legal->>'choice') || status from public.agreements where id = '${g8}';`) === 'havesent', 'g: ' + JSON.stringify(r)); out.g = 'refused, as it was signed';
    // e
    const had = await one('select count(*) from public.agreements;'), un = await psql(MIG('122_quick_listing_undo.sql')); ok(!un.c, 'e: ' + un.e);
    ok(await one(FN) === was && await one(`select count(*) from pg_proc where proname in ('agent_quick_list', 'appraisal_basic_ready');`) === '0' && await one(`select count(*) from pg_trigger where tgname = 'appraisal_views_basic';`) === '0' && await one('select count(*) from public.agreements;') === had, 'e: not as it was'); out.e = 'as before, nothing lost';
  } finally { execFileSync('sudo', [...U, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify(out)); if (errs.length) { console.error('FAILED\n' + errs.join('\n')); process.exit(1); } console.log('PASS');
})().catch(e => { console.error(e); process.exit(1); });
