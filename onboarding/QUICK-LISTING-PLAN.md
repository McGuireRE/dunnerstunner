# Quick listing, then Doc signer (migrations 122 and 123)

Tim, 6:19pm NZDT 30 Dec 2026: "build direct agreement". Part A is the quick listing, part B is Doc signer. This file is a technical note;
the plan and Tim's decisions live in the central build plan. The drawing Tim approved is the design; where this note and the drawing differ,
this note says why. No client details go in this file, the tests or the commits.

Purpose, in Tim's words: "if someone says, hey, I want you to list my house, I need to get things going straight away ... I can press a few
buttons and have it spat out as part of the onboarding process." So: few taps, few words, nothing explained that he didn't ask for.

Standing rules for this build
- The legal requirements and the signing checks stay exactly as they are (`tValidate`, `tFilled`, `tReadyToSign`, `idCheckRead`, 006, 007, 092,
  119). The quick pages are a shorter way through the same engine (`T`), never a second one.
- Live is READ ONLY. No migration, no rollback block, no function deploy, no push by a builder. The rollback test runs on the local stand-in only.
- The words sellers read stay few. No warnings or explanations beyond what is listed here.
- One property per home, one person per person: use the address picker (`addrPicker`), `agreement_before`/`agreement_person_after`, never a new table.

## Part A: the quick listing

### A1. Documents (was Reports)
- The menu's last item and the page heading become **Documents**. `repTabs()` becomes the shared tabs from one array, two by two on a phone, one row
  from 640 px: Appraisals (`appraisals`), Area reports (`area-reports`), Doc signer (part B adds it), Agency agreements (`agreements`, new).
  Addresses of the first two don't change. Each tab keeps its own + New.
- **Agency agreements**: every agreement, newest first: address, sellers' names, status in plain words (Draft, With them to sign, With their lawyer,
  Signed: countersign, Signed, Ended). A tap opens the agreement (a draft made by the quick listing opens where it was left). + New: List a home.
  Ended ones sit under a fold. Up link of nothing here changes except "Reports" words that name the page.

### A2. List a home (`processes/list`; button **List a home** on Home, and + New)
- Address (the shared picker, so a home on file or on a lead is chosen, not doubled; "It's a different property" as today), owner's full legal name,
  email, + Add another owner, Next. Email is not required (they can sign at the table), but if typed it must look like one.
- A home already on file brings its owners in for him to check. A lead's home: its people are offered the way the agreement page offers them today.
- Next calls one function, `agent_quick_list` (122), which makes everything or nothing: the property (when new), a draft agreement with its people, and
  a draft basic appraisal on the same property. The same key twice (double tap, lost signal) gives the same answer, never a second set.
  - A home with a live draft agreement (`draft`, not signed by anyone): use it, add nobody twice, change nothing he typed there. One sent, parked,
    part signed, signed or countersigned: refused in plain words, with a link to open it.
  - The draft agreement starts with: `appr: 'pending'` (nothing is given yet), `mktMode: 'later'`, aml 'Manual', approach 'invited', his usual fee from
    `signup_settings.usual` (percentage and minimum) when it is filled in, and `quick: {v:1, appraisal: <id>}`. Four answers, ownership, guide,
    acks and legal choice are NEVER set.
  - A home whose newest sent appraisal is still valid and not withdrawn: no new appraisal is made; the next page says it was sent, with its date.
- The page is a "creation" address (`isCreation`), its boxes are kept on the device (KEEP) like the agreement's, and Next replaces the address.

### A3. Basic appraisal (`properties/:id/quick/:agreement/appraisal`)
- An ordinary appraisal (`appraisal_views`), marked `setup.basic = true`, that skips the seven steps. `APPR.checkSetup`: with `basic`, the campaign, method and
  plan aren't asked for, and `inspected` and the sales (or why none) are. `APPR.writeStandard`: with `basic`, only the byline, a short note, how it was
  inspected, the price opinion, the comparables and market, and Key documents. No campaign, ways of selling, plans, panel, or fee.
  Everything not basic must come out exactly as it does today (test that byte for byte).
