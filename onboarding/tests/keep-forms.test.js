// The longer pages that save as Tim types (113, AUTOSAVE-PLAN.md): a home's facts. At 390 px in light and dark, against the mock database.
// Made-up homes. A lead and a person: keep-pages.test.js.
const K = require('./diary-kit.js'), { ID } = K;
const errs = [];
(async () => {
  const b = await K.chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    const line = () => k.text('#pKeepLine'), home = async () => (await k.db()).properties.find(x => x.id === ID.P12), val = s => p.inputValue(s);
    const fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };

    // a home's facts: saved as he leaves each box, one entry on the profile for each, and the address and owners keep their Save
    await k.signIn(K.seed()); const at = 'properties/' + ID.P12, open = async () => { if (!(await p.$eval('#pfEdit', e => e.open))) await p.click('#pfEdit > summary'); };
    await k.go(at, 2500); await open();
    expect(/Save the address and owners/.test(await k.text('#pfSave')), 'the button says what is left to it');
    await p.fill('#pfd_pBed', '3'); await k.wait(1300); expect((await home()).description.pBed !== '3', 'nothing while he is in the box'); await p.click('#pfd_pBath'); await k.wait(700);
    expect((await home()).description.pBed === '3', 'saved as he leaves it'); expect(/^Saved \d+:\d\d[ap]m$/.test(await line()), 'the line: ' + await line());
    await p.fill('#pfTitle', 'OT1/234'); await p.click('#pfd_pBath'); await k.wait(700); expect((await home()).title_ref === 'OT1/234', 'the title: ' + (await home()).title_ref);
    await p.locator('#pfTitle').scrollIntoViewIfNeeded(); await fine('home facts'); await k.shot('keep_home_facts');
    // the address waits for his tap, and that tap never writes over a fact changed meanwhile on the other device
    await p.fill('#pfAddr', '12A Example Street, Testville'); await p.click('#pfd_pBath'); await k.wait(700); expect((await home()).address === '12 Example Street, Testville', 'the address waits');
    await k.rpc('agent_profile_set', { p_property: ID.P12, p_key: 'pPark', p_value: 'Two off street' }); await p.fill('#pfd_pLand', '600'); await p.click('#pfSave'); await k.wait(2500);
    let h = await home(); expect(h.address === '12A Example Street, Testville' && h.description.pPark === 'Two off street' && h.description.pBed === '3' && h.description.pLand === '600', 'saved: ' + JSON.stringify([h.address, h.description]));
    // one fact on two devices
    await open(); await k.rpc('agent_profile_set', { p_property: ID.P12, p_key: 'pHeat', p_value: 'Heat pump' }); await p.fill('#pfd_pHeat', 'Log burner'); await p.click('#pfd_pBath'); await k.wait(700);
    expect((await home()).description.pHeat === 'Heat pump' && /You also changed this/.test(await k.text('.kp-clash')) && await p.locator('.kp-clash [data-how="both"]').count() === 0, 'two versions of a fact: ' + await line()); await p.click('.kp-clash [data-how="mine"]'); await k.wait(700); expect((await home()).description.pHeat === 'Log burner', 'his choice');
    // undo
    await p.click('#pfKeepSlot [data-kpundo]'); await k.wait(700); expect(!/Log burner/.test((await home()).description.pHeat || ''), 'undone: ' + (await home()).description.pHeat); await p.click('#pfKeepSlot [data-kpundo]'); await k.wait(700); expect((await home()).description.pHeat === 'Log burner', 'put back');
    // half typed as the screen goes: kept, and sent as he comes back
    await k.signal(false); await p.fill('#pfd_pYear', '1925'); await p.click('#pfd_pBath'); await k.wait(400); expect(/No signal\. Kept on this phone/.test(await line()), 'no signal: ' + await line()); await k.go(at, 2500); await k.signal(true); await k.wait(900); expect((await home()).description.pYear === '1925', 'sent once there is signal: ' + (await home()).description.pYear);
    await k.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
