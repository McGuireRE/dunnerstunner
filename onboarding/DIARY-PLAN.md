# The Diary, passes 1 and 2: build brief

Technical notes only. The plan is Tim's central build plan (its "Diary" section). Tim, 25 December 2026, 7:58am: "Yes to 1 2 3 4 6. No to 5."
That approves the look, a Diary tab beside Home with "Write a note" on every person, property and lead, talking through the phone keyboard's
own microphone (no recording is made or kept), entries that stay when a person or place is removed, and passes 1 and 2 built together.
Not in this build: reports, the seal and sharing (pass 3), and a first visit filing an entry by itself.

## Rules that never bend
- (Changed by 116, Tim, 2:31pm 28 December 2026: see "Sealing by hand" at the end.) His words are open until he seals them, and what they said before is
  always kept. Once he seals an entry nobody can change or delete it, and a correction is a new entry. Where this plan says "locked", read "sealed".
- The AI never adds a fact. A gap is a question or a line that says it isn't recorded. Nothing the AI writes counts until he approves it.
- Short notes file as written: never make him answer anything. Every question can be skipped.
- Personal matters sit apart, never mentioned in the account, the list or the search.
- Tim only. Nothing is shared, emailed, or sent to LockedOn or ActivePipe.

## Database: migrations/109_diary.sql (a holding number)
An entry is a `crm_communications` row; its tags are `crm_communication_links`. The header of the migration says the rest. The page calls:
- `agent_diary_add(p)`: client_key, channel, direction, `at` (a time) or `on` (YYYY-MM-DD, a day with no time), phone_at, words, source
  (diary, person, property, lead), corrects, tags [{kind, id, label}], files [the client keys its photos are filed under], step {title, due_on}.
  Safe to send twice: the same key answers the entry kept, with `differs` true when what was sent isn't what is kept, and the phone then keeps
  the new words. `at` must say its offset; at_clock (true when it came from the phone's clock) and sent_at (the phone's clock now) put a wrong
  clock right. Answers the full entry.
- `agent_diary_get(p_id)`, `agent_diary_list(p)`: q, filter (calls, in_person, to_approve), person, property, lead, before {at, id}, limit.
  The list answers {entries, more, to_approve}.
