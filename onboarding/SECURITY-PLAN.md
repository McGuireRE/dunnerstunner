# Portal security (P3): the lock, the sign-in code, tighter helper functions

Technical notes. The central build plan is the authority. Tim, 25 December 2026, 7:55am NZDT, tapped "Build it, all as
recommended" on "Build the portal lock and sign-in code as drawn?". Not a "ready" and not a "put it live".
Drawing: https://claude.ai/artifact/TwGSLreyMDZVtM3KTyoEFP

His five answers (all as recommended): (1) order of events and look as drawn; (2) fingerprint or face, with a six-number PIN as
the backup; (3) a code from an app on his phone, only when a device signs in; (4) the lock waits while someone is signing on his
device; (5) goes live after the bundles and before the Diary.

Not in this job: saving as you type on every page (waits until the other jobs changing those pages are live).

## A. The lock
- Agent only, on both addresses, wherever Tim is confirmed as the agent. Vendors, buyers, lawyers and readers never see it.
- 20 minutes with no touch, key, scroll or pointer, never sooner. One "last active" time shared by the tabs of one address. Judged by
  the clock, not a running timer: a phone that slept, or a portal opened again later, is covered before any of Tim's data paints.
  It must hold with no signal (060), when the portal opens from the phone.
- A cover, not a sign-out and not a reload. Everything underneath stays as it was: typed text, scroll, drawn signatures, open
  dialogs. Uploads and queued captures carry on. Nothing of Tim's shows: not the page, a toast, the tab title, the lightbox, a print.
  The page below can't be reached by keyboard or screen reader. Focus returns to where it was.
- While a signing or in-person page is up (portalInPerson and its packages equivalent) it waits, and covers once that page is
  left if 20 minutes have already passed. A page Tim only has open is not "someone is signing": keep the existing distinction.
- Unlock: the device's own fingerprint or face (WebAuthn platform authenticator, user verification required, checked on the
  device, credential made for this address), or a six-number PIN. PIN kept only as a salted, slow hash on that device, never sent.
  Five wrong tries in a row (counted across reloads) signs out this device only. That sign-out must NOT clear answers, captures or
  photos waiting on the device, as the normal Sign out button does.
- Set up once on each device: PIN (typed twice), then fingerprint or face offered if the device has one. Offered when the portal opens;
  "Not now" leaves the device without a lock for that visit, and says so. Forgotten PIN: sign in again by email (and code), then set
  a new one. Signing out removes the device's lock settings.
- One settings page, settings/security, linked from Home's settings area: this device's lock (change PIN, add or remove fingerprint
  or face, Lock now) and the sign-in code.
- Say nowhere that it protects against someone technical with the unlocked device. It is a cover.

## B. The sign-in code
- Supabase's own app-code (TOTP) second factor, supabase-js 2.45.4 as loaded today; don't change the library version. No passkey sign-in (experimental).
- Set up on settings/security: scan the square or copy the key, type the six numbers. Then a second device is asked for, because
  there are no recovery codes. Plain words: a free code app, iPhones have one built in, no account needed.
- Supabase's docs: verifying a new factor signs out all other sessions. Say so before he starts, and that every device then signs in
  again, the Asus included, or the Saturday sales update stops.
- Sign-in: email link as now, then a code page whenever the account has a verified factor and the session is not at aal2. On the portal,
  on packages (agent) and on the Quiet List's own page (quiet/ql.js). It comes before is_agent is asked, so Tim never lands on
  "not the agent" and AGENT_MARK is not dropped. Vendors have no factor: their path must not gain a step, a delay or a network call.
- Offline (060) still opens from the phone. Queues refused because a code is due keep everything and send after the code.
- The database enforces it. is_agent(): the email is in agents AND (the token's aal is aal2 OR this user has no verified factor).
  Same signature, language, stability, search_path, owner and grants. So nothing changes on the day the migration goes live; it
  bites once Tim sets up his code. Tokens with an email and no user id (practice blocks) count as having no factor.
- is_agent runs inside row security on every table: measure a large read as the agent before and after on the stand-in.
- Check everything that decides "is this Tim" by another road than is_agent (functions, storage rules, edge functions) and list it.

## C. Tighter helper functions
- Internal helper functions of the Quiet List that no page or edge function calls by name lose execute for public, anon and
  authenticated. Prove for each that nothing calls it directly (quiet/, fn/, onboarding/src, policies, views, invoker functions).
  Functions the page does call as a visitor stay as they are. Keep service_role.

## Database
One additive migration, provisional number 100 until go-live (`100_portal_security.sql`), with a rollback test on the stand-in
and an undo file. No new table expected. Live is READ ONLY for this job.

## Going live (later, each step on Tim's words)
Practice run on his "ready"; then on "put it live": migration, main, no edge function expected. Then, with Tim: set a PIN on each device;
set up the code on two devices; sign in again everywhere, Asus included; check the Sales update's client answers ready.
Undo: remove the factors (needs Tim's say-so), or restore is_agent from the undo file; the page can stay.
