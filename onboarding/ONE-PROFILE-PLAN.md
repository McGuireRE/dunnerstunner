# One profile per person, one per property: brief for the build

Tim, 25 December 2026. 2:20pm: "I want all paths leading to Rome. There is one profile per person and everything can be accessed through that
person". 2:21pm: "The same should apply to properties". 2:30pm: "Leads tab is just a filter for people or properties that have the lead tag. They
are fresh to the system and need additional contact and nurture". 2:35pm: "Build it". 2:38pm: a circle picture beside the name and a full-width
header on each, "in the same manner as the appraisal header. Make it image and video compatible".
Drawing (tappable): https://claude.ai/artifact/MXp1TkZB43zRbdLUMNNEwr

"Build it" is neither "ready" (the practice run on live) nor "put it live". Live is READ ONLY until then.
**State, 27 December 2026: built on main as it was after database batch 1** (Photos bundle, Data care 097, Pipeline views part 1 = 099, Contact chips
101, Prospecting 103), with Property tiles merged in. Not live. It goes live after Pipeline views parts 2 and 3 (107, 108), Portal security (100) and
the Diary (109), so 105 and 106 are holding numbers. The rules are in `src/lead-tag-core.js`, the header and circle in `src/profile-ui.js`.

## 1. The Lead tag (worked out, never stored)
`LTAG` in `src/lead-tag-core.js` is the only place that decides it, so it can't drift. No other code may test `relationship === 'lead'` to decide
who shows on Leads.
- A person carries it while their relationship is `lead` and a goal of theirs is open. On when added as a lead or signing up; off at "I've
  connected", or when their last goal closes: then they stay in People marked "Not connected".
- A home carries it while it is profile only and a seller goal on it is open and not yet a file. Off at a First visit, an appraisal or closing, not
  at connecting.
- A new home for someone Tim already knows: the home is tagged, the person isn't. He can tag them himself (`agent_person_lead`).
- Leads shows one tile for each shared goal, under the first tagged person (the one to connect with first, first), naming the others; else the
  home's tile. A buyer goal with nobody named opens the "who is it?" form. Nothing is written to change this at go-live.
- Pipeline views' Open, Closed and All filter stays (Tim, 20 December). Closed ones carry no tag.

## 2. Addresses, and what lands where
| Address | What it does |
|---|---|
| `people/<id>` | the person's one profile |
| `people/<id>/goals/<lead>` | the same page, with that goal open and scrolled to |
| `properties/<id>` | the home's one profile: a property file as now with the changes in part 4; a profile-only home its own page (today it jumps to the lead) |
| `leads/<id>` | redirects, replacing the address (Back never bounces): `LTAG.goalTo` picks the person, else the home, else the "who is it?" form. Old emails and bookmarks keep working |
| `leads`, `leads/new`, `leads/met...` | stay |

To re-point, all through one helper each (`personUrl`, `goalUrl`, `homeUrl`): the Leads and People tiles, Needs you on Home, People around, the
doubles page, Contact chips' "Save" for one person and its To tidy links, `leadPropShow`, `markLeadProps` and `propMark`, the Sales library and
for-sale matches, and links in emails to Tim (these name `leads/<id>`: leave them, the redirect covers it).

