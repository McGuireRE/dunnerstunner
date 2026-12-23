# Timeline, second pass: Preparation, the road, the bar, Show the campaign, batch remove, "offer fell over"

Tim tapped "Build it as drawn" on 23 December 2026, 11:28am NZDT, for these seven changes. That is not a "ready" for the practice run
on live, and not a "put it live". The first pass is TIMELINE-PLAN.md (migration 073, live 23 December). Its rules still hold unless
this page changes them. Pictures: project files, campaign-timeline/road-and-bar (1-laptop.png, 2-phone.png).

Live is read only for this job. Migration file: `migrations/075_timeline_preparation.sql`, additive. Signed records, their triggers,
agent_set_stage, sealed appraisals and the public journey pages are not touched.

## 1. The List stage becomes Preparation
- Stage 4 keeps its number and its key (`list`), so no data changes shape. Tim's name and the sellers' name are both "Preparation".
- It is the pre-marketing period. Signing the agency agreement ends Appraise.
- timeline_signs: a drafted agreement and a started "Questions before we meet" now point to Appraise (3). A countersigned agreement
  points to Preparation (4). The file being marked live (properties.stage = 'live', reached in this round) points to Campaign (5), with
  the words "On the market since D Mon". Under offer, sold and settled stay as they are.
- Tim still confirms every move. This is only about what the portal suggests. A campaign can be planned and shown from Appraise on.
- Templates: in sale_deadline and auction, "Photos and media" and "Your listing words and proofs" become Preparation steps counted
  back from Preparation's end, on the same days as before. Only a template still exactly as 073 wrote it is changed; one Tim has edited
  is left alone. Check everything that reads a segment's stages (apply, segment off, clear) works with stage 4 in it.
- Start from the signed schedule: its entries dated before the campaign starts go to Preparation, the rest to Campaign, as now.
- Steps already on a timeline are left where they are.
- Homes put at stage 4 by the 073 backfill with no countersigned agreement in this round go back to Appraise in the migration: Appraise
  open again, stage 4 not started, any date Tim has set or planned kept. A home Tim moved to stage 4 himself (it has a timeline_stage
  event) stays. No property_events row is written for this, so a file that could be removed still can be.

## 2. The chart at full width
From 900 px: progress bar, title, road, then the chart across the whole frame, then the two columns. Phone order: bar, title, road,
chart, the rest as today.

## 3. The road (the journey map) on the timeline page
- The nine stops and their seller wording stay. They are grouped under the stages: 1 to 5 Appraise, 6 Preparation, 7 Campaign,
  8 Negotiate and Conditions, 9 Settle. Capture and Warm show stop 1. Re-circle shows all done.
- One rule, used by Tim's road and the sellers' Journey panel: the confirmed stage decides the group, and the signing records decide the
  stop inside Appraise (never past 5). With no timeline, the map works as it does today. Withdrawn works as today.
- Never claim what has not happened: whatever the stage, stop 4 is Done only when the agreement is fully signed, and stop 5 only when
  every seller's identity is checked. Otherwise a passed stop reads "Not done yet". The detail lines keep coming from the records.
- Laptop: the road runs sideways, one row, stage names above it. Phone: the upright map, folded to the three stops around where the home
  is, with "Show all nine stops".
- Tim taps a stop (or uses the keyboard) and a line opens under the road: the stop, its stage, how many steps are planned, and Open the
  calendar and Move the home here. Moving uses the existing agent_timeline_move, with its confirm and its reason for going back.
- "Where are they" leaves the Stage and journey fold on the property file, because it now lives here. The file's legal stage tile stays.
- The sellers' Journey panel looks as it does today; only where its marker sits follows the rule above.

## 4. The progress bar
- At the top of each of Tim's pages about one property: the property file, the timeline, its appraisal screens, its agreement, its forms
  and its offers. Nine segments. Laptop: all nine names. Phone: "Appraise · stage 3 of 9 · next: Preparation".
- A tap opens the timeline. It replaces the strip at the top of the timeline page. No bar where there is no timeline.
- Never on a seller's or buyer's page, an in-person or presenting screen, print, or a sealed record. It must not slow or break a page
  when its read fails: it just does not show.

## 5. Show the campaign
- A button on the timeline page (the road and the Campaign stage) and on the appraisal's set-up page. It opens a clean, full-screen
  page to go through with the sellers in the room: the address, the seller's chart (Appraise to Settle), the sale method with its finish
  date, and the Preparation and Campaign steps in date order. A quiet Done button goes back.
- Nothing private: no portal menu, no Capture, Warm or Re-circle, no notes, no hidden step or stage, no comments, no suggestion.
- One rule for what a seller may see: move the body of vendor_timeline_read into one internal function, called by vendor_timeline_read
  (whose checks and answer stay exactly as now) and by a new agent-only function. Never filter it again in the page.
- With no campaign planned yet, the button says so and opens Templates instead.
- It is not part of the appraisal document and is never sealed or sent. The full Your campaign page is still job 2(c).

## 6. Remove several steps at once
- On the timeline: "Remove several" lists every step by stage with a tick box, a tick-all per stage, and a count on the button. Ticked,
  changed and Tim's own steps can all be chosen; each says which it is. One confirm.
- One function, all or nothing. It refuses ids that are not on that open timeline.
- "Put them back" restores the last batch exactly as it was. The batch is kept in a new column on property_timelines (no new table).

## 7. "Offer fell over"
- Shown when the home is at Conditions or Settle. A sheet asks where it goes back to (Negotiate or Campaign, Campaign first), an
  optional few words, and lists the Conditions and Settle steps, all pre-ticked, so he can keep any.
- In one go: the move back, with its event and the reason "Offer fell over"; the ticked steps removed (kept for Put them back); the
  Conditions and Settle dates cleared; the two segments off, so a template can go on afresh for the next offer.
- A new column records when it fell over. An offer accepted before that moment no longer counts as accepted for the timeline, for Tim or
  the seller, so a second offer never shows the first one's dates. The accepted offer's own record is not touched.
- If the file is marked Under offer, a tick box (on) also puts the file back to On the market through the existing agent_set_stage. Read
  that function first: if it does more than change the stage (an email, anything about agreements), say so in the sheet, and if it
  refuses, the timeline part must not be left half done without telling him.

## Rules carried over
- Every new function: agent only or party only, search_path set, execute revoked from public and anon as in 073. RLS unchanged.
- Undo on the chart is cleared by every one of these changes. Migration has `set local lock_timeout = '5s'`.
- Phone first, no sideways scroll at 390 px, light and dark, keyboard and screen reader names, NZ English, no em dashes.
- The repository is public: invented homes and people only.
- Tests: extend the timeline tests and timeline-rollback.sql, the mock, journey.test.js, and the fixed fold lists in
  screen-economy.test.js and portal-wide-2.test.js. Run with TZ=Pacific/Auckland. Run the rollback test at 00:30, 09:00, 14:00 and 23:30.
