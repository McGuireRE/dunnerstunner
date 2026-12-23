// Every UPDATE and DELETE inside a database function says which rows it is for (migration 076, 23 December 2026). Supabase loads the
// safeupdate extension for calls that come through the site's API: an UPDATE or DELETE with no WHERE is refused there ("UPDATE requires
// a WHERE clause"), inside a security definer function too, but not in the SQL editor, a migration or a practice run, so only a check
// like this meets it before Tim does. It reads the migrations in order, keeps each function's newest body, and lists every UPDATE or
// DELETE with no WHERE of its own (a WHERE inside brackets belongs to something else). It must find the five that 076 mended when 076 is
// left out, and none with it. Overloads are kept apart by their argument types. Text run by EXECUTE is not read, and a body it can't find
// fails the test rather than passing unread.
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
    // a quoted name as a plain word, so "a" reads as a; a name that is one of the words looked for below gets a mark of its own
    if (s[i] === '"') { const e = s.indexOf('"', i + 1), w = s.slice(i + 1, e).replace(/\W/g, '_'); t += (/^(where|set|loop|only|as|update|delete|from|function|procedure)$/i.test(w) ? 'q_' : '') + w; i = e + 1; continue; }
    const q = s[i] === '$' && !/[a-z0-9_]/i.test(s[i - 1] || '') && /^\$([a-z_][a-z0-9_]*)?\$/i.exec(s.slice(i, i + 64));
    if (q) { const e = s.indexOf(q[0], i + q[0].length); if (e < 0) throw new Error('no end to ' + q[0]); t += ` \u0001${bodies.length}\u0001 `; bodies.push(s.slice(i + q[0].length, e)); i = e + q[0].length; continue; }
    t += s[i++];
  }
  return { t, bodies };
}
// the UPDATEs and DELETEs in a body with no WHERE at their own depth, up to their ; or closing bracket, or the LOOP they feed
function bare(body) {
  const t = lex(body).t.replace(/\s*\.\s*/g, '.'), found = [];
  const re = /\bupdate\s+(?:only\b\s*)?\(?\s*[a-z_][a-z0-9_.]*\s*\)?\s*\*?(?:\s+(?:as\s+)?(?!set\b)[a-z_][a-z0-9_]*)?\s+set\b|\bdelete\s+from\b/gi;
  for (let m; (m = re.exec(t));) {
    let d = 0, top = '', i = m.index;
    for (; i < t.length; i++) { const c = t[i]; if (c === '(') { d++; continue; } if (c === ')') { if (!d) break; d--; continue; } if (c === ';' && !d) break; if (!d) top += c; }
    top = top.split(/\bloop\b/i)[0];
    if (!/\bwhere\b/i.test(top)) found.push(t.slice(m.index, i).replace(/\s+/g, ' ').trim().slice(0, 120));
  }
  return found;
}
const TYPES = { int: 'integer', int4: 'integer', int8: 'bigint', int2: 'smallint', bool: 'boolean', timestamptz: 'timestamp with time zone', varchar: 'character varying', decimal: 'numeric', float8: 'double precision' };
// the text between the bracket at i and its partner
const inside = (t, i) => { let d = 0, e = i; for (; e < t.length; e++) { if (t[e] === '(') d++; else if (t[e] === ')' && !--d) break; } return t.slice(i + 1, e); };
// "p_a int default 1, p_b public.leads" as "integer,leads": how two functions of one name are told apart. named: each has a name before its type
function types(a, named) {
  const parts = []; let d = 0, cur = '';
  for (const c of a) { if (c === '(' || c === '[') d++; if (c === ')' || c === ']') d--; if (c === ',' && !d) { parts.push(cur); cur = ''; } else cur += c; }
  if (cur.trim()) parts.push(cur);
  return parts.map(x => x.replace(/\bdefault\b[\s\S]*|:?=[\s\S]*/i, '').replace(/\([^)]*\)/g, '').trim().toLowerCase().replace(/\s+/g, ' ')).filter(x => !/^(out|table) /.test(x))
    .map(x => x.replace(/^(in|inout|variadic) /, '')).map(x => { const w = x.split(' '); const y = (named && w.length > 1 && !TYPES[w[0]] ? w.slice(1).join(' ') : x).replace(/^public\s*\.\s*/, ''); const z = y.replace(/\[\]$/, ''); return (TYPES[z] || z) + (y !== z ? '[]' : ''); }).join(',');
}
function newest(list, read) {
  const fns = new Map(), unread = [];
  for (const f of list) {
    const { t, bodies } = lex((read || (x => fs.readFileSync(path.join(DIR, x), 'utf8')))(f));
    const re = /\bcreate\s+(?:or\s+replace\s+)?(?:function|procedure)\s+(?:public\s*\.\s*)?([a-z_][a-z0-9_]*)\s*\(|\bdrop\s+(?:function|procedure|routine)\s+(?:if\s+exists\s+)?([^;]*)/gi;
    const hits = [...t.matchAll(re)];
    hits.forEach((m, k) => {
      if (m[2] !== undefined) {
        for (const x of m[2].matchAll(/(?:public\s*\.\s*)?([a-z_][a-z0-9_]*)\s*(\([^)]*\))?\s*(?:,|cascade|restrict|$)/gi)) {
          const n = x[1].toLowerCase();
          if (x[2]) { if (!fns.delete(n + '(' + types(x[2].slice(1, -1), false) + ')')) fns.delete(n + '(' + types(x[2].slice(1, -1), true) + ')'); }
          else for (const key of [...fns.keys()]) if (key.startsWith(n + '(')) fns.delete(key);
        }
        return;
      }
      const key = m[1].toLowerCase() + '(' + types(inside(t, m.index + m[0].length - 1), true) + ')';
      const own = t.slice(m.index, k + 1 < hits.length ? hits[k + 1].index : t.length), b = /\bas\s+\u0001(\d+)\u0001/i.exec(own);
      const atomic = /\bbegin\s+atomic\b[\s\S]*/i.exec(own);
      if (b) fns.set(key, { f, body: bodies[+b[1]] }); else if (atomic) fns.set(key, { f, body: atomic[0] }); else unread.push(f + ': ' + key);
    });
  }
  return { fns, unread };
}
const bad = (list, read) => [...newest(list, read).fns].flatMap(([n, x]) => bare(x.body).map(s => `${x.f}: ${n}: ${s}`));

