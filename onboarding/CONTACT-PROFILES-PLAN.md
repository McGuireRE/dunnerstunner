# Contact profiles: every contact fully editable (migration 072)

Technical notes only. The one plan is Tim's central build plan (see CLAUDE.md): its In progress entry of 21 Dec 2026
("Contact profiles: every contact fully editable"), and Tim's decisions of 21 Dec 8:25pm. Thread "Contact profiles 21Dec".

Tim's words (21 Dec 2026, NZDT): 3:27pm "it looks like all contacts need the upgrade so that they are fully editable and
have a full profile"; 8:25pm "All as recommended.  Build it" (to the nine storyboard questions); 8:34pm card "Start now, on
its own branch". Storyboard: https://claude.ai/artifact/12AWosEQLDnVbt9r4Q9L3Q (project files contact-profiles/).

His nine answers, as built here:
1. Everyone in People gets it: leads, contacts, vendors, buyers, lawyers, offer signers. (Quiet List members are not in
   People yet; not this job.)
2. A pen beside each fact (the 3 Dec screen audit), not one big form.
3. New facts as drawn: first and last name, what they like to be called, legal name, firm, temperature, how you met,
   email permission (with how and when), a main phone and email, opted out. Plus today's notes, wants, what they own, and
   people around them, now addable from the person page too.
4. Details that came from a vendor's form, agreement, offer or lawyer link can be fixed on the person. Signed and sent
   copies never change.
5. Changing an email a vendor signs in with asks Tim to confirm first, and sends nothing.
6. Lead or contact still changes only by "I've connected". Temperature is Tim's to set.
7. Every change is kept, with Undo.
8. Sales report readers keep seeing what they typed. Vendors see Tim's fixes on anything not yet signed.
9. (Timing: superseded by his card, built now on its own branch.)

## Checked against the code and the live database (read only, 21 Dec 2026, about 9pm)

- 51 people (36 lead, 15 contact), all kind 'person'. agent_contact_save saves only display_name, notes and the two wants.
- agent_contact_method removes only methods whose source is lead or tim; 19 methods come from agreement_people,
  property_people, offer_signer or lawyer_link and can't be fixed or removed today.
- temperature: all 'dormant', shown read only. Its four values (check constraint): dormant, warming, timeframe,
  in_transaction; page labels LEAD_TEMP: Dormant, Warming, Has a timeframe, In a transaction. Use these four; the
  storyboard's Hot/Warm/Cool were drawn before this check.
- marketing_consent: all 'unknown' (values unknown, opted_in, opted_out), with consent_source and consent_at; never shown.
  068 reads it: a report "yes" never overrides an earlier opted_out, and sets opted_in with source 'Dunedin sales report'.
- first_name/last_name (7 set), preferred_name (2), legal_name (9), organisation_name (5), lead_source (51: the system
  origin: lead, property_people, agreement_people, offer_signer, lawyer_link, sales_report). crm_contact_tags is empty.
- People around them (crm_relationships) can only be added from a lead (agent_lead_person with an "as" part).
- No draft agreement exists today (2 countersigned, 1 ended).
- Vendor access reads property_people.email and user_id (is_property_party, repo_party, appraisal_vendor_ok,
  qa_priorities_mine), open prelistings.contact_email (pl_mine, is_property_party), agreement_people.user_id, and the
  person record's emails (qa_mine: any email on the person not marked found reads that person's own answers).
- property_people is written by the property file page directly (legal_name, pref_name, email, phone, name_from 'agent').
  Its trigger person_link_pp runs person_link on every change of names, email, phone, role or name_from. person_link keeps
  the row on its person when the link's matched_by is 'tim', or when the email is already on that person and the name fits;
  otherwise it re-matches (and may move the row to another person or flag a doubt).
- appraisal_vendor_ok needs the signed-in email in the sealed snapshot's recipients AND on property_people (or an open
  prelisting). So after a vendor's email changes, an appraisal already sent to the old email opens for neither address.
- There is no history for a person. property_events (the shared property history) needs a property_id and is immutable;
  shared_record_log is an error log. So 072 adds one small log for changes to a person (Records map row added first,
  21 Dec 2026).

## A. Database (072_contact_profiles.sql, additive; NOT applied)

1. crm_contacts gains three nullable columns: `how_met text` (check: door_knocking, open_home, event, referral,
   sales_report, online, letter, phone, other), `met_on date`, `how_met_note text` (check length <= 200).