- Your range: From, To (`fields.ranges`, one part, "Your home"). His figures; nothing is suggested.
- Backed by N recent sales: from the Sales library through `agent_sales_library` (same suburb, sold in the last 12 months, homes only, never the home itself),
  ordered by a small pure function in a new `src/quick-core.js` (`QL.suggest`): likeness (bedrooms, floor, land, kind, where known) then newest. NOT by his
  range: comparables chosen to match a price prove nothing. The best three are ticked, up to eight are shown, "Show more" and a search
  open the rest. Ticked ones become `appraisal_comps` through `agent_comp_from_sale`; unticking removes one. No photos are fetched here (so it is quick).
  Fewer than three in the suburb: 24 months, then he searches. None ticked: a box "Why there are no comparable sales", required, in his words, printed in the
  appraisal (rule 10.3).
- One line: land area and rating valuation from the council look-up (`property-lookup`), as facts he can see, with "Looked up" and never blocking the page. They go
  on the property only the way they do today (he taps to use them), or not at all.
- "I've inspected it in person" / "I've inspected it via video link": one choice, starts unticked, required before giving. Kept as `setup.inspected` ('person' or
  'video') and printed as one short line in the appraisal ("Inspected in person." / "Inspected by video link."). No recording, no reminder, no other words.
- "Give it to <first names>" (owners with an email): sends it now through the one send path. Pull the sending steps out of `viewAppraisalSend` into one function
  both pages use; the standard email and six weeks' validity. Folded beneath: "The email" (he can change it) and "See it as they will". On success the
  agreement gets `appr: 'done'`, the sent version's permanent link in `apprUrl`, `ask` = the middle of the range to the nearest thousand, `askBasis: 'median'`,
  the page says "Given to <names> by email" and the button becomes "On to the agreement". If the email itself fails the copy is sealed but not delivered: say so,
  offer "Send the email again", and leave `appr` as pending until it goes or he ticks another way.
  An owner without an email: said in one line, with the other way below.
- Checkbox "I've given them an appraisal another way": then Printed copy / Relab / REINZ / Another service (none chosen, required), and "Link to it, if there is
  one" (https only, goes in the existing `apprUrl`). Kept as `config.apprHow` ('printed','relab','reinz','other'); `appr: 'done'`, and `ask`/`askBasis` from the range as
  above. The range is then needed only for the commission example. Inspection isn't asked for (it isn't our appraisal). The basic draft stays a draft.
- A quiet link "Give it later": today's "Not yet" (the agreement is conditional on it). Tim said NOT to hold signing for the portal's own appraisal.
- "Make it the full appraisal" (link): takes `basic` off and opens the seven steps, nothing lost.
- If the agreement was signed while the appraisal was pending, giving it later leads into the existing "appraisal given" step (see where `appraisal_given` is recorded).
  An owner with no email: the same step ("Written appraisal given", with its day) is on this page.
- After an update the page is the newest version sent and not withdrawn; an update begun and not sent is a link on it. The agreement never goes back to an older version, and his own example price
  stays when the version is already on it. A sent basic appraisal has no fee, last page, plan or way of selling cards.

### A4. At the table (`.../table`)
One page over `T`, saving with `tSave` and the same autosave (KEEP, kinds `agr`/`agl`):
- Rows: Appraisal; Your fee (words from FEE.words, with the dollar example); Costs on signing (LIM and administration fee as they stand: the sellers sign these, so
  they must be seen); Marketing (Agree later); Another agent (None); How it came about (They contacted you). Each has Change. Your fee opens the existing fee
  boxes in place; the others open the existing full page at that part, with a way back here. No usual fee kept in settings: the fee boxes are open.
