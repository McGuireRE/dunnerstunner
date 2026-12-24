# Sale texts: a sign-up page of their own (build brief)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md): Tim's decisions, 23 Dec 2026, 8:32pm.
Thread "Text sign-up 23Dec". Storyboard: https://claude.ai/artifact/1vVi3fZk7Xbdx5h4ZNo7t1 (project files text-signup/).

Tim's words: 8:25pm "make this an onboarding process of its very own ... stand independently and I can put it out to
people"; 8:26pm "I also do want that same panel inviting people to do it via the web page as well"; 8:32pm "1-6 as
recommended. Build it". Practice run 8:37pm 24 Dec, "Put it live" 9:09pm 24 Dec: LIVE 9:32pm 24 Dec 2026. Main cb072b7 (PR 29), McGuireRE/portal
d8082e9 (PR 5), 078 = 20261224083158, sales-report version 7 pinned to cb072b7, McGuireRE/dunnerstunner-home b04b9c5 (PR 6).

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
  or email goes in the background, and one that failed is never told to the page. A first text the texting company refused ("failed") goes
  with the next morning's run, until it has been refused 3 times. One lost midway (a time-out, or no clear answer) becomes "unknown": it may
  have gone, so it is not sent again by itself, and they can ask again a day later. An email can be asked for again.
- The morning's run skips a number whose texts are stopped or on through any other sign-up.
- With the emailed link the mobile is neither shown nor changed. Changing suburbs and stopping stay open to it: a stop is always honoured.

# After the second review

- Tim hears of a refused text: one plain email a day at most (report_texts_refused, the door's tellRefused), whether it was a first text, a
  sale text, "already on" or a call text, from a page or the morning run. It gives how many in the last day and nothing about whom. "Waiting
  to open" says when a person's first text was not sent, and what happens next. The page still says nothing.
- A text's link opens on portal.dunnerstunner.co.nz, the site the sign-up page, the front page's button and /texts use: a browser keeps a
  link for one site only, so on packages "You've signed up on this device already" never showed. Links already sent to packages work as
  before; a device that opened one there is known on portal once it opens its next text.
- At the limit the page says the text "should come to (mobile) in the morning".
- A page stop holds a number only when that sign-up had checked it. A stop typed against a number nobody checked is that report's own
  business: the number's holder can still sign up. A STOP reply still blocks the number everywhere.
- A new person is never put into a waiting sign-up that has an email and another name: they get their own. A waiting one with no email is
  preferred.
- The emailed link can stop the texts and change suburbs, but never turns stopped texts back on: the page gives Tim's number and email
  (except on the phone itself: see the third review).
- "Check your phone": Tim's phone link is the dark ink in every look (it was under 4.5 to 1 in the fun look and in the elegant light one).

# After the third review

- The emailed link opened on the phone whose text it was: the phone keeps its own code, so everything there works, turning texts back on too.
  The page sends the code it kept (mine) with the emailed one; the database says when both are one sign-up's (report_public_report_kept).
  On another device, or where another sign-up's link is kept, it is as before.
- "Turn texts back on" on Tim's lead screen, beside "Stop texts to this number": for a stopped request whose number was checked, after a page
  stop, a STOP reply or his own stop. Two taps ("Only if they've asked you to"), noted with who and when, nothing sent
  (agent_report_text_start). A number never checked has no button: they sign up again. If that
  number replied STOP before it was ever checked, signing up again sends nothing either. Two things undo it, both by hand in the database
  and only when they have asked Tim: 071's 'stop_lifted' note for the number, and their unopened request (report_texts: status 'stopped',
  checked_at empty) set back to 'waiting' with stopped_at and stop_how emptied. With the note alone, signing up again does nothing until
  that unopened sign-up is cleared, 30 days after its last text; from then it works as new.
- A sign-up that proved an email another sign-up holds counts as having one, wherever the form looks for a waiting sign-up: someone else
  who holds its number gets their own.
- The refused text's email says what happens by how they asked; its once a day is counted over 23 and a half hours; "Waiting to open" says
  so when the number has stopped, and promises no text.

# After the fourth review

- "Turn texts back on" lifts only the stop Tim's page was showing. The page is given that stop as one value (agent_report_signups' stop_mark)
  and hands it back. If they have stopped again since, even by one more STOP while stopped already, or while his tap was waiting, he is told
  to reload the page and nothing is lifted. An older page, with no value, is told to reload too.
