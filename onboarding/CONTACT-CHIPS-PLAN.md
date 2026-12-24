# Chips: editing the chips, then contact chips (technical notes)

Technical notes only. The one plan is Tim's central build plan (CLAUDE.md), In progress, 25 Dec 2026, "Bundle D, chips".
Thread "Contact chips 25Dec". Branch claude/project-thread-q2kucw, cut from main cb072b7.

Go-ahead: Tim, 7:45am NZDT 25 Dec 2026 (voice): "Can you coordinate running all the other tasks at the same time? And then have
them built, and then from there it's just a matter of updating the database sequentially." A build only: the practice run needs his
"ready", going live his "put it live".

Contact chips: storyboard `/mnt/project-files/contact-chips/storyboard.html` (read its HTML), answered 17 Dec 9:14pm "1 yes 2 yes - if
they own a property, one day they will sell 3 yes 4 yes 5 yes 6 yes 7 yes", and 9:16pm: an owner he meets is marked a potential seller
but is not a lead. Changed since the storyboard, by his later answers:
- 21 Dec 5:01pm: "Buyer" makes a person, never a lead.
- 22 Dec 10:09am: the chips save as tags, the same tags as Leads and People.
- ASKED 25 Dec, NOT ANSWERED: (1) standard chips are hidden, never renamed; his own can be renamed or removed; (2) "Edit these chips"
  sits under every list he can add to; (3) no "Open home" start button (21 Dec: open home check-ins go straight to LockedOn), the
  "Open home" chip stays. Build (3) as recommended: no button. Build the panel for the contact chips now (storyboard screen 7). Do NOT
  put the panel on Comparables or the First visit until the thread says he has answered. Keep "rename" easy to change.

## Shared with other threads
- "Pipeline views 25Dec" (branch claude/project-thread-odo6ut, its onboarding/PIPELINE-PLAN.md) owns the how_met check, leads.source,
  crm_tags, crm_contact_tags, `agent_person_tag(p_contact uuid, p_name text, p_on boolean)` and `agent_tags()`, and is rebuilding the
  Leads and People screens. It goes live first. Never create or replace any of those here. Its source keys: spotted, letter,
  door_knocking, event, community_group, referral, relationship, online, sales_report, phone, open_home, other.
- Until its migration lands, tests use a small stand-in of that function and the wider how_met check, in a separate test-only file that
  is marked for removal. The mock does the same.
- Keep edits to Leads, People and the person page to the few lines needed, so the two branches merge.

## Database: `085_contact_chips.sql` (number provisional; additive; NOT applied; live is READ ONLY, no rollback blocks on live)
Read each live function body first (`pg_get_functiondef`, read only) before replacing any.
1. `tap_list_extras.hidden boolean not null default false`: a standard chip he has hidden is a row with hidden true. `agent_tap_extra`
   on: also sets hidden false. New `agent_tap_hide(p_list, p_item, p_on)`. New `agent_tap_rename(p_list, p_from, p_to)`: only a live row
   that is his own (not hidden); the old name is set aside, the new one added (or brought back), in one step. Nothing is deleted.
2. `crm_communications`: the channel check gains `event`; new `client_key text` (same format as leads.client_key, unique where not
   null); new `met jsonb` (the chips exactly as tapped at that meeting: how, who, sit, run name, street, place) and
   `met_tidied_at timestamptz`. Find every reader of channel and every label list, in SQL and in the page.
3. `person_links.source` check gains `met` (source_id = the touch's id), so a possible match waits as today's "Same person?" question.
   Check every reader of person_links, and `agent_person_link_resolve`, for a source it does not know; the question must show on Home
   and on the person, and both answers must work.
4. `agent_met_save(p jsonb)`: one meeting, one transaction, safe to send twice with the same client_key (two at once too: same lock
   pattern as 060). Input: client_key, at, how (chip text), who (one), sit (many), run {kind, name}, address or place, property_id,
   different, owns, name, phone, note.
   - At least one of name, phone, address, place or note, plus a "who".
   - Might sell: a lead through `agent_lead_create` (its address matching and its refusals unchanged, so the phone's kept captures ask
     "Same place?" as today), with a person always made even with no name (as a number-only person is today), so the chips have
     somewhere to live. The lead's source from the how chip.
   - Buyer, Neighbour, Just met: a person only, found or made through `person_find` and `lead_possible_same`, relationship `contact`
     when new (they are not a lead); an existing person's relationship never changes. Never merges anyone by itself.
   - A phone number goes through `lead_method`, given.
   - An address with a number: "They own it" on makes the owner link the way `agent_contact_owns` does (one record per property) and
     adds the tag "Potential seller"; off makes an `occupier` link. Neither starts a timeline, a lead or a property file. Check readers
     of crm_property_links so an occupier never reads as an owner. A suburb only is kept in `met.place` and shown, never a property.
   - how_met, met_on (New Zealand date) and how_met_note only when the person has none yet, through `agent_contact_save` so it is logged.
     Door knock door_knocking, Open home open_home, Event event, Phone call phone, Portal enquiry online, Someone told me referral,
     Spotted online online, his own chips other; the note carries the chip's words and the run's name where they add something.
   - who and every sit chip saved as tags through `agent_person_tag`.
   - "Happy to get updates": marketing_consent opted_in with source "Said yes in person" (or the how chip), dated, logged. Never over an
     earlier opted_out: say so in the answer instead. Nothing is sent, and nothing goes to LockedOn or ActivePipe.
   - One touch: door_knock, open_home, event, call or other, linked to the person, the lead and the property where there are any.
   - Temperature is Tim's to set: never changed.
5. `agent_met_tidy()`: people saved this way in the last 30 days with no name or no situation chip and not tidied, for Home.
   `agent_met_tidied(p_touch, p_on)`.
Every new function: security definer, search_path public, is_agent() first, revoked from public and anon. Internal helpers revoked from
authenticated too. Every UPDATE has a WHERE (safeupdate). Locking: read onboarding/tests/sales-report-race.js and
contact-profiles-race.js; Tim's own taps lock in opposite orders, so take rows without waiting and retry.

## Pages
- Home and Leads: "Out and about?" with Door knocking, An event, Just one person. Leads: one small link or button beside + New.
- The capture screen (storyboard 2 to 4): run line at the top (name, how many saved, End run), three chip rows with + Add and "Edit
  these chips", street kept so only the house number is typed, "They own it" tick beside the address (off until tapped), first name,
  phone, a word more. Save, next and Save, done. Event asks its name once. A run survives a reload on that phone and ends by itself
  after 12 hours.
- No signal: the same kept-on-this-phone store as quick capture ('mre-capture'), same states, a kept meeting sends with
  `agent_met_save`; old kept captures still send with `agent_lead_create`. The page opens with no signal (offOk).
- Home: "To tidy" under Needs you (storyboard 5): add a name, tap situation chips, Done.
- Person page: how they met and the chips as tags (Pipeline views draws the tags; add only what is missing). No "Send to LockedOn"
  button.
- `property-lists.js`: MET_HOW, MET_WHO, MET_SIT as tap lists met_how, met_who, met_sit. The four "who" chips decide what is saved, so
  they can't be hidden, and his own "who" chip behaves as Just met.
- 390 px with no sideways scroll, 44 px taps, light and dark, NZ English, no em dashes.

## Tests
Browser tests against the mock (the mock's rpc has .then only), a rollback block on the local stand-in, a two-session race test, and a
practice block for live. Invented people and streets only. Test set-up: TZ=Pacific/Auckland.
