// The For-sale list's run note (onboarding/FOR-SALE-LOAD-RUN.md), after the sixth review (17 December 2026). Its scripts are taken from
// the note as written and run in a browser against invented pages shaped like Relab's (every name and street marked RB; Relab's own
// addresses are answered here by the test, nothing leaves the machine):
//   (1) LOGIN clicks the one Login link in the same tab and answers only a count; SIGNED IN answers only app, path and password;
//       ADDRESS puts the address into the one Address box with its input events and answers only boxes and set (two boxes: nothing
//       typed); OPENED answers only the path.
//   (2) PICK clicks only the one suggestion whose own text is exactly the address and suburb (a city and postcode after it allowed) and
//       answers only a count; a near miss (another suburb, a suburb after it, an owner's name) is never clicked; two exact ones: none.
//   (3) HEADINGS answers only true/false for its fixed list of names, the same keys on every page: never a heading that is a name, even
//       one holding land, property or sale (RB Sutherland, RB Heartland Property Holdings Limited, RB Salesa).
//   (4) RELAB READ: renamed sections not found as written, found by the names HEADINGS answered true; numbers only for the figures; the
//       newest listing row parsed into method, price, date and agency (an agent's name and phone, a Sold row, a mortgage row naming a
//       bank and a person, an older listing all left out); a flat History (two headings in one block) and a flat valuation on a div-heading
//       page are not found rather than read with their neighbours; a listing over 6 months old gives no listing (old true); rows with
//       no date are counted only (undated).
//   (5) no script's answer ever holds an owner's, buyer's, agent's or bank's name, or a phone number.
//   (6) the note itself: never find, read_page, get_page_text or screenshots on any Relab page, no find-tool fallback, the tab title
//       confirmed at the first real run, the reasons, every stop closes the tabs, REINZ named as not used yet.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const note = fs.readFileSync(path.join(__dirname, '..', 'FOR-SALE-LOAD-RUN.md'), 'utf8');
const errs = []; const out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
// a script from the note: the code block under its label line; its last JSON.stringify(...) is what it answers
const script = label => { const m = note.match(new RegExp('^' + label + '[^\\n]*\\n```js\\n([\\s\\S]*?)\\n```', 'm')); if (!m) throw new Error('no script ' + label); return m[1]; };
const runner = (code, swap) => { let c = code; for (const [a, b] of swap || []) { if (!c.includes(a)) throw new Error('not in script: ' + a); c = c.replace(a, b); }
  const i = c.lastIndexOf('JSON.stringify('); return `(async () => { ${c.slice(0, i)}return ${c.slice(i)} })()`; };
// dates as the page writes them (d Mon yyyy), n days ago in New Zealand
const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const iso = n => { const t = new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() - n); return t.toISOString().slice(0, 10); };
const dmy = n => { const [y, m, d] = iso(n).split('-'); return `${+d} ${MON[+m - 1]} ${y}`; };
const OWNER = 'RB Owner Person', COMPANY = 'RB Sutherland Heartland Property Holdings Limited', BUYER = 'RB Buyer Person', AGENT = 'RB Agent Person', PHONE = '027 123 4567',
  BANK = 'RB Rbland Bank Limited';
const FORBID = ['RB Owner', 'RB Buyer', 'RB Agent', 'Bank', 'Sutherland', 'Heartland', 'Holdings', 'Salesa', '027', '4567', 'RB Older', 'RB Homes', 'Mortgage', 'Robin'];
const clean = (what, r) => { const j = JSON.stringify(r); const bad = FORBID.filter(f => j.toLowerCase().includes(f.toLowerCase())); expect(!bad.length, `(5) ${what}: never a name, bank or phone: ${bad.join(', ')}`); };
const SEARCH = (sugs, boxes) => `<!doctype html><body>${'<input aria-label="Address" placeholder="Search an address">'.repeat(boxes || 1)}<input type="text" aria-label="Name"><ul role="listbox">${sugs.map(s => `<li role="option"><span>${s}</span></li>`).join('')}</ul>
  <script>window.__picked = []; window.__typed = []; document.querySelectorAll('li').forEach(li => li.addEventListener('click', () => window.__picked.push(li.textContent)));
  document.querySelectorAll('input').forEach(i => i.addEventListener('input', e => window.__typed.push([i.getAttribute('aria-label'), i.value, e.inputType || ''])));</script></body>`;
