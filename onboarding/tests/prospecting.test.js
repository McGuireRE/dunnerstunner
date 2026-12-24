// Prospecting: Outreach, with Leads as its other tab (onboarding/PROSPECTING-PLAN.md), against the mock database, with invented people, streets,
// phones and emails only (every name Rb, or the drawing's own). Every screen of the approved drawing: the menu and the two tabs (the last one
// used opens), the batches, walking one (ticks, off again, the rest, couldn't deliver), the same with no signal through a reload, someone
// replied, what happens next (lead, contact, closed, the record already in People), one search over both, checking before printing, results,
// a person's "Do not contact", Home's link, names that try to be code, and a vendor shown nothing. 390 and 1280 px, light and dark, no
// sideways scroll. The database's own rules are proved in tests/outreach-rollback.sql; the mock is held to them by tests/outreach-parity.js.
// Pictures: tests/out/prospecting_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', TIM = 'agent-test@example.com', VENDOR = 'rb-owner@example.com';
const out = {}, errs = [], expect = (c, m) => { if (!c) errs.push(m); };
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const nice = d => new Date(d + 'T12:00:00').toLocaleDateString('en-NZ', Object.assign({ day: 'numeric', month: 'short' }, d.slice(0, 4) === day(0).slice(0, 4) ? {} : { year: 'numeric' }));
fs.mkdirSync(path.join(__dirname, 'out'), { recursive: true });
const FAKE_ONLINE = () => { const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } }); };
const reg = (name, x) => Object.assign({ id: 'reg-' + name.replace(/\W/g, ''), name, source: 'rea', first_seen: day(20), last_seen: day(20), gone_at: null }, x);
const SEED = { properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], licensees: [reg('J Rbagentson')], lawyers: [reg('K Rbstandin', { source: 'nzls' })],
  crm_contacts: [{ id: 'C-PH', kind: 'person', display_name: 'Cee Placeholder', relationship: 'contact', created_at: '2026-01-01T00:00:00Z' }] };
const up = 'uphill side', dn = 'downhill side', S = 'Sample Street';
const B = (batch, name, kind, rows, x) => Object.assign({ format: 'mre.outreach/1', batch, name, kind, suburb: 'Hilltop', printed_on: day(20), rows }, x);
const EVIL = '<img src=x onerror="window.__evil=1">';
const HILL3 = B('hilltop-3', 'Hilltop 3', 'letter', [
  { walk: 1, address: '2 ' + S, side: up, names: 'A and B Rbexample' }, { walk: 2, address: '4 ' + S, side: up, names: 'Cee Placeholder' }, { walk: 3, address: '6 ' + S, side: up, names: 'Dee and Eve Rbinvented', note: 'Gate on the left' },
  { walk: 4, address: '8 ' + S, side: up, names: 'J Rbagentson' }, { walk: 5, address: '1 ' + S, side: dn, names: 'Fay Rbstander' }, { walk: 6, address: '3 ' + S, side: dn, names: 'Gil and Hal Rbmadeup' }, { walk: 7, address: '40 ' + S, side: dn, names: EVIL + ' Rbevil', note: EVIL }]);
