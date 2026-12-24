# Sales report: real names, no mobile on the form, and sold-near-me texts (migration 071)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md): its In progress entry of 21 Dec 2026
("Sales report sign-up: names and sold-near-me texts"), its Shared engines register row "Texting (TEXTS)" and its
Records map rows "Texts sent" and "Sold-near-me text requests". Thread "Reader profiles 20Dec".

Tim's words (21 Dec 2026, NZDT): 9:08am "build it"; 9:09am card "Sign-up and texts now, profile later". Before that:
20 Dec 9:09pm "they must use a first and last name that consists of at least 2 letter each"; 21 Dec 8:38am wording
leads with what the reader gets, never what the agent gets; 8:57am "let's just ask the question in bold ... any phone
number should be valid. maybe we don't seek their phone number yet ... another after this that they receive via text";
9:03am "1 please" (the hook: "Text me when a home sells near me"). The reader profile itself is NOT in this job.

Storyboard: https://claude.ai/artifact/NQbbg8iPdVCSVghGd73R3p (screens "Know the moment a home sells near you" and the
text). Name-check pictures: project files real-names/5 to 7.

**Changed by migration 077 (Tim, 6:00pm 23 Dec 2026, after his own try):** "The first text should not be a sale, just a confirmation
that they signed up. Also, i do not want the price texted out. It should state the address and invite them to go onto the sales report
to see it. the user should be able to select text notifications for multiple suburbs." Where the sections below differ, this wins:
- First text: "You're signed up for home sale texts in Mornington and Roslyn. Tap to confirm: <link> Tim McGuire, McGuire Real Estate.
  Reply STOP to end." Never a sale. The link still has to be tapped (it proves the number).
- One sale: "Just sold in Mornington: 21 Example Street. See the price in your sales report: <link> Tim McGuire, ...". More: "3 homes just
  sold in Mornington and Roslyn: 21 Example Street, Mornington; 4 Sample Lane, Roslyn and 1 more. See the prices in your sales report:
  <link> ...". Never a price, never days on the market. No function that can write a price into a text is left (report_text_sold dropped).
- Several suburbs on one request (report_texts.suburbs; suburb stays as the first). Still one text a day at most, covering all of them.
- The link opens the report on the suburb the text was about (text_log.lands): the first chosen, or the newest sale's.
- The card: line and consent words speak of "the suburbs you choose"; "Your suburbs" shows the chosen ones as buttons that take them off,
  and "Add more suburbs" opens a list to tick (a find box past 15). "Change suburbs" when on.
