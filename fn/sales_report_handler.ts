// The sales-report edge function's request handling (fn/sales_report.ts is the deployed entry). The Dunedin Sales Report's only door:
// people with no account never reach a table or a database function themselves (the report_public_* functions of migration 068 can
// be run by the service role only). Five actions, all POST with a small JSON body:
//   open:    the teaser for anyone: city figures, the suburbs and their sale counts, the areas that open as one, the header (a short-lived
//            signed link to Tim's chosen clip and its still), the review, Tim's public contact, the words beside the tick and a form
//            stamp. No address, price or photo of any sale.
//   signup:  the form. The database checks the bot guard (the hidden field, the form stamp), the limits and every field, and keeps the
//            sign-up; this function then emails the person their own link (sendMail: logged in email_log) and records the send. A robot,
//            or an address already sent three links today, is told it went and nothing is sent.
//   report:  the whole report, with the person's own link (the token). The first open makes or joins the person and the lead.
//   photos:  short-lived signed links to the stored photos of up to 24 of the report's sales, and the suburb being looked at.
//   more:    the optional steps (address, timing, "Ask Tim to call me"). The first call request emails Tim once.
// Everything the caller sends is data. The link in the email is always on one of our own sites (the page's own when it is one of them).
// Tested by onboarding/tests/sales-report-fn.test.js with fakes for the database, storage and email: no test sends email.

import { APP_ORIGINS } from "./cors_app.ts";
import { netOf } from "./offer_public_handler.ts";   // the caller's network, read as the offer form's door reads it (one rule)
export { netOf };

export const MAX_BODY = 4000;
export const TOKEN_RE = /^[A-Za-z0-9_-]{43}$/;
export const ID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
export const SITES = APP_ORIGINS;   // our own two sites (cors_app.ts): the link in the email is always on one of them
export const REPORT_PATH = "/sales-report/";
export const PORTAL_URL = "https://portal.dunnerstunner.co.nz/";
const HEADER_SECONDS = 3600, PHOTO_SECONDS = 3600;

type Rpc = (fn: string, args: Record<string, unknown>) => Promise<{ data: any; error: { message: string } | null }>;
export type Deps = {
  cors: Record<string, string> | ((req: Request) => Record<string, string>);
  rpc: Rpc;                                                                         // the report_public_* functions, with the service role
  sign: (bucket: string, paths: string[], seconds: number) => Promise<Record<string, string>>;   // path -> signed link ({} on failure)
  mail: (kind: string, msg: { to: string; subject: string; html: string }) => Promise<void>;     // sendMail (throws on failure)
};

// the person's own link: on the site they signed up from when it is one of ours, else the first
export function linkFor(req: Request, token: string): string {
  const o = req.headers.get("Origin") || "";
  return (SITES.includes(o) ? o : SITES[0]) + REPORT_PATH + "#r=" + token;
}

export const esc = (s: unknown) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
const str = (v: unknown, max: number) => (typeof v === "string" ? v : "").slice(0, max);

// the sign-off under every email to the public: Tim's public contact as he keeps it in the portal (site_profile_public: off means off)
function signOff(c: any): string {
  c = c && typeof c === "object" ? c : {};
  const lines = [esc(c.name || ""), esc(c.licence || ""), [c.phone ? esc(c.phone) : "", c.email ? esc(c.email) : ""].filter(Boolean).join(" · ")].filter(Boolean);
  return lines.length ? `<p style="margin-top:28px">${lines.join("<br>")}</p>` : "";
}
const box = (inner: string) => `<div style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.55;color:#2B2A28;max-width:600px">\n${inner}\n</div>`;

// the email with the person's link (EMAIL-VOICE.md: plain, warm, short)
export function linkEmail(firstName: string, link: string, contact: any): { subject: string; html: string } {
  return {
    subject: "Your Dunedin Sales Report",
    html: box(`<p>Hi ${esc(firstName)},</p>
<p>Here is your Dunedin Sales Report: every home sold in Dunedin over the last 12 months, suburb by suburb, with prices and photos.</p>
<p><a href="${esc(link)}" style="display:inline-block;background:#2B2A28;color:#ffffff;text-decoration:none;padding:12px 20px;border-radius:8px">Open my report</a></p>
<p>The link is yours to keep. It shows the latest sales whenever you open it, so keep this email and come back any time.</p>
<p style="color:#6E6A65;font-size:13.5px">If you didn't ask for this, you can ignore this email and nothing more will be sent.</p>${signOff(contact)}`),
  };
}

