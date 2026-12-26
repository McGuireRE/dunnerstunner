// Builds the rollback test for migration 101 (Contact chips): the whole migration goes inside the test's DO block, and the two shorthands
// are written out, as in timeline2-rollback.js: CHECK (condition, label), lower case when true, CAPITALS and counted when not;
// REFUSED (statement, 'words it must say', 'label'): the statement must fail in those words, inside its own block, so nothing it did is
// kept. Run:
//   node onboarding/tests/contact-chips-rollback.js > <file>.sql
// and execute the output on the local stand-in (lc_tpl from tests/leads-cards-build.sh, with 099 put on) or, once Tim says "ready", as the
// practice run on live, AFTER Pipeline views' migration is live. It raises at the end, so nothing is kept. (Named .js, not .test.js, so
// run-all.js doesn't run it.) The live practice run reads tests/contact-chips-practice.sql, this output kept in the repository: rebuild it
// after any change to 101 or the rollback test (node onboarding/tests/contact-chips-rollback.js > onboarding/tests/contact-chips-practice.sql).
const fs = require('fs'), path = require('path');
//   --applied   the same checks with the migration already there (tests/outreach-db.js 101 runs them with 103 on top)
// whole-line comments are left out to keep the statement small
const applied = process.argv.includes('--applied'), mig = applied ? '' : fs.readFileSync(path.join(__dirname, '..', 'migrations', '101_contact_chips.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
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
let sql = fs.readFileSync(path.join(__dirname, 'contact-chips-rollback.sql'), 'utf8'); if (applied) { const a = sql.length; sql = sql.replace(/^  if to_regprocedure\('public\.agent_met_save\(jsonb\)'\) is not null then raise[^\n]*\n/m, ''); if (sql.length === a) throw new Error('the check that 101 is not there was not found');
  // (who may call the nine replaced, read before: 101's own are there already)
  const nine = /p\.proname in \([^)]*\)(?=\) = acl_before)/.exec(sql), was = "into acl_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine)"; if (!nine || !sql.includes(was)) throw new Error('the grants check was not found'); sql = sql.replace(was, () => was.replace('p.proname = any (mine)', nine[0])); }
sql = expand(sql, 'CHECK', 1, (c, l) => `if coalesce((${c}), false) then out := out || '${l.toLowerCase()}; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} IS WRONG; '; end if;`);
sql = expand(sql, 'REFUSED', 2, (st, w, l) => `begin ${st}; bad := bad + 1; out := out || '${q(upper(l))} WAS ALLOWED; '; exception when others then if position('${w}' in sqlerrm) > 0 then out := out || '${l.toLowerCase()}: refused; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;`);
process.stdout.write("set local statement_timeout = '20s';\n" + sql.replaceAll('__MIGRATION__', () => mig));
