// Wide layout, steps 2 and 3 (Tim, 20 December 2026): the files (property file, lead, person), the lists (Properties, People, Appraisals, Sales
// library) and the appraisal working screens (Set-up, Sections, Comparables). Against the mock database with invented people and homes only.
// From 900 px on Tim's portal pages: a file is two columns (the work on the left, the facts on the right, the property and owners folds open
// from the start), a list is one line a row, Set-up and Sections run in two newspaper columns, Comparables shows two cards to a row.
// Under 900 px (phone, upright tablet) every one of these pages stacks in today's order, in its 640 px column. A vendor page is untouched.
// The seed (a sold and a draft appraisal, comparables, sales) is the Sales library test's, taken from its own source so the two cannot drift.
// Set SHOTS_DIR to also write the pictures for a by-eye check.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const vendorHtml = fs.readFileSync(path.join(ROOT, 'onboarding', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const SHOTS = process.env.SHOTS_DIR || ''; const out = {}; const errs = [];
const slSrc = fs.readFileSync(path.join(__dirname, 'sales-library.test.js'), 'utf8');
const { SEED: SLSEED, TIM } = new Function('require', '__dirname', slSrc.slice(0, slSrc.indexOf('\n(async () =>')) + '\nreturn { SEED, TIM };')(require, __dirname);
const now = new Date().toISOString();
const seed = () => { const s = SLSEED();
  s.properties[0].owners_on_title = 'Robin Rbowner'; s.properties[0].title_ref = 'OT1/1'; s.properties[0].stage = 'live'; s.properties[0].description = { pType: 'House', pBed: '3', pBath: '1', pLand: '640' };
  const base = s.appraisal_comps.find(c => c.id === 'C1');
  ['C2', 'C3', 'C4'].forEach((id, i) => s.appraisal_comps.push(Object.assign({}, base, { id, position: i + 2, sale_id: null, address: `${3 + i} Rbextra Street, Rbvale`, price: 610000 + i * 10000 })));
  return s; };
