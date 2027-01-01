// Bedrooms and living areas on every comparable (042, Tim 30 November 2026, high priority: "the properties are being compared on
// bathrooms, and little else. I would like to have bedrooms and living spaces included, at minimum"), with invented data only.
// In Node: the "This home / Yours" table has Bedrooms, Bathrooms, Living areas, Floor area, Land and Rating valuation, in that order; a
// row shows when either home has the figure, and the one not known is a dash, never 0; the chips say "Yours has N more bedrooms" and
// "... living areas" (or "This one has ..."); the vendor's own figures come from the one property record: bedrooms from Tim's room
// calls, else the profile's chosen pBed (never Relab's), and living areas from the profile's living_dining count; the edge functions'
// yoursOf works them out case for case; the report reader and its packs carry living areas.
// In the browser, against the mock database: Tim types living areas on the comparable editor (a whole number 0 to 9, numeric keypad),
// a pack brings them in, the live page draws the rows in order, Tim is told when their home's figure is missing, and the sealed copy
// at Send draws exactly the same. Screenshots of a comparable card at 390 px, light and dark: tests/out/appraisal_living_card_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), vm = require('vm');
const ROOT = path.join(__dirname, '..', '..');
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };

(async () => {
  // ── Node: the shared drawing ──
  const win = {}; const vctx = vm.createContext({ window: win, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8'), vctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8'), vctx);
  const APPR = win.APPR;
  const card = (c, Y) => { const h = APPR.evidence({ comps: [Object.assign({ id: 'c1', position: 1, status: 'sold', address: 'RB 1 Card Road', price: 500000, sold_on: '2026-10-01' }, c)], photos: {}, subject: Y }, {});
    const tb = (/<table class="apv-cmp-tbl[^"]*">([\s\S]*?)<\/table>/.exec(h) || [])[1] || '';
    const rows = [...tb.matchAll(/<tr data-row="[^"]*">([\s\S]*?)<\/tr>/g)].map(m => [...m[1].matchAll(/<td[^>]*>([\s\S]*?)<\/td>/g)].map(x => x[1].replace(/<span class="apv-sr">Not known<\/span>/, '').replace(/<[^>]+>/g, '')).join('|'));
    return { rows, tags: [...h.matchAll(/<span class="apv-dtag[^"]*">([^<]*)<\/span>/g)].map(m => m[1]), head: (/<thead>([\s\S]*?)<\/thead>/.exec(tb) || [])[1] || '' }; };
  out.full = card({ bedrooms: 3, bathrooms: 1, living_areas: 1, floor_m2: 130, land_m2: 640, cv: 520000 }, { bedrooms: 4, bathrooms: 2, living_areas: 2, floor_m2: 150, land_m2: 700, cv: 600000 });
  expect(out.full.rows.join(';') === 'Bedrooms|3|4;Bathrooms|1|2;Living areas|1|2;Floor area|130 m²|150 m²;Land|640 m²|700 m²;Rating valuation|$520,000|$600,000', 'the rows, in Tim\'s order: ' + JSON.stringify(out.full.rows));
  expect(out.full.tags.join('|') === 'Yours has 1 more bedroom|Yours has 1 more bathroom|Yours has 1 more living area|Yours has 60 m² more land|Yours has 20 m² more floor area', 'the chips, living areas included: ' + JSON.stringify(out.full.tags));
  out.either = card({ bedrooms: 5, living_areas: 3, land_m2: 640 }, { bedrooms: 3, bathrooms: 2 });
  expect(out.either.rows.join(';') === 'Bedrooms|5|3;Bathrooms|-|2;Living areas|3|-;Land|640 m²|-', 'a row when either has it, a dash where one isn\'t known, never 0: ' + JSON.stringify(out.either.rows));
  expect(out.either.tags.join('|') === 'This one has 2 more bedrooms', 'no chip without both figures; "This one has" when theirs has fewer: ' + JSON.stringify(out.either.tags));
  out.zero = card({ bedrooms: 0, living_areas: 0, bathrooms: 1 }, { bedrooms: 1, living_areas: 2, bathrooms: 1 });
  expect(out.zero.rows.join(';') === 'Bedrooms|0|1;Bathrooms|1|1;Living areas|0|2' && out.zero.tags.join('|') === 'Yours has 1 more bedroom|Yours has 2 more living areas', 'a count of 0 is a real figure (a studio): ' + JSON.stringify(out.zero));
  out.mine = card({ bedrooms: 3, living_areas: 2, floor_m2: 0, cv: null }, null);
  expect(out.mine.rows.join(';') === 'Bedrooms|3;Living areas|2' && !/Yours/.test(out.mine.head), 'no figures of theirs: this home\'s alone, no dash rows: ' + JSON.stringify(out.mine));
  expect(!/—|–/.test(JSON.stringify([out.full, out.either])), 'no em or en dashes');
  // the vendor's figures from the property record
  const F = (key, value, o) => Object.assign({ key, value, value_id: 'v-' + key, source: 'tim' }, o || {});
  const facts = [F('pBath', '2'), F('living_dining', '2'), F('pLand', '760'), F('pBed', '4')];
  const unclassed = [{ base: 'bedroom', tim_class: '' }, { base: 'bedroom', tim_class: '' }];
  const called = [{ base: 'bedroom', tim_class: 'bedroom' }, { base: 'bedroom', tim_class: 'bedroom' }, { base: 'bedroom', tim_class: 'bedroom' }];
  out.subj = { unclassed: APPR.subjectOf(facts, unclassed, false), called: APPR.subjectOf(facts, called, false), relab: APPR.subjectOf([F('pBed', '7', { source: 'relab' }), F('living_dining', '3', { source: 'relab' })], [], false),
    notChosen: APPR.subjectOf([F('pBed', '4', { value_id: null })], [], false), zero: APPR.subjectOf([F('living_dining', '0')], [], false), text: APPR.subjectOf([F('pBed', 'four')], [], false) };
  expect(JSON.stringify(out.subj.unclassed) === '{"bedrooms":4,"bathrooms":2,"living_areas":2,"land_m2":760}', 'rooms not called yet: bedrooms from the profile\'s chosen pBed; living areas from living_dining: ' + JSON.stringify(out.subj.unclassed));
  expect(out.subj.called.bedrooms === 3 && out.subj.called.living_areas === 2, 'Tim\'s room calls win for bedrooms: ' + JSON.stringify(out.subj.called));
  expect(JSON.stringify(out.subj.relab) === '{}' && JSON.stringify(out.subj.notChosen) === '{}' && out.subj.zero.living_areas === 0 && !('bedrooms' in out.subj.text), 'never Relab, never a value not chosen, 0 kept, words left out: ' + JSON.stringify(out.subj));
  // the edge functions work them out the same way (fn/prefill_shared.ts yoursOf)
  const S = await import(path.join(ROOT, 'fn', 'prefill_shared.ts'));
  const cases = [[facts, unclassed, false], [facts, called, true], [[F('pBed', '7', { source: 'relab' })], [], false], [[F('living_dining', '0'), F('capital_value', '$610,000')], [], true], [[F('pBed', '2.5')], [], false]];
  out.parity = cases.map(([f, r, cv]) => JSON.stringify(S.yoursOf(f, r, cv)) === JSON.stringify(APPR.subjectOf(f, r, cv)));
  expect(out.parity.every(Boolean), 'yoursOf matches subjectOf case for case: ' + JSON.stringify(cases.map(([f, r, cv]) => [S.yoursOf(f, r, cv), APPR.subjectOf(f, r, cv)])));
  // the report reader keeps living areas (whole, 0 to 9), and its packs carry them
  const rr = S.readReportResult({ content: [{ type: 'tool_use', name: 'record_report', input: { report: { source: 'reinz' }, comps: [{ page: 1, address: 'RB 2 Read Road', living_areas: 2 }, { page: 1, address: 'RB 3 Read Road', living_areas: 14 }], market: [] } }] }, 3);
  expect(rr.comps[0].living_areas === 2 && !('living_areas' in rr.comps[1]), 'the reader: living areas kept when 0 to 9: ' + JSON.stringify(rr.comps));
  expect(/living areas/.test(S.REPORT_READ_SYSTEM) && S.REPORT_READ_TOOL.input_schema.properties.comps.items.properties.living_areas, 'the reader is asked for living areas, only if printed');
  const pk = APPR.reportPacks({ report: { source: 'reinz' }, comps: rr.comps }, ['c1'], [], '2026-11-30T00:00:00Z');
  expect(pk.comps && pk.comps.comps[0].living_areas === 2 && /2 living/.test(APPR.reportLine(rr.comps[0])), 'the pack Tim ticks carries living areas: ' + JSON.stringify(pk.comps));

  // ── the browser ──
  const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
  const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
  const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
  const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
  const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
  const now = new Date().toISOString();
  const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
  const AV = '11111111-aaaa-4aaa-8aaa-0000000000l1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000l1', C1 = '33333333-cccc-4ccc-8ccc-0000000000l1', C2 = '33333333-cccc-4ccc-8ccc-0000000000l2';
  const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
  const fv = (id, key, value, source) => ({ id, property_id: P1, key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
  const pr = (key, vid) => ({ property_id: P1, key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: false });
  const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + pos), listed_on: null,
    method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1, living_areas: null, floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
    private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
  const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
  const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Living Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000l1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
    // rooms tapped but not called yet: bedrooms come from the profile's pBed (Tim's own entry)
    property_rooms: [1, 2].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: null, archived_at: null })),
    property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council'), fv('F3', 'living_dining', '2', 'tim'), fv('F4', 'pBed', '4', 'tim'), fv('F5', 'pBed', '9', 'relab')],
    property_profile: [pr('pBath', 'F1'), pr('pLand', 'F2'), pr('living_dining', 'F3'), pr('pBed', 'F4')],
    appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Living Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
    appraisal_comps: [comp(C1, 1, 'RB 12 Living Road, Rbvale', 560000, { living_areas: 1 }), comp(C2, 2, 'RB 30 Living Road, Rbvale', 590000, { bedrooms: 5, bathrooms: null })],
    appraisal_media: [], storage_objects: {},
    site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
    suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });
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
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const tables = p => p.evaluate(() => [...document.querySelectorAll('#apvDoc .apv-comp')].map(c => ({ rows: [...c.querySelectorAll('.apv-cmp-tbl tbody tr')].map(r => [...r.children].map(x => (x.querySelector('[aria-hidden]') || x).textContent).join('|')), tags: [...c.querySelectorAll('.apv-dtag')].map(x => x.textContent) })));

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });

  // Tim types living areas on the comparable editor
  await p.goto(PB + 'appraisals/' + AV + '/comps'); await wait(p, 1500);
  await p.click('#cmpEdit-' + C2); await wait(p, 400);
  out.field = await p.evaluate(() => { const i = document.querySelector('#cfLiving'), l = document.querySelector('label[for="cfLiving"]'); return i && { mode: i.getAttribute('inputmode'), label: l && l.textContent, after: i.closest('.row2').previousElementSibling.textContent.includes('Bathrooms') }; });
  expect(out.field && out.field.mode === 'numeric' && out.field.label === 'Living areas' && out.field.after, 'the editor has Living areas after the bedrooms and bathrooms, with a number keypad: ' + JSON.stringify(out.field));
  await p.fill('#cfLiving', '2.5'); await p.click('#cfSave'); await wait(p, 500);
  out.badMsg = await p.evaluate(() => (document.querySelector('#cfSave').parentElement.parentElement.textContent.match(/Living areas: a whole number[^.]*\./) || [''])[0]);
  expect(/Living areas: a whole number from 0 to 9/.test(out.badMsg) && (await db(p)).appraisal_comps.find(c => c.id === C2).living_areas == null, 'a fraction is refused in plain words, nothing saved: ' + out.badMsg);
  await p.fill('#cfLiving', '3'); await p.click('#cfSave'); await wait(p, 900);
  expect((await db(p)).appraisal_comps.find(c => c.id === C2).living_areas === 3, 'saved: 3 living areas');
  // a pack brings them in (a blank in the pack keeps Tim's figure)
  out.pack = await p.evaluate(async aid => { const c = window.supabase.createClient(); const r = await c.rpc('agent_comps_import', { p_appraisal: aid, p_pack: { format: 'mre.comps/1', source: 'reinz', comps: [
    { address: 'RB 30 Living Road, Rbvale', price: 590000 }, { address: 'RB 8 Pack Lane, Rbvale', price: 575000, bedrooms: 4, living_areas: '2', ref: 'RB-P1' }, { address: 'RB 9 Pack Lane, Rbvale', price: 580000, living_areas: 1.5, ref: 'RB-P2' }] } }); return r.data || r.error; }, AV);
  let d = await db(p);
  expect(out.pack.added === 1 && out.pack.updated === 1 && out.pack.skipped.length === 1 && /whole number/.test(out.pack.skipped[0].why) && d.appraisal_comps.find(c => c.id === C2).living_areas === 3 && d.appraisal_comps.find(c => c.address === 'RB 8 Pack Lane, Rbvale').living_areas === 2,
    'a pack: read, a blank keeps Tim\'s 3, a fraction skipped with the reason: ' + JSON.stringify(out.pack));

  // the live page: the rows in Tim's order, either side, dashes, chips
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  const live = await drawn(p), T = await tables(p); out.live = T;
  expect(T.length === 3 && T[0].rows.join(';') === 'Bedrooms|3|4;Bathrooms|1|2;Living areas|1|2;Floor area|120 m²|-;Land|640 m²|760 m²;Rating valuation|$520,000|-', 'card 1: every row in order, their bedrooms from the profile (4, not Relab\'s 9), living areas 2: ' + JSON.stringify(T[0]));
  expect(T[0].tags.join('|') === 'Yours has 1 more bedroom|Yours has 1 more bathroom|Yours has 1 more living area|Yours has 120 m² more land', 'card 1 chips: ' + JSON.stringify(T[0].tags));
  expect(T[1].rows[1] === 'Bathrooms|-|2' && T[1].rows[2] === 'Living areas|3|2' && T[1].tags.includes('This one has 1 more bedroom') && T[1].tags.includes('This one has 1 more living area'), 'card 2: a dash where this home\'s bathrooms aren\'t known; "This one has" chips: ' + JSON.stringify(T[1]));
  expect(!/Not known<\/span>0|>0<\/td>/.test(live.replace(/apv-comp-n[^<]*<\/span>/g, '')), 'a missing value is never drawn as 0');
  expect(!(await p.$('#apvPrompts')) || !/no (bedrooms|living areas) on file/.test(await p.textContent('#apvPrompts')), 'no prompt while their figures are on file');
  // screenshots of a comparable card at 390 px, light and dark
  const cardShot = async (q, n) => { const el = await q.$('#apvDoc .apv-comp'); await el.scrollIntoViewIfNeeded(); await el.screenshot({ path: path.join(__dirname, 'out', 'appraisal_living_card_' + n + '.png') }); };
  await cardShot(p, 'light');
  const side = q => q.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  expect(!(await side(p)), 'no sideways scroll at 390 px (light)');
  const DK = await mk(390, 'dark'); await signIn(DK.p, TIM, await db(p)); await DK.p.goto(PB + 'appraisals/' + AV); await wait(DK.p, 1800); await cardShot(DK.p, 'dark');
  out.dark = await DK.p.evaluate(() => { const td = document.querySelector('#apvDoc .apv-cmp-tbl td.d'); return td ? getComputedStyle(td).color : ''; });
  expect(!(await side(DK.p)) && out.dark && out.dark !== 'rgb(0, 0, 0)', 'dark: readable figures, no sideways scroll: ' + out.dark);
  await DK.ctx.close();

  // their home's figure missing: Tim is told where to fill it (the property record), and the vendor sees a dash
  await edit(p, `d.property_profile = d.property_profile.filter(x => x.key !== 'living_dining');`);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  out.prompt = (await p.textContent('#apvPrompts') || '').replace(/\s+/g, ' ');
  expect(/Their home has no living areas on file, so the "Yours" column shows a dash for living areas\. To fill it, set "Living and dining areas" on the property file\./.test(out.prompt), 'the prompt to Tim: ' + out.prompt);
  expect((await tables(p))[0].rows[2] === 'Living areas|1|-', 'Yours shows a dash for living areas');
  await edit(p, `d.property_profile.push({ property_id: '${P1}', key: 'living_dining', value_id: 'F3', chosen_by: 'tim', chosen_at: '${now}', ticked: false });`);

  // Send: the sealed copy carries them and draws exactly the same
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  const live2 = await drawn(p);
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S0 = (d.appraisal_snapshots || [])[0];
  expect(S0 && S0.content.subject.bedrooms === 4 && S0.content.subject.living_areas === 2 && S0.content.comps.map(c => c.living_areas === undefined ? 'none' : c.living_areas).join() === '1,3,2', 'sealed: their 4 bedrooms and 2 living areas, and each comparable\'s: ' + JSON.stringify(S0 && [S0.content.subject, S0.content.comps.map(c => c.living_areas)]));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  const copy = await drawn(p); out.same = copy === live2;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live2[i]) i++; out.firstDiff = { at: i, live: live2.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same, 'the sealed copy draws exactly as the live page did at Send');
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p)); await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000);
  expect((await drawn(Y.p)) === live2, 'the vendor\'s page draws exactly the same'); await Y.ctx.close();
  await X.ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
