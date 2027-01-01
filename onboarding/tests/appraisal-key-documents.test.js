// Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"; migration 049, look 7), against the mock database
// with invented data only. Every appraisal and template starts with the two REA guides, the sample agency agreement and the marketing
// packages (a link). On the set-up screen Tim renames, moves (Up and Down), removes (never the REA guides, with a note saying why), adds
// back a standard one, adds a PDF from the property file, uploads a PDF (into the property file, through the one uploader) and adds a
// link (https only). The appraisal draws them with Download or Open; the vendor's opens are recorded for Tim ("Opened 2 Dec, 3:10pm") and
// Tim's own are not. Send freezes the list (look 7): a standard PDF by its versioned file, a PDF from the file by its path, sealed with the
// other files; the copy draws exactly as the live page did. A copy sealed before (look 6) has no section. 390 px, light and dark.
// Screenshots: tests/out/appraisal_key_docs_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '049_key_documents.sql'), 'utf8');
const guides = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'assets', 'guides', 'guides.json'), 'utf8'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000a7', P1 = '22222222-bbbb-4bbb-8bbb-0000000000c1';
const D1 = '55555555-eeee-4eee-8eee-0000000000d1', D2 = '55555555-eeee-4eee-8eee-0000000000d2', D3 = '55555555-eeee-4eee-8eee-0000000000d3';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const doc = (id, kind, title, mime, o) => Object.assign({ id, property_id: P1, kind, name: title + '.pdf', title, path: `properties/${P1}/docs/${id}-${title.replace(/\W+/g, '-')}.pdf`, source: 'uploaded', bucket: 'property-files',
  mime_type: mime, size_bytes: 2000, sha256: null, folder: null, archived_at: null, shared_at: null, created_at: now, updated_at: now }, o || {});
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: false };
const DOCS = [doc(D1, 'LIM report', 'RB LIM report', 'application/pdf'), doc(D2, 'Appraisal', 'RB private appraisal', 'application/pdf'), doc(D3, 'Floor plan', 'RB floor plan picture', 'image/jpeg')];
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Docs Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000k1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: DOCS.map(d => Object.assign({}, d)), property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Docs Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: Object.fromEntries(DOCS.map(d => [d.path, { size: 2000, mime: d.mime_type, bucket: 'property-files' }])),
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

