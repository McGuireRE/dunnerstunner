# Your campaign: questions along the way, then the plan (job 2(c), row D)

Tim, 18 December 2026: the drawing's order was OK'd ("1 yes") and every question on the board answered. Building started on his voice
message of 7:45am NZDT 25 December ("have them built"). That is not a "ready" for the practice run on live and not a "put it live".
Board: https://claude.ai/artifact/PaCxDbxM3FrBZjUKNYPY1C, row D. It joins three things already built: Your priorities (050, 053), the
property timeline (073, 075) and buyer development (085, BUYER-DEVELOPMENT-PLAN.md). Their rules hold unless this page changes them.

## What Tim decided
- The Your priorities questions are asked along the way inside the appraisal, answered together as they talk: motivation with What I heard
  from you, price with the price, timing with the campaign types. Taps, ticks and a short comment.
- "Have you spoken to all the agents you plan to?" stays at the closing panel.
- On the seller's own link the boxes show too: "Show, with answers as discussed. If changed, email me so the plan can be adjusted".
- The closing panel's button says "Let's plan your campaign" and opens Your campaign. This replaces the 11 December "Your timeline" section
  and the 12 December one-set-after-the-appraisal order.
- Your campaign has four parts: Calendar, Buyers, Marketing package, Programme. Buyers only for a seller listing within a month.
- Each part of the calendar takes a template from Tim's own list, and any line can still be edited for this home.
- The seller can view and comment, print, and have the dates in their calendar.
- Fees and the agreement are Tim only. No fee ever shows on a seller's page.

## 1. Question boxes on the appraisal
- The set stays one list (setup.priorities, qa-core.js). Each question's "counts" places it: motivation under What I heard from you, price
  under the price, time under the campaign length and method. Questions that count to nothing: `pri_met_all` at the closing panel,
  `pri_deciders` with motivation, `pri_most_or_sooner` with price, `pri_ready` with timing, any other with the closing panel. When a
  section is off, or was never in that appraisal, its box goes to the closing panel, so no question is lost.
- A box is drawn by the page around the sealed appraisal, never inside it. The question words, the boxes and the answers are not in the
  sealed copy, its fingerprint or its print. Old sent copies: check what they carry before deciding whether boxes show on them, and never
  change what is sealed.
- Presenting: Tim picks who is answering once ("All of us together" or one owner), and every box saves for them through the existing
  in-person functions. The seller's link: their own answers and the shared ones they are part of, through the existing vendor functions.
- Each answer has a short comment (new). Saved as it goes, one save at a time, and never lost when the signal drops: say so and try again.
- A seller changing an answer already given: Tim gets a Needs you line and one email that says which question changed and where to look, with
  no answer in the email. Several changes in ten minutes make one email. Reuse the existing vendor-to-Tim notify path and batching; no
  second sender. A first answer is not a change.
- The old one-at-a-time screen stays for copies whose button says so, and as Tim's preview.

## 2. The closing panel
- Standard button words become "Let's plan your campaign". Tim's own words and sent copies keep theirs.
- Tim only, on his own page and never while presenting: the three corners (Time, Motivation, Price: suggested, he ticks), who else decides,
  and whether they have met everyone. Presenting, a quiet button opens it on his own say, so a seller beside him never sees it unasked.

