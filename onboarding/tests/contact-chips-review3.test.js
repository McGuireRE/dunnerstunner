// 101 Contact chips, what the third review found, on the screen: a home sold since they were met stays sold after "Same person" and when a
// kept meeting saves late, and he is told; a no to emails comes across whether or not anyone was met (083), and is said on the lead; a
// kept capture that keeps finding the record busy stops, and is on Home with "Open it" and "Don't keep"; a link a property file holds has
// nothing to undo; "Potential seller" stays while they own another home. First names, invented places.
require('./contact-chips-kit.js')('contact-chips-review3', async T => {
  const { expect, out, mk, wait, go, db, at, text, side, chip, kept, noSignal, pic, tagsOf, small, part, seed, prop } = T;
  const T0 = '2026-01-01T00:00:00Z', run = { kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 0 };
  const C = (id, name, o) => Object.assign({ id, kind: 'person', display_name: name, legal_name: null, preferred_name: null, relationship: 'contact', lead_source: 'lead', marketing_consent: 'unknown', status: 'active', created_at: T0 }, o || {});
  const M = (id, cid, v, o) => Object.assign({ id, contact_id: cid, kind: 'mobile', value: v, value_norm: v.replace(/ /g, ''), is_primary: true, opted_out_at: null, created_at: T0 }, o || {});
  const O = (id, cid, pid, o) => Object.assign({ id, contact_id: cid, property_id: pid, role: 'owner', is_current: true, started_on: null, ended_on: null, notes: null, source: 'relab_tim', created_at: T0, updated_at: T0 }, o || {});
  const L = (id, cid, src, sid, pid, o) => Object.assign({ id, contact_id: cid, source: src, source_id: sid, property_id: pid, role: null, matched_by: 'new', doubt: null, doubt_contact_id: null, created_at: T0 }, o || {});
  const P9 = prop('P9', '14 Sample Street, Kenmure', { profile_only: true }), rpc = (p, fn, args) => p.evaluate(async ([f, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(f, a); return r.error ? { refused: r.error.message } : r.data; }, [fn, args]);
  const door = async (p, no, name, ph, who, own) => { await p.fill('#mtNo', no); if (name) await p.fill('#mtFirst', name); if (ph) await p.fill('#mtPhone', ph); await chip(p, 'met_who', who || 'Neighbour'); if (own) await p.check('#mtOwn'); await p.click('#mtNext'); await wait(p, 900); return text(p, '#bn-mtNext'); };
  const own = (d, cid, pid) => d.crm_property_links.find(x => x.contact_id === cid && x.property_id === (pid || 'P9') && x.role === 'owner');
  const join = async p => { await go(p, '', 1200); await p.click('#pNeeds button:has-text("Same person")'); await wait(p, 3400); return (await text(p, '#toast')) + ' ' + (await p.$$eval('.btn-note', L => L.map(x => x.textContent).join(' '))); };
  const says = (p, name, message) => p.evaluate(m => m ? localStorage.setItem('mockRpcError', JSON.stringify(m)) : localStorage.removeItem('mockRpcError'), message ? { name, message } : null);
  const pat = o => seed(Object.assign({ properties: [P9], crm_contacts: [C('C1', 'Pat')], crm_contact_methods: [M('M1', 'C1', '021 000 0001')], crm_property_links: [O('O1', 'C1', 'P9')], person_links: [L('L0', 'C1', 'lead', 'none', 'P9')] }, o || {}));

  // ── 1. sold since that meeting ──
  await part('1a', async () => {
    const { ctx, p } = await mk({ run, seed: pat() }); await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0002', 'Neighbour', true); await rpc(p, 'agent_contact_owns', { p_contact: 'C1', p: { address: P9.address, current: false, ended_on: '2026-01-05', notes: 'Sold' } });
    out.since = await join(p); await pic(p, 'review3-since'); const d = await db(p), o = own(d, 'C1');
    expect(d.crm_contacts[1].archived_at && !o.is_current && o.ended_on === '2026-01-05' && o.notes === 'Sold' && tagsOf(d, 'C1').join() === 'Neighbour', '1a: it stays sold, no Potential seller: ' + JSON.stringify([o, tagsOf(d, 'C1')]));
    expect(/Joined: one person now\. The record you already had says they no longer own 14 Sample Street, Kenmure, so that stays and "Potential seller" was left off\./.test(out.since) && !/property file/.test(out.since) && !(await side(p)), '1a: and he is told: ' + out.since); await ctx.close();
  });
  await part('1b', async () => {   // kept with no signal, marked sold at his desk, and then it saves
    const { ctx, p } = await mk({ run, seed: pat() }); await go(p, 'leads/met', 900); await noSignal(ctx, p, true); await door(p, '14', 'Pat', '021 000 0001', 'Neighbour', true); expect((await kept(p)).length === 1, '1b: kept');
    await says(p, 'agent_met_save', 'Busy, try again'); await noSignal(ctx, p, false); await wait(p, 600); await rpc(p, 'agent_contact_owns', { p_contact: 'C1', p: { address: P9.address, current: false, ended_on: '2026-01-05' } }); await says(p); await go(p, 'leads/met', 2000); const d = await db(p), t = await text(p, '#mtPage .cap-said'); expect(d.crm_communications.length === 1 && !own(d, 'C1').is_current && !tagsOf(d, 'C1').includes('Potential seller'), '1b: saved late, it stays sold');
    expect(/Their record already says they no longer own 14 Sample Street, Kenmure, so this didn't mark them as its owner or a potential seller\./.test(t) && !(await side(p)), '1b: and it says so: ' + t);
    // told him again since: they own it again, and nothing to say
    const s = await door(p, '14', 'Pat', '021 000 0001', 'Neighbour', true); expect(own(await db(p), 'C1').is_current && !/no longer own/.test(s), '1b: met since, they own it: ' + s);
    // review 4: it has saved, so signing out doesn't say it is waiting
    expect((await kept(p)).some(c => c.state === 'said'), '1b: still there until Done'); const asked = []; p.on('dialog', d => asked.push(d.message())); await p.click('#acctBtn'); await p.click('#acctOut'); await wait(p, 900); expect(!asked.some(m => /not saved yet/.test(m)), '1b: signing out says nothing of a saved one: ' + asked.join('|')); await ctx.close();
  });

  // ── 2. only the record he already had was met; the newer one, from quick capture, said no ──
  for (const met of [true, false]) await part('2 ' + met, async () => {
    const { ctx, p } = await mk({ seed: seed({ crm_contacts: [C('C1', 'Hal', { marketing_consent: 'opted_in', consent_source: 'Told you', consent_at: T0 })], crm_contact_methods: [M('M1', 'C1', '021 000 0003')] }) }); await go(p, '', 800);
    if (met) expect((await rpc(p, 'agent_met_save', { p: { how: 'Event', who: 'Just met', name: 'Hal', place: 'Kenmure' } })).id, '2: met'); if (met) await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.crm_communication_links.forEach(x => { x.contact_id = 'C1'; }); d.person_links.forEach(x => { x.contact_id = 'C1'; x.doubt = null; x.doubt_contact_id = null; }); d.crm_contacts = d.crm_contacts.slice(0, 1); localStorage.setItem('mockdb', JSON.stringify(d)); });
    await go(p, '', 800); const l = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', place: 'Kenmure', name: 'Hal', phone: '021 000 0003' } }); await rpc(p, 'agent_contact_save', { p_contact: l.person.contact_id, p: { consent: { state: 'opted_out', how: 'Told you no' } } });
    await go(p, 'leads/' + l.id, 1100); await p.click('[data-dsame]'); await wait(p, 3400); const s = (await text(p, '#toast')) + ' ' + (await text(p, '#main')), d = await db(p), c = d.crm_contacts.find(x => x.id === 'C1');
    expect(l.person.contact_id !== 'C1' && c.marketing_consent === 'opted_out' && d.crm_contacts.find(x => x.id === l.person.contact_id).archived_at, '2: the no comes across: ' + c.marketing_consent); expect(/The newer record had a no to emails or was marked do not contact, so Emails from you says No now\./.test(s) && !(await side(p)), '2: and he is told: ' + s.slice(0, 300));   // 083: for everyone, met or not
    await ctx.close();
  });

  // ── 3. the record is busy every time: after ten tries it needs him, on the page and on Home; nothing is lost, and it saves once ──
  const again = async (p, n) => { for (let i = 0; i < n; i++) { await p.evaluate(() => window.dispatchEvent(new Event('online'))); await wait(p, 350); } };
  await part('3a', async () => {
    const { ctx, p } = await mk({ run }); await go(p, 'leads/met', 900); await noSignal(ctx, p, true); await door(p, '20', 'Sam', '021 000 0004', 'Neighbour'); await says(p, 'agent_met_save', 'canceling statement due to statement timeout'); await noSignal(ctx, p, false); await wait(p, 500); await again(p, 3);
    let k = (await kept(p))[0]; expect(k.state === 'waiting' && k.busy && k.tries >= 4 && k.tries < 10, '3a: still tries by itself: ' + JSON.stringify([k.state, k.tries])); await go(p, 'leads/met', 1000); expect((await kept(p))[0].tries > k.tries, '3a: the count is kept when the page closes');
    await again(p, 8); k = (await kept(p))[0]; expect(k.state === 'refused' && k.tries === 10, '3a: then it stops and needs him: ' + JSON.stringify([k.state, k.tries, k.reason])); await again(p, 2); expect((await kept(p))[0].tries === 10, '3a: and is not sent again by itself');
    await go(p, '', 1300); out.needs = await text(p, '#pNeeds'); expect(/Kept capture didn't save/.test(out.needs) && /20 Sample Street/.test(out.needs), '3a: on Home: ' + out.needs); await go(p, 'leads', 1200); const box = await text(p, '[data-capbox]'); await pic(p, 'review3-needs');
    expect(/The record was busy every time \(10 tries\), so it stopped trying\. It is still kept here\. Open it and save it again\./.test(box) && /Open it/.test(box) && /Don't keep/.test(box) && !/timeout/i.test(box) && !(await side(p)) && !(await small(p, '.cap-card .btn.primary')).length, '3a: with both buttons, in plain words: ' + box);
    await says(p); await p.click('[data-cap-open]'); await wait(p, 900); expect((await at(p)) === 'leads/met/one' && (await p.inputValue('#mtFirst')) === 'Sam' && (await p.inputValue('#mtPhone')) === '021 000 0004' && (await p.inputValue('#mtAddr')) === '20 Sample Street, Kenmure', '3a: every word is there'); await p.click('#mtNext'); await wait(p, 1300);
    const d = await db(p); expect(d.crm_contacts.length === 1 && d.crm_communications.length === 1 && d.crm_communications[0].client_key === k.key && !(await kept(p)).length, '3a: saved once, and off the phone'); await ctx.close();
  });
  await part('3b', async () => {   // it had saved after all (the answer never came back): still one
    const { ctx, p } = await mk({ run }); await go(p, 'leads/met', 900); await says(p, 'agent_met_save', 'deadlock detected'); await door(p, '22', 'Sue', '021 000 0005', 'Just met'); await wait(p, 2600); await again(p, 11); const k = (await kept(p))[0]; expect(k.state === 'refused', '3b: needs him: ' + k.state); await says(p);
    await rpc(p, 'agent_met_save', { p: k.p }); await go(p, 'leads/met', 900); await p.click('[data-cap-open]'); await wait(p, 900); await p.click('#mtNext'); await wait(p, 1300); const d = await db(p); expect(d.crm_contacts.length === 1 && d.crm_communications.length === 1 && !(await kept(p)).length, '3b: one person, one meeting'); await ctx.close();
  });
  await part('3c', async () => {   // a quarter of an hour, with fewer tries; and quick capture's own
    const { ctx, p } = await mk({}); await go(p, 'leads', 900); const put = o => p.evaluate(c => new Promise(res => { const r = indexedDB.open('mre-capture', 1); r.onsuccess = () => { const tx = r.result.transaction('captures', 'readwrite'); tx.objectStore('captures').put(c); tx.oncomplete = () => { r.result.close(); res(); }; }; }), Object.assign({ key: 'quick-key-1', by: T.AGENT, at: new Date().toISOString(), fn: 'agent_lead_create', p: { kind: 'seller', place: 'Kenmure', name: 'Lou', client_key: 'quick-key-1' }, place: 'Kenmure', state: 'waiting', reason: '', match: '', shot: null, busy: true }, o));
    await says(p, 'agent_lead_create', 'canceling statement due to statement timeout'); await put({ tries: 1, busyAt: Date.now() - 20 * 6e4 }); await go(p, 'leads', 1200); let k = (await kept(p))[0]; expect(k.state === 'waiting' && k.tries === 2, '3c: two tries are never enough, however long the phone was shut: ' + JSON.stringify([k.state, k.tries]));
    await again(p, 1); k = (await kept(p))[0]; expect(k.state === 'refused' && k.tries === 3, '3c: a quarter of an hour: quick capture\'s own needs him too: ' + JSON.stringify([k.state, k.tries])); await says(p); await p.click('[data-cap-open]'); await wait(p, 900); expect((await at(p)) === 'leads/new', '3c: opens in quick capture'); await ctx.close();
  });
  await part('3d', async () => {   // it clears by itself before then: saved, nothing asked
    const { ctx, p } = await mk({ run }); await go(p, 'leads/met', 900); await noSignal(ctx, p, true); await door(p, '24', 'Max', '', 'Just met'); await says(p, 'agent_met_save', 'Busy, try again'); await noSignal(ctx, p, false); await wait(p, 400); await again(p, 4); await says(p); await again(p, 1); await wait(p, 600);
    expect((await db(p)).crm_contacts.length === 1 && !(await kept(p)).length, '3d: saved by itself'); await ctx.close();
  });

  // ── 4 and 5. a home a property file holds has nothing to undo; "Potential seller" stays while they own another home ──
  await part('4', async () => {
    const F = seed({ properties: [prop('PA', '1 File Road, Kenmure')], crm_contacts: [C('C1', 'Hal', { legal_name: 'Hal Sample' }), C('C2', 'Sue', { legal_name: 'Sue Other' })],
      property_people: [{ id: 'PP1', property_id: 'PA', contact_id: 'C1', legal_name: 'Hal Sample', role: 'former', position: 1, name_from: 'appraisal' }, { id: 'PP2', property_id: 'PA', contact_id: 'C2', legal_name: 'Sue Other', role: 'owner', position: 2, name_from: 'appraisal' }],
      person_links: [L('L1', 'C1', 'property_people', 'PP1', 'PA', { role: 'owner', matched_by: 'tim' }), L('L2', 'C2', 'property_people', 'PP2', 'PA', { role: 'owner', doubt: 'Same email as another person with a different name, so kept as a separate person. Check whether they are the same.', doubt_contact_id: 'C1' })],
      crm_property_links: [O('O1', 'C1', 'PA', { is_current: false, ended_on: '2026-01-05', source: 'property_people' }), O('O2', 'C2', 'PA', { source: 'property_people' })] });
    const { ctx, p } = await mk({ seed: F }); await go(p, '', 800); await rpc(p, 'agent_met_save', { p: { how: 'Door knock', who: 'Neighbour', name: 'Sue Other', property_id: 'PA', owns: true } }); const r = await rpc(p, 'agent_person_link_resolve', { p_link: 'L2', p_same: true }), d = await db(p);
    expect(!r.refused && own(d, 'C1', 'PA').is_current && !(d.crm_contact_changes || []).some(x => x.contact_id === 'C1' && x.what === 'owns_add'), '4: the file\'s owner, nothing to undo: ' + JSON.stringify(r)); await ctx.close();
  });
  await part('5', async () => {
    const { ctx, p } = await mk({ run, seed: pat({ properties: [Object.assign({}, P9, { profile_only: false }), prop('P8', '9 Other Street, Kenmure', { profile_only: true })], crm_property_links: [O('O1', 'C1', 'P9', { is_current: false, ended_on: '2026-02-01', source: 'property_people' }), O('O8', 'C1', 'P8')] }) });
    await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0002', 'Neighbour', true); const s = await join(p), d = await db(p);
    expect(!own(d, 'C1').is_current && tagsOf(d, 'C1').includes('Potential seller') && /A property file says they no longer own 14 Sample Street, Kenmure, so that stays\./.test(s) && !/left off/.test(s), '5: they own another home, so the chip stays: ' + s + ' ' + tagsOf(d, 'C1')); await ctx.close();
  });
  // review 4: someone he met at a file's address stays on People when that file is removed; a home they own is on their tile once
  await part('6', async () => {
    const { ctx, p } = await mk({ seed: seed({ properties: [prop('PF', '14 Sample Street, Kenmure', { profile_only: false })] }) }); await go(p, '', 800); const tile = async n => (await go(p, 'people', 1100), (await p.$$eval('#pPeopleList li', (l, n) => l.map(x => x.textContent).filter(t => t.includes(n)), n))[0] || '');
    await rpc(p, 'agent_met_save', { p: { how: 'Door knock', who: 'Neighbour', name: 'Ivy', phone: '021 000 0009', property_id: 'PF' } }); expect(/14 Sample Street/.test(await tile('Ivy')), '6: there with the address');
    const c = (await db(p)).crm_contacts.find(x => x.display_name === 'Ivy'); await rpc(p, 'agent_contact_owns', { p_contact: c.id, p: { address: '14 Sample Street, Kenmure' } }); const t = await tile('Ivy'); expect((t.match(/14 Sample Street/g) || []).length === 1, '6: the home once: ' + t);
    await rpc(p, 'agent_met_save', { p: { how: 'Door knock', who: 'Might sell', name: 'Rex', phone: '021 000 0010', property_id: 'PF' } }); await rpc(p, 'agent_property_shelve', { p_id: 'PF', p_action: 'remove' }); expect(await tile('Rex'), '6: a might sell met there too'); const u = await tile('Ivy'); expect(!!u && !/14 Sample Street/.test(u) && !(await side(p)), '6: still there when the file is removed: ' + u);
    const l = await rpc(p, 'agent_met_save', { p: { how: 'Someone told me', who: 'Might sell', name: 'Ned', place: 'Kenmure' } }), g = await rpc(p, 'agent_leads', {}); expect((Array.isArray(g) ? g : []).some(x => x.id === l.lead_id && !x.last_touch), '6: only told about: never in touch'); await ctx.close();
  });
  // the question asked on leaving (unsaved-core.js, 26 December 2026): never after a save or an edit of the chips, and a door half typed is always noticed (113: kept on the device, where it used to ask)
  await part('7', async () => {
    const { ctx, p } = await mk({ run }), leave = async () => { p._asked.length = 0; await p.evaluate(() => { [...document.querySelectorAll('a')].find(x => /^People$/.test(x.textContent.trim())).click(); }); await wait(p, 900); return p._asked.length + (await p.evaluate(() => { const L = Object.keys(localStorage).filter(k => /page:/.test(k) && Object.keys(JSON.parse(localStorage.getItem(k)).v).length); L.forEach(k => localStorage.removeItem(k)); return L.length; })); };   // 113: kept on the device counts as asking did
    await go(p, 'leads/met', 900); await door(p, '30', 'Una', '', 'Neighbour'); expect((await leave()) === 0, '7: saved: nothing asked'); expect((await at(p)) === 'people', '7: and gone there');
    await go(p, 'leads/met', 900); await p.fill('#mtFirst', 'Vic'); expect((await leave()) === 1, '7: a name typed and not saved: noticed');
    await go(p, 'leads/met', 900); await p.fill('#mtFirst', 'Vic'); await rpc(p, 'agent_met_tidy', {}); expect((await leave()) === 1, '7: a read in between saves nothing');
    await go(p, 'leads/met', 900); await p.click('text=Edit these chips'); await wait(p, 500); await p.click('text=Hide >> nth=0'); await wait(p, 600); await p.evaluate(() => [...document.querySelectorAll('button')].filter(x => x.textContent.trim() === 'Done' && x.offsetParent).pop().click()); await wait(p, 500); expect((await leave()) === 0, '7: a chip hidden is saved: nothing asked'); await ctx.close();
  });
});
