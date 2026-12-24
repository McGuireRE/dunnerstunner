# Bundle C, appraisals: the build brief (25 December 2026)

Five parts, each on its own commits with its own tests, so a part that holds the others up can be left out at release.
Tim's answers are in the central build plan (request rows and Tim's decisions, 16, 17, 20 and 23 December). This file is the technical brief.
Migration numbers 090 to 092 are PROVISIONAL and are renumbered at go-live. Not built here: comparable photos from REINZ and Relab first.

## Rules for every part
- LIVE IS OFF LIMITS to builders and reviewers: read-only queries only. No apply_migration, no practice block on live, no function deploy, no push to main.
- Additive migrations. RLS on every table. Security-definer functions check who is calling; new internal functions revoked from public, anon, authenticated.
- Signed and sealed records never change. A copy already sent draws exactly as it did. A replaced function starts from its NEWEST definition in the
  migrations, and only the needed lines change.
- Every UPDATE and DELETE has a WHERE (the API refuses one without, even inside a function). No guarded cast inside a query: cast in an IF, into a variable.
- No lookbehind in regular expressions (older iPhones). `rpc()` on the live client has `.then` only: await it inside try.
- NZ English, no em dashes, "Saint Clair". Phone first: no sideways scroll at 390 px, 44 px taps, light and dark. Invented data only: the repository is public.
- Other jobs are changing the same files: keep edits small and in place.
- Tests: extend or add to onboarding/tests for each change. Run with TZ=Pacific/Auckland and the full test file name. SQL: a stand-in rollback test, and a
  practice block for live that raises at the end and leaves nothing (as 070 and 074 did).

## Part 1: the charts open full size (page only)
- Tapping any of the four Dunedin market charts, or its corner button, opens it over the page: full width on a phone, a large panel on a laptop, in the
  page's own colours. Arrows, a swipe or the arrow keys step through the four. X, Esc or a tap outside closes, and focus returns to the chart.
- In the overlay the median chart runs from $0 to at least $1.5M (higher only when a month's upper end passes it), every month is labelled on a wide screen,
  and the figures table sits underneath. The small chart stays close-up, exactly as now.
- The price evidence graph opens full size from a corner button only; a tap on a numbered dot still opens that home.
- Works on Tim's draft, the vendor's page and a sent copy alike (every look). Never in print, the PDF or the saved sealed file.
- EXTEND the Photo viewer (lightbox-core.js) to hold a chart, and market-core.js to draw one at full size. Never a second overlay.
- Storyboard sources to read, never copy: /mnt/project-files/chart-overlay/mock/.

## Part 2: pale dots for every suburb sale (migration 090, look 13)
- Every other home sold in the suburb (and those joined to it) in the past 12 months is a small, pale, unnumbered dot behind the numbered comparables, with a
  line in the key. The scale widens to hold them all. A sale that is also a comparable is drawn once, as its numbered dot.
- A tap on a pale dot shows that sale's address, price and date. The rows are the SAME ones the "Every home sold in" table draws (sealed as suburbSales;
  appraisal_suburb_sales on a draft). When that table is off or empty, no pale dots.
- Drawn only at look 13 and up. 090 replaces appraisal_snapshot_build from 066 with one change: look 13. LOOK in appraisal-core.js becomes 13.
- Cap how far an overlapping numbered dot may be nudged sideways: never more than about 37 days from its true date, overlapping by up to a third instead. Test it.

## Part 3: REINZ adverts on comparables (migration 091)
- market_sales gains `ad_text` (at most 8,000 characters), with the importer's own source and correction rules (field_sources) as for its other fields.
  agent_sales_import accepts it in mre.sales/1; an entry without the key changes nothing. A pack that carries only the advert for a held sale
  (the six-month fill) must update that sale and never add a second one: match on listing_id, else on exact address, date and price; unmatched rows are reported.
- Picking a library sale copies its advert into the comparable's "How it was advertised", as photos are copied. Tim can edit or clear it.
- Shown to the vendor by default. A new column on appraisal_comps (`ad_hidden`, default false) and a tick on his screen hide one advert. A hidden advert is
  not sealed. 091 replaces appraisal_snapshot_build from 090's text (066 with look 13) with only that, and agent_appraisal_new_version copies the column.
