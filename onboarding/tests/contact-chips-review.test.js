// 085 Contact chips, what the first review found (onboarding/CONTACT-CHIPS-PLAN.md, "Review 1"), on the screen: anyone with no name is
// findable; a first name with a number that isn't theirs is asked about; "Same person" joins all of it or says why not; nobody archived is
// asked about; a yes to emails never over a no; one Done clears a person. First names only, as he would type them at a door.
require('./contact-chips-kit.js')('contact-chips-review', async T => {
  const { expect, out, mk, wait, go, db, at, text, side, chip, pic, tagsOf, part, seed, prop } = T;
  const run = o => Object.assign({ kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 0 }, o || {});
  // one person at a door: the number, the first name, their phone, who they are, and where things stand
  const door = async (p, no, name, ph, who, sit, own) => { if (no) await p.fill('#mtNo', no); if (name) await p.fill('#mtFirst', name); if (ph) await p.fill('#mtPhone', ph); await chip(p, 'met_who', who || 'Just met'); for (const s of sit || []) await chip(p, 'met_sit', s); if (own) await p.check('#mtOwn');
    await p.click('#mtNext'); await wait(p, 900); return text(p, '#bn-mtNext'); };
  // a call to the database's own functions from the page (Tim on another device, at this moment)
  const rpc = (p, fn, args) => p.evaluate(async ([f, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(f, a); return r.error ? { refused: r.error.message } : r.data; }, [fn, args]);
  const C = (id, name, o) => Object.assign({ id, kind: 'person', display_name: name, legal_name: null, preferred_name: null, relationship: 'contact', marketing_consent: 'unknown', status: 'active', created_at: '2026-01-01T00:00:00Z' }, o || {});
  const M = (id, cid, v, o) => Object.assign({ id, contact_id: cid, kind: 'mobile', value: v, value_norm: v.replace(/ /g, ''), is_primary: true, opted_out_at: null, created_at: '2026-01-01T00:00:00Z' }, o || {});

  // ── item 1: no name, and still findable ──
  await part('1', async () => {
    const { ctx, p } = await mk({ run: run() }); await go(p, 'leads/met', 900);
    await door(p, '14', '', '021 000 0001', 'Neighbour'); await door(p, '16', '', '', 'Just met', [], true); await door(p, '', '', '021 000 0003', 'Just met'); await door(p, '20', 'Pat', '', 'Might sell');
    await go(p, 'leads/met/one', 900); await chip(p, 'met_how', 'Phone call'); await chip(p, 'met_who', 'Just met'); await p.fill('#mtNote', 'Red hat'); await p.click('#mtNext'); await wait(p, 1000);
    let d = await db(p); const by = a => { const pr = d.properties.find(x => x.address === a + ' Sample Street, Kenmure'); return pr && d.crm_property_links.find(x => x.property_id === pr.id); }; const a14 = by('14'), a16 = by('16'); expect(d.crm_contacts.length === 5 && a14 && a16, '1: five saved');
    await go(p, 'people', 1000); out.people = await p.$$eval('#pPeopleList li', L => L.map(x => x.textContent.replace(/\s+/g, ' ').trim())); await pic(p, 'review-people');
    expect(out.people.filter(x => /^Name not known/.test(x)).length === 4 && out.people.some(x => /14 Sample Street, Kenmure/.test(x) && /021 000 0001/.test(x)) && out.people.some(x => /16 Sample Street, Kenmure/.test(x)) && out.people.some(x => /021 000 0003/.test(x)), '1: People lists the four with no name, with their address or number: ' + JSON.stringify(out.people));
    expect(out.people.filter(x => /^Name not known ?Contact · Phone call, /.test(x)).length === 1, '1: with neither, how they met: ' + JSON.stringify(out.people)); expect(!(await side(p)), '1: no sideways scroll');
    const find = async q => { await p.fill('#pPeopleQ', q); await wait(p, 100); return p.$$eval('#pPeopleList li', L => L.filter(x => !x.hidden).map(x => x.dataset.contact)); };
    expect((await find('14 sample')).join() === a14.contact_id && (await find('000 0003')).length === 1 && (await find('0210000001')).join() === a14.contact_id && (await find('name not known')).length === 4, '1: found by address, by number or by the words');
    await p.fill('#pPeopleQ', '14 sample'); await p.click(`#pPeopleList li[data-contact="${a14.contact_id}"] a`); await wait(p, 900); expect(await at(p) === 'people/' + a14.contact_id, '1: and opens');
    // the lead's person picker
    await go(p, 'leads/' + d.leads[0].id, 1200); await p.evaluate(() => { document.querySelector('#ldGpAdd').open = true; }); await wait(p, 900); out.picker = await p.$$eval('#lgpWho option', L => L.map(x => x.textContent));
    expect(out.picker.some(x => /^Name not known, .*14 Sample Street/.test(x)) && out.picker.filter(x => /^Name not known/.test(x)).length === 4, '1: the lead picker offers them: ' + JSON.stringify(out.picker));
    // an address says whose it is
    await go(p, 'properties/' + a14.property_id, 1200); out.whose = await text(p, '#pfProfileOnly'); await pic(p, 'review-whose'); expect(/Lives here: Name not known, 021 000 0001/.test(out.whose) && !!(await p.$(`#pfProfileOnly a[data-plink="people/${a14.contact_id}"]`)) && !(await side(p)), '1: opening the address says who lives there: ' + out.whose);
    await go(p, 'properties/' + a16.property_id, 1200); expect(/Owned by: Name not known/.test(await text(p, '#pfProfileOnly')) && !!(await p.$(`#pfProfileOnly a[data-plink="people/${a16.contact_id}"]`)), '1: or who owns it: ' + await text(p, '#pfProfileOnly')); await ctx.close();
  });

  // ── item 2: a first name already at that address, with a number that isn't theirs ──
  await part('2', async () => {
    const { ctx, p } = await mk({ run: run() }); await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0001', 'Neighbour');
    const s = await door(p, '14', 'Pat', '021 000 0002', 'Just met'); let d = await db(p); expect(d.crm_contacts.length === 2 && d.crm_contact_methods.length === 2 && d.crm_contact_methods[0].contact_id !== d.crm_contact_methods[1].contact_id, '2: another number is another person, never put on the first Pat');
    expect(/^Saved: 14 Sample Street, Pat\. They may be someone you already had: Home asks you\.$/.test(s), '2: and he is told: ' + s);
    const s2 = await door(p, '14', 'Pat', '021 000 0001', 'Just met'); d = await db(p); expect(d.crm_contacts.length === 2 && /They went onto the record you already had: Pat\./.test(s2), '2: the right number is that Pat, said by name: ' + s2); out.onto = s2;
    const s3 = await door(p, '14', 'Pat', '021 000 0004', 'Might sell'); d = await db(p); expect(d.crm_contacts.length === 3 && d.leads.length === 1 && d.leads[0].contact_id === d.crm_contacts[2].id && /They may be someone you already had/.test(s3) && !/onto the record/.test(s3), '2: Might sell follows the same rule: ' + s3);
    await go(p, '', 1200); expect(/Same person as Pat\?/.test(await text(p, '#pNeeds')) && /this number is not one of theirs/.test(await text(p, '#pNeeds')), '2: Home asks, with why'); await ctx.close();
  });
  // the record he had goes by another name on paper: the words name the record
  await part('2b', async () => {
    const { ctx, p } = await mk({ run: run(), seed: seed({ properties: [prop('P9', '30 Sample Street, Kenmure', { profile_only: true })], crm_contacts: [C('C9', 'Pat', { legal_name: 'Patricia' })], crm_contact_methods: [M('M9', 'C9', '021 000 0009')], person_links: [{ id: 'L9', contact_id: 'C9', source: 'met', source_id: 'T9', property_id: 'P9', matched_by: 'new', created_at: '2026-01-01T00:00:00Z' }] }) });
    await go(p, 'leads/met', 900); const s = await door(p, '30', 'Pat', '', 'Just met'); expect((await db(p)).crm_contacts.length === 1 && /They went onto the record you already had: Patricia\./.test(s), '2b: the record he had, by its own name: ' + s); await ctx.close();
  });

  // ── item 3: "Same person" on a meeting: their leads go too, or nothing changes and it says why ──
  await part('3', async () => {
    const { ctx, p } = await mk({ run: run(), seed: seed({ crm_contacts: [C('C1', 'Jo')], crm_contact_methods: [M('M1', 'C1', '021 000 0011')] }) }); await go(p, 'leads/met', 900); await door(p, '14', 'Jo', '021 000 0011', 'Just met');
    let d = await db(p); const n = d.crm_contacts[1].id, link = d.person_links.find(x => x.doubt).id; expect(d.crm_contacts.length === 2, '3: asked about'); const l1 = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', contact_id: n, place: 'Kaikorai' } }), l2 = await rpc(p, 'agent_lead_create', { p: { kind: 'buyer', contact_id: n, place: 'Mosgiel' } });
    await rpc(p, 'agent_contact_save', { p_contact: n, p: { consent: { state: 'opted_out', how: 'Told you' } } }); await go(p, '', 1200); await p.click('#pNeeds button:has-text("Same person")'); await wait(p, 1200); d = await db(p); const c = id => d.crm_contacts.find(x => x.id === id);
    expect(c(n).archived_at && !c('C1').archived_at && d.leads.length === 2 && d.leads.every(x => x.contact_id === 'C1') && c('C1').marketing_consent === 'opted_out' && !d.person_links.some(x => x.contact_id === n), '3: one person: both leads and the no went across'); expect(!!l1.id && !!l2.id && !!link, '3: set up'); await ctx.close();
  });
  await part('3b', async () => {
    const { ctx, p } = await mk({ run: run(), seed: seed({ crm_contacts: [C('C1', 'Jo')], crm_contact_methods: [M('M1', 'C1', '021 000 0011')] }) }); await go(p, 'leads/met', 900); await door(p, '14', 'Jo', '021 000 0011', 'Just met');
    // the newer record is on a property file by now: it has to stay, so nothing is joined
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), n = d.crm_contacts[1].id; d.property_people = [{ id: 'PP1', property_id: 'P1', contact_id: n, legal_name: 'Jo', role: 'owner', position: 1 }]; d.person_links.push({ id: 'L1', contact_id: n, source: 'property_people', source_id: 'PP1', property_id: 'P1', role: 'owner', matched_by: 'record', created_at: '2026-12-01T00:00:00Z' }); localStorage.setItem('mockdb', JSON.stringify(d)); });
    const before = await db(p), n = before.crm_contacts[1].id; await go(p, '', 1200); await p.click('#pNeeds button:has-text("Same person")'); await wait(p, 900); out.refused = await text(p, '#pNeeds'); await pic(p, 'review-refused');
    expect(/The newer record is on a property file, so the two can't be joined\. Nothing has changed, and the question stays/.test(out.refused) && !/Joined/.test(await text(p, '#toast') + out.refused) && !!(await p.$('#pNeeds button:has-text("Same person")')) && !(await side(p)), '3b: Home says why, and never says joined: ' + out.refused);
    let d = await db(p); expect(!d.crm_contacts.some(x => x.archived_at) && JSON.stringify(d.crm_communication_links) === JSON.stringify(before.crm_communication_links) && d.person_links.some(x => x.doubt && x.contact_id === n), '3b: nothing changed');
    await go(p, 'people/' + n, 1200); await p.click('#ppMet [data-dsame]'); await wait(p, 700); expect(/is on a property file, so the two can't be joined/.test(await text(p, '#ppMet')) && !!(await p.$('#ppMet [data-dsame]')), '3b: and on their page: ' + await text(p, '#ppMet')); await ctx.close();
  });

  // ── item 4: someone archived is not asked about ──
  await part('4', async () => {
    const { ctx, p } = await mk({ run: run(), seed: seed({ crm_contacts: [C('C1', 'Jo', { lead_source: 'lead' }), C('C2', 'Bea', { lead_source: 'lead' })], crm_contact_methods: [M('M1', 'C1', '021 000 0011'), M('M2', 'C2', '021 000 0012')] }) });
    await go(p, 'leads/met', 900); await door(p, '14', 'Jo', '021 000 0011', 'Just met'); await door(p, '18', 'Bea', '021 000 0012', 'Might sell'); let d = await db(p); const n = d.crm_contacts[2].id, lead = d.leads[0].id;
    await go(p, '', 1200); expect(/Same person as Jo\?/.test(await text(p, '#pNeeds')) && /Same person as Bea\?/.test(await text(p, '#pNeeds')), '4: both asked: ' + await text(p, '#pNeeds'));
    // archived on his computer while this page is open: the join is refused, and says how to get there
    await rpc(p, 'agent_person_archive', { p_contact: 'C1' }); await rpc(p, 'agent_person_archive', { p_contact: 'C2' }); await p.click('#pNeeds li:has-text("Jo") button:has-text("Same person")'); await wait(p, 900);
    expect(/The record you already had is archived, so the two can't be joined\. Nothing has changed\. Bring them back from the foot of People first/.test(await text(p, '#pNeeds')) && !(await db(p)).crm_contacts.find(x => x.id === n).archived_at, '4: a join onto an archived record is refused: ' + await text(p, '#pNeeds'));
    await go(p, '', 1200); expect(!/Same person/.test(await text(p, '#pHome')), '4: neither is asked any more: ' + await text(p, '#pNeeds')); await go(p, 'people/' + n, 1000); expect(!/Same person/.test(await text(p, '#ppPage')), '4: nor on their page'); await go(p, 'leads/' + lead, 1200); expect(!/Same person/.test(await text(p, '#ldPage')), '4: nor on the lead');
    await go(p, 'people', 1000); await p.evaluate(() => { document.querySelector('#pArchived').open = true; }); await p.click('[data-restore="C1"]'); await wait(p, 900); await p.evaluate(() => { document.querySelector('#pArchived').open = true; }); await p.click('[data-restore="C2"]'); await wait(p, 900);
    await go(p, '', 1200); expect(/Same person as Jo\?/.test(await text(p, '#pNeeds')) && /Same person as Bea\?/.test(await text(p, '#pNeeds')), '4: brought back, asked again'); await p.click('#pNeeds li:has-text("Jo") button:has-text("Same person")'); await wait(p, 1200); d = await db(p); expect(d.crm_contacts.find(x => x.id === n).archived_at && !d.crm_contacts[0].archived_at, '4: and joins'); await ctx.close();
  });

  // ── item 5: "Happy to get updates" never over a no ──
  await part('5', async () => {
    const NO = 'They, or someone with their name or number, said no to emails before, so no yes was noted.', happy = ['Happy to get updates'];
    const { ctx, p } = await mk({ run: run(), seed: seed({ crm_contacts: [C('C1', 'Jo'), C('C2', 'Jo', { marketing_consent: 'opted_out', created_at: '2026-02-01T00:00:00Z' }), C('C3', 'Ana'), C('C4', 'Kit', { status: 'do_not_contact' }), C('C5', 'Lou', { marketing_consent: 'opted_out' })],
      crm_contact_methods: [M('M1', 'C1', '021 000 0011'), M('M3', 'C3', '021 000 0013', { opted_out_at: '2026-03-01T00:00:00Z' }), M('M5', 'C5', '021 000 0015')] }) });
    await go(p, 'leads/met', 900); const yes = async (no, name, ph) => { const s = await door(p, no, name, ph, 'Just met', happy), d = await db(p), c = d.crm_contacts[d.crm_contacts.length - 1]; return { s, state: c.marketing_consent, d }; };
    let r = await yes('11', 'Jo', '021 000 0011'); expect(r.state === 'unknown' && r.s.includes(NO), '5: the second possible match said no: ' + r.s); out.no = r.s; r = await yes('12', 'Ana', ''); expect(r.state === 'unknown' && r.s.includes(NO), '5: a number ticked opted out: ' + r.s);
    r = await yes('13', 'Kit', ''); expect(r.state === 'unknown' && r.s.includes(NO), '5: do not contact: ' + r.s); r = await yes('15', 'Max', '021 000 0015'); expect(r.state === 'unknown' && r.s.includes(NO), '5: another name, the same number: ' + r.s);
    r = await yes('17', 'Ned', '021 000 0017'); expect(r.state === 'opted_in' && !/said no/.test(r.s), '5: nobody said no: a yes, dated today'); const ned = r.d.crm_contacts[r.d.crm_contacts.length - 1].id, max = r.d.crm_contacts[r.d.crm_contacts.length - 2].id;
    await go(p, 'people/' + max, 1000); expect(/Happy to get updates was tapped at the door, today\. No yes to emails is on their record/.test(await text(p, '#ppHappy')), '5: their page doesn\'t read as a yes: ' + await text(p, '#ppHappy')); await go(p, 'people/' + ned, 1000); expect(/Nothing is sent until you choose/.test(await text(p, '#ppHappy')), '5: a real yes reads as before'); await ctx.close();
  });

  // ── item 6: Done clears the person ──
  await part('6', async () => {
    const { ctx, p } = await mk({ run: run() }); await go(p, 'leads/met', 900); await door(p, '14', 'Pat', '021 000 0001'); await door(p, '14', 'Pat', '021 000 0001'); await door(p, '14', 'Pat', '021 000 0001'); let d = await db(p); expect(d.crm_contacts.length === 1 && d.crm_communications.length === 3, '6: met three times');
    await go(p, '', 1200); expect(/^1 person from today/.test(await text(p, '#tdSum')), '6: once on To tidy'); await p.click('#pTidy [data-tddone]'); await wait(p, 900); expect(await text(p, '#pTidy') === '' && (await db(p)).crm_communications.every(x => x.met_tidied_at), '6: one Done takes them off: ' + await text(p, '#pTidy')); await go(p, '', 1200); expect(await text(p, '#pTidy') === '', '6: and they stay off'); await ctx.close();
  });
});
