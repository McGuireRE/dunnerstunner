// The For-sale list's run note (onboarding/FOR-SALE-LOAD-RUN.md), after the eighth review (17 December 2026). Its scripts are taken
// from the note as written and run in a browser against invented pages shaped like Relab's (every name and street marked RB; Relab's
// own addresses are answered here by the test, nothing leaves the machine):
//   (1) LOGIN clicks the one visible Login link in the same tab and answers only a count; SIGNED IN answers only true/false (app, login,
//       password), never the path; ADDRESS puts the address into the one visible Address box with its input events and answers only
//       boxes and set (two boxes: nothing typed; a hidden one not counted); OPENED answers only true/false (info, locked, full), info
//       only for /info/ and a UUID (never a name slug).
//   (2) PICK clicks only the one visible suggestion whose whole option ([role=option] or li) reads exactly the address and suburb (a
//       city and postcode after it allowed), only with the title lock and navigation guard in place, and answers only a count, locked
//       and full; a near miss (another suburb, a suburb after it, an owner's name, an option with the owner's name beside the address,
//       an address outside any option) is never clicked; two exact ones: none; a hidden one not counted.
//   (3) HEADINGS answers only true/false for its fixed list of names, the same keys on every page: never a heading that is a name, even
//       one holding land, property or sale (RB Sutherland, RB Heartland Property Holdings Limited, RB Salesa); a hidden name is false.
//   (4) RELAB READ: renamed sections not found as written, found by the names HEADINGS answered true; numbers only for the figures; the
//       newest listing row parsed into method, price, date and agency (an agent's name and phone, a Sold row, a mortgage row naming a
//       bank and a person, an older listing all left out); a flat History (two headings in one block) and a flat valuation on a div-heading
//       page are not found rather than read with their neighbours; a listing over 6 months old gives no listing (old true); rows with
//       no date are counted (undated) and then no listing is taken, an old dated row and a newer undated one included; hidden rows and
//       hidden text never read.
//   (5) no script's answer ever holds an owner's, buyer's, agent's or bank's name, or a phone number.
//   (6) the agency is only ever a canonical name from the note's BRANDS list, or empty, and only when the brand fills its own piece of
//       text (Relab's "<agency> (Licensed: REAA 2008) - <a person>" layout included): the seventh and eighth reviews' pages (a person's
//       name with a brand, "Vendor Ray White", "Ray White-Zzsmith", "Mike Pero (owner)", a person's "Realty Group", lower-case
//       "professionals" or "one agency", a bank, a brand inside a sentence, a hidden span, two brands) never give page text.
//   (7) TITLE LOCK: on a page shaped like Relab's search page, picking a suggestion that sets document.title, rewrites the <title> text,
//       replaces the <title> element and adds one to the body: the tab's title stays "Relab"; PICK refuses without the lock; a
//       suggestion that is a plain link (a fresh page load, even with target=_blank) is stopped by the guard (full true, no new tab, the
//       title "Relab"); a replaced <html> and document.write keep "Relab"; the History tab as a link is stopped too; a fresh page load
//       shows as locked false; the browser's own navigation is never stopped.
//   (8) the waits are inside the scripts (SIGNED IN, PICK, OPENED start with one).
//   (9) the note itself: never find, read_page, get_page_text or screenshots on any Relab page, never the computer tool on Relab, waiting
//       included; Tim asked first to close other Relab tabs; the run starts only with no other session on Relab, by tab addresses only;
//       it starts at app.relab.ai; what was seen on Relab and the accepted assumptions; the title rule and the guard; the retry rule;
//       the reasons ("Relab's page has changed", never "Couldn't read Relab's page"); every stop closes the tabs; REINZ not used yet.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const note = fs.readFileSync(path.join(__dirname, '..', 'FOR-SALE-LOAD-RUN.md'), 'utf8');
const errs = []; const out = {};
const expect = (c, m) => { if (!c) errs.push(m); };
// a script from the note: the code block under its label line; its last JSON.stringify(...) is what it answers
const script = label => { const m = note.match(new RegExp('^' + label + '[^\\n]*\\n```js\\n([\\s\\S]*?)\\n```', 'm')); if (!m) throw new Error('no script ' + label); return m[1]; };
// the wait at a script's top (checked in (8)) is left out here, so the test runs quickly
const WAIT = /^await new Promise\(r => setTimeout\(r, ([0-9]+)\)\);[^\n]*\n/;
const runner = (code, swap) => { let c = code.replace(WAIT, ''); for (const [a, b] of swap || []) { if (!c.includes(a)) throw new Error('not in script: ' + a); c = c.replace(a, b); }
  const i = c.lastIndexOf('JSON.stringify('); return `(async () => { ${c.slice(0, i)}return ${c.slice(i)} })()`; };
// dates as the page writes them (d Mon yyyy), n days ago in New Zealand
const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const iso = n => { const t = new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() - n); return t.toISOString().slice(0, 10); };
const dmy = n => { const [y, m, d] = iso(n).split('-'); return `${+d} ${MON[+m - 1]} ${y}`; };
const OWNER = 'RB Owner Person', COMPANY = 'RB Sutherland Heartland Property Holdings Limited', BUYER = 'RB Buyer Person', AGENT = 'RB Agent Person', PHONE = '027 123 4567',
  BANK = 'RB Rbland Bank Limited';
