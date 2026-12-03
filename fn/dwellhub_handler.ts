// The dwellhub edge function's request handling (fn/dwellhub.ts is the deployed entry): the portal's side of the DwellHub connection
// (migration 056; DwellHub's brief is docs/portal-connection-brief.md in the DwellHub code). Everything that talks to DwellHub is here,
// on the server: the browser never sees a token, a verifier or DwellHub's API. Tested by onboarding/tests/dwellhub-fn.test.js with
// fakes for the database and for DwellHub.
//
// Actions (POST, JSON): start (ask DwellHub to connect; gives the address to send Tim's browser to), finish (swap the code he came
// back with for tokens), send (scope trial | all | changes), stop, and sweep (the daily cron job, by its secret, never a person).
// Every action but sweep needs Tim's own sign-in.
//
// The rules DwellHub sets, kept here:
//   - the return address is one exact address, the same in start and finish;
//   - a refresh token works once. One refresh at a time (the database's claim), the new pair is saved before it is used, and a refresh
//     that may have reached DwellHub is never tried again: the connection asks Tim to reconnect instead;
//   - an authorization code is tried once;
//   - 403 undertaking_outdated is "waiting for Tim": nothing is lost, the batch stays waiting, and nothing reconnects.
export const BASE = "https://www.dwellhub.nz/api/v1";
export const RETURN = "https://portal.dunnerstunner.co.nz/dwellhub/callback";
export const SYSTEM = "dunnerstunner portal";
export const BATCH = 500, TRIAL = 5, MAX_BATCHES = 20;

type Deps = {
  corsFor: (req: Request) => Record<string, string>;
  // the signed-in agent's email, asked with the caller's own token; null for anyone else
  agent: (authorization: string) => Promise<string | null>;
  // a database function, called with the service role; throws when the database refuses
  rpc: (name: string, args?: Record<string, unknown>) => Promise<any>;
  http: (url: string, init: RequestInit) => Promise<Response>;
  random: (bytes: number) => Uint8Array;
  sha256: (text: string) => Promise<Uint8Array>;
  cronSecret: () => Promise<string | null>;
  sleep: (ms: number) => Promise<void>;
};
type Out = { ok: boolean; state?: string; message?: string; [k: string]: unknown };

const b64url = (b: Uint8Array) => { let s = ""; for (const x of b) s += String.fromCharCode(x); return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, ""); };
const same = (a: string, b: string) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };
const STATE_RE = /^[A-Za-z0-9_-]{32,200}$/, CODE_RE = /^[A-Za-z0-9._~-]{8,400}$/;

export const MSG = {
  reconnect: "DwellHub needs connecting again. Tap Reconnect DwellHub.",
  renewLost: "DwellHub did not answer while the connection was renewing itself, so it has to be connected again. Tap Reconnect DwellHub.",
  later: "DwellHub is busy just now. Nothing is lost: what is waiting goes with the next send.",
  waiting: "DwellHub has updated its undertaking. Open DwellHub, Sales data, and accept the updated undertaking. Nothing is lost: what is waiting goes as soon as you have.",
  noAnswer: "DwellHub didn't answer. Check you have signal, then try again.",
  notListed: "DwellHub doesn't have the portal's return address yet. On DwellHub's Platform page, add this address exactly, then tap Connect DwellHub again: " + RETURN,
  declined: "You chose not to connect, so nothing has changed.",
  expired: "That approval has run out or was already used. Tap Connect DwellHub again.",
};

