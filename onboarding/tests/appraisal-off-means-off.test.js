// Off means off on the whole vendor appraisal path (Tim, 28 November 2026): with Call and Text off, no phone number appears on
// anything a vendor can reach from their appraisal, or in the email that takes them there. Checked against the mock database with
// invented data, the phone set to Tim's real number so a hard-coded one would show up:
//   the email draft on Tim's Send page; the vendor's page (the copy, the footer, the About overlay); the "This appraisal isn't here"
//   card; the ask-for-an-update error; the "I'd like to proceed" error; and the database's words for an 11th plan save.
// Each line is built from the switches with the {{reach}} wording: "Call or text Tim on ...", "Call Tim on ...", "Text Tim on ...",
// "Email Tim at ...". With every way off, a neutral line or nothing. The footer and errors use the copy's sealed contact; the card
// (no copy) and the 11th-save words use today's.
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
const PHONE = '027 562 7207', EMAIL = 'rb-tim@example.com';
// any phone number at all: Tim's in any spacing, a tel: link, or an NZ mobile or landline shape
const PHONE_RE = /027\s*562\s*7207|0275627207|tel:|\b0\d{1,2}[\s-]?\d{3}[\s-]?\d{3,4}\b/;
const AV = '11111111-aaaa-4aaa-8aaa-0000000000f1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000f1', GONE = '11111111-aaaa-4aaa-8aaa-0000000000f9';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const now = new Date().toISOString();
const SEED = channels => ({ properties: [{ id: P1, address: 'RB 7 Switch Road, Rbvale', ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000f1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'RB switches', address: 'RB 7 Switch Road, Rbvale', prepared_for: 'Robin', prepared_on: now.slice(0, 10), status: 'draft', created_by: TIM, created_at: now, updated_at: now,
    setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] }, sections: [{ type: 'para', text: 'RB thanks for having me through.' }] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence', phone: PHONE, email: EMAIL, photo_path: null, about: { tim: { heading: 'About RB Tim', body: 'RB about words.', image_path: null } }, channels, updated_at: now }] });
const CASES = [
  { name: 'call and text off, email on', channels: [{ key: 'call', on: false }, { key: 'text', on: false }, { key: 'email', on: true }, { key: 'form', on: true }],
    draft: 'Any questions at all, just email me at ' + EMAIL + '.', footer: 'Questions at any stage? Email Tim at ' + EMAIL + '.', tryAgain: 'Please try again, or email Tim at ' + EMAIL + '.', plan: 'Email Tim at ' + EMAIL + ' to change it' },
  { name: 'every way off', channels: [{ key: 'call', on: false }, { key: 'text', on: false }, { key: 'email', on: false }, { key: 'form', on: true }],
    draft: null, footer: null, tryAgain: 'Please try again, or get in touch with Tim.', plan: 'Get in touch with Tim to change it' },
  { name: 'text only (the phone shows, as Text)', channels: [{ key: 'call', on: false }, { key: 'text', on: true }, { key: 'email', on: false }],
    draft: 'Any questions at all, just text me on ' + PHONE + '.', footer: 'Questions at any stage? Text Tim on ' + PHONE + '.', tryAgain: 'Please try again, or text Tim on ' + PHONE + '.', plan: 'Text Tim on ' + PHONE + ' to change it', phoneOk: true }];

(async () => {
  const b = await chromium.launch();
  for (const C of CASES) {
    const ctx = await b.newContext({ viewport: { width: 390, height: 900 } }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(C.name + ': page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|Not found|RB refused/.test(m.text())) errs.push(C.name + ': console: ' + m.text()); });
    const wait = ms => p.waitForTimeout(ms || 600);
    const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
      localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]);
    p.on('dialog', x => x.accept());
    // what a vendor can see or tap: the page's text and markup, leaving out scripts (the switched-off translation catalogue lives in one)
    const everything = () => p.evaluate(() => { const c = document.body.cloneNode(true); c.querySelectorAll('script, style, template').forEach(x => x.remove()); return document.body.innerText + '\n' + c.innerHTML; });
    const noPhone = (where, t) => { if (C.phoneOk) return; const m = PHONE_RE.exec(t); expect(!m, C.name + ': ' + where + ' shows a phone number: ' + (m && t.slice(Math.max(0, m.index - 80), m.index + 40))); };
    const r = out[C.name] = {};

    // ── Tim's Send page: the email draft ──
    await p.goto(PB); await as(TIM, SEED(C.channels));
    await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(1500);
    const body = await p.inputValue('#apBody');
    r.draft = (/Any questions at all[^\n]*/.exec(body) || [null])[0];
    expect(r.draft === C.draft && /\n\nTim$/.test(body) && !/\n{3,}/.test(body), C.name + ': the email draft\'s line: ' + r.draft);
    noPhone('the email draft', body);
    await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
    await p.click('#apSendBtn'); await wait(2500);
    const d = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))); const S = (d.appraisal_snapshots || [])[0];
    expect(!!S, C.name + ': sent');

    // ── the vendor's page: the copy, the footer and the About overlay ──
    await as(OWNER); await p.goto(OB + '?appraisal=' + AV); await wait(1800);
    r.footer = await p.textContent('#apvReach').then(t => t.replace(/\s+/g, ' ').trim()).catch(() => null);
    expect(r.footer === C.footer, C.name + ': the footer: ' + r.footer);
    noPhone('the vendor\'s page', await everything());
    if (await p.$('[data-about-open]')) { await p.click('[data-about-open]'); await wait(500); noPhone('the About overlay', await everything()); await p.keyboard.press('Escape'); await wait(300); }

    // ── "I'd like to proceed", refused (an appraisal sent before the sign-up page: look 16) ──
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_snapshots.forEach(s => { s.content.look = 16; }); localStorage.setItem('mockdb', JSON.stringify(d)); });
    await p.evaluate(() => localStorage.setItem('mockRpcError', JSON.stringify({ name: 'vendor_appraisal_proceed', message: 'RB refused' })));
    await p.goto(OB + '?appraisal=' + AV); await wait(1500);
    await p.click('#apvProceed'); await wait(800);
    r.proceed = (await p.textContent('#bn-apvProceed').catch(() => '')).trim();
    expect(r.proceed === 'That didn\'t open. ' + C.tryAgain, C.name + ': the proceed error: ' + r.proceed);
    noPhone('the proceed error', await everything());

    // ── asking for an updated appraisal on an expired copy, refused ──
    await p.evaluate(() => localStorage.setItem('mockRpcError', JSON.stringify({ name: 'vendor_appraisal_ask_update', message: 'RB refused' })));
    await p.clock.setFixedTime(new Date(Date.now() + 100 * 864e5)); await p.goto(OB + '?appraisal=' + AV); await wait(1500);
    expect(!!(await p.$('#apvAskUpdate')), C.name + ': the expired bar offers "Ask for an updated appraisal"');
    await p.click('#apvAskUpdate'); await wait(800);
    r.ask = (await p.textContent('#bn-apvAskUpdate').catch(() => '')).trim();
    expect(r.ask === 'That didn\'t go. ' + C.tryAgain, C.name + ': the ask-update error: ' + r.ask);
    noPhone('the ask-update error', await everything());
    await p.evaluate(() => localStorage.removeItem('mockRpcError'));

    // ── "This appraisal isn't here" (no copy: today's switches) ──
    await p.goto(OB + '?appraisal=' + GONE); await wait(1500);
    expect(!!(await p.$('#apvNone')), C.name + ': the card shows');
    r.card = await p.textContent('#apvNoneReach').then(t => t.replace(/\s+/g, ' ').trim()).catch(() => null);
    expect(r.card === (C.footer ? C.footer.replace('Questions at any stage?', 'Questions?') : null), C.name + ': the card\'s line: ' + r.card);
    noPhone('the "isn\'t here" card', await everything());

    // ── the 11th plan save: the database's words, from today's switches (each list differs: the same one again is one save, 118) ──
    await p.goto(OB + '?appraisal=' + AV); await wait(1200);
    r.plan = await p.evaluate(async sid => { const c = window.supabase.createClient(); let m = '';
      for (let i = 0; i < 11; i++) { const x = await c.rpc('vendor_appraisal_plan_save', { p_snapshot: sid, p_plan: { sel: { lim: 1 }, total: i + 1 } }); if (x.error) { m = x.error.message; break; } } return m; }, S.id);
    expect(r.plan === 'Your plan has been saved 10 times, which is as many as can be kept. ' + C.plan, C.name + ': the 11th save: ' + r.plan);
    noPhone('the 11th save\'s words', r.plan);
    await ctx.close();
  }
  // nothing on the vendor appraisal path is typed with Tim's number any more: it comes only from the switches
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'app.js'), 'utf8');
  const part = (a, z) => { const i = src.indexOf(a), j = src.indexOf(z, i); return i >= 0 && j > i ? src.slice(i, j) : ''; };
  const vendorPath = part('function apSavePendingPlan', '/* ───────── LW3 phase C');
  expect(vendorPath.length > 2000 && !PHONE_RE.test(vendorPath) && !/TIM_PHONE/.test(vendorPath), 'the vendor appraisal code names no phone number and no TIM_PHONE');
  const mc = fs.readFileSync(path.join(__dirname, '..', 'src', 'mail-core.js'), 'utf8'), draftSrc = mc.slice(mc.indexOf('function appraisalDraft'), mc.indexOf('function appraisalEventNotice'));
  expect(draftSrc.length > 200 && !/TIM_PHONE|027/.test(draftSrc), 'the appraisal email draft names no phone number and no TIM_PHONE');
  const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '037_appraisal_send.sql'), 'utf8');
  expect(!PHONE_RE.test(mig.replace(/^\s*--.*$/gm, '')), '037 names no phone number');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crash: ' + e.message]) }), null, 1)); process.exit(1); });
