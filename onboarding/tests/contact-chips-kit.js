// The set-up the contact chips browser tests share (101): the portal against the mock database at 390 px, invented people and streets only.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), rd = (...p) => fs.readFileSync(path.join(...p), 'utf8');
const bundle = rd(__dirname, '..', 'portal.js'), shell = rd(ROOT, 'portal', 'index.html'), cat = rd(ROOT, 'catalogue.js'), mock = rd(__dirname, 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com', now = new Date().toISOString();
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = o => Object.assign({ properties: [prop('P1', '3 Sample Rise, Kenmure', { stage: 'live' }), prop('PW', '5 Weak Road, Kenmure')], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [],
  email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [], crm_contacts: [], property_notes: [], property_documents: [] }, o || {});
module.exports = async (name, run) => {
  const errs = [], out = {}, b = await chromium.launch(), expect = (c, m) => { if (!c) errs.push(m); };
  const wait = (p, ms) => p.waitForTimeout(ms || 500);
  const mk = async o => { o = o || {};
    const ctx = await b.newContext({ viewport: { width: o.width || 390, height: 844 }, hasTouch: !o.width, isMobile: !o.width, colorScheme: o.dark ? 'dark' : 'light', timezoneId: 'Pacific/Auckland' }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock })); await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' })); await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell })); await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    // navigator.onLine as the test says, so a page can still open from the test's routes while it believes it has no signal
    await ctx.addInitScript(() => { const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } }); });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found|ServiceWorker|service worker/i.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    p._asked = []; p.on('dialog', d => { p._asked.push(d.message()); d.accept(); });
    await p.goto(PB); await p.evaluate(([s, ag, r]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); if (r) localStorage.setItem('metRun:' + ag, JSON.stringify(r)); }, [o.seed || seed(), AGENT, o.run || null]);
    return { ctx, p }; };
  const T = { expect, out, errs, mk, wait, seed, prop, AGENT,
    go: async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 900); }, db: p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))), at: p => p.evaluate(() => location.pathname.replace('/portal/', '')),
    text: (p, sel) => p.evaluate(s => { const e = document.querySelector(s); return e ? e.textContent.replace(/\s+/g, ' ').trim() : ''; }, sel), side: p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth),
    // tap a chip on a row (the row's list, the chip's words), and the chips tapped now
    chip: (p, list, word) => p.evaluate(([l, w]) => { const i = [...document.querySelectorAll(`[data-chipset="${l}"] .ichip input`)].find(x => x.value === w); if (!i) throw new Error('no chip ' + w); i.click(); }, [list, word]),
    chips: (p, list) => p.evaluate(l => [...document.querySelectorAll(`[data-chipset="${l}"] .ichip input`)].map(x => x.value), list), on: (p, list) => p.evaluate(l => [...document.querySelectorAll(`[data-chipset="${l}"] .ichip input:checked`)].map(x => x.value), list),
    // anything a finger taps on this page smaller than 44 px high, or with words cut
    small: (p, sel) => p.evaluate(s => [...document.querySelectorAll(s)].filter(e => e.offsetParent && e.getBoundingClientRect().height < 43.5).map(e => (e.textContent || e.id).trim().slice(0, 30) + ' ' + Math.round(e.getBoundingClientRect().height)), sel),
    kept: p => p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-capture', 1); r.onupgradeneeded = () => { if (!r.result.objectStoreNames.contains('captures')) r.result.createObjectStore('captures', { keyPath: 'key' }); }; r.onsuccess = () => { const q = r.result.transaction('captures').objectStore('captures').getAll(); q.onsuccess = () => res(q.result); }; })),
    noSignal: async (ctx, p, on) => { if (on) { await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await ctx.setOffline(true); } else { await p.evaluate(() => { localStorage.removeItem('mockOffline'); localStorage.removeItem('fakeOffline'); }); await ctx.setOffline(false); await p.evaluate(() => window.dispatchEvent(new Event('online'))); }   /* the mock's own switch first: the browser says online by itself, and a send before the mock agrees would count as one that failed */ await wait(p, 300); },
    pic: async (p, n) => { if (process.env.SHOTS) await p.screenshot({ path: path.join(process.env.SHOTS, n + '.png'), fullPage: true }); }, tagsOf: (d, cid) => (d.crm_contact_tags || []).filter(x => x.contact_id === cid).map(x => (d.crm_tags.find(t => t.id === x.tag_id) || {}).name).sort() };
  T.part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' threw: ' + (e.stack || e.message).split('\n').slice(0, 3).join(' | ')); } };
  await run(T); await b.close(); out.test = name; out.errs = errs; console.log(JSON.stringify(out, null, 1));
};
