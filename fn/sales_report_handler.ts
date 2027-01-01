// The sales-report edge function's request handling (fn/sales_report.ts is the deployed entry). The Dunedin Sales Report's only door:
// people with no account never reach a table or a database function themselves (the report_public_* functions of migration 068 can
// be run by the service role only). Its actions, all POST with a small JSON body:
//   open:    the teaser for anyone: city figures, the suburbs and their sale counts, the areas that open as one, the header (a short-lived
//            signed link to Tim's chosen clip and its still), the review, Tim's public contact and a form stamp. No address, price or
//            photo of any sale.
//            (110, onboarding/REPORT-WAYS-IN-PLAN.md) from: the link's own tag. A reader of Tim's emails (the database has the one list of
//            tags) gets the report's rows with it (reader: true), and no sign-up: nothing about them is kept. Their photos come the same way.
//   signup:  the form. The database checks the bot guard (the hidden field, the form stamp), the limits and every field, and keeps the
//            sign-up; this function then emails the person their own link (sendMail: logged in email_log) and records the send. A robot,
//            or an address already sent three links today, is told it went and nothing is sent. The form's market update tick is passed
//            as "wants" only: a tick typed into this anonymous form is never consent.
//            (110) the report opens at once: the answer carries this phone's own code (token), never the emailed link's, and whether the
//            email went (mailed). The email typed is not confirmed until its link is opened. The answer is the same, at the same fixed time,
//            for a known email and a new one, and one that has had its three emails today; a robot gets a code that opens nothing. Only a page that says it knows how (now: true) is given
//            the code: one saved from before says "Check your email", as it did. "Use a different email" is this same form, with the code this
//            phone had (old): for Tim's notes only, and nothing in the answer or its limits changes with it.
//   text_signup: (078, onboarding/TEXT-SIGNUP-PLAN.md) the sale texts' own sign-up, from its page or the panel on the public report: name,
//            mobile and suburbs, no email. The same bot guard, limits and spam answer as signup. One text goes (its link checks the number
//            and opens "Your texts are on"). The page is told the same whatever the number: new, waiting, on or stopped, and always SIGNUP_MS
//            after it asked: the text goes, and its result is recorded, in the background. So neither the answer nor its speed says whether a
//            number is known. A text the texting company refused is never told to the page: the next morning's run tries again (3 refusals at most), and Tim is
//            emailed once a day (report_texts_refused). One whose send was lost midway is "unknown" and not sent again: it may have gone.
//            Texts off, held or not set up: "off", nothing kept.
//   text_email: (078) "Email me the report", from the pages a text opens: one email, with the person's own token. The database keeps it as
//            asked for only; it becomes theirs when the link in that email is opened. The answer is the same whether or not the email is
//            known, at the same fixed time, with the email sent (and a failure recorded) in the background, and never carries the emailed link. (110) The
//            report opens at once (open and now: true), with mailed as signup's and this phone's own code (token); also "Send it again". A report
//            that is open keeps its email: any other is "other_email", whatever that email is (the page has the form for it). open without
//            now: they have shown the email is theirs, nothing sent.
//   report:  the whole report, with the person's own link (the token). (078) Someone with no proven email (limited: true) gets who they
//            are, their texts and the public counts, and no row of it: the database decides that, for every action here. The first open makes the person and the lead, or joins them
//            to someone on record by the proven email only. (110) An email confirmed on a lead Tim has closed: he is emailed once, after the
//            answer (closedEmail; tried again the next time the link is opened if it didn't go), and the page is told nothing of it.
//   photos:  short-lived signed links to the stored photos of up to 24 of the report's sales, and the suburb being looked at.
//   more:    the optional steps (address, timing, "Ask Tim to call me") and the market update yes (consent: their own tap on the
//            button on their report, with their token). The first call request emails Tim once. (071) A call from someone with no
//            checked mobile carries the mobile they type: it is kept (report_public_texts, call), texted once with their report's
//            code link (opening it checks the number), and Tim's email says "checked by text" or "not checked yet".
//            (079, onboarding/ADDRESS-QUESTIONS-PLAN.md) And from the pages a text opens: do they own a home here, or somewhere else. The answer
//            says which of these are answered, never the address or the suburb.
//   texts:   (071, onboarding/SALES-TEXTS-PLAN.md) "Know the moment a home sells near you" on their report: ask (suburbs, mobile),
//            change the suburbs (077: one or more), or stop. The first text goes at once through the Texting engine (fn/texts.ts). Off (texts_on false,
//            or the texting secrets missing): only a stop is taken. (110) A text to a number typed on the card, or with a call, counts with the forms
//            (ten a day by network, all together). A number its holder has stopped is sent nothing, and the page is told, at the same time, what it is told of any.
//   text_open: a code from a text (?s=): the person's own link (the token), the number is checked, and (077) the suburb the text was about.
//            (078) And the page it opens (view): one home with its price and the text's other homes by address only, or "Your texts are on".
//   texts_run, texts_replies: (071) only from the database's own cron jobs, with the x-texts-secret header (the secret is made by
//            the database and read here with report_texts_secret; it is never in a file). texts_run sends the week's sale texts (130: Saturday 11am; 131: or the time each reader chose; on other days only first texts held back)
//            (second review: in batches of up to 100, stopping before the function's time limit; the rest are let go, so the next
//            run sends them); texts_replies reads replies, page after page: a STOP stops that number at once, and a stop with more
//            words than the bare one, and any other reply, is emailed to Tim once. (third review) A read that is starved (a full page of
//            replies that are not ours, or 10 full pages in one run: ours may be buried, so a STOP may be missed) holds every new text in
//            the database (report_texts_replies_state) and emails Tim once a day at most; the first read that comes back clean lifts it.
//            (fourth review) Starved is decided by what could be confirmed: a full page on which nothing could be (the same page would
//            come back), or 10 full pages. Texts are also held while no read has come back clean for 2 hours (a read that keeps failing),
//            and Tim is emailed once a day that they are paused. The read stops before 50 seconds; a read cut short counts toward nothing.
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
import type { Reply, SendResult, TextMsg } from "./texts.ts";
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
export const HEADER_SECONDS = 3600, PHOTO_SECONDS = 3600;   // (086) these, str and box are shared with the area reports' door

