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

### Database: `099_leads_cards.sql` (additive; NOT applied)
Goes on last: 085, 086, 089, 091, 092, 083, 095, 096 and 097 are live; then 082 (photos), 098 (Your campaign), 081_directory, and this. It carries tags, interests, pictures, sources and signs through
both roads to a join: "Same person" (083) and the check for doubles (097).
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

## Part A2: map, suburbs, What's nearby, LockedOn

Tim's go-ahead: his tap, 9:56am NZDT 25 Dec 2026, "Yes, build all three parts". A build only.
Goes live after part A1. Migration `107_pipeline_map.sql`, it goes on after `099_leads_cards.sql`, `101_contact_chips.sql` and `103_outreach.sql`.

### Rules that hold
- Buyer-safe is one switch for the Map, Suburbs and What's nearby. It is on each time he comes to one of them from anywhere else, and after
  the app was in the background, whatever was still being waited for. While it is on, the page shows, and the page's own HTML holds, no name,
  house number, price, note, tag or photo: only the kind, the street, the suburb and rough timing, and a street or suburb only when it is
  known to be one. The search box, source chips, filters and Suggest sources are out of the page. A dot stands in the middle of the home's
  150 m square, so the map does not point at a house. Tiles and List are Tim's own pages and are not Buyer-safe. People view shows no dots while it is on, and says why.
- Leads, appraisals and coming listings sit in one list, map and count (his 17 Dec "that's all yes"). Buyers are counted by suburb and
  are never on the map. A buyer lead's suburbs are read only from what is recorded; nothing is guessed.
- One record per property and per person. Interest never reads as owning. Only Tim sees any of it. Nothing is sent to anyone, and nothing
  is written back to LockedOn. Nothing is shared with DwellHub.
- The portal's own values always win. LockedOn fills a blank; it never changes a filled one.

### Records (rows in the plan's Records map before go-live)
1. `map_points`: one row per address, keyed by the portal's own address key (the function the matching already uses): longitude, latitude,
   where it came from (lookup, finder, by hand), what it matched, found or not found, when. Properties, leads, people and LockedOn records
   all read it, so an address is looked up once. Filled first from the points already in `council_lookups.result.point` (wkid 4326 only).
2. `lockedon_records`: one row per LockedOn id and kind (property, client, inspection): the few fields used (not the whole payload; never a
   commission, sale advice or solicitor), when LockedOn said it, state (new, matched, added, to check, left out), and the property, person
   or lead it belongs to. It makes a repeat harmless and an older message never overwrites a newer one.
3. `lockedon_runs`: one row per import, with what it made and filled, so each can be undone by itself.

### Map points
The property lookup function (`fn/property_lookup_core.ts`) already finds an address with the regional council, then the city council.
Add a point-only mode there; no second geocoder. The page asks for missing points a few at a time while the map is open. A weak or double
answer is not placed: it goes in "Not on the map yet", where Tim picks one or drops a pin.

### Pages
- Leads: a row Tiles | List | Map | Suburbs (Timeline joins it in part B). Search, source, chips and filters apply to all of them. The
  colour key (Lead, Appraisal, Coming to market) hides and shows each kind. Work out each kind from what the portal already holds: an open
  seller lead; a property with an appraisal and no countersigned agreement; a countersigned agreement not yet live. One home shows once,
  at its furthest stage.
- Map: Leaflet, kept in the repository and loaded only when the map opens. Property | People switch. Tap a dot for its card; with
  Buyer-safe off: house number, owner, note, Open and What's nearby. Homes at one spot share a dot with a count.
- Background: LINZ Basemaps. Terms read 25 Dec 2026: attribution always visible and linked; the open key runs out after 90 days, a site
  key does not. The tile address and key are a setting in the database, never in this repository. With none set, or when tiles fail, the
  map still works on a plain background with suburb names, and says so in one line.
- Suburbs: biggest first, a bar of the three kinds, buyers counted under it; a tap opens the map there.
- What's nearby: a button on a lead, an appraisal and a property file: 1 km, a button for 2 km, nearest first.

### LockedOn
- One-off import: a page where Tim adds the file LockedOn exports (CSV; Excel if the portal already reads it). The columns are matched by
  their headings, shown for him to correct. Nobody has seen a real export yet, so no fixed layout is assumed. Then a check list before
  anything is saved: already here, new, to check, left out, with counts. Statuses are LockedOn's own words from the file, each with his
  choice of Lead, Appraisal, Coming to market or Leave out. Nothing is saved until he taps Bring them in. A run can be undone while
  nothing else has been added to what it made.
