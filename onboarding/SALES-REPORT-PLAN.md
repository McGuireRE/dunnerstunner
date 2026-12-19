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
- To go live, in order: independent review; practice run of 068 on live inside a rollback block (tests/sales-report-practice.sql, built
  by `node onboarding/tests/sales-report-rollback.js` from tests/sales-report-rollback.sql and the final 068 text); apply 068; deploy `sales-report` pinned to the commit; the cf-connecting-ip spoof check (below) BEFORE the
  page is announced anywhere; copy the page and 404.html to the portal repository; then the QR code, newsletter and website link.
- Not done: no og:image for Facebook previews yet (needs a picture Tim chooses); the page may be indexed by search engines.

## After the independent review (17 Dec 2026, same branch; still nothing applied or deployed)
(The first two points below, the join by mobile and the tick given at an open, were replaced after the second review: see the next
section.)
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

## After the second independent review (17 Dec 2026, same branch; still nothing applied or deployed)
- No join by mobile (decided in the thread, being confirmed with Tim). A sign-up is joined to someone already on record ONLY by its
  email, which opening the emailed link proves (person_find's email rule, as everywhere else). When the mobile or the name matches
  someone else, the sign-up becomes a NEW person and the lead carries the ordinary "Same person?" question (lead_possible_same); Tim's
  existing "Same person" joins them in one tap. Nothing is written to the other record (no email, owner link, want, consent or
  connected mark) until he does. So there is no "Joined by mobile only" question, no "Is this them?", no "Not them" and no
  agent_report_unjoin, and person_links is not changed. Item 5 of Tim's answers ("matched on email or mobile") reads "matched on the
  proven email; a shared mobile is flagged for Tim" once he confirms.
- The market update consent: the form's tick only records that they would like it (wants_update), because anyone can type someone
  else's email into the form. The consent itself is a button on the report, which only the person's own emailed link reaches: "Yes,
  send me Tim's monthly Dunedin market update", with "By email, once a month. Unsubscribe any time." under it. Their tap goes through
  the door's "more" with their token, and is kept with the time and those exact words; the person is marked opted in. Ticking the form
  only puts the question first on the report. Opening the report, or signing up again, never changes consent. An opt-out is never
  changed and do not contact is never touched: a line in the lead's notes for Tim instead.
- Limits: at most 10 sign-ups a network a day (was 20), still 5 in 10 minutes and 100 a day across the site. The site cap is a
  shut-down risk if someone uses many networks; the checks below come first.
- GO-LIVE STEP, before the page is announced (QR code, newsletter, website): after deploy, send requests with a made-up
  X-Forwarded-For and a made-up cf-connecting-ip, and make sure the rate-limit marks record the real network (as OFFERS-PLAN.md does for
  offer-public). If cf-connecting-ip can be set by the caller, the per-network limits must not trust it before going live. If abuse
  appears once it is live, the switch-on fallback is Cloudflare Turnstile on the form (not built).
- The form always waits until 3.5 seconds after its stamp arrived before it sends, so a phone's autofill never trips the door's
  3 second robot check.
- The teaser reads only the cache's figures, never its rows. Old rate-limit marks are pruned when the page opens as well as at
  sign-up. "Ask Tim to call me" on a lead Tim has closed (or made a file) makes no step; his email still goes. A mobile from overseas
  is taken when it starts with + and a country code (its shape only).
- For Tim (left as it is): an address given on the report is matched to his records by lead_property_for, the shared engine, which
  matches the address exactly as typed (after tidying). "12 Smith St" and "12 Smith Street, Mornington" may not be seen as the same
  place, so a sign-up's address can become a new profile-only place beside one he already has. Changing that is a change to the shared
  engine for every lead, not this report.
- For Tim (shared engine, not changed): when he joins two records with "Same person", the market update yes stays on the record that
  is archived (the join moves the lead, its people, steps and wants, but not marketing consent). The sign-up keeps the yes with its
  time and words on the lead's "From the sales report", so he can see it.

## After the third independent review (17 December 2026, same branch; still nothing applied or deployed)
- The market update yes and the owner link from a given address go to the sign-up's own person (the one its proven email made or
  found), never to the lead's "connect with first" person, whom Tim can change. When that person is archived, or Tim has taken them off
  the lead, no one is changed and a line goes in the lead's notes for Tim.
