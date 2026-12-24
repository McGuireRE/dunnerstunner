# Pipeline views (technical notes)

Technical notes only. The one plan is Tim's central build plan (CLAUDE.md). Thread "Pipeline views 25Dec".

Go-ahead: Tim, 7:45am NZDT 25 Dec 2026 (voice): "Can you coordinate running all the other tasks at the same time? And then have
them built, and then from there it's just a matter of updating the database sequentially." Both storyboards were approved before it:
Leads cards (22 Dec 7:24am "Yes to all. Storyboard nailed it ..."; 10:09am "9 yes 10 yes 11 yes 12 yes 13 ok 14 ok") and the pipeline
map (17 Dec 1:27pm "that's all yes"; 1:37pm card "One-off import, then feed"; 19 Dec 12:45pm "1. yes 2. yes 3. yes 4. yes").
A build only. The practice run needs his "ready", going live his "put it live".

Storyboards (project files, read their HTML): `/mnt/project-files/leads-cards/storyboard.html`, `/mnt/project-files/pipeline-map/storyboard.html`.

Three parts, in order, on one branch: **A1** tiles, search, filters, sources, signs, tags, interest, People tiles. **A2** map (Property
and People views), suburbs, What's nearby, appraisals and coming listings beside leads, LockedOn import and feed. **B** the Gantt for one
home and all homes, with touch points and ties, from the shared timeline (073, `window.TLC`); it never keeps its own dates.

Other threads change this repository at the same time. Keep edits inside the Leads and People screens and the person page. Migration
numbers are provisional until go-live.

## Part A1

### Rules that hold
- 8 Dec: one tile per person with all their goals; the main goal's picture and "+1 more". A goal with no person is its own tile. A goal
  shared by several people shows once, under the person to connect with first.
- Source is separate from Selling / Buying. The Buying and Sales report chips stay (9 or more buyer leads remain).
- Only Tim sees any of it. Nothing here sends anything. No vendor-callable function may return any of it.
- Every change to a person is logged in `crm_contact_changes`, with Undo (072's rule).
- The free note `came_from` stays beside the source. Sales report leads are still recognised by `came_from`.

### Database: `080_leads_cards.sql` (additive; NOT applied)
Read each live function body first (`pg_get_functiondef`, read only) and replace from it, changing only what is needed.
1. One source list, keys and labels: spotted "Spotted it", letter "Golden Letters", door_knocking "Door knocking", event "Event",
   community_group "Community group", referral "Referral", relationship "Relationship", online "Online", sales_report "Sales report",
   phone "Phoned in", open_home "Open home", other "Other". `crm_contacts.how_met`'s check widens to it (`letter` keeps its key and
   takes the label Golden Letters: no row uses it on live; the migration refuses to run if any does). One immutable SQL function holds
   the keys and both checks use it.
