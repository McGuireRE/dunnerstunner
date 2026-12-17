// The For-sale list's run note (onboarding/FOR-SALE-LOAD-RUN.md), after the fifth review (17 December 2026). Its scripts are taken from
// the note as written and run in a browser against invented pages shaped like Relab's (every name and street marked RB):
//   (1) PICK: clicks the one suggestion whose own text is exactly the address and suburb (a city and postcode after it allowed), and
//       answers only a count; a near miss (another suburb, a longer suburb name, an owner's name) is never clicked; two exact ones: none
//       clicked. Its answer holds no text from the page.
//   (2) HEADINGS: answers only visible h1 to h4 and tab labels that name a part of a property page, each at most 40 characters, at most
//       40 of them: never an owner's name in a heading, never a hidden one, never the page's text.
//   (3) RELAB READ: with Relab's headings renamed, a section isn't found; with the names HEADINGS gave put into H, all three are found.
//       The Listing history block never climbs into the neighbouring Sales history (a second heading stops it), and a row saying Sold
//       is left out. Its answer never holds an owner's or buyer's name.
//   (4) the note itself: no screenshots anywhere on Relab, a suggestion picked by PICK or the find tool's ref only, "Not found on Relab"
//       and "Couldn't read Relab's page" as the reasons, every stop closes the tabs, and REINZ named as not used yet.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const note = fs.readFileSync(path.join(__dirname, '..', 'FOR-SALE-LOAD-RUN.md'), 'utf8');
const errs = []; const out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
// a script from the note: the code block under its label line; its last JSON.stringify(...) is what it answers
const script = label => { const m = note.match(new RegExp('^' + label + '[^\\n]*\\n```js\\n([\\s\\S]*?)\\n```', 'm')); if (!m) throw new Error('no script ' + label); return m[1]; };
const runner = (code, swap) => { let c = code; for (const [a, b] of swap || []) { if (!c.includes(a)) throw new Error('not in script: ' + a); c = c.replace(a, b); }
  const i = c.lastIndexOf('JSON.stringify('); return `(async () => { ${c.slice(0, i)}return ${c.slice(i)} })()`; };
const OWNER = 'RB Owner Person', BUYER = 'RB Buyer Person';
const SEARCH = (sugs) => `<!doctype html><body><input aria-label="Address"><ul role="listbox">${sugs.map(s => `<li role="option"><span>${s}</span></li>`).join('')}</ul>
  <script>window.__picked = []; document.querySelectorAll('li').forEach(li => li.addEventListener('click', () => window.__picked.push(li.textContent)));</script></body>`;
const PROP = (flat) => `<!doctype html><body>
  <h1>14 RB Sample Street</h1>
  <section><h3>Owners</h3><h4>${OWNER}</h4><p>${OWNER} since 2015</p></section>
  <section><h3>Property Features</h3><div><span>Bedrooms</span><span>3</span></div><div><span>Bathrooms</span><span>1.5</span></div><div><span>Floor Area</span><span>160m²</span></div><div><span>Land Area</span><span>650m²</span></div></section>
  <section><h3>Rating Valuation</h3><div><span>Capital Value</span><span>$610,000</span></div></section>
  <h4 style="display:none">Hidden valuation note</h4>
  <h3>${'A very long heading about the property that goes on and on'}</h3>
  <div role="tablist"><button role="tab" id="histTab">History</button></div>
  <div id="hist" hidden>${flat
    ? `<h3>Listing history</h3><table><tr><td>Enquiries over $699K, listed 5 Dec 2026, RB Realty</td></tr></table><h3>Sales history</h3><table><tr><td>Sold $650,000 to ${BUYER}, Deadline</td></tr></table>`
    : `<div class="wrap"><div><h3>Listing history</h3></div><table><tr><td>Enquiries over $699K, listed 5 Dec 2026, RB Realty</td></tr><tr><td>Sold $640,000, Deadline 2019, RB Agency</td></tr></table></div>
       <div><h3>Sales history</h3><table><tr><td>Sold $650,000 to ${BUYER}, Deadline</td></tr></table></div>`}</div>
  <script>document.getElementById('histTab').addEventListener('click', () => { document.getElementById('hist').hidden = false; });</script></body>`;