- Matching: a property by its address key. A person by email or mobile with a name that fits, through the portal's own matching. A name on
  its own, or a number shared by two people, is "to check", never joined. A do-not-contact mark is carried across and never lifted.
  A LockedOn number with a different address is asked about, never trusted.
- A new prospect becomes a seller lead with "LockedOn" in its note and the "Added to LockedOn" date set. A sold, settled or live LockedOn
  listing never makes a lead.
- Feed: edge function `lockedon-feed`, called by Zapier with a secret kept in the database's app secrets. It takes the property status
  change, new client and new inspection messages. Same matching. Doubtful ones wait in "To check", with one line on Home's Needs you.
- Open home visits: only when the person is already in the portal and matched for certain. Saved as Interested in, Open home, with its
  date. Anyone else's visit is dropped, not kept.
- The Zaps are made at go-live, in Tim's own Zapier account, on his "put it live".

### Tests
Browser tests with invented homes and local tiles (no call to LINZ), including a check that Buyer-safe leaves nothing private in the HTML;
function tests for `lockedon-feed` and the point-only mode; a rollback test, race test and practice block as in part A1.

### As built, where it differs or adds
- "At Appraisal" is read from the file's own stage, so a file at Appraisal whose report is not started is on the map too.
- A person LockedOn sends who is not in the portal is not brought in by the feed; only the LockedOn number is kept.
- The import reads CSV only (an Excel file gets a line on saving it as CSV), 100 rows at a time, each part with its own check list. A part that
  takes too long says so in plain words and can be tried again from where it was.
- What's nearby is on the property file (which covers its appraisal), on a seller lead and on the map's cards, not on the report page.
- A Buyer-safe dot sits in the middle of a 150 m square that every home in it shares, so it is up to about 106 m from the home. The working
  is public and gives away only the square. The map stops at zoom 16, and distances on What's nearby are between those spots.
- Known streets and suburbs: those in the address the finder matched, the suburbs in his Sales library and suburb lists, and streets with a
  sale in the library. Anything else says "Street not certain" or "Suburb not known" while Buyer-safe is on.
- Do not contact: anything in such a column but a plain no is a mark, and every column about it is read. The page counts them and says what
  became of each. A mark is carried first, to someone certain; someone unsure waits in To check, where he can tick more than one person (a
  couple), and someone he has archived. A mark for nobody here is held by their LockedOn number, email and phone number, the last two as codes,
  and is on them the day LockedOn sends them again. It outlives every Undo. Someone whose mark still waits, or whom he left out, is marked on
  any other row too, by LockedOn's number, or by the email or phone with a name that fits.
- Somebody of another name who only shares a marked person's email or phone is brought in with emails off, and he is asked if it is them. "Not them" is remembered.
- A mark with only a name has nothing to be held by. While it waits, it becomes a question of its own when its row next says somebody else or is
  deleted. Where his own tap would take it (Leave it out, Seen, Leave the person off, Keep just yours), the page tells him first. Where nobody of that name is here, the check list names them before Bring them in. If they come in
  later in the same file he is asked.
- "Same person" and the doubles page both carry LockedOn's mark, number and rows to the one kept. An import that only filled the one put away can still
  be undone; one that made the person or home joined stays.
- He can take a mark off on the person's own page. When another row in To check says the same of them it is named first, and he takes it off both or taps
  "Leave the mark on". Just what the mark closed opens again; their own no to emails stays. It comes back only when LockedOn says "do not contact" of them again.
