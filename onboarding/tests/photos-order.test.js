// Photos bundle, part 3 (082): one order for a home's photos, "set uniformly and updated everywhere, from wherever the selection is found"
// (Tim, 15 December 2026), against the mock database with an invented home (photos-kit.js).
// Checked: the property file's photos as numbered tiles by room; a drag, the arrows and Main each save one order for the whole home in one
// all-or-nothing step; a tap opens a photo and a drag never does; moves made while one is saving; a save that fails, is refused, or saves but
// loses its answer; a new photo lands last; nobody can set a place directly; every unsent appraisal follows with exactly the same photos and a
// sent one never changes; the Sections screen left open with the older order; an order set on Sections is the home's; the vendors'
// list, a lead's card and strip and the first visit all follow; with no order set they are as they were.
const K = require('./photos-kit.js'); const { D, HOME, A1, A2, AS, PB, errs, out, expect, wait, db, setLS, rpc, side, tiles, calls, drag, n_, file, unfold } = K;
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=', 'base64');
const J = JSON.stringify;
(async () => {
  const b = await K.chromium.launch();
  const inDb = async p => (await db(p)).property_documents.filter(d => d.property_id === HOME && d.kind === 'Photo' && !d.archived_at && d.position != null).sort((x, y) => x.position - y.position).map(d => n_(d.id)).join();
  const note = p => p.textContent('#repoOrdNote');
  const nums = (p, id) => p.$eval(`#repoPhotos [data-ord="${D(id)}"] .ord-n`, e => +e.textContent);
  const nav = async (p, a, ms) => { await p.evaluate(a => { const l = document.createElement('a'); l.href = '/portal/' + a; l.dataset.plink = a; document.body.appendChild(l); l.click(); l.remove(); }, a); await wait(p, ms || 1200); };
  const avs = async p => { const L = (await db(p)).appraisal_views, f = id => L.find(v => v.id === id); return { f, list: id => f(id).setup.home.photos.map(n_).join(), sec: id => f(id).sections.find(s => s.type === 'home').photos.map(n_).join() }; };

  // ── 1. the property file: tiles by room, numbered by place in the home, the first is the main photo ──
  let X = await K.open(b, 390, 'light', K.seed({ views: [K.view(A1, 'RB first draft', 'draft', [D(1), D(5), D(9)]), K.view(A2, 'RB second draft', 'draft', [D(2), D(3)]), K.view(AS, 'RB sent appraisal', 'sent', [D(5), D(2), D(1)])] })), p = X.p; await file(p);
  expect(J(await p.$$eval('#repoPhotos .ord-roomh > span', l => l.map(x => x.textContent))) === J(['Front of house', 'Kitchen', 'Lounge', 'Bedroom', 'Other photos']), 'the rooms, in the order of their first photo');
  expect((await tiles(p, '#repoPhotos')).join() === '1,9,11,2,3,4,5,6,7,8,10' && (await nums(p, 11)) === 11 && (await nums(p, 4)) === 4, 'each tile says its place in the whole home, never moved ones in the order taken');
  expect(await p.$eval(`#repoPhotos [data-ord="${D(1)}"]`, e => e.classList.contains('ord-main') && e.querySelector('.ord-first').offsetParent !== null) && (await p.$$('#repoPhotos .ord-main')).length === 1, 'only the first of all is the main photo');
  expect((await p.$$('#repoPhotos [data-ord] img')).length === 11 && (await p.$$eval('#repoPhotos img', l => l.every(i => i.getAttribute('src')))), 'every tile has its picture'); expect(!!(await p.$('#repoSaved [data-doc="' + K.u('4', 90) + '"]')) && !(await p.$('#repoPhotos + .repo-item')), 'the LIM is still a row in its folder');
  expect(await p.$$eval('#repoPhotos .ord-tile', l => l.every(t => { const r = t.getBoundingClientRect(); return [...t.querySelectorAll('.ord-bar > *')].filter(x => x.offsetParent && !x.classList.contains('ord-more')).every(x => x.getBoundingClientRect().right <= r.right + 1); })), '390 px: a tile\'s arrows and Main fit inside it'); expect(!(await side(p)), '390 px: no sideways scroll');
  expect(!(await inDb(p)), 'nothing has a place yet: opening the page sets nothing');

  // ── 2. a drag, the arrows, Main: one order for the home, saved whole; the drafts follow, the sent one doesn't ──
  const sent0 = J((await avs(p)).f(AS)), ups = (await db(p)).property_documents.map(d => d.updated_at).join();
  await drag(p, D(11), D(1)); expect((await tiles(p, '#repoG0')).join() === '11,1,9', 'the drag: the photo is first in its room: ' + (await tiles(p, '#repoG0')).join()); expect(!(await p.$('.lbx:not([hidden])')), 'a drag never opens the photo');
  expect((await inDb(p)) === '11,2,3,4,5,6,7,8,1,10,9', 'the photos of that room change places among themselves, every other photo stays where it is: ' + await inDb(p)); expect(/^Order saved\.$/.test(await note(p)), 'it says so: ' + await note(p)); expect((await calls(p)).join() === 'agent_photo_order_save', 'one call for the whole move');
  { const v = await avs(p); expect(v.list(A1) === '5,1,9' && v.sec(A1) === '5,1,9' && v.list(A2) === '2,3', 'the drafts follow, the same photos: ' + v.list(A1)); expect(J(v.f(AS)) === sent0, 'the sent appraisal is exactly as it was'); }
  await p.click(`#repoPhotos [data-ord="${D(2)}"] [data-ord-mv="1"]`); await wait(p, 700); expect((await tiles(p, '#repoG1')).join() === '3,2' && (await inDb(p)).startsWith('11,3,2,4'), 'the arrow: ' + await inDb(p));
  expect(await p.evaluate(id => { const a = document.activeElement, t = a && a.closest('[data-ord]'); return !!t && t.dataset.ord === id; }, D(2)), 'focus stays on the photo that moved, though the screen was drawn again'); expect((await avs(p)).list(A2) === '3,2', 'the second draft follows');
  await p.click(`#repoPhotos [data-ord-first="${D(5)}"]`); await wait(p, 700); expect((await inDb(p)).startsWith('5,11,3,2,4') && await p.$eval(`#repoPhotos [data-ord="${D(5)}"]`, e => e.classList.contains('ord-main')) && (await p.textContent('#repoPhotos .ord-roomh > span')) === 'Lounge', 'Main puts it first of the whole home, its room first');
  expect((await db(p)).property_documents.map(d => d.updated_at).join() === ups && !(await db(p)).property_document_events.length, 'moving photos isn\'t changing them: no history row, the photo\'s own date stays');

  // ── 3. a tap opens the photo in the viewer, with the home's others in order ──
  await p.click(`#repoPhotos [data-ord="${D(3)}"] .ord-pic`); await wait(p, 500); expect(/3 of 11/.test(await p.textContent('.lbx-at')), 'a tap opens that photo, the home\'s others to swipe through: ' + await p.textContent('.lbx-at')); await p.click('.lbx-x'); await wait(p, 200);
  await p.click(`#repoPhotos [data-ord-more="${D(3)}"]`); await wait(p, 200); expect(!!(await p.$(`#repoOne [data-doc="${D(3)}"] [data-rp-share]`)) && !!(await p.$('#repoOne [data-rp-archive]')) && !!(await p.$('#repoOne [data-rp-open]')) && !!(await p.$('#repoOne [data-rp-edit]')), 'the dots open one photo\'s Open, Details, Share and Remove'); await p.click(`#repoPhotos [data-ord-more="${D(3)}"]`); await wait(p, 100); expect(!(await p.$('#repoOne')), 'and close them');

  // ── 4. moves made while one is still saving: each goes in turn, nothing is lost ──
  { const was = await inDb(p); await setLS(p, { mockHomeDelay: 700, mockHomeCalls: null }); const mv = async (id, d) => { await p.click(`#repoPhotos [data-ord="${D(id)}"] [data-ord-mv="${d}"]`); await wait(p, 60); };
    await mv(7, 1); await mv(3, 1); await mv(9, -1); const shown = await tiles(p, '#repoPhotos'); await wait(p, 2600); await setLS(p, { mockHomeDelay: null });
    expect((await tiles(p, '#repoPhotos')).join() === shown.join() && (await inDb(p)) !== was, 'three quick moves: the screen keeps all three'); expect((await calls(p)).length === 2, 'the first, then the rest in one: ' + (await calls(p)).length); { const L = (await inDb(p)).split(','), at = n => L.indexOf(String(n)); expect(at(8) < at(7) && at(2) < at(3) && at(9) < at(1), 'and all three are saved: ' + L.join()); expect(/Order saved/.test(await note(p)), 'and it says so'); } }

  // ── 5. a save that fails, one that is refused, one that saved but whose answer was lost ──
  { const was = await inDb(p), seen = await tiles(p, '#repoPhotos'), one = `#repoPhotos [data-ord="${D(8)}"] [data-ord-mv="1"]`;
    await setLS(p, { mockHomeFail: 'Failed to fetch' }); await p.click(one); await wait(p, 900); expect((await inDb(p)) === was && (await tiles(p, '#repoPhotos')).join() === seen.join() && /^Not saved\. Check you have signal/.test(await note(p)), 'no signal: back to the order that is saved, and it says so: ' + await note(p));
    await setLS(p, { mockHomeFail: 'Property not found' }); await p.click(one); await wait(p, 900); expect((await tiles(p, '#repoPhotos')).join() === seen.join() && /^Not saved: Property not found\.$/.test(await note(p)), 'refused: the same, with the reason: ' + await note(p));
    await setLS(p, { mockHomeFail: null, mockLoseReply: 'agent_photo_order_save' }); await p.click(one); await wait(p, 900); expect((await inDb(p)) !== was && (await tiles(p, '#repoPhotos')).join() !== seen.join() && /^Order saved\.$/.test(await note(p)), 'saved but the answer lost: the screen shows what the database holds: ' + await note(p)); }

  // ── 6. a new photo lands last; an out-of-date list never drops or doubles a photo; nobody sets a place directly ──
  { const was = await inDb(p); await p.setInputFiles('[data-repo-in="camera"]', [{ name: 'new.png', mimeType: 'image/png', buffer: PNG }]); await p.waitForFunction(() => document.querySelectorAll('#repoPhotos [data-ord]').length === 12, null, { timeout: 9000 }).catch(() => null); await wait(p, 400);
    expect((await p.$$eval('#repoPhotos .ord-n', l => Math.max(...l.map(x => +x.textContent)))) === 12 && (await inDb(p)) === was, 'a new photo is the 12th and last, with no place until something is moved'); const nid = (await db(p)).property_documents.find(d => d.name === 'new.png' || !/^4{8}/.test(d.id)).id;
    const r = await rpc(p, 'agent_photo_order_save', { p_property: HOME, p_ids: [D(8), D(8), K.u('4', 999), D(2)] }); expect(r.data && r.data.ids.length === 12 && new Set(r.data.ids).size === 12 && r.data.ids[0] === D(8) && r.data.ids[1] === D(2) && r.data.ids[11] === nid, 'a list missing photos, with one twice and one unknown: those sent first, then the rest in their present order'); expect(r.data.ids.slice(2, 11).map(n_).join() === was.split(',').filter(x => x !== '8' && x !== '2').join(), 'the rest keep their order');
    const w = await p.evaluate(async id => { const c = window.supabase.createClient(); const x = await c.from('property_documents').update({ position: 1 }).eq('id', id); return x.error && x.error.message; }, D(3)); expect(w === 'A home\'s photos are put in order together', 'the database refuses a place set on one photo: ' + w); }
  await X.ctx.close();

  // ── 7. Sections open while the home's photos are moved on another screen; an order set on Sections is the home's ──
  X = await K.open(b, 1280, 'light', K.seed({ views: [K.view(A1, 'RB first draft', 'draft', [D(1), D(2), D(4)]), K.view(A2, 'RB second draft', 'draft', [D(1), D(4)]), K.view(AS, 'RB sent appraisal', 'sent', [D(5), D(2), D(1)])] })); p = X.p;
  await file(p); expect(!(await side(p)), '1280 px: no sideways scroll'); await p.goto(PB + `appraisals/${A1}/sections`); await wait(p, 1300); expect((await tiles(p, '#absOrder')).join() === '1,2,4', 'sanity: Sections shows the order now');
  await rpc(p, 'agent_photo_order_save', { p_property: HOME, p_ids: [D(4)] }); expect((await avs(p)).list(A1) === '4,1,2' && (await tiles(p, '#absOrder')).join() === '1,2,4', 'sanity: moved on another screen, this one still shows the older order');
  await p.click('#absSave'); await wait(p, 1500);   // the older order goes up with the rest of the set-up, and nothing was moved here
  { const v = await avs(p); expect(v.list(A1) === '4,1,2' && v.sec(A1) === '4,1,2', 'a save from the screen with the older order keeps the home\'s order: ' + v.list(A1)); expect((await tiles(p, '#absOrder')).join() === '4,1,2', 'and that screen now shows it: ' + (await tiles(p, '#absOrder')).join()); expect((await inDb(p)).startsWith('4,1,2'), 'the home\'s order is untouched');
    // moved here: it is the home's order once saved, not before
    await setLS(p, { mockHomeCalls: null }); await drag(p, D(2), D(4), '#absOrder'); await wait(p, 200); expect((await tiles(p, '#absOrder')).join() === '2,4,1' && !(await calls(p)).length && (await inDb(p)).startsWith('4,1,2'), 'dragged on Sections: nothing saved until Save: ' + (await tiles(p, '#absOrder')).join()); await p.click('#absSave'); await wait(p, 1500);
    expect((await inDb(p)).startsWith('2,4,1') && (await avs(p)).list(A1) === '2,4,1' && (await avs(p)).list(A2) === '4,1', 'saved: the home, this appraisal and the other draft all have it: ' + await inDb(p)); expect((await avs(p)).list(AS) === '5,2,1', 'the sent one keeps the order it was sent with');
    await setLS(p, { mockHomeFail: 'Failed to fetch' }); await drag(p, D(1), D(2), '#absOrder'); const keep = J((await avs(p)).f(A1)); await p.click('#absSave'); await wait(p, 900); expect(J((await avs(p)).f(A1)) === keep && /Not saved/.test(await p.textContent('#absPage')), 'the order can\'t be saved: nothing is, and it says so'); await setLS(p, { mockHomeFail: null }); await p.click('#absSave'); await wait(p, 1500); expect((await avs(p)).list(A1) === '1,2,4', 'Save again saves both');
    // a sent appraisal's Sections shows its own order, whatever the home's is
    await p.goto(PB + `appraisals/${AS}/sections`); await wait(p, 1200); expect((await tiles(p, '#absOrder')).join() === '5,2,1' && !(await p.$('#absPhotos')) && !(await p.$('#absOrder button')), 'the sent one: its own order, nothing to move or tick'); }

  // ── 8. what the vendors see: only what is shared, the photos in the home's order ──
  for (const n of [5, 2, 1]) await rpc(p, 'agent_repo_share', { p_id: D(n), p_on: true }); await rpc(p, 'agent_repo_share', { p_id: K.u('4', 90), p_on: true });
  await setLS(p, { mocksession: J({ user: { id: 'v-robin', email: 'rb-owner@example.com' } }) }); await p.goto(PB); await wait(p, 900);
  { const r = await rpc(p, 'vendor_repo_list', { p_property: HOME }); expect(r.data && r.data.filter(x => x.kind === 'Photo').map(x => n_(x.id)).join() === '1,2,5' && r.data.length === 4, 'the vendors\' list: the shared photos in the home\'s order: ' + J((r.data || []).map(x => n_(x.id)))); const no = await rpc(p, 'agent_photo_order_save', { p_property: HOME, p_ids: [D(2)] }), no2 = await rpc(p, 'agent_photos_do', { p_property: HOME, p_ids: [D(2)], p_do: 'remove', p_room: null }); expect(/^Only Tim/.test(no.err || '') && /^Only Tim/.test(no2.err || ''), 'a vendor can\'t order or change photos: ' + no.err); }
  await X.ctx.close();

  // ── 9. a lead's card and strip: the newest until the home has an order, then its main photo, unless Tim picked another ──
  X = await K.open(b, 390, 'dark', K.seed()); p = X.p; await p.goto(PB + 'leads'); await wait(p, 900);
  { const l = (await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: 'RB 77 Invented Street, Rbvale', name: 'Owen Solo' } })).data, pid = (await rpc(p, 'agent_lead_get', { p_id: l.id })).data.property.id;
    await p.evaluate(([from, to, skip]) => { const d = JSON.parse(localStorage.getItem('mockdb')); d.property_documents.filter(x => x.property_id === from && x.kind === 'Photo').slice(0, 5).forEach(x => d.property_documents.push(Object.assign({}, x, { id: x.id.replace('aaaa-4aaa', 'aaaa-4bbb'), property_id: to, path: x.path.replace(from, to), thumb_path: x.thumb_path.replace(from, to) }))); localStorage.setItem('mockdb', JSON.stringify(d)); }, [HOME, pid]);
    const N = n => D(n).replace('aaaa-4aaa', 'aaaa-4bbb'), strip = () => p.$$eval('#ldPics [data-strip-doc]', l => l.map(x => +x.dataset.stripDoc.slice(-4))), card = async () => { await p.goto(PB + 'leads'); await p.waitForSelector(`#ldRows li[data-lead="${l.id}"] img.lt-img`, { timeout: 8000 }).catch(() => null); return p.$eval(`#ldRows li[data-lead="${l.id}"] img.lt-img`, e => +e.dataset.doc.slice(-4)).catch(() => null); };
    expect((await card()) === 5, 'no order set: the newest photo is on the card, as before'); await p.goto(PB + 'properties/' + pid); await wait(p, 1300); expect((await strip()).join() === '5,1,2', 'the strip: the card\'s picture, then the home\'s photos in order: ' + (await strip()).join());
    await rpc(p, 'agent_photo_order_save', { p_property: pid, p_ids: [N(3), N(1), N(5)] }); expect((await card()) === 3, 'an order set: the main photo is on the card'); await p.goto(PB + 'properties/' + pid); await wait(p, 1300); expect((await strip()).join() === '3,1,5', 'and the strip follows the order: ' + (await strip()).join());
    // the same tiles are in the lead's own fold: moving one there is the home's order too, and the strip follows at once
    await p.click('#hmPage #ldRepo > summary'); await wait(p, 300); await p.click(`#repoPhotos [data-ord-first="${N(4)}"]`); await wait(p, 900); expect((await strip()).join() === '4,3,1', 'moved in the lead\'s fold: the strip follows: ' + (await strip()).join());
    await rpc(p, 'agent_lead_card', { p_id: l.id, p_doc: N(2) }); expect((await card()) === 2, 'one Tim picked stays on the card, whatever the order'); expect(!(await side(p)), 'dark, 390 px: no sideways scroll'); }

  // ── 10. the first visit: a room's photos on this phone show in the home's order ──
  await p.goto(PB + `properties/${HOME}/first-visit/new`); await wait(p, 1400); { const vid = await p.evaluate(() => location.pathname.split('/')[5]); await p.goto(PB + `properties/${HOME}/first-visit/${vid}/rooms`); await wait(p, 1200);
    if (!(await p.$('.fv-room.open'))) { const a = await p.$('#fvAddRoom'); if (a) { await a.click(); await wait(p, 200); await p.click('#fvAddRooms [data-fvaddroom="kitchen"]'); await wait(p, 500); } }
    await p.setInputFiles('.fv-room.open [data-fvphoto]', [1, 2, 3].map(n => ({ name: `v${n}.png`, mimeType: 'image/png', buffer: Buffer.concat([PNG, Buffer.from([n])]) }))); await p.waitForFunction(() => JSON.parse(localStorage.getItem('mockdb')).property_documents.filter(d => d.client_key).length >= 3, null, { timeout: 12000 }).catch(() => null); await wait(p, 800);
    const keys = () => p.$$eval('.fv-thumbs [data-k]', l => l.map(x => x.dataset.k)); const k0 = await keys(), docs = (await db(p)).property_documents.filter(d => d.client_key); out.visit = [k0.length, docs.length];
    expect(k0.length === 3 && docs.length === 3, 'sanity: three photos taken in a room at the first visit: ' + J(out.visit)); const at = k => docs.find(d => d.client_key === k).id, path = await p.evaluate(() => location.pathname.replace('/portal/', '')); await nav(p, 'properties/' + HOME, 1500); await unfold(p); await p.click(`#repoPhotos [data-ord-first="${at(k0[2])}"]`); await wait(p, 800); await nav(p, path, 1800);
    expect((await keys()).join() === [k0[2], k0[0], k0[1]].join(), 'the one made main on the property file is first in its room at the first visit: ' + (await keys()).map(k => k0.indexOf(k)).join()); expect(!(await side(p)), 'the first visit, 390 px: no sideways scroll'); }
  await X.ctx.close(); await b.close();
  console.log(J({ out, errs }, null, 1)); if (errs.length) process.exitCode = 1;
})().catch(e => { console.log(J({ crash: String(e && e.stack || e), out, errs: errs.concat(['crashed']) }, null, 1)); process.exit(1); });
