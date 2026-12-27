// The older jobs' own checks with migration 110 on top (local stand-in only, never live). Run:
//   node onboarding/tests/report-ways-in-older.js [template database, default lv_tpl]
// The template holds the live functions before 110. Each older rollback test's behaviour part (its own migration and "what it changes" part are left
// out: they are on the template already) runs on a copy without 110 and on a copy with it, and the two reports must read the same, line by line.
//   068 and 069: sign-ups as they were made before 110 (live's own report_public_signup is put back on the copy for making them), so what is
//   proven is that a sign-up from before 110 keeps every rule: its link, matching, trail, Relab, cleanup.
//   078 and 079: 110 whole. What 110 changes on purpose is swapped in the check itself (SWAPS), and no other line may differ.
//   And the undo note at the top of 110, statement by statement: rows made with 110, then live's functions (all but report_text_page_stopped, which stays as 110 has it) put back over it (UNDO).
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const TPL = process.argv[2] || 'lv_tpl', DB = 'rwo_110', OLD = 'rwo_110_old', PLAIN = 'rwo_plain', UNDO = 'rwo_undo';
const psql = (db, sql, more) => execFileSync('sudo', ['-u', 'postgres', 'psql', '-X', '-q', '-d', db].concat(more || []), { input: sql, encoding: 'utf8', maxBuffer: 1 << 26, stdio: ['pipe', 'pipe', 'pipe'] });
const report = (db, sql) => { try { psql(db, sql, ['-1', '-v', 'ON_ERROR_STOP=1']); return ['kept: it should have raised']; } catch (e) { return String(e.stderr).split(/^CONTEXT:/m)[0].split(/; |;?\n/).map(x => x.trim()).filter(Boolean); } };
const cut = (name, mark) => { const s = fs.readFileSync(path.join(__dirname, name + '-rollback.sql'), 'utf8'), a = s.indexOf('\nbegin\n') + 7, b = s.indexOf(mark); if (a < 7 || b < a) throw new Error(name + ': no ' + mark);
  return s.slice(0, a) + (s.includes('guard_before := ') ? "  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));\n" : '') + s.slice(b).replace(/out := out \|\|/g, "out := coalesce(out, 'A LINE WAS NULL; ') ||"); };