- His page says when they last asked to stop, with the time, so a newer STOP is never behind an older date. A stop on their report counts
  again even when they are stopped already.
- The lift is dated a microsecond after the stop it lifts, never at the time of his tap, so a STOP that arrives in the same moment is always
  the newer. The real time is in the note's words.
- While texting is off or held he is told their texts are back on but none go; no next text is promised.

# Go-live

Texts are already ON on live, so nothing here can lean on "no one can use it yet". Only on Tim's "put it live", each step checked before the
next. First, on its own, the practice run on live (tests/text-signup-practice.sql, which undoes itself): start about 8 minutes past an hour.

The switch is step 4, the door. The pages go first because the older report page doesn't know a sign-up with no email: with the new door it
would show them a report with no homes in it. The new pages with today's door are harmless: no panel, and /sale-texts/ says texts are paused.
Steps 3 and 4 go back to back: start 3 minutes past a quarter hour and be done before the next (replies are read every 15 minutes), never
between 9:45 and 10:30am (the morning's texts go at 10am NZDT; 9am in winter time, when the hour to stay clear of is 8:45 to 9:30am).

| Step | What is done | Until the next step, with texts on |
|---|---|---|
| 1 | Push the branch. McGuireRE/portal, from that commit: sales-report/index.html, sale-texts/ (index.html and share.jpg), portal/index.html as index.html and as 404.html, portal/sw.js as sw.js | As today. Texts still link to packages. The new report page on portal works with today's door and shows no panel. /sale-texts/ says texts are paused and keeps nothing. Nobody is sent there. |
| 2 | Merge to main: packages.dunnerstunner.co.nz gets the same two pages, Tim's portal screens and the shell | As today, except that "Turn texts back on" on a stopped lead gives an error until step 3. Then wait 10 minutes, so no browser or site cache still holds the older page, and check both addresses show the new one. |
| 3 | Database: 078 | Minutes only. Texts go to portal links from now. Today's door passes on no home, so a link opens the full report on that suburb, as today, though the text says "See the home and its price". No one can sign up without an email: today's door has no such action, so no link can meet the wrong page. The limit is 200 at once, but the door's email to Tim still says 50. If 10am came round here, texts would go and work the same way. |
| 4 | Door: sales-report deployed at the merged commit (JWT check off, as now) | Live. Links open the one home. The panel and /sale-texts/ take sign-ups. Check with Tim's own mobile: sign up, open the link, then /sale-texts/ on the same phone says "You've signed up on this device already". |
| 5 | McGuireRE/dunnerstunner-home: front/index.html, and front/texts/index.html as texts/index.html | Done. Last, so the button and /texts never lead to "paused". |

Why not another order: database or door before the pages lets a link with no email behind it meet the older page (above). Door before
database gives a sign-up form that fails, as its function is not there. Portal after the database sends texts to an older page or, where
there is none, by way of the shell to packages. If step 4 fails, stay at step 3 and try again, or, before anyone has signed up without an
email, put the older functions back.

Proven by tests: the new pages on an older door (no panel, "paused", a sale text's link opens the report, a no-email link opens "Your texts
are on", "see more" says to try again) and the shell passing a text's link to packages, in tests/text-signup.test.js; the older jobs' own
database tests with 078 on top (--all-of-071, --all-of-077). By reading only: today's door (commit a00b1d1) with the new database. Not
seen from the build: what McGuireRE/portal serves today, so look at its files before step 1.

Undo, only as far as needed. Putting the door back (step 2) is what closes the sign-up, and texts can stay on for it:

| Step | What is undone | Then, with texts on |
|---|---|---|
| 1 | Front page button off, and /texts made to forward to the sales report (never removed: the address is on printed things) | No one new is sent to the page. |
| 2 | Door: sales-report back at a00b1d1 | Sign-ups close at once. Everyone with an email: the full report from a text's link, as before. Someone with only a mobile: "Your texts are on", with no home and no report, and "see more" says something went wrong. Their sale texts still go, so if this will last past a morning, turn texts off (offer_settings.texts_on). |
| 3 | Leave the pages and the database | They work with the older door, as above. |

Going further needs texts off first. A link already sent still works for 30 days, so until no one is left with only a mobile: the older
pages show them a report with no homes in it, and the database's older functions (the notes at the top of 078) have no wall, so they would
open the whole report. Pages first if at all, on both sites; the database last, and best left as it is.
