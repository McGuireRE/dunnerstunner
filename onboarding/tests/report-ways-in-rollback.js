// Builds the rollback test for migration 110 (the sales report's ways in): the whole migration goes inside the test's DO block, and the two
// shorthands are written out, as in contact-chips-rollback.js: CHECK (condition, label), lower case when true, CAPITALS and counted when not;
// REFUSED (statement, 'words it must say', 'label'): the statement must fail in those words, inside its own block. Run:
//   node onboarding/tests/report-ways-in-rollback.js > onboarding/tests/report-ways-in-practice.sql
// and execute the output on the local stand-in (lc_tpl from tests/leads-cards-build.sh, with 099, 101 and 103 put on) or, once Tim says "ready",
// as the practice run on live. It raises at the end, so nothing is kept. Rebuild the practice file after any change to 110 or the test.
// (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '110_report_ways_in.sql'), 'utf8').split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
// the md5 of each changed function's body as it was on live on 27 December 2026 (read there, and the same on the stand-in)
const MD5S = "('agent_report_follow', '53270212f0d20be86177dc64bdec49a0'), ('agent_report_moves', 'a7bd9b1c437dfc14c46de8b12a736506'), ('agent_report_signups', '1c12b282e79d75c291d7af75b86c766e'), ('agent_report_text_start', 'e9ebf0ab2049441bf59fa2b412d8962d'), ('agent_report_text_stop', '7c4c53ecd3a4cc41771294098bda23b3'), ('report_email_proven', '7876bfe8b631155cdacf67cd3011bb44'), ('report_public_mailed', '655e4cfc1182e9d6523a3294f85ff650'), ('report_public_more', 'e21c8040295904fbda3c163e7f5486f2'), ('report_public_report', '6c942ceee35aa315044f05f225266139'), ('report_public_report_kept', '3dd2a3a688c5258058a7227e89173182'), ('report_public_signup', 'e37e8a1afc42cd954378cd08d736b6d6'), ('report_public_text_email', 'cbaed427990681e8ae93d414bd76dd6f'), ('report_public_text_open', '684e3849ee6c5f5927c59226e41a75eb'), ('report_public_texts', '98c6940487eb4ab373d5dbaca444f1c2'), ('report_signup_guard', '2cadc4b871855c8183c365e078fd159f'), ('report_signup_join', '46bd224d2b3eab138d7c639dee84a84b'), ('report_signup_wall', '3265cca37614ddd31b3a19cdd49ef61c'), ('report_text_proven', 'bc1064a2e61be88356c8f2a4f82469b4'), ('report_texts_page', 'a5fe549c73bb5c8a5c1f7bfa939f1e61'), ('report_texts_shown', 'c406c2d80d5b5795dfb46b6edf5e4219')";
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
let sql = fs.readFileSync(path.join(__dirname, 'report-ways-in-rollback.sql'), 'utf8');
sql = expand(sql, 'CHECK', 1, (c, l) => `if coalesce((${c}), false) then out := out || '${l.toLowerCase()}; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} IS WRONG; '; end if;`);
sql = expand(sql, 'REFUSED', 2, (st, w, l) => `begin ${st}; bad := bad + 1; out := out || '${q(upper(l))} WAS ALLOWED; '; exception when others then if position('${w}' in sqlerrm) > 0 then out := out || '${l.toLowerCase()}: refused; '; good := good + 1; else bad := bad + 1; out := out || '${q(upper(l))} FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;`);
process.stdout.write("set local statement_timeout = '30s';\n" + sql.replace('__MD5S__', () => MD5S).replace('__MIGRATION__', () => mig));
