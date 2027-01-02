// The portal's offline helper (060, "Works with no signal", 7 December 2026). It controls the portal only: it is registered by the
// portal shell alone, with the portal's own scope (/ on portal.dunnerstunner.co.nz, /portal/ on packages.dunnerstunner.co.nz), so it
// never controls the vendors' pages, the Quiet List, wellbeing or quantlet.
// It keeps a copy of what the portal needs to start (the shell, the built portal script, the shared catalogue, the Supabase library,
// the site's fonts, the app label and icons) and gives the newest when there is signal and the kept copy when there is not.
// It NEVER keeps or answers a database, sign-in, storage or edge-function call: anything to the Supabase project goes straight to the
// network and fails honestly with no signal. It answers only the addresses listed below; everything else is left to the browser.
const CACHE = "portal-v1";
const PK = "https://packages.dunnerstunner.co.nz";
const LIB = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js";
const CODE = [PK + "/onboarding/portal.js", PK + "/catalogue.js", LIB];   // what the shell loads, in its order
const NEVER = /(^|\.)supabase\.(co|in|net)$/i;                              // the database, sign-in, storage and functions
const WAIT_MS = 8000;   // with a kept copy, a reply slower than this is served from the copy while the newest still downloads
const scopeUrl = () => self.registration.scope;
const OWN = ["manifest.webmanifest", "icon-192.png", "icon-512.png", "icon-maskable-192.png", "icon-maskable-512.png"];

