// Builds the rollback test for migration 077 (sale alert texts: a confirmation first, no price, several suburbs). Run:
//   node onboarding/tests/texts-suburbs-rollback.js > onboarding/tests/texts-suburbs-practice.sql
// and execute the output on the local stand-in (tests/sales-texts-standin.sql's chain, then 071 and 076) or, once Tim says "ready", as
// the practice run on live. It raises at the end, so nothing is kept.
//   node onboarding/tests/texts-suburbs-rollback.js --all-of-071 > <file>.sql
// is for the local stand-in only, before 071: 071's own whole rollback test with 076 and 077 applied after 071 inside the block, and
// only the words 077 changes swapped, so every rule 071 settled is proven to hold still. (Named .js, not .test.js, so run-all.js
// doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', n + '.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '').replace(/^select cron\./gm, 'perform cron.');
const read = f => fs.readFileSync(path.join(__dirname, f), 'utf8');
if (!process.argv.includes('--all-of-071')) {
  const m = mig('077_texts_suburbs');
  for (const tag of ['$mig$', '$t$']) if (m.includes(tag)) throw new Error('tag clash ' + tag);
  // the md5 of each function's body as 071 left it, worked out from 071 itself
  const src = read('../migrations/071_sales_texts.sql'), md5 = s => require('crypto').createHash('md5').update(s).digest('hex');
  const body = n => { const all = [...src.matchAll(new RegExp('^create (?:or replace )?function public\\.' + n + '\\([\\s\\S]*?\\$\\$([\\s\\S]*?)\\$\\$;', 'gm'))]; if (all.length !== 1) throw new Error(n + ' found ' + all.length); return all[0][1]; };
  const md5s = ['agent_report_signups', 'report_public_text_open', 'report_public_texts', 'report_texts_ask', 'report_texts_run', 'report_texts_state', 'report_text_sold'].map(n => `('${n}', '${md5(body(n))}')`).join(', ');
  process.stdout.write(read('texts-suburbs-rollback.sql').replace('__MD5S__', () => md5s).replace('$mig$__MIGRATION__$mig$', () => m));
} else {
  let t = read('sales-texts-rollback.sql');
  const swap = (a, b, n = 1) => { const c = t.split(a).length - 1; if (c !== n) throw new Error(c + ' of: ' + a); t = t.split(a).join(b); };
  swap("'report_text_sold', 'report_text_queue'", "'report_text_sold', 'report_text_subs_all', 'report_text_hit', 'report_text_names', 'report_text_confirm', 'report_text_sales', 'agent_offer_settings', 'agent_offer_negotiation_setting', 'agent_offer_link_changes_default', 'report_text_queue'", t.split("'report_text_sold', 'report_text_queue'").length - 1);
  swap('public.report_text_sold(text, jsonb, text, boolean)', 'public.report_text_sales(text[], jsonb, text)');
  swap("public.report_text_sold('Rbvale', j, public.report_text_link('abcdefghijkl'), false)", "public.report_text_sales(array['Rbvale'], j, public.report_text_link('abcdefghijkl'))");
  swap("like '5 more sales in Rbvale: %' and v_body like '% and 3 more. Details: ", "like '5 homes just sold in Rbvale: %' and v_body like '% more. See the prices in your sales report: ");
  swap("public.report_text_sold('Rbvale', j, 'L', false) = '2 more sales in Rbvale: 4 Rbsample Lane $520,000; 8 Rbsample Road $645,000. Details: L ", "public.report_text_sales(array['Rbvale'], j, 'L') = '2 homes just sold in Rbvale: 4 Rbsample Lane; 8 Rbsample Road. See the prices in your sales report: L ");
  swap("public.report_text_sold('Rbvale', j - 0, 'L', false) = 'Just sold in Rbvale: 8 Rbsample Road, $645,000, 12 days on the market. Details: L ", "public.report_text_sales(array['Rbvale'], j - 0, 'L') = 'Just sold in Rbvale: 8 Rbsample Road. See the price in your sales report: L ");
  swap("public.report_text_sold('Rbvale', '[]', 'L', true) = 'No home has sold in Rbvale in the past year. We''ll text you when one does. Details: L ", "public.report_text_confirm(array['Rbvale'], 'L') = 'You''re signed up for home sale texts in Rbvale. Tap to confirm: L ");
  swap('about home sales in that suburb.', 'about home sales in the suburbs you choose.', t.split('about home sales in that suburb.').length - 1);
  swap("like 'Just sold in Rbvale: 21 Rbexample Street, $612,000, 24 days on the market. Details: ", "like 'You''re signed up for home sale texts in Rbvale. Tap to confirm: ");
  swap("->>'body' like 'Just sold in Rbvale:%'", "->>'body' like 'You''re signed up for home sale texts in Rbvale.%'");
  swap("like '2 more sales in Rbhill: 4 Rbsample Lane $640,000; 8 Rbsample Road $645,000. Details: %'", "like '2 homes just sold in Rbhill: 4 Rbsample Lane; 8 Rbsample Road. See the prices in your sales report: %'");
  swap("like 'Just sold in Rbvale: 9 Rbsample Road, $655,000, 9 days on the market. Details: %'", "like 'Just sold in Rbvale: 9 Rbsample Road. See the price in your sales report: %'");
  // two sign-ups with one number: the other's mark is no longer moved on by the first one's text (077 knows sale by sale what a number has had)
  swap("one daily text to that number, the other''s mark moved on: '", "one daily text to that number, the other''s mark left: '");
  swap("where mobile_e164 = '+642999999703' and pending_to is null and seen_to > now() - interval '2 hours') = 1)", "where mobile_e164 = '+642999999703' and pending_to is null and seen_to > now() - interval '2 hours') = 0)");
  swap("then both requests with that number moved on: ' || ((select count(*) from public.report_texts where mobile_e164 = '+642999999703' and pending_to is null and seen_to > now() - interval '2 hours') = 2)", "then only the texted one moved on: ' || ((select count(*) from public.report_texts where mobile_e164 = '+642999999703' and pending_to is null and seen_to > now() - interval '2 hours') = 1)");
  // 071's block sends the same sales again after it winds a mark back; 077 never would, so what that number has had is forgotten first
  swap("  j := public.report_texts_replies_state('clean');\n  j2 := public.report_texts_run();\n  out := out || 'a read that comes back clean", "  j := public.report_texts_replies_state('clean');\n  update public.text_log set sale_ids = null where to_norm = '+642999999701';\n  j2 := public.report_texts_run();\n  out := out || 'a read that comes back clean");
  // the one request the block writes itself, not through the card: 077 keeps the list beside the suburb
  swap("->>'body' like '2 more sales in Rbhill%'", "->>'body' like '2 homes just sold in Rbhill%'", 2);
  swap("p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups');", "p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups', 'agent_offer_settings', 'agent_offer_negotiation_setting', 'agent_offer_link_changes_default');");
  t = t.replace(/insert into public\.report_texts \(signup_id, suburb, ([^)]*)\)(\s*)(values \(|select )([^,]+), ('Rbvale'|suburb),/g, (m, c, sp, v, id, sub) => `insert into public.report_texts (signup_id, suburb, suburbs, ${c})${sp}${v}${id}, ${sub}, array[${sub}],`);
  process.stdout.write(t.replace('$mig$__MIGRATION__$mig$', () => [mig('071_sales_texts'), mig('076_settings_where'), mig('077_texts_suburbs')].join(';\n')));
}
