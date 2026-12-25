// lawyer-view: the source, kept here from 25 December 2026 (before that it lived only in the deployed function). Deployed with the gateway's
// JWT verification OFF, as it always was: the link's own token is the check.
import { admin, APP_URL, cors, esc, fmtDT, json, sendMail, TIM_EMAIL, wrap } from "https://raw.githubusercontent.com/McGuireRE/dunnerstunner/16307f754d2b5e1017614ffb90ebb8b579879556/fn/shared.ts";
import { lawyerConfig } from "./lawyer_config.ts";

// Public, token-based read-only view for a vendor's lawyer. Access is controlled by the unguessable token.
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const token = new URL(req.url).searchParams.get("token") || "";
    if (!/^[0-9a-f]{48}$/.test(token)) return json({ error: "This link isn't valid." }, 404);
    const db = admin();
    const { data: l } = await db.from("lawyer_links").select("*").eq("token", token).maybeSingle();
    if (!l) return json({ error: "This link isn't valid." }, 404);
    if (new Date(l.expires_at) < new Date()) return json({ error: "This link has expired. Please ask Tim McGuire for a new one." }, 410);

    const { data: ag }: any = await db.from("agreements").select("id,ref,address,status,agreement_version,config,answers,legal,signed_at,countersigned_at").eq("id", l.agreement_id).single();
    const { data: people } = await db.from("agreement_people").select("legal_name,pref_name,signed_at").eq("agreement_id", l.agreement_id).order("position");

    const now = new Date().toISOString();
    const first = !l.first_opened_at;
    await db.from("lawyer_links").update({ first_opened_at: l.first_opened_at || now, last_opened_at: now, open_count: (l.open_count || 0) + 1 }).eq("id", l.id);
    if (first) {
      await db.from("agreement_events").insert({ agreement_id: l.agreement_id, actor: l.email, kind: "lawyer_opened", detail: { lawyer: l.lawyer_name } });
      try {
        await sendMail(db, l.agreement_id, "lawyer_opened", {
          to: TIM_EMAIL,
          subject: `${l.lawyer_name} opened the agreement for ${ag.address}`,
          html: wrap(`<p>${esc(l.lawyer_name)}${l.firm ? " at " + esc(l.firm) : ""} opened the agency agreement for <strong>${esc(ag.address)}</strong> at ${esc(fmtDT(now))}${l.sent_by ? " (sent by " + esc(l.sent_by) + ")" : ""}.</p><p><a href="${APP_URL}">Open your dashboard</a></p>`),
        });
      } catch (_) { /* alert is best-effort; open is still recorded */ }
    }
    return json({ agreement: { ...ag, config: lawyerConfig(ag.config) }, people, lawyer: { name: l.lawyer_name, firm: l.firm } });
  } catch (e: any) {
    return json({ error: String(e?.message || e) }, 500);
  }
});
