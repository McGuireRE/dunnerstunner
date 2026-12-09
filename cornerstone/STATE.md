# Cornerstone hub: current state

The one living page for this project. Update it; do not write a new handover each time. Separate from the dunnerstunner
portal and from DwellHub: never mix their plans, code or data. This file sits on the public site, so no names of church
people, no email addresses and no personal details here: refer to people by role.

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
- 9 Dec 2026: the treasurer is in People with the treasurer job, with the official treasurer address as the only login.
  The secretary is in People as how-to editor, with the official secretary address as login.
- 9 Dec 2026: testing mode (migration 006). Only a webmaster can be sent a sign-in link while private.settings
  signin_who is 'webmaster'; set it to 'everyone' at release. Tested in a rolled-back block.
- 9 Dec 2026: music-mail function version 4. Only the password or key is a secret now; the sender address, reply address
  and mail host are plain settings in the database (mail_from, mail_reply_to, smtp_user, smtp_host), not yet set.
- The music page at /music is unchanged and still live.

## In progress
- Nothing half done. Nobody but Tim can see any of it: real sign-in and all emails are still off for both pages.
- Not yet tested against the live database with a real signed-in person (no sender, so nobody can sign in). First real
  sign-in should check: loading, rostering, a file upload (SOP attachment and receipt photo), and a cover request.

## Waiting on Tim
- The app password for the test sender, typed by Tim into Supabase as the secret SMTP_PASS (prompt raised 9 Dec; check
  it landed). Then Tim does the first real sign-in, using one of his own two login addresses.
- Later, for release: a roster address on the church's own domain, set up properly (see Gotchas).
- He is checking: who leads each group, and who is the new vetting agent now the previous one has left. The Police vetting
  service also needs the church's representative changed.
- Link the 32 vetting records to people (Vetting page, one tap each), and add the children's workers who are not in People yet.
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
- 9 Dec 2026: "[the secretary] is writing up some additional sops. we will need the ability to add and remove sops,
  groups, etc... build it on dunnerstunner, but ready to port over to a new domain. make it able to be a downloadable app".
- 9 Dec 2026: emails should come from Tim's own Cornerstone address.
- 9 Dec 2026: named the treasurer and the treasurer's official address; the secretary "will do the sops, although i am
  happy to step in where needed".
- 9 Dec 2026: "Don't send out to anyone right now. Save it for release." No sender is to be set up and no email of any
  kind is to go out until Tim says release.
- 9 Dec 2026: "can we release with just me accessing? I don't want everyone trying it out until it is functional and
  workable. Until we have roster email added in the cornerstonecity domain, can we test with another email?" So: Tim-only
  access for now, a temporary test sender, and a church-domain roster address before everyone is let in.
- 9 Dec 2026: the temporary test sender is his agency Google address ("Yes"). Set in private.settings (mail_from,
  smtp_user), with replies going to his Cornerstone address. To be swapped for the church-domain roster address at release.
- 9 Dec 2026: treasurer business goes to the official treasurer address (the treasurer's own address was removed as a login).
- Not decided by Tim (builder's defaults, change freely): leaders see vetting as current, due or lapsed only; receipts are
  seen only by their owner, the treasurer and the webmaster; the vetting SOP is admins only; the Xero SOP is finance team
  only.

## Next in the queue
1. Tim-only testing: test sender set up (waiting on Tim), his first real sign-in, then fix what he finds. Roster
   emails stay off (emails_on false), so nothing he does in testing emails anyone.
   At release: church-domain roster sender, signin_who to 'everyone', then emails_on true only on his say-so, since that
   emails the whole team.
2. Tim's answers loaded in (leaders, vetting agent, vetting links, the secretary's login).
3. The secretary's new SOPs (she can add them herself once she can sign in).
4. Retire /music, move site_url to the hub.
5. A domain of its own when Tim has one (see README, "Moving to a new domain").

## Gotchas
- The church's email is on Microsoft 365. The mail function's password route is Gmail-shaped (port 465), and Microsoft
  turns off password sending (SMTP AUTH basic) by default for existing accounts at the end of December 2026, so do not
  build on the church mailbox's password. To send from the church's own domain, use a sending service with the domain
  verified, which needs DNS records added by whoever runs the church's domain.
- The only connected Resend account belongs to DwellHub. Do not use it for the church.
- Secrets: the Supabase tool create_edge_function_secret has Tim type the value into Supabase himself, so no password or
  key ever goes through a chat. Use it; never ask him to paste one. Confirmation prompts were auto-cancelled when he was
  on the phone app, so raise it when he is at his computer.
- The database tool asks Tim to confirm any statement with DROP in it, and the prompt can vanish unseen. Change rules with
  ALTER POLICY and keep migrations additive.
- A group's own dated event is a services row with group_id set and kind 'special' (the kind check was left alone).
- People are stored by first name, the vetting list by full name. Never auto-match them: two different people can share
  a first name.
- The mail function is shared with /music. A sign-in request with no site gets the first address in site_urls, which must
  stay the music page until it is retired.
- GitHub Pages serves main, so a push is a publish, and every file here (this one included) is readable on the site.
  Fetch and rebase first: the portal's builder pushes to main too.
- No personal data in the repo. SOP text, vetting names and dates go straight into the database.