const FORBID = ['RB Owner', 'RB Buyer', 'RB Agent', 'Bank', 'Sutherland', 'Heartland', 'Holdings', 'Salesa', '027', '4567', 'RB Older', 'RB Homes', 'Mortgage', 'Robin',
  'RB Jane', 'RB John', 'Mary', 'Smith', 'Westpac', 'Listed by', 'Vendor', 'Licensed', 'RB Realty', 'RB Hidden', 'Zz', 'owner'];
const clean = (what, r) => { const j = JSON.stringify(r); const bad = FORBID.filter(f => j.toLowerCase().includes(f.toLowerCase())); expect(!bad.length, `(5) ${what}: never a name, bank or phone: ${bad.join(', ')}`); };
const HIDE = 'style="display:none"';
// a property page's path: /info/ and a UUID, as Relab's (invented)
const U = '0b0b0b0b-1414-4b14-8b14-0000000000a4', INFO = '/info/' + U;
const SEARCH = (sugs, boxes, extra) => `<!doctype html><title>Relab</title><body>${'<input aria-label="Address" placeholder="Search an address">'.repeat(boxes || 1)}<input type="text" aria-label="Name">${extra || ''}<ul role="listbox">${sugs.map(s => `<li role="option"><span>${s}</span></li>`).join('')}</ul>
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
    ? `<h3>Listing history</h3><table><tr><td>Enquiries over $699K, listed ${dmy(12)}, Harcourts Rbvale</td></tr></table><h3>Sales history</h3><table><tr><td>Sold $650,000 to ${BUYER}, Deadline, ${dmy(2000)}</td></tr></table>`
    : `<div class="wrap"><div><h3>Listing history</h3></div><table>
        <tr><td>Asking price $640,000</td><td>listed ${dmy(700)}</td><td>RB Older Realty</td></tr>
        <tr><td>Enquiries over $699K</td><td>listed ${dmy(12)}</td><td>Harcourts Rbvale (Licensed REAA 2008)</td><td>${AGENT} ${PHONE}</td></tr>
        <tr><td>Sold $640,000, Deadline, ${dmy(2400)}, Ray White Rbvale</td></tr>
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
  const S = {}; for (const k of ['LOGIN', 'SIGNED IN', 'TITLE LOCK', 'ADDRESS', 'PICK', 'OPENED', 'HEADINGS', 'RELAB READ']) S[k] = script(k);
  const run = async (k, swap) => { const a = await p.evaluate(runner(S[k], swap)); expect(a.length < 1000, k + ': an answer under 1,000 characters: ' + a.length); const r = JSON.parse(a); clean(k, r); return r; };
  const W = "const want = '14 Sample Street, Saint Clair';", want = w => [[W, `const want = ${JSON.stringify(w)};`]];
  const bools = r => Object.values(r).every(v => typeof v === 'boolean');

  // ── (8) the waits inside the scripts ──
  for (const k of ['SIGNED IN', 'PICK', 'OPENED']) { const m = WAIT.exec(S[k]); expect(m && +m[1] >= 2000, `(8) ${k} starts with its own wait (2 seconds or more): ` + (m ? m[1] : 'none')); }
  out.waits = ['SIGNED IN', 'PICK', 'OPENED'].map(k => (WAIT.exec(S[k]) || [])[1]);

  // ── (1) LOGIN, SIGNED IN, ADDRESS, OPENED ──
  await p.setContent(`<!doctype html><body><a href="#in" ${HIDE}>Login</a><a href="#in" style="visibility:hidden">Log in</a><a href="#in" target="_blank" id="lg">Login</a><a href="#x">Log in to RB Owner Person's account</a>
    <script>window.__clicked = 0; document.getElementById('lg').addEventListener('click', e => { e.preventDefault(); window.__clicked++; });</script></body>`);
  let r = await run('LOGIN');
  out.login = [r, await p.evaluate(() => [window.__clicked, document.getElementById('lg').hasAttribute('target')])];
  expect(Object.keys(r).join() === 'n' && r.n === 1 && out.login[1][0] === 1 && out.login[1][1] === false, '(1) LOGIN: the one visible link clicked in this tab (hidden ones not counted), only a count: ' + JSON.stringify(out.login));
  relab = `<!doctype html><title>Relab</title><body><h1>Sign in</h1><input type="email"><input type="password"><p>${OWNER}</p></body>`;
  await p.goto('https://app.relab.ai/login');
  r = await run('SIGNED IN'); out.signedOut = r;
  expect(Object.keys(r).join() === 'app,login,password' && bools(r) && r.app === true && r.login === true && r.password === true, '(1) SIGNED IN: signed out seen, true/false only: ' + JSON.stringify(r));
  relab = `<!doctype html><title>Relab</title><body><h1>Welcome</h1><input type="password" ${HIDE}></body>`;
  await p.goto('https://app.relab.ai/auth/sign-in');
  r = await run('SIGNED IN');
  expect(r.login === true && r.password === false, '(1) SIGNED IN: a sign-in path seen; a hidden password box not counted: ' + JSON.stringify(r));
  relab = `<!doctype html><title>Relab</title><body>${SEARCH(['14 RB Sample Street, Rbvale'])}</body>`;
  await p.goto('https://app.relab.ai/');
  r = await run('SIGNED IN');
  expect(r.app === true && r.login === false && r.password === false && bools(r), '(1) SIGNED IN: signed in: ' + JSON.stringify(r));
  expect(!/path:/.test(S['SIGNED IN']) && !/path:/.test(S.OPENED), '(1) SIGNED IN and OPENED never answer the path');
  await p.setContent(SEARCH([], 1, `<input aria-label="Address" ${HIDE}>`));
  r = await run('ADDRESS', want('14 RB Sample Street, Rbvale')); out.address = [r, await p.evaluate(() => window.__typed)];
  expect(Object.keys(r).join() === 'boxes,set' && r.boxes === 1 && r.set === true, '(1) ADDRESS: one visible box (a hidden one not counted), set, only boxes and set: ' + JSON.stringify(r));
  expect(JSON.stringify(out.address[1]) === JSON.stringify([['Address', '14 RB Sample Street, Rbvale', 'insertText']]), '(1) ADDRESS: the Address box only, with its input event: ' + JSON.stringify(out.address[1]));
  await p.setContent(SEARCH([], 2));
  r = await run('ADDRESS', want('14 RB Sample Street, Rbvale'));
  expect(r.boxes === 2 && r.set === false && (await p.evaluate(() => window.__typed)).length === 0, '(1) ADDRESS: two boxes, nothing typed: ' + JSON.stringify(r));
  relab = PROP(false);
  await p.goto('https://app.relab.ai' + INFO);
  r = await run('OPENED'); out.opened = r;
  expect(Object.keys(r).join() === 'info,locked,full' && r.info === true && r.locked === false && r.full === false && bools(r), '(1) OPENED: true/false only (a page loaded afresh: no lock): ' + JSON.stringify(r));
  await p.goto('https://app.relab.ai/search/rb-14');
  r = await run('OPENED');
  expect(r.info === false, '(1) OPENED: not a property page: ' + JSON.stringify(r));
  // a property path that is a name slug, not a UUID: not a property page, and RELAB READ files no url
  await p.goto('https://app.relab.ai/info/rb-owner-person-14-rb-sample-street');
  r = await run('OPENED');
  expect(r.info === false, '(1) OPENED: /info/ and a name slug is not a property page (a UUID only): ' + JSON.stringify(r));
  r = await run('RELAB READ'); out.slugUrl = r.url;
  expect(r.url === null, '(1) RELAB READ: no url from a path that is not /info/ and a UUID: ' + r.url);

  // ── (2) PICK ──
  const lockAnd = async (k, swap) => { const l = await run('TITLE LOCK'); expect(Object.keys(l).join() === 'locked' && l.locked === true, '(7) TITLE LOCK answers only locked true: ' + JSON.stringify(l)); return run(k, swap); };
  await p.setContent(SEARCH(['14 RB Sample Street, Rbother', '14 RB Sample Street, Rbvale East', '14 RB Sample Street, Rbvale, Rbother', OWNER + ', 14 RB Sample Street, Rbvale',
    '14 RB Sample Street, Rbvale, Dunedin 9012', '114 RB Sample Street, Rbvale']));
  r = await run('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 1 && r.locked === false && (await p.evaluate(() => window.__picked)).length === 0, '(2) PICK without the title lock: nothing clicked: ' + JSON.stringify(r));
  r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
  out.pick = { r, picked: await p.evaluate(() => window.__picked) };
  expect(Object.keys(r).join() === 'n,locked,full' && r.n === 1 && r.locked === true && r.full === false, '(2) PICK answers only a count, locked and full, and finds the one exact suggestion: ' + JSON.stringify(r));
  expect(JSON.stringify(out.pick.picked) === JSON.stringify(['14 RB Sample Street, Rbvale, Dunedin 9012']), '(2) PICK clicks the exact suggestion only: ' + JSON.stringify(out.pick.picked));
  await p.setContent(SEARCH(['14 RB Sample Street, Rbvale', '14 RB  Sample Street ,  Rbvale']));
  r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 2 && (await p.evaluate(() => window.__picked)).length === 0, '(2) PICK: two exact suggestions, none clicked');
  await p.setContent(SEARCH([OWNER, '15 RB Sample Street, Rbvale', '14 RB Sample Street, Rbvale, Rbother']));
  r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 0 && (await p.evaluate(() => window.__picked)).length === 0, '(2) PICK: no exact suggestion (a suburb after it is not a city), none clicked');
  // a hidden exact suggestion is not counted; a visible one with a hidden name inside it is matched on its visible text
  await p.setContent(SEARCH([`14 RB Sample Street, Rbvale<span ${HIDE}> ${OWNER}</span>`], 1, `<ul><li role="option" ${HIDE}>14 RB Sample Street, Rbvale</li></ul>`));
  r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 1 && (await p.evaluate(() => window.__picked)).length === 1, '(2) PICK: the hidden suggestion not counted, the visible one picked: ' + JSON.stringify(r));
  // the whole option must read the address: an owner's result with the address beside the name, or "Owner" after it, is never counted;
  // an exact address outside any [role=option] or li is not a suggestion
  await p.setContent(SEARCH([`<b>${OWNER}</b><div>14 RB Sample Street, Rbvale</div>`, '<span>14 RB Sample Street, Rbvale</span> <i>Owner</i>'], 1, '<div class="x"><span>14 RB Sample Street, Rbvale</span></div>'));
  r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 0 && (await p.evaluate(() => window.__picked)).length === 0, '(2) PICK: an option with other words (an owner), or no option at all: none counted, none clicked: ' + JSON.stringify(r));
  await p.setContent(SEARCH([`<b>${OWNER}</b><div>14 RB Sample Street, Rbvale</div>`, '<span>14 RB Sample Street, Rbvale</span>']));
  r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 1 && JSON.stringify(await p.evaluate(() => window.__picked)) === JSON.stringify(['14 RB Sample Street, Rbvale']), '(2) PICK: the property\'s own option picked, never the owner\'s: ' + JSON.stringify(r));

  // ── (7) TITLE LOCK on a page shaped like Relab's search page: picking changes the title every way a page can ──
  relab = SEARCH(['14 RB Sample Street, Rbvale']).replace('</body>', `<script>document.querySelector('li').addEventListener('click', () => {
      history.pushState({}, '', '${INFO}'); document.title = '14 RB Sample Street | ${OWNER}';
      document.querySelector('title').textContent = '${OWNER} again';
      setTimeout(() => { const t = document.createElement('title'); t.textContent = '${BUYER} title'; document.querySelector('title').replaceWith(t); }, 30);
      setTimeout(() => { const t = document.createElement('title'); t.textContent = '${AGENT} body title'; document.body.prepend(t); document.title = '${OWNER} later'; }, 60);
      setTimeout(() => { document.head.innerHTML = '<title>${OWNER} head</title>'; }, 90);
      document.body.insertAdjacentHTML('beforeend', '<p>${OWNER}</p>'); });</script></body>`);
  await p.goto('https://app.relab.ai/');
  const titles = [];
  r = await lockAnd('ADDRESS', want('14 RB Sample Street, Rbvale'));
  r = await run('PICK', want('14 RB Sample Street, Rbvale'));
  expect(r.n === 1 && r.locked === true, '(7) PICK with the lock: clicked: ' + JSON.stringify(r));
  for (let i = 0; i < 8; i++) { titles.push(await p.title()); await p.waitForTimeout(25); }
  out.titles = [...new Set(titles)];
  expect(out.titles.length === 1 && out.titles[0] === 'Relab', '(7) the tab title stays "Relab" after the property page opens: ' + JSON.stringify(out.titles.map(t => t.replace(/RB [A-Z][a-z]+ Person/g, 'a name'))));
  r = await run('OPENED'); out.openedLocked = r;
  expect(r.info === true && r.locked === true, '(7) OPENED: a property page, the lock still in place: ' + JSON.stringify(r));
  await p.goto('https://app.relab.ai' + INFO);
  r = await run('OPENED');
  expect(r.locked === false && r.full === false, '(7) OPENED: a page loaded afresh by the browser shows as locked false (the note then stops on any title but an address or "Relab"): ' + JSON.stringify(r));

  // ── (7) the navigation guard: a suggestion that is a plain link (a fresh page load, here also target=_blank) is stopped ──
  const PROPPAGE = PROP(false).replace('<body>', `<title>14 RB Sample Street | ${OWNER}</title><body>`);
  const loads = []; const pages0 = ctx.pages().length;
  p.on('request', q => { if (q.isNavigationRequest()) loads.push(new URL(q.url()).pathname); });
  for (const [k, sug] of [['same tab', `<a href="${INFO}">14 RB Sample Street, Rbvale</a>`], ['new tab', `<a href="${INFO}" target="_blank"><span>14 RB Sample Street, Rbvale</span></a>`]]) {
    relab = SEARCH([sug]); await p.goto('https://app.relab.ai/'); loads.length = 0;
    const sub = relab; relab = PROPPAGE;
    r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale')); await p.waitForTimeout(300);
    const st = await p.evaluate(() => [location.pathname, document.title, [...document.querySelectorAll('a')].some(a => a.hasAttribute('target'))]);
    out['guard ' + k] = [r, st, loads.slice(), ctx.pages().length - pages0];
    expect(r.n === 1 && r.locked === true && r.full === true, `(7) guard, ${k}: PICK answers full true (the fresh page load stopped): ` + JSON.stringify(r));
    expect(st[0] === '/' && st[1] === 'Relab' && st[2] === false && loads.length === 0 && ctx.pages().length === pages0,
      `(7) guard, ${k}: the tab stays on the search page, its title "Relab", no target left, no page loaded, no new tab: ` + JSON.stringify([st[0], st[2], loads, ctx.pages().length - pages0]));
    expect((await p.title()) === 'Relab', `(7) guard, ${k}: the tab's title "Relab"`);
    r = await run('OPENED');
    expect(r.info === false && r.locked === true && r.full === true, `(7) guard, ${k}: OPENED answers full true, not a property page: ` + JSON.stringify(r));
    relab = sub;
  }
  // the browser's own navigation (the run's navigate) is never stopped by the guard
  relab = PROP(false); await p.goto('https://app.relab.ai' + INFO);
  expect(new URL(p.url()).pathname === INFO, '(7) guard: the browser\'s own navigation still goes through: ' + new URL(p.url()).pathname);
  // a replaced <html> and document.write after the lock: the title stays "Relab"
  for (const [k, js] of [['replaced <html>', `history.pushState({}, '', '${INFO}'); const h = document.createElement('html'); h.innerHTML = '<head><title>${OWNER} home</title></head><body>x</body>'; document.replaceChild(h, document.documentElement);`],
    ['document.write', `setTimeout(() => { document.open(); document.write('<title>${OWNER} written</title><p>x</p>'); document.close(); }, 10);`]]) {
    relab = SEARCH(['14 RB Sample Street, Rbvale']).replace('</body>', `<script>document.querySelector('li').addEventListener('click', () => { ${js} });</script></body>`);
    await p.goto('https://app.relab.ai/');
    r = await lockAnd('PICK', want('14 RB Sample Street, Rbvale'));
    const tt = []; for (let i = 0; i < 6; i++) { tt.push(await p.title()); await p.waitForTimeout(25); }
    expect(r.n === 1 && [...new Set(tt)].join() === 'Relab', `(7) TITLE LOCK, ${k}: the title stays "Relab": ` + JSON.stringify([...new Set(tt)].map(t => t.replace(/RB [A-Z][a-z]+ Person/g, 'a name'))));
  }
  // the History tab as a link to a fresh page: stopped (full true), the title "Relab", nothing read from the other page
  relab = PROP(false).replace('<button role="tab" id="histTab">History</button>', `<a role="tab" id="histTab" href="${INFO}/history" target="_blank">History</a>`);
  await p.goto('https://app.relab.ai' + INFO); loads.length = 0;
  const named0 = [["pc: 'Property Characteristics', cv: 'Council Valuation'", "pc: 'Property Features', cv: 'Rating Valuation'"]];
  relab = PROPPAGE;
  r = await lockAnd('RELAB READ', named0); await p.waitForTimeout(200); out.historyLink = [r.full, r.locked, r.found, loads.slice()];
  expect(r.full === true && r.locked === true && loads.length === 0 && (await p.title()) === 'Relab' && ctx.pages().length === pages0,
    '(7) guard: the History tab as a link is stopped (full true: the note files "Relab\'s page has changed"), no page loaded, the title "Relab": ' + JSON.stringify(out.historyLink));
  // RELAB READ without the lock never clicks the History tab
  relab = PROP(false); await p.goto('https://app.relab.ai' + INFO);
  r = await run('RELAB READ', named0);
  expect(r.locked === false && r.full === false && r.found.lh === false && (await p.evaluate(() => document.getElementById('hist').hidden)) === true,
    '(7) RELAB READ without the lock: the History tab not clicked (locked false): ' + JSON.stringify([r.locked, r.found]));

  // ── (3) HEADINGS ──
  const NAMES = (S.HEADINGS.match(/const NAMES = \[([\s\S]*?)\];/) || [])[1];
  const fixed = NAMES ? NAMES.match(/'[^']+'/g).map(x => x.slice(1, -1)) : [];
  relab = PROP(false).replace('<h1>', `<h2 ${HIDE}>Council Valuation</h2><h1>`); await p.goto('https://app.relab.ai' + INFO);
  const h1 = await run('HEADINGS');
  expect(fixed.length >= 10 && JSON.stringify(Object.keys(h1)) === JSON.stringify(fixed) && bools(h1), '(3) HEADINGS: true/false for the fixed list only: ' + JSON.stringify(h1));
  expect(h1['Property Features'] && h1['Rating Valuation'] && h1.History && !h1['Property Characteristics'] && !h1['Listing History'], '(3) HEADINGS: the renamed sections, the tab; the hidden history not yet');
  expect(h1['Council Valuation'] === false, '(3) HEADINGS: a hidden name is false');
  expect(!fixed.some(n => /rb|sutherland|salesa|owner/i.test(n)), '(3) HEADINGS: its list names no person');
  out.headings = Object.keys(h1).filter(k => h1[k]);

  // ── (4) RELAB READ ──
  relab = PROP(false); await p.goto('https://app.relab.ai' + INFO);
  let rd = await lockAnd('RELAB READ');
  expect(rd.found.pc === false && rd.found.cv === false && rd.bedrooms === null && rd.cv === null, '(4) RELAB READ: renamed sections are not found as written: ' + JSON.stringify(rd.found));
  const h2 = await run('HEADINGS');   // after RELAB READ opened the History tab
  expect(h2['Listing History'] === true && JSON.stringify(Object.keys(h2)) === JSON.stringify(fixed), '(3) HEADINGS after the tab opened: the listing history');
  relab = PROP(false); await p.goto('https://app.relab.ai' + INFO);
  const named = [["pc: 'Property Characteristics', cv: 'Council Valuation'", "pc: 'Property Features', cv: 'Rating Valuation'"]];
  rd = await lockAnd('RELAB READ', named); out.read = rd;
  expect(rd.found.pc && rd.found.cv && rd.found.lh, '(4) RELAB READ: the three sections found by the names HEADINGS answered true');
  expect(rd.bedrooms === 3 && rd.bathrooms === 1.5 && rd.floor_m2 === 160 && rd.land_m2 === 650 && rd.cv === 610000, '(4) RELAB READ: the figures as numbers: ' + JSON.stringify(rd));
  expect(JSON.stringify(rd.listing) === JSON.stringify({ method: 'Enquiries over', price: 699000, listed: iso(12), agency: 'Harcourts' }) && rd.old === false && rd.undated === 0,
    '(4) RELAB READ: the newest listing parsed (never the older one, a Sold row or the mortgage; the agent and phone left out; the brand\'s own name): ' + JSON.stringify(rd.listing));
  expect(rd.url === 'https://app.relab.ai' + INFO && rd.full === false && rd.locked === true, '(4) RELAB READ: the page\'s own address (/info/ and a UUID); the History tab opened within the page: ' + JSON.stringify([rd.url, rd.full, rd.locked]));
  expect(Object.keys(rd).sort().join() === 'bathrooms,bedrooms,cv,floor_m2,found,full,land_m2,listing,locked,old,undated,url', '(4) RELAB READ: nothing else in its answer: ' + Object.keys(rd).join());
  relab = PROP(true); await p.goto('https://app.relab.ai' + INFO);
  rd = await lockAnd('RELAB READ', named); out.readFlat = rd;
  expect(rd.found.lh === false && rd.listing === null && rd.found.pc && rd.found.cv, '(4) a flat History (two headings in one block): not found, never read with the Sales history: ' + JSON.stringify(rd.found));
  // hidden figures and a hidden newer row are never read
  relab = PROP(false).replace('<span>3</span>', `<span ${HIDE}>3</span>`).replace('<tr><td>Asking price', `<tr ${HIDE}><td>Auction</td><td>listed ${dmy(2)}</td><td>Bayleys</td></tr><tr><td>Asking price`);
  await p.goto('https://app.relab.ai' + INFO);
  rd = await lockAnd('RELAB READ', named);
  expect(rd.bedrooms === null && rd.listing && rd.listing.listed === iso(12) && rd.listing.agency === 'Harcourts', '(4) hidden: a hidden figure and a hidden newer row never read: ' + JSON.stringify(rd));
  // a div-heading page: the valuation sits flat beside the owners (not found); a row naming an agent before " - " and no brand gives no agency
  await p.setContent(DIVS(`<div class="r"><span>By negotiation</span><span>${dmy(20)}</span><span>${AGENT} - RB Homes</span></div><div class="r"><span>Mortgage $300,000 ${dmy(10)} ${BANK}</span></div>`));
  rd = await run('RELAB READ', named); out.readDivs = rd;
  expect(rd.found.pc && rd.bedrooms === 4 && rd.land_m2 === 1000 && rd.floor_m2 === null, '(4) div headings: the features found, numbers only (0.1 ha as 1000 m², words left out): ' + JSON.stringify(rd));
  expect(rd.found.cv === false && rd.cv === null, '(4) div headings: a valuation flat beside the owners is not found, never read with them');
  expect(rd.found.lh && JSON.stringify(rd.listing) === JSON.stringify({ method: 'By negotiation', price: null, listed: iso(20), agency: '' }) && rd.undated === 0, '(4) div headings: the listing, its agency empty (no brand): ' + JSON.stringify(rd.listing));
  const h3 = await run('HEADINGS');
  expect(h3['Property Features'] && h3['Rating Valuation'] && h3['Listing History'] && JSON.stringify(Object.keys(h3)) === JSON.stringify(fixed), '(3) HEADINGS on div headings: true/false only');
  // the newest listing over 6 months old: no listing (old); rows with no date: counted, and then no listing at all
  await p.setContent(DIVS(`<div class="r">Asking price $600,000, listed ${dmy(240)}, Harcourts</div><div class="r">Auction, listed ${dmy(900)}, Harcourts</div>`));
  rd = await run('RELAB READ', named);
  expect(rd.listing === null && rd.old === true && rd.undated === 0, '(4) the newest listing over 6 months old: none (old): ' + JSON.stringify(rd));
  await p.setContent(DIVS(`<div class="r">Asking price $600,000, Harcourts</div>`));
  rd = await run('RELAB READ', named);
  expect(rd.listing === null && rd.old === false && rd.undated === 1, '(4) a row with no date: counted, never filed: ' + JSON.stringify(rd));
  await p.setContent(DIVS(`<div class="r">Asking price $600,000, listed ${dmy(240)}, Harcourts</div><div class="r">Enquiries over $650,000, Harcourts</div>`));
  rd = await run('RELAB READ', named); out.oldAndUndated = rd;
  expect(rd.listing === null && rd.old === true && rd.undated === 1, '(4) an old dated row and a newer undated one: no listing, undated counted (the note: "Relab\'s page has changed"): ' + JSON.stringify(rd));
  await p.setContent(DIVS(`<div class="r">Asking price $600,000, listed ${dmy(20)}, Harcourts</div><div class="r"><span>Enquiries over</span> <span>$650,000</span></div>`));
  rd = await run('RELAB READ', named);
  expect(rd.listing === null && rd.old === false && rd.undated >= 1, '(4) a current dated row and an undated one (its cells counted): no listing (the undated one could be newer): ' + JSON.stringify(rd));
  await p.setContent(DIVS(`<div class="r"><span>Sold</span><span>$600,000</span><span>${dmy(20)}</span></div>`));
  rd = await run('RELAB READ', named);
  expect(rd.listing === null && rd.old === false && rd.undated === 0, '(4) only a Sold row (its price in a cell of its own): no listing, nothing undated: ' + JSON.stringify(rd));

  // ── (6) the agency: only a brand's canonical name, never page text (the seventh review's pages, names marked RB) ──
  const AGC = {
    // Relab's own layout (seen 17 December 2026): the agency, " (Licensed: REAA 2008) - " and a person's name, the images counted
    relab17Dec: [`<div class="r"><span>Enquiries over $699K</span><span>${dmy(10)}</span><span>12 images</span><span>Harcourts Rbvale (Licensed: REAA 2008) - RB Jane Smith</span></div>`, 'Harcourts'],
    relabNoBranch: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Ray White (Licensed: REAA 2008) - RB John Smith</span></div>`, 'Ray White'],
    dotSep: [`<div class="r">Enquiries over $699k · <span>RB Jane Smith</span> Edinburgh Realty · ${dmy(10)}</div>`, ''],
    pipeSep: [`<div class="r"><span>${dmy(10)}</span> | <span>Asking price $650,000</span> | <b>RB Jane Smith</b> Ray White Group</div>`, 'Ray White'],
    personRealty: [`<div class="r"><span>By negotiation</span><span>${dmy(10)}</span><span>RB Jane Smith Realty</span></div>`, ''],
    personLtd: [`<div class="r"><span>By negotiation</span><span>${dmy(10)}</span><span>RB John and Mary Smith Limited</span></div>`, ''],
    kiwibank: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Kiwibank Limited</span></div>`, ''],
    westpac: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Westpac New Zealand Limited</span></div>`, ''],
    agentCommaFirst: [`<div class="r">Tender, ${dmy(10)}, Listed by RB Jane Smith of Harcourts Property</div>`, ''],
    phoneInPrice: [`<div class="r"><span>Enquiries over</span><span>$027 123 4567</span><span>${dmy(10)}</span><span>RB Agent Group</span></div>`, ''],
    hiddenTip: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span title="RB Jane Smith" aria-label="RB Jane Smith">Bayleys Realty Group<span ${HIDE}>, RB Jane Smith Realty, Harcourts</span><span style="visibility:hidden">Ray White</span><span style="opacity:0">Tall Poppy</span></span></div>`, 'Bayleys'],
    ownerInRow: [`<div class="r">Deadline ${dmy(10)}, Vendor: RB Smith Family Holdings Limited, Harcourts</div>`, ''],
    // the eighth review's pages: a person's name with a brand, in its own piece or in a sentence
    vendorRayWhite: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Vendor Ray White</span></div>`, ''],
    vendorRayWhiteRow: [`<div class="r">Auction ${dmy(10)} Vendor Ray White</div>`, ''],
    rayWhiteHyphen: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Ray White-Zzsmith</span><span>Zz Homes Ltd</span></div>`, ''],
    rayWhiteHyphenRow: [`<div class="r">Auction ${dmy(10)} Ray White-Zzsmith, Zz Homes Ltd</div>`, ''],
    mikePeroOwner: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>Mike Pero (owner)</span></div>`, ''],
    smallRealtyGroup: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>Zzsmith Realty Group</span></div>`, ''],
    bareRealtyGroup: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>Realty Group</span></div>`, ''],
    professionalsLower: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>professionals</span></div>`, ''],
    professionalsInText: [`<div class="r">Tender ${dmy(10)} Licensed professionals Zz Homes</div>`, ''],
    professionals: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>Professionals Rbvale</span></div>`, 'Professionals'],
    oneAgencyLower: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>one agency</span></div>`, ''],
    oneAgencyInText: [`<div class="r">Tender ${dmy(10)} sole agency with one agency only</div>`, ''],
    oneAgency: [`<div class="r"><span>Tender</span><span>${dmy(10)}</span><span>One Agency</span></div>`, 'One Agency'],
    expInText: [`<div class="r">Tender ${dmy(10)} Zz eXp realty agent</div>`, ''],
    agentPlusAgency: [`<div class="r">Price by negotiation ${dmy(10)}<br>RB Jane Smith<br>Tall Poppy Real Estate</div>`, 'Tall Poppy'],
    twoBrands: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Harcourts</span><span>Ray White</span></div>`, ''],
    longer: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>Otago Realty Group Ltd</span></div>`, 'Otago Realty Group'],
    sothebys: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>New Zealand Sotheby\u2019s International Realty</span></div>`, 'NZ Sotheby\'s International Realty'],
    inWord: [`<div class="r"><span>Auction</span><span>${dmy(10)}</span><span>RB Harcourtsville Homes</span></div>`, ''],
  };
  const brands = ((S['RELAB READ'].match(/const BRANDS = \[([\s\S]*?)\]\];/) || [])[1] || '').match(/\['([^']|\\')+?', /g) || [];
  const canon = brands.map(x => x.slice(2, -3).replace(/\\'/g, '\''));
  out.brands = canon.length;
  for (const n of ['Harcourts', 'Ray White', 'Bayleys', 'Edinburgh Realty', 'Tall Poppy', 'Property Brokers', 'Professionals', 'LJ Hooker', 'Mike Pero', 'Barfoot & Thompson',
    'NZ Sotheby\'s International Realty', 'Century 21', 'Ownly', 'One Agency', 'Arizto', 'Housemouse', 'Otago Realty Group', 'Dunedin Real Estate', 'McGuire Real Estate'])
    expect(canon.includes(n), '(6) BRANDS holds ' + n);
  expect(!canon.includes('Realty Group'), '(6) BRANDS: no bare "Realty Group" (a person\'s own "Realty Group" is no brand)');
  out.agencies = {};
  for (const [k, [row, wantAg]] of Object.entries(AGC)) {
    await p.setContent(DIVS(row));
    rd = await run('RELAB READ', named); out.agencies[k] = rd.listing && rd.listing.agency;
    expect(rd.listing && rd.listing.agency === wantAg, `(6) agency, ${k}: ${JSON.stringify(wantAg)} expected: ` + JSON.stringify(rd.listing));
    expect(!rd.listing || rd.listing.agency === '' || canon.includes(rd.listing.agency), `(6) agency, ${k}: only a canonical name from BRANDS`);
  }
  expect(out.agencies.phoneInPrice === '' , '(6) a phone number never read as a price or agency');

  // ── (9) the note's own rules ──
  expect(/Never use `find`, `read_page`, `get_page_text` or\s+screenshots[^.]*on any Relab page/.test(note) && /no screenshots at all on Relab/.test(note), '(9) the note: never find, read_page, get_page_text or screenshots on Relab');
  expect(/never the computer\s+tool on Relab, for anything, waiting included/.test(note) && !/Wait about/.test(note), '(9) the note: never the computer tool on Relab, waiting included; no waits outside the scripts');
  expect(!/by the find tool|find tool instead|choosing\s+only a ref/.test(note) && /never the find tool/.test(note), '(9) the note: no find-tool fallback');
  expect(/no other Claude session is working on Relab in that Chrome/.test(note) && /by each tab's address only/.test(note) && /Never read, repeat or keep the title of a tab this session didn't open/.test(note),
    '(9) the note: the run starts only with no other session on Relab, by tab addresses only, never another tab\'s title');
  expect(/tab's title after every action/.test(note) && /TITLE LOCK/.test(note) && /anything but an address or "Relab"/.test(note) && /never repeat it or keep it: stop, close the Relab tab/.test(note),
    '(9) the note: the title locked, and the stop rule kept as the fallback');
  expect(/No script reads a hidden element/.test(note), '(9) the note: hidden elements skipped');
  const flat = note.replace(/\s+/g, ' ');
  expect(/The tab list \(tabs_context_mcp\) reports every tab's title/.test(flat) && /before looking at the tab list at all, Claude asks Tim in one line: "Before I load your homes for sale, please close any Relab tabs open in Chrome on the Asus, then reply go\."/.test(flat)
    && /`createIfEmpty`/.test(note) && /Never repeat or keep the title of any tab this session didn't open/.test(flat), '(9) the note: Tim asked first to close other Relab tabs; never another tab\'s title');
  expect(/open a new tab at https:\/\/app\.relab\.ai\/ \(the signed-in app, seen 17 December 2026; never relab\.co\.nz\)/.test(flat) && !/open a new tab at https:\/\/relab\.co\.nz/.test(flat),
    '(9) the note: the run starts at app.relab.ai, never relab.co.nz');
  expect(/## Seen on Relab \(17 December 2026/.test(note) && /`\/info\/<uuid>`/.test(note) && /"<address>, <suburb> \| Relab"/.test(note) && /"Enquiries over \$699K"/.test(note) && /" \(Licensed: REAA 2008\) - "/.test(note),
    '(9) the note: what was seen on Relab on 17 December 2026');
  expect(/## Accepted assumptions/.test(note) && /Relab's own page code is trusted/.test(note) && /`JSON\.stringify`/.test(note) && /accept only that/.test(note),
    '(9) the note: the accepted assumptions (Relab\'s page code trusted; /info/ and a UUID only)');
  for (const k of ['PICK', 'RELAB READ']) expect(S[k].includes("navigation.addEventListener('navigate', e => { if (!e.destination.sameDocument && e.cancelable) { e.preventDefault(); window.__full = true; } })"),
    `(9) ${k}: the navigation guard before its click`);
  expect(/\{ n: opts\.length, locked, full: !!window\.__full \}/.test(S.PICK) && /removeAttribute\('target'\)/.test(S.PICK) && /removeAttribute\('target'\)/.test(S['RELAB READ']) && /mo\.observe\(document, \{/.test(S['TITLE LOCK']),
    '(9) PICK answers full; no clicked link keeps a target; TITLE LOCK watches the whole document');
  expect(/`full true`: the click would have loaded a fresh page, and the guard stopped it[^]*?"Relab's page has changed"/.test(flat) && /Never RELAB READ again on an unlocked page/.test(flat)
    && /run OPENED first[^.]*\), then TITLE LOCK, then the script once more/.test(flat), '(9) the note: full true files "Relab\'s page has changed"; no answer: OPENED, then TITLE LOCK, never RELAB READ again unlocked');
  expect(/"Not found on Relab"/.test(note) && /"Relab's page\s+has changed"/.test(note) && !/Couldn't read Relab's page/.test(note) && /"No current listing on Relab"/.test(note) && /"Couldn't load:\s+why"/.test(note),
    '(9) the note: the reasons ("Relab\'s page has changed") and how the panel shows them');
  expect(/`listing` null with `undated` more than 0[^]*?whatever `old` says[^]*?"Relab's page has changed"/.test(note), '(9) the note: an undated row means "Relab\'s page has changed", whatever old says');
  expect(/portal is signed out: close the tab/.test(note) && /close the tab, tell Tim "Nothing is waiting to load\."/.test(note)
    && /Relab is signed out: close every tab this session opened/.test(note.replace(/\s+/g, ' ')) && /script that won't run\): close every tab this session opened/.test(note)
    && /search page has changed: close every tab this session opened/.test(note.replace(/\s+/g, ' ')), '(9) the note: every stop closes the tabs');
  expect(/## 2\. REINZ: not used yet/.test(note) && !/REINZ or Relab/.test(note), '(9) the note: REINZ named as not used yet, never as searched');
  expect(!/\u2014/.test(note), '(9) the note: no em dashes');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash'] })); process.exit(1); });
