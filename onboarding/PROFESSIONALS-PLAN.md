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

## Records (one migration, 115 as a holding number: 112 to 114 are other jobs')
- `professionals`: contact_id (one row per person), kind (lawyer, agent, trade), lawyer_id or licensee_id (each at most once), trades, starred_at, position, why (his one
  line). RLS on: the agent reads, nobody writes directly. Checks: an agent is never starred; a trade has no register row.
- An agent's work phone and email: a small table beside `licensees`, with the address of the page they were read from, the day, and the agency they were at then. If the
  agent has since moved agency, the details are shown as from the old one, never as current. His own correction always wins.
- Suggested specialities wait in a table of their own until he ticks or turns down each. A tick saves through `agent_directory_correct`; one turned down never comes back.
- The people-doubles join must carry a professional's row: two rows on one join keep the star and every trade. Tell Data care's check about each new table.
- Functions: one reader for the page; star, order, trades and why; "make their profile" (idempotent, two taps make one person); file agents' details; file, tick and turn
  down suggestions. All `security definer`, `search_path = public`, `is_agent()` first, nothing to anon. Take locks as portal-db-locking says.
- A register refresh never changes a star, photo, note or speciality. A starred lawyer who changes firm or leaves the register gives one Needs you line.
- Search everything (114) reads the directory: once it is settled, a professional and their register row must be ONE result there.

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
| All others | Not read yet: a search did not lead to their own sites | Nothing collected until read |

Never Trade Me (its terms bar taking data, by hand too) or the REA register (Real Estate Agents Act 2008, sections 64, 69 and 70). Details already read never enter the
repository, a test or a log. Nothing is loaded into live before his go-live.

## Tests and review
Core test (done); the page against mock.js; the database rules, races and undo on the local stand-in; a practice block for live. Independent review before a batch.