// a property page with h3 headings; flat: the History's two headings in one block
const PROP = (flat) => `<!doctype html><body>
  <h1>14 RB Sample Street</h1>
  <section><h3>Owners</h3><h4>${OWNER}</h4><p>${COMPANY} since 2015</p></section>
  <section><h3>Mortgages</h3><table><tr><td>Mortgage $450,000, ${dmy(400)}, ${BANK}, ${OWNER}</td></tr></table></section>
  <section><h3>Property Features</h3><div><span>Bedrooms</span><span>3</span></div><div><span>Bathrooms</span><span>1.5</span></div><div><span>Floor Area</span><span>160m²</span></div><div><span>Land Area</span><span>650 m²</span></div></section>
  <section><h3>Rating Valuation</h3><div><span>Capital Value</span><span>$610,000</span></div></section>
  <h3>RB Salesa</h3><h3>RB Sutherland</h3><h4>${COMPANY}</h4>
  <div role="tablist"><button role="tab" id="histTab">History</button></div>
  <div id="hist" hidden>${flat
    ? `<h3>Listing history</h3><table><tr><td>Enquiries over $699K, listed ${dmy(12)}, RB Realty Ltd</td></tr></table><h3>Sales history</h3><table><tr><td>Sold $650,000 to ${BUYER}, Deadline, ${dmy(2000)}</td></tr></table>`
    : `<div class="wrap"><div><h3>Listing history</h3></div><table>
        <tr><td>Asking price $640,000</td><td>listed ${dmy(700)}</td><td>RB Older Realty</td></tr>
        <tr><td>Enquiries over $699K</td><td>listed ${dmy(12)}</td><td>RB Realty Ltd (Licensed REAA 2008)</td><td>${AGENT} ${PHONE}</td></tr>
        <tr><td>Sold $640,000, Deadline, ${dmy(2400)}, RB Agency Ltd</td></tr>
        <tr><td>Mortgage $450,000, ${dmy(30)}, ${BANK}, ${OWNER}</td></tr></table></div>
       <div><h3>Sales history</h3><table><tr><td>Sold $650,000 to ${BUYER}, Deadline, ${dmy(2000)}</td></tr></table></div>`}</div>
  <script>document.getElementById('histTab').addEventListener('click', () => { document.getElementById('hist').hidden = false; });</script></body>`;
// a property page whose headings are styled divs; its valuation sits flat in the column beside the owners (never read with them)
const DIVS = (rows) => `<!doctype html><body><div class="col">
  <div class="card"><div class="hd">Owners</div><div>${OWNER}</div><div>${COMPANY}</div></div>
  <div class="card"><div class="hd">Property Features</div><div class="kv"><div>Bedrooms</div><div>4</div></div><div class="kv"><div>Land Area</div><div>0.1 ha</div></div><div class="kv"><div>Floor Area</div><div>RB about 200</div></div></div>
  <div class="hd">Rating Valuation</div><div class="kv"><div>Capital Value</div><div>$720,000</div></div>
  <div class="card"><div class="hd">Listing History</div>${rows}</div></div></body>`;