2. New table `crm_contact_changes` (one row per change Tim makes to a person): id uuid pk default gen_random_uuid(),
   contact_id uuid not null references crm_contacts on delete cascade, at timestamptz not null default now(),
   by text not null default '' (auth email, <= 254), what text not null (check: names, temperature, how_met, consent,
   notes, want, method_add, method_edit, method_remove, method_main, method_opt_out, method_given, owns_add, owns_remove,
   around_add, around_remove), target uuid (the method, link or relationship row, when there is one), label text not null
   (<= 400; the plain line the page shows, e.g. "Name: S Ritchie to Sam Ritchie"), before jsonb not null default '{}',
   after jsonb not null default '{}', copies jsonb not null default '[]' (each property_people or prelistings row this
   change also wrote: table, id, field, old, new, address), undo_of uuid references crm_contact_changes (set on a row that
   undid another). Index (contact_id, at desc). RLS on; agent select only; no insert, update, delete or truncate for anon or
   authenticated; immutable (the existing no_change() trigger before update or delete, as property_events). Only the
   security-definer functions below write it.
3. `agent_contact_save(p_contact, p)` keeps its signature and every key it takes today (name, notes, want: quick capture
   and the lead screens send these). New keys, each optional, each logged as its own change row when it changes something:
   - `names`: {first, last, preferred, legal, firm}. display_name = trim(first || ' ' || last); refuse "Add their name"
     if that is empty. Each field trimmed, control characters removed, <= 200. Saves first_name, last_name, preferred_name
     (null when empty), legal_name (null when empty; refuse a joint name "A and B" / "A & B" with "One person's name
     only", using person_joint), organisation_name. One change row 'names' with before/after objects of all five plus
     display_name. Copies (answer 8): when legal or preferred changed, for each property_people row linked to this person
     (person_links source property_people, contact_id = this person) whose role <> 'former' and whose property is not
     removed: first set that link's matched_by = 'tim' (Tim's own say that the row is this person, so person_link keeps
     it), then set legal_name = the new legal name with name_from = 'tim' (only when a legal name is given; an emptied
     legal name leaves the file's name as it is) and pref_name = the new preferred name. Each copy recorded in the change
     row's copies with the property's address. agreement_people, prelistings, offer signers and lawyer links are never
     written (signed and sent copies stay; a prelisting's name is what the vendor typed). The sales report's typed name
     (report_signups) is never written.
   - `temperature`: one of the four values. Logged.
   - `how_met`: {how, on, note}; how null clears all three. Logged.
   - `consent`: {state: opted_in | opted_out | unknown, how, on}. unknown clears consent_source and consent_at. opted_in
     or opted_out: consent_source = how (<= 200, may be empty), consent_at = on (a date, default today) as noon NZ time.
     Logged. Nothing is sent and nothing goes to ActivePipe or LockedOn.
   - Existing `name` (one field): still works (sets display_name only), now logged as 'names'.
   - Existing `notes` and `want`: unchanged behaviour, now logged ('notes' with before/after text; 'want' with the want's
     before/after fields).
   - Nothing changes relationship (answer 6): lead to contact stays with agent_lead_connect.
4. `agent_contact_method(p_contact, p)` keeps every existing key (add, given_now, remove) and adds:
   - `edit`: {id, value, label}. Same checks as lead_method (kind kept; email lower-cased and checked; mobile/phone kind
     follows the number as lead_method does). Refuse "They already have this" if the person already holds that value
     under that kind. For an email: refuse "That email is on <name>'s record" (with that person's id in the error detail
     or the returned json, so the page can link there) if a non-archived other person holds it. The method keeps its
     source and got.
   - `main`: {id} sets is_primary on it and clears it on the others of its group (email; mobile and phone together; else
     its own kind).
   - `opt_out`: {id, on: true|false} sets or clears opted_out_at.
   - `remove` is now allowed for any source, except a sign-in email (below), which is refused: "<Name> uses this email
     for their property pages. Change it to their new email instead, or take them off the property file."
   - Sign-in email: an email whose value equals (lower) the email of a property_people row linked to this person with
     role <> 'former' on a property that is not removed, or the contact_email of a prelisting linked to this person with
     status <> 'closed'. Editing one needs `confirm: true`. Without it the function changes nothing and returns
     {needs_confirm: 'signin', places: [addresses], sent_appraisal: true|false} (sent_appraisal: a sealed appraisal
     snapshot of one of those properties lists the old email among its recipients). With confirm: the method's value
     changes, then (after setting each link's matched_by = 'tim') each of those property_people.email and open
     prelistings.contact_email values equal to the old email becomes the new one. Each copy recorded.
   - An email on an agreement_people row of an agreement whose status is not countersigned, ended or cancelled, and that
     row unsigned: refuse the edit and the removal with "<Name> has an agreement in progress for <address>. Change their
     email on the agreement first." (None exist today; nothing here writes agreement_people.)
   - Phone copies (answer 8): editing or removing a mobile or phone whose normalised value equals a linked current
     property_people.phone (same rows as above) writes the new value (or '' on removal) there too, matched_by 'tim' first.
   - Every call that changes something writes one change row (method_add, method_edit, method_remove, method_main,
     method_opt_out, method_given), with the whole method row in before/after.
5. `agent_contact_owns`: unchanged behaviour; add and remove are logged (owns_add, owns_remove, the link row in after or
   before).
6. New `agent_person_around(p_contact, p)`: p.as one of LEAD_AROUND's keys (partner, family, referred_by, lawyer,
   neighbour, friend, other); either p.contact_id (someone already in People, not archived, not this person) or new
   details {name, mobile, email} matched with person_find exactly as agent_lead_person does: a match by email with a name
   that fits is that person; a doubt or a name that doesn't fit is refused with "There's already someone like this:
   <name>. Choose them from People instead." (their id returned so the page can offer them). A new person is made as
   agent_lead_person makes one (relationship 'lead', marketing 'unknown', lead_source 'tim'), with the given details
   marked given. Inserts crm_relationships (from this person to them); a duplicate is "Already there". p.remove with
   p.id removes a relationship row this person is on. Logged (around_add, around_remove).
7. New `agent_person_change_undo(p_change uuid, p_confirm boolean default false)`: Undo for the newest change of its
   thing only. A change can be undone when: it is not itself an undo, nothing has undone it yet, no later change on the
   same person has the same what-group and target (names, temperature, how_met, consent and notes are each one thing;
   a want is its type; methods, owns and around by target), and the current values still equal its after. Otherwise
   refuse "This was changed again since. Undo the newer change first." It re-applies before through the same code paths
   (so every check above applies, including the sign-in confirm, returned as needs_confirm when p_confirm is false), puts
   each recorded copy back where the copy still holds the value this change wrote, and writes its own change row with
   undo_of set and the label "Undid: <original label>". method_add undo removes the method; method_remove undo puts the
   row back with its kind, value, label, source, got and found marks; around and owns likewise.
8. `agent_person_get` and `lead_person_json` add: first_name, last_name, organisation_name, how_met, met_on, how_met_note,
   consent_source, consent_at, lead_source, and per method is_primary and signin (true when it is a sign-in email, with
   places). agent_person_get also adds `typed_name` (the newest report_signups row for this person: first and last name
   as typed) and `changes`: the newest 50 change rows (id, at, by, what, label, undo_of, undone: an undo row exists for
   it, can_undo as in 7). Around rows gain their relationship id.
9. Locking (onboarding project memory, portal-db-locking): Tim's own taps lock leads, people and person links in opposite
   orders. Every function above that writes more than the one person row (names with copies, method edit with copies,
   around, undo) takes all its rows inside one begin ... exception when lock_not_available block with nowait, retries
   with short jittered pauses (8 tries, about 2.4 s) and then raises "Busy, try again" (068's report_public_more is the
   pattern). Recheck anything chosen by an unlocked read after locking. Prove it with a two-session race test on the local
   stand-in with a control that does deadlock (onboarding/tests/sales-report-race.js is the template).
10. Grants: each new or replaced function security definer, search_path public, is_agent() first, execute revoked from
    public and anon, granted to authenticated as today's functions are. The guard trigger functions on signed records are
    not touched. agreement_people is never written.

## B. The person panel (profPersonHTML / profPersonWire; lead page and people/<id>)

Phone first (390 px, no sideways scroll), light and dark, NZ English, no em dashes, plain warm words. Reuse the panel's
pf-facts tiles; add one small pen button (aria-label "Change <fact>") at the right of each editable tile's value. Tapping
a pen opens that fact's editor in place under the tile (one open at a time; Cancel and Escape close it; Save shows
"Saved" at the tile after the redraw, as the name tweak does today). The current single "Change name" button and box
(PR 22) are replaced by the name editor.

Tiles, in order: Name; Likes to be called; Legal name; Firm (shown only when set; all four open the name editor);
Lead or contact (no pen); Temperature; How you met ("Not noted" when empty); Emails from you ("Not asked", or "Yes, <how>,
<date>" / "No, <how>, <date>"); each contact detail (as today, with "Main" as a small tag on the main one, "Opted out",
and its given/found mark); Notes; what they want (as today). Then Everything they own (as today). On people/<id> only:
People around them with "+ Add someone around them", Touches, Leads, and a "Changes" fold.

- Name editor: First name, Last name, Likes to be called, Legal name ("as on their ID, for paperwork"), Firm ("for
  lawyers and agents"). Prefilled from the record; with no first and last name stored, split the shown name: the last
  word is the last name, the rest the first name (one word: first name only). When typed_name exists: a note card
  "From the sales report: they typed "<typed>". That stays on their report." When the person is on a property file
  (copies possible): one small line under the editor: "A legal name or a name to call them by also goes on the property
  file for <address>. Signed paperwork keeps what was signed." After saving with copies, the toast says "Saved. Also
  changed on the property file for <address>."
- Temperature: four chips (Dormant, Warming, Has a timeframe, In a transaction); tap one, Save.
- How you met: chips (Door knocking, Open home, Event, Referral, Sales report, Online, Letter, Phone call, Other),
  optional date (date input, default empty), optional note; Save; "Clear" removes it.
- Emails from you: chips Yes / No / Not asked; with Yes or No, "How they told you" (text) and "When" (date, today by
  default); small line "Nothing is sent, and nothing goes to ActivePipe or LockedOn by itself."
- A contact detail: the value (and platform for social), chips "Main" and "Opted out", Save, and "Remove" (tap twice, as
  today). "They've given me this now" stays on a found one. A sign-in email shows a note first, in the ok card style:
  "<Name> signs in with this email. It opens their pages for <address>." On Save the function answers needs_confirm:
  the box shows "Change the email <Name> signs in with? From now on their sign-in and emails use the new one. Nothing is
  sent to them." and, when sent_appraisal, "An appraisal you sent to the old email won't open after this. Send it again
  if they still need it." with "Yes, change it" and "Cancel". Refusals show in place with the function's words; the
  "That email is on <name>'s record" refusal links to that person.
- Notes and what they want: the existing editor, opened by the pen on Notes or on a want tile (or "+ Add what they
  want" when there is none). Same fields as today.
- People around them (people/<id>): "+ Add someone around them" opens: Who are they (LEAD_AROUND), then either "Someone
  in People" (a search box filtering the People list the page already loads with agent_people, tap one) or "Someone new"
  (name, mobile, email; at least a name). Each listed person gets a small "Remove" (tap twice).
- Changes (people/<id>, a fold "Changes <n>", closed by default, newest first, 10 then "Show the other <n>"): each line
  "<day>, <time>" (NZ) and the label; "Undo" on the rows that can be undone; an undone row shows "Undone"; an undo row
  reads "Undid: ...". Undo of a sign-in email change goes through the same confirm. On the lead page, under the panel:
  "Every change is kept on their page" linking to people/<id>.

## C. Tests (every change adds or extends a test; all pass before anything is pushed)

- mock.js: the new keys, functions, columns and the change log behave as the database does (including copies onto
  property_people, the sign-in confirm, refusals, Undo rules).
- New contact-profiles.test.js at 390 px, light and dark: every pen and editor, the name split, typed-name note,
  copies toast, sign-in confirm (with and without a sent appraisal), refusals, Main and Opted out, adding and removing
  someone around them (existing and new), the Changes fold with Undo and its refusal, no sideways scroll, signature pads
  untouched. Update sales-report-leads.test.js's Change name steps to the new editor.
- Database: a rollback test of 072 on the local stand-in (as sales-texts-rollback.js/.sql): every function path above,
  copies, that signed agreement_people rows and fingerprints are unchanged, that qa_mine follows the email change, the
  no_change guard on the log, grants, and lock behaviour; plus the two-session race test. Then a practice block for live
  that leaves nothing behind (run only after Tim's "ready").

## As built (21 December 2026; branch claude/project-thread-gb9x1h; 072 NOT applied)

Where the plan above is silent, the safest reading was taken:

Database (072_contact_profiles.sql)
- `names` wins over `name` when both are sent. display_name = first and last joined; empty first, last, preferred, legal and firm are
  stored as null. The single `name` key still works and is logged as a 'names' change.
- Copies go only for the field that changed: a legal name only when one is given (an emptied legal name leaves the file's), a name to
  call them by whenever it changed (an emptied one writes '' on the file). The copies are written before the person, and the person's
  names are put back after any copy (contact_keep_names), because the file row's trigger (person_link) refills an empty legal or
  preferred name from the file.
- A mobile or phone being edited takes its kind from the new number, both ways (a landline makes it a phone, an 02 number a mobile).
- method_add is logged only when a new row is made (sending one they already have logs nothing). owns_add is logged when the link is
  made or changed. A new person around them is a lead with lead_source 'tim'; the given mobile and email are added through lead_method
  as given (to a matched person too, as agent_lead_person does). "Already there" is checked in both directions. A joint name is refused
  ("One person's name only"). The doubt refusal carries "person:<id>" in the error detail, and the person made in that try is not kept.
- Undo makes no new copies: it puts back each recorded copy only where that row still holds the value the change wrote and is still
  linked to the person. Undo of "They've given me this now" is allowed (it goes back to found). Undo of a want that was first added
  empties its fields (the row stays). Undo of Main puts the main mark back on the one that had it.
- agent_contact_save and agent_contact_method always take the person's rows without waiting (contact_take), so a long hold elsewhere
  answers "Busy, try again" after about 2.4 s. agent_contact_owns writes only its own link row and keeps its plain behaviour.
- The log's time is clock_timestamp(), so several changes in one call stay in order. lead_person_json also gives on_files (the places a
  name copy goes to); agent_person_get gives changes_total and typed_name as one string.
- Known edges: a person with log rows can't be deleted (the log's no_change() trigger stops the cascade; nothing deletes people);
  an insert with on conflict can still wait on another session's uncommitted insert of the same key (as everywhere today).

Page
- Notes and what they want keep their existing editor (the "Notes and what they want" fold); the pens on Notes and on a want, and
  "+ Add what they want", open that fold and put the cursor in the right field, rather than moving it under the tile.
- "Main" can't be cleared from a way to reach them (there is nothing to clear it to); its chip is ticked and fixed on the main one,
  with a line saying it stays main until another is made main. "Main" shows on the main one even when it is the only one.
- Remove for a way to reach them moved into its editor (tap twice). "Saved." shows at the first pen of that fact after the redraw;
  with copies it says "Saved. Also changed on the property file for <address>." (and "Removed. Also taken off ..." for a number).
- People around them: "Someone in People" filters the agent_people list (the 8 best matches; them and anyone already around them left
  out). A doubt shows the function's words with "Add them from People instead" and a link to their page.
- The Changes fold loads the newest 50; "The newest 50 are shown here" when there are more. Undo of a sign-in email uses the same
  question and words as the edit. The lead page has no Changes fold, only "Every change is kept on their page".
- The emails-from-you tile shows the New Zealand day of consent_at; its date field starts at today.
- The PR 22 "Change name" button and box are gone; "Add a way to reach them" and "Add a property they own or owned" stay as they were.
- How you met and Emails from you sit side by side (half tiles), as Lead or contact and Temperature do; "+ Add what they want" sits
  inside the Notes tile. Even so the lead page grows from about 3.4 to 3.7 phone screens; the leads test's limit moves to 3.8, with
  the reason written beside it.
- The "Add someone around them" form is put in on its first opening only, so its choices are not part of the card's text before that.

Review fixes (21 December 2026, after the independent review; 072 still NOT applied). Each has a rollback check on the stand-in (and a
control run against the earlier 072 showed each check failing there) and, where it shows on the page, a browser or mock check.
- Must-fix 1, Tim's say only for the copy: a copy onto a property file row or a prelisting holds its link as matched_by 'tim' only while
  the row is written (contact_pin), then puts the link's own matched_by, doubt, doubt_contact_id, resolved_at and resolved_by back
  (contact_unpin), in names, email and phone copies, removals and Undo's copies back. A file row later reused for someone else moves to
  them (their email never lands on the old person, and qa_mine for them stays false). Checks: "a file row reused for another person after
  a name fix moves to that person", "after the copy each link's match is what it was".
- Must-fix 2: Undo of an email change is refused, before any question, when the email it would take back is now on a current property
  file row or open prelisting of theirs that the change did not copy to: "This email is now used for their property pages. Change it
  there, or edit it here instead of undoing." Where the email only reads their answers (no file row), Undo asks the same question as an
  edit instead (nothing on a file can be left behind), so that case is not refused.
- Should-fix 3: the question now says what is true: "Change the email <Name> uses for their property pages? Emails and new sign-in links
  will go to the new address. If they've already signed in with the old one, that sign-in still works. Nothing is sent to them." The
  sent-appraisal line stays. user_id is never cleared.
- Should-fix 4: a person with any qa_answers row: each email of theirs not marked found reads their answers (qa_mine), so changing it
  asks the same question (answers: true), with "Their answers to your questions will open with the new address, not the old one." or,
  with no file, "Change the email <Name> uses to see their answers to your questions? ...". The tile's note says "It opens their pages
  for <address>, and their answers to your questions." or "It opens their answers to your questions." Removal is not refused for
  answers alone (only for a file row or open prelisting, as before).
- Should-fix 5: contact_pp_rows leaves out a link with doubt set and resolved_at null, so names and phone copies skip it and on_files
  does not list it. Email copies still follow contact_signin (the row's email is what signs them in; leaving it would drift as in 2).
- Should-fix 6: "Someone in People" now asks agent_person_pick(q) (read only, Tim only): up to 20 people not archived, of every kind, whose
  name shown, legal name or name they like to be called holds the typed words, names starting with them first; the page shows 8, leaving
  out them and anyone already around them, with "Lead"/"Contact" and their other names. agent_person_around refuses someone new whose
  name (spaces and case aside) equals the name shown or legal name of someone in People: "There's already someone called <name>. Choose
  them, or add a new person anyway." (ids in the detail, "people:<id>,<id>"); the page offers "Choose them", "Open their page" and "Add a
  new person anyway" (p.new_anyway). A name with "&" is still "One person's name only" first.
- Small: the rollback test names every 072 function exactly (and checks none was there before), so live's contact_send and
  contact_mark_emailed stay in "no other function changed" and out of "helpers open to no one". Control characters in an edited value
  and platform become spaces. Removing the main one makes the oldest left in its group the main one (kept in the change's before as
  promoted); its Undo gives main back when that one is the only other main, otherwise the one put back is not main, so never two. An
  undo can't be undone: "An undo can't be undone. Change it again instead." One Save on a way to reach them is one call (edit with main
  and opt_out; one change row each; a pending question changes none of them). A yes or no that isn't one (remove, given_now, confirm,
  opt_out, current, new_anyway) answers "Something in that request wasn't right" (contact_bool). The browser test adds a name made of
  <, >, quotes and & shown as text on the tile, the typed-name note, the Changes label, the around list and the same-name question.
- Also: the "Saving..." note under Save no longer stays up while the question is asked. The race test gives each new person around them
  their own name (the same-name question would otherwise stop the second case, as it should).

Review round 2 fixes (21 December 2026; 072 still NOT applied). Each has a rollback check on the stand-in (a control run with the round 1
072 fails each), a mock rule, and where the page shows it, a browser check. Marked "(review 2)" in 072.
- Must-fix: an email on someone else's record (not archived) is refused the same way wherever Tim gives a person an email, through one
  helper, contact_email_other: an edit (as before), the Undo of a removed email (before it is put back), and agent_contact_method's plain
  add of an email they don't already have. "That email is on <name>'s record", with "person:<id>" in the detail. lead_method and the lead
  screens' functions (agent_lead_person and the rest) are unchanged and keep their matching. The page shows the refusal with "Open their
  page" under the Add form (#ppMWho) and under a refused Undo in Changes (.pp-chwho). Checks: Tia's email removed and given to Jay (through
  lead_method's path, as the lead screens do), the Undo refused with Jay's id and Jay reading none of Tia's answers; with Jay archived it
  goes through; an add of an email someone else has refused (any case, spaces); one they already have, sent again, not refused.
- Should-fix: contact_signin also answers pp_doubt, pl_doubt and skipped: the rows whose link waits (resolved_at null) on person_find's
  doubt "The same email belongs to more than one person. Check this is the right one." (its words exactly, read from live), and their
  places. An email copy leaves those rows and prelistings as they are; the question lists each: "<address>: we're not sure that's them, so
  it stays as it is." Other doubt kinds keep today's behaviour (names and phone copies skip any open doubt; email copies go). An answered
  doubt is not skipped.
- Every changed line in the five replaced functions now carries "-- 072" (lead_person_json's 'found_on' line, agent_person_get's
  'joined_to' line, the two comment lines in agent_contact_method). Re-diffed against the stand-in's definitions, whose pg_get_functiondef
  md5 equals live's for all five (read 21 December 2026): only marked lines differ.
- The Undo of "Taken off people around them" is refused when the other person is archived now: "They're archived now. Bring them back
  from People's Archived fold first." Brought back, it goes through.

Review round 3 fixes (21 December 2026; 072 still NOT applied). Each has a rollback check on the stand-in (a control run with the round 2
072 fails each new check), a mock rule, and where the page shows it, a browser check. Marked "(review 3)" in 072.
- Should-fix 1, an emptied legal name: the next save of a property file row runs person_link, which fills an empty legal name from the
  file (and with a new first and last name can move the row to someone else). contact_names_apply now refuses emptying the legal name
  while the person has a current property file row (role not former, the file not removed, a row waiting on a doubt included, since
  person_link runs on it all the same): "Their legal name is on the property file for <address>. Change it to the right name instead of
  clearing it." (contact_legal_on_file). With no file it can still be emptied. An Undo that empties a legal name is refused only where a
  file row would fill it again once the Undo's copies are back (a name of one person, not from an appraisal), so the Undo of a legal name
  added to someone known only from an appraisal still lands. Checked: a changed first, last and legal name, then the file row's phone
  saved: the person keeps Tim's legal name and the row stays theirs, its match as it was.
- Known edge, not fixed: a row waiting on a doubt is skipped by the copy, so it keeps the old name; its next save with that name no longer
  fits the person and person_link moves it to a new person with a doubt for Tim (the person's own names stay). The email then sits on both
  people until Tim answers the doubt. The rollback test shows this as it is.
- Should-fix 2, Undo offered then refused: contact_change_can_undo (and so can_undo in agent_person_get) is false where the Undo would be
  refused for "That email is on <name>'s record" (an email edit or removal whose old email someone else, not archived, has now:
  contact_email_holder, the check contact_email_other uses) or for the legal name above. agent_person_change_undo checks only
  contact_change_open (the newest of its thing, still as it made it) before its own checks, so an Undo sent from a page drawn earlier says
  the real reason, with the link to that person, not "changed again since". Checked with the reviewer's case: another person shares the
  old email, Tim changes it (confirmed): no Undo; once the other person is archived, Undo is offered again.
- Small: agent_contact_method's add and edit of an email, and agent_person_change_undo for an email's removal or edit, pass person_find's
  own lock key ('lw0-person:' || the lower email) to contact_take, which takes it without waiting with the person's rows (no new lock
  order). Race test case "email": one new email added to two people at once: the first lands, the second is refused as on the first's
  record; its control (no key) lets both pass.
- Not changed: the other Undo refusals (an email the file took up since, "They already have this", someone archived since, a property in
  Removed) can still be offered and then refused in their own words.

Review round 4 fixes (21 December 2026; 072 still NOT applied). Each has a rollback check on the stand-in (a control run with the round 3
072 fails 7 of the new checks; the rest are set-ups and the "danger" proofs, true either way), a mock rule, and where the page shows it, a
browser check. Marked "(review 4)" in 072.
- 1 and 2, an emptied legal name: contact_legal_on_file now counts exactly the rows whose next save fills an empty legal name again,
  matching live's triggers (person_link_pp, person_link_after on lawyer_links, person_link_ap; read 21 December 2026): a current property
  file row (role not former, the file not removed, a doubted one too) not from an appraisal (coalesce(name_from, source, '')); their
  lawyer details (a lawyer link linked to them, the file not removed; never informal, it fires on a change of the lawyer's name, email,
  firm or phone); an unsigned agreement_people row linked to them on an agreement not countersigned, ended or cancelled (as
  contact_ap_open). Each only with a name of one person, spaces taken as person_link takes them: a row with an empty (or spaces only, or
  two people's) legal name never counts, so Tim can clear a legal name he typed. The same rows for an edit and an Undo (its signature is
  now (uuid, jsonb): the copies an Undo puts back). The refusal names the place: "Their legal name is on the property file for <address>
  / their lawyer details for <address> / the agreement for <address>. Change it to the right name instead of clearing it." Checks: the
  reviewer's lawyer case (the danger shown in a block undone at once, then the refusal); Ann on a sent agreement (her property file row
  made former so the agreement is named); Hal on an ended agreement can be cleared; Gus's typed legal name cleared over an appraisal row
  with no legal name and staying clear through that row's next save; spaces only and two people's names don't count; name_from '' with
  source 'appraisal' counts.
- 3: contact_change_can_undo is also false for taking someone off people around them who is archived now, so no Undo shows; one sent
  anyway still answers "They're archived now ...". The comment on agent_person_change_undo now lists which refusals can_undo checks and
  which only Undo itself does.
- 4: the mock's contact_legal_on_file, and its person_link_pp mirror in sharedSync, take name_from '' as SQL's coalesce does (only null
  falls through to source).
- Known edges, not changed: nothing in the portal or the edge functions changes a lawyer link's name, email, firm or phone after it is
  made (only emailed_at and email_error), though Tim's own access could. (The signed agreement row edge first noted here was real and is
  fixed in round 5 below.)