A record that was joined to another (Data care, 097) opens the one kept: before drawing any of these addresses the page asks `agent_profile_kept`
(person, home or goal) and, when it answers a different id, replaces the address with that one. Only then may it say "not found". A joined goal
(`closed_reason` 'joined') is on no list, tile or History count. LTAG and 105 leave it out, given the reason: `agent_leads`
and the person's own page carry it, and 105 adds `closed_reason` to the goals in
`agent_people_cards` (099's), so its closed goals leave joined ones out.

## 3. The person's page, top to bottom
Header and circle, name, Lead or Contact, call and text and email and log, "I've connected" with Undo; What they get from you; Goals; Properties;
Contact; Notes; then folded: History, People around them, Photos and documents, More.
- Each goal opens in place. Its body comes from `agent_lead_get`, asked for when it is opened; the first open goal is opened at once. All of today's
  lead page moves in: next step, visits, council, appraisal, use a record, LockedOn tick, close and reopen, how it started. Changing a goal shared
  by two people changes the one goal.
- What they get from you: the sale texts switch and the report, from `agent_person_signups` (their own only, never the co-owner's), with the engine there
  now (`agent_report_text_stop`, `agent_report_text_start`, its stop mark and its wording). Turning on is only offered when it is today. Emails: the consent editor.
- "I've connected" is `agent_person_connect`. Undo is `agent_person_lead` with the warmth they had and `tasks`, the ids of the sales report reminders that
  were open on their goals when he tapped (each goal's `step`), so they come back for someone who was a contact long before too. Undo shows until he leaves the page.
- Each fact shows once. Blank ones wait behind "Add a detail".

## 4. The property's page
A profile-only home: header and circle, address or description, Lead, People, Next step, What tipped you off, About, Photos and documents, History.
Its goal opens in place as on a person's page. A property file keeps its page and gains the header and a People card. Names link to people on the
file, on the People card and on an appraisal ("For"). All from `agent_home_profile`.
Properties lists homes from leads too (this replaces his 6 December rule), with a Leads chip, from `agent_home_cards`. A home someone only looked at
is found by searching (`listed` is false). Search takes an owner's name, number (typed any way) or email.
**Reads only:** opening a profile must never make a property file. Only First visit, an appraisal or "Make it a file" does, as now.

## 5. The two pictures (migration 106)
- One drawing engine: `APPR.hero` from `appraisal-core.js`, taught a third source (a stored picture), with its focus, zoom, brightness, still, credit
  and Pause. The portal's own size in styles (`.pf-head`: about 250 px on a phone, 320 on a laptop, full width, the name over its foot on the same dark fade). Never a
  second player. `clipPlay` decides speed and the 8 second cut over 12 MB, as on an appraisal.
- What shows when nothing is picked: `home_pics` and `person_pics` decide, never the page. A home: first photo in the circle, the next one across the top, one photo
  does both. A person: their latest photo in the circle, else initials; the header of the home they're selling, then one they own, marked "Their home".
  (Tim, 2:56pm: "Yes", to showing the home they own or are selling when he hasn't picked one.)
- Picking: tap the circle or "Pictures". The shared numbered tiles and the store's one uploader (Photos bundle); Header library clips for the header;
  "Move it" is the Sections screen's focus and zoom controls. Saved by `agent_profile_picture`. A person's circle is the picture 099's "Show on the card" kept (that
  button has gone; the circle is where it is picked), so tiles, page and history agree. Undo of it in their history brings back the picture, not an older "Show none" or position: he taps again.
- A video is a photo that moves. The page takes its first good frame as the still (as the header uploader does), files it as an ordinary photo through the
  uploader, then sends the video to `profile-video` under the same name and calls `agent_photo_video`. If the video fails the still stays, with "Send
  the video again". Storage never overwrites, so "already there" when sending again means it arrived: call `agent_photo_video` and carry on. Order, previews, joining and Remove need nothing new, and vendors, mockups and sent appraisals only ever see the still.
- Both play muted and looped, one Pause for both, stopped when off screen or the page is hidden. Reduced motion: the still, no Pause. MOV from an iPhone may not
  play in every browser: the still shows instead, never a black box.
- Tiles use `agent_profile_circles` (one call for the page) and never load a video.
- The words on a header must be readable over a bright photo (the fade), and it must hold with no picture, a slow signal and a long name.

## 6. Not in this job
Joining or changing any record. DwellHub. The client's pages. Pictures on client pages, emails or sent appraisals. A stored tag.

## 7. The database part
- 105: `agent_person_signups`, `agent_person_lead`, `agent_home_profile`, `agent_home_cards` (and `property_people_all`, internal). Functions only.
  It also patches a few of 099's functions in place, each from the live text, and stops if that text isn't the one it knows.
- 106: `video_path`, `video_mime`, `video_bytes` on `property_documents` with their own guard; `picture_look` on `crm_contacts`; `home_looks`, a home's picks
  (a table of its own, closed to everyone but these functions, as a vendor can read their own property's whole row); the private bucket `profile-video`; `agent_photo_video`, `agent_profile_pics`, `agent_profile_picture`, `agent_profile_circles`.
- 106 changes one existing function: it adds a line for `home_looks` to 097's `double_known`, or joining two homes would stop. If anything else has
  changed that function's shape by go-live, 106 stops and says so. Nothing else is replaced. When two homes or people are joined, the kept one's picks stay (except that a person showing no picture takes the other record's picked one, as 099's join does), and a pick that no longer fits falls back to "Choose for me".
- A pick moves `updated_at` on a person, as every edit does, and never on a home.
- Tests: `bash tests/one-profile-build.sh` (makes `op_tpl`), `node tests/one-profile-rollback.js`, `node tests/one-profile-race.js`, `node tests/lead-tag-rules.test.js`;
  the pages: `one-profile-screens`, `one-profile-pictures`, `one-profile-diary` and `one-profile-review` (`.test.js`).
- The Diary (109): one block per page, with the goals' own entries in it; an open goal's quick taps stand in for the page's own.
- `agent_person_reach` decides whether Call, Text and Email show. It knows of a do not contact (here, in Prospecting or in LockedOn), a no to emails, and a
  number that asked the texts to stop. No answer from it means no buttons.

## 8. Going live, and undo
1. Everything in the start condition is live. Refit on that main, take the next free numbers, run every test, full review again after any change.
2. The practice run on live, with Tim's "ready": one call, 20 second cut-off, leaves nothing behind. It holds people, homes and photos until it
   rolls back, so pick a quiet moment and not one when Tim is in the portal. Compare live before and after.
3. Tim's "put it live". Migrations, then the page straight after (the old page doesn't mind them). No edge function.
4. Tell the nightly copy about the new bucket, `profile-video`, before the first video is added, or videos won't be in the backup.
5. Check: the number tagged is the number Leads showed as open, less buyers and contacts explained by the rules in part 1; old links land; nothing sealed changed.

Undo: the old page goes back first. Then `tests/one-profile-undo.sql` (the two triggers, then the functions). The columns, `home_looks`, its line in
`double_known`, the bucket and the files stay, and both migrations can be applied again later. No row needs putting back, except a person he tagged or
untagged himself meanwhile, which is his own tap.
