// Your campaign (098), what an independent review found, against the mock database, invented data only.
// A. One owner's own answer never shows to another: presenting uses only the answers of whoever is answering, or ones given together; his own page
//    names whose each is. B. A template swapped, and Undo: nothing hidden comes back, nothing is doubled, exactly what was there. C. The
//    timeline's own "Put them back" is never touched. D. A new round of owners never sees the earlier owners' shot list or buyers, and he is told.
//    E. The package: saved before it is shown, a stale save refused with a choice, nothing about the price band sent, an extra named with a price
//    held back. F. An owner taken off the file: the calendar link changes and he is told. G. An agreement started from Processes, the property
//    chosen after. 390 light and dark. Screenshots: tests/out/campaign_fix_*.
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, day, wait, db, edit, put, side, shot, has, text } = K; const out = {}; let X;
(async () => {
  X = await K.open(); const { expect, errs } = X, p = (await X.mk(390)).p, at = s => PB + 'properties/' + P1 + '/campaign' + (s ? '/' + s : '');
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, error: r.error && r.error.message }; }, [n, a]);
  const go = async (p, u) => { await p.goto(u); await wait(p, 1900); }, pick = async (k, v) => { await p.selectOption('#cpP-' + k, v); await wait(p, 700); }, date = p => p.evaluate(() => document.querySelector('#cpOver #cpDate, #cpDate').value);
  const tl = async () => { const d = await db(p), t = d.property_timelines.find(x => x.property_id === P1 && !x.closed_at); return { d, t, steps: d.timeline_steps.filter(x => x.timeline_id === t.id) }; };
  const state = async () => { const q = await tl(); return JSON.stringify([q.t.segments, q.steps.map(x => { const c = Object.fromEntries(Object.entries(x).filter(([k, v]) => k !== 'updated_at' && !(k === 'old_offer' && !v)).sort((a, b) => a[0] < b[0] ? -1 : 1)); return c; }).sort((a, b) => a.id < b.id ? -1 : 1), q.d.timeline_methods.filter(m => m.timeline_id === q.t.id).map(m => Object.entries(m).sort((a, b) => a[0] < b[0] ? -1 : 1))]); };
  const said = (who, k, v) => rpc(p, 'agent_priorities_in_person_save', { p_appraisal: AV, p_who: who, p_key: k, p_value: v });
  await put(p, TIM, K.SEED()); await K.ready(p);

  // ── A. whose answer it is ──
  await said(OWNER, 'pri_date', { date: day(200) }); await said(OWNER, 'pri_ready', { choice: 'Yes' });
  await go(p, at()); expect(await date(p) === day(200) && await text(p, '#cpTheir') === 'The date Alex gave you.', 'his page names whose date it is: ' + await text(p, '#cpTheir'));
  await go(p, at('buyers')); expect(/Alex told you they're ready now/.test(await text(p, '#cpReady')) && await has(p, '#bdH1'), 'and who is ready: ' + await text(p, '#cpReady'));
  await edit(p, 'd.buyer_plans = []; d.buyer_profiles = [];'); await p.evaluate(() => Object.keys(localStorage).filter(k => k.startsWith('mre-bd')).forEach(k => localStorage.removeItem(k)));
  const over = async who => { await go(p, PB + 'appraisals/' + AV + '/present'); if (who) { await p.click(`[data-qa-box="heard"] [data-qb-who="${who}"]`); await wait(p, 700); } await p.evaluate(() => document.querySelector('.apv-next button').click()); await p.click('.apv-cp-btn:not([data-apv-page])'); await wait(p, 1500); const r = [await date(p), await text(p, '#cpOver #cpTheir')]; await p.click('#cpOver .cp-nav [data-cpstep="buyers"]'); await wait(p, 1200); r.push(await has(p, '#cpOver #cpWait') ? 'waits' : 'open', await p.evaluate(() => (/.{40}(Alex|Sam).{40}/.exec(document.querySelector('#cpOver').textContent) || [false])[0])); return r; };
  out.sam = await over(CO); expect(out.sam.join('|') === '||waits|false', 'with Sam answering, nothing Alex said alone: ' + JSON.stringify(out.sam));
  out.none = await over(''); expect(out.none.join('|') === '||waits|false', 'nor with nobody chosen: ' + JSON.stringify(out.none));
  out.all = await over('together'); expect(out.all.join('|') === '||waits|false', 'nor with all of them: ' + JSON.stringify(out.all));
  out.alex = await over(OWNER); expect(out.alex.join('|') === `${day(200)}|The date you gave us.|open|false`, 'with Alex answering, their own: ' + JSON.stringify(out.alex));
  await edit(p, 'd.buyer_plans = []; d.buyer_profiles = [];'); await p.evaluate(() => Object.keys(localStorage).filter(k => k.startsWith('mre-bd')).forEach(k => localStorage.removeItem(k)));
  await go(p, at()); await p.click('#cpShow'); await wait(p, 1500); expect(await date(p) === '' && !(await text(p, '#cpOver #cpTheir')), 'nor from "Show it to the sellers"'); await p.keyboard.press('Escape'); await wait(p, 1200);
  await said('together', 'pri_date', { date: day(230) }); await go(p, at());
  expect(await text(p, '#cpTheir') === `The date Alex and Sam gave you together. Alex gave you ${await p.evaluate(d => new Date(d + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric' }), day(200))}. Work back from that` || /^The date Alex and Sam gave you together\.Alex gave you .*Work back from that$/.test(await text(p, '#cpTheir')), 'each date, with whose it is: ' + await text(p, '#cpTheir')); await shot(p, '#cpPage', 'fix_whose_390_light');
  await p.click('#cpShow'); await wait(p, 1500); expect(await date(p) === day(230) && await text(p, '#cpOver #cpTheir') === 'The date you gave us.', 'one they gave together shows to them: ' + await text(p, '#cpOver #cpTheir')); await p.keyboard.press('Escape'); await wait(p, 1200);
  // with one owner on the file, their own
  await edit(p, `d.property_people.find(x => x.email === '${CO}').role = 'former';`); await go(p, at()); await p.click('#cpShow'); await wait(p, 1500); expect(await date(p) === day(230) && /You gave us/.test(await text(p, '#cpOver #cpTheir')), 'one owner on the file: their own answers too: ' + await text(p, '#cpOver #cpTheir')); await p.keyboard.press('Escape'); await wait(p, 1200);
  await edit(p, `d.property_people.find(x => x.email === '${CO}').role = 'owner';`);

  // ── B. swapping, and Undo ──
  await go(p, at()); await pick('market', 'negotiation');
  await edit(p, `const t = d.property_timelines.find(x => x.property_id === '${P1}'), S = d.timeline_steps.filter(x => x.timeline_id === t.id && x.segment === 'negotiation'), g = k => S.find(x => x.title === k); Object.assign(g('First open home'), { hidden: true, edited: true }); Object.assign(g('Goes live online'), { title: 'CM live at last', edited: true }); g('Your listing words and proofs, approved by you').done_at = new Date().toISOString();`);
  await go(p, at()); const was = await state(), n0 = (await tl()).steps.length; await pick('market', 'auction'); expect(await state() !== was, 'swapped'); await p.click('#cpUndo'); await wait(p, 900);
  expect(await state() === was, 'Undo puts back exactly what was there, the hidden one hidden and the changed one changed');
  await pick('market', 'auction'); await pick('market', 'negotiation'); let q = await tl();
  expect(q.steps.length === n0 && q.steps.filter(x => x.title === 'First open home').length === 1 && q.steps.find(x => x.title === 'First open home').hidden && !q.steps.some(x => x.title === 'Goes live online'), 'the template chosen again brings back no hidden step and doubles no changed one: ' + JSON.stringify(q.steps.map(x => x.title + (x.hidden ? ' (hidden)' : ''))));
  await pick('market', 'auction'); await rpc(p, 'agent_timeline_step', { p_timeline: q.t.id, p: { action: 'add', stage: 5, title: 'CM added on another device' } }); const now = await state(); await p.click('#cpUndo'); await wait(p, 900);
  expect(/The timeline has changed since/.test(await text(p, '#cpPage')) && await state() === now, 'once something else has changed, Undo says so and touches nothing: ' + await text(p, '#cpUndoP'));
  // ── C. the timeline's own last batch, and the plain photo step ──
  await edit(p, `d.property_timelines.find(x => x.property_id === '${P1}').removed_batch = { at: new Date().toISOString(), by: 'x', why: 'removed', steps: [{ id: 'cm-kept', title: 'CM kept' }], segments: [] };`); await go(p, at());
  for (const [k, v] of [['market', 'deadline_4wk'], ['photos', 'twilight'], ['market', ''], ['photos', ''], ['market', 'deadline_4wk'], ['photos', 'twilight'], ['photos', '']]) await pick(k, v);
  q = await tl(); expect(q.steps.filter(x => x.title === 'Photos and media' && x.segment === 'deadline_4wk').length === 1, 'the plain photo step is there once after both went off and on: ' + q.steps.filter(x => x.title === 'Photos and media').length);
  expect(q.t.removed_batch && q.t.removed_batch.steps[0].id === 'cm-kept' && !q.steps.some(x => x.id === 'cm-kept'), 'and what the timeline keeps for "Put them back" is as it was');

  // ── D. a new round of owners ──
  await edit(p, `d.buyer_plans = [{ property_id: '${P1}', shots: ['CMEARLIER our own words'], tips: [], targets: [], spaces: [], summary: 'CMEARLIER summary', headline: '', ad_line: '', vision: '', private_note: '', version: 3, created_at: new Date(Date.now() - 5 * 864e5).toISOString(), updated_at: new Date().toISOString() }]; d.buyer_profiles = [];`); const round1 = await db(p);
  await go(p, at('programme')); expect(/CMEARLIER our own words/.test(await text(p, '#cpBody')) && !(await has(p, '#cpShotsHeld')), 'the round that made it sees it');
  await edit(p, `d.properties[0].cycle_at = new Date(Date.now() - 864e5).toISOString();`); await go(p, at('programme'));
  expect(!/CMEARLIER/.test(await p.evaluate(() => document.querySelector('#cpPage').innerHTML)) && /photo shot list isn't shown to these sellers.*earlier owners.*1 shot stays back/.test(await text(p, '#cpShotsHeld')), 'the next round doesn\'t, and he is told why: ' + await text(p, '#cpShotsHeld')); await shot(p, '#cpPage', 'fix_held_390_light');
  await p.click('.cp-nav [data-cpstep="buyers"]'); await wait(p, 1500); expect(/started with earlier owners/.test(await text(p, '#cpBefore')) && await has(p, '#bdH1'), 'his Buyers part says so, and still opens it for him: ' + await text(p, '#cpBefore')); expect(!(await side(p)), '390: no sideways scroll');
  await p.click('#cpShow'); await wait(p, 1500); expect(await has(p, '#cpOver #cpWait') && !/CMEARLIER|earlier/.test(await p.evaluate(() => document.querySelector('#cpOver').innerHTML)), 'in front of the sellers: none of it, and no word of anyone earlier: ' + await text(p, '#cpOver #cpWait')); await p.keyboard.press('Escape'); await wait(p, 1500);
  await p.click('#cpBefOk'); await wait(p, 1500); expect(/is right for these ones/.test(await text(p, '#cpBefore')) && /CMEARLIER our/.test(JSON.stringify((await rpc(p, 'agent_campaign_show', { p_property: P1 })).data.shots)), 'once he says it is right for them, it shows'); await p.click('#cpBefOk'); await wait(p, 1200); expect((await rpc(p, 'agent_campaign_show', { p_property: P1 })).data.shots.length === 0, 'and he can take that back');
  await put(p, TIM, round1);

  // ── E. the package ──
  await go(p, at('package')); await p.click('#cpPkg [data-pkg="premium"]'); await wait(p, 700); await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.fill('#cbOverride', '7001'); await p.locator('#cbOverride').blur(); await wait(p, 500);
  await p.click('.cp-nav [data-cpstep="calendar"]'); await wait(p, 500); await p.click('#cpShow'); await wait(p, 1200);
  expect(!(await has(p, '#cpOver')) && await has(p, '#cpPkg') && /Not shown: your last change to the package hasn't saved/.test(await text(p, '#cpPage')) && await p.evaluate(() => document.querySelector('#cbOverride').value) === '7001', 'an unsaved package: it stays, says so, and keeps what he chose: ' + (await text(p, '.cp-foot'))); await shot(p, '#cpPage', 'fix_unsaved_390_light');
  await p.evaluate(() => localStorage.removeItem('mockOffline')); await p.click('#cpShow'); await wait(p, 1800); expect(await has(p, '#cpOver #cpPkg') && (await tl()).t.campaign_package.override === '7001', 'with signal it saves first, then shows');
  // chosen in front of them with no signal, then closed: not lost
  await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.evaluate(() => { const i = document.querySelector('#cpOver #cbOverride'); i.value = '7002'; i.dispatchEvent(new Event('input', { bubbles: true })); i.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(p, 400); await p.evaluate(() => localStorage.removeItem('mockOffline')); await p.keyboard.press('Escape'); await wait(p, 2000);
  expect((await tl()).t.campaign_package.override === '7002' && await p.evaluate(() => document.querySelector('#cbOverride').value) === '7002' && await text(p, '#cpPkgState') === 'Saved.', 'closing it saves what was chosen there: ' + await text(p, '#cpPkgState'));
  // two devices
  const other = async v => edit(p, `d.property_timelines.find(x => x.property_id === '${P1}').campaign_package = { pkg: 'digital', band: 'tm_mid', items: { m_pv: 1 }, extras: [], quoted: {}, override: '${v}' };`);
  // the mock reads its data again for each page only, so the other device is a write the open page's own data has too
  const live = v => p.evaluate(async ([pid, v]) => { const sb = window.supabase.createClient('x', 'y'), T = (await sb.rpc('agent_timeline_get', { p_property: pid })).data.timeline; const r = await sb.rpc('agent_campaign_package', { p_timeline: T.id, p_package: { pkg: 'digital', band: 'tm_mid', items: { m_pv: 1 }, extras: [], quoted: {}, override: v }, p_was: T.campaign_package }); return r.data; }, [P1, v]);
  await live('8001'); await p.fill('#cbOverride', '7003'); await p.locator('#cbOverride').blur(); await wait(p, 700); expect(/changed on another device/.test(await text(p, '#cpPkgState')) && (await tl()).t.campaign_package.override === '8001', 'a stale save is refused and said: ' + await text(p, '#cpPkgState')); await shot(p, '#cpPage', 'fix_stale_390_light');
  await p.click('#cpShow'); await wait(p, 900); expect(!(await has(p, '#cpOver')) && /Choose which package to keep first/.test(await text(p, '#cpPage')), 'nor is it shown until he chooses');
  await p.click('#cpNewer'); await wait(p, 900); expect(await p.evaluate(() => document.querySelector('#cbOverride').value) === '8001' && await text(p, '#cpPkgState') === 'Saved.', 'the newer one, on one tap');
  await live('8002'); await p.fill('#cbOverride', '7004'); await p.locator('#cbOverride').blur(); await wait(p, 700); await p.click('#cpMine'); await wait(p, 900); expect((await tl()).t.campaign_package.override === '7004' && await text(p, '#cpPkgState') === 'Saved.', 'or his own');
  // what a seller's browser is given
  await edit(p, `d.property_timelines.find(x => x.property_id === '${P1}').campaign_package = { pkg: 'premium', band: 'tm_hi', items: { tm_hi: 1, m_pv: 1 }, extras: [{ name: 'CM second sign', price: '$90' }, { name: 'CM flags, $85', price: '' }, { name: 'CM set up fee', price: '' }], quoted: {}, override: '9000' };`);
  await go(p, at('package')); expect(/Held back from the sellers: "CM flags, \$85", "CM set up fee"/.test(await text(p, '#cpHeldX')), 'he is told which extras they don\'t see: ' + await text(p, '#cpHeldX')); await shot(p, '#cpPage', 'fix_extras_390_light');
  await go(p, at('programme')); await p.click('#cpShareGo'); await wait(p, 900); out.pk = (await rpc(p, 'agent_campaign_show', { p_property: P1 })).data.package; expect(JSON.stringify(out.pk) === '{"pkg":"premium","items":{"tm":1,"m_pv":1},"extras":[{"name":"CM second sign"}]}', 'the answer: no band, no line that gives it away, no priced name: ' + JSON.stringify(out.pk));
  expect(/Trade Me Platinum listing/.test(await text(p, '#cpBody')) && /CM second sign/.test(await text(p, '#cpBody')) && await has(p, '#cpHeldX'), 'and the page still draws each line');
  await p.click('#cpShow'); await wait(p, 1500); expect(!/CM flags|CM set up fee|Held back/.test(await p.evaluate(() => document.querySelector('#cpOver').innerHTML)), 'never in front of them, nor that something is held back'); await p.keyboard.press('Escape'); await wait(p, 1200);
  const V = (await X.mk(390)).p; await put(V, OWNER, await db(p)); await go(V, OB + '?campaign=' + P1); out.v = await V.evaluate(() => document.querySelector('#cvPage').innerHTML); expect(/Trade Me Platinum listing/.test(out.v) && /CM second sign/.test(out.v) && !/CM flags|CM set up fee|tm_hi|9000|1,000,000/.test(out.v + JSON.stringify((await rpc(V, 'vendor_campaign_read', { p_property: P1 })).data)), 'the seller\'s own page the same'); out.v = 'checked';

  // ── F. an owner taken off ──
  const key = async () => (await db(p)).campaign_calendars[0].key, k1 = await key(); await rpc(p, 'agent_timeline_get', { p_property: P1 });
  await p.evaluate(async e => { const sb = window.supabase.createClient('x', 'y'); await sb.from('property_people').update({ role: 'former' }).eq('email', e); }, CO); await go(p, at());
  const k2 = await key(); expect(k1 !== k2 && /Give the sellers the new calendar link.*Someone was taken off this file/.test(await text(p, '#cpLinkOff')), 'their link stops, and he is told on his page: ' + await text(p, '#cpLinkOff')); await shot(p, '#cpPage', 'fix_link_390_light');
  await p.click('#cpShow'); await wait(p, 1500); expect(!/calendar link|taken off/i.test(await p.evaluate(() => document.querySelector('#cpOver').innerHTML)), 'never while showing it'); await p.keyboard.press('Escape'); await wait(p, 1200);
  await go(p, PB); expect(/Give the sellers the new calendar link/.test(await text(p, '#main')), 'and on his Home'); await go(p, at()); await p.click('#cpTold'); await wait(p, 700); expect(!(await has(p, '#cpLinkOff')) && !(await db(p)).campaign_calendars[0].off_at && await key() === k2, 'until he has told them');

  // ── G. an agreement from Processes, the property chosen after ──
  await go(p, PB + 'processes/agreement'); await p.fill('#tAddr', '8 Campaign Road'); await wait(p, 700); await p.click('#tMatches [data-t-prop]'); await wait(p, 2200); await p.evaluate(() => [...document.querySelectorAll('.ttabs button, .ttabs [role="tab"]')].find(b => /Discussion/.test(b.textContent)).click()); await wait(p, 900);
  expect(await has(p, '#tFromCamp') && await p.evaluate(() => document.querySelector('#cbOverride').value) === '9000', 'an agreement started from Processes takes the package once its property is chosen: ' + await p.evaluate(() => (document.querySelector('#cbOverride') || {}).value));

  // dark
  const D = (await X.mk(390, 'dark')).p; const dd = await db(p); dd.campaign_calendars[0].off_at = new Date().toISOString(); await put(D, TIM, dd); await go(D, at('programme')); expect(await has(D, '#cpLinkOff') && await has(D, '#cpHeldX') && !(await side(D)), 'dark: no sideways scroll'); await shot(D, '#cpPage', 'fix_390_dark');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
