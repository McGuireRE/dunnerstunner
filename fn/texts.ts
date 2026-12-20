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
// (second review) sendTexts sends many at once: up to 100 in one POST (MessageMedia's limit), each row with its own answer; a batch that
// times out leaves every text in it unknown. readReplyPage says when MessageMedia gave a full page (100): there may be more waiting.
// The key and secret are read from MESSAGENET_API_KEY and MESSAGENET_API_SECRET only, so a MessageNet sub-account just for the portal
// (recommended: SALES-TEXTS-PLAN.md section 4) needs nothing more than those two secrets changed.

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
// (third review) MessageMedia took the batch but its answer had no message with this text's reference: never matched by place
export const UNMATCHED = "MessageMedia took the batch but gave no answer for this text: it may still arrive";
export const MAY_ARRIVE = "the texts may still arrive";   // (fourth review) a 5xx, or an answer with no JSON: unknown
export const TIMEOUT_MS = 15000;
export const BATCH = 100;   // MessageMedia takes at most 100 messages in one POST /v1/messages, and gives at most 100 replies a GET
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
  return (await sendTexts(c, [m]))[0];
}

// (second review) several texts: each logged (its row queued first when it has none), then sent together, up to 100 in one POST. Each
// message carries its log row's id as its reference (metadata.ref), and each answer is matched back by it only (third review: never by its
// place; a text with no answer of its own is unknown, with no message id). Answers one result for each message, in order. Never throws. A
// batch MessageMedia refuses: each text in it failed, with why; a batch with no answer within 15 seconds: each unknown (it may still
// arrive), never failed. (fourth review) Only a 4xx that says why in JSON is failed; a 5xx, or an answer with no JSON body, is unknown.
export async function sendTexts(c: TextClient, ms: TextMsg[]): Promise<SendResult[]> {
  const out: SendResult[] = new Array(ms.length);
  const done = async (id: string, pid: string | null, err: string | null, unknown?: boolean) => { try { await c.db.result(id, pid, err, unknown === true); } catch (_) { /* the answer stands */ } };
  const go: { i: number; id: string; to: string; body: string; purpose: string }[] = [];
  for (let i = 0; i < ms.length; i++) {
    const m = ms[i] || ({} as TextMsg);
    const to = /^\+[1-9][0-9]{7,14}$/.test(String(m.to || "")) ? String(m.to) : null;
    const body = gsm(m.body);
    let id: string | null = m.log_id || null;
    if (!id) { try { id = await c.db.queue({ to: to || String(m.to || "").slice(0, 20), body: body.slice(0, 1600), purpose: m.purpose, ref_kind: m.ref_kind || null, ref_id: m.ref_id || null }); } catch (_) { id = null; } }
    if (!id) { out[i] = { ok: false, error: NOT_LOGGED, log_id: null }; continue; }
    const bad = !textsReady(c.env) ? NOT_SET_UP : !to ? "Not a mobile number" : !body || body.length > MAX_LEN ? "The words are empty or longer than two texts" : null;
    if (bad) { await done(id, null, bad); out[i] = { ok: false, error: bad, log_id: id }; continue; }
    go.push({ i, id, to: to!, body, purpose: String(m.purpose || "").slice(0, 40) });
  }
  for (let k = 0; k < go.length; k += BATCH) {
    const part = go.slice(k, k + BATCH);
    try {
      const r = await call(c, "/v1/messages", { method: "POST", body: JSON.stringify({ messages: part.map((p) => ({ content: p.body, destination_number: p.to, format: "SMS", delivery_report: true,
        metadata: { purpose: p.purpose, ref: p.id.slice(0, 40) } })) }) });
      let j: any = null; try { j = await r.json(); } catch (_) { j = null; }
      if (!j || typeof j !== "object") j = null;
      // (fourth review) only a refusal (4xx) that says why in JSON is failed: MessageMedia read the batch and took none of it. A fault on
      // its side (5xx), or an answer with no JSON body (a proxy's page, a cut-off answer), may have come after it took the texts: each is
      // unknown (it may still arrive), never sent again by itself.
      if (!r.ok || !j) {
        const said = "MessageMedia said " + r.status + (j && (j.message || j.details) ? ": " + String(j.message || JSON.stringify(j.details)).slice(0, 200) : "");
        const unknown = r.status >= 500 || !j || r.ok;
        const e = why(unknown ? said + (j ? "" : " with no answer we could read") + ": " + MAY_ARRIVE : said, c.env);
        for (const p of part) { await done(p.id, null, e, unknown); out[p.i] = unknown ? { ok: false, unknown: true, error: e, log_id: p.id } : { ok: false, error: e, log_id: p.id }; }
        continue;
      }
      const back: any[] = j && Array.isArray(j.messages) ? j.messages : [];
      for (const p of part) {
        const x = back.find((b) => b && b.metadata && b.metadata.ref === p.id.slice(0, 40));   // (third review) by our reference only
        if (!x) { await done(p.id, null, UNMATCHED, true); out[p.i] = { ok: false, unknown: true, error: UNMATCHED, log_id: p.id }; continue; }
        const pid = typeof x.message_id === "string" ? x.message_id.slice(0, 100) : null;
        await done(p.id, pid, null);
        out[p.i] = { ok: true, provider_id: pid || undefined, log_id: p.id };
      }
    } catch (e) {
      const unknown = e instanceof TimedOut, err = unknown ? TIMED_OUT : why(e, c.env);
      for (const p of part) { await done(p.id, null, err, unknown); out[p.i] = unknown ? { ok: false, unknown: true, error: TIMED_OUT, log_id: p.id } : { ok: false, error: err, log_id: p.id }; }
    }
  }
  return out;
}

