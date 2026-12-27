# Tell Claude: technical notes

The plan itself is Tim's central build plan (Suggestion box, Big idea "Tell Claude"; Request queue row of 26 Dec 2026). These are notes only.
Drawing: https://claude.ai/artifact/2JjfC68vry1Kz21ovZj6Qq. Tim, 26 Dec 2026: look and rules approved 6:01pm and 6:15pm; "Build it, test first" 6:16pm.

## 1. The test (live 26 Dec 2026, 6:20pm; passed 27 Dec)
`fn/tell_claude_test.ts` with `fn/tell_claude_test_tools.ts`, deployed as `tell-claude-test`, JWT check OFF. Three tools on made-up people:
find_person, add_note, photo_link. No sign-in, no secret, no database, nothing kept. Each answer has a random check word, also logged with the
tool's name, so what Tim hears can be matched to a real call. What is said is never logged. It shuts itself on 31 January 2027.
Test: `onboarding/tests/tell-claude-test-fn.test.js`. Also run for real on 26 Dec with the official client libraries, versions 1 and 2.

Going live is one function deploy pinned to the commit. No migration, and nothing on the portal's pages changes. Undo: delete the function.

What it must answer, each marked yes or no in the central plan:
1. Typed, Claude app on the phone. 2. By voice, on the phone. 3. In Claude Duet. 4. With two people called Pat, does it ask which one?
5. Does the photo link open the portal already signed in? 6. How often does Claude stop to ask permission before using it?

