// The request handling for fn/property_lookup.ts, kept free of Deno and npm imports so tests run it with fakes.
//   GET  ?health=1      whether each upstream host answers (cached for a minute, so repeated anonymous calls can't hammer
//                       the councils); no property data, no database writes
//   POST, agent only:  { mode: "suggest", text }
//                       { mode: "lookup", address, magicKey?, candidate?, unit_ref?, finder?, property_id?, fresh? }
//                       { mode: "point", address, candidate?, finder?, expect? }   only where an address is, for the map on Leads:
//                       the same finders, nothing from the councils' records, nothing kept in council_lookups. The answer is kept by
//                       agent_map_point (migration 107), as Tim: found, to pick from (weak or double), or none. A finder that did not
//                       answer keeps nothing, so it is asked again another time.
//                       { mode: "tenure", address }   117: only how a comparable's land is owned (LINZ), for the appraisal's comparison.
//                       Nothing kept here: the page files a certain answer with agent_comp_tenure, as Tim. { ok, status: "found", tenure }, or
//                       { ok, status: "check", why } for Tim to say (why: address, unit, mixed, other, none), or ok false when nothing answered.
//                       { mode: "doors", address }    the house numbers on that street in the Dunedin City Council's rating records, for a door
//                       knock round a listing (LISTINGS-PLAN.md): { ok, status, doors: [{ n, to?, flats? }], cut? }. Numbers only, never an owner or a
//                       value, and nothing kept. ok false when the council didn't answer: the page then offers plain numbers, marked as a guess.
// A lookup reuses a stored one for the same address (and the same choice of address and unit) less than 30 days old, unless Tim
// asks to look again (fresh). However asked, the same address is fetched from the councils at most once a minute: a repeat within
// the minute gets the stored answer. Every fresh lookup is saved, so the page and agent_council_accept work from what was stored.
// finder ("orc" or "dcc", 15 Dec 2026): which address finder's list a candidate or unit choice came from; part of "the same choices".
// A lookup found the second way (finder "dcc", the regional council's address finder not answering) is reused only by the
// once-a-minute rule, never by the 30-day one, so a later look tries the regional council again.
import { doors, health, lookup, suggest, type FinderMemo, type Route } from "./property_lookup_core.ts";

export type Stored = { id: string; created_at: string; status: string; property_id: string | null; result: any };
export type HandlerDeps = {
  cors: Record<string, string>;
  agent: (authorization: string) => Promise<string | null>;          // the agent's email, or null when not an agent
  propertyExists: (id: string) => Promise<boolean>;
  recent: (askedNorm: string, sinceIso: string) => Promise<Stored[]>; // newest first
  save: (row: Record<string, unknown>) => Promise<{ id: string; created_at: string } | null>;
  fetch: (url: string, init?: any) => Promise<any>;
  routes?: Record<string, Route>;   // per host: another way in when a direct connection fails (maps.orc.govt.nz, by the database)
  putPoint?: (authorization: string, p: Record<string, unknown>) => Promise<{ data: any; error: any }>;   // agent_map_point, with the caller's own sign-in
  finderMemo?: FinderMemo;          // for tests: the regional address finder's memo (otherwise the instance's own)
  now?: () => number;
};

// The database route for maps.orc.govt.nz (migration 015): orc_http_start queues one GET with pg_net, which sends it once that call
// has committed; orc_http_result answers 'pending' until pg_net has the response. rpc: the service-role client's rpc.
export function makeDbRoute(rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: any; error: any }>, pollMs = 100) {
  return {
    name: "database",
    get: async (url: string, ms: number) => {
      const end = Date.now() + ms;
      const { data: id, error } = await rpc("orc_http_start", { p_url: url });
      if (error || id == null) return { status: 0, error: "network" };
      let wait = pollMs;
      while (Date.now() < end) {
        await new Promise((r) => setTimeout(r, Math.max(0, Math.min(wait, end - Date.now()))));
        const { data, error: e2 } = await rpc("orc_http_result", { p_id: id });
        if (e2 || !data) return { status: 0, error: "network" };
        if (!data.pending) return data as { status: number; json?: unknown; error?: string };
        wait = Math.min(wait + pollMs, 4 * pollMs);
      }
      return { status: 0, error: "timeout" };
    },
  };
}

