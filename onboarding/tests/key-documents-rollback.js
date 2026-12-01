// Builds the rollback test for migration 049 (Key documents: look 7): the whole migration goes inside the test's DO block. Run:
//   node onboarding/tests/key-documents-rollback.js > <file>.sql
// and execute the output against the local stand-in chain (tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to
// 048), never on live (it raises at the end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '049_key_documents.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
// the blocks 049 adds to each replaced function, word for word, so the test can take them out again and compare with 047's and 048's
const cut = (from, to) => { const a = mig.indexOf(from), b = mig.indexOf(to, a + 1); if (a < 0 || b < 0) throw new Error('block not found: ' + from.slice(0, 40)); return mig.slice(a, b); };
const B1 = cut("    -- 049: Key documents: each item's id", "    else null end;");
const B2 = cut("  -- 049: Key documents (Tim, 1 December 2026", "  -- the figures: each range");
const B3 = cut("  -- 049: Key documents, frozen as they are now", "  -- the shown comparables, the vendor's fields only");
const B4 = cut("  -- 049: Key documents: a template holds", "  if p ? 'header' then");
const COLD = "(select coalesce(jsonb_agg(s - 'url' - 'asset' - 'photos' - 'clip'), '[]'::jsonb) from jsonb_array_elements(secs) s)";
const CNEW = "(select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s)";
if (!mig.includes(CNEW)) throw new Error('contact block not found');
for (const tag of ['$mig$', '$t$', '$b1$', '$b2$', '$b3$', '$b4$', '$cn$', '$co$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'key-documents-rollback.sql'), 'utf8')
  .replace('$mig$__MIGRATION__$mig$', () => mig).replace('__B1__', () => B1).replace('__B2__', () => B2).replace('__B3__', () => B3).replace('__B4__', () => B4)
  .replace('__COLD__', () => COLD).replace('__CNEW__', () => CNEW));
