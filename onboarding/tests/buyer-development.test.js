// Buyer development (onboarding/BUYER-DEVELOPMENT-PLAN.md): Tim's page and the overlay over the appraisal, against the mock database (its
// agent_buyers_* functions mirror the migration; the AI's two drafts are fakes). Invented home and people only. Covers:
//   the ways in (the property file's fold, the first visit's Ideal buyers and "Now or come back?" steps, the appraisal); the eight steps
//   in order, folded, each with its answer; the story word for word with the line under it; the seller's words and the first visit's
//   answers beside them; the mirror card first; the AI's buyers arriving unticked with the first two suggested; edit, remove and put
//   back, order by arrow and by drag, choose; at most five; a space added; uses for each buyer; the premium order; the summary drafted and
//   used; words that say who a home suits or promise a result flagged; the shared vision agreed, and a changed line clearing the tick;
//   the campaign lists; everything kept with no signal and after a reload, a lost reply counted once, a stale save refused and asked
//   about, the seller's words clashing; the AI switched off, failing and with nothing to say; "Show it to the seller" hides what is
//   private; the overlay over the appraisal opens, closes with Done, Escape and Back to the same place, and keeps the focus; 390 px with no
//   sideways scroll, light and dark; every field and button has a name.
// Pictures: /tmp/shots-buyers.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const BUYD = require(path.join(__dirname, '..', 'src', 'buyers-core.js'));
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-buyers'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const id = (a, n) => `${a.repeat(8)}-${a.repeat(4)}-4${a.repeat(3)}-8${a.repeat(3)}-0000000085${String(n).padStart(2, '0')}`;
const P1 = id('2', 1), AV = id('1', 1), FV = id('5', 1), OWN = id('4', 1);
const TIM = 'agent-test@example.com', ADDR = 'RB 8 Maker Street, Rbvale';
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3).toISOString();
const SEED = () => { const t = at(-30 * 1440), a = at(-10 * 1440);
  const room = (n, label) => ({ id: id('6', n), property_id: P1, base: 'other', label, position: n, tim_class: '', archived_at: null });
  return { properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: OWN, property_id: P1, position: 1, legal_name: 'Robin Rbmaker', pref_name: 'Robin', email: 'rb-maker@example.com', phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
    first_visits: [{ id: FV, property_id: P1, started_at: a, updated_at: a, address: ADDR, agent: TIM }], first_visit_people: [],
    qa_answers: [{ id: 1, question_key: 'story_bought', property_id: P1, value: 'We wanted room for the boat.', by_vendor: false, source: 'first_visit', source_ref: FV, answered_at: a },
      { id: 2, question_key: 'ideal_for', property_id: P1, value: 'Someone handy', by_vendor: false, source: 'first_visit', source_ref: FV, answered_at: a }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [room(1, 'Garage'), room(2, 'Kitchen'), room(3, 'Garden')], property_fact_values: [], property_profile: [], property_events: [],
    appraisal_views: [{ id: AV, property_id: P1, title: 'RB maker', address: ADDR, prepared_for: 'Robin', prepared_on: a.slice(0, 10), status: 'draft', created_by: TIM, created_at: a, updated_at: a,
      setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] }, sections: [{ type: 'para', text: 'RB thanks.' }] }],
    appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };

let B = null;
(async () => {
  const b = B = await chromium.launch();
  const mk = async (scheme, wide) => {
    const ctx = await b.newContext(wide ? { viewport: { width: 1280, height: 900 }, colorScheme: scheme } : { viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page (' + scheme + '): ' + e.message)); p.on('dialog', d => d.accept());
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|Not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p };
  };
  let { ctx, p } = await mk('light');
  const wait = ms => p.waitForTimeout(ms || 500);
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const put = fn => p.evaluate(src => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', src))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const ls = (k, v) => p.evaluate(([a, c]) => c == null ? localStorage.removeItem(a) : localStorage.setItem(a, c), [k, v]);
  const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); }, [seed || null, email, TIM]);
  const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const val = s => p.$eval(s, e => e.type === 'checkbox' ? e.checked : e.value).catch(() => null);
  const side = () => p.evaluate(() => { const o = document.querySelector('#bdOver'); return Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth || (o && o.scrollWidth > o.clientWidth); });
  const open = async k => { await p.evaluate(x => { const f = document.querySelector('#bd-' + x); if (!f.open) f.querySelector('summary').click(); }, k); await wait(120); };
  const shot = async (sel, n) => { const el = await p.$(sel); if (!el) return errs.push('no ' + sel + ' to picture for ' + n); await el.evaluate(e => e.scrollIntoView({ block: 'start' })); await wait(200); await p.screenshot({ path: path.join(SHOTS, n + '.png') }); };
  const full = n => p.screenshot({ path: path.join(SHOTS, n + '.png'), fullPage: true });
  const saved = async () => { for (let i = 0; i < 40; i++) { if (/^Saved$/.test(await txt('#bdState'))) return true; await wait(150); } return false; };
  const plan = async () => { const d = await db(); return (d.buyer_plans || []).find(x => x.property_id === P1); };
  const buyers = async () => ((await db()).buyer_profiles || []).filter(x => x.property_id === P1 && !x.removed_at).sort((x, y) => x.position - y.position);
  const names = () => p.$$eval('#bdCards .ct', l => l.map(x => x.textContent.trim()));
  const page = async () => { await p.goto(PB + 'properties/' + P1 + '/buyers'); await p.waitForSelector('#bdState, #bdMissing'); await wait(300); };
  // every field and button on show has a name a screen reader can say
  const unnamed = scope => p.$$eval(scope + ' :is(input, textarea, select, button, a[href])', l => l.filter(e => e.getClientRects().length && !(e.getAttribute('aria-label') || (e.labels && [...e.labels].some(x => x.textContent.trim())) || ((e.tagName === 'BUTTON' || e.tagName === 'A') && e.textContent.trim()) || e.getAttribute('title'))).map(e => e.outerHTML.slice(0, 120)));

  // ── 1. the ways in: the property file's fold, and the first visit's two steps ──
  await p.clock.setFixedTime(new Date(T0)); await p.goto(PB); await as(TIM, SEED()); await p.goto(PB + 'properties/' + P1); await wait(1500);
  expect(/Buyer development/.test(await txt('#pf-buy > summary')) && /Not started/.test(await txt('#pf-buy > summary')), 'the property file has the fold, not started: ' + await txt('#pf-buy > summary'));
  expect(!(await side()), 'the property file: no sideways scroll');
  for (const step of ['buyers', 'finish']) {
    await p.goto(PB + `properties/${P1}/first-visit/${FV}/${step}`); await wait(1600);
    expect(await p.$('.bd-way a[data-plink="properties/' + P1 + '/buyers"]'), `the first visit's ${step} step leads to buyer development`);
  }
  await p.click('.bd-way a[data-plink]'); await p.waitForSelector('#bdState'); await wait(300);
  expect(p.url() === PB + 'properties/' + P1 + '/buyers', 'it opens at its own address: ' + p.url());

  // ── 2. the eight steps, folded, with their answers; the story word for word ──
  const steps = await p.$$eval('.bd-step', l => l.map(x => x.querySelector('.pfold-t').textContent.trim()));
  expect(JSON.stringify(steps) === JSON.stringify(['Why we do this', "The home's story", 'The Who', 'The Do', 'Who would pay a premium', 'The summary', 'One shared vision', 'For the campaign']), 'the eight steps in order: ' + steps.join(' | '));
  expect((await p.$$eval('.bd-step > summary .pfold-f', l => l.every(x => x.textContent.trim()))), 'each fold shows its answer when closed');
  await open('why');
  expect((await txt('#bdStory')) === BUYD.STORY && (await txt('#bdStoryNote')) === BUYD.STORY_NOTE, 'the story and the line under it, word for word');
  expect((await txt('#bdPage .lede')) === ADDR, 'the home is named');
  expect(!(await side()), 'the page: no sideways scroll at 390 px'); await full('page_start');
  await open('story');
  expect(/Who did you have in mind for this home\?/.test(await txt('label[for="bdWords"]')) && /Who you were when you bought it and why it appealed, or who you pictured when you did it up\./.test(await txt('#bdHelp')), 'the question and its help line');
  expect(/We wanted room for the boat\./.test(await txt('#bd-story')) && /Someone handy/.test(await txt('.bd-ideal')) && (await p.$('#bd-story a[data-plink$="/first-visit/' + FV + '/buyers"]')), 'the first visit\'s story and quick notes are beside it, with a link to change them there');
  await p.fill('#bdWords', 'A joiner who never had enough bench space.'); await p.locator('#bdWords').blur();
  expect(await saved(), 'it saves by itself: ' + await txt('#bdState'));
  let d = await db(), qa = (d.qa_answers || []).filter(x => x.question_key === 'wd_in_mind');
  expect(qa.length === 1 && qa[0].value === 'A joiner who never had enough bench space.' && qa[0].source === 'first_visit', 'their words are one answer in the question bank: ' + JSON.stringify(qa));

  // ── 3. the Who: the mirror first, the AI's buyers unticked with two suggested, kept, edited, ordered, taken off and put back ──
  await open('who');
  expect(/Someone like you/.test(await txt('[data-bdmirror]')) && /A joiner who never had enough bench space/.test(await txt('[data-bdmirror] .bd-who')), 'the first card is the person they had in mind, in their words');
  expect(!(await val('[data-bdmirror] input')), 'the mirror is his to tick');
  await p.click('#bdAiBuyers'); await p.waitForSelector('#bdSugBar'); await wait(200);
  expect(JSON.stringify(JSON.parse(await p.evaluate(() => localStorage.getItem('mockBuyersAi')))) === JSON.stringify({ mode: 'buyer_plan', part: 'buyers', property_id: P1 }), 'the AI is asked by property only');
  expect(await saved(), 'the drafts save'); let L = await buyers();
  expect(L.filter(x => x.kind === 'ai').length === 3 && L.every(x => !x.chosen), 'the drafts arrive, and none is chosen in the record: ' + L.map(x => x.name + ' ' + x.chosen).join(', '));
  expect((await p.$$eval('#bdCards [data-bdpick]', l => l.map(x => x.checked).join())) === 'true,true,false' && (await p.$$('#bdCards .pill.okp')).length === 2, 'the first two are ticked as a suggestion, and say so');
  expect((await p.$$('#bdCards .pill.of-draft')).length === 3 && !/Suggested/.test(await txt('[data-bdmirror]')), 'each draft is marked as the AI\'s');
  await full('who_suggested'); expect(!(await side()), 'the cards: no sideways scroll');
  await p.click('[data-bda="keep"]'); await saved(); L = await buyers();
  expect(L.filter(x => x.chosen).map(x => x.name).join() === 'The hands-on maker,The weekend gardener', 'kept: the two are chosen');
  await p.click('[data-bdmirror] .choice'); await saved(); L = await buyers();
  expect((L.find(x => x.kind === 'mirror') || {}).chosen === true, 'the mirror is chosen and has its row');
  await p.click('[data-bda="edit"][aria-label="Change: The weekend gardener"]'); await wait(150);
  expect((await p.evaluate(() => document.activeElement.id)) === 'bdN', 'Change opens the card with the focus in its name');
  await p.fill('#bdN', 'The kitchen gardener'); await p.fill('#bdW', 'Someone who wants beds in the sun.'); await p.fill('#bdP', 'Steep at the back'); await p.click('[data-bda="edit"][aria-expanded="true"]'); await saved(); L = await buyers();
  expect(L.some(x => x.name === 'The kitchen gardener' && x.who === 'Someone who wants beds in the sun.' && x.note === 'Steep at the back'), 'edited and saved');
  await p.click('[data-bda="edit"][aria-label="Change: The kitchen gardener"]'); await p.fill('#bdN', 'The retired gardener'); await wait(150); { const n = await txt(`[data-bdnote="buyer:${L.find(x => x.name === 'The kitchen gardener').id}"]`); expect(/"retired" describes people by age/.test(n), 'a card is checked too: ' + n); await full('card_flag'); }
  await p.fill('#bdN', ''); await wait(150); expect(/left off the appraisal/.test(await txt('#bdCards')), 'a chosen buyer with no name says where that leaves them'); await p.fill('#bdN', 'The kitchen gardener'); await p.click('[data-bda="edit"][aria-expanded="true"]'); await saved();
  await p.click('[data-bda="up"][aria-label="Move up: The city commuter"]'); await wait(150);
  expect((await names()).join() === 'The hands-on maker,The city commuter,The kitchen gardener', 'the arrow moves it: ' + (await names()).join());
  await saved(); expect((await buyers()).filter(x => x.kind !== 'mirror').map(x => x.name).join() === 'The hands-on maker,The city commuter,The kitchen gardener', 'and the order is saved');
  await p.click('[data-bda="rm"][aria-label="Take off: The city commuter"]'); await wait(150); expect((await names()).length === 2 && /The city commuter is off the list/.test(await txt('#bdGone')), 'taken off, with a way back');
  await p.click('[data-bda="undo"]'); await saved(); expect((await names()).join() === 'The hands-on maker,The city commuter,The kitchen gardener', 'put back where it was: ' + (await names()).join());
  for (const n of ['The second-hand dealer', 'The boat builder']) { await p.click('#bdAdd'); await p.fill('#bdN', n); await wait(60); }
  expect(await p.$eval('#bdAdd', e => e.disabled), 'five is the most, besides the mirror'); await saved(); expect((await buyers()).length === 6, 'six rows with the mirror');
  await p.click('[data-bda="rm"][aria-label="Take off: The boat builder"]'); await p.click('[data-bda="rm"][aria-label="Take off: The second-hand dealer"]'); await saved();
  expect(!(await unnamed('#bdPage')).length, 'every field and button has a name: ' + (await unnamed('#bdPage')).join(' '));

  // ── 4. the Do: the home's own rooms, a space he adds, uses for each chosen buyer ──
  await open('uses');
  expect((await p.$$('.bd-do')).length === 3 && (await p.$$('[data-bddo] summary')).length === 3, 'one part for each chosen buyer');
  await p.click('.bd-do:nth-of-type(2) > summary'); await wait(150);
  const maker = L.find(x => x.name === 'The hands-on maker').id, labels = await p.$$eval(`[data-bddo="${maker}"] [data-bduse]`, l => l.map(x => x.dataset.bduse));
  expect(labels.join() === 'Garage,Kitchen,Garden', 'the spaces are the home\'s own rooms: ' + labels.join());
  expect((await val(`[data-bddo="${maker}"] [data-bduse="Garage"]`)) === 'A bench along the back wall and room for a project.', 'the draft\'s own uses are there to read and change');
  await p.fill('#bdSpace', 'The loft'); await p.press('#bdSpace', 'Enter'); await wait(150);
  await p.fill(`[data-bddo="${maker}"] [data-bduse="The loft"]`, 'Timber storage.'); await saved();
  expect((await plan()).spaces.join() === 'The loft' && (await buyers()).find(x => x.id === maker).uses.some(u => u.space === 'The loft' && u.use === 'Timber storage.'), 'a space of his own, and its use, are saved');
  await ls('buyersResult_buyers', JSON.stringify({ buyers: [], fill: [{ id: maker, uses: [{ space: 'Garden', use: 'Room to sand outside.' }] }] }));
  await p.click('#bdAiUses'); await p.waitForSelector(`[data-bddo="${maker}"] .bd-sug`); expect((await val(`[data-bddo="${maker}"] [data-bduse="Garden"]`)) === '', 'a suggested use waits beside the space');
  await p.click(`[data-bddo="${maker}"] [data-bda="fill"]`); await saved(); expect((await val(`[data-bddo="${maker}"] [data-bduse="Garden"]`)) === 'Room to sand outside.', 'used on a tap');
  await ls('buyersResult_buyers', null); await shot('#bd-uses', 'uses');

  // ── 5. who would pay a premium: its own order, never the cards' ──
  await open('premium');
  const prem = () => p.$$eval('#bdPrem .bd-ph strong', l => l.map(x => x.textContent.trim()).join());
  expect((await prem()) === 'Someone like you,The hands-on maker,The kitchen gardener', 'the chosen buyers: ' + await prem());
  await p.click('[data-bda="pdown"][aria-label="Move down: Someone like you"]'); await saved();
  expect((await prem()) === 'The hands-on maker,Someone like you,The kitchen gardener', 'moved: ' + await prem());
  await p.fill('#bdPrem li:first-child input', 'The garage is rare here'); await saved(); L = await buyers();
  expect(L.find(x => x.id === maker).premium === 1 && L.find(x => x.id === maker).premium_why === 'The garage is rare here' && (await names()).join() === 'The hands-on maker,The city commuter,The kitchen gardener', 'saved, and the cards keep their own order');

  // ── 6. the summary: drafted, used, and the words advertising can't use named beside the field ──
  await open('sum'); await p.click('#bdAiSum'); await p.waitForSelector('[data-bdsug="summary"]');
  expect(!(await plan()).summary && (await val('#bdSum')) === '', 'the draft isn\'t used until he says');
  await p.click('[data-bda="usesum"][data-k="headline"]'); await saved(); expect((await plan()).headline === 'To make, mend and grow at home' && !(await plan()).summary, 'one part used');
  await p.click('[data-bda="useall"]'); await saved(); d = await plan();
  expect(d.summary === 'People who make things, and people who grow things.' && d.shots.length === 1 && d.targets.length === 1 && d.private_note === 'The bathroom is dated.', 'all of it used, lists and private note too');
  expect(!(await txt('[data-bdnote="headline"]')), 'nothing to flag in the drafted headline: ' + await txt('[data-bdnote="headline"]'));
  await p.fill('#bdHead', 'Perfect for young families'); await wait(150);
  const fl = await txt('[data-bdnote="headline"]'); expect(/"young" says who the home suits by age/.test(fl) && /family status/.test(fl) && /Human Rights Act/.test(fl) && /start with "To"/.test(fl), 'his own words are flagged too: ' + fl);
  await shot('#bdHead', 'headline_flag'); await p.fill('#bdHead', 'To make, mend and grow at home'); await wait(150); expect(!(await txt('[data-bdnote="headline"]')), 'the note goes when the words are right');
  await p.fill('#bdAd', 'It will sell for a record price.'); await wait(150); expect(/reads as a promise about the result/.test(await txt('[data-bdnote="ad_line"]')), 'a promise is flagged in the ad line'); await p.fill('#bdAd', 'To those who measure a home by its garage.');
  await p.fill('#bdSum', 'Call Tim on 021 000 0000 to talk.'); await wait(150); expect(await txt('[data-bdnote="summary"]'), 'a phone number in the summary is named, as the appraisal would refuse it'); await p.fill('#bdSum', 'People who make things, and people who grow things.');

  // ── 7. one shared vision: agreed, kept with its day, and cleared by another line ──
  await open('vision'); expect(await p.$eval('#bdAgree', e => e.disabled), 'nothing to agree on until the line is written');
  await p.fill('#bdVision', 'To find the person who will use that garage every day.'); await wait(100); await p.click('.choice:has(#bdAgree)'); await saved(); d = await plan();
  expect(d.agreed_at && /Agreed together on .*22 December 2026/.test(await txt('#bdAgreeSays')), 'agreed, with the day: ' + await txt('#bdAgreeSays'));
  expect(/Agreed /.test(await txt('[data-bdfact="vision"]')), 'the fold says so: ' + await txt('[data-bdfact="vision"]'));
  await p.fill('#bdVision', 'To find the person who will use that garage every weekend.'); await wait(150);
  expect((await val('#bdAgree')) === false && /The line changed, so the tick came off/.test(await txt('#bdAgreeSays')), 'another line clears the tick and says so: ' + await txt('#bdAgreeSays'));
  await saved(); expect(!(await plan()).agreed_at, 'and the record isn\'t agreed'); await p.click('.choice:has(#bdAgree)'); await saved(); expect((await plan()).agreed_at, 'agreed again');

  // ── 8. for the campaign ──
  await open('camp'); expect((await val('#bdLshots')) === 'The garage doors open, a project on the bench', 'the shot list, one on each line');
  await p.fill('#bdLtips', 'Clear the bench\nRetired couples love the light'); await wait(150); expect(/"Retired" says who/.test(await txt('[data-bdnote="tips"]')), 'the lists are checked line by line: ' + await txt('[data-bdnote="tips"]'));
  await p.fill('#bdLtips', Array.from({ length: 22 }, (_, i) => 'Tip ' + i).join('\n')); await wait(150); expect(/This holds 20 lines\. The last 2 aren't saved/.test(await txt('[data-bdnote="tips"]')), 'more than it holds is said, never dropped quietly: ' + await txt('[data-bdnote="tips"]'));
  await p.fill('#bdLtips', 'Clear the bench\n\nOpen the big doors\n'); await saved(); expect(JSON.stringify((await plan()).tips) === JSON.stringify(['Clear the bench', 'Open the big doors']), 'blank lines are left out');
  await full('page_all'); expect(!(await side()), 'the whole page open: no sideways scroll');

  // ── 9. Show it to the seller: what is private goes ──
  const priv = async () => p.evaluate(() => document.querySelector('#bdPage').innerText + [...document.querySelectorAll('#bdPage :is(input, textarea)')].map(e => e.value).join(' '));
  expect(/Steep at the back/.test(await priv()) && /The bathroom is dated/.test(await priv()), 'his private notes are on his own view');
  await p.click('#bdPresent'); await wait(200); let seen = await priv();
  expect(!/Steep at the back|The bathroom is dated|AI draft|Draft from the above|Draft likely|Draft more|Only you see|quick notes|only you/i.test(seen), 'presenting, nothing private or of the AI shows: ' + (seen.match(/Steep at the back|The bathroom is dated|AI draft|Draft from the above|Draft likely|Draft more|Only you see|quick notes|only you/ig) || []).join());
  expect(/The hands-on maker/.test(seen) && await p.evaluate(() => document.body.classList.contains('apv-present')), 'the buyers are still there, with the menu away'); await full('present');
  await p.click('#bdPresent'); await wait(200); expect(/Steep at the back/.test(await priv()) && !(await p.evaluate(() => document.body.classList.contains('apv-present'))), 'and back to his view');

  // ── 10. no signal: kept on the device, there after a reload, and sent when the signal returns; a lost reply counts once ──
  await ls('mockOffline', '1'); await p.fill('#bdSum', 'Written with no signal.'); await p.locator('#bdSum').blur(); await wait(1400);
  expect(/Not saved yet: no signal/.test(await txt('#bdState')) && (await plan()).summary !== 'Written with no signal.', 'it says it isn\'t saved: ' + await txt('#bdState')); await shot('.bd-top', 'no_signal');
  await p.reload(); await p.waitForSelector('#bdState'); await wait(400); await open('sum');
  expect((await val('#bdSum')) === 'Written with no signal.' && /Not saved yet/.test(await txt('#bdState')), 'after a reload with no signal it is all still here: ' + await val('#bdSum') + ' / ' + await txt('#bdState'));
  await ls('mockOffline', null); await p.evaluate(() => window.dispatchEvent(new Event('online'))); expect(await saved(), 'the signal is back and it saves by itself: ' + await txt('#bdState')); expect((await plan()).summary === 'Written with no signal.', 'in the record');
  const v0 = (await plan()).version; await ls('mockLoseReply', 'agent_buyers_save'); await p.fill('#bdSum', 'The reply went missing.'); await p.locator('#bdSum').blur(); await wait(900);
  await p.evaluate(() => window.dispatchEvent(new Event('online'))); await saved(); d = await plan();
  expect(d.summary === 'The reply went missing.' && d.version === v0 + 1, 'a save whose reply was lost is counted once: version ' + v0 + ' to ' + d.version);

  // ── 11. two devices: a stale save is refused, says so, and asks; the seller's words the same ──
  const other = async patch => { const g = await rpc('agent_buyers_get', { p_property: P1 }); return rpc('agent_buyers_save', { p_property: P1, p_version: g.data.version, p_save: null, p_plan: patch, p_buyers: [] }); };
  await other({ headline: 'To build it all at home', ad_line: 'From the other device.' });
  await p.fill('#bdSum', 'Mine, typed here.'); await p.locator('#bdSum').blur(); await p.waitForSelector('#bdClash'); await wait(200);
  expect((await plan()).summary === 'The reply went missing.' && /changed on another device/.test(await txt('#bdState')) && /the summary/.test(await txt('#bdClash')), 'nothing is written over: ' + await txt('#bdClash')); await shot('.bd-top', 'clash');
  await p.click('[data-bda="mine"]'); await saved(); d = await plan();
  expect(d.summary === 'Mine, typed here.' && d.headline === 'To build it all at home', 'keeping his keeps the other device\'s other changes: ' + d.summary + ' / ' + d.headline);
  await other({ summary: 'From the other device.' }); await p.fill('#bdSum', 'Mine again.'); await p.locator('#bdSum').blur(); await p.waitForSelector('#bdClash'); await p.click('[data-bda="theirs"]'); await saved();
  expect((await plan()).summary === 'From the other device.' && (await val('#bdSum')) === 'From the other device.', 'or he takes theirs');
  { // the same buyer on both: each device's space is kept, and the one thing both changed is named first
    const g = await rpc('agent_buyers_get', { p_property: P1 }), bm = g.data.buyers.find(x => x.id === maker), uses = bm.uses.filter(u => u.space !== 'Kitchen').concat([{ space: 'Kitchen', use: 'From the other device.' }]);
    await rpc('agent_buyers_save', { p_property: P1, p_version: g.data.version, p_save: null, p_plan: { headline: 'To mend it all at home' }, p_buyers: [{ id: maker, uses }] });
    await open('uses'); await p.evaluate(m => { const f = document.querySelector(`[data-bddo="${m}"]`); if (!f.open) f.querySelector('summary').click(); }, maker); await wait(150);
    await p.fill(`[data-bddo="${maker}"] [data-bduse="Garden"]`, 'Mine in the garden.'); await p.locator(`[data-bddo="${maker}"] [data-bduse="Garden"]`).blur(); await p.waitForSelector('#bdClash'); await wait(200);
    expect(!(await p.$('#bdBoth')), 'nothing was changed on both, so nothing is named'); await open('sum'); await p.fill('#bdHead', 'Mine to make at home here'); await wait(200);
    expect(/The headline\. There it says: "To mend it all at home"/.test(await txt('#bdBoth')), 'what both changed is named as he types, with the other\'s words: ' + await txt('#bdClash')); await shot('.bd-top', 'clash_both');
    await p.click('[data-bda="mine"]'); await saved(); const u = (await buyers()).find(x => x.id === maker).uses, of = k => (u.find(x => x.space === k) || {}).use;
    expect(of('Kitchen') === 'From the other device.' && of('Garden') === 'Mine in the garden.' && of('Garage') && (await plan()).headline === 'Mine to make at home here', 'both devices\' spaces are kept: ' + JSON.stringify(u)); }
  await rpc('agent_buyers_words', { p_property: P1, p_person: null, p_value: 'Changed elsewhere.' }); await open('story'); await p.fill('#bdWords', 'Changed here.'); await p.locator('#bdWords').blur(); await p.waitForSelector('[data-bdwclash]');
  expect(/Changed elsewhere\./.test(await txt('[data-bdwclash]')) && (await db()).qa_answers.find(x => x.question_key === 'wd_in_mind').value === 'Changed elsewhere.', 'their words are never written over unseen either');
  await open('sum'); await p.click('#bdAiSum'); await wait(500); expect(/haven't saved yet/.test(await txt('#bd-sum')) && !(await p.$('[data-bdsug="summary"]')), 'and until he settles it, nothing is drafted from the wrong words: ' + (await txt('#bd-sum')).slice(0, 200));
  await p.click('[data-bda="wmine"]'); await saved(); expect(!(await p.$('[data-bdwclash]')), 'settled');
  // a clash that comes up while he types leaves the cursor where it was
  await other({ headline: 'To see it from the other device' }); await open('sum'); await p.click('[data-bdstep="sum"] > summary'); await p.click('[data-bdstep="sum"] > summary'); await p.fill('#bdSum', 'Typing on'); await p.evaluate(() => { const e = document.querySelector('#bdSum'); e.focus(); e.setSelectionRange(6, 6); }); await p.waitForSelector('#bdClash'); await wait(100);
  { const c = await p.evaluate(() => [document.activeElement.id, document.activeElement.selectionStart, document.activeElement.getBoundingClientRect().top > 0 && document.activeElement.getBoundingClientRect().top < innerHeight]); expect(c.join() === 'bdSum,6,true', 'the cursor stays in its place when a clash comes up: ' + c.join()); const o = await p.evaluate(() => { const t = document.querySelector('#toast'), r = t.getBoundingClientRect(); return !t.hidden && /something to settle/.test(t.textContent) && r.bottom > 0 && r.top < innerHeight; }); expect(o, 'and it says so where he can see it, even just after a tap'); }
  await p.keyboard.type('!'); expect((await val('#bdSum')) === 'Typing! on', 'and what he types next lands there: ' + await val('#bdSum')); await p.click('[data-bda="mine"]'); await saved(); expect((await plan()).summary === 'Typing! on' && (await plan()).headline === 'To see it from the other device', 'both kept');
  // the person has come off the file: their words are kept as the home's, or let go
  { const before = (await db()).qa_answers.find(x => x.question_key === 'wd_in_mind').value; await open('story'); await p.selectOption('#bdWho', OWN); await ls('mockOffline', '1'); await p.fill('#bdWords', 'Said by someone since gone.'); await p.locator('#bdWords').blur(); await wait(1200);
    await put(`d.property_people.find(x => x.id === '${OWN}').role = 'former';`); await p.reload(); await p.waitForSelector('#bdState'); await wait(300); await ls('mockOffline', null); await p.evaluate(() => window.dispatchEvent(new Event('online'))); await p.waitForSelector('[data-bdwclash]');
    expect(/isn't on this property file any more/.test(await txt('[data-bdwclash]')), 'it says why they can\'t be saved'); await p.click('[data-bda="wmine"]'); await saved(); expect((await db()).qa_answers.some(x => x.question_key === 'wd_in_mind' && x.value === before + '\n\nSaid by someone since gone.'), 'kept as the home\'s: ' + JSON.stringify((await db()).qa_answers.filter(x => x.question_key === 'wd_in_mind').map(x => x.value)));
    await put(`d.property_people.find(x => x.id === '${OWN}').role = 'owner';`); await page(); await rpc('agent_buyers_words', { p_property: P1, p_person: null, p_value: 'Changed here.' }); await page(); }
  expect((await db()).qa_answers.find(x => x.question_key === 'wd_in_mind').value === 'Changed here.', 'kept on his say');

  // ── 12. the AI off, failing, and with nothing to work from ──
  await open('sum');
  for (const [m, re] of [['off', /isn't switched on yet/], ['fail', /didn't give a usable draft/], ['nothing', /nothing to draft from yet/]]) { await ls('buyersMode', m); await p.click('#bdAiSum'); await wait(500); expect(re.test(await txt('#bd-sum')), `the AI ${m}: it says so plainly: ` + (await txt('#bd-sum')).slice(0, 200)); }
  await ls('buyersMode', null);

  // ── 13. over the appraisal: opens on top, closes to the same place by Done, Escape and Back ──
  await p.goto(PB + 'appraisals/' + AV); await p.waitForSelector('#apvTools [data-bdopen]'); await wait(500);
  await p.evaluate(() => { document.body.style.minHeight = '3000px'; window.scrollTo(0, 60); }); const url = p.url(), y0 = await p.evaluate(() => window.scrollY);
  const same = async w => expect(!(await p.$('#bdOver')) && p.url() === url && (await p.evaluate(() => window.scrollY)) === y0 && await p.$('#apvTools') && !(await p.evaluate(() => [...document.body.children].some(x => x.inert))), 'closed by ' + w + ', back at the same place');
  for (const w of ['Done', 'Escape', 'Back']) {
    await p.evaluate(() => document.querySelector('#apvTools [data-bdopen]').click()); await p.waitForSelector('#bdOver #bdState'); await wait(300);
    expect(await p.evaluate(() => document.querySelector('#bdOver').contains(document.activeElement) && document.querySelector('main').inert), 'the focus is inside, and the page behind is out of reach');
    if (w === 'Done') { await p.screenshot({ path: path.join(SHOTS, 'overlay.png') }); expect(!(await side()), 'the overlay: no sideways scroll'); expect(!(await unnamed('#bdOver')).length, 'the overlay: every field and button has a name'); await p.click('#bdClose'); }
    else if (w === 'Escape') await p.keyboard.press('Escape'); else await p.goBack();
    await wait(400); await same(w);
  }
  await p.goto(PB + 'appraisals/' + AV + '/present'); await p.waitForSelector('.apv-exit a'); await wait(300);
  expect(!(await p.$('[data-bdopen]')), 'presenting, the appraisal keeps no controls of its own: buyer development is opened from the appraisal, then "Show it to the seller"');

  // ── 14. dark, and wide ──
  const snap = await p.evaluate(() => Object.assign({}, localStorage)); await ctx.close();
  for (const [scheme, wide] of [['dark', false], ['dark', true], ['light', true]]) {
    ({ ctx, p } = await mk(scheme, wide)); await p.clock.setFixedTime(new Date(T0)); await p.goto(PB); await p.evaluate(s => { localStorage.clear(); Object.keys(s).forEach(k => localStorage.setItem(k, s[k])); }, snap);
    await page(); for (const k of ['why', 'story', 'who', 'uses', 'premium', 'sum', 'vision', 'camp']) await open(k); expect(!(await side()), `${scheme}${wide ? ' wide' : ''}: no sideways scroll`); await full(`page_${scheme}${wide ? '_wide' : ''}`);
    if (wide && scheme === 'light') {   // by drag, with a mouse
      const c = await p.$$('#bdCards > .bd-card .bd-grip'), a = await c[0].boundingBox(), z = await c[2].boundingBox();
      const was = await names(); await p.evaluate(() => document.querySelector('#bdCards').scrollIntoView({ block: 'center' })); await wait(100); const s1 = await (await p.$$('#bdCards .bd-grip'))[0].boundingBox(), s2 = await (await p.$$('#bdCards .bd-grip'))[2].boundingBox();
      await p.mouse.move(s1.x + 4, s1.y + 4); await p.mouse.down(); await p.mouse.move(s1.x + 4, s1.y + 30, { steps: 4 }); await p.mouse.move(s2.x + 4, s2.y + 40, { steps: 10 }); await p.mouse.up(); await wait(400); await saved();
      const now = await names(); expect(now[2] === was[0] && now.length === 3, 'dragged to the end: ' + was.join() + ' -> ' + now.join()); expect((await buyers()).filter(x => x.kind !== 'mirror').map(x => x.name).join() === now.join(), 'and saved');
    }
    await ctx.close();
  }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
