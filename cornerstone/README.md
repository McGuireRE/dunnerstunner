# Cornerstone hub

The whole-church app for Cornerstone, at packages.dunnerstunner.co.nz/cornerstone. It grew out of the music site in
`../music` and uses the same database and logins. It is a Cornerstone project, not part of the agency portal, and shares
nothing with it except the hosting. The music page stays as it is until Tim retires it.

What it does: rosters for every ministry (Sunday duties and each group's own dates), cover requests, how-to guides (SOPs)
shown on the duty they belong to, supplies and receipts, the hall diary, police vetting states, songs, away dates, people.

## Files
- `index.html`, `app.js`: the app. Plain files, no build step. `?demo` opens a made-up church from `demo.js` and saves nothing.
- `config.js`: the only file that names the database. Every other path is relative.
- `sw.js`, `manifest.webmanifest`, icons: make it installable and keep an offline copy of the shell. The app also keeps the
  last loaded roster and guides on the device (cleared on sign-out). Bump `CACHE` in `sw.js` when the file list changes.
- `migrations/`: the exact SQL applied to the Supabase project `cornerstone-music` (`cimksrrmmbtauowrywlh`, Sydney).
  001 and 002 are in `../music/migrations`. Never point this app at the agency database.
- `../music/fn/mail.ts`: the `music-mail` edge function (sign-in links and the email queue), shared with the music page.
  Deployed by a tiny index.ts that imports the file from raw GitHub pinned to a commit SHA, so push first, then deploy.
- `tests/hub.test.js`: walks the demo at phone width as a webmaster, leader, member and treasurer, in light and dark.
  Run `node cornerstone/tests/hub.test.js`. It must pass before anything is pushed.

No personal data in this folder, ever: people, vetting dates, receipts and SOP text live only in the database.

## Who can do what (enforced in the database, Row Level Security on every table)
- Members read the roster, guides, supplies and diary; flag supplies low; lodge their own receipts; ask for and take cover.
- A group leader (`group_leaders`) rosters that group's duties, adds its dates and duties, ticks what people can do, adds
  member-level people (no login), edits its supplies and guides.
- Admins run everything except vetting dates and other people's receipts. Only the webmaster changes a webmaster or
  names the vetting agent.
- Church jobs (`offices`): treasurer (sees and settles all receipts), vetting_agent (sees and records vetting dates),
  sop_editor (edits any guide), hall_bookings (runs the diary).
- A duty marked `needs_vetting` only accepts people whose vetting covers that date. A trigger on `slots` enforces it for
  everyone, including swaps and admins. Leaders see current, due or lapsed, never dates.
- Removing a group, duty, guide, place or supply item switches it off (`active = false`); history is kept.
- A group's own dated event is a `services` row with `group_id` set (kind 'special').

## Moving to a new domain
1. Copy this folder to the new host. Nothing in it names the old address.
2. In the database, add the new address (with its trailing slash) to `private.settings` key `site_urls`, and set
   `site_url` to it so reminder emails link there. The mail function reads the list, so it needs no change.
3. Moving to a different database as well: change `config.js`, run the migrations in order, deploy the mail function.

## Still off
Emails and real sign-in stay off until a sender is set (secrets MAIL_FROM plus RESEND_API_KEY, or SMTP_USER and SMTP_PASS)
and `private.settings.emails_on` is 'true'.

NZ English, no em dashes, phone first: no sideways scroll at 390 px. Light and dark.
