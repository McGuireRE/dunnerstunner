# Professionals: lawyers, agents and recommended trades (thread "Professionals 28Dec")

Technical note; the central build plan is the authority. Tim's "Yes, as recommended", 12:10pm NZDT 28 Dec 2026, to the project chat's post: a "build it" for
everything except the DwellHub part. NOT a "ready", NOT a "put it live". The drawing (the look to match) is in the project's files, professionals/storyboard.html.
Live is READ ONLY for this job until then. The repository is public: made-up names only, here and in tests.

## Settled
1. A switch at the top of People: People | Professionals. The menu stays at five. Under Professionals: Starred, Lawyers, Trades, Agents.
2. One profile each. A trade is a person record from the start. A register lawyer or agent stays a register row until Tim stars them (lawyers only), adds a photo or
   writes a note; then they get one person record, joined to that row for good. "Same person?" is asked first, by the matching the portal already has. Nothing joins by itself.
3. Lawyers are grouped by speciality, a lawyer with several under each. Starred first in an order he drags, then A to Z. Agents by agency, never starred.
4. Trades to start: builders, architects, painters, roofers, handymen, curtains, designers. He can add and rename.
5. Agents' work details come from their agency's own website, terms read first; a site that says no is skipped. Specialities for lawyers with none are suggested from
   their firm's website, and he ticks each one.
6. DwellHub: agreed as a rule, NOT built here. Nothing in this job sends anything.
7. Nobody he recommends pays him or gives him anything for the work (Tim, 12:34pm NZDT 28 Dec 2026, "1. None"), so there is no referral note. High effort is approved for this
   database part and later jobs like it (same message, "2. Yes, high").

## Reuse
crm_contacts and its methods, notes, changes and Undo (072); profile pictures (106); the tiles, `lt-grid`, `picHTML` and `tileKeep`; `DRAGORD`; the one Add button
(`ADDER`, PR 58); `directory_corrections` for a lawyer's areas, which a register refresh already leaves alone; `directory_fold`; the doubles check.

