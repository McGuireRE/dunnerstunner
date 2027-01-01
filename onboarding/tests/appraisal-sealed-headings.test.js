// A sent copy looks exactly as it did when it was sealed, wording included (the review of 64b8c24, 30 November 2026), against the mock
// database, with invented data only. An appraisal whose set-up wrote "How I would sell it" draws "Your campaign" while it
// is live and unsent, and "Which buyers would be attracted to your property" over the ideal buyers; Send seals those words (look 2), so
// the sealed copy draws exactly as the live page did. A copy sealed before (no look 2) draws "How I would sell it" and "The buyers I have
// in mind", exactly as it was sealed, on Tim's look at what was sent and on the vendor's page. Screenshots: tests/out/appraisal_sealed_headings_*.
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
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_sealed_headings_${n}.png`), fullPage: true });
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
  const OLD = ['How I would sell it', 'The buyers I have in mind'], NEW = ['Your campaign', 'Which buyers would be attracted to your property'];
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  // written by the set-up before the rename: its sections say "How I would sell it"
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    w.sections = w.sections.map(s => s.type === 'heading' && s.text === 'Your campaign' ? { type: 'heading', text: 'How I would sell it' } : s);
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live');
  const live = await drawn(p); out.live = await heads(p);
  expect(NEW.every(h => out.live.includes(h)) && !OLD.some(h => out.live.includes(h)), 'live and unsent: the new headings: ' + out.live.join('|'));
  // Send: sealed with the new words, look 2, drawn exactly as the live page
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  let d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  expect(S && S.content.look >= 2 && S.content.sections.some(s => s.type === 'heading' && s.text === 'Recommended marketing method') && !S.content.sections.some(s => s.text === 'How I would sell it'), 'sealed: look 2, with the words the database writes at Send (043); from look 18 they are drawn as "Your campaign"');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  out.same = (await drawn(p)) === live;
  expect(out.same, 'the copy sealed now draws exactly as the live page did');
  // a copy sealed before the rename: no look 2, its old heading stored
  await edit(p, `const s = d.appraisal_snapshots[0]; delete s.content.look; s.content.sections.forEach(x => { if (x.type === 'heading' && x.text === 'Recommended marketing method') x.text = 'How I would sell it'; });`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'old_copy');
  out.oldCopy = await heads(p);
  expect(OLD.every(h => out.oldCopy.includes(h)) && !NEW.some(h => out.oldCopy.includes(h)), 'Tim\'s look at a copy sealed before: "How I would sell it" and "The buyers I have in mind", exactly as sealed: ' + out.oldCopy.join('|'));
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'old_vendor');
  out.oldVendor = await heads(Y.p);
  expect(JSON.stringify(out.oldVendor) === JSON.stringify(out.oldCopy), 'the vendor\'s page for that copy: the same old headings: ' + out.oldVendor.join('|'));
  await Y.ctx.close();
  // and a live, unsent updated version draws the new words again
  out.core = await p.evaluate(() => { const r = { address: 'RB', setup: { v: 1 }, fields: {}, sections: [{ type: 'heading', text: 'How I would sell it' }, { type: 'para', text: 'RB.' }, { type: 'buyers', stage: 2, text: 'RB buyers.', tags: [] }] };
    const h = x => [...window.APPR.render(x, {}).matchAll(/<h2[^>]*>([^<]*)<\/h2>/g)].map(m => m[1]).filter(t => t !== 'What it takes to get it seen');   // 118: page two's own heading
    return { live: h(r), old: h(Object.assign({}, r, { look: 1 })) }; });
  expect(NEW.every(h => out.core.live.includes(h)) && out.core.old.slice(0, 2).join('|') === OLD.join('|'), 'the shared drawing: new words live, old words for a copy sealed before: ' + JSON.stringify(out.core));
  // the price dots' key and its text alternative (the review of 64b8c24): the old words for a copy sealed at look 1, the new ones live
  // and from look 2 on. The appraisal itself never gives the dots a range, so the key is checked with one as well as with none.
  out.key = await p.evaluate(() => { const M = window.MKT, A = window.APPR, real = M.dots, seen = [];
    const pts = [{ n: 1, price: 520000, status: 'sold', label: 'RB 1' }, { n: 2, price: 540000, status: 'sold', label: 'RB 2' }], rg = [{ key: 'A', low: 510000, high: 560000 }];
    const words = h => ({ key: ((/<span><i class="mk-key range"><\/i>([^<]*)<\/span>/.exec(h) || [])[1]) || '', aria: (/aria-label="([^"]*)"/.exec(h) || [])[1] || '' });
    const r = look => { const rec = { address: 'RB', setup: { v: 1 }, look, fields: {}, sections: [{ type: 'para', text: 'RB.' }] };
      M.dots = (a, b, o) => { seen.push({ look, oldWords: !!(o && o.oldWords) }); return words(real(a, rg, o)).key + '|' + words(real(a, rg, o)).aria; };
      try { A.render(rec, { comps: [{ id: 'c1', position: 1, status: 'sold', address: 'RB 1', price: 520000, sold_on: '2026-10-01' }], photos: {} }); } finally { M.dots = real; } };
    [1, 2, 3, undefined].forEach(r);
    return { seen, old: words(real(pts, rg, { oldWords: true })), oldTwo: words(real(pts, rg.concat([{ key: 'B', low: 560000, high: 600000 }]), { oldWords: true })), now: words(real(pts, rg)), none: words(real(pts, [], { oldWords: true })) }; });
  // from look 4 (045) the price evidence is MKT.scatter, so live and look 4 never call the old dots (appraisal-scatter.test.js)
  expect(JSON.stringify(out.key.seen) === JSON.stringify([{ look: 1, oldWords: true }, { look: 2, oldWords: false }, { look: 3, oldWords: false }]), 'the drawing tells the dots the look: old words only for a look 1 copy, and look 4 and live draw the scatter: ' + JSON.stringify(out.key.seen));
  expect(out.key.old.key === 'My range, shaded' && /, with my range shaded$/.test(out.key.old.aria) && out.key.oldTwo.key === 'My ranges, shaded', 'a look 1 copy: "My range, shaded" and "with my range shaded", as sealed: ' + JSON.stringify([out.key.old, out.key.oldTwo]));
  expect(out.key.now.key === 'The range' && /, with the range shaded$/.test(out.key.now.aria), 'look 2 and 3: "The range" and "with the range shaded": ' + JSON.stringify(out.key.now));
  expect(out.key.none.key === '' && !/shaded/.test(out.key.none.aria), 'no range: no key and nothing about shading, in either look');
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
