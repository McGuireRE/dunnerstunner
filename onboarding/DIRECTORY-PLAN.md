# Lawyers and Agents tables, part 1 (build order 4, 25 December 2026)

Technical note. The central build plan is the authority (Request queue row "Lawyers and Agents tables, site-wide").
Tim, 10 Dec 2026: "The lawyers and competing agents spreadsheets should be available site wide as tables that can be accessed for
various tasks, such inclusion/selection to be on sales contracts (lawyers), and exclusion from prospecting (agents), and more".
20 Dec: Prospecting "reads the Lawyers and Agents tables, so build part 1 of those first". 25 Dec: queued jobs built side by side.

Part 1 is the records, their monthly refresh, and one page to look them up and correct them. NOT in part 1: any change to the agency
agreement, offers, agreed emails or lawyer sharing (part 2, touches signing), and the screening of owner names (Prospecting).

## Hard limits
- The repository is public. No real lawyer, agent, firm or agency data in code, tests, comments, commits or files: invented ones only.
  The real rows are loaded at go-live, from Tim's two Sheets, and never pass through the repository.
- Live is READ ONLY. The migration is a file, not applied. No practice block on live. No push to main.
- Additive only. No existing function, policy, trigger or table is replaced or altered.
- Several other branches are adding migrations now: the number is provisional and may be renumbered at go-live, so nothing outside
  the migration's own header and file name may depend on it.
- Never name onboarding/src/app.js or onboarding/tests/mock.js in a shell command (use Read, Edit, and git grep over the folder).

## Records (one migration)
The table `agents` already exists: it is who may sign in to the portal. Never touch it or reuse its name.
- `law_firms`: name, phone, physical address, postal address.
- `lawyers`: name, firm, areas of practice (list), Property Law Section member, accredited property specialist, phone, email, physical
  address, postal address. A blank email, phone or address is normal.
- `agencies`: agency, office, licensed company. One agency can have several offices, and one company several agencies' offices: the
  identity is agency + office. `own` marks McGuire Real Estate Limited, whose people are never competitors.
- `licensees`: name, agency office, licence number (blank for some).
- Every row: source (`nzls`, `rea`, `tim`), first seen, last seen on the register (date), and gone_at when a full refresh no longer
  finds it. Nothing is ever deleted: a row that is gone is kept, marked, and left out of pickers unless asked for.
- `directory_corrections`: Tim's corrections, on the pattern of `sale_corrections` (054). One open correction per record and field, with
  Tim's value, what the register said then, who and when, cleared_at. Tim's value holds through every refresh, and the register's value
  stays in its own column beside it. When the register later says the same as Tim, the correction stays but is no longer shown as a
  difference.
- `directory_runs`: one row per refresh: which list, gathered date, by whom, counts (added, changed, same, gone, back), what was skipped.
RLS on all: `is_agent()` reads, nobody writes directly, anon and vendors nothing.

