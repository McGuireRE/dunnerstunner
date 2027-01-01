// Builds the rollback test for migration 128 (the questions between an appraisal's pages): 127 if it isn't on yet, 128 and its undo go inside the test's DO block. Run:
//   node onboarding/tests/asks-rollback.js > <file>.sql
// and execute the output on a local copy (tests/asks-local.js does) or, once Tim says "ready", as the practice run on live
// (tests/asks-practice.sql is this output kept in the repository: rebuild it after any change to 128 or to asks-rollback.sql). It raises at the
// end, so nothing is kept. (Named .js, not .test.js, so run-all.js doesn't run it.)
// Two shorthands, one to a statement: CHECK('label', condition); and REFUSED('label', a statement as text, 'words it must be refused with');
const fs = require('fs'), path = require('path');
const M = f => { const t = fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8').trim(); if (/\$(t|m127|u128)\$/.test(t)) throw new Error('tag clash in ' + f); return t; };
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
module.exports = { M, expand };   // tests/required-rollback.js (134) uses the same shorthands
if (require.main !== module) return;
const sql = fs.readFileSync(path.join(__dirname, 'asks-rollback.sql'), 'utf8'), at = sql.indexOf('do $t$');
const m127 = `  if position('''look'', 18,' in (select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) > 0 then execute $m127$${M('127_page_endings.sql')}$m127$; end if;`, undo = `execute $u128$${M('128_appraisal_questions_undo.sql')}$u128$;`;
process.stdout.write(sql.slice(0, at) + expand(sql.slice(at)).replace('__M127__', () => m127).replace('__MIGRATION__', () => M('128_appraisal_questions.sql')).replace(/__UNDO__/g, () => undo));
