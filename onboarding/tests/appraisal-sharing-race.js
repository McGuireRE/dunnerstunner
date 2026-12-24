// Race test for migration 092 (sharing and withdrawing a sent appraisal), on a LOCAL PostgreSQL stand-in only, never the live project.
//   twice      two owners share with the same person at the same moment: one share, the other is told they can already open it.
//   withdraw   Tim withdraws while a share is being made: whichever comes first, the person has nothing to open and is told, or never got one.
//   update     an updated version is being sent while Tim withdraws in another tab: the withdrawal says there is a newer version, or the
//              newer version is sent after it; never a version closed without Tim having seen it.
//   busy       Tim's own tap holds the person in People: the share goes at once without waiting for him, and is filed afterwards.
//   untouched  while a share is being made, Tim's tap on the seller's own record never waits.
// Run: PGHOST=... PGPORT=... PGUSER=... TZ=Pacific/Auckland node onboarding/tests/appraisal-sharing-race.js
// SH_TEMPLATE (default sh_base) is a database made by tests/appraisal-sharing-chain.sh, without 092.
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
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '092_appraisal_sharing.sql'), 'utf8')); if (m.c) throw new Error(m.e);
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
  } catch (e) { errs.push('crashed: ' + e.message); }
  finally { try { execFileSync('dropdb', [DB]); } catch (e) { errs.push('scratch database not dropped'); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(errs.length ? 1 : 0);
})();
