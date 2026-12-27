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
1. **What is typed proves nothing.** An unconfirmed email never finds, joins, changes or shows an existing person, sign-up or lead.
2. **The answer never says whether an email is already known.** Same shape, same code length, same words, for a new and a known email.
3. **The phone's code is never the emailed link's code.** The door returns only the phone's own. Someone who typed another person's email
   sees sales and only what they typed themselves, even after that person opens the link. The emailed link never shows a mobile typed on
   the phone (078's rule).
4. **Email readers have no sign-up behind them:** rows, figures, photos, public look. No texts card state, no "more" answers, nothing kept.
   The page offers "Want this for next time?" (name and email), which is the same sign-up; the mobile is asked only after that.
5. The robot guard, the limits by network and the caps stay. The open view and its photos have limits of their own, by network.

## How: reuse 078's own model
078 already has a sign-up with a phone code (`report_token`) and a separate emailed code (`report_email_token`, `report_email_proven`),
which puts a proven email on the same sign-up, person and lead, and asks "Same person?" when someone else has it. The form uses it now.

- **New email** (no sign-up has it, proven): a new sign-up with `email` empty and `email_ask` the typed email; person and lead made at
  once (a NEW person always, without the email on their record, never matched); the phone's code returned; the emailed code sent.
- **Known email** (a sign-up already has it): a new sign-up row for this phone only, `repeat_of` the known one, with no person and no lead.
  The email carries the known sign-up's own link, as today. What this phone then gives (a mobile, a call, an address) becomes one dated
  line in the known lead's notes, "not confirmed", capped, and changes nothing else. Its row goes after 30 days without a visit.
- An unconfirmed sign-up asked for again with the same email from another phone is also a repeat, of the first.
- `report_signup_wall` opens on a new column (`instant_at`) set when an email is given on the form or on a text's pages. Rows from before
  keep their behaviour. The emailed code of a form sign-up doesn't stop after 30 days, and its `email_ask` is kept, because the email says
  the link is theirs to keep. The clean-up in `report_signup_guard` must respect both.
- Existing sign-ups, their links and saved phones keep working unchanged.
- The market update still needs a confirmed email, so its button waits for one.
- Follow-up steps and the Relab name lookup start when the lead is made, as now.
- If sending the email fails, the report still opens, and the message says the email didn't go and offers to send it again.

## The page
- Form heading "See the full report now", line "It opens as soon as you tap. We'll email you the link too.", button "Show me the report".
- After: a message at the top, "You're in, Sarah. Here's your report. We've also emailed the link to ... so you can come back any time.
  Can't see it? Look in spam or promotions.", with "Send it again" and "Use a different email". It can be closed.
- A sale text's email step: button "Show me the report", then the report with the same message.
- The mobile: the "Know what's sold near you" texts card already asks for it. It shows straight after sign-up. No second mobile box.
- `<meta name="robots" content="noindex">` on the report page.
- An old saved copy of the page must still work against the new door, and the new page against the old door, for the minutes between steps.

## Tim's side
- Lead page, lead tile and Needs you: "Email not confirmed" beside the typed email, gone once the link is opened. The typed email is shown to
  Tim, clearly as typed, and is never offered as a confirmed address to anything that sends.

## Shared engines and records
Reuses the sales report door, 078's email proof, the texts card, person matching, the email sender. No new table: two columns on
`report_signups` (`instant_at`, `repeat_of`).

## Going live (when its batch comes)
Migration 110, then main (and the page copied to McGuireRE/portal), then the `sales-report` function pinned to the commit with its sign-in
check still off. Undo: the function back to its last commit, the page reverted; the two columns stay.

## What was built (27 December 2026, on branch claude/project-thread-ecjbsi; nothing applied, nothing deployed)
- **Database:** `migrations/110_report_ways_in.sql`, 18 live functions changed from their live text, 17 small ones and 3 for the door added.
- **Door:** `fn/sales_report_handler.ts` (`sales_report.ts` didn't need changing).
- **Page:** `src/sales-report.js` and `.html`. The sale texts page only shares the styles.
- **Tim's side:** "Email not confirmed" with the typed email on the lead's page, its tile, its row in the list, and its lines in Needs you. On the
  lead's page, under "From the sales report", also "Another phone, not confirmed": what a repeat gave, with its texts to stop or turn back on.
- **Tests:** a new page test, `sales-report-ways-in.test.js`; the door in `sales-report-fn.test.js`; Tim's side in `sales-report-leads.test.js`; the
  database in `report-ways-in-rollback.js` (with its practice block), `report-ways-in-race.js` and `report-ways-in-older.js`.
  `sales-report.test.js` keeps the old door on purpose: it proves the new page works against it.

### Choices made
1. **Three more columns.** `mail_gave` lists what came through the emailed link, and marks a phone that opened that link itself (the same person: it
   sees everything). `code_id` and `mail_id` keep a code already given out working when a phone, or an email, moves to another row (see 12 and 14).
2. **What counts as a known email:** one on a sign-up whose lead is there and OPEN (a lead that became a file counts while it is open). Once Tim has closed
   the lead, whoever gives that email next is new: their own sign-up, person, lead and link, and "Same person?" when they confirm. The older links go on
   working. An old sign-up that was never opened is not a known one: they become a lead now.
3. **Two phones, or a double tap:** one lead. The second is a repeat of the first.
4. **"Use a different email":** a sign-up keeps its own person and lead and the new address gets the link. A repeat follows the address it now
   gives, or becomes a lead of its own when nobody has it. A sign-up asks for at most 3 emails a day. When other phones gave the old address
   too, see 14.
5. **Past 3 emails a day to one address** nothing more is sent, the report still opens, and the page says what it always says: saying otherwise would
   tell a stranger the address is known.
6. **The market update** on an unconfirmed phone says "One more step: open the link in your email", in place of the button. It is also refused by
   the database from a phone that only typed the email.
7. **Once Tim has said "Same person",** what the phone types changes nothing on the record that was already his.
8. **Tim's call email** from an unconfirmed sign-up shows the email as "(typed, not confirmed)", as text.
9. **Readers' limits:** 240 openings and 600 photo calls an hour for one network. Past that they get the form, not an error.
10. **A sale text's sign-up that gives its email:** its emailed link no longer stops after 30 days either, as the email says it is theirs to keep.
11. **The door waits at most 4 seconds** for the email to go before answering, so a slow email never holds the report back.

After the review (27 December 2026, eight findings):

12. **One rule for a phone that only typed the email:** when the emailed link is opened anywhere else, that phone goes on as a repeat with a row of its own, taking its
    code, its answers and its texts with it. So nothing it sends reaches the confirmed person or lead, the owner's report never shows its answers, and it
    is never told: its page, "Send it again" and its limits stay the same. What it gave before then stays on Tim's lead. A sale text's sign-up is the
    exception: its number was checked by text, so the lead is that phone's already (078's rule), and it stays one sign-up.
13. **What a repeat gives is kept on its own row, and Tim sees it on the lead** ("Another phone, not confirmed"), whether or not the notes had room for the line. So
    "Thanks" is always true, and refusing it, which would hint that the email is known, is never needed. A call is also a step due now on the open lead,
    worded "not confirmed" (Tim's own step keeps his words and comes forward; a lead that is a file gets none, and his email says so). If his email about it
    fails, the lead says so. A repeat's row, with what it gave, goes 30 days after its last visit unless a number was checked; the line in the notes stays.
14. **"Use a different email" when other phones gave the old one too:** the first of them gets a person and lead of its own, the others are its repeats, and the links already sent
    to that email open its report. With no other phone, the old link says it isn't working, as before.
15. **An email confirmed on a lead Tim has closed:** the lead stays closed and he gets one email with a link to it, tried again at the next opening if it didn't go. The
    lead's words say the email was confirmed. No step is made, because Needs you is for open leads.
16. **A repeat's phone that later opens the emailed link:** its texts join the person's report, as one request for a number, so no sale is texted twice. If each has texts to a
    different number, that phone keeps its own code and texts.
17. **A repeat whose lead Tim closes** becomes a lead of its own with the next thing it gives.

### What the brief had differently
- Two columns became five (choice 1).
- The page's tests are in their own new file, not in `sales-report.test.js`.
- "The form uses 078's model now": it does, but 078's rule that a phone may be told everything about its own sign-up had to be narrowed (choice 1).
- The market update card has words of its own; the brief only said its button waits.
- "Print, texts and websites" and "can't tell" are one case in the code: every tag that isn't an email one.

### Going live
1. Read the live md5s: the practice block stops by itself if a function isn't the one 110 was written from (then rebuild 110 from the live text).
2. The practice run: `tests/report-ways-in-practice.sql` in one go, at a quiet time. It keeps nothing. "all 161 checks passed" is good.
3. Save the text of the 18 live functions (for the undo), then apply 110. The page and door that are live now keep working: they email the link and
   say "Check your email". (A sign-up is a lead, "Email not confirmed", from this step on.)
4. Main, and the page copied to McGuireRE/portal.
5. The `sales-report` function pinned to the commit, sign-in check off. From then on the report opens at once.
   (Steps 4 and 5 can come in either order: each new part works with the other's old one. Until step 5 nobody emails Tim about an email confirmed on a
   closed lead; the mark waits, and he is told the next time that link is opened.)
6. Try it: a link with `?from=email`, then one with no tag and an address of Tim's own. Check the lead says "Email not confirmed" until the link is opened.
7. Tag the links in Tim's emails `?from=email`, `?from=newsletter` or `?from=activepipe` (or `email-...`, `activepipe-...`). Without a tag his readers get the form.

### Undo
The function back to its last commit, then the page reverted. The database can stay as it is: the old door never uses the phone's code. Sign-ups made
meanwhile open from their emailed links. Only if the database itself is at fault: put the 18 functions back from the live text saved before step 3, AND
drop the checks `report_signups_instant_check` and `report_signups_reach_check` in the same step. Without that, 078's own 30 day clean-up would
empty an unconfirmed email, the check would refuse it, and every new sign-up would stop. The columns stay. With the old functions back:
- an emailed link not opened within 30 days says it is closed, though its email promised it was theirs to keep, and the clean-up then empties that email for good;
- a phone whose email is not confirmed sees the public counts only, until the emailed link is opened;
- another phone's row has no lead, so what it gives is refused. Its sale texts go on, but leave Tim's screen: he could stop them only by its STOP, or with the new functions back;
- the links a phone taken apart already has still open, but the link in its next text says closed.

`report-ways-in-older.js` makes such rows, puts the old functions back and checks each of these.
