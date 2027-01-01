// Build your own marketing plan, on page two of an appraisal (118, look 16; Tim, 28 December 2026: "completed right there at the appraisal", "they can
// do it on their own link and I can review it and uh, make corrections after the fact as well"), against the mock database with made-up people only.
// Covers, at 390 px: (0) the money (plan-core.js); (1) a seller's list on their own link: open from the start with the packages as buttons (look 21, 132), the total,
// the saving kept when adding and never a dearer list for taking something out, work as a quote, the example picture, kept through a reload and with no signal, sent; (2) two owners' lists stay
// apart; (3) Tim's check: what each changed, where they differ, a quote, "Save and show them", a list that came in meanwhile, a package chosen in Your
// campaign; (4) what each seller then sees; (5) closed once an agreement is out; (6) presenting it, with nothing sent; (7) the example pictures; (8) an
// older sent copy keeps its old card. No sideways scroll, light and dark. Screenshots: tests/out/plan_*.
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
const AV = '11111111-aaaa-4aaa-8aaa-0000000000e6', P1 = '22222222-bbbb-4bbb-8bbb-0000000000e6';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com', OTHER = 'rb-other@example.com', WORK = 'Repaint the lounge', EX = 'about/example-photosign-abc123.jpg';
const SETUP = { v: 1, suburb: 'Saint Clair', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', prep: [{ what: WORK, why: 'It is tired' }], tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: '4 Example Road, Saint Clair', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000e6', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now },
    { id: '44444444-dddd-4ddd-8ddd-0000000000e7', property_id: P1, position: 2, legal_name: 'Casey Rbother', pref_name: 'Casey', email: OTHER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [{ id: 'FT', property_id: P1, key: 'title_type', value: 'Freehold', source: 'council', source_detail: '', created_at: now }],
  property_profile: [{ property_id: P1, key: 'title_type', value_id: 'FT', chosen_by: 'tim', chosen_at: now, ticked: true }], tap_list_extras: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '4 Example Road, Saint Clair', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [], asks: { v: 1, mode: 'none' } }],
  appraisal_comps: [],
  appraisal_media: [], storage_objects: { [EX]: { bucket: 'site-public', mime: 'image/png', size: 70, at: now } },
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], example_pictures: { photosign: { path: EX, at: now } }, updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], appraisal_reports: [], market_sales: [] });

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
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|sent copy never changes/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `plan_${n}.png`), fullPage: true });
  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) await el.screenshot({ path: path.join(__dirname, 'out', `plan_${n}.png`) }); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  // a change made behind an open page, as another tab or request would leave it: in the mock's own data (the page's copy of the database)
  const behind = (p, fn) => p.evaluate(s => { (new Function('d', s))(window.__mockDB); }, fn);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); }, [seed || null, email, TIM]); };

  const txt = (p, s) => p.evaluate(x => { const e = document.querySelector(x); return e ? e.innerText.replace(/\s+/g, ' ').trim() : null; }, s);
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, error: r.error && r.error.message }; }, [n, a]);
  // one you can have several of has a minus and a plus in the open list, so "ticked" there is one or more
  const on = (p, id) => p.evaluate(x => { const t = document.querySelector(`#aplList [data-tick="${x}"]`), q = document.querySelector(`#aplList [data-item="${x}"] .apl-qty span`); return t ? t.checked : !!q && parseInt(q.textContent, 10) > 0; }, id);
  const tick = async (p, id, yes) => { if (await p.$(`#aplList [data-item="${id}"] .apl-qty`) && !(await p.$(`#aplList [data-tick="${id}"]`))) { const b = `#aplList [data-item="${id}"] [data-step="${yes === false ? -1 : 1}"]`; do { await p.click(b); await wait(p, 80); } while (yes === false && await on(p, id)); expect(await on(p, id) === (yes !== false), 'changed ' + id); return; } await p.evaluate(x => { const e = document.querySelector(`#aplList [data-tick="${x}"]`); const d = e.closest('details'); if (d) d.open = true; }, id); await p.click(`#aplList .apl-l:has([data-tick="${id}"])`); await wait(p, 120); expect(await p.isChecked(`[data-tick="${id}"]`) === (yes !== false), 'ticked ' + id); };
  const page2 = async p => { await p.click('.apv-pagetab[data-apv-page="2"]'); await wait(p, 400); }, next = async p => { await p.evaluate(() => [...document.querySelectorAll('.apv-next button')].find(b => b.offsetParent).click()); await wait(p, 400); };   // the price is a page of its own from look 20 (128)
  const build = async (p, k) => { if (!(await p.$('#aplPack'))) await p.click(`[data-plan-build="${k || 'custom'}"]`); else if (k) await p.click(`#aplPack [data-pkg="${k}"]`); await wait(p, 300); };   // open already from look 21: a package is a button

  // ── 0. the money ──
  const vm = require('vm'), C = {}; C.window = C; vm.createContext(C); vm.runInContext(cat, C); vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'plan-core.js'), 'utf8'), C); const A = C.APL, prem = A.start('premium', 'tm_mid', 2);   // list 2: the rule a copy sent at it keeps. Today's is marketing-list-core.test.js
  { const list = vm.runInContext('PACKAGES', C); ['digital', 'premium', 'elite'].forEach(k => expect(A.price(A.start(k, 'tm_mid')).total === list[k].price + 425, k + ' costs what it says, with the LIM'));
    const up = A.price(A.set(prem, 'x_twilight', 1)), item = vm.runInContext('ITEMS.x_twilight.price', C), was = A.price(prem), out1 = A.price(A.set(prem, 'star2', 0));
    expect(was.saving > 0 && up.total === was.total + item && up.saving === was.saving, 'adding keeps the saving: ' + JSON.stringify(up));
    expect(out1.total === Math.min(out1.items, was.total) && out1.total <= was.total, 'taking something out never costs more: ' + JSON.stringify(out1));
    expect(!A.set(prem, 'rc_plat', 1).sel.rc_dx, 'Platinum already includes Digital Exposure'); expect(A.set(prem, 'star4', 9).sel.star4 === 4, 'no more than there are');
    const q = A.price(Object.assign(A.set(prem, 'x_twilight', 1), { prep: ['Paint'] })); expect(q.ask === 1, 'work with no price is a quote: ' + JSON.stringify(q)); out.premium = was.total; }

  // ── the appraisal, written and sent to both owners ──
  const X = await mk(390), p = X.p; await signIn(p, TIM, SEED()); await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 690000, high: 740000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  const draftDb = await db(p);

  // ── 6. presenting it, nothing sent yet: it becomes the home's package; another one there is asked about first ──
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 2200); await page2(p); await build(p); await shot(p, 'present_390');
  expect((await txt(p, '#aplSend')) === 'Use this plan', 'his own button'); await tick(p, 'x_twilight'); await p.click('#aplSend'); await wait(p, 900);
  let tl = (await db(p)).property_timelines.find(t => t.property_id === P1); out.present = tl && tl.campaign_package;
  expect(tl && tl.campaign_package && tl.campaign_package.items.x_twilight === 1, 'kept as the home\'s package: ' + JSON.stringify(out.present));
  expect(/Your campaign starts from it/.test(await txt(p, '.apl-said')), 'and he is told');
  await p.reload(); await wait(p, 2200); await page2(p); await wait(p, 300); expect(/^The plan so far/.test(await txt(p, '#aplSettled') || ''), 'opened again: what they agreed is still there: ' + await txt(p, '#aplSettled')); await build(p);
  expect(await p.isChecked('[data-tick="x_twilight"]') && /This is your list so far/.test(await txt(p, '#aplBuild')), 'and the builder carries on from it');
  await behind(p, `d.property_timelines.find(t => t.property_id === '${P1}').campaign_package = { pkg: 'elite', items: { photosign: 1 } };`); await p.click('#aplSend'); await wait(p, 700);
  expect(/^A plan has already been chosen for this home\. Tap again/.test(await txt(p, '#aplNote')), 'another package there: asked first: ' + await txt(p, '#aplNote'));
  await p.click('#aplSend'); await wait(p, 900); tl = (await db(p)).property_timelines.find(t => t.property_id === P1); expect(tl.campaign_package.items.x_twilight === 1, 'and a second tap does it');
  await signIn(p, TIM, draftDb);

  // ── send ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500); const SN = (await db(p)).appraisal_snapshots[0]; out.look = SN && SN.content.look;
  expect(SN && SN.content.look === 21 && Object.keys(SN.content.examples || {}).join() === 'photosign' && /^appraisals\/.*\/site\//.test(SN.content.examples.photosign), 'sealed at look 21 with its own copy of the example: ' + JSON.stringify(SN && SN.content.examples));

  // ── 1. a seller's own list, on their own link ──
  const Y = await mk(390), y = Y.p; await signIn(y, OWNER, await db(p)); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2200);
  const pages = () => y.evaluate(() => ({ on: [...document.querySelectorAll('.apv-pagetab')].map(b => b.getAttribute('aria-pressed')).join(), price: !!document.querySelector('.apv-opinion').offsetParent, plans: [...document.querySelectorAll('[data-plan-box], .apv-packs')].some(x => x.offsetParent && x.getBoundingClientRect().height > 40), docs: !!document.querySelector('[data-docs], .apv-docs')?.offsetParent, chips: [...document.querySelectorAll('.apv-chip')].filter(c => c.offsetParent).map(c => c.textContent).join('|') }));
  let g = await pages(); out.page1 = g; expect(g.on === 'true,false,false,false' && !g.price && !g.plans && !/Campaign/.test(g.chips), 'page one: neither the price nor anything of page two: ' + JSON.stringify(g)); await shot(y, 'seller_page1_390');
  await next(y); g = await pages(); out.pagePrice = g; expect(g.price && !g.plans && !/Campaign/.test(g.chips), 'then the price, on its own: ' + JSON.stringify(g));
  await next(y); g = await pages(); out.page2 = g; expect(g.on === 'false,false,true,false' && !g.price && g.plans, 'page two: ' + JSON.stringify(g)); expect(await y.evaluate(() => { const r = document.querySelector('.apv-pages').getBoundingClientRect(); return r.top >= 0 && r.top < 300; }), 'and starts at its top');
  await y.click('.apv-pagetab[data-apv-page="1"]'); await wait(y, 200); expect((await pages()).on === 'true,false,false,false', 'and back'); await y.emulateMedia({ media: 'print' }); g = await pages(); expect(g.price && g.plans, 'printed: both'); await y.emulateMedia({ media: 'screen' });
  await page2(y); await shot(y, 'seller_page2_390');
  expect(!(await y.$('[data-plan-build]:visible')) && await y.isVisible('#aplPack [data-tick="photosign"]'), 'the list is open, with no button to open it'); await build(y);
  expect(/Build your own, or take a package\./.test(await txt(y, '#aplBuild')) && /Tim recommends Premium/.test(await txt(y, '.pk-un')) && (await y.getAttribute('#aplPack [data-pkg=""]', 'aria-pressed')) === 'true' && (await txt(y, '#aplTot')).startsWith('$425 incl. GST'), 'starts on their own list, with what he recommends said: ' + await txt(y, '#aplTot'));
  expect((await y.$$('#aplList .apl-pic')).length === 1, 'the one example there is'); await y.click('#aplList .apl-pic'); await wait(y, 400); out.example = await y.evaluate(() => { const l = document.querySelector('.lbx'); return l ? l.innerText : ''; });
  expect(/an example, not your home/.test(out.example), 'and it says it is an example: ' + out.example); await y.keyboard.press('Escape'); await wait(y, 200);
  await y.click('#aplSend'); await wait(y, 400); expect(/^Choose a package, or tick at least one thing, first\./.test(await txt(y, '#aplNote')) && !((await db(y)).appraisal_vendor_plans || []).length, 'an empty list isn\'t sent: ' + await txt(y, '#aplNote'));
  await tick(y, 'x_twilight'); await tick(y, 'photosign'); expect((await txt(y, '#aplTot')).startsWith('$859 incl. GST'), 'each thing at its price: ' + await txt(y, '#aplTot'));
  await y.click('.apl-l:has([data-work="0"])'); await wait(y, 100); expect(/plus 1 quote/.test(await txt(y, '#aplTot')), 'work is a quote to come: ' + await txt(y, '#aplTot'));
  await tick(y, 'star2'); await tick(y, 'star2', false); expect((await txt(y, '#aplTot')).startsWith('$859 incl. GST'), 'on and off again: ' + await txt(y, '#aplTot'));
  out.tall = await y.evaluate(() => Math.min(...[...document.querySelectorAll('#aplBuild button, #aplBuild summary, #aplBuild label')].filter(e => e.offsetParent).map(e => e.getBoundingClientRect().height))); expect(out.tall >= 44, 'easy to tap: ' + out.tall);
  expect(!(await side(y)), 'no sideways scroll'); await shotEl(y, '#aplBuild', 'seller_list_390_light');
  await y.reload(); await wait(y, 2000); await page2(y); await build(y);
  expect(await y.isChecked('[data-tick="x_twilight"]') && !(await on(y, 'star2')) && await y.isChecked('[data-work="0"]'), 'their ticks are kept');
  await y.evaluate(() => localStorage.setItem('mockOffline', '1')); await y.click('#aplSend'); await wait(y, 700); expect(/^Not sent: there's no signal\. Your ticks are kept/.test(await txt(y, '#aplNote')), 'no signal: ' + await txt(y, '#aplNote'));
  await y.evaluate(() => localStorage.removeItem('mockOffline')); await y.click('#aplSend'); await wait(y, 1200); await shotEl(y, '#aplMine', 'seller_sent_390');
  let D = await db(y), P = D.appraisal_vendor_plans || []; out.sent = P.map(x => x.plan);
  expect(P.length === 1 && P[0].plan.sel.x_twilight === 1 && !P[0].plan.sel.star2 && !P[0].plan.base && (P[0].plan.prep || []).join() === WORK, 'sent to Tim: ' + JSON.stringify(out.sent)); expect(/Nothing is booked, and there's nothing to pay/.test(await txt(y, '#aplMine')), 'and says what happens next');
  expect((D.appraisal_events || []).filter(e => e.kind === 'plan_built').length === 1, 'Tim is told once');

  // ── 2. the other owner: their own list, and nothing of the first one's ──
  const Z = await mk(390), z = Z.p; await signIn(z, OTHER, D); await z.goto(OB + '?appraisal=' + AV); await wait(z, 2200); await page2(z);
  expect(!(await z.$('#aplMine')) && !(await z.$('#aplSettled')), 'nothing of the other owner\'s list shows'); await build(z, 'digital'); expect((await z.getAttribute('#aplPack [data-pkg="digital"]', 'aria-pressed')) === 'true' && (await txt(z, '#aplTot')).startsWith('$2,925 incl. GST'), 'another package, in one tap: ' + await txt(z, '#aplTot'));
  await z.click('#aplSend'); await wait(z, 1200); D = await db(z); expect(D.appraisal_vendor_plans.filter(x => !x.superseded_at).length === 2, 'two lists, kept apart');

  // ── 3. Tim's check ──
  await signIn(p, TIM, D); await p.goto(PB); await wait(p, 1800); out.home = await p.evaluate(() => { const e = [...document.querySelectorAll('main button, main a, main li')].filter(x => /marketing|plan/i.test(x.innerText)); return e.map(x => x.tagName + ': ' + x.innerText.replace(/\s+/g, ' ').slice(0, 120)); });
  expect(out.home.some(x => /^LI: Robin built their own marketing plan/.test(x)), 'Home says so: ' + JSON.stringify(out.home));
  await p.evaluate(() => [...document.querySelectorAll('main li')].find(x => /^Robin built their own/.test(x.innerText)).querySelector('button, a').click()); await wait(p, 1200); expect(p.url().endsWith('/plan'), 'and Open goes to his check: ' + p.url());
  await p.goto(PB + 'appraisals/' + AV + '/plan'); await wait(p, 1500); await shot(p, 'check_390'); const c1 = await txt(p, '#aplCheck'); out.check = c1.slice(0, 900);
  expect(/Robin's list/.test(c1) && /Casey's list/.test(c1) && /Built item by item: \$859 incl\. GST, plus 1 quote/.test(c1) && /Digital: \$2,925 incl\. GST/.test(c1) && /Twilight photography\s*Yes\s*No/.test(c1) && c1.includes(WORK), 'what each chose: ' + out.check);
  expect(/Where they differ/.test(c1) && !(await p.$('#aplList')), 'they differ, so he picks where to start'); await p.click('[data-start="0"]'); await wait(p, 500);
  await p.fill('[data-quote="' + WORK + '"]', '1,250'); await wait(p, 200); expect(!/plus 1 quote/.test(await txt(p, '#aplTot')), 'his quote counts: ' + await txt(p, '#aplTot')); await tick(p, 'star2');
  await p.reload(); await wait(p, 1500); expect((await p.inputValue('[data-quote="' + WORK + '"]')) === '1250' && /You were part way through this/.test(await txt(p, '#aplNote')), 'kept while he is away'); expect(!(await side(p)), 'his page: no sideways scroll'); await shot(p, 'check_working_390');
  // a new list comes in meanwhile: nothing is settled over it
  await behind(p, `const o = d.appraisal_vendor_plans.find(x => x.email === '${OTHER}'); o.superseded_at = new Date().toISOString(); d.appraisal_vendor_plans.push(Object.assign({}, o, { id: 'newer', superseded_at: null, created_at: new Date().toISOString() }));`);
  await p.click('#aplSave'); await wait(p, 700); expect(/^Not saved: a new list has come in/.test(await txt(p, '#aplNote')), 'a newer list: ' + await txt(p, '#aplNote')); await p.click('#aplAgain'); await wait(p, 1200);
  expect(!(await p.$('#aplList')) && (await txt(p, '[data-start="0"]')) === 'What you were part way through', 'he chooses where to start again'); await p.click('[data-start="0"]'); await wait(p, 300); expect((await p.inputValue('[data-quote="' + WORK + '"]')) === '1250', 'with what he had kept');
  // the campaign's package changed meanwhile: asked first
  await behind(p, `d.property_timelines.find(t => t.property_id === '${P1}').campaign_package = { pkg: 'elite', items: { photosign: 1 } };`); await p.click('#aplSave'); await wait(p, 700); expect(/^Not saved: the package in Your campaign has changed/.test(await txt(p, '#aplNote')), 'the campaign\'s package changed: ' + await txt(p, '#aplNote'));
  await p.click('#aplSave'); await wait(p, 1500); D = await db(p); const T = D.appraisal_vendor_plans.filter(x => x.email === 'from-tim'); out.settled = T.map(x => x.plan);
  expect(T.length === 1 && T[0].plan.quoted[WORK] === 1250 && T[0].plan.sel.star2 === 1 && D.property_timelines.find(t => t.property_id === P1).campaign_package.items.x_twilight === 1, 'settled, and in Your campaign: ' + JSON.stringify(out.settled));
  expect(D.appraisal_vendor_plans.filter(x => x.email === OWNER && !x.superseded_at)[0].plan.sel.star2 === undefined, 'their own list stays as they sent it'); expect(!D.appraisal_events.some(e => e.kind === 'plan_built' && !e.seen_at), 'and it leaves Home');

  // ── 4. what each seller sees ──
  await signIn(y, OWNER, D); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2200); await page2(y); let s1 = await txt(y, '#aplSettled'); out.theirs = s1; await shotEl(y, '#aplSettled', 'seller_settled_390');
  expect(/Your plan, checked by Tim/.test(s1) && /Tim added: The Star, half page/.test(s1) && s1.includes(WORK) && !/Casey/.test(s1), 'what he added, and when: ' + s1);
  await signIn(z, OTHER, D); await z.goto(OB + '?appraisal=' + AV); await wait(z, 2200); await page2(z); s1 = await txt(z, '#aplSettled'); expect(/checked by Tim/.test(s1) && !/Robin/.test(s1), 'the other owner sees the one plan, with no names');

  // ── 4b. a lost answer, a second device, a slow answer, a newer version ──
  const mine = async q => (await db(q)).appraisal_vendor_plans.filter(x => x.email === OWNER && !x.superseded_at)[0];
  await build(y); await tick(y, 'x_drone'); const n0 = (await db(y)).appraisal_vendor_plans.length; await y.evaluate(() => localStorage.setItem('mockDropPlanReply', '1')); await y.click('#aplSend'); await wait(y, 700); expect(/^Not sent: there's no signal/.test(await txt(y, '#aplNote')), 'the answer lost on its way back');
  await y.click('#aplSend'); await wait(y, 900); expect((await db(y)).appraisal_vendor_plans.length === n0 + 1 && /^Your newer list/.test(await txt(y, '#aplMine') || ''), 'sent again: the same one, not a second: ' + await txt(y, '#aplNote'));
  // his quote stays on their newer list each time it is opened, and after starting again from a plan: the total they are shown is the one they sent
  { const work = () => y.evaluate(() => document.querySelector('.apl-l:has([data-work="0"])').closest('li').textContent.replace(/\s+/g, ' '));
    const sent = (await mine(y)).plan.total; for (const again of [false, true]) { if (again) { await y.reload(); await wait(y, 2000); await page2(y); } await build(y); out[again ? 'reopened2' : 'reopened'] = [sent, await txt(y, '#aplTot'), await work()];
      expect(new RegExp('^\\$' + sent.toLocaleString('en-NZ').replace('.', '\\.') + '(\\.\\d+)? incl').test(await txt(y, '#aplTot')) && /\$1,250/.test(await work()), 'his quote is still in it' + (again ? ', on another visit: ' : ': ') + JSON.stringify([sent, await txt(y, '#aplTot'), await work()])); }
    await y.click('#aplPack [data-pkg="premium"]'); await wait(y, 200); if (!(await y.isChecked('[data-work="0"]'))) await y.click('.apl-l:has([data-work="0"])'); await wait(y, 150);
    expect(/\$1,250/.test(await work()) && (await txt(y, '#aplTot')).startsWith('$7,675 incl. GST'), 'and after starting again from a plan: ' + await txt(y, '#aplTot'));
    await y.evaluate(() => Object.keys(localStorage).filter(k => k.startsWith('aplDraft:')).forEach(k => localStorage.removeItem(k))); await y.reload(); await wait(y, 2000); await page2(y); }
  await build(y); await tick(y, 'x_section'); await behind(y, `const o = d.appraisal_vendor_plans.find(x => x.email === '${OWNER}' && !x.superseded_at); o.superseded_at = new Date().toISOString(); d.appraisal_vendor_plans.push(Object.assign({}, o, { id: 'other-device', superseded_at: null, created_at: new Date().toISOString(), plan: { base: 'digital', band: 'tm_mid', sel: { lim: 1, tv: 1 }, total: 999.5, on_request: 1 } }));`);
  await y.click('#aplSend'); await wait(y, 700); expect(/^Not sent: you sent a newer list from another device/.test(await txt(y, '#aplNote')) && (await mine(y)).id === 'other-device', 'a newer one from another device is never replaced: ' + await txt(y, '#aplNote'));
  await y.click('#aplAgain'); await wait(y, 900); expect(await y.isChecked('[data-tick="tv"]') && !(await y.isChecked('[data-tick="x_section"]')) && /\$999\.50/.test(await txt(y, '#aplMine')), 'it shows, at the total it was sent with: ' + await txt(y, '#aplMine'));
  await y.click('#aplUse'); await wait(y, 300); expect(await y.isChecked('[data-tick="x_section"]') && !(await y.$('#aplLate')), 'and the ticks not sent can still be used'); await y.evaluate(() => Object.keys(localStorage).filter(k => k.startsWith('aplDraft:')).forEach(k => localStorage.removeItem(k)));
  { const D2 = JSON.parse(JSON.stringify(await db(y))), s1 = D2.appraisal_snapshots[0], s2 = JSON.parse(JSON.stringify(s1)); Object.assign(s2, { id: '55555555-eeee-4eee-8eee-0000000000e6', version: 2 }); s2.content.version = 2; s2.content.sections.find(x => x.type === 'prep').items = [{ what: 'Repaint the kitchen', why: 'RB' }]; D2.appraisal_snapshots.push(s2);
    D2.appraisal_vendor_plans = D2.appraisal_vendor_plans.filter(x => x.email === OWNER && x.plan.prep && x.plan.sel.x_twilight).slice(0, 1).map(x => Object.assign(x, { superseded_at: null })); await signIn(p, TIM, D2); await p.goto(PB + 'appraisals/' + AV + '/plan'); await wait(p, 1500);
    expect(/Repaint the lounge isn't in the newest version of the appraisal, so it can't go in the plan/.test(await txt(p, '#aplCheck')) && !/quote/.test(await txt(p, '#aplTot')), 'work a newer version dropped is named, and not in the way: ' + await txt(p, '#aplTot'));
    await behind(p, `d.property_timelines.find(t => t.property_id === '${P1}').campaign_package = null;`); await p.click('#aplSave'); await wait(p, 700); if (/changed since/.test(await txt(p, '#aplNote') || '')) { await p.click('#aplSave'); await wait(p, 900); }
    out.v2 = (await db(p)).appraisal_vendor_plans.filter(x => x.email === 'from-tim').length; expect(out.v2 === 1, 'and it settles: ' + await txt(p, '#aplNote')); }

  // ── 4c. what presenting, an older copy, a quote already given and a lost signal do ──
  { const base = JSON.parse(JSON.stringify(D)), CP = T[0].plan, now2 = new Date().toISOString(), tlOf = d => d.property_timelines.find(t => t.property_id === P1), fresh = fn => { const d = JSON.parse(JSON.stringify(base)); fn(d); return d; };
    const present = async d => { await signIn(p, TIM, d); await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 2200); await page2(p); await build(p); }, check = async d => { await signIn(p, TIM, d); await p.goto(PB + 'appraisals/' + AV + '/plan'); await wait(p, 1500); };
    const pkg0 = tlOf(base).campaign_package, asked = async w => { await p.click('#aplSend'); await wait(p, 800); const t = await txt(p, '#aplNote'); expect(/^A plan has already been chosen for this home\. Tap again/.test(t || ''), w + ': asked first: ' + t); };
    // a package with his own overall price can't be shown as a plan, so it is never replaced in one tap
    await present(fresh(d => { d.appraisal_vendor_plans = []; tlOf(d).campaign_package = { pkg: 'elite', band: 'tm_mid', items: { photosign: 1 }, quoted: {}, extras: [], override: '9999' }; }));
    await tick(p, 'photosign'); await asked('his own overall price'); expect(tlOf(await db(p)).campaign_package.override === '9999', 'and it is still there');
    // changed in Your campaign since he settled: the newest shows, not the older settled one
    await present(fresh(d => { tlOf(d).campaign_package = Object.assign({}, pkg0, { items: Object.assign({}, pkg0.items, { x_drone: 1 }) }); }));
    expect(/^The plan so far/.test(await txt(p, '#aplSettled') || '') && await p.isChecked('[data-tick="x_drone"]') && await p.isChecked('[data-tick="x_twilight"]'), 'the newest agreed is what shows: ' + await txt(p, '#aplSettled'));
    // an updated version not sent yet: a seller's unchecked list still asks first
    await present(fresh(d => { const o = d.appraisal_vendor_plans.find(x => x.email === OWNER && !x.superseded_at); o.superseded_at = now2; d.appraisal_vendor_plans.push(Object.assign({}, o, { id: 'late-list', superseded_at: null, created_at: new Date(Date.now() + 1000).toISOString() }));
      const v = d.appraisal_views[0], nu = '11111111-aaaa-4aaa-8aaa-0000000000f7'; d.appraisal_versions = (d.appraisal_versions || []).filter(x => x.appraisal_id !== AV).concat({ appraisal_id: AV, previous_id: null, chain_id: AV, made_at: now }, { appraisal_id: nu, previous_id: AV, chain_id: AV, made_at: now2 }); d.appraisal_views.push(Object.assign({}, v, { id: nu, status: 'draft' })); }));
    await p.goto(PB + 'appraisals/11111111-aaaa-4aaa-8aaa-0000000000f7/present'); await wait(p, 2200); await page2(p); await build(p); await p.click('#aplSend'); await wait(p, 800); expect(/^A list has already been sent to Tim/.test(await txt(p, '#aplNote') || ''), 'an updated version: their waiting list asks first: ' + await txt(p, '#aplNote'));
    // a later list: the quote he gave comes along
    await check(fresh(d => { const o = d.appraisal_vendor_plans.find(x => x.email === OWNER && !x.superseded_at); o.superseded_at = now2; d.appraisal_vendor_plans = d.appraisal_vendor_plans.filter(x => x.email !== OTHER).concat(Object.assign({}, o, { id: 'late-list', superseded_at: null, created_at: new Date(Date.now() + 1000).toISOString(), plan: Object.assign({}, o.plan, { prep: [WORK] }) })); }));
    expect((await p.inputValue('[data-quote="' + WORK + '"]')) === '1250' && await p.isVisible('#aplCarried') && !/quote/.test(await txt(p, '#aplTot')), 'the quote he gave comes along: ' + await txt(p, '#aplTot'));
    await p.fill('[data-quote="' + WORK + '"]', '450 to 500'); await p.locator('[data-quote="' + WORK + '"]').blur(); await wait(p, 200); expect(/plus 1 quote/.test(await txt(p, '#aplTot')) && (await p.inputValue('[data-quote="' + WORK + '"]')) === '450 to 500' && /One amount, please/.test(await txt(p, '#aplList')), 'a range in his quote box is not a price: ' + await txt(p, '#aplTot'));
    { const q = '[data-quote="' + WORK + '"]', put = async v => { await p.fill(q, v); await p.locator(q).blur(); await wait(p, 150); }, box = () => p.evaluate(s => { const e = document.querySelector(s), l = e.closest('li'); return [e.value, l.querySelector('.apl-q span').textContent, l.querySelector('.apl-p').textContent].join('|'); }, q);
      expect((await box()) === '450 to 500|One amount, please, such as 450|Quote', 'and its row has no price: ' + await box()); await p.evaluate(() => { const e = document.querySelector('#aplList [data-tick="tv"]'); e.click(); }); expect((await box()).startsWith('450 to 500|One'), 'still there after another tick: ' + await box());
      await put('1250'); expect((await box()) === '1250|Quote, incl. GST|$1,250', 'put right: ' + await box()); await put('450 to 500'); await put(''); expect((await box()) === '|Quote, incl. GST|Quote', 'cleared: ' + await box()); await put('2,000,000'); expect(/^2,000,000\|One amount/.test(await box()), 'too much is said beside the box: ' + await box()); await put('1,250');
      await p.fill(q, '450 to 500'); const other = p.locator('#aplList .apl-l:has(input[data-tick]:not(:disabled))').first(), was = await other.locator('input').isChecked(); await other.click(); await wait(p, 150); expect((await other.locator('input').isChecked()) !== was, 'a tick straight after typing is not lost'); await other.click(); await p.locator(q).focus(); await p.fill(q, '1250'); await p.keyboard.press('Tab'); expect(await p.evaluate(() => document.activeElement !== document.body), 'nor his place, with Tab'); }
    ['450.', '$1,250.50', '1250', '$ 450'].forEach((x, i) => expect(A.amount(x) === [450, 1250.5, 1250, 450][i], 'an amount: ' + x)); ['450 to 500', '450-500', '450 500', '1,2,3', ''].forEach(x => expect(!A.amount(x), 'not an amount: ' + x));
    await p.click('[data-start]:last-child'); await wait(p, 300); expect(!(await p.isVisible('#aplCarried')), 'and it is said only where one was');
    // that price blanked in Your campaign since: the old one doesn't come back
    await check(fresh(d => { const o = d.appraisal_vendor_plans.find(x => x.email === OWNER && !x.superseded_at); o.superseded_at = now2; d.appraisal_vendor_plans = d.appraisal_vendor_plans.filter(x => x.email !== OTHER).concat(Object.assign({}, o, { id: 'late-list', superseded_at: null, created_at: new Date(Date.now() + 1000).toISOString(), plan: Object.assign({}, o.plan, { prep: [WORK] }) }));
      tlOf(d).campaign_package = Object.assign({}, pkg0, { override: '9999', extras: pkg0.extras.map(x => Object.assign({}, x, { price: '' })) }); }));
    expect((await p.inputValue('[data-quote="' + WORK + '"]')) === '' && !(await p.isVisible('#aplCarried')), 'a price he has taken off since stays off');
    { const f = A.fromPackage({ pkg: null, band: 'tm_mid', items: { photosign: 1 }, quoted: {}, extras: [{ name: WORK, price: '450 to 500' }], override: '' }, [WORK]); expect(f === null, 'a range is not a price, and is never dropped without a word: ' + JSON.stringify(f)); }
    // Your campaign keeps a saving this ends: said, with both totals. An amount typed with a comma counts
    await check(fresh(d => { d.appraisal_vendor_plans = []; const i = Object.assign({}, A.start('premium', 'tm_mid', 1).sel, { x_twilight: 1 }); ['lim', 'star2', 'brochures'].forEach(k => { delete i[k]; }); tlOf(d).campaign_package = { pkg: 'premium', band: 'tm_mid', items: i, quoted: {}, extras: [{ name: WORK, price: '$1,250' }], override: '' }; }));
    out.moved = await txt(p, '#aplOther'); expect(/It comes to \$[\d,.]+ there, LIM included, and \$[\d,.]+ here\./.test(out.moved || '') && !/quote/.test(await txt(p, '#aplTot')), 'both totals: ' + out.moved);
    { const m = out.moved.match(/\$([\d,.]+) there.*\$([\d,.]+) here/), n = x => +x.replace(/,/g, ''); expect(Math.abs(n(m[2]) - n(m[1]) - 299.25) < 0.01, 'apart by the saving, and nothing else: ' + m[0]); }
    // sent before the plan was part of it: never told they can see it
    await check(fresh(d => { d.appraisal_snapshots.forEach(x => { x.content.look = 15; }); })); await shot(p, 'check_older_390'); const old = await txt(p, '#aplCheck');
    expect(!!(await p.$('#aplOld')) && (await txt(p, '#aplSave')) === 'Save to Your campaign' && !/They've seen|They see|they still see|shows it to them/.test(old), 'an older copy: only Your campaign is promised: ' + old.slice(0, 500));
    // no signal is no signal, never "Not sent yet"
    await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.reload(); await wait(p, 1500); expect(!/Not sent yet/.test(await txt(p, 'body')), 'a lost signal is not "Not sent yet"'); await p.evaluate(() => localStorage.removeItem('mockOffline'));
    // the same ticks still on the device as the list that did arrive: not an unsent one
    await signIn(y, OWNER, fresh(d => { d.appraisal_vendor_plans = d.appraisal_vendor_plans.filter(x => x.email !== 'from-tim'); })); const M = base.appraisal_vendor_plans.find(x => x.email === OWNER && !x.superseded_at); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2000);
    const dk = await (async () => { await page2(y); await build(y); await tick(y, 'x_section'); return y.evaluate(() => Object.keys(localStorage).find(k => k.startsWith('aplDraft:'))); })();
    await y.evaluate(([k, pl]) => localStorage.setItem(k, JSON.stringify({ plan: pl, tag: 'before' })), [dk, M.plan]); await y.reload(); await wait(y, 2200); await page2(y); await build(y); expect(!(await y.$('#aplLate')), 'the list that arrived is not called unsent');
    // asking for back what Tim changed: the very same ticks as their old list, kept until they go
    await signIn(y, OWNER, base); await y.evaluate(([k, pl, t]) => localStorage.setItem(k, JSON.stringify({ plan: pl, tag: t })), [dk, M.plan, M.id + '|' + T[0].id]); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2200); await page2(y); await build(y);
    expect(!(await on(y, 'star2')) && await y.evaluate(k => !!localStorage.getItem(k), dk), 'what Tim added, unticked again: kept on the device until it is sent'); }

  // ── 5. the agreement is out: closed ──
  D.agreements.push({ id: 'AG1', property_id: P1, status: 'sent', terms: {}, created_at: new Date().toISOString(), updated_at: now }); await signIn(y, OWNER, D); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2200); await page2(y);
  expect(/the list is closed\. Call or text Tim on/.test(await txt(y, '#aplClosed')), 'closed, and who to ring: ' + await txt(y, '#aplClosed')); expect(!(await y.$('#aplSend')) && !(await y.$('#aplPack')) && await y.isVisible('#aplSettled'), 'what was settled, and nothing to change');
  { const D3 = JSON.parse(JSON.stringify(D)); D3.appraisal_vendor_plans = []; await signIn(z, OWNER, D3); await z.goto(OB + '?appraisal=' + AV); await wait(z, 2200); await page2(z); expect(!(await z.$('#aplSend')) && !(await z.$('#aplList input:not([disabled])')) && !!(await z.$('#aplList .pk-holds li')) && !(await z.$('#aplList [data-lim="own"]')), 'with no list of their own they can look, not change'); }
  const no = await rpc(y, 'vendor_appraisal_plan_save', { p_snapshot: SN.id, p_plan: { sel: { lim: 1 }, total: 1 } }); expect(/can't be changed here/.test(no.error || ''), 'the database refuses too: ' + no.error);
  await signIn(p, TIM, D); await p.goto(PB + 'appraisals/' + AV + '/plan'); await wait(p, 1500); expect(/the plan is closed/.test(await txt(p, '#aplCheck')) && !(await p.$('#aplSave')), 'closed for Tim here too');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); expect(!(await p.$('#aplSend')), 'his copy of what they were sent has nothing to send');

  // ── 7. the example pictures ──
  await p.goto(PB + 'appraisals/examples'); await wait(p, 900); expect(/^1 of 17 added/.test(await txt(p, '#aplHave')), 'how many: ' + await txt(p, '#aplHave'));
  await p.setInputFiles('[data-expic="drone"]', { name: 'a.png', mimeType: 'image/png', buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64') }); await wait(p, 1200);
  let ex = (await db(p)).site_profile[0].example_pictures; expect(/^about\/example-drone-/.test((ex.drone || {}).path || ''), 'added: ' + JSON.stringify(ex)); await shot(p, 'examples_390');
  await p.click('[data-exoff="photosign"]'); await wait(p, 200); expect((await txt(p, '[data-exoff="photosign"]')) === 'Tap again to remove', 'asks first'); await p.click('[data-exoff="photosign"]'); await wait(p, 800); D = await db(p);
  expect(!D.site_profile[0].example_pictures.photosign && D.storage_objects[SN.content.examples.photosign], 'removed here; the sent copy keeps its own');

  // ── 8. a copy sent before this keeps its old page; dark ──
  D.agreements = []; D.appraisal_snapshots[0].content.look = 15; await signIn(y, OWNER, D); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2200); expect(!(await y.$('[data-plan-box]')) && !(await y.$('.apv-pages')), 'an older copy is as it was sent');
  D.appraisal_snapshots[0].content.look = 16; const W = await mk(390, 'dark'), w = W.p; await signIn(w, OWNER, D); await w.goto(OB + '?appraisal=' + AV); await wait(w, 2200); await page2(w); await build(w); await shotEl(w, '#aplBuild', 'seller_list_390_dark'); expect(!(await side(w)), 'dark: no sideways scroll');

  fs.writeFileSync(path.join(__dirname, 'out', 'appraisal-plan.json'), JSON.stringify({ out, errs }, null, 1)); console.log(JSON.stringify({ out, errs }, null, 1)); await b.close(); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ out, errs: errs.concat('crash: ' + e.message) }, null, 1)); process.exit(1); });
