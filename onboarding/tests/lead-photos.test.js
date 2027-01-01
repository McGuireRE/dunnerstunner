// Lead photos, part 1 (Tim, 9 December 2026: "A lead needs to have images and documents filed against it, and should have an image on
// the card. Use existing upload machinery"; look approved 11 December 2026, with a goal's due step in bold body colour, not the
// highlight colour). Page only: the Leads list shows a picture beside each goal (the newest photo on the lead's place, or a camera
// square that takes one), and a seller lead has a picture strip with Add photo and Add document at the top. Everything is filed by the
// one photos and documents uploader onto the lead's place; no second uploader, nothing new stored.
// At 390 x 844, light and dark, against the mock database with invented people only. Pictures go to /tmp/shots-lead-photos (or SHOTS_DIR).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const pdf = fs.readFileSync(path.join(__dirname, 'files', 'LIM.pdf'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const OUT = process.env.SHOTS_DIR || '/tmp/shots-lead-photos'; const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' })], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [],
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
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    const rpc = async (name, args) => { const r = await p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]); if (r.err) errs.push(scheme + ' ' + name + ': ' + r.err); return r.data || {}; };
    const go = async (a, ms) => { await p.goto(PB + a); await wait(p, ms || 1200); };
    // moving between pages as a tap on a portal link does (no reload): the mock keeps stored files in the page's own memory
    const nav = async (a, ms) => { await p.evaluate(a => { const l = document.createElement('a'); l.href = '/portal/' + a; l.dataset.plink = a; l.textContent = 'x'; document.body.appendChild(l); l.click(); l.remove(); }, a); await wait(p, ms || 1500); };
    const docs = pid => p.evaluate(pid => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).filter(d => d.property_id === pid), pid);
    const waitDocs = async (pid, n) => { try { await p.waitForFunction(([pid, n]) => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).filter(d => d.property_id === pid).length >= n, [pid, n], { timeout: 15000 }); } catch (_) { } await wait(p, 900); };
    const sideways = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
    const snap = async (name, sel, pad) => {
      await p.addStyleTag({ content: '#pNav{display:none !important}' });
      expect(!(await sideways()), `${name}: sideways scroll`);
      await p.evaluate(([s, pd]) => { const e = s ? document.querySelector(s) : null; window.scrollTo(0, e ? Math.max(0, e.getBoundingClientRect().top + window.scrollY - pd) : 0); }, [sel || '', pad || 130]); await wait(p, 250);
      await p.screenshot({ path: path.join(OUT, `${name}-${scheme}.png`) });
    };
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mreLeadsView', '{"view":"list"}'); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seed(), AGENT]);
    await go('leads');
    // a drawn picture (never a real place), made in the page so the uploader has real JPEG bytes to shrink and fingerprint
    const jpgBytes = async (sky, wall, roof) => Buffer.from(await p.evaluate(async ([sky, wall, roof]) => { const c = document.createElement('canvas'); c.width = 1200; c.height = 900; const g = c.getContext('2d');
      g.fillStyle = sky; g.fillRect(0, 0, 1200, 560); g.fillStyle = '#7FA868'; g.fillRect(0, 560, 1200, 340); g.fillStyle = wall; g.fillRect(300, 330, 600, 330);
      g.fillStyle = roof; g.beginPath(); g.moveTo(250, 340); g.lineTo(600, 150); g.lineTo(950, 340); g.fill(); g.fillStyle = '#3B4A5A'; g.fillRect(560, 470, 90, 190);
      const bl = await new Promise(r => c.toBlob(r, 'image/jpeg', 0.85)); return Array.from(new Uint8Array(await bl.arrayBuffer())); }, [sky, wall, roof]));
    const jpg = async (name, ...c) => ({ name, mimeType: 'image/jpeg', buffer: await jpgBytes(...(c.length ? c : ['#BFD9EE', '#EFE6D2', '#9A4F3F'])) });
    const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
    // Mary: two places, one with a step due today; Owen: one place; Ana: a buyer (no place); a place with no owner known
    const m1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '12 Sample Road, Brighton, Dunedin', name: 'Mary Sample', phone: '021 555 0101' } }); const mary = m1.person.contact_id;
    await rpc('agent_lead_step', { p_id: m1.id, p: { title: 'Call Mary about number 12', due_on: today } });
    const m2 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '14 Sample Road, Brighton, Dunedin', contact_id: mary } });
    const o1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '8 Invented Street, Mosgiel, Dunedin', name: 'Owen Solo' } });
    await rpc('agent_lead_step', { p_id: o1.id, p: { title: 'Knock on the door', due_on: '2030-12-15' } });
    const a2 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Mosgiel, 3 bedrooms or more', name: 'Ana Sample' } });
    const n1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '3 Solo Street, Kenmure, Dunedin' } });
    const pidOf = async id => (await rpc('agent_lead_get', { p_id: id })).property.id;
    const pM1 = await pidOf(m1.id), pM2 = await pidOf(m2.id), pO1 = await pidOf(o1.id), pN1 = await pidOf(n1.id);

    // 1. the Leads list before any picture: a camera square on every goal with a place, a level space on the buyer's, and the due
    // step in bold in the body colour (Tim, 11 December 2026: the highlight colour was "too intense")
    await go('leads');
    const li = id => `#ldRows .ld-goals > li[data-lead="${id}"]`;
    for (const [nm, id, pid] of [['Mary 12', m1.id, pM1], ['Mary 14', m2.id, pM2], ['Owen', o1.id, pO1], ['no owner', n1.id, pN1]])
      expect(!!(await p.$(`${li(id)} label.ld-pic.none[data-ldpic="${pid}"] input[data-ldcam="${pid}"][capture]`)), `list: ${nm} has a camera square for its own place`);
    // (part 2 changes this) a buyer's goal with a person has a camera square that files with that person (lead-photos-2.test.js goes on)
    expect(!!(await p.$(`${li(a2.id)} label.ld-pic.none[data-ldpic="c:${a2.person.contact_id}"] input[data-ldcam="c:${a2.person.contact_id}"]`)), 'list: the buyer goal has a camera square for its person (part 2)');
    expect(!!(await p.$(`${li(m1.id)} .ld-gtxt .ld-go`)) && !!(await p.$(`${li(m1.id)} .ld-gtxt .ld-step.due`)), 'list: the goal still has its link and its step line');
    const col = await p.evaluate(sel => { const cs = e => getComputedStyle(e), due = document.querySelector(sel + ' .ld-step.due'), plain = document.querySelector('#ldList h1'), link = document.querySelector(sel + ' .ld-go');
      return { due: cs(due).color, weight: +cs(due).fontWeight, ink: cs(plain).color, link: cs(link).color }; }, li(m1.id));
    expect(col.due === col.ink && col.due !== col.link && col.weight >= 700, `list: a due step is bold in the body colour, not the link's (${JSON.stringify(col)})`);
    expect(!(await p.$(`${li(o1.id)} .ld-step.due`)), 'list: a step not yet due is not marked due');
    await snap('1-leads-list-no-pictures', '#ldRows', 236);

    // 2. the camera square: one photo goes through the one uploader onto that place, and its picture shows in the square at once
    await p.setInputFiles(`${li(m2.id)} [data-ldcam]`, [await jpg('IMG_0001.jpg', '#D5E4EC', '#DDE5DA', '#4F5B66')]);
    await waitDocs(pM2, 1);
    const d2 = await docs(pM2);
    expect(d2.length === 1 && d2[0].kind === 'Photo' && d2[0].source === 'uploaded' && !!d2[0].thumb_path && d2[0].bucket === 'property-files', `camera square: one Photo filed on Mary's second place (${JSON.stringify(d2.map(x => [x.kind, x.source, x.bucket]))})`);
    expect((await docs(pM1)).length === 0 && (await docs(pO1)).length === 0, 'camera square: nothing filed on any other place');
    expect(await p.evaluate(sel => { const i = document.querySelector(sel + ' img.ld-pic'); return !!i && !!i.getAttribute('src') && !document.querySelector(sel + ' [data-ldcam]'); }, li(m2.id)), 'camera square: the picture replaces the square');

    // 3. a seller lead: the strip under the heading, with Add photo and Add document; both file onto the lead's place
    await nav('properties/' + pO1);   // 105: a home's photos are on the home's one page
    expect(await p.evaluate(() => location.pathname.startsWith('/portal/properties/')) && !!(await p.$('#hmPage')), 'nav: a portal link opens the home without a reload');
    expect(!!(await p.$('#ldStrip [data-repo-in="camera"][capture]')) && !!(await p.$('#ldStrip [data-repo-in="files"]')), 'lead: the strip has Add photo and Add document');
    expect(await p.evaluate(() => { const s = document.querySelector('#ldStrip'), g = document.querySelector('#hmGoals'), r = document.querySelector('#ldRepo'); return !!s && g.compareDocumentPosition(s) === 4 && s.compareDocumentPosition(r) === 4; }), 'home: the strip leads the home\'s own facts and files, after its lead');
    expect(/No photos or documents yet/.test(await p.textContent('#ldStripN')) && (await p.$$('#ldPics .ld-ptile')).length === 0, 'lead: an empty strip says so');
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('front.jpg'), await jpg('back.jpg', '#C9DDF0', '#F3EFE8', '#6E4B3A')]); await waitDocs(pO1, 2);
    await p.setInputFiles('#ldStrip [data-repo-in="files"]', [{ name: 'LIM 2026.pdf', mimeType: 'application/pdf', buffer: pdf }]); await waitDocs(pO1, 3);
    const d3 = await docs(pO1);
    expect(d3.length === 3 && d3.filter(x => x.kind === 'Photo').length === 2 && d3.some(x => x.kind === 'LIM report') && d3.every(x => x.source === 'uploaded' && !x.shared_at), `lead: two photos and the LIM filed on the place, none shared (${JSON.stringify(d3.map(x => x.kind))})`);
    await p.waitForFunction(() => document.querySelectorAll('#ldPics button.ld-ptile').length === 3 && !document.querySelector('#ldPics [data-strip-wait]'), null, { timeout: 8000 }).catch(() => null);
    const strip = await p.evaluate(() => ({ tiles: [...document.querySelectorAll('#ldPics .ld-ptile')].map(t => ({ doc: t.dataset.stripDoc || '', first: t.classList.contains('first'), on: t.classList.contains('first'), img: !!(t.querySelector('img') && t.querySelector('img').getAttribute('src')), isDoc: t.classList.contains('doc'), text: t.textContent.trim() })),
      line: document.querySelector('#ldStripN').textContent, fold: document.querySelector('#ldRepoN').textContent }));
    const newestPhoto = d3.filter(x => x.kind === 'Photo').sort((a, b) => a.created_at < b.created_at ? 1 : -1)[0];
    expect(strip.tiles.length === 3 && strip.tiles[0].first && strip.tiles[0].on && strip.tiles[0].img && strip.tiles[0].doc === newestPhoto.id, `strip: the newest photo is first, the one on its tile (${JSON.stringify(strip.tiles)})`);
    expect(strip.tiles.filter(t => t.on).length === 1 && strip.tiles[1].img && !strip.tiles[1].isDoc && strip.tiles[2].isDoc && /LIM report/.test(strip.tiles[2].text), `strip: then the other photo, then the document by its kind (${JSON.stringify(strip.tiles.slice(1))})`);
    expect(/^2 photos, 1 document · Only you see these/.test(strip.line) && strip.fold === '3', `strip: the count line and the fold's count agree (${strip.line} / ${strip.fold})`);
    expect(await p.evaluate(() => document.querySelectorAll('#repoSaved .repo-item, #repoPhotos .ord-tile').length) === 3, 'lead: the fold below lists the same three records');
    await snap('2-seller-lead-strip', null, 0);
    // a picture opens in the shared photo viewer; a document opens as it does from the fold; See all opens the fold
    await p.click('#ldPics .ld-ptile.first'); await wait(p, 700);
    expect(await p.evaluate(() => { const l = document.querySelector('.lbx'); return !!l && !l.hidden && /1 of 2/.test(l.querySelector('.lbx-at').textContent); }), 'strip: a picture opens in the photo viewer with the lead\'s pictures');
    await p.keyboard.press('Escape'); await wait(p, 300);
    // opened again 7 minutes later, it asks for new links (one lasts 10): mockLinkAt says when each was made
    const clock = await p.evaluate(() => { localStorage.setItem('mockLinkAt', '1'); window.__now = Date.now; Date.now = () => window.__now() + 420000; return true; }); await p.click('#ldPics .ld-ptile.first'); await wait(p, 700);
    expect(clock && await p.evaluate(() => Date.now() - +(document.querySelector('.lbx-img').getAttribute('src').split('#at=')[1] || 0) < 60000), 'strip: the viewer opened again later uses new links');
    await p.keyboard.press('Escape'); await wait(p, 300); await p.evaluate(() => { localStorage.removeItem('mockLinkAt'); Date.now = window.__now; });
    expect(await p.evaluate(() => !document.querySelector('#ldRepo').open), 'lead: the fold starts closed');
    await p.click('#ldStripN [data-strip-more]'); await wait(p, 400);
    expect(await p.evaluate(() => document.querySelector('#ldRepo').open), 'strip: See all opens the fold');
    // removing the card's photo in the fold hands the card to the next one
    await p.click(`#repoPhotos [data-ord-more="${newestPhoto.id}"]`); await wait(p, 200); await p.click(`#repoSaved .repo-item[data-doc="${newestPhoto.id}"] [data-rp-archive]`); await wait(p, 1200);
    const after = await p.evaluate(() => ({ on: (document.querySelector('#ldPics .ld-ptile.first') || { dataset: {} }).dataset.stripDoc, n: document.querySelectorAll('#ldPics .ld-ptile').length, line: document.querySelector('#ldStripN').textContent }));
    expect(after.n === 2 && after.on && after.on !== newestPhoto.id && /^1 photo, 1 document/.test(after.line), `strip: a removed photo leaves it, and the next photo is on the card (${JSON.stringify(after)})`);
    // more than four: three tiles and a count that opens the fold
    await p.setInputFiles('#ldStrip [data-repo-in="camera"]', [await jpg('a.jpg'), await jpg('b.jpg', '#D5E4EC', '#DDE5DA', '#4F5B66'), await jpg('c.jpg', '#C9DDF0', '#F3EFE8', '#6E4B3A')]); await waitDocs(pO1, 6);
    await p.waitForFunction(() => !!document.querySelector('#ldPics .ld-ptile.more') && !document.querySelector('#ldPics [data-strip-wait]'), null, { timeout: 8000 }).catch(() => null);
    expect(await p.evaluate(() => { const t = [...document.querySelectorAll('#ldPics .ld-ptile')]; return t.length === 4 && t[3].classList.contains('more') && t[3].textContent.trim() === '+2'; }), 'strip: with five filed, three tiles and +2');
    expect(!(await sideways()), 'lead: no sideways scroll with a full strip');

    // 4. a screenshot of the post is the card's picture only until there is a photo
    await nav('properties/' + pM1);
    await p.click('#ldRepo > summary'); await wait(p, 300);
    await p.setInputFiles('#repo [data-repo-in="shot"]', [await jpg('post.jpg', '#fff', '#C9D3E0', '#5B6573')]); await waitDocs(pM1, 1);
    expect((await docs(pM1))[0].kind === 'Post or listing screenshot', 'lead: the screenshot is filed as the post\'s screenshot');
    await p.waitForFunction(() => !!document.querySelector('#ldPics button.ld-ptile.first'), null, { timeout: 8000 }).catch(() => null);
    expect(!!(await p.$('#ldPics button.ld-ptile.first')), 'strip: with no photo, the post\'s screenshot is on the card');

    // 5. back on the Leads list: each place shows its own newest picture; a place with none keeps its camera square
    await nav('leads');
    await p.waitForFunction(() => [...document.querySelectorAll('#ldRows img.ld-pic')].filter(i => i.getAttribute('src')).length >= 3, null, { timeout: 8000 }).catch(() => null);
    const list = await p.evaluate(ids => Object.fromEntries(Object.entries(ids).map(([k, id]) => { const l = document.querySelector(`#ldRows .ld-goals > li[data-lead="${id}"]`), i = l && l.querySelector('img.ld-pic'); return [k, { img: !!(i && i.getAttribute('src') && i.naturalWidth > 0), cam: !!(l && l.querySelector('[data-ldcam]')), gap: !!(l && l.querySelector('.ld-pic.gap')) }]; })), { m1: m1.id, m2: m2.id, o1: o1.id, a2: a2.id, n1: n1.id });
    expect(list.m1.img && list.m2.img && list.o1.img && !list.m1.cam && !list.o1.cam, `list: places with a picture show it and lose the square (${JSON.stringify(list)})`);
    expect(list.n1.cam && !list.n1.img && list.a2.cam && !list.a2.img, 'list: a place with no picture keeps its square; so does the buyer with no picture yet (part 2)');
    await snap('3-leads-list-pictures', '#ldRows', 236);

    // 6. a buyer lead with a person has the strip and the fold since part 2 (lead-photos-2.test.js tests them), and the property
    // file's own page is as it was
    await go('leads/' + a2.id, 1500);
    expect(!(await p.$('#ldStrip')) && !!(await p.$('#ppPage #ldRepo [data-repo-in="camera"]')), 'buyer: their files are the fold on their one page (105)');
    await go('properties/P1', 1500);
    expect(!(await p.$('#ldStrip')) && !!(await p.$('#pf-files')), 'property file: its Photos and documents tile is unchanged, with no lead strip');
    await ctx.close();
  }
  await b.close();
  out.dir = OUT;
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(0); });
