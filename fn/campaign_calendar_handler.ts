// The campaign-calendar edge function's request handling (fn/campaign_calendar.ts is the deployed entry; migration 098). Tested by
// onboarding/tests/campaign-calendar-fn.test.js with fakes.
//
//   GET or HEAD /campaign-calendar/<key>.ics    the seller's own timeline as a calendar, to be added once by its link
//
// What comes back is what the database's one seller's view gives (timeline_seller_view), drawn by the page's own calendar writer
// (TLC.calItems and TLC.ics in onboarding/src/timeline-core.js): the street address, and each dated step's name on its day. Nothing is
// decided here about what a seller may see.
//
// The key: 256 random bits, so it can't be guessed. A wrong, malformed, old or switched-off one all get the same "Not found", and one
// that isn't a key at all never reaches the database. Hammering: each network gets PER_MINUTE requests a minute from each running copy of
// this function, right key or wrong, before the database is asked. The key is never written to a log from here, nor any error's words;
// Supabase's own request logs may still hold the address that was asked for.
import "../onboarding/src/timeline-core.js";
import { reportNet } from "./sales_report_handler.ts";   // the caller's network, IPv6 cut to its /64 (one rule for the public doors)

export const PATH_RE = /\/campaign-calendar\/([A-Za-z0-9_-]{43})\.ics$/;
export const PER_MINUTE = 120;
export const MAX_NETS = 5000;
export const MAX_EVENTS = 500;   // the newest of them, if a timeline ever had more
export const REFRESH = "PT1H";

type Deps = { read: (key: string) => Promise<any>; now: () => number };

export function makeHandler(d: Deps) {
  const TLC = (globalThis as any).TLC;
  const always = { "X-Robots-Tag": "noindex, nofollow, noarchive", "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer" };
  const say = (words: string, status: number, more: Record<string, string> = {}) =>
    new Response(words, { status, headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store", ...always, ...more } });

  let minute = 0, asked = new Map<string, number>();
  const busy = (net: string) => {
    const m = Math.floor(d.now() / 60000);
    if (m !== minute) { minute = m; asked = new Map(); }
    const n = (asked.get(net) || 0) + 1;
    if (asked.has(net) || asked.size < MAX_NETS) asked.set(net, n);
    return n > PER_MINUTE;
  };

  const answer = async (req: Request): Promise<Response> => {
    if (req.method !== "GET" && req.method !== "HEAD") return say("Not allowed", 405, { Allow: "GET, HEAD" });
    if (busy(reportNet(req))) return say("Too many requests. Try again in a minute.", 429, { "Retry-After": "60" });
    const key = (PATH_RE.exec(new URL(req.url).pathname) || [])[1];
    let v: any = null;
    // a fault is never told as a dead link, so a calendar app keeps what it has and asks again
    try { if (key) v = await d.read(key); } catch (_) { console.error("campaign-calendar: the database didn't answer"); return say("Try again later", 503, { "Retry-After": "300" }); }
    if (!v || typeof v !== "object") return say("Not found", 404);
    const items = TLC.calItems(v).sort((a: any, b: any) => a.on_date < b.on_date ? -1 : a.on_date > b.on_date ? 1 : 0).slice(-MAX_EVENTS);
    const body = TLC.ics({ address: v.address, uid: "timeline-" + v.property_id, name: "Your campaign: " + (v.address || "your home"), items, refresh: REFRESH, now: d.now() });
    return new Response(body, { headers: { "Content-Type": "text/calendar; charset=utf-8", "Content-Disposition": 'inline; filename="your-campaign.ics"', "Cache-Control": "private, max-age=300", ...always } });
  };
  return async (req: Request): Promise<Response> => {
    const r = await answer(req);
    return req.method === "HEAD" ? new Response(null, { status: r.status, headers: r.headers }) : r;
  };
}
