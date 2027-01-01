# Sale texts once a week, Saturday 11am (migration 130, needs 129)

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
- The day's 200 texts stay. Tim is emailed at 160. Anyone left over goes first the next Saturday.
- Consent words and the STOP words are unchanged.

## Waiting on Tim
The Sales library update runs Saturday 6:41pm, after the texts. Unless it moves, each text is about the week before. It is a scheduled task of his that needs his Asus on.

## Later: the reader's own time
`report_texts_weekly(at)` is the one place that says when. A chosen time becomes a column on `report_texts` and a second argument there, and the job gets more times.

## Practice run (needs Tim's "ready")
`tests/saturday-texts-practice.sql` in one call. It puts 129 on first when it isn't yet, and leaves nothing. Away from 9:45 to 11:45am and each quarter hour, never while a library update runs.
Local: `tests/data-care-build.sh`, `tests/saturday-texts-build.sh`, then the practice file on st0 and st1.

## Go-live (needs Tim's "put it live"), in this order, not on a Saturday morning
1. 129, if not yet. 2. 130. 3. Main (sales-report, sale-texts, front, and the portal: one line on a person's page). 4. The same pages to McGuireRE/portal, and texts/index.html to dunnerstunner-home. 5. The sales-report function pinned to the commit, JWT off as now (its emails to Tim only).
Check: `select schedule from cron.job where jobname = 'report-texts-daily'` says `0,30 22,23 * * *`.

## Undo
`130_saturday_texts_undo.sql` (before 129's), then the pages and the function.

## Known
- Someone texted under the old daily rule less than six days before the first Saturday gets nothing that Saturday, and all of it the next.
- A number that signed up twice: the link opens the right home, but the page behind it lists the suburbs of the one sign-up the link belongs to. Stop texts stops both.
- A first text the texting company refused is not tried again within two hours, so Saturday's 11:30 doesn't use up one of its three tries.
