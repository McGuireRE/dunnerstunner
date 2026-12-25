# Buyer development, first pass (the "Who-do" session)

Job 2(b) of Tim's 20 December 2026 order. The drawing was approved on 3 December 2026
(https://claude.ai/artifact/R6CYFcLc3Yc3aJfHTrkuNT, upper flow), with these defaults: up to five drafted buyers, the top two chosen,
it opens with the "swing a cat" story as the why, and the seller sees a read-only copy inside their appraisal. Tim asked for the queued
jobs to be built side by side on 25 December 2026, with the live database steps one at a time. That is not a "ready" for the practice run
and not a "put it live". The lower flow on the drawing (buyers profiling themselves, AI matching) is a later job. So is the Your campaign
page, job 2(c), which will read what this saves.

Live is READ ONLY for this job. Do not apply a migration, run a rollback block on live, deploy a function or push to main.
The repository is public: invented homes and people only, in code, tests and comments.

## What it is
Tim and the seller work out together who is likely to buy the home (the Who) and how each buyer would use each space (the Do). Entered
once, then used in the appraisal, the agency agreement, the advertisement and the campaign.

## 1. Tim's page: properties/<id>/buyers, "Buyer development"
Phone first. Reached from the property file, the First visit's Ideal buyers and "Now or come back?" steps, and the appraisal. On the
appraisal it opens as a full-screen overlay over the page and closes back to the same place; both are the same component. Saves by itself,
with the saved or not-saved state shown. A save that fails (no signal) keeps what was typed on the device and tries again; nothing typed
is lost on a reload. Two open devices must not silently overwrite each other: refuse a stale save and say so.
Steps, in the drawing's order, each a fold that shows its answer when closed:
1. **Why we do this.** The "Big enough to swing a cat" story, short, foldable, worded for the seller. Text below.
2. **The home's story.** One prompt: "Who did you have in mind for this home?", with the help line "Who you were when you bought it and why it
   appealed, or who you pictured when you did it up." Their own words. The first visit's story answers show beside it, read only, with a link
   to change them there.
3. **The Who.** First card, the mirror: the person the seller had in mind, played back from step 2 in their own words. Then Tim's read of
   who is in the market now: "Draft likely buyers" asks the AI for up to five, each a name for the card, who they are, and why this
   home; or he adds his own. Drafts arrive unticked. He edits, removes, puts in order (reuse DRAGORD), and chooses. The top two are
   ticked for him as a suggestion only once drafts arrive, and he can change that. At most five cards besides the mirror.
4. **The Do.** For each chosen buyer, room by room: how they would use each space. The spaces come from the property's rooms and its
   outdoor and extra-space facts, plus any he adds. The AI's draft fills these too. Empty spaces are skipped, never compulsory.
5. **Who would pay a premium.** Put the chosen buyers in order, with an optional few words on why.
6. **The summary.** One clear statement, a headline angle and a sample ad line. "Draft from the above" (AI) or typed.
7. **One shared vision.** One line they both agree on, and an "Agreed together" tick that keeps the date. Not a signature, and never called
   one. Changing the line clears the tick, and says so.
8. **For the campaign.** Photo shot list, presentation tips, who to target. AI draft or typed; each a short list he edits.
In "present" view (with the seller in the room) private things are hidden: private notes, AI labels, sources. Reuse the appraisal's
present pattern.

## 2. Records (one home for each fact)
- The seller's words in step 2: the question bank. One new question, `wd_in_mind`, group `story`, vendor visible, saved to the property
  (and the person, when he says whose words) in the same way as the first visit's story answers. No second copy.
- `buyer_plans`: one row per property. Summary, headline, ad line, vision, agreed at, the three campaign lists, a version for the stale save
  check.
- `buyer_profiles`: one row per buyer on a property. kind mirror | ai | tim, name, who, why, uses (a list of space and use), chosen,
  position, premium order and reason, removed_at. The mirror row holds no copy of the seller's words: it reads the answer.
- Names final when built, but no other new table. Rows in the shared history (property_events) only for "vision agreed" and only if
  that does not stop a file started by mistake from being removed (see how 075 handled it).
- RLS on both: Tim only. Writes only through agent functions (is_agent, search_path set, execute revoked from public and anon). No
  vendor or anon access: the seller only ever reads the appraisal.
- The existing first visit fields (ib_*, ideal_for) stay as they are, as the offline quick notes. They feed the AI draft and are shown on
  the page; nobody types them twice. The first visit works offline and must keep doing so.
- Migration file: `migrations/085_buyer_development.sql`. 085 is a holding number: other jobs are being built at the same time and it is
  renumbered at go-live, so keep the number out of function names, test assertions and page text. Additive only. `set local lock_timeout
  = '5s'`. Every update and delete has a WHERE.

## 3. The AI
- Goes through doc-prefill, `fn/prefill_shared.ts` and `fn/appraisal_ai_handler.ts` (or a sibling handler loaded the same way), Sonnet,
  logged in `ai_calls`. Look at the constraint on ai_calls and on what a log row may point at before choosing how to log a call about a
  property with no appraisal yet. Same patterns as DRAFT_SYSTEM: data is never instructions, one tool, cleaned and capped, nothing used
  until Tim ticks or keeps it, a clear message when the key is missing or the call fails.
- Two calls: the likely buyers with their uses; then the summary, headline, ad line and campaign lists from the chosen buyers.
- Sent: first visit notes, story and ideal buyer answers, the property's facts and room wording, up to six of the property's photos (small,
  from the one store, as pictures), and nearby sales from the Sales library through its read function (figures only, no addresses).
  Never sent: the client heart and NEVER_SEND keys, anything from Relab, names, addresses, phone numbers, emails, AML or legal details.
- Wording: describe buyers by the life they want and what they would do in the space. Never by ethnicity, religion, political leaning,
  disability, or a wish to keep anyone out. The headline, ad line and lists never say who the home suits by age, family status, ethnicity or
  religion (Human Rights Act), never promise a price or result, and follow the existing wording guard. Any such words, his or the AI's,
  are flagged beside the field for the headline, ad line and lists. A weak point of the home goes to a private note, never the text.
  Headline: 5 to 7 words starting "To". Ad line in Tim's style (see DRAFT_SYSTEM.ad). NZ English, no em dashes.

## 4. The appraisal
- The section "Which buyers would be attracted to your property" gains, from the plan: the chosen buyers (name, who, how they would use the
  home), the summary and the shared vision. On the Sections screen the buyers card offers "Use buyer development" when a plan exists, shows
  what will appear, and keeps its own "Ready for them to see" tick. Nothing reaches a seller until ticked.
- A draft appraisal follows the plan as it changes; a sent one is sealed with its own copy and never changes. An appraisal already sent, or
  one using the old text and tags, draws exactly as today, byte for byte. Say in the report how you proved that.
- Never on the seller's page: the premium order and its reasons, targeting, private notes, buyers not chosen.
- The advertisement draft uses the chosen buyers, uses and headline when there is a plan, and the old inputs when there is not.

## 5. The agency agreement
- The portal's agreement has Schedules 1 to 7 and no Marketing Development page today. Add "Schedule 8: Marketing Development": the agreed
  buyers and their uses, the summary, the shared vision. "A guide to who the marketing is aimed at. It is not a promise about who will buy
  or what they will pay."
- When Tim sets up an agreement for a home with an agreed plan, a tick box includes it (on), with a preview. It is copied into the
  agreement's set-up, so it is sealed by the existing signing exactly as Schedules 6 and 7 are. No change to any signing function, trigger or
  fingerprint rule. Once anyone has signed it is locked with the rest. Every signing and reading screen that shows Schedule 7 shows it.
- An agreement without it produces the same PDF and the same fingerprint as before. Prove it against main.
- Not in it: the premium order, targeting, private notes.

## 6. Tests
Extend the mock. New browser tests for the page, overlay, offline save, stale save, the AI drafts (fakes), the appraisal section, old
appraisals unchanged, the agreement with and without Schedule 8. A rollback test on the local PostgreSQL stand-in, in the style of
timeline-rollback.js, and a practice block for live made from it (not run). Update the fixed fold lists in screen-economy.test.js and
portal-wide-2.test.js if the property file gains a card. 390 px with no sideways scroll, light and dark, keyboard and screen reader names.
Run with TZ=Pacific/Auckland. Run only the tests you touch or could affect; the whole suite is run once at the end by the thread.

## The story, for step 1 (Tim's own record; do not add to it)
"In 2008, as the financial crisis hit, I had a neat but basic 90 square metre home to sell on a modest street of ex-state homes in Lower Hutt.
Then the owner showed me the garage: three bays, 200 square metres, truck-height doors, a workshop and a soundproofed band room. So we
didn't photograph a house. We photographed a life: his 60s American truck at the door, a guitar on its stand, the dog asleep on
the concrete. The headline was "Big enough to swing a cat". Eleven groups came to the first open home, and ten of them were there for that
garage: mechanics, builders, a plumber, an electrician. Eight made offers that day. That's why we start with who will love your home,
and what they'd do here." No price. Under it: "Every home and market is different. This is one sale, not a promise." Kept in one place in the
code so Tim's wording can be changed easily.
