# Dunedin Sales Report: the walled public report with its permalink

Technical notes for the build. The only plan is Tim's central build plan (request row "Self-serve area report", widened 17 Dec 2026,
with "General suburb reports"). Storyboard Tim approved (17 Dec 2026, 1:19pm and 1:20pm): https://claude.ai/artifact/2CVxSE87FjfNBAbfWsYFgX.
Build go-ahead: Tim, 18 Dec 2026, 9:10am NZDT, "getting the Dunedin Sales Report built with a permalink would be good next".
No client, lead or buyer details ever go in this repository: tests use made-up people and addresses only.

## What Tim decided (his answers, 17 Dec 2026)
1. No request to REINZ: a walled report is normal agent practice (his ruling).
2. The wall replaces "open to anyone with the link".
3. The wall asks first name, last name, email and mobile; the report link is emailed, which proves the email. Mobile: shape only.
4. A light progressive wall: an open teaser with city figures only (no address, no price, no photo); the wall unlocks the whole report;
   then two optional steps (their address and timing; "Ask Tim to call me"). The report is never held back for the optional steps.
5. Each sign-up is ONE person (matched on email or mobile, never a double) plus a lead marked as from the sales report, staying in
   Leads until Tim's own "I've connected" (his 6 Dec rule). Nothing goes to LockedOn or ActivePipe by itself.
6. One public address on the portal; the printed QR code and his own website point to it. Contact is his phone and business email,
   from site_profile (never typed into code). No booking link.
7. The Claude pages (Brighton, Pine Hill suburbs, 309 Pine Hill Road) stay as they are and are not built into the portal. The
   "Dunedin suburb reports" Claude page is retired when this goes live.

## The report itself (what the walled page shows)
The same content as the "Dunedin suburb reports" Claude page, read live from the Sales library (never a copy):
- a suburb picker with a link per suburb (#suburb-name, e.g. #saint-clair, #pine-hill-suburbs); Liberton, Dalmore and Pine Hill open
  as one area, "Pine Hill suburbs" (joined suburbs as the appraisal joins them, where that fits);
- per suburb: sales in the past 12 months, home median, median days to sell, the Dunedin home median beside it; a chart of every sale
  (Charts engine); tiles for the chosen sales (recent newest first, or a price band lowest to highest) with the library's photos
  (Photo viewer); a table by bedrooms; the full list;
- facts only: no judgement of any home, agent or price; no value for anyone's home; no named recipient. Homes only (Tim's 30 Nov rule),
  farms and sales marked "leave out" left out, one spelling per suburb ("Saint", never "St").
- the Botanical gardens header and the review Tim chose for the Claude page come from his existing header library and reviews.

## The door
Like the offer-public function (fn/offer_public_handler.ts): people with no account never reach a table; one edge function is the
only door, with rate limits by network and by email, a hidden honeypot field and a minimum fill time, and every field bounded.
- open: the teaser (city figures, suburbs and their sale counts). No address, price or photo.
- signup: checks and records the sign-up (pending), and emails the person their own report link through the one email sender, in
  Tim's voice (Email wording). Repeat sign-ups with the same email send the same link again, within the limits.
- report: with the person's own link token, the whole report; the first open marks the email as proven and makes (or joins) the
  person and the lead. The link keeps working, so they can come back.
- more: with the token, the optional steps (address and timing; "Ask Tim to call me"), saved onto the same person and lead.
Tim gets one email for each "Ask Tim to call me"; the lead shows on Needs you.

## Records (data-backbone)
- Person: crm_contacts through the existing person matching (lead_person_join / person_find), relationship lead; email and mobile
  as given methods; never a second person for a known email or mobile.
- Lead: leads, came_from naming the sales report and where they came in (print QR or online, from a tag on the link). A buyer-style
  lead with no property until they give an address; their address becomes a profile-only property on that person.
- The sign-up itself (pending email, token hash, consent and its date and wording, optional answers, rate-limit marks): one small new
  table only if no existing record can hold it; add its row to the Records map first.
- Consent: the market update tick starts empty; its yes, date and the exact words shown are kept.
- Every email sent is in the email log.

