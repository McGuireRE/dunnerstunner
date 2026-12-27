// The Diary (109) on the one page per person and per property (105): one block on each page, every entry about them there once, an open goal's chips
// in place of the page's own, "Write a note" opened once and about the right thing, and nothing about another home. Made-up people and places only.
const { chromium } = require('playwright');
const K = require('./diary-kit.js'), { ID } = K;
const errs = [], out = { errs }, ok = (c, m) => { if (!c) errs.push(m); };
const HOME = '77777777-7777-4777-8777-777777777777', SELL = '88888888-8888-4888-8888-888888888888', KIM = '99999999-9999-4999-8999-999999999999', id = n => `aaaaaaaa-aaaa-4aaa-8aaa-00000000000${n}`;
const seed = () => { const s = K.seed(), t = new Date(Date.now() - 864e5).toISOString();
  s.properties.push(Object.assign({}, s.properties[0], { id: HOME, address: '7 Invented Lane, Testville', stage: 'appraisal', profile_only: true }));
  s.crm_contacts.push({ id: KIM, display_name: 'Kim Madeup', relationship: 'lead', status: 'active', created_at: t, updated_at: t });
  s.leads.push({ id: SELL, kind: 'seller', status: 'open', place: '', property_id: HOME, contact_id: KIM, created_at: t, updated_at: t });
  s.lead_people.push({ id: 'LP2', lead_id: SELL, contact_id: KIM, part: 'owner', connect_first: true, created_at: t });
  const say = (n, summary, l) => { s.crm_communications.push({ id: id(n), channel: 'note', direction: 'none', occurred_at: t, summary, source: 'diary', created_at: t }); s.crm_communication_links.push(Object.assign({ id: 'KL' + n, communication_id: id(n), contact_id: null, property_id: null, lead_id: null, role: 'about' }, l)); };
  say(1, 'Only about Kim', { contact_id: KIM }); say(2, 'Kim, about the other place', { contact_id: KIM, property_id: ID.P14 }); say(3, 'Only about the home', { property_id: HOME }); say(4, 'Only about the buying goal', { lead_id: ID.LEAD }); say(5, 'Kim, about the home', { contact_id: KIM, property_id: HOME });
  return s; };
(async () => {
  const b = await chromium.launch();
  try {
    for (const scheme of ['light', 'dark']) {
      const k = await K.kit(b, errs, { scheme }), { p, wait, go, text } = k, S = scheme + ': '; await k.signIn(seed());
      const rows = q => p.$$eval(q + ' li[data-dy] .dy-w', l => l.map(x => x.textContent.trim()).sort()), blocks = () => p.$$eval('[data-dyblock]', l => l.length), shown = q => p.$$eval(q, l => l.filter(x => x.offsetParent).length);
      // a home that is no file: its own, its goal's and its owner's, never one about another place
      await go('properties/' + HOME, 1800);
      ok(JSON.stringify(await rows('#hmDiary')) === JSON.stringify(['Kim, about the home', 'Only about Kim', 'Only about the home']) && await blocks() === 1, S + 'the home\'s Diary: ' + JSON.stringify([await rows('#hmDiary'), await blocks()]));
      ok(await p.$('#ldPage') && await shown('#hmDiary .dy-taps') === 0 && await shown('#ldPage [data-touch="call"]') === 1, S + 'with its goal open, one set of chips'); ok(!(await k.side()), S + 'home: sideways scroll'); await k.shot('profile_home');
      await p.click('[data-touch="call"]'); await wait(1500); const m = (await k.db()).crm_communications.find(x => x.channel === 'call'); ok(m && (await p.$$(`#hmDiary li[data-dy="${m.id}"]`)).length === 1, S + 'a call from the goal shows on the home, once');
      await p.click(`[data-goal="${SELL}"] > summary`); await wait(400); ok(await shown('#hmDiary .dy-taps') === 1, S + 'the goal shut: the home\'s own chips'); await p.click('#hmDiary [data-dytap="letter"]'); await wait(1500);
      { const d = await k.db(), x = d.crm_communications.find(y => y.channel === 'letter' && !y.pre_diary); ok(x && d.crm_communication_links.filter(l => l.communication_id === x.id).every(l => l.property_id === HOME && !l.lead_id) && (await p.$$(`#hmDiary li[data-dy="${x.id}"]`)).length === 1, S + 'a letter from the home\'s chips is about the home'); }
      // the person: hers wherever they were written, once each
      await go('people/' + KIM, 1800); const hers = await rows('#ppDiary'); ok(['Kim, about the home', 'Kim, about the other place', 'Only about Kim'].every(x => hers.filter(y => y === x).length === 1) && !hers.includes('Only about the home') && await blocks() === 1, S + 'her Diary: ' + JSON.stringify(hers));
      ok(await shown('#ppDiary .dy-taps') === 0 && await p.$('#pfHistory #ppChanges'), S + 'her goal open: one set of chips; changes under it'); ok(!(await k.side()), S + 'person: sideways scroll'); await k.shot('profile_person');
      // "Write a note" from the goal opens one note, about the goal; from the page, about her
      await p.fill('#ldTouchSum', 'A line begun'); const n0 = await p.evaluate(() => history.length); await p.click('#ldPage [data-dynote]'); await wait(900); ok(await k.where() === 'diary/new?lead=' + SELL && await p.inputValue('#dyWords') === 'A line begun' && await p.evaluate(() => history.length) === n0 + 1, S + 'a note from the goal: ' + await k.where());
      await p.fill('#dyWords', ''); await wait(400); await go('people/' + KIM, 1500); await p.click(`[data-goal="${SELL}"] > summary`); await wait(400); await p.click('#ppDiary [data-dynote]'); await wait(900); ok(await k.where() === 'diary/new?person=' + KIM, S + 'a note from her page: ' + await k.where());
      // a buyer's goal has no home, so what names only the goal is on the buyer's page
      await go('people/' + ID.ARI, 1800); ok((await rows('#ppDiary')).join() === 'Only about the buying goal', S + 'the buyer\'s page: ' + await rows('#ppDiary'));
      // a property file: its fold has them, one block, the count on its line
      await go('properties/' + ID.P14, 2000); ok((await rows('#pfDiary')).join() === 'Kim, about the other place' && await blocks() === 1 && /1 entry/.test(await text('#pf-dy .pfold-f')), S + 'a file: ' + JSON.stringify([await rows('#pfDiary'), await text('#pf-dy .pfold-f')]));
      // no signal: what he taps waits on the page
      await go('people/' + KIM, 1500); await k.signal(false); await p.click('#ldPage [data-touch="call"]'); await wait(900); ok(/on this phone/i.test(await text('#ppDiary [data-dykept]')), S + 'kept on the phone, and shown: ' + await text('#ppDiary [data-dykept]')); await k.signal(true); await wait(1500); ok((await k.db()).crm_communications.filter(x => x.channel === 'call').length === 2, S + 'and it went when the signal came back');
      await k.ctx.close();
    }
  } catch (e) { errs.push('crash: ' + String(e.stack || e).slice(0, 400)); }
  await b.close(); console.log(JSON.stringify(out, null, 1));
})();