const VIA: Record<string, string> = { print: "the printed QR code", online: "online" };
const MAINLY: Record<string, string> = { buying: "Mainly buying", selling: "Mainly selling", curious: "Just curious" };
const TIMING: Record<string, string> = { soon: "In the next 6 months", year: "In 6 to 12 months", watching: "Just keeping an eye on things" };
// the one email to Tim when someone asks him to call
export function callEmail(p: any): { subject: string; html: string } {
  p = p && typeof p === "object" ? p : {};
  const rows: [string, string][] = [
    ["Mobile", p.mobile ? `<a href="tel:${esc(String(p.mobile).replace(/[^0-9+]/g, ""))}">${esc(p.mobile)}</a>` : ""],
    ["Email", p.email ? `<a href="mailto:${esc(p.email)}">${esc(p.email)}</a>` : ""],
    ["Came in", esc((VIA[p.via] || "online") + (p.tag ? ` (${p.tag})` : ""))],
    ["Says", esc(MAINLY[p.mainly] || "")],
    ["Address", esc(p.address || "")],
    ["Moving", esc(TIMING[p.timing] || "")],
    ["Market update", p.consent ? "Yes, ticked" : "Not ticked"],
  ].filter(([, v]) => v) as [string, string][];
  return {
    subject: `Sales report: ${String(p.name || "Someone")} asked you to call`,
    html: box(`<p>${esc(p.name || "Someone")} asked you to call them from the Dunedin Sales Report.</p>
<table style="border-collapse:collapse;width:100%">${rows.map(([k, v]) => `<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">${k}</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA">${v}</td></tr>`).join("")}</table>
<p>They are on Needs you, with the call as their next step. Open Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>
<p style="color:#6E6A65;font-size:13.5px">They are a lead until you tap "I've connected". Nothing has gone to LockedOn or ActivePipe.</p>`),
  };
}

const REASONS = ["busy_network", "busy_site", "closed", "too_many"];
const SORRY = "Something went wrong. Please try again in a minute.";
// a refusal from the database is a plain message for the person; anything else stays hidden
const plain = (m: string) => /^(Please|That address is too long)/.test(m) ? m.slice(0, 200) : SORRY;

