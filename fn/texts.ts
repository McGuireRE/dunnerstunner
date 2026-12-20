// The Texting engine (onboarding/SALES-TEXTS-PLAN.md section 4; the central plan's Shared engines register "Texting (TEXTS)"). The one
// place in the portal that sends a text or reads a reply: nothing else may text anyone except through this file.
// MessageMedia's REST API (Tim's MessageNet account answers it): POST {base}/v1/messages, GET {base}/v1/replies, then
// POST {base}/v1/replies/confirmed so a reply is not given again. HTTP Basic auth with the API key and secret.
// Secrets (set by Tim in Supabase, never in code, tests or logs): MESSAGENET_API_KEY, MESSAGENET_API_SECRET, and MESSAGENET_BASE
// (default https://api.messagemedia.com; his account page says it also answers at https://au.app.api.sinch.com/). Missing secrets:
// nothing is sent, the log says "not set up", and the sales report hides its card (textsReady).
// Every text is a row in text_log (migration 071): queued before it goes, then sent (with MessageMedia's id) or failed (with why).
// A caller that has already queued its row (the sales report's functions, which keep the link code's SHA-256 there) passes log_id.
// Only GSM characters go (so a text is never sent as Unicode, which halves its length), at most two SMS parts (306 characters).
// The network call is injectable (client.fetch), so tests use a fake: no test reaches MessageMedia.
// (review) No answer within 15 seconds: the row says unknown, never failed (MessageMedia may still deliver it), so nothing sends it again
// by itself. A text whose row can't be made (the database down, or the number asked us to stop) is not sent. Replies: only those to a
// text of ours are taken (the caller checks each one's original message id, message_id, or our reference in its metadata, ref): Tim's
// own web-to-text and LockedOn replies on the same account are never read as ours, and never confirmed here.

export type TextDb = {
  queue: (row: { to: string; body: string; purpose: string; ref_kind?: string | null; ref_id?: string | null }) => Promise<string | null>;   // text_log_queue: the new row's id
  result: (id: string, providerId: string | null, error: string | null, unknown?: boolean) => Promise<void>;                               // text_log_result
};
export type TextClient = {
  env: (name: string) => string | undefined;
  db: TextDb;
  fetch?: typeof fetch;
  timeoutMs?: number;   // tests only: a shorter wait than 15 seconds
};
export type TextMsg = { to: string; body: string; purpose: string; ref_kind?: string | null; ref_id?: string | null; log_id?: string | null };
export type Reply = { id: string; from: string; words: string; at: string | null; message_id: string | null; ref: string | null };
export type SendResult = { ok: boolean; provider_id?: string; error?: string; log_id?: string | null; unknown?: boolean };

export const DEFAULT_BASE = "https://api.messagemedia.com";
export const MAX_LEN = 306;   // two SMS parts of GSM characters
export const NOT_SET_UP = "Texting is not set up (MESSAGENET_API_KEY or MESSAGENET_API_SECRET missing)";
export const TIMED_OUT = "No answer from MessageMedia within 15 seconds: the text may still arrive";
export const NOT_LOGGED = "Not sent: its log row could not be made";
export const TIMEOUT_MS = 15000;
class TimedOut extends Error {}

