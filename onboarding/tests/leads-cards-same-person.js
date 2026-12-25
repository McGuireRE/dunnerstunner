// 099 (Leads and People as picture tiles) on top of 083 ("Same person" never loses a no), on a LOCAL PostgreSQL stand-in only (never the live
// project). 099 replaces the function 083 changed, so 083's own tests are run again, their files untouched, with what goes on after 083 put on
// straight after it, in the order it goes on live: 095, 096, 097, 082 (photos), 098 (Your campaign), 081_directory
// (Lawyers and Agents), then 099.
//   order     without 083, and again with 083 but without 097, 099 stops by itself, in words, and nothing of it is there.
//   alone     083's rollback test and its kept practice run, as they are.
//   on top    the same rollback test with all of them on straight after 083. Only the checks that say 083 is ALL that was applied may differ (EXPECT).
//   099       099's own rollback test and its kept practice run (which must be the one built from it now), over 083 to 081_directory.
//   race      083's race test with all of them on top. Every case must read as it does without 099, but for one, "tap": something holds an address of the
//             kept person and then wants the person. By itself 083 finds the address held only at the end, with the person already taken, so it
//             says "Busy, try again" and the next tap lands; with 099 nothing is held while it tries, so the first tap waits its turn and lands,
//             with the no. Its controls take 083's own locks out to show what goes wrong without them; with 099 the rows are held already, so
//             those that turn on a lock see nothing go wrong (QUIET). So they are run again with 099's take left out of the controls too, and
//             then every one must see what it saw before 099.
// Scratch databases only (copies of SR_TEMPLATE, default lc_pre: everything that goes on before 083, made by tests/leads-cards-build.sh), dropped at the end.
// Run (about a minute and a half): TZ=Pacific/Auckland node onboarding/tests/leads-cards-same-person.js   (SR_PREFIX goes in front of the databases'
// names; SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js). Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawnSync } = require('child_process'), fs = require('fs'), path = require('path'), os = require('os');
const T = process.env.SR_TEMPLATE || (process.env.SR_PREFIX || '') + 'lc_pre', PRE = process.env.SR_PREFIX || '', DB = PRE + 'lcsp_' + process.pid, cmd = (v, d) => (process.env[v] || d).split(' ');
const run = (c, more, input, env) => { const r = spawnSync(c[0], c.slice(1).concat(more), { cwd: '/tmp', input, encoding: 'utf8', maxBuffer: 1 << 28, env: Object.assign({}, process.env, env) }); return { c: r.status, o: String(r.stdout || '').trim(), e: String(r.stderr || '').trim() }; };
const P = cmd('SR_PSQL', 'sudo -u postgres psql'), psql = (db, sql) => run(P, ['-d', db, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], sql);
const make = db => { const r = run(cmd('SR_CREATEDB', 'sudo -u postgres createdb'), ['-T', T, db]); if (r.c) throw new Error(r.e); }, drop = db => run(cmd('SR_DROPDB', 'sudo -u postgres dropdb'), ['--if-exists', db]);
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const here = f => path.join(__dirname, f), mig = f => fs.readFileSync(here('../migrations/' + f), 'utf8'), M83 = '083_same_person_no.sql', m83 = mig(M83), m99 = mig('099_leads_cards.sql');
const between = ['095', '096', '097', '082_photos', '098', '081_directory'].map(n => { const f = fs.readdirSync(here('../migrations')).filter(x => x.startsWith(n)); if (f.length !== 1) throw new Error(`${f.length} migrations start with ${n}`); return mig(f[0]); }).join('\n');
const build = f => { const r = run([process.execPath], [f]); if (r.c) throw new Error(r.e); return r.o; };
// what 083's rollback test says: how many wrong, and which
const read = r => { const m = /ROLLBACK (\d+) checks as expected, (\d+) wrong\./.exec(r.e); return m ? { good: +m[1], wrong: +m[2], which: r.e.split('; ').filter(x => / IS WRONG| WAS ALLOWED| FAILED IN OTHER WORDS/.test(x)).map(x => x.replace(/^[\s\S]* wrong\. /, '').trim()) } : { good: 0, wrong: -1, which: [r.e.slice(0, 400)] }; };
// 099 adds columns and functions, and its two lines in the join: the only checks of 083's test that may read differently (the first of them
// only where there are people already: the stand-in has none)
const EXPECT = ['NOTHING STORED CHANGED IS WRONG', 'NO OTHER FUNCTION, NO TRIGGER AND NO POLICY CHANGED IS WRONG', 'THE JOIN IS AS IT WAS, BUT FOR LINES MARKED 083 IS WRONG'];
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'lcsp-')); fs.mkdirSync(path.join(dir, 'tests')); fs.mkdirSync(path.join(dir, 'migrations'));
try {
  make(DB);
  const no = psql(DB, m99); out.order = (/STOPPED: [^\n]*/.exec(no.e) || [no.e])[0]; ok(no.c && /STOPPED: 099 goes on after 083.*Put 083 on first/.test(no.e) && psql(DB, `select to_regprocedure('public.crm_sources()') is null`).o === 't', 'order: 099 without 083: ' + no.e.slice(0, 200));
  const D2 = DB + '_97'; try { make(D2); const p = psql(D2, m83), n97 = psql(D2, m99); out.order97 = (/STOPPED: [^\n]*/.exec(n97.e) || [n97.e])[0]; ok(!p.c && n97.c && /STOPPED: 099 goes on after 097/.test(n97.e) && psql(D2, `select to_regprocedure('public.crm_sources()') is null`).o === 't', 'order: 099 without 097: ' + p.e.slice(0, 200) + n97.e.slice(0, 200)); } finally { drop(D2); }
  for (const [n, sql] of [['rollback', build(here('same-person-no-rollback.js'))], ['practice', fs.readFileSync(here('same-person-no-practice.sql'), 'utf8')]]) { const x = read(psql(DB, sql)); out['083 alone, ' + n] = `${x.good} right, ${x.wrong} wrong`; ok(x.wrong === 0, `083 alone, ${n}: ${x.which.join('; ')}`); }
  // 083's test files as they are, beside a migration that is 083, what goes on between, and then 099. 083's test leaves whole-line comments
  // out, and 099 checks the text 097 left, comments and all, so the rest goes in afterwards, whole
  const REST = "select 'the rest goes here';";
  for (const f of ['same-person-no-rollback.js', 'same-person-no-rollback.sql']) fs.copyFileSync(here(f), path.join(dir, 'tests', f)); fs.writeFileSync(path.join(dir, 'migrations', M83), m83 + `\n${REST}\n`);
  const x = read(psql(DB, build(path.join(dir, 'tests', 'same-person-no-rollback.js')).split(REST).join(between + '\n' + m99))); out['083 with the rest on top'] = `${x.good} right, ${x.wrong} wrong, as expected: ${x.which.filter(w => EXPECT.includes(w)).length}`; out.differs = x.which; ok(x.good > 70 && x.wrong === x.which.length && EXPECT.slice(1).every(w => x.which.includes(w)) && x.which.every(w => EXPECT.includes(w)), '083 with the rest on top: ' + JSON.stringify(x));
  const r83 = psql(DB, m83 + '\n' + between); ok(!r83.c, '083 to 081_directory did not apply: ' + r83.e);
  const fresh = build(here('leads-cards-rollback.js')), kept = fs.readFileSync(here('leads-cards-practice.sql'), 'utf8').trim(); ok(fresh === kept, 'leads-cards-practice.sql is not the one built from 099 now: build it again');
  for (const [n, sql] of [['rollback', fresh], ['practice', kept]]) { const r = psql(DB, sql), said = (/ROLLBACK [^\n]*/.exec(r.e) || [r.e.slice(0, 300)])[0]; out['099, ' + n] = said; ok(/ROLLBACK all checks passed/.test(r.e), `099, ${n}: ${r.e.slice(0, 600)}`); }
  fs.writeFileSync(path.join(dir, 'migrations', M83), [m83, between, m99].join('\n'));
  // the race: only the scratch database's name is changed in the copy; and, the second time, what a control leaves out
  const src = fs.readFileSync(here('same-person-no-race.js'), 'utf8'), name = "DB = 'spnorace_' + process.pid", at = "for (const [from, to] of edits) {"; if (src.split(name).length !== 2 || src.split(at).length !== 2) throw new Error("083's race test is not as this reads it");
  const race = (label, js) => { const f = path.join(dir, 'tests', 'same-person-no-race.js'); fs.writeFileSync(f, js.replace(name, `DB = ${JSON.stringify(PRE + 'spnorace_')} + process.pid`)); const r = run([process.execPath], [f], undefined, { SR_TEMPLATE: T }); let j; try { j = JSON.parse(r.o); } catch (_) { j = { cases: [], controls: [], errs: [(r.o + r.e).slice(0, 600)] }; } const quiet = j.errs.filter(e => /^control /.test(e)), other = j.errs.filter(e => !/^control /.test(e)); out[label] = `${j.cases.length} cases, ${j.controls.length} controls, ${quiet.length} of the controls quiet`; return { j, quiet, other }; };
  // "tap" with 099: the other tap saved, the join answered with the no and no "Busy", at the first go
  const tap = e => { if (!/^tap: /.test(e)) return false; const t = JSON.parse(e.slice(5)); return t.other.c === 0 && !t.other.e && t.mine.c === 0 && t.mine.o === 'true' && !t.mine.e && t.after[0] === 'true|opted_out|true|false'; };
  const QUIET = ['control tap', 'control late', 'control question', 'control mutual, crossed', 'control pair', 'control pair, a save'];
  const a = race('race', src), q = a.quiet.map(e => e.split(': ')[0]); out.quiet = q; ok(a.other.length === 1 && tap(a.other[0]) && a.j.cases.length === 13 && a.j.controls.length === 9 && q.join('|') === QUIET.join('|'), 'race: ' + a.j.errs.join(' | '));
  out.tap = a.other.some(tap) ? 'lands at the first go, not "Busy"' : 'not as expected';
  const b = race('race, the controls without 099\'s take too', src.replace(at, () => `if (/_ctl$/.test(name)) def = def.split('perform public.person_join_take(p_link);').join('null;'); ` + at)); ok(b.j.errs.length === 1 && tap(b.j.errs[0]) && b.j.cases.length === 13 && b.j.controls.length === 9, 'race, the controls without 099\'s take too: ' + b.j.errs.join(' | '));
} catch (e) { errs.push(String(e.stack || e)); } finally { drop(DB); fs.rmSync(dir, { recursive: true, force: true }); }
console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
