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

## Database (one additive migration, 080_area_reports.sql for now; the number is settled at go-live)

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