- `agent_diary_tags(p_id, p_tags)`, `agent_diary_answer(p_id, p_batch, p_items)`, `agent_diary_personal(p_id, p_key, p_body)`.
- `agent_diary_account_edit(p_id, p_from, p_body, p_basis)` (p_basis: the entry's `basis` as he saw it), `agent_diary_account_approve(p_account)`.
- `agent_diary_steps()`, `agent_diary_step_done(p_task)`: next steps from the diary that no lead is carrying.
An entry: id, channel, direction, words, happened_at, day_only, recorded_at, phone_at, days_late, pre_diary, corrects, source, tags [{kind, id,
label, removed}], corrections, files [{key, id, ...}, id null while still on the phone], step {title, due_on, id, done_at, changed}, clock_off,
to_approve, approved_at, approved_stale; and basis; and in full: answers
[{question, answer, at}], versions [{id, version, made_by, body, gaps, flags, made_at, approved_at, stale}] newest first, personal, tag_changes.
`flags` are [{kind, text, find}]. A time he typed is refused when it is more than two minutes ahead, never moved. `properties.replaced_by` (new) says
which home a joined one became, so a note written with no signal lands on the right one.

Area reports (086): "I've sent it" files a touch and "Not sent after all" used to delete it. 109 replaces `agent_area_report_sent` so the
entry stays, with the correction "Not sent after all." under it, about the same people and places. The lead's mark, the last contact and the
report itself go back as before. On screen those entries say "Filed for you by the portal", not "Your words", with nothing to write up.
109 replaces eight live functions in all, and stops if any has changed first.

## AI: doc-prefill modes (fn/diary_ai_handler.ts)
`{mode: 'diary_questions', entry_id}` answers {ok, questions: [text]}. `{mode: 'diary_account', entry_id}` saves a version and answers {ok,
account_id}; read the entry again to show it. Not ok: {ok: false, reason, message}, and the message is shown as it is.

## Screens (the approved drawings: project files diary/storyboard.html and diary/pictures)
New engine `onboarding/src/diary-core.js`, pure functions (no page, no network), added to build.py like the other *-core.js files:
chips and labels, happened and recorded wording, days-late wording, tag suggestions from his words, when to offer the questions.
1. Diary tab (`/diary`): footer order Home, Diary, Properties, People, Leads, Appraisals. The list by day, newest first; search; filters
   Everything, Calls, In person, To approve (with its count); "+ New entry"; more on scrolling or a button. Entries still on the phone show on
   top, marked "On this phone, not sent yet".
2. Add a note (`/diary/new`, with ?person=, ?property=, ?lead= or ?corrects=): the words box first; How chips Call, In person, Text, Email, Open
   home, Door knock, Letter, Note to self; When chips Just now, Earlier today, Another day; a photo; a next step with its day. "Just now" is a
   time. "Earlier today" and "Another day" are a day with an optional time: with no time given, none is ever shown or guessed.
3. Who and where: suggested tags from his words (people, properties and leads already loaded, matched by name or address), each to be tapped on;
   the ones he came from are on already; search for others. One button, "Save". A photo needs a person or a property to sit with.
4. Saved entry (`/diary/<id>`): the locked words exactly as typed (line breaks kept, escaped), Happened, Recorded, "Recorded N days later",
   and when the phone saved it if that was over ten minutes before it arrived. "Add a correction", "Fix the tags". Corrections listed under it. A
   removed record's tag is not a link and says "file removed".
5. Person, property and lead pages: the Diary takes the place of Touches: the one-tap chips stay, plus "Write a note". Old touches say "From before
   the diary". The portal's own logs (emails, opens, signings) stay in their own lists.
6. Longer talks: 40 words or more, or he taps "Fill the gaps": "A few gaps", one question at a time or all on one page as drawn, each with a
   Skip, and "Skip all". Never opens by itself in front of a short note.
7. Account to approve: "Write it up", the tidied text, "Not recorded: ..." lines, what to check beside it, his locked words under it, "Personal,
   kept apart", Edit and Approve. Earlier versions can be opened. Stale (he added words since): say so, offer "Write it up again".
8. Home, Needs you: accounts to approve (one line with the count) and diary steps due, each ticked off there.

The account screen always asks him to read it beside his words: code can point out figures, names, a lost "not" and notes left out, not everything.

No signal: extend quick capture's queue (the `mre-capture` store), never a second one. An entry is put in the queue first, then sent, so words
are never lost: the box is cleared only once the queue has it. The draft being typed is kept on the phone too. Sent oldest first; one that is
refused stays, with the reason, and can be opened, put right and sent again; it is never dropped by itself. Photos go through the existing
uploader after the entry, under the keys the entry already lists. Signing out must not send one person's queue as another.

## Tests
`diary-core.test.js`, `diary.test.js`, `diary-no-signal.test.js`, `diary-account.test.js`, `diary-two-tabs.test.js`
(a slow photo, two tabs, a line carried from a lead), `diary-fn.test.js`; the mock answers the functions above
with the same rules (locked words, same key twice, refusals in the same words). Existing tests that check touches or the footer are updated, never
weakened. Local database: `diary-rollback.js` (practice run) and `diary-race.js`.

## Go-live
After Pipeline views (107, 108) and Portal security (100). Practice run first, on Tim's "ready": `tests/diary-practice.sql` in one call (about 1.5 s
on the stand-in, 20 s cut-off), after those three are on; it raises at the end and keeps nothing, and should say "314 checks passed, none failed".
Then migration 109, then the page (one push for the batch), then `doc-prefill` pinned to the commit (verify_jwt as it is now). No new secret, bucket or
scheduled job. Undo: put the page and doc-prefill back and leave the database as it is: entries stay readable as touches on the person and lead
pages, and nothing written is lost.

097 (doubles) is live, and 109 is fitted onto it (25 December 2026):
- 109 carries 097's `lead_person_join` and `agent_goal_double_join`, with their live fingerprints in the guard (eight functions in all, checked against live 26 December with 098 on, with `double_plan` for one sentence).
- Joined leads: an entry that names both keeps one tag. A diary step on the lead that goes stays beside its entry, in Needs you.
- Joined homes: 097 sets `properties.replaced_by`, and the trigger `properties_diary_replaced` moves the tags.
- "Use that record": the old place points on only when nobody else is there and it is let go. Otherwise it stays a place of its own, and only
  that lead's entries move.
