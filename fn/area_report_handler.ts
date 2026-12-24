// The area-report edge function's request handling (fn/area_report.ts is the deployed entry; migration 080, onboarding/AREA-REPORTS-PLAN.md).
// The only door to an area report Tim made for one person and sent himself: no sign-up, only its own link. Two actions, both POST with a
// small JSON body and the link's code (the 14 letters and numbers at its end):
//   open:    the newest sealed copy, exactly as Tim made it, and its version, with a short-lived signed link to its header clip; and the visit. Only this call,
//            made by the page's own script, records a visit: a link preview that only loads the page never does. A new visit (every open
//            within an hour is one) emails Tim once, after the answer where the runtime can, and the database keeps when he was told.
//   photos:  short-lived signed links to the stored photos of up to 24 of one copy's own tiles: the copy the page is showing, by the version
//            open gave it, so a page left open while Tim taps "Update it" keeps its own photos.
// An unknown code, a link Tim turned off, a badly shaped one, and a version the report never had, all get the same answer: {ok: false, reason: "closed"}. A database fault is
// "error", never told as a dead link. The answers never hold a storage path, an id or anything about anyone else's report.
// The body's limit, the caller's network, the signed links' length, the email's frame and the sites that may call are the sales
// report's own (sales_report_handler.ts), and so are the per-network limits in the database (120 opens and 300 photo calls an hour).
// Tested by onboarding/tests/area-report-fn.test.js with fakes for the database, storage and email: no test sends email.
import { box, esc, HEADER_SECONDS, MAX_BODY, PHOTO_SECONDS, PORTAL_URL, reportNet, str } from "./sales_report_handler.ts";

export const AREA_CODE_RE = /^[A-Za-z0-9]{14}$/;
const REASONS = ["busy_network", "closed", "too_many"];

export type AreaDeps = {
  cors: (req: Request) => Record<string, string>;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: any; error: { message: string } | null }>;   // the area_report_public_* functions, with the service role
  sign: (bucket: string, paths: string[], seconds: number) => Promise<Record<string, string>>;   // path -> signed link ({} on failure)
  mail: (kind: string, msg: { to: string; subject: string; html: string }) => Promise<void>;     // sendMail (throws on failure)
  background?: (work: Promise<unknown>) => void;   // EdgeRuntime.waitUntil; missing: the answer waits for the email, so its result is always kept
  now?: () => number;
};

// Tim's one email a visit: who, which report, and whether they have come back
export function visitEmail(t: any, at: number): { subject: string; html: string } {
  t = t && typeof t === "object" ? t : {};
  const name = str(t.name, 120).trim(), about = str(t.about, 160).trim(), n = Number.isInteger(t.visit) && t.visit > 1 ? t.visit as number : 1;
  const when = new Date(at).toLocaleString("en-NZ", { weekday: "long", day: "numeric", month: "long", hour: "numeric", minute: "2-digit", timeZone: "Pacific/Auckland" });
  const what = name ? "their area report" : "an area report", who = name || "Someone";
  const did = n > 1 ? "came back to" : "opened";
  const link = PORTAL_URL + (/^[0-9a-f-]{36}$/.test(String(t.report_id || "")) ? "area-reports/" + t.report_id : "area-reports");
  return {
    subject: `${who} ${did} ${what}${about ? ": " + about : ""}`.replace(/[\r\n]+/g, " ").slice(0, 200),
    html: box(`<p>${esc(who)} ${did} ${what}${about ? " for " + esc(about) : ""} on ${esc(when)}.</p>
<p>${n > 1 ? "This is visit " + n + ". " : ""}Everything within an hour counts as one visit.</p>
<p>See the report and its visits in your portal: <a href="${esc(link)}">${esc(link)}</a></p>`),
  };
}

