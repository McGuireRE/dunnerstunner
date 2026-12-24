# Honest wording for sale texts (build brief)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md). Thread "Text sign-up 23Dec".
Tim, typed, 8:45am NZDT 25 Dec 2026: sales are known "once the sale is published", "not the moment it sells ... I need to maintain
integrity here and not promise them the impossible." Card "Build it" (9:06am) to the wording below. Typed at 9:06am, about the Sales
library's tick: "make sure that it is clear that this will be seen by public". A build only: his "ready" and "put it live" are to come.
Live is read only for every builder and reviewer. No text or email is sent by any test.

Never again, anywhere public: "the moment", "just sold", or a promise of news when a home sells.

## The words (as Tim saw them)
| Where | New words |
|---|---|
| Heading: the texts' own page (h1, title, og:title, image alt), dunnerstunner.co.nz/texts, both report panels | Know what's sold near you |
| Line under it (page, descriptions, panels) | A short text when a sale is published in the suburbs you choose, with a link to see the home and its price. |
| New small line, on the page and both panels, by the line above | Sales are published after the agent records them, so a text can come days or weeks after the sold sign. |
| Buttons (page, panels, front page) | Text me about sales near me |
| "Your texts are on" page | We'll text you when a sale in Roslyn is published. (several: "in Roslyn or Mornington"); off: We won't text you about sales. |
| The text, one home | Sale published in Roslyn: 12 Sample Street, sold 14 December. then the tail as now |
| The text, several | 3 sales published in Roslyn: 12 Sample Street, sold 14 December; ... then as now, each named home with its sold date |
| The page a text opens | Sold in Roslyn on 14 December |
| sale-texts/share.jpg (1200 x 630) | the same picture with the new heading, line and example text |

"in the Dunedin suburbs you choose", the consent words, the confirmation text and the emails stay as they are.
A sold date from last calendar year gives its year ("sold 14 December 2025"), in the text and on the page.

## How
- Migration **090** (a holding number: other jobs are building at once): `create or replace` of `report_text_sales` and `report_texts_ask`
  only, each word for word from 078 but for lines marked `-- 090`. `report_texts_ask` gains one key for the small line. Same owner, grants,
  volatility, search_path. No table, column, trigger, policy or grant. The rows p_sales holds already carry the sold date (element 3).
  A text stays within 306 plain characters (GSM only) as now: drop homes, then dates, before going over. Never a price.
- Old and new together: the new page on today's database (no small line in its answer: the page still shows it, from its own words) and
  today's page on the new database (it ignores the new key).
- Pages: `src/sale-texts.html`, `sale-texts.js`, `sale-texts-form.js`, `sales-report.js`; build with build.py. The report page's limit is
  194,000 characters: make room by trimming repeats, never raise it. `front/index.html` and `front/texts/index.html`.
- The Sales library's tick (`app.js`, done in the first commit) says the public will see the sale.

## Tests
Extend text-signup, sales-report, front-page, sales-library and the older rollback builders where the words changed; a rollback test and a
practice block for 090 built like tests/address-questions-rollback.js (guard on the bodies it changes, 3 s lock wait, undoes itself, quick
with live-like numbers). No sideways scroll at 390 px, light, dark and fun. A check that no public page or text says "the moment a home
sells" or "just sold". 071's, 077's, 078's and 079's own rollback tests still pass with 090 on top.

## Go-live (each step on Tim's own words)
LIVE 25 December 2026 ("Put it live", 12:57pm NZDT; 090 = 20261224235918). The order: 090; merge to main; then McGuireRE/portal (sale-texts/, sales-report/index.html) and
McGuireRE/dunnerstunner-home (index.html, texts/). The door is unchanged unless the build finds otherwise.
Undo: the pages back first, then the two functions again from 078.
