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

## Built, 25 December 2026 (branch only: nothing is live, and migration 100 is not applied)
- Lock: `src/lock-core.js` (built into index.html and portal.js, and loaded by quiet/index.html), hooks in app.js ("portal security (100)").
  Code: the same file's code form, `viewCode`, `lkCode`, and quiet/ql.js. Settings: portal `settings/security` (`viewSecurity`), linked from
  Home, and from Home on packages. Database: `100_portal_security.sql` and its undo.
- Choices the brief left open:
  - Quiet List page: the lock covers there too if this browser has one, but is not offered there.
  - "Not now" lasts for the visit: this tab, and others opened within 20 minutes.
  - Changing the PIN asks for the present one. A fresh sign-in by email counts as an unlock.
  - A code device can be removed only while three or more are on, so two always stay.
  - The numbers are tried against each of his devices, the last one used first, and checked at the sixth number.
  - Lock now covers every open tab of the address. While a lock is set, a hidden tab is blanked, for the phone's app switcher.
  - A browser question ("Delete this?") answered after 20 minutes counts as No, because the browser's own box can't be covered.
  - A last-touched time that is missing or ahead of the clock counts as time up.
- After the first independent review (25 December 2026):
  - Typing a code on one device ends every sign-in on the account that hasn't given one. A device waiting at the code page then goes to the
    sign-in page, says why, and keeps everything waiting on it (`isEnded`, `ended`, `lkEnded`). Sign out at the code page clears nothing either.
    So: finish one device, link and code, before opening the link on the next.
  - Packages: a signer's turn holds the lock while it draws itself again (`LK_TURN`); a pad holds it only until another page opens (`LK_PAD`);
    a signed agreement opened to read doesn't hold it.
  - The PIN stays open while the device's own prompt is up, and the prompt has our own time limit. A click with no touch before it works.
  - Work refused because his sign-in ended while it was on its way (a photo, a first visit) waits for the next sign-in and then sends (`LK_MINE`).
  - Typing or a long touch under way when the cover comes up is never a try at the PIN; nothing is pressed while a PIN is being checked.
  - The Quiet List's visitors download lock-core.js (one small file from the same address); it makes no call and shows nothing to them.
  - Later, not here: reads of many rows ask is_agent() once a row; `(select is_agent())` in the policies would ask once.
- Known limits: the words of a browser question stay on the screen while it is open. Show the campaign and an appraisal being presented are not
  "someone is signing": they cover after 20 untouched minutes. A lost PIN needs signal. Nothing covers the wellbeing app.
- Before the code is turned on, check:
  - App codes (TOTP) are allowed for enrolling and verifying in the project's Auth settings.
  - The wellbeing app checks is_agent and has no code page of its own: after the code is on, sign in at the portal or packages first in
    that browser. If it is opened at another address, it needs a code page before the code is turned on.
  - The Asus: sign in with the code, then run START in SALES-UPDATE-RUN.md's order. "Agent only" there means the code is due.
- If both code devices are lost: a factor can only be taken off in the Supabase dashboard (Authentication, Users), by Tim.