// Share to Portal (Tim, 30 December 2026, "Build now"): the phone's Share button posts a link or photos to share-in (manifest.webmanifest).
// They are put on this phone, in IndexedDB 'mre-share', and the portal opens on its page for them (src/sharein-ui.js), with signal or
// without. Nothing is sent anywhere from here. Something that can't be kept opens the same page, which says to share it again.
const SHARE_MAX = 100, SHARE_WAIT = 30;   // photos in one share; shares waiting to be opened (another website could post here too: it can't fill the phone)
const isShare = req => req.method === "POST" && req.url.split(/[?#]/)[0] === new URL("share-in", scopeUrl()).href;
const shareDb = () => new Promise((ok, no) => {
  const r = indexedDB.open("mre-share", 1);
  r.onupgradeneeded = () => { r.result.createObjectStore("shares", { keyPath: "key" }); r.result.createObjectStore("files", { keyPath: "key" }); };
  r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error);
});
async function takeShare(req) {
  let to = "lost";
  try {
    const f = await req.formData(), word = k => { const v = f.get(k); return typeof v === "string" ? v.slice(0, 5000) : ""; };
    const files = f.getAll("photos").filter(x => typeof x !== "string" && x.size), key = crypto.randomUUID(), db = await shareDb();
    await new Promise((ok, no) => {
      const tx = db.transaction(["shares", "files"], "readwrite");
      const n = tx.objectStore("shares").count(); n.onsuccess = () => { if (n.result >= SHARE_WAIT) { to = "full"; tx.abort(); } };
      tx.objectStore("shares").put({ key, at: new Date().toISOString(), title: word("title"), text: word("text"), url: word("url"), over: Math.max(0, files.length - SHARE_MAX) });
      files.slice(0, SHARE_MAX).forEach((file, i) => tx.objectStore("files").put({ key: `${key}:${String(i).padStart(3, "0")}`, share: key, id: crypto.randomUUID(), name: file.name || "", type: file.type || "", file }));
      tx.oncomplete = ok; tx.onerror = tx.onabort = () => no(tx.error);
    });
    db.close(); to = key;
  } catch (_) { }
  return Response.redirect(new URL("share/" + to, scopeUrl()).href, 303);
}

// what this helper answers; null for anything it must leave alone
function kindOf(req) {
  if (req.method !== "GET") return null;
  const u = new URL(req.url);
  if (NEVER.test(u.hostname)) return null;
  // 068: the public Dunedin Sales Report (sales-report/, its own small page) is never the portal: its address is left to the browser,
  // so a stranger's link on Tim's own phone opens the report and not the portal's kept shell
  // (078: and the sale texts' own page, sale-texts/, the same)
  // (086: and an area report Tim sent, area/<link>, with its own page area-report/; 140: and the market report, market/<link> and market-report/)
  if (req.mode === "navigate") return u.href.startsWith(scopeUrl()) && !["sales-report/", "sale-texts/", "area-report/", "area/", "market-report/", "market/"].some(f => u.href.startsWith(new URL(f, scopeUrl()).href)) ? "page" : null;
  const bare = u.origin + u.pathname;
  if (CODE.includes(bare)) return "code";
  if (u.origin === PK && /^\/onboarding\/assets\/fonts\/[a-z0-9-]+\.woff2$/.test(u.pathname)) return "font";
  if (u.origin === location.origin && OWN.some(f => bare === new URL(f, scopeUrl()).href)) return "own";
  return null;
}
// the key a response is kept under: every portal address opens the same shell, so pages share one copy
const keyOf = (req, kind) => kind === "page" ? scopeUrl() : (new URL(req.url).origin + new URL(req.url).pathname);
// from the network, always checked against the server (cache: no-cache), so a normal open with signal gets the newest build; another
// address is asked for openly (CORS) so the copy can be compared, and plainly if that is refused
function fromNet(req, kind) {
  const u = kind === "page" ? req.url : keyOf(req, kind);
  if (kind === "page") return fetch(req, { cache: "no-cache" });
  return fetch(new Request(u, { mode: "cors", credentials: "omit", cache: "no-cache" })).catch(() => fetch(req, { cache: "no-cache" }));
}
// what a reply says about its version; null when it can't tell (an opaque reply hides its headers, or none were sent), and two replies
// count as the same only when both can tell and agree, so "cannot tell" never hides a new version
const sig = r => { if (!r || r.type === "opaque") return null; const v = [r.headers.get("last-modified"), r.headers.get("content-length"), r.headers.get("etag")]; return v.some(Boolean) ? v.join("|") : null; };
const same = (a, b) => { const x = sig(a); return x !== null && x === sig(b); };
async function keep(key, res, kind, kept) {
  // a deep portal address is the same shell, served by the site's not-found page: kept as an ordinary page
  const ok = res.ok || res.type === "opaque" || (kind === "page" && res.status === 404 && /html/.test(res.headers.get("content-type") || ""));
  if (!ok) return false;
  if (kind !== "page" && kept && same(res, kept)) return true;   // the server says nothing changed: the kept copy is already this one
  const copy = kind === "page" ? new Response(await res.clone().blob(), { status: 200, headers: { "Content-Type": "text/html; charset=utf-8", "Last-Modified": res.headers.get("last-modified") || "" } }) : res.clone();
  const c = await caches.open(CACHE); await c.put(key, copy); return true;
}
async function told(kind) {
  if (kind !== "code") return;   // the built script (and the library and catalogue): the shell itself only loads them
  const cs = await self.clients.matchAll({ type: "window" }); cs.forEach(c => c.postMessage({ type: "portal-updated" }));
}

self.addEventListener("install", e => {
  e.waitUntil((async () => {
    const c = await caches.open(CACHE);
    await Promise.allSettled([scopeUrl()].concat(OWN.map(f => new URL(f, scopeUrl()).href)).map(u => fetch(u, { cache: "no-cache" }).then(r => r.ok || r.status === 404 ? keep(u, r, u === scopeUrl() ? "page" : "own") : null)));
    // the page that registered this helper has just loaded these, so the browser's own copy is used where it has one (no second download
    // of the 2.7 MB script); this kept copy is only the no-signal fallback, and every open with signal still asks the server first
    await Promise.allSettled(CODE.map(u => fetch(new Request(u, { mode: "cors", credentials: "omit" })).then(r => r.ok ? c.put(u, r) : null)));
    await self.skipWaiting();
  })());
});
// a new helper takes over: older copies are cleared
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith("portal-") && k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
// fresh copy when online, saved copy when not
self.addEventListener("fetch", e => {
  const req = e.request, kind = kindOf(req);
  if (isShare(req)) return e.respondWith(takeShare(req));
  if (!kind) return;   // not ours: the browser does as it always does (every Supabase call among them)
  const key = keyOf(req, kind);
  e.respondWith((async () => {
    const kept = await (await caches.open(CACHE)).match(key);   // only this helper's own copies (wellbeing keeps its own on the same site)
    const net = fromNet(req, kind).then(async res => { await keep(key, res, kind, kept).catch(() => false); return res; });
    if (!kept) return net.catch(() => Response.error());
    let late = false;
    const timer = new Promise(r => setTimeout(() => { late = true; r(null); }, WAIT_MS));
    const first = await Promise.race([net.catch(() => null), timer]);
    if (first && (first.ok || first.type === "opaque" || (kind === "page" && first.status === 404))) return first;
    // no signal (or a reply too slow): the kept copy; if the newest arrives later and differs, the page offers a reload
    if (late && kind === "code") e.waitUntil(net.then(res => { if (!same(res, kept)) return told(kind); }).catch(() => null));
    return kept;
  })());
});
