// Builds the rollback tests for migrations 096 (removing a file) and 097 (the check for doubles): the whole migration, word for word, goes
// inside the test's DO block, and the two shorthands are written out: CHECK (condition, label) counts one check, and names it when it isn't
// true; REFUSED (statement, 'words it must say', 'label'): the statement must fail in those words, inside its own block, so nothing it did
// is kept. Run:
//   node onboarding/tests/data-care-2-rollback.js 096 > <file>.sql      (or 097)
// and execute the output on the local copy (tests/data-care-build.sh makes dj_tpl) or, once Tim says "ready", as the practice run on live.
// It raises at the end with one line, "all N checks passed" or "PROBLEMS: ...", so nothing is kept. (Named .js, not .test.js, so
// run-all.js doesn't run it.) The practice runs read tests/remove-file-practice.sql and tests/doubles-practice.sql, these outputs kept in
// the repository: rebuild them after any change to the migration or its test.
// CHECK (condition, 'label: ' || value) says the value too when it isn't true.
// The Diary's pointer (properties.replaced_by, from its own migration) is checked only where the column is there: run 097's test a second time
// on a copy with it: alter table public.properties add column replaced_by uuid references public.properties(id) on delete set null;
//   --applied   the same checks with the migration already there
const fs = require('fs'), path = require('path');
const n = process.argv[2], [migFile, test] = { '096': ['096_remove_file.sql', 'remove-file-rollback.sql'], '097': ['097_doubles.sql', 'doubles-rollback.sql'] }[n] || [];
if (!migFile) { console.error('Which one: 096 or 097?'); process.exit(1); }
const mig = process.argv.includes('--applied') ? '' : fs.readFileSync(path.join(__dirname, '..', 'migrations', migFile), 'utf8').trim();
for (const tag of ['$mig$', '$t$', '$h$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const q = s => s.replace(/'/g, "''");
const parts = (body, k) => { const w = k === 1 && /^([\s\S]*?),\s*'((?:[^']|'')*): '\s*\|\|\s*([\s\S]+)$/.exec(body); if (w) return [w[1].trim(), w[2], w[3].trim()]; const m = new RegExp(`^([\\s\\S]*?)${",\\s*'((?:[^']|'')*)'".repeat(k)}\\s*$`).exec(body); if (!m) throw new Error('bad shorthand: ' + body.slice(0, 80)); return m.slice(1).map(x => x.trim()); };
function expand(text, name, k, fn) {
  let out = '', i = 0;
  for (;;) {
    const at = text.indexOf(name + '(', i); if (at < 0) return out + text.slice(i);
    out += text.slice(i, at); let j = at + name.length + 1, depth = 1, inq = false;
    for (; j < text.length && depth; j++) { const c = text[j]; if (inq) { if (c === "'") { if (text[j + 1] === "'") j++; else inq = false; } continue; } if (c === "'") inq = true; else if (c === '(') depth++; else if (c === ')') depth--; }
    if (text[j] !== ';') throw new Error(name + ' not followed by ; at ' + text.slice(at, at + 90));
    out += fn(...parts(text.slice(at + name.length + 1, j - 1), k)); i = j + 1;
  }
}
let sql = fs.readFileSync(path.join(__dirname, test), 'utf8');
sql = expand(sql, 'CHECK', 1, (c, l, v) => `n := n + 1; if not coalesce((${c}), false) then bad := bad || '${l}${v ? ": ' || coalesce((" + v + ")::text, '') || '" : ''}; '; end if;`);
sql = expand(sql, 'REFUSED', 2, (st, w, l) => `n := n + 1; begin ${st}; bad := bad || '${l}: WAS ALLOWED; '; exception when others then if position('${w}' in sqlerrm) = 0 then bad := bad || '${l}: refused in other words (' || sqlerrm || '); '; end if; end;`);
process.stdout.write("set local statement_timeout = '20s';\n" + sql.replaceAll('__MIGRATION__', () => mig));
