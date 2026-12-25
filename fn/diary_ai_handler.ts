// The Diary modes of the doc-prefill edge function (100; onboarding/DIARY-PLAN.md). fn/doc_prefill.ts is the deployed entry and checks the
// caller is Tim (is_agent) before either runs. Tested by onboarding/tests/diary-fn.test.js with fakes (no model, no database).
//   diary_questions: Haiku reads one entry and answers the few questions it leaves open. Nothing is saved: a question is kept only with
//                    Tim's answer, or his skip (agent_diary_answer).
//   diary_account:   Sonnet writes the entry up. Saved as a version that is not approved (diary_account_save); it counts only once Tim
//                    approves it. If he adds to the entry, or writes his own version, while it is being written, it is not kept.
// Both read the entry from the database only (diary_ai_inputs, the service role), never from what the page sends. Every call is logged in ai_calls.
import { DIARY_ACCOUNT_PURPOSE, DIARY_QUESTIONS_PURPOSE, type DiaryInputs, MODEL_DRAFT, MODEL_READ, buildDiaryAccountRequest, buildDiaryQuestionsRequest, noToolError, readDiaryAccount, readDiaryQuestions } from "./prefill_shared.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
type Row = { purpose: string; model: string; ok: boolean; error: string | null; input_tokens: number; output_tokens: number; files: number };
export type DiaryDeps = {
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: any; error: { message: string } | null }>;   // with the service role
  aiKey: () => string;
  callModel: (request: any, ms?: number) => Promise<{ ok: boolean; status: number; body: any }>;
  logAi: (row: Row, agent: string) => Promise<void>;
};
type Out = { status: number; body: Record<string, unknown> };
const soft = (reason: string, message: string): Out => ({ status: 200, body: { ok: false, reason, message } });

export async function diaryAi(d: DiaryDeps, body: any, agent: string): Promise<Out> {
  const id = String(body?.entry_id || ""), account = body?.mode === "diary_account";
  if (!UUID.test(id)) return { status: 400, body: { error: "Bad request" } };
  const got = await d.rpc("diary_ai_inputs", { p_id: id });
  if (got.error || !got.data) return { status: 404, body: { ok: false, error: "Entry not found" } };
  const inp = got.data as DiaryInputs;
  if (!inp.words.trim() && !(inp.answers || []).some((a) => a.answer.trim())) return soft("nothing", "There are no words on this entry yet.");
  if (!d.aiKey()) return soft("off", "The AI isn't switched on yet.");
  const request = account ? buildDiaryAccountRequest(inp) : buildDiaryQuestionsRequest(inp);
  let r: { ok: boolean; status: number; body: any };
  try { r = await d.callModel(request, account ? 100000 : 30000); } catch (e: any) { r = { ok: false, status: 0, body: { error: { message: String(e?.message || e) } } }; }
  const usage = r.body?.usage || {}, model = account ? MODEL_DRAFT : MODEL_READ;
  const base = { purpose: account ? DIARY_ACCOUNT_PURPOSE : DIARY_QUESTIONS_PURPOSE, model, input_tokens: usage.input_tokens || 0, output_tokens: usage.output_tokens || 0, files: 0 };
  const failed = async (error: string) => { await d.logAi({ ...base, ok: false, error: error.slice(0, 300) }, agent); return soft("failed", "The AI didn't answer this time. Your words are safe. Try again in a minute."); };
  if (!r.ok) return await failed(String(r.body?.error?.message || r.status));
  if (r.body?.stop_reason === "max_tokens") return await failed("cut off");   // half an account is never kept
  if (!account) {
    const q = readDiaryQuestions(r.body, inp);
    if (q.noTool) return await failed(noToolError(r.body));
    await d.logAi({ ...base, ok: true, error: null }, agent);
    return { status: 200, body: { ok: true, questions: q.questions } };
  }
  const a = readDiaryAccount(r.body, inp);
  if (a.tooLong) return await failed("too long");   // never cut to fit
  if (a.noTool || !a.body) return await failed(a.noTool ? noToolError(r.body) : "nothing usable");
  await d.logAi({ ...base, ok: true, error: null }, agent);
  const saved = await d.rpc("diary_account_save", { p_id: id, p_basis: inp.basis, p_version: inp.version, p_body: a.body, p_gaps: a.gaps, p_flags: a.flags, p_model: model });
  if (saved.error) return soft("changed", /changed while/.test(saved.error.message) ? "This entry changed while it was being written up. Open it again to see what is there now." : "The account couldn't be kept. Try again in a minute.");
  return { status: 200, body: { ok: true, account_id: saved.data } };
}
