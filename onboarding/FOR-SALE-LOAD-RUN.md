# For-sale list: loading the addresses Tim typed (the steps)

How Claude loads the details of the homes for sale Tim typed on an appraisal's Comparables screen ("For sale near this home", "Type in
the addresses", then "Load their details"). Used when Tim pastes `Load my homes for sale`. Written 17 December 2026 for Tim's ask
("i would like to be able to type in addresses and have all the details loaded into the report. the point is reduce time spent
producing a CMA"). Not yet run for real: the first run confirms the page details marked "to be confirmed" below.
Technical notes only. The portal's side is migration 067 (agent_for_sale_waiting, agent_for_sale_fill).

## Rules
- Claude in Chrome on Tim's Asus (Windows), where Relab and the portal are signed in. Browser names in the connected list change: pick
  the one whose `navigator.userAgent` says Windows (SALES-UPDATE-RUN.md names the Asus's device id). Work only in tabs this session
  opens, and close them at the end. Another session may be using the same Chrome.
- Never type a password. If Relab or the portal is signed out, tell Tim in one line and stop.
- Only the addresses Tim typed, as `agent_for_sale_waiting` lists them: one appraisal's homes at a time, never a sweep of Relab or REINZ
  and never a search of an area.
- Never read, keep or repeat owners' or lenders' names. A Relab property page shows them: read it only by script, and only the sections
  named in step 3. Never the whole page's text, never `get_page_text`, and no screenshots of a property page.
- Photos are not brought in by this run (REINZ licence: no listing images in AI processing). They wait for their own request.
- Nothing reaches an appraisal from this run. Each home shows on Tim's panel as New, and he ticks the ones to use. A figure Tim corrected
  is never overwritten (the portal keeps it and reports it as kept).
- A script's answer is cut at about 1,000 characters: keep data in the page, bring back short JSON.
- Messages to Tim: NZ English, no em dashes, phone-sized.

## 1. Portal tab and the waiting list
New tab: https://portal.dunnerstunner.co.nz/appraisals/for-sale . Run PORTAL CLIENT (as in SALES-UPDATE-RUN.md step 1). If it answers
`ready false`, the portal is signed out: message Tim ("Loading your homes for sale needs the portal signed in on the Asus.") and stop.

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
With none waiting, tell Tim "Nothing is waiting to load." and stop. Each entry is `{ id, address, suburb, appraisal_id }`, oldest first.
Work through them one at a time (steps 2 to 4), keeping a tally: loaded, not found, and why.

## 2. REINZ (to be confirmed on the first run; until then go straight to Relab)
On 17 December 2026 REINZ was signed out, so whether its search shows homes for sale (not only sales) is unchecked. On the first run,
read only: open https://statistics.reinz.co.nz/ (the plain address, as SALES-UPDATE-RUN.md step 2 says, never an address under /main),
click "Log In", "Go To Search", and look for a way to search current listings by address. Change nothing, file nothing. Record what
was found in this file (and in the central plan) before any later run uses REINZ. Until then, skip this step.

## 3. Relab: one address
New tab (once, reused for every address): https://relab.co.nz/ , click "Login": it lands on app.relab.ai signed in. If it asks for a
password instead, Relab is signed out: tell Tim in one line and stop (homes already loaded stay loaded).
On the home page, type the address and suburb into the "Address" search box (for example `14 Sample Street, Saint Clair`), wait for
the suggestions, and click the one that matches the address and suburb exactly (by the find tool's ref, or by sight from a
screenshot of the search page only, before the property opens). It opens the property at a page like /info/<id>. No exact match: fill
it as not found (step 4) with why "No match for that address on Relab".

Then run RELAB READ. It reads only three sections, each found by its heading, and returns short JSON. The selectors are to be
confirmed on the first run (they find a section by its heading's text and read the block beneath it): if a section comes back empty,
adjust the heading text in the script, never by reading the page's whole text.

RELAB READ
```js
const sp = s => (s || '').replace(/\s+/g, ' ').trim();
// the smallest block holding the heading and its own content (never the page): climbs from the heading until the block has some text
const sec = name => { const hd = [...document.querySelectorAll('h1,h2,h3,h4,h5,h6,button,[role="tab"],div,span')].find(e => e.childElementCount === 0 && sp(e.textContent) === name && e.offsetParent);
  if (!hd) return null; let el = hd; for (let i = 0; i < 4 && el.parentElement && sp(el.textContent).length < name.length + 20; i++) el = el.parentElement; return el; };
const pair = (el, label) => { if (!el) return null; const t = [...el.querySelectorAll('*')].find(e => e.childElementCount === 0 && sp(e.textContent).toLowerCase() === label.toLowerCase());
  return t ? sp((t.nextElementSibling || t.parentElement.nextElementSibling || {}).textContent || '') : null; };
const pc = sec('Property Characteristics'), cv = sec('Council Valuation');
const out = { beds: pair(pc, 'Bedrooms'), baths: pair(pc, 'Bathrooms'), floor: pair(pc, 'Floor Area'), land: pair(pc, 'Land Area'), cv: pair(cv, 'Capital Value') };
// History > Listing history: open the History tab by its own name first if it is a tab
const tab = [...document.querySelectorAll('button,[role="tab"],a')].find(e => sp(e.textContent) === 'History' && e.offsetParent); if (tab) { tab.click(); await new Promise(r => setTimeout(r, 1500)); }
const lh = sec('Listing history');
// each listing row's text, at most 3 rows, each cut to 200 characters (a row holds the method and price, the date listed and the agency)
out.listings = lh ? [...lh.querySelectorAll('tr, li, [class*="row"]')].map(e => sp(e.textContent).slice(0, 200)).filter(t => /\$|Enquiries|Auction|Tender|Deadline|Negotiation|Price/i.test(t)).slice(0, 3) : null;
out.found = { pc: !!pc, cv: !!cv, lh: !!lh }; JSON.stringify(out)
```
From what it returns:
- the current listing: the newest row of Listing history that is still for sale (no sold or withdrawn mark). Its method and price as
  written (for example "Enquiries over $699K" gives method `Enquiries over` and price 699000), its listed date (YYYY-MM-DD), its agency.
- bedrooms, bathrooms, floor area m², land area m² if shown (a figure in hectares times 10,000), the CV (capital value) as a whole number.
- No current listing in Listing history: fill it as not found with why "No current listing on Relab".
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
that figure, and mention it to Tim. If the portal says the session ended, run `await __renew()` and try once more.
Then the next address (back to step 3 in the same Relab tab).

## 5. Tell Tim and tidy up
Close every tab this session opened. One short line, for example: "Loaded 3 of 4 homes for sale: tick them on the appraisal's
Comparables screen. Not found on Relab: 17 Sample Road (no current listing)." With every one loaded: "Loaded 4 homes for sale: tick
them on the appraisal's Comparables screen."

## Not done yet
- REINZ as the first source (step 2) waits for a first read-only check.
- Photos for these homes wait for their own request (REINZ licence: no listing images in AI processing).
- The Relab section selectors in RELAB READ are written from Relab's section names, not yet from a run: confirm them on the first run.
