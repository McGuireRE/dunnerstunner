# Chips: editing the chips, then contact chips (technical notes)

**Now (26 Dec 2026): joined onto Pipeline views part 1 (099, commit db29f62a). The migration is 101; 085 below is its old number.** What changed in the join:
083's `person_carry_no` is the one rule for a no (our `met_carry_no` is gone); 097's `person_join_rest` does what a person has beyond one goal, so
`lead_person_join` is no longer replaced; the meeting's rows are taken inside 099's `person_join_take` (our `met_join_take` is gone), so two joins at
once never say Busy because of each other's half; 099's own `agent_person_tag` and tag card are used (the stand-ins are gone); people with no name are
tiles on People, by where they were met, a number, or how (`met_known`); a meeting that sends itself later says so in one line. Where the notes below
differ from `000_schema_reference.md`, section 101, that section is right.

**State at ec54873e:** three more review rounds, all 213 test files pass, the database test (242 checks) and both race tests pass. Next, once 099 is live: check
its commit and the nine functions on live have not changed (the guard says so), merge main, ask Tim for his "ready", run contact-chips-practice.sql, then his
"put it live". Undo: project files contact-chips/undo/undo-101-contact-chips.sql (pages back first; his saved meetings stay).

Technical notes only. The one plan is Tim's central build plan (CLAUDE.md), In progress, 25 Dec 2026, "Bundle D, chips".
Thread "Contact chips 25Dec". Branch claude/project-thread-q2kucw, cut from main cb072b7.

Go-ahead: Tim, 7:45am NZDT 25 Dec 2026 (voice): "Can you coordinate running all the other tasks at the same time? And then have
them built, and then from there it's just a matter of updating the database sequentially." A build only: the practice run needs his
"ready", going live his "put it live".

Contact chips: storyboard `/mnt/project-files/contact-chips/storyboard.html` (read its HTML), answered 17 Dec 9:14pm "1 yes 2 yes - if
they own a property, one day they will sell 3 yes 4 yes 5 yes 6 yes 7 yes", and 9:16pm: an owner he meets is marked a potential seller
but is not a lead. Changed since the storyboard, by his later answers:
- 21 Dec 5:01pm: "Buyer" makes a person, never a lead.
- 22 Dec 10:09am: the chips save as tags, the same tags as Leads and People.
- 25 Dec 9:36am, "Yes to all": (1) standard chips are hidden, never renamed; his own can be renamed or removed; (2) "Edit these chips"
  sits under every list he can add to: Comparables, the First visit and the contact chips; (3) no "Open home" start button (21 Dec: open
  home check-ins go straight to LockedOn), the "Open home" chip stays. Picture he answered:
  `/mnt/project-files/contact-chips/chip-editing/edit-these-chips.png`.

## Shared with other threads
- "Pipeline views 25Dec" (branch claude/project-thread-odo6ut, its onboarding/PIPELINE-PLAN.md) owns the how_met check, leads.source,
  crm_tags, crm_contact_tags, `agent_person_tag(p_contact uuid, p_name text, p_on boolean)` and `agent_tags()`, and is rebuilding the
  Leads and People screens. It goes live first. Never create or replace any of those here. Its source keys: spotted, letter,
  door_knocking, event, community_group, referral, relationship, online, sales_report, phone, open_home, other.
- Until its migration lands, tests use a small stand-in of that function and the wider how_met check, in a separate test-only file that
  is marked for removal. The mock does the same.
- Keep edits to Leads, People and the person page to the few lines needed, so the two branches merge.

## Database: `101_contact_chips.sql` (number provisional; additive; NOT applied; live is READ ONLY, no rollback blocks on live)
Read each live function body first (`pg_get_functiondef`, read only) before replacing any.
1. `tap_list_extras.hidden boolean not null default false`: a standard chip he has hidden is a row with hidden true. `agent_tap_extra`
   on: also sets hidden false. New `agent_tap_hide(p_list, p_item, p_on)`. New `agent_tap_rename(p_list, p_from, p_to)`: only a live row
   that is his own (not hidden); the old name is set aside, the new one added (or brought back), in one step. Nothing is deleted.
2. `crm_communications`: the channel check gains `event`; new `client_key text` (same format as leads.client_key, unique where not
   null); new `met jsonb` (the chips exactly as tapped at that meeting: how, who, sit, run name, street, place) and
   `met_tidied_at timestamptz`. Find every reader of channel and every label list, in SQL and in the page.
