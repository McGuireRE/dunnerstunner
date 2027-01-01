// Drag to order a comparable's photos on the Comparables screen (Tim, 16 December 2026: the FIRST photo is the one in print, and dragging
// takes the place of "Use in print"), against the mock database with invented data only. The shared engine DRAGORD (drag-order-core.js)
// draws the tiles and does the dragging; the page saves at once: the print mark is cleared and each photo's place is written 1 to n.
// Checked: the tiles in order with numbers, only the first "In print", no "Use in print" anywhere; a mouse drag of photo 3 to place 1
// (the others shift while it is held, the badge is on the first while held, nothing left floating, the database holds 1 to n in the new
// order with no print mark, the redrawn screen agrees); the same by a finger after a press and hold; a finger that moves at once drags
// nothing and writes nothing; dropping outside and Esc put it back and write nothing; the arrows (off at the ends, focus stays with the
// photo); a legacy print mark (photo 4 with cover set shows first, then moving another photo first clears the mark); the x removes a photo
// and the next becomes "In print"; the other comparables are untouched throughout; a save that fails leaves the screen showing the
// database's order with "Not saved"; a sent appraisal shows the tiles with nothing movable; the sealed copy lists a comparable's photos in
// exactly the order of the tiles; 390 px with 12 photos (three across), tap sizes, dark mode, a desktop drag; and the guard that the
// source holds one drag engine. Run with SHOTS_DIR=/some/folder to also write the pictures (comp-order-390-light.png and so on).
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
const CA = '33333333-cccc-4ccc-8ccc-0000000000a1', CB = '33333333-cccc-4ccc-8ccc-0000000000a2', CC = '33333333-cccc-4ccc-8ccc-0000000000a3', CS = '33333333-cccc-4ccc-8ccc-0000000000a4';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Thanks for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true } };
const rec = (id, pid, address, o) => Object.assign({ id, property_id: pid, title: address + ': Market Appraisal', address, prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: 'agent-test@example.com', created_at: now, updated_at: now,
  setup: JSON.parse(JSON.stringify(SETUP)), kind: 'standard', private_notes: 'TIM-PRIVATE: invented.',
  fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 520000, high: 575000 }], method: { name: 'Deadline sale', key: 'deadline', text: 'I\'d recommend a deadline sale.' } },
  sections: [{ type: 'byline', text: 'Prepared for Robin by Tim McGuire' }, { type: 'heading', text: 'My opinion of price' }, { type: 'opinion' }, { type: 'heading', text: 'How I would sell it' }, { type: 'method' }] }, o || {});
