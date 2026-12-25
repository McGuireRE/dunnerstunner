// What LockedOn tells the portal (onboarding/PIPELINE-PLAN.md, part A2): the request handling for fn/lockedon_feed.ts, kept free of Deno and
// npm imports so tests run it with fakes. The matching, and everything kept, is in the database (lockedon_feed, migration 101).
//
// FOR WHOEVER SETS UP THE ZAPS (at go-live, in Tim's own Zapier account, on his "put it live")
//   Three Zaps, one for each LockedOn trigger: Property Status Change, New Client, New Inspection. The action in each is Webhooks by Zapier,
//   Custom Request (or POST), to this function's address, with
//     Payload type: JSON
//     Header:       x-lockedon-secret: the value of the lockedon_feed row in app_secrets (put it in Zapier only; never in a file or a chat)
//     Data:         the flat fields below, under exactly these names. Pick each value from the trigger. Leave a field out, or empty, when
//                   LockedOn has nothing for it. Send nothing else: a name that is not listed is refused, and so is LockedOn's own message
//                   sent whole (its names have slashes in them), so a commission, a sale advice or a solicitor can never arrive.
//   LockedOn's own names below are how its triggers are declared in Zapier. No real message has been seen yet, so check each one against a
//   test message before turning a Zap on.
//
//   every message
//     type            property, client or inspection                                                              needed
//     id              the record's own id (properties/uuid, clients/uuid, checkins/uuid)                          needed
//     said_at         when LockedOn said it (as-of), with its time zone: 2026-12-25T10:15:00+13:00 or ...Z.       needed
//                     If as-of is not written like that, use Zapier's own time for the Zap's run instead.
//     deleted         true when LockedOn says the record was deleted
//   property (Property Status Change)
//     status          the new status word, just as LockedOn writes it (properties/status)                         needed unless deleted
//     sub_status      properties/sub-status
//     address         the whole address on one line: number, street, suburb (addresses/display-address)
//     name            the first vendor's name (names/display-name); one person only
//     email, phone    that person's
//     do_not_contact  what LockedOn holds for that person (donotcontact), just as it is. Empty, no, false and 0 are no; anything else is a
//                     mark. A mark is carried onto the person here and never lifted by a later message: Tim lifts one himself, in the portal,
//                     and LockedOn's next message about them, marked or not, puts it back, which is meant (the safe side).
//     client_id       that person's own LockedOn id, when there is one
//     appraisal_on, listed_on    the appraisal's day and the listing's start day, as 2026-12-25
//   client (New Client)
//     name, email, phone, do_not_contact
//   inspection (New Inspection: a visit to an open home)
//     on              the day of the visit, as 2026-12-25 (or a full time with its time zone)                     needed unless deleted
//     address, property_id    the home (its address, and its LockedOn id: properties/_checkins)                   one of them needed
//     name, email, phone, client_id, do_not_contact    who came
//
//   What comes back: 200 {"ok": true, "result": ...}: new (a lead was made), here (matched), check (waits in the portal's To check), out (left
//   out) or dropped (a visit by someone the portal is not certain of). What is kept: a home's id, status and dates; a name, email and number
//   only on a person made or filled here, or on a row waiting in To check until Tim answers it. Nothing is kept of a dropped visit or of a
//   client who is not in the portal, except a do-not-contact mark: that waits in To check when the portal can't be sure whose it is, and is
//   otherwise kept as only a mark, against that person's LockedOn id and a code of their email and number that nobody can read back.
//   Until the secret is known to be right every answer is 401, whatever else is wrong, and the message is not read; that is also the answer
//   when the database can't be reached to ask. After that, 405: not a POST. 413: more than 8,000 bytes, and it stops reading there. 400: a
//   field is missing, wrong or not on the list, and which. 500: not saved; it can be sent again, and a repeat is harmless.
export type FeedDeps = { known: (secret: string) => Promise<boolean>; save: (secret: string, message: Record<string, unknown>) => Promise<{ data: any; error: any }>; now?: () => number };

export const MAX_BYTES = 8000;
const TEXT: Record<string, number> = { type: 20, id: 200, status: 100, sub_status: 100, address: 300, name: 200, email: 200, phone: 40, client_id: 200, property_id: 200, said_at: 40, on: 40, appraisal_on: 40, listed_on: 40 };
const EVERY = ["type", "id", "said_at", "deleted"];
export const FIELDS: Record<string, string[]> = {
  property: [...EVERY, "status", "sub_status", "address", "name", "email", "phone", "do_not_contact", "client_id", "appraisal_on", "listed_on"],
  client: [...EVERY, "name", "email", "phone", "do_not_contact"],
  inspection: [...EVERY, "on", "address", "property_id", "name", "email", "phone", "client_id", "do_not_contact"],
};
const YES = ["true", "yes", "y", "1"], NO = ["false", "no", "n", "0", ""];
// anything but a plain no is a mark: the same rule as lockedon_marked in the database, and the file's own reading (pipeline-core.js)
const marked = (s: string) => !["", "no", "n", "false", "f", "0"].includes(s.toLowerCase().replace(/^[\s.\-\u2013\u2014]+|[\s.\-\u2013\u2014]+$/g, ""));
const ZONED = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})$/i, DAY = /^\d{4}-\d{2}-\d{2}$/;
const nzDay = (t: number) => new Intl.DateTimeFormat("en-CA", { timeZone: "Pacific/Auckland", year: "numeric", month: "2-digit", day: "2-digit" }).format(new Date(t));
const realDay = (d: string) => DAY.test(d) && new Date(d + "T00:00:00Z").toISOString().slice(0, 10) === d;
// a day from a day, or from a full time with its zone (the day it was in Dunedin); "" when it is neither
const dayOf = (v: string) => { try { return realDay(v) ? v : ZONED.test(v) && !isNaN(Date.parse(v)) ? nzDay(Date.parse(v)) : ""; } catch { return ""; } };