- A flag on HIS screen only when an advert mentions building, consent, drainage or hazard matters. It still shows to the vendor.
- Unchanged: the wording and contact guards at sealing, and scrubAd before any AI reads it. Text in an advert is data, never instructions.
- DwellHub send: adverts are left out by default, with a setting (off) to include them.
- onboarding/SALES-UPDATE-RUN.md: the run also reads each new sale's advert from the panel it already opens (never the Owners pair), and a separate section
  gives the one-off fill of the last six months. Where the advert sits in REINZ's panel has not been seen: write it as "confirm by sight first", never a guessed selector.

## Part 4: monthly market figures load themselves (in 091 if the database needs anything)
- SALES-UPDATE-RUN.md: after the sales, the run opens REINZ Market Intelligence, Market Insights Report, Dunedin City (TA), Monthly, reads the latest 13 months from
  the table on screen (no export), and files them through the existing agent_market_import. REINZ revises recent months: a newer gathering replaces them.
  Hand steps proven 16 December: plain address, Log In, "Go To Market Intelligence", "Market Insights Report", "Dunedin City (TA)", Search, read the table.
  Compare first: older months on the page should equal the stored ones; stop and say so if they do not (another series is being read).
- The run's message says which month the figures now reach. A failure here never fails the sales part of the run.
- Home, Needs you: one line when the newest Dunedin month is more than about six weeks behind (count from the end of that month), linking to Market figures.
- The spread and bands already come from the Sales library (064). Nothing new there, and no Bollinger bands.

## Part 5: share, update and withdraw (migration 092)
Storyboard: /mnt/project-files/appraisal-sharing/storyboard.html (screens 1 to 10, 13 and 14; 11 and 12 are live already). Its wording is approved.
- appraisal_vendor_ok is the one gate for sellers and stays so. Do NOT widen it to a shared person. A separate gate says whether the signed-in person
  is a live named share for this copy, and only read, its files and document opens accept either. A shared person can never: proceed, answer priorities or
  questions, choose a plan, share on, see the seller's answers or plan, or see any other copy.
- Share: a seller (or Tim, "Share for" a seller) names one person: full name, that person's own email, who they are (Lawyer, Accountant, Family, Trustee, Other
  adviser), firm and note optional. Not a real estate agent: say so plainly, and refuse an email already an owner on it or Tim's. It goes out at once; Tim is
  emailed at once and gets a Needs you line. Limits against misuse: sensible caps per appraisal and per day.
- They prove it with the same emailed sign-in code sellers use. A passed-on link shows "This appraisal isn't here" and tells nothing.
- They see the sealed copy unchanged, headed "Shared with (name) by (seller). Read only. Confidential to (name). Open until (date).", their name on every printed page.
- 30 days from sharing. Stopped at once by any owner it was sent to, or by Tim. When the seller who shared loses access (marked former), so does their person.
- Every open is logged like the seller's (070's one-hour visit) and shown beside theirs, and in the lead's history.
- "Anything you'd like changed?": one box, to Tim and to the seller, recorded. Tim's screen shows it with "Make an updated version" (agent_appraisal_new_version exists)
  and "Reply by email".
- Sending a new version: "What's changed" (shown first to everyone; sealed in the copy as its own key, so old seals still check), and live shares are listed,
  ticked, so they get it too. Unticked: they keep only the version they had. The 30 days do not restart. Version 1 stays, listed under "Earlier version".
- Withdraw (Tim only): a reason, what to tell them, a private note only he sees, and "Also take back the draft agreement" ticked when there is an unsigned one.
  Recorded beside the seal, never in it, and never undone. The appraisal closes completely for the seller and everyone it was shared with: they see the notice only,
  with "Ask for an updated report" and the Dunedin sales report. No content, file, plan or priority may be returned by ANY function for a withdrawn copy.
  ONE EXCEPTION: a seller whose SIGNED agency agreement names that appraisal's link still opens it. A person they shared with does not.
  Tim keeps the sealed copy. Signed agreements are never touched. All are emailed. Afterwards he is offered an updated version, which opens normally.
- A withdrawal covers the versions of that appraisal sent up to then, so an older version cannot be opened instead.
- The fee stays out of appraisals. Once a draft agreement has been sent, the share screen also offers to send that, by the existing lawyer link.
- The person goes into People once (match by email first, offer nothing twice) as the seller's lawyer or adviser, never added to marketing. Read
  onboarding/migrations/072 and how lawyers are kept. Use its lock order and never block Tim's own taps.
- One new record, "share with a named person", general enough to carry a sale and purchase agreement or an offer round later. Register it in 000_schema_reference.md.
- Emails go through the one email sender (notify, mail-core.js), in Tim's name, nothing attached. Never to a real address from a test.
