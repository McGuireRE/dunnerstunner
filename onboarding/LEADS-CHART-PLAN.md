# Leads chart: one row a person (30 December 2026)

Tim, 5:28pm NZDT 30 Dec 2026: "using the same gannt chart machinery, create a gannt chart view for people in the capture/ nurture phase so that i can see my list of prospects/leads and the stages they are at in parallel. allow organisation by progress or urgency". 5:40pm: "yes to all 3" (the steps; people stay after "I've connected" until an appraisal is booked; the urgency order). 5:54pm, by card: "Build it". Not a "ready", not a "put it live".

The approved look is the storyboard, https://claude.ai/artifact/VVpVsC9fm3nmghWbWqtPmo (project files, leads-gantt/storyboard.html). Match it, with the portal's own classes.

## What it is
Leads, Timeline (108, pipeline-time.js) gains a switch at the top, **People** and **Property**. Property is today's chart, unchanged. People is new. Same page, same zoom, same box, same Today button, same "Back puts you where you were". Property's behaviour and tests must not change. The switch and the order are kept in the Leads view settings (tiles-core.js `leadNone`, `KNOWN`), opening on the last used, People first; neither lights the Filter dot. Buyer-safe rules as for Timeline today.

## Who is on it
Open selling goals. A row is a person: the goal's first person (LTAG.peopleOf), whether still a lead or already connected; other people on the goal are named in the row ("Finn and Gita Nowhere"). Several goals of one person are one row. With nobody on the goal, the row is the home, by its address or place. Left out: buyers; closed goals; anyone marked do not contact (DNC), with one line under the chart saying how many; homes at Appraisal or beyond.
"At Appraisal or beyond" is the home's timeline stage 3 or more, or (with no timeline, or stage 1 or 2) its pipeline kind (pk) being appr or list. The exception: a home Tim moved back to Capture or Warm (timeline `stage_at` later than the goal's `became_file_at`) is on the chart again, because he decided it is not yet.
The page's search, sources, suburb and other filters narrow it as they do the other views. The kind key (Lead, Appraisal, Coming to market) is for Property and is not shown or applied on People.

## Steps: worked out, never stored
1. **New**: from the day the lead was noted.
2. **Reaching out**: from the first touch.
3. **In touch**: from the day connected ("I've connected": the goal's connected_at, or the person's contact_since, the earlier), or from the day noted when they were a contact already. Only this makes someone In touch; a logged call alone does not.
4. **Timing given**: when there is a time to sell: a timeline target date, or a typed timeframe in which PIPE.roughWhen finds a time, or temperature 'timeframe'. From the earliest day the records can honestly give (a logged change; else when that record was made); never before the day noted, never after today.
A step skipped has no bar. The bar runs to today. These four sit inside Capture and Warm: the nine stages and Tim's taps on them are untouched, and nothing here writes a stage.
Touches: call, sms, email, letter, meeting, door_knock, direct_message, open_home, event. Not note, sighting or other. Not in the future, not removed (removed_at), and one corrected by a later entry counts once. Which entries belong to a goal follows agent_home_ties' rule (an entry that names another lead or home is not this one's); keep the page's "last in touch" and the dots in agreement.

## The chart
- Bars in four shades (see the storyboard's --s1 to --s4, light and dark), green dots for touches, a diamond for the next step (red when overdue), a marker with words for their time to sell when a day can be given (target date, else skip the marker and say the words in the panel), today's dotted line.
- For someone In touch with no next step: a dashed box from 4 to 6 weeks after the last touch (or after connecting, with no touch): Tim's slow-burn rule of 21 Dec.
- **Urgency** (first): Overdue; Due this week (today to 6 days on); No next step, the quietest first (last touch, else the day noted); Coming up. Within a group with next steps, soonest first. **Progress**: Timing given, In touch, Reaching out, New; within each, next step soonest first, none last. Each group has a heading with its count, an empty group is not shown.
- Second line under the name: by Urgency the step (and for No next step, how long since the last touch, or "no contact yet"); by Progress the next step or "No next step", red when overdue.
- Tap a row: on a phone a card comes up over the chart (reuse the tlSheet engine); on a laptop it shows beside the list, as Property does. It holds name, home, source, the road of steps ending in Appraisal, next step, last in touch, their time to sell, and: Set (or Change) next step, Call (from agent_person_reach, never when it gives no way to call), Open profile (LTAG's address for the goal: all paths lead to the one profile).
- Set next step: Call, Text, Visit, Letter as quick words that fill an editable box; Tomorrow, Next week, In 5 weeks or a date; saved with the existing agent_lead_step on the goal whose step shows (else the first goal), through leadCall, so it is the same step Home and the profile show. The row moves without reloading the page; the place on the chart is kept.
- Screen readers get the row in words, as Property's rows do. Phone first: no sideways page at 390 px. Light and dark. Text at least 13 px, taps at least 44 px.

## Database: 121_people_timelines.sql
One new read, `agent_lead_tracks()`: {today, leads: {id: {...}}} for open selling goals, giving only what the page does not already have (timeline stage and stage_at, touch days with channel, connected day, timing facts and their day). is_agent() first, stable, security definer, search_path set, revoked from public and anon, granted to authenticated. No table, no column, no change to an existing function; additive. An undo file beside it (drops the function). Set-based, not a query a lead. Add it to READS in unsaved-core.js. Without 121 on the database, the switch isn't offered and Timeline is as it is now.

## Rules for the builder
The live database is READ ONLY: no migration, no practice block, nothing written. No push to main, no function deploy. The repository is public: invented names and addresses only. Rules live in a pure file (people-time-core.js: rows, steps, groups, order) with the drawing in pipeline-time.js or a file beside it; register nothing new that repeats an engine. No em dashes. Fewer words on screen, not more.
Tests: a core test for the rules; a browser test (390 light and dark, 1440) on the invented world of pipeline-time-help.js, with mock.js answering agent_lead_tracks as the database would; a rollback test for 121 on the local copy (tests/*-build.sh show how; newest first), giving tests/people-time-practice.sql, under 4 seconds. Then run only: the new tests, pipeline-time*, pipeline-leads, pipeline-map, leads*, lead-*, timeline*, unsaved*. Not the whole suite.
