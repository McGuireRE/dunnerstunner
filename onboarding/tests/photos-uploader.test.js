// Photos bundle, part 2: one uploader (migration 082), against the mock database with invented data only.
// Checked: a comparable's photos (one by one, from the download folder, the Sales library's) go through the store's own queue: the same words,
// the order kept; with no signal they stay on the phone, outlive the page, and send themselves once when it returns, and the screen shows
// them; an answer lost on the way back never files one twice; one refused says why, leaves no file and can be tried again or dropped; one
// whose comparable has gone is let go; removing a comparable takes its waiting photos; Send waits for them; nothing reaches a sent appraisal.
// The header photo, the videos, the Header library's clips and About's pictures use the same shrinker and uploader (a video is sent
// straight away, and says so only with no signal). No second shrinker or upload code is left. Run with SHOTS_DIR=/some/folder for pictures.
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
  const Q = p => p.evaluate(() => new Promise(r => { const o = indexedDB.open('mre-repo', 1); o.onupgradeneeded = () => o.result.createObjectStore('queue', { keyPath: 'key' }); o.onsuccess = () => { const g = o.result.transaction('queue', 'readonly').objectStore('queue').getAll(); g.onsuccess = () => { o.result.close(); r(g.result.map(x => ({ name: x.name, state: x.state, path: x.path, source: x.source, comp: x.ap && x.ap.comp, size: x.blob && x.blob.size, watched: x.watched }))); }; }; }));
  const jpg = async (p, n, w, h) => ({ name: n, mimeType: 'image/jpeg', buffer: await pic(p, w || 1000, h || 700, 'image/jpeg') });
  const set = (p, o) => p.evaluate(o => Object.entries(o).forEach(([k, v]) => v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v)), o);
  const online = p => p.evaluate(() => window.dispatchEvent(new Event('online')));
  const of = async (p, c) => (await db(p)).appraisal_media.filter(m => m.comp_id === c).sort((x, y) => x.position - y.position);
  const box = (p, c) => p.$eval(`[data-rq="m:${c}"]`, x => x.innerText.replace(/\s+/g, ' ').trim());
  const strays = async (p, a) => { const d = await db(p), used = new Set(d.appraisal_media.flatMap(m => [m.path, m.thumb_path])); return Object.keys(d.storage_objects).filter(k => k.startsWith(`appraisals/${a}/comps/`) && !used.has(k)); };
  const reload = async (p, a) => { await p.goto(comps(a)); await until(p, async () => !!(await p.$('#cmpPage'))); await wait(p, 500); };

  // ── 0. the source: one shrinker, one uploader ──
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'app.js'), 'utf8');
  expect((src.match(/createImageBitmap\(/g) || []).length === 1 && !/abPhotoReady|spSquare/.test(src), 'one shrinker only');
  // what still sends a file itself, on purpose: signatures, vendors' papers and imports (the private bucket), PDFs, and
  // the copies Send makes of pictures already stored
  const ups = src.split('\n').filter(l => /storage\.from\([^)]+\)\.upload\(/.test(l) && !/storage\.from\('private'\)|application\/pdf/.test(l)).map(l => l.trim()); out.ups = ups.map(l => l.slice(0, 110));
  expect(ups.length === 3 && ups.filter(l => /from\(bucket \|\| RBUCKET\)/.test(l)).length === 1 && ups.filter(l => /\/site\/|from\(bucket\)\.upload\(to,/.test(l)).length === 2, 'no second upload code: ' + JSON.stringify(out.ups));

  // ── 1. one by one: the same words, the order chosen, the queue empty afterwards ──
  let X = await mk(390), p = X.p; await signIn(p); await reload(p, AD);
  expect(await until(p, async () => (await db(p)).appraisal_media.filter(m => m.appraisal_id === AD && m.thumb_path).length === 3), 'the older photos\' previews made first');
  await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [await jpg(p, 'one.jpg', 2400, 1600), await jpg(p, 'two.jpg'), await jpg(p, 'three.jpg')]);
  expect(await until(p, async () => /^Added 3 photos\.\|ok$/.test(await note(p, 'cmpPh-' + C2) || '')), 'added: ' + await note(p, 'cmpPh-' + C2));
  let r = await of(p, C2); out.first = r.map(m => [m.file_name, m.position, m.source, m.width]);
  expect(JSON.stringify(out.first) === JSON.stringify([['one.jpg', 1, 'upload', 1920], ['two.jpg', 2, 'upload', 1000], ['three.jpg', 3, 'upload', 1000]]), 'in the order chosen: ' + JSON.stringify(out.first));
  expect(!(await Q(p)).length && (await box(p, C2)) === '', 'nothing left on the phone, and nothing said about it');
  await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [{ name: 'plan.gif', mimeType: 'image/gif', buffer: Buffer.from('GIF89a') }]); await wait(p, 900);
  expect(/^No photos added\. Not added: plan\.gif is not a JPEG, PNG or WebP photo\.\|err$/.test(await note(p, 'cmpPh-' + C2) || ''), 'a GIF refused in the same words: ' + await note(p, 'cmpPh-' + C2));
  // a photo from the Sales library, saved to his device and added by hand, when the library's own is already there: said plainly, nothing left to retry
  const LIBN = 'reinz_10000077_abcdef0123.jpg', n0 = (await of(p, C1)).length;
  await p.setInputFiles(`[data-cmp-photos="${C1}"]`, [await jpg(p, LIBN)]); await until(p, async () => (await of(p, C1)).length === n0 + 1); await wait(p, 600);
  await p.setInputFiles(`[data-cmp-photos="${C1}"]`, [await jpg(p, LIBN)]); await wait(p, 1500); out.twin = await note(p, 'cmpPh-' + C1);
  expect(out.twin === 'No photos added. Not added: ' + LIBN + ' is already on this comparable.|err' && (await of(p, C1)).length === n0 + 1 && !(await Q(p)).length, 'the same library photo by hand: ' + out.twin);
  // taken off, and only the answer lost: it says removed
  await set(p, { mockLoseReply: 'delete:appraisal_media' }); await p.click(`[data-ord-rm="${(await of(p, C1)).find(m => m.file_name === LIBN).id}"]`); await wait(p, 1500);
  out.lostRm = await note(p, 'cmpPh-' + C1); expect(out.lostRm === 'Photo removed.|ok' && (await of(p, C1)).length === n0, 'removed, its answer lost: ' + out.lostRm);
  expect(!/Failed to fetch/.test(await p.textContent('#toast') || ''), 'and no red note first: ' + await p.textContent('#toast'));

  // ── 2. no signal: kept on the phone, kept over a reload, sent once when the signal returns, and shown ──
  await X.ctx.setOffline(true); await wait(p, 200); const four = await jpg(p, 'four.jpg'), five = await jpg(p, 'five.jpg');
  await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [four, five]); await wait(p, 900); out.off = [await note(p, 'cmpPh-' + C2), await box(p, C2)];
  expect(/^2 photos are kept on this phone and send themselves when the signal returns\.\|ok$/.test(out.off[0] || ''), 'said plainly: ' + out.off[0]);
  expect(/2 waiting for signal\. They send by themselves when the signal returns\./.test(out.off[1]) && /Waiting for signal/.test(out.off[1]), 'and shown under the comparable: ' + out.off[1]);
  expect(!!(await p.$('#cmpPage')) && (await of(p, C2)).length === 3 && !(await side(p)), 'the screen stays, nothing filed, no sideways scroll at 390 px'); await shot(p, `[data-rq="m:${C2}"]`, 'uploader_waiting_390_light');
  await set(p, { mockOffline: '1' }); await X.ctx.setOffline(false);
  let q = await Q(p); expect(q.length === 2 && q.every(x => x.comp === C2 && x.state === 'waiting' && x.size > 0 && x.watched === undefined), 'kept with their pictures: ' + JSON.stringify(q));
  await set(p, { mockOffline: null }); await set(p, { mockRpcError: JSON.stringify({ name: 'agent_appraisal_photo_add', message: 'Failed to fetch' }) }); await reload(p, AD);
  expect((await Q(p)).length === 2 && /four/.test(await box(p, C2)), 'still there after the page is opened again'); await wait(p, 600); expect((await of(p, C2)).length === 3, 'not filed yet');
  await set(p, { mockRpcError: null }); await online(p);
  expect(await until(p, async () => (await of(p, C2)).length === 5), 'sent by themselves'); expect(await until(p, async () => (await p.$$(`#cmpOrd-${C2} [data-ord]`)).length === 5), 'and shown, with nothing tapped');
  r = await of(p, C2); expect(r.slice(3).map(m => m.file_name + m.position).join() === 'four.jpg4,five.jpg5' && !(await Q(p)).length && !(await strays(p, AD)).length, 'after the others, once each, no file left over: ' + r.map(m => m.file_name) + ' ' + await strays(p, AD));

  // ── 3. the answer lost on the way back: tried again, never twice ──
  const lost = { mockLoseReply: 'agent_appraisal_photo_add', mockFailNth: 'agent_appraisal_photo_add:2', mockFailNthSeen: null };   // filed, the answer lost, and the next try fails too
  await set(p, lost); await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [await jpg(p, 'six.jpg')]); await wait(p, 1200);
  expect(/kept on this phone/.test(await note(p, 'cmpPh-' + C2) || '') && (await of(p, C2)).length === 6, 'filed, but the phone doesn\'t know: ' + await note(p, 'cmpPh-' + C2));
  await online(p); expect(await until(p, async () => !(await Q(p)).length), 'the phone asked again'); await wait(p, 900);
  expect((await of(p, C2)).length === 6 && (await p.$$(`#cmpOrd-${C2} [data-ord]`)).length === 6, 'still one of it');
  // removed on the screen while the phone still thinks it has to send it: it never comes back
  await set(p, lost); await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [await jpg(p, 'seven.jpg')]); await wait(p, 900);
  await set(p, { mockRpcError: JSON.stringify({ name: 'agent_appraisal_photo_add', message: 'Failed to fetch' }) }); await reload(p, AD); const seven = (await of(p, C2)).find(m => m.file_name === 'seven.jpg');
  await p.click(`[data-ord="${seven.id}"] .ord-x`); await wait(p, 900); await set(p, { mockRpcError: null }); await online(p); await wait(p, 900);
  expect(!(await of(p, C2)).some(m => m.file_name === 'seven.jpg') && !(await Q(p)).length && !(await strays(p, AD)).length, 'a photo removed stays removed');

  // ── 4. refused: says why, leaves no file, Try again works, Don't send takes it off ──
  await set(p, { mockRpcError: JSON.stringify({ name: 'agent_appraisal_photo_add', message: 'The store is full' }) }); await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [await jpg(p, 'eight.jpg'), await jpg(p, 'nine.jpg')]); await wait(p, 1500);
  expect(/^No photos added\. Not added: eight\.jpg: The store is full; nine\.jpg: The store is full\.\|err$/.test(await note(p, 'cmpPh-' + C2) || ''), 'the reason, per photo: ' + await note(p, 'cmpPh-' + C2));
  out.failed = await box(p, C2); expect(/2 didn't save/.test(out.failed) && (await p.$$(`[data-rq="m:${C2}"] [data-rq-retry]`)).length === 2 && !(await strays(p, AD)).length, 'both kept to try again, no file left: ' + out.failed); await shot(p, `[data-rq="m:${C2}"]`, 'uploader_failed_390_light');
  await p.click(`[data-rq="m:${C2}"] .rq-row:nth-child(2) [data-rq-drop]`); await wait(p, 300); await set(p, { mockRpcError: null }); await p.click(`[data-rq="m:${C2}"] [data-rq-retry]`);
  expect(await until(p, async () => (await of(p, C2)).some(m => m.file_name === 'eight.jpg')), 'Try again files it'); await wait(p, 900); expect(!(await of(p, C2)).some(m => m.file_name === 'nine.jpg') && !(await Q(p)).length, 'the one not to send is gone');

  // ── 5. Send waits for them, and says where they are ──
  await set(p, { mockOffline: '1' }); await p.setInputFiles(`[data-cmp-photos="${C2}"]`, [await jpg(p, 'ten.jpg')]); await wait(p, 700);
  await set(p, { mockOffline: null, mockRpcError: JSON.stringify({ name: 'agent_appraisal_photo_add', message: 'Failed to fetch' }) }); await p.goto(PB + 'appraisals/' + AD + '/send'); await wait(p, 1200); await p.click('#apSendBtn'); await wait(p, 400);
  expect(/A comparable's photo is still on this phone, not on the appraisal yet\. Open Comparables to see it, then send\./.test(await note(p, 'apSendBtn') || ''), 'Send refuses while a photo waits: ' + await note(p, 'apSendBtn'));
  // ── 6. the comparable removed with a photo still on the phone: that goes too ──
  await reload(p, AD); expect((await Q(p)).length === 1, 'still waiting'); await p.click('#cmpRm-' + C2); await wait(p, 1200); await set(p, { mockRpcError: null }); await online(p); await wait(p, 700); let d = await db(p);
  expect(!(await Q(p)).length && !d.appraisal_comps.some(c => c.id === C2) && !filesOf(d, C2).length && !d.appraisal_media.some(m => m.comp_id === C2), 'nothing of it left, on the phone or in storage: ' + filesOf(d, C2));
  // removed on another screen while its photo waited here: let go, said once, no file left
  await set(p, { mockOffline: '1' }); await p.setInputFiles(`[data-cmp-photos="${C1}"]`, [await jpg(p, 'late.jpg')]); await wait(p, 700); await p.evaluate(c => { const D = window.__mockDB; D.appraisal_comps = D.appraisal_comps.filter(x => x.id !== c); D.appraisal_media = D.appraisal_media.filter(x => x.comp_id !== c); localStorage.setItem('mockdb', JSON.stringify(D)); }, C1);
  await set(p, { mockOffline: null }); await online(p); expect(await until(p, async () => !(await Q(p)).length), 'let go'); expect(/late\.jpg wasn't added: its comparable has been removed\./.test(await p.evaluate(() => document.body.innerText)), 'and said'); expect(!filesOf(await db(p), C1).some(k => /[0-9a-f]{8}-/.test(k.split('/').pop())), 'nothing filed for it');

  // ── 7. the Sales library's photo with no signal: kept once, sent once, marked as the library's ──
  await reload(p, AD); await set(p, { mockRpcError: JSON.stringify({ name: 'agent_appraisal_photo_add', message: 'Failed to fetch' }) }); await p.click('#cmpBringBtn-' + CL); await until(p, async () => /brought across/.test(await p.$eval('#cmpBring-' + CL, x => x.innerText).catch(() => '')));
  out.lib = await p.$eval('#cmpBring-' + CL, x => x.innerText); expect(/^0 of 1 photos brought across\. 1 photo is kept on this phone and sends itself when the signal returns\.$/.test(out.lib.trim()) && !(await p.$('#cmpBringBtn-' + CL)), 'on its way, so no Try again: ' + out.lib);
  await reload(p, AD); await p.click('#cmpBringBtn-' + CL); await wait(p, 1200); expect((await Q(p)).length === 1, 'asked for again: still one of it on the phone');
  await set(p, { mockRpcError: null }); await online(p); expect(await until(p, async () => (await of(p, CL)).length === 1), 'sent by itself'); expect(await until(p, async () => (await p.$$(`#cmpOrd-${CL} [data-ord]`)).length === 1), 'and shown');
  r = await of(p, CL); expect(r[0].source === 'library' && r[0].thumb_path && !(await p.$('#cmpBring-' + CL)), 'marked as the library\'s, and the note about waiting is gone');

  // ── 8. from the download folder, dark, 390 px ──
  await X.ctx.close(); X = await mk(390, 'dark'); p = X.p; await signIn(p); await reload(p, AD); await wait(p, 1500);
  await p.setInputFiles('#cmpFolder', [await jpg(p, '14 Seal Road front.jpg'), await jpg(p, 'nowhere.jpg')]); await wait(p, 300);
  const pick = c => p.$eval('[data-drop="0"]', (s, c) => { s.value = c; s.dispatchEvent(new Event('change', { bubbles: true })); }, c); await pick(C2);
  await p.click('#cmpFolderFile'); expect(await until(p, async () => /^Filed 1 photo\. 1 left out: no comparable chosen\.\|ok$/.test(await note(p, 'cmpFolderPick') || '')), 'filed, in the same words: ' + await note(p, 'cmpFolderPick'));
  r = await of(p, C2); expect(r.length === 1 && r[0].source === 'folder' && r[0].thumb_path, 'marked as from the folder, with its preview');
  await set(p, { mockOffline: '1' }); await p.setInputFiles('#cmpFolder', [await jpg(p, '14 Seal Road back.jpg')]); await wait(p, 300); await pick(C2); await p.click('#cmpFolderFile'); await wait(p, 900);
  expect(/^1 photo is kept on this phone and sends itself when the signal returns\.\|ok$/.test(await note(p, 'cmpFolderPick') || '') && !(await p.$('#cmpFolderFile')), 'with no signal it waits: ' + await note(p, 'cmpFolderPick')); expect(!(await side(p)), 'dark, 390 px: no sideways scroll'); await shot(p, `[data-rq="m:${C2}"]`, 'uploader_waiting_390_dark');
  // the appraisal sent on another screen meanwhile: the photo is refused, nothing is stored, and the sent one is as it was
  const was = JSON.stringify((await db(p)).appraisal_media); await p.evaluate(a => { const D = window.__mockDB; D.appraisal_views.find(v => v.id === a).status = 'sent'; localStorage.setItem('mockdb', JSON.stringify(D)); }, AD); await set(p, { mockOffline: null, callLog: '[]' }); await online(p); await wait(p, 1500);
  expect(JSON.stringify((await db(p)).appraisal_media) === was && !(await calls(p)).some(x => /^up:appraisal-media/.test(x)), 'a sent appraisal: nothing filed, nothing stored'); await reload(p, AD); await wait(p, 500);
  out.sentBox = await box(p, C2); expect(/This appraisal has been sent, and a sent copy never changes/.test(out.sentBox) && !!(await p.$(`[data-rq="m:${C2}"] [data-rq-drop]`)), 'why, on its screen, with a way to take it off the phone: ' + out.sentBox);

  // ── 9. the other places: the same shrinker and uploader; a video says so only with no signal ──
  await X.ctx.close(); X = await mk(1280); p = X.p; await signIn(p); await reload(p, AD); expect(!(await side(p)), 'laptop: no sideways scroll');
  await p.goto(PB + 'appraisals/' + AD + '/sections'); await wait(p, 1500); await p.$eval('input[name="absHeader"][value="own"]', x => x.click()); await wait(p, 400); await p.setInputFiles('#absHeaderFile', [await jpg(p, 'header.jpg', 3000, 2000)]);
  expect(await until(p, async () => (await db(p)).appraisal_assets.length === 1), 'the header photo filed: ' + await note(p, 'absHeaderFile')); await wait(p, 900); d = await db(p); const h = d.appraisal_assets[0] || {}; expect(h.width === 1920 && h.height === 1280 && h.mime_type === 'image/jpeg' && !Object.keys(d.storage_objects).some(k => /header\/.*thumb/.test(k)), 'at most 1,920 px: ' + JSON.stringify(h));
  const vid = { name: 'intro.mp4', mimeType: 'video/mp4', buffer: Buffer.alloc(4000, 1) };
  await set(p, { mockOffline: '1' }); await p.setInputFiles('#absIntroFile', [vid]); await until(p, async () => /Not uploaded/.test(await note(p, 'absIntroFile') || ''), 15000);
  out.vid = await note(p, 'absIntroFile'); expect(/^Not uploaded\. Check you have signal, then try again\. A video is sent straight away\. It isn't kept on this phone to send later\.\|err$/.test(out.vid || ''), 'a video with no signal: ' + out.vid); expect(!(await Q(p)).length, 'and it isn\'t kept in the queue');
  await p.setInputFiles('#absHeaderFile', [await jpg(p, 'header2.jpg')]); await until(p, async () => /Not uploaded/.test(await note(p, 'absHeaderFile') || '')); expect(/^Not uploaded\. Check you have signal, then try again\.\|err$/.test(await note(p, 'absHeaderFile') || ''), 'a header photo with no signal keeps its words: ' + await note(p, 'absHeaderFile'));
  await set(p, { mockOffline: null }); await p.setInputFiles('#absIntroFile', [vid]); await until(p, async () => (await db(p)).appraisal_assets.length === 2, 15000); out.vid2 = await note(p, 'absIntroFile'); expect((await db(p)).appraisal_assets.length === 2 && !/straight away/.test(out.vid2 || ''), 'with signal it is sent, and nothing about waiting is said: ' + out.vid2);
  await p.goto(PB + 'appraisals/headers'); await wait(p, 1200); await p.evaluate(() => { window.__hlStillForTest = () => Promise.resolve({ blob: new Blob([new Uint8Array(400)], { type: 'image/jpeg' }) }); });
  await set(p, { mockOffline: '1' }); const clip = { name: '100001-rb-harbour-preview.mp4', mimeType: 'video/mp4', buffer: Buffer.alloc(5000, 2) }; await p.setInputFiles('#hlFiles', [clip]); await wait(p, 900);
  expect(/Not loaded: no signal\. Try again\. A video is sent straight away\. It isn't kept on this phone to send later\./.test(await p.$eval('#hlResults', x => x.innerText)), 'a library clip with no signal: ' + await p.$eval('#hlResults', x => x.innerText));
  await set(p, { mockOffline: null }); await p.setInputFiles('#hlFiles', [clip]); await until(p, async () => ((await db(p)).header_clips || []).length === 1); d = await db(p); expect(d.header_clips.length === 1 && d.header_clips[0].still_path && d.storage_objects[d.header_clips[0].still_path].mime === 'image/jpeg', 'the clip and its still filed');
  await p.goto(PB + 'settings/about'); await wait(p, 1200); await p.setInputFiles('#spPhoto', [await jpg(p, 'me.jpg', 1600, 900)]); await until(p, async () => !!((await db(p)).site_profile || [{}])[0].photo_path); d = await db(p); const face = d.site_profile[0].photo_path;
  out.face = await p.evaluate(async k => { const b = await createImageBitmap(window.__repoBlobs[k]); return [b.width, b.height, window.__repoBlobs[k].type]; }, face); expect(out.face.join() === '512,512,image/jpeg', 'his picture is square, 512 px: ' + out.face); await wait(p, 600); expect(/^Saved\. It shows in the header of every page\.\|ok$/.test(await note(p, 'spPhotoPick') || ''), 'no "small" note for a big enough one: ' + await note(p, 'spPhotoPick'));
  await p.setInputFiles('[data-sp-img="tim"]', [await jpg(p, 'about.jpg', 2400, 1200)]); await until(p, async () => !!(((await db(p)).site_profile[0].about || {}).tim || {}).image_path); const ab = (await db(p)).site_profile[0].about.tim.image_path;
  out.about = await p.evaluate(async k => { const b = await createImageBitmap(window.__repoBlobs[k]); return [b.width, b.height]; }, ab); expect(out.about.join() === '1920,960', 'an About picture at most 1,920 px: ' + out.about);
  await X.ctx.close(); await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { errs.push('crash: ' + e.stack); out.errs = errs; console.log(JSON.stringify(out, null, 1)); process.exit(1); });
