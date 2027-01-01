// Drag to reorder the chosen photos on an appraisal's Sections screen (Tim, 15 December 2026: "this is unworkable ... a drag and drop
// format"), against the mock database with invented data only. The shared engine DRAGORD (drag-order-core.js) is checked here by its
// one user: a mouse drag of photo 3 to place 1 (the others shift while it is held, the saved order after "Save and write the appraisal"
// is the new one); the same by a finger (pointer type touch, after a press and hold; a finger that moves at once is a scroll and drags
// nothing); dropping outside or pressing Esc puts it back; the move earlier / move later arrows (off at the ends), Make main and Remove
// (unticks the photo above); the unsaved-changes question as before; a sent appraisal shows the thumbnails with nothing movable; no
// sideways scroll at 390 px; nothing prints "undefined" for a photo with no room or caption; dark mode and a desktop width.
// Run with SHOTS_DIR=/some/folder to also write the pictures (order-390-light.png and so on).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const PNG1 = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=', 'base64');
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Thanks for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true } };
const rec = (id, pid, address, o) => Object.assign({ id, property_id: pid, title: address + ': Market Appraisal', address, prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: 'agent-test@example.com', created_at: now, updated_at: now,
  setup: JSON.parse(JSON.stringify(SETUP)), kind: 'standard', private_notes: 'TIM-PRIVATE: the hallway carpet is worn.',
  fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 520000, high: 575000 }], method: { name: 'Deadline sale', key: 'deadline', text: 'I\'d recommend a deadline sale.' } },
  sections: [{ type: 'byline', text: 'Prepared for Robin by Tim McGuire' }, { type: 'heading', text: 'A note from Tim' }, { type: 'para', cls: 'lede', text: 'Thanks for having me through.' }, { type: 'heading', text: 'My opinion of price' }, { type: 'opinion' }, { type: 'heading', text: 'How I would sell it' }, { type: 'method' }, { type: 'panel', title: 'Tim is not like other agents', items: ['Head and shoulders.'] }] }, o || {});