## Records (migration 115, a holding number: 112 to 114 are other jobs'; it goes on after 112)
The migration's header says what each table and function does. In short: `professionals` (one row a person, exactly one of lawyer, agent or trade; the table refuses
a star on an agent), `licensee_details` (an agent's work phone and email, the page, the day and the office then), `lawyer_area_ideas` (specialities waiting for his tick), and
`professional_sites` (whose terms have been read: a site that isn't there with a yes is refused). One line each goes into `person_join_carry`, `double_known` and `double_plan`.
- What the register or website says now always beats the copy put on the person; what he typed or was given beats both; an opt-out, "do not contact" or a death beats everything.
- Someone he archived is never brought back or made twice without asking: the page offers "Bring them back" (`agent_person_restore`), then tries again.
- Every save gives back `before`; Undo is `agent_professional_save(contact, { undo: before })`.
- Tests, on the local copy from `tests/tell-claude-build.sh`: `professionals-rollback.js` (the practice run too, with his "ready"), `professionals-race.js`, `professionals-undo.sql`.
- Review 1 (28 Dec 2026): 4 must fix, 6 should fix, 5 minor; all fixed but one kept as documented (after the undo file, a join leaves the star on the archived record).
- Reviews 2 to 5 (28 Dec 2026): no way in for anyone else and nobody mixed up in any of them. What they found was quick taps, late answers and lost answers on a slow signal,
  and one slow search; all fixed, each with a test (`professionals-signal.test.js`, and the call count in the rollback test). The database part was passed clean at c40f9df;
  what changed after that is the page (`pros-ui.js`), the tests and comments.

## Page
- `pros-core.js` holds the rules: `PROS` (headings, order, search, the Starred side, who also shows on People, the order after a drag). Test: `pros-core.test.js`.
- People leaves out someone who is only a professional; one with a goal, a home or a next step shows on both sides and opens the same profile.
- The profile gains a professional's card (speciality or trade, star, why), on the one person page. The old /directory address opens the Lawyers or Agents side, and correcting
  a register value stays possible from the profile.
- 167 lawyers and 286 agents: tiles are drawn as they are scrolled to, and pictures loaded the way People loads them.
- Phone first, 390 px, light and dark, 44 px targets, NZ English, no em dashes.

## Agents' details: site terms, read 28 Dec 2026
| Agency's site | What it says | So |
| --- | --- | --- |
| LJ Hooker | Bars harvesting information about others, email addresses included, without consent; automated collection barred; personal, non-commercial use only | Skip |
| Property Brokers | Content for personal, non-commercial use only; no unsolicited commercial messages to its contacts | Skip |
| Bayleys | Its regional terms page says nothing on copying or collecting | Allowed so far as read; check the page its agents are on |
| Ray White | Its legal information page says nothing on copying or collecting | Allowed so far as read; check the page its agents are on |
| PGG Wrightson Real Estate | Bars collecting or copying its contents, by any tool or by hand; one copy for personal, non-commercial use | Skip |
| Harcourts | Any use, distribution or reproduction of its contents needs written permission | Skip |
| One Agency | Its legal information and privacy pages say nothing on copying or collecting | Allowed so far as read |
| Edinburgh Realty | Its terms of trade and privacy pages say nothing on copying or collecting | Allowed so far as read |
| Cutlers | No terms page; its privacy page says nothing on it. It hides its email addresses from automatic reading | Phone numbers only |
| Nidd Realty | No terms or privacy page linked | Allowed so far as read |
| The rest (51 agents, two of them McGuire's own, at 20 or so small agencies) | Not read yet | Nothing collected until read |

That is 70 agents whose agency says no, 165 where nothing says no, and 51 to read when the details are gathered. For the 121, he can type a number on their page himself.

Never Trade Me (its terms bar taking data, by hand too) or the REA register (Real Estate Agents Act 2008, sections 64, 69 and 70). Details already read never enter the
repository, a test or a log. Nothing is loaded into live before his go-live.

## The pages, as built
`src/pros-core.js` holds the rules and `src/pros-ui.js` the pages. People | Professionals is a switch at the top of both pages; under it Starred, Lawyers, Trades, Agents
(`people/professionals`, `/lawyers`, `/trades`, `/agents`). A register entry with no profile has a page of its own, `people/professionals/lawyer/<id>` or `/agent/<id>`; it
moves to `people/<id>` at the first star, note or photo. Agents have no star. The register's own list (`directory`) stays, for correcting a value, opened from a profile.
The search bar (114): 115 puts five small pieces into `search_rows` and `agent_search`, so a professional is one result, found by what they do, their firm or agency, the
register's phone or why he recommends them. A register row in the results opens on its page here.

## Categories (Tim, 9:15pm 28 December 2026: "I would like to be able to add more caregories of tradespeople and property professionals too")
The + on Trades drops a menu: someone, or a category. Categories is a sheet of chips in three kinds: his own words, Property professionals and Trades (`PROS.MORE`, 40
ready-made). A tap puts one on his list or takes it off; one with people under it stays. Those on the list with no one yet sit at the foot of Trades, and a tap there opens the
form with that one ticked. Kept in `tap_list_extras`, list `trades`, by `agent_tap_extra` and `agent_tap_hide` (031 and 101), which 115 already reads: no database change.

## Slow signal: how the page behaves
Chips (trades, specialities) save as one run for each person's list, kept outside the drawing: every tap shows at once, saves go one after another, and Undo covers the run and
only that. An answer that never comes is given up on after 15 seconds and said. A save that lands or fails once he is on another page says whose it was, and never redraws
somebody else's page.

## Practice run and go-live (only after Tim's "ready", then his "put it live" for a batch that lists this)
Before it: 112 and 114 are live. 115 stops by itself if not.
1. Practice: `node onboarding/tests/professionals-rollback.js` builds the block. Run it six times with `set local statement_timeout = '20s'; set local rb.part = '1/6';` (to
   `'6/6'`) in the same call before it. Each answers `ROLLBACK 0 of <n> failed`: 94, 78, 52, 54, 45, 38 (221 different checks). Two to four and a half seconds each on a copy of live's size.
   It leaves nothing behind. Read live's triggers on `lawyers`, `licensees`, `crm_contacts` and `crm_contact_methods` first and compare them with the copy.
2. Migration 115, then the page (main). No edge function and no setting changes.
3. Afterwards, as part of the same approval if the batch says so: gather the agents' work phones and emails from the sites the table above allows, reading the small agencies'
   terms first, and suggestions for the lawyers with no speciality; load them with `agent_details_file` and `agent_area_ideas_file`. Nothing counts as a speciality until he ticks it.
Undo: the page back, then `tests/professionals-undo.sql`. The people he added stay in People, and the four tables stay unread. `tests/professionals-undo-check.sh` proves it locally.

## Tests and review
Order: after 112 (`double_plan`) and 114 (search). Local copy: `tests/professionals-build.sh`. Page: `tests/professionals.test.js`, with the invented world in `professionals-kit.js`.
Core test (done); the page against mock.js; the database rules, races and undo on the local stand-in; a practice block for live. Independent review before a batch.
