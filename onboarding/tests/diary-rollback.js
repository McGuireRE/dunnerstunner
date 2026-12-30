// Builds the rollback test for migration 109 (the Diary, passes 1 and 2): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/diary-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/timeline2-standin.sql's chain, then 074 to 078 as real migrations) or, once Tim says
// "ready", as the practice run on live (tests/diary-practice.sql is this output kept in the repository: rebuild it after any change to 109
// or to diary-rollback.sql). It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '109_diary.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
// The test's shorthands, written out as plain SQL: CHECK(condition, label); REFUSED(call, the words it must be refused with, label);
// REFUSED_SQL(a statement as text, the words, label). Arguments are split at the commas outside brackets and quotes.
function args(text, from) {
  const out = []; let depth = 1, inq = false, at = from, j = from;
  for (; depth; j++) {
    const c = text[j]; if (c === undefined) throw new Error('shorthand never closed: ' + text.slice(from, from + 80));
    if (inq) { if (c === "'") inq = false; continue; }   // a doubled quote closes and opens again
    if (c === "'") inq = true; else if ('([{'.includes(c)) depth++; else if (')]}'.includes(c)) depth--; else if (c === ',' && depth === 1) { out.push(text.slice(at, j)); at = j + 1; }
  }
  out.push(text.slice(at, j - 1));
  if (text[j] !== ';') throw new Error('shorthand not followed by ;: ' + text.slice(from, from + 80));
  return { out: out.map(x => x.trim()), end: j + 1 };
}
const refused = (run, w, l) => `begin ${run}; bad := bad || E'\\n' || upper(${l}) || ' WAS ALLOWED'; exception when others then if position(${w} in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\\n' || upper(${l}) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;`;
const forms = {
  CHECK: a => `if coalesce((${a.slice(0, -1).join(', ')}), false) then n_ok := n_ok + 1; else bad := bad || E'\\n' || upper(${a[a.length - 1]}); end if;`,
  REFUSED: a => refused('perform ' + a.slice(0, -2).join(', '), a[a.length - 2], a[a.length - 1]),
  REFUSED_SQL: a => refused('execute ' + a.slice(0, -2).join(', '), a[a.length - 2], a[a.length - 1]),
};
function expand(text) {
  const re = /(^|\s)(CHECK|REFUSED_SQL|REFUSED)\(/g; let out = '', i = 0, m;
  while ((m = re.exec(text))) { const a = args(text, re.lastIndex); out += text.slice(i, m.index) + m[1] + forms[m[2]](a.out); i = re.lastIndex = a.end; }
  return out + text.slice(i);
}
module.exports = { expand };   // tests/seal-rollback.js writes its checks in the same shorthand
if (require.main === module) { const sql = fs.readFileSync(path.join(__dirname, 'diary-rollback.sql'), 'utf8'), at = sql.indexOf('do $t$');
  process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__MIGRATION__', () => mig)); }
