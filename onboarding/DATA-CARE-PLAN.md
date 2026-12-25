# Data care (bundle A): the build brief

Technical notes only. The one plan is the central build plan. Branch `claude/project-thread-icdqfn`, cut from main cb072b7.
Migration **095 is a holding number** (ten other jobs are building at once; it is settled at go-live). NOT applied.

This file is public: no client, home, address or price from the live portal goes in it, in tests, in comments or in commits. Use the
made-up names the tests already use.

## In this build
Parts 1 and 2 (built first), then 3 and 4 (Tim's "Yes to all", 25 December 2026, 8:08am NZDT, to the storyboard's six questions). Each is
built, tested and committed apart, with its own migration, so one can be left out: 095 for parts 1 and 2, 096 for part 3, 097 for part 4
(all holding numbers).

## Part 1. Sales library care (database, the Sales library page, the run steps)

**1a. One spelling per suburb.** The sales report already folds St, St. and Saint with `report_suburb` (068), and `sales_addr_key`
folds them in its key. The appraisal does not, so a suburb's figures leave out the sales filed the other way.
- `report_suburb` is the one rule. Reuse it; no second folding function. Leave `ap_suburb_name` alone: `sales_kind` and the
  generated `addr_key` lean on it.
- Filing stores the one spelling: `sales_file`, and anything else that writes a sale's suburb, Tim's own correction included.
- Every place that finds sales by suburb name compares folded names: the joined suburbs, the suburb year, the medians and month tables,
  the Sales library filter and groups, homes for sale, and `sales_file`'s own no-address match and removed-sale check. List every
  function read and say for each: changed, or why it needs none.
- Rows already stored are brought into line in the migration: `market_sales`, `sale_removals`, `for_sale_homes`, `suburb_groups`,
  and a sale's suburb in `sale_corrections` if one is held. NOT sent or sealed copies, and not what a person typed about themselves.
  Prove that `addr_key` does not change on any row. `market_sales` has triggers (sale texts, report cache, homes for sale): prove the
  tidy-up sends no text, marks no home sold and leaves `gathered_at` alone.
- A sealed appraisal never changes. A draft shows the one spelling from then on.
- Lookalikes: a read that lists suburb names in the library that differ only by case, spaces, punctuation or St/Saint, plus any suburb
  name an update has filed for the first time. The Saturday run's message says them. Nothing is changed by it.

**1b. Take in REINZ's changes to sales already held.** Tim's corrections sit over the library's figures and always win.
- `agent_sales_import`: each sale may carry `sale_id`, the stored sale it is. It goes to `sales_file`'s existing `p_id`. An id that is
  not stored is skipped with its reason, never filed as new.
- The batch may say `dry_run: true`: the same work, undone before it answers, with each sale's outcome and what would change (field,
  from, to). A dry run leaves nothing: no row, no text queued, no cache mark, no comparable synced. One code path, not a second copy.
- With a `sale_id` and a new date, the stored date moves (without one it never moves, as now). His corrections and notes for that sale,
  and the unique rules, come across; if another stored sale already has that home and date, it is refused with the reason. Decide with
  care what the sale texts do with a re-dated sale: nobody is texted twice, and nobody is texted about an old sale.
- A field REINZ leaves blank never wipes a figure held.
- Land shown in hectares is rounded in REINZ's table: a rounded figure never replaces an exact one that agrees with it when rounded.
- A comparable on a draft follows as it does now (`sales_sync_comps`); a sent appraisal never changes.

**1c. Bathrooms.** About 200 held sales a run, newest first, homes only, that have no bathroom count. A read gives the run its list.
The run opens each one's panel, reads Bathrooms only, and files it by `sale_id`. It fills a blank only. A sale REINZ has no count for is
remembered as looked at, so it is not asked for again every week; use `field_sources` if that does it with no new column.

**1d. Photos for a held sale that has none**: the same route, by `sale_id`, within the same 200.

**1e. The run steps**, `SALES-UPDATE-RUN.md`: matching a held sale (by date and address, then date and price, then the same address and
price within 90 days), the dry run first, then the real one, what to say in the message (what changed, new suburb names), bathrooms and
photos last so that the new sales are never held up, and the "Not done yet" list brought up to date. Never owners' names; no screenshot
while a panel is open. Bundle C is also adding monthly figures to this file: keep the changes in their own numbered steps.

