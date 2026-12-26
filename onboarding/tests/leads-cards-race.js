// Race test for migration 099 (Leads and People as picture tiles), on a LOCAL PostgreSQL stand-in only (never the live project). Two real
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
//             agent_person_link_resolve that takes both people before the row, as 099 first had it ("early", without person_join_take): that
//             one must deadlock, or the case proves nothing.
//   kept      "Same person" against a save of the kept person's OWN row on the same file, which gives them their first name (they had none on
//             record): the person, then their link to the place. For a question about a file's row, an agreement's and a lead.
//   own       "Same person" against a save of the very row the question is about: a file's row, an agreement's, a lead (its lead page), a
//             Questions before we meet and a Quiet List listing.
//   number    the duplicate's number typed onto the kept person, on their page or on their own row on the file, during the join.
//             kept, own and number are run each way round, the first of the two paused in the middle of its own work (a pause trigger, in the
//             scratch database only). Both must finish, both must land, and shared_record_log must have no new error: the person_link triggers
//             swallow a deadlock and note it there. Then the ones in CONTROL again with a copy without person_join_take, which is the join as
//             083 leaves it ("without"): each must deadlock or give up ("Busy"), so the case shows something.
//   beside    "Same person" against a save that holds something else the join writes or points at, and then wants a row the join has: for an
//             agreement someone else the file's row is linked to, their link to the place, and an email being looked up, and the home's timeline (098's campaign_person_off notes there when that save changes a row on the file); for a goal the
//             person it is connected with, neither of the two; the picked picture; an area report made for the duplicate; and the duplicate's own
//             row on another file (saved in two steps, each way round). Both land. Each again with a copy of person_join_take without the lines that take it: deadlock, or "Busy".
//   doubles   the check for doubles joining two people (097) against a tag saved for the one that goes, and against "Same person" on the same
//             two, each way round. No deadlock, nothing lost: what was saved first moves the pair on, so the join says so ("changed") and the
//             next look joins them with it; joined first, the tag is refused, and the question is answered or has nothing left to check.
//   homes     the check for doubles joining two homes (097) against an interest saved (by the home's own id), an interest put back and an owner put
//             back on the home that goes: before the join, half way through it, and after it but before it is kept, for someone who is on its file and
//             someone who isn't. Saved first, the join says so ("changed") and the next look joins them with it on the home kept; otherwise it is
//             refused. No deadlock. Again without the line that takes the home's own row: each lands on the home that went.
//   busy      a person held 3.5 s (longer than the tries): "Busy, try again", with no tag, no place and nothing kept; "Same person" the same, with
//             the question still there, and the same tap works afterwards.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default lc_tpl: everything that goes on before 099, made by
// tests/leads-cards-build.sh), applies 099, then invented rows. Nothing is emailed or texted.
// Run (about four minutes): TZ=Pacific/Auckland node onboarding/tests/leads-cards-race.js   (SR_PREFIX goes in front of the scratch
// database's name; SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js; SR_ALSO=101_contact_chips.sql,103_outreach.sql puts those on too, after 099).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || (process.env.SR_PREFIX || '') + 'lc_tpl', DB = (process.env.SR_PREFIX || '') + 'lcrace_' + process.pid;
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
    const sqlOf = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8');
    const m = await psql(sqlOf('099_leads_cards.sql')); if (m.c) throw new Error('099 did not apply: ' + m.e);
    for (const f of (process.env.SR_ALSO || '').split(',').filter(Boolean)) { const x = await psql(sqlOf(f)); if (x.c) throw new Error(f + ' did not apply: ' + x.e); }   // a later job that replaces the join, such as 103_outreach.sql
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
    // the first session stops in the middle of its own work, once, where rb.pause says: after it writes a person, a number or a link to a place
    const pm = await psql(`create function public.rb_pause() returns trigger language plpgsql as $$ begin if current_setting('rb.pause', true) = tg_argv[0] then perform set_config('rb.pause', '', true); perform pg_sleep(0.8); end if; return null; end $$;
      create trigger zz_rb_pause after update on public.crm_contacts for each row execute function public.rb_pause('person'); create trigger zz_rb_pause after insert on public.crm_contact_methods for each row execute function public.rb_pause('number');
      create trigger zz_rb_pause after insert or update on public.crm_property_links for each row execute function public.rb_pause('place');`); if (pm.c) throw new Error('the pauses: ' + pm.e);
    // Kay (known by an email and a shown name only) and Dot, twice on record; the question about Dot's row of this kind; Kay's own row on the same file
    let nth = 0; const N1 = '021 000 0081', N2 = '021 000 0082', KINDS = ['property_people', 'agreement_people', 'lead'];
    const world = async kind => { const t = 'w' + (++nth), k = await person('Kay Rbw' + t), em = `rb-kay-${t}@example.com`, dm = `rb-dot-${t}@example.com`, ad = `90${60 + nth} Rbrace ${t} Street, Rbvale`; await one(`insert into public.crm_contact_methods (contact_id, kind, value, source) values ('${k}', 'email', '${em}', 'tim') returning id`);
      const place = () => one(`insert into public.properties (address) values ('${ad}') returning id`); let P, src;
      if (kind === 'lead') { src = await one(`begin; ${AGENT} select public.agent_lead_create('{"kind":"seller","address":"${ad}","name":"Dot Rbw${t}","email":"${dm}"}')->>'id'; commit;`); P = await one(`select property_id from public.leads where id = '${src}'`); }
      else if (kind === 'prelisting') { src = await one(`insert into public.prelistings (address, contact_name, contact_email, answers) select '${ad}', 'Dot Rbw${t}', '${dm}', jsonb_build_object((select min(key) from jsonb_each_text(public.qa_prelisting_map())), 'Rb first') returning id`); P = await one(`select property_id from public.prelistings where id = '${src}'`); }
      else { P = await place(); if (kind === 'property_people') src = await one(`insert into public.property_people (property_id, legal_name, email) values ('${P}', 'Dot Rbw${t}', '${dm}') returning id`);
        else if (kind === 'agreement_people') src = await one(`with g as (insert into public.agreements (property_id) values ('${P}') returning id) insert into public.agreement_people (agreement_id, legal_name, email) select id, 'Dot Rbw${t}', '${dm}' from g returning id`);
        else src = await one(`insert into public.ql_listings (property_id, headline, street, vendor_name, vendor_email, m_notes) values ('${P}', 'Rb ${t}', '${ad}', 'Dot Rbw${t}', '${dm}', 'Rb first') returning id`); }
      const [l, d] = (await one(`select id || ' ' || contact_id from public.person_links where source = '${kind}' and source_id = '${src}'`)).split(' '), y = await one(`insert into public.property_people (property_id, email) values ('${P}', '${em}') returning id`);
      if (!l || !d || d === k || await one(`select contact_id = '${k}' from public.property_people where id = '${y}'`) !== 't') throw new Error(`the world for ${kind} is not as this test reads it`);
      await one(`insert into public.crm_contact_methods (contact_id, kind, value, source) values ('${d}', 'mobile', '${N1}', 'tim') returning id`); await one(`update public.person_links set doubt = 'Rb check', doubt_contact_id = '${k}' where id = '${l}' returning id`); return { kind, k, d, l, src, y }; };
    const left = kind => /^(agreement_people|prelisting)$/.test(kind) ? 'f' : 't';   // an agreement's and a prelisting's duplicate is still on the file's own row (its own question), so they stay
    const noted = () => one(`select count(*) from public.shared_record_log where detail ? 'error'`), has = (c, n) => one(`select count(*) from public.crm_contact_methods where contact_id = '${c}' and value = '${n}'`);
    // first: what it stops at; or, for a save of two steps, between them
    const meet = async (first, second) => { const n0 = await noted(), p = psql(first); await wait(300); const rs = await Promise.all([p, psql(tx(second))]), n1 = await noted(); return { rs, bad: rs.filter(r => r.c).map(r => r.e.slice(0, 200)).concat(n0 === n1 ? [] : ['swallowed: ' + await one(`select string_agg(what || ' ' || (detail->>'error'), '; ') from (select * from public.shared_record_log where detail ? 'error' order by at desc limit ${n1 - n0}) x`)]) }; };
    const stop = (at, sql) => `begin; ${AGENT} select set_config('rb.pause', '${at}', true); ${sql} commit;`, two = ([s1, s2]) => `begin; ${AGENT} ${s1} select pg_sleep(0.8); ${s2} commit;`;
    const kept = async (kind, flip) => { const w = await world(kind), S = `update public.property_people set pref_name = 'Kiri', phone = '${N2}' where id = '${w.y}';`, m = await meet(stop(flip ? 'place' : 'person', flip ? J(w.l) : S), flip ? S : J(w.l));
      return { m, said: `${await one(`select preferred_name from public.crm_contacts where id = '${w.k}'`)} ${await has(w.k, N1)}${await has(w.k, N2)} ${await gone(w.d)}`, want: `Kiri 11 ${left(kind)}` }; };
    const own = async (kind, flip) => { const w = await world(kind), row = (t, a, b) => [`update public.${t} set ${a} where id = '${w.src}';`, `update public.${t} set ${b} where id = '${w.src}';`];
      const S = { property_people: () => row('property_people', 'position = position', `pref_name = 'Dottie', phone = '${N2}'`), agreement_people: () => row('agreement_people', 'position = position', `pref_name = 'Dottie', phone = '${N2}'`),
        lead: () => [`select 1 from public.leads where id = '${w.src}' for update;`, `select public.agent_lead_person('${w.src}', '{"as":"told_by","contact_id":"${w.k}","phone":"${N2}"}');`],
        prelisting: () => row('prelistings', `answers = jsonb_build_object((select min(key) from jsonb_each_text(public.qa_prelisting_map())), 'Rb second')`, 'contact_name = contact_name'), ql_listing: () => row('ql_listings', `m_notes = 'Rb second'`, `vendor_phone = '${N2}'`) }[kind]();
      const m = await meet(flip ? tx(J(w.l), 0.8) : two(S), flip ? S.join(' ') : J(w.l)), who = await one({ property_people: `select contact_id from public.property_people where id = '${w.src}'`, agreement_people: `select contact_id from public.agreement_people where id = '${w.src}'`, lead: `select contact_id from public.leads where id = '${w.src}'`,
        prelisting: `select contact_id from public.qa_answers where source = 'questionnaire' and source_ref = '${w.src}' and value = '"Rb second"'`, ql_listing: `select vendor_contact_id from public.ql_listings where id = '${w.src}' and m_notes = 'Rb second'` }[kind]);
      // the new name is on the record the row was linked to at that moment: Dot's when the save is first (a join never carries names), Kay's after
      const named = /_people$/.test(kind) ? await one(`select preferred_name from public.crm_contacts where id = '${flip ? w.k : w.d}'`) : 'Dottie';
      return { m, said: `${who === w.k} ${named} ${await has(w.k, N1)}${await has(w.k, N2)} ${await gone(w.d)}`, want: `true Dottie 1${kind === 'prelisting' ? 0 : 1} ${left(kind)}` }; };
    const number = async (kind, flip, page) => { const w = await world(kind), S = page ? `select public.agent_contact_method('${w.k}', '{"kind":"phone","value":"${N1}","got":"given"}');` : `update public.property_people set pref_name = 'Kiri', phone = '${N1}' where id = '${w.y}';`, m = await meet(stop('number', flip ? J(w.l) : S), flip ? S : J(w.l));
      return { m, said: `${await has(w.k, N1)} ${page ? 'Kiri' : await one(`select preferred_name from public.crm_contacts where id = '${w.k}'`)} ${await gone(w.d)}`, want: `1 Kiri ${left(kind)}` }; };
    const cases = []; for (const flip of [false, true]) { for (const k of KINDS) cases.push([`kept ${k}`, flip, () => kept(k, flip)], [`number, their page, ${k}`, flip, () => number(k, flip, true)], [`number, their row, ${k}`, flip, () => number(k, flip, false)]); for (const k of KINDS.concat('prelisting', 'ql_listing')) cases.push([`own ${k}`, flip, () => own(k, flip)]); }
    const named = ([n, flip]) => n + (flip ? ', the question first' : ', the save first');
    for (const c of cases) { const x = await c[2](); ok(!x.m.bad.length && x.said === x.want, `${named(c)}: ${x.said}, not ${x.want}; ${x.m.bad.join(' | ')}`); } out.cases = cases.length;
    // what else the join writes or points at: held elsewhere first, by a save that then wants a row the join has
    const mig = sqlOf('099_leads_cards.sql'), takeSql = mig.match(/create function public\.person_join_take[\s\S]*?\nend \$\$;/)[0].replace('create function', 'create or replace function');
    const goalOf = async t => { const k = await person('Kay Rbg' + t), z = await person('Zed Rbg' + t), em = `rb-goal-${t}@example.com`; await one(`insert into public.crm_contact_methods (contact_id, kind, value, source) values ('${k}', 'email', '${em}', 'tim') returning id`);
      const g = await one(`begin; ${AGENT} select public.agent_lead_create('{"kind":"buyer","place":"Rb ${t}","contact_id":"${z}"}')->>'id'; commit;`); await one(`begin; ${AGENT} select public.agent_lead_people_add('${g}', '{"name":"Dot Rbg${t}","part":"co_buyer","email":"${em}"}'); commit;`);
      const [l, d] = (await one(`select x.id || ' ' || x.contact_id from public.person_links x join public.lead_people p on p.id = x.source_id where x.source = 'lead_person' and p.lead_id = '${g}' and x.doubt_contact_id = '${k}'`)).split(' ');
      if (!l || !d) throw new Error('beside, a goal: no question was asked'); await one(`update public.crm_contacts set relationship = 'contact', temperature = 'dormant', contact_since = null where id = '${z}' returning id`); return { k, d, l, z, g }; };
    const besideRow = async t => { const w = await world('agreement_people'), z = await person('Zed Rbz' + t), P = await one(`select a.property_id from public.agreement_people p join public.agreements a on a.id = p.agreement_id where p.id = '${w.src}'`), y = await one(`select pp.id from public.property_people pp where pp.property_id = '${P}' and pp.contact_id = '${w.d}'`); if (!y) throw new Error('beside: no row of theirs on the file');
      await one(`update public.person_links set contact_id = '${z}', matched_by = 'tim', doubt = null, doubt_contact_id = null where source = 'property_people' and source_id = '${y}' returning id`); await one(`update public.property_people set contact_id = '${z}' where id = '${y}' returning id`);
      await one(`insert into public.crm_property_links (contact_id, property_id, role, source) values ('${z}', '${P}', 'owner', 'property_people') returning id`); return Object.assign(w, { z, y, P, wants: `update public.property_people set position = position where id = '${y}';` }); };
    const BESIDE = {
      'someone else on the file': async () => { const w = await besideRow('p'); return [w, `update public.crm_contacts set notes = 'rb' where id = '${w.z}';`, w.wants]; },
      'their link to the place': async () => { const w = await besideRow('l'); return [w, `update public.crm_property_links set notes = 'rb' where contact_id = '${w.z}' and property_id = '${w.P}';`, w.wants]; },
      'an email being looked up': async () => { const w = await besideRow('e'), em = await one(`select email from public.property_people where id = '${w.y}'`); await one(`update public.person_links set matched_by = 'new' where source = 'property_people' and source_id = '${w.y}' returning id`); await one(`delete from public.crm_contact_methods where contact_id in ('${w.d}', '${w.z}') and kind = 'email' returning id`);
        return [w, `select pg_advisory_xact_lock(hashtext('lw0-person:${em}'));`, w.wants]; },
      "the home's timeline": async () => { const w = await besideRow('t'); await one(`update public.property_people set role = 'contact' where id = '${w.y}' returning id`); const tl = await one(`select id from public.property_timelines where property_id = '${w.P}' and closed_at is null`) || await one(`insert into public.property_timelines (property_id, stage) values ('${w.P}', 1) returning id`);   // 098 notes there that a contact became an owner
        return [w, `update public.property_timelines set updated_at = now() where id = '${tl}';`, w.wants]; },
      'who the goal is connected with': async () => { const w = await goalOf('b' + (++nth)); return [w, `update public.crm_contacts set notes = 'rb' where id = '${w.z}';`, `update public.leads set notes = 'rb' where id = '${w.g}';`]; },
      'the picture': async () => { const w = await world('property_people'), p = `people/${w.k}/photos/rb-${nth}`, doc = await one(`insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values ('${w.k}', 'Photo', 'rb.jpg', '${p}.jpg', '${p}-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id`); await one(`update public.crm_contacts set card_doc_id = '${doc}' where id = '${w.d}' returning id`);
        return [w, `select 1 from public.property_documents where id = '${doc}' for update;`, `update public.crm_contacts set notes = 'rb' where id = '${w.d}';`]; },
      'an area report of theirs': async () => { const w = await world('lead'), r = await one(`insert into public.area_reports (kind, own_listing, contact_id, started_from) values ('seller', false, '${w.d}', 'person') returning id`);
        return [w, `update public.area_reports set for_name = 'Rb' where id = '${r}';`, `update public.crm_contacts set notes = 'rb' where id = '${w.d}';`]; },
      'their row on another file': async () => { const w = await world('property_people'), y = await one(`with p as (insert into public.properties (address) values ('91${10 + nth} Rbrace Other Street, Rbvale') returning id) insert into public.property_people (property_id, legal_name, email) select id, 'Dot Rbother${nth}', 'rb-other-${nth}@example.com' from p returning id`);
        await one(`update public.person_links set contact_id = '${w.d}', matched_by = 'tim', doubt = null, doubt_contact_id = null where source = 'property_people' and source_id = '${y}' returning id`); await one(`update public.property_people set contact_id = '${w.d}' where id = '${y}' returning id`);
        return [w, `update public.property_people set position = position where id = '${y}';`, `update public.property_people set pref_name = 'Dottie', phone = '${N2}' where id = '${y}';`]; } };
    const beside = async (n, flip) => { const [w, s1, s2] = await BESIDE[n](), m = await meet(flip ? tx(J(w.l), 0.8) : two([s1, s2]), flip ? s1 + s2 : J(w.l)), landed = await one(`select contact_id = '${w.k}' and doubt is null from public.person_links where id = '${w.l}'`); return { m, landed: landed === 't' }; };
    for (const n of Object.keys(BESIDE)) for (const flip of [false, true]) { const x = await beside(n, flip); ok(!x.m.bad.length && x.landed, `beside, ${n}${flip ? ', the question first' : ''}: ${x.landed}; ${x.m.bad.join(' | ')}`); } out.beside = Object.keys(BESIDE).length * 2;
    // the controls. First agent_person_link_resolve without person_join_take: as 083 leaves it ("without"), and with both people taken before the row ("early")
    const now = mig.match(/CREATE OR REPLACE FUNCTION public\.agent_person_link_resolve[\s\S]*?\nend \$\$;/)[0], back = async (q, what) => { const r = await psql(q); if (r.c) throw new Error(`${what} did not apply: ` + r.e); };
    const take = now.split('\n').filter(x => /person_join_take/.test(x)), lock = '    perform 1 from public.crm_contacts where id in (l.contact_id, target) order by id for no key update;\n', row = "    update public.person_links set contact_id = target, matched_by = 'tim'"; if (take.length !== 1 || now.split(row).length !== 2) throw new Error('agent_person_link_resolve is not as this test reads it');
    const without = now.replace(take[0] + '\n', ''), broke = rs => /deadlock detected/.test(rs) ? 'deadlock' : /Busy, try again/.test(rs) ? 'busy' : '';
    await back(without.replace(row, () => lock + row), 'the early copy'); const old = await fileRace('h', false), od = old.swallowed || old.rs.some(r => /deadlock detected/.test(r.e)); out.fileEarlyLock = od ? 'deadlock, as it should' : 'no deadlock'; ok(od, 'file, with the people taken first: no deadlock, so this case shows nothing');
    await back(without, 'the copy without'); const CONTROL = ['kept property_people, the save first', 'kept property_people, the question first'].concat(KINDS.concat('prelisting', 'ql_listing').map(k => `own ${k}, the save first`), KINDS.map(k => `number, their page, ${k}, the question first`)); out.without = {};
    for (const n of CONTROL) { const x = await cases.find(c => named(c) === n)[2](), d = broke(x.m.bad.join()); ok(d, `${n}, without person_join_take: both landed, so this case shows nothing: ${x.m.bad.join(' | ')}`); out.without[d || 'nothing'] = (out.without[d || 'nothing'] || 0) + 1; }
    await back(now, "099's own join");
    // then person_join_take without the lines each "beside" case needs
    const cut = (...res) => { let q = takeSql; for (const [re, to] of res) { if (!re.test(q)) throw new Error('person_join_take is not as this test reads it: ' + re); q = q.replace(re, () => to || ''); } return q; };
    const CUT = { 'someone else on the file': [[/ *perform 1 from public\.crm_contacts where id = any \(them\)[^\n]*\n/]], 'their link to the place': [[/ *perform 1 from public\.crm_property_links where contact_id = any \(them\)[^\n]*\n/]],
      'an email being looked up': [[/ *union select lower\(trim\(y\.email\)\)[^\n]*\n/], [/ *union select lower\(trim\(x\.email\)\)[^\n]*\n/]], 'who the goal is connected with': [[/ *perform 1 from public\.crm_contacts where id = any \(them\)[^\n]*\n/]],
      "the home's timeline": [[/ *perform 1 from public\.property_timelines where[^\n]*\n/]],
      'an area report of theirs': [[/ *perform 1 from public\.area_reports where[^\n]*\n/]],
      'the picture': [[/ *perform 1 from public\.property_documents d where d\.id = \(select[^\n]*\n/]], 'their row on another file': [[/pps := array\(select x\.source_id[^\n]*\n/, "pps := case when l.source = 'property_people' then array[l.source_id] else '{}' end;\n"]] }; out.cut = {};
    for (const n of Object.keys(CUT)) { await back(cut(...CUT[n]), 'the copy without ' + n); const x = await beside(n, false), d = broke(x.m.bad.join()); ok(d, `beside, ${n}, not taken: both landed, so this case shows nothing: ${x.m.bad.join(' | ')}`); out.cut[n] = d; }
    await back(takeSql, "099's own person_join_take");
    // the second road to a join
    out.doubles = {}; for (const [n, other] of [['a tag', w => `select public.agent_person_tag('${w.d}', 'Rb Doubles');`], ['"Same person"', w => J(w.l)]]) for (const flip of [false, true]) {
      const w = await world('property_people'), home = await one(`insert into public.properties (address) values ('92${10 + nth} Rbrace Street, Rbvale') returning id`), int = (c, on) => one(`begin; ${AGENT} select public.agent_person_interest('${c}', '{"how":"viewing","on":"${on}","property_id":"${home}"}'); commit;`); await int(w.k, '2026-11-01'); await int(w.d, '2026-12-02');
      await one(`insert into public.crm_contact_methods (contact_id, kind, value, source) values ('${w.k}', 'mobile', '${N1}', 'tim') returning id`);   // one number on both: a pair to look at
      const seen = () => one(`begin; ${AGENT} select 'seen ' || (public.agent_double_get('person', '${w.k}', '${w.d}')->>'seen'); commit;`), D = v => `select 'said ' || (public.agent_person_double_join('${w.k}', '${w.d}', '${v.replace(/^seen /, '')}')->>'state');`, state = r => (/said (\w+)/.exec(r.o) || [])[1] || (/ERROR: +([^\n]*)/.exec(r.e) || ['', 'saved'])[1];
      const v = await seen(), rs = await race(flip ? D(v) : other(w), flip ? other(w) : D(v)), said = rs.map(state); let then = ''; if (said.includes('changed')) then = state(await psql(tx(D(await seen()))));
      const got = `${said.join(', ')}${then && ', then ' + then}; ${await tagsOf(w.k) || 'no tag'}, ${await one(`select started_on || ' ' || is_current from public.crm_property_links where contact_id = '${w.k}' and property_id = '${home}'`)}, ${await has(w.k, N1)}, ${await gone(w.d)}`, what = `${n}, ${flip ? 'the join first' : 'the join second'}`;
      out.doubles[what] = got; ok(!/deadlock/i.test(rs.map(r => r.e).join()), `doubles, ${what}: ${got}`); }
    const DBL = { 'a tag, the join second': 'saved, changed, then joined; Rb Doubles, 2026-12-02 true, 1, t', 'a tag, the join first': 'joined, Person not found; no tag, 2026-12-02 true, 1, t',
      '"Same person", the join second': 'saved, gone; no tag, 2026-12-02 true, 1, t', '"Same person", the join first': 'joined, Nothing to check here; no tag, 2026-12-02 true, 1, t' }; for (const n of Object.keys(DBL)) ok(out.doubles[n] === DBL[n], `doubles, ${n}: ${out.doubles[n]}`);
    // two homes joined (097) against an interest saved, or an interest or an owner put back, on the home that goes. Ana is on its file; Bob, whose it
    // is, is on it too or isn't
    let hn = 0; const homes = async (what, onFile) => { const t = 'h' + (++hn), ad = `96${10 + hn} Rbrace`, [K, G] = [await one(`insert into public.properties (address) values ('${ad} Street, Rbvale') returning id`), await one(`insert into public.properties (address) values ('${ad} St, Rbvale') returning id`)];
      const on = (n, i) => one(`insert into public.property_people (property_id, position, legal_name, email) values ('${G}', ${i}, '${n} Rb${t}', 'rb-${n}-${t}@example.com') returning contact_id`); await on('Ana', 1); const bob = onFile ? await on('Bob', 2) : await person('Bob Rb' + t);
      const does = sql => one(`begin; ${AGENT} ${sql} commit;`), S = { 'an interest saved': () => `select public.agent_person_interest('${bob}', '{"how":"viewing","on":"2026-12-03","property_id":"${G}"}');` }[what]; let sql, role = 'viewing';
      if (S) sql = S(); else { let lk; if (/interest/.test(what)) { lk = await one(`begin; ${AGENT} select 'id ' || (public.agent_person_interest('${bob}', '{"how":"viewing","on":"2026-12-03","property_id":"${G}"}')->>'id'); commit;`); await does(`select public.agent_person_interest('${bob}', '{"remove":true,"id":"${lk.slice(3)}"}');`); }
        else { role = 'owner'; await one(`delete from public.crm_property_links where contact_id = '${bob}' returning id`); await does(`select public.agent_contact_owns('${bob}', '{"address":"${ad} St, Rbvale"}');`);
          lk = 'id ' + await one(`select id from public.crm_property_links where contact_id = '${bob}' and property_id = '${G}' and role = 'owner'`); await does(`select public.agent_contact_owns('${bob}', '{"remove":true,"id":"${lk.slice(3)}"}');`); }
        const ch = await one(`select id from public.crm_contact_changes where contact_id = '${bob}' and what = '${role === 'owner' ? 'owns' : 'interest'}_remove' order by at desc limit 1`); if (!ch) throw new Error('homes: nothing to put back, ' + what); sql = `select public.agent_person_change_undo('${ch}');`; }
      const seen = () => one(`begin; ${AGENT} select 'seen ' || (public.agent_double_get('home', '${K}', '${G}')->>'seen'); commit;`), D = v => `select 'said ' || (public.agent_home_double_join('${K}', '${G}', '${v.replace(/^seen /, '')}')->>'state');`;
      return { sql, seen, D, at: () => one(`select coalesce(string_agg(case property_id when '${K}' then 'kept' else 'gone' end, ',' order by property_id = '${K}'), 'nowhere') from public.crm_property_links where contact_id = '${bob}' and role = '${role}' and is_current`) }; };
    const says = r => (/said (\w+)/.exec(r.o) || [])[1] || (/ERROR: +([^\n]*)/.exec(r.e) || ['', 'saved'])[1];
    // the save second, after the whole join ("done") or half way through it, with Ana moved and the rest still to come ("half"); or the save first
    const homeRace = async (what, way, onFile) => { const w = await homes(what, onFile), v = await w.seen(), n0 = await noted(); let rs, then = '';
      if (way === 'first') { rs = (await race(w.sql, w.D(v))).reverse(); if (says(rs[0]) === 'changed') then = says(await psql(tx(w.D(await w.seen())))); }
      else { const j = psql(way === 'half' ? stop('place', w.D(v)) : tx(w.D(v), 0.8)); await wait(300); rs = await Promise.all([j, psql(tx(w.sql))]); }
      return `${says(rs[0])}${then && ', then ' + then}; ${says(rs[1])}; ${await w.at()}${n0 === await noted() ? '' : '; swallowed ' + await one(`select detail->>'error' from public.shared_record_log where detail ? 'error' order by at desc limit 1`)}`; };
    const SAVES = ['an interest saved', 'an interest put back', 'an owner put back'], REFUSED = 'joined; That address is a property file in Removed; nowhere'; out.homes = {};
    const WAY = { first: 'before the join', half: 'half way through the join', done: 'after the join' };
    for (const onFile of [false, true]) for (const what of SAVES) for (const way of Object.keys(WAY)) { const n = `${what}, ${WAY[way]}${onFile ? ', on its file too' : ''}`, g = await homeRace(what, way, onFile); out.homes[g] = (out.homes[g] || 0) + 1; ok(g === (way === 'first' ? 'changed, then joined; saved; kept' : onFile && /owner/.test(what) ? REFUSED.replace('nowhere', 'kept') : REFUSED), `homes, ${n}: ${g}`); }   // an owner on its file is one on the file kept, by that row
    // without the line that takes the home, each lands on the home that went
    const bodyOf = f => { const m = new RegExp(`create (or replace )?function public\\.${f}\\([\\s\\S]*?\\nend (\\$\\w*\\$);`, 'i').exec(mig); if (!m) throw new Error(f + ' is not in 099'); return m[0].replace(/^create (or replace )?function/i, 'create or replace function'); };
    const LINE = { agent_person_interest: /\n *perform 1 from public\.properties where id = pid for key share;[^\n]*/, agent_person_change_undo: /\n *if ch\.what in \('owns_remove', 'interest_remove'\) then perform 1 from public\.properties[^\n]*/ }; out.homesWithout = {};
    for (const [f, re] of Object.entries(LINE)) { const mine = bodyOf(f); if (!re.test(mine)) throw new Error(f + ' is not as this test reads it'); await back(mine.replace(re, ''), f + ' without the home');
      for (const what of SAVES.filter(x => /put back/.test(x) === (f === 'agent_person_change_undo'))) for (const way of ['done', 'half']) { const g = await homeRace(what, way, false); out.homesWithout[g] = (out.homesWithout[g] || 0) + 1; ok(g === 'joined; saved; gone', `homes, ${what}, ${WAY[way]}, the home not taken: ${g}, so this case shows nothing`); }
      await back(mine, "099's own " + f); }
    const hold = psql(`begin; select 1 from public.crm_contacts where id = '${a}' for update; select pg_sleep(3.5); commit;`); await wait(200);
    const bs = await Promise.all([psql(tx(`select public.agent_person_tag('${a}', 'Rb Never');`)), psql(tx(I(a, '9914 Rbrace Street, Rbvale')))]); await hold;
    ok(bs.every(r => r.c && /Busy, try again/.test(r.e)), 'busy: ' + bs.map(r => r.e.slice(0, 120)).join(' | '));
    const bw = await world('property_people'), hold2 = psql(`begin; select 1 from public.crm_contacts where id = '${bw.k}' for update; select pg_sleep(3.5); commit;`); await wait(200); const bj = await psql(tx(J(bw.l))); await hold2;
    ok(bj.c && /Busy, try again/.test(bj.e) && await one(`select contact_id = '${bw.d}' and doubt is not null from public.person_links where id = '${bw.l}'`) === 't' && await has(bw.k, N1) === '0' && await gone(bw.d) === 'f', 'busy, "Same person": ' + bj.e.slice(0, 160));
    const again = await psql(tx(J(bw.l))); ok(!again.c && await gone(bw.d) === 't', 'and the same tap works once they are free: ' + again.e.slice(0, 160));
    out.busy = await one(`select (select count(*) from public.crm_tags where name = 'Rb Never') || ',' || (select count(*) from public.properties where address like '9914%')`); ok(out.busy === '0,0', 'busy kept: ' + out.busy);
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
