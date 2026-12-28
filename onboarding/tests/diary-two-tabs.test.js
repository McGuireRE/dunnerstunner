// The Diary (109) with a slow photo, and with the portal open in two tabs, against the mock database with made-up people and places only.
// Covers: a photo still being got ready holds Next, then goes on by itself, and is on the entry; several, one of them no good; a page closed
// and opened again while a photo is being got ready keeps the photo and the newer words; an entry sent by another tab still sends its photo;
// two new notes in two tabs are both kept, whichever is saved first; a second copy opened as a correction says what goes in, and its photo is
// still filed; an account approved and then added to doesn't read as plainly approved; a line typed on a lead starts a note of its own, today,
// with the person chosen, whatever was left unfinished there; a saved note never comes back as "Not finished" when the suggestions arrive late;
// the same unfinished note open in two tabs keeps both tabs' words and the photo; a picture that never gets ready lets him go on after 30 s.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const PB = 'https://packages.dunnerstunner.co.nz/portal/', pic = n => ({ name: n + '.png', mimeType: 'image/png', buffer: K.png });
const SLOW = () => { const f = window.createImageBitmap; window.createImageBitmap = async (...a) => { await new Promise(r => setTimeout(r, +localStorage.getItem('slowPhoto') || 0)); return f.apply(window, a); }; };
const repo = p => p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-repo', 1); r.onupgradeneeded = () => r.result.createObjectStore('queue', { keyPath: 'key' }); r.onsuccess = () => { const q = r.result.transaction('queue').objectStore('queue').getAll(); q.onsuccess = () => { r.result.close(); res(q.result.map(x => ({ key: x.key, hold: x.hold }))); }; }; }));
const mine = async k => (await k.db()).crm_communications.filter(m => !m.pre_diary);
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { if (process.argv[2] && !process.argv[2].split(',').includes(n)) return; try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
  const slow = async (o) => { const k = await K.kit(b, errs, o); await k.ctx.addInitScript(SLOW); await k.signIn(); return k; };

  // ── 1. a photo that takes its time ──
  await part('1', async () => {
    const k = await slow(), { p, wait, text, go } = k; await k.set({ slowPhoto: '2500' }); await go('diary/new?property=' + ID.P12); await p.fill('#dyWords', 'The gate'); await k.how('open_home');
    await p.setInputFiles('#dyPhoto', pic('gate')); await wait(300); expect(/Getting the photo ready/.test(await text('#dyPrep')), '1: it says the photo is being got ready: ' + await text('#dyShots'));
    await p.click('#dyNext'); await wait(400); expect(!!(await p.$('#dyNew')) && await p.$eval('#dyNext', x => x.disabled), '1: Next waits for it'); await p.waitForSelector('#dyWho'); expect(/The photo goes with 12 Example Street/.test(await text('#dyPhotoSay')), '1: then goes on by itself, with the photo');
    await p.click('#dySave'); await wait(2500); let m = (await mine(k))[0]; const docs = (await k.db()).property_documents; expect(m.attachments.length === 1 && docs.length === 1 && docs[0].client_key === m.attachments[0] && docs[0].property_id === ID.P12, '1: saved with its photo, and the photo filed: ' + docs.length);
    // several, one that isn't a picture; nobody ticked
    await go('diary/new'); await p.fill('#dyWords', 'Three pictures'); await k.how('call'); await p.setInputFiles('#dyPhoto', [pic('a'), { name: 'b.txt', mimeType: 'text/plain', buffer: Buffer.from('not a picture') }, pic('c')]); await wait(300); expect(/Getting 3 photos ready/.test(await text('#dyPrep')), '1: how many: ' + await text('#dyPrep'));
    await p.click('#dyNext'); await p.waitForSelector('#dyShots li:nth-child(2)', { timeout: 15000 }); await wait(500); expect(!!(await p.$('#dyNew')) && /Only a photo or a screenshot/.test(await text('#dyShotErr')) && !(await p.$('#dyPrep')) && !(await p.$eval('#dyNext', x => x.disabled)), '1: one that is no good is said, and he stays to see it: ' + await text('#dyShotErr'));
    await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(300); expect(/A photo needs somewhere to sit/.test(await text('#dyErr')), '1: Save says what is missing: ' + await text('#dyErr'));
    // closed and opened again while one is on its way
    await go('diary/new?person=' + ID.JO); await p.fill('#dyWords', 'First words'); await p.setInputFiles('#dyPhoto', pic('late')); await wait(200); await p.click('#dyClose'); await wait(500); await p.evaluate(() => history.back()); await p.waitForSelector('#dyNew'); await p.fill('#dyWords', 'First words, and more'); await p.waitForSelector('#dyShots img', { timeout: 8000 });
    expect(await p.inputValue('#dyWords') === 'First words, and more', '1: the box is as he left it'); await go('diary/new?person=' + ID.JO); expect(await p.inputValue('#dyWords') === 'First words, and more' && (await p.$$('#dyShots img')).length === 1, '1: the newer words and the photo are both kept'); await k.ctx.close();
  });

  // ── 2. two tabs: an entry with a photo, sent by the other one ──
  await part('2', async () => {
    const k = await K.kit(b, errs), { p, go } = k; await k.signIn(); await go(''); const t2 = await k.ctx.newPage(), k2 = K.helpers(t2, errs, PB, {}); await k2.go('diary', 1500);
    await go('diary/new?property=' + ID.P12); await k.signal(false); await t2.evaluate(() => window.dispatchEvent(new Event('offline'))); await p.fill('#dyWords', 'The gate'); await k.how('open_home'); await p.setInputFiles('#dyPhoto', pic('g')); await k.wait(1000); await p.click('#dyNext'); await k.wait(); await p.click('#dySave'); await k.wait(900);
    expect((await repo(p)).length === 1 && (await k.kept()).length === 1, '2: both wait'); await p.close(); await k2.signal(true); await k2.wait(3500);
    const d = await k2.db(), m = d.crm_communications.find(x => x.summary === 'The gate'); expect(!!m && d.property_documents.length === 1 && d.property_documents[0].client_key === m.attachments[0] && !(await repo(t2)).length && !(await k2.kept()).length, '2: the other tab sends the entry and its photo: ' + d.property_documents.length); await k.ctx.close();
  });

  // ── 3. two tabs, two notes ──
  await part('3', async () => {
    const k = await K.kit(b, errs), { p, text, go } = k; await k.signIn(); const t2 = await k.ctx.newPage(), k2 = K.helpers(t2, errs, PB, {}); await go('diary/new'); await k2.go('diary/new'); await p.fill('#dyWords', 'First tab words'); await t2.fill('#dyWords', 'Second tab words'); await k2.wait(300);
    await k.how('call'); await p.click('#dyNext'); await k.wait(); await p.click('#dySave'); await k.wait(1300); await t2.close(); await go('diary'); out.left = await text('#dyDrafts');
    expect(/Second tab words/.test(out.left) && !/First tab words/.test(out.left) && (await mine(k)).map(x => x.summary).join() === 'First tab words', '3: one saved, the other kept: ' + out.left); await p.click('[data-dycarry]'); await k.wait(); expect(await p.inputValue('#dyWords') === 'Second tab words', '3: and carried on with');
    await k.how('call'); await p.click('#dyNext'); await k.wait(); await p.click('#dySave'); await k.wait(1300); await go('diary'); expect((await mine(k)).length === 2 && !(await text('#dyDrafts')), '3: then saved, with nothing left over'); await k.ctx.close();
  });

  // ── 4. the same entry already saved a little differently: opened as a correction ──
  await part('4', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new?property=' + ID.P12); await p.fill('#dyWords', 'The later copy'); await k.how('open_home'); await p.setInputFiles('#dyPhoto', pic('copy')); await wait(1000);
    const key = await p.evaluate(() => JSON.parse(localStorage.getItem(Object.keys(localStorage).find(x => /^mreDiaryDraft:/.test(x)))).key); await k.rpc('agent_diary_add', { p: { client_key: key, channel: 'open_home', words: 'The first copy', tags: [] } });
    await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200); expect(/already saved, and not quite as it is here/.test(await text('[data-dykept]')), '4: it says so'); await p.click('[data-dy-open]'); await wait();
    expect(/Only these words go in/.test(await text('#dyLeft')) && /The photo is still filed/.test(await text('#dyLeft')), '4: what goes in, and what doesn\'t: ' + await text('#dyLeft')); await p.click('#dySave'); await wait(2500);
    const d = await k.db(); expect(d.crm_communications.some(x => x.summary === 'The later copy' && x.corrects) && d.property_documents.length === 1 && d.property_documents[0].property_id === ID.P12 && !(await repo(p)).length && !(await k.kept()).length, '4: a correction, and the photo filed: ' + d.property_documents.length); await k.ctx.close();
  });

  // ── 5. approved, then added to; a line begun on a lead ──
  await part('5', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new?person=' + ID.JO); await k.write('Rang about the price', 'call'); const id = (await k.where()).split('/')[1]; await p.click('#dyWrite'); await wait(1500); await p.click('#dyApprove'); await wait(900);
    await go('people/' + ID.JO, 1800); expect(/Account approved(?!,)/.test(await text('#ppDiary')), '5: approved'); await go('diary/new?corrects=' + id); await p.fill('#dyWords', 'No, wrong'); await p.click('#dySave'); await wait(1200); await go('people/' + ID.JO, 1800); expect(/Account approved, changed since/.test(await text('#ppDiary')), '5: her page says it was added to');
    await go(`diary/${id}/account`); expect(/since you approved this/.test(await text('#dyStale')) && !/can't be approved/.test(await text('#dyStale')), '5: the account page too: ' + await text('#dyStale'));
    await go('leads/' + ID.LEAD, 1800); k.asked.length = 0; await p.fill('#ldTouchSum', 'He likes the bay'); await p.click('main [data-dynote]'); await wait(); expect(!k.asked.length && await k.where() === 'diary/new?lead=' + ID.LEAD && await p.inputValue('#dyWords') === 'He likes the bay', '5: the line goes with him, and nothing is asked: ' + k.asked.join()); await k.ctx.close();
  });

  // ── 6. a line on a lead with a note already left unfinished there ──
  await part('6', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new?lead=' + ID.LEAD); await p.fill('#dyWords', 'Never sold it, he says'); await wait(300);
    await p.evaluate(() => { const i = Object.keys(localStorage).find(x => /^mreDiaryDraft:/.test(x)), d = JSON.parse(localStorage.getItem(i)), t = new Date(Date.now() - 3 * 864e5).toISOString(); d.saved = d.began = t; localStorage.setItem(i, JSON.stringify(d)); });
    await go('leads/' + ID.LEAD, 1800); await p.fill('#ldTouchSum', 'sold it'); await p.click('main [data-dynote]'); await wait(); expect(await p.inputValue('#dyWords') === 'sold it' && !(await p.$('#dyOldSay')), '6: the line is a note of its own: ' + await p.inputValue('#dyWords'));
    await k.how('call'); await p.click('#dyNext'); await wait(900); expect(/Ari/.test(await text('#dyOn')), '6: with the lead\'s person ticked: ' + await text('#dyOn')); await p.click('#dySave'); await wait(1300); const m = (await mine(k))[0]; expect(m.summary === 'sold it' && Date.now() - Date.parse(m.occurred_at) < 6e5, '6: dated today'); await go('diary'); out.six = await text('#dyDrafts'); expect(/Never sold it, he says/.test(out.six) && !/today/i.test(out.six), '6: the old one waits, with its own date: ' + out.six);
    // staying on the page forgets the line for later. (113: he is only asked when what he typed can't be kept on the device either)
    await go('leads/' + ID.LEAD, 1800); await p.fill('#ldTouchSum', 'Only once'); await p.evaluate(() => { const i = document.createElement('input'); i.id = 'zz'; document.querySelector('#main').appendChild(i); }); await p.evaluate(() => { window.realSet = Storage.prototype.setItem; Storage.prototype.setItem = function () { throw new Error('full'); }; }); await p.fill('#zz', 'x'); k.answer = false; await p.click('main [data-dynote]'); await wait(400); k.answer = true; await p.evaluate(() => { Storage.prototype.setItem = window.realSet; }); expect(/^people\/[^/]+\/goals\//.test(await k.where()) && (await k.where()).endsWith(ID.LEAD), '6: he can stay'); await p.fill('#ldTouchSum', ''); await p.fill('#zz', ''); await p.evaluate(() => { document.querySelector('#zz').remove(); });
    await p.click('#pNav a[data-plink=""]'); await wait(); await p.click('[data-phtab="diary"]'); await wait(); await p.evaluate(id => { history.pushState({ portal: 'diary/new?lead=' + id }, '', '/portal/diary/new?lead=' + id); dispatchEvent(new PopStateEvent('popstate', { state: { portal: 'diary/new?lead=' + id } })); }, ID.LEAD); await p.waitForSelector('#dyWords'); expect(await p.inputValue('#dyWords') === '', '6: and the line isn\'t kept for later: ' + await p.inputValue('#dyWords')); await k.ctx.close();
  });

  // ── 7. the suggestions arrive after "Save" ──
  await part('7', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await k.set({ mockSlowRpc: { agent_people: 1500 } }); await go('diary/new?property=' + ID.P12); await p.fill('#dyWords', 'Quick one'); await k.how('open_home'); await p.setInputFiles('#dyPhoto', pic('q')); await wait(900); await p.click('#dyNext'); await p.waitForSelector('#dyWho'); await k.set({ mockSlowRpc: { agent_people: 1500, agent_diary_add: 2500 } }); await p.click('#dySave'); await wait(5000);
    await go('diary', 1500); const d = await k.db(); expect((await mine(k)).length === 1 && d.property_documents.length === 1 && !(await text('#dyDrafts')), '7: saved once, its photo filed, and nothing under Not finished: ' + await text('#dyDrafts')); await k.ctx.close();
  });

  // ── 8. the same unfinished note in two tabs ──
  await part('8', async () => {
    const k = await K.kit(b, errs), { p, text, go } = k; await k.signIn(); await go('diary/new'); await p.fill('#dyWords', 'Start'); const t2 = await k.ctx.newPage(), k2 = K.helpers(t2, errs, PB, {}); await k2.go('diary/new'); expect(await t2.inputValue('#dyWords') === 'Start', '8: both have it');
    await p.fill('#dyWords', 'Start, then a long paragraph'); await p.setInputFiles('#dyPhoto', pic('two')); await k.wait(1000); await t2.fill('#dyWords', 'Start!'); await k2.wait(400); await p.close(); await k2.go('diary'); out.eight = await k2.text('#dyDrafts');
    expect(/Start, then a long paragraph/.test(out.eight) && /Start!/.test(out.eight) && /1 photo/.test(out.eight), '8: both tabs\' words are kept, and the photo: ' + out.eight); expect((await repo(t2)).length === 1, '8: one photo'); await k.ctx.close();
  });
  // moved aside in one tab while it is open in the other; a photo and a next step added in the other tab; typing turn about
  await part('8b', async () => {
    const k = await K.kit(b, errs), { p, text, go, wait } = k; await k.signIn(); const at = 'diary/new?person=' + ID.JO; await go(at); await p.fill('#dyWords', 'Start'); const t2 = await k.ctx.newPage(), k2 = K.helpers(t2, errs, PB, {}); await k2.go(at);
    const all = () => p.evaluate(() => Object.keys(localStorage).filter(x => /^mreDiaryDraft:/.test(x)).map(x => { const d = JSON.parse(localStorage.getItem(x)); return { w: d.words, s: (d.step || {}).title || '', n: d.photos.length, key: d.key }; }));
    await t2.evaluate(() => { const i = Object.keys(localStorage).find(x => /^mreDiaryDraft:/.test(x)), d = JSON.parse(localStorage.getItem(i)); d.saved = new Date(Date.now() - 864e5).toISOString(); localStorage.setItem(i, JSON.stringify(d)); }); await go(at); await p.fill('#dyWords', 'Start, a long paragraph'); await go(at); await p.evaluate(() => { const i = Object.keys(localStorage).find(x => /^mreDiaryDraft:/.test(x)), d = JSON.parse(localStorage.getItem(i)); d.saved = new Date(Date.now() - 864e5).toISOString(); localStorage.setItem(i, JSON.stringify(d)); });
    await go(at); await p.click('#dyFresh'); await wait(); await t2.fill('#dyWords', 'Start!'); await wait(300); let L = await all(); expect(L.some(x => x.w === 'Start, a long paragraph') && L.some(x => x.w === 'Start!') && new Set(L.map(x => x.key)).size === L.length, '8b: moved aside here, typed in there: both kept, each its own note: ' + JSON.stringify(L));
    await p.evaluate(() => Object.keys(localStorage).filter(x => /^mreDiaryDraft:/.test(x)).forEach(x => localStorage.removeItem(x))); await go(at); await p.fill('#dyWords', 'Together'); await k2.go(at); await k2.how('call'); await t2.click('#dyNext'); await k2.wait();
    await p.click('#dyStepGo'); await p.fill('#dyStepT', 'Send report'); await p.setInputFiles('#dyPhoto', pic('both')); await wait(1000); await p.close(); await t2.click('#dySave'); await k2.wait(2500); const d = await k2.db(), m = d.crm_communications.find(x => x.summary === 'Together'); await k2.go('diary'); const left = await k2.text('#dyDrafts');
    expect(!!m && m.attachments.length === 1 && d.property_documents.length === 1 && /Together/.test(left), '8b: the photo added in the other tab goes with it, and its next step isn\'t dropped: ' + left); await k.ctx.close();
  });
  await part('8c', async () => {
    const k = await K.kit(b, errs), { p, go, wait } = k; await k.signIn(); await go('diary/new'); await p.fill('#dyWords', 'One'); const t2 = await k.ctx.newPage(), k2 = K.helpers(t2, errs, PB, {}); await k2.go('diary/new');
    for (let i = 1; i < 5; i++) { await p.fill('#dyWords', 'One' + ' more'.repeat(i)); await wait(60); await t2.fill('#dyWords', 'One' + ' less'.repeat(i)); await wait(60); } const L = await p.evaluate(() => Object.keys(localStorage).filter(x => /^mreDiaryDraft:/.test(x)).map(x => JSON.parse(localStorage.getItem(x)).words)); expect(L.length <= 3 && L.includes('One more more more more') && L.includes('One less less less less'), '8c: turn about, no pile of copies: ' + JSON.stringify(L));
    // a photo taken off here isn't put back by the other tab's typing; Back does nothing while it is being saved
    await t2.close(); await go('diary/new?property=' + ID.P12); await p.fill('#dyWords', 'Slow one'); await k.how('open_home'); await p.setInputFiles('#dyPhoto', pic('x')); await wait(900); await p.evaluate(() => { const i = Object.keys(localStorage).find(x => /property/.test(x) && /^mreDiaryDraft:/.test(x)), d = JSON.parse(localStorage.getItem(i)); d.words = 'Slow one, typed there'; d.saved = new Date(Date.now() + 5).toISOString(); localStorage.setItem(i, JSON.stringify(d)); });
    await p.click('[data-dyshot]'); await wait(500); expect(!(await p.$('#dyShots li')) && !(await repo(p)).length, '8c: Take off takes it off'); await p.click('#dyNext'); await wait(); await k.set({ mockSlowRpc: { agent_diary_add: 2500 } }); await p.click('#dySave'); await wait(300); await p.click('#dyBack'); await wait(200); expect(!!(await p.$('#dyWho')), '8c: Back waits while it saves'); await wait(3500); expect((await mine(k)).length === 1, '8c: saved once'); await k.ctx.close();
  });

  await part('8d', async () => {
    // saved in one tab with no signal, then the other tab's older copy: never written over
    const k = await K.kit(b, errs), { p, go, wait, text } = k; await k.signIn(); const at = 'diary/new?person=' + ID.JO; await go(at); await p.fill('#dyWords', 'Short'); await k.how('call'); const t2 = await k.ctx.newPage(), k2 = K.helpers(t2, errs, PB, {}); await k2.go(at); await k.signal(false); await t2.evaluate(() => window.dispatchEvent(new Event('offline')));
    await p.click('#dyNext'); await wait(); await t2.fill('#dyWords', 'Short, and a whole paragraph more'); await t2.click('#dyNext'); await k2.wait(); await t2.click('#dySave'); await k2.wait(900); await t2.close(); await p.click('#dySave'); await wait(600);
    expect(/already saved in another tab/.test(await text('#dyWho')) && (await k.kept()).map(c => c.p.words).join() === 'Short, and a whole paragraph more', '8d: the longer one still waits: ' + JSON.stringify((await k.kept()).map(c => c.p.words))); await k.signal(true); await wait(2500); expect((await mine(k)).map(x => x.summary).join() === 'Short, and a whole paragraph more', '8d: and is what is saved'); await k.ctx.close();
    // a photo taken off in the other tab isn't promised by this one; a refused entry opened while a copy of it is a draft elsewhere
    const j = await K.kit(b, errs), q = j.p; await j.signIn(); await j.go('diary/new?property=' + ID.P12); await q.fill('#dyWords', 'With a photo'); await j.how('call'); await q.setInputFiles('#dyPhoto', pic('gone')); await j.wait(900); await q.click('#dyNext'); await j.wait();
    await q.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-repo', 1); r.onsuccess = () => { const t = r.result.transaction('queue', 'readwrite'); t.objectStore('queue').clear(); t.oncomplete = () => { r.result.close(); res(); }; }; })); await q.click('#dySave'); await j.wait(1500); const m = (await mine(j))[0]; expect(m && !(m.attachments || []).length, '8d: no photo promised that isn\'t there');
    await j.set({ mockRpcError: { name: 'agent_diary_add', message: 'Too many people and places on one entry' } }); await j.go('diary/new'); await j.write('Refused words', 'call'); const key = (await j.kept())[0].key; await q.evaluate(key => { const i = Object.keys(localStorage).find(x => /^mreDiaryDraft:/.test(x)) || 'mreDiaryDraft:agent-test@example.com:blank'; localStorage.setItem(i.replace(/:[^:]*$/, ':blank'), JSON.stringify({ key, origin: '', source: 'diary', words: 'Refused', how: 'call', when: { mode: 'now', day: '', time: '' }, step: null, photos: [], tags: [], began: null, corrects: null, saved: '2026-01-01T00:00:00.000Z' })); }, key);
    await j.go('diary'); await q.click('[data-dy-open]'); await j.wait(); expect(await q.inputValue('#dyWords') === 'Refused words', '8d: "Open it" opens his words: ' + await q.inputValue('#dyWords')); await j.ctx.close();
  });
  await part('8e', async () => {
    // the browser's storage is full: what is typed on an entry's page stays while the page is open, and it says so
    const k = await K.kit(b, errs), { p, go, wait, text } = k; await k.signIn(); await go('diary/new?person=' + ID.JO); await k.write('Rang', 'call'); await p.click('#dyWrite'); await wait(1500); await p.click('#dyEdit'); await wait();
    await p.evaluate(() => { const f = Storage.prototype.setItem; Storage.prototype.setItem = function (a, v) { if (/^mreDiary/.test(a)) throw new Error('full'); return f.call(this, a, v); }; }); await p.fill('#dyBody', 'My careful edit'); await wait(200); expect(/can't keep what you type here/.test(await p.evaluate(() => document.body.innerText)), '8e: it says so');
    await p.click('#dyPers summary').catch(() => { }); await p.fill('#dyPersT', 'Kept apart words'); await p.click('#dyPersGo'); await wait(1000); expect(await p.inputValue('#dyBody') === 'My careful edit' && /Kept apart words/.test(await text('#dyPers')), '8e: saving one box keeps the other'); await k.ctx.close();
  });

  // ── 9. a picture that never gets ready ──
  await part('9', async () => {
    const k = await slow(), { p, wait, text, go } = k; await k.set({ slowPhoto: '34000' }); await go('diary/new?person=' + ID.JO); await p.fill('#dyWords', 'Never mind the picture'); await k.how('call'); await p.setInputFiles('#dyPhoto', pic('stuck')); await wait(300); await p.click('#dyNext'); await wait(31000);
    expect(/took too long/.test(await text('#dyShotErr')) && !(await p.$eval('#dyNext', x => x.disabled)), '9: said, and he can go on: ' + await text('#dyShotErr')); await wait(5000); expect(!(await repo(p)).length && !(await p.$('#dyShots img')), '9: the late picture isn\'t left behind'); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1300); expect((await mine(k)).length === 1, '9: and it saves'); await k.ctx.close();
  });

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