type Rpc = (fn: string, args: Record<string, unknown>) => Promise<{ data: any; error: { message: string } | null }>;
export type Deps = {
  cors: Record<string, string> | ((req: Request) => Record<string, string>);
  rpc: Rpc;                                                                         // the report_public_* functions, with the service role
  sign: (bucket: string, paths: string[], seconds: number) => Promise<Record<string, string>>;   // path -> signed link ({} on failure)
  mail: (kind: string, msg: { to: string; subject: string; html: string }) => Promise<void>;     // sendMail (throws on failure)
  // (071) the Texting engine (fn/texts.ts) as this door uses it; missing or not ready (no texting secrets): nothing is texted
  texts?: {
    ready: () => boolean;
    send: (m: TextMsg) => Promise<SendResult>;                        // sendText: logs the answer in text_log, never throws (unknown: a timeout)
    sendMany?: (ms: TextMsg[]) => Promise<SendResult[]>;               // (second review) sendTexts: up to 100 in one POST, one answer each
    replies: () => Promise<Reply[]>;                                   // readReplies
    replyPage?: () => Promise<{ replies: Reply[]; full: boolean; ok?: boolean }>;   // (second review) readReplyPage: full when 100 came (more may wait); (third review) ok false: a fault
    confirm: (ids: string[]) => Promise<boolean>;                      // confirmReplies
  };
  // (second review) the daily run's clock: it starts a batch only when the batch's longest wait (sendWaitMs, the engine's 15 seconds)
  // still ends inside runBudgetMs (100 seconds, well inside the function's limit); the rest are let go for the next run. Tests: smaller.
  runBudgetMs?: number;
  sendWaitMs?: number;
  // (fourth review) the replies read's clock: it stops before repliesBudgetMs (50 seconds, inside the cron's 60 second wait); a read cut
  // short is neither clean nor starved. Tests: smaller.
  repliesBudgetMs?: number;
  batchSize?: number;
  now?: () => number;
  // (078) when the answer to a text sign-up, or to an email asked for from the texts' pages, goes (SIGNUP_MS after it was asked), so one
  // that sent a text and one that didn't look alike. Tests: 0.
  signupMs?: number;
  linkWaitMs?: number;   // (110) how long the answer waits to hear whether the email went (LINK_WAIT_MS). Tests: smaller
  // (078) work carried on after the answer (EdgeRuntime.waitUntil, as offer-sign has it). Missing: the answer waits for the work, so its
  // result is always recorded.
  background?: (work: Promise<unknown>) => void;
};

// (071) each name at least 2 letters (letters counted, not characters: "Jo", "Ng", "O'Neill" pass; "J", "J." fail), as the page and
// report_public_signup count them
export const NAME_SHORT = "Please write your first and last name in full";
export const nameFull = (n: unknown) => (String(n ?? "").match(/\p{L}/gu) || []).length >= 2;
// (110) what a robot is given in place of a phone's code: the same shape, and it opens nothing
export const fakeToken = () => btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32)))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
// (071) a code from a text: 12 URL-safe characters (report_text_code)
export const CODE_RE = /^[A-Za-z0-9_-]{12}$/;
// (071) two secrets compared in constant time (the cron jobs' header)
export function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(String(a ?? "")), y = new TextEncoder().encode(String(b ?? ""));
  let d = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) d |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return d === 0 && x.length >= 32;
}

// the person's own link: on the site they signed up from when it is one of ours, else the first
export function linkFor(req: Request, token: string): string {
  const o = req.headers.get("Origin") || "";
  return (SITES.includes(o) ? o : SITES[0]) + REPORT_PATH + "#r=" + token;
}

export const esc = (s: unknown) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
export const str = (v: unknown, max: number) => (typeof v === "string" ? v : "").slice(0, max);

// the sign-off under every email to the public: Tim's public contact as he keeps it in the portal (site_profile_public: off means off)
function signOff(c: any): string {
  c = c && typeof c === "object" ? c : {};
  const lines = [esc(c.name || ""), esc(c.licence || ""), [c.phone ? esc(c.phone) : "", c.email ? esc(c.email) : ""].filter(Boolean).join(" · ")].filter(Boolean);
  return lines.length ? `<p style="margin-top:28px">${lines.join("<br>")}</p>` : "";
}
export const box = (inner: string) => `<div style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.55;color:#2B2A28;max-width:600px">\n${inner}\n</div>`;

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
const WAY_IN: Record<string, string> = { texts_page: "the sale texts page", texts_panel: "the sale texts panel on the report" };   // 078
const cameIn = (p: any) => (WAY_IN[p.way_in] ? WAY_IN[p.way_in] + (p.via === "print" ? ", from " + VIA.print : "") : VIA[p.via] || "online") + (p.tag ? ` (${p.tag})` : "");
const MAINLY: Record<string, string> = { buying: "Mainly buying", selling: "Mainly selling", curious: "Just curious" };
const TIMING: Record<string, string> = { soon: "In the next 6 months", year: "In 6 to 12 months", watching: "Just keeping an eye on things" };
// the one email to Tim when someone asks him to call. It says what happened (fourth review): step (a call step on Needs you, made or
// brought forward; false on a lead he closed or made a file) and connected (he has already connected with them), from report_public_more
// (078) appraisal: they tapped "Ask Tim for a free appraisal" on a page their sale text opens
// (071) mobile_checked: true, the number was checked by a text link; false, not yet; missing, not said (a mobile given on the old form)
// (110) repeat: asked on another phone that typed the email of a lead he has. What became of its step on that lead (report_known_step)
const REPEAT_CALL: Record<string, string> = {
  step: "The lead with that email is on Needs you now. What this phone gave is on that lead, under From the sales report.",
  file: "No step was made, because you have made the lead with that email a file. What this phone gave is on that lead, under From the sales report.",
  closed: "No step was made, because the lead with that email is closed or removed. This email has what this phone gave.",
  busy: "What this phone gave is on the lead with that email, under From the sales report. If that lead isn't on Needs you, this call is not a step there yet.",
};
export function callEmail(p: any): { subject: string; html: string } {
  p = p && typeof p === "object" ? p : {};
  const other = typeof p.repeat === "string" && p.repeat !== "", sure = p.confirmed === true;   // 110: sure: under another name, and that phone has opened the emailed link
  const checked = p.mobile_checked === true ? " (checked by text)" : p.mobile_checked === false ? " (not checked yet)" : "";   // 071
  const rows: [string, string][] = [
    ["Mobile", p.mobile ? `<a href="tel:${esc(String(p.mobile).replace(/[^0-9+]/g, ""))}">${esc(p.mobile)}</a>${checked}` : ""],
    ["Email", p.email ? `<a href="mailto:${esc(p.email)}">${esc(p.email)}</a>` : p.email_typed ? `${esc(p.email_typed)} ${sure ? "(confirmed, also given under another name)" : "(typed, not confirmed)"}` : ""],   // 110: never a link to write to until it is theirs
    ["Came in", esc(cameIn(p))],   // 078
    ["Says", esc(MAINLY[p.mainly] || "")],
    ["Address", esc(p.address || "")],
    ["Moving", esc(TIMING[p.timing] || "")],
    ["Market update", p.consent ? "Said yes on their report" : p.wants ? "Ticked on the form, not said yes on their report yet" : "Not asked for"],
  ].filter(([, v]) => v) as [string, string][];
  return {
    subject: `${p.appraisal === true ? "Sale texts" : "Sales report"}: ${String(p.name || "Someone")} asked you to call`,
    html: box(`<p>${esc(p.name || "Someone")} asked you to call them ${p.appraisal === true ? "about a free appraisal, from your home sale texts." : "from the Dunedin Sales Report."}</p>
<table style="border-collapse:collapse;width:100%">${rows.map(([k, v]) => `<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">${k}</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA">${v}</td></tr>`).join("")}</table>
<p>${other ? REPEAT_CALL[p.repeat] || REPEAT_CALL.busy : (p.phone === true ? "They asked on the phone that signed up. The email was confirmed on another device. " : "") + (p.step === true ? "They are on Needs you, with the call as their next step." : "No step was made, because you have closed this lead or made it a file.")} Open Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>
<p style="color:#6E6A65;font-size:13.5px">${other ? sure ? "They have opened the link we emailed, so the email is theirs too, but the lead with it is under another name." : "They asked on a phone that hasn't opened the link we emailed, so who they are is not confirmed. Check when you call." : p.connected === true ? "You have already connected with them." : "They are a lead until you tap \"I've connected\"."} Nothing has gone to LockedOn or ActivePipe from the report.</p>`),
  };
}

