// Pages that keep their own Save (113, AUTOSAVE-PLAN.md): what is typed there is kept on this device under the page's address until it is saved, put
// back on return, and never sent by itself. Leaving no longer asks when every word is kept, and still asks when something can't be. At 390 px in
// light and dark, against the mock database. Made-up people. The pages that save as he types: keep-pages, keep-forms, keep-agreement.
const K = require('./diary-kit.js');
const errs = [];
(async () => {
  const b = await K.chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    let asked = [], stay = false; p.removeAllListeners('dialog'); p.on('dialog', d => { asked.push(d.type()); (stay ? d.dismiss() : d.accept()).catch(() => { }); });
    const quiet = w => { expect(!asked.length, w + ': it asked ' + asked.join()); asked = []; }, once = w => { expect(asked.length === 1, w + ': asked ' + asked.length + ' times'); asked = []; };
    const line = () => k.text('#pKeepLine'), val = s => p.inputValue(s), menu = async x => { await p.evaluate(x => document.querySelector(`#pNav a[data-plink="${x}"]`).click(), x); await k.wait(1200); };
    const kept = () => p.evaluate(() => Object.keys(localStorage).filter(x => /page:/.test(x)).map(x => JSON.parse(localStorage.getItem(x))));
    const fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const type = async (s, t) => { await p.click(s); await p.keyboard.type(t); }, leads = async () => ((await k.db()).leads || []).length;

    // a new lead, left part way: nothing asked, nothing sent, and it is on Home
    await k.signIn(K.seed()); await k.go('leads/new', 1500); const had = await leads(); asked = [];
    await type('#ldPlace', '14 Sample Place, Kenmure'); await type('#ldNotes', 'Skip outside, curtains gone'); await k.wait(600);
    expect(/Kept on this phone until you save/.test(await line()), 'the line: ' + await line());
    await menu(''); quiet('a new lead left part way'); expect(await leads() === had, 'and nothing was sent');
    expect(/Part way through/.test(await k.text('#pKeep')) && /New lead/.test(await k.text('#pKeep')) && /Kenmure/.test(await p.$eval('#pKeep', x => x.textContent)), 'Home has it: ' + await k.text('#pKeep')); await fine('Home'); await k.shot('keep_tap_home');
    await p.click('#pKeep .rowgo'); await k.wait(3000); expect(await val('#ldPlace') === '14 Sample Place, Kenmure' && await val('#ldNotes') === 'Skip outside, curtains gone', 'put back: ' + await val('#ldPlace') + ' | ' + await val('#ldNotes'));
    expect(/You were part way through this/.test(await k.text('.kp-cut')) && /isn.t saved yet/.test(await k.text('.kp-cut')), 'and it says so: ' + await k.text('.kp-cut')); await fine('new lead'); await k.shot('keep_tap_lead');
    // closed or reloaded with a key just typed
    await type('#ldNotes', '!'); await p.reload(); await k.wait(3500); quiet('a reload'); expect(/!/.test(await val('#ldNotes')), 'the last key is there too');
    // saved: it goes from the device, and stays gone
    await p.click('#ldSave'); await k.wait(3000); expect(await leads() === had + 1, 'saved by his tap'); await menu(''); quiet('after the save'); expect(!(await kept()).length && !/New lead/.test(await k.text('#pKeep') || ''), 'nothing left behind: ' + JSON.stringify(await kept()));

    // About and contact: a page that says itself it has a change. Words are kept; a change that isn't words still asks
    await k.go('settings/about', 1500); asked = []; await type('#spB-tim', 'I sell homes on the flat.'); await menu('people'); quiet('About, typed');
    await k.go('settings/about', 3500); expect(/I sell homes on the flat/.test(await val('#spB-tim')), 'About put back'); await p.click('#spSave'); await k.wait(1200); expect(!(await kept()).length && !(await p.locator('.kp-cut').count()), 'and gone once saved'); await menu('people'); quiet('About, saved');
    await k.go('settings/about', 1500); asked = []; await type('#spH-tim', 'Kia ora'); await p.click('[data-ch-dn]:not([disabled])'); stay = true; await menu('people'); once('an order changed'); stay = false; expect(await p.locator('#spPage').count() === 1, 'and he can stay'); await menu('people'); once('and it asks again'); expect((await kept()).length === 1, 'his words are kept either way');

    // changed underneath since: his words are shown to copy, never put over the newer ones
    await p.evaluate(() => { const x = Object.keys(localStorage).find(x => /page:settings\/about/.test(x)), r = JSON.parse(localStorage.getItem(x)); r.srv = Object.fromEntries(Object.keys(r.srv).map(f => [f, 'Something older'])); localStorage.setItem(x, JSON.stringify(r)); });
    await k.go('settings/about', 3500); expect(await val('#spH-tim') !== 'Kia ora' && /Kia ora/.test(await k.text('.kp-cut')), 'shown, not put in: ' + await k.text('.kp-cut')); await fine('About'); await k.shot('keep_tap_about');
    // typing in that same box keeps both
    await type('#spH-tim', 'Hello'); await k.wait(700); { const r = (await kept())[0]; expect(r && Object.values(r.v).includes('Kia ora') && Object.values(r.v).some(x => /Hello/.test(x)), 'both kept: ' + JSON.stringify(r && r.v)); }
    // let it go: two taps
    await p.click('[data-kpdrop]'); expect((await kept()).length === 1, 'one tap removes nothing'); await p.click('[data-kpdrop]'); await k.wait(600); expect(!(await kept()).length && !/Hello/.test(await val('#spH-tim')), 'let go'); await menu('people'); quiet('after letting go');

    // a browser that can't keep a copy: it asks, as before
    await k.go('leads/new', 1500); asked = []; await p.evaluate(() => { Storage.prototype.setItem = function () { throw new Error('full'); }; }); await type('#ldPlace', '3 Test Lane'); await k.wait(500); stay = true; await menu('people'); once('no room on the device'); expect(await val('#ldPlace') === '3 Test Lane', 'and he can stay'); stay = false;
    await p.reload(); await k.wait(1500); asked = [];
    // sign-in codes and the lock's PIN are never kept
    await k.go('settings/security', 1200); expect(!(await kept()).length, 'nothing kept on Security');
    await k.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
