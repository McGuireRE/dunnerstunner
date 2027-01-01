// What the Diary's browser tests share (109): the built portal at 390 px against the mock database, with made-up people and places only.
// Not a test itself: diary.test.js, diary-no-signal.test.js and diary-account.test.js use it.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), rd = f => fs.readFileSync(f, 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com';
// Jo owns 12 Example Street; Ari (a name with HTML in it) is a buyer lead; 14 Example Street is another file
const ID = { JO: '11111111-1111-4111-8111-111111111111', ARI: '22222222-2222-4222-8222-222222222222', P12: '33333333-3333-4333-8333-333333333333', P14: '44444444-4444-4444-8444-444444444444', LEAD: '55555555-5555-4555-8555-555555555555', OLD: '66666666-6666-4666-8666-666666666666' };
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
function seed(now) {
  const t = new Date(now || Date.now()).toISOString(), old = new Date(Date.parse(t) - 9 * 864e5).toISOString();
  const prop = (id, address, stage) => ({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage, stage_at: t, created_at: t, updated_at: t });
  const who = (id, display_name) => ({ id, display_name, relationship: 'contact', status: 'active', created_at: t, updated_at: t });
  return { properties: [prop(ID.P12, '12 Example Street, Testville', 'live'), prop(ID.P14, '14 Example Street, Testville', 'appraisal')],
    property_people: [{ id: 'PP1', property_id: ID.P12, contact_id: ID.JO, legal_name: 'Jo Sample', role: 'owner', position: 1 }], crm_contacts: [who(ID.JO, 'Jo Sample'), who(ID.ARI, 'Ari <b>Example</b>')],
    person_links: [{ id: 'PL1', source: 'property_people', source_id: 'PP1', contact_id: ID.JO, property_id: ID.P12, role: 'owner', matched_by: 'tim', doubt: null, doubt_contact_id: null, resolved_at: null, created_at: t, updated_at: t }],
    leads: [{ id: ID.LEAD, kind: 'buyer', status: 'open', place: 'Wattle Bay', contact_id: ID.ARI, created_at: t, updated_at: t }], lead_people: [{ id: 'LP1', lead_id: ID.LEAD, contact_id: ID.ARI, part: 'buyer', connect_first: true, created_at: t }],
    // a touch from before the diary
    crm_communications: [{ id: ID.OLD, channel: 'letter', direction: 'out', occurred_at: old, summary: 'Golden letter sent', source: 'lead', pre_diary: true, created_at: old }],
    crm_communication_links: [{ id: 'K1', communication_id: ID.OLD, contact_id: ID.JO, property_id: null, lead_id: null, role: 'about' }],
    agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [],
    appraisal_views: [], record_shelf: [], property_notes: [], property_documents: [] };
}
// navigator.onLine as the test says (fakeOffline): the page still loads from the test's routes while it believes it has no signal
const FAKE_ONLINE = () => { const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } }); };
async function kit(b, errs, o) {
  o = o || {};
  const bundle = rd(path.join(__dirname, '..', 'portal.js')), shell = rd(path.join(ROOT, 'portal', 'index.html')), cat = rd(path.join(ROOT, 'catalogue.js')), mock = rd(path.join(__dirname, 'mock.js'));
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, hasTouch: true, isMobile: true, colorScheme: o.scheme || 'light' }); ctx.setDefaultTimeout(8000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
  await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  await ctx.addInitScript(FAKE_ONLINE);
  if (o.noIdb) await ctx.addInitScript(() => { Object.defineProperty(window, 'indexedDB', { configurable: true, get() { throw new Error('IndexedDB is blocked here'); } }); });
  const p = await ctx.newPage(); return Object.assign(helpers(p, errs, PB, o), { ctx, p });
}
function helpers(p, errs, base, o) {
  const k = { answer: true, asked: [] }, wait = ms => p.waitForTimeout(ms || 600);
  p.on('pageerror', e => errs.push('page: ' + e.message));
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found|ServiceWorker|service worker/i.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
  p.on('dialog', d => { k.asked.push(d.message()); return k.answer ? d.accept() : d.dismiss(); });
  const set = L => p.evaluate(x => { Object.entries(x).forEach(([a, v]) => v == null ? localStorage.removeItem(a) : localStorage.setItem(a, typeof v === 'string' ? v : JSON.stringify(v))); }, L);
  return Object.assign(k, { wait, set,
    as: email => set({ mockAgents: [email], mocksession: { user: { id: 'agent-' + email, email } } }),
    async signIn(s) { await p.goto(base); await p.evaluate(() => localStorage.clear()); await set({ mockAgents: [AGENT], mocksession: { user: { id: 'agent-1', email: AGENT } }, mockdb: s || seed() }); },
    async go(a, ms) { await p.goto(base + a); await wait(ms || 1200); },
    db: () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))),
    kept: () => p.evaluate(() => new Promise(res => { try { const r = indexedDB.open('mre-capture', 1); r.onupgradeneeded = () => { if (!r.result.objectStoreNames.contains('captures')) r.result.createObjectStore('captures', { keyPath: 'key' }); }; r.onsuccess = () => { const q = r.result.transaction('captures').objectStore('captures').getAll(); q.onsuccess = () => { r.result.close(); res(q.result); }; q.onerror = () => res(null); }; r.onerror = () => res(null); } catch (_) { res(null); } })),
    rpc: (n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [n, a]),
    text: s => p.evaluate(s => { const e = document.querySelector(s); return e ? e.innerText.replace(/\s+/g, ' ').trim() : ''; }, s),
    side: () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth),
    where: () => p.evaluate(() => location.pathname.replace(/^\/portal\//, '') + location.search),
    // no signal, and signal again (the page's own online event)
    async signal(on) { await set({ fakeOffline: on ? null : '1', mockOffline: on ? null : '1' }); await p.evaluate(on => window.dispatchEvent(new Event(on ? 'online' : 'offline')), on); await wait(on ? 1200 : 200); },
    how: v => p.click(`#dyNew label:has(input[name="dyHow"][value="${v}"])`), when: v => p.click(`#dyNew label:has(input[name="dyWhen"][value="${v}"])`),
    tick: t => p.click(`.dy-tick:has(strong:has-text("${t}"))`),
    // a whole entry, from the page it is on: words, how, who, saved
    async write(words, how, ticks) { await p.fill('#dyWords', words); await k.how(how); await p.click('#dyNext'); await wait(500); for (const t of ticks || []) await k.tick(t); await p.click('#dySave'); await wait(1000); },
    async shot(n) { const hide = v => p.evaluate(v => { const e = document.getElementById('pNav'); if (e) e.style.visibility = v; }, v); await hide('hidden'); await p.screenshot({ path: path.join(__dirname, 'out', `diary_${n}_${(o || {}).scheme || 'light'}.png`), fullPage: true }); await hide(''); } });
}
module.exports = { chromium, kit, helpers, seed, ID, AGENT, png };
