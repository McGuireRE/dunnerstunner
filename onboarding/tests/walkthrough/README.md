# Walk-through rig (practice copy)

Not tests: `run-all.js` does not run these. They open the built portal on the tests' mock database and act as Tim, so a
whole listing can be walked without touching the live site or database.

- `rig.js`: boots the portal at 390 px on `mock.js` with a seed, and gives `go`, `shot`, `db`, `fields` (every field on the
  page with its label and what it already holds) and `text`.
- `walk-first-visit-to-offer.js` and `walk-appraisal-and-start-pages.js`: the typed-twice walk-through of 4 December 2026
  (tidy-up step 8), as an invented 263 Pine Hill Road. Findings are in the central build plan, "Typed-twice walk-through".
- `mockup-removals.js`: draws a proposed look into the real pages and takes pictures for Tim (4 December 2026).

To run: `npm i playwright-core` in a scratch folder outside the repository, copy these there, and run with
`REPO=/path/to/dunnerstunner node walk-first-visit-to-offer.js`. They use the machine's own Chrome at /usr/bin/google-chrome
and write pictures to `./shots`. Use generic names such as "Owner One", never a real client's.
