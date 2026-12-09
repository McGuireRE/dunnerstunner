// Offline copy of the Cornerstone app. Scope is this folder only, wherever it is hosted.
const CACHE = "cornerstone-v1";
const FILES = ["./", "./index.html", "./app.js", "./demo.js", "./config.js", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png",
  "./supabase.min.js", "./591.supabase.js"];
self.addEventListener("install", e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith("cornerstone-") && k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
// Fresh copy when online, saved copy when not. Database and file calls go to another address and are left alone.
self.addEventListener("fetch", e => {
  const req = e.request;
  if (req.method !== "GET" || new URL(req.url).origin !== location.origin) return;
  e.respondWith(
    fetch(req).then(res => {
      if (res.ok) { const copy = res.clone(); caches.open(CACHE).then(c => c.put(req, copy)); }
      return res;
    }).catch(() => caches.match(req, { ignoreSearch: true }).then(hit => hit || caches.match("./")))
  );
});