export function makeHandler(d: Deps) {
  const json = (req: Request, body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: Object.assign({ "Content-Type": "application/json", "Cache-Control": "no-store" }, d.corsFor(req)) });
  // one call to DwellHub. Throws when no answer came (so the caller knows the request may or may not have arrived).
  const call = async (path: string, method: string, body: unknown, bearer?: string) => {
    const headers: Record<string, string> = { "Accept": "application/json" };
    if (body !== undefined) headers["Content-Type"] = "application/json";
    if (bearer) headers["Authorization"] = "Bearer " + bearer;
    const r = await d.http(BASE + path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body), redirect: "error" });
    let j: any = null; try { j = await r.json(); } catch (_) { j = null; }
    return { status: r.status, json: j && typeof j === "object" ? j : {} };
  };
  const reconnect = async (note: string): Promise<Out> => { try { await d.rpc("dwellhub_set_status", { p_status: "reconnect", p_note: note }); } catch (_) { /* the next call finds it */ } return { ok: false, state: "reconnect", message: note }; };

  // an access token that is good for at least two more minutes; force: renew it whatever its time (after a 401)
  const access = async (force = false): Promise<{ token: string } | { fail: Out }> => {
    let t = await d.rpc("dwellhub_tokens_get");
    const live = (x: any) => x && (x.status === "connected" || x.status === "waiting") && typeof x.access === "string" && x.access;
    const left = (x: any) => Date.parse(x.access_expires_at) - Date.parse(x.now);
    // another call is renewing: wait for its new pair (the old one stops the moment DwellHub answers)
    const waitOut = async () => { for (let i = 0; i < 15 && t && t.refreshing; i++) { await d.sleep(1000); t = await d.rpc("dwellhub_tokens_get"); } };
    if (!live(t)) return { fail: { ok: false, state: "reconnect", message: MSG.reconnect } };
    if (t.refreshing) { await waitOut(); if (!live(t)) return { fail: { ok: false, state: "reconnect", message: MSG.reconnect } }; if (!t.refreshing && left(t) > 120000) return { token: t.access }; }
    else if (!force && left(t) > 120000) return { token: t.access };
    const c = await d.rpc("dwellhub_refresh_claim");
    if (!c || !c.ok) {
      if (c && c.state === "busy") { t = await d.rpc("dwellhub_tokens_get"); await waitOut(); if (live(t) && !t.refreshing && left(t) > 5000) return { token: t.access }; return { fail: { ok: false, state: "later", message: MSG.later } }; }
      return { fail: { ok: false, state: "reconnect", message: MSG.reconnect } };
    }
    if (typeof c.refresh !== "string" || !c.refresh) return { fail: await reconnect(MSG.reconnect) };
    let r: { status: number; json: any };
    // no answer: the refresh may have reached DwellHub, so this token is never tried again
    try { r = await call("/token", "POST", { grant_type: "refresh_token", refresh_token: c.refresh }); } catch (_) { return { fail: await reconnect(MSG.renewLost) }; }
    if (r.status === 200 && typeof r.json.access_token === "string" && r.json.access_token && typeof r.json.refresh_token === "string" && r.json.refresh_token) {
      // saved before it is used; if it cannot be saved the new pair is lost, and the old one no longer works
      try { await d.rpc("dwellhub_tokens_save", { p_access: r.json.access_token, p_access_secs: Math.floor(+r.json.expires_in || 0), p_refresh: r.json.refresh_token, p_refresh_secs: Math.floor(+r.json.refresh_expires_in || 0), p_by: null }); }
      catch (_) { return { fail: await reconnect(MSG.renewLost) }; }
      return { token: r.json.access_token };
    }
    // DwellHub said it did not do it: the same token is still good later
    if (r.status === 429 || r.status === 503) { await d.rpc("dwellhub_refresh_release"); return { fail: { ok: false, state: "later", message: MSG.later } }; }
    return { fail: await reconnect(MSG.reconnect) };
  };
  // a signed call: one renewal and one more try on a 401, then a reconnect
  const authed = async (path: string, method: string, body: unknown): Promise<{ status: number; json: any } | { fail: Out }> => {
    let a = await access(); if ("fail" in a) return a;
    let r: { status: number; json: any };
    try { r = await call(path, method, body, a.token); } catch (_) { return { fail: { ok: false, state: "later", message: MSG.noAnswer } }; }
    if (r.status !== 401) return r;
    a = await access(true); if ("fail" in a) return a;
    try { r = await call(path, method, body, a.token); } catch (_) { return { fail: { ok: false, state: "later", message: MSG.noAnswer } }; }
    if (r.status === 401) return { fail: await reconnect(MSG.reconnect) };
    return r;
  };

  const start = async (by: string): Promise<Out> => {
    const verifier = b64url(d.random(48)), state = b64url(d.random(32));
    const challenge = b64url(await d.sha256(verifier));
    await d.rpc("dwellhub_pending_put", { p_state: state, p_verifier: verifier, p_by: by });
    let r: { status: number; json: any };
    try { r = await call("/connect", "POST", { system_name: SYSTEM, redirect_uri: RETURN, state, code_challenge: challenge, code_challenge_method: "S256" }); }
    catch (_) { return { ok: false, state: "later", message: MSG.noAnswer }; }
    const url = typeof r.json.authorize_url === "string" ? r.json.authorize_url : "";
    // Tim's browser is only ever sent to DwellHub itself
    if (r.status === 201 && /^https:\/\/www\.dwellhub\.nz\/[^\s]*$/.test(url)) return { ok: true, url };
    if (r.json.error === "host_not_listed") return { ok: false, state: "not_listed", message: MSG.notListed };
    if (r.status === 429 || r.status === 503) return { ok: false, state: "later", message: MSG.later };
    return { ok: false, state: "error", message: "DwellHub didn't start the connection (" + r.status + "). Try again, and if it keeps happening, tell your portal builder." };
  };
  const finish = async (by: string, body: any): Promise<Out> => {
    const state = typeof body.state === "string" ? body.state : "", code = typeof body.code === "string" ? body.code : "";
    if (!STATE_RE.test(state)) return { ok: false, state: "expired", message: MSG.expired };
    const verifier = await d.rpc("dwellhub_pending_take", { p_state: state, p_by: by });   // taken whatever happens next: one try only
    if (body.denied === true) return { ok: false, state: "declined", message: MSG.declined };
    if (typeof verifier !== "string" || !verifier || !CODE_RE.test(code)) return { ok: false, state: "expired", message: MSG.expired };
    let r: { status: number; json: any };
    try { r = await call("/token", "POST", { grant_type: "authorization_code", code, redirect_uri: RETURN, code_verifier: verifier }); }
    catch (_) { return { ok: false, state: "later", message: "DwellHub didn't answer, so the connection didn't finish. Tap Connect DwellHub again." }; }
    if (r.status === 200 && typeof r.json.access_token === "string" && r.json.access_token && typeof r.json.refresh_token === "string" && r.json.refresh_token) {
      await d.rpc("dwellhub_tokens_save", { p_access: r.json.access_token, p_access_secs: Math.floor(+r.json.expires_in || 0), p_refresh: r.json.refresh_token, p_refresh_secs: Math.floor(+r.json.refresh_expires_in || 0), p_by: by });
      return { ok: true, state: "connected" };
    }
    return { ok: false, state: "expired", message: MSG.expired };
  };
  const send = async (scope: string, trigger: string, by: string): Promise<Out> => {
    const t = await d.rpc("dwellhub_tokens_get");
    if (!t || (t.status !== "connected" && t.status !== "waiting")) return { ok: false, state: "reconnect", message: MSG.reconnect };
    const dbScope = scope === "trial" ? "trial" : scope === "all" ? "all" : (t.full_sent_at ? "all" : "known");
    let size = scope === "trial" ? TRIAL : BATCH; const max = scope === "trial" ? 1 : MAX_BATCHES;
    // nothing waiting: no call to DwellHub and no line in the log
    const first = await d.rpc("dwellhub_outbox", { p_limit: size, p_scope: dbScope });
    if (!first || !Array.isArray(first.items) || !first.items.length) return { ok: true, state: "nothing", sent: 0, waiting: 0 };
    const log = await d.rpc("dwellhub_send_begin", { p_trigger: trigger, p_by: by });
    let err = "", state = "ok", sent = 0, ob = first, waiting = +first.waiting || 0;
    for (let n = 0; n < max; n++) {
      if (n) { ob = await d.rpc("dwellhub_outbox", { p_limit: size, p_scope: dbScope }); waiting = +ob.waiting || 0; }
      const items: any[] = Array.isArray(ob.items) ? ob.items : []; if (!items.length) break;
      const r = await authed("/sales", "POST", { send_id: log.send_id, records: items.map((i) => i.rec) });
      if ("fail" in r) { err = r.fail.message || ""; state = r.fail.state || "error"; break; }
      if (r.status === 200 && Array.isArray(r.json.results)) {
        const results = r.json.results.filter((x: any) => x && typeof x === "object").map((x: any) => ({ id: String(x.id), status: String(x.status), reason: typeof x.reason === "string" ? x.reason : "" }));
        const done = await d.rpc("dwellhub_mark", { p_send: log.id, p_items: items.map((i) => ({ id: i.id, hash: i.hash })), p_results: results });
        if (t.status === "waiting") { await d.rpc("dwellhub_set_status", { p_status: "connected", p_note: "" }); t.status = "connected"; }
        const filed = done && typeof done === "object" ? Object.values(done).reduce((a: number, b: any) => a + (+b || 0), 0) : 0;
        sent += filed; waiting = Math.max(0, waiting - filed);
        if (!filed) { err = "DwellHub answered, but not about the sales that were sent. Nothing was filed."; state = "error"; break; }
        continue;
      }
      if (r.status === 403 && r.json.error === "undertaking_outdated") { await d.rpc("dwellhub_set_status", { p_status: "waiting", p_note: MSG.waiting }); err = MSG.waiting; state = "waiting"; break; }
      if (r.status === 413 && size > 20) { size = Math.max(20, Math.floor(size / 4)); continue; }
      if (r.status === 429 || r.status === 503) { err = MSG.later; state = "later"; break; }
      err = "DwellHub didn't take the sales (" + r.status + (typeof r.json.message === "string" ? ": " + r.json.message.slice(0, 200) : "") + ")."; state = "error"; break;
    }
    await d.rpc("dwellhub_send_end", { p_id: log.id, p_error: err, p_full: scope === "all" });
    return { ok: !err, state, message: err, send_id: log.send_id, sent, waiting };
  };
  const stop = async (): Promise<Out> => {
    const r = await authed("/connection", "DELETE", undefined);
    const told = !("fail" in r) && r.status >= 200 && r.status < 300;
    await d.rpc("dwellhub_set_status", { p_status: "stopped", p_note: told ? "You stopped the connection." : "Stopped here. DwellHub didn't confirm it, so also stop it on DwellHub (Sales data, \"A system of your own\")." });
    return { ok: true, state: "stopped", told };
  };
  const sweep = async (): Promise<Out> => {
    const t = await d.rpc("dwellhub_tokens_get");
    if (!t || (t.status !== "connected" && t.status !== "waiting") || !t.full_sent_at) return { ok: true, state: "nothing" };
    // an idle connection stops after 30 days: renew when fewer than 10 are left
    if (t.refresh_expires_at && Date.parse(t.refresh_expires_at) - Date.parse(t.now) < 10 * 864e5) { const a = await access(true); if ("fail" in a) return a.fail; }
    return send("changes", "sweep", "");
  };

  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: d.corsFor(req) });
    if (req.method !== "POST") return json(req, { error: "Not allowed" }, 405);
    let body: any = null; try { body = await req.json(); } catch (_) { body = null; }
    if (!body || typeof body !== "object" || typeof body.action !== "string") return json(req, { error: "Bad request" }, 400);
    try {
      if (body.action === "sweep") {
        const want = await d.cronSecret().catch(() => null);
        if (!want || typeof body.secret !== "string" || !same(body.secret, want)) return json(req, { error: "Not allowed" }, 403);
        return json(req, await sweep());
      }
      const auth = req.headers.get("Authorization") || "";
      if (!/^Bearer\s+\S+/.test(auth)) return json(req, { error: "Sign in first" }, 401);
      const by = await d.agent(auth).catch(() => null);
      if (!by) return json(req, { error: "Not allowed" }, 403);
      if (body.action === "start") return json(req, await start(by));
      if (body.action === "finish") return json(req, await finish(by, body));
      if (body.action === "send") {
        if (!["trial", "all", "changes"].includes(body.scope)) return json(req, { error: "Bad request" }, 400);
        return json(req, await send(body.scope, body.scope, by));
      }
      if (body.action === "stop") return json(req, await stop());
      return json(req, { error: "Bad request" }, 400);
    } catch (_) {
      // never the error itself: it could carry something from DwellHub or the database
      return json(req, { ok: false, state: "error", message: "That didn't work. Nothing was lost. Try again in a minute." }, 200);
    }
  };
}
