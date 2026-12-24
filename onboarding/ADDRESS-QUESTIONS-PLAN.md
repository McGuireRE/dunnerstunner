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
Texts are ON on live. Only on Tim's "ready", then "put it live", each step checked before the next. First, on its own, the practice run
(tests/address-questions-practice.sql, which undoes itself; about 1 to 2 seconds on a live-like copy, run with
`set local statement_timeout = '20s'` in the same call): five to eight minutes past an hour, never between 9:45 and 10:30am.

Nothing here can break in any order: each new part works with each older one, both ways (tests below). Pages first, as for 078. The cost of
that order is small: until step 4 the questions are asked but the two own-a-home answers are not kept (an address is, as ever). Whoever
answers then is asked again on their next visit, unless they have opened their emailed report by then. So do steps 1 to 4 in one go.

| Step | What is done | Until the next step, with texts on |
|---|---|---|
| 1 | Push the branch. McGuireRE/portal, from that commit: sales-report/index.html (the only page of the two sites' that changed; sale-texts/, the shell and sw.js are as they are) | A text's link opens the new page. After "Yes, show me more" the questions are asked. Today's door drops the two answers and says ok; an address is kept and goes to the lead as from the report; a refused address says why. Everyone reaches the email. |
| 2 | Merge to main: packages gets the same page (older links), and Tim's portal screens | The same on both sites. Tim's lead page shows no "Owns a home", as the database gives none yet. Wait 10 minutes for the site cache, then check both addresses show the new page. |
| 3 | Database: 079 (after "ready" and a clean practice run). Two minutes past a quarter hour is a good time: it holds the sign-ups' table for an instant | The page is now told when an address is already given, so it isn't asked twice. The door still drops the two answers. Nothing else differs. If 10am came round here, the texts go as usual: 079 touches nothing that sends. |
| 4 | Door: sales-report deployed at the merged commit (JWT check off, as now) | Done. The answers are kept, the lead's words gain their line, and the lead page says "Owns a home". Check with Tim's own mobile and a sale text's link. That adds a line and perhaps an address to his own test lead. |

If a step fails, stay at the one before: every state above can stand for days.

The other order (079, the door, then the pages) is just as safe and loses no answer, as today's page asks nothing and works on the new door
and database as it is. Worth choosing if the pages can't follow straight on.

Undo, only as far as needed, with texts left on throughout:

| Step | What is undone | Then, with texts on |
|---|---|---|
| 1 | Pages: sales-report/index.html as in cb072b7, on McGuireRE/portal and on main | No one is asked. "Yes, show me more" goes to the email, as before. Someone on a question who reloads gets a page of their text's own, and goes on from there. This alone is usually enough. Answers kept so far stay on Tim's lead page. |
| 2 | Door: sales-report back at cb072b7 | The two answers are dropped again. With the new pages still up, they are asked for nothing, so undo the pages first. |
| 3 | Database: the three functions again from 078_text_signup.sql (the notes at the top of 079). Leave the two columns | As before 079. Tim's lead page no longer shows the answers; the lines in the leads' words stay. The new page and door work on it too. |

Never drop the two columns: they are people's own answers.

Proven by tests: the new page on an older door or database, today's page (cb072b7) on the new ones, and that page put back while someone is on
a question (tests/text-signup.test.js); 078's own function given 079's answers (tests/text-signup-race.js, first case); the new door on
an older database (tests/text-signup-fn.test.js); 078's three functions put back over 079 and 079 again, by hand on the stand-in. By reading only:
today's door (cb072b7) with the new database: its `more` passes on the address, timing, call and consent alone.
