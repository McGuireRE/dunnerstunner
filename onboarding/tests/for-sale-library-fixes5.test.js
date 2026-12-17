// The For-sale list (067) after the fifth review (17 December 2026), against the mock database with invented homes only (every street
// marked RB). In the browser at 390 px, light and dark:
//   (3) typing addresses only on a draft or ready appraisal: a presented one's panel says "This appraisal isn't being prepared any more.
//       Make an updated version to add homes." with no address box (the database refuses it in the same words); a ready one's has the box.
//   (12) one waiting: "loads its details"; two waiting: "loads their details".
//   (6) the panel names only the source used: its line says Claude looks each one up on Relab (and REINZ once that's checked); a home
//       loaded from Relab says "Loaded from Relab", never REINZ; one not loaded says "Not found on Relab." with no reason, and (since the
//       sixth review) "Couldn't load: " and a reason that isn't a not-found one.
//   (4, 5) a fill with nothing in it, or with a listing date in the future, refused in plain words, nothing changed.
//   (7) "Remove" on a waiting row and on a not-found row (never on a loaded or ticked one): a row offered only here is withdrawn as Tim's
//       removal (field_sources.withdrawn source tim, why removed), off the panel, off Claude's list and never on the For-sale list page;
//       a row offered for another appraisal too only leaves this panel. A removed row is never marked sold.
//   (10) an address typed again that is already offered with its figures: "already here with its details, ticked ready to use", shown
//       ticked, never back to waiting.
// Screenshots: tests/out/for_sale_fix5_*.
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
const day = n => { const t = new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() - n); return t.toISOString().slice(0, 10); };
const at = n => day(n) + 'T12:00:00+12:00';
const id = (n, k) => `${k}${k}${k}${k}${k}${k}${k}${k}-aaaa-4aaa-8aaa-${String(n).padStart(12, '0')}`;
const A1 = id(1, 1), A2 = id(2, 1), AP = id(3, 1), AR = id(4, 1), P1 = id(1, 2);
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const view = (vid, status) => ({ id: vid, property_id: P1, title: 'x', address: HOME1, prepared_for: 'Robin', prepared_on: day(0), status, created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] });
const SEED = () => ({
  properties: [{ id: P1, address: HOME1, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [view(A1, 'draft'), view(A2, 'draft'), view(AP, 'presented'), view(AR, 'ready')],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, for_sale_homes: [],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], appraisal_reports: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

(async () => {
  const b = await chromium.launch();
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 900 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_fix5_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const note = (p, i) => p.evaluate(x => { const n = document.getElementById('bn-' + x); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, i);
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const H = (d, address) => (d.for_sale_homes || []).find(h => h.address === address);
  const rowOf = (p, hid) => p.evaluate(i => { const e = document.querySelector(`[data-fs-row="${i}"]`); return e ? { fill: e.dataset.fill || null, text: e.textContent.replace(/\s+/g, ' ').trim(), tick: !!e.querySelector('[data-fs-tick]'),
    ticked: !!(e.querySelector('[data-fs-tick]') || {}).checked, rm: !!e.querySelector('[data-fs-remove]') } : null; }, hid);
  const openPanel = async (p, aid) => { await p.goto(PB + 'appraisals/' + aid + '/comps'); await wait(p, 1500); await p.click('#cmpSaleOpen'); await wait(p, 900); };
  const load = async (p, text) => { await p.fill('#cmpFsAddrs', text); await p.click('#cmpFsLoad'); await wait(p, 1200); };

  const { ctx, p } = await mk('light');
  await p.goto(PB);
  await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [SEED(), TIM]);

  // ── (3) a presented appraisal: no address box, the line instead; the database refuses in the same words ──
  await openPanel(p, AP);
  out.off = await p.$('#cmpFsAskOff') ? await p.textContent('#cmpFsAskOff') : null;
  expect(out.off === 'This appraisal isn\'t being prepared any more. Make an updated version to add homes.' && !(await p.$('#cmpFsAddrs')) && !(await p.$('#cmpFsLoad')),
    '(3) presented: the line, no box: ' + JSON.stringify(out.off));
  const refused = await rpc(p, 'agent_for_sale_request', { p_appraisal: AP, p_addresses: ['RB 40 Shown Road, Rbvale'] });
  expect(refused.error && refused.error.message === 'This appraisal isn\'t being prepared any more. Make an updated version to add homes', '(3) refused in the same words: ' + JSON.stringify(refused.error));
  expect(!((await db(p)).for_sale_homes || []).some(h => /Shown Road/.test(h.address)), '(3) nothing filed');
  expect(await side(p) === false, '(3) presented panel at 390 px: no sideways scroll');
  await openPanel(p, AR);
  expect(!!(await p.$('#cmpFsAddrs')) && !(await p.$('#cmpFsAskOff')), '(3) ready: the box');

  // ── (6) the panel's line, (12) one waiting ──
  await openPanel(p, A1);
  out.say = await p.evaluate(() => document.querySelector('#cmpFsAsk p.small').textContent);
  expect(out.say === 'One address per line, with its suburb (up to 20). Claude looks each one up on Relab (and on REINZ once that\'s been checked); nothing comes onto the appraisal until you tick it.', '(6) the panel line: ' + out.say);
  await load(p, 'RB 41 Loaded Road, Rbvale');
  out.wait1 = await p.textContent('#cmpFsWaitSay');
  expect(out.wait1 === '1 home is waiting: copy this line and paste it to Claude, which loads its details here for you to tick.', '(12) one: ' + out.wait1);
  await load(p, 'RB 42 Gone Road, Rbvale\nRB 43 Typo Road, Rbvale\nRB 44 Shared Road, Rbvale');
  out.wait4 = await p.textContent('#cmpFsWaitSay');
  expect(out.wait4 === '4 homes are waiting: copy this line and paste it to Claude, which loads their details here for you to tick.', '(12) many: ' + out.wait4);
  let d = await db(p);
  const h41 = H(d, 'RB 41 Loaded Road'), h42 = H(d, 'RB 42 Gone Road'), h43 = H(d, 'RB 43 Typo Road'), h44 = H(d, 'RB 44 Shared Road');
  // RB 44 is asked for on A2 as well
  await rpc(p, 'agent_for_sale_request', { p_appraisal: A2, p_addresses: ['RB 44 Shared Road, Rbvale'] });

  // ── (4, 5) Claude's run: nothing read, or a future date, refused; nothing changed ──
  d = await db(p); const before = JSON.stringify(H(d, 'RB 41 Loaded Road'));
  const empty = await rpc(p, 'agent_for_sale_fill', { p_id: h41.id, p_fields: {}, p_source: 'relab' });
  const linkOnly = await rpc(p, 'agent_for_sale_fill', { p_id: h41.id, p_fields: { source_url: 'https://app.relab.ai/info/rb' }, p_source: 'relab' });
  const future = await rpc(p, 'agent_for_sale_fill', { p_id: h41.id, p_fields: { price: 600000, listed_on: day(-2) }, p_source: 'relab' });
  out.refusals = [empty.error && empty.error.message, linkOnly.error && linkOnly.error.message, future.error && future.error.message];
  expect(JSON.stringify(out.refusals) === JSON.stringify(['Nothing was read for it: mark it not found instead', 'Nothing was read for it: mark it not found instead', 'The date listed can\'t be in the future']), '(4, 5) refused: ' + JSON.stringify(out.refusals));
  expect(JSON.stringify(H(await db(p), 'RB 41 Loaded Road')) === before, '(4, 5) nothing changed');
  // filled from Relab; one not found with a reason, one with none
  await rpc(p, 'agent_for_sale_fill', { p_id: h41.id, p_fields: { method: 'Enquiries over', price: 699000, listed_on: day(5), bedrooms: 3 }, p_source: 'relab' });
  await rpc(p, 'agent_for_sale_fill', { p_id: h42.id, p_fields: { not_found: true, why: 'Couldn\'t read Relab\'s page' }, p_source: 'relab' });
  await rpc(p, 'agent_for_sale_fill', { p_id: h44.id, p_fields: { not_found: true }, p_source: 'relab' });
  await openPanel(p, A1);
  out.r41 = await rowOf(p, h41.id); out.r42 = await rowOf(p, h42.id); out.r43 = await rowOf(p, h43.id); out.r44 = await rowOf(p, h44.id);
  expect(out.r41 && out.r41.tick && /Loaded from Relab/.test(out.r41.text) && !/REINZ/.test(out.r41.text) && !out.r41.rm, '(6) loaded: from Relab, a tick box, no Remove: ' + JSON.stringify(out.r41));
  expect(out.r42 && out.r42.fill === 'not_found' && /Couldn't load: Couldn't read Relab's page\./.test(out.r42.text) && !/REINZ/.test(out.r42.text) && out.r42.rm, '(6) not found with why: ' + JSON.stringify(out.r42));
  expect(out.r44 && out.r44.fill === 'not_found' && /Not found on Relab\./.test(out.r44.text) && !/Not found: Not found/.test(out.r44.text) && out.r44.rm, '(6) not found, no reason given: ' + JSON.stringify(out.r44));
  expect(out.r43 && out.r43.fill === 'waiting' && out.r43.rm && !out.r43.tick, '(7) a waiting row offers Remove: ' + JSON.stringify(out.r43));
  expect(await side(p) === false, 'the panel with Remove buttons at 390 px: no sideways scroll (light)');
  await shot(p, 'panel_390_light');

  // ── (10) typed again, already loaded: already here, ticked ready, not waiting ──
  await load(p, 'RB 41 Loaded Road, Rbvale');
  out.again = await note(p, 'cmpFsLoad');
  expect(out.again === 'RB 41 Loaded Road: already here with its details, ticked ready to use.|ok', '(10) what it said: ' + out.again);
  out.r41b = await rowOf(p, h41.id);
  expect(out.r41b && out.r41b.tick && out.r41b.ticked && !out.r41b.fill, '(10) shown ticked, not waiting: ' + JSON.stringify(out.r41b));
  d = await db(p);
  expect(!H(d, 'RB 41 Loaded Road').fill_asked_at && H(d, 'RB 41 Loaded Road').price === 699000, '(10) never back to waiting, its figures kept');

  // ── (7) Remove ──
  // a waiting row offered only here: withdrawn as Tim's removal, off the panel and Claude's list, never on the list page
  await p.click('#cmpFsRm-' + h43.id); await wait(p, 1200);
  out.rmNote = await note(p, 'cmpSaleOpen');
  expect(out.rmNote === 'Removed RB 43 Typo Road, Rbvale.|ok', '(7) said: ' + out.rmNote);
  expect(!(await rowOf(p, h43.id)), '(7) off the panel');
  d = await db(p);
  const r43 = H(d, 'RB 43 Typo Road');
  expect(r43.status === 'withdrawn' && r43.field_sources.withdrawn.source === 'tim' && r43.field_sources.withdrawn.why === 'removed' && !r43.offered_for && !r43.fill_asked_at, '(7) withdrawn as Tim\'s removal: ' + JSON.stringify([r43.status, r43.field_sources.withdrawn]));
  const waitList = (await rpc(p, 'agent_for_sale_waiting', {})).data;
  expect(!waitList.some(x => x.id === h43.id), '(7) off Claude\'s list');
  const list = (await rpc(p, 'agent_for_sale_list', { p_filter: { status: 'all' } })).data;
  expect(!list.rows.some(x => x.id === h43.id) && list.counts.withdrawn === 0, '(7) never on the list page: ' + JSON.stringify(list.counts));
  // a not-found row offered for A2 too: only leaves this panel
  await p.click('#cmpFsRm-' + h44.id); await wait(p, 1200);
  expect(!(await rowOf(p, h44.id)), '(7) shared row: off this panel');
  d = await db(p);
  expect(H(d, 'RB 44 Shared Road').status === 'offered' && H(d, 'RB 44 Shared Road').offered_for === A2, '(7) shared row: still offered for the other appraisal');
  const near2 = (await rpc(p, 'agent_for_sale_near', { p_appraisal: A2 })).data;
  expect(near2.rows.some(x => x.id === h44.id), '(7) shared row: still on the other panel');
  // refused plainly: a loaded row; a removed row is never marked sold
  const noRm = await rpc(p, 'agent_for_sale_remove', { p_appraisal: A1, p_id: h41.id });
  expect(noRm.error && noRm.error.message === 'Only an address still loading, or not found, can be removed here', '(7) a loaded row refused: ' + JSON.stringify(noRm.error));
  const imp = await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales: [{ address: 'RB 43 Typo Road', suburb: 'Rbvale', sold_on: day(0), price: 500000 }] } });
  expect(!imp.error, 'the sale filed: ' + JSON.stringify(imp.error));
  d = await db(p);
  expect((d.market_sales || []).some(s => s.address === 'RB 43 Typo Road') && H(d, 'RB 43 Typo Road').status === 'withdrawn' && !H(d, 'RB 43 Typo Road').sale_id, '(7) a removed row is never marked sold');
  // the list page shows nothing withdrawn
  await p.goto(PB + 'appraisals/for-sale'); await wait(p, 1200);
  expect(!(await p.evaluate(() => document.body.textContent.includes('RB 43 Typo Road'))), '(7) the For-sale list page never shows it');

  // ── dark mode at 390 px ──
  const saved = await p.evaluate(() => localStorage.getItem('mockdb'));
  const Z = await mk('dark');
  await Z.p.goto(PB); await Z.p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', s); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [saved, TIM]);
  await openPanel(Z.p, A1);
  out.dark = await Z.p.evaluate(() => [getComputedStyle(document.body).backgroundColor, document.querySelectorAll('[data-fs-remove]').length, document.querySelectorAll('[data-fill="not_found"]').length]);
  expect(out.dark[0] !== 'rgb(255, 255, 255)' && out.dark[1] === 1 && out.dark[2] === 1, 'dark: the not-found row with Remove: ' + JSON.stringify(out.dark));
  expect(await side(Z.p) === false, 'the panel at 390 px: no sideways scroll (dark)');
  await shot(Z.p, 'panel_390_dark');
  await openPanel(Z.p, AP);
  expect(await side(Z.p) === false && !!(await Z.p.$('#cmpFsAskOff')), 'presented, dark: the line, no sideways scroll');
  await shot(Z.p, 'presented_390_dark');
  await Z.ctx.close();

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash'] })); process.exit(1); });