(async () => {
  const b = await chromium.launch(); const ctx = await b.newContext(); const p = await ctx.newPage();
  p.on('pageerror', e => errs.push('page error: ' + e.message));
  let relab = '<!doctype html><body></body>';
  await ctx.route('https://app.relab.ai/**', r => r.fulfill({ contentType: 'text/html; charset=utf-8', body: relab }));
  const S = {}; for (const k of ['LOGIN', 'SIGNED IN', 'ADDRESS', 'PICK', 'OPENED', 'HEADINGS', 'RELAB READ']) S[k] = script(k);
  const run = async (k, swap) => { const a = await p.evaluate(runner(S[k], swap)); expect(a.length < 1000, k + ': an answer under 1,000 characters: ' + a.length); const r = JSON.parse(a); clean(k, r); return r; };
  const W = "const want = '14 Sample Street, Saint Clair';", want = w => [[W, `const want = ${JSON.stringify(w)};`]];

  // ── (1) LOGIN, SIGNED IN, ADDRESS, OPENED ──
  await p.setContent(`<!doctype html><body><a href="#in" target="_blank" id="lg">Login</a><a href="#x">Log in to RB Owner Person's account</a>
    <script>window.__clicked = 0; document.getElementById('lg').addEventListener('click', e => { e.preventDefault(); window.__clicked++; });</script></body>`);
  let r = await run('LOGIN');
  out.login = [r, await p.evaluate(() => [window.__clicked, document.getElementById('lg').hasAttribute('target')])];
  expect(Object.keys(r).join() === 'n' && r.n === 1 && out.login[1][0] === 1 && out.login[1][1] === false, '(1) LOGIN: the one link clicked in this tab, only a count: ' + JSON.stringify(out.login));
  relab = `<!doctype html><title>Relab</title><body><h1>Sign in</h1><input type="email"><input type="password"><p>${OWNER}</p></body>`;
  await p.goto('https://app.relab.ai/login');
  r = await run('SIGNED IN'); out.signedOut = r;
  expect(Object.keys(r).join() === 'app,path,password' && r.app === true && r.path === '/login' && r.password === true, '(1) SIGNED IN: signed out seen: ' + JSON.stringify(r));
  relab = `<!doctype html><title>Relab</title><body>${SEARCH(['14 RB Sample Street, Rbvale'])}</body>`;
  await p.goto('https://app.relab.ai/');
  r = await run('SIGNED IN');
  expect(r.app === true && r.path === '/' && r.password === false, '(1) SIGNED IN: signed in: ' + JSON.stringify(r));
  await p.setContent(SEARCH([]));
  r = await run('ADDRESS', want('14 RB Sample Street, Rbvale')); out.address = [r, await p.evaluate(() => window.__typed)];
  expect(Object.keys(r).join() === 'boxes,set' && r.boxes === 1 && r.set === true, '(1) ADDRESS: one box, set, only boxes and set: ' + JSON.stringify(r));
  expect(JSON.stringify(out.address[1]) === JSON.stringify([['Address', '14 RB Sample Street, Rbvale', 'insertText']]), '(1) ADDRESS: the Address box only, with its input event: ' + JSON.stringify(out.address[1]));
  await p.setContent(SEARCH([], 2));
  r = await run('ADDRESS', want('14 RB Sample Street, Rbvale'));
  expect(r.boxes === 2 && r.set === false && (await p.evaluate(() => window.__typed)).length === 0, '(1) ADDRESS: two boxes, nothing typed: ' + JSON.stringify(r));
  relab = PROP(false);
  await p.goto('https://app.relab.ai/info/rb-14');
  r = await run('OPENED'); out.opened = r;
  expect(Object.keys(r).join() === 'path' && r.path === '/info/rb-14', '(1) OPENED: only the path: ' + JSON.stringify(r));

  // ── (2) PICK ──
  await p.setContent(SEARCH(['14 RB Sample Street, Rbother', '14 RB Sample Street, Rbvale East', '14 RB Sample Street, Rbvale, Rbother', OWNER + ', 14 RB Sample Street, Rbvale',
    '14 RB Sample Street, Rbvale, Dunedin 9012', '114 RB Sample Street, Rbvale']));
  r = await run('PICK', want('14 RB Sample Street, Rbvale'));
  out.pick = { r, picked: await p.evaluate(() => window.__picked) };
  expect(Object.keys(r).join() === 'n' && r.n === 1, '(2) PICK answers only a count, and finds the one exact suggestion: ' + JSON.stringify(r));
  expect(JSON.stringify(out.pick.picked) === JSON.stringify(['14 RB Sample Street, Rbvale, Dunedin 9012']), '(2) PICK clicks the exact suggestion only: ' + JSON.stringify(out.pick.picked));
  await p.setContent(SEARCH(['14 RB Sample Street, Rbvale', '14 RB  Sample Street ,  Rbvale']));
  r = await run('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 2 && (await p.evaluate(() => window.__picked)).length === 0, '(2) PICK: two exact suggestions, none clicked');
  await p.setContent(SEARCH([OWNER, '15 RB Sample Street, Rbvale', '14 RB Sample Street, Rbvale, Rbother']));
  r = await run('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 0 && (await p.evaluate(() => window.__picked)).length === 0, '(2) PICK: no exact suggestion (a suburb after it is not a city), none clicked');

  // ── (3) HEADINGS ──
  const NAMES = (S.HEADINGS.match(/const NAMES = \[([\s\S]*?)\];/) || [])[1];
  const fixed = NAMES ? NAMES.match(/'[^']+'/g).map(x => x.slice(1, -1)) : [];
  relab = PROP(false); await p.goto('https://app.relab.ai/info/rb-14');
  const h1 = await run('HEADINGS');
  expect(fixed.length >= 10 && JSON.stringify(Object.keys(h1)) === JSON.stringify(fixed) && Object.values(h1).every(v => typeof v === 'boolean'), '(3) HEADINGS: true/false for the fixed list only: ' + JSON.stringify(h1));
  expect(h1['Property Features'] && h1['Rating Valuation'] && h1.History && !h1['Property Characteristics'] && !h1['Listing History'], '(3) HEADINGS: the renamed sections, the tab; the hidden history not yet');
  expect(!fixed.some(n => /rb|sutherland|salesa|owner/i.test(n)), '(3) HEADINGS: its list names no person');
  out.headings = Object.keys(h1).filter(k => h1[k]);

  // ── (4) RELAB READ ──
  let rd = await run('RELAB READ');
  expect(rd.found.pc === false && rd.found.cv === false && rd.bedrooms === null && rd.cv === null, '(4) RELAB READ: renamed sections are not found as written: ' + JSON.stringify(rd.found));
  const h2 = await run('HEADINGS');   // after RELAB READ opened the History tab
  expect(h2['Listing History'] === true && JSON.stringify(Object.keys(h2)) === JSON.stringify(fixed), '(3) HEADINGS after the tab opened: the listing history');
  relab = PROP(false); await p.goto('https://app.relab.ai/info/rb-14');
  const named = [["pc: 'Property Characteristics', cv: 'Council Valuation'", "pc: 'Property Features', cv: 'Rating Valuation'"]];
  rd = await run('RELAB READ', named); out.read = rd;
  expect(rd.found.pc && rd.found.cv && rd.found.lh, '(4) RELAB READ: the three sections found by the names HEADINGS answered true');
  expect(rd.bedrooms === 3 && rd.bathrooms === 1.5 && rd.floor_m2 === 160 && rd.land_m2 === 650 && rd.cv === 610000, '(4) RELAB READ: the figures as numbers: ' + JSON.stringify(rd));
  expect(JSON.stringify(rd.listing) === JSON.stringify({ method: 'Enquiries over', price: 699000, listed: iso(12), agency: 'RB Realty Ltd' }) && rd.old === false && rd.undated === 0,
    '(4) RELAB READ: the newest listing parsed (never the older one, a Sold row or the mortgage; the agent and phone left out): ' + JSON.stringify(rd.listing));
  expect(rd.url === 'https://app.relab.ai/info/rb-14', '(4) RELAB READ: the page\'s own address without its query: ' + rd.url);
  expect(Object.keys(rd).sort().join() === 'bathrooms,bedrooms,cv,floor_m2,found,land_m2,listing,old,undated,url', '(4) RELAB READ: nothing else in its answer: ' + Object.keys(rd).join());
  relab = PROP(true); await p.goto('https://app.relab.ai/info/rb-14');
  rd = await run('RELAB READ', named); out.readFlat = rd;
  expect(rd.found.lh === false && rd.listing === null && rd.found.pc && rd.found.cv, '(4) a flat History (two headings in one block): not found, never read with the Sales history: ' + JSON.stringify(rd.found));
  // a div-heading page: the valuation sits flat beside the owners (not found); a row naming an agent before " - " gives no agency
  const named2 = [["pc: 'Property Characteristics', cv: 'Council Valuation'", "pc: 'Property Features', cv: 'Rating Valuation'"]];
  await p.setContent(DIVS(`<div class="r"><span>By negotiation</span><span>${dmy(20)}</span><span>${AGENT} - RB Homes</span></div><div class="r"><span>Mortgage $300,000 ${dmy(10)} ${BANK}</span></div>`));
  rd = await run('RELAB READ', named2); out.readDivs = rd;
  expect(rd.found.pc && rd.bedrooms === 4 && rd.land_m2 === 1000 && rd.floor_m2 === null, '(4) div headings: the features found, numbers only (0.1 ha as 1000 m², words left out): ' + JSON.stringify(rd));
  expect(rd.found.cv === false && rd.cv === null, '(4) div headings: a valuation flat beside the owners is not found, never read with them');
  expect(rd.found.lh && JSON.stringify(rd.listing) === JSON.stringify({ method: 'By negotiation', price: null, listed: iso(20), agency: '' }), '(4) div headings: the listing, its agency empty (an agent\'s name before " - "): ' + JSON.stringify(rd.listing));
  const h3 = await run('HEADINGS');
  expect(h3['Property Features'] && h3['Rating Valuation'] && h3['Listing History'] && JSON.stringify(Object.keys(h3)) === JSON.stringify(fixed), '(3) HEADINGS on div headings: true/false only');
  // the newest listing over 6 months old: no listing (old); rows with no date: counted only
  await p.setContent(DIVS(`<div class="r">Asking price $600,000, listed ${dmy(240)}, RB Realty Ltd</div><div class="r">Auction, listed ${dmy(900)}, RB Realty Ltd</div>`));
  rd = await run('RELAB READ', named2);
  expect(rd.listing === null && rd.old === true && rd.undated === 0, '(4) the newest listing over 6 months old: none (old): ' + JSON.stringify(rd));
  await p.setContent(DIVS(`<div class="r">Asking price $600,000, RB Realty Ltd</div>`));
  rd = await run('RELAB READ', named2);
  expect(rd.listing === null && rd.old === false && rd.undated === 1, '(4) a row with no date: counted, never filed: ' + JSON.stringify(rd));
  await p.setContent(DIVS(`<div class="r">Sold $600,000, ${dmy(20)}, RB Realty Ltd</div>`));
  rd = await run('RELAB READ', named2);
  expect(rd.listing === null && rd.old === false && rd.undated === 0, '(4) only a Sold row: no listing: ' + JSON.stringify(rd));

  // ── (6) the note's own rules ──
  expect(/Never use `find`, `read_page`, `get_page_text` or screenshots[^.]*on any Relab page/.test(note) && /no screenshots at all on Relab/.test(note), '(6) the note: never find, read_page, get_page_text or screenshots on Relab');
  expect(!/by the find tool|find tool instead|choosing\s+only a ref/.test(note) && /never the find tool/.test(note), '(6) the note: no find-tool fallback');
  expect(/tab's title after every action/.test(note) && /first real run confirms that a Relab property page's tab title holds\s+only the address/.test(note), '(6) the note: the tab title confirmed at the first real run');
  expect(/"Not found on Relab"/.test(note) && /"Couldn't read Relab's page"/.test(note) && /"No current listing on Relab"/.test(note) && /"Couldn't load:\s+why"/.test(note), '(6) the note: the reasons and how the panel shows them');
  expect(/portal is signed out: close the tab/.test(note) && /close the tab, tell Tim "Nothing is waiting to load\."/.test(note)
    && /Relab is signed out: close every tab this\s+session opened/.test(note) && /script that won't run\): close every tab this session opened/.test(note)
    && /search page has changed: close every tab this session opened/.test(note), '(6) the note: every stop closes the tabs');
  expect(/## 2\. REINZ: not used yet/.test(note) && !/REINZ or Relab/.test(note), '(6) the note: REINZ named as not used yet, never as searched');
  expect(!/\u2014/.test(note), '(6) the note: no em dashes');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash'] })); process.exit(1); });
