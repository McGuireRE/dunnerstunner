// Public council records for one property (Tim, 18 November 2026). Pure: no Deno, no database, no imports. Every upstream call
// goes through the fetch function passed in, so tests run it with recorded answers. Only the keyless public services verified
// in the council research are used, by exact host, over https, with no redirects, a size cap enforced while reading, a timeout on
// every call and one deadline for the whole lookup. Values are suggestions: each carries its source, the source's own date where it
// gives one, and when it was fetched. Rating valuations are labelled as the council's, never as a market value; rates have their
// own note. Hazards and zones say "Not a substitute for a LIM."
// Flats, units and cross-leases: when more than one rating unit sits at the point, one is used only when the typed unit matches a
// council record for certain; otherwise the lookup stops and lists the units (each with its own address and valuation reference)
// for Tim to choose. Never silently the first.
// Erasable TypeScript only (types, no enums), so Node can import this file directly for the unit test.

export type FetchFn = (url: string, init?: any) => Promise<any>;
// A route is another way to reach one host when a direct connection from here fails (maps.orc.govt.nz resets the edge runtime's
// connections; the database can reach it). It answers with the status and the parsed JSON object, or an error.
export type RouteResult = { status: number; json?: any; error?: string };
export type Route = { name: string; get: (url: string, ms: number) => Promise<RouteResult> };   // ms: the time it has
// routes: per host. routeMemo: per host, until when to use the route without trying directly first (kept by the caller, so it lasts
// for the life of an edge function instance); after that, one direct try again, so it heals itself if the host is fixed.
// finderMemo: kept by the caller like routeMemo. After the regional council's address finder fails, lookups skip it until orcUntil
// (FINDER_MEMO_MS) and go straight to the second way; then one real try again.
export type FinderMemo = { orcUntil?: number; orcError?: string };
export type Deps = { fetch: FetchFn; now?: () => Date; timeoutMs?: number; deadlineMs?: number; routes?: Record<string, Route>; routeMemo?: Record<string, number>; routeMemoMs?: number; finderMemo?: FinderMemo; finderMemoMs?: number };
export const ROUTE_MEMO_MS = 10 * 60_000;
export const FINDER_MEMO_MS = 5 * 60_000;
export type Value = {
  key: string; group: string; label: string; value: string | number; display: string; kind: string;
  field: string | null; source: string; source_name: string; source_url: string; as_of: string | null; as_of_label: string | null;
  fetched_at: string; note: string; also: { display: string; source_name: string; as_of_label: string | null }[];
};
export type Source = { id: string; name: string; url: string; status: string; http?: number; ms?: number; note?: string };
// finder: which address finder's list a candidate index belongs to ("orc" when not given); see lookup()
// pointOnly (the map on Leads, 25 Dec 2026): step 1 only, the address and its point, and none of the council records after it. There the
// list Tim picks from may hold weak matches too, so expect (the words he picked) is checked against the match before it is used.
export type LookupInput = { address: string; magicKey?: string; candidate?: number; unitRef?: string; finder?: "orc" | "dcc"; pointOnly?: boolean; expect?: string; tenureOnly?: boolean };

export const ORC = "https://maps.orc.govt.nz/arcgis/rest/services";
export const ORC_HZ = "https://services6.arcgis.com/ALxeDxaeNjQo1Mf0/arcgis/rest/services";
export const LINZ = "https://services.arcgis.com/xdsHIIxuCWByZiCB/ArcGIS/rest/services";
export const DCC = "https://apps.dunedin.govt.nz/arcgis/rest/services/Public";
export const QLDC = "https://services1.arcgis.com/9YyqaQtDdDR8tupG/arcgis/rest/services";
export const WDC = "https://services6.arcgis.com/18uRagbQ26OU6noY/arcgis/rest/services";
export const CDC = "https://gis.cluthadc.govt.nz/arcgis/rest/services";
export const HOSTS = ["maps.orc.govt.nz", "services6.arcgis.com", "services.arcgis.com", "apps.dunedin.govt.nz", "services1.arcgis.com", "gis.cluthadc.govt.nz"];
export const MIN_SCORE = 95;
export const LIM_NOTE = "Not a substitute for a LIM.";
export const LINZ_CREDIT = "Contains data sourced from the LINZ Data Service licensed for reuse under CC BY 4.0.";
export const MAX_BYTES = 2_000_000;
export const CALL_TIMEOUT_MS = 4000;      // one upstream call
export const DEADLINE_MS = 12000;         // the whole lookup; the page waits a little longer than this (CR_WAIT in app.js)
const UA = "Mozilla/5.0 (compatible; agency-property-lookup/1.0)";

export const COUNCILS: Record<string, { name: string; search?: string }> = {
  DCC: { name: "Dunedin City Council" },
  QLDC: { name: "Queenstown Lakes District Council" },
  WDC: { name: "Waitaki District Council", search: "https://propertyratessearch.waitaki.govt.nz/" },
  CDC: { name: "Clutha District Council" },
  CODC: { name: "Central Otago District Council", search: "https://www.codc.govt.nz/do-it-online/rating-and-property-search" },
};
export function councilId(name: unknown): string | null {
  const s = String(name ?? "").toLowerCase();
  if (/dunedin/.test(s)) return "DCC";
  if (/queenstown/.test(s)) return "QLDC";
  if (/waitaki/.test(s)) return "WDC";
  if (/clutha/.test(s)) return "CDC";
  if (/central otago/.test(s)) return "CODC";
  return null;
}

// ── switched on, and switched off until confirmed ──
// ORC hazard maps checked at a real address in the research: liquefaction (layers 65 and 66) and the tsunami evacuation zones
// (layers named as zones, read from the service's own list).
export const ORC_HAZARDS_ON: { svc: string; label: string; layers: number[] | null; nameRe?: RegExp }[] = [
  { svc: "Liquefaction_and_ground_class_Otago", label: "Liquefaction and ground class", layers: [65, 66] },
  { svc: "TsunamiEvacuationZones", label: "Tsunami evacuation zone", layers: null, nameRe: /zone|evacuat/i },
];
// OFF until each is checked at a real address (which layer, which fields): their first layer may be a study area, not a hazard.
// To switch one on, move it to ORC_HAZARDS_ON with its confirmed layer ids, and add a recorded answer to the tests.
export const ORC_HAZARDS_OFF: { svc: string; label: string }[] = [
  { svc: "FloodHazard_Otago_2024", label: "flood hazard" },
  { svc: "HAIL", label: "contaminated land (HAIL)" },
  { svc: "Landslides_OtagoRegion2020", label: "landslides" },
  { svc: "Coastal_erosion", label: "coastal erosion" },
  { svc: "Alluvial_Fans_Otago", label: "alluvial fans" },
];
// OFF: the Waitaki zone layer (WDC_ODP_Zone_WFL1/FeatureServer/7) was queried in the research, but its service address (the
// ArcGIS organisation it sits in) was not recorded. Switch on once the address is confirmed.
export const WDC_ZONE_ON = false;

// ── small helpers ──
export const digits = (s: unknown) => String(s ?? "").replace(/\D/g, "");
export const refKey = (s: unknown) => String(s ?? "").toUpperCase().replace(/[^0-9A-Z]/g, "");   // "26280/29000A" = "26280-29000 A"
const str = (v: unknown) => (typeof v === "string" ? v.trim() : v == null ? "" : String(v)).replace(/\s+/g, " ");
const num = (v: unknown) => { if (v == null || v === "") return null; const n = typeof v === "number" ? v : parseFloat(String(v).replace(/[^0-9.\-]/g, "")); return Number.isFinite(n) ? n : null; };
export function dollars(n: number) { const cents = Math.round(n * 100) % 100 !== 0; return "$" + n.toLocaleString("en-NZ", { minimumFractionDigits: cents ? 2 : 0, maximumFractionDigits: 2 }); }
export const m2 = (n: number) => Math.round(n).toLocaleString("en-NZ") + " m²";
export function nzDate(ms: number | string | Date) { const d = new Date(ms as any); return isNaN(d.getTime()) ? null : d.toLocaleDateString("en-NZ", { day: "numeric", month: "short", year: "numeric", timeZone: "Pacific/Auckland" }); }
const isoDay = (ms: unknown) => { const n = num(ms); if (n == null || n <= 0) return null; const d = new Date(n); return isNaN(d.getTime()) ? null : d.toISOString(); };
function attrs(data: any): any[] { return Array.isArray(data?.features) ? data.features.map((f: any) => { const a: any = {}; Object.entries(f?.attributes || {}).forEach(([k, v]) => { a[k] = typeof v === "string" ? v.trim() : v; }); return a; }) : []; }
export function valNote(asOfLabel: string | null) { return `Council rating valuation (as at ${asOfLabel || "date not given"}), not a market value.`; }
export function ratesNote(asOfLabel: string | null) { return `Rates as the council publishes them (as at ${asOfLabel || "date not given"}). Check the latest rates notice.`; }