## Functions (security definer, search_path = public, is_agent checked first)
- `agent_directory_refresh(p_batch jsonb)`: format `mre.directory/1`, `list` = `lawyers` or `agents`, `source`, `gathered_on`, `full`
  (true when it is the whole register for Dunedin), `rows`. Firms and agencies are made or updated from the same batch.
  - Idempotent: the same batch twice changes nothing but the last seen date and the run row.
    The run keeps the batch's fingerprint and the record each row was filed to, so this holds even for people nothing tells apart.
    A remembered record that is no longer there is forgotten, and its row matched afresh, so a run never says it changed what isn't.
  - The order of the rows never matters: they are taken in one fixed order, whatever order they came in, and the fingerprint is of that.
  - An older batch than the last finished one for that list is refused.
  - Only a full batch marks rows gone, and a full batch holding under 80% of the rows now current is refused in plain words, so a half
    read register can't empty the list. `allow_fewer: true` overrides it.
  - A blank in the batch never wipes a value the register gave before; it leaves it as it was. An explicit `clear` list may.
  - Matching a lawyer. First the same email, at any firm, with a name that fits (the same, or a middle name more or less), when exactly one
    record and one row have it; where others share the mailbox the name must be the same. Then the same name (case, macrons, punctuation and
    spacing folded) at the same firm, the email and then the phone telling two apart. Then the one record left with that name anywhere: a lawyer
    who changed firm keeps their row. A name or email Tim corrected counts as theirs. A record that has an email is never given to a row of the
    same name with another email while anyone else of that name is about (a record, on the register or off it, or a row): it is added, and
    noted. The only one of a name still on the register who has a new email stays the same record. One who is off the
    register is not: a row of that name with another email (neither theirs nor the one Tim corrected theirs to), or at another firm
    with no email to say it is them, is added, and noted. So Tim's corrections never pass to someone
    else of that name at another firm.
  - Matching a licensee: licence number first, but only if the name also fits; else name + agency; else a single current row with that name.
    The same name at the same office with another licence number is taken as the same person, and noted.
  - Two rows in one batch never land on one record. When it can't tell, it adds and says so in the run.
  - An agency's office is found by the register's name, else by the one Tim corrected it to. It takes its agency and office
    names only from the rows that name it, so no two offices can ever be given one name.
  - A row with an agency and no office names no office. It leaves the person where they are when that office is that agency's, by the register's
    name or the one Tim corrected it to (and always when it is the last batch sent again). Otherwise: that agency's office with no name, else
    its one current office, else a new office with no name. Such a row counts towards the office's licensed company, never its name.
    When the rows for one office name different licensed companies, the one most of them name is used (then the first by name), and the run says so.
  - A whole register marks gone only those who came from a register. Someone Tim added (`tim`) stays until a register lists them; from then they
    are the register's. The page's heading is the last whole register's (before there is one, the last run's).
  - At most 2,000 rows. A refusal is always in plain words.
  - `own` agencies are recognised by the licensed company McGuire Real Estate Limited.
  - Two refreshes at once: one waits or is refused; never both half applied.
- `agent_directory(p_list, p_q, p_opts)`: the one reader, with corrections applied and each corrected field's register value beside it.
  Search by any part of name, firm, agency or office, words in any order, macrons and case ignored. Options: property lawyers only,
  include gone, limit and offset. Returns the total, the last refresh, and rows. Everything else that needs a lawyer or agent later reads
  through its internal twin (`directory_lawyers_read()`, `directory_licensees_read()`), never the tables.
- `agent_directory_correct(p_kind, p_id, p_field, p_value)` and `agent_directory_uncorrect(p_kind, p_id, p_field)`. Lengths checked, an
  email must look like one, a firm or agency is corrected once and shows for all its people.

## Page
`/directory`, with tabs Lawyers and Agents (`/directory/agents`). Reached from Home's "Look up" row, beside Sales library.
- Search box first, then a compact list: name, firm or agency, and for a lawyer a small "Property" mark when they list Property, are a
  Property Law Section member or are accredited. A "Property lawyers" chip narrows it.
- Tap a row to open it (one at a time): phone as a tap-to-call link, email, addresses, areas, licence number, and "Correct". A corrected
  value reads as Tim's, with "The register says ..." under it and "Use the register's".
- One line under the heading: "From the NZ Law Society register, (date). (n) lawyers at (n) firms." (from the data).
- Agents are shown neutrally, never as rivals. McGuire Real Estate's own people are marked "Your agency".
- Empty state before the first load: "No lawyers loaded yet."
- Uses the portal's own classes and shell: existing search box, tabs, chips, folds and rows. Phone first at 390 px with no sideways
  scroll, wide on a laptop like the other lists, light and dark. NZ English, no em dashes, plain words.

## Tests
- `onboarding/tests/directory-rollback.sql` (+ .js runner like the others): every rule above, against the local stand-in database.
- `onboarding/tests/directory-practice.sql`: the block for live, ends in raise exception, leaves nothing, finishes well inside 20 seconds.
- `onboarding/tests/directory.test.js`: the page, with the mock extended to behave as the database does. Pictures at 390 and 1280, light
  and dark, left in onboarding/tests/out.

## Refresh run note
`onboarding/DIRECTORY-RUN.md`: how the monthly run files into the portal: the portal client from SALES-UPDATE-RUN.md, the batch format,
the checks. The scheduled task and Tim's prospect-area-search skill are changed only once this is live.
