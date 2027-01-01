// Buyer development on the appraisal and the agreement (onboarding/BUYER-DEVELOPMENT-PLAN.md, parts 4 and 5), against the mock database.
// Invented home and people only. Covers:
//   Sections: "Use buyer development" offered beside the old summary and tags, its own tick cleared on switching either way, the old text
//   kept, a preview of what they will read; the draft written from the plan and following it when the plan changes; Send refused until the
//   newest is read, and when the plan can't be read; the sent copy sealed; the seller's page showing nothing private; a home with no plan
//   as before.
//   The agreement: Schedule 8 on by itself on a new draft with an agreed plan, with what it says; off leaves no key at all, so the set-up is
//   what it always was; the newest copy only when asked; not agreed, already sent, or filled in: never on by itself; locked once signed;
//   shown wherever Schedule 7 is (the agreement page, the vendor's screens, the lawyer's view) and nothing private in any of them.
// 390 px, light and dark, no sideways scroll. Pictures: /tmp/shots-buyers.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), rd = (...a) => fs.readFileSync(path.join(...a), 'utf8');
const BUYD = require(path.join(__dirname, '..', 'src', 'buyers-core.js'));
const bundle = rd(__dirname, '..', 'portal.js'), shell = rd(ROOT, 'portal', 'index.html'), html = rd(__dirname, '..', 'index.html'), cat = rd(ROOT, 'catalogue.js'), mock = rd(__dirname, 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/', SHOTS = '/tmp/shots-buyers'; fs.mkdirSync(SHOTS, { recursive: true });
const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); }, J = JSON.stringify;
const id = (a, n) => `${a.repeat(8)}-${a.repeat(4)}-4${a.repeat(3)}-8${a.repeat(3)}-0000000086${String(n).padStart(2, '0')}`;
const P1 = id('2', 1), AV = id('1', 1), OWN = id('4', 1), AG = id('3', 1), TIM = 'agent-test@example.com', OWNER = 'rb-maker@example.com', ADDR = 'RB 8 Maker Street, Rbvale';
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3).toISOString(), X = 'TIM-ONLY-';
const buyer = (n, kind, name, who, uses, chosen, o) => Object.assign({ id: id('7', n), property_id: P1, kind, name, who, why: X + 'why', uses, chosen, position: n, premium: null, premium_why: '', note: X + 'note', removed_at: null }, o);
const PLAN = o => Object.assign({ property_id: P1, summary: 'A home for people who make things.', headline: 'To have space for big jobs', ad_line: X + 'adline', vision: 'To find the person who will use that garage every day.', agreed_at: at(-60), agreed_by: TIM, shots: [X + 'shot'], tips: [X + 'tip'], targets: [X + 'target'], spaces: [], private_note: X + 'private', version: 3 }, o);
const AGR = (i, o) => Object.assign({ id: i, ref: 'RB-' + i.slice(-2), address: ADDR, property_id: P1, status: 'draft', agreement_version: 'v3.15-26102026', config: { appr: 'done', ask: '520000', aml: 'Manual' }, answers: { capacity: 'Owners', gst: 'no', titleOk: true }, legal: {}, created_at: at(-600), updated_at: at(-600) }, o);
const SEED = o => { const t = at(-30 * 1440); return Object.assign({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
  property_people: [{ id: OWN, property_id: P1, position: 1, legal_name: 'Robin Rbmaker', pref_name: 'Robin', email: OWNER, phone: '', user_id: 'v-1', source: 'agent', role: 'owner', created_at: t }],
  first_visits: [], first_visit_people: [], qa_answers: [], agreements: [AGR(AG)], agreement_people: [{ id: id('8', 1), agreement_id: AG, position: 1, legal_name: 'Robin Rbmaker', pref_name: 'Robin', email: OWNER, phone: '021 000 1111', user_id: 'v-1', signed_at: null }],
  agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], property_events: [], signatures: [], lawyer_links: [], aml_files: [], agreement_variations: [], email_log: [],
  buyer_plans: [PLAN()], buyer_profiles: [buyer(0, 'mirror', '', 'A joiner who never had enough bench space.', [{ space: 'Garage', use: 'A bench along the back wall.' }], true, { premium: 1, premium_why: X + 'premium' }), buyer(1, 'ai', 'The weekend gardener', 'Beds in the sun.', [], true), buyer(2, 'tim', X + 'unchosen', X + 'unchosen', [], false)],
  appraisal_views: [{ id: AV, property_id: P1, title: 'RB maker', address: ADDR, prepared_for: 'Robin', prepared_on: at(0).slice(0, 10), status: 'draft', created_by: TIM, created_at: t, updated_at: t, kind: 'standard', private_notes: '', sections: [{ type: 'para', text: 'RB thanks.' }], fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] },
    setup: { v: 1, suburb: 'Rbvale', note: 'Thanks for having me.', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: false }, buyers: { text: 'OLD-TEXT people who garden.', tags: ['OLD-TAG'], ticked: true } } }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }, o); };