- One strict email shape on the page, the door, the database function and the table's own check (no comma, semicolon, space, angle
  bracket, quote, bracket, colon or backslash, and a real ending such as .co.nz). The door refuses those characters before the database
  is asked, so one inbox can no longer get many sign-ups by adding a comma.
- A sign-up joined to someone on record by the proven email never adds the typed mobile to their record (anyone can type someone else's
  email): "Gave the mobile ... on the form." goes in the lead's own words for Tim, once, and not at all when their record already has
  that number. A new person still gets the mobile.
- Limits: beside the /64, an IPv6 caller's /48 is a second daily key for sign-ups: 20 a /48 a day (robots' tries counted). IPv4 has no
  second key. Only this report's door; offer-public is unchanged.
- The link email says "Hi there" when the first name has a dot followed by a letter (it could read as a web address) or is over 20
  characters.
- An address given on the report reshapes the lead (seller lead at a new place, them its owner) only while Tim has not connected with
  them; after that it stays in their words. The lead's place words are filled only when empty.

## After the fourth independent review (17 December 2026, same branch; still nothing applied or deployed)
- The proof of the email is the first open of the emailed link. A mail scanner that opens links and runs the page's script could make
  that open: the worst case is a person and a lead Tim didn't need (he can close it). It never gives consent: the market update yes
  is only ever their own tap on the button on the report.
- Their timing is always in the lead's words. On a seller lead it is also the goal's want, which the existing qa_from_profile trigger
  turns into a timing answer for that want's person, so the want is written only for the sign-up's own person, while they are one of
  the lead's people and the lead is open, not a file and not yet connected. A want already on the goal is changed only when it is
  theirs. So a person Tim marks to connect with first (a partner, say) never gets a want or a timing answer from someone else's form.
- The "Call them" step (from "Ask Tim to call me") stays on the lead and names its person to connect with first: it is Tim's own task
  on the lead, not something recorded about a person, so it follows whoever he has chosen to call.
- After Tim's own "Same person" join (which archives the sign-up's person and copies their email to the record he keeps), a later yes or
  address goes to the kept record on the lead that holds the proven email, and the sign-up points at that record from then on. Only when
  no such record is on the lead does no one change, with a line in the lead's notes: "their record was joined or removed, so no one was
  changed". A yes given BEFORE the join still stays on the archived record (the shared join engine, unchanged; see the second review's
  note), kept on the sign-up with its time and words.
- The yes is also not put on the person (a line in the lead's notes for Tim instead) when their email on their record was unsubscribed
  or has bounced before, or their record is not active (inactive, deceased, archived, as well as do not contact). The sign-up keeps
  their yes with its time and words, so Tim can see it.
- Tim's "Ask Tim to call me" email says what happened: "They are on Needs you, with the call as their next step" only when a step was
  made (otherwise "No step was made, because you have closed this lead or made it a file"), and "They are a lead until you tap I've
  connected" only when he hasn't (otherwise "You have already connected with them").
- The page reads a broken link after the # (such as #%) as no suburb instead of stopping with an error.
- The live practice run reads tests/sales-report-practice.sql, the block built from the final 068 text (regenerate it after any change
  to 068 or the rollback test).

## After the fifth independent review (17 December 2026, same branch; still nothing applied or deployed)
- The practice run would have stopped on live: it removed one of its own invented sales at the end, and live keeps every sale unless
  Tim himself removes it (a guard on the sales). It now marks that sale "leave out" instead, as Tim's own "leave out" does. The local
  stand-in now has live's guards on the sales, corrections, suburb groups and header clips, copied exactly, so a refusal like that shows
  in local testing first.
- The practice run checks first that the signing guard is exactly the one expected, and stops at once if not.
- A shared household email: after Tim's "Same person" join, a later yes goes only to the record that join kept (the archived record
  says which), never to a partner on the lead who happens to use the same email, even the one Tim calls first. A record archived by hand
  (no join), or a join that leads nowhere on the lead, changes no one and Tim gets the line in the notes.
- The yes is also refused (a line for Tim) when the email was unsubscribed or bounced on any record that has it, or when it is no
  longer on their own record.
- When their record is not active (deceased, inactive, do not contact) or no longer has the email, the line for Tim says "Check who is
  using this email." rather than "Check with them."
