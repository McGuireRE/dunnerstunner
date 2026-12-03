// SL4, the DwellHub connection (migration 056, Tim 3 December 2026), against the mock database, with invented data only (every address
// RB) and no network: DwellHub's approval page is a stand-in the test serves. The DwellHub page (settings/dwellhub) from the Sales
// library; a vendor never sees it; Connect goes to DwellHub and comes back to the exact return address (dwellhub/callback), the code
// gone from the address at once and never kept in the browser; a trial of five; a correction and "Leave out of appraisals" go by
// themselves (a change, a removal); everything, with one sale DwellHub does not take shown with its reason; the undertaking wait;
// declining; a return with nothing; stop. No sideways scroll at 390 px, light and dark. Screenshots: tests/out/dwellhub_*.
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
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const TIM = 'agent-test@example.com', VENDOR = 'rb-owner@example.com';
const STATE = 'RBSTATE' + 'x'.repeat(40);
const sale = (i, suburb, ago, price, address, type, x) => Object.assign({ id: 'MS' + i, suburb, sold_on: day(ago), price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, property_type: type, days_to_sell: 20,
  method: '', living_areas: null, listing_id: null, photos: [], photos_earlier: false, field_sources: {}, source: 'reinz', source_ref: 'RB-R' + i, gathered_at: weekAgo, left_out: false, created_at: weekAgo, updated_at: weekAgo }, x || {});
const SALES = [sale(1, 'Rbvale', 10, 600000, '12 Rbtest Street', 'House'), sale(2, 'Rbhill', 12, 640000, '7 Rbhill Road', 'House'), sale(3, 'Rbvale', 14, 250000, '1 Rbland Road', 'Residential section', { bedrooms: null, bathrooms: null }),
  sale(4, 'Rbtown', 16, 910000, '44 Rbfar Avenue', 'House'), sale(5, 'Rbvale', 18, 450000, '3 Rbold Lane', 'House'), sale(6, 'Rbvale', 40, 520000, '5 Rbsix Street', 'House'), sale(7, 'Rbhill', 50, 530000, '9 Rbseven Street', 'House')];
const SEED = () => ({ properties: [], property_people: [{ id: 'PP1', property_id: 'PX', position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: VENDOR, phone: '', role: 'owner', source: 'agreement', name_from: 'agreement', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], appraisal_views: [], appraisal_comps: [], appraisal_snapshots: [], appraisal_media: [], storage_objects: {}, appraisal_reports: [],
  appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], suburb_groups: [], market_months: [], market_sales: SALES, sale_corrections: [], property_notes: [], storage_alerts: [] });

