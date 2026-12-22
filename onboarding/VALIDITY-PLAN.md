# Appraisal validity: six weeks, set when sending (migration 074)

Tim, 23 December 2026: "the appraisal is only valid for the period i set. The default should be 6 weeks. Once after that time, they are
advised to seek an updated report, and directed to the area update" (7:28am); "\"Valid until x, subject to availability\" please ... 2. Dunedin
3. Sure" (7:45am); "Build it" (8:16am). Replaces the fixed three months of 28 November for copies sent from now on.

NOT in this job: sharing with a named person, withdrawing an appraisal, any change to a copy already sent.

## The rule
1. On the Send page, under "Who it goes to", a "Valid for" choice: 4 weeks, **6 weeks (chosen to start with, every time, updates too)**, 8 weeks,
   3 months, Pick a date. Below it, exactly what they will read: "Valid until 3 February 2027, subject to availability".
2. The date is a New Zealand calendar day, counted from the NZ day of sending (weeks as 7 days; 3 months clamped to the month's end). The copy
   is current to the END of that NZ day: it is out of date from midnight NZ time as the next day starts (daylight saving handled by the zone).
3. The date Tim saw is the date sent and sealed. It goes in `p_extras.validUntil` ("YYYY-MM-DD") and is sealed inside the copy as
   `content.valid_until`, so the seal text and its functions do not change and every old seal still checks. agent_appraisal_send keeps its signature.
   Missing (a page loaded before this change): the database uses 6 weeks. Present but not a real date, today or earlier, or over 12 months away:
   refused in plain words, nothing sent. The snapshot builder must not let any other route set it.
4. A copy with no `valid_until` (sent before this) keeps the three months exactly: `appraisal_expires_at(timestamptz)` stays as it is.
   One new internal function works out a copy's end from its sealed_at and content; vendor_appraisal_read (own and newest),
   vendor_appraisal_ask_update and agent_appraisal_seal_check all use it. Never a second copy of the rule in the database.
   Start each replaced function from its newest definition (live is the same as the newest migration that defines it) and change only those lines.
5. The page has one matching rule (apExpiresAt stays for old copies), taking a snapshot or read result. Every use follows: Needs you, Their copy,
   the vendor's page, the downloaded sealed file ("current for three months" only for old copies), the newer-version check.
6. The valid-until line shows at the top of the vendor's page, on Tim's "Their copy", in the sealed file and in print, for copies that have the date.
   Old copies show no such line.
   Once out of date the notice (7) takes the line's place on the vendor's page and Tim's copy; the sealed file and the Sent card keep it (review, 23 Dec).
7. Out of date: "This appraisal was valid until 3 February 2027. The market moves, so its price estimate is no longer current. Please ask for an
   updated report before you rely on it." with "Ask for an updated report" and "See the Dunedin sales report"
   (https://portal.dunnerstunner.co.nz/sales-report/, new tab, rel noopener). The appraisal stays readable underneath. Old copies: today's opening
   sentence, with the same two buttons. When a newer version sent to them is still current, the notice points to that instead, as now.
   Tim's own view shows the words without the buttons, as now.
8. Needs you: from two weeks before, but never before half the period has gone. Its small line no longer says three months for a dated copy.
9. Tim's email when a seller asks (mail-core.js update_asked): "The one they have is out of date, so its price estimate is no longer current."
   The notify function needs a redeploy for that at go-live.
10. Where Tim sees what was sent (the Sent card), show "Valid until ..." for each version that has it.

## Limits
- Additive migration only: `onboarding/migrations/074_appraisal_validity.sql`. 073 belongs to another job (PR 24), not on this branch: never
  depend on it. No new table. No trigger, policy or signed-record protection changes. New internal function revoked from public, anon, authenticated.
- LIVE IS OFF LIMITS: no Supabase tool that writes, no apply_migration, no rollback block on live, no deploys. Local stand-in only.
- PR 24 changes app.js, mock.js, styles.html and build.py too: keep edits small and in place, so the merge is easy.
- NZ English, no em dashes, phone first (390 px, no sideways scroll), light and dark, 44 px taps. The repository is public: invented data only.

## Tests
New `appraisal-validity.test.js` (default, each choice, a picked date, refusals, the last minute of the day and midnight NZ in summer and winter,
an update starting fresh, an old copy still three months, both buttons, asking, Needs you timing, sealed file wording, 390 px both modes).
Extend appraisal-send, appraisal-expiry-dates and mail-core tests where the rule changed: an old copy's cases stay as they are. SQL: a
stand-in rollback test and a practice block for live (`appraisal-validity-practice.sql`) in the way of 070's, including that an old copy's
fingerprint still matches. Live guards need `app.appraisal_send` 'on' to insert a sent test appraisal.

## Review and go-live
Independent review of 8c216b4 (23 December): nothing blocks, provided the order is 074 FIRST and confirmed, then the page, then notify. The new page on
the old database would lose the date silently. After the page is live, before Tim sends anything: he reloads the portal, and one already
sent appraisal is opened to confirm its Sent card shows (the first real use of `content->>valid_until` in a select).