- Two sign-ups with the same number: still one sale text a day to it, and never a sale it has been texted already (text_log.sale_ids keeps
  each text's sales). Any sale it has not had goes on a later day.

## 1. The sign-up form (sales-report page, the door, 071)

- Fields: first name, last name, email, "I'm mainly" (optional), the update tick. **No mobile.** The door and the
  database still accept a mobile if an old cached page sends one (same checks as 068), but never ask for it.
- Each name: at least 2 letters (letters counted, not characters: "Jo", "Ng", "O'Neill" pass; "J", "J." fail).
  Page message: "Please write your first and last name in full". The door and report_public_signup refuse the same.
  071 adds the rule to report_signups as a trigger on a new sign-up and on an update that changes a name only (review: a NOT
  VALID check would still fire on every later update of an old row, and live has an opened sign-up with a one-letter name).
- Looks like initials (page only, a soft check, once per submit): either name is two or three capital letters with no
  lower case ("TJ", "AJB"), or holds a full stop ("T.J."). Nothing else (nicknames are not guessed). Then, above the button, a card with only the bold question
  **Just checking: is "TJ M" your full name?** and two buttons: "Fix my name" (focus goes to the first name) and
  "Yes, that's my name" (sends as typed). No explanation sentence (Tim, 8:57am).
- The privacy line under the form stays as it is.

## 2. "Text me when a home sells near me" (on their own report)

- A card near the top of their report (under the headline figures): heading "Know the moment a home sells near you",
  line "A short text each time a home in your suburb sells, with the price.", a suburb select (the report's own suburb
  entries, their current one chosen), a mobile field, button "Text me when a home sells", and under it in small type
  the consent words the database keeps, for example "By tapping, you agree to texts from Tim McGuire, McGuire Real
  Estate about home sales in that suburb. Reply STOP to end, free." (exact words are stored with the yes, as the
  market update's are).
- NZ mobiles only (02x, 8 to 10 digits after 0, or +642...). Stored as typed and normalised to E.164 (+6421...).
- On tap: the request is saved (status "waiting") and the first text goes at once: the latest sale in that suburb
  from the report's own rows. If the suburb has no sale in the report's year, the text says so plainly and still
  carries the link.
- Text wording (keep to two SMS parts at most, GSM characters only, no curly quotes):
  "Just sold in Mornington: 21 Example Street, $612,000, 24 days on the market. Details: <link> Tim McGuire,
  McGuire Real Estate. Reply STOP to end."
- The link: `https://packages.dunnerstunner.co.nz/sales-report/?s=<code>` (from 078
  `https://portal.dunnerstunner.co.nz/sales-report/?s=<code>`; the older ones keep working) where code is 12 random URL-safe characters
  made per text, stored only as its SHA-256 (like the report token). Opening it: the page calls the door
  ("text_open") with the code; the door returns the person's report token, the page keeps it as the emailed link does
  (kept.set), and the request becomes "checked" (checked_at). A code works for 30 days, and only while its number is the
  request's number and the request is not stopped; otherwise the page falls back to the teaser. The link is never the report token itself.
- Checked: the mobile is now proven. Apply 068's own rule for a mobile, now proven: written to report_signups
  (mobile, mobile_norm), to a NEW person made by this sign-up, and otherwise only as a line in the lead's words
  ("Gave and checked the mobile ... by text."), with lead_possible_same as 061 does. Never written onto someone else's
  record. Reuse 068/069's functions; do not write a second matcher. (Second review) When the sign-up still holds a different
  mobile from the old form, it is kept first as a line in the lead's words ("Earlier mobile on the form: ..."), unless the
  lead's words already have it, before the checked one replaces it on the sign-up. (Third review) With no lead or person to
  keep it in, the sign-up keeps the old form's mobile as it is (it is not overwritten); the checked one is on the request.
- Ongoing texts go ONLY to "checked" requests. A "waiting" request that is not checked within 7 days becomes
  "unchecked" and gets nothing more (a wrong number is texted once only).
- Card states on the report: not asked; waiting ("We've texted you. Tap the link in the text to turn it on.");
  on ("Texts on for Mornington." with "Change suburb" and "Stop texts"); stopped ("Texts are off." and the button
  again; "That number has asked us to stop texting it." when the number replied STOP or Tim stopped it). One request per
  sign-up: changing the suburb updates it (no new first text unless the number changes).
- (Second review) A request never sends a second first text to a number it has already texted (a text that did not fail),
  whatever happened between (A, then B, then A again; or stopped and asked again), while that text's link still works. It
  takes the number back with no text and the card says "We've already texted that number. Tap the link in that text to turn
  it on." (that text's link works again while it is under 30 days old).
- (Third review) Once every earlier first text from the request to that number is over 30 days old (its link has expired,
  including one marked unknown that may never have arrived) and none was opened, one new first text may go; the rule then
  holds again for 30 days from it. A number this sign-up has already proven (the link of any of its texts to that number
  opened, a sold or a call text: kept for good on the text as text_log.opened_at) is on at once with no text, whatever
  happened between. The tap on the card is the yes to sold texts.
- (Fourth review) The "Earlier mobile on the form" line goes into the lead's words only whole: if it would not fit in the lead's
  words (4000 characters), it is not written cut short, and the sign-up keeps the old form's mobile (the checked one stays on the request).
- (Second review) The card's state says whether a first text that did not fail (queued, sent or unknown) has gone to the
  request's number ("texted"). After a failed first text, a reload shows the form again with "We couldn't send the text.
  Please try again." and their number, never "We've texted you".
- (Second review) While the off switch is on (or texting is not set up), someone whose texts are on or waiting still sees
  the card's heading and "Stop texts" only, and it works ("Texts are off."); nobody else sees the card.
- (Third review) The "once a day" refusal says only "We can only text a number once a day. Please try again tomorrow."
- Limits: 3 requests a sign-up a day, 1 first text per number per day, 50 texts a day across the site (the first
  refusal of a day emails Tim once, like the sign-up cap; (fifth review) also when that first refusal is a call's text: the
  call is kept for Tim with no text, and he is emailed), and the off switch (below).

## 3. The daily run and replies

- pg_cron, like 056's dwellhub-sweep: once a day at 21:00 UTC (10am NZDT, 9am NZST), net.http_post to the
  sales-report function with action "texts_run" and a shared secret header (reuse the pattern 052/056 use; never put
  a secret in the migration file: read it from vault or offer_settings as those do).
- For each checked request, the sales in its suburb that reached the Sales library since its last text (by the
  library row's created time, not the sale date) and fall in the report's rows. None: nothing sent. One: the one-sale
  wording. Two or more: "3 more sales in Mornington: 4 Sample Lane $520,000; 8 Sample Road $645,000 and 1 more.
  Details: <link> ... Reply STOP to end." At most one text per request per day, and one daily text per number per day.
  Only sold requests (kind 'sold'): a call's mobile is never sent a sold text.
- (Second review) The door sends the day's texts in batches (up to 100 in one POST /v1/messages, MessageMedia's limit),
  and starts a batch only while its longest wait (15 seconds) still ends inside the run's 100 seconds (well inside the
  function's limit). Texts it has no time for are let go, never marked unknown: their rows say "Not sent: the day's run
  ran out of time, so the next run sends it", and their library marks are not moved, so the next run picks those sales up.
- Replies: every 15 minutes (pg_cron), action "texts_replies", once a text has status sent or unknown (a timed-out text
  may have gone): read MessageMedia's replies, confirm them. Only replies to a text of ours (its original message_id is
  one we sent, or the ref in its metadata is our log row): Tim's own web-to-text and LockedOn replies on the same account
  are left alone and unconfirmed. (Second review) Page after page: MessageMedia gives at most 100 unconfirmed replies a
  GET, so once ours are confirmed a full page is read again (at most 10 pages a run). A full page with none of ours
  handled would come back the same, so the run stops there and says "starved" (see section 4 on a sub-account).
