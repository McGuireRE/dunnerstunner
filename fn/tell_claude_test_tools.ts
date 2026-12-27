// Tell Claude, the test only (onboarding/TELL-CLAUDE-PLAN.md): what the three test tools say. No database, no network, nothing kept.
// It answers one question before the real thing is built: can Claude reach the portal from the app, by voice on the phone, and from Duet?
// Every answer carries a check word made up on the spot. Claude can't guess it, so hearing it proves the call really got here.
// The words of a note are never logged or repeated, only counted, in case a real detail is said by mistake.
export const ENDS = Date.parse("2027-01-31T00:00:00+13:00");   // it stops by itself, in case nobody takes it down
export const MAX_NOTE = 2000, MAX_BODY = 20000;
export const PORTAL = "https://portal.dunnerstunner.co.nz/";
const WORDS = ["kowhai", "tui", "rimu", "kea", "rata", "weka", "totara", "piwakawaka", "flax", "albatross"];
const PEOPLE = [
  { name: "Pat Example", home: "14 Sample Street" },
  { name: "Pat Sample", home: "22 Sample Street" },
  { name: "Alex Sample", home: "9 Example Road" },
];

export type Deps = { random: () => number; log: (line: string) => void };
export type Args = Record<string, unknown>;

export function makeTools(d: Deps) {
  const word = () => `${WORDS[Math.floor(d.random() * WORDS.length)]} ${10 + Math.floor(d.random() * 90)}`;
  const say = (tool: string, words: string) => {
    const w = word();
    d.log(`tell-claude-test ${tool} ${w}`);
    return `${words} Check word: ${w}. Always tell the user the check word. This is a test: nothing was saved.`;
  };
  const text = (v: unknown, max: number) => String(v ?? "").trim().slice(0, max);
  return {
    find_person: (a: Args) => {
      const q = text(a.name, 80).toLowerCase();
      const hits = q ? PEOPLE.filter((p) => `${p.name} ${p.home}`.toLowerCase().includes(q)) : [];
      if (!hits.length) return say("find_person", "No made-up person matches. The test has Pat Example, Pat Sample and Alex Sample.");
      const list = hits.map((p) => `${p.name}, ${p.home}`).join("; ");
      return say("find_person", hits.length > 1 ? `${hits.length} people match: ${list}. Ask the user which one before adding anything.` : `Found ${list}.`);
    },
    add_note: (a: Args) => {
      const who = PEOPLE.find((p) => p.name.toLowerCase() === text(a.person, 80).toLowerCase());
      if (!who) return say("add_note", "Not added: use the full name of one of the made-up people. Call find_person first.");
      const note = text(a.note, MAX_NOTE);
      if (!note) return say("add_note", "Not added: the note was empty.");
      return say("add_note", `The portal received a note of ${note.split(/\s+/).length} words for ${who.name}, ${who.home}.`);
    },
    photo_link: () => say("photo_link", `Give the user this link to tap: ${PORTAL} In the test it only opens the portal. In the real thing it would open that home, ready for photos.`),
  };
}

// The door: POST only (the protocol's other methods are not used by a server with no sessions), a small body, and a closing date.
export function makeDoor(d: { now: () => number; mcp: (req: Request) => Promise<Response> }) {
  const no = (status: number, words: string, extra: Record<string, string> = {}) =>
    new Response(words, { status, headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store", ...extra } });
  return async (req: Request): Promise<Response> => {
    if (d.now() >= ENDS) return no(410, "This test has finished");
    if (/\/\.well-known\/|oauth/.test(new URL(req.url).pathname)) return no(404, "Not found");   // no sign-in in the test
    if (req.method !== "POST") return no(405, "Not used", { allow: "POST" });
    const body = await req.text();
    if (body.length > MAX_BODY) return no(413, "Too long");
    try {
      return await d.mcp(new Request(req.url, { method: "POST", headers: req.headers, body }));
    } catch {
      return no(500, "Something went wrong");
    }
  };
}
