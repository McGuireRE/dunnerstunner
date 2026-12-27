// How long migration 107's LockedOn page takes with a full portal, on a LOCAL PostgreSQL stand-in only (never the live project). A call has 8 seconds
// before the database stops it, so each must be well inside that here: under 4 seconds (LIMIT), with 3,000 people, 2,000 homes with a lead at each, 200
// questions waiting in To check, 300 do-not-contact marks held or on somebody, and a file part of 100 rows, the most the page sends, with 200 marks from
// earlier parts that gave only a name, the most it sends too: every one of them somebody here, then nobody.
//   the list      agent_lockedon, with all 200 waiting
//   a check       agent_lockedon_check of a part: new homes, homes here, marks, people who share a marked person's number, and names alone
//   an import     agent_lockedon_import of the same part, and of a second one
//   Undo          agent_lockedon_undo of each, the newest first
//   an answer     agent_lockedon_settle on one of the 200, and the mark on one person, looked at and taken off
//   by hand       with 1,000 more marks held: adding somebody marked, joining their double, and a name put right
//   the letters   500 letters filed, and a part with a mark in every row, each of them on one of those letters
// Every person, home, email and number is invented. Makes one scratch database from a stand-in (SR_TEMPLATE, default lc_tpl: tests/leads-cards-build.sh
// makes it), puts 099 and 107 on it (SR_107: another copy of 107, to see this fail on slower code), and drops it at the end.
// Run (under a minute): TZ=Pacific/Auckland node onboarding/tests/pipeline-map-speed.js [people, 3000] [homes, 2000] [waiting, 200] [names, 200]
// SR_PREFIX goes in front of the databases' names; SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js. Named .js, not .test.js, so
// run-all.js doesn't run it (it needs PostgreSQL).
const { spawnSync } = require('child_process'), fs = require('fs'), path = require('path');
const [,, PEOPLE = '3000', HOMES = '2000', WAIT = '200', NAMES = '200'] = process.argv, PRE = process.env.SR_PREFIX || '', T = process.env.SR_TEMPLATE || PRE + 'lc_tpl', DB = PRE + 'speed_' + process.pid, LIMIT = 4000;
const cmd = (v, d) => (process.env[v] || d).split(' '), P = cmd('SR_PSQL', 'sudo -u postgres psql'), CR = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), DR = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const sh = (c, more, input) => { const r = spawnSync(c[0], c.slice(1).concat(more), { cwd: '/tmp', input, encoding: 'utf8', maxBuffer: 1 << 28 }); return { c: r.status, o: String(r.stdout || '').trim(), e: String(r.stderr || '').trim() }; };
const psql = sql => { const r = sh(P, ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], sql); if (r.c !== 0) throw new Error(r.e.slice(0, 600) || 'psql ended with ' + r.c); return r.o; };
const mig = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8'), J = o => "'" + JSON.stringify(o).replace(/'/g, "''") + "'::jsonb";
const me = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, false) is null;\n`;
// one call, by itself and as the page makes it, with the 8 seconds it has: its answer, and how long it took
const call = (what, sql) => { const t = Date.now(), o = psql(`${me}set statement_timeout = '8s';\nselect 'A:' || (${sql})::text;`), ms = Date.now() - t, a = o.split('\n').find(l => l.startsWith('A:')); took.push([what, ms]); return JSON.parse(a.slice(2)); };
const took = [], bad = [], ok = (c, m) => { if (!c) bad.push(m); };
const FIRST = ['Ava', 'Ben', 'Cora', 'Dan', 'Elsie', 'Finn', 'Gwen', 'Hugo', 'Iris', 'Jack', 'Kate', 'Liam', 'Mia', 'Noah', 'Olive', 'Pete', 'Quinn', 'Rose', 'Sam', 'Tess', 'Una', 'Vera', 'Will', 'Zoe', 'Archie'];
// person i: first names go round every 25, surnames after that, so nobody shares a whole name
const who = i => ({ name: `${FIRST[i % 25]} Rbs${String.fromCharCode(97 + Math.floor(i / 25) % 26)}${String.fromCharCode(97 + Math.floor(i / 650) % 26)}field`, email: `rbs${i}@example.com`, phone: '021 7' + String(100000 + i) });
const home = i => `${100 + i} Rbs${String.fromCharCode(97 + i % 20)}way Street, Rbvale`;
let failed = '';
try {
  let r = sh(CR, ['-T', T, DB]); if (r.c !== 0) throw new Error(r.e);
  if (psql("select not exists (select 1 from pg_proc where proname = 'agent_people_cards')") === 't') psql(mig('099_leads_cards.sql'));
  if (psql("select to_regprocedure('public.met_person_join(uuid,uuid,uuid)') is null") === 't') psql(mig('101_contact_chips.sql'));
  if (psql("select to_regclass('public.outreach_rows') is null") === 't') psql(mig('103_outreach.sql'));
  psql(process.env.SR_107 ? fs.readFileSync(process.env.SR_107, 'utf8') : mig('107_pipeline_map.sql'));
  const ppl = Array.from({ length: +PEOPLE }, (_, i) => Object.assign({ i }, who(i))), hs = Array.from({ length: +HOMES }, (_, i) => ({ i, a: home(i) }));
  psql(`${me}insert into public.crm_contacts (kind, display_name, lead_source, relationship, marketing_consent) select 'person', x->>'name', 'rbs' || (x->>'i'), 'lead', 'unknown' from jsonb_array_elements(${J(ppl)}) x;
    insert into public.crm_contact_methods (contact_id, kind, value, source) select c.id, k, x->>k2, 'rb' from jsonb_array_elements(${J(ppl)}) x join public.crm_contacts c on c.lead_source = 'rbs' || (x->>'i') cross join (values ('email', 'email'), ('mobile', 'phone')) v(k, k2);
    select set_config('app.t', '1', false) is null; create temp table h as select (x->>'i')::int i, x->>'a' a from jsonb_array_elements(${J(hs)}) x;
    do $d$ declare h record; pid uuid; lid uuid; cid uuid; begin for h in select * from h order by i loop select y.property_id into pid from public.lead_property_for(h.a) y; select id into cid from public.crm_contacts where lead_source = 'rbs' || h.i;
      insert into public.leads (kind, place, property_id, contact_id) values ('seller', h.a, pid, cid) returning id into lid; perform public.lead_people_put(lid, cid, null, true); end loop; end $d$; analyze;`);
  // the questions: a mark for somebody else with the email of one of his people. The marks: on 100 of his people, and 200 held for people not here.
  // They come in as rows whose home is left out, 100 at a time
  const row = o => Object.assign({ status: 'Old', dnc: 'Yes' }, o), old = Array.from({ length: +WAIT }, (_, i) => row({ client_id: 'RBSQ' + i, name: `Xavier Rbsother${i}`, email: who(i * 3 + 1).email, phone: '021 8' + (100000 + i) }))
    .concat(Array.from({ length: 100 }, (_, i) => row(Object.assign({ client_id: 'RBSM' + i }, who(700 + i)))), Array.from({ length: 200 }, (_, i) => row({ client_id: 'RBSH' + i, name: `Yolanda Rbsheld${i}`, email: `rbsheld${i}@example.com`, phone: '021 9' + (100000 + i) })));
  old.forEach((r, n) => { r.n = n + 1; r.id = 'RBSO' + n; });
  for (let i = 0; i < old.length; i += 100) psql(`${me}do $i$ declare b jsonb := ${J({ said_at: new Date(Date.now() - 36e5).toISOString(), words: { old: 'out' }, rows: old.slice(i, i + 100) })}; begin perform public.agent_lockedon_import(b || jsonb_build_object('mark', public.agent_lockedon_check(b)->>'mark')); end $i$; analyze;`);
  ok(psql("select count(*) from public.lockedon_records where state = 'check'") === String(+WAIT), 'the questions did not all wait: ' + psql("select count(*) from public.lockedon_records where state = 'check'"));
  const part = p => ({ said_at: new Date(Date.now() - 6e4).toISOString(), words: { prospect: 'lead', appraised: 'appr' }, marks: Array.from({ length: +NAMES }, (_, i) => p ? `Nobody Rbsatall${i}` : who(+PEOPLE - 1 - i).name), rows: Array.from({ length: 100 }, (_, n) => { const k = n + p * 100, i = 1000 + k, b = { n: k + 1, id: 'RBSP' + k, status: n % 9 === 8 ? 'Odd word' : n % 2 ? 'Prospect' : 'Appraised' };
    if (n < 40) return Object.assign(b, { address: `${5000 + k} Rbsnew Street, Rbvale`, name: `Nina Rbsnew${k}`, email: `rbsnew${k}@example.com`, phone: '021 6' + (100000 + k), client_id: 'RBSN' + k }, n % 5 ? {} : { dnc: 'Yes' });   // new
    if (n < 65) return Object.assign(b, { address: home(k), client_id: 'RBSK' + k }, who(k), n % 6 ? {} : { dnc: 'Yes' });   // here
    if (n < 80) return Object.assign(b, { address: `${6000 + k} Rbsnew Street, Rbvale` }, who(i));   // somebody here, at a new home
    if (n < 90) return Object.assign(b, { address: `${7000 + k} Rbsnew Street, Rbvale`, name: `Wanda Rbsshares${k}`, phone: '021 9' + (100000 + k) });   // a held mark's phone number, under another name
    return Object.assign(b, { address: n % 2 ? `${8000 + k} Rbsnew Street, Rbvale` : home(k + 300), name: who(i + 60).name }, n % 3 ? {} : { dnc: 'Yes' }); }) });   // a name alone
  const L = call('the list, with ' + WAIT + ' waiting', 'public.agent_lockedon()'); ok(L.checks.length === Math.min(200, +WAIT) && L.checks.every(c => c.asks[0].options.length), 'the list is short, or a question offers nobody');
  const runs = []; for (const p of [0, 1]) { const b = part(p), c = call(`a check of part ${p + 1}, 100 rows`, `public.agent_lockedon_check(${J(b)})`); ok(c.counts.new > 40 && c.counts.here > 20 && c.counts.check > 5, `part ${p + 1} is not the mix it should be: ` + JSON.stringify(c.counts));
    const i = call(`bringing part ${p + 1} in`, `public.agent_lockedon_import(${J(Object.assign({ mark: c.mark }, b))})`); ok(JSON.stringify(i.rows) === JSON.stringify(c.rows), 'the import did not do what the check list said'); ok(i.earlier.length === +NAMES && i.earlier.every(x => x.dnc === (p ? 'none' : 'asks')), 'the marks with only a name are not what they should be: ' + JSON.stringify(i.earlier.slice(0, 3))); runs.push(i.run); }
  ok(+psql("select count(*) from public.lockedon_records where kind = 'mark' and state = 'check'") === 16, 'the people who share a marked number are not all asked about: ' + psql("select count(*) from public.lockedon_records where kind = 'mark' and state = 'check'"));
  call('the list again, with more waiting', 'public.agent_lockedon()'); const x = L.checks[5]; call('an answer', `public.agent_lockedon_settle('${x.id}', ${J({ mark: [x.asks[0].options[0].id] })})`);
  const c1 = x.asks[0].options[0].id, g = call('the mark on one person', `public.agent_lockedon_mark('${c1}')`); ok(g.on, 'the answer did not mark them'); call('taking it off', `public.agent_lockedon_lift('${c1}', ${g.waits.length})`);
  // by hand, with 1,000 more marks held for people not here (every marked person LockedOn has who isn't in the portal is one): adding somebody marked, giving a
  // name to somebody saved with a number only, and joining two records when one is marked
  psql(`${me}do $h$ declare i int; n text; begin for i in 1 .. 1000 loop n := 'Ira Rbsheld' || chr(97 + i % 26) || chr(97 + i / 26 % 26) || chr(97 + i / 676); perform public.lockedon_mark_hold(null, array['rbsbulk' || i || '@example.com'], array['021 5' || 100000 + i], null, public.lockedon_fit(array[n])); end loop; end $h$; analyze public.lockedon_records;`);
  const lead = (what, no, o) => call(what, `public.agent_lead_create(${J(Object.assign({ kind: 'seller', address: `${no} Rbshand Street, Rbvale` }, o))})`), whose = no => psql(`select c.id from public.leads l join public.properties p on p.id = l.property_id join public.crm_contacts c on c.id = l.contact_id where p.address ilike '${no} Rbshand%'`), st = id => psql(`select status from public.crm_contacts where id = '${id}'`);
  lead('adding somebody marked', 1, { name: 'Ira Rbsheldfaa', email: 'rbsbulk5@example.com', phone: '021 5100005' }); const m1 = whose(1); ok(st(m1) === 'do_not_contact', 'adding somebody marked did not mark them: ' + st(m1));
  lead('adding somebody else with their number', 2, { name: 'Zed Rbsother', phone: '021 5100005' }); const m2 = whose(2); ok(m2 && m2 !== m1, 'the second is not a record of its own');
  const seen = psql(`${me}select 'A:' || (public.agent_double_get('person', '${m2}', '${m1}')->>'seen');`).split('A:')[1], jn = call('joining the two', `public.agent_person_double_join('${m2}', '${m1}', '${seen}')`); ok(jn.state === 'joined' && st(m2) === 'do_not_contact', 'the join did not carry the mark: ' + JSON.stringify(jn).slice(0, 200) + ' ' + st(m2));
  lead('adding a number with no name', 3, { phone: '021 5100009', name: 'Zed Rbsnobody' }); const m3 = whose(3); ok(st(m3) === 'active', 'another name was marked');
  call('a name put right', `public.agent_contact_save('${m3}', ${J({ name: 'Ira Rbsheldjaa' })})`); ok(st(m3) === 'do_not_contact', 'the name put right did not mark them: ' + st(m3));
  // letters: 500 filed, and a part of the file with a mark in every row, each naming somebody who is on one of them
  psql(`${me}select public.agent_outreach_file(${J({ format: 'mre.outreach/1', batch: 'rbs-letters', name: 'Rbs', kind: 'letter', suburb: 'Rbvale', rows: Array.from({ length: 500 }, (_, i) => ({ address: `${1 + i} Rbsletter Street, Rbvale`, names: `${who(i).name.replace('field', 'gate')}` })) })}) is null; analyze;`);
  const all = { said_at: new Date(Date.now() - 6e4).toISOString(), words: { old: 'out' }, rows: Array.from({ length: 100 }, (_, i) => ({ n: i + 1, id: 'RBSL' + i, status: 'Old', address: `${1 + i} Rbsletter Street, Rbvale`, name: who(i).name.replace('field', 'gate'), phone: '021 4' + (100000 + i), dnc: 'Yes' })) }, chk = call('a check, every row marked', `public.agent_lockedon_check(${J(all)})`);
  call('bringing it in, 500 letters filed', `public.agent_lockedon_import(${J(Object.assign({ mark: chk.mark }, all))})`); ok(psql("select count(*) from public.outreach_rows where why = 'stop'") === '100', 'the letters were not stopped: ' + psql("select count(*) from public.outreach_rows where why = 'stop'"));
  for (const p of [1, 0]) call(`Undo of part ${p + 1}`, `public.agent_lockedon_undo('${runs[p]}')`);
} catch (e) { failed = String(e.message || e); } finally { const d = sh(DR, ['--if-exists', DB]); if (d.c !== 0 && !failed) failed = 'the scratch database was not dropped: ' + d.e; }
took.forEach(([w, ms]) => { if (ms > LIMIT) bad.push(`${w} took ${ms} ms, more than ${LIMIT}`); });
console.log(JSON.stringify({ people: +PEOPLE, homes: +HOMES, waiting: +WAIT, names: +NAMES, limit_ms: LIMIT, took_ms: Object.fromEntries(took), problems: bad.concat(failed ? [failed] : []) }, null, 1)); process.exit(bad.length || failed ? 1 : 0);
