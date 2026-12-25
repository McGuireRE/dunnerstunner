// 101 Contact chips, what the second review found, on the screen: a home keeps its owner after "Same person" (unless a property file ended
// it, and then he is told); People names someone with no name by a home, never by a viewing; a property file's question about someone also
// met joins all of them or is refused and stays; a no to emails at an address never sits under a "Yes". First names, invented places.
require('./contact-chips-kit.js')('contact-chips-review2', async T => {
  const { expect, out, mk, wait, go, db, at, text, side, chip, pic, tagsOf, part, seed, prop } = T;
  const T0 = '2026-01-01T00:00:00Z', run = { kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 0 };
  const C = (id, name, o) => Object.assign({ id, kind: 'person', display_name: name, legal_name: null, preferred_name: null, relationship: 'contact', lead_source: 'lead', marketing_consent: 'unknown', status: 'active', created_at: T0 }, o || {});
  const M = (id, cid, v, o) => Object.assign({ id, contact_id: cid, kind: 'mobile', value: v, value_norm: v.replace(/ /g, ''), is_primary: true, opted_out_at: null, created_at: T0 }, o || {});
  const O = (id, cid, pid, o) => Object.assign({ id, contact_id: cid, property_id: pid, role: 'owner', is_current: false, started_on: null, ended_on: '2026-02-01', notes: null, source: 'relab_tim', created_at: T0 }, o || {});
  const L = (id, cid, src, sid, pid, o) => Object.assign({ id, contact_id: cid, source: src, source_id: sid, property_id: pid, role: null, matched_by: 'new', doubt: null, doubt_contact_id: null, created_at: T0 }, o || {});
  const P9 = prop('P9', '14 Sample Street, Kenmure', { profile_only: true }), rpc = (p, fn, args) => p.evaluate(async ([f, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(f, a); return r.error ? { refused: r.error.message } : r.data; }, [fn, args]);
  const door = async (p, no, name, ph, who, own) => { await p.fill('#mtNo', no); if (name) await p.fill('#mtFirst', name); if (ph) await p.fill('#mtPhone', ph); await chip(p, 'met_who', who || 'Neighbour'); if (own) await p.check('#mtOwn'); await p.click('#mtNext'); await wait(p, 900); return text(p, '#bn-mtNext'); };
  const own = (d, cid) => d.crm_property_links.find(x => x.contact_id === cid && x.property_id === 'P9' && x.role === 'owner'), TW = 200;
  // Home: "Same person", then every word the page says about it (the toast, or the note beside the button)
  const join = async p => { await go(p, '', 1200); await p.click('#pNeeds button:has-text("Same person")'); await wait(p, 3400); return (await text(p, '#toast')) + ' ' + (await p.$$eval('.btn-note', L => L.map(x => x.textContent).join(' '))); };

  // ── 1. both ways an old owner link had ended: he marked it no longer owned; a lead that went to someone else ──
  for (const [n, how, link] of [['1a', 'Tim marked it no longer owned', {}], ['1b', 'a lead moved to another main person', { source: 'lead' }]]) await part(n, async () => {
    const { ctx, p } = await mk({ run, seed: seed({ properties: [P9], crm_contacts: [C('C1', 'Pat')], crm_contact_methods: [M('M1', 'C1', '021 000 0001')], crm_property_links: [O('O1', 'C1', 'P9', link)] }) });
    await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0001', 'Neighbour', true); let d = await db(p); const nw = d.crm_contacts[1].id; expect(own(d, nw).is_current && !own(d, 'C1').is_current, n + ': the newer record owns it, the old one does not');
    const s = await join(p); d = await db(p); const o = own(d, 'C1'); expect(d.crm_contacts[1].archived_at && o.is_current && !o.ended_on && o.source === 'relab_tim' && d.crm_property_links.filter(x => x.property_id === 'P9' && x.role === 'owner' && x.is_current).length === 1, `${n}: ${how}: after the join they own it: ` + JSON.stringify(o));
    expect(/Joined: one person now\./.test(s) && !/property file/.test(s) && tagsOf(d, 'C1').includes('Potential seller'), n + ': joined, and a potential seller: ' + s); await go(p, 'people/C1', 1000); expect(/14 Sample Street/.test(await text(p, '#ppPage')), n + ': on their page'); await ctx.close();
  });
  // a property file ended it: it stays ended, "Potential seller" from this meeting alone goes, and he is told
  await part('1c', async () => {
    const { ctx, p } = await mk({ run, seed: seed({ properties: [Object.assign({}, P9, { profile_only: false })], crm_contacts: [C('C1', 'Pat')], crm_contact_methods: [M('M1', 'C1', '021 000 0001')], crm_property_links: [O('O1', 'C1', 'P9', { source: 'property_people' })] }) });
    await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0001', 'Neighbour', true); let d = await db(p); expect(tagsOf(d, d.crm_contacts[1].id).includes('Potential seller'), '1c: tagged at the meeting');
    out.said = await join(p); await pic(p, 'review2-said'); d = await db(p); expect(d.crm_contacts[1].archived_at && !own(d, 'C1').is_current && own(d, 'C1').ended_on === '2026-02-01' && tagsOf(d, 'C1').join() === 'Neighbour', '1c: the file stands, no Potential seller: ' + tagsOf(d, 'C1'));
    expect(/Joined: one person now\. A property file says they no longer own 14 Sample Street, Kenmure, so that stays and "Potential seller" was left off\./.test(out.said) && !(await side(p)), '1c: and he is told: ' + out.said);
    // met there again on that same record: the same answer at the button
    await go(p, 'leads/met', 900); const s = await door(p, '14', 'Pat', '021 000 0001', 'Neighbour', true); d = await db(p); expect(!own(d, 'C1').is_current && !tagsOf(d, 'C1').includes('Potential seller') && /A property file says they no longer own 14 Sample Street, Kenmure, so this didn't mark them as its owner or a potential seller\./.test(s), '1c: said at the door too: ' + s); await ctx.close();
  });

  // ── 2. People: a home they own or live in, never one they looked at ──
  await part('2', async () => {
    const { ctx, p } = await mk({ seed: seed({ properties: [P9, prop('PV', '99 Viewed Road, Kenmure')], crm_contacts: [C('C1', ''), C('C2', '', { how_met: 'event', met_on: '2026-01-01' })], crm_property_links: [O('O1', 'C1', 'P9', { role: 'occupier', is_current: true, ended_on: null, source: 'met' }), O('V1', 'C1', 'PV', { role: 'enquirer', is_current: true, ended_on: null, source: 'tim', created_at: '2026-03-01T00:00:00Z' }), O('V2', 'C2', 'PV', { role: 'viewing', is_current: true, ended_on: null, source: 'tim' })] }) });
    await go(p, 'people', 1000); const t = await p.$$eval('#pPeopleList li', L => L.map(x => x.textContent.replace(/\s+/g, ' ').trim())); expect(t.length === 2 && t.some(x => /14 Sample Street, Kenmure/.test(x)) && !t.some(x => /Viewed Road/.test(x)), '2: named by where they live, never by a viewing: ' + JSON.stringify(t)); await ctx.close();
  });

  // ── 3. a property file's question ("same email, different name") about someone also met ──
  await part('3', async () => {
    const F = (o, extra) => seed(Object.assign({ properties: [prop('PA', '1 File Road, Kenmure'), prop('PB', '2 File Road, Kenmure')], crm_contacts: [C('C1', 'Hal', { legal_name: 'Hal Sample' }), C('C2', 'Sue', { legal_name: 'Sue Other' })],
      property_people: [{ id: 'PP1', property_id: 'PA', contact_id: 'C1', legal_name: 'Hal Sample', role: 'owner', position: 1, name_from: 'appraisal' }, { id: 'PP2', property_id: 'PB', contact_id: 'C2', legal_name: 'Sue Other', role: 'owner', position: 1, name_from: 'appraisal' }],
      person_links: [L('L1', 'C1', 'property_people', 'PP1', 'PA', { role: 'owner', matched_by: 'tim' }), L('L2', 'C2', 'property_people', 'PP2', 'PB', { role: 'owner', matched_by: 'tim', doubt: 'Same email as another person with a different name, so kept as a separate person. Check whether they are the same.', doubt_contact_id: 'C1' })].concat(extra || []),
      crm_property_links: [O('O1', 'C1', 'PA', { is_current: true, ended_on: null, source: 'property_people' }), O('O2', 'C2', 'PB', { is_current: true, ended_on: null, source: 'property_people' })] }, o || {}));
    const meet = { p: { how: 'Door knock', who: 'Neighbour', sit: ['Call back'], name: 'Sue Other', property_id: 'PB' } };
    let { ctx, p } = await mk({ seed: F() }); await go(p, '', 800); let m = await rpc(p, 'agent_met_save', meet); expect(m.contact_id === 'C2', '3: met, on the file\'s record: ' + JSON.stringify(m)); let r = await rpc(p, 'agent_person_link_resolve', { p_link: 'L2', p_same: true }), d = await db(p);
    expect(!r.refused && d.crm_contacts.find(c => c.id === 'C2').archived_at && !d.person_links.some(x => x.contact_id === 'C2') && d.property_people.find(x => x.id === 'PP2').contact_id === 'C1' && tagsOf(d, 'C1').includes('Call back') && d.crm_communication_links.every(x => x.contact_id === 'C1'), '3: all of them is joined: ' + JSON.stringify(r)); await ctx.close();
    ({ ctx, p } = await mk({ seed: F({}, [L('L3', 'C2', 'lawyer_link', 'X1', 'PA')]) })); await go(p, '', 800); await rpc(p, 'agent_met_save', meet); r = await rpc(p, 'agent_person_link_resolve', { p_link: 'L2', p_same: true }); d = await db(p);
    expect(/The newer record is a lawyer on a file, so the two can't be joined\. Nothing has changed, and the question stays/.test(r.refused || '') && d.person_links.find(x => x.id === 'L2').doubt && d.person_links.find(x => x.id === 'L2').contact_id === 'C2' && !d.crm_contacts.some(c => c.archived_at), '3: or refused, and still asked: ' + JSON.stringify(r)); await ctx.close();
    ({ ctx, p } = await mk({ seed: F({}, [L('L3', 'C2', 'lawyer_link', 'X1', 'PA')]) })); await go(p, '', 800); r = await rpc(p, 'agent_person_link_resolve', { p_link: 'L2', p_same: true }); d = await db(p); expect(!r.refused && !('said' in r) && d.person_links.find(x => x.id === 'L2').contact_id === 'C1' && !d.crm_contacts.some(c => c.archived_at), '3: with no meeting, as today'); await ctx.close();
  });

  // ── 5. a no at an address: the headline says No ──
  await part('5', async () => {
    const { ctx, p } = await mk({ run, seed: seed({ crm_contacts: [C('C1', 'Pat', { marketing_consent: 'opted_in', consent_source: 'Told you', consent_at: T0 })], crm_contact_methods: [M('M1', 'C1', '021 000 0001')] }) });
    await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0001'); await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.crm_contact_methods.push({ id: 'ME', contact_id: d.crm_contacts[1].id, kind: 'email', value: 'pat@example.test', value_norm: 'pat@example.test', is_primary: true, opted_out_at: '2026-03-02T00:00:00Z', created_at: '2026-03-01T00:00:00Z' }); localStorage.setItem('mockdb', JSON.stringify(d)); });
    // answered on their own page this time, not on Home
    await go(p, 'people/C1', 1100); await p.click('#ppMet [data-dsame]'); await wait(p, 3400); const s = (await text(p, '#toast')) + ' ' + (await text(p, '#main')); await go(p, 'people/C1', 1100); await pic(p, 'review2-no'); out.headline = await text(p, '#ppConsent'); const h = await p.evaluate(() => { const e = document.querySelector('#ppConsent'); return ((e && e.closest('.pf-fact')) || e).textContent.replace(/\s+/g, ' ').trim(); });
    expect(/No, From the record joined on \d+ \w+ \d{4}: no to emails at pat@example\.test/.test(h) && !/\bYes\b/.test(h) && !(await side(p)), '5: Emails from you says No: ' + h); expect(/The newer record had a no to emails or was marked do not contact, so Emails from you says No now\./.test(s), '5: and he is told: ' + s); await ctx.close();
  });
});
