# Sale texts: a sign-up page of their own (build brief)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md): Tim's decisions, 23 Dec 2026, 8:32pm.
Thread "Text sign-up 23Dec". Storyboard: https://claude.ai/artifact/1vVi3fZk7Xbdx5h4ZNo7t1 (project files text-signup/).

Tim's words: 8:25pm "make this an onboarding process of its very own ... stand independently and I can put it out to
people"; 8:26pm "I also do want that same panel inviting people to do it via the web page as well"; 8:32pm "1-6 as
recommended. Build it". That is a build only: his "ready" (practice run) and "put it live" are still to come.

Live is read only for every builder and reviewer.

## What he agreed

1. Name and mobile, no email. 2. (Replaced, see "Second part" below.) 3. dunnerstunner.co.nz/texts.
4. A front page button, and the panel on the public sales report as well as inside it. 5. 200 texts a day, not 50.
6. Built before job 2(b).

## Order of events

1. The page (or the panel): suburbs (077's picker), first and last name, NZ mobile, the consent words. Hidden field and
   form stamp as the report's form has.
2. One text: 077's report_text_confirm, unchanged. The page says "Check your phone".
3. The tap: the number is checked and texts are on. The person and lead are made here, never before. What opens is in
   "Second part" below.
4. Daily sale texts, STOP, change suburbs and stop: as 071 and 077, nothing new.

## Database (the next free migration number; additive; full review, practice run)

- report_signups.email may be empty, but only on a sign-up made by this way in (a check: an email, or a mobile and the
  new way in). One sign-up a mobile among those with no email (partial unique index). The email index stays.
- New function report_public_text_signup, service role only. In one step: the guards, the sign-up, the 'sold' request
  (waiting, every suburb, consent words and time) and the first text queued. Reuse 068's limits and bot guard, 071's
  number rules and 077's suburb checks by calling or sharing them, not by copying them.
- **An anonymous form never changes anything already on record.** When the number already has a request, the answer on
  the page is the same as for a new one, so it gives nothing away. A number still waiting gets one more first text once
  the last is a day old, at most 3 in 30 days, with the name and suburbs first given. For a number already on, nothing
  changes and the text only carries its own link, once in 7 days at most. A stopped number is not texted.
- A stopped number has to be told something useful without revealing it to a stranger. Settle the wording in review.
- The first open: report_signup_join matches by the proven email today. With no email it always makes a NEW person with
  the checked mobile, then lead_possible_same asks "Same person?". A mobile match never joins people by itself. Keep
  the lock order and no-wait retry (project memory, portal-db-locking).
- The lead's came_from says the sale texts page, with its tag. report_signup_join, 069's trail and others find leads by
  came_from like 'Dunedin sales report%': check every reader before choosing the words.
- Read every use of the sign-up's email and allow for none: 069 (Relab lookup, trail), 071 and 077's
  agent_report_signups, the door's call email, the lead page, "Email it to me".
- The cap: 200 in 24 hours, in one place. Tim is emailed once at 160 and once at 200, and both emails say the right
  number. Over the cap a sign-up is kept and its first text goes with the next morning's run, before that day's sale
  texts, and the page says so. The confirm text's 7 day and 30 day clocks start when it is sent.
- An untapped sign-up is cleared after 30 days, as 068 does.

## The door (fn/sales_report_handler.ts)

One new action. The same CORS, body limit, network keys and spam answer as signup; the text goes through fn/texts.ts.
Texts off or held: the page says texts are paused and points to the emailed report, and nothing is kept.

## Pages

- Take 077's picker and form out of sales-report.js into one shared file, used by the card in the report, the new panel
  on the public report and the new page. One set of words (report_texts_ask).
- New page sale-texts/index.html, built by build.py, in the report's look with the same look button. Share preview tags.
- The public report: the panel under the emailed-report form. Someone whose device already holds a report link never
  sees a second sign-up.
- ?from= is kept through a reload and saved with the sign-up, as on the report.
- dunnerstunner.co.nz/texts: a small page in McGuireRE/dunnerstunner-home that keeps ?from= and forwards to the new
  page. It carries the share preview tags itself. The kept link and the door's allowed sites then need no change.
- The front page: a third button between the two there now, "Text me when a home sells", ?from=front. Built and tested
  in front/, then copied to dunnerstunner-home.
- Copy the report page and the new page to McGuireRE/portal at go-live.

## Tests

A new browser test for the page and both panels (390 px, light, dark and fun, no sideways scroll); the door with fakes;
the front page button; a rollback block for the database; a race test (two sends at once for one number; the tap while
Tim has the lead open); the practice block. No test sends a text or an email. Whole suite on the final commit.

## Not in this job

The texted code for the report, Save my contact, a market update yes, adding an email later, and STOP by type of text.
The texted code should reuse this job's number check.

# Second part: one home per link, then "see more" for an email

Tim, 23 Dec 2026, 9:03pm to 9:04pm (spoken): "I'd like to have the text message bring up a specific property when the link is
tapped. And nothing more. And then an offer of, do you want to see a complete sales report for the suburb? And that's when
their email goes in." ... "every time they click through, they should be asked, would you like to be able to see more?" ...
"I don't want to be giving away the whole report without having their details. And I'd like to make sure that I've married up
their name and texts and emails all into one profile." Drawing: https://claude.ai/artifact/DHZgph2hR46JrRZef65Egz (project files
text-signup/drawing-2/page/). His answer to its seven questions, 24 Dec 2026, 7:15am: "Yes to all seven".