// the message in the database's words, or what is wrong with it
export function readMessage(body: any, now = Date.now()): { message: Record<string, unknown> } | { wrong: string; field?: string } {
  if (!body || typeof body !== "object" || Array.isArray(body)) return { wrong: "Send the fields as one flat list" };
  const type = typeof body.type === "string" ? body.type.trim().toLowerCase() : "";
  const allowed = FIELDS[type]; if (!allowed) return { wrong: "type is property, client or inspection", field: "type" };
  const m: Record<string, string> = {}, flags: Record<string, boolean> = {};
  for (const [k, v] of Object.entries(body)) {
    if (!allowed.includes(k)) return { wrong: "This field is not on the list", field: k.slice(0, 60) };
    if (v === null || v === undefined) continue;
    if (typeof v === "object") return { wrong: "Send one value, not a list", field: k };
    const s = String(v).replace(/[\u0000-\u001F\u007F]+/g, " ").replace(/\s+/g, " ").trim();
    if (k === "do_not_contact") { flags[k] = marked(s); continue; }
    if (k === "deleted") { const w = s.toLowerCase(); if (!YES.includes(w) && !NO.includes(w)) return { wrong: "Say true or false", field: k }; flags[k] = YES.includes(w); continue; }
    if (s.length > TEXT[k]) return { wrong: "That is too long", field: k };
    if (s) m[k] = s;
  }
  if (!m.id) return { wrong: "The record's id is needed", field: "id" };
  if (!m.said_at || !ZONED.test(m.said_at) || isNaN(Date.parse(m.said_at)) || Date.parse(m.said_at) > now + 864e5) return { wrong: "Say when, with the time zone", field: "said_at" };
  const out: Record<string, unknown> = { ...m, type, said_at: new Date(Date.parse(m.said_at)).toISOString(), dnc: !!flags.do_not_contact, deleted: !!flags.deleted };
  if (!flags.deleted) {
    if (type === "property" && !m.status) return { wrong: "The status is needed", field: "status" };
    if (type === "inspection") { const d = dayOf(m.on || ""); if (!d || d > nzDay(now)) return { wrong: "The day of the visit is needed, and it has to have been", field: "on" }; out.on = d; if (!m.address && !m.property_id) return { wrong: "The home's address or id is needed", field: "address" }; }
  }
  // these two are only noted, so one that cannot be read is left out rather than losing the message
  for (const k of ["appraisal_on", "listed_on"]) if (m[k]) { const d = dayOf(m[k]); if (d) out[k] = d; else delete out[k]; }
  return { message: out };
}

// the message's text, or null once it is over the limit: it stops reading there, whatever length was claimed
async function readUpTo(req: Request, max: number): Promise<string | null> {
  if (Number(req.headers.get("content-length") || 0) > max) { await req.body?.cancel().catch(() => {}); return null; }
  if (!req.body) return "";
  const rd = req.body.getReader(), parts: Uint8Array[] = []; let n = 0;
  for (;;) { const { done, value } = await rd.read(); if (done) break; n += value.length; if (n > max) { await rd.cancel().catch(() => {}); return null; } parts.push(value); }
  const all = new Uint8Array(n); let at = 0; for (const p of parts) { all.set(p, at); at += p.length; }
  return new TextDecoder().decode(all);
}

export function makeHandler(d: FeedDeps) {
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
  return async (req: Request): Promise<Response> => {
    // the secret first, and nothing else is looked at or said until it is known to be right
    let good = false; const secret = (req.headers.get("x-lockedon-secret") || "").trim();
    if (secret.length >= 32 && secret.length <= 200) try { good = (await d.known(secret)) === true; } catch { good = false; }
    if (!good) return json({ ok: false, error: "Not allowed" }, 401);
    try {
      if (req.method !== "POST") return json({ ok: false, error: "Not allowed" }, 405);
      const raw = await readUpTo(req, MAX_BYTES); if (raw === null) return json({ ok: false, error: "That is too long" }, 413);
      let body: any; try { body = JSON.parse(raw); } catch { body = null; }
      const r = readMessage(body, d.now ? d.now() : Date.now());
      if ("wrong" in r) return json({ ok: false, error: r.wrong, field: r.field }, 400);
      const { data, error } = await d.save(secret, r.message);
      if (error || !data) return json({ ok: false, error: "Not saved" }, 500);   // the database's words may hold a name or an address: never sent back
      if (data.refused === "secret") return json({ ok: false, error: "Not allowed" }, 401);
      if (data.refused) return json({ ok: false, error: "That could not be read", field: String(data.refused) }, 400);
      return json({ ok: true, result: data.is });
    } catch {
      return json({ ok: false, error: "Not saved" }, 500);
    }
  };
}
