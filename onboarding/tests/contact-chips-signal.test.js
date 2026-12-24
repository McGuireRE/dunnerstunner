// 085 Contact chips with no signal: a meeting kept in quick capture's own store and sent once by itself; the page opened from closed; a
// reply lost after the save; a look-alike address and a refusal waiting for his tap; a capture kept before 085 still sends as a lead; a
// "Busy" answer sent again; the run's count while offline.
require('./contact-chips-kit.js')('contact-chips-signal', async T => {
  const { expect, out, mk, wait, go, db, at, text, side, chip, on, pic, tagsOf, part, kept, noSignal, AGENT } = T;
  const run = { kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 3 }, saves = p => p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]').filter(x => x === 'rpc:agent_met_save').length);
  const door = async (p, no, name, who, sit) => { await p.fill('#mtNo', no); if (name) await p.fill('#mtFirst', name); await chip(p, 'met_who', who); for (const s of sit || []) await chip(p, 'met_sit', s); };

  await part('1', async () => {
    const { ctx, p } = await mk({ run }); await go(p, 'leads/met', 1000); expect(!(await p.isVisible('#mtNoSig')), '1: with signal, no line'); await noSignal(ctx, p, true);
    expect(await text(p, '#mtNoSig') === 'No signal. Saves stay on this phone and send by themselves.' && await p.isVisible('#mtNoSig'), '1: no signal is said on the page');
    await door(p, '16', 'Jo', 'Neighbour', ['Downsizing']); const t0 = Date.now(); await p.click('#mtNext'); await wait(p, 800); out.kept = await text(p, '#bn-mtNext'); await pic(p, 'nosignal');
    expect(out.kept === 'Kept on this phone: 16 Sample Street, Jo. It sends when the signal is back.' && await text(p, '#mtSaid') === out.kept && /4 saved/.test(await text(p, '#mtRun')) && (await p.inputValue('#mtNo')) === '' && !(await side(p)), '1: kept, said, counted, ready for the next door: ' + out.kept);
    let k = await kept(p); expect(k.length === 1 && k[0].fn === 'agent_met_save' && k[0].state === 'waiting' && k[0].p.client_key === k[0].key && k[0].p.run.name === run.name, '1: kept in quick capture\'s store'); expect(/^1 capture kept on this phone\. It saves when the signal returns\./.test(await text(p, '#mtPage .cap-sum')) && /16 Sample Street, KenmureNeighbour/.test(await text(p, '#mtPage .cap-list')), '1: listed with who they are: ' + await text(p, '#mtPage [data-capbox]'));
    expect(!(await db(p)).crm_contacts.length, '1: nothing reached the database'); await wait(p, 1200); await noSignal(ctx, p, false); await wait(p, 1500);
    const d = await db(p), m = (d.crm_communications || [])[0]; expect(d.crm_contacts.length === 1 && m && Math.abs(Date.parse(m.occurred_at) - t0) < 1500 && tagsOf(d, d.crm_contacts[0].id).join() === 'Downsizing,Neighbour' && !(await kept(p)).length && !(d.leads || []).length, '1: sent by itself, once, at the time he tapped Save'); expect(await saves(p) === 1, '1: one send'); await ctx.close();
  });

  // the page opened from closed with no signal: the run, his own chips and Home from the phone
  await part('2', async () => {
    const { ctx, p } = await mk({ run }); await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.tap_list_extras = [{ id: 1, list: 'met_sit', item: 'Moving to Sample Bay', archived_at: null, hidden: false }, { id: 2, list: 'met_sit', item: 'Renting it out', archived_at: null, hidden: true }]; localStorage.setItem('mockdb', JSON.stringify(d)); });
    await go(p, 'leads/met', 1200); await p.evaluate(() => { localStorage.setItem('mockOffline', '1'); localStorage.setItem('fakeOffline', '1'); }); await go(p, 'leads/met', 1500); out.closed = await text(p, 'main');
    expect(/Run: Sample Street, Kenmure · 3 saved/.test(out.closed) && /Moving to Sample Bay/.test(out.closed) && !/Renting it out/.test(out.closed) && await p.isVisible('#mtNoSig') && !(await p.isVisible('#offBar')), '2: opened with no signal, with his own chips and none he hid: ' + out.closed.slice(0, 200));
    await door(p, '18', '', 'Might sell'); await p.click('#mtDone'); await wait(p, 1000); expect(await at(p) === '' && /Out and about\?/.test(await text(p, '#pHome')) && /1 capture kept/.test(await text(p, '#pHome')), '2: Save, done opens Home, which says one is kept'); await go(p, 'leads/met/event', 1000); expect(!!(await p.$('#mtName')), '2: a run can start with no signal');
    await noSignal(ctx, p, false); await wait(p, 2500); const d = await db(p); expect((d.leads || []).length === 1 && d.leads[0].contact_id, '2: sent as a lead when the signal came back'); await ctx.close();
  });

  // a reply lost on the way back: one person; Busy: sent again on the next round
  await part('3', async () => {
    const { ctx, p } = await mk({ run }); await go(p, 'leads/met', 1000); await p.evaluate(() => localStorage.setItem('mockLoseReply', 'agent_met_save')); await door(p, '20', 'Lee', 'Buyer'); await p.click('#mtNext'); await wait(p, 1200);
    expect(/Kept on this phone: 20 Sample Street, Lee/.test(await text(p, '#bn-mtNext')), '3: a lost reply is kept'); await p.click('#mtPage [data-cap-send]'); await wait(p, 1200); let d = await db(p); expect(d.crm_contacts.length === 1 && d.crm_communications.length === 1 && !(await kept(p)).length, '3: sent again with its key, one person');
    await noSignal(ctx, p, true); await door(p, '22', 'Max', 'Just met'); await p.click('#mtNext'); await wait(p, 700); await p.evaluate(() => localStorage.setItem('mockRpcError', JSON.stringify({ name: 'agent_met_save', message: 'Busy, try again' }))); await noSignal(ctx, p, false); await wait(p, 900);
    expect((await kept(p))[0].state === 'waiting', '3: Busy waits, it is not a refusal'); await p.evaluate(() => localStorage.removeItem('mockRpcError')); await p.click('#mtPage [data-cap-send]'); await wait(p, 1000); expect((await db(p)).crm_contacts.length === 2 && !(await kept(p)).length, '3: and sends on the next round'); await ctx.close();
  });

  // a look-alike address and a refusal, found when it sends: Home says so, both ways out work, "Open it" comes back to this screen
  await part('4', async () => {
    const { ctx, p } = await mk({ run: { ...run, name: 'Weak Rd, Kenmure' } }); await go(p, 'leads/met', 800); const closed = async () => { await p.evaluate(() => { localStorage.setItem('mockOffline', '1'); localStorage.setItem('fakeOffline', '1'); }); await go(p, 'leads/met', 1200); }; await closed(); await door(p, '5', 'Ana', 'Neighbour'); await p.check('#mtOwn'); await p.click('#mtNext'); await wait(p, 700); await noSignal(ctx, p, false); await wait(p, 1200);
    expect((await kept(p))[0].state === 'tap' && /looks like one on record as "5 Weak Road, Kenmure"/.test(await text(p, '#mtPage [data-capbox]')), '4: a look-alike waits for his tap'); await go(p, '', 1200); expect(/Kept capture: same place or a different property\?/.test(await text(p, '#pNeeds')), '4: and Home says so');
    await go(p, 'leads', 1200); await p.click('#ldList [data-cap-same]'); await wait(p, 1500); let d = await db(p); expect(d.crm_property_links.some(x => x.property_id === 'PW' && x.role === 'owner') && d.properties.length === 2 && !(await kept(p)).length, '4: Same place uses that record');
    await closed(); await door(p, '7', 'Bea', 'Just met', ['Call back']); await p.fill('#mtNote', 'Blue gate'); await p.click('#mtNext'); await wait(p, 700); await p.evaluate(() => localStorage.setItem('mockRpcError', JSON.stringify({ name: 'agent_met_save', message: 'That address is a property file in Removed. Bring it back first' }))); await noSignal(ctx, p, false); await wait(p, 1000); await p.evaluate(() => localStorage.removeItem('mockRpcError'));
    const key = (await kept(p))[0].key; await p.click('#mtPage [data-cap-open]'); await wait(p, 1000); await pic(p, 'openit'); expect(await at(p) === 'leads/met/one' && (await p.inputValue('#mtAddr')) === '7 Weak Rd, Kenmure' && (await p.inputValue('#mtFirst')) === 'Bea' && (await p.inputValue('#mtNote')) === 'Blue gate' && (await on(p, 'met_who')).join() === 'Just met' && (await on(p, 'met_sit')).join() === 'Call back' && (await on(p, 'met_how')).join() === 'Door knock' && /Removed/.test(await text(p, '#mtFrom')), '4: Open it brings everything back, with why');
    await p.fill('#mtAddr', '9 Weak Rd, Kenmure'); await p.click('#mtNext'); await wait(p, 1200); d = await db(p); const m = d.crm_communications.find(x => x.client_key === key); expect(m && m.met.run === 'Weak Rd, Kenmure' && m.met.run_kind === 'door' && !(await kept(p)).length && d.properties.some(x => x.address === '9 Weak Rd, Kenmure'), '4: saved with its own key and its run, and off the phone'); await ctx.close();
  });

  // kept before 085 (no fn): quick capture's own function, as always
  await part('5', async () => {
    const { ctx, p } = await mk(); await go(p, 'leads', 800); await kept(p); await p.evaluate(a => new Promise(res => { const r = indexedDB.open('mre-capture', 1); r.onsuccess = () => { const tx = r.result.transaction('captures', 'readwrite'); tx.objectStore('captures').put({ key: 'old-capture-0001', by: a, at: new Date().toISOString(), p: { kind: 'seller', address: '30 Sample Street, Kenmure', notes: 'Old one', client_key: 'old-capture-0001' }, place: '30 Sample Street, Kenmure', state: 'waiting', reason: '', match: '', shot: null }); tx.oncomplete = () => res(); }; }), AGENT);
    await go(p, 'leads', 1800); const d = await db(p); expect((d.leads || []).length === 1 && d.leads[0].notes === 'Old one' && !(d.crm_communications || []).length && !(await kept(p)).length, '5: an old kept capture still saves as a lead'); await ctx.close();
  });
});