Setting up (once, in a computer's browser: the phone app can use a connection but not add one, per https://claude.com/docs/connectors/faq):
claude.ai/customize/connectors, Add, Add custom connector, No sign-in, name "Portal test", address
`https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/tell-claude-test`.

Results, 27 Dec, each matched to the function's log: typed works; voice on the phone works; the photo link opens the installed portal app,
signed in. Duet not tried. Learnt: voice did not read out the check word though told to every time, so whatever Tim must know also goes on the
portal's Home card. Try the link again once Portal security's lock is live.

## 2. The real one (waits for Contact chips, One profile, Portal security and the Diary to be live)
- Signs in as Tim through Supabase Auth's OAuth 2.1 server (https://supabase.com/docs/guides/ai-tools/byo-mcp). On 26 Dec the project already
  signs with ES256, which that needs; the OAuth server itself is off, and it needs a consent page on the portal. Portal security's second step
  (aal2 in is_agent()) must hold for these sign-ins too. Not proven: check it first.
- Adds only. Person changes through 072's change history and Undo; property changes to property_events; photos by a link into the portal's own
  uploader, signed in. Never an undoable note through agent_lead_touch once the Diary is live (touches lock for good), and never
  agent_lead_save (it replaces the whole notes field).
- Calls and meetings: a Diary draft Tim locks. Changing, removing or sending: a yes on the portal, never in the chat.
- Out of reach: signing, ID checks, offers, DwellHub.

## 3. Sign-in: what was checked, 28 Dec 2026

Read only, nothing changed.

- `is_agent()` (100) wants aal2 once a code is set up. Supabase's own OAuth server always gives its tokens aal1, even when
  the approval was made with the code (supabase/auth issue 2838; the fix, PR 2869, was still open when last read). Live's
  auth tables have no `session_id` on `oauth_authorizations`, which that fix adds. So `is_agent()` refuses those tokens, rightly.
- Typing a code anywhere also ends aal1 sessions, OAuth ones included (issue 2801), so the connection would drop out.
- `is_agent()` stays as it is, and no function pretends to be aal2 to get past it.

Settled by Tim's card, 9:09am NZDT 28 Dec 2026 ("Yes, approve it once"; not a go-live): the connection has its own pass.
- Approving it is a portal page, and the approval function checks `is_agent()`, so it needs the code.
- The pass opens only Tell Claude's own functions. It is no use on any table, page or other function.
- It is kept as a fingerprint only, is short lived with renewal, and Turn off ends it at once.
- Those functions carry their own check of the pass, and hold only what the drawing allows: add, read basics, undo its own.

## 4. What was built (28 December 2026; not live)

Claude files, the portal's own engines do the writing, and one small record says what was filed. The reasons are at the top of
`migrations/111_tell_claude.sql`.

**Parts.** `migrations/111_tell_claude.sql` (111 is a holding number), its undo `111_tell_claude_undo.sql`; the function
`fn/tell_claude.ts` with `fn/tell_claude_core.ts`; `.well-known/` at the root of this site (where Claude's app reads how to sign in);
the pages `src/claude-ui.js`.

**The record** is `claude_filings`: kind, words, who and where as tags (like a Diary entry's, so the doubles join needs no change), what
it made, and its state (in, waiting, undone, done, no). A note lives there and nowhere else, so nothing of Tim's is written over.
`claude_connections` and `claude_passes` hold the connection; passes are kept as prints only.

| Claude files | Written by | Undo |
| --- | --- | --- |
| Note | the filing itself, shown on the page of each one it names | state undone |
| New phone or email | the 072 steps for an add, with its history row; an email is kept as found | refused if changed since |
| Next step | the lead's step, only when none is waiting; else it becomes a request | refused if changed or ticked since |
| New lead | `lead_create_do`, after asking about anyone or anywhere it could be | closes it, and archives a person made only for it; refused if anything at all was added or changed since |
| Diary entry, request | waiting, as words | thrown away |

- **Every yes runs from Tim's own session** through today's gated functions, so `is_agent()` and the code guard them.
- `agent_lead_create`, `agent_lead_person` and `agent_person_reach` hand their work to inner functions nobody can call from outside. The split is made from
  live's text and stops if that text has changed.
- While Claude writes, the session says it is Claude, so `is_agent()` answers no.
- **Do not contact** counts for what Claude adds just as for what Tim adds (LockedOn's marks, 107), and Claude is told, without the number.
- **A yes is for what Tim was shown:** a number or next step changed since Claude asked is left alone. "Undo that" twice takes back one thing.
- **Who it could be** is asked for the same email, number or name (macrons or not), a name like it, a first name alone, and people
  archived. "Somebody else" counts only after that was asked, and never files onto a person of the same name at the same home.
- **Limits:** 200 reads and 100 writes an hour. Read back: an open lead's name, address, phone, email, last note, next step. Looked up:
  open leads (name, place, buyer or seller), homes (the address only) and people who aren't leads (the name only, found by name or whole phone
  number, never by street). Their own home is told only when two people in the answer share a name. This is needed to file a note on someone who
  isn't a lead, to avoid doubles, and to ask which one is meant.
  A lead Claude starts on someone already there doesn't open the phone, email or home notes kept before it (it reads
  back only a number or email Claude was given itself, or one added on their page since, unless Tim has an open lead of his own for them), and a namesake Claude makes doesn't
  bring out the first one's home. Refusals from the portal's
  older functions that name someone or their agreement are swapped for plain ones. Claude is also told do not contact, archived, and whether a number, email, or name at a home is already there.

**The connection.** PKCE S256; one return address, Claude's own; no secret, one fixed client; a code lasts five minutes and works once; a
pass lasts an hour; a renewal changes each time, and an old one used again ends the connection. Approving needs Tim's sign-in and his
code. A renewal has no
end date, as Tim chose ("stays connected until you turn it off"). Turn off is one tap and a confirm, and ends it at once. One connection at a time.

**Choices made.** A lead that is undone is closed, not deleted, and a home made for it stays in Properties. Photos aren't marked "From Claude", since Tim picks them himself. A message is opened in his own email or text app, and
only where the portal would offer to contact them. The photo link is `/properties/<id>/photos`.

**Tests.** `tell-claude.test.js` (pages), `tell-claude-fn.test.js` (connection); on a local copy after `tell-claude-build.sh`:
`tell-claude-rollback.js`, `tell-claude-race.js`, `tell-claude-e2e.js` (Claude's own kind of client, sign-in and all).

**Going live,** after or with PR 55: 1 check the number and that the three split functions' text is unchanged; 2 the migration; 3 main (pages
and `.well-known/`), then check both `.well-known` addresses answer; 4 the function `tell-claude`, sign-in check off (it checks its own
pass), pinned to the commit; 5 Tim adds "Portal" at claude.ai on a computer and approves it; 6 delete `tell-claude-test`.
**To undo:** Tim taps Turn off, delete the function, put the old page back, then `111_tell_claude_undo.sql`. The three tables stay.
