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
| Home: The property | 2 lines | + (a menu when both apply) |
| Property file: owners; timeline: steps | 1 line each | "+ Add" |
| Agreement: sellers, other agencies, interested buyers | 3 lines | "+ Add" |
| Campaign: other items, key dates | 2 lines | "+ Add" |
| Appraisal: parts, recommendations; presentation: what I heard; questionnaire: said and changed | 4 lines | "+ Add" |

Why two shapes: on a card the + sits with the heading. In a list being filled in, the new blank line lands at the foot, so the button stays there.

## Left as they are

- Links that go somewhere (an address, Open, a name).
- Buttons that are already buttons (Add photo, Add a comparable, Add a question).
- What clients see: the agreement and offer steps, Questions before we meet, the sales report. Tim to say.
- Red words that aren't "add": Edit the sighting, Set or Change the next step, Change the address (a pen would suit), and Remove, Up and Down on rows (small icons would suit). Tim to say.
