// Builds the rollback test for migration 063 (Lead photos and documents, part 2: a buyer's files with the person, and picking the card
// picture): the whole migration goes inside the test's DO block, exactly as the file has it (comments too, so each stored function body
// can be compared with the file's by md5). Run:
//   node onboarding/tests/person-files-rollback.js > <file>.sql
// and execute the output against the local stand-in chain with 061 applied (tests/leads-standin.sql says how the chain is built; then
// 058, 059, 060, tests/several-leads-standin.sql, 061), or, for the master builder's practice run, on live with execute_sql as the owner
// (it raises at the end, so nothing is kept, and nothing sends email). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const M = path.join(__dirname, '..', 'migrations');
const mig = fs.readFileSync(path.join(M, '063_person_files.sql'), 'utf8');
for (const tag of ['$mig$', '$t$', '$j$', '$f$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
const md5 = s => crypto.createHash('md5').update(s, 'utf8').digest('hex');
// the body between a function's dollar marks, the last time a file defines it
const bodyOf = (text, name) => {
  const re = new RegExp('create or replace function public\\.' + name + '\\(', 'gi'); let m, at = -1;
  while ((m = re.exec(text))) at = m.index;
  if (at < 0) throw new Error(name + ' is not in the file');
  const s = text.indexOf('$$', at) + 2, e = text.indexOf('$$', s); return text.slice(s, e);
};
// the five functions 063 replaces, and the file that holds the body each was written from (the live body, checked by md5 in the test)
const FROM = { guard_property_document: '016_property_repository.sql', log_property_document: '016_property_repository.sql', agent_repo_add: '016_property_repository.sql',
  lead_person_join: '061_several_leads.sql', agent_leads: '061_several_leads.sql' };
// the lines each live body loses, each replaced in 063 by a marked line: agent_repo_add's key check (the same line twice) and the seven
// lines of log_property_document that write to the store's record (they gain contact_id); the other three only gain lines
const ev = l => /insert into public\.property_document_events \(property_id, document_id, actor, kind/.test(l), val = l => l.startsWith("    values (new.property_id, new.id, who, 'added'");
const LOSES = { agent_repo_add: [l => l === "    if ex.property_id <> p_property then raise exception 'That item is filed on another property'; end if;"],
  log_property_document: [ev, val, ev, ev, ev, ev, ev] };
const bodies = {}, stripped = {}, removed = {}, was = {};
for (const n of Object.keys(FROM)) {
  const now = bodyOf(mig, n), old = bodyOf(fs.readFileSync(path.join(M, FROM[n]), 'utf8'), n), nowLines = new Set(now.split('\n'));
  bodies[n] = md5(now); was[n] = md5(old);
  // without the lines marked 063 the new body is the old one without the lines 063 changed
  stripped[n] = md5(now.split('\n').filter(l => !l.includes('-- 063')).join('\n'));
  removed[n] = [...new Set(old.split('\n').filter(l => !nowLines.has(l)))];
  const oldLeft = old.split('\n').filter(l => nowLines.has(l)).join('\n');
  if (md5(oldLeft) !== stripped[n]) throw new Error(n + ': a changed line is not marked 063, or lines were moved');
  // (review) and the only lines a live body may lose are the ones named here: nothing else can be dropped without this failing
  const lost = LOSES[n] || [];
  if (removed[n].length !== lost.length || removed[n].some(l => !lost.some(t => t(l)))) throw new Error(n + ': loses lines 063 is not meant to change: ' + JSON.stringify(removed[n]));
}
if (process.argv[2] === '--md5') { console.log(JSON.stringify({ bodies, was, without063: stripped, removed }, null, 1)); process.exit(0); }
const J = o => '$j$' + JSON.stringify(o) + '$j$';
process.stdout.write(fs.readFileSync(path.join(__dirname, 'person-files-rollback.sql'), 'utf8').replace('$mig$__MIGRATION__$mig$', () => '$mig$' + mig + '$mig$')
  .replace('$j$__BODIES__$j$', () => J(bodies)).replace('$j$__STRIPPED__$j$', () => J(stripped)).replace('$j$__REMOVED__$j$', () => J(removed)).replace('$j$__WAS__$j$', () => J(was)));
