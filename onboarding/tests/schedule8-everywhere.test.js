// Schedule 8 (marketing development) reaches everyone who is given the agreement (25 December 2026): the PDF emailed when everyone has signed
// and to a lawyer (notify), and what a lawyer reads online (lawyer-view). Both had fallen behind: notify made its PDFs from an older pinned
// commit, and lawyer-view passes on only the set-up it names. Invented data only.
const fs = require('fs'), path = require('path'); const FN = path.join(__dirname, '..', '..', 'fn'), rd = f => fs.readFileSync(path.join(FN, f), 'utf8');
(async () => {
  const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); }, J = JSON.stringify;
  const { lawyerConfig } = await import(path.join(FN, 'lawyer_config.ts'));
  const mdev = { buyers: [{ name: 'The weekend gardener', who: '', uses: [] }], summary: 'S', vision: 'V' };
  // before Schedule 8: exactly these, and a campaign's snapshot only
  const KEYS = ['appr', 'ask', 'askBasis', 'flat', 'thr', 'pct', 'aboveType', 'aboveAmt', 'pkg', 'custom', 'lim', 'limOn', 'admin', 'adminOn', 'start', 'method', 'methodDate', 'owners', 'title', 'approach', 'campaign', 'schedule'];
  const full = Object.fromEntries(KEYS.map(k => [k, 'x-' + k])); full.campaign = { snapshot: { a: 1 }, inner: 'private' }; full.aml = 'private'; full.notes = 'private';
  const plain = lawyerConfig(full); out.keys = Object.keys(plain).join();
  expect(out.keys === KEYS.join() && KEYS.every(k => k === 'campaign' || plain[k] === full[k]) && J(plain.campaign) === '{"snapshot":{"a":1}}', 'an agreement without it is given exactly as before: ' + out.keys);
  expect(!J(plain).includes('private'), 'and nothing of the set-up that isn\'t on the agreement');
  const w = lawyerConfig(Object.assign({}, full, { mdev })); expect(J(w.mdev) === J(mdev) && Object.keys(w).length === KEYS.length + 1, 'with it: Schedule 8 as sealed, and nothing else new');
  expect(J(lawyerConfig(null)) === '{"campaign":null,"schedule":null}', 'no set-up at all: no error');
  const lv = rd('lawyer_view.ts'), nt = rd('notify.ts');
  expect(/config: lawyerConfig\(ag\.config\)/.test(lv) && /from "\.\/lawyer_config\.ts"/.test(lv), 'lawyer-view gives what lawyerConfig names');
  expect(/import \{ makeAgreementPdf[^}]*\} from "\.\/pdfload\.ts";/.test(nt) && !/https:[^"]*\/fn\/pdf(load)?\.ts/.test(nt), 'the emailed PDFs are made by this commit\'s own code, never an older pin');
  console.log(J({ out, errs }, null, 1));
})();
