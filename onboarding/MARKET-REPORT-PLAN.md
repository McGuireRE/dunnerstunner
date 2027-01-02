# The dunnerstunner sales analysis (the Dunedin market report)

Technical notes only. The plan is Tim's central build plan. NOT live.

Tim, 3 January 2027 (NZDT, by voice): "that is a pretty fantastic report, and I think that it needs to be a standalone thing and sent to a different cohort"
(8:34am); build it as its own page on the portal, yes (8:38am); then, asked whether it should also join the dunnerstunner report, "I think the first
option" (8:44am): **both**. It is part two of that report and keeps a link of its own for the sellers he chooses.

Then, typed: "Make this a tab in the dunnerstunner report. Call it the dunnerstunner sales analysis." (9:06am) and "Ensure it conforms to the chosen looks
whether fun look or my serious look" (9:07am). Files, tables and the address keep the name market-report.

## What it is
| Way in | Who | How it opens |
|---|---|---|
| `/market/<code>` | the sellers Tim sends it to | the one shared link: on, off, or a new one. No sign-up |
| "dunnerstunner sales analysis" tab on `/sales-report/` | anyone who has that report | their own report link, or the tag of one of Tim's emails. A switch of its own |
| `/market-report/#write` | Tim, signed in to the portal on that device | his words, and both switches |

- **Figures**: the last 13 full months from the Sales library (`sales_library_read`), made again at most every five minutes, so Friday's update and any
  correction flow in, and the report turns over on the 1st. The page does the sums (`market-stats.js`: a like-for-like price model with 95% ranges).
- **Never**: an address, an id or a photo; the method of sale (REINZ has no "deadline sale", so a comparison would mislead: Tim, 8:35am); an
  automated value.
- **His words**: seven places. They save as he types and only he sees them until "Show readers these words".
- **Honest wording**: "held steady" only when the whole likely range is within 3%; a change only when the range is all on one side; otherwise the heading is Tim's
  "a balanced market", with "Plenty of opportunity" in the line under it (10:44am and 10:45am, 3 January), and the year's section says the gap is too small to call a change. Each
  of his notes shows the day he showed it, because the figures move on and his words don't.
- **Looks**: fun or elegant, whichever the reader has chosen (`front/look.js`, kept on their device, shared with the sales report). The fun colours, letters, sky,
  scenes and weather are cut from the built sales report by `build-market-report.py`, and the scene script from `sales-report.js`; nothing is copied by hand.
- **"Ask Tim to call me"**: the sales report's own sign-up and call, with the tag `market-report`. One person, one lead, one step on Needs you, one email to
  Tim. From part two it is the report's own ask, because it knows them.

## Shared engines and records
Reused: `sales_library_read`, `report_groups`, `report_suburb`, `market_report_months`, `report_look`, the report's links, stamps, limits and sign-up, the sign-in lock,
the contact bar, `market-core.js`. New records: `market_report` (the link and two switches), `market_report_notes` (his words), `market_report_cache`.
No new table for people, files, emails, history or signatures.

## Files
`migrations/140_market_report.sql` and its undo; `fn/market_report.ts`, `fn/market_report_handler.ts`; `src/market-report.html`, `market-report.js`, `market-write.js`,
`market-deep.js`, `market-stats.js`; `src/build-market-report.py` (run last by `build.py`; runs alone too); the tab in `src/sales-report.*`; the address in
`404.html`, `portal/index.html`, `portal/sw.js`. Tests: `market-report-fn`, `market-report-page`, and `market-report-practice.sql` (35 checks).

`sales-report/index.html`, `404.html` and `portal/index.html` were changed by the same edits as their sources, without running `build.py`. Run `build.py` once when
the batch is joined: it should change nothing else.

## Going live (each needs Tim's "put it live")
1. Practice run: `tests/market-report-practice.sql` on live, with Tim's "ready".
2. Migration 140. Both switches start off, so nothing shows.
3. Push to main. Then deploy `market-report`, pinned to that commit, sign-in check OFF (like `sales-report`).
4. Copy `market-report/`, `sales-report/`, `404.html`, `portal/index.html` and `portal/sw.js` to McGuireRE/portal, as for area reports.
5. Put Tim's commentary from the draft page into the seven drafts (not shown).
6. Tim opens `/market-report/#write`, reads his words, shows them, and turns on what he wants.

**Undo**: turn both switches off (at once). To take it out: revert the merge, remove the function, then `140_market_report_undo.sql` (copy his words first).

## Left for later
- A way to `/market-report/#write` from the portal's own menu.
- Tenure: 6 of about 2,970 sales have it. LINZ titles could fill it, with Tim's yes.
- The eight parts of town are Claude's grouping, not Tim's.
- The lead's line for a caller says "Asked for the Dunedin sales report (... market-report)": the sign-up is shared.

