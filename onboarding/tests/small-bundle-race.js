// Race test for migration 112, on a LOCAL PostgreSQL only (never the live project): "Same person" while another tap holds one of the KEPT person's
// other goals and then writes that person (the order agent_lead_person takes them in). Both must land, with no deadlock, and the goal is stamped.
//   lead     the question came from a goal        met      it came from a meeting
//   storm    four pairs, each answered by three taps at once with the kept goal being written: no deadlock, every goal agrees with its person
//   control  the same "met" race with person_join_take as it was before 112 must deadlock, to show the test would see one
// Makes a scratch database from sb_tpl (tests/small-bundle-build.sh). Made-up people only. Nothing is emailed or texted.
// Run: node onboarding/tests/small-bundle-race.js   (named .js, not .test.js, so run-all.js doesn't run it: it needs PostgreSQL)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'sbrace_' + process.pid, S = ['-u', 'postgres'], errs = []; let n = 0;
const ok = (c, m) => { n++; if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const psql = sql => new Promise(res => { const p = spawn('sudo', [...S, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e })); p.stdin.end(sql); });
const AGENT = `do $a$ begin perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated', 'aal', 'aal2')::text, false); end $a$;\n`;
const one = async sql => { const r = await psql(AGENT + sql); if (r.c) throw new Error(sql + ': ' + r.e); return r.o; };
const dead = rs => rs.some(r => /deadlock/i.test(r.e));
(async () => {
  execFileSync('sudo', [...S, 'createdb', '-T', 'sb_tpl', DB], { cwd: '/tmp' });
  try {
    const old = await one(`select pg_get_functiondef('public.person_join_take(uuid)'::regprocedure);`);
    const up = await psql('begin;\n' + fs.readFileSync(path.join(__dirname, '..', 'migrations', '112_small_bundle.sql'), 'utf8') + '\ncommit;'); if (up.c) throw new Error(up.e);
    // the one kept is still a lead with a goal of their own; the newer one, on another goal, has been connected
    const lead = async (i, nm) => { const r = JSON.parse(await one(`select public.agent_lead_create('{"kind":"seller","address":"${i} Rbsb ${nm} Race Road, Dunedin","name":"Rbsb ${nm} ${i}"}');`)); return { lead: r.id, who: r.person.contact_id }; };
    const make = async (i, src) => { const k = await lead(i, 'Kept'), d = await lead(i, 'New'); await one(`select public.agent_person_connect('${d.who}');`);
      const link = await one(src === 'met' ? `insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values ('${d.who}', 'met', gen_random_uuid(), 'new', 'Same name', '${k.who}') returning id;`
        : `update public.person_links set doubt = 'Same name', doubt_contact_id = '${k.who}' where source = 'lead' and source_id = '${d.lead}' returning id;`);
      return { k, d, link }; };
    const tap = (p, hold) => `begin; select 1 from public.leads where id = '${p.k.lead}' for update; select pg_sleep(${hold}); update public.crm_contacts set notes = 'Rbsb note' where id = '${p.k.who}'; commit;`;
    const same = p => `select public.agent_person_link_resolve('${p.link}', true);`;
    const good = async p => (await one(`select c.relationship = 'contact' and c.contact_since is not null and coalesce(c.notes, '') like '%Rbsb note%' and (select count(*) = 2 and bool_and(l.connected_at = c.contact_since) from public.leads l where l.contact_id = c.id) from public.crm_contacts c where c.id = '${p.k.who}';`)) === 't';
    const race = async (p, gap = 300) => { const x = psql(AGENT + tap(p, 0.8)); await wait(gap); return Promise.all([x, psql(AGENT + same(p))]); };
    for (const [i, src] of [[1, 'lead'], [2, 'met']]) {
      const p = await make(i, src), r = await race(p); ok(!dead(r) && r.every(x => x.c === 0) && await good(p), src + ': ' + r.map(x => x.e).join(''));
      const q = await make(i + 10, src), s = psql(AGENT + `begin; ${same(q)} select pg_sleep(0.8); commit;`); await wait(300); const t = await psql(AGENT + tap(q, 0)), u = await s; ok(!dead([t, u]) && t.c === 0 && u.c === 0 && await good(q), src + ', Same person first: ' + t.e + u.e); }
    for (let k = 0; k < 4; k++) { const p = await make(30 + k, k % 2 ? 'met' : 'lead'), rs = await Promise.all([same(p), tap(p, 0.1), same(p), tap(p, 0.05), same(p)].map(q => psql(AGENT + q)));
      ok(!dead(rs), 'storm: a deadlock'); const odd = rs.filter(x => x.c && !/Busy, try again|Nothing to check here/.test(x.e)); ok(!odd.length, 'storm: ' + odd.map(x => x.e).join('')); ok(await good(p), 'storm: a goal and its person disagree'); }
    await one(old + ';'); const p = await make(50, 'met'), r = await race(p); ok(dead(r), 'the control didn\'t deadlock, so this test proves nothing: ' + r.map(x => x.e).join(''));
  } finally { execFileSync('sudo', [...S, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(errs.length ? 'FAILED ' + JSON.stringify(errs, null, 1) : 'ok, ' + n + ' checks'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
