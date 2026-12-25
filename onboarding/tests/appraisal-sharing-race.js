// Race test for migration 092 (sharing and withdrawing a sent appraisal), on a LOCAL PostgreSQL stand-in only, never the live project.
//   twice      two owners share with the same person at the same moment: one share, the other is told they can already open it.
//   withdraw   Tim withdraws while a share is being made: whichever comes first, the person has nothing to open and is told, or never got one.
//   update     an updated version is being sent while Tim withdraws in another tab: the withdrawal says there is a newer version, or the
//              newer version is sent after it; never a version closed without Tim having seen it.
//   busy       Tim's own tap holds the person in People: the share goes at once without waiting for him, and is filed afterwards.
//   untouched  while a share is being made, Tim's tap on the seller's own record never waits.
//   proceed    a seller presses "I'd like to proceed" while Tim withdraws, either first: no price is left in Questions before we meet.
//   sign       a seller signs while Tim takes the agreement back: refused, nothing kept; signed first, the withdrawal says so and stops.
//   person     the same when Tim signs them up in person on his own device in another tab.
//   lawyer     a seller sends the agreement to their lawyer while it is taken back: refused, and no new lawyer link.
//   claim      a seller signs in (which claims their agreements) while one is taken back: it isn't claimed.
//   aftersign  a seller signs, for real and later, an agreement naming a version already withdrawn: it opens nothing. One signed before does.
//   five       a seller on their fifth share of the day presses Share on two different appraisals at once: one goes, one is told.
//   crossed    two sellers share on two appraisals in opposite orders at once: nobody waits for ever.
// Run: PGHOST=... PGPORT=... PGUSER=... TZ=Pacific/Auckland node onboarding/tests/appraisal-sharing-race.js
// SH_TEMPLATE (default sh_base) is a database made by tests/appraisal-sharing-chain.sh, without 092 (it has everything before it).
// SH_MIGRATION points it at another copy of 092: that is how each check was seen to fail with its fix taken out.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SH_TEMPLATE || 'sh_base', DB = 'shrace_' + process.pid;
const psql = sql => new Promise(res => { const t0 = Date.now(), p = spawn('psql', ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-']); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim(), ms: Date.now() - t0 })); p.stdin.end(sql); });
const errs = [], out = {}; const ok = (c, m) => { if (!c) errs.push(m); };
const wait = ms => new Promise(r => setTimeout(r, ms));
const as = (n, i) => `set request.jwt.claims to '${JSON.stringify({ email: `rb-${n}@example.com`, sub: '33333333-3333-3333-3333-3333333333' + i, role: 'authenticated' })}';`;
const ANN = as('ann', 71), BOB = as('bob', 72), TIM = as('gus', 73), SAM = as('sam', 74);
const share = (s, nm, em) => `select public.vendor_appraisal_share('${s}', '${nm}', '${em}', 'Lawyer')->>'share_id';`;
(async () => {
  execFileSync('createdb', ['-T', T, DB]);
  try {
    const m = await psql(fs.readFileSync(process.env.SH_MIGRATION || path.join(__dirname, '..', 'migrations', '092_appraisal_sharing.sql'), 'utf8')); if (m.c) throw new Error(m.e);
    const mk = async tag => { const r = await psql(`${TIM} do $s$ declare pid uuid; a uuid; b uuid; begin
        insert into public.agents (email, name) select 'rb-gus@example.com', 'RB' where not exists (select 1 from public.agents where email = 'rb-gus@example.com');
        insert into public.properties (address) values ('RB ${tag} Race Street, Rbvale') returning id into pid;
        insert into public.property_people (property_id, position, legal_name, email, role, source) values (pid, 1, 'Ann Rbrace', 'rb-ann@example.com', 'owner', 'agreement'), (pid, 2, 'Bob Rbrace', 'rb-bob@example.com', 'owner', 'agreement');
        insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB ${tag}', 'RB ${tag} Race Street, Rbvale', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into a;
        perform public.agent_appraisal_send(a, array['rb-ann@example.com', 'rb-bob@example.com'], 'RB', '[the appraisal link]', null);
        insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values (pid, 'RB ${tag} 2', 'RB ${tag} Race Street, Rbvale', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into b;
        insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (b, a, a, 'rb-test'); end $s$;
        select s.id || '|' || s.chain_id || '|' || (select appraisal_id from public.appraisal_versions v where v.chain_id = s.chain_id) from public.appraisal_snapshots s join public.properties p on p.id = s.property_id where p.address = 'RB ${tag} Race Street, Rbvale';`);
      if (r.c) throw new Error('set-up: ' + r.e); const [snap, chain, v2] = r.o.split('\n').pop().split('|'); return { snap, chain, v2 }; };
    const withdraw = (x, v) => `select public.agent_appraisal_withdraw('${x.chain}', ${v}, 'market', 'RB')->>'withdrawal_id';`;

    let x = await mk('twice'), a, b;
    a = psql(`${ANN} begin; ${share(x.snap, 'Sam Rbtaylor', 'rb-sam@example.com')} select pg_sleep(0.7); commit;`); await wait(250); b = psql(`${BOB} ${share(x.snap, 'Sam Rbtaylor', 'rb-sam@example.com')}`); [a, b] = [await a, await b];
    out.twice = [a.c, b.c, b.e.split('\n')[0], (await psql(`select count(*) from public.named_shares where subject_id = '${x.chain}'`)).o];
    ok(a.c === 0 && b.c !== 0 && /can already open this/.test(b.e) && out.twice[3] === '1', 'two owners at once make one share: ' + JSON.stringify(out.twice));

    x = await mk('withdraw');
    a = psql(`${ANN} begin; ${share(x.snap, 'Sam Rbtaylor', 'rb-sam@example.com')} select pg_sleep(0.7); commit;`); await wait(250); b = psql(`${TIM} ${withdraw(x, 1)}`); [a, b] = [await a, await b];
    const told = (await psql(`select string_agg(to_email, ',' order by to_email) from public.appraisal_share_mail where kind = 'withdrawn' and snapshot_id = '${x.snap}'`)).o, sees = (await psql(`${SAM} select public.vendor_appraisal_read('${x.chain}')->>'withdrawn'`)).o;
    out.withdraw = [a.c, b.c, told, sees]; ok(a.c === 0 && b.c === 0 && /rb-sam/.test(told) && sees === 'true', 'the share first: closed, and he is told: ' + JSON.stringify(out.withdraw));
    x = await mk('withdraw2');
    a = psql(`${TIM} begin; ${withdraw(x, 1)} select pg_sleep(0.7); commit;`); await wait(250); b = psql(`${ANN} ${share(x.snap, 'Sam Rbtaylor', 'rb-sam@example.com')}`); [a, b] = [await a, await b];
    out.withdraw2 = [a.c, b.c, b.e.split('\n')[0]]; ok(a.c === 0 && b.c !== 0 && /Not found/.test(b.e), 'the withdrawal first: nothing is shared after it: ' + JSON.stringify(out.withdraw2));

    x = await mk('update');
    a = psql(`${TIM} begin; select public.agent_appraisal_send('${x.v2}', array['rb-ann@example.com'], 'RB', '[the appraisal link]', null)->>'version'; select pg_sleep(0.7); commit;`); await wait(250); b = psql(`${TIM} ${withdraw(x, 1)}`); [a, b] = [await a, await b];
    out.update = [a.c, b.c, b.e.split('\n')[0]]; ok(a.c === 0 && b.c !== 0 && /newer version/.test(b.e), 'a version sent meanwhile is never closed unseen: ' + JSON.stringify(out.update));

    x = await mk('busy');
    await psql(`with c as (insert into public.crm_contacts (display_name) values ('Lou Rblaw') returning id) insert into public.crm_contact_methods (contact_id, kind, value, source) select id, 'email', 'rb-lou@example.com', 'tim' from c`);
    a = psql(`begin; select id from public.crm_contacts where display_name = 'Lou Rblaw' for no key update; select pg_sleep(4); commit;`); await wait(250); b = await psql(`${ANN} ${share(x.snap, 'Lou Rblaw', 'rb-lou@example.com')}`);
    const un = (await psql(`select filed_at is null from public.named_shares where person_email = 'rb-lou@example.com'`)).o; a = await a;
    const later = (await psql(`${TIM} select public.agent_named_shares_file();`)).o, once = (await psql(`select count(*) || '|' || (select count(*) from public.person_links where source = 'named_share' and source_id = (select id from public.named_shares where person_email = 'rb-lou@example.com')) from public.crm_contact_methods where value_norm = 'rb-lou@example.com'`)).o;
    out.busy = [b.c, b.ms, un, later, once]; ok(b.c === 0 && b.ms < 2500 && un === 't' && later === '1' && once === '1|1', 'a busy person never stops or holds up a share, and is filed once afterwards: ' + JSON.stringify(out.busy));

    await psql(`do $s$ declare r record; begin for r in select id, property_id, legal_name, email from public.property_people where email = 'rb-ann@example.com' loop perform public.person_link('property_people', r.id, r.property_id, r.legal_name, null, r.email, null, false, 'owner', true); end loop; end $s$;`);
    x = await mk('untouched'); await psql(`select public.person_link('property_people', pp.id, pp.property_id, pp.legal_name, null, pp.email, null, false, 'owner', true) from public.property_people pp where pp.email = 'rb-ann@example.com'`);
    a = psql(`${ANN} begin; ${share(x.snap, 'Mia Rbfam', 'rb-mia@example.com')} select pg_sleep(0.8); commit;`); await wait(300);
    b = await psql(`select id from public.crm_contacts where id in (select contact_id from public.person_links where source = 'property_people') order by id for no key update nowait;`); a = await a;
    out.untouched = [a.c, b.c, b.ms, b.e.split('\n')[0]]; ok(a.c === 0 && b.c === 0 && b.o !== '', 'Tim\'s tap on the seller\'s record is never held: ' + JSON.stringify(out.untouched));

    // ── the agreements: made signable, in the words a real one has ──
    const UID = { ann: '33333333-3333-3333-3333-333333333371', bob: '33333333-3333-3333-3333-333333333372' };
    await psql(`insert into auth.users (id) values ('${UID.ann}'), ('${UID.bob}') on conflict do nothing`);
    const agree = async (x, o) => { o = Object.assign({ status: 'sent', who: 'ann', claimed: true, v: 1 }, o || {}); const r = await psql(`${TIM} do $s$ declare a uuid; begin
        insert into public.agreements (address, property_id, status, config, answers, legal) select s.content->>'address', s.property_id, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=${x.chain}&v=${o.v}'),
          '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"]}', '{"choice":"waive"}' from public.appraisal_snapshots s where s.id = '${x.snap}' returning id into a;
        insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (a, 1, 'Ann Rbrace', 'rb-${o.who}@example.com', ${o.claimed ? `'${UID[o.who]}'` : 'null'});
        update public.agreements set status = '${o.status}' where id = a; end $s$;
        select a.id || '|' || p.id from public.agreements a join public.agreement_people p on p.agreement_id = a.id order by a.created_at desc limit 1;`); if (r.c) throw new Error('agreement: ' + r.e); const [id, person] = r.o.split('\n').pop().split('|'); return { id, person }; };
    const takeBack = (x, g) => `select public.agent_appraisal_withdraw('${x.chain}', 1, 'market', 'RB', '', array['${g.id}']::uuid[])->>'withdrawal_id';`;
    const sign = g => `select public.vendor_sign('${g.id}', 'agreements/${g.id}/signatures/rb.png', '{"rb":1}', 'RB')->>'remaining';`;
    const inPerson = g => `select public.agent_sign_in_person('${g.id}', '${g.person}', 'agreements/${g.id}/signatures/rb.png', jsonb_build_object('rb', 1, 'id_check', jsonb_build_object('type', 'passport', 'checked', true, 'by', 'RB Agent', 'at', now())), 'RB')->>'remaining';`;
    const state = async g => (await psql(`select a.status || '|' || (p.signed_at is not null) || '|' || (p.user_id is null) || '|' || (select count(*) from public.signatures s where s.agreement_id = a.id) || '|' || (select count(*) from public.lawyer_links l where l.agreement_id = a.id and l.expires_at > now()) from public.agreements a join public.agreement_people p on p.agreement_id = a.id where a.id = '${g.id}'`)).o;
    const both = async (first, second) => { const a = psql(first.replace(/^(set [^;]*;)/, '$1 begin;') + ' select pg_sleep(0.7); commit;'); await wait(250); const b = psql(second); return [await a, await b]; };
    const prices = async x => (await psql(`select count(*) from public.prelistings l join public.appraisal_snapshots s on s.property_id = l.property_id where s.id = '${x.snap}' and l.appraisal ? 'price'`)).o;
    const go = x => `select public.vendor_appraisal_proceed('${x.snap}')->>'prelisting_id';`;

    x = await mk('proceed'); [a, b] = await both(TIM + ' ' + withdraw(x, 1), ANN + ' ' + go(x));
    out.proceed = [a.c, b.c, b.e.split('\n')[0], await prices(x)]; ok(a.c === 0 && b.c !== 0 && /Not found/.test(b.e) && out.proceed[3] === '0', 'withdrawn while a proceed waits: refused, no price: ' + JSON.stringify(out.proceed));
    x = await mk('proceed2'); [a, b] = await both(ANN + ' ' + go(x), TIM + ' ' + withdraw(x, 1));
    out.proceed2 = [a.c, b.c, await prices(x), (await psql(`select jsonb_array_length(held) from public.appraisal_withdrawals where chain_id = '${x.chain}'`)).o]; ok(a.c === 0 && b.c === 0 && out.proceed2[2] === '0' && out.proceed2[3] === '1', 'a proceed first: its price is taken out: ' + JSON.stringify(out.proceed2));

    x = await mk('sign'); let g = await agree(x); [a, b] = await both(TIM + ' ' + takeBack(x, g), ANN + ' ' + sign(g));
    out.sign = [a.c, b.c, b.e.split('\n')[0], await state(g)]; ok(a.c === 0 && b.c !== 0 && /can no longer be changed/.test(b.e) && out.sign[3] === 'draft|false|true|0|0', 'taken back while they sign: refused: ' + JSON.stringify(out.sign));
    x = await mk('sign2'); g = await agree(x); [a, b] = await both(ANN + ' ' + sign(g), TIM + ' ' + takeBack(x, g));
    out.sign2 = [a.c, b.c, b.e.split('\n')[0], await state(g)]; ok(a.c === 0 && b.c !== 0 && /has been signed/.test(b.e) && out.sign2[3] === 'signed|true|false|1|0', 'signed first: it stays signed, and he is told: ' + JSON.stringify(out.sign2));
    x = await mk('person'); g = await agree(x); [a, b] = await both(TIM + ' ' + takeBack(x, g), TIM + ' ' + inPerson(g));
    out.person = [a.c, b.c, b.e.split('\n')[0], await state(g)]; ok(a.c === 0 && b.c !== 0 && /taken back just now/.test(b.e) && out.person[3] === 'draft|false|true|0|0', 'taken back while signing in person: refused: ' + JSON.stringify(out.person));
    x = await mk('person2'); g = await agree(x, { status: 'draft' }); a = await psql(TIM + ' ' + inPerson(g)); out.person2 = [a.c, await state(g)]; ok(a.c === 0 && /^signed\|true/.test(out.person2[1]), 'a draft is still signed in person as before: ' + JSON.stringify(out.person2));
    x = await mk('lawyer'); g = await agree(x); [a, b] = await both(TIM + ' ' + takeBack(x, g), ANN + ` select public.vendor_send_to_lawyer('${g.id}', 'Lou Rblaw', '', 'rb-lou2@example.com');`);
    out.lawyer = [a.c, b.c, b.e.split('\n')[0], await state(g)]; ok(a.c === 0 && b.c !== 0 && out.lawyer[3] === 'draft|false|true|0|0', 'taken back while they send it to their lawyer: not re-opened, no link: ' + JSON.stringify(out.lawyer));
    x = await mk('claim'); g = await agree(x, { claimed: false }); [a, b] = await both(TIM + ' ' + takeBack(x, g), ANN + ' select count(*) from public.claim_my_agreements();');
    out.claim = [a.c, b.c, await state(g)]; ok(a.c === 0 && b.c === 0 && out.claim[2] === 'draft|false|true|0|0', 'taken back while they sign in: not claimed: ' + JSON.stringify(out.claim));
    // for real, one after the other: signed before the withdrawal opens the version; signed after it does not
    x = await mk('aftersign'); const g1 = await agree(x), g2 = await agree(x, { who: 'bob' }); await psql(ANN + ' ' + sign(g1)); await psql(TIM + ' ' + withdraw(x, 1)); b = await psql(BOB + ' ' + sign(g2));
    const reads = async w => (await psql(`${w} select coalesce(public.vendor_appraisal_read('${x.chain}', 1)->>'role', 'notice')`)).o; out.aftersign = [b.c, await reads(ANN), await reads(BOB)];
    ok(b.c === 0 && out.aftersign[1] === 'signed' && out.aftersign[2] === 'notice', 'signing after the withdrawal opens nothing: ' + JSON.stringify(out.aftersign));

    const y = [await mk('five1'), await mk('five2')];
    // rb-ann has shared already in this run: her earlier ones are moved to another name so exactly four stand
    await psql(`alter table public.appraisal_events disable trigger all; update public.appraisal_events set actor = 'rb-before@example.com' where actor = 'rb-ann@example.com' and kind = 'shared'; alter table public.appraisal_events enable trigger all;`);
    for (const n of [1, 2, 3, 4]) { const r = await psql(`${ANN} ${share(y[n % 2].snap, 'Day Rbday', `rb-day${n}@example.com`)}`); if (r.c) throw new Error('five: ' + r.e); }
    [a, b] = await both(`${ANN} ${share(y[0].snap, 'Day Rbday', 'rb-day5@example.com')}`, `${ANN} ${share(y[1].snap, 'Day Rbday', 'rb-day6@example.com')}`);
    out.five = [a.c, b.c, b.e.split('\n')[0]]; ok(a.c === 0 && b.c !== 0 && /5 people in a day/.test(b.e), 'the day\'s limit holds over two appraisals at once: ' + JSON.stringify(out.five));
    { const z = [await mk('crossed1'), await mk('crossed2')]; await psql(`alter table public.appraisal_events disable trigger all; update public.appraisal_events set actor = 'rb-before@example.com' where kind = 'shared'; alter table public.appraisal_events enable trigger all;`);
      const rs = await Promise.all([[ANN, 0, 1], [BOB, 1, 2], [ANN, 1, 3], [BOB, 0, 4], [ANN, 0, 5], [BOB, 1, 6]].map(([w, i, n]) => psql(`${w} ${share(z[i].snap, 'Cross Rbcross', `rb-cross${n}@example.com`)}`)));
      out.crossed = rs.map(r => r.c); ok(rs.every(r => r.c === 0 && !/deadlock/i.test(r.e)), 'shares crossing over: ' + JSON.stringify(rs.map(r => r.e.split('\n')[0]))); }
  } catch (e) { errs.push('crashed: ' + e.message); }
  finally { try { execFileSync('dropdb', [DB]); } catch (e) { errs.push('scratch database not dropped'); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(errs.length ? 1 : 0);
})();
