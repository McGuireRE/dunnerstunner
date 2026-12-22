# One timeline per property (job 2(a), migration 073)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md): In progress, 22 Dec 2026 7:29am
("JOB 2(a), THE SHARED PROPERTY TIMELINE"), and Tim's decisions of 20 Dec 2:36pm and 3:05pm, 21 Dec 5:01pm, and
22 Dec 7:44am, 8:32am, 8:33am and 1:42pm. Thread "Your campaign 22Dec".
Storyboard (approved as the order of events, 22 Dec 7:44am; "build it" 1:42pm):
https://claude.ai/artifact/VZz8Tguc7wMc56nezD4wzp (copy in Tim's project files, campaign-timeline/storyboard.html).
Screens are numbered 1 to 11 below as on the storyboard.

Live is READ ONLY for this job until Tim says "ready" (practice run) and "put it live". Do not apply 073, do not run
rollback blocks on live, do not push, do not deploy functions. Use the local stand-in and the mock.

## Tim's rules, as built here

1. One timeline per property. It starts by itself when a property is loaded as a lead, an appraisal or a property
   file. Comparables, Sales library homes, homes for sale and Prospecting addresses never get one (they are not rows in
   `properties`, so a timeline keyed on `properties` gives this for free; check).
2. Nine stages, in this order, with these names: 1 Capture, 2 Warm, 3 Appraise, 4 List, 5 Campaign, 6 Negotiate,
   7 Conditions, 8 Settle, 9 Re-circle.
3. A property joins at the stage it is really at (the backfill and the starting trigger work it out). Dates ahead of
   today are estimates until Tim confirms them ("about 13 Jan" in italics).
4. The portal SUGGESTS the next stage from what it sees; Tim confirms every move with one tap, even after an agreement is
   signed. `properties.stage` (the legal stage after signing) keeps updating by itself exactly as today: do not touch
   its triggers or `agent_set_stage`. Going back is allowed (needs a reason). Every move, forward or back, is written to
   `property_events` with from, to, reason and who.
5. Who sees what. Tim sees all nine. The seller (vendor link) sees Appraise to Settle (3 to 8) only: never Capture, Warm
   or Re-circle, never Tim's notes, never a step Tim hid. Tim's notes on a stage are his only.
6. Always editable: stage dates, steps, ticks. Templates can be applied, cleared, or a segment removed. Removing or
   swapping a segment removes only the steps that came from it; steps Tim added or ticked stay.
