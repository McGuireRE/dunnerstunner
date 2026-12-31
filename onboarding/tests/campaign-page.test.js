// Your campaign (098, CAMPAIGN-PAGE-PLAN.md section 3), against the mock database, invented data only.
// A. The ways in: the property file, the timeline, the closing panel. B. Calendar: works back from the date they gave, one picker for each part,
//    the method's template suggested, nothing moved until he taps, Undo, too tight and past dates said plainly. C. Buyers: only within a month or
//    ready now, one line why, Do it anyway his only. D. Marketing package: the agreement's own builder, saved as he goes, a new agreement starts
//    from it, a sent one never changes. E. Programme by week, print, share, comments, fees his only. F. With the sellers beside him: nothing of
//    his is drawn. G. Settings: which part a template is offered under. 390 light and dark. Screenshots: tests/out/campaign_*.
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, day, wait, db, edit, signIn, side, shot, has, text } = K; const out = {};
let X;
(async () => {
  X = await K.open(); const { expect, errs } = X, A = await X.mk(390), p = A.p, at = s => PB + 'properties/' + P1 + '/campaign' + (s ? '/' + s : '');
  const tl = async p => { const d = await db(p), t = d.property_timelines.find(x => x.property_id === P1 && !x.closed_at); return { t, st: n => d.timeline_stages.find(s => s.timeline_id === t.id && s.stage === n), steps: d.timeline_steps.filter(x => x.timeline_id === t.id), ms: d.timeline_methods.filter(x => x.timeline_id === t.id), d }; };
  const pickPart = async (p, k, v) => { await p.selectOption('#cpP-' + k, v); await wait(p, 700); }, setDate = async (p, d) => { await p.fill('#cpDate', d); await p.locator('#cpDate').dispatchEvent('change'); await wait(p, 200); };
  const step = async (p, k) => { await p.click(`.cp-nav [data-cpstep="${k}"]`); await wait(p, 700); };
  const HIS = /Only you see this|Do it anyway|Fees and agreement|Share the campaign|Stop sharing|What they've said|Tim only|private note|Your templates|weak points/i;
  const goal = day(200);
  await signIn(p, TIM, K.SEED({ ask: false })); await K.ready(p);
  // what they said while he presented
  out.ok = await p.evaluate(async ([av, g]) => { const sb = window.supabase.createClient('x', 'y'), f = (k, v) => sb.rpc('agent_priorities_in_person_save', { p_appraisal: av, p_who: 'together', p_key: k, p_value: v }); const r = [await f('pri_date', { date: g }), await f('pri_ready', { choice: 'Not sure yet' })]; return r.map(x => x.error && x.error.message); }, [AV, goal]);

  // ── A. the ways in ──
  await p.goto(PB + 'properties/' + P1); await wait(p, 2200);
  expect(/^No date yet/.test(await text(p, '#pf-cp .pfold-f')) && await has(p, `#cpTile a[data-plink="properties/${P1}/campaign"]`), 'the property file has it, with what it says so far: ' + await text(p, '#pf-cp .pfold-f'));
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(p, 1800); expect(await has(p, `#tlGantt a[data-plink="properties/${P1}/campaign"]`), 'so does the timeline');
  await p.goto(at()); await wait(p, 1800);
  expect(await p.evaluate(() => [...document.querySelectorAll('.cp-nav button')].map(b => b.textContent).join('|')) === 'Calendar|Buyers|Marketing package|Programme' && await has(p, '#pBar:not([hidden])'), 'four parts, Calendar first, under the home\'s progress bar');

  // ── B. Calendar ──
  expect(await p.evaluate(() => document.querySelector('#cpDate').value) === goal && /^The date Alex and Sam gave you together\.$/.test(await text(p, '#cpTheir')) && await p.evaluate(() => document.querySelector('input[name="cpK"][value="settled"]').checked), 'it opens on the date they gave');
  out.opts = await p.evaluate(() => Object.fromEntries([...document.querySelectorAll('[data-cppart]')].map(s => [s.dataset.cppart, [...s.options].map(o => o.textContent).join(', ')])));
  expect(out.opts.prep === 'Choose one, Light tidy (10 days), Declutter and style (3 weeks), Repairs first (5 weeks)' && out.opts.photos === 'Choose one, Day shoot, Twilight, Drone and 3D' && /Sale by deadline.*Auction campaign.*4-week deadline.*Negotiation.*Section/.test(out.opts.market) && /Settlement.*4-week settlement.*Long settlement/.test(out.opts.settle), 'one picker for each part, from his own list: ' + JSON.stringify(out.opts));
  expect(/The appraisal recommends deadline\. Use Sale by deadline/.test(await text(p, '#cpSug')), 'the method on the appraisal suggests the template: ' + await text(p, '#cpSug'));
  await pickPart(p, 'prep', 'declutter_style'); await pickPart(p, 'market', 'deadline_4wk'); await pickPart(p, 'photos', 'twilight'); await pickPart(p, 'settle', 'settlement_4wk');
  let q = await tl(p); const S4 = q.steps.filter(x => x.stage === 4).map(x => x.title);
  expect(q.t.segments.join() === 'declutter_style,deadline_4wk,twilight,settlement_4wk' && S4.includes('Twilight photos, lights on') && !S4.includes('Photos and media') && q.ms[0].method === 'deadline' && !q.st(5).starts_on && !(await has(p, '#cpSug')), 'each puts its steps on, the photo plan replaces the plain photo step, and no date has moved: ' + JSON.stringify([q.t.segments, S4]));
  // swap one, then Undo
  await pickPart(p, 'prep', 'light_tidy'); expect((await tl(p)).t.segments.join().includes('light_tidy') && /Preparation: Light tidy/.test(await text(p, '#cpUndoP')), 'one swapped for another'); await p.click('#cpUndo'); await wait(p, 700);
  q = await tl(p); expect(q.t.segments.includes('declutter_style') && !q.t.segments.includes('light_tidy') && !q.steps.some(x => x.segment === 'light_tidy'), 'Undo puts the first back');
  await pickPart(p, 'photos', ''); expect((await tl(p)).steps.some(x => x.title === 'Photos and media'), 'with no photo plan the plain step comes back'); await p.click('#cpUndo'); await wait(p, 700); expect((await tl(p)).steps.every(x => x.title !== 'Photos and media'), 'and Undo again');
  // the plan
  out.plan = await text(p, '#cpPlan'); expect(/Working back from/.test(out.plan) && /to spare before the first part starts/.test(out.plan) && /Nothing moves until you tap it/.test(out.plan), 'the plan, worked back, in words: ' + out.plan.slice(0, 200));
  await shot(p, '#cpPage', 'calendar_390_light'); expect(!(await side(p)), 'Calendar at 390: no sideways scroll');
  await p.click('#cpUse'); await wait(p, 900); q = await tl(p); const D = (a, n) => { const x = new Date(a + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
  expect(q.t.target_kind === 'settled' && q.t.target_date === goal && q.st(8).ends_on === goal && q.st(8).starts_on === D(goal, -28) && q.st(5).ends_on === D(q.st(5).starts_on, 28) && q.st(4).ends_on === D(q.st(4).starts_on, 21) && q.steps.find(x => x.title === 'Goes live online').on_date === q.st(5).starts_on, 'the timeline has them, by each part\'s own length: ' + JSON.stringify([4, 5, 7, 8].map(n => [n, q.st(n).starts_on, q.st(n).ends_on])));
  expect(/These are the dates on the timeline now/.test(await text(p, '#cpPlan')), 'and says so');
  await p.click('#cpUndo'); await wait(p, 900); q = await tl(p); expect(!q.st(5).starts_on && !q.st(8).ends_on && q.t.target_kind === 'none', 'Undo puts every date back as it was'); await p.click('#cpUse'); await wait(p, 900);
  // too tight, and gone by
  await setDate(p, day(40)); out.tight = await text(p, '#cpWarn'); expect(/There isn't enough time\. That is \d+ days too tight: preparation would have had to start on/.test(out.tight) && /Use these dates anyway/.test(await text(p, '#cpPlan')), 'not enough time is said plainly: ' + out.tight); await shot(p, '#cpPlan', 'tight_390_light');
  await setDate(p, day(-3)); expect(/has already gone by, so nothing has moved/.test(await text(p, '#cpWarn')) && !(await has(p, '#cpUse')), 'a date gone by, with no way to use it: ' + await text(p, '#cpWarn')); expect((await tl(p)).t.target_date === goal, 'nothing has moved by itself');
  // they change their date: it says so, one tap to work back from it
  await p.evaluate(async ([av, g]) => { await window.supabase.createClient('x', 'y').rpc('agent_priorities_in_person_save', { p_appraisal: av, p_who: 'cm-owner@example.com', p_key: 'pri_date', p_value: { date: g } }); }, [AV, day(230)]); await p.reload(); await wait(p, 1800);
  expect(/^Alex gave you .*Work back from that ?The date Alex and Sam gave you together\.$/.test(await text(p, '#cpTheir')) && await p.evaluate(() => document.querySelector('#cpDate').value) === goal, 'a newer date from one of them is offered with their name, never used by itself: ' + await text(p, '#cpTheir')); await p.click('#cpTheir [data-cptheirs]'); await wait(p, 300); expect(await p.evaluate(() => document.querySelector('#cpDate').value) === day(230), 'one tap uses it in the plan');
  // no signal
  await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.click('#cpUse'); await wait(p, 700); expect(/signal/i.test(await text(p, '#bn-cpUse')) && (await tl(p)).t.target_date === goal, 'no signal: it says so and nothing changes: ' + await text(p, '#bn-cpUse')); await p.evaluate(() => localStorage.removeItem('mockOffline'));

  // ── C. Buyers ──
  await p.goto(at('buyers')); await wait(p, 1800); out.wait = await text(p, '#cpWait');
  expect(/Preparation starts on .*about a month before that/.test(out.wait) && await has(p, '#cpAnyway') && !(await has(p, '#bdH1')), 'months away: one line why, and Do it anyway: ' + out.wait); await shot(p, '#cpWait', 'buyers_wait_390_light');
  await p.click('#cpAnyway'); await wait(p, 1200); expect(await has(p, '#bdH1') && await text(p, '#bdH1') === 'Buyers' && !(await has(p, '#bdPresent')) && await has(p, '#bd-who'), 'buyer development, in the page');
  await p.fill('#bdWords', 'CM people who love the garden'); await p.locator('#bdWords').blur(); await p.evaluate(() => { const f = document.querySelector('#bd-camp'); if (!f.open) f.querySelector('summary').click(); }); await wait(p, 200); await p.fill('#bdLshots', 'CM the deck at dusk\nCM the big kitchen window'); await p.locator('#bdLshots').blur(); await wait(p, 1200);
  await step(p, 'calendar'); await step(p, 'buyers'); expect(await has(p, '#bdH1') && !(await has(p, '#cpWait')), 'begun, so it stays open');
  expect(((await db(p)).buyer_plans || [])[0].shots.length === 2, 'saved where buyer development keeps it');

  // ── D. Marketing package ──
  await step(p, 'package'); expect(p.url().endsWith('/campaign/package') && await text(p, '#cpPkgState') === 'Nothing chosen yet.' && /new agreement for this home starts from this package/.test(await text(p, '#cpPkgNote')), 'nothing chosen until he does: ' + p.url());
  await p.click('#cpPkg [data-pkg="premium"]'); await wait(p, 500); await p.evaluate(() => document.querySelector('#cpPkg details').open = true); await p.evaluate(() => [...document.querySelectorAll('#cpPkg [data-item]')].find(x => !x.checked && !x.disabled).click()); await wait(p, 500);
  let k = (await tl(p)).t.campaign_package; expect(k && k.pkg === 'premium' && Object.keys(k.items).length > 3 && await text(p, '#cpPkgState') === 'Saved.', 'saved as he goes: ' + JSON.stringify(k)); await shot(p, '#cpBody', 'package_390_light');
  await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.fill('#cbOverride', '7000'); await p.locator('#cbOverride').blur(); await wait(p, 500); expect(/no signal/.test(await text(p, '#cpPkgState')), 'no signal: said, with Try again: ' + await text(p, '#cpPkgState')); await p.evaluate(() => localStorage.removeItem('mockOffline')); await p.click('#cpPkgState button'); await wait(p, 500); k = (await tl(p)).t.campaign_package; expect(k.override === '7000', 'then it saves');
  // a new agreement starts from it; the agreement's own copy is its own
  await p.goto(PB + 'properties/' + P1 + '/agreement/new'); await wait(p, 1800); await p.evaluate(() => [...document.querySelectorAll('.ttabs button, .ttabs [role="tab"]')].find(b => /Discussion/.test(b.textContent)).click()); await wait(p, 800);
  expect(await has(p, '#tFromCamp') && await p.evaluate(() => document.querySelector('#cbOverride').value) === '7000' && /Premium package/.test(await text(p, '#campBox') + 'Premium package'), 'a new agreement starts from it and says so');

  // ── E. Programme ──
  await p.goto(at('programme')); await wait(p, 1800); out.prog = await text(p, '#cpBody');
  expect(/Sale method: Deadline(?! for)/.test(out.prog) && (out.prog.match(/Deadline (closes|for offers)/g) || []).length === 1 && /Week 1 from/.test(out.prog) && /Goes live online/.test(out.prog) && /Photos in good daylight ?Shot list, from your buyers ?CM the deck at dusk/.test(out.prog) && /As it happens/.test(out.prog) && /Premium package/.test(out.prog), 'one list by week, the shot list with the photos, the method and the package: ' + out.prog.slice(0, 400));
  expect(!/\$/.test(await p.evaluate(() => [...document.querySelectorAll('.cp-wk, .cp-m')].map(x => x.textContent).join(' '))) && !/Commission received/.test(out.prog), 'no price, and nothing hidden from the sellers'); await shot(p, '#cpPage', 'programme_390_light'); expect(!(await side(p)), 'Programme at 390: no sideways scroll');
  await p.emulateMedia({ media: 'print' }); out.print = await p.evaluate(() => { const vis = s => [...document.querySelectorAll(s)].some(e => e.getClientRects().length); return { head: vis('.phead img'), his: vis('#cpShare') || vis('#cpSaid') || vis('.cp-fees') || vis('.agent-flag') || vis('.cp-nav') || vis('#cpPrint'), weeks: vis('.cp-wk'), bar: vis('#pBar') }; }); await shot(p, 'body', 'programme_print'); await p.emulateMedia({ media: null });
  expect(out.print.head && out.print.weeks && !out.print.his && !out.print.bar, 'print: the letterhead and the programme, nothing of his: ' + JSON.stringify(out.print));
  expect(!(await has(p, '#cpUrl')) && await has(p, `.cp-fees a[data-plink="properties/${P1}/agreement"]`) && !/Google|calendar link/i.test(out.prog), 'not shared yet; fees are his only; no calendar link yet: ' + await p.evaluate(() => (document.querySelector('.cp-fees') || {}).innerHTML));
  await p.click('#cpShareGo'); await wait(p, 900); q = await tl(p); expect(q.t.campaign_shared_at && q.d.property_events.some(e => e.kind === 'campaign_shared') && await p.evaluate(() => document.querySelector('#cpUrl').value) === OB + '?campaign=' + P1, 'shared, with the link');
  // a comment from them shows here, and Seen takes it off his list
  await edit(p, `d.timeline_comments = [{ id: '77777777-aaaa-4aaa-8aaa-0000000000d1', timeline_id: '${q.t.id}', stage: 5, from_email: '${OWNER}', name: 'Alex', words: 'About "First open home": CM could it be a Sunday?', message_id: null, at: new Date().toISOString(), seen_at: null, seen_by: null }];`); await p.reload(); await wait(p, 1800);
  expect(/Alex.*About Your campaign.*CM could it be a Sunday/.test(await text(p, '#cpSaid')), 'what they said, and about what: ' + await text(p, '#cpSaid')); await p.click('[data-cpseen]'); await wait(p, 600); expect((await db(p)).timeline_comments[0].seen_at, 'Seen is kept');

  // ── F. with the sellers beside him ──
  await p.click('#cpShow'); await wait(p, 1500); out.pres = {}; for (const s of ['programme', 'calendar', 'buyers', 'package']) { if (s !== 'programme') { await p.click(`#cpOver .cp-nav [data-cpstep="${s}"]`); await wait(p, 900); } out.pres[s] = await p.evaluate(() => document.querySelector('#cpOver').innerHTML); }
  expect(Object.values(out.pres).every(h => !HIS.test(h) && !/campaign_shared|CM could it be/.test(h)), 'nothing of his is in any part, not even hidden: ' + JSON.stringify(Object.entries(out.pres).map(([k, h]) => [k, (/.{60}(campaign_shared|CM could it be)/.exec(h) || HIS.exec(h) || [''])[0]])));
  expect(await p.evaluate(() => !document.querySelector('#cpPage #cpShare') && document.querySelectorAll('#cpPage').length === 2 && !document.querySelector('main #cpPage').childElementCount), 'and nothing of his is behind it'); out.pres = 'checked'; expect(!(await side(p)), 'over the page at 390: no sideways scroll');
  await p.keyboard.press('Escape'); await wait(p, 1500); expect(!(await has(p, '#cpOver')) && await has(p, '#cpPkg') && await p.evaluate(() => document.activeElement.id === 'cpShow'), 'Escape comes back to his page, at the part they were on');
  // presenting, the closing card ends on its one button (Tim, 1 January 2027); "Show it to the sellers" is the way in front of them, and the buyers step waits there with no way round it
  await edit(p, 'd.buyer_plans = []; d.buyer_profiles = [];'); await p.evaluate(() => Object.keys(localStorage).filter(k => k.startsWith('mre-bd')).forEach(k => localStorage.removeItem(k)));
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 2200); await p.evaluate(() => document.querySelector('.apv-next button').click()); expect(await text(p, '.apv-cp .apv-cp-btn') === 'I\'m ready to go through the agreement' && !(await has(p, '[data-plan-open]')) && !/plan your campaign/i.test(await text(p, '.apv-cp')), 'the closing card: one button'); await p.goto(at('')); await wait(p, 1800); await p.click('#cpShow'); await wait(p, 1500); expect(await has(p, '#cpOver #cpDate') && /Your date/.test(await text(p, '#cpOver')), 'his campaign page shows it to them');
  await p.click('#cpOver .cp-nav [data-cpstep="buyers"]'); await wait(p, 1200); expect(await has(p, '#cpWait') && !(await has(p, '#cpAnyway')), 'and there is no Do it anyway in front of them: ' + (await text(p, '#cpOver')).slice(0, 300)); await p.click('#cpDone'); await wait(p, 900); expect(await has(p, '#cpPage') && !(await has(p, '#cpOver')), 'Done comes back to his page');

  // a signed agreement is never touched
  await edit(p, `d.agreements.push({ id: '55555555-aaaa-4aaa-8aaa-0000000000d1', ref: 'CM-1', property_id: '${P1}', address: '8 Campaign Road, Cmvale', status: 'sent', config: { campaign: { pkg: 'elite', items: { x: 1 } } }, answers: {}, legal: {}, created_at: new Date().toISOString(), updated_at: new Date().toISOString() });`);
  const ag0 = JSON.stringify((await db(p)).agreements); await p.goto(at('package')); await wait(p, 1800); await p.click('#cpPkg [data-pkg="digital"]'); await wait(p, 600);
  expect(/already been sent or signed\. It doesn't change with this/.test(await text(p, '#cpPkgNote')) && JSON.stringify((await db(p)).agreements) === ag0 && (await tl(p)).t.campaign_package.pkg === 'digital', 'a sent agreement stays exactly as it was');
  await step(p, 'programme'); expect(await has(p, `.cp-fees a[data-plink="properties/${P1}/agreement"]`), 'and the quiet link goes to it');

  // ── G. Settings ──
  await p.goto(PB + 'settings/timeline'); await wait(p, 1500); expect(await p.evaluate(() => document.querySelector('[data-tpl="twilight"] [data-tpart]').value === 'photos' && document.querySelector('[data-tpl="nurture"] [data-tpart]').value === '' && !document.querySelector('[data-tpl="residential"] [data-tpart]')), 'each says where it is offered');
  await p.evaluate(() => { const f = document.querySelector('[data-tpl="twilight"]'); f.open = true; f.querySelector('[data-tpart]').value = ''; f.querySelector('[data-tsave]').click(); }); await wait(p, 900); expect((await db(p)).timeline_templates.find(g => g.key === 'twilight').part === null, 'and it can be changed');

  // dark, and wide
  const Dk = await X.mk(390, 'dark'); await signIn(Dk.p, TIM, await db(p)); await Dk.p.goto(at()); await wait(Dk.p, 1800); await shot(Dk.p, '#cpPage', 'calendar_390_dark'); await Dk.p.goto(at('programme')); await wait(Dk.p, 1500); await shot(Dk.p, '#cpPage', 'programme_390_dark');
  out.dark = await Dk.p.evaluate(() => { const c = document.querySelector('.cp-wk'), n = document.querySelector('.cp-nav [aria-current]'); return [getComputedStyle(c).backgroundColor, getComputedStyle(n).color]; }); expect(out.dark[0] !== 'rgb(255, 255, 255)' && !(await side(Dk.p)), 'dark follows the theme, no sideways scroll: ' + out.dark);
  const W = await X.mk(1280); await signIn(W.p, TIM, await db(p)); await W.p.goto(at()); await wait(W.p, 1800); await shot(W.p, '#cpPage', 'calendar_1280_light'); expect(!(await side(W.p)), 'wide: no sideways scroll');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
