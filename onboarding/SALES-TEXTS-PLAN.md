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
- The link: `https://packages.dunnerstunner.co.nz/sales-report/?s=<code>` where code is 12 random URL-safe characters
  made per text, stored only as its SHA-256 (like the report token). Opening it: the page calls the door
  ("text_open") with the code; the door returns the person's report token, the page keeps it as the emailed link does
  (kept.set), and the request becomes "checked" (checked_at). A code works for 30 days, and only while its number is the
  request's number and the request is not stopped; otherwise the page falls back to the teaser. The link is never the report token itself.
- Checked: the mobile is now proven. Apply 068's own rule for a mobile, now proven: written to report_signups
  (mobile, mobile_norm), to a NEW person made by this sign-up, and otherwise only as a line in the lead's words
  ("Gave and checked the mobile ... by text."), with lead_possible_same as 061 does. Never written onto someone else's
  record. Reuse 068/069's functions; do not write a second matcher.
- Ongoing texts go ONLY to "checked" requests. A "waiting" request that is not checked within 7 days becomes
  "unchecked" and gets nothing more (a wrong number is texted once only).
- Card states on the report: not asked; waiting ("We've texted you. Tap the link in the text to turn it on.");
  on ("Texts on for Mornington." with "Change suburb" and "Stop texts"); stopped ("Texts are off." and the button
  again). One request per sign-up: changing the suburb updates it (no new first text unless the number changes).
- Limits: 3 requests a sign-up a day, 1 first text per number per day, 50 texts a day across the site (the first
  refusal of a day emails Tim once, like the sign-up cap), and the off switch (below).

## 3. The daily run and replies

- pg_cron, like 056's dwellhub-sweep: once a day at 21:00 UTC (10am NZDT, 9am NZST), net.http_post to the
  sales-report function with action "texts_run" and a shared secret header (reuse the pattern 052/056 use; never put
  a secret in the migration file: read it from vault or offer_settings as those do).
- For each checked request, the sales in its suburb that reached the Sales library since its last text (by the
  library row's created time, not the sale date) and fall in the report's rows. None: nothing sent. One: the one-sale
  wording. Two or more: "3 more sales in Mornington: 4 Sample Lane $520,000; 8 Sample Road $645,000 and 1 more.
  Details: <link> ... Reply STOP to end." At most one text per request per day, and one daily text per number per day.
- Replies: every 15 minutes (pg_cron), action "texts_replies": read MessageMedia's replies, confirm them. Only replies to
  a text of ours (its original message_id is one we sent, or the ref in its metadata is our log row): Tim's own web-to-text
  and LockedOn replies on the same account are left alone and unconfirmed. A reply that, trimmed and lower-cased, starts
  with stop, unsubscribe, end, cancel, quit or opt out, or holds "stop texting", "stop sending" or "no more texts", stops
  that number for good: a 'stop' note in text_log, every request with it stopped, and no first, call or daily text to it
  again from any sign-up (the card says "That number has asked us to stop texting it."). Tim's "Stop texts to this number"
  on the lead does the same. Only Tim lifts it, by a database note ('stop_lifted'). A reply with no usable sender is
  logged with the number we texted. Any other reply is emailed to Tim once (from the one email sender), with the
  number and the words, and logged. A STOP is always honoured even when the off switch is on.
- Off switch: offer_settings gains texts_on boolean default false (071). While false: the card is not shown, nothing
  is sent, the run does nothing but read replies. Tim's "put it live" turns it on as a separate, recorded step.

## 4. The Texting engine (shared)

- fn/texts.ts: sendText(client, {to, body, purpose, ref_kind, ref_id}) and readReplies(client). Uses MessageMedia's
  REST API: POST {base}/v1/messages with body {messages:[{content, destination_number (E.164), format:"SMS",
  delivery_report:true, metadata:{purpose, ref}}]}, HTTP Basic auth with the API key and secret; GET
  {base}/v1/replies then POST {base}/v1/replies/confirmed {reply_ids:[...]}. base from secret MESSAGENET_BASE,
  default https://api.messagemedia.com (Tim's account page says it also answers at https://au.app.api.sinch.com/).
  Secrets: MESSAGENET_API_KEY, MESSAGENET_API_SECRET. Never in code, tests or logs. Missing secrets: nothing is sent,
  the card is not shown, and the log says "not set up".
- One log table, text_log (071): id, to_norm, body, purpose, ref_kind, ref_id, provider_id, status
  (queued/sent/failed/unknown/reply/note), error, created_at, sent_at; replies logged as rows with status 'reply' and the
  words (reply_to: our text). The words of a report text are kept with the link's code masked (?s=…). No answer within 15
  seconds is 'unknown' (MessageMedia may still deliver it): never sent again by itself, and a daily text's request moves on.
  Row Level Security on; agents read; only security-definer functions and the service role write.
- Nothing else in the portal may send a text except through this file.

## 5. "Ask Tim to call me"

- If the sign-up has no checked mobile, the button first shows a mobile field ("Your mobile, so Tim can call you").
  Under the field: "We'll text you to confirm. Reply STOP to end." (kept with the call as its words). Saving it sends one
  text: "Thanks <first name>. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: <link>
  Reply STOP to end." (same code link; opening it checks the number). A call with a mobile counts toward the 3 a day, and
  a number is never sent a second text for the same request while it is unchecked. Tim's email (as now) gives the number and says
  "checked" or "not checked yet" (nothing about checking for a mobile given on the old form). If the mobile is already checked, it behaves as today.

## 6. Tim's side

- The lead (agent_lead_get and the Leads card's "From the sales report" part): "Texts: Mornington, on since 21 Dec"
  or "waiting", "unchecked", "stopped (replied STOP 3 Jan)", and the texts sent (from text_log, newest first, 5).
- Nothing in Needs you for texts.

## 7. Rules carried

- NZ English, no em dashes, "Saint Clair". Phone first, no sideways scroll at 390 px, light and dark.
- The sales-report page also lives in McGuireRE/portal (sales-report/index.html): copied there at go-live.
- Unsolicited Electronic Messages Act 2007: consent kept with its words and time, the sender named in every text,
  STOP free and honoured at once.
- Invented people and addresses only in tests (the repository is public).