export function makeHandler(d: Deps) {
  const staticCors: Record<string, string> = typeof d.cors === "function" ? {} : d.cors;
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: Object.assign({ "Content-Type": "application/json", "Cache-Control": "no-store" }, staticCors) });
  // the header clip and its still: short-lived signed links (the library's files are never at a public address); the credit always shows
  const lookOut = async (look: any) => {
    const l = look && typeof look === "object" ? look : {};
    let header: any = null;
    const h = l.header;
    if (h && typeof h.path === "string" && /^clips\/[A-Za-z0-9._-]{1,200}$/.test(h.path)) {
      const still = typeof h.still === "string" && /^stills\/[A-Za-z0-9._-]{1,200}$/.test(h.still) ? h.still : "";
      let urls: Record<string, string> = {};
      try { urls = await d.sign("header-library", still ? [h.path, still] : [h.path], HEADER_SECONDS); } catch (_) { urls = {}; }
      if (urls[h.path]) header = { video: urls[h.path], still: still ? urls[still] || "" : "", credit: String(h.credit || "DunedinNZ").slice(0, 120) };
    }
    return { header, review: l.review || null, contact: l.contact || null };
  };
  const handle = async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: staticCors });
    if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
    let text = "";
    try { text = await req.text(); } catch (_) { return json({ error: "Bad request" }, 400); }
    if (text.length > MAX_BODY) return json({ ok: false, error: "That is more than the form can take." }, 413);
    let body: any = null; try { body = JSON.parse(text); } catch (_) { body = null; }
    if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "Bad request" }, 400);
    const action = String(body.action || ""), net = netOf(req);
    if (!["open", "signup", "report", "photos", "more"].includes(action)) return json({ error: "Bad request" }, 400);

    if (action === "open") {
      const { data, error } = await d.rpc("report_public_open", { p_net: net });
      if (error || !data || data.ok !== true) return json({ ok: false, reason: data?.reason === "busy_network" ? "busy_network" : undefined });
      return json(Object.assign({}, data, { look: await lookOut(data.look) }));
    }

    if (action === "signup") {
      // the hidden field filled (often a form-filling robot): told it went; the database records the attempt and keeps nothing
      const spam = typeof body.website === "string" && body.website.trim() !== "";
      const p = {
        first_name: str(body.first_name, 100), last_name: str(body.last_name, 100), email: str(body.email, 300), mobile: str(body.mobile, 40),
        mainly: str(body.mainly, 20), consent: body.consent === true ? "true" : "false", via: body.via === "print" ? "print" : "online",
        tag: str(body.tag, 40), stamp: str(body.stamp, 60),
      };
      const { data, error } = await d.rpc("report_public_signup", { p, p_net: net, p_spam: spam });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data || data.ok !== true) return json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "busy_site" });
      if (data.send !== true) return json({ ok: true });   // spam, or three links today already: nothing more is said
      const m = linkEmail(String(data.first_name || ""), linkFor(req, String(data.token)), data.contact);
      let mailError: string | null = null;
      try { await d.mail("sales_report_link", { to: String(data.email), subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
      try { await d.rpc("report_public_mailed", { p_id: data.id, p_kind: "link", p_error: mailError }); } catch (_) { /* the sign-up is kept either way */ }
      if (mailError) return json({ ok: false, error: "We couldn't send the email just now. Please try again in a few minutes." });
      return json({ ok: true });   // never the token: only the email has it
    }

    const token = typeof body.token === "string" ? body.token : "";
    if (!TOKEN_RE.test(token)) return json({ ok: false, reason: "closed" });

    if (action === "report") {
      const { data, error } = await d.rpc("report_public_report", { p_token: token, p_net: net });
      if (error || !data || data.ok !== true) return json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "closed" });
      return json(Object.assign({}, data, { look: await lookOut(data.look) }));
    }

    if (action === "photos") {
      const ids = Array.isArray(body.ids) ? body.ids.filter((x: unknown) => typeof x === "string" && ID_RE.test(x)) : [];
      if (ids.length > 24) return json({ ok: false, reason: "too_many" });
      const suburb = str(body.suburb, 60);
      const { data, error } = await d.rpc("report_public_photos", { p_token: token, p_net: net, p_ids: ids, p_suburb: suburb });
      if (error || !data || data.ok !== true) return json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "closed" });
      const photos = data.photos && typeof data.photos === "object" ? data.photos : {};
      const paths = ([] as string[]).concat(...Object.values(photos).map((v: any) => Array.isArray(v) ? v.filter((p: unknown) => typeof p === "string" && /^sales\//.test(p as string)) : []));
      let urls: Record<string, string> = {};
      if (paths.length) { try { urls = await d.sign("sales-library", paths, PHOTO_SECONDS); } catch (_) { urls = {}; } }
      const out: Record<string, string[]> = {};
      for (const id of Object.keys(photos)) out[id] = (Array.isArray(photos[id]) ? photos[id] : []).map((p: string) => urls[p]).filter(Boolean);
      return json({ ok: true, photos: out });
    }

    if (action === "more") {
      const p: Record<string, string> = {};
      if (typeof body.address === "string" && body.address.trim()) p.address = body.address.slice(0, 400);
      if (typeof body.timing === "string" && body.timing) p.timing = body.timing.slice(0, 20);
      if (body.call === true) p.call = "true";
      const { data, error } = await d.rpc("report_public_more", { p_token: token, p_net: net, p });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data || data.ok !== true) return json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "closed" });
      if (data.call_new === true) {
        let mailError: string | null = null;
        const to = typeof data.tim_email === "string" ? data.tim_email : "";
        if (!to) mailError = "No email address on Tim's profile";
        else {
          const m = callEmail(data.person);
          try { await d.mail("sales_report_call", { to, subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
        }
        try { await d.rpc("report_public_mailed", { p_id: data.id, p_kind: "call", p_error: mailError }); } catch (_) { /* Needs you shows it either way */ }
      }
      return json({ ok: true, more: data.more || {} });
    }

    return json({ error: "Bad request" }, 400);
  };
  return async (req: Request): Promise<Response> => {
    const res = await handle(req);
    if (typeof d.cors === "function") { const h = d.cors(req); for (const k of Object.keys(h)) res.headers.set(k, h[k]); }
    return res;
  };
}
