// How long an appraisal is valid (Tim, December 2026; onboarding/VALIDITY-PLAN.md; migration 074). When Tim sends one he picks how long
// it is valid: 4 weeks, 6 weeks (chosen to start with, every time), 8 weeks, 3 months or a date, and the page shows the very words the
// vendor will read. The date is sent, sealed with the copy, and the copy is current to the end of that day in New Zealand.
//   Checked here, with the clock moved: the choices and their dates (a month's end; just after midnight here while it is still yesterday
//   by UTC; a computer set to another country's time); a picked date, and the ones refused on the page and by the database, with nothing
//   sent; the last minute of the day and midnight, in summer time and in winter; the notice, its two buttons and the ask; Tim's own view;
//   the line on the vendor's page, Tim's copy, the sent card and the sealed file; an updated version starting again at six weeks, and the
//   newer version check either way; Needs you two weeks before, or half way for a short one; an old copy, unchanged.
//   390 px, light and dark. Invented data only (marked RB, every email at example.com); nothing is sent to anyone.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = []; const asked = [];   // asked: what each "are you sure" said
const expect = (c, m) => { if (!c) errs.push(m); };
const AV = '11111111-aaaa-4aaa-8aaa-0000000000f1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000f1', ADDR = 'RB 7 Validity Road, Rbvale';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const SEED = at => ({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: at, cycle_at: null, created_at: at, updated_at: at }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000f1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: at, updated_at: at }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'RB validity', address: ADDR, prepared_for: 'Robin', prepared_on: at.slice(0, 10), status: 'draft', created_by: TIM, created_at: at, updated_at: at,
    setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] }, sections: [{ type: 'para', text: 'RB thanks for having me through.' }] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] });
const REPORT = 'https://portal.dunnerstunner.co.nz/sales-report/';
const OVER = w => `This appraisal was valid until ${w}. The market moves, so its price estimate is no longer current. Please ask for an updated report before you rely on it.`;

