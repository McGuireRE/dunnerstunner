// The way of selling (120, look 18; Tim, 29 December 2026: "make pricing the property a separate category ... remove the recommended highlight, make the marketing
// method selectable, and allow me to default select/prefill one in the setup"), against the mock database with made-up people and figures only. The
// database's own rules are tests/way-of-selling-rollback.sql's. Covers, at 390 px, light and dark: (1) step 5: the chips, a figure, Leave it open; (2) the
// sellers' card: eight ways in two groups, his picked, nothing recommended; (3) each seller's tap, saved, theirs alone, with no signal, and closed;
// (4) what he sees: Home, "What they'd like", "Use this", the draft agreement; (5) presenting; (6) the updated version takes the one he used; (7) a
// copy sealed at look 17 stays as it was. Screenshots: tests/out/ways_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), AS = path.join(__dirname, '..', 'assets'), read = (...a) => fs.readFileSync(path.join(...a), 'utf8');
const bundle = read(__dirname, '..', 'portal.js'), shell = read(ROOT, 'portal', 'index.html'), html = read(__dirname, '..', 'index.html'), cat = read(ROOT, 'catalogue.js'), mock = read(__dirname, 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/', errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString(), day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000f7', P1 = '22222222-bbbb-4bbb-8bbb-0000000000f7', AG = '33333333-cccc-4ccc-8ccc-0000000000f7', N1 = '55555555-eeee-4eee-8eee-0000000000f1', N2 = '55555555-eeee-4eee-8eee-0000000000f2', VER = 'v3.15-26102026';
const TIM = 'agent-test@example.com', ONE = 'rb-owner@example.com', TWO = 'rb-other@example.com';
const SETUP = { v: 1, suburb: 'Saint Clair', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const person = (id, i, n, em) => ({ id, agreement_id: AG, position: i, legal_name: n + (i === 1 ? ' Rbowner' : ' Rbother'), pref_name: n, email: em, phone: '', signed_at: null, created_at: now, updated_at: now });
const SEED = () => ({ properties: [{ id: P1, address: '4 Example Road, Saint Clair', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [[1, 'Robin', ONE], [2, 'Casey', TWO]].map(([i, n, em]) => ({ id: '44444444-dddd-4ddd-8ddd-0000000000f' + i, property_id: P1, position: i, legal_name: person('', i, n, em).legal_name, pref_name: n, email: em, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now })),
  agreements: [{ id: AG, property_id: P1, ref: 'RB-1', address: '4 Example Road, Saint Clair', status: 'draft', agreement_version: VER, legal: {}, created_at: now, updated_at: now, config: { appr: 'given', ask: '700,000', mktMode: 'later', limOn: true, adminOn: false, method: 'Deadline sale' },
    answers: { capacity: 'Owners', gst: 'no', titleOk: true, work: 'no', wt: 'no', meth: 'no', def: 'no', prior: 'none', pBed: '3', pBath: '1', pType: 'House' } }], agreement_people: [person(N1, 1, 'Robin', ONE), person(N2, 2, 'Casey', TWO)],
  agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], tap_list_extras: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '4 Example Road, Saint Clair', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [], asks: { v: 1, mode: 'none' } }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], appraisal_reports: [], market_sales: [] });

// window.__cutReads: every read answers as the real client does with no signal (a returned error, not a throw), and counts itself
const CUT = `(() => { const make = window.supabase.createClient; window.supabase.createClient = (...a) => { const c = make(...a), from0 = c.from.bind(c); c.from = t => { if (window.__cutReads == null) return from0(t); window.__cutReads++;
  const q = new Proxy({}, { get: (_, k) => k === 'then' ? (f, g) => Promise.resolve({ data: null, error: { message: 'TypeError: Failed to fetch' } }).then(f, g) : () => q }); return q; }; return c; }; })();`;

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: 2 }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock + '\n;' + CUT }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' })); await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell })); await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html })); await ctx.route(OB + 'portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(OB + 'assets/**', r => { const f = path.join(AS, decodeURIComponent(new URL(r.request().url()).pathname.replace('/onboarding/assets/', ''))); return f.startsWith(AS) && fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f, headers: { 'Access-Control-Allow-Origin': '*' } }) : r.fulfill({ status: 404, body: '' }); });
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); }); p.on('dialog', d => d.accept()); return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 500), shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `ways_${n}.png`), fullPage: true });
  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) await el.screenshot({ path: path.join(__dirname, 'out', `ways_${n}.png`) }); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn, k) => p.evaluate(([s, k]) => { const d = JSON.parse(localStorage.getItem(k) || '{}'); (new Function('d', s))(d); localStorage.setItem(k, JSON.stringify(d)); }, [fn, k || 'mockdb']);
  const side = async (p, w) => expect(!(await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth)), 'no sideways scroll: ' + w);
  const as = (p, email) => p.evaluate(([em, tim]) => { localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); }, [email, TIM]);
  const txt = (p, s) => p.evaluate(x => { const e = document.querySelector(x); return e ? e.innerText.replace(/\s+/g, ' ').trim() : ''; }, s), has = async (p, s, re, m) => { const t = await txt(p, s); expect(re.test(t), `${m}: ${t.slice(0, 260)}`); };
  const go = async (p, u, ms) => { await p.goto(u); await wait(p, ms || 1500); }, link = OB + '?appraisal=' + AV, two = p => p.click('.apv-pagetab[data-apv-page="2"]').then(() => wait(p, 500));


  const X = await mk(390), p = X.p; await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); }, SEED()); await as(p, TIM);
  const setup = async p => (await db(p)).appraisal_views.find(a => a.id === AV).setup, evs = async (p, k) => ((await db(p)).appraisal_events || []).filter(e => e.kind === k), ag = async p => (await db(p)).agreements[0];
  const ways = p => p.evaluate(() => [...document.querySelectorAll('[data-ways] input')].map(i => i.value + (i.checked ? '*' : '') + (i.disabled ? '-' : '')).join()), tap = async (p, k) => { await p.click(`[data-ways] .apv-way[data-way="${k}"]`); await wait(p, 700); }, note = p => txt(p, '[data-way-note]');
  const pickChip = async (p, k) => { await p.click(`#apsMethod label:has(input[value="${k}"])`); await wait(p, 250); };
  const write = p => p.evaluate(av => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views.find(a => a.id === av); const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 600000, high: 660000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } }); Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); }, AV);
  const ALL = 'deadline,auction,tender,eoi,over,from,ask,negotiation', on = (k, off) => ALL.split(',').map(x => x + (x === k ? '*' : '') + (off ? '-' : '')).join();
  await write(p);

  // ── 1. step 5 ──
  await go(p, PB + `appraisals/${AV}/step/5`, 2500); await has(p, '#apsMethod', /By a set date Deadline sale Auction Tender Expressions of interest By price or negotiation Enquiries over Negotiable from Asking price By negotiation Leave it open/i, 'the chips, in two groups');
  expect(await p.isChecked('#apsMethod input[value="deadline"]') && !(await p.isVisible('#apsFigWrap')), 'his pick is on, and no figure is asked for a date'); await side(p, 'step 5'); await shot(p, 'step5');
  await pickChip(p, 'over'); expect(await p.isVisible('#apsFigWrap'), 'a price way asks for a figure'); await p.fill('#apsFigure', '620000'); await p.press('#apsFigure', 'Tab'); await wait(p, 2500); { const s = await setup(p); expect(s.method === 'over' && /^\$?620,?000$/.test(s.methodFigure), 'both saved by themselves: ' + JSON.stringify([s.method, s.methodFigure])); }
  await p.fill('#apsFigure', '620.000'); await p.press('#apsFigure', 'Tab'); await wait(p, 1500); expect((await setup(p)).methodFigure !== '620.000' && /needs to be one amount/.test(await txt(p, '#main')), 'a slip of the finger is caught, never shown as $620'); await p.fill('#apsFigure', '620000'); await p.press('#apsFigure', 'Tab'); await wait(p, 1500);
  await shotEl(p, '#apsMethod', 'step5_price'); await pickChip(p, 'negotiation'); await wait(p, 2500); { const s = await setup(p); expect(s.method === 'negotiation' && !s.methodFigure, 'one with no figure leaves none behind: ' + JSON.stringify([s.method, s.methodFigure])); }
  await pickChip(p, 'open'); await wait(p, 2500); expect((await setup(p)).method === 'open', 'left open'); await go(p, PB + 'appraisals/' + AV, 2500); await two(p); expect(await ways(p) === on('', true), 'left open: none picked on his page, and he can\'t tap them there: ' + await ways(p));
  await go(p, PB + `appraisals/${AV}/step/5`, 2500); await pickChip(p, 'over'); await p.fill('#apsFigure', '$620,000'); await wait(p, 2500);

  // ── 2. his page, and what they are sent ──
  await go(p, PB + 'appraisals/' + AV, 2500); await two(p); await has(p, '[data-ways]', /^How would you like to sell\? .*Enquiries over \$620,000/, 'the figure is in its name');
  expect(await ways(p) === on('over', true) && !/recommend/i.test(await txt(p, '[data-ways]')), 'the one he picked, and nothing recommended'); expect(!/\bA (deadline|price)[^.]*recommended|marked\./i.test(await txt(p, '#apvDoc')), 'nor anywhere else on the page');
  expect(await p.evaluate(() => { const a = document.querySelector('.apv-wave, .apv-campaign, [class*="apv-w"] svg'), w = document.querySelector('[data-ways]'), k = document.querySelector('.apv-weeks'); return !!(w.compareDocumentPosition(k) & 4); }), 'then the weeks ahead');
  const sent = await p.evaluate(async ([av, a, c]) => { const x = await window.supabase.createClient('x', 'y').rpc('agent_appraisal_send', { p_id: av, p_recipients: [a, c], p_subject: 'RB', p_body: 'Hello\n\n[the appraisal link]\n\nTim', p_extras: { book: 2 } }); return x.error ? x.error.message : 'ok'; }, [AV, ONE, TWO]);
  const S = (await db(p)).appraisal_snapshots[0]; expect(S && S.content.look === 21 && !/recommended,|method is marked/i.test(JSON.stringify(S.content)), 'sent at look 18, with nothing recommended in it: ' + sent);

  // ── 3. a seller ──
  for (const scheme of ['dark', 'light']) { const Y = await mk(390, scheme); await Y.p.goto(PB); await Y.p.evaluate(s => localStorage.setItem('mockdb', JSON.stringify(s)), await db(p)); await as(Y.p, ONE); await go(Y.p, link, 2500); await two(Y.p); await side(Y.p, 'the sellers\' page, ' + scheme);
    await shotEl(Y.p, '[data-ways]', 'sellers_' + scheme); await tap(Y.p, 'tender'); await shotEl(Y.p, '[data-ways]', 'sellers_picked_' + scheme); await Y.ctx.close(); }
  await as(p, ONE); await go(p, link, 2500); await two(p); expect(await ways(p) === on('over'), 'opens on the one Tim picked, and each can be tapped: ' + await ways(p));
  await tap(p, 'auction'); expect(await note(p) === 'Saved.' && await ways(p) === on('auction'), 'a tap picks it and says so: ' + await note(p)); { const e = await evs(p, 'method_chosen'); expect(e.length === 1 && e[0].actor === ONE && e[0].detail.method === 'auction', 'kept as theirs'); } expect((await ag(p)).config.method === 'Deadline sale', 'and the agreement hasn\'t moved');
  await tap(p, 'auction'); expect((await evs(p, 'method_chosen')).length === 1, 'the same one again is nothing new'); await go(p, link, 2500); await two(p); expect(await ways(p) === on('auction') && await note(p) === '', 'still there next time, with nothing said');
  // the keyboard
  await p.focus('[data-ways] input[value="auction"]'); await p.keyboard.press('ArrowDown'); await wait(p, 700); expect(await ways(p) === on('tender') && await note(p) === 'Saved.', 'the arrow keys pick too: ' + await ways(p));
  // no signal
  await p.evaluate(() => localStorage.setItem('mockWayFail', '1')); await tap(p, 'from'); expect(/^Not saved: there's no signal\. Tap it again when you have it\.$/.test(await note(p)), 'no signal: told so: ' + await note(p)); await shotEl(p, '[data-ways]', 'sellers_nosignal'); await p.evaluate(() => localStorage.removeItem('mockWayFail'));
  await tap(p, 'from'); expect(await note(p) === 'Saved.' && (await evs(p, 'method_chosen')).pop().detail.method === 'from', 'the same one tapped again saves');
  // the other owner
  await as(p, TWO); await go(p, link, 2500); await two(p); expect(await ways(p) === on('over') && !/Robin.{0,40}(picked|likes)/.test(await txt(p, '#apvDoc')), 'the other owner sees Tim\'s, not the first one\'s'); await tap(p, 'tender');

  // ── 4. what Tim sees ──
  await as(p, TIM); await go(p, PB, 2500); await has(p, 'body', /Robin.{0,10} picked a way of selling: Negotiable from/, 'under Needs you'); await has(p, 'body', /Casey.{0,10} picked a way of selling: Tender/, 'one for each'); expect(!/picked a way of selling: Auction/.test(await txt(p, 'body')), 'only the latest of each'); await shot(p, 'home');
  await go(p, PB + 'appraisals/' + AV, 3000); await has(p, '#apTold', /What they'd like Casey.*: Tender You had enquiries over Use this Robin.*: Negotiable from You had enquiries over Use this/, 'both, with his own beside'); await side(p, 'his page'); await shotEl(p, '#wayTold', 'told');
  await p.click('#apTold [data-way-take="0"]'); await wait(p, 900); await has(p, '#apTold', /Saved\. Your draft agreement now says "Tender"\./, 'Use this, and what it did'); { const a = await ag(p); expect(a.config.method === 'Tender' && a.config.ask === '700,000', 'the draft agreement takes it, and nothing else of it moves: ' + JSON.stringify(a.config)); } await shotEl(p, '#wayTold', 'used');
  expect((await db(p)).appraisal_snapshots.length === 1 && JSON.stringify((await db(p)).appraisal_snapshots[0].content) === JSON.stringify(S.content), 'the sent copy never changes'); await go(p, PB + 'appraisals/' + AV, 2500); expect(!(await p.$('#wayTold')), 'and there is nothing left to do'); await go(p, PB, 2500); expect(!/picked a way of selling/.test(await txt(p, 'body')), 'nor under Needs you');
  await as(p, ONE); await go(p, link, 2500); await two(p); expect(await ways(p) === on('tender'), 'both sellers see the one he used: ' + await ways(p));

  // ── 5. presenting ──
  await as(p, TIM); await go(p, PB + `appraisals/${AV}/present`, 2500); await two(p); expect(await ways(p) === on('tender'), 'presenting: the one he used, ready to tap: ' + await ways(p)); await tap(p, 'ask'); await has(p, '[data-way-note]', /^Use this$/, 'a tap offers Use this'); expect((await ag(p)).config.method === 'Tender', 'and changes nothing yet'); await shotEl(p, '[data-ways]', 'presenting');
  await p.click('[data-way-use]'); await wait(p, 900); expect(await note(p) === 'Saved.' && (await ag(p)).config.method === 'Price by negotiation', 'then it does: ' + await note(p)); await side(p, 'presenting');

  // what it did besides is kept for his own page, not said in front of them
  await edit(p, `d.agreements[0].config.methodDate = 'RB Friday, 2pm';`); await go(p, PB + `appraisals/${AV}/present`, 2500); await two(p); await tap(p, 'eoi'); await p.click('[data-way-use]'); await wait(p, 1200); expect(await note(p) === "Saved. There's a note for you on your own page." && !/RB Friday/.test(await txt(p, 'body')), 'presenting with a date set: ' + await note(p));
  await tap(p, 'auction'); await p.click('[data-way-use]'); await wait(p, 1200);
  await go(p, PB + 'appraisals/' + AV, 3000); await has(p, '#apTold', /now says "Auction"\. The date it had \(RB Friday, 2pm\) was for the old way, so it's cleared\. Got it/, 'then told on his own page'); await p.click('[data-way-read]'); await wait(p, 300); expect(!(await p.$('#wayTold')), 'and gone once read');
  await go(p, PB + `appraisals/${AV}/present`, 2500); await two(p); await tap(p, 'ask'); await p.click('[data-way-use]'); await wait(p, 1200); await go(p, PB + 'appraisals/' + AV, 2500); if (await p.$('[data-way-read]')) await p.click('[data-way-read]');
  // a read that fails while he presents never puts an error in front of the sellers
  await go(p, PB + `appraisals/${AV}/present`, 2500); await two(p); await tap(p, 'tender'); await p.evaluate(() => { localStorage.setItem('mockWayFail', '1'); window.__toasts = []; new MutationObserver(m => m.forEach(x => x.addedNodes.forEach(n => window.__toasts.push(n.textContent || '')))).observe(document.body, { childList: true, subtree: true }); }); await p.evaluate(() => { window.__cutReads = 0; }); await p.click('[data-way-use]'); await wait(p, 1200); const cut = await p.evaluate(() => { const n = window.__cutReads; delete window.__cutReads; return n; });
  { const t = await p.evaluate(() => window.__toasts.join(' | ')); expect(cut > 0 && !/TypeError|Failed to fetch/.test(t + await txt(p, 'body')) && /Not saved: there's no signal/.test(await note(p)), 'no signal while presenting: said plainly, once: ' + JSON.stringify([cut, await note(p), t.slice(0, 200)])); } await p.evaluate(() => localStorage.removeItem('mockWayFail'));
  const kept = await p.evaluate(() => localStorage.getItem('mockdb'));
  // ── 6. an updated version takes the one he used ──
  await go(p, PB + 'appraisals/' + AV, 2500); { const n0 = (await db(p)).appraisal_views.length; await p.click('#apNewVer, [data-ap-newver], button:has-text("Make an updated version")'); await wait(p, 3500); const V = (await db(p)).appraisal_views; const v = V.find(a => a.status === 'draft'); expect(V.length === n0 + 1 && v.setup.method === 'ask' && !v.setup.methodFigure, 'the new draft: ' + JSON.stringify(v && [v.setup.method, v.setup.methodFigure])); }

  // one already started takes a later "Use this" too, so the next one they get says what the agreement says
  await edit(p, `d.agreements[0].config.methodDate = 'RB Thursday, 4pm';`); await as(p, ONE); await go(p, link, 2500); await two(p); await tap(p, 'auction'); await as(p, TIM); await go(p, PB + 'appraisals/' + AV, 3000); await p.click('#apTold [data-way-take="0"]'); await wait(p, 1500);
  { const d = await db(p), v = d.appraisal_views.find(a => a.status === 'draft'); expect(v.setup.method === 'auction' && d.agreements[0].config.method === 'Auction' && !d.agreements[0].config.methodDate, 'the started version and the agreement both take it, without the old date: ' + JSON.stringify([v.setup.method, d.agreements[0].config])); } await has(p, '#apTold', /now says "Auction"\. The date it had \(RB Thursday, 4pm\) was for the old way, so it's cleared\./, 'and he is told about the date');
  // from Home, where the button knows only which appraisal it is
  await p.evaluate(x => localStorage.setItem('mockdb', x), kept); await edit(p, `d.appraisal_events.push({ id: 990, snapshot_id: '${S.id}', chain_id: '${AV}', property_id: '${P1}', kind: 'change_asked', actor: '${ONE}', at: new Date().toISOString(), detail: { name: 'RB Lawyer', text: 'RB words' }, seen_at: null });`); await go(p, PB, 2500); await p.click('button:has-text("Make an updated version")'); await wait(p, 3500);
  { const v = (await db(p)).appraisal_views.find(a => a.status === 'draft'); expect(v && v.setup.method === 'ask', 'from Home too: ' + JSON.stringify(v && v.setup.method)); }

  // a newer version went, or it was withdrawn, while a seller's page was open
  await as(p, ONE); await go(p, link, 2500); await two(p); await p.evaluate(() => { window.__mockDB.appraisal_snapshots[0].recipients = []; }); await tap(p, 'auction'); expect(await note(p) === 'Not saved: this page has changed since you opened it. Open it again.', 'a page left open too long says so plainly: ' + await note(p));

  // ── gone to be signed ──
  await p.evaluate(x => localStorage.setItem('mockdb', x), kept); await edit(p, `d.agreements[0].status = 'sent';`); await as(p, ONE); await go(p, link, 2500); await two(p); expect(await ways(p) === on('ask', true), 'once it has gone to be signed, it can\'t be changed here: ' + await ways(p));

  // ── 7. a copy sealed before ──
  await edit(p, `const c = d.appraisal_snapshots[0].content; c.look = 17; const h = c.sections.findIndex(s => s.text === 'How would you like to sell?'); c.sections.splice(h, 2, { type: 'heading', text: 'Every way to sell, explained' }, { type: 'para', text: 'Whichever way you choose, you should know how each one works. The recommended method is marked.' }, { type: 'methodcards', rec: 'tender', items: [{ key: 'deadline', name: 'Deadline sale', how: 'RB how.', suits: 'RB suits.', know: 'RB know.' }, { key: 'tender', name: 'Tender', how: 'RB how.', suits: 'RB suits.', know: 'RB know.' }] });`);
  await go(p, link, 2500); await two(p); expect(!(await p.$('[data-ways]')) && await p.evaluate(() => document.querySelectorAll('details.apv-mc').length) === 2, 'a copy sealed at look 17 keeps its own card'); await has(p, '.apv-mcard', /Every way to sell, explained.*The recommended method is marked\..*Recommended/, 'with its words');
  await b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: errs.concat('crashed') }, null, 1)); process.exit(1); });