let B = null;
(async () => {
  const { lawyerConfig } = await import(path.join(ROOT, 'fn', 'lawyer_config.ts'));   // what lawyer-view really gives a lawyer
  B = await chromium.launch(); let LAW = null;
  const mk = async scheme => {
    const ctx = await B.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000); await require('./both-pages.js')(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock })); await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route('**/functions/v1/lawyer-view**', r => r.fulfill({ contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: J(LAW) }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell })); await ctx.route(PK + '/portal**', r => r.fulfill({ contentType: 'text/html', body: shell })); await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    // a page with nothing on it, to put the data in: the app still opening there could save its old data over the new
    await ctx.route(OB + '?blank=1', r => r.fulfill({ contentType: 'text/html', body: '<!DOCTYPE html><title>.</title>' }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle })); await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' })); await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page (' + scheme + '): ' + e.message)); p.on('dialog', d => d.accept()); await p.clock.setFixedTime(new Date(T0));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|Not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return p; };
  let p = await mk('light');
  const wait = ms => p.waitForTimeout(ms || 500), db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const put = fn => p.evaluate(src => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', src))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const as = async (email, seed) => { await p.goto(OB + '?blank=1'); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'v-1', email: em } })); }, [seed || null, email, TIM]); };
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => ''), on = s => p.$eval(s, e => e.checked).catch(() => null);
  const go = async (u, w) => { await p.goto(u); await wait(w || 1600); };
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const tap = async s => { await p.$eval(s, e => e.click()); await wait(350); };
  const pic = async (sel, n) => { const e = await p.$(sel); if (e) { await e.scrollIntoViewIfNeeded(); await wait(150); await e.screenshot({ path: path.join(SHOTS, n + '.png') }); } else errs.push('nothing to picture: ' + n); };
  const ap = async () => (await db()).appraisal_views.find(v => v.id === AV), clean = (t, w) => expect(!t.includes(X), 'nothing private ' + w + ': ' + (t.match(/TIM-ONLY-\w+/g) || []).slice(0, 5));
  const edit = o => PB + `properties/${P1}/agreement/${o || AG}/edit/2`, cfg = async i => (await db()).agreements.find(a => a.id === (i || AG)).config;

  // ── 1. Sections ──
  await as(TIM, SEED()); await go(PB + `appraisals/${AV}/sections`);
  expect(await on('#absBuyPlan') === false && await on('#absBuyTick') === true && (await p.inputValue('#absBuyText')).startsWith('OLD-TEXT'), 'the old summary and tags are as they were, with the plan offered beside them');
  await tap('#absBuyPlan');
  expect(await on('#absBuyTick') === false && !(await p.$('#absBuyText')), 'used: its own tick starts clear, the old boxes step aside');
  const pv = await txt('#absBuyPv'); expect(['Someone like you', 'The weekend gardener', 'A bench along the back wall.', 'A home for people who make things.', 'Our shared vision'].every(t => pv.includes(t)), 'what they will read is shown: ' + pv.slice(0, 300)); clean(await p.$eval('#absBuyers', e => e.innerHTML), 'in the preview');
  expect(await p.evaluate(() => document.activeElement && document.activeElement.id === 'absBuyPlan'), 'the focus stays on the tick'); expect(!(await side()), 'Sections: no sideways scroll'); await pic('#absBuyers', 'sections_light');
  await tap('#absBuyTick'); await p.click('#absSave'); await wait(1200);
  let a = await ap(), sec = a.sections.find(s => s.type === 'buyers');
  expect(sec && sec.people.length === 2 && sec.vision && a.setup.buyers.text.startsWith('OLD-TEXT') && a.setup.buyers.plan === true, 'saved: the section is written from the plan, and the old text is kept: ' + J(sec)); clean(J(a), 'in the appraisal\'s record');
  await go(PB + `appraisals/${AV}/sections`); expect(await on('#absBuyPlan') && await on('#absBuyTick'), 'both ticks stay'); await tap('#absBuyPlan');
  expect(await on('#absBuyTick') === false && (await p.inputValue('#absBuyText')).startsWith('OLD-TEXT') && (await p.inputValue('#absBuyTags')) === 'OLD-TAG', 'back to the old way: his words are there, and the tick is clear again');

  // ── 2. the draft follows the plan; Send asks him to read it again; the sent copy never moves ──
  await put(`d.buyer_plans[0].summary = 'Changed once.'; d.buyer_plans[0].version++;`); await go(PB + `appraisals/${AV}`);
  expect((await ap()).setup.buyers.copy.summary === 'Changed once.' && /Changed once\./.test(await txt('#apvDoc')) && /The weekend gardener/.test(await txt('#apvDoc')), 'opened: the draft shows the newest'); clean(await p.$eval('#apvDoc', e => e.innerHTML), 'on the page they see'); expect(!(await side()), 'the appraisal: no sideways scroll'); await pic('.apv-bdev', 'appraisal_light');
  expect(!(await txt('#apvDoc')).includes('OLD-T'), 'the old wording isn\'t shown beside it');
  await tap('#apvTools [data-bdopen]'); await p.waitForSelector('#bdOver #bdState'); await p.keyboard.press('Escape'); await wait(700); expect(!(await p.$('#bdOver')) && await p.$('#apvDoc'), 'the overlay opens over the appraisal and Escape goes back to it');
  await go(PB + `appraisals/${AV}/send`); await tap('#apRead'); const sv = await p.evaluate(async ([pid, sid]) => { const c = window.supabase.createClient('x', 'y'), g = await c.rpc('agent_buyers_get', { p_property: pid }), r = await c.rpc('agent_buyers_save', { p_property: pid, p_version: g.data.version, p_save: sid, p_plan: { summary: 'Changed twice.' }, p_buyers: [] }); return r.error ? r.error.message : r.data.ok; }, [P1, id('9', 1)]); expect(sv === true, 'the plan changes on another device: ' + sv); await tap('#apSendBtn'); await wait(700);
  expect(/has changed, so the appraisal now shows the newest\. Read it again/.test(await txt('main, #main')) && await on('#apRead') === false && !((await db()).appraisal_snapshots || []).length, 'changed since he read it: not sent, and asked to read again');
  await tap('#apRead'); await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_buyers_get')); await tap('#apSendBtn'); await wait(700);
  expect(/Not sent\. The appraisal uses buyer development, and there was no signal to read it/.test(await txt('main, #main')) && !((await db()).appraisal_snapshots || []).length, 'the plan can\'t be read: not sent, and it says why');
  await p.evaluate(() => localStorage.removeItem('mockFailRpc')); await tap('#apSendBtn'); await wait(1500);
  const snap = ((await db()).appraisal_snapshots || [])[0]; expect(snap && J(snap.content).includes('Changed twice.') && J(snap.content).includes('A bench along the back wall.'), 'sent: the copy holds what he read'); clean(J(snap || {}), 'in the sent copy');
  const sealed = J(snap); await put(`d.buyer_plans[0].summary = 'Changed after.'; d.buyer_plans[0].version++; d.buyer_profiles[1].name = 'Someone new';`); await go(PB + `appraisals/${AV}`); await go(PB + `appraisals/${AV}/sections`);
  expect(J((await db()).appraisal_snapshots[0]) === sealed && (await ap()).setup.buyers.copy.summary === 'Changed twice.', 'a sent appraisal never changes, whatever happens to the plan'); expect(!(await p.$('#absBuyOpen')) && await p.$eval('#absBuyPlan', e => e.disabled), 'and its Sections are only to read');
  await as(OWNER); await go(OB + '?appraisal=' + AV, 2000); const seen = await p.$eval('body', e => e.innerHTML.replace(/<script[\s\S]*?<\/script>/g, '')); expect(seen.includes('Changed twice.') && seen.includes('The weekend gardener') && !seen.includes('Someone new'), 'the seller reads the copy that was sent'); clean(seen, 'on the seller\'s page'); expect(!(await side()), 'the seller\'s page: no sideways scroll');

  // ── 3. a home with nothing worked out: Sections as before, one way in ──
  await as(TIM, SEED({ buyer_plans: [], buyer_profiles: [] })); await go(PB + `appraisals/${AV}/sections`); expect(!(await p.$('#absBuyPlan')) && await on('#absBuyTick') && /Work it out in buyer development/.test(await txt('#absBuyOpen')), 'no plan: the old boxes and a way in');
  const s0 = J((await ap()).setup.buyers); await p.click('#absSave'); await wait(1200); a = await ap(); expect(J(a.setup.buyers) === s0 && J(a.sections.find(s => s.type === 'buyers')).includes('OLD-TAG') && !('people' in a.sections.find(s => s.type === 'buyers')), 'and it saves exactly as before');
  // closed, then straight on to another appraisal's Sections before the plan has been read again: the first is never drawn over the second
  const AV2 = id('a', 77); await put(`const x = JSON.parse(JSON.stringify(d.appraisal_views[0])); x.id = '${AV2}'; x.private_notes = 'SECOND notes'; d.appraisal_views[0].private_notes = 'FIRST notes'; d.appraisal_views.push(x);`);
  await p.addInitScript(() => { let real; Object.defineProperty(window, 'supabase', { configurable: true, get: () => real, set: v => { const make = v.createClient; v.createClient = (...x) => { const c = make(...x), rpc = c.rpc.bind(c); c.rpc = (n, ...y) => { const d = n === 'agent_buyers_get' && (window.__slow || []).shift(); if (!d) return rpc(n, ...y); return new Promise(r => setTimeout(r, d)).then(() => { window.__slowDone = 1; return rpc(n, ...y); }); };
    const from = c.storage.from.bind(c.storage); c.storage.from = b => { const o = from(b), up = o.upload; o.upload = async (...x) => { if (!window.__upFail) return up.apply(o, x); await new Promise(r => setTimeout(r, window.__upFail)); return { data: null, error: { message: 'Failed to fetch' } }; }; return o; }; return c; }; real = v; } }); });
  await go(PB + `appraisals/${AV}/sections`); await tap('#absBuyOpen'); await p.waitForSelector('#bdOver #bdState'); await p.evaluate(() => { window.__slow = [3000]; }); await p.keyboard.press('Escape'); await wait(700);
  await p.evaluate(u => { history.pushState({}, '', u); window.dispatchEvent(new PopStateEvent('popstate', { state: {} })); }, PB + `appraisals/${AV2}/sections`); await wait(1200);
  const n1 = await p.inputValue('#absPrivate'), early = await p.evaluate(() => !window.__slowDone); await wait(2500); const n2 = await p.inputValue('#absPrivate');
  expect(early && n1 === 'SECOND notes' && await p.evaluate(() => !!window.__slowDone) && n2 === 'SECOND notes', 'closing it late never draws the first appraisal over the second: ' + [early, n1, n2].join('|'));
  // Sections still loading when he opens another's, itself still loading: the first is never drawn at the second's address
  const nav = u => p.evaluate(x => { history.pushState({}, '', x); window.dispatchEvent(new PopStateEvent('popstate', { state: {} })); }, PB + u);
  await p.evaluate(() => { window.__slow = [1300, 2200]; }); await nav(`appraisals/${AV}/sections`); await wait(400); await nav(`appraisals/${AV2}/sections`); await wait(3600);
  expect(p.url().includes(AV2) && await p.inputValue('#absPrivate') === 'SECOND notes', 'a slow first page never draws at the second\'s address: ' + await p.inputValue('#absPrivate').catch(() => 'no page'));
  // closing it while the plan is read again: what he is typing carries on in its own box
  await put(`d.appraisal_views[0].setup.header = 'own';`); await go(PB + `appraisals/${AV}/sections`); const over = async () => { await tap('#absBuyOpen'); await p.waitForSelector('#bdOver #bdState'); }, note = i => p.evaluate(x => { const n = document.getElementById('bn-' + x); return n && !n.hidden ? n.textContent : ''; }, i);
  await over(); await p.evaluate(() => { window.__slow = [1300]; }); await p.keyboard.press('Escape'); await p.waitForSelector('#bdOver', { state: 'detached' }); await p.fill('#absPrivate', ''); await p.type('#absPrivate', 'one two three four five six', { delay: 90 }); await wait(300);
  const typed = await p.evaluate(() => [document.querySelector('#absPrivate').value, document.activeElement.id, !!document.querySelector('#bdOver')].join('|')); expect(typed === 'one two three four five six|absPrivate|false', 'closing it never takes the cursor from him: ' + typed);
  // what went wrong underneath while it was open is still said when he is back: a photo, and a save
  await p.evaluate(() => { window.__upFail = 1500; localStorage.setItem('mockFailRpc', 'agent_appraisal_save'); }); await p.click('#absSave'); await wait(700); const s1 = await note('absSave');
  const jpg = Buffer.from(await p.evaluate(() => { const c = document.createElement('canvas'); c.width = 1600; c.height = 900; c.getContext('2d').fillRect(0, 0, 1600, 900); return c.toDataURL('image/jpeg').split(',')[1]; }), 'base64');
  await p.setInputFiles('#absHeaderFile', [{ name: 'x.jpg', mimeType: 'image/jpeg', buffer: jpg }]); await wait(300); const u0 = await note('absHeaderFile'); await over(); await wait(2200); await p.keyboard.press('Escape'); await wait(900);
  const u1 = await note('absHeaderFile'), s2 = await note('absSave'); expect(/Uploading|Getting/.test(u0) && /^Not uploaded/.test(u1), 'a photo that failed under it still says so: ' + u0 + '|' + u1); expect(/^Not saved/.test(s1) && s2 === s1, 'and so does a save: ' + s1 + '|' + s2);
  await p.evaluate(() => { window.__upFail = 0; localStorage.removeItem('mockFailRpc'); });
  // a second tap on the way out goes back no further
  await over(); await p.evaluate(() => { for (let i = 0; i < 2; i++) document.querySelector('#bdOver').dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true })); }); await wait(900);
  expect(p.url().endsWith(`${AV}/sections`) && await p.$('#absPage') && !(await p.$('#bdOver')), 'closed twice: still on Sections: ' + p.url());
  await go(edit()); expect((await txt('#mdevBox')) === '', 'no plan: nothing about Schedule 8 on the agreement');
  // the appraisal's own page: the plan changed, and he is on another appraisal before the first is drawn again
  await put(`const [a, b] = d.appraisal_views; a.setup.buyers = { text: '', tags: [], ticked: true, plan: true }; a.sections = [{ type: 'para', text: 'FIRST page' }]; b.sections = [{ type: 'para', text: 'SECOND page' }];`); await go(PB + `appraisals/${AV}`);
  await tap('#apvTools [data-bdopen]'); await p.waitForSelector('#bdOver #bdState'); const chg = await p.evaluate(async ([pid, sid]) => { const c = window.supabase.createClient('x', 'y'), g = await c.rpc('agent_buyers_get', { p_property: pid }), r = await c.rpc('agent_buyers_save', { p_property: pid, p_version: g.data.version, p_save: sid, p_plan: { summary: 'Changed elsewhere.' }, p_buyers: [] }); return r.error ? r.error.message : r.data.ok; }, [P1, id('9', 7)]);
  await p.evaluate(() => { window.__slow = [2500]; }); await p.keyboard.press('Escape'); await wait(500); await nav(`appraisals/${AV2}`); await wait(1300); const d1 = await txt('#apvDoc'); await wait(2300); const d2 = await txt('#apvDoc');
  expect(chg === true && d1.length > 20 && d1 === d2 && ((await ap()).setup.buyers.copy || {}).summary === 'Changed elsewhere.', 'the first appraisal is never drawn on the second\'s page: ' + [chg, d1.slice(0, 80), d2.slice(0, 80), J((await ap()).setup.buyers)].join('|'));

  // ── 4. the agreement's set-up ──
  const fill = async () => { if (!(await p.locator('#t_flat').count())) { await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'pct'); await p.fill('#t_thr', '250000'); } await p.fill('#t_flat', '12000'); await p.$eval('#t_pct', e => { e.value = '2.95'; e.dispatchEvent(new Event('input', { bubbles: true })); }); };
  const same = c => J(Object.keys(c).sort().map(k => [k, c[k]]));   // the database keeps no order of its own
  const saveClose = async () => { await p.click('#tSaveClose'); await wait(1400); };
  await as(TIM, SEED({ buyer_plans: [], buyer_profiles: [] })); await go(edit()); await fill(); await saveClose(); const before = J(await cfg());   // the same set-up, saved for a home with no plan
  await as(TIM, SEED()); await go(edit());
  expect(await on('#mdevOn') === true && /The weekend gardener/.test(await txt('#mdevPv')) && (await txt('#mdevPv')).includes(BUYD.GUIDE), 'a new draft with an agreed plan: on, and what it says is there to read'); clean(await p.$eval('#mdevBox', e => e.innerHTML), 'in the agreement\'s set-up screen'); expect(!(await side()), 'the set-up: no sideways scroll'); await pic('#mdevCard', 'agreement_light');
  await tap('#mdevOn'); expect(await on('#mdevOn') === false && /left out/.test(await txt('#mdevSays')), 'left out'); await fill(); await saveClose();
  expect(!('mdev' in await cfg()) && same(await cfg()) === same(JSON.parse(before)), 'left out: no key at all, the set-up is letter for letter what it was before Schedule 8 existed: ' + J(await cfg()).slice(0, 300));
  await go(edit()); expect(await on('#mdevOn') === false, 'the discussion is filled in: it never goes on by itself'); await tap('#mdevOn'); await saveClose();
  const m = (await cfg()).mdev; expect(BUYD.same(m, { buyers: [{ name: 'Someone like you', who: 'A joiner who never had enough bench space.', uses: [{ space: 'Garage', use: 'A bench along the back wall.' }] }, { name: 'The weekend gardener', who: 'Beds in the sun.', uses: [] }], summary: 'A home for people who make things.', vision: 'To find the person who will use that garage every day.', agreed_at: at(-60) }), 'ticked: the copy, and nothing else, is in the set-up: ' + J(m));
  { const c = await cfg(); delete c.mdev; expect(same(c) === same(JSON.parse(before)), 'and the rest of the set-up is untouched'); }
  // the same with a percentage, which is how a new one starts: taken off, it stays off
  await as(TIM, SEED()); await go(edit()); expect(await on('#mdevOn') === true, 'a percentage: on at first'); await p.fill('#t_pct', '3'); await tap('#mdevOn'); await saveClose(); expect(!('mdev' in await cfg()) && (await cfg()).pct === '3', 'a percentage, and left out'); await go(edit()); expect(await on('#mdevOn') === false, 'opened again: still left out'); await saveClose(); expect(!('mdev' in await cfg()), 'and not on the agreement'); await go(edit()); await tap('#mdevOn'); await saveClose();
  // the plan moves on: the copy stays until he asks
  await put(`d.buyer_plans[0].summary = 'Newer.'; d.buyer_plans[0].version++;`); await go(edit()); expect(/has changed since this copy was made/.test(await txt('#mdevMoved')) && !/Newer\./.test(await txt('#mdevPv')), 'the plan has changed: said, and the copy stays'); await tap('#mdevNew'); expect(/Newer\./.test(await txt('#mdevPv')), 'the newest, when asked');
  await tap('#mdevOn'); await tap('#mdevOn'); expect(/Newer\./.test(await txt('#mdevPv')) && await on('#mdevOn'), 'unticked by mistake and ticked again'); await saveClose(); expect((await cfg()).mdev.summary === 'Newer.', 'saved');
  await put(`d.buyer_plans[0].agreed_at = null;`); await go(edit()); expect(/isn't agreed now\. This is the copy you agreed on/.test(await txt('#mdevMoved')) && !(await p.$('#mdevNew')) && await on('#mdevOn'), 'no longer agreed there: the agreed copy stays, and says so');
  // never by itself: not agreed, or already sent
  await as(TIM, SEED({ buyer_plans: [PLAN({ agreed_at: null })] })); await go(edit()); expect(!(await p.$('#mdevOn')) && /isn't agreed yet/.test(await txt('#mdevCard')), 'not agreed yet: it can\'t go in, and says why');
  await as(TIM, SEED({ agreements: [AGR(AG, { status: 'sent', sent_at: at(-30), config: { appr: 'done', ask: '520000', aml: 'Manual', flat: '12000', thr: '250000', pct: '2.95' } })] })); await go(edit()); expect(await on('#mdevOn') === false, 'already sent: offered, never on by itself');

  // ── 5. everywhere Schedule 7 is shown, locked once anyone signs ──
  const MDEV = Object.assign(BUYD.schedule8({ plan: PLAN(), words: [], buyers: SEED().buyer_profiles }), { vision: 'The line as signed.' }), FULLC = { appr: 'done', ask: '520000', aml: 'Manual', flat: '12000', thr: '250000', pct: '2.95', mktMode: 'later', approach: 'invited', mdev: MDEV };
  for (const [st, o] of [['sent', { status: 'sent', sent_at: at(-30) }], ['signed', { status: 'signed', sent_at: at(-30), signed_at: at(-10) }]]) {
    const S = SEED({ agreements: [AGR(AG, Object.assign({ config: FULLC }, o))] }); Object.assign(S.agreements[0].answers, { _step: 5, work: 'no', wt: 'no', meth: 'no', def: 'no' }); if (st === 'signed') S.agreement_people[0].signed_at = at(-10);
    await as(TIM, S); await go(PB + `properties/${P1}/agreement/${AG}`); let t = await p.$eval('#main', e => e.textContent).catch(() => ''); expect(t.includes('Marketing development') && t.includes('The line as signed.') && t.includes(BUYD.GUIDE), st + ': on the agreement\'s page: ' + p.url());
    if (st === 'signed') { await go(edit()); expect(!(await p.$('#mdevOn')) && /The line as signed\./.test(await txt('#mdevBox')) && !(await p.$('#mdevOpen')), 'signed: it is read only'); const was = J(await cfg()); await wait(300); expect(J(await cfg()) === was, 'and nothing touches it');
      const bad = await p.evaluate(async i => { const c = window.supabase.createClient('x', 'y'), r0 = (await c.from('agreements').select('*').eq('id', i).single()).data, cf = Object.assign({}, r0.config); delete cf.mdev; const r = await c.from('agreements').update({ config: cf }).eq('id', i); return r.error ? r.error.message : ''; }, AG); expect(!!bad && 'mdev' in await cfg(), 'the database\'s own guard refuses to take it out of a signed agreement: ' + bad); }
    else { await as(OWNER); await go(OB, 2200); t = await p.$eval('#main', e => e.textContent).catch(() => ''); for (let i = 0; i < 6 && !t.includes('Marketing development'); i++) { const n = await p.$('#next, #btnNext, .actions .primary'); if (!n) break; await n.click(); await wait(500); t = await p.$eval('#main', e => e.textContent); }
      expect(t.includes('Marketing development') && t.includes('The line as signed.') && t.includes(BUYD.GUIDE), 'the seller sees it before signing: ' + t.replace(/\s+/g, ' ').slice(0, 200)); clean(t, 'on the seller\'s screens'); expect(!(await side()), 'the seller\'s screen: no sideways scroll'); await pic('.s8', 'vendor_light'); }
    LAW = { agreement: Object.assign({}, S.agreements[0], { config: lawyerConfig(S.agreements[0].config) }), people: S.agreement_people.slice(0, 1), lawyer: { name: 'Pat Synthlaw' }, signatures: [], variations: [], documents: [] }; await go(OB + '?lawyer=' + 'a'.repeat(48)); t = await txt('#main'); expect(t.includes('Marketing Development (Schedule 8)') && t.includes('The line as signed.'), st + ': the lawyer\'s view: ' + t.slice(0, 200)); expect(!(await side()), 'the lawyer\'s view: no sideways scroll');
  }
  // ── 6. dark ──
  p = await mk('dark'); await as(TIM, SEED()); await go(PB + `appraisals/${AV}/sections`); await tap('#absBuyPlan'); await pic('#absBuyers', 'sections_dark'); expect(!(await side()), 'dark: Sections'); await go(edit()); await pic('#mdevCard', 'agreement_dark'); expect(!(await side()), 'dark: the agreement');
  await B.close(); console.log(J({ out, errs }, null, 1));
})().catch(async e => { errs.push('stopped: ' + String(e.stack || e).slice(0, 900)); console.log(J({ out, errs }, null, 1)); if (B) await B.close(); process.exit(0); });
