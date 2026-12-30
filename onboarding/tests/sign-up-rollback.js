// Builds the rollback test for migration 119 (the sign-up page): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/sign-up-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/seal-build.sh makes it) or, once Tim says "ready", as the practice run on live
// (tests/sign-up-practice.sql is this output kept in the repository: rebuild it after any change to 119 or to sign-up-rollback.sql). It raises at the
// end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
// Another migration's test can use it: node onboarding/tests/sign-up-rollback.js <migration>.sql <test>.sql (tests/private-notes-rollback.js does).
// Two shorthands, one to a statement: CHECK('label', condition); and REFUSED('label', a statement as text, 'words it must be refused with');
const fs = require('fs'), path = require('path'), [MIG, TEST] = process.argv.length > 3 ? process.argv.slice(2) : ['119_sign_up_page.sql', 'sign-up-rollback.sql'];
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', MIG), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
if (mig.includes('$t$')) throw new Error('tag clash $t$');
function expand(text) {
  const re = /(^|\s)(CHECK|REFUSED)\(/g; let out = '', i = 0, m;
  while ((m = re.exec(text))) {
    const a = []; let depth = 1, at = re.lastIndex, k = at;
    for (; depth; k++) { const c = text[k]; if (c === undefined) throw new Error('never closed: ' + text.slice(at, at + 80));
      if (c === "'") { for (k++; text[k] !== "'" || text[k + 1] === "'"; k++) if (text[k] === "'") k++; } else if (text.startsWith('$q$', k)) k = text.indexOf('$q$', k + 3) + 2;
      else if (c === '(') depth++; else if (c === ')') depth--; else if (c === ',' && depth === 1) { a.push(text.slice(at, k)); at = k + 1; } }
    a.push(text.slice(at, k - 1)); if (text[k] !== ';') throw new Error('not followed by ;: ' + a[0]);
    const l = a[0].trim(); out += text.slice(i, m.index) + m[1];
    if (m[2] === 'CHECK') out += `if coalesce((${a.slice(1).join(',')}), false) then n_ok := n_ok + 1; else bad := bad || E'\\n' || upper(${l}); end if;`;
    else out += `begin execute ${a.slice(1, -1).join(',')}; bad := bad || E'\\n' || upper(${l}) || ' WAS ALLOWED'; exception when others then if position(${a[a.length - 1].trim()} in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\\n' || upper(${l}) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;`;
    i = re.lastIndex = k + 1;
  }
  return out + text.slice(i);
}
const sql = fs.readFileSync(path.join(__dirname, TEST), 'utf8'), at = sql.indexOf('do $t$');
process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__MIGRATION__', () => mig));
