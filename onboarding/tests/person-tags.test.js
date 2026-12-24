// 080, part 1 (Tim, 22 December 2026; storyboard screens 3c and 7): a person's page, against the mock database with the invented world in
// tiles-help.js. Tags (what is already used first, then New tag, taken off, Undo), Interested in (a home on record, a new one, one that looks
// like another, a date to come, removed, Undo), "Use as their picture" and what People and Leads then show, how he met them, an older database.
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  for (const scheme of ['light', 'dark']) {
    const T = await H.open(b, { width: 390, scheme, errs }), p = T.p, S = scheme + ': ', chips = () => T.all('#ppTags .pt-tag'), list = () => T.all('#ptList li'), ints = () => T.all('#piList li .what');
    const undo = async t => { await p.evaluate(() => { document.querySelector('#ppChanges').open = true; }); await p.click(`#ppChanges li:has-text("${t}") [data-undo]`); await T.wait(300); const y = await p.$('#ppChanges [data-undoyes]'); if (y) await y.click(); await T.wait(1100); };
    await T.go('people/C3', 1400);

    // ── tags ──
    ok(JSON.stringify(await chips()) === JSON.stringify(['Choir', 'Church']), S + 'her tags: ' + JSON.stringify(await chips())); ok(!(await T.side()), S + 'no sideways scroll');
    await p.click('#ptAdd'); await T.wait(300); ok(JSON.stringify(await list()) === JSON.stringify(['Gym2 people']) && await p.evaluate(() => document.activeElement.id === 'ptQ'), S + 'the tags in use, without hers, with how many people: ' + JSON.stringify(await list()));
    await p.fill('#ptQ', 'gy'); ok(JSON.stringify(await list()) === JSON.stringify(['Gym2 people', 'New tag "gy"+']), S + 'part of a word finds it, then New tag: ' + JSON.stringify(await list()));
    await p.fill('#ptQ', ' CHOIR '); ok(/They have that tag/.test((await list()).join()) && !(await T.has('#ptList [data-tagon]')), S + 'one she has is not offered again'); await p.fill('#ptQ', 'gYm'); ok((await list()).length === 1, S + 'the same word in other capitals is not a new tag');
    await p.press('#ptQ', 'Enter'); await T.wait(1000); ok((await chips()).join() === 'Choir,Church,Gym' && await p.isVisible('#ptQ'), S + 'Enter takes the first, and the box stays open for the next: ' + (await chips()).join());
    await p.fill('#ptQ', 'Surf club'); await p.click('#ptList [data-tagon="Surf club"]'); await T.wait(1000); let d = await T.db(); ok((await chips()).includes('Surf club') && d.crm_tags.length === 4 && d.crm_contact_tags.filter(x => x.contact_id === 'C3').length === 4, S + 'a new tag is made and put on');
    await p.click('[data-tagoff="Church"]'); await T.wait(1000); ok(!(await chips()).includes('Church') && !(await p.isVisible('#ptQ')), S + 'the cross takes one off'); await undo('Church'); ok((await chips()).includes('Church'), S + 'and Undo puts it back: ' + (await chips()).join());
    await p.click('#ptAdd'); await p.fill('#ptQ', '<img src=x onerror=window.__x=1>'); await T.wait(200); ok(!(await p.evaluate(() => window.__x)) && !(await T.has('#ptList img')), S + 'a tag is only ever words'); await p.press('#ptQ', 'Escape'); ok(!(await p.isVisible('#ptQ')), S + 'Escape shuts the box');

    // ── interested in ──
    out.ints = await ints(); ok(out.ints.length === 2 && /^1 File Street, Mosgiel, Dunedin ?Open home \d+ \w+/.test(out.ints[0]) && /^22 Example Esplanade.*Private viewing/.test(out.ints[1]) && await T.has('#piList a[data-plink="properties/P1"]') && (await p.$$('#piList a')).length === 1, S + 'the homes, how and when, a file as a link: ' + JSON.stringify(out.ints));
    await p.click('#piAdd summary'); await T.wait(500); ok((await p.inputValue('#piOn')) === H.day(0) && await p.isChecked('[name="piHow"][value="open_home"]'), S + 'today and an open home to start with'); await p.click('#piSave'); await T.wait(300); ok(/Type the home's address/.test(await T.txt('#piAdd')), S + 'nothing typed is said'); ok(!(await T.side()), S + 'no sideways scroll with the form open');
    await p.fill('#piAddr', '2 File St, Mosgiel'); await T.wait(300); await p.click('#piSave'); await T.wait(300); ok((await T.db()).crm_property_links.filter(x => x.contact_id === 'C3').length === 2 && /looks like one on file/.test(await T.txt('#piAdd')), S + 'an address like one on file is not made twice: ' + await T.txt('#piAdd'));
    await p.click('[data-pi-prop="P2"]'); await p.check('[name="piHow"][value="enquired"]', { force: true }); await p.fill('#piOn', H.day(-2)); await p.click('#piSave'); await T.wait(1100); d = await T.db();
    ok(d.crm_property_links.some(x => x.contact_id === 'C3' && x.property_id === 'P2' && x.role === 'enquirer' && x.started_on === H.day(-2)) && d.properties.length === H.seed().properties.length && /^2 File Street.*Enquired/.test((await ints())[0]), S + 'chosen, it is on its own record: ' + JSON.stringify(await ints()));
    await p.click('#piAdd summary'); await p.fill('#piAddr', '77 Nowhere Crescent, Mosgiel'); await p.fill('#piOn', H.day(3)); await p.click('#piSave'); await T.wait(500); ok(/has not come yet/.test(await T.txt('#piAdd')), S + 'a date to come is refused'); await p.fill('#piOn', H.day(0)); await p.click('#piSave'); await T.wait(1100);
    d = await T.db(); const np = d.properties.find(x => /77 Nowhere/.test(x.address)); ok(np && np.profile_only && (await ints()).length === 4 && d.crm_property_links.some(x => x.property_id === np.id && x.role === 'open_home_attendee'), S + 'a home not on record gets one quiet record');
    const row = p.locator('#piList li', { hasText: '77 Nowhere' }); await row.locator('[data-intoff]').click(); ok(/Tap again to remove/.test(await row.innerText()) && (await ints()).length === 4, S + 'Remove asks first'); await row.locator('[data-intoff]').click(); await T.wait(1100); ok((await ints()).length === 3, S + 'then removes'); await undo('77 Nowhere'); ok((await ints()).some(x => /77 Nowhere/.test(x)), S + 'and Undo brings it back');
    await T.go('people', 1300); await p.click('#pPeopleFilter'); await p.fill('#pPeopleHome', 'nowhere'); await T.wait(300); ok((await T.all('#pPeopleList .lt-go')).join() === 'Cass Madeup', S + 'and People finds everyone who came'); await p.click('[data-tfclear]');

    // ── their picture ──
    await T.go('people/C1', 1400); const photos = () => p.evaluate(() => { const o = d => { if (d) d.open = true; }; document.querySelectorAll('#repoSaved, #repoSaved details').forEach(e => { o(e.closest('details')); if (e.tagName === 'DETAILS') e.open = true; }); }); await photos();
    ok((await T.all('[data-rp-me]')).join() === 'Use as their picture,Use as their picture', S + 'each photo of hers can be her picture'); await p.click('[data-doc="D2"] [data-rp-me]'); await T.wait(900); await photos();
    ok(/Their picture/.test(await T.txt('[data-doc="D2"] .repo-badges')) && (await T.all('[data-rp-me]')).join() === 'Use as their picture,Stop using as their picture', S + 'the one picked says so'); ok(!(await T.side()), S + 'no sideways scroll at the photos');
    const pic = async (page, sel) => { await T.go(page, 1400); return p.$eval(sel + ' img.lt-img', e => e.dataset.doc).catch(() => ''); };
    ok(await pic('people', '[data-contact="C1"]') === 'D2' && await pic('leads', '[data-person="C1"]') === 'D2', S + 'People and Leads show it'); await T.go('people/C1', 1400); await undo('icture'); ok(await pic('people', '[data-contact="C1"]') === 'D1', S + 'Undo goes back to the newest');
    await T.rpc('agent_person_card', { p_contact: 'C1', p_doc: 'D2' }); await T.go('people/C1', 1400); await photos(); await p.click('[data-doc="D2"] [data-rp-me]'); await T.wait(900); ok(await pic('people', '[data-contact="C1"]') === 'D1', S + 'and so does Stop using');
    await T.go('leads/L7', 1400); ok(!(await T.has('[data-rp-me]')), S + 'a lead\'s page has no such button');
    // ── how he met them: the one list ──
    await T.go('people/C3', 1200); await p.click('[aria-label^="Change how you met"]').catch(() => errs.push(S + 'the pen for how you met')); await T.wait(300); out.how = await p.$$eval('#ppCard [role="radiogroup"] label, #ppCard .chip-row label', l => l.map(x => x.textContent.trim())); out.how = out.how.filter(x => !/gave it|found it/.test(x)); ok(out.how.length === 12 && out.how.includes('Golden Letters') && out.how.includes('Community group'), S + 'the same twelve sources as a lead: ' + JSON.stringify(out.how));
    await T.ctx.close();
  }
  // ── an older database: no tags on the person, so no card and no button ──
  const O = await H.open(b, { width: 390, scheme: 'light', errs }); await O.ctx.addInitScript(() => { const t = setInterval(() => { if (!window.supabase || window.supabase.__w) return; const c0 = window.supabase.createClient; window.supabase.__w = 1; clearInterval(t);
    window.supabase.createClient = (...a) => { const c = c0(...a), r0 = c.rpc.bind(c); c.rpc = async (n, x) => { const r = await r0(n, x); if (n === 'agent_person_get' && r.data) { r.data = Object.assign({}, r.data); ['tags', 'interests', 'card_doc_id'].forEach(k => delete r.data[k]); } return r; }; return c; }; }, 1); });
  await O.go('people/C1', 1400); ok(!(await O.has('#ppTags')) && !(await O.has('[data-rp-me]')) && await O.has('#ppCard'), 'an older database: the page is as it was'); await O.ctx.close();
  const W = await H.open(b, { width: 1440, scheme: 'light', errs }); await W.go('people/C3', 1400); ok(await W.has('.pp-side') && !(await W.side()), 'laptop: no sideways scroll'); await W.ctx.close();
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
