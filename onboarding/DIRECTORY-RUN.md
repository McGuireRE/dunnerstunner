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
- `list` and `source`: `lawyers` with `nzls`, or `agents` with `rea`. `tim` for either, when the rows are a list of his own.
- `gathered_on`: the New Zealand day the register was read. Not in the future, and not before the last batch filed for that list.
- `full`: true only when every Dunedin row on the register was read. A part batch (`full: false`) adds and updates, and marks nobody gone.
- At most 5,000 rows.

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
  added" means there may now be two records for one person: tell Tim the count, and change nothing.
- `outcomes` gives each row's record id and what happened to it.
- `agent_directory` (`p_list`, `p_q: ''`, `p_opts: {}`) then gives `stored.people`. After a full batch it equals `rows` less `skipped`.
- Open /directory (or /directory/agents): the line under the heading has the new day and the same counts.

## 5. When it refuses
Nothing is changed by a refusal, and no run is recorded.
- "under 80 per cent, so it looks half read": read the whole register again. Send `allow_fewer: true` only when Tim has said the register really
  is that much shorter.
- "before the last one filed": an older read. Leave it.
- Anything else names what is wrong with the batch.

## What to tell Tim
One short line: "Lawyers updated from the register: 4 new, 6 changed, 3 gone." and, only if there are any, how many rows it couldn't be sure of.