(async () => {
  // ── the shared rules agree: the drawing's, the mock's and the database's (the standard titles and today's files) ──
  const A0 = (() => { const w = {}; new Function('window', fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8'))(w); return w.APPR; })();
  const std = A0.DOC_STD;
  expect(std.rea_agency.file === 'guides/' + guides.agency.file && std.rea_agency.version === guides.agency.version && std.rea_sale.file === 'guides/' + guides.sale_purchase.file && std.rea_sale.version === guides.sale_purchase.version,
    'the REA guides are the files guides.json lists today: ' + JSON.stringify([std.rea_agency, std.rea_sale]));
  expect(['rea_agency', 'rea_sale', 'sample_agreement'].every(k => fs.existsSync(path.join(__dirname, '..', 'assets', std[k].file))), 'each standard PDF is a file the site serves');
  expect(fs.readFileSync(path.join(ROOT, 'fn', 'pdfload.ts'), 'utf8').includes('"' + std.sample_agreement.file + '"'), 'the sample agreement is the same file the agreement PDFs are built on');
  expect(['rea_agency', 'rea_sale', 'sample_agreement', 'packages'].every(k => mig.includes(`"${k}":"${std[k].title}"`)) && mig.includes("'" + std.rea_agency.file + "'") && mig.includes("'" + std.rea_sale.file + "'") && mig.includes("'" + std.sample_agreement.file + "'") && mig.includes("'" + std.packages.url + "'"),
    'the database knows the same titles, files and address');
  // the drawing's clean and the mock's (the database's mirror) agree, case by case
  const cases = [undefined, null, [], [{ kind: 'std', std: 'packages', title: '  RB  p  ' }, { kind: 'link', id: 'l-abcd1234', url: 'https://example.com/x', title: 'RB link' }, { kind: 'link', id: 'l-abcd1234', url: 'https://example.com/y', title: 'RB repeat' },
    { kind: 'link', url: 'https://example.com/noid', title: 'RB no id' }, { kind: 'link', id: 'l-zz99', url: 'http://example.com/', title: 'RB http' }, { kind: 'file', doc: D1, title: 'RB file' }, { kind: 'file', doc: 'nope', title: 'RB bad' },
    { kind: 'std', std: 'rea_sale', title: 'x'.repeat(121) }, { kind: 'std', std: 'other' }, 'RB string']];
  const mockWin = {}; new Function('window', mock.slice(mock.indexOf('const AP_DOC_STD='), mock.indexOf('return o; }', mock.indexOf('function apDocsItems')) + 'return o; }'.length) + '\nwindow.apDocsItems = apDocsItems;')(mockWin);
  out.cleanSame = cases.map(c => JSON.stringify(A0.docsItems(c)) === JSON.stringify(mockWin.apDocsItems(c)));
  expect(out.cleanSame.every(Boolean), 'the drawing and the mock clean a list alike: ' + out.cleanSame.join(','));
  expect(JSON.stringify(A0.docsItems(cases[3]).map(x => x.id)) === JSON.stringify(['rea_agency', 'rea_sale', 'packages', 'l-abcd1234', 'd-' + D1]), 'repeats, links without an id, plain http and unknown kinds dropped; the sale guide (its title too long) put back on top: ' + JSON.stringify(A0.docsItems(cases[3]).map(x => x.id)));

  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, #apvBuild, #bn-apvBuild, .apv-doc-opened').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const listed = p => p.evaluate(() => [...document.querySelectorAll('#apvDoc .apv-doc-i')].map(li => ({ id: li.dataset.docId, title: li.querySelector('h3').textContent, kind: li.querySelector('.apv-doc-k').textContent,
    btn: (li.querySelector('.apv-doc-btn') || {}).textContent, href: (li.querySelector('a.apv-doc-btn') || {}).href || '', opened: (li.querySelector('.apv-doc-opened') || {}).textContent || '' })));
  const setupDocs = p => p.evaluate(() => [...document.querySelectorAll('#apsDocList .aps-doc')].map(x => ({ id: x.dataset.docId, title: x.querySelector('input').value, rm: !!x.querySelector('[data-aps-doc-rm]'), locked: /Can't be removed/.test(x.textContent) })));
  // WCAG contrast of a button's text on its fill
  const contrast = p => p.evaluate(() => { const b = document.querySelector('#apvDoc .apv-doc-btn'), cs = getComputedStyle(b);
    const rgb = c => (c.match(/\d+(\.\d+)?/g) || []).slice(0, 3).map(Number), lum = c => { const [r, g, bl] = rgb(c).map(v => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }); return 0.2126 * r + 0.7152 * g + 0.0722 * bl; };
    const a = lum(cs.color), z = lum(cs.backgroundColor); return Math.round((Math.max(a, z) + 0.05) / (Math.min(a, z) + 0.05) * 100) / 100; });
  const click = (p, sel) => p.evaluate(s => document.querySelector(s).click(), sel);

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  // ── the set-up screen: the standard four, the REA guides locked ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500);
  let L = await setupDocs(p);
  expect(L.map(x => x.id + '=' + x.title).join('|') === 'rea_agency=REA Agency Agreement Guide|rea_sale=REA Sale and Purchase Agreement Guide|sample_agreement=Sample agency agreement|packages=Marketing packages', 'the standard four by default: ' + JSON.stringify(L));
  expect(L[0].locked && L[1].locked && !L[0].rm && !L[1].rm && L[2].rm && L[3].rm, 'the REA guides can\'t be removed; the others can');
  out.note = await p.evaluate(() => document.querySelector('#apsDocsNote').textContent);
  expect(/must be given them/.test(out.note) && /moved, not removed/.test(out.note), 'a small note says why: ' + out.note);
  // only shareable PDFs on the file are offered (not the private appraisal, not the picture)
  out.offered = await p.evaluate(() => [...document.querySelectorAll('#apsDocPdf option')].map(o => o.textContent));
  expect(JSON.stringify(out.offered) === '["RB LIM report"]', 'only PDFs that can be shared are offered from the property file: ' + JSON.stringify(out.offered));
  // rename, remove, reorder, add from the file, add a link (https only)
  await p.fill('#apsDocT3', 'RB our marketing packages');
  await click(p, '[data-aps-doc-rm="2"]'); await wait(p, 150);   // the sample agreement goes
  await click(p, '#apsDocPdfAdd'); await wait(p, 150);
  await p.fill('#apsDocUrl', 'http://example.com/rb-guide'); await p.fill('#apsDocUrlT', 'RB a guide'); await click(p, '#apsDocLinkAdd'); await wait(p, 150);
  out.httpMsg = await p.evaluate(() => document.querySelector('#apsDocMsg').textContent);
  expect(/must start with https/.test(out.httpMsg), 'a link must be https: ' + out.httpMsg);
  await p.fill('#apsDocUrl', 'https://example.com/rb-guide'); await click(p, '#apsDocLinkAdd'); await wait(p, 150);
  await click(p, '[data-aps-doc-up="3"]'); await wait(p, 150);   // the LIM moves above the packages
  L = await setupDocs(p);
  expect(L.map(x => x.id.replace(/^l-.*/, 'link') + '=' + x.title).join('|') === `rea_agency=REA Agency Agreement Guide|rea_sale=REA Sale and Purchase Agreement Guide|d-${D1}=RB LIM report|packages=RB our marketing packages|link=RB a guide`,
    'renamed, removed, added from the file and as a link, reordered: ' + JSON.stringify(L));
  // the REA guides move but stay
  await click(p, '[data-aps-doc-down="0"]'); await wait(p, 150);
  L = await setupDocs(p);
  expect(L[0].id === 'rea_sale' && L[1].id === 'rea_agency', 'the REA guides can be reordered');
  await click(p, '[data-aps-doc-up="1"]'); await wait(p, 150);
  // the sample agreement can be added back
  expect(await p.evaluate(() => [...document.querySelectorAll('#apsDocStd option')].map(o => o.value).join()) === 'sample_agreement', 'a removed standard one can be added back');
  // upload a PDF: it goes into the property file through the uploader, then onto the list
  await p.setInputFiles('#apsDocUp', { name: 'RB Builders report.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4\n1 0 obj << >> endobj\ntrailer << >>\n%%EOF\n') });
  for (let i = 0; i < 30 && (await setupDocs(p)).length < 6; i++) await wait(p, 300);
  L = await setupDocs(p); let d = await db(p);
  const up = d.property_documents.find(x => /Builders/.test(x.name || ''));
  expect(up && up.property_id === P1 && up.mime_type === 'application/pdf' && L.length === 6 && L[5].id === 'd-' + up.id, 'an uploaded PDF is filed on the property file and added: ' + JSON.stringify([up && up.kind, L.map(x => x.title)]));
  expect(!(await side(p)), 'the set-up screen at 390 px: no sideways scroll');
  await p.locator('#apsDocs').screenshot({ path: path.join(__dirname, 'out', 'appraisal_key_docs_setup_390_light.png') });
  await p.fill('#apsLo0', '520000'); await p.fill('#apsHi0', '560000');
  await click(p, '#apsSave'); await wait(p, 1500);
  d = await db(p); const R = d.appraisal_views[0];
  out.saved = (R.setup.docs || []).map(x => x.kind + ':' + x.title);
  expect(out.saved.length === 6 && R.sections[R.sections.length - 2].type === 'docs' && R.sections[R.sections.length - 2].items.length === 6 && R.sections[R.sections.length - 1].type === 'closer', 'kept with the set-up and written last, before the closing panel (050): ' + JSON.stringify(out.saved));

  // ── the appraisal, live: Download and Open ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  const live = await drawn(p);
  out.live = await listed(p);
  expect(out.live.map(x => x.title + '/' + x.btn).join('|') === 'REA Agency Agreement Guide/Download|REA Sale and Purchase Agreement Guide/Download|RB LIM report/Download|RB our marketing packages/Open|RB a guide/Open|RB Builders report/Download',
    'each with its title and a Download or Open button: ' + JSON.stringify(out.live.map(x => [x.title, x.btn])));
  expect(out.live[0].href === OB + 'assets/guides/rea-agency-agreement-guide-2022-en.pdf' && out.live[3].href === PK + '/' && out.live[4].href === 'https://example.com/rb-guide' && /August 2022/.test(out.live[0].kind),
    'the REA guide is the file the site serves; the packages and the link open their pages: ' + JSON.stringify(out.live.map(x => [x.href, x.kind])));
  out.chips = await p.evaluate(() => [...document.querySelectorAll('.apv-jump .apv-chip')].map(x => x.textContent));
  expect(out.chips.includes('Documents'), 'a jump chip: ' + out.chips.join('|'));
  // Tim opens the PDF from the file: his own link, nothing recorded
  const [pop1] = await Promise.all([X.ctx.waitForEvent('page', { timeout: 5000 }).catch(() => null), click(p, `[data-apv-doc="d-${D1}"]`)]); await wait(p, 800);
  expect(!!pop1, 'Tim can open a PDF from the file'); if (pop1) await pop1.close();
  d = await db(p);
  expect(!(d.appraisal_doc_opens || []).length, 'Tim\'s own open is not recorded');
  expect(!(await side(p)), '390 px light: no sideways scroll');
  out.contrastLight = await contrast(p);
  expect(out.contrastLight >= 4.5, 'the Download and Open buttons reach 4.5:1 in light mode: ' + out.contrastLight);
  await p.locator('#apvDoc .apv-docs').screenshot({ path: path.join(__dirname, 'out', 'appraisal_key_docs_390_light.png') });

  // ── Send: frozen at look 7, drawn exactly as live ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await click(p, '#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  const sd = S && S.content.sections.find(s => s.type === 'docs');
  expect(S && S.content.look >= 7 && sd && sd.items.length === 6, 'sealed (look 7 from 049, 8 from 050) with the list: ' + JSON.stringify(S && S.content.look));
  const fileItem = sd && sd.items.find(i => i.id === 'd-' + D1);
  expect(sd && sd.items[0].file === 'guides/rea-agency-agreement-guide-2022-en.pdf' && sd.items[0].version === 'August 2022' && sd.items[3].url === PK && fileItem && fileItem.path === DOCS[0].path
    && S.paths.some(x => x.bucket === 'property-files' && x.path === DOCS[0].path) && S.files.some(x => x.path === DOCS[0].path), 'each frozen: the guide by its versioned file, the packages by their address, the PDF by its path, sealed with the files');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  out.same = (await drawn(p)) === live;
  expect(out.same, 'the copy sealed now draws exactly as the live page did');
  // a document removed from the file after sending stays on the sent copy (a fixed reference)
  await edit(p, `d.property_documents.find(x => x.id === '${D1}').archived_at = new Date().toISOString();`);

  // ── the vendor opens them; each open is recorded ──
  const V = await mk(390); await signIn(V.p, OWNER, await db(p));
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  out.vendor = await listed(V.p);
  expect(out.vendor.length === 6 && out.vendor.every(x => !x.opened), 'the vendor sees the list as sealed, with nothing of Tim\'s: ' + JSON.stringify(out.vendor.map(x => x.title)));
  // a download whose link doesn't come back (no signal) is never recorded as an open
  await V.p.evaluate(() => localStorage.setItem('mockOffline', '1'));
  await click(V.p, `[data-apv-doc="d-${D1}"]`); await wait(V.p, 1200);
  await V.p.evaluate(() => localStorage.removeItem('mockOffline'));
  out.failedLogged = ((await db(V.p)).appraisal_doc_opens || []).length;
  expect(out.failedLogged === 0, 'a failed download is not recorded as an open');
  for (const pg of V.ctx.pages()) if (pg !== V.p) await pg.close();
  const [pop2] = await Promise.all([V.ctx.waitForEvent('page', { timeout: 5000 }).catch(() => null), click(V.p, `[data-apv-doc="d-${D1}"]`)]); await wait(V.p, 1200);
  expect(!!pop2, 'the vendor opens the PDF from the file'); if (pop2) await pop2.close();
  out.vLinks = await V.p.evaluate(() => JSON.parse(localStorage.getItem('apLinks') || '[]'));
  expect(out.vLinks.includes('property-files:' + DOCS[0].path), 'through a short-lived link for a file listed in their copy: ' + JSON.stringify(out.vLinks));
  await V.p.evaluate(() => { document.querySelectorAll('a.apv-doc-btn').forEach(a => a.addEventListener('click', e => e.preventDefault())); document.querySelector('[data-apv-doc="rea_agency"]').click(); }); await wait(V.p, 800);
  let dv = await db(V.p);
  out.opens = (dv.appraisal_doc_opens || []).map(o => o.item + '/' + o.actor);
  expect(JSON.stringify(out.opens) === JSON.stringify(['d-' + D1 + '/' + OWNER, 'rea_agency/' + OWNER]), 'each open recorded: who and which: ' + JSON.stringify(out.opens));
  expect(!(await side(V.p)), 'the vendor\'s page at 390: no sideways scroll');
  // a vendor can't read the log
  out.vRead = await V.p.evaluate(async () => { const r = await window.supabase.createClient('x', 'y').from('appraisal_doc_opens').select('*'); return (r.data || []).length; }).catch(() => 0);
  expect(out.vRead === 0, 'a vendor reads nothing of the log');
  await V.ctx.close();
  // Tim sees "Opened ..." beside each one opened, on his copy and on the appraisal
  await signIn(p, TIM, dv);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  out.timCopy = (await listed(p)).map(x => x.opened);
  expect(/^Opened \d{1,2} [A-Z][a-z]{2}, \d{1,2}:\d{2}(am|pm)$/.test(out.timCopy[0]) && /^Opened /.test(out.timCopy[2]) && !out.timCopy[1], 'Tim sees "Opened 2 Dec, 3:10pm" beside each opened one: ' + JSON.stringify(out.timCopy));
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  expect(/^Opened /.test((await listed(p))[0].opened), 'and on the appraisal itself');

  // ── a copy sealed before (look 6): no section, no chip ──
  await edit(p, `const s = d.appraisal_snapshots[0]; s.content.look = 6; s.content.sections = s.content.sections.filter(x => x.type !== 'docs');`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  out.old = { docs: (await listed(p)).length, chips: await p.evaluate(() => [...document.querySelectorAll('.apv-jump .apv-chip')].map(x => x.textContent)) };
  expect(out.old.docs === 0 && !out.old.chips.includes('Documents'), 'a look 6 copy has no Key documents and no chip');
  out.core = await p.evaluate(() => { const A = window.APPR; const sec = { type: 'docs', items: A.docsDefault().map(x => Object.assign({}, x, { file: 'guides/x.pdf' })) };
    return { six: /apv-docs/.test(A.render({ address: 'RB', setup: { v: 1 }, look: 6, fields: {}, sections: [sec] }, {})), hand: /apv-docs/.test(A.render({ address: 'RB', setup: {}, fields: {}, sections: [{ type: 'para', text: 'RB' }] }, {})) }; });
  expect(!out.core.six && !out.core.hand, 'a look 6 copy never draws one, and a hand-loaded appraisal gets none');

  // ── dark ──
  const Dk = await mk(390, 'dark'); await signIn(Dk.p, TIM, await db(p));
  await Dk.p.goto(PB + 'appraisals/' + AV); await wait(Dk.p, 2000);
  expect(!(await side(Dk.p)), '390 px dark: no sideways scroll');
  out.contrastDark = await contrast(Dk.p);
  expect(out.contrastDark >= 4.5, 'the Download and Open buttons reach 4.5:1 in dark mode: ' + out.contrastDark);
  out.dark = await Dk.p.evaluate(() => { const li = document.querySelector('#apvDoc .apv-doc-i'), c = getComputedStyle(li); return { bg: c.backgroundColor, ink: getComputedStyle(li.querySelector('h3')).color }; });
  expect(out.dark.bg !== 'rgb(255, 255, 255)' && out.dark.ink !== 'rgb(0, 0, 0)', 'dark mode follows the theme: ' + JSON.stringify(out.dark));
  await Dk.p.locator('#apvDoc .apv-docs').screenshot({ path: path.join(__dirname, 'out', 'appraisal_key_docs_390_dark.png') });
  await Dk.ctx.close();

  // ── a template carries the list (links and standard ones; never a PDF) ──
  await p.goto(PB + 'appraisals/templates'); await wait(p, 1500);
  d = await db(p); const t0 = d.appraisal_templates[0];
  await p.goto(PB + 'appraisals/templates/' + t0.id); await wait(p, 1800);
  out.tplDocs = await setupDocs(p);
  expect(out.tplDocs.length === 4 && !(await p.evaluate(() => !!document.querySelector('#apsDocPdf, #apsDocUp'))), 'a template starts with the standard four, and offers no PDFs: ' + JSON.stringify(out.tplDocs.map(x => x.id)));
  await click(p, '[data-aps-doc-rm="3"]'); await wait(p, 150);
  await p.fill('#apsDocUrl', 'https://example.com/rb-tpl'); await p.fill('#apsDocUrlT', 'RB template link'); await click(p, '#apsDocLinkAdd'); await wait(p, 150);
  await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); const t1 = d.appraisal_templates.find(t => t.id === t0.id);
  out.tplSaved = (t1.setup.docs || []).map(x => x.id.replace(/^l-.*/, 'link'));
  expect(JSON.stringify(out.tplSaved) === '["rea_agency","rea_sale","sample_agreement","link"]', 'the template keeps its list: ' + JSON.stringify(out.tplSaved));
  out.fromTpl = await p.evaluate(t => window.APPR.setupFromTemplate(t).docs.map(x => x.title), t1);
  expect(out.fromTpl.includes('RB template link') && !out.fromTpl.includes('Marketing packages'), 'a new appraisal starts with the template\'s list: ' + JSON.stringify(out.fromTpl));
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify(Object.assign(out, { crashed: String(e && e.stack || e), errs: errs.concat(['crashed']) }), null, 1)); process.exit(1); });
