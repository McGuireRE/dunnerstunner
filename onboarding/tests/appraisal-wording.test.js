// The wording about the seller and the recommendation, not about Tim (Tim, 1 December 2026: "1-11 suggestions are good. 12, keep
// 'My job is...'"), against the mock database with invented data only. A live page draws every new phrase and none of the old ones (the
// letter, the price wording, the contact line, "What I heard from you" and the valuation label are kept). An appraisal written before
// keeps the old words in its sections and fields: live and unsent it draws the new words, and Send seals them (look 5), so the sealed
// copy draws exactly as the live page did. A copy sealed at look 4 draws every old phrase, exactly as sealed, on Tim's look at what was
// sent and on the vendor's page. Screenshots: tests/out/appraisal_wording_*.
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
// the default note (Tim's letter, kept as it is), a heard line, the ideal buyers and reviews switched on
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false,
  heard: { lines: [{ id: 'l1', text: 'RB you want a quiet sale.', ticked: true }] }, buyers: { ticked: true, text: 'RB buyers who love a garden.', tags: ['Gardeners'] }, reviews: { on: true } };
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
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [{ id: 'RV1', reviewer: 'RB Sam', rating: 5, body: 'RB lovely to deal with.', reviewed_on: day(30), url: null, ticked: true, removed_at: null, created_at: now }], ai_calls: [], contact_messages: [],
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
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_wording_${n}.png`), fullPage: true });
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


  // what a vendor reads, the jump chips apart
  const text = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); const d = d0.cloneNode(true); d.querySelectorAll('.qa-box, #apvBuild, #bn-apvBuild, .apv-jump').forEach(x => x.remove()); return d.textContent.replace(/\s+/g, ' '); });
  const chips = p => p.evaluate(() => [...document.querySelectorAll('.apv-jump .apv-chip')].map(x => x.textContent));
  // [new, old] for every change Tim approved that this page draws (the introduction video and the two-range table are checked on the
  // shared drawing below)
  const PAIRS = [["In today's market, buyers are expected to pay between", "In today's market I would expect your home to sell between"], ['The price estimate', 'My opinion of price'],
    ['The recommended plan is shown first.', 'The one I recommend for your home is shown first.'],
    ['not only the comparables above,', 'not only the ones I picked above,'], ['What clients say', 'What my clients say'], ["From Tim's Google reviews.", 'From my Google reviews.'],
    ["When you're ready, so is Tim", "When you're ready, I'm ready"]];
  // 120: from look 18 nothing is recommended: neither wording shows, and the ways to sell are there instead
  const GONE = [['The recommended method is marked.', 'My recommendation is marked.'], ['A deadline sale is recommended, with offers due', "I'd recommend a deadline sale"]];
  const KEPT = ['How buyers set the price.', 'Thank you for having me through your home', 'What I heard from you', 'my opinion of the range buyers are likely to pay', 'Questions at any stage?'];
  const check = (t, ch, which, label) => { const want = which === 'new' ? 0 : 1, not = 1 - want;
    PAIRS.forEach(pr => { if (which === 'new' && /plan is shown first/.test(pr[0])) return expect(!t.includes(pr[0]) && !t.includes(pr[1]), label + ': the plan is an open list (132), with nothing said about which shows first'); expect(t.includes(pr[want]), label + ': shows "' + pr[want] + '"'); expect(!t.includes(pr[not]), label + ': never "' + pr[not] + '"'); });
    GONE.forEach(g => expect(which === 'new' ? !g.some(x => t.includes(x)) : t.includes(g[1]), label + (which === 'new' ? ': nothing recommended' : ': shows "' + g[1] + '"'))); expect(t.includes('How would you like to sell?') === (which === 'new'), label + ': the ways to sell');
    expect(ch.includes(which === 'new' ? 'Price estimate' : 'My opinion') && !ch.includes(which === 'new' ? 'My opinion' : 'Price estimate'), label + ': the jump chip: ' + ch.join('|'));
    // 050 (look 8): the closing line gives way to the closing panel, so "Questions at any stage?" is kept only on a copy sealed before
    KEPT.filter(k => which !== 'new' || k !== 'Questions at any stage?').forEach(k => expect(t.includes(k), label + ': keeps "' + k + '"'));
    if (which === 'new') expect(!/\bI would expect\b|\bI'd recommend\b|\bI recommend\b|\bI picked\b|\bmy clients\b|\bmy Google\b|ready, I'm ready\b|\bI bring\b/.test(t), label + ': no old phrase anywhere: ' + (t.match(/.{30}(\bI would expect\b|\bI'd recommend\b|\bI recommend\b|\bI picked\b|\bmy clients\b|\bmy Google\b|ready, I'm ready\b|\bI bring\b)/) || [])[0]); };

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  // written by the set-up before 1 December 2026: its sections and fields hold the old words
  const OLDIFY = `const r = d.appraisal_views[0]; { const h = r.sections.findIndex(s => s.text === 'How would you like to sell?'); if (h >= 0) r.sections.splice(h, 2, { type: 'heading', text: 'Every way to sell, explained' }, { type: 'para', text: 'Whichever way you choose, you should know how each one works. The recommended method is marked.' },
      { type: 'methodcards', rec: 'deadline', items: window.APPR.METHODS.map(m => ({ key: m.key, name: m.name, how: m.how, suits: m.suits, know: m.know })) }); r.sections.forEach(s => { if (s.text === 'Your campaign') s.text = 'Recommended marketing method'; }); r.fields.method.text = 'A deadline sale is recommended, with offers due after the third open home, once the first wave of buyers has been through.'; } const old = { 'The price estimate': 'My opinion of price', 'The price opinion': 'My opinion of price', 'Whichever way you choose, you should know how each one works. The recommended method is marked.': 'Whichever way you choose, you should know how each one works. My recommendation is marked.' };
    r.sections.forEach(s => { if (old[s.text]) s.text = old[s.text]; if (s.type === 'list') s.items = s.items.map(x => x === 'Offers any time: every one is brought to you' ? 'Offers any time: I bring every one to you' : x); });
    r.fields.method.text = r.fields.method.text.replace('A deadline sale is recommended, ', "I'd recommend a deadline sale, ");`;
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  // a fresh set-up writes the new words
  let d = await db(p); out.fresh = { h: d.appraisal_views[0].sections.filter(s => s.type === 'heading').map(s => s.text), m: d.appraisal_views[0].fields.method.text };
  expect(out.fresh.h.includes('The price estimate') && out.fresh.m === '' && out.fresh.h.includes('How would you like to sell?'), 'a new set-up writes the new words: ' + JSON.stringify(out.fresh));
  await edit(p, OLDIFY);
  d = await db(p); expect(d.appraisal_views[0].sections.some(s => s.text === 'My opinion of price') && /^I'd recommend/.test(d.appraisal_views[0].fields.method.text), 'the stand-in for an appraisal written before holds the old words');
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live');
  const live = await drawn(p); out.liveText = await text(p); out.liveChips = await chips(p);
  check(out.liveText, out.liveChips, 'new', 'live and unsent');
  out.scroll = await p.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth);
  expect(out.scroll, 'no sideways scroll at 390 px');
  // the price section and the closing line, for the report
  await p.evaluate(() => [...document.querySelectorAll('#apvDoc h2')].find(h => h.textContent === 'The price estimate').scrollIntoView());
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_wording_price_390_light.png') });
  await p.evaluate(() => document.querySelector('.apv-close, .apv-cp').scrollIntoView({ block: 'center' }));
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_wording_close_390_light.png') });
  // Send: sealed with the new words, look 5, drawn exactly as the live page
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  expect(S && S.content.look >= 5, 'sealed at look 5 or later (047 brought look 6): ' + (S && S.content.look));
  expect(S && JSON.stringify(S.content).indexOf("I'd recommend") < 0 && JSON.stringify(S.content).indexOf('My opinion of price') < 0 && JSON.stringify(S.content).indexOf('I bring every one') < 0 && JSON.stringify(S.content).indexOf('My recommendation is marked') < 0,
    'sealed with the new words, none of the old');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  { const copy = await drawn(p); out.same = copy === live; if (!out.same) { let i = 0; while (live[i] === copy[i]) i++; out.diff = [live.slice(i - 120, i + 200), copy.slice(i - 120, i + 200)]; } }
  expect(out.same, 'the copy sealed now draws exactly as the live page did');
  // a copy sealed at look 4: the old words stored, exactly as 045 sealed them
  await edit(p, `const s = d.appraisal_snapshots[0]; s.content.look = 4; const r = { sections: s.content.sections, fields: s.content.fields }; ` + OLDIFY.replace('const r = d.appraisal_views[0];', ''));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'old_copy');
  out.oldText = await text(p); out.oldChips = await chips(p);
  check(out.oldText, out.oldChips, 'old', "Tim's look at a look 4 copy");
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'old_vendor');
  out.vText = await text(Y.p); out.vChips = await chips(Y.p);
  check(out.vText, out.vChips, 'old', "the vendor's page for a look 4 copy");
  await Y.ctx.close();

  // the shared drawing (both pages use it): the introduction video, the two-range table, the negotiation step and the stored mockup label, live and at look 4
  out.core = await p.evaluate(() => { const A = window.APPR;
    const rec = look => ({ address: 'RB', setup: { v: 1 }, look, fields: { ranges: [{ key: 'A', option: 'As it is', low: 500000, high: 540000 }, { key: 'B', option: 'Renovated', low: 560000, high: 600000 }], method: { name: 'Tender', key: 'tender', text: "I'd recommend a tender, closing in week 4, once the first wave of buyers has been through." } },
      sections: [{ type: 'intro', stage: 1, asset: 'v1' }, { type: 'heading', text: 'My opinion of price' }, { type: 'opinion' }, { type: 'method' }, { type: 'list', ordered: true, items: ['RB first step', 'Offers any time: I bring every one to you'] }] });
    const ev = { assets: { v1: { url: 'https://img.example.test/v.webm', still: 'https://img.example.test/v.jpg', mime: 'video/webm' } } };
    const hand = A.render({ address: 'RB', setup: {}, fields: { method: { text: "I'd recommend an auction in week 4, while the first wave of buyers is at its strongest." } }, sections: [{ type: 'heading', text: 'My opinion of price' }, { type: 'para', text: 'RB.' }, { type: 'method' }] }, {});
    // a copy sealed from look 5 holds the new words, written at Send (046); the drawing never maps a copy's words, but for the price heading from look 20 (Tim, 1 January 2027: Send still stores "The price opinion")
    const sealed = look => { const r = Object.assign(rec(look), { sections: rec(look).sections.map(A.reword).map(s => s.text === 'The price estimate' ? Object.assign({}, s, { text: 'The price opinion' }) : s) }); r.fields.method = Object.assign({}, r.fields.method, { text: A.remethod(r.fields.method.text) }); return r; };
    return { live: A.render(rec(undefined), ev), five: A.render(sealed(5), ev), five0: A.render(rec(5), ev), six: A.render(sealed(6), ev), seven: A.render((r => Object.assign(r, { sections: r.sections.concat([{ type: 'docs', items: A.docsDefault().map(d => Object.assign({}, d, d.std === 'packages' ? { url: A.DOC_STD.packages.url } : { file: A.DOC_STD[d.std].file }, A.DOC_STD[d.std].version ? { version: A.DOC_STD[d.std].version } : {})) }, { type: 'closer', button: A.CLOSER.button, feeBlurb: A.CLOSER.feeBlurb }]) }))(sealed(20)), ev), old: A.render(rec(4), ev), hand,
      label: A.MOCKUP_LABEL, reword: A.reword({ type: 'home', label: 'A mockup of how your listing could look, to show you how I would present your home. It is not live, and nothing has been advertised.' }).label,
      methods: ['deadline', 'tender', 'auction', 'eoi', 'negotiation'].map(k => A.methodSentence({ kind: 'weeks', weeks: 4 }, k)) }; });
  const C = out.core;
  [['A short video from Tim', 'A short video from me'], ["alt=\"A still from Tim's video introduction\"", 'alt="A still from my video introduction"'], ['Where buyers are expected to land', 'Where I would expect buyers to land'],
    ["In today's market, buyers are expected to land between", "In today's market I would expect buyers to land between"], ['Offers any time: every one is brought to you', 'Offers any time: I bring every one to you'], ['The price opinion', 'My opinion of price']].forEach(([n, o]) => {
    expect(C.live.includes(n === 'The price opinion' ? 'The price estimate' : n) && !C.live.includes(o) && !C.live.includes('rice opinion') && C.five.includes(n) && !C.five.includes(o), 'live and look 5: "' + n + '"');
    expect(C.old.includes(o) && !C.old.includes(n), 'look 4: "' + o + '", as sealed'); });
  expect(C.five.includes('A tender is recommended, closing in week 4,') && C.old.includes("I'd recommend a tender") && !/recommended|recommend a tender/.test(C.live), 'look 18 drops the sentence the set-up wrote, and earlier copies keep it');
  // 049 (look 7): a copy sealed now also carries Key documents
  expect(C.live === C.seven, 'live and a copy sealed now (look 20: the new words, Key documents and the closing panel sealed) draw alike');
  expect(C.five0.includes('My opinion of price') && C.five0.includes("I'd recommend a tender"), 'a look 5 copy draws its stored words as sealed, never mapped');
  expect(/My opinion of price/.test(C.hand) && /I'd recommend an auction/.test(C.hand), 'a hand-loaded appraisal keeps Tim\'s own stored words');
  expect(C.label === 'A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.' && C.reword === C.label, 'the stored mockup label: new words, and an old one reworded alike');
  const RES = [/^A deadline sale is recommended, with offers due in week \d, once the first wave of buyers has been through\.$/, /^A tender is recommended, closing in week \d, once the first wave of buyers has been through\.$/,
    /^An auction is recommended in week \d, while the first wave of buyers is at its strongest\.$/, /^Expressions of interest are recommended, closing in week \d, so we can work with the best of the buyers on the terms\.$/,
    /^Selling by negotiation is recommended, so buyers can make offers as soon as they are ready\.$/];
  expect(C.methods.every((m, i) => RES[i].test(m)), 'each method sentence, the rest kept: ' + C.methods.join('|'));
  delete out.core;
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { liveText: out.liveText.length, oldText: out.oldText.length, vText: out.vText.length, errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); });
