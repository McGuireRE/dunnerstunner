// The nightly copy's line in Needs you (migration 080), against the mock database, with invented data only. A night, the monthly test
// restore or the clean-up in Auckland that needs a look shows in plain words, with Done and no Open button (there is nothing to open);
// Done ticks it off; one that is already settled never shows; and with no such table yet (before 080) Home is as it was. No sideways
// scroll at 390 px, light and dark. Screenshots: tests/out/portal_copy_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', TIM = 'agent-test@example.com';
const out = {}, errs = [], expect = (c, m) => { if (!c) errs.push(m); };
const alert = (id, kind, last, seen) => ({ id, kind, last_good_at: last, raised_at: '2026-12-26T20:07:00Z', mailed_at: null, seen_at: seen || null, seen_by: null });
const SEED = x => Object.assign({ properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], contact_messages: [], storage_alerts: [], market_sales: [] }, x);

(async () => {
  const b = await chromium.launch();
  const open = async (scheme, seed) => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true, deviceScaleFactor: 2 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    await p.goto(PB); await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [seed, TIM]);
    await p.goto(PB); await p.waitForSelector('#pNeeds .card'); await p.waitForTimeout(400);
    return p;
  };
  const lines = p => p.evaluate(() => Array.from(document.querySelectorAll('#pNeeds li')).filter(l => /Nightly copy/.test(l.innerText)).map(l => ({ text: l.innerText.replace(/\s+/g, ' '), btns: Array.from(l.querySelectorAll('button')).map(x => x.textContent) })));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);

  const three = SEED({ copy_alerts: [alert('CA1', 'copy', '2026-12-25T13:31:00Z'), alert('CA2', 'test', null), alert('CA3', 'keeper', '2026-12-25T13:31:00Z'), alert('CA4', 'copy', '2026-12-20T13:31:00Z', '2026-12-21T00:00:00Z')] });
  for (const scheme of ['light', 'dark']) {
    const p = await open(scheme, three), l = await lines(p), of = re => (l.find(x => re.test(x.text)) || { text: '' }).text; out[scheme] = l;
    expect(l.length === 3, scheme + ': the three open ones, never the settled one: ' + l.length);
    expect(/Last good copy 26 Dec 2026.*check the nightly copy/.test(of(/^Last night's copy of the portal didn't finish/)), 'a night that failed, in plain words: ' + JSON.stringify(l));
    expect(/Not passed yet/.test(of(/^The test restore/)) && of(/^The clean-up of the older copies has stopped/), 'the other two: ' + JSON.stringify(l));
    expect(l.every(x => x.btns.join() === 'Done'), 'Done only, nothing to open: ' + JSON.stringify(l.map(x => x.btns)));
    expect(!(await side(p)), scheme + ': no sideways scroll at 390');
    await p.locator('#pNeeds').screenshot({ path: path.join(__dirname, 'out', `portal_copy_needs_390_${scheme}.png`) });
    if (scheme === 'light') {
      await p.click('#pNeeds li:has-text("Last night") [data-needdone]'); await p.waitForTimeout(900);
      const d = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')).copy_alerts.find(a => a.id === 'CA1'));
      expect(d.seen_at && d.seen_by === TIM && (await lines(p)).length === 2, 'Done ticks it off');
    }
    await p.context().close();
  }
  { const p = await open('light', SEED({ contact_messages: [{ id: 'M1', name: 'Robin Rbtest', preferred: 'call', sent_at: '2026-12-26T01:00:00Z', done_at: null, page: 'x' }] }));
    expect((await lines(p)).length === 0 && await p.evaluate(() => /Message from Robin Rbtest/.test(document.querySelector('#pNeeds').innerText) && document.querySelectorAll('#pNeeds .rowgo').length === 1 && document.querySelector('#toast').hidden),
      'with no alerts, or no such table yet, Home is as it was, and other lines keep their Open button'); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
