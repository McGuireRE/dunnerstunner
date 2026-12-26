# Area reports: made from a lead, a person or a property (build brief)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md): Tim's decisions, 25 Dec 2026, 8:04am NZDT.
Bundle E, thread "Area reports 25Dec". Storyboard he said yes to: project files area-reports/storyboard.html
(https://claude.ai/artifact/RhU8s9k4H3ouNEJLHrDvti). The look of the report is his area-report template (the approved
"Brighton" page): copy its look, never its content (it names a real person).

Live is READ ONLY for every builder and reviewer: no migration, no function deploy, no rollback block on live.
This repository is public: made-up people, streets and prices only in code, tests and notes.

## What he agreed

1. The hand-made reports stay as Claude pages. New ones are made in the portal.
2. A report Tim makes for one named person and sends himself opens with no sign-up.
3. A buyer's report starts from People. There is no "Prospective buyer" mark on a lead. Buyers are a kind of person.
4. For a buyer looking at one of Tim's own listings the featured sales are chosen by floor area, never by price.
5. A report stays as sent until he taps "Update it", which makes a new sealed copy on the same link.
6. Every visit is told to him as appraisal visits are (070): one visit is all opens within an hour.
7. For buyers, wide tolerance on any filter (his words, 25 Dec): floor area starts at 20% either side, not 10%, and he can
   choose 10, 20, 30 or 40%. A buyer's price range gets a "Widen" button (10% more each side a tap). Nothing in the chosen
   suburbs is ever hidden from a buyer: the chart and full list always hold every sale. Matching buyers to a home is
   another job; do not build it here.

## Standing rules that bind this page

- Tim types the price range himself, every time. The boxes start empty. The portal shows the count and never suggests one.
- Every sale in the range starts ticked, sections and acreage included and labelled. Unticking removes the tile only.
- Facts only. Not an appraisal. No "worth", no advice on what to offer, nothing about another agent, their vendor, or a
  vendor's expectations. Nothing is ever drawn from notes, first visits, answers or any agent-only record.
- The review is quoted word for word from tim_reviews. Clips come from the header library, with the credit.
- Sellers get the booking link; buyers never do. A buyer on Tim's own listing sees the line that he acts for the sellers and
  that a lawyer, lender or registered valuer can advise independently.
- Nothing is sent by the portal. Copy the link, open a text on his phone (sms:), or (only where the person has invited
  email) open a drafted email for him to send. "I've sent it" is his own tap.
- Sending a seller lead's report marks the lead "Prospective seller" with its date. The lead stays a lead until "I've
  connected". Nothing goes to LockedOn or ActivePipe, and no person is made.
- "Pine Hill suburbs" (Pine Hill, Liberton, Dalmore) always go together (suburb_groups). St and Saint are one suburb, shown "Saint".
- NZ English, no em dashes, 390 px with no sideways scroll, light and dark.

## Database (one additive migration, 086_area_reports.sql for now; the number is settled at go-live)

- `area_reports`: id, kind seller | buyer, contact_id, lead_id, property_id (each optional; at least one of them), own_listing,
  subject address and facts as used, suburbs and the main suburb, choose_by price | floor, range, floor tolerance, left-out
  sale ids, clip, review, status draft | ready | sent | off, slug, token hash, sent_at, sent_how, made and changed times.
- `area_report_copies`: one sealed copy per "make" or "Update it": report, version, content jsonb, made_at, a sha256 of the
  content. Never changed or deleted (a trigger, as appraisal_snapshots has). The link shows the newest copy.
- `area_report_visits`: report, copy, at, visit number, told_at. Use 070's advisory lock and one-hour rule.
- `leads.prospective_seller_at`. Set on "I've sent it" for a seller report with a lead; "Not sent after all" undoes both.
- RLS on all three. Agents read. Writes only through security-definer functions that check is-agent the way the others do.
  Anonymous callers reach nothing: the public door is one edge function on the service role.
