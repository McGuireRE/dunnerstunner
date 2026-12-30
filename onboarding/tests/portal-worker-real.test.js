// 060, after the independent review: the real portal/sw.js and the real built shell in a real Chromium, against a local HTTPS stand-in
// for GitHub Pages at both portal addresses (packages.dunnerstunner.co.nz/portal/ and portal.dunnerstunner.co.nz) and jsDelivr, with a
// stand-in script whose text says its version. Nothing leaves this machine: the browser's address lookups are mapped to the stand-in.
// Covers: install keeps the shell, label, icons, library, catalogue and script; a new build shows on the next open with signal (the
// stand-in sends GitHub's 10 minute cache time, so this also shows the server is asked each time); opening from closed with no signal
// at both addresses; a 10 second reply uses the kept copy and shows "A new version is ready"; a vendor page and an unknown vendor
// address are never controlled; the old (24 November) shell with the worker files beside it gives no worker; the new shell without the
// files still works, with no worker. (Based on the reviewer's probe in /tmp/rv/probe.)
// The stand-in's certificate is trusted by its own key (never "ignore certificate errors", which also switches the browser's cache
// off), so a repeat open can be seen to get "not modified". Every step waits for the thing it is about, not for a fixed time.
const { chromium } = require('playwright');
const https = require('https'), fs = require('fs'), path = require('path'), os = require('os');
const { execFileSync } = require('child_process');
const crypto = require('crypto');
const ROOT = path.join(__dirname, '..', '..');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
// wait until the stand-in (this process) has seen something; the page's own things are waited for with waitForFunction
const until = async (fn, ms) => { const end = Date.now() + (ms || 15000); while (!fn()) { if (Date.now() > end) return false; await new Promise(r => setTimeout(r, 50)); } return true; };
const NEW_SHELL = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
let OLD_SHELL = ''; try { OLD_SHELL = execFileSync('git', ['-C', ROOT, 'show', 'c97778e:portal/index.html'], { encoding: 'utf8' }); } catch (_) { }
if (!OLD_SHELL || /serviceWorker/.test(OLD_SHELL)) OLD_SHELL = NEW_SHELL.replace(/  \/\/ 060 \(Tim, 7 December 2026\)[\s\S]*?\n  }\n/, '');   // the shell as it was before 060
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'pwr-'));
execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1', '-subj', '/CN=stand-in', '-keyout', path.join(tmp, 'k.pem'), '-out', path.join(tmp, 'c.pem'),
  '-addext', 'subjectAltName=DNS:packages.dunnerstunner.co.nz,DNS:portal.dunnerstunner.co.nz,DNS:cdn.jsdelivr.net'], { stdio: 'ignore' });
