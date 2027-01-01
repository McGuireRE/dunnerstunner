# The batch after the 1 January 2027 one: one go-live order and its undo

Five jobs, migrations 135 to 137, all on main 6b405b23. Nothing here is a yes to go live: that is Tim's "put it live", and his "ready" before any practice run on live.

| Job | Migration | Functions | Pages |
|---|---|---|---|
| The written appraisal's link in the agency agreement, and clearer words for how the listing came about | 135 | notify, agreement-pdf | portal, sellers' pages |
| The kicker meets the usual percentage at the top of the range, with a line to compare | 136 | none | portal, sellers' last page |
| Leads: arrange by Last updated | 137 | none | portal |
| Quick listing on a laptop: even columns | none | none | portal |
| Sales library update: its own steps, read from main | none | none | none (SALES-UPDATE-RUN.md) |

Also here: on a property's timeline, "Undone." no longer blocks the next drag (page only).

The sales update's steps must be on main before Friday 8 January, 6:41pm. That job can go alone: its commit is 0ddb5095, a fast-forward of 6b405b23, with no page, function or database change.

## When
- Never while a Sales library update runs (Friday 6:41pm). The same goes for an undo.
- Practice runs on live: keep away from a library update. last-updated holds seven busy tables for a second or so, so at a quiet moment.

## Before
1. Write the step on the plan. Check main is still 6b405b23; never force a push.
2. Live, read only: the last migration is 134 (20270101071724). Note any agreement out for signing that nobody has signed, with its link: its link can move on to a newer version of the same appraisal. Note any sent appraisal with a kicker: its sellers will see the line, and its second rate stays as it was sent.
3. Ask Tim to hold off, from now until he is told: don't open, make, change or send an agreement or an appraisal, and don't change his usual fee. Allow 30 minutes.

## The order
1. Migrations, one at a time: 135, 136, 137. Each stops by itself if what it changes isn't as expected; if one stops, go no further.
2. Functions, each pinned to the final commit (already on the branch), sign-in check off on both, as now:
   - `notify`
   - `agreement-pdf`. Its index.ts is its own code: keep it word for word and change only the two pins, `shared.ts` and `pdfload.ts`.
3. Main, as a fast-forward to the final commit. Wait for GitHub to say it is published, and check the site serves the tested files.
4. Nothing to copy to McGuireRE/portal or dunnerstunner-home.
5. Tim closes and opens the portal on his phone and his computer, before he touches any fee.
6. Ten minutes from when it was published, tell him he can carry on.

Database first, functions second, page last: the older page works with the new database and the new functions. The new page on the older database also holds up (one fee on the graph, no Last updated, no link by itself).

## While the older page runs on the new database
- Nothing is lost. A link on an unsigned agreement may move on to a newer version, and the older page shows it.
- A tab left open on the older page can't read a kicker filled in on the new one: it asks for the second percentage again, and saving there loses that it was filled in.

## Undo: check first, then backwards
**0. Look, read only, before anything moves.** Any agreement signed since with `config.apprOn`: the older PDF would leave the day out of a signed agreement's front page. If there is one, don't undo the functions or the page: put a fix forward.
1. Main back to the page at 6b405b23 (a new commit that reverts, never a force push). Wait the ten minutes, and have Tim reopen the portal.
2. `agreement-pdf` and `notify` back to 6b405b23.
3. The undo files: 137, 136, 135. They work in any order, and with the others still on.

Afterwards: a kicker filled in by the new page needs its second percentage typed again; a link already on an agreement stays, without its day on one nobody has signed; the Last updated stamps go.

One job alone: the pages are built as one, so take it out with a new commit on main, then its own undo file. 137 alone can come off with no page change: Last updated is then not offered. So can 136: the graph shows the one fee.

## Practice runs on live (one "ready" covers them; each in its own call, nothing left behind)
| File in onboarding/tests | Checks |
|---|---|
| appraisal-evidence-practice.sql | 60 |
| kicker-beside-practice.sql | 14 |
| last-updated-practice.sql | 57 |

On a local copy of today's database: every one right, alone and with the others on; all three on and then all three undone left every function, trigger, column, policy and who may run what exactly as before. None uses up an agreement number, and none waits more than 5 seconds for anyone. The functions and triggers they touch match live's (read only, 1 January).
