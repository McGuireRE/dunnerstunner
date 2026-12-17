# For-sale list: loading the addresses Tim typed (the steps)

How Claude loads the details of the homes for sale Tim typed on an appraisal's Comparables screen ("For sale near this home", "Type in
the addresses", then "Load their details"). Used when Tim pastes `Load my homes for sale`. Written 17 December 2026 for Tim's ask
("i would like to be able to type in addresses and have all the details loaded into the report. the point is reduce time spent
producing a CMA"). Not yet run for real: the first run confirms the page details marked "to be confirmed" below.
Technical notes only. The portal's side is migration 067 (agent_for_sale_waiting, agent_for_sale_fill). Revised the same day after a
fifth review: no screenshots anywhere on Relab, headings found by a script that returns headings only, every stop closes the tabs, and
REINZ named only once it has been checked.

## Rules
- Claude in Chrome on Tim's Asus (Windows), where Relab and the portal are signed in. Browser names in the connected list change: pick
  the one whose `navigator.userAgent` says Windows (SALES-UPDATE-RUN.md names the Asus's device id). Work only in tabs this session
  opens, and close them at the end. Another session may be using the same Chrome.
- Never type a password. If Relab or the portal is signed out, tell Tim in one line and stop.
- Every stop, early or not (the portal signed out, nothing waiting, Relab signed out, any failure), closes every tab this session
  opened before the message to Tim. Never leave a Relab page open.
- Only the addresses Tim typed, as `agent_for_sale_waiting` lists them: one appraisal's homes at a time, never a sweep of Relab or REINZ
  and never a search of an area.
- Never read, keep or repeat owners' or lenders' names. A Relab property page shows them, and Relab's search suggestions can too (a
  match on an owner's name): read Relab only by the scripts below, and only what they return. Never the whole page's text, never
  `get_page_text` or `read_page`, and no screenshots at all on Relab (the search page included).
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
New tab (once, reused for every address): https://relab.co.nz/ , click "Login": it lands on app.relab.ai signed in. If it asks for a
password instead, Relab is signed out: close every tab this session opened, tell Tim in one line and stop (homes already loaded stay
loaded).
On the home page, type the address and suburb into the "Address" search box (for example `14 Sample Street, Saint Clair`) and wait
about 2 seconds for the suggestions. No screenshot (a suggestion can be an owner's name). Run PICK with the address and suburb: it
counts the suggestions whose own text is exactly that address and suburb (Relab may add the city or postcode after another comma),
returns only that count, and clicks the one when there is exactly one. If the page hasn't moved to a property (`/info/` in its
address: OPENED below) within 3 seconds, click it by the find tool instead, with the exact address and suburb as the query, choosing
only a ref whose name is exactly that address and suburb (never a screenshot, never by sight). Not exactly one such suggestion, or
still not opened: fill it as not found (step 4) with why "Not found on Relab".

PICK (put the address and suburb as typed)
```js
const want = '14 Sample Street, Saint Clair';
const nz = s => (s || '').toLowerCase().replace(/\s+/g, ' ').replace(/\s*,\s*/g, ', ').trim();
const w = nz(want), ok = t => t === w || (t.startsWith(w + ', ') && /^[a-z ,]*[0-9]{0,4}$/.test(t.slice(w.length + 2)));
const hits = [...document.querySelectorAll('[role="option"], li, a, button, div, span')].filter(e => e.offsetParent && ok(nz(e.textContent)));
const leaf = hits.filter(e => !hits.some(o => o !== e && e.contains(o)));
if (leaf.length === 1) { const el = leaf[0]; for (const t of ['pointerdown', 'mousedown', 'pointerup', 'mouseup']) el.dispatchEvent(new MouseEvent(t, { bubbles: true })); el.click(); }
JSON.stringify({ n: leaf.length })
```
OPENED
```js
JSON.stringify({ opened: location.pathname.startsWith('/info/') })
```

Then run RELAB READ. It reads only three sections, each found by its heading, and returns short JSON. The heading names (`H` at its
top) are written from Relab's section names, not yet from a run. If a section comes back not found, run HEADINGS: it returns only the
page's visible headings and tab labels (h1 to h4, buttons and tabs acting as tabs) that name a part of a property page (the words in
its list), each cut to 40 characters, at most 40 of them, and nothing else. Put the matching ones into `H` and run RELAB READ again.
Never look at the page's text or take a screenshot to find them. If the three sections still aren't found, fill it as not found (step 4)
with why "Couldn't read Relab's page", and tell Tim in the closing line that Relab's page has changed and the run note needs its
headings updated.

HEADINGS
```js
const sp = s => (s || '').replace(/\s+/g, ' ').trim();
// only a heading that names a part of a property page: never one that could be a person's name
const part = /propert|characteristic|feature|attribute|valuation|value|council|rating|history|listing|sale|land|building|floor|area|detail|overview|summary/i;
const seen = new Set(), out = [];
for (const e of document.querySelectorAll('h1, h2, h3, h4, [role="tab"], [role="tablist"] button')) {
  const t = sp(e.textContent); if (!e.offsetParent || !t || t.length > 40 || !part.test(t) || seen.has(t)) continue; seen.add(t); out.push(t); if (out.length >= 40) break; }
JSON.stringify(out)
```

RELAB READ
```js
// the section headings and the History tab (from HEADINGS when these aren't found)
const H = { pc: 'Property Characteristics', cv: 'Council Valuation', lh: 'Listing history', tab: 'History' };
const sp = s => (s || '').replace(/\s+/g, ' ').trim();
const HS = 'h1,h2,h3,h4,h5,h6,[role="tab"]';
// the smallest block holding the heading and its own content (never the page): climbs from the heading until the block has some text,
// at most 4 levels, and never into a block that holds a second heading (a neighbouring section)
const sec = name => { const hd = [...document.querySelectorAll('h1,h2,h3,h4,h5,h6,button,[role="tab"],div,span')].find(e => e.childElementCount === 0 && sp(e.textContent) === name && e.offsetParent);
  if (!hd) return null; let el = hd;
  for (let i = 0; i < 4 && el.parentElement && sp(el.textContent).length < name.length + 20; i++) {
    const up = el.parentElement; if ([...up.querySelectorAll(HS)].some(o => o !== hd && !o.contains(hd) && !hd.contains(o))) break; el = up; }
  return el; };
const pair = (el, label) => { if (!el) return null; const t = [...el.querySelectorAll('*')].find(e => e.childElementCount === 0 && sp(e.textContent).toLowerCase() === label.toLowerCase());
  return t ? sp((t.nextElementSibling || t.parentElement.nextElementSibling || {}).textContent || '') : null; };
const pc = sec(H.pc), cv = sec(H.cv);
const out = { beds: pair(pc, 'Bedrooms'), baths: pair(pc, 'Bathrooms'), floor: pair(pc, 'Floor Area'), land: pair(pc, 'Land Area'), cv: pair(cv, 'Capital Value') };
// History > Listing history: open the History tab by its own name first if it is a tab
const tab = [...document.querySelectorAll('button,[role="tab"],a')].find(e => sp(e.textContent) === H.tab && e.offsetParent); if (tab) { tab.click(); await new Promise(r => setTimeout(r, 1500)); }
const lh = sec(H.lh);
// each listing row's text, at most 3 rows, each cut to 200 characters (a row holds the method and price, the date listed and the agency);
// a row that says Sold is left out (a sale, never the current listing)
out.listings = lh ? [...lh.querySelectorAll('tr, li, [class*="row"]')].map(e => sp(e.textContent).slice(0, 200)).filter(t => /\$|Enquiries|Auction|Tender|Deadline|Negotiation|Price/i.test(t) && !/\bsold\b/i.test(t)).slice(0, 3) : null;
out.found = { pc: !!pc, cv: !!cv, lh: !!lh }; JSON.stringify(out)
```
From what it returns:
- the current listing: the newest row of Listing history that is still for sale (no sold or withdrawn mark). Its method and price as
  written (for example "Enquiries over $699K" gives method `Enquiries over` and price 699000), its listed date (YYYY-MM-DD), its agency.
- bedrooms, bathrooms, floor area m², land area m² if shown (a figure in hectares times 10,000), the CV (capital value) as a whole number.
- No current listing in Listing history: fill it as not found with why "No current listing on Relab".
- Nothing read at all (no figure from any section): fill it as not found with why "Couldn't read Relab's page" (the portal refuses a
  fill with no figure in it).
- source_url: the property page's own address (`location.href`), only when it starts with https://app.relab.ai/ .

## 4. File it (in the portal tab)
FILL (put the figures read in step 3; leave out any not shown)
```js
const r = await __c.rpc('agent_for_sale_fill', { p_id: 'THE-ID', p_source: 'relab', p_fields: {
  method: 'Enquiries over', price: 699000, listed_on: '2026-12-05', bedrooms: 3, bathrooms: 1.5, floor_m2: 160, land_m2: 650, cv: 610000,
  agency: 'The agency as shown', source_url: 'https://app.relab.ai/info/...' } });
JSON.stringify({ err: r.error?.message || null, kept: r.data?.kept, left_off: r.data?.listing_id_left_off })
```
NOT FOUND
```js
const r = await __c.rpc('agent_for_sale_fill', { p_id: 'THE-ID', p_source: 'relab', p_fields: { not_found: true, why: 'No current listing on Relab' } });
JSON.stringify({ err: r.error?.message || null })
```
"That home isn't waiting for its details" means Tim ticked it or typed it in himself meanwhile: skip it, it is not a failure. "Its
appraisal isn't being prepared any more" likewise: skip it. Any other error (a figure refused, in plain words): fill it again without
that figure, and mention it to Tim. "Nothing was read for it: mark it not found instead": fill it as NOT FOUND with why "Couldn't read
Relab's page". If the portal says the session ended, run `await __renew()` and try once more. A failure that stops the run (the portal
or Relab signed out part way, a script that won't run): close every tab this session opened, then tell Tim in one line what was
loaded and where it stopped.
Then the next address (back to step 3 in the same Relab tab).

## 5. Tell Tim and tidy up
Close every tab this session opened (the Relab tab and the portal tab). One short line, for example: "Loaded 3 of 4 homes for sale: tick them on the appraisal's
Comparables screen. Not found on Relab: 17 Sample Road (no current listing)." With every one loaded: "Loaded 4 homes for sale: tick
them on the appraisal's Comparables screen."

## Not done yet
- REINZ as a source (step 2) waits for a first read-only check: until then the run, the portal and Tim's messages name Relab only.
- Photos for these homes wait for their own request (REINZ licence: no listing images in AI processing).
- The Relab headings in RELAB READ (`H`) and PICK's suggestion match are written from Relab's names, not yet from a run: the first run
  confirms them (HEADINGS when a section isn't found), and this file is updated with what it found.
