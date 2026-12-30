// The appraisal's last page: its rules and words (119, signup-core.js), with no page and no database. Every clause of the agreement is in one part,
// once, so nothing is left off the page; every part has a title and a first draft; the three rules before a fee discussion; and no em dash anywhere.
const fs = require('fs'), path = require('path'), S = require('../src/signup-core.js'), errs = [], expect = (c, m) => { if (!c) errs.push(m); };
const dir = path.join(__dirname, '..', 'assets'), files = fs.readdirSync(dir).filter(f => /^agreement-.*\.json$/.test(f)); expect(files.length > 0, 'the agreement\'s wording is there');
for (const f of files) { const t = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')), seen = new Map(); expect(`agreement-${t.version}.json` === f, f + ' says its own version');
  S.PARTS.forEach(p => { expect(S.titleOf(p, t) && /^Clauses? /.test(S.clauseWords(p)), 'part ' + p.n + ' has a title and its clauses'); S.clausesOf(p, t).forEach(c => { const all = t.clauses.find(x => x.n === c.n).items; c.items.forEach(i => { const k = c.n + '|' + all.indexOf(i); seen.set(k, (seen.get(k) || 0) + 1); }); }); });
  t.clauses.forEach(c => c.items.forEach((i, n) => expect(seen.get(c.n + '|' + n) === 1, `${f}: clause ${c.n} ${i.n || '(unnumbered)'} is on the page ${seen.get(c.n + '|' + n) || 0} times`))); }
expect(JSON.stringify(S.PARTS.map(p => p.n).sort((a, b) => a - b)) === JSON.stringify([...Array(12).keys()]), 'parts 0 to 11, as the database numbers them');
S.PARTS.filter(p => p.n > 7).forEach(p => expect(S.draftOf(p, []).gist && S.draftOf(p, []).more, 'part ' + p.n + ' starts with a draft'));
expect(S.says({ yes: true }) === 'Ready on all counts.' && S.says({ everyone: true, choice: false, ready: false }) === 'Not yet, because they\'re still choosing an agent and they\'re not ready to sign that day.', 'why it isn\'t time');
expect(JSON.stringify(S.prices([{ low: 500000, high: 600000 }])) === '[425000,500000,600000,660000]' && !S.prices([]).length, 'the prices the fee is shown at');
['signup-core.js', 'signup-ui.js', 'fee-core.js', 'fee-graph.js'].forEach(f => expect(!fs.readFileSync(path.join(__dirname, '..', 'src', f), 'utf8').includes('\u2014'), 'no em dash in ' + f));
console.log(JSON.stringify({ errs }, null, 1)); process.exit(errs.length ? 1 : 0);