## What he agreed

1. A text covering several sales: one home in full (the first one named in the text). The others by address only.
2. The price shows on that one home's page.
3. The full report arrives by email, so the email is proven by opening it.
4. A match on mobile alone, or a second record that already exists, asks "Same person?". Nothing joins those by itself.
5 and 7. The address questions are a second job. Not built here.
6. A small "Ask Tim for a free appraisal" line on the early pages.

## Rules

- **The database holds the wall, not the page.** A sign-up with no proven email gets no report rows, no price and no photo
  except for the one home of a text that was sent to it. The other homes in that text come back as addresses only. Test
  every door action with such a sign-up's link, not only the one the page calls.
- Every sale text's link, for every reader, opens the one-home page. The home is read from the text's own log row
  (text_log.sale_ids). For someone whose email is proven, "Yes, show me more" opens their report at once, on that suburb.
- The first text's link (and "already on") opens "Your texts are on", with change suburbs, stop, and "see more".
- An older text with no homes in its log row, or a home since left out or gone, opens the "texts are on" page kindly.
- A reload of the one-home page shows the same home. The code never stays in the address bar.
- The email step: one field. The name and mobile are already known. It sends the report's usual email and says "Check
  your email". The sign-up's email is set only when that link is opened. The same answer is given whether or not the
  email is already known here. 068's limits on emails sent to one address and from one sign-up apply.
- One profile: opening that link puts the email on the same sign-up, person and lead as the mobile, with texts still on.
  When the email already belongs to another sign-up or person, the reader gets their report, nothing of the other
  record's is shown on the phone, and Tim is asked "Same person?" through the existing question.
- A device that keeps a no-email link and opens /sales-report/ sees the "texts are on" page with "see more", not an error.
- The appraisal line, for someone known: the existing "Ask Tim to call me" (same records, same email to Tim), one tap with
  their checked mobile. On the public sign-up page, where nobody is known yet: whatever public way to reach Tim exists
  now. No new table and no new kind of request.

## Words

- Sale text, one home: "Just sold in Roslyn: 12 Sample Street. See the home and its price: (link) Tim McGuire, McGuire
  Real Estate. Reply STOP to end." Several: the same start as 077, then "See the first one and its price: (link)".
