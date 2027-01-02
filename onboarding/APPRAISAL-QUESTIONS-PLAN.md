# The shorter questions, each one his to change (139)

Tim, 2 January 2027. The clickable drawing is the spec: https://claude.ai/artifact/1VhXJDehpDM7osfazAFeYq. This part wins over what follows it. A set holds `v`: 2 is a shorter one; anything else is an older one and keeps every older rule.

## What it does
- 12 standard questions in place of 24, and 2 kept switched off. Every one can be switched off, moved, reworded, given other choices, made required or skippable, or put back to standard. None is locked.
- Five places: opening the appraisal (before page one, empty to start with), before the price, before the campaign, before the agreement, and the page for sellers still seeing other agents.
- Required at the opening means answered before page one is seen, in the room and on a seller's own link.
- With "who's here" or the signing question off, the button goes straight to the agreement while Tim presents. His fee stays hidden until "Proceed to quote".
- What they said in Questions before we meet or the First visit shows beside the question on one home, with one tap to use it and not ask.

## Rules
- An older set of defaults is read as its shorter form (`ask_up` in the database, `shorter` on the page: the two must agree). It is only stored that way when Tim saves, and the older one is kept inside it as `was`.
- An appraisal with its own older questions keeps them until he taps "Use the shorter list". A sent copy keeps what it was sent with.
- "Who's here today?" can't sit on the page for other agents: it goes to the agreement button.
- "Then skip the next question" skips only the one straight after it in his list. If that one is off, or is who's here or signing, nothing is skipped.
- Page one is held back only when something is asked before it. The database says so (`asks_open` in `vendor_appraisal_read`, yes or no only). After 8 seconds there is always a way on.
- Saving older-style defaults from a page opened before this is refused, and asks for a reload.

## Where things are
- `src/asks-core.js` (`STANDARD2`, `clean2`, `shorter`, `face2`), `src/asks-ui.js`, `migrations/139_shorter_questions.sql` and its undo.
- `tests/asks-short-local.js` checks the page's rules against the database's on made-up sets, and runs the practice run, `tests/short-practice.sql`. Rebuild that after any change to 139, its undo or `short-rollback.sql`: `node tests/short-rollback.js > tests/short-practice.sql`.
- Tests: `asks-short`, `asks-held`, `asks-editor`, and the older `asks-*`, which now start from the older list.

## Going live
After 138. 139 first, then the page. Undo: the old page first, then `139_shorter_questions_undo.sql`, which stops if any appraisal holds a shorter set.

# The questions between an appraisal's pages (128, look 20)

Tim, 31 December 2026. The clickable drawing is the spec: https://claude.ai/artifact/NWEVct66mHDn3pKfUeNNkn. The plan (Current state) says where this stands.

## What it does
- No question or coloured box is in the body of an appraisal. Each question pops up from the button to the next page, and from that page's tab.
- Four places: before the price (which now has a page of its own), before the campaign, before the fee, and a separate page for sellers still seeing other agents.
- Tim prepares his default questions on Questions (Documents, Libraries and settings). One appraisal can have its own: `appraisals/:id/questions`, or step 7 of its set-up.
- For each appraisal: must be answered, can be skipped (the standard), or not asked at all. A question he already knows the answer to is ticked, noted, and never asked.
- Once answered, a question isn't asked again, whoever answered it with him. On a seller's own link their answers are their own.
- "Not today" leaves a button back: "Actually, I'm comfortable listing my property today". It goes to who's here, then the fee.
- "Still one or two to go" opens the separate page, which ends in the fee, or a note that he'll prepare a quote. The quote is on Home until he says it's done, or everyone is there and ready. A change of mind by itself leaves it there.
- A basic appraisal is one page, so its questions go before the price only, and none are asked unless he turns them on.

## Rules
- What Tim knows (`known`), what counts toward his triangle (`counts`, `meets`) and his reasons never leave his side: `ask_face` takes them off.
- No agent's name is ever offered as a choice.
- A sent appraisal keeps the questions it went with (`appraisal_views.asks`), beside the sealed copy and never in it.
- Copies sent at look 19 or earlier draw, ask and save as they always did.
- The fee stays with Tim on a seller's own link: he is told, and nothing opens.

## Where things are
- `src/asks-core.js`: the rules and the standard questions. `src/asks-ui.js`: the popups, the separate page, the quote, and Tim's editor.
- `migrations/128_appraisal_questions.sql` and its undo. The database repeats the rules for itself; `tests/asks-local.js` checks the two against each other.
- Answers go where they always have: `qa_answers`, on a row of `appraisal_priorities` (`gates`, `quote_at`, `quote_done_at` are new).
- An answer is let go only when the database reads it and says no (P0001, 22, 23), and then it is asked again. Anything else (no signal, a sign-in run out, a timeout) is kept on the device and sent from any page once it can, never over a newer one.
- What an owner said alone on their own link is never on the screen while Tim presents (`alone` from `agent_ask_read`): it isn't asked again there, except the two that decide what is asked next, which are asked in the room.
- Before it resends anything it reads again: a different answer saved since stands, and the question is asked again. One that can't go by itself is on his card, with "Clear it". What one owner says is only ever saved under that owner's sign-in.
- Where people are (`gates`) goes by when it was said (`ago`: how long it waited on the device): the last word counts, whoever's row it is on.
- No price page: its questions come before the next page there is.
- Tests: `asks.test.js` (presenting), `asks-room.test.js` (one owner's own, no way stuck, the sealed file), `asks-kept.test.js` (nothing lost), `asks-seller.test.js`, `asks-editor.test.js`, `asks-look-core.test.js` (older looks unchanged), `asks-rollback.js` and `asks-practice.sql` (the practice run).

## Going live
The page first, Tim's devices reloaded and about ten minutes for cached pages, then 127, then 128, then the `notify` function (its email about the fee has new words). Undo: `128_appraisal_questions_undo.sql` before the old page goes back. It stops if a copy has been sent at look 20.
