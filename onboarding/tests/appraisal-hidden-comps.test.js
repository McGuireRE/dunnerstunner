// "Tables follow the comparables" (Tim, 30 November 2026), against the mock database, with invented data only. A comparable Tim has
// hidden (shown false) drops out of everything drawn from the comparables: its card, its "Yours" table and chips, the price dots and
// their "See the figures" table, and any "Comparable N" in the suburb's sales, and the shown ones are numbered 1 to n (on the vendor's
// page and on Tim's Comparables screen alike). The live page and the copy sealed at Send draw exactly the same, and a copy already sent
// never changes when Tim later shows the hidden one again. Also: comparables with the same position are drawn in the order Send seals
// them (position, then when added, then id). Screenshots: tests/out/appraisal_hidden_comps_*.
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
const AV = '11111111-aaaa-4aaa-8aaa-0000000000h1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000h1';
const C1 = '33333333-cccc-4ccc-8ccc-0000000000h1', C2 = '33333333-cccc-4ccc-8ccc-0000000000h2', C3 = '33333333-cccc-4ccc-8ccc-0000000000h3', C4 = '33333333-cccc-4ccc-8ccc-0000000000h0';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const HIDDEN = 'RB-HIDDEN 7 Ghost Lane, Rbvale';
const fv = (id, key, value, source) => ({ id, property_id: P1, key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const pr = (key, vid) => ({ property_id: P1, key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: false });
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  private_note: 'TIM-ONLY ' + id, ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const sale = (i, on, price, address) => ({ id: 'MS' + i, suburb: 'Rbvale', sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i, property_type: 'house', days_to_sell: 10 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Hide Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000h1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [1, 2, 3, 4].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council')],
  property_profile: [pr('pBath', 'F1'), pr('pLand', 'F2')],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Hide Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  // C4 and C1 share position 1: C4 was added later, so it comes second (position, then when added, then id), as Send seals them.
  // C2 is hidden, between the two shown ones, and has a sale of its own in the suburb's past year.
  appraisal_comps: [comp(C4, 1, 'RB 3 Later Road, Rbvale', 571000, { created_at: new Date(Date.now() + 1000).toISOString(), bedrooms: 2 }),
    comp(C1, 1, 'RB 12 Shown Road, Rbvale', 560000),
    comp(C2, 2, HIDDEN, 999000, { bedrooms: 6, bathrooms: 4, land_m2: 2000, floor_m2: 400, compare_text: 'RB-HIDDEN-CMP compares', compare_ticked: true, ad_text: 'RB-HIDDEN-AD words', shown: false }),
    comp(C3, 3, 'RB 30 Shown Road, Rbvale', 590000, { bedrooms: 4 })],
  appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  market_sales: [sale(1, day(3), 548000, 'RB 2 Other Road, Rbvale'), sale(2, day(30), 999000, HIDDEN), sale(3, day(40), 590000, 'RB 30 Shown Road, Rbvale'), sale(4, day(50), 560000, 'RB 12 Shown Road, Rbvale')] });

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
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_hidden_comps_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  // what the page draws from the comparables, read off the page
  const read = p => p.evaluate(() => { const D = document.querySelector('#apvDoc');
    return { cards: [...D.querySelectorAll('.apv-comp')].map(c => c.dataset.n + ':' + c.querySelector('h3').textContent), nums: [...D.querySelectorAll('.apv-comp .apv-comp-n')].map(x => x.textContent),
      yours: [...D.querySelectorAll('.apv-comp')].map(c => [...c.querySelectorAll('.apv-cmp-tbl tbody tr')].map(r => r.textContent).join('/')),
      chips: [...D.querySelectorAll('.apv-comp .apv-dtag')].map(x => x.textContent), dots: [...D.querySelectorAll('.mk-dots svg.mk-v.n .mk-dot')].map(x => x.dataset.n + '=' + x.dataset.price).sort(),
      figures: [...D.querySelectorAll('.mk-dots .mk-table tbody tr')].map(r => r.textContent), suburbTags: [...D.querySelectorAll('.apv-suburb tbody tr')].filter(r => r.dataset.compN).map(r => r.dataset.compN + ':' + r.children[1].textContent),
      lede: (D.querySelector('.apv-evidence .apv-lede') || {}).textContent || '' }; });

  // ── Tim writes it, and reads his live page ──
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live');
  const live = await drawn(p), L = await read(p); out.live = L;
  // its own sale stays in the suburb's list of every home sold (that list is every sale, not the comparables), but nowhere else
  // 089 (look 13): that list's sales are also the graph's pale dots, one for its row, with no number and nothing to say Tim looked at it
  const paleOnes = live.match(/<circle class="mk-other"[^>]*><title>[^<]*<\/title><\/circle>/g) || [];
  expect(paleOnes.filter(x => x.includes(HIDDEN)).length === 2 && new Set(paleOnes.map(x => x.replace(/ c[xy]="[^"]*"| r="[^"]*"|<title>.*<\/title>/g, ''))).size === 1, 'the hidden home\'s sale is a pale dot like any other (one in each drawing): ' + paleOnes.filter(x => x.includes(HIDDEN)).length);
  const noSuburb = live.replace(/<section class="apv-suburb">[\s\S]*?<\/section>/, '').replace(/<circle class="mk-other"[^>]*><title>[^<]*<\/title><\/circle>/g, '');
  expect(/RB-HIDDEN/.test(live) && !/RB-HIDDEN|999,000/.test(noSuburb), 'nothing of the hidden comparable anywhere on the live page outside the suburb\'s list of every sale and its pale dots (its card, Yours table, comparison, advertisement, dot, figures)');
  expect(L.cards.join('|') === '1:RB 12 Shown Road, Rbvale|2:RB 3 Later Road, Rbvale|3:RB 30 Shown Road, Rbvale' && L.nums.join() === '1,2,3', 'the shown ones numbered 1 to n, in the order Send seals them: ' + JSON.stringify(L.cards));
  expect(L.yours.length === 3 && L.yours.every(t => /^Bedrooms/.test(t)), 'a "Yours" table on each shown comparable only: ' + JSON.stringify(L.yours));
  expect(!L.chips.some(t => /6 more|This one has 3 more bedrooms|2,000/.test(t)), 'no chip from the hidden comparable: ' + JSON.stringify(L.chips));
  expect(L.dots.length === 3 && L.dots.join() === '1=560000,2=571000,3=590000' && L.figures.length === 3 && !L.figures.some(t => /RB-HIDDEN/.test(t)), 'the price dots and "See the figures": the shown three, numbered alike: ' + JSON.stringify([L.dots, L.figures]));
  expect(L.suburbTags.join('|') === '3:Comparable 3 RB 30 Shown Road, Rbvale|1:Comparable 1 RB 12 Shown Road, Rbvale', 'the suburb\'s sales: the hidden one\'s sale is listed as a sale, but never as a comparable, and the shown ones carry their own numbers: ' + JSON.stringify(L.suburbTags));
  out.hiddenRow = await p.evaluate(h => { const r = [...document.querySelectorAll('#apvDoc .apv-suburb tbody tr')].find(x => x.children[1].textContent === h); return r ? { tag: !!r.querySelector('.apv-tag'), cls: r.className } : null; }, HIDDEN);
  expect(out.hiddenRow && !out.hiddenRow.tag && !/apv-sub-comp/.test(out.hiddenRow.cls), 'the hidden comparable\'s own sale has no "Comparable N" tag: ' + JSON.stringify(out.hiddenRow));
  expect(/^3 comparable homes sold between \$560,000 and \$590,000/.test(L.lede), 'the line under the price evidence counts the shown ones only: ' + L.lede);
  // the "Comparable 7" case: the tag in the suburb table points at the card with the same number
  out.tagToCard = await p.evaluate(() => [...document.querySelectorAll('#apvDoc .apv-suburb tr[data-comp-n]')].map(r => { const n = r.dataset.compN, c = document.querySelector('#apvDoc .apv-comp[data-n="' + n + '"] h3'); return c && 'Comparable ' + n + ' ' + c.textContent === r.children[1].textContent; }));
  expect(out.tagToCard.length === 2 && out.tagToCard.every(Boolean), 'each "Comparable N" tag names the card numbered N');

  // ── Tim's Comparables screen numbers them as the vendor sees them ──
  await p.goto(PB + 'appraisals/' + AV + '/comps'); await wait(p, 1500); await shot(p, 'screen');
  out.screen = await p.evaluate(() => [...document.querySelectorAll('#cmpList .cmp-row')].map(r => (r.querySelector('.apv-comp-n') || { textContent: '-' }).textContent + ':' + r.querySelector('.cmp-what strong').textContent));
  expect(out.screen.join('|') === '1:RB 12 Shown Road, Rbvale|2:RB 3 Later Road, Rbvale|-:' + HIDDEN + '|3:RB 30 Shown Road, Rbvale', 'Tim\'s screen: the hidden one is listed, unnumbered; the shown ones carry the vendor\'s numbers: ' + JSON.stringify(out.screen));

  // ── Send: the sealed copy draws exactly as the live page did ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  const d = await db(p), S = (d.appraisal_snapshots || [])[0];
  expect(S && S.content.comps.map(c => c.id).join() === [C1, C4, C3].join() && !JSON.stringify(S.content.comps).includes('RB-HIDDEN'), 'sealed: the shown three, in order, never the hidden one: ' + JSON.stringify(S && S.content.comps.map(c => c.address)));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'copy');
  const copy = await drawn(p); out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same, 'Tim\'s look at the sealed copy draws exactly as his live page did at Send');
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'vendor');
  const vend = await drawn(Y.p); out.vendorSame = vend === live;
  expect(out.vendorSame, 'the vendor\'s page draws exactly the same');
  await Y.ctx.close();

  // ── later the hidden one is shown again (behind the guard): the copy already sent never changes ──
  await edit(p, `d.appraisal_comps.forEach(c => { c.shown = true; });`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  out.afterSame = (await drawn(p)) === copy;
  expect(out.afterSame, 'a copy already sent draws exactly as before when the hidden comparable is shown again');

  // ── the shared drawing on its own: a sealed copy that somehow carries a hidden one still leaves it out ──
  out.core = await p.evaluate(h => { const c = (id, n, a, shown) => ({ id, position: n, status: 'sold', address: a, price: 500000 + n, sold_on: '2026-10-01', bedrooms: 3, shown });
    const ev = { comps: [c('a', 1, 'RB core one', true), c('b', 2, h, false), c('d', 3, 'RB core three', undefined)], photos: {}, subject: { bedrooms: 3 },
      suburbSales: { suburb: 'Rbvale', from: '2025-12-01', to: '2026-11-30', area: 'Rbvale', rows: [{ sold_on: '2026-10-01', price: 500003, address: 'RB core three' }, { sold_on: '2026-10-02', price: 999, address: h }] } };
    const x = window.APPR.evidence(ev, {}); return { hidden: x.includes(h + '</h3>') || /Comparable 3/.test(x), three: /data-comp-n="2"/.test(x) && /Comparable 2<\/span> RB core three/.test(x), shown: window.APPR.shownComps(ev.comps).length,
      falseText: window.APPR.shownComps([{ shown: 'false' }, { shown: false }, { shown: true }, {}]).length }; }, HIDDEN);
  expect(!out.core.hidden && out.core.three && out.core.shown === 2 && out.core.falseText === 2, 'the shared drawing drops a hidden comparable and closes up the numbers: ' + JSON.stringify(out.core));
  expect(!(await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth)), 'no sideways scroll at 390 px');
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
