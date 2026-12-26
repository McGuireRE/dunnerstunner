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
