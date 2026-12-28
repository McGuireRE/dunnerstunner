# Saving as you type (28 December 2026)

Technical notes only; the plan is Tim's central build plan. Drawing approved 11:03am, "Build it" 11:04am, 28 December 2026. Built 28 December, not live.
Holds Tell Claude (111, live), Small bundle (112) and the Add buttons branch at 1f07f22. This job's migration is 113; it needs nothing from 112.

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
   wants; a home's facts; a draft appraisal's set-up and templates; a draft agreement's terms. The Sales library, the For-sale list,
   an appraisal's Sections, an agreement's address and people, and an agreement anyone else can see are `local`: kept on the device until his Save.
4. Every other page (`KINDS.page` in keep-ui.js, "page words"): what `unsaved-core.js` says is typed and not saved is kept under the page's address and
   put back on return, only into the same box (same name, same label, holding what it held, and in the same record's form). A form that serves several records says whose it is: `data-kpid` (an id) and `data-kpfor`
   (the words he sees). Any new form of that kind needs both. A box named only by its place in a list never gets words put back: they are shown to copy.
   Otherwise it is shown to copy. A form that serves several records (a comparable, a directory row, each owner) must carry `data-kpfor` with whose it is.
   Any page drawn again calls `wordsTurn` (header does it) before `JDIRTY` goes false, so a redraw never lets words go. A tick or a choice is
   shown, never made for him. Nothing is sent. `H.keeps(path)` leaves out the diary and offers (stores of their own), sign-in codes, identity checks
   and forms sellers fill in here. Tests: `keep-tap.test.js`, `keep-return.test.js`.
5. The "not saved yet. Go anyway?" question is asked only when something can't be kept: `leaveTyped()` and `beforeunload` in app.js. `JDIRTY` is
   `'page'` when a page called itself changed because of typing, and `true` when it holds something that isn't words (an order, a picture), which still asks.
6. Migration 113, all new functions; the one live function touched is 097's `double_known`, which gains a line (below). Each takes what the box held when he began and refuses if another device changed it,
   then calls today's own save, so every check stays where it is.

## Settled while planning
- `crm_contact_changes` can never be edited, and stays so. A person's notes would write a line for each pause, so 113 keeps the visit's
  starting words in a small table of its own and writes ONE line when the visit ends: on leaving. One cut short goes on if he is back on that person within
  half an hour, on any device (so two devices in turn are one line). After that its line is written the next time any person's page keeps something or is left, dated when its last word was.
  (A line written while the "Same person?" page is open makes it ask for another look before joining. Rare, and nothing is lost.)
- 097's joins stop when something they don't know points at a person, so `double_known` is told about the visits ("stays": the line goes in the history of the record it was typed on).
- A price or a number of bedrooms that isn't a number is refused, where today's Save leaves the box empty without saying.
- A home's facts reach a seller's vendor declaration (`vdFromFile` fills it from the home's file), as they do with today's Save; the seller's pages show none of them otherwise.
- Tell Claude's Undo compares every row that points at a lead or person, found by foreign key. So 113 adds no column to `leads` or
  `crm_contacts`, its table has no foreign key to them, and `tests/tell-claude-rollback.js` is run after it.
- A figure or a fact saves on leaving the box, so there is one row for each change, never for each key.
- An email on a property file opens that file to the address: never saved by itself. The same goes for the people on an agreement; only
  its terms save.
- A new agreement with no record yet is kept on the device only, until his first Save.
- An appraisal whose range is incomplete or the wrong way round keeps what was typed ("Not used yet") and the last good range stands.
- The Sales library and the For-sale list keep their Save, though the drawing listed the library as saving itself: a correction there reaches the
  public sales report and the sale texts, so by the rule above it waits for his tap.
- Sections keeps its Save: it also moves the home's photos on every other page.

## Tests
`keep-core`, `keep-pages`, `keep-forms`, `keep-appraisal`, `keep-agreement`, `keep-sales`, `keep-tap`, `keep-return`, `unsaved-warning`. Some older tests end with exit 0 even when
they list errors: read the `errs` list, as `run-all.js` does. Database: `bash onboarding/tests/autosave-build.sh`, then `autosave-rollback.js` (179 checks) and
`autosave-race.js` (15), and with 113 in place `tell-claude-rollback.js` (206) and `data-care-2-rollback.js 097 --applied` (161).

## Practice run (with his "ready")
The output of `node onboarding/tests/autosave-rollback.js` on live. It passes when it says `ROLLBACK 0 of 179 failed`; nothing is kept. It stands on
what is live today (111) and doesn't need 112. Look afterwards: no table `crm_keep_visits`, and the last migration unchanged.

## Going live (with his "put it live")
1. Migration `113_autosave.sql` first: today's page calls none of it. 2. Then main. No edge function changes.
3. Look: `crm_keep_visits` exists with row level security on and no policies, and only the `agent_` ones can be called when signed in.

## Undo
The old page first (a commit with the files as they were), then `113_autosave_undo.sql`, which writes the history line of any visit still open before it
takes its line out of `double_known` and drops 113's functions and its one table. Words still waiting on a device (`localStorage`, `mre-keep:...`) stay there unread by the old page: send them first by
opening Home on each device while the new page is up.

## Left for the next batch
Found by the last review of the batch that took this live. None is built. Line numbers are `app.js` at 2f4e9476.
1. First: on the questions page with no file, choose Auction, set it back to blank, then choose a file. The file's page opens with Auction
   chosen, because 8042 takes a held choice he has since cleared.
2. Let's agree: older words left on the file's own new agreement are replaced by the new ones with nothing said. The questions page shows them.
3. While a chosen file is being drawn, nothing says it is opening, and "Leave without saving" can't be tapped (5445).
4. With 3: the drop at 5446 should depend on `viewTable` having drawn, and `me.picking` should be reset after the wait.
5. "You had typed this here before" on the questions page shows only once.
6. Signing out while a page is reading its own records still draws that page over the sign-in page. It did so before this work too.
7. A campaign or timeline changed on the blank agreement page isn't carried to the file, or named. It wasn't before this work either.