**1f. After a failed run**: already covered by the Needs you line and "Request an update". Check that a run after a failure starts from the
month the last finished run reached, and add a test if there is none. Build nothing if it holds.

The odd sales Tim is asked about are put right on live by hand, through the portal's own correction and remove functions, after his yes.
They are not in the migration and not in this file.

## Part 2. Small fixes, round 2

Page only:
1. A comparable from the Sales library that holds fewer of the library's photos than the library has offers **Bring the rest**, and the
   Send screen has a line that says so. A photo he took off on purpose is not nagged about: find a way to tell the two apart, or make the
   Send line a note that never blocks.
2. His typing in a comparable's private note can no longer drop the "Photos from an earlier listing." line.
3. After a send, a photo that was refused leaves no stray file in storage.
4. The note at the advertisement box shows when Sections first opens, not only after a save.
5. The second-way Public records card says the outage once (check: it may be done already).
6. A list refresh, or "Show on the card", that answers after he has moved to another page never touches that page's count, strip or picture.
   And the missing space in one line.
7. "Open it" on a kept capture that had in fact saved, then Save: say "your change is not on it" rather than drop the edit silently.
8. A real sign-out reached while opened offline clears the "No signal" bar.
9. When a kept capture sends itself, say so where he is ("Saved to Leads: ..." with a link) and take down the "Kept on this phone" line.
10. On a page that needs signal to start, when the signal returns clear the "No signal" line and offer the button again.
11. Unticking an Accept box no longer counts as typing.
12. Two tests tightened: no-signal (one lead, the upload after it, never two sends in flight at once, not "exactly one call") and
    portal-worker-real (trust its certificate by key, wait on events, not fixed sleeps).
First check each against today's code: several may have been fixed since. Say which, with the line, and leave those alone.

Database:
13. The send function itself refuses an advertisement that holds the contact line `{{reach}}`, on what would be sealed, in the page's own
    words. `agent_appraisal_send` was last replaced by 074: start from that.
14. The same library photo can't be filed twice on one comparable, two tabs in step included. Look at the live rows for doubles first
    (read only); the page treats the refusal as "already there" and cleans up its file. Bundle B is adding a preview path to the same
    table: keep this to a rule of its own.

## Part 3. Removing a property file that has guff on it (migration 096)

Tim's rule: a file can be removed when it only holds things he put there and nobody else has seen. The storyboard's pictures 1 to 3.
Reuse 058: `property_remove_block`, `agent_property_removable`, `agent_property_shelve`, `record_shelf`. A removed file is hidden, never
wiped, and comes back whole within 30 days.
- A document stops blocking only when Tim filed it himself and it was never shared, sent, sealed or used by anything formal. Anything
  that came from a client, a lawyer or a signing still keeps the file. When it can't be told who filed it, it keeps the file.
- History entries stop blocking only for a named list of kinds that are his own and that nobody else has seen. Any other kind, and any
  kind not known today, keeps the file.
- Everything else in the block stays exactly as strict: signing, agreements, ID checks, questions sent, sign-ins, appraisals sent, offers,
  forms after signing, checks sent, marketing. Check the tables added since 058 too (timeline, campaign, for-sale homes, rooms).
