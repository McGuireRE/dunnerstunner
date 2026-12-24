// Builds the rollback test for migration 090 (honest wording for sale texts). Run:
//   node onboarding/tests/sale-wording-rollback.js > onboarding/tests/sale-wording-practice.sql
// and execute the output on the local stand-in with 079 on it (tests/sales-texts-standin.sql's chain, then 071, 072, 076, 077, 078 and 079) or,
// once Tim says "ready", as the practice run on live. It raises at the end, so nothing is kept.
// For the local stand-in only, the older jobs' own whole rollback tests with 090 on top, so every rule they settled is proven to hold:
//   node onboarding/tests/sale-wording-rollback.js --all-of-071 > <file>.sql   (before 071: 071, 076, 077, 078, 079 and 090 inside the block)
//   node onboarding/tests/sale-wording-rollback.js --all-of-077 > <file>.sql   (before 077: 077, 078, 079 and 090 inside the block)
//   node onboarding/tests/sale-wording-rollback.js --all-of-078 > <file>.sql   (before 078: 078, 079 and 090 inside the block)
//   node onboarding/tests/sale-wording-rollback.js --all-of-079 > <file>.sql   (before 079: 079 and 090 inside the block)
// Only 090 is put in, and the words it changes are swapped in those tests' own checks (never inside a migration). The two functions it
// changes are on 071's, 077's and 078's own lists already. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const mig = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', n + '.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
const m = mig('090_sale_wording');
for (const tag of ['$mig$', '$t$']) if (m.includes(tag)) throw new Error('tag clash ' + tag);
// the md5 of each changed function's body in 078_text_signup.sql (read on the stand-in with 078 and 079 applied; the block stops at once if live's differ)
const MD5S = "('report_text_sales', '2fbd16eddd6c26d76bf96f3f9e5d93e7'), ('report_texts_ask', 'fd75036cbb531ba1216251a8b8a7a890')";
// a sold date as the text says it: "14 December", and its year when it isn't this year's
const sold = d => `to_char(${d}, 'FMDD FMMonth') || case when to_char(${d}, 'YYYY') = to_char(now() at time zone 'Pacific/Auckland', 'YYYY') then '' else to_char(${d}, ' YYYY') end`;
const older = process.argv.find(a => /^--all-of-07[1789]$/.test(a));
if (older) {
  let t = execFileSync('node', [path.join(__dirname, 'address-questions-rollback.js')].concat(older === '--all-of-079' ? [] : [older]), { encoding: 'utf8', maxBuffer: 1 << 26 });
  const swap = (a, b, n = 1) => { const c = t.split(a).length - 1; if (c !== n) throw new Error(c + ' of: ' + a.slice(0, 200)); t = t.split(a).join(b); };
  const m79 = mig('079_address_questions'); swap(m79 + ';', m79 + ';\n' + m + ';');
  const S = d => `, sold ' || ${sold(d)} || '`;   // inside a quoted string
  if (older === '--all-of-071') {
    swap("like '5 homes just sold in Rbvale: %'", "like '5 sales published in Rbvale: %'");
    swap("'2 homes just sold in Rbvale: 4 Rbsample Lane; 8 Rbsample Road. See", `'2 sales published in Rbvale: 4 Rbsample Lane${S('current_date')}; 8 Rbsample Road${S('current_date')}. See`);
    swap("'L') = 'Just sold in Rbvale: 8 Rbsample Road. See", `'L') = 'Sale published in Rbvale: 8 Rbsample Road${S('current_date')}. See`);
    swap("->>'heading' = 'Know the moment a home sells near you' and j->'texts'->'ask'->>'button' = 'Text me when a home sells'", "->>'heading' = 'Know what''s sold near you' and j->'texts'->'ask'->>'button' = 'Text me about sales near me'");
    // the block's own sales: read off the row, so the date is that home's own
    const on = a => `(select max(z.sold_on) from public.market_sales z where z.address = '${a}')`;
    swap("like '2 homes just sold in Rbhill: 4 Rbsample Lane; 8 Rbsample Road. See the first one and its price: %'", `like '2 sales published in Rbhill: 4 Rbsample Lane${S(on('4 Rbsample Lane'))}; 8 Rbsample Road${S(on('8 Rbsample Road'))}. See the first one and its price: %'`);
    swap(`one new sale in Rbvale: "Just sold in": '`, `one new sale in Rbvale: "Sale published in": '`);
    swap("like 'Just sold in Rbvale: 9 Rbsample Road. See the home and its price: %'", `like 'Sale published in Rbvale: 9 Rbsample Road${S(on('9 Rbsample Road'))}. See the home and its price: %'`);
    swap("like '2 homes just sold in Rbhill%'", "like '2 sales published in Rbhill%'", 2);
  } else if (older === '--all-of-077') {
    swap("'Just sold in Rbvale: 4 Rbsample Lane. See", `'Sale published in Rbvale: 4 Rbsample Lane${S('today')}. See`);
    swap("'2 homes just sold in Rbvale: 4 Rbsample Lane; 8 Rbsample Road. See", `'2 sales published in Rbvale: 4 Rbsample Lane${S('today')}; 8 Rbsample Road${S('today')}. See`);
    swap("'3 homes just sold in Rbhill and Rbvale: 4 Rbsample Lane, Rbvale; 8 Rbsample Road, Rbvale and 1 more. See", `'3 sales published in Rbhill and Rbvale: 4 Rbsample Lane, Rbvale${S('today')}; 8 Rbsample Road, Rbvale${S('today')} and 1 more. See`);
    swap("->>'line' = 'A short text when a home sells in the suburbs you choose,", "->>'line' = 'A short text when a sale is published in the suburbs you choose,");
    const on = a => `(select max(z.sold_on) from public.market_sales z where z.address = '${a}')`;
    swap("like '2 homes just sold in Rbhill and Rbvale: 4 Rbsample Lane, Rbhill; 9 Rbsample Road, Rbvale. See", `like '2 sales published in Rbhill and Rbvale: 4 Rbsample Lane, Rbhill${S(on('4 Rbsample Lane'))}; 9 Rbsample Road, Rbvale${S(on('9 Rbsample Road'))}. See`);
    swap("like 'Just sold in Rbvale: 7 Rbvale Road. See", `like 'Sale published in Rbvale: 7 Rbvale Road${S('(today - 1)')}. See`);
  } else if (older === '--all-of-078') {
    swap("like '% just sold in Rbvale%' or e->>'body' like 'Just sold in Rbvale%'", "like '% sales published in Rbvale%' or e->>'body' like 'Sale published in Rbvale%'");
    swap("'3 homes just sold in Rbvale: 12 Rbwall Street; 3 Rbwall Road and 1 more. See", `'3 sales published in Rbvale: 12 Rbwall Street${S('(today - 1)')}; 3 Rbwall Road${S('(today - 2)')} and 1 more. See`);
    swap("'Just sold in Rbhill: 5 Rbwall Place. See", `'Sale published in Rbhill: 5 Rbwall Place${S('(today - 1)')}. See`);
  } else {
    swap('p.proname <> all(three);', "p.proname <> all(three || array['report_text_sales', 'report_texts_ask']);", 2);
  }
  process.stdout.write(t);
} else {
  process.stdout.write(fs.readFileSync(path.join(__dirname, 'sale-wording-rollback.sql'), 'utf8').replace('__MD5S__', () => MD5S).replace(/__SOLD\((.*?)\)__/g, (x, d) => sold('(' + d + ')')).replace('$mig$__MIGRATION__$mig$', () => m));
}
