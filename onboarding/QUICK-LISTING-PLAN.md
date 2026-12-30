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
- Before writing: check what is live for each function touched (120 is the newest migration; 121 belongs to the Leads chart).
- 000_schema_reference.md gets a section. Practice file and rollback test as for 120.

### A8. Tests
`quick-core.test.js` (suggest, words), `quick-listing.test.js` (the whole way through at 390 px, light and dark, no sideways scroll; the tap count for one owner in
person is 17 or fewer from Home; nothing legally theirs is preset; two owners; no email; given another way with and without a link; give it later; double
tap; no signal half way; a home already on file; a lead's home; a live signed agreement refused; the email failing; lock and leave), `documents-tabs.test.js` (extend
reports-tabs). Run the files the change touches: agreement, appraisal-send, appraisal-steps, way-of-selling, sign-up, keep-*, home-*, portal-routes, lock-*,
reports-tabs, screen-economy. The whole suite runs once, later, on the batch.

## Part B: Doc signer (123)
To be written when part A is reviewed. It adds the third tab, a sale and purchase agreement for any address, and any PDF with places to sign.
