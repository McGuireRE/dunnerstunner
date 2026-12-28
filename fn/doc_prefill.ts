// Reads the documents Tim drops in (title, LIM, property summary, CRM export, etc.) and suggests
// values for the agency agreement. Suggestions only: Tim reviews and ticks each one before it's used.
// Agent only. Needs the ANTHROPIC_API_KEY secret, which Tim adds himself in Supabase.
import { admin, cors, json } from "./shared.ts";
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import { unzipSync, strFromU8 } from "npm:fflate@0.8.2";
import * as XLSX from "npm:xlsx@0.18.5";

import { FIELD_KEYS, MAX_TOTAL, MODEL, NO_TOOL_ERROR, NO_TOOL_MESSAGE, SYSTEM, TOOL, TRANSLATE_KINDS, answerByTool, buildTranslateRequest, callAnthropic, logAiCall, readTranslateResult, toolUseOf } from "./prefill_shared.ts";
import { type AiDeps, buyerCheck, draftPart, prioritiesPrefill, readReport } from "./appraisal_ai_handler.ts";
import { diaryAi } from "./diary_ai_handler.ts";
import { buyerPlan } from "./buyer_plan_handler.ts";
import { planForAd } from "./buyer_plan_shared.ts";
import { buyerPlanInputs } from "./buyer_plan_inputs.ts";