- What stays with the house: his usual list in one line, with Change. Then Hazards for visitors and Visits to the home, in the words the agreement prints (`QL.hazards`, `QL.visits`).
- "<Names> own it and can sell it" (`titleOk`, with today's clause 9.1.1 words beneath). A fold beside it: a trust or company, someone acting for them, GST.
- The four questions, No / Yes, never preset; Yes opens its details box, required.
- "Can wait" fold: links to the full pages. Next runs `tValidate` for both pages plus `tFilled`, and says what is missing in words that fit this page (no "page 1").

### A5. Sign (`.../sign`)
`tPage3` and `tBind3`, not a copy: a `quick` layout of the same parts, same ids, same checks, same snapshot.
- Front page table (as now), then "We've been through the 8 parts" (ticks the eight; each part still opens and can be ticked by itself), "All 11 things
  happened, guides given" (ticks them; the list stays on show, because it is what they are agreeing to), legal advice (three choices as now), photo ID, signature.
- After the last owner's signature, Tim's own pad is shown on the same page (pull the countersign step out of `viewAgentDetail` into one function used by both;
  the signature record, event, status change and emails must be exactly as today). The clients' finished copy email goes as it does now.
- "Send to their phone instead" as now. The device must be handed over safely: this address counts as in person for the lock (`lkInPerson`), the menu
  (`INPERSON_VIEW`) and the not-saved question, as the agreement page does.

### A6. Update later
A sent basic appraisal's "Make an updated version" opens the same basic page, with "What's changed" above Send. The version sent before stays as it was. Its page
also offers "Make it the full appraisal" on the new draft.

### A7. Database (122_quick_listing.sql, with 122_quick_listing_undo.sql)
- `agent_quick_list(p_key uuid, p_property uuid, p_address text, p_different boolean, p_people jsonb)` returns `{property_id, agreement_id, appraisal_id, appraisal_sent}`;
  security definer, `is_agent()`, search_path set, execute for authenticated only. Locks the property so two taps can't make two.
- A trigger on `appraisal_views` going to 'sent' with `setup.basic`: refused unless `inspected` is person or video, and there is a shown sold comparable or a reason.
  (`agent_appraisal_send` itself isn't rewritten.)
- No new table. No change to any signed-record trigger. Every UPDATE and DELETE has a WHERE (safeupdate).
- After the reviews (30 December 2026): once any owner has signed, `vendor_set_legal` refuses a different legal advice answer (the same one again is fine), both `vendor_send_to_lawyer` refuse, and `vendor_upsert_person` won't add, take over or
  rename anyone. Only stricter; each is changed in place against the text it was written for, and the undo puts it back. The pages of the next owner show that answer as settled, with nothing to choose. Tim's own functions are as they were.
- Before writing: check what is live for each function touched (120 is the newest migration; 121 belongs to the Leads chart).
- 000_schema_reference.md gets a section. Practice file and rollback test as for 120.

### A8. Tests
`quick-core.test.js` (suggest, words), `quick-listing.test.js` (the whole way through at 390 px, light and dark, no sideways scroll; the tap count for one owner in
person is 17 or fewer from Home; nothing legally theirs is preset; two owners; no email; given another way with and without a link; give it later; double
tap; no signal half way; a home already on file; a lead's home; a live signed agreement refused; the email failing; lock and leave), `documents-tabs.test.js` (extend
reports-tabs). Run the files the change touches: agreement, appraisal-send, appraisal-steps, way-of-selling, sign-up, keep-*, home-*, portal-routes, lock-*,
reports-tabs, screen-economy. The whole suite runs once, later, on the batch.

## Part B: Doc signer (migration 123; page and `offer-sign` function)

Tim, 5:28pm 30 Dec 2026: "if it do any doc, the tab should just be called doc signer ... no other company has created a doc signer that has the seal/lock/counteroffer
feature"; 5:31pm: "re 4. the portal does both. remove the requirement for a solicitors ok. ok with the portal doing it". Built in two parts on one migration: B1 a sale and
purchase agreement for any address, then B2 any PDF. The drawing's Doc signer screens are the design.

### B0. What must not move
- Real offers and everything already signed: no guard is weakened, no record wording changes for sale offers, `DRAW_VERSION` stays, old rounds redraw to the same bytes. The strict
  checks (guides, chattels reminder, initials on every page, both sides, privacy, KiwiSaver) stay for the REINZ form, listed or not. Anything looser is only for `doc.kind = 'any'`, and a test shows a sale
  offer is still refused each one.
- One engine: links, codes, taps, seal, event chain, rounds, viewer, mail log as they are. New entry functions are `agent_doc_*`; shared functions change only behind the marker below.
- The marker: `property_offers.doc jsonb null` (additive). Null: an ordinary offer, exactly as today. `{v: 1, kind: 'sale' | 'any', ...}`: made in Doc signer. `kind` never changes (guard_offer).
- Lift-out: places, rounds, seal and lock know nothing about REINZ. Name, logo, sender and emails' words come from settings (`offer_settings`, site profile), not from code. No REINZ text is ever stored in the
  repository, and the REINZ eForms site is never touched: Tim uploads his own blank.
- Records map: one new table at most, `doc_forms` (B2). Homes stay in `properties`, files in the documents store, people as offers keep them now.

### B1. A sale and purchase agreement for any address
- **Tab** Doc signer (`doc-signer`), third in `REP_TABS`. The list: every sale agreement with a draft or a signing, and everything made here, newest first: "address: Sale and purchase agreement", "Not listed with you." when
  there is no agency agreement in force, and its state (Draft, With <names> to sign, Counteroffer from <side>, Signed by everyone, Withdrawn). + New: Start.
- **Start**: "Put in a document" (a PDF from the phone or computer) or "Or start with an address". A REINZ sale and purchase blank of the known edition is recognised by `readEdition` in the browser and goes the B1 way;
  its address and sellers' names are read from what is printed on it when it is part filled. Any other PDF goes the B2 way (until B2 is there: said in one plain line).
- **The home** (`agent_doc_home`): the address picker. On file: that home. Not on file: `lead_property_for` makes a `profile_only` one, with no lead. It must not show as a lead, start a timeline, reach the area
  report, the buyer's link or a listing. Pickers and lists say "Not listed with you". Check everywhere a profile_only home is shown or opened (viewProperty sends it to the lead page: a home with no lead needs its
  own answer: its Doc signer page).
- **Home and sellers** (one page, autosaved): address; legal description and title ("Looked up. Check it before you use it.", the council engine, `properties.legal_description`, `title_ref`); sellers' full legal names and emails (`property_people` owners; on
  file ones brought in for him to check, because they may be old); the sellers' lawyer (the Lawyers picker, `pickVendorLawyer`); "Who holds the deposit?" (Your usual trust account / The sellers' lawyer), nothing chosen to begin with. What belongs to this
  agreement only (lawyer, deposit holder, the title and legal words used) is kept in `doc`; the home's own facts on the home, as the rest of the portal does.
