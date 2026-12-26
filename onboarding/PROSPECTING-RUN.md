# Prospecting: filing a batch of letters or flyers into the portal

How a batch made by the prospect-area-search skill is filed into the portal's Prospecting section, and how Tim's Golden Letter Tracker
comes across, once, at go-live. Technical notes only; the plan is PROSPECTING-PLAN.md. The skill and the Sheet are changed to use this
only once it is live. Until then they go on as they are.

## Rules
- The rows are real people. They go from the skill's list (or, for the one-off load, Tim's Sheet) to the portal and nowhere else: never into
  this repository, a test, a commit or a log.
- Work in the portal's own tab, signed in as Tim, as SALES-UPDATE-RUN.md does. Never type a password. If the portal is signed out, tell Tim in
  one line and stop: nothing is filed.
- Filing sends nothing to anyone, and makes no property, person or lead. Only Tim's taps do that.
- Never tick, reply, decide or progress a row on Tim's behalf unless he has said so for that row.
- "Do not contact" is Tim's word. Never lift one on a run.
- A script's answer is cut at about 1,000 characters: keep the rows in the page, bring back counts.

## 1. The portal tab
New tab: https://portal.dunnerstunner.co.nz/prospecting/outreach . Run PORTAL CLIENT from SALES-UPDATE-RUN.md, step 1. `ready false` means signed out.

## 2. A new batch (from the prospect-area-search skill, before anything is printed)
```js
window.__batch = { format: 'mre.outreach/1', batch: 'hilltop-2026-12', name: 'Hilltop 3', kind: 'letter', suburb: 'Hilltop', printed_on: '2026-12-31', rows: [ /* ... */ ] };
```
- `batch`: the batch's own key, 3 to 80 letters, numbers, dots or dashes. It is how filing again finds it, so it never changes and is never used twice.
- `name`: what Tim sees. `kind`: `letter` or `flyer`. `suburb`: used for any row without its own. `printed_on`: up to 31 days ahead, or left out.
- At most 1,000 rows. The order of the rows is the walking order, unless each has its own `walk` number.

A row: `address` (needed), `names`, and, where known, `suburb`, `side` (as Tim says it: uphill, downhill, left), `walk`, `note` (seen while walking).
```js
{ address: '4 Sample Street', side: 'uphill side', names: ['Cee Placeholder', 'Dee Placeholder'], note: 'Gate on the left' }
```
- `names` as they are on the title. A list, one name each, is best. Text such as "A and B Rbexample" is split into its people.
- Every owner goes in, trustees and all: the portal does the screening, and needs three or more names to know a lawyer is likely a trustee.
- Flyers need no names. Without one, only the address can be held against "do not contact".

Check, then send it once:
```js
const b = window.__batch; JSON.stringify({ rows: b.rows.length, noAddress: b.rows.filter(r => !String(r.address || '').trim()).length, noName: b.rows.filter(r => !String(r.names || '').trim()).length })
```
FILE
```js
await __renew(); const r = await __c.rpc('agent_outreach_file', { p_batch: __batch }); window.__res = r.data;
JSON.stringify({ err: r.error?.message || null, id: r.data?.batch_id, already: r.data?.already, added: r.data?.added, same: r.data?.same, rows: r.data?.rows, skipped: r.data?.skipped?.length, to_check: r.data?.to_check, left_out: r.data?.left_out, one_word: r.data?.one_word?.length })
```
It is one transaction: all of it is filed or none is. If the answer was lost, send the same batch again: rows that are there come back as `same`,
new ones are added, and no tick, reply or choice of Tim's changes. A later send never changes a row's names or address: tell Tim if one is wrong.

- `added` + `same` + the number `skipped` = the rows sent. Read `skipped` (`n` is the row, from 1, with why): put them right and send again.
- `to_check` rows wait for Tim: an agent's own home, a lawyer named with two others, written to in the last six months, a letter to that
  address still to go in another batch, or someone who may have asked not to be contacted (another name, or none, at the address that asked;
  an initial and the same surname anywhere).
- `left_out` rows plainly match someone who asked not to be contacted. Leave them so: only Tim says "Different person".
- "Do not contact" goes by the names on the title. A nickname isn't caught (Bill for William, Peggy for Margaret), except at the address that
  asked: if you know someone by another name, tell Tim.
- `one_word`: rows with a name that is one word only (`n`, `address`, `name`). One word can't be held against anyone who asked, except at their
  own address. Read `__res.one_word` in the page, tell Tim how many, and put the full name in a new batch if the title has one.
- `names` as "Surname, First" is read as one person, so either order is safe. A list, one person each, is still best.

