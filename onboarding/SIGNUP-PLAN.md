# The appraisal's sign-up page (part 3 of the appraisal set-up): technical notes

Approved to build as drawn (Tim, 8:47pm card and 9:23pm answer, 28 December 2026). Not a go-live. The plan document wins over this file.
Sits on ed8bf2c7 (parts 1 and 2, migration 118). Takes migration 119. Full review and a practice run.

## The shape
- **One agreement, the one there is.** The sign-up page is a new way to read and agree to a home's ordinary agreement (`agreements`, still a
  draft until someone signs). No second agreement, no second place for the fee: the fee typed there is the agreement's own `config`.
- **Fee**: `src/fee-core.js` (built, tested). Today's figures and words come out exactly as they do now; a second rate and a minimum are new
  keys in `config` (`thr2`, `pct2`, `min`). `commission` and `commText` in app.js, and the same line in `fn/shared.ts` and `fn/pdf.ts`, follow it.
  Tim's usual figures live in a private setting only he can read, never in code, tests or a commit message.
- **What he sets for one seller** is private set-up on the appraisal. The sealed copy is built from a list of what may be shown, so it stays out;
  a test must prove no fee figure reaches `appraisal_snapshots`, a seller's read, or anyone it is shared with.
- **The request**: the question engine (`qa-core.js`, `appraisal_priorities`). pri_deciders, pri_ready, pri_met_all and pri_preferred overlap with
  the three rules: reuse them, never ask twice. A new event kind, told to Tim like the others.
- **Who's there**: `property_people`, confirmed once. Title names only while he presents.
- **Lock**: a row for one seller and one appraisal, an hour at most, ended by Tim's tap, by a newer version, by withdrawing, or once an agreement
  is out to be signed. The database decides at every read and at the tap, never the page. A new table: it needs its Records map row first.
- **The seller's own code**: sign-in already sends one to their own email. The page asks for a fresh one: the sign-in time in their session
  (`amr`) must be after Tim unlocked it. No new code engine. In person the owner types theirs on Tim's device through a separate connection
  that is never kept, so Tim stays signed in and the database sees the owner, not Tim. Both to be proved before anything is built on them.
- **Tap to agree**: the same checks as `vendor_sign` (006): the 8 guide sections, the 11 acknowledgements, the legal advice choice, plus the fee
  whole and unchanged since it was shown. Writes a `signatures` row with no drawing (`image_path` may be null) and the method, the button's
  words, the summaries shown, the code's time and the device in the sealed `snapshot`. The drawn signature stays beside it.
- **Folded terms**: gist, more, exact wording. The gist starts from `GUIDE`. Each summary belongs to one agreement version and shows only once
  Tim has ticked it. Never folded: the fee and its dollars, length and ending, two commissions, legal advice.
- **Print**: the finished copy says "Agreed by tapping", the name and the time, where a signature would be (`fn/pdf.ts`, so a function deploy).

## As built (look 17)
- The code is the sign-in service's own six digits, emailed by `fn/notify.ts` (`ap_code`), up to six for each time Tim opens the page. In person it is
  checked on a second client that is never kept.
- The agreement stays a draft until the last owner taps, so nobody can read it, or the fee, from their own sign-in before then. Once one owner has
  tapped the rest tap too: signing by hand is offered only before that, or after Tim ends the agreement and starts again.
- `signup_seen` marks the terms, people and ticked summaries as shown. The tap is refused if any has changed, if the fee or legal choice differs, or if
  either Real Estate Authority guide hadn't loaded. A later owner ticks for themselves that it all happened. A tap sent twice counts once (`signup_agreed`).
- `signatures_tapped` refuses a signature that says it was tapped unless this page did it.
- The closing button asks the four questions. Under it is the way into Your campaign: always while presenting, and on a seller's link once shared.
- **Three shapes of fee** (Tim, 7:24am to 7:45am, 29 December 2026): `aboveType` `whole` (a percentage of the whole price), `none` (one set amount) and
  `split` (the kicker: one percentage up to a price, another above it), beside the two older ones. `FEE.words` says the fee, `FEE.least` the minimum as
  its own term, `FEE.full` both; anywhere with one line uses `full`, so the minimum is never dropped. His figures come from `signup_settings`
  (`usual`: pct, min; `kicker`: low, high, from). `src/fee-graph.js` draws the kicker: what they keep, and the whole fee with its first part in it.
