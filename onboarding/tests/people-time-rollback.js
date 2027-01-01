// Builds the rollback test for migration 121 (Leads, Timeline, one row a person): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/people-time-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/people-time-build.sh makes it) or, once Tim says "ready", as the practice run on live
// (tests/people-time-practice.sql is this output kept in the repository: rebuild it after any change to 121 or to people-time-rollback.sql). It raises at the
// end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
// Two shorthands, one to a statement: CHECK('label', condition); and REFUSED('label', a statement as text, 'words it must be refused with');
// Another migration's test can use it too: node .../people-time-rollback.js 137_last_updated.sql last-updated-rollback.sql
const fs = require('fs'), path = require('path'), [MIG = '121_people_timelines.sql', SQL = 'people-time-rollback.sql'] = process.argv.slice(2);
const bare = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim(), mig = bare(MIG);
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
const sql = fs.readFileSync(path.join(__dirname, SQL), 'utf8'), at = sql.indexOf('do $t$');
process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__MIGRATION__', () => mig).replace('__UNDO__', () => bare(MIG.replace('.sql', '_undo.sql'))));
