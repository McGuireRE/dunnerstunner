// Offer form dates (Tim, 9 December 2026, 4:03pm to 4:06pm): chosen condition and settlement dates must be working days, and settlement
// must be later than the last condition date. A date that breaks either rule is refused on the spot ("Stop and ask"): the field is
// emptied, and a strong box names the date and why, with buttons for the nearest dates that work, which the person taps to choose (never
// filled in for them; never moved: 8 December 2026). Against the mock database, with the page clock fixed (9 December 2026). Covers: the
// line-up's shared date refused for the LIM; a single LIM date refused and a button tapped; a Saturday settlement refused; settlement on
// the last condition date refused; sending impossible while a date is refused, even with "I need Tim's help with dates" ticked; the
// one-week gap still sends with that tick (unchanged); a held date that a later change breaks shows the stop without being cleared; the
// stored offer never holds a refused date; Tim's correction form refuses the same way; Tim's offer view stops a held bad date; 390 px with
// no sideways scroll; contrast in light and dark. Screenshots go in tests/out (dates_*.png).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(__dirname, '..', '..', 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const AGENT = 'agent-dates@example.com';
const DEC9 = new Date('2026-12-08T22:00:00Z');   // 11am in Dunedin on 9 December 2026
(async () => {
  const b = await chromium.launch(); const out = {}; const errs = [];
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme, at) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, locale: 'en-NZ', timezoneId: 'Pacific/Auckland' }); ctx.setDefaultTimeout(8000);
    await ctx.clock.setFixedTime(at);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route('https://packages.dunnerstunner.co.nz/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.route('https://packages.dunnerstunner.co.nz/onboarding/**', r => r.fulfill({ contentType: 'text/html', body: html }));
    const p = await ctx.newPage(); p.on('pageerror', e => { errs.push('page: ' + e.message); }); p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const BASE = 'https://packages.dunnerstunner.co.nz/onboarding/';
  const side = (p, w) => p.evaluate(w => Math.max(document.documentElement.scrollWidth, window.innerWidth) > w, w || 390);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const shotEl = (p, sel, n) => p.locator(sel).first().screenshot({ path: path.join(__dirname, 'out', `dates_${n}.png`) });
  const now = DEC9.toISOString();
  const prop = (id, address, stage) => ({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage, stage_at: now, created_at: now, updated_at: now });
  const seed = { agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '12 Example Road, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: now, updated_at: now, countersigned_at: now }],
    agreement_people: [{ id: 'AP1', agreement_id: 'A1', position: 1, legal_name: 'Vera Vendor', pref_name: '', email: 'vendor@example.com', user_id: 'v-1', signed_at: now }],
    agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prelistings: [], agreement_variations: [], prior_agency_notices: [],
    properties: [prop('P1', '12 Example Road, Dunedin', 'live')],
    property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Vera Vendor', pref_name: '', email: 'vendor@example.com', phone: '021 000 0000', user_id: 'v-1', role: 'owner', source: 'agreement', name_from: 'agreement' }] };
  const asAgent = async (p, d) => { await p.goto(BASE); await p.evaluate(([s, a]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([a])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: a } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [d || seed, AGENT]); await p.goto(BASE); await p.waitForTimeout(600); };
  const keepDb = async (from, to) => { const d = await db(from); await to.evaluate(d => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(d)); }, d); };
  // everything else the form needs, so only the dates are in question
  const fillRest = async q => {
    await q.fill('#ofEmail', 'dates@example.com'); await q.fill('#ofPhone', '021 000 3333'); await q.click('input[name="of_seen_docs"][value="yes"] + .mark'); await q.fill('#ofPrice', '640000');
    await q.click('input[name="of_kiwisaver"][value="no"] + .mark'); await q.fill('#ofp0f', 'Dana'); await q.fill('#ofp0l', 'Dates'); await q.click('input[name="of_related"][value="no"] + .mark');
    await q.click('input[name="of_sign"][value="digital"] + .mark'); await q.click('label:has([data-fb="privacy"]) .mark'); };

  process.stderr.write('step 1\n');
  // ── 1. Tim opens the offer link (9 December 2026) ──
  const A = await mk(390, 'light', DEC9); const p = A.p;
  await asAgent(p); await p.evaluate(() => window.supabase.createClient().rpc('agent_offer_link', { p_property: 'P1', p_action: 'open' }));
  const TOKEN = (await db(p)).offer_links.find(x => x.property_id === 'P1').token;
  expect(await p.evaluate(() => window.OFFERS.nzToday()) === '2026-12-09', 'the page clock is 9 December 2026');

  process.stderr.write('step 2\n');
  // ── 2. the line-up's shared date of Wednesday 6 January 2027: refused for the LIM, the field emptied, the nearest dates offered ──
  const B = await mk(390, 'light', DEC9); const q = B.p;
  await q.goto(BASE); await keepDb(p, q); await q.goto(BASE + '?offer=' + TOKEN); await q.waitForSelector('#ofForm');
  await fillRest(q);
  await q.click('label:has([data-cond="finance"]) .mark'); await q.click('label:has([data-cond="lim"]) .mark');
  await q.click('label:has([data-fb="line_up"]) .mark'); await q.fill('#ofLuDate', '2027-01-06'); await q.$eval('#ofLuDate', e => e.blur()); await q.waitForTimeout(200);
  out.luBox = await q.textContent('[data-lurf]').catch(() => '');
  expect((await q.inputValue('#ofLuDate')) === '' && (await q.$$eval('[data-fc$=":date"]', e => e.map(x => x.value))).join() === ',', 'the refused shared date is not kept anywhere');
  expect(out.luBox.includes('Wednesday 6 January 2027 is not a working day for the LIM') && out.luBox.includes('For the LIM condition, the Christmas break runs from 24 December to 15 January.')
    && out.luBox.includes('Dates on the agreement need to be working days, so please choose another date.'), 'the line-up refusal, in the approved words: ' + out.luBox);
  out.luButtons = await q.$$eval('[data-lurf] [data-use]', e => e.map(x => x.textContent));
  expect(out.luButtons.join('|') === 'Use Monday 18 January 2027|Use Wednesday 23 December 2026', 'the nearest dates that work for all, as buttons: ' + out.luButtons);
  const bh = await q.$$eval('[data-lurf] [data-use]', e => e.map(x => x.getBoundingClientRect().height));
  expect(bh.every(h => h >= 44) && await q.$eval('[data-lurf] [data-use]', e => e.tagName === 'BUTTON'), 'real buttons, 44 px tall or more: ' + bh);
  expect(!(await side(q)), 'the refusal at 390 px: no sideways scroll');
  const contrast = pg => pg.$eval('.of-strong', e => { const c = x => x.match(/\d+/g).slice(0, 3).map(Number), lum = a => a.reduce((t, v, i) => t + [0.2126, 0.7152, 0.0722][i] * Math.pow(v / 255, 2.2), 0);
    const bg = c(getComputedStyle(e).backgroundColor), fg = c(getComputedStyle(e.querySelector('p.small')).color), h = c(getComputedStyle(e.querySelector('.of-strong-h')).color);
    const ratio = (x, y) => { const [a, b] = [lum(x), lum(y)].sort((m, n) => n - m); return (a + 0.05) / (b + 0.05); }; return { body: ratio(fg, bg), head: ratio(h, bg) }; });
  out.lightContrast = await contrast(q); expect(out.lightContrast.body >= 4.5 && out.lightContrast.head >= 4.5, 'light: the box reads clearly (4.5:1): ' + JSON.stringify(out.lightContrast));
  await shotEl(q, '#ofLineUp', 'g1_lim_refused');
  // tapping a button chooses that date for every condition; the box goes
  await q.click('[data-lurf] [data-use="lu|2027-01-18"]'); await q.waitForTimeout(200);
  expect((await q.inputValue('#ofLuDate')) === '2027-01-18' && (await q.$$eval('[data-fc$=":date"]', e => e.map(x => x.value))).join() === '2027-01-18,2027-01-18' && !(await q.$('[data-lurf]')), 'the line-up date chosen by a button; the box gone');

  process.stderr.write('step 3\n');
  // ── 3. a single LIM date: refused, then a button tapped ──
  await q.click('label:has([data-fb="line_up"]) .mark');   // each condition on its own again
  await q.fill('#ofdt_lim', '2027-01-15'); await q.$eval('#ofdt_lim', e => e.blur()); await q.waitForTimeout(200);
  out.limBox = await q.textContent('[data-crf="lim"]').catch(() => '');
  expect((await q.inputValue('#ofdt_lim')) === '' && out.limBox.includes('Friday 15 January 2027 is not a working day for the LIM'), 'a LIM date of 15 January refused on the spot, the field emptied: ' + out.limBox);
  expect((await q.$$eval('[data-crf="lim"] [data-use]', e => e.map(x => x.textContent))).join('|') === 'Use Monday 18 January 2027|Use Wednesday 23 December 2026', 'its buttons');
  await q.fill('#ofdt_finance', '2026-12-31'); await q.$eval('#ofdt_finance', e => e.blur()); await q.waitForTimeout(200);
  expect((await q.inputValue('#ofdt_finance')) === '' && /Thursday 31 December 2026 is not a working day/.test(await q.textContent('[data-crf="finance"]')) && /It falls in the Christmas break, 24 December to 5 January\./.test(await q.textContent('[data-crf="finance"]')), 'finance on 31 December refused');
  await q.fill('#ofdt_finance', '2027-01-06'); await q.$eval('#ofdt_finance', e => e.blur()); await q.waitForTimeout(200);
  expect((await q.inputValue('#ofdt_finance')) === '2027-01-06' && !(await q.$('[data-crf="finance"]')), '6 January is accepted for finance; its box goes');
  await q.click('[data-crf="lim"] [data-use="c:lim|2027-01-18"]'); await q.waitForTimeout(200);
  expect((await q.inputValue('#ofdt_lim')) === '2027-01-18' && !(await q.$('[data-crf="lim"]')), 'the LIM date chosen by a button; the box gone');
  await shotEl(q, '[data-crow="lim"]', 'g4_after_button');

  process.stderr.write('step 4\n');
  // ── 4. settlement: a Saturday refused; on the last condition date refused ──
  await q.click('input[name="of_settle"][value="date"] + .mark'); await q.fill('#ofSetDate', '2027-01-30'); await q.$eval('#ofSetDate', e => e.blur()); await q.waitForTimeout(200);
  out.setBox = await q.textContent('[data-srf]').catch(() => '');
  expect((await q.inputValue('#ofSetDate')) === '' && out.setBox.includes('Saturday 30 January 2027 is not a working day') && out.setBox.includes('It is a Saturday.') && out.setBox.includes('Settlement needs to be on a working day, so please choose another date.'), 'a Saturday settlement refused: ' + out.setBox);
  expect((await q.$$eval('[data-srf] [data-use]', e => e.map(x => x.textContent))).join('|') === 'Use Monday 1 February 2027|Use Friday 29 January 2027', 'its buttons');
  expect(!(await side(q)), 'settlement refusal at 390 px: no sideways scroll');
  await shotEl(q, '#ofSec_settle', 'g2_settle_saturday');
  await q.fill('#ofSetDate', '2027-01-18'); await q.$eval('#ofSetDate', e => e.blur()); await q.waitForTimeout(200);
  out.befBox = await q.textContent('[data-srf]').catch(() => '');
  expect((await q.inputValue('#ofSetDate')) === '' && out.befBox.includes('Settlement needs to be after your last condition date') && out.befBox.includes('Your last condition date is Monday 18 January 2027. Settlement is usually at least a week after that.')
    && (await q.$$eval('[data-srf] [data-use]', e => e.map(x => x.textContent))).join('|') === 'Use Monday 25 January 2027', 'settlement on the last condition date refused, with the first working day a week after: ' + out.befBox);
  await shotEl(q, '#ofSec_settle', 'g3_settle_before');

  process.stderr.write('step 5\n');
  // ── 5. a short gap with the help tick (unchanged), and no sending while a date is refused, even with the tick ──
  await q.fill('#ofSetDate', '2027-01-20'); await q.$eval('#ofSetDate', e => e.blur()); await q.waitForTimeout(200);
  expect(!(await q.$('[data-srf]')) && await q.isVisible('[data-prob="gap"]'), 'two days after the last condition: accepted, with the one-week gap problem');
  await q.click('label:has([data-fb="date_help"]) .mark'); await q.waitForTimeout(150);
  await shotEl(q, '#ofSec_dates', 'g5_gap_help');
  await q.fill('#ofdt_lim', '2027-01-06'); await q.$eval('#ofdt_lim', e => e.blur()); await q.waitForTimeout(200);
  const n0 = ((await db(q)).property_offers || []).length;
  await q.click('#ofSend'); await q.waitForTimeout(400);
  expect(!(await q.$('#ofDone')) && ((await db(q)).property_offers || []).length === n0 && /to fix above/.test(await q.textContent('#ofErr')), 'a refused date stops sending, even with the help tick');
  await q.click('[data-crf="lim"] [data-use="c:lim|2027-01-18"]'); await q.waitForTimeout(200);
  await q.click('#ofSend'); await q.waitForSelector('#ofDone', { timeout: 5000 }).catch(() => null);
  expect(await q.$('#ofDone'), 'the one-week gap still sends with the help tick: ' + ((await q.textContent('#ofErr').catch(() => '')) || ''));
  let d = await db(q); const sent = (d.property_offers || [])[n0] || {};
  out.stored = { conds: ((sent.details || {}).conditions || []).map(c => c.key + '=' + c.date), settle: ((sent.details || {}).settlement || {}).date, help: (sent.details || {}).date_help };
  expect(out.stored.conds.join() === 'finance=2027-01-06,lim=2027-01-18' && out.stored.settle === '2027-01-20' && out.stored.help === true, 'stored with the dates they chose, never a refused one: ' + JSON.stringify(out.stored));

  process.stderr.write('step 6\n');
  // ── 6. a held date that a later change breaks: the stop shows, nothing is cleared silently ──
  const C = await mk(390, 'light', DEC9); const r = C.p;
  await r.goto(BASE); await keepDb(q, r); await r.goto(BASE + '?offer=' + TOKEN); await r.waitForSelector('#ofForm');
  await fillRest(r); await r.click('input[name="of_settle"][value="date"] + .mark'); await r.fill('#ofSetDate', '2027-01-25'); await r.$eval('#ofSetDate', e => e.blur());
  await r.click('label:has([data-cond="finance"]) .mark'); await r.fill('#ofdt_finance', '2027-01-26'); await r.$eval('#ofdt_finance', e => e.blur()); await r.waitForTimeout(200);
  expect((await r.inputValue('#ofSetDate')) === '2027-01-25' && /Settlement needs to be after your last condition date/.test(await r.textContent('[data-srf][data-held]').catch(() => '')), 'settlement now on or before the last condition: the stop on settlement, the date kept in its field');
  await r.click('#ofSend'); await r.waitForTimeout(300); expect(!(await r.$('#ofDone')) && /Settlement needs to be after your last condition date/.test(await r.textContent('[data-secerr="settle"]')), 'and it cannot be sent');
  await r.fill('#ofdt_finance', '2027-01-15'); await r.$eval('#ofdt_finance', e => e.blur());   // back before settlement
  await r.click('label:has([data-cond="builders"]) .mark'); await r.click('label:has([data-fb="line_up"]) .mark'); await r.fill('#ofLuDate', '2027-01-08'); await r.$eval('#ofLuDate', e => e.blur()); await r.waitForTimeout(200);
  await r.click('label:has([data-cond="lim"]) .mark'); await r.waitForTimeout(200);
  expect((await r.inputValue('#ofdt_lim')) === '2027-01-08' && await r.$('[data-crf="lim"][data-held]') && await r.$('[data-lurf]'), 'the LIM ticked later onto a shared 8 January: the LIM and the line-up show the stop');
  const n1 = ((await db(r)).property_offers || []).length; await r.click('#ofSend'); await r.waitForTimeout(300);
  expect(((await db(r)).property_offers || []).length === n1, 'and it cannot be sent');

  process.stderr.write('step 7\n');
  // ── 7. Tim: a held bad date on an offer (a direct post) stops on his view; his correction form refuses the same way ──
  await asAgent(p, await db(q));
  const offH = (await p.evaluate(() => window.supabase.createClient().rpc('agent_offer_add', { p_property: 'P1', p_offer: { email: 'x@example.com', phone: '021 000 4444', seen_docs: 'yes', sign: 'in_person', price: '600000', kiwisaver: false, related: false, purchasers: [{ first: 'Hal', last: 'Held' }], conditions: [{ key: 'lim', date: '2027-01-06' }], settlement: { kind: 'date', date: '2027-01-30' }, privacy: true } }))).data;
  await p.click('#navDash'); await p.waitForTimeout(400); await p.click('tr[data-prop="P1"]'); await p.waitForSelector('#offTile'); await p.click(`[data-offer="${offH}"]`); await p.waitForSelector('#ofView');
  out.timStop = await p.textContent('[data-stop="cond_not_working"][data-nwkey="lim"]').catch(() => '');
  expect(out.timStop.includes('LIM: Wednesday 6 January 2027 is not a working day for the LIM') && out.timStop.includes('Choose a working day before drafting: Monday 18 January 2027 or later, or Wednesday 23 December 2026 or earlier.'), "Tim's view: the held LIM date is a stop: " + out.timStop);
  expect(/Settlement: Saturday 30 January 2027 is not a working day/.test(await p.textContent('[data-stop="settle_not_working"]').catch(() => '')), "and the held Saturday settlement");
  expect(!(await side(p)), "Tim's view at 390 px: no sideways scroll");
  await p.click('#ofFix'); await p.waitForSelector('#ofForm');
  expect(await p.$('[data-crf="lim"][data-held]') && await p.$('[data-srf][data-held]'), 'the correction form shows both held dates as stops');
  await p.fill('#ofdt_lim', '2027-01-08'); await p.$eval('#ofdt_lim', e => e.blur()); await p.waitForTimeout(200);
  expect((await p.inputValue('#ofdt_lim')) === '' && /Friday 8 January 2027 is not a working day for the LIM/.test(await p.textContent('[data-crf="lim"]')), "Tim's correction refuses a LIM date of 8 January the same way");

  process.stderr.write('step 8\n');
  // ── 8. dark mode: the refusal reads clearly ──
  const E = await mk(390, 'dark', DEC9); const s = E.p;
  await s.goto(BASE); await keepDb(q, s); await s.goto(BASE + '?offer=' + TOKEN); await s.waitForSelector('#ofForm');
  await s.click('label:has([data-cond="finance"]) .mark'); await s.click('label:has([data-cond="lim"]) .mark');
  await s.click('label:has([data-fb="line_up"]) .mark'); await s.fill('#ofLuDate', '2027-01-06'); await s.$eval('#ofLuDate', e => e.blur()); await s.waitForTimeout(200);
  out.darkContrast = await contrast(s); expect(out.darkContrast.body >= 4.5 && out.darkContrast.head >= 4.5, 'dark: the box reads clearly (4.5:1): ' + JSON.stringify(out.darkContrast));
  expect(!(await side(s)), 'dark, 390 px: no sideways scroll');
  await shotEl(s, '#ofLineUp', 'g7_lim_refused_dark');

  process.stderr.write('step 9\n');
  // ── 9. review fixes: typing a date digit by digit (a computer's date box sends half-typed years), clearing a refusal another way,
  // focus after a button, one announced role, and a button that says a date is under a week ──
  const G = await mk(1280, 'light', DEC9); const t = G.p;
  await t.goto(BASE); await keepDb(q, t); await t.goto(BASE + '?offer=' + TOKEN); await t.waitForSelector('#ofForm');
  await t.click('label:has([data-cond="finance"]) .mark'); await t.fill('#ofd_finance', '10'); await t.waitForTimeout(100);
  const typeDate = async (sel, digits) => { await t.fill(sel, ''); await t.click('h1'); await t.click(sel, { position: { x: 12, y: 12 } }); const seen = [];
    for (let i = 0; i < digits.length; i++) { await t.keyboard.press(digits[i]); await t.waitForTimeout(40); if (i < digits.length - 1) seen.push({ v: await t.inputValue(sel), box: !!(await t.$('[data-crf]')) }); } return seen; };
  out.typedGood = await typeDate('#ofdt_finance', '12182026');
  expect(out.typedGood.every(x => !x.box) && (await t.inputValue('#ofdt_finance')) === '2026-12-18' && !(await t.$('[data-crf]')), 'a good date typed digit by digit: never wiped, no box: ' + JSON.stringify(out.typedGood.slice(-4)));
  expect((await t.inputValue('#ofd_finance')) === '', 'a date replaces the working days');
  out.typedBad = await typeDate('#ofdt_finance', '12192026');
  expect(out.typedBad.every(x => !x.box) && (await t.inputValue('#ofdt_finance')) === '2026-12-19' && !(await t.$('[data-crf]')), 'a refused date typed digit by digit: nothing judged while still in the box: ' + JSON.stringify(out.typedBad.slice(-4)));
  await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(150);
  expect((await t.inputValue('#ofdt_finance')) === '' && /Saturday 19 December 2026 is not a working day/.test(await t.textContent('[data-crf="finance"]').catch(() => '')), 'refused once they leave the box, named correctly');
  // editing ONE part of a filled-in date: retype the day ("1", "9") and the month ("1", "2"); nothing is judged until they leave
  // seg: 0 the month, 1 the day (the test browser shows mm/dd/yyyy); the segment is reached with the arrow key
  const retype = async (sel, seg, digits) => { await t.click(sel, { position: { x: 12, y: 12 } }); if (seg) await t.keyboard.press('ArrowRight'); const seen = []; for (const k of digits) { await t.keyboard.press(k); await t.waitForTimeout(40); seen.push({ v: await t.inputValue(sel), box: !!(await t.$('[data-crf]')) }); } return seen; };
  await t.fill('#ofdt_finance', '2027-01-18'); await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(100);
  out.retypeDay = await retype('#ofdt_finance', 1, ['1', '9']);
  expect(out.retypeDay.every(x => !x.box) && out.retypeDay.some(x => x.v === '2027-01-01') && (await t.inputValue('#ofdt_finance')) === '2027-01-19', 'retyping the day passes through 1 January without being wiped: ' + JSON.stringify(out.retypeDay));
  await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(100); expect(!(await t.$('[data-crf]')) && (await t.inputValue('#ofdt_finance')) === '2027-01-19', 'a good result: no box after leaving');
  await t.fill('#ofdt_finance', '2027-03-23'); await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(100);
  out.retypeMonth = await retype('#ofdt_finance', 0, ['1', '2']);
  expect(out.retypeMonth.every(x => !x.box) && out.retypeMonth.some(x => x.v === '2027-01-23') && (await t.inputValue('#ofdt_finance')) === '2027-12-23', 'retyping the month passes through Saturday 23 January without being wiped: ' + JSON.stringify(out.retypeMonth));
  await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(100); expect(!(await t.$('[data-crf]')) && (await t.inputValue('#ofdt_finance')) === '2027-12-23', 'Thursday 23 December 2027: a good result, no box');
  out.retypeBad = await retype('#ofdt_finance', 1, ['1', '8']);
  expect(!out.retypeBad.some(x => x.box) && (await t.inputValue('#ofdt_finance')) === '2027-12-18', 'a bad result is not judged while in the box');
  // Enter, or Send, while still in a box holding a bad date: nothing is sent
  const nE = ((await db(t)).property_offers || []).length; await t.keyboard.press('Enter'); await t.waitForTimeout(150);
  expect(/Saturday 18 December 2027 is not a working day/.test(await t.textContent('[data-crf="finance"]').catch(() => '')) && ((await db(t)).property_offers || []).length === nE, 'Enter in the box judges it: refused, nothing sent');
  await t.fill('#ofdt_finance', '2027-12-18'); await t.click('#ofSend'); await t.waitForTimeout(300);
  expect(((await db(t)).property_offers || []).length === nE && !(await t.$('#ofDone')) && (await t.inputValue('#ofdt_finance')) === '', 'Send while a bad date sits in the box: judged first, refused, nothing sent');
  expect(!/ 202 /.test(await t.textContent('#ofForm')), 'no half-typed year is ever named');
  const rl = await t.$eval('[data-crf="finance"]', e => [e.getAttribute('role'), (e.outerHTML.match(/role="/g) || []).length]).catch(() => []);
  expect(rl[0] === 'alert' && rl[1] === 1, 'the box has one role, alert, so it is announced: ' + rl);
  // a refused date leaves no other timing in force, and the line says so plainly; typing working days clears the box
  await t.fill('#ofd_finance', '8'); await t.waitForTimeout(100); await t.fill('#ofdt_finance', '2027-01-09'); await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(150);
  expect((await t.inputValue('#ofd_finance')) === '' && (await t.textContent('[data-ccalc="finance"]')) === 'Enter the working days, or pick a date.', 'a refused date clears the working days too: what is sent matches the screen');
  await t.fill('#ofd_finance', '10'); await t.waitForTimeout(150);
  expect(!(await t.$('[data-crf="finance"]')), 'working days typed: the box goes');
  // focus moves to the date a button filled
  await t.fill('#ofdt_finance', '2027-01-09'); await t.$eval('#ofdt_finance', e => e.blur()); await t.waitForTimeout(150); await t.click('[data-crf="finance"] [data-use]'); await t.waitForTimeout(150);
  expect(await t.evaluate(() => document.activeElement && document.activeElement.id) === 'ofdt_finance', 'focus moves to the date the button filled');
  // the line-up box goes when working days for all are typed
  await t.click('label:has([data-cond="lim"]) .mark'); await t.click('label:has([data-fb="line_up"]) .mark'); await t.fill('#ofLuDate', '2027-01-06'); await t.$eval('#ofLuDate', e => e.blur()); await t.waitForTimeout(150);
  expect(await t.$('[data-lurf]'), 'line-up refused'); await t.fill('#ofLuDays', '10'); await t.waitForTimeout(150); expect(!(await t.$('[data-lurf]')), 'working days for all typed: the box goes');
  await t.click('label:has([data-fb="line_up"]) .mark'); await t.click('label:has([data-cond="lim"]) .mark');
  // the buttons never break another rule, and a date under a week says so (390 px)
  const H = await mk(390, 'light', DEC9); const u = H.p;
  await u.goto(BASE); await keepDb(q, u); await u.goto(BASE + '?offer=' + TOKEN); await u.waitForSelector('#ofForm');
  await u.click('label:has([data-cond="finance"]) .mark'); await u.fill('#ofdt_finance', '2027-01-14'); await u.$eval('#ofdt_finance', e => e.blur()); await u.click('input[name="of_settle"][value="date"] + .mark'); await u.fill('#ofSetDate', '2027-01-16'); await u.$eval('#ofSetDate', e => e.blur()); await u.waitForTimeout(200);
  out.weekBtns = await u.$$eval('[data-srf] [data-use]', e => e.map(x => x.textContent));
  expect(out.weekBtns.length === 3 && out.weekBtns[0] === 'Use Thursday 21 January 2027' && out.weekBtns.slice(1).every(x => /Less than a week after your last condition date, so Tim will need to approve it\./.test(x)), 'settlement buttons: a week after first, the nearer ones say they are under a week: ' + out.weekBtns);
  expect(!(await side(u)), 'at 390 px: no sideways scroll');
  await shotEl(u, '#ofSec_settle', 'g8_under_week');
  await u.fill('#ofdt_finance', ''); await u.$eval('#ofdt_finance', e => e.blur()); await u.waitForTimeout(100); await u.fill('#ofSetDate', '2027-01-11'); await u.$eval('#ofSetDate', e => e.blur()); await u.waitForTimeout(100); await u.fill('#ofdt_finance', '2027-01-09'); await u.$eval('#ofdt_finance', e => e.blur()); await u.waitForTimeout(200);
  out.condBtns = await u.$$eval('[data-crf="finance"] [data-use]', e => e.map(x => x.textContent));
  expect(out.condBtns.length === 1 && /^Use Friday 8 January 2027Less than a week before settlement/.test(out.condBtns[0]), 'finance on Saturday 9 January with settlement Monday 11 January: never "Use Monday 11 January": ' + out.condBtns);

  // a saved refusal is worked out again when the other date changes (both directions), and goes if that date would now be accepted
  const V = await mk(390, 'light', DEC9); const w = V.p; const blur = sel => w.$eval(sel, e => e.blur());
  await w.goto(BASE); await keepDb(q, w); await w.goto(BASE + '?offer=' + TOKEN); await w.waitForSelector('#ofForm');
  await w.click('label:has([data-cond="finance"]) .mark'); await w.fill('#ofdt_finance', '2027-01-18'); await blur('#ofdt_finance');
  await w.click('input[name="of_settle"][value="date"] + .mark'); await w.fill('#ofSetDate', '2027-01-18'); await blur('#ofSetDate'); await w.waitForTimeout(150);
  expect((await w.$$eval('[data-srf] [data-use]', e => e.map(x => x.textContent))).join() === 'Use Monday 25 January 2027', 'settlement on the last condition date refused');
  await w.fill('#ofdt_finance', '2027-02-02'); await blur('#ofdt_finance'); await w.waitForTimeout(150);
  out.refreshS = { head: await w.textContent('[data-srf]').catch(() => ''), btns: await w.$$eval('[data-srf] [data-use]', e => e.map(x => x.textContent)) };
  expect(out.refreshS.head.includes('Your last condition date is Tuesday 2 February 2027') && out.refreshS.btns.join() === 'Use Tuesday 9 February 2027', 'finance moved to 2 February: the settlement box is worked out again (never the stale 25 January): ' + JSON.stringify(out.refreshS));
  await w.fill('#ofdt_finance', '2027-01-11'); await blur('#ofdt_finance'); await w.waitForTimeout(150);
  expect(!(await w.$('[data-srf]')) && (await w.inputValue('#ofSetDate')) === '', 'finance moved to 11 January: 18 January would now be accepted, so the box goes (the date is not filled in for them)');
  await w.fill('#ofSetDate', '2027-01-13'); await blur('#ofSetDate'); await w.fill('#ofdt_finance', '2027-01-09'); await blur('#ofdt_finance'); await w.waitForTimeout(150);
  expect((await w.$$eval('[data-crf="finance"] [data-use]', e => e.map(x => x.textContent))).join('|') === 'Use Monday 11 January 2027Less than a week before settlement, so Tim will need to approve it.|Use Friday 8 January 2027Less than a week before settlement, so Tim will need to approve it.', 'finance refused with settlement 13 January: both nearest dates, each said to be under a week');
  await w.fill('#ofSetDate', '2027-02-15'); await blur('#ofSetDate'); await w.waitForTimeout(150);
  expect((await w.$$eval('[data-crf="finance"] [data-use]', e => e.map(x => x.textContent))).join('|') === 'Use Monday 11 January 2027|Use Friday 8 January 2027', 'settlement moved to 15 February: the finance box is worked out again');
  // the line-up note while its shared date is refused
  await w.click('label:has([data-cond="builders"]) .mark'); await w.click('label:has([data-cond="lim"]) .mark'); await w.click('label:has([data-fb="line_up"]) .mark');
  await w.fill('#ofLuDate', '2027-01-06'); await blur('#ofLuDate'); await w.waitForTimeout(150);
  expect(await w.$('[data-lurf]') && (await w.textContent('#ofLuNote')) === 'Your conditions keep the timing shown beside each one until you choose a date for all.', 'while the shared date is refused, the line-up note says what is true: ' + await w.textContent('#ofLuNote'));
  // a button chooses the shared date (focus goes to it); a condition changed afterwards is never undone when that box is left
  await w.click('[data-lurf] [data-use]'); await w.waitForTimeout(150); await w.fill('#ofd_finance', '5'); await w.$eval('#ofd_finance', e => e.blur()); await w.waitForTimeout(150);
  expect((await w.inputValue('#ofd_finance')) === '5' && (await w.inputValue('#ofdt_finance')) === '', 'finance changed to 5 working days after the line-up: kept when the shared date box is left');

  process.stderr.write('step 10\n');
  // ── 10. Tim: on an agreed offer a held bad date shows only the plain note, never a prompt to correct ──
  await asAgent(p, await db(q));
  const offA = (await p.evaluate(() => window.supabase.createClient().rpc('agent_offer_add', { p_property: 'P1', p_offer: { email: 'x@example.com', phone: '021 000 4444', seen_docs: 'yes', sign: 'in_person', price: '600000', kiwisaver: false, related: false, purchasers: [{ first: 'Ada', last: 'Agreed' }], conditions: [{ key: 'lim', date: '2027-01-06' }], settlement: { kind: 'date', date: '2027-02-15' }, privacy: true } }))).data;
  await p.evaluate(id => { const d = JSON.parse(localStorage.getItem('mockdb')); (d.offer_agreements ||= []).push({ id: 'AG1', offer_id: id, round: 2, date_text: '10 December 2026', accepted_at: '2026-12-10T01:00:00Z', sha256: 'ab'.repeat(32), terms: {} }); localStorage.setItem('mockdb', JSON.stringify(d)); }, offA);
  await p.goto(BASE); await p.waitForTimeout(600);   // the stand-in reads the stored records when the page loads
  await p.click('#navDash'); await p.waitForTimeout(400); await p.click('tr[data-prop="P1"]'); await p.waitForSelector('#offTile'); await p.click(`[data-offer="${offA}"]`); await p.waitForSelector('#ofView');
  out.agreedNote = await p.textContent('[data-heldnote="cond_not_working"]').catch(() => '');
  expect(out.agreedNote.trim() === 'LIM: Wednesday 6 January 2027 is not a working day. Nothing has been changed; check it with the lawyers.' && !(await p.$('[data-stop]')) && !/Choose a working day before drafting/.test(await p.textContent('#ofView')), 'an agreed offer: the plain note only: ' + out.agreedNote);

  process.stderr.write('step 11\n');
  // ── 11. Send settles the date box the person is still in, at once (a zero-delay click), and a restored form never re-applies the
  // shared date over a condition changed since (review round 3) ──
  const instant = async (pg, sel) => { await pg.locator(sel).scrollIntoViewIfNeeded(); const bb = await pg.locator(sel).boundingBox(); await pg.mouse.move(bb.x + bb.width / 2, bb.y + bb.height / 2); await pg.mouse.down(); await pg.mouse.up(); };
  const X = await mk(1280, 'light', DEC9); const x = X.p;
  const freshForm = async () => { await x.goto(BASE); await keepDb(p, x); await x.goto(BASE + '?offer=' + TOKEN); await x.waitForSelector('#ofForm'); await fillRest(x); };
  await freshForm();
  await x.click('label:has([data-cond="finance"]) .mark'); await x.click('label:has([data-cond="builders"]) .mark'); await x.click('label:has([data-fb="line_up"]) .mark');
  await x.fill('#ofLuDays', '10'); await x.waitForTimeout(100);
  await x.fill('#ofLuDate', '2027-02-15');   // still in the box
  const nx = ((await db(x)).property_offers || []).length; await instant(x, '#ofSend'); await x.waitForSelector('#ofDone', { timeout: 5000 }).catch(() => null);
  let lastX = ((await db(x)).property_offers || [])[nx] || {};
  out.instantGood = ((lastX.details || {}).conditions || []).map(c => c.key + '=' + (c.date || c.days));
  expect(out.instantGood.join() === 'finance=2027-02-15,builders=2027-02-15', 'a zero-delay Send from inside the shared-date box sends the date the screen shows: ' + out.instantGood);
  await x.evaluate(() => Object.keys(localStorage).filter(k => /^offerDraft/.test(k)).forEach(k => localStorage.removeItem(k))); await x.goto(BASE + '?offer=' + TOKEN); await x.waitForSelector('#ofForm'); await fillRest(x);
  await x.click('label:has([data-cond="finance"]) .mark'); await x.click('label:has([data-cond="lim"]) .mark'); await x.click('label:has([data-fb="line_up"]) .mark');
  await x.fill('#ofLuDays', '10'); await x.waitForTimeout(100); await x.fill('#ofLuDate', '2027-01-06');
  const ny = ((await db(x)).property_offers || []).length; await instant(x, '#ofSend'); await x.waitForTimeout(400);
  expect(((await db(x)).property_offers || []).length === ny && !(await x.$('#ofDone')) && await x.$('[data-lurf]'), 'a zero-delay Send with a refused shared date: nothing sent, the refusal shown');
  // a restored form (reload): clicking into the shared-date box and out never undoes a condition changed since
  await x.evaluate(() => Object.keys(localStorage).filter(k => /^offerDraft/.test(k)).forEach(k => localStorage.removeItem(k))); await x.goto(BASE + '?offer=' + TOKEN); await x.waitForSelector('#ofForm');
  await x.click('label:has([data-cond="finance"]) .mark'); await x.click('label:has([data-cond="builders"]) .mark'); await x.click('label:has([data-fb="line_up"]) .mark');
  await x.fill('#ofLuDate', '2027-01-18'); await x.$eval('#ofLuDate', e => e.blur()); await x.waitForTimeout(100);
  await x.fill('#ofdt_finance', '2027-01-20'); await x.$eval('#ofdt_finance', e => e.blur()); await x.waitForTimeout(150);
  await x.reload(); await x.waitForSelector('#ofRestored');
  expect((await x.inputValue('#ofLuDate')) === '2027-01-18' && (await x.inputValue('#ofdt_finance')) === '2027-01-20', 'restored: the shared date and the changed finance date');
  await x.click('#ofLuDate', { position: { x: 12, y: 12 } }); await x.click('h1'); await x.waitForTimeout(150);
  expect((await x.inputValue('#ofdt_finance')) === '2027-01-20' && (await x.inputValue('#ofdt_builders')) === '2027-01-18', 'clicking into the shared-date box and out after a reload changes nothing');
  // Tim's correction form: the same (in and out of the shared-date box changes nothing), and its save settles the box he is in
  await asAgent(p, await db(x));
  await p.click('#navDash'); await p.waitForTimeout(400); await p.click('tr[data-prop="P1"]'); await p.waitForSelector('#offTile'); await p.$$eval('#offTile details', d => d.forEach(x => { x.open = true; })); await p.click(`[data-offer="${lastX.id}"]`); await p.waitForSelector('#ofView');
  await p.click('#ofFix'); await p.waitForSelector('#ofForm');
  expect((await p.inputValue('#ofLuDate')) === '2027-02-15', 'the correction form opens with the shared date');
  await p.fill('#ofdt_finance', '2027-02-16'); await p.$eval('#ofdt_finance', e => e.blur()); await p.waitForTimeout(100);
  await p.click('#ofLuDate', { position: { x: 12, y: 12 } }); await p.click('h1'); await p.waitForTimeout(150);
  expect((await p.inputValue('#ofdt_finance')) === '2027-02-16', 'correction form: in and out of the shared-date box never undoes finance');
  await p.fill('#ofNote', 'Buyer rang: finance a day later'); await p.fill('#ofdt_finance', '2027-02-17');   // still in the box
  await instant(p, '#ofSend'); await p.waitForSelector('#ofView', { timeout: 5000 }).catch(() => null); await p.waitForTimeout(300);
  out.corrected = (((await db(p)).property_offers || []).find(o => o.id === lastX.id) || {}).details;
  expect(((out.corrected || {}).conditions || []).find(c => c.key === 'finance').date === '2027-02-17', "Tim's zero-delay save from inside a date box saves the date the screen shows");
  await p.click('#ofFix'); await p.waitForSelector('#ofForm'); await p.fill('#ofNote', 'Trying a Saturday'); await p.fill('#ofdt_finance', '2027-02-13');
  const ev0 = ((await db(p)).offer_events || []).filter(e => e.offer_id === lastX.id && e.kind === 'corrected').length;
  await instant(p, '#ofSend'); await p.waitForTimeout(500);
  expect(((await db(p)).offer_events || []).filter(e => e.offer_id === lastX.id && e.kind === 'corrected').length === ev0 && await p.$('[data-crf="finance"]'), "Tim's zero-delay save with a refused date: nothing saved, the refusal shown");

  process.stderr.write('step 12\n');
  // ── 12. a date box replaced by a redraw (an instant tap elsewhere) is forgotten by Send; its value is still judged by the normal path ──
  const Y = await mk(1280, 'light', DEC9); const y = Y.p;
  const fresh = async () => { await y.goto(BASE); await keepDb(p, y); await y.evaluate(() => Object.keys(localStorage).filter(k => /^offerDraft/.test(k)).forEach(k => localStorage.removeItem(k))); await y.goto(BASE + '?offer=' + TOKEN); await y.waitForSelector('#ofForm'); await fillRest(y); };
  const sentCount = async () => ((await db(y)).property_offers || []).length;
  // the condition case: Saturday typed for finance, then an instant tap on Building report (the conditions are redrawn)
  await fresh(); await y.click('label:has([data-cond="finance"]) .mark'); await y.fill('#ofdt_finance', '2027-01-09');
  await instant(y, 'label:has([data-cond="builders"]) .mark'); await y.waitForTimeout(150);
  expect(await y.$('[data-crf="finance"]'), 'the held Saturday shows its stop after the redraw');
  await y.fill('#ofd_builders', '10'); await y.fill('#ofd_finance', '10'); await y.waitForTimeout(100);
  expect(!(await y.$('[data-crf="finance"]')), 'fixed with 10 working days: the stop goes');
  let n12 = await sentCount(); await instant(y, '#ofSend'); await y.waitForSelector('#ofDone', { timeout: 5000 }).catch(() => null);
  const s12 = ((await db(y)).property_offers || [])[n12] || {};
  expect(await y.$('#ofDone') && ((s12.details || {}).conditions || []).find(c => c.key === 'finance').days === 10, 'Send goes through with 10 working days; the old 9 January never comes back');
  // the settlement case: a Saturday typed, then an instant tap on "A number of working days"
  await fresh(); await y.click('input[name="of_settle"][value="date"] + .mark'); await y.fill('#ofSetDate', '2027-01-30');
  await instant(y, 'input[name="of_settle"][value="relative"] + .mark'); await y.waitForTimeout(150);
  n12 = await sentCount(); await instant(y, '#ofSend'); await y.waitForSelector('#ofDone', { timeout: 5000 }).catch(() => null);
  expect(await y.$('#ofDone') && (await sentCount()) === n12 + 1, 'switched to working days: the first Send goes through, no stray "not accepted" line: ' + await y.textContent('#ofErr').catch(() => ''));
  // a bad date followed by an instant tap that redraws, still in force: stopped at Send
  await fresh(); await y.click('label:has([data-cond="finance"]) .mark'); await y.fill('#ofdt_finance', '2027-01-09');
  await instant(y, 'label:has([data-cond="builders"]) .mark'); await y.waitForTimeout(150); await y.fill('#ofd_builders', '10');
  n12 = await sentCount(); await instant(y, '#ofSend'); await y.waitForTimeout(400);
  expect((await sentCount()) === n12 && !(await y.$('#ofDone')) && /Finance: Saturday 9 January 2027 is not a working day/.test(await y.textContent('[data-secerr="conds"]')), 'the bad date still in force after the redraw is stopped at Send');

  await b.close();
  out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
