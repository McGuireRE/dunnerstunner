// Two devices, or a page and a tap, at the same moment (113): nothing lost, nothing written over in silence, nobody stuck. On a local copy of the
// database, never live: bash onboarding/tests/autosave-build.sh first. Run: node onboarding/tests/autosave-race.js
const { spawn, spawnSync, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'asrace_' + process.pid, S = ['-u', 'postgres'], errs = []; let n = 0; const ok = (c, m) => { n++; if (!c) errs.push(m); }, wait = ms => new Promise(r => setTimeout(r, ms));
const TIM = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated', 'aal', 'aal2', 'sub', gen_random_uuid())::text, false) \\g /dev/null\n`;
const sql = s => { const r = spawnSync('sudo', [...S, 'psql', '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp', input: TIM + s }); if (r.status) throw new Error(String(r.stderr)); return String(r.stdout).trim(); };
const go = s => new Promise(res => { const p = spawn('sudo', [...S, 'psql', '-d', DB, '-Atq', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', () => res({ o: o.trim(), e: e.trim() })); p.stdin.end(TIM + s); });
const J = o => `'${JSON.stringify(o)}'::jsonb`, held = s => `begin;\n${s}\nselect pg_sleep(1);\ncommit;`;
(async () => {
  execFileSync('sudo', [...S, 'createdb', '-T', 'as_tpl', DB], { cwd: '/tmp' });
  try {
    sql('begin;\n' + fs.readFileSync(path.join(__dirname, '..', 'migrations', '113_autosave.sql'), 'utf8') + '\ncommit;');
    const mk = (nm, st) => { const r = JSON.parse(sql(`select public.agent_lead_create(${J({ kind: 'seller', address: st + ' Rbar Street, Mosgiel, Dunedin', name: nm })});`)); return { ld: r.id, who: r.person.contact_id, hm: r.property_id }; };
    const A = mk('Pat Rbarexample', '14'), lead = (p, was) => `select public.agent_lead_keep('${A.ld}', ${J(p)}, ${J(was)});`, per = (p, was, v) => `select public.agent_person_keep('${A.who}', ${J(p)}, ${J(was)}, '${v}');`;
    // a lead: different boxes on two devices both stay; the same box is his to settle
    let r = await Promise.all([go(held(lead({ notes: 'One' }, { notes: '' }))), wait(300).then(() => go(lead({ said: 'Two' }, { said: '' })))]); ok(r.every(x => /"ok": true/.test(x.o)) && sql(`select notes || '|' || said from public.leads where id = '${A.ld}';`) === 'One|Two', 'two boxes: ' + r.map(x => x.o + x.e));
    r = await Promise.all([go(held(lead({ notes: 'One a' }, { notes: 'One' }))), wait(300).then(() => go(lead({ notes: 'One b' }, { notes: 'One' })))]); ok(/"ok": true/.test(r[0].o) && /"stale": \{"notes": "One a"\}/.test(r[1].o) && sql(`select notes from public.leads where id = '${A.ld}';`) === 'One a', 'one box: ' + r.map(x => x.o + x.e));
    // a person: the same, with a line for each visit
    r = await Promise.all([go(held(per({ notes: 'P one' }, { notes: '' }, 'a'))), wait(300).then(() => go(per({ notes: 'P two' }, { notes: '' }, 'b')))]); ok(/"ok": true/.test(r[0].o) && /"stale": \{"notes": "P one"\}/.test(r[1].o), 'one person, two devices: ' + r.map(x => x.o + x.e));
    // the page keeping words as he taps something else on the same person, many times over: each finishes, and every line follows on from the one before
    const L = []; for (let i = 0; i < 12; i++) { L.push(go(per({ sell_motivation: 'm' + i }, { sell_motivation: 'm' + (i - 1) }, 'c' + i % 2))); L.push(go(`select public.agent_contact_save('${A.who}', ${J({ notes: 'tap ' + i })});`)); L.push(go(`select public.agent_person_keep_done('${A.who}', 'c${i % 2}');`)); if (i % 3 === 2) await wait(60); }
    const all = await Promise.all(L), odd = all.filter(x => x.e && !/Busy, try again/.test(x.e)); ok(!odd.length, 'a storm of them: ' + odd.map(x => x.e)); ok(!all.some(x => /deadlock/i.test(x.e)), 'no deadlock');
    ['a', 'b', 'c0', 'c1'].forEach(v => sql(`select public.agent_person_keep_done('${A.who}', '${v}');`));
    ok(sql(`select count(*) from (select before, lag(after) over (partition by what order by at) prev from public.crm_contact_changes where contact_id = '${A.who}' and what in ('notes', 'want')) z where prev is not null and prev is distinct from before;`) === '0', 'the lines follow on: ' + sql(`select string_agg(what || ':' || coalesce(before->>'notes', before->>'motivation', '-') || '>' || coalesce(after->>'notes', after->>'motivation', '-'), ' ' order by what, at) from public.crm_contact_changes where contact_id = '${A.who}' and what in ('notes','want');`));
    ok(sql(`select count(*) from public.crm_keep_visits;`) === '0', 'no visit left open');
    ok(sql(`select c.notes = (select after->>'notes' from public.crm_contact_changes where contact_id = c.id and what = 'notes' order by at desc limit 1) from public.crm_contacts c where id = '${A.who}';`) === 't', 'and the last says what is there');
    // a home: two facts at once
    const home = (p, was) => `select public.agent_profile_keep('${A.hm}', ${J(p)}, ${J(was)});`; r = await Promise.all([go(held(home({ pBed: '3' }, { pBed: '' }))), wait(300).then(() => go(home({ pHeat: 'Heat pump' }, { pHeat: '' }))), wait(300).then(() => go(home({ pBed: '4' }, { pBed: '' })))]);
    ok(/"ok": true/.test(r[0].o) && /"ok": true/.test(r[1].o) && /"stale": \{"pBed": "3"\}/.test(r[2].o) && sql(`select (description->>'pBed') || (description->>'pHeat') from public.properties where id = '${A.hm}';`) === '3Heat pump', 'a home: ' + r.map(x => x.o + x.e));
    // an appraisal and an agreement: both from the same reading, one wins and the other reads again
    const ap = sql(`insert into public.appraisal_views (title, address, setup, status) values ('Rbar', '14 Rbar Street', '{"v":1}', 'draft') returning id;`), seen = t => sql(`select to_json(updated_at)#>>'{}' from public.${t} where id = '${t === 'agreements' ? gr : ap}';`); let gr = '', u = seen('appraisal_views');
    const aps = (x, s) => `select public.agent_appraisal_keep('${ap}', '${s}', '{"v":1,"note":"${x}"}', null, null, null, null, null);`; r = await Promise.all([go(held(aps('one', u))), wait(300).then(() => go(aps('two', u)))]); ok(/"ok": true/.test(r[0].o) && /"moved": true/.test(r[1].o), 'an appraisal: ' + r.map(x => x.o.slice(0, 80) + x.e));
    ok(/"ok": true/.test(sql(aps('two', seen('appraisal_views')))) && /"moved": true/.test(sql(aps('three', u))), 'and again from what is there now');
    gr = sql(`insert into public.agreements (property_id, address, config, answers) values ('${A.hm}', '14 Rbar Street, Mosgiel, Dunedin', '{"flat":"1"}', '{}') returning id;`); u = seen('agreements'); const ag = (x, s) => `select public.agent_agreement_keep('${gr}', '${s}', '{"flat":"${x}"}', '{}');`;
    r = await Promise.all([go(held(ag('2', u))), wait(300).then(() => go(ag('3', u)))]); ok(/"ok": true/.test(r[0].o) && /"moved": true/.test(r[1].o), 'an agreement: ' + r.map(x => x.o.slice(0, 80) + x.e));
    // he sends it to a lawyer while the page is keeping words: whichever is first, nothing is kept after the lawyer has it
    u = seen('agreements'); r = await Promise.all([go(held(`insert into public.lawyer_links (agreement_id, lawyer_name, email) values ('${gr}', 'A Lawyer', 'law.rbar@example.com');`)), wait(300).then(() => go(ag('4', u)))]); ok(/Someone else can see this agreement now/.test(r[1].e) && sql(`select config->>'flat' from public.agreements where id = '${gr}';`) === '2', 'a lawyer has it: ' + r.map(x => x.o.slice(0, 80) + x.e));
  } finally { execFileSync('sudo', [...S, 'dropdb', '--force', DB], { cwd: '/tmp' }); }
  console.log(errs.length ? 'FAILED ' + JSON.stringify(errs, null, 1) : 'ok, ' + n + ' checks'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
