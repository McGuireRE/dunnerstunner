// Tenure in an appraisal's comparison (117, look 15; Tim, 28 December 2026: "important property features for comparing in appraisals: property
// tenure"), against the mock database, with made-up homes only (Saint Clair). Covers, in the browser at 390 px: (1) Tim's Comparables screen:
// the land records fill it in one home at a time, a home already known or hidden isn't asked about, more than one title and a flat asks him,
// not answering stops after two and says so; his tap saves, stands over the land records, wins over a slow answer, and says so when it can't
// save; his private note for each case; (2) the sellers' page: the last row, a dash, the green line only in their favour, a tap opens and
// closes the one-line explanation; (3) Send seals the tenure (look 15 on) with the tenure and never where it came from; the copy never changes afterwards; an
// older copy (look 14) draws no row; (4) a sent appraisal shows it with nothing to tap and asks nothing; (5) no sideways scroll, light and dark.
// Screenshots: tests/out/tenure_*.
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
const S1 = '33333333-cccc-4ccc-8ccc-0000000000e1', S2 = '33333333-cccc-4ccc-8ccc-0000000000e2', S3 = '33333333-cccc-4ccc-8ccc-0000000000e3', L1 = '33333333-cccc-4ccc-8ccc-0000000000e4';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Saint Clair', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Deadline sale', days_to_sell: 20, days_on_market: null, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  compare_step: null, compare_lifted: [], compare_held: [], private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const SETUP = { v: 1, suburb: 'Saint Clair', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: '4 Example Road, Saint Clair', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000e6', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  // their home: three bedrooms (Tim's room calls), so a comparable with two is smaller
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [{ id: 'FT', property_id: P1, key: 'title_type', value: 'Freehold', source: 'council', source_detail: '', created_at: now }],
  property_profile: [{ property_id: P1, key: 'title_type', value_id: 'FT', chosen_by: 'tim', chosen_at: now, ticked: true }], tap_list_extras: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '4 Example Road, Saint Clair', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [comp(S1, 1, '12 Sample Street, Saint Clair', 742000, { bedrooms: 2, floor_m2: 110, compare_text: 'This home is much like yours, with a little less room.', compare_ticked: true }),
    comp(S2, 2, '5 Example Terrace, Saint Clair', 655000, { bedrooms: 4, compare_text: 'This home has an extra bedroom compared with yours.' }),
    comp(S3, 3, '20 Model Road, Saint Clair', 610000, { compare_text: 'This home is a good guide for yours.', compare_ticked: true }),
    comp(L1, 4, '8 Placeholder Place, Saint Clair', 695000, { status: 'listed', sold_on: null, listed_on: day(26), method: 'Enquiries over', days_to_sell: null, ring: '750m', source: 'tim', compare_text: 'Buyers will weigh this home against yours.', compare_ticked: true })],
  appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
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
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|sent copy never changes/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `tenure_${n}.png`), fullPage: true });
  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) await el.screenshot({ path: path.join(__dirname, 'out', `tenure_${n}.png`) }); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  // a change made behind an open page, as another tab or request would leave it: in the mock's own data (the page's copy of the database)
  const behind = (p, fn) => p.evaluate(s => { (new Function('d', s))(window.__mockDB); }, fn);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const cmpOf = async (p, id) => (await db(p)).appraisal_comps.find(c => c.id === id);
  const openComps = async (q, ms) => { await q.goto(PB + 'appraisals/' + AV + '/comps'); await wait(q, ms || 1800); };
  const block = (p, id) => p.evaluate(cid => { const el = document.getElementById('cmpTen-' + cid); if (!el) return null; const s = el.querySelector('[role=status]');
    return { chips: [...el.querySelectorAll('[data-ten-pick]')].map(x => x.textContent + (x.getAttribute('aria-pressed') === 'true' ? '*' : '')).join('|'), src: s ? s.textContent : '', kind: s && s.dataset.kind || '', priv: [...el.querySelectorAll('.cmp-ten-note p')].map(x => x.textContent),
      text: el.textContent.replace(/\s+/g, ' ').trim(), tall: Math.min(...[...el.querySelectorAll('[data-ten-pick]')].map(x => x.getBoundingClientRect().height)) }; }, id);
  const pick = async (p, id, t, ms) => { await p.click(`#cmpTen-${id} [data-ten-pick="${t}"]`); await wait(p, ms == null ? 500 : ms); };
  const asked = p => p.evaluate(() => (window.__tenAsked || []).join(' / '));
  // the sellers' tables: address -> the tenure row's words, whether it is last, and the green lines
  const rows = p => p.evaluate(() => Object.fromEntries([...document.querySelectorAll('#apvDoc .apv-comp')].map(c => { const t = c.querySelector('tr[data-row="tenure"]'), all = [...c.querySelectorAll('.apv-cmp-tbl tbody tr')];
    return [c.querySelector('h3').textContent.split(',')[0], { row: t ? [...t.children].map(x => { const y = x.cloneNode(true); y.querySelectorAll('.apv-sr').forEach(z => z.remove()); return y.textContent; }).join('|') : '', last: !!t && all[all.length - 1] === t, up: [...c.querySelectorAll('.apv-dtag.up')].map(x => x.textContent).filter(x => /hold/.test(x)).join('|') }]; })));
  const N1 = '12 Sample Street', N2 = '5 Example Terrace', N3 = '20 Model Road', NL = '8 Placeholder Place';
  const START = { [N1]: 'Cross-lease', [N2]: '?mixed', [N3]: '?unit', [NL]: 'Freehold' };

  // ── 1. Tim's Comparables screen ──
  const X = await mk(390), p = X.p; await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 690000, high: 740000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  // (a) the land records not answering: two tries, then it stops, and he can tap
  await openComps(p); out.down = { asked: await asked(p), s1: await block(p, S1), s3: await block(p, S3) };
  expect(out.down.asked.split(' / ').length === 2 && out.down.s1.kind === 'err' && out.down.s1.src === 'The land records didn\'t answer. Tap the one it is, or open this page again later.' && out.down.s3.src === '', 'not answering: two tries, said so, the rest left alone: ' + JSON.stringify(out.down));
  // (b) answering: filled in and kept where it is certain; a question where it isn't; the full address asked, once each
  await p.evaluate(m => localStorage.setItem('mockTenure', JSON.stringify(m)), START);
  await openComps(p); await shot(p, 'screen_390_light'); await shotEl(p, `li[data-cmp="${S1}"]`, 'row_390_light');
  out.found = { asked: await asked(p), s1: await block(p, S1), s2: await block(p, S2), s3: await block(p, S3), l1: await block(p, L1) }; let f = out.found;
  expect(f.asked === ['12 Sample Street', '5 Example Terrace', '20 Model Road', '8 Placeholder Place'].map(a => a + ', Saint Clair').join(' / '), 'each asked once, in order, in full: ' + f.asked);
  expect(f.s1.chips === 'Freehold|Cross-lease*|Unit title|Leasehold' && f.s1.src === 'From LINZ land records. Tap another to change it.' && f.s1.tall >= 40, 'found: chosen, and where it came from: ' + JSON.stringify(f.s1));
  expect(f.s1.priv[0] === 'This home is cross-lease and theirs is freehold. Weigh that when you set the scale.' && /^Cross-lease: Some buyers see it as lesser, but it can protect owners too/.test(f.s1.priv[1]), 'his private note for a different tenure: ' + JSON.stringify(f.s1.priv));
  expect(f.s2.chips === 'Freehold|Cross-lease|Unit title|Leasehold' && f.s2.src === 'The land records show more than one title here. Which one is it?' && f.s2.kind === 'ok', 'more than one title: he is asked: ' + JSON.stringify(f.s2));
  expect(f.s3.src === 'The land records are for the whole block, not this flat. Which one is it?' && f.s3.priv[0] === 'Pick the tenure for this home. Until then the sellers see a dash.', 'a flat: he is asked: ' + JSON.stringify(f.s3));
  expect(f.l1.chips.startsWith('Freehold*') && f.l1.priv.join() === 'Both homes are freehold. Nothing to weigh up.', 'a home for sale too: ' + JSON.stringify(f.l1));
  let c1 = await cmpOf(p, S1), l1 = await cmpOf(p, L1);
  expect(c1.tenure === 'Cross-lease' && c1.tenure_source === 'linz' && l1.tenure === 'Freehold' && !(await cmpOf(p, S2)).tenure && !(await cmpOf(p, S3)).tenure, 'saved only where certain');
  expect(c1.compare_step == null && c1.compare_ticked === true && c1.status === 'sold' && c1.shown === true, 'the scale, the ticked wording and its place are left alone');
  expect(!(await side(p)), 'Tim\'s screen: no sideways scroll, light');
  // (c) his tap: saved, stands, answers the question; one already known isn't asked about again
  await pick(p, S2, 'Unit title'); let b2 = await block(p, S2);
  expect(b2.chips === 'Freehold|Cross-lease|Unit title*|Leasehold' && b2.src === 'You picked this. Tap another to change it.' && b2.kind === '' && /^Unit title: Can go either way\./.test(b2.priv[1]) && (await cmpOf(p, S2)).tenure_source === 'tim', 'his tap: ' + JSON.stringify(b2));
  await pick(p, S1, 'Leasehold'); expect((await cmpOf(p, S1)).tenure === 'Leasehold' && /^Leasehold: Ask about the ground rent/.test((await block(p, S1)).priv[1]), 'his tap over the land records');
  await pick(p, S1, 'Cross-lease');
  await openComps(p); expect((await asked(p)) === N3 + ', Saint Clair' && (await block(p, S1)).src === 'You picked this. Tap another to change it.', 'opened again: only the one not known is asked about: ' + await asked(p));
  // (d) his tap while the land records are slow wins
  await p.evaluate(() => { localStorage.setItem('mockTenure', JSON.stringify({ 'Model Road': 'Freehold' })); localStorage.setItem('mockTenureDelay', '2500'); });
  await openComps(p, 1500); const look = await block(p, S3); expect(look.src === 'Looking in the land records...', 'says it is looking: ' + look.src);
  await pick(p, S3, 'Leasehold'); await wait(p, 3000); let c3 = await cmpOf(p, S3);
  expect(c3.tenure === 'Leasehold' && c3.tenure_source === 'tim' && (await block(p, S3)).chips.endsWith('Leasehold*'), 'his tap wins over a late answer: ' + JSON.stringify([c3.tenure, c3.tenure_source]));
  // (e) no signal: put back, and said so
  await p.evaluate(() => { localStorage.removeItem('mockTenureDelay'); localStorage.setItem('mockOffline', '1'); }); await pick(p, S3, 'Freehold', 700); let b3 = await block(p, S3);
  await p.evaluate(() => localStorage.removeItem('mockOffline'));
  expect(b3.chips.endsWith('Leasehold*') && b3.kind === 'err' && b3.src === 'Not saved. Check you have signal, then try again.' && (await cmpOf(p, S3)).tenure === 'Leasehold', 'no signal: ' + JSON.stringify(b3));
  // (e2) ticked wording that mentions freehold is unticked when he corrects this home's tenure, and he is told; other wording keeps its tick
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.compare_text = 'This home is much like yours. Yours is also freehold, which buyers often prefer.'; c.compare_ticked = true;`);
  await openComps(p); await pick(p, S1, 'Freehold', 600);
  const un = await p.evaluate(id => ({ tick: document.getElementById('cmpTick-' + id).checked, note: document.querySelector('#cmpScale-' + id + ' .cmp-scale-note').textContent, pill: !!document.querySelector('#cmpPills-' + id + ' .okp') }), S1); c1 = await cmpOf(p, S1); out.untick = un;
  expect(c1.compare_ticked === false && c1.tenure === 'Freehold' && !un.tick && !un.pill && un.note === 'The tenure changed and the wording mentions it, so it is unticked. Read it again or draft it again, then tick it.', 'the wording is unticked and he is told: ' + JSON.stringify([c1.compare_ticked, un]));
  expect((await block(p, S1)).priv[0] === 'The wording mentions freehold. Check it still fits both homes.', 'and his note points to it: ' + (await block(p, S1)).priv[0]);
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.compare_text = 'This home is much like yours, with a little less room.'; c.compare_ticked = true;`);
  await openComps(p); await pick(p, S1, 'Cross-lease', 600); expect((await cmpOf(p, S1)).compare_ticked === true, 'other wording keeps its tick');
  // (e3) a tap saved while the screen is being drawn again shows as saved, not as it was read
  await p.evaluate(id => { localStorage.setItem('mockReadDelay', 'suburb_groups:1200'); document.getElementById('cmpEdit-' + id).click(); }, S1); await wait(p, 300);
  await pick(p, S1, 'Unit title', 2200); await p.evaluate(() => localStorage.removeItem('mockReadDelay')); expect(!!(await p.$('#cmpEditor')), 'drawn again with the form open');
  expect((await cmpOf(p, S1)).tenure === 'Unit title' && /Unit title\*/.test((await block(p, S1)).chips), 'Edit, then a tap before it is drawn: shown as saved: ' + (await block(p, S1)).chips);
  await openComps(p); await pick(p, S1, 'Cross-lease');
  // (e4) a tick and a tenure tapped straight after it: saved in that order, and the page agrees with the database
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.compare_text = 'Yours is also freehold, which buyers often prefer.'; c.compare_ticked = false;`); await openComps(p);
  await p.evaluate(id => { localStorage.setItem('mockCompDelay', '900'); document.getElementById('cmpTick-' + id).click(); document.querySelector(`#cmpTen-${id} [data-ten-pick="Freehold"]`).click(); }, S1); await wait(p, 2800);
  await p.evaluate(() => localStorage.removeItem('mockCompDelay')); c1 = await cmpOf(p, S1);
  expect(c1.tenure === 'Freehold' && c1.compare_ticked === false && !(await p.evaluate(id => document.getElementById('cmpTick-' + id).checked, S1)), 'ticked, then the tenure tapped: unticked in both: ' + JSON.stringify([c1.tenure, c1.compare_ticked]));
  // (e4b) the Edit form: an address put right lets go of the tenure read for the old one, and he is told the wording came off
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.tenure = 'Freehold'; c.tenure_source = 'linz'; c.compare_text = 'Both homes are freehold.'; c.compare_ticked = true;`); await openComps(p);
  await p.click('#cmpEdit-' + S1); await wait(p, 500); await p.fill('#cfAddr', '14 Sample Street, Saint Clair'); await p.evaluate(() => document.querySelector('#cfSave').click()); await wait(p, 1500); c1 = await cmpOf(p, S1);
  out.formOff = await p.evaluate(id => (document.getElementById('bn-cmpEdit-' + id) || {}).textContent || '', S1);
  expect(c1.address.startsWith('14 Sample') && !c1.compare_ticked && /^Saved\. The wording mentions tenure, and this home's may have changed, so it is unticked\./.test(out.formOff), 'an address put right: ' + JSON.stringify([c1.address, c1.tenure, c1.compare_ticked, out.formOff]));
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.address = '12 Sample Street, Saint Clair'; c.tenure = 'Freehold'; c.tenure_source = 'tim';`); await openComps(p);
  // (e5) the same home on another of his drafts: put right there too, its wording unticked, and he is told here
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); d.appraisal_views.push(Object.assign({}, d.appraisal_views[0], { id: '11111111-aaaa-4aaa-8aaa-0000000000f9', address: '7 Other Road, Saint Clair' }));
    d.appraisal_comps.push(Object.assign({}, c, { id: '33333333-cccc-4ccc-8ccc-0000000000f9', appraisal_id: '11111111-aaaa-4aaa-8aaa-0000000000f9', compare_ticked: true }));
    c.compare_text = 'This home is much like yours, with a little less room.'; c.compare_ticked = true;`);
  await openComps(p); await pick(p, S1, 'Cross-lease', 600); const oth = await cmpOf(p, '33333333-cccc-4ccc-8ccc-0000000000f9');
  expect(oth.tenure === 'Cross-lease' && !oth.compare_ticked && (await block(p, S1)).src === 'Saved. The wording for this home mentions tenure on your appraisal for 7 Other Road, Saint Clair, so it is unticked there. Read it again there, then tick it.', 'and he is told where: ' + (await block(p, S1)).src);
  await edit(p, `d.appraisal_views = d.appraisal_views.filter(v => v.id === '${AV}'); d.appraisal_comps = d.appraisal_comps.filter(c => c.appraisal_id === '${AV}');`);
  // (f) a hidden one isn't asked about; the one with no tenure on their file says where to add it
  await edit(p, `const c = d.appraisal_comps.find(c => c.id === '${S3}'); c.tenure = c.tenure_source = null; c.shown = false; d.property_profile = [];`);
  await openComps(p); expect((await asked(p)) === '', 'a hidden one isn\'t asked about: ' + await asked(p));
  expect((await block(p, S1)).priv[0] === 'Tenure isn\'t on the sellers\' property file yet. Add it there and it fills every card.', 'theirs not known: ' + (await block(p, S1)).priv[0]);
  await edit(p, `d.appraisal_comps.find(c => c.id === '${S3}').shown = true; d.property_profile = [{ property_id: '${P1}', key: 'title_type', value_id: 'FT', chosen_by: 'tim', chosen_at: '${now}', ticked: true }];`);
  await p.evaluate(() => localStorage.setItem('mockTenure', JSON.stringify({})));

  // ── 2. the sellers' page: the draft ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); let r = out.draft = await rows(p);
  expect(r[N1].row === 'Tenure|Cross-lease|Freehold' && r[N1].last && r[N1].up === 'Yours is freehold', 'the last row, and the green line in their favour: ' + JSON.stringify(r[N1]));
  expect(r[N3].row === 'Tenure|-|Freehold' && !r[N3].up && r[NL].row === 'Tenure|Freehold|Freehold' && !r[NL].up && r[N2].up === 'Yours is freehold', 'a dash where it isn\'t known; no green line then, or when both are freehold: ' + JSON.stringify(r));
  // theirs a cross-lease: the row is plain, and nothing says it is less
  await edit(p, `d.property_fact_values[0].value = 'Cross Lease';`); await p.reload(); await wait(p, 1500); r = await rows(p);
  expect(r[N1].row === 'Tenure|Cross-lease|Cross-lease' && r[NL].row === 'Tenure|Freehold|Cross-lease' && Object.values(r).every(x => !x.up), 'theirs a cross-lease: a plain row and no line about it: ' + JSON.stringify(r));
  await openComps(p); expect((await block(p, L1)).priv[0] === 'This home is freehold and theirs is cross-lease. The wording leaves this out. You may want to raise it in person.', 'and his private note says so: ' + JSON.stringify((await block(p, L1)).priv));
  await edit(p, `d.property_fact_values[0].value = 'Freehold';`);

  // ── 3. Send ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  const SN = (await db(p)).appraisal_snapshots[0], sj = JSON.stringify(SN.content); out.sealed = { look: SN.content.look, comps: SN.content.comps.map(c => c.tenure || ''), subject: (SN.content.subject || {}).tenure };
  expect(SN.content.look === 16 && out.sealed.comps.join('|') === 'Cross-lease|Unit title||Freehold' && out.sealed.subject === 'Freehold', 'sealed: ' + JSON.stringify(out.sealed));
  expect(!/tenure_source|linz/i.test(sj) && !/Weigh that|Some buyers see|either way/.test(sj), 'never where it came from, nor his private note');
  for (const scheme of ['light', 'dark']) {
    const Y = await mk(390, scheme), y = Y.p; await signIn(y, OWNER, await db(p)); await y.goto(OB + '?appraisal=' + AV); await wait(y, 2000); r = await rows(y);
    expect(r[N1].row === 'Tenure|Cross-lease|Freehold' && r[N1].last && r[N1].up === 'Yours is freehold' && r[N3].row === 'Tenure|-|Freehold', scheme + ': the sellers\' copy: ' + JSON.stringify(r));
    const card = `#apvDoc .apv-comp[data-comp="${S1}"]`, at = () => y.evaluate(s => { const c = document.querySelector(s), x = c.querySelector('.apv-ten-x'); return { say: x.hidden ? '' : x.textContent, open: [...c.querySelectorAll('.apv-ten-b')].map(b => b.getAttribute('aria-expanded')).join(), tall: Math.min(...[...c.querySelectorAll('.apv-ten-b')].map(b => b.getBoundingClientRect().height)) }; }, card);
    let a = await at(); expect(a.say === '' && a.open === 'false,false' && a.tall >= 44, scheme + ': closed to start with: ' + JSON.stringify(a));
    await y.click(card + ' .apv-ten-b[data-ten="Cross-lease"]'); a = await at(); out['open_' + scheme] = a;
    expect(/The owner has a share of the land with the other owners, and leases their own home/.test(a.say) && a.open === 'true,false', scheme + ': a tap opens the one line: ' + JSON.stringify(a));
    await wait(y, 200); await shotEl(y, card, 'card_open_390_' + scheme); expect(!(await side(y)), scheme + ': no sideways scroll with it open');
    await y.click(card + ' .apv-ten-b[data-ten="Freehold"]'); a = await at(); expect(/The owner has the land and the home on it/.test(a.say) && a.open === 'false,true', scheme + ': the other one takes its place: ' + JSON.stringify(a));
    await y.click(card + ' .apv-ten-b[data-ten="Freehold"]'); a = await at(); expect(a.say === '' && a.open === 'false,false', scheme + ': tapped again it closes'); await shotEl(y, card, 'card_390_' + scheme);
    if (scheme === 'light') { await y.click(card + ' .apv-ten-b[data-ten="Cross-lease"]'); await y.emulateMedia({ media: 'print' }); out.print = await y.evaluate(s => { const c = document.querySelector(s); return { row: c.querySelector('tr[data-row="tenure"]').getBoundingClientRect().height > 0, line: c.querySelector('.apv-ten-x').getBoundingClientRect().height }; }, card);
      expect(out.print.row && out.print.line === 0, 'printed: the row stays, the opened line doesn\'t: ' + JSON.stringify(out.print)); }
    await Y.ctx.close(); }
  // the sent copy keeps what it was sealed with, whatever changes afterwards; a look 14 copy draws no row
  await edit(p, `d.property_fact_values[0].value = 'Unit title';`); await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); r = await rows(p);
  expect(r[N1].row === 'Tenure|Cross-lease|Freehold', 'the copy never changes: ' + JSON.stringify(r[N1]));
  await edit(p, `d.appraisal_snapshots[0].content.look = 14;`); await p.reload(); await wait(p, 1500); r = await rows(p);
  expect(Object.values(r).every(x => x.row === '' && x.up === ''), 'an older copy draws no tenure: ' + JSON.stringify(r)); await edit(p, `d.appraisal_snapshots[0].content.look = 15;`);

  // ── 4. sent: nothing to tap, nothing asked ──
  await openComps(p); const s = await block(p, S1); out.sent = s;
  expect(s && s.text === 'Tenure of this home: Cross-lease' && s.chips === '' && (await asked(p)) === '' && (await block(p, S3)) === null, 'sent: words only: ' + JSON.stringify(s));
  await X.ctx.close();

  // ── 5. dark ──
  const Z = await mk(390, 'dark'); await signIn(Z.p, TIM, SEED()); await Z.p.evaluate(m => localStorage.setItem('mockTenure', JSON.stringify(m)), START);
  await openComps(Z.p); await shotEl(Z.p, `li[data-cmp="${S1}"]`, 'row_390_dark'); expect(!(await side(Z.p)) && (await block(Z.p, S1)).chips.includes('Cross-lease*'), 'dark: no sideways scroll'); await Z.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message + ' ' + (e.stack || '').split('\n')[1]] })); process.exit(1); });
