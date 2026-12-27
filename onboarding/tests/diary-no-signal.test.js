// The Diary with no signal, and never losing his words (109), against the mock database, with made-up people and places only. Covers: an
// entry is on the phone before the box is cleared; written with no signal it waits, shown with its words, and sends once by itself; a day
// "Just now" or "Earlier today" stays the right day when it is sent days later, or when the page was left open over midnight; a reply lost
// after it saved: sent again with the same key, one entry; records that are busy: it waits and goes again; a refusal keeps the entry with its
// reason through a reload, opened, put right and sent as the one entry; "Don't keep" asks first; the same key already kept with other words
// never drops these ones; one sign-in's entry is never sent, or shown, as another's; quick captures and entries share the queue; a photo
// waits for its entry; no storage in the browser: the words stay in the box; one-tap chips with no signal; the portal opened with no signal
// still writes a note, and a page that needs signal offers one.
const K = require('./diary-kit.js'), { ID, AGENT } = K, OTHER = 'agent-two@example.com';
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
  const mine = async k => (await k.db()).crm_communications.filter(x => !x.pre_diary);

  // ── 1. kept, then sent by itself, once; days later it still says when it happened ──
  await part('1', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k, T0 = new Date('2027-01-24T10:58:00Z');   // Sun 24 Jan 2027, 11:58pm in New Zealand
    await p.clock.setFixedTime(T0); await k.signIn(K.seed(T0)); await go('diary/new?person=' + ID.JO); await p.fill('#dyWords', 'Said on Sunday night'); await k.how('call'); await p.click('#dyNext'); await wait(); await k.signal(false);
    // the box is cleared only once the phone has it
    await p.evaluate(() => { const P = IDBObjectStore.prototype, f = P.put; window.__order = []; P.put = function (v) { if (v && v.type === 'diary') window.__order.push('phone:' + !!document.querySelector('#dyWho')); return f.apply(this, arguments); }; const r = Storage.prototype.removeItem; Storage.prototype.removeItem = function (k) { if (/^mreDiaryDraft/.test(k)) window.__order.push('draft'); return r.apply(this, arguments); }; });
    await p.click('#dySave'); await wait(1000); out.order = await p.evaluate(() => window.__order); expect(out.order[0] === 'phone:true' && out.order.indexOf('draft') > 0, '1: on the phone before anything is cleared: ' + out.order);
    out.kept = await text('[data-dykept] .dy-keptbox'); expect(/^1 entry is on this phone, not sent yet\. It sends by itself when you have signal\. Call with Jo Sample Said on Sunday night/.test(out.kept) && !(await p.$('[data-dy-sendnow]')), '1: it waits, with its words: ' + out.kept);
    expect(/need signal to show/.test(await text('#dyListOff')) && !(await mine(k)).length, '1: nothing reached the records'); await k.shot('no_signal');
    const q = (await k.kept())[0]; expect(q && q.by === 'diary:' + AGENT && q.type === 'diary' && q.state === 'waiting' && q.key === q.p.client_key, '1: kept under his sign-in, with its key');
    await p.clock.setFixedTime(new Date('2027-01-27T00:10:00Z')); await k.signal(true); let m = await mine(k);   // Wed 27 Jan, 1:10pm
    expect(m.length === 1 && m[0].client_key === q.key && m[0].occurred_at === T0.toISOString() && !(await k.kept()).length, '1: sent once, with its key and its own time: ' + JSON.stringify(m.map(x => [x.occurred_at, x.client_key === q.key])));
    await k.signal(true); expect((await mine(k)).length === 1, '1: the signal coming back twice sends nothing twice'); await go('diary/' + m[0].id); out.late = await text('.dy-card');
    expect(/Happened Sun 24 Jan, 11:58pm Recorded Wed 27 Jan, 1:10pm/.test(out.late) && /Saved on your phone Sun 24 Jan, 11:58pm/.test(out.late) && /Recorded 3 days later/.test(out.late), '1: when it happened, when the phone had it, when it was recorded: ' + out.late);
    await k.ctx.close();
  });
  await part('2', async () => {   // ── 2. a page left open over midnight ──
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await p.clock.setFixedTime(new Date('2027-01-24T10:50:00Z')); await k.signIn(K.seed('2027-01-24T10:50:00Z')); await go('diary/new'); await k.when('today'); await p.fill('#dyWords', 'Before midnight'); await k.how('call');
    await p.clock.setFixedTime(new Date('2027-01-24T11:20:00Z')); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200); let m = (await mine(k))[0];   // now 12:20am on Monday
    expect(m && m.day_only && await p.evaluate(t => DY.day(t), m.occurred_at) === '2027-01-24', '2: "Earlier today", tapped on Sunday, is still Sunday: ' + JSON.stringify(m && [m.occurred_at, m.day_only])); expect(!/\d(am|pm)/.test(await p.$eval('.dy-facts dd', x => x.textContent)), '2: and shows no time');
    await k.ctx.close();
  });

  // ── 3. a lost reply, busy records, a refusal ──
  await part('3', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new?person=' + ID.JO); await k.set({ mockLoseReply: 'agent_diary_add' }); await k.write('The reply is lost', 'call'); await k.signal(true); await wait(500);
    let m = await mine(k); expect(m.length === 1 && !(await k.kept()).length, '3: saved, its reply lost, sent again with its key: one entry, ' + m.length);
    await go('diary/new?person=' + ID.JO); await k.set({ mockDiaryBusy: '1' }); await k.write('The records are busy', 'call'); expect(/not sent yet/.test(await text('[data-dykept]')) || (await mine(k)).length === 2, '3: busy: it waits'); const send = await p.$('[data-dy-sendnow]'); if (send) await send.click(); await wait(1200);
    expect((await mine(k)).length === 2 && !(await k.kept()).length, '3: then goes, once');
    const no = { name: 'agent_diary_add', message: 'Too many people and places on one entry' }; await go('diary/new?person=' + ID.JO); await k.set({ mockRpcError: no }); await k.write('This one is refused', 'call'); await go('diary');
    out.refused = await text('[data-dykept] .dy-kept'); expect(/This one is refused/.test(out.refused) && /didn't save/.test(out.refused) && /Too many people and places on one entry/.test(out.refused), '3: refused: kept with its words and the reason, through a reload: ' + out.refused); await k.shot('refused');
    const key = (await k.kept())[0].key; await go('', 1800); expect(/Diary entry didn't save/.test(await text('#pNeeds')), '3: and Home says so'); await go('diary');
    k.answer = false; k.asked.length = 0; await p.click('[data-dy-drop]'); await wait(300); expect(k.asked.length === 1 && (await k.kept()).length === 1, '3: "Don\'t keep" asks first'); k.answer = true;
    await k.set({ mockRpcError: null }); await p.click('[data-dy-open]'); await wait(); expect(await p.inputValue('#dyWords') === 'This one is refused' && await p.isChecked('input[value="call"]'), '3: "Open it" has everything'); await p.fill('#dyWords', 'This one is put right'); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200);
    m = await mine(k); expect(m.length === 3 && m.filter(x => x.client_key === key).length === 1 && m.find(x => x.client_key === key).summary === 'This one is put right' && !(await k.kept()).length, '3: put right, it is still the one entry'); expect(!/refused/.test(await text('#dyDrafts')), '3: no draft left over');
    // the same key already kept with other words (a second tab): what is locked stays, and these are not dropped
    await go('diary/new'); await p.fill('#dyWords', 'My later words'); await k.how('call'); await p.evaluate(c => { const i = Object.keys(localStorage).find(x => /^mreDiaryDraft:.*:blank$/.test(x)), d = JSON.parse(localStorage.getItem(i)); d.key = c; localStorage.setItem(i, JSON.stringify(d)); }, key); await go('diary/new'); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200);
    expect(/already saved, and not quite as it is here/.test(await text('[data-dykept]')) && /My later words/.test(await text('[data-dykept]')) && (await mine(k)).find(x => x.client_key === key).summary === 'This one is put right', '3: locked words stay locked, and the new ones are kept'); await p.click('[data-dy-open]'); await wait(); expect(!!(await p.$('#dyFix')) && await p.inputValue('#dyWords') === 'My later words', '3: to be added as a correction');
    await p.click('#dySave'); await wait(1200); const all = await mine(k), first = all.find(x => x.client_key === key); expect(all.some(x => x.corrects === first.id && x.summary === 'My later words') && !(await k.kept()).length, '3: and it is'); await k.ctx.close();
  });

  // ── 4. another sign-in on the same phone ──
  await part('4', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new'); await k.signal(false); await k.write('Mine, not yours', 'call'); await go('diary/new'); await p.fill('#dyWords', 'My unfinished note'); expect((await k.kept()).length === 1, '4: kept');
    await k.as(OTHER); await k.set({ fakeOffline: null, mockOffline: null, mrePortalAgent: null }); await go('diary', 2500); await k.signal(true); expect(!(await mine(k)).length && (await k.kept()).length === 1, '4: never sent as someone else'); expect(!/Mine, not yours|My unfinished note/.test(await text('main')), '4: nor shown to them');
    await k.as(AGENT); await go('diary', 2500); expect((await mine(k)).length === 1 && !(await k.kept()).length && /My unfinished note/.test(await text('#dyDrafts')), '4: back as himself it sends, and his note is still there'); await k.ctx.close();
  });

  // ── 5. with a quick capture, and a photo ──
  await part('5', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('leads/new', 1500); await k.signal(false); await p.fill('#ldPlace', '21 Signal Street, Testville'); await p.click('#ldSave'); await wait(1000);
    await go('diary/new', 1500); await p.fill('#dyWords', 'The fence at 12 Example Street'); await k.how('open_home'); await p.setInputFiles('#dyPhoto', { name: 'fence.png', mimeType: 'image/png', buffer: K.png }); await wait(1000); await p.click('#dyNext'); await wait();
    expect(/need signal/.test(await text('#dySug')), '5: no signal: who and where can be added later'); await p.click('#dyBack'); await go('diary/new?property=' + ID.P12, 1500); await p.fill('#dyWords', 'The gate'); await k.how('open_home'); await p.setInputFiles('#dyPhoto', { name: 'gate.png', mimeType: 'image/png', buffer: K.png }); await wait(1000); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1000);
    expect((await k.kept()).length === 2 && !(await k.db()).property_documents.length, '5: the capture, the entry and its photo all wait'); await k.set({ fakeOffline: null, mockOffline: null }); await go('diary', 4000); const d = await k.db(), m = d.crm_communications.find(x => x.summary === 'The gate');
    expect(d.leads.length === 2 && !!m && !(await k.kept()).length, '5: both go'); expect(d.property_documents.filter(x => m && (m.attachments || []).includes(x.client_key) && x.property_id === ID.P12).length === 1 && d.property_documents.length === 1, '5: then its photo, and only its photo: the unfinished note keeps its own'); await k.ctx.close();
  });

  // ── 6. a browser that can't keep anything ──
  await part('6', async () => {
    const k = await K.kit(b, errs, { noIdb: true }), { p, wait, text, go } = k; await k.signIn(); await go('diary/new'); await p.fill('#dyWords', 'Nowhere to keep this'); await k.how('call'); await p.click('#dyNext'); await wait(); await k.signal(false); await p.click('#dySave'); await wait(800);
    expect(/Not saved yet/.test(await text('#dyWho')) && !(await p.$eval('#dySave', x => x.disabled)), '6: said plainly: ' + await text('#bn-dySave')); await p.click('#dyBack'); expect(await p.inputValue('#dyWords') === 'Nowhere to keep this', '6: his words are still there'); await k.signal(true); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200); expect((await mine(k)).length === 1, '6: with signal it saves, once'); await k.ctx.close();
  });

  // ── 7. one tap with no signal; the portal opened with none ──
  await part('7', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('people/' + ID.JO, 1800); await k.signal(false); await p.click('[data-dytap="letter"]'); await wait(800); expect((await k.kept()).length === 1 && /On this phone, not sent yet/.test(await text('#ppDiary')), '7: a tap with no signal is kept, and shows on the page: ' + await text('#ppDiary'));
    await go('leads/' + ID.LEAD, 1800); expect(!!(await p.$('#pNeedsSignal')) && await p.$$eval('main a', l => l.some(a => /Write a note/.test(a.textContent))), '7: a page that needs signal offers a note'); await p.click('main a:has-text("Write a note")'); await wait(); expect(await k.where() === 'diary/new?lead=' + ID.LEAD && !!(await p.$('#dyNew')), '7: with that lead: ' + await k.where());
    await go('', 1800); expect(/No signal\./.test(await text('#offBar')) && /diary/i.test(await text('#offBar')), '7: the line says the diary works'); await p.click('[data-phtab="diary"]'); await wait(); expect(/Letter to Jo Sample/.test(await text('#dyPage [data-dykept]')), '7: the Diary shows what is waiting'); await p.click('#dyPage .ph-head a'); await wait(); await k.write('Written from closed', 'note'); expect((await k.kept()).length === 2, '7: and a new one is kept');
    await k.signal(true); await wait(3500); const m = await mine(k); expect(m.length === 2 && !(await k.kept()).length, '7: all sent when the signal is back: ' + m.length); await k.ctx.close();
  });

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
