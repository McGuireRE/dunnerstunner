// Builds the rollback test for migration 078 (the sale texts' own sign-up). Run:
//   node onboarding/tests/text-signup-rollback.js > onboarding/tests/text-signup-practice.sql
// and execute the output on the local stand-in (tests/sales-texts-standin.sql's chain, then 071, 072, 076 and 077) or, once Tim says
// "ready", as the practice run on live. It raises at the end, so nothing is kept.
// For the local stand-in only, the older jobs' own whole rollback tests with 078 on top, so every rule they settled is proven to hold:
//   node onboarding/tests/text-signup-rollback.js --all-of-071 > <file>.sql   (before 071: 071, 076, 077 and 078 inside the block)
//   node onboarding/tests/text-signup-rollback.js --all-of-077 > <file>.sql   (before 077: 077 and 078 inside the block)
//   node onboarding/tests/text-signup-rollback.js --since-068 [--without-078] > <file>.sql   (before 068, with tests/sales-texts-standin.sql
//   run; --since-069 the same, before 069)   068's or 069's own test with every later migration of the report inside the block. The later
//   jobs changed some of what they expected, so the proof is that the output with 078 is the same, line for line, as without it.
// Only words 078 changes are swapped. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const mig = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', n + '.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '').replace(/^select cron\./gm, 'perform cron.');
const read = f => fs.readFileSync(path.join(__dirname, f), 'utf8');
const m = mig('078_text_signup');
for (const tag of ['$mig$', '$t$']) if (m.includes(tag)) throw new Error('tag clash ' + tag);
// the md5 of each changed function's body as it was on live on 23 December 2026 (read there, and the same on the stand-in)
const MD5S = "('agent_report_relab_tick', '4c27699405eb9ad62f502b4b977d5bc6'), ('agent_report_signups', 'b5e82f8182777729d1537dcefff73369'), ('agent_report_waiting', 'e7e5855b9da9f7f0fbf95eb523ee03c2'), ('report_public_more', '5a5ff07467c44419ed29a7a86c0ff499'), ('report_public_open', '7db4a233f5b64a54046b9a76978e2a31'), ('report_public_report', '8b5e4f57974349155b1be4d80f353b4f'), ('report_public_signup', 'e8813d29417a4753c65edf8314cf75dd'), ('report_public_texts', 'ac9e33f5791cbb33cde864f6cde22520'), ('report_signup_join', 'b04893b52a24cbc3711f909ac65a987e'), ('report_text_cap', 'aba73b9cd77621e85a5f7b41379c93f9'), ('report_text_proven', 'd161ef0c634bf3f1046065c7e8d7ac12'), ('report_texts_run', '54cacdd1fa43d59193166f239b5a1168'), ('text_log_result', '60a94402b7f34486ac65d4ae274c49cb'), ('report_by_token', 'af440257d9b8596aadd9f98cbb436dcc'), ('report_public_photos', 'b2424257c657cc832a3d3f307c00a68e'), ('report_public_text_open', 'ea174720c67f3dea202c2a131d1f8240'), ('report_text_sales', '9016764fdf867f5262bc60b02b719e2a'), ('report_texts_ask', 'c8a927a3634399e5c09560d7e8e9185c'), ('report_text_link', '9df2cd1feed3cedeb671a1fc623f29ea')";
// the functions 078 adds or changes, which the older tests' "no other function changed" must leave out
const NEW = ['report_public_text_signup', 'report_texts_tell', 'report_signup_guard', 'report_names_check', 'report_tag_clean', 'report_text_pick', 'report_texts_limit', 'report_texts_used', 'report_texts_mark',
  'report_text_already', 'report_text_first', 'report_text_first_ok', 'report_call_open', 'report_signup_reach', 'report_public_text_email', 'report_email_proven', 'report_text_checked', 'report_signup_wall', 'report_signup_email', 'report_email_token',
  'report_texts_shown', 'report_texts_page', 'report_email_ok', 'report_texts_refused', 'report_text_page_stopped', 'report_text_stop_mark', 'report_text_last_stop', 'report_public_report_kept', 'agent_report_text_start'];
