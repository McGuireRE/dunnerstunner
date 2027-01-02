# My settings, behind Tim's photo

Drawing, settled by Tim 2 January 2027: https://claude.ai/artifact/Tg2tmLXwa7gr3ijjkQ1adU. "Build it" 8:39pm NZDT the same day.
Page only: no migration, no new table, no edge function. Undo: put the page files back as they were and rebuild.

## The menu (acctMount, acctClose, acctSync in app.js; `.acct-menu` in styles.html)
The round button's menu starts with the title "My settings" and four groups, then a line, then About and contact, Lock and sign-in
code, the light or dark switch and Sign out. One list in the code (`SETTINGS`: group, then name and address) draws it.

| Group | Pages, in order |
| --- | --- |
| Appraisals | Templates `appraisals/templates`, Questions `appraisals/questions`, Standard documents `appraisals/documents`, Google reviews `appraisals/reviews`, Header library `appraisals/headers`, Example pictures `appraisals/examples` |
| Fees, offers and timelines | Your usual fee `settings/fee`, Timeline templates `settings/timeline`, Offer settings `settings/offers` (new), Clause library `settings/clauses` (new) |
| Reports and sales | Sales report picture `settings/report-picture`, Report links and QR codes `area-reports/links`, Sales library `appraisals/sales`, For-sale list `appraisals/for-sale`, Market figures `appraisals/market` |
| Connections | Claude `claude`, DwellHub `settings/dwellhub`, LockedOn `leads/lockedon` |

- Phone: each group is a button (`aria-expanded`, its count, a chevron); its pages drop down under it, one group open at a time. All
  are folded each time the menu opens. The menu spans the screen less a small margin, and scrolls inside itself when it is taller than
  the screen. Every row is at least 44 px; no sideways scroll at 390 or 360.
- Laptop (the width where the portal's menu sits in the header): four columns, nothing folded, group names as plain headings.
- Every row is a `plink`, so leaving a page with unsaved words asks as it does now. Any tap on a row, a tap elsewhere, Escape and a
  change of page close the menu, as now; focus goes back to the button on Escape.
- About and contact goes to its edit page (`settings/about`), and always shows. On sellers' pages the picture still opens the overlay.
- A new settings, template or default page goes in `SETTINGS`.

## Two pages of their own
- `settings/offers`, "Offer settings": the KiwiSaver days, the two negotiation ticks and the four clause wordings, moved as they are
  out of the home's Offers tile with the same functions, ids and words. If a read fails the page says it didn't load, with Try again:
  it never shows a default as though it were his. The home's tile keeps its own link, holidays and chattels, and links to this page.
- `settings/clauses`: the same clause library, with no home behind it. The one under a home keeps its address and Back button. The line
  that says to edit wording "on the Offers tile, under Link and settings" points to Offer settings instead, as a link.
- Both go up to Home, like the other settings pages.

## Taken away
"Libraries and settings" (`#apvLibs`) at the foot of Appraisals. Links beside the work (your usual fee, Templates, Header library) stay.