2. `leads.source text` (null or in the list), `leads.signs text[] not null default '{}'` (each of: vacant "Looks vacant", skip "Skip out
   the front", tidy "Tidy-ups", garden "Garden or landscaping", building "Building works", scaffolding "Scaffolding", painting "Painting
   and touch-ups", other "Other"; no repeats). `agent_lead_create` and `agent_lead_save` take both. A person `agent_lead_create` or
   `agent_lead_person` newly makes gets `how_met` from the lead's source when theirs is empty; an existing person's is never changed.
3. `agent_lead_sources(p jsonb)`: an array of {id, source}, all or nothing, sets only leads whose source is still null. For the tick list
   of suggested sources for existing notes. The suggestion is worked out in the page; nothing is saved without Tim's tap.
4. The sales report's own lead maker sets source 'sales_report' if that can be done with a one-line change to the live body; otherwise
   agent_leads reads such a lead as sales_report while its source is null. Say which you chose. Another thread is changing 079's
   functions (`report_public_*`): prefer the second.
5. Tags on `crm_tags` and `crm_contact_tags` (both empty): a unique index on the folded name (lower, trimmed, single spaces), names 1 to 40
   characters. `agent_tags()` lists them with how many people; `agent_person_tag(p_contact, p_name, p_on)` finds or makes the tag by its
   folded name, adds or removes it, logs it. Contact chips (another thread) will save "who they are" through this same function.
6. Interested in: `crm_property_links` with roles enquirer (Enquired), open_home_attendee (Open home) and a new role `viewing` (Private
   viewing), the date in `started_on`. `agent_person_interest(p_contact, p)`: add {how, on, property_id | address | for_sale_id} or
   remove {id}. The same how on the same home again keeps the later date. An address or a home for sale finds or makes the place exactly
   as `agent_contact_owns` does, so there is one record per property. Check every reader of `crm_property_links` (owners, person page,
   archive, removals, timeline triggers): interest must never read as owning, start a timeline, or list a home as a lead or a file.
7. `crm_contacts.card_doc_id` and `agent_person_card(p_contact, p_doc)`: as `agent_lead_card`, for a photo filed with that person.
8. `agent_leads()` also returns source, signs, last touch, open task count and overdue count, the people's tags and interests, and a
   lower-case `find` text (names, place, address, came_from, notes, said, told_by, phones with spaces removed, emails).
   `agent_people_cards()`: everyone not archived and not only on removed files, leads included: name, relationship, how_met, date added,
   homes, tags, interests, picked picture, their lead's picture, find. `agent_people()` stays as it is.
9. `crm_contact_changes.what` gains tag_add, tag_remove, interest_add, interest_remove, picture; `agent_person_change_undo` undoes each.
New functions: security definer, `search_path = public`, `is_agent()` first, revoked from public and anon. Lock order: see
`onboarding/tests/sales-report-race.js` and use one lead, then its people. Every UPDATE and DELETE has a WHERE.

### Pages
- Leads: search box, Filter button (a dot when changed), source row (All, then each source with a count, only sources in use plus the
  one chosen), Selling / Buying / Sales report chips, Tiles | List switch (Tiles default; List is today's rows). Search, source, chips and
  filters combine, with "2 of 9 match" and Clear all. Filter panel as storyboard screen 3: Open / Closed / All (replaces the bottom fold;
  "Now a property file" keeps its button), starts from (person, property, description), tipped off by, still to find (owner, address,
  photo), date added (with pick dates), tags, interested in, suburb, and Arrange by (next step due, most tasks outstanding, longest since
  last in touch, date added newest or oldest, suburb, date closed). The tile's small line shows what it is arranged by. The choices stay
  on that phone (localStorage, read inside try/catch); search text does not.
- Tile: picture first (the existing card picture engine, its camera square when there is none), kind, source, name or place, one line.
  Two across at 390, more on a laptop. No sideways page scroll at 390; the source row scrolls inside itself.
- New lead (screen 4): camera first, start from a person, a property or a description, source chips, sign chips, a line of detail. Offline
  captures (060) carry source, signs and the photo rules already there. Address matching and "It's a different property" unchanged.
- Lead page (screen 5): the kind, source and signs, editable; Find the address; Add the owner.
- A "Suggest sources" card on Leads while any lead has a note and no source: each lead, its note, the suggested source, a tick (off until
  he ticks, with Tick all), Save.
- People: tiles with the same search and filters (Everyone, Leads, Contacts, Clients; how met; tags; interested in; date added; suburb).
  A person on two files is one tile. People on a file with no person record still show. Archived fold stays.
- Person page: Tags (type-ahead from existing tags, then New tag), Interested in (add with how and date, remove), and "Use as their
  picture" on a photo filed with them.

### Tests
A browser test per area against the mock (extend the mock to behave as the database does), a rollback test on the local stand-in in the
style of `contact-profiles-rollback.js`, and a practice block for live (`leads-cards-practice.sql`). Invented people only.
