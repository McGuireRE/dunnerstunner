// The sales-report edge function's request handling (fn/sales_report.ts is the deployed entry). The Dunedin Sales Report's only door:
// people with no account never reach a table or a database function themselves (the report_public_* functions of migration 068 can
// be run by the service role only). Five actions, all POST with a small JSON body:
//   open:    the teaser for anyone: city figures, the suburbs and their sale counts, the areas that open as one, the header (a short-lived
//            signed link to Tim's chosen clip and its still), the review, Tim's public contact and a form stamp. No address, price or
//            photo of any sale.
//   signup:  the form. The database checks the bot guard (the hidden field, the form stamp), the limits and every field, and keeps the
//            sign-up; this function then emails the person their own link (sendMail: logged in email_log) and records the send. A robot,
//            or an address already sent three links today, is told it went and nothing is sent. The form's market update tick is passed
//            as "wants" only: a tick typed into this anonymous form is never consent.
//   report:  the whole report, with the person's own link (the token). The first open makes the person and the lead, or joins them
//            to someone on record by the proven email only.
//   photos:  short-lived signed links to the stored photos of up to 24 of the report's sales, and the suburb being looked at.
//   more:    the optional steps (address, timing, "Ask Tim to call me") and the market update yes (consent: their own tap on the
//            button on their report, with their token). The first call request emails Tim once.
// The caller's network is read as offer-public reads it (netOf), then an IPv6 address is cut to its /64 (reportNet), so one home or
// phone network can't dodge the per-network limits by changing the end of its address; a sign-up from IPv6 also carries its /48
// (reportWide), a second daily key (20 a /48 a day) so a caller given a whole /48 can't step from /64 to /64. The email is checked
// against one strict shape (EMAIL_RE, the same as the page and the database) before the database is asked. When the site's daily cap of sign-ups is
// reached, the database hands over Tim's email the first time that day, and he is told once (sales_report_cap, through sendMail).
// A database error is never told as a dead link: the answer is reason "error", and the page keeps the person's link.
// Everything the caller sends is data. The link in the email is always on one of our own sites (the page's own when it is one of them).
// Tested by onboarding/tests/sales-report-fn.test.js with fakes for the database, storage and email: no test sends email.

import { APP_ORIGINS } from "./cors_app.ts";
import { netOf } from "./offer_public_handler.ts";   // the caller's network, read as the offer form's door reads it (one rule)
export { netOf };

// An IPv6 address read into its eight groups; an IPv4 address written as IPv6 (::ffff:203.0.113.7) as that IPv4 address; anything
// else null.
function readV6(raw: string): string[] | { v4: string } | null {
  let a = raw.trim().toLowerCase();
  const br = /^\[([^\]]+)\]/.exec(a); if (br) a = br[1];
  a = a.replace(/%.*$/, "");
  if (!a.includes(":")) return null;
  const v4 = /^(.*:)(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(a);
  if (v4) {
    const p = v4.slice(2, 6).map(Number);
    if (p.some((n) => n > 255)) return null;
    if (/^(::|(0{1,4}:){5})ffff:$/.test(v4[1])) return { v4: p.join(".") };
    a = v4[1] + ((p[0] << 8) + p[1]).toString(16) + ":" + ((p[2] << 8) + p[3]).toString(16);
  }
  const halves = a.split("::");
  if (halves.length > 2) return null;
  const head = halves[0] ? halves[0].split(":") : [], tail = halves.length === 2 && halves[1] ? halves[1].split(":") : [];
  const fill = 8 - head.length - tail.length;
  if ((halves.length === 1 && fill !== 0) || fill < 0) return null;
  const g = head.concat(Array(fill).fill("0"), tail);
  if (!g.every((x) => /^[0-9a-f]{1,4}$/.test(x))) return null;
  return g.map((x) => parseInt(x, 16).toString(16));
}
// An address as the limits count it: IPv4 as it is; IPv6 cut to its first 64 bits ("2001:db8:1:2::/64"), because one home or phone
// network is given a whole /64 and can use any address in it. An IPv4 address written as IPv6 (::ffff:203.0.113.7) is the IPv4 one.
// Anything that isn't an address is kept as it is. (Only this door: offer-public keeps netOf's whole address.)
export function cutNet(ip: string): string {
  const raw = String(ip ?? ""), g = readV6(raw);
  if (!g) return raw;
  if (!Array.isArray(g)) return g.v4;
  return g.slice(0, 4).join(":") + "::/64";
}
// The second, wider key for sign-ups (third review): an IPv6 caller's first 48 bits ("2001:db8:1::/48"), because one customer can be
// given a whole /48, that is 65,536 /64s. The database allows 20 sign-ups a /48 a day beside the /64's own limits. IPv4 (and anything
// that isn't an IPv6 address) has no second key: "".
export function wideNet(ip: string): string {
  const g = readV6(String(ip ?? ""));
  return Array.isArray(g) ? g.slice(0, 3).join(":") + "::/48" : "";
}
export const reportNet = (req: Request) => cutNet(netOf(req));
export const reportWide = (req: Request) => wideNet(netOf(req));

