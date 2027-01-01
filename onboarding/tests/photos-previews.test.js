// Photos bundle, part 1: previews on the appraisal's photo tiles (migration 082), against the mock database with invented data only.
// Checked: a new comparable photo (JPEG, PNG, WebP) is made ready on the phone (1,920 px at most, a JPEG) with a 400 px preview filed beside
// it; the tiles show the preview, a tap opens the photo itself, a drag never does; a preview that won't open falls back to the photo; the
// appraisal itself shows the photos themselves, never a preview; a draft's older photos get their previews quietly, one at a time, the
// stored photo untouched, one that can't be made left as it was, and a sent appraisal is never touched; a photo from the Sales library or the
// For-sale list is marked as such; and the preview goes wherever its photo goes: a photo removed, a comparable removed, a draft deleted for
// good, an updated version's copies, a copy through the For-sale list. The mockup chooser and its order show previews too.
// Run with SHOTS_DIR=/some/folder to also write pictures.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}, errs = [], expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString(), ago = n => new Date(Date.now() - n * 864e5).toISOString(), day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AGENT = 'agent-test@example.com', SHOTS = process.env.SHOTS_DIR || '';
const u = (a, n) => `${a.repeat(8)}-aaaa-4aaa-8aaa-${String(n).padStart(12, '0')}`;
const AD = u('1', 1), AS = u('1', 2), AF = u('1', 3), AN = u('1', 4), AX = u('1', 5), C1 = u('3', 1), C2 = u('3', 2), CS = u('3', 3), CF = u('3', 4), CN = u('3', 5), CX = u('3', 6), CL = u('3', 7), HOME = u('5', 1), SALE = u('6', 1), P1 = u('2', 1);
const view = (id, status, o) => Object.assign({ id, property_id: P1, title: 'RB', address: 'RB 3 Home Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status, created_by: AGENT, created_at: now, updated_at: now, kind: 'standard', private_notes: '',
  setup: { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude' }, fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 520000, high: 575000 }] },
  sections: [{ type: 'heading', text: 'My opinion of price' }, { type: 'opinion' }] }, o || {});
const comp = (id, av, i, address, o) => Object.assign({ id, appraisal_id: av, position: i, shown: true, status: 'sold', address, suburb: 'Rbvale', price: 540000, sold_on: day(30), listed_on: day(50), method: 'Private treaty', bedrooms: 3, bathrooms: 1, agency: '', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const mpath = (av, c, n) => `appraisals/${av}/comps/${c}/${n}`;
const med = (id, av, c, n, pos, o) => Object.assign({ id, appraisal_id: av, comp_id: c, path: mpath(av, c, n), thumb_path: null, file_name: n, mime_type: 'image/jpeg', cover: false, position: pos, source: 'upload', created_at: ago(2) }, o || {});
const doc = (id, n, room, o) => Object.assign({ id, property_id: P1, kind: 'Photo', folder: 'photos', name: n + '.jpg', path: `properties/${P1}/photos/${n}.jpg`, thumb_path: `properties/${P1}/photos/${n}.thumb.jpg`, bucket: 'property-files', room, caption: n, mime_type: 'image/jpeg', size_bytes: 5000, archived_at: null, created_at: now, updated_at: now, source: 'agent', created_by: AGENT }, o || {});
const D1 = u('4', 1), D2 = u('4', 2);
const LIBPATH = 'sales/reinz/10000001/' + 'ab'.repeat(16) + '.jpg';
// blobs: { path: { w, h, c, type } }: real pictures, drawn in the page before the app starts
const SEED = () => { const media = [med('OLD1', AD, C1, 'old1.jpg', 1), med('OLD2', AD, C1, 'old2.jpg', 2), med('BAD1', AD, C1, 'broken.jpg', 3), med('URL1', AD, C1, 'fetch-1.jpg', 4, { source: 'url', source_url: 'https://example.com/1.jpg', page_url: 'https://example.com/l' }),
    med('SEN1', AS, CS, 'sent1.jpg', 1), med('FS1', AF, CF, 'fsold.jpg', 1), med('FS2', AF, CF, 'fsnew.jpg', 2, { thumb_path: mpath(AF, CF, 'fsnew.thumb.jpg'), width: 900, height: 600 }), med('GON1', AX, CX, 'gone.jpg', 1, { thumb_path: mpath(AX, CX, 'gone.thumb.jpg') }),
    med('SEN2', AS, CS, 'sent2.jpg', 2, { thumb_path: mpath(AS, CS, 'sent2.thumb.jpg'), source: 'library' })];
  const big = [2400, 1600], blobs = {}, so = {}, put = (p, w, h, c, bucket) => { blobs[p] = { w, h, c }; so[p] = { size: 5000, mime: 'image/jpeg', bucket }; };
  media.forEach((m, i) => { put(m.path, big[0], big[1], i, 'appraisal-media'); if (m.thumb_path) put(m.thumb_path, 400, 267, i, 'appraisal-media'); }); blobs[mpath(AD, C1, 'broken.jpg')] = { bad: true };
  const docs = [doc(D1, 'kitchen', 'Kitchen'), doc(D2, 'lounge', 'Lounge')]; docs.forEach((d, i) => { put(d.path, 2560, 1700, i, 'property-files'); put(d.thumb_path, 400, 266, i, 'property-files'); });
  put(LIBPATH, 1600, 1200, 5, 'sales-library');
  return { blobs, db: { properties: [{ id: P1, address: 'RB 3 Home Road, Rbvale', ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }], property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: docs, property_rooms: [], first_visits: [], qa_answers: [], property_fact_values: [], property_profile: [],
    appraisal_views: [view(AD, 'draft'), view(AS, 'sent'), view(AF, 'draft'), view(AN, 'draft'), view(AX, 'draft')],
    appraisal_comps: [comp(C1, AD, 1, 'RB 12 Seal Road'), comp(C2, AD, 2, 'RB 14 Seal Road'), comp(CL, AD, 3, 'RB 16 Seal Road', { sale_id: SALE }), comp(CS, AS, 1, 'RB 9 Sent Road'), comp(CF, AF, 1, 'RB 8 Place Road', { status: 'listed', price: 700000, sold_on: null, listed_on: day(20), for_sale_id: HOME }), comp(CN, AN, 1, 'RB 9 Sent Road'), comp(CX, AX, 1, 'RB 1 Gone Road')],
    appraisal_media: media, storage_objects: so, appraisal_versions: [{ appraisal_id: AN, previous_id: AS, chain_id: AS, made_by: AGENT, made_at: now }], record_shelf: [],
    for_sale_homes: [{ id: HOME, address: 'RB 8 Place Road', suburb: 'Rbvale', listing_id: null, status: 'for_sale', offered_for: null, method: 'Asking price', price: 700000, listed_on: day(20), agency: '', ad_text: '', source: 'tim', photos: [mpath(AF, CF, 'fsold.jpg'), mpath(AF, CF, 'fsnew.jpg')], field_sources: {}, note: '', sale_id: null, checked_on: null, created_at: now, updated_at: now }],
    market_sales: [{ id: SALE, suburb: 'Rbvale', sold_on: day(30), price: 540000, address: 'RB 16 Seal Road', bedrooms: 3, property_type: 'House', source: 'reinz', source_ref: 'reinz:10000001', listing_id: '10000001', photos: [{ path: LIBPATH, position: 1 }], photos_earlier: false, field_sources: {}, from_comps: false, past_year_in: true, created_at: now, updated_at: now }],
    suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] } }; };
(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => { const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    // the stored pictures, as storage would hand them back: made afresh from what the test listed, on every page load
    await ctx.addInitScript(() => { const spec = JSON.parse(localStorage.getItem('blobSpec') || '{}'), B = window.__repoBlobs = {}, C = ['#3f7d6b', '#c97b4a', '#5b74a8', '#a8566b', '#7e8a3f', '#8a6fb0'];
      Object.entries(spec).forEach(([p, s]) => { if (s.bad) { B[p] = new Blob([new Uint8Array([255, 216, 255, 224, 1, 2, 3])], { type: 'image/jpeg' }); return; }
        const c = document.createElement('canvas'); c.width = s.w; c.height = s.h; const g = c.getContext('2d'); g.fillStyle = C[(s.c || 0) % 6]; g.fillRect(0, 0, s.w, s.h); const d = atob(c.toDataURL('image/jpeg', 0.6).split(',')[1]); B[p] = new Blob([Uint8Array.from(d, x => x.charCodeAt(0))], { type: 'image/jpeg' }); }); });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => d.accept());
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|net::ERR|Not found|Object not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p }; };
  const wait = (p, ms) => p.waitForTimeout(ms || 600), side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async p => { await p.goto(PB); const s = SEED(); await p.evaluate(([s, a]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([a])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: a } })); localStorage.setItem('mockdb', JSON.stringify(s.db)); localStorage.setItem('blobSpec', JSON.stringify(s.blobs)); localStorage.setItem('callLog', '[]'); }, [s, AGENT]); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const note = (p, id) => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, id);
  const calls = p => p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]').map(x => typeof x === 'string' ? x : x.k || x.n || JSON.stringify(x)));
  const pic = (p, w, h, type) => p.evaluate(([w, h, t]) => { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d'); g.fillStyle = '#486'; g.fillRect(0, 0, w, h); return c.toDataURL(t).split(',')[1]; }, [w, h, type]).then(x => Buffer.from(x, 'base64'));
  const widths = (p, sel) => p.$$eval(sel, async l => { for (const i of l) if (!i.complete) await new Promise(r => { i.onload = i.onerror = r; }); return l.map(i => i.naturalWidth); });
  const filesOf = (d, c) => Object.keys(d.storage_objects).filter(k => k.includes('/' + c + '/'));
  const comps = a => PB + 'appraisals/' + a + '/comps';
  const until = async (p, f, ms) => { const t = Date.now(); while (Date.now() - t < (ms || 8000)) { if (await f()) return true; await p.waitForTimeout(150); } return false; };
  const shot = async (p, sel, n) => { if (!SHOTS) return; fs.mkdirSync(SHOTS, { recursive: true }); await p.evaluate(s => document.querySelector(s).scrollIntoView({ block: 'center' }), sel); await wait(p, 200); await p.screenshot({ path: path.join(SHOTS, n + '.png') }); };

  // ── 1. a draft's older photos: previews made quietly, one at a time, the stored photos untouched ──
  let X = await mk(390), p = X.p; await signIn(p); const before = await db(p);
  await p.goto(comps(AD)); await wait(p, 900);
  expect(await until(p, async () => (await db(p)).appraisal_media.filter(m => m.appraisal_id === AD && m.thumb_path).length === 3), 'three previews made for the older photos');
  await wait(p, 500); let d = await db(p); const row = id => d.appraisal_media.find(m => m.id === id);
  expect(['OLD1', 'OLD2', 'URL1'].every(i => row(i).thumb_path === row(i).path.replace('.jpg', '.thumb.jpg') && d.storage_objects[row(i).thumb_path].mime === 'image/jpeg' && row(i).source === before.appraisal_media.find(m => m.id === i).source), 'each preview is filed beside its photo, the listing-link photo\'s too, and where each came from is kept');
  expect(row('BAD1').thumb_path === null && !d.storage_objects[mpath(AD, C1, 'broken.thumb.jpg')], 'one that can\'t be opened has no preview, and nothing is left in storage');
  expect(before.appraisal_media.filter(m => m.appraisal_id === AD).every(m => JSON.stringify(d.storage_objects[m.path]) === JSON.stringify(before.storage_objects[m.path])), 'the stored photos are as they were');
  out.order = (await calls(p)).filter(x => /^(up|down):appraisal-media/.test(x)).map(x => x.split(':')[0] + ':' + x.split('/').pop());
  expect(out.order.join() === 'down:old1.jpg,up:old1.thumb.jpg,down:old2.jpg,up:old2.thumb.jpg,down:broken.jpg,down:fetch-1.jpg,up:fetch-1.thumb.jpg', 'one at a time: ' + out.order.join());
  expect(!(await p.$$eval('.btn-note:not([hidden])', l => l.map(x => x.textContent).join(''))), 'and nothing said about it');
  await p.evaluate(() => localStorage.setItem('callLog', '[]')); await p.goto(comps(AD)); await wait(p, 1500);
  out.again = (await calls(p)).filter(x => /^up:/.test(x)); expect(!out.again.length, 'opened again, nothing is made twice: ' + out.again.join());

  // ── 2. new photos: made ready on the phone, a JPEG, with a preview; the tiles show it; a tap opens the photo itself ──
  const files = [{ name: 'front.jpg', mimeType: 'image/jpeg', buffer: await pic(p, 3000, 2000, 'image/jpeg') }, { name: 'plan.png', mimeType: 'image/png', buffer: await pic(p, 900, 700, 'image/png') }, { name: 'view.webp', mimeType: 'image/webp', buffer: await pic(p, 1200, 2400, 'image/webp') }];
  await p.setInputFiles(`[data-cmp-photos="${C2}"]`, files);
  expect(await until(p, async () => /^Added 3 photos\.\|ok$/.test(await note(p, 'cmpPh-' + C2) || '')), 'added, in the same words: ' + await note(p, 'cmpPh-' + C2));
  d = await db(p); const fresh = d.appraisal_media.filter(m => m.comp_id === C2).sort((x, y) => x.position - y.position); out.fresh = fresh.map(m => [m.file_name, m.width, m.height, m.mime_type, m.source, !!m.thumb_path]);
  expect(JSON.stringify(out.fresh) === JSON.stringify([['front.jpg', 1920, 1280, 'image/jpeg', 'upload', true], ['plan.png', 900, 700, 'image/jpeg', 'upload', true], ['view.webp', 960, 1920, 'image/jpeg', 'upload', true]]), 'each at most 1,920 px, a JPEG, with a preview: ' + JSON.stringify(out.fresh));
  expect(fresh.every(m => /\/[0-9a-f-]{36}\.jpg$/.test(m.path) && m.thumb_path === m.path.replace('.jpg', '.thumb.jpg') && d.storage_objects[m.thumb_path]), 'the preview beside its photo');
  await wait(p, 400); out.tiles = await widths(p, `#cmpOrd-${C2} img`); expect(out.tiles.join() === '400,400,200', 'the tiles show the previews: ' + out.tiles);
  await p.evaluate(c => document.querySelector('#cmpOrd-' + c).scrollIntoView({ block: 'center' }), C2);
  await p.click(`[data-ord="${fresh[1].id}"] .ord-pic`, { position: { x: 60, y: 60 } }); await wait(p, 500);
  out.open = await p.evaluate(async () => { const i = document.querySelector('.lbx-img'); if (!i.complete) await new Promise(r => { i.onload = r; }); return [document.querySelector('.lbx').hidden, i.naturalWidth, document.querySelector('.lbx-at').textContent]; });
  expect(JSON.stringify(out.open) === JSON.stringify([false, 900, '2 of 3']), 'a tap opens the photo itself, not the preview: ' + JSON.stringify(out.open));
  await p.click('.lbx-x'); await wait(p, 200); expect(!(await side(p)), 'no sideways scroll at 390 px'); await shot(p, '#cmpOrd-' + C2, 'previews_comps_390_light');
  await p.click(`[data-ord="${fresh[0].id}"] [data-ord-mv="1"]`); await wait(p, 900); expect(await p.$eval('.lbx', x => x.hidden), 'an arrow moves it and opens nothing');

  // ── 3. a preview that won't open: the photo itself shows ──
  await p.evaluate(x => { const s = JSON.parse(localStorage.getItem('blobSpec')); s[x.path] = { w: 1920, h: 1280 }; s[x.thumb] = { bad: true }; localStorage.setItem('blobSpec', JSON.stringify(s)); }, { path: fresh[0].path, thumb: fresh[0].thumb_path });
  await p.goto(comps(AD)); await wait(p, 1500); out.fall = await widths(p, `[data-ord="${fresh[0].id}"] img`); expect(out.fall[0] === 1920, 'it falls back to the photo: ' + out.fall);

  // ── 4. the appraisal itself shows the photos, never the previews ──
  await p.goto(PB + 'appraisals/' + AD); await wait(p, 1500); out.doc = await widths(p, `.apv-comp[data-comp="${C1}"] .apv-car-strip img`);
  expect(out.doc.length === 4 && out.doc.filter(x => x === 2400).length === 3 && !out.doc.includes(400), 'the appraisal shows the photos themselves: ' + out.doc);

  // ── 5. the Sales library's photos: marked, made ready, previewed ──
  await p.goto(comps(AD)); await wait(p, 1200); await p.click('#cmpBringBtn-' + CL);
  expect(await until(p, async () => (await db(p)).appraisal_media.some(m => m.comp_id === CL)), 'the library photo brought'); await wait(p, 700); d = await db(p); const lib = d.appraisal_media.find(m => m.comp_id === CL) || {};
  expect(lib.source === 'library' && lib.width === 1600 && lib.thumb_path && lib.file_name === LIBPATH.replace('sales/', '').replace(/\//g, '_'), 'marked as the library\'s, with its preview: ' + JSON.stringify(lib));

  // ── 6. what removes a photo removes its preview ──
  await p.click(`[data-ord="${fresh[1].id}"] .ord-x`); await wait(p, 1000); d = await db(p);
  expect(!d.appraisal_media.some(m => m.id === fresh[1].id) && !d.storage_objects[fresh[1].path] && !d.storage_objects[fresh[1].thumb_path] && !!d.storage_objects[fresh[0].thumb_path], 'a photo removed: its preview too, the others kept');
  await p.evaluate(x => { const D = window.__mockDB; D.storage_objects[x] = { size: 9, mime: 'image/jpeg', bucket: 'appraisal-media' }; }, mpath(AD, C1, 'broken.thumb.jpg'));   // a preview whose filing never finished
  await p.click('#cmpRm-' + C1); await wait(p, 1200); d = await db(p); expect(!filesOf(d, C1).length && !d.appraisal_media.some(m => m.comp_id === C1), 'a comparable removed: no file of it left, not even a preview never filed: ' + filesOf(d, C1).join());
  await p.evaluate(([id, at]) => { const D = window.__mockDB; D.record_shelf = [{ id: 'RS1', kind: 'appraisal', record_id: id, state: 'removed', at, label: 'RB gone', kept: {} }]; localStorage.setItem('mockdb', JSON.stringify(D)); }, [AX, ago(31)]);
  await p.goto(PB + 'appraisals'); await wait(p, 2000); d = await db(p); expect(!d.appraisal_views.some(v => v.id === AX) && !filesOf(d, CX).length, 'a draft deleted for good: its photo and preview are gone: ' + filesOf(d, CX).join());

  // ── 7. through the For-sale list: copied with previews, under the same file name, marked ──
  await p.goto(comps(AN)); await wait(p, 1200); await p.click('#cmpSaleOpen'); await wait(p, 900); await p.click(`[data-fs-row="${HOME}"] label.choice .ct`); await p.click('#cmpFsUse');
  expect(await until(p, async () => /with 2 photos/.test(await note(p, 'cmpSaleOpen') || '')), 'used: ' + await note(p, 'cmpSaleOpen')); d = await db(p); const cp = d.appraisal_media.filter(m => m.appraisal_id === AN).sort((x, y) => x.position - y.position); out.copied = cp.map(m => [m.path.split('/').pop(), (m.thumb_path || '').split('/').pop(), m.source, m.width]);
  expect(JSON.stringify(out.copied) === JSON.stringify([['fsold.jpg', 'fsold.thumb.jpg', 'library', 1920], ['fsnew.jpg', 'fsnew.thumb.jpg', 'library', 900]]) && cp.every(m => d.storage_objects[m.path] && d.storage_objects[m.thumb_path]), 'an older one made ready, a newer one copied with its preview: ' + JSON.stringify(out.copied));
  expect(d.for_sale_homes[0].photos.length === 2 && d.appraisal_media.find(m => m.id === 'FS1').thumb_path === null, 'the list still holds each photo once, and the one copied from is untouched');

  // ── 8. an updated version's copies: byte for byte, the preview with it, where it came from kept; the sent one never touched ──
  await p.evaluate(([n, c, a, b]) => { const D = window.__mockDB, v = D.appraisal_views.find(x => x.id === n); v.setup = Object.assign({}, v.setup, { copyPending: { media: [{ from: a, comp: c }, { from: b, comp: c }], assets: [] } }); localStorage.setItem('mockdb', JSON.stringify(D)); }, [AN, CN, mpath(AS, CS, 'sent1.jpg'), mpath(AS, CS, 'sent2.jpg')]);
  await p.goto(PB + 'appraisals/' + AN); await wait(p, 1200); await p.click('#apFinishCopy'); await wait(p, 1800); d = await db(p);
  const v2 = d.appraisal_media.filter(m => m.comp_id === CN).sort((x, y) => x.position - y.position); out.version = v2.map(m => [m.path.split('/').pop(), m.thumb_path && m.thumb_path.split('/').pop(), m.source]);
  expect(JSON.stringify(out.version) === JSON.stringify([['sent1.jpg', null, 'upload'], ['sent2.jpg', 'sent2.thumb.jpg', 'library']]) && d.storage_objects[mpath(AN, CN, 'sent2.thumb.jpg')], 'an updated version\'s photos: ' + JSON.stringify(out.version));
  await p.evaluate(() => localStorage.setItem('callLog', '[]')); await p.goto(comps(AS)); await wait(p, 1500); d = await db(p);
  expect(d.appraisal_media.find(m => m.id === 'SEN1').thumb_path === null && !(await calls(p)).some(x => /^(up|down):appraisal-media/.test(x)), 'a sent appraisal opened: nothing read back, nothing made');
  out.sentTiles = await widths(p, `#cmpOrd-${CS} img`); expect(out.sentTiles.join() === '2400,400', 'its photo with no preview shows at full size: ' + out.sentTiles);

  // ── 9. the mockup chooser and its order show previews; a tap opens the photo; dark, 390 px ──
  await X.ctx.close(); X = await mk(390, 'dark'); p = X.p; await signIn(p); await p.goto(PB + 'appraisals/' + AD + '/sections'); await wait(p, 1500);
  out.choose = await widths(p, '#absPhotos img'); expect(out.choose.join() === '400,400', 'the mockup chooser shows previews: ' + out.choose);
  await p.evaluate(() => document.querySelector('#absPhotos [data-ord-see]').scrollIntoView({ block: 'center' })); await p.click('#absPhotos [data-ord-see]'); await wait(p, 500);
  expect((await widths(p, '.lbx-img'))[0] === 2560, 'and its Open button opens the photo itself'); await p.click('.lbx-x');
  await p.click(`[data-ord-tick="${D2}"]`); await p.click(`[data-ord-tick="${D1}"]`); await p.click('.ord-selbar [data-ord-act="add"]'); await wait(p, 400);
  out.ord = await widths(p, '#absOrder img'); expect(out.ord.join() === '400,400', 'the order shows previews: ' + out.ord); expect(!(await side(p)), 'sections: no sideways scroll at 390 px, dark'); await shot(p, '#absOrder', 'previews_sections_390_dark');
  // ── 10. on a laptop: a mouse drag moves a photo and opens nothing; a click opens it ──
  await X.ctx.close(); X = await mk(1280); p = X.p; await signIn(p); await p.goto(comps(AD)); await wait(p, 2500);
  const g = '#cmpOrd-' + C1, box = async i => { const r = await (await p.$(`${g} [data-ord]:nth-child(${i}) .ord-pic`)).boundingBox(); return [r.x + r.width / 2, r.y + r.height / 2]; };
  await p.evaluate(s => document.querySelector(s).scrollIntoView({ block: 'center' }), g); const a = await box(2), z = await box(1);
  await p.mouse.move(a[0], a[1]); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a[0] + (z[0] - a[0]) * i / 8, a[1]); await p.mouse.up(); await wait(p, 1200);
  expect((await p.$$eval(g + ' [data-ord]', l => l.map(x => x.dataset.ord))).join() === 'OLD2,OLD1,BAD1,URL1' && !(await p.$('.lbx:not([hidden])')), 'a drag moves it, and opens nothing');
  await p.evaluate(s => document.querySelector(s).scrollIntoView({ block: 'center' }), g); const k = await box(1); await p.mouse.click(k[0], k[1]); await wait(p, 500); expect((await widths(p, '.lbx-img'))[0] === 2400, 'a click opens the photo itself'); await shot(p, 'body', 'previews_open_1280'); await p.keyboard.press('Escape');
  expect(!(await side(p)), 'no sideways scroll at 1280 px');
  await X.ctx.close(); await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { errs.push('crash: ' + e.stack); out.errs = errs; console.log(JSON.stringify(out, null, 1)); process.exit(1); });
