// Click a photo to open it full screen (Tim, 30 November 2026), in the shared viewer (lightbox-core.js LBX), against the mock database
// with invented pictures only. On the appraisal: a comparable's photos and the home's photos (the mockup listing) open over the page at
// the photo tapped, with "N of M" and a caption naming the property; next and previous by button, by the arrow keys and by a swipe; close
// by the X, by Esc and by a tap outside the photo; focus stays inside while open and goes back on close; it works presenting; print is
// unchanged (never shown); nothing drawn or sealed changes. 390 px light and dark, and 1280 px. Screenshots: tests/out/appraisal_lightbox_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const monthsAgo = n => { const d = new Date(); d.setDate(1); d.setMonth(d.getMonth() - n); return d.toLocaleDateString('en-CA').slice(0, 7) + '-01'; };

// invented pictures: a sky, two hills and a simple house in a colour of its own. Nothing photographed, nothing real.
function scene(i) {
  const sky = ['#9cc7e8', '#f2c9a0', '#b9d6c2', '#c9c2e8', '#e8d39c', '#a8c8d8', '#d8b4a8', '#b4d8b0'][i % 8];
  const wall = ['#b85c46', '#e6e0d2', '#6b8fa8', '#d9b26a', '#8a9a6b', '#c47a5a', '#7d7f86', '#e3c9b0'][i % 8];
  const roof = ['#4a4a52', '#7a3b2e', '#33414d', '#5c4a3a'][i % 4];
  return `<svg xmlns="http://www.w3.org/2000/svg" width="900" height="600" viewBox="0 0 900 600"><defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${sky}"/><stop offset="1" stop-color="#fff"/></linearGradient></defs>`
    + `<rect width="900" height="600" fill="url(#s)"/><path d="M0 380 Q220 ${250 + i * 9} 460 360 T900 330 V600 H0Z" fill="#7fa36a"/><path d="M0 470 Q300 400 600 460 T900 440 V600 H0Z" fill="#5f8a4e"/>`
    + `<rect x="${260 + i * 14}" y="300" width="330" height="170" fill="${wall}"/><path d="M${240 + i * 14} 305 L${425 + i * 14} 200 L${610 + i * 14} 305Z" fill="${roof}"/>`
    + `<rect x="${300 + i * 14}" y="350" width="70" height="60" fill="#dfeaf2"/><rect x="${470 + i * 14}" y="350" width="70" height="60" fill="#dfeaf2"/><rect x="${400 + i * 14}" y="380" width="44" height="90" fill="#3b2f2a"/></svg>`;
}
const HERO = `<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="900" viewBox="0 0 1600 900"><defs><linearGradient id="h" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8fb8d8"/><stop offset="1" stop-color="#e9eef2"/></linearGradient></defs><rect width="1600" height="900" fill="url(#h)"/><path d="M0 560 Q300 330 650 520 T1250 420 T1600 470 V900 H0Z" fill="#6f8f5d"/><path d="M0 700 Q500 560 900 660 T1600 610 V900 H0Z" fill="#4f7244"/><path d="M0 820 Q700 760 1600 800 V900 H0Z" fill="#3f5f6f"/></svg>`;

