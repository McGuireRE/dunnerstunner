// The Diary (100) with a slow photo, and with the portal open in two tabs, against the mock database with made-up people and places only.
// Covers: a photo still being got ready holds Next, then goes on by itself, and is on the entry; several, one of them no good; a page closed
// and opened again while a photo is being got ready keeps the photo and the newer words; an entry sent by another tab still sends its photo;
// two new notes in two tabs are both kept, whichever is saved first; a second copy opened as a correction says what goes in, and its photo is
// still filed; an account approved and then added to doesn't read as plainly approved; a line typed on a lead goes into the note.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const PB = 'https://packages.dunnerstunner.co.nz/portal/', pic = n => ({ name: n + '.png', mimeType: 'image/png', buffer: K.png });
const SLOW = () => { const f = window.createImageBitmap; window.createImageBitmap = async (...a) => { await new Promise(r => setTimeout(r, +localStorage.getItem('slowPhoto') || 0)); return f.apply(window, a); }; };
const repo = p => p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-repo', 1); r.onupgradeneeded = () => r.result.createObjectStore('queue', { keyPath: 'key' }); r.onsuccess = () => { const q = r.result.transaction('queue').objectStore('queue').getAll(); q.onsuccess = () => { r.result.close(); res(q.result.map(x => ({ key: x.key, hold: x.hold }))); }; }; }));
const mine = async k => (await k.db()).crm_communications.filter(m => !m.pre_diary);
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };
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
    await go('people/' + ID.JO, 1800); expect(/Account approved(?!,)/.test(await text('#ppDiary')), '5: approved'); await go('diary/new?corrects=' + id); await p.fill('#dyWords', 'No, wrong'); await p.click('#dySave'); await wait(1200); await go('people/' + ID.JO, 1800); expect(/Account approved, added to since/.test(await text('#ppDiary')), '5: her page says it was added to');
    await go(`diary/${id}/account`); expect(/since you approved this/.test(await text('#dyStale')) && !/can't be approved/.test(await text('#dyStale')), '5: the account page too: ' + await text('#dyStale'));
    await go('leads/' + ID.LEAD, 1800); k.asked.length = 0; await p.fill('#ldTouchSum', 'He likes the bay'); await p.click('main [data-dynote]'); await wait(); expect(!k.asked.length && await k.where() === 'diary/new?lead=' + ID.LEAD && await p.inputValue('#dyWords') === 'He likes the bay', '5: the line goes with him, and nothing is asked: ' + k.asked.join()); await k.ctx.close();
  });

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
