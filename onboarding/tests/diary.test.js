// The Diary's screens (109; onboarding/DIARY-PLAN.md), against the mock database, with made-up people and places only. Covers: the menu and
// the Diary by day, with an old touch marked "From before the diary"; a new entry (how is asked, who and where suggested and never ticked for
// him, a different house number never suggested, a double tap makes one entry, the words kept exactly and shown as typed, never as HTML);
// a draft that survives a reload, one for each place he starts from; a day with no time never showing one, and a day still to come refused;
// a correction under the first words, which stay; tags fixed, words not; the personal note only on the entry's own page, folded; a photo that
// needs a person or place and goes to its file; one-tap chips and the Diary on the person's, the lead's and the property's page, each entry once;
// a next step on Home's Needs you, done from there; a record deleted outright keeping its name on the entry; older entries; 390 px with no
// sideways scroll, light and dark, everything labelled and big enough for a thumb. Nothing is ever sent to anyone.
const K = require('./diary-kit.js'), { ID } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const WORDS = 'Rang Jo about 12 Example Street.\n\nShe <i>said</i> "maybe" in autumn.  ';
(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };

  // ── 1. the list, and a new entry from start to finish ──
  await part('1', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary');
    out.menu = await p.$$eval('#pNav a', l => l.map(a => a.textContent.trim())); expect(JSON.stringify(out.menu) === JSON.stringify(['Home', 'Properties', 'People', 'Prospecting', 'Appraisals']), '1: the menu: ' + out.menu);
    expect(await p.$eval('#pNav a[aria-current="page"]', a => a.textContent.trim()) === 'Home', '1: the Diary is part of Home, which is lit');
    expect(await p.$$eval('#pNav a', l => l.every(a => { const r = a.getBoundingClientRect(); return r.left >= 0 && r.right <= 390 && r.height >= 44 && a.scrollWidth <= a.clientWidth + 1; })), '1: all five fit at 390 px, big enough for a thumb');
    out.old = await text('#dyList li'); expect(/^Letter to Jo Sample Golden letter sent .*From before the diary$/.test(out.old), '1: a touch from before, marked: ' + out.old);
    await p.click('#dyPage .ph-head a'); await wait(); expect(await k.where() === 'diary/new', '1: Write a note has its own address');
    await p.fill('#dyWords', WORDS); await p.click('#dyNext'); expect(/Choose how it happened/.test(await text('#dyErr')) && !!(await p.$('#dyNew')), '1: how is asked, never guessed');
    await k.how('call'); expect(await text('#dyErr') === '', '1: and the line goes once he has chosen'); expect(/^Kept as .*, \d{1,2}:\d\d(am|pm)\.$/.test(await text('#dyWhenSay')), '1: "Just now" says the time it keeps: ' + await text('#dyWhenSay'));
    await k.shot('new'); await p.click('#dyNext'); await wait();
    out.sug = await text('#dySug'); expect(/12 Example Street, Testville/.test(out.sug) && /Jo Sample/.test(out.sug) && !/14 Example/.test(out.sug), '1: suggested from his words, never another number: ' + out.sug);
    expect(await p.$$eval('#dySug input', l => l.length === 2 && l.every(x => !x.checked)), '1: nothing is ticked for him'); await k.shot('who');
    await k.tick('Jo Sample'); await k.tick('12 Example'); await p.dblclick('#dySave'); await wait(1200);
    const d = await k.db(), m = d.crm_communications.filter(x => !x.pre_diary);
    expect(m.length === 1 && m[0].summary === WORDS && m[0].channel === 'call' && /^[0-9a-f-]{36}$/.test(m[0].client_key), '1: a double tap makes one entry, his words exactly: ' + JSON.stringify(m.map(x => x.summary)));
    const L = d.crm_communication_links.filter(x => x.communication_id === m[0].id); expect(L.length === 2 && L.some(x => x.contact_id === ID.JO) && L.some(x => x.property_id === ID.P12), '1: tagged with the person and the place');
    expect((await k.kept()).length === 0 && !(d.email_log || []).length, '1: nothing left on the phone, nothing sent to anyone');
    expect(await k.where() === 'diary/' + m[0].id && /Not sealed/.test(await text('#dyEntry .p-head')), '1: it opens the entry, open until he seals it');
    const said = await p.$eval('#dyEntry .dy-full', e => [e.textContent, getComputedStyle(e).whiteSpace, e.querySelectorAll('i').length]); expect(said[0] === WORDS && /pre-wrap/.test(said[1]) && said[2] === 0, '1: his words as typed, line breaks kept, HTML shown not run: ' + JSON.stringify(said));
    out.facts = await text('.dy-facts'); expect(/^Happened .*(am|pm) Recorded .*(am|pm)$/.test(out.facts), '1: both times show: ' + out.facts);
    expect(!(await p.$('#dyEntry textarea:not(#dyPersT)')) && (await p.$$eval('#dyEntry button', l => l.filter(x => /edit|delete|remove/i.test(x.textContent)).map(x => x.textContent))).join() === 'Delete this entry', '1: nothing to type in here, and one Delete, which asks first (diary-delete.test.js)'); await k.shot('entry'); expect(!(await k.side()), '1: no sideways scroll');

    // ── 2. a correction, the tags, and the personal note ──
    const eid = m[0].id; expect(!/Add a correction/.test(await text('#dyEntry')), '2: while it is open he edits it, so no correction is offered'); await p.click('#dySeal'); await p.click('#dySealGo'); await wait(800); await p.click('text=Add a correction'); await wait(); expect(await k.where() === 'diary/new?corrects=' + eid && /Rang Jo/.test(await text('#dyWas')), '2: his first words show above the correction');
    await p.fill('#dyWords', 'It was spring, not autumn.'); await p.click('#dySave'); await wait(1200);
    let e = (await k.rpc('agent_diary_get', { p_id: eid })).data; expect(e.words === WORDS && e.corrections.length === 1 && e.corrections[0].words === 'It was spring, not autumn.', '2: the first words stay, the correction is under them');
    expect(/Correction added .*It was spring, not autumn\./.test(await text('#dyEntry .dy-corr')), '2: and shows, dated');
    await p.click('text=Fix the tags'); await wait(); await p.fill('#dyFind', 'ari'); await wait(300); await p.click('[data-dyfind]'); await k.tick('12 Example'); await k.shot('tags'); await p.click('#dyTagSave'); await wait(1000);
    e = (await k.rpc('agent_diary_get', { p_id: eid })).data; expect(JSON.stringify(e.tags.map(t => t.label)) === JSON.stringify(['Ari <b>Example</b>', 'Jo Sample']) && e.words === WORDS && e.tag_changes.length === 1, '2: tags fixed, words not, what they were is kept: ' + JSON.stringify(e.tags)); expect(/Tags fixed\. Until .*12 Example Street/.test(await text('#dyTagLog')), '2: and the entry says what they were: ' + await text('#dyTagLog'));
    // the same send twice is one entry; the same key with anything else in it is said to differ; a phone whose clock is out is said plainly
    const once = await p.evaluate(() => crypto.randomUUID()), send = x => k.rpc('agent_diary_add', { p: Object.assign({ client_key: once, channel: 'call', direction: 'out', words: 'Clock', at: new Date(Date.now() - 3 * 36e5).toISOString(), at_clock: true, sent_at: new Date(Date.now() - 3 * 36e5).toISOString(), tags: [] }, x) });
    const c1 = (await send({})).data, c2 = (await send({})).data, c3 = (await send({ channel: 'meeting' })).data; expect(!c1.existing && c2.existing && !c2.differs && c3.id === c1.id && c3.differs && c3.channel === 'call', '2: sent twice, and sent differently');
    expect(Math.abs(Date.parse(c1.happened_at) - Date.now()) < 12e4, '2: a slow clock is put right'); await go('diary/' + c1.id); expect(/clock/.test(await text('#dyClock')) && /3 hours/.test(await text('#dyClock')), '2: and says so: ' + await text('#dyClock')); expect((await k.rpc('agent_diary_add', { p: { client_key: await p.evaluate(() => crypto.randomUUID()), channel: 'call', words: 'x', at: new Date(Date.now() + 6e5).toISOString() } })).err === 'That date is in the future', '2: a typed time ahead is refused'); await go('diary/' + eid);
    expect(/Ari <b>Example<\/b>/.test(await text('.dy-h')) && await p.$eval('.dy-h', x => x.querySelectorAll('b').length) === 0 && /Tags fixed/.test(await text('#dyTagLog')), '2: a name with HTML in it is shown as it is');
    expect(!(await p.$eval('#dyPers', x => x.open)), '2: personal is folded'); await p.click('#dyPers summary'); await p.fill('#dyPersT', 'Her dad is unwell.'); await p.click('#dyPersGo'); await wait(1000); expect(/Her dad is unwell\./.test(await text('#dyPers')), '2: kept on the entry\'s page');
    await go('diary'); expect(!/dad/.test(await text('#dyPage')), '2: never in the list'); await p.fill('#srQ', 'dad unwell'); await wait(900); expect(/Nothing found/.test(await text('[data-srres]')), '2: nor found by the search');
    await p.fill('#srQ', 'example maybe'); await wait(900); expect(new Set(await p.$$eval('[data-srres] a.ln[data-plink^="diary/"]', l => l.map(a => a.dataset.plink))).size === 1, '2: the search finds words and names'); await p.fill('#srQ', ''); await wait(900);
    await p.click('[data-dyf="calls"]'); await wait(); expect(await p.$$eval('#dyList li strong', l => l.length > 0 && l.every(x => x.textContent === 'Call')) && await p.getAttribute('[data-dyf="calls"]', 'aria-pressed') === 'true', '2: Calls only'); await p.click('[data-dyf=""]'); await wait();
    expect(/^Today/.test(await text('#dyList')), '2: by day, today first'); await k.shot('list');

    // ── a record deleted outright: the entry keeps its name ──
    await p.evaluate(id => window.__diaryGone('person', id), ID.ARI); await go('diary/' + eid); expect(/Ari <b>Example<\/b> \(file removed\)/.test(await text('.dy-h')) && !(await p.$('.dy-h a[data-plink="people/' + ID.ARI + '"]')), '2: a record deleted outright keeps its name, with no link: ' + await text('.dy-h'));
    await k.ctx.close();
  });

  // ── 3. drafts, and when it happened ──
  await part('3', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new');
    await p.fill('#dyWords', WORDS); await k.how('meeting'); await go('diary/new'); expect(await p.inputValue('#dyWords') === WORDS && await p.isChecked('input[value="meeting"]'), '3: what he typed survives a reload');
    await go('diary/new?person=' + ID.JO); expect(await k.where() === 'diary/new?person=' + ID.JO && await p.inputValue('#dyWords') === '', '3: from a person\'s page it is its own note'); await p.fill('#dyWords', 'Second'); await k.how('note'); await p.click('#dyNext'); await wait();
    expect(/Already ticked Jo Sample/.test(await text('#dyOn')) && await p.isChecked('#dyOn input'), '3: with them ticked already: ' + await text('#dyOn')); await p.click('#dyBack'); await wait(300); expect(await p.inputValue('#dyWords') === 'Second', '3: Back keeps it');
    await go('diary'); out.drafts = await text('#dyDrafts'); expect(/^Not finished/.test(out.drafts) && /Second/.test(out.drafts) && /Rang Jo/.test(out.drafts) && (await p.$$('[data-dycarry]')).length === 2, '3: both are under "Not finished": ' + out.drafts);
    k.answer = false; k.asked.length = 0; await p.click('#acctBtn'); await p.click('#acctOut'); await wait(300); expect(k.asked.length === 1 && /2 diary notes not finished on this phone\. They stay here/.test(k.asked[0]) && !!(await p.$('#dyDrafts')), '3: signing out says they stay here, and No keeps him signed in: ' + JSON.stringify(k.asked)); k.asked.length = 0;
    k.answer = false; await p.click('[data-dybin="0"]'); await wait(300); expect((await p.$$('[data-dycarry]')).length === 2 && k.asked.length === 1, '3: "Don\'t keep" asks first'); k.answer = true;
    await p.click('li:has-text("Second") [data-dycarry]'); await wait(); expect(await p.inputValue('#dyWords') === 'Second', '3: "Carry on" opens it');
    // when it happened
    await go('diary/new'); const today = (await k.rpc('agent_diary_list', { p: {} })) && await p.evaluate(() => DY.day(Date.now())), tomorrow = await p.evaluate(() => DY.add(DY.day(Date.now()), 1)), back = await p.evaluate(() => DY.add(DY.day(Date.now()), -3));
    await k.when('day'); await p.click('#dyNext'); expect(/Choose the day/.test(await text('#dyErr')), '3: another day: which one'); await p.fill('#dyDay', tomorrow); await p.click('#dyNext'); expect(/still to come/.test(await text('#dyErr')), '3: a day still to come is refused');
    await p.fill('#dyDay', back); await wait(200); expect(/no time noted\.$/.test(await text('#dyWhenSay')), '3: no time, and it says so'); await k.shot('day'); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200);
    const m = (await k.db()).crm_communications.find(x => x.summary === WORDS); expect(m && m.day_only === true && await p.evaluate(t => DY.day(t), m.occurred_at) === back, '3: kept as that day, with no time');
    out.late = await text('.dy-card'); expect(/Recorded 3 days later/.test(out.late) && !/\d(am|pm)/.test(await p.$eval('.dy-facts dd', x => x.textContent)), '3: a day with no time never shows one, and says how much later: ' + out.late);
    await go('diary'); const li = await text(`li[data-dy="${m.id}"]`); expect(!/\d(am|pm)/.test(li), '3: nor in the list: ' + li);
    await go('diary/new'); await k.when('today'); await p.fill('#dyTime', '00:01'); await wait(200); expect(/^Kept as .*, 12:01am\.$/.test(await text('#dyWhenSay')) && !!today, '3: earlier today, with a time: ' + await text('#dyWhenSay'));
    expect(!(await k.side()), '3: no sideways scroll'); await k.ctx.close();
  });

  // ── 4. a photo ──
  await part('4', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new'); await p.fill('#dyWords', 'The kitchen at 12 Example Street'); await k.how('open_home');
    await p.setInputFiles('#dyPhoto', { name: 'kitchen.png', mimeType: 'image/png', buffer: K.png }); await wait(1200); expect(!!(await p.$('#dyShots img')), '4: the photo shows'); await go('diary/new'); expect(!!(await p.$('#dyShots img')), '4: and survives a reload with the words');
    await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(300); expect(/A photo needs somewhere to sit/.test(await text('#dyErr')), '4: a photo needs a person or a property'); await k.tick('12 Example'); expect(/The photo goes with 12 Example Street/.test(await text('#dyPhotoSay')) && await text('#dyErr') === '', '4: and says where it goes'); await p.click('#dySave'); await wait(2500);
    const d = await k.db(), e = d.crm_communications.find(x => /kitchen/.test(x.summary || '')), f = d.property_documents.find(x => e && (e.attachments || []).includes(x.client_key)); expect(e && f && f.property_id === ID.P12, '4: filed with the property, and the entry points at it: ' + JSON.stringify(f && [f.property_id, f.kind]));
    await go('diary/' + e.id); expect((await p.$$('#dyFiles [data-dyphoto]')).length === 1, '4: and opens from the entry'); await k.ctx.close();
  });

  // ── 5. on the person's, the lead's and the property's page ──
  await part('5', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn();
    await go('people/' + ID.JO, 1800); expect(/^Diary/.test(await text('#ppDiary')) && /From before the diary/.test(await text('#ppDiary')) && (await p.$$('#ppPage .ld-touches')).length === 1, '5: the person\'s Diary takes the place of Touches, once');
    await p.dblclick('[data-dytap="call"]'); await wait(1500); let d = await k.db(), m = d.crm_communications.filter(x => !x.pre_diary); expect(m.length === 1 && m[0].channel === 'call' && !m[0].summary && m[0].source === 'person', '5: one tap (even a double one) is one entry, no words needed: ' + m.length);
    expect((await p.$$(`#ppDiary li[data-dy="${m[0].id}"]`)).length === 1 && !!d.crm_contacts.find(c => c.id === ID.JO).last_contacted_at, '5: it shows once, and they were contacted'); await k.shot('person'); expect(!(await k.side()), '5: person: no sideways scroll');
    await p.click('#ppDiary [data-dynote]'); await wait(); await k.write('Wants to look at 12 Example Street in spring', 'meeting', ['12 Example']); m = (await k.db()).crm_communications.find(x => /spring/.test(x.summary || '')); expect(!!m, '5: "Write a note" from their page');
    await go('people/' + ID.JO, 1800); expect(/In person.*Wants to look at 12 Example Street in spring/.test(await text('#ppDiary')), '5: and it is on their page');
    await go('properties/' + ID.P12, 2000); expect(!!(await p.$('#pf-dy')), '5: the property file has its Diary'); await p.evaluate(() => { const f = document.getElementById('pf-dy'); if (f) f.open = true; }); expect((await p.$$(`#pfDiary li[data-dy="${m.id}"]`)).length === 1, '5: with the same entry'); await k.shot('property'); expect(!(await k.side()), '5: property: no sideways scroll');
    await go('leads/' + ID.LEAD, 2000); await p.fill('#ldTouchSum', 'Left a message'); await p.click('[data-touch="call"]'); await wait(1500); d = await k.db(); m = d.crm_communications.find(x => x.summary === 'Left a message'); const L = d.crm_communication_links.filter(x => x.communication_id === m.id);
    expect(L.some(x => x.lead_id === ID.LEAD) && L.some(x => x.contact_id === ID.ARI) && (await p.$$(`[data-dyblock] li[data-dy="${m.id}"]`)).length === 1 && await p.inputValue('#ldTouchSum') === '', '5: the lead\'s chips keep the line, the lead and the person, and show it once'); expect(!(await k.side()), '5: lead: no sideways scroll'); await k.shot('lead');
    await k.ctx.close();
  });

  // ── 6. the next step, on Home ──
  await part('6', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary/new?person=' + ID.JO); await p.fill('#dyWords', 'Jo asked for the report'); await k.how('call'); await p.click('#dyStepGo'); await p.click('#dyNext'); await wait(200);
    expect(!!(await p.$('#dyWho')), '6: an empty next step is no step'); await p.click('#dyBack'); await p.click('#dyStepGo'); await p.fill('#dyStepT', 'Send the market report'); await p.click('#dyNext'); expect(/Choose the day for the next step/.test(await text('#dyErr')), '6: a step needs its day');
    await p.fill('#dyStepD', await p.evaluate(() => DY.day(Date.now()))); await p.click('#dyNext'); await wait(); await p.click('#dySave'); await wait(1200); expect(/Next step Send the market report/.test(await text('.dy-facts')), '6: the step is on the entry'); await go('', 1800);
    out.need = await text('#pNeeds'); expect(/Send the market report/.test(out.need) && /Diary, due/.test(out.need), '6: Needs you has it: ' + out.need); await p.click('#pNeeds li:has-text("Send the market report") [data-needdone]'); await wait(1200);
    expect(!!(await k.db()).crm_tasks[0].done_at && !/Send the market report/.test(await text('#pNeeds')), '6: Done from there'); await k.ctx.close();
  });

  // ── 7. more than a page of entries; dark; labels and sizes ──
  await part('7', async () => {
    const s = K.seed(), t0 = Date.now(); for (let i = 0; i < 55; i++) { const id = '77777777-7777-4777-8777-' + String(i).padStart(12, '0'), at = new Date(t0 - (i + 1) * 36e5 * 7).toISOString(); s.crm_communications.push({ id, channel: 'call', direction: 'out', occurred_at: at, summary: 'Entry number ' + i, source: 'diary', client_key: '88888888-8888-4888-8888-' + String(i).padStart(12, '0'), attachments: [], pre_diary: false, created_at: at }); }
    const k = await K.kit(b, errs, { scheme: 'dark' }), { p, wait, text, go } = k; await k.signIn(s); await go('diary'); expect((await p.$$('#dyList li')).length === 40 && !!(await p.$('#dyOlder')), '7: forty at a time'); await p.click('#dyOlder'); await wait(900);
    const ids = await p.$$eval('#dyList li', l => l.map(x => x.dataset.dy)); expect(ids.length === 56 && new Set(ids).size === 56 && !(await p.$('#dyOlder')), '7: then the older ones, none twice: ' + ids.length);
    for (const a of ['diary', 'diary/new', 'diary/' + ids[0], 'diary/' + ids[0] + '/tags', 'diary/' + ids[0] + '/account']) { await go(a); expect(!(await k.side()), `7: ${a} dark: no sideways scroll`); await k.shot('dark_' + a.replace(/[^a-z]+/g, '_').slice(0, 20));
      const bad = await p.evaluate(() => [...document.querySelectorAll('main input, main textarea, main button, main a, main select')].filter(e => { const r = e.getBoundingClientRect(); if (!r.width || !r.height || e.closest('[hidden]')) return false; const nm = (e.labels && e.labels.length ? e.labels[0].textContent : '') || e.getAttribute('aria-label') || (/INPUT|TEXTAREA|SELECT/.test(e.tagName) ? '' : e.textContent); return !nm.trim(); }).map(e => e.outerHTML.slice(0, 120))); expect(!bad.length, `7: ${a}: every control has a name: ` + bad.join(' '));
      const small = await p.evaluate(() => [...document.querySelectorAll('.dy-pad .chip, .dy-pad .btn:not(.link), .dy-tick, .dy-top .btn')].filter(e => { const r = e.getBoundingClientRect(); return r.height && r.height < 40; }).map(e => e.textContent.trim() + ' ' + Math.round(e.getBoundingClientRect().height))); expect(!small.length, `7: ${a}: too small for a thumb: ` + small.join(', '));
      expect(!/[\u2013\u2014]/.test(await text('main')), `7: ${a}: no long dashes`); }
    await k.ctx.close();
  });

  // ── 8. someone met at an event, saved with chips (101): one entry, its chips shown, its words the ones he typed ──
  await part('8', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(); await go('diary'); const met = (who, x) => k.rpc('agent_met_save', { p: Object.assign({ client_key: 'met_' + who.replace(/\W/g, ''), who, sit: ['Happy to get updates'], phone: '021 555 0101', at: new Date().toISOString() }, x) });
    let r = await met('Neighbour', { how: 'Event', run: { kind: 'event', name: 'Example Expo' }, name: 'Bea Sample', address: '16 Example Street, Testville', note: 'Asked about <b>spring</b>' }); expect(r.data && !r.err, '8: the meeting saves: ' + r.err); const id = r.data.id, bea = r.data.contact_id;
    r = await met('Just met', { how: 'At the gym', name: 'Cy Sample', place: 'Wattle Bay', phone: '021 555 0102', sit: [] }); expect(r.data && !r.err, '8: and one met another way: ' + r.err); const cy = r.data.id;
    await go('diary'); const li = await text(`li[data-dy="${id}"]`); out.met = li; expect(/^Event, Bea Sample Example Expo · Asked about <b>spring<\/b> Neighbour Happy to get updates .*16 Example Street, Testville$/.test(li), '8: how, who, his words and the chips: ' + li);
    expect(/^At the gym, Cy Sample Just met .*Wattle Bay$/.test(await text(`li[data-dy="${cy}"]`)), '8: his own chip names it, never "Other": ' + await text(`li[data-dy="${cy}"]`)); expect(!(await k.side()), '8: no sideways scroll'); await k.shot('met_list');
    await p.fill('#srQ', 'neighbour'); await wait(900); expect(new Set(await p.$$eval('[data-srres] a.ln[data-plink^="diary/"]', l => l.map(a => a.dataset.plink))).size === 1 && !!(await p.$(`[data-srres] a[data-plink="diary/${id}"]`)), '8: found by a chip'); await p.fill('#srQ', ''); await wait(900); await p.click('[data-dyf="in_person"]'); await wait(900); expect(!!(await p.$(`li[data-dy="${id}"]`)), '8: an event is in person');
    await go('diary/' + id); expect(/^Event, Bea Sample/.test(await text('#dyEntry .dy-h')) && (await p.$$('#dyEntry .dy-card .dy-met .pill')).length === 2, '8: and on its own page'); await k.shot('met_entry');
    const row = async () => (await k.db()).crm_communication_links.filter(x => x.communication_id === id), was = await row(); await p.click('text=Fix the tags'); await wait(); await p.fill('#dyFind', '14 example'); await wait(300); await p.click('[data-dyfind]'); await p.click('#dyTagSave'); await wait(1000);
    const now = await row(); expect(was.length === 1 && now.length === 2 && now.some(x => x.contact_id === bea && x.property_id === was[0].property_id), '8: adding a place leaves who and where on their one row: ' + JSON.stringify(now));
    await go('people/' + bea, 1800); expect((await p.$$(`#ppPage [data-dy="${id}"]`)).length === 1 && ((await text('#ppPage')).match(/Asked about/g) || []).length === 1, '8: their page says it once'); await k.shot('met_person');
    await k.ctx.close();
  });

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
