# Sales report: ways in (migration 110)

Tim, 27 December 2026, 11:57am to 12:04pm NZDT, ending in "Build it" (12:04pm). A build only: not a "ready" and not a "put it live".
It goes in a database batch after Pipeline 2 and 3, Portal security and the Diary.

## What was agreed
- **From Tim's emails:** straight in, nothing to fill in.
- **From print, texts and websites, the dunnerstunner page included, or when the page can't tell:** name and email, then the report opens
  at once. The email verifies them and gets them back in later. No password.
- **Mobile:** asked for inside the report once their email is known, never needed to see it.
- **A sign-up is a lead straight away**, marked "email not confirmed" until the link is opened.
- **The texted code before the report (23 December) is dropped.** The one free home on a sale text stays; giving the email there now opens
  the report at once too.

## Who counts as an email reader
The link's own tag (`?from=`): exactly `email`, `newsletter`, `activepipe`, or starting `email-` or `activepipe-`. Anything else
(`print...`, `text`, `front`, `website`, `facebook...`, no tag) gets the form. One list, in the database; the page and the door ask it.
It is a courtesy, not a lock: the tag is in the link. The tag leaves the address bar once the report is open, so a copied address asks
the next person for an email. This phone remembers it came from an email (its own key, not the link's), so it goes straight in next time.
Every tag still reaches the sign-up and lead exactly as today, and survives a reload.

## The rules that keep it safe
1. **What is typed proves nothing.** An unconfirmed email never finds, joins, changes or shows an existing person or sign-up. On a lead that has it, it only
   leaves Tim a dated line marked "not confirmed" and, for a call, a step.
2. **The answer never says whether an email is already known, opened, given under another name, or on a closed lead.** Same shape, same code length, same
   words, for sign up, send it again, a different email, every answer, a call, texts on and off, and opening. `report-ways-in-door.js` compares them all.
3. **The phone's code is never the emailed link's code, and a code never moves between rows.** The door returns only the phone's own. The phone that
   signed up stays on its sign-up and goes on adding to its lead, before and after the email is confirmed, wherever the link was opened. Neither
   code hears of the other: the phone is not told that the link was opened, nor what was given through it, until it opens the link itself; the link is told what
   was answered (so nobody is asked twice on a laptop), never the address or the mobile (078's rule).
   A sign-up whose report is open never changes its email.
4. **Email readers have no sign-up behind them:** rows, figures, photos, public look. No texts card state, no "more" answers, nothing kept.
   The page offers "Want this for next time?" (name and email), which is the same sign-up; the mobile is asked only after that.
5. The robot guard, the limits by network and the caps stay, and hold for every button: 10 sign-ups, leads or emails a day from one network, 3 emails a day
   to one address. A text to a number typed inside the report (the texts card, or with a call) counts with the forms, so forms and cards together never pass 10 a day
   from one network (20 from one IPv6 /48). The open view and its photos have limits of their own, by network.
6. **Two names on one email are two people.** Nothing the second gives is ever put down as the first's.
7. **A stop is never lost.** No request with one is deleted or written over. It ends every sale text that person has asked for: no card says stopped while another number of
   theirs goes on. A stopped number that someone else types is sent nothing, and they are told what they would be of any number.

## How: reuse 078's own model
078 already has a sign-up with a phone code (`report_token`) and a separate emailed code (`report_email_token`, `report_email_proven`),
which puts a proven email on the same sign-up, person and lead, and asks "Same person?" when someone else has it. The form uses it now.

- **New email** (no sign-up has it, proven): a new sign-up with `email` empty and `email_ask` the typed email; person and lead made at
  once (a NEW person always, without the email on their record, never matched); the phone's code returned; the emailed code sent.
- **Known email** (a sign-up with an open lead already has it, confirmed or not): a new sign-up row for this phone only, a repeat (`repeat_of` the known
  one), with no person and no lead. The email carries the known sign-up's own link, as today. What this phone gives is kept on its row, with a dated
  "not confirmed" line in the known lead's notes and, for a call, a step due now; nothing else changes. When this phone opens the emailed link under the
  same name it is the same person, and what it gave goes on the sign-up and lead through the normal steps. Under another name it stays apart.
- `report_signup_wall` opens on a new column (`instant_at`) set when an email is given on the form or on a text's pages. Rows from before
  keep their behaviour. The emailed code of a form sign-up doesn't stop after 30 days, and its `email_ask` is kept, because the email says
  the link is theirs to keep. The clean-up in `report_signup_guard` must respect both.
- Existing sign-ups, their links and saved phones keep working unchanged.
- The market update still needs a confirmed email, so its button waits for one.
- Follow-up steps and the Relab name lookup start when the lead is made, as now.
- If sending the email fails, the report still opens, and the message says the email didn't go and offers to send it again.

## The page
- Form heading "See the full report now", line "It opens as soon as you tap. We'll email you the link too.", button "Show me the report".
- After: a message at the top, "You're in, Sarah. Here's your report. Your link to come back any time goes to ... If it isn't there in a few minutes, look in
  junk, spam or promotions.", with "Send it again" and "Use a different email". It can be closed. "Use a different email" is the form again, in that message.
- A sale text's email step: button "Show me the report", then the report with the same message.
- The mobile: the "Know what's sold near you" texts card already asks for it. It shows straight after sign-up. No second mobile box.
- `<meta name="robots" content="noindex">` on the report page.
- An old saved copy of the page must still work against the new door, and the new page against the old door, for the minutes between steps.

## Tim's side
- Lead page, lead tile and Needs you: "Email not confirmed" beside the typed email, gone once the link is opened. The typed email is shown to
  Tim, clearly as typed, and is never offered as a confirmed address to anything that sends.

## Shared engines and records
Reuses the sales report door, 078's email proof, the texts card, person matching, the email sender. No new table: five columns on
`report_signups` and one on `report_texts` (choice 1).

## Going live (when its batch comes)
Migration 110, then main (and the page copied to McGuireRE/portal), then the `sales-report` function pinned to the commit with its sign-in
check still off. Undo: the function back to its last commit, the page reverted; the columns stay.

## What was built (27 December 2026, on branch claude/project-thread-ecjbsi; nothing applied, nothing deployed)
After a third review: "Use a different email" is the form again, two names on one email are kept apart, and a stop is never written over.
Simplified before that, after a second review: an earlier version put the phone on a row of its own when its link was opened elsewhere, which broke the
commonest case (sign up on a phone, open the email on a laptop). That, and every moving of codes, is gone.
- **Database:** `migrations/110_report_ways_in.sql`, 19 live functions changed from their live text, 26 small ones and 3 for the door added.
- **Door:** `fn/sales_report_handler.ts` (`sales_report.ts` didn't need changing).
- **Page:** `src/sales-report.js` and `.html`. The sale texts page only shares the styles.
- **Tim's side:** "Email not confirmed" with the typed email on the lead's page, its tile, its row in the list, and its lines in Needs you. On the
  lead's page, under "From the sales report", also "Another phone, not confirmed": what a repeat gave, with its texts to stop or turn back on; under
  another name it is headed by that name, "not confirmed" or "confirmed". A second number from the phone that signed up (choice 12) says that it is one, and a text that
  did not go because its number is stopped says so.
- **Tests:** a new page test, `sales-report-ways-in.test.js`; the door in `sales-report-fn.test.js`; Tim's side in `sales-report-leads.test.js`; the
  database in `report-ways-in-rollback.js` (with its practice block), `report-ways-in-race.js` and `report-ways-in-older.js`; the door and
  the database together in `report-ways-in-door.js` (every answer compared for an email in 18 different states, and the limits pressed 400 times).
  `sales-report.test.js` keeps the old door on purpose: it proves the new page works against it.

### Choices made
1. **Six columns.** On `report_signups`: `instant_at` (the report opened at once), `repeat_of` (this row is another phone's), `phone_says` (once the email is confirmed on
   another device: what the phone itself has answered, which is all it is told, and its suburbs as it knows them, choice 12), `texts_row` (the row with that phone's own number, choice 12, kept for good) and `tell_tim`
   (confirmed on a closed lead, he is not emailed yet). On
   `report_texts`: `by_mail` (this number was given through the emailed link, so the phone is not told of it).
2. **What counts as a known email:** one on a sign-up whose lead is there and OPEN (a lead that became a file counts while it is open). Once Tim has closed
   the lead, whoever gives that email next is new: their own sign-up, person, lead and link, and "Same person?" when they confirm. The older links go on
   working. An old sign-up that was never opened is not a known one: they become a lead now.
3. **Two phones, a double tap, or the form sent again because its answer was lost:** one lead. The second is a repeat of the first.
4. **"Use a different email"** is the sign-up form again, with the name this phone typed and an empty email: the form's own limits, always a new sign-up, lead and code,
   and a fresh report. Cancel it, or have it refused, and the report they had is still there. The page sends the code it had with it; when that is the code of a report that
   opened at once on another email, Tim gets a line on the old lead ("the phone that gave the email ... has since given another email, ...") and "Same person?" on the
   new one, unless a question waits there already or he has that lead open just then. So a typing slip leaves him an unconfirmed lead with that line and a one tap question:
   accepted, because putting it right in place told a stranger whether the email was known, and got round the limits. What was asked for already (a call, texts) stands on
   the old lead. The same goes for a sale text's reader once their first email has opened the report.
5. **Past 3 emails a day to one address** nothing more is sent and the report still opens. The page's words are true either way ("Your link ... goes to", "Another is on its way ...,
   unless it has had 3 from us today") and never say which: that would tell a stranger the address is known. "Send it again" counts as filling in the form for the
   network's 10 a day, and each sign-up has 3 a day of its own, which is said. The answer comes at the same time whether an email went or not (choice 11).
6. **The market update** on an unconfirmed phone says "One more step: open the link in your email", in place of the button. It is also refused by
   the database from a phone that only typed the email.
7. **Once Tim has said "Same person",** what the phone types changes nothing on the record that was already his. It goes in the lead's words.
8. **Tim's call email** from an unconfirmed sign-up shows the email as "(typed, not confirmed)", as text. From the phone that signed up, after the email was confirmed on
   another device, it says so. From a repeat it names who asked, says whether they are confirmed, and what became of the step: made, not made because the lead is a file, or closed.
9. **Readers' limits:** 240 openings and 600 photo calls an hour for one network. Past that they get the form, not an error.
10. **A sale text's sign-up that gives its email:** its emailed link no longer stops after 30 days either, as the email says it is theirs to keep.
11. **The answer comes one and a half seconds after it was asked** (three, if the database took longer than that), whether or not an email was sent. An email still on its way
    then goes on after it, and one that fails is said the next time the report is opened. (A page saved from before waits up to 4 seconds, as it did, and an address past
    its 3 a day answers that page sooner.)
12. **Texts, one request a phone.** Once a number has been given through the emailed link, the phone that only typed the email has its own number, texts and stop on a row beside it
    (at most one more row a sign-up, never a lead or an email), so neither can end the other's or lose its stop, and that phone sees what it would with any email. One number on two
    phones is two requests, each with its own yes; it still gets one sale text a day, and one stop ends both. Someone who changes their own number after a stop
    leaves the stop, the words they said yes to and the time as a note in the texts' log, until that number itself says yes again.
    Once that phone has opened the link, its report has one card for both numbers: one that is not stopped before one that is, then its own (or the link's own, on the emailed link; on the
    phone, a number that is on before one still waiting). Stop there, or on the link's report, ends both. Suburbs changed through the link do change the texts, but a
    phone that has not opened it goes on being shown the ones it knew.
13. **What a repeat gives** Tim sees on the lead ("Another phone, not confirmed"), whether or not the notes had room for the line (ten a day at most). Under another name he sees
    it from the sign-up itself, with nothing else given. A call is also a step due now on the open lead,
    worded "not confirmed" (Tim's own step keeps his words and comes forward; a file or closed lead gets none, and his email says so). If his email about it
    fails, the lead says so.
14. **A repeat's phone that opens the emailed link, under the same name** (capitals, spaces and accents don't count): its address, timing, home answers and call go wherever the
    sign-up has none (an address the lead already has another of is a line), its step becomes the ordinary call step, and the notes say "confirmed since". A call already emailed to Tim is
    not emailed again. Its texts move to the sign-up when that has none; otherwise they stay on that phone's row, and it can still change or stop them.
    **Under another name** it is someone else for good: a row headed by their name, now "confirmed", with their address, home answers, call, mobiles and any yes to the market update on it
    and in the notes and the step, never on the first person's record. Tim adds them himself.
15. **An email confirmed on a lead Tim has closed:** the lead stays closed and he gets one email with a link to it, tried again at the next opening if it didn't go. The
    lead's words say the email was confirmed. No step is made, because Needs you is for open leads.
    When it was opened under another name, the email says both names.
16. **A repeat whose lead Tim closes later:** its answers stay on its row, and its call still emails him, saying the lead is closed.
17. **Nothing that was ever opened is deleted** by the 30 day clean-up, so an unchecked mobile given for a call is still there months later.
18. **A stop** (on the page, by STOP, or Tim's) of a checked number stops every sale text request for that number, on any row. On the page it also ends every other number of
    that person's: the second one of choice 12, those of their other phones that have opened the link under the same name, and those on an older sign-up with the same confirmed email and name. A phone that only typed the email ends its own only,
    and someone else with that email theirs only. A stopped number typed by someone else gets no text; Tim sees "No text went" on that lead. Its own holder turns them on
    again from a report of theirs that has that number, or asks Tim ("Turn texts back on"), and from then on it is a number like any other.
    A number a phone gave without ever opening its emailed link counts as checked for that phone only. Typed anywhere else after a stop it stays off with no text, even when it is the
    same person on another device: they turn it on from that phone, or ask Tim. Never stopped, it gets an ordinary text to tap (the next day, if that number was texted today).
    Known limit: someone who gave an email already held under another name, turned texts on, and signed up afresh with a new number after that lead was closed has to
    stop each number (STOP by reply, or each report).
    **The limit by network** (rule 5): the first text on a sign-up made from the same network that day is that form's own, so ten people at an open home all get their
    report and their text. Past the limit the card says "Texts are very busy just now. Please try again tomorrow.", and a call is kept for Tim with no text.
19. **A known email is never the busy one:** the form does not touch the known lead. A note there is left out when Tim has the lead just then, and a call's step is made
    once his email about it has gone. A second name he then sees on the lead, without the line.
20. **Tim's stop or turn back on, when the texts have moved since he opened the page:** "This page is out of date. Reload it and try again." It is said by his page, so his two
    database functions did not need replacing.
21. **Greetings:** once an email has been given under two names, its email says "Hi there" and its link greets nobody by name. Each phone reads the name typed on it. The email's
    greeting is only ever seen by whoever has that email.
22. **What this can't tell:** a link opened on a laptop doesn't say which of two people opened it, so it confirms the first sign-up, and the second person's row stays "not confirmed"
    until their own phone opens it. If the second person's phone opens it first, both read as confirmed: the email is, and the notes say who opened it.
    An old sign-up that was never opened is still not "known" (choice 2), so a second name on it is a lead of its own.

### What the brief had differently
- Two columns became six (choice 1). A repeat's row no longer goes after 30 days (choice 17).
- The page's tests are in their own new file, not in `sales-report.test.js`.
- "The form uses 078's model now": it does, but 078's rule that a phone may be told everything about its own sign-up had to be narrowed (choice 1).
- The market update card has words of its own; the brief only said its button waits.
- "Print, texts and websites" and "can't tell" are one case in the code: every tag that isn't an email one.

### Going live
One profile (105 and 106) goes first: 110 replaces 105's `agent_person_signups`, so a person's page also lists the rows kept beside a sign-up (a second
number, another phone, another name). Undo that one with 105's own text. Another phone's texts are on "What they get from you" only once it is known to
be theirs; until then they are in the fold "From the sales report", which is open whenever there is something to confirm.
1. Read the live md5s: the practice block stops by itself if a function isn't the one 110 was written from (then rebuild 110 from the live text).
2. The practice run: `tests/report-ways-in-practice.sql` in one go, at a quiet time. It keeps nothing. "all 246 checks passed" is good. First run, 8:27am 28 Dec 2026 (105 and 106 put on first in the same block): 243 of 245, nothing kept. One of the two was the check's own fault (four digits found by chance in a sale's id), now corrected; the other's name was lost because the answer was cut short, so the answer now names what is wrong first. Second run, 8:46am: 245 of 246, nothing kept. The one was the other: the check that nothing is written on any lead left out leads with no person when it compared after with before (live has some, the copies had none); corrected, and it still catches a real write. Third run, 8:48am, at 8eae8870: all 246 passed, nothing kept.
3. Save the text of the 19 live functions and 105's `agent_person_signups` (for the undo), then apply 110. The page and door that are live now keep working: they email the link and
   say "Check your email". (A sign-up is a lead, "Email not confirmed", from this step on.)
4. Main, and the page copied to McGuireRE/portal.
5. The `sales-report` function pinned to the commit, sign-in check off. From then on the report opens at once.
   (Steps 4 and 5 can come in either order: each new part works with the other's old one. Until step 5 nobody emails Tim about an email confirmed on a
   closed lead; the mark waits, and he is told the next time that link is opened.)
6. Try it: a link with `?from=email`, then one with no tag and an address of Tim's own. Check the lead says "Email not confirmed" until the link is opened.
7. Tag the links in Tim's emails `?from=email`, `?from=newsletter` or `?from=activepipe` (or `email-...`, `activepipe-...`). Without a tag his readers get the form.

### Undo
The function back to its last commit, then the page reverted. The database can stay as it is: the old door never uses the phone's code. Sign-ups made
meanwhile open from their emailed links. Only if the database itself is at fault: put the functions back from the live text saved before step 3, all but
`report_text_page_stopped` (110's still counts the old stops, and those kept as notes too: put back, those numbers could be texted again), AND
drop the checks `report_signups_instant_check` and `report_signups_reach_check` in the same step. Without that, 078's own 30 day clean-up would
empty an unconfirmed email, the check would refuse it, and every new sign-up would stop. The columns stay. With the old functions back:
- an emailed link not opened within 30 days says it is closed, though its email promised it was theirs to keep, and the clean-up then empties that email for good;
- a phone whose email is not confirmed sees the public counts only, until the emailed link is opened, and then the whole of its sign-up, what was given through that link too;
- another phone's row has no lead (nor has the row with a phone's own texts, choice 12), so what it gives is refused. Its sale texts go on, but leave Tim's screen: he could stop them only by its STOP, or with the new functions back.
  A stop on the report then ends the sign-up's own number only, not the second one or another phone's;
- a stopped number that someone else types on the card is texted again (once), and the card has no limit by network, as before 110.

`agent_person_signups` goes back to the text saved too (105 can't be run again over it); a person's page then leaves out the rows kept beside a sign-up.

`report-ways-in-older.js` makes such rows, puts the old functions back and checks each of these.
