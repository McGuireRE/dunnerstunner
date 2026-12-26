# Prospecting section (build order 4, second half; 25 December 2026)

Technical note. The central build plan is the authority (Request queue row "Prospecting section: Outreach, with Leads as a tab").
Approved by Tim: order of events 10 Dec 2026; look, 25 Dec 2026, 8:34am NZDT, by tapping "Build it, all as recommended" on the card "Build the
Prospecting section as drawn, with all six answers as recommended?". A build only: the practice run needs his "ready", going live his
"put it live". Drawing: https://claude.ai/artifact/Mdie1VDW58wdYKHtkyh9xh. Eight phone screens; follow their order, words and controls.

His six answers: (1) it opens on the tab last used, starting with Leads; (2) the Golden Letter Tracker comes across once at go-live, and the
Sheet is then a read-only copy; (3) batches are still made and printed through Claude and file themselves here; (4) letters and flyer drops
first, door knocking and calling later, reading the Contact chips job's runs and keeping no second record; (5) "Do not contact" holds for
that person in every later batch, at any address; (6) one address keeps its whole letter history, with a warning under six months.

## Hard limits
- Public repository: invented names, streets and numbers only, anywhere. The real tracker is loaded at go-live, never through here.
- Live is READ ONLY. The migration is a file, not applied; its number is provisional and used nowhere but its header and file name.
- Additive. If an existing function truly must change, start from its live body, change the least, and say so.
- Nothing here emails, texts, or sends anything to LockedOn. Only Tim sees any of it; no vendor or anon function may return any of it.
- An outreach row makes no property, person, lead or timeline until Tim progresses it (Tim, 16 and 20 Dec).

## Records (one migration; no copy of anything held elsewhere)
- `outreach_batches`: name, kind (`letter`, `flyer`), suburb, printed_on, finished_at, batch key (unique, so filing again finds it), who and when.
- `outreach_rows`: batch, walk order, address as given, suburb, street, house number for sorting, side of street, a folded address key made with
  the portal's own address matching (lead_addr, appraisal_addr_same and what they use; never a second set of rules), names as on the title,
  the tracker's note; `send` (`send`, `check`, `left_out`) with why (agent's home, trustee, do not contact, written to lately, Tim's word);
  delivered_on, or couldn't deliver with why; came back; what they said last; closed_at; lead_id and contact_id once progressed (property
  through the lead). One row per address per batch.
- `outreach_events`: the history, append only: added, delivered, not delivered, undone, reply (how, said, note, phone, email), appointment set,
  appointment run, listed, sold, made a lead, kept as a contact, closed, reopened. Each has a client_key, unique, so a tap sent twice is one.
- Who on the title a "do not contact" is for unless Tim says otherwise (`askers` in every answer): the ordinary people. A trustee company, a lawyer named
  with two others or an agent is on other families' titles too, so counts only when nobody else is named, or when he ticks it. `outreach_rows.aside` keeps who
  was set aside on filing and why, and "Who asked?" says so in a line. Once he has chosen "Keep all names" on a letter, its lawyer is ticked like the others.
- `outreach_stops`: do not contact: names as given, folded names, address, contact_id when known, why, when, lifted_at, unmarked_at. Never deleted.
RLS on all: is_agent() reads, nobody writes directly. Functions security definer, search_path public, is_agent() first, revoked from public, anon.

