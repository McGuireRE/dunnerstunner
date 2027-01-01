// The second way to find a Dunedin address (Tim, 15 Dec 2026): pictures of the public records card for a by-eye check, at 390 px wide,
// against the mock database with invented people only, from the real lookup core and the recorded council answers
// (files/council-fixtures.js, the 1 Wilkinson Street scenario). Written to /tmp/shots-lookup (or SHOTS_DIR), each cropped to the card
// or the part of the page that matters. The test fails only on sideways scroll or a view that does not appear; what the pictures look
// like is for a person to check.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const { makeFetch } = require('./files/council-fixtures.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const OUT = process.env.SHOTS_DIR || '/tmp/shots-lookup'; const out = { shots: [] }; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const norm = t => String(t || '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
const wait = (p, ms) => p.waitForTimeout(ms || 600);
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const expect = (c, m) => { if (!c) errs.push(m); };
  const core = await import(path.join(ROOT, 'fn', 'property_lookup_core.ts'));
  // the regional council's address finder not answering: the second way
  const down = (address, extra) => core.lookup(Object.assign({ address }, extra || {}), { fetch: makeFetch('dcc', { slow: ['OtagoAddress_Locator'] }), timeoutMs: 300 });
  const RESULTS = {
    [norm('1 Wilkinson Street, Liberton')]: await down('1 Wilkinson Street, Liberton'),
    [norm('20 Thames Street')]: await down('20 Thames Street'),
    [norm('10 Ardmore Street, Wanaka')]: await down('10 Ardmore Street, Wanaka'),
  };
  const b = await chromium.launch();
  const ctxFor = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true, deviceScaleFactor: process.env.SHOTS_DIR ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.route(PK + '/onboarding/', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    // nothing on the page ever talks to a council server
    await ctx.route(/arcgis|orc\.govt|dunedin\.govt/, r => { errs.push('the page asked a council server: ' + r.request().url()); r.abort(); });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const seed = () => ({ properties: [{ id: 'PR1', address: '1 Wilkinson Street, Liberton', title_ref: '', ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }],
    property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [] });
  const start = async (p, base, empty) => { await p.goto(base); await p.evaluate(([s, ag, cr]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', JSON.stringify(cr)); }, [empty ? Object.assign(seed(), { properties: [] }) : seed(), AGENT, RESULTS]); };
  // a picture of one element, from its top, at most one screen tall; sideways scroll checked first
  const shot = async (p, sel, name, maxH) => {
    const el = await p.$(sel); expect(!!el, name + ': not shown (' + sel + ')'); if (!el) return;
    expect(!(await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth)), name + ': sideways scroll');
    await p.addStyleTag({ content: '#pNav{display:none !important}' });
    // its top just below the page's sticky header, so nothing is hidden under it
    const top = await p.evaluate(() => { let h = 0; document.querySelectorAll('body *').forEach(e => { const cs = getComputedStyle(e); if ((cs.position === 'sticky' || cs.position === 'fixed') && e.offsetHeight < 300) { const r = e.getBoundingClientRect(); if (r.top <= 1 && r.bottom > h && r.bottom < 300) h = r.bottom; } }); return h; });
    await el.evaluate((e, t) => { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -(t + 8)); }, top); await wait(p, 300);
    const bb = await el.boundingBox(), y = Math.max(top, bb.y - 6);
    await p.screenshot({ path: path.join(OUT, name), clip: { x: 0, y, width: 390, height: Math.min(bb.y + bb.height + 6 - y, maxH || 830, 844 - y) } });
    out.shots.push(name);
  };
  const openCard = async p => { await p.goto(PK + '/onboarding/'); await wait(p, 800); await p.click('#navDash'); await wait(p, 500); await p.click('tr[data-prop]:has-text("1 Wilkinson Street")'); await wait(p, 600); await p.click('#crStart'); await wait(p, 700); };
  const other = async (p, a) => { await p.click('[data-cr-wrong]'); await p.fill('[data-cr-addr]', a); await p.click('[data-cr-other-go]'); await wait(p, 600); };
  try {
    for (const scheme of ['light', 'dark']) {
      const { ctx, p } = await ctxFor(scheme);
      await start(p, PK + '/onboarding/');
      // 1 and 2. a second-way "ok": the address, the warning with what was typed and the council's record, the first values ticked
      await openCard(p);
      const card = (await p.textContent('[data-cr-card]')).replace(/\s+/g, ' ');
      expect(/You typed: 1 Wilkinson Street, Liberton/.test(card) && /Council record: 1 Wilkinson Street Dunedin/.test(card) && (await p.$$eval('[data-cr-tick]', l => l.length > 0 && l.every(x => x.checked))), scheme + ' ok card: warning and ticks: ' + card.slice(0, 200));
      // (d) the warning box's text has the same contrast as the card's own text (dark mode too), and a valuation reference stays on one line
      { const c = await p.evaluate(() => { const w = document.querySelector('[data-cr-dccwarn] .small'), ink = getComputedStyle(document.body).color, ref = document.querySelector('.cr-ref'); const lines = ref ? Math.round(ref.getBoundingClientRect().height / parseFloat(getComputedStyle(ref).lineHeight || 20)) : 0; return { warn: getComputedStyle(w).color, ink, ref: !!ref, oneLine: ref ? ref.getClientRects().length === 1 : false }; });
        expect(c.warn === c.ink && c.ref && c.oneLine, scheme + ' warning text is as bright as the page text; the valuation reference is on one line: ' + JSON.stringify(c)); }
      await shot(p, '[data-cr-card]', `lookup-ok-${scheme}.png`, 760);
      if (scheme === 'light') {
        // 3. a second-way "choose": the heading and the council's records with their valuation references
        await other(p, '20 Thames Street');
        expect(/Dunedin City Council's rating records for that house number and street/.test(await p.textContent('[data-cr-card]')) && /valuation 28020-08500/.test(await p.textContent('[data-cr-cand="0"]')), 'choose card');
        await shot(p, '[data-cr-card]', 'lookup-choose-light.png');
        // 4. the regional server not answering and the address not in the council's records
        await other(p, '10 Ardmore Street, Wanaka');
        { const t = (await p.textContent('[data-cr-card]')).replace(/\s+/g, ' ');
          expect(t.includes("The Otago Regional Council's address finder is not answering, and this address was not found by house number and street in the Dunedin City Council's rating records. Try again in a moment. Everything else here carries on as normal.") && (t.match(/is not answering/g) || []).length === 1 && !/map server/.test(t), 'outage card: said once: ' + t.slice(0, 400)); }
        await shot(p, '[data-cr-card]', 'lookup-outage-light.png');
      }
      await ctx.close();
    }
    // 5 and 6. a lead's profile (the portal)
    const { ctx, p } = await ctxFor('light');
    await start(p, PB, true);   // no property file yet, so the leads stay profiles
    const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
    await p.goto(PB + 'leads'); await wait(p, 1000);
    const lkr = await rpc('agent_lead_create', { p: { kind: 'seller', address: '1 Wilkinson Street, Liberton', notes: 'Invented seller for the pictures', name: 'Sample Owner', phone: '021 555 0142' } }); const lk = lkr.data || {}; expect(!lkr.err, 'lead: ' + lkr.err);
    await p.goto(PB + 'properties/' + lk.property_id); await wait(p, 2600);
    await p.click('#ldCouncilFold summary'); await wait(p, 400);
    expect((await p.textContent('#ldCouncil [data-cr-keep]')) === 'Keep these on this lead' && /You typed/.test(await p.textContent('#ldCouncil [data-cr-dccwarn]')), 'lead: keep button and warning');
    await shot(p, '#ldCouncilFold', 'lead-keep-light.png', 760);
    // the card is long (every value): its buttons, with "Keep these on this lead", in a picture of their own
    await shot(p, '#ldCouncil [data-cr-card] .toolbar:has([data-cr-keep])', 'lead-keep-button-light.png', 200);
    const lp = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '20 Thames Street', notes: 'Invented seller for the pictures', name: 'Sample Owner Two', phone: '021 555 0143' } })).data;
    await p.goto(PB + 'properties/' + lp.property_id); await wait(p, 2800);
    out.pickSum = (await p.textContent('#ldCouncilSum')).trim();
    expect(out.pickSum === 'Public records: needs your pick' && !(await p.$eval('#ldCouncilFold', e => e.open)), 'lead: folded line: ' + out.pickSum);
    // the folded line with a little of the profile around it
    await shot(p, '#ldCouncilFold', 'lead-pick-light.png', 200);
    await ctx.close();
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