3. `person_links.source` check gains `met` (source_id = the touch's id), so a possible match waits as today's "Same person?" question.
   Check every reader of person_links, and `agent_person_link_resolve`, for a source it does not know; the question must show on Home
   and on the person, and both answers must work.
4. `agent_met_save(p jsonb)`: one meeting, one transaction, safe to send twice with the same client_key (two at once too: same lock
   pattern as 060). Input: client_key, at, how (chip text), who (one), sit (many), run {kind, name}, address or place, property_id,
   different, owns, name, phone, note.
   - At least one of name, phone, address, place or note, plus a "who".
   - Might sell: a lead through `agent_lead_create` (its address matching and its refusals unchanged, so the phone's kept captures ask
     "Same place?" as today), with a person always made even with no name (as a number-only person is today), so the chips have
     somewhere to live. The lead's source from the how chip.
   - Buyer, Neighbour, Just met: a person only, found or made through `person_find` and `lead_possible_same`, relationship `contact`
     when new (they are not a lead); an existing person's relationship never changes. Never merges anyone by itself.
   - A phone number goes through `lead_method`, given.
   - An address with a number: "They own it" on makes the owner link the way `agent_contact_owns` does (one record per property) and
     adds the tag "Potential seller"; off makes an `occupier` link. Neither starts a timeline, a lead or a property file. Check readers
     of crm_property_links so an occupier never reads as an owner. A suburb only is kept in `met.place` and shown, never a property.
   - how_met, met_on (New Zealand date) and how_met_note only when the person has none yet, through `agent_contact_save` so it is logged.
     Door knock door_knocking, Open home open_home, Event event, Phone call phone, Portal enquiry online, Someone told me referral,
     Spotted online online, his own chips other; the note carries the chip's words and the run's name where they add something.
   - who and every sit chip saved as tags through `agent_person_tag`.
   - "Happy to get updates": marketing_consent opted_in with source "Said yes in person" (or the how chip), dated, logged. Never over an
     earlier opted_out: say so in the answer instead. Nothing is sent, and nothing goes to LockedOn or ActivePipe.
   - One touch: door_knock, open_home, event, call or other, linked to the person, the lead and the property where there are any.
   - Temperature is Tim's to set: never changed.
5. `agent_met_tidy()`: people saved this way in the last 30 days with no name or no situation chip and not tidied, for Home.
   `agent_met_tidied(p_touch, p_on)`.
Every new function: security definer, search_path public, is_agent() first, revoked from public and anon. Internal helpers revoked from
authenticated too. Every UPDATE has a WHERE (safeupdate). Locking: read onboarding/tests/sales-report-race.js and
contact-profiles-race.js; Tim's own taps lock in opposite orders, so take rows without waiting and retry.

## Pages
- Home and Leads: "Out and about?" with Door knocking, An event, Just one person. Leads: one small link or button beside + New.
- The capture screen (storyboard 2 to 4): run line at the top (name, how many saved, End run), three chip rows with + Add and "Edit
  these chips", street kept so only the house number is typed, "They own it" tick beside the address (off until tapped), first name,
  phone, a word more. Save, next and Save, done. Event asks its name once. A run survives a reload on that phone and ends by itself
  after 12 hours.
- No signal: the same kept-on-this-phone store as quick capture ('mre-capture'), same states, a kept meeting sends with
  `agent_met_save`; old kept captures still send with `agent_lead_create`. The page opens with no signal (offOk).
- Home: "To tidy" under Needs you (storyboard 5): add a name, tap situation chips, Done.
- Person page: how they met and the chips as tags (Pipeline views draws the tags; add only what is missing). No "Send to LockedOn"
  button.
- `property-lists.js`: MET_HOW, MET_WHO, MET_SIT as tap lists met_how, met_who, met_sit. The four "who" chips decide what is saved, so
  they can't be hidden, and his own "who" chip behaves as Just met.
- 390 px with no sideways scroll, 44 px taps, light and dark, NZ English, no em dashes.

## Tests
Browser tests against the mock (the mock's rpc has .then only), a rollback block on the local stand-in, a two-session race test, and a
practice block for live. Invented people and streets only. Test set-up: TZ=Pacific/Auckland.

## As built (25 Dec 2026; not applied, not pushed)
Files: `migrations/101_contact_chips.sql` (its section in `000_schema_reference.md` has the details), `src/app.js` (search "101"),
`src/property-lists.js`, `src/styles.html`, the mock, and the tests named in the schema reference.

Choices the brief left open:
- Addresses in the portal: `leads/met` (the run, or the three starts), `leads/met/door`, `/event`, `/one`.
- Home: the "Out and about?" card sits under Needs you and To tidy; while a run is on, a slim run line sits at the very top instead (Carry on, Just
  one person, End run). Leads: "Out and about" beside + New.
- "Save, done" ends the run and opens Home. "Save" for one person opens their page, or the lead. After "Save, next" the who and where things stand
  chips clear, how you met goes back to the run's own, and what was saved is said at the button and at the top.
- 12 hours count from the start of the run. The run is kept per sign-in on that phone. "Change street" keeps the same run and count.
- The number box opens the number keys; "A/b" beside it gives letters, for 14A or 2/14.
- "They own it" is not shown for Might sell: a lead already lists them as the owner. With only a suburb it still marks a potential seller.
- An address already on record is used by itself, with a line saying so (quick capture asks for a tap); one that only looks the same waits
  for a tap, as quick capture does. A house number left empty keeps the street as where they were met.
- The panel is a sheet over the page. A chip hidden, renamed or removed while it is tapped stays tapped for the person being saved. `mayRename` in
  app.js is the one place that says which chips can be renamed. To give another list the panel: one line in CHIP_SETS, and
  `chipEditLink('<list>')` under its chips. A contact chip is 40 characters at most, because a tag is.
- "Same person?" is on Needs you with both answers, and on both people's pages. "Someone told me" and "Spotted online" are kept as touches but
  don't count as having talked to them.
- To tidy shows three people, then "Show the other N". A person who gets a name or a chip that fills the last gap leaves the list by itself.
- The person's page adds only: a "Same person?" waiting, where they live, and the "Happy to get updates" line. The tags are for Pipeline views to draw.

Since review 1 (24 Dec 2026):
- People and the lead's person picker list someone with no name as "Name not known" with the place, the number, or else how he met them; typing
  any of it finds them. An address on nobody's lead says "Owned by" or "Lives here", with a link. `agent_people` gives the words; keep `ppKnown`
  when Pipeline views' People lands.
- A number that isn't theirs makes a new person even when the record he had holds no number at all. The number decides between two of one name.
- "They went onto the record you already had: <name>." and "They, or someone with their name or number, said no to emails before, so no yes was
  noted." (`metSays`) are said at the button, when a key is sent twice, and on a kept meeting that saves later. That one waits as a card (state
  `said` in quick capture's store) on the run page, on Leads and on Home until Done, and is never sent again.
- A join is refused, in words at the button, when the newer record is on a file, agreement, offer, Questions before we meet, AML file or The Quiet
  List, or either is archived. Quick capture's own questions (about someone never met on a run) behave exactly as before.
- A question on a lead that is hidden because the other person is archived still holds back "Connect with them first" on that lead
  (`agent_lead_people_set` is not touched): bring them back and answer it.

Part 2 (25 Dec 2026):
- The link and panel are under 21 lists: the three contact chips; What lifted this home and What held this home back; a room's Features; Ideal for;
  and the 14 First visit property lists (Property type, Tenure, Cladding, Roofing, Insulation, Flooring, Glazing, Levels, Extra spaces, Standard,
  Featured and To be removed chattels, Outdoor features, Outlook). Each fact's line in CHIP_SETS is made from PLISTS.FACTS. A sent appraisal has none.
- `chipsWith(list, tapped)` draws every chip list: the list on offer, then whatever is tapped and no longer offered, in its old words. Before this,
  a First visit chip taken off his list was not drawn, and was dropped from the home at the next tap. Untapped, it goes: at once on Comparables
  and chattels, at the next redraw elsewhere. A chip renamed on a contact capture follows its new name (nobody is saved yet); on a home or a visit
  the old words stay tapped beside the new chip, untapped.
- Property type goes by `property_type` in `tap_list_extras` (`PLISTS.listOf`): the table takes small letters only, so `pType` was always refused
  and his own property types never joined the list. The profile key stays `pType`.
- What depends on a list, each checked: the hints under a building or hazard reason (`APPR.heldKind`) and the drafting read the comparable's saved
  chips; Extra spaces, the counts and "Extra spaces:" at the top come from the rooms; "On the agency agreement" reads the three saved chattels
  lists. No list with this panel opens another field: the garage's cars and the bedroom call hang on the sort of room, which has no "Add your own".
- Lists hide separately: a chattel hidden on Standard is still offered under To be removed.
- The panel: Done and "+ Add a chip" stay at its foot. A message whose chip is off the screen is also said above Done, so the list never jumps.
  With no signal it says changes need signal. Comparables' "Add your own" is now the "+ Add" chip of the picture he answered.
- Item 6 is read as: whoever owns a home is not also listed as living there. `met_lives_end` ends the link (kept, dated) when a meeting, a Might
  sell or a join makes them the owner; `agent_met_about` leaves the home out too, for one he marks owned on their page.

Since review 2 (25 December 2026):
- "Same person" never leaves a home with no owner. A home the newer record owns now is owned by the kept one too, even where that link had ended
  (Tim marked it no longer owned, or its lead went to someone else); it is kept as a change, with Undo. A lead's old link becomes one of his own.
  Only a home a property file ended stays ended: then "Potential seller" stays off when only meetings about that home gave it, and the answer says so
  ("A property file says they no longer own ..., so that stays"). The same rule and words when a meeting goes straight onto such a record.
- A question from any file ("same email, different name") about someone also met joins all of them, meetings and chips too, or is refused with why
  ("The newer record is also on ...") and stays. With no meeting it is answered exactly as before.
- A no to emails at an address, or do not contact, that comes across beside a yes turns the kept record's "Emails from you" to No, dated the day of
  that no, and he is told. A no to a number only is kept on the number, and a yes to emails stands.
- `agent_people` names someone with no name only by a home they own or live in.
- A kept capture whose record was busy says "The record was busy, so it tries again by itself shortly" while there is signal (`c.busy` in the store,
  `capBusy`). A deadlock or a wait that ran out is the same as "Busy, try again". At the button those two keep the meeting on the phone and send it
  again by themselves; "Busy, try again" there still says itself, with every word kept in the boxes.
- Not changed: a Might sell saved straight onto a record whose owner link Tim had ended leaves that link ended, as quick capture does.

Since review 3 (25 December 2026):
- An owner link that had ended opens again, by "Same person" or by a meeting, only when they were said to own the home AFTER it ended. The exact time
  he ended it is in their history (`crm_contact_changes`); a lead's link has no history, so the row's last change is used. A meeting counts at its own
  time, not when the phone sent it. When it can't be told, it stays ended. He is told: "The record you already had says they no longer own ..., so
  that stays", or at the button and on a kept meeting "Their record already says they no longer own ...". This replaces review 2's "never leaves a
  home with no owner" for a home sold since: the new owners are the owners.
- A no to emails comes across when only the record he already had was met too, and he is told on the lead. Nothing else of that join changes.
- A kept capture (a meeting or quick capture) that finds the record busy ten times, or for a quarter of an hour and at least three times, stops and
  needs him, on Home and on Leads, with "Open it" and "Don't keep" (`capStuck`, `c.tries`, `c.busyAt`). It keeps its key, so it is still saved once.
- A home a property file holds is opened with no change in their history, so nothing there to undo. "Potential seller" stays while either record owns
  another home now.
- Known, not changed: (1) a file's question is refused while the newer record is also on that same property's agreement ("is also on an agreement"),
  so it stays asked; with no meeting it is answered as before. (2) A home he REMOVED from their page (not marked as ended) leaves no link to compare, so a
  meeting from before that, joined or sent later, lists it again. (3) A quick capture kept on the phone is dated when it arrived, so as proof of owning
  it counts from then.

To do when Pipeline views is on main: remove `tests/contact-chips-standin.sql` and `metTag` in the mock, chain its migration in, check the six
md5 lines at the top of 085, and move "Out and about" into its new Leads head if the merge drops it.

## Review 1 (25 Dec 2026, of f75b88a): what to fix
1. Anyone saved with no name stays findable: People lists them as "Name not known" with their address, number or how they met. Same in
   the lead picker, and opening an address says whose it is. (Keep the People change small: Pipeline views is rebuilding that screen.)
2. A first name matched to someone already on record is never joined silently when the number typed is not one of theirs: a new person,
   with "Same person?". This is agent_met_save's own rule; person_find and quick capture stay as they are. On any match the screen says
   they went onto the record he already had, by name.
3. "Same person" on a meeting never says joined while two people stay. Their leads go across too, and a no to emails always does; if a
   join can't be finished, nothing changes, the question stays and the screen says why.
4. A question about someone archived is not asked, and a join onto an archived record is refused. A question whose other person was
   archived comes back if they are brought back.
5. "Happy to get updates" is never recorded over a no: marketing_consent opted_out, a way to reach them ticked opted out, status
   do_not_contact, on them, on anyone they may be (every possible match, not only the first), or on anyone with the same number. The
   same rule as report_public_more.
6. Done on To tidy clears every meeting of that person.
7. A meeting kept with no signal that saves later with something to say (a no before, joined to a record) says it once.
8. Tests for each of these, at the database and on the screen, with first names only.

## Part 2: "Edit these chips" on Comparables and the First visit (answered 25 Dec 9:36am)
1. The same panel and link under every list that has "Add your own" today (search fvOwnWire and data-fvown): comp_lifted and comp_held on
   a comparable, and each First visit list.
2. A hidden standard chip is not offered, but one already tapped on a home, a visit or a fact stays shown and tapped there, and can be
   untapped. Homes already marked keep the chips he tapped, a renamed one its old words. Nothing saved is rewritten.
3. What the drafting reads (fn/prefill_shared.ts LIFTED_WORDS, HELD_WORDS, and the building, consent and drainage rule) is unchanged.
4. A chip that something else depends on (a list the page counts from, a chattels list that fills the agreement, a First visit chip that
   shows another field) can still be hidden; what depends on it reads what is saved, never the list on offer. Check each list.
5. With no signal the lists come from the phone's copy, hidden ones included. Say when an edit needs signal.
6. Also fix, from review 1's notes: someone met living at a home, and later "They own it" there, loses the "lives there" link.