const HILL1 = B('hilltop-1', 'Hilltop 1', 'letter', [{ address: '11 ' + S, names: 'Ira Rbexample', history: { delivered_on: day(24), replied_on: day(22), how: 'called', said: 'not_selling', closed_on: day(22) } }, { address: '4 ' + S, names: 'Cee Placeholder', history: { delivered_on: day(300) } }], { printed_on: day(301) });
const SEA = B('seaside-1', 'Seaside 1', 'letter', [{ address: '12 Pretend Road', names: 'J Rbagentson' }, { address: '15 Pretend Road', names: 'K Rbstandin, Lee Rbone and Max Rbtwo' }, { address: '21 Pretend Road', names: 'Lou Rbstopped' }, { address: '19 Pretend Road', names: 'Nia Rbplain' }], { suburb: 'Seaside' });
const VAL = B('valley', 'Valley streets', 'flyer', Array.from({ length: 8 }, (_, i) => ({ address: `${i + 1} Invented Lane` })), { suburb: 'Valley' });
const STOPPED = B('old-stop', 'Rbold batch', 'letter', [{ address: '9 Madeup Avenue', names: 'Lou Rbstopped', history: { delivered_on: day(60), replied_on: day(52), how: 'called', said: 'stop' } }], { suburb: 'Valley', printed_on: day(61) });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.addInitScript(FAKE_ONLINE);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => d.accept());
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 500), shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `prospecting_${n}.png`), fullPage: true });
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const at = p => p.evaluate(() => location.pathname.replace('/portal/', '/')), txt = (p, s) => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => null), all = (p, s) => p.$$eval(s, l => l.map(e => e.textContent.replace(/\s+/g, ' ').trim()));
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const rpc = async (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const open = async (p, to, ms) => { await p.goto(PB + to); await wait(p, ms || 1100); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))), rowAt = async (p, a, batch) => { const D = await db(p), bt = batch && D.outreach_batches.find(x => x.batch_key === batch); return D.outreach_rows.find(r => r.address === a && (!bt || r.batch_id === bt.id)); };
  const load = async p => { await open(p, 'people'); const ids = {}; for (const x of [HILL1, STOPPED, HILL3, SEA, VAL]) { const r = await rpc(p, 'agent_outreach_file', { p_batch: x }); if (r.error || !r.data) { errs.push('filing ' + x.batch + ': ' + JSON.stringify(r.error)); continue; } ids[x.batch] = r.data.batch_id; } return ids; };
  const signal = async (p, on) => { await p.evaluate(o => { if (!o) { localStorage.setItem('fakeOffline', '1'); localStorage.setItem('mockOffline', '1'); window.dispatchEvent(new Event('offline')); } else { localStorage.removeItem('fakeOffline'); localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); } }, on); await wait(p, 300); };
  const li = (p, a) => p.locator('#prR [data-wk]', { has: p.locator(`strong:text-is("${a}")`) }), pressed = (p, a) => li(p, a).locator('.pr-tick').getAttribute('aria-pressed'), count = p => txt(p, '#prCount');
  const tap = async (p, a) => { await li(p, a).locator('[data-tick]').click(); await wait(p, 350); };

  // ── the menu and the two tabs ──
  let X = await mk(390), p = X.p; await signIn(p, TIM, SEED); await open(p, '');
  expect((await all(p, '#pNav a')).join('|') === 'Home|Properties|People|Prospecting|Appraisals', 'the menu\'s Leads is Prospecting');
  await p.click('#pNav a:has-text("Prospecting")'); await wait(p, 900);
  expect((await at(p)) === '/leads' && (await p.isVisible('#ldList')) && (await p.getAttribute('#prTab-leads', 'aria-selected')) === 'true', 'the first time it opens on Leads, shown by its own page');
  expect((await p.getAttribute('#pNav a[data-plink="prospecting"]', 'aria-current')) === 'page' && (await txt(p, '#prTop .pr-title')) === 'Prospecting', 'and lights Prospecting');
  expect(!(await side(p)), 'Leads under its tab: no sideways scroll'); await shot(p, '5_leads_tab_390_light');
  await p.click('#prTab-outreach'); await wait(p, 900); expect((await at(p)) === '/prospecting/outreach' && /No batches yet/.test(await txt(p, '#prEmpty')), 'Outreach has its own address, and says how the first batch comes');
  await open(p, 'leads/new'); expect((await p.getAttribute('#pNav a[data-plink="prospecting"]', 'aria-current')) === 'page' && !(await p.isVisible('#prTop')), '/leads/... still works, lights the same item, without the frame');
  await open(p, 'prospecting'); expect((await at(p)) === '/prospecting/outreach', 'after that, the tab last used on this device: ' + await at(p));
  await p.click('#prTab-leads'); await wait(p, 700); await open(p, 'prospecting'); expect((await at(p)) === '/leads', 'and back to Leads once that was the last'); await open(p, 'prospecting/outreach');

  // ── the batches (screen 1) ──
  let id = await load(p); await open(p, 'prospecting/outreach', 1500);
  out.batches = await p.$$eval('#prBatches li', l => l.map(e => [e.querySelector('strong').textContent, e.querySelector('.pill').textContent, ...[...e.querySelectorAll('.pr-bh.small span')].map(x => x.textContent)].join('/')));
  expect(out.batches.join('|') === 'Valley streets/Ready to walk/Flyer drop, 0 of 8 delivered/|Seaside 1/To check/Letters, 0 of 1 delivered/|Hilltop 3/To check/Letters, 0 of 6 delivered/|Rbold batch/Delivered/Letters, 1 of 1 delivered/1 reply|Hilltop 1/Delivered/Letters, 2 of 2 delivered/1 reply', 'the batches, those to walk first: ' + JSON.stringify(out.batches));
  expect((await all(p, '#prList [data-prkind]')).join('|') === 'All|Letters|Flyer drops|Finished', 'the chips'); await p.click('[data-prkind="flyer"]'); expect((await p.$$('#prBatches li')).length === 1, 'Flyer drops only'); await p.click('[data-prkind="done"]'); expect((await all(p, '#prBatches strong')).join('|') === 'Rbold batch|Hilltop 1', 'Finished only'); await p.click('[data-prkind="all"]');
  expect((await p.isVisible('#prPage a[data-plink="prospecting/reply"]')) && (await p.isVisible('#prTop a[data-plink="leads/new"]')), 'Someone replied is one tap away, and + New');

  // ── check before you print (screen 7) ──
  await open(p, `prospecting/batch/${id['seaside-1']}/check`);
  expect((await txt(p, '#prCheckNote')).startsWith('2 to check before this batch is ready'), 'two to check: ' + await txt(p, '#prCheckNote')); out.check = await all(p, '.pr-chk'); const chk = a => p.locator('.pr-chk', { has: p.locator(`h3:text-is("${a}")`) });
  expect(out.check.some(t => t.includes('J Rbagentson is a real estate agent. Their own home.') && /Leave out ?Send anyway/.test(t)) && !out.check.some(t => /rival|competitor/i.test(t)), 'an agent at home, never called a rival: ' + JSON.stringify(out.check));
  expect(out.check.some(t => t.includes('K Rbstandin is a lawyer, named with two others, so likely a trustee.') && /Leave the lawyer off ?Keep all names/.test(t)), 'a lawyer named with two others');
  expect(out.check.some(t => t.includes(`Lou Rbstopped asked not to be contacted, ${nice(day(52))}, at another address.`) && t.includes('Left out') && t.includes('Different person')), 'someone who asked, at another address, is left out already');
  expect(!(await side(p)), 'check: no sideways scroll'); await shot(p, '7_check_390_light');
  await chk('12 Pretend Road').locator('[data-decide="leave_out"]').click(); await wait(p); await chk('15 Pretend Road').locator('[data-decide="lawyer_off"]').click(); await wait(p);
  expect((await p.isVisible('#prCheckDone')) && (await chk('15 Pretend Road').textContent()).includes('Lee Rbone and Max Rbtwo'), 'both decided: ready, and the lawyer is off the letter');
  await chk('12 Pretend Road').locator('[data-decide="send"]').click(); await wait(p); expect((await rowAt(p, '12 Pretend Road')).send === 'send', 'and he can change his mind before it is delivered'); await chk('12 Pretend Road').locator('[data-decide="leave_out"]').click(); await wait(p);
  await chk('21 Pretend Road').locator('[data-decide="different"]').click(); await wait(p); expect((await rowAt(p, '21 Pretend Road')).send === 'send', 'a different person of the same name is put back');
  await open(p, `prospecting/batch/${id['hilltop-3']}/check`); await p.locator('[data-decide="leave_out"]').click(); await wait(p);

  // ── walking a batch (screen 2) ──
  await open(p, 'prospecting/outreach', 1500); await p.click(`[data-batch="${id['hilltop-3']}"] a`); await wait(p, 900);
  expect((await txt(p, '#prR h1')) === 'Hilltop 3' && (await count(p)) === '0 of 6' && (await all(p, '#prR .pr-lab')).join('|') === 'Sample Street, uphill side|Sample Street, downhill side' && !(await p.isVisible('.pr-l')), 'the batch in walking order, a side of a street at a time: ' + await count(p));
  expect((await all(p, '#prR [data-wk] strong')).join('|') === ['2', '4', '6', '8', '1', '3', '40'].map(n => n + ' ' + S).join('|'), 'every address');
  expect((await li(p, '8 ' + S).textContent()).includes('Left out: a real estate agent lives here') && !(await li(p, '8 ' + S).locator('button').count()), 'the one left out is there, and can\'t be ticked');
  out.tall = await p.$$eval('#prR button.pr-tick', l => Math.min(...l.map(e => e.getBoundingClientRect().height))); expect(out.tall >= 56 && (await p.$eval('#prR button.pr-tick', e => e.getBoundingClientRect().width)) > 280, 'big targets: ' + out.tall);
  await tap(p, '2 ' + S); await tap(p, '4 ' + S); expect((await count(p)) === '2 of 6' && (await pressed(p, '4 ' + S)) === 'true' && (await rowAt(p, '4 ' + S, 'hilltop-3')).delivered_on === day(0), 'two ticks, saved'); await shot(p, '2_walk_390_light');
  await tap(p, '4 ' + S); expect((await pressed(p, '4 ' + S)) === 'false' && !(await rowAt(p, '4 ' + S, 'hilltop-3')).delivered_on, 'a tick comes off'); await tap(p, '4 ' + S);
  await p.click('#prCant'); await li(p, '6 ' + S).locator('[data-tick]').click(); expect((await all(p, '.pr-why .chip')).length === 5, 'why, in one tap'); await p.click('[data-why="Locked gate"]'); await wait(p, 400);
  expect((await li(p, '6 ' + S).textContent()).includes("Couldn't deliver: locked gate") && (await rowAt(p, '6 ' + S)).undelivered === 'Locked gate', 'couldn\'t deliver one, with why');
  await p.click('#prRest'); await wait(p, 500); expect((await count(p)) === '5 of 6' && (await txt(p, '#prRestDone')).startsWith('3 letterboxes marked delivered today.') && !(await rowAt(p, '6 ' + S)).delivered_on, 'the rest in one tap, leaving the one he couldn\'t: ' + await count(p));
  await p.click('#prRestUndo'); await wait(p, 500); expect((await count(p)) === '2 of 6', 'and undone in one tap: ' + await count(p)); expect(!(await p.evaluate(() => window.__evil)), 'a name that is code stays words'); expect(!(await side(p)), 'walking: no sideways scroll');

  // ── no signal: ticks kept, the list there after a reload, sent when it returns ──
  await signal(p, false); await tap(p, '1 ' + S); await tap(p, '3 ' + S); await tap(p, '3 ' + S);
  expect((await count(p)) === '3 of 6' && /3 ticks kept on this phone, waiting for signal/.test(await txt(p, '[data-prkept]')) && (await li(p, '1 ' + S).textContent()).includes('Waiting for signal') && !(await rowAt(p, '1 ' + S)).delivered_on, 'no signal: ticked on the phone, and says so: ' + await txt(p, '[data-prkept]')); await shot(p, '2_walk_no_signal_390_light');
  await p.reload(); await wait(p, 1500); expect((await count(p)) === '3 of 6' && (await pressed(p, '1 ' + S)) === 'true' && (await p.isVisible('#offBar')), 'reloaded with no signal: the batch and the ticks are still there: ' + await count(p));
  await tap(p, '40 ' + S); expect((await count(p)) === '4 of 6', 'and it can still be ticked'); await open(p, 'prospecting/outreach'); expect((await all(p, '#prBatches strong')).includes('Hilltop 3') && (await p.isVisible('#prListKept')), 'the batches are there too');
  await p.click(`[data-batch="${id['valley']}"] a`); await wait(p, 700); expect((await count(p)) === '0 of 8', 'one not opened yet was kept ahead of time'); await tap(p, '1 Invented Lane');
  // the same letter ticked off on the laptop meanwhile: the newest tap wins, whichever is sent first
  const late = await rowAt(p, '1 ' + S); await signal(p, true); await wait(p, 2500);
  const D1 = await db(p), k1 = D1.outreach_events.filter(e => e.row_id === late.id && e.kind === 'delivered' && !e.data.rest); expect(k1.length === 1 && (await rowAt(p, '1 ' + S)).delivered_on === day(0) && (await rowAt(p, '40 ' + S)).delivered_on === day(0) && !(await rowAt(p, '3 ' + S)).delivered_on && (await rowAt(p, '1 Invented Lane')).delivered_on === day(0), 'the signal is back: every tap is saved once, by itself, without a reload');
  expect((await txt(p, '[data-prkept]')) === '' && !(await p.$('#offBar')), 'and nothing says it is waiting: ' + await txt(p, '[data-prkept]'));
  // a send that fails while the phone says it has signal: kept, and sent again; the same key is one tap
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_outreach_mark')); await tap(p, '2 Invented Lane'); expect((await pressed(p, '2 Invented Lane')) === 'true' && /1 tick kept/.test(await txt(p, '[data-prkept]')), 'a send that fails keeps the tick'); await p.evaluate(() => localStorage.removeItem('mockFailRpc')); await p.click('[data-out-send]'); await wait(p, 600); expect((await rowAt(p, '2 Invented Lane')).delivered_on === day(0) && (await txt(p, '[data-prkept]')) === '', 'Send now sends it');
  // left out on the laptop while the phone still showed it: the tick is refused in words, and OK clears it
  const no3 = await rowAt(p, '3 Invented Lane'); await rpc(p, 'agent_outreach_decide', { p_row: no3.id, p: { do: 'leave_out' } }); await wait(p, 60); await tap(p, '3 Invented Lane'); await wait(p, 300);
  expect(/3 Invented Lane: This one is left out/.test(await txt(p, '[data-prkept]') || '') && (await rowAt(p, '3 Invented Lane')).delivered_on === null, 'a tick the database refuses says why: ' + await txt(p, '[data-prkept]')); await p.click('[data-out-ok]'); await wait(p, 300); expect((await txt(p, '[data-prkept]')) === '', 'until he taps OK');

  // ── someone replied (screen 3) and what happens next (screen 4) ──
  await open(p, ''); await p.click('#pLookUp [data-look="reply"] a'); await wait(p, 700); expect((await at(p)) === '/prospecting/reply', 'Someone replied is on Home too'); await p.fill('#prRepQ', '4 samp'); await wait(p, 900);
  out.found = await all(p, '#prRepFound .fs-row'); expect(out.found.length === 3 && out.found[0].includes('4 Sample Street, Hilltop') && out.found[2].includes('40 Sample Street'), '"4 samp" finds number 4 before number 40: ' + JSON.stringify(out.found)); await p.locator('#prRepFound .fs-row', { hasText: 'Hilltop 3' }).first().click(); await wait(p, 300);
  expect((await txt(p, '#prPicked')).includes('Cee Placeholder. Letter delivered today') && (await all(p, '#prRepForm > fieldset:first-of-type .chip')).join('|') === 'Called|Texted|Emailed|In person' && (await all(p, 'label.chip:has(input[name="prSaid"])')).join('|') === 'Open to an offer|Maybe later|Wants an appraisal|Not selling|Letter came back|Do not contact', 'the letter found, how, and what they said: ' + await txt(p, '#prPicked'));
  await p.click('#prRepSave'); await wait(p, 200); expect((await txt(p, '#bn-prRepSave')) === 'Tap what they said first.', 'asks what they said'); await p.check('input[value="offer"]'); await p.fill('#prPhone', '021 000 9001'); await p.fill('#prNote', 'In autumn, after ' + EVIL); await shot(p, '3_someone_replied_390_light');
  await signal(p, false); await p.click('#prRepSave'); await wait(p, 500); expect(/Not saved/.test(await txt(p, '#bn-prRepSave')) && (await p.inputValue('#prNote')).startsWith('In autumn'), 'no signal: nothing typed is lost'); await signal(p, true); await p.click('#prRepSave'); await wait(p, 1200);
  const four = await rowAt(p, '4 ' + S, 'hilltop-3'); expect((await at(p)) === `/prospecting/batch/${id['hilltop-3']}/${four.id}` && four.said === 'offer' && (await db(p)).outreach_events.filter(e => e.row_id === four.id && e.kind === 'reply').length === 1, 'saved once, and on to what happens next');
  out.tl = await all(p, '#prTl li'); expect((await txt(p, '#prRow .pill')) === 'Open to an offer' && /^Today, \d+:\d\d[ap]m ?Called\. Open to an offer\. In autumn, after <img/.test(out.tl[0]) && out.tl.some(t => t.includes('Letter delivered (Hilltop 1)')) && /2 letters/.test(await txt(p, '#prLetters')) && out.tl.some(t => t.includes('Added to Hilltop 3')), 'its whole history, the earlier letter too: ' + JSON.stringify(out.tl));
  expect((await db(p)).leads == null || (await db(p)).leads.length === 0, 'nothing is made by itself: no lead'); expect((await db(p)).properties.length === 0, 'and no property');
  expect((await txt(p, '#prHasPerson')).startsWith('Cee Placeholder is already in People. Use that record?') && (await all(p, '.pr-pick strong')).join('|') === 'Make a lead|Keep as a contact|Close it', 'the record in People is offered, and the three choices'); expect(!(await side(p)) && !(await p.evaluate(() => window.__evil)), 'an address: no sideways scroll, and words stay words'); await shot(p, '4_what_next_390_light');
  await open(p, 'prospecting/outreach'); expect((await txt(p, '#prNext')) === '1 reply needs a next step. 4 Sample Street', 'at the top of Outreach: ' + await txt(p, '#prNext')); await shot(p, '1_outreach_390_light'); await p.click('#prNext a'); await wait(p, 900);
  await p.click('#prGo-lead'); await wait(p, 1300); let D = await db(p), L = D.leads[0]; expect(D.leads.length === 1 && L.contact_id === 'C-PH' && L.came_from === 'Golden Letter, Hilltop 3' && /Open to an offer/.test(L.said) && D.crm_tasks.some(t => t.lead_id === L.id && t.title === 'Call back') && D.properties.length === 1, 'a lead on the record he already had, with where it came from, what they said and a next step'); expect((await p.isVisible('#prIsLead')) && !(await p.$('.pr-pick')), 'and the letter points at it'); await shot(p, '4_made_a_lead_390_light');
  await p.click('#prIsLead a'); await wait(p, 900); expect((await at(p)) === '/leads/' + L.id, 'Open the lead');
  // kept as a contact, with two on the title; then closed, and opened again
  const six = await rowAt(p, '6 ' + S); await open(p, 'prospecting/reply/' + six.id); await p.check('input[value="texted"]'); await p.check('input[value="later"]'); await p.fill('#prPhone', '021 000 9002'); await p.click('#prRepSave'); await wait(p, 1200);
  expect((await all(p, '#prWhichName .chip')).join('|') === 'Dee Rbinvented|Eve Rbinvented', 'who got in touch, of the two on the title'); await p.check('input[name="prName"][value="Eve Rbinvented"]'); await p.click('#prGo-contact'); await wait(p, 900); D = await db(p); const eve = D.crm_contacts.find(c => c.display_name === 'Eve Rbinvented');
  expect(eve && D.leads.length === 1 && D.crm_contact_methods.some(m => m.contact_id === eve.id && /9002/.test(m.value)) && /Eve Rbinvented is in People/.test(await txt(p, '#prIsContact')), 'kept as a contact, with the number, and no lead');
  const one = await rowAt(p, '1 ' + S); await open(p, 'prospecting/reply/' + one.id); await p.check('input[value="in_person"]'); await p.check('input[value="not_selling"]'); await p.click('#prRepSave'); await wait(p, 1100); await p.click('#prGo-close'); await wait(p, 700); expect((await rowAt(p, '1 ' + S)).outcome === 'closed' && (await p.isVisible('#prGo-reopen')), 'closed'); await p.click('#prGo-reopen'); await wait(p, 700); expect(!(await rowAt(p, '1 ' + S)).outcome && (await p.isVisible('#prGo-lead')), 'and opened again'); await p.click('#prGo-close'); await wait(p, 600);
  // later on: appointment, listed
  await p.click('#prLater summary'); await p.click('#later-appointment_run'); await wait(p, 700); expect((await rowAt(p, '1 ' + S)).appointment_run_on === day(0) && (await p.getAttribute('#later-appointment_run', 'aria-pressed')) === 'true', 'an appraisal done is marked'); await p.click('#later-appointment_run'); await wait(p, 700); expect(!(await rowAt(p, '1 ' + S)).appointment_run_on, 'and taken off');
  // do not contact: the person asked, every letter of theirs still to go is left out, and their page says so
  const three = await rowAt(p, '3 ' + S); await open(p, 'prospecting/reply/' + three.id); await p.check('input[value="stop"]'); expect((await p.isVisible('#prWhoBox')) && (await all(p, '#prWho .chip')).join('|') === 'Gil Rbmadeup|Hal Rbmadeup', 'who asked'); await p.uncheck('#prWho input[value="Hal Rbmadeup"]'); await p.click('#prRepSave'); await wait(p, 1100);
  expect((await p.isVisible('[data-stop]')) && !(await p.$('.pr-pick')) && (await rowAt(p, '3 ' + S)).outcome === 'closed', 'do not contact closes it, with nothing next'); await shot(p, '4_do_not_contact_390_light');
  await rpc(p, 'agent_outreach_file', { p_batch: B('hilltop-4', 'Hilltop 4', 'letter', [{ address: '70 Elsewhere Street', names: 'Gil Rbmadeup' }, { address: '71 Elsewhere Street', names: 'Hal Rbmadeup' }]) }); expect((await rowAt(p, '70 Elsewhere Street')).send === 'left_out' && (await rowAt(p, '71 Elsewhere Street')).send === 'send', 'it holds for that person in a later batch at another address, and only for them');
  await rpc(p, 'agent_outreach_stop', { p: { names: 'Cee Placeholder', contact_id: 'C-PH', on: day(52) } }); await open(p, 'people/C-PH', 1500); expect((await txt(p, '#ppStop')) === `Do not contact, asked ${nice(day(52))}`, 'their page in People says so: ' + await txt(p, '#ppStop')); await shot(p, 'person_390_light'); await open(p, 'people/' + eve.id, 1300); expect(!(await p.$('#ppStop')), 'and nobody else\'s does');
  await open(p, `prospecting/batch/${three.batch_id}/${three.id}`); await p.click('[data-lift]'); await wait(p, 200); await p.click('[data-lift]'); await wait(p, 900); expect(!(await p.$('[data-stop]')) && (await rowAt(p, '70 Elsewhere Street')).send === 'send', 'they changed their mind: lifted in two taps, and the later letter is back');

  // ── one search over both (screen 6) ──
  await open(p, 'prospecting/outreach'); await p.fill('#prQ', 'sample street'); await wait(p, 1200); expect((await txt(p, '#prFoundLeads')) === 'Leads, 1' && (await txt(p, '#prFoundOut')) === 'Outreach, 9' && !(await p.isVisible('#main #prPage, main')), 'both, counted, in place of the list: ' + [await txt(p, '#prFoundLeads'), await txt(p, '#prFoundOut')]);
  out.search = await all(p, '#prFound .fs-row'); expect(out.search[0].includes('4 Sample Street') && out.search[0].includes('Open to an offer') && /Cee Placeholder\. Call back/.test(out.search[0]) && out.search.some(t => t.includes("An agent's home. Hilltop 3") && t.includes('Left out')) && out.search.some(t => t.includes(`Ira Rbexample. Hilltop 1, called ${nice(day(22))}`) && t.includes('Not selling')) && out.search.some(t => t.includes('A and B Rbexample. Hilltop 3, today') && t.includes('Delivered')), 'the leads and the letters, each with where it is up to: ' + JSON.stringify(out.search)); expect(!(await side(p)), 'search: no sideways scroll'); await shot(p, '6_search_390_light');
  await p.locator('#prFound .fs-row', { hasText: '11 Sample Street' }).click(); await wait(p, 900); expect(!(await p.isVisible('#prTop')) && (await txt(p, '#prRow h1')) === '11 Sample Street', 'one opens'); await p.goBack(); await wait(p, 900); expect((await p.inputValue('#prQ')) === 'sample street' && (await p.isVisible('#prFoundOut')), 'and Back returns to what it found');
  await p.click('#prClear'); await wait(p, 300); expect((await p.isVisible('#prBatches')) && !(await p.$('#prFoundOut')), 'Clear puts the batches back'); await p.click('#prTab-leads'); await wait(p, 800); await p.fill('#prQ', 'rbexample'); await wait(p, 1100); expect((await txt(p, '#prFoundOut')) === 'Outreach, 2' && !(await p.isVisible('#ldList')), 'the same box on Leads'); await p.fill('#prQ', 'zzzz'); await wait(p, 900); expect(/No letter, flyer or lead matches/.test(await txt(p, '#prNone')), 'nothing found says so'); await p.click('#prClear'); await wait(p, 300); expect(await p.isVisible('#ldList'), 'Leads is back');

  // ── results (screen 8) ──
  await open(p, 'prospecting/results'); out.res = await p.$$eval('#prResTbl tbody tr', l => l.map(e => [...e.children].map(x => x.textContent.trim()).join('/'))); expect(out.res[0] === 'Hilltop 1/2/1/0' && out.res.some(t => t === 'Hilltop 3/4/4/1') && /^All\//.test(out.res[out.res.length - 1]), 'a batch a line, and all: ' + JSON.stringify(out.res)); expect(/repl(y|ies) for every 100 letters\. Tap a batch for appointments, listings and sales\./.test(await txt(p, '#prPer100')), 'replies per 100: ' + await txt(p, '#prPer100'));
  await p.click('[data-resopen]'); expect(/0 appointments, 0 done, 0 listed, 0 sold/.test(await txt(p, '.pr-resmore')), 'a batch opens for the rest'); expect(!(await side(p)), 'results: no sideways scroll'); await shot(p, '8_results_390_light'); await p.click('[data-reskind="flyer"]'); await wait(p, 500); expect((await txt(p, '#prResTbl tbody tr')) === 'Valley streets200', 'flyer drops apart: ' + await txt(p, '#prResTbl tbody tr'));
  // signing out takes the kept batches off the phone
  await p.click('#signOut'); await wait(p, 900); out.kept = await p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-outreach', 1); r.onsuccess = () => { const q = r.result.transaction('kept').objectStore('kept').count(); q.onsuccess = () => res(q.result); }; r.onerror = () => res(-1); })); expect(out.kept === 0, 'signed out: no letters left on the phone: ' + out.kept);

  // ── a vendor, and nobody ──
  await signIn(p, VENDOR); await open(p, 'prospecting/outreach'); expect(!(await p.$('#prPage')) && !(await p.isVisible('#prTop')) && !/Sample Street/.test(await p.evaluate(() => document.body.innerText)), 'a vendor is shown nothing'); const v = await p.evaluate(async () => { const c = window.supabase.createClient(), r = []; for (const f of ['agent_outreach', 'agent_outreach_batch', 'agent_outreach_row', 'agent_outreach_mark', 'agent_outreach_results']) r.push((await c.rpc(f, {})).error.message); for (const t of ['outreach_batches', 'outreach_rows', 'outreach_events', 'outreach_stops']) r.push((await c.from(t).select('*')).data.length); return r; });
  expect(v.slice(0, 5).every(m => m === 'Agent only') && v.slice(5).every(n => n === 0), 'and the database gives them nothing: ' + v); await signIn(p, TIM); expect(/permission denied/.test(await p.evaluate(async () => (await window.supabase.createClient().from('outreach_rows').update({ said: 'offer' }).eq('id', 'x')).error.message)), 'and nobody writes to a table directly'); await X.ctx.close();

  // ── laptop, light and dark, and the phone in the dark ──
  for (const [w, sch] of [[1280, 'light'], [1280, 'dark'], [390, 'dark']]) {
    X = await mk(w, sch); p = X.p; const t = `${w}_${sch}`; await signIn(p, TIM, SEED); id = await load(p); const h3 = id['hilltop-3'], r4 = await rowAt(p, '4 ' + S, 'hilltop-3'); await rpc(p, 'agent_outreach_decide', { p_row: (await rowAt(p, '8 ' + S)).id, p: { do: 'leave_out' } });
    await rpc(p, 'agent_outreach_mark', { p: { ticks: [{ row: (await rowAt(p, '2 ' + S)).id, what: 'delivered', client_key: 'rbtick-0001' }, { row: r4.id, what: 'delivered', client_key: 'rbtick-0002' }] } }); await rpc(p, 'agent_outreach_reply', { p: { row: r4.id, how: 'called', said: 'offer', note: 'In autumn', client_key: 'rbreply-0001' } });
    const pic = async (n, to) => { if (to) await open(p, to, 1500); expect(!(await side(p)), `${n} ${t}: no sideways scroll`); await shot(p, `${n}_${t}`); };
    await pic('1_outreach', 'prospecting/outreach');
    if (w > 900) { expect((await p.isVisible('#prList')) && (await p.isVisible('#prR h1')) && (await p.$eval('#prL, .pr-l', e => e.getBoundingClientRect().right)) < (await p.$eval('#prR', e => e.getBoundingClientRect().left)), t + ': the list on the left, a batch open on the right'); await p.click(`[data-batch="${h3}"] a`); await wait(p, 1200); expect((await txt(p, '#prR h1')) === 'Hilltop 3' && (await p.isVisible('#prList')) && (await p.isVisible('#prTop')) && (await p.getAttribute(`[data-batch="${h3}"] a`, 'class')).includes(' on'), t + ': tapping one opens it beside the list'); await tap(p, '6 ' + S); expect(/3 of 6 delivered/.test(await txt(p, `[data-batch="${h3}"]`)), t + ': a tick moves its line in the list too: ' + await txt(p, `[data-batch="${h3}"]`)); }
    else await open(p, 'prospecting/batch/' + h3);
    await pic('2_walk'); await open(p, 'prospecting/reply'); await p.fill('#prRepQ', '4 samp'); await wait(p, 900); await p.locator('#prRepFound .fs-row').first().click(); await pic('3_someone_replied'); await pic('4_what_next', `prospecting/batch/${h3}/${r4.id}`); await pic('5_leads_tab', 'leads'); await p.fill('#prQ', 'sample street'); await wait(p, 1200); await pic('6_search'); await p.click('#prClear'); await pic('7_check', `prospecting/batch/${id['seaside-1']}/check`); await pic('8_results', 'prospecting/results'); await X.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ out, errs: errs.concat(String(e.stack || e).slice(0, 1500)) }, null, 1)); process.exit(1); });
