# Saving as you type (28 December 2026)

Technical notes only; the plan is Tim's central build plan. Drawing approved 11:03am, "Build it" 11:04am, 28 December 2026. Not live.
Stacked on Tell Claude (PR 50, migration 111) and Small bundle (112). This job's migration is 113.

## The rule
- Only Tim sees it: it saves itself, with "Saved 10:52am" at the top and "Undo my changes", and no Save button.
- It reaches someone else, or can't be taken back: the words are kept on the device and his tap does it. Names, phones and emails, a new
  lead or person, a sent agreement, About, legal wording.
- Signing, sealing, locking, sending, sharing, closing, joining, removing: never by itself.
- Cut off part way (a call, the screen locking, the page closing): marked "Part way through" on Home until he taps "It's finished". A
  reminder only. It holds nothing back.

## The pieces
1. `src/keep-core.js` (done, `tests/keep-core.test.js`): the rules of one page's record. Per box, not per page: two devices changing
   different boxes never clash. `next()` gives `{ p, was, visit }`; the database answers `{ ok: true, now? }` or
   `{ ok: false, stale: { box: its words } }`.
2. `src/keep-ui.js`: the store on the device, the timer, the line at the top, the clash card, undo, the mark, Home's list. One copy.
3. Pages, each with a list of its boxes, a check for each, and the call that saves: a lead's sighting and wants; a person's notes and
   wants; a home's facts; a draft appraisal's set-up and templates; a draft agreement's terms; the Sales library's figures.
4. Migration 113, all new functions, none replaced. Each takes what the box held when he began and refuses if another device changed it,
   then calls today's own save, so every check stays where it is.

## Settled while planning
- `crm_contact_changes` can never be edited, and stays so. A person's notes would write a line for each pause, so 113 keeps the visit's
  starting words in a small table of its own and writes ONE line when the visit ends: on leaving, or when the page is next opened.
- Tell Claude's Undo compares every row that points at a lead or person, found by foreign key. So 113 adds no column to `leads` or
  `crm_contacts`, its table has no foreign key to them, and `tests/tell-claude-rollback.js` is run after it.
- A figure or a fact saves on leaving the box, so there is one row for each change, never for each key.
- An email on a property file opens that file to the address: never saved by itself. The same goes for the people on an agreement; only
  its terms save.
- A new agreement with no record yet is kept on the device only, until his first Save.
- An appraisal whose range is incomplete or the wrong way round keeps what was typed ("Not used yet") and the last good range stands.
