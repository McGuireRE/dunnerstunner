// Pages that save as Tim types (src/keep-ui.js, 113, AUTOSAVE-PLAN.md): a lead and a person, at 390 px in light and dark, against the mock database.
// Made-up people. The rules of a record: keep-core.test.js. The database's own rules: autosave-rollback.sql.
const K = require('./diary-kit.js'), { ID } = K;
const errs = [];
(async () => {
  const b = await K.chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const k = await K.kit(b, errs, { scheme }), p = k.p, LP = 'people/' + ID.ARI + '/goals/' + ID.LEAD, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    const line = () => k.text('#pKeepLine'), lead = async () => (await k.db()).leads.find(x => x.id === ID.LEAD), ari = async () => (await k.db()).crm_contacts.find(x => x.id === ID.ARI), log = async () => ((await k.db()).crm_contact_changes || []).filter(x => x.contact_id === ID.ARI);
    const fold = async s => { if (!(await p.$eval(s, e => e.open))) await require('./add-kit.js')(p, s); }, val = s => p.inputValue(s), fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const type = async (s, t) => { await p.click(s); await p.keyboard.press('Control+End'); await p.keyboard.type(t); }, hide = on => p.evaluate(on => { Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => on ? 'hidden' : 'visible' }); document.dispatchEvent(new Event('visibilitychange')); }, on);

    const change = f => k.rpc('agent_lead_save', { p_id: ID.LEAD, p: f });   // the other device

    // a lead: saved as he types, with no Save button
    await k.signIn(K.seed()); await k.go(LP, 1800); await fold('#ldSeenFold'); expect(await p.locator('#ldESave, #lwSave, #ppSave').count() === 0, 'no Save button'); expect(await p.locator('#pKeepLine').isHidden(), 'nothing to say before he types');
    await type('#ldENotes', 'Wants a garden'); expect(/Saving/.test(await line()), 'saving: ' + await line()); await k.wait(1500); expect((await lead()).notes === 'Wants a garden', 'saved: ' + (await lead()).notes); expect(/^Saved \d+:\d\d[ap]m$/.test(await line()), 'the line: ' + await line());
    expect(await k.text('#ldNotesV') === 'Wants a garden', 'the words above the boxes follow'); await fine('a lead'); await p.locator('#ldENotes').scrollIntoViewIfNeeded(); await p.evaluate(() => window.scrollBy(0, 300)); await k.wait(200); expect(await p.evaluate(() => { const l = document.querySelector('#pKeepLine').getBoundingClientRect(), h = document.querySelector('header.top').getBoundingClientRect(); return l.top >= h.bottom - 1 && l.top < h.bottom + 40; }), 'the line stays in sight, just under the header'); await p.locator('#ldENotes').scrollIntoViewIfNeeded(); await k.shot('keep_lead_saved');
    // a figure goes once he leaves the box; $ and commas are fine; words in it are kept, and said not to be used
    await type('#lwMax', '$720,0'); await k.wait(1300); expect(!((await k.db()).crm_profiles || []).some(x => x.price_max), 'half a figure is never saved'); await p.keyboard.type('00'); await p.click('#lwNote'); await k.wait(700);
    expect(((await k.db()).crm_profiles || []).some(x => x.lead_id === ID.LEAD && x.price_max === 720000), 'the figure is saved'); expect(await val('#lwMax') === '$720,000' || await val('#lwMax') === '720000', 'as typed: ' + await val('#lwMax'));
    await p.fill('#lwMin', 'about 600'); await p.click('#lwNote'); await k.wait(700); expect(/Not used yet: Type the price as a number/.test(await k.text('#ldSeenFold')) && /not used yet/.test(await line()), 'a price in words: ' + await line()); expect(((await k.db()).crm_profiles || []).some(x => x.price_max === 720000 && x.price_min == null), 'the good figure stands');
    await p.fill('#lwMin', '600000'); await p.click('#lwNote'); await k.wait(700); expect(!/Not used yet/.test(await k.text('#ldSeenFold')), 'and is used once it is a figure');
    // undo, and put back
    await p.click('#ldSeenFold [data-kpundo]'); await k.wait(700); let l = await lead(); expect(!l.notes && await val('#ldENotes') === '' && await val('#lwMax') === '', 'undone: ' + l.notes); await p.click('#ldSeenFold [data-kpundo]'); await k.wait(700); l = await lead(); expect(l.notes === 'Wants a garden' && /Undo my changes/.test(await k.text('#ldSeenFold')), 'put back: ' + l.notes);
    // another tap on the page, saved while he types, never loses a word
    await type('#ldENotes', ', north facing'); await p.click('#ldStepV').catch(() => { }); await k.wait(1500); expect((await lead()).notes === 'Wants a garden, north facing', 'the rest of it');

    // cut off part way: gone from the screen for more than a minute. Back within one, nothing is said
    await type('#ldENotes', '. Rang'); await hide(true); await k.wait(300); await hide(false); await k.wait(300); expect(await p.locator('[data-kpcut]').count() === 0, 'a quick look at something else isn\'t an interruption');
    await type('#ldENotes', ' about'); await hide(true); await k.wait(700); expect((await lead()).notes === 'Wants a garden, north facing. Rang about', 'what he typed went as the screen did'); await k.go('', 1500);
    expect(await p.locator('#pKeep [data-kp]').count() === 1 && /Part way through/.test(await k.text('#pKeep')) && /You were interrupted at .*Your words are kept/.test(await k.text('#pKeep')), 'on Home: ' + await k.text('#pKeep')); expect(/[1-9]/.test(await k.text('.ph-seg [data-phn]')), 'and counted'); await fine('Home'); await k.shot('keep_home');
    await p.click('#pKeep .rowgo'); await k.wait(1500); expect(/You were part way through this at/.test(await k.text('[data-kpcut]')) && /You were here/.test(await p.$eval('#ldPage', e => e.textContent)), 'back at it: ' + await k.text('[data-kpcut]')); expect(await p.evaluate(() => { const r = document.querySelector('[data-kpcut]').getBoundingClientRect(); return r.top > 0 && r.bottom < innerHeight; }), 'opened where he was, not at the top'); await p.screenshot({ path: __dirname + '/out/keep_view_' + scheme + '.png' }); await fine('interrupted'); await k.shot('keep_cut');
    await p.click('[data-kpgo]'); expect(await p.evaluate(() => document.activeElement.id) === 'ldENotes', 'Carry on puts him in the box'); await k.shot('keep_cut_box');
    await p.click('[data-kpfin]'); await k.wait(200); expect(await p.locator('[data-kpcut]').count() === 0, 'one tap finishes it'); await k.go('', 1200); expect(await p.locator('#pKeep [data-kp]').count() === 0, 'and Home no longer lists it');

    // no signal: kept on the phone through a closed page, sent when it is back
    await k.go(LP, 1500); await fold('#ldSeenFold'); await k.signal(false); await type('#ldESaid', 'Ring after five'); await k.wait(1300); expect(/No signal\. Kept on this phone/.test(await line()), 'no signal: ' + await line()); await k.shot('keep_nosignal'); expect(!(await lead()).said, 'not sent');
    await k.signal(true); await k.wait(600); expect((await lead()).said === 'Ring after five', 'sent once there is signal: ' + (await lead()).said);
    // leaving never asks, and what he had just typed goes with him
    k.asked.length = 0; await type('#ldESaid', ', not before'); await p.click('#pUp'); await k.wait(1500); expect(!k.asked.length && (await lead()).said === 'Ring after five, not before', 'leaving: ' + k.asked.join() + (await lead()).said); expect(await p.locator('#pKeepLine').isHidden(), 'the line goes with the page');

    // two devices on one box: he chooses; on different boxes, both are kept without a word
    await k.go(LP, 1500); await fold('#ldSeenFold'); await change({ told_by: 'A neighbour' }); await type('#ldESaid', ' Tuesday'); await k.wait(1400); l = await lead(); expect(l.told_by === 'A neighbour' && /Tuesday$/.test(l.said) && await p.locator('.kp-clash').count() === 0, 'different boxes');
    await change({ notes: 'From the laptop' }); await type('#ldENotes', ' again'); await k.wait(1500); expect((await lead()).notes === 'From the laptop' && /You also changed this on your other device/.test(await k.text('.kp-clash')) && /From the laptop/.test(await k.text('.kp-clash')) && /Two versions/.test(await line()), 'nothing is written over: ' + await line()); await p.locator('.kp-clash').scrollIntoViewIfNeeded(); await fine('two versions'); await k.shot('keep_two');
    await p.click('.kp-clash [data-how="both"]'); await k.wait(700); expect(/ again\sFrom the laptop$/.test((await lead()).notes) && await p.locator('.kp-clash').count() === 0, 'both: ' + (await lead()).notes);

    // the database refuses: said, and the words stay
    await k.set({ mockFailRpc: 'agent_lead_keep' }); await type('#ldEFrom', 'Drive by'); await k.wait(1400); expect(/Not saved|No signal/.test(await line()) && await val('#ldEFrom') === 'Drive by', 'refused: ' + await line()); await k.set({ mockFailRpc: null }); await type('#ldEFrom', '.'); await k.wait(1400); expect((await lead()).came_from === 'Drive by.', 'then saved');

    // a person: one line in their history for the visit, however often he stops
    await fold('#ppEdit'); const n0 = (await log()).length; await type('#ppNotes', 'Likes'); await k.wait(1300); await type('#ppNotes', ' an early'); await k.wait(1300); await type('#ppNotes', ' call'); await k.wait(1300); await type('#ppAreas', 'Wattle Bay, Testville'); await k.wait(1300);
    expect((await ari()).notes === 'Likes an early call', 'their notes: ' + (await ari()).notes); expect((await log()).length === n0, 'nothing in their history while he types'); await fine('a person'); await p.click('#pUp'); await k.wait(1500);
    let h = (await log()).slice(n0); expect(h.filter(x => x.what === 'notes').length === 1 && h.filter(x => x.what === 'want').length === 1 && h.length === 2 && h.find(x => x.what === 'notes').before.notes == null && h.find(x => x.what === 'notes').after.notes === 'Likes an early call', 'one line each: ' + h.map(x => x.label).join(' / '));
    expect((await k.db()).crm_profiles.some(x => x.contact_id === ID.ARI && !x.lead_id && x.suburbs.join('|') === 'Wattle Bay|Testville') && !(await k.db()).crm_profiles.some(x => x.contact_id === ID.ARI && !x.lead_id && x.profile_type === 'seller'), 'only the want he typed is made');
    // a page drawn again while he is part way keeps his words, and the visit
    await k.go(LP, 1500); await fold('#ppEdit'); await type('#ppNotes', '. Has a dog'); await p.click('#ldPage [data-touch="call"]').catch(() => { }); await k.wait(3500); expect(/Has a dog$/.test(await val('#ppNotes')) && (await ari()).notes === 'Likes an early call. Has a dog', 'drawn again: ' + (await ari()).notes);
    // the page closed part way: the line for that visit is still written, once, when the portal is next open
    const n1 = (await log()).length; await k.go('', 2500); h = (await log()).slice(n1); expect(h.length === 1 && h[0].what === 'notes' && h[0].before.notes === 'Likes an early call' && /Has a dog$/.test(h[0].after.notes), 'its line, though the page was closed: ' + JSON.stringify(h.map(x => x.label))); await k.go('', 1500); expect((await log()).length === n1 + 1, 'and once'); expect(/Ari/.test(await k.text('#pKeep')), 'marked: ' + await k.text('#pKeep')); await p.click('#pKeep [data-kpfin]'); await k.go(LP, 1500);
    // the lead has gone meanwhile: his words are on Home to copy, and let go of only on a second tap
    await k.set({ mockFailRpc: null }); await fold('#ldSeenFold'); await k.signal(false); await type('#ldESaid', ' Last words'); await k.wait(300); await k.go('', 900); await p.evaluate(id => { const d = JSON.parse(localStorage.getItem('mockdb')); d.leads = d.leads.filter(x => x.id !== id); d.lead_people = []; localStorage.setItem('mockdb', JSON.stringify(d)); }, ID.LEAD);
    await k.set({ fakeOffline: null, mockOffline: null }); await k.go('', 2500); await k.go('', 1500); expect(/Not saved/.test(await k.text('#pKeep')), 'said on Home: ' + await k.text('#pKeep')); await p.click('.kp-lost summary'); expect(/Last words/.test(await k.text('.kp-lost')), 'with his words: ' + await k.text('.kp-lost')); await fine('words with nowhere to go'); await p.screenshot({ path: __dirname + '/out/keep_gone_' + scheme + '.png' });
    await p.click('[data-kpgone]'); expect(await p.locator('#pKeep [data-kp]').count() === 1, 'one tap only asks: ' + await k.text('#pKeep')); await p.click('[data-kpgone]'); await k.wait(200); expect(await p.locator('#pKeep [data-kp]').count() === 0, 'let go');
    await p.waitForTimeout(100); expect(!(await p.evaluate(() => Object.keys(localStorage).some(x => /^mre-keep:/.test(x) && JSON.parse(localStorage[x]).cut))), 'nothing left marked');
    await k.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