const CHANGED = ['report_signup_join', 'report_public_more', 'report_public_open', 'report_text_cap', 'report_text_proven', 'text_log_result', 'agent_report_relab_tick', 'agent_report_waiting', 'report_public_signup', 'report_public_report',
  'report_by_token', 'report_public_photos', 'report_public_text_open', 'report_text_sales', 'report_texts_ask', 'report_text_link'];
const quoted = a => a.map(x => `'${x}'`).join(', ');
// the words 078 changed in the day's text and on the card, in the older tests' own checks (never inside 077's migration, which stays as it was)
const m77 = mig('077_texts_suburbs');
const words = t => t.split(m77).map(part => part.split('See the price in your sales report: ').join('See the home and its price: ').split('See the prices in your sales report: ').join('See the first one and its price: ')
  .split("with a link to see it in your report.'").join("with a link to see the home and its price.'")
  // a text's link opens on portal now (never inside 071's own function, which says packages until 078 has run)
  .split("  select 'https://packages.dunnerstunner.co.nz/sales-report/?s=' || p_code").map(x => x.split('https://packages.dunnerstunner.co.nz/sales-report/?s=').join('https://portal.dunnerstunner.co.nz/sales-report/?s=')).join("  select 'https://packages.dunnerstunner.co.nz/sales-report/?s=' || p_code")).join(m77);
if (process.argv.includes('--all-of-071')) {
  let t = execFileSync('node', [path.join(__dirname, 'texts-suburbs-rollback.js'), '--all-of-071'], { encoding: 'utf8', maxBuffer: 1 << 26 });
  const swap = (a, b, n = 1) => { const c = t.split(a).length - 1; if (c !== n) throw new Error(c + ' of: ' + a); t = t.split(a).join(b); };
  t = words(t); swap(m77 + ';', m77 + ';\n' + m + ';');
  // the day's limit is 200 now, not 50
  swap('greatest(0, 50 - (select count(*)', 'greatest(0, 200 - (select count(*)');
  swap("the site''s 50 a day", "the site''s 200 a day");
  swap("p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups', ", `p.proname not in (${quoted(NEW.concat(CHANGED))}, 'report_public_signup', 'report_public_report', 'agent_report_signups', `, 2);
  // 078's own two checks on the sign-ups' table and its way_in column
  t = t.replace("select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.report_signups q;", "select md5(coalesce(string_agg((to_jsonb(q) - array['way_in', 'email_ask', 'email_token_hash', 'email_asked_at', 'email_proven_at'])::text, '|' order by q.id), '')) into v_x from public.report_signups q;");
  process.stdout.write(t);
} else if (process.argv.includes('--all-of-077')) {
  let t = execFileSync('node', [path.join(__dirname, 'texts-suburbs-rollback.js')], { encoding: 'utf8', maxBuffer: 1 << 26 });
  const swap = (a, b, n = 1) => { const c = t.split(a).length - 1; if (c !== n) throw new Error(c + ' of: ' + a); t = t.split(a).join(b); };
  t = words(t); swap(m77 + ';', m77 + ';\n' + m + ';');
  swap("p.proname <> all(six || 'report_text_sold'::text)", `p.proname <> all(six || 'report_text_sold'::text || array[${quoted(CHANGED)}])`);
  swap('p.proname <> all(six || fresh)', `p.proname <> all(six || fresh || array[${quoted(NEW.concat(CHANGED))}])`);
  process.stdout.write(t);
} else if (process.argv.includes('--since-068') || process.argv.includes('--since-069')) {
  const first = process.argv.includes('--since-068');
  const all = ['068_sales_report', '069_report_follow_up', '071_sales_texts', '076_settings_where', '077_texts_suburbs', '078_text_signup'].slice(first ? 0 : 1, process.argv.includes('--without-078') ? -1 : undefined);
  process.stdout.write(read(first ? 'sales-report-rollback.sql' : 'report-follow-up-rollback.sql').replace('$mig$__MIGRATION__$mig$', () => all.map(mig).join(';\n')));
} else {
  process.stdout.write(read('text-signup-rollback.sql').replace('__MD5S__', () => MD5S).replace('$mig$__MIGRATION__$mig$', () => m));
}
