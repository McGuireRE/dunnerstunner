// Every published page still opens on an iPhone older than iOS 16.4 (25 December 2026). Those can't read a regular expression that looks
// behind, and one of them anywhere in a script stops the whole script being read, so the page never opens. No browser here is that old, so
// this asks git which published files and sources have one (names only: no file is read here). Tests and database files are left out.
const { spawnSync } = require('child_process'), path = require('path'), errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const root = path.join(__dirname, '..', '..'), LOOK = '\\(\\?<[=!]';
const find = (...where) => { const r = spawnSync('git', ['grep', '-l', '-E', LOOK, '--', ...where], { cwd: root, encoding: 'utf8' }); expect(r.status === 0 || r.status === 1, 'git could not look: ' + r.stderr); return (r.stdout || '').split('\n').filter(Boolean); };
const got = find('onboarding/*.html', 'onboarding/*.js', 'sales-report', 'sale-texts', 'front', ':!onboarding/tests');
expect(!got.length, 'a look behind, which iPhones before iOS 16.4 can\'t read, in: ' + got.join(', '));
// the line it was found in (an import that stopped) still gives the first sentence only
const first = s => String(s).replace(/\.\s[^]*$/, '.');
[['One. Two. Three', 'One.'], ['One.\nTwo', 'One.'], ['No stop', 'No stop'], ['Ends.', 'Ends.'], ['v1.2 failed. Try again.', 'v1.2 failed.']].forEach(([a, b]) => expect(first(a) === b, 'the first sentence of "' + a + '": ' + first(a)));
console.log(JSON.stringify({ errs }, null, 1));
if (errs.length) process.exit(1);
