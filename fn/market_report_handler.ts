// The market-report edge function's request handling (fn/market_report.ts is the deployed entry; migration 140, onboarding/MARKET-REPORT-PLAN.md).
// The only door to the Dunedin market report: no sign-up, only the report's own link. Two actions, both POST with a small JSON body and the
// link's code:
//   open:  the year's figures (never an address), Tim's words for readers, his public contact and a form stamp. Nothing about the reader is kept.
//   call:  "Ask Tim to call me": first and last name, mobile and email. It is the sales report's own sign-up (report_public_signup: the same
//          bot guard, limits and checks) and its own call (report_public_more), with the tag market-report, so the person, the lead and the step
//          on Needs you are made in one place. NO email goes to the reader, because they asked for a call and not for a report: only Tim is emailed.
//          The home they described on the page goes in his email. The page is told only that it went: never whether they are known.
// An unknown code, a link Tim turned off and a badly shaped one get the same answer: {ok: false, reason: "closed"}. A database fault is "error".
// Tested by onboarding/tests/market-report-fn.test.js with fakes: no test sends email.
import { callEmail, emailOk, esc, MAX_BODY, nameFull, reportNet, reportWide, str } from "./sales_report_handler.ts";

export const MARKET_CODE_RE = /^[A-Za-z0-9]{14}$/;
export const MARKET_TAG = "market-report";
const KINDS: Record<string, string> = { H: "House", T: "Townhouse", U: "Unit or flat", A: "Apartment" };

export type MarketDeps = {
  cors: (req: Request) => Record<string, string>;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: any; error: { message: string } | null }>;   // with the service role
  mail: (kind: string, msg: { to: string; subject: string; html: string }) => Promise<void>;     // sendMail (throws on failure)
};

// the home they described, in one line: only known kinds, plain suburb letters and sensible sizes, so nothing else typed can reach the email
export function homeLine(h: any): string {
  h = h && typeof h === "object" && !Array.isArray(h) ? h : {};
  const n = (v: unknown, lo: number, hi: number) => Number.isInteger(v) && (v as number) >= lo && (v as number) <= hi ? v as number : 0;
  const sub = str(h.s, 60).trim(), beds = n(h.b, 1, 9), floor = n(h.f, 20, 1000), land = h.k === "H" || h.k === "T" ? n(h.l, 1, 50000) : 0;
  return [KINDS[String(h.k)] || "", beds ? beds + (beds === 1 ? " bedroom" : " bedrooms") : "", floor ? floor + " m² floor" : "", land ? land + " m² land" : "",
    /^[\p{L}][\p{L} '()-]*$/u.test(sub) ? sub : ""].filter(Boolean).join(", ");
}
// Tim's email is the sales report's, in this report's name, with the home they described
export function marketCallEmail(person: any, home: string): { subject: string; html: string } {
  const m = callEmail(person);
  const html = m.html.replace("from the Dunedin Sales Report.", "from the Dunedin market report.");
  return { subject: m.subject.replace(/^Sales report: /, "Market report: ").replace(/[\r\n]+/g, " ").slice(0, 200),
    html: home ? html.replace("</table>", () => `<tr><td style="padding:6px 10px 6px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">Home described</td><td style="padding:6px 0;border-bottom:1px solid #E4E0DA">${esc(home)}</td></tr></table>`) : html };
}

export function makeHandler(d: MarketDeps) {
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" } });
  const rpc: MarketDeps["rpc"] = async (fn, args) => { try { return await d.rpc(fn, args); } catch (e: any) { return { data: null, error: { message: String(e?.message || e) } }; } };
  const closed = () => json({ ok: false, reason: "closed" }), fault = () => json({ ok: false, reason: "error" });
  const handle = async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok");
    if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
    let text = "";
    try { text = await req.text(); } catch (_) { return json({ error: "Bad request" }, 400); }
    if (text.length > MAX_BODY) return json({ error: "Too much" }, 413);
    let body: any = null; try { body = JSON.parse(text); } catch (_) { body = null; }
    if (!body || typeof body !== "object" || Array.isArray(body) || !["open", "call"].includes(String(body.action || ""))) return json({ error: "Bad request" }, 400);
    const code = typeof body.code === "string" ? body.code : "", net = reportNet(req);
    if (!MARKET_CODE_RE.test(code)) return closed();

    if (body.action === "open") {
      const { data, error } = await rpc("market_report_public_open", { p_code: code, p_net: net });
      if (error || !data) return fault();
      if (data.ok !== true) return json({ ok: false, reason: data.reason === "busy_network" ? "busy_network" : "closed" });
      return json({ ok: true, figures: data.figures, notes: data.notes || {}, contact: data.contact || {}, stamp: data.stamp });
    }

    // call
    const first = str(body.first_name, 80).trim(), last = str(body.last_name, 80).trim(), email = str(body.email, 254).trim(), mobile = str(body.mobile, 30).trim();
    if (!nameFull(first) || !nameFull(last)) return json({ ok: false, reason: "name" });
    if (!emailOk(email)) return json({ ok: false, reason: "email" });
    if (mobile.replace(/\D/g, "").length < 8) return json({ ok: false, reason: "mobile" });
    const ok = await rpc("market_report_public_ok", { p_code: code });
    if (ok.error) return fault();
    if (ok.data !== true) return closed();
    const wide = reportWide(req);
    const s = await rpc("report_public_signup", { p: { first_name: first, last_name: last, email, mobile, mainly: "selling", via: "online", tag: MARKET_TAG, wants: "", stamp: str(body.stamp, 80) },
      p_net: net, p_spam: str(body.website, 200) !== "", p_wide: wide || null });
    if (s.error) return json({ ok: false, reason: /mobile/i.test(s.error.message) ? "mobile" : /email/i.test(s.error.message) ? "email" : /name/i.test(s.error.message) ? "name" : "error" });
    if (!s.data) return fault();
    if (s.data.ok !== true) return json({ ok: false, reason: ["busy_network", "busy_site"].includes(s.data.reason) ? "busy_network" : "busy" });
    if (s.data.reason === "spam") return json({ ok: true });   // a robot is told it went
    if (typeof s.data.phone !== "string" || !s.data.phone) return fault();
    // their lead is made; the call is asked for with this phone's own code, tried once more if Tim has the lead open just then
    let m = await rpc("report_public_more", { p_token: s.data.phone, p_net: net, p: { call: "true" } });
    if (m.error || m.data?.ok !== true) m = await rpc("report_public_more", { p_token: s.data.phone, p_net: net, p: { call: "true" } });
    if (m.error || m.data?.ok !== true) return json({ ok: false, reason: "busy" });
    if (m.data.call_new === true) {
      const to = typeof m.data.tim_email === "string" ? m.data.tim_email : "";
      let err: string | null = to ? null : "No email on the profile";
      if (to) { const e = marketCallEmail(m.data.person, homeLine(body.home)); try { await d.mail("sales_report_call", { to, subject: e.subject, html: e.html }); } catch (x: any) { err = String(x?.message || x).slice(0, 300) || "Not sent"; } }
      await rpc("report_public_mailed", { p_id: m.data.id, p_kind: "call", p_error: err });
    }
    return json({ ok: true });
  };
  return async (req: Request): Promise<Response> => {
    let res: Response;
    try { res = await handle(req); } catch (_) { res = json({ ok: false, reason: "error" }, 500); }
    const h = d.cors(req); for (const k of Object.keys(h)) res.headers.set(k, h[k]);
    return res;
  };
}
