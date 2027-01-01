// Header clips play as supplied (044, Tim 30 November 2026: "the slowmo video is too jerky. the clips i have supplied are already
// slowed, so lets only slowmo and clip videos that are too bulky storage/loading wise"), with invented data only (the "clips" are a few
// bytes, never a library file). In Node: a header clip plays at 1x, whole and looped; a file over 12 MB plays only its first 8 seconds
// (a media fragment, #t=0,8, and the page loops them), still at 1x; the file is never re-encoded (playback only); a copy sealed before
// 044 plays as it was sealed (its section's slow speed, whole). In the browser, against the mock database: the live page draws and
// plays it so, the trimmed loop goes back to the start and stops when the vendor pauses, the copy sealed at Send draws exactly the same
// (its file's size sealed with it), and a copy sealed before plays at its old speed. Screenshots: tests/out/appraisal_clip_play_*.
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
const AV = '11111111-aaaa-4aaa-8aaa-0000000000e1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000e1';
const C1 = '33333333-cccc-4ccc-8ccc-0000000000e1', C2 = '33333333-cccc-4ccc-8ccc-0000000000e2', C3 = '33333333-cccc-4ccc-8ccc-0000000000e3', C4 = '33333333-cccc-4ccc-8ccc-0000000000e0';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const HIDDEN = 'RB-HIDDEN 7 Ghost Lane, Rbvale';
const fv = (id, key, value, source) => ({ id, property_id: P1, key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const pr = (key, vid) => ({ property_id: P1, key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: false });
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  private_note: 'TIM-ONLY ' + id, ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const sale = (i, on, price, address) => ({ id: 'MS' + i, suburb: 'Rbvale', sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i, property_type: 'house', days_to_sell: 10 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const CLIP = '0c0c0c0c-1111-4222-8333-0000000000b1', MB = 1024 * 1024;
const SEED = (bytes) => ({ header_clips: [{ id: CLIP, title: 'RB big aerial', asset_ref: '100009', credit: 'DunedinNZ', bucket: 'header-library', path: 'clips/rb-big.mp4', still_path: null, file_name: 'rb-big.mp4', mime_type: 'video/mp4', size_bytes: bytes, still_mime: null, sort_order: 1, is_default: true, archived_at: null, created_by: TIM, created_at: now }], properties: [{ id: P1, address: 'RB 4 Hide Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000e1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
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
  appraisal_media: [], storage_objects: { 'clips/rb-big.mp4': { size: 40, mime: 'video/mp4', bucket: 'header-library' } },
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
    await ctx.addInitScript(() => { window.__repoBlobs = window.__repoBlobs || {}; window.__repoBlobs['clips/rb-big.mp4'] = new Blob(['RB-not-a-real-clip-0123456789012345678'], { type: 'video/mp4' });
      // the copy made at Send, for a fresh browser (the vendor's) that never saw it made
      window.__repoBlobs['appraisals/11111111-aaaa-4aaa-8aaa-0000000000e1/header/library-0c0c0c0c-1111-4222-8333-0000000000b1.mp4'] = window.__repoBlobs['clips/rb-big.mp4']; });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_clip_play_${n}.png`), fullPage: true });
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

  // ── Node: the shared drawing ──
  const win = {}; const vctx = require('vm').createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
  require('vm').runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8'), vctx);
  require('vm').runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8'), vctx);
  const APPR = win.APPR;
  const sec = { type: 'header', stage: 1, src: 'clip', clip: CLIP, kind: 'video', credit: 'DunedinNZ', speed: 0.6 };
  const vid = (bytes, look) => { const h = APPR.render({ address: 'RB', setup: { v: 1 }, look, fields: {}, sections: [sec, { type: 'para', text: 'RB.' }] }, { assets: { [CLIP]: Object.assign({ url: 'https://example.test/rb.mp4?token=x', still: '', mime: 'video/mp4' }, bytes == null ? {} : { bytes }) } });
    const v = (/<video[^>]*>[\s\S]*?<\/video>/.exec(h) || [''])[0]; return { speed: (/data-speed="([^"]*)"/.exec(v) || [])[1], trim: (/data-trim="([^"]*)"/.exec(v) || [])[1] || '', src: (/<source src="([^"]*)"/.exec(v) || [])[1], loop: /\bloop\b/.test(v), muted: /\bmuted\b/.test(v) }; };
  out.node = { small: vid(5 * MB), edge: vid(12 * MB), big: vid(15 * MB), unknown: vid(null), oldBig: vid(15 * MB, 1), headings: vid(15 * MB, 2) };
  expect(out.node.small.speed === '1' && !out.node.small.trim && out.node.small.src === 'https://example.test/rb.mp4?token=x' && out.node.small.loop && out.node.small.muted, 'a clip of 5 MB: 1x, whole, looped, muted: ' + JSON.stringify(out.node.small));
  expect(out.node.edge.speed === '1' && !out.node.edge.trim, 'exactly 12 MB is not bulky');
  expect(out.node.big.speed === '1' && out.node.big.trim === '8' && out.node.big.src === 'https://example.test/rb.mp4?token=x#t=0,8', 'over 12 MB: its first 8 seconds (a media fragment), still 1x: ' + JSON.stringify(out.node.big));
  expect(out.node.unknown.speed === '1' && !out.node.unknown.trim, 'size not known: as supplied');
  expect(out.node.oldBig.speed === '0.6' && !out.node.oldBig.trim && out.node.headings.speed === '0.6' && !out.node.headings.trim, 'a copy sealed before 044 (look 1 or 2): its own slow speed, whole, as it was sealed');
  expect(APPR.CLIP.bulky === 12 * MB && APPR.CLIP.trim === 8, 'the threshold: 12 MB; the trim: 8 seconds');
  const appSrc = fs.readFileSync(path.join(__dirname, '..', 'src', 'app.js'), 'utf8');
  expect(!/absSpeed"|id="absSpeed/.test(appSrc), 'no playback speed to set on the Sections screen');

  // ── the browser: a bulky library clip ──
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED(15 * MB));
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live');
  const live = await drawn(p);
  const playing = q => q.evaluate(() => { const v = document.querySelector('#apvDoc video.apv-hero-m'); if (!v) return null; const s = v.querySelector('source');
    return { rate: v.playbackRate, trim: v.dataset.trim || '', frag: /#t=0,8$/.test(s.getAttribute('src')), loop: v.loop }; });
  out.live = await playing(p);
  expect(out.live && out.live.rate === 1 && out.live.trim === '8' && out.live.frag && out.live.loop, 'the live page: the default clip (15 MB) at 1x, its first 8 seconds: ' + JSON.stringify(out.live));
  // the trimmed loop: at the end of the segment, back to the start; not while the vendor has paused it
  out.loop = await p.evaluate(() => { const v = document.querySelector('#apvDoc video.apv-hero-m'); let t = 7.99, plays = 0; Object.defineProperty(v, 'currentTime', { get: () => t, set: x => { t = x; }, configurable: true });
    v.play = () => { plays++; return Promise.resolve(); };
    v.dispatchEvent(new Event('timeupdate')); const a = t; t = 3; v.dispatchEvent(new Event('timeupdate')); const b = t;
    v.dataset.held = '1'; t = 7.99; v.dispatchEvent(new Event('timeupdate')); const c = t; delete v.dataset.held; return { a, b, c, plays }; });
  expect(out.loop.a === 0 && out.loop.b === 3 && out.loop.c === 7.99 && out.loop.plays === 1, 'the trimmed loop: back to the start at 8 seconds, left alone mid-way and while paused: ' + JSON.stringify(out.loop));
  // Send: sealed with the file's size, and drawn exactly the same
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  let d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  out.sealedAsset = S && S.content.assets[CLIP];
  expect(S && S.content.look >= 5 && out.sealedAsset && out.sealedAsset.bytes === 15 * MB, 'sealed: look 5 or later (046 and 047; 045 brought look 4, 044 look 3), the clip with its size: ' + JSON.stringify(out.sealedAsset));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'copy');
  const copy = await drawn(p); out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 160), i + 200), copy: copy.slice(Math.max(0, i - 160), i + 200) }; }
  expect(out.same, 'the sealed copy draws (and plays) exactly as the live page did');
  out.copyPlay = await playing(p);
  expect(out.copyPlay && out.copyPlay.rate === 1 && out.copyPlay.trim === '8', 'the sealed copy plays the same: ' + JSON.stringify(out.copyPlay));
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p)); await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000);
  out.vendor = await playing(Y.p); expect(out.vendor && out.vendor.rate === 1 && out.vendor.trim === '8', 'the vendor\'s page plays the same: ' + JSON.stringify(out.vendor)); await Y.ctx.close();
  // a copy sealed before 044 (no look 3, no size): as it was sealed, at its slow speed, whole
  await edit(p, `const s = d.appraisal_snapshots[0]; s.content.look = 2; Object.values(s.content.assets).forEach(a => { delete a.bytes; });`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  out.oldPlay = await playing(p);
  expect(out.oldPlay && Math.abs(out.oldPlay.rate - 0.6) < 0.001 && !out.oldPlay.trim && !out.oldPlay.frag, 'a copy sealed before 044 plays as it was sealed: ' + JSON.stringify(out.oldPlay));
  await X.ctx.close();
  // ── a clip under the threshold: whole, at 1x ──
  const Z = await mk(390); await signIn(Z.p, TIM, SEED(6 * MB)); await Z.p.goto(PB + 'appraisals'); await wait(Z.p, 600);
  await Z.p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await Z.p.goto(PB + 'appraisals/' + AV); await wait(Z.p, 1800);
  out.small = await playing(Z.p);
  expect(out.small && out.small.rate === 1 && !out.small.trim && !out.small.frag && out.small.loop, 'a 6 MB clip: whole, at 1x, looped: ' + JSON.stringify(out.small));
  await Z.p.goto(PB + 'appraisals/' + AV + '/sections'); await wait(Z.p, 1500);
  out.note = (await Z.p.$('#absPlayNote')) ? (await Z.p.textContent('#absPlayNote')) : '';
  expect(!(await Z.p.$('#absSpeed')), 'the Sections screen has no speed slider: ' + out.note);
  await Z.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