// the reader itself
const T = (s, n, m) => ok(bare(s).length === n, 'reader: ' + m + ': ' + JSON.stringify(bare(s)));
T('begin update public.a set b = 1; end', 1, 'a bare update');
T('begin update public.a x set b = (select c from d where e = 1); end', 1, "a WHERE inside brackets isn't its own");
T('begin update public.a set b = 1 where id; end', 0, 'an update with a WHERE');
T("begin delete from public.a; delete from public.a where id = 1; end", 1, 'a bare delete');
T("begin -- where\n update a set b = 'where; x'; end", 1, 'a WHERE in a comment or in quotes is not one');
T('with z as (update a set b = 1 returning id) select 1 from z where true', 1, 'a bare update in a WITH');
T('begin for r in update public.a set b = 1 returning id loop perform 1 from c where d; end loop; end', 1, "a loop's own WHERE isn't the update's");
T('begin for r in delete from public.a where b returning id loop perform 1; end loop; end', 0, 'a loop fed by a delete with a WHERE');
T('begin update "a" set b = 1; update only (a) set b = 1; update a as "x" set b = 1; update public . a set b = 1; update a set "where" = 1; end', 5, 'other ways to write the table');
T('begin insert into a values (1) on conflict (id) do update set b = 2; perform 1 from a for update; end', 0, 'on conflict and for update are left alone');

const F = { '1': 'create function public.f(p_a int, p_b text default null) returns void language sql as $$ update a set b = 1 $$;', '2': 'create or replace function public.f(p_a uuid) returns void language sql as $$ select 1 $$;',
  '3': 'create or replace function f(p_x integer, p_y text) returns void language sql as $$ update a set b = 1 where id $$;', '4': 'drop function if exists public.f(int, text);', '5': 'create procedure "public"."g"() language sql as $$ delete from a $$;',
  '6': "create function public.h() returns void language sql as 'delete from a'; create function public.k() returns int language sql as $$ select 1 $$;", '7': 'create function public.m() returns void language sql begin atomic update a set b = 1; end;' };
const N = l => bad(l, x => F[x]).length;
ok(N(['1']) === 1 && N(['1', '2']) === 1 && N(['1', '2', '3']) === 0 && N(['1', '2', '4']) === 0 && N(['2', '4']) === 0, 'reader: overloads are kept apart, replaced and dropped by their types');
ok(newest(['2', '4'], x => F[x]).fns.size === 1, 'reader: dropping one overload leaves the other');
ok(N(['5']) === 1 && N(['7']) === 1, 'reader: a procedure and a begin atomic body are read');
ok(newest(['6'], x => F[x]).unread.length === 1, 'reader: a body in single quotes is reported, not passed');

const all = newest(files);
ok(!all.unread.length, "a function's body it can't read: " + all.unread.join(' | '));
out.files = files.length; out.functions = all.fns.size;
ok(all.fns.size > 300 && files.includes('071_sales_texts.sql'), 'it reads the functions: ' + all.fns.size);
const now = bad(files); out.bare = now;
ok(!now.length, 'an UPDATE or DELETE with no WHERE fails through the site: ' + now.join(' | '));
const before = bad(files.filter(f => f !== '076_settings_where.sql'));
out.before_076 = before.length;
ok(before.length === 5 && ['report_texts_replies_state', 'agent_offer_settings', 'agent_offer_negotiation_setting', 'agent_offer_link_changes_default'].every(n => before.some(b => b.includes(': ' + n + '('))),
  'without 076 it finds the five: ' + before.join(' | '));
out.errs = errs; console.log(JSON.stringify(out, null, 1));