const prop = (id, address) => ({ id, address, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now });
const comp = (id, av, i, address, o) => Object.assign({ id, appraisal_id: av, position: i + 1, shown: true, status: 'sold', address, suburb: 'Rbvale', price: 540000 + i * 10000, sold_on: day(30 + i), listed_on: day(50 + i), method: 'Private treaty', days_to_sell: 20,
  bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const MEDIA = (av, cid, tag, n) => Array.from({ length: n }, (_, k) => ({ id: tag + String(k + 1).padStart(2, '0'), appraisal_id: av, comp_id: cid, path: `appraisals/${av}/comps/${cid}/${tag}${k + 1}.jpg`, cover: false, position: k + 1, source: 'upload', file_name: tag + (k + 1) + '.jpg', created_at: '2026-12-01T01:' + String(10 + k).padStart(2, '0') + ':00Z' }));
const SEED = nA => { const ma = MEDIA('AVB', CA, 'MA', nA), mb = MEDIA('AVB', CB, 'MB', 3), mc = MEDIA('AVB', CC, 'MC', 2), ms = MEDIA('AVS', CS, 'MS', 3), all = ma.concat(mb, mc, ms), so = {};
  all.forEach(m => { so[m.path] = { size: 5000, mime: 'image/jpeg', bucket: 'appraisal-media' }; });
  return { properties: [prop('P1', 'RB 3 Home Road, Rbvale'), prop('P3', 'RB 5 Home Road, Rbvale')], property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000a1', property_id: 'P1', position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: 'rb-owner@example.com', phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], first_visits: [], qa_answers: [], property_fact_values: [], property_profile: [],
    appraisal_views: [rec('AVB', 'P1', 'RB 3 Home Road, Rbvale'), rec('AVS', 'P3', 'RB 5 Home Road, Rbvale', { status: 'sent' })],
    appraisal_comps: [comp(CA, 'AVB', 0, 'RB 12 Seal Road, Rbvale'), comp(CB, 'AVB', 1, 'RB 30 Seal Road, Rbvale'), comp(CC, 'AVB', 2, 'RB 44 Seal Road, Rbvale', { shown: false }), comp(CS, 'AVS', 0, 'RB 9 Sent Road, Rbvale')],
    appraisal_media: all, storage_objects: so, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };
const COLS = ['#3f7d6b', '#c97b4a', '#5b74a8', '#a8566b', '#7e8a3f', '#8a6fb0', '#4a9aa8', '#b08a3f', '#6b6b6b', '#a85a3a', '#4f8a4f', '#7a5aa0'];
(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    // each thumbnail is swapped for a coloured, numbered picture (the number is the digits of the photo's id), so the pictures for Tim look real
    await ctx.addInitScript(`(() => { const C = ${JSON.stringify(COLS)}; const svg = n => 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="' + C[n % C.length] + '"/><rect x="40" y="170" width="320" height="90" fill="rgba(255,255,255,.35)"/><text x="200" y="130" font-size="90" text-anchor="middle" fill="#fff" font-family="sans-serif">' + n + '</text></svg>');
      const fix = () => document.querySelectorAll('.ord-tile img').forEach(i => { const n = +String(i.closest('[data-ord]').dataset.ord).replace(/[^0-9]/g, ''); const u = svg(n); if (i.getAttribute('src') !== u) i.setAttribute('src', u); });
      new MutationObserver(fix).observe(document, { childList: true, subtree: true }); })();`);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|sent copy never changes|row-level security|Agent only|net::ERR/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, seed) => { await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, seed); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const setLS = (p, o) => p.evaluate(x => { Object.entries(x).forEach(([k, v]) => v == null ? localStorage.removeItem(k) : localStorage.setItem(k, String(v))); }, o);
  const comps = (av, id) => PB + 'appraisals/' + (av || 'AVB') + '/comps';
  const grid = cid => '#cmpOrd-' + cid;
  const order = (p, cid) => p.$$eval(grid(cid) + ' [data-ord]', l => l.map(x => x.dataset.ord));
  const dbOrder = async (p, cid) => (await db(p)).appraisal_media.filter(m => m.comp_id === cid).sort((a, b) => (+!!b.cover - +!!a.cover) || ((a.position || 0) - (b.position || 0)) || (a.created_at < b.created_at ? -1 : a.created_at > b.created_at ? 1 : 0) || (String(a.id) < String(b.id) ? -1 : 1)).map(m => m.id);
  const positions = async (p, cid) => (await db(p)).appraisal_media.filter(m => m.comp_id === cid).sort((a, b) => a.position - b.position).map(m => m.id + ':' + m.position + (m.cover ? 'C' : '')).join();
  const others = async (p, skip) => JSON.stringify((await db(p)).appraisal_media.filter(m => m.comp_id !== skip).sort((a, b) => a.id < b.id ? -1 : 1));
  const note = (p, cid) => p.evaluate(i => { const n = document.getElementById('bn-cmpPh-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, cid);
  const centre = async (p, cid, id) => { await p.evaluate(g => { document.querySelector(g).scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }, grid(cid)); return p.$eval(`${grid(cid)} [data-ord="${id}"] .ord-pic`, e => { const r = e.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; }); };
  const mouseDrag = async (p, cid, from, to) => { const a = await centre(p, cid, from), z = await centre(p, cid, to); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100); await p.mouse.up(); await wait(p, 900); };
  const touch = (p, type, x, y, id) => p.evaluate(([t, x, y, id]) => { const el = t === 'pointerdown' ? document.elementFromPoint(x, y) : document; el.dispatchEvent(new PointerEvent(t, { bubbles: true, cancelable: true, composed: true, pointerId: id, pointerType: 'touch', isPrimary: true, clientX: x, clientY: y, button: 0 })); }, [type, x, y, id]);
  const fingerDrag = async (p, cid, from, to, holdMs) => { const a = await centre(p, cid, from), z = await centre(p, cid, to); await touch(p, 'pointerdown', a.x, a.y, 7); await wait(p, holdMs == null ? 500 : holdMs);
    const mid = await p.evaluate(() => !!document.querySelector('.ord-float')); for (let i = 1; i <= 8; i++) await touch(p, 'pointermove', a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8, 7); await touch(p, 'pointerup', z.x, z.y, 7); await wait(p, 900); return mid; };
  const firstBadge = (p, cid) => p.$$eval(grid(cid) + ' [data-ord]', l => l.map(x => { const b = x.querySelector('.ord-badge-first'); return !!(b && b.offsetParent && /In print/.test(b.textContent)); }));
  const shotEl = async (p, cid, name) => { if (!SHOTS) return; fs.mkdirSync(SHOTS, { recursive: true }); await p.evaluate(c => { const e = document.querySelector('[data-cmp="' + c + '"]'); e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -20); }, cid); await wait(p, 200);
    await p.screenshot({ path: path.join(SHOTS, name), clip: { x: 0, y: 0, width: await p.evaluate(() => window.innerWidth), height: await p.evaluate(() => Math.min(window.innerHeight, 844)) } }); };
  const idsOf = (tag, n) => Array.from({ length: n }, (_, k) => tag + String(k + 1).padStart(2, '0'));
  const A7 = idsOf('MA', 7);

  // ── 1. the tiles: in order, numbered, only the first says "In print", no "Use in print" ──
  let X = await mk(390, 'light'), p = X.p; await signIn(p, SEED(7)); await p.goto(comps()); await wait(p, 1500);
  expect((await order(p, CA)).join() === A7.join() && (await order(p, CB)).join() === 'MB01,MB02,MB03', 'the photos are in order on the tiles: ' + (await order(p, CA)).join());
  expect((await p.$$eval(grid(CA) + ' .ord-n', l => l.map(x => x.textContent))).join() === '1,2,3,4,5,6,7', 'each tile has its number');
  expect((await firstBadge(p, CA)).join() === 'true,false,false,false,false,false,false' && (await firstBadge(p, CB)).join() === 'true,false,false', 'only the first photo says In print: ' + (await firstBadge(p, CA)).join());
  expect(await p.$eval(grid(CA), e => e.classList.contains('ord-lead') && e.classList.contains('cmp-ord')) && await p.$eval(grid(CA) + ' .ord-tile:first-child', e => getComputedStyle(e).borderTopColor !== getComputedStyle(e.nextElementSibling).borderTopColor), 'the first photo, the one in print, is the outlined one');
  expect(!/Use in print/.test(await p.evaluate(() => document.body.innerText)) && !(await p.$('[data-med-cover]')), 'no "Use in print" anywhere on the screen');
  out.hint = await p.$eval('#cmpOrdHint-' + CA, e => e.textContent);
  expect(out.hint === 'The first photo is the one in print. Drag a photo to move it (on a phone, press and hold it first), or use the arrows.' && !!(await p.$('#cmpOrdHint-' + CB)), 'the one-line hint is above each grid of two or more photos');
  expect(!(await p.$$eval('.cmp-ord', l => l.some(x => /undefined|null|NaN/.test(x.innerText)))), 'nothing prints undefined');
  expect(await p.$eval('[data-cmp="' + CC + '"]', e => e.classList.contains('off')) && await p.$eval('[data-cmp="' + CC + '"] .cmp-ord img', e => +getComputedStyle(e).opacity < 1), 'a hidden comparable dims its photos too');
  expect(!(await side(p)), '390 px: no sideways scroll'); await shotEl(p, CA, 'comp-order-390-light.png');
  const startOthers = await others(p, CA), startA = await positions(p, CA);
  expect(startA === A7.map((x, i) => x + ':' + (i + 1)).join(), 'the start: positions 1 to 7, no print mark');

  // ── 2. a mouse drag: photo 3 to place 1 ──
  { const a = await centre(p, CA, 'MA03'), z = await centre(p, CA, 'MA01'); await p.mouse.move(a.x, a.y); await p.mouse.down(); for (let i = 1; i <= 8; i++) await p.mouse.move(a.x + (z.x - a.x) * i / 8, a.y + (z.y - a.y) * i / 8); await wait(p, 100);
    out.during = await order(p, CA); out.held = await p.evaluate(g => ({ float: !!document.querySelector('.ord-float'), ghost: document.querySelectorAll('.ord-ghost').length, nums: [...document.querySelectorAll(g + ' .ord-n')].map(x => x.textContent).join() }), grid(CA));
    out.badgeHeld = await firstBadge(p, CA);
    if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await p.screenshot({ path: path.join(SHOTS, 'comp-order-dragging.png'), clip: { x: 0, y: 60, width: 390, height: 600 } }); }
    await p.mouse.up(); await wait(p, 900); }
  expect(out.during.slice(0, 3).join() === 'MA03,MA01,MA02' && out.held.float && out.held.ghost === 1 && out.held.nums === '1,2,3,4,5,6,7', 'while held: the others shift, a picture follows, the numbers keep up: ' + JSON.stringify(out.held));
  expect(out.badgeHeld[0] && out.badgeHeld.slice(1).every(v => !v), 'while held, the In print badge is on whichever photo is first');
  expect(!(await p.$('.ord-float')) && !(await p.$('.ord-ghost')), 'dropped: nothing left floating');
  const N1 = ['MA03', 'MA01', 'MA02', 'MA04', 'MA05', 'MA06', 'MA07'];
  expect((await positions(p, CA)) === N1.map((x, i) => x + ':' + (i + 1)).join(), 'the database holds positions 1 to 7 in the new order with no print mark: ' + await positions(p, CA));
  expect((await order(p, CA)).join() === N1.join() && (await firstBadge(p, CA))[0], 'the redrawn screen agrees: ' + (await order(p, CA)).join());
  expect((await note(p, CA)) === 'Saved. The first photo is the one in print.|ok', 'it says it saved: ' + await note(p, CA));
  expect(await others(p, CA) === startOthers, 'the other comparables\' photos are untouched');

  // ── 3. a finger: press and hold, then drag; a finger that moves at once drags nothing and writes nothing ──
  { const before = JSON.stringify((await db(p)).appraisal_media), mid = await fingerDrag(p, CA, 'MA05', 'MA03'); const o = await order(p, CA);
    expect(mid && o[0] === 'MA05' && o[1] === 'MA03', 'a finger drag of photo 5 to place 1: ' + o.join());
    expect(await dbOrder(p, CA).then(x => x.join()) === o.join() && !(await positions(p, CA)).includes('C'), 'the finger\'s order is saved: ' + await positions(p, CA));
    const o2 = await order(p, CA), snap = JSON.stringify((await db(p)).appraisal_media), a = await centre(p, CA, o2[4]);
    await touch(p, 'pointerdown', a.x, a.y, 9); await touch(p, 'pointermove', a.x, a.y - 60, 9); await wait(p, 500); await touch(p, 'pointermove', a.x, a.y - 120, 9); await touch(p, 'pointerup', a.x, a.y - 120, 9); await wait(p, 600);
    expect((await order(p, CA)).join() === o2.join() && !(await p.$('.ord-float')) && JSON.stringify((await db(p)).appraisal_media) === snap, 'a finger that moves at once scrolls: nothing dragged, nothing written');
    expect(before !== snap, 'sanity: the finger drag did write'); }

  // ── 4. dropping outside, and Esc, put it back and write nothing ──
  { const o = await order(p, CA), snap = JSON.stringify((await db(p)).appraisal_media), a = await centre(p, CA, o[2]);
    await p.mouse.move(a.x, a.y); await p.mouse.down(); await p.mouse.move(a.x + 5, a.y + 5); await p.mouse.move(a.x, 20, { steps: 4 }); await wait(p, 100); const back = await order(p, CA); await p.mouse.up(); await wait(p, 700);
    expect(back.join() === o.join() && (await order(p, CA)).join() === o.join() && JSON.stringify((await db(p)).appraisal_media) === snap && !(await p.$('.ord-float')), 'dropped outside: it goes back, nothing written');
    const z = await centre(p, CA, o[0]), a2 = await centre(p, CA, o[2]); await p.mouse.move(a2.x, a2.y); await p.mouse.down(); await p.mouse.move(a2.x + 5, a2.y + 5); await p.mouse.move(z.x, z.y, { steps: 5 }); await p.keyboard.press('Escape'); await p.mouse.up(); await wait(p, 700);
    expect((await order(p, CA)).join() === o.join() && JSON.stringify((await db(p)).appraisal_media) === snap, 'Esc while dragging: it goes back, nothing written'); }

  // ── 5. the arrows: off at the ends, focus stays with the photo; no make-first button ──
  { await p.goto(comps()); await wait(p, 1300); const o = await order(p, CA);
    expect(!(await p.$(grid(CA) + ' [data-ord-first]')) && !(await p.$(grid(CA) + ' .ord-first')), 'arrows and dragging only: no make-first button');
    expect(await p.$eval(`${grid(CA)} [data-ord="${o[0]}"] [data-ord-mv="-1"]`, e => e.disabled) && await p.$eval(`${grid(CA)} [data-ord="${o[6]}"] [data-ord-mv="1"]`, e => e.disabled) && !(await p.$eval(`${grid(CA)} [data-ord="${o[0]}"] [data-ord-mv="1"]`, e => e.disabled)), 'earlier is off on the first, later is off on the last');
    await p.click(`${grid(CA)} [data-ord="${o[0]}"] [data-ord-mv="1"]`); await wait(p, 900); const o2 = await order(p, CA);
    expect(o2[0] === o[1] && o2[1] === o[0] && (await dbOrder(p, CA)).join() === o2.join(), 'move later: the first goes to place 2 and it is saved');
    expect(await p.evaluate(([g, id]) => { const a = document.activeElement; return !!a && a.closest('[data-ord]') && a.closest('[data-ord]').dataset.ord === id && a.hasAttribute('data-ord-mv'); }, [grid(CA), o[0]]), 'focus stays with the photo that moved');
    await p.click(`${grid(CA)} [data-ord="${o[0]}"] [data-ord-mv="-1"]`); await wait(p, 900); expect((await order(p, CA)).join() === o.join(), 'move earlier puts it back');
    expect((await note(p, CA)) === 'Saved. The first photo is the one in print.|ok', 'the arrow says it saved'); }

  // ── 6. a legacy print mark: photo 4 has cover set and shows first; moving another photo first clears the mark ──
  { await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_media.forEach(m => { if (m.comp_id === '33333333-cccc-4ccc-8ccc-0000000000a1') { m.cover = false; m.position = +m.id.slice(2); } }); d.appraisal_media.find(m => m.id === 'MA04').cover = true; localStorage.setItem('mockdb', JSON.stringify(d)); });
    await p.goto(comps()); await wait(p, 1300); const o = await order(p, CA);
    expect(o[0] === 'MA04' && (await firstBadge(p, CA))[0], 'legacy: the photo with the print mark shows first, In print: ' + o.join());
    await mouseDrag(p, CA, 'MA06', 'MA04'); const o2 = await order(p, CA);
    expect(o2[0] === 'MA06' && o2[1] === 'MA04', 'moving another photo to first: ' + o2.join());
    expect(!(await positions(p, CA)).includes('C') && (await positions(p, CA)).startsWith('MA06:1,MA04:2,MA01:3'), 'the print mark is cleared and the places are 1 to 7: ' + await positions(p, CA));
    await p.goto(comps()); await wait(p, 1300); expect((await order(p, CA))[0] === 'MA06' && (await firstBadge(p, CA))[0], 'after a reload that other photo is first and In print');
    out.sealBefore = (await order(p, CA)).join(); }

  // ── 7. the x removes a photo, and the next one becomes In print ──
  { const o = await order(p, CA), snap = await others(p, CA); await p.click(`${grid(CA)} [data-ord="${o[0]}"] [data-ord-rm]`); await wait(p, 1200); const o2 = await order(p, CA);
    expect(o2.join() === o.slice(1).join() && (await firstBadge(p, CA))[0] && !(await db(p)).appraisal_media.some(m => m.id === o[0]), 'the x removes the first and the next becomes In print: ' + o2.join());
    expect((await note(p, CA)) === 'Photo removed.|ok' && await others(p, CA) === snap, 'it says so, and the other comparables are untouched'); }

  // ── 8. a save that fails: the screen shows what the database really holds, and says so ──
  { const o = await order(p, CA); await setLS(p, { mockHomeFail: 'Failed to fetch' }); const snap = JSON.stringify((await db(p)).appraisal_media);
    await mouseDrag(p, CA, o[2], o[0]); await setLS(p, { mockHomeFail: null });
    expect((await order(p, CA)).join() === o.join() && JSON.stringify((await db(p)).appraisal_media) === snap, 'a failed save: the screen shows the database\'s order, nothing changed: ' + (await order(p, CA)).join());
    expect((await note(p, CA)) === 'Not saved. Check you have signal, then try again.|err', 'and says Not saved: ' + await note(p, CA)); }

  // ── 8b. a save that fails with an old print mark in place (found in review). Since 082 the whole move is one all-or-nothing step, so no
  //        part of it can save alone: it all saved, or nothing did, and the screen shows which ──
  { const CAID = '33333333-cccc-4ccc-8ccc-0000000000a1';
    const reset = async mark => { await p.evaluate(([cid, mk]) => { const d = JSON.parse(localStorage.getItem('mockdb')); const L = d.appraisal_media.filter(m => m.comp_id === cid).sort((a, b) => a.id < b.id ? -1 : 1); L.forEach((m, i) => { m.cover = m.id === mk; m.position = i + 1; }); localStorage.setItem('mockdb', JSON.stringify(d)); }, [CAID, mark]); await p.goto(comps()); await wait(p, 1300); };
    expect(CA === CAID, 'sanity: the comparable under test');
    // (i) it fails: nothing at all is written, the old print mark stays, the screen is as it was
    await reset('MA04'); let o = await order(p, CA), snap = JSON.stringify((await db(p)).appraisal_media);
    expect(o[0] === 'MA04', 'the marked photo shows first: ' + o.join());
    await setLS(p, { mockHomeFail: 'Failed to fetch' }); await mouseDrag(p, CA, o[3], o[0]); await setLS(p, { mockHomeFail: null });
    expect(JSON.stringify((await db(p)).appraisal_media) === snap && (await order(p, CA)).join() === o.join() && (await firstBadge(p, CA))[0], 'the move failed: nothing was written, the print mark is still on the same photo, and it is still first: ' + (await order(p, CA)).join());
    expect((await note(p, CA)) === 'Not saved. Check you have signal, then try again.|err', 'it says Not saved: ' + await note(p, CA));
    // (ii) the database does all of it but its answer is lost on the way back: the screen shows the move, and says it saved
    await setLS(p, { mockLoseReply: 'agent_appraisal_photo_order' }); await mouseDrag(p, CA, o[3], o[0]); await setLS(p, { mockLoseReply: null });
    { const after = await order(p, CA), held = await dbOrder(p, CA); expect(after[0] === o[3] && after.join() === held.join() && !(await positions(p, CA)).includes('C') && (await note(p, CA)) === 'Saved. The first photo is the one in print.|ok', 'the answer was lost but it saved: the screen shows it, and says saved: ' + after.join() + ' / ' + await note(p, CA)); }
    // (iii) refused with a reason: nothing written, and the reason shows
    await reset('MA04'); o = await order(p, CA); snap = JSON.stringify((await db(p)).appraisal_media);
    await setLS(p, { mockHomeFail: 'This comparable is no longer here.' }); await mouseDrag(p, CA, o[3], o[0]); await setLS(p, { mockHomeFail: null });
    const after = await order(p, CA); expect(JSON.stringify((await db(p)).appraisal_media) === snap && after.join() === o.join() && (await note(p, CA)) === 'Not saved: This comparable is no longer here.|err', 'refused: nothing written, and it says why: ' + await note(p, CA));
    // the same move again: now it saves whole, and the mark is gone
    await mouseDrag(p, CA, after[1], after[0]);
    expect(!(await positions(p, CA)).includes('C') && (await order(p, CA))[0] === after[1] && (await note(p, CA)) === 'Saved. The first photo is the one in print.|ok', 'moved again with signal: saved whole, the mark cleared: ' + await positions(p, CA));
    // (iv) a photo this screen has not drawn (added in another tab, in the same place as the first): a move puts it after the ones
    //       just ordered, so no two share a place and nothing unseen jumps ahead
    await reset(null); o = await order(p, CA);
    // added through the database while this screen stays as drawn (what another tab does), in place 1, the same place as the first photo
    out.unseen = await p.evaluate(async cid => { const c = window.supabase.createClient(), path = 'appraisals/AVB/comps/' + cid + '/unseen-rb.jpg';
      const up = await c.storage.from('appraisal-media').upload(path, new Blob(['x'], { type: 'image/jpeg' }), { contentType: 'image/jpeg', upsert: false });
      const ins = await c.from('appraisal_media').insert({ appraisal_id: 'AVB', comp_id: cid, path, file_name: 'unseen-rb.jpg', position: 1, source: 'upload' });
      return { up: up.error ? up.error.message : 'ok', ins: ins.error ? ins.error.message : 'ok' }; }, CA);
    expect(out.unseen.ins === 'ok' && !(await order(p, CA)).some(x => !o.includes(x)), 'an unseen photo is in the database and not on this screen: ' + JSON.stringify(out.unseen));
    await mouseDrag(p, CA, o[2], o[0]);
    { const L = (await db(p)).appraisal_media.filter(m => m.comp_id === CA).sort((a, b) => a.position - b.position), ps = L.map(m => m.position), un = L.find(m => m.file_name === 'unseen-rb.jpg');
      expect(L[0].id === o[2] && L[1].id === o[0] && un && un.position === L.length && ps.join() === ps.map((_, i) => i + 1).join(), 'the unseen photo goes after the ones just ordered, and no two share a place: ' + L.map(m => m.id.slice(0, 6) + ':' + m.position).join());
      expect((await order(p, CA)).join() === (await dbOrder(p, CA)).join() && (await order(p, CA))[0] === o[2] && (await order(p, CA)).length === L.length, 'the redrawn screen shows the saved order, the moved photo first, the unseen one now last: ' + (await order(p, CA)).join()); }
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_media = d.appraisal_media.filter(m => m.file_name !== 'unseen-rb.jpg'); localStorage.setItem('mockdb', JSON.stringify(d)); }); await reset(null); }

  // ── 8c. no signal at all (found in the second review): the photo writes fail AND the redraw cannot read the appraisal. The screen stays
  //        the Comparables screen, the photos go back to the order that is saved, and it says so. Then, with signal, a move saves. ──
  { const o = await order(p, CA), snap = JSON.stringify((await db(p)).appraisal_media);
    await setLS(p, { mockHomeFail: 'Failed to fetch', mockFailTable: 'appraisal_views' }); await mouseDrag(p, CA, o[2], o[0]); await setLS(p, { mockHomeFail: null, mockFailTable: null });
    expect(!!(await p.$('#cmpPage')) && !/This page isn.t here/.test(await p.evaluate(() => document.body.innerText)), 'no signal: the Comparables screen stays, not "This page isn\'t here"');
    expect((await order(p, CA)).join() === o.join() && JSON.stringify((await db(p)).appraisal_media) === snap && !(await p.$('.ord-float')) && (await firstBadge(p, CA))[0], 'no signal: the photos are back in the order that is saved, nothing was written: ' + (await order(p, CA)).join());
    expect((await p.$$eval(grid(CA) + ' .ord-n', l => l.map(x => x.textContent).join())) === o.map((_, i) => i + 1).join() && await p.$eval(`${grid(CA)} [data-ord="${o[0]}"] [data-ord-mv="-1"]`, e => e.disabled), 'and the numbers and arrows are right for that order');
    expect((await note(p, CA)) === 'That move may not have saved. Check you have signal, then open this page again to see the photos as they are saved.|err', 'it says the move may not have saved: ' + await note(p, CA));
    await mouseDrag(p, CA, o[2], o[0]);
    expect((await order(p, CA))[0] === o[2] && (await dbOrder(p, CA))[0] === o[2] && (await note(p, CA)) === 'Saved. The first photo is the one in print.|ok', 'with signal again the same move saves (nothing is left stuck): ' + (await order(p, CA)).join());
  }

  // ── 9. the sealed copy lists the photos in the order of the tiles, first photo first ──
  { const shown = await order(p, CA);
    // the reorder, then Send through the database's own function: the sealed copy is what the vendor is shown
    const sealed = await p.evaluate(async () => { const c = window.supabase.createClient(); const r = await c.rpc('agent_appraisal_send', { p_id: 'AVB', p_recipients: ['rb-owner@example.com'], p_subject: 'Your appraisal', p_body: 'Hello. [the appraisal link]', p_extras: {} });
      if (r.error) return { err: r.error.message }; const d = JSON.parse(localStorage.getItem('mockdb')), s = (d.appraisal_snapshots || [])[0]; return { photos: s && s.content.photos, keys: s ? Object.keys(s.content) : [] }; });
    out.sealed = sealed; const pathOf = id => (out.paths ||= {})[id] || null; const d = await db(p); const paths = shown.map(id => d.appraisal_media.find(m => m.id === id).path);
    const got = sealed.photos && sealed.photos[CA] ? sealed.photos[CA].map(x => x.path) : null;
    expect(got && got.join() === paths.join(), 'the sealed copy lists the comparable\'s photos in exactly the order shown, first photo first: ' + JSON.stringify(sealed).slice(0, 300)); }
  await X.ctx.close();

  // ── 10. a sent appraisal: the tiles and the In print badge, nothing movable ──
  X = await mk(390, 'light'); p = X.p; await signIn(p, SEED(7)); await p.goto(comps('AVS')); await wait(p, 1500);
  { const o = await order(p, CS), snap = JSON.stringify((await db(p)).appraisal_media);
    expect(o.join() === 'MS01,MS02,MS03' && (await firstBadge(p, CS)).join() === 'true,false,false', 'a sent appraisal shows its photos in order with In print on the first: ' + o.join());
    expect(await p.$eval(grid(CS), e => e.classList.contains('ord-ro')) && !(await p.$(grid(CS) + ' button')) && !(await p.$('#cmpOrdHint-' + CS)), 'sent: no arrows, no x, no hint');
    const a = await centre(p, CS, 'MS03'), z = await centre(p, CS, 'MS01'); await p.mouse.move(a.x, a.y); await p.mouse.down(); await p.mouse.move(a.x + 5, a.y + 5); await p.mouse.move(z.x, z.y, { steps: 6 }); const f = await p.$('.ord-float'); await p.mouse.up(); await wait(p, 700);
    expect(!f && (await order(p, CS)).join() === 'MS01,MS02,MS03' && JSON.stringify((await db(p)).appraisal_media) === snap, 'sent: dragging does nothing and writes nothing');
    const r = await p.evaluate(async () => { const c = window.supabase.createClient(); const u = await c.from('appraisal_media').update({ position: 9 }).eq('id', 'MS01'); const d = await c.from('appraisal_media').delete().eq('id', 'MS01'); return [u.error ? u.error.message : 'allowed', d.error ? d.error.message : 'allowed']; });
    expect(/sent/i.test(r[0]) && /sent/i.test(r[1]) && JSON.stringify((await db(p)).appraisal_media) === snap, 'the database refuses any change to a sent appraisal\'s photos: ' + r.join('|')); }
  await X.ctx.close();

  // ── 11. twelve photos at 390 px: three across, tap sizes, then dark mode ──
  X = await mk(390, 'light'); p = X.p; await signIn(p, SEED(12)); await p.goto(comps()); await wait(p, 1500);
  { const r = await p.$eval(grid(CA), e => { const L = [...e.children], t0 = L[0].getBoundingClientRect(); const small = [...e.querySelectorAll('button:not([disabled]), .ord-x')].filter(b => b.offsetParent).map(b => { const q = b.getBoundingClientRect(); return Math.min(q.width, q.height); });
      return { n: L.length, across: L.filter(x => Math.round(x.getBoundingClientRect().top) === Math.round(t0.top)).length, minTap: Math.round(Math.min(...small)) }; }); out.layout = r;
    expect(r.n === 12 && r.across === 3, '390 px, 12 photos, three across: ' + JSON.stringify(r)); expect(r.minTap >= 34, 'every arrow and x is at least 34 px: ' + r.minTap); }
  expect(!(await side(p)), '390 px, 12 photos: no sideways scroll');
  await X.ctx.close();
  X = await mk(390, 'dark'); p = X.p; await signIn(p, SEED(12)); await p.goto(comps()); await wait(p, 1500);
  expect(!(await side(p)), 'dark, 390 px: no sideways scroll'); { const bg = await p.$eval(grid(CA) + ' .ord-tile', e => getComputedStyle(e).backgroundColor); out.darkTile = bg; expect(/rgb\(34, 33, 32\)/.test(bg), 'dark: the tile is dark: ' + bg); }
  await shotEl(p, CA, 'comp-order-390-dark.png'); await X.ctx.close();

  // ── 12. a desktop width ──
  X = await mk(1100, 'light'); p = X.p; await signIn(p, SEED(12)); await p.goto(comps()); await wait(p, 1500);
  await mouseDrag(p, CA, 'MA05', 'MA02'); expect((await order(p, CA)).slice(0, 3).join() === 'MA01,MA05,MA02' && (await dbOrder(p, CA)).slice(0, 3).join() === 'MA01,MA05,MA02', 'desktop: a mouse drag of photo 5 to place 2 is saved: ' + (await order(p, CA)).slice(0, 3).join());
  expect(!(await side(p)), 'desktop: no sideways scroll'); await X.ctx.close();

  // ── 13. guard: the source holds one drag engine ──
  { const src = path.join(__dirname, '..', 'src'), files = fs.readdirSync(src).filter(f => /\.(js|html)$/.test(f)), read = f => fs.readFileSync(path.join(src, f), 'utf8');
    const named = files.filter(f => /ord-float/.test(read(f))).sort().join();
    expect(named === 'drag-order-core.js,styles.html', 'only the engine and its look name ord-float: ' + named);
    expect(files.filter(f => /window\.DRAGORD\s*=/.test(read(f))).join() === 'drag-order-core.js', 'DRAGORD is defined in one file only');
    const app = read('app.js'); expect((app.match(/DRAGORD\.wireTiles\(/g) || []).length === 4 && !/class="abs-order|class="cmp-photos">\$\{ph\.map|data-med-cover/.test(app), 'the four picture places (082: the property file too) draw and wire through the shared helpers');
    // timeline-core.js may listen for pointermove (the Gantt's bar drag moves dates, not tiles) only while it holds no reorder at all
    const tl = files.includes('timeline-core.js') ? read('timeline-core.js') : '';
    expect(!/(\.before\(|\.after\(|insertBefore|ord-)/.test(tl), 'the Gantt\'s drag (timeline-core.js) holds no reorder');
    // box-ui.js moves and sizes the boxes on a document's page (123); it holds no reorder either
    expect(!/pointermove[^\n]*(ord-|\.before\(|\.after\(|insertBefore)/.test(app) && !files.filter(f => f !== 'drag-order-core.js' && f !== 'app.js' && f !== 'timeline-core.js' && f !== 'lock-core.js' && f !== 'fee-graph.js' && f !== 'box-ui.js').some(f => /pointermove/.test(read(f))) && !/ord-|\.before\(|\.after\(|insertBefore|clientY/.test(read('lock-core.js')) && !/ord-|\.before\(|\.after\(|insertBefore/.test(read('fee-graph.js')) && !/ord-|\.before\(|\.after\(|insertBefore/.test(read('box-ui.js')), 'no other file adds a pointer-move reorder'); }
  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: errs.concat(['crashed']) }, null, 1)); process.exit(1); });
