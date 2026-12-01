// Builds the rollback test for migration 051 (standard documents and batched document-open emails: look 9): the whole migration goes
// inside the test's DO block. Run:
//   node onboarding/tests/standard-documents-rollback.js > <file>.sql
// and execute the output against the local stand-in chain to 049, plus tests/priorities-standin.sql and 050, never on live (it raises at the
// end, so nothing is kept). (Named .js, not .test.js, so run-all.js doesn't run it.)
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '..', 'migrations', '051_standard_documents.sql'), 'utf8');
const mig = src.split('\n').filter(l => !/^-- /.test(l) && !/^--$/.test(l)).join('\n').trim().replace(/;\s*$/, '');
const cut = (from, to) => { const a = mig.indexOf(from), b = mig.indexOf(to, a + 1); if (a < 0 || b < 0) throw new Error('block not found: ' + from.slice(0, 40)); return mig.slice(a, b); };
const B1 = cut("    -- 051: a document from Tim's standard documents library", "    elsif k = 'link' and");
const B2 = cut("    -- 051: a library document: its newest version", "    elsif it->>'kind' = 'link' then");
const D2 = "declare it jsonb; items jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb; d record; sd jsonb; f text; v text;";
if (!mig.includes(D2 + ' lv int; lb bigint; lp text;')) throw new Error('declare not found');
for (const tag of ['$mig$', '$t$', '$b1$', '$b2$', '$d2$']) if (mig.includes(tag)) throw new Error('tag clash ' + tag);
process.stdout.write(fs.readFileSync(path.join(__dirname, 'standard-documents-rollback.sql'), 'utf8')
  .replace('$mig$__MIGRATION__$mig$', () => mig).replace('__B1__', () => B1).replace('__B2__', () => B2).split('__D2__').join(D2));
