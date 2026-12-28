// A draft agreement's terms save as Tim types; its address and people, and all of a new or sent one, are kept on the device until he saves (113,
// AUTOSAVE-PLAN.md). At 390 px in light and dark, against the mock database. Made-up homes and people.
const K = require('./diary-kit.js'), { ID } = K;
const errs = [];
(async () => {
  const b = await K.chromium.launch();
  await Promise.all(['light', 'dark'].map(async scheme => {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    const line = () => k.text('#pKeepLine'), val = s => p.inputValue(s), fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const ags = async () => (await k.db()).agreements || [], last = l => p.locator(l).last(), pick = (n, v) => p.click(`label:has(input[name="${n}"][value="${v}"])`);
    // a new one has no record yet: everything he types waits on the phone, through a closed page
    await k.signIn(K.seed()); const nw = `properties/${ID.P14}/agreement/new`; await k.go(nw, 2500); expect(await p.locator('#pKeepLine').isHidden(), 'nothing to say yet'); await p.fill('#t_ask', '700000'); await p.locator('#tPeople [data-pk="legal_name"]').first().fill('Robin Test Sample'); await p.fill('#t_pLove', 'The morning sun'); await k.wait(400);
    expect(/Kept on this phone until you save/.test(await line()) && !(await ags()).some(a => a.property_id === ID.P14), 'kept: ' + await line()); await k.go('', 1500); expect(/Agreement: 14 Example Street/.test(await k.text('#pKeep')), 'on Home: ' + await k.text('#pKeep'));
    await p.click('#pKeep .rowgo'); await k.wait(2800); expect(await val('#t_ask') === '700000' && await val('#t_pLove') === 'The morning sun' && await p.locator('#tPeople [data-pk="legal_name"]').first().inputValue() === 'Robin Test Sample', 'all back'); await fine('a new one'); await p.screenshot({ path: __dirname + '/out/keep_ag_new_' + scheme + '.png' });
    // his Save makes the draft; from there its terms save as he types
    await p.click('[data-tp="1"]'); await k.wait(2500); let g = (await ags()).find(a => a.property_id === ID.P14); expect(g && g.status === 'draft' && g.config.ask === '700000' && g.answers.pLove === 'The morning sun' && (await k.db()).agreement_people.some(x => x.agreement_id === g.id && x.legal_name === 'Robin Test Sample'), 'saved as a draft: ' + JSON.stringify(g && g.config.ask));
    const me = async () => (await ags()).find(a => a.id === g.id), at = n => `properties/${ID.P14}/agreement/${g.id}/edit${n > 1 ? '/' + n : ''}`; expect(!(await p.evaluate(() => Object.keys(localStorage).some(x => /^mre-keep:/.test(x) && Object.keys(JSON.parse(localStorage[x]).v).length))), 'nothing left waiting');
    await p.fill('#t_flat', '9000'); await k.wait(1800); expect((await me()).config.flat !== '9000', 'a figure waits until he leaves the box'); await last('#main textarea').click(); await k.wait(900); g = await me(); expect(g.config.flat === '9000' && g.config.campaign && g.config.campaign.snapshot && /^Campaign\|/.test(g.config.pkg) && g.config.schedule, 'the commission: ' + JSON.stringify([g.config.flat, g.config.pkg]) + await line()); expect(/^Saved/.test(await line()), 'the line: ' + await line()); await fine('the terms'); await p.screenshot({ path: __dirname + '/out/keep_ag_' + scheme + '.png' });
    // undo, and put back
    await p.click('#tKeepSlot [data-kpundo]'); await k.wait(1500); expect((await me()).config.flat !== '9000' && await val('#t_flat') !== '9000', 'undone: ' + (await me()).config.flat); await p.click('#tKeepSlot [data-kpundo]'); await k.wait(1500); expect((await me()).config.flat === '9000' && await val('#t_flat') === '9000', 'put back');
    // two devices: other answers are kept, the same one is his choice
    const other = async f => { const r = await me(); return k.rpc('agent_agreement_keep', { p_id: g.id, p_seen: r.updated_at, p_config: Object.assign({}, r.config, f), p_answers: Object.assign({}, r.answers, { pHeat: 'Heat pump' }) }); };
    await k.go(at(2), 2500); await other({ owners: 'R T Sample', flat: '8500' }); await p.fill('#t_flat', '9500'); await last('#main textarea').click(); await k.wait(1200); expect((await me()).config.flat === '8500' && /You also changed this/.test(await k.text('.kp-clash')) && /8500/.test(await k.text('.kp-clash')), 'two commissions: ' + await line());
    await p.click('[data-tp="0"]'); await k.wait(900); expect(/two devices/.test(await k.text('#main .err')) && await p.locator('#t_flat').count() === 1, 'the page waits for his choice: ' + await k.text('#main .err')); await p.click('.kp-clash [data-how="mine"]'); await k.wait(1500); g = await me(); expect(g.config.flat === '9500' && g.config.owners === 'R T Sample' && g.answers.pHeat === 'Heat pump', 'his, and the rest kept: ' + JSON.stringify([g.config.flat, g.config.owners, g.answers.pHeat]));
    // the people on a draft wait for his Save
    await k.go(at(1), 2500); await p.locator('#tPeople [data-pk="email"]').first().fill('robin@example.com'); await k.wait(1800); expect(!(await k.db()).agreement_people.some(x => x.email === 'robin@example.com') && /until you save/.test(await line()), 'an email waits: ' + await line()); await k.go(at(1), 2500); expect(await p.locator('#tPeople [data-pk="email"]').first().inputValue() === 'robin@example.com', 'and is still there');
    await p.click('[data-tp="1"]'); await k.wait(2000); expect((await k.db()).agreement_people.some(x => x.email === 'robin@example.com'), 'saved with his tap');
    // once a lawyer has it, or it is sent, nothing reaches them until he saves
    const law = lid => p.evaluate(async ([id, lid]) => { const t = window.supabase.createClient('x', 'y').from('lawyer_links'); const r = await (lid ? t.insert({ id: lid, agreement_id: id, lawyer_name: 'A Lawyer', email: 'law@example.com' }) : t.delete().eq('agreement_id', id)); return r.error; }, [g.id, lid]).then(e => expect(!e, 'the lawyer: ' + JSON.stringify(e)));
    // first, given to them on another device while it is open here: the figure doesn't go by itself, it is still there if the page is closed, and his Save sends it
    await k.go(at(2), 2500);
    await law('aaaaaaaa-0000-4000-8000-000000000001');
    const agKept = () => p.evaluate(id => ['agr', 'agl'].map(q => { const x = Object.keys(localStorage).find(y => y.startsWith('mre-keep:') && y.endsWith(q + ':' + id)); return x ? Object.values(JSON.parse(localStorage.getItem(x)).v).join() : ''; }), g.id);
    await p.fill('#t_flat', '9600'); await last('#main textarea').click(); await k.wait(1500); expect((await me()).config.flat === '9500' && /Not saved/.test(await line()), 'given while open, it waits: ' + await line()); await k.go(at(2), 3000); expect(await val('#t_flat') === '9600' && (await agKept()).join('|') === '|9600', 'closed and opened, it is there: ' + await val('#t_flat') + JSON.stringify(await agKept()));
    await p.fill('#t_flat', '9700'); await last('#main textarea').click(); await k.wait(1200); await p.click('[data-tp="0"]'); await k.wait(2200); expect((await me()).config.flat === '9700' && (await agKept()).join('') === '', 'and goes with his Save: ' + (await me()).config.flat + JSON.stringify(await agKept()));
    await law(null); await k.go(at(2), 2500);
    await law('aaaaaaaa-0000-4000-8000-000000000002');
    await p.fill('#t_flat', '9500'); await last('#main textarea').click(); await k.wait(1500); expect((await me()).config.flat === '9700', 'given while open again'); await p.click('[data-tp="0"]'); await k.wait(2500); expect((await me()).config.flat === '9500' && !(await k.text('#main .err')), 'his Save on that same page sends it: ' + (await me()).config.flat + (await k.text('#main .err') || ''));
    await k.go(at(2), 2500); await p.fill('#t_flat', '9900'); await last('#main textarea').click(); await k.wait(1500); expect((await me()).config.flat === '9500' && /until you save/.test(await line()), 'with a lawyer it waits: ' + await line()); await p.click('[data-tp="0"]'); await k.wait(2000); expect((await me()).config.flat === '9900' && await p.locator('#pKeepLine').isHidden(), 'and goes with his Save: ' + await line());
    // leaving saves, as it always has, and leaves nothing behind
    await k.go('', 1500); expect(await p.locator('#pKeep [data-kp]').count() === 0, 'Home is clear: ' + await k.text('#pKeep'));
    await k.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
