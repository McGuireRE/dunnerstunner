// Race test for migration 080, section 3 (one order per home), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at
// the same moment; each pair is run with the first one holding its locks for 0.8 s.
//   a   an order saved while an appraisal of that home is being sent: it waits, the sent copy keeps the order it was sealed with.
//   b   an appraisal sent while an order is being saved: it waits, and what is sealed is the new order.
//   c   a Sections screen saving the order it knew, while the new order is being saved, through agent_appraisal_save and straight to the table.
//   d   the same the other way round: the older save first, the order waiting for it.
//   e   two orders at once for one home: one of the two, whole, on the home and on the draft.
//   f   photos removed while an order is being saved, and the other way round: both done, nothing lost.
//   g   a comparable's order while its appraisal is being sent: refused; two orders of one comparable: one of them, whole; a photo filed from the
//       phone while the order is being saved: last.
//   h   a draft whose wording no longer passes the wording check: the home's order is saved, that draft keeps its list and says so.
// Control: c without the trigger must leave the older order on the draft, so the test sees it when it happens.
// Makes a scratch database from a template holding tests/pg-standin.sql, tests/photos-standin.sql and migration 080, with invented rows (Rbrace).
// Run: PH_TEMPLATE=<that database> node onboarding/tests/photos-race.js   (PGHOST, PGPORT and PGUSER say where; PH_BIN the PostgreSQL programs).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), path = require('path');
const T = process.env.PH_TEMPLATE, BIN = process.env.PH_BIN || '/usr/lib/postgresql/16/bin', DB = 'phrace_' + process.pid;
if (!T) { console.error('Say which database to copy: PH_TEMPLATE'); process.exit(1); }
const psql = sql => new Promise(res => { const t0 = Date.now(), p = spawn(path.join(BIN, 'psql'), ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-']); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim(), ms: Date.now() - t0 })); p.stdin.end(sql); });
const errs = [], ok = (c, m) => { if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const one = async sql => { const r = await psql(sql); if (r.c) throw new Error(sql + ': ' + r.e); return r.o.split('\n').pop(); };
const race = async (...sqls) => { const ps = []; for (const s of sqls) { ps.push(psql(s)); await wait(300); } const rs = await Promise.all(ps); rs.forEach((r, i) => ok(!/deadlock/i.test(r.e), 'deadlock in ' + sqls[i].slice(0, 90))); return rs; };
const ME = `select set_config('request.jwt.claims', '{"email":"agent@example.test","sub":"00000000-0000-4000-8000-0000000000e4","role":"authenticated"}', false);`;
const tx = (sql, hold) => `${ME} begin; ${sql} ${hold ? 'select pg_sleep(0.8);' : ''} commit;`;
const arr = L => `array[${L.map(x => `'${x}'`).join(',')}]::uuid[]`, js = L => `'${JSON.stringify(L)}'::jsonb`;
// one home with three photos (its order set: 1, 2, 3) and one draft naming all three
async function home() {
  return JSON.parse(await one(`${ME} do $x$ declare h uuid; q uuid[] := '{}'; p uuid; a uuid; c uuid; m uuid[] := '{}'; begin
    insert into public.properties (address) values ('1 Rbrace Street') returning id into h;
    for i in 1..3 loop insert into public.property_documents (property_id, kind, name, path, bucket, source, taken_at) values (h, 'Photo', 'p' || i, 'properties/' || h || '/photos/' || i || '.jpg', 'property-files', 'uploaded', now() - (9 - i) * interval '1 day') returning id into p; q := q || p; end loop;
    insert into public.appraisal_views (property_id, title, address, setup, sections) values (h, 'Rbrace', '1 Rbrace Street', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', to_jsonb(q))), jsonb_build_array(jsonb_build_object('type', 'home', 'photos', to_jsonb(q)))) returning id into a;
    insert into public.appraisal_comps (appraisal_id, address) values (a, '2 Rbrace Street') returning id into c;
    for i in 1..3 loop insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', 'appraisals/' || a || '/comps/' || c || '/' || i || '.jpg', '{"mimetype":"image/jpeg","size":"1000"}');
      insert into public.appraisal_media (appraisal_id, comp_id, path, position) values (a, c, 'appraisals/' || a || '/comps/' || c || '/' || i || '.jpg', i) returning id into p; m := m || p; end loop;
    perform public.agent_photo_order_save(h, q);
    create temp table made as select jsonb_build_object('h', h, 'q', q, 'a', a, 'c', c, 'm', m) j; end $x$; select j from made;`));
}
const order = (x, L) => `select public.agent_photo_order_save('${x.h}', ${arr(L)});`;
// what agent_appraisal_send does with the parts that matter here: the appraisal's row held, the list read, the status set
const send = (x, hold) => `${ME} begin; do $x$ declare r public.appraisal_views; begin select * into r from public.appraisal_views where id = '${x.a}' for update; if r.status = 'sent' then raise exception 'already'; end if; ${hold ? 'perform pg_sleep(0.8);' : ''}
  insert into public.sealed values (r.id, r.sections->0->'photos'); perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = r.id; perform set_config('app.appraisal_send', '', true); end $x$; commit;`;
const save = (x, L) => `select public.agent_appraisal_save('${x.a}', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', ${js(L)})), null, jsonb_build_array(jsonb_build_object('type', 'home', 'photos', ${js(L)})), null, null, null, null);`;
const straight = (x, L) => `update public.appraisal_views set setup = jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', ${js(L)})), sections = jsonb_build_array(jsonb_build_object('type', 'home', 'photos', ${js(L)})) where id = '${x.a}';`;
const state = async x => JSON.parse(await one(`select jsonb_build_object('home', (select jsonb_agg(h.id order by h.n) from public.home_photo_order('${x.h}') h where h.live), 'setup', v.setup->'home'->'photos', 'sec', v.sections->0->'photos', 'status', v.status, 'sealed', (select s.list from public.sealed s where s.id = v.id)) from public.appraisal_views v where v.id = '${x.a}';`));
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
(async () => {
  execFileSync(path.join(BIN, 'createdb'), ['-T', T, DB]);
  try {
    await one('create table public.sealed (id uuid, list jsonb);'); let x, s, r; const out = {};
    x = await home(); let N = [x.q[2], x.q[0], x.q[1]];
    r = await race(send(x, true), tx(order(x, N))); s = await state(x);
    ok(r.every(y => !y.c) && r[1].ms > 400 && s.status === 'sent' && same(s.sealed, x.q) && same(s.sec, x.q) && same(s.setup, x.q) && same(s.home, N), 'a: ' + JSON.stringify([r, s])); out.a = 'the sent copy kept its order, the home took the new one';
    x = await home(); N = [x.q[2], x.q[0], x.q[1]]; r = await race(tx(order(x, N), true), send(x)); s = await state(x);
    ok(r.every(y => !y.c) && r[1].ms > 400 && s.status === 'sent' && same(s.sealed, N) && same(s.sec, N), 'b: ' + JSON.stringify([r, s])); out.b = 'sealed in the new order';
    for (const [k, w] of [['c', save], ['c2', straight]]) { x = await home(); N = [x.q[2], x.q[0], x.q[1]]; r = await race(tx(order(x, N), true), tx(w(x, x.q))); s = await state(x); ok(r.every(y => !y.c) && r[1].ms > 400 && same(s.setup, N) && same(s.sec, N) && same(s.home, N), k + ': ' + JSON.stringify([r, s])); }
    for (const [k, w] of [['d', save], ['d2', straight]]) { x = await home(); N = [x.q[2], x.q[0], x.q[1]]; r = await race(tx(w(x, x.q), true), tx(order(x, N))); s = await state(x); ok(r.every(y => !y.c) && r[1].ms > 400 && same(s.setup, N) && same(s.sec, N) && same(s.home, N), k + ': ' + JSON.stringify([r, s])); }
    out.cd = 'the new order each time, by the function and straight to the table';
    x = await home(); N = [x.q[2], x.q[0], x.q[1]]; const N2 = [x.q[1], x.q[2], x.q[0]]; r = await race(tx(order(x, N), true), tx(order(x, N2))); s = await state(x);
    ok(r.every(y => !y.c) && same(s.home, N2) && same(s.setup, N2) && same(s.sec, N2), 'e: ' + JSON.stringify([r, s])); out.e = 'the later one, whole';
    const rm = y => `select public.agent_photos_do('${y.h}', ${arr([y.q[1], y.q[0]])}, 'remove');`;
    x = await home(); r = await race(tx(order(x, [x.q[2], x.q[1], x.q[0]]), true), tx(rm(x))); s = await state(x); ok(r.every(y => !y.c) && same(s.home, [x.q[2]]) && s.setup.length === 3, 'f: ' + JSON.stringify([r, s]));
    x = await home(); r = await race(tx(rm(x), true), tx(order(x, [x.q[2], x.q[1], x.q[0]]))); s = await state(x); ok(r.every(y => !y.c) && same(s.home, [x.q[2]]) && s.setup.length === 3, 'f2: ' + JSON.stringify([r, s])); out.f = 'both done, the draft\'s list whole';
    const co = (y, L) => `select public.agent_appraisal_photo_order('${y.a}', '${y.c}', ${arr(L)});`, comp = y => one(`select jsonb_agg(id order by position, created_at, id) from public.appraisal_media where comp_id = '${y.c}'`).then(JSON.parse);
    x = await home(); r = await race(send(x, true), tx(co(x, [x.m[2], x.m[0], x.m[1]]))); ok(!r[0].c && r[1].c && /never changes/.test(r[1].e) && same(await comp(x), x.m), 'g sent: ' + JSON.stringify(r));
    x = await home(); r = await race(tx(co(x, [x.m[2], x.m[0], x.m[1]]), true), tx(co(x, [x.m[1], x.m[2], x.m[0]]))); ok(r.every(y => !y.c) && same(await comp(x), [x.m[1], x.m[2], x.m[0]]), 'g two: ' + JSON.stringify(r));
    x = await home(); const key = '00000000-0000-4000-8000-000000000' + String(process.pid % 1000).padStart(3, '0'), pth = `appraisals/${x.a}/comps/${x.c}/${key}.jpg`; await one(`insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', '${pth}', '{"mimetype":"image/jpeg","size":"1000"}');`);
    r = await race(tx(co(x, [x.m[2], x.m[0], x.m[1]]), true), tx(`select public.agent_appraisal_photo_add('${x.a}', '${x.c}', '${JSON.stringify({ key, path: pth, mime_type: 'image/jpeg', size_bytes: 1000 })}'::jsonb);`)); { const L = await comp(x); ok(r.every(y => !y.c) && L.length === 4 && same(L.slice(0, 3), [x.m[2], x.m[0], x.m[1]]), 'g filed: ' + JSON.stringify([r, L])); }
    out.g = 'refused while sent; one order, whole; a new photo last';
    x = await home(); await one(`alter table public.appraisal_views disable trigger appraisal_views_guard; update public.appraisal_views set title = 'Rbrace sold as is' where id = '${x.a}'; alter table public.appraisal_views enable trigger appraisal_views_guard;`);
    { const j = JSON.parse(await one(`${ME} ${order(x, [x.q[2], x.q[0], x.q[1]])}`)); s = await state(x); ok(j.not_followed === 1 && j.appraisals === 0 && same(s.home, [x.q[2], x.q[0], x.q[1]]) && same(s.setup, x.q), 'h: ' + JSON.stringify([j, s])); }
    await one(`alter table public.appraisal_views disable trigger appraisal_views_guard; update public.appraisal_views set title = 'Rbrace' where id = '${x.a}'; alter table public.appraisal_views enable trigger appraisal_views_guard;`);
    await one(`${ME} ${save(x, x.q)}`); s = await state(x); ok(same(s.setup, [x.q[2], x.q[0], x.q[1]]), 'h then saved: ' + JSON.stringify(s)); out.h = 'the home\'s order saved; the draft follows when it is next saved';
    await one('alter table public.appraisal_views disable trigger appraisal_views_photo_order;');
    x = await home(); N = [x.q[2], x.q[0], x.q[1]]; r = await race(tx(order(x, N), true), tx(save(x, x.q))); s = await state(x); ok(same(s.setup, x.q), 'control: the older order was not seen without the trigger'); out.control = 'without the trigger the older order comes back';
    console.log(JSON.stringify(out, null, 1));
  } catch (e) { errs.push(String(e)); } finally { execFileSync(path.join(BIN, 'dropdb'), [DB]); }
  console.log(errs.length ? 'FAILED\n' + errs.join('\n') : 'photos-race: all passed'); process.exit(errs.length ? 1 : 0);
})();