(async () => {
  const b = await chromium.launch(); const p = await b.newPage();
  p.on('pageerror', e => errs.push('page error: ' + e.message));
  const PICK = script('PICK'), HEAD = script('HEADINGS'), READ = script('RELAB READ');
  const pick = (want) => runner(PICK, [["const want = '14 Sample Street, Saint Clair';", `const want = ${JSON.stringify(want)};`]]);
  // (1) PICK
  await p.setContent(SEARCH(['14 RB Sample Street, Rbother', '14 RB Sample Street, Rbvale East', OWNER + ', Rbvale', '14 RB Sample Street, Rbvale, Dunedin 9012', '114 RB Sample Street, Rbvale']));
  let r = JSON.parse(await p.evaluate(pick('14 RB Sample Street, Rbvale')));
  out.pick = { r, picked: await p.evaluate(() => window.__picked) };
  expect(r.n === 1 && Object.keys(r).join() === 'n', 'PICK answers only a count, and finds the one exact suggestion');
  expect(JSON.stringify(out.pick.picked) === JSON.stringify(['14 RB Sample Street, Rbvale, Dunedin 9012']), 'PICK clicks the exact suggestion only');
  await p.setContent(SEARCH(['14 RB Sample Street, Rbvale', '14 RB  Sample Street ,  Rbvale']));
  r = JSON.parse(await p.evaluate(pick('14 RB Sample Street, Rbvale')));
  expect(r.n === 2 && (await p.evaluate(() => window.__picked)).length === 0, 'PICK: two exact suggestions, none clicked');
  await p.setContent(SEARCH([OWNER, '15 RB Sample Street, Rbvale']));
  r = JSON.parse(await p.evaluate(pick('14 RB Sample Street, Rbvale')));
  expect(r.n === 0 && (await p.evaluate(() => window.__picked)).length === 0, 'PICK: no exact suggestion, none clicked');
  // (2) HEADINGS
  await p.setContent(PROP(false));
  const heads = JSON.parse(await p.evaluate(runner(HEAD)));
  out.headings = heads;
  expect(Array.isArray(heads) && heads.length <= 40 && heads.every(t => typeof t === 'string' && t.length <= 40), 'HEADINGS: short strings only, at most 40');
  expect(heads.includes('Property Features') && heads.includes('Rating Valuation') && heads.includes('History'), 'HEADINGS: the section names and the History tab');
  expect(!JSON.stringify(heads).includes('RB Owner') && !heads.includes('Owners') && !heads.includes('14 RB Sample Street'), 'HEADINGS: never a name, nor a heading that names no part of a property');
  expect(!heads.includes('Hidden valuation note') && !heads.some(t => /goes on/.test(t)), 'HEADINGS: never a hidden or long heading');
  // (3) RELAB READ: as written, Relab's renamed sections are not found; with HEADINGS' names, all three are
  let rd = JSON.parse(await p.evaluate(runner(READ)));
  expect(rd.found.pc === false && rd.found.cv === false, 'RELAB READ: renamed sections are not found as written');
  await p.setContent(PROP(false));
  const named = [["pc: 'Property Characteristics', cv: 'Council Valuation'", "pc: 'Property Features', cv: 'Rating Valuation'"]];
  rd = JSON.parse(await p.evaluate(runner(READ, named)));
  out.read = rd;
  expect(rd.found.pc && rd.found.cv && rd.found.lh, 'RELAB READ: the three sections found by the names HEADINGS gave');
  expect(rd.beds === '3' && rd.baths === '1.5' && rd.floor === '160m²' && rd.land === '650m²' && rd.cv === '$610,000', 'RELAB READ: the figures');
  expect(JSON.stringify(rd.listings) === JSON.stringify(['Enquiries over $699K, listed 5 Dec 2026, RB Realty']), 'RELAB READ: the current listing only (a Sold row left out, the Sales history never taken in)');
  expect(!JSON.stringify(rd).includes('RB Owner') && !JSON.stringify(rd).includes('RB Buyer'), 'RELAB READ: never a name');
  await p.setContent(PROP(true));
  rd = JSON.parse(await p.evaluate(runner(READ, named)));
  out.readFlat = rd;
  expect(!JSON.stringify(rd).includes('RB Buyer') && !(rd.listings || []).some(t => /sold/i.test(t)), 'RELAB READ: a flat History stops at the second heading, never the Sales history');
  // (4) the note's own rules
  expect(!/by sight from a\s+screenshot/.test(note) && /no screenshots at all on Relab/.test(note), 'the note: no screenshots anywhere on Relab');
  expect(/find tool/.test(note) && /"Not found on Relab"/.test(note) && /"Couldn't read Relab's page"/.test(note), 'the note: the find tool on the exact address, and the two reasons');
  expect(/portal is signed out: close the tab/.test(note) && /close the tab, tell Tim "Nothing is waiting to load\."/.test(note)
    && /Relab is signed out: close every tab this session\s+opened/.test(note) && /script that won't run\): close every tab this session opened/.test(note), 'the note: every stop closes the tabs');
  expect(/## 2\. REINZ: not used yet/.test(note) && !/REINZ or Relab/.test(note), 'the note: REINZ named as not used yet, never as searched');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash'] })); process.exit(1); });