## 3. Your campaign
A page for one property. Tim opens it from the closing panel (presenting too), the property file and the timeline. It holds no dates, buyers
or prices of its own: it reads and writes the stores that already have them.
- **Calendar.** Works back from the date they gave (planBack in timeline-core.js), and the agreed method picks the campaign template. One
  picker each for Preparation, Photos and media, On the market, and Offers and settlement, from Tim's timeline templates (his list, edited in
  Settings where it is now). Applying uses the existing timeline functions and their rules, Undo included.
  A template always gives that campaign all its steps, once each: it never doubles a step this campaign has, never lets an earlier campaign's
  step stand in for a new one, and never brings back a step Tim hid. The page says how many were there already. Undo takes back only the
  choice made on that page. A date in the past or not enough time says so plainly and never moves a date by itself.
  *How it knows (25 December 2026).* Guessing from dates was patched twice and still failed when a stage ran late, a step was moved by hand, or a
  campaign was withdrawn early. So each stage carries a number, its time round, and a template's step is stamped with it as it goes in; a step is
  here already when it has the number its stage has now. The number goes up when the home moves back over a stage it had really been in, when an
  offer falls over, or, for a home left where it was, when a template goes on after the campaign's end has gone by or with a new start later than
  the day it had been running to. Nothing else counts: a late stage, a step ticked on another day, or a drag undone changes nothing. What was
  still to do, and never changed by hand, goes along into the new time round. Rows from before this have no number, which reads as the first.
  A campaign that only started today hasn't run: its real start put later, or On the market tapped and put back the same day, is the same one.
  *Two to know.* A slip the other way does count as a new campaign: a home already On the market moved back to Preparation and forward again,
  even the same day, looks just like one relisted. And "the same campaign, longer" means moving the end date out before choosing a template: chosen
  while the end date has gone by, a template is for the next campaign.
  *What it can't tell.* A home left at On the market, its campaign still running, and the template put on before the new dates are set, looks
  exactly like off and straight back on. The steps already ticked stay. Once the new dates are in, choosing the template again gives them all.
  Moving the home back first (as withdrawn homes are) never has this.
  A home put at On the market with no end date, and its real start set later only on another day, reads as a campaign that ran and a new one, so
  steps ticked in Preparation come again. With no end date and nothing ticked On the market, that looks exactly like a campaign that did run and
  was never ticked, which needs them again. Put right the same day, or with an end date set, it doesn't happen.
  A step left from the last campaign and ticked only after the home moved back counts for the new one, as it was still to do.
- **Buyers.** Buyer development as built. Shown when their date to start is within a month or they said they are ready now; otherwise one
  line says why, with a Tim-only "Do it anyway". The board's example buyer templates (family, downsizer, first home) are not built: they sort
  people by age and family status, which advertising can't do.
- **Marketing package.** The same packages, price list and builder as Schedule 6 (catalogue.js), kept once per property and offered to the
  agreement as a starting choice, never forced and never changing a sent or signed one.
- **Programme.** One list by week: the steps a seller may see, the shot list from the buyers, the package, the method and its finish date.
  Comment on any line (the timeline's comments), print on McGuire stationery, and the calendar.
- A quiet Tim-only button at the end goes on to fees and the agreement. It is not drawn at all on a seller's page or while presenting.

## 4. What the seller sees
Their link gains Your campaign once Tim taps "Share the campaign with them": the Programme and the Calendar, to view and comment. Sellers
write only through security-definer functions that check who they are. Nothing hidden on the timeline, no private note, no unticked buyer, no
corner, no comment between Tim and someone else, and no fee.

## 5. The dates in their own calendar
Tim tapped "A link they add once" (10:37am NZDT, 25 December 2026). One tap adds the campaign to their Google, Apple or Outlook calendar and it
follows his changes by itself; the page says Google can take up to a day. One long random address per property (at least 128 bits), made when
the campaign is shared and off when sharing stops; Tim can replace it, and the old one stops at once. It gives only what the seller's own
timeline shows, as whole-day entries: the street address and the step names, and no names, prices, notes or comments. Read only, never
indexed or listed, and a wrong, old or switched-off address gets the same plain "not found". The address is a key: our own code never
writes it to a log, an email or the history. Supabase's own request logs, which only Tim's Supabase account can read, may hold the address a
calendar app asked for, key and all; "Make a new link" is the remedy if one is ever seen. When an owner is taken off the file the address
changes at once, and Tim is told, on his Home and on the page, to give the others the new one. The one-off "Add to my calendar" download on the timeline page stays.

## Records
Reuse qa_answers, appraisal_priorities, property_timelines and its tables, buyer_plans, and the agreement's package config. New, additive,
and only where nothing holds it today: an answer's comment, whether the campaign is shared, the package chosen before there is an agreement, and which time round a step and its stage belong to.
Migration number provisional (098 while building), taken again at go-live. RLS on every table, writes through functions closed to PUBLIC and
anon, no signed-record trigger touched. Live is read only until Tim's "ready".

## Tests
Browser tests for every rule here, the SQL and page rules compared where both exist, a rollback test and a practice block in the style of 085,
light and dark, no sideways scroll at 390 px, no lookbehind in page code. Made-up homes and people only.

## Not in this job
AI wording for the programme, matching buyers to a home, the seller changing dates themselves, and any change to fees or the agreement's terms.
