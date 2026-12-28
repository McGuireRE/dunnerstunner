// Builds the rollback test for migration 114 (one search bar): the whole migration goes inside the test's DO block, and the two shorthands are
// written out, as in report-ways-in-rollback.js: CHECK (condition, label), lower case when true, CAPITALS and counted when not;
// REFUSED (statement, 'words it must say', 'label'): the statement must fail in those words, inside its own block. Run:
//   node onboarding/tests/search-rollback.js > onboarding/tests/search-practice.sql
// and execute the output on the local stand-in (se_tpl from tests/search-build.sh) or, once Tim says "ready", as the practice run on live.
// On live, run it in eight goes: "set local qz.part = '1/8';" and so on in the same call, before it (about 5 seconds each on the stand-in, 55 for the whole).
// It raises at the end, so nothing is kept. Rebuild the practice file after any change to 114 or the test.
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '114_search.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$t$', '$f$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const q = s => s.replace(/'/g, "''"), upper = l => l.replace(/''/g, "'").toUpperCase();
const parts = (body, n) => { const m = new RegExp(`^([\\s\\S]*?)${",\\s*'((?:[^']|'')*)'".repeat(n)}\\s*$`).exec(body); if (!m) throw new Error('bad shorthand: ' + body.slice(0, 80)); return m.slice(1).map(x => x.trim()); };
function expand(text, name, n, fn) {
  let out = '', i = 0;
  for (;;) {
    const at = text.indexOf(name + '(', i); if (at < 0) return out + text.slice(i);
    out += text.slice(i, at); let j = at + name.length + 1, depth = 1, inq = false;
    for (; j < text.length && depth; j++) { const c = text[j]; if (inq) { if (c === "'") { if (text[j + 1] === "'") j++; else inq = false; } continue; } if (c === "'") inq = true; else if (c === '(') depth++; else if (c === ')') depth--; }
    if (text[j] !== ';') throw new Error(name + ' not followed by ;');
    out += fn(...parts(text.slice(at + name.length + 1, j - 1), n)); i = j + 1;
  }
}
let sql = fs.readFileSync(path.join(__dirname, 'search-rollback.sql'), 'utf8');
sql = expand(sql, 'CHECK', 1, (c, l) => `if coalesce((${c}), false) then out := out || '${l.toLowerCase()}; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} IS WRONG; '; end if;`);
sql = expand(sql, 'REFUSED', 2, (st, w, l) => `begin ${st}; bad := bad + 1; out := out || '${q(upper(l))} WAS ALLOWED; '; exception when others then if position('${w}' in sqlerrm) > 0 then out := out || '${l.toLowerCase()}: refused; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;`);
process.stdout.write("set local statement_timeout = '60s';\n" + sql.replace('__MIGRATION__', () => mig));
