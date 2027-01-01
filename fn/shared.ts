import nodemailer from "npm:nodemailer@6.9.16";
import { Buffer } from "node:buffer";
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
// the fee, worked out and worded in one place: the same file the pages use (119)
import "../onboarding/src/fee-core.js";
import "../onboarding/src/cool-core.js";
import "../onboarding/src/evid-core.js";

export const APP_URL = "https://packages.dunnerstunner.co.nz/onboarding/";
export const TIM_EMAIL = "hello@timmcguire.co.nz";
export const FROM = '"McGuire Real Estate" <hello@timmcguire.co.nz>';

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};
// for functions only the onboarding pages and Tim's portal call (offer-public, offer-sign): browsers on any other site are refused.
// The portal (portal.dunnerstunner.co.nz, PORTAL-PLAN.md P1) runs the same app for Tim, so his send, lock and agree come from there.
export const APP_ORIGIN = "https://packages.dunnerstunner.co.nz";
export const corsApp = Object.assign({}, cors, { "Access-Control-Allow-Origin": APP_ORIGIN, "Vary": "Origin" });
export { APP_ORIGINS, corsFor } from "./cors_app.ts";
export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

export const admin = () => createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

export const esc = (s: unknown) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));
const num = (s: unknown) => parseFloat(String(s ?? "").replace(/[^0-9.]/g, "")) || 0;
export const money = (n: number) => "$" + Number(n || 0).toLocaleString("en-NZ", { minimumFractionDigits: n % 1 ? 2 : 0, maximumFractionDigits: 2 });
export const fmtDT = (d: string) => new Date(d).toLocaleString("en-NZ", { weekday: "short", day: "numeric", month: "long", year: "numeric", hour: "numeric", minute: "2-digit", timeZone: "Pacific/Auckland" });

export function wrap(inner: string) {
  return `<div style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.55;color:#2B2A28;max-width:600px">
${inner}
<p style="margin-top:28px">Tim McGuire<br>McGuire Real Estate Ltd · Licensed REAA 2008<br>027 562 7207 · tim@mcguire.co.nz</p></div>`;
}

// the appraisal's permanent version link on an agreement (config.apprUrl, the clause 23.1 field, when it is one of ours: Tim 28 November
// 2026, "Just the permalink", "Make them one"). On the front page only when it is our permanent link (the form the database checks for
// the agreement's own property, 037 agreements_appr_link); other typed text prints in clause 23.1 only, as before.
export const APPR_LINK_RE = /^https:\/\/packages\.dunnerstunner\.co\.nz\/onboarding\/\?appraisal=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}&v=[1-9][0-9]{0,3}$/;
export const apprLinkOf = (c: any) => (c && c.appr !== "pending" && typeof c.apprUrl === "string" && APPR_LINK_RE.test(c.apprUrl)) ? c.apprUrl : "";

export function frontPageTable(ag: any, people: any[]) {
  const c = ag.config || {}, a = ag.answers || {};
  const [pk, amt] = String(c.pkg || "Later|0").split("|");
  const pkAmt = pk === "Custom" ? num(c.custom) : +amt;
  const later = pk === "Later" || a.mkt === "later";
  const lim = c.limOn === false ? 0 : (c.lim === undefined || c.lim === "" ? 425 : num(c.lim));
  const adm = c.adminOn === false ? 0 : (c.admin === undefined || c.admin === "" ? 575 : num(c.admin));
  const costs = [lim ? `LIM ${money(lim)}` : "", adm ? `administration fee ${money(adm)}` : "", `marketing ${later ? "to be agreed" : money(pkAmt)}`].filter(Boolean).join(", ");
  const rows: [string, string][] = [
    ["Client(s)", people.filter((p) => p.legal_name).map((p) => esc(p.legal_name)).join(" and ") + (a.capacity && a.capacity !== "Owners" && a.entity ? `, as ${esc(a.capacity.toLowerCase())} for ${esc(a.entity)}` : "")],
    ["Property", esc(ag.address)],
    ["Commission", esc((globalThis as any).FEE.words(c))],
    ...((globalThis as any).FEE.least(c) ? [["Minimum fee", esc((globalThis as any).FEE.least(c))] as [string, string]] : []),
    ["Costs (incl GST)", esc(costs)],
    ["Appraisal", c.appr === "pending" ? "Not yet given. The agreement takes effect on receipt of a written appraisal, and the client may cancel within 2 working days of receiving it, at no cost." : `Given. Asking price or median appraised value ${money(num(c.ask))}`
      + (apprLinkOf(c) ? `<br>Written appraisal: ${(globalThis as any).EVID.words(c) ? esc((globalThis as any).EVID.words(c).replace("Version", "version")) + "<br>" : ""}<a href="${esc(apprLinkOf(c))}" style="color:#2B2A28;word-break:break-all">${esc(apprLinkOf(c))}</a>` : "")],
    ...((globalThis as any).COOL.uninvited(c) ? [["Right to cancel", esc((globalThis as any).COOL.RIGHT)] as [string, string]] : []),
  ];
  return `<table style="border-collapse:collapse;width:100%">${rows.map(([k, v]) => `<tr><td style="padding:8px 10px 8px 0;border-bottom:1px solid #E4E0DA;color:#6E6A65;vertical-align:top;white-space:nowrap">${k}</td><td style="padding:8px 0;border-bottom:1px solid #E4E0DA">${v}</td></tr>`).join("")}</table>`;
}

let transport: any = null;
export async function sendMail(db: any, agreementId: string | null, kind: string, msg: { to: string | string[]; cc?: string | string[]; bcc?: string | string[]; subject: string; html: string; replyTo?: string; attachments?: { filename: string; content: Uint8Array; contentType?: string }[] }) {
  const pass = (Deno.env.get("SMTP_PASS") || "").replace(/[\s"']/g, "");
  const recipients = [msg.to, msg.cc, msg.bcc].flat().filter(Boolean).join(", ");
  if (!pass) {
    await db.from("email_log").insert({ agreement_id: agreementId, kind, recipients, subject: msg.subject, ok: false, error: "SMTP_PASS secret not set" });
    throw new Error("Email is not set up yet (SMTP_PASS secret missing)");
  }
  transport = nodemailer.createTransport({ host: "smtp.gmail.com", port: 465, secure: true, auth: { user: TIM_EMAIL, pass } });
  try {
    await transport.sendMail({ from: FROM, replyTo: msg.replyTo || "tim@mcguire.co.nz", to: msg.to, cc: msg.cc, bcc: msg.bcc, subject: msg.subject, html: msg.html, attachments: msg.attachments?.map((x) => ({ ...x, content: Buffer.from(x.content) })) });
    await db.from("email_log").insert({ agreement_id: agreementId, kind, recipients, subject: msg.subject, ok: true });
  } catch (e: any) {
    await db.from("email_log").insert({ agreement_id: agreementId, kind, recipients, subject: msg.subject, ok: false, error: String(e?.message || e) });
    throw e;
  }
}
