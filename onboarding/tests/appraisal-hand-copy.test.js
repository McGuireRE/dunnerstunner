// A hand-loaded appraisal's sealed copy keeps Tim's own words (the review of 3cd8cb3), against the mock database with invented data only.
// A copy's set-up always reads as written, so the drawing must map stored words only on a live, unsent appraisal: a set-up copy sealed
// at look 2 or later already holds the new words, written at Send (043 "Recommended marketing method", 046 the wording about the seller).
// Here a hand-loaded appraisal holds "How I would sell it", "My opinion of price", "I'd recommend a deadline sale, ...", "Offers any time:
// I bring every one to you" and "My recommendation is marked." as Tim's own words: the live page, the copy sealed at Send (Tim's copy
// view and the vendor's page) all draw them exactly so, and draw alike. Screenshots: tests/out/appraisal_hand_copy_*.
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
// a hand-loaded appraisal (no set-up): Tim's own words, which happen to be the very words a set-up used to write
const HAND = [{ type: 'heading', text: 'A note in my words' }, { type: 'para', text: 'RB Tim wrote this by hand.' }, { type: 'heading', text: 'My opinion of price' }, { type: 'opinion' },
  { type: 'heading', text: 'How I would sell it' }, { type: 'method' }, { type: 'list', ordered: true, items: ['RB to market', 'Offers any time: I bring every one to you'] },
  { type: 'heading', text: 'Every way to sell, explained' }, { type: 'para', text: 'Whichever way you choose, you should know how each one works. My recommendation is marked.' },
  { type: 'methodcards', rec: 'deadline', items: [{ key: 'deadline', name: 'Deadline sale', how: 'RB how.', suits: 'RB suits.', know: 'RB know.' }] }];
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Hide Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000h1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [1, 2, 3, 4].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council')],
  property_profile: [pr('pBath', 'F1'), pr('pLand', 'F2')],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Hide Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: {}, kind: 'standard', private_notes: '',
    fields: { ranges: [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], method: { name: 'Deadline sale', key: 'deadline', text: "I'd recommend a deadline sale, with offers due after the third open home, once the first wave of buyers has been through." } },
    sections: HAND }],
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
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_hand_copy_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  // what the page draws from the comparables, read off the page
  const read = p => p.evaluate(() => { const D = document.querySelector('#apvDoc');
    return { cards: [...D.querySelectorAll('.apv-comp')].map(c => c.dataset.n + ':' + c.querySelector('h3').textContent), nums: [...D.querySelectorAll('.apv-comp .apv-comp-n')].map(x => x.textContent),
      yours: [...D.querySelectorAll('.apv-comp')].map(c => [...c.querySelectorAll('.apv-cmp-tbl tbody tr')].map(r => r.textContent).join('/')),
      chips: [...D.querySelectorAll('.apv-comp .apv-dtag')].map(x => x.textContent), dots: [...D.querySelectorAll('.mk-dots svg.mk-v.n .mk-dot')].map(x => x.dataset.n + '=' + x.dataset.price),
      figures: [...D.querySelectorAll('.mk-dots .mk-table tbody tr')].map(r => r.textContent), suburbTags: [...D.querySelectorAll('.apv-suburb tbody tr')].filter(r => r.dataset.compN).map(r => r.dataset.compN + ':' + r.children[1].textContent),
      lede: (D.querySelector('.apv-evidence .apv-lede') || {}).textContent || '' }; });


  const text = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); const d = d0.cloneNode(true); d.querySelectorAll('.qa-box, #apvBuild, #bn-apvBuild, .apv-jump, .apv-pages').forEach(x => x.remove()); return d.textContent.replace(/\s+/g, ' '); });
  const OWN = ['How I would sell it', 'My opinion of price', "I'd recommend a deadline sale, with offers due after the third open home", 'Offers any time: I bring every one to you', 'My recommendation is marked.'];
  const NEWW = ['Recommended marketing method', 'Your campaign', 'The price opinion', 'The price estimate', 'A deadline sale is recommended', 'Offers any time: every one is brought to you', 'The recommended method is marked.'];
  const own = (t, label) => { OWN.forEach(w => expect(t.includes(w), label + ': keeps Tim\'s own "' + w + '"')); NEWW.forEach(w => expect(!t.includes(w), label + ': never "' + w + '"')); };
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live');
  own(await text(p), 'the live page');
  // the portal never sends a hand-loaded appraisal ("Not sent from here"), so the copy is sealed by Send through a set-up (Use my own,
  // so no header is added) and then holds exactly what 046 seals for a hand-loaded one: Tim's own words, untouched
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1200);
  out.notSent = /Not sent from here/.test(await p.evaluate(() => document.querySelector('#main').innerText));
  expect(out.notSent, 'a hand-loaded appraisal is not sent from the portal');
  await edit(p, `d.appraisal_views[0].setup = { v: 1, header: 'own' };`);
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (r && !r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  await edit(p, `const s = d.appraisal_snapshots[0], h = ${JSON.stringify(JSON.stringify(HAND))}; s.content.sections = JSON.parse(h); s.content.fields.method.text = "I'd recommend a deadline sale, with offers due after the third open home, once the first wave of buyers has been through."; d.appraisal_views[0].setup = {};`);
  const d = await db(p), S = (d.appraisal_snapshots || [])[0];
  out.look = S && S.content.look;
  expect(S && S.content.look >= 5, 'sealed at look 5 or later: ' + out.look);
  expect(S && JSON.stringify(S.content.sections).includes('My opinion of price') && JSON.stringify(S.content.sections).includes('How I would sell it') && /^I'd recommend a deadline sale/.test(S.content.fields.method.text), 'sealed with Tim\'s own words');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'copy');
  own(await text(p), 'Tim\'s copy view'); const copy = await drawn(p);
  const Y = await mk(390); await signIn(Y.p, OWNER, d);
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'vendor');
  own(await text(Y.p), 'the vendor\'s page');
  { const v = await drawn(Y.p); out.same = v === copy; if (!out.same) { let i = 0; while (v[i] === copy[i]) i++; out.diff = [copy.slice(i - 100, i + 150), v.slice(i - 100, i + 150)]; } }
  expect(out.same, 'the vendor\'s page and Tim\'s copy view draw the copy alike');
  await Y.ctx.close();
  // the shared drawing: a copy (any look) draws its stored words as they are; only a live set-up appraisal maps them
  out.core = await p.evaluate(() => { const A = window.APPR, secs = [{ type: 'heading', text: 'How I would sell it' }, { type: 'para', text: 'RB.' }, { type: 'heading', text: 'My opinion of price' }, { type: 'para', text: 'RB.' }];
    const h = r => [...A.render(r, {}).matchAll(/<h2[^>]*>([^<]*)<\/h2>/g)].map(m => m[1]).filter(t => !['What it takes to get it seen', 'The finer details', 'Key documents'].includes(t)).filter(t => r.look || !/^When/.test(t)).sort((a, b) => r.look ? 0 : a < b ? -1 : 1).slice(0, 2).join('|');   // 118: a live page puts the price first
    return { live: h({ address: 'RB', setup: { v: 1 }, fields: {}, sections: secs }), copy5: h({ address: 'RB', setup: { v: 1 }, look: 5, fields: {}, sections: secs }), copy2: h({ address: 'RB', setup: { v: 1 }, look: 2, fields: {}, sections: secs }) }; });
  expect(out.core.live === 'The price estimate|Your campaign' && out.core.copy5 === 'How I would sell it|My opinion of price' && out.core.copy2 === 'How I would sell it|My opinion of price',
    'live set-up words are mapped; a sealed copy at look 2 or 5 draws its stored words as sealed: ' + JSON.stringify(out.core));
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); });
