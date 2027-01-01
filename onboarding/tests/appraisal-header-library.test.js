// The header library (migration 041, Tim 30 November 2026, 10:20am: "i'd like them selectable for the header of my appraisals. default
// to the signal hill aerial one."), against the mock database, with invented data and invented clip bytes only (never a library file).
// Loading several clips at once (licence notes read when present, otherwise the file name), saying plainly what each became; the
// first clip the default, one default at a time; archive versus delete; the picker on the set-up and Sections screens; an appraisal
// with no header drawing the default; Send copying the clip byte for byte into the appraisal's own folder and sealing it, so a later
// change to the library never changes the sent copy, which draws exactly as the live page did, for Tim and the vendor; vendors and
// anon refused. Phone 390 px and dark. Screenshots: tests/out/header_library_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), crypto = require('crypto');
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
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const LM = (() => { const y = +today.slice(0, 4), m = +today.slice(5, 7); return m === 1 ? (y - 1) + '-12' : y + '-' + String(m - 1).padStart(2, '0'); })();
// the past year (Tim, 29 November 2026): 12 calendar months back from today in New Zealand (clamped to the month's end), to today
const FROM = (() => { const y = +today.slice(0, 4) - 1, m = +today.slice(5, 7), d = +today.slice(8, 10), last = new Date(Date.UTC(y, m, 0)).getUTCDate(); return y + '-' + String(m).padStart(2, '0') + '-' + String(Math.min(d, last)).padStart(2, '0'); })();
const before = iso => new Date(Date.parse(iso + 'T12:00:00Z') - 864e5).toISOString().slice(0, 10);
const sale1 = (i, suburb, on, price, address) => ({ id: 'MS' + i, suburb, sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 100 + i, land_m2: 500 + i, property_type: 'house', days_to_sell: 10 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
// Rbvale joined with Rbhill and Rbridge as one suburb (invented names); Othervale is in no group
const JOINED = [sale1(10, 'Rbhill', day(0), 501000, 'RB 1 Hill Road, Rbhill'), sale1(11, 'Rbhill', day(2), 502000, 'RB 2 Hill Road, Rbhill'), sale1(12, '\u00a0rbhill\t ', day(40), 503000, 'RB 3 Hill Road, Rbhill'),
  Object.assign(sale1(13, 'Rbhill', day(100), 504000, 'RB 4 Hill Road, Rbhill'), { property_type: '' }), sale1(14, 'Rbridge', day(150), 505000, 'RB 5 Ridge Road, Rbridge'), sale1(15, 'Rbridge', day(200), 506000, 'RB 6 Ridge Road, Rbridge'),
  sale1(16, 'Rbhill', day(250), 507000, 'RB 7 Hill Road, Rbhill'), sale1(17, 'Rbvale', day(300), 508000, 'RB 8 Vale Road, Rbvale'),
  sale1(18, 'Rbvale', FROM, 509000, 'RB-EDGE-IN, Rbvale'), sale1(19, 'Rbvale', before(FROM), 510000, 'RB-EDGE-OUT, Rbvale'), sale1(20, 'Rbhill', day(-1), 511000, 'RB-FUTURE, Rbhill'),
  sale1(21, 'Othervale', day(5), 512000, 'RB-NOT-JOINED, Othervale'),
  // homes only (040, Tim 30 November 2026): a lifestyle block and a section are never counted; a sale Tim left out is not either;
  // a blank type (RB 4 Hill Road above) counts as a home
  Object.assign(sale1(22, 'Rbvale', day(6), 1250000, 'RB-LIFESTYLE, Rbvale'), { property_type: 'Lifestyle' }), Object.assign(sale1(23, 'Rbhill', day(8), 210000, 'RB-SECTION, Rbhill'), { property_type: 'Residential section' }),
  Object.assign(sale1(24, 'Rbvale', day(9), 93000, 'RB-LEFT-OUT, Rbvale'), { left_out: true, left_out_by: 'agent-test@example.com', left_out_at: now })];
const AV = '11111111-aaaa-4aaa-8aaa-0000000000a1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000a1', C1 = '33333333-cccc-4ccc-8ccc-0000000000a1', C2 = '33333333-cccc-4ccc-8ccc-0000000000a2';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
const svg = c => `<svg xmlns="http://www.w3.org/2000/svg" width="900" height="600"><rect width="100%" height="100%" fill="${c}"/></svg>`;
const BLOBS = { [`appraisals/${AV}/comps/${C1}/p0.svg`]: svg('#b85c46'), [`appraisals/${AV}/comps/${C2}/p0.svg`]: svg('#6b8fa8') };
const fv = (id, key, value, source) => ({ id, property_id: P1, key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const pr = (key, vid) => ({ property_id: P1, key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: false });
const comp = (id, i, address, price, o) => Object.assign({ id, appraisal_id: AV, position: i + 1, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + i), listed_on: null,
  method: 'Private treaty', days_to_sell: 20, bedrooms: 3 + i, bathrooms: 1 + i, floor_m2: 120 + i * 30, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  private_note: 'TIM-ONLY ' + id, ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const sale = (i, suburb, month, dd, price, address, bed) => ({ id: 'MS' + i, suburb, sold_on: month + '-' + String(dd).padStart(2, '0'), price, address, bedrooms: bed, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i * 10, property_type: 'house', days_to_sell: 20 + i, source: 'reinz', source_ref: 'RB-' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false,
  pvideo: { provider: 'vimeo', id: '123456789', hash: 'abc123def0' },
  // single line breaks (parasNl, lw3-look 4920694) in the draft ad and the buyers text (the ad ends with a call to action: no {{reach}} in a home advertisement)
  home: { on: true, ad: { ticked: true, title: 'RB ad title', body: 'RB-AD line one\nRB-AD line two. Contact Tim, today.\n\nRB-AD second para' } },
  buyers: { ticked: true, text: 'RB-BUY first line\nRB-BUY second line\n\nRB-BUY next para', tags: ['RB-TAG one'] } };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Seal Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000a1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council'), fv('F4', 'capital_value', '610000', 'council')],
  property_profile: [pr('pBath', 'F1'), pr('pLand', 'F2'), pr('capital_value', 'F4')],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Seal Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: 'RB-PRIVATE', fields: {}, sections: [] }],
  appraisal_comps: [comp(C1, 0, 'RB 12 Seal Road, Rbvale', 560000, { compare_text: 'RB-TICKED: a little smaller than yours. RB-CMP-REACH, {{reach}}.', compare_ticked: true, ad_text: 'RB-AD-COMP: a sunny home.\nRB-AD-COMP-REACH, {{reach}}.' }), comp(C2, 1, 'RB 30 Seal Road, Rbvale', 590000, { compare_text: 'RB-UNTICKED draft', compare_ticked: false })],
  appraisal_media: [{ id: 'M1', appraisal_id: AV, comp_id: C1, path: `appraisals/${AV}/comps/${C1}/p0.svg`, cover: true, position: 0, source: 'upload', created_at: now }, { id: 'M2', appraisal_id: AV, comp_id: C2, path: `appraisals/${AV}/comps/${C2}/p0.svg`, cover: true, position: 0, source: 'upload', created_at: now }],
  storage_objects: { [`appraisals/${AV}/comps/${C1}/p0.svg`]: { size: 900, mime: 'image/svg+xml', bucket: 'appraisal-media' }, [`appraisals/${AV}/comps/${C2}/p0.svg`]: { size: 900, mime: 'image/svg+xml', bucket: 'appraisal-media' },
    'profile/rb-me.png': { size: 70, mime: 'image/png', bucket: 'site-public' }, 'about/rb-tim.png': { size: 70, mime: 'image/png', bucket: 'site-public' } },
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: 'profile/rb-me.png',
    about: { tim: { heading: 'About RB Tim', body: 'RB about words.\n\nA second paragraph.', image_path: 'about/rb-tim.png' }, agency: { heading: '', body: 'RB agency words.', image_path: null } },
    channels: [{ key: 'call', on: false }, { key: 'text', on: true }, { key: 'email', on: true }, { key: 'form', on: true }, { key: 'whatsapp', on: false, value: '+64 27 000 2222' }, { key: 'telegram', on: true, value: 'rbtester' }], updated_at: now }],
  suburb_groups: [{ id: 'G1', name: 'RB one area', kind: 'never_mix', mode: 'one_suburb', suburbs: ['Rbridge\t', 'Rbvale', '\u00a0Rbhill'], note: '', created_at: now, updated_at: now }],
  market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  market_sales: JOINED.concat([sale(1, 'Rbvale', LM, 3, 548000, 'RB 2 Seal Road, Rbvale', 3), sale(2, 'Rbvale', LM, 9, 560000, 'RB 12 Seal Road, Rbvale', 3), sale(3, 'Rbvale', LM, 21, 612000, 'RB 9 Other Street, Rbvale', 4), sale(4, 'Othervale', LM, 5, 999000, 'RB-OTHER-SUBURB', 5)]) });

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
    await ctx.route(/youtube|vimeo|ytimg/, r => r.fulfill({ contentType: 'text/html', body: '<!doctype html><title>stand-in player</title>' }));
    await ctx.addInitScript(([bl, png]) => { window.__repoBlobs = window.__repoBlobs || {}; Object.entries(bl).forEach(([k, v]) => { window.__repoBlobs[k] = new Blob([v], { type: 'image/svg+xml' }); });
      const u = Uint8Array.from(atob(png), c => c.charCodeAt(0)); ['profile/rb-me.png', 'about/rb-tim.png'].forEach(k => { window.__repoBlobs[k] = new Blob([u], { type: 'image/png' }); }); }, [BLOBS, PNG]);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `header_library_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // the appraisal as drawn, every image or file link replaced by its place (links are made fresh each time), ids left as they are
  // (the vendor's own "Build your own plan" link, added to their page after drawing, is left out of the comparison)
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const sha = t => crypto.createHash('sha256').update(t, 'utf8').digest('hex');


  const MP4 = (n, k) => { const b = Buffer.alloc(n, k); b.write('\0\0\0\x18ftypmp42', 0, 'latin1'); return b; };
  const C_A = MP4(3000, 1), C_B = MP4(4200, 2), C_C = MP4(5100, 3);
  const notes = p => p.evaluate(() => Array.from(document.querySelectorAll('#hlResults li')).map(li => li.querySelector('strong').textContent + ': ' + li.querySelector('.small').textContent));
  const clips = async p => ((await db(p)).header_clips || []).slice().sort((a, b) => a.sort_order - b.sort_order);

  // ── Tim loads clips: several at once, one licence note, one refused, then a duplicate ──
  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/headers'); await wait(p, 900);
  expect(/No clips yet\. The first one you load becomes your default header\./.test(await p.textContent('#hlPage')), 'an empty library says what to do');
  await p.setInputFiles('#hlFiles', [
    { name: '100001-rb-library-rb-hill-aerial-preview.mp4', mimeType: 'video/mp4', buffer: C_A },
    { name: '100002-rb-library-rb-harbour-dusk-preview.mp4', mimeType: 'video/mp4', buffer: C_B },
    { name: '100002-licence.txt', mimeType: 'text/plain', buffer: Buffer.from('Royalty free\nAsset ID: 100002\nTitle: RB Harbour at dusk\nPlease Credit: DunedinNZ\n') },
    { name: 'rb-clip.mov', mimeType: 'video/quicktime', buffer: C_C }]);
  await wait(p, 2500);
  out.load1 = await notes(p);
  let L = await clips(p);
  expect(out.load1.join('|') === 'rb-clip.mov: Not loaded: only MP4 clips go in the header library.|100001-rb-library-rb-hill-aerial-preview.mp4: Added as "Rb library rb hill aerial" (library asset 100001). No still frame could be taken on this device, so paper copies show no header with it.|100002-rb-library-rb-harbour-dusk-preview.mp4: Added as "RB Harbour at dusk" (library asset 100002), with its licence note. No still frame could be taken on this device, so paper copies show no header with it.'
    || (out.load1.length === 3 && out.load1.some(x => /^rb-clip\.mov: Not loaded/.test(x)) && out.load1.some(x => /Added as "RB Harbour at dusk" \(library asset 100002\), with its licence note/.test(x)) && out.load1.some(x => /Added as "Rb library rb hill aerial" \(library asset 100001\)/.test(x))),
    'each file says plainly what it became: ' + JSON.stringify(out.load1));
  const dbNow = await db(p);
  expect(L.length === 2 && L.filter(c => c.is_default).length === 1 && L.find(c => c.asset_ref === '100001').is_default && L.every(c => c.credit === 'DunedinNZ' && /^clips\//.test(c.path) && c.bucket === 'header-library')
    && dbNow.storage_objects[L.find(c => c.asset_ref === '100001').path].size === C_A.length && dbNow.storage_objects[L.find(c => c.asset_ref === '100002').path].size === C_B.length,
    'two clips filed in the private bucket, byte for byte, the first one loaded the default, credited DunedinNZ: ' + JSON.stringify(L.map(c => [c.title, c.asset_ref, c.is_default])));
  await p.setInputFiles('#hlFiles', [{ name: '100001-rb-library-rb-hill-aerial-preview.mp4', mimeType: 'video/mp4', buffer: C_A }]); await wait(p, 1200);
  out.dup = await notes(p);
  expect(out.dup.join('|') === '100001-rb-library-rb-hill-aerial-preview.mp4: Already in your library, so it was skipped.' && (await clips(p)).length === 2, 'the same clip again is skipped, and says so');
  expect(!(await side(p)), 'library screen: no sideways scroll at 390'); await shot(p, '390_light');
  const A = L.find(c => c.asset_ref === '100001'), B = L.find(c => c.asset_ref === '100002');
  // titles, a third clip to delete, the default moved and back, archive versus delete
  await p.fill('#hlTitle-' + A.id, 'RB Hill aerial'); await p.click('#hlSave-' + A.id); await wait(p, 600);
  expect((await clips(p)).find(c => c.id === A.id).title === 'RB Hill aerial', 'a title changed');
  await p.setInputFiles('#hlFiles', [{ name: '100003-rb-library-rb-spare-preview.mp4', mimeType: 'video/mp4', buffer: C_C }]); await wait(p, 1500);
  const Cc = (await clips(p)).find(c => c.asset_ref === '100003');
  expect(Cc && !Cc.is_default, 'a later clip is never the default until Tim says');
  await p.click('#hlDef-' + B.id); await wait(p, 700);
  L = await clips(p); expect(L.filter(c => c.is_default).map(c => c.id).join() === B.id, 'Make default: one default at a time');
  expect(!(await p.$('#hlArch-' + B.id)) && !(await p.$('#hlDel-' + B.id)), 'the default has no Archive or Delete button');
  out.archDef = await p.evaluate(async id => { const r = await window.supabase.createClient().rpc('agent_header_clip_archive', { p_id: id, p_archived: true }); return r.error && r.error.message; }, B.id);
  expect(out.archDef === 'This is your default header. Choose another default first', 'archiving the default is refused: ' + out.archDef);
  await p.click('#hlDef-' + A.id); await wait(p, 700);
  await p.click('#hlArch-' + Cc.id); await wait(p, 700);
  L = await clips(p); expect(!!L.find(c => c.id === Cc.id).archived_at && /Archived/.test(await p.textContent('#hlGone')), 'archived: kept, listed apart');
  out.archDefault = await p.evaluate(async id => { const r = await window.supabase.createClient().rpc('agent_header_clip_default', { p_id: id }); return r.error && r.error.message; }, Cc.id);
  expect(/archived clip can't be the default/.test(out.archDefault || ''), 'an archived clip can\'t be the default');
  await p.click('#hlArch-' + Cc.id); await wait(p, 700);
  expect(!(await clips(p)).find(c => c.id === Cc.id).archived_at, 'brought back');
  await p.click('#hlDel-' + Cc.id); await wait(p, 900);
  let d = await db(p);
  expect(!d.header_clips.some(c => c.id === Cc.id) && !d.storage_objects[Cc.path], 'an unused clip deleted, its file removed from storage');

  // ── the default on an appraisal with no header (Cam's case): drawn, not saved ──
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  d = await db(p); expect(!d.appraisal_views[0].sections.some(s => s.type === 'header') && !(d.appraisal_views[0].setup.headerOpt || {}).clip, 'the appraisal has no header saved');
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  let live = await drawn(p);
  out.liveHero = (/<figure class="apv-hero[\s\S]*?<\/figure>/.exec(live) || [''])[0].slice(0, 500);
  expect(/class="apv-hero[ "]/.test(live) && /Video: DunedinNZ/.test(live) && /data-speed="1"/.test(live) && /<video[^>]*\bmuted\b[^>]*\bloop\b/.test(live), 'no header of its own: the library default drawn, a muted loop at its own speed (044), credited DunedinNZ');
  d = await db(p); expect(!d.appraisal_views[0].sections.some(s => s.type === 'header'), 'drawing the default saves nothing');
  out.delUsedDraft = null;

  // ── the picker on the set-up screen: thumbnails, the default chosen; choose another and save ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1200);
  out.setupPick = await p.evaluate(() => Array.from(document.querySelectorAll('#apsClipWrap .hl-thumb')).map(l => l.querySelector('.hl-t').textContent + (l.querySelector('input').checked ? '*' : '') + (l.querySelector('.hl-def') ? '(default)' : '')));
  expect(out.setupPick.join('|') === 'RB Hill aerial*(default)|RB Harbour at dusk', 'set-up: the library as thumbnails, the default chosen: ' + JSON.stringify(out.setupPick));
  expect(!(await side(p)), 'set-up with the picker: no sideways scroll at 390');
  await p.click('#apsClipWrap label:has(input[value="' + B.id + '"])'); await wait(p, 200);
  await p.click('#apsSave'); await wait(p, 1200);
  d = await db(p); const v0 = d.appraisal_views[0], hs = v0.sections.find(s => s.type === 'header');
  expect(v0.setup.headerOpt.clip === B.id && hs && hs.src === 'clip' && hs.clip === B.id && hs.credit === 'DunedinNZ', 'saving the set-up keeps the clip chosen, written as the header: ' + JSON.stringify(hs));
  // a clip an appraisal uses can't be deleted
  out.delUsed = await p.evaluate(async id => { const r = await window.supabase.createClient().from('header_clips').delete().eq('id', id); return r.error && r.error.message; }, B.id);
  expect(out.delUsed === 'This clip is used on an appraisal, so it can be archived but never deleted', 'a clip used on an appraisal: delete refused: ' + out.delUsed);
  // and back to the default on the Sections screen
  await p.goto(PB + 'appraisals/' + AV + '/sections'); await wait(p, 1200);
  await p.click('#absHeader label:has(input[value="' + A.id + '"])'); await wait(p, 300);
  await p.click('#absSave'); await wait(p, 900);
  d = await db(p); expect(d.appraisal_views[0].setup.headerOpt.clip === A.id, 'Sections: another clip picked and saved');

  // ── Send: the clip copied byte for byte into the appraisal's own folder, and sealed ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); live = await drawn(p);
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 3000);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0], cp = `appraisals/${AV}/header/library-${A.id}.mp4`;
  out.sealedAsset = S && S.content.assets && S.content.assets[A.id];
  expect(S && out.sealedAsset && out.sealedAsset.bucket === 'appraisal-video' && out.sealedAsset.path === cp && d.storage_objects[cp] && d.storage_objects[cp].size === C_A.length && S.files.some(f => f.path === cp) && S.paths.some(x => x.path === cp),
    'sealed: the clip copied byte for byte into the appraisal\'s own folder, listed and sealed: ' + JSON.stringify(out.sealedAsset));
  expect(S && !JSON.stringify(S.content).includes('header-library') && !(S.left_out || []).some(x => x.what === 'header'), 'the sealed copy never points into the library');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  const copy = await drawn(p); out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same, 'the sealed copy draws exactly as the live page did at Send');
  // later: the library changes; the sent copy doesn't, and its clip can't be deleted
  await p.evaluate(async id => { await window.supabase.createClient().rpc('agent_header_clip_default', { p_id: id }); }, B.id);
  out.delSent = await p.evaluate(async id => { const r = await window.supabase.createClient().from('header_clips').delete().eq('id', id); return r.error && r.error.message; }, A.id);
  expect(/archived but never deleted/.test(out.delSent || ''), 'a clip in a sent copy: delete refused');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  expect(await drawn(p) === copy, 'after the library changes, the sent copy draws exactly as before');
  // the vendor's page: the same, through their own links
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000);
  const vend = await drawn(Y.p); out.vendorSame = vend === live;
  expect(out.vendorSame && /Video: DunedinNZ/.test(vend), 'the vendor\'s page draws the same header, credited DunedinNZ');
  // the vendor and anon: no library
  out.vendor = await Y.p.evaluate(async () => { const c = window.supabase.createClient(); const t = await c.from('header_clips').select('*'); const r = await c.rpc('agent_header_clip_default', { p_id: '0c0c0c0c-1111-4222-8333-000000000001' });
    const u = await c.storage.from('header-library').upload('clips/rb-x.mp4', new Blob(['x'], { type: 'video/mp4' }), { contentType: 'video/mp4' }); const s = await c.storage.from('header-library').createSignedUrl('clips/rb-x.mp4', 60);
    return { rows: (t.data || []).length, rpc: r.error && r.error.message, up: !!u.error, link: !!s.error }; });
  expect(out.vendor.rows === 0 && out.vendor.rpc === 'Agent only' && out.vendor.up && out.vendor.link, 'a vendor reads no clips, can\'t set the default, upload or open a library link: ' + JSON.stringify(out.vendor));
  await Y.ctx.close(); await X.ctx.close();

  // ── dark, phone: the library screen and the Sections picker ──
  X = await mk(390, 'dark'); p = X.p; await signIn(p, TIM, d);
  await p.goto(PB + 'appraisals/headers'); await wait(p, 900);
  expect(!(await side(p)) && (await p.$$('#hlList .hl-item')).length === 2, 'dark, phone: the library, no sideways scroll'); await shot(p, '390_dark');
  await X.ctx.close();
  // ── a clip row that fails to save leaves nothing behind in storage: the clip and its still both removed ──
  X = await mk(390); p = X.p; await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/headers'); await wait(p, 900);
  await p.evaluate(() => { window.__hlStillForTest = () => Promise.resolve({ blob: new Blob([new Uint8Array(400)], { type: 'image/jpeg' }) }); localStorage.setItem('mockRpcError', 'null');
    const d = JSON.parse(localStorage.getItem('mockdb')); d.storage_objects['clips/rb-other.mp4'] = { size: 10, mime: 'video/mp4', bucket: 'header-library' };
    d.header_clips = [{ id: '0c0c0c0c-1111-4222-8333-0000000000ff', title: 'RB other', path: 'clips/rb-other.mp4', bucket: 'header-library', mime_type: 'video/mp4', size_bytes: 10, is_default: true, archived_at: null, sort_order: 1 }]; localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/headers'); await wait(p, 900);
  await p.evaluate(() => { window.__hlStillForTest = () => Promise.resolve({ blob: new Blob([new Uint8Array(400)], { type: 'image/jpeg' }) }); });
  // the table refuses the clip after both its files are up (mockHlInsertFail)
  await p.evaluate(() => localStorage.setItem('mockHlInsertFail', 'new row violates row-level security policy for table "header_clips"'));
  await p.setInputFiles('#hlFiles', [{ name: '100009-rb-refused-preview.mp4', mimeType: 'video/mp4', buffer: C_A }]); await wait(p, 1500);
  await p.evaluate(() => localStorage.removeItem('mockHlInsertFail'));
  out.failLoad = await notes(p); d = await db(p);
  out.failLeft = Object.keys(d.storage_objects).filter(k => /^(clips|stills)\//.test(k) && k !== 'clips/rb-other.mp4');
  expect(/Not loaded/.test(out.failLoad.join('|')) && out.failLeft.length === 0 && d.header_clips.length === 1, 'a clip that can\'t be filed: said plainly, and neither the clip nor its still is left in storage: ' + JSON.stringify([out.failLoad, out.failLeft]));
  // with the still stand-in, a clip that files keeps its still
  await p.setInputFiles('#hlFiles', [{ name: '100010-rb-short-preview.mp4', mimeType: 'video/mp4', buffer: C_B }]); await wait(p, 1500);
  d = await db(p); const withStill = d.header_clips.find(c => c.asset_ref === '100010');
  expect(withStill && withStill.still_path && d.storage_objects[withStill.still_path] && d.storage_objects[withStill.still_path].bucket === 'header-library' && /Added as "Rb short" \(library asset 100010\)\.$/.test((await notes(p)).join('|')), 'a clip that files keeps its still frame beside it: ' + JSON.stringify(withStill && withStill.still_path));
  // ── a clip that couldn't be copied at Send: left out, and named plainly as the header video ──
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); delete d.storage_objects['clips/rb-other.mp4']; localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);   // the page loads the edited records
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 3000);
  out.leftText = await p.evaluate(() => document.body.innerText.split('\n').find(l => /Left out of their copy/.test(l)) || '');
  d = await db(p); const S2 = (d.appraisal_snapshots || [])[0]; out.S2 = S2 ? S2.left_out : (await p.textContent('#apSendPage')).slice(0, 400);
  expect(S2 && (S2.left_out || []).some(x => x.what === 'header') && /Left out of their copy: the header video \(The header clip from your library couldn't be copied into the appraisal\.\)/.test(out.leftText),
    'a clip not copied: left out, and named as the header video: ' + out.leftText);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  out.leftText2 = await p.evaluate(() => (document.body.innerText.split('\n').find(l => /Left out of their copy/.test(l)) || ''));
  expect(/the header video/.test(out.leftText2) && !/advertisement wording/.test(out.leftText2), 'and on the appraisal\'s sent list: ' + out.leftText2);
  await X.ctx.close();

  // anon: nothing
  X = await mk(390); p = X.p; await p.goto(PB); await p.evaluate(() => { localStorage.removeItem('mocksession'); });
  out.anon = await p.evaluate(async () => { const c = window.supabase.createClient(); const t = await c.from('header_clips').select('*'); const r = await c.rpc('agent_header_clip_archive', { p_id: '0c0c0c0c-1111-4222-8333-000000000001', p_archived: true }); return { rows: (t.data || []).length, rpc: !!r.error }; });
  expect(out.anon.rows === 0 && out.anon.rpc, 'anon: no clips, no switch: ' + JSON.stringify(out.anon));
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
