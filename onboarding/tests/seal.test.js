// Sealing the Diary by hand (116; onboarding/DIARY-PLAN.md), against the mock database, with made-up people and places only. Covers: saving never
// seals; "Seal this entry" asks first, "Not yet" leaves it, "Seal it" is for good, and a correction goes under it; one that changed since he opened
// it is not sealed; nothing is offered before a home sells; once it has, Home and the property's own Diary offer it and nothing is sealed until his
// tap; the likely ones are ticked and one about another home isn't; one he unticked is never ticked for him, nor one that changed; nothing is sealed
// while words typed in another tab are still on their way; a key held down can't seal; "Not now" asks once more at settlement; the property's stage history doesn't
// show "Not now"; no signal; 390 px with no sideways scroll, light and dark. Changing an entry is tests/diary-edit.test.js.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const SL = '88888888-8888-4888-8888-888888888888', E1 = '77777777-7777-4777-8777-777777777771', E2 = '77777777-7777-4777-8777-777777777772', E3 = '77777777-7777-4777-8777-777777777773', E4 = '77777777-7777-4777-8777-777777777774';
function seeded(stage) {
  const s = K.seed(), at = n => new Date(Date.now() - n * 864e5).toISOString(), m = (id, n, summary, corrects) => ({ id, channel: corrects ? 'note' : 'call', direction: 'out', occurred_at: at(n), day_only: false, summary, source: 'diary', client_key: id, pre_diary: false, attachments: [], corrects: corrects || null, created_at: at(n) });
  const l = (id, e, o) => Object.assign({ id, communication_id: e, contact_id: null, property_id: null, lead_id: null, offer_id: null, role: 'about', gone: {} }, o);
  s.properties[0].stage = stage; s.properties[0].stage_at = at(1); s.property_events = [{ id: 'PV1', property_id: ID.P12, at: at(1), actor: K.AGENT, kind: 'stage_changed', detail: { from: 'live', to: stage } }];
  s.leads.push({ id: SL, kind: 'seller', status: 'open', place: '14 Example Street, Testville', property_id: ID.P14, contact_id: ID.JO, created_at: at(9), updated_at: at(9) });
  s.crm_communications.push(m(E1, 3, 'Jo said 600 <i>firm</i>'), m(E2, 4, 'Both homes in one call'), m(E3, 5, 'Only the other home'), m(E4, 2, 'It was 610', E1));
  s.crm_communication_links.push(l('L1', E1, { contact_id: ID.JO }), l('L2', E1, { property_id: ID.P12 }), l('L3', E2, { property_id: ID.P12 }), l('L4', E2, { lead_id: SL })   /* 14 Example Street, by its lead only */, l('L5', E3, { property_id: ID.P14 }), l('L6', E4, { property_id: ID.P12 })); return s;
}
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
  const row = async (k, id) => (await k.db()).crm_communications.find(x => x.id === id), sealed = async k => (await k.db()).crm_communications.filter(x => x.sealed_at).map(x => x.id).sort();

  await part('1', async () => {   // one entry
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded('live')); await go('diary/new?property=' + ID.P12);
    await k.write('A new one about the fence', 'call'); expect(!(await sealed(k)).length && /Not sealed/.test(await text('#dyEntry .p-head')) && /^diary\//.test(await k.where()), '1: saving seals nothing');
    await go('diary/' + E1); expect(/Not sealed/.test(await text('#dyState')) && await p.locator('#dyEntry [data-plink$="/edit"]').count() === 2, '1: open, with Edit on the entry and on its correction');
    await p.click('#dySeal'); await wait(200); expect(/Seal this entry\?/.test(await text('#dySealBox')) && /it stays sealed/.test(await text('#dySealBox')) && !(await sealed(k)).length, '1: it asks first'); await k.shot('seal_ask'); expect(!(await k.side()), '1: no sideways scroll');
    await p.click('#dySealNo'); await wait(200); await p.focus('#dySeal'); await p.keyboard.down('Enter'); await wait(400); await p.keyboard.down('Enter'); await p.keyboard.down('Enter'); await p.keyboard.up('Enter'); await wait(500); expect(!(await sealed(k)).length && await p.evaluate(() => document.activeElement.id === 'dySealAsk'), '1: Enter held down asks, and seals nothing'); await p.click('#dySealNo'); await wait(200);
    expect(!(await sealed(k)).length && await p.locator('#dySeal').count() === 1, '1: "Not yet" leaves it open');
    await p.click('#dySeal'); await p.click('#dySealGo'); await wait(800); out.sealed = await sealed(k); expect(JSON.stringify(out.sealed) === JSON.stringify([E1, E4].sort()), '1: sealed with its correction, and nothing else');
    expect(await text('#dyState') === 'Sealed' && !(await p.$('#dySeal')) && !(await p.$('#dyEntry [data-plink$="/edit"]')) && /Add a correction/.test(await text('#dyEntry')) && /Fix the tags/.test(await text('#dyEntry')), '1: sealed: no Edit, a correction and the tags still'); await k.shot('sealed');
    expect(!(await p.$('#dyEntry i')), '1: his words are text, never HTML');
    await go(`diary/${E1}/edit`); expect(/This entry is sealed/.test(await text('#dyEditNo')) && !(await p.$('textarea')), '1: its Edit page says so');
    const r = await k.rpc('agent_diary_edit', { p_id: E1, p: { words: 'x' }, p_was: { words: 'Jo said 600 <i>firm</i>' }, p_visit: E2 }); expect(/This entry is sealed/.test(r.err || ''), '1: and the database refuses');
    await go('diary/' + E1); await p.click('text=Add a correction'); await wait(900); expect(/, sealed/.test(await text('#dyWas')), '1: a correction under a sealed entry'); await p.fill('#dyWords', 'It was 615'); await p.click('#dySave'); await wait(1200);
    expect((await row(k, E1)).sealed_at && !(await k.db()).crm_communications.find(x => x.summary === 'It was 615').sealed_at && await p.locator('#dySeal').count() === 1, '1: it is open until he seals that too');
    await go('diary'); expect(await p.locator(`[data-dy="${E2}"] .pill:has-text("Sealed")`).count() === 0 && !/locked/i.test(await text('#dyPage')), '1: the list says which are sealed, and nothing says locked'); await k.ctx.close();
  });
  await part('2', async () => {   // changed on another device while the page was open
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded('live')); await go('diary/' + E3);
    await k.rpc('agent_diary_edit', { p_id: E3, p: { words: 'Changed on the laptop' }, p_was: { words: 'Only the other home' }, p_visit: E1 }); await p.click('#dySeal'); await p.click('#dySealGo'); await wait(1000);
    expect(!(await sealed(k)).length && /changed while you had it open/.test(await text('#dySayBox')) && /Changed on the laptop/.test(await text('#dyEntry')), '2: words he never saw are not sealed');
    expect(/Earlier wordings 1/.test(await text('#dyEarlier')) && /Only the other home/.test(await p.$eval('#dyEarlier', e => e.textContent)), '2: what it said before is under it');
    await k.set({ mockRpcError: { name: 'agent_diary_seal', message: 'Busy, try again' } }); await p.click('#dySeal'); await p.click('#dySealGo'); await wait(500); expect(!(await sealed(k)).length && /busy|try again/i.test(await text('#dySealBox')), '2: a seal that fails says so'); await k.ctx.close();
  });
  await part('3', async () => {   // offered only once it has sold
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded('under_offer')); await go('', 1800); expect(!/Seal this home's diary/.test(await text('main')), '3: nothing offered under offer');
    await k.signIn(seeded('sold')); await go('', 1800); const li = p.locator('li:has-text("Seal this home\'s diary?")'); out.home = (await li.innerText()).replace(/\s+/g, ' ');
    expect(await li.count() === 1 && /12 Example Street/.test(out.home) && /It has sold, and 2 entries aren't sealed/.test(out.home), '3: Home offers it: ' + out.home); await k.shot('seal_home'); expect(!(await sealed(k)).length, '3: and seals nothing');
    await li.locator('text=Not now').click(); await wait(1200); expect(await li.count() === 0 && !(await sealed(k)).length, '3: "Not now" takes it off Home, sealing nothing');
    await go('properties/' + ID.P12, 1800); expect(await p.locator('[data-dyoffer]').count() === 1, '3: its own page still has it'); const h = await p.$eval('#stgTile', e => e.textContent); expect(/Stage history \(1\)/.test(h), '3: "Not now" is not a move in the stage history: ' + h.slice(0, 200));
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.properties[0], { stage: 'settled', stage_at: new Date(Date.now() + 1000).toISOString() }); localStorage.setItem('mockdb', JSON.stringify(d)); });
    await go('', 1800); expect(await li.count() === 1 && /It has settled/.test(await li.innerText()), '3: asked once more at settlement');
    await li.locator('text=Choose').click(); await wait(1200); expect(await k.where() === 'diary/seal/' + ID.P12, '3: Choose opens the list'); await k.ctx.close();
  });
  for (const scheme of ['light', 'dark']) await part('4 ' + scheme, async () => {   // the list
    const k = await K.kit(b, errs, { scheme }), { p, wait, text, go } = k; await k.signIn(seeded('sold')); await go('diary/seal/' + ID.P12);
    const on = id => p.isChecked(`[data-dyseal="${id}"] input`); expect(await p.locator('[data-dyseal]').count() === 2 && await on(E1) && !(await on(E2)) && /Also about 14 Example Street/.test(await text(`[data-dyseal="${E2}"]`)), '4: the likely one ticked; one about another home too left for him');
    expect(/Correction: It was 610/.test(await text(`[data-dyseal="${E1}"]`)) && await text('#dySealGo') === 'Seal 1 entry', '4: its correction shown, and the button counts'); await k.shot('seal_list'); expect(!(await k.side()), '4: no sideways scroll');
    expect(await p.$$eval('.dy-tick', l => l.every(x => x.getBoundingClientRect().height >= 44)), '4: big enough for a thumb');
    await p.click('#dyTickNone'); expect(await p.isDisabled('#dySealGo'), '4: none ticked, nothing to seal'); await p.click('#dyTickAll'); expect(await text('#dySealGo') === 'Seal 2 entries', '4: all'); await p.click(`[data-dyseal="${E2}"]`);
    await k.rpc('agent_diary_edit', { p_id: E4, p: { words: 'It was 612' }, p_was: { words: 'It was 610' }, p_visit: E1 }); await p.click('#dySealGo'); await wait(1200);
    expect(!(await sealed(k)).length && /One changed while this was open/.test(await text('#dySayBox')) && /It was 612/.test(await text('#dySealPage')), '4: changed since: left open, and shown again'); expect(!(await on(E2)) && !(await on(E1)) && /Changed: read it again/.test(await text(`[data-dyseal="${E1}"]`)) && await p.isDisabled('#dySealGo'), '4: and neither is ticked for him');
    await p.click(`[data-dyseal="${E1}"]`); await p.click('#dySealGo'); await wait(1500); expect(JSON.stringify(await sealed(k)) === JSON.stringify([E1, E4].sort()) && await k.where() === 'properties/' + ID.P12, '4: sealed, and back to the property');
    expect(/1 entry isn't sealed/.test(await p.$eval('[data-dyoffer]', e => e.textContent)), '4: the one he left is still offered there');
    await go('diary/seal/' + ID.P12); await p.click('#dySealLater'); await wait(1200); expect(await k.where() === 'properties/' + ID.P12, '4: "Not now" goes back'); await k.ctx.close();
  });
  await part('5', async () => {   // no signal, and a database without 116
    const k = await K.kit(b, errs), { p, text, go } = k; await k.signIn(seeded('sold')); await k.set({ fakeOffline: '1', mockOffline: '1' }); await go('diary/seal/' + ID.P12); expect(/signal/i.test(await text('main')) && !(await p.$('#dySealGo')), '5: it says it needs signal: ' + (await text('main')).slice(0, 160));
    await k.set({ fakeOffline: null, mockOffline: null, mockFaultRpc: 'agent_diary_seal_offers' }); await go('properties/' + ID.P12, 1800); expect(await p.locator('[data-dyoffer]').count() === 0 && /Jo said 600/.test(await p.$eval('[data-dyblock]', e => e.textContent)), '5: an offer that can\'t be read never hides the Diary'); await k.ctx.close();
  });
  await part('6', async () => {   // his ticks stay his; and nothing goes while words are on their way in another tab
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded('sold')); await go('diary/seal/' + ID.P12); const on = id => p.isChecked(`[data-dyseal="${id}"] input`), tick = id => p.click(`[data-dyseal="${id}"]`);
    await tick(E1); await tick(E2); await k.rpc('agent_diary_edit', { p_id: E2, p: { words: 'Both homes, twice' }, p_was: { words: 'Both homes in one call' }, p_visit: E1 }); await p.click('#dySealGo'); await wait(1200);
    expect(/Read it again, then tick it/.test(await text('#dySayBox')) && !(await on(E1)) && !(await on(E2)), '6: the one he unticked stays unticked');
    const q = await k.ctx.newPage(), typed = async w => { await q.goto('https://packages.dunnerstunner.co.nz/portal/diary/' + E1 + '/edit'); await q.waitForSelector('#dyWords'); await wait(700); await k.set({ mockSlowRpc: { agent_diary_edit: 5000 } }); await q.fill('#dyWords', w); await wait(1300); };
    await tick(E1); await typed('Typed in the other tab'); await p.click('#dySealGo'); await wait(1500); expect(!(await sealed(k)).length && /Nothing is sealed yet: one you ticked has changes here still to save/.test(await text('#dySayBox')) && await p.isDisabled(`[data-dyseal="${E1}"] input`), '6: the list: not while words are on their way: ' + await text('#dySayBox'));
    await wait(4500); await k.set({ mockSlowRpc: null }); expect((await row(k, E1)).summary === 'Typed in the other tab', '6: they get there');
    // drawn again for that reason: another he had ticked, reworded elsewhere meanwhile, isn't ticked until he has read it; nor does "Try again" tick any
    await go('diary/seal/' + ID.P12); if (!(await on(E1))) await tick(E1); await tick(E2); await k.rpc('agent_diary_edit', { p_id: E2, p: { words: 'Both homes, reworded' }, p_was: { words: 'Both homes, twice' }, p_visit: E3 }); await typed('Typed there again'); await p.click('#dySealGo'); await wait(1500);
    expect(!(await sealed(k)).length && !(await on(E1)) && !(await on(E2)) && /Changed: read it again/.test(await text(`[data-dyseal="${E2}"]`)) && await p.isDisabled('#dySealGo'), '6: reworded elsewhere: he reads it before it can go'); await wait(4500); await k.set({ mockSlowRpc: null });
    await go('diary/seal/' + ID.P12); if (await on(E1)) await tick(E1); await tick(E2); await k.rpc('agent_diary_edit', { p_id: E2, p: { words: 'Both homes, and again' }, p_was: { words: 'Both homes, reworded' }, p_visit: E3 }); await k.set({ mockFaultRpc: 'agent_diary_list' }); await p.click('#dySealGo'); await wait(1200); expect(await p.locator('#dyAgain').count() === 1, '6: it couldn\'t be read again');
    await k.set({ mockFaultRpc: null }); await p.click('#dyAgain'); await wait(1200); expect(!(await on(E1)) && !(await on(E2)) && /Read it again, then tick it/.test(await text('#dySayBox')) && /Changed: read it again/.test(await text(`[data-dyseal="${E2}"]`)), '6: "Try again" remembers what he had ticked, and what to read');
    await go('diary/' + E1); await p.click('#dySeal'); await wait(400); await typed('And once more'); await p.click('#dySealGo'); await wait(1000); expect(!(await sealed(k)).length && /hasn't reached your records/.test(await text('#dySealBox')), '6: the entry: the same'); await wait(4500); await k.set({ mockSlowRpc: null }); await q.close();
    // a slow drawing of the page, left and opened again, never lands over his ticks
    const nav = to => p.evaluate(to => { history.pushState({ portal: to }, '', '/portal/' + to); dispatchEvent(new PopStateEvent('popstate', { state: { portal: to } })); }, to); await go('diary/' + E2);
    await k.set({ mockSlowRpc: { agent_diary_list: 3500 } }); await nav('diary/seal/' + ID.P12); await wait(400); await nav('diary/' + E2); await wait(300); await k.set({ mockSlowRpc: null }); await nav('diary/seal/' + ID.P12); await p.waitForSelector(`[data-dyseal="${E1}"]`); await p.click('#dyTickNone'); await tick(E2); await wait(4000); expect(!(await on(E1)) && await on(E2), '6: a slow drawing never lands over his ticks');
    // sealed on another device meanwhile
    await go('diary/seal/' + ID.P12); if (!(await on(E1))) await tick(E1); const e = (await k.rpc('agent_diary_get', { p_id: E1 })).data; await k.rpc('agent_diary_seal', { p_items: [{ id: E1, seen: e.seen }] }); await p.click('#dySealGo'); await p.waitForFunction(() => /Sealed already\./.test(document.body.innerText)); await k.ctx.close();
  });
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1));
})();
