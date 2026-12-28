# One Add button (28 December 2026)

Tim, 11:39am NZDT 28 December 2026: "many menus across Portal are cluttered with text. please audit the site for such instances such as where
red hyperlinked text is found, and replace with an add button. if needed, create a dropdown for multiple options off the add button."

Page only: no migration, no function. One shared piece, `src/add-core.js` (`ADDER`): `head` puts a + at the top right of a card's heading, `pill`
is "+ Add" at the foot of a list being filled in. It only opens the fold or presses the button the page already has, so every id, form and save
is as it was. What it opens carries `add-src` and is out of sight until open. Tests: `tests/add-button.test.js`; `tests/add-kit.js` taps a + in others.

## Changed: 26 red (or chip) Add lines

| Page | Was | Now |
|---|---|---|
| Person: Properties, Goals | 1 line each | + |
| Person: Contact | 4 lines | + with a menu |
| Person: Notes | 2 lines | + with a menu |
| Person: Tags | a chip and a line | + with a menu |
| Person: People around them | 1 line | "+ Add" (the card is a fold, whose own + opens it) |
| Lead, goal: People, The sighting | 2 lines | + (a menu when both apply) |
| Goal with no address | 1 line | gone: "Find the address" above it already opens the same box |
| Home: The property | 2 lines | + (a menu when both apply) |
| Property file: owners; timeline: steps | 1 line each | "+ Add" |
| Agreement: sellers, other agencies, interested buyers | 3 lines | "+ Add" |
| Campaign: other items, key dates | 2 lines | "+ Add" |
| Appraisal: parts, recommendations; presentation: what I heard; questionnaire: said and changed | 4 lines | "+ Add" |

Why two shapes: on a card the + sits with the heading. In a list being filled in, the new blank line lands at the foot, so the button stays there.

## Then: red Edit, Change, Remove, Up and Down words, on Tim's own pages only

The project conversation's call, 28 December 2026 (a small choice, for Tim to see in the batch summary). `ADDER.pen` puts a pen at the top right,
beside the +; `ADDER.icon` is a pen, bin or arrow on a row. Every icon keeps its word for a screen reader, has a tooltip, and is 44 px to tap.

| Icon | Where |
|---|---|
| Pen | The next step (a + while there is none), the sighting, a person's part in a goal, a home's address, a timeline step, a likely buyer, "Edit these chips" on every chip list; the property file's facts ("Edit" with a pen) |
| Bin | A home owned or of interest, someone around a person, a way to reach them, a public record, a file, a timeline step or template, a likely buyer, a priorities question, a comparable, a header picture, a further term |
| Arrows | Further terms, and in the appraisal set-up: recommendations, sections, key documents, questions |

**A bin is only for what asks first or can be put back**, exactly as it did: "Tap again to remove" shows in words, or a question box, or Undo.

## Left as they are

- Links that go somewhere (an address, Open, a name).
- Buttons that are already buttons (Add photo, Add a comparable, Add a question).
- What clients see: the agreement and offer steps, Questions before we meet, the sales report. They use a page once, so words are clearer.
- Where one tap takes something away with no question and no Undo, the word Remove stays, so a slip on a small icon can't lose it: a person, buyer or
  agency being typed into an agreement, an owner, an appraisal part, recommendation or key document, a line heard, a template step, a sale note,
  a suburb group, a photo taken off, a space, a room.
- "Change street" (beside "They own it", so a pen there would look like it changes that), "Take them off this goal", and the sale advert's fold.