(async () => {
  const b = await chromium.launch();
  let reply = 'ok'; const visits = [];
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    // the stand-in for DwellHub's approval page: it sends the browser straight back, as DwellHub does after Approve (or No)
    await ctx.route('https://www.dwellhub.nz/**', r => { visits.push(r.request().url());
      const back = PB + 'dwellhub/callback?' + (reply === 'deny' ? 'error=access_denied' : 'code=dhc_RBCODE') + '&state=' + STATE;
      r.fulfill({ contentType: 'text/html', body: `<!doctype html><title>RB stand-in</title><script>location.replace(${JSON.stringify(back)})</script>` }); });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `dwellhub_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const mode = (p, m) => p.evaluate(x => { if (x) localStorage.setItem('dhMode', x); else localStorage.removeItem('dhMode'); }, m);
  const state = p => p.evaluate(() => { const g = s => { const e = document.querySelector(s); return e ? e.textContent.trim() : null; };
    return { status: g('#dhStatus'), note: g('#dhNote'), counts: (g('#dhCounts') || '').replace(/\s*\?\s*$/, '').trim() || null, msg: g('#dhMsg'), kind: (document.querySelector('#dhMsg') || { dataset: {} }).dataset.kind || '',
      btns: Array.from(document.querySelectorAll('#dhState button:not(.qm)')).map(x => x.id).filter(Boolean), sends: Array.from(document.querySelectorAll('#dhSends li .small')).map(x => x.textContent.trim()),
      rejected: Array.from(document.querySelectorAll('#dhRejected li')).map(x => x.querySelector('strong').textContent + ' | ' + x.querySelector('.small').textContent.trim()) }; });

  // ── a vendor never sees it ──
  let X = await mk(390), p = X.p;
  await signIn(p, VENDOR, SEED());
  await p.goto(PB + 'settings/dwellhub'); await wait(p, 1200);
  expect(!(await p.$('#dhPage')) && !(await p.$('#dhConnect')), 'a vendor: no DwellHub page');
  out.vendorRpc = await p.evaluate(() => window.supabase.createClient().rpc('agent_dwellhub_status').then(r => (r.error || {}).message || 'answered'));
  expect(out.vendorRpc === 'Agent only', 'a vendor: the status is refused: ' + out.vendorRpc);
  await X.ctx.close();

  // ── Tim: from the Sales library ──
  X = await mk(390); p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  await p.click('#slPage .toolbar a[data-plink="settings/dwellhub"]'); await wait(p, 900);
  out.first = await state(p);
  expect(out.first.status === 'Not connected' && out.first.btns.join() === 'dhConnect' && !out.first.counts, 'not connected: one button, Connect DwellHub: ' + JSON.stringify(out.first));
  expect((await p.textContent('#dhConnect')) === 'Connect DwellHub' && new URL(p.url()).pathname === '/portal/settings/dwellhub', 'its own address');
  expect(!(await p.$('#dhPage .agent-flag')), 'no "Only you see this" label (screen economy)');
  expect(!(await side(p)), 'not connected: no sideways scroll at 390'); await shot(p, 'none_390_light');

  // DwellHub doesn't have the return address yet: the exact address to add is shown, and the browser goes nowhere
  await mode(p, 'notListed'); await p.click('#dhConnect'); await wait(p, 700);
  out.notListed = await state(p);
  expect(out.notListed.kind === 'err' && out.notListed.msg.includes('https://portal.dunnerstunner.co.nz/dwellhub/callback') && !visits.length, 'not listed: the exact return address to add: ' + out.notListed.msg);
  expect(!(await side(p)), 'the long address wraps: no sideways scroll'); await shot(p, 'not_listed_390_light');

  // ── where things stand can't be read: say so, and never offer Connect (3 Dec: Tim saw Connect after a connection that had worked) ──
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_dwellhub_status'));
  await p.goto(PB + 'settings/dwellhub'); await p.waitForSelector('#dhErr');
  expect(!(await p.$('#dhConnect')) && /Try again/.test(await p.textContent('#dhErr')), 'status unreadable: an error with Try again, no Connect button');
  await p.evaluate(() => localStorage.removeItem('mockFailRpc')); await p.click('#dhRetry'); await p.waitForSelector('#dhConnect');
  // ── a slow read never shows a bare "Loading..." (the 20-second start-up check would replace the page) ──
  expect(!(await p.$('#main > .loading')), 'no bare Loading placeholder on the DwellHub page');

  // ── connect: to DwellHub and straight back ──
  await mode(p, ''); await p.click('#dhConnect'); await p.waitForSelector('#dhPage #dhTrial');
  out.back = await state(p); out.backUrl = p.url();
  expect(visits.length === 1 && visits[0] === 'https://www.dwellhub.nz/agent/connect/dhq_rbtest', 'the browser went to DwellHub\'s own page, once: ' + JSON.stringify(visits));
  expect(out.back.status === 'Connected' && out.back.msg === 'Connected. Start with a trial of five sales.' && out.back.kind === 'ok', 'back and connected: ' + JSON.stringify(out.back));
  expect(out.backUrl === PB + 'settings/dwellhub', 'the address is the DwellHub page, with no code in it: ' + out.backUrl);
  out.kept = await p.evaluate(() => { let s = ''; for (const st of [localStorage, sessionStorage]) for (let i = 0; i < st.length; i++) { const k = st.key(i); if (k !== 'mockdb') s += k + '=' + st.getItem(k) + ';'; } return /dhc_RBCODE/.test(s) || /dhc_RBCODE/.test(document.cookie) || /dhc_RBCODE/.test(location.href); });
  expect(!out.kept, 'the code is not kept anywhere in the browser');
  expect(out.back.counts === '0 on DwellHub · 7 not sent yet' && out.back.btns.join() === 'dhTrial,dhAll,dhStop', 'connected, nothing sent: trial first: ' + JSON.stringify(out.back));
  expect((await p.getAttribute('#dhTrial', 'class')).includes('primary') && !(await p.getAttribute('#dhAll', 'class')).includes('primary'), 'the trial is the main button until something is sent');
  await shot(p, 'connected_390_light');

  // ── a trial of five ──
  await p.click('#dhTrial'); await p.waitForSelector('#dhSends li');
  out.trial = await state(p);
  expect(out.trial.counts === '5 on DwellHub · 2 not sent yet' && out.trial.msg === 'Sent 5. Check them on DwellHub before you send everything.' && out.trial.sends.length === 1 && out.trial.sends[0] === 'Trial · 5 added', 'the trial: five across, two waiting: ' + JSON.stringify(out.trial));
  expect((await p.getAttribute('#dhAll', 'class')).includes('primary'), 'after the trial, Send everything is the main button');
  let D = await db(p);
  expect(Object.keys(D.dwellhub.sent).sort().join() === 'MS1,MS2,MS3,MS4,MS5', 'the five newest went: ' + Object.keys(D.dwellhub.sent));
  expect(!(await side(p)), 'after the trial: no sideways scroll'); await shot(p, 'trial_390_light');

  // ── a correction goes by itself ──
  await p.goto(PB + 'appraisals/sales/MS1'); await p.waitForSelector('[data-sl-edit="bedrooms"]');
  await p.click('[data-sl-edit="bedrooms"]'); await p.fill('#slEditIn', '4'); await p.click('#slEditSave'); await wait(p, 2800);
  D = await db(p);
  expect(D.dwellhub.calls.slice(-1)[0] === 'send:changes' && D.dwellhub.sends.length === 2 && D.dwellhub.sends[1].changed === 1 && D.dwellhub.sends[1].trigger === 'changes' && JSON.parse(D.dwellhub.sent.MS1.hash).bedrooms === 4,
    'a correction: sent at once as a change, with Tim\'s value: ' + JSON.stringify(D.dwellhub.sends[1]));
  // three quick corrections in a row: one send, not three
  const nBefore = D.dwellhub.sends.length;
  for (const v of ['5', '6', '4']) { await p.click('[data-sl-edit="bedrooms"]'); await p.fill('#slEditIn', v); await p.click('#slEditSave'); await wait(p, 400); }
  await wait(p, 2800); D = await db(p);
  expect(D.dwellhub.sends.length === nBefore && JSON.parse(D.dwellhub.sent.MS1.hash).bedrooms === 4, 'three quick corrections back to the same value: one check, nothing to send');
  for (const v of ['5', '6']) { await p.click('[data-sl-edit="bedrooms"]'); await p.fill('#slEditIn', v); await p.click('#slEditSave'); await wait(p, 400); }
  await wait(p, 2800); D = await db(p);
  expect(D.dwellhub.sends.length === nBefore + 1 && D.dwellhub.calls.filter(c => c === 'send:changes').length === 3 && JSON.parse(D.dwellhub.sent.MS1.hash).bedrooms === 6, 'two quick corrections: one send, with the last value: ' + JSON.stringify(D.dwellhub.calls));
  // a correction to a sale DwellHub doesn't hold yet sends nothing before the full send
  await p.goto(PB + 'appraisals/sales/MS6'); await p.waitForSelector('[data-sl-edit="bedrooms"]');
  await p.click('[data-sl-edit="bedrooms"]'); await p.fill('#slEditIn', '2'); await p.click('#slEditSave'); await wait(p, 2800);
  D = await db(p);
  expect(D.dwellhub.sends.length === nBefore + 1 && !D.dwellhub.sent.MS6, 'a correction to a sale not yet sent: nothing goes before the full send');
  // ── "Leave out of appraisals": removed from DwellHub ──
  await p.goto(PB + 'appraisals/sales/MS2'); await p.waitForSelector('#slOut');
  await p.evaluate(() => document.querySelector('#slOut').click()); await wait(p, 2800);
  D = await db(p);
  expect(D.dwellhub.sends.length === nBefore + 2 && D.dwellhub.sends[nBefore + 1].removed === 1 && !D.dwellhub.sent.MS2, 'left out: removed from DwellHub: ' + JSON.stringify(D.dwellhub.sends.slice(-1)[0] || null));

  // ── everything, with one sale DwellHub doesn't take ──
  await p.goto(PB + 'settings/dwellhub'); await p.waitForSelector('#dhAll');
  out.before = await state(p);
  expect(out.before.counts === '4 on DwellHub · 2 not sent yet', 'before the full send: ' + out.before.counts);
  await mode(p, 'reject1'); await p.click('#dhAll'); await p.waitForSelector('#dhRejected');
  out.all = await state(p);
  expect(out.all.counts === '5 on DwellHub · up to date' && out.all.rejected.length === 1 && / \| .* · A sale needs a suburb\.$/.test(out.all.rejected[0]) && /Full send · 1 added, 1 not taken$/.test(out.all.sends[0]), 'everything: one not taken, shown with its reason: ' + JSON.stringify(out.all));
  expect(out.all.btns.join() === 'dhStop', 'up to date: nothing to press but Stop: ' + out.all.btns);
  expect(!!(await p.$('#dhRejected a[data-plink^="appraisals/sales/"]')), 'the sale not taken opens from here');
  expect(!(await side(p)), 'after the full send: no sideways scroll'); await shot(p, 'full_390_light');
  await mode(p, '');

  // ── DwellHub's undertaking has changed: waiting on Tim, nothing lost, no reconnect ──
  await mode(p, 'waiting');
  await p.goto(PB + 'appraisals/sales/MS4'); await p.waitForSelector('[data-sl-edit="bedrooms"]');
  await p.click('[data-sl-edit="bedrooms"]'); await p.fill('#slEditIn', '5'); await p.click('#slEditSave'); await wait(p, 2800);
  await p.goto(PB + 'settings/dwellhub'); await p.waitForSelector('#dhSend');
  out.waiting = await state(p);
  expect(out.waiting.status === 'Waiting on you' && /accept the updated undertaking/.test(out.waiting.note) && out.waiting.counts === '5 on DwellHub · 1 waiting to go' && out.waiting.btns.join() === 'dhSend,dhStop', 'waiting on Tim: ' + JSON.stringify(out.waiting));
  expect(!(await side(p)), 'waiting: no sideways scroll'); await shot(p, 'waiting_390_light');
  await mode(p, ''); await p.click('#dhSend'); await p.waitForFunction(() => (document.querySelector('#dhStatus') || {}).textContent === 'Connected');
  out.resumed = await state(p);
  expect(out.resumed.counts === '5 on DwellHub · up to date' && /^Sent 1\./.test(out.resumed.msg), 'once he has ticked on DwellHub: the waiting sale goes: ' + JSON.stringify(out.resumed));

  // ── dark, and a wide screen ──
  D = await db(p);
  await X.ctx.close(); X = await mk(390, 'dark'); p = X.p;
  await signIn(p, TIM, null); await p.evaluate(d => localStorage.setItem('mockdb', JSON.stringify(d)), D);
  await p.goto(PB + 'settings/dwellhub'); await p.waitForSelector('#dhPage');
  expect(!(await side(p)), 'dark: no sideways scroll at 390'); await shot(p, 'full_390_dark');
  await X.ctx.close(); X = await mk(1200); p = X.p;
  await signIn(p, TIM, null); await p.evaluate(d => localStorage.setItem('mockdb', JSON.stringify(d)), D);
  await p.goto(PB + 'settings/dwellhub'); await p.waitForSelector('#dhPage');
  expect(!(await side(p)), 'wide: no sideways scroll'); await shot(p, 'full_1200_light');

  // ── stop ──
  await p.click('#dhStop'); await p.waitForSelector('#dhConnect');
  out.stopped = await state(p);
  expect(out.stopped.status === 'Stopped' && out.stopped.msg === 'Stopped. Nothing more is sent.' && out.stopped.btns.join() === 'dhConnect', 'stopped: ' + JSON.stringify(out.stopped));
  // a correction after stopping sends nothing, and the page stops asking
  await p.goto(PB + 'appraisals/sales/MS5'); await p.waitForSelector('[data-sl-edit="bedrooms"]');
  await p.click('[data-sl-edit="bedrooms"]'); await p.fill('#slEditIn', '6'); await p.click('#slEditSave'); await wait(p, 2800);
  D = await db(p); const nSends = D.dwellhub.sends.length;
  expect(JSON.parse(D.dwellhub.sent.MS5.hash).bedrooms === 3, 'after a stop a correction is not sent');

  // ── declining on DwellHub, and a return with nothing ──
  await p.goto(PB + 'settings/dwellhub'); await p.waitForSelector('#dhConnect');
  reply = 'deny'; await p.click('#dhConnect'); await p.waitForFunction(() => /chose not to connect/.test((document.querySelector('#dhMsg') || {}).textContent || ''));
  out.declined = await state(p);
  expect(out.declined.status === 'Stopped' && out.declined.kind === 'err' && p.url() === PB + 'settings/dwellhub', 'declined: nothing changed, said plainly: ' + JSON.stringify(out.declined));
  await p.goto(PB + 'dwellhub/callback'); await p.waitForSelector('#dhPage');
  out.bare = await state(p);
  expect(!out.bare.msg && out.bare.status === 'Stopped' && p.url() === PB + 'settings/dwellhub', 'the return address opened again later (Back): just the page, no error, nothing changed: ' + JSON.stringify(out.bare));
  await p.goto(PB + 'dwellhub/callback?code=dhc_RBCODE&state=' + 'z'.repeat(43)); await p.waitForSelector('#dhPage');
  out.forged = await state(p);
  expect(out.forged.status === 'Stopped' && out.forged.kind === 'err' && !/code=/.test(p.url()), 'a return with a state nobody started: refused: ' + JSON.stringify(out.forged));
  D = await db(p); expect(D.dwellhub.sends.length === nSends && D.dwellhub.status === 'stopped', 'none of that sent or connected anything');

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 2));
})().catch(e => { console.log(JSON.stringify({ errs: ['crashed: ' + (e && e.stack || e)] }, null, 2)); process.exit(0); });
