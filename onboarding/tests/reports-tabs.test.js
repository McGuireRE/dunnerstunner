// Reports (Tim, 29 December 2026: "instead of a header appraisals, make the header reports. And then have a couple of tabs, one of them being
// appraisals, the other one being area reports"). The two lists keep their own addresses and sit side by side under one heading.
// Invented people and homes only (the area reports test's seed is not needed: the lists may be empty). Set SHOTS_DIR to write pictures.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), read = (...a) => fs.readFileSync(path.join(...a), 'utf8');
const bundle = read(__dirname, '..', 'portal.js'), shell = read(ROOT, 'portal', 'index.html'), cat = read(ROOT, 'catalogue.js'), mock = read(__dirname, 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', SHOTS = process.env.SHOTS_DIR || '', errs = [], now = new Date().toISOString();
const seed = () => ({ properties: [], property_vendors: [], contacts: [{ id: 'C1', first_name: 'Robin', last_name: 'Rbtest', full_name: 'Robin Rbtest' }], property_events: [], prelistings: [], appraisals: [],
  appraisal_views: [['AV1', '12 Made Up Street, Rbvale, Dunedin', 'draft', 'Robin Rbtest'], ['AV2', '4 Invented Road, Rbhill, Dunedin', 'draft', 'Alex Sample'], ['AV3', '9 Practice Lane, Rbdale, Dunedin', 'sent', 'Sam Sample']]
    .map(([id, address, status, prepared_for]) => ({ id, agent_id: 'agent-1', property_id: null, title: 'Market appraisal', address, prepared_for, sections: [], fields: {}, status, created_at: now, updated_at: now })),
  area_reports: [['AR1', 'Robin Rbtest', '12 Made Up Street, Rbvale, Dunedin'], ['AR2', 'Alex Sample', '4 Invented Road, Rbhill, Dunedin']]
    .map(([id, for_name, address]) => ({ id, contact_id: 'C1', for_name, address, suburb: 'Rbvale', suburbs: ['Rbvale'], subject: { address }, kind: 'seller', status: 'draft', created_at: now, updated_at: now })) });
(async () => {
  const b = await chromium.launch(), expect = (c, m) => { if (!c) errs.push(m); };
  try {
    for (const [w, h, scheme] of [[390, 844, 'light'], [390, 844, 'dark'], [320, 640, 'light'], [1280, 800, 'light']]) {
      const tag = `${w} ${scheme}: `, ctx = await b.newContext({ viewport: { width: w, height: h }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
      const js = body => r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body }), page = r => r.fulfill({ status: 200, contentType: 'text/html', body: shell });
      await ctx.route('https://cdn.jsdelivr.net/**', js(mock)); await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
      await ctx.route(PK + '/**', r => r.fulfill({ status: 404, body: '' })); await ctx.route(PK + '/portal**', page); await ctx.route(PK + '/portal/**', page);
      await ctx.route(PK + '/onboarding/portal.js', js(bundle)); await ctx.route(PK + '/catalogue.js', js(cat));
      const p = await ctx.newPage(); p.on('pageerror', e => errs.push(tag + 'page: ' + e.message));
      await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', '["agent-test@example.com"]'); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, seed());
      const look = () => p.evaluate(() => ({ at: location.pathname, h1: [...document.querySelectorAll('#main h1')].map(x => x.textContent).join(), tabs: [...document.querySelectorAll('#repTabs a')].map(x => x.textContent + (x.getAttribute('aria-current') === 'page' ? '*' : '')).join('|'),
        menu: (document.querySelector('#pNav a[aria-current="page"]') || {}).textContent, up: !document.querySelector('#pUpRow').hidden, side: document.documentElement.scrollWidth - innerWidth, wide: Math.round(document.querySelector('main').getBoundingClientRect().width),
        top: Math.round(document.querySelector('#repTabs').getBoundingClientRect().top), tall: Math.min(...[...document.querySelectorAll('#repTabs a')].map(x => x.getBoundingClientRect().height)) }));
      const is = (s, at, tabs, m) => expect(s.at === '/portal/' + at && s.h1 === 'Reports' && s.tabs === tabs && s.menu === 'Reports' && !s.up && s.side <= 0 && s.tall >= 44, tag + m + ': ' + JSON.stringify(s));
      const snap = async n => { if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await p.screenshot({ path: path.join(SHOTS, `${n}_${w}_${scheme}.png`) }); } };
      await p.goto(PB + 'appraisals'); await p.waitForSelector('#apvList'); const a = await look(); is(a, 'appraisals', 'Appraisals*|Area reports', 'the Appraisals tab');
      expect(await p.locator('#apvRows > .lt').count() === 2 && await p.locator('#apvNewRow a[data-plink="appraisals/new"]').count() === 1, tag + 'its drafts and its own + New'); await snap('appraisals');
      await p.click('#repTabs a:has-text("Area reports")'); await p.waitForSelector('#arList'); const r = await look(); is(r, 'area-reports', 'Appraisals|Area reports*', 'the Area reports tab');
      expect(a.wide === r.wide && Math.abs(a.top - r.top) <= 1, tag + 'the tabs stay put from one to the other: ' + JSON.stringify([a, r])); expect(await p.locator('#arRows > li').count() === 2, tag + 'the reports are listed'); await snap('area');
      await p.click('#arNew'); expect(await p.locator('#arNewQ').isVisible(), tag + 'its own + New asks who it is for');
      await p.goBack(); await p.waitForSelector('#apvList'); is(await look(), 'appraisals', 'Appraisals*|Area reports', 'Back goes to the other tab');
      // one report still goes up to its own tab
      await p.goto(PB + 'area-reports/AR1/setup'); await p.waitForFunction(() => !document.querySelector('#pUpRow').hidden); expect(/Area reports/.test(await p.textContent('#pUp')) && await p.getAttribute('#pUp', 'data-plink') === 'area-reports', tag + 'a report goes up to Area reports');
      expect(await p.textContent('#pNav a[aria-current="page"]').catch(() => 'Reports') === 'Reports', tag + 'the menu stays on Reports inside a report');
      await ctx.close();
    }
  } catch (e) { errs.push('stopped: ' + (e.stack || e)); }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