const RIGHT = "'rb-su-right@example.com'", TAKEN = "'rb-su-taken@example.com'";
const LETGO = 'update public.report_signups set email_ask = null, email_token_hash = null, email_asked_at = null, instant_at = null where id = s.id;';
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
  ["array['contact', 'email', 'first_name', 'id', 'ok', 'send', 'token']", "array['contact', 'email', 'first_name', 'id', 'now', 'ok', 'phone', 'send', 'token']"],
  // the fourth email in a day: still nothing sent, and the report opens on what was typed
  ["not j ? 'token' and (select email_ask is null from public.report_signups where id = s.id)", `j->>'now' = 'true' and (select email_ask = ${TAKEN} and email_proven_at is null and email is null from public.report_signups where id = s.id)`],
  // once the report has opened its email stands: another is the form's (which these older checks don't have), so the first one is let go by hand
  ["j2 := public.report_public_text_email(tk, 'rb-su-net-40', ' RB-su-Right@Example.com ');", `ok := public.report_public_text_email(tk, 'rb-su-net-40', ${RIGHT})->>'reason' = 'other_email'; ${LETGO} j2 := public.report_public_text_email(tk, 'rb-su-net-40', ' RB-su-Right@Example.com ');`],
  ["|| (j->>'send' = 'true' and j2->>'email' = 'rb-su-right@example.com'", "|| (ok and j->>'send' = 'true' and j2->>'email' = 'rb-su-right@example.com'"],
  ["tk3 := public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-late@example.com')->>'token';", `${LETGO} tk3 := public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-late@example.com')->>'token';`],
  // the phone that typed an email is never told it has been confirmed elsewhere: any other is refused as it always is
  ["public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-x@example.com') = '{\"ok\": true, \"open\": true, \"send\": false}'::jsonb", "public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-x@example.com')->>'reason' = 'other_email'"],
  // two names have given that email: its email greets neither
  ["and j->>'first_name' = 'Rbtest' and (j->>'id')::uuid = s.id)", "and j->'first_name' = 'null'::jsonb and (j->>'id')::uuid = s.id)"],
  // the emailed link is theirs to keep: the clean-up leaves it
  ["ok := public.report_public_report(tk3, 'rb-su-net-47')->>'reason' = 'closed'; perform public.report_signup_guard", "ok := true; perform public.report_signup_guard"],
  ["(ok and (select email_ask is null and email_token_hash is null and email_asked_at is null from", "(ok and (select email_ask = 'rb-su-late@example.com' and email_token_hash is not null and email_asked_at is not null from"],
] };
// 110's rows, then the functions from before it. Each line of ROWS_ and AFTER is one row of [what the note says, true or false]
const FNS = ['report_public_signup', 'report_signup_guard', 'report_signup_wall', 'report_signup_join', 'report_email_proven', 'report_public_report', 'report_public_report_kept', 'report_public_more', 'report_public_texts', 'report_texts_shown', 'report_texts_page', 'report_public_text_open', 'report_text_proven', 'report_public_text_email', 'report_public_mailed', 'agent_report_signups', 'agent_report_follow', 'agent_report_moves'];
const FORM = (l, em, net) => `public.report_public_signup(jsonb_build_object('first_name', 'Rwundo', 'last_name', '${l}', 'email', '${em}', 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), 'rw-undo-${net}', false, null)`;
const AS_TIM = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const ROWS_ = `update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rwvale', current_date - 9, 600000, 'other', '20 Rwexample Street', 12, now() - interval '2 days');
  delete from public.report_cache where id = 1; select public.report_cache_fresh();
  create table public.rw_undo (k text primary key, j jsonb);
  insert into public.rw_undo values ('late', ${FORM('Rwlate', 'rw-u1@example.com', 1)}); insert into public.rw_undo values ('late2', ${FORM('Rwlate', 'rw-u0@example.com', 0)}); insert into public.rw_undo values ('first', ${FORM('Rwfirst', 'rw-u2@example.com', 2)}); insert into public.rw_undo values ('repeat', ${FORM('Rwother', 'rw-u2@example.com', 3)}); insert into public.rw_undo values ('apart', ${FORM('Rwapart', 'rw-u3@example.com', 4)});
  update public.report_signups set created_at = now() - interval '31 days', email_asked_at = now() - interval '31 days', last_opened_at = now() where last_name = 'Rwlate';
  insert into public.rw_undo select 'text', public.report_public_texts(j->>'phone', 'rw-undo-3', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9780"}') from public.rw_undo where k = 'repeat';
  insert into public.rw_undo select 'text2', public.report_public_texts(j->>'phone', 'rw-undo-4', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9781"}') from public.rw_undo where k = 'apart';
  insert into public.rw_undo values ('moved', ${FORM('Rwmoved', 'rw-u4@example.com', 7)}); select public.report_public_texts(j->>'phone', 'rw-undo-7', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9782"}') is null from public.rw_undo where k = 'moved';
  update public.report_texts set status = 'checked', checked_at = now() where mobile_e164 = '+642999999782'; select public.report_public_texts(j->>'phone', 'rw-undo-7', p) is null from public.rw_undo, unnest(array['{"stop": true}', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9783"}']::jsonb[]) p where k = 'moved';
  select public.report_public_report(j->>'token', 'rw-undo-5') is null from public.rw_undo where k = 'apart'; select public.report_public_more(j->>'token', 'rw-undo-5', '{"timing": "year"}') is null from public.rw_undo where k = 'apart';`;