// the replies waiting at MessageMedia (not yet confirmed), one page (MessageMedia gives at most 100 a GET). full: a whole page came, so
// more may be waiting once these are confirmed. Not set up, or a fault: none (the next run asks again), and (third review) ok false, so
// the door never takes a fault for a clean read.
export async function readReplyPage(c: TextClient): Promise<{ replies: Reply[]; full: boolean; ok: boolean }> {
  if (!textsReady(c.env)) return { replies: [], full: false, ok: false };
  try {
    const r = await call(c, "/v1/replies", { method: "GET" });
    if (!r.ok) return { replies: [], full: false, ok: false };
    const j: any = await r.json();
    if (!j || !Array.isArray(j.replies)) return { replies: [], full: false, ok: false };
    const list = j.replies;
    const ID = /^[A-Za-z0-9._:-]{1,100}$/, UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
    return { ok: true, full: list.length >= BATCH, replies: list.filter((x: any) => x && typeof x.reply_id === "string" && ID.test(x.reply_id))
      .slice(0, BATCH).map((x: any) => ({ id: x.reply_id, from: String(x.source_number ?? "").slice(0, 20), words: String(x.content ?? "").slice(0, 1600), at: typeof x.date_received === "string" ? x.date_received : null,
        // the text it answers: MessageMedia's id of our message, and the reference we put in its metadata (our log row's id)
        message_id: typeof x.message_id === "string" && ID.test(x.message_id) ? x.message_id : null,
        ref: x.metadata && typeof x.metadata.ref === "string" && UUID.test(x.metadata.ref) ? x.metadata.ref : null })) };
  } catch (_) { return { replies: [], full: false, ok: false }; }
}
export async function readReplies(c: TextClient): Promise<Reply[]> { return (await readReplyPage(c)).replies; }
// replies handled: confirmed, so MessageMedia never gives them again
export async function confirmReplies(c: TextClient, ids: string[]): Promise<boolean> {
  const list = ids.filter((x) => /^[A-Za-z0-9._:-]{1,100}$/.test(x));
  if (!list.length || !textsReady(c.env)) return false;
  try { const r = await call(c, "/v1/replies/confirmed", { method: "POST", body: JSON.stringify({ reply_ids: list }) }); return r.ok; } catch (_) { return false; }
}