// (110) someone confirmed their email on a lead Tim had closed: told once, so it is never silent. Only he opens the lead again
export function closedEmail(n: any): { subject: string; html: string } {
  n = n && typeof n === "object" ? n : {};
  const name = String(n.name || "Someone"), lead = n.lead_name ? `the lead with that email, ${esc(n.lead_name)}` : "their lead";   // lead_name: it is under another name
  return {
    subject: `Sales report: ${name} confirmed their email, on a lead you closed`,
    html: box(`<p>${esc(name)} opened the link in their Dunedin Sales Report email just now, so their email is confirmed: <a href="mailto:${esc(n.email)}">${esc(n.email)}</a></p>
<p>You had already closed ${lead}, so it is still closed and no step was made. Their report works. If you want to call them, <a href="${PORTAL_URL + (ID_RE.test(String(n.lead_id || "")) ? "leads/" + n.lead_id : "leads")}">open ${n.lead_name ? "that" : "their"} lead</a> and tap Reopen.</p>`),
  };
}

// Tim's one email of a day when the site's cap of sign-ups is reached
export function capEmail(): { subject: string; html: string } {
  return {
    subject: "Sales report: the day's sign-up limit was reached",
    html: box(`<p>The Dunedin Sales Report has had 100 sign-ups in the last 24 hours (the emailed report and home sale texts together), so new sign-ups are being turned away for now. People who try are asked to try again later today.</p>
<p>It opens again by itself as the day's sign-ups age. A busy day (a letterbox drop, a post that took off) can do this, and so can a robot.</p>
<p>Nothing needs doing. If it keeps happening, ask for the limit to be looked at. This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}

// (071) Tim's one email of a day when the day's limit of texts is reached. (078) The number is the database's own (report_texts_limit)
export const TEXTS_LIMIT = 200;   // 078: only for an answer that carries no number
const count = (v: unknown, or: number) => Number.isInteger(v) && (v as number) > 0 ? v as number : or;
export function textsCapEmail(limit?: unknown): { subject: string; html: string } {
  const n = count(limit, TEXTS_LIMIT);
  return {
    subject: "Sales report: the day's texts limit was reached",
    html: box(`<p>The Dunedin Sales Report has sent ${n} texts in the last 24 hours, the most it sends in a day, so no more go out for now.</p>
<p>New sign-ups for home sale texts are kept, and their first text goes in the morning. Someone asking for texts inside their report sees "Texts are very busy just now. Please try again tomorrow." If some of Saturday's home sale texts were still to go, those people get theirs the next Saturday.</p>
<p>It opens again by itself as the day's texts age. Nothing needs doing. If it keeps happening, ask for the limit to be looked at. This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}
// (078) and his one email of a day when it is close: four fifths of the limit
export function textsWarnEmail(used: unknown, limit?: unknown): { subject: string; html: string } {
  const n = count(limit, TEXTS_LIMIT), u = count(used, Math.round(n * 4 / 5));
  return {
    subject: `Sales report: ${u} of the day's ${n} texts have gone`,
    html: box(`<p>The Dunedin Sales Report has sent ${u} texts in the last 24 hours. The most it sends in a day is ${n}.</p>
<p>At ${n}, new sign-ups for home sale texts are kept and get their first text in the morning, and you get one more email.</p>
<p>Nothing needs doing. If you are putting the sale texts out to a lot of people, ask for the limit to be looked at. This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}
// (078) and his one email of a day when the texting company refuses a text. No name and no number.
export function textsRefusedEmail(refused?: unknown): { subject: string; html: string } {
  const n = count(refused, 1), one = n === 1;
  return {
    subject: "Sales report: a text was refused by the texting company",
    html: box(`<p>The texting company (MessageNet) refused ${one ? "1 text" : n + " texts"} from the Dunedin Sales Report in the last 24 hours, so ${one ? "it" : "they"} did not go.</p>
<p>A first text to someone who signed up on the home sale texts' own form is tried again the next morning, until it has been refused 3 times. They are not told, and Leads, Sales report, Waiting to open shows them. Someone who asked for the texts from inside their report was told it didn't go, and can ask again. The sales in a refused home sale text go in that person's next one.</p>
<p>One or two can be a wrong number. If it is more than that, check your MessageNet account (its credit, and that the portal's key still works). This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}
// (third review) Tim's one email of a day when the replies to the portal's texts may be buried among other replies on the MessageNet
// account (starved): a STOP may be missed, so no new text goes until the replies read cleanly again; a sub-account just for the portal fixes it
export function starvedEmail(): { subject: string; html: string } {
  return {
    subject: "Sales report: replies to texts may be missed",
    html: box(`<p>The Dunedin Sales Report reads the replies to its texts every 15 minutes. Just now it couldn't get to them all: replies to the portal's texts may be buried among the other replies on your MessageNet account (your own web-to-text and LockedOn replies), so a STOP from someone may be missed.</p>
<p>To be safe, the report sends no new texts until it can read its replies cleanly again. It keeps reading them, and starts texting again by itself once it can. Sale texts missed on a Saturday go the next Saturday.</p>
<p>The fix is a MessageNet sub-account just for the portal, with its own API key. Once you have made it in MessageNet, ask for the portal's texting key to be changed to the new one. Nothing else changes.</p>
<p>This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}
// (fourth review) Tim's one email of a day when portal texts are paused because the replies to them could not be read for 2 hours (a
// fault at MessageNet, or the read cut short): since, when they were last read cleanly ("9:15am on 21 Dec"), or none (never since texting
// was switched on)
export function staleEmail(since: unknown): { subject: string; html: string } {
  const when = typeof since === "string" && /^[0-9]{1,2}:[0-9]{2}(am|pm) on [0-9]{1,2} [A-Z][a-z]{2}$/.test(since) ? since : "";
  return {
    subject: "Sales report: portal texts are paused",
    html: box(`<p>Portal texts are paused because replies to them could not be read since ${when ? esc(when) : "texting was switched on"}.</p>
<p>The Dunedin Sales Report reads the replies to its texts every 15 minutes, so that a STOP is always seen. Until it can read them again, it sends no new texts. It keeps trying, and starts texting again by itself once it can. Sale texts missed on a Saturday go the next Saturday.</p>
<p>If this keeps happening, ask for the portal's texting (MessageNet) to be looked at.</p>
<p>This email is sent once a day at most.</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}
// (071) a reply to a text that is not a stop: Tim's one email with the number, the words and who has that number. (sixth review) A stop
// matched only by its number (it answered none of our texts directly) may have been meant for Tim's own texts too: the email says so,
// since reading it here takes it off his MessageNet account's list.
export function replyEmail(r: any): { subject: string; html: string } {
  r = r && typeof r === "object" ? r : {};
  const who = Array.isArray(r.who) ? r.who.filter((x: any) => x && typeof x.name === "string").slice(0, 5) : [];
  const from = String(r.from || "");
  const named = who.length ? who.map((x: any) => esc(x.name)).join(", ") : "";
  const byNumber = r.stop === true && r.matched === true && r.by_number === true;
  const sender = named ? who[0].name + (who.length > 1 ? " and others" : "") : from || "someone";
  return {
    subject: byNumber ? `Sales report: a stop from ${sender} that may be for your own texts too` : `Sales report: a text reply from ${sender}`,
    html: box(`<p>${byNumber ? "A stop came from a number the portal has texted lately, but we couldn't tell which text it answered." : "A reply came to a sales report text."}</p>
<table style="border-collapse:collapse;width:100%">
<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">From</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA">${from ? `<a href="tel:${esc(from.replace(/[^0-9+]/g, ""))}">${esc(from)}</a>` : "Unknown number"}</td></tr>
${named ? `<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">Who</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA">${named}</td></tr>` : ""}
<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">Said</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA;white-space:pre-wrap">${esc(String(r.words || "")) || "(nothing)"}</td></tr></table>
<p>${byNumber ? "Portal texts to this number have stopped. It may have been meant for your own texts too (your MessageNet web texts or LockedOn), and it won't show in your MessageNet replies. Check their words, and if they meant it, stop texting this number there as well." : r.stop === true && r.matched === true ? "It was read as a stop, so texts to this number have stopped. Their words are here in case they need an answer." : r.stop === true ? "It reads as a stop, but it came with no number we could match, so nothing could be stopped. Look at your MessageNet account for who sent it." : "Their texts have not been stopped (only a reply of STOP and the like does that). Reply to them from your phone if it needs an answer."}</p>
<p>Leads in your portal: <a href="${PORTAL_URL}">${PORTAL_URL}</a></p>`),
  };
}

// (seventh review) "busy": report and more could not take the rows of Tim's records they change within about 2 seconds (Tim working on
// the same lead), so nothing was kept; the page tries once more, then asks the person to try again. Never a dead link.
const REASONS = ["busy_network", "busy_site", "busy", "closed", "too_many"];
const TEXT_REASONS = ["off", "too_many_texts", "texted_today", "number_stopped", "busy_texts", "busy_network", "closed", "phone_only", "busy"];   // 071; 078: phone_only, the emailed link can't turn stopped texts back on; 110: busy, as report and more
export const TEXT_FAILED = "We couldn't send the text just now. Please try again in a few minutes.";   // 071
// (second review) a daily text the run had no time left to send: let go (its row says so), so the next run picks its sales up again
export const RUN_LATER = "Not sent: the day's run ran out of time, so the next run sends it";
export const REPLY_PAGES = 10;   // (second review) at most 10 pages of 100 replies a run
export const SIGNUP_MS = 1500;   // 078
export const LINK_WAIT_MS = 4000;   // 110
export const REPLIES_BUDGET_MS = 50000;   // (fourth review) the replies read stops before 50 seconds (the cron waits 60)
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
  // (071) texting: ready only with the engine and its secrets
  const textsReady = () => { try { return !!d.texts && d.texts.ready() === true; } catch (_) { return false; } };
  // the card's state as the page gets it: on only when the switch is on AND texting is set up
  const textsOut = (t: any) => {
    if (!t || typeof t !== "object") return { on: false, state: "none" };
    return Object.assign({}, t, { on: t.on === true && textsReady() });
  };
  // a text the database queued (log_id, to, body): sent now. "sent", "failed", "unknown" (a timeout: it may still arrive, and is never
  // sent again by itself), or null (nothing to send)
  const sendQueued = async (q: any, purpose: string): Promise<"sent" | "failed" | "unknown" | null> => {
    if (!q || typeof q !== "object" || typeof q.log_id !== "string" || !d.texts) {
      if (q && typeof q.log_id === "string") await rpc("text_log_result", { p_id: q.log_id, p_provider: null, p_error: "Texting is not set up" });
      return q && typeof q.log_id === "string" ? "failed" : null;
    }
    try {
      const r = await d.texts.send({ to: String(q.to || ""), body: String(q.body || ""), purpose, ref_kind: "report_texts", log_id: q.log_id });
      return r && r.ok === true ? "sent" : r && r.unknown === true ? "unknown" : "failed";
    } catch (_) { return "failed"; }
  };
  // (fourth review) texts held as stale (replies not read cleanly for 2 hours): Tim's one email of a day, handed over by the database
  // (stale: {tell_tim, tim_email, since}); when it can't go, the day's mark is let go ('stale_unsent') so the next read tells him
  const tellStale = async (st: any): Promise<boolean> => {
    if (!st || typeof st !== "object" || st.tell_tim !== true) return false;
    const to = typeof st.tim_email === "string" ? st.tim_email : "";
    let sent = false;
    if (to) {
      const m = staleEmail(st.since);
      try { await d.mail("sales_report_texts_stale", { to, subject: m.subject, html: m.html }); sent = true; } catch (_) { /* logged by the sender */ }
    }
    if (!sent) await rpc("report_texts_replies_state", { p_state: "stale_unsent" });
    return sent;
  };
  const tellTextsCap = async (a: any) => {
    const to = a?.tim_email;
    if (typeof to !== "string" || !to) return;
    const warn = a.tell === "warn", m = warn ? textsWarnEmail(a.used, a.limit) : textsCapEmail(a.limit);   // 078: the database's own numbers
    try { await d.mail(warn ? "sales_report_texts_warn" : "sales_report_texts_cap", { to, subject: m.subject, html: m.html }); } catch (_) { /* logged by the sender */ }
  };
  // (078) the answer at one fixed time: signupMs after it was asked, or, when the database itself took longer than that, at the next full
  // step of it (never "as soon as it's done", which would say how much there was to do)
  const dueAt = (t0: number) => { const ms = d.signupMs ?? SIGNUP_MS; return ms > 0 ? t0 + Math.max(1, Math.ceil((Date.now() - t0) / ms)) * ms : 0; };   // 0: no fixed time (tests)
  const until = async (due: number) => { const left = due - Date.now(); if (left > 0) await new Promise((r) => setTimeout(r, left)); };
  const onTheDot = (t0: number) => until(dueAt(t0));
  // (078) the sending, after the answer where the runtime can; else before it, so what became of it is always written down. A fault in it
  // never reaches the page.
  const afterwards = async (work: () => Promise<unknown>) => {
    const p = work().catch(() => {});
    if (d.background) { try { d.background(p); return; } catch (_) { /* wait for it here */ } }
    await p;
  };
  // (110) the emailed link, and what became of it written down. True when it went, or is still on its way after linkWaitMs, or at due, the answer's
  // own time (then the work is carried on after the answer, and a failure shows on their report the next time it is opened)
  const sendLink = async (req: Request, data: any, due = 0): Promise<boolean> => {
    const work = (async () => {
      const m = linkEmail(String(data.first_name || ""), linkFor(req, String(data.token)), data.contact);
      let mailError: string | null = null;
      try { await d.mail("sales_report_link", { to: String(data.email), subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
      await rpc("report_public_mailed", { p_id: data.id, p_kind: "link", p_error: mailError });   // the sign-up is kept either way
      return !mailError;
    })().catch(() => false);
    if (d.background) {
      try {
        d.background(work);
        let timer: any;
        const most = d.linkWaitMs ?? LINK_WAIT_MS, wait = due ? Math.min(most, Math.max(0, due - Date.now())) : most;
        const went = await Promise.race([work, new Promise<boolean>((r) => { timer = setTimeout(() => r(true), wait); })]);
        clearTimeout(timer);
        return went;
      } catch (_) { /* wait for it here */ }
    }
    return await work;
  };
  // (110) for a page that opens the report at once: did the email go. The answer's time is settled before the email is sent, so an address that
  // has had its three today (nothing is sent) answers no sooner than one whose email is slow to go
  const mailedOnTheDot = async (req: Request, data: any, t0: number): Promise<boolean> => {
    const due = dueAt(t0), mailed = data.send === true ? await sendLink(req, data, due) : true;   // not sent: a robot, or three to this address today already
    await until(due);
    return mailed;
  };
  // (110) an email confirmed on a lead he has closed: Tim's one email for each. When it can't go, the next opening of that link tries again
  const tellClosed = async (token: string) => {
    const { data } = await rpc("report_public_notice", { p_token: token });
    for (const n of Array.isArray(data) ? data : []) {
      if (typeof n?.tim_email !== "string" || !n.tim_email) continue;
      const m = closedEmail(n);
      let mailError: string | null = null;
      try { await d.mail("sales_report_closed", { to: n.tim_email, subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
      await rpc("report_public_mailed", { p_id: n.id, p_kind: "closed", p_error: mailError });
    }
  };
  // the stored photos' short-lived links
  const photosOut = async (found: any) => {
    const photos = found && typeof found === "object" ? found : {};
    const paths = ([] as string[]).concat(...Object.values(photos).map((v: any) => Array.isArray(v) ? v.filter((p: unknown) => typeof p === "string" && /^sales\//.test(p as string)) : []));
    let urls: Record<string, string> = {};
    if (paths.length) { try { urls = await d.sign("sales-library", paths, PHOTO_SECONDS); } catch (_) { urls = {}; } }
    const out: Record<string, string[]> = {};
    for (const id of Object.keys(photos)) out[id] = (Array.isArray(photos[id]) ? photos[id] : []).map((p: string) => urls[p]).filter(Boolean);
    return out;
  };
  // (078) after a text has gone: is this the 160th or the 200th of the day? The database says so once a day each
  const tellTexts = async () => {
    const { data } = await rpc("report_texts_tell", {});
    if (data && data.tell_tim === true) await tellTextsCap(data);
  };
  // (078) the texting company refused one: Tim is told, once a day (the database keeps the mark)
  const tellRefused = async () => {
    const { data } = await rpc("report_texts_refused", {}), to = data?.tell_tim === true ? data.tim_email : null;
    if (typeof to !== "string" || !to) return;
    const m = textsRefusedEmail(data.refused);
    try { await d.mail("sales_report_texts_refused", { to, subject: m.subject, html: m.html }); } catch (_) { /* logged by the sender */ }
  };
  // the site's cap of sign-ups reached: the first refusal of the day tells Tim (the database marks it, so the next ones don't)
  const tellCap = async (a: any) => {
    if (a?.tell_tim !== true || typeof a.tim_email !== "string" || !a.tim_email) return;
    const m = capEmail();
    try { await d.mail("sales_report_cap", { to: a.tim_email, subject: m.subject, html: m.html }); } catch (_) { /* logged by the sender; the refusal stands */ }
  };
  // the day's run: the database picks the texts (and the checks it owes), this sends them. (second review) In batches (sendMany: up to
  // 100 in one POST; without it, one at a time), each batch started only while its longest wait still ends inside the run's time; the
  // rest are let go (their rows say why, and their library marks are not moved), so the next run picks their sales up again, never
  // marked unknown.
  // (078) first texts the day's limit held back come first in the list, and say so
  const runPurpose = (q: any) => q.purpose === "report_first" ? "report_first" : "report_sold";
  const runTexts = async () => {
    const now = d.now || (() => Date.now()), t0 = now();
    const budget = d.runBudgetMs ?? 100000, wait = d.sendWaitMs ?? 15000, size = Math.max(1, Math.min(100, d.batchSize ?? 100));
    const { data, error } = await rpc("report_texts_run", {});
    if (error || !data) return { ok: false, reason: "error" };
    if (data.on !== true) return { ok: true, on: false, sent: 0, failed: 0 };
    const held = data.held === true;   // (third review) the replies read last were starved: nothing is sent
    // (fourth review) or held as stale (no clean read of the replies in 2 hours): Tim told once a day
    const toldStale = held && data.hold === "stale" ? await tellStale(data.stale) : false;
    const list = (held || !Array.isArray(data.texts) ? [] : data.texts).filter((q: any) => q && typeof q === "object" && typeof q.log_id === "string");
    let sent = 0, failed = 0, unknown = 0, k = 0;
    for (; k < list.length; k += size) {
      if (now() - t0 + wait > budget) break;
      const part = list.slice(k, k + size);
      let rs: ("sent" | "failed" | "unknown" | null)[];
      if (d.texts && d.texts.sendMany) {
        let res: SendResult[] = [];
        try { res = await d.texts.sendMany(part.map((q: any) => ({ to: String(q.to || ""), body: String(q.body || ""), purpose: runPurpose(q), ref_kind: "report_texts", log_id: q.log_id }))); } catch (_) { res = []; }
        rs = part.map((_: any, n: number) => { const r = res[n]; return r && r.ok === true ? "sent" : r && r.unknown === true ? "unknown" : "failed"; });
      } else {
        rs = [];
        for (const q of part) rs.push(await sendQueued(q, runPurpose(q)));
      }
      for (const r of rs) { if (r === "sent") sent++; else if (r === "unknown") unknown++; else failed++; }
    }
    const later = list.slice(k);
    await Promise.all(later.map((q: any) => rpc("text_log_result", { p_id: q.log_id, p_provider: null, p_error: RUN_LATER })));
    if (data.tell_tim === true) await tellTextsCap(data);
    else if (list.length > later.length) await tellTexts();   // 078
    if (failed) await tellRefused();   // 078
    return { ok: true, on: true, held, hold: held ? data.hold ?? null : null, told_stale: toldStale, sent, failed, unknown, later: later.length, unchecked: Number(data.unchecked) || 0, proven: Number(data.proven) || 0, capped: data.tell_tim !== undefined };
  };
  // replies: each logged once; a stop is done in the database; a stop with more than the bare word, (sixth review) a stop matched only by
  // its number (it may be for Tim's own texts too), and any other reply, is emailed to Tim, then marked told. Only replies fully handled are confirmed at MessageMedia (the rest come again on the next run, and Tim is told
  // then). (review) Only replies to a text of ours: one the database doesn't know as ours (ours: false) is left as it is, unconfirmed
  // (Tim's own web-to-text and LockedOn use the same account). (fourth review) Every reply goes to the database, also one with neither its
  // original message id nor our reference (fifth review: or with ones that match none of our texts): the database takes such a one as
  // ours only when it is a stop from a number we texted in the last 30 days. (second review) Page after page: MessageMedia gives at most 100 unconfirmed replies a time, so after ours are confirmed
  // a full page is read again (at most REPLY_PAGES).
  // (fourth review) Starved: a full page on which nothing could be confirmed (replies not ours, and ours that could not be handled: Tim's
  // email failed or the database call errored), because the next read would give the same full page back; or 10 full pages in one run.
  // Clean: a page that is not full (the end of the list reached), with the whole read inside its time and (fifth review) every reply
  // of ours on the way handled (none waiting). Neither: a page that could not be
  // read, a confirm that failed, or a read cut short by its time (it stops before repliesBudgetMs, 50 seconds, so the cron's 60 second
  // wait never cuts it off); what was handled so far is confirmed. The state goes to the database (report_texts_replies_state): starved
  // holds every new text and hands over Tim's email once a day; clean keeps when (texts_replies_clean_at) and lifts the hold; neither
  // ('unread') moves nothing, and when texts are held as stale (no clean read in 2 hours) hands over Tim's "texts are paused" email once a
  // day. Each email is sent here through the one sender; when it can't go, its day's mark is let go so the next read tells him.
  const readTextReplies = async () => {
    const now = d.now || (() => Date.now()), t0 = now(), budget = d.repliesBudgetMs ?? REPLIES_BUDGET_MS;
    const times = new Map<string, string>();   // (131) numbers that chose a time, each with its newest such reply, to be answered once the whole list is read
    let read = 0, stops = 0, told = 0, waiting = 0, others = 0, pages = 0, starved = false, clean = false, confirmed = 0, partial = false, fault = false;
    while (pages < REPLY_PAGES) {
      if (now() - t0 >= budget) { partial = true; break; }   // (fourth review) out of time before the next page
      pages++;
      const pg = d.texts!.replyPage ? await d.texts!.replyPage() : await d.texts!.replies().then((r) => ({ replies: r, full: r.length >= 100, ok: true }));
      if (pg.ok === false) { fault = true; break; }   // (third review) a fault: nothing known about what waits
      const list = Array.isArray(pg.replies) ? pg.replies.slice() : [];
      // (131) oldest first, when each says when it came, so the newest of two times is the one kept
      if (list.every((r) => !isNaN(Date.parse(r.at || "")))) list.sort((a, b) => Date.parse(a.at!) - Date.parse(b.at!));
      read += list.length;
      const done: string[] = [];
      for (const r of list) {
        if (now() - t0 >= budget) { partial = true; break; }   // (fourth review) out of time: the rest come again on the next run
        const { data, error } = await rpc("report_texts_reply", { p_reply: r.id, p_from: r.from, p_words: r.words, p_message: r.message_id || null, p_ref: r.ref || null });
        if (error || !data || data.ok !== true) { waiting++; continue; }   // not confirmable: it comes again
        if (data.ours === false) { others++; continue; }
        if (data.again === true) { done.push(r.id); continue; }
        if (data.time === true) { if (typeof data.log_id === "string") times.set(r.from || r.id, data.log_id); done.push(r.id); continue; }   // (131) 9, 11, 1, 3 or 5: kept
        if (data.stop === true && data.tell_tim !== true) { stops++; done.push(r.id); continue; }
        if (data.stop === true && data.matched === true) stops++;
        if (data.tell_tim === true && typeof data.tim_email === "string" && data.tim_email && typeof data.log_id === "string") {
          const m = replyEmail(data);
          try {
            await d.mail("sales_report_reply", { to: data.tim_email, subject: m.subject, html: m.html });
            await rpc("report_texts_reply_told", { p_id: data.log_id });
            told++; done.push(r.id);
          } catch (_) { waiting++; }   // Tim's email failed: not confirmable, so it comes again and he is told then
        } else waiting++;
      }
      const ok = done.length ? await d.texts!.confirm(done) : true;
      if (!ok) { fault = true; break; }   // (fourth review) the confirm failed: a fault, neither clean nor starved
      confirmed += done.length;
      if (partial) break;
      // (third review) the end of the list reached: nothing is hidden. (fifth review) Clean only when every reply of ours on the way was
      // handled (none waiting: a database error or a failed email leaves one to come again), else unread.
      if (pg.full !== true) { clean = waiting === 0; break; }
      if (!done.length) { starved = true; break; }   // (fourth review) nothing on a full page could be confirmed: the same page would come again
      if (pages >= REPLY_PAGES) starved = true;   // (third review) ten full pages: more wait behind them
    }
    // (third review) the state kept in the database, and Tim told once a day when starved; (fourth review) or when held as stale
    let held: boolean | null = null, toldStarved = false, toldStale = false;
    const st = await rpc("report_texts_replies_state", { p_state: starved ? "starved" : clean ? "clean" : "unread" });
    held = st.data && typeof st.data === "object" ? st.data.held === true : null;
    if (starved && st.data && st.data.tell_tim === true) {
      const to = typeof st.data.tim_email === "string" ? st.data.tim_email : "";
      if (to) {
        const m = starvedEmail();
        try { await d.mail("sales_report_texts_starved", { to, subject: m.subject, html: m.html }); toldStarved = true; } catch (_) { /* logged by the sender */ }
      }
      if (!toldStarved) await rpc("report_texts_replies_state", { p_state: "unsent" });
    }
    if (!starved && !clean && st.data && typeof st.data === "object") toldStale = await tellStale(st.data.stale);
    // (131) the answers to those who chose a time. Only after a clean read, whose state is kept above: a STOP that could not be read or kept never has one
    // sent past it. The time itself is kept either way
    let timed = 0;
    if (clean && held === false) for (const id of times.values()) {
      if (now() - t0 >= budget) break;
      const { data: q } = await rpc("report_text_time_send", { p_log: id });
      if (q && q.tell_tim === true) await tellTextsCap(q);
      const sent = q && typeof q.log_id === "string" ? await sendQueued(q, "report_time") : null;
      if (sent) { timed++; await tellTexts(); }
    }
    return { ok: true, read, stops, told, waiting, others, confirmed, pages, starved, clean, partial, fault, held, told_starved: toldStarved, told_stale: toldStale, ...(times.size ? { times: times.size, timed } : {}) };
  };
  const handle = async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: staticCors });
    if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
    let text = "";
    try { text = await req.text(); } catch (_) { return json({ error: "Bad request" }, 400); }
    if (text.length > MAX_BODY) return json({ ok: false, error: "That is more than the form can take." }, 413);
    let body: any = null; try { body = JSON.parse(text); } catch (_) { body = null; }
    if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "Bad request" }, 400);
    const action = String(body.action || ""), net = reportNet(req);
    if (!["open", "signup", "report", "photos", "more", "texts", "text_open", "text_signup", "text_email", "texts_run", "texts_replies"].includes(action)) return json({ error: "Bad request" }, 400);

    if (action === "open") {
      // 110: with the link's tag, the database may answer with the whole report. A database from before 110 has only the public page
      const from = str(body.from, 40);
      let { data, error } = from ? await rpc("report_public_open_from", { p_net: net, p_tag: from }) : { data: null, error: null };
      if (error || !data) ({ data, error } = await rpc("report_public_open", { p_net: net }));
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: data.reason === "busy_network" ? "busy_network" : "error" });
      return json(Object.assign({}, data, { look: await lookOut(data.look) }, data.texts ? { texts: Object.assign(textsOut(data.texts), { signup: true }) } : {}));   // 078: whether texts are on (texting set up here too), the words to ask with, and that this door has text_signup (an older one passes the database's texts on without it)
    }

    if (action === "signup") {
      // the hidden field filled (often a form-filling robot): told it went; the database records the attempt and keeps nothing
      const t0 = Date.now(), spam = typeof body.website === "string" && body.website.trim() !== "";
      // the email's one strict shape, before the database is asked (a comma, semicolon, space, bracket, quote, colon or backslash never passes)
      if (!spam && !emailOk(str(body.email, 300))) return json({ ok: false, error: "Please check your email address" }, 400);
      // (071) each name at least 2 letters; the mobile is no longer asked for (an old cached page may still send one: same checks)
      if (!spam && (!nameFull(str(body.first_name, 100)) || !nameFull(str(body.last_name, 100)))) return json({ ok: false, error: NAME_SHORT }, 400);
      const p = {
        first_name: str(body.first_name, 100), last_name: str(body.last_name, 100), email: str(body.email, 300).trim(), mobile: str(body.mobile, 40),
        mainly: str(body.mainly, 20), wants: body.wants === true ? "true" : "false", via: body.via === "print" ? "print" : "online",
        tag: str(body.tag, 40), stamp: str(body.stamp, 60), ...(TOKEN_RE.test(str(body.old, 60)) ? { old: str(body.old, 60) } : {}),   // 110: "Use a different email"
      };
      const wide = reportWide(req);   // an IPv6 caller's /48: a second daily key beside the /64 (none for IPv4)
      const { data, error } = await rpc("report_public_signup", { p, p_net: net, p_spam: spam, p_wide: wide || null });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data || data.ok !== true) {
        await tellCap(data);
        return json({ ok: false, reason: REASONS.includes(data?.reason) ? data.reason : "busy_site" });
      }
      const now = body.now === true, phone = typeof data.phone === "string" && TOKEN_RE.test(data.phone) ? data.phone : "";
      // 110: this page opens the report at once. The answer is one shape at one time, whether the email is known, new, or a robot's
      if (now && (phone || data.reason === "spam")) {
        const mailed = await mailedOnTheDot(req, data, t0);
        return json({ ok: true, token: phone || fakeToken(), mailed });
      }
      // a page saved from before 110, or a database from before it: the link is only in the email
      if (data.send !== true) return json({ ok: true });   // spam, or three links today already: nothing more is said
      if (!await sendLink(req, data)) return json({ ok: false, error: "We couldn't send the email just now. Please try again in a few minutes." });
      return json({ ok: true });   // never the emailed code: only the email has it
    }

    // (078) the sale texts' own sign-up
    if (action === "text_signup") {
      const t0 = Date.now(), spam = typeof body.website === "string" && body.website.trim() !== "";
      if (!spam && (!nameFull(str(body.first_name, 100)) || !nameFull(str(body.last_name, 100)))) return json({ ok: false, error: NAME_SHORT }, 400);
      if (!textsReady()) return json({ ok: false, reason: "off" });
      const p = {
        first_name: str(body.first_name, 100), last_name: str(body.last_name, 100), mobile: str(body.mobile, 40),
        suburbs: Array.isArray(body.suburbs) ? body.suburbs.slice(0, 201).map((x: unknown) => str(x, 120)) : [],
        via: body.via === "print" ? "print" : "online", panel: body.panel === true ? "true" : "false", tag: str(body.tag, 40), stamp: str(body.stamp, 60),
      };
      const { data, error } = await rpc("report_public_text_signup", { p, p_net: net, p_spam: spam, p_wide: reportWide(req) || null });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data || data.ok !== true) {
        await tellCap(data);
        return json({ ok: false, reason: data?.reason === "off" ? "off" : REASONS.includes(data?.reason) ? data.reason : "error" });
      }
      const send = data.send && typeof data.send === "object" ? data.send : null;
      await afterwards(async () => {
        const sent = await sendQueued(send, send?.purpose === "report_again" ? "report_again" : "report_first");
        if (data.tell_tim === true) await tellTextsCap(data);
        else if (sent) await tellTexts();
        if (sent === "failed") await tellRefused();
      });
      await onTheDot(t0);
      return json({ ok: true, later: data.later === true });   // the same words whatever the number: never the token, and never whether it is known
    }

    // (071) a code from a text: the person's own link back, and the number checked
    if (action === "text_open") {
      const code = typeof body.code === "string" ? body.code : "";
      if (!CODE_RE.test(code)) return json({ ok: false, reason: "closed" });
      const { data, error } = await rpc("report_public_text_open", { p_code: code, p_net: net });
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true || typeof data.token !== "string" || !TOKEN_RE.test(data.token)) return json({ ok: false, reason: ["busy_network", "busy"].includes(data.reason) ? data.reason : "closed" });
      const out: Record<string, unknown> = typeof data.suburb === "string" && data.suburb ? { ok: true, token: data.token, suburb: data.suburb.slice(0, 120) } : { ok: true, token: data.token };   // 077: the suburb to open on
      // 078: the page it opens. The home is one row of the report; the others only ever carry an address and a suburb, whatever comes here
      if (["home", "on", "report"].includes(data.view)) {
        Object.assign(out, {
          view: data.view, open: data.open === true, gone: data.gone === true, first_name: String(data.first_name || ""), home: data.view === "home" && Array.isArray(data.home) ? data.home : null,
          others: data.view === "home" && Array.isArray(data.others) ? data.others.map((o: any) => ({ address: String(o?.address || ""), suburb: String(o?.suburb || "") })) : [],
          texts: textsOut(data.texts), suburbs: data.suburbs || {}, groups: data.groups || [], more: data.more || {}, look: { contact: data.look?.contact || null },
        });
      }
      return json(out);
    }

    // (071) the cron jobs: only with the database's own secret in the x-texts-secret header
    if (action === "texts_run" || action === "texts_replies") {
      const got = req.headers.get("x-texts-secret") || "";
      if (!got) return json({ error: "Not allowed" }, 401);
      const sec = await rpc("report_texts_secret", {});
      if (sec.error || typeof sec.data !== "string" || !sameSecret(got, sec.data)) return json({ error: "Not allowed" }, 401);
      if (!textsReady()) return json({ ok: true, ready: false });   // no texting secrets: nothing is sent or read (MessageMedia keeps the replies)
      if (action === "texts_run") return json(await runTexts());
      return json(await readTextReplies());
    }

    const token = typeof body.token === "string" ? body.token : "";
    // (110) photos for a reader of Tim's emails, who has no link of their own: by the tag, as the open answered them
    if (action === "photos" && !token && str(body.from, 40)) {
      const ids = Array.isArray(body.ids) ? body.ids.filter((x: unknown) => typeof x === "string" && ID_RE.test(x)) : [];
      if (ids.length > 24) return json({ ok: false, reason: "too_many" });
      const { data, error } = await rpc("report_public_photos_from", { p_net: net, p_tag: str(body.from, 40), p_ids: ids });
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" });
      return json({ ok: true, photos: await photosOut(data.photos) });
    }
    if (!TOKEN_RE.test(token)) return json({ ok: false, reason: "closed" });

    // (078) "Email me the report", from the pages a text opens
    if (action === "text_email") {
      const t0 = Date.now(), em = str(body.email, 300);
      if (!emailOk(em)) return json({ ok: false, error: "Please check your email address" }, 400);
      const { data, error } = await rpc("report_public_text_email", { p_token: token, p_net: net, p_email: em.trim() });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: ["too_many_emails", "other_email", ...REASONS].includes(data.reason) ? data.reason : "closed" });
      const mine = typeof data.phone === "string" && TOKEN_RE.test(data.phone) ? { token: data.phone } : {};   // 110: this phone's own code, never the emailed one
      if (data.open === true) return json({ ok: true, open: true, ...mine });   // their report is open already
      if (data.now === true) {   // 110: the report is open to this phone from now on
        const mailed = await mailedOnTheDot(req, data, t0);
        return json({ ok: true, open: true, now: true, ...mine, mailed });
      }
      if (data.send === true) await afterwards(() => sendLink(req, data));
      await onTheDot(t0);
      return json({ ok: true });   // never the emailed link: only the email has it
    }

    if (action === "report") {
      // 078: mine: the code this browser kept before the emailed link was opened. The database says (mine: true) when it is the same sign-up's
      // own, and the page goes on with it; any other is as if none was sent
      const kept = str(body.mine, 60), two = TOKEN_RE.test(kept) && kept !== token;
      const { data, error } = await (two ? rpc("report_public_report_kept", { p_token: token, p_net: net, p_kept: kept }) : rpc("report_public_report", { p_token: token, p_net: net }));
      // only the database's own "closed" means the link isn't live; an error keeps the person's link (they try again)
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" });
      const { notice, ...shown } = data;   // 110: for Tim, never the page
      if (notice === true) await afterwards(() => tellClosed(token));
      return json(Object.assign({}, shown, { look: await lookOut(data.look), texts: textsOut(data.texts) }));   // 071: the card only when texting is set up
    }

    // (071) the card: ask (suburbs, mobile), change the suburbs, or stop
    if (action === "texts") {
      const t0 = Date.now(), p: Record<string, string | string[]> = {};
      if (body.stop === true) p.stop = "true";
      else if (body.hour !== undefined) p.hour = str(body.hour, 4);   // 131: the time of their Saturday text (the database checks it is one we offer); nothing is sent
      else {
        if (!textsReady()) return json({ ok: false, reason: "off" });
        p.suburb = str(body.suburb, 120);
        // 077: every suburb they chose (an older page sends only suburb); the database checks each against the report's own list
        if (Array.isArray(body.suburbs)) p.suburbs = body.suburbs.slice(0, 201).map((x: unknown) => str(x, 120));
        p.mobile = str(body.mobile, 40);
        const wide = reportWide(req); if (wide) p.wide = wide;   // 110: an IPv6 caller's /48, as the forms: a text to a number typed here counts with them
      }
      const { data, error } = await rpc("report_public_texts", { p_token: token, p_net: net, p });
      if (error) return json({ ok: false, error: plain(error.message || "") }, 400);
      if (!data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) {
        if (data.tell_tim === true) await tellTextsCap(data);
        return json({ ok: false, reason: TEXT_REASONS.includes(data.reason) ? data.reason : "closed" });
      }
      const sent = await sendQueued(data.send, "report_first");   // unknown (a timeout): shown as texted, never sent again by itself
      if (sent) await tellTexts();   // 078
      if (sent === "failed") await tellRefused();   // 078
      if (typeof p.mobile === "string" && p.mobile.trim()) await onTheDot(t0);   // 110: a number that is sent nothing (its holder has stopped these texts) answers no sooner
      const texts = textsOut(data.texts);
      if (sent === "failed") return json({ ok: false, error: TEXT_FAILED, texts: Object.assign(texts, { texted: false }) });   // (second review) as a reload says it
      // (second review) a number this request has texted before: no second text; the page asks them to tap the link in that text
      return json(data.already_texted === true ? { ok: true, texts, already_texted: true } : { ok: true, texts });
    }

    if (action === "photos") {
      const ids = Array.isArray(body.ids) ? body.ids.filter((x: unknown) => typeof x === "string" && ID_RE.test(x)) : [];
      if (ids.length > 24) return json({ ok: false, reason: "too_many" });
      const suburb = str(body.suburb, 60);
      const { data, error } = await rpc("report_public_photos", { p_token: token, p_net: net, p_ids: ids, p_suburb: suburb });
      if (error || !data) return json({ ok: false, reason: "error" });
      if (data.ok !== true) return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" });
      return json({ ok: true, photos: await photosOut(data.photos) });
    }

    if (action === "more") {
      const t0 = Date.now(), p: Record<string, string> = {};
      if (typeof body.address === "string" && body.address.trim()) p.address = body.address.slice(0, 400);
      if (typeof body.timing === "string" && body.timing) p.timing = body.timing.slice(0, 20);
      // (079) do they own a home (here, in the suburb the page asked about; elsewhere; no), and one outside Dunedin. The database checks both,
      // and names a suburb only when it is one of the Sales library's
      if (typeof body.own === "string" && body.own) { p.own = body.own.slice(0, 20); if (typeof body.own_in === "string" && body.own_in) p.own_in = body.own_in.slice(0, 120); }
      if (typeof body.away === "string" && body.away) p.away = body.away.slice(0, 20);
      if (body.call === true) p.call = "true";
      if (body.consent === true) p.consent = "true";   // the market update yes, from the button on their report
      // (071) a call: the mobile first (kept, and texted once with their code link when it isn't checked yet); none at all, refused
      let call: any = null;
      if (p.call) {
        const wide = reportWide(req);   // 110: as the card
        // (third review) ready: the door's texting secrets, so no call text (and no words kept with it) when they are missing
        const c = await rpc("report_public_texts", { p_token: token, p_net: net, p: { call: "true", mobile: str(body.mobile, 40), ready: textsReady() ? "true" : "false", ...(wide ? { wide } : {}) } });
        if (c.error) return json({ ok: false, error: plain(c.error.message || "") }, 400);
        if (!c.data) return json({ ok: false, reason: "error" });
        if (c.data.ok !== true) return json({ ok: false, reason: REASONS.includes(c.data.reason) ? c.data.reason : "closed" });
        call = c.data;
        // (fifth review) the site's texts cap reached by this call's text: the day's first refusal tells Tim (the database marks it once)
        if (call.tell_tim === true) await tellTextsCap(call);
        if (!call.mobile) return json({ ok: false, error: "Please add your mobile number, so Tim can call you" }, 400);
      }
      const { data, error } = await rpc("report_public_more", { p_token: token, p_net: net, p });
      // 071: the call not kept, its text not sent
      const unsent = async () => { if (call?.send?.log_id) await rpc("text_log_result", { p_id: call.send.log_id, p_provider: null, p_error: "Not sent: the call request was not saved" }); };
      if (error) { await unsent(); return json({ ok: false, error: plain(error.message || "") }, 400); }
      if (!data) { await unsent(); return json({ ok: false, reason: "error" }); }
      if (data.ok !== true) { await unsent(); return json({ ok: false, reason: REASONS.includes(data.reason) ? data.reason : "closed" }); }
      const texted = call ? await sendQueued(call.send, "report_call") : null;   // 071
      if (texted) await tellTexts();   // 078
      if (texted === "failed") await tellRefused();   // 078
      if (data.call_new === true) {
        let mailError: string | null = null;
        const to = typeof data.tim_email === "string" ? data.tim_email : "";
        if (!to) mailError = "No email address on Tim's profile";
        else {
          // 071: checked or not yet; (review) nothing said about checking for a mobile given on the old form (checked null)
          const m = callEmail(Object.assign({}, data.person, { appraisal: body.about === "appraisal" }, call ? { mobile: call.mobile, mobile_checked: call.checked === true ? true : call.checked === false ? false : undefined } : {}));
          try { await d.mail("sales_report_call", { to, subject: m.subject, html: m.html }); } catch (e: any) { mailError = String(e?.message || e).slice(0, 300) || "failed"; }
        }
        await rpc("report_public_mailed", { p_id: data.id, p_kind: "call", p_error: mailError });   // Needs you shows it either way
      }
      if (call && str(body.mobile, 40).trim()) await onTheDot(t0);   // 110: as the card
      return json({ ok: true, more: data.more || {}, mobile: call ? Object.assign({ checked: call.checked === true }, call.hidden === true ? { hidden: true } : { mobile: call.mobile }) : undefined });   // 078: hidden: asked with an emailed link, never told the mobile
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
