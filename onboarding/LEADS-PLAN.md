# Leads pass 1, with full contact and property profiles (technical notes)

Technical notes only. The plan is Tim's central build plan (its Current state says whether this is live). Brief: "Leads pass 1, with
full contact and property profiles", 6 December 2026, from the master builder. Branch `leads-pass-1` from main 09f8831. Migration
`migrations/059_leads.sql` (NOT applied; tested on the local stand-in chain, see the end). 059 is additive except for two existing
functions it replaces, each tightened from its live definition with one change: `qa_mine` and `agent_person_link_resolve`.

## Checked against the code and the live database (read only, 6 December 2026)

- The person tables `crm_contacts`, `crm_contact_methods`, `crm_property_links`, `crm_profiles`, `crm_relationships`,
  `crm_communications`, `crm_communication_links`, `crm_tasks` (and `crm_tags`, `crm_contact_tags`) were made on 18 November straight on
  live. Their SQL is not in `migrations/`. The stand-in chain had the first four (`tests/lw0-standin-030.sql`); the other four are
  brought to their live definitions in `tests/leads-standin.sql` (columns, checks, keys, indexes, Row Level Security, policies,
  grants, triggers, read from live with SELECTs only). Every crm table: RLS on, one policy `is_agent()` for all commands, so Tim can
  write them directly; vendors and anon see nothing. Live counts: 12 contacts, 0 profiles, 0 tasks, 0 communications, 0 relationships,
  0 property notes, 6 properties.
- `person_find`, `person_link` and `profile_record` on live differ from 028's file only by the comment lines inside their bodies
  (fingerprints equal once comment lines are stripped). Every other function 059 calls has the same fingerprint locally and on live,
  except the ones the stand-in adds word for word from live (council and address matching helpers, 058's guards).
- `is_property_party` (vendor access) reads `property_people`, `agreements` (through `is_party`) and `prelistings`. `repo_party` reads
  `property_people` and `agreement_people`. A lead writes none of these, so a lead's property has no party and no vendor, buyer or
  lawyer can read it, its profile, its documents or its notes.
- Address matching on live: `agent_inspection_start` and `agent_fv_start` match the exact address (`lower(trim(...)) = lower(addr)`,
  addr at least 3 characters); `agent_appraisal_create` the exact address and `appraisal_addr_same` (034's parts: an empty address has
  no number, so never "same"). `sales_prop_key('')` is null (no sale has a null or empty key). The page's `addrPicker` skips a file
  with an empty address. So a profile-only property with an empty address (a lead with only a place) is never matched, exactly as a
  removed file (058) is not.
- Security-definer functions that read `properties` (listed by a catalog search for `from/join properties`): every one works on one
  property given by id, or matches an address, except `sales_library_read`, which ties each sale to the property file at its address
  key. Of its callers only `agent_sales_library` (Tim only) returns that `property_id`; `appraisal_suburb_sales`, `sales_medians`,
  `sales_export` and `dwellhub_current` return no property. No vendor-callable function lists properties.

## The design as built (brief sections A to L)

A. `leads`: id, kind (seller, buyer), status (open, closed), place, property_id (a seller's always; a buyer's always null), contact_id,
   came_from, link, told_by, told_by_contact_id, said, notes, connected_at, lockedon_added_at, became_file_at, closed_at,
   closed_reason (sold_other, not_selling, no_reply, other), closed_note, created_at, updated_at, created_by. RLS on, Tim reads,
   nobody writes directly; only the `agent_lead_*` functions write (security definer, `is_agent()`, closed to PUBLIC and anon).

B. `properties.profile_only boolean not null default false`. A lead's property, and each property Tim records a person as owning, is a
   real `properties` row marked profile only. It reuses the property profile, the council lookup, the photos and documents store and the
   notes unchanged.
   - Kept out of every list of property files in the page (see "Lists filtered" below).
   - It becomes a file in one place: trigger `lead_becomes_file` (after insert on `first_visits`, `property_inspections`,
     `appraisal_views`, `agreements`, `prelistings`) clears the flag and stamps the property's open leads `became_file_at`. Nothing is
     copied; the same row and everything on it is the file.
   - `profile_only_guard` (before insert or update of profile_only on properties): the flag can only be set by the lead functions
     (a transaction setting), never by a direct write, and never turned back on once cleared. So a file can't be hidden by a direct
     write.
   - `record_shelf_profile_only` (before insert on record_shelf): a profile-only property can't be put in Removed (058). A removed file
     can't take a lead either (`agent_lead_create` refuses it; its address is empty so nothing matches it). The two never collide.
   - A lead with only a place gets its profile-only property with an empty address; the address goes on when Tim knows it
     (`agent_lead_save`), refused while another property holds the same address.

C. Nothing on a lead gives access or sends. A lead's people are only in the agent-only person record: `crm_contacts` (found or made by
   `person_find`, the LW0 matching), `crm_contact_methods`, `crm_relationships`, `crm_property_links`, `crm_profiles`, and one
   `person_links` row (new source `lead`, source_id = the lead) for the person to connect with. Nothing here writes `property_people`,
   `prelistings`, `agreement_people` or anything that emails. The first `property_people` row for a lead's person is written only when
   Tim taps Add on a lead's person in the First visit's "Who's here" step ("From your lead"); that is `agent_fv_person` as today. The
   offer carries the name, the phone and an email only if it was given (a found email is never carried). Every other way a person
   reaches `property_people` (typing them on Questions before we meet, an agreement or the property file) is unchanged.

