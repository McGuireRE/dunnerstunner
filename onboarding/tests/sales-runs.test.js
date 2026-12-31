// SL2, the Sales library update run (migration 062, Tim's storyboard of 10 December 2026), against the mock database, invented data only
// (every address RB). The "Request an update" button on a computer (ask, the line to paste with Copy, Cancel, the state on return, a
// run in progress) and on a phone (unavailable, with its reason); the last-update line and the closed-off months in each state (no
// update yet, zero counts, a month with farm sales left out, a month that does not agree, several months folded); the three Needs you
// rules and their Done; the importer fix (a resale under the same listing number is added, the earlier sale untouched; the same batch
// twice changes nothing; a listing match within 7 days updates the one sale; a removed earlier sale doesn't block the resale); a vendor
// refused. No page errors, no sideways scroll at 390 px, light and dark. Screenshots: tests/out/sales_runs_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString(), weekAgo = new Date(Date.now() - 7 * 864e5).toISOString();
const ago = d => new Date(Date.now() - d * 864e5).toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const TIM = 'agent-test@example.com', VENDOR = 'rb-owner@example.com';
const LINE = 'Update my Sales library';
const sale = (i, suburb, sold, price, address, x) => Object.assign({ id: 'MS' + i, suburb, sold_on: sold, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, property_type: 'House', days_to_sell: 20,
  method: '', living_areas: null, listing_id: null, photos: [], photos_earlier: false, field_sources: {}, source: 'reinz', source_ref: null, gathered_at: weekAgo, left_out: false, from_comps: false, past_year_in: false, created_at: weekAgo, updated_at: weekAgo }, x || {});
// November 2026: three REINZ sales and one filed from a comparable (never counted); one November sale Tim removed
const SALES = [sale(1, 'Rbvale', '2026-11-03', 600000, '1 Rbnov Street'), sale(2, 'Rbvale', '2026-11-10', 610000, '2 Rbnov Street'), sale(3, 'Rbhill', '2026-11-20', 620000, '3 Rbnov Street'),
  sale(4, 'Rbhill', '2026-11-21', 630000, '4 Rbcomp Street', { source: 'relab', from_comps: true }), sale(5, 'Rbvale', '2026-12-02', 640000, '5 Rbdec Street')];
const REMOVALS = [{ id: 'SR1', sale_id: 'MS9', listing_id: null, addr_key: '9 rbgone street|rbvale', suburb: 'Rbvale', sold_on: '2026-11-15', price: 500000, address: '9 Rbgone Street', removed_by: TIM, removed_at: weekAgo, restored_at: null, restored_by: null }];
const run = x => Object.assign({ id: 'RUN-' + Math.random().toString(36).slice(2, 8), trigger: 'saturday', status: 'finished', requested_at: null, requested_by: null, started_at: null, finished_at: null, from_month: '2026-11-01', to_month: '2026-12-01',
  added: 0, updated: 0, unchanged: 0, skipped: 0, photos: 0, months: [], closed_month: null, closed_at: null, error: '', seen_at: null, seen_by: null, created_at: null }, x);
