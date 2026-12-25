// Your campaign (086), what the second review found, against the mock database, invented data only.
// A. A home that comes back months later: its template goes on again with its steps on the new days, before or after the dates are set; off and
//    straight back on still doubles nothing, and the page says how many steps were there already. The timeline's Templates sheet the same.
// B. Undo names the pick it means: one device never takes back another's. C. An earlier owner's shot list, when the new owner was typed over the old
//    one's row, or a helper was there all along; a slip put right in a name or an email never hides it. D. The names held back from the sellers,
//    the same list as the database's (campaign-extras-cases.js). E. A package that was saved but whose answer was lost, then changed again.
// 390 light and dark. Screenshots: tests/out/campaign_again_*.
const K = require('./campaign-seed.js'), CASES = require('./campaign-extras-cases.js'); const { P1, TIM, OWNER, CO, PB, OB, day, wait, db, edit, put, side, shot, has, text } = K; const out = {}; let X;
(async () => {
  X = await K.open(); const { expect, errs } = X, p = (await X.mk(390)).p, at = s => PB + 'properties/' + P1 + '/campaign' + (s ? '/' + s : '');
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, error: r.error && r.error.message }; }, [n, a]);
  const go = async (p, u) => { await p.goto(u); await wait(p, 1900); }, pick = async (k, v) => { await p.selectOption('#cpP-' + k, v); await wait(p, 700); };
  const tl = async () => { const d = await db(p), t = d.property_timelines.find(x => x.property_id === P1 && !x.closed_at); return { d, t, steps: d.timeline_steps.filter(x => x.timeline_id === t.id && x.segment === 'deadline_4wk') }; };
  const bars = (stage, a, b, more) => edit(p, `const t = d.property_timelines.find(x => x.property_id === '${P1}'); t.stage = ${stage}; const S = n => d.timeline_stages.find(x => x.timeline_id === t.id && x.stage === n), X = (d.timeline_steps || []).filter(x => x.timeline_id === t.id && x.segment === 'deadline_4wk'), G = k => X.find(x => x.title === k), at = q => q + 'T01:00:00.000Z';
    Object.assign(S(4), { starts_on: ${JSON.stringify(a[0])}, ends_on: ${JSON.stringify(a[1])} }); Object.assign(S(5), { starts_on: ${JSON.stringify(b[0])}, ends_on: ${JSON.stringify(b[1])} }); ${more || ''}`);
  const seed = K.SEED(); seed.property_people.forEach(x => { x.created_at = new Date(Date.now() - 200 * 864e5).toISOString(); }); await put(p, TIM, seed);

  // ── A. part way through: five steps ticked, off and straight back on ──
  await go(p, at()); await bars(5, [day(-40), day(-11)], [day(-10), day(18)]); await go(p, at()); await pick('market', 'deadline_4wk'); expect((await tl()).steps.length === 12 && await text(p, '#cpUndoP') === 'On the market: 4-week deadline. Undo', 'put on for the first time, nothing said: ' + await text(p, '#cpUndoP'));
  await bars(5, [day(-40), day(-7)], [day(-10), day(18)], `X.filter(x => x.on_date && x.on_date < '${day(0)}').forEach(x => { x.done_at = at(x.on_date); }); Object.assign(G('First open home'), { on_date: '${day(-8)}', edited: true }); G('All offers presented: you decide to accept, decline or counter').done_at = new Date().toISOString();`);
  await go(p, at()); await pick('market', ''); await pick('market', 'deadline_4wk'); let q = await tl();
  expect(q.steps.length === 12 && q.steps.filter(x => x.done_at).length === 6, 'off and straight back on, a stage that ended late, one he moved, and the one with no date: nothing doubled: ' + q.steps.length + ', ticked ' + q.steps.filter(x => x.done_at).length);
  expect(await text(p, '#cpUndoP') === 'On the market: 4-week deadline. 6 of its 12 steps were here already, ticked or changed, so they stay as they are. Undo', 'and the page says so: ' + await text(p, '#cpUndoP')); await shot(p, '#cpPage', 'again_here_390_light'); expect(!(await side(p)), '390: no sideways scroll');
  const running = await db(p);
  // four months on, all of it ticked; back at Preparation. From the top of the page down: their new date, the template again, then the dates
  const old = [[day(-160), null], [day(-130), day(-102)]], all = `X.forEach(x => { x.on_date = x.on_date && new Date(Date.parse(x.on_date + 'T12:00:00Z') - 120 * 864e5).toISOString().slice(0, 10); x.done_at = at(x.on_date || '${day(-103)}'); });`;
  await bars(4, old[0], old[1], all); await go(p, at()); await p.fill('#cpDate', day(150)); await p.locator('#cpDate').blur(); await wait(p, 300);
  await pick('market', ''); await pick('market', 'deadline_4wk'); expect(!/here already/.test(await text(p, '#cpUndoP')), 'nothing was here already: ' + await text(p, '#cpUndoP')); await p.click('#cpUse'); await wait(p, 900); q = await tl();
  const fresh = q.steps.filter(x => !x.done_at), c5 = q.d.timeline_stages.find(x => x.timeline_id === q.t.id && x.stage === 5); out.again = { n: fresh.length, of: q.steps.length, from: c5.starts_on };
  expect(fresh.length === 12 && q.steps.length === 24 && c5.starts_on > day(0) && fresh.every(x => x.stage === 6 ? !x.on_date : x.on_date > day(0)) && fresh.find(x => x.title === 'Goes live online').on_date === c5.starts_on, 'a home that comes back gets all twelve again, on the new days: ' + JSON.stringify(fresh.map(x => x.title + ' ' + x.on_date)));
  await p.click('.cp-nav [data-cpstep="programme"]'); await wait(p, 1200); const prog = await p.evaluate(() => [...document.querySelectorAll('#cpBody .cp-lines li')].filter(x => /Goes live online|First open home|Deadline closes/.test(x.textContent)).map(x => x.className + ':' + x.querySelector('.cp-w').textContent.trim())); expect(prog.filter(x => /^done/.test(x)).length === 3 && prog.filter(x => /^:/.test(x)).length === 3, 'and the Programme has the new ones after the old: ' + JSON.stringify(prog));
  await go(p, at()); await pick('market', ''); await pick('market', 'deadline_4wk'); q = await tl(); expect(q.steps.length === 24, 'once more, still not doubled: ' + q.steps.length);
  // the dates first, then the template; from the timeline's own sheet, after Clear all steps
  await put(p, TIM, running); await go(p, at()); await bars(4, [day(3), day(20)], [day(21), day(49)], all); await go(p, PB + 'properties/' + P1 + '/timeline/templates');
  await p.click('#tlSheet #tlClear summary'); await p.click('#tlClearGo'); await p.click('#tlClearGo'); await wait(p, 900); await p.selectOption('#tlSegAdd', 'deadline_4wk'); await p.click('#tlSegGo'); await wait(p, 900); out.sheet = await p.evaluate(() => (/Added, with \d+ steps\.[^<]*/.exec(document.body.innerHTML) || [''])[0]); q = await tl();
  expect(q.steps.filter(x => !x.done_at).length === 12 && q.steps.filter(x => x.done_at).length === 12 && /^Added, with 12 steps\.$/.test(out.sheet), 'the Templates sheet, after Clear all steps: all twelve again: ' + q.steps.length + ', "' + out.sheet + '"');

  // ── B. two devices ──
  await go(p, at()); await pick('market', 'negotiation'); const before = await tl();
  const theirs = await p.evaluate(async id => (await window.supabase.createClient('x', 'y').rpc('agent_campaign_part', { p_timeline: id, p_part: 'photos', p_key: 'twilight' })).data, before.t.id); const s1 = JSON.stringify((await tl()).t.segments);
  await p.click('#cpUndo'); await wait(p, 900); q = await tl();
  expect(theirs.undo && /Another choice has been made since, perhaps on another device/.test(await text(p, '#cpPage')) && JSON.stringify(q.t.segments) === s1 && q.t.segments.includes('twilight') && q.t.segments.includes('negotiation'), 'Undo here never takes back the other device\'s pick, and says so: ' + await text(p, '#cpUndoP')); await shot(p, '#cpPage', 'again_undo_390_light');
  expect((await rpc(p, 'agent_campaign_part_undo', { p_timeline: q.t.id, p_pick: theirs.undo })).data.ok && !(await tl()).t.segments.includes('twilight'), 'and theirs still undoes it there');
  await go(p, at()); await pick('market', 'auction'); await p.click('#cpUndo'); await wait(p, 900); expect((await tl()).t.segments.includes('negotiation') && await p.evaluate(() => document.querySelector('#cpUndoP').hidden), 'on one device it undoes as before');

  // ── C. whose shot list ──
  const plan = `d.buyer_plans = [{ property_id: '${P1}', shots: ['CMEARLIER our own words'], tips: [], targets: [], spaces: [], summary: '', headline: '', ad_line: '', vision: '', private_note: '', version: 3, created_at: new Date(Date.now() - 5 * 864e5).toISOString(), updated_at: new Date().toISOString() }]; d.buyer_profiles = []; delete d.campaign_ppl; d.property_timelines.forEach(t => { delete t.campaign_owner_new; t.campaign_buyers_ok_at = null; });`;
  await edit(p, plan); await go(p, at()); const base = await db(p), pp = (em, v) => p.evaluate(async ([em, v]) => { const sb = window.supabase.createClient('x', 'y'); await sb.from('property_people').update(v).eq('email', em); await sb.rpc('agent_timelines_brief', {}); }, [em, v]);
  const held = async () => { const r = (await rpc(p, 'agent_campaign_show', { p_property: P1 })).data; return r.tim.buyers_before && !r.shots.length ? 'held' : !r.tim.buyers_before && r.shots.length === 1 ? 'shown' : 'neither'; };
  const cases = [['nothing changed', 'shown', []], ['both rows typed over', 'held', [[OWNER, { legal_name: 'Casey Cmnew', email: 'cm-new@example.com' }], [CO, { legal_name: 'Dale Cmnew', email: 'cm-dale@example.com' }]]], ['one typed over, one still here', 'shown', [[OWNER, { legal_name: 'Casey Cmnew', email: 'cm-new@example.com' }]]],
    ['one set aside, one typed over in two goes', 'held', [[CO, { role: 'former' }], [OWNER, { legal_name: 'Casey Cmnew' }], [OWNER, { email: 'cm-new@example.com' }]]], ['a slip put right in both', 'shown', [[CO, { role: 'former' }], [OWNER, { legal_name: 'Alex Cmowmer', email: 'cm-onwer@example.com' }]]], ['a new surname', 'shown', [[CO, { role: 'former' }], [OWNER, { legal_name: 'Alex Cmmarried' }]]]];
  for (const [what, want, steps] of cases) { await put(p, TIM, base); await go(p, at()); for (const [em, v] of steps) await pp(em, v); const g = await held(); expect(g === want, what + ': ' + g); }
  await put(p, TIM, base); await edit(p, `d.property_people.push(Object.assign({}, d.property_people[0], { id: '44444444-dddd-4ddd-8ddd-0000000000d8', position: 8, legal_name: 'Helper Cmhelper', email: 'cm-helper@example.com', role: 'contact' }), Object.assign({}, d.property_people[0], { id: '44444444-dddd-4ddd-8ddd-0000000000d9', position: 9, legal_name: 'Casey Cmnew', email: 'cm-new@example.com', created_at: new Date().toISOString() })); d.property_people.slice(0, 2).forEach(x => { x.role = 'former'; });`); await go(p, at('programme'));
  expect(await held() === 'held' && await has(p, '#cpShotsHeld') && !/CMEARLIER/.test(await text(p, '#cpBody')), 'a helper who was there all along doesn\'t make it today\'s owner\'s: ' + await text(p, '#cpShotsHeld'));
  await rpc(p, 'agent_campaign_share', { p_timeline: (await tl()).t.id, p_on: true }); const V = (await X.mk(390)).p; await put(V, 'cm-new@example.com', await db(p)); await go(V, OB + '?campaign=' + P1); expect(await has(V, '#cvPage') && !/CMEARLIER/.test(await V.evaluate(() => document.documentElement.innerHTML) + JSON.stringify((await rpc(V, 'vendor_campaign_read', { p_property: P1 })).data)), 'and nothing of it is in the new owner\'s browser');

  // ── D. the names held back: the database's own list, twenty at a time ──
  await put(p, TIM, base); await go(p, at()); const wrong = []; let was = null; const names = [...CASES.shown.map(x => [x, false]), ...CASES.held.map(x => [x, true])], tid = (await tl()).t.id;
  for (let i = 0; i < names.length; i += 20) { const L = names.slice(i, i + 20), r = (await rpc(p, 'agent_campaign_package', { p_timeline: tid, p_package: { pkg: null, band: null, items: {}, extras: L.map(x => ({ name: x[0], price: '' })), quoted: {}, override: '' }, p_was: was })).data; was = r.package; L.forEach(([x, h]) => { if (r.held.includes(x.trim()) !== h) wrong.push((h ? 'shown: ' : 'held: ') + x); }); }
  out.names = names.length; expect(names.length >= 100 && !wrong.length, 'every name shown or held as it should be: ' + JSON.stringify(wrong));

  // ── E. saved, but the answer was lost ──
  await put(p, TIM, base); await go(p, at('package')); await p.click('#cpPkg [data-pkg="premium"]'); await wait(p, 700); const type = async v => { await p.fill('#cbOverride', v); await p.locator('#cbOverride').blur(); await wait(p, 700); }, kept = async () => (await tl()).t.campaign_package.override;
  await p.evaluate(() => localStorage.setItem('mockDropReply', '1')); await type('7101'); expect(await kept() === '7101' && /Not saved: there's no signal/.test(await text(p, '#cpPkgState')), 'it landed, though the page can\'t know: ' + await text(p, '#cpPkgState'));
  await type('7102'); expect(await kept() === '7102' && await text(p, '#cpPkgState') === 'Saved.', 'changed again: saved on top of his own, with nothing to choose between: ' + await text(p, '#cpPkgState'));
  // the same, and then another device really did change it
  await p.evaluate(() => localStorage.setItem('mockDropReply', '1')); await type('7103'); await p.evaluate(async id => { const sb = window.supabase.createClient('x', 'y'), T = (await sb.rpc('agent_timeline_get', { p_property: id })).data.timeline; await sb.rpc('agent_campaign_package', { p_timeline: T.id, p_package: { pkg: 'digital', band: 'tm_mid', items: { m_pv: 1 }, extras: [], quoted: {}, override: '8101' }, p_was: T.campaign_package }); }, P1);
  await type('7104'); expect(await kept() === '8101' && /changed on another device/.test(await text(p, '#cpPkgState')), 'another device\'s is still never quietly replaced: ' + await text(p, '#cpPkgState'));

  // his own Clear, and its answer lost: nothing is a package too. Then he chooses again, on top of it
  await put(p, TIM, base); await go(p, at('package')); await p.click('#cpPkg [data-pkg="premium"]'); await wait(p, 700); await p.evaluate(() => localStorage.setItem('mockDropReply', '1')); await p.click('#cpPkg [data-pkg=""]'); await wait(p, 700);
  expect(!(await tl()).t.campaign_package && /Not saved: there's no signal/.test(await text(p, '#cpPkgState')), 'cleared, though the page can\'t know: ' + await text(p, '#cpPkgState'));
  await p.click('#cpPkg [data-pkg="digital"]'); await wait(p, 700); expect((((await tl()).t.campaign_package) || {}).pkg === 'digital' && await text(p, '#cpPkgState') === 'Saved.', 'chosen again: saved, and never called another device\'s: ' + await text(p, '#cpPkgState'));

  // ── F. a whole-home template on the Templates sheet: an archived part isn't counted, and Apply on the one already on fills a home that came back ──
  await put(p, TIM, running); await go(p, at()); await pick('market', ''); const T0 = (await tl()).t.id, of = async k => (await db(p)).timeline_steps.filter(x => x.timeline_id === T0 && x.segment === k);
  const apply = async k => { await go(p, PB + 'properties/' + P1 + '/timeline/templates'); await p.click('#tlSheet [data-tlapply="' + k + '"]'); await wait(p, 400); await p.check('#tlSheet input[name="tpK"][value="none"]'); await wait(p, 200); await p.click('#tpGo');
    for (let i = 0; i < 25; i++) { await wait(p, 200); const x = await p.evaluate(() => ([...document.querySelectorAll('body *:not(script)')].filter(e => !e.querySelector('script') && /^(Set to no date yet|Planned back)/.test(e.textContent.trim())).pop() || { textContent: '' }).textContent.trim()); if (x) return x; } return ''; };
  await edit(p, `d.timeline_templates.find(g => g.key === 'conditions').archived_at = new Date().toISOString();`); out.whole = await apply('residential');
  expect(out.whole === 'Set to no date yet. 6 of its 23 steps were here already, ticked or changed, so they stay as they are.' && (await of('sale_deadline')).length === 4 && !(await of('conditions')).length, 'a part that is archived is not put in, and not said to be here already: "' + out.whole + '", ' + (await of('sale_deadline')).length);
  const same = await apply('residential'); expect(same === 'Set to no date yet.', 'Apply on the one already on: nothing more to add: "' + same + '"');
  await edit(p, `d.timeline_steps.forEach(x => { if (x.timeline_id === '${T0}' && x.segment === 'sale_deadline') x.done_at = new Date().toISOString(); });`); await go(p, at()); await rpc(p, 'agent_timeline_move', { p_timeline: T0, p_to: 4, p_reason: 'Cm withdrawn', p_sign: null });
  out.relaunch = await apply('residential'); const sd = await of('sale_deadline'); expect(out.relaunch === 'Set to no date yet. 10 steps added for this campaign.' && sd.length === 14 && sd.filter(x => !x.done_at).length === 10, 'back on the market with its parts still on, Apply again gives this campaign all ten: "' + out.relaunch + '", ' + sd.length);
  const twice = await apply('residential'); expect(twice === 'Set to no date yet.' && (await of('sale_deadline')).length === 14, 'and once only: "' + twice + '"');

  // dark
  const D = (await X.mk(390, 'dark')).p; await put(D, TIM, running); await go(D, at()); await D.selectOption('#cpP-market', ''); await wait(D, 700); await D.selectOption('#cpP-market', 'deadline_4wk'); await wait(D, 700); expect(/were here already/.test(await text(D, '#cpUndoP')) && !(await side(D)), 'dark: the same words, no sideways scroll'); await shot(D, '#cpPage', 'again_390_dark');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