- **Sellers' sign-in**: `is_property_party` reads an owner's email as leave to see the property. For a `profile_only` home that must not be so (this only takes access away). Say what else reads it.
- **The offer**: the offer form he already has (`viewOfferNew`), then "Make the draft". Then Ready to check, Send it to sign, Signing: `viewDraftReview`, `viewSignRelease`, `viewSigning`, `viewRoundPresent`, with their returns and up links
  going to Doc signer when it began there.
- **An empty blank** (draft-core.js): new optional places found by their printed labels: vendor names (front, back, under signatures), address, estate, legal description, area, title, deposit holder where the form has one. planDraft takes a `property` block for them.
  Where words are already printed on the blank they are left alone, as the deposit is. `deposit_empty` becomes a box he can fill, so an empty one no longer stops him for good. The vendors' lawyer comes from `doc` when there is no agency agreement.
  A draft from a pre-filled blank must come out byte for byte as it does now (a test).
- **Agreed**: the date, the lock and the agreed emails as now. `agent_set_stage(... 'under_offer')` only where there is a countersigned agency agreement; no message about a stage otherwise. The deposit holder and lawyer he chose are filled in to begin with.
- **Off for an unlisted home**: the buyer's own link and QR, Under offer, timeline. Home's Needs you names the address, and the "no blank ready" nag knows Doc signer.
- OFFERS-PLAN.md: the lines that wait for a solicitor (31, 83, 352, 489, 515, 737) say Tim lifted it at 5:31pm NZDT 30 Dec 2026.

#### B1 as built (30 December 2026; 123 written, tested on the local database, NOT applied)
- Files: `migrations/123_doc_signer.sql` and its undo; `src/doc-core.js` (rules and words), `src/doc-ui.js` (the list, Start, Home and sellers, the tops of a draft and of a signing page); `src/draft-core.js` (the new places,
  `property`); the offer pages in `src/app.js`. Tests: `doc-signer.test.js` (an address, an empty form, in person, light and dark), `doc-signer-ways.test.js` (a part filled form, links, a counteroffer, a listed home, what goes wrong),
  `doc-core.test.js`, `draft-core.test.js` with `draft-bytes.js`, `doc-signer-rollback.js`, `doc-signer-race.js`, `doc-signer-practice.sql`; `doc-kit.js` is shared by the browser tests, B2's too.
- 123 needs nothing from 121 or 122. Order: 123, then the page. B1 changes nothing in the `offer-sign` function; it works the same before and after 123.
- A second column, `properties.doc_draft`: the same words while he gets one ready and there is no offer yet. It moves onto the offer's `doc` when the offer is added.
- Two guards, each only ever stricter: a draft made here can't be approved, or go to sign, once the address, sellers, title, legal description, lawyer or deposit holder differ from what it was made with (`doc_print`). After it has
  gone, only a seller's missing email can still be put in, until it is agreed.