- The optional steps take the person before the lead, as the "Same person" join does. (Sixth review: that alone did not stop the two
  deadlocking, because the join starts on the lead's own link row, which the steps took last; see below.)

## After the sixth independent review (18 December 2026, same branch; still nothing applied or deployed)
(The lock order in the first four points below was wrong and has been replaced: the seventh review found it deadlocked with Tim's
lead screens and his "I've connected", and that the visitor was the one stopped each time. See the next section. Kept as the record
of what was done and claimed.)
- Tim's "Same person" tap and a visitor's optional steps (their yes, address or timing) on the same lead at the same moment could
  deadlock: the tap takes the lead's link row first and the person next, the steps took the person first and the link row last. A
  reviewer saw "deadlock detected". The steps were changed to take the lead's link rows first (any with a "Same person?" question
  first), then the person, then the lead. That fixed "Same person" only: Tim's lead screens (changing who to connect with first,
  adding someone to connect with first, taking someone off, using another record of the place) and "I've connected" take the lead
  first, so against them this order deadlocked instead.
- Why a question first, not plain id order: the tap starts on the row with the question and then changes the person's other row on
  the same lead, so plain id order still deadlocked whenever that other row's id sorted first (ids are random: about half the leads).
- It said a lead with two "Same person?" questions was a case the sales report never makes. That was not right: Tim himself puts a
  second question on a lead when he adds someone who may already be on record (agent_lead_people_add, or another owner). Since the
  seventh review no order is relied on, so this needs no special case.
- The check was tests/sales-report-race.js, run by hand on the local stand-in: Tim's "Same person" only, Tim first (3 pairs) and the
  visitor first (3 pairs), no deadlock, with two controls that deadlocked. It did not try Tim's other taps on the lead, which is how
  the deadlocks above were missed. The test runner's check of the statement order was a text check only.
- The rollback test now also checks the yes following the join's pointer: two joins in a row (the yes on the last record kept, the
  sign-up repointed there), five in a row (the same), six in a row (stops after 5: no one changed, a line for Tim), a pointer that
  loops back (no one changed, a line for Tim), and a record kept that is marked inactive (no one changed, the sign-up repointed,
  "Check who is using this email."). A version allowing 6 was tried and the six-in-a-row check failed, as it should.
- The schema reference now says the stand-in matches live in every function and trigger the block reaches (it differs in a few it
  never reaches, the storage triggers and the agents table), not that it matches live throughout.
- tests/sales-report-practice.sql rebuilt from the final 068 and rollback test; run on the local stand-in: all checks passed, nothing
  left behind.

## After the seventh independent review (18 December 2026, same branch; still nothing applied or deployed)
- The sixth review's fix was wrong. A reviewer showed that a visitor's optional steps (their yes, address, timing and "Ask Tim to
  call me") deadlocked with Tim changing who to connect with first, adding someone to connect with first, and (by the same order)
  taking someone off the lead, using another record of the place and tapping "I've connected". Each time the database stopped the
  visitor's side, so their answers, and Tim's call email, were lost. Tim's taps do not all take the rows in one order ("Same person"
  starts on the lead's link row; the lead screens and "I've connected" start on the lead), so no fixed order in the steps could agree
  with all of them.
- What the steps do now: after the sign-up's own row, they take every row of Tim's they will change (the lead, its people and their
  link rows, its open step, its want, the sign-up's person and any record a "Same person" join kept, and the lead's person to call and
  its place, so they can't be removed meanwhile) all at once, without waiting. If any one is in use, they let go of all of them, pause a moment and try again,
  up to 8 tries (at most about 2.4 seconds of pauses). So they never sit holding one of Tim's rows while waiting for another: whichever
  side takes the rows first finishes first, and the other goes ahead straight after. If Tim's side is still busy after the last try,
  nothing of their answers is kept and the page is told "busy".
- The first open of the emailed link (which makes or finds the person and the lead) had the same kind of problem: with a person found
  by their email who already has an open sales report lead, it could deadlock with Tim adding someone with that same email to that
  lead (a household email). It now takes the person, their email's record and that lead the same way, inside the same kind of retry.
- The page: on "busy" it quietly tries once more after a moment and nearly always goes through. If it is still busy it says "That
  didn't go through because it was busy for a moment. Please try again.", with the address and timing still on the form (and the
  button ready again), or, for opening the report, with its Try again button and the link kept. The door passes "busy" on as it is.
- A lead can have more than one "Same person?" question: Tim himself puts one on when he adds someone who may already be on record.
  The new way needs no special case for that.
- Checked against every function on live that changes or locks leads, the people on a lead, their link rows, people or steps (listed
  from live with a read-only query and matched against the stand-in; two differ from the stand-in in comments only; the eighth review
  added that live also has agent_fv_fact, whose code differs from the stand-in's, and seven functions the stand-in lacks
  (agent_appraisal_create, agent_appraisal_send, agent_council_accept, agent_council_cached, agent_council_remove, agent_end_agency,
  agent_inspection_resolve), all writing only properties and none touching leads, the people on a lead, link rows, people or steps): the steps and the
  first open never wait on any of them while holding one of Tim's rows. The other door functions (open, sign-up, photos, the email
  record) touch only the sign-ups, the cache and the rate-limit marks, which none of Tim's taps lock.
