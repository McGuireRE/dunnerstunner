// "Before you sell" and the "as it is" estimate (Tim, 1 December 2026), against the mock database with invented data only. Tim adds,
// edits, reorders and removes recommendations on the set-up screen, and a second part is named "With the work done" (the first "As it
// is"). The appraisal draws them directly above the price, with their tags, rough costs and who can do them, and "The range below
// assumes this work is done." with two ranges; with none, no section and no chip. Two ranges draw two piles of cherries, the "as it is"
// pile first, its photo at 70 per cent; one range draws one pile as before. Send seals it all (look 6) and the copy draws exactly as the
// live page; a copy sealed before (look 5) draws as it was sealed: no section, two piles of the same size. 390 px, light and dark, no
// sideways scroll. Screenshots: tests/out/appraisal_before_you_sell_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const { pairLayout, checkPair } = require('./cherry-pair-check.js');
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
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false,
  buyers: { ticked: true, text: 'RB buyers who love a garden.', tags: ['Gardeners'] } };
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
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    // Tim's cherries photo, so the piles draw as the vendor sees them
    await ctx.route(PK + '/onboarding/assets/cherries.webp', r => r.fulfill({ contentType: 'image/webp', headers: { 'Access-Control-Allow-Origin': '*' }, body: fs.readFileSync(path.join(__dirname, '..', 'assets', 'cherries.webp')) }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_before_you_sell_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  // what the page draws from the comparables, read off the page
  const read = p => p.evaluate(() => { const D = document.querySelector('#apvDoc');
    return { cards: [...D.querySelectorAll('.apv-comp')].map(c => c.dataset.n + ':' + c.querySelector('h3').textContent), nums: [...D.querySelectorAll('.apv-comp .apv-comp-n')].map(x => x.textContent),
      yours: [...D.querySelectorAll('.apv-comp')].map(c => [...c.querySelectorAll('.apv-cmp-tbl tbody tr')].map(r => r.textContent).join('/')),
      chips: [...D.querySelectorAll('.apv-comp .apv-dtag')].map(x => x.textContent), dots: [...D.querySelectorAll('.mk-dots svg.mk-v.n .mk-dot')].map(x => x.dataset.n + '=' + x.dataset.price),
      figures: [...D.querySelectorAll('.mk-dots .mk-table tbody tr')].map(r => r.textContent), suburbTags: [...D.querySelectorAll('.apv-suburb tbody tr')].filter(r => r.dataset.compN).map(r => r.dataset.compN + ':' + r.children[1].textContent),
      lede: (D.querySelector('.apv-evidence .apv-lede') || {}).textContent || '' }; });


  const heads = p => p.evaluate(() => [...document.querySelectorAll('#apvDoc h2')].map(x => x.textContent));
  const chips = p => p.evaluate(() => [...document.querySelectorAll('.apv-jump .apv-chip')].map(x => x.textContent));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const prepRead = p => p.evaluate(() => [...document.querySelectorAll('#apvDoc .apv-prep-i')].map(li => ({ tag: li.querySelector('.apv-tag').textContent, what: li.querySelector('h3').textContent,
    why: (li.querySelector('h3 + p') || {}).textContent || '', dl: [...li.querySelectorAll('.apv-prep-dl div')].map(d => d.querySelector('dt').textContent + '=' + d.querySelector('dd').textContent).join(';') })));
  const piles = p => p.evaluate(() => { const g = document.querySelector('#apvDoc .apv-opinion .apv-pyrs'); if (!g) return null;
    return { cls: g.className, group: g.getAttribute('aria-label') || '', figs: [...g.querySelectorAll('.apv-cher')].map(f => { const s = [...f.querySelectorAll('.apv-cher-svg')].find(x => getComputedStyle(x).display !== 'none');
      const img = s.querySelector('image'), k = s.getBoundingClientRect().width / s.viewBox.baseVal.width;
      return { small: f.classList.contains('small'), cap: (f.querySelector('.apv-pyr-cap') || {}).textContent || '', imgW: Math.round(img.getBoundingClientRect().width), labelPx: Math.min(...[...s.querySelectorAll('text')].map(t => parseFloat(getComputedStyle(t).fontSize) * k)),
        hi: (s.querySelector('.apv-cher-hi') || {}).textContent, lo: (s.querySelector('.apv-cher-lo') || {}).textContent, right: Math.round(f.getBoundingClientRect().right) }; }) }; });

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  // ── the set-up screen: add, edit, reorder and remove ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500);
  expect(await p.evaluate(() => /None yet/.test(document.querySelector('#apsPreps').textContent)), 'the set-up says when there are none');
  for (let i = 0; i < 4; i++) { await p.evaluate(() => document.querySelector('#apsAddPrep').click()); await wait(p, 150); }
  const fill = async (i, what, why, cost, who, tag) => { await p.fill('#apsPrepWhat' + i, what); await p.fill('#apsPrepWhy' + i, why); await p.fill('#apsPrepCost' + i, cost); await p.fill('#apsPrepWho' + i, who); await p.evaluate(([i, tag]) => document.querySelector(`input[name="apsPrepTag${i}"][value="${tag}"]`).click(), [i, tag]); };
  await fill(0, 'RB paint the front door', 'RB the first thing buyers see.', 'About $2,500', 'A painter', 'plan');
  await fill(1, 'RB REMOVE ME', '', '', '', 'rec');
  await fill(2, 'RB tidy the garden', 'RB buyers picture summer here.', 'To be quoted', '', 'rec');
  await fill(3, 'RB declutter the hallway', '', '', 'Built into the marketing', 'rec');
  await p.evaluate(() => document.querySelector('[data-aps-prep-up="3"]').click()); await wait(p, 150);   // declutter moves above the garden
  await p.evaluate(() => document.querySelector('[data-aps-prep-rm="1"]').click()); await wait(p, 150);   // the one to remove goes
  out.setupOrder = await p.evaluate(() => [...document.querySelectorAll('[id^="apsPrepWhat"]')].map(x => x.value));
  expect(out.setupOrder.join('|') === 'RB paint the front door|RB declutter the hallway|RB tidy the garden', 'added, edited, reordered and removed on screen, the words kept: ' + out.setupOrder.join('|'));
  // a second part: "As it is" and "With the work done"
  await p.fill('#apsLo0', '520000'); await p.fill('#apsHi0', '560000');
  await p.evaluate(() => document.querySelector('#apsAddPart').click()); await wait(p, 200);
  out.parts = await p.evaluate(() => [0, 1].map(i => document.querySelector('#apsPart' + i).value));
  expect(out.parts.join('|') === 'As it is|With the work done', 'a second part is named "With the work done" and the first "As it is": ' + out.parts.join('|'));
  await p.fill('#apsLo1', '565000'); await p.fill('#apsHi1', '610000');
  expect(!(await side(p)), 'the set-up screen at 390 px: no sideways scroll');
  await p.locator('#apsPreps').screenshot({ path: path.join(__dirname, 'out', 'appraisal_before_you_sell_setup_390_light.png') });
  // a recommendation with words but no "what to do" is refused
  await p.evaluate(() => document.querySelector('#apsAddPrep').click()); await wait(p, 150); await p.fill('#apsPrepWhy3', 'RB why with no what');
  await p.evaluate(() => document.querySelector('#apsSave').click()); await wait(p, 600);
  out.noWhat = await p.evaluate(() => document.body.innerText.includes('Each recommendation in Before you sell needs what to do.'));
  expect(out.noWhat, 'a recommendation needs what to do');
  await p.evaluate(() => document.querySelector('[data-aps-prep-rm="3"]').click()); await wait(p, 150);
  await p.evaluate(() => document.querySelector('#apsSave').click()); await wait(p, 1200);
  let d = await db(p); const R = d.appraisal_views[0];
  out.stored = { prep: R.setup.prep.map(x => x.what + '/' + x.tag), secs: R.sections.map(s => s.type === 'heading' ? 'h:' + s.text : s.type) };
  expect(out.stored.prep.join('|') === 'RB paint the front door/plan|RB declutter the hallway/rec|RB tidy the garden/rec', 'kept with the set-up, in Tim\'s order: ' + out.stored.prep.join('|'));
  const pi = out.stored.secs.indexOf('prep');
  expect(pi >= 0 && out.stored.secs[pi + 1] === 'h:The price estimate', 'written as one section, directly above the price heading: ' + out.stored.secs.join(','));

  // ── the appraisal, live ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000); await shot(p, 'live');
  const live = await drawn(p);
  out.heads = await heads(p); out.chips = await chips(p);
  const hp = out.heads.indexOf('Before you sell');
  expect(hp >= 0 && out.heads[hp + 1] === 'The price estimate' && out.heads.indexOf('The price evidence at a glance') < hp, 'drawn directly above the price, after the evidence: ' + out.heads.join('|'));
  expect(out.chips.includes('Before you sell'), 'a jump chip: ' + out.chips.join('|'));
  out.items = await prepRead(p);
  expect(JSON.stringify(out.items) === JSON.stringify([{ tag: 'Your plan', what: 'RB paint the front door', why: 'RB the first thing buyers see.', dl: 'Rough cost=About $2,500;Who can do it=A painter' },
    { tag: 'Recommended', what: 'RB declutter the hallway', why: '', dl: 'Who can do it=Built into the marketing' }, { tag: 'Recommended', what: 'RB tidy the garden', why: 'RB buyers picture summer here.', dl: 'Rough cost=To be quoted' }]),
    'each with its tag, why, rough cost and who can do it (blank ones left out): ' + JSON.stringify(out.items));
  out.tie = await p.evaluate(() => (document.querySelector('#apvDoc .apv-prep-tie') || {}).textContent || '');
  expect(out.tie === 'The range below assumes this work is done.', 'two ranges: the line tying it to the price: ' + out.tie);
  out.prepText = await p.evaluate(() => document.querySelector('#apvDoc .apv-prep').textContent);
  expect(!/\bI\b|\bmy\b|\bme\b/i.test(out.prepText.replace(/RB [^.]*\./g, '')), 'no "I" or "my" in the section\'s own words: ' + out.prepText);
  out.piles = await piles(p);
  const P = out.piles;
  expect(P && /\bpair\b/.test(P.cls) && P.figs.length === 2 && P.figs[0].small && !P.figs[1].small, 'two ranges: two piles, the smaller first: ' + JSON.stringify(P && P.figs.map(f => f.small)));
  expect(P && P.figs[0].cap === 'As it is $520,000 to $560,000' && P.figs[1].cap === 'With the work done $565,000 to $610,000' && P.figs[0].hi === '$560,000' && P.figs[0].lo === '$520,000' && P.figs[1].hi === '$610,000' && P.figs[1].lo === '$565,000',
    'each pile labelled with its name and figures: ' + JSON.stringify(P && P.figs.map(f => [f.cap, f.lo, f.hi])));
  expect(P && Math.abs(P.figs[0].imgW / P.figs[1].imgW - 0.7) < 0.03, 'the smaller pile is the same photo at about 70 per cent: ' + (P && P.figs[0].imgW + '/' + P.figs[1].imgW));
  expect(P && P.figs.every(f => f.labelPx >= 12 && f.right <= 390), 'both piles\' labels readable (at least 12 px) and inside the screen: ' + JSON.stringify(P && P.figs.map(f => [Math.round(f.labelPx * 10) / 10, f.right])));
  expect(P && P.group === 'Two price estimates. As it is: $520,000 to $560,000. With the work done: $565,000 to $610,000.', 'screen readers hear both ranges: ' + (P && P.group));
  expect(!(await side(p)), '390 px light: no sideways scroll');
  // the pair laid out (Tim, 1 December 2026): on a phone stacked, each with its heading, the explainer once
  checkPair(await pairLayout(p), 'the pair at 390 light', false, expect);
  await p.locator('#apvDoc .apv-prep').screenshot({ path: path.join(__dirname, 'out', 'appraisal_before_you_sell_section_390_light.png') });
  await p.locator('#apvDoc .apv-opinion .apv-pyrs').screenshot({ path: path.join(__dirname, 'out', 'appraisal_before_you_sell_piles_390_light.png') });

  // ── dark ──
  const Dk = await mk(390, 'dark'); await signIn(Dk.p, TIM, await db(p));
  await Dk.p.goto(PB + 'appraisals/' + AV); await wait(Dk.p, 2000);
  expect(!(await side(Dk.p)), '390 px dark: no sideways scroll');
  checkPair(await pairLayout(Dk.p), 'the pair at 390 dark', false, expect);
  out.dark = await Dk.p.evaluate(() => { const li = document.querySelector('#apvDoc .apv-prep-i'), c = getComputedStyle(li), h = getComputedStyle(li.querySelector('h3'));
    return { bg: c.backgroundColor, ink: h.color, body: getComputedStyle(document.body).backgroundColor }; });
  expect(out.dark.bg !== 'rgb(255, 255, 255)' && out.dark.ink !== 'rgb(0, 0, 0)', 'dark mode: the cards and words follow the theme: ' + JSON.stringify(out.dark));
  await Dk.p.locator('#apvDoc .apv-prep').screenshot({ path: path.join(__dirname, 'out', 'appraisal_before_you_sell_section_390_dark.png') });
  await Dk.p.locator('#apvDoc .apv-opinion .apv-pyrs').screenshot({ path: path.join(__dirname, 'out', 'appraisal_before_you_sell_piles_390_dark.png') });
  await Dk.ctx.close();
  // wide, light and dark: side by side, plates on one line, headings level
  for (const scheme of ['light', 'dark']) { const W = await mk(1280, scheme); await signIn(W.p, TIM, await db(p));
    await W.p.goto(PB + 'appraisals/' + AV); await wait(W.p, 2000);
    const L = await pairLayout(W.p); out['pair1280' + scheme] = L && { plateGap: L.plateGap, capGap: L.capGap, ratio: L.ratio };
    checkPair(L, 'the pair at 1280 ' + scheme, true, expect);
    expect(!(await W.p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth)), '1280 ' + scheme + ': no sideways scroll');
    await W.p.locator('#apvDoc .apv-opinion .apv-pyrs').screenshot({ path: path.join(__dirname, 'out', 'appraisal_before_you_sell_piles_1280_' + scheme + '.png') });
    await W.ctx.close(); }

  // ── Send: sealed at look 6, drawn exactly as the live page ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  const sp = S && S.content.sections.find(s => s.type === 'prep');
  expect(S && S.content.look === 21 && sp && sp.items.length === 3 && sp.items.every(x => Object.keys(x).every(k => ['what', 'why', 'cost', 'who', 'tag'].includes(k))), 'sealed at the current look (17, from 119) with the recommendations, their vendor fields only: ' + JSON.stringify(S && [S.content.look, sp]));
  expect(S && !JSON.stringify(S.content).includes('TIM-ONLY') && !('prep' in (S.content.setup || {})), 'nothing private or from the set-up sealed');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  out.same = (await drawn(p)) === live;
  expect(out.same, 'the copy sealed now draws exactly as the live page did');
  out.planWords = await p.evaluate(() => [...document.querySelectorAll('[data-plan-box] input, [data-plan-box] button:not([data-pkg])')].filter(x => !x.disabled).map(x => x.outerHTML.slice(0, 80)));
  expect(!out.planWords.length && (await p.$$('[data-plan-box] .pk-packs [data-pkg]')).length > 1, 'on the sent copy he reads the plans, and nothing offers a change: ' + JSON.stringify(out.planWords));
  const V = await mk(390); await signIn(V.p, OWNER, d);
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2000); await shot(V.p, 'vendor');
  out.vendor = { heads: await heads(V.p), piles: ((await piles(V.p)) || {}).figs };
  expect(out.vendor.heads.includes('Before you sell') && out.vendor.piles && out.vendor.piles.length === 2 && out.vendor.piles[0].small, 'the vendor\'s page: the section and the two piles');
  await V.ctx.close();

  // ── a copy sealed before (look 5): exactly as it was sealed ──
  await edit(p, `const s = d.appraisal_snapshots[0]; s.content.look = 5; s.content.sections = s.content.sections.filter(x => x.type !== 'prep');`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000); await shot(p, 'old_copy');
  out.old = { heads: await heads(p), chips: await chips(p), piles: await piles(p) };
  expect(!out.old.heads.includes('Before you sell') && !out.old.chips.includes('Before you sell'), 'a look 5 copy: no Before you sell, no chip');
  expect(out.old.piles && !/\bpair\b/.test(out.old.piles.cls) && /\bmany\b/.test(out.old.piles.cls) && !out.old.piles.group && out.old.piles.figs.length === 2 && out.old.piles.figs.every(f => !f.small)
    && out.old.piles.figs[0].cap === 'As it is' && out.old.piles.figs[1].cap === 'With the work done' && out.old.piles.figs[0].imgW === out.old.piles.figs[1].imgW, 'a look 5 copy: two piles of the same size, captioned by name only, as before: ' + JSON.stringify(out.old.piles));

  // ── the shared drawing: none, one range, the fallback pyramid, and a look 5 copy even with a prep section ──
  out.core = await p.evaluate(() => { const A = window.APPR;
    const one = [{ key: 'A', option: 'Your home', low: 500000, high: 540000 }], two = [{ key: 'A', option: 'As it is', low: 500000, high: 540000 }, { key: 'B', option: '', low: 560000, high: 600000 }];
    const rec = (ranges, items, look) => ({ address: 'RB', setup: { v: 1 }, look, fields: { ranges }, sections: (items ? [{ type: 'prep', items }] : []).concat([{ type: 'heading', text: 'The price opinion' }, { type: 'opinion' }]) });
    const h = r => A.render(r, {});
    const none = h(rec(two, [])), blank = h(rec(two, [{ what: '  ', why: 'RB no what' }, { why: 'RB none' }])), oneR = h(rec(one, [{ what: 'RB one thing' }])), fives = h(rec(two, [{ what: 'RB five' }], 5));
    const fb = (/<div class="apv-cher-fb">([\s\S]*?)<\/div><\/figure>/g), fbs = [...h(rec(two)).matchAll(fb)].map(m => m[1]);
    const red = s => (/class="apv-pyr-red" points="([^"]*)"/.exec(s) || [])[1].split(' ').map(q => q.split(',').map(Number));
    const span = s => { const pts = red(s); return Math.max(...pts.map(q => q[1])) - Math.min(...pts.map(q => q[1])); };
    return { none: /apv-prep|Before you sell/.test(none), noneChip: /apv-chip[^>]*>Before you sell/.test(none), blank: /apv-prep/.test(blank), oneTie: /apv-prep-tie/.test(oneR), oneSec: /RB one thing/.test(oneR),
      onePiles: (oneR.match(/<figure class="apv-pyr apv-cher/g) || []).length, oneSmall: /apv-cher small/.test(oneR), oneGroup: /Two price estimates/.test(oneR),
      blankName: /With the work done <span class="apv-pyr-fig">/.test(h(rec(two))), five: /apv-prep|RB five/.test(fives), fiveSmall: /apv-cher small|pair/.test(fives),
      fbRatio: Math.round(span(fbs[0]) / span(fbs[1]) * 100) / 100, fbFigs: /\$540,000/.test(fbs[0]) && /\$600,000/.test(fbs[1]) };
  });
  const K = out.core;
  expect(!K.none && !K.noneChip && !K.blank, 'no items (or none with what to do): no section and no chip');
  expect(K.oneSec && !K.oneTie, 'one range: the section without the line about the range');
  expect(K.onePiles === 1 && !K.oneSmall && !K.oneGroup, 'one range: one pile, exactly as before');
  expect(K.blankName, 'a second range with no name is "With the work done"');
  expect(!K.five && !K.fiveSmall, 'a look 5 copy never draws the section or the smaller pile');
  expect(Math.abs(K.fbRatio - 0.7) < 0.03 && K.fbFigs, 'the fallback pyramid follows the same rule: the first at about 70 per cent, each with its figures: ' + K.fbRatio);
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); });
