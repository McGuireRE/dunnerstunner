// What the portal security tests share (lock-*.test.js, sign-in-code.test.js, quiet-security.test.js): the three pages served as they are live
// (the portal shell, the onboarding page, the Quiet List's page), the mock database, invented sample data only, and a clock the test can move.
// (Named without .test, so run-all.js doesn't run it.)
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), read = (...a) => fs.readFileSync(path.join(ROOT, ...a), 'utf8');
const F = { html: read('onboarding', 'index.html'), bundle: read('onboarding', 'portal.js'), shell: read('portal', 'index.html'), cat: read('catalogue.js'), mock: read('onboarding', 'tests', 'mock.js'), quiet: read('quiet', 'index.html'), ql: read('quiet', 'ql.js'), lock: read('onboarding', 'src', 'lock-core.js') };
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', ON = PK + '/onboarding/', QL = PK + '/quiet/', AGENT = 'agent-test@example.com', VENDOR = 'vendor@example.com';
const now = new Date().toISOString();
const prop = (id, address, stage) => ({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage, stage_at: now, created_at: now, updated_at: now });
const seed = () => ({
  properties: [prop('P1', '12 Sample Hill Road, Dunedin', 'live'), prop('P2', '3 Sample Street, Dunedin', 'questionnaire')],
  property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Vera Sample', pref_name: 'Vee', email: VENDOR, phone: '021 000 0000', user_id: 'v-1', role: 'owner', source: 'agreement', name_from: 'agreement' }],
  agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '12 Sample Hill Road, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: now, updated_at: now, signed_at: now, countersigned_at: now }],
  agreement_people: [{ id: 'AP1', agreement_id: 'A1', position: 1, legal_name: 'Vera Sample', pref_name: 'Vee', email: VENDOR, phone: '021 000 0000', user_id: 'v-1', signed_at: now }],
  agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_offers: [], appraisal_views: [],
  property_forms: [{ id: 'F2', agreement_id: 'A1', property_id: 'P1', kind: 'vendor_declaration', status: 'signed', signed_at: now, countersigned_at: null, data: { answers: {} }, agent_data: {}, created_at: now, updated_at: now },
    { id: 'F3', agreement_id: 'A1', property_id: 'P1', kind: 'healthy_homes', status: 'ready', data: {}, agent_data: {}, created_at: now, updated_at: now }],
  form_signatures: [{ id: 'FS1', form_id: 'F2', person_id: 'AP1', signed_at: now, image: '' }],
  property_inspections: [{ id: 'I1', property_id: 'P1', status: 'in_progress', facts: {}, declaration: {}, notes: {}, photos: [], stamps: {}, applied: {}, conflicts: {}, resolved: {}, sent_form_id: null, sent_at: null, created_by: AGENT, started_at: now, finished_at: null, created_at: now, updated_at: now }],
  record_shelf: [], crm_contacts: [], property_notes: [], property_documents: [], leads: [],
});
// the code set up on two sample devices, as the auth server holds them
const factors = n => [{ id: 'fac-a', user_id: 'agent-1', friendly_name: 'First device', factor_type: 'totp', status: 'verified', created_at: '2026-01-05T00:00:00Z', code: '111111' }, { id: 'fac-b', user_id: 'agent-1', friendly_name: 'Second device', factor_type: 'totp', status: 'verified', created_at: '2026-01-05T00:05:00Z', code: '222222' }].slice(0, n == null ? 2 : n);
// In every page: Date.now() moved on by localStorage.shift (minutes), shared by every tab, as a clock is; navigator.onLine as the test says; and a
// look at every frame drawn: anything of Tim's on the screen while his device should be covered is noted (window.__leaks)
const INIT = () => {
  const d0 = Date.now.bind(Date); Date.now = () => { let m = 0; try { m = +localStorage.getItem('shift') || 0; } catch (_) { } return d0() + Math.round(m * 60000); };
  const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } });
  window.__leaks = []; const T = /Sample (Hill|Street)|Vera Sample|Morning, Tim|Afternoon, Tim|Evening, Tim/;
  const look = () => { try { if (localStorage.getItem('watchLeaks') === '1') { const m = document.querySelector('#main, #app'), c = document.querySelector('#lkCover'); if (m && T.test(m.textContent) && !(c && c.matches(':modal'))) window.__leaks.push(m.textContent.replace(/\s+/g, ' ').slice(0, 80)); } } catch (_) { } requestAnimationFrame(look); };
  requestAnimationFrame(look);
};
module.exports = async function rig(run) {
  const b = await chromium.launch(), errs = [], out = {};
  const expect = (c, m) => { if (!c) errs.push(m); };
  const wait = (p, ms) => p.waitForTimeout(ms || 400);
  const mk = async o => {
    o = o || {}; const w = o.w || 390;
    const ctx = await b.newContext({ viewport: { width: w, height: o.h || 844 }, colorScheme: o.scheme || 'light', hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: o.dsf || 1, permissions: ['clipboard-read', 'clipboard-write'] }); ctx.setDefaultTimeout(8000);
    const js = body => r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body });
    await ctx.route('https://cdn.jsdelivr.net/**', js(F.mock)); await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.g*.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: F.shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: F.shell }));
    await ctx.route(PK + '/onboarding/', r => r.fulfill({ contentType: 'text/html', body: F.html })); await ctx.route(PK + '/onboarding/?*', r => r.fulfill({ contentType: 'text/html', body: F.html }));
    await ctx.route(PK + '/quiet/', r => r.fulfill({ contentType: 'text/html', body: F.quiet })); await ctx.route(PK + '/quiet/ql.js', js(F.ql));
    await ctx.route(PK + '/onboarding/src/lock-core.js', js(F.lock)); await ctx.route(PK + '/onboarding/portal.js*', js(F.bundle)); await ctx.route(PK + '/catalogue.js*', js(F.cat));
    if (o.realFonts) await ctx.route(PK + '/onboarding/assets/fonts/*', r => { const f = path.join(ROOT, 'onboarding', 'assets', 'fonts', path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) ? r.fulfill({ contentType: 'font/woff2', headers: { 'Access-Control-Allow-Origin': '*' }, body: fs.readFileSync(f) }) : r.fulfill({ status: 404 }); });
    await ctx.addInitScript(INIT);
    ctx.answer = true; ctx.asked = [];
    ctx.on('page', p => { p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found|service ?worker/i.test(m.text()) && !(ctx.quietErr && ctx.quietErr.test(m.text()))) errs.push('console: ' + m.text().slice(0, 300)); });
      p.on('dialog', async d => { ctx.asked.push(d.message()); if (ctx.onDialog) await ctx.onDialog(d); if (ctx.answer) await d.accept().catch(() => null); else await d.dismiss().catch(() => null); }); });
    return ctx;
  };
  const S = { b, errs, out, expect, wait, mk, PK, PB, ON, QL, AGENT, VENDOR, seed, factors, now };
  // sign in as Tim (or a vendor), with whatever else the test wants in this device's storage. opt.offer: the lock is offered, as on the real page
  S.signIn = async (p, opt) => {
    opt = opt || {}; await p.goto(PK + '/robots.txt').catch(() => null);
    await p.evaluate(([s, o, AGENT]) => { localStorage.clear(); sessionStorage.clear(); const set = (k, v) => localStorage.setItem(k, typeof v === 'string' ? v : JSON.stringify(v));
      set('mockAgents', [AGENT]); if (!o.out) set('mocksession', Object.assign({ user: { id: o.vendor ? 'v-1' : 'agent-1', email: o.vendor || AGENT } }, o.session || {})); set('mockdb', s); if (o.offer) set('mockLockOffer', '1'); Object.entries(o.also || {}).forEach(([k, v]) => set(k, v)); }, [opt.seed || seed(), opt, AGENT]);
  };
  S.ls = (p, k) => p.evaluate(k => localStorage.getItem(k), k);
  S.set = (p, o) => p.evaluate(o => Object.entries(o).forEach(([k, v]) => v == null ? localStorage.removeItem(k) : localStorage.setItem(k, typeof v === 'string' ? v : JSON.stringify(v))), o);
  S.db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  S.pane = p => p.evaluate(() => { const d = document.querySelector('#lkCover'); return d && d.matches(':modal') ? document.querySelector('#lkPane').dataset.pane : ''; });
  S.until = async (p, f, arg, ms) => { try { await p.waitForFunction(f, arg, { timeout: ms || 6000 }); return true; } catch (_) { return false; } };
  S.pin = async (p, n) => { for (const c of n) await p.click(`#lkCover [data-lk-n="${c}"]`); };
  // a device with the lock already set (PIN 482615), its settings made by the page's own code
  S.lockSet = async (p, opt) => { opt = opt || {}; await p.evaluate(async o => { const C = window.MRELOCK.core, salt = C.unb('c2FtcGxlc2FsdHNhbXBsZQ=='); const h = await C.pinHash('482615', salt, 600000); localStorage.setItem('mreLock', JSON.stringify({ v: 1, who: o.who, salt: C.b64(salt), hash: C.b64(h), iter: 600000, made: '', cred: null })); localStorage.setItem('mreLockAt', String(Date.now())); }, { who: AGENT }); await p.reload(); await wait(p, opt.ms || 900); };
  // the clock moves on by so many minutes, and the page notices (as it does on its own every few seconds, on waking, and at the next touch)
  S.pass = async (p, min) => { await p.evaluate(m => { localStorage.setItem('shift', String((+localStorage.getItem('shift') || 0) + m)); window.dispatchEvent(new Event('focus')); }, min); await wait(p, 150); };
  S.text = (p, sel) => p.evaluate(s => { const e = document.querySelector(s); return e ? e.textContent.replace(/\s+/g, ' ').trim() : ''; }, sel);
  S.side = p => p.evaluate(() => { const d = document.querySelector('#lkCover'); return Math.max(document.documentElement.scrollWidth, d ? d.scrollWidth : 0) > window.innerWidth; });
  // a virtual fingerprint reader (Chrome's own, through its debugging protocol)
  S.finger = async (ctx, p, ok) => { const c = await ctx.newCDPSession(p); await c.send('WebAuthn.enable'); const { authenticatorId } = await c.send('WebAuthn.addVirtualAuthenticator', { options: { protocol: 'ctap2', transport: 'internal', hasResidentKey: true, hasUserVerification: true, isUserVerified: ok !== false, automaticPresenceSimulation: true } });
    return { verified: v => c.send('WebAuthn.setUserVerified', { authenticatorId, isUserVerified: v }), creds: async () => (await c.send('WebAuthn.getCredentials', { authenticatorId })).credentials, clear: () => c.send('WebAuthn.clearCredentials', { authenticatorId }), c }; };
  const step = async (name, f) => { try { await f(); } catch (e) { errs.push(name + ': ' + String(e && e.stack || e).split('\n').slice(0, 3).join(' | ')); } };
  try { await run(S, step); } finally { await b.close(); }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
};