const code = k => `(select j->>'${k.split('.')[1]}' from public.rw_undo where k = '${k.split('.')[0]}')`, lead = `(select lead_id from public.report_signups where last_name = 'Rwfirst')`;
const BEFORE = [['with 110 a phone is not told what was given through the link', `public.report_public_report(${code('apart.phone')}, 'rw-undo-4')->'more'->'timing' = 'null'::jsonb`], ['with 110 the late link opens', `public.report_public_report(${code('late2.token')}, 'rw-undo-6')->>'ok' = 'true'`], ['with 110 Tim sees the texts of the other phone', `jsonb_array_length(public.agent_report_signups(${lead})) = 2`]];
const AFTER = [['an emailed link not opened within 30 days says closed', `public.report_public_report(${code('late.token')}, 'rw-undo-6')->>'reason' = 'closed'`],
  ['the phone whose email is not confirmed sees the public counts only', `public.report_public_report(${code('first.phone')}, 'rw-undo-2')->>'limited' = 'true'`],
  ['a link still within its 30 days opens', `public.report_public_report(${code('first.token')}, 'rw-undo-7')->>'ok' = 'true'`],
  ['then its phone has the whole report', `public.report_public_report(${code('first.phone')}, 'rw-undo-2')->>'limited' is null`],
  ['a phone whose link was opened elsewhere sees the whole of its sign-up, what was given through that link too', `public.report_public_report(${code('apart.phone')}, 'rw-undo-4')->'more'->>'timing' = 'year' and public.report_public_report(${code('apart.token')}, 'rw-undo-5')->>'ok' = 'true'`],
  ['a stop on a number changed since still holds', `public.report_text_page_stopped('+642999999782') and not exists (select 1 from public.report_texts where mobile_e164 = '+642999999782')`],
  ['the texts of another phone go on but leave the screen', `jsonb_array_length(public.agent_report_signups(${lead})) = 1 and (select count(*) = 1 from public.report_texts where mobile_e164 = '+642999999780' and status <> 'stopped')`]];
const errs = [], ran = [];
const drop = () => { for (const d of [DB, OLD, PLAIN, UNDO]) psql('postgres', `drop database if exists ${d};`); };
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
  // the undo note
  psql('postgres', `create database ${UNDO} template ${DB};`);
  const ask = sql => psql(UNDO, sql, ['-A', '-t', '-v', 'ON_ERROR_STOP=1']).trim().split('\n').pop();
  const note = list => list.forEach(([l, c]) => { const v = ask(`${AS_TIM} select coalesce(${c}, false);`); ran.push(`undo: ${l}: ${v}`); if (v !== 't') errs.push('undo: not so: ' + l); });
  psql(UNDO, ROWS_, ['-v', 'ON_ERROR_STOP=1']); note(BEFORE);
  for (const f of FNS) psql(UNDO, psql(TPL, `select pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = '${f}';`, ['-A', '-t']), ['-v', 'ON_ERROR_STOP=1']);
  const fresh = (l, n) => { try { return JSON.parse(ask(`select ${FORM(l, `rw-u${n}@example.com`, n)};`)).ok === true; } catch (e) { return String(e.stderr); } };
  const stops = fresh('Rwnew', 8); ran.push('undo: with the two checks left on, a new sign-up is stopped: ' + /report_signups_(instant|reach)_check/.test(stops)); if (!/report_signups_(instant|reach)_check/.test(stops)) errs.push('undo: a new sign-up was not stopped by the checks: ' + stops);
  note(AFTER);
  psql(UNDO, 'alter table public.report_signups drop constraint report_signups_instant_check, drop constraint report_signups_reach_check;', ['-v', 'ON_ERROR_STOP=1']);
  const goes = fresh('Rwnewb', 9); ran.push('undo: without them it goes through: ' + goes); if (goes !== true) errs.push('undo: a new sign-up still fails: ' + goes);
  note([['and its clean-up has emptied the email not confirmed in 30 days', `(select count(*) = 1 from public.report_signups where id = ${code('late.id')}::uuid and email_proven_at is null and email_ask is null and email_token_hash is null)`]]);
  let more; try { more = ask(`select public.report_public_more(${code('repeat.phone')}, 'rw-undo-3', '{"timing": "soon"}');`); } catch (e) { more = String(e.stderr).split('\n')[0]; }
  ran.push('undo: what another phone gives: ' + more.slice(0, 160)); if (/"ok": true/.test(more)) errs.push('undo: another phone was not refused: ' + more);
} catch (e) { errs.push('crashed: ' + String(e.stderr || e.stack).slice(0, 1500)); }
try { drop(); } catch (_) { }
console.log(JSON.stringify({ ran, errs }, null, 1));
