// The "buyer_plan" mode of the doc-prefill edge function (fn/doc_prefill.ts is the deployed entry; it checks the caller is Tim with
// is_agent before this runs). Tested by onboarding/tests/buyer-development-fn.test.js with fakes (no model, database or storage). The
// model code is in buyer_plan_shared.ts. Every call is logged in ai_calls; it belongs to a property, not an appraisal, so appraisal_id
// is empty. Nothing is saved here: the drafts go back to the page, and are used only when Tim taps them.
import { BUYER_PLAN_PARTS, BUYER_PLAN_PURPOSE, buildBuyerPlanRequest, planInputs, type PlanRaw, readBuyerPlanResult } from "./buyer_plan_shared.ts";
import { MODEL_DRAFT, noToolError } from "./prefill_shared.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export type PlanDeps = {
  inputs: (pid: string, part: string, withPhotos: boolean) => Promise<PlanRaw | null>;   // read as Tim, with his own token
  aiKey: () => string;
  callModel: (request: any, ms?: number) => Promise<{ ok: boolean; status: number; body: any }>;
  logAi: (row: { purpose: string; model: string; ok: boolean; error: string | null; input_tokens: number; output_tokens: number; appraisal_id: string | null; files: number }, agent: string) => Promise<void>;
};
type Out = { status: number; body: Record<string, unknown> };
const no = (reason: string, message: string): Out => ({ status: 200, body: { ok: false, reason, message } });
export async function buyerPlan(d: PlanDeps, body: any, agent: string): Promise<Out> {
  const pid = String(body.property_id || ""), part = String(body.part || ""), usesOnly = part === "buyers" && body.uses_only === true;
  if (!UUID.test(pid) || !BUYER_PLAN_PARTS.includes(part)) return { status: 400, body: { error: "Bad request" } };
  let raw: PlanRaw | null = null; try { raw = await d.inputs(pid, part, part === "buyers"); } catch (_) { raw = null; }
  if (!raw || !raw.plan) return { status: 404, body: { ok: false, error: "This property couldn't be read. Try again in a minute." } };
  const inp = planInputs(part, raw, usesOnly);
  if (inp.empty) return no("nothing", part === "summary" || usesOnly ? "Choose at least one buyer first, so the draft has someone to speak to." : "There's nothing to draft from yet. Add some of their story, or do the first visit, then try again.");
  if (part === "buyers" && !usesOnly && !inp.room) return no("nothing", "You have five buyers already, the most this holds. Take one off to draft another.");
  if (!d.aiKey()) return no("off", "Drafting isn't switched on yet. Write it yourself for now.");
  let r: { ok: boolean; status: number; body: any };
  try { r = await d.callModel(buildBuyerPlanRequest(part, inp), 100000); } catch (e: any) { r = { ok: false, status: 0, body: { error: { message: String(e?.message || e) } } }; }
  const usage = r.body?.usage || {};
  const base = { purpose: BUYER_PLAN_PURPOSE[part], model: MODEL_DRAFT, input_tokens: usage.input_tokens || 0, output_tokens: usage.output_tokens || 0, appraisal_id: null, files: inp.photos.length };
  const soft = "The AI didn't give a usable draft this time. Try again, or write it yourself.";
  if (!r.ok) {
    const msg = String(r.body?.error?.message || r.status).slice(0, 300); await d.logAi({ ...base, ok: false, error: msg }, agent);
    return no("failed", r.status === 401 ? "The AI key isn't valid. Check the key in Supabase." : /credit|billing/i.test(msg) ? "The AI account is out of credit. Top it up in the Anthropic console." : soft);
  }
  let res: ReturnType<typeof readBuyerPlanResult> | null = null; try { res = readBuyerPlanResult(part, r.body, inp); } catch (_) { res = null; }
  if (!res || res.noTool || res.blank) { await d.logAi({ ...base, ok: false, error: res && !res.noTool ? "nothing usable in the answer" : noToolError(r.body) }, agent); return no("failed", soft); }
  await d.logAi({ ...base, ok: true, error: null }, agent);
  return { status: 200, body: { ok: true, part, result: res.result, usage: { input: usage.input_tokens || 0, output: usage.output_tokens || 0 } } };
}