// The unit in an address: "2/20 Thames Street", "Flat 2, 20 Thames Street", "Unit 2B 20 ..." give { unit: "2", number: "20" }.
export function parseUnit(a: unknown): { unit: string; number: string } | null {
  const s = String(a ?? "").trim();
  let m = s.match(/^(?:(?:flat|unit|apartment|apt)\s*)?([0-9]+[a-z]?|[a-z])\s*\/\s*(\d+[a-z]?)\b/i);
  if (m) return { unit: m[1].toUpperCase(), number: m[2].toUpperCase() };
  m = s.match(/^(?:flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+(\d+[a-z]?)\s/i);
  if (m) return { unit: m[1].toUpperCase(), number: m[2].toUpperCase() };
  return null;
}

// one GET to an allowed host: https only, no redirects, size cap while reading, timeout. Never throws.
export type GetResult = { ok: boolean; data?: any; status?: number; ms: number; error?: string; at: string; via?: string };
// one GET: directly, or by the host's route when a direct connection fails (a reset costs about 100 ms, once in ROUTE_MEMO_MS)
export async function getJson(url: string, deps: Deps): Promise<GetResult> {
  const t0 = Date.now(); const at = () => (deps.now ? deps.now() : new Date()).toISOString();
  let u: URL; try { u = new URL(url); } catch { return { ok: false, ms: 0, error: "bad url", at: at() }; }
  if (u.protocol !== "https:" || !HOSTS.includes(u.hostname)) return { ok: false, ms: 0, error: "host not allowed", at: at() };
  const route = deps.routes?.[u.hostname], memo = deps.routeMemo, total = Math.max(1, deps.timeoutMs ?? CALL_TIMEOUT_MS);
  if (route && memo && (memo[u.hostname] || 0) > Date.now()) return viaRoute(url, route, total, t0, at);
  const r = await getDirect(url, deps);
  if (route && !r.ok && r.error === "network") {
    if (memo) memo[u.hostname] = Date.now() + (deps.routeMemoMs ?? ROUTE_MEMO_MS);
    return viaRoute(url, route, total - (Date.now() - t0), t0, at);
  }
  return Object.assign(r, { via: "direct" });
}
async function viaRoute(url: string, route: Route, ms: number, t0: number, at: () => string): Promise<GetResult> {
  let timer: any;
  const timeout = new Promise<RouteResult>((res) => { timer = setTimeout(() => res({ status: 0, error: "timeout" }), Math.max(1, ms)); });
  let r: RouteResult;
  try { r = await Promise.race([route.get(url, Math.max(1, ms)).catch(() => ({ status: 0, error: "network" })), timeout]); } finally { clearTimeout(timer); }
  const base = { ms: Date.now() - t0, at: at(), via: route.name, status: Number(r?.status || 0) };
  if (!r || r.error) return { ok: false, ...base, error: r?.error === "timeout" ? "timeout" : r?.error === "too large" ? "too large" : r?.error === "not json" ? "not json" : /^http \d+$/.test(String(r?.error)) ? String(r.error) : "network" };
  if (base.status >= 300 && base.status < 400) return { ok: false, ...base, error: "redirect refused" };
  if (base.status < 200 || base.status >= 300) return { ok: false, ...base, error: "http " + base.status };
  const data = r.json;
  if (!data || typeof data !== "object" || Array.isArray(data)) return { ok: false, ...base, error: "not json" };
  if (JSON.stringify(data).length > MAX_BYTES) return { ok: false, ...base, error: "too large" };
  if (data.error) return { ok: false, ...base, error: "service error " + str(data.error.code || data.error.message) };
  return { ok: true, ...base, data };
}
async function getDirect(url: string, deps: Deps): Promise<GetResult> {
  const t0 = Date.now(); const at = () => (deps.now ? deps.now() : new Date()).toISOString();
  let u: URL; try { u = new URL(url); } catch { return { ok: false, ms: 0, error: "bad url", at: at() }; }
  if (u.protocol !== "https:" || !HOSTS.includes(u.hostname)) return { ok: false, ms: 0, error: "host not allowed", at: at() };
  const ac = typeof AbortController !== "undefined" ? new AbortController() : null;
  const ms = Math.max(1, deps.timeoutMs ?? CALL_TIMEOUT_MS);
  let timer: any; const timeout = new Promise<never>((_, rej) => { timer = setTimeout(() => { try { ac?.abort(); } catch { /* */ } rej(new Error("timeout")); }, ms); });
  timeout.catch(() => { /* handled by the races below */ });
  try {
    const res: any = await Promise.race([deps.fetch(url, { redirect: "manual", signal: ac?.signal, headers: { "User-Agent": UA, Accept: "application/json" } }), timeout]);
    const status = Number(res?.status ?? 0);
    if (status >= 300 && status < 400) return { ok: false, status, ms: Date.now() - t0, error: "redirect refused", at: at() };
    if (!res?.ok) return { ok: false, status, ms: Date.now() - t0, error: "http " + status, at: at() };
    const len = Number(res.headers?.get?.("content-length") || 0);
    if (len > MAX_BYTES) { try { ac?.abort(); } catch { /* */ } return { ok: false, status, ms: Date.now() - t0, error: "too large", at: at() }; }
    let text = "";
    const reader = res.body && typeof res.body.getReader === "function" ? res.body.getReader() : null;
    if (reader) {
      // read in pieces, and stop as soon as the cap is passed
      const dec = new TextDecoder(); let n = 0;
      while (true) {
        const { done, value } = await Promise.race([reader.read(), timeout]) as any;
        if (done) break;
        n += value?.byteLength || 0;
        if (n > MAX_BYTES) { try { await reader.cancel(); } catch { /* */ } try { ac?.abort(); } catch { /* */ } return { ok: false, status, ms: Date.now() - t0, error: "too large", at: at() }; }
        text += dec.decode(value, { stream: true });
      }
      text += dec.decode();
    } else {
      text = await Promise.race([res.text(), timeout]);
      if (text.length > MAX_BYTES) return { ok: false, status, ms: Date.now() - t0, error: "too large", at: at() };
    }
    let data: any; try { data = JSON.parse(text); } catch { return { ok: false, status, ms: Date.now() - t0, error: "not json", at: at() }; }
    if (data && data.error) return { ok: false, status, ms: Date.now() - t0, error: "service error " + str(data.error.code || data.error.message), at: at() };
    return { ok: true, data, status, ms: Date.now() - t0, at: at() };
  } catch (e: any) {
    return { ok: false, ms: Date.now() - t0, error: /timeout|abort/i.test(String(e?.message || e?.name)) ? "timeout" : "network", at: at() };
  } finally { clearTimeout(timer); }
}

export function pointQuery(base: string, layer: string, x: number, y: number, wkid: number, fields = "*") {
  const p = new URLSearchParams({ geometry: `${x},${y}`, geometryType: "esriGeometryPoint", inSR: String(wkid), spatialRel: "esriSpatialRelIntersects", outFields: fields, returnGeometry: "false", f: "json" });
  return `${base}/${layer}/query?${p.toString()}`;
}
export const suggestUrl = (text: string) => `${ORC}/OtagoAddress_Locator/GeocodeServer/suggest?${new URLSearchParams({ text, maxSuggestions: "5", f: "json" })}`;
export function geocodeUrl(address: string, magicKey?: string) {
  const p = new URLSearchParams({ SingleLine: address, maxLocations: "5", outSR: "4326", f: "json" });
  if (magicKey) p.set("magicKey", magicKey);
  return `${ORC}/OtagoAddress_Locator/GeocodeServer/findAddressCandidates?${p}`;
}
// DCC rates by address text, as verified: Formatted_address LIKE '100 GLADSTONE%' (house number and the first word of the street;
// for "2/20 ..." the house number is 20, so every unit at the number comes back and the valuation reference picks the one)
export function dccRatesUrl(matched: string) {
  const first = matched.split(",")[0].toUpperCase().replace(/^(FLAT|UNIT|APARTMENT|APT)\.?\s+[0-9A-Z]+\s*,?\s*/, "").replace(/^[0-9A-Z]+\s*\/\s*/, "").replace(/[^A-Z0-9/ -]/g, " ").replace(/\s+/g, " ").trim().split(" ");
  const i = first.findIndex((w) => /\d/.test(w)); if (i < 0 || !first[i + 1]) return null;
  const prefix = `${first[i]} ${first[i + 1]}`.replace(/'/g, "''");
  return `${DCC}/Rates/FeatureServer/0/query?${new URLSearchParams({ where: `Formatted_address LIKE '${prefix}%'`, outFields: "*", returnGeometry: "false", f: "json" })}`;
}
// the Dunedin City Council's own address finder, asked only for a rating record's own address (it is a fuzzy matcher: never trusted
// to match what Tim typed; its answer is used only when its PropertyID is the record's own)
export const dccLocatorUrl = (address: string) => `${DCC}/PropertyLocator/GeocodeServer/findAddressCandidates?${new URLSearchParams({ SingleLine: address, maxLocations: "5", outSR: "4326", outFields: "PropertyID", f: "json" })}`;

// ── the second way to find a Dunedin address (Tim, 15 Dec 2026): the Dunedin City Council's rating records by house number and
// street, matched here by our own rules, never by a score. The council writes "<number> <street name and type> <locality>", no
// commas, the locality "Dunedin" for every city suburb and a township's own name otherwise; a direction can follow the street type
// ("14 Gladstone Road Nth Mosgiel"). An older form ("100 GLADSTONE RD, DUNEDIN") is read the same way.
const TYPE_WORDS: Record<string, string> = { STREET: "STREET", ST: "STREET", ROAD: "ROAD", RD: "ROAD", AVENUE: "AVENUE", AVE: "AVENUE", PLACE: "PLACE", PL: "PLACE", CRESCENT: "CRESCENT", CRES: "CRESCENT", TERRACE: "TERRACE", TCE: "TERRACE", DRIVE: "DRIVE", DR: "DRIVE", LANE: "LANE", LN: "LANE", WAY: "WAY", COURT: "COURT", CT: "COURT", GROVE: "GROVE", GR: "GROVE", CLOSE: "CLOSE", CL: "CLOSE", PARADE: "PARADE", PDE: "PARADE", HIGHWAY: "HIGHWAY", HWY: "HIGHWAY", QUAY: "QUAY", ESPLANADE: "ESPLANADE", RISE: "RISE", ROW: "ROW", SQUARE: "SQUARE", TRACK: "TRACK", VIEW: "VIEW", HEIGHTS: "HEIGHTS" };
const DIRS: Record<string, string> = { NTH: "NORTH", NORTH: "NORTH", STH: "SOUTH", SOUTH: "SOUTH", E: "EAST", EAST: "EAST", W: "WEST", WEST: "WEST" };
// The places the council itself writes (read from the whole Rates layer on 15 Dec 2026, 58,730 records): "Dunedin" for the city,
// and these other names. "St" is read as "Saint" on both sides.
const COUNCIL_PLACES = new Set(["MOSGIEL", "GREEN ISLAND", "WAIKOUAITI", "ABBOTSFORD", "FAIRFIELD", "PORT CHALMERS", "BRIGHTON", "RAVENSBOURNE", "SAWYERS BAY", "OUTRAM", "SAINT KILDA", "WAITATI", "MACANDREW BAY", "CONCORD", "KARITANE", "MIDDLEMARCH", "PORTOBELLO", "BROAD BAY", "NORTH TAIERI", "WALDRONVILLE", "SAINT LEONARDS", "WARRINGTON", "PENINSULA", "EAST TAIERI", "BURNSIDE", "ALLANTON", "PURAKAUNUI", "TAIERI", "HARWOOD", "SADDLE HILL", "WINGATUI", "COMPANY BAY", "MERTON", "CAREYS BAY", "ROSENEATH", "ARAMOANA", "LONG BEACH", "MOMONA", "MAUNGATUA", "HENLEY", "OSBORNE", "EVANSDALE", "HINDON", "SEACLIFF", "BERWICK", "BLUESKIN", "HYDE", "DEEP STREAM", "WOODSIDE", "OTOKIA", "SUTTON", "TAIERI MOUTH", "PUKEHIKI", "UPPER JUNCTION", "TOMAHAWK", "DEBORAH BAY", "BLANKET BAY", "PIGEON FLAT", "PUKERANGI"]);
// of those, the real places whose name starts with a direction word (elsewhere a direction after the street type is the street's)
const DIR_PLACES = new Set([...COUNCIL_PLACES].filter((p) => /^(NORTH|SOUTH|EAST|WEST) /.test(p)));
// city suburbs the council writes as "Dunedin" (Tim's list, 15 Dec 2026): only these, typed, let a "Dunedin" record be certain
const CITY_SUBURBS = new Set(["DUNEDIN CENTRAL", "CENTRAL DUNEDIN", "CITY RISE", "NORTH DUNEDIN", "SOUTH DUNEDIN", "NORTH EAST VALLEY", "NORTHEAST VALLEY", "ANDERSONS BAY", "MORNINGTON", "WAKARI", "CAVERSHAM", "SAINT CLAIR", "SAINT KILDA", "MAORI HILL", "WAVERLEY", "KAIKORAI", "KAIKORAI VALLEY", "BELLEKNOWES", "HALFWAY BUSH", "ROSLYN", "TAINUI", "KENMURE", "MUSSELBURGH", "CALTON HILL", "LIBERTON", "CORSTORPHINE", "FORBURY", "MARYHILL", "KEW", "OPOHO", "BROCKVILLE", "BRADFORD", "DALMORE", "OCEAN GROVE", "GLENLEITH", "VAUXHALL", "NORMANBY", "WOODHAUGH", "HELENSBURGH", "SHIEL HILL", "CLYDE HILL", "GLENROSS", "BALACLAVA", "PINE HILL", "KENSINGTON", "LOOKOUT POINT", "THE GLEN", "LEITH VALLEY", "LITTLEBOURNE"]);
// typed, these alone name no place
const NO_PLACE = new Set(["", "DUNEDIN", "OTAGO", "NEW ZEALAND", "NZ"]);
const meanings = (t: string) => [t, TYPE_WORDS[t], DIRS[t], t === "ST" ? "SAINT" : null, t === "MT" ? "MOUNT" : null].filter(Boolean) as string[];
const sameTok = (a: string, b: string) => a === b || meanings(a).some((m) => meanings(b).includes(m));
// upper case, accents (macrons) stripped, apostrophes dropped: the same on both sides
const plain = (s: unknown) => String(s ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toUpperCase().replace(/['’]/g, "");
const UNIT_RE = /^\s*(?:(?:FLAT|UNIT|APARTMENT|APT)\b|[0-9]+[A-Z]?\s*\/\s*\d|[A-Z]\s*\/\s*\d)/;
function addrTokens(s: unknown): string[][] {
  const t = plain(s).trim().replace(/^(FLAT|UNIT|APARTMENT|APT)\.?\s+[0-9A-Z]+\s*,?\s*/, "").replace(/^[0-9A-Z]+\s*\/\s*/, "");
  return t.split(",").map((seg) => seg.replace(/[^A-Z0-9 ]/g, " ").trim().split(/\s+/).filter(Boolean)).filter((a) => a.length);
}
const placeWord = (w: string) => (w === "ST" ? "SAINT" : w === "MT" ? "MOUNT" : w === "NTH" ? "NORTH" : w === "STH" ? "SOUTH" : w);
// a record's place: what follows its street, as written ("Dunedin", "Saint Kilda", "North Mosgiel"), postcodes left out
const recPlace = (toks: string[]) => toks.map(placeWord).filter((w) => !/^\d{4}$/.test(w)).join(" ");
// a place Tim typed: one phrase (a comma part, or the words after the street type); "Liberton Dunedin" is Liberton, but "North
// Dunedin" and "South Dunedin" stay whole; New Zealand, NZ and Otago at the end are left out
function typedPlace(toks: string[]): string {
  const w = toks.map(placeWord).filter((x) => !/^\d{4}$/.test(x));
  for (;;) {
    const n = w.length;
    if (w[n - 1] === "NZ" || w[n - 1] === "OTAGO") w.pop();
    else if (w[n - 2] === "NEW" && w[n - 1] === "ZEALAND" && n > 2) w.splice(n - 2, 2);
    else break;
  }
  const p = w.join(" ");
  if (CITY_SUBURBS.has(p) || COUNCIL_PLACES.has(p) || w.length < 2 || w[w.length - 1] !== "DUNEDIN") return p;
  return w.slice(0, -1).join(" ");
}
export type Typed = { number: string; street: string[]; dir: boolean; locs: string[]; unit: boolean; search: string; farPost: boolean };
// what Tim typed: the house number (with its letter), the street through its type word (and a direction straight after it), the
// places after it, whether he typed a flat or unit, and the words to search the rating records by
export function typedParts(asked: unknown): Typed | null {
  const segs = addrTokens(asked), first = segs[0] || [];
  if (!first.length || !/^\d+[A-Z]?$/.test(first[0])) return null;
  let end = -1;
  for (let i = 2; i < first.length; i++) if (TYPE_WORDS[first[i]]) { end = i; while (end + 1 < first.length && TYPE_WORDS[first[end + 1]] && first[end + 1] !== "ST") end++; break; }
  if (end < 0) end = first.length - 1;
  if (end < 1) return null;
  let dir = false;
  if (end + 1 < first.length && DIRS[first[end + 1]]) { end++; dir = true; }
  const after = [first.slice(end + 1), ...segs.slice(1)];
  const locs = after.map(typedPlace).filter((p) => !NO_PLACE.has(p));
  // a postcode outside Dunedin's own (90xx) says the place is elsewhere: never certain from a "Dunedin" record
  const farPost = after.flat().some((w) => /^\d{4}$/.test(w) && !w.startsWith("90"));
  // the search: the number and the street's first word ("St"/"Saint" and "Mt"/"Mount" by their first letter, so either spelling is
  // found; a word typed with an apostrophe by the letters before it, so "O'Neill" finds "ONeill" too)
  const raw = (String(asked ?? "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toUpperCase().replace(/\u2019/g, "'").match(/\d+[A-Z]?\s+([A-Z']+)/) || [])[1] || "";
  const w = first[1], apos = raw.includes("'") && /^[A-Z]+'/.test(raw) ? raw.split("'")[0] : null;
  const word = apos || (w === "ST" || w === "SAINT" ? "S" : w === "MT" || w === "MOUNT" ? "M" : w);
  return { number: first[0], street: first.slice(1, end + 1), dir, locs, unit: UNIT_RE.test(plain(asked)), search: `${first[0]} ${word}`, farPost };
}
// the second way's rates search, from typedParts (dccRatesUrl is left as it is for the regional path)
export const dccSearchUrl = (t: Typed) => `${DCC}/Rates/FeatureServer/0/query?${new URLSearchParams({ where: `Formatted_address LIKE '${t.search.replace(/'/g, "''")}%'`, outFields: "*", returnGeometry: "false", f: "json" })}`;
// one record against what Tim typed: the same number and street (through the type word); its place is what follows. dirLed: what
// follows starts with a direction Tim didn't type ("Gladstone Road Nth Mosgiel", "Great King Street North Dunedin"), so it is
// another street, unless the place is a real one named with a direction (North Taieri, East Taieri)
function rowFit(t: Typed, address: unknown): { place: string; dirLed: boolean } | null {
  const toks = addrTokens(address).flat();
  if (toks[0] !== t.number) return null;
  for (let k = 0; k < t.street.length; k++) if (!toks[k + 1] || !sameTok(toks[k + 1], t.street[k])) return null;
  const rest = toks.slice(t.street.length + 1), place = recPlace(rest);
  return { place, dirLed: !t.dir && rest.length > 0 && !!DIRS[rest[0]] && !DIR_PLACES.has(place) };
}
const byAddr = (a: any, b: any) => { const x = str(a.Formatted_address), y = str(b.Formatted_address); if (x !== y) return x < y ? -1 : 1; const p = str(a.VGNumber), q = str(b.VGNumber); return p < q ? -1 : p > q ? 1 : 0; };
// offer: the records Tim may pick from (up to 5, in a fixed order, so an index means the same record next time); certain: the ones
// used without asking. Rules (Tim, 15 Dec 2026):
// - a "Dunedin" record is certain only when he typed no place and no fitting record is in another place, or every place he typed is
//   a city suburb the council writes as "Dunedin" (a city suburb can't be checked against "Dunedin": the accepted limit);
// - a record in the council's own place is certain only when he typed that place; any other mix is offered;
// - a record whose street goes on with a direction he didn't type is never certain, and offered only when he typed that place;
// - a flat or unit typed is never certain (the council's records don't show units): offered;
// - a record with no valuation reference or no property number is never used (blank: some fitted but none usable).
export function dccMatch(asked: unknown, rowsIn: any[]): { certain: any[]; offer: any[]; blank: boolean; unit: boolean } {
  const t = typedParts(asked); if (!t) return { certain: [], offer: [], blank: false, unit: false };
  const seen = new Set<string>(); const rows = rowsIn.filter((r) => { const k = str(r.Property_ID) + "|" + refKey(r.VGNumber); if (seen.has(k)) return false; seen.add(k); return true; });
  const fits = rows.map((r) => ({ r, f: rowFit(t, r.Formatted_address) })).filter((x): x is { r: any; f: { place: string; dirLed: boolean } } => !!x.f);
  const usable = (r: any) => !!str(r.VGNumber) && !!str(r.Property_ID);
  const good = fits.filter((x) => usable(x.r));
  const offered = good.filter((x) => !x.f.dirLed || t.locs.includes(x.f.place)).sort((a, b) => byAddr(a.r, b.r));
  const places = new Set(fits.filter((x) => !x.f.dirLed).map((x) => x.f.place));
  // what he typed reads two ways when a record with a street direction is offered beside it ("588 Great King Street, North Dunedin"
  // against "... Great King Street North Dunedin" and "... Great King Street Dunedin"): he picks
  const twoWays = offered.some((x) => x.f.dirLed);
  const sure = (x: { r: any; f: { place: string; dirLed: boolean } }) => {
    if (t.unit || twoWays || x.f.dirLed || !x.f.place || UNIT_RE.test(plain(x.r.Formatted_address))) return false;
    // "Dunedin": only when every fitting record is in the one place, no postcode from elsewhere was typed, and no place or only city
    // suburbs were typed ("5 Camp Street" with nothing typed stays certain: the accepted limit, the warning box beside the address is
    // the guard)
    if (x.f.place === "DUNEDIN") return places.size === 1 && !t.farPost && (!t.locs.length || t.locs.every((l) => CITY_SUBURBS.has(l)));
    // the council's own place: only when every place typed is that place; one that is also a city suburb (Saint Kilda, written either
    // way by the council) only when no other place fits
    return t.locs.length > 0 && t.locs.every((l) => l === x.f.place) && (!CITY_SUBURBS.has(x.f.place) || places.size === 1);
  };
  return { certain: offered.filter(sure).map((x) => x.r), offer: offered.slice(0, 5).map((x) => x.r), blank: fits.length > good.length, unit: t.unit };
}
// ── the doors of one street (new listings, LISTINGS-PLAN.md): the house numbers the council's rating records have on the street of an address, and nothing
// else of them: only Formatted_address is asked for, so no owner and no value ever comes here. Dunedin only.
export const DOORS_PAGE = 300, DOORS_MAX = 600;
export type DoorNo = { n: string; to?: string; flats?: number };   // flats: how many records share the number (a building is one door); to: "36-38" is one door
// the street's own words, its type left out, so "Sample St" and "Sample Street" are both found. "St"/"Saint", "Mt"/"Mount" by their first letter, an apostrophe by anything
export function doorsWhere(asked: unknown): string | null {
  const t = typedParts(asked); if (!t) return null;
  const w = t.dir ? t.street.slice(0, -1) : t.street.slice(), keep = w.length > 1 && TYPE_WORDS[w[w.length - 1]] ? w.slice(0, -1) : w;
  const marks = new Map(((String(asked ?? "").toUpperCase().replace(/\u2019/g, "'").match(/[A-Z]+'[A-Z]+/g)) || []).map((x) => [x.replace(/'/g, ""), x.replace(/'/g, "%")]));
  const pat = keep.map((x) => (x === "ST" || x === "SAINT" ? "S%" : x === "MT" || x === "MOUNT" ? "M%" : marks.get(x) || x)).join(" ");
  return /^[A-Z0-9% ]+$/.test(pat) && /[A-Z0-9]{2}/.test(pat) ? `Formatted_address LIKE '% ${pat}%'` : null;
}
export const doorsUrl = (where: string, offset: number) => `${DCC}/Rates/FeatureServer/0/query?${new URLSearchParams({ where, outFields: "Formatted_address", returnGeometry: "false", orderByFields: "Formatted_address", resultOffset: String(offset), resultRecordCount: String(DOORS_PAGE), f: "json" })}`;
// the records on that very street and in that very place. The same street name somewhere else is never mixed in: a suburb of the city is written "Dunedin" by the
// council, a township by its own name (Saint Kilda either way). With no place given, or one the council doesn't know, only when every record is in one place
export function streetDoors(asked: unknown, addresses: unknown[]): { doors: DoorNo[]; unsure: boolean } {
  const t = typedParts(asked); if (!t) return { doors: [], unsure: false };
  const fits = addresses.map((a) => {
    const toks = addrTokens(a).flat(); if (!/^\d+[A-Z]?$/.test(toks[0] || "")) return null;
    const to = /^\d+[A-Z]?$/.test(toks[1] || "") ? toks[1] : undefined, f = rowFit({ ...t, number: toks[0] }, [toks[0], ...toks.slice(to ? 2 : 1)].join(" "));
    return f ? { n: toks[0], to, ...f } : null;
  }).filter((x): x is { n: string; to: string | undefined; place: string; dirLed: boolean } => !!x);
  const far = (p: string) => t.locs.length > 0 && t.locs.includes(p), known = t.locs.filter((l) => CITY_SUBURBS.has(l) || COUNCIL_PLACES.has(l)), places = new Set(fits.filter((x) => !x.dirLed).map((x) => x.place));
  if (!known.length && (places.size > 1 || t.farPost)) return { doors: [], unsure: true };
  const mine = fits.filter((x) => far(x.place) || (!x.dirLed && (known.length ? x.place === "DUNEDIN" && known.every((l) => CITY_SUBURBS.has(l)) : true)));
  const by = new Map<string, DoorNo & { c: number }>();
  for (const x of mine) { const d = by.get(x.n); if (d) { d.c++; if (x.to && !d.to) d.to = x.to; } else by.set(x.n, { n: x.n, c: 1, ...(x.to ? { to: x.to } : {}) }); }
  const key = (n: string) => [parseInt(n, 10), n.replace(/^\d+/, "")] as const;
  return { unsure: false, doors: [...by.values()].map(({ c, ...d }) => (c > 1 ? { ...d, flats: c } : d)).sort((a, b) => { const p = key(a.n), q = key(b.n); return p[0] - q[0] || (p[1] < q[1] ? -1 : p[1] > q[1] ? 1 : 0); }) };
}
// status: ok; none (no such street in the records); unsure (the name is in more than one place and the address doesn't say which); or, with ok false, why nothing answered
// cut: there were more records than are read, so some numbers may be missing
export async function doors(address: string, deps: Deps) {
  const where = doorsWhere(address); if (!where) return { ok: true, status: "none", doors: [] as DoorNo[] };
  const got: unknown[] = [], t0 = Date.now(), end = t0 + (deps.deadlineMs ?? DEADLINE_MS); let more = true;
  while (more && got.length < DOORS_MAX) {
    const left = end - Date.now(); if (left <= 0) return { ok: false, status: "timeout" };
    const r = await getJson(doorsUrl(where, got.length), { ...deps, timeoutMs: Math.min(deps.timeoutMs ?? CALL_TIMEOUT_MS, left) });
    if (!r.ok) return { ok: false, status: r.error === "timeout" ? "timeout" : "unavailable" };
    const rows = attrs(r.data); got.push(...rows.map((a) => a.Formatted_address));
    more = rows.length > 0 && (r.data?.exceededTransferLimit === true || rows.length >= DOORS_PAGE);
  }
  const s = streetDoors(address, got);
  return { ok: true, status: s.unsure ? "unsure" : s.doors.length ? "ok" : "none", doors: s.doors, ...(more ? { cut: true } : {}) };
}
export const DCC_FOUND_INFO = "The Otago Regional Council's address finder is not answering, so this was found by house number and street in the Dunedin City Council's rating records. Check the address above is the right one.";
export const DCC_NO_ORC_INFO = "The regional council's own rates and its copy of the valuation are not shown while its server is not answering.";
export const DCC_CHOOSE_INFO = "The Otago Regional Council's address finder is not answering, so these are the Dunedin City Council's rating records for that house number and street.";
export const DCC_UNIT_INFO = "The Dunedin City Council's rating records list this address as one record and do not show flat or unit numbers, so check it is the right one.";
export const DCC_NONE_INFO = "The Otago Regional Council's address finder is not answering, and this address was not found by house number and street in the Dunedin City Council's rating records.";
export const DCC_BLANK_INFO = "The Otago Regional Council's address finder is not answering, and the Dunedin City Council's rating record for this address has no valuation reference or property number, so it can't be used.";
export const DCC_RATES_DOWN_INFO = "The Otago Regional Council's address finder is not answering, and the Dunedin City Council's rating records did not answer either.";
export const DCC_NO_POINT_INFO = "The Otago Regional Council's address finder is not answering. The Dunedin City Council's rating records have this property, but it could not be placed on the map.";

// ── address suggestions (ORC locator, all of Otago) ──
export async function suggest(text: string, deps: Deps) {
  const t = String(text || "").replace(/\s+/g, " ").trim().slice(0, 200);
  if (t.length < 3) return { ok: true, suggestions: [] };
  const r = await getJson(suggestUrl(t), deps);
  if (!r.ok) return { ok: false, error: r.error, suggestions: [] };
  return { ok: true, suggestions: (r.data?.suggestions || []).slice(0, 5).map((s: any) => ({ text: str(s.text), magicKey: str(s.magicKey) })).filter((s: any) => s.text) };
}

// ── health: whether each upstream host answers. No property data. ──
export async function health(deps: Deps) {
  const checks: [string, string][] = [
    ["maps.orc.govt.nz", `${ORC}/OtagoAddress_Locator/GeocodeServer?f=json`],
    ["services6.arcgis.com (ORC hazards)", `${ORC_HZ}?f=json`],
    ["services.arcgis.com (LINZ)", `${LINZ}/LINZ_NZ_Property_Boundaries/FeatureServer/0?f=json`],
    ["apps.dunedin.govt.nz", `${DCC}?f=json`],
    ["services1.arcgis.com (QLDC)", `${QLDC}/Land_Parcels_and_Properties_Data/FeatureServer/0?f=json`],
    ["services6.arcgis.com (WDC)", `${WDC}/WDC_PARCELS_view/FeatureServer/0?f=json`],
    ["gis.cluthadc.govt.nz", `${CDC}/PropertyPublic/MapServer/0?f=json`],
  ];
  // each host: up or down, its status, and which way it was reached (direct, or a route such as the database)
  const res = await Promise.all(checks.map(async ([name, url]) => { const r = await getJson(url, deps); return [name, { ok: r.ok, status: r.status ?? 0, via: r.via || "direct" }] as const; }));
  return { ok: true, hosts: Object.fromEntries(res) };
}

export function summarise(a: any) {
  const SKIP = /objectid|globalid|^fid$|^id$|shape|^st_|created|edited|last_?edit|date|^area$|^length$/i;
  const seen = new Set<string>(); const parts: string[] = [];
  for (const [k, v] of Object.entries(a || {})) {
    if (SKIP.test(k) || typeof v !== "string") continue; const s = v.replace(/\s+/g, " ").trim();
    if (!s || s.length > 120 || /^https?:/i.test(s) || seen.has(s.toLowerCase())) continue; seen.add(s.toLowerCase()); parts.push(s); if (parts.length >= 4) break;
  }
  return parts.join("; ");
}
const DCC_ZONE_LAYERS = [0, 1, 2, 3, 4, 5, 6];
export const DCC_HAZ_LAYERS: [number, string][] = [[9, "Hazard 1 (flood)"], [10, "Hazard 1A (flood)"], [11, "Hazard 1 (land instability)"], [12, "Hazard 2 (flood)"], [13, "Hazard 2 (land instability)"], [14, "Hazard 3 (flood)"], [15, "Hazard 3 (alluvial fan)"], [16, "Hazard 3 (coastal)"]];

// the council's own property layer for a council, with where its valuation reference and address sit
type CouncilLayer = { id: string; name: string; url: string; refField: string; addr: (a: any) => string; asOf: (a: any) => string | null; asOfLabel: (a: any) => string | null; pick?: (rows: any[]) => any[] };
function councilLayer(council: string, matched: string, x: number, y: number, wkid: number): CouncilLayer | null {
  if (council === "DCC") { const u = dccRatesUrl(matched); return u ? { id: "dcc_rates", name: "Dunedin City Council rates", url: u, refField: "VGNumber", addr: (a) => str(a.Formatted_address), asOf: (a) => str(a.Rateable_Year) || null, asOfLabel: (a) => (str(a.Rateable_Year) ? `${str(a.Rateable_Year)} rating year` : null) } : null; }
  if (council === "QLDC") return { id: "qldc_parcels", name: "Queenstown Lakes District Council land parcels and properties", url: pointQuery(QLDC, "Land_Parcels_and_Properties_Data/FeatureServer/0", x, y, wkid), refField: "ASSESSMENT_NO", addr: (a) => str(a.PHYSADDRESS), asOf: () => null, asOfLabel: () => null, pick: (rows) => { const u = rows.filter((a) => str(a.PROPERTY_TYPE_DESC) === "RatingUnit"); return u.length ? u : rows; } };
  if (council === "WDC") return { id: "wdc_parcels", name: "Waitaki District Council parcels", url: pointQuery(WDC, "WDC_PARCELS_view/FeatureServer/0", x, y, wkid), refField: "VALUATION_NO", addr: (a) => str(a.ADDRESS), asOf: () => null, asOfLabel: () => null };
  if (council === "CDC") return { id: "cdc_property", name: "Clutha District Council property (public)", url: pointQuery(CDC, "PropertyPublic/MapServer/0", x, y, wkid), refField: "Assessment_Number", addr: (a) => [str(a.Address), str(a.Suburb)].filter(Boolean).join(", "), asOf: (a) => isoDay(a.Updated), asOfLabel: (a) => { const d = isoDay(a.Updated); return d ? nzDate(d) : null; } };
  return null;
}
// a council record and a valuation reference are the same rating unit when the references match, punctuation and spacing aside;
// a reference with a suffix letter ("26280/29000A") is a different unit from one without
const sameRef = (a: unknown, b: unknown) => !!refKey(a) && refKey(a) === refKey(b);
const orcAddr = (u: any) => [`${str(u?.HouseNumber)}${str(u?.HouseNumberExtension)}`, str(u?.StreetName)].filter(Boolean).join(" ");

// the words Tim picked are this match's own (they may have more after them: the area, or the valuation reference)
const wordsOf = (t: unknown) => str(t).toUpperCase().replace(/[^A-Z0-9]+/g, " ").trim();
const sameWords = (address: string, expect?: string) => !!expect && (" " + wordsOf(expect) + " ").startsWith(" " + wordsOf(address) + " ");
// the house number typed ("12", "2/14" and "Flat 2, 14" as 14, "14A" as 14A) is in the match as a whole word, letter and all: 14A is not 14 or 14B
const sameNumber = (typed: string, matched: string) => { const n = /^\W*(?:(?:flat|unit|apartment|apt)\.?\s*)?(?:[0-9A-Za-z]{1,5}\s*[/,\s]\s*)*(\d+[a-z]?)\b/i.exec(typed); return !!n && new RegExp(`(^|[^0-9A-Z])${n[1]}([^0-9A-Z]|$)`, "i").test(matched); };

// 117: how a home is owned, from the title types LINZ holds at its point. One of ours only when every title there says the same: a
// supplementary record sheet goes with a unit title. Anything else (no title type, a life estate, a gazette notice, two kinds) is for Tim to say.
const LINZ_TENURE: Record<string, string> = { "freehold": "Freehold", "cross lease": "Cross-lease", "unit": "Unit title", "leasehold": "Leasehold" };
// what an address says beyond its flat, house number, street and towns: words before the number, a range of numbers, and after the street a flat, level,
// number or letter (117's tenure_key in the database has the same words). The street's own word is looked for only before the first comma or bracket ("14
// Highgate, Flat 2, Maori Hill" has none), and after the house number everything counts where there is none, or where another number or a flat comes before
// it ("1st Floor 14 ..."). A postcode, ", RD 2" and "New Zealand" say nothing more; a highway's number is its name
const STREET_WORD = /\b(?:street|st|road|rd|avenue|ave|terrace|tce|place|pl|crescent|cres|drive|dr|lane|ln|way|court|ct|close|cl|grove|gr|parade|pde|esplanade|quay|rise|view|heights|square|sq|track|mews|row|walk|hill|loop|line|boulevard|blvd|highway|hwy|sh)\b/;
const PART_WORD = /\b(?:flat|unit|apartment|apt|penthouse|villa|townhouse|house|suite|studio|lot|level|floor|storey|story|ground|basement|loft|attic|annexe?|maisonette|dwelling|flat[a-z]|unit[a-z]|apartments|building|tower|wing|duplex|cottage|sleepout|boatshed|garage|gf|ph|block|rear|front|upstairs|downstairs)\b\s*[0-9a-z]{0,3}\b|#?\d+(?:[a-z]|st|nd|rd|th)?\b|\b(?:upper|lower|top|bottom|back|left|right|middle|side)\b(?=\s*(?:$|[-,)/]))|(?:^|[-,(\s/&])[a-z](?=$|[-,)\s/&])/g;
export function partOf(address: string): string {
  let s = String(address || "").toLowerCase().replace(/\s+/g, " ").replace(/([a-z]{2})\.(?=[a-z])/g, "$1 ").replace(/\.(?!\d)/g, "").trim().replace(/[, ]+(new zealand|nz)$/, "").replace(/[, ]+9\d{3}$/, "").replace(/, *rd[. ]?\d+\b/g, ""); const u = parseUnit(s);
  if (u) s = s.slice(s.search(new RegExp(`\\b${u.number.toLowerCase()}\\b(?!\\s*[/,])`)));
  const at = s.search(/\d/); if (at < 0) return s;
  const front = s.slice(0, at), rest = s.slice(at), range = (/^\d+[a-z]?\s*[-\u2013&+]\s*\d+[a-z]?/.exec(rest) || [""])[0].replace(/\s+/g, "");
  const after = rest.replace(/^\d+[a-z]?(\s*[-\u2013&+]\s*\d+[a-z]?)?/, ""), st = STREET_WORD.exec(after.split(/[,(]/)[0]), own = st && !/\d|^\W*[a-z](?=$|[-,)\s/&])|\b(flat|unit|apartment|apt|villa|townhouse|house|suite|studio|lot|level|block) [a-z]\b/.test(after.slice(0, st.index));
  let tail = st && own ? after.slice(st.index + st[0].length) : after;
  if (st && own && /^(highway|hwy|sh)$/.test(st[0])) tail = tail.replace(/^ *\d+[a-z]?\b/, "");
  return [front, range, (tail.match(PART_WORD) || []).join(" ")].map((x) => x.trim()).filter(Boolean).join(" ");
}
export function tenureFrom(rows: any[]): { tenure: string | null; why: string } {
  const types = Array.from(new Set((rows || []).map((r) => str(r?.title_type).toLowerCase())));
  if (!types.length) return { tenure: null, why: "none" };
  const main = types.includes("unit") ? types.filter((t) => t !== "supplementary record sheet") : types;
  if (main.length > 1) return { tenure: null, why: "mixed" };
  return LINZ_TENURE[main[0]] ? { tenure: LINZ_TENURE[main[0]], why: "" } : { tenure: null, why: "other" };
}

// ── the lookup ──
export async function lookup(input: LookupInput, deps: Deps) {
  if (input.tenureOnly && !input.pointOnly) input = Object.assign({}, input, { pointOnly: true });   // the same care over the address
  const asked = String(input.address || "").replace(/\s+/g, " ").trim().slice(0, 300);
  const end = Date.now() + (deps.deadlineMs ?? DEADLINE_MS);
  // every call gets what is left of the deadline, at most one call's timeout
  const get = (url: string) => getJson(url, Object.assign({}, deps, { timeoutMs: Math.max(1, Math.min(deps.timeoutMs ?? CALL_TIMEOUT_MS, end - Date.now())) }));
  const sources: Source[] = []; const values: Value[] = []; const links: { label: string; url: string }[] = []; const info: string[] = [];
  // finder is added once an address finder has answered: "orc" (the regional council's) or "dcc" (the second way)
  const base: { asked: string; unit_ref: string | null; candidate: number | null; finder?: string } = { asked, unit_ref: input.unitRef || null, candidate: input.candidate ?? null };
  const track = (id: string, name: string, url: string, r: any, found: boolean | null, note?: string) => {
    sources.push({ id, name, url, status: !r.ok ? (r.error === "timeout" ? "timeout" : "failed") : found === false ? "none" : "ok", http: r.status, ms: r.ms, note: note || (!r.ok ? r.error : undefined) });
  };
  if (asked.length < 3) return { status: "no_address", ...base, sources, values, links, info };

  // 1. the address and its point (strong matches only; the matched address is always returned). The regional council's address
  // finder first, unchanged whenever it answers. Only when it doesn't (or didn't a moment ago, finderMemo), the second way: the
  // Dunedin City Council's rating records by house number and street (dccWay). A candidate index belongs to the list of the finder
  // named with it ("orc" when none is named); a pick from the council's list goes straight to the second way.
  const gUrl = geocodeUrl(asked, input.magicKey);
  const ORC_LOC = "Otago Regional Council address locator";
  const fm = deps.finderMemo;
  const pickedDcc = input.finder === "dcc" && (input.candidate != null || !!input.unitRef);
  let g: GetResult | null = null, orcErr: string | undefined;
  // a source not asked is "skipped" (never counted as one that didn't answer)
  if (pickedDcc) sources.push({ id: "orc_locator", name: ORC_LOC, url: gUrl, status: "skipped", note: "not asked: you chose from the Dunedin City Council's records" });
  else if (fm && (fm.orcUntil || 0) > Date.now()) { orcErr = fm.orcError; sources.push({ id: "orc_locator", name: ORC_LOC, url: gUrl, status: "skipped", note: "not asked: it did not answer a moment ago" }); }
  else {
    g = await get(gUrl);
    // the memo only for a server that isn't answering (a timeout or a failed connection), never for an error it answered with
    if (fm) { if (g.ok) { delete fm.orcUntil; delete fm.orcError; } else if (g.error === "timeout" || g.error === "network") { fm.orcUntil = Date.now() + (deps.finderMemoMs ?? FINDER_MEMO_MS); fm.orcError = g.error; } }
    if (!g.ok) orcErr = g.error;
  }
  let x = 0, y = 0, wkid = 4326, matched = "", score: number | null = null;
  let dcc: { row: any; ratesR: GetResult; ratesUrl: string; units: number; unitNote: string | null } | null = null;
  if (!g || !g.ok) {
    if (g) track("orc_locator", ORC_LOC, gUrl, g, null);
    const failed = () => ({ status: orcErr === "timeout" ? "slow" : "unavailable", ...base, sources, values, links, info });
    // an index from the regional finder's list is never read against the council's
    if (input.candidate != null && !pickedDcc) return failed();
    const w = await dccWay(failed);
    if ("done" in w) return w.done;
    dcc = w.pick; x = w.x; y = w.y; matched = str(w.pick.row.Formatted_address);
    base.finder = "dcc";
  } else {
  base.finder = "orc";
  const cands = (g.data?.candidates || []).filter((c: any) => c && c.location && Number.isFinite(+c.location.x) && Number.isFinite(+c.location.y));
  track("orc_locator", ORC_LOC, gUrl, g, cands.length > 0);
  // the same address text at two different places (the same street name in two towns) is two candidates, not one
  const seen = new Set<string>(); const list = cands.slice().sort((a: any, b: any) => (+b.score || 0) - (+a.score || 0))
    .filter((c: any) => { const k = str(c.address).toUpperCase() + "@" + (+c.location.x).toFixed(4) + "," + (+c.location.y).toFixed(4); if (seen.has(k)) return false; seen.add(k); return true; })
    .map((c: any, i: number) => ({ index: i, address: str(c.address), label: str(c.address), score: Math.round((+c.score || 0) * 100) / 100, x: +c.location.x, y: +c.location.y }));
  if (!list.length) return { status: "not_found", ...base, sources, values, links, info };
  const strong = list.filter((c: any) => c.score >= MIN_SCORE);
  wkid = +(g.data?.spatialReference?.latestWkid || g.data?.spatialReference?.wkid || 4326);
  let best: any = null;
  if (input.candidate != null) {
    best = (input.pointOnly ? list : strong).find((c: any) => c.index === input.candidate) || null;
    if (best && input.pointOnly && !sameWords(best.address, input.expect)) best = null;
    // the same words at two places: the area he picked too
    if (best && input.pointOnly) { const same = list.filter((c: any) => c.address.toUpperCase() === best.address.toUpperCase()); if (same.length > 1 && wordsOf((await labelled(same)).find((c: any) => c.index === best.index)?.label) !== wordsOf(input.expect)) best = null; }
    if (!best) return { status: "choose", ...base, candidates: await labelled((input.pointOnly ? list : strong).slice(0, 5)), sources, values, links, info };
  } else {
    if (!strong.length) return { status: "weak", ...base, candidates: list.slice(0, 5).map(({ x: _x, y: _y, ...c }: any) => c), sources, values, links, info };
    if (strong.length > 1 && !input.magicKey && strong[0].score - strong[1].score < 1) return { status: "choose", ...base, candidates: await labelled(strong.slice(0, 5)), sources, values, links, info };
    best = strong[0];
    // a point is only placed on the same house number: a match on the street, or on the house next door, is one to look at
    if (input.pointOnly && !sameNumber(asked, best.address)) return { status: "weak", ...base, candidates: list.slice(0, 5).map(({ x: _x, y: _y, ...c }: any) => c), sources, values, links, info };
  }
  x = best.x; y = best.y; matched = best.address; score = best.score;
  }

  // the second way: rating records by house number and street, our own strict match, then the council's own point for that record
  async function dccWay(failed: () => any): Promise<{ done: any } | { pick: { row: any; ratesR: GetResult; ratesUrl: string; units: number; unitNote: string | null }; x: number; y: number }> {
    const fail = (line: string) => { info.push(line); return { done: failed() }; };
    const t = typedParts(asked);
    if (!t) return fail(DCC_NONE_INFO);
    const rUrl = dccSearchUrl(t);
    const rR = await get(rUrl);
    const rows = rR.ok ? attrs(rR.data) : [];
    const m = dccMatch(asked, rows);
    track("dcc_rates", "Dunedin City Council rates", rUrl, rR, rR.ok ? m.offer.length > 0 : null, "found by house number and street");
    if (!rR.ok) return fail(DCC_RATES_DOWN_INFO);
    // a cut-off answer is not a list to match against
    if (rR.data?.exceededTransferLimit === true) { sources[sources.length - 1] = Object.assign(sources[sources.length - 1], { status: "failed", note: "cut off (exceededTransferLimit)" }); return fail(DCC_RATES_DOWN_INFO); }
    // Tim picks (by index, each with its valuation reference): several certain records, none certain, or a flat or unit typed
    const choose = () => {
      const candidates = m.offer.map((r, i) => { const a = str(r.Formatted_address); return { index: i, address: a, label: `${a} (valuation ${str(r.VGNumber)})`, score: null }; });
      return { done: { status: "choose", ...Object.assign(base, { finder: "dcc" }), candidates, sources, values, links, info: [DCC_CHOOSE_INFO, ...(m.unit ? [DCC_UNIT_INFO] : []), ...info] } };
    };
    const none = () => fail(m.blank ? DCC_BLANK_INFO : DCC_NONE_INFO);
    let row: any = null;
    if (input.candidate != null) { row = m.offer[input.candidate] || null; if (row && input.pointOnly && !sameWords(str(row.Formatted_address), input.expect)) row = null; if (!row) return m.offer.length ? choose() : none(); }
    // a unit reference (from a pick on either finder's list) is applied by reference only
    else if (input.unitRef) { row = m.offer.find((r) => sameRef(r.VGNumber, input.unitRef)) || null; if (!row) return m.offer.length ? choose() : none(); }
    else if (m.certain.length === 1) row = m.certain[0];
    else if (m.offer.length) return choose();
    else return none();
    // the point: the council's own address finder, asked for the record's own address, used only for that same property, in
    // WGS84 (wkid 4326, or no spatial reference given) and inside New Zealand
    const lUrl = dccLocatorUrl(str(row.Formatted_address));
    const lR = await get(lUrl);
    const sr = lR.ok ? lR.data?.spatialReference : null, srOk = !sr || +(sr.latestWkid || sr.wkid) === 4326;
    const pid = str(row.Property_ID);
    const c = lR.ok && srOk && pid ? (lR.data?.candidates || []).find((k: any) => k && k.location && k.attributes && str(k.attributes.PropertyID) === pid
      && +k.location.x >= 165 && +k.location.x <= 180 && +k.location.y >= -48 && +k.location.y <= -34) : null;
    track("dcc_locator", "Dunedin City Council address finder", lUrl, lR, lR.ok ? !!c : null);
    if (!c) return fail(DCC_NO_POINT_INFO);
    return { pick: { row, ratesR: rR, ratesUrl: rUrl, units: 1, unitNote: m.unit ? DCC_UNIT_INFO : null }, x: +c.location.x, y: +c.location.y };
  }
  // candidates whose text is the same get the council area added, so Tim can tell them apart
  async function labelled(cs: any[]) {
    const texts = cs.map((c) => c.address.toUpperCase()); const dup = (t: string) => texts.filter((z) => z === t).length > 1;
    return Promise.all(cs.map(async (c) => {
      let label = c.address;
      if (dup(c.address.toUpperCase())) { const r = await get(pointQuery(ORC, "Otago_Boundaries/MapServer/3", c.x, c.y, wkid)); const b = r.ok ? attrs(r.data)[0] : null; label = `${c.address} (${b ? str(b.Name) : `${c.y.toFixed(3)}, ${c.x.toFixed(3)}`})`; }
      return { index: c.index, address: c.address, label, score: c.score };
    }));
  }

  // 117: only how the land at this point is owned, from LINZ: that one field is all it asks for. A flat or unit typed must be the flat or unit
  // matched, and the other way round. Anything else that says part of a place, before or after the street ("Villa 5, 14 ...", "14 ... Road, Flat 2",
  // "14-16 ..."), and that the matched address doesn't say too, was not matched: his to say
  if (input.tenureOnly) {
    const a = parseUnit(asked), b = parseUnit(matched), url = pointQuery(LINZ, "LINZ_NZ_Property_Boundaries/FeatureServer/0", x, y, wkid, "title_type"), r = await get(url);
    const cut = r.ok && r.data?.exceededTransferLimit === true, t = r.ok && !cut ? tenureFrom(attrs(r.data)) : null;
    track("linz_boundaries", "LINZ property boundaries", url, r, r.ok ? !!(t && t.tenure) : null);
    if (!r.ok) return { status: r.error === "timeout" ? "slow" : "unavailable", ...base, sources, values, links, info };
    const same = (a ? a.unit : "") === (b ? b.unit : "") && partOf(asked) === partOf(matched), sure = same && !!t && !!t.tenure;
    return { status: "ok", ...base, matched_address: matched, tenure: sure ? t!.tenure : null, why: sure ? "" : !same ? "unit" : cut ? "mixed" : t!.why, sources, values, links, info };
  }
  if (input.pointOnly) return { status: "ok", ...base, matched_address: matched, score, point: { x, y, wkid }, sources, values, links, info };

  // 2. at the point, all at once: ORC Properties (every Otago council's roll), LINZ property boundaries, and the ORC hazard maps
  const orcUrl = pointQuery(ORC, "PropertyExternal/MapServer/0", x, y, wkid);
  const linzUrl = pointQuery(LINZ, "LINZ_NZ_Property_Boundaries/FeatureServer/0", x, y, wkid);
  // on the second way ORC Properties is not asked: its server is the one not answering, and it would only use up the deadline
  const orcP = dcc ? null : get(orcUrl), linzP = get(linzUrl);
  const hazP = orcHazards(x, y, wkid, get, track);
  const orcR: GetResult = orcP ? await orcP : { ok: false, error: "not asked", ms: 0, at: (deps.now ? deps.now() : new Date()).toISOString() };
  const orcAll = orcR.ok ? attrs(orcR.data).filter((a) => a.RatingAuthority && String(a.RatingAuthority).toUpperCase() !== "NA") : [];
  // one entry per rating unit
  const orcUnits: any[] = []; orcAll.forEach((a) => { if (!orcUnits.some((u) => sameRef(u.ValuationReference || u.VNZ, a.ValuationReference || a.VNZ))) orcUnits.push(a); });
  if (dcc) sources.push({ id: "orc_properties", name: "Otago Regional Council, ORC Properties", url: orcUrl, status: "skipped", note: "not asked: the regional council's map server is not answering" });
  else track("orc_properties", "Otago Regional Council, ORC Properties", orcUrl, orcR, orcR.ok ? orcUnits.length > 0 : null, orcUnits.length > 1 ? `${orcUnits.length} rating units at this point` : undefined);
  let council = dcc ? "DCC" : orcUnits.length ? councilId(orcUnits[0].RatingAuthority) : null;
  const linzR: any = await linzP;
  const linzRows = linzR.ok ? attrs(linzR.data) : [];
  if (!council && linzRows.length) council = councilId(linzRows[0].territorial_authority);
  let taName: string | null = null;
  if (!council && !orcUnits.length && !linzRows.length) {
    // last resort: which Otago council the point is in
    const bUrl = pointQuery(ORC, "Otago_Boundaries/MapServer/3", x, y, wkid); const bR = await get(bUrl); const b = bR.ok ? attrs(bR.data)[0] : null;
    track("orc_boundaries", "Otago Regional Council, Otago territorial authorities", bUrl, bR, bR.ok ? !!b : null);
    if (b) council = ["DCC", "QLDC", "WDC", "CDC", "CODC"].includes(str(b.Id)) ? str(b.Id) : councilId(b.Name);
  }

  // 3. the council's own layer (one query), used to settle which rating unit when there are several
  // (on the second way: the rates answer already in hand, never fetched twice)
  const layer0 = council ? councilLayer(council, matched, x, y, wkid) : null;
  const layer = layer0 && dcc ? Object.assign(layer0, { url: dcc.ratesUrl }) : layer0;
  const layerP = layer ? (dcc ? Promise.resolve(dcc.ratesR) : get(layer.url)) : null;
  // only the unit Tim typed counts: the address finder's own match may have picked one flat for him
  const typed = parseUnit(asked);
  let orc: any = null, unitNote: string | null = dcc ? dcc.unitNote : null;
  const layerR: any = layerP ? await layerP : null;
  const layerRows = layer && layerR?.ok ? (layer.pick ? layer.pick(attrs(layerR.data)) : attrs(layerR.data)) : [];
  if (dcc) { /* the rating unit was settled by the council's own record */ }
  else if (input.unitRef) {
    orc = orcUnits.find((u) => sameRef(u.ValuationReference || u.VNZ, input.unitRef)) || null;
    if (!orc && orcUnits.length) return { status: "choose_unit", ...base, matched_address: matched, units: unitList(), sources, values, links, info };
  } else if (orcUnits.length > 1) {
    // several rating units here: use one only when the typed unit matches a council record for certain, and that record's
    // valuation reference is exactly one of ORC's units
    if (typed && layer) {
      const hits = layerRows.filter((a) => { const pu = parseUnit(layer.addr(a)); return pu && pu.unit === typed.unit && pu.number === typed.number; });
      const units = hits.map((a) => orcUnits.filter((u) => sameRef(u.ValuationReference || u.VNZ, a[layer.refField]))).filter((m) => m.length === 1).map((m) => m[0]);
      const uniq = units.filter((u, i) => units.findIndex((w) => sameRef(w.ValuationReference, u.ValuationReference)) === i);
      if (uniq.length === 1) { orc = uniq[0]; unitNote = `Matched to unit ${typed.unit} by the council's own address for it.`; }
    }
    if (!orc) return { status: "choose_unit", ...base, matched_address: matched, units: unitList(), sources, values, links, info };
  } else orc = orcUnits[0] || null;
  function unitList() {
    return orcUnits.map((u) => {
      const ref = str(u.ValuationReference || u.VNZ); const c = layer ? layerRows.find((a) => sameRef(a[layer.refField], ref)) : null;
      // a unit's own address only: never the address typed or matched, which may be another unit's
      return { ref, address: (c && layer ? layer.addr(c) : "") || orcAddr(u) || null, legal: str(u.LegalDescription) || null, title: str(u.CertificateOfTitle) || null };
    });
  }
  const ref = (dcc ? str(dcc.row.VGNumber) : str(orc?.ValuationReference || orc?.VNZ)) || null;
  // LINZ: the record for this rating unit; with several and no ORC unit to tie to, Tim chooses
  let linz: any = null;
  if (ref) { linz = linzRows.find((a) => sameRef(a.valuation_reference, ref)) || null; if (!linz && linzRows.length) info.push("The LINZ record at this point doesn't carry this rating unit's valuation reference, so nothing is used from it."); }
  else if (linzRows.length === 1) linz = linzRows[0];
  else if (linzRows.length > 1) {
    if (input.unitRef) linz = linzRows.find((a) => sameRef(a.valuation_reference, input.unitRef)) || null;
    if (!linz) return { status: "choose_unit", ...base, matched_address: matched, units: linzRows.map((a) => ({ ref: str(a.valuation_reference), address: null, legal: str(a.legal_description) || null, title: str(a.title_no) || null })), sources, values, links, info };
  }
  if (linzR) track("linz_boundaries", "LINZ NZ Property Boundaries", linzUrl, linzR, linzR.ok ? !!linz : null, linzRows.length > 1 ? `${linzRows.length} records at this point` : undefined);
  if (!council && linz) taName = str(linz.territorial_authority) || null;
  const lref = ref || str(linz?.valuation_reference) || null;

  // the council record for this rating unit (cross-checked on its valuation reference)
  let cRow: any = null, cs: any = null;
  if (layer) {
    let note: string | undefined;
    if (dcc) cRow = dcc.row;   // already tracked, as the record the address was found by
    else if (!lref) note = "not cross-checked: no valuation reference";
    else { const hit = layerRows.filter((a) => sameRef(a[layer.refField], lref)); cRow = hit[0] || null; if (!cRow && layerRows.length) note = "valuation reference did not match; nothing used from this layer"; }
    if (!dcc) track(layer.id, layer.name, layer.url, layerR, layerR.ok ? !!cRow : null, note);
    if (cRow) cs = { id: layer.id, name: layer.name, url: layer.url, at: layerR.at, asOf: layer.asOf(cRow), asOfLabel: layer.asOfLabel(cRow) };
  }
  const unitAddress = (cRow && layer ? layer.addr(cRow) : "") || orcAddr(orc) || null;

  // 4. district plan (Dunedin) at the point, in parallel; the ORC hazards were already asked
  const jobs: Promise<void>[] = []; const dccHaz = { answered: 0, found: 0, at: "" };
  if (council === "DCC") {
    DCC_ZONE_LAYERS.forEach((l) => { const u2 = pointQuery(DCC, `SecondGenerationPlan_Zones/MapServer/${l}`, x, y, wkid); jobs.push(get(u2).then((r) => { const a = r.ok ? attrs(r.data)[0] : null; track(`dcc_zone_${l}`, "Dunedin City Council 2GP zones", u2, r, r.ok ? !!a : null); if (a && !values.some((v) => v.key === "zone")) { const z = [str(a.Zone), str(a.Sub_Zone)].filter(Boolean).join(": ") || str(a.Name); if (z) values.push(mk("zone", "Plan and hazards", "District plan zone (2GP)", z, `The district plan map shows ${z}.`, "zone", null, "dcc_2gp", "Dunedin City Council, Second Generation District Plan (2GP)", u2, null, null, r.at, (str(a.Plan_Ref) ? `${str(a.Plan_Ref)}. ` : "") + LIM_NOTE)); } })); });
    DCC_HAZ_LAYERS.forEach(([l, nm]) => { const u2 = pointQuery(DCC, `SecondGenerationPlan_OverlayZones/MapServer/${l}`, x, y, wkid); jobs.push(get(u2).then((r) => { const a = r.ok ? attrs(r.data)[0] : null; track(`dcc_haz_${l}`, `Dunedin City Council 2GP overlay: ${nm}`, u2, r, r.ok ? !!a : null); if (r.ok) { dccHaz.answered++; dccHaz.at = r.at; } if (a) { dccHaz.found++; const cat = str(a.Category); values.push(mk(`hazard_dcc_${l}`, "Plan and hazards", `2GP hazard overlay: ${nm}`, nm + (cat ? ` (${cat})` : ""), `The district plan map shows ${nm}${cat ? `, ${cat}` : ""}.`, "hazard", null, "dcc_2gp", "Dunedin City Council, Second Generation District Plan (2GP)", u2, null, null, r.at, (str(a.Plan_Ref) ? `${str(a.Plan_Ref)}. ` : "") + LIM_NOTE)); } })); });
  }
  if (council === "WDC" && WDC_ZONE_ON) {
    const zu = pointQuery(WDC, "WDC_ODP_Zone_WFL1/FeatureServer/7", x, y, wkid);
    jobs.push(get(zu).then((r) => { const a = r.ok ? attrs(r.data)[0] : null; track("wdc_zone", "Waitaki District Council operative district plan zones", zu, r, r.ok ? !!a : null); if (a) { const z = str(a.ZONE_DESC) || str(a.ZONE); if (z) values.push(mk("zone", "Plan and hazards", "District plan zone (operative plan)", z, `The district plan map shows ${z}.`, "zone", null, "wdc_zone", "Waitaki District Council, operative district plan", zu, null, null, r.at, LIM_NOTE)); } }));
  }
  const [hz] = await Promise.all([hazP, ...jobs]);

  // ORC hazards apply in Otago only: not for the Canterbury part of Waitaki, nor outside Otago
  const canterbury = council === "WDC" && cRow && /canterbury/i.test(str(cRow.REGIONAL_CNCL));
  const inOtago = !!(council && council in COUNCILS) && !canterbury;
  if (canterbury) info.push("This property is in the Canterbury part of Waitaki, so the Otago Regional Council's hazard maps don't cover it.");
  if (inOtago) {
    hz.values.forEach((v) => values.push(v));
    if (hz.none.length) info.push(`The regional council's ${hz.none.join(" and ")} maps show nothing at this point. ${LIM_NOTE}`);
    info.push(`Not checked here: ${ORC_HAZARDS_OFF.map((h) => h.label).join(", ")}. Check the regional council's hazard maps and the LIM. ${LIM_NOTE}`);
  }
  if (council === "DCC" && dccHaz.answered === DCC_HAZ_LAYERS.length && !dccHaz.found) values.push(mk("hazard_dcc_none", "Plan and hazards", "2GP hazard overlays", "None mapped at this point", "The district plan map shows no hazard overlay at this point.", "hazard", null, "dcc_2gp", "Dunedin City Council, Second Generation District Plan (2GP)", `${DCC}/SecondGenerationPlan_OverlayZones/MapServer`, null, null, dccHaz.at, LIM_NOTE));
  if (council === "WDC" && !WDC_ZONE_ON) info.push(`The Waitaki District Council's zone isn't checked here yet. Open the council's page for it. ${LIM_NOTE}`);

  // 5. the values, council first, then ORC, then LINZ; the others shown beside for comparison
  const orcAt = orcR.at, orcAsOf = isoDay(orc?.UpdateDate), orcAsOfLabel = orcAsOf ? nzDate(orcAsOf) : null;
  const ORCN = "Otago Regional Council, ORC Properties", LINZN = "LINZ NZ Property Boundaries";
  type Cand = { v: string | number; display: string; src: string; name: string; url: string; at: string; asOf: string | null; asOfLabel: string | null };
  const pick = (key: string, group: string, label: string, kind: string, field: string | null, cands2: (Cand | null)[], note: (c: Cand) => string, same: (a: Cand, b: Cand) => boolean) => {
    const ok = cands2.filter((c): c is Cand => !!c && c.v !== "" && c.v != null);
    if (!ok.length) return; const [first, ...rest] = ok;
    const v = mk(key, group, label, first.v, first.display, kind, field, first.src, first.name, first.url, first.asOf, first.asOfLabel, first.at, note(first));
    v.also = rest.filter((c) => !same(first, c)).map((c) => ({ display: c.display, source_name: c.name, as_of_label: c.asOfLabel }));
    values.push(v);
  };
  const sameText = (a: Cand, b: Cand) => str(a.v).toLowerCase().replace(/[^a-z0-9]/g, "") === str(b.v).toLowerCase().replace(/[^a-z0-9]/g, "");
  const sameNum = (a: Cand, b: Cand) => Math.round(+a.v) === Math.round(+b.v);
  const sameRefC = (a: Cand, b: Cand) => sameRef(a.v, b.v);
  const C = (v: any, display: string, src: any): Cand | null => (src && v != null && v !== "" ? { v, display, src: src.id, name: src.name, url: src.url, at: src.at, asOf: src.asOf, asOfLabel: src.asOfLabel } : null);
  const orcS = orc ? { id: "orc_properties", name: ORCN, url: orcUrl, at: orcAt, asOf: orcAsOf, asOfLabel: orcAsOfLabel } : null;
  const linzS = linz ? { id: "linz_boundaries", name: LINZN, url: linzUrl, at: linzR.at, asOf: null, asOfLabel: null } : null;
  const cr = cRow as any;
  const moneyC = (n: number | null, s: any) => (n == null || n <= 0 ? null : C(n, dollars(n), s));
  const areaC = (n: number | null, s: any) => (n == null || n <= 0 ? null : C(Math.round(n), m2(n), s));
  const textC = (t: unknown, s: any) => (str(t) ? C(str(t), str(t), s) : null);

  pick("valuation_ref", "Title and land", "Valuation reference", "fact", null, dcc ? [textC(cr?.VGNumber, cs), textC(linz?.valuation_reference, linzS)] : [textC(orc?.ValuationReference || orc?.VNZ, orcS), textC(linz?.valuation_reference, linzS)], () => "", sameRefC);
  // the title: LINZ, then the council's own; ORC's single title is a hint only, so it is shown beside but never offered
  pick("title_ref", "Title and land", "Title reference", "fact", "title_ref", [textC(linz?.title_no, linzS), textC(council === "WDC" ? cr?.CERT_TITLE : council === "QLDC" ? cr?.titles : null, cs)], () => "The title document is the authority.", sameText);
  const tv = values.find((v) => v.key === "title_ref"), ot = textC(orc?.CertificateOfTitle, orcS);
  if (tv && ot && digits(ot.v) && !digits(tv.value).includes(digits(ot.v).replace(/^0+/, ""))) tv.also.push({ display: ot.display + " (a hint only)", source_name: ot.name, as_of_label: ot.asOfLabel });
  pick("title_type", "Title and land", "Title type", "fact", null, [textC(linz?.title_type, linzS)], () => "", sameText);
  pick("legal_description", "Title and land", "Legal description", "fact", "legal_description", [textC(linz?.legal_description, linzS), textC(council === "QLDC" ? cr?.appellation : council === "WDC" ? cr?.TITLE : council === "CDC" ? cr?.Legal_Description : null, cs), textC(orc?.LegalDescription, orcS)], () => "", sameText);
  const cHa = council === "DCC" ? num(cr?.Area_Ha) : council === "WDC" ? num(cr?.LAND_AREA) : council === "CDC" ? num(cr?.Hectares) : null;
  pick("land_area", "Title and land", "Land area", "fact", "pLand", [areaC(cHa != null ? cHa * 10000 : null, cs), areaC(num(orc?.Hectares) != null ? num(orc?.Hectares)! * 10000 : null, orcS), areaC(num(linz?.area), linzS)], () => "Areas can differ between sources; the title is the authority.", sameNum);
  // the council's rating valuation (DCC's "Rateable_Value" is its capital value)
  const cCV = council === "DCC" ? num(cr?.Rateable_Value) : council === "QLDC" ? num(cr?.CAPITAL_VALUE) : council === "WDC" ? num(cr?.CV) : council === "CDC" ? num(cr?.Capital_Value) : null;
  const cLV = council === "QLDC" ? num(cr?.LAND_VALUE) : council === "WDC" ? num(cr?.LV) : council === "CDC" ? num(cr?.Land_Value) : null;
  const vn = (c: Cand) => valNote(c.asOfLabel), rn = (c: Cand) => ratesNote(c.asOfLabel);
  pick("capital_value", "Council rating valuation", "Capital value", "valuation", null, [moneyC(cCV, cs), moneyC(num(orc?.CapitalValue), orcS)], vn, sameNum);
  pick("land_value", "Council rating valuation", "Land value", "valuation", null, [moneyC(cLV, cs), moneyC(num(orc?.LandValue), orcS)], vn, sameNum);
  const cIV = council === "QLDC" ? num(cr?.IMPROVEMENTS_VALUE) : null;
  if (cIV != null && cIV > 0) pick("improvements_value", "Council rating valuation", "Improvements value", "valuation", null, [moneyC(cIV, cs)], vn, sameNum);
  else {
    // worked out as capital value less land value, only from one source's own pair
    const pair = cCV != null && cLV != null && cs ? { cv: cCV, lv: cLV, s: cs } : num(orc?.CapitalValue) != null && num(orc?.LandValue) != null && orcS ? { cv: num(orc.CapitalValue)!, lv: num(orc.LandValue)!, s: orcS } : null;
    if (pair && pair.cv - pair.lv > 0) pick("improvements_value", "Council rating valuation", "Improvements value (worked out)", "valuation", null, [moneyC(pair.cv - pair.lv, pair.s)], (c) => `Worked out as capital value less land value. ${valNote(c.asOfLabel)}`, sameNum);
  }
  const cRates = council === "DCC" ? num(cr?.Total_rates) : council === "CDC" ? num(cr?.Rates_Struck) : null;
  pick("rates_council", "Rates", `${council ? COUNCILS[council].name : "District"} rates`, "rates", null, [moneyC(cRates, cs)], rn, sameNum);
  pick("rates_orc", "Rates", "Otago Regional Council rates", "rates", null, [moneyC(num(orc?.AnnualLevy), orcS)], rn, sameNum);
  const use = council === "DCC" ? str(cr?.Land_Use_Descript) || str(cr?.Land_Use) : council === "QLDC" ? str(cr?.LANDUSEDESCRIPTION) : "";
  pick("land_use", "Title and land", "Council land use", "hint", null, [textC(use, cs)], () => "A hint only. The property type is yours to choose.", sameText);

  // 6. links to the council's own pages (never scraped), and what the council doesn't publish
  if (council === "WDC" && cr && /^https:\/\/[a-z0-9.-]*waitaki\.govt\.nz\//i.test(str(cr.Property_Details))) links.push({ label: "Open this property on the Waitaki District Council's rating page", url: str(cr.Property_Details) });
  else if (council && COUNCILS[council]?.search) links.push({ label: `Open the ${COUNCILS[council].name}'s property search`, url: COUNCILS[council].search! });
  if (council === "CODC") info.push("Central Otago District Council doesn't publish its zone map or improvements value as data. Open the council's property search for those.");
  if (council === "QLDC") info.push("Queenstown Lakes District Council's zoning is split across its operative and proposed plans, so no zone is shown. Check the council's maps.");
  if (council === "CDC") info.push("Clutha District Council's public property layer is updated less often than its rates; check the date beside each value.");
  if (!council && taName) info.push(`This property is in ${taName}, outside the councils this lookup knows. Only the LINZ record is shown.`);
  if (unitNote) info.unshift(unitNote);
  if (dcc) info.unshift(DCC_FOUND_INFO, DCC_NO_ORC_INFO);
  info.push("Floor area, year built, bedrooms and owners' names are not published by councils. They come from the title, the LIM and your inspection.");
  const credits = ["Otago Regional Council"]; if (linz) credits.push(LINZ_CREDIT); if (council && cs) credits.push(COUNCILS[council].name);
  const order = ["Title and land", "Council rating valuation", "Rates", "Plan and hazards"];
  values.sort((a, b) => order.indexOf(a.group) - order.indexOf(b.group));
  return {
    status: values.length ? "ok" : "not_found", ...base, matched_address: matched, unit_address: unitAddress, units_here: dcc ? dcc.units : orcUnits.length,
    score, point: { x, y, wkid },
    council: council ? COUNCILS[council].name : taName, council_id: council, valuation_ref: lref,
    values, sources, links, info, credits,
  };
}

// ORC hazards that are switched on, at the point. Liquefaction: the two verified layers, asked directly (their names read alongside);
// tsunami: the layers the service itself names as zones.
async function orcHazards(x: number, y: number, wkid: number, get: (u: string) => Promise<any>, track: (id: string, name: string, url: string, r: any, found: boolean | null, note?: string) => void) {
  const out: Value[] = []; const none: string[] = [];
  await Promise.all(ORC_HAZARDS_ON.map(async (h) => {
    const meta = `${ORC_HZ}/${h.svc}/FeatureServer?f=json`;
    let layers: { id: number; name: string }[];
    if (h.layers) {
      const ids = h.layers;
      const [m, ...rs] = await Promise.all([get(meta), ...ids.map((id) => get(pointQuery(ORC_HZ, `${h.svc}/FeatureServer/${id}`, x, y, wkid)))]);
      const names: any = {}; (m.ok ? m.data?.layers || [] : []).forEach((l: any) => { names[+l.id] = str(l.name); });
      layers = ids.map((id) => ({ id, name: names[id] || h.label }));
      return finish(h, layers, rs);
    }
    const m = await get(meta);
    if (!m.ok) { track(`orc_hz_${h.svc}`, `Otago Regional Council: ${h.label}`, meta, m, null); return; }
    layers = (m.data?.layers || []).map((l: any) => ({ id: +l.id, name: str(l.name) })).filter((l: any) => Number.isInteger(l.id) && (!h.nameRe || h.nameRe.test(l.name))).slice(0, 3);
    if (!layers.length) { track(`orc_hz_${h.svc}`, `Otago Regional Council: ${h.label}`, meta, m, null, "no zone layer named in the service"); return; }
    const rs = await Promise.all(layers.map((l) => get(pointQuery(ORC_HZ, `${h.svc}/FeatureServer/${l.id}`, x, y, wkid))));
    return finish(h, layers, rs);
  }));
  function finish(h: any, layers: { id: number; name: string }[], rs: any[]) {
    let any = false, answered = 0;
    layers.forEach((l, i) => {
      const r = rs[i], u = pointQuery(ORC_HZ, `${h.svc}/FeatureServer/${l.id}`, x, y, wkid), rows = r.ok ? attrs(r.data) : [];
      track(`orc_hz_${h.svc}_${l.id}`, `Otago Regional Council: ${h.label}${l.name && l.name !== h.label ? ` (${l.name})` : ""}`, u, r, r.ok ? rows.length > 0 : null);
      if (r.ok) answered++;
      if (rows.length) { any = true; const s = summarise(rows[0]); const shown = s || l.name || h.label; out.push(mk(`hazard_orc_${h.svc.toLowerCase().replace(/[^a-z0-9]+/g, "_").slice(0, 30)}_${l.id}`, "Plan and hazards", `${h.label} (ORC)`, shown, `The regional council's map shows: ${shown}.`, "hazard", null, `orc_hz_${h.svc}`, `Otago Regional Council, ${h.label.toLowerCase()} map`, u, null, null, r.at, LIM_NOTE)); }
    });
    if (!any && answered === layers.length && layers.length) none.push(h.label.toLowerCase());
  }
  return { values: out, none };
}

function mk(key: string, group: string, label: string, value: string | number, display: string, kind: string, field: string | null, source: string, source_name: string, source_url: string, as_of: string | null, as_of_label: string | null, fetched_at: string, note: string): Value {
  return { key, group, label, value, display, kind, field, source, source_name, source_url, as_of, as_of_label, fetched_at, note, also: [] };
}
