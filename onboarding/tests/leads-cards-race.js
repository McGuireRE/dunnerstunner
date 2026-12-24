// Race test for migration 080 (Leads and People as picture tiles), on a LOCAL PostgreSQL stand-in only (never the live project). Two real
// sessions at the same moment; the first of each pair pauses 0.8 s with its work done but not kept, the second starts 0.3 s in.
//   tag       the same new tag typed two ways on two people: the second waits its turn (tries again), and there is one tag on both.
//   place     the same new address under Interested in for two people: the second waits on the address, and there is one place.
//   page      Tim's own lead page adding an owner at a place (agent_lead_person: the lead, then the person) against an interest added to the
//             same person: both land, no deadlock.
//   ticks     the suggested sources saved twice at once with the leads the other way round: no deadlock, each lead set once.
//   busy      a person held 3.5 s (longer than the tries): "Busy, try again", with no tag, no place and nothing kept.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default a1chain: tests/leads-cards-rollback.js says how it is built to 078),
// applies 080, then invented rows. Nothing is emailed or texted.
// Run: TZ=Pacific/Auckland node onboarding/tests/leads-cards-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'a1chain', DB = 'lcrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, true);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const tx = (sql, hold) => `begin; ${AGENT} ${sql} select pg_sleep(${hold || 0}); commit;`;
const race = async (a, b, hold) => { const p = psql(tx(a, hold || 0.8)); await wait(300); const q = psql(tx(b)); return Promise.all([p, q]); };
const one = async sql => (await psql(sql)).o.split('\n').pop();
const fine = (rs, what) => ok(rs.every(r => r.c === 0), what + ': ' + rs.map(r => r.e.slice(0, 160)).join(' | '));
(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '080_leads_cards.sql'), 'utf8')); if (m.c) throw new Error('080 did not apply: ' + m.e);
    const person = n => one(`insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '${n}', 'lead', 'unknown', 'lead') returning id`);
    const a = await person('Ada Rbrace'), b = await person('Ben Rbrace');
    fine(await race(`select public.agent_person_tag('${a}', 'Rb Choir');`, `select public.agent_person_tag('${b}', 'rb  choir');`), 'tag');
    out.tag = await one(`select count(distinct t.id) || ' tag, ' || count(x.contact_id) || ' people' from public.crm_tags t join public.crm_contact_tags x on x.tag_id = t.id`); ok(out.tag === '1 tag, 2 people', 'tag: ' + out.tag);
    const I = (c, ad) => `select public.agent_person_interest('${c}', '{"how":"enquired","address":"${ad}"}');`;
    fine(await race(I(a, '9011 Rbrace Street, Rbvale'), I(b, '9011  Rbrace street, Rbvale')), 'place');
    out.place = await one(`select count(distinct p.id) || ' place, ' || count(x.id) || ' links' from public.properties p join public.crm_property_links x on x.property_id = p.id where p.address ilike '9011%'`); ok(out.place === '1 place, 2 links', 'place: ' + out.place);
    for (const flip of [false, true]) {
      const lead = await one(`begin; ${AGENT} select public.agent_lead_create('{"kind":"seller","address":"90${flip ? 13 : 12} Rbrace Street, Rbvale"}')->>'id'; commit;`);
      const L = `select public.agent_lead_person('${lead}', '{"as":"main","contact_id":"${a}","phone":"021 000 007${flip ? 1 : 2}"}');`, N = `select public.agent_person_interest('${a}', (select jsonb_build_object('how', 'viewing', 'property_id', property_id) from public.leads where id = '${lead}'));`;
      fine(await race(flip ? N : L, flip ? L : N), 'page' + (flip ? ', the interest first' : ''));
      const r = await one(`select string_agg(x.role, ',' order by x.role) from public.crm_property_links x join public.leads l on l.property_id = x.property_id where l.id = '${lead}' and x.contact_id = '${a}'`); ok(r === 'owner,viewing', 'page: ' + r); out['page' + (flip ? '2' : '')] = r;
    }
    const mk = n => one(`insert into public.leads (kind, place, came_from) values ('buyer', '${n}', 'Rb note') returning id`), l1 = await mk('Rb one'), l2 = await mk('Rb two');
    const S = (x, y, s) => `select public.agent_lead_sources('[{"id":"${x}","source":"${s}"},{"id":"${y}","source":"${s}"}]');`;
    const rs = await race(S(l1, l2, 'event'), S(l2, l1, 'online')); fine(rs, 'ticks');
    out.ticks = await one(`select string_agg(distinct source, ',') from public.leads where id in ('${l1}', '${l2}')`); ok(out.ticks === 'event' && /"saved": 0/.test(rs[1].o), 'ticks: ' + out.ticks + ' ' + rs[1].o);
    const hold = psql(`begin; select 1 from public.crm_contacts where id = '${a}' for update; select pg_sleep(3.5); commit;`); await wait(200);
    const bs = await Promise.all([psql(tx(`select public.agent_person_tag('${a}', 'Rb Never');`)), psql(tx(I(a, '9014 Rbrace Street, Rbvale')))]); await hold;
    ok(bs.every(r => r.c && /Busy, try again/.test(r.e)), 'busy: ' + bs.map(r => r.e.slice(0, 120)).join(' | '));
    out.busy = await one(`select (select count(*) from public.crm_tags where name = 'Rb Never') || ',' || (select count(*) from public.properties where address like '9014%')`); ok(out.busy === '0,0', 'busy kept: ' + out.busy);
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