D. `crm_contacts.relationship` (lead, contact, customer, client; default contact) and `temperature` (dormant, warming, timeframe,
   in_transaction; default dormant). A person `person_find` newly makes for a lead is set to lead; a matched existing person keeps theirs.
   Shown read only. Customer and client are not worked out in pass 1.

E. `crm_contact_methods.got` (given, found; null for the existing rows, shown as nothing), `found_where`, `found_on`. `opted_out_at`
   and `crm_contacts.marketing_consent` are untouched. A found email on a lead shows Tim's hint "Found, not given. Call, letter or
   message first."

F. People around them: `crm_relationships` (partner, family, referred_by, lawyer, neighbour, friend, other), each their own contact.
   Everything they own: `crm_property_links` role owner, `is_current`, `started_on`, `ended_on`, `notes`, source `relab_tim` ("Relab,
   typed by Tim", with the date it was typed), the property a profile-only property found or made by address. What they want:
   `crm_profiles` (seller: motivation, timeframe, price_expectation; buyer: price_min, price_max, suburbs, bedrooms_min, criteria.note),
   source `lead`, property_id always null (see qa_from_profile below).

G. Touches: `crm_communications` (channel check gains door_knock, direct_message, sighting) with `crm_communication_links` (new
   `lead_id`; the existing check that a link names a person or a property is kept, so a buyer lead logs touches once its person is
   added). Next step: `crm_tasks.lead_id`, one open step per lead (unique index), finished steps kept as history. Home's Needs you lists
   each open step due today or earlier.

H. Notes: `property_notes` (private) for the place, keyed by the address (`sales_prop_key`), only when the address gives a key; the
   lead's own notes for the sighting; the contact's notes for the person. Files: the one store, `property_documents`, on the lead's
   property; new kind "Post or listing screenshot" (folder agency, never shareable, never exported). A buyer lead has no property, so it
   takes a link and pasted words only (said on the page).

I. Past sales: `agent_sales_library` (read only) for the street, keeping the rows tied to this property; a link to the Sales library.

J. One shared profile page: `profPropHTML` / `profPersonHTML` in app.js. `leads/:id` draws the property half and the person half;
   `people/:id` the person half. People's list keeps its rows (names now open `people/:id` when linked) and gains contacts who are not
   leads and not only on removed files.

K. Pages: `leads` (chips Sellers I spot and Buyers, Connected marks, Closed fold), `leads/new` (quick capture), `leads/:id`. Footer:
   Home, Properties, People, Leads, Appraisals. `processes` opens Home; every process page keeps its address and goes up to Home.
   `PROC_STEPS` keeps one copy. The two Coming soon items are in a fold at the foot of Home's Start.

L. Every page here carries "Only you see this". No vendor-readable function returns a lead, a lead's person or a profile-only property.

## Where this departs from the brief, and why

1. No restrictive read policy hiding profile-only properties from Tim (058 hid removed files that way). The pages that start work
   (First visit, Questions before we meet, Let's agree, Disclosures check, New appraisal) read the property row by id before the work
   row exists, so a hidden row would stop a lead becoming a file. The lists are filtered in the page instead, and the database matchers
   are left to find it (as the brief wants). The property page itself sends a profile-only property's address to its lead.
2. "Council facts fill themselves": the lookup runs by itself on the lead page once there is a street address (the stored lookup when
   there is one), and `agent_lead_council` records its values on the profile as council values with source and date, chosen only where
   nothing else stands and never ticked (profile_record's `auto`). Tim's "Use these" on the Public records card is unchanged.
3. qa_from_profile (see below): a lead's wants are saved with no property, so its seller notes never reach a property's answers.
4. A touch needs a person or a property (the live check on `crm_communication_links` is kept rather than widened).
5. Quick capture never blocks on a loose address match: an exact match is used, a possible one is offered in the picker.

## qa_from_profile, traced

`qa_from_profile` (028) copies a seller profile's motivation, timeframe and price expectation into `qa_answers` as source
`seller_profile`, `by_vendor` false, with the profile's `property_id`. Vendors read answers only through `qa_vendor` (needs
`by_vendor`), so they never read these. `appraisal_priorities_inputs` (Your priorities prefill) takes only questionnaire, appointment
confirmation and Quiet List answers. BUT `fn/doc_prefill.ts` `draftInputs` reads every answer on the property with Tim's token, and the
"What I heard from you" draft (`fn/prefill_shared.ts`) rewrites them to the sellers as "you" (Tim's notes marked "Tim's note"). So a lead's
second-hand seller notes saved on its property could be drafted into a vendor-facing appraisal paragraph. Here: a lead's profile is saved
with `property_id` null, so its answers carry no property and `draftInputs` never reads them. Live has 0 crm_profiles, so nothing is
affected today. For Tim: whether his own seller-profile notes should ever feed "What I heard from you".

## After the independent review of b035910 (6 December 2026)

- Found emails and access: `qa_mine` (the vendor policy on `qa_answers`) now ignores a method marked found; `agent_person_link_resolve`
  carries `got`, `found_where`, `found_on` when it joins two records. Both are replaced in 059 from their live definitions with only that
  change (the rollback test compares). Searched on live and in the migrations for anything else that reads `crm_contact_methods`, or an
  email from the person record, to grant or widen access: only `qa_mine` does. `is_property_party`, `repo_party`, `qa_priorities_mine`,
  `ap_pri_owners`, `ap_pri_row`, `vendor_priorities_save` and `pl_party_read` read `property_people`, `prelistings`, `agreement_people`
  or `appraisal_priorities` emails, never the person record; `person_find`, `person_link`, `crm_aml_sync` and the 059 functions are
  internal or Tim only. No edge function reads the person tables.
- People: what the list showed before (from `property_people`), plus only people who came through a lead and are now contacts.
- "The person to connect with instead" ends the first person's owner link from the lead.
- A person with no name (only a phone, an email or a message handle) is "Name not known" (`display_name` ''), never named after it.
- Starting a First visit or an appraisal from a lead asks once, in the page.
- Quick capture uses the same matching as the later save: exact or loose matches are offered; a second record only after "It's a
  different property" (the database refuses a loose match without `different`). Place notes written from a lead
  (`property_notes.lead_id`) move with its property when the address is corrected; older notes stay.
- A lead at an address that is already a file is "Now a property file" at once. A place only on someone's "Everything they own" is
  marked "On a person's profile". "Here" at the First visit no longer makes a lead's person a contact (7 Dec 2026, Tim's rule: "Here" marks them present only; they stay a lead until he taps "I've connected"). `agent_lead_met` is unused and due to be dropped in the next migration.
- Bring back refused because a lead now holds the address says so and links the lead; quick capture says when the typed address was a
  Removed file still within its 30 days.
- Second review: a contact avenue's mark only moves towards given (never onto an email that came from a file or a form, so a vendor
  never loses their own answers); a former owner's ended link is never revived by a lead; a lead whose place is already a property file
  shows the sighting, its people and touches, and one link to the file for photos, documents, notes and the profile. Quick capture never
  writes onto a property file (third review): at an address that is already a file the lead is saved ("Now a property file") but a
  screenshot is not uploaded; it stays on the capture page with a line saying the address is a property file and a link to add it there. A lead's person with no name is asked
  for their name when Tim taps "Here" at the First visit (the First visit files nobody without a name or email).
- Third review: a found avenue never turns given by a capture or an add, whatever is sent (the page says "You already have this as
  found"); it becomes given only when Tim taps "They've given me this now" on that avenue (`agent_contact_method` with `given_now`).
  An unmarked row may still take "given"; nothing ever becomes found except a row made as found.
- Weak signal: quick capture shows at once and offers matches when the records arrive; a failed save keeps every typed word. There is
  no offline queue for the save in this pass (a lead needs a signal to save; photos queue as before). If the records never arrived and
  the database refuses a loose match, the page reads them again, shows the match, and offers "It's a different property" beside the
  refusal (second review). An owner link with a start and no end reads "since <date>"; one with only an end, "until <date>".

## Lists filtered for profile-only properties (page code marked `// 059`)

Left out: `dashData` (Properties page and Home's Needs you, from one read), Draft an offer's property list (`viewOfferPick`), People
(property_people rows on one are skipped; contacts from `agent_people` are only people from a lead who are now contacts). Forms needs no filter (a form needs a
signed agreement, which a profile-only property never has; any agreement makes it a file). Offered with the mark "On your leads"
(`propMark`), because choosing one is how it becomes the file: the shared `addrPicker` (New appraisal, Questions before we meet,
Let's agree), the Disclosures check start and the First visit start (also its offline copy `fvProps`). The property page itself
(`viewProperty`) opens the lead instead (`leadPropShow`). Not changed, with reason: the vendor journey and pitch reads (`openJourney`,
`pLoad`) read properties through the vendor's party policy, which a profile-only property never passes; the Sales library links a
sale to the property at its address (`sales_library_read`, Tim only), and that link now opens the lead.
Database functions: none needed a filter (see "Checked" above); the address matchers are meant to find a lead's property.

## Start order

The page selects `properties.profile_only`, so 059 must be applied before the new page goes live.

## Tests

`tests/leads-rollback.js` (+ `.sql`, the practice run, built like 058's), `tests/leads-standin.sql`, `tests/leads.test.js`.

## Follow-up, 7 December 2026 (page only, no database change)

- "Here" at the First visit only marks the person present; they stay a lead until Tim taps "I've connected" (works on a lead that has
  become a property file too). Quick capture's Save comes back after the "screenshot kept" view when the address or kind changes, and
  the saved lead's words are cleared at that moment.
- Council Accept (Tim: "create an accept button, ticks for each - all selected by default"): on the property profile, a council value
  waiting on a fact with no value chosen starts ticked; one Accept bar uses every ticked one, calling `agent_profile_choose` once per value
  in order (the same call as that row's "Use this"). A partial failure says how many were used and which were not. A council value beside
  a value already chosen, and values from any other source, keep only their own "Use this". The Found on public records card starts all
  ticked and its default button is Accept; nothing is used before the tap; the which-to-keep choice for a differing value is unchanged.

## Works with no signal (part 2 of the follow-up, 7 December 2026; migration 060, NOT applied)

Tim: "Yes. Save offline" (quick capture saves with no signal; storyboard "1. Fine") and "With no signal too. I would like portal to
install as an app on android too" (first asked 29 November). The installed app goes ahead on the phone's own screen lock; the portal's
auto-lock (P3) keeps its later place. Branch `works-no-signal` from c97778e.

### Quick capture kept on the phone
- Every Save makes a fresh key on the phone (`crypto.randomUUID()`) and sends it as `p.client_key`. With no signal (`navigator.onLine`
  false, or the portal opened offline), or when the send fails for a network reason (`netErr`), the capture is kept on the phone: "Kept on
  this phone. It saves by itself when the signal returns." under Save, and the form is cleared for the next one (as after the kept view).
  If the reply was lost after the database saved it, the same key sent later returns that lead (060), so nothing is made twice.
- The store: IndexedDB `mre-capture` (store `captures`, key = the capture key), a sibling of the First visit's `mre-fv` with the same shape
  (kept first, then sent), so the First visit's own store is untouched. Each record: key, by (the sign-in's email), at, p (exactly what is
  sent), place, state, reason, match, shot. With no IndexedDB the captures are kept in this tab's memory and the line says "This browser
  can't keep them if the page closes, so keep it open until they are saved" (the First visit's and the uploader's own wording and rule).
- The screenshot: the one upload queue (`mre-repo`), held with `hold: 'cap:<key>'` and no property until its lead exists; then moved to the
  lead's property (`rqRehome`, now shared with the First visit's `fvRelease`) and it uploads by itself. Never onto a property file: if the
  lead landed on a file's address the capture stays on the phone as "Saved" with the kept view's line ("the screenshot stays here: add it
  on the file") and the picture, until Done. A buyer has no property, so no screenshot (as before).
- Sending (`capSendAll`): the online event, every 30 seconds, when the portal opens (`portalBoot`), when the portal resumes after opening
  offline, and "Send now". One at a time (never the same capture twice at once); a network failure stops the round; any other answer is
  kept with that capture and the next one goes. Outcomes: saved (taken off the phone, then the screenshot as above); a loose address match
  refused without `different`: "Needs your tap", showing the record the database named, with "Same place" (sent again with that record's
  id, found by its exact address, exactly as the picker chooses: `property_id`, no address) and "It's a different property" (sent again
  with `different`); any other refusal: "Didn't save" with the database's reason, "Open it" (back into quick capture with everything,
  the screenshot too; the kept copy stays until that saves or is kept again) and "Don't keep" (asks first). A sign-in error waits ("Sign in
  again to send it").
- Where he sees them: one compact line on quick capture and at the top of the Leads list ("2 captures kept on this phone. They save when
  the signal returns." with "Send now" when there is signal), those that need him shown open beneath, and a fold "Kept on this phone"
  listing each (place, kind, when, with a screenshot, its state). Home's Needs you lists each capture that needs his tap or didn't save
  (the list takes page-side items, so it was simple). With no signal quick capture offers no matches and says "No signal. Matches are
  checked when it sends." All these views carry the existing "Only you see this" flag (the portal hides it, as on every lead view).
- Sign-out: kept captures stay on the phone (as photos waiting do) with a question first ("They stay on this phone and save next time you
  sign in"); each belongs to the sign-in that made it, as First visits and queued photos do.
- After the independent review: "Open it" then Save (or kept again) uses the capture's OWN key, so a capture marked "Didn't save" after
  an answer that was not a lost signal (a gateway error after the database had finished) is that same lead, never a second; if it had
  already saved, the lead opens with a note that the change just made is not on it. "Same place" takes the oldest record at that address
  (`order by created_at limit 1`), as the database named it. Keeping a capture asks the browser to keep this site's storage
  (`navigator.storage.persist()`, as the upload queue does). On the return of the signal, a sign-in refresh that fails (an error, or no
  signal) keeps the portal as opened offline and tries again; only a plain "no session" answer with signal shows the sign-in page.

### The key (060)
`leads.client_key` (nullable, `^[A-Za-z0-9_-]{8,64}$`, unique where not null). `agent_lead_create` from its live body with lines marked
060: the key's advisory lock, then a lead holding the key is returned (same shape plus `already_saved`) with nothing made or changed;
otherwise the key is written onto the new lead; a unique violation on the key undoes the whole save (an inner block) and returns the
existing lead. Go-live check: the stored body's md5 equals the body between the `$$` marks of `agent_lead_create` in 060
(3364efa0c0736dc92c971e201350f76c); before applying, the live body's md5 is 059's (3710ea71a0191d261227b5bdd5a33010). `agent_lead_met`
dropped (nothing calls it: page, functions, mock).

### The portal as an app that opens with no signal
- How it is served: `portal/index.html` is a small shell written by `build.py` (also as the root `404.html`). It loads, in order, the
  Supabase library from jsDelivr (`@supabase/supabase-js@2.45.4`), `packages.dunnerstunner.co.nz/catalogue.js` and
  `packages.dunnerstunner.co.nz/onboarding/portal.js` (the built app, about 2.7 MB: styles, page markup with the logos inline as data
  addresses, and every script). Fonts come from `packages.dunnerstunner.co.nz/onboarding/assets/fonts/`. It is served at
  packages.dunnerstunner.co.nz/portal/ (this repository's Pages, CNAME packages.dunnerstunner.co.nz) and at portal.dunnerstunner.co.nz
  (the separate tiny repository `McGuireRE/portal`, holding a copy of the 24 November shell as index.html and 404.html with its CNAME and .nojekyll; see the copy step below). The vendors'
  pages are onboarding/index.html at packages.dunnerstunner.co.nz/onboarding, a different file that registers nothing.
- App label: `portal/manifest.webmanifest`, "McGuire Portal" / "Portal", standalone, start and scope `./` (so /portal/ here and / on the
  portal address), colours the portal's light page (#F7F5F2), icons 192 and 512 (any: the McGuire "M" circle; maskable: the "M" on the
  logo's orange to the edges), made from `onboarding/src/logo-light.png` (the M figure, cut out of the circle in the logo, filled white).
- Offline helper: `portal/sw.js`, registered only by the shell, only in its portal branch, with scope = the portal's base (`/` or
  `/portal/`). It answers only: portal pages (navigations within its scope, all served by the one shell), the built script, the
  catalogue, the Supabase library, the site's fonts, its own label and icons. It never answers anything to a Supabase host (database,
  sign-in, storage, functions) and caches nothing from there. Fresh copy when online, kept copy when not: every answer is fetched with
  `cache: 'no-cache'`, so the browser checks with the server each time (a 304 when unchanged, so the 2.7 MB script downloads only when it
  has changed); with signal a normal open always gets the newest build. One exception, said on screen: when a kept copy exists and the
  network takes more than 8 seconds (very weak signal), the kept copy is used so the portal opens, the newest keeps downloading and is
  kept, and if it differs the page shows "A new version is ready. Reload". A new helper clears older `portal-` copies and takes over at
  once (skipWaiting, clients.claim), as wellbeing's does.
- After the independent review: (1) a reload in the same tab within GitHub's 10 minute cache time could be handed the older build by the
  browser's in-page memory before the helper was asked (seen in a real browser); once the helper controls the page, the shell now adds a
  once-only mark to the three script addresses (`?open=<time>`), so every open reaches the helper, which strips the mark, asks the server
  with `no-cache` and keeps one copy under the plain address. Without the helper the addresses are exactly as before. (2) The kept copy is
  not rewritten when the server's reply says nothing changed (same Last-Modified, length or ETag); what the page gets is still the
  server's reply. (3) "Changed?" fails safe: a reply that can't tell (opaque, or no such headers) never counts as the same, so a new
  version is never hidden. (4) At install the three scripts are asked for with the browser's normal cache, as the page has just loaded
  them, rather than downloaded a second time; this kept copy is only the no-signal fallback (not verifiable in the local stand-in test,
  whose test certificate stops the browser caching). Test: `tests/portal-worker-real.test.js` (real Chromium, a local HTTPS stand-in for
  both addresses).
- Go-live copy step for portal.dunnerstunner.co.nz (corrected after the independent review: the repository `McGuireRE/portal` holds only
  `CNAME`, `.nojekyll`, `index.html` and `404.html`, and both html files are the 24 November shell, with no app label and no worker):
  copy the NEW `portal/index.html` from this repository into the root of `McGuireRE/portal` as BOTH `index.html` and `404.html`, plus
  `portal/sw.js`, `portal/manifest.webmanifest` and the four icons (`icon-192.png`, `icon-512.png`, `icon-maskable-192.png`,
  `icon-maskable-512.png`). Leave its `CNAME` and `.nojekyll` alone. Copying only the worker, label and icons is not enough: the old shell
  never registers them, so there would be no install and no opening offline, with nothing on screen to say so. If nothing is copied, the
  portal there works exactly as today. The built script (`onboarding/portal.js`), the catalogue and the fonts are always served from
  packages.dunnerstunner.co.nz for both addresses, so ordinary page changes need no copy; only a change to the shell, the worker, the
  label or the icons does.
- Opening from closed with no signal (`portalOffline`): only when the phone holds a stored sign-in (the Supabase client's own storage
  key) whose email is the one this phone last confirmed as the agent with the database (`mrePortalAgent`, set at each sign-in with
  signal, removed at sign-out). Then Home shows "No signal. Quick capture, Out and about, letter batches and the First visit work;
  the rest opens when the signal returns." at the top of every page, "+ New lead", the kept captures, and Needs you from the phone only ("The rest of this list needs
  signal."). Quick capture keeps; the First visit works from its own phone copy (its reads of the database are skipped while opened
  offline); Leads shows the kept captures and "Your leads need signal"; every other page is "This needs signal. It opens by itself when
  the signal returns." Nothing is read from the database while offline (every database call a page makes answers at once as "no signal",
  rather than waiting on the sign-in refresh), and no database answer is kept anywhere to make pages work.
  A phone that says it has signal but gets no answer to the sign-in check within 12 seconds opens the same way, tried again every 30
  seconds. No stored sign-in and no signal: the sign-in page says "No signal. Signing in needs signal". Sign-in itself is unchanged.
- When the signal returns (`portalResume`): the sign-in is refreshed and checked with the database (is_agent) before anything is sent;
  then the line goes, the photos, First visits, inspections and kept captures send, and a page that needed signal (or Home, or Leads)
  opens again with the records, without a reload. A sign-in that has gone shows the sign-in page.

### Known limits
- Opened offline after the sign-in has expired, the stored sign-in is trusted only for what the phone already holds; anything sent waits
  for the refresh. If the refresh fails for good (signed out elsewhere), the sign-in page shows and kept captures wait for the next sign-in.
- The worker keeps the starting files only: a page that needs records, a PDF tool or an image on a property is not available offline.
- Lost signal while the portal is already open behaves as before (pages that need records fail with their own message); only opening
  from closed is handled by `portalOffline`.
- Two tabs on one phone could both send one kept capture; the key makes that one lead.

## Several leads, one contact (8 December 2026; migration 061, NOT applied)

Tim, 8 December 2026: one person can carry several goals, each its own lead ("Never assume. People are fickle"); a touch is logged once on
the person and shows on all their goals; "I've connected" is about the person; Leads shows one card per person; people working together
on one goal are one lead with each person's part and one marked to connect with first, and connecting one does not connect the others; a
person is never typed twice and a possible match always waits for his tap. Look approved in four pictures (Leads list, a person's goals,
Add a goal, people working together). Branch `several-leads-one-contact` from 56e6d8b.

### The database (`migrations/061_several_leads.sql`)
- `lead_people` (lead, person, part, connect_first; unique per lead and person; one connect_first per lead). Parts and their words in the
  page: owner (Owner), co_owner (Owner, selling together), buyer (Buyer), co_buyer (Buying together), developer (Developer, wants to buy),
  neighbour (Neighbour, selling together), family, adviser, other. No contact details. Tim reads it; only the agent_lead_* functions write.
  `leads.contact_id` stays and always equals the connect_first person. Backfill: one row per lead with a person (owner for a seller, buyer
  for a buyer), connect first.
- Each person on a lead has their own `person_links` row, new source `lead_person` (source_id = their lead_people row; role empty). That is
  what lets the First visit's own matching (person_find, unchanged) file "another owner" by their existing record: person_find matches a
  name among the person_links of the property. The source check is widened; the unique rule (source, source_id) is unchanged.
- `crm_contacts.archived_by`: set only by Tim's own archiving, so a record joined to another person (archived by the existing resolve rule)
  is never offered "Bring back".
- `agent_lead_create` (live 060 body plus lines marked 061): `p.contact_id` makes the goal for that person (no person_find, nothing
  retyped; a seller goal with no address is allowed). A new person made from a name is checked against unarchived people: same normalised
  name and a shared phone, mobile or message handle, or the same name with no contact details on either side. A match is recorded as a
  doubt on the lead's `person_links` row (doubt words, doubt_contact_id); the lead and the new person are made exactly as before, and a
  capture is never refused for it (offline captures unchanged).
- `agent_person_link_resolve` (live 059 body plus one branch for sources lead and lead_person): "Same person" moves the lead
  (contact_id, told_by), its lead_people row (merged if the person on record is already on the goal), its steps (crm_tasks) and its touches
  (crm_communication_links of that lead) to the person on record, and its owner link; the methods are carried as before, and the existing
  rule archives the duplicate only when no person_links or AML file is left. "Someone else" clears the doubt as before.
- `agent_person_connect(p_contact)`: lead to contact, dormant, and connected_at stamped on every open goal of theirs.
  `agent_lead_connect` now connects only the connect_first person through the same code (it no longer makes the lead's other owners contacts).
- `agent_lead_people_add(p_id, p)` (an existing person by contact_id, or new details given or found; a part; optional connect_first; the
  first person on a lead is connect first) and `agent_lead_people_set(p_id, p_contact, p)` (part, connect_first, remove). Remove refuses the
  connect-first person and the last person and never deletes a person; connect first is refused while the lead's own "Same person?" waits.
  `agent_lead_person` keeps every role; "main" now also puts the person on lead_people connect first (and takes the replaced one off),
  "owner" puts them on as co_owner.
- `agent_lead_touch`: optional `contact_id`, one of the goal's people (default the connect-first person).
- `agent_lead_save`: an address held by another place that is NOT a property file now says "... a place that is not a property file. Use
  that record ..."; a property file's address keeps the 059 words. `agent_lead_use_record(p_id, p_property, p_address)` points the lead at
  that record on his tap. Allowed only from a seller lead whose own place is still not a file and holds no photos, documents or profile
  values (they can't move; then it says to close and capture again, as 059 does), not shared with another lead, onto a place that is not a
  property file and not in Removed, whose address is the one typed (exact or the loose match). The lead's person_links rows, owner links,
  steps, touches and its own place notes move; the old record, left with nothing current, loses its address so nothing matches it again.
- `agent_person_archive` / `agent_person_restore` / `agent_people_archived`: refused with a plain reason when the person is on a property
  file, agreement, offer, Questions before we meet, lawyer link or Quiet List record, has an AML file, owns a property file now, or has an
  open goal that is not yet a file. Nothing is deleted.
- Reading (fields added, none removed or renamed): `agent_leads` + relationship, people, doubts; `agent_lead_get` + people (with part,
  connect_first, row_id), doubts, and touches now include every touch with any of its people (each with contact_id and lead_id);
  `agent_person_get` + goals (open first, then oldest first; step, state, part, the others on it), owns[].goal_id, archived_by_you;
  `agent_lead_people_for` returns every person on the open leads at the place (+ part), as well as the old owner links.

### The page
- Leads: one card per person (chips All, Selling, Buying, counted in people), their goals inside (Sell or Buy tag, place, next step, due in
  the accent colour), "N goals", the Connected mark, a shared goal once under the connect-first person "With A and B", a goal with no
  person yet its own card headed by the place, "Same person? Check on the lead" on a goal waiting for that. Closed fold and the kept
  captures line unchanged.
- Lead: "People on this goal" directly under the work card: each person, part, Connect first, Lead or Contact, their own "I've connected"
  (the connect-first one keeps the id `ldConnect`) or Connected; per person "Change" (part, connect with them first, take off) when there
  are several; "Same person?" rows; "Add someone and their part" (a person on record, or new details given or found); "Connecting with one
  person does not connect the others." when several. The single "I've connected" in the work card is gone. Touch chips gain "With" when
  there are several people. The people around them, the touches and steps done sit inside this card (one card fewer); their fold is now
  "Add someone around them" (partner, family and the rest, told by); another owner and "connect with instead" are on the goal now. An
  address held by a place that is not a file offers "Use that record".
- Person (people/<id>): "Their goals" above Contact with "Add a goal" (Sell a place: each place they own with no goal, Another address,
  Address not known yet; Buy with what they want; optional next step and date). Everything they own: "Goal" or "Start a lead". The old
  Leads list at the foot is gone. Banner "Still a lead. N goals open." (a link when one). "Each touch is logged once and shows on all N
  goals." Fold "Archive this person".
- People: a folded "Archived" group with "Bring back".
- Home's Needs you: steps unchanged; "Same person as X?" items. Quick capture: unchanged, plus a toast (or, on the screenshot-kept view,
  the row itself) when the new person may be someone on record. First visit "From your lead": every person with their part; a person whose
  part is not an owner is filed as in touch.

### Go-live order and the live page
061 first, then the page. The live page (56e6d8b) after 061: every function it calls keeps its arguments and every field it reads;
agent_lead_connect connects only the connect-first person; another owner added from it also lands on lead_people; a place that is not a
file at a typed address gives the new "Use that record" words (the old page has no button for it, so Tim would close and capture again).

### Tests
`tests/several-leads-rollback.js` (+ `.sql`; run on the local stand-in chain to 060 with every check clean), `tests/several-leads.test.js`,
`tests/several-leads-screens.test.js` (pictures in /tmp/shots3). Changed in `tests/leads.test.js`: another owner is added through "Add
someone and their part"; the "nothing written to vendor lists" check allows the agent-only `lead_person` person_links rows.

### After the independent review of 56e6d8b..2d0a9b5 (8 December 2026; 061 still NOT applied)
- F1, "Same person" never puts what Tim typed out of sight: `lead_person_join` moves this goal's own wants with the goal, and when the
  duplicate is left with nothing (the resolve's own archive test) carries the people around them both ways (never onto the kept person
  themself, never repeating one), their own wants, their notes (appended under "From <name>'s record, joined <date>: "), tags (the union),
  the places typed from Relab, touches, steps and "told you about it" anywhere. A person-level want of a kind the kept person already has
  goes onto this goal if the goal has none; otherwise the join is refused: "Both A and B have their own 'what they want' as a seller.
  Put what you need from A into B's record first, then answer Same person". The archived record keeps `custom.joined_to`, and its page
  says "This record was joined to <name>" with a link. The existing resolve branches are unchanged; found and given marks are carried
  by the existing code.
- F2, `lead_possible_same` (now returns the person and the words): the same normalised name as an unarchived person's legal, display or
  preferred name, whatever the details ("Same name as X"); or a phone, mobile, email or message handle shared with someone of another name
  ("Same number as X", "Same email as X"); both ("Same name and the same number as X"). Run when a new person is made by quick capture,
  "Add the person to connect with" ('main', the new page and the live one), another owner ('owner') and "Add someone and their part".
  Not run for the people around them (partner, family and so on) or "told you about it": they are not on the goal. person_find unchanged.
- F3, a duplicate's lead-source owner link at the place ends when their row moves, unless another goal of theirs is at the same place.
- F4, each goal keeps its own wants: `crm_profiles.lead_id` (null = the person's own, as today; one per goal), `agent_lead_want`; the lead
  shows them under The sighting and edits them inside "Edit the sighting"; the person page shows "Wants: ..." under each goal; Add a goal
  (Buy) saves them on the new goal. `agent_contact_save` (live body plus one marked line) edits only the person's own row; agent_person_get's
  `wants` lists only the person's own. Every want is saved with no property, so qa_from_profile still never gives a property answers.
- F5, a goal counts as connected only when its person to connect with first is a contact: `lead_connect_person` stamps only those goals
  (the one line to change, if Tim wants anyone on a shared goal to count, is said in its comment); changing connect first sets or clears
  connected_at to match. A shared goal not yet connected shows "N of M connected" on the lead and its Leads card.
- F6, `agent_lead_reopen` (live body plus marked lines) refuses "Bring <name> back from Archived first"; someone who told you about an open
  lead is not archived.
- F8, the practice script prints the live counts before and after, the backfill expected from the data, the doubts not on leads untouched,
  and a short list of changed bodies. It needs `tests/several-leads-standin.sql` (the live crm_tags and crm_contact_tags) on the stand-in.

### After the re-review of 2d0a9b5..06b15d5 (8 December 2026; 061 still NOT applied)
- R1: "Same person" is never refused for "what they want". A person-level want with no free place (the kept person has one of that kind
  and the goal has its own) is written out, every filled field, into the kept person's notes under "From the record joined to this one on
  <date>, what they want as a <kind>: ..."; the row stays on the archived record. The joined notes line no longer names the record either.
  Where the two records are shown together the page tells them apart: "Same person as <name>, already on file?", Home's "The person you
  just saved on a lead", and the joined page "This record, saved on a lead, was joined to the record already on file: <name>".
- R2 and R4: `lead_stamp_connected` makes a goal connected exactly while its person to connect with first is a contact (Add a goal and
  Start a lead for a contact, 'main' naming a contact, "Same person" onto a contact, connect first changing, connecting). Its date is new
  `crm_contacts.contact_since` (set when someone connects through the portal; backfilled from the earliest goal they connected on), else
  the earliest goal they connected on, else now, which is then kept as contact_since. The pill, "N of M connected" and the LockedOn tick all
  follow connected_at.
- R5: a relationship between the duplicate and the kept person stays on the archived record, and archived records are kept out of every
  people-around list (agent_person_get, agent_lead_get).

## Lead photos and documents, part 2 (11 to 12 December 2026; migration 063, NOT applied)
Tim, 10 December: a buyer's pictures and documents are filed "With the person"; 11 December: the card shows the newest photo unless he
picks one; the look approved that day. Page only on top of 063; the mock (`tests/mock.js`) acts as 063 does.

### What was built (all in `src/app.js` unless said)
- The one uploader (PHOTOS AND DOCUMENTS section): a queue item may carry `cid` (a person) in place of `pid`; `rqPrepare` stores it
  under `people/<person>/` (`REPO.paths(..., 'people')` in `src/repo-core.js`, which also has `REPO.PERSON_KINDS`) and makes any other
  kind a plain document; `rqSend` files it with `agent_repo_add_person`; `rqOwner` names an item's owner as the page does (`c:<person>`).
  A photo taken with no signal waits on the phone with its person and files itself when the signal returns.
- `repoSectionHTML(pid, docs, { person: true })`: Add photo, Add document, Screenshot of the post, no kind list, no download.
  `repoItemHTML(d, card)`: no Share on a person's file; "Show on the card" on a goal's pictures, "On the card" on the one shown, listed
  first (`repoSavedHTML`, `repoCardId`); a person's file can only be changed to its three kinds, with no room. `repoWire(pid, docs, extra)`
  takes the view's extras: `cid` (a new file goes with this person), `cids` (whose files show), `lead` (the goal and its pick).
- Buyer goal (`viewLead`): the strip and the "Photos and documents" fold, showing the files of everyone on the goal, new ones with the
  person to connect with first; the count line "2 photos · Filed with Ana, as a buyer has no place · Only you see these". With nobody
  on it yet: one line, "Add who this is to file photos and documents here", which opens "Add the person to connect with".
- Person page (`viewPerson`): a compact closed fold with their files, Add photo and Add document; no "Show on the card".
- Leads list (`leadPicSlot`, `leadPicsPaint`, `LEADS_BY`): a buyer goal shows its pick, else the newest photo, else the newest post
  screenshot of its people's files, else a camera square that files with the person to connect with first; no person, the space only.
- Picking (`leadCardPick`, `leadCardPic(docs, picked)`): `agent_lead_card`, then the strip, the fold and (on return) the list repaint.
  It needs signal; with none it says so and nothing changes. A pick removed, or whose person has left the goal, falls back to the newest.
- Fixed on the way: the strip's tile label (`name`) had been commented out by mistake in part 1.

### Tests
`tests/lead-photos-2.test.js` (new; pictures in /tmp/shots-lead-photos-2). Changed where part 2 changes them: `tests/lead-photos.test.js`
(a named buyer now has a camera square, a strip and a fold), `tests/leads.test.js` (a buyer goal with nobody shows the "Add who this
is" line in place of the old note).
- After the second review (12 December 2026): the store's list is drawn from what the page passes in (`repoSectionHTML(pid, docs,
  { view })`, `repoSavedHTML(docs, view)`, `repoCardId(docs, view)`), never from `REPO_VIEW` while a page draws, so a property file, a
  First visit or an inspection drawn after a lead or person page is exactly as before part 2. `repoItemHTML(d, { card })` marks a card
  only when given that object (a `.map` index is ignored). A person's document may have two dots inside its name ("Offer..notes.pdf").
  Tests: `tests/lead-photos-2.test.js` sections 14 and 15 (picture 6-property-file-after-buyer-goal).