## Functions
- `agent_outreach_file(p_batch jsonb)`: format `mre.outreach/1`: batch key, name, kind, suburb, printed_on, rows (walk, address, side, names, note)
  and, for the one-off tracker load, each row's history (delivered on, called, replied how and said, appointment set and run, listed, sold, note,
  phone, email). Sent twice, it changes nothing the second time and never undoes Tim's ticks. All or nothing. Skips are named and why.
  Screening on filing, for `send`:
  - A licensee on the Agents table (through `directory_licensees_read()`, own = false) whose name fits an owner: `check`, suggested Leave out.
    Never worded as a rival. McGuire Real Estate's own people are not flagged.
  - A lawyer (`directory_lawyers_read()`) named with two or more others on one title: `check`, suggested Leave the lawyer off the letter (kept as
    names_on_letter). Alone, or with one other: an owner like anyone else, no flag.
  - Do not contact: same name at the same address is `left_out`; the same name anywhere else is `left_out` too, with "Different person" to put it back.
    Another name, or none, at the address that asked is `check`, whatever way the suburb is typed; so is an initial and the same surname
    anywhere. It holds on every matching row whatever its state, the row that asked included, so undoing a tick or opening one again never
    brings a letter back. "Different person" answers for the one stop it names. A name of one word is told back in the filing's answer.
    A shared "van" or "de la" alone is no match (Peter and Maria Van Dyke).
  Names spaced another way are the same name ("Mary Ann Van Dyke", "Maryann Vandyke"; "Te Whata", "Tewhata"). Words two companies or trusts share say
    nothing. Nicknames aren't caught.
  - A letter to the same address still to go in another batch: `check`.
  - Written to in the last six months at that address (any batch, delivered): `check`, suggested Leave out.
  - History rows (already delivered) are never flagged or changed by screening.
  Name fitting: reuse `directory_name_fits`; split "A and B" names carefully; a surname alone never flags.
- `agent_outreach(p_q, p_opts)`: batches with counts (to walk, delivered, replies, to check) and what needs a next step; with a search, matching rows
  across all batches by suburb, street, name, any words in any order, macrons ignored. The page puts matching leads beside them from the
  leads list it already reads.
- Still to walk (and to print): ticked to send, not delivered or tried, not closed, and no reply yet.
- A history row with `not_sent: true` never went, or nobody knows that it did: closed, in no count, and no reason to hold a later letter.
- `agent_outreach_batch(p_id)`: the batch in walking order, with each row's state. Fast at 100 rows a batch and 5,000 rows in all.
- `agent_outreach_row(p_id)`: one address: this row, every earlier letter to that address, its events, and matches already in the portal
  (property, person, lead) offered, never joined by themselves.
- `agent_outreach_mark(p jsonb)`: ticks: a list of {row, what, on, client_key} for delivered, undo, couldn't deliver, came back; and "mark the rest".
  Safe to send again and out of order: the newest tap for a row wins by when it was tapped, not when it arrived.
  "The rest" marks the letters his page showed by the same rule as single ticks, and names each one it didn't mark and why (`skipped`).
- `agent_outreach_reply(p jsonb)`: how, said, note, phone, email, appointment. "Do not contact" also adds the stop and closes the row.
- `agent_outreach_decide(p_row, p jsonb)`: leave out, send anyway, leave the lawyer off, keep all names, different person.
- `agent_outreach_next(p_row, p jsonb)`: `lead`, `contact` or `close`. Lead: through `agent_lead_create` (its matching, its refusals, its client_key), with
  came_from "Golden Letter" (or "Flyer drop") and the batch's name, `source` `letter` in the input (Pipeline views part A1 reads it; today it is
  ignored), what they said in `said`. Contact: through the portal's own person making and matching. Both record the id on the row; twice does nothing.
  With a person or a lead that is there already, "Who got in touch?" is still asked, and a number or email from the reply is added to that one's record (someone on
  the lead, the other owner made for it included), or to the record used when the title names just one ordinary person. Never twice, nothing overwritten, and
  not if somebody else on the title has it. Otherwise it stays on the letter, where it shows. A lead that was there already may be with a tenant or an
  earlier owner: its contact gets the number only when the name could be the owner's. With two or more owners and a number or email given, "Who got in
  touch?" starts with nobody ticked; left like that, the number stays on the letter, and a line says so.