const SEED = runs => ({ properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], appraisal_views: [], appraisal_comps: [], appraisal_snapshots: [],
  storage_objects: {}, suburb_groups: [], market_months: [], market_sales: JSON.parse(JSON.stringify(SALES)), sale_corrections: [], property_notes: [], storage_alerts: [], sale_removals: JSON.parse(JSON.stringify(REMOVALS)), contact_messages: [],
  sales_runs: runs || [] });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme, phone) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: !!phone, isMobile: !!phone }); ctx.setDefaultTimeout(10000);
    if (!phone) await ctx.grantPermissions(['clipboard-read', 'clipboard-write'], { origin: PK });
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `sales_runs_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const setDb = (p, d) => p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(d));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const block = p => p.evaluate(() => { const r = document.querySelector('#slRun'); if (!r) return null; const t = s => { const e = r.querySelector(s); return e ? e.textContent.replace(/\s+/g, ' ').trim() : null; };
    const btn = r.querySelector('#slRunAsk'); return { last: t('#slRunLast'), failed: t('#slRunFailed'), phone: t('#slRunPhone'), state: t('#slRunState'), panel: t('#slRunPanel'), line: t('#slRunLine'), months: t('#slRunMonths'),
      monthsTag: (r.querySelector('#slRunMonths') || {}).tagName || null, monthsOpen: !!(r.querySelector('details#slRunMonths') || {}).open, items: Array.from(r.querySelectorAll('#slRunMonths li')).map(li => ({ text: li.textContent.trim(), hot: li.classList.contains('hot') })),
      btn: btn ? { disabled: btn.disabled, text: btn.textContent.trim() } : null, cancel: !!r.querySelector('#slRunCancel'), copy: !!r.querySelector('#slRunCopy') }; });
  const needs = p => p.evaluate(() => Array.from(document.querySelectorAll('#pNeeds li')).map(li => ({ text: li.innerText.replace(/\s+/g, ' ').trim(), done: !!li.querySelector('[data-needdone]') })));
  const needDone = (p, re) => p.evaluate(src => { const li = Array.from(document.querySelectorAll('#pNeeds li')).find(x => new RegExp(src).test(x.innerText)); const d = li && li.querySelector('[data-needdone]'); if (d) d.click(); return !!d; }, re.source);

  // ═══ on a computer ═══
  let X = await mk(1280), p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.none = await block(p);
  expect(out.none && out.none.last === 'No update has run yet.' && out.none.btn && !out.none.btn.disabled && out.none.btn.text === 'Request an update' && !out.none.phone && !out.none.panel && !out.none.months,
    'no update yet: the line says so, the button works on a computer, nothing folded open: ' + JSON.stringify(out.none));
  // the question mark's balloon (the shell's own)
  await p.click('#slRun .qm'); await wait(p, 300);
  out.tip = await p.evaluate(() => (document.querySelector('.qm-tip') || {}).textContent || '');
  expect(out.tip === 'Reads the newest Dunedin sales from REINZ into your Sales library. It re-reads this month and the three before it. It also runs by itself every Saturday at 7pm. Your corrections, notes and removed sales are never touched.', 'the balloon: ' + out.tip);
  await p.keyboard.press('Escape'); await p.mouse.click(5, 5); await wait(p, 200);
  // ask: the request is recorded, and the line to paste shows at the button
  await p.click('#slRunAsk'); await wait(p, 900);
  out.asked = await block(p);
  const D1 = await db(p);
  expect((D1.sales_runs || []).length === 1 && D1.sales_runs[0].status === 'requested' && D1.sales_runs[0].trigger === 'request' && D1.sales_runs[0].requested_by === TIM, 'the request is recorded: ' + JSON.stringify(D1.sales_runs));
  expect(out.asked.btn.disabled && /^Asked for at \d{1,2}:\d\d(am|pm)\. Open Claude on this computer, with Chrome open and REINZ signed in, and paste this line: Update my Sales library ?Copy Cancel the request$/.test(out.asked.panel) && out.asked.line === LINE,
    'asked: the panel at the button with the line, Copy and Cancel: ' + JSON.stringify(out.asked));
  await p.click('#slRunCopy'); await wait(p, 400);
  out.clip = await p.evaluate(() => navigator.clipboard.readText());
  out.copied = await p.evaluate(() => (document.getElementById('bn-slRunCopy') || {}).textContent || '');
  expect(out.clip === LINE && /Copied/.test(out.copied), 'Copy puts the line on the clipboard and says so at the button: ' + JSON.stringify([out.clip, out.copied]));
  out.panelLook = await p.evaluate(() => { const a = getComputedStyle(document.getElementById('slRunPanel')), c = getComputedStyle(document.getElementById('slFind')); return [a.borderTopColor, c.borderTopColor, a.backgroundColor, c.backgroundColor]; });
  expect(out.panelLook[0] === out.panelLook[1] && out.panelLook[2] === out.panelLook[3], 'the request panel has the page\'s plain panel look, not an error\'s: ' + JSON.stringify(out.panelLook));
  await shot(p, 'asked_1280_light');
  // asking again (another tab) returns the same request
  const again = (await rpc(p, 'agent_sales_run_request', {})).data;
  expect(again.id === D1.sales_runs[0].id && (await db(p)).sales_runs.length === 1, 'asking again returns the open request');
  // the state on return
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.back = await block(p);
  expect(out.back.panel && out.back.line === LINE && out.back.btn.disabled, 'on return: the open request still shows: ' + JSON.stringify(out.back));
  // cancel
  await p.click('#slRunCancel'); await wait(p, 900);
  out.cancelled = await block(p);
  const D2 = await db(p);
  expect(D2.sales_runs[0].status === 'cancelled' && !out.cancelled.panel && !out.cancelled.btn.disabled && out.cancelled.last === 'No update has run yet.', 'cancelled: the panel folds away and the button works again: ' + JSON.stringify(out.cancelled));
  out.cancelNote = await p.evaluate(() => (document.getElementById('bn-slRunAsk') || {}).textContent || '');
  expect(/Request cancelled/.test(out.cancelNote), 'the cancel is said at the button: ' + out.cancelNote);
  // a run in progress (the skill takes up the request): the page says so and the button is off
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-02-13T06:02:00Z'));   // Sat 13 Feb 2027, 7:02pm in New Zealand
  const rq = (await rpc(p, 'agent_sales_run_request', {})).data;
  const st = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'saturday' })).data;
  expect(st.id === rq.id && st.status === 'running' && st.trigger === 'request' && st.from_month === '2026-11-01' && st.to_month === '2027-02-01', 'start takes up the request: ' + JSON.stringify(st));
  out.twice = await rpc(p, 'agent_sales_run_start', { p_trigger: 'hand' });
  expect(out.twice.error && /already running/.test(out.twice.error.message), 'a second start is refused');
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.running = await block(p);
  expect(out.running.btn.disabled && /^An update has been running since (Sat 13 Feb, )?7:02pm\.$/.test(out.running.state) && !out.running.panel, 'running: ' + JSON.stringify(out.running));
  // it finishes on Saturday 13 February at 7:40pm: November, the oldest month it re-reads, closes off (3 farm sales left out by rule, 1 removed by Tim); December is short
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-02-13T06:40:00Z'));
  out.compReinz = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', sales: [{ address: '4 Rbcomp Street', suburb: 'Rbhill', sold_on: '2026-11-21', price: 630000 }] } })).data;
  const cr = (await db(p)).market_sales.find(x => x.id === 'MS4');
  expect(out.compReinz.updated === 1 && cr.source === 'relab' && !cr.from_comps && cr.field_sources.price.source === 'reinz', 'a sale from a comparable, confirmed by REINZ: ' + JSON.stringify(cr));
  const bad1 = await rpc(p, 'agent_sales_run_finish', { p_id: st.id, p_result: { added: 1.5, months: [] } });
  const bad2 = await rpc(p, 'agent_sales_run_finish', { p_id: st.id, p_result: { months: [{ month: '2026-09', reinz_total: 3 }] } });
  expect(bad1.error && bad2.error, 'bad results are refused');
  const fin = (await rpc(p, 'agent_sales_run_finish', { p_id: st.id, p_result: { added: 23, updated: 4, unchanged: 180, skipped: 0, photos: 40,
    months: [{ month: '2026-11', reinz_total: 8, left_out: 3, left_out_why: 'farm sales' }, { month: '2026-12', reinz_total: 3 }] } })).data;
  expect(fin.status === 'finished' && fin.closed_month === '2026-11-01' && JSON.stringify(fin.months) === JSON.stringify([
    { month: '2026-11', reinz_total: 8, left_out: 3, left_out_why: 'farm sales', removed: 1, library_count: 4, agrees: true },
    { month: '2026-12', reinz_total: 3, left_out: 0, left_out_why: '', removed: 0, library_count: 1, agrees: false }]), 'finish: the database counts (the comparable confirmed by REINZ counted), November closes off: ' + JSON.stringify(fin));
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.finished = await block(p);
  expect(out.finished.last === 'Last update Sat 13 Feb, 7:40pm. 23 new, 4 changed. November closed off.' && !out.finished.btn.disabled && !out.finished.state && !out.finished.panel,
    'the storyboard line beside the button: ' + JSON.stringify(out.finished));
  expect(out.finished.monthsTag === 'P' && out.finished.months === 'November closed off 13 Feb: 4 here, 8 on REINZ (3 farm sales left out, 1 you removed)' && !out.finished.failed, 'one closed-off month, shown as it is: ' + out.finished.months);
  await shot(p, 'finished_1280_light');
  // a second run the same month never closes November twice
  const r2 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'hand' })).data;
  const f2 = (await rpc(p, 'agent_sales_run_finish', { p_id: r2.id, p_result: { added: 0, updated: 0, months: [{ month: '2026-11', reinz_total: 7, left_out: 3, left_out_why: 'farm sales' }] } })).data;
  expect(r2.trigger === 'hand' && f2.closed_month === null, 'a second run does not close November again');
  // a run on the 1st to the 7th closes nothing
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-03-05T06:40:00Z'));
  const r3 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'saturday' })).data;
  const f3 = (await rpc(p, 'agent_sales_run_finish', { p_id: r3.id, p_result: { months: [{ month: '2026-12', reinz_total: 1 }] } })).data;
  expect(r3.from_month === '2026-12-01' && r3.to_month === '2027-03-01' && f3.closed_month === null && f3.months[0].agrees === true, 'on the 5th: December not closed off yet: ' + JSON.stringify(f3));
  // a stale running run (over 3 hours) is failed by the next start; fail keeps a trimmed reason
  const r4 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'saturday' })).data;
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-03-05T10:00:00Z'));
  const r5 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'hand' })).data;
  const D3 = await db(p);
  expect(D3.sales_runs.find(x => x.id === r4.id).status === 'failed' && /^Did not finish/.test(D3.sales_runs.find(x => x.id === r4.id).error) && r5.status === 'running', 'a run left running for 3 hours is marked failed');
  const fl = (await rpc(p, 'agent_sales_run_fail', { p_id: r5.id, p_why: '  REINZ   asked to sign in again.  ' })).data;
  expect(fl.status === 'failed' && fl.error === 'REINZ asked to sign in again.', 'fail keeps the reason, trimmed');
  expect((await rpc(p, 'agent_sales_run_cancel', { p_id: r5.id })).error, 'only a request can be cancelled');
  // the sweep's failure doesn't lose an honest slow run: its own finish is taken while no newer run has started and it isn't ticked
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-03-09T06:00:00Z'));
  const s1 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'saturday' })).data;
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-03-09T09:30:00Z'));
  const sw = (await rpc(p, 'agent_sales_runs', {})).data;
  expect(sw.failed && sw.failed.id === s1.id && sw.failed.swept === true, 'over 3 hours: marked failed by the sweep');
  const sf = (await rpc(p, 'agent_sales_run_finish', { p_id: s1.id, p_result: { added: 5, months: [] } })).data;
  expect(sf && sf.status === 'finished' && sf.error === '' && sf.added === 5, 'its own finish is still taken, the error cleared: ' + JSON.stringify(sf));
  const s2 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'saturday' })).data;
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-03-09T13:00:00Z'));
  const s3 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'hand' })).data;
  expect((await rpc(p, 'agent_sales_run_finish', { p_id: s2.id, p_result: { months: [] } })).error, 'not once a newer run has started');
  await rpc(p, 'agent_sales_run_fail', { p_id: s3.id, p_why: 'x' });
  // a request never taken up is cancelled after 24 hours
  const q1 = (await rpc(p, 'agent_sales_run_request', {})).data;
  await p.evaluate(() => localStorage.setItem('mockSalesNow', '2027-03-10T14:00:00Z'));
  const q2 = (await rpc(p, 'agent_sales_runs', {})).data;
  expect(q2.open === null && (await db(p)).sales_runs.find(x => x.id === q1.id).status === 'cancelled', 'a request not taken up in 24 hours is cancelled');
  await p.evaluate(() => localStorage.removeItem('mockSalesNow'));
  await X.ctx.close();

  // ═══ the wording in each state (seeded records), and the phone ═══
  const NOV = { month: '2026-11', reinz_total: 197, left_out: 3, left_out_why: 'farm sales', removed: 0, library_count: 194, agrees: true };
  const OCT = { month: '2026-10', reinz_total: 212, left_out: 0, left_out_why: '', removed: 0, library_count: 210, agrees: false };
  const seeded = [run({ id: 'RUN-OCT', finished_at: '2026-11-07T06:40:00Z', started_at: '2026-11-07T06:00:00Z', created_at: '2026-11-07T06:00:00Z', from_month: '2026-10-01', to_month: '2026-11-01', months: [OCT, { month: '2026-11', reinz_total: 40, left_out: 0, left_out_why: '', removed: 0, library_count: 40, agrees: true }], closed_month: '2026-10-01', closed_at: '2026-11-08T06:40:00Z', added: 12, updated: 1 }),
    run({ id: 'RUN-NOV', finished_at: '2026-12-12T06:40:00Z', started_at: '2026-12-12T06:02:00Z', created_at: '2026-12-12T06:02:00Z', months: [NOV, { month: '2026-12', reinz_total: 20, left_out: 0, left_out_why: '', removed: 0, library_count: 20, agrees: true }], closed_month: '2026-11-01', closed_at: '2026-12-12T06:40:00Z', added: 0, updated: 0 })];
  for (const scheme of ['light', 'dark']) {
    X = await mk(1280, scheme); p = X.p;
    await signIn(p, TIM, SEED(seeded));
    await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
    out['many_' + scheme] = await block(p);
    await shot(p, 'months_1280_' + scheme);
    await X.ctx.close();
  }
  const m = out.many_light;
  expect(m.last === 'Last update Sat 12 Dec, 7:40pm. No new sales. November closed off.', 'zero counts left out gracefully: ' + m.last);
  expect(m.monthsTag === 'DETAILS' && !m.monthsOpen && /^Closed-off months \(2\)/.test(m.months) && m.items.length === 2
    && m.items[0].text === 'November closed off 12 Dec: 194 here, 197 on REINZ (3 farm sales left out)' && !m.items[0].hot
    && m.items[1].text === 'October closed off 8 Nov: 210 here, 212 on REINZ. 2 short' && m.items[1].hot, 'several closed-off months folded behind one tap, newest first: ' + JSON.stringify(m));
  expect(JSON.stringify(out.many_dark) === JSON.stringify(m), 'dark mode shows the same');
  // the phone: unavailable with its reason; the facts still show; no sideways scroll; light and dark
  for (const scheme of ['light', 'dark']) {
    X = await mk(390, scheme, true); p = X.p;
    await signIn(p, TIM, SEED(seeded.concat([run({ id: 'RUN-FAIL', status: 'failed', started_at: '2026-12-13T06:00:00Z', finished_at: '2026-12-13T06:30:00Z', created_at: '2026-12-13T06:00:00Z', error: 'REINZ said <b>busy</b>.' }), run({ id: 'RUN-ASK', status: 'requested', trigger: 'request', requested_at: now, requested_by: TIM, created_at: now, finished_at: null, from_month: null, to_month: null })])));
    await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
    out['phone_' + scheme] = await block(p);
    expect(!(await side(p)), 'phone ' + scheme + ': no sideways scroll');
    await shot(p, 'phone_390_' + scheme);
    if (scheme === 'light') {
      await p.click('#slRunMonths summary'); await wait(p, 300);
      expect(!(await side(p)), 'phone: the months unfolded, no sideways scroll'); await shot(p, 'phone_months_390_light');
      const before = (await db(p)).sales_runs.length; await p.click('#slRunAsk', { force: true }).catch(() => null); await wait(p, 500);
      expect((await db(p)).sales_runs.length === before, 'phone: a tap on the unavailable button asks for nothing');
    }
    await X.ctx.close();
  }
  const ph = out.phone_light;
  expect(ph.btn && ph.btn.disabled && ph.btn.text === 'Request an update' && ph.phone === 'Updates start from a computer, where Claude can work through REINZ in Chrome.' && !ph.panel && !ph.copy
    && /^Asked for at \d{1,2}:\d\d(am|pm)\. It starts when you paste the line into Claude on your computer\.$/.test(ph.state) && ph.last === m.last && ph.items.length === 2 && ph.failed === "The last update didn't finish: REINZ said <b>busy</b>." && !m.failed, 'the phone: shown but unavailable, with its reason and the facts: ' + JSON.stringify(ph));
  // a computer with no runs on record and nothing open: the phone line never shows there (checked above); a phone with nothing open
  X = await mk(390, 'light', true); p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.phoneNone = await block(p);
  expect(out.phoneNone.last === 'No update has run yet.' && out.phoneNone.btn.disabled && out.phoneNone.phone && !out.phoneNone.state, 'phone, nothing yet: ' + JSON.stringify(out.phoneNone));
  expect(!(await side(p)), 'phone, nothing yet: no sideways scroll');

  // ═══ Needs you ═══
  // nothing before the first run has finished
  await p.goto(PB); await wait(p, 1500);
  expect(!(await needs(p)).some(n => /Sales library/.test(n.text)), 'before any run: nothing on Needs you');
  // only a failure shows before the first finish
  await setDb(p, SEED([run({ id: 'RUN-F0', status: 'failed', started_at: ago(1), finished_at: ago(1), created_at: ago(1), error: 'REINZ asked to sign in again.' })]));
  await p.goto(PB); await wait(p, 1500);
  out.n0 = (await needs(p)).filter(n => /Sales library/.test(n.text));
  expect(out.n0.length === 1 && /The Sales library update didn't finish/.test(out.n0[0].text) && /REINZ asked to sign in again\./.test(out.n0[0].text) && out.n0[0].done, 'a failure before any finish: only that: ' + JSON.stringify(out.n0));
  // a finished run 11 days ago, a failure since, and a month that doesn't agree
  const OLD = run({ id: 'RUN-OLD', started_at: ago(11), finished_at: ago(11), created_at: ago(11), months: [OCT], added: 2 });
  await setDb(p, SEED([OLD, run({ id: 'RUN-F1', status: 'failed', started_at: ago(2), finished_at: ago(2), created_at: ago(2), error: 'The REINZ page didn\'t load.' })]));
  await p.goto(PB); await wait(p, 1500);
  out.n1 = (await needs(p)).filter(n => /Sales library|on REINZ/.test(n.text));
  expect(out.n1.length === 3 && out.n1.some(n => /The Sales library update didn't finish/.test(n.text) && /The REINZ page didn't load\./.test(n.text) && n.done)
    && out.n1.some(n => /No Sales library update has finished in 10 days/.test(n.text) && !n.done)
    && out.n1.some(n => /October: 210 here, 212 on REINZ/.test(n.text) && /Nothing left out by rule\. Nothing is removed by a run\./.test(n.text) && n.done), 'the three rules: ' + JSON.stringify(out.n1));
  expect(!(await side(p)), 'Needs you: no sideways scroll'); await shot(p, 'needs_390_light');
  expect(await needDone(p, /didn't finish/), 'Done on the failure'); await wait(p, 1000);
  expect(await needDone(p, /October: 210 here/), 'Done on the month'); await wait(p, 1000);
  const D4 = await db(p);
  expect(D4.sales_runs.find(x => x.id === 'RUN-F1').seen_at && D4.sales_runs.find(x => x.id === 'RUN-OLD').seen_at, 'Done ticks each run seen');
  await p.goto(PB); await wait(p, 1500);
  out.n2 = (await needs(p)).filter(n => /Sales library|on REINZ/.test(n.text));
  expect(out.n2.length === 1 && /finished in 10 days/.test(out.n2[0].text), 'after Done: only the 10-day line stays (it has no Done): ' + JSON.stringify(out.n2));
  // a new run finishes (today, months that agree): the 10-day line clears by itself
  const r6 = (await rpc(p, 'agent_sales_run_start', { p_trigger: 'saturday' })).data;
  await rpc(p, 'agent_sales_run_finish', { p_id: r6.id, p_result: { added: 1, months: [] } });
  await p.goto(PB); await wait(p, 1500);
  expect(!(await needs(p)).some(n => /Sales library|on REINZ/.test(n.text)), 'a run finished: nothing on Needs you');
  // a month with farm sales left out that still differs: what was left out is in the sub-line
  await setDb(p, SEED([run({ id: 'RUN-FARM', started_at: ago(1), finished_at: ago(1), created_at: ago(1), months: [{ month: '2026-11', reinz_total: 197, left_out: 3, left_out_why: 'farm sales', removed: 1, library_count: 194, agrees: false }] })]));
  await p.goto(PB); await wait(p, 1500);
  out.n3 = (await needs(p)).filter(n => /on REINZ/.test(n.text));
  expect(out.n3.length === 1 && /November: 194 here, 197 on REINZ/.test(out.n3[0].text) && /3 farm sales left out, 1 you removed\. Nothing is removed by a run\./.test(out.n3[0].text), 'the sub-line says what was left out: ' + JSON.stringify(out.n3));
  // Open goes to the Sales library
  await p.evaluate(() => { const li = Array.from(document.querySelectorAll('#pNeeds li')).find(x => /on REINZ/.test(x.innerText)); li.querySelector('[data-need]').click(); }); await wait(p, 1500);
  expect(/appraisals\/sales$/.test(p.url()) && !!(await p.$('#slRun')), 'Open goes to the Sales library: ' + p.url());
  await X.ctx.close();

  // ═══ the importer fix, through the mock ═══
  X = await mk(390, 'light', true); p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB); await wait(p, 800);
  const B = (sales, at) => ({ p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: at || now, sales } });
  await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-1', address: '7 Rbresale Street', suburb: 'Rbvale', sold_on: day(400), price: 500000, bedrooms: 3 }], ago(400)));
  const early = (await db(p)).market_sales.find(x => x.listing_id === 'RB-LN-1');
  await rpc(p, 'agent_sale_correct', { p_id: early.id, p_field: 'bedrooms', p_value: 4, p_note: 'RB' });
  await rpc(p, 'agent_property_note_add', { p_sale: early.id, p_body: 'RB note on the earlier sale.', p_audience: 'private' });
  const E0 = await db(p), earlyBefore = JSON.stringify(E0.market_sales.find(x => x.id === early.id)), corBefore = JSON.stringify(E0.sale_corrections), notesBefore = JSON.stringify(E0.property_notes);
  const resale = [{ listing_id: 'RB-LN-1', address: '7 Rbresale Street', suburb: 'Rbvale', sold_on: day(5), price: 700000, bedrooms: 3 }, { address: 'no price' }];
  out.re1 = (await rpc(p, 'agent_sales_import', B(resale))).data;
  let E1 = await db(p);
  const fresh = E1.market_sales.find(x => x.id === out.re1.ids[0]);
  expect(out.re1.added === 1 && fresh.id !== early.id && fresh.listing_id === null && JSON.stringify(E1.market_sales.find(x => x.id === early.id)) === earlyBefore
    && JSON.stringify(out.re1.notes) === JSON.stringify([{ n: 1, notes: ['that listing number is already on another sale, so it was left off this one'] }]), 'a resale under the same listing number is added; the earlier sale untouched: ' + JSON.stringify(out.re1));
  expect(JSON.stringify(out.re1.outcomes) === JSON.stringify([{ n: 1, id: fresh.id, added: true, changed: true, fields: [] }, { n: 2, skipped: true, why: 'a sale needs its suburb, sold_on and price' }]), 'each sale\'s outcome in batch order (095: with what changed, and why one was skipped): ' + JSON.stringify(out.re1.outcomes));
  out.re2 = (await rpc(p, 'agent_sales_import', B(resale.slice(0, 1)))).data;
  const E2 = await db(p);
  expect(out.re2.added === 0 && out.re2.updated === 0 && out.re2.unchanged === 1 && out.re2.ids[0] === fresh.id && JSON.stringify(E2.market_sales) === JSON.stringify(E1.market_sales), 'the same batch with the same gathered time again changes nothing: ' + JSON.stringify(out.re2));
  // within 7 days: the one sale is updated
  const w1 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-2', address: '11 Rbsame Street', suburb: 'Rbhill', sold_on: day(20), price: 600000 }]))).data;
  const w2 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-2', address: '11 Rbsame St, Rbhill', suburb: 'Rbhill', sold_on: day(13), price: 610000 }], new Date(Date.now() + 60000).toISOString()))).data;
  const E3 = await db(p), one = E3.market_sales.filter(x => x.listing_id === 'RB-LN-2');
  expect(w2.updated === 1 && w2.ids[0] === w1.ids[0] && one.length === 1 && one[0].price === 610000 && one[0].sold_on === day(20), 'a listing match within 7 days updates the one sale: ' + JSON.stringify(w2));
  // REINZ moved the date 10 days at the same price: still the one sale (date kept); a different price 10 days apart is a new sale
  const m1 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-4', address: '13 Rbmove Street', suburb: 'Rbhill', sold_on: day(40), price: 555000, bedrooms: 3 }]))).data;
  const m2 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-4', address: '13 Rbmove Street', suburb: 'Rbhill', sold_on: day(30), price: 555000, bedrooms: 4 }], new Date(Date.now() + 60000).toISOString()))).data;
  let mv = (await db(p)).market_sales.filter(x => x.address === '13 Rbmove Street');
  expect(m2.updated === 1 && m2.ids[0] === m1.ids[0] && mv.length === 1 && mv[0].sold_on === day(40) && mv[0].bedrooms === 4, 'same listing, same price, 10 days: the one sale updated, its date kept: ' + JSON.stringify(m2));
  const m3 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-4', address: '13 Rbmove Street', suburb: 'Rbhill', sold_on: day(30), price: 590000 }]))).data;
  mv = (await db(p)).market_sales.filter(x => x.address === '13 Rbmove Street');
  expect(m3.added === 1 && mv.length === 2, 'same listing, different price, 10 days apart: a new sale: ' + JSON.stringify(m3));
  // a removed earlier sale doesn't block the resale; the removed sale itself stays out
  const g1 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-3', address: '9 Rbgone Road', suburb: 'Rbvale', sold_on: day(500), price: 410000 }]))).data;
  await p.evaluate(id => window.supabase.createClient().from('market_sales').delete().eq('id', id), g1.ids[0]);
  const g2 = (await rpc(p, 'agent_sales_import', B([{ listing_id: 'RB-LN-3', address: '9 Rbgone Road', suburb: 'Rbvale', sold_on: day(3), price: 650000 }, { listing_id: 'RB-LN-3', address: '9 Rbgone Road', suburb: 'Rbvale', sold_on: day(500), price: 410000 }]))).data;
  expect(g2.added === 1 && /You removed this sale/.test((g2.skipped[0] || {}).why) && (await db(p)).market_sales.find(x => x.id === g2.ids[0]).listing_id === 'RB-LN-3', 'a removed earlier sale doesn\'t block the resale: ' + JSON.stringify(g2));
  const E4 = await db(p);
  expect(JSON.stringify(E4.sale_corrections) === corBefore && JSON.stringify(E4.property_notes) === notesBefore && JSON.stringify(E4.market_sales.find(x => x.id === early.id)) === earlyBefore, 'Tim\'s corrections and notes untouched');
  const gE = (await rpc(p, 'agent_sale_get', { p_id: early.id })).data;
  expect(gE.bedrooms === 4, 'the earlier sale still shows Tim\'s correction');
  await X.ctx.close();

  // ═══ a vendor is refused ═══
  X = await mk(390, 'light', true); p = X.p;
  await signIn(p, VENDOR, SEED(seeded));
  await p.goto(PB); await wait(p, 800);
  out.vend = await p.evaluate(async () => { const c = window.supabase.createClient(); const a = await c.rpc('agent_sales_runs'), r = await c.rpc('agent_sales_run_request'), s = await c.rpc('agent_sales_run_start', { p_trigger: 'hand' });
    return [!!a.error, !!r.error, !!s.error]; });
  expect(out.vend.every(Boolean), 'a vendor can neither read nor start a run: ' + JSON.stringify(out.vend));
  await X.ctx.close();

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