- The labels the reader relies on for the new places. They are what the synthetic form prints; the real form's exact words can't be checked here. Front page: `VENDOR:` once; `PROPERTY` and `PAYMENT OF PURCHASE PRICE`
  as the bounds; between them `Address:`, `Estate:`, `Legal Description`, `Area:`, and `Record of Title`, `Certificate of Title`, `Unique Identifier`, `Title Reference` or `Title:`; `Deposit holder`, `Deposit held by` or `Deposit to be held by`. Back
  page: `VENDOR:`. Signatures: `Name:` under the vendors' lines. A label seen twice, or not at all, gives no place: he is told which, and puts it on himself on the places page ("Home, sellers and deposit" in its list).
- **Owners on file** (after the reviews): the list can never be saved empty, and emptying a row never takes anyone off. Only on a home that is just on record does Remove work on owners on file. Where the home is listed, has an agency agreement
  sent or signed, an invitation has gone out, or the owner has a sign-in, their name and email are shown and changed on the property file only (an email that was empty can be filled in here). Otherwise a name or email can still be corrected here. `doc_row` says which in `kept`.
- A draft asks when the home on the form isn't word for word the one here (NZ and the postcode aside), or the form names anyone besides these sellers.
- What isn't known is asked on the draft with a box beside the line, never guessed: the estate, the area where it has a place, an empty deposit.
- Off for an unlisted home: the buyers' link can't open (its stage check), no stage, no timeline (`timeline_signs`), no lead, no area report. Approving the places keeps the ticked chattels, as it always has, on a closed `offer_links` row.
- For B2: `doc.kind = 'any'` is allowed by the column and made by nothing. The list leaves it out until B2 draws it. Start says one plain line for any other PDF (`doc-ui.js`, `take`).

### B2. Any PDF
- **Upload**: any PDF up to the store's size limit. Encrypted, damaged or empty ones are refused in plain words. A turned page or one with an offset or cropped box is made upright first, so ink lands where the box was drawn; that made-upright file is what is
  kept, hashed and signed (the original is kept beside it). Blanks from here have `edition_checked = false`, or they stop real drafts on that home (024:137).
- **What and who** (one page): its name ("Access form"), which home it is about (the same picker; needed, because every file belongs to one home), who signs first and, if there is one, who signs after them (names; an email each to sign on their own phone).
- **Places**: drag boxes on the pages: + Signature, + Initials, Date, each tied to a person, moved and resized by finger, mouse and keyboard. The canvas is lifted out of `viewDraftReview` into one shared editor, not copied. Every signer needs at least one signature.
  A date box is filled with the day that person signs (NZ time), by the seal, never typed.
- **"Remember these places for this form"**, ticked: `doc_forms` (name, a print of the form made of page count, page sizes and a hash of its printed words, never the words themselves; places by who signs, 1st, 2nd ...; last used; put away). The next PDF with the same print has its boxes
  put in to begin with, for him to check and move. RLS as the other Tim-only tables.
- **Signing**: `agent_doc_start`, `agent_doc_places`, `agent_doc_release`, `agent_doc_present` put the rows in themselves, so `offer_clean`, `agent_blank_add`, `agent_blank_map_save`, `agent_draft_add`, `agent_draft_approve`, `agent_signing_release` and `agent_round_present` stay as they are.
  Consent to sign electronically, drawing the signature and tapping each place come first, as in offers. The two sale guides, the client acknowledgement and the chattels reminder are not shown: they aren't about this document. Initials are asked for only when there are initials boxes. In person: photo ID, or finish without
  one after the warning, as now. By link: the personal link and emailed code, as now.
- **Counteroffer, seal, lock**: a second side can strike out or write a change, which goes back as the next round, as in offers. When the last side has signed a round with nothing changed since, it is final: locked, "Signed by everyone", with Save or share the PDF and a copy emailed to
  each signer (wording for a document, kept in mail-core). There is no agreement date step. With only one side, their round is final.
- **Record page**: a neutral wording branch in sign-core and nego-core (names, not "purchaser", "vendor", "REINZ"). Sale rounds keep their bytes.
- **Elsewhere**: not a sign of an offer for the timeline (`timeline_signs`), not in a home's Offers tile, buyer counts, area reports or "no blank ready"; search and the Diary call it by its name. Privacy checks that look for buyers' figures don't apply.
- The `offer-sign` function must work for both kinds before and after 123 is applied. Go-live: 123, then the function, then the page.

