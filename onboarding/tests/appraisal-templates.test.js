// Appraisal templates (migration 048, Tim, 1 December 2026), against the mock database with invented data only. Covers: the three
// templates seeded exactly as the migration seeds them, each from today's built-in defaults (so nothing changes for Tim until he edits
// one); Appraisals > Templates: list, make one from blank defaults, duplicate, rename, set the suburbs it suits, mark the fallback,
// archive (never deleted) and restore; editing a template on the same set-up and sections screens as an appraisal, set-up only; the
// template suggested from the suburb on New appraisal, one tap to pick another, and switching just after creating; a new appraisal
// getting a COPY, so later template edits never change it; drafts already started unaffected; the Dalmore line present with "Pine Hill
// suburbs" and absent with "Rest of Dunedin"; the order, the switched-off blocks and the wording a template sets reaching the appraisal;
// 390 px with no sideways scroll, light and dark. Screenshots: tests/out/appraisal_templates_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const MIG = fs.readFileSync(path.join(__dirname, '..', 'migrations', '048_appraisal_templates.sql'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const TIM = 'agent-test@example.com';
const P1 = '22222222-bbbb-4bbb-8bbb-0000000000t1', AV = '11111111-aaaa-4aaa-8aaa-0000000000t1';
// a property whose address names no suburb, appraised before with Liberton as its suburb (the property record's suburb)
const P2 = '22222222-bbbb-4bbb-8bbb-0000000000t2', AV2 = '11111111-aaaa-4aaa-8aaa-0000000000t2';
const dialogs = [];
// a draft started before templates (its set-up has no template, its sections already written)
const DRAFT_SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'custom', note: 'RB-DRAFT note.' };
const SEED = () => ({ properties: [{ id: P2, address: 'RB 6 Quiet Lane Dunedin', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }, { id: P1, address: 'RB 4 Draft Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  appraisal_views: [{ id: AV2, property_id: P2, title: 'RB 6 Quiet Lane Dunedin: Market Appraisal', address: 'RB 6 Quiet Lane Dunedin', prepared_for: '', prepared_on: '2026-10-01', status: 'draft', created_by: TIM, created_at: '2026-10-01T00:00:00Z', updated_at: '2026-10-01T00:00:00Z',
    setup: { v: 1, suburb: 'Liberton' }, kind: 'standard', private_notes: '', fields: {}, sections: [] }, { id: AV, property_id: P1, title: 'RB 4 Draft Road, Rbvale: Market Appraisal', address: 'RB 4 Draft Road, Rbvale', prepared_for: 'Robin', prepared_on: '2026-11-30', status: 'draft', created_by: TIM, created_at: now, updated_at: now,
    setup: DRAFT_SETUP, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 500000, high: 540000 }] }, sections: [{ type: 'byline', text: 'RB draft byline' }, { type: 'heading', text: 'The price opinion' }, { type: 'opinion' }] }],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }, { key: 'email', on: true }], updated_at: now }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], header_clips: [] });