const S = { down: 0, ver: 1, delay: 0, copy: 1, oldShell: 0, hits: [], unchanged: [] };
const send = (res, status, type, body) => { res.writeHead(status, { 'Content-Type': type, 'Access-Control-Allow-Origin': '*', 'ETag': '"v' + S.ver + '"', 'Last-Modified': new Date(Date.UTC(2026, 11, S.ver)).toUTCString(), 'Cache-Control': 'max-age=600' }); res.end(body); };
const file = (res, f) => send(res, 200, f.endsWith('.js') ? 'application/javascript; charset=utf-8' : f.endsWith('.png') ? 'image/png' : 'application/manifest+json', fs.readFileSync(f));
const server = https.createServer({ key: fs.readFileSync(path.join(tmp, 'k.pem')), cert: fs.readFileSync(path.join(tmp, 'c.pem')) }, (req, res) => {
  const host = (req.headers.host || '').split(':')[0], p = new URL(req.url, 'https://' + host).pathname;
  S.hits.push(req.method + ' ' + host + p); if (process.env.PWR_DEBUG) console.error(S.ver, req.method, host + p, req.headers['sec-fetch-mode'], 'inm=' + (req.headers['if-none-match'] || ''), 'cc=' + (req.headers['cache-control'] || ''), 'sw=' + (req.headers['service-worker'] || ''));
  if (S.down) return req.socket.destroy();
  // as GitHub Pages does: a repeat ask with the version the browser already holds gets "not modified"
  if (req.headers['if-none-match'] === '"v' + S.ver + '"' && !(S.delay && p.endsWith('portal.js'))) { S.unchanged.push(host + p); res.writeHead(304, { 'ETag': '"v' + S.ver + '"', 'Access-Control-Allow-Origin': '*', 'Cache-Control': 'max-age=600' }); return res.end(); }
  setTimeout(() => {
    if (host === 'cdn.jsdelivr.net') return send(res, 200, 'application/javascript; charset=utf-8', 'window.supabase={createClient(){return{}}};');
    if (host === 'packages.dunnerstunner.co.nz') {
      if (p === '/onboarding/portal.js') return send(res, 200, 'application/javascript; charset=utf-8', `document.body.insertAdjacentHTML('beforeend','<p id="ver">PORTAL v${S.ver}</p>');`);
      if (p === '/catalogue.js') return send(res, 200, 'application/javascript; charset=utf-8', '/* catalogue */');
      if (/^\/onboarding\/assets\/fonts\//.test(p)) return send(res, 200, 'font/woff2', 'x');
      if (p === '/onboarding/') return send(res, 200, 'text/html; charset=utf-8', '<!doctype html><title>Vendor</title><body><p id="vendor">VENDOR PAGE</p></body>');
      if (p === '/portal/') return send(res, 200, 'text/html; charset=utf-8', NEW_SHELL);
      const f = path.join(ROOT, 'portal', p.replace(/^\/portal\//, ''));
      if (p.startsWith('/portal/') && p !== '/portal/index.html' && fs.existsSync(f) && fs.statSync(f).isFile()) return file(res, f);
      return send(res, 404, 'text/html; charset=utf-8', NEW_SHELL);   // the site's not-found page is the shell
    }
    if (host === 'portal.dunnerstunner.co.nz') {
      const sh = S.oldShell ? OLD_SHELL : NEW_SHELL;
      if (p === '/' || p === '/index.html') return send(res, 200, 'text/html; charset=utf-8', sh);
      const f = path.join(ROOT, 'portal', p.slice(1));
      if (S.copy && fs.existsSync(f) && fs.statSync(f).isFile()) return file(res, f);
      return send(res, 404, 'text/html; charset=utf-8', sh);
    }
    send(res, 404, 'text/plain', 'no');
  }, p.endsWith('portal.js') ? S.delay : 0);
});
(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r)); const port = server.address().port;
  // the stand-in is on this machine: no proxy for the browser
  const env = Object.assign({}, process.env); ['HTTPS_PROXY', 'HTTP_PROXY', 'https_proxy', 'http_proxy', 'ALL_PROXY', 'all_proxy'].forEach(k => { delete env[k]; });
  const spki = crypto.createHash('sha256').update(new crypto.X509Certificate(fs.readFileSync(path.join(tmp, 'c.pem'))).publicKey.export({ type: 'spki', format: 'der' })).digest('base64');
  const b = await chromium.launch({ env, args: [`--host-resolver-rules=MAP packages.dunnerstunner.co.nz 127.0.0.1:${port}, MAP portal.dunnerstunner.co.nz 127.0.0.1:${port}, MAP cdn.jsdelivr.net 127.0.0.1:${port}`, `--ignore-certificate-errors-spki-list=${spki}`, '--no-proxy-server'] });
  const look = p => p.evaluate(async () => ({ ver: (document.getElementById('ver') || {}).textContent || null, bar: !!document.getElementById('swNew'), ctrl: !!(navigator.serviceWorker && navigator.serviceWorker.controller),
    regs: navigator.serviceWorker ? (await navigator.serviceWorker.getRegistrations()).map(r => r.scope) : [], manifest: !!document.querySelector('link[rel="manifest"]'),
    kept: (await caches.has('portal-v1')) ? (await (await caches.open('portal-v1')).keys()).map(r => r.url) : [] })).catch(e => ({ err: e.message }));
  // the script of that build has run; with a worker, also that it looks after the page
  const shows = (p, v, ms) => p.waitForFunction(v => (document.getElementById('ver') || {}).textContent === 'PORTAL v' + v, v, { timeout: ms || 15000 }).catch(() => { });
  const controlled = p => p.waitForFunction(() => !!navigator.serviceWorker.controller, null, { timeout: 15000 }).catch(() => { });
  const P = 'https://packages.dunnerstunner.co.nz/portal/', Q = 'https://portal.dunnerstunner.co.nz/';
  const hitsOf = re => S.hits.filter(h => re.test(h)).length;
  try {
    let ctx = await b.newContext({ viewport: { width: 390, height: 844 } });
    let p = await ctx.newPage();
    // 1. first open: the worker installs and keeps what the portal needs to start
    S.hits = []; await p.goto(P); await shows(p, 1); await controlled(p);   // it takes the page over only once everything is kept
    out.first = await look(p); out.scriptHitsFirstOpen = hitsOf(/^GET packages\.dunnerstunner\.co\.nz\/onboarding\/portal\.js$/);
    const k = out.first.kept || [];
    expect(out.first.ver === 'PORTAL v1' && out.first.regs.includes(P) && out.first.manifest, '1: the portal opens and registers its worker: ' + JSON.stringify(out.first));
    for (const u of [P, P + 'manifest.webmanifest', P + 'icon-192.png', P + 'icon-512.png', P + 'icon-maskable-192.png', P + 'icon-maskable-512.png', 'https://packages.dunnerstunner.co.nz/onboarding/portal.js', 'https://packages.dunnerstunner.co.nz/catalogue.js', 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js'])
      expect(k.includes(u), '1: kept at install: ' + u);
    S.unchanged = []; await p.reload(); await shows(p, 1);
    const same = () => S.unchanged.includes('packages.dunnerstunner.co.nz/onboarding/portal.js');
    await until(same); out.second = await look(p); out.notModified = S.unchanged.slice();
    expect(out.second.ctrl && out.second.ver === 'PORTAL v1', '1: the next open is controlled by the worker');
    expect(same(), '1: the next open asks the server, and an unchanged build is answered "not modified": ' + JSON.stringify(out.notModified));
    // 2. a new build, a normal open with signal: the newest (even with GitHub's 10 minute cache time)
    S.ver = 2; await p.reload(); await shows(p, 2); out.newBuild = await look(p);
    expect(out.newBuild.ver === 'PORTAL v2' && !out.newBuild.bar, '2: a new build shows on the next open with signal: ' + out.newBuild.ver);
    // 3. no signal: opened from closed, at a deep address
    S.down = 1; await p.close(); p = await ctx.newPage(); await p.goto(P + 'leads/new').catch(e => (out.offlineErr = e.message)); await shows(p, 2);
    out.offline = await look(p);
    expect(out.offline.ver === 'PORTAL v2' && out.offline.ctrl, '3: opened from closed with no signal, the kept build: ' + JSON.stringify(out.offline));
    // 4. a very slow reply (10 seconds): the kept copy opens, then "A new version is ready"; the next open has the newest
    S.down = 0; S.ver = 3; S.delay = 10000; await p.reload().catch(() => { }); await shows(p, 2, 20000); out.slowKept = await look(p);
    await p.waitForSelector('#swNew', { timeout: 20000 }).catch(() => { }); out.slowTold = await look(p);
    expect(out.slowKept.ver === 'PORTAL v2', '4: slow: the kept copy opened: ' + out.slowKept.ver);
    expect(out.slowTold.bar, '4: slow: "A new version is ready" once the newest arrived');
    S.delay = 0; await p.reload(); await shows(p, 3); out.slowNext = await look(p);
    expect(out.slowNext.ver === 'PORTAL v3' && !out.slowNext.bar, '4: the next open has the newest: ' + out.slowNext.ver);
    // 5. the vendors' page and an unknown vendor address, in the same browser: never controlled
    await p.goto('https://packages.dunnerstunner.co.nz/onboarding/'); out.vendor = await look(p);
    await p.goto('https://packages.dunnerstunner.co.nz/onboarding/no-such'); out.vendor404 = await look(p);
    expect(!out.vendor.ctrl && !out.vendor.manifest && !out.vendor404.ctrl && !out.vendor404.manifest, '5: vendor pages never controlled, no app label: ' + JSON.stringify([out.vendor.ctrl, out.vendor404.ctrl]));
    await ctx.close();
    // 6. the portal address with the new shell and the files copied: installs, and opens with no signal (a browser of its own: the two
    // addresses share a site, so the browser's cache would hand it the script it already holds)
    ctx = await b.newContext({ viewport: { width: 390, height: 844 } }); p = await ctx.newPage();
    S.ver = 4; await p.goto(Q); await shows(p, 4); await controlled(p); await p.reload(); await shows(p, 4); out.portalHost = await look(p);
    expect(out.portalHost.ver === 'PORTAL v4' && out.portalHost.ctrl && out.portalHost.regs.includes(Q), '6: the portal address installs its worker: ' + JSON.stringify(out.portalHost));
    S.down = 1; await p.close(); p = await ctx.newPage(); await p.goto(Q + 'leads').catch(() => { }); await shows(p, 4); out.portalHostOffline = await look(p);
    expect(out.portalHostOffline.ver === 'PORTAL v4' && out.portalHostOffline.ctrl, '6: the portal address opens with no signal');
    S.down = 0; await ctx.close();
    // 7. as the portal address is today: the old shell, with the worker files copied beside it: no worker, nothing changes
    let c2 = await b.newContext(); p = await c2.newPage(); S.copy = 1; S.oldShell = 1;
    await p.goto(Q); await shows(p, 4); out.oldShellCopied = await look(p);
    expect(out.oldShellCopied.ver === 'PORTAL v4' && !out.oldShellCopied.ctrl && !out.oldShellCopied.regs.length && !out.oldShellCopied.manifest, '7: the old shell with the files beside it: no worker: ' + JSON.stringify(out.oldShellCopied));
    await c2.close();
    // 8. the new shell without the files: the portal still works, with no worker (looked at once the shell's own ask for the helper is answered)
    c2 = await b.newContext(); p = await c2.newPage(); S.copy = 0; S.oldShell = 0;
    const asked = p.waitForResponse(r => /\/sw\.js$/.test(r.url()), { timeout: 15000 }).catch(() => null);
    await p.goto(Q); await shows(p, 4); out.helperAsk = ((await asked) || { status: () => null }).status(); out.newShellNoFiles = await look(p);
    expect(out.helperAsk === 404 && out.newShellNoFiles.ver === 'PORTAL v4' && !out.newShellNoFiles.ctrl && !out.newShellNoFiles.regs.length, '8: the new shell without the files works, with no worker: ' + JSON.stringify([out.helperAsk, out.newShellNoFiles]));
    await c2.close();
    // 9. Share to Portal: what the phone's Share button posts is kept on the phone, and the portal opens on its page, with signal and without.
    // Nothing posted reaches the site; another page's post is left alone. (The manifest names the same address and boxes.)
    const mf = JSON.parse(fs.readFileSync(path.join(ROOT, 'portal', 'manifest.webmanifest'), 'utf8')).share_target;
    c2 = await b.newContext(); p = await c2.newPage(); S.copy = 1; await p.goto(Q); await shows(p, 4); await controlled(p);
    const share = (words, pics, to) => p.evaluate(([m, words, pics, to]) => { const f = document.createElement('form'); f.method = m.method; f.enctype = m.enctype; f.action = to || new URL(m.action, location.origin + '/').href;
      Object.entries(words).forEach(([k, v]) => { const i = document.createElement('textarea'); i.name = m.params[k]; i.value = v; f.appendChild(i); }); const d = new DataTransfer(); for (let i = 0; i < pics; i++) d.items.add(new File(['picture ' + i], `p${i}.jpg`, { type: 'image/jpeg' })); const i = document.createElement('input'); i.type = 'file'; i.multiple = true; i.name = m.params.files[0].name; i.files = d.files; f.appendChild(i); document.body.appendChild(f); f.submit(); }, [mf, words, pics, to]);
    const held = () => p.evaluate(() => new Promise(ok => { const r = indexedDB.open('mre-share', 1); r.onsuccess = () => { const t = r.result.transaction(['shares', 'files']), a = t.objectStore('shares').getAll(), c = t.objectStore('files').getAll(); t.oncomplete = async () => { const files = []; for (const f of c.result) files.push([f.key, f.share, f.name, f.type, await f.file.text(), f.id]); r.result.close(); ok({ shares: a.result, files }); }; }; }));
    const opened = () => p.waitForURL(/\/share\/[0-9a-f-]{36}$/, { timeout: 15000 }).then(() => p.url().split('/').pop());
    S.hits = []; await share({ title: 'A home', text: 'Look https://listings.example/1', url: '' }, 0); let key = await opened(); await shows(p, 4); let H = await held();
    expect(H.shares.length === 1 && H.shares[0].key === key && H.shares[0].text === 'Look https://listings.example/1' && !H.files.length, '9: a link is kept and its page opens: ' + JSON.stringify(H));
    S.down = 1; await share({ title: '', text: '', url: '' }, 3); await p.waitForURL(u => !u.href.endsWith(key), { timeout: 15000 }); key = await opened(); await shows(p, 4); H = await held(); out.shared = H.files.length;
    expect(H.shares.length === 2 && H.files.length === 3 && H.files.every((f, i) => f[0] === `${key}:00${i}` && f[1] === key && f[2] === `p${i}.jpg` && f[3] === 'image/jpeg' && f[4] === 'picture ' + i && /^[0-9a-f-]{36}$/.test(f[5])) && new Set(H.files.map(f => f[5])).size === 3, '9: photos too, with no signal: ' + JSON.stringify(H)); S.down = 0;
    expect(!S.hits.some(h => /^POST/.test(h)), '9: nothing shared goes to the site'); await p.reload(); await shows(p, 4); expect((await held()).shares.length === 2, '9: opening it again shares nothing twice');
    // thirty waiting is the most it holds, and it says so rather than letting one go
    await p.evaluate(() => new Promise(ok => { const r = indexedDB.open('mre-share', 1); r.onsuccess = () => { const t = r.result.transaction('shares', 'readwrite'); for (let i = 0; i < 28; i++) t.objectStore('shares').put({ key: 'k' + i, at: '2026-12-30T00:00:00Z' }); t.oncomplete = () => { r.result.close(); ok(); }; }; }));
    await share({ title: '', text: 'https://listings.example/31', url: '' }, 1); await p.waitForURL(/\/share\/full$/, { timeout: 15000 }); await shows(p, 4); H = await held(); expect(H.shares.length === 30 && H.files.length === 3, '9: the thirty-first is not kept, and none is lost: ' + H.shares.length);
    await share({ title: 'x', text: '', url: '' }, 0, Q + 'other'); await until(() => S.hits.some(h => /^POST .*\/other$/.test(h))); expect(S.hits.some(h => /^POST .*\/other$/.test(h)), '9: any other post is left alone'); await c2.close();
  } catch (e) { errs.push('crashed: ' + e.message); }
  await b.close(); server.close(); try { fs.rmSync(tmp, { recursive: true, force: true }); } catch (_) { }
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