- The proof is tests/sales-report-race.js, run by hand on the local stand-in (two real sessions on the same lead at the same moment).
  Run four times on 18 December 2026 (the last on the final 068; the first three differed from it in comments only), the same each time: Tim's "Same person", changing who to connect with first, adding someone to
  connect with first, taking a partner off, using another record of the place and "I've connected", each against the steps, and Tim
  adding a household partner against the first open: Tim first and the visitor first, 14 pairs, no deadlock, no error, both sides'
  changes there afterwards, the second always finishing just after the first. Tim holding the lead 3.5 seconds: the visitor told
  "busy" after about 2.2 to 2.4 seconds (eighth review: those times count from the start of the pair, so they include the race test's
  0.3 s offset; the visitor's own wait was about 2.0 to 2.2 seconds) with nothing kept, then the same steps (and the same first open) went through. The controls,
  copies with the earlier lock statements (the sixth review's, the fifth review's, plain id order, and the first open as it was),
  deadlocked in all 9 pairings, the visitor's side stopped each time, so the test does see a deadlock when there is one.
- The rollback test and the test runner check the statements are written this way. That is a text check only; the race test is the
  proof.
- tests/sales-report-practice.sql rebuilt from the final 068 and rollback test; run on the local stand-in: all checks passed, nothing
  left behind.

## After the eighth independent review (18 December 2026, same branch; still nothing applied or deployed)
The review said the job can go to the practice run, with these items, fixed now so the file that is practised is the one that goes
live.
- The first open of the emailed link chose the person by their email from a read taken before it held that person. If Tim archived
  that person, or took the email off them, in that moment, the sign-up could still be joined to them. Now, once the person and their
  email are held, the choice is checked again (not archived, still has the email, and person_find, asked again, still chooses them).
  If anything changed, it counts as busy: everything from that try is undone and the next try chooses afresh (a new person if no one
  on record fits any more). Tested in the race test: Tim archiving the person, and Tim taking the email off them, each landing in that
  moment (made wide in the scratch copy with a 0.6 s pause after person_find's read): each time a new person was made and the record
  Tim changed got no lead. A control copy without the new check joined the archived record, so the test sees the problem.
- The first open's look for their open sales report lead could, in a rare moment, drop a lead Tim had just changed and then make a
  second one. Now it reads the lead's id first, then takes that lead by its id without waiting and checks it again (open, not a file,
  a sales report lead, this person's), then checks it is still the newest. If it is not, that counts as busy and the next try looks
  again, so a lead that drops out never leads to a second lead in the same try. Tested in the race test (a scratch copy pausing 0.6 s
  after reading the id): Tim closing the lead in that moment gave one new open lead and no second; Tim closing and reopening it in
  that moment kept the same lead, with no new one.
- The visitor's timing could write over a timeframe Tim set himself when his words were one of the report's three ("Next 6 months",
  "6 to 12 months", "Keeping an eye on things"). Now the report marks the timeframe it writes as its own (in the want's criteria, a
  field a seller want does not otherwise use and nothing shows). Tim's own want screen clears that mark whenever he saves, and it is
  the only thing besides the report that writes a lead's timeframe (checked on the stand-in, and the same seven functions compared
  with live by a read-only query: identical). The report changes the timeframe only when it is empty or still the words it last
  wrote. Rollback test: the report's own earlier timeframe is changed by a later answer; Tim sets "6 to 12 months" on his want screen,
  the visitor then answers "soon": Tim's "6 to 12 months" stays (and his timing answer), "soon" goes in the lead's words; a timeframe
  Tim leaves empty is filled by the next answer. Run against 879cbca's 068, the "Tim's value stays" check failed, as it should.
- Wording: the schema reference now also says lead_person_join can move a person's own want onto the lead, only inside "Same
  person" (agent_person_link_resolve), behind a link row of the lead that the steps already hold. The busy times in the seventh
  section (about 2.2 to 2.4 s) count from the start of each pair, so include the race test's 0.3 s offset: the visitor's own wait is
  about 2.0 to 2.2 s. The seventh section's list of functions checked against live now notes agent_fv_fact (its code differs from the
  stand-in's) and the seven live functions the stand-in lacks (agent_appraisal_create, agent_appraisal_send, agent_council_accept,
  agent_council_cached, agent_council_remove, agent_end_agency, agent_inspection_resolve): all write only properties, none touches
  leads, the people on a lead, link rows, people or steps (from the review; not checked again here). An oddly split comment sentence
  in 068 is mended, and 068's head now says how Tim's timeframe is kept, which is now true.
