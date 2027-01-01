// {{reach}} on the screens (the review of 081a5d9): the appraisal page quick edit, the comparables' Edit and AI draft are refused when Call,
// Text and Email are all off; the comparables' own wording is drawn through the same drop; a stalled or failed profile load never holds a
// screen for long and is tried again. Invented data only.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const FONTS = path.join(__dirname, '..', 'assets', 'fonts');
const PATCH = `\n;(function(){ const o = window.supabase.createClient; window.supabase.createClient = function(){ const c = o.apply(this, arguments); const rpc = c.rpc, inv = c.functions.invoke;
  c.rpc = function(n, a){ const f = localStorage.getItem('rbSite'); if (n === 'site_profile_public' && f === 'stall') return new Promise(() => {}); if (n === 'site_profile_public' && f === 'fail') return Promise.resolve({ data: null, error: { message: 'down' } }); return rpc.apply(this, arguments); };
  c.functions.invoke = function(n, a){ const t = localStorage.getItem('rbDraft'); if (t && a && a.body && a.body.mode === 'appraisal_draft' && a.body.part === 'compare') return Promise.resolve({ data: { ok: true, result: { text: t, problems: [] } }, error: null }); return inv.apply(this, arguments); }; return c; }; })();`;
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const TIM_PRICE_WORDING = 'How buyers set the price. Buyers stack up like a pyramid: many at the base, fewer at each level, and at the top the one buyer who wants your home more than anyone else. That buyer only reaches their best price while the buyers beneath them are still in the running. My job is to keep every genuine buyer in contention, so competition does the lifting. The range above is where I expect the market to land today. It is a guide, not a ceiling, and nothing pleases me more than proving it wrong.';
const LM = (() => { const y = +today.slice(0, 4), m = +today.slice(5, 7); return m === 1 ? (y - 1) + '-12' : y + '-' + String(m - 1).padStart(2, '0'); })();
const OLD = (() => { const [y, m] = LM.split('-').map(Number); return m === 1 ? (y - 1) + '-12' : y + '-' + String(m - 1).padStart(2, '0'); })();
const svg = (c, w, h) => `<svg xmlns="http://www.w3.org/2000/svg" width="${w || 900}" height="${h || 600}"><rect width="100%" height="100%" fill="${c}"/><circle cx="50%" cy="45%" r="22%" fill="#fff" opacity=".7"/></svg>`;
const BLOBS = { 'appraisals/AVX/comps/C1/p0.svg': svg('#b85c46'), 'appraisals/AVX/comps/C2/p0.svg': svg('#6b8fa8'), 'about/rb-agency.svg': svg('#2D5', 400, 200) };
const fv = (id, key, value, source) => ({ id, property_id: 'P1', key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const pr = (key, vid, ticked) => ({ property_id: 'P1', key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: !!ticked });
const comp = (id, st, address, price, ago, bed, bath, floor, land, cv, i) => ({ id, appraisal_id: 'AVX', position: i + 1, shown: true, status: st, address, suburb: 'Rbvale', price, sold_on: st === 'listed' ? null : day(ago), listed_on: st === 'listed' ? day(ago) : null,
  method: 'Private treaty', days_to_sell: 20, bedrooms: bed, bathrooms: bath, floor_m2: floor, land_m2: land, cv, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: 'TIM-ONLY ' + id,
  ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now });
const sale = (i, suburb, month, dd, price, address, bed) => ({ id: 'MS' + i, suburb, sold_on: month + '-' + String(dd).padStart(2, '0'), price, address, bedrooms: bed, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i * 10, property_type: 'house', days_to_sell: 18 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: 'P1', address: 'RB 4 Add Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [{ id: 'R1', property_id: 'P1', base: 'bedroom', label: 'Bedroom', position: 1, tim_class: 'bedroom', archived_at: null }, { id: 'R2', property_id: 'P1', base: 'bedroom', label: 'Bedroom 2', position: 2, tim_class: 'bedroom', archived_at: null },
    { id: 'R3', property_id: 'P1', base: 'bedroom', label: 'Bedroom 3', position: 3, tim_class: 'bedroom', archived_at: null }, { id: 'R4', property_id: 'P1', base: 'bedroom', label: 'Bedroom 4', position: 4, tim_class: 'study', archived_at: null }],
  property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council'), fv('F3', 'pFloor', '999', 'relab'), fv('F4', 'capital_value', '610000', 'council'), fv('F5', 'pBed', '7', 'relab')],
  property_profile: [pr('pBath', 'F1', true), pr('pLand', 'F2'), pr('pFloor', 'F3', true), pr('capital_value', 'F4'), pr('pBed', 'F5', true)],
  appraisal_views: [{ id: 'AVX', property_id: 'P1', title: 'x', address: 'RB 4 Add Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: 'agent-test@example.com', created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [comp('C1', 'sold', 'RB 12 Add Road, Rbvale', 560000, 20, 3, 1, 120, 640, 520000, 0), comp('C2', 'listed', 'RB 30 Add Road, Rbvale', 590000, 9, 4, 2, 150, 0, null, 1)],
  appraisal_media: [{ id: 'M1', appraisal_id: 'AVX', comp_id: 'C1', path: 'appraisals/AVX/comps/C1/p0.svg', cover: true, position: 0, source: 'upload', created_at: now }, { id: 'M2', appraisal_id: 'AVX', comp_id: 'C2', path: 'appraisals/AVX/comps/C2/p0.svg', cover: true, position: 0, source: 'upload', created_at: now }],
  storage_objects: { 'appraisals/AVX/comps/C1/p0.svg': { size: 900, mime: 'image/svg+xml', bucket: 'appraisal-media' }, 'appraisals/AVX/comps/C2/p0.svg': { size: 900, mime: 'image/svg+xml', bucket: 'appraisal-media' } },
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [],
  market_sales: [sale(1, 'Rbvale', LM, 3, 548000, 'RB 2 Add Road, Rbvale', 3), sale(2, 'Rbvale', LM, 9, 560000, 'RB 12 Add Road, Rbvale', 3), sale(3, 'Rbvale', LM, 21, 612000, 'RB 9 Other Street, Rbvale', 4),
    sale(4, 'Othervale', LM, 5, 999000, 'RB 1 Elsewhere Road, Othervale', 5), sale(5, 'Rbvale', OLD, 15, 480000, 'RB 77 Older Road, Rbvale', 2)],
  contact_messages: [] });

(async () => {
  const b = await chromium.launch();
  const REQ = [], DLG = { no: false }, DLGS = [];
  const mk = async (w, scheme, o) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    ctx.on('request', r => REQ.push(r.url()));
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock + PATCH }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/fonts/**', r => { const f = path.join(FONTS, path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) ? r.fulfill({ contentType: 'font/woff2', body: fs.readFileSync(f) }) : r.fulfill({ status: 404, body: '' }); });
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.route(/youtube|vimeo|ytimg/, r => r.fulfill({ contentType: 'text/html', body: '<!doctype html><title>stand-in player</title><p>player</p>' }));
    await ctx.addInitScript(bl => { window.__repoBlobs = window.__repoBlobs || {}; Object.entries(bl).forEach(([k, v]) => { window.__repoBlobs[k] = new Blob([v], { type: 'image/svg+xml' }); }); }, BLOBS);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => { DLGS.push(d.message()); return DLG.no ? d.dismiss() : d.accept(); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_add_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const tick = (p, sel) => p.evaluate(q => { const i = document.querySelector(q); if (!i) throw new Error('no ' + q); if (!i.checked) i.click(); }, sel);
  const note = (p, id) => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, id);
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => {
    await p.goto(PB); await p.evaluate(([s, em]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === 'agent-test@example.com' ? 'agent-1' : 'vendor-1', email: em } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed || SEED(), email]);
  };
  const write = async p => { await p.goto(PB + 'appraisals'); await wait(p, 600);
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
      const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
      Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); }); };

  const OFF = 'Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
  const seed = ch => { const sd = SEED(); sd.site_profile = [{ id: true, name: 'Tim McGuire', licence: '', phone: '027 562 7207', email: 'tim@mcguire.co.nz', photo_path: null, about: {}, channels: ['call', 'text', 'email', 'form'].map(k => ({ key: k, on: ch.includes(k), value: '' })), updated_at: now }]; return sd; };
  const fresh = async (ch) => { const X = await mk(390), p = X.p; await signIn(p, 'agent-test@example.com', seed(ch)); await write(p); return X; };
  const setCh = (p, ch) => p.evaluate(o => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.site_profile[0]; r.channels.forEach(c => { c.on = o.includes(c.key); }); localStorage.setItem('mockdb', JSON.stringify(d)); }, ch);
  let X, p, d;

  // ── 1. the appraisal page quick edit (fields.method.text) ──
  X = await fresh(['form']); p = X.p;
  await edit(p, "d.appraisal_views[0].setup = {};");   // the quick edit is for an appraisal loaded by hand, which has no set-up
  await p.goto(PB + 'appraisals/AVX'); await wait(p, 1200);
  const quick = async t => { await p.evaluate(v => { document.querySelector('#apvMethodText').value = v; document.querySelector('#apvBeds').value = '3'; document.querySelector('#apvSave').click(); }, t); await wait(p, 700); return note(p, 'apvSave'); };
  out.quickOff = await quick('A deadline sale. Any questions, {{reach}}.'); d = await db(p);
  expect(out.quickOff === OFF + '|err' && !/reach/.test(JSON.stringify(d.appraisal_views[0].fields.method)), 'quick edit: every way off with {{reach}} is refused plainly and nothing is saved: ' + out.quickOff);
  await setCh(p, ['call']); await p.goto(PB + 'appraisals/AVX'); await wait(p, 1200);
  out.quickOn = await quick('A deadline sale. Any questions, {{reach}}.'); d = await db(p);
  expect(/^Saved/.test((out.quickOn || '').split('|')[0]) && /\{\{reach\}\}/.test(d.appraisal_views[0].fields.method.text), 'quick edit: with Call on it saves: ' + out.quickOn);
  await X.ctx.close();

  // ── 2. comparables: Edit save, the AI draft (Draft and Draft all), and the drawing ──
  X = await fresh(['form']); p = X.p;
  await p.goto(PB + 'appraisals/AVX/comps'); await wait(p, 1200);
  await p.click('#cmpEdit-C1'); await wait(p, 400); await p.fill('#cfCmp', 'A sunny home. Ring me: {{reach}}.'); await p.click('#cfSave'); await wait(p, 700);
  out.cmpEditOff = await note(p, 'cfSave'); d = await db(p);
  expect(out.cmpEditOff === OFF + '|err' && d.appraisal_comps.find(c => c.id === 'C1').compare_text === '', 'comparables Edit: refused plainly with every way off, nothing saved: ' + out.cmpEditOff);
  await p.fill('#cfCmp', ''); await p.fill('#cfAd', 'Great home. Call {{reach}}.'); await p.click('#cfSave'); await wait(p, 700);
  out.cmpAdOff = await note(p, 'cfSave'); expect(out.cmpAdOff === OFF + '|err', 'comparables Edit: the advertisement wording is checked too: ' + out.cmpAdOff);
  await p.evaluate(() => localStorage.setItem('rbDraft', 'A sunny home. Ring me: {{reach}}.'));
  await p.goto(PB + 'appraisals/AVX/comps'); await wait(p, 1200);
  await p.click('#cmpDraft-C1'); await wait(p, 900); d = await db(p);
  out.draftOff = await note(p, 'cmpDraft-C1');
  expect((out.draftOff || '').indexOf(OFF) === 0 && d.appraisal_comps.find(c => c.id === 'C1').compare_text === '', 'comparables Draft: a draft holding {{reach}} is refused with every way off and not kept: ' + out.draftOff);
  await p.click('#cmpDraftAll'); await wait(p, 1500); d = await db(p);
  expect(d.appraisal_comps.every(c => c.compare_text === ''), 'comparables Draft all: none is kept: ' + JSON.stringify(d.appraisal_comps.map(c => c.compare_text)));
  await setCh(p, ['call']); await p.goto(PB + 'appraisals/AVX/comps'); await wait(p, 1200);
  await p.click('#cmpDraft-C1'); await wait(p, 900); d = await db(p);
  expect(/\{\{reach\}\}/.test(d.appraisal_comps.find(c => c.id === 'C1').compare_text) && d.appraisal_comps.find(c => c.id === 'C1').compare_ticked === false, 'comparables Draft: with Call on it is kept, unticked');
  // drawn: the token is replaced, or only its sentence goes
  await p.evaluate(() => localStorage.removeItem('rbDraft'));
  await edit(p, "const c = d.appraisal_comps[0]; c.compare_text = 'Sunny and quiet. Ring me: {{reach}}.'; c.compare_ticked = true; c.ad_text = 'Great light. Call {{reach}}.';");
  for (const [ch, wantOff] of [[['form'], true], [['call', 'text'], false]]) {
    await setCh(p, ch); await p.goto(PB + 'appraisals/AVX'); await wait(p, 1500);
    const h = await p.evaluate(() => document.querySelector('#apvDoc').innerHTML);
    const cm = /How it compares with yours<\/h4><p>([\s\S]*?)<\/p>/.exec(h), ad = /How it was advertised<\/h4><blockquote><p>([\s\S]*?)<\/p>/.exec(h);
    out['draw_' + ch.join('_')] = { cm: cm && cm[1], ad: ad && ad[1] };
    expect(!/\{\{reach\}\}/.test(h), 'comparable wording drawn: {{reach}} never shows as typed (' + ch + ')');
    if (wantOff) expect(cm && /Sunny and quiet\./.test(cm[1]) && !/Ring/.test(cm[1]) && ad && /Great light\./.test(ad[1]) && !/Call/.test(ad[1]) && !/027 562/.test(h), 'comparable wording drawn, every way off: only the sentence with the token goes: ' + JSON.stringify(out['draw_' + ch.join('_')]));
    else expect(cm && /Ring me: call or text me on (<span[^>]*>)?027 562 7207(<\/span>)?\./.test(cm[1]) && ad && /Call call or text me on (<span[^>]*>)?027 562 7207(<\/span>)?\./.test(ad[1]), 'comparable wording drawn, Call and Text on: the token becomes the contact line: ' + JSON.stringify(out['draw_' + ch.join('_')]));
  }
  await X.ctx.close();

  // ── 3. a stalled profile: the screens open after about 5 seconds and carry on; a failed one is tried again ──
  X = await fresh(['form']); p = X.p;
  await p.evaluate(() => localStorage.setItem('rbSite', 'stall'));
  const t0 = Date.now(); await p.goto(PB + 'appraisals/AVX/setup'); await p.waitForSelector('#apsSave', { timeout: 9000 }); const took = Date.now() - t0;
  out.stallSetup = took; expect(took >= 4500 && took < 8500, 'a stalled profile: the set-up screen opens after about 5 seconds (' + took + ' ms)');
  await p.evaluate(() => { document.querySelector('#apsNote').value = 'Thank you. Any questions, {{reach}}.'; document.querySelector('#apsSave').click(); }); await wait(p, 900);
  out.stallSave = await note(p, 'apsSave'); expect(/^Saved/.test(out.stallSave || ''), 'a stalled profile: the guard is skipped and the save goes through (the drop is the backstop): ' + out.stallSave);
  await p.goto(PB + 'appraisals/AVX/sections'); await p.waitForSelector('#absHeaderFile, #absAdBody, h1', { timeout: 9000 }); await wait(p, 5500);
  expect(await p.evaluate(() => !document.querySelector('.loading')), 'a stalled profile: the sections screen opens too');
  await p.evaluate(() => localStorage.setItem('rbSite', 'fail')); await p.goto(PB + 'appraisals/AVX/setup'); await p.waitForSelector('#apsSave'); await wait(p, 300);
  await p.evaluate(() => { document.querySelector('#apsNote').value = 'Hi. {{reach}}.'; document.querySelector('#apsSave').click(); }); await wait(p, 900);
  out.failSave = await note(p, 'apsSave'); expect(/^Saved/.test(out.failSave || ''), 'a failed profile load: the screen opens and the guard is skipped: ' + out.failSave);
  await p.evaluate(() => localStorage.removeItem('rbSite')); await setCh(p, ['call']); await p.goto(PB + 'appraisals/AVX/setup'); await p.waitForSelector('#apsSave'); await wait(p, 300);
  await p.evaluate(() => { document.querySelector('#apsNote').value = 'Hi. {{reach}}.'; document.querySelector('#apsSave').click(); }); await wait(p, 900);
  out.backSave = await note(p, 'apsSave'); expect(/^Saved/.test(out.backSave || ''), 'the profile back and a channel on: saves: ' + out.backSave);
  await setCh(p, ['form']); await p.goto(PB + 'appraisals/AVX/setup'); await p.waitForSelector('#apsSave'); await wait(p, 300);
  await p.evaluate(() => { document.querySelector('#apsNote').value = 'Hi. {{reach}}.'; document.querySelector('#apsSave').click(); }); await wait(p, 900);
  out.loadedOff = await note(p, 'apsSave'); expect(out.loadedOff === OFF + '|err', 'the profile loaded with every way off: refused again: ' + out.loadedOff);
  await X.ctx.close();

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