- The offer line on the page and panel: "A short text when a home sells in the suburbs you choose, with a link to see the
  home and its price." The privacy line, the "already on" text and anything else that promises the report with the text
  must change to match.
- Never a price in a text. The first text is unchanged.

# After the independent review

- An ask to be called ("Ask Tim to call me" and the appraisal line, one record) counts while Tim's step for it is open; with no step to
  read, for 14 days (report_call_open). Then the line is back, and asking again sets the time, makes a step and emails Tim. A repeat while
  it is open stays silent, so he gets at most one email for each step he finishes, or one in 14 days where there is no step.
- The page says a text is on its way, never that one was sent. The answer comes at one fixed time (1.5 seconds) for every number, the text
  or email goes in the background, and one that failed is never told to the page: a first text goes with the next morning's run, an email can
  be asked for again.
- The morning's run skips a number whose texts are stopped or on through any other sign-up.
- With the emailed link the mobile is neither shown nor changed. Changing suburbs and stopping stay open to it: a stop is always honoured.

# Go-live

Only on Tim's "put it live", after the practice run on live (tests/text-signup-practice.sql: eight minutes past an hour is a good time; never
near 10am, nor on the quarter hour when the replies are read). Turning texts on is its own step (SALES-TEXTS-PLAN.md section 8), and the
safest order is this one with texts still off, then texts on. Each step waits for the one before to be checked.

| Step | What is done | Until the next step |
|---|---|---|
| 1 | Database: 078 | Everything works as it does today. The live door has no sign-up, so no one can be on record without an email. Sale texts say "See the home and its price" at once; the link opens the full report on that suburb. The day's limit is 200, but the live door's email to Tim still says 50. |
| 2 | Door: push, then sales-report deployed at that commit (JWT check off, as now) | The pages do not use the new actions yet, so readers see no change. Tim's emails have the right numbers. |
| 3 | Merge to main: packages.dunnerstunner.co.nz gets /sales-report/, /sale-texts/, Tim's portal screens and the forwarding for the new address | Every sale text's link points here, so from now it opens the one home. The panel and /sale-texts/ take sign-ups while texts are on. Nobody is sent there yet. portal.dunnerstunner.co.nz still has the old report page, which works with the new door as before, with no panel. |
| 4 | McGuireRE/portal: sales-report/index.html, sale-texts/ (index.html and share.jpg), portal/index.html as index.html and 404.html, and sw.js | Both addresses are the same. Only the front page and /texts are missing. |
| 5 | McGuireRE/dunnerstunner-home: front/index.html, and front/texts/index.html as texts/index.html | Done. Step 5 is last because its links go to portal.dunnerstunner.co.nz/sale-texts/, which is not there before step 4. |

A new page that meets an older door (a step out of order, or the door put back) shows no panel, and /sale-texts/ says texts are paused: the
new door says it takes the sign-up (texts.signup) and an older one never does. The email step then says something went wrong.

Undo, the other way round, texts off first (offer_settings.texts_on), and only as far as needed:

| Step | What is undone | Until the next step |
|---|---|---|
| 1 | Texts off | No new sign-ups; the page says texts are paused. No texts go. A stop on a page and a STOP reply still work (replies are read every 15 minutes once any text has gone). |
| 2 | dunnerstunner-home: the button taken off, and /texts made to forward to the sales report (never removed: the address is on printed things) | No one new is sent to the page. |
| 3 | McGuireRE/portal: the older report page and shell; sale-texts/ left (it says paused) | The packages pages still have everything. |
| 4 | The merge undone on main: the older report page | A sale text's link opens the full report again for anyone with an email. Someone with only a mobile sees a report with no homes in it. |
| 5 | Door: sales-report at the commit it had before | The same; the texts' limit email says 50 again. |
| 6 | Database: best left as it is. It works with the older door and pages, and it is what keeps the report from people with no email | If it must go, follow the notes at the top of 078: the older functions have no wall, so anyone with a mobile only opens the whole report. |
