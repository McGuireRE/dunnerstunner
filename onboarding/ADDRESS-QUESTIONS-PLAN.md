# Address questions for text sign-ups (build brief)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md). Thread "Text sign-up 23Dec".
Tim: "Yes to all seven" (7:15am NZDT 24 Dec 2026) to the drawing https://claude.ai/artifact/DHZgph2hR46JrRZef65Egz (these are its
pictures 8, 9 and 10), and "Build it" (card, 6:40am 25 Dec 2026). A build only: his "ready" (practice run) and "put it live" are
still to come. Live is read only for every builder and reviewer. No text or email is sent by any test.

## What he agreed, in order
Only on the early pages of someone who signed up by text and hasn't given an email that is proven (078's wall). After "Yes, show me
more" or "See these and more":

1. "Do you own a home in Roslyn?" (the suburb of the text they opened, else their first suburb; "in Dunedin" when there is none).
   Line: "Tell us and we'll set your report up to suit." Buttons: "Yes, in Roslyn", "Yes, somewhere else in Dunedin",
   "I don't own a home in Dunedin". With no suburb: "Yes" and "I don't own a home in Dunedin".
2. Either yes: "What's your address?" / "Tim can pick out the sales most like your home." One address box, "Next", "Skip for now".
   The appraisal line on this page reads "Want to know what it could sell for?" before its usual link.
3. "I don't own a home in Dunedin": "Do you own a home somewhere else?" / "Outside Dunedin, in New Zealand or overseas." Yes, No, Skip.
4. All of them then go to today's email page, unchanged, and on from there as today.

His rules: nothing here is required; one question at a time; an aside, never the focus. "I don't own a home in Dunedin" never marks a
poor lead: nothing about the lead's kind, status, step or order changes because of it. No price anywhere new. Not in this job: which
town, a referral, any other question, and any change to the emailed sign-up or the texts themselves.

## How
- Page (`sales-report/index.html`, the early pages): three more views beside `email` and `sent`, with the same history (Back goes to
  the page before, a reload stays put). Asked once: whoever has answered goes on from the first question not answered or skipped, so
  someone with everything answered goes straight to the email. A skip is remembered on that device for that visit only.
  An own-a-home answer is saved as they go on; if saving fails they still go on (it is an aside). An address that can't be taken says
  why under the box, with Skip still there.
- Saving: the door's `more` action and `report_public_more` (068, 078), which already keep the address on the sign-up and its lead with
  every lock and rule settled in eight reviews. Reuse them. The two new answers go through the same action.
- Database, migration 079, additive: two small columns on `report_signups` (own a home: here, elsewhere in Dunedin, no; own one
  somewhere else: yes, no; both empty until answered, each with a check), no new table. A changed answer replaces the last. The lead's
  words gain one plain line when an answer is new or changed. The suburb named in that line is checked against the library, never
  taken as typed. `more` tells the page what is answered, never the address itself.
- Tim's lead page (the sign-up's card, `agent_report_signups`): "Owns a home: in Roslyn", "elsewhere in Dunedin", "not in Dunedin",
  "somewhere else". Nothing shown when not asked.
- The report page is within 60 characters of its size limit in tests/sales-report.test.js. Make room by trimming repeats first. If the
  limit has to go up, only by what these pages need, and say so in the report.
- Old and new together: new page on today's door and database (the answers are dropped, the flow still reaches the email), and today's
  page on the new ones. Test both.
- Both pages are copied to McGuireRE/portal at go-live.

## Tests
- `tests/text-signup.test.js` (or a new file): every path, back, reload, skip, a failed save, asked once, 390 px with no sideways scroll,
  light, dark and fun looks, focus moves to the new heading, no em dash.
- The door's test file, the lead page's test, and a rollback test for 079 with a practice block for live, built like
  tests/text-signup-rollback.js. The block must be quick on live: seed a copy with live-like numbers and `vacuum analyze` it first,
  `discard plans` before any step that adds thousands of rows, and look for a whole made-up number or word, never a few digits
  (live's sale ids hold them by chance).
- 071's, 077's and 078's own rollback tests still pass with 079 on top. The race test covers two answers at once.

## Go-live
Pages first (McGuireRE/portal, then main), then 079, then the door, as for 078. To be written out here before review.
