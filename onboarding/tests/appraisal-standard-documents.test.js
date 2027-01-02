// Tim's standard documents and the emails to Tim when a vendor opens a document (Tim, 1 December 2026, 6:43pm; migration 051, look 9),
// against the mock database with invented data only (no email is ever sent: the mock logs what notify would send).
// The library (Appraisals > Standard documents): upload a PDF (checked by its own bytes), rename, replace with a new version, archive and
// bring back; nothing deleted. A template and a single appraisal can hold a library document in Key documents; a new appraisal copies the
// template's list. At Send the newest version is copied into the property's own docs folder and sealed; a later replace never changes the
// sent copy (the vendor still opens version 1). A vendor's opens within ten minutes reach Tim as ONE email; Tim's own opens never do.
// 390 px, light and dark. Screenshots: tests/out/appraisal_std_docs_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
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
const AV = '11111111-aaaa-4aaa-8aaa-0000000000c9', P1 = '22222222-bbbb-4bbb-8bbb-0000000000c9';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const PDF = v => Buffer.from(`%PDF-1.4\n% RB invented guide version ${v}\n1 0 obj << >> endobj\ntrailer << >>\n%%EOF\n`);
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 6 Library Lane, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000c9', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 6 Library Lane, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 540000 }] }, sections: [] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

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
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const click = (p, sel) => p.evaluate(s => document.querySelector(s).click(), sel);
  const mails = p => p.evaluate(() => JSON.parse(localStorage.getItem('apMail') || '[]').filter(m => m.kind === 'appraisal_doc_open'));

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  // ── the library ──
  await p.goto(PB + 'appraisals'); await wait(p, 1200);
  expect(await p.evaluate(() => [...document.querySelectorAll('#acctMenu a[data-plink="appraisals/documents"]')].some(a => a.textContent === 'Standard documents') && !document.querySelector('#apvLibs')), 'My settings links to Standard documents');
  await p.goto(PB + 'appraisals/documents'); await wait(p, 1200);
  await p.fill('#sdNewTitle', 'RB Selling guide');
  await p.setInputFiles('#sdNewFile', { name: 'RB selling guide.pdf', mimeType: 'application/pdf', buffer: PDF(1) }); await wait(p, 1500);
  await p.fill('#sdNewTitle', 'RB Not a PDF');
  await p.setInputFiles('#sdNewFile', { name: 'RB picture.pdf', mimeType: 'application/pdf', buffer: Buffer.from('<html>not a pdf</html>') }); await wait(p, 1000);
  out.notPdf = await p.evaluate(() => document.querySelector('#sdAddMsg') ? document.querySelector('#sdAddMsg').textContent : '');
  let d = await db(p); const L0 = d.std_documents || [];
  expect(L0.length === 1 && L0[0].title === 'RB Selling guide' && d.std_document_versions.length === 1 && /^library\/[0-9a-f-]{36}\/v1-RB-selling-guide\.pdf$|^library\/[0-9a-f-]{36}\/v1-[A-Za-z0-9._-]+\.pdf$/.test(d.std_document_versions[0].path) && /^[0-9a-f]{64}$/.test(d.std_document_versions[0].sha256),
    'uploaded into the library folder with its fingerprint: ' + JSON.stringify(d.std_document_versions));
  expect(out.notPdf && !/Adding/.test(out.notPdf), 'a file that isn\'t a PDF by its bytes is refused: ' + out.notPdf);
  const LID = L0[0].id;
  await p.fill(`#sdTitle-${LID}`, 'RB Your selling guide'); await click(p, `[data-sd-title="${LID}"]`); await wait(p, 600);
  d = await db(p); expect(d.std_documents[0].title === 'RB Your selling guide', 'renamed');
  expect(!(await side(p)), 'the library at 390 light: no sideways scroll');
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_std_docs_library_390_light.png'), fullPage: true });

  // ── a template holds it; a new appraisal copies the list ──
  await p.goto(PB + 'appraisals/templates'); await wait(p, 1500);
  d = await db(p); const t0 = d.appraisal_templates[0];
  await p.goto(PB + 'appraisals/templates/' + t0.id); await wait(p, 1800);
  out.tplOffer = await p.evaluate(() => [...document.querySelectorAll('#apsDocLib option')].map(o => o.textContent));
  expect(JSON.stringify(out.tplOffer) === '["RB Your selling guide"]', 'a template offers the library: ' + JSON.stringify(out.tplOffer));
  await click(p, '#apsDocLibAdd'); await wait(p, 200); await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); const t1 = d.appraisal_templates.find(t => t.id === t0.id);
  expect((t1.setup.docs || []).some(x => x.kind === 'lib' && x.lib === LID && x.id === 'g-' + LID), 'the template keeps it: ' + JSON.stringify(t1.setup.docs));
  out.made = await p.evaluate(async ([tid, pid]) => { const r = await window.supabase.createClient('x', 'y').rpc('agent_appraisal_create', { p_property: pid, p_address: null, p_kind: 'standard', p_different: true, p_template: tid }); return r.data; }, [t0.id, P1]);
  d = await db(p); const nA = d.appraisal_views.find(v => v.id === (out.made && out.made.appraisal_id));
  expect(nA && (nA.setup.docs || []).some(x => x.kind === 'lib' && x.lib === LID), 'a new appraisal copies the template\'s list, library document included');

  // ── the appraisal: add it, live, Send copies version 1 ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500);
  await click(p, '#apsDocLibAdd'); await wait(p, 200); await click(p, '#apsSave'); await wait(p, 1500);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  out.live = await p.evaluate(() => [...document.querySelectorAll('#apvDoc .apv-doc-i')].map(li => li.querySelector('h3').textContent + '/' + li.querySelector('.apv-doc-btn').textContent));
  expect(out.live.includes('RB Your selling guide/Download'), 'drawn in Key documents with Download: ' + JSON.stringify(out.live));
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await click(p, '#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = d.appraisal_snapshots[0], V1 = `properties/${P1}/docs/lib-${LID}-v1.pdf`;
  const it = S && S.content.sections.find(s => s.type === 'docs').items.find(i => i.kind === 'lib');
  expect(S && S.content.look === 21 && it && it.path === V1 && it.version === 1 && S.paths.some(x => x.path === V1) && d.storage_objects[V1] && !JSON.stringify(S.content).includes('library/'),
    'sealed at look 9 as the copy of version 1 in the property\'s own folder (never the library file): ' + JSON.stringify(it));
  // replace: version 2; the sent copy still offers version 1
  await p.goto(PB + 'appraisals/documents'); await wait(p, 1200);
  await p.setInputFiles(`#sdRep-${LID}`, { name: 'RB selling guide 2.pdf', mimeType: 'application/pdf', buffer: PDF(2) }); await wait(p, 1500);
  d = await db(p);
  expect(d.std_document_versions.length === 2 && d.std_document_versions[1].version === 2 && /\/v2-/.test(d.std_document_versions[1].path), 'replaced: version 2 kept beside version 1');
  expect(d.appraisal_snapshots[0].content.sections.find(s => s.type === 'docs').items.find(i => i.kind === 'lib').path === V1, 'the sent copy still offers version 1');
  // archive and bring back; nothing deleted
  await click(p, `[data-sd-arch="${LID}"][data-on="1"]`); await wait(p, 900);
  d = await db(p); expect(d.std_documents[0].archived_at && (await p.evaluate(() => !!document.querySelector('#sdGone'))), 'archived (kept, under Archived)');
  await click(p, `[data-sd-arch="${LID}"][data-on="0"]`); await wait(p, 900);
  d = await db(p); expect(!d.std_documents[0].archived_at && d.std_documents.length === 1 && d.std_document_versions.length === 2, 'brought back; nothing deleted');
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_std_docs_library_v2_390_light.png'), fullPage: true });

  // ── the vendor opens two documents: one email to Tim, after ten minutes ──
  const V = await mk(390); await signIn(V.p, OWNER, await db(p));
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  const [pop] = await Promise.all([V.ctx.waitForEvent('page', { timeout: 5000 }).catch(() => null), click(V.p, `[data-apv-doc="g-${LID}"]`)]); await wait(V.p, 1200);
  if (pop) await pop.close();
  out.vLinks = await V.p.evaluate(() => JSON.parse(localStorage.getItem('apLinks') || '[]'));
  expect(out.vLinks.includes('property-files:' + V1), 'the vendor opens version 1, the copy sealed for them: ' + JSON.stringify(out.vLinks));
  await V.p.evaluate(() => { document.querySelectorAll('a.apv-doc-btn').forEach(a => a.addEventListener('click', e => e.preventDefault())); document.querySelector('[data-apv-doc="rea_agency"]').click(); }); await wait(V.p, 1000);
  let dv = await db(V.p);
  expect((dv.appraisal_doc_opens || []).length === 2 && !(await mails(V.p)).length, 'two opens recorded; nothing emailed before ten minutes');
  // ten minutes on (the opens' times moved back), they come back: one email listing both
  await V.p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_doc_opens.forEach((o, i) => { o.at = new Date(Date.now() - (11 - i) * 60000).toISOString(); }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  out.mail = await mails(V.p);
  expect(out.mail.length === 1 && out.mail[0].to === 'tim' && /^Robin opened RB Your selling guide and 1 more$/.test(out.mail[0].subject) && /RB 6 Library Lane, Rbvale/.test(out.mail[0].body) && /New Zealand time/.test(out.mail[0].body) && /portal\.dunnerstunner\.co\.nz\/appraisals\//.test(out.mail[0].body),
    'one email to Tim listing both, with the address, NZ times and the portal link: ' + JSON.stringify(out.mail));
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2000);
  expect((await mails(V.p)).length === 1, 'never sent twice');
  expect(!(await side(V.p)), 'the vendor\'s page at 390: no sideways scroll');
  dv = await db(V.p); await V.ctx.close();
  // Tim's own opens: nothing recorded, nothing emailed; his Home sweeps any batch due
  await signIn(p, TIM, dv);
  await p.evaluate(() => localStorage.removeItem('apMail'));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  await p.evaluate(() => { document.querySelectorAll('a.apv-doc-btn').forEach(a => a.addEventListener('click', e => e.preventDefault())); document.querySelector('[data-apv-doc="rea_sale"]').click(); }); await wait(p, 800);
  d = await db(p); expect(d.appraisal_doc_opens.length === 2, 'Tim\'s own open is not recorded');
  await edit(p, `d.appraisal_doc_opens.push({ id: 99, snapshot_id: d.appraisal_snapshots[0].id, chain_id: '${AV}', property_id: '${P1}', item: 'rea_sale', title: 'REA Sale and Purchase Agreement Guide', actor: '${OWNER}', at: new Date(Date.now() - 12 * 60000).toISOString() });`);
  await p.goto(PB); await wait(p, 2000);
  out.sweep = await mails(p);
  expect(out.sweep.length === 1 && out.sweep[0].subject === 'Robin opened REA Sale and Purchase Agreement Guide', 'Tim\'s Home sweeps a batch the vendor left behind: ' + JSON.stringify(out.sweep.map(m => m.subject)));

  // ── dark ──
  const Dk = await mk(390, 'dark'); await signIn(Dk.p, TIM, await db(p));
  await Dk.p.goto(PB + 'appraisals/documents'); await wait(Dk.p, 1200);
  expect(!(await side(Dk.p)), 'the library at 390 dark: no sideways scroll');
  out.dark = await Dk.p.evaluate(() => { const c = document.querySelector('.sd-item'); return { bg: getComputedStyle(c).backgroundColor, ink: getComputedStyle(c.querySelector('input')).color }; });
  expect(out.dark.bg !== 'rgb(255, 255, 255)', 'dark mode follows the theme: ' + JSON.stringify(out.dark));
  await Dk.p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_std_docs_library_390_dark.png'), fullPage: true });
  await Dk.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify(Object.assign(out, { crashed: String(e && e.stack || e), errs: errs.concat(['crashed']) }), null, 1)); process.exit(1); });