- `agent_outreach_stop(p jsonb)` / lifting it. A person's page shows "Do not contact, asked 3 Nov" when their record has one (contact_id only).
- `agent_outreach_sweep()`: people marked "do not contact" or as having died in People. The first holds their letters back as a request does, with the words "Marked do
  not contact in People". The second only puts them "to check", and never reads as a request. Run before the list is read (the page waits four seconds at most) and by every filing; once
  for each time they are marked, so a lift stays. A death taken off in People comes off the letters too; a "do not contact" stays until Tim lifts it. A changed name is covered.
- `agent_outreach_results(p_kind)`: each batch and all: letters, delivered, replies, leads, appointments set and run, listed, sold, replies per 100 delivered.
Locks: read memory of the repo's lock order in 061 to 072 and `onboarding/tests/*race*`: one order everywhere; Tim's phone and laptop at once is normal.

## Pages
- The menu's Leads becomes Prospecting (phone footer and laptop header), route `/prospecting`, tabs Outreach and Leads (existing pill tabs or
  segmented control, whichever the portal has). `/leads` and every `/leads/...` address keep working and light the same menu item. The Leads
  page itself is NOT changed: it is shown under its tab by calling its own view. Another job is rewriting that page now, so touch it nowhere.
- First opening shows Leads; after that the tab last used on that device.
- Screens 1 to 4 and 6 to 8 of the drawing. One search box covers both tabs. "Someone replied" is one tap from Prospecting, and from Home's quick
  actions if there is a natural place.
- Walking (screen 2) works with no signal: ticks are kept on the phone and sent later, on the pattern of quick capture (capKeep, capSend, one round at a
  time, belongs to the sign-in, "waiting for signal" shown), and the open batch's list is still there after a reload with no signal. Big targets,
  one hand. A tick can be taken off.
  A stop made on another device reaches the phone when the portal opens or the signal returns, on any page, if any batch is kept on it: the list is read, every
  kept batch not about to be read again goes, and the rest (the first five to walk, and any other he has opened) are read afresh. Ticks not sent yet stay.
  The same when the portal, left open, is brought back to the front, at most about once a minute. What hasn't changed isn't drawn again, so a press or an
  open "Why?" isn't lost.
  Once a "do not contact" is saved or lifted, or he says "Different person", every batch kept on the phone is dropped and read again. A tick that didn't go
  as he tapped it is said on the batch until he taps OK: refused, left by "the rest", or delivered to someone who has asked since.
- Wide: the batch list left and the open batch right, on the portal's own wide pattern.
- Untrusted text escaped everywhere. NZ English, no em dashes, light and dark, no sideways scroll at 390.

## Tests
Database: rollback block, race test, live practice block in two files, run one after the other (each ends by raising, leaves nothing, well inside 20 seconds), as the newest jobs do. Page: a browser
test for every screen with the mock behaving as the database does, no signal included; existing menu, route, Home and leads tests updated only
where the menu's name changes. Pictures at 390 and 1280, light and dark.

## Run note
`onboarding/PROSPECTING-RUN.md`: how a new batch is filed from the prospect-area-search skill, and the one-off tracker load, through Tim's signed-in
portal tab as in SALES-UPDATE-RUN.md. The skill and the Sheet are changed only once this is live.

## The join with Pipeline views and Contact chips (found 25 December 2026; built and tested on the local stand-in, not live)

- [x] Joining doubles (097) refused while a record was named in a table it didn't know. `103_outreach.sql` goes on after 099 and then 101 (Contact chips), and adds `outreach_rows.contact_id`,
  `outreach_stops.contact_id` (person) and `outreach_rows.lead_id` (goal) to `double_known` as "moves"; the joins move them and the page says so first.
- [x] "Same person" (083, 099): the same, for every kind of question. A "do not contact" is never lost, whichever record is kept, and then holds for both names,
  unless Tim lifted it for one of them, or it was the other owner of a couple who asked. The question says so before the tap, and the letters kept on the phone are read again after it.
  The rules, the locks and how to undo it are in `migrations/000_schema_reference.md`, "Outreach", JOINS.
