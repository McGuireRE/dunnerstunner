// Deleting a Diary entry that isn't sealed (116; onboarding/DIARY-PLAN.md), against the mock database, with made-up people and places only. Covers: a
// call tapped by mistake, and Undo beside it, on a person's, a lead's and a home's page; Delete asks first and "Keep it" leaves everything, Edit included;
// deleted, it is off the Diary, the person, the home and search, and "last in touch" goes back; its page says so and puts it back; "Deleted entries" at the
// foot of the Diary, only when there are some; its corrections go and come back with it, and one can go alone; one that changed since isn't deleted; a
// sealed one has no Delete; the next step goes too; words not saved yet; every page of a deleted entry says so; a held key can't delete; a refusal and no
// signal say so; 390 px with no sideways scroll, light and dark.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const E1 = '77777777-7777-4777-8777-777777777771', E2 = '77777777-7777-4777-8777-777777777772', C1 = '77777777-7777-4777-8777-777777777774', C2 = '77777777-7777-4777-8777-777777777775';
function seeded() {
  const s = K.seed(), at = n => new Date(Date.now() - n * 864e5).toISOString(), m = (id, n, summary, corrects) => ({ id, channel: corrects ? 'note' : 'call', direction: corrects ? 'internal' : 'out', occurred_at: at(n), day_only: false, summary, source: 'diary', client_key: id, pre_diary: false, corrects: corrects || null, attachments: [], created_at: at(n) });
  const l = (id, e, o) => Object.assign({ id, communication_id: e, contact_id: null, property_id: null, lead_id: null, offer_id: null, role: 'about', gone: {} }, o);
  s.crm_communications.push(m(E1, 3, 'Jo said 600 <i>firm</i>'), m(E2, 4, 'Second call'), m(C1, 2, 'It was 610', E1), m(C2, 1, 'No, 620', E1));
  s.crm_communication_links.push(l('L1', E1, { contact_id: ID.JO }), l('L2', E1, { property_id: ID.P12 }), l('L3', E2, { contact_id: ID.JO }), l('L4', C1, { contact_id: ID.JO }), l('L5', C2, { contact_id: ID.JO }));
  s.crm_contacts.find(c => c.id === ID.JO).last_contacted_at = s.crm_communications.find(x => x.id === E1).occurred_at; return s;
}
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { if (process.argv[2] && !n.startsWith(process.argv[2])) return; try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
  const row = async (k, id) => (await k.db()).crm_communications.find(x => x.id === id), gone = async k => (await k.db()).crm_communications.filter(x => x.removed_at).map(x => x.id).sort().join(), last = async (k, id) => (await k.db()).crm_contacts.find(c => c.id === id).last_contacted_at || null;
  const del = id => `[data-dydel="${id}"] [data-dydelgo]`, yes = '[data-dydelyes]';

  await part('1', async () => {   // tapped by mistake, on each page that has the chips
    const k = await K.kit(b, errs), { p, wait, text, go } = k; const s0 = K.seed(); s0.crm_contacts.find(c => c.id === ID.JO).last_contacted_at = s0.crm_communications[0].occurred_at; await k.signIn(s0); let n1 = 0;
    for (const [path, tap, who] of [['people/' + ID.JO, '[data-dytap="call"]', ID.JO], ['leads/' + ID.LEAD, '[data-touch="call"]', ID.ARI], ['properties/' + ID.P12, '[data-dytap="call"]', null]]) {
      await go(path, 1800); const n = (await k.db()).crm_communications.length, was = who && await last(k, who); await p.evaluate(s => { let e = document.querySelector(s); while (e) { if (e.tagName === 'DETAILS') e.open = true; e = e.parentElement; } }, tap); expect(!(await p.$('[data-dyundo]')), '1: no Undo before a tap: ' + path);
      await p.click(tap); await wait(1600); const u = p.locator('[data-dyundo]'); out['undo ' + path.split('/')[0]] = await u.count() && await u.innerText();
      expect(await u.count() === 1 && /^Undo$/.test(await u.innerText()) && /^Call logged\. Undo$/.test(await text('[data-dyjust]')) && Math.abs((await u.boundingBox()).y - (await p.locator(tap).boundingBox()).y) < 260 && (await k.db()).crm_communications.length === n + 1, '1: Undo is beside the call he just tapped: ' + path); if (path[0] === 'l') await k.shot('delete_undo');
      await u.click(); await wait(1600); expect((await gone(k)).split(',').length === ++n1 && !(await p.$('[data-dyundo]')) && (!who || await last(k, who) === was), '1: gone in one tap, and last in touch as it was: ' + path + ' ' + await gone(k));
      expect(await p.locator('[data-dyblock] li[data-dy]').count() === (path[0] === 'l' || path.startsWith('pr') ? 0 : 1) || path.startsWith('pr'), '1: off the page: ' + path); expect(!(await k.side()), '1: no sideways scroll: ' + path); }
    await k.ctx.close();
  });
  for (const scheme of ['light', 'dark']) await part('2 ' + scheme, async () => {   // from its own page
    const k = await K.kit(b, errs, { scheme }), { p, wait, text, go } = k; await k.signIn(seeded()); await go('diary'); expect(!/Deleted entries/.test(await text('#dyPage')), '2: nothing deleted, nothing said');
    await go('diary/' + E1); await p.click(del(E1)); await wait(200); const ask = await text(`[data-dydel="${E1}"]`); expect(/Delete this entry\?/.test(ask) && /with the 2 corrections under it/.test(ask) && /put it back later from Deleted entries/.test(ask) && !(await gone(k)), '2: it asks first: ' + ask); await k.shot('delete_ask'); expect(!(await k.side()), '2: no sideways scroll');
    await p.click('[data-dydelno]'); await wait(150); await p.focus(del(E1)); await p.keyboard.down('Enter'); await wait(300); await p.keyboard.down('Enter'); await p.keyboard.down('Enter'); await p.keyboard.up('Enter'); await wait(400); expect(!(await gone(k)), '2: a held key only asks');
    await p.click('[data-dydelno]'); await p.click(del(E1)); await p.click(yes); await wait(700);
    expect(await gone(k) === [E1, C1, C2].sort().join() && await text('#dyState') === 'Deleted' && /Jo said 600 <i>firm<\/i>/.test(await text('#dyGone')) && /No, 620/.test(await text('#dyGone')) && !(await p.$('#dyGone i')), '2: gone with its corrections, and the page says so'); await k.shot('delete_done'); expect(!(await k.side()), '2: no sideways scroll there');
    expect(await last(k, ID.JO) === (await row(k, E2)).occurred_at, '2: last in touch is the call before'); for (const s of ['edit', 'tags', 'gaps', 'account']) { await go(`diary/${E1}/${s}`); expect(await p.locator('#dyBack').count() === 1 && !(await p.$('textarea')), '2: its ' + s + ' page says it is deleted'); }
    await go('people/' + ID.JO, 1800); expect(!/600/.test(await text('#ppDiary')) && /Second call/.test(await text('#ppDiary')), '2: off the person'); const f = await k.rpc('agent_search', { p_q: 'firm', p_opts: {} }); expect(!/firm/.test(JSON.stringify((f.data || {}).found)), '2: off the search');
    await go('diary'); expect(!/600/.test(await text('#dyList')) && await text('#dyDeleted') === 'Deleted entries (1)', '2: off the Diary, counted at its foot: ' + await text('#dyDeleted')); await p.click('#dyGoneGo'); await wait(700);
    expect(/600/.test(await text('#dyList')) && await p.locator('#dyList li[data-dy]').count() === 1 && await p.locator('[data-dyf][aria-pressed="true"]').count() === 0 && /Open one to put it back/.test(await text('#dyGoneSay')) && !(await text('#dyDeleted')), '2: the deleted ones, and only those'); await k.shot('delete_list');
    await p.click(`[data-dy="${E1}"] .dy-row`); await wait(900); await p.click('#dyBack'); await wait(900); expect(!(await gone(k)) && await text('#dyState') === 'Not sealed' && await p.locator('.dy-corr').count() === 2 && await last(k, ID.JO) === (await row(k, E1)).occurred_at, '2: back as it was, corrections too');
    await go('diary'); expect(/600/.test(await text('#dyList')) && !(await text('#dyDeleted')), '2: on the Diary again'); await k.ctx.close();
  });
  await part('3', async () => {   // one correction alone; changed since; sealed
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go('diary/' + E1); await p.click(del(C2)); await wait(150); expect(/Delete this correction\?/.test(await text(`[data-dydel="${C2}"]`)), '3: asks about the correction');
    await p.click('[data-dydelno]'); await p.click(`[data-dydel="${C2}"] a, [data-dydel="${C2}"] [data-plink]`); await wait(800); expect(await k.where() === `diary/${C2}/edit`, '3: Edit still works after "Keep it"'); await go('diary/' + E1);
    await p.click(del(C2)); await p.click(yes); await wait(900); expect(await gone(k) === C2 && await p.locator('.dy-corr').count() === 1 && await text('#dyState') === 'Not sealed', '3: only the correction');
    await k.rpc('agent_diary_edit', { p_id: E1, p: { words: 'Changed on the laptop' }, p_was: { words: 'Jo said 600 <i>firm</i>' }, p_visit: E2 }); await p.click(del(E1)); await p.click(yes); await wait(900);
    expect(await gone(k) === C2 && /wasn't deleted/.test(await text('#dySayBox')) && /Changed on the laptop/.test(await text('#dyEntry')), '3: words he hasn\'t read are not deleted');
    await p.click(del(E1)); await p.click(yes); await wait(700); await go('diary/' + C2); await p.click('#dyBack'); await wait(500); expect(/Put that back first/.test(await text('#dyGone')) && (await gone(k)).includes(C2), '3: not a correction before its entry');
    await go('diary/' + E1); await p.click('#dyBack'); await wait(700); expect(await gone(k) === C2, '3: the one deleted before stays deleted');
    const sn = (await k.rpc('agent_diary_get', { p_id: E1 })).data.seen; await k.rpc('agent_diary_seal', { p_items: [{ id: E1, seen: sn }] }); await go('diary/' + E1); expect(await text('#dyState') === 'Sealed' && !(await p.$('[data-dydel]')), '3: sealed: no Delete');
    const r = await k.rpc('agent_diary_delete', { p_id: E1, p_seen: sn }); expect(/This entry is sealed, so it can't be deleted/.test(r.err || ''), '3: and the database refuses'); await k.ctx.close();
  });
  await part('4', async () => {   // its next step; a refusal; no signal; words not saved yet
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go('diary');
    const a0 = (await k.rpc('agent_diary_add', { p: { client_key: '99999999-9999-4999-8999-999999999991', channel: 'call', words: 'With a step', tags: [{ kind: 'person', id: ID.JO }], step: { title: 'Ring again', due_on: new Date(Date.now() + 2 * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) } } })); expect(!a0.err, '4: added: ' + a0.err); const a = a0.data;
    await go('diary/' + a.id); await k.set({ mockRpcError: { name: 'agent_diary_delete', message: 'Busy, try again' } }); await p.click(del(a.id)); expect(/with its next step/.test(await text(`[data-dydel="${a.id}"]`)), '4: says its next step goes'); await p.click(yes); await wait(500);
    expect(!(await gone(k)) && /busy|try again/i.test(await text(`[data-dydel="${a.id}"]`)), '4: a refusal says so'); await k.set({ mockRpcError: null }); await k.signal(false); await p.click(yes); await wait(500); expect(/signal/i.test(await text(`[data-dydel="${a.id}"]`)) && !(await gone(k)), '4: no signal says so'); await k.signal(true);
    await p.click(yes); await wait(800); expect(await gone(k) === a.id && !(await k.db()).crm_tasks.some(t => t.communication_id === a.id), '4: gone, with its next step'); await p.click('#dyBack'); await wait(800); expect((await k.db()).crm_tasks.some(t => t.communication_id === a.id && t.title === 'Ring again') && /Ring again/.test(await text('#dyEntry')), '4: both back');
    // he empties the box instead of deleting: that can't be saved, and doesn't stand in the way
    await go(`diary/${C1}/edit`); await p.fill('#dyWords', ''); await wait(1500); await go('diary/' + E1); expect(await p.locator('[data-dylate]').count() === 1, '4: words that can\'t go are shown'); await p.click(del(C1)); await wait(500); expect(/hasn't saved goes for good/.test(await text(`[data-dydel="${C1}"]`)), '4: it says they go');
    await p.click(yes); await wait(900); expect(await gone(k) === C1 && !(await p.$('[data-dylate]')), '4: deleted, and nothing left waiting');
    // deleted on another device while words for it wait here
    await go(`diary/${E2}/edit`); await k.signal(false); await p.fill('#dyWords', 'Second call, and more'); await wait(900); await k.set({ mockOffline: null, fakeOffline: null }); const g2 = (await k.rpc('agent_diary_get', { p_id: E2 })).data; await k.rpc('agent_diary_delete', { p_id: E2, p_seen: g2.seen }); await k.signal(true); await wait(1500); await go('diary/' + E2);
    expect(/Changed here, but deleted before this was saved/.test(await text('#dyGone')) && /Second call, and more/.test(await text('#dyGone')), '4: his words aren\'t lost: ' + (await text('#dyGone')).slice(0, 300)); await p.click('#dyBack'); await wait(1200); await go(`diary/${E2}/edit`, 2500); expect(await p.inputValue('#dyWords') === 'Second call, and more', '4: back, with them in the box'); await wait(1500);
    out.after = (await row(k, E2)).summary; await k.ctx.close();
  });
  await part('5', async () => {   // a slow or lost answer; Undo, then the chip again; the words typed for it; where the Diary opens after putting one back
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seeded()); await go('diary/' + E2); await k.set({ mockSlowRpc: { agent_diary_delete: 1500 } }); await p.click(del(E2)); await p.click(yes); await wait(200);
    expect(await p.isDisabled('[data-dydelno]'), '5: "Keep it" can\'t say otherwise while it goes'); await wait(2000); expect(await text('#dyState') === 'Deleted', '5: and then it says so'); await k.set({ mockSlowRpc: null }); await p.click('#dyBack'); await wait(700);
    await k.set({ mockLoseReply: 'agent_diary_delete' }); await p.click(del(E2)); await p.click(yes); await wait(700); expect(await gone(k) === E2 && /signal/i.test(await text(`[data-dydel="${E2}"]`)), '5: deleted, but the answer was lost'); await k.set({ mockLoseReply: null });
    await p.click('[data-dydelno]'); await wait(800); expect(await text('#dyState') === 'Deleted', '5: "Keep it" then reads it again, and says it is deleted'); await p.click('#dyBack'); await wait(700);
    await k.set({ mockSlowRpc: { agent_diary_seal: 1500 } }); await p.click('#dySeal'); await p.click('#dySealGo'); await wait(300); expect(await p.isDisabled('#dySealNo'), '5: nor "Not yet" while it seals'); await wait(2000); expect(await text('#dyState') === 'Sealed', '5: sealed'); await k.set({ mockSlowRpc: null });
    await go('diary/' + E1); await p.click(del(E1)); await p.click(yes); await wait(700); await go('diary'); await p.click('#dyGoneGo'); await wait(600); await p.click(`[data-dy="${E1}"] .dy-row`); await wait(800); await p.click('#dyBack'); await wait(800); await p.goBack(); await wait(1200);
    expect(!(await p.$('#dyGoneSay')) && /600/.test(await text('#dyList')) && await p.getAttribute('[data-dyf=""]', 'aria-pressed') === 'true', '5: the Diary after putting one back shows it, not the deleted ones');
    await go('leads/' + ID.LEAD, 1800); await p.fill('#ldTouchSum', 'Left a card'); await p.click('[data-touch="call"]'); await wait(1300); await p.click('[data-dyundo]'); await wait(700); expect(await p.inputValue('#ldTouchSum') === 'Left a card', '5: Undo gives him the line he typed back');
    const n = (await k.db()).crm_communications.length; await p.click('[data-touch="letter"]'); await wait(1300); await p.click('[data-dyundo]'); await wait(300); await p.click('[data-touch="letter"]'); await wait(1300); expect((await k.db()).crm_communications.length === n + 2, '5: the same chip straight after Undo is a new one'); await k.ctx.close();
  });
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1));
})();
