// Builds the rollback test for migration 083 ("Same person" never loses a no): the whole migration goes inside the test's DO block, and two
// shorthands are written out. CHECK (condition, label): lower case when true, CAPITALS and counted when not. REFUSED (statement, 'words it
// must say', 'label'): the statement must fail in those words, inside its own block, so nothing it did is kept. Run:
//   node onboarding/tests/same-person-no-rollback.js [--without-083] > <file>.sql
// --without-083 leaves the migration out: the same checks against the function as it is today, to show they fail. Execute the output on the
// local stand-in (tests/text-signup-race.js's: the chain to 078), or once Tim says "ready" as the practice run on live. It raises at the
// end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.) The practice run reads tests/same-person-no-practice.sql,
// this output kept in the repository: rebuild it after any change to 083 or the rollback test.
const fs = require('fs'), path = require('path');
const mig = process.argv.includes('--without-083') ? 'select 1' : fs.readFileSync(path.join(__dirname, '..', 'migrations', '083_same_person_no.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$m2$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const q = s => s.replace(/'/g, "''"), upper = l => l.replace(/''/g, "'").toUpperCase();
// the last n quoted arguments, and what comes before them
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
let sql = fs.readFileSync(path.join(__dirname, 'same-person-no-rollback.sql'), 'utf8');
sql = expand(sql, 'CHECK', 1, (c, l) => `if coalesce((${c}), false) then out := out || '${l.toLowerCase()}; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} IS WRONG; '; end if;`);
sql = expand(sql, 'REFUSED', 2, (st, w, l) => `begin ${st}; bad := bad + 1; out := out || '${q(upper(l))} WAS ALLOWED; '; exception when others then if position('${w}' in sqlerrm) > 0 then out := out || '${l.toLowerCase()}: refused; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;`);
process.stdout.write(sql.replaceAll('__MIGRATION__', () => mig));