7. Starting templates, editable by Tim in Settings ("his list"):
   - Segments: Nurture (Capture and Warm: a follow-up every 4 to 6 weeks), Sale by deadline (Campaign and Negotiate;
     built from today's five-phase PHASE_TEMPLATE in app.js and its default events), Auction campaign, Conditions,
     Settlement (Tim's settlement checklist of 21 Dec: see the plan's Request queue row "the settlement checklist" for
     its items: at unconditional, two weeks out, one week out, settlement day, handover, commission received).
   - Whole home: Residential home (Nurture, Sale by deadline, Conditions, Settlement), Larger or high-end (6 to 8 week
     campaign, auction or tender), Section (campaign up to 6 months).
   Write the step wording plainly in NZ English, no em dashes; Tim will edit it.
8. Sale methods (Tim 22 Dec 7:44am). Deadline, tender, auction and timed sale have a finish date, tied to the campaign as
   specified, proposed or agreed. A priced sale ("asking price") or one by negotiation shows NO finish date. If a
   campaign ends with no sale, another method can be applied afterwards, straight away or after a pause with a resume
   date (screen 7); the first method stays on the line as it ran. A change of method on a signed agreement shows the
   reminder that the agreement itself still needs a variation, as today (no change to agreements).
9. Negotiate (offers) NEVER shows a date, on any screen: offers can't be promised. It is drawn as a dot or "when offers
   come". Conditions and Settle take real dates from an accepted offer; before that they are estimates on Tim's Gantt and
   "to be set by the offer" on the seller's view.
10. Plan from a date (screen 9, Tim 8:32am): Tim picks "Sold (unconditional)" or "Settled and moved", a date, and a
    template; every stage is placed BACKWARDS from that date (for Sold, Conditions ends on the date; for Settled, Settle
    ends on it), and it says when the listing must start and how much spare time there is. A red target line on the
    Gantt.
11. Drag and stretch (screen 10): on the one-home Gantt, drag a bar's middle to move it, either end to stretch it. A
    toggle: "Later bars move with it" (default) or "Move this bar only". Steps inside a bar move with it. Shows the
    dates while dragging, says how many days past the target if a bar goes over. Undo. A tap without a drag opens that
    stage as a calendar (screen 8, Tim 7:44am: "a calendar view of the section should zoom, expand or open up"), with
    each step on its day; steps can be moved to another day there. Touch: press and hold, then drag. Must work with a
    mouse and on a phone; keyboard users get the same through the stage sheet's date fields.
12. No date yet (screen 11, Tim 8:33am: "make the grey ghost show anything from an appraisal onwards"): Tim applies a
    template with an open time frame. Warm runs open-ended; every stage from Appraise onwards that has not really
    happened is a dateless grey ghost (dashed outline) on Tim's and the seller's views. A stage that really happens turns
    solid. Setting a "sold by" date later turns the ghosts into real bars (rule 10).
13. Sealed records: a signed agreement's Schedule 7 (campaign schedule) and any sent appraisal are never changed by the
    timeline. When the move to Campaign is confirmed, offer "Start from the signed schedule" to copy its dates in as the
    working plan. Screen 5's wording.
14. A sold home that comes back with new owners (`agent_reopen_property`, `cycle_at`) starts a fresh timeline; the old one
    is kept, read only.
15. A person's stage (21 Dec stage marker) is read from the home they are selling (via existing person-to-property links);
    people with no home keep their temperature as today. Shown on the person page, not stored twice.

## Suggestions (what the portal sees, Tim taps)

Work these out from existing records; never move by itself. Examples (check each against the schema reference):
lead marked connected -> Warm; First visit, appraisal started or appraisal booked -> Appraise; agreement drafted or a
pre-listing started -> List; agreement countersigned -> Campaign; first offer -> Negotiate; under offer with conditions ->
Conditions; sold (unconditional) -> Settle; settled -> Re-circle; withdrawn -> back to Warm (with reason "withdrawn");
an appraisal presented and lead closed or not ready -> no suggestion. Show on the timeline card (screen 1) and as one
Needs you line per property ("Move to List?") with Move / Not yet. "Not yet" hides that suggestion until a new sign.

## Screens

Tim (portal):
- Screen 1: a Timeline card on the property file, the lead page and the appraisal's working screen: a nine-part strip,
  the nine rows with dates (estimates italic), the suggestion, buttons Open timeline and Templates.
- Screen 2: a stage sheet: starts and ends with Estimate/Confirm, method chips on Campaign (Deadline, Auction, Tender,
  Timed sale, Priced, By negotiation), finish date only for the four ultimatum methods, steps with ticks and dates,
  + Add a step, Move all dates, Hide from seller, Tim's note.
- Screen 3: Templates sheet: whole-home templates to apply; the segments on this home with Remove; add a segment; Clear
  all steps.
- Screens 9 and 11: Plan from a date (Sold / Settled and moved / No date yet; date; template; preview Gantt; Apply).
- Screen 10: the one-home Gantt with drag and stretch, today line, target line, ghosts, Undo.
- Screen 8: a stage as a month calendar.
- Screen 7: no sale by the finish date: choose another method, optional pause.
- Settings: Timeline templates (his list): edit names, steps, day offsets, which stage each sits in.
- Person page: the stage of the home they are selling.
- Phone first: no sideways scroll at 390 px; the Gantt fits the width. On 900 px and up use the wide layout's Full shape
  (see the wide-layout code in styles.html: `body.pnav-on`). Light and dark.

Seller (vendor link, screen 4): "Your timeline" from Appraise to Settle; estimates read "around mid January"; Negotiate
"as they come in"; Conditions and Settlement "to be set by the offer" until an accepted offer; ghosts dateless; tapping a
stage opens its visible steps; Comment (saved, shown to Tim on the property file and in Needs you; email him only if an
existing notify path already does vendor-to-Tim messages without a function change: say which); Add to my calendar (an
.ics file of the seller-visible dated steps). Vendors write only through security-definer functions that check who they
are (`is_property_party` or the existing vendor check).

The all-homes Gantt is NOT in this job (Pipeline views job B reuses this one-home Gantt drawing).

## Database (073, additive only)

Proposed shape; improve it if the schema shows a better fit, but keep: one timeline per property per owner cycle; no
copy of people, property facts or sealed schedules; RLS on every table; Tim reads through `is_agent()`; nobody writes
directly; all writes through security-definer functions closed to PUBLIC and anon; seller reads through one function
that returns only rule 5's fields.
- `property_timelines` (property_id, cycle, current stage 1-9, target kind sold/settled/none, target date, open ended,
  closed_at for old cycles, created/updated).
- stage rows (timeline, stage, start, end, each estimate or confirmed, Tim's note) and campaign method runs (method,
  start, finish date only for ultimatum methods, ended, pause until).
- steps (timeline, stage, title, date, done, hidden from seller, from which template segment or Tim's own, order).
- `timeline_templates` (Tim's list; seeded with the starting templates; whole or segment; stages and steps with day
  offsets).
- seller comments (timeline, who, words, when, seen by Tim).
- `property_events`: write stage moves here (check its kind constraint; extend additively if needed).
- Starting trigger on `properties` insert; a backfill of the existing properties at their real stage, written in the
  migration (check live counts read only: about 40 properties, 33 of them lead places marked profile only).
- Guard: a closed (old cycle) timeline can't change.
Save as `onboarding/migrations/073_property_timeline.sql`, update `000_schema_reference.md`, and write a rollback test
block (`onboarding/tests/timeline-rollback.sql` plus its runner, as earlier jobs do) that proves the rules above, plus a
practice block for live (`onboarding/tests/timeline-practice.sql`) that raises at the end so nothing is kept.
Live is PostgreSQL 17: cast inside plpgsql IFs into variables, not in guarded query conditions.

## Tests

Browser tests against the mock for every screen and rule above (new `onboarding/tests/timeline*.test.js`), extend
`mock.js` with the new tables and functions so it behaves like the database, and keep every existing test passing.
Run tests with TZ=Pacific/Auckland. The repository is public: made-up homes and people only, nothing about real clients.
