// 060: Works with no signal: pictures of the new views for a by-eye check, at 390 x 844, light and dark, against the mock database with
// invented people only. Written to /tmp/shots2 (or SHOTS_DIR): quick capture after a save with no signal, the kept captures line and
// its fold on the Leads list, a capture that needs his tap, a screenshot kept because the place is a property file, Home opened with no
// signal, and a page that needs signal. The test fails only on sideways scroll or a view that does not appear.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const OUT = process.env.SHOTS_DIR || '/tmp/shots2'; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const png = fs.existsSync(path.join(ROOT, 'portal', 'icon-192.png')) ? fs.readFileSync(path.join(ROOT, 'portal', 'icon-192.png')) : Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' }), prop('PW', '5 Weak Road, Kenmure, Dunedin')], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [], crm_contacts: [], property_notes: [], property_documents: [] });
const FAKE_ONLINE = () => { const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } }); };
const wait = (p, ms) => p.waitForTimeout(ms || 700);
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  for (const scheme of ['light', 'dark']) {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.addInitScript(FAKE_ONLINE);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    const go = async (a, ms) => { await p.goto(PB + a); await wait(p, ms || 1200); };
    const snap = async name => {
      await p.addStyleTag({ content: '#pNav{display:none !important}' });
      const side = await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
      expect(!side, `${scheme} ${name}: sideways scroll`);
      await p.screenshot({ path: path.join(OUT, `${name}-${scheme}.png`) });
    };
    const offline = async on => { await p.evaluate(o => { if (o) { localStorage.setItem('fakeOffline', '1'); localStorage.setItem('mockOffline', '1'); window.dispatchEvent(new Event('offline')); } else { localStorage.removeItem('fakeOffline'); localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); } }, on); await wait(p, 400); };
    const capture = async (place, notes, shot) => { await p.fill('#ldPlace', place); await p.fill('#ldNotes', notes); if (shot) await p.setInputFiles('#ldShot', { name: 'post.png', mimeType: 'image/png', buffer: png }); await p.click('#ldSave'); await wait(p, 1200); };
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
    await go('', 1500);
    // 1. quick capture just after a save with no signal
    await go('leads'); await offline(true); await p.click('#ldList a[data-plink="leads/new"]'); await wait(p, 1200);
    await capture('21 Signal Street, Kenmure, Dunedin', 'Seen on a Facebook group, wants to sell before winter');
    await capture('5 Weak Rd, Kenmure, Dunedin', 'Letterbox drop reply');
    await capture('3 Example Road, Pine Hill, Dunedin', 'Sign spotted', true);
    expect(!!(await p.$('[data-capbox] .cap-box')), 'kept line missing on quick capture'); await p.evaluate(() => window.scrollTo(0, 0)); await snap('1-quick-capture-after-offline-save');
    // 2. the Leads list with the line and the fold open, still with no signal
    await go('leads'); await p.evaluate(() => { const f = document.querySelector('[data-capbox] details.cap-fold'); if (f) f.open = true; }); await wait(p, 200);
    expect(!!(await p.$('[data-capbox] .cap-list li')), 'fold missing on Leads'); await snap('2-leads-kept-fold');
    // 3. back online: one saves, one needs his tap, one keeps its screenshot (a property file)
    await offline(false); await wait(p, 3500); await go('leads', 1800);
    expect(!!(await p.$('[data-cap-same]')), '"Needs your tap" missing'); await snap('3-needs-your-tap-and-file-screenshot');
    // 4. Home opened from closed with no signal
    await p.evaluate(() => { localStorage.setItem('fakeOffline', '1'); localStorage.setItem('mockOffline', '1'); });
    await go('', 2000); expect(!!(await p.$('#offBar')), 'No signal line missing on Home'); await snap('4-home-opened-offline');
    // 5. a page that needs signal
    await go('properties', 1500); expect(!!(await p.$('#pNeedsSignal')), 'needs-signal page missing'); await snap('5-needs-signal');
    // 6. the sign-in page with no signal and no sign-in on the phone
    await p.evaluate(() => localStorage.removeItem('mocksession')); await go('', 1500); expect(!!(await p.$('#loginOff')), 'sign-in needs-signal line missing'); await snap('6-sign-in-no-signal');
    await ctx.close();
  }
  await b.close();
  if (errs.length) { console.log(JSON.stringify({ errs }, null, 1)); process.exit(1); }
  console.log(JSON.stringify({ pictures: OUT, errs }, null, 1));
})();
