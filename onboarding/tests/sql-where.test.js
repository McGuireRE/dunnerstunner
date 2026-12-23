// Every UPDATE and DELETE inside a database function says which rows it is for (migration 076, 23 December 2026). Supabase loads the
// safeupdate extension for calls that come through the site's API: an UPDATE or DELETE with no WHERE is refused there ("UPDATE requires
// a WHERE clause"), inside a security definer function too, but not in the SQL editor, a migration or a practice run, so only a check
// like this meets it before Tim does. It reads the migrations in order, keeps each function's newest body, and lists every UPDATE or
// DELETE with no WHERE of its own (a WHERE inside brackets belongs to something else). It must find the five that 076 mended when 076 is
// left out, and none with it. Text run by EXECUTE is not read.
const fs = require('fs'), path = require('path');
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
const DIR = path.join(__dirname, '..', 'migrations');
const files = fs.readdirSync(DIR).filter(f => /^\d{3}_.*\.sql$/.test(f)).sort();

// comments and quoted text blanked out, dollar-quoted bodies returned beside the text
function lex(s) {
  let t = '', i = 0; const bodies = [];
  while (i < s.length) {
    const two = s.slice(i, i + 2);
    if (two === '--') { const e = s.indexOf('\n', i); i = e < 0 ? s.length : e; continue; }
    if (two === '/*') { let d = 1; i += 2; while (i < s.length && d) { if (s.startsWith('/*', i)) { d++; i += 2; } else if (s.startsWith('*/', i)) { d--; i += 2; } else i++; } t += ' '; continue; }
    if (s[i] === "'") {
      const esc = /(^|[^a-z0-9_])e$/i.test(s.slice(Math.max(0, i - 2), i)); i++;
      while (i < s.length) { if (esc && s[i] === '\\') { i += 2; continue; } if (s[i] === "'") { if (s[i + 1] === "'") { i += 2; continue; } break; } i++; }
      i++; t += "''"; continue;
    }
    if (s[i] === '"') { const e = s.indexOf('"', i + 1); t += s.slice(i, e + 1); i = e + 1; continue; }
    const q = s[i] === '$' && !/[a-z0-9_]/i.test(s[i - 1] || '') && /^\$([a-z_][a-z0-9_]*)?\$/i.exec(s.slice(i, i + 64));
    if (q) { const e = s.indexOf(q[0], i + q[0].length); if (e < 0) throw new Error('no end to ' + q[0]); t += ` \u0001${bodies.length}\u0001 `; bodies.push(s.slice(i + q[0].length, e)); i = e + q[0].length; continue; }
    t += s[i++];
  }
  return { t, bodies };
}
// the UPDATEs and DELETEs in a body with no WHERE at their own depth, up to their ; or closing bracket
function bare(body) {
  const { t } = lex(body), found = [];
  const re = /\bupdate\s+(?:only\s+)?[a-z_][a-z0-9_."]*(?:\s+(?:as\s+)?(?!set\b)[a-z_][a-z0-9_]*)?\s+set\b|\bdelete\s+from\b/gi;
  for (let m; (m = re.exec(t));) {
    let d = 0, top = '', i = m.index;
    for (; i < t.length; i++) { const c = t[i]; if (c === '(') { d++; continue; } if (c === ')') { if (!d) break; d--; continue; } if (c === ';' && !d) break; if (!d) top += c; }
    if (!/\bwhere\b/i.test(top)) found.push(t.slice(m.index, i).replace(/\s+/g, ' ').trim().slice(0, 120));
  }
  return found;
}
function newest(list) {
  const fns = new Map(); let read = 0;
  for (const f of list) {
    const { t, bodies } = lex(fs.readFileSync(path.join(DIR, f), 'utf8'));
    const re = /\bcreate\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*\(|\bdrop\s+function\s+(?:if\s+exists\s+)?(?:public\.)?([a-z_][a-z0-9_]*)/gi;
    for (let m; (m = re.exec(t));) {
      if (m[2]) { fns.delete(m[2].toLowerCase()); continue; }
      const b = /\u0001(\d+)\u0001/.exec(t.slice(m.index)); if (!b) continue;
      fns.set(m[1].toLowerCase(), { f, body: bodies[+b[1]] }); read++;
    }
  }
  return { fns, read };
}
const bad = list => [...newest(list).fns].flatMap(([n, x]) => bare(x.body).map(s => `${x.f}: ${n}: ${s}`));

// the reader itself
const T = (s, n, m) => ok(bare(s).length === n, 'reader: ' + m + ': ' + JSON.stringify(bare(s)));
T('begin update public.a set b = 1; end', 1, 'a bare update');
T('begin update public.a x set b = (select c from d where e = 1); end', 1, "a WHERE inside brackets isn't its own");
T('begin update public.a set b = 1 where id; end', 0, 'an update with a WHERE');
T("begin delete from public.a; delete from public.a where id = 1; end", 1, 'a bare delete');
T("begin -- where\n update a set b = 'where; x'; end", 1, 'a WHERE in a comment or in quotes is not one');
T('with z as (update a set b = 1 returning id) select 1 from z where true', 1, 'a bare update in a WITH');
T('begin insert into a values (1) on conflict (id) do update set b = 2; perform 1 from a for update; end', 0, 'on conflict and for update are left alone');

const all = newest(files);
out.files = files.length; out.functions = all.fns.size;
ok(all.fns.size > 300 && files.includes('071_sales_texts.sql'), 'it reads the functions: ' + all.fns.size);
const now = bad(files); out.bare = now;
ok(!now.length, 'an UPDATE or DELETE with no WHERE fails through the site: ' + now.join(' | '));
const before = bad(files.filter(f => f !== '076_settings_where.sql'));
out.before_076 = before.length;
ok(before.length === 5 && ['report_texts_replies_state', 'agent_offer_settings', 'agent_offer_negotiation_setting', 'agent_offer_link_changes_default'].every(n => before.some(b => b.includes(': ' + n + ':'))),
  'without 076 it finds the five: ' + before.join(' | '));
out.errs = errs; console.log(JSON.stringify(out, null, 1));
