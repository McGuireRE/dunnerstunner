// 099 (review, 25 December 2026): New lead never drops what he chose or keeps an empty lead.
//   1. a database without 099 has nowhere to keep a source or signs, so the chips are not shown; with 099 they are, and stay so on that phone.
//   2. a photo that can't be read, with nothing else typed, saves nothing and the form stays; with something typed the lead saves and the page
//      says plainly that the photo was not kept. The same with no signal, and for a buyer.
//   3. "Same person" on a name on a file carries tags and interests to the person kept (the mock behaves as person_join_carry does).
//   4. a tag typed with a non-breaking space is the same tag.
// Against the mock database, invented people and places only (tiles-help.js).
const plus = require('./add-kit.js');
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  const junk = name => ({ name, mimeType: 'image/jpeg', buffer: Buffer.from('this is not a picture at all, only words with a picture\'s name') });
  const shown = p => p.evaluate(() => ['#ldSrcRow', '#ldSignRow'].map(s => { const e = document.querySelector(s); return !!e && !!e.offsetParent; }).join());

  // ── 1. before 099: agent_tags is not there ──
  const O = await H.open(b, { width: 390, scheme: 'light', errs }); await O.ctx.addInitScript(() => { window.__sent = []; const t = setInterval(() => { if (!window.supabase || window.supabase.__w) return; const c0 = window.supabase.createClient; window.supabase.__w = 1; clearInterval(t);
    window.supabase.createClient = (...a) => { const c = c0(...a), r0 = c.rpc.bind(c); c.rpc = async (n, x) => { if (/^agent_(tags|people_cards|lead_sources|person_tag|person_interest|person_card)$/.test(n)) return { data: null, error: { code: 'PGRST202', message: 'Could not find the function public.' + n + ' in the schema cache' } };
      if (n === 'agent_lead_create') window.__sent.push(x.p); const r = await r0(n, x); if (n === 'agent_leads' && Array.isArray(r.data)) r.data = r.data.map(l => { const y = Object.assign({}, l); ['source', 'signs', 'last_touch', 'tasks_open', 'tasks_overdue', 'task_ids', 'task_late_ids', 'tags', 'interests', 'person_card_doc_id', 'find'].forEach(k => delete y[k]); return y; });
      if (n === 'agent_lead_get' && r.data && r.data.lead) { r.data = JSON.parse(JSON.stringify(r.data)); delete r.data.lead.source; delete r.data.lead.signs; } return r; }; return c; }; }, 1); });
  await O.go('leads', 1200); await O.go('leads/new', 1500); ok((await shown(O.p)) === 'false,false', 'before 099: no source or sign chips are shown: ' + await shown(O.p)); ok(!(await O.side()), 'before 099: no sideways scroll');
  await O.p.click('[data-ldfrom="person"]'); ok((await shown(O.p)) === 'false,false', 'nor when starting from a person'); await O.p.click('[data-ldfrom="description"]'); ok((await shown(O.p)) === 'false,false', 'nor from a description');
  await O.p.fill('#ldPlace', 'Beside the invented wharf'); await O.p.fill('#ldNotes', 'Blue door'); await O.p.click('#ldSave'); await O.wait(1500); const sent = await O.p.evaluate(() => window.__sent); let l = (await O.db()).leads.slice(-1)[0];
  ok(sent.length === 1 && !('source' in sent[0]) && !('signs' in sent[0]) && l.place === 'Beside the invented wharf' && l.notes === 'Blue door', 'and a lead still saves, with nothing chosen that is then dropped: ' + JSON.stringify(sent)); await O.ctx.close();
  // with 099: asked once, then known on that phone, even with no signal
  const T = await H.open(b, { width: 390, scheme: 'light', errs }), p = T.p; await T.go('leads/new', 1200); ok((await shown(p)) === 'true,true', 'with 099 both rows are shown: ' + await shown(p)); ok((await p.evaluate(() => localStorage.getItem('mreLeadTells'))) !== null, 'and the phone remembers');
  const signal = async on => { await T.ctx.setOffline(!on); await p.evaluate(on => { window.__offline = !on; Object.defineProperty(navigator, 'onLine', { configurable: true, get: () => on }); window.dispatchEvent(new Event(on ? 'online' : 'offline')); }, on); await T.wait(200); };

  // ── 2. a photo that can't be read ──
  const count = async () => (await T.db()).leads.length, n0 = await count(), said = () => T.txt('#ldNew');
  await p.click('[data-ldsrc="spotted"]'); await p.click('[data-ldsign="skip"]'); await p.setInputFiles('#ldShot', junk('broken.jpg')); await p.click('#ldSave'); await T.wait(1200); out.alone = (await said()).match(/Not saved\..*line about it\./);
  ok(out.alone && (await count()) === n0 && await T.has('#ldNew'), 'alone it saves nothing, and says why: ' + JSON.stringify(out.alone)); out.alone = out.alone && out.alone[0];
  ok((await p.getAttribute('[data-ldsrc="spotted"]', 'aria-pressed')) === 'true' && (await p.getAttribute('[data-ldsign="skip"]', 'aria-pressed')) === 'true' && (await T.txt('#ldShotName')) === 'broken.jpg' && !(await p.isDisabled('#ldSave')) && !(await T.side()), 'the form is as he left it, ready to try again');
  // a line about it, and it saves without the photo
  await p.fill('#ldNotes', 'Skip by the letterbox'); await p.click('#ldSave'); await T.wait(1800); l = (await T.db()).leads.slice(-1)[0]; out.lost = await T.txt('#ldPhotoLost');
  ok((await count()) === n0 + 1 && l.notes === 'Skip by the letterbox' && !/Photo taken/.test(l.place || '') && l.source === 'spotted' && l.signs.join() === 'skip', 'with a line typed the lead is saved: ' + JSON.stringify([l.place, l.notes, l.source, l.signs]));
  ok(/^Lead saved\. The photo was not kept\. .+ You can add another here\.$/.test(out.lost) && !(await T.db()).property_documents.some(x => x.property_id === l.property_id), 'and the page says the photo was not kept: ' + out.lost); await T.wait(3500); ok(await p.isVisible('#ldPhotoLost') && !(await T.side()), 'the words stay put');
  await T.go('leads/' + l.id, 1200); ok(!(await T.has('#ldPhotoLost')), 'and are gone the next time he opens it');
  // a buyer: named, saved without it; not named, not saved
  await T.go('leads/new', 1200); await p.click('[data-ldfrom="person"]'); await p.check('input[name="ldKind"][value="buyer"]'); await p.setInputFiles('#ldShot', { name: 'face.jpg', mimeType: 'image/jpeg', buffer: Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(900, 7)]) });   /* starts as a JPEG, but can't be drawn */ await p.click('#ldSave'); await T.wait(900); ok((await count()) === n0 + 1 && /Not saved\./.test(await said()), 'a buyer with only a broken photo is not saved');
  await p.fill('#ldName', 'Bo Brokenphoto'); await p.click('#ldSave'); await T.wait(1800); l = (await T.db()).leads.slice(-1)[0]; ok((await count()) === n0 + 2 && l.kind === 'buyer' && l.contact_id && await T.has('#ldPhotoLost') && !(await T.db()).property_documents.some(x => x.contact_id === l.contact_id), 'with a name they are, and it says so: ' + (out.cut = await T.txt('#ldPhotoLost')));
  // a good one in its place after a broken one
  const good = Buffer.from(await p.evaluate(async () => { const c = document.createElement('canvas'); c.width = 320; c.height = 240; c.getContext('2d').fillRect(0, 0, 320, 240); const bl = await new Promise(r => c.toBlob(r, 'image/jpeg', .8)); return Array.from(new Uint8Array(await bl.arrayBuffer())); }));
  await T.go('leads/new', 1200); await p.setInputFiles('#ldShot', junk('broken.jpg')); await T.wait(200); await p.setInputFiles('#ldShot', { name: 'good.jpg', mimeType: 'image/jpeg', buffer: good }); await p.click('#ldSave'); await T.wait(2500); l = (await T.db()).leads.slice(-1)[0];
  ok((await count()) === n0 + 3 && /^Photo taken /.test(l.place) && !(await T.has('#ldPhotoLost')) && (await T.db()).property_documents.some(x => x.property_id === l.property_id), 'a good photo chosen after it is a lead by itself: ' + l.place);
  // no signal: the same two answers
  await T.go('leads/new', 1200); await signal(false); ok((await shown(p)) === 'true,true', 'no signal: the chips are still there on a phone that knows'); await p.setInputFiles('#ldShot', junk('broken.jpg')); await p.click('#ldSave'); await T.wait(900); ok(!(await T.has('[data-capbox] .cap-row, [data-capbox] li')) && /Not saved\./.test(await said()), 'no signal, alone: nothing is kept');
  await p.click('[data-ldfrom="description"]'); await p.fill('#ldPlace', 'Under the invented bridge'); await p.click('#ldSave'); await T.wait(1200); out.off = await said(); ok(/Kept on this phone\. It saves by itself when the signal returns\. The photo was not kept\. /.test(out.off) && !/with a photo/.test(await T.txt('[data-capbox]')), 'no signal, with words: kept, and the photo is said not to be: ' + out.off.slice(-260));
  await signal(true); await T.wait(2500); ok((await T.db()).leads.filter(x => x.place === 'Under the invented bridge').length === 1, 'and it sends when the signal is back');

  // ── 3. "Same person" on a name on a file ──
  await p.evaluate(([a, c]) => { const d = JSON.parse(localStorage.getItem('mockdb')), dup = Object.assign({}, d.crm_contacts.find(x => x.id === 'C3'), { id: 'CD', display_name: 'Cass Madeupp', card_doc_id: 'DX' }); d.crm_contacts.push(dup);
    d.property_people.push({ id: 'PPD', property_id: 'P2', contact_id: 'CD', position: 3, legal_name: 'Cass Madeupp', pref_name: '', role: 'owner', email: '', phone: '' }); d.person_links.push({ id: 'PLD', source: 'property_people', source_id: 'PPD', contact_id: 'CD', property_id: 'P2', role: 'owner', matched_by: 'name', doubt: 'name', doubt_contact_id: 'C3', created_at: a });
    d.crm_contact_tags.push({ contact_id: 'CD', tag_id: 'T1', created_at: a }, { contact_id: 'CD', tag_id: 'T2', created_at: a }); const link = (id, property_id, role, on) => ({ id, contact_id: 'CD', property_id, role, is_current: true, started_on: on, ended_on: null, source: 'tim', created_at: a });
    d.crm_property_links.push(link('J1', 'P1', 'open_home_attendee', c[0]), link('J2', 'R5', 'viewing', c[1]), link('J3', 'R3', 'enquirer', c[0])); d.property_documents.push(Object.assign({}, d.property_documents[0], { id: 'DX', contact_id: 'CD' })); localStorage.setItem('mockdb', JSON.stringify(d)); }, [H.ago(5), [H.day(-3), H.day(-40)]]);
  await T.go('people/C3', 1200); const r = await T.rpc('agent_person_link_resolve', { p_link: 'PLD', p_same: true }); ok(!r.err, 'joined: ' + r.err); let d = await T.db();
  const ints = d.crm_property_links.filter(x => x.contact_id === 'C3' && x.is_current && ['enquirer', 'open_home_attendee', 'viewing'].includes(x.role)).map(x => [x.property_id, x.role, x.started_on].join()).sort();
  ok(d.crm_contact_tags.filter(x => x.contact_id === 'C3').map(x => x.tag_id).sort().join() === 'T1,T2,T3', 'both people\'s tags, once each'); ok(JSON.stringify(ints) === JSON.stringify([`P1,open_home_attendee,${H.day(-3)}`, `R3,enquirer,${H.day(-3)}`, `R5,viewing,${H.day(-20)}`]), 'both people\'s interests, the later date each: ' + JSON.stringify(ints));
  ok(!d.crm_contacts.find(x => x.id === 'C3').card_doc_id && d.property_documents.find(x => x.id === 'DX').contact_id === 'CD' && !!d.crm_contacts.find(x => x.id === 'CD').archived_at, 'photos stay with the archived record here, so no picture comes across');
  await T.go('people/C3', 1400); ok((await T.all('#ppTags .pt-tag')).join() === 'Choir,Church,Gym' && (await T.all('#piList li .what')).length === 3, 'and their page shows them: ' + (await T.all('#ppTags .pt-tag')).join());

  // ── 4. a non-breaking space in a tag ──
  await plus(p, '#ptAdd'); await p.fill('#ptQ', 'Surf club'); await p.press('#ptQ', 'Enter'); await T.wait(900); const u = await T.rpc('agent_person_tag', { p_contact: 'C1', p_name: '\u2003surf\u00a0 CLUB\u202f', p_on: true }); d = await T.db();
  ok(!u.err && d.crm_tags.filter(x => /surf/i.test(x.name)).length === 1 && d.crm_contact_tags.some(x => x.contact_id === 'C1' && x.tag_id === d.crm_tags.find(y => y.name === 'Surf club').id), 'any kind of space is a space, so it is the one tag: ' + JSON.stringify(d.crm_tags.map(x => x.name)));
  await T.go('people/C1', 1200); await plus(p, '#ptAdd'); await p.fill('#ptQ', 'surf\u00a0club'); ok(/They have that tag/.test((await T.all('#ptList li')).join()), 'and the box knows it: ' + JSON.stringify(await T.all('#ptList li'))); await T.ctx.close(); await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