(async () => {
  const b = await chromium.launch();
  const mk = async (scheme, tz) => {
    const ctx = await b.newContext(Object.assign({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }, tz ? { timezoneId: tz } : {})); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => { asked.push(d.message()); d.accept(); });
    return p;
  };
  let p = await mk('light');
  const wait = ms => p.waitForTimeout(ms || 600);
  const at = t => p.clock.setFixedTime(new Date(t));
  const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]);
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const snaps = async () => (await db()).appraisal_snapshots || [];
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const note = id => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent.trim() : ''; }, id);
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const tall = s => p.$$eval(s, l => l.length && Math.min(...l.map(e => Math.round(e.getBoundingClientRect().height))));
  const shot = async (sel, n) => { const el = await p.$(sel); if (!el) return errs.push('no ' + sel + ' to picture for ' + n);
    await el.evaluate(e => { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }); await wait(300); await p.screenshot({ path: path.join(__dirname, 'out', `appraisal_validity_${n}.png`) }); };
  const rpc = (fn, args) => p.evaluate(async ([f, a]) => { const r = await window.supabase.createClient().rpc(f, a); return r.error ? { err: r.error.message } : { data: r.data }; }, [fn, args]);
  const send = (id, extras) => rpc('agent_appraisal_send', Object.assign({ p_id: id, p_recipients: [OWNER], p_subject: 'RB', p_body: 'RB [the appraisal link]' }, extras === undefined ? {} : { p_extras: extras }));
  // Tim starts afresh at a time, on the Send page
  const fresh = async t => { await p.goto(PB); await at(t); await as(TIM, SEED(new Date(t).toISOString())); await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(900); };
  const pick = v => p.click(`#apValid .ichip:has(input[value="${v}"])`);
  const pressSend = async () => { await p.evaluate(() => { const i = document.querySelector('#apRead'); if (!i.checked) i.click(); }); await p.click('#apSendBtn'); await wait(1200); };
  const vendor = async (t, v) => { await at(t); await as(OWNER); await p.goto(OB + '?appraisal=' + AV + (v ? '&v=' + v : '')); await wait(1100); };
  const needs = async t => { await at(t); await as(TIM); await p.goto(PB); await wait(1500); return txt('#pNeeds'); };

  // ── 1. the Send page: six weeks to start with, every choice, and the words they will read ──
  await fresh('2026-12-23T03:00:00Z');   // 4 pm on 23 December here
  expect(await p.$$eval('#apValid label', l => l.map(x => x.textContent.trim() + (x.querySelector('input').checked ? '*' : '')).join('|')) === '4 weeks|6 weeks*|8 weeks|3 months|Pick a date', 'the choices, six weeks chosen');
  expect(await txt('#apValidSays') === 'They will read: Valid until 3 February 2027, subject to availability', 'the very words: ' + await txt('#apValidSays'));
  expect(await p.evaluate(() => { const y = i => document.querySelector(i).getBoundingClientRect().top; return y('#apTo') < y('#apValid') && y('#apValid') < y('#apSub'); }), 'under "Who it goes to", above the email');
  await shot('#apValidH', '1_send_light');
  out.choices = {};
  for (const [v, want] of [['28', '20 January 2027'], ['56', '17 February 2027'], ['3m', '23 March 2027'], ['42', '3 February 2027']]) { await pick(v); out.choices[v] = await txt('#apValidWords');
    expect(out.choices[v] === `Valid until ${want}, subject to availability` && !(await p.isVisible('#apValidDate')), v + ': ' + out.choices[v]); }
  await pick('date');
  out.date = await p.$eval('#apValidDate', e => [e.value, e.min, e.max].join(' '));
  expect(await p.isVisible('#apValidDate') && out.date === '2027-02-03 2026-12-24 2027-12-23', 'Pick a date: starts from the date on show, tomorrow to 12 months away: ' + out.date);
  expect(!(await side()) && (await tall('#apValid .ichip')) >= 44 && (await tall('#apValidDate')) >= 44, 'no sideways scroll at 390 px, every choice a full tap: ' + await tall('#apValid .ichip') + ', ' + await tall('#apValidDate'));

  // ── 2. a date that won't do: said on the page and at the button, nothing sent; the database refuses the same ones itself ──
  for (const [v, say] of [['', 'Choose the date this appraisal is valid until'], ['2026-12-23', 'The valid until date has to be after today. Choose a later date'], ['2026-12-01', 'The valid until date has to be after today. Choose a later date'], ['2027-12-24', 'The valid until date can be at most 12 months away. Choose an earlier date']]) {
    await p.fill('#apValidDate', v); const says = await txt('#apValidSays'); await pressSend();
    expect(says === say + '.' && (await note('apSendBtn')) === say + '.' && !(await snaps()).length, `"${v}" refused on the page: ${says} / ${await note('apSendBtn')}`);
    const r = await send(AV, { validUntil: v }); expect(r.err === say && !(await snaps()).length, `"${v}" refused by the database: ${r.err}`); }
  for (const v of [null, 42, 'soon', '2027-02-30', '2027-2-3', '2027-02-03T00:00:00Z', ' 2027-02-03']) { const r = await send(AV, { validUntil: v });
    expect(r.err === 'Choose the date this appraisal is valid until' && !(await snaps()).length, JSON.stringify(v) + ' refused: ' + (r.err || 'sent')); }
  // refused by the database after the page has let it go: said at the button
  await p.fill('#apValidDate', '2026-12-24'); await at('2026-12-24T03:00:00Z'); await pressSend();
  expect(/The valid until date has to be after today/.test(await note('apSendBtn')) && !(await snaps()).length, 'the page left open to the next day: refused, nothing sent: ' + await note('apSendBtn'));

  // ── 3. a picked date, sent: sealed with the copy, and shown on the sent card, Tim's copy and the sealed file ──
  await at('2026-12-23T03:00:00Z'); await p.fill('#apValidDate', '2027-01-15');
  expect(await txt('#apValidWords') === 'Valid until 15 January 2027, subject to availability', 'the picked date in words');
  await pressSend(); let S = (await snaps())[0];
  expect(S && S.version === 1 && S.content.valid_until === '2027-01-15', 'the date Tim saw is the date sealed: ' + (S && S.content.valid_until) + ' ' + await note('apSendBtn'));
  if (!S) throw new Error('not sent');
  expect(asked[asked.length - 1] === `Send it to ${OWNER} now? Valid until 15 January 2027, subject to availability. Once it's sent, this copy can't change.`, 'the last question repeats the date: ' + asked[asked.length - 1]);
  const LINE = 'Valid until 15 January 2027, subject to availability';
  await p.goto(PB + 'appraisals/' + AV); await wait(900);
  expect((await txt('#apSent .apv-valid')) === LINE && !(await p.$('#apvExpired')), 'the sent card says how long it is valid: ' + await txt('#apSent .apv-valid'));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(1100);
  expect((await txt('#apvCopy .apv-valid')) === LINE, 'Tim\'s copy says it too'); await p.click('#apvSealCheck'); await wait(700);
  expect(/^The seal matches/.test(await note('apvSealCheck')), 'the seal matches: ' + await note('apvSealCheck'));
  const download = async () => { const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#apvSealDown')]); return fs.readFileSync(await dl.path(), 'utf8'); };
  let file = await download();
  expect(file.includes(`<p class="small apv-valid"><strong>${LINE}</strong></p>`) && file.includes('The price estimate was for the date it was sealed.</p>') && !/three months/.test(file) && /"valid_until":\s*"2027-01-15"/.test(file), 'the sealed file: the line, the sealed date, no three months');

  // ── 4. their page: current to the last minute of the day here, out of date from midnight ──
  await vendor('2027-01-15T10:59:00Z');
  expect((await txt('.apv-valid')) === LINE && !(await p.$('#apvExpired')) && !!(await p.$('#apvDoc')), '11.59 pm on the day: still current, the line on their page');
  expect(await p.evaluate(() => { const v = document.querySelector('.apv-valid'); return !v.closest('.no-print') && v.getBoundingClientRect().top < document.querySelector('#apvDoc').getBoundingClientRect().top; }), 'at the top, and it prints');
  let r = await rpc('vendor_appraisal_ask_update', { p_snapshot: S.id }); expect(r.err === 'This appraisal is still current', 'no asking while it is current: ' + r.err);
  await vendor('2027-01-15T11:00:00Z'); await shot('#apvExpired', '2_expired_light');
  const bar = async () => ({ words: await txt('#apvExpired p'), btns: await p.$$eval('#apvExpired .toolbar > *', l => l.map(x => x.textContent.trim())) });
  out.bar = await bar();
  expect(out.bar.words === OVER('15 January 2027') && out.bar.btns.join('|') === 'Ask for an updated report|See the Dunedin sales report', 'midnight: the notice and its two buttons: ' + JSON.stringify(out.bar));
  expect(!(await p.$('.apv-valid')), 'out of date: the "Valid until" line is gone, the notice says it');
  expect(await p.$eval('#apvSalesReport', (a, u) => a.href === u && a.target === '_blank' && /noopener/.test(a.rel), REPORT), 'the sales report opens beside it, at its own address');
  expect(/RB thanks for having me through/.test(await txt('#apvDoc')) && !(await side()) && (await tall('#apvExpired .btn')) >= 44, 'the appraisal still reads underneath; no sideways scroll; both a full tap: ' + await tall('#apvExpired .btn'));
  await p.click('#apvAskUpdate'); await wait(1000);
  const mail = (await p.evaluate(() => JSON.parse(localStorage.getItem('apMail') || '[]'))).filter(m => /update_asked/.test(m.kind || ''));
  expect(/Tim has been asked/.test(await txt('#apvAskUpdate')) && ((await db()).appraisal_events || []).filter(e => e.kind === 'update_asked').length === 1 && mail.length === 1 && mail[0].to === 'tim', 'asked once, Tim told once');
  await p.goto(OB + '?appraisal=' + AV); await wait(1100); expect(await p.$eval('#apvAskUpdate', e => e.disabled) && !!(await p.$('#apvSalesReport')), 'next time: "Tim has been asked", the sales report still there');
  // Tim's own view: the words, no buttons
  await as(TIM);
  for (const [u, n] of [['', 'the appraisal page'], ['/copy', 'his copy']]) { await p.goto(PB + 'appraisals/' + AV + u); await wait(1000); const x = await bar(); expect(x.words === OVER('15 January 2027') && !x.btns.length, n + ': the words, no buttons: ' + JSON.stringify(x)); if (u) expect(!(await p.$('#apvCopy > .apv-valid')), n + ': the line is gone once out of date'); }
  file = await download(); expect(file.includes(LINE) && !/id="apvExpired"/.test(file), 'the sealed file, saved after the day: the line, never the notice');

  // ── 5. an updated version starts again at six weeks; the older link then points to it while it is current ──
  r = await rpc('agent_appraisal_new_version', { p_id: AV }); const AV2 = r.data && (r.data.appraisal_id || r.data.id); expect(!!AV2, 'an updated version: ' + JSON.stringify(r));
  await p.goto(PB + 'appraisals/' + AV2 + '/send'); await wait(1000);   // the clock: 16 January here
  expect(await p.isChecked('[name=apValid][value="42"]') && (await txt('#apValidWords')) === 'Valid until 27 February 2027, subject to availability', 'an updated version starts at six weeks again, not at the last date: ' + await txt('#apValidWords'));
  await pressSend(); const S2 = (await snaps()).find(s => s.version === 2); expect(S2 && S2.content.valid_until === '2027-02-27', 'version 2 sealed with it: ' + (S2 && S2.content.valid_until) + await note('apSendBtn'));
  await p.goto(PB + 'appraisals/' + AV2); await wait(900);
  expect((await p.$$eval('#apSent .apv-valid', l => l.map(x => x.textContent.trim()))).join('|') === 'Valid until 27 February 2027, subject to availability|' + LINE, 'the sent card: each version\'s own date');
  await vendor('2027-02-27T10:59:00Z', 1); let x = await bar();
  expect(x.words === 'This appraisal was valid until 15 January 2027. The market moves, so its price estimate is no longer current. There\'s a newer version, which is current.' && x.btns.join() === 'Open the newest version' && !(await p.$('.apv-valid')), 'version 1, version 2 current to its last minute: ' + JSON.stringify(x));
  await vendor('2027-02-27T11:00:00Z', 1); x = await bar();
  expect(x.words === OVER('15 January 2027') && x.btns.length === 2 && !(await p.$('.apv-valid')), 'version 2 out of date too: the ask again on version 1: ' + JSON.stringify(x));

  // ── 6. Needs you: two weeks before, half way for a short one; gone past ──
  const ITEM = w => `Appraisal for ${ADDR} ${w}`;
  // version 2: valid until 27 February (over at 11:00 UTC), so two weeks before is 13 February, 11:00 UTC
  expect(!/Appraisal for RB 7/.test(await needs('2027-02-13T10:59:00Z')), 'six weeks: nothing yet a minute before two weeks out');
  let n = await needs('2027-02-13T11:01:00Z'); out.needs = n.slice(0, 200);
  expect(n.includes(ITEM('expires 27 February 2027')) && n.includes('Its price estimate is out of date after that day. Send an updated version.') && !/three months/.test(n), 'from two weeks before: ' + n);
  expect((await needs('2027-02-27T10:59:00Z')).includes(ITEM('expires 27 February 2027')) && (await needs('2027-02-27T11:00:00Z')).includes(ITEM('expired 27 February 2027')), 'expires to the end of the day, then expired');
  // a week long: sent 1 February 2027, 11:00 UTC, over 9 February, 11:00 UTC: half way is 5 February, 11:00 UTC
  await fresh('2027-02-01T11:00:00Z'); r = await send(AV, { validUntil: '2027-02-09' }); expect(!r.err, 'a week sent: ' + r.err);
  expect(!/Appraisal for RB 7/.test(await needs('2027-02-05T10:59:00Z')) && (await needs('2027-02-05T11:01:00Z')).includes(ITEM('expires 9 February 2027')), 'a short one: only once half its time has gone');

  // ── 7. winter, a month's end, and whose day it is ──
  await fresh('2026-06-10T13:00:00Z');   // 1 am on 11 June here, still 10 June by UTC
  expect(await txt('#apValidWords') === 'Valid until 23 July 2026, subject to availability', 'counted from the day here, not by UTC: ' + await txt('#apValidWords'));
  await pressSend(); S = (await snaps())[0]; expect(S && S.content.valid_until === '2026-07-23', 'sent in winter');
  await vendor('2026-07-23T11:59:00Z'); expect(!(await p.$('#apvExpired')), 'winter: 11.59 pm, current');
  await vendor('2026-07-23T12:00:00Z'); expect((await bar()).words === OVER('23 July 2026'), 'winter: midnight, out of date');
  await fresh('2026-11-30T03:00:00Z'); await pick('3m'); expect(await txt('#apValidWords') === 'Valid until 28 February 2027, subject to availability', 'three months from 30 November: 28 February');
  // sent with no date at all (another way in, or the page before 074): six weeks, whatever else is slipped in
  r = await send(AV, { valid_until: '2027-11-01' }); S = (await snaps())[0]; expect(!r.err && S.content.valid_until === '2027-01-11', 'no date sent: six weeks: ' + (r.err || S.content.valid_until));

  // ── 8. an old copy (sent before 074): three months, as it was, with the same two buttons; no line ──
  await fresh('2026-11-30T03:00:00Z'); await p.evaluate(() => localStorage.setItem('mockApOld', '1')); r = await send(AV); S = (await snaps())[0];
  expect(!r.err && !('valid_until' in S.content), 'an old copy'); await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(1000);
  file = await download(); expect(!(await p.$('.apv-valid')) && !/Valid until/.test(file) && file.includes('; an appraisal is current for three months from then.'), 'an old copy: no line, its file as before');
  await vendor('2027-02-28T02:59:00Z'); expect(!(await p.$('#apvExpired')) && !(await p.$('.apv-valid')), 'an old copy: current to three months');
  await vendor('2027-02-28T03:00:00Z'); x = await bar();
  expect(x.words === 'This appraisal was prepared on 30 November 2026. Its price estimate was for that date and is no longer current, as the market moves. Please ask for an updated report before you rely on it.' && x.btns.length === 2, 'then its own words, the same buttons: ' + JSON.stringify(x));
  expect(!/Appraisal for RB 7/.test(await needs('2027-02-14T02:59:00Z')), 'an old copy: nothing before two weeks'); n = await needs('2027-02-14T03:01:00Z');
  expect(n.includes(ITEM('expires 28 February 2027')) && n.includes('Its price estimate is three months old then.'), 'an old copy on Needs you, as before: ' + n);

  // ── 9. dark, and a computer on another country's time: the same dates ──
  await p.context().close(); p = await mk('dark', 'America/Los_Angeles');
  await fresh('2026-12-23T03:00:00Z'); expect(await txt('#apValidWords') === 'Valid until 3 February 2027, subject to availability', 'overseas: the same date: ' + await txt('#apValidWords'));
  await pick('date'); await shot('#apValidH', '3_send_dark'); expect(!(await side()), 'dark: no sideways scroll');
  expect(await p.$eval('#apValidDate', e => e.value + ' ' + e.min) === '2027-02-03 2026-12-24', 'overseas: the picker too'); await pressSend(); S = (await snaps())[0];
  expect(S && S.content.valid_until === '2027-02-03', 'overseas: the date sent');
  await vendor('2027-02-03T10:59:00Z'); expect(!(await p.$('#apvExpired')) && (await txt('.apv-valid')) === 'Valid until 3 February 2027, subject to availability', 'overseas: current to the end of the day here'); await shot('.apv-valid', '4_line_dark');
  await vendor('2027-02-03T11:00:00Z'); await shot('#apvExpired', '5_expired_dark'); expect((await bar()).words === OVER('3 February 2027') && !(await p.$('.apv-valid')) && !(await side()), 'overseas and dark: out of date from midnight here');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat('crash: ' + (e.stack || e.message)) }), null, 1)); process.exit(1); });
