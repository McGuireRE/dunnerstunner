// Builds the rollback test for migration 079 (the address questions for text sign-ups). Run:
//   node onboarding/tests/address-questions-rollback.js > onboarding/tests/address-questions-practice.sql
// and execute the output on the local stand-in with 078 on it (tests/sales-texts-standin.sql's chain, then 071, 072, 076, 077 and 078) or,
// once Tim says "ready", as the practice run on live. It raises at the end, so nothing is kept.
// For the local stand-in only, the older jobs' own whole rollback tests with 079 on top, so every rule they settled is proven to hold:
//   node onboarding/tests/address-questions-rollback.js --all-of-071 > <file>.sql   (before 071: 071, 076, 077, 078 and 079 inside the block)
//   node onboarding/tests/address-questions-rollback.js --all-of-077 > <file>.sql   (before 077: 077, 078 and 079 inside the block)
//   node onboarding/tests/address-questions-rollback.js --all-of-078 > <file>.sql   (before 078: 078 and 079 inside the block)
// Only 079 is put in, and its two new columns are left out of the older tests' "every sign-up as it was". The three functions it changes
// are on those tests' own lists already. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const mig = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', n + '.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim().replace(/;\s*$/, '');
const m = mig('079_address_questions');
for (const tag of ['$mig$', '$t$']) if (m.includes(tag)) throw new Error('tag clash ' + tag);
// the md5 of each changed function's body in 078_text_signup.sql (read on the stand-in with 078 applied; the block stops at once if live's differ)
const MD5S = "('agent_report_signups', '00872b122db86a81ed189d9ebd9ef0e1'), ('report_public_more', 'fe33dab63570d7d5a339bf9e3b198471'), ('report_texts_page', '8be5a52fa87537264870dfc6b3b5421c')";
const older = process.argv.find(a => /^--all-of-07[178]$/.test(a));
if (older) {
  let t = execFileSync('node', [path.join(__dirname, 'text-signup-rollback.js')].concat(older === '--all-of-078' ? [] : [older]), { encoding: 'utf8', maxBuffer: 1 << 26 });
  const swap = (a, b) => { const c = t.split(a).length - 1; if (c !== 1) throw new Error(c + ' of: ' + a.slice(0, 200)); t = t.split(a).join(b); };
  const m78 = mig('078_text_signup'); swap(m78 + ';', m78 + ';\n' + m + ';');
  if (older !== '--all-of-077') swap("(to_jsonb(" + (older === '--all-of-071' ? 'q' : 'x') + ") - array['way_in', ", "(to_jsonb(" + (older === '--all-of-071' ? 'q' : 'x') + ") - array['own_home', 'own_away', 'way_in', ");
  process.stdout.write(t);
} else {
  process.stdout.write(fs.readFileSync(path.join(__dirname, 'address-questions-rollback.sql'), 'utf8').replace('__MD5S__', () => MD5S).replace('$mig$__MIGRATION__$mig$', () => m));
}
