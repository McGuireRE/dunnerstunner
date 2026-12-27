// The older jobs' own checks with migration 110 on top (local stand-in only, never live). Run:
//   node onboarding/tests/report-ways-in-older.js [template database, default lv_tpl]
// The template holds the live functions before 110. Each older rollback test's behaviour part (its own migration and "what it changes" part are left
// out: they are on the template already) runs on a copy without 110 and on a copy with it, and the two reports must read the same, line by line.
//   068 and 069: sign-ups as they were made before 110 (live's own report_public_signup is put back on the copy for making them), so what is
//   proven is that a sign-up from before 110 keeps every rule: its link, matching, trail, Relab, cleanup.
//   078 and 079: 110 whole. What 110 changes on purpose is swapped in the check itself (SWAPS), and no other line may differ.
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const TPL = process.argv[2] || 'lv_tpl', DB = 'rwo_110', OLD = 'rwo_110_old', PLAIN = 'rwo_plain';
const psql = (db, sql, more) => execFileSync('sudo', ['-u', 'postgres', 'psql', '-X', '-q', '-d', db].concat(more || []), { input: sql, encoding: 'utf8', maxBuffer: 1 << 26, stdio: ['pipe', 'pipe', 'pipe'] });
const report = (db, sql) => { try { psql(db, sql, ['-1', '-v', 'ON_ERROR_STOP=1']); return ['kept: it should have raised']; } catch (e) { return String(e.stderr).split(/^CONTEXT:/m)[0].split(/; |;?\n/).map(x => x.trim()).filter(Boolean); } };
const cut = (name, mark) => { const s = fs.readFileSync(path.join(__dirname, name + '-rollback.sql'), 'utf8'), a = s.indexOf('\nbegin\n') + 7, b = s.indexOf(mark); if (a < 7 || b < a) throw new Error(name + ': no ' + mark);
  return s.slice(0, a) + (s.includes('guard_before := ') ? "  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));\n" : '') + s.slice(b).replace(/out := out \|\|/g, "out := coalesce(out, 'A LINE WAS NULL; ') ||"); };
const RIGHT = "'rb-su-right@example.com'", TAKEN = "'rb-su-taken@example.com'";
const SWAPS = { 'text-signup': [
  // the form's email is only typed until its link is opened
  ["(select way_in = 'report' and email is not null from public.report_signups where id = sid)", "(select way_in = 'report' and email is null and email_ask = 'rb-su-e@example.com' from public.report_signups where id = sid)"],
  // an email given on a text's pages opens the report on that phone at once
  ["and public.report_public_report(tk, 'rb-su-net-40')->>'limited' = 'true')", "and jsonb_typeof(public.report_public_report(tk, 'rb-su-net-40')->'rows') = 'array')"],
  // Tim sees the email as typed, never as theirs
  ["j->0->>'email_asked_at' is not null and j::text !~ 'rb-su-')", `j->0->>'email_asked_at' is not null and j->0->>'email_typed' = ${RIGHT} and ((j->0) - 'email_typed')::text !~ 'rb-su-')`],
  // the lead's words say the email was confirmed
  ["l.said like '%: Asked for the full report by email and opened it: rb-su-right@example.com.'", "l.said like '%: Confirmed their email: rb-su-right@example.com.'"],
  // the form with that email: a row for that phone only, pointing at theirs
  ["(j->>'id')::uuid = s.id and j->>'token' = tk3 and", "(select repeat_of = s.id and lead_id is null and contact_id is null from public.report_signups where id = (j->>'id')::uuid) and j->>'token' = tk3 and"],
  ["array['contact', 'email', 'first_name', 'id', 'ok', 'send', 'token']", "array['contact', 'email', 'first_name', 'id', 'now', 'ok', 'send', 'token']"],
  // the fourth email in a day: still nothing sent, and the report opens on what was typed
  ["not j ? 'token' and (select email_ask is null from public.report_signups where id = s.id)", `j->>'now' = 'true' and (select email_ask = ${TAKEN} and email_proven_at is null and email is null from public.report_signups where id = s.id)`],
  // the emailed link is theirs to keep: the clean-up leaves it
  ["ok := public.report_public_report(tk3, 'rb-su-net-47')->>'reason' = 'closed'; perform public.report_signup_guard", "ok := true; perform public.report_signup_guard"],
  ["(ok and (select email_ask is null and email_token_hash is null and email_asked_at is null from", "(ok and (select email_ask = 'rb-su-late@example.com' and email_token_hash is not null and email_asked_at is not null from"],
] };
const errs = [], ran = [];
const drop = () => { for (const d of [DB, OLD, PLAIN]) psql('postgres', `drop database if exists ${d};`); };
try {
  drop();
  for (const d of [DB, PLAIN]) psql('postgres', `create database ${d} template ${TPL};`);
  psql(DB, fs.readFileSync(path.join(__dirname, '..', 'migrations', '110_report_ways_in.sql'), 'utf8'), ['-1', '-v', 'ON_ERROR_STOP=1']);
  psql('postgres', `create database ${OLD} template ${DB};`);
  psql(OLD, psql(TPL, "select pg_get_functiondef('public.report_public_signup(jsonb,text,boolean,text)'::regprocedure);", ['-A', '-t']), ['-v', 'ON_ERROR_STOP=1']);
  for (const [name, mark, db, but] of [
    // two lines read 068's own source text: report_public_more has a second retry block (the repeats' note), the join one more nowait lock
    ['sales-report', '-- ── invented sales', OLD, [/^report_public_more: the sign-up, then Tim's rows all "nowait"/, /^the join takes Tim's rows "nowait" before changing any/]],
    ['report-follow-up', '-- ── 1. Waiting to open', OLD, []], ['text-signup', '-- ── room to work in', DB, []], ['address-questions', '-- ── room to work in', DB, []]]) {
    const sql = cut(name, mark); let sw = sql; for (const [a, b] of SWAPS[name] || []) { if (sw.split(a).length !== 2) throw new Error(name + ': ' + (sw.split(a).length - 1) + ' of ' + a); sw = sw.split(a).join(b); }
    const same = x => x.replace(/ \(\d+\.\d+s\)/, '').replace(/PROBLEMS: \d+/, 'PROBLEMS'), a = report(PLAIN, sql).map(same), z = report(db, sw).map(same);
    ran.push(`${name}: ${z.length} lines`);
    if (a.length < 20 || a.length !== z.length) errs.push(`${name}: ${a.length} lines before 110, ${z.length} with it: ${z.slice(0, 3).join(' | ').slice(0, 600)}`);
    else a.forEach((x, i) => { if (x !== z[i] && !but.some(r => r.test(x))) errs.push(`${name}: was "${x}", now "${z[i]}"`); });
  }
} catch (e) { errs.push('crashed: ' + String(e.stderr || e.stack).slice(0, 1500)); }
try { drop(); } catch (_) { }
console.log(JSON.stringify({ ran, errs }, null, 1));
