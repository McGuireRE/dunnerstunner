// The photos bundle's second review (082), each finding with its own check. Invented home, comparables and photos (photos-kit.js).
// 1 someone else signed in in another tab: a waiting photo is kept, never taken for one whose comparable has gone. 2 a comparable that couldn't
// be removed keeps its waiting photos. 3 two tabs: one filed or taken off in one is never sent again from the other, and none is lost when the
// phone's store can't be read or written. 4 typing and moves on Sections while it saves. 5 typing in a photo's Details, and 9 in a
// comparable's editor, over a redraw. 6 a preview that can't be opened. 7 the viewer's links are new. 8 an updated version's photo from the Sales library.
// 10 Sections: typing while a header photo is saved or removed, a save that fails after a redraw, the viewer's links.
// 11 a bulk "Move to a room" with a photo's Details open. 12 a header or introduction going up on Sections: leaving asks first
// and stops it, so another appraisal's words are never saved on this one; a second file waits its turn; one that fails, or whose answer is lost,
// never leaves the appraisal using a file that has gone.
// Run some with: node photos-review.test.js 3,5
const K = require('./photos-kit'); const { D, M, S, HOME, A1, AS, C1, CS, PB, errs, out, expect, wait, db, setLS, rpc, side, file } = K;
const ONLY = (process.argv[2] || '').split(',').filter(Boolean), run = n => !ONLY.length || ONLY.includes(String(n));
const C2 = K.u('3', 9), ADD = 'agent_appraisal_photo_add', COMPS = PB + 'appraisals/' + A1 + '/comps', SECT = PB + 'appraisals/' + A1 + '/sections';
const Q = p => p.evaluate(() => new Promise(r => { const o = indexedDB.open('mre-repo', 1); o.onupgradeneeded = () => o.result.createObjectStore('queue', { keyPath: 'key' }); o.onsuccess = () => { const g = o.result.transaction('queue', 'readonly').objectStore('queue').getAll(); g.onsuccess = () => { o.result.close(); r(g.result.map(x => [x.name, x.state, x.error].join('|')).join()); }; }; }));
const jpg = async (p, n) => ({ name: n, mimeType: 'image/jpeg', buffer: Buffer.from(await p.evaluate(() => { const c = document.createElement('canvas'); c.width = 900; c.height = 600; c.getContext('2d').fillRect(0, 0, 900, 600); return c.toDataURL('image/jpeg').split(',')[1]; }), 'base64') });
const online = p => p.evaluate(() => window.dispatchEvent(new Event('online')));
const names = async p => (await db(p)).appraisal_media.filter(m => m.comp_id === C1 && !/^m\d\.jpg$/.test(m.file_name)).map(m => m.file_name).join();
const note = (p, id) => p.$eval('#bn-' + id, e => e.hidden ? '' : e.textContent).catch(() => '');
const until = async (p, f, ms) => { const t = Date.now(); while (Date.now() - t < (ms || 6000)) { if (await f()) return true; await wait(p, 120); } return false; };
// this tab's copy of the made-up database read again, as another tab has changed it
const sync = p => p.evaluate(() => { const n = JSON.parse(localStorage.getItem('mockdb')); Object.keys(window.__mockDB).forEach(k => delete window.__mockDB[k]); Object.assign(window.__mockDB, n); });
const add = async (p, ...n) => p.setInputFiles(`[data-cmp-photos="${C1}"]`, await Promise.all(n.map(x => jpg(p, x))));
const two = () => K.seed({ edit: s => { s.appraisal_comps.push(Object.assign({}, s.appraisal_comps[0], { id: C2, position: 2, address: 'RB 14 Seal Road, Rbvale', compare_text: '', private_note: 'RB kept note' })); } });
(async () => {
  const b = await K.chromium.launch(); let X, p;
  const at = async (url, w, sd, ms) => { X = await K.open(b, w || 390, 'light', sd || K.seed()); p = X.p; await p.goto(url); await wait(p, ms || 1500); };

  if (run(1)) {
    await at(COMPS); await setLS(p, { mockOffline: 1 }); await add(p, 'mine.jpg'); await until(p, async () => /waiting/.test(await Q(p)));
    await setLS(p, { mockOffline: null, mockOtherSignIn: 1 }); await online(p); await wait(p, 1200); out.other = await Q(p);
    expect(out.other === 'mine.jpg|waiting|Sign in again to send it. It sends by itself once you have.', '1: someone else signed in: the photo waits on this phone: ' + out.other);
    expect(!/removed/.test(await p.$eval('#toast', e => e.hidden ? '' : e.textContent)), '1: and nothing says its comparable was removed');
    await p.click('#cmpRm-' + C1); await wait(p, 1200); expect(/^Not removed/.test(await note(p, 'cmpRm-' + C1)) && /mine\.jpg/.test(await Q(p)), '1: Remove then removes nothing, says so, and the photo still waits: ' + await note(p, 'cmpRm-' + C1));
    await setLS(p, { mockOtherSignIn: null }); await p.click(`[data-rq="m:${C1}"] [data-rq-send]`); expect(await until(p, async () => await names(p) === 'mine.jpg' && !(await Q(p))), '1: signed in again: it is filed, once: ' + await names(p));
    // removed for real (on another device): the database says so to Tim, and only then is it let go, with nothing left in storage
    await setLS(p, { mockOffline: 1 }); await add(p, 'late.jpg'); await until(p, async () => /waiting/.test(await Q(p))); await p.evaluate(c => { const D = window.__mockDB; D.appraisal_comps = D.appraisal_comps.filter(x => x.id !== c); D.appraisal_media = D.appraisal_media.filter(x => x.comp_id !== c); localStorage.setItem('mockdb', JSON.stringify(D)); }, C1);
    const was = Object.keys((await db(p)).storage_objects).length; await setLS(p, { mockOffline: null }); await online(p); expect(await until(p, async () => !(await Q(p))) && Object.keys((await db(p)).storage_objects).length === was, '1: one whose comparable has really gone is let go: ' + await Q(p));
    // the made-up database answers someone who isn't Tim as the real one does: nothing, and no error
    await setLS(p, { mockOtherSignIn: 1 }); out.rls = await p.evaluate(async id => { const s = window.supabase.createClient('x', 'y'), r = await s.from('appraisal_views').select('*'), u = await s.from('appraisal_views').update({ title: 'x' }).eq('id', id), i = await s.from('appraisal_views').insert({ title: 'x' }); return [r.data.length, !r.error, !u.error, !!i.error]; }, A1);
    expect(out.rls.join() === '0,true,true,true' && (await db(p)).appraisal_views.every(v => v.title !== 'x'), '1: not Tim: no rows, no error: ' + out.rls); await X.ctx.close();
  }

  if (run(2)) {
    await at(COMPS); await setLS(p, { mockOffline: 1 }); await add(p, 'wait1.jpg', 'wait2.jpg'); await until(p, async () => (await Q(p)).split('waiting').length === 3);
    await p.click('#cmpRm-' + C1); await wait(p, 1200); expect((await Q(p)).split('waiting').length === 3 && /signal/.test(await note(p, 'cmpRm-' + C1)), '2: not removed: both still wait on this phone: ' + await Q(p));
    await setLS(p, { mockOffline: null }); await online(p); expect(await until(p, async () => (await names(p)) === 'wait1.jpg,wait2.jpg' && !(await Q(p))), '2: and send themselves after: ' + await names(p));
    // refused while the signal is there: they go on by themselves straight away
    await setLS(p, { mockRpcError: JSON.stringify({ name: ADD, message: 'Failed to fetch' }) }); await add(p, 'wait3.jpg'); await until(p, async () => /wait3/.test(await Q(p))); await setLS(p, { mockRpcError: null, mockFailWrite: 'appraisal_comps' });
    await p.click('#cmpRm-' + C1); expect(await until(p, async () => /wait3/.test(await names(p))), '2: a refused Remove sends what it held back: ' + await names(p)); await setLS(p, { mockFailWrite: null });
    // and removed: taken off the phone, with every file
    await setLS(p, { mockRpcError: JSON.stringify({ name: ADD, message: 'Failed to fetch' }) }); await add(p, 'wait4.jpg'); await until(p, async () => /wait4/.test(await Q(p))); await setLS(p, { mockRpcError: null });
    await p.click('#cmpRm-' + C1); expect(await until(p, async () => !(await Q(p)) && !(await p.$('#cmpRm-' + C1))), '2: removed: none waits: ' + await Q(p)); const d = await db(p); expect(!Object.keys(d.storage_objects).some(k => k.includes('/' + C1 + '/')), '2: and none of its files is left'); await X.ctx.close();
  }

  if (run(3)) {
    // one tab files two and takes one off again; the other was asleep, with both in its memory
    const sleep = q => q.evaluate(() => { Object.defineProperty(navigator, 'onLine', { get: () => !window.__froze, configurable: true }); window.__froze = true; }), wake = async q => { await sync(q); await q.evaluate(() => { window.__froze = false; }); await online(q); await wait(q, 2000); };
    const both = async (...n) => { await at(COMPS); await setLS(p, { mockOffline: 1 }); await add(p, ...n); await until(p, async () => (await Q(p)).split('waiting').length === n.length + 1);
      await setLS(p, { mockOffline: null, mockRpcError: JSON.stringify({ name: ADD, message: 'Failed to fetch' }) }); const q = await X.page(); await q.goto(COMPS); await wait(q, 1500); await sleep(q); return q; };
    let q = await both('two.jpg', 'keep.jpg'); await setLS(p, { mockRpcError: null }); await online(p); await until(p, async () => (await names(p)).split(',').length === 2); await wait(p, 900);
    const id = (await db(p)).appraisal_media.find(m => m.file_name === 'two.jpg').id; await p.click(`[data-ord="${id}"] .ord-x`); await until(p, async () => await names(p) === 'keep.jpg'); await wait(p, 600);
    await wake(q); expect(await names(q) === 'keep.jpg', '3: one filed and removed in the first tab doesn\'t come back from the second: ' + await names(q)); expect(!(await q.$eval(`[data-rq="m:${C1}"]`, e => e.textContent)), '3: and the second tab shows nothing waiting');
    { const d = await db(q), kept = d.appraisal_media.filter(m => m.comp_id === C1).flatMap(m => [m.path, m.thumb_path]); out.left = Object.keys(d.storage_objects).filter(k => k.includes('/' + C1 + '/') && !kept.includes(k)); expect(!out.left.length, '3: and no file of it is left: ' + out.left); }
    await X.ctx.close();
    // "Don't send" in one tab
    q = await both('drop.jpg'); await setLS(p, { mockRpcError: JSON.stringify({ name: ADD, message: 'RB refused' }) }); await online(p); await p.waitForSelector('[data-rq-drop]'); await p.click('[data-rq-drop]'); await until(p, async () => !(await Q(p))); await setLS(p, { mockRpcError: null });
    await wake(q); expect(!(await names(q)) && !(await Q(q)), '3: "Don\'t send" in the first tab: the second doesn\'t send it, or put it back: ' + await names(q) + ' ' + await Q(q)); await X.ctx.close();
    // both tabs at once: filed once
    q = await both('once.jpg'); await setLS(p, { mockRpcError: null }); await q.evaluate(() => { window.__froze = false; }); await Promise.all([online(p), online(q)]); await wait(p, 2000); await sync(p); expect((await db(p)).appraisal_media.filter(m => m.file_name === 'once.jpg').length === 1 && !(await Q(p)), '3: sent by both at once: one photo'); await X.ctx.close();
    // the phone's store can't be read, then can't be written: the photo is still sent
    await at(COMPS); await setLS(p, { mockOffline: 1 }); await add(p, 'unread.jpg'); await until(p, async () => /waiting/.test(await Q(p))); await p.evaluate(() => { const S = IDBObjectStore.prototype; window.__c = S.count; S.count = () => { throw new Error('store broken'); }; }); await setLS(p, { mockOffline: null }); await online(p);
    expect(await until(p, async () => await names(p) === 'unread.jpg'), '3: a store that can\'t be read: sent all the same: ' + await names(p)); await p.evaluate(() => { const S = IDBObjectStore.prototype; S.count = window.__c; S.put = () => { throw new Error('store full'); }; });
    await wait(p, 600); await add(p, 'unkept.jpg'); expect(await until(p, async () => /unkept\.jpg/.test(await names(p))), '3: one the phone couldn\'t store: sent all the same: ' + await names(p)); await X.ctx.close();
  }

  if (run(4)) {
    await at(SECT, 1280, K.seed({ views: [K.view(A1, 'RB home appraisal', 'draft', [D(1), D(2), D(3)])] }), 1800); const ids = () => p.$$eval('#absOrder [data-ord]', l => l.map(x => +x.dataset.ord.slice(-4)).join());
    await rpc(p, 'agent_photo_order_save', { p_property: HOME, p_ids: [3, 1, 2].map(D) }); await p.fill('#absPrivate', 'before');
    await p.evaluate(() => { document.querySelector('#absSave').click(); const t = document.querySelector('#absPrivate'); t.focus(); t.value = 'before and typed while saving'; t.setSelectionRange(6, 6); t.dispatchEvent(new Event('input', { bubbles: true })); const a = document.querySelector('#absAdBody'); a.value = 'RB typed too'; a.dispatchEvent(new Event('input', { bubbles: true })); }); await until(p, async () => /^Saved/.test(await note(p, 'absSave')));
    out.sect = [await ids(), await p.$eval('#absPrivate', e => e.value), await p.$eval('#absAdBody', e => e.value), await p.evaluate(() => document.activeElement.id + document.activeElement.selectionStart)]; expect(out.sect.join('|') === '3,1,2|before and typed while saving|RB typed too|absPrivate6', '4: the order moved elsewhere is drawn, and what was typed meanwhile is still there: ' + out.sect.join('|'));
    expect(/isn't saved yet: save again\./.test(await note(p, 'absSave')) && (await db(p)).appraisal_views.find(v => v.id === A1).private_notes === 'before', '4: said to be not saved yet, and it isn\'t: ' + await note(p, 'absSave'));
    X.ctx.answer = false; X.ctx.asks.length = 0; await p.evaluate(() => { const a = document.querySelector('#absPage a[data-plink]'); a.click(); }); await wait(p, 500); expect(X.ctx.asks.length > 0 && !!(await p.$('#absPage')), '4: leaving asks first'); X.ctx.answer = true;
    await p.click('#absSave'); await until(p, async () => (await db(p)).appraisal_views.find(v => v.id === A1).private_notes === 'before and typed while saving'); await wait(p, 400); const v = (await db(p)).appraisal_views.find(x => x.id === A1); expect(v.private_notes === 'before and typed while saving' && v.setup.home.ad.body === 'RB typed too' && !/save again/.test(await note(p, 'absSave')), '4: saved again: all of it');
    // a photo moved while it saves: it stays moved, goes with the next save, and typed notes survive that redraw too
    await setLS(p, { mockRpcDelay: 700 }); await p.fill('#absPrivate', 'moved one'); await p.click('#absSave'); await p.click(`#absOrder [data-ord="${D(1)}"] [data-ord-mv="1"]`); await wait(p, 1800); await setLS(p, { mockRpcDelay: null }); expect(await ids() === '3,2,1' && await p.$eval('#absPrivate', e => e.value) === 'moved one', '4: a photo moved while it saved stays moved: ' + await ids()); await p.click('#absSave'); await wait(p, 1200);
    expect((await db(p)).appraisal_views.find(x => x.id === A1).setup.home.photos.map(x => +x.slice(-4)).join() === '3,2,1', '4: and is saved next time'); await X.ctx.close();
  }

  if (run(5)) {
    await at(PB); const open = async () => { await p.click(`#repoPhotos [data-ord-more="${D(2)}"]`); await wait(p, 200); await p.click('#repoOne [data-rp-edit]'); await p.fill('#repoOne [data-re="caption"]', 'typed words'); }, has = () => p.$eval('#repoOne [data-re="caption"]', e => e.value + '|' + !e.closest('.repo-edit').hidden).catch(() => 'GONE'), all = 'typed words|true';
    await file(p); await open(); await p.click(`#repoPhotos [data-ord="${D(4)}"] [data-ord-mv="1"]`); await wait(p, 900); expect(await has() === all, '5: Details, after an arrow: ' + await has());
    await p.click('#repoSelect'); await wait(p, 300); await p.click('.ord-selbar .ord-seldone'); await wait(p, 300); expect(await has() === all, '5: after Select and Done: ' + await has());
    await p.focus('#repoOne [data-re="caption"]'); await p.evaluate(() => document.activeElement.setSelectionRange(3, 3)); await p.setInputFiles('[data-repo-in="camera"]', [await jpg(p, 'n.jpg')]); await until(p, async () => (await db(p)).property_documents.some(d => d.name === 'n.jpg')); await wait(p, 900); expect(await has() === all && await p.evaluate(() => (document.activeElement.dataset || {}).re + document.activeElement.selectionStart) === 'caption3', '5: after another photo arrives, with the cursor where it was: ' + await has());
    expect(!(await side(p)), '5: no sideways scroll'); await p.click('#repoOne [data-re-save]'); await until(p, async () => (await db(p)).property_documents.find(d => d.id === D(2)).caption === 'typed words'); await wait(p, 700); expect((await db(p)).property_documents.find(d => d.id === D(2)).caption === 'typed words' && await p.$eval('#repoOne .repo-edit', e => e.hidden), '5: Save saves it and closes it');
    await p.click('#repoOne [data-rp-edit]'); await p.fill('#repoOne [data-re="caption"]', 'not this'); await p.click('#repoOne [data-re-cancel]'); await p.click(`#repoPhotos [data-ord="${D(4)}"] [data-ord-mv="-1"]`); await wait(p, 900); expect(await p.$eval('#repoOne .repo-edit', e => e.hidden) && (await db(p)).property_documents.find(d => d.id === D(2)).caption === 'typed words', '5: Cancel lets it go'); await X.ctx.close();
  }

  if (run(9)) {
    // a comparable's editor, while a photo is moved on another comparable
    await at(COMPS, 390, two()); await p.click('#cmpEdit-' + C2); await wait(p, 900); await p.fill('#cfAddr', 'RB typed'); await p.selectOption('#cfStatus', 'listed'); await p.check('#cfTim', { force: true }); await p.fill('#cfCmp', 'This home and yours');
    await p.click('#cmpSel-' + C1); await p.click(`[data-ord-tick="${M(3)}"]`); await p.click('.ord-selbar:not([hidden]) [data-ord-act="front"]'); await wait(p, 1500);
    out.ed = await p.evaluate(() => { const v = i => document.getElementById(i); return v('cfAddr') ? [v('cfAddr').value, v('cfStatus').value, v('cfSaleBox').hidden, v('cfTim').checked, v('cfCmp').value, v('cfPriv').value].join('|') : 'CLOSED'; }); expect(out.ed === 'RB typed|listed|false|true|This home and yours|RB kept note', '9: the editor keeps what was typed: ' + out.ed);
    expect((await db(p)).appraisal_media.find(m => m.id === M(3)).position === 1, '9: and the photo did move'); await p.click('#cfCancel'); await wait(p, 900); await p.click('#cmpEdit-' + C2); await wait(p, 900); expect(await p.$eval('#cfAddr', e => e.value) === 'RB 14 Seal Road, Rbvale', '9: Cancel lets it go'); await X.ctx.close();
  }

  if (run(6)) {
    X = await K.open(b, 390, 'light', K.seed()); p = X.p; await setLS(p, { mockNoLink: '/p2.thumb.jpg', mockLinkAt: 1 }); const bad = `properties/${HOME}/photos/p3.thumb.jpg`; await p.addInitScript(k => { window.__repoBlobs = { [k]: new Blob(['not a picture'], { type: 'image/jpeg' }) }; }, bad); await file(p); await wait(p, 600);
    const src = n => p.$eval(`#repoPhotos [data-ord="${D(n)}"] img`, e => [String(e.getAttribute('src') || '').slice(0, 5), e.naturalWidth > 0].join('|')); expect(await src(2) === 'data:|true', '6: no link for the preview: the photo itself: ' + await src(2)); expect(await src(3) === 'data:|true', '6: a preview that won\'t open: the photo itself: ' + await src(3)); expect(await src(4) === 'data:|true', '6: the others as before'); await X.ctx.close();
  }

  if (run(7)) {
    X = await K.open(b, 390, 'light', K.seed()); p = X.p; await setLS(p, { mockLinkAt: 1 }); await file(p); const look = async () => { await p.click(`#repoPhotos [data-ord="${D(2)}"] .ord-pic`, { position: { x: 30, y: 60 } }); await p.waitForSelector('.lbx:not([hidden]) .lbx-img'); const a = await p.evaluate(() => { const s = document.querySelector('.lbx-img').getAttribute('src'); return Date.now() - +s.split('#at=')[1]; }); await p.click('.lbx-x'); await wait(p, 200); return a; };
    await look(); await p.evaluate(() => { const n = Date.now; Date.now = () => n() + 7 * 60000; }); const age = await look(); expect(age >= 0 && age < 90000, '7: opened again 7 minutes later, its links are new: ' + Math.round(age / 1000) + ' s old'); await X.ctx.close();
  }

  if (run(8)) {
    const lib = 'reinz_12345_' + 'ab'.repeat(16) + '.jpg'; X = await K.open(b, 390, 'light', K.seed({ edit: s => { s.appraisal_media.find(m => m.id === S(1)).file_name = lib; s.appraisal_views.find(v => v.id === A1).setup.copyPending = { media: [1, 2].map(n => ({ from: `appraisals/${AS}/comps/${CS}/m${n}.jpg`, comp: C1 })), assets: [] }; s.appraisal_media = s.appraisal_media.filter(m => m.appraisal_id !== A1); s.appraisal_versions = [{ appraisal_id: A1, previous_id: AS, chain_id: AS, made_by: K.AGENT, made_at: K.now }]; } })); p = X.p;
    await p.goto(PB + 'appraisals/' + A1); await wait(p, 1200); await p.click('#apFinishCopy'); await until(p, async () => (await db(p)).appraisal_media.filter(m => m.comp_id === C1).length === 2); const c = (await db(p)).appraisal_media.filter(m => m.comp_id === C1).sort((x, y) => x.position - y.position); out.copy = c.map(m => m.file_name + ':' + m.source).join();
    expect(out.copy === lib + ':library,m2.jpg:upload', '8: the library\'s own is filed as the library\'s, Tim\'s as his: ' + out.copy); expect((await db(p)).appraisal_media.find(m => m.id === S(1)).source === 'upload', '8: the sent one is untouched'); await X.ctx.close();
  }
  if (run(10)) {
    await at(SECT, 1280, K.seed({ views: [K.view(A1, 'RB home appraisal', 'draft', [D(1), D(2), D(3)])] }), 1800); const val = q => p.$eval(q, e => e.value), v1 = async () => (await db(p)).appraisal_views.find(x => x.id === A1);
    await p.check('input[name="absHeader"][value="own"]', { force: true }); await wait(p, 400); await setLS(p, { mockRpcDelay: 900 }); await p.setInputFiles('#absHeaderFile', [await jpg(p, 'head.jpg')]);
    await until(p, async () => /^Saving/.test(await note(p, 'absSave'))); await p.click('#absPrivate'); await p.keyboard.type('typed while it saved'); await p.evaluate(() => { document.querySelector('#absHomeOn').click(); document.querySelector('#absPrivate').setSelectionRange(5, 5); });
    await until(p, async () => /^Uploaded/.test(await note(p, 'absHeaderFile'))); await setLS(p, { mockRpcDelay: null }); await wait(p, 200);
    out.head = [await val('#absPrivate'), await p.evaluate(() => document.activeElement.id + document.activeElement.selectionStart), await p.$eval('#absHeader', e => /Using head\.jpg/.test(e.textContent)), !!(await p.$('#absFrame')), await note(p, 'absSave')].join('|');
    expect(out.head === 'typed while it saved|absPrivate5|true|true|What you changed while it saved isn\'t saved yet: save again.', '10: a header photo saved: it shows, and what was typed meanwhile is still there: ' + out.head); expect(!(await v1()).private_notes, '10: and isn\'t saved yet, as it says');
    const on = await p.isChecked('#absHomeOn'); await p.click('#absSave'); await until(p, async () => (await v1()).private_notes === 'typed while it saved'); await wait(p, 300); { const x = await v1(), a = (await db(p)).appraisal_assets.filter(y => y.appraisal_id === A1); expect(x.private_notes === 'typed while it saved' && x.setup.home.on === on && a.length === 1 && x.setup.headerOpt.asset === a[0].id, '10: saved again: all of it, the photo too'); }
    // taken off again, typing meanwhile
    await setLS(p, { mockRpcDelay: 900 }); await p.click('#absHeaderRm'); await until(p, async () => /^Saving/.test(await note(p, 'absSave'))); await p.fill('#absPrivate', 'typed while it went'); await until(p, async () => /^Removed/.test(await note(p, 'absHeaderFile'))); await setLS(p, { mockRpcDelay: null });
    expect(await val('#absPrivate') === 'typed while it went' && !(await p.$('#absHeaderRm')) && !(await db(p)).appraisal_assets.filter(y => y.appraisal_id === A1).length, '10: removed: it has gone, and the typing hasn\'t: ' + await val('#absPrivate'));
    // a save refused after a photo was moved while it was on its way: said at the button there now, and it can be pressed again
    await p.click('#absSave'); await wait(p, 900); await setLS(p, { mockRpcError: JSON.stringify({ name: 'agent_appraisal_save', message: 'RB refused' }) }); await p.evaluate(i => { document.querySelector('#absSave').click(); document.querySelector(`#absOrder [data-ord="${i}"] [data-ord-mv="1"]`).click(); }, D(1)); await until(p, async () => /^Not saved/.test(await note(p, 'absSave'))); await setLS(p, { mockRpcError: null });
    out.refused = [await p.$eval('#bn-absSave', e => e.isConnected && e.offsetHeight > 0 && e.textContent).catch(() => 'NOTHING SAID'), await p.$eval('#absSave', e => e.disabled)].join('|'); expect(/^Not saved.*RB refused/.test(out.refused) && /false$/.test(out.refused), '10: a refused save says so after a redraw: ' + out.refused);
    // the viewer's links, an hour and more after the screen was opened
    await setLS(p, { mockLinkAt: 1 }); await p.evaluate(() => { const n = Date.now; Date.now = () => n() + 65 * 60000; }); await p.click(`#absPhotos [data-ord-see="${D(4)}"]`); await p.waitForSelector('.lbx:not([hidden]) .lbx-img'); const old = await p.evaluate(() => Date.now() - +(document.querySelector('.lbx-img').getAttribute('src').split('#at=')[1] || 0)); expect(old >= 0 && old < 90000, '10: the viewer\'s links are new: ' + Math.round(old / 1000) + ' s old'); await X.ctx.close();
  }

  if (run(11)) {
    await at(PB); await file(p); const box = () => p.$eval('#repoOne [data-re="room"]', e => e.value).catch(() => 'GONE'), room = async n => (await db(p)).property_documents.find(d => d.id === D(n)).room;
    const move = async (n, to) => { await p.click('#repoSelect'); await p.click(`[data-ord-tick="${D(n)}"]`); await p.click('.ord-selbar:not([hidden]) [data-ord-act="room"]'); await wait(p, 300); await p.evaluate(t => [...document.querySelectorAll('.ord-selask button')].find(b => b.textContent.trim() === t).click(), to); await until(p, async () => await room(n) === to); await wait(p, 900); };
    await p.click(`#repoPhotos [data-ord-more="${D(2)}"]`); await wait(p, 200); await p.click('#repoOne [data-rp-edit]'); await p.fill('#repoOne [data-re="caption"]', 'typed words'); const was = await box(), to = await p.$$eval('#repoOne [data-re="room"] option', (l, w) => l.map(o => o.value).filter(x => x && x !== w).slice(-2), was);
    await move(2, to[0]); expect(await box() === to[0] && await p.$eval('#repoOne [data-re="caption"]', e => e.value) === 'typed words', '11: the open Details shows the room it was moved to: ' + await box());
    await p.selectOption('#repoOne [data-re="room"]', to[1]); await move(2, was || to[0]); expect(await box() === to[1], '11: a room he picked there himself stays picked: ' + await box());
    await p.click('#repoOne [data-re-save]'); await until(p, async () => await room(2) === to[1]); expect(await room(2) === to[1], '11: and Save saves it: ' + await room(2)); await X.ctx.close();
  }

  if (run(12) || ONLY.some(o => /^12./.test(o))) {
    // uploads and saves of an appraisal that take their time or lose the signal, in turn: ups and saves, each [{ d: ms, fail }]
    const slow = () => { const sl = ms => new Promise(r => setTimeout(r, ms)), next = k => { const q = JSON.parse(localStorage.getItem(k) || '[]'), x = q.shift(); localStorage.setItem(k, JSON.stringify(q)); return x || {}; }, lost = { data: null, error: { message: 'Failed to fetch' } }; let real;
      Object.defineProperty(window, 'supabase', { configurable: true, get: () => real, set: v => { const make = v.createClient; v.createClient = (...a) => { const c = make(...a), from = c.storage.from.bind(c.storage), rpc = c.rpc.bind(c);
        c.storage.from = b => { const o = from(b), up = o.upload; o.upload = async (...x) => { const n = next('ups'); if (n.d) await sl(n.d); return n.fail ? lost : up.apply(o, x); }; return o; };
        c.rpc = (n, ...x) => { if (n !== 'agent_appraisal_save') return rpc(n, ...x); const q = next('saves'); if (!q.d) return rpc(n, ...x); return (async () => { if (q.d) await sl(q.d); if (q.fail) return lost; const r = await rpc(n, ...x); return q.lost ? lost : r; })(); }; return c; }; real = v; } }); };
    const sect = a => 'appraisals/' + a + '/sections', nav = (p, to) => p.evaluate(u => { history.pushState({}, '', u); window.dispatchEvent(new PopStateEvent('popstate', { state: {} })); }, PB + to), view = async a => (await db(p)).appraisal_views.find(x => x.id === a), files = async () => (await db(p)).appraisal_assets.map(a => a.file_name + (a.appraisal_id === A1 ? '' : '@other')).join();
    const go = async () => { X = await K.open(b, 1280, 'light', K.seed({ views: [K.view(A1, 'RB one', 'draft', [D(1), D(2)]), K.view(K.A2, 'RB two', 'draft', [D(3)])], edit: s => { const [v, w] = s.appraisal_views; v.private_notes = 'ONE notes'; v.setup.home.ad = { title: 'To ONE', body: 'ONE ad', ticked: true }; v.setup.header = 'own'; w.private_notes = 'TWO notes'; w.setup.home.ad = { title: 'To TWO', body: 'TWO ad', ticked: false }; w.setup.buyers = { text: 'TWO buyers', tags: ['two'], ticked: true }; w.setup.header = 'own'; } })); p = X.p; await p.addInitScript(slow); await p.goto(PB + sect(A1)); await wait(p, 1500); };
    const slowly = (ups, saves) => setLS(p, { ups: JSON.stringify(ups || []), saves: JSON.stringify(saves || []) }), head = async n => p.setInputFiles('#absHeaderFile', [await jpg(p, n)]), said = r => until(p, async () => r.test(await note(p, 'absHeaderFile')), 9000), part = x => { const l = ONLY.filter(o => /^12./.test(o)); return !l.length || l.includes('12' + x); }, used = async a => { const d = await db(p), h = ((await view(a)).setup.headerOpt || {}).asset, x = d.appraisal_assets.find(y => y.id === h); return h ? x ? x.file_name : 'MISSING FILE' : 'none'; };
    const asked = async (yes, to) => { X.ctx.answer = yes; X.ctx.asks.length = 0; await nav(p, to); await wait(p, 900); X.ctx.answer = true; return JSON.stringify(X.ctx.asks); }, on = a => p.$eval('#absPage', (e, x) => e.dataset.aid === x, a).catch(() => false), objs = async () => Object.keys((await db(p)).storage_objects).filter(k => /\/(header|intro)\//.test(k)).length;
    // to another appraisal's Sections while it goes up: he is asked. No: it goes on. Yes: it stops, and neither appraisal is changed
    if (part('a')) { await go(); await slowly([{ d: 2500 }]); await head('a.jpg'); await said(/^Uploading/); let q = await asked(false, sect(K.A2)); expect(/still going up/.test(q) && await on(A1), '12: leaving asks first: ' + q); expect(await said(/^Uploaded/) && await used(A1) === 'a.jpg', '12: he stayed: it goes on: ' + await used(A1));
      await slowly([{ d: 2500 }]); await head('b.jpg'); await said(/^Uploading/); q = await asked(true, sect(K.A2)); await until(p, () => on(K.A2)); await p.fill('#absPrivate', 'TWO typed'); await wait(p, 3000); const o = await view(A1), t = await view(K.A2); out.two = [o.private_notes, o.setup.home.ad.body, (o.setup.buyers || {}).text || '', await used(A1), t.private_notes, await used(K.A2), await files(), await objs(), await p.$eval('#absPrivate', e => e.value)].join('|');
      expect(out.two === 'ONE notes|ONE ad||a.jpg|TWO notes|none|a.jpg|1|TWO typed', '12: he left: it stopped, nothing of it is kept, and nothing of the other appraisal is on the first: ' + out.two);
      // a save on its way when he leaves is finished first, and what opens next has it
      await nav(p, sect(A1)); await until(p, () => on(A1)); await slowly([], [{ d: 1500 }]); await p.fill('#absPrivate', 'saved on the way out'); await p.click('#absSave'); X.ctx.asks.length = 0; await nav(p, 'appraisals/' + A1 + '/setup'); await until(p, async () => !(await p.$('#absPage'))); expect(!X.ctx.asks.length && (await view(A1)).private_notes === 'saved on the way out' && await used(A1) === 'a.jpg', '12: a save on its way is finished before he goes: ' + JSON.stringify(X.ctx.asks)); 
      // a new header waiting behind that save: both finish, nothing is asked, and the page he goes to has the new one
      await nav(p, sect(A1)); await until(p, () => on(A1)); await wait(p, 500); await slowly([], [{ d: 2500 }, { d: 600 }]); await head('a2.jpg'); await p.click('#absSave'); await until(p, async () => /a2\.jpg/.test(await files())); X.ctx.asks.length = 0; await nav(p, 'appraisals/' + A1 + '/setup'); await until(p, async () => !(await p.$('#absPage')), 9000);
      expect(!X.ctx.asks.length && await used(A1) === 'a2.jpg' && await files() === 'a2.jpg', '12: a header behind a save goes on first: ' + JSON.stringify(X.ctx.asks) + await used(A1) + ' ' + await files()); await X.ctx.close(); }
    // the introduction chosen while the header goes up waits its turn; each still says how it ended
    if (part('b')) { await go(); await slowly([{ d: 1200 }, { d: 300, fail: 1 }]); await head('c.jpg'); await said(/^Uploading/); await p.setInputFiles('#absIntroFile', [{ name: 'v.mp4', mimeType: 'video/mp4', buffer: Buffer.from('xx') }]); await wait(p, 200); expect(/^Waiting for the other file/.test(await note(p, 'absIntroFile')), '12: a second file waits its turn: ' + await note(p, 'absIntroFile'));
      await until(p, async () => /^Not uploaded/.test(await note(p, 'absIntroFile')), 20000); out.both = [await note(p, 'absHeaderFile'), await note(p, 'absIntroFile')].join('|'); expect(/^Uploaded.*\|Not uploaded/.test(out.both), '12: and both say how they ended: ' + out.both);
      // the signal lost after a redraw; "Leave it to Claude" chosen and saved meanwhile stays chosen
      await slowly([{ d: 900, fail: 1 }]); await head('d.jpg'); await said(/^Uploading/); await p.click('#absHeardAdd'); expect(await said(/^Uploading/), '12: a redraw keeps "Uploading"'); expect(await said(/^Not uploaded/), '12: a failed upload says so after a redraw: ' + await note(p, 'absHeaderFile'));
      await slowly([{ d: 1500 }]); await head('e.jpg'); await said(/^Uploading/); await p.check('input[name="absHeader"][value="claude"]', { force: true }); await wait(p, 200); await p.click('#absSave'); await until(p, async () => /e\.jpg/.test(await files()) && !/c\.jpg/.test(await files())); await wait(p, 400); expect((await view(A1)).setup.header === 'claude' && await used(A1) === 'e.jpg', '12: "Leave it to Claude" chosen meanwhile stays'); await X.ctx.close(); }
    // saves that fail
    if (part('c')) { await go(); await head('f.jpg'); await said(/^Uploaded/); await slowly([], [{ d: 1000, fail: 1 }]); await head('g.jpg'); await until(p, async () => /g\.jpg/.test(await files())); await p.click('#absHeardAdd'); await p.fill('#absL0', 'a line'); await p.click('#absSave');   // his own save waits behind the one that fails
      await until(p, async () => ((await view(A1)).setup.heard || { lines: [] }).lines.length === 1); await wait(p, 500); out.kept = [await used(A1), await files(), await objs(), await p.$eval('#absHeader', e => /Using f\.jpg/.test(e.textContent))].join('|'); expect(out.kept === 'f.jpg|f.jpg|1|true', '12: not saved: the one in use stays, through his own save straight after: ' + out.kept);
      await slowly([], [{ d: 300, fail: 1 }]); await p.click('#absHeaderRm'); expect(await said(/^Not removed/) && await used(A1) === 'f.jpg', '12: not removed: still in use'); await p.click('#absSave'); await wait(p, 700); expect(await used(A1) === 'f.jpg', '12: and after a save: ' + await used(A1));
      // saved, but the answer never came back
      await slowly([], [{ d: 200, lost: 1 }]); await head('h.jpg'); expect(await said(/^Uploaded/) && await used(A1) === 'h.jpg' && await files() === 'h.jpg', '12: saved, though its answer was lost: it stays on: ' + await used(A1) + ' ' + await files()); await X.ctx.close(); }
  }
  await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { errs.push('crash: ' + e.stack); out.errs = errs; console.log(JSON.stringify(out, null, 1)); process.exit(1); });
