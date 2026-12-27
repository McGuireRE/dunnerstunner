# Small bundle, 28 December 2026 (migration 112)

Tim, 10:51am NZDT 28 December 2026: "1 and 2 yes" (1 was this bundle: build it). Not a "ready", not a "put it live". Technical notes only; the one
plan is the central build plan. Thread "Small bundle 28Dec", branch `claude/project-thread-il1tnc`.

## 1. "Save my contact" on the sales report
- **The card** is a file (vCard 3.0) from a new function, `contact-card` (`fn/contact_card.ts`, `fn/contact_card_handler.ts`): GET or HEAD
  `/functions/v1/contact-card/<any-name>.vcf`, sign-in check off, read from About and contact each time. On it: name, his face, role, company, mobile,
  email, office address, website, each message app that is switched on, his Facebook page, and the licence line as a note. Off means off. Any page
  can link to it: the front page, appraisals and contract texts can reuse it as it is.
- **About and contact** gets five boxes, "Your contact card": role, company, office address (its one home), website, Facebook page name. They are
  columns of `site_profile`, filled in from what Tim gave on 23 December. `site_profile_public` is unchanged, as a sent appraisal seals what it says.
- **The report's page** shows the box under the headline figures, above the texts, and a second button beside his photo at the foot. After a tap it
  is one line, with help for the phone in hand, and that phone remembers it (localStorage `mreSavedContact`). Nobody is told who tapped.
  It shows only when `report_look()` says there is a card, so the page is safe before the migration.
- **Known:** an iPhone opens the card on a sheet, and it is kept only by scrolling to the foot and tapping Create New Contact. Some app browsers
  (Facebook, Instagram) may block the file. Neither can be tested from the cloud: Tim tries both on a real phone, and checks that his face is there.

## 2. Joining two goals: the automatic reminder
`double_plan` said the other step "goes in the notes" even when it was the sales report's own reminder, which is ticked off (069) as the goal closes. It now says so.

## 3. "Same person" kept from undoing "I've connected"
`lead_person_join` moved the goal to the one kept and worked its connected day out from them, so a goal connected with the newer record lost it when the
one kept was still a lead. It now carries the higher standing and the earlier day first, as Possible doubles always has, and works out the kept
person's other goals again. How warm they are isn't changed. `person_join_take` holds those goals, so it never waits on another tap.
Two leads joined stay leads. A closed goal keeps its day as it closed, and only open goals are worked out again. Someone only met (a contact with no
connected day) doesn't make a lead a contact. As with "I've connected" itself, a kept person who becomes a contact this way has any open
sales report reminder ticked off. Joined onto a contact, a goal of the newer one is dated from them even if it is closed, as before and as Possible doubles does.
Not covered, as before: someone met who has no goal (a plain "met" says nothing about "I've connected", so the one kept stays a lead; the rare one marked connected and left with no goal is the same); a question from a file, an agreement or an offer about someone never met, which doesn't go through `lead_person_join`.

## Checks
- `bash onboarding/tests/small-bundle-build.sh`, then `node onboarding/tests/small-bundle-rollback.js` run on `sb_tpl` (`--before` shows the faults), and
  `node onboarding/tests/small-bundle-race.js` (two taps at once, with a control that must deadlock).
- `contact-card-fn.test.js`, `save-contact.test.js`; added to: `several-leads`, `doubles`, `appraisal-additions`.

## Going live (only on Tim's "put it live")
1. Practice run on live first, with his "ready": the output of `small-bundle-rollback.js`.
2. Migration 112. It stops by itself if one of the five functions it replaces has changed.
3. Deploy the new function `contact-card`, pinned to the commit, sign-in check (JWT) **off**. Open its address once.
4. Push to main; then the copy of `sales-report/` in McGuireRE/portal. The `sales-report` function isn't redeployed.

**Undo:** the old page first, then `onboarding/tests/small-bundle-undo.sql`. The five columns, `contact_card_public` and `site_card_line` stay, as nothing else
reads them. The function can stay or be deleted. An About and contact page still open from before the undo would say Saved and drop those five boxes: reload it.