const COMPS = [
  ['C1', 'sold', 'RB 12 Look Road', 548000, 20, 3, 1, 128, 640, 510000, 'suburb', 300, 4],
  ['C2', 'sold', 'RB 30 Look Road', 565000, 45, 4, 2, 150, 700, 540000, 'suburb', 520, 3],
  ['C3', 'listed', 'RB 8 Sample Crescent', 579000, 12, 3, 1, 118, 590, 500000, '750m', 680, 2],
  ['C4', 'sold', 'RB 41 Example Street', 532000, 70, 3, 1, 110, 812, 495000, '750m', 740, 3],
  ['C5', 'context', 'RB 2 Testing Lane', 610000, 95, 4, 2, 176, 520, 600000, '1500m', 1300, 1],
  ['C6', 'sold', 'RB 19 Look Road', 589000, 30, 4, 1, 140, 760, 560000, 'suburb', 210, 0],
];
const comp = ([id, st, address, price, ago, bed, bath, floor, land, cv, ring, dist], i) => ({ id, appraisal_id: 'AVL', position: i + 1, shown: true, status: st, address, suburb: 'Rbvale', price,
  sold_on: st === 'listed' ? null : day(ago), listed_on: st === 'listed' ? day(ago) : day(ago + 21), method: st === 'listed' ? 'Deadline sale' : 'Private treaty', days_to_sell: st === 'listed' ? null : 14 + i * 3,
  bedrooms: bed, bathrooms: bath, floor_m2: floor, land_m2: land, cv, agency: i === 1 ? 'McGuire Real Estate' : 'RB Test Realty', sold_by_tim: i === 1,
  ad_text: i % 2 ? '' : 'Invented advertisement wording: sun all day, a big garden and room for the boat.', compare_text: 'Invented comparison ' + (i + 1) + ': a similar home, a little smaller than yours.', compare_ticked: true,
  private_note: 'TIM-ONLY-LOOK note ' + id, ring, distance_m: dist, source: 'reinz', photo_hints: [], created_at: now, updated_at: now });
const MEDIA = [], OBJECTS = {}, BLOBS = {};
COMPS.forEach((c, i) => { for (let k = 0; k < c[12]; k++) { const pth = `appraisals/AVL/comps/${c[0]}/p${k}.svg`; MEDIA.push({ id: 'M' + c[0] + k, appraisal_id: 'AVL', comp_id: c[0], path: pth, cover: k === 0, position: k, source: 'upload', created_at: now }); OBJECTS[pth] = { size: 2000, mime: 'image/svg+xml', bucket: 'appraisal-media' }; BLOBS[pth] = scene(i + k); } });
const photo = (id, room, k) => { const pth = 'properties/P1/photos/' + id + '.svg'; BLOBS[pth] = scene(k + 3); return { id, property_id: 'P1', kind: 'Photo', folder: 'photos', name: id + '.svg', path: pth, bucket: 'property-files', room, caption: room, mime_type: 'image/svg+xml', size_bytes: 2000, archived_at: null, created_at: now, updated_at: now, source: 'agent', created_by: 'agent-test@example.com' }; };
const MONTHS = Array.from({ length: 12 }, (_, i) => ({ id: 'MM' + i, area: 'Dunedin', month: monthsAgo(12 - i), median: 540000 + i * 4000 + (i % 3) * 6000, lower_quartile: 440000 + i * 3000, upper_quartile: 660000 + i * 4000, sales: 130 + (i % 4) * 20, days_to_sell: 40 - i, source: 'reinz', gathered_at: now,
  bands: i === 11 ? [{ to: 400000, count: 22 }, { from: 400000, to: 500000, count: 41 }, { from: 500000, to: 600000, count: 56 }, { from: 600000, to: 700000, count: 33 }, { from: 700000, count: 18 }] : [] }));
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin and Sam', note: 'Robin and Sam, thank you for having me through your home. Everything you need to weigh up a sale is on this one page.\n\nThe homes below are not direct comparisons, but each one helps show how buyers will see yours.',
  campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: true,
  headerOpt: { url: 'https://library.rbtest.invalid/rb-hills.svg', focus: { x: 50, y: 60 }, zoom: 1, bright: 1 },
  heard: { lines: ['You are moving north for work, and would like to be settled by autumn.', 'You would like a quiet campaign with no fuss for the neighbours.', 'You asked me to be straight with you about the market.', 'You value regular, honest updates over spin.'].map((text, i) => ({ id: 'l' + i, text, ticked: true })) },
  home: { on: true, photos: ['D1', 'D2', 'D3'], facts: {}, details: [['Rooms', 'Four bedrooms, a study and two living areas'], ['Bathrooms', '1'], ['Floor area', '138 m²'], ['Land area', '760 m²'], ['Year built', '1962'], ['Construction', 'Brick and tile'], ['Heating', 'Heat pump and a wood burner'], ['Outlook', 'Hills and harbour']],
    ad: { title: 'To wake up to the hills', body: 'Morning light fills the lounge, and the view is all hills and sky. This is an invented advertisement for a test.\n\nSo, to discover the ease of a sunny home, call me, Tim, to see it today.', ticked: true } },
  buyers: { text: 'From what you have told me, families and keen gardeners will love this home.', tags: ['Young families', 'Gardeners', 'Working from home'], ticked: true }, reviews: { on: true } };