- Also from the review, noted and left as it is: if Tim deletes a lead or a person that a sign-up points at while that sign-up's steps
  are in their retry loop, his delete can wait up to about 2.4 s for them. That is a short wait, not a deadlock.
- The race test, run twice on the final 068 (local stand-in, 18 December 2026), the same both times: the 14 pairs of the seventh
  review fine (no deadlock, no error, both sides' changes there), the two busy cases answered "busy" (about 2.3 s from the pair's
  start) with nothing kept and then went through, the 9 controls deadlocked, and the 5 new cases above as described.
- tests/sales-report-practice.sql rebuilt from the final 068 and rollback test; run on the local stand-in: "ROLLBACK all checks
  passed", nothing left behind. The test runner's checks for these are text checks only; the race and rollback tests are the proof.

## Follow-up (19 Dec 2026)
Tim's storyboard of 18 December (report-follow-up), approved "1 yes 2 yes 3 yes 4 yes" (18 December 7:42pm, 19 December 12:41pm) and
"build it" (19 December 12:37pm). Branch claude/project-thread-a1z05v. Written and tested locally only; nothing applied or deployed.
What was built:
- Leads gains a "Sales report" chip (shown once there is a sales report lead or a waiting sign-up): its leads, then the sign-ups never
  opened as dashed "Waiting to open" rows (name as typed, when, printed QR code or online, "Not proven yet", the day it goes), then
  "Where people look from" (lives-in suburb to looked-at suburb, last 90 days, simple bars; a tap on a line shows who, each a link to
  the lead). Every sales report lead, on any chip, shows "Lives in <suburb>, looking at <suburbs>" ("Saint", never "St").
- The lead's "From the sales report" shows Lives in, and, once Relab has been looked at, the finds to tick ("This one" or "None of
  these"), once. A ticked home, when they typed no address, goes through this report's own address path (a NEW profile-only place, them
  its owner, the lead a seller lead there; an address already on his records is never joined, a line in his notes instead). The address
  they typed always wins; when Relab's ticked home differs: "Relab shows a different home: ...". Nothing found, or None of these, and
  no address typed: "Not an owner on Relab".
- Relab is looked up once per person, by Claude in Tim's Chrome (onboarding/REPORT-RELAB-RUN.md), only for sign-ups that were opened.
  Marked not yet run: Relab's owner search has not been seen, and its two reading scripts are written on the watched first run (with
  a structure-only look at the page: tags, roles, class names and counts, never any words or names from it), then committed to the run
  note and reviewed before any unwatched run.
