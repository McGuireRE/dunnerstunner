// 101 Contact chips, the screens (storyboard 17 December 2026): starting a run from Home and Leads; the capture screen on a street, at an
// event and for one person; what each "who" chip saves; a run that survives a reload and ends by itself after 12 hours; "They own it";
// a look-alike address; "Same person?" on Home; To tidy; the person's page; 390 px, 44 px taps, light and dark.
require('./contact-chips-kit.js')('contact-chips', async T => {
  const { expect, out, mk, wait, go, db, at, text, side, chip, chips, on, small, pic, tagsOf, part, seed, prop } = T;
  const TAPS = '#mtPage .ichip, #mtPage .chip-add, #mtPage .chip-edit, #mtPage .btn, #mtPage .mt-own, #mtPage input[type=text], #mtPage input[type=tel]';
  const run = o => Object.assign({ kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 0 }, o || {});

  // ── 1. from Home: a door knocking run, a neighbour, then the next door ──
  await part('1', async () => {
    const { ctx, p } = await mk(); await go(p, '', 1200); await pic(p, 'home');
    expect((await text(p, '[data-phtile="out"] span')).startsWith('Out and about'), '1: the tile names it'); await p.click('[data-phtile="out"]'); const card = await text(p, '#mtCard'); expect(/^Each person takes a few taps\. It keeps the street or event between people\. ?Door knocking ?An event ?Just one person$/.test(card), '1: the card on Home: ' + card);
    expect(!/Open home/.test(card), '1: no Open home start button'); expect((await p.$$('#mtCard a')).length === 3 && !(await small(p, '#mtCard a')).length && !(await side(p)), '1: the starts are 44 px, no sideways scroll');
    await p.click('#mtCard a[data-plink="leads/met/door"]'); await wait(p); expect(await at(p) === 'leads/met/door' && await text(p, 'h1') === 'Door knocking', '1: it asks for the street');
    await p.click('#mtGo'); await wait(p, 200); expect(/Type the street first/.test(await text(p, '#bn-mtGo')), '1: the street is needed');
    await p.fill('#mtName', '14 Sample Street'); await p.click('#mtGo'); await wait(p, 200); expect(/Just the street here/.test(await text(p, '#bn-mtGo')), '1: only the street, not a house');
    await p.fill('#mtName', 'Sample Street, Kenmure'); await p.click('#mtGo'); await wait(p, 900); await pic(p, 'door');
    expect(await at(p) === 'leads/met' && /^Run: Sample Street, Kenmure · 0 saved/.test(await text(p, '#mtRun')), '1: the run line: ' + await text(p, '#mtRun'));
    expect(JSON.stringify(await chips(p, 'met_how')) === JSON.stringify(['Door knock', 'Open home', 'Event', 'Phone call', 'Portal enquiry', 'Someone told me', 'Spotted online']) && (await on(p, 'met_how')).join() === 'Door knock', '1: how you met is already tapped');
    expect((await chips(p, 'met_who')).join() === 'Might sell,Buyer,Neighbour,Just met' && (await chips(p, 'met_sit')).length === 8 && !(await on(p, 'met_who')).length, '1: the who and where things stand chips');
    expect((await p.$$('#mtPage [data-chipedit]')).length === 3 && (await p.$$('#mtPage [data-chipadd]')).length === 3 && await text(p, '#mtStreet') === 'Sample Street, Kenmure' && !(await p.isChecked('#mtOwn')), '1: + Add and Edit under each row, the street kept, They own it off');
    out.small = await small(p, TAPS); expect(!out.small.length && !(await side(p)), '1: every tap is 44 px and nothing scrolls sideways: ' + out.small);
    await p.click('#mtNext'); await wait(p, 200); expect(/Tap who they are/.test(await text(p, '#bn-mtNext')), '1: who is needed');
    await chip(p, 'met_who', 'Neighbour'); await p.click('#mtNext'); await wait(p, 200); expect(/Add a house number, a name/.test(await text(p, '#bn-mtNext')), '1: and something about them');
    expect(/Saves a person, not a lead/.test(await text(p, '#mtWhere')), '1: it says where the person goes');
    await chip(p, 'met_sit', 'Not selling now'); await chip(p, 'met_sit', 'Happy to get updates'); await p.fill('#mtNo', '14'); await p.fill('#mtFirst', 'Pat'); await p.fill('#mtPhone', '021 000 0000'); await p.fill('#mtNote', 'Lovely garden');
    await p.click('#mtNext'); await wait(p, 900);
    out.saved = await text(p, '#bn-mtNext'); expect(out.saved === 'Saved: 14 Sample Street, Pat.' && await text(p, '#mtSaid') === out.saved && /1 saved/.test(await text(p, '#mtRun')), '1: said at the button and at the top, and counted: ' + out.saved);
    expect((await p.inputValue('#mtNo')) === '' && (await p.inputValue('#mtFirst')) === '' && !(await on(p, 'met_who')).length && !(await on(p, 'met_sit')).length && (await on(p, 'met_how')).join() === 'Door knock', '1: ready for the next door');
    let d = await db(p); const c = d.crm_contacts[0], m = d.crm_communications[0], pr = d.properties.find(x => x.address === '14 Sample Street, Kenmure');
    expect(d.crm_contacts.length === 1 && !(d.leads || []).length && (c.relationship || 'contact') === 'contact' && c.how_met === 'door_knocking' && c.how_met_note === 'Sample Street, Kenmure' && c.marketing_consent === 'opted_in' && c.consent_source === 'Said yes in person', '1: a neighbour is a person, never a lead, with how you met and their yes');
    expect(m.channel === 'door_knock' && m.met.street === 'Sample Street, Kenmure' && m.met.run_kind === 'door' && /Lovely garden/.test(m.summary) && tagsOf(d, c.id).join() === 'Happy to get updates,Neighbour,Not selling now', '1: one touch with the chips, and the tags: ' + tagsOf(d, c.id));
    expect(pr && pr.profile_only && d.crm_property_links.find(x => x.contact_id === c.id && x.property_id === pr.id).role === 'occupier', '1: they live there, not own it, and it is not a property file');
    // a reload: the run is still on
    await p.reload(); await wait(p, 1000); expect(/Sample Street, Kenmure · 1 saved/.test(await text(p, '#mtRun')), '1: the run survives a reload');
    // the next door: they own it (a potential seller, not a lead), a number with a letter
    await p.click('#mtAbc'); expect((await p.getAttribute('#mtNo', 'inputmode')) === 'text', '1: letters for 14A'); await p.fill('#mtNo', '16A'); await chip(p, 'met_who', 'Just met'); await p.check('#mtOwn'); await wait(p, 100);
    expect(/Potential seller, not a lead/.test(await text(p, '#mtWhere')), '1: it says so when they own it'); await p.click('#mtNext'); await wait(p, 900);
    d = await db(p); const c2 = d.crm_contacts[1], own = d.crm_property_links.find(x => x.contact_id === c2.id); expect(!(d.leads || []).length && own.role === 'owner' && own.source === 'relab_tim' && tagsOf(d, c2.id).includes('Potential seller') && c2.display_name === '', '1: owner link and Potential seller, no lead, no name needed');
    // the same street again under another name; then Save, done
    await p.click('#mtStGo'); await p.fill('#mtStNew', 'Example Lane, Kenmure'); await p.click('#mtStUse'); await wait(p, 200); expect(await text(p, '#mtStreet') === 'Example Lane, Kenmure' && /Example Lane, Kenmure · 2 saved/.test(await text(p, '#mtRun')), '1: Change street, the same run');
    await chip(p, 'met_who', 'Might sell'); await wait(p, 100); expect(!(await p.isVisible('#mtOwnW')) && /Saves a lead/.test(await text(p, '#mtWhere')), '1: Might sell saves a lead, and needs no They own it'); await p.fill('#mtNo', '2'); await p.click('#mtDone'); await wait(p, 1200);
    d = await db(p); expect(d.leads.length === 1 && d.leads[0].place === '2 Example Lane, Kenmure' && d.leads[0].contact_id === d.crm_contacts[2].id && /Example Lane/.test(d.leads[0].came_from), '1: the lead, with a person even with no name');
    expect(await at(p) === '' && !(await p.$('#mtRun')) && !(await p.$('.ph-tile.on')) && !(await p.evaluate(() => Object.keys(localStorage).some(k => /^metRun:/.test(k)))), '1: Save, done ends the run and opens Home');
    // To tidy on Home: the two with gaps, not Pat
    out.tidy = await text(p, '#tdSum'); expect(out.tidy === '2 people from today have no name or no "where things stand".' && !/Pat/.test(await text(p, '#pTidy')) && /No name · 2 Example Lane/.test(await text(p, '#pTidy')) && /Door knock, today · Might sell · on Leads/.test(await text(p, '#pTidy')), '1: To tidy: ' + await text(p, '#pTidy')); await pic(p, 'tidy');
    const li = `#pTidy li:has-text("16A Sample Street")`; await p.click(li + ' [data-tdname]'); await pic(p, 'tidy-open'); expect(!(await small(p, '#pTidy .btn, #pTidy .ichip')).length && !(await side(p)), '1: To tidy at 390 px, 44 px taps: ' + await small(p, '#pTidy .btn, #pTidy .ichip'));
    await p.click(li + ' [data-tdsave]'); await wait(p, 200); expect(/Add a name or tap a chip first/.test(await text(p, '#pTidy')), '1: nothing to save is said');
    await p.fill(li + ' input[id^="tdN_"]', 'Robin Sample'); await p.evaluate(() => [...document.querySelectorAll('#pTidy li')].find(l => /16A/.test(l.textContent)).querySelector('input[value="In a year or two"]').click()); await p.click(li + ' [data-tdsave]'); await wait(p, 900);
    d = await db(p); expect(d.crm_contacts[1].display_name === 'Robin Sample' && tagsOf(d, c2.id).includes('In a year or two') && /^1 person from today has/.test(await text(p, '#tdSum')), '1: a name and a chip, and they are off the list: ' + await text(p, '#tdSum'));
    await p.click('#pTidy [data-tddone]'); await wait(p, 700); expect(await text(p, '#pTidy') === '', '1: Done takes the last one off');
    // Pat's page
    await go(p, 'people/' + c.id, 1200); await pic(p, 'person'); const pg = await text(p, '#ppPage'); expect(/Happy to get updates was tapped at the door, today\. Nothing is sent until you choose\./.test(pg) && /Lives: 14 Sample Street, Kenmure \(from when you met, not listed as owning it\)/.test(pg) && /Door knocking, .*Sample Street, Kenmure/.test(pg) && !/LockedOn/.test(pg.replace('LockedOn isn\'t told.', '')), '1: the person page: ' + await text(p, '#ppMet'));
    await go(p, 'people/' + c2.id, 1200); expect(/Told you when you met/.test(await text(p, '#ppOwns')) && !/Relab/.test(await text(p, '#ppOwns')), '1: what they own says how you know: ' + await text(p, '#ppOwns'));
    await go(p, 'people', 1000); expect(/Pat/.test(await text(p, '#main')) && /Robin Sample/.test(await text(p, '#main')), '1: both are in People'); await ctx.close();
  });

  // ── 2. from Leads: an event; a buyer is a person, never a lead; a place with no number; its own chips ──
  await part('2', async () => {
    const { ctx, p } = await mk(); await go(p, 'leads', 1200); await pic(p, 'leads'); expect(!!(await p.$('#ldList .p-head a[data-plink="leads/met"]')) && !(await side(p)), '2: one small button beside + New');
    await p.click('#ldList a[data-plink="leads/met"]'); await wait(p); expect(await at(p) === 'leads/met' && /Out and about\?/.test(await text(p, '#mtPick')), '2: with no run, the three starts');
    await p.click('a[data-plink="leads/met/event"]'); await wait(p); await p.fill('#mtName', 'Sample School Fair'); await p.press('#mtName', 'Enter'); await wait(p, 900); await pic(p, 'event');
    expect(await text(p, 'h1') === 'At an event' && /Run: Sample School Fair/.test(await text(p, '#mtRun')) && (await on(p, 'met_how')).join() === 'Event' && /Where they live \(if they said\)/.test(await text(p, '#mtPage')) && !(await p.$('#mtNo')), '2: at an event');
    await chip(p, 'met_who', 'Buyer'); await chip(p, 'met_sit', 'Watching the market'); await p.fill('#mtAddr', 'Kaikorai, a do-up'); await p.fill('#mtFirst', 'Sam'); await p.click('#mtNext'); await wait(p, 900);
    let d = await db(p), c = d.crm_contacts[0], m = d.crm_communications[0]; expect(!(d.leads || []).length && d.properties.length === 2 && m.channel === 'event' && m.met.place === 'Kaikorai, a do-up' && c.how_met === 'event' && c.how_met_note === 'Sample School Fair', '2: a buyer is a person, the suburb is kept as a place, never a property');
    // + Add on a row: it joins the list and is tapped
    await p.click('[data-chipset="met_sit"] [data-chipadd]'); await p.fill('[data-chipset="met_sit"] .chip-addbox input', 'Moving to Sample Bay'); await p.press('[data-chipset="met_sit"] .chip-addbox input', 'Enter'); await wait(p, 700);
    expect((await on(p, 'met_sit')).join() === 'Moving to Sample Bay' && (await db(p)).tap_list_extras.some(x => x.list === 'met_sit' && x.item === 'Moving to Sample Bay') && /Added "Moving to Sample Bay"/.test(await text(p, '[data-chipset="met_sit"]')), '2: + Add adds and taps it');
    await p.click('[data-chipset="met_who"] [data-chipadd]'); await p.fill('[data-chipset="met_who"] .chip-addbox input', 'Tradesperson'); await p.click('[data-chipset="met_who"] [data-chipaddgo]'); await wait(p, 700); expect((await on(p, 'met_who')).join() === 'Tradesperson', '2: his own who chip');
    await p.fill('#mtFirst', 'Kit'); await p.click('#mtNext'); await wait(p, 900); d = await db(p); expect(!(d.leads || []).length && tagsOf(d, d.crm_contacts[1].id).join() === 'Moving to Sample Bay,Tradesperson', '2: his own who chip saves a person');
    // the run line on Home while it is on; End run
    await go(p, '', 1000); expect(/Run: Sample School Fair · 2 saved/.test(await text(p, '#mtCard')) && !/Each person takes/.test(await text(p, '#pHome')), '2: Home shows the run'); await pic(p, 'home-run'); await p.click('#mtCard [data-metend]'); await wait(p, 900); expect(!(await p.$('#mtRun')) && /Each person takes/.test(await p.textContent('#mtCard')), '2: End run from Home'); await ctx.close();
  });

  // ── 3. one person; a refusal keeps every word; a look-alike address; Same person? on Home and on the page ──
  await part('3', async () => {
    const { ctx, p } = await mk({ seed: seed({ crm_contacts: [{ id: 'C1', kind: 'person', display_name: 'Jo Sample', legal_name: 'Jo Sample', marketing_consent: 'opted_out', status: 'active', created_at: '2026-01-01T00:00:00Z' }], crm_contact_methods: [{ id: 'M1', contact_id: 'C1', kind: 'mobile', value: '021 000 0009', value_norm: '0210000009', is_primary: true, created_at: '2026-01-01T00:00:00Z' }] }) });
    await go(p, 'leads/met/one', 1000); expect(await text(p, 'h1') === 'Just one person' && !(await p.$('#mtRun')) && !(await p.$('#mtDone')) && await text(p, '#mtNext') === 'Save' && !(await on(p, 'met_how')).length, '3: one person: no run, one Save');
    await chip(p, 'met_how', 'Phone call'); await chip(p, 'met_who', 'Just met'); await chip(p, 'met_sit', 'Happy to get updates'); await p.fill('#mtFirst', 'Jo Sample'); await p.fill('#mtPhone', '12'); await p.click('#mtNext'); await wait(p, 200); expect(/Check the phone number/.test(await text(p, '#bn-mtNext')), '3: a short number is caught before it is sent'); await p.fill('#mtPhone', '021 000 0009');
    await p.fill('#mtAddr', '5 Weak Rd, Kenmure'); await wait(p, 300); expect(/5 Weak Road, Kenmure/.test(await text(p, '#mtMatches')), '3: a look-alike address is offered');
    await p.click('#mtNext'); await wait(p, 300); expect(/looks like one on record/.test(await text(p, '#bn-mtNext')) && (await db(p)).crm_contacts.length === 1, '3: and waits for his tap'); await p.click('[data-mt-prop="PW"]'); await wait(p, 200); expect(/Already on record as 5 Weak Road, Kenmure/.test(await text(p, '#mtOnRec')) && !(await text(p, '#mtMatches')), '3: chosen');
    await p.evaluate(() => localStorage.setItem('mockRpcError', JSON.stringify({ name: 'agent_met_save', message: 'Busy, try again' }))); await p.click('#mtNext'); await wait(p, 500); expect(/Busy, try again/.test(await text(p, '#bn-mtNext')) && (await p.inputValue('#mtFirst')) === 'Jo Sample', '3: a refusal keeps every word'); await p.evaluate(() => localStorage.removeItem('mockRpcError'));
    await p.click('#mtNext'); await wait(p, 1200); let d = await db(p); const n = d.crm_contacts[1]; expect(await at(p) === 'people/' + n.id && n.marketing_consent === 'unknown' && d.crm_contacts[0].marketing_consent === 'opted_out', '3: saved as someone new, on their page, an earlier no kept');
    expect(/Same person as Jo Sample, the record you already had\?/.test(await text(p, '#ppMet')), '3: the question on their page: ' + await text(p, '#ppMet')); await pic(p, 'same');
    await go(p, 'people/C1', 1000); expect(/Same person as Jo Sample, saved when you met \(Phone call, today, 5 Weak Road, Kenmure\)\?/.test(await text(p, '#ppMet')), '3: and on the record he had: ' + await text(p, '#ppMet'));
    await go(p, '', 1200); expect(/Same person as Jo Sample\?/.test(await text(p, '#pNeeds')), '3: and on Home'); await p.click('#pNeeds button:has-text("Same person")'); await wait(p, 1200);
    d = await db(p); expect(d.crm_contacts[1].archived_at && !d.crm_contacts[0].archived_at && tagsOf(d, 'C1').includes('Just met') && d.crm_communication_links[0].contact_id === 'C1' && d.crm_contacts[0].marketing_consent === 'opted_out' && d.crm_contacts[0].how_met === 'phone' && !/Same person as/.test(await text(p, '#pNeeds')), '3: joined: the touch, the chips and how you met on the record he had, the no kept');
    await go(p, 'people/' + n.id, 1000); expect(/was joined to this record/.test(await text(p, '#ppJoined')) && /people\/C1$/.test(await p.evaluate(() => location.pathname)), '3: the joined record\'s address opens the one he had, and says so'); await ctx.close();
  });

  // ── 4. the 12 hours; another run; leaving with something typed ──
  await part('4', async () => {
    let { ctx, p } = await mk({ run: run({ at: Date.now() - 13 * 36e5, n: 4 }) }); await go(p, 'leads/met', 900); expect(/Out and about\?/.test(await text(p, '#mtPick')) && !(await p.evaluate(() => Object.keys(localStorage).some(k => /^metRun:/.test(k)))), '4: a run ends by itself after 12 hours'); await ctx.close();
    ({ ctx, p } = await mk({ run: run({ at: Date.now() - 11 * 36e5, n: 4 }) })); await go(p, 'leads/met', 900); expect(/4 saved/.test(await text(p, '#mtRun')), '4: and is still on at 11'); await p.fill('#mtFirst', 'Half typed'); await p.click('#mtRun [data-metend]'); await wait(p, 900); expect(!p._asked.length && await at(p) === '' && await p.evaluate(() => Object.keys(localStorage).some(k => /page:leads\/met/.test(k) && /Half typed/.test(localStorage.getItem(k)))), '4: End run keeps what is half typed (113), so it has nothing to ask');
    await p.evaluate(a => localStorage.setItem('metRun:' + a, JSON.stringify({ kind: 'door', name: 'Sample Street', at: Date.now(), n: 2 })), T.AGENT); await go(p, 'leads/met/event', 900); expect(/ends your run at Sample Street/.test(await text(p, '#mtOther')), '4: another run says it ends this one'); await go(p, 'leads/met/door', 900); expect(await at(p) === 'leads/met' && !!(await p.$('#mtNo')), '4: the same kind carries on');
    await go(p, 'leads/met/one', 900); expect(!(await p.$('#mtRun')) && /2/.test(await p.evaluate(a => localStorage.getItem('metRun:' + a), T.AGENT)), '4: one person leaves the run as it is');
    // a look-alike address that is a different property
    await chip(p, 'met_how', 'Door knock'); await chip(p, 'met_who', 'Just met');
    await p.fill('#mtAddr', '5 Weak Rd, Kenmure'); await wait(p, 200); await p.click('#mtDiffer'); await wait(p, 200); await p.click('#mtNext'); await wait(p, 1200); const d = await db(p); expect(d.properties.filter(x => /^5 Weak/.test(x.address)).length === 2, '4: "It\'s a different property" makes its own record'); await ctx.close();
  });

  // ── 5. dark mode and a wide screen ──
  await part('5', async () => {
    let { ctx, p } = await mk({ dark: true, run: run({ n: 3 }) }); await go(p, 'leads/met', 1000); await chip(p, 'met_who', 'Neighbour'); await pic(p, 'door-dark');
    const bg = await p.evaluate(() => [getComputedStyle(document.body).backgroundColor, getComputedStyle(document.querySelector('[data-chipset="met_who"] .ichip span')).color]); expect(/rgb\((\d+)/.exec(bg[0])[1] < 60 && /rgb\((\d+)/.exec(bg[1])[1] > 180, '5: dark mode: ' + bg); await ctx.close();
    ({ ctx, p } = await mk({ width: 1280, run: run({ n: 3 }) })); await go(p, '', 1000); await pic(p, 'home-wide'); expect(!(await side(p)), '5: a wide screen'); await go(p, 'leads/met', 900); await pic(p, 'door-wide'); expect(!(await side(p)) && !/[\u2013\u2014]/.test(await text(p, '#mtPage')), '5: and no dashes of the wrong kind'); await ctx.close();
  });
});
