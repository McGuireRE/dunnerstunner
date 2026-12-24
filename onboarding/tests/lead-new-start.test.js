// 080, part 2 (Tim, 22 December 2026): New lead, the photo first, starting from a person, a property or a description, where it came from and
// what tipped him off, with and without signal; and the lead's page: what it starts from, source and signs changed with a tap, Find the
// address and Add the owner. Against the mock database, invented people and places only (tiles-help.js).
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  const T = await H.open(b, { width: 390, scheme: 'light', errs }), p = T.p;
  const bytes = async (type, colour) => Buffer.from(await p.evaluate(async ([type, colour]) => { const c = document.createElement('canvas'); c.width = 640; c.height = 480; const g = c.getContext('2d'); g.fillStyle = colour; g.fillRect(0, 0, 640, 480); const bl = await new Promise(r => c.toBlob(r, type, .85)); return Array.from(new Uint8Array(await bl.arrayBuffer())); }, [type, colour]));
  const shot = async (name, type, colour) => ({ name, mimeType: type, buffer: await bytes(type, colour || '#88a') });
  const newest = async () => (await T.db()).leads.slice(-1)[0], filed = (own, id) => p.waitForFunction(([own, id]) => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).find(d => d[own] === id && d.name !== 'photo.jpg'), [own, id], { timeout: 15000 }).then(() => T.db()).then(d => d.property_documents.filter(x => x[own] === id).slice(-1)[0]).catch(() => null);
  const press = async s => { await p.click(s); await T.wait(120); };

  // ── the page: photo first, then what it starts from ──
  await T.go('leads/new', 1200);
  const top = await p.evaluate(() => ['#ldShotBox', '[data-ldfrom="person"]', '#ldPlace', '[data-ldsrc]', '[data-ldsign]', '#ldNotes', '#ldSave'].map(s => Math.round(document.querySelector(s).getBoundingClientRect().top)));
  ok(top.every((y, i) => !i || y > top[i - 1]), 'in order: photo, starting from, the place, source, signs, a line of detail, Save: ' + top); ok(!(await T.side()), 'no sideways scroll');
  ok(JSON.stringify(await T.all('[data-ldfrom]')) === JSON.stringify(['A person', 'A property', 'A description']) && (await p.getAttribute('[data-ldfrom="property"]', 'aria-pressed')) === 'true', 'the three starts');
  ok((await p.$$('[data-ldsrc]')).length === 11 && !(await T.has('[data-ldsrc="sales_report"]')) && (await p.$$('[data-ldsign]')).length === 8, 'every source but Sales report (those make themselves), and the eight signs');
  ok(!(await p.isVisible('#ldKindRow')) && await p.evaluate(() => document.activeElement.id !== 'ldPlace'), 'selling or buying is not asked of a place, and the keyboard waits on a phone');

  // ── a description, with a photo, a source, two signs ──
  await press('[data-ldfrom="description"]'); ok(/Describe it/.test(await T.txt('#ldPlaceL')), 'a description asks for one');
  await p.fill('#ldPlace', '12 doors up from the invented chapel'); await p.setInputFiles('#ldShot', await shot('front.jpg', 'image/jpeg')); await T.wait(200);
  ok(await p.isVisible('#ldShotPic') && (await T.txt('#ldShotName')) === 'front.jpg' && (await T.txt('#ldShotT')) === 'Change it', 'the photo shows, and can be changed');
  await press('[data-ldsrc="spotted"]'); await press('[data-ldsrc="door_knocking"]'); await press('[data-ldsign="skip"]'); await press('[data-ldsign="vacant"]'); await press('[data-ldsign="garden"]'); await press('[data-ldsign="garden"]'); await p.fill('#ldNotes', 'Blue gate'); await press('#ldSave'); await T.wait(1600);
  let l = await newest(); ok(l.source === 'door_knocking' && JSON.stringify(l.signs) === JSON.stringify(['vacant', 'skip']) && l.place === '12 doors up from the invented chapel' && l.kind === 'seller' && l.notes === 'Blue gate', 'saved: one source, the signs, the words as typed: ' + JSON.stringify(l));
  let d = await T.db(); ok((d.properties.find(x => x.id === l.property_id) || {}).address === '', 'words that start with a number are not taken as an address when he says it is a description');
  const doc = await filed('property_id', l.property_id); ok(doc && doc.kind === 'Photo', 'a photo from the camera is filed as a photo: ' + JSON.stringify(doc && doc.kind));

  // ── the lead page ──
  await T.go('leads/' + l.id, 1500); out.about = await T.txt('#ldAbout');
  ok((await T.txt('#ldKindTag')) === 'Description' && /Door knocking/.test(await T.txt('#laSrcV')) && (await T.txt('#laSignsV')) === 'Looks vacant, Skip out the front' && await T.has('#laAddrGo') && await T.has('#laOwnerGo'), 'the lead page: Description, its source and signs, and the two things to find: ' + out.about);
  ok(!(await T.side()), 'the lead page: no sideways scroll'); ok(!(await p.isVisible('#laEd-source')), 'the chips wait behind the pen');
  await press('[data-lapen="source"]'); await press('[data-la="source"][data-v="letter"]'); await T.wait(300); ok((await newest()).source === 'letter' && /Golden Letters/.test(await T.txt('#laSrcV')) && (await p.getAttribute('[data-la="source"][data-v="letter"]', 'aria-pressed')) === 'true', 'a tap changes the source');
  await press('[data-la="source"][data-v="letter"]'); await T.wait(300); ok((await newest()).source === null && (await T.txt('#laSrcV')) === 'Not noted', 'a second tap takes it off');
  await press('[data-lapen="signs"]'); await press('[data-la="signs"][data-v="skip"]'); await T.wait(250); await press('[data-la="signs"][data-v="painting"]'); await T.wait(300); ok(JSON.stringify((await newest()).signs) === JSON.stringify(['vacant', 'painting']) && (await T.txt('#laSignsV')) === 'Looks vacant, Painting and touch-ups', 'signs come and go');
  // Find the address: the form opens ready to type, and the lead becomes a property; Add the owner, and it is a person
  await press('#laAddrGo'); ok(await p.evaluate(() => document.querySelector('#ldAddrFold').open && document.activeElement.id === 'ldAddr'), 'Find the address opens the address form'); await p.fill('#ldAddr', '77 Foundit Street, Kenmure, Dunedin'); await press('#ldAddrSave'); await T.wait(1500);
  ok((await T.txt('#ldKindTag')) === 'Property' && !(await T.has('#laAddrGo')) && await T.has('#laOwnerGo'), 'with an address it is a property'); d = await T.db(); ok(d.properties.filter(x => /Foundit/.test(x.address)).length === 1 && d.properties.find(x => /Foundit/.test(x.address)).id === l.property_id, 'the same record, with its address');
  await press('#laOwnerGo'); ok(await p.evaluate(() => document.querySelector('#ldAddP').open && document.activeElement.id === 'ldPName'), 'Add the owner opens the owner form'); await p.fill('#ldPName', 'Olive Foundowner'); await press('#ldPSave'); await T.wait(1600);
  ok((await T.txt('#ldKindTag')) === 'Person' && !(await T.has('#laOwnerGo')), 'with an owner it is a person'); ok((await T.db()).crm_contacts.filter(c => c.display_name === 'Olive Foundowner').length === 1, 'one person record');
  await T.go('leads', 1500); ok(/Olive Foundowner/.test(await T.txt(`li[data-lead="${l.id}"]`)) && (await T.txt(`li[data-lead="${l.id}"] .lt-kind`)) === 'Person', 'and its tile says so');

  // ── from a person: details first, buying or selling, a buyer's photo goes with them ──
  await T.go('leads/new', 1000); await press('[data-ldfrom="person"]'); ok(await p.isVisible('#ldName') && await p.isVisible('#ldKindRow') && await p.evaluate(() => document.querySelector('#ldName').getBoundingClientRect().top < document.querySelector('#ldPlace').getBoundingClientRect().top), 'a person: their details come first, with selling or buying');
  await p.check('input[name="ldKind"][value="buyer"]'); ok(!(await p.isVisible('#ldSignRow')), 'no signs for a buyer'); await p.setInputFiles('#ldShot', await shot('face.jpg', 'image/jpeg', '#caa')); await press('#ldSave'); ok(/Add their name, so the photo can be filed with them/.test(await T.txt('#ldNew')), 'a buyer with a photo and no name is asked for one');
  await p.fill('#ldName', 'Bea Buyerson'); await press('[data-ldsrc="event"]'); await press('#ldSave'); await T.wait(1600); l = await newest(); ok(l.kind === 'buyer' && l.source === 'event' && l.contact_id && !l.signs.length, 'the buyer is saved with the source');
  const face = await filed('contact_id', l.contact_id); ok(face && face.kind === 'Photo', 'and the photo is filed with the person'); ok((await T.db()).crm_contacts.find(c => c.id === l.contact_id).how_met === 'event', 'how he met them is filled from it');

  // ── a photo alone is enough; a screenshot stays a screenshot ──
  await T.go('leads/new', 1000); await p.setInputFiles('#ldShot', await shot('Screenshot 1.png', 'image/png', '#2a7')); await press('#ldSave'); await T.wait(1600); l = await newest(); ok(/^Photo taken \d+ \w+$/.test(l.place), 'a photo with nothing typed is a lead: ' + l.place); const sc = await filed('property_id', l.property_id); ok(sc && sc.kind === 'Post or listing screenshot', 'a phone screenshot is filed as one: ' + JSON.stringify(sc && sc.kind));

  // ── no signal: kept with its source, signs and photo, and sent whole ──
  await T.go('leads/new', 1000); await T.ctx.setOffline(true); await p.evaluate(() => { window.__offline = true; Object.defineProperty(navigator, 'onLine', { configurable: true, get: () => false }); window.dispatchEvent(new Event('offline')); }); await T.wait(200);
  await press('[data-ldfrom="description"]'); await p.fill('#ldPlace', 'Behind the invented hall'); await press('[data-ldsrc="spotted"]'); await press('[data-ldsign="scaffolding"]'); await p.setInputFiles('#ldShot', await (async () => ({ name: 'hall.jpg', mimeType: 'image/jpeg', buffer: await bytes('image/jpeg', '#3a5') }))()); await press('#ldSave'); await T.wait(900);
  out.kept = await T.txt('[data-capbox]'); ok(/1 capture kept on this phone/.test(out.kept) && /with a photo/.test(out.kept), 'kept on the phone with its photo: ' + out.kept); ok(!(await T.db()).leads.some(x => /invented hall/.test(x.place)), 'nothing sent yet');
  ok((await p.$$('[data-ldsrc][aria-pressed="true"], [data-ldsign][aria-pressed="true"]')).length === 0 && !(await p.isVisible('#ldShotPic')) && (await p.inputValue('#ldPlace')) === '', 'the form is clear for the next one');
  await T.ctx.setOffline(false); await p.evaluate(() => { window.__offline = false; Object.defineProperty(navigator, 'onLine', { configurable: true, get: () => true }); window.dispatchEvent(new Event('online')); }); await T.wait(2500);
  l = (await T.db()).leads.filter(x => /invented hall/.test(x.place)); ok(l.length === 1 && l[0].source === 'spotted' && JSON.stringify(l[0].signs) === '["scaffolding"]', 'sent once, with its source and signs: ' + JSON.stringify(l)); const hall = l[0] && await filed('property_id', l[0].property_id); ok(hall && hall.kind === 'Photo', 'and its photo');
  await T.ctx.close();

  // ── dark, and a lead page on a database without 080 ──
  const D = await H.open(b, { width: 390, scheme: 'dark', errs }); await D.go('leads/new', 1000); ok(!(await D.side()), 'dark: no sideways scroll');
  await D.ctx.addInitScript(() => { const t = setInterval(() => { if (!window.supabase || window.supabase.__w) return; const c0 = window.supabase.createClient; window.supabase.__w = 1; clearInterval(t); window.supabase.createClient = (...a) => { const c = c0(...a), r0 = c.rpc.bind(c); c.rpc = async (n, x) => { const r = await r0(n, x); if (n === 'agent_lead_get' && r.data) { r.data = Object.assign({}, r.data); delete r.data.source; delete r.data.signs; } return r; }; return c; }; }, 1); });
  await D.go('leads/L8', 1500); ok(!(await D.has('#ldAbout')) && /Trade Me/.test(await D.txt('#ldSeen')), 'an older database: the lead page as it was'); await D.ctx.close(); await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
