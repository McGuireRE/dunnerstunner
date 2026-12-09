// Offer form: a chosen date is never moved, only warned about strongly (Tim, 8 December 2026: "I don't want dates moved automatically
// at all, just strong warnings"; wording approved 9 December 2026, and "yes, stop" for a date the agreement would treat as already gone).
// Against the mock database, with the page clock fixed so the dates are the same on any run day. Covers: a shared line-up date of
// 6 January 2027 kept on every condition, with the LIM's strong warning (the break to 15 January) and none for finance; a Saturday
// settlement kept and warned; the warnings never block sending, and the offer is stored with the dates exactly as chosen; the stop when
// the agreement would treat the date as today or earlier (the date stays in the field, and nothing is sent); Tim's offer view showing his
// own item in the same strong style; 390 px with no sideways scroll, light and dark. Screenshots of each go in tests/out (dates_*.png).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(__dirname, '..', '..', 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const AGENT = 'agent-dates@example.com';
const DEC9 = new Date('2026-12-08T22:00:00Z'), DEC24 = new Date('2026-12-23T22:00:00Z');   // 11am in Dunedin on 9 and 24 December 2026
(async () => {
  const b = await chromium.launch(); const out = {}; const errs = [];
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme, at) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, locale: 'en-NZ', timezoneId: 'Pacific/Auckland' }); ctx.setDefaultTimeout(8000);
    await ctx.clock.setFixedTime(at);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route('https://packages.dunnerstunner.co.nz/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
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
  // ── 2. a shared line-up date of Wednesday 6 January 2027: kept on every condition; only the LIM is warned ──
  const B = await mk(390, 'light', DEC9); const q = B.p;
  await q.goto(BASE); await keepDb(p, q); await q.goto(BASE + '?offer=' + TOKEN); await q.waitForSelector('#ofForm');
  await fillRest(q);
  await q.click('label:has([data-cond="finance"]) .mark'); await q.click('label:has([data-cond="lim"]) .mark');
  await q.click('label:has([data-fb="line_up"]) .mark'); await q.fill('#ofLuDate', '2027-01-06'); await q.waitForTimeout(200);
  out.fields = await q.$$eval('[data-fc$=":date"]', e => e.map(x => x.dataset.fc + '=' + x.value));
  expect(out.fields.join() === 'finance:date=2027-01-06,lim:date=2027-01-06', 'every condition keeps the shared date exactly: ' + out.fields);
  out.limWarn = await q.textContent('[data-cnw="lim"]').catch(() => '');
  expect(await q.isVisible('[data-cnw="lim"]') && out.limWarn.includes('Wednesday 6 January 2027 is not a working day for the LIM') && out.limWarn.includes('For the LIM condition, the Christmas break runs from 24 December to 15 January.')
    && out.limWarn.includes('Your date stays exactly as you chose it. Under the agreement (clause 1.3), a date that is not a working day would be treated as the last working day before it: Wednesday 23 December 2026. That is earlier than you may expect.')
    && out.limWarn.includes('If you need longer, choose Monday 18 January 2027 or later. You can ask your lawyer about this before you sign.'), "the LIM's strong warning, in the approved words: " + out.limWarn);
  expect(await q.$eval('[data-cnw="lim"] .of-strong-mk', e => e.textContent) === '!', 'with an "!" mark');
  expect(!(await q.$('[data-cnw="finance"]')), 'no warning for finance: 6 January 2027 is a working day for it');
  out.calcLim = await q.textContent('[data-ccalc="lim"]'); out.calcFin = await q.textContent('[data-ccalc="finance"]');
  expect(out.calcLim === 'That is Wed, 6 January 2027.', 'the LIM line: the chosen date alone, no working-day count (it would only reach the treated-as date): ' + out.calcLim);
  expect(out.calcFin === '11 working days from today, so Wed, 6 January 2027.', 'finance (a working day): its count as before: ' + out.calcFin);
  out.panel = await q.textContent('#ofDates'); expect(/LIM \(council report\)Wed, 6 January 2027Not a working day: see the note under it/.test(out.panel) && /FinanceWed, 6 January 202711 working days/.test(out.panel), 'the dates panel: no false count for the LIM: ' + out.panel);
  out.luNote = await q.textContent('#ofLuNote'); expect(out.luNote === 'All your conditions are to be satisfied or waived by Wed, 6 January 2027.', 'the line-up note: one date for all: ' + out.luNote);
  const look = await q.$eval('[data-cnw="lim"]', e => { const s = getComputedStyle(e); return { bl: parseFloat(s.borderLeftWidth), bg: s.backgroundColor, bc: s.borderLeftColor }; });
  expect(look.bl >= 4 && look.bg !== 'rgba(0, 0, 0, 0)', 'strong: a thick left border on a tinted background: ' + JSON.stringify(look));
  const contrast = pg => pg.$eval('[data-cnw="lim"]', e => { const c = x => x.match(/\d+/g).slice(0, 3).map(Number), lum = a => a.reduce((t, v, i) => t + [0.2126, 0.7152, 0.0722][i] * Math.pow(v / 255, 2.2), 0);
    const bg = c(getComputedStyle(e).backgroundColor), fg = c(getComputedStyle(e.querySelector('p.small')).color), h = c(getComputedStyle(e.querySelector('.of-strong-h')).color);
    const ratio = (x, y) => { const [a, b] = [lum(x), lum(y)].sort((m, n) => n - m); return (a + 0.05) / (b + 0.05); }; return { body: ratio(fg, bg), head: ratio(h, bg) }; });
  out.lightContrast = await contrast(q); expect(out.lightContrast.body >= 4.5 && out.lightContrast.head >= 4.5, 'light mode: the warning text and heading read clearly (4.5:1): ' + JSON.stringify(out.lightContrast));
  expect(!(await side(q)), 'the form with the warning at 390 px: no sideways scroll');
  await shotEl(q, '#ofSec_conds', 'a_lim_lineup');

  process.stderr.write('step 3\n');
  // ── 3. a Saturday settlement: kept and warned ──
  await q.click('input[name="of_settle"][value="date"] + .mark'); await q.fill('#ofSetDate', '2027-01-30'); await q.waitForTimeout(200);
  out.setWarn = await q.textContent('[data-snw]').catch(() => '');
  expect((await q.inputValue('#ofSetDate')) === '2027-01-30' && out.setWarn.includes('Saturday 30 January 2027 is not a working day') && out.setWarn.includes('It is a Saturday.')
    && out.setWarn.includes('Your settlement date stays exactly as you chose it. Under the agreement (clause 1.3), it would be treated as the last working day before it: Friday 29 January 2027.')
    && out.setWarn.includes('If that is not what you want, choose Monday 1 February 2027 or later. You can ask your lawyer about this before you sign.'), 'settlement on a Saturday: kept, strongly warned: ' + out.setWarn);
  out.datesPanel = await q.textContent('#ofDates'); expect(/Sat, 30 January 2027/.test(out.datesPanel) && !/becomes the working day before/.test(out.datesPanel), 'the dates panel shows the chosen settlement');
  expect(!(await side(q)), 'settlement warning at 390 px: no sideways scroll');
  await shotEl(q, '#ofSec_settle', 'b_settle_saturday');
  // warnings never block: the offer goes, with its dates exactly as chosen
  const before = ((await db(q)).property_offers || []).length;
  await q.click('#ofSend'); await q.waitForSelector('#ofDone', { timeout: 5000 }).catch(() => null);
  expect(await q.$('#ofDone'), 'the warnings do not stop sending: ' + ((await q.textContent('#ofErr').catch(() => '')) || ''));
  let d = await db(q); const sent = (d.property_offers || [])[before] || {};
  out.stored = { conds: ((sent.details || {}).conditions || []).map(c => c.key + '=' + c.date), settle: ((sent.details || {}).settlement || {}).date };
  expect(out.stored.conds.join() === 'finance=2027-01-06,lim=2027-01-06' && out.stored.settle === '2027-01-30', 'stored exactly as chosen: ' + JSON.stringify(out.stored));
  out.sentCopy = await q.textContent('#ofDone');
  expect(/LIM \(council report\): Wed, 6 January 2027 \(not a working day\)/.test(out.sentCopy) && /Sat, 30 January 2027/.test(out.sentCopy), "the buyer's copy (What you sent) shows the chosen dates, with no false count");

  process.stderr.write('step 4\n');
  // ── 4. the stop (24 December 2026): the agreement would treat Thursday 31 December as Wednesday 23 December, already passed ──
  const C = await mk(390, 'light', DEC24); const r = C.p;
  await r.goto(BASE); await keepDb(q, r); await r.goto(BASE + '?offer=' + TOKEN); await r.waitForSelector('#ofForm');
  await fillRest(r); await r.click('label:has([data-cond="finance"]) .mark'); await r.fill('#ofdt_finance', '2026-12-31'); await r.waitForTimeout(200);
  out.stop = await r.textContent('[data-cstop="finance"]').catch(() => '');
  expect(out.stop.includes('Finance: Thursday 31 December 2026 is not a working day (Christmas break, 24 December to 5 January). The agreement would treat it as Wednesday 23 December 2026, which has already passed. Please choose Wednesday 6 January 2027 or later.'), 'the stop, in the approved voice: ' + out.stop);
  expect((await r.inputValue('#ofdt_finance')) === '2026-12-31' && !(await r.$('[data-cnw="finance"]')), 'the date stays in the field; the stop, not a warning');
  expect((await r.textContent('[data-ccalc="finance"]')) === 'That is Thu, 31 December 2026.', 'the line under the date names it plainly (no "0 working days")');
  const n0 = ((await db(r)).property_offers || []).length;
  await r.click('#ofSend'); await r.waitForTimeout(400);
  expect(/to fix above/.test(await r.textContent('#ofErr')) && /Please choose Wednesday 6 January 2027 or later/.test(await r.textContent('[data-secerr="conds"]')) && ((await db(r)).property_offers || []).length === n0 && !(await r.$('#ofDone')), 'the stop stops sending, and asks for another date');
  await shotEl(r, '#ofSec_conds', 'c_stop');
  // a later date clears it, and only the treated-as warning is left when that applies
  await r.fill('#ofdt_finance', '2027-01-06'); await r.waitForTimeout(200);
  expect(!(await r.$('[data-cstop="finance"]')) && !(await r.$('[data-cnw="finance"]')), 'a working day: no stop and no warning');

  process.stderr.write('step 5\n');
  // ── 5. Tim's offer view: his own item, in the same strong style ──
  await asAgent(p, await db(q));
  await p.click('#navDash'); await p.waitForTimeout(400); await p.click('tr[data-prop="P1"]'); await p.waitForSelector('#offTile'); await p.click(`[data-offer="${sent.id}"]`); await p.waitForSelector('#ofView');
  out.timLim = await p.textContent('[data-warn="cond_not_working"][data-nwkey="lim"]').catch(() => '');
  expect(out.timLim.includes('LIM: the date is not a working day') && out.timLim.includes('The buyer chose Wednesday 6 January 2027. For the LIM that falls in the Christmas break (24 December to 15 January).')
    && out.timLim.includes('The agreement will say 6 January 2027, exactly as chosen. Under clause 1.3 it would be treated as Wednesday 23 December 2026. The first working day after the break is Monday 18 January 2027.')
    && out.timLim.includes('Check it with the buyer. Nothing has been changed for you.'), "Tim's item for the LIM, in the approved words: " + out.timLim);
  out.timSet = await p.textContent('[data-warn="settle_not_working"]').catch(() => '');
  expect(out.timSet.includes('Settlement: the date is not a working day') && out.timSet.includes('The buyer chose Saturday 30 January 2027. It is a Saturday.') && out.timSet.includes('The first working day after it is Monday 1 February 2027.'), "Tim's item for settlement: " + out.timSet);
  expect(!(await p.$('[data-warn="cond_not_working"][data-nwkey="finance"]')), 'nothing for finance');
  out.timDates = await p.textContent('#ofView .of-dates'); expect(/Wed, 6 January 2027/.test(out.timDates) && /Sat, 30 January 2027/.test(out.timDates), "Tim's dates table shows the chosen dates");
  expect(/LIM \(council report\)Wed, 6 January 2027 \(not a working day\)/.test(out.timDates) && /FinanceWed, 6 January 2027 \(11 working days\)/.test(out.timDates), "Tim's dates table: no false count for the LIM: " + out.timDates);
  out.timSum = await p.textContent('#ofView .of-sum'); expect(/LIM \(council report\): Wed, 6 January 2027 \(not a working day\)/.test(out.timSum) && /Finance: Wed, 6 January 2027 \(11 working days\)/.test(out.timSum), "the offer summary: no false count: " + out.timSum.slice(0, 300));
  expect(!(await side(p)), "Tim's view at 390 px: no sideways scroll");
  await shotEl(p, '[data-warn="cond_not_working"]', 'd_tim_review');

  process.stderr.write('step 6\n');
  // ── 6. dark mode: the warning still reads (light text on the dark accent tint) ──
  const E = await mk(390, 'dark', DEC9); const s = E.p;
  await s.goto(BASE); await keepDb(p, s); await s.goto(BASE + '?offer=' + TOKEN); await s.waitForSelector('#ofForm');
  await s.click('label:has([data-cond="lim"]) .mark'); await s.fill('#ofdt_lim', '2027-01-06'); await s.waitForTimeout(200);
  const dk = await contrast(s); out.darkContrast = dk;
  expect(dk.body >= 4.5 && dk.head >= 4.5, 'dark mode: the warning text and heading read clearly: ' + JSON.stringify(dk));
  expect(!(await side(s)), 'dark, 390 px: no sideways scroll');
  await shotEl(s, '#ofSec_conds', 'a_lim_dark');

  process.stderr.write('step 7\n');
  // ── 7. a date counted FROM a chosen date that is not a working day says what it was counted from (buyer's panel and Tim's view) ──
  const CF = 'Counted from Wednesday 23 December 2026, the date the agreement would treat the LIM date as.';
  const F7 = await mk(390, 'light', DEC9); const f = F7.p;
  await f.goto(BASE); await keepDb(p, f); await f.goto(BASE + '?offer=' + TOKEN); await f.waitForSelector('#ofForm');
  await fillRest(f); await f.click('label:has([data-cond="lim"]) .mark'); await f.fill('#ofdt_lim', '2027-01-15');
  await f.click('input[name="of_settle"][value="relative"] + .mark'); await f.fill('#ofSetDays', '10'); await f.waitForTimeout(200);
  out.cfPanel = await f.textContent('#ofDates');
  expect(/SettlementTue, 19 January 2027/.test(out.cfPanel) && out.cfPanel.includes('10 working days after it goes unconditional' + CF) && !(await f.$('[data-prob="gap"]')), "the buyer's panel: a relative settlement says what it was counted from, no gap stop: " + out.cfPanel);
  await shotEl(f, '#ofSec_dates', 'f_counted_from');
  await f.click('label:has([data-cond="finance"]) .mark'); await f.selectOption('#ofa_finance', 'lim'); await f.fill('#ofd_finance', '2'); await f.fill('#ofdt_lim', '2027-01-12'); await f.waitForTimeout(200);
  out.cfCalc = await f.textContent('[data-ccalc="finance"]'); out.cfPanel2 = await f.textContent('#ofDates');
  expect(out.cfCalc.endsWith('At the latest that is Thu, 7 January 2027, if LIM (council report) takes all its time; sooner if it is met sooner. ' + CF), 'finance after the LIM: the line under it says what it was counted from: ' + out.cfCalc);
  expect(out.cfPanel2.includes('2 working days after LIM (council report) is satisfied or waived' + CF), 'and in the panel');
  const nf = ((await db(f)).property_offers || []).length; await f.click('#ofSend'); await f.waitForSelector('#ofDone', { timeout: 5000 }).catch(() => null);
  const offF = ((await db(f)).property_offers || [])[nf] || {};
  expect((await f.textContent('#ofDone').catch(() => '')).includes(CF), '"What you sent" says it too');
  await asAgent(p, await db(f));
  const offS = (await p.evaluate(() => window.supabase.createClient().rpc('agent_offer_add', { p_property: 'P1', p_offer: { email: 'x@example.com', phone: '021 000 4444', seen_docs: 'yes', sign: 'in_person', price: '600000', kiwisaver: false, related: false, purchasers: [{ first: 'Sam', last: 'Settle' }], conditions: [{ key: 'lim', date: '2027-01-15' }], settlement: { kind: 'relative', days: 10 }, privacy: true } }))).data;
  const timText = async id => { await p.click('#navDash'); await p.waitForTimeout(400); await p.click('tr[data-prop="P1"]'); await p.waitForSelector('#offTile'); await p.click(`[data-offer="${id}"]`); await p.waitForSelector('#ofView'); return p.textContent('#ofView .of-dates'); };
  out.cfTim1 = await timText(offF.id); expect(out.cfTim1.includes('is satisfied or waived)' + CF), "Tim's view: finance after the LIM says what it was counted from: " + out.cfTim1);
  out.cfTim2 = await timText(offS); expect(/SettlementTue, 19 January 2027Counted from Wednesday 23 December 2026/.test(out.cfTim2), "Tim's view: the relative settlement too: " + out.cfTim2);

  await b.close();
  out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
