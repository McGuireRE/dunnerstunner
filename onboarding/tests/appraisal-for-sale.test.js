// Homes for sale now on an appraisal (065, look 11, Tim, December 2026), against the mock database, with invented data only.
// Covers, in the browser: (1) Tim's live page: "Recent sales" then "For sale now", numbered straight through on the cards, the dots and
// squares, "See the figures" and the suburb's sales, whatever his order; the for-sale card's method and price, listed date and days on
// the market; (2) his Comparables screen: sold first, then for sale, with the vendor's numbers, a label over each group, Up and Down
// within a group only, the checker's heading and line about sold homes; (3) the editor's for-sale fields (marketing method from the
// short list or his own words, advertised price only for a method that carries one, date listed, days on market with "Worked out from
// the date" and the worked-out number as the placeholder), checked and saved, with the sold fields exactly as before; (4) "Add a home
// for sale", typed by hand (no link field), with the line about uploading a Relab report; (5) a report read today that returns a current
// listing comes in as status listed with its method and listing date; (6) Send seals look 11 in the two groups with each home's days
// fixed, and Tim's copy and the vendor's page draw exactly as his live page did; (7) a copy sealed at look 10 still draws the one list
// with All / Sold / On the market; (8) 390 px with no sideways scroll, light and dark. Screenshots: tests/out/appraisal_for_sale_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const longDate = d => new Date(d + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' });
const TODAY = longDate(day(0));
const AV = '11111111-aaaa-4aaa-8aaa-0000000000f1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000f1';
const S1 = '33333333-cccc-4ccc-8ccc-0000000000f1', S2 = '33333333-cccc-4ccc-8ccc-0000000000f2', X1 = '33333333-cccc-4ccc-8ccc-0000000000f3', L1 = '33333333-cccc-4ccc-8ccc-0000000000f4';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Deadline sale', days_to_sell: 20, days_on_market: null, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: 'Much the same as yours.', compare_ticked: true,
  private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const sale = (i, on, price, address) => ({ id: 'MS' + i, suburb: 'Rbvale', sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i, property_type: 'house', days_to_sell: 10 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
// what the (mocked) reader finds in an invented report read today: a sale and a current listing
const READING = { report: { source: 'relab', title: 'RB Invented Listings Report', date: day(0) },
  comps: [{ id: 'r1', page: 1, address: 'RB 40 Read Road, Rbvale', suburb: 'Rbvale', status: 'sold', price: 575000, sold_on: day(12), method: 'Auction' },
    { id: 'r2', page: 2, address: 'RB 11 Listing Road, Rbvale', suburb: 'Rbvale', status: 'listed', price: 640000, listed_on: day(9), method: 'Asking price', bedrooms: 3 }], market: [] };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Sale Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000f1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [{ id: 'D1', property_id: P1, kind: 'Comparables or market report', folder: 'agency', name: 'rb-report.pdf', path: 'properties/' + P1 + '/docs/rb-report.pdf', bucket: 'property-files', mime_type: 'application/pdf', size_bytes: 100, archived_at: null, created_at: now, updated_at: now, source: 'agent' }],
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Sale Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  // Tim's order puts the home for sale first; the page groups it after the sales
  appraisal_comps: [comp(L1, 1, '8 Placeholder Place, Rbvale', 695000, { status: 'listed', sold_on: null, listed_on: day(26), method: 'Enquiries over', days_to_sell: null, ring: '750m', source: 'tim' }),
    comp(S1, 2, 'RB 12 Sample Street, Rbvale', 742000), comp(X1, 3, 'RB 3 Context Crescent, Rbvale', 610000, { status: 'context', ring: 'further' }), comp(S2, 4, 'RB 20 Model Road, Rbvale', 655000)],
  appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  appraisal_reports: [{ id: 'RP1', appraisal_id: AV, document_id: 'D1', result: READING, model: 'claude-haiku-5-5', pages: 2, read_by: TIM, read_at: now, imported: null }],
  market_sales: [sale(1, day(22), 742000, 'RB 12 Sample Street, Rbvale'), sale(2, day(24), 655000, 'RB 20 Model Road, Rbvale'), sale(3, day(60), 500000, 'RB 99 Other Road, Rbvale')] });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_for_sale_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const note = (p, id) => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, id);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const read = p => p.evaluate(() => { const D = document.querySelector('#apvDoc');
    return { h2: [...D.querySelectorAll('h2')].map(x => x.textContent), cards: [...D.querySelectorAll('.apv-comp')].map(c => c.dataset.n + ':' + c.querySelector('h3').textContent),
      groups: [...D.querySelectorAll('.apv-comps')].map(g => (g.dataset.group || '-') + '=' + [...g.querySelectorAll('.apv-comp')].map(c => c.dataset.n).join(',')),
      tags: Object.fromEntries([...D.querySelectorAll('.apv-comp')].map(c => [c.querySelector('h3').textContent, c.querySelector('.apv-tag').textContent])),
      big: Object.fromEntries([...D.querySelectorAll('.apv-comp')].map(c => [c.querySelector('h3').textContent, ((c.querySelector('.apv-comp-price') || {}).textContent || '') + ' / ' + ((c.querySelector('.apv-comp-how') || {}).textContent || '')])),
      dots: [...D.querySelectorAll('.mk-dots svg.mk-v.n .mk-dot')].map(x => x.dataset.n + x.dataset.shape).sort(), figures: [...D.querySelectorAll('.mk-dots .mk-table tbody tr')].map(r => r.children[0].textContent + ':' + r.children[1].textContent + ':' + r.children[4].textContent),
      legend: (D.querySelector('.mk-legend') || {}).textContent || '', suburbTags: [...D.querySelectorAll('.apv-suburb tbody tr')].filter(r => r.dataset.compN).map(r => r.dataset.compN + ':' + r.children[1].textContent),
      lede: (D.querySelector('.apv-evidence .apv-lede') || {}).textContent || '', filters: [...D.querySelectorAll('[data-apv-f]')].map(x => x.textContent) }; });

  // ── 1. Tim writes it, and reads his live page ──
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 690000, high: 740000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live_390_light');
  let L = await read(p); out.live = L;
  expect(L.h2.indexOf('Recent sales') > 0 && L.h2[L.h2.indexOf('Recent sales') + 1] === 'For sale now' && !L.h2.includes('Sales and current listings') && !L.filters.length, 'the two groups, no filter buttons: ' + L.h2.join('|'));
  expect(L.cards.join('|') === '1:RB 12 Sample Street, Rbvale|2:RB 3 Context Crescent, Rbvale|3:RB 20 Model Road, Rbvale|4:8 Placeholder Place, Rbvale' && L.groups.join() === 'sold=1,2,3,listed=4', 'numbered straight through, sold first, though Tim\'s order put the home for sale first: ' + JSON.stringify([L.cards, L.groups]));
  expect(L.tags['8 Placeholder Place, Rbvale'] === 'For sale now' && L.big['8 Placeholder Place, Rbvale'] === 'Enquiries over $695,000 / Listed ' + longDate(day(26)) + ', 26 days on the market at ' + TODAY, 'the for-sale card: ' + L.big['8 Placeholder Place, Rbvale']);
  expect(L.dots.join() === '1circle,2diamond,3circle,4square' && L.figures.join('|') === '1:RB 12 Sample Street, Rbvale:Sold|2:RB 3 Context Crescent, Rbvale:For context only, not comparable|3:RB 20 Model Road, Rbvale:Sold|4:8 Placeholder Place, Rbvale:For sale now', 'the chart and its figures use the same numbers: ' + JSON.stringify([L.dots, L.figures]));
  expect(/For sale now/.test(L.legend) && !/On the market/.test(L.legend), 'the key says "For sale now": ' + L.legend);
  expect(L.suburbTags.join('|') === '1:Comparable 1 RB 12 Sample Street, Rbvale|3:Comparable 3 RB 20 Model Road, Rbvale', '"Comparable N" in the suburb\'s sales: ' + JSON.stringify(L.suburbTags));
  expect(/, and one home is for sale now\.$/.test(L.lede), 'the line under the price evidence: ' + L.lede);
  expect(!(await side(p)), 'live page: no sideways scroll at 390 px, light');
  const live0 = await drawn(p);

  // ── 2. the Comparables screen ──
  await p.goto(PB + 'appraisals/' + AV + '/comps'); await wait(p, 1500); await shot(p, 'screen_390_light');
  const screen = () => p.evaluate(() => ({ rows: [...document.querySelectorAll('#cmpList > li')].map(r => r.classList.contains('cmp-grp-h') ? '[' + r.textContent + ']' : (r.querySelector('.apv-comp-n') || { textContent: '-' }).textContent + ':' + r.querySelector('.cmp-what strong').textContent),
    up: [...document.querySelectorAll('[data-cmp-move="-1"]')].map(x => x.disabled ? 0 : 1).join(''), down: [...document.querySelectorAll('[data-cmp-move="1"]')].map(x => x.disabled ? 0 : 1).join(''),
    head: [...document.querySelectorAll('#main h2')].map(x => x.textContent).find(t => /comparables rule/.test(t)), line: (document.querySelector('#cmpRuleLine') || {}).textContent,
    rule: [...document.querySelectorAll('#cmpRuleList li')].map(x => x.dataset.kind + ':' + x.textContent), lsLine: ([...document.querySelectorAll('.cmp-row')].find(r => /Placeholder/.test(r.textContent)) || { querySelector: () => ({}) }).querySelector('.cmp-what .small').textContent }));
  let sc = await screen(); out.screen = sc;
  expect(sc.rows.join('|') === '[Recent sales]|1:RB 12 Sample Street, Rbvale|2:RB 3 Context Crescent, Rbvale|3:RB 20 Model Road, Rbvale|[For sale now]|4:8 Placeholder Place, Rbvale', 'Tim\'s screen: sold first, then for sale, with the vendor\'s numbers and a label over each group: ' + sc.rows.join('|'));
  expect(sc.up === '0110' && sc.down === '1100', 'Up and Down move a home within its own group only: ' + sc.up + ' ' + sc.down);
  expect(sc.head === 'The comparables rule: sold homes' && /five nearby sales of sold homes/.test(sc.line) && /Homes for sale now are never counted/.test(sc.line), 'the checker\'s heading and line say it counts sold homes: ' + sc.head + ' / ' + sc.line);
  expect(!sc.rule.some(x => /No home for sale now/.test(x)) && sc.rule.some(x => /^err:Only 2 nearby sales of sold homes/.test(x)), 'the checker counts the two nearby sold homes, never the home for sale: ' + JSON.stringify(sc.rule));
  expect(sc.lsLine === 'Enquiries over $695,000, listed ' + new Date(day(26) + 'T12:00:00').toLocaleDateString('en-NZ', { weekday: 'short', day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }) + ', 26 days on the market, Within 750 m', 'the row\'s line for a home for sale: ' + sc.lsLine);

  // ── 3. the editor: the for-sale fields ──
  await p.click('#cmpEdit-' + L1); await wait(p, 500);
  const ed = () => p.evaluate(() => { const v = i => (document.getElementById(i) || {}); return { sold: v('cfSoldBox').hidden, sale: v('cfSaleBox').hidden, method: v('cfLsMethod').value, opts: [...document.querySelectorAll('#cfLsMethod option')].map(o => o.textContent).join('|'), own: v('cfLsOwnWrap').hidden,
    priceHidden: v('cfLsPriceWrap').hidden, price: v('cfLsPrice').value, listed: v('cfLsListed').value, dom: v('cfLsDom').value, ph: v('cfLsDom').placeholder, hint: v('cfLsDomHint').textContent,
    labels: [...document.querySelectorAll('#cfSaleBox label.f')].map(l => l.textContent).join('|') }; });
  let e = await ed(); out.ed0 = e;
  expect(e.sold === true && e.sale === false && e.method === 'Enquiries over' && e.opts === 'Not set yet|Enquiries over|Asking price|Offers over|By negotiation|Deadline sale|Auction|Tender|Other (your own words)' && e.own === true,
    'a home for sale\'s editor: the marketing method from the short list, plus Other: ' + JSON.stringify(e));
  expect(!e.priceHidden && e.price === '695000' && e.listed === day(26) && e.dom === '' && e.ph === '26' && e.hint === 'Worked out from the date' && e.labels === 'Marketing method|In your own words|Advertised price|Date listed|Days on market|Agency', 'advertised price, date listed, and days on market worked out as the placeholder: ' + JSON.stringify(e));
  expect(!(await side(p)), 'the editor: no sideways scroll at 390 px'); await shot(p, 'editor_390_light');
  await p.selectOption('#cfLsMethod', 'Auction'); e = await ed();
  expect(e.priceHidden && e.own, 'Auction: no advertised price field');
  await p.selectOption('#cfLsMethod', 'other'); e = await ed();
  expect(!e.priceHidden && !e.own, 'Other: his own words, and the price');
  // after the second review: the price box follows his own words as he types, by the card's own rule
  const noteHidden = () => p.evaluate(() => document.getElementById('cfLsNoPrice').hidden);
  await p.fill('#cfLsOwn', 'Tenders close 12 December'); e = await ed();
  expect(e.priceHidden && !(await noteHidden()) && /shows no price/.test(await p.textContent('#cfLsNoPrice')), 'his own words that carry no price: the price box goes and a line says why');
  await p.fill('#cfLsOwn', 'Asking price, negotiable'); e = await ed();
  expect(!e.priceHidden && (await noteHidden()), 'his own words that carry a price: the price box is back');
  await p.fill('#cfLsOwn', ''); await p.click('#cfSave'); await wait(p, 300);
  expect(/Write the marketing method in your own words/.test((await note(p, 'cfSave')) || ''), 'Other with no words: refused, in plain words');
  await p.selectOption('#cfLsMethod', 'Auction'); await p.fill('#cfLsListed', day(10)); await wait(p, 100); e = await ed();
  expect(e.ph === '10', 'a new date: the placeholder follows: ' + e.ph);
  await p.fill('#cfLsDom', '4000'); await p.click('#cfSave'); await wait(p, 300);
  expect(/Days on market: a whole number from 0 to 3650/.test((await note(p, 'cfSave')) || ''), 'days over 3650: refused');
  await p.fill('#cfLsDom', '30'); await wait(p, 100); e = await ed();
  expect(e.hint === 'Your figure. Clear it to work it out from the date.', 'typed days: the hint says it is his figure: ' + e.hint);
  await p.click('#cfSave'); await wait(p, 900);
  let d = await db(p), l1 = d.appraisal_comps.find(c => c.id === L1);
  expect(l1.method === 'Auction' && l1.days_on_market === 30 && l1.listed_on === day(10) && l1.price === 695000 && l1.status === 'listed' && l1.sold_on == null && l1.days_to_sell == null, 'saved: the method, his days and the date; the stored price kept (not shown for an auction): ' + JSON.stringify(l1));
  // a sold comparable's editor is as before
  await p.click('#cmpEdit-' + S1); await wait(p, 500);
  out.soldEd = await p.evaluate(() => ({ sold: document.getElementById('cfSoldBox').hidden, sale: document.getElementById('cfSaleBox').hidden, labels: [...document.querySelectorAll('#cfSoldBox label.f')].map(l => l.textContent).join('|'), price: document.getElementById('cfPrice').value }));
  expect(out.soldEd.sold === false && out.soldEd.sale === true && out.soldEd.labels === 'Price (sold, or asking)|Method|Date sold|Date listed|Days to sell|Agency' && out.soldEd.price === '742000', 'a sold comparable keeps its fields exactly as now: ' + JSON.stringify(out.soldEd));
  // switching the status shows the other fields
  await p.selectOption('#cfStatus', 'listed'); out.switch = await p.evaluate(() => [document.getElementById('cfSoldBox').hidden, document.getElementById('cfSaleBox').hidden]);
  expect(out.switch.join() === 'true,false', 'changing the status to For sale now shows the for-sale fields');
  await p.click('#cfCancel'); await wait(p, 600);

  // ── 4. Add a home for sale, typed by hand ──
  await p.click('#cmpSaleOpen'); await wait(p, 600); await shot(p, 'add_390_light');
  out.add = await p.evaluate(() => ({ form: !!document.querySelector('#cmpSaleForm'), url: document.querySelectorAll('#cmpSaleForm input[type=url]').length + document.querySelectorAll('#cmpSaleForm [placeholder^="https"]').length,
    labels: [...document.querySelectorAll('#cmpSaleForm label.f')].map(l => l.textContent).join('|'), note: document.querySelector('#cmpSaleNote').textContent }));
  expect(out.add.form && out.add.url === 0 && out.add.labels === 'Address|Suburb|How near|Marketing method|In your own words|Advertised price|Date listed|Days on market|Bedrooms|Bathrooms|Floor area (m²)|Land (m²)', 'the short form, with no link field: ' + JSON.stringify(out.add));
  expect(/Relab report with current listings can also be uploaded/.test(out.add.note), 'the line about uploading a Relab report: ' + out.add.note);
  expect(!(await side(p)), 'the add form: no sideways scroll at 390 px');
  await p.click('#cfsSave'); await wait(p, 300);
  expect(/Add the address/.test((await note(p, 'cfsSave')) || ''), 'no address: refused');
  await p.fill('#cfsAddr', '29 Mock Avenue, Rbvale'); await p.selectOption('#cfsRing', 'suburb'); await p.selectOption('#cfsMethod', 'Asking price'); await p.fill('#cfsPrice', '$720,000'); await p.fill('#cfsListed', day(5));
  await p.fill('#cfsBeds', '3'); await p.fill('#cfsBaths', '1'); await p.fill('#cfsFloor', '118'); await p.fill('#cfsLand', '540');
  await p.click('#cfsSave'); await wait(p, 900);
  d = await db(p); const L2 = d.appraisal_comps.find(c => c.address === '29 Mock Avenue, Rbvale');
  expect(L2 && L2.status === 'listed' && L2.method === 'Asking price' && L2.price === 720000 && L2.listed_on === day(5) && L2.days_on_market == null && L2.bedrooms === 3 && L2.bathrooms === 1 && L2.floor_m2 === 118 && L2.land_m2 === 540 && L2.ring === 'suburb' && L2.source === 'tim' && L2.suburb === 'Rbvale',
    'added as a home for sale: ' + JSON.stringify(L2));
  expect(!(d.market_sales || []).some(s => /Mock Avenue|Placeholder/.test(s.address)), 'a home for sale is never filed to the Sales library');
  sc = await screen(); expect(sc.rows.join('|') === '[Recent sales]|1:RB 12 Sample Street, Rbvale|2:RB 3 Context Crescent, Rbvale|3:RB 20 Model Road, Rbvale|[For sale now]|4:8 Placeholder Place, Rbvale|5:29 Mock Avenue, Rbvale', 'the new home for sale sits last, numbered 5: ' + sc.rows.join('|'));
  // Up and Down within the group: the order written is the grouped one, so position and grouping always agree from then on
  await p.click('#cmpDown-' + L1); await wait(p, 900);
  sc = await screen(); d = await db(p);
  const pos = d.appraisal_comps.filter(c => c.appraisal_id === AV).sort((a, b2) => a.position - b2.position).map(c => c.address.split(',')[0]);
  expect(sc.rows.join('|') === '[Recent sales]|1:RB 12 Sample Street, Rbvale|2:RB 3 Context Crescent, Rbvale|3:RB 20 Model Road, Rbvale|[For sale now]|4:29 Mock Avenue, Rbvale|5:8 Placeholder Place, Rbvale'
    && pos.join('|') === 'RB 12 Sample Street|RB 3 Context Crescent|RB 20 Model Road|29 Mock Avenue|8 Placeholder Place', 'moved within its group, and the positions written in the grouped order: ' + JSON.stringify([sc.rows, pos]));

  // ── 5. a report read today with a current listing ──
  out.review = await p.evaluate(() => [...document.querySelectorAll('.cmp-review .cd')].map(x => x.textContent));
  expect(out.review[1] === 'Page 2: Rbvale, asking $640,000, listed ' + longDate(day(9)) + ', Asking price, 3 bed', 'the reader\'s current listing in the review list: ' + JSON.stringify(out.review));
  await p.evaluate(() => { document.querySelectorAll('[data-rv-c]').forEach(i => { if (!i.checked) i.click(); }); }); await p.click('#rvImp-RP1'); await wait(p, 1000);
  d = await db(p); const R2 = d.appraisal_comps.find(c => c.address === 'RB 11 Listing Road, Rbvale'), R1 = d.appraisal_comps.find(c => c.address === 'RB 40 Read Road, Rbvale');
  expect(R2 && R2.status === 'listed' && R2.method === 'Asking price' && R2.listed_on === day(9) && R2.price === 640000 && R2.source === 'relab' && R1 && R1.status === 'sold', 'the report\'s listing comes in as status listed, with its method and listing date: ' + JSON.stringify(R2));
  sc = await screen(); expect(sc.rows.indexOf('[For sale now]') === 5 && sc.rows[sc.rows.length - 1] === '7:RB 11 Listing Road, Rbvale' && sc.rows[4] === '4:RB 40 Read Road, Rbvale', 'the imported sale joins the sales and the listing the homes for sale: ' + sc.rows.join('|'));
  // tick the comparisons so the page is clean, then read the live page again
  await edit(p, `d.appraisal_comps.forEach(c => { c.compare_text = c.compare_text || 'Much the same as yours.'; c.compare_ticked = true; c.ring = c.ring || 'suburb'; });`);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  L = await read(p); out.live2 = L;
  expect(L.big['8 Placeholder Place, Rbvale'] === 'Auction / Listed ' + longDate(day(10)) + ', 30 days on the market at ' + TODAY && L.big['29 Mock Avenue, Rbvale'] === 'Asking price $720,000 / Listed ' + longDate(day(5)) + ', 5 days on the market at ' + TODAY
    && L.big['RB 11 Listing Road, Rbvale'] === 'Asking price $640,000 / Listed ' + longDate(day(9)) + ', 9 days on the market at ' + TODAY, 'the for-sale cards: his typed days, and days worked out: ' + JSON.stringify(L.big));
  expect(L.dots.join() === '1circle,2diamond,3circle,4circle,5square,7square' && !L.dots.includes('6square'), 'the auction home has no square; the rest keep their numbers: ' + L.dots.join());
  const live = await drawn(p);
  expect(live !== live0, 'the page changed with the edits');

  // ── 6. Send: look 11, the groups and the days sealed; the copy and the vendor's page draw exactly as the live page ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  out.sealed = S && S.content.comps.map(c => c.address.split(',')[0] + (c.days_on_market != null ? '=' + c.days_on_market + '@' + c.days_at : ''));
  expect(S && S.content.look === 21 && out.sealed.join('|') === 'RB 12 Sample Street|RB 3 Context Crescent|RB 20 Model Road|RB 40 Read Road|29 Mock Avenue=5@' + day(0) + '|8 Placeholder Place=30@' + day(0) + '|RB 11 Listing Road=9@' + day(0),
    'sealed at the current look (21), sold first, each home for sale with its days fixed: ' + JSON.stringify(out.sealed));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'copy_390_light');
  const copy = await drawn(p); out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same, 'Tim\'s look at the sealed copy draws exactly as his live page did at Send');
  for (const scheme of ['light', 'dark']) {
    const Y = await mk(390, scheme); await signIn(Y.p, OWNER, await db(p));
    await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'vendor_390_' + scheme);
    if (scheme === 'light') { const v = await drawn(Y.p); out.vendorSame = v === live; if (!out.vendorSame) { let i = 0; while (v[i] === live[i]) i++; out.vendorDiff = { live: live.slice(Math.max(0, i - 120), i + 200), vendor: v.slice(Math.max(0, i - 120), i + 200) }; } expect(out.vendorSame, 'the vendor\'s page draws exactly the same'); }
    out['tag_' + scheme] = await Y.p.evaluate(() => { const t = document.querySelector('#apvDoc .apv-comp[data-st="listed"] .apv-tag.st-listed'), cs = t && getComputedStyle(t), card = document.querySelector('#apvDoc .apv-comp[data-st="listed"]');
      return t ? { text: t.textContent, color: cs.color, bg: cs.backgroundColor, cardBg: getComputedStyle(card).backgroundColor, scheme: matchMedia('(prefers-color-scheme: dark)').matches } : null; });
    expect(out['tag_' + scheme] && out['tag_' + scheme].text === 'For sale now' && out['tag_' + scheme].scheme === (scheme === 'dark') && out['tag_' + scheme].color !== out['tag_' + scheme].bg, scheme + ': the for-sale tag is drawn and readable: ' + JSON.stringify(out['tag_' + scheme]));
    expect(!(await side(Y.p)), 'the vendor\'s page with for-sale cards: no sideways scroll at 390 px, ' + scheme);
    await Y.ctx.close();
  }
  expect(out.tag_light && out.tag_dark && out.tag_light.cardBg !== out.tag_dark.cardBg, 'light and dark draw differently');

  // ── 7. a copy sealed at look 10 still draws the one list, as it was ──
  await edit(p, `const s = d.appraisal_snapshots[0]; s.content.look = 10; const L = s.content.comps.filter(c => c.status === 'listed'); s.content.comps = [L[1]].concat(s.content.comps.filter(c => c.status !== 'listed'), [L[0], L[2]]); s.content.comps.forEach(c => { delete c.days_on_market; delete c.days_at; });`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'old_copy_390_light');
  const O = await read(p); out.old = O;
  expect(O.h2.includes('Sales and current listings') && !O.h2.includes('Recent sales') && !O.h2.includes('For sale now') && O.filters.join('|') === 'All|Sold|On the market', 'a look-10 copy: the one list with All / Sold / On the market: ' + JSON.stringify([O.h2, O.filters]));
  expect(O.cards[0] === '1:8 Placeholder Place, Rbvale' && O.tags['8 Placeholder Place, Rbvale'] === 'On the market' && O.big['8 Placeholder Place, Rbvale'] === 'Asking $695,000 / On the market since ' + longDate(day(10)) + ', Auction', 'a look-10 copy: numbered in its sealed order, "On the market", as before: ' + JSON.stringify([O.cards, O.big['8 Placeholder Place, Rbvale']]));
  expect(/, and 3 are on the market now\.$/.test(O.lede), 'a look-10 copy keeps its words: ' + O.lede);
  await X.ctx.close();

  // ── 8. Tim's screen in dark at 390 px ──
  const Z = await mk(390, 'dark'); await signIn(Z.p, TIM, SEED());
  await Z.p.goto(PB + 'appraisals/' + AV + '/comps'); await wait(Z.p, 1500); await Z.p.click('#cmpEdit-' + L1); await wait(Z.p, 500); await shot(Z.p, 'editor_390_dark');
  expect(!(await side(Z.p)), 'Tim\'s screen with the for-sale editor: no sideways scroll at 390 px, dark');
  await Z.p.click('#cmpSaleOpen'); await wait(Z.p, 500); expect(!(await side(Z.p)), 'the add form: no sideways scroll at 390 px, dark'); await shot(Z.p, 'add_390_dark');
  await Z.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