- [x] The eight functions replaced are checked first: if one has changed since, 103 stops and nothing is changed. Before go-live, run it again on a copy.
- [x] Found on the way: "Make a lead" from a flyer drop was refused once 099 is on (its source list has no flyer). It now saves as Other, and still says "Flyer drop".
- [x] An independent review of this, the fourth review's fixes (58602f4) and the join: nine findings, all dealt with (tests/outreach-rollback.sql, outreach-race.js,
  outreach-parity.js, prospecting-joins.test.js).
- [x] A sixth review of those fixes: thirteen findings, all dealt with. A request reaches the person's own record however the title writes them (changed since: only when
  the name is plainly theirs, and otherwise Tim is asked on the letter's page); asked or marked again after a lift
  holds again, under every name; a death taken off comes off; a trust's letter with a death and a lawyer on it can be finished; a slow answer holds no page up.
- [x] Contact chips (101) merged, 26 December 2026. 101 replaces `person_join_take` and `agent_person_link_resolve` too, so 103's text of the two now starts from 101's, both jobs' lines
  kept, and the guard holds their 101 fingerprints. Its new road to one person, `met_person_join`, ends in `agent_person_link_resolve`, so the letters and every "do not contact" follow there,
  once, with their rows taken in `person_join_take`. The question says so on Home and on the person's page, and the phone's letters are read again after it.
- [ ] Door knocking: not started, as answer 4 has it (letters and flyers first). Prospecting shows nothing of Contact chips' runs and keeps no second record of them. Left: one reader over
  `crm_communications.met` (`run`, `run_kind`, `street`, `place`, `how`, `who`, `sit`; none of 101's answers gives `run_kind` or `street`), and a list of runs under Outreach drawn from it.
- [ ] For Tim to decide, not built: the capture screen has no "do not contact" chip, and says nothing when the person met has a "do not contact" from a letter. "Happy to get updates" is
  kept off by a no on their record in People (`met_no`), not by one that is only in `outreach_stops`. The letters stay held back either way.
- [ ] Archiving somebody marked do not contact in People before any sweep loses the mark: `agent_person_archive` writes over the status. To be fixed before any screen or import can set that status.
- [ ] "Happy to get updates" at the door doesn't look at a letter's "do not contact" (`outreach_stops`).
- [ ] Whose a "do not contact" is: a name that is exactly the person's is still asked about when another owner's shorter name on the title fits them too.
- [ ] Whose a "do not contact" is: the names of records joined into the letter's person aren't looked at, so Tim is asked now and then when he needn't be.
- [ ] Whose a "do not contact" is: a record or a title with only a first name ("Ann") still counts as plainly the same person as a full name that starts with it, on the same letter.
- [ ] Whose a "do not contact" is: when the letter's person has been put away in People, the page doesn't show the question. The letter itself is still held back.
- [ ] Whose a "do not contact" is: until Tim answers "Is this ... in People?" on the letter's page, a letter elsewhere to that record's own name can still be sent. Answer every one
  of them before filing the next batch.
- [ ] Two letters to one address kept as two people: she asks on the first only, and Tim says yes on the second's page. The first letter's person is then no longer asked about. It stays so if she asks again on the first.
- [ ] Before any screen or import sends a typed "do not contact" (names and an address or a person, not a letter), as none does now: one typed for names already held on somebody's record
  should cover that record again, or ask; one in her own name should outlast the link that first put it on; and a bare name with no address shouldn't stamp everybody who holds it.
- [ ] A letter with no person, when two people already hold the same names at that address: asked again there, only the older one's own name is held again.
- [ ] A lift that waited behind a request made at the same moment takes its time from before the wait (`now()`); `clock_timestamp()` would be exact.
- [ ] A check of those fixes, then go-live with Tim's say-so.