const prop = (id, address) => ({ id, address, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now });
const photo = (id, room, caption, t) => ({ id, property_id: 'P1', kind: 'Photo', folder: 'photos', name: id + '.jpg', path: 'properties/P1/photos/' + id + '.jpg', bucket: 'property-files', room, caption, mime_type: 'image/jpeg', size_bytes: 5000, archived_at: null, created_at: t, updated_at: t, source: 'agent', created_by: 'agent-test@example.com' });
const fv = (id, key, value, source) => ({ id, property_id: 'P1', key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const qa = (k, v, by) => ({ id: 'qa-' + k, question_key: k, property_id: 'P1', contact_id: null, value: v, source: 'first_visit', source_ref: 'FV1', by_vendor: !!by, answered_at: now, recorded_by: 'agent' });
const SEED = () => ({ properties: [prop('P1', 'RB 3 Home Road, Rbvale'), prop('P3', 'RB 5 Home Road, Rbvale'), prop('P4', 'RB 7 Home Road, Rbvale')],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [],
  property_documents: [photo('D1', 'Kitchen', 'Bench', '2026-11-27T01:00:00Z'), photo('D2', 'Living', 'Morning sun', '2026-11-27T01:01:00Z'), photo('D3', 'Living', 'Fireplace', '2026-11-27T01:02:00Z'), Object.assign(photo('D4', 'Garage', 'Old one', '2026-11-27T01:03:00Z'), { archived_at: now }), Object.assign(photo('D5', 'Docs', 'A LIM', now), { kind: 'LIM report', mime_type: 'application/pdf' })],
  property_rooms: [{ id: 'R1', property_id: 'P1', first_visit_id: 'FV1', base: 'bedroom', label: 'Bedroom', position: 1, tim_class: 'bedroom', archived_at: null }, { id: 'R2', property_id: 'P1', first_visit_id: 'FV1', base: 'bedroom', label: 'Bedroom 2', position: 2, tim_class: 'bedroom', archived_at: null }, { id: 'R3', property_id: 'P1', first_visit_id: 'FV1', base: 'bedroom', label: 'Bedroom 3', position: 3, tim_class: 'study', archived_at: null }],
  first_visits: [{ id: 'FV1', property_id: 'P1', notes: 'Keen and organised.', started_at: now, created_at: now, updated_at: now }],
  qa_answers: [qa('reason_selling', 'Moving north for work', true), qa('timing', 'By March', true), qa('client_heart', 'RB-HEART-SECRET'), qa('ib_hobbies', 'Gardening'), qa('ideal_for', ['Gardeners'])],
  property_fact_values: [fv('F1', 'pType', 'House', 'tim'), fv('F2', 'pLand', '650', 'council'), fv('F3', 'owners_relab', 'RB-OWNER-NAME', 'relab'), fv('F4', 'pHeat', 'Heat pump', 'tim')],
  property_profile: [{ property_id: 'P1', key: 'pType', value_id: 'F1', chosen_by: 'tim', chosen_at: now, ticked: true }, { property_id: 'P1', key: 'pLand', value_id: 'F2', chosen_by: 'council', chosen_at: now, ticked: false },
    { property_id: 'P1', key: 'owners_relab', value_id: 'F3', chosen_by: 'relab', chosen_at: now, ticked: true }, { property_id: 'P1', key: 'pHeat', value_id: 'F4', chosen_by: 'tim', chosen_at: now, ticked: true }],
  appraisal_views: [rec('AVB', 'P1', 'RB 3 Home Road, Rbvale'), rec('AVS', 'P3', 'RB 5 Home Road, Rbvale', { status: 'sent' }), { id: 'AVH', property_id: 'P4', title: 'RB 7 Home Road: Market Appraisal', address: 'RB 7 Home Road, Rbvale', status: 'draft', setup: {}, fields: { ranges: [] }, sections: [{ type: 'para', text: 'Loaded by hand.' }], kind: 'standard', private_notes: '', created_at: now, updated_at: now }],
  appraisal_comps: [], appraisal_media: [], suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] });
(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme, reduced) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, reducedMotion: reduced ? 'reduce' : 'no-preference', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.route('https://library.rbtest.invalid/**', r => r.fulfill({ contentType: 'image/png', body: PNG1 }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|sent copy never changes|row-level security|Agent only|net::ERR/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const signIn = async (p, seed) => { await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, seed || SEED()); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const av = async p => (await db(p)).appraisal_views.find(v => v.id === 'AVB');
  const note = (p, id) => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, id);
  const setLS = (p, o) => p.evaluate(x => { Object.entries(x).forEach(([k, v]) => v == null ? localStorage.removeItem(k) : localStorage.setItem(k, typeof v === 'string' ? v : JSON.stringify(v))); }, o);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_b_${n}.png`), fullPage: true });
  const tick = (p, sel, on) => p.evaluate(([q, v]) => { const i = document.querySelector(q); if (!i) throw new Error('no ' + q); if (i.checked !== (v !== false)) i.click(); }, [sel, on]);
  const doc = p => p.evaluate(() => (document.querySelector('#apvDoc') || {}).innerHTML || '');
  const sections = id => PB + 'appraisals/' + (id || 'AVB') + '/sections';
  const saveSections = async p => { await p.click('#absSave'); await wait(p, 700); return note(p, 'absSave'); };
  const B64 = buf => Buffer.from(buf, 'base64');

  // pictures for a photo: a plain coloured picture with its number, drawn as an SVG so the thumbnails look real in the pictures for Tim
  const COLS = ['#3f7d6b', '#c97b4a', '#5b74a8', '#a8566b', '#7e8a3f', '#8a6fb0', '#4a9aa8', '#b08a3f', '#6b6b6b', '#a85a3a', '#4f8a4f', '#7a5aa0'];
  const SHOTS = process.env.SHOTS_DIR || '';
  const PH = [['P01', 'Kitchen', 'Bench'], ['P02', 'Living', 'Morning sun'], ['P03', null, null], ['P04', null, ''], ['P05', 'Bedroom', null], ['P06', null, null], ['P07', 'Bathroom', 'New vanity'], ['P08', null, null], ['P09', null, null], ['P10', 'Garden', 'Back lawn'], ['P11', null, null], ['P12', null, null], ['P13', 'Lounge', null], ['P14', null, null], ['P15', null, null], ['P16', null, ''], ['P17', null, null]];
  const mkSeed = () => {
    const s = SEED(); s.property_documents = PH.map(([id, room, cap], i) => photo(id, room, cap, '2026-11-27T01:' + String(10 + i) + ':00Z'));
    // a sent appraisal on the same property, with three photos already chosen
    const sent = rec('AVS', 'P1', 'RB 3 Home Road, Rbvale', { status: 'sent' }); sent.setup.home = { on: true, photos: ['P02', 'P01', 'P03'], facts: {}, ad: {} };
    s.appraisal_views = s.appraisal_views.filter(v => v.id !== 'AVS').concat([sent]); return s;
  };
  const picRoute = async ctx => ctx.route(u => /\.jpg(\?|$)/.test(u.toString()) && !u.toString().startsWith(PK), r => { const m = /(P\d\d)/.exec(r.request().url()), n = m ? +m[1].slice(1) : 0;
    r.fulfill({ contentType: 'image/svg+xml', body: `<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="${COLS[n % COLS.length]}"/><rect x="40" y="170" width="320" height="90" fill="rgba(255,255,255,.35)"/><text x="200" y="130" font-size="90" text-anchor="middle" fill="#fff" font-family="sans-serif">${n}</text></svg>` }); });
  const order = p => p.$$eval('#absOrder [data-ord]', l => l.map(x => x.dataset.ord));
  const centre = async (p, id) => { await p.evaluate(() => { document.querySelector('#absOrder').scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }); return p.$eval(`#absOrder [data-ord="${id}"] .ord-pic`, e => { const b = e.getBoundingClientRect(); return { x: b.left + b.width / 2, y: b.top + b.height / 2 }; }); };
  const saved = async p => ((await av(p)).setup.home || {}).photos || [];
  // a mouse drag: press, move in steps, let go
  const mouseDrag = async (p, from, to) => { const a = await centre(p, from), z = await centre(p, to); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100); await p.mouse.up(); await wait(p, 300); };
  // a finger: pointer events of type touch (the browser does not fire mouse or drag events for these), after a press and hold
  const touch = (p, type, x, y, id) => p.evaluate(([t, x, y, id]) => { const el = t === 'pointerdown' ? document.elementFromPoint(x, y) : document; el.dispatchEvent(new PointerEvent(t, { bubbles: true, cancelable: true, composed: true, pointerId: id, pointerType: 'touch', isPrimary: true, clientX: x, clientY: y, button: 0 })); }, [type, x, y, id]);
  const fingerDrag = async (p, from, to, holdMs) => { const a = await centre(p, from), z = await centre(p, to); await touch(p, 'pointerdown', a.x, a.y, 7); await wait(p, holdMs == null ? 500 : holdMs);
    const mid = await p.evaluate(() => !!document.querySelector('.ord-float')); for (let i = 1; i <= 8; i++) await touch(p, 'pointermove', a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8, 7); await touch(p, 'pointerup', z.x, z.y, 7); await wait(p, 300); return mid; };
  const ids = n => PH.slice(0, n).map(x => x[0]);
  // 082: the chooser: tick the tiles, then one button adds them
  const choose = async (p, n) => { for (const id of ids(n)) await p.click(`#absPhotos [data-ord-tick="${id}"]`); await p.click('.ord-selbar [data-ord-act="add"]'); await wait(p, 300); };
  const shotOrder = async (p, name, live) => { if (!SHOTS) return; fs.mkdirSync(SHOTS, { recursive: true });
    // mid-drag, the picture is of the screen as it is (a full-page picture would resize the window and move the photos under the pointer)
    if (live) return p.screenshot({ path: path.join(SHOTS, name), clip: { x: 0, y: 100, width: await p.evaluate(() => window.innerWidth), height: await p.evaluate(() => window.innerHeight - 100 - 70) } });
    await p.evaluate(() => window.scrollTo(0, 0)); await wait(p, 150);
    const bx = await p.$eval('#absHome', e => { const o = document.querySelector('#absOrder').getBoundingClientRect(), h = e.getBoundingClientRect(), wide = window.innerWidth > 600; return { x: wide ? 0 : Math.max(0, h.left), y: Math.max(0, o.top + window.scrollY - 70), w: wide ? window.innerWidth : h.width, h: o.height + 90 }; });
    await p.screenshot({ path: path.join(SHOTS, name), fullPage: true, clip: { x: bx.x, y: bx.y, width: bx.w, height: bx.h } }); };
  const noUndefined = p => p.$eval('#absOrder', e => !/undefined|null|NaN/.test(e.innerText + e.innerHTML.replace(/<img[^>]*>/g, '')));

  // the mock hands back one tiny picture for every photo: in this test each thumbnail is swapped for a coloured, numbered one so the pictures for Tim look real
  const SWAP = `(() => { const C = ${JSON.stringify(COLS)}; const svg = n => 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="' + C[n % C.length] + '"/><rect x="40" y="170" width="320" height="90" fill="rgba(255,255,255,.35)"/><text x="200" y="130" font-size="90" text-anchor="middle" fill="#fff" font-family="sans-serif">' + n + '</text></svg>');
    const fix = () => document.querySelectorAll('[data-ord] img').forEach(i => { const k = i.closest('[data-ord]').dataset.ord; const n = +String(k || '0').replace(/[^0-9]/g, ''); const u = svg(n); if (i.getAttribute('src') !== u) i.setAttribute('src', u); });
    new MutationObserver(fix).observe(document, { childList: true, subtree: true }); })();`;
  let X = await mk(390, 'light'), p = X.p; await X.ctx.addInitScript(SWAP); await picRoute(X.ctx);
  await signIn(p, mkSeed()); await p.goto(sections()); await wait(p, 1200);
  out.imgSrc = await p.$eval('#absPhotos [data-ord="P01"]', e => (e.querySelector('img') || {}).src || null);
  await choose(p, 11);
  // ── 1. the thumbnails, in order, with a number, the room or caption, and the first marked the main photo ──
  expect(JSON.stringify(await order(p)) === JSON.stringify(ids(11)), 'the chosen photos are in the home\'s order (the order taken, never moved yet): ' + (await order(p)).join());
  expect(!(await p.$('#absOrder li button[data-ord-mv="-1"]:not([aria-label^="Move earlier"])')) && !!(await p.$('#absOrder [data-ord] img')), 'each is a picture with a labelled move-earlier button');
  out.captions = await p.$$eval('#absOrder [data-ord]', l => l.map(x => x.querySelector('.ord-n').textContent + ':' + x.querySelector('.ord-cap').textContent));
  expect(out.captions.join() === '1:Kitchen, Bench,2:Living, Morning sun,3:,4:,5:Bedroom,6:,7:Bathroom, New vanity,8:,9:,10:Garden, Back lawn,11:', 'numbers, and the room and caption under each, nothing when there is none: ' + out.captions.join('|'));
  expect(await noUndefined(p), 'nothing prints undefined, null or NaN for a photo with no room or caption');
  const mainShown = await p.$$eval('#absOrder .ord-first', l => l.map(x => !!x.offsetParent)); expect(mainShown[0] && mainShown.slice(1).every(v => !v), 'only the first is marked Main photo');
  expect(!(await side(p)), '390 px: no sideways scroll with 11 photos'); 
  expect((await p.$$('#absOrder .ord-bar button:not([disabled])')).length > 0 && !(await p.$eval('#absOrder', e => /\bUp\b|\bDown\b/.test(e.innerText))), 'no more anonymous Up and Down rows');

  // ── 2. a mouse drag: photo 3 to place 1; the others shift while it is held; the saved order is the new one ──
  { const a = await centre(p, 'P03'), z = await centre(p, 'P01'); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100);
    out.during = await order(p); out.floating = await p.evaluate(() => ({ float: !!document.querySelector('.ord-float'), ghost: document.querySelectorAll('.ord-ghost').length, nums: [...document.querySelectorAll('#absOrder .ord-n')].map(x => x.textContent).join() }));
    await shotOrder(p, 'order-dragging.png', true); await p.mouse.up(); await wait(p, 300); }
  expect(out.during.slice(0, 3).join() === 'P03,P01,P02' && out.floating.float && out.floating.ghost === 1 && out.floating.nums === '1,2,3,4,5,6,7,8,9,10,11', 'while held: the others shift to show the place, a picture follows, the numbers keep up: ' + JSON.stringify(out));
  expect((await order(p)).join() === 'P03,P01,P02,P04,P05,P06,P07,P08,P09,P10,P11' && !(await p.$('.ord-float')), 'dropped: photo 3 is now first, nothing left floating: ' + (await order(p)).join() + ' float=' + (await p.$$('.ord-float')).length);
  expect(await p.$$eval('#absOrder .ord-n', l => l.map(x => x.textContent).join()) === '1,2,3,4,5,6,7,8,9,10,11', 'the numbers follow the new order');
  expect(/Saved/.test(await saveSections(p) || ''), 'saved after the drag');
  expect((await saved(p)).join() === 'P03,P01,P02,P04,P05,P06,P07,P08,P09,P10,P11', 'the saved order after "Save and write the appraisal" is the new order: ' + (await saved(p)).join());
  const sv = await saved(p); expect(sv.every(x => typeof x === 'string'), 'the same plain list of photo ids as before');

  // ── 3. the unsaved-changes warning, as the Up and Down links had it ──
  await p.goto(sections()); await wait(p, 1000); expect(JSON.stringify(await order(p)) === JSON.stringify(sv), 'reloaded: the saved order');
  { let asked = []; p.removeAllListeners('dialog'); p.on('dialog', d => { asked.push(d.message()); d.dismiss(); });
    await mouseDrag(p, 'P04', 'P03'); await p.click('#absPage [data-plink]').catch(() => { }); await wait(p, 300);
    out.asked = asked; expect(asked.length === 1 && /not saved yet/.test(asked[0]), 'after a drag, leaving the page asks first, as it did after Up and Down: ' + asked.join('|'));
    p.removeAllListeners('dialog'); p.on('dialog', d => d.accept()); }

  // ── 4. a finger (pointer type touch): press and hold, then drag, does the same ──
  await p.goto(sections()); await wait(p, 1000);
  const mid = await fingerDrag(p, 'P03', 'P05'); const o4 = await order(p);
  expect(mid, 'after the hold, a picture follows the finger');
  expect(o4[4] === 'P03' && o4[3] === 'P05', 'a finger drag moves a photo: ' + o4.join());
  await p.goto(sections()); await wait(p, 1000);   // back to the saved order, then the same drag as the mouse: the 3rd to the 1st
  const base = await order(p); const third = base[2], first = base[0];
  await fingerDrag(p, third, first, 100);
  expect(JSON.stringify(await order(p)) === JSON.stringify(base) , 'a finger that moves before the hold is a scroll: nothing moves');
  const mid2 = await fingerDrag(p, third, first, 500); const o5 = await order(p);
  expect(mid2 && o5[0] === third && o5[1] === first, 'a finger drag of photo 3 to place 1: ' + o5.slice(0, 3).join());
  expect(/Saved/.test(await saveSections(p) || ''), 'saved after the touch drag');
  expect(JSON.stringify(await saved(p)) === JSON.stringify(o5), 'the saved order is the one the finger made');
  // a finger that presses and moves at once (a scroll) leaves the photo where it was, and the touch is not blocked
  { const before = await order(p), a = await centre(p, before[4]); await touch(p, 'pointerdown', a.x, a.y, 9); await touch(p, 'pointermove', a.x, a.y - 60, 9); await wait(p, 500); await touch(p, 'pointermove', a.x, a.y - 120, 9); await touch(p, 'pointerup', a.x, a.y - 120, 9); await wait(p, 200);
    expect(JSON.stringify(await order(p)) === JSON.stringify(before) && !(await p.$('.ord-float')), 'a finger that moves at once scrolls: no drag started'); }

  // ── 5. dropping outside puts it back; Esc too ──
  { const before = await order(p); const a = await centre(p, before[2]); await p.mouse.move(a.x, a.y); await p.mouse.down(); await p.mouse.move(a.x + 5, a.y + 5); await p.mouse.move(a.x, 20, { steps: 4 }); await wait(p, 100);
    const back = await order(p); await p.mouse.up(); await wait(p, 300);
    expect(JSON.stringify(back) === JSON.stringify(before) && JSON.stringify(await order(p)) === JSON.stringify(before) && !(await p.$('.ord-float')), 'dropped outside: it goes back'); }
  { const before = await order(p), a = await centre(p, before[2]), z = await centre(p, before[0]); await p.mouse.move(a.x, a.y); await p.mouse.down(); await p.mouse.move(a.x + 5, a.y + 5); await p.mouse.move(z.x, z.y, { steps: 5 }); await p.keyboard.press('Escape'); await p.mouse.up(); await wait(p, 300);
    expect(JSON.stringify(await order(p)) === JSON.stringify(before), 'Esc while dragging: it goes back'); }
  { const a = await centre(p, (await order(p))[1]); await p.mouse.move(a.x, a.y); await p.mouse.down(); await p.mouse.up(); await wait(p, 200); expect(!(await p.$('.ord-float')), 'a plain click is not a drag'); }

  // ── 6. the arrows, Make main and Remove, for anyone who cannot drag ──
  await p.goto(sections()); await wait(p, 1000); let o = await order(p);
  expect(await p.$eval(`[data-ord="${o[0]}"] [data-ord-mv="-1"]`, e => e.disabled) && await p.$eval(`[data-ord="${o[o.length - 1]}"] [data-ord-mv="1"]`, e => e.disabled) && !(await p.$eval(`[data-ord="${o[0]}"] [data-ord-mv="1"]`, e => e.disabled)), 'move earlier is off on the first, move later is off on the last');
  expect(await p.$eval(`[data-ord="${o[0]}"] [data-ord-first]`, e => e.disabled), 'Make main is off on the main photo');
  await p.click(`[data-ord="${o[0]}"] [data-ord-mv="1"]`); await wait(p, 200); let o2 = await order(p);
  expect(o2[0] === o[1] && o2[1] === o[0], 'move later: the first goes to place 2');
  expect(await p.evaluate(id => document.activeElement && document.activeElement.closest('[data-ord]') && document.activeElement.closest('[data-ord]').dataset.ord === id, o[0]), 'focus stays with the photo that moved');
  await p.click(`[data-ord="${o[0]}"] [data-ord-mv="-1"]`); await wait(p, 200); expect(JSON.stringify(await order(p)) === JSON.stringify(o), 'move earlier puts it back');
  const lastId = o[o.length - 1]; await p.click(`[data-ord="${lastId}"] [data-ord-mv="-1"]`); await wait(p, 200); o2 = await order(p); expect(o2[o.length - 2] === lastId, 'move earlier on the last');
  await p.click(`[data-ord="${lastId}"] [data-ord-mv="1"]`); await wait(p, 200); expect(JSON.stringify(await order(p)) === JSON.stringify(o), 'and the last again');
  await p.click(`[data-ord="${o[4]}"] [data-ord-first]`); await wait(p, 200); o2 = await order(p); expect(o2[0] === o[4] && o2.slice(1).join() === o.filter(x => x !== o[4]).join(), 'Make main puts it first, the rest keep their order');
  expect(/Saved/.test(await saveSections(p) || '') && JSON.stringify(await saved(p)) === JSON.stringify(o2), 'saved after Make main');
  const rm = o2[3]; await p.click(`[data-ord="${rm}"] [data-ord-rm]`); await wait(p, 300); const o3 = await order(p);
  expect(o3.length === o2.length - 1 && !o3.includes(rm) && !!(await p.$(`#absPhotos [data-ord-tick="${rm}"]`)), 'Remove takes it out of the order, and it can be ticked again above');
  expect(o3.join() === o2.filter(x => x !== rm).join(), 'the others stay in order');
  expect(/Saved/.test(await saveSections(p) || '') && JSON.stringify(await saved(p)) === JSON.stringify(o3), 'saved after Remove');
  expect(await noUndefined(p), 'still no "undefined"'); expect(!(await side(p)), '390 px: no sideways scroll after the moves');

  // ── 7. a sent appraisal: the thumbnails in order, nothing can be dragged or moved ──
  await p.goto(sections('AVS')); await wait(p, 1000);
  expect((await order(p)).join() === 'P02,P01,P03', 'a sent appraisal shows its photos in order: ' + (await order(p)).join());
  expect(!(await p.$('#absOrder button')) && !(await p.$('#absOrder [data-ord-mv="-1"]')), 'a sent appraisal: no arrows, no Make main, no Remove');
  { const a = await centre(p, 'P03'), z = await centre(p, 'P02'); await p.mouse.move(a.x, a.y); await p.mouse.down(); await p.mouse.move(a.x + 5, a.y + 5); await p.mouse.move(z.x, z.y, { steps: 6 }); const f = await p.$('.ord-float'); await p.mouse.up(); await wait(p, 200);
    expect(!f && (await order(p)).join() === 'P02,P01,P03', 'a sent appraisal: dragging does nothing'); }
  expect((await db(p)).appraisal_views.find(v => v.id === 'AVS').setup.home.photos.join() === 'P02,P01,P03', 'and nothing about it changed');
  expect(await noUndefined(p), 'sent: no "undefined"'); expect(!(await side(p)), 'sent, 390 px: no sideways scroll');
  await X.ctx.close();

  // ── 8. 17 photos, most with no room: three across at 390 px, five or six across on a desktop; light, dark, and the sizes of the controls ──
  const lay = async (p, label) => { const r = await p.$eval('#absOrder', e => { const L = [...e.children], tops = [...new Set(L.map(x => Math.round(x.getBoundingClientRect().top + scrollY)))]; const t0 = L[0].getBoundingClientRect(), o = e.getBoundingClientRect();
      const small = [...e.querySelectorAll('.ord-bar button:not([disabled]), .ord-x')].map(b => { const q = b.getBoundingClientRect(); return Math.min(q.width, q.height); });
      const hs = L.map(x => Math.round(x.getBoundingClientRect().height)), cap = [...e.querySelectorAll('.ord-cap')].filter(c => c.offsetParent).map(c => c.getBoundingClientRect().height);
      return { n: L.length, rows: tops.length, across: L.filter(x => Math.round(x.getBoundingClientRect().top) === Math.round(t0.top)).length, height: Math.round(o.height), tile: Math.round(t0.width), minTap: Math.round(Math.min(...small)), tileH: [...new Set(hs)].join('/'), capMax: Math.max(0, ...cap) }; }); out[label] = r; return r; };
  X = await mk(390, 'light'); p = X.p; await X.ctx.addInitScript(SWAP); await picRoute(X.ctx); await signIn(p, mkSeed()); await p.goto(sections()); await wait(p, 1200); await choose(p, 17);
  { const r = await lay(p, 'layout390'); expect(r.n === 17 && r.across === 3 && r.rows === 6, '390 px: 17 photos, three across: ' + JSON.stringify(r)); expect(r.minTap >= 34, 'every arrow, Main link and x has at least 34 px wide and 36 high: ' + r.minTap); expect(r.capMax < 20, 'room and caption on one line'); }
  expect(!(await side(p)), '390 px, 17 photos: no sideways scroll'); await shotOrder(p, 'order-390-light.png');
  { const a = await centre(p, 'P03'), z = await centre(p, 'P01'); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100); await shotOrder(p, 'order-dragging.png', true); await p.mouse.up(); await wait(p, 300); }
  expect((await order(p)).slice(0, 3).join() === 'P03,P01,P02', '390 px, small tiles: a mouse drag of photo 3 to place 1');
  expect(await fingerDrag(p, 'P05', 'P02') && (await order(p)).slice(0, 4).join() === 'P03,P01,P05,P02', '390 px, small tiles: a touch-type drag of photo 5 to place 3: ' + (await order(p)).slice(0, 4).join());
  await X.ctx.close();
  X = await mk(390, 'dark'); p = X.p; await X.ctx.addInitScript(SWAP); await picRoute(X.ctx); await signIn(p, mkSeed()); await p.goto(sections()); await wait(p, 1200); await choose(p, 17);
  expect(!(await side(p)), 'dark, 390 px: no sideways scroll'); await shotOrder(p, 'order-390-dark.png');
  { const bg = await p.$eval('.ord-tile', e => getComputedStyle(e).backgroundColor); out.darkTile = bg; expect(/rgb\(34, 33, 32\)/.test(bg), 'dark: the thumbnail card is dark: ' + bg); }
  await X.ctx.close();
  X = await mk(1100, 'dark'); p = X.p; await X.ctx.addInitScript(SWAP); await picRoute(X.ctx); await signIn(p, mkSeed()); await p.goto(sections()); await wait(p, 1200); await choose(p, 17);
  { const r = await lay(p, 'layoutDesktop'); expect(r.n === 17 && (r.across === 5 || r.across === 6) && r.rows <= 4, 'desktop: 17 photos, five or six across, at most four rows: ' + JSON.stringify(r)); expect(r.minTap >= 34, 'desktop: tap areas at least 34 px'); }
  expect(!(await side(p)), 'desktop, dark: no sideways scroll');
  await mouseDrag(p, 'P05', 'P02'); expect((await order(p)).slice(0, 3).join() === 'P01,P05,P02', 'desktop: a mouse drag of photo 5 to place 2: ' + (await order(p)).slice(0, 3).join());
  await shotOrder(p, 'order-desktop-dark.png');
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: errs.concat(['crashed']) }, null, 1)); process.exit(1); });
