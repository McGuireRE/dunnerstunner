// Lead photos, part 2 (063, NOT applied; the mock acts as 063 does). Tim, 10 December 2026: a buyer's pictures and documents are filed
// "With the person"; 11 December 2026: the card shows the newest photo unless he picks one; the look approved that day (the strip, the
// fold with "Show on the card" and the "On the card" badge, and the buyer's count line "2 photos · Filed with Ana, as a buyer has no
// place · Only you see these"). Covered here: a buyer goal's strip, fold and count line; filing a photo, a document and a post
// screenshot with the person (contact_id, no property, the people/ paths and kinds); the line asking who it is when a buyer goal has no
// person; the Leads list's buyer picture and camera square; the person page's fold; picking the card picture on a seller and a buyer
// goal, a person with two goals showing a different pick on each, a removed pick falling back; "Same person" bringing files across; a
// photo taken with no signal filing itself later with the person; no Share on a person's file; no sideways scroll.
// At 390 x 844, light and dark, against the mock database with invented people and drawn pictures only. Pictures go to
// /tmp/shots-lead-photos-2 (or SHOTS_DIR). Run: cd onboarding/tests/out && node ../lead-photos-2.test.js
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const pdf = fs.readFileSync(path.join(__dirname, 'files', 'LIM.pdf'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const OUT = process.env.SHOTS_DIR || '/tmp/shots-lead-photos-2'; const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
// P1, a property file with a photo and a LIM (the second review: a property file drawn after a lead or person page must show both, unmarked)
const P1PH = 'aaaaaaaa-0000-4000-8000-000000000001', P1LIM = 'aaaaaaaa-0000-4000-8000-000000000002';
const p1docs = () => [{ id: P1PH, property_id: 'P1', contact_id: null, kind: 'Photo', folder: 'photos', name: 'f.jpg', path: `properties/P1/photos/${P1PH}.jpg`, thumb_path: `properties/P1/photos/${P1PH}.thumb.jpg`, bucket: 'property-files', source: 'uploaded', mime_type: 'image/jpeg', size_bytes: 10, created_at: now },
  { id: P1LIM, property_id: 'P1', contact_id: null, kind: 'LIM report', folder: 'council', name: 'LIM.pdf', path: `properties/P1/docs/${P1LIM}-LIM.pdf`, thumb_path: null, bucket: 'property-files', source: 'uploaded', mime_type: 'application/pdf', size_bytes: 10, created_at: new Date(Date.now() - 1000).toISOString() }];
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' })], property_documents: p1docs(), property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [],
  prelistings: [], property_offers: [], appraisal_views: [], record_shelf: [], property_notes: [], crm_contacts: [], crm_contact_methods: [] });