## Review path
Takes strangers' details on a public page, writes People and Leads, sends email: high effort, full independent review (again after
any fix), a practice run on live that leaves nothing behind with Tim's "ready", the whole suite on the final commit, pictures at phone
width, and Tim's own "put it live". The function is deployed pinned to the commit.

## As built (17 Dec 2026, branch claude/project-thread-lo9nla; nothing applied or deployed)
- The page: `sales-report/index.html`, built by build.py from `onboarding/src/sales-report.html` and `sales-report.js`. One file with
  its own styles and script (the shared theme, Charts and Photo viewer code inlined), the site's own fonts, no portal bundle and no
  offline helper. About 30 KB to download.
- The permalink: https://portal.dunnerstunner.co.nz/sales-report/ (the page's canonical address). It works today at
  https://packages.dunnerstunner.co.nz/sales-report/. The portal shell (404.html) sends any `/sales-report/` or `/portal/sales-report/`
  address to the page, keeping `?from=` and the link, so the portal address works once the new 404.html is in the portal repository;
  copying `sales-report/index.html` there too makes it load directly. A plain folder path keeps working if the site and portal later
  share one domain. Tags: `?from=print` (or `print-...`) counts as the printed QR code, anything else as online with its tag.
- The door: `fn/sales_report_handler.ts` and `fn/sales_report.ts`, deployed as `sales-report` with JWT checking off (like offer-public),
  pinned to the pushed commit. Emails: the person's link (kind sales_report_link) and Tim's "Ask Tim to call me" (sales_report_call),
  both through sendMail and logged.
- The database: migration 068 (see 000_schema_reference.md). report_signups needs its row in the central plan's Records map before
  it goes live.
- To go live, in order: independent review; practice run of 068 on live inside a rollback block (tests/sales-report-rollback.sql
  takes the same text); apply 068; deploy `sales-report` pinned to the commit; copy the page and 404.html to the portal repository.
- Not done: no og:image for Facebook previews yet (needs a picture Tim chooses); the page may be indexed by search engines.

## After the independent review (17 Dec 2026, same branch; still nothing applied or deployed)
- A sign-up is joined to someone on record by mobile only when that record has a real name and the name fits, and then always with a
  question for Tim on the lead ("Joined to ... by their mobile only. Is this them?": "Yes, it's them" or "Not them", which makes them a
  new person with that lead). A record with no name is never joined: a new person and a "Same person?" question, as elsewhere.
- The market update tick is kept on the sign-up and given to the person only when they open their link: never from a join by mobile
  alone until Tim says it is them, never over an opt-out, never onto anyone marked do not contact (a line in the lead's notes instead).
  Signing up again with the same email only sends the link again: it never changes the name, mobile or tick first given.
- Limits count an IPv6 caller by its /64 (offer-public is unchanged). At most 100 sign-ups a day across the site; the first refusal of
  a day emails Tim once (kind sales_report_cap, through the one sender, so it is in the email log).
- Check after deploy, as OFFERS-PLAN.md does for offer-public: send a request with a made-up X-Forwarded-For and a made-up
  cf-connecting-ip, and make sure the rate-limit marks record the real network. If cf-connecting-ip can be set by the caller on
  Supabase's edge, the per-network limits must not trust it.
- An address already on Tim's records is never joined and nobody is made its owner: the lead says "Gave the address ..., already on
  your leads".
- The teaser and report figures come from a small cache, rebuilt at most every five minutes, so a correction in the Sales library shows
  within five minutes.
- A sign-up never opened is deleted 30 days after its last email. A lead made from a sign-up is never made again.
- The page: names typed on an iPhone (O'Neill with a curly apostrophe, a non-breaking hyphen) work; a fault says "Something went wrong.
  Please try again." and keeps the link; a page left open over 12 hours gets a fresh form stamp before it sends; "Not you? Forget this
  link on this device" on the report.
- Left for Tim (library data, finding 12): suburb spellings such as Mt Cargill, a "Dunedin" suburb, and an investment block counted as
  a home.
