// 060: the portal as an installable app that opens with no signal (Tim, 7 December 2026). Checks the app label (manifest): valid, its
// start address and scope cover the portal only, its icons are there at the right sizes. Runs the offline helper (portal/sw.js) in a
// sandbox with a stand-in cache and network, at both addresses the portal is served from: it never answers a request to the Supabase
// project (database, sign-in, storage, functions); it answers only the portal's own start files; fresh copy with signal (always checked
// against the server), kept copy without; a slow reply falls back to the kept copy and a newer build then offers a reload; older copies
// are cleared when a new helper takes over. Then in the browser: only the portal shell registers it, with the portal's scope; a
// "Page not found" address and the vendors' own page get no helper and no app label.
const fs = require('fs'), path = require('path'), vm = require('vm');
const { chromium } = require('playwright');
const ROOT = path.join(__dirname, '..', '..');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const swSrc = fs.readFileSync(path.join(ROOT, 'portal', 'sw.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const vendor = fs.readFileSync(path.join(ROOT, 'onboarding', 'index.html'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', SB = 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co';
const LIB = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js';
const pngSize = f => { const b = fs.readFileSync(f); return b.slice(1, 4).toString() === 'PNG' ? [b.readUInt32BE(16), b.readUInt32BE(20)] : null; };

// ── the app label ──
let man = null; try { man = JSON.parse(fs.readFileSync(path.join(ROOT, 'portal', 'manifest.webmanifest'), 'utf8')); } catch (e) { errs.push('manifest is not valid JSON: ' + e.message); }
if (man) {
  expect(man.name === 'McGuire Portal' && man.short_name === 'Portal' && man.display === 'standalone', 'manifest: name, short name, standalone');
  // relative to the manifest, which sits beside the shell: /portal/ here, / on portal.dunnerstunner.co.nz, so only the portal
  for (const base of [PK + '/portal/manifest.webmanifest', 'https://portal.dunnerstunner.co.nz/manifest.webmanifest']) {
    const start = new URL(man.start_url, base).href, scope = new URL(man.scope, base).href, home = new URL('./', base).href;
    expect(start === home && scope === home, 'manifest: start and scope are the portal\'s own base at ' + base + ': ' + start + ' ' + scope);
  }
  expect(new URL(man.scope, PK + '/portal/manifest.webmanifest').href === PK + '/portal/' && !(PK + '/onboarding/').startsWith(new URL(man.scope, PK + '/portal/manifest.webmanifest').href), 'manifest: the vendors\' pages are outside its scope');
  expect(/^#[0-9A-F]{6}$/i.test(man.theme_color) && man.background_color.toUpperCase() === '#F7F5F2', 'manifest: the portal\'s light page colour');
  const want = { 'any:192': 0, 'any:512': 0, 'maskable:192': 0, 'maskable:512': 0 };
  (man.icons || []).forEach(i => { const f = path.join(ROOT, 'portal', i.src), sz = fs.existsSync(f) ? pngSize(f) : null, n = +String(i.sizes).split('x')[0];
    expect(sz && sz[0] === n && sz[1] === n && i.type === 'image/png', 'manifest icon ' + i.src + ' is a ' + i.sizes + ' PNG: ' + JSON.stringify(sz));
    String(i.purpose || 'any').split(' ').forEach(pp => { if (want[pp + ':' + n] != null) want[pp + ':' + n]++; }); });
  expect(Object.values(want).every(v => v >= 1), 'manifest: icons at 192 and 512, any and maskable: ' + JSON.stringify(want));
}

// ── the offline helper in a sandbox ──
function sandbox(scope, origin) {
  const store = new Map(), names = new Set(['portal-v0', 'wellbeing-v3']), listeners = {}, posted = [], fetched = [];
  let net = 'ok', slow = false, body = 'v1';
  const mkRes = (b, status, hdrs) => { const m = new Map(Object.entries(hdrs)); return { ok: status >= 200 && status < 300, status, type: 'basic', headers: { get: k => m.get(String(k).toLowerCase()) ?? null }, _b: b, _h: hdrs,
    clone() { return mkRes(this._b, this.status, this._h); }, async blob() { return this._b; } }; };
  const res = (b, o) => mkRes(b, (o && o.status) || 200, Object.assign({ 'content-type': 'text/html', 'last-modified': 'L-' + b }, (o && o.headers) || {}));
  const H = m => ({ get: k => m.get(String(k).toLowerCase()) ?? null });
  const wrap = r => r;
  const caches = {
    async open(n) { names.add(n); return { put: async (k, v) => { store.set(typeof k === 'string' ? k : k.url, v); }, match: async k => store.get(typeof k === 'string' ? k : k.url) }; },
    async match(k) { return store.get(typeof k === 'string' ? k : k.url); },
    async keys() { return [...names]; }, async delete(n) { names.delete(n); return true; },
  };
  const fetchFn = (req, init) => { const url = typeof req === 'string' ? req : req.url; fetched.push({ url, cache: (init && init.cache) || req.cache, mode: req.mode });
    if (net === 'off') return Promise.reject(new TypeError('Failed to fetch'));
    const r = wrap(res(body + ':' + url));
    return slow ? new Promise(ok => setTimeout(() => ok(r), 30)) : Promise.resolve(r); };
  class Req { constructor(u, o) { const s = typeof u === 'string' ? { url: u } : u; this.url = s.url; this.method = (o && o.method) || s.method || 'GET'; this.mode = (o && o.mode) || s.mode || 'no-cors'; this.cache = (o && o.cache) || 'default'; } }
  class Resp { constructor(b, o) { return mkRes(b, (o && o.status) || 200, Object.fromEntries(Object.entries((o && o.headers) || {}).map(([k, v]) => [k.toLowerCase(), v]))); } static error() { return { ok: false, status: 0, type: 'error', headers: H(new Map()) }; } }
  const self = { registration: { scope }, addEventListener: (t, f) => { listeners[t] = f; }, skipWaiting: async () => { }, clients: { claim: async () => { }, matchAll: async () => [{ postMessage: m => posted.push(m) }] } };
  const ctx = { self, caches, fetch: fetchFn, Request: Req, Response: Resp, URL, location: { origin }, setTimeout: (f, ms) => setTimeout(f, ms >= 1000 ? 5 : ms), Promise, console };
  vm.createContext(ctx); vm.runInContext(swSrc, ctx);
  const ask = async (url, o) => { let p = null; const ev = { request: new Req(url, o), respondWith: x => { p = x; }, waitUntil: x => { ev._w = x; } }; listeners.fetch(ev); const r = p ? await p : null; if (ev._w) await ev._w; return { answered: !!p, r }; };
  return { ask, store, names, posted, fetched, listeners, setNet: v => { net = v; }, setSlow: v => { slow = v; }, setBody: v => { body = v; } };
}
(async () => {
  for (const [scope, origin] of [['https://portal.dunnerstunner.co.nz/', 'https://portal.dunnerstunner.co.nz'], [PK + '/portal/', PK]]) {
    const S = sandbox(scope, origin), tag = origin.replace('https://', '');
    await new Promise(r => { const ev = { waitUntil: p => p.then(r, r) }; S.listeners.install(ev); });
    expect(S.store.has(scope) && S.store.has(PK + '/onboarding/portal.js') && S.store.has(LIB), tag + ': install keeps the shell, the built script and the library');
    // never the database, sign-in, storage or functions, whatever the method
    for (const u of [SB + '/rest/v1/leads?select=*', SB + '/rest/v1/rpc/agent_lead_create', SB + '/auth/v1/token?grant_type=refresh_token', SB + '/storage/v1/object/property-files/x', SB + '/functions/v1/notify'])
      for (const m of ['GET', 'POST']) { const a = await S.ask(u, { method: m, mode: 'cors' }); expect(!a.answered, tag + ': never answers ' + m + ' ' + u); }
    expect(![...S.store.keys()].some(k => /supabase\.co/.test(k)), tag + ': nothing from Supabase is kept');
    // not its own: left to the browser
    for (const u of [PK + '/onboarding/', PK + '/quiet/', PK + '/wellbeing/', 'https://fonts.googleapis.com/css2?x', PK + '/onboarding/assets/journey/x.jpg', 'https://cdn.jsdelivr.net/npm/pdf-lib@1.17.1/dist/pdf-lib.min.js'])
      expect(!(await S.ask(u, { mode: /onboarding\/$|quiet\/$|wellbeing\/$/.test(u) ? 'navigate' : 'no-cors' })).answered, tag + ': leaves alone ' + u);
    // 068: the public sales report's page is never answered with the portal's shell
    for (const u of [scope + 'sales-report/', scope + 'sales-report/?from=print', scope + 'sales-report/?s=Rb_code-0001', origin + '/sales-report/#r=x',
      scope + 'sale-texts/', scope + 'sale-texts/?from=facebook'])   // 078: and the sale texts' own page
      expect(!(await S.ask(u, { mode: 'navigate' })).answered, tag + ': leaves the sales report alone ' + u);
    // with signal: the newest, always checked against the server
    S.setBody('v2'); S.fetched.length = 0;
    let a = await S.ask(scope + 'leads/new', { mode: 'navigate' });
    expect(a.answered && a.r && a.r._b === 'v2:' + scope + 'leads/new' && S.fetched.some(f => f.cache === 'no-cache'), tag + ': a page with signal is the newest, checked with the server');
    a = await S.ask(PK + '/onboarding/portal.js', { mode: 'no-cors' });
    expect(a.r && a.r._b === 'v2:' + PK + '/onboarding/portal.js' && S.fetched.some(f => f.url === PK + '/onboarding/portal.js' && f.cache === 'no-cache' && f.mode === 'cors'), tag + ': the built script with signal is the newest');
    a = await S.ask(PK + '/onboarding/assets/fonts/barlow-latin-400-normal.woff2', { mode: 'cors' }); expect(a.answered, tag + ': a site font is kept');
    // no signal: the kept copy, for any portal address
    S.setNet('off');
    a = await S.ask(scope + 'properties/P1', { mode: 'navigate' });
    expect(a.answered && a.r && /^v2:/.test(String(a.r._b)) && a.r.status === 200, tag + ': no signal, any portal address opens the kept shell');
    a = await S.ask(PK + '/onboarding/portal.js'); expect(a.r && a.r._b === 'v2:' + PK + '/onboarding/portal.js', tag + ': no signal, the kept built script');
    a = await S.ask(LIB); expect(a.r && a.r.ok, tag + ': no signal, the kept library');
    a = await S.ask(SB + '/rest/v1/rpc/agent_lead_create', { method: 'POST' }); expect(!a.answered, tag + ': no signal, a database call is still left to fail honestly');
    // a reply slower than the wait: the kept copy, and once the newest arrives and differs, the page is told
    S.setNet('ok'); S.setSlow(true); S.setBody('v3'); S.posted.length = 0;
    a = await S.ask(PK + '/onboarding/portal.js');
    await new Promise(r => setTimeout(r, 80));
    expect(a.r && a.r._b === 'v2:' + PK + '/onboarding/portal.js' && S.posted.some(m => m.type === 'portal-updated'), tag + ': slow: the kept copy now, then "A new version is ready": ' + JSON.stringify(S.posted));
    expect(S.store.get(PK + '/onboarding/portal.js')._b === 'v3:' + PK + '/onboarding/portal.js', tag + ': the newest is kept for next time');
    // a new helper takes over: older portal copies go, other apps' copies stay
    await new Promise(r => { S.listeners.activate({ waitUntil: p => p.then(r, r) }); });
    expect(!S.names.has('portal-v0') && S.names.has('portal-v1') && S.names.has('wellbeing-v3'), tag + ': older portal copies cleared, nothing else touched: ' + [...S.names]);
  }
  // the vendors' page has no helper and no app label (static)
  expect(!/serviceWorker|manifest\.webmanifest|rel="manifest"/.test(vendor), 'the vendors\' page never registers a helper or names an app label');
  const branch = shell.slice(shell.indexOf('if (!portal)'));
  expect(shell.indexOf("register(base + 'sw.js', { scope: base })") > shell.indexOf('window.MRE_PORTAL = true'), 'the shell registers it only in the portal branch');
  for (const d of ['quiet', 'wellbeing', 'quantlet', 'onboarding']) { const files = fs.readdirSync(path.join(ROOT, d)).filter(f => /\.(html|js)$/.test(f) && f !== 'portal.js'); files.forEach(f => { const t = fs.readFileSync(path.join(ROOT, d, f), 'utf8'); expect(!/portal\/sw\.js|'sw\.js', \{ scope: base/.test(t), d + '/' + f + ' never registers the portal helper'); }); }

  // ── in the browser: who registers it ──
  const b = await chromium.launch();
  const page = async () => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 } });
    await ctx.addInitScript(() => { window.__regs = []; if (navigator.serviceWorker) { const r = navigator.serviceWorker.register.bind(navigator.serviceWorker); navigator.serviceWorker.register = (u, o) => { window.__regs.push([String(u), o && o.scope]); return r(u, o); }; } });
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: 'window.supabase={createClient(){return{auth:{getSession:async()=>({data:{session:null}}),onAuthStateChange(){}},rpc:async()=>({data:null,error:null}),from:()=>({})}}}' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/', r => r.fulfill({ status: 200, contentType: 'text/html', body: vendor }));
    await ctx.route(PK + '/portal/', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal/sw.js', r => r.fulfill({ status: 200, contentType: 'application/javascript', body: swSrc }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', body: '/* stand-in */' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: '' }));
    const p = await ctx.newPage(); return { ctx, p };
  };
  const look = p => p.evaluate(async () => ({ regs: window.__regs, manifest: !!document.querySelector('link[rel="manifest"]'), title: document.title,
    live: navigator.serviceWorker ? (await navigator.serviceWorker.getRegistrations()).map(r => r.scope) : [] }));
  try {
    let { ctx, p } = await page();
    await p.goto(PK + '/portal/'); await p.waitForTimeout(1500);
    out.portal = await look(p);
    expect(out.portal.manifest && out.portal.regs.length === 1 && out.portal.regs[0][0] === '/portal/sw.js' && out.portal.regs[0][1] === '/portal/', 'the portal shell registers its helper with the portal scope: ' + JSON.stringify(out.portal));
    expect(out.portal.live.every(s => s === PK + '/portal/'), 'the only helper here is the portal\'s: ' + JSON.stringify(out.portal.live));
    // the vendors' own page, in the same browser: no app label, and no helper controls it
    await p.goto(PK + '/onboarding/'); await p.waitForTimeout(1200);
    out.vendor = await p.evaluate(() => ({ manifest: !!document.querySelector('link[rel="manifest"]'), regs: window.__regs, controlled: !!(navigator.serviceWorker && navigator.serviceWorker.controller) }));
    expect(!out.vendor.manifest && !out.vendor.regs.length && !out.vendor.controlled, 'a vendor\'s page gets no helper and no app label: ' + JSON.stringify(out.vendor));
    await ctx.close();
    ({ ctx, p } = await page());
    await p.goto(PK + '/no-such-page'); await p.waitForTimeout(1000);
    out.missing = await look(p);
    expect(!out.missing.manifest && !out.missing.regs.length && !out.missing.live.length && out.missing.title === 'Page not found', 'a "Page not found" address: no helper, no app label: ' + JSON.stringify(out.missing));
    await p.goto(PK + '/onboarding/'); await p.waitForTimeout(1000);
    out.vendorFresh = await look(p);
    expect(!out.vendorFresh.manifest && !out.vendorFresh.regs.length && !out.vendorFresh.live.length, 'a vendor opening their page fresh: no helper, no app label: ' + JSON.stringify(out.vendorFresh));
    await ctx.close();
  } catch (e) { errs.push('browser part crashed: ' + e.message); }
  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