const wait = (p, ms) => p.waitForTimeout(ms || 700);
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const expect = (c, m) => { if (!c) errs.push(`${scheme} ${m}`); };
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true, deviceScaleFactor: +process.env.SHOTS_SCALE || 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    const call = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
    const rpc = async (name, args) => { const r = await call(name, args); if (r.err) errs.push(scheme + ' ' + name + ': ' + r.err); return r.data || {}; };
    const go = async (a, ms) => { await p.goto(PB + a); await wait(p, ms || 1200); };
    // moving between pages as a tap on a portal link does (no reload): the mock keeps stored files in the page's own memory
    const nav = async (a, ms) => { await p.evaluate(a => { const l = document.createElement('a'); l.href = '/portal/' + a; l.dataset.plink = a; l.textContent = 'x'; document.body.appendChild(l); l.click(); l.remove(); }, a); await wait(p, ms || 1500); };
    const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
    const docsC = cid => p.evaluate(cid => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).filter(d => d.contact_id === cid).sort((a, b) => a.created_at < b.created_at ? -1 : 1), cid);
    const docsP = pid => p.evaluate(pid => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).filter(d => d.property_id === pid).sort((a, b) => a.created_at < b.created_at ? -1 : 1), pid);
    const waitN = async (col, id, n) => { try { await p.waitForFunction(([c, id, n]) => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).filter(d => d[c] === id).length >= n, [col, id, n], { timeout: 15000 }); } catch (_) { } await wait(p, 900); };
    const settle = () => p.waitForFunction(() => !document.querySelector('#ldPics [data-strip-wait]'), null, { timeout: 8000 }).catch(() => null);
    const sideways = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
    const snap = async (name, sel, pad) => {
      await p.addStyleTag({ content: '#pNav{display:none !important}' });
      expect(!(await sideways()), `${name}: sideways scroll`);
      await p.evaluate(([s, pd]) => { const e = s ? document.querySelector(s) : null; window.scrollTo(0, e ? Math.max(0, e.getBoundingClientRect().top + window.scrollY - pd) : 0); }, [sel || '', pad || 130]); await wait(p, 300);
      await p.screenshot({ path: path.join(OUT, `${name}-${scheme}.png`) });
    };
    const strip = () => p.evaluate(() => ({ tiles: [...document.querySelectorAll('#ldPics .ld-ptile')].map(t => ({ doc: t.dataset.stripDoc || '', first: t.classList.contains('first'), on: !!t.querySelector('.ld-pon'), wait: t.dataset.stripWait ? (t.textContent || '').trim() : '' })),
      line: (document.querySelector('#ldStripN') || {}).textContent || '', fold: (document.querySelector('#ldRepoN') || {}).textContent || '' }));
    const fold = () => p.evaluate(() => [...document.querySelectorAll('#repoSaved .repo-item')].map(x => ({ doc: x.dataset.doc, on: !!x.querySelector('.ld-oncard'), pick: !!x.querySelector('[data-rp-card]'), share: !!x.querySelector('[data-rp-share]') })));
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mreLeadsView', '{"view":"list"}'); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seed(), AGENT]);
    await go('leads');
    // a drawn picture (never a real place), made in the page so the uploader has real JPEG bytes to shrink and fingerprint
    const jpgBytes = async (sky, wall, roof) => Buffer.from(await p.evaluate(async ([sky, wall, roof]) => { const c = document.createElement('canvas'); c.width = 1200; c.height = 900; const g = c.getContext('2d');
      g.fillStyle = sky; g.fillRect(0, 0, 1200, 560); g.fillStyle = '#7FA868'; g.fillRect(0, 560, 1200, 340); g.fillStyle = wall; g.fillRect(300, 330, 600, 330);
      g.fillStyle = roof; g.beginPath(); g.moveTo(250, 340); g.lineTo(600, 150); g.lineTo(950, 340); g.fill(); g.fillStyle = '#3B4A5A'; g.fillRect(560, 470, 90, 190);
      const bl = await new Promise(r => c.toBlob(r, 'image/jpeg', 0.85)); return Array.from(new Uint8Array(await bl.arrayBuffer())); }, [sky, wall, roof]));
    const jpg = async (name, ...c) => ({ name, mimeType: 'image/jpeg', buffer: await jpgBytes(...(c.length ? c : ['#BFD9EE', '#EFE6D2', '#9A4F3F'])) });
    // Ana: a buyer with two goals; a buyer goal with nobody yet; Owen: a seller; Cam: a buyer whose first photo comes from the Leads list;
    // Bea Twin twice (the second may be the same person)
    const a1 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Mosgiel, 3 bedrooms or more', name: 'Ana Sample', phone: '021 555 0201' } }); const ana = a1.person.contact_id;
    const a2 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Saint Clair, near the beach', contact_id: ana } });
    const n1 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Roslyn, a view' } });
    const o1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '8 Invented Street, Mosgiel, Dunedin', name: 'Owen Solo' } });
    const c1 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Opoho, a garden', name: 'Cam Buyer' } }); const cam = c1.person.contact_id;
    const b1 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Maori Hill', name: 'Bea Twin' } }); const bea = b1.person.contact_id;
    const b2 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Glenleith', name: 'Bea Twin' } }); const dup = b2.person.contact_id;
    expect(okIds([ana, cam, bea, dup]) && dup !== bea && (b2.person.doubt_contact === bea), `set-up: people made, the second Bea waits on "Same person?" (${JSON.stringify(b2.person)})`);
    const pO1 = (await rpc('agent_lead_get', { p_id: o1.id })).property.id;

    // 1. a buyer goal: the strip under the heading, filed with the person to connect with first, and the fold at the foot
    await nav('leads/' + a1.id);
    expect(!!(await p.$('#ldStrip [data-repo-in="camera"][capture]')) && !!(await p.$('#ldStrip [data-repo-in="files"]')) && !!(await p.$('#ldRepo #repo [data-repo-in="shot"]')), 'buyer: the strip has Add photo and Add document, the fold a screenshot of the post');
    expect(await p.evaluate(() => { const s = document.querySelector('#ldStrip'), sub = document.querySelector('#ldPage .ld-sub'), work = document.querySelector('#ldWork'), f = document.querySelector('#ldRepo'), seen = document.querySelector('#ldSeen');
      return !!s && sub.compareDocumentPosition(s) === 4 && s.compareDocumentPosition(work) === 4 && !!f && seen.compareDocumentPosition(f) === 4 && !f.open; }), 'buyer: the strip under the heading, the fold below the sighting and closed');
    expect(/^No photos or documents yet · Filed with Ana, as a buyer has no place · Only you see these/.test((await strip()).line), 'buyer: an empty strip says so, and whom files go with: ' + (await strip()).line);
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('back.jpg', '#C9DDF0', '#F3EFE8', '#6E4B3A')]); await waitN('contact_id', ana, 1); await settle();
    expect(/^1 photo · Filed with Ana, as a buyer has no place · Only you see these/.test((await strip()).line), 'buyer: "1 photo": ' + (await strip()).line);
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('front.jpg')]); await waitN('contact_id', ana, 2); await settle();
    const s2 = await strip();
    expect(/^2 photos · Filed with Ana, as a buyer has no place · Only you see these · See all$/.test(s2.line) && s2.fold === '2', 'buyer: the approved count line "2 photos · Filed with Ana, as a buyer has no place · Only you see these": ' + JSON.stringify(s2));
    let dA = await docsC(ana);
    const photoOld = dA[0], photoNew = dA[1];
    expect(s2.tiles.length === 2 && s2.tiles[0].doc === photoNew.id && s2.tiles[0].first && s2.tiles[0].on && s2.tiles.filter(t => t.on).length === 1, 'buyer: the newest photo is first and On the card: ' + JSON.stringify(s2.tiles));
    await snap('1-buyer-goal-strip', null, 0);
    await p.setInputFiles('#ldStrip [data-repo-in="files"]', [{ name: 'Wish list.pdf', mimeType: 'application/pdf', buffer: pdf }]); await waitN('contact_id', ana, 3); await settle();
    expect(/^2 photos, 1 document · Filed with Ana/.test((await strip()).line), 'buyer: "2 photos, 1 document": ' + (await strip()).line);
    await p.click('#ldRepo > summary'); await wait(p, 300);
    await p.setInputFiles('#ldRepo [data-repo-in="shot"]', [await jpg('post.jpg', '#fff', '#C9D3E0', '#5B6573')]); await waitN('contact_id', ana, 4); await settle();
    dA = await docsC(ana);
    const docA = dA.find(x => x.kind === 'Other'), shotA = dA.find(x => x.kind === 'Post or listing screenshot');
    const pathOk = x => x.contact_id === ana && x.property_id == null && x.bucket === 'property-files' && x.source === 'uploaded' && !x.shared_at && !x.read_result && !x.inspection_id;
    expect(dA.length === 4 && dA.every(pathOk), 'buyer: four files with Ana, none on a property, none shared: ' + JSON.stringify(dA.map(x => [x.kind, x.contact_id === ana, x.property_id])));
    expect(dA.filter(x => x.kind === 'Photo').every(x => x.path === `people/${ana}/photos/${x.client_key}.jpg` && x.thumb_path === `people/${ana}/photos/${x.client_key}.thumb.jpg`), 'buyer: each photo under people/<person>/photos/<key>.jpg with its preview beside it');
    expect(!!docA && new RegExp(`^people/${ana}/docs/${docA.client_key}-Wish-list\\.pdf$`).test(docA.path) && !docA.thumb_path, 'buyer: Add document files a plain document under people/<person>/docs: ' + (docA && docA.path));
    expect(!!shotA && shotA.path.startsWith(`people/${ana}/docs/${shotA.client_key}-`) && shotA.thumb_path === `people/${ana}/docs/${shotA.client_key}.thumb.jpg`, 'buyer: Screenshot of the post files as the post\'s screenshot under people/<person>/docs: ' + (shotA && shotA.path));
    expect(/^2 photos, 2 documents · Filed with Ana/.test((await strip()).line), 'buyer: the screenshot counts with the documents, as on a seller lead: ' + (await strip()).line);

    // 2. the fold: the card's picture first with "On the card", "Show on the card" on each other picture, no Share on a person's file
    let f = await fold();
    expect(f.length === 4 && f[0].doc === photoNew.id && f[0].on && !f[0].pick, 'fold: the card\'s picture is listed first with "On the card": ' + JSON.stringify(f));
    expect(f.filter(x => x.pick).map(x => x.doc).sort().join() === [photoOld.id, shotA.id].sort().join() && !f.find(x => x.doc === docA.id).pick, 'fold: "Show on the card" on the other photo and the screenshot, not the document');
    expect(f.every(x => !x.share) && !(await p.$('#ldRepo [data-rp-share]')) && !(await p.$('#ldRepo select#repoKind')) && !(await p.$('#ldRepo .repo-never')), 'fold: no Share, no kind list, nothing about sharing on a person\'s file');
    await p.click(`#repoSaved .repo-item[data-doc="${docA.id}"] [data-rp-edit]`); await wait(p, 300);
    const kinds = await p.$$eval(`#repoSaved .repo-item[data-doc="${docA.id}"] [data-re="kind"] option`, o => o.map(x => x.value));
    expect(kinds.join('|') === 'Photo|Post or listing screenshot|Other' && !(await p.$(`#repoSaved .repo-item[data-doc="${docA.id}"] [data-re="room"]`)), 'fold: a person\'s file offers only its three kinds and no room: ' + kinds.join('|'));
    await p.click(`#repoSaved .repo-item[data-doc="${docA.id}"] [data-re-cancel]`);
    await snap('2-buyer-fold-show-on-card', '#repoSaved', 60);

    // 3. picking the card picture on a buyer goal: the screenshot; the strip, the fold and the database follow
    await p.click(`#repoSaved .repo-item[data-doc="${shotA.id}"] [data-rp-card]`); await wait(p, 1000);
    let d = await db();
    expect(d.leads.find(l => l.id === a1.id).card_doc_id === shotA.id && !d.leads.find(l => l.id === a2.id).card_doc_id, 'pick: the goal holds the screenshot, the other goal nothing');
    f = await fold(); let s = await strip();
    expect(f[0].doc === shotA.id && f[0].on && f.filter(x => x.on).length === 1 && f.find(x => x.doc === photoNew.id).pick, 'pick: the fold lists the screenshot first, "On the card"; the newest photo can be picked again: ' + JSON.stringify(f));
    expect(s.tiles[0].doc === shotA.id && s.tiles[0].first && s.tiles[0].on && s.tiles.filter(x => x.on).length === 1, 'pick: the strip shows the screenshot first, "On the card": ' + JSON.stringify(s.tiles));
    // with no signal "Show on the card" says so and nothing changes
    await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await ctx.setOffline(true); await wait(p, 300);
    await p.click(`#repoSaved .repo-item[data-doc="${photoOld.id}"] [data-rp-card]`); await wait(p, 600);
    const offMsg = await p.evaluate(() => document.body.textContent.includes('This needs signal. Nothing has changed.'));
    await ctx.setOffline(false); await p.evaluate(() => { localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); }); await wait(p, 400);
    expect(offMsg && (await db()).leads.find(l => l.id === a1.id).card_doc_id === shotA.id && (await fold())[0].doc === shotA.id, 'pick: with no signal it says so plainly and changes nothing');

    // 4. Ana's second goal shows the same files, with its own pick
    await nav('leads/' + a2.id);
    s = await strip();
    expect(s.tiles[0].doc === photoNew.id && s.tiles[0].on && /^2 photos, 2 documents · Filed with Ana/.test(s.line), 'second goal: the same files, the newest photo on its card (no pick yet): ' + JSON.stringify(s));
    await p.click('#ldRepo > summary'); await wait(p, 300);
    await p.click(`#repoSaved .repo-item[data-doc="${photoOld.id}"] [data-rp-card]`); await wait(p, 1000);
    d = await db();
    expect(d.leads.find(l => l.id === a2.id).card_doc_id === photoOld.id && d.leads.find(l => l.id === a1.id).card_doc_id === shotA.id, 'second goal: its own pick, the first goal\'s unchanged');

    // 5. the Leads list: each buyer goal shows its own card picture; a buyer goal with no person keeps the space
    await nav('leads');
    await p.waitForFunction(() => [...document.querySelectorAll('#ldRows img.ld-pic')].filter(i => i.getAttribute('src')).length >= 2, null, { timeout: 8000 }).catch(() => null);
    const li = id => `#ldRows .ld-goals > li[data-lead="${id}"]`;
    const listPic = async id => p.evaluate(sel => { const l = document.querySelector(sel), i = l && l.querySelector('img.ld-pic'); return { doc: i ? i.dataset.doc : '', img: !!(i && i.getAttribute('src')), cam: !!(l && l.querySelector('[data-ldcam]')), gap: !!(l && l.querySelector('.ld-pic.gap')) }; }, li(id));
    let L1 = await listPic(a1.id), L2 = await listPic(a2.id), LN = await listPic(n1.id), LC = await listPic(c1.id);
    expect(L1.img && L1.doc === shotA.id && L2.img && L2.doc === photoOld.id, `list: each of Ana's goals shows its own pick (${JSON.stringify([L1, L2])})`);
    expect(LN.gap && !LN.cam && !LN.img, 'list: the buyer goal with no person keeps the space, with no camera');
    expect(LC.cam && !LC.img && !!(await p.$(`${li(c1.id)} label.ld-pic.none[data-ldpic="c:${cam}"] input[data-ldcam="c:${cam}"][capture]`)), 'list: a buyer goal with a person and no picture has the camera square');
    // the camera square on a buyer goal files the photo with that person
    await p.setInputFiles(`${li(c1.id)} [data-ldcam]`, [await jpg('IMG_0002.jpg', '#D5E4EC', '#DDE5DA', '#4F5B66')]); await waitN('contact_id', cam, 1);
    const dc = await docsC(cam);
    expect(dc.length === 1 && dc[0].kind === 'Photo' && dc[0].property_id == null && dc[0].path === `people/${cam}/photos/${dc[0].client_key}.jpg`, 'list: the camera square files a photo with the buyer: ' + JSON.stringify(dc.map(x => [x.kind, x.path])));
    expect(await p.evaluate(sel => { const i = document.querySelector(sel + ' img.ld-pic'); return !!i && !!i.getAttribute('src') && !document.querySelector(sel + ' [data-ldcam]'); }, li(c1.id)), 'list: the picture replaces the square');
    await wait(p, 3500);   // the toast from the last pick goes first
    await snap('3-leads-list-buyer-pictures', `#ldRows li[data-person="${ana}"]`, 230);

    // 6. a removed picked picture: the card falls back to the newest photo
    await nav('leads/' + a2.id);
    await p.click('#ldRepo > summary'); await wait(p, 300);
    await p.click(`#repoSaved .repo-item[data-doc="${photoOld.id}"] [data-rp-archive]`); await wait(p, 1200);
    s = await strip();
    expect(s.tiles[0].doc === photoNew.id && s.tiles[0].on, 'removed pick: the strip falls back to the newest photo: ' + JSON.stringify(s.tiles));
    expect((await fold())[0].doc === photoNew.id && (await fold())[0].on, 'removed pick: so does the fold');
    await nav('leads');
    await p.waitForFunction(id => { const i = document.querySelector(`#ldRows li[data-lead="${id}"] img.ld-pic`); return !!i && !!i.getAttribute('src'); }, a2.id, { timeout: 8000 }).catch(() => null);
    L2 = await listPic(a2.id);
    expect(L2.doc === photoNew.id, 'removed pick: the Leads list falls back too: ' + JSON.stringify(L2));

    // 7. a photo taken with no signal on a buyer goal waits on the phone, with the person, and files itself with them later
    await nav('leads/' + a1.id);
    const before = (await docsC(ana)).length;
    await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await ctx.setOffline(true); await wait(p, 300);
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('no-signal.jpg', '#E8D7C9', '#F3EFE8', '#5B4A3A')]); await wait(p, 1500);
    s = await strip();
    const q = await p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-repo', 1); r.onsuccess = () => { const g = r.result.transaction('queue', 'readonly').objectStore('queue').getAll(); g.onsuccess = () => res(g.result.map(x => ({ cid: x.cid, pid: x.pid, state: x.state, path: x.path }))); g.onerror = () => res([]); }; r.onerror = () => res([]); }));
    expect((await docsC(ana)).length === before && s.tiles.some(t => /Waiting for signal/.test(t.wait)) && /1 still on this phone/.test(s.line), 'no signal: nothing filed, the strip shows it waiting on this phone: ' + JSON.stringify(s));
    expect(q.length === 1 && q[0].cid === ana && !q[0].pid && q[0].path.startsWith(`people/${ana}/photos/`), 'no signal: the phone keeps it with the person: ' + JSON.stringify(q));
    await ctx.setOffline(false); await p.evaluate(() => { localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); });
    await waitN('contact_id', ana, before + 1); await settle();
    const late = (await docsC(ana)).filter(x => !x.archived_at).pop();
    expect((await docsC(ana)).length === before + 1 && late.kind === 'Photo' && late.contact_id === ana && late.property_id == null && late.path === q[0].path, 'signal back: it files itself with the person');
    s = await strip();
    expect(!s.tiles.some(t => t.wait) && s.tiles[0].doc === shotA.id && s.tiles[0].on, 'signal back: nothing waiting; the picked screenshot stays on the card');

    // 8. a buyer goal with nobody yet: no uploader, one line that opens "Add the person to connect with"
    await nav('leads/' + n1.id);
    expect(!(await p.$('#ldStrip')) && !(await p.$('#ldRepo')) && !(await p.$('[data-repo-in]')), 'no person: no strip, no fold, no uploader');
    expect((await p.textContent('#ldNoWho')).trim() === 'Add who this is to file photos and documents here', 'no person: the one line asks who it is');
    expect(await p.evaluate(() => { const s = document.querySelector('#ldNoWho'), sub = document.querySelector('#ldPage .ld-sub'); return sub.compareDocumentPosition(s) === 4; }), 'no person: the line sits in the strip\'s place, under the heading');
    await snap('5-buyer-no-person-line', null, 0);
    await p.click('#ldNoWhoGo'); await wait(p, 400);
    expect(await p.evaluate(() => document.querySelector('#ldAddP').open && /Add the person to connect with/.test(document.querySelector('#ldAddP > summary').textContent)), 'no person: the line opens "Add the person to connect with"');

    // 9. the person page: a compact fold with their files, Add photo and Add document, and no "Show on the card"
    await nav('people/' + ana);
    const live = (await docsC(ana)).filter(x => !x.archived_at);
    expect(!!(await p.$('#ppPage #ldRepo')) && (await p.textContent('#ldRepoN')).trim() === String(live.length) && !(await p.evaluate(() => document.querySelector('#ldRepo').open)), 'person: a closed fold, its count the files with them: ' + live.length);
    await p.click('#ldRepo > summary'); await wait(p, 400);
    const pf = await fold();
    expect(pf.length === live.length && pf.every(x => !x.pick && !x.on && !x.share), 'person: their files listed, with no "Show on the card" and no Share');
    expect(/Add photo/.test(await p.textContent('#ldRepo label:has([data-repo-in="camera"])')) && /Add document/.test(await p.textContent('#ldRepo label:has([data-repo-in="files"])')), 'person: Add photo and Add document');
    await p.setInputFiles('#ldRepo [data-repo-in="files"]', [{ name: 'Pre-approval.pdf', mimeType: 'application/pdf', buffer: pdf }]); await waitN('contact_id', ana, live.length + 2);
    await p.waitForFunction(n => document.querySelectorAll('#repoSaved .repo-item').length >= n, live.length + 1, { timeout: 8000 }).catch(() => null);
    const pd = (await docsC(ana)).pop();
    expect(pd.kind === 'Other' && pd.contact_id === ana && pd.path.startsWith(`people/${ana}/docs/`) && (await p.$$('#repoSaved .repo-item')).length === live.length + 1 && (await p.textContent('#ldRepoN')).trim() === String(live.length + 1), 'person: a document added here is filed with them and listed');
    await snap('4-person-page-fold', '#repoSaved', 260);

    // 10. picking on a seller goal: the place's pictures; the Leads list shows the pick
    await nav('leads/' + o1.id);
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('o-front.jpg'), await jpg('o-back.jpg', '#C9DDF0', '#F3EFE8', '#6E4B3A')]); await waitN('property_id', pO1, 2); await settle();
    await p.waitForFunction(() => document.querySelectorAll('#ldPics button.ld-ptile').length === 2, null, { timeout: 8000 }).catch(() => null);
    const dO = await docsP(pO1), oOld = dO[0], oNew = dO[1];
    expect((await strip()).tiles[0].doc === oNew.id, 'seller: the newest photo on the card before a pick');
    await p.click('#ldRepo > summary'); await wait(p, 300);
    const tag = id => p.$eval(`#repoPhotos [data-ord="${id}"] .ord-pic`, e => /On the card/.test(e.textContent));   // 082: a place's photos are tiles; the dots open one photo's own buttons
    const tagNew = await tag(oNew.id); await p.click(`#repoPhotos [data-ord-more="${oNew.id}"]`); await wait(p, 200); const onNew = !!(await p.$('#repoOne .ld-oncard')) && !(await p.$('#repoOne [data-rp-card]'));
    await p.click(`#repoPhotos [data-ord-more="${oOld.id}"]`); await wait(p, 200);
    expect(tagNew && onNew && !(await tag(oOld.id)) && !!(await p.$(`#repoSaved .repo-item[data-doc="${oOld.id}"] [data-rp-card]`)) && !!(await p.$('#repoSaved [data-rp-share]')), 'seller: "On the card" and "Show on the card" in the fold; a place\'s photo can still be shared');
    await p.click(`#repoSaved .repo-item[data-doc="${oOld.id}"] [data-rp-card]`); await wait(p, 1000);
    s = await strip(); f = await fold();
    expect((await db()).leads.find(l => l.id === o1.id).card_doc_id === oOld.id && s.tiles[0].doc === oOld.id && s.tiles[0].on && f.length === 1 && f[0].doc === oOld.id && f[0].on && (await tag(oOld.id)) && !(await tag(oNew.id)), 'seller: the pick is first and On the card in the strip and the fold');
    await nav('leads');
    await p.waitForFunction(id => { const i = document.querySelector(`#ldRows li[data-lead="${id}"] img.ld-pic`); return !!i && !!i.getAttribute('src'); }, o1.id, { timeout: 8000 }).catch(() => null);
    expect((await listPic(o1.id)).doc === oOld.id, 'seller: the Leads list shows the pick');

    // 11. "Same person": the duplicate's photo comes across to the kept person, kept where it was stored
    await nav('leads/' + b2.id);
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('twin.jpg', '#D9E6D0', '#F0EBE0', '#7A5A44')]); await waitN('contact_id', dup, 1);
    const tw = (await docsC(dup))[0];
    expect(!!tw && tw.path.startsWith(`people/${dup}/photos/`), 'same person: the photo is filed with the record just saved');
    await p.click('#ldGoalPeople [data-dsame]'); await wait(p, 1500);
    d = await db();
    const moved = d.property_documents.find(x => x.id === tw.id);
    expect(moved.contact_id === bea && moved.path === tw.path && !d.property_documents.some(x => x.contact_id === dup) && !!d.crm_contacts.find(c => c.id === dup).archived_at, 'same person: the file is the kept person\'s now, stored where it was');
    expect(d.property_document_events.some(e => e.document_id === tw.id && e.kind === 'changed' && e.contact_id === bea && e.detail.person && e.detail.person.from === dup && e.detail.person.to === bea), 'same person: the store\'s record says who it moved from and to');
    await nav('leads/' + b1.id);
    expect((await strip()).tiles.some(t => t.doc === tw.id), 'same person: Bea\'s other goal shows the photo');

    // 12. what a person's file can never be (the database refuses, as 063's guard does)
    const ref = async (name, args) => (await call(name, args)).err || '';
    expect(/never shared/.test(await ref('agent_repo_share', { p_id: photoNew.id, p_on: true })), 'refused: sharing a person\'s file');
    expect(!!(await ref('agent_repo_set', { p_id: docA.id, p_patch: { kind: 'LIM report' } })), 'refused: a person\'s file becoming a LIM');
    expect(!!(await p.evaluate(async id => { const r = await window.supabase.createClient('x', 'y').from('property_documents').update({ shared_at: new Date().toISOString() }).eq('id', id); return r.error && r.error.message; }, photoNew.id)), 'refused: sharing by a direct write');
    expect(!!(await p.evaluate(async ([id, c]) => { const r = await window.supabase.createClient('x', 'y').from('property_documents').update({ contact_id: c }).eq('id', id); return r.error && r.error.message; }, [photoNew.id, cam])), 'refused: moving a person\'s file to another person by a direct write');
    // (after the first review of 063) the plain words for each key already used
    expect(/^That item is filed with a person$/.test(await ref('agent_repo_add', { p_property: pO1, p_item: { key: photoNew.client_key, kind: 'Photo' } })), 'refused: a person\'s key sent for a property ("That item is filed with a person")');
    expect(/^That item is filed on another property$/.test(await ref('agent_repo_add', { p_property: 'P1', p_item: { key: oOld.client_key, kind: 'Photo' } })), 'refused: another property\'s key ("That item is filed on another property")');
    expect(/^That item is filed with another person$/.test(await ref('agent_repo_add_person', { p_contact: cam, p_item: { key: photoNew.client_key, kind: 'Photo' } })), 'refused: Ana\'s key sent for Cam ("That item is filed with another person")');
    const again = await call('agent_repo_add_person', { p_contact: ana, p_item: { key: photoNew.client_key, kind: 'Photo' } });
    const viaDup = await call('agent_repo_add_person', { p_contact: dup, p_item: { key: tw.client_key, kind: 'Photo' } });
    expect(!again.err && again.data.id === photoNew.id && again.data.existing && !viaDup.err && viaDup.data.id === tw.id && viaDup.data.existing, 'the same person again, or the record since joined to the file\'s person: the same row, existing: ' + JSON.stringify([again, viaDup]));
    // a person's file sits exactly at people/<person>/photos|docs/<name>, and is never deleted
    const ins = await p.evaluate(async ([c, k]) => { const s = window.supabase.createClient('x', 'y'), base = { contact_id: c, kind: 'Photo', name: 'x.jpg', bucket: 'property-files', source: 'uploaded' };
      const a = await s.from('property_documents').insert(Object.assign({ path: `people/${c}/elsewhere/${k}.jpg` }, base)), b2 = await s.from('property_documents').insert(Object.assign({ path: `people/${c}/photos/../${k}.jpg` }, base)), c2 = await s.from('property_documents').insert(Object.assign({ path: `people/${c}/photos/a b.jpg` }, base));
      const d2 = await s.from('property_documents').insert(Object.assign({}, base, { kind: 'Other', path: `people/${c}/docs/..` })), e2 = await s.from('property_documents').insert(Object.assign({}, base, { kind: 'Other', path: `people/${c}/docs/.` }));
      return [a, b2, c2, d2, e2].map(r => r.error ? r.error.message : 'ALLOWED'); }, [ana, 'bbbbbbbb-0000-4000-8000-00000000000a']);
    expect(ins.every(m => /own person's folder/.test(m)), 'refused: a person\'s file outside photos or docs, in a folder below, a name with a space, or named just "." or "..": ' + ins.join(' | '));
    const del = await p.evaluate(async id => { const r = await window.supabase.createClient('x', 'y').from('property_documents').delete().eq('id', id); return r.error ? r.error.message : 'DELETED'; }, docA.id);
    expect(del === "A person's photos and documents are kept. Remove one with Remove, which archives it", 'refused: deleting a person\'s file, in its own words: ' + del);
    expect(/filed on a property/.test(await ref('agent_repo_add_person', { p_contact: ana, p_item: { key: oOld.client_key, kind: 'Photo' } })), 'refused: a property\'s key sent for a person');
    expect(/Picture not found|not on this goal|photo or a screenshot/.test(await ref('agent_lead_card', { p_id: o1.id, p_doc: photoNew.id })) && /photo or a screenshot/.test(await ref('agent_lead_card', { p_id: a1.id, p_doc: docA.id })), 'refused: a seller goal picking a person\'s picture, a document as a card');

    // 13. a pick that no longer fits the goal: agent_leads reads it as none; the page and the list fall back to the newest
    await rpc('agent_lead_people_add', { p_id: a1.id, p: { contact_id: cam, part: 'co_buyer' } });
    await rpc('agent_lead_card', { p_id: a1.id, p_doc: dc[0].id });
    const cardOf = async id => ((await rpc('agent_leads', {})) || []).find(l => l.id === id).card_doc_id;
    expect((await cardOf(a1.id)) === dc[0].id, 'fits: a co-buyer\'s photo can be the goal\'s card');
    await rpc('agent_lead_people_set', { p_id: a1.id, p_contact: cam, p: { remove: true } });
    expect((await cardOf(a1.id)) === null && (await rpc('agent_lead_get', { p_id: a1.id })).card_doc_id === dc[0].id, 'fits: their person off the goal, agent_leads reads no pick (agent_lead_get keeps the column)');
    expect((await cardOf(a2.id)) === null, 'fits: a removed pick reads as none on agent_leads');
    await nav('leads/' + a1.id);
    const newestA = (await docsC(ana)).filter(x => !x.archived_at && x.kind === 'Photo' && x.thumb_path).pop();
    s = await strip();
    expect(!s.tiles.some(t => t.doc === dc[0].id) && s.tiles[0].doc === newestA.id && s.tiles[0].on, 'fits: the page treats the stale pick as none and shows the newest photo: ' + JSON.stringify(s.tiles));
    await nav('leads');
    await p.waitForFunction(id => { const i = document.querySelector(`#ldRows li[data-lead="${id}"] img.ld-pic`); return !!i && !!i.getAttribute('src'); }, a1.id, { timeout: 8000 }).catch(() => null);
    expect((await listPic(a1.id)).doc === newestA.id, 'fits: the Leads list shows the newest photo too');

    // 14. (second review) a document whose name has two dots in a row files and lists
    await nav('people/' + ana);
    const nA = (await docsC(ana)).length;
    await p.click('#ldRepo > summary'); await wait(p, 300);
    await p.setInputFiles('#ldRepo [data-repo-in="files"]', [{ name: 'Offer..notes.pdf', mimeType: 'application/pdf', buffer: pdf }]); await waitN('contact_id', ana, nA + 1);
    const dots = (await docsC(ana)).pop();
    await p.waitForFunction(id => !!document.querySelector(`#repoSaved .repo-item[data-doc="${id}"]`), dots && dots.id, { timeout: 8000 }).catch(() => null);
    expect((await docsC(ana)).length === nA + 1 && dots.kind === 'Other' && new RegExp(`^people/${ana}/docs/${dots.client_key}-Offer\\.\\.notes\\.pdf$`).test(dots.path) && !!(await p.$(`#repoSaved .repo-item[data-doc="${dots.id}"]`)), '"Offer..notes.pdf" files with the person and is listed: ' + (dots && dots.path));
    const q2 = await p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-repo', 1); r.onsuccess = () => { const g = r.result.transaction('queue', 'readonly').objectStore('queue').getAll(); g.onsuccess = () => res(g.result.filter(x => x.state !== 'saved').length); g.onerror = () => res(-1); }; r.onerror = () => res(-1); }));
    expect(q2 === 0, 'nothing left waiting on the phone');

    // 15. (second review) the property file, reached by a tap from a buyer goal, a person page or a seller goal, draws exactly as it
    // did before part 2: every folder and item, no "On the card", no "Show on the card"; and back on the buyer goal, only the person's files
    const pfile = () => p.evaluate(() => ({ items: [...document.querySelectorAll('#repoSaved .repo-item, #repoPhotos .ord-tile')].map(x => x.dataset.doc || x.dataset.ord).sort(), folders: [...document.querySelectorAll('#repoSaved .repo-folder')].map(x => x.dataset.folder).sort(),
      oncard: document.querySelectorAll('.ld-oncard, .repo-item.on-card, #repoPhotos .ord-ok').length, pick: document.querySelectorAll('[data-rp-card]').length, share: document.querySelectorAll('#repoSaved [data-rp-share], #repoPhotos [data-ord-more]').length, kindSel: !!document.querySelector('select#repoKind'),
      take: /Take photos/.test((document.querySelector('#repo label:has([data-repo-in="camera"])') || {}).textContent || ''), shot: !!document.querySelector('#repo [data-repo-in="shot"]') }));
    await go('properties/P1', 2000); const fresh = await pfile();
    expect(fresh.items.join() === [P1PH, P1LIM].sort().join() && fresh.folders.join() === 'council,photos' && !fresh.oncard && !fresh.pick && fresh.share === 2 && fresh.kindSel && fresh.take && !fresh.shot, 'property file (fresh): its photo and LIM in their folders, shareable, the kind list, no card marks: ' + JSON.stringify(fresh));
    for (const [nm, from] of [['a buyer goal', 'leads/' + a1.id], ['a person page', 'people/' + ana], ['a seller goal', 'leads/' + o1.id]]) {
      await nav(from, 1800); await nav('properties/P1', 2000);
      const got = await pfile();
      expect(JSON.stringify(got) === JSON.stringify(fresh), `property file after ${nm}: drawn exactly as fresh: ` + JSON.stringify(got));
      if (nm === 'a buyer goal') { await p.evaluate(() => { let e = document.querySelector('#repo'); while (e) { if (e.tagName === 'DETAILS') e.open = true; e = e.parentElement; } }); await wait(p, 300); await snap('6-property-file-after-buyer-goal', '#repoSaved', 140); }
    }
    await nav('leads/' + a1.id, 1800);
    const back = (await p.$$eval('#repoSaved .repo-item', x => x.map(y => y.dataset.doc))).sort(), anaLive = (await docsC(ana)).filter(x => !x.archived_at).map(x => x.id).sort();
    expect(back.join() === anaLive.join() && !back.includes(P1PH) && !back.includes(P1LIM), 'property file then buyer goal: only the person\'s files: ' + back.length + ' of ' + anaLive.length);
    expect(!(await sideways()), 'no sideways scroll');
    await ctx.close();
  }
  await b.close();
  out.dir = OUT;
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(0); });
function okIds(a) { return a.every(x => /^[0-9a-f-]{36}$/.test(String(x || ''))); }