// One strict email shape, the same on the page (onboarding/src/sales-report.js), here, in report_public_signup and in report_signups'
// own check (migration 068), on the lower-cased email: nothing the one sender could read as two addresses (a comma or a semicolon and
// more after the address) or as a name and an address. The door also refuses those characters outright before the database is asked.
export const EMAIL_RE = /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$/;
export const EMAIL_BAD = /[,;<>"():\\\s]/;
export const emailOk = (e: string) => { const t = String(e ?? "").trim(); return t.length <= 254 && !EMAIL_BAD.test(t) && EMAIL_RE.test(t.toLowerCase()); };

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

// the greeting: their first name, or "there" when the name could read as a web address (a dot followed by a letter, "Visit.example")
// or is longer than 20 characters (third review: the name is typed by whoever fills in the form)
export function greetName(firstName: string): string {
  const n = String(firstName ?? "").trim();
  return !n || /\.\p{L}/u.test(n) || [...n].length > 20 ? "there" : n;
}
// the email with the person's link (EMAIL-VOICE.md: plain, warm, short)
export function linkEmail(firstName: string, link: string, contact: any): { subject: string; html: string } {
  return {
    subject: "Your Dunedin Sales Report",
    html: box(`<p>Hi ${esc(greetName(firstName))},</p>
<p>Here is your Dunedin Sales Report: every home sold in Dunedin over the last 12 months, suburb by suburb, with prices and photos.</p>
<p><a href="${esc(link)}" style="display:inline-block;background:#2B2A28;color:#ffffff;text-decoration:none;padding:12px 20px;border-radius:8px">Open my report</a></p>
<p>The link is yours to keep. It shows the latest sales whenever you open it, so keep this email and come back any time.</p>
<p style="color:#6E6A65;font-size:13.5px">If you didn't ask for this, you can ignore this email and nothing more will be sent.</p>${signOff(contact)}`),
  };
}

const VIA: Record<string, string> = { print: "the printed QR code", online: "online" };
const MAINLY: Record<string, string> = { buying: "Mainly buying", selling: "Mainly selling", curious: "Just curious" };
const TIMING: Record<string, string> = { soon: "In the next 6 months", year: "In 6 to 12 months", watching: "Just keeping an eye on things" };
// the one email to Tim when someone asks him to call. It says what happened (fourth review): step (a call step on Needs you, made or
// brought forward; false on a lead he closed or made a file) and connected (he has already connected with them), from report_public_more
export function callEmail(p: any): { subject: string; html: string } {
  p = p && typeof p === "object" ? p : {};
  const rows: [string, string][] = [
    ["Mobile", p.mobile ? `<a href="tel:${esc(String(p.mobile).replace(/[^0-9+]/g, ""))}">${esc(p.mobile)}</a>` : ""],
    ["Email", p.email ? `<a href="mailto:${esc(p.email)}">${esc(p.email)}</a>` : ""],
    ["Came in", esc((VIA[p.via] || "online") + (p.tag ? ` (${p.tag})` : ""))],
    ["Says", esc(MAINLY[p.mainly] || "")],
    ["Address", esc(p.address || "")],
    ["Moving", esc(TIMING[p.timing] || "")],
    ["Market update", p.consent ? "Said yes on their report" : p.wants ? "Ticked on the form, not said yes on their report yet" : "Not asked for"],
  ].filter(([, v]) => v) as [string, string][];
  return {
    subject: `Sales report: ${String(p.name || "Someone")} asked you to call`,
    html: box(`<p>${esc(p.name || "Someone")} asked you to call them from the Dunedin Sales Report.</p>
<table style="border-collapse:collapse;width:100%">${rows.map(([k, v]) => `<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">${k}</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA">${v}</td></tr>`).join("")}</table>
<p>${p.step === true ? "They are on Needs you, with the call as their next step." : "No step was made, because you have closed this lead or made it a file."} Open Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>
<p style="color:#6E6A65;font-size:13.5px">${p.connected === true ? "You have already connected with them." : "They are a lead until you tap \"I've connected\"."} Nothing has gone to LockedOn or ActivePipe from the report.</p>`),
  };
}

// Tim's one email of a day when the site's cap of sign-ups is reached
export function capEmail(): { subject: string; html: string } {
  return {
    subject: "Sales report: the day's sign-up limit was reached",
    html: box(`<p>The Dunedin Sales Report has had 100 sign-ups in the last 24 hours, so new sign-ups are being turned away for now. People who try see "The report is very busy just now. Please try again later today."</p>
<p>It opens again by itself as the day's sign-ups age. A busy day (a letterbox drop, a post that took off) can do this, and so can a robot.</p>
<p>Nothing needs doing. If it keeps happening, ask for the limit to be looked at. This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}

// (seventh review) "busy": report and more could not take the rows of Tim's records they change within about 2 seconds (Tim working on
// the same lead), so nothing was kept; the page tries once more, then asks the person to try again. Never a dead link.
const REASONS = ["busy_network", "busy_site", "busy", "closed", "too_many"];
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
  // a database call that throws is an error like any other (never a dead link)
  const rpc: Rpc = async (fn, args) => { try { return await d.rpc(fn, args); } catch (e: any) { return { data: null, error: { message: String(e?.message || e) } }; } };
  const handle = async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: staticCors });
    if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
    let text = "";
    try { text = await req.text(); } catch (_) { return json({ error: "Bad request" }, 400); }
    if (text.length > MAX_BODY) return json({ ok: false, error: "That is more than the form can take." }, 413);
    let body: any = null; try { body = JSON.parse(text); } catch (_) { body = null; }
    if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "Bad request" }, 400);
    const action = String(body.action || ""), net = reportNet(req);
    if (!["open", "signup", "report", "photos", "more"].includes(action)) return json({ error: "Bad request" }, 400);

    if (action === "open") {
      const { data, error } = await rpc("report_public_open", { p_net: net });
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: data.reason === "busy_network" ? "busy_network" : "error" });
      return json(Object.assign({}, data, { look: await lookOut(data.look) }));
    }

    if (action === "signup") {
      // the hidden field filled (often a form-filling robot): told it went; the database records the attempt and keeps nothing
      const spam = typeof body.website === "string" && body.website.trim() !== "";
      // the email's one strict shape, before the database is asked (a comma, semicolon, space, bracket, quote, colon or backslash never passes)
      if (!spam && !emailOk(str(body.email, 300))) return json({ ok: false, error: "Please check your email address" }, 400);
      const p = {
        first_name: str(body.first_name, 100), last_name: str(body.last_name, 100), email: str(body.email, 300).trim(), mobile: str(body.mobile, 40),
        mainly: str(body.mainly, 20), wants: body.wants === true ? "true" : "false", via: body.via === "print" ? "print" : "online",
        tag: str(body.tag, 40), stamp: str(body.stamp, 60),
      };
      const wide = reportWide(req);   // an IPv6 caller's /48: a second daily key beside the /64 (none for IPv4)
      const { data, error } = await rpc("report_public_signup", { p, p_net: net, p_spam: spam, p_wide: wide || null });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data || data.ok !== true) {
        // the site's cap reached: the first refusal of the day tells Tim (the database marks it, so the next ones don't)
        if (data?.tell_tim === true && typeof data.tim_email === "string" && data.tim_email) {
          const m = capEmail();
          try { await d.mail("sales_report_cap", { to: data.tim_email, subject: m.subject, html: m.html }); } catch (_) { /* logged by the sender; the refusal stands */ }
        }
        return json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "busy_site" });
      }
      if (data.send !== true) return json({ ok: true });   // spam, or three links today already: nothing more is said
      const m = linkEmail(String(data.first_name || ""), linkFor(req, String(data.token)), data.contact);
      let mailError: string | null = null;
      try { await d.mail("sales_report_link", { to: String(data.email), subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
      await rpc("report_public_mailed", { p_id: data.id, p_kind: "link", p_error: mailError });   // the sign-up is kept either way
      if (mailError) return json({ ok: false, error: "We couldn't send the email just now. Please try again in a few minutes." });
      return json({ ok: true });   // never the token: only the email has it
    }

    const token = typeof body.token === "string" ? body.token : "";
    if (!TOKEN_RE.test(token)) return json({ ok: false, reason: "closed" });

    if (action === "report") {
      const { data, error } = await rpc("report_public_report", { p_token: token, p_net: net });
      // only the database's own "closed" means the link isn't live; an error keeps the person's link (they try again)
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" });
      return json(Object.assign({}, data, { look: await lookOut(data.look) }));
    }

    if (action === "photos") {
      const ids = Array.isArray(body.ids) ? body.ids.filter((x: unknown) => typeof x === "string" && ID_RE.test(x)) : [];
      if (ids.length > 24) return json({ ok: false, reason: "too_many" });
      const suburb = str(body.suburb, 60);
      const { data, error } = await rpc("report_public_photos", { p_token: token, p_net: net, p_ids: ids, p_suburb: suburb });
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" });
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
      if (body.consent === true) p.consent = "true";   // the market update yes, from the button on their report
      const { data, error } = await rpc("report_public_more", { p_token: token, p_net: net, p });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" });
      if (data.call_new === true) {
        let mailError: string | null = null;
        const to = typeof data.tim_email === "string" ? data.tim_email : "";
        if (!to) mailError = "No email address on Tim's profile";
        else {
          const m = callEmail(data.person);
          try { await d.mail("sales_report_call", { to, subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
        }
        await rpc("report_public_mailed", { p_id: data.id, p_kind: "call", p_error: mailError });   // Needs you shows it either way
      }
      return json({ ok: true, more: data.more || {} });
    }

    return json({ error: "Bad request" }, 400);
  };
  return async (req: Request): Promise<Response> => {
    let res: Response;
    try { res = await handle(req); } catch (_) { res = json({ ok: false, reason: "error" }, 500); }
    if (typeof d.cors === "function") { const h = d.cors(req); for (const k of Object.keys(h)) res.headers.set(k, h[k]); }
    return res;
  };
}