- While the mark is on somebody it wins: a yes to emails he records is refused, and the message says how to take the mark off.
- A row in To check says "LockedOn says do not contact" before he taps, beside each person it would mark, and the answer names whoever it marked or closed.
- Every email and phone column in the file is read (Mobile, Home Phone, Work Phone, Phone 2 and the like). The first filled one goes on the person; on a marked
  row all of them count, for finding somebody and for closing. Columns lists which are "Also read for this" and which are "Not used" (an agent's, a lawyer's, a
  tenant's, a fax). A New Zealand number that Excel took the first nought off gets it back, and "+64 (0)21" and "0064" read as the same number.
- One marked row can mark more than one person: everyone it reaches whose name fits. The answer names them. One of another name is asked about.
- A second person's columns ("Vendor 2 Do Not Contact") never count against the first. When the row names the second person their mark goes by their own
  name, email and phone; when it can't say who they are, the check list tells him. A second person with no mark is not brought in.
- Somebody he adds by hand, or an email or phone he adds to somebody, that a mark covers is added with emails off, and one line says so with the way to take it off. Not
  said for people added on a property file, "around them", or from a capture kept on the phone and sent later: they are closed all the same.
- A marked person brought back from the archive is still do not contact, and an email or phone put back by Undo comes back closed.
- A choice in To check says when that person is marked already.
- A home whose marked row names nobody, or has an email or number that can't be read, is listed by its address or name before Bring them in.
- Known, and left as they are: a father and son with one name and one landline (both are marked); a mark with no name or details at all; a yes on a public form,
  turned back by LockedOn's next message; marks with only a name, after an archive.
- The whole rule for these marks is one table, in `migrations/000_schema_reference.md` under 107.
- First visit still gives the email of somebody who said no to marketing emails or is do not contact, and says so beside it ("Said no to marketing
  emails", "Do not contact"): an agreement is not marketing. An address closed any other way stays hidden.
- The map's cards and What's nearby show the home's own tile picture, first in his order; none with Buyer-safe on.
- Whose number a column holds is read from its heading: one that says property is never a person's. For a plain "ID" the columns step asks
  "is this the person's number, or the property's?", starting at "Don't use it". Two spellings of one address are one home, by the same key as the database.
- An import is undone by itself, newest first: an older one waits while a later one still has the same home, person or row in it. It stays when
  something has been added to it, when he has changed what it filled, when it answered a question waiting in To check, or when a
  do-not-contact mark it brought came with only a name. Every import that can come out is listed, the newest five first. An import's own
  record holds no name, email, number or address.
- With Buyer-safe on, only the map's own messages may show over the page. Any other message, a photo and the questions close when it turns on,
  and each leaves nothing behind in the page when it closes.
- Rough timing under Buyer-safe: a month or season that is also a name (April, June, Summer) only counts by itself, after "in", "by", "before",
  "around", "early", "late", "maybe" and the like, or with a year. "April wants to wait" and "maybe april sample" say nothing. "Before June" and
  "Not before June" are said as they are.
- A photo whose link is slow never opens over a page he has gone to since.
- A file saved as UTF-16, or with a quotation mark never closed, is refused with the reason.
- The feed answers 401 to everything until its secret is known good, the database being out of reach included, and stops reading at 8,000 bytes.
- Without 107 the Leads page is exactly part A1's, and What's nearby shows nowhere.

## Part B: timelines

Tim's go-ahead: his tap, 9:56am NZDT 25 Dec 2026, "Yes, build all three parts". A build only. Goes live after part A2.
Tim, 2:20pm to 2:30pm 25 Dec 2026: "I want all paths leading to Rome. There is one profile per person and everything can be accessed
through that person", "The same should apply to properties", "Leads tab is just a filter for people or properties that have the lead tag."
So one home's timeline sits on the property's own page, everything links there, and nothing is added to the separate lead page.

### Rules that hold
- Dates and stages are read from the shared timeline (073, 075) and changed only through its own functions. Nothing here keeps a date.
- Drawn with `window.TLC` (`timeline-core.js`); what it lacks is added there, not copied.
- An estimate looks like an estimate. Negotiate never has a date. A stage with no date is a grey ghost, never a made-up bar.
- Only Tim sees touch points, ties and the all-homes view. No function a seller can call returns any of it. No buyer-safe version.

### One home (storyboard moment 7)
On the property's page, the Gantt that is there now also shows touch points on its lines: open tasks by their due day, calls and visits
already made by their day, and the timeline's own dated steps. Under it, "Tied in with": other homes tied to this one, each opening that
home, with Add and Remove. From a tile, a dot or What's nearby, "Its timeline" opens the property's page at that place.

### Ties
Read from what the portal already knows, and named with the reason: the same person on both homes (owns one, interested in the other); two
people linked in `crm_relationships`; a lead told by the owner of another. Add a tie only for what no record can say ("a neighbour who
said they would sell after them"): one new record, `property_ties` (two properties, his words, when, ended), one row per pair, with a row
in the plan's Records map before go-live. Removing one keeps it as ended, with Undo.

### All homes (storyboard moment 8)
Timeline joins Tiles | List | Map | Suburbs on Leads. One row per home at its furthest stage, its bar through the stages, a line for today, a
diamond for each touch point ahead, and a thin line joining tied homes. The same search, kinds, chips and filters apply. "Likely go-live" is
the start of Campaign, confirmed or estimated, or "no date yet"; it becomes a choice in Arrange by on every view, soonest first and no date
last. On a phone the names stay put and the chart moves sideways inside its own box; the page itself never does. On a laptop it uses the
wide frame (wide layout step 4), with a picked home's timeline beside the list. Weeks | Months | Year. Buyer-safe does not cover this
view, so it is never shown while Buyer-safe is on.

### Database: `108_pipeline_timelines.sql` (goes on after 107)
`property_ties`; one function giving every open home's stages, target, touch points and ties in one call (never one call a home); one for a
home's ties; one to add, remove and undo a tie.

### Tests
Browser tests for both views against the mock, a rollback test, a race test if a lock is taken, and a practice block. Invented homes only.

### As built, where it differs or adds
- "The property's page" is the home's own timeline page, `properties/<id>/timeline`, where the Gantt already was. `.../timeline/chart` opens it at the
  chart. The code is `pipeline-time.js`; the drawing's additions (marks, one-row bars, the axis, go-live) are in `timeline-core.js`.
- One person owning both homes is a tie too. Two linked people count only when each owns one of the homes.
- A home whose file is at Settled is no longer its seller's, so it ties to nothing through them. Sold but not settled still is. His own ties stay, and
  so do the seller's own calls, visits and tasks on that home's page: only the ties go.
- Whose touch points count at a home: its owners now, and the owners and co-owners on its open seller lead. Never an adviser, neighbour, developer or
  family there. A call or visit noted with a person only is at their home when it names no home and no lead, as tasks are.
- Two records at one address (a lead beside its file): the touch points of both show on either one's page, on its chart and on the one row of the
  all-homes view, each thing once, and the page says so with a way to the other. The ties stay each record's own.
- What doesn't load says so: on the home's page, after a save whose list can't be read again, and on Timeline in Leads (with Try again).
- "Already made" means calls, meetings, door knocks and open homes: not texts, emails, letters or notes. The newest 60 since the file was last reopened.
- A touch point sits on the stage whose dates cover it, else on the stage the home is at; a step sits on its own stage. One more than a year ahead is
  in the list but not on the chart. An earlier round shows none.
- Tap a row: on a laptop the home shows beside the list, with its touch points and ties to read; on a phone its page opens. Dates, Add and Remove are
  only on its page. Weeks, Months or Year is remembered on the phone or laptop. The chart covers three months back to three years ahead.
- Tied homes that are both on the list are joined by a line at the left of the names, at most four lines side by side; past that the row says "tied".
- Touch points on the all-homes view are the ones ahead only, today included. An overdue one shows on the home's own page and in Leads' own lists.
- Timeline is not offered at all while Buyer-safe is on over the map or Suburbs. Buyers and closed leads have no row, and it says so.
- Likely go-live on tiles shows only when they are arranged by it; the List says it the same way.
- Leads doesn't wait for the timelines unless it opens on Timeline or is arranged by Likely go-live. Timeline and Likely go-live are offered from the
  start, so nothing moves when they arrive; the page is drawn again only when it shows them, never on the Map or Suburbs, never under a finger (a
  scrolling one too) and never while the page is moving. The keyboard stays on the link or chip it was on. The Map and Suburbs never wait for them.
- When they don't load, Tiles and List arranged by Likely go-live say so once above, with Try again.
- Going Back to Timeline on Leads puts him at the same row and the same days. The place is kept with that page's entry in the browser's history. From
  the menu it is a new visit, at the top and at today. The words in the search box are not kept, as on the other views.
- A likely go-live gone by with the home not yet at Campaign reads "Was to go live about 15 Dec".
- That place is saved shortly after scrolling stops, so it is his last one however he left, and it is kept until a chart is drawn, so a first load that
  fails doesn't lose it.
- Two records of one home joined on the doubles page (097): its ties go to the one kept, one row a pair. The page says how many, and which words come off
  where both were tied to the same home; a tie between the two comes off. As with all that moves in a join, there is no tap to undo it.
- Beside Your campaign (098): on the timeline page the road and its line on the campaign come first, then the chart, then Touch points and Tied in with,
  then the nine stages. The Programme and the shot list are on Your campaign itself, one button away. A planned campaign's steps are touch points too, so
  only the next four show and the rest fold away. Nothing of 108 is on Your campaign, his or the sellers', or on "Show the campaign".
- Someone met on a run (Contact chips, 101) shows by the same rule: a door knock, an open home or a phone call is a visit made at the home noted with
  them; an event is not. Letters and flyers (Outreach, 103) are not touch points; the step on a lead made from a reply is.
- LockedOn's Undo (107) refuses once a home it made has been tied to another, from either end and also after the tie is taken off.
- Without 108 Leads is part A2's, and the timeline page is 075's.