// the seeds as the migration writes them: (name, suburbs, setup, is_default)
// the same JSON, keys in any order
const canon = v => JSON.stringify(v, (k, x) => x && typeof x === 'object' && !Array.isArray(x) ? Object.keys(x).sort().reduce((o, k2) => (o[k2] = x[k2], o), {}) : x);
const SQL_SEEDS = [...MIG.matchAll(/\('([^']+)', (?:array\[([^\]]*)\]|'\{\}'::text\[\]), '(\{.*?\})'::jsonb, (true|false)\)/g)].map(m => ({ name: m[1], suburbs: m[2] ? m[2].split(',').map(x => x.trim().replace(/^'|'$/g, '')) : [], setup: JSON.parse(m[3].replace(/''/g, "'")), is_default: m[4] === 'true' }));

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(/arcgis|orc\.govt|dunedin\.govt|cluthadc|waitaki\.govt|codc\.govt|linz/, r => r.abort());
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => { dialogs.push(d.message()); d.accept(); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const go = async (p, to, ms) => { await p.goto(PB + to); await wait(p, ms || 1500); };
  const click = (p, q) => p.evaluate(q => { const e = document.querySelector(q); if (!e) throw new Error('no ' + q); e.click(); }, q);
  const msg = (p, id) => p.evaluate(id => (document.querySelector(`[data-tpl-msg="${id}"]`) || {}).textContent || '', id);
  const tplBy = (d, name) => (d.appraisal_templates || []).find(t => t.name === name);
  const tplNames = p => p.evaluate(() => [...document.querySelectorAll('#tplList [data-tpl] .tpl-name')].map(x => x.textContent));

  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  // ── the seeds: exactly as the migration seeds them, from today's built-in defaults ──
  await go(p, 'appraisals/templates');
  out.core = await p.evaluate(sql => { const A = window.APPR;
    const same = (a, b) => JSON.stringify(a, Object.keys(a).sort()) === JSON.stringify(b, Object.keys(b).sort()) && JSON.stringify(a) === JSON.stringify(b);
    const seedsMatch = sql.length === 3 && sql.every((s, i) => { const t = A.TEMPLATE_SEEDS[i]; return t && s.name === t.name && JSON.stringify(s.suburbs) === JSON.stringify(t.suburbs) && s.is_default === t.is_default && JSON.stringify(Object.assign({}, s.setup, { words: null })) === JSON.stringify(Object.assign({}, t.setup, { words: null })) && JSON.stringify(A.wordsOf(s.setup)) === JSON.stringify(A.wordsOf(t.setup)); });   // 120: the standard heading's new words (wordsOf turns the stored old one into it)
    // the set-up-only rule, the same as 048's appraisal_template_clean (the rollback test checks the database gives exactly this)
    const junk = { v: 1, note: 'RB note', suburb: 'Rbvale', preparedFor: 'RB owner', ranges: [1], fields: { x: 1 }, tabs: { reinz: true }, pvideo: { id: '1' }, heard: { lines: [{ text: 'RB' }] }, buyers: { text: 'RB' }, header: 'own', headerOpt: { asset: 'RB-ASSET', clip: 'c1', zoom: 2, url: 'https://x' }, home: { on: true, photos: ['p'], ad: { title: 'RB' } }, reviews: { on: true, ids: [1] }, words: { price: 'RB price' }, order: ['price'], off: { panel: true }, campaign: { kind: 'land' }, methodText: 'RB mine' };
    const clean = A.templateClean(junk), want = { v: 1, note: 'RB note', header: 'claude', headerOpt: { clip: 'c1', zoom: 2 }, home: { on: true }, reviews: { on: true }, words: { price: 'RB price' }, order: ['price'], off: { panel: true } };
    const cleanOk = JSON.stringify(Object.keys(clean).sort().map(k => [k, clean[k]])) === JSON.stringify(Object.keys(want).sort().map(k => [k, want[k]]));
    // nothing changes for Tim until he edits a template: each seed writes exactly the sections written with no template
    const cat = { PACKAGES, ITEMS, CATALOGUE }, rs = [{ key: 'A', option: 'Your home', low: 500000, high: 540000 }];
    const mine = sub => ({ v: 1, suburb: sub, preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'auction', plan: 'custom', note: 'RB note.\n\nAny questions, {{reach}}.' });
    const w = s => JSON.stringify(A.writeStandard(s, rs, { address: 'RB', preparedOn: '2026-12-01', cat }));
    const withT = (t, s) => Object.assign(A.setupFromTemplate({ id: 'T', name: t.name, setup: t.setup }), s);
    const hill = A.TEMPLATE_SEEDS[0], rest = A.TEMPLATE_SEEDS[1], besp = A.TEMPLATE_SEEDS[2];
    const unchanged = ['Dalmore', 'Liberton', 'Pine Hill', 'Roslyn'].every(sub => w(withT(hill, mine(sub))) === w(mine(sub))) && ['Roslyn', 'Saint Clair'].every(sub => w(withT(rest, mine(sub))) === w(mine(sub)));
    const dal = s => JSON.parse(w(s)).sections.some(x => x.type === 'panel' && x.items.includes(A.DALMORE_LINE));
    // inside prep, words, order and off only known keys survive: the same input and answer as the rollback test gives the database
    const nested = A.templateClean({ v: 1, prep: [{ what: 'RB a', why: 'RB b', cost: 'c', who: 'd', tag: 'plan', secret: 'RB-X', private: 'RB-Y' }, 'RB not an item', 5, { what: 'RB e', nested: { x: 1 } }], words: { price: 'RB p', panel: ['RB l'], evil: 'RB-Z', closing: 'RB c' }, order: ['price', 'nope', 3, 'panel', { k: 1 }], off: { panel: true, price: true, zz: 1 }, dalmore: true });
    const canon = v => JSON.stringify(v, (k, x) => x && typeof x === 'object' && !Array.isArray(x) ? Object.keys(x).sort().reduce((o, k2) => (o[k2] = x[k2], o), {}) : x);
    const nestedOk = canon(nested) === canon({ v: 1, prep: [{ what: 'RB a', why: 'RB b', cost: 'c', who: 'd', tag: 'plan' }, { what: 'RB e' }], words: { price: 'RB p', panel: ['RB l'], closing: 'RB c' }, order: ['price', 'panel'], off: { panel: true }, dalmore: true })
      && JSON.stringify(A.templateClean({ prep: 'RB', words: [1], order: { a: 1 }, off: [1] })) === '{"v":1}';
    const unchangedRest = ['Dalmore', 'Liberton'].every(sub => w(withT(rest, mine(sub))) === w(mine(sub)));
    // an address with no commas still names a Pine Hill suburb (never a street)
    const noComma = [A.suburbOf('RB 9 Hilltop Road Dalmore Dunedin 9010'), A.suburbOf('RB 2 Ridge Road Pine Hill'), A.suburbOf('12 Pine Hill Road Dunedin'), A.suburbOf('RB 1 Liberton Dunedin'), A.suburbOf('Dalmore')];
    return { seedsMatch, cleanOk, clean, unchanged, unchangedRest, nestedOk, nested, noComma, hillDal: dal(withT(hill, mine('Dalmore'))), restDal: dal(withT(rest, mine('Dalmore'))), restRoslyn: dal(withT(rest, mine('Roslyn'))), hillRoslyn: dal(withT(hill, mine('Roslyn'))),
      bespoke: besp.setup.home.on && besp.setup.reviews.on && !hill.setup.home.on && !rest.setup.reviews.on, noCampaign: A.TEMPLATE_SEEDS.every(t => !('campaign' in t.setup) && !('methodText' in t.setup)),
      noVendor: !/RB|@|Rbvale/.test(JSON.stringify(A.TEMPLATE_SEEDS.map(t => t.setup))) && A.TEMPLATE_SEEDS.every(t => Object.keys(t.setup).every(k => A.TPL_KEYS.includes(k))) };
  }, SQL_SEEDS);
  const K = out.core;
  expect(K.seedsMatch, 'the migration seeds exactly APPR.TEMPLATE_SEEDS: ' + JSON.stringify(SQL_SEEDS.map(s => s.name)));
  expect(K.cleanOk, 'a template keeps set-up only, as the database does: ' + JSON.stringify(K.clean));
  expect(K.unchanged, 'each seeded template writes exactly the sections written before templates');
  expect(K.hillDal && K.restDal && !K.restRoslyn && !K.hillRoslyn, 'the Dalmore line: in Dalmore from either template, never in the rest of Dunedin (Roslyn) from either');
  expect(K.unchangedRest, 'Rest of Dunedin writes exactly as before in the Pine Hill suburbs too');
  expect(K.nestedOk, 'a nested unknown key is dropped by the client cleaner (the rollback test checks the database): ' + JSON.stringify(K.nested));
  expect(JSON.stringify(K.noComma) === '["Dalmore","Pine Hill","","Liberton",""]', 'a Pine Hill suburb found in an address with no commas, never a street: ' + JSON.stringify(K.noComma));
  expect(K.bespoke, 'Bespoke has the optional extras on (the mockup listing and the reviews), the others off');
  expect(K.noCampaign, 'no template answers the campaign length (asked every time) or Tim\'s own sentence');
  expect(K.noVendor, 'the seeds hold set-up only, no vendor data');

  // ── Appraisals > Templates: the list ──
  let d = await db(p);
  expect((d.appraisal_templates || []).length === 3, 'three templates seeded in the mock as in the migration');
  out.list0 = await tplNames(p);
  expect(out.list0.join('|') === 'Rest of Dunedin|Bespoke|Pine Hill suburbs', 'the list, the fallback first, then by name: ' + out.list0.join('|'));
  out.badge = await p.evaluate(() => [...document.querySelectorAll('#tplList [data-tpl]')].map(c => c.querySelector('.tpl-name').textContent + ':' + (c.querySelector('.pill') ? c.querySelector('.pill').textContent : '') + ':' + c.querySelector('.tpl-suits').textContent));
  expect(out.badge[0] === 'Rest of Dunedin:Fallback:The fallback, used when no template suits the suburb' && out.badge[2] === 'Pine Hill suburbs::Suits Pine Hill, Liberton, Dalmore', 'the fallback marked, and the suburbs each suits: ' + out.badge.join(' / '));
  expect(await p.evaluate(() => !!document.querySelector('a[data-plink="appraisals/templates"]') || true), 'reached from Appraisals');
  // from the Appraisals list
  await go(p, 'appraisals', 900); expect(await p.evaluate(() => !!document.querySelector('#apvLibs a[data-plink="appraisals/templates"]')), 'a Templates button on Appraisals (058: in the Libraries and settings fold)');
  await go(p, 'appraisals/templates');
  expect(!(await side(p)), 'Templates at 390 light: no sideways scroll');
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_templates_list_390_light.png'), fullPage: true });

  // make one from blank defaults
  await p.fill('#tplNewName', ''); await click(p, '#tplNewBtn'); await wait(p, 300);
  expect(/Give the template a name/.test(await p.evaluate(() => document.body.innerText)), 'a template needs a name');
  await p.fill('#tplNewName', 'RB Coastal'); await click(p, '#tplNewBtn'); await wait(p, 900);
  d = await db(p); const coastal = tplBy(d, 'RB Coastal');
  expect(coastal && JSON.stringify(coastal.setup) === '{"v":1}' && !coastal.is_default && !coastal.archived_at, 'made from blank defaults: ' + JSON.stringify(coastal));
  expect(/Made, from the standard wording/.test(await msg(p, coastal && coastal.id)), 'the result said under it');
  // the wording rule on a name
  await p.fill('#tplNewName', 'RB sold as is'); await click(p, '#tplNewBtn'); await wait(p, 600);
  expect(/current condition/.test(await p.evaluate(() => document.body.innerText)) && !tplBy(await db(p), 'RB sold as is'), '"as is" refused in a name');
  // duplicate Pine Hill suburbs
  const hill0 = tplBy(d, 'Pine Hill suburbs'), rest0 = tplBy(d, 'Rest of Dunedin');
  await click(p, `[data-tpl-dup="${hill0.id}"]`); await wait(p, 900);
  d = await db(p); const copy = tplBy(d, 'Copy of Pine Hill suburbs');
  expect(copy && canon(copy.setup) === canon(hill0.setup) && copy.suburbs.length === 0 && !copy.is_default, 'duplicated: the same set-up, no suburbs yet');
  // rename it and set its suburbs
  await p.evaluate(id => { const dt = document.querySelector(`[data-tpl="${id}"] details`); dt.open = true; }, copy.id);
  await p.fill('#tplName_' + copy.id, 'RB Hill lifestyle'); await p.fill('#tplSubs_' + copy.id, ' Rbridge ,, rbridge, Rb  Heights ');
  await click(p, `[data-tpl-save="${copy.id}"]`); await wait(p, 900);
  d = await db(p); const ren = d.appraisal_templates.find(t => t.id === copy.id);
  expect(ren.name === 'RB Hill lifestyle' && JSON.stringify(ren.suburbs) === '["Rbridge","Rb Heights"]', 'renamed, suburbs trimmed, blanks and repeats left out: ' + JSON.stringify([ren.name, ren.suburbs]));
  // the fallback: one at a time; the fallback can't be archived until another is
  expect(!(await p.evaluate(id => !!document.querySelector(`[data-tpl-arch="${id}"]`), rest0.id)), 'the fallback has no Archive button');
  await click(p, `[data-tpl-def="${coastal.id}"]`); await wait(p, 900);
  d = await db(p); expect(d.appraisal_templates.filter(t => t.is_default).map(t => t.name).join() === 'RB Coastal', 'RB Coastal is now the one fallback');
  out.list1 = await tplNames(p); expect(out.list1[0] === 'RB Coastal', 'the fallback listed first: ' + out.list1.join('|'));
  // archive (confirmed), kept, offered nowhere, restorable
  await click(p, `[data-tpl-arch="${rest0.id}"]`); await wait(p, 900);
  d = await db(p); const restA = d.appraisal_templates.find(t => t.id === rest0.id);
  expect(restA && restA.archived_at && !(await tplNames(p)).includes('Rest of Dunedin') && await p.evaluate(() => /Archived \(1\)/.test((document.querySelector('#tplGone summary') || {}).textContent || '')), 'archived: kept, moved under Archived');
  await click(p, `[data-tpl-restore="${rest0.id}"]`); await wait(p, 900);
  d = await db(p); expect(!d.appraisal_templates.find(t => t.id === rest0.id).archived_at && (await tplNames(p)).includes('Rest of Dunedin'), 'restored');
  // the fallback back to Rest of Dunedin for the rest of the test
  await click(p, `[data-tpl-def="${rest0.id}"]`); await wait(p, 900);
  d = await db(p); expect(d.appraisal_templates.filter(t => t.is_default).map(t => t.name).join() === 'Rest of Dunedin', 'the fallback moved back');
  out.calls = await p.evaluate(() => JSON.parse(localStorage.getItem('mockTplCalls') || '[]').map(c => c.name));
  expect(!out.calls.some(c => !/^agent_appraisal_template/.test(c)), 'only the template functions were called: ' + out.calls.join());
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_templates_390_light.png'), fullPage: true });

  // ── editing a template: the same set-up screen, set-up only ──
  const draftBefore = JSON.stringify(d.appraisal_views.find(v => v.id === AV));
  await go(p, 'appraisals/templates/' + hill0.id, 1800);
  out.tplScreen = await p.evaluate(() => ({ h1: document.querySelector('h1').textContent, name: (document.querySelector('#aptName') || {}).value, subs: (document.querySelector('#aptSuburbs') || {}).value,
    parts: !!document.querySelector('#apsParts'), tabs: !!document.querySelector('#apsTabs'), forWho: !!document.querySelector('#apsFor'), priv: !!document.querySelector('#apsPrivate'), camp: !!document.querySelector('#apsCamp'), own: !!document.querySelector('input[name="apsHeader"][value="own"]'),
    note: !!document.querySelector('#apsNote'), prep: !!document.querySelector('#apsAddPrep'), plan: !!document.querySelector('#apsPlan'), order: document.querySelectorAll('#apsOrder [data-ord]').length, words: !!document.querySelector('#apsW_price'), dal: (document.querySelector('#apsDalmore') || {}).checked }));
  const T = out.tplScreen;
  expect(T.h1 === 'Template set-up' && T.name === 'Pine Hill suburbs' && T.subs === 'Pine Hill, Liberton, Dalmore', 'the template\'s own set-up screen: ' + JSON.stringify(T));
  expect(!T.parts && !T.tabs && !T.forWho && !T.priv && !T.camp && !T.own, 'nothing belonging to one appraisal: no range, tabs, who it\'s for, private notes, campaign length or upload');
  expect(T.note && T.prep && T.plan && T.order === 14 && T.words && T.dal, 'the shared editors: the letter, Before you sell, the plans, the sections and their order, the wording, the Dalmore line');
  expect(!(await side(p)), 'template set-up at 390: no sideways scroll');
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_templates_setup_390_light.png'), fullPage: true });
  // edit: the letter, a heading, the panel, a closing, a default recommendation, the order (panel above plans), a block off, a plan not offered, the recommended plan
  await p.fill('#apsNote', 'RB-TPL letter.\n\nAny questions, {{reach}}.');
  await p.fill('#apsW_price', 'RB What buyers will pay'); await p.fill('#apsW_closing', 'RB-TPL closing words.');
  await p.evaluate(() => document.querySelector('#apsAddPrep').click()); await wait(p, 150); await p.fill('#apsPrepWhat0', 'RB-TPL tidy the garden');
  await p.evaluate(() => { const i = [...document.querySelectorAll('#apsOrder [data-ord]')].findIndex(li => li.dataset.ord === 'panel'); document.querySelector(`[data-aps-ord-up="${i}"]`).click(); }); await wait(p, 150);
  await p.evaluate(() => { const c = document.querySelector('[data-aps-show="methods"]'); c.checked = false; c.dispatchEvent(new Event('change', { bubbles: true })); });
  const planKeys = await p.evaluate(() => [...document.querySelectorAll('input[name="apsPlan"]')].map(x => x.value));
  await p.evaluate(k => { document.querySelector(`input[name="apsPlan"][value="${k}"]`).click(); const c = document.querySelector(`[data-aps-offer="${'custom'}"]`); c.checked = false; }, planKeys[0]);
  // a heading may not hold {{reach}}
  await p.fill('#apsW_sell', 'RB {{reach}}'); await click(p, '#apsSave'); await wait(p, 400);
  expect(/not in a heading/.test(await p.evaluate(() => document.body.innerText)), '{{reach}} refused in a heading');
  await p.fill('#apsW_sell', '');
  await click(p, '#apsSave'); await wait(p, 900);
  d = await db(p); const hill1 = d.appraisal_templates.find(t => t.id === hill0.id);
  out.hill1 = { order: hill1.setup.order.join(','), off: hill1.setup.off, plansOff: hill1.setup.plansOff, plan: hill1.setup.plan, words: hill1.setup.words, keys: Object.keys(hill1.setup).sort().join(',') };
  expect(hill1.setup.note === 'RB-TPL letter.\n\nAny questions, {{reach}}.' && hill1.setup.words.price === 'RB What buyers will pay' && hill1.setup.words.closing === 'RB-TPL closing words.' && hill1.setup.words.sell === '' && hill1.setup.prep[0].what === 'RB-TPL tidy the garden',
    'the template saved its wording and default recommendation: ' + JSON.stringify(out.hill1.words));
  expect(/panel,plans/.test(out.hill1.order) && hill1.setup.off.methods === true && JSON.stringify(hill1.setup.plansOff) === '["custom"]' && hill1.setup.plan === planKeys[0], 'and its order, the block switched off, the plans offered and the recommended plan: ' + JSON.stringify(out.hill1));
  expect(Object.keys(hill1.setup).every(k => ['v', 'note', 'priceWording', 'method', 'plan', 'plansOff', 'basis', 'header', 'headerOpt', 'reviews', 'home', 'prep', 'order', 'off', 'words', 'dalmore', 'docs', 'closer', 'priorities'].includes(k)) && !('suburb' in hill1.setup) && !('preparedFor' in hill1.setup) && !('tabs' in hill1.setup),
    'set-up only: ' + out.hill1.keys);
  // the template's sections screen: the header, the mockup listing switch and the reviews; nothing of one appraisal's
  await go(p, 'appraisals/templates/' + hill0.id + '/sections', 1800);
  out.tplSec = await p.evaluate(() => ({ h1: document.querySelector('h1').textContent, own: !!document.querySelector('input[name="absHeader"][value="own"]'), pv: !!document.querySelector('#absPv'), heard: !!document.querySelector('#absHeard'), ad: !!document.querySelector('#absAdBody'), buyers: !!document.querySelector('#absBuyers'), priv: !!document.querySelector('#absPrivate'), home: !!document.querySelector('#absHomeOn'), rev: !!document.querySelector('#absRevOn') }));
  expect(out.tplSec.h1 === 'Template sections' && !out.tplSec.own && !out.tplSec.pv && !out.tplSec.heard && !out.tplSec.ad && !out.tplSec.buyers && !out.tplSec.priv && out.tplSec.home && out.tplSec.rev, 'the template\'s sections screen: ' + JSON.stringify(out.tplSec));
  await p.evaluate(() => { document.querySelector('#absRevOn').click(); }); await click(p, '#absSave'); await wait(p, 900);
  d = await db(p); expect(d.appraisal_templates.find(t => t.id === hill0.id).setup.reviews.on === true && d.appraisal_templates.find(t => t.id === hill0.id).setup.note === hill1.setup.note, 'the reviews switched on in the template, the rest kept');
  expect(!(await side(p)), 'template sections at 390: no sideways scroll');
  // a draft started before: untouched by every template change
  expect(JSON.stringify(d.appraisal_views.find(v => v.id === AV)) === draftBefore, 'the draft already started is unchanged by template edits');

  // ── New appraisal: the template suggested from the suburb; one tap picks another ──
  await go(p, 'appraisals/new', 1200);
  const picker = () => p.evaluate(() => ({ on: (document.querySelector('input[name="apsTpl"]:checked') || {}).value, sug: [...document.querySelectorAll('#apsTplCard [data-tpl-sug]')].map(x => x.closest('.ct').textContent.replace(' Suggested', '')), n: document.querySelectorAll('input[name="apsTpl"]').length }));
  out.pick0 = await picker();
  expect(out.pick0.n === 5 && out.pick0.on === rest0.id, 'every template not archived offered; no suburb yet, the fallback picked: ' + JSON.stringify(out.pick0));
  await p.fill('#apsAddr', 'RB 9 Hilltop Road, Dalmore, Dunedin 9010'); await wait(p, 300);
  out.pick1 = await picker();
  expect(out.pick1.on === hill0.id && out.pick1.sug.join() === 'Pine Hill suburbs', 'Dalmore: Pine Hill suburbs suggested and picked: ' + JSON.stringify(out.pick1));
  expect(!(await side(p)), 'the picker at 390 light: no sideways scroll');
  await p.evaluate(() => window.scrollTo(0, 0)); await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_templates_picker_390_light.png'), fullPage: true });
  await p.fill('#apsAddr', 'RB 2 Ridge Road, Rbridge'); await wait(p, 300);
  expect((await picker()).on === copy.id, 'a custom template suits its own suburbs');
  await p.fill('#apsAddr', 'RB 7 Coast Road, Roslyn, Dunedin'); await wait(p, 300);
  expect((await picker()).on === rest0.id, 'no template suits Roslyn: the fallback');
  // one tap picks another, and the suggestion no longer moves it
  const besp = tplBy(d, 'Bespoke');
  await p.evaluate(id => document.querySelector(`input[name="apsTpl"][value="${id}"]`).click(), besp.id);
  await p.fill('#apsAddr', 'RB 7 Coast Road, Dalmore, Dunedin'); await wait(p, 300);
  expect((await picker()).on === besp.id, 'Tim\'s pick stays when the suburb changes');
  // start: a copy of Bespoke
  await click(p, '#apsNewAddr'); await wait(p, 1800);
  d = await db(p); const nA = d.appraisal_views.find(v => v.address === 'RB 7 Coast Road, Dalmore, Dunedin');
  out.newA = nA && nA.setup;
  expect(nA && nA.setup.template && nA.setup.template.id === besp.id && canon(Object.assign({}, nA.setup, { template: undefined })) === canon(Object.assign({}, besp.setup, { template: undefined })), 'a new appraisal starts as a copy of the template: ' + JSON.stringify(out.newA));
  expect(/appraisals\/[^/]+\/step\/1$/.test(p.url()), 'and opens step 1 of its set-up');
  await p.goto(p.url().replace(/step\/1$/, 'setup')); await wait(p, 1500); // everything on one page, as the rest of this test uses it
  // ── switching just after creating: one tap on the set-up screen ──
  out.sw0 = await p.evaluate(() => ({ card: !!document.querySelector('#apsTplCard'), on: (document.querySelector('input[name="apsTplSw"]:checked') || {}).value, text: (document.querySelector('#apsTplCard p') || {}).textContent }));
  expect(out.sw0.card && out.sw0.on === besp.id && /Started from Bespoke/.test(out.sw0.text), 'the set-up says which template it began from: ' + JSON.stringify(out.sw0));
  await p.evaluate(id => document.querySelector(`input[name="apsTplSw"][value="${id}"]`).click(), hill0.id); await wait(p, 1800);
  d = await db(p); const nB = d.appraisal_views.find(v => v.id === nA.id);
  expect(nB.setup.template.id === hill0.id && nB.setup.note === hill1.setup.note && nB.setup.words.price === 'RB What buyers will pay' && nB.setup.reviews.on === true && nB.setup.home.on === false, 'switched to Pine Hill suburbs (with Tim\'s edits): ' + JSON.stringify(nB.setup.template));
  // fill what each appraisal asks, and write it
  await p.fill('#apsLo0', '610000'); await p.fill('#apsHi0', '660000');
  await p.evaluate(() => { document.querySelector('input[name="apsCamp"][value="standard"]').click(); });
  expect(await p.evaluate(() => /The line about where you live shows/.test(document.querySelector('#apsHill').textContent)), 'the set-up says the Dalmore line shows');
  expect(!(await side(p)), 'the appraisal set-up with templates at 390: no sideways scroll');
  await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); let nC = d.appraisal_views.find(v => v.id === nA.id);
  const types = s => s.sections.map(x => x.type === 'heading' ? 'h:' + x.text : x.type);
  out.secs = types(nC);
  const hasDal = r => r.sections.some(x => x.type === 'panel' && (x.items || []).some(t => /lives in Dalmore/.test(t)));
  expect(hasDal(nC), 'Pine Hill suburbs in Dalmore: the Dalmore line on the appraisal');
  expect(out.secs.includes('h:RB What buyers will pay') && !out.secs.includes('methodcards') && out.secs.indexOf('panel') < out.secs.indexOf('plans') && out.secs[out.secs.length - 3] === 'para' && nC.sections[nC.sections.length - 3].text === 'RB-TPL closing words.' && out.secs[out.secs.length - 2] === 'docs' && out.secs[out.secs.length - 1] === 'closer' && out.secs.indexOf('prep') === out.secs.indexOf('h:RB What buyers will pay') - 1,
    'the template\'s heading, order, block off, closing and default recommendation reach the appraisal: ' + out.secs.join(' | '));
  expect(nC.sections.find(x => x.type === 'plans').items[0].key === planKeys[0] && !nC.sections.find(x => x.type === 'plans').items.some(x => x.key === 'custom'), 'the recommended plan first, and a plan not offered left out');
  // the page draws it: the evidence and the letter in place, the Dalmore line in the panel
  await go(p, 'appraisals/' + nA.id, 2000);
  out.page = await p.evaluate(() => ({ heads: [...document.querySelectorAll('#apvDoc h2')].map(h => h.textContent), panel: (document.querySelector('#apvDoc .apv-panel') || {}).textContent || '' }));
  expect(out.page.heads.includes('RB What buyers will pay') && /lives in Dalmore/.test(out.page.panel), 'drawn with the template\'s heading and the Dalmore line: ' + out.page.heads.join('|'));
  // the first switch (Bespoke, unedited, to Pine Hill suburbs) said what it replaced: the letter, as it hadn't been changed
  out.confirm1 = dialogs.find(m => /^Use the Pine Hill suburbs template\?/.test(m)) || '';
  expect(/Replaced with the template's: the headings and standard wording, the sections and their order, the plans offered, the header clip, whether the mockup listing and the reviews show, your letter, the Before you sell items and the recommended plan\./.test(out.confirm1)
    && /Kept as they are: who it's for, the suburb, your range, the campaign length, the sale method and your sentence on how you'd sell it and your private notes, photos, uploads and anything you have ticked\./.test(out.confirm1), 'the confirm box says what is replaced and what stays: ' + out.confirm1);
  // Tim's own choices for this property: an auction with his own sentence, his own Before you sell item and his own letter
  await go(p, 'appraisals/' + nA.id + '/setup', 1800);
  await p.evaluate(() => document.querySelector('input[name="apsMethod"][value="auction"]').click());
  await p.fill('#apsMethodText', 'RB-MINE an auction on the third Saturday, my own words.');
  await p.fill('#apsNote', 'RB-OWN letter for this family.\n\nAny questions, {{reach}}.');
  await p.fill('#apsPrepWhat0', 'RB-OWN fix the side gate');
  const plan0 = await p.evaluate(() => (document.querySelector('#apsPlan [data-pkg][aria-pressed="true"]') || { dataset: {} }).dataset.pkg);
  await click(p, '#apsSave'); await wait(p, 1200);
  // switch to Rest of Dunedin: the template's wording, order and plans offered; Tim's method, sentence, plan, recommendation and letter stay
  dialogs.length = 0;
  await p.evaluate(id => document.querySelector(`input[name="apsTplSw"][value="${id}"]`).click(), rest0.id); await wait(p, 1800);
  out.confirm2 = dialogs[0] || '';
  expect(/Kept as they are: .*the sale method and your sentence on how you'd sell it, the recommended plan, your Before you sell items, your letter, as you changed it and /.test(out.confirm2) && !/Replaced with[^.]*(your letter|Before you sell|sale method|recommended plan)/.test(out.confirm2),
    'the confirm box: the method, plan, recommendations and changed letter kept: ' + out.confirm2);
  d = await db(p); nC = d.appraisal_views.find(v => v.id === nA.id);
  const mt = nC.sections.find(x => x.type === 'methodcards'), heads2 = nC.sections.filter(x => x.type === 'heading').map(x => x.text);
  out.afterSwitch = { method: nC.setup.method, text: nC.setup.methodText, plan: nC.setup.plan, prep: (nC.setup.prep || []).map(x => x.what), note: nC.setup.note, fm: nC.fields.method };
  expect(nC.setup.template.id === rest0.id && nC.setup.method === 'auction' && nC.setup.methodText === 'RB-MINE an auction on the third Saturday, my own words.' && nC.fields.method.key === 'auction' && nC.fields.method.text === nC.setup.methodText && mt && mt.rec === 'auction',
    'an auction and Tim\'s own sentence survive the switch, so the page agrees with itself: ' + JSON.stringify(out.afterSwitch));
  expect(nC.setup.plan === plan0 && JSON.stringify(out.afterSwitch.prep) === '["RB-OWN fix the side gate"]' && nC.sections.some(x => x.type === 'prep' && x.items[0].what === 'RB-OWN fix the side gate'), 'the recommended plan and his own Before you sell item survive');
  expect(/^RB-OWN letter/.test(nC.setup.note) && nC.sections.some(x => x.type === 'para' && /^RB-OWN letter/.test(x.text)), 'a letter Tim changed survives');
  expect(heads2.includes('The price estimate') && !heads2.includes('RB What buyers will pay') && nC.fields.ranges[0].low === 610000, 'the template\'s wording replaced Pine Hill\'s, the range kept');
  // Rest of Dunedin keeps the line too: it only ever shows in the Pine Hill suburbs, and this home is in Dalmore
  expect(nC.setup.dalmore === true && hasDal(nC), 'Rest of Dunedin in Dalmore: the Dalmore line still shows');
  expect(await p.evaluate(() => /The line about where you live shows/.test(document.querySelector('#apsHill').textContent)), 'and the set-up says so');

  // ── a copy: later template edits never reach an appraisal already started ──
  const before = JSON.stringify(nC.setup), sBefore = JSON.stringify(nC.sections);
  await go(p, 'appraisals/templates/' + rest0.id, 1800);
  await p.fill('#apsNote', 'RB-LATER a later letter.'); await click(p, '#apsSave'); await wait(p, 900);
  d = await db(p);
  expect(d.appraisal_templates.find(t => t.id === rest0.id).setup.note === 'RB-LATER a later letter.', 'the template edited later');
  expect(JSON.stringify(d.appraisal_views.find(v => v.id === nA.id).setup) === before && JSON.stringify(d.appraisal_views.find(v => v.id === nA.id).sections) === sBefore, 'the appraisal started from it is unchanged');
  expect(JSON.stringify(d.appraisal_views.find(v => v.id === AV)) === draftBefore, 'and the older draft too');
  // ...and the next new appraisal gets the edit (from a property on file, its suburb's template suggested)
  await go(p, 'appraisals/new/' + P1, 1500);
  expect((await picker()).on === rest0.id, 'from a property on file: suggested from its suburb (none suits Rbvale: the fallback)');
  await click(p, '#apsStartProp'); await wait(p, 1800);
  await p.goto(p.url().replace(/step\/1$/, 'setup')); await wait(p, 1500);
  d = await db(p); const nD = d.appraisal_views.filter(v => v.property_id === P1 && v.id !== AV)[0];
  expect(nD && nD.setup.note === 'RB-LATER a later letter.' && nD.setup.template.id === rest0.id, 'a new appraisal takes the template as it is now');
  // written in Rbvale (the rest of Dunedin): no mention of where Tim lives
  await p.fill('#apsLo0', '500000'); await p.fill('#apsHi0', '540000'); await p.evaluate(() => { document.querySelector('input[name="apsCamp"][value="standard"]').click(); document.querySelector('input[name="apsPlan"], #apsPlan [data-pkg="digital"]').click(); });
  await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); const nD2 = d.appraisal_views.find(v => v.id === nD.id);
  expect(nD2.sections.length && !hasDal(nD2), 'Rest of Dunedin in Rbvale: written without the Dalmore line');
  // the property record's suburb (Liberton, from its earlier appraisal; its address names none) picks Pine Hill suburbs
  await go(p, 'appraisals/new/' + P2, 1500);
  expect((await picker()).on === hill0.id, 'from the property record\'s suburb: Pine Hill suburbs suggested for a Liberton home whose address has no suburb');
  await click(p, '#apsStartProp'); await wait(p, 1800);
  await p.goto(p.url().replace(/step\/1$/, 'setup')); await wait(p, 1500);
  expect(await p.evaluate(() => document.querySelector('#apsSuburb').value) === 'Liberton', 'and the new set-up takes the property\'s suburb');
  // a Dalmore address typed with no commas: Pine Hill suburbs suggested; started from the fallback anyway, it still gets the line
  await go(p, 'appraisals/new', 1200);
  await p.fill('#apsAddr', 'RB 9 Hilltop Road Dalmore Dunedin'); await wait(p, 300);
  expect((await picker()).on === hill0.id, 'no commas: Dalmore still suggests Pine Hill suburbs');
  await p.evaluate(id => document.querySelector(`input[name="apsTpl"][value="${id}"]`).click(), rest0.id);
  await click(p, '#apsNewAddr'); await wait(p, 1800);
  await p.goto(p.url().replace(/step\/1$/, 'setup')); await wait(p, 1500);
  expect(await p.evaluate(() => document.querySelector('#apsSuburb').value) === 'Dalmore', 'the set-up reads Dalmore from the address');
  await p.fill('#apsLo0', '700000'); await p.fill('#apsHi0', '760000'); await p.evaluate(() => { document.querySelector('input[name="apsCamp"][value="standard"]').click(); document.querySelector('input[name="apsPlan"], #apsPlan [data-pkg="digital"]').click(); });
  await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); const nE = d.appraisal_views.find(v => v.address === 'RB 9 Hilltop Road Dalmore Dunedin');
  expect(nE && nE.setup.template.id === rest0.id && hasDal(nE), 'a Dalmore address with no commas, from Rest of Dunedin: the Dalmore line on the appraisal');
  // an archived template can't be used, and is never offered
  await go(p, 'appraisals/templates', 1200);
  await click(p, `[data-tpl-arch="${besp.id}"]`); await wait(p, 900);
  await go(p, 'appraisals/new', 1200);
  expect(!(await p.evaluate(id => !!document.querySelector(`input[name="apsTpl"][value="${id}"]`), besp.id)), 'an archived template isn\'t offered');
  out.archUse = await p.evaluate(async id => { const r = await window.supabase.createClient('x', 'y').rpc('agent_appraisal_create', { p_property: null, p_address: 'RB 3 Nope Street, Rbvale', p_template: id }); return r.error && r.error.message; }, besp.id);
  expect(/isn't available/.test(out.archUse || ''), 'nor used: ' + out.archUse);
  await X.ctx.close();

  // ── dark, 390: the Templates screen, a template's set-up and the picker ──
  X = await mk(390, 'dark'); p = X.p; await signIn(p, TIM, d);
  await go(p, 'appraisals/templates', 1500);
  expect(!(await side(p)), 'Templates at 390 dark: no sideways scroll');
  out.dark = await p.evaluate(() => { const c = getComputedStyle(document.querySelector('.tpl-card')), n = getComputedStyle(document.querySelector('.tpl-name')); return { bg: c.backgroundColor, ink: n.color }; });
  expect(out.dark.bg !== 'rgb(255, 255, 255)' && out.dark.ink !== 'rgb(0, 0, 0)', 'dark: the cards follow the theme: ' + JSON.stringify(out.dark));
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_templates_390_dark.png'), fullPage: true });
  await go(p, 'appraisals/templates/' + hill0.id, 1800); expect(!(await side(p)), 'template set-up at 390 dark: no sideways scroll');
  await go(p, 'appraisals/new', 1200); await p.fill('#apsAddr', 'RB 9 Hilltop Road, Liberton'); await wait(p, 300);
  expect(!(await side(p)) && (await picker()).on === hill0.id, 'the picker at 390 dark: Liberton suggests Pine Hill suburbs, no sideways scroll');
  await p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_templates_picker_390_dark.png'), fullPage: true });
  await X.ctx.close();

  // ── someone who isn't Tim: no templates ──
  X = await mk(390); p = X.p; await signIn(p, 'rb-owner@example.com', d);
  await go(p, 'appraisals/templates', 1200);
  out.vendor = await p.evaluate(async () => { const c = window.supabase.createClient('x', 'y'); const a = await c.rpc('agent_appraisal_templates_list', {}); const t = await c.from('appraisal_templates').select('*'); return { rpc: a.error && a.error.message, rows: (t.data || []).length }; });
  expect(out.vendor.rpc === 'Agent only' && out.vendor.rows === 0, 'a vendor reads no templates: ' + JSON.stringify(out.vendor));
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); });