- The follow-up trail, as reminders (the lead's one open step, on Needs you as any due step): "Call <first name>" due a day after the
  lead is made, then "Week check" 7 days after the sign-up, then "Month check" 30 days after, each made when Tim ticks the one before.
  Movable with the step editing. It stops when he taps "I've connected" or closes the lead, or the lead becomes a file (the open trail
  step is ticked done as the tap ends). "Ask Tim to call me" brings the trail's step forward (one open step).
- Where they live, read from the address they typed: the suburb is never the city, region, country or postcode ("12 Sample Street,
  Mosgiel, Dunedin 9024" is Mosgiel); typed with no commas, the end of the address is matched against the suburbs in his Sales library
  ("12 sample street mosgiel" is Mosgiel). "Relab shows a different home" only when it really is a different home: St and Street, Rd
  and Road and the like, capitals, commas, the city and the postcode don't count as differences.
- The database: migration 069 (see 000_schema_reference.md): columns on report_signups only, no new table.
What it does not do: no new emails (only the monthly update to those who tapped yes, as before); nothing to LockedOn or ActivePipe;
leads stay leads until "I've connected"; no person or lead from a sign-up never opened; no daily sweep of Relab and no area search; no
scheduled task made or changed; the public report page and the sales-report edge function are unchanged (nothing to copy to
McGuireRE/portal). The sign-ups already opened on live (two on 19 December) get the trail's first step when 069 is applied, "Call
<first name>" due the next day, once, on each lead that is open, not a file, not connected and has no open step; they are also listed
for the first Relab run.
After the independent review of the follow-up (19 December 2026, same branch; still nothing applied or deployed):
- No new deadlock with the "Same person" join: the trail's stop now runs as Tim's tap ends and never waits for a step another tap holds
  (it tries again for about 2 seconds, and a tap that changed the step closes it as it ends if the lead is by then closed, a file or
  connected); the week and month checks never wait either (a person or place someone else is holding at that moment is left off the
  new step, which still sits on the lead). The live join itself is unchanged. Race test: tests/report-follow-up-race.js (the join
  against "I've connected" and against ticking the step on another lead of the same person, both ways round, with controls showing the
  old triggers deadlock).
- The suburb of a typed address, and the "different home" note, as above.
- The trail starts once for the sign-ups already opened.
- The Relab run note allows a structure-only look at Relab's page on the watched first run only.
After the second independent review (19 December 2026, same branch; still nothing applied or deployed):
- Tim's own words on a trail step make it his own step. Changing the words of the trail's step in "Change the next step" turns it into
  an ordinary step of his (as if he had set it himself): "I've connected" and closing leave it open, and ticking it makes no "Week
  check"; the trail ends there. Moving only the day keeps it the trail's, and the trail carries on. A lead whose trail step he reworded
  never starts the trail again when the same person signs up again.
- A safety net for the trail's stop: in two rare cases (another tap holding the step for more than about 2 seconds and then failing,
  or finishing at just the wrong moment) a closed or connected lead could keep its trail step open. Every later trail tick and every
  later close or "I've connected" now ticks any such step done, without ever waiting.
- Faster "Where people look from" and Leads cards: the Sales library's suburb list is read once per screen, not once per person per
  suburb (about 25 ms for 400 sign-ups on the stand-in, against about 0.7 s before).
- Odd suburbs: "Mosgiel NZ" is Mosgiel; "Mount Cargill" is the library's "Mt Cargill" (one place, not two), Relab's too; "South
  Island" is never a suburb; "Dunedin North" stays as typed; a suburb in the library is given with the library's own capitals.
- "Different home" keeps a flat and its street number apart: 1/2 and 12 Sample St, or Flat 21, 2 and 2/12 Sample St, are different
  homes; "Flat 2, 12 Sample Road" and "2/12 Sample Rd" are one.
The practice run on live (below) briefly blocks the sign-ups table (069 adds columns to it) and writes to leads and crm_tasks inside
its block (all undone at the end): run it at a quiet time, not while a visitor is likely to be signing up or Tim is working on leads.
Go-live order: independent review; with Tim's "ready", the practice run of 069 on live (tests/report-follow-up-practice.sql, rebuilt by
`node onboarding/tests/report-follow-up-rollback.js > onboarding/tests/report-follow-up-practice.sql` after any change; it must end
"ROLLBACK all checks passed" and leave nothing); with Tim's "put it live", apply 069; merge the branch (the portal bundle goes out with
the site); then the watched first Relab run, which writes OWNER SEARCH and OWNER READ into the run note.
Undo: the screens: revert the merge. The database (only if Tim asks): drop the triggers report_trail_start, report_trail_next,
report_trail_stop, report_trail_tidy and report_trail_mine; drop the functions agent_report_waiting, agent_report_relab_waiting,
agent_report_relab_fill, agent_report_relab_tick, agent_report_follow, agent_report_moves, report_lives_in, report_addr_suburb,
report_addr_key, report_sub_key, report_suburb_lib, report_lib_name, report_trail_sweep; put agent_report_signups back
to 068's text; the five relab_* columns and their check can stay (harmless) or be dropped once Tim agrees, as they hold his ticks. Steps
the trail made stay as ordinary steps on the leads.
