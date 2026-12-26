# Lawyers and agents: filing a register into the portal

How a read of the NZ Law Society register (lawyers) or the Real Estate Authority register (agents) is filed into the portal's
"Lawyers and agents" page. Technical notes only; the plan is DIRECTORY-PLAN.md. The monthly scheduled task and the
prospect-area-search skill are changed to use this only once it is live. Until then they go on as they are.

## Rules
- The rows are real people. They go from the register (or, for the first load, Tim's two Sheets) to the portal and nowhere else: never
  into this repository, a test, a commit or a log.
- Work in the portal's own tab, signed in as Tim, as SALES-UPDATE-RUN.md does. Never type a password. If the portal is signed out, tell
  Tim in one line and stop: nothing is filed.
- The two lists are filed separately, one batch each. Never split one list over several full batches: each would look like the whole
  register, and the people in the others would be marked as gone.
- Never correct, clear or remove anything by hand on a run. What Tim has corrected is his and holds through every refresh.

## 1. The portal tab
New tab: https://portal.dunnerstunner.co.nz/directory . Run PORTAL CLIENT from SALES-UPDATE-RUN.md, step 1. `ready false` means signed out.

## 2. The batch
```js
window.__batch = { format: 'mre.directory/1', list: 'lawyers', source: 'nzls', gathered_on: '2026-01-31', full: true, rows: [ /* ... */ ] };
```
- `list` and `source`: `lawyers` with `nzls`, or `agents` with `rea`. That goes for Tim's two Sheets as well: they hold what was read from the
  registers, so they are register data, not his own list (see step 2a). `tim`, with `full: false`, is only for people he adds himself: a whole
  register never marks them gone, and once the register lists one of them they become the register's.
- `gathered_on`: the New Zealand day the register was read. Not in the future, and not before the last batch filed for that list.
- `full`: true only when every Dunedin row on the register was read. A part batch (`full: false`) adds and updates, and marks nobody gone.
  The page's heading shows the day of the last whole register.
- At most 2,000 rows.

A lawyer: `name` (needed), `firm`, `areas` (a list), `property_section` and `accredited` (true or false), `phone`, `email`, `address`,
`postal_address`, and the firm's own `firm_phone`, `firm_address`, `firm_postal_address`.
```js
{ name: 'Anna Rbtest', firm: 'Rb and Partners', areas: ['Property', 'Trusts and estates'], property_section: true, accredited: false,
  phone: '03 999 9001', email: 'anna.rbtest@example.com', address: '1 Rbtest Street, Rbvale', firm_phone: '03 999 9000' }
```
An agent: `name` (needed), `agency`, `office`, `company` (the licensed company, which is how McGuire Real Estate's own people are known) and
`licence_number`.
```js
{ name: 'Ada Rbagent', agency: 'Rb Realty', office: 'Rbhill', company: 'Rbgroup Limited', licence_number: '99900001' }
```
- Leave out, or leave blank, anything the register doesn't show: a blank never wipes a value filed before. Leave `property_section` and
  `accredited` out when they weren't read; false says the register was looked at and says no.
- `clear`: only when the register was seen to have dropped a value, such as `clear: ['phone']`. Names can't be cleared.

## 2a. The first load: from Tim's two Sheets
The lawyers Sheet was read from the NZ Law Society register and the agents Sheet from the Real Estate Authority register. So the first load is
`source: 'nzls'` for lawyers and `source: 'rea'` for agents, and `gathered_on` is the day that register was READ (as the Sheet, its name or its notes
say), not the day of the load. If no day is written there, ask Tim; never guess, and never use `tim` to get round it. `full: true` only when the
Sheet holds every Dunedin row that was on the register that day; if that isn't certain, ask Tim, or send `full: false`.
Read each Sheet's Notes tab first. The agents Sheet says it is not complete for the online and national agencies, so it goes as `full: false`.
In the lawyers Sheet "Not listed" and "Barrister (no areas listed)" under Areas of practice mean none were given: leave `areas` out for them. The
firms' phone and addresses are on its Firms tab.

The rows go from the Sheet to the portal tab by copy and paste, both tabs in Tim's own Chrome. They are never read out into the chat, saved as a
file or put in a script. One Sheet at a time:
1. In the portal tab (step 1) run PASTE BOX. A box appears at the top of the page.
2. In the Sheet's tab: click cell A1, press Ctrl+A (twice if only part is selected), then Ctrl+C.
3. Back in the portal tab: click in the box, press Ctrl+V. Run READ HEADINGS: it gives the headings and the row count only, never a row. The
   count must be the Sheet's own, less its heading row (a hidden or filtered row is not copied: clear any filter first).
4. Set `__map` to say which heading is which field, spelled as the headings are, then run MAKE ROWS. It gives counts only, and takes the box away.
   Leave out any heading with no field here (the batch would only note it).
5. Go on to step 3 below. When it is filed, copy any blank cell so the list is off the clipboard, and close the tabs.

PASTE BOX
```js
document.getElementById('dirPaste')?.remove(); var t = document.createElement('textarea'); t.id = 'dirPaste'; t.setAttribute('aria-label', 'Paste the Sheet here');
t.style.cssText = 'position:fixed;top:0;left:0;width:60vw;height:120px;z-index:99999'; document.body.appendChild(t); t.focus(); 'box ready'
```
READ HEADINGS
```js
window.__grid = (s => { const g = [[]]; let c = '', q = false; for (let i = 0; i < s.length; i++) { const x = s[i]; if (q) { if (x === '"') { if (s[i + 1] === '"') { c += '"'; i++; } else q = false; } else c += x; } else if (x === '"' && c === '') q = true; else if (x === '\t') { g[g.length - 1].push(c); c = ''; } else if (x === '\n') { g[g.length - 1].push(c); c = ''; g.push([]); } else if (x !== '\r') c += x; } g[g.length - 1].push(c); return g.filter(r => r.some(v => v.trim())); })(document.getElementById('dirPaste').value);
JSON.stringify({ headings: __grid[0], rows: __grid.length - 1 })
```
MAKE ROWS (the headings on the left are examples)
```js
window.__map = { 'Name': 'name', 'Firm': 'firm', 'Areas of practice': 'areas', 'Property Law Section': 'property_section', 'Phone': 'phone', 'Email': 'email' };
window.__rows = __grid.slice(1).map(r => { const o = {}; __grid[0].forEach((h, i) => { const f = __map[h.trim()], v = (r[i] || '').trim(); if (!f || !v) return; o[f] = f === 'areas' ? v.split(/[;,\n]/).map(x => x.trim()).filter(Boolean) : ['property_section', 'accredited'].includes(f) ? /^(y|yes|true|1)$/i.test(v) : v; }); return o; });
document.getElementById('dirPaste').remove(); JSON.stringify({ rows: __rows.length, noName: __rows.filter(r => !r.name).length, notMapped: __grid[0].filter(h => !__map[h.trim()]), missing: Object.keys(__map).filter(h => !__grid[0].some(x => x.trim() === h)) })
```
`missing` must be empty. Then `window.__batch = { format: 'mre.directory/1', list: 'lawyers', source: 'nzls', gathered_on: '(the day it was read)', full: true, rows: __rows };`

## 3. Check it, then send it once
Before sending: the row count equals the register's own total for Dunedin, no row lacks a name, and the page numbers were all read.
```js
const b = window.__batch; JSON.stringify({ rows: b.rows.length, noName: b.rows.filter(r => !String(r.name || '').trim()).length, noPlace: b.rows.filter(r => !(r.firm || r.agency)).length })
```
```js
let r = await __c.rpc('agent_directory_refresh', { p_batch: __batch }); window.__res = r.data;
JSON.stringify({ err: r.error?.message || null, rows: r.data?.rows, added: r.data?.added, changed: r.data?.changed, same: r.data?.same, back: r.data?.back, gone: r.data?.gone, places: r.data?.places, skipped: r.data?.skipped?.length, notes: r.data?.notes?.length })
```
It is one transaction: all of it is filed or none is. If the answer was lost, send the same batch again: it changes nothing but
the day last seen and the run record.

## 4. Check the answer
- `rows` = `added` + `changed` + `same` + `back` + the number `skipped`. Two or more rows never share a record.
- Read `skipped` (`n` is the row, from 1, with why) and `notes` (what it couldn't tell, or left as it was) in short pieces. "Couldn't tell which:
  added" means there may now be two records for one person: tell Tim the count, and change nothing. "Another licence number: taken as the same
  person" is worth a look: count those too. A note with no `n` is about an office, named in `name`, whose rows name different licensed companies.
- `outcomes` gives each row's record id and what happened to it.
- `agent_directory` (`p_list`, `p_q: ''`, `p_opts: {}`) then gives `stored.people`. After a full batch it equals `rows` less `skipped`, plus anyone Tim added himself whom the register doesn't list.
- Open /directory (or /directory/agents): the line under the heading has the new day and the same counts.

## 5. When it refuses
Nothing is changed by a refusal, and no run is recorded.
- "under 80 per cent, so it looks half read": read the whole register again. Send `allow_fewer: true` only when Tim has said the register really
  is that much shorter.
- "before the last one filed": an older read. Leave it.
- "the database said": a fault in the portal, not in the batch. Send nothing more; it needs fixing in the code.
- Anything else names what is wrong with the batch.

## What to tell Tim
One short line: "Lawyers updated from the register: 4 new, 6 changed, 3 gone." and, only if there are any, how many rows it couldn't be sure of.
