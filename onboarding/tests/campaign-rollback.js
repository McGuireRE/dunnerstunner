// Builds the rollback test for the Your campaign migration (098): the whole migration goes inside the test's DO block, and the two
// shorthands are written out (CHECK (condition, label): lower case when true, CAPITALS and counted when not; REFUSED (statement,
// 'label'): the statement must fail, inside its own block, so nothing it did is kept). Run:
//   node onboarding/tests/campaign-rollback.js > <file>.sql
// and execute the output on the local stand-in (tests/campaign-standin.sql says the chain) or, once
// Tim says "ready", as the practice run on live. It raises at the end, so nothing is kept. (Named .js, not .test.js, so run-all.js
// doesn't run it.) The live practice run reads tests/campaign-practice.sql, this output kept in the repository: rebuild it after
// any change to the migration or the rollback test
// (node onboarding/tests/campaign-rollback.js > onboarding/tests/campaign-practice.sql).
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '098_your_campaign.sql'), 'utf8');
// whole-line comments are left out to keep the statement small
const mig = src.split('\n').filter(l => !/^\s*--/.test(l)).join('\n').trim();
for (const tag of ['$mig$', '$t$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const q = s => s.replace(/'/g, "''");
// split "a, 'label')" at the last top-level comma before the closing quote
const parts = (body) => { const m = /^([\s\S]*),\s*'((?:[^']|'')*)'\s*$/.exec(body); if (!m) throw new Error('bad shorthand: ' + body.slice(0, 80)); return [m[1].trim(), m[2]]; };
// find NAME( ... ); with balanced parentheses and quotes
function expand(text, name, fn) {
  let out = '', i = 0;
  for (;;) {
    const at = text.indexOf(name + '(', i); if (at < 0) return out + text.slice(i);
    out += text.slice(i, at); let j = at + name.length + 1, depth = 1, inq = false;
    for (; j < text.length && depth; j++) { const c = text[j]; if (inq) { if (c === "'") { if (text[j + 1] === "'") j++; else inq = false; } continue; } if (c === "'") inq = true; else if (c === '(') depth++; else if (c === ')') depth--; }
    const body = text.slice(at + name.length + 1, j - 1); if (text[j] !== ';') throw new Error(name + ' not followed by ;');
    out += fn(...parts(body)); i = j + 1;
  }
}
let sql = fs.readFileSync(path.join(__dirname, 'campaign-rollback.sql'), 'utf8');
sql = expand(sql, 'CHECK', (c, l) => `if coalesce((${c}), false) then out := out || '${l.toLowerCase()}; '; else bad := bad + 1; out := out || '${q(upper(l))} IS WRONG; '; end if;`);
sql = expand(sql, 'REFUSED', (st, l) => `begin ${st}; bad := bad + 1; out := out || '${q(upper(l))} WAS ALLOWED; '; exception when others then out := out || '${l.toLowerCase()}: refused; '; end;`);
function upper(l) { return l.replace(/''/g, "'").toUpperCase(); }
// the extras' names, one list with the browser test's
const cases = require('./campaign-extras-cases.js'), arr = L => `array[${L.map(x => `'${q(x)}'`).join(', ')}]`;
process.stdout.write(sql.replace('__MIGRATION__', () => mig).replace('__HELD__', () => arr(cases.held)).replace('__SHOWN__', () => arr(cases.shown)));