- `agent_property_removable` also says what goes with it, counted and named ("1 First visit", "1 draft appraisal", "1 document you filed:
  Record of title", "6 photos"). The confirm box lists it; Removed says it again with the days left. If something is added between looking
  and tapping, the tap is refused and the list is shown again.
- A removed file's documents and photos don't show anywhere else while it is in Removed.
- DIARY RULE (Tim, 25 December 2026, 7:58am NZDT): a touch (`crm_communications`, its tags in `crm_communication_links`) stays when a person
  or home is removed. Removing here only hides the property, so no touch or tag is deleted. A touch is never "guff that goes": the
  confirm box says "Your notes of calls and visits stay in the history" when there are some. Prove no tag row is lost.
- The page says why a file is kept, naming the thing.

## Part 4. The check for doubles (migration 097)

Tim's words, 20 December 2026: "a check for duplicate people, properties and goals, with a list for me to approve before anything is
merged." Pictures 4 to 7: one line on Home (Needs you) only when there is something to check; the list, with the reason for each; two
side by side; Join them, or Not the same. One pair at a time. Nothing joins by itself and neither side is chosen for him: Join stays off
until he taps the one to keep. The one with more on it may say so.

**What counts as a possible double**
- People: two live records with the same phone number or email, or the same full name at the same home. Two people who share a phone are
  normal, so the wording is "possible".
- Homes: two files whose addresses are the same by the portal's own address key. Not one in Removed. A pair already told apart
  (`filed_as_different`) never shows.
- Goals: two open goals of the same kind, for the same person at the same home. A closed goal beside an open one is not a double.

**Remembering "Not the same".** One small table for all three kinds (the pair, smaller id first, who and when), read by Tim only and written
by its function only. A pair never comes back unless he undoes it. It gets its row on the plan's Records map (the thread writes it). Before
making it, check that nothing held today does the job.

**Joining, one function per kind, all in one transaction**
- Reuse what exists: `lead_person_join` and `agent_person_link_resolve` (028, 063) for what they cover; `agent_property_shelve` for the home
  that goes. Extend, don't copy.
- Every foreign key to `crm_contacts`, `properties` and `leads` is on a list in the function's notes with what happens to it: moved, kept
  where it is (with why), or a reason to refuse. A key NOT on the list (ten other jobs are adding tables) that has rows for the record
  going is found from the catalogue when he taps, and the join is refused in plain words. Never moved by guess. Columns that point at a
  record without a foreign key are looked for too.
- Signed, sent and sealed rows never change, and keep the name and address they were signed with.
- PEOPLE: refuse when both have something formal (a sign-in, an ID check, a signed or sent agreement). When only one has, that is the one that
  must be kept, and the screen says so. An email on a person decides what they can open when they sign in, so the screen names the emails
  that will be on the kept record. The record that goes is archived and says which it joined. An opt-out on either stays an opt-out.
  Notes are joined under a dated line, never overwritten. A figure or name that differs stays as it is on the kept record, and the other
  goes into the notes.
- HOMES: refuse when both have something formal; the one that goes must be one Part 3 would let him remove. Notes, photos, documents, people,
  goals, touches and draft appraisals move. A First visit with its rooms, a disclosures check and a draft agreement write onto their own file
  as they are saved, so they never move: the file with one must be the one kept. Where both have one, the kept one's stays; the other's stays on the
  removed file and the screen says so before he taps. A buyer plan (085) is held to its home the same way: a home holds one. An area report
  (086) moves with its person, home or goal, as a save that points it at another home does it. The removed file reads "Joined to <address>" in Removed, with no Bring it back.
- GOALS: steps, notes, people, touches and wants move to the kept goal; the other closes as joined. Nothing on LockedOn is touched.
- Joining can't be undone with a tap: the screen says so. Keep on the record that went what moved and from where, enough to put it back
  by hand.
- Locks: Tim's taps lock in opposite orders, so follow the no-wait and retry pattern of 061, 068 and 069, with a race test: two joins at once
  the opposite way round, a join against a save on the same person, and against a removal.
- Texts and emails: a join sends nothing, starts nothing and signs nobody up; the sale texts' sign-ups follow the person and nobody is
  texted twice.

## Rules for the builder
- Live is READ ONLY: no migration applied, no rollback block run on live, no function deployed, no push. Test database work on a local
  PostgreSQL with stand-ins for Supabase's own parts.
- Before replacing a function, compare the live body with the newest file that defines it, start from that, and name the file in a comment.
- Always a WHERE on UPDATE and DELETE. Every new function: `is_agent()` check, `search_path` set, grants taken from public and anon.
- Additive only. No new table, but for Part 4's one. Signed, sent and sealed records are never touched.
- Write `onboarding/tests/data-care-practice.sql`: one block that undoes itself, `set local statement_timeout = '20s'` before it, no real
  client details, for Tim's practice run later.
- Every change adds or extends a test. NZ English, no em dashes, no sideways scroll at 390 px, light and dark.

## The order to go live, and to come back
After Buyer development (085), Area reports (086) the Appraisals bundle (089, 091, 092) and the "Same person" fix (083): 095, 096 and 097 each stop with a plain
message if those aren't there. 095 carries 091's and 092's changes to the functions it also replaces.
Going live: the migrations first, in order (095, 096, 097), then the push to main. `SALES-UPDATE-RUN.md` is read from main, and an importer
without 095 files a dry run for real; the run's READY CHECK is the second guard, not the first. No Sales library update may be running.
Coming back: the page and the steps first (revert and push), then the database (097, 096, 095).
With the Diary's migration: whichever goes live second carries both sets of changes to `lead_person_join`. 097 sets `properties.replaced_by`
only when that column is there. Each further foreign key another job adds to people, homes or goals needs a line in `double_known`: until
it has one, a join meeting such a row stops, and 097's practice run names the column.

## To undo
Migration 095 (a holding number) only adds and replaces; nothing is dropped, so it can be taken away again.

1. Just before it goes live, keep the old spellings. This only reads; its answer goes in the project's private files, never in this
   repository. On 24 December 2026 it gave 269 sales (69 St Clair, 182 St Kilda, 18 St Leonards) of 2,921, and nothing else changes spelling
   (no removed sale, home for sale, suburb group, correction or comparable):
   `select json_agg(json_build_object('id', id, 'suburb', suburb)) from public.market_sales where suburb is distinct from public.report_suburb(suburb);`
2. To undo: `node onboarding/tests/data-care-undo.js <that file> > undo.sql`, then run `undo.sql` as one migration. It drops the two
   triggers, the index and the three new functions, and puts back the bodies from the files that held them: 040 (`appraisal_joined_suburbs`),
   054 (`appraisal_suburb_sales`, `agent_market_sales_review`, `sales_medians`, `agent_sales_medians`, `agent_sales_library`,
   `appraisal_comp_library`), 062 (`agent_sales_run_start`), 067 (`for_sale_homes_rules`, `agent_for_sale_near`, `agent_for_sale_list`),
   091 (`sales_file`, `sales_file_advert`, `agent_sales_import`, `sales_correct_set`) and 092 (`agent_appraisal_send`), then the old spellings.
   Put the spellings back with the bodies: the old functions compare spellings as written, so an appraisal set up as "St Clair" would find
   none of the sales left under "Saint Clair". Sales filed since stay as "Saint".
3. The page and `SALES-UPDATE-RUN.md` go back by reverting this branch's commits and rebuilding. The run's new steps need 095, so they go
   back with it.

What an update filed meanwhile (a figure REINZ changed, a date moved, bathrooms and photos filled in, the "looked at" marks) stays: those are
the sales' own facts. `node onboarding/tests/data-care-undo-check.js` proves the undo on the local copy.

### Migration 096 (removing a file)
Nothing is dropped and no table or column is added. `node onboarding/tests/data-care-2-undo.js 096 > undo.sql`, then run `undo.sql` as one
migration: it drops the read policy and the four new functions and puts back 058's `property_remove_block`, `agent_property_removable` and
`agent_property_shelve`. Files already in Removed stay there and still come back whole within 30 days. The page goes back by reverting its
commit and rebuilding. `node onboarding/tests/data-care-2-undo-check.js` proves it on the local copy.

### Migration 097 (the check for doubles)
Take 097 away before 096. `node onboarding/tests/data-care-2-undo.js 097 > undo.sql`, then run `undo.sql` as one migration. It drops the new
functions and puts back `lead_person_join` and the two document functions (063), `agent_lead_reopen` (061) and `agent_property_shelve` (096).
- Undoing the migration does not un-join anything: what a join moved stays where it is, and the archived person, the file in Removed and the closed
  goal still say what they were joined to. No signed record is touched either way.
- The table of pairs left as two and the `joined` column go only while they are empty; once used they stay, with nothing reading them.
- 097 can be put on again after an undo, used or not: the table and the column are only made when they aren't there. But it brings back its own
  text of six functions later jobs have changed, so once those are live, put these on straight after it, in this order: `guard_property_document` from
  082_photos (it has the photo order's rules and stops an order being set any other way); `double_side` and `double_plan` from 098; and section 7b of 099
  (the three joins: interests, the picked picture, source and signs). Until then those are left behind in a join without a word. Tried on the
  local copy with everything on: after the four, every function, trigger, check and policy is as it was.
- If photos have moved between homes, 097's document guard stays on, because 063's would refuse any later change to them.
- After the undo a joined file could be brought back from Removed (empty of what moved), and a joined goal reopened.
- To un-join one pair by hand: each join wrote down what it moved (`custom.joined`, `record_shelf.kept.joined`, `leads.joined`).
The same check script proves the undo on the local copy, before and after 097 has been used.
