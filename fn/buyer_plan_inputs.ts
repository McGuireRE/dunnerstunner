// What the "buyer_plan" drafts read, gathered as Tim with his own token (Row Level Security applies). The service role is used only for
// two things that have no door of their own: opening the home's photos in the property-files bucket, after Tim's own token listed them,
// and the Sales library's reader. The client heart is left out of the query itself, and again by planInputs.
import { MAX_PHOTOS, MAX_SALES, type PlanRaw } from "./buyer_plan_shared.ts";

const TYPES: Record<string, string> = { "image/jpeg": "image/jpeg", "image/png": "image/png", "image/webp": "image/webp" };
const MAX_BYTES = 3 * 1024 * 1024;   // well inside what the model takes for one picture
function b64(bytes: Uint8Array) { let s = ""; for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000)); return btoa(s); }
// up to six photos: one from each room before a second from any, newest first
export function pickPhotos(docs: any[], max = MAX_PHOTOS): any[] {
  const L = (docs || []).filter((d) => d && d.path && !d.archived_at && d.bucket === "property-files" && TYPES[d.mime_type] && d.source !== "relab").sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)));
  const out: any[] = [], used: Record<string, number> = {}; for (const d of L) { const k = String(d.room || "").toLowerCase(); d._n = used[k] = (used[k] || 0) + 1; }
  L.sort((a, b) => a._n - b._n).forEach((d) => { if (out.length < max) out.push(d); }); return out;
}
export async function buyerPlanInputs(user: any, svc: any, pid: string, part: string, withPhotos: boolean): Promise<PlanRaw | null> {
  const got = await user.rpc("agent_buyers_get", { p_property: pid }); if (got.error || !got.data) return null;
  const list = async (q: any) => { try { const { data, error } = await q; return error ? [] : data || []; } catch (_) { return []; } };
  const [answers, questions, visits, rooms, people, apprs, prof, docs] = await Promise.all([
    list(user.from("qa_answers").select("question_key, value").eq("property_id", pid).neq("question_key", "client_heart")),
    list(user.from("qa_questions").select("key, text")),
    list(user.from("first_visits").select("notes").eq("property_id", pid)),
    list(user.from("property_rooms").select("base, tim_class, position, archived_at").eq("property_id", pid)),
    list(user.from("property_people").select("legal_name, pref_name").eq("property_id", pid)),
    list(user.from("appraisal_views").select("setup, created_at").eq("property_id", pid).order("created_at", { ascending: false }).limit(5)),
    user.rpc("agent_property_profile", { p_property: pid }).then((r: any) => r, () => ({ data: null })),
    withPhotos ? list(user.from("property_documents").select("id, path, bucket, kind, room, mime_type, size_bytes, source, archived_at, created_at").eq("property_id", pid).eq("kind", "Photo").order("created_at", { ascending: false }).limit(200)) : [],
  ]);
  const address = String(got.data.address || ""), named = String((apprs.find((a: any) => a.setup && a.setup.suburb) || { setup: {} }).setup.suburb || "").trim();
  // the suburb: as the home's appraisal has it, else the parts of its address after the street
  const parts = (named ? [named] : address.split(",").slice(1).map((x) => x.replace(/\d+/g, "").trim()).filter(Boolean)).slice(0, 4);
  let sales: any[] = [], suburb = named;
  if (part === "buyers" && parts.length) {
    const from = new Date(Date.now() - 548 * 864e5).toISOString().slice(0, 10);
    sales = await list(svc.rpc("sales_library_read", { p_audience: "export" }).select("suburb, price, sold_on, method, bedrooms, bathrooms, floor_m2, land_m2, days_to_sell").in("suburb", parts).eq("home", true).eq("counts", true).eq("left_out", false).gte("sold_on", from).order("sold_on", { ascending: false }).limit(MAX_SALES));
    if (!suburb && sales[0]) suburb = String(sales[0].suburb || "");
  }
  const photos: { room?: string | null; media: string; data: string }[] = [];
  for (const d of pickPhotos(docs)) {
    if (d.size_bytes > MAX_BYTES) continue;
    try { const { data, error } = await svc.storage.from("property-files").download(d.path); if (error || !data) continue; const bytes = new Uint8Array(await data.arrayBuffer()); if (bytes.length && bytes.length <= MAX_BYTES) photos.push({ room: d.room, media: TYPES[d.mime_type], data: b64(bytes) }); } catch (_) { /* one that won't open is left out */ }
  }
  return { address, people, plan: got.data, answers, questions, visitNotes: visits.map((v: any) => v.notes).filter(Boolean), facts: (prof.data && prof.data.facts) || [],
    rooms: rooms.map((r: any) => ({ base: r.base, tim_class: r.tim_class, position: r.position, archived: !!r.archived_at })), suburb, sales, photos };
}