- The stand-in to test on is `cp_tpl` from tests/campaign-build.sh with 098 on it (called tx098 in the tests).

## Fitted onto batches 1 and 2 (27 December 2026)
- Its number is 109. It goes on after 107, 108 (Pipeline views) and 100 (Portal security), and stops by itself if any of the eight functions it replaces has changed.
- A meeting saved with Contact chips (101) is a Diary entry: 101's `client_key` column is shared, its chips show on the entry, and only 101's two later notes (`met_said` once, `met_tidied_at`) can still be written on it.
- A meeting says who, where and which lead on one link row, which 101 reads for ownership. Fixing its tags makes that row again from the only one of each kind, or else the one it was saved with.
- "Last in touch" on the tiles and the map leaves out corrections and area reports marked "Not sent after all". A correction is always a note.
- Known limits, both only when a meeting arrived late and "Same person" is tapped afterwards: a home, person or lead taken off a meeting and left off is no longer read as part of it, so an ownership ended in between can come back; and joining two leads made that way does the same (older, 101's `met_owned_at`, without the Diary too).

## Sealing by hand: migrations/116_seal_by_hand.sql (28 December 2026, NOT live; after 112 to 115)
Tim, 2:31pm: "immediately sealing diary notes automatically is a problem. please remove the automatic sealing, and make sealing a manual feature at any
stage. sealing should be offered once a property is transacted." By card, 2:45pm: "Yes, open them all" (the 10 entries already on live).
- Saving never seals. An open entry has Edit (`/diary/<id>/edit`): words, how, day and time, saved as he types by the shared keeper (113), with the
  earlier wording kept each time one visit takes over from another, and any wording a saved account rests on (`diary_earlier`), shown folded under the entry. A meeting and a correction: words only. A line the portal filed: none.
- "Seal this entry" is on every open entry and asks first. It takes the entry's open corrections with it, only if nothing has changed since he saw it
  (`seen`). A sealed entry takes corrections and tag fixes, never new words. It can't be unsealed.
- Offered, never done: when a home's file is sold (unconditional) or settled and has open entries, Home's Needs you and the home's own Diary say so.
  `/diary/seal/<home>` lists them, ticked unless one is also about another home. "Not now" is kept until the stage next changes, so once more at settlement.
- An account rests on the words it was written from: change them and it says so, and can't be approved until it is looked at again.
- What Tell Claude drafts is kept, not locked: same path, open like any other.
- Deleting. Tim, 9:16pm: "I also want to be able to delete entries if they are not sealed. I accidentally tapped "call" earlier." Delete is on every open
  entry and correction, and asks first; beside an entry a one-tap chip has just made, "Undo" does it in one tap. It leaves every list, page, count, search
  and account, "last in touch" goes back to the contact before, and its next step goes too if it is still to do. "Deleted entries" at the foot of the Diary
  lists them, each with "Put it back", which puts everything back as it was. Not for a sealed entry, one with a sealed correction, or a line the portal
  filed. A meeting's person, tags, home and lead stay, and photos stay with their files. While deleted, nothing can be added to it.
  The row is never dropped (`removed_at`): its links come off into `removed_kept`, and nearly every reader finds an entry by its links. ANY NEW FUNCTION
  THAT READS crm_communications WITHOUT ITS LINKS MUST LEAVE OUT ROWS WITH removed_at SET (corrections: use `diary_under`). The one
  left alone: "Same person?" (101) still says which meeting the question came from, deleted or not.
  Left as it is: a lead moved to another home's record while its entry is deleted, with someone else still at the old one: put back, the entry is on the old home.
  And: the wrong person tapped, the tags put right, the day changed, then deleted: the wrong person keeps the first day as "last in touch".
- "Not sent after all" on an area report works "last in touch" out from the entries that stand (116), not from what it remembered when it was sent.
- Tests: tests/seal-build.sh (the local copy, sl_tpl), seal-rollback.js and .sql (builds seal-practice.sql, which undoes itself), seal-race.js, seal.test.js, diary-edit.test.js, diary-delete.test.js.
- Go-live: 112 to 115 first, then 116, the page, then tell-claude (its wording only). Undo: the page back; the database can stay.
