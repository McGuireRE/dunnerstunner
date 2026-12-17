# For-sale list: loading the addresses Tim typed (the steps)

How Claude loads the details of the homes for sale Tim typed on an appraisal's Comparables screen ("For sale near this home", "Type in
the addresses", then "Load their details"). Used when Tim pastes `Load my homes for sale`. Written 17 December 2026 for Tim's ask
("i would like to be able to type in addresses and have all the details loaded into the report. the point is reduce time spent
producing a CMA"). Not yet run for real: the first run confirms the page details marked "to be confirmed" below.
Technical notes only. The portal's side is migration 067 (agent_for_sale_waiting, agent_for_sale_fill). Revised the same day after a
fifth review: no screenshots anywhere on Relab, every stop closes the tabs, and REINZ named only once it has been checked. Revised again
after a sixth review: every step on Relab is a script below that answers only true/false, counts, a path or numbers (never the find
tool, never text from the page); HEADINGS answers only true/false for a fixed list of section names; RELAB READ parses each listing row
inside the page into method, price, date listed and agency, and takes the newest, only when it is from the last 6 months. Revised
again after a seventh review: the agency is only ever one name from a fixed list of agency brands (never text from the page); no
script reads a hidden element; TITLE LOCK keeps the tab's title "Relab" before a property page opens; the waits are inside the
scripts; SIGNED IN and OPENED answer true/false only; a listing row with no date means "Relab's page has changed"; the run starts
only when no other session is on Relab in that Chrome.

## Rules
- Claude in Chrome on Tim's Asus (Windows), where Relab and the portal are signed in. Browser names in the connected list change: pick
  the one whose `navigator.userAgent` says Windows (SALES-UPDATE-RUN.md names the Asus's device id). Work only in tabs this session
  opens, and close them at the end. Another session may be using the same Chrome.
- The run starts only when no other Claude session is working on Relab in that Chrome. Before opening any tab, look at the tab list
  (tabs_context_mcp) by each tab's address only: if any tab this session didn't open is on relab.co.nz or app.relab.ai, open nothing
  and tell Tim "Another Claude session is using Relab on the Asus: paste Load my homes for sale again once it has finished." and stop.
  Never read, repeat or keep the title of a tab this session didn't open.
- Never type a password. If Relab or the portal is signed out, tell Tim in one line and stop.
- Every stop, early or not (the portal signed out, nothing waiting, Relab signed out, any failure), closes every tab this session
  opened before the message to Tim. Never leave a Relab page open.
- Only the addresses Tim typed, as `agent_for_sale_waiting` lists them: one appraisal's homes at a time, never a sweep of Relab or REINZ
  and never a search of an area.
- Never read, keep or repeat owners', lenders' or agents' names or phone numbers. A Relab property page shows them, and Relab's search
  suggestions can too (a match on an owner's name): every step on Relab is one of the scripts below (LOGIN, SIGNED IN, ADDRESS, PICK,
  OPENED, TITLE LOCK, RELAB READ, HEADINGS), and only what they return is read. Never use `find`, `read_page`, `get_page_text` or
  screenshots (nor zoom or a GIF) on any Relab page, the search page and the sign-in page included; no screenshots at all on Relab.
  Clicks, typing and waits on Relab are done by these scripts (each one that needs a wait waits inside itself): never the computer
  tool on Relab, for anything, waiting included.
- No script reads a hidden element: one with no layout (`offsetParent` null), display or visibility hidden, see-through or under 2 px
  is skipped, and so is its text.
- The browser reports each tab's title after every action. A property page's title can hold the owners' names, so before PICK opens
  one, TITLE LOCK (run on the search page) stops the page changing the tab's title: setting `document.title` does nothing, and a
  watcher on the page (its `<head>` included) puts any `<title>` text back to "Relab" at once. A full page load undoes the lock, so
  this stays as the fallback: if a Relab tab's title ever shows anything but an address or "Relab" (Relab's own name for one of its
  pages, such as "Relab | Login", counts as "Relab"), never repeat it or keep it: stop, close the Relab tab, file the address being
  loaded as NOT FOUND (step 4) with why "Relab's page has changed", close every tab this session opened, and tell Tim in one line
  that Relab's page has changed and the run note needs updating before the next run.
- Photos are not brought in by this run (REINZ licence: no listing images in AI processing). They wait for their own request.
- Nothing reaches an appraisal from this run. Each home shows on Tim's panel as New, and he ticks the ones to use. A figure Tim corrected
  is never overwritten (the portal keeps it and reports it as kept).
- A script's answer is cut at about 1,000 characters: keep data in the page, bring back short JSON.
- Messages to Tim: NZ English, no em dashes, phone-sized.

## 1. Portal tab and the waiting list
New tab: https://portal.dunnerstunner.co.nz/appraisals/for-sale . Run PORTAL CLIENT (as in SALES-UPDATE-RUN.md step 1). If it answers
`ready false`, the portal is signed out: close the tab, message Tim ("Loading your homes for sale needs the portal signed in on the
Asus.") and stop.

PORTAL CLIENT
```js
const src = await (await fetch('https://packages.dunnerstunner.co.nz/onboarding/portal.js', { cache: 'no-store' })).text();
window.__UK = [(src.match(/SB_URL\s*=\s*['"]([^'"]+)/) || [])[1], (src.match(/SB_KEY\s*=\s*['"]([^'"]+)/) || [])[1]];
window.__renew = async () => { const c = window.supabase.createClient(__UK[0], __UK[1], { auth: { persistSession: true, autoRefreshToken: false, detectSessionInUrl: false } }); const { data } = await c.auth.getSession(); if (data?.session && data.session.expires_at * 1000 > Date.now() + 90000) { window.__c = c; return true; } return false; };
const ok = await __renew(); window.__renewTimer = setInterval(() => window.__renew(), 20000); 'ready ' + ok
```
WAITING
```js
const r = await __c.rpc('agent_for_sale_waiting'); window.__wait = r.data || [];
JSON.stringify({ err: r.error?.message || null, n: __wait.length, first: __wait.slice(0, 5).map(x => x.address + ', ' + x.suburb) })
```
With none waiting, close the tab, tell Tim "Nothing is waiting to load." and stop. Each entry is `{ id, address, suburb, appraisal_id }`, oldest first.
Work through them one at a time (steps 3 and 4), keeping a tally: loaded, not found, and why.

## 2. REINZ: not used yet (Relab only until it is checked)
This run reads Relab only. Whether REINZ's search shows homes for sale (not only sales) is unchecked: on 17 December 2026 REINZ was
signed out. Nothing in this run reads REINZ, files with source `reinz`, or tells Tim a home was looked for on REINZ. A separate,
read-only check (open https://statistics.reinz.co.nz/ , the plain address as SALES-UPDATE-RUN.md step 2 says; "Log In", "Go To
Search"; change nothing, file nothing) records what it finds here and in the central plan first, and only then is this step written.

## 3. Relab: one address
Relab tab (once, reused for every address): open a new tab at https://relab.co.nz/ and run LOGIN: it clicks the one visible link or
button named exactly Login, Log in or Sign in (in this tab) and answers only how many it found. Then run SIGNED IN: it waits 3
seconds itself, then answers only true/false: whether the page is on app.relab.ai, whether its path is a sign-in page, and whether a
password box is showing (LOGIN finding no link: navigate this tab to https://app.relab.ai/ and run SIGNED IN). `app false`, `login
true` or `password true` means Relab is signed out: close every tab this session opened, tell Tim in one line and stop (homes already
loaded stay loaded). Never type a password. A script that gives no answer because the page moved on while it waited: run it once
more; no answer again is a script that won't run (step 4).

LOGIN
```js
const nz = s => (s || '').replace(/\s+/g, ' ').trim().toLowerCase();
// visible only: no layout, display or visibility hidden, see-through or under 2 px is skipped
const vis = e => !!e && !!e.offsetParent && (!e.checkVisibility || e.checkVisibility({ opacityProperty: true, visibilityProperty: true }))
  && getComputedStyle(e).visibility === 'visible' && (r => r.width >= 2 && r.height >= 2)(e.getBoundingClientRect());
const l = [...document.querySelectorAll('a, button')].filter(e => ['login', 'log in', 'sign in'].includes(nz(e.textContent)) && vis(e));
if (l.length === 1) { l[0].removeAttribute('target'); l[0].click(); }
JSON.stringify({ n: l.length })
```
SIGNED IN
```js
await new Promise(r => setTimeout(r, 3000));   // the wait for the page, here: never the computer tool
const vis = e => !!e && !!e.offsetParent && (!e.checkVisibility || e.checkVisibility({ opacityProperty: true, visibilityProperty: true }))
  && getComputedStyle(e).visibility === 'visible' && (r => r.width >= 2 && r.height >= 2)(e.getBoundingClientRect());
// true/false only, never the path itself
JSON.stringify({ app: location.hostname === 'app.relab.ai', login: /(^|\/)(login|log-in|signin|sign-in|sign_in|auth)(\/|$)/i.test(location.pathname),
  password: [...document.querySelectorAll('input[type="password"]')].some(vis) })
```

For each address: when the tab isn't on Relab's search page (after the address before), navigate it to https://app.relab.ai/ and run
SIGNED IN (signed out: as above). Run TITLE LOCK: from then on the page can't change the tab's title, and it answers only `locked`
(true once the title is "Relab"). Run ADDRESS with the address and suburb (for example `14 Sample Street, Saint Clair`): it puts them
into the one visible Address search box and sends the box its input events, answering only how many Address boxes it found and
whether the text went in. Not exactly one box, `set false`, or TITLE LOCK answering `locked false`: Relab's search page has changed:
close every tab this session opened, tell Tim in one line that Relab's search page has changed and the run note needs updating, and
stop. Then run PICK with the same address and suburb: it waits 2 seconds for the suggestions itself, counts the visible suggestions
whose own visible text is exactly that address and suburb (Relab may add the city or postcode after another comma), and clicks the one
when there is exactly one and the title lock is in place; it answers only that count and `locked`. `locked false` (nothing clicked):
run TITLE LOCK and PICK once more. Then run OPENED: it waits 3 seconds itself and answers only true/false: `info` (the page is a
property page, its path `/info/` and an id) and `locked` (the title lock still in place). Not exactly one exact suggestion, or `info
false`: fill it as not found (step 4) with why "Not found on Relab". `locked false` means the property page loaded afresh, without the
lock: the title rule above applies (anything but an address or "Relab": stop as it says); else run TITLE LOCK before RELAB READ. There
is no other way to pick a suggestion: never the find tool, never by sight.

TITLE LOCK
```js
// the tab's title kept "Relab" from here on (a property page's title can hold the owners' names): setting document.title does
// nothing, and a watcher on the whole page, <head> included, puts any <title> text the page writes back to "Relab" at once
const T = 'Relab', X = 'http://www.w3.org/1999/xhtml';
if (!(window.__tl && window.__tl.root === document.documentElement)) {
  const d = Object.getOwnPropertyDescriptor(Document.prototype, 'title');
  Object.defineProperty(document, 'title', { configurable: true, get: () => d.get.call(document), set: () => {} });
  const fix = () => { const ts = [...document.getElementsByTagName('title')].filter(t => t.namespaceURI === X);
    if (!ts.length && document.head) { const t = document.createElement('title'); document.head.appendChild(t); ts.push(t); }
    for (const t of ts) if (t.textContent !== T) t.textContent = T; };
  const mo = new MutationObserver(fix); mo.observe(document.documentElement, { subtree: true, childList: true, characterData: true });
  window.__tl = { root: document.documentElement, mo }; fix(); }
JSON.stringify({ locked: !!window.__tl && window.__tl.root === document.documentElement && document.title === T })
```

ADDRESS (put the address and suburb as typed)
```js
const want = '14 Sample Street, Saint Clair';
const vis = e => !!e && !!e.offsetParent && (!e.checkVisibility || e.checkVisibility({ opacityProperty: true, visibilityProperty: true }))
  && getComputedStyle(e).visibility === 'visible' && (r => r.width >= 2 && r.height >= 2)(e.getBoundingClientRect());
const box = [...document.querySelectorAll('input')].filter(e => e.type !== 'password' && /address/i.test([e.getAttribute('aria-label'), e.placeholder, e.name, e.id].join(' ')) && vis(e));
let set = false;
if (box.length === 1) { const el = box[0]; el.focus();
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, want);   // as typing does, so the page sees it
  el.dispatchEvent(new InputEvent('input', { bubbles: true, data: want, inputType: 'insertText' })); el.dispatchEvent(new Event('change', { bubbles: true }));
  el.dispatchEvent(new KeyboardEvent('keyup', { bubbles: true, key: 'Unidentified' })); set = el.value === want; }
JSON.stringify({ boxes: box.length, set })
```
PICK (put the address and suburb as typed)
```js
await new Promise(r => setTimeout(r, 2000));   // the wait for the suggestions, here: never the computer tool
const want = '14 Sample Street, Saint Clair';
// clicks only with the title lock in place (TITLE LOCK first)
const locked = !!window.__tl && window.__tl.root === document.documentElement && document.title === 'Relab';
const vis = e => !!e && !!e.offsetParent && (!e.checkVisibility || e.checkVisibility({ opacityProperty: true, visibilityProperty: true }))
  && getComputedStyle(e).visibility === 'visible' && (r => r.width >= 2 && r.height >= 2)(e.getBoundingClientRect());
// an element's visible text only (a hidden part is never read)
const vt = e => { const w = document.createTreeWalker(e, NodeFilter.SHOW_TEXT), a = []; while (w.nextNode()) if (vis(w.currentNode.parentElement)) a.push(w.currentNode.nodeValue); return a.join(''); };
const nz = s => (s || '').toLowerCase().replace(/\s+/g, ' ').replace(/\s*,\s*/g, ', ').trim();
// exactly the address and suburb; after them only a city, region, country or postcode (each after a comma), never another suburb or a name
const w = nz(want), tailOk = t => t.split(', ').every(x => x && /^((dunedin( city)?|new zealand|nz|otago|aotearoa) ?)?([0-9]{4})?$/.test(x));
const ok = t => t === w || (t.startsWith(w + ', ') && tailOk(t.slice(w.length + 2)));
const hits = [...document.querySelectorAll('[role="option"], li, a, button, div, span')].filter(e => nz(e.textContent).startsWith(w) && vis(e) && ok(nz(vt(e))));
const leaf = hits.filter(e => !hits.some(o => o !== e && e.contains(o)));
if (locked && leaf.length === 1) { const el = leaf[0]; for (const t of ['pointerdown', 'mousedown', 'pointerup', 'mouseup']) el.dispatchEvent(new MouseEvent(t, { bubbles: true })); el.click(); }
JSON.stringify({ n: leaf.length, locked })
```
OPENED
```js
await new Promise(r => setTimeout(r, 3000));   // the wait for the property page, here: never the computer tool
// true/false only, never the path itself
JSON.stringify({ info: /^\/info\/[A-Za-z0-9-]+$/.test(location.pathname), locked: !!window.__tl && window.__tl.root === document.documentElement && document.title === 'Relab' })
```

Then run RELAB READ. It reads only three sections, each found by its own name (`H` at its top), and answers only true/false, numbers and
the one current listing parsed into its parts. It reads only what is visible: a hidden element and its text are skipped. A section's block is the smallest one around its name that holds its content; a block
that would also hold another section's name (the `KNOWN` list: Owners, Mortgages, Sales History and the like) or a heading, or is over
about 600 characters, is never read: that section answers not found. Inside the page it:
- Property Characteristics: bedrooms, bathrooms, floor and land area (m², hectares times 10,000), each only when the figure beside its
  label is a number in that form, else nothing.
- Council Valuation: the capital value, only when it is a dollar figure.
- Listing History (after opening the History tab): each row that has a date written d Mon yyyy and a method or price, and no word
  Sold, Withdrawn, Mortgage, Caveat, Transfer, Lease or Discharge, is parsed into method (only from a fixed list: Price by negotiation,
  By negotiation, Enquiries over, Asking price, Offers over, Set date of sale, Auction, Tender, Deadline, POA), price (a number), listed
  (the date) and agency (only ever one canonical name from the fixed `BRANDS` list of agency brands: the one brand the row's visible
  text names, matched as whole words, a longer brand before one it holds; none, or two different brands: left empty). The row's own
  text, and any name from the page, is never returned. The newest row by date is the listing, only when it is from the last 6 months
  (`old true` when the newest is older) and no listing row is without a date (`undated`, how many rows or cells have a method or price
  that no date could be read for and are no part of a dated row: one of those could be newer, so then there is no listing).
The section names are written from Relab's names, not yet from a run. If a section answers not found, run HEADINGS (after RELAB READ,
so the History tab is open): it answers only true or false for each name in its fixed list, and nothing else. Put a name that answered
true into `H` for its section (pc: the property's characteristics or features, cv: its valuation, lh: its listing history, tab: the tab
holding it) and run RELAB READ again. If the listing history still isn't found, fill it as not found (step 4) with why "Relab's page
has changed", and tell Tim in the closing line that Relab's page has changed and the run note needs its section names updated (a
characteristics or valuation section not found: file what was read and say the same).

HEADINGS
```js
// only true or false for each of these fixed section names (whole name, case and spacing ignored): never any text from the page
const NAMES = ['Property Characteristics', 'Property Features', 'Property Details', 'Property Attributes', 'Key Features', 'Council Valuation', 'Rating Valuation',
  'Council Valuations', 'Rating Valuations', 'Capital Valuation', 'Listing History', 'Listings History', 'Past Listings', 'Marketing History', 'Listing Records',
  'History', 'Property History', 'Sales & Listings', 'Sales and Listings', 'Market Activity'];
const nz = s => (s || '').replace(/\s+/g, ' ').trim().toLowerCase();
// visible only: no layout, display or visibility hidden, see-through or under 2 px is skipped, and so is its text
const vis = e => !!e && !!e.offsetParent && (!e.checkVisibility || e.checkVisibility({ opacityProperty: true, visibilityProperty: true }))
  && getComputedStyle(e).visibility === 'visible' && (r => r.width >= 2 && r.height >= 2)(e.getBoundingClientRect());
const vt = e => { const w = document.createTreeWalker(e, NodeFilter.SHOW_TEXT), a = []; while (w.nextNode()) if (vis(w.currentNode.parentElement)) a.push(w.currentNode.nodeValue); return a.join(''); };
const seen = new Set();
for (const e of document.querySelectorAll('body *')) { if (e.childElementCount > 3 || nz(e.textContent).length > 40 || !vis(e)) continue; seen.add(nz(vt(e))); }
const out = {}; for (const n of NAMES) out[n] = seen.has(nz(n));
JSON.stringify(out)
```

RELAB READ
```js
// the section names (from HEADINGS' list when these aren't found)
const H = { pc: 'Property Characteristics', cv: 'Council Valuation', lh: 'Listing History', tab: 'History' };
// every section name a property page may show: a block that holds another of these is never read
const KNOWN = ['Property Characteristics', 'Property Features', 'Property Details', 'Property Attributes', 'Key Features', 'Council Valuation', 'Rating Valuation',
  'Council Valuations', 'Rating Valuations', 'Capital Valuation', 'Listing History', 'Listings History', 'Past Listings', 'Marketing History', 'Listing Records',
  'History', 'Property History', 'Sales & Listings', 'Sales and Listings', 'Market Activity', 'Sales History', 'Sale History', 'Owners', 'Ownership', 'Title Details',
  'Mortgages', 'Encumbrances', 'Rental History', 'Nearby Sales', 'Comparable Sales', 'Schools'];
const sp = s => (s || '').replace(/\s+/g, ' ').trim(), nz = s => sp(s).toLowerCase(), KN = new Set(KNOWN.map(nz)), MAX = 600;
// visible only: no layout, display or visibility hidden, see-through or under 2 px is skipped, and so is its text
const vis = e => !!e && !!e.offsetParent && (!e.checkVisibility || e.checkVisibility({ opacityProperty: true, visibilityProperty: true }))
  && getComputedStyle(e).visibility === 'visible' && (r => r.width >= 2 && r.height >= 2)(e.getBoundingClientRect());
// an element's visible text, its parts joined by j (tx: a space between them, as a table's cells run together in textContent)
const vt = (e, j) => { const w = document.createTreeWalker(e, NodeFilter.SHOW_TEXT), a = []; while (w.nextNode()) if (vis(w.currentNode.parentElement)) a.push(w.currentNode.nodeValue); return sp(a.join(j)); };
const tx = e => vt(e, ' ');
// the deepest visible element whose whole (visible) text is the name
const head = name => { const w = nz(name); return [...document.querySelectorAll('body *')].find(e => nz(e.textContent) === w && vis(e) && nz(vt(e, '')) === w && ![...e.children].some(c => nz(c.textContent) === w)); };
// the smallest block around the name holding its content: climbs while the block holds little but the name, at most 5 levels; a block
// that would hold another section name or a heading (h1 to h6), or over MAX characters, stops it: not found (never a bigger block)
const sec = name => { const hd = head(name); if (!hd) return null; let el = hd;
  for (let i = 0; i < 5 && nz(el.textContent).length < name.length + 20; i++) {
    const up = el.parentElement; if (!up || up === document.body || nz(up.textContent).length > MAX) return null;
    if ([...up.querySelectorAll('*')].some(o => o !== hd && !o.contains(hd) && !hd.contains(o) && (/^H[1-6]$/.test(o.tagName) || KN.has(nz(o.textContent))))) return null;
    el = up; }
  return nz(el.textContent).length >= name.length + 20 && nz(el.textContent).length <= MAX ? el : null; };
// the figure beside its label, read only as a number in the form expected (anything else: nothing)
const val = (el, labels) => { if (!el) return null; const L = labels.map(nz);
  const t = [...el.querySelectorAll('*')].find(e => L.includes(nz(e.textContent)) && vis(e) && ![...e.children].some(c => L.includes(nz(c.textContent)))); if (!t) return null;
  const v = t.nextElementSibling || (t.parentElement && t.parentElement.nextElementSibling); return v && vis(v) ? nz(tx(v)) : null; };
const whole = t => { const m = /^([0-9]{1,2})$/.exec(t || ''); return m ? +m[1] : null; };
const half = t => { const m = /^([0-9]{1,2}(?:\.5)?)$/.exec(t || ''); return m ? +m[1] : null; };
const area = t => { const m = /^([0-9][0-9,]*(?:\.[0-9]+)?) ?(m²|m2|sqm|sq m|ha)$/.exec(t || ''); if (!m) return null; const n = +m[1].replace(/,/g, '') * (m[2] === 'ha' ? 10000 : 1); return n > 0 && n < 1e8 ? Math.round(n * 10) / 10 : null; };
const money = t => { const m = /^\$ ?([0-9][0-9,]*(?:\.[0-9]+)?) ?([km])?$/.exec(t || ''); if (!m) return null; const n = Math.round(+m[1].replace(/,/g, '') * (m[2] === 'm' ? 1e6 : m[2] === 'k' ? 1e3 : 1)); return n >= 1000 && n < 1e9 ? n : null; };
const pc = sec(H.pc), cv = sec(H.cv);
const out = { bedrooms: whole(val(pc, ['Bedrooms', 'Beds'])), bathrooms: half(val(pc, ['Bathrooms', 'Baths'])), floor_m2: area(val(pc, ['Floor Area', 'Floor'])),
  land_m2: area(val(pc, ['Land Area', 'Land'])), cv: money(val(cv, ['Capital Value', 'CV'])) };
// History > Listing History: open the History tab by its own name first when the listing history isn't showing
const tab = [...document.querySelectorAll('button, [role="tab"]')].find(e => nz(e.textContent) === nz(H.tab) && vis(e));
if (!head(H.lh) && tab) { tab.click(); await new Promise(r => setTimeout(r, 1500)); }
const lh = sec(H.lh);
// each listing row parsed inside the page into { method, price, listed, agency }: never the row's text
const METHODS = ['Price by negotiation', 'By negotiation', 'Enquiries over', 'Asking price', 'Offers over', 'Set date of sale', 'Auction', 'Tender', 'Deadline', 'POA'];
const MON = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const DATE = /\b([0-9]{1,2}) (jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* ([0-9]{4})\b/i, PRICE = /\$ ?([0-9][0-9,]*(?:\.[0-9]+)?) ?([km])?(?![0-9a-z])/i;
const NOT = /\b(sold|withdrawn|mortgage|caveat|transfer|lease|discharge)/i;
// the agency only ever as one of these brands' own names, never text from the page: national brands that list in Dunedin and the city's
// own agencies (a longer brand before one it holds: Otago Realty Group before Realty Group, Bayleys Realty Group as Bayleys)
const BRANDS = [['NZ Sotheby\'s International Realty', "sotheby[\u2019']?s"], ['Barfoot & Thompson', 'barfoot (?:&|and) thompson'], ['Otago Realty Group', 'otago realty group'],
  ['Bayleys', 'bayleys(?: realty group)?'], ['Harcourts', 'harcourts'], ['Ray White', 'ray white'], ['Edinburgh Realty', 'edinburgh realty'], ['Tall Poppy', 'tall poppy'],
  ['Property Brokers', 'property brokers'], ['Professionals', 'professionals'], ['LJ Hooker', 'l\\.? ?j\\.? hooker'], ['Mike Pero', 'mike pero'], ['Century 21', 'century ?21'],
  ['Ownly', 'ownly'], ['One Agency', 'one agency'], ['Arizto', 'arizto'], ['Housemouse', 'house ?mouse'], ['Dunedin Real Estate', 'dunedin real estate'],
  ['McGuire Real Estate', 'mcguire real estate'], ['eXp Realty', 'exp realty'], ['PGG Wrightson Real Estate', 'pgg wrightson'], ['Realty Group', 'realty group']];
const method = t => METHODS.find(m => new RegExp('\\b' + m + '\\b', 'i').test(t)) || null;
const price = t => { const m = PRICE.exec(t); if (!m) return null; const n = Math.round(+m[1].replace(/,/g, '') * (/m/i.test(m[2] || '') ? 1e6 : /k/i.test(m[2] || '') ? 1e3 : 1)); return n >= 10000 && n < 1e8 ? n : null; };
const listed = t => { const m = DATE.exec(t); if (!m || +m[1] < 1 || +m[1] > 31) return null; return m[3] + '-' + String(MON.indexOf(m[2].slice(0, 3).toLowerCase()) + 1).padStart(2, '0') + '-' + m[1].padStart(2, '0'); };
// the one brand the row's visible text names (each visible piece of text on its own, whole words), its canonical name; else ''
const BR = BRANDS.map(([n, s]) => [n, new RegExp('(^|[^a-z0-9])(' + s + ')(?=[^a-z0-9]|$)', 'gi')]);
const agency = row => { const got = new Set(), w = document.createTreeWalker(row, NodeFilter.SHOW_TEXT);
  while (w.nextNode()) { if (!vis(w.currentNode.parentElement)) continue; let t = sp(w.currentNode.nodeValue);
    for (const [n, re] of BR) t = t.replace(re, (m, a, b) => { got.add(n); return a + ' '.repeat(b.length); }); }
  return got.size === 1 ? [...got][0] : ''; };
const loose = e => { if (!vis(e)) return false; const t = tx(e); return t.length <= 400 && !NOT.test(t) && !!(method(t) || price(t)); };
const isRow = e => loose(e) && !!listed(tx(e));
// any dated row (a listing, a sale, a mortgage): a part of one is never counted as a row with no date
const anyRow = e => { if (!vis(e)) return false; const t = tx(e); return t.length <= 400 && !!listed(t) && (NOT.test(t) || !!method(t) || !!price(t)); };
const deep = f => lh ? [...lh.querySelectorAll('*')].filter(e => f(e) && ![...e.querySelectorAll('*')].some(f)) : [];
const ymd = d => d.toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), today = ymd(new Date()), six = (() => { const d = new Date(); d.setMonth(d.getMonth() - 6); return ymd(d); })();
const rows = deep(isRow).map(e => { const t = tx(e); return { method: method(t), price: price(t), listed: listed(t), agency: agency(e) }; }).filter(r => r.listed <= today);
const newest = rows.sort((a, b) => a.listed < b.listed ? 1 : a.listed > b.listed ? -1 : 0)[0] || null, current = !!newest && newest.listed >= six;
// listing rows with a method or price and no date, no part of a dated row: one could be newer than the newest dated one, so no listing
const dated = deep(anyRow), undated = deep(e => loose(e) && !listed(tx(e)) && !dated.some(r => r.contains(e) || e.contains(r))).length;
out.listing = current && !undated ? newest : null; out.old = !!newest && !current; out.undated = undated;
out.url = location.hostname === 'app.relab.ai' && /^\/info\/[A-Za-z0-9-]+$/.test(location.pathname) ? location.origin + location.pathname : null;
out.found = { pc: !!pc, cv: !!cv, lh: !!lh }; JSON.stringify(out)
```
From what it returns:
- `listing` (the newest listing row, from the last 6 months, and no row without a date): its method, price, listed (YYYY-MM-DD, as
  `listed_on`) and agency (a brand's name from `BRANDS`, or empty) go into FILL, with bedrooms, bathrooms, floor_m2, land_m2 and cv,
  and source_url from `url`: leave out each one that is null or empty.
- `listing` null with `undated` more than 0 (rows with a method or price that no date could be read for), whatever `old` says (an old
  dated row and a newer undated one included): fill it as not found with why "Relab's page has changed".
- `listing` null with `undated` 0, and `old true` or no listing row at all: fill it as not found with why "No current listing on Relab".
- The listing history not found (after HEADINGS): as above, "Relab's page has changed".

## 4. File it (in the portal tab)
FILL (put the figures read in step 3; leave out any not shown)
```js
const r = await __c.rpc('agent_for_sale_fill', { p_id: 'THE-ID', p_source: 'relab', p_fields: {
  method: 'Enquiries over', price: 699000, listed_on: '2026-12-05', bedrooms: 3, bathrooms: 1.5, floor_m2: 160, land_m2: 650, cv: 610000,
  agency: 'Harcourts', source_url: 'https://app.relab.ai/info/...' } });
JSON.stringify({ err: r.error?.message || null, kept: r.data?.kept, left_off: r.data?.listing_id_left_off })
```
NOT FOUND
```js
const r = await __c.rpc('agent_for_sale_fill', { p_id: 'THE-ID', p_source: 'relab', p_fields: { not_found: true, why: 'No current listing on Relab' } });
JSON.stringify({ err: r.error?.message || null })
```
"That home isn't waiting for its details" means Tim ticked it or typed it in himself meanwhile: skip it, it is not a failure. "Its
appraisal isn't being prepared any more" likewise: skip it. Any other error (a figure refused, in plain words): fill it again without
that figure, and mention it to Tim. "Nothing was read for it: mark it not found instead": fill it as NOT FOUND with why "Relab's page
has changed". "The date listed is over 12 months ago, so it isn't a current listing: mark it not found instead": fill it as NOT FOUND
with why "No current listing on Relab". The panel shows a not-found reason as "Not found: why" and any other as "Couldn't load:
why". If the portal says the session ended, run `await __renew()` and try once more. A failure that stops the run (the portal or Relab
signed out part way, a script that won't run): close every tab this session opened, then tell Tim in one line what was loaded and where
it stopped.
Then the next address (back to step 3 in the same Relab tab).

## 5. Tell Tim and tidy up
Close every tab this session opened (the Relab tab and the portal tab). One short line, for example: "Loaded 3 of 4 homes for sale: tick them on the appraisal's
Comparables screen. Not found on Relab: 17 Sample Road (no current listing)." With every one loaded: "Loaded 4 homes for sale: tick
them on the appraisal's Comparables screen."

## Not done yet
- REINZ as a source (step 2) waits for a first read-only check: until then the run, the portal and Tim's messages name Relab only.
- Photos for these homes wait for their own request (REINZ licence: no listing images in AI processing).
- Not yet run on Relab. The first run confirms, and records here: the section names in RELAB READ (`H`, HEADINGS when a section isn't
  found) and whether `KNOWN` names Relab's neighbouring sections; that each section's block is under about 600 characters (`MAX`); the
  Login link, the sign-in page's path (SIGNED IN's `login`), the Address box (ADDRESS) and PICK's suggestion match; that a property
  page's path is `/info/` and an id of letters, digits and dashes (OPENED's `info`); how a listing row is laid out (method, price, a date
  written d Mon yyyy, the agency's brand); whether picking a suggestion keeps the page (TITLE LOCK still in place, OPENED's `locked`)
  or loads it afresh; and whether `BRANDS` misses an agency Relab shows in Dunedin (its rows then file no agency).
