// Changing a Diary entry before it is sealed (116; onboarding/DIARY-PLAN.md), with the shared keeper that saves as he types (113), against the mock
// database, with made-up people and places only. Covers: his words, how, the day and the time save themselves and the entry shows them, with what it said
// before kept once for each visit; a time that no longer fits the day is said, and never holds his words back; never a day after it was written down; a
// note to self can't be left empty; a meeting and a correction are words only; the same box changed on two devices asks him, and every wording is kept;
// no signal: his words wait on the device, show on the entry (also when it can't be read just now), are judged by that entry's own day whatever page is open, stop it being sealed, and go by themselves, after the app is opened again too; sealed on
// the other device first: his words are shown, never saved, and he can let them go; an approved account says so; 390 px, light and dark.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const E1 = '77777777-7777-4777-8777-777777777771', E2 = '77777777-7777-4777-8777-777777777772', E3 = '77777777-7777-4777-8777-777777777773', V = '99999999-9999-4999-8999-999999999999', day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
function seeded() {
  const s = K.seed(), at = n => new Date(Date.now() - n * 864e5).toISOString(), m = (id, n, summary, o) => Object.assign({ id, channel: 'call', direction: 'out', occurred_at: at(n), day_only: false, summary, source: 'diary', client_key: id, pre_diary: false, attachments: [], corrects: null, created_at: at(n) }, o);
  const l = (id, e, o) => Object.assign({ id, communication_id: e, contact_id: null, property_id: null, lead_id: null, offer_id: null, role: 'about', gone: {} }, o);
  s.crm_contacts[0].last_contacted_at = at(3); s.crm_communications.push(m(E1, 3, 'Jo said 600 <i>firm</i>'), m(E2, 2, 'It was 610', { channel: 'note', corrects: E1 }), m(E3, 4, 'Met at the gate', { channel: 'door_knock', source: 'met', met: { how: 'Door knock', sit: [] } }));
  s.crm_communication_links.push(l('L1', E1, { contact_id: ID.JO }), l('L2', E3, { property_id: ID.P12 })); return s;
}
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
  const row = async (k, id) => (await k.db()).crm_communications.find(x => x.id === id), early = async (k, id) => ((await k.db()).diary_earlier || []).filter(x => x.communication_id === id).map(x => x.words);

  for (const scheme of ['light', 'dark']) await part('1 ' + scheme, async () => {   // it saves as he types
    const k = await K.kit(b, errs, { scheme }), { p, wait, text, go } = k; await k.signIn(seeded()); await go('diary/' + E1); await p.click(`#dyEntry .dy-two [data-plink="diary/${E1}/edit"]`); await wait(1000);
    expect(await p.inputValue('#dyWords') === 'Jo said 600 <i>firm</i>' && await p.inputValue('#dyHowS') === 'call' && await p.inputValue('#dyDay') === day(3), '1: opens with what it holds');
    await p.fill('#dyWords', 'Jo said 620'); await wait(1400); expect((await row(k, E1)).summary === 'Jo said 620', '1: saved without a tap'); out.line = await text('#pKeepLine'); expect(/^Saved /.test(out.line), '1: and it says so: ' + out.line);
    await p.fill('#dyWords', 'Jo said 625, firm'); await wait(1400); expect(JSON.stringify(await early(k, E1)) === JSON.stringify(['Jo said 600 <i>firm</i>']), '1: one visit keeps one earlier wording');
    await p.selectOption('#dyHowS', 'meeting'); await wait(500); await p.fill('#dyDay', day(6)); await p.locator('#dyDay').blur(); await wait(500); let r = await row(k, E1); expect(r.channel === 'meeting' && new Date(r.occurred_at).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) === day(6), '1: how and the day');
    await p.fill('#dyTime', ''); await p.locator('#dyTime').blur(); await wait(500); expect((await row(k, E1)).day_only === true, '1: no time noted'); await p.fill('#dyTime', '15:40'); await p.locator('#dyTime').blur(); await wait(500); expect((await row(k, E1)).day_only === false, '1: a time');
    expect((await k.db()).crm_contacts.find(x => x.id === ID.JO).last_contacted_at === (await row(k, E1)).occurred_at, '1: last in touch follows');
    await k.shot('edit'); expect(!(await k.side()), '1: no sideways scroll'); expect(await p.$$eval('#dyEdit textarea, #dyEdit select, #dyEdit input', l => l.every(e => e.labels && e.labels.length)), '1: every box has its label');
    await p.click('#dyEdit .dy-top [data-plink]'); await wait(1200); expect(await k.where() === 'diary/' + E1 && /Jo said 625, firm/.test(await text('#dyEntry')) && /In person/.test(await text('#dyEntry .dy-h')) && /Last changed/.test(await text('#dyEntry')), '1: Done goes back to it: ' + await k.where() + ' ' + await text('#dyEntry'));
    await p.click('#dyEarlier summary'); await wait(200); expect(/Call, /.test(await text('#dyEarlier')) && /Jo said 600 <i>firm<\/i>/.test(await text('#dyEarlier')) && !(await p.$('#dyEarlier i')), '1: what it said before, how and when, as text'); await k.shot('edited'); await k.ctx.close();
  });
  await part('2', async () => {   // what can't be used yet never holds his words back
    const k = await K.kit(b, errs), { p, wait, text, go } = k, s = seeded(), m = s.crm_communications.find(x => x.id === E1); m.created_at = new Date().toISOString(); m.occurred_at = new Date(day(3) + 'T10:59:00Z').toISOString();   // 11:59pm in summer, 10:59pm in winter
    await k.signIn(s); await go(`diary/${E1}/edit`); const t0 = await p.inputValue('#dyTime'); expect(t0 >= '22:59', '2: a late time: ' + t0);
    await p.fill('#dyWords', 'New words'); await p.fill('#dyDay', day(0)); await p.locator('#dyDay').blur(); await wait(1500); let r = await row(k, E1);
    if (new Date().toLocaleTimeString('en-GB', { timeZone: 'Pacific/Auckland' }) < t0) expect(r.summary === 'New words' && /still to come|after you wrote/.test(await text('#dyEdit')) && new Date(r.occurred_at).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) === day(3), '2: the words are saved, the day waits and says why: ' + r.summary + ' / ' + (await text('#dyEdit')).slice(-300));
    await go(`diary/${E3}/edit`); expect(!(await p.$('#dyHowS')) && !(await p.$('#dyDay')), '2: a meeting: only its words'); await go(`diary/${E2}/edit`); expect(!(await p.$('#dyHowS')) && /Edit the correction/.test(await text('#dyEdit')), '2: a correction: only its words');
    await p.fill('#dyWords', ' '); await wait(1400); expect((await row(k, E2)).summary === 'It was 610' && /write a few words first/i.test(await text('#dyEdit')), '2: a correction can\'t be left empty'); await p.fill('#dyWords', 'It was 615'); await wait(1400); expect((await row(k, E2)).summary === 'It was 615', '2: until it says something');
    await go('diary/' + E1); expect(/It was 615/.test(await text('#dyEntry')), '2: and its entry shows it'); await k.ctx.close();
  });
  await part('3', async () => {   // two devices
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go(`diary/${E1}/edit`); await p.fill('#dyWords', 'Phone one'); await wait(1400);
    await k.rpc('agent_diary_edit', { p_id: E1, p: { words: 'Laptop two' }, p_was: { words: 'Phone one' }, p_visit: V }); await p.fill('#dyWords', 'Phone three'); await wait(1500);
    expect((await row(k, E1)).summary === 'Laptop two' && /Laptop two/.test(await text('[data-kpclash]')), '3: both shown, nothing written over'); await k.shot('edit_two'); await p.click('[data-kpclash] [data-how="mine"]'); await wait(1200);
    expect((await row(k, E1)).summary === 'Phone three', '3: he keeps this one'); out.kept = await early(k, E1); expect(JSON.stringify(out.kept) === JSON.stringify(['Jo said 600 <i>firm</i>', 'Phone one', 'Laptop two']), '3: every wording is kept: ' + JSON.stringify(out.kept)); await k.ctx.close();
  });
  await part('4', async () => {   // no signal
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go(`diary/${E1}/edit`); await k.signal(false); await p.fill('#dyWords', 'Typed in the car'); await wait(1400); expect((await row(k, E1)).summary !== 'Typed in the car', '4: not sent'); out.off = await text('#pKeepLine');
    await k.set({ fakeOffline: null, mockOffline: null, mockFailRpc: 'agent_diary_edit', mockRpcError: { name: 'agent_diary_get', message: 'Busy, try again' } }); await go('diary/' + E1); expect(await p.locator('#dyNoGo').count() === 1 && /not saved yet/.test(await text('main')) && /Typed in the car/.test(await text('main')), '4: an entry that can\'t be read just now still shows his words');
    await k.set({ mockRpcError: null }); await go('diary/' + E1); expect(/not saved yet/.test(await text('[data-dylate]')) && /Typed in the car/.test(await text('[data-dylate]')), '4: the entry shows what is still on this device'); await k.shot('edit_waiting');
    await p.click('#dySeal'); await wait(600); expect(!(await p.$('#dySealGo')) && /hasn't reached your records/.test(await text('#dySealBox')), '4: and it can\'t be sealed without it');
    await k.set({ mockFailRpc: null }); await go('', 1800); await wait(1500); expect((await row(k, E1)).summary === 'Typed in the car', '4: the app opened again with signal sends it by itself'); await k.ctx.close();
  });
  await part('4b', async () => {   // each entry is judged by its own day, whatever page is open
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go(`diary/${E1}/edit`); await k.signal(false); await p.fill('#dyWords', 'With a day that can\'t be'); await p.fill('#dyDay', day(1)); await p.locator('#dyDay').blur(); await wait(1400);
    await k.set({ fakeOffline: null, mockOffline: null }); await go('', 1800); await wait(1500); let r = await row(k, E1); expect(r.summary === 'With a day that can\'t be' && new Date(r.occurred_at).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) === day(3), '4b: opened again: the words go, the day waits: ' + r.summary);
    await go(`diary/${E1}/edit`); expect(await p.inputValue('#dyDay') === day(1) && /after you wrote this down/.test(await text('#dyEdit')), '4b: and it says why'); await p.fill('#dyDay', day(3)); await p.locator('#dyDay').blur(); await wait(600);
    await k.signal(false); await p.fill('#dyTime', '00:01'); await p.locator('#dyTime').blur(); await wait(500); await k.set({ fakeOffline: null, mockOffline: null }); await p.evaluate(id => { history.pushState({ portal: `diary/${id}/edit` }, '', `/portal/diary/${id}/edit`); dispatchEvent(new PopStateEvent('popstate', { state: { portal: `diary/${id}/edit` } })); }, E3); await wait(1200);
    expect(/Met at the gate/.test(await p.inputValue('#dyWords')), '4b: on an older entry'); await k.signal(true); await wait(1500); r = await row(k, E1); expect(new Date(r.occurred_at).toLocaleTimeString('en-GB', { timeZone: 'Pacific/Auckland', hour: '2-digit', minute: '2-digit' }) === '00:01', '4b: the other one\'s time still goes: ' + r.occurred_at); await k.ctx.close();
  });
  await part('5', async () => {   // sealed on the other device while his words waited here
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go(`diary/${E1}/edit`); await k.signal(false); await p.fill('#dyWords', 'Too late'); await wait(1400);
    await k.set({ fakeOffline: null, mockOffline: null, mockRpcError: { name: 'agent_diary_edit', message: 'Busy, try again' } }); const e = (await k.rpc('agent_diary_get', { p_id: E1 })).data; await k.rpc('agent_diary_seal', { p_items: [{ id: E1, seen: e.seen }] }); await k.set({ mockRpcError: null });
    await go('diary/' + E1); expect(/sealed before this was saved/.test(await text('[data-dylate]')) && /Too late/.test(await text('[data-dylate]')), '5: his words are shown, and why they can\'t go in'); expect((await row(k, E1)).summary === 'Jo said 600 <i>firm</i>', '5: the sealed words stand');
    await p.click('[data-dylet]'); expect(await p.locator('[data-dylate]').count() === 1, '5: it asks once more'); await p.click('[data-dylet]'); await wait(300); await go('diary/' + E1); expect(await p.locator('[data-dylate]').count() === 0, '5: let go'); await k.ctx.close();
  });
  await part('6', async () => {   // an approved account
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go('diary/' + E1); let e = (await k.rpc('agent_diary_get', { p_id: E1 })).data; e = (await k.rpc('agent_diary_account_edit', { p_id: E1, p_from: null, p_body: 'Jo wants 600.', p_basis: e.basis })).data; await k.rpc('agent_diary_account_approve', { p_account: e.versions[0].id });
    await go(`diary/${E1}/edit`); await p.fill('#dyWords', 'Jo said 640'); await wait(1400); await go('diary/' + E1); expect(/or changed it, since the account was approved/.test(await text('#dyApStale')), '6: changed since: it says so');
    await go(`diary/${E1}/edit`); await p.fill('#dyWords', 'Jo said 600 <i>firm</i>'); await wait(1400); await go('diary/' + E1); expect(!(await p.$('#dyApStale')), '6: put back: the approval stands'); await k.ctx.close();
  });
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1));
})();