const SEED = () => ({ properties: [{ id: 'P1', address: 'RB 7 Look Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [photo('D1', 'Living', 0), photo('D2', 'Kitchen', 1), photo('D3', 'Garden', 2)],
  appraisal_views: [{ id: 'AVL', property_id: 'P1', title: 'RB 7 Look Road, Rbvale: Market Appraisal', address: 'RB 7 Look Road, Rbvale', prepared_for: 'Robin and Sam', prepared_on: day(0), status: 'draft', created_by: 'agent-test@example.com', created_at: now, updated_at: now,
    setup: SETUP, kind: 'standard', private_notes: 'TIM-ONLY-LOOK private: the hallway carpet is worn.', fields: {}, sections: [] }],
  appraisal_comps: COMPS.map(comp), appraisal_media: MEDIA, storage_objects: OBJECTS, suburb_groups: [], market_months: MONTHS, market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], ai_calls: [],
  tim_reviews: [['Sam', 5, 12, 'Tim was brilliant from start to finish, and kept us in the loop every week.'], ['J.', 5, 40, 'Honest, calm and a strong negotiator.'], ['Ari T.', 4, 70, 'Great communication throughout.']].map(([reviewer, rating, ago, body], i) => ({ id: 'RV' + i, ref: 'g' + i, reviewer, rating, reviewed_on: day(ago), body, url: 'https://g.rbtest.invalid/r' + i, ticked: true, removed_at: null, created_at: now, updated_at: now })) });
SEED();   // fills BLOBS with the mockup's photos too, before the first browser is made, so every view draws them
const FONTS = path.join(__dirname, '..', 'assets', 'fonts');
const GREQ = [], FREQ = [];   // requests to Google's fonts, and to the site's own font files

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme, reduced) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, reducedMotion: reduced ? 'reduce' : 'no-preference' }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx);
    ctx.on('request', r => { if (/fonts\.(googleapis|gstatic)\.com/.test(r.url())) GREQ.push(r.url()); if (/\/onboarding\/assets\/fonts\//.test(r.url())) FREQ.push(r.url()); });
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    if (!process.env.LOOK_FONTS) await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    // the appraisal's own font files, as the site serves them (registered after the catch-all, so this one answers)
    await ctx.route(PK + '/onboarding/assets/fonts/**', r => { const f = path.join(FONTS, path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) ? r.fulfill({ contentType: 'font/woff2', headers: { 'Access-Control-Allow-Origin': '*' }, body: fs.readFileSync(f) }) : r.fulfill({ status: 404, body: '' }); });
    await ctx.route('https://library.rbtest.invalid/**', r => r.fulfill({ contentType: 'image/svg+xml', body: HERO }));
    await ctx.route('https://g.rbtest.invalid/**', r => r.fulfill({ status: 404, body: '' }));
    // the invented photos, as the mock's storage hands them out
    await ctx.addInitScript(bl => { window.__repoBlobs = {}; Object.entries(bl).forEach(([k, v]) => { window.__repoBlobs[k] = new Blob([v], { type: 'image/svg+xml' }); }); }, BLOBS);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR/.test(m.text())) errs.push('console: ' + m.text()); });
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_lightbox_${n}.png`), fullPage: true });
  const banned = t => /\bas[\s-]+is\b/i.test(t) || /\bfees?\b/i.test(t) || /\bcommissions?\b/i.test(t);
  // signs Tim in, then writes the appraisal's sections exactly as the set-up page does (APPR.writeStandard with the shared catalogue)
  const signIn = async p => {
    await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, SEED());
    await p.goto(PB + 'appraisals'); await wait(p, 600);
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
      const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
      Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  };

  const st = p => p.evaluate(() => { const b = document.querySelector('.lbx'); if (!b || b.hidden) return { open: false, html: document.documentElement.style.overflow };
    const img = b.querySelector('.lbx-img'), r = img.getBoundingClientRect(), a = document.activeElement;
    return { open: true, src: img.getAttribute('src'), alt: img.alt, at: b.querySelector('.lbx-at').textContent, cap: b.querySelector('.lbx-cap').textContent, label: b.getAttribute('aria-label'), modal: b.getAttribute('aria-modal'), role: b.getAttribute('role'),
      focusIn: b.contains(a), focus: a && (a.getAttribute('aria-label') || a.className), img: { l: r.left, r: r.right, t: r.top, b: r.bottom, w: r.width }, vw: innerWidth, vh: innerHeight,
      bg: getComputedStyle(b).backgroundColor, capColor: getComputedStyle(b.querySelector('.lbx-cap')).color, html: document.documentElement.style.overflow,
      btns: [...b.querySelectorAll('.lbx-btn')].map(x => { const q = x.getBoundingClientRect(); return [x.getAttribute('aria-label'), !x.hidden && q.width >= 40 && q.height >= 40 && q.left >= 0 && q.right <= innerWidth]; }) }; });
  const srcs = (p, sel) => p.evaluate(s => [...document.querySelectorAll(s + ' .apv-car-strip img')].map(i => i.getAttribute('src')), sel);
  const lshot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_lightbox_${n}.png`) });

  // ── Tim's live appraisal on a phone ──
  const X = await mk(390, 'light'); const p = X.p;
  await signIn(X.p); await p.goto(PB + 'appraisals/AVL'); await wait(p, 1800);
  const drawnNow = () => p.evaluate(() => document.querySelector('#apvDoc').innerHTML.replace(/<span class="apv-car-at"[^>]*>[^<]*<\/span>/g, '').replace(/ style=""/g, ''));   // the carousels' counts follow the photo in view; a screenshot leaves an empty style on each radio button
  const before = await drawnNow();
  const c2 = await srcs(p, '.apv-comp[data-n="2"]'); out.c2 = c2.length;
  expect(c2.length === 3, 'comparable 2 has three photos to open: ' + c2.length);
  // a comparable's second photo, tapped
  await p.evaluate(() => { const s = document.querySelector('.apv-comp[data-n="2"] .apv-car-strip'); s.scrollLeft = s.clientWidth; });
  await wait(p, 300);
  await p.click('.apv-comp[data-n="2"] .apv-car-strip img:nth-child(2)'); await wait(p, 300);
  let s = await st(p); out.open = s;
  expect(s.open && s.src === c2[1] && s.at === '2 of 3' && s.cap === 'RB 30 Look Road' && s.label === 'Photos of RB 30 Look Road' && s.role === 'dialog' && s.modal === 'true', 'opens full screen at the photo tapped, with its count and the property named: ' + JSON.stringify(s));
  expect(s.focusIn && s.focus === 'Close' && s.html === 'hidden', 'focus moves into the viewer (the close button), and the page behind stops scrolling: ' + JSON.stringify([s.focus, s.html]));
  expect(s.img.l >= 0 && s.img.r <= s.vw + 0.5 && s.img.w > 300 && s.btns.every(x => x[1]), '390 px: the photo fits the screen and every button is a full-size target on screen: ' + JSON.stringify([s.img, s.btns]));
  expect(!(await side(p)), '390 px: no sideways scroll with the viewer open');
  await lshot(p, '390_light');
  // next and previous by button, wrapping round at the ends
  await p.click('.lbx-next'); s = await st(p); expect(s.src === c2[2] && s.at === '3 of 3', 'next: ' + s.at);
  await p.click('.lbx-next'); s = await st(p); expect(s.src === c2[0] && s.at === '1 of 3', 'next from the last wraps to the first: ' + s.at);
  await p.click('.lbx-prev'); s = await st(p); expect(s.src === c2[2] && s.at === '3 of 3', 'previous from the first wraps to the last: ' + s.at);
  // the arrow keys
  await p.keyboard.press('ArrowLeft'); s = await st(p); expect(s.at === '2 of 3' && s.src === c2[1], 'left arrow: previous: ' + s.at);
  await p.keyboard.press('ArrowRight'); s = await st(p); expect(s.at === '3 of 3', 'right arrow: next: ' + s.at);
  // focus is trapped: Tab and Shift+Tab go round the viewer's own buttons only
  const tabs = []; for (let i = 0; i < 5; i++) { await p.keyboard.press('Tab'); tabs.push(await p.evaluate(() => document.querySelector('.lbx').contains(document.activeElement) && document.activeElement.getAttribute('aria-label'))); }
  await p.keyboard.press('Shift+Tab'); tabs.push(await p.evaluate(() => document.querySelector('.lbx').contains(document.activeElement) && document.activeElement.getAttribute('aria-label')));
  out.tabs = tabs; expect(tabs.every(Boolean) && new Set(tabs).size === 3, 'Tab stays inside the viewer: ' + JSON.stringify(tabs));
  // a swipe (touch): left moves on, right moves back
  const swipe = (dx) => p.evaluate(dx => { const b = document.querySelector('.lbx'), T = (x) => new Touch({ identifier: 1, target: b, clientX: x, clientY: 400 });
    b.dispatchEvent(new TouchEvent('touchstart', { touches: [T(200)], changedTouches: [T(200)], bubbles: true, cancelable: true }));
    b.dispatchEvent(new TouchEvent('touchend', { touches: [], changedTouches: [T(200 + dx)], bubbles: true, cancelable: true })); }, dx);
  await swipe(-120); s = await st(p); expect(s.at === '1 of 3', 'swipe left: next (wrapping): ' + s.at);
  await swipe(120); s = await st(p); expect(s.at === '3 of 3', 'swipe right: previous: ' + s.at);
  await swipe(15); s = await st(p); expect(s.at === '3 of 3', 'a small move is not a swipe');
  // close by Esc: focus goes back to the photo strip, which now shows the photo last seen
  await p.keyboard.press('Escape'); await wait(p, 200); s = await st(p);
  out.back = await p.evaluate(() => { const st = document.querySelector('.apv-comp[data-n="2"] .apv-car-strip'); return { focus: document.activeElement === st, at: Math.round(st.scrollLeft / st.clientWidth), count: st.closest('.apv-car').querySelector('.apv-car-at').textContent }; });
  expect(!s.open && s.html === '' && out.back.focus && out.back.at === 2 && out.back.count === '3 of 3', 'Esc closes; focus back on the photos, showing the last one seen, and the page scrolls again: ' + JSON.stringify([s, out.back]));
  // from the keyboard: Enter on the strip opens the photo in view; close by the X
  await p.keyboard.press('Enter'); s = await st(p); expect(s.open && s.at === '3 of 3' && s.src === c2[2], 'Enter on a photo strip opens the photo in view: ' + JSON.stringify(s.at));
  await p.click('.lbx-x'); s = await st(p); expect(!s.open && (await p.evaluate(() => document.activeElement && document.activeElement.classList.contains('apv-car-strip'))), 'the X closes it, focus back on the strip');
  // close by a tap outside the photo, but not by a tap on the photo itself
  await p.click('.apv-comp[data-n="1"] .apv-car-strip img:first-child'); s = await st(p);
  expect(s.open && s.at === '1 of 4' && s.cap === 'RB 12 Look Road', 'comparable 1: its own four photos, its own name: ' + JSON.stringify([s.at, s.cap]));
  await p.click('.lbx-img'); s = await st(p); expect(s.open, 'a tap on the photo leaves it open');
  await p.mouse.click(195, 70); s = await st(p); expect(!s.open, 'a tap outside the photo closes it');
  // the home's photos in the mockup listing: "Your home", the address
  const hp = await srcs(p, '.apv-home');
  await p.click('.apv-home .apv-car-strip img:first-child'); s = await st(p);
  expect(hp.length === 3 && s.open && s.src === hp[0] && s.at === '1 of 3' && s.cap === 'Your home, RB 7 Look Road, Rbvale' && s.label === 'Photos of your home', 'the mockup listing\'s photos: ' + JSON.stringify([hp.length, s.at, s.cap, s.label]));
  await p.keyboard.press('Escape');
  // a comparable with a single photo: no previous, next or count
  // the for-context home, number 4 since look 11 groups the home for sale last
  await p.click('.apv-comp[data-comp="C5"] .apv-car-strip img'); s = await st(p);
  expect(s.open && s.at === '' && s.btns.filter(x => x[1]).map(x => x[0]).join() === 'Close', 'one photo: only the close button: ' + JSON.stringify(s.btns));
  await p.keyboard.press('ArrowRight'); s = await st(p); expect(s.open && s.at === '', 'one photo: the arrows do nothing');
  await p.keyboard.press('Escape');
  // behaviour only: the page's own drawing is exactly as before, and nothing was written
  expect((await drawnNow()) === before, 'the appraisal as drawn is unchanged after all that');
  // print: the viewer never prints, even left open
  await p.click('.apv-comp[data-n="2"] .apv-car-strip img:first-child'); await p.emulateMedia({ media: 'print' });
  out.print = await p.evaluate(() => getComputedStyle(document.querySelector('.lbx')).display); await p.emulateMedia({ media: 'screen' });
  expect(out.print === 'none', 'print: the viewer is not on paper: ' + out.print);
  await p.keyboard.press('Escape');
  // presenting
  await p.goto(PB + 'appraisals/AVL/present'); await wait(p, 1400);
  // the home for sale, number 6 since look 11
  await p.click('.apv-comp[data-comp="C3"] .apv-car-strip img:first-child'); s = await st(p);
  expect(s.open && s.at === '1 of 2' && s.cap === 'RB 8 Sample Crescent', 'presenting: a photo opens the same way: ' + JSON.stringify([s.at, s.cap]));
  await lshot(p, '390_present'); await p.keyboard.press('Escape'); s = await st(p); expect(!s.open, 'presenting: Esc closes');
  await X.ctx.close();

  // ── dark, 390 px ──
  const D = await mk(390, 'dark'); await signIn(D.p); await D.p.goto(PB + 'appraisals/AVL'); await wait(D.p, 1800);
  await D.p.click('.apv-home .apv-car-strip img:first-child'); await D.p.click('.lbx-next'); s = await st(D.p);
  expect(s.open && s.at === '2 of 3' && /rgba?\(12, 11, 10/.test(s.bg) && s.capColor === 'rgb(242, 238, 233)', 'dark: the viewer is dark with light words: ' + JSON.stringify([s.bg, s.capColor]));
  expect(!(await side(D.p)), 'dark, 390 px: no sideways scroll');
  await lshot(D.p, '390_dark'); await D.ctx.close();

  // ── 1280 px: the photo large and centred, the arrows beside it ──
  const W = await mk(1280, 'light'); await signIn(W.p); await W.p.goto(PB + 'appraisals/AVL'); await wait(W.p, 1800);
  await W.p.click('.apv-comp[data-n="1"] .apv-car-strip img:first-child'); s = await st(W.p);
  expect(s.open && s.img.w > 700 && Math.abs((s.img.l + s.img.r) / 2 - 640) < 20 && s.btns.every(x => x[1]), '1280 px: the photo large and centred, every button on screen: ' + JSON.stringify([s.img, s.btns]));
  await lshot(W.p, '1280_light'); await W.ctx.close();

  // the vendor's page is the same app (index.html), with the same viewer and the same wiring
  expect(html.includes("window.LBX = {") && html.includes("LBX.attach('.apv-doc .apv-car-strip img, .apv-doc .apv-car-strip'") && bundle.includes('window.LBX = {'), 'the vendor\'s page and the portal both carry the viewer');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message + ' ' + (e.stack || '').split('\n')[1]] })); process.exit(1); });
