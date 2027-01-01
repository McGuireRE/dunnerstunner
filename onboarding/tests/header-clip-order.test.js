// Drag to order the Header library clips (Tim, 16 December 2026), against the mock database with invented data only. Under "Your clips"
// the live clips are tiles in the order the header picker offers them (the shared engine DRAGORD draws them): a drag or an arrow saves
// each live clip's sort_order 1 to n at once; the cards below and the picker on the Sections screen follow; archived clips are not in the
// grid and keep their own sort_order; a newly loaded clip lands last; a failed save shows the database's order and says Not saved;
// no sideways scroll at 390 px with 18 clips; dark mode. Run with SHOTS_DIR=/some/folder to also write the pictures
// (clip-order-390-light.png and clip-order-390-dark.png).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const SHOTS = process.env.SHOTS_DIR || '';
const COLS = ['#3f7d6b', '#c97b4a', '#5b74a8', '#a8566b', '#7e8a3f', '#8a6fb0', '#4a9aa8', '#b08a3f', '#6b6b6b', '#a85a3a', '#4f8a4f', '#7a5aa0'];
const cid = n => '0c0c0c0c-1111-4222-8333-' + String(n).padStart(12, '0');
const NAMES = ['Hill aerial', 'Harbour dusk', 'Peninsula road', 'Beach morning', 'Town hall', 'Botanic garden', 'Railway station', 'Octagon night', 'Forest walk', 'Surf swell', 'Hilltop sunrise', 'Vale farmland', 'Estuary birds', 'Winter frost', 'Autumn leaves', 'Spring blossom', 'Summer fair', 'Rooftops'];
// n live clips (the first the default), numbered 1 to n in sort_order, and two archived ones whose sort_order sits among them
const SEED = n => { const clips = [], so = {};
  for (let i = 1; i <= n; i++) { const p = 'clips/rb-' + i + '.mp4', s = 'stills/rb-' + i + '.jpg'; so[p] = { size: 1000, mime: 'video/mp4', bucket: 'header-library' }; so[s] = { size: 400, mime: 'image/jpeg', bucket: 'header-library' };
    clips.push({ id: cid(i), title: 'RB ' + NAMES[i - 1], asset_ref: '1000' + i, credit: 'DunedinNZ', path: p, still_path: s, bucket: 'header-library', mime_type: 'video/mp4', size_bytes: 1000, file_name: 'rb-' + i + '.mp4', is_default: i === 1, archived_at: null, sort_order: i, created_at: '2026-12-01T01:' + String(10 + i).padStart(2, '0') + ':00Z' }); }
  [[91, 3], [92, 7]].forEach(([i, so1]) => { const p = 'clips/rb-' + i + '.mp4'; so[p] = { size: 1000, mime: 'video/mp4', bucket: 'header-library' }; clips.push({ id: cid(i), title: 'RB Old ' + i, asset_ref: '1000' + i, credit: 'DunedinNZ', path: p, still_path: null, bucket: 'header-library', mime_type: 'video/mp4', size_bytes: 1000, file_name: 'rb-' + i + '.mp4', is_default: false, archived_at: now, sort_order: so1 * 10, created_at: '2026-11-01T01:00:00Z' }); });
  return { properties: [{ id: 'P1', address: 'RB 3 Home Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
    property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], first_visits: [], qa_answers: [], property_fact_values: [], property_profile: [],
    appraisal_views: [{ id: 'AVB', property_id: 'P1', title: 'RB 3 Home Road: Market Appraisal', address: 'RB 3 Home Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: 'agent-test@example.com', created_at: now, updated_at: now,
      setup: { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Thanks.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true } }, kind: 'standard', private_notes: '',
      fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 520000, high: 575000 }], method: { name: 'Deadline sale', key: 'deadline', text: 'I\'d recommend a deadline sale.' } }, sections: [{ type: 'byline', text: 'Prepared for Robin by Tim McGuire' }, { type: 'opinion' }, { type: 'method' }] }],
    header_clips: clips, storage_objects: so, appraisal_comps: [], appraisal_media: [], suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };
(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    // each still is swapped for a coloured, numbered picture, so the pictures for Tim look real
    await ctx.addInitScript(`(() => { const C = ${JSON.stringify(COLS)}; const svg = n => 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="' + C[n % C.length] + '"/><text x="200" y="190" font-size="110" text-anchor="middle" fill="#fff" font-family="sans-serif">' + n + '</text></svg>');
      const fix = () => document.querySelectorAll('.ord-tile img').forEach(i => { const n = +String(i.closest('[data-ord]').dataset.ord).slice(-6); const u = svg(n); if (i.getAttribute('src') !== u) i.setAttribute('src', u); });
      new MutationObserver(fix).observe(document, { childList: true, subtree: true }); })();`);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|row-level security|Agent only|net::ERR/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, seed) => { await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, seed); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const setLS = (p, o) => p.evaluate(x => { Object.entries(x).forEach(([k, v]) => v == null ? localStorage.removeItem(k) : localStorage.setItem(k, String(v))); }, o);
  const LIB = PB + 'appraisals/headers';
  const order = p => p.$$eval('#hlOrder [data-ord]', l => l.map(x => +x.dataset.ord.slice(-12)));
  const cards = p => p.$$eval('#hlList [data-clip]', l => l.map(x => +x.dataset.clip.slice(-12)));
  const live = async p => (await db(p)).header_clips.filter(c => !c.archived_at).sort((a, b) => a.sort_order - b.sort_order).map(c => +c.id.slice(-12));
  const so = async p => (await db(p)).header_clips.sort((a, b) => a.id < b.id ? -1 : 1).map(c => +c.id.slice(-12) + ':' + c.sort_order).join();
  const note = p => p.evaluate(() => { const n = document.getElementById('bn-hlOrderHint'); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; });
  const centre = async (p, n) => { await p.evaluate(() => { document.querySelector('#hlOrder').scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }); return p.$eval(`#hlOrder [data-ord="${cid(n)}"] .ord-pic`, e => { const r = e.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; }); };
  const mouseDrag = async (p, from, to) => { const a = await centre(p, from), z = await centre(p, to); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100); await p.mouse.up(); await wait(p, 900); };
  const shotGrid = async (p, name) => { if (!SHOTS) return; fs.mkdirSync(SHOTS, { recursive: true }); await p.evaluate(() => { document.querySelector('#hlOrderHint').scrollIntoView({ block: 'start' }); window.scrollBy(0, -20); }); await wait(p, 200);
    await p.screenshot({ path: path.join(SHOTS, name), clip: { x: 0, y: 0, width: await p.evaluate(() => window.innerWidth), height: 844 } }); };
  const seq = (n, f) => Array.from({ length: n }, (_, i) => f(i + 1));

  // ── 1. the tiles: in order, only the default badged, archived clips not in the grid ──
  let X = await mk(390, 'light'), p = X.p; await signIn(p, SEED(6)); await p.goto(LIB); await wait(p, 1500);
  expect((await order(p)).join() === '1,2,3,4,5,6' && (await cards(p)).join() === '1,2,3,4,5,6', 'the tiles and the cards below are in order: ' + (await order(p)).join() + ' / ' + (await cards(p)).join());
  expect(await p.$$eval('#hlOrder .ord-badge', l => l.map(x => x.closest('[data-ord]').dataset.ord.slice(-12) + ':' + x.textContent).join()) === '000000000001:Default', 'only the default clip is badged Default');
  expect(!(await p.$eval('#hlOrder', e => e.classList.contains('ord-lead'))) && await p.$eval('#hlOrder .ord-tile:first-child', e => getComputedStyle(e).borderTopColor === getComputedStyle(e.nextElementSibling).borderTopColor), 'the first clip is not outlined: first place means nothing special for clips');
  expect((await p.$$eval('#hlOrder .ord-cap', l => l.map(x => x.textContent))).join() === seq(6, i => 'RB ' + NAMES[i - 1]).join() && !(await p.$('#hlOrder [data-ord-rm]')) && !(await p.$('#hlOrder [data-ord-first]')) && !(await p.$('#hlOrder .ord-badge-first')), 'the title under each; no x, no make-first, no first badge');
  expect(!(await p.$('#hlOrder [data-ord="' + cid(91) + '"]')) && !(await p.$('#hlOrder [data-ord="' + cid(92) + '"]')) && (await p.$$eval('#hlGone [data-clip]', l => l.length)) === 2, 'archived clips are not in the grid (they stay under Archived)');
  expect(await p.$eval('#hlOrderHint', e => e.textContent) === 'Your header picker offers the clips in this order. Drag a clip to move it (on a phone, press and hold it first), or use the arrows.', 'the hint line');
  expect(!(await p.$eval('#hlOrder', e => /undefined|null|NaN/.test(e.innerText))) && !(await side(p)), 'no "undefined", no sideways scroll at 390');
  await shotGrid(p, 'clip-order-390-light.png');

  // ── 2. a mouse drag: clip 4 to place 1; sort_order 1 to n in the new order; archived clips keep their own ──
  const arch0 = (await db(p)).header_clips.filter(c => c.archived_at).map(c => c.id + ':' + c.sort_order).sort().join();
  { const a = await centre(p, 4), z = await centre(p, 1); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100);
    out.held = { order: (await order(p)).join(), float: !!(await p.$('.ord-float')) }; await p.mouse.up(); await wait(p, 1000); }
  expect(out.held.order === '4,1,2,3,5,6' && out.held.float, 'while held the others shift and a picture follows: ' + JSON.stringify(out.held));
  expect((await live(p)).join() === '4,1,2,3,5,6' && (await db(p)).header_clips.filter(c => !c.archived_at).every(c => c.sort_order === [4, 1, 2, 3, 5, 6].indexOf(+c.id.slice(-12)) + 1), 'the database holds sort_order 1 to 6 in the new order: ' + await so(p));
  expect((await order(p)).join() === '4,1,2,3,5,6' && (await cards(p)).join() === '4,1,2,3,5,6', 'the screen and the cards below agree');
  expect((await note(p)) === 'Saved. Your header picker now offers them in this order.|ok', 'it says it saved: ' + await note(p));
  expect((await db(p)).header_clips.filter(c => c.archived_at).map(c => c.id + ':' + c.sort_order).sort().join() === arch0, 'archived clips keep their own sort_order');
  expect(await p.$$eval('#hlOrder .ord-badge', l => l.map(x => x.closest('[data-ord]').dataset.ord.slice(-12)).join()) === '000000000001', 'the Default badge stays with the default clip, not the first place');

  // ── 3. the arrows: off at the ends; focus stays with the clip ──
  { const o = await order(p); expect(await p.$eval(`#hlOrder [data-ord="${cid(o[0])}"] [data-ord-mv="-1"]`, e => e.disabled) && await p.$eval(`#hlOrder [data-ord="${cid(o[5])}"] [data-ord-mv="1"]`, e => e.disabled), 'earlier is off on the first, later on the last');
    await p.click(`#hlOrder [data-ord="${cid(o[1])}"] [data-ord-mv="-1"]`); await wait(p, 1000);
    expect((await order(p)).join() === [o[1], o[0], ...o.slice(2)].join() && (await live(p)).join() === (await order(p)).join(), 'move earlier: saved at once');
    expect(await p.evaluate(id => { const a = document.activeElement; return !!a && a.closest('[data-ord]') && a.closest('[data-ord]').dataset.ord === id && a.hasAttribute('data-ord-mv'); }, cid(o[1])), 'focus stays with the clip that moved'); }

  // ── 4. the picker on the Sections screen offers the clips in that order ──
  { const want = (await live(p)).map(n => 'RB ' + NAMES[n - 1]).join();
    await p.goto(PB + 'appraisals/AVB/sections'); await wait(p, 1500);
    const got = await p.$$eval('#absHeader .hl-thumb .hl-t', l => l.map(x => x.textContent).join());
    expect(got === want && !/Old/.test(got), 'the header picker offers the live clips in the new order: ' + got); }

  // ── 5. a newly loaded clip lands last ──
  { await p.goto(LIB); await wait(p, 1200); await p.evaluate(() => { window.__hlStillForTest = () => Promise.resolve({ blob: new Blob([new Uint8Array(400)], { type: 'image/jpeg' }) }); });
    await p.setInputFiles('#hlFiles', [{ name: '300001-rb-new-clip-preview.mp4', mimeType: 'video/mp4', buffer: Buffer.from('rb invented clip bytes') }]); await wait(p, 1500);
    const d = await db(p), nw = d.header_clips.find(c => c.asset_ref === '300001'), mx = Math.max(...d.header_clips.filter(c => c !== nw).map(c => c.sort_order));
    expect(nw && nw.sort_order > mx && (await order(p)).length === 7 && (await p.$$eval('#hlOrder [data-ord]', l => l[l.length - 1].querySelector('.ord-cap').textContent)) === 'Rb new clip', 'a newly loaded clip lands last, past every sort_order (archived too): ' + (nw && nw.sort_order) + ' > ' + mx); }

  // ── 6. a failed save: the screen shows the database's order, and says so ──
  { const o = await order(p), before = await so(p); await setLS(p, { mockFailWrite: 'header_clips' }); await mouseDrag(p, o[2] , o[0]); await setLS(p, { mockFailWrite: null });
    expect((await order(p)).join() === o.join() && (await so(p)) === before, 'a failed save: the screen shows the database\'s order: ' + (await order(p)).join());
    expect((await note(p)) === 'Not saved. Check you have signal, then try again.|err', 'and says Not saved: ' + await note(p)); }
  await X.ctx.close();

  // ── 7. 18 clips at 390 px, light then dark ──
  X = await mk(390, 'light'); p = X.p; await signIn(p, SEED(18)); await p.goto(LIB); await wait(p, 1800);
  expect((await order(p)).length === 18 && !(await side(p)), '390 px, 18 clips: no sideways scroll');
  { const r = await p.$eval('#hlOrder', e => { const small = [...e.querySelectorAll('button:not([disabled])')].map(b => { const q = b.getBoundingClientRect(); return Math.min(q.width, q.height); }); return Math.round(Math.min(...small)); }); expect(r >= 34, 'every arrow is at least 34 px: ' + r); }
  await mouseDrag(p, 5, 2); expect((await live(p)).slice(0, 3).join() === '1,5,2' && (await order(p)).slice(0, 3).join() === '1,5,2', '18 clips: a drag of clip 5 to place 2 is saved: ' + (await live(p)).slice(0, 3).join());
  await X.ctx.close();
  X = await mk(390, 'dark'); p = X.p; await signIn(p, SEED(18)); await p.goto(LIB); await wait(p, 1800);
  expect(!(await side(p)), 'dark, 390 px, 18 clips: no sideways scroll'); { const bg = await p.$eval('#hlOrder .ord-tile', e => getComputedStyle(e).backgroundColor); out.darkTile = bg; expect(/rgb\(34, 33, 32\)/.test(bg), 'dark: the tile is dark: ' + bg); }
  await shotGrid(p, 'clip-order-390-dark.png'); await X.ctx.close();

  // ── 8. one clip, or none: no grid, no hint ──
  X = await mk(390, 'light'); p = X.p; await signIn(p, SEED(1)); await p.goto(LIB); await wait(p, 1500);
  expect(!(await p.$('#hlOrder')) && !(await p.$('#hlOrderHint')) && !!(await p.$('#hlList')), 'with one live clip there is nothing to order: no grid, no hint');
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: errs.concat(['crashed']) }, null, 1)); process.exit(1); });