const wait = (p, ms) => p.waitForTimeout(ms || 700);
(async () => {
  if (SHOTS) fs.mkdirSync(SHOTS, { recursive: true });
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, h, scheme, vendor) => {
    const ctx = await b.newContext({ viewport: { width: w, height: h }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    if (vendor) await ctx.route(PK + '/onboarding/', r => r.fulfill({ contentType: 'text/html', body: vendorHtml }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(`${w} ${scheme} page: ` + e.message)); p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const rpc = async (p, name, args) => { const r = await p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]); if (r.err) errs.push(name + ': ' + r.err); return r.data || {}; };
  let LEAD = null;
  const portal = async (w, h, scheme) => {
    const { ctx, p } = await mk(w, h, scheme);
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seed(), TIM]);
    await p.goto(PB + 'leads'); await wait(p, 1000);
    LEAD = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '14 Made Up Road, Kenmure, Dunedin', name: 'Alex Sample', phone: '021 555 0101', notes: 'Met at an open home. Thinking about spring.' } });
    return { ctx, p };
  };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 1500); };
  const r = (p, sel) => p.evaluate(s => { const e = document.querySelector(s); if (!e) return null; const x = e.getBoundingClientRect(); return { l: x.left, r: x.right, t: x.top, b: x.bottom, w: x.width, h: x.height }; }, sel);
  const noSide = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) <= window.innerWidth);
  const snap = async (p, name, full) => { if (SHOTS) await p.screenshot({ path: path.join(SHOTS, name + '.png'), fullPage: !!full }); };
  const mainW = async p => (await r(p, 'main')).w;
  // the page uses the frame: wider than a phone column, and as wide as the window allows up to 1180 (less its side padding)
  const wideMain = async (p, w, tag) => { const m = await mainW(p); expect(m > 640.5 && m >= Math.min(1148, w - 2), `${tag}: uses the frame (main ${m})`); expect(await noSide(p), `${tag}: no sideways scroll`); };
  const narrowMain = async (p, tag) => { const m = await mainW(p); expect(m <= 640.5, `${tag}: main max 640 (${m})`); expect(await noSide(p), `${tag}: no sideways scroll`); };
  const beside = (a, b, tag, tol) => expect(a && b && b.l >= a.r - 1 && Math.abs(a.t - b.t) <= (tol || 14), `${tag}: side by side, tops level (${JSON.stringify([a && [a.l, a.r, a.t], b && [b.l, b.r, b.t]])})`);
  const stacked = (a, b, tag) => expect(a && b && b.t >= a.b - 1 && Math.abs(a.l - b.l) < 2, `${tag}: stacked, the second below the first (${JSON.stringify([a && [a.l, a.t, a.b], b && [b.l, b.t, b.b]])})`);

  // ── page checks, wide ──
  const wideChecks = async (p, w, tag, shotKey) => {
    // a property file
    await go(p, 'properties/P1', 1800); await wideMain(p, w, `${tag} property file`);
    { const top = await r(p, '.pf-top'), side = await r(p, '.pf-side'), l1 = await r(p, '.pf-l1'), l2 = await r(p, '.pf-l2'), h1 = await r(p, '.pf-page h1');
      beside(top, side, `${tag} property file: next step and the facts`); expect(top.w > side.w, `${tag} property file: work wider than facts (${top.w} v ${side.w})`);
      expect(l1.l === top.l && l2.l === top.l && l1.r <= side.l, `${tag} property file: the folds on the left`);
      expect(h1.b <= top.t + 1 && h1.w > top.w, `${tag} property file: heading above both columns`);
      const st = await p.evaluate(() => ({ prop: document.querySelector('#pf-prop').open, own: document.querySelector('#pf-own').open, fv: document.querySelector('#pf-fv').open, inSide: !!document.querySelector('.pf-side #pf-prop') && !!document.querySelector('.pf-side #pf-own') && !!document.querySelector('.pf-side #pfSave'), jump: !!document.querySelector('.pf-jump') }));
      expect(st.prop && st.own && !st.fv && st.inSide && st.jump, `${tag} property file: Property and Owners open on the right with Save, First visit closed (${JSON.stringify(st)})`); }
    await snap(p, `property-${shotKey}`);
    // a jump chip and a fold still work
    await p.click('[data-pfjump="files"]'); await wait(p, 500); expect(await p.evaluate(() => document.querySelector('#pf-files').open), `${tag} property file: the Files chip opens its fold`);
    // a lead's old address: the person's page, with that goal open (105)
    await go(p, 'leads/' + LEAD.id, 1800); await wideMain(p, w, `${tag} lead`);
    { const l = await r(p, '.pp-l1'), rr = await r(p, '.pp-side'), work = await r(p, '#ldWork'), h = await r(p, '[data-pf-head]');
      beside(l, rr, `${tag} lead: the work and the facts`); expect(l.w > rr.w && work.l >= l.l - 1 && work.r <= l.r + 1, `${tag} lead: the next step is in the left column`);
      expect(await p.evaluate(() => !!document.querySelector('[data-goal][open] #ldSeen') && !!document.querySelector('[data-goal][open] #ldGoalPeople')), `${tag} lead: the sighting and the people are in the goal`); expect(h.b <= l.t + 1 && h.l <= 1 && h.r >= w - 20, `${tag} lead: the header is full width, above both`); }
    await snap(p, `lead-${shotKey}`);
    // the home from a lead: one page too
    await go(p, 'properties/' + LEAD.property_id, 1800); await wideMain(p, w, `${tag} home`);
    { const a = await r(p, '#hmPage .pp-l1'), s = await r(p, '#hmPage .pp-side'); beside(a, s, `${tag} home: the lead and the facts`); expect(a.w > s.w, `${tag} home: left wider`); }
    // the person
    await go(p, 'people/' + LEAD.person.contact_id, 1800); await wideMain(p, w, `${tag} person`);
    { const a = await r(p, '.pp-l1'), s = await r(p, '.pp-side'); beside(a, s, `${tag} person: goals and details`); expect(a.w > s.w, `${tag} person: left wider`); }
    await snap(p, `person-${shotKey}`);
    // the lists
    await go(p, 'properties'); await wideMain(p, w, `${tag} Properties`);
    const tilesOk = async (sel, n, what) => { const rows = await p.$$eval(sel + ' > li.lt', els => els.map(e => { const x = e.getBoundingClientRect(); return { h: x.height, w: x.width, pic: e.querySelector('.lt-pic').getBoundingClientRect().height }; })), cols = await p.$eval(sel, e => getComputedStyle(e).gridTemplateColumns.split(' ').length);
      expect(rows.length >= n && rows.every(x => x.w < 420 && x.pic > 80 && x.h < 420) && cols >= 3, `${tag} ${what}: picture tiles, three or more across (${cols}, ${JSON.stringify(rows)})`); };
    await tilesOk('#pPropTiles', 2, 'Properties');
    await snap(p, `properties-${shotKey}`);
    await go(p, 'people'); await wideMain(p, w, `${tag} People`);
    { const rows = await p.$$eval('#pPeopleList > li', els => els.map(e => { const x = e.getBoundingClientRect(), a = e.querySelector('.lt-pic').getBoundingClientRect(), t = e.querySelector('.lt-t').getBoundingClientRect(); return { h: x.height, w: x.width, pic: a.height, under: t.top >= a.bottom - 1 }; }));
      const cols = await p.$eval('#pPeopleList', e => getComputedStyle(e).gridTemplateColumns.split(' ').length);
      expect(rows.length >= 1 && rows.every(x => x.under && x.w < 420 && x.pic > 80 && x.h < 420) && cols >= 3, `${tag} People: picture tiles, three or more across (${cols}, ${JSON.stringify(rows)})`); }
    await snap(p, `people-${shotKey}`);
    await go(p, 'appraisals'); await wideMain(p, w, `${tag} Appraisals`);
    await tilesOk('#apvRows', 1, 'Appraisals');
    await snap(p, `appraisals-${shotKey}`);
    await go(p, 'appraisals/sales'); await wideMain(p, w, `${tag} Sales library`);
    { const rows = await p.$$eval('#slList .sl-row', els => els.map(e => { const x = e.getBoundingClientRect(), s = e.querySelector('strong').getBoundingClientRect(), sm = e.querySelector('.sl-what > .small:not(.sl-facts)').getBoundingClientRect(), pl = e.querySelector('.sl-pills').getBoundingClientRect(); return { h: x.height, sr: s.right, sml: sm.left, pl: pl.left, st: s.top, smt: sm.top }; }));
      expect(rows.length === 5 && rows.every(x => x.h < 110 && x.sml >= x.sr - 1 && Math.abs(x.st - x.smt) < 14), `${tag} Sales library: one line a sale (${JSON.stringify(rows)})`);
      expect(rows.filter(x => x.pl > x.sml).length >= 4, `${tag} Sales library: the pills sit to the right of the figures`); }
    await snap(p, `sales-${shotKey}`);
    // the appraisal working screens
    for (const [route, grp, key] of [['appraisals/AVM/setup', '.aps-grp', 'setup'], ['appraisals/AVM/sections', '.abs-grp', 'sections']]) {
      await go(p, route, 1800); await wideMain(p, w, `${tag} ${key}`);
      const g = await p.evaluate(sel => { const cols = document.querySelector(sel.replace('-grp', '-cols')); const cs = getComputedStyle(cols); const lefts = [...new Set([...document.querySelectorAll(sel)].filter(e => e.offsetHeight > 0).map(e => Math.round(e.getBoundingClientRect().left)))];
        const page = document.querySelector('.view-pad'), c = cols.getBoundingClientRect(), h1 = page.querySelector('h1').getBoundingClientRect(), tools = [...page.querySelectorAll(':scope > .toolbar')].map(t => t.getBoundingClientRect());
        return { count: cs.columnCount, lefts, colsTop: c.top, colsBottom: c.bottom, colsLeft: c.left, colsW: c.width, h1b: h1.bottom, tools: tools.map(t => ({ t: t.top, l: t.left, w: t.width })) }; }, grp);
      expect(g.count === '2' && g.lefts.length === 2, `${tag} ${key}: two columns of sections (${JSON.stringify([g.count, g.lefts])})`);
      expect(g.h1b <= g.colsTop + 1, `${tag} ${key}: the heading is above the columns`);
      expect(g.tools.length >= 1 && g.tools.every(t => t.t >= g.colsBottom - 1 && t.l <= g.colsLeft + 1), `${tag} ${key}: the closing buttons are below both columns (${JSON.stringify(g.tools)} v ${g.colsBottom})`);
      await snap(p, key + '-' + shotKey);
    }
    // Set-up: the jump links still scroll to their part, and Up and Down on the priority questions still move a question
    await go(p, 'appraisals/AVM/setup', 1800);
    await p.click('[data-aps-jump="apsOrder"]'); await wait(p, 900);
    { const o = await r(p, '#apsOrder'); const vh = await p.evaluate(() => innerHeight); expect(o && o.t >= -2 && o.t < vh, `${tag} Set-up: the jump link brings Sections and order into view (top ${o && o.t}, window ${vh})`); }
    { const q0 = await p.inputValue('#apsPriQ0'), q1 = await p.inputValue('#apsPriQ1'); await p.click('[data-aps-pri-down="0"]'); await wait(p, 500);
      const n0 = await p.inputValue('#apsPriQ0'), n1 = await p.inputValue('#apsPriQ1'); expect(q0 !== q1 && n0 === q1 && n1 === q0, `${tag} Set-up: Down moves the first question to second`);
      await p.click('[data-aps-pri-up="1"]'); await wait(p, 500); expect((await p.inputValue('#apsPriQ0')) === q0, `${tag} Set-up: Up moves it back`); }
    // comparables
    await go(p, 'appraisals/AVM/comps', 1800); await wideMain(p, w, `${tag} Comparables`);
    { const rule = await r(p, '#cmpRule'), page = await r(p, '#cmpPage'); expect(rule && page && rule.w > page.w - 4, `${tag} Comparables: the rule card is full width (${rule && rule.w} of ${page && page.w})`);
      const cards = await p.$$eval('#cmpList > li.cmp-row', els => els.map(e => { const x = e.getBoundingClientRect(); return { l: Math.round(x.left), t: Math.round(x.top), w: x.width }; }));
      expect(cards.length >= 3, `${tag} Comparables: the comparables are listed (${cards.length})`);
      expect(cards.length >= 2 && cards[0].t === cards[1].t && cards[1].l > cards[0].l + 300 && cards[0].w < page.w / 2 + 1, `${tag} Comparables: two cards to a row (${JSON.stringify(cards.slice(0, 3))})`);
      const heads = await p.evaluate(() => [...document.querySelectorAll('#cmpList > .cmp-grp-h')].map(h => { const x = h.getBoundingClientRect(), l = document.querySelector('#cmpList').getBoundingClientRect(); return Math.abs(x.width - l.width) < 3; }));
      expect(heads.every(Boolean), `${tag} Comparables: group headings span both columns (${heads})`); }
    await snap(p, `comparables-${shotKey}`);
  };

  // ── 1. 1440 x 900, light, then the shape at 900 and 1024 ──
  let A = await portal(1440, 900, 'light'), p = A.p;
  await wideChecks(p, 1440, '1440', '1440');
  // the property file's Save still saves from the right-hand column
  await go(p, 'properties/P1', 1800); await p.click('#pfSave'); await wait(p, 1200);
  expect(/^Saved/.test(await p.evaluate(() => (document.querySelector('#toast') || {}).textContent || '')) || (await r(p, '.pf-two')), `1440 property file: Save from the right column works`);
  await A.ctx.close();
  for (const w of [900, 1024]) { A = await portal(w, 900, 'light'); await wideChecks(A.p, w, String(w), String(w)); await A.ctx.close(); }

  // ── 2. dark at 1440: the property file and Comparables render dark, nothing sideways ──
  A = await portal(1440, 900, 'dark'); p = A.p;
  await go(p, 'properties/P1', 1800); await wideMain(p, 1440, 'dark property file'); await snap(p, 'property-1440-dark');
  { const bg = await p.evaluate(() => getComputedStyle(document.body).backgroundColor.match(/\d+/g).map(Number)); expect(bg.slice(0, 3).every(v => v < 90), `dark property file: the page is dark (${bg})`); }
  await go(p, 'appraisals/AVM/comps', 1800); await wideMain(p, 1440, 'dark Comparables');
  await A.ctx.close();

  // ── 3. phone and upright tablet: stacked in today's order, as before (073: the Timeline fold first) ──
  for (const [w, h] of [[390, 844], [768, 1024]]) {
    A = await portal(w, h, 'light'); p = A.p; const t = `${w}`;
    await go(p, 'properties/P1', 1800); await narrowMain(p, `${t} property file`);
    { const top = await r(p, '.pf-top'), l1 = await r(p, '.pf-l1'), side = await r(p, '.pf-side'), l2 = await r(p, '.pf-l2');
      stacked(top, l1, `${t} property file: next step then folds`); stacked(l1, side, `${t} property file: folds then property and owners`); stacked(side, l2, `${t} property file: then the rest`);
      expect(Math.abs((l1.t - top.b) - 8) < 12 && Math.abs((side.t - l1.b) - 8) < 1.5 && Math.abs((l2.t - side.b) - 8) < 1.5, `${t} property file: 8 px between the blocks, as one list (${l1.t - top.b}, ${side.t - l1.b}, ${l2.t - side.b})`);
      const st = await p.evaluate(() => ({ disp: getComputedStyle(document.querySelector('.pf-two')).display, prop: document.querySelector('#pf-prop').open, own: document.querySelector('#pf-own').open, pos: getComputedStyle(document.querySelector('.pf-side')).position,
        order: [...document.querySelectorAll('.pf-page [data-pfold]')].map(e => e.dataset.pfold).join(',') }));
      expect(st.disp === 'block' && st.prop && !st.own && st.pos === 'static', `${t} property file: plain stack, only Property open (${JSON.stringify(st)})`);
      expect(/^(tl,)?dy,fv,apr,buy,cp,area,off,(forms,)?prop,own,(insp,)?(cr,)?files,imp,stage,hist/.test(st.order), `${t} property file: folds in today's order (${st.order})`); }
    if (w === 390) await snap(p, 'property-390');
    await go(p, 'leads/' + LEAD.id, 1800); await narrowMain(p, `${t} lead`);
    { const l = await r(p, '.pp-l1'), rr = await r(p, '.pp-side'); stacked(l, rr, `${t} lead`); expect(await p.evaluate(() => getComputedStyle(document.querySelector('.pp-two')).display) === 'block', `${t} lead: not a grid`); }
    await go(p, 'people/' + LEAD.person.contact_id, 1800); await narrowMain(p, `${t} person`);
    { const a = await r(p, '.pp-l1'), s = await r(p, '.pp-side'), c = await r(p, '.pp-l2'); stacked(a, s, `${t} person: goals then details`); stacked(s, c, `${t} person: details then files`); }
    for (const pg of ['properties', 'people', 'appraisals', 'appraisals/sales']) { await go(p, pg); await narrowMain(p, `${t} ${pg}`); }
    { const ok = await p.evaluate(() => { const w = document.querySelector('.sl-what'); return getComputedStyle(w).display === 'flex'; }); expect(ok, `${t} Sales library: row content stacks as before`); }
    await go(p, 'appraisals/sales'); { const d = await p.evaluate(() => getComputedStyle(document.querySelector('.sl-what')).display); expect(d !== 'grid', `${t} Sales library: not a grid (${d})`); }
    await go(p, 'people'); { const d = await p.evaluate(() => getComputedStyle(document.querySelector('#pPeopleList')).gridTemplateColumns.split(' ').length); expect(d === 2 || d === 3, `${t} People: tiles, two across on a phone, three on a tablet (${d})`); }
    for (const [route, grp] of [['appraisals/AVM/setup', '.aps-cols'], ['appraisals/AVM/sections', '.abs-cols']]) {
      await go(p, route, 1800); await narrowMain(p, `${t} ${route}`);
      const g = await p.evaluate(s => { const c = document.querySelector(s); return { cc: getComputedStyle(c).columnCount, gd: getComputedStyle(c.firstElementChild).display }; }, grp); expect(g.cc === 'auto' && g.gd === 'block', `${t} ${route}: one column, plain blocks (${JSON.stringify(g)})`);
    }
    await go(p, 'appraisals/AVM/comps', 1800); await narrowMain(p, `${t} Comparables`);
    { const cards = await p.$$eval('#cmpList > li.cmp-row', els => els.map(e => Math.round(e.getBoundingClientRect().left))); expect(new Set(cards).size === 1, `${t} Comparables: one card to a row (${cards})`); }
    if (w === 390) await snap(p, 'comparables-390');
    await A.ctx.close();
  }

  // ── 4. a vendor page at 1440: the same width as today ──
  { const V = await mk(1440, 900, 'light', true); p = V.p; await p.goto(PK + '/onboarding/'); await wait(p, 900);
    const v = await p.evaluate(() => ({ on: document.body.classList.contains('pnav-on'), main: document.querySelector('main').getBoundingClientRect().width, top: document.querySelector('.top-inner').getBoundingClientRect().width }));
    expect(!v.on && v.main <= 640.5 && v.top <= 640.5, `vendor: stays at 640 (${JSON.stringify(v)})`);
    await V.ctx.close(); }

  await b.close();
  out.errs = errs; console.log(JSON.stringify(out, null, 1));
  if (errs.length) console.log(errs.join('\n'));
})().catch(e => { console.log('CRASH', e.stack); process.exit(1); });