#### B2 as built (31 December 2026; in the same 123, tested on the local database, NOT applied; the function NOT deployed)
- Files: 123 sections 5 to 7 and its undo; `src/doc-any.js` (taking a PDF in, and a document's one page), `src/box-ui.js` (the one box editor, lifted out of `viewDraftReview`, which now uses it), `src/doc-core.js`, `src/doc-ui.js` (Start, the list),
  `src/nego-core.js`, `src/sign-core.js`, `src/mail-core.js`, `fn/offer_sign_handler.ts`, and in `src/app.js` the signing screens. Tests: `doc-any.test.js` with `any-pdf.js`, `doc-any-fn.test.js` (the function, and a sale's bytes), `doc-signer-run.js` (whole
  signings through the real database functions), and more in the rollback, race, `doc-core` and `search-core` tests.
- Go live: 123, then the `offer-sign` function, then the page. The function works for sale signings before 123, and for those already out.
- One page per document, `doc-signer/<home>/<id>`: its boxes until it goes, then who has signed and what is next. Every older offer address for one goes there. Looking at a sealed round and sending it on are the same screen, so sending is what says he looked.
- + Signature puts a date beside it, which moves with it until he moves it on its own. Each tap goes to the next person with nowhere to sign, unless he has just picked who.
- A first version can't be marked by a signer: the page has "Ask Tim for a change". From the second round: line through, cross out, add text, write by hand, reinstate. By link only where he ticks "They can change it from their link", which starts as his setting has it.
- **What is out stays as it went out.** "Change it" while a signing is out keeps the names and boxes in `doc.next`; every screen, link and record goes on reading what was sent. Sending it again puts the change in place as it replaces the signing, and asks once
  if somebody has started. "Leave it as it went out" (`agent_doc_leave`) drops it, and so does the round being signed by everyone. The page says when there is a change that hasn't been sent. If the people who signed a round aren't that side's
  people in the document, it isn't made final and isn't sent on.
- The page keeps what he changes on the device until the portal has it (the same engine as Home and sellers, kind `docany`), so nothing is lost on patchy signal, and a box changed on two devices asks which to keep. So there is no "leave?" warning.
- Nothing is stopped or withdrawn from a signer's own link; "Ask Tim for a change" and "I say no to it as it stands." are there.
- **Forms**: what a form's fields, a stamp or typed-on words show is drawn on the page itself before the fingerprint, and the fields go, so nothing sits over a signature or can be filled in later. One that won't come across, one already signed digitally, and an
  XFA form are refused plainly. A turned page with a note stuck on it that has no picture of its own is refused too. The file that came is kept beside it, "(as it came)". A sale form put in through Doc signer has the same. A file with none of this, already upright, is
  kept byte for byte.
- A page whose corners are written the other way round is stood right too. And before anything is sealed, every place, change and signature line must lie on its real page (`onPage`), for this kind of document only: if one doesn't, it isn't sealed.
- Boxes are sized to the page. On a small screen initials and dates say who by letters ("SS", "Date SS"); the whole name is what a screen reader says.
- `doc_forms` is written when he sends (`agent_doc_release`) and looked up on Start, by the printed words, so what was typed in a form's own fields makes no difference. A form with too few words to know it by (a scan) has no print and no tick box.
- A home in Removed: its document pages say so, with no tools: only Bring it back, as on the property file.
- A signer is never an owner or a buyer of the home: no `property_people`, no `person_links`, no `details`.
- Final writes the agreement row itself (`doc_any_final`, on the last round): no date step. Each signer with an email is sent their own copy, once he presses Send.
- For any link that no longer works, a sale's too, the page is headed "Signing" (it was "Sign your offer"): it can't know what it was for.

### B3. Tests
B1: `doc-signer.test.js` (start both ways, an address on and off file, a full run to the lock at 390 light and dark, by link and in person, a counteroffer, an empty blank and a part filled one, nothing on the listing side stirred), draft-core's byte test, database rollback, race and undo tests. B2: `doc-any.test.js` (place, move,
remember, find again; one side, two sides, two signers a side; a change back and forth; turned and cropped pages; encrypted refused; no initials), and one test that every rule loosened for `any` still refuses a sale offer. mock.js mirrors each changed condition. Then every existing offers, signing and draft file.
