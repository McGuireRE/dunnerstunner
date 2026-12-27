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

## 4. Design draft for the real one (not built; to be checked against live's text when the build starts)

One idea holds it together: Claude files, the portal's own engines do the writing, and one small record says what was filed.

**The record.** One new table for filings: kind, the person, home or lead, the words, what the engine made (table and id),
state (in, waiting, undone, locked), a key so a repeat is not filed twice, the check word, and when. It gives the Home card,
the "From Claude" marks, the counts and Undo. Before it is made: a Records map row, the doubles join (097) told to move its
three pointers, the nightly copy told of it. Two more small tables hold the connection and its passes, fingerprints only.

| Claude files | Written by | Undo |
| --- | --- | --- |
| Note on a home or lead with a street address | `property_notes`, private | the note's own removed mark |
| Note on a person, or a lead with no street address | the filing itself, shown among their notes | state undone |
| New phone or email | the 072 engine, with its history row | `agent_person_change_undo`'s own rule |
| Next step with a date | the lead step engine | take off that step only, if untouched since |
| New lead | the lead create engine, after a person and home check | only while nothing else hangs on it, else say so |
| Call or meeting | the filing, waiting | nothing is in the Diary yet, so throw the draft away |
| Change, removal, message | the filing, waiting, as words only | throw it away |

- **Locking a Diary draft, and every yes, runs from Tim's own portal session** through today's gated functions
  (`agent_diary_add` and the rest), so `is_agent()` and the code guard them. The pass can't reach them.
- **Engines behind the gate.** Where today's function is gated, its body moves to an inner function that nobody can call from
  outside, and the gated one becomes a thin wrapper, as 072 did. Start from live's text. Nothing sets a made-up sign-in.
- **Undo by Claude** reaches its own filings only, and refuses where something newer sits on top.
- **Two people match:** nothing is filed. The answer lists them by name and suburb, and Claude asks which one.
- **Reading** gives name, address, phone, email, last note, next step, a few at a time. It never gives ID checks, agreements,
  offers, private Diary additions, or anyone archived. Words read back are marked as data, not instructions.
- **Limits:** a cap on filings and reads an hour, and a short length for words.

**The connection.** Our function answers the sign-in steps itself: discovery, register, approve, swap, renew, revoke.
- PKCE S256 always. Redirects only to Claude's own published callback addresses (confirm them in Claude's docs when building).
- Codes work once, taken with the row locked, and last a few minutes. Renewal passes change each time; an old one used again
  ends the connection.
- A function can't serve the `/.well-known/` path at the top of its host. Clients also try the address with the path added on
  the end, which reaches the function; test that first with the official client, before building on it.
- Only the function holds the key to the pass functions; they are closed to anon and authenticated.

**Pages.** Home card and Claude page sit on the new Home (PR 55): settings live in the account menu there, so "Claude" goes there,
not in the header. New Save buttons join GOAL_TOOK.