// a NZ mobile in E.164 (+6421...): 02x with 7 to 9 more digits, or +642...; else null (the database's report_text_e164 is the same rule)
export function nzMobile(t: unknown): string | null {
  const s = typeof t === "string" ? t : "";
  if (!/^[0-9 +().-]{1,20}$/.test(s)) return null;
  const d = s.replace(/[ ().-]/g, "");
  if (/^02[0-9]{7,9}$/.test(d)) return "+64" + d.slice(1);
  if (/^\+642[0-9]{7,9}$/.test(d)) return d;
  return null;
}
// words made plain for one text, as the database's report_text_gsm: macrons, curly quotes and dashes plain, anything outside the GSM
// basic set taken out, spaces run together
export function gsm(t: unknown): string {
  return String(t ?? "")
    .replace(/[\u0101]/g, "a").replace(/[\u0113]/g, "e").replace(/[\u012B]/g, "i").replace(/[\u014D]/g, "o").replace(/[\u016B]/g, "u")
    .replace(/[\u0100]/g, "A").replace(/[\u0112]/g, "E").replace(/[\u012A]/g, "I").replace(/[\u014C]/g, "O").replace(/[\u016A]/g, "U")
    .replace(/[\u2018\u2019\u02BC]/g, "'").replace(/[\u201C\u201D]/g, '"').replace(/[\u2010\u2011\u2013\u2014]/g, "-").replace(/\u00A0/g, " ")
    .replace(/[^A-Za-z0-9 .,:;'!?()&%+/#@$"*=<>_-]/g, "").replace(/ {2,}/g, " ").trim();
}
export const textsReady = (env: (name: string) => string | undefined) => !!(env("MESSAGENET_API_KEY") || "").trim() && !!(env("MESSAGENET_API_SECRET") || "").trim();
const base = (env: (name: string) => string | undefined) => {
  const b = (env("MESSAGENET_BASE") || "").trim().replace(/\/+$/, "");
  return /^https:\/\/[a-z0-9.-]+(:[0-9]+)?$/i.test(b) ? b : DEFAULT_BASE;
};
const auth = (env: (name: string) => string | undefined) => "Basic " + btoa((env("MESSAGENET_API_KEY") || "").trim() + ":" + (env("MESSAGENET_API_SECRET") || "").trim());
// an error as words for the log: never the secrets (they are never in an answer, but a proxy's page could echo a header)
const why = (e: unknown, env: (name: string) => string | undefined) => {
  let m = String((e as any)?.message || e || "failed").slice(0, 300);
  for (const k of ["MESSAGENET_API_KEY", "MESSAGENET_API_SECRET"]) { const v = (env(k) || "").trim(); if (v.length >= 4) m = m.split(v).join("[hidden]"); }
  return m;
};
async function call(c: TextClient, path: string, init: RequestInit): Promise<Response> {
  const f = c.fetch || fetch, ctl = new AbortController(), tm = setTimeout(() => ctl.abort(), c.timeoutMs || TIMEOUT_MS);
  try {
    return await f(base(c.env) + path, Object.assign({}, init, { signal: ctl.signal, headers: Object.assign({ Authorization: auth(c.env), Accept: "application/json", "Content-Type": "application/json" }, init.headers || {}) }));
  } catch (e) {
    if (ctl.signal.aborted) throw new TimedOut("timed out");
    throw e;
  } finally { clearTimeout(tm); }
}

// one text. Logged (queued, then sent, failed or unknown) whatever happens; answers {ok, provider_id}, {ok: false, error} or (a timeout)
// {ok: false, unknown: true, error}. Never throws. No log row, no text.
export async function sendText(c: TextClient, m: TextMsg): Promise<SendResult> {
  const to = /^\+[1-9][0-9]{7,14}$/.test(String(m.to || "")) ? String(m.to) : null;
  const body = gsm(m.body);
  let id: string | null = m.log_id || null;
  if (!id) { try { id = await c.db.queue({ to: to || String(m.to || "").slice(0, 20), body: body.slice(0, 1600), purpose: m.purpose, ref_kind: m.ref_kind || null, ref_id: m.ref_id || null }); } catch (_) { id = null; } }
  if (!id) return { ok: false, error: NOT_LOGGED, log_id: null };
  const done = async (pid: string | null, err: string | null, unknown?: boolean) => { if (id) { try { await c.db.result(id, pid, err, unknown === true); } catch (_) { /* the answer stands */ } } };
  if (!textsReady(c.env)) { await done(null, NOT_SET_UP); return { ok: false, error: NOT_SET_UP, log_id: id }; }
  if (!to) { await done(null, "Not a mobile number"); return { ok: false, error: "Not a mobile number", log_id: id }; }
  if (!body || body.length > MAX_LEN) { await done(null, "The words are empty or longer than two texts"); return { ok: false, error: "The words are empty or longer than two texts", log_id: id }; }
  try {
    const r = await call(c, "/v1/messages", { method: "POST", body: JSON.stringify({ messages: [{ content: body, destination_number: to, format: "SMS", delivery_report: true,
      metadata: { purpose: String(m.purpose || "").slice(0, 40), ref: String(id || m.ref_id || "").slice(0, 40) } }] }) });
    let j: any = null; try { j = await r.json(); } catch (_) { j = null; }
    if (!r.ok) { const e = "MessageMedia said " + r.status + (j && (j.message || j.details) ? ": " + String(j.message || JSON.stringify(j.details)).slice(0, 200) : ""); await done(null, why(e, c.env)); return { ok: false, error: why(e, c.env), log_id: id }; }
    const pid = j && Array.isArray(j.messages) && j.messages[0] && typeof j.messages[0].message_id === "string" ? j.messages[0].message_id.slice(0, 100) : null;
    await done(pid, null);
    return { ok: true, provider_id: pid || undefined, log_id: id };
  } catch (e) {
    if (e instanceof TimedOut) { await done(null, TIMED_OUT, true); return { ok: false, unknown: true, error: TIMED_OUT, log_id: id }; }
    const err = why(e, c.env); await done(null, err); return { ok: false, error: err, log_id: id };
  }
}

// the replies waiting at MessageMedia (not yet confirmed). Not set up, or a fault: none (the next run asks again).
export async function readReplies(c: TextClient): Promise<Reply[]> {
  if (!textsReady(c.env)) return [];
  try {
    const r = await call(c, "/v1/replies", { method: "GET" });
    if (!r.ok) return [];
    const j: any = await r.json();
    const list = j && Array.isArray(j.replies) ? j.replies : [];
    const ID = /^[A-Za-z0-9._:-]{1,100}$/, UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
    return list.filter((x: any) => x && typeof x.reply_id === "string" && ID.test(x.reply_id))
      .slice(0, 100).map((x: any) => ({ id: x.reply_id, from: String(x.source_number ?? "").slice(0, 20), words: String(x.content ?? "").slice(0, 1600), at: typeof x.date_received === "string" ? x.date_received : null,
        // the text it answers: MessageMedia's id of our message, and the reference we put in its metadata (our log row's id)
        message_id: typeof x.message_id === "string" && ID.test(x.message_id) ? x.message_id : null,
        ref: x.metadata && typeof x.metadata.ref === "string" && UUID.test(x.metadata.ref) ? x.metadata.ref : null }));
  } catch (_) { return []; }
}
// replies handled: confirmed, so MessageMedia never gives them again
export async function confirmReplies(c: TextClient, ids: string[]): Promise<boolean> {
  const list = ids.filter((x) => /^[A-Za-z0-9._:-]{1,100}$/.test(x));
  if (!list.length || !textsReady(c.env)) return false;
  try { const r = await call(c, "/v1/replies/confirmed", { method: "POST", body: JSON.stringify({ reply_ids: list }) }); return r.ok; } catch (_) { return false; }
}