- (Third review) Starved reaches Tim and holds the texts. (Fourth review) A run is starved when nothing on a full page could be
  confirmed (so the next read would give the same full page back): replies that are not ours, and replies of ours that could not be
  handled (Tim's email about it failed, or the database call errored), are not confirmable. Also after 10 full pages. Then the door tells the database (report_texts_replies_state 'starved': offer_settings.texts_replies_starved_at)
  and, at most once a day (offer_settings.texts_starved_told_at, taken under the settings row's lock), emails Tim through the
  one email sender: replies to portal texts may be buried among other MessageNet replies, so a STOP may be missed; no new
  texts go until the replies read cleanly; a MessageNet sub-account just for the portal fixes it. If the email can't go, the
  day's mark is let go ('unsent') so the next starved run tells him. While held, NO new text of any kind goes: the card is
  off (as with the switch off: only "Stop texts" for someone on or waiting), no call text, the daily run sends nothing (it
  still marks unchecked and writes checked mobiles), and the shared sender (text_log_queue) refuses. Replies keep being read
  every 15 minutes, and the first run that reaches the end of the list (a page that is not full) is clean and lifts the
  hold ('clean'). A page that could not be read (a fault) says neither. (Fourth review) A confirm that failed is a fault too.
  (Fifth review) A read that reaches the end of the list is clean only when every reply of ours on the way was handled: one the
  database could not take, or whose email to Tim failed, comes again, so that read says neither ('unread').
- (Fourth review) Stale replies hold the texts as well. Every clean read keeps its time (offer_settings.texts_replies_clean_at).
  Whenever texts_on is on and the last clean read is missing or over 2 hours old (the job reads every 15 minutes), every new text is
  held exactly as when starved (report_texts_hold says 'stale'), so a replies read that keeps failing never lets texts go. A read that
  is not clean and not starved ('unread': a fault, or a read cut short by its time) hands over Tim's email once a day while held
  this way (offer_settings.texts_stale_told_at; the daily run hands it over too): "Portal texts are paused because replies to them
  could not be read since <time>" ("since texting was switched on" when there has been no clean read). If it can't go, the day's
  mark is let go ('stale_unsent'). The first clean read lifts it, including the very first read after texts_on is switched on: the
  replies job posts whenever texts_on is on (as well as once a text has gone), so a fresh switch-on reads replies before any text goes.
- (Fourth review) The replies read has its own clock: it stops before 50 seconds (the cron waits 60), confirms what it handled, and
  counts as neither clean nor starved (a read cut short counts toward nothing).
- (Second review) A stop: the reply, trimmed, lower-cased and with any punctuation at its end taken off, is exactly stop,
  stop all, unsubscribe, end, cancel, quit or opt out (also optout, opt-out); or it holds the whole word "stop" or
  "unsubscribe" and is at most 40 characters ("pls stop"); or it holds "stop texting", "stop sending" or "no more texts".
  "End of Jan suits for an appraisal" is not a stop (the rule is one database function, report_text_stop_words). (Fourth review) A
  reply that carries neither MessageMedia's id of our message nor our reference is ours only when it is a stop and its sender is a
  number we texted in the last 30 days (a text sent or unknown); any other such reply is left alone. (Fifth review) The same for a
  reply whose id or reference matches none of our texts (a STOP to Tim's own web-to-text from a number we texted lately stops our
  texts to it too); a reply that is not a stop is still left alone. (Sixth review) Such a reply, carrying an id or reference we
  don't hold, answers someone else's text, so it is taken only when it is the bare word ("Can you stop by Saturday?" to Tim's
  own text is left alone); with no ids at all the whole rule applies, as before. Any stop matched only by its number, bare or
  not, is also emailed to Tim once (reading it takes it off his MessageNet account's list): it may have been meant for his own
  texts or a LockedOn campaign too, so he stops that number there as well. A stop stops that number for good: a 'stop' note in text_log, every
  request with it stopped, and no first, call or daily text to it again from any sign-up (the card says "That number has
  asked us to stop texting it."). Tim's "Stop texts to this number" on the lead does the same, for every number of that
  sign-up. Only Tim lifts it, by a database note ('stop_lifted') or, from 078, "Turn texts
  back on" on the lead (which writes that note). A stop that holds anything more than the bare word
  ("Please stop texting me thanks") is also emailed to Tim with the words, once. A reply with no usable sender is logged
  with the number we texted. Any other reply is emailed to Tim once (from the one email sender), with the number and the
  words, and logged. A STOP is always honoured even when the off switch is on.
- Off switch: offer_settings gains texts_on boolean default false (071). While false: the card is not shown, nothing
  is sent, the run does nothing but read replies. (Fifth review) The shared sender (text_log_queue) refuses too ("Texts are
  switched off"), as while held; a STOP never sends, so it is still honoured. Tim's "put it live" turns it on as a separate, recorded step.
  texts_on gates the shared sender for every purpose, not only the sales report's: while it is off (or texts are held), any other
  part of the portal that texts through text_log_queue is refused too.

## 4. The Texting engine (shared)

- fn/texts.ts: sendText(client, {to, body, purpose, ref_kind, ref_id}) and readReplies(client). Uses MessageMedia's
  REST API: POST {base}/v1/messages with body {messages:[{content, destination_number (E.164), format:"SMS",
  delivery_report:true, metadata:{purpose, ref}}]}, HTTP Basic auth with the API key and secret; GET
  {base}/v1/replies then POST {base}/v1/replies/confirmed {reply_ids:[...]}. base from secret MESSAGENET_BASE,
  default https://api.messagemedia.com (Tim's account page says it also answers at https://au.app.api.sinch.com/).
  Secrets: MESSAGENET_API_KEY, MESSAGENET_API_SECRET (the engine reads its key and secret from these two only). Never in
  code, tests or logs. Missing secrets: nothing is sent, the card is not shown, and the log says "not set up".
- (Second review) sendTexts(client, messages): many at once, up to 100 in one POST, each log row answered by its own
  reference (metadata.ref); a batch with no answer in 15 seconds leaves each of its texts unknown. readReplyPage(client):
  one page of replies and whether it was full (100).
- (Third review) Answers are matched by metadata.ref only, never by their place: a text with no answer of its own is logged
  unknown with no message id. readReplyPage also says ok false when the page could not be read.
- (Fourth review) Only a refusal (4xx) that says why in JSON is 'failed'. A fault on MessageMedia's side (5xx), or an answer with no
  JSON body, may have come after it took the texts: each text is 'unknown' (it may still arrive) and never sent again by itself.
- (Third review) Before texts_on is turned on: a MessageNet sub-account just for the portal, its key in the function's
  secrets (MESSAGENET_API_KEY and MESSAGENET_API_SECRET).
- (Second review) A MessageNet sub-account just for the portal is the recommended set-up. On the shared
  account, Tim's own web-to-text and LockedOn replies sit in the same unconfirmed list as ours: the door never confirms
  theirs, so when 100 or more of theirs are waiting, MessageMedia keeps giving the same full page and a STOP to us behind
  them is starved (not read until those are confirmed elsewhere); and LockedOn, if it reads and confirms replies on the
  account, can take ours (and a STOP) before the door sees them. With a sub-account only the portal's texts and replies
  are there. Moving to one needs nothing built: Tim makes the sub-account and its API key in MessageNet, and the two
  secrets above are set to the new key and secret (MESSAGENET_BASE stays). No webhook is used.
- One log table, text_log (071): id, to_norm, body, purpose, ref_kind, ref_id, provider_id, status
  (queued/sent/failed/unknown/reply/note), error, created_at, sent_at; replies logged as rows with status 'reply' and the
  words (reply_to: our text). The words of a report text are kept with the link's code masked (?s=…). No answer within 15
  seconds is 'unknown' (MessageMedia may still deliver it): never sent again by itself, and a daily text's request moves on.
  Row Level Security on; agents read; only security-definer functions and the service role write.
- Nothing else in the portal may send a text except through this file.

## 5. "Ask Tim to call me"

- (Second review) The call is kept entirely apart from the sold texts: its own row in report_texts (kind 'call'), its own
  text, code and check. It never makes, revives, moves or turns on a sold request, and opening its link checks the mobile
  for Tim only (a stopped sold request stays stopped; the daily run never texts a call's number). A number of theirs that
  is already checked (by any of their text links) needs no field and no text. A sign-up never sends a call text to a
  number it has already texted (a first or call text). The card may still send its own first text to a number a call
  texted (once their tap on the card gives the consent), because the call's link never turns sold texts on.
- If the sign-up has no checked mobile, the button first shows a mobile field ("Your mobile, so Tim can call you").
  Under the field: "We'll text you to confirm. Reply STOP to end." (kept with the call as its words). (Third review) The
  words are kept only when the call text is actually queued: not when texting is off or held, not when the door's texting
  secrets are missing (the door passes ready 'false'), and they are let go again if the call text fails or the number changes. Saving it sends one
  text: "Thanks <first name>. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: <link>
  Reply STOP to end." (same code link; opening it checks the number). A call with a mobile counts toward the 3 a day, and
  a number is never sent a second text for the same request while it is unchecked. Tim's email (as now) gives the number and says
  "checked" or "not checked yet" (nothing about checking for a mobile given on the old form). If the mobile is already checked, it behaves as today.

## 6. Tim's side

- The lead (agent_lead_get and the Leads card's "From the sales report" part): "Texts: Mornington, on since 21 Dec"
  or "waiting", "unchecked", "stopped (replied STOP 3 Jan)", and the texts sent (from text_log, newest first, 5).
  (Third review) While texts_on is off: "Mornington, on (texting is switched off)" (agent_report_signups gives texts_on).
  (Fourth review) While texts are held (starved, or no clean read of the replies in 2 hours): "Mornington, on (texting is paused:
  replies to texts could not be read)" (agent_report_signups gives held).
  (Second review) The call's mobile shows apart ("The call's mobile 029 ...: waiting (the call text, not tapped yet)"),
  the Mobile line shows a checked number first, and "Stop texts to this number" stops every number of that sign-up.
- Nothing in Needs you for texts.

## 7. Lock order (fourth review)

One order for every function in 071 (written at the top of the migration), so two of them never wait on each other:

1. the sign-up row (report_signups, for update);
2. the sign-up's advisory lock (report-texts:<sign-up id>);
3. the request rows (report_texts);
4. the log rows (text_log).

A function may skip a step but never go back. The card (report_public_texts) and an opened link (report_public_text_open) take the
sign-up row first (a new request row takes a key-share lock on the sign-up row). text_log_result takes the request row before the
text's log row. report_text_proven takes the sign-up and request rows (and Tim's rows) without waiting: a busy one raises
lock_not_available, and its caller tries again (an opened link a few times, the daily run on its next run). The daily run never
waits for a row: its updates take only rows nobody holds (skip locked; the rest are done next run) and each proven write is its own
step, skipped when busy. Outside the order, and never waiting on anything in it: the site's texts cap (an advisory lock taken last,
only to count) and a number's stop (its own advisory lock, then the request rows with that number). tests/sales-texts-race.js shows
the reviewer's two deadlocks (the card against an opened link; the daily run against an opened link) and a third (the door's answer for
a text against an opened link) no longer happen, and that the old order deadlocks.

## 8. Go-live steps (texting)

Done: texts are on. The sale texts' own sign-up (078) has its own order: TEXT-SIGNUP-PLAN.md, "Go-live".

1. The MessageNet sub-account just for the portal, its key and secret in the function's secrets (MESSAGENET_API_KEY,
   MESSAGENET_API_SECRET).
2. 071 applied (after the practice run), the door deployed.
3. Check site_profile has Tim's email set before switching texts_on on: a reply that must be emailed to him and never can be is
   never confirmed, so it comes back on every read and holds texts for good. Then turn texts_on on (Tim's say-so, a recorded
   step); it gates the shared sender (text_log_queue) for every purpose, not just the sales report's. Texts stay held
   at first: there has been no clean read of the replies yet.
4. Wait for one clean read (the replies job runs every 15 minutes once texts_on is on): offer_settings.texts_replies_clean_at is set
   and the card appears on reports. Then texts flow. If it is not set within the hour, the replies cannot be read: look at the
   function's log (Tim is emailed that texts are paused).
5. Copy the sales-report page to McGuireRE/portal (section 9).

## 9. Rules carried

- NZ English, no em dashes, "Saint Clair". Phone first, no sideways scroll at 390 px, light and dark.
- The sales-report page also lives in McGuireRE/portal (sales-report/index.html): copied there at go-live (section 8).
- Unsolicited Electronic Messages Act 2007: consent kept with its words and time, the sender named in every text,
  STOP free and honoured at once.
- Invented people and addresses only in tests (the repository is public).