## 3. Printing
Do not print while `to_check` is above 0. Tell Tim: "Hilltop 3 is in Prospecting. 2 to check before it prints." He does it on "Check before you print".
Then print only the rows with `to_walk` true (a row can be ticked to send and still be held, because somebody has since asked not to be
contacted, or because they have replied or had theirs already), with the names it gives (a lawyer left off is gone from `names_on_letter`, never from `names`):
```js
await __renew(); const q = await __c.rpc('agent_outreach_batch', { p_id: __res.batch_id }); window.__print = (q.data?.rows || []).filter(r => r.to_walk === true).map(r => ({ address: r.address, suburb: r.suburb, names: r.names_on_letter }));
JSON.stringify({ err: q.error?.message || null, print: __print.length, to_check: q.data?.to_check, left_out: q.data?.left_out })
```
The number of letters printed equals `print`. Read it again on the day they are printed, never from an earlier answer: a "do not contact"
holds at once, in every batch. If the drawn letters were made before the check, make them again from this list.

## 4. The one-off tracker load (at go-live, after Tim's "put it live")
Order: the lawyers and agents are filed first (DIRECTORY-RUN.md), then the tracker, oldest batch first, one batch a send, then any batch not yet
delivered. The tracker's delivered letters are never flagged or changed by screening.

Each row is as in step 2 with `history`. Leave out whatever the tracker doesn't show: never guess a day.
```js
{ address: '9 Sample Street', names: 'Gil Rbmadeup', history: { delivered_on: '2026-03-02', replied_on: '2026-03-04', how: 'called', said: 'later', note: 'Ring in spring', phone: '021 000 9002', closed_on: '2026-03-04' } }
```
- Days, all `YYYY-MM-DD`, none in the future but `appointment_set_on`: `delivered_on`, `came_back_on`, `called_on` (Tim rang them), `replied_on`,
  `appointment_set_on`, `appointment_run_on`, `listed_on`, `sold_on`, `closed_on`. `not_delivered` is the reason, in words.
- `how`: `called`, `texted`, `emailed`, `in_person`. `said`: `offer`, `later`, `appraisal`, `not_selling`, `came_back`, `stop`. Anything else skips the row
  and says so: map the tracker's own words to these with Tim first, once, and keep the original words in `note`.
- `said: 'stop'` adds the "do not contact", closes the row, and leaves out every later letter to that name. It is for the owners named: a
  trustee company, a lawyer named with two others or an agent on the title is left out of it, unless nobody else is named.
- `not_sent: true`: the letter never went, or nobody knows that it did. The row is closed (on `closed_on`, or the day the batch was printed): it is
  never to walk or print, never counted as sent or delivered, never holds its batch open, and a later letter to that address isn't held for it. It
  can't be with `delivered_on`, `came_back_on`, `not_delivered` or a reply (`replied_on`, `how`, `said`): that row is skipped, and says so. Tim can open one again on its own page.
- A row with no `delivered_on`, reply or `closed_on`, and no `not_sent`, is a letter STILL TO GO: it shows as "Ready to walk", and any later letter
  to that address is held to check. The tracker has about 400 letters never marked delivered, so ASK TIM FIRST, batch by batch: "These letters
  aren't marked delivered. Which are still to go?" The ones he names go in with no history. Every other one gets `not_sent: true`. If he knows a
  batch was delivered but not ticked, ask him the day and give it `delivered_on`. Never decide it for him, and load nothing until he has answered.
- A row with a reply was delivered, ticked or not: ask Tim for the day and give it `delivered_on`, never `not_sent`.
- A reply with no `closed_on` shows as "needs a next step". ASK TIM FIRST which old replies are finished; those get `closed_on`.
- `batch` for each tracker batch: a key made from its name and month, such as `tracker-hilltop-1`. Keep the list of keys for a second send.

Before the first send: read the Sheet (never change it), count its rows for each batch (delivered, not marked delivered, replied), and show Tim the counts and the mapping of his words. After each
send, check as in step 2. After the last:
```js
await __renew(); const t = await __c.rpc('agent_outreach_results', { p_kind: 'letter' }); JSON.stringify({ err: t.error?.message || null, all: t.data?.all })
```
`delivered` + `came_back`, `replies`, `listed` and `sold` equal the tracker's own totals, less any skipped rows. If they don't, stop and say which batch differs; nothing
is deleted. Then open Outreach: the only tracker batches "Ready to walk" are the ones Tim said are still to go. Once Tim agrees, the Sheet becomes a read-only copy (he changes its sharing, or says so), and the prospect-area-search skill is changed to
file here in place of adding rows to the Sheet.

## 5. When it refuses
Nothing is changed by a refusal.
- "A batch with that key is here already as letters": the key has been used. Give the new batch its own.
- "None of those addresses could be filed": the reason given is the first row's.
- "The same address as row 4" (a skip): one letter per address in a batch. Put all the names on the one row.
- Anything else names what is wrong with the batch.

## What to tell Tim
One short line: "Hilltop 3 is in Prospecting: 48 letters, 2 to check before it prints, 1 left out because they asked not to be contacted."
