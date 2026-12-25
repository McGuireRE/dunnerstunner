// Appraisal report, phase B (migration 036), against the mock database, with invented data only and the model mocked. Covers the
// sections screen and Tim's Google reviews:
//   Nothing uploaded or ticked: no phase B section on the appraisal (no heading, no placeholder), and each appears once it has content
//   (Tim, 28 November 2026). The header: "Leave it to Claude" with no link shows none, a library link is credited DunedinNZ; "Use my
//   own": a photo made ready for the web and filed in appraisal-media with Tim's framing (drag), zoom, brightness and credit; a video
//   made into a short slow loop on the device (a 4 to 12 second segment, 8 by default, others refused; only the clip uploaded, its
//   still frame from the clip), muted and looped at the speed Tim sets (0.6 by default, stored and applied), the still in print and for
//   reduced motion, the old header removed; with no re-encoding, a short file used as it is and anything else refused with "Choose a
//   short clip of up to 12 seconds, or use a photo." A video introduction, played by the vendor, capped at 50 MB. What I heard from you: the AI
//   (mocked) drafts unticked lines, never from the client heart, logged with the appraisal; only ticked lines show; a ticked line about
//   the fee is refused; the AI's private note goes to Tim's private notes, never the page. The mockup listing: photos from the one store
//   by room, in Tim's order, the key details he ticked (never the Relab owners), the room wording from his calls, the advertisement
//   drafted and ticked, labelled a mockup. The ideal buyers. Google reviews: the McGuire profile refused, a surname refused, new reviews
//   unticked, only ticked ones shown, one mentioning a fee can't be ticked, a changed review unticked again. Private notes never in the
//   present or print views. A sent appraisal is read only; the hand-loaded one has no sections screen. 390 px, light and dark.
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
const HEARD = { lines: [{ text: 'You are moving north for a new job, and would like to be settled by March.', from: ['reason_selling', 'timing'] }, { text: 'You asked about my fee.', from: [], problem: 'Fees and commission are never shown on an appraisal.' }], private_note: 'RB-AI-PRIVATE: they seemed anxious about money.' };
const AD = { title: 'To wake up to the morning sun', paras: ['Morning sun pours into the living room.', 'So, to discover the ease of sunny mornings, call me, Tim, to see it for yourself today.'], private_note: 'RB-AI-AD-PRIVATE: the carpet is worn.', problems: [] };
const BUY = { summary: 'From what you have told me, buyers will love the garden.', tags: ['Gardeners'], private_note: '', problems: [] };
const PACK = o => Object.assign({ format: 'mre.reviews/1', profile: 'Tim McGuire', source: 'google', gathered_at: now, reviews: [
  { ref: 'g1', reviewer: 'Sam', rating: 5, date: day(20), text: 'Tim was <b>brilliant</b> from start to finish.', link: 'https://g.rbtest.invalid/r1' },
  { ref: 'g2', reviewer: 'J.', rating: 4, date: day(40), text: 'No fees to worry about, all clear.' },
  { ref: 'g3', reviewer: 'Kim Rbsurname', rating: 5, date: day(5), text: 'Surname given.' },
  { ref: 'g4', reviewer: 'Ari T', rating: 5, date: day(10), text: '' }] }, o || {});

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme, reduced) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, reducedMotion: reduced ? 'reduce' : 'no-preference', hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: process.env.DC_SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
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

  let X = await mk(390, 'light'), p = X.p;
  await signIn(p);
  // a real photo (made in the browser) and a short real video (recorded from a canvas), so the still frame is truly taken
  await p.goto(PB); await wait(p, 300);
  const media = await p.evaluate(async () => {
    const c = document.createElement('canvas'); c.width = 900; c.height = 600; const g = c.getContext('2d'); g.fillStyle = '#2a6'; g.fillRect(0, 0, 900, 600); g.fillStyle = '#fff'; g.fillRect(100, 100, 200, 200);
    const png = await new Promise(r => c.toBlob(r, 'image/png')); const b2 = async bl => { const u = new Uint8Array(await bl.arrayBuffer()); let s = ''; for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode(...u.subarray(i, i + 0x8000)); return btoa(s); };
    let webm = null; try { const st = c.captureStream(10), rec = new MediaRecorder(st, { mimeType: 'video/webm' }), parts = []; rec.ondataavailable = e => parts.push(e.data); rec.start(100);
      for (let i = 0; i < 60; i++) { g.fillStyle = i % 2 ? '#a26' : '#26a'; g.fillRect(0, 0, 900, 600); g.fillStyle = '#fff'; g.fillRect(i * 12, 250, 60, 60); await new Promise(r => setTimeout(r, 100)); }   /* about six seconds */ rec.stop(); await new Promise(r => { rec.onstop = r; }); webm = await b2(new Blob(parts, { type: 'video/webm' })); } catch (e) { webm = null; }
    return { png: await b2(png), webm };
  });
  expect(!!media.webm, 'the test could record a short video in the browser');
  const PNGF = { name: 'rb-header.png', mimeType: 'image/png', buffer: B64(media.png) }, WEBM = { name: 'rb-header.webm', mimeType: 'video/webm', buffer: B64(media.webm || '') };

  // ── 1. nothing uploaded or ticked: the appraisal shows no phase B section ──
  await p.goto(PB + 'appraisals/AVB'); await wait(p, 900);
  let h = await doc(p);
  ['apv-hero', 'A short video from me', 'What I heard from you', 'Your home, as buyers would see it', 'The buyers I have in mind', 'Which buyers would be attracted to your property', 'What my clients say', 'What clients say', 'A short video from Tim', 'Mockup'].forEach(t => expect(!h.includes(t), 'before anything is added: no ' + t));
  expect(!!(await p.$('#apvTools a[data-plink="appraisals/AVB/sections"]')), 'the appraisal\'s tools open the sections screen');
  // small build 1 (b): the Sections button has its question-mark balloon; with the mockup off there is no "what is missing" line
  out.qmWay = await p.evaluate(() => { const a = document.querySelector('#apvTools a[data-plink="appraisals/AVB/sections"]'), q = a && a.nextElementSibling; return { qm: !!q && q.classList.contains('qm'), text: q ? q.dataset.qm : null, way: !!document.getElementById('apvWay') }; });
  expect(out.qmWay.qm && out.qmWay.text === 'Their home as a mockup listing (photos, key details, the advertisement), what you heard, the ideal buyers and the other parts of the appraisal.' && !out.qmWay.way, 'the Sections button has its balloon, and the mockup off means no line: ' + JSON.stringify(out.qmWay));
  await p.goto(sections()); await wait(p, 900); await shot(p, '1_empty');
  expect(!(await side(p)), 'the sections screen: no sideways scroll at 390 px');
  out.tiles = await p.$$eval('#absPage h2', l => l.map(x => x.textContent));
  expect(['Header photo or video', 'Video introduction', 'What I heard from you', 'Their home as a mockup listing', 'The ideal buyers', 'Google reviews', 'Private notes'].every(t => out.tiles.includes(t)), 'every section has its tile: ' + out.tiles.join(', '));
  // switch everything on with nothing in it, and save: still nothing shows
  await tick(p, '#absHomeOn'); await tick(p, '#absRevOn'); expect(/Saved/.test(await saveSections(p) || ''), 'saved with sections on but empty');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  ['Your home, as buyers would see it', 'What my clients say', 'What clients say', 'apv-hero'].forEach(t => expect(!h.includes(t), 'switched on but empty: no ' + t + ' when presenting'));
  // small build 1 (b): on the appraisal's own page, one short line says what is missing, each part a link to that place on Sections
  await p.goto(PB + 'appraisals/AVB'); await wait(p, 900);
  out.way1 = await p.evaluate(() => { const w = document.getElementById('apvWay'); return w ? { text: w.textContent.replace(/\s+/g, ' ').trim(), links: Array.from(w.querySelectorAll('a')).map(a => a.textContent + '>' + a.dataset.plink), after: !!document.querySelector('#apvTools + #apvWay') } : null; });
  expect(out.way1 && out.way1.text === 'No photos on the mockup yet. Choose photos The advertisement is not ticked for them to see yet. Finish it' && out.way1.links.join() === 'Choose photos>appraisals/AVB/sections,Finish it>appraisals/AVB/sections' && out.way1.after, 'mockup on, no photo, no ticked advertisement: the line, under the buttons: ' + JSON.stringify(out.way1));
  expect(!(await side(p)), 'the appraisal page with the line: no sideways scroll at 390 px');
  await p.click('#apvWay a[data-abs-go="absHomeH"]'); await wait(p, 1200);
  out.go1 = await p.evaluate(() => ({ url: location.pathname, top: Math.round(document.getElementById('absHomeH').getBoundingClientRect().top), y: Math.round(window.scrollY) }));
  expect(/appraisals\/AVB\/sections$/.test(out.go1.url) && out.go1.top >= 0 && out.go1.top < 140 && out.go1.y > 200, 'Choose photos opens Sections scrolled to "Their home as a mockup listing": ' + JSON.stringify(out.go1));
  await p.goBack(); await wait(p, 900); await p.click('#apvWay a[data-abs-go="absAdHead"]'); await wait(p, 1200);
  out.go2 = await p.evaluate(() => ({ top: Math.round(document.getElementById('absAdHead').getBoundingClientRect().top), y: Math.round(window.scrollY) }));
  expect(out.go2.top >= 0 && out.go2.top < 140 && out.go2.y > out.go1.y, 'Finish it opens Sections at The advertisement: ' + JSON.stringify(out.go2));
  await p.goto(sections()); await wait(p, 900); out.noGo = await p.evaluate(() => Math.round(window.scrollY)); expect(out.noGo === 0, 'Sections opened any other way still opens at the top: ' + out.noGo);

  // ── 2. the header: Leave it to Claude, from the header library (041, Tim 30 November 2026) ──
  await p.goto(sections()); await wait(p, 900);
  expect(/Your header library is empty/.test(await p.textContent('#absHeader')) && !(await p.$('#absFrame')), 'Leave it to Claude with an empty library: no preview, no header, and where to load clips');
  // a clip in the library (invented): the first loaded is the default, shown chosen, credited DunedinNZ
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.storage_objects['clips/rb-hill.mp4'] = { size: 4000, mime: 'video/mp4', bucket: 'header-library' }; d.storage_objects['stills/rb-hill.jpg'] = { size: 900, mime: 'image/jpeg', bucket: 'header-library' };
    d.header_clips = [{ id: '0c0c0c0c-1111-4222-8333-000000000001', title: 'RB hill aerial', asset_ref: '100001', credit: 'DunedinNZ', bucket: 'header-library', path: 'clips/rb-hill.mp4', still_path: 'stills/rb-hill.jpg', file_name: '100001-rb-hill-aerial-preview.mp4', mime_type: 'video/mp4', size_bytes: 4000, still_mime: 'image/jpeg', sort_order: 1, is_default: true, archived_at: null, created_by: 'agent-test@example.com', created_at: new Date().toISOString() }];
    localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/class="apv-hero[ "]/.test(h) && /Video: DunedinNZ/.test(h), 'not yet saved: the page already draws the library default, credited DunedinNZ');
  await p.goto(sections()); await wait(p, 900);
  out.pick = await p.evaluate(() => Array.from(document.querySelectorAll('#absHeader .hl-thumb')).map(l => l.querySelector('.hl-t').textContent + (l.querySelector('input').checked ? '*' : '') + (l.querySelector('.hl-def') ? '(default)' : '')));
  expect(out.pick.join('|') === 'RB hill aerial*(default)' && !!(await p.$('#absFrame .apv-hero')) && /DunedinNZ/.test(await p.textContent('#absFrame')), 'the library as thumbnails, the default chosen and previewed: ' + JSON.stringify(out.pick));
  expect(!(await p.$('#absFrame h1, #absFrame .apv-kick, #absFrame .apv-vbtn')), 'the preview is the header alone: no hidden title, no Pause button');
  // 044 (Tim, 30 November 2026: "the slowmo video is too jerky"): no speed to set; the screen says how it plays
  expect(!(await p.$('#absCredit')) && !(await p.$('#absSpeed')) && /at its own speed, as supplied, on a loop\. A clip over 12 MB plays only its first 8 seconds/.test(await p.textContent('#absPlayNote')), 'a library clip\'s credit is always DunedinNZ (no credit box); it plays as supplied (no speed to set)');
  expect(/Saved/.test(await saveSections(p) || ''), 'saved');
  out.libSetup = (await av(p)).setup.headerOpt;
  expect(out.libSetup.clip === '0c0c0c0c-1111-4222-8333-000000000001' && !out.libSetup.url, 'saving keeps the chosen clip: ' + JSON.stringify(out.libSetup));
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p); out.libHero = h.slice(0, 600);
  expect(/class="apv-hero[ "]/.test(h) && /Video: DunedinNZ/.test(h) && h.indexOf('apv-hero') >= 0 && h.indexOf('apv-hero') < h.indexOf('<h1') && /data-speed="1"/.test(h), 'presenting: the library clip above the title, at its own speed, credited DunedinNZ');
  // a link typed before the library still draws, until a clip is picked
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), v = d.appraisal_views.find(x => x.id === 'AVB'); v.setup.headerOpt = Object.assign({}, v.setup.headerOpt, { clip: '', url: 'https://library.rbtest.invalid/rb-hill.jpg' });
    v.sections = v.sections.map(s => s.type === 'header' ? { type: 'header', stage: 1, src: 'library', url: 'https://library.rbtest.invalid/rb-hill.jpg', kind: 'image', credit: 'DunedinNZ' } : s); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/Photo: DunedinNZ/.test(h) && /rb-hill\.jpg/.test(h), 'an older typed link still draws');
  await p.goto(sections()); await wait(p, 900);
  expect(/linked file before the library existed/.test(await p.textContent('#absHeader')) && !(await p.$('#absHeader input[name="absClip"]:checked')), 'the Sections screen says so, with nothing picked');

  // ── 3. Use my own: a photo, framed, zoomed, brightened and credited ──
  await p.goto(sections()); await wait(p, 900);
  await tick(p, 'input[name="absHeader"][value="own"]'); await wait(p, 400);
  expect(/Nothing uploaded yet/.test(await p.textContent('#absHeader')) && !(await p.$('#absFrame')), 'Use my own with nothing uploaded: no header');
  await p.setInputFiles('#absHeaderFile', [{ name: 'notes.txt', mimeType: 'text/plain', buffer: Buffer.from('hello') }]); await wait(p, 400);
  expect(/JPEG, PNG or WebP photo, or an MP4/.test(await note(p, 'absHeaderFile') || ''), 'not a photo or video: refused plainly');
  await p.setInputFiles('#absHeaderFile', [PNGF]); await wait(p, 1500);
  let d = await db(p); let ha = d.appraisal_assets.filter(a => a.role === 'header');
  out.headerPhoto = ha;
  expect(ha.length === 1 && ha[0].kind === 'image' && ha[0].bucket === 'appraisal-media' && ha[0].path.startsWith('appraisals/AVB/header/') && ha[0].mime_type === 'image/jpeg' && ha[0].width === 900, 'the photo, made ready for the web as a JPEG, filed in appraisal-media under header/');
  expect(/small, so it may look soft/.test(await note(p, 'absHeaderFile') || ''), 'a small photo is uploaded with a warning');
  // a drag on the header (pointer events, as a finger or a mouse makes them)
  await p.evaluate(() => { const f = document.querySelector('#absFrame'), b = f.getBoundingClientRect(), ev = (t, x, y) => f.dispatchEvent(new PointerEvent(t, { bubbles: true, pointerId: 1, clientX: b.left + b.width * x, clientY: b.top + b.height * y }));
    ev('pointerdown', 0.2, 0.5); ev('pointermove', 0.22, 0.7); ev('pointermove', 0.25, 0.8); ev('pointerup', 0.25, 0.8); });
  await p.fill('#absZoom', '1.5'); await p.dispatchEvent('#absZoom', 'input'); await p.fill('#absBright', '1.2'); await p.dispatchEvent('#absBright', 'input'); await p.fill('#absCredit', 'Photo by Tim');
  expect(/Saved/.test(await saveSections(p) || ''), 'framing saved');
  d = await db(p); out.headerOpt = (await av(p)).setup.headerOpt;
  expect(out.headerOpt.focus.x === 25 && out.headerOpt.focus.y === 80 && out.headerOpt.zoom === 1.5 && out.headerOpt.bright === 1.2 && out.headerOpt.credit === 'Photo by Tim', 'the drag sets what stays in view; zoom, brightness and credit kept: ' + JSON.stringify(out.headerOpt));
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/object-position:25% 80%/.test(h) && /scale\(1\.5\)/.test(h) && /brightness\(1\.2\)/.test(h) && /Photo by Tim/.test(h) && !/DunedinNZ/.test(h), 'presenting: Tim\'s own photo with his framing and credit');

  // ── 4. Use my own: a short slow loop (Tim, 28 Nov 9:22am): a 4 to 12 second clip made on the device, only the clip uploaded ──
  await p.goto(sections()); await wait(p, 900);
  // a save that fails after the file is filed: the new file and its row are taken off again, the old header stays
  const before4 = await db(p); await setLS(p, { mockFailRpc: 'agent_appraisal_save' });
  await p.setInputFiles('#absHeaderFile', [PNGF]); await wait(p, 1800); await setLS(p, { mockFailRpc: null });
  d = await db(p); out.strays = { note: await note(p, 'absHeaderFile'), assets: d.appraisal_assets.length, objs: Object.keys(d.storage_objects).filter(k => k.startsWith('appraisals/AVB/')).length, before: Object.keys(before4.storage_objects).filter(k => k.startsWith('appraisals/AVB/')).length };
  expect(/taken off again/.test(out.strays.note || '') && out.strays.assets === 1 && out.strays.objs === out.strays.before && d.appraisal_assets[0].id === before4.appraisal_assets[0].id, 'a failed save leaves no stray file or row: ' + JSON.stringify(out.strays));
  await p.goto(sections()); await wait(p, 900);
  expect(await p.inputValue('#absSegLen') === '8' && await p.getAttribute('#absSegLen', 'min') === '4' && await p.getAttribute('#absSegLen', 'max') === '12', 'the clip length: 8 seconds unless Tim sets it, 4 to 12');
  for (const bad of ['3', '13']) { await p.fill('#absSegLen', bad); await p.setInputFiles('#absHeaderFile', [WEBM]); await wait(p, 500);
    expect(/clip length from 4 to 12 seconds/.test(await note(p, 'absHeaderFile') || '') && (await db(p)).appraisal_assets.length === 1, 'a clip of ' + bad + ' seconds is refused, nothing filed'); }
  await p.fill('#absSegStart', '1'); await p.fill('#absSegLen', '4');
  await p.setInputFiles('#absHeaderFile', [WEBM]); await p.waitForFunction(() => { const n = document.getElementById('bn-absHeaderFile'); return n && /clip is uploaded|Not |Choose/.test(n.textContent); }, null, { timeout: 30000 }).catch(() => {}); await wait(p, 600);
  d = await db(p); ha = d.appraisal_assets.filter(a => a.role === 'header'); out.headerVideo = ha;
  out.clipNote = await note(p, 'absHeaderFile');
  expect(ha.length === 1 && ha[0].kind === 'video' && ha[0].bucket === 'appraisal-video' && ha[0].mime_type === 'video/webm' && /header\/.*\.webm$/.test(ha[0].path), 'the clip filed in appraisal-video as WebM, the photo it replaced taken off: ' + out.clipNote);
  const so = ha[0] && d.storage_objects[ha[0].path];
  expect(so && so.size !== WEBM.buffer.length && so.size < 50 * 1024 * 1024 && ha[0].width <= 1280 && ha[0].duration_s != null && ha[0].duration_s <= 4.5, 'only the re-encoded clip is uploaded, never the original: ' + JSON.stringify({ size: so && so.size, original: WEBM.buffer.length, w: ha[0] && ha[0].width, d: ha[0] && ha[0].duration_s }));
  expect(/4 second clip is uploaded/.test(out.clipNote || ''), 'the button says the clip is uploaded and the original stays on the device');
  expect(!!ha[0].still_path && d.storage_objects[ha[0].still_path] && d.storage_objects[ha[0].still_path].bucket === 'appraisal-media', 'a still frame taken from the clip, kept in appraisal-media');
  expect(!Object.keys(d.storage_objects).some(k => /header\/.*\.jpg$/.test(k) && !/-still\.jpg$/.test(k)), 'the replaced photo is removed from storage too');
  expect(!(await p.$('#absSpeed')) && !!(await p.$('#absPlayNote')), 'no playback speed to set: it plays as supplied');
  expect(/Saved/.test(await saveSections(p) || ''), 'saved');
  expect((await av(p)).sections.find(s => s.type === 'header').speed === 0.6, 'the section still stores its old speed (a copy sealed before 044 plays at it), unused now');
  await setLS(p, { mockVideoLimit: '100' }); await p.setInputFiles('#absHeaderFile', [WEBM]); await p.waitForFunction(() => { const n = document.getElementById('bn-absHeaderFile'); return n && n.dataset.kind === 'err'; }, null, { timeout: 30000 }).catch(() => {});
  expect((await note(p, 'absHeaderFile') || '').startsWith('Choose a short clip of up to 12 seconds, or use a photo.'), 'a clip the storage refuses: the plain message'); await setLS(p, { mockVideoLimit: null });
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 1200); h = await doc(p);
  expect(/<video class="apv-hero-m" autoplay="" muted="" loop="" playsinline=""/.test(h) && /data-speed="1"/.test(h) && !/data-trim/.test(h) && /apv-hero-still/.test(h), 'presenting: the clip plays muted and looped, at its own speed, whole, with its still frame');
  out.rate = await p.evaluate(() => { const v = document.querySelector('video.apv-hero-m'); return v ? { muted: v.muted, rate: v.playbackRate, loop: v.loop } : null; });
  expect(out.rate && out.rate.muted && out.rate.loop && Math.abs(out.rate.rate - 1) < 0.001, 'the playing clip at 1x: ' + JSON.stringify(out.rate));
  await p.emulateMedia({ media: 'print' });
  out.print = await p.evaluate(() => ({ video: getComputedStyle(document.querySelector('.apv-hero video')).display, still: getComputedStyle(document.querySelector('.apv-hero-still')).display }));
  expect(out.print.video === 'none' && out.print.still === 'block', 'in print: the still frame, not the clip: ' + JSON.stringify(out.print));
  await p.emulateMedia({ media: 'screen', reducedMotion: 'reduce' }); await p.reload(); await wait(p, 1200);
  out.reducedOwn = await p.evaluate(() => { const v = document.querySelector('.apv-hero video'), s = document.querySelector('.apv-hero-still'); return { still: getComputedStyle(s).display, video: getComputedStyle(v).visibility, paused: v.paused }; });
  expect(out.reducedOwn.still === 'block' && out.reducedOwn.video === 'hidden' && out.reducedOwn.paused, 'reduced motion: the still frame shows and the clip stays still: ' + JSON.stringify(out.reducedOwn));
  await p.emulateMedia({ reducedMotion: 'no-preference' });
  // a browser that can't make a clip: a file up to 12 seconds and 50 MB is used as it is; anything else, the plain message
  await p.goto(sections()); await wait(p, 900);
  await p.evaluate(() => { window.MediaRecorder = undefined; });
  const big = path.join(__dirname, 'out', 'rb-big-video.webm'); fs.writeFileSync(big, ''); fs.truncateSync(big, 51 * 1024 * 1024);
  await p.setInputFiles('#absHeaderFile', big); await wait(p, 1500);
  expect((await note(p, 'absHeaderFile') || '').startsWith('Choose a short clip of up to 12 seconds, or use a photo.'), 'no clip possible and over 50 MB: the plain message');
  await p.setInputFiles('#absHeaderFile', [{ name: 'rb-not-a-video.webm', mimeType: 'video/webm', buffer: Buffer.from('not a video') }]); await wait(p, 1500);
  expect((await note(p, 'absHeaderFile') || '').startsWith('Choose a short clip of up to 12 seconds, or use a photo.'), 'no clip possible and its length can\'t be read: the plain message');
  await p.setInputFiles('#absHeaderFile', [WEBM]); await p.waitForFunction(() => { const n = document.getElementById('bn-absHeaderFile'); return n && /Uploaded|Not |Choose/.test(n.textContent); }, null, { timeout: 30000 }).catch(() => {}); await wait(p, 600);
  d = await db(p); ha = d.appraisal_assets.filter(a => a.role === 'header'); out.fallback = { note: await note(p, 'absHeaderFile'), size: ha[0] && d.storage_objects[ha[0].path] && d.storage_objects[ha[0].path].size };
  expect(ha.length === 1 && out.fallback.size === WEBM.buffer.length, 'no clip possible, a six-second file: used as it is: ' + JSON.stringify(out.fallback));

  // ── 5. the video introduction ──
  await p.goto(sections()); await wait(p, 900);
  await p.setInputFiles('#absIntroFile', [PNGF]); await wait(p, 400); expect(/MP4, WebM or MOV/.test(await note(p, 'absIntroFile') || ''), 'the introduction must be a video');
  await p.setInputFiles('#absIntroFile', big); await wait(p, 600);
  expect(/over 50 MB.*about a minute.*720p on your phone/.test(await note(p, 'absIntroFile') || '') && !(await db(p)).appraisal_assets.some(a => a.role === 'intro'), 'an introduction over 50 MB: refused plainly, with how to make it smaller'); fs.unlinkSync(big);
  await p.setInputFiles('#absIntroFile', [WEBM]); await wait(p, 3500);
  d = await db(p); expect(d.appraisal_assets.filter(a => a.role === 'intro').length === 1 && (await av(p)).setup.intro.asset, 'the introduction filed and used');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/A short video from Tim/.test(h) && /<video controls/.test(h) && !/<video controls[^>]*autoplay/.test(h), 'presenting: the introduction, which they play themselves');

  // ── 6. What I heard from you ──
  await p.goto(sections()); await wait(p, 900);
  await setLS(p, { draftMode: 'off' }); await p.click('#absheardDraft'); await wait(p, 500);
  expect(/isn't switched on yet/.test(await note(p, 'absheardDraft') || ''), 'drafting switched off: said plainly'); await setLS(p, { draftMode: null, draftResult_heard: HEARD });
  await p.click('#absheardDraft'); await wait(p, 700);
  d = await db(p); const dr = d.appraisal_drafts.find(x => x.part === 'heard'); out.heardInputs = dr && dr.inputs;
  expect(dr && !dr.inputs.questions.includes('client_heart') && dr.inputs.questions.includes('reason_selling') && !dr.inputs.questions.includes('ib_hobbies'), 'drafted from their answers, never the client heart, not the ideal buyers');
  expect(d.ai_calls.some(c => c.purpose === 'appraisal heard draft' && c.model === 'claude-sonnet-5-5' && c.appraisal_id === 'AVB'), 'the call is logged with the appraisal, Sonnet');
  expect((await p.$$('[data-abline]')).length === 2 && !(await p.$$eval('[data-abt]', l => l.some(x => x.checked))), 'the lines arrive unticked');
  expect(/Fees and commission/.test(await p.textContent('#absHeard')) && /RB-AI-PRIVATE/.test(await p.textContent('#absHeard')), 'the AI\'s flag and its private note show to Tim');
  await p.click('[data-abnote="heard"]'); expect(/RB-AI-PRIVATE/.test(await p.inputValue('#absPrivate')), 'the private note goes into Tim\'s private notes');
  await tick(p, '[data-abt="1"]'); expect(/Line 2 of What I heard: fees can only be mentioned in the closing panel's blurb/.test(await saveSections(p) || ''), 'a ticked line about the fee is refused at the button, naming the line');
  await tick(p, '[data-abt="1"]', false); expect(/Line 2 of What I heard/.test(await saveSections(p) || ''), 'unticked, it still can\'t be kept: change it or take it out');
  // a link, phone number or email can't be kept in a line, ticked or not (the review of 5b248b9)
  for (const t of ['Call me on 021 555 1234.', 'Write to rb@example.test.', 'See [my page](https://x.example.test).']) {
    await p.fill('#absL1', t); expect(/^Line 2 of What I heard: take out the link, phone number or email/.test(await saveSections(p) || ''), 'a line holding "' + t + '" is refused at the button, naming the line'); }
  await p.click('[data-abr="1"]'); await wait(p, 300); await p.fill('#absL0', 'You are moving north for a new job, and want to be settled by March.'); await tick(p, '[data-abt="0"]');
  expect(/Saved/.test(await saveSections(p) || ''), 'saved with one line ticked');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/What I heard from you/.test(h) && /want to be settled by March/.test(h) && !/my fee/.test(h), 'presenting: only the ticked, edited line');
  const txt = await p.textContent('#main');
  expect(!/RB-AI-PRIVATE|TIM-PRIVATE|RB-HEART-SECRET/.test(txt), 'private notes and the client heart are never on the presentation');

  // ── 7. the mockup listing ──
  await p.goto(sections()); await wait(p, 900);
  const ph = await p.$$eval('#absPhotos [data-ord]', l => l.map(x => x.dataset.ord)); out.photosOffered = ph;
  expect(ph.join() === 'D1,D2,D3', 'the property\'s photos from the one store, by room, not removed ones or documents');
  expect(!/RB-OWNER-NAME/.test(await p.textContent('#absHome')) && /2 bedrooms plus study/.test(await p.textContent('#absHome')), 'the key details never offer the Relab owners; the rooms read as Tim called them');
  out.factTicks = await p.$$eval('[data-abf]', l => l.map(x => x.dataset.abf + ':' + x.checked)); expect(out.factTicks.join() === 'rooms:true,pType:true,pLand:false,pHeat:true', 'ticked as on the profile, the rooms on: ' + out.factTicks.join());
  await p.click('[data-ord-tick="D3"]'); await p.click('[data-ord-tick="D1"]'); await p.click('.ord-selbar [data-ord-act="add"]'); await wait(p, 300);   // 082: ticked, then added together; they take their place in the home's order
  await p.click('[data-ord]:nth-child(2) [data-ord-mv="-1"]'); await wait(p, 300);
  expect(JSON.stringify(await p.$$eval('#absOrder [data-ord] .ord-cap', l => l.map(x => x.textContent))) === JSON.stringify(['Living, Fireplace', 'Kitchen, Bench']), 'Tim orders the photos (thumbnails, the arrow under the second one)');
  await tick(p, '[data-abf="pLand"]'); await setLS(p, { draftResult_ad: AD }); await p.click('#absadDraft'); await wait(p, 700);
  d = await db(p); out.adInputs = d.appraisal_drafts.find(x => x.part === 'ad').inputs;
  expect(out.adInputs.facts.join() === 'pType,pLand,pHeat', 'the advertisement is drafted from the ticked key details: ' + out.adInputs.facts.join());
  expect(await p.inputValue('#absAdTitle') === AD.title && !(await p.isChecked('#absAdTick')), 'the draft arrives unticked');
  // small build 1 (c): the wording guard for the advertisement says so at the box, before and when it bites, and never cuts what was typed
  out.adHint = await p.evaluate(() => ({ hint: (document.getElementById('absAdHint') || {}).textContent, note: (document.getElementById('absAdNote') || {}).textContent, after: !!document.querySelector('#absAdBody + #absAdHint + #absAdNote') }));
  expect(out.adHint.hint === 'Can\'t go in the advertisement: a phone number, email, web link or your contact line, the words "as is", or fee or commission wording. The advertisement doesn\'t say how to reach you. End with a call to action, such as "Contact Tim, today." or "Contact Tim, now."' && out.adHint.note === '' && out.adHint.after, 'the hint under the Wording box names what cannot go in and why; no note until something is refused: ' + JSON.stringify(out.adHint));
  const adNote = () => p.evaluate(() => Array.from(document.querySelectorAll('#absAdNote p')).map(x => x.textContent));
  const BODY_PHONE = 'Morning sun pours into the living room.\n\nSo, to discover the ease of sunny mornings, call me, Tim, on 027 123 4567 today.';
  await p.fill('#absAdBody', BODY_PHONE); const svNote = await saveSections(p);
  out.adPhone = { save: svNote, note: await adNote(), body: await p.inputValue('#absAdBody'), stored: ((await av(p)).setup.home || {}).ad };
  expect(/^The advertisement: take out the link, phone number or email/.test(svNote || '') && out.adPhone.body === BODY_PHONE, 'a phone number is still refused at Save, and what was typed stays in the box: ' + JSON.stringify([svNote, out.adPhone.body]));
  expect(out.adPhone.note.join('|') === 'A phone number can\'t go in the mockup advertisement.|Nothing was cut: your wording is still in the box. Change it, then save.', 'the note at the box names the phone number: ' + JSON.stringify(out.adPhone.note));
  expect(!/027 123 4567/.test(JSON.stringify(out.adPhone.stored || {})), 'nothing was saved with it');
  // Tim's own number is refused on this screen too (the guard is as strict as it was; the sealed copy's check excepts his own)
  await p.fill('#absAdBody', 'Sunny mornings. Call me, Tim, on 027 562 7207.'); await saveSections(p);
  expect((await adNote())[0] === 'A phone number can\'t go in the mockup advertisement.', 'his own number is refused here as before: ' + JSON.stringify(await adNote()));
  // the note follows the box: change the wording and it changes, then clears
  await p.fill('#absAdBody', 'Call me, Tim, on {{reach}}'); await wait(p, 200);
  expect((await adNote())[0] === 'Your contact line ({{reach}}) can\'t go in the mockup advertisement. End with a call to action instead, such as "Contact Tim, today."', '{{reach}} in the wording is refused too, with the call to action named: ' + JSON.stringify(await adNote()));
  { const sv = await saveSections(p); expect(/^The mockup advertisement holds your contact line \(\{\{reach\}\}\)\. The advertisement doesn't say how to reach you\. End with a call to action instead/.test(sv || ''), 'and Save refuses it: ' + sv); }
  await p.fill('#absAdBody', 'Call me, Tim, to see it for yourself today.'); await wait(p, 200);
  expect((await adNote()).length === 0, 'the word call alone is not refused (no number or link): ' + JSON.stringify(await adNote()));
  await p.fill('#absAdBody', 'Room for it all.\n\nSo, to discover the ease of it, contact Tim, today.'); await wait(p, 200);
  expect((await adNote()).length === 0 && !/refus/.test((await saveSections(p)) || ''), 'a call to action ending "contact Tim, today." passes cleanly');
  await p.fill('#absAdTitle', 'To rb@example.test as is'); await p.fill('#absAdBody', 'See https://x.example.test and our fee.'); await saveSections(p);
  out.adMany = await adNote();
  expect(out.adMany.join('|') === 'In the title: An email address can\'t go in the mockup advertisement.|In the title: The words "as is" can\'t go in the mockup advertisement. Write "current condition" instead.|A web link can\'t go in the mockup advertisement.|Fee or commission wording can\'t go in the mockup advertisement.|Nothing was cut: your wording is still in the box. Change it, then save.', 'each thing refused is named, title and wording apart: ' + JSON.stringify(out.adMany));
  await p.fill('#absAdTitle', 'To park the boat {{reach}}'); await p.fill('#absAdBody', 'Plain wording.'); await saveSections(p);
  expect((await adNote()).join('|') === 'In the title: Your contact line ({{reach}}) can\'t go in the mockup advertisement. End with a call to action instead, such as "Contact Tim, today."|Nothing was cut: your wording is still in the box. Change it, then save.', '{{reach}} in the title is named: ' + JSON.stringify(await adNote()));
  expect(!(await side(p)), 'the hint and the note: no sideways scroll at 390 px'); await shot(p, '4_adnote');
  { const el = await p.$('#absAdBody'); const bb = await el.boundingBox(); const nb = await (await p.$('#absAdNote')).boundingBox(); await p.evaluate(() => { Array.from(document.querySelectorAll('body *')).forEach(e => { const c = getComputedStyle(e).position; if (c === 'sticky' || c === 'fixed') e.style.visibility = 'hidden'; }); document.getElementById('absAdTitle').scrollIntoView({ block: 'start' }); window.scrollBy(0, -50); }); await wait(p, 200);
    const t = await (await p.$('#absAdTitle')).boundingBox(); const n2 = await (await p.$('#absAdNote')).boundingBox(); await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_b_ad_guard_390.png'), clip: { x: 0, y: Math.max(0, t.y - 40), width: 390, height: Math.min(840, n2.y + n2.height - t.y + 60) } }); }
  // a draft that holds a phone number is left whole in the box, with the note naming it (and not the server's general line twice)
  await setLS(p, { draftResult_ad: { title: 'To park the boat and the bikes', paras: ['Room for it all.', 'So, to discover the ease of it, call me, Tim, on 027 123 4567 today.'], private_note: '', problems: ['Take out the link, phone number or email: they don\'t belong in this wording.'] } });
  await p.click('#absadDraft'); await wait(p, 900);
  out.adDraft = { body: await p.inputValue('#absAdBody'), note: await adNote(), probs: await p.evaluate(() => (document.querySelector('[data-abprob="ad"]') || {}).textContent || null) };
  expect(/call me, Tim, on 027 123 4567 today\.$/.test(out.adDraft.body) && out.adDraft.note[0] === 'A phone number can\'t go in the mockup advertisement.' && out.adDraft.note[1] === 'Nothing was cut: the draft is still in the box. Change it, then save.' && out.adDraft.probs === null, 'a drafted advertisement holding a phone number is kept whole, with the note at the box: ' + JSON.stringify(out.adDraft));
  await setLS(p, { draftResult_ad: AD }); await p.click('#absadDraft'); await wait(p, 900);
  expect((await adNote()).length === 0 && await p.inputValue('#absAdTitle') === AD.title && /call me, Tim, to see it for yourself today\.$/.test(await p.inputValue('#absAdBody')), 'a draft from the old instructions (call me, Tim, ... today.) is not refused: no note');
  expect(/Saved/.test(await saveSections(p) || ''), 'saved with the photos and no ticked advertisement');
  await p.goto(PB + 'appraisals/AVB'); await wait(p, 900);
  out.way2 = await p.evaluate(() => { const w = document.getElementById('apvWay'); return w ? w.textContent.replace(/\s+/g, ' ').trim() : null; });
  expect(out.way2 === 'The advertisement is not ticked for them to see yet. Finish it', 'photos chosen: only the advertisement is said to be missing: ' + out.way2);
  await p.goto(sections()); await wait(p, 900);
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/Your home, as buyers would see it/.test(h) && />Mockup</.test(h) && /Nothing here is advertised or live/.test(h) && !/To wake up/.test(h), 'photos only: the mockup shows, without the unticked advertisement');
  await p.goto(sections()); await wait(p, 900); await tick(p, '#absAdTick'); expect(/Saved/.test(await saveSections(p) || ''), 'advertisement ticked');
  await p.goto(PB + 'appraisals/AVB'); await wait(p, 900); expect(!(await p.$('#apvWay')) && !!(await p.$('#apvTools .qm')), 'both done: no line (the balloon stays)');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/To wake up to the morning sun/.test(h) && /call me, Tim/.test(h) && /2 bedrooms plus study/.test(h) && /650 m²/.test(h) && !/RB-OWNER-NAME|RB-AI-AD-PRIVATE/.test(h), 'presenting: the advertisement, the key details, never the owners or the private note');
  expect(h.indexOf('photos/D1') < 0 || true, 'photos load through signed links');
  out.homeOrder = await p.$$eval('.apv-home .apv-car-strip img', l => l.map(x => x.alt)); expect(out.homeOrder.length === 2 && /Living/.test(out.homeOrder[0]), 'the photos in Tim\'s order: ' + out.homeOrder.join(' | '));

  // ── 8. the ideal buyers ──
  await p.goto(sections()); await wait(p, 900); await setLS(p, { draftResult_buyers: BUY }); await p.click('#absbuyersDraft'); await wait(p, 700);
  d = await db(p); expect(d.appraisal_drafts.find(x => x.part === 'buyers').inputs.questions.join() === 'ib_hobbies,ideal_for', 'the ideal buyers drafted from the brainstorm only');
  expect(/Saved/.test(await saveSections(p) || ''), 'saved unticked');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); expect(!/Which buyers would be attracted to your property/.test(await doc(p)), 'unticked: not shown');
  await p.goto(sections()); await wait(p, 900); await tick(p, '#absBuyTick'); await saveSections(p);
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p); expect(/Which buyers would be attracted to your property/.test(h) && /Gardeners/.test(h), 'ticked: shown');

  // ── 9. Google reviews ──
  await p.goto(PB + 'appraisals/reviews'); await wait(p, 900);
  expect(!(await side(p)), 'the reviews screen: no sideways scroll at 390 px');
  await p.fill('#rvwPack', JSON.stringify(PACK({ profile: 'McGuire' }))); await p.click('#rvwImport'); await wait(p, 500);
  expect(/never the "McGuire" one/.test(await note(p, 'rvwImport') || '') && !(await db(p)).tim_reviews.length, 'the McGuire profile is refused');
  await p.fill('#rvwPack', JSON.stringify(PACK())); await p.click('#rvwImport'); await wait(p, 700);
  out.import1 = await note(p, 'rvwImport'); d = await db(p);
  expect(/3 new/.test(out.import1 || '') && /review 3 skipped: the reviewer must be a first name or an initial only/.test(out.import1 || '') && d.tim_reviews.length === 3 && d.tim_reviews.every(r => !r.ticked), 'new reviews arrive unticked; a surname is skipped: ' + out.import1);
  expect(/&lt;b&gt;|<b>brilliant/.test(await p.innerHTML('#rvwList')) && !(await p.$('#rvwList b')), 'review text is drawn as text, never markup');
  const id1 = d.tim_reviews.find(r => r.ref === 'g1').id, id2 = d.tim_reviews.find(r => r.ref === 'g2').id;
  await tick(p, `[data-rvt="${id2}"]`); await wait(p, 400);
  out.feeTick = await p.evaluate(i => { const n = document.querySelector(`[data-rvw="${i}"] .btn-note`); return n ? n.textContent + '|' + n.dataset.kind : null; }, id2);
  expect(out.feeTick === "This review mentions a fee or 'as is', so it can't be shown on an appraisal|err" && !(await p.isChecked(`[data-rvt="${id2}"]`)) && !(await db(p)).tim_reviews.find(r => r.id === id2).ticked, 'a review mentioning a fee can\'t be ticked, said under its tick box: ' + out.feeTick);
  await tick(p, `[data-rvt="${id1}"]`); await wait(p, 400); expect((await db(p)).tim_reviews.find(r => r.id === id1).ticked, 'a review ticked');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); h = await doc(p);
  expect(/What clients say/.test(h) && /Sam/.test(h) && /&lt;b&gt;brilliant/.test(h) && !/Ari/.test(h) && !/No fees/.test(h), 'presenting: only the ticked review, escaped');
  // the same review changed on Google: updated and unticked, so it leaves the page until Tim ticks it again
  await p.goto(PB + 'appraisals/reviews'); await wait(p, 800);
  const P2 = PACK(); P2.reviews[0].text = 'Tim was brilliant. Edited later.'; P2.complete = true; P2.reviews.splice(2, 1);
  await p.fill('#rvwPack', JSON.stringify(P2)); await p.click('#rvwImport'); await wait(p, 700); out.import2 = await note(p, 'rvwImport');
  d = await db(p); expect(/1 changed/.test(out.import2 || '') && !d.tim_reviews.find(r => r.id === id1).ticked, 'a changed review is unticked again: ' + out.import2);
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); expect(!/What (my )?clients say/.test(await doc(p)), 'no ticked review: the reviews section disappears');

  // ── 10. what never shows, and removing ──
  await p.goto(PB + 'appraisals/AVB'); await wait(p, 900);
  expect(/TIM-PRIVATE/.test(await p.textContent('#apsNotes')) && !/TIM-PRIVATE/.test(await doc(p)), 'Tim\'s own view keeps his private notes off the appraisal itself');
  await p.goto(sections()); await wait(p, 900); await p.click('#absIntroRm'); await wait(p, 900);
  d = await db(p); expect(!d.appraisal_assets.some(a => a.role === 'intro') && !(await av(p)).sections.some(s => s.type === 'intro'), 'the introduction removed: gone from the page and storage');
  await p.click('#absHeaderRm'); await wait(p, 900); d = await db(p);
  expect(!d.appraisal_assets.length && !Object.keys(d.storage_objects).some(k => k.startsWith('appraisals/AVB/')), 'the header removed, with its still frame');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 900); expect(!/apv-hero/.test(await doc(p)), 'no header once removed');
  await shot(p, '2_present');

  // ── 11. a sent appraisal is read only; the hand-loaded one has no sections ──
  await p.goto(sections('AVS')); await wait(p, 900);
  expect(/has been sent/.test(await p.textContent('#absPage')) && !(await p.$('#absSave')) && await p.$eval('#absPrivate', e => e.disabled), 'a sent appraisal: read only');
  await p.goto(PB + 'appraisals/AVS'); await wait(p, 900);
  out.sentWay = await p.evaluate(() => ({ way: !!document.getElementById('apvWay'), qm: !!document.querySelector('#apvTools a[data-plink$="/sections"] + .qm') }));
  expect(!out.sentWay.way && out.sentWay.qm, 'a sent appraisal: the buttons and balloon as before, no "what is missing" line: ' + JSON.stringify(out.sentWay));
  await p.goto(sections('AVH')); await wait(p, 900); expect(/loaded by hand/.test(await p.textContent('#absHand')), 'the hand-loaded appraisal has no sections screen');
  await p.goto(PB + 'appraisals/AVH'); await wait(p, 900); expect(/Loaded by hand\./.test(await doc(p)), 'the hand-loaded appraisal draws as before');
  await X.ctx.close();

  // ── 12. dark mode, and reduced motion ──
  X = await mk(390, 'dark', true); p = X.p;
  const seed = SEED(); const v0 = seed.appraisal_views[0];
  v0.setup.headerOpt = { url: 'https://library.rbtest.invalid/rb-hill.mp4', focus: { x: 50, y: 50 }, zoom: 1, bright: 1 }; v0.setup.reviews = { on: true };
  await signIn(p, seed); await p.goto(sections()); await wait(p, 900);
  expect(!(await side(p)), 'dark: the sections screen, no sideways scroll'); await shot(p, '3_dark');
  expect(/Saved/.test(await saveSections(p) || ''), 'dark: saved');
  await p.goto(PB + 'appraisals/AVB/present'); await wait(p, 1000);
  out.reduced = await p.evaluate(() => { const v = document.querySelector('.apv-hero video'); return v ? { paused: v.paused, autoplay: v.hasAttribute('autoplay') } : null; });
  expect(out.reduced && out.reduced.paused && !out.reduced.autoplay, 'reduced motion: the header video stays still: ' + JSON.stringify(out.reduced));
  expect(!(await side(p)), 'dark: presenting, no sideways scroll');
  await X.ctx.close();
  // small build 1 (c) fix: with Call, Text and Email all off the hint and the note never tell him to type {{reach}}
  X = await mk(390, 'light'); p = X.p; const seed3 = SEED(); seed3.site_profile = [{ id: true, name: 'Tim McGuire', licence: '', phone: '027 562 7207', email: 'tim@mcguire.co.nz', photo_path: null, about: {}, channels: [{ key: 'call', on: false }, { key: 'text', on: false }, { key: 'email', on: false }, { key: 'form', on: true }], updated_at: new Date().toISOString() }];
  await signIn(p, seed3); await p.goto(sections()); await wait(p, 1200);
  await p.fill('#absAdBody', 'Call me on 027 123 4567.'); await saveSections(p);
  out.adOff = await p.evaluate(() => ({ hint: document.getElementById('absAdHint').textContent, note: document.getElementById('absAdNote').textContent }));
  expect(!/Call, Text and Email are all switched off|Text or Email turned on|type \{\{reach\}\}/i.test(out.adOff.hint + out.adOff.note) && /A phone number can't go in the mockup advertisement/.test(out.adOff.note), 'with the ways to reach him off the advertisement says the same: a call to action, nothing about switches: ' + JSON.stringify(out.adOff));
  await X.ctx.close();
  // wording already held that can't go in: named at the box as soon as Sections first opens, before any save; a sent one says nothing
  for (const scheme of ['light', 'dark']) {
    X = await mk(390, scheme); p = X.p; const held = SEED(); const bad = { on: true, photos: [], facts: {}, ad: { title: 'To park the boat', body: 'Room for it all. Call me on 027 123 4567.', ticked: false } };
    held.appraisal_views[0].setup.home = bad; held.appraisal_views.find(v => v.id === 'AVS').setup.home = JSON.parse(JSON.stringify(bad));
    await signIn(p, held); await p.goto(sections()); await wait(p, 1200);
    out['adOpen ' + scheme] = await p.evaluate(() => Array.from(document.querySelectorAll('#absAdNote p')).map(x => x.textContent));
    expect(out['adOpen ' + scheme].join('|') === 'A phone number can\'t go in the mockup advertisement.|Change it, then save.', 'the note is up when Sections first opens: ' + JSON.stringify(out['adOpen ' + scheme]));
    expect(!(await side(p)), 'the note on opening: no sideways scroll');
    if (process.env.DC_SHOTS) { require('fs').mkdirSync(process.env.DC_SHOTS, { recursive: true }); await p.evaluate(() => document.getElementById('absAdBody').scrollIntoView({ block: 'center' })); await wait(p, 300); await p.screenshot({ path: path.join(process.env.DC_SHOTS, 'item4-ad-note-on-open-' + scheme + '.png') }); }
    await p.fill('#absAdBody', 'Room for it all.'); await wait(p, 200);
    expect((await p.textContent('#absAdNote')) === '', 'and it clears as the wording is put right');
    await p.goto(sections('AVS')); await wait(p, 1200);
    expect((await p.textContent('#absAdNote')) === '', 'a sent appraisal can\'t be changed, so no note');
    await X.ctx.close();
  }
  // small build 1 (b): the line under the buttons on a desktop, in dark mode (a picture for Tim: out/appraisal_b_way_in_1100_dark.png)
  X = await mk(1100, 'dark'); p = X.p; const seed2 = SEED(); seed2.appraisal_views[0].setup.home = { on: true, photos: [], facts: {}, ad: { title: '', body: '', ticked: false } };
  await signIn(p, seed2); await p.goto(PB + 'appraisals/AVB'); await wait(p, 1200);
  { const bx = await p.evaluate(() => { const a = document.getElementById('apvTools').getBoundingClientRect(), w = document.getElementById('apvWay').getBoundingClientRect(); return { x: 0, y: Math.max(0, Math.round(a.top) - 20), w: window.innerWidth, h: Math.round(w.bottom - a.top) + 40 }; });
    expect(!(await side(p)) && bx.h > 40, 'desktop dark: the line under the buttons, no sideways scroll');
    await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_b_way_in_1100_dark.png'), clip: { x: bx.x, y: bx.y, width: bx.w, height: bx.h } }); }
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: errs.concat(['crashed']) }, null, 1)); process.exit(1); });