Review round 5 fixes (21 December 2026; 072 still NOT applied). Rollback checks on a fresh cp071 stand-in (a control run with the round 4
072 fails 5 of the new or changed checks; the two "danger" proofs are true either way), a mock rule and browser checks. Marked "(review 5)"
in 072.
- Must-fix 1: the agreement part of contact_legal_on_file now counts every agreement_people row linked to the person, signed or not,
  whatever the agreement's status. Read on live (21 December 2026, SELECTs only): person_link_ap runs before any update naming legal
  name, name to call them, email or phone (so "Save adjustments", which writes the name to call them and phone on every row of the
  agreement, runs it on signed rows), and person_link fills an empty legal name whatever p_current says (ended and cancelled included);
  agreement_person_after runs on any update of a row whose agreement has a property and is not ended or cancelled (id_verified_at from
  aml_on_lock, user_id from claim_my_agreements) and its merge_property_person can make a new property file row (when theirs is former)
  or update one, whose own trigger fills it. Checks: Hal, unsigned on an ended agreement, is now refused ("the agreement for <address>"),
  with the refill after a Save adjustments style update shown in a block undone at once; Ike, signed on a countersigned agreement with
  his property file row former, is refused, with the refill after id_verified_at is set shown the same way (the signed row itself is
  never written outside that undone block). Browser: Mere on an ended agreement and Sam (signed, his file row former) are refused.
  So a person known only from a signed or finished agreement keeps a legal name; Tim changes it to the right name instead.