function b64(bytes: Uint8Array) { let s = ""; for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000)); return btoa(s); }
export function docxText(bytes: Uint8Array) {
  const files = unzipSync(bytes, { filter: (f) => f.name === "word/document.xml" });
  const xml = strFromU8(files["word/document.xml"] || new Uint8Array());
  return xml.replace(/<\/w:p>/g, "\n").replace(/<w:tab\/>/g, "\t").replace(/<[^>]+>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/\n{3,}/g, "\n\n").trim();
}
export function sheetText(bytes: Uint8Array) {
  const wb = XLSX.read(bytes, { type: "array" });
  return wb.SheetNames.map((n) => `Sheet: ${n}\n${XLSX.utils.sheet_to_csv(wb.Sheets[n])}`).join("\n\n").slice(0, 400000);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const userClient = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: req.headers.get("Authorization") || "" } } });
    if (!(await userClient.rpc("is_agent")).data) return json({ error: "Not allowed" }, 403);
    const key = (Deno.env.get("ANTHROPIC_API_KEY") || "").trim();
    const body = await req.json();

    // 109 (diary_ai_handler.ts): the Diary's guiding questions and tidied account. The entry is read by the database, never from the request.
    if (body.mode === "diary_questions" || body.mode === "diary_account") {
      const { data: who } = await userClient.auth.getUser(); const dbD = admin();
      const out = await diaryAi({
        rpc: async (fn, args) => { const { data, error } = await dbD.rpc(fn, args); return { data, error: error ? { message: error.message } : null }; },
        aiKey: () => key, callModel: (request, ms) => callAnthropic(key, request, ms), logAi: (row, by) => logAiCall(dbD, row, by),
      }, body, String(who?.user?.email || "agent"));
      return json(out.body, out.status);
    }

    if (!key) return json({ error: "not_set_up", message: "Document reading isn't switched on yet." }, 503);

    // LW3 phase C2 (appraisal_ai_handler.ts): reading a comparables or market report, and who a sale appealed to in suburbs Tim checks
    // case by case. Same agent-only check above, same key, every call logged in ai_calls with the appraisal's id.
    // 050: "priorities_prefill": suggested answers for Your priorities (the inputs come from the database, the service role)
    if (body.mode === "appraisal_report" || body.mode === "buyer_check" || body.mode === "appraisal_draft" || body.mode === "priorities_prefill") {
      const { data: who } = await userClient.auth.getUser();
      const agent = String(who?.user?.email || "agent");
      const dbA = admin();
      const deps: AiDeps = {
        rpc: async (fn, args) => { const { data, error } = await dbA.rpc(fn, args); return { data, error: error ? { message: error.message } : null }; },
        download: async (path) => { const { data, error } = await dbA.storage.from("property-files").download(path); return error || !data ? null : new Uint8Array(await data.arrayBuffer()); },
        buyerInputs: async (aid) => {
          const { data: a } = await dbA.from("appraisal_views").select("id, property_id, status, setup, fields").eq("id", aid).maybeSingle();
          if (!a) return null;
          const { data: comps } = await dbA.from("appraisal_comps").select("id, shown, status, address, suburb, price, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, days_to_sell, method, agency, ad_text").eq("appraisal_id", aid).order("position");
          const { data: groups } = await dbA.from("suburb_groups").select("suburbs, mode");
          // the subject's facts from its profile (the first visit's facts are on it), read as Tim with his own token
          const prof = a.property_id ? await userClient.rpc("agent_property_profile", { p_property: a.property_id }) : { data: null };
          return { appraisal: a, comps: comps || [], groups: groups || [], facts: ((prof.data && prof.data.facts) || []).map((f: any) => ({ key: f.key, value: f.value })) };
        },
        // LW3 phase B (036): what is on file for drafting, read as Tim with his own token (Row Level Security applies). The client
        // heart is left out of the query, and draftInputs leaves it out again.
        draftInputs: async (aid) => {
          const { data: a } = await dbA.from("appraisal_views").select("id, property_id, status, setup").eq("id", aid).maybeSingle();
          if (!a) return null;
          // 038: the comparables, for drafting how one compares (their address and agency are read only to scrub them out of the advertisement)
          // 066: with where Tim set their home (compare_step), the reason chips he tapped, and a home for sale's typed days on the market
          const { data: comps } = await dbA.from("appraisal_comps").select("id, status, suburb, price, sold_on, listed_on, method, days_to_sell, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, ring, sold_by_tim, ad_text, address, agency, compare_step, compare_lifted, compare_held, days_on_market, tenure").eq("appraisal_id", aid);
          if (!a.property_id) return { appraisal: a, answers: [], questions: [], visitNotes: [], facts: [], rooms: [], comps: comps || [] };
          const { data: answers } = await userClient.from("qa_answers").select("question_key, value, by_vendor, source").eq("property_id", a.property_id).neq("question_key", "client_heart");
          const { data: questions } = await userClient.from("qa_questions").select("key, text");
          const { data: visits } = await userClient.from("first_visits").select("notes").eq("property_id", a.property_id);
          const { data: rooms } = await userClient.from("property_rooms").select("base, tim_class, position, archived_at").eq("property_id", a.property_id);
          const prof = await userClient.rpc("agent_property_profile", { p_property: a.property_id });
          // buyer development: the chosen buyers and headline angle for the advertisement, when the home has a plan (none, or not read: as before)
          let plan: Record<string, unknown> | null = null;
          if (body.part === "ad") try { const bd = await userClient.rpc("agent_buyers_get", { p_property: a.property_id }); if (!bd.error && bd.data) { const { data: ppl } = await userClient.from("property_people").select("legal_name, pref_name").eq("property_id", a.property_id); plan = planForAd(bd.data, { address: bd.data.address, people: ppl || [] }); } } catch (_) { plan = null; }
          return { appraisal: a, plan, answers: answers || [], questions: questions || [], visitNotes: (visits || []).map((v: any) => v.notes).filter(Boolean),
            facts: (prof.data && prof.data.facts) || [], rooms: (rooms || []).map((r: any) => ({ base: r.base, tim_class: r.tim_class, position: r.position, archived: !!r.archived_at })), comps: comps || [] };
        },
        aiKey: () => key,
        callModel: (request, ms) => callAnthropic(key, request, ms),
        logAi: (row, who_) => logAiCall(dbA, row, who_),
      };
      const out = body.mode === "appraisal_report" ? await readReport(deps, body, agent) : body.mode === "appraisal_draft" ? await draftPart(deps, body, agent) : body.mode === "priorities_prefill" ? await prioritiesPrefill(deps, body, agent) : await buyerCheck(deps, body, agent);
      return json(out.body, out.status);
    }

    // Buyer development (buyer_plan_handler.ts): its two drafts, for one property. Same agent-only check, same key, every call logged.
    if (body.mode === "buyer_plan") {
      const { data: who } = await userClient.auth.getUser();
      const dbB = admin();
      const out = await buyerPlan({ inputs: (pid, part, withPhotos) => buyerPlanInputs(userClient, dbB, pid, part, withPhotos), aiKey: () => key, callModel: (request, ms) => callAnthropic(key, request, ms), logAi: (row, who_) => logAiCall(dbB, row, who_) }, body, String(who?.user?.email || "agent"));
      return json(out.body, out.status);
    }

    // Translation mode (phase 4): same agent-only check, same key, same ai_calls log. The strings are data.
    if (body.mode === "translate") {
      const kind = String(body.kind || ""), lang = String(body.lang || "");
      const sources: string[] = Array.isArray(body.sources) ? body.sources : [];
      let request;
      try { request = buildTranslateRequest(kind, lang, sources); } catch (e: any) { return json({ error: String(e?.message || e) }, 400); }
      const purpose = TRANSLATE_KINDS[kind].purpose;
      const r = await fetch("https://api.anthropic.com/v1/messages", { method: "POST", headers: { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" }, body: JSON.stringify(request) });
      const out = await r.json();
      const dbT = admin();
      if (!r.ok) {
        const msg = String(out?.error?.message || r.status);
        await dbT.from("ai_calls").insert({ purpose, model: request.model, ok: false, error: msg, files: 0, agent: "agent" });
        return json({ error: r.status === 401 ? "The AI key isn't valid. Check the key in Supabase." : /credit|billing/i.test(msg) ? "The AI account is out of credit. Top it up in the Anthropic console." : msg }, 502);
      }
      const usage = out.usage || {};
      const cutOff = out.stop_reason === "max_tokens";   // the reply ran out of room part way
      const noTool = !cutOff && !toolUseOf(out);           // a reply in text only: nothing to use, logged as not ok
      await dbT.from("ai_calls").insert({ purpose, model: request.model, ok: !noTool, error: noTool ? NO_TOOL_ERROR : cutOff ? "max_tokens" : null, input_tokens: usage.input_tokens || 0, output_tokens: usage.output_tokens || 0, files: 0, agent: "agent" });
      if (noTool) return json({ ok: false, reason: "no_tool", message: NO_TOOL_MESSAGE });
      const res = readTranslateResult(sources, out);
      if (cutOff) res.rejected = res.rejected.map((x) => (x.reason === "missing" ? { source: x.source, reason: "cut off" } : x));
      return json({ ok: true, model: request.model, cut_off: cutOff, translations: res.ok, rejected: res.rejected, usage: { input: usage.input_tokens, output: usage.output_tokens } });
    }

    const files: { path: string; name: string }[] = (body.files || []).slice(0, 12);
    if (!files.length) return json({ error: "No documents" }, 400);
    if (files.some((f) => !/^imports\/[0-9a-f-]{36}\/[^/]+$/.test(f.path))) return json({ error: "Bad file" }, 400);

    const db = admin();
    const content: any[] = [];
    const skipped: string[] = [];
    let total = 0;
    for (const f of files) {
      const { data, error } = await db.storage.from("private").download(f.path);
      if (error || !data) { skipped.push(`${f.name} (couldn't open)`); continue; }
      const bytes = new Uint8Array(await data.arrayBuffer());
      total += bytes.length; if (total > MAX_TOTAL) { skipped.push(`${f.name} (too large all together)`); continue; }
      const ext = (f.name.split(".").pop() || "").toLowerCase();
      content.push({ type: "text", text: `File: ${f.name}` });
      if (ext === "pdf") content.push({ type: "document", source: { type: "base64", media_type: "application/pdf", data: b64(bytes) } });
      else if (["jpg", "jpeg", "png", "webp", "gif"].includes(ext)) content.push({ type: "image", source: { type: "base64", media_type: ext === "jpg" ? "image/jpeg" : `image/${ext}`, data: b64(bytes) } });
      else if (ext === "docx") content.push({ type: "text", text: docxText(bytes).slice(0, 400000) });
      else if (["xlsx", "xls", "ods"].includes(ext)) content.push({ type: "text", text: sheetText(bytes) });
      else if (["csv", "txt", "vcf", "tsv"].includes(ext)) content.push({ type: "text", text: new TextDecoder().decode(bytes).slice(0, 400000) });
      else { content.pop(); skipped.push(`${f.name} (this type of file can't be read: use PDF, Word .docx, Excel, CSV or a photo)`); }
    }
    if (!content.length) return json({ error: "None of the documents could be read.", skipped }, 400);
    content.push({ type: "text", text: `Current form values, for comparison (may be blank): ${JSON.stringify(body.current || {}).slice(0, 4000)}\n\nRecord what these documents say for the agency agreement.` });

    const r = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify(answerByTool({ model: MODEL, max_tokens: 4000, system: SYSTEM, tools: [TOOL], messages: [{ role: "user", content }] }, TOOL.name)),
    });
    const out = await r.json();
    if (!r.ok) {
      const msg = String(out?.error?.message || r.status);
      const friendly = r.status === 401 ? "The AI key isn't valid. Check the key in Supabase." : /credit|billing/i.test(msg) ? "The AI account is out of credit. Top it up in the Anthropic console." : msg;
      await db.from("ai_calls").insert({ purpose: "agreement prefill", model: MODEL, ok: false, error: msg, files: files.length, agent: "agent" });
      return json({ error: friendly }, 502);
    }
    const use = toolUseOf(out);
    const usage = out.usage || {};
    await db.from("ai_calls").insert({ purpose: "agreement prefill", model: MODEL, ok: !!use, error: use ? null : NO_TOOL_ERROR, input_tokens: usage.input_tokens || 0, output_tokens: usage.output_tokens || 0, files: files.length, agreement_id: body.agreement_id || null, agent: "agent" });
    if (!use) return json({ error: NO_TOOL_MESSAGE + " Your files are saved, so you can read them again.", skipped }, 502);   // a reply in text only
    const res = use.input || { documents: [], people: [], fields: [], flags: [] };
    res.fields = (res.fields || []).filter((f: any) => FIELD_KEYS.includes(f.key) && String(f.value ?? "").trim());
    return json({ ok: true, result: res, skipped, usage: { input: usage.input_tokens, output: usage.output_tokens } });
  } catch (e: any) {
    return json({ error: String(e?.message || e) }, 500);
  }
});
