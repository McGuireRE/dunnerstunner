// 099, part 1 (Tim, 22 December 2026): the People page as picture tiles, against the mock database with the invented world in tiles-help.js.
// One tile a person (on two files, still one), a name on a file with no person record, the picture order and initials, the Everyone, Leads,
// Contacts and Clients chips, search, every filter in the panel, Arrange by, Clear all, what stays on the phone, the Archived fold, the
// links on a tile, an older database, no sideways scroll at 390 in light and dark, and more across on a laptop.
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
// changes what one database call answers, as an older or a different database would
const answer = (T, fn) => T.ctx.addInitScript(src => { const f = new Function('return ' + src)(), t = setInterval(() => { if (!window.supabase || window.supabase.__w) return; const c0 = window.supabase.createClient; window.supabase.__w = 1; clearInterval(t);
  window.supabase.createClient = (...a) => { const c = c0(...a), r0 = c.rpc.bind(c); c.rpc = async (n, x) => f(n, await r0(n, x)); return c; }; }, 1); }, fn.toString());
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  // Cass was added three days ago (tiles-help.js) and a week starts on Monday, so Monday to Wednesday that was last week.
  const CASS_THIS_WEEK = (new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) + 'T00:00:00Z').getUTCDay() + 6) % 7 >= 3;
  const ANA = 'Ana Sample', BEN = 'Ben Invented', CASS = 'Cass Madeup', DEV = 'Dev Example', EVE = 'Eve Fakename', FAY = 'Fay Onfile', GUS = 'Gus Pretend', ALL = [ANA, BEN, CASS, DEV, EVE, FAY, GUS];
  for (const scheme of ['light', 'dark']) {
    const T = await H.open(b, { width: 390, scheme, errs }), p = T.p, S = scheme + ': ';
    const names = () => T.all('#pPeopleList .lt-go'), tap = async (k, v) => { await p.locator(`[data-tf="${k}"][data-v="${v}"]`).first().click(); await T.wait(200); }, said = () => T.txt('.lt-said');
    const is = async (want, m) => { const n = await names(); ok(JSON.stringify(n) === JSON.stringify(want), S + `${m}: ${JSON.stringify(n)}`); };
    await T.go('people', 1500);

    // ── the tiles ──
    await is(ALL, 'everyone, once each, by name'); out.tiles = await T.all('#pPeopleList > li');
    ok((await p.$$('#pPeopleList li[data-contact="C4"]')).length === 1 && /1 File Street, Mosgiel, 2 File Street, Mosgiel/.test(await T.txt('li[data-contact="C4"]')), S + 'a person on two files is one tile, with both');
    ok(await p.$$eval('li[data-contact="C4"] a.lt-home', l => l.map(a => a.dataset.plink).join()) === 'properties/P1,properties/P2', S + 'each file is its own link');
    ok(JSON.stringify(await p.$$eval('#pPeopleList > li', l => l.map(x => (x.querySelector('.lt-kind') || {}).textContent + '/' + ((x.querySelector('.lt-src') || {}).textContent || '')))) === JSON.stringify(['Lead/', 'Lead/', 'Contact/Open home', 'Client/Referral', 'Contact/', 'Contact/', 'Lead/Golden Letters']), S + 'what they are, and how he met them');
    const pics = () => p.$$eval('#pPeopleList > li', l => l.map(x => (x.querySelector('img.lt-img') || { dataset: {} }).dataset.doc || (x.querySelector('.lt-ini') || {}).textContent || ''));
    ok(JSON.stringify(await pics()) === JSON.stringify(['D1', 'D5', 'CM', 'D7', 'D5', 'FO', 'D6']), S + 'their own picture, their lead\'s place, their home, or their initials: ' + JSON.stringify(await pics()));
    ok(/Choir, Church/.test(await T.txt('li[data-contact="C3"] .lt-by')) && /Buying/.test(await T.txt('li[data-contact="C6"] .lt-l')), S + 'their tags, and what a lead is doing');
    ok(!(await T.side()), S + 'no sideways scroll'); ok(!(await T.has('.lt-said')), S + 'nothing said while nothing is chosen');
    await T.rpc('agent_person_card', { p_contact: 'C1', p_doc: 'D2' }); await T.go('people', 1300); ok((await pics())[0] === 'D2', S + 'the picture he picked comes first');

    // ── the chips and search ──
    ok(JSON.stringify(await T.all('[data-tf="who"]')) === JSON.stringify(['Everyone 7', 'Leads 3', 'Contacts 3', 'Clients 1']), S + 'the chips and their counts: ' + JSON.stringify(await T.all('[data-tf="who"]')));
    await tap('who', 'lead'); await is([ANA, BEN, GUS], 'Leads'); await tap('who', 'contact'); await is([CASS, EVE, FAY], 'Contacts'); await tap('who', 'client'); await is([DEV], 'Clients'); await tap('who', 'all');
    await p.fill('#pPeopleQ', 'file mosg'); await T.wait(200); await is([DEV, FAY], 'every word typed is looked for, in their homes too'); ok(/^2 of 7 people match\. Clear all$/.test(await said()), S + 'counted: ' + await said());
    await p.fill('#pPeopleQ', '021 555 0101'); await T.wait(200); await is([ANA], 'a phone number, spaces or not'); await p.fill('#pPeopleQ', 'cass@'); await T.wait(200); await is([CASS], 'an email');
    await p.fill('#pPeopleQ', 'zzz'); await T.wait(200); ok(/No one matches\./.test(await T.txt('#pPeopleOut')), S + 'nobody found is said'); await p.click('[data-tfclear]'); await T.wait(200); await is(ALL, 'Clear all');

    // ── the panel ──
    await p.click('#pPeopleFilter'); await T.wait(150); ok(JSON.stringify(await T.all('#pPeopleFp .lt-fk')) === JSON.stringify(['How you met', 'Tags', 'Interested in', 'Date added', 'Suburb', 'Arrange by']), S + 'the panel rows'); ok(!(await T.side()), S + 'no sideways scroll with the panel open');
    await tap('how', 'letter'); await is([GUS], 'how he met them'); await tap('how', ''); await tap('tags', 'Gym'); await is([ANA, EVE], 'a tag'); await tap('tags', 'Church'); await is([ANA, CASS, EVE], 'either of two tags'); await tap('tags', '');
    await p.fill('#pPeopleHome', '1 file'); await T.wait(200); await is([CASS, EVE], 'interested in a home'); ok(/^Open home \d+ \w+/.test(await T.txt('li[data-contact="C3"] .lt-by')) && /^Enquired /.test(await T.txt('li[data-contact="C5"] .lt-by')), S + 'and how, and when, on the tile');
    await p.fill('#pPeopleHome', ''); await T.wait(150); await tap('added', 'week'); await is(CASS_THIS_WEEK ? [CASS, FAY] : [FAY], 'added this week (Fay\'s record is made as the page of her file is)'); await tap('added', '');
    await p.selectOption('#pPeopleFp [data-tfi="suburb"]', 'Brighton'); await T.wait(200); await is([BEN, EVE], 'a suburb, by their lead or home'); await p.click('[data-tfclear]'); await T.wait(200);
    await tap('by', 'interest'); ok((await names())[0] === CASS && (await names())[1] === EVE && /No interest noted/.test(await T.txt('li[data-contact="C1"] .lt-by')), S + 'arranged by newest interest'); await tap('by', 'new'); ok((await names()).slice(0, 2).join() === FAY + ',' + CASS && /^Added /.test(await T.txt('li[data-contact="C3"] .lt-by')), S + 'and by date added'); await tap('by', 'name');

    // ── kept on the phone, and the way through ──
    await tap('who', 'contact'); await p.fill('#pPeopleQ', 'cass'); await T.go('people', 1200); await is([CASS, EVE, FAY], 'the choice is kept, the search words are not'); await tap('who', 'all');
    await p.click('li[data-contact="C4"] a[data-plink="properties/P2"]'); await T.wait(900); ok(/properties\/P2/.test(p.url()), S + 'the home on a tile opens its file'); await T.go('people', 1200); await p.click('li[data-contact="C3"] .lt-pic', { force: true }); await T.wait(900); ok(/people\/C3/.test(p.url()), S + 'the picture opens the person');
    // ── Archived ──
    await T.rpc('agent_person_archive', { p_contact: 'C3' }); await T.go('people', 1300); await is(ALL.filter(n => n !== CASS), 'an archived person has no tile'); ok(/Archived 1/.test(await T.txt('#pArchived summary')), S + 'and is in the fold'); await p.click('#pArchived summary'); await p.click('[data-restore="C3"]'); await T.wait(1300); await is(ALL, 'Bring back');
    await T.ctx.close();
  }

  // ── a name on two files with no person record: one tile, to its first file ──
  const N = await H.open(b, { width: 390, scheme: 'light', errs, seed: () => { const s = H.seed(); s.property_people.push({ id: 'PP4', property_id: 'P1', contact_id: null, position: 2, legal_name: 'Fay Onfile', pref_name: 'Fifi', role: 'contact', email: '', phone: '' }); return s; } });
  await N.ctx.addInitScript(() => { const t = setInterval(() => { if (!window.supabase || window.supabase.__n) return; const c0 = window.supabase.createClient; window.supabase.__n = 1; clearInterval(t);
    window.supabase.createClient = (...a) => { const c = c0(...a), f0 = c.from.bind(c), r0 = c.rpc.bind(c);
      c.from = n => { if (n !== 'property_people') return f0(n); const q = f0(n), th = q.then.bind(q); q.then = (y, z) => th(r => { if (r && Array.isArray(r.data)) r.data = r.data.map(x => /^Fay/.test(x.legal_name || '') ? Object.assign({}, x, { contact_id: null }) : x); return y ? y(r) : r; }, z); return q; };
      c.rpc = async (n, x) => { const r = await r0(n, x); if (n === 'agent_people_cards') r.data = r.data.filter(k => !/^Fay/.test(k.name)); return r; }; return c; }; }, 1); });
  await N.go('people', 1500); ok((await N.p.$$('li[data-onfile]')).length === 1 && /^On a file ?Fay Onfile/.test(await N.txt('li[data-onfile]')) && /goes by Fifi/.test(await N.txt('li[data-onfile]')) && /Contact for 1 File Street/.test(await N.txt('li[data-onfile]')), 'on a file with no person record she still shows, once: ' + JSON.stringify(await N.all('li[data-onfile]')));
  ok(/^properties\/P[12]$/.test(await N.p.getAttribute('li[data-onfile] .lt-go', 'data-plink')), 'and her tile opens her file'); await N.ctx.close();

  // ── an older database: no agent_people_cards. The people and the files still make the page ──
  const O = await H.open(b, { width: 390, scheme: 'dark', errs }); await answer(O, (n, r) => n === 'agent_people_cards' ? { data: null, error: { message: 'function not found' } } : r);
  await O.go('people', 1500); out.old = await O.all('#pPeopleList .lt-go'); ok(out.old.join() === DEV + ',' + FAY && !(await O.side()), 'an older database lists the people it always did, on files or once a lead: ' + JSON.stringify(out.old)); await O.p.fill('#pPeopleQ', 'file st'); await O.wait(200); ok((await O.p.$$('#pPeopleList > li')).length === 2, 'and searches the names and homes'); await O.ctx.close();

  const W = await H.open(b, { width: 1440, scheme: 'light', errs }); await W.go('people', 1500);
  const ys = await W.p.$$eval('#pPeopleList > li', l => l.map(x => Math.round(x.getBoundingClientRect().y))); out.across = ys.filter(y => y === ys[0]).length; ok(out.across >= 4 && !(await W.side()), 'more across on a laptop: ' + out.across); await W.ctx.close();
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