- Should-fix 2: matched on person_links only, not agreement_people.contact_id. person_link fills the contact it leaves the row linked to
  (kept, or found afresh by person_find with the link moved to them); it never reads agreement_people.contact_id, and
  merge_property_person's new file row is matched by person_find, not by that column. On live every agreement_people row has a link (3
  rows, all signed, contact_id null on each). Checks (stand-in and browser): a row whose link is moved to someone else no longer counts
  though its contact_id is still the person's; moved back, it counts again.
- Small 3: the refusal now reads "Their legal name is on the lawyer details on the agreement for <address>. ..." (also right when the
  person is the lawyer).
- Small 4: the mock orders addresses with localeCompare(..., 'en-US') (live's database collation is ICU en-US), in contact_legal_on_file
  and the other 072 lists (places, skipped, on_files, copied_to, the property file rows). The local stand-in's collation is C, so the
  stand-in still orders by code point; only which place is named first, with several, could differ.
- Known edge, not changed: merge_property_person matches a property file row by email, so an agreement row linked to someone else that
  carries this person's email could still rename a file row linked to them, and that row's trigger could fill an emptied legal name.
  Not counted (it needs two people sharing an email across an agreement and a file).
  Review 6 widened it: person_link itself keeps a row's link only while that contact still holds the row's email (or matched_by is
  'tim'); otherwise person_find moves the link to whoever now holds the email and fills their empty legal name. Tim editing or removing
  an email still on a signed or ended agreement row, or a lawyer link (contact_ap_open refuses only unsigned rows on open agreements),
  then the next "Save adjustments", could refill another person's emptied legal name from that real agreement. Live, 21 Dec 2026: 0
  linked rows whose contact lacks the row's email; 0 agreement rows whose email matches a file row linked to someone else; 2 emails
  shared by more than one person. Left as a note, not fixed in code (needs a shared email, Tim's edit and an emptied legal name).
- Small, noted: the lawyer branch leaves out removed files, the agreement branch does not; live's person_link_after runs for removed
  files too, but nothing in the portal edits a lawyer link after it is made.
