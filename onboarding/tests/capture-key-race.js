// Race test for migration 060 (the capture key), on a LOCAL PostgreSQL stand-in only (never the live project): sends arriving at the
// same moment on separate connections. Makes a scratch database from a template that already has 059 applied (the leads stand-in chain),
// applies 060 to it, then:
//   1. two sends of one key at once: the second waits for the first and gets the same lead back (already_saved); one lead;
//   2. the backstop: a lead holding the key is being written by another connection (uncommitted) while a send with that key starts; the
//      send makes its place and person, meets the key on writing it, undoes everything it made and returns the other lead.
// The scratch database is dropped afterwards. Run: RACE_TEMPLATE=<template> PGHOST=... PGPORT=... PGUSER=postgres node onboarding/tests/capture-key-race.js
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.RACE_TEMPLATE || 'leads059', DB = 'ckrace_' + process.pid;
const psql = (sql) => new Promise((res) => { const p = spawn('psql', ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-']); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}; const ok = (c, m) => { if (!c) errs.push(m); };
const AS = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'role', 'authenticated')::text, false);`;
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  execFileSync('createdb', ['-T', T, DB]);
  try {
    const mig = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '060_capture_key.sql'), 'utf8'));
    if (mig.c) throw new Error('060 did not apply: ' + mig.e);
    // 1. the same key twice at once
    const k1 = 'race-key-00000001';
    const A = psql(`${AS} begin; select public.agent_lead_create('{"kind":"seller","address":"1 Race Road, Kenmure, Dunedin","name":"Owner Race","client_key":"${k1}"}')->>'id'; select pg_sleep(1.5); commit;`);
    await sleep(400);
    const B = psql(`${AS} select public.agent_lead_create('{"kind":"seller","address":"1 Race Road, Kenmure, Dunedin","name":"Owner Race","client_key":"${k1}"}')::text;`);
    const [a, b] = await Promise.all([A, B]);
    const aId = (a.o.split('\n').find(l => /^[0-9a-f-]{36}$/.test(l)) || ''), bj = JSON.parse((b.o.split('\n').filter(l => l.startsWith('{')).pop() || 'null'));
    const n1 = await psql(`select count(*) || '|' || (select count(*) from public.properties where address = '1 Race Road, Kenmure, Dunedin') || '|' || (select count(*) from public.crm_contacts where display_name = 'Owner Race') from public.leads where client_key = '${k1}';`);
    out.same = { a: aId, b: bj, counts: n1.o };
    ok(!a.c && !b.c && bj && bj.id === aId && bj.already_saved === true && n1.o === '1|1|1', '1: two sends of one key at once are one lead: ' + JSON.stringify(out.same) + a.e + b.e);
    // 2. the backstop: the key taken by a write the lock never saw
    const k2 = 'race-key-00000002';
    const C = psql(`begin; insert into public.leads (kind, place, client_key) values ('buyer', 'Held elsewhere', '${k2}') returning id; select pg_sleep(1.5); commit;`);
    await sleep(400);
    const D = psql(`${AS} select public.agent_lead_create('{"kind":"seller","address":"2 Backstop Road, Kenmure, Dunedin","name":"Owner Backstop","phone":"021 555 0177","client_key":"${k2}"}')::text;`);
    const [c, d] = await Promise.all([C, D]);
    const cId = (c.o.split('\n').find(l => /^[0-9a-f-]{36}$/.test(l)) || ''), dj = JSON.parse((d.o.split('\n').filter(l => l.startsWith('{')).pop() || 'null'));
    const n2 = await psql(`select (select count(*) from public.leads where client_key = '${k2}') || '|' || (select count(*) from public.properties where address = '2 Backstop Road, Kenmure, Dunedin') || '|' || (select count(*) from public.crm_contacts where display_name = 'Owner Backstop') || '|' || (select count(*) from public.crm_contact_methods where value like '%0177%');`);
    out.backstop = { held: cId, send: dj, counts: n2.o };
    ok(!c.c && !d.c && dj && dj.id === cId && dj.already_saved === true && n2.o === '1|0|0|0', '2: the backstop returned the other lead and undid what it made: ' + JSON.stringify(out.backstop) + c.e + d.e);
  } catch (e) { errs.push(e.message); }
  finally { try { execFileSync('dropdb', [DB]); } catch (_) { } }
  console.log(JSON.stringify({ out, errs }, null, 1));
  process.exit(errs.length ? 1 : 0);
})();
