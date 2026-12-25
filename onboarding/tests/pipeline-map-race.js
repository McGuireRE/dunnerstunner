// Race test for migration 101 (the map's points and LockedOn), on a LOCAL PostgreSQL stand-in only (never the live project). Two real sessions
// at the same moment; the first of each pair pauses 0.8 s with its work done but not kept, the second starts 0.3 s in.
//   import    the same file brought in twice at once: the second waits, then is refused (its check list no longer holds), and each home has one lead.
//   page      the same new address captured on the page while a file brings it in, each way round: one place, no deadlock.
//   person    the same new email given to a lead on the page while a file brings it in at another home, each way round: one person, no deadlock.
//   feed      the same message twice at once: one lead. An older and a newer message at once, each way round: the newer one stands.
//   undo      Undo against a step being added to a lead it made: whichever is first, nothing is half undone.
//   settle    the same waiting row settled twice at once: once done, once refused.
//   point     a pin dropped by hand against the finder's answer, each way round: the pin stands.
//   clash     one LockedOn id with two addresses at the same moment: one lead, and one question for Tim.
//   mark      a do-not-contact mark against Tim editing the same person, each way round: both hold, no deadlock. The same unsure marked person
//             in two messages at once: one question.
//   runs      two imports undone at the same moment, each way round, and one undone twice: no deadlock, and nothing half undone.
//   later     (not a race) Undo in a later moment, across real transactions: a person put on a lead that was already here comes off it again.
//   second    (not a race) a second import over the first: refused with the reason while it stands, then each undone by itself, newest first.
//   held      a marked person's two imports undone, the last against a message naming them at the same moment: the person it makes is marked.
//   join      "Same person" against LockedOn's mark on the record it puts away, by a message and by an import, each way round: the one kept is
//             marked, no deadlock. Then, across real transactions, an import that filled that record is undone after the join: what it filled comes
//             off the one kept, and nothing else.
// Makes a scratch database from a stand-in (SR_TEMPLATE, default a1chain: the chain to 079), puts on 083, 081 and 101 in that order (083 and 081
// only when they are not there yet), then invented rows.
// SR_PREFIX names the scratch database (default a2_race_). SR_101 is another copy of the migration to try, to see a check fail on older code.
// Run: TZ=Pacific/Auckland node onboarding/tests/pipeline-map-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'a1chain', DB = (process.env.SR_PREFIX || 'a2_race_') + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, true);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const tx = (sql, hold) => `begin; ${AGENT} ${sql} select pg_sleep(${hold || 0}); commit;`;
const race = async (a, b, hold) => { const p = psql(tx(a, hold || 0.8)); await wait(300); const q = psql(tx(b)); return Promise.all([p, q]); };
const one = async sql => { const r = await psql(sql); if (r.c) errs.push('SQL: ' + r.e.slice(0, 300)); return r.o.split('\n').pop(); };
const as = sql => one(`begin; ${AGENT} ${sql} commit;`);
const fine = (rs, what) => ok(rs.every(r => r.c === 0), what + ': ' + rs.map(r => r.e.slice(0, 200)).join(' | '));
const AT = '2026-12-20T00:00:00Z';
const file = (rows, words) => `'${JSON.stringify({ said_at: AT, words: words || { prospect: 'lead' }, rows })}'::jsonb`;
const IMPORT = (rows) => `select public.agent_lockedon_import(${file(rows)} || jsonb_build_object('mark', public.agent_lockedon_check(${file(rows)})->>'mark'));`;
const marked = async rows => { const m = await as(`select public.agent_lockedon_check(${file(rows)})->>'mark';`); return `select public.agent_lockedon_import(${file(rows)} || '{"mark":"${m}"}');`; };
const feed = (o) => `select public.lockedon_feed((select value from public.app_secrets where name = 'lockedon_feed'), '${JSON.stringify(o)}'::jsonb);`;
(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    for (const [f, has] of [['083_same_person_no.sql', 'person_carry_no'], ['081_leads_cards.sql', 'crm_sources'], ['101_pipeline_map.sql']]) { if (has && await one(`select exists (select 1 from pg_proc where proname = '${has}')`) === 't') continue; const m = await psql(fs.readFileSync(f.startsWith('101') && process.env.SR_101 || path.join(__dirname, '..', 'migrations', f), 'utf8')); if (m.c) throw new Error(f + ' did not apply: ' + m.e); }
    const row = (n, id, no, x) => Object.assign({ n, id, status: 'Prospect', address: `${no} Rbrace Street, Rbvale` }, x);
    const leadsAt = no => one(`select count(*) from public.leads l join public.properties p on p.id = l.property_id where p.address ilike '${no} Rbrace%'`), places = no => one(`select count(*) from public.properties where address ilike '${no} Rbrace%'`);
    // import
    const two = [row(1, 'R1', 9101, { name: 'Ann Rbraceone', email: 'rb-race-ann@example.com' }), row(2, 'R2', 9102)], I = await marked(two);
    let r = await race(I, I); ok(r[0].c === 0 && r[1].c && /Something changed/.test(r[1].e), 'import twice: ' + r.map(x => x.e.slice(0, 160)).join(' | '));
    out.import = `${await leadsAt(9101)},${await leadsAt(9102)},${await one(`select count(*) from public.crm_contacts where display_name = 'Ann Rbraceone'`)}`; ok(out.import === '1,1,1', 'import twice: ' + out.import);
    // page
    for (const flip of [false, true]) { const no = flip ? 9104 : 9103, A = await marked([row(1, 'R' + no, no, { name: 'Bea Rbrace' + (flip ? 'x' : 'y'), email: `rb-race-bea${no}@example.com` })]), B = `select public.agent_lead_create('{"kind":"seller","address":"${no} Rbrace Street, Rbvale","name":"Cal Rbrace${no}","email":"rb-race-cal${no}@example.com"}');`;
      r = await race(flip ? B : A, flip ? A : B); ok(!r.some(x => /deadlock/.test(x.e)), 'page: ' + r.map(x => x.e.slice(0, 200)).join(' | ')); const pl = await places(no); ok(pl === '1', `page ${no}: ${pl} places`); out['page' + (flip ? 2 : '')] = `${pl} place, ${await leadsAt(no)} lead(s)` + (r[1].c ? ', the second refused: ' + (r[1].e.match(/ERROR: +([^\n]*)/) || [])[1] : ''); }
    // person
    for (const flip of [false, true]) { const no = flip ? 9106 : 9105, em = `rb-race-dee${no}@example.com`, A = await marked([row(1, 'R' + no, no, { name: 'Dee Rbrace' + no, email: em })]), lead = await as(`select public.agent_lead_create('{"kind":"seller","address":"${no}1 Rbrace Street, Rbvale"}')->>'id';`), B = `select public.agent_lead_person('${lead}', '{"as":"main","name":"Dee Rbrace${no}","email":"${em}"}');`;
      r = await race(flip ? B : A, flip ? A : B); ok(!r.some(x => /deadlock/.test(x.e)), 'person: ' + r.map(x => x.e.slice(0, 200)).join(' | ')); const n = await one(`select count(distinct contact_id) from public.crm_contact_methods where value_norm = '${em}'`); ok(n === '1', `person ${no}: ${n} people`); out['person' + (flip ? 2 : '')] = n + ' person' + (r[1].c ? ', the second refused: ' + (r[1].e.match(/ERROR: +([^\n]*)/) || [])[1] : ''); }
    // feed
    const M = (at, st) => feed({ type: 'property', id: 'F1', said_at: at, status: st || 'Prospect', address: '9107 Rbrace Street, Rbvale', name: 'Eli Rbracefeed', email: 'rb-race-eli@example.com' });
    fine(await race(M(AT), M(AT)), 'feed twice'); out.feed = await leadsAt(9107); ok(out.feed === '1', 'feed twice: ' + out.feed);
    await psql(`insert into public.lockedon_records (kind, lockedon_id, status, stage, said_at, state, came) values ('property', 'W2', 'Appraised', 'appr', now(), 'out', 'file')`);
    for (const flip of [false, true]) { const O = M(flip ? '2026-12-20T05:00:00Z' : '2026-12-20T01:00:00Z', 'Prospect'), N = M(flip ? '2026-12-20T06:00:00Z' : '2026-12-20T02:00:00Z', 'Appraised'); fine(await race(flip ? N : O, flip ? O : N), 'feed, older and newer'); const s = await one(`select status || ' ' || stage from public.lockedon_records where lockedon_id = 'F1'`); ok(s === 'Appraised appr', 'feed, older and newer: ' + s); out['newer' + (flip ? 2 : '')] = s; }
    // undo
    for (const flip of [false, true]) { const no = flip ? 9109 : 9108, run = await as((await marked([row(1, 'R' + no, no, { name: 'Fay Rbrace' + no, email: `rb-race-fay${no}@example.com` })])).replace(/;$/, `->>'run';`)), lead = await one(`select lead_id from public.lockedon_records where lockedon_id = 'R${no}'`);
      const U = `select public.agent_lockedon_undo('${run}');`, S = `select public.agent_lead_step('${lead}', '{"title":"Rb call","due_on":"2027-01-05"}');`; r = await race(flip ? S : U, flip ? U : S);
      ok(r[0].c === 0 && r[1].c && !/deadlock/.test(r[1].e), 'undo: ' + r.map(x => x.c + ' ' + x.e.slice(0, 200)).join(' | ')); const n = await leadsAt(no); ok(n === (flip ? '1' : '0'), 'undo: leads left ' + n); out['undo' + (flip ? 2 : '')] = n + ' lead, the second refused: ' + (r[1].e.match(/ERROR: +([^\n]*)/) || [])[1]; }
    // settle
    await as(await marked([row(1, 'R9110', 9110, { status: 'Rb odd word' })])); const wid = await one(`select id from public.lockedon_records where lockedon_id = 'R9110' and state = 'check'`), S2 = `select public.agent_lockedon_settle('${wid}', '{"stage":"appr"}');`;
    r = await race(S2, S2); out.settle = await leadsAt(9110); ok(r[0].c === 0 && r[1].c && /settled already/.test(r[1].e) && out.settle === '1', 'settle: ' + out.settle + ' ' + r.map(x => x.e.slice(0, 200)).join(' | '));
    // clash
    { const C = no => feed({ type: 'property', id: 'F9', said_at: AT, status: 'Prospect', address: `${no} Rbrace Street, Rbvale`, name: 'Ida Rbrace' + no, email: `rb-race-ida${no}@example.com` });
      fine(await race(C(9120), C(9121)), 'clash'); out.clash = `${+await leadsAt(9120) + +await leadsAt(9121)} lead, ${await one(`select count(*) from public.lockedon_records where lockedon_id = 'F9' and state = 'check' and asks->0->>'ask' = 'property'`)} question, ${await one(`select count(*) from public.crm_property_links l join public.properties p on p.id = l.property_id where p.address ilike '9120 Rbrace%'`)} owner`; ok(out.clash === '1 lead, 1 question, 1 owner', 'clash: ' + out.clash); }
    // mark
    for (const flip of [false, true]) { const em = `rb-race-jon${+flip}@example.com`, cid = (await as(`select public.agent_lead_create('{"kind":"seller","address":"${flip ? 9123 : 9122} Rbrace Street, Rbvale","name":"Jon Rbrace${+flip}x","email":"${em}"}');`), await one(`select contact_id from public.crm_contact_methods where value_norm = '${em}'`));
      const K = feed({ type: 'property', id: 'M' + +flip, said_at: AT, status: 'Sold', address: '9124 Rbrace Street, Rbvale', name: `Jon Rbrace${+flip}x`, email: em, dnc: true }), Ed = `select public.agent_contact_method('${cid}', '{"kind":"mobile","value":"021 000 009${+flip}","got":"given"}');`;
      fine(await race(flip ? Ed : K, flip ? K : Ed), 'mark'); const s = await one(`select c.status || ' ' || (select count(*) from public.crm_contact_methods m where m.contact_id = c.id) from public.crm_contacts c where c.id = '${cid}'`); ok(s === 'do_not_contact 2', 'mark: ' + s); out['mark' + (flip ? 2 : '')] = s; }
    { const K = id => feed({ type: 'property', id, said_at: AT, status: 'Sold', address: '9125 Rbrace Street, Rbvale', name: 'Kay Notjon', email: 'rb-race-jon0@example.com', dnc: true }); fine(await race(K('M8'), K('M9')), 'mark, unsure'); out.asked = await one(`select count(*) from public.lockedon_records where state = 'check' and fields->>'name' = 'Kay Notjon'`); ok(out.asked === '1', 'one question for one marked person: ' + out.asked); }
    // runs
    const bring = async rows => await as((await marked(rows)).replace(/;$/, `->>'run';`)), undo = r => `select public.agent_lockedon_undo('${r}');`;
    for (const flip of [false, true]) { const no = flip ? 9128 : 9126, A = await bring([row(1, 'R' + no, no, { name: 'Lou Rbrace' + no, email: `rb-race-lou${no}@example.com` })]), B = await bring([row(1, 'R' + (no + 1), no + 1, { name: 'Mae Rbrace' + no, email: `rb-race-mae${no}@example.com` })]);
      fine(await race(undo(flip ? B : A), undo(flip ? A : B)), 'runs'); const n = `${await places(no)},${await places(no + 1)}`; ok(n === '0,0', 'two runs undone at once: ' + n); out['runs' + (flip ? 2 : '')] = n; }
    { const A = await bring([row(1, 'R9130', 9130)]); r = await race(undo(A), undo(A)); ok(r[0].c === 0 && r[1].c && /not there now/.test(r[1].e) && await places(9130) === '0', 'one run undone twice at once: ' + r.map(x => x.e.slice(0, 160)).join(' | ')); }
    // point
    for (const flip of [false, true]) { const ad = `911${flip ? 2 : 1} Rbrace Street, Rbvale`, H = `select public.agent_map_point('{"address":"${ad}","from":"hand","lon":170.5,"lat":-45.9}');`, F = `select public.agent_map_point('{"address":"${ad}","state":"found","lon":170.6,"lat":-45.8}');`; fine(await race(flip ? F : H, flip ? H : F), 'point'); const s = await one(`select came_from || ' ' || lon from public.map_points where address = '${ad}'`); ok(s === 'hand 170.5', 'point: ' + s); out['point' + (flip ? 2 : '')] = s; }
    // later
    const old = await as(`select public.agent_lead_create('{"kind":"seller","address":"9113 Rbrace Street, Rbvale"}')->>'id';`), kept = await as(`select public.agent_lead_create('{"kind":"seller","address":"9114 Rbrace Street, Rbvale","name":"Gil Rbracekept","email":"rb-race-gil@example.com"}')->>'contact_id';`);
    const snap = `select md5(concat_ws('|', (select string_agg((to_jsonb(l) - 'updated_at')::text, '|' order by id) from public.leads l), (select string_agg((to_jsonb(c) - 'updated_at')::text, '|' order by id) from public.crm_contacts c), (select string_agg((to_jsonb(m))::text, '|' order by id) from public.crm_contact_methods m), (select string_agg(id::text, '|' order by id) from public.properties), (select string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by id) from public.crm_property_links x), (select string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by id) from public.person_links x), (select string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by id) from public.lead_people x)))`;
    const before = await one(snap), run = await as((await marked([row(1, 'R9113', 9113, { name: 'Hana Rbraceput', email: 'rb-race-hana@example.com' }), row(2, 'R9114', 9114, { name: 'Gil Rbracekept', email: 'rb-race-gil@example.com', phone: '021 000 0081', client_id: 'RC1' }), row(3, 'R9115', 9115, { name: 'Hana Rbraceput', email: 'rb-race-hana@example.com', phone: '021 000 0101' })])).replace(/;$/, `->>'run';`));
    ok(await one(`select c.display_name from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${old}'`) === 'Hana Rbraceput', 'later: the blank person was filled'); await wait(50); await as(`select public.agent_lockedon_undo('${run}');`);
    out.later = (await one(snap)) === before ? 'every row as it was' : 'NOT AS IT WAS'; ok(out.later === 'every row as it was', 'later: ' + out.later);
    // second: more is filled on the same people, someone is put on a home that had nobody, and a new one is made
    const start = await one(snap), one_ = [row(1, 'R9140', 9140, { name: 'Ned Rbracetwice', email: 'rb-race-ned@example.com' }), row(2, 'R9141', 9141)], R1 = await bring(one_), mid = await one(snap); await wait(20);
    const R2 = await bring([Object.assign({}, one_[0], { phone: '021 000 0085', client_id: 'RCN1' }), Object.assign({}, one_[1], { name: 'Oli Rbracelate', email: 'rb-race-oli@example.com' }), row(3, 'R9142', 9142)]);
    ok(await one(`select count(*) from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where c.display_name = 'Ned Rbracetwice'`) === '2' && await leadsAt(9142) === '1', 'second: it filled and made');
    const first = await psql(tx(undo(R1))); out.second = (first.e.match(/ERROR: +([^\n]*)/) || [])[1]; ok(first.c && /^A later import has 914[01] Rbrace Street, Rbvale in it too\. Undo that one first$/.test(out.second), 'second: the first waits, and says why: ' + out.second); await wait(20);
    await as(undo(R2)); out.second2 = (await one(snap)) === mid ? 'as the first left it' : 'NOT AS THE FIRST LEFT IT'; ok(out.second2 === 'as the first left it', 'second undone: ' + out.second2); ok(await one(`select string_agg(state, ',' order by lockedon_id) from public.lockedon_records where lockedon_id in ('R9140', 'R9141', 'R9142')`) === 'added,added', 'and LockedOn\'s rows are as the first left them'); await wait(20);
    await as(undo(R1)); out.first = (await one(snap)) === start ? 'every row as it was' : 'NOT AS IT WAS'; ok(out.first === 'every row as it was' && await one(`select count(*) from public.lockedon_records where lockedon_id in ('R9140', 'R9141', 'R9142')`) === '0', 'then the first: ' + out.first);
    // his own correction, across real transactions, still holds it
    const F = await bring([row(1, 'R9143', 9143, { name: 'Gil Rbracekept', email: 'rb-race-gil@example.com', phone: '021 000 0086' })]), [mid_, gil] = (await one(`select id || ' ' || contact_id from public.crm_contact_methods where value_norm = '0210000086'`)).split(' '); await as(`select public.agent_contact_method('${gil}', '{"edit":{"id":"${mid_}","value":"021 000 0087"}}');`);
    const f = await psql(tx(undo(F))); ok(f.c && /has been changed since, so this import stays/.test(f.e) && await one(`select value_norm from public.crm_contact_methods where id = '${mid_}'`) === '0210000087', 'a number he corrected holds the import: ' + f.e.slice(0, 200)); out.corrected = await one(`select value from public.crm_contact_methods where id = '${mid_}'`);
    // held
    { const mk = [row(1, 'R9150', 9150, { name: 'Jo Rbraceheld', email: 'rb-race-jo@example.com' })], A = await bring(mk); await wait(20);
      const B = await bring([row(1, 'R9151', 9151, { name: 'Jo Rbraceheld', email: 'rb-race-jo@example.com', phone: '021 000 0089', client_id: 'RCJ1', dnc: 'Yes' })]); await wait(20);
      ok(await one(`select status from public.crm_contacts where display_name = 'Jo Rbraceheld'`) === 'do_not_contact', 'held: marked by the second import');
      const early = await psql(tx(undo(A))); ok(early.c && /Undo that one first/.test(early.e), 'held: the older one is refused: ' + early.e.slice(0, 200));
      await as(undo(B)); await wait(20);
      const M9 = feed({ type: 'property', id: 'F9152', said_at: AT, status: 'Prospect', address: '9152 Rbrace Street, Rbvale', name: 'Jo Rbraceheld', email: 'rb-race-jo@example.com' });
      r = await race(undo(A), M9); fine(r, 'held'); out.held = await one(`select string_agg(status || ' ' || marketing_consent, ',') from public.crm_contacts where display_name = 'Jo Rbraceheld'`); ok(out.held === 'do_not_contact opted_out', 'held: the person the message makes is marked: ' + out.held);
      const C = await bring([row(1, 'R9153', 9153, { name: 'Jo Newname', client_id: 'RCJ1' })]); ok(!!C && await one(`select status from public.crm_contacts where display_name = 'Jo Newname'`) === 'do_not_contact', 'held: by the LockedOn number too'); }
    // join
    const pair = async (no, nm, em) => { await as(`select public.agent_lead_create('{"kind":"seller","address":"${no} Rbrace Street, Rbvale","name":"${nm}","phone":"021 000 ${no}"}');`); await wait(20); await as(`select public.agent_lead_create('{"kind":"seller","address":"${no + 1} Rbrace Street, Rbvale","name":"${nm}","email":"${em}"}');`);
      const [kept_, dup] = (await one(`select string_agg(l.contact_id::text, ' ' order by p.address) from public.leads l join public.properties p on p.id = l.property_id where p.address in ('${no} Rbrace Street, Rbvale', '${no + 1} Rbrace Street, Rbvale')`)).split(' '); return { kept: kept_, dup, J: `select public.agent_person_link_resolve('${await one(`select id from public.person_links where doubt is not null and contact_id = '${dup}' and doubt_contact_id = '${kept_}'`)}', true);` }; };
    const how = async p => await one(`select c.status || ' ' || c.marketing_consent || ' ' || (select count(*) from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null) || ' ' || (select (d.archived_at is not null)::text from public.crm_contacts d where d.id = '${p.dup}') from public.crm_contacts c where c.id = '${p.kept}'`), MARKED = 'do_not_contact opted_out 0 true';
    for (const flip of [false, true]) { const no = flip ? 9164 : 9160, nm = 'Pia Rbrace' + no, em = `rb-race-pia${no}@example.com`, p = await pair(no, nm, em), K = feed({ type: 'client', id: 'RCP' + no, said_at: AT, name: nm, email: em, dnc: true });
      fine(await race(flip ? K : p.J, flip ? p.J : K), 'join against a message'); const s = await how(p); ok(s === MARKED, `join against a message${flip ? ', the message first' : ''}: ${s}`); out['join' + (flip ? 2 : '')] = s; }
    for (const flip of [false, true]) { const no = flip ? 9174 : 9170, nm = 'Quin Rbrace' + no, em = `rb-race-quin${no}@example.com`, p = await pair(no, nm, em), rows = [row(1, 'R' + no, no + 1, { name: nm, email: em, client_id: 'RCQ' + no, dnc: 'Yes' })], I2 = await marked(rows);
      r = await race(flip ? I2 : p.J, flip ? p.J : I2); ok(!r.some(x => /deadlock/.test(x.e)) && r[0].c === 0, 'join against an import: ' + r.map(x => x.e.slice(0, 200)).join(' | ')); if (r[1].c) { ok(!flip && /Something changed/.test(r[1].e), 'join against an import, the second: ' + r[1].e.slice(0, 200)); await bring(rows); }
      const s = await how(p); ok(s === MARKED, `join against an import${flip ? ', the import first' : ''}: ${s}`); out['joinImport' + (flip ? 2 : '')] = s + (r[1].c ? ', the import refused, then brought in' : ''); }
    { const p = await pair(9180, 'Rae Rbracejoin', 'rb-race-rae@example.com'); await wait(20); const all = c => one(`select coalesce(c.lockedon_client_id, '-') || ' ' || c.status || ' ' || (select string_agg(m.value_norm, ',' order by m.value_norm) from public.crm_contact_methods m where m.contact_id = c.id) from public.crm_contacts c where c.id = '${c}'`);
      await psql(`update public.crm_contact_methods set kind = 'email', value = 'rb-race-rae2@example.com' where contact_id = '${p.kept}' and kind in ('mobile', 'phone')`);
      const R = await bring([row(1, 'R9182', 9181, { name: 'Rae Rbracejoin', email: 'rb-race-rae@example.com', phone: '021 000 0099', client_id: 'RCR1' })]); await wait(20);
      await as(p.J); const j = await all(p.kept); ok(j === 'RCR1 active 0210000099,rb-race-rae2@example.com,rb-race-rae@example.com', 'join, then Undo: joined: ' + j); await wait(20);
      await as(undo(R)); const u = await all(p.kept); ok(u === '- active rb-race-rae2@example.com,rb-race-rae@example.com' && await one(`select count(*) from public.lockedon_records where lockedon_id = 'R9182'`) === '0', 'join, then Undo: ' + u); out.joinUndo = u; }
  } catch (e) { errs.push(String(e.message || e)); } finally { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