- `feeBox` with `usual` is his own: he ticks one or more shapes, each filled in, one minimum for all of them. Without it, it is the space in front of the
  sellers when he types it there: one shape, empty, no word of the others.
- **More than one fee** ("Yes to all", 8:53am, 29 December): a list of fees is `{ offers: [...] }` (`FEE.list`, `FEE.join`), in `setup.fee` and on screen, never in
  an agreement's `config`. `signup_offers` holds the fees offered and each owner's choice. While they choose, the agreement has no fee, so nothing can sign it. Once every
  named owner has chosen the same one, `signup_settle` puts it on; a change of mind takes it off, and so does adding or naming an owner; after the first tap it is
  fixed, and the page opens for the other owners on that one fee. A whole fee Tim types on the agreement himself, not one of those offered, ends the choice. The tap
  seals what was offered, and who chose it and how. `signup_unsettled` is the one test of all this: it holds the tap, signing by hand and sending to sign. What Tim is
  part way through typing on the Discussion page is left alone (that page saves box by box) and never shown to them.
  A different name or email on an owner's row is a different person: that choice goes. Once the agreement has gone out the fee is fixed, for an owner added since too.
  While they are choosing, the Discussion page shows the fee and has no boxes for it, and never writes it (`T.offered`, asked by `tOffers` when the agreement opens and at each save): one place to change it, the appraisal's card.
- Choosing together over an owner's own different choice is refused once, naming them; a second tap (`p_sure`) does it.
- **"Show the fee"**: in person the fee is hidden until he taps, then comes up filled in and goes on the agreement if it wasn't. With several, they choose together
  (`agent_fee_together`), and each still agrees with their own code. "Change it" is the typed space. With nothing worked out beforehand, the tap gives that space.
- The PDF's guide ("not part of the agreement") says how the fee works for the shapes that aren't tiered, in the words Tim said yes to.
- No warning beside the kicker (Tim, 8:58am: "Remove the box and dont replace it with anything"), and five explaining lines cut (9:08am, "Yes, cut them").
- Your priorities: the question about other agents is reworded (`QA.newer` for drafts and templates; 119's section 8 for the standard set). Sent copies keep theirs: 119
  stops if one has no question list of its own, or if an agreement is already signed with one set amount (its guide page would read differently). Both were none on 29 December.
- Checked: `tests/sign-up-rollback.sql` (180), `sign-up.test.js`, `signup-core.test.js`, `fee-core.test.js`, undone exactly. Reviewed independently ten times.
- **Sellers' copies** (Tim, 29 December 2026: "The sellers need a copy of the agency agreement sent to them"; his card: "When each agrees, and once you sign"):
  `fn/agreement_copies.ts`, called by notify's `signed` whenever anyone signs, by hand too. Each owner's own copy as they agree while others are still to; the usual
  email once all have; the finished copy once Tim has signed (section 126, Real Estate Agents Act: a copy signed by the agent within 48 hours). What has gone is in
  `agreement_events` (copy_emailed, `detail.stage`), so asking again is safe. No migration. notify must go live with the page: an old notify sends only the usual email.
- Go-live: practice run `tests/sign-up-practice.sql`; 119 after 118; main straight after; then notify, the functions that make agreement PDFs, and
  lawyer-view, pinned to the commit, each with the sign-in setting it had. Then prove a real emailed code, to Tim's own address, before the page is opened for a seller: the code's email is part of the new notify, so it can't be tried earlier.

## Order
1. Fee rules (done), then the private setting and his step 7. 2. The request and who's there. 3. The lock and the page. 4. Terms and summaries.
5. Tap, seal and print. 6. Kicker. 7. Whole practice run, reviews, pictures.

## Open
- The words a second rate and a minimum add to the agreement are new wording: show them to him before go-live.
- The agreement says List Now can be paid in instalments, and page two follows List Now's website (one repayment). Page three puts both in front
  of the same seller. Agreement wording never changes without his yes: ask, with suggested words.
- `tests/mock.js`, the browser tests' stand-in database, is being left alone until Tim has said whether it may be changed. Part 3's browser tests
  need the new functions in it. The database side is tested on a local copy meanwhile.
