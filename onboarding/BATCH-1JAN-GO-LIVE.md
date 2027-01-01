# The 1 January 2027 batch: one go-live order and its undo

Six jobs, migrations 129 to 134. Nothing here is a yes to go live: that is Tim's "put it live", and his "ready" before any practice run on live.

| Job | Migration | Functions | Pages |
|---|---|---|---|
| Sales library looks back three months | 129 | none | none (the update's own steps, SALES-UPDATE-RUN.md, are read from main) |
| Saturday Sales Summary, and choosing its time | 130, 131 | sales-report | portal, sales report, sale texts, front page |
| Marketing list, new prices | 132 | none | portal, sellers' pages, public packages page |
| Fee boxes on an agreement; his usual minimum starts ticked | none | none | portal |
| Insulation, heating and windows | 133 | notify, agreement-pdf, doc-prefill | portal, sellers' pages |
| Each question required or can be skipped | 134 | none | portal, sellers' pages |

## When
- Never while a Sales library update runs (Friday 6:41pm), and not on a Saturday between 8:45am and noon.
- The same goes for an undo.
- Practice runs on live: keep away from a library update, 9:45 to 11:45am, each quarter hour, and 8:45am to 5:45pm on a Saturday.

## Before
1. Write the step on the plan. Check main is still the commit the batch was cut from; never force a push.
2. Live, read only: the last migration is 128; no agreement is out for signing (if one is, see "The gap check"); no library update is running; his usual minimum is still the $10,000 his "Yes, on everywhere" was about (it was at 7pm on 1 January). The page starts whatever is saved in his usual fee.
3. Ask Tim not to make or send an agreement or an appraisal, or change the questions, until he is told. Allow 40 minutes.

## The order
1. Migrations, one at a time: 129, 130, 131, 132, 133, 134. Each stops by itself if what it changes isn't as expected; if one stops, go no further.
   Check: `select schedule from cron.job where jobname = 'report-texts-daily'` says `0,30 0-5,20-23 * * *`.
2. Functions, each pinned to the final commit (already on the branch), with the sign-in check as it is now:
   - `sales-report` (JWT off)
   - `notify` (JWT off)
   - `agreement-pdf` (JWT off). Its index.ts is its own code, not one line: keep it word for word and change only the two pins, `shared.ts` and `pdfload.ts`. Miss it and the PDF people open on screen leaves out the heating answers the emailed one has.
   - `doc-prefill` (JWT on)
3. Main (4392b249 now), as a fast-forward to the final commit. Wait for GitHub to say it is published.
4. The copies: sales-report and sale-texts to McGuireRE/portal (thread "Report wall 27Dec" can reach it), and texts/index.html to dunnerstunner-home (its PR 8).
5. Tim closes and opens the portal on his phone and his computer. A tab left open saves the questions without his choices, and appraisals at the old prices.
6. Wait ten minutes from when GitHub says it is published: a phone can hold an older page that long, and an older page can't draw an appraisal sent from the new one, and wouldn't ask about heating.
7. The gap check, below. Then tell Tim he can carry on.

Database first, functions second, pages last: every older page works with the new database and the new functions. The new pages don't work properly with the old ones.

## While the older page runs on the new database
- Appraisals: one sent from the older page goes as it always has, old prices and swipe cards. Nothing is lost.
- Agreements: a new one is marked as asked about heating, and the older page never asks. This is why none is made or sent in between.
- Questions: the older page saves one setting for the whole set, so his choices per question would go.
- Texts: the older sign-up page says a text comes when a sale is published. They already come on Saturdays. Only the words are behind, for a few minutes.
- A seller's phone can hold the older page for about ten minutes.

## The gap check
Read only: any agreement sent or signed from when 133 went on until the ten minutes are up and Tim has reopened the portal on both devices. One sent from an older page has never shown the questions, so `home_questions` goes to false on it, by its id, and it can be signed as it was sent. Drafts need nothing.
Only ever one sent from an older page:
- Sent before GitHub published: from an older page. False.
- Sent after: ask Tim which device he used and whether the portal had been reopened on it. Not reopened: false. Reopened: leave it. The new page can properly send one with heating still to answer, and the sellers are asked on their phone.
- Not sure: leave it. They are asked, and nothing is lost.
If he held off as asked, there are none.

## Undo: check first, then the same steps backwards
**0. Ask Tim to hold off, then look (read only), before anything moves.** Look again just before the undo files, as an older page can save too. If either finds one, don't undo: leave it all on and put a fix forward.
- Anything at the new prices: the conditions at the top of 132_marketing_list_undo.sql (an appraisal sent at look 21; `book` on a seller's list, a home's package or an agreement's campaign). **Saving one new agreement is enough**, as its campaign carries the price list's number. So a full undo is really only for the first hour, before Tim carries on.
- An agreement signed with the heating answers: the older PDF would leave them out.

If both are clear, every state on the way back is one it passed through on the way in.
1. Main back to the older pages (a new commit that reverts, never a force push), and the two copies. Wait the ten minutes, and have Tim reopen the portal.
2. `doc-prefill`, `agreement-pdf`, `notify`, `sales-report` back to the pins they have now: e3001074, 823c8f6d, 705f4989, f48029ab.
3. The undo files: 134, 133, 132, 131, 130, 129.

Afterwards: a set of questions with some of each can all be skipped; times readers chose are kept, unread; heating answers on drafts and property files stay, unlisted.

One job alone: the pages are built as one, so take it out with a new commit on main, then its own functions and undo file (130 needs 129; 131 needs 130). The marketing list meets the same stop as a full undo: one saved agreement and it can only be fixed forward.

## Practice runs on live (one "ready" covers them; each in its own call, nothing left behind)
| File in onboarding/tests | Checks |
|---|---|
| sales-look-back-practice.sql | 63 |
| saturday-texts-practice.sql | 47 |
| text-time-practice.sql | 78 |
| marketing-list-practice.sql | 36 |
| warm-practice.sql | 23 |
| required-practice.sql | 18 |

On a local copy of today's database, 1 January: every one right, both alone and with the other five already on. All six on and then all six undone left every function and who may run it exactly as before.
warm-practice.sql needs 057 on the copy (`fv_compose`), and the sales runs need live's grants, or they show false alarms.
Order on live: 129's first, then 130's, then 131's, each of which puts the earlier ones on for itself; the other three in any order.

## After
Once 129 is live, Tim is offered new wording for his Sales library update skill (the coordinator holds the text).
