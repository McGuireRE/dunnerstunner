// Race test for migration 081 (Leads and People as picture tiles), on a LOCAL PostgreSQL stand-in only (never the live project). Two real
// sessions at the same moment; the first of each pair pauses 0.8 s with its work done but not kept, the second starts 0.3 s in.
//   tag       the same new tag typed two ways on two people: the second waits its turn (tries again), and there is one tag on both.
//   place     the same new address under Interested in for two people: the second waits on the address, and there is one place.
//   page      Tim's own lead page adding an owner at a place (agent_lead_person: the lead, then the person) against an interest added to the
//             same person: both land, no deadlock.
//   ticks     the suggested sources saved twice at once with the leads the other way round: no deadlock, each lead set once.
//   join      "Same person" on a name on a property file (agent_person_link_resolve) against a tag and an interest being saved for the
//             duplicate, each way round: saved first, both come across to the one kept; joined first, the tag is refused (that record is
//             gone) and nothing is left behind on it. No deadlock.
//   joins     the duplicate on two files, both questions answered at once: no deadlock, and the one kept has the tag; and a file's question
//             answered against a lead's for the same two people, each way round.
//   file      "Same person" on a name on an agreement (its save writes the property file's row too) against a save of that file's row, each
//             way round: the save holds its row, then takes the person (person_link_pp). Both land, no deadlock. Run a third time with a copy of
//             agent_person_link_resolve that takes both people before the row, as 081 first had it: that one must deadlock, or the case
//             proves nothing.
//   busy      a person held 3.5 s (longer than the tries): "Busy, try again", with no tag, no place and nothing kept.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default a1chain: tests/leads-cards-rollback.js says how it is built, 079 on top),
// applies 081, then invented rows. Nothing is emailed or texted.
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
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '081_leads_cards.sql'), 'utf8')); if (m.c) throw new Error('081 did not apply: ' + m.e);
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
    // "Same person", the question raised by a name on a property file
    const twins = async (tag, files) => { const k = await person('Kay Rbkeep' + tag), em = `rb-race-${tag}@example.com`; await one(`insert into public.crm_contact_methods (contact_id, kind, value, source) values ('${k}', 'email', '${em}', 'tim') returning id`);
      const links = []; for (let i = 0; i < files; i++) links.push(await one(`with p as (insert into public.properties (address) values ('90${20 + i} Rbrace ${tag} Street, Rbvale') returning id), pp as (insert into public.property_people (property_id, legal_name, email) select id, 'Dot Rbdouble${tag}', '${em}' from p returning id) select id from pp`));
      const ls = []; for (const x of links) ls.push(await one(`select id from public.person_links where source = 'property_people' and source_id = '${x}'`));
      const d = await one(`select contact_id from public.person_links where id = '${ls[0]}'`); await one(`update public.person_links set doubt = coalesce(doubt, 'Rb check'), doubt_contact_id = '${k}' where id in (${ls.map(x => `'${x}'`).join(',')}) returning id`); return { k, d, ls }; };
    const J = l => `select public.agent_person_link_resolve('${l}', true);`, tagsOf = c => one(`select coalesce(string_agg(t.name, ',' order by t.name), '') from public.crm_contact_tags x join public.crm_tags t on t.id = x.tag_id where x.contact_id = '${c}'`), gone = c => one(`select archived_at is not null from public.crm_contacts where id = '${c}'`);
    const homeId = await one(`insert into public.properties (address) values ('9040 Rbrace Street, Rbvale') returning id`), IN = (c, on) => `select public.agent_person_interest('${c}', '{"how":"enquired","on":"${on}","property_id":"${homeId}"}');`;
    let w = await twins('a', 1); fine(await race(`select public.agent_person_tag('${w.d}', 'Rb Late');` + IN(w.d, '2026-12-10'), J(w.ls[0])), 'join, the tag first');
    out.join = `${await tagsOf(w.k)}, ${await one(`select started_on || ' ' || is_current from public.crm_property_links where contact_id = '${w.k}' and property_id = '${homeId}'`)}, ${await gone(w.d)}`; ok(out.join === 'Rb Late, 2026-12-10 true, t', 'join, the tag first: ' + out.join);
    w = await twins('b', 1); await one(`begin; ${AGENT} select public.agent_person_tag('${w.d}', 'Rb Early'); commit;`); const jr = await race(J(w.ls[0]), `select public.agent_person_tag('${w.d}', 'Rb Lost');`);
    ok(jr[0].c === 0 && jr[1].c && /Person not found/.test(jr[1].e), 'join first: the tag is refused: ' + jr.map(r => r.e.slice(0, 160)).join(' | ')); out.join2 = `${await tagsOf(w.k)}; ${await tagsOf(w.d)}`; ok(out.join2 === 'Rb Early; Rb Early' && await gone(w.d) === 't', 'join first: ' + out.join2);
    w = await twins('c', 2); await one(`begin; ${AGENT} select public.agent_person_tag('${w.d}', 'Rb Two'); commit;`); fine(await race(J(w.ls[0]), J(w.ls[1])), 'joins at once'); out.joins = `${await tagsOf(w.k)} ${await gone(w.d)}`; ok(out.joins === 'Rb Two t', 'joins at once: ' + out.joins);
    for (const flip of [false, true]) { w = await twins(flip ? 'e' : 'd', 1); await one(`begin; ${AGENT} select public.agent_person_tag('${w.d}', 'Rb Both'); commit;`);
      const lead = await one(`begin; ${AGENT} select public.agent_lead_create('{"kind":"buyer","place":"Rb both","contact_id":"${w.d}"}')->>'id'; commit;`), ll = (await psql(`update public.person_links set doubt = 'Rb check', doubt_contact_id = '${w.k}' where id = (select x.id from public.person_links x where x.contact_id = '${w.d}' and (x.source_id = '${lead}' or x.source_id in (select id from public.lead_people where lead_id = '${lead}')) order by x.source desc limit 1) returning id`)).o;
      const A = J(w.ls[0]), B = J(ll); fine(await race(flip ? B : A, flip ? A : B), 'a file and a lead' + (flip ? ', the lead first' : '')); const r = `${await tagsOf(w.k)} ${await gone(w.d)} ${await one(`select contact_id = '${w.k}' from public.leads where id = '${lead}'`)}`; ok(r === 'Rb Both t t', 'a file and a lead: ' + r); out['both' + (flip ? 2 : '')] = r; }
    // the file's save: its own row first, then the person through person_link_pp. shared_record_log is where that trigger keeps an error it swallowed
    const SAVE = y => [`update public.property_people set position = position where id = '${y}';`, `update public.property_people set pref_name = 'Dottie' where id = '${y}';`];
    const onFile = async tag => { const k = await person('Kay Rbfile' + tag), em = `rb-file-${tag}@example.com`; await one(`insert into public.crm_contact_methods (contact_id, kind, value, source) values ('${k}', 'email', '${em}', 'tim') returning id`);
      const ap = await one(`with p as (insert into public.properties (address) values ('9050 Rbrace ${tag} Street, Rbvale') returning id), g as (insert into public.agreements (property_id) select id from p returning id) insert into public.agreement_people (agreement_id, legal_name, email) select id, 'Dot Rbfile${tag}', '${em}' from g returning id`);
      const [d, l] = (await one(`select contact_id || ' ' || id from public.person_links where source = 'agreement_people' and source_id = '${ap}'`)).split(' '), y = await one(`select pp.id from public.property_people pp join public.person_links x on x.source = 'property_people' and x.source_id = pp.id where x.contact_id = '${d}'`);
      if (!d || !y) throw new Error('file: the agreement\'s name is not on the file'); await one(`update public.person_links set doubt = 'Rb check', doubt_contact_id = '${k}' where id = '${l}' returning id`); return { k, d, l, ap, y }; };
    const slow = (a, b) => psql(`begin; ${AGENT} ${a} select pg_sleep(0.8); ${b} commit;`), dead = () => one(`select count(*) from public.shared_record_log where detail->>'error' ~* 'deadlock'`);
    const fileRace = async (tag, flip) => { const w = await onFile(tag), [s1, s2] = SAVE(w.y), n0 = await dead(); let rs;
      if (flip) rs = await race(J(w.l), s1 + s2); else { const s = slow(s1, s2); await wait(300); rs = await Promise.all([s, psql(tx(J(w.l)))]); }
      return { rs, said: `${await one(`select contact_id = '${w.k}' from public.agreement_people where id = '${w.ap}'`)} ${await one(`select preferred_name from public.crm_contacts where id = '${w.d}'`)}`, swallowed: await dead() !== n0 }; };
    for (const flip of [false, true]) { const f = await fileRace(flip ? 'g' : 'f', flip), what = 'file' + (flip ? ', the question first' : ', the save first'); fine(f.rs, what); ok(f.said === 't Dottie' && !f.swallowed, `${what}: ${f.said}${f.swallowed ? ', a deadlock swallowed' : ''}`); out['file' + (flip ? 2 : '')] = f.said; }
    const now = fs.readFileSync(path.join(__dirname, '..', 'migrations', '081_leads_cards.sql'), 'utf8').match(/CREATE OR REPLACE FUNCTION public\.agent_person_link_resolve[\s\S]*?\nend \$\$;/)[0];
    const lock = now.split('\n').filter(x => /order by id for no key update/.test(x)), at = "    update public.person_links set contact_id = target, matched_by = 'tim'"; if (lock.length !== 1 || now.split(at).length !== 2) throw new Error('file: agent_person_link_resolve is not as this test reads it');
    const early = await psql(now.replace(lock[0] + '\n', '').replace(at, () => lock[0] + '\n' + at)); if (early.c) throw new Error('file: the copy did not apply: ' + early.e);
    const old = await fileRace('h', false), broke = old.swallowed || old.rs.some(r => /deadlock detected/.test(r.e)); out.fileEarlyLock = broke ? 'deadlock, as it should' : 'no deadlock'; ok(broke, 'file, with the people taken first: no deadlock, so this case shows nothing');
    const back = await psql(now); if (back.c) throw new Error('file: 081\'s own did not go back: ' + back.e);
    const hold = psql(`begin; select 1 from public.crm_contacts where id = '${a}' for update; select pg_sleep(3.5); commit;`); await wait(200);
    const bs = await Promise.all([psql(tx(`select public.agent_person_tag('${a}', 'Rb Never');`)), psql(tx(I(a, '9014 Rbrace Street, Rbvale')))]); await hold;
    ok(bs.every(r => r.c && /Busy, try again/.test(r.e)), 'busy: ' + bs.map(r => r.e.slice(0, 120)).join(' | '));
    out.busy = await one(`select (select count(*) from public.crm_tags where name = 'Rb Never') || ',' || (select count(*) from public.properties where address like '9014%')`); ok(out.busy === '0,0', 'busy kept: ' + out.busy);
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
