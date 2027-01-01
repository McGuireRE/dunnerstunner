# The Saturday Sales Summary: sale texts once a week (migration 130, needs 129), at a time readers choose (131)

Tim, by voice, 1 January 2027: once a week at the same time, "maybe about 11 a.m." on a Saturday; "just one single text for those that sign up ... summarise everything that's happened during the week".

## What changes
- Sale texts go Saturday at 11am NZ time, summer and winter. They went at 10am (9am in winter) on any day with new sales. Never at any other hour.
- One text a number a week, with all its suburbs, also when the number signed up more than once. No new sales, no text.
- Every home by address and sold date while they fit; otherwise how many in each suburb and one link. Never a price.
- 11:30 is a second go for texts that didn't leave at 11. Nobody gets two.
- The first text (tap to confirm) still goes at once: it answers the person's own tap.
- Every other day the same job runs once at 11am for first texts the day's limit held back. It sends no sale text.
- Words: the sign-up line and small line, the first text, "Your texts are on", the link preview and its picture, Tim's emails about the limit and pauses.

## Settled
- Late library update: whatever is filed by 11am goes; the rest waits for the next Saturday. Nothing is lost and nothing goes later in the day.
- The day's 200 texts stay. Tim is emailed at 160. Anyone left over waits for the next Saturday, first within their hour. 9am still goes before 5pm, so near 200 readers the later hours miss out most: raise the limit before then.
- Consent words and the STOP words are unchanged.

## The name
"Saturday Sales Summary" (Tim, 1 January 2027, 1:18pm). It starts every sale text, and is in the first text, the sign-up page, the reader's page, the link preview and its picture.

## Readers choose the time (migration 131, needs 130; Tim "Yes to all three" to the drawing, 1:18pm)
- Always Saturday: 9am, 11am, 1pm, 3pm or 5pm. 11am for anyone who chooses nothing.
- By replying to one of the sale texts with the number alone (9, 11, 1, 3 or 5; "5pm" too), or a tap on their page or the texts card of their report.
- STOP is read first, and any other reply goes to Tim's email, as before. A reply to Tim's own texts never counts. One that comes with neither our id nor our reference is left alone.
- The answer: "Done. Your Saturday Sales Summary will come at about 5pm ..."; to someone who hasn't tapped their first text yet: "Thanks. ... once you tap the link in our first text to confirm." At most three a number a day, counted in the day's 200.
- The choice belongs to the number (columns text_hour and text_hour_at on report_texts; the newest counts).
- Changing to a time already gone by that Saturday: that week's sales come the next Saturday. Never two in a week.
- Tim sees the time on the person's page.

## The library update
Moved to Friday 6:41pm NZ time on 1 January 2027 (Tim's yes), so each text has that week's sales.

## Practice run (needs Tim's "ready")
`tests/saturday-texts-practice.sql`, then `tests/text-time-practice.sql`, each in its own call. They put 129 (and 130) on first when they aren't yet, and leave nothing. Away from 9:45 to 11:45am and each quarter hour, never while a library update runs.
Local: `tests/data-care-build.sh`, `tests/saturday-texts-build.sh`, then both practice files on st0 and st1.

## Go-live (needs Tim's "put it live"), in this order, not on a Saturday morning
1. 129, if not yet. 2. 130, then 131. 3. The sales-report function, pinned to the final commit (already pushed on the branch), JWT off as now. 4. Main (sales-report, sale-texts, front, and the portal: a person's page). 5. The same pages to McGuireRE/portal, and texts/index.html to dunnerstunner-home.
The function goes before the pages on purpose: the new page with the old function shows times it can't keep. The old pages work with the new function.
Check: `select schedule from cron.job where jobname = 'report-texts-daily'` says `0,30 0-5,20-23 * * *` (`0,30 22,23 * * *` with 130 alone).

## Undo
In the 1 January 2027 batch, follow BATCH-1JAN-GO-LIVE.md instead: pages first, then the functions, then these.
`131_text_time_undo.sql`, then `130_saturday_texts_undo.sql` (before 129's), then the pages and the function.

## Known
- Someone texted under the old daily rule less than six days before the first Saturday gets nothing that Saturday, and all of it the next.
- A number that signed up twice: the link opens the right home, but the page behind it lists the suburbs of the one sign-up the link belongs to. Stop texts stops both.
- A first text the texting company refused is not tried again within two hours, so Saturday's 11:30 doesn't use up one of its three tries.
- A phone that only typed someone's email sees the time picked through that person's emailed link (the hour only, never the number).
- An answer ("Done ...") is sent only after a clean read of the replies. After any other, the time is kept and no answer goes.
