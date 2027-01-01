// 096: removing a property file that has guff on it (DATA-CARE-PLAN.md, Part 3; the drawing's pictures 1 to 3), against the mock database,
// with invented sample data only. Covers: the question that counts and names what goes with the file, and what stays (Tim's notes of calls
// and visits, and a goal); Keep it; a tap refused, and the list shown again, when something was added since he looked; Removed saying it
// again with the days left; no document or photo of a removed file read anywhere, a goal's page included; brought back whole; every touch
// tag still there; why a file is kept, named; no signal; a client reaching none of it; and no sideways scroll at 390 px, light and dark.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), SHOTS = process.env.DC_SHOTS;
const read = (...f) => fs.readFileSync(path.join(...f), 'utf8');
const bundle = read(__dirname, '..', 'portal.js'), shell = read(ROOT, 'portal', 'index.html'), cat = read(ROOT, 'catalogue.js'), mock = read(__dirname, 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com';
const errs = []; let checks = 0; const expect = (c, m) => { checks++; if (!c) errs.push(m); };
const now = new Date().toISOString(), ago = d => new Date(Date.now() - d * 864e5).toISOString();
const doc = (id, kind, extra) => Object.assign({ id, property_id: 'P1', kind, name: id + (kind === 'Photo' ? '.jpg' : '.pdf'), path: `properties/P1/${kind === 'Photo' ? 'photos' : 'docs'}/${id}`, bucket: 'property-files', source: 'uploaded', folder: kind === 'Photo' ? 'photos' : 'title',
  created_by: AGENT, created_at: ago(2), updated_at: ago(2), shared_at: null, archived_at: null, title: null, mime_type: kind === 'Photo' ? 'image/jpeg' : 'application/pdf' }, extra || {});
const docs = [doc('D1', 'Record of title')].concat([1, 2, 3, 4, 5, 6].map(i => doc('F' + i, 'Photo')));
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now, profile_only: false }, extra || {});
const seed = () => ({
  properties: [prop('P1', '14 Sample Street'), prop('P2', '9 Example Road, Sampleton')],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], prelistings: [], property_forms: [], property_offers: [], property_inspections: [],
  property_documents: docs, property_document_events: docs.map((d, i) => ({ id: i + 1, property_id: 'P1', document_id: d.id, actor: AGENT, kind: 'added', at: d.created_at, detail: {} })),
  first_visits: [{ id: 'V1', property_id: 'P1', started_from: 'address', started_at: ago(3), created_by: AGENT, created_at: ago(3), updated_at: ago(3) }], first_visit_people: [], property_rooms: [],
  appraisal_views: [{ id: 'AV1', property_id: 'P1', title: '14 Sample Street: Market Appraisal', address: '14 Sample Street', prepared_for: '', status: 'draft', kind: 'standard', fields: {}, sections: [], setup: {}, private_notes: '', created_at: ago(2), updated_at: ago(2) },
    { id: 'AV2', property_id: 'P2', title: '9 Example Road: Market Appraisal', address: '9 Example Road, Sampleton', prepared_for: '', status: 'sent', kind: 'standard', fields: {}, sections: [], setup: {}, private_notes: '', created_at: ago(30), updated_at: ago(30) }],
  appraisal_snapshots: [{ id: 'S2', appraisal_id: 'AV2', chain_id: 'AV2', property_id: 'P2', version: 1, content: {}, paths: [], recipients: [], sent_by: AGENT, sent_at: '2025-12-03T01:00:00Z', sealed_at: '2025-12-03T01:00:00Z', seal_sha256: 'abc' }],
  crm_contacts: [{ id: 'C1', display_name: 'Pat Example', legal_name: 'Pat Example', preferred_name: '', status: 'active', relationship: 'lead', created_at: ago(9), updated_at: ago(9) }], crm_contact_methods: [], crm_property_links: [{ id: 'L1', contact_id: 'C1', property_id: 'P1', role: 'owner', is_current: true, source: 'lead', created_at: ago(9) }], person_links: [], crm_relationships: [],
  leads: [{ id: 'G1', kind: 'seller', status: 'open', place: '14 Sample Street', property_id: 'P1', contact_id: 'C1', came_from: '', link: '', told_by: '', said: '', notes: '', closed_note: '', created_at: ago(9), updated_at: ago(9), created_by: AGENT }], lead_people: [], crm_tasks: [], crm_profiles: [],
  crm_communications: [{ id: 'M1', channel: 'call', direction: 'out', occurred_at: ago(4), summary: 'Rang about the garden' }, { id: 'M2', channel: 'meeting', direction: 'internal', occurred_at: ago(3), summary: 'Called round' }],
  crm_communication_links: [{ id: 'T1', communication_id: 'M1', contact_id: 'C1', property_id: 'P1', role: 'about', created_at: ago(4) }, { id: 'T2', communication_id: 'M2', contact_id: null, property_id: 'P1', role: 'about', created_at: ago(3) }],
  record_shelf: [],
});
(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => d.accept());
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 700), flat = s => String(s || '').replace(/\s+/g, ' ').trim();
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, s) => { await p.goto(PB); await p.evaluate(([s, e, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: e === ag ? 'agent-1' : 'v-1', email: e } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [s, email, AGENT]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 1300); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const setDb = (p, fn, arg) => p.evaluate(([f, a]) => { const d = window.__mockDB; (new Function('d', 'a', f))(d, a); localStorage.setItem('mockdb', JSON.stringify(d)); }, [fn, arg]);
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error && r.error.message }; }, [n, a]);
  const text = async (p, s) => flat(await p.$eval(s, x => x.innerText).catch(() => ''));
  const shot = async (p, name, scheme) => { if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await wait(p, 300); await p.screenshot({ path: path.join(SHOTS, `${name}-${scheme}.png`) }); } };
  for (const scheme of ['light', 'dark']) {
    const { ctx, p } = await mk(390, scheme); await signIn(p, AGENT, seed()); let tags = '';
    // ── picture 1: the question ──
    await go(p, 'properties/P1', 1700); tags = JSON.stringify((await db(p)).crm_communication_links); expect(JSON.parse(tags).length >= 2, scheme + ' tags to begin with: ' + tags);
    expect(!(await p.$eval('#pf-rm', x => x.open)) && (await text(p, '#pf-rm > summary')).startsWith('Remove this file Started by mistake?'), scheme + ' folded, at the end of the page');
    await p.click('#pf-rm > summary'); await wait(p, 250);
    const goes = await p.$$eval('#pfRmBox .rm-goes li', l => l.map(x => x.innerText.replace(/\s+/g, ' ').trim()));
    expect(goes.join('|') === '1 First visit|1 draft appraisal|1 document you filed Record of title|6 photos', scheme + ' what goes with it, counted and named: ' + goes.join('|'));
    const plain = await db(p); await setDb(p, "d.buyer_plans=[{property_id:'P1',version:2,summary:'x'}]; d.area_reports=[{id:'AR',property_id:'P1',kind:'seller',status:'ready'}];"); const withPlan = await rpc(p, 'agent_property_removable', { p_id: 'P1' });
    expect(withPlan.data.goes.map(g => g.text).slice(0, 3).join('|') === '1 First visit|1 draft appraisal|1 buyer plan', scheme + ' a buyer plan is counted: ' + JSON.stringify(withPlan.data.goes.map(g => g.text)));
    await go(p, 'properties/P1', 1500); await p.click('#pf-rm > summary'); await wait(p, 250); expect(/Its goal stays open\. Its area report is kept, and the link still opens\. It waits in Removed/.test(await text(p, '#pfRmBox')), scheme + ' and an area report is said to stay: ' + await text(p, '#pfRmBox')); await setDb(p, 'Object.keys(d).forEach(k => delete d[k]); Object.assign(d, a);', plain); await go(p, 'properties/P1', 1500); await p.click('#pf-rm > summary'); await wait(p, 250);
    const box = await text(p, '#pfRmBox');
    expect(/^Remove this file\? These go with it: .* Your notes of calls and visits stay in the history\. Its goal stays open\. It waits in Removed for 30 days\. You can bring it all back until then\. Remove this file Keep it$/.test(box), scheme + ' the question in the drawing\'s order: ' + box);
    expect(!(await side(p)), scheme + ' no sideways scroll'); await p.$eval('#pf-rm', x => x.scrollIntoView({ block: 'center' })); await shot(p, '1-remove-this-file', scheme);
    await p.click('#pfKeep'); await wait(p, 200); expect(!(await p.$eval('#pf-rm', x => x.open)) && !(await db(p)).record_shelf.length, scheme + ' Keep it closes it and removes nothing');
    // ── something is added between looking and tapping ──
    await p.click('#pf-rm > summary'); await setDb(p, "d.property_documents.push(a); d.property_document_events.push({ id: 99, property_id: 'P1', document_id: a.id, actor: a.created_by, kind: 'added', at: a.created_at, detail: {} });", doc('D2', 'LIM report'));
    await p.click('#pfRemove'); await wait(p, 600);
    expect(/^Not removed\. This file has changed since you opened it\. Check the list again\. Remove this file\?/.test(await text(p, '#pfRmBox')) && /2 documents you filed Record of title, LIM report/.test(await text(p, '#pfRmBox')) && !(await db(p)).record_shelf.length, scheme + ' refused, and the list as it is now: ' + await text(p, '#pfRmBox'));
    // added to so that it is now kept: the reason in place of the list, and no button
    await setDb(p, "d.property_documents.find(x => x.id === 'D2').shared_at = a;", now); await p.click('#pfRemove'); await wait(p, 600);
    expect(/This file is kept "LIM report" has been shared with the owner, so this file can't be removed\./.test(await text(p, '#pfRmBox')) && !(await p.$('#pfRemove')), scheme + ' or why it is kept now: ' + await text(p, '#pfRmBox'));
    await setDb(p, "d.property_documents = d.property_documents.filter(x => x.id !== 'D2'); d.property_document_events = d.property_document_events.filter(x => x.document_id !== 'D2');");
    // ── no signal ──
    await go(p, 'properties/P1', 1700); await p.click('#pf-rm > summary'); await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_property_remove')); await p.click('#pfRemove'); await wait(p, 600);
    expect(!(await db(p)).record_shelf.length && /Not removed/.test(await text(p, '#pf-rm')) && !(await p.$eval('#pfRemove', x => x.disabled)), scheme + ' a failed tap says so, and can be tapped again'); await p.evaluate(() => localStorage.removeItem('mockFailRpc'));
    // ── picture 3: Removed ──
    await p.click('#pfRemove'); await wait(p, 1500);
    expect(await p.evaluate(() => location.pathname) === '/portal/properties', scheme + ' it goes to Properties, Removed');
    const row = await text(p, '#pOffList > .card');
    expect(row === '14 Sample Street Removed today. 30 days left to bring it back. With 1 First visit, 1 draft appraisal, 1 document, 6 photos Bring it back', scheme + ' Removed says it again: ' + row);
    expect(!(await side(p)), scheme + ' Removed: no sideways scroll'); await shot(p, '3-removed', scheme);
    let d = await db(p);
    expect(JSON.stringify(d.crm_communication_links) === tags && d.crm_communications.length === 2, scheme + ' no call, visit or tag is lost');
    expect(d.property_documents.length === 7 && d.first_visits.length === 1 && d.appraisal_views.length === 2, scheme + ' nothing is wiped');
    // ── its documents and photos show nowhere while it is in Removed ──
    expect(await p.evaluate(async () => (await window.supabase.createClient('x', 'y').from('property_documents').select('*')).data.length) === 0, scheme + ' no document or photo of it can be read');
    await go(p, 'leads/G1', 1500); expect(!/Record of title/.test(await text(p, '#main')) && !(await p.$('#main img[src*="F1"]')) && /14 Sample Street/.test(await text(p, '#main')), scheme + ' its goal is there, without them');
    await go(p, 'properties/P1', 1300); expect(/You can bring it back until .* With 1 First visit, 1 draft appraisal, 1 document, 6 photos/.test(await text(p, '#pfGone')), scheme + ' opened from an old link: ' + await text(p, '#pfGone'));
    await setDb(p, "d.record_shelf.forEach(s => { s.at = a; });", ago(28.5)); await go(p, 'properties'); await p.click('#main [data-filter="removed"]'); await wait(p);
    expect(/2 days left to bring it back\./.test(await text(p, '#pOffList')), scheme + ' the days count down: ' + await text(p, '#pOffList'));
    await p.click('#pOffList [data-pback]'); await wait(p, 1200); d = await db(p);
    expect(!d.record_shelf.length && d.properties.find(x => x.id === 'P1').address === '14 Sample Street' && d.property_documents.length === 7 && JSON.stringify(d.crm_communication_links) === tags, scheme + ' brought back whole');
    // ── picture 2: kept, with the thing named ──
    await go(p, 'properties/P2', 1700); expect(/^Remove this file Kept/.test(await text(p, '#pf-rm > summary')), scheme + ' the fold says it is kept'); await p.click('#pf-rm > summary'); await wait(p, 250);
    const kept = await text(p, '#pfRmBox');
    expect(/^This file is kept An appraisal was sent to the owner on 3 December( 2025)?, so this file can't be removed\. Also always kept: anything signed, an offer, an ID check, questions or a document sent to someone, a client's sign-in, and marketing that has started\.$/.test(kept) && !(await p.$('#pfRemove')), scheme + ' why it is kept: ' + kept);
    expect(!(await side(p)), scheme + ' kept: no sideways scroll'); await p.$eval('#pf-rm', x => x.scrollIntoView({ block: 'center' })); await shot(p, '2-this-file-is-kept', scheme);
    let r = await rpc(p, 'agent_property_remove', { p_id: 'P2', p_seen: 'x' }); expect(r.data && r.data.state === 'changed' && r.data.now.ok === false && !(await db(p)).record_shelf.length, scheme + ' and the database holds to it');
    // a client reaches none of it
    await signIn(p, 'owner.one@example.com', seed()); await go(p, '', 900);
    for (const [n, a] of [['agent_property_removable', { p_id: 'P1' }], ['agent_property_remove', { p_id: 'P1', p_seen: '' }]]) { r = await rpc(p, n, a); expect(/Agent only/.test(r.err || ''), scheme + ' a client is refused ' + n + ': ' + JSON.stringify(r)); }
    await ctx.close();
  }
  await b.close();
  console.log(JSON.stringify({ checks, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
