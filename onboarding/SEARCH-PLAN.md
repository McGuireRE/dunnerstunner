# One search bar (thread "Search everything 28Dec")

Tim's "Build it, all as recommended", card, 11:17am NZDT 28 Dec 2026. The drawing is in the project's files (search-everything/index.html) and is the look to match.
Build only: live is READ ONLY for this job until Tim's own "ready" (practice run) and "put it live" (his main chat asks, once per batch).

## What he gets
1. **Home**: one bar above the three tiles, with signal or without. It replaces the Diary's own box (`dyQ`). The Diary's All, Calls, In person and To approve stay.
   While there are words in it, the results stand in place of the tiles, the Diary and the Feed. Cleared, Home is back as it was, with nothing read again.
   Coming back from a result, the words and what they found are still there. The words are never put in the address, the history or storage.
2. **Every other portal page**: a magnifier in the header, beside his picture, opening the same search over the page (use the site's own full-page cover, so the lock and
   Escape behave). On a person's or a property's page it starts as "Searching only this person" / "only this home", with "Search everything" beside it. Elsewhere it searches everything.
3. **A result** is one person or one home (their single profile), with up to three lines under it, each saying where the words were found, the date, and the words round them,
   marked. More than three: "and 4 more", opening in place. The top opens the profile. A line opens the thing itself (the entry, the visit, the appraisal).
   Then lawyers and agents, then "Also in": letters and flyers, and the Sales library, as counts that open those pages with the search already typed in.
4. **Order**: names and addresses that match come first, then those found by words, newest first. The group with a name match goes first. Chips narrow to one group.
5. **Matching**: every word must be there, in any order, in the same line or the profile's own name line. Macrons, capitals and punctuation don't matter (`directory_fold`).
   A word matches from its start, and plain endings (s, es) don't matter. A phone number matches however it is spaced, from five digits. "Street" and "St" are one (103's way).
   No meaning, no AI, no cost. At least two letters before it looks. 200 characters at most.
6. **No signal**: it says "Searching needs signal", searches the notes still waiting on this phone, keeps his words, and looks by itself when signal is back.

## What stays out (Tim's yes to questions 3 and 4)
- `diary_personal`: never read, not even to say that there is one.
- ID and money-laundering checks (`aml_*`, `aml_*` columns, ID facts).
  Files filed or named as an ID or AML record, and offers' files, are never found, whichever way the name is written.
- Offer amounts, conditions and notes. An offer is found by its buyer's name or its address only, and the line says only "Offer from ...".
- Commission and fees in an agreement: an agreement is found by its reference, its people or its address only.
- Codes, tokens, hashes, signatures, web addresses inside data, ids and stored file paths. The wellbeing documents.
- Anything in Removed, and joined records: a joined person's or home's words belong to the one kept.
- Words inside PDFs and pictures. A file is found by its title or name.

**Private pricing notes, private property notes and the first visit's "client heart"** (`appraisal_views.private_notes`, `appraisal_comps.private_note`) carry `private: true`. In a search of only one person or home they show as
"1 private note, tap to show it, when nobody is looking"; the words are not on the page until he taps. In a search of everything they show as any other line.

## Where it looks
| Place | Said on the line | Opens |
| --- | --- | --- |
| People: names (all three), mobiles and phones, emails, organisation, notes, tags, goals, how met | Your notes / Mobile / What they want | people/:id |
| Homes: address, owners, facts Tim can see, room notes, disclosures check notes, private and prospects' property notes | Room by room, (room) / ... | properties/:id |
| Leads: said, notes, place, told by, signs | What tipped you off / Lead notes | the goal on the profile |
| Diary: words, subject, met, tags' names, answers, the newest APPROVED account | Diary, (how) with (who) | diary/:id |
| First visit: notes and `qa_answers` from it | First visit notes / First visit, (question) | the visit |
| What sellers wrote: Questions before we meet, Your priorities (`qa_answers`, the triangle's own words) | Their answers, (which) | the page that shows them |
| Next steps (`crm_tasks`) not done, and done | Next step, for (date) | the profile |
| Appraisals: title, prepared for, the words of each section, comparables' words, private notes | Appraisal, (section heading) | appraisals/:id or its comps |
| Lawyers and agents | firm or agency, office | the directory with that one open |
| Letters and flyers; Sales library | counts only | prospecting; appraisals/sales |

Appraisal `sections` is a list and `fields` an object: walk them for text people read, by the names the page itself uses, never a dump of keys. An appraisal with several
versions shows its newest that matches, once. One entry tagged to a person and a home shows under both.

## How
- Migration `114_search.sql` (111 Tell Claude, 112 Small bundle and 113 Saving as you type are other jobs' numbers). ADDITIVE and READ ONLY: one `agent_search(p_q text, p_opts jsonb)`
  and small helpers, `stable security definer set search_path = public`, `is_agent()` first, revoked from public and anon, granted to authenticated; helpers granted to nobody.
  No table, no index, no trigger, no change to an existing function. Live holds about 120,000 letters of notes, 50 or so people and homes, 167 lawyers, 286 agents, 522 letters
  and 2,947 sales: aim for well under half a second with that. A sale count must not go through `sales_library_read` if that costs a second.
- A cast inside a query that is guarded by a regular expression can still raise on live (PostgreSQL 17): cast in plpgsql first.
- Answers are plain text; the page escapes everything and marks the words itself.
- REUSE: `directory_fold`, `agent_directory`'s matching, `agent_outreach`'s matching, `contact_who`, the joined and removed rules the People and Properties lists use, `pageOver`,
  the tiles' round pictures if cheap. A pure `search-core.js` for the words, the marking and the grouping, with its own node test.
- The Diary's `q` stays in `agent_diary_list` (nothing is taken away); only its box goes.
- The page asks again 280 ms after typing stops; an older answer never lands over a newer one. A failed look says so, with Try again.
- Buyer-safe (Pipeline's map): while it is on, the magnifier is not shown.
- The magnifier never shows on a page a client is looking at or signing on (present, show, signing), nor on the packages site.
- Not in the unsaved question: `data-nodirty`, `type="search"`. 44 px targets, 16 px box, 390 px with no sideways scroll, light and dark, screen reader says how many were found.

## Tests
- `tests/search-core.test.js`, `tests/search.test.js` (the page, against mock.js), `tests/search-rollback.js` + `.sql` (local PostgreSQL: every place above found; every thing left
  out proved absent with a planted word; not signed in, not the agent, and the agent without the code all refused; nothing written), and `tests/search-practice.sql` for live, made to undo itself.
- Undo: put the page back, then drop the functions 114 made (`tests/search-undo.sql`).

## Going live (with its batch, after 111, 112 and 113)
- Practice run on live, after Tim's "ready": `tests/search-practice.sql` in eight calls, each starting `set local qz.part = '1/8';` up to `'8/8'`. Each must say 0 WRONG; each undoes itself.
- Then apply `migrations/114_search.sql`, then publish the page. No edge function. The migration must go on before the page.
- Undo: put the page back, then `tests/search-undo.sql`.
- Added since the drawing: notes Claude files (111) are searched while they stand; a lead Claude started and Tim took back is not.