- Read sales only through sales_library_read (Tim's corrections, left_out and spelling applied). Reuse report_suburb,
  suburb_groups, report_window. Medians count homes on residential sections only (his 10 Dec table: sections, lifestyle and
  homes over 5,000 m² are labelled and out of the medians), and a suburb shows a median only with three or more homes.
- Subject facts: prefilled from the property profile. If Tim fills one that is missing, it is saved to the property profile
  through the existing save function, so it is entered once. With no property, it stays on the report.
- The send is written where a lead's or person's touches already show (find how 069, 070 and the lead page do this; never a
  new history table).
- Follow the lock order in the existing lead functions; keep lead writes to one row. An UPDATE or DELETE always has a WHERE.

## The link

- portal.dunnerstunner.co.nz/area/<address-or-suburb-slug>-<code>. The code is at least 12 characters from a secure random
  source, because the page names a person: a short code can be guessed. Only the code's hash is kept, plus what is needed for
  Tim to copy the link again (follow how 068 rebuilds a token from an hmac; do not store the token).
- An unknown, turned-off or badly shaped link gives the same plain page ("This link isn't working. Ask Tim for a new one").
- noindex, no referrer, no share preview that names the person or the address.
- Tim's own preview reads through an agent function, never the link, so it is never counted as a visit.
- "Turn this link off" for a report sent to the wrong person, and on again.

## The door

New edge function source fn/area_report_handler.ts (deployed as area-report, pinned, sign-in check off like sales-report):
open (the copy, records the visit), photos (signed addresses for the copy's own photos only). The limits, network keys, CORS and
body bounds are shared from the sales report's door, not copied. Tim's email for each visit goes through the one sender
with its own kind, once a visit (told_at). A page load by a link-preview robot must not count: the visit is recorded only by the
page's script call.

## Pages

- The public page: area-report/index.html, built by build.py as sales-report/index.html is, with Charts (market-core.js) and the
  photo viewer (lightbox-core.js) inlined. The shell's address rule in build.py learns /area/...
- In the portal: "Make an area report" on a seller lead, on a person and on a property; the steps on the storyboard (set up,
  check the sales, preview, send); "Area reports" list with New, Update it (with the count of sales since) and the visits; a
  line on the lead, person and property. A buyer lead has no button of its own: its person does.
- A draft saves as he goes and can be thrown away. A made copy can't.
- The other threads are changing Leads, People, the sales report page and door right now. Keep this job's code in its own block of
  app.js and its own files, with the smallest possible hooks elsewhere. Do not change sales-report.js, its page or its door
  beyond exporting what is shared.

## Tests

Extend the mock. Add area-reports.test.js (screens at 390 px, light and dark), area-report-page.test.js (public page), a door
test, and area-reports-rollback.js/.sql plus a practice block built from the final migration, all on the local stand-in. Prove at
least: a stranger reads nothing; a link opens only its own report; a turned-off link opens nothing; a sealed copy can't be
changed, even after a sale is corrected; two opens together are one visit; the buyer version has no booking link, no price range
on an own listing (also not in the data sent to the page) and no private field; unticked tiles stay in the list and chart;
"Prospective seller" is set and undone; St and Saint count together; no agent-only text can reach the content.

## Not in this job

The public Dunedin sales report, a report that builds itself from a typed address, the quarterly seller update, buyer matching.

## As built (25 December 2026; branch claude/project-thread-j3vxx8; 086 NOT applied, nothing deployed)

- Database: `migrations/086_area_reports.sql` (see 000_schema_reference.md). The independent review's findings are fixed in it (25 December).
- The door: `fn/area_report_handler.ts`, `fn/area_report.ts` (deploy as `area-report`). From the sales report's door it takes the CORS, network
  key, body bounds and times; that file only gained the word `export` on four names. Tim's email is kind `area_report_visit`.
- The report is drawn once, in `src/area-report-core.js`, for both the link's page and Tim's preview. The page: `src/area-report.html` and
  `area-report.js`, built to `area-report/index.html`. The shell (404.html) sends any /area/... address there; `portal/sw.js` leaves it alone.
- The portal: its own block in `src/app.js` ("086: Area reports"): the list, set up, sales, preview, send. Hooks: two routes, one part on a
  seller's lead, one card on a person, one fold on a property, one line on Appraisals. Styles are one block at the end of `styles.html`.

### Choices made where the brief is silent

1. Tim's booking link is not in this repository. He types it once, on a seller's report ("Your booking link"); until then a seller's report
   has no booking button. It is kept in `site_profile.booking_url`.
2. "Invited email" is read as: an email they gave (not one found), not opted out, not bounced, on an active person who has not opted out of
   marketing. Otherwise the email button isn't shown.
3. For a buyer's report with an address Tim answers "Is this one of your own listings?" Yes or No, before "See the sales"; the database refuses a
   preview or a report without it. A home found among his property files (stage signed, live or under offer, the whole address matching) is
   Yes by itself and can't be made No. The same number and street with another suburb, or none, is only named beside the question ("This
   looks like your listing at ..."). A changed address asks again. Yes means floor area, and clears any range from the row and the page. If a
   home becomes his listing after the price was typed, every step shows it by floor area, the preview says the choice has changed, and
   what it shows is exactly what is sealed. If a price copy is already on the link, the portal warns him; that copy stays until he taps
   "Update it" or turns the link off.
4. A lead's or property's report is a seller's. A person's asks seller or buyer.
5. Up to 16 suburbs and 100 photo tiles a report. A new report starts with the suburbs he last chose for that main suburb.
6. Sales left out in the Sales library are out here too. Unticking here only takes the photo tile away.
7. The rate limits are counted together with the sales report's.
8. "Prospective seller" counts from the earliest send still standing. "Not sent after all" takes away the touch (from migration 100, the Diary, it stays with that written under it), and puts the last contact
   back only when nothing has happened since. The mark shows on the lead's own page, not in the Leads list.
9. "Update it" in the list, "Turn the link off" and "Throw away" each ask first.
10. A person joined to another by "Same person" is followed to the one that was kept.
11. A visit email that fails is tried again by the next open, a minute or more later. Visits have no line in Home's "Needs you".
12. A fact he types about the home (bedrooms, floor, land) is on the report at once, and goes to the property's profile only when he taps "Make
    the report" or "Update it": once, and only where the property still has none. Saving never writes to the property. An address changed to
    another one starts with none of the old home's facts, for a seller's report with no property file too; a corrected spelling clears them as well.
13. Setting up saves a part at a time if a save is refused: the good ones are kept, the refused box stays as he typed it, marked with why, and he
    can't go on to the sales until it is right. A save with no signal is kept and goes again by itself every 4 seconds. "Saved" shows only when
    everything on the page is.
14. A page left open keeps the photos of the copy it shows after "Update it": the photos call names that copy's version, and a version the report
    never had is answered as a dead link.
15. "Not sent after all" works in any order: the date of the contact before goes to the later report still marked sent, so the last contact is
    always the latest thing that really happened.
16. "Have a look:" stands where the storyboard used "worth"; the step "Check the sales" is shortened to "Sales" on the chips.

17. A figure he puts right in a report is put right on the property too, only where that report put it there and nobody has changed it since.
18. Two screens open on one report: an answer or a fact about a home the other screen has since changed is refused, and he is shown the new home.
19. "Update it" waits for what he changed to be saved. If something can't be, he is taken to it and nothing is sealed.
20. The list and the Send page say when a copy chosen by price is still on the link of a home that is now his own listing, found or by his Yes.
21. A likely listing is not pointed out when the numbers are written differently (20A for 20, a unit, a lot, a range). The question is still asked.

### Going live, in this order

1. Take a fresh number if 086 is taken. Run `tests/area-reports-practice.sql` on live (it ends in ROLLBACK with "151 of 151 checks as expected;
   none failed", and leaves nothing).
2. Apply `086_area_reports.sql`.
3. Deploy `area-report`, pinned to the pushed commit, with the sign-in check off, like `sales-report`. Nothing opens it yet.
4. Merge (rebuild after the merge: the built files hold every branch's work).
5. Copy 404.html, portal/index.html, portal/sw.js and the folder area-report/ to the portal repository. Until then a link made
   in the portal opens nothing.
6. Tim opens the portal once on his phone with signal, before he opens any area link. His phone then takes the new offline helper; the old one
   answers an area link with the portal instead of the report.
7. Tim types his booking link on his first seller's report. He tries it all with a throwaway report first (one for himself), never one meant for
   somebody: opening its link counts as a visit and emails him. Turn the throwaway's link off afterwards.

### Undo

- Screens: put the previous build back, there and in the portal repository. Links already sent then no longer show the report; the
  reports, copies and visits stay in the database and work again when the pages return.
- One report: "Turn this link off". All of them: `update public.area_reports set status = 'off' where status in ('ready', 'sent')`, or take
  the `area-report` function away.
- Database: leave 086 in place; nothing else reads it. The three tables, two columns and `area_report*` / `agent_area_*` functions can be
  dropped only while there is no real report in them, and only on Tim's say-so.
