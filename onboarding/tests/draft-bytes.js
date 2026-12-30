// The byte test's cases (Doc signer, B1): drafts from pre-filled made-up blanks, whose bytes must stay as they were before the reader learned to fill an empty one.
// Prints { case: [the sha-256 of what was planned, the sha-256 of the drafted PDF] }. tests/draft-core.test.js compares them with the ones kept there, which were made with
// draft-core.js as it was at 7bc8095b. Run with another draft-core.js: node onboarding/tests/draft-bytes.js <path>
const path = require('path'), { createHash } = require('crypto'), sha = b => createHash('sha256').update(b).digest('hex');
const SB = require('./synthetic-blank.js'), PDFLib = require('/opt/npm-tools/node_modules/pdf-lib');
const TERMS = [{ key: 'deposit_nzret', kind: 'printed', clause: '21.2', title: 'Deposit to NZRET (21.2)', rule: { when: { kiwisaver: false }, strike_when_unused: true }, position: 10 }, { key: 'deposit_kiwisaver', kind: 'printed', clause: '21.3', title: 'KiwiSaver deposit (21.3)', rule: { when: { kiwisaver: true }, strike_when_unused: true }, position: 11 },
  { key: 'lawyer_approval', kind: 'printed', clause: '22.0', title: 'Lawyer\'s approval', rule: { when: { condition: 'lawyer' }, strike_when_unused: true }, position: 12 }, { key: 'electrical', kind: 'further_term', title: 'Electrical report', wording: 'Made-up electrical words {timing}.', rule: { when: { condition: 'electrical' } }, position: 20 }];
const DET = { email: 'ana.own@buyer.example', phone: '021 999 8888', price: 655000, settlement: { kind: 'relative', days: 20 }, kiwisaver: false, nominee: false, conditions: [{ key: 'finance', days: 10 }, { key: 'electrical', days: 5 }], chattels_add: [], chattels_exclude: ['Stove'], gst_registered: false,
  purchasers: [{ first: 'Ana', last: 'Testbuyer', email: 'ana.p@buyer.example', phone: '022 777 6666' }, { first: 'Bo', last: 'Testbuyer', email: '', phone: '' }], lawyer: { firm: 'Synthetic Law', person: 'Pat Solicitor', email: 'pat@synthlaw.example', phone: '03 477 1234' } };
const CASES = { plain: [{}, {}], appendix: [{ ftAppendix: true, printedTerms: true, clause22: false }, { kiwisaver: true, entity: 'Testbuyer Family Trust', conditions: [{ key: 'lawyer', days: 5 }] }], 'no lawyer printed': [{ vendorLawyer: false, twoLineSettlement: true }, {}] };
// extra: what else goes to planDraft (a property block changes nothing on a pre-filled blank)
async function run(D, extra) {
  const pdfjs = await import('/opt/npm-tools/node_modules/pdfjs-dist/legacy/build/pdf.mjs'), out = {};
  for (const [k, [o, d]] of Object.entries(CASES)) { const blank = await SB.make(o), map = D.buildMap(await D.readPages(pdfjs, blank)), x = extra ? extra(map, k, Object.assign({}, DET, d)) : {};
    const plan = D.planDraft(Object.assign({ details: Object.assign({}, DET, d), map, numbering: map.numbering, terms: TERMS, clauses: {}, edits: { extra_terms: ['Made-up extra words'] }, today: '2026-11-24', province: 'otago', parties: [{ who: 'a vendor', email: 'v@vendor.example', phone: '021 000 1111' }],
      vendorLawyer: k === 'no lawyer printed' ? { firm: 'Held Law', person: 'Hel Dlaw', email: 'h@held.example', phone: '', source: 'the file' } : null }, x));
    const r = await D.renderDraft(PDFLib, blank, plan, { title: 'Draft agreement: test' }); out[k] = [sha(JSON.stringify(extra ? plan.items : [plan.items, plan.needs])), sha(r.bytes)]; }
  return out;
}
module.exports = { run };
if (require.main === module) { const say = console.log; console.log = () => { }; console.warn = () => { }; run(require(path.resolve(process.argv[2] || path.join(__dirname, '..', 'src', 'draft-core.js')))).then(r => say(JSON.stringify(r, null, 1)), e => { say(e); process.exit(1); }); }