export function makeHandler(d: AreaDeps) {
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" } });
  const rpc: AreaDeps["rpc"] = async (fn, args) => { try { return await d.rpc(fn, args); } catch (e: any) { return { data: null, error: { message: String(e?.message || e) } }; } };
  const sign = async (bucket: string, paths: string[], seconds: number) => { if (!paths.length) return {}; try { return await d.sign(bucket, paths, seconds); } catch (_) { return {}; } };
  const refused = (data: any) => json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "closed" });
  const tell = async (t: any) => {
    const to = typeof t?.tim_email === "string" ? t.tim_email : "";
    let err: string | null = to ? null : "No email on the profile";
    if (to) { const m = visitEmail(t, (d.now || Date.now)()); try { await d.mail("area_report_visit", { to, subject: m.subject, html: m.html }); } catch (e: any) { err = String(e?.message || e).slice(0, 300) || "Not sent"; } }
    await rpc("area_report_public_told", { p_visit: t.visit_id, p_error: err });
  };
  const handle = async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok");
    if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
    let text = "";
    try { text = await req.text(); } catch (_) { return json({ error: "Bad request" }, 400); }
    if (text.length > MAX_BODY) return json({ error: "Too much" }, 413);
    let body: any = null; try { body = JSON.parse(text); } catch (_) { body = null; }
    if (!body || typeof body !== "object" || Array.isArray(body) || !["open", "photos"].includes(String(body.action || ""))) return json({ error: "Bad request" }, 400);
    const code = typeof body.code === "string" ? body.code : "", net = reportNet(req);
    if (!AREA_CODE_RE.test(code)) return json({ ok: false, reason: "closed" });   // badly shaped: the same answer as an unknown one

    if (body.action === "open") {
      const { data, error } = await rpc("area_report_public_open", { p_code: code, p_net: net });
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true || !data.content || typeof data.content !== "object") return refused(data);
      const h = data.media && typeof data.media === "object" ? data.media : {};
      let header: { video: string; still: string; credit: string } | null = null;
      if (typeof h.path === "string" && /^clips\/[A-Za-z0-9._-]{1,200}$/.test(h.path)) {
        const still = typeof h.still === "string" && /^stills\/[A-Za-z0-9._-]{1,200}$/.test(h.still) ? h.still : "";
        const urls = await sign("header-library", still ? [h.path, still] : [h.path], HEADER_SECONDS);
        if (urls[h.path]) header = { video: urls[h.path], still: still ? urls[still] || "" : "", credit: str(h.credit, 120) || "DunedinNZ" };
      }
      if (data.tell && typeof data.tell === "object" && typeof data.tell.visit_id === "string") {
        const work = tell(data.tell).catch(() => {});
        if (d.background) { try { d.background(work); } catch (_) { await work; } } else await work;
      }
      return json({ ok: true, version: data.version, content: data.content, header });
    }

    // photos
    if (!Number.isInteger(body.version) || body.version < 1 || body.version > 100000) return json({ ok: false, reason: "closed" });
    const tiles = Array.isArray(body.tiles) ? body.tiles.filter((x: unknown) => Number.isInteger(x) && (x as number) >= 0 && (x as number) < 100000) : [];
    if (tiles.length > 24) return json({ ok: false, reason: "too_many" });
    const { data, error } = await rpc("area_report_public_photos", { p_code: code, p_net: net, p_version: body.version, p_tiles: tiles });
    if (error || !data) return json({ ok: false, reason: "error" });
    if (data.ok !== true) return refused(data);
    const photos: Record<string, unknown> = data.photos && typeof data.photos === "object" ? data.photos : {};
    const ours = (v: unknown): string[] => Array.isArray(v) ? v.filter((p) => typeof p === "string" && /^sales\/[A-Za-z0-9/._-]{1,250}$/.test(p) && !p.includes("..")) : [];
    const urls = await sign("sales-library", Object.values(photos).flatMap(ours), PHOTO_SECONDS);
    const out: Record<string, string[]> = {};
    for (const k of Object.keys(photos)) if (/^[0-9]{1,5}$/.test(k)) out[k] = ours(photos[k]).map((p) => urls[p]).filter(Boolean);
    return json({ ok: true, photos: out });
  };
  return async (req: Request): Promise<Response> => {
    let res: Response;
    try { res = await handle(req); } catch (_) { res = json({ ok: false, reason: "error" }, 500); }
    const h = d.cors(req); for (const k of Object.keys(h)) res.headers.set(k, h[k]);
    return res;
  };
}
