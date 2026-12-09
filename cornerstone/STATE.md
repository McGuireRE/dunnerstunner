# Cornerstone hub: current state

The one living page for this project. Update it; do not write a new handover each time. Separate from the dunnerstunner
portal and from DwellHub: never mix their plans, code or data.

## Master builder
- Chat "Church rostering software 9 Dec 2026" (took the role 9 Dec 2026, Fable 5.2).
- Retired: "Email access request" (28 Nov 2026), which built the music page.

## Live now
- 9 Dec 2026: the hub at packages.dunnerstunner.co.nz/cornerstone (demo at .../cornerstone/?demo). Installable, works offline
  for reading. Rosters for every group, cover requests, how-to guides, supplies, receipts, hall diary, vetting, songs, away,
  people, groups and duties.
- 9 Dec 2026: database migrations hub_services_date_index, hub_schema (003), hub_leader_policies (004),
  hub_close_functions_to_signed_out (005) on project cornerstone-music. Access rules tested in a rolled-back block.
- 9 Dec 2026: music-mail function version 3 (reads allowed addresses from the database; serves both the hub and the music page).
- Loaded into the database from Tim's SOP folder: 8 how-to guides, 29 supply items, 3 places, 9 groups, 10 new duties,
  32 vetting records (by name, not yet linked to people).
- The music page at /music is unchanged and still live.

## In progress
- Nothing half done. Nobody but Tim can see any of it: real sign-in and all emails are still off for both pages.
- Not yet tested against the live database with a real signed-in person (no sender, so nobody can sign in). First real
  sign-in should check: loading, rostering, a file upload (SOP attachment and receipt photo), and a cover request.

## Waiting on Tim
- Which address sends the emails (a Cornerstone address, or a team Gmail)? This switches on sign-in and reminders.
- Who is the new vetting agent now Bethney has left? The Police vetting service also needs the church's representative changed.
- Link the 32 vetting records to people (Vetting page, one tap each), and add the children's workers who are not in People yet.
- Who leads each group, who is treasurer, and should Rachel be the how-to editor?
- Foodshare duties are a guess (Food pickup, Parcel packing): what actually needs rostering, and on which day?
- Wray Street Hall's street address, and who looks after hall bookings.
- Retire the music page and point reminder emails at the hub once he is happy with it?
- Where should this state page live so he can read it easily (it is in the code for now)?
- Carried over: the database's monthly cost was never shown; name matches and modern/old song tags from 28 Nov need checking.

## Tim's decisions
- 9 Dec 2026: "Grow music site into hub" (one app, same database and logins).
- 9 Dec 2026: first version covers Sunday service roles, building care, Foodshare, children's ministry.
- 9 Dec 2026: "Each ministry leader" fills their own roster.
- 9 Dec 2026: extras wanted: SOP on each duty, vetting expiry alerts, supplies and receipts, hall bookings.
- 9 Dec 2026: "bethney has left. Rachel is writing up some additional sops. we will need the ability to add and remove sops,
  groups, etc... build it on dunnerstunner, but ready to port over to a new domain. make it able to be a downloadable app".
- Not decided by Tim (builder's defaults, change freely): leaders see vetting as current, due or lapsed only; receipts are
  seen only by their owner, the treasurer and the webmaster; the vetting SOP is admins only; the Xero SOP is finance team only.

## Next in the queue
1. Sender address, then switch on sign-in and emails, then the first real sign-in test above.
2. Tim's answers above loaded in (leaders, jobs, vetting links).
3. Rachel's new SOPs (she can add them herself once she can sign in).
4. Retire /music, move site_url to the hub.
5. A domain of its own when Tim has one (see README, "Moving to a new domain").

## Gotchas
- The database tool asks Tim to confirm any statement with DROP in it, and the prompt can vanish unseen. Change rules with
  ALTER POLICY and keep migrations additive.
- A group's own dated event is a services row with group_id set and kind 'special' (the kind check was left alone).
- People are stored by first name ("Hannah W"), the vetting list by full name. Never auto-match them: Sally the admin is
  not the Sally on the vetting list.
- The mail function is shared with /music. A sign-in request with no site gets the first address in site_urls, which must
  stay the music page until it is retired.
- GitHub Pages serves main, so a push is a publish. Fetch and rebase first: the portal's builder pushes to main too.
- No personal data in the repo. SOP text, vetting names and dates go straight into the database.