export const REUSE_DAYS = 30;
export const REPEAT_MS = 60_000;
export const HEALTH_MS = 60_000;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const norm = (t: unknown) => String(t ?? "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
// statuses that mean the councils answered (a slow or unavailable answer is not held against a retry)
const ANSWERED = ["ok", "weak", "choose", "choose_unit", "not_found"];

// per instance: the health answer (one shared promise, so simultaneous calls make one check, at most once a minute), and which
// hosts are reached by their route for now, and until when the regional address finder is skipped (it failed a moment ago)
let healthCache: { at: number; body: Promise<any> } | null = null;
let routeMemo: Record<string, number> = {};
let finderMemo: FinderMemo = {};
export function resetHealthCache() { healthCache = null; routeMemo = {}; finderMemo = {}; }

export function makeHandler(d: HandlerDeps) {
  const now = () => (d.now ? d.now() : Date.now());
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...d.cors, "Content-Type": "application/json" } });
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: d.cors });
    try {
      const url = new URL(req.url);
      if (req.method === "GET" && url.searchParams.get("health") === "1") {
        if (!healthCache || now() - healthCache.at > HEALTH_MS) healthCache = { at: now(), body: health({ fetch: d.fetch, routes: d.routes, routeMemo }) };
        const c = healthCache;
        return json(Object.assign({}, await c.body, { checked_at: new Date(c.at).toISOString() }));
      }
      if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
      const who = await d.agent(req.headers.get("Authorization") || "");
      if (!who) return json({ error: "Not allowed" }, 403);

      const body: any = await req.json().catch(() => ({}));
      if (body.mode === "suggest") return json(await suggest(String(body.text || ""), { fetch: d.fetch, routes: d.routes, routeMemo }));
      if (body.mode === "doors") {
        const address = String(body.address || "").replace(/\s+/g, " ").trim();
        if (address.length < 3 || address.length > 300) return json({ error: "Add the address" }, 400);
        return json(await doors(address, { fetch: d.fetch, routes: d.routes, routeMemo }));
      }
      if (body.mode === "tenure") {
        const address = String(body.address || "").replace(/\s+/g, " ").trim();
        if (address.length < 3 || address.length > 300) return json({ error: "Add the address" }, 400);
        const r: any = await lookup({ address, tenureOnly: true }, { fetch: d.fetch, routes: d.routes, routeMemo, finderMemo: d.finderMemo || finderMemo });
        if (r.status === "ok") return json(r.tenure ? { ok: true, status: "found", tenure: r.tenure } : { ok: true, status: "check", why: r.why });
        return json(["weak", "choose", "not_found"].includes(r.status) ? { ok: true, status: "check", why: "address" } : { ok: false, status: r.status });
      }
      if (body.mode === "point" && d.putPoint) {
        const address = String(body.address || "").replace(/\s+/g, " ").trim();
        if (address.length < 3 || address.length > 300) return json({ error: "Add the address" }, 400);
        const pick = Number.isInteger(body.candidate) && body.candidate >= 0 && body.candidate < 10 && !!body.expect;
        const r: any = await lookup({ address, pointOnly: true, ...(pick ? { candidate: body.candidate, expect: String(body.expect).slice(0, 300), finder: body.finder === "dcc" ? "dcc" : "orc" } : {}) },
          { fetch: d.fetch, routes: d.routes, routeMemo, finderMemo: d.finderMemo || finderMemo });
        const f = r.finder || "orc", ok = r.status === "ok" && r.point?.wkid === 4326;
        if (!ok && !["weak", "choose", "not_found"].includes(r.status)) return json({ ok: false, status: r.status === "ok" ? "unavailable" : r.status });
        const kept = await d.putPoint(req.headers.get("Authorization") || "", ok
          ? { address, state: "found", from: "finder", lon: r.point.x, lat: r.point.y, matched: r.matched_address }
          : r.status === "not_found" ? { address, state: "none", from: "finder" }
          : { address, state: "check", from: "finder", options: (r.candidates || []).map((c: any) => ({ index: c.index, label: c.label || c.address, finder: f })) });
        if (kept.error || !kept.data) return json({ ok: false, status: "not_saved" });
        return json({ ok: true, status: ok ? "found" : r.status === "not_found" ? "none" : "check", point: kept.data });
      }
      if (body.mode !== "lookup") return json({ error: "Unknown request" }, 400);

      const address = String(body.address || "").replace(/\s+/g, " ").trim();
      if (address.length < 3 || address.length > 300) return json({ error: "Add the address" }, 400);
      const magicKey = body.magicKey ? String(body.magicKey).slice(0, 400) : undefined;
      const candidate = Number.isInteger(body.candidate) && body.candidate >= 0 && body.candidate < 10 ? body.candidate : undefined;
      const unitRef = body.unit_ref ? String(body.unit_ref).slice(0, 40) : undefined;
      const finder: "orc" | "dcc" | undefined = body.finder === "orc" || body.finder === "dcc" ? body.finder : undefined;
      const pid = body.property_id ? String(body.property_id) : null;
      if (pid && !UUID.test(pid)) return json({ error: "Bad property" }, 400);
      if (pid && !(await d.propertyExists(pid))) return json({ error: "Property not found" }, 404);

      // reuse: the same address and the same choices, not tied to another property
      const n = norm(address);
      // with a choice (a candidate or a unit), the same finder's list too ("orc" when not named)
      const same = (s: Stored) => (s.result?.unit_ref || null) === (unitRef || null) && (s.result?.candidate ?? null) === (candidate ?? null) && (!s.property_id || !pid || s.property_id === pid)
        && (candidate == null && !unitRef ? true : (s.result?.finder || "orc") === (finder || "orc"));
      const rows = (await d.recent(n, new Date(now() - REUSE_DAYS * 864e5).toISOString())).filter(same);
      const repeat = rows.find((s) => ANSWERED.includes(s.status) && now() - Date.parse(s.created_at) < REPEAT_MS);
      if (repeat) return json({ ok: true, saved: true, reused: true, limited: !!body.fresh, lookup_id: repeat.id, created_at: repeat.created_at, result: repeat.result });
      if (!body.fresh) { const ok = rows.find((s) => s.status === "ok" && s.result?.finder !== "dcc"); if (ok) return json({ ok: true, saved: true, reused: true, lookup_id: ok.id, created_at: ok.created_at, result: ok.result }); }

      const result: any = await lookup({ address, magicKey, candidate, unitRef, finder }, { fetch: d.fetch, routes: d.routes, routeMemo, finderMemo: d.finderMemo || finderMemo });
      const saved = await d.save({ property_id: pid, asked: address, matched_address: result.matched_address || null, council: result.council || null, status: result.status, result, created_by: who });
      if (!saved) return json({ ok: true, saved: false, error: "Not saved", result });
      return json({ ok: true, saved: true, lookup_id: saved.id, created_at: saved.created_at, result });
    } catch (e: any) {
      return json({ error: String(e?.message || e) }, 500);
    }
  };
}
