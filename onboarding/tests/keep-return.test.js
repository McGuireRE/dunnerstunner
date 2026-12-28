// Words kept on this device come back to the right box, and nothing on the page quietly loses them (113, AUTOSAVE-PLAN.md): each case here was found
// by the first independent review. A page drawn again by one of its own buttons, a page opened by another page's button, two records sharing one
// form, two streets sharing one page, two tabs, a photo chosen but not sent, and a sign-out on a weak signal. Made-up people, the mock database.
const K = require('./diary-kit.js'), { ID } = K, fs = require('fs'), path = require('path');
const errs = [];
(async () => {
  const b = await K.chromium.launch();
  const part = async (name, f) => {
    const k = await K.kit(b, errs, {}), p = k.p, S = { k, p, asked: [], stay: false }; const listen = x => { x.removeAllListeners('dialog'); x.on('dialog', d => { S.asked.push(d.type()); (S.stay ? d.dismiss() : d.accept()).catch(() => { }); }); }; listen(p);
    Object.assign(S, { listen, expect: (c, m) => { if (!c) errs.push(name + ': ' + m); }, menu: async x => { await p.evaluate(x => document.querySelector(`#pNav a[data-plink="${x}"]`).click(), x); await k.wait(1200); },
      type: async (s, t) => { await p.locator(s).first().click(); await p.keyboard.type(t); }, open: () => p.evaluate(() => document.querySelectorAll('#main details').forEach(d => { d.open = true; })), val: s => p.locator(s).first().inputValue(),
      kept: q => (q || p).evaluate(() => Object.fromEntries(Object.keys(localStorage).filter(x => /mre-keep.*page:/.test(x)).map(x => [x.replace(/.*page:/, ''), JSON.parse(localStorage.getItem(x)).v]))) });
    try { await f(S); } catch (e) { errs.push(name + ' stopped: ' + String(e && e.message || e).slice(0, 300)); } await k.ctx.close();
  };
  const P = 'properties/' + ID.P12;
  const parts = [
    // the property page drawn again by a button on it, by Claude's Undo, and left for another page and back
    ['drawn again', async ({ k, p, expect, type, kept, open, val, asked, menu }) => {
      const s = K.seed(), t = new Date().toISOString(); s.property_people.push({ id: 'PP2', property_id: ID.P12, contact_id: ID.ARI, legal_name: 'Ari Example', role: 'contact', position: 2 });
      s.claude = { conn: { on_at: t }, filings: [{ id: 'aaaaaaaa-0000-4000-8000-000000000001', at: t, kind: 'step', state: 'in', words: 'Ring about it', about: [{ kind: 'property', id: ID.P12, name: '12 Example Street, Testville' }], detail: { due_on: '2027-01-05' }, made: {} }] };
      await k.signIn(s); await k.go(P, 3000); await open(); asked.length = 0; await type('[data-pf="email"]', 'jo.sample@example.com'); await k.wait(700);
      await p.locator('[data-pfown]').first().click(); await k.wait(3500); await open();
      expect(await p.locator('[data-pf="email"]').count() === 2 && await val('[data-pf="email"]') === 'jo.sample@example.com', 'Make an owner: the email is back in its box: ' + await val('[data-pf="email"]')); expect(Object.values((await kept())[P] || {}).join() === 'jo.sample@example.com', 'and still kept: ' + JSON.stringify(await kept()));
      await p.locator('[data-clundo]').first().click(); await k.wait(3000); await open(); expect(await val('[data-pf="email"]') === 'jo.sample@example.com' && Object.values((await kept())[P] || {}).join() === 'jo.sample@example.com', 'Undo on something from Claude keeps it: ' + JSON.stringify(await kept())); expect(!asked.length, 'nothing asked: ' + asked.join());
      // each owner's boxes say whose they are
      await p.click('#pfAddP'); await p.locator('[data-pf="legal_name"]').last().fill('Sam Sample'); await k.wait(700); await menu(''); expect(/Owner 3: Full legal name/.test(await p.$eval('#pKeep', x => x.textContent)), 'which owner: ' + await p.$eval('#pKeep', x => x.textContent));
    }],
    // two templates, one saved while the other is half typed
    ['templates', async ({ k, p, expect, type, kept, open, val, menu, asked }) => {
      await k.signIn(K.seed()); await k.go(P, 2500); await k.go('settings/timeline', 1000); await p.waitForSelector('[data-tb]', { state: 'attached' }); await k.wait(500); await open(); const ids = await p.$$eval('[data-tb]', x => x.map(e => e.id)); await type('#' + ids[0], ' HALF TYPED'); await k.wait(700); asked.length = 0;
      await p.locator('[data-tsave]').nth(1).click(); await k.wait(1800); const v = (await kept())['settings/timeline'] || {}; expect(/HALF TYPED/.test(v['#' + ids[0]]) && Object.keys(v).length === 1, 'the other one is still kept: ' + JSON.stringify(v).slice(0, 200)); await menu('people'); expect(!asked.length, 'leaving asks nothing');
      await k.go('settings/timeline', 3500); expect(/HALF TYPED/.test(await val('#' + ids[0])), 'and it comes back');
    }],
    // comparables: every one is edited in the same form
    ['comparables', async ({ k, p, expect, type, kept, val, asked, menu }) => {
      const src = fs.readFileSync(path.join(__dirname, 'appraisal-comp-photo-order.test.js'), 'utf8'), { SEED, CA, CB } = new Function('process', src.slice(src.indexOf('const now ='), src.indexOf('const COLS =')) + ';return { SEED, CA, CB };')(process);
      const at = 'appraisals/AVB/comps', edit = async c => { await p.click('#cmpEdit-' + c); await k.wait(1500); }, saved = async () => (await k.db()).appraisal_comps.map(c => c.private_note || '');
      await k.signIn(SEED(0)); await k.go(at, 2500); await edit(CA); await type('#cfPriv', 'Noisy road'); await k.wait(700); asked.length = 0;
      await edit(CB); await k.wait(1500); expect(await val('#cfPriv') === '', 'another one\'s form is its own: ' + await val('#cfPriv')); expect(((await kept())[at] || {})['#cfPriv'] === 'Noisy road' && /Noisy road/.test(await k.text('.kp-cut')), 'the words are kept and shown: ' + JSON.stringify(await kept()) + await k.text('.kp-cut'));
      await edit(CA); expect(await val('#cfPriv') === 'Noisy road' && !/copy it from here/.test(await k.text('.kp-cut')), 'back in its own: ' + await val('#cfPriv')); await edit(CB); expect(await val('#cfPriv') === '', 'and out of the other again');
      await type('#cfPriv', 'Sunny'); await k.wait(700); { const v = Object.values((await kept())[at] || {}); expect(v.includes('Noisy road') && v.includes('Sunny'), 'both kept: ' + v.join(' | ')); }
      await p.click('#cfSave'); await k.wait(2500); expect((await saved()).filter(Boolean).join() === 'Sunny', 'only its own is saved: ' + (await saved()).join('|')); expect(Object.values((await kept())[at] || {}).join() === 'Noisy road', 'and only the other waits: ' + JSON.stringify(await kept()));
      // closed and opened again: opening the second straight away still isn't given the first one's words, and the first one is
      await p.goto('https://packages.dunnerstunner.co.nz/portal/' + at); await p.waitForSelector('#cmpEdit-' + CB); await p.click('#cmpEdit-' + CB); await k.wait(3000); expect(await val('#cfPriv') === 'Sunny', 'opened quickly: ' + await val('#cfPriv')); await p.locator('[data-kpdrop]').click(); await p.locator('[data-kpdrop]').click(); await k.wait(500); expect(!(await kept())[at], 'let go');
      await type('#cfPriv', ' and warm'); await k.wait(700); expect(!!(await kept())[at], 'typing is kept'); await p.click('#cfCancel'); await k.wait(1500); expect(!(await kept())[at] && !(await p.locator('.kp-cut').count()), 'Cancel lets it go: ' + JSON.stringify(await kept())); await menu(''); expect(!asked.length, 'nothing asked');
    }],
    // out and about: each street and event is its own
    ['out and about', async ({ k, p, expect, kept, val }) => {
      const run = async (kind, n) => { await k.go('leads/met/' + kind, 1500); if (!(await p.locator('#mtName').count())) { await k.go('leads/met/event', 1500); await p.fill('#mtName', 'Some event'); await p.click('#mtGo'); await k.wait(1000); await k.go('leads/met/' + kind, 1500); } await p.fill('#mtName', n); await p.click('#mtGo'); await k.wait(1000); };
      await k.signIn(K.seed()); await run('door', 'Example Street, Testville'); await p.fill('#mtNo', '14'); await p.fill('#mtNote', 'Wants a price'); await k.wait(700); await k.go('', 800);
      await run('door', 'Other Road, Farville'); await k.go('leads/met', 3000); expect(/Other Road/.test(await k.text('#mtStreet')) && await val('#mtNo') === '' && await val('#mtNote') === '', 'another street is empty: ' + await val('#mtNo')); expect(Object.keys(await kept()).length === 1, 'the first is still kept');
      await run('door', 'Example Street, Testville'); await k.wait(800); expect(await val('#mtNo') === '14' && await val('#mtNote') === 'Wants a price', 'and is there when he is back on it: ' + await val('#mtNo') + await val('#mtNote'));
    }],
    // two tabs on one page
    ['two tabs', async ({ k, p, expect, kept, val, listen, asked, menu, type }) => {
      await k.signIn(K.seed()); await k.go('leads/new', 1500); const q = await k.ctx.newPage(); listen(q); await q.goto(await p.evaluate(() => location.href)); await q.waitForSelector('#ldPlace'); await q.waitForTimeout(800); asked.length = 0;
      await p.bringToFront(); await type('#ldNotes', 'Tab one'); await k.wait(700); await q.bringToFront(); await q.click('#ldPlace'); await q.keyboard.type('Tab two'); await q.waitForTimeout(1500); await p.bringToFront(); await menu('people'); await q.close({ runBeforeUnload: true }); await k.wait(600);
      expect(JSON.stringify((await kept())['leads/new']) === JSON.stringify({ '#ldNotes': 'Tab one', '#ldPlace': 'Tab two' }), 'both kept: ' + JSON.stringify(await kept())); await k.go('leads/new', 3000); expect(await val('#ldNotes') === 'Tab one' && await val('#ldPlace') === 'Tab two' && !asked.length, 'both back');
    }],
    // a photo can't be kept, so leaving asks; the words are kept either way
    ['a photo', async ({ k, p, expect, kept, asked, menu, type }) => {
      await k.signIn(K.seed()); await k.go('leads/new', 1500); await p.setInputFiles('#ldShot', { name: 'house.png', mimeType: 'image/png', buffer: K.png }); await type('#ldNotes', 'Green door'); await k.wait(600); asked.length = 0; await menu('people');
      expect(asked.length === 1, 'asked once: ' + asked.length); expect(((await kept())['leads/new'] || {})['#ldNotes'] === 'Green door', 'and the words are kept');
    }],
    // the directory: a correction half typed for one lawyer is never put on another
    ['directory', async ({ k, p, expect, kept, val, asked, menu, type }) => {
      await k.signIn(K.seed()); await k.go('directory', 1200); await k.rpc('agent_directory_refresh', { p_batch: { format: 'mre.directory/1', list: 'lawyers', source: 'nzls', gathered_on: new Date().toLocaleDateString('en-CA'), full: true, rows: [{ name: 'Anna Rbtest', firm: 'Rb and Partners' }, { name: 'Ben Rbtest', firm: 'Rbvale Law' }] } });
      await k.go('directory', 1800); const open = async n => { await p.locator('[data-dir-open]').nth(n).click(); await p.click('#dirCorrect'); }; await open(0); await type('#dirI-phone', '03 999 9001'); await k.wait(700); asked.length = 0; await menu('people'); expect(!asked.length && ((await kept()).directory || {})['#dirI-phone'] === '03 999 9001', 'kept, nothing asked: ' + JSON.stringify(await kept()));
      await p.goto('https://packages.dunnerstunner.co.nz/portal/directory'); await p.waitForSelector('[data-dir-open]'); await open(1); await k.wait(2800); expect(await val('#dirI-phone') === '' && /Anna Rbtest: Phone/.test(await k.text('.kp-cut')), 'not on another, and it says whose: ' + await k.text('.kp-cut'));
      await type('#dirI-email', 'ben@example.com'); await p.click('#dirSave'); await k.wait(1500); expect(Object.values((await kept()).directory || {}).join() === '03 999 9001', 'his save takes only his own: ' + JSON.stringify(await kept()));
    }],
    // a page opened by another page's button, not by its address
    ['by a button', async ({ k, p, expect, kept, val, asked, type, open }) => {
      const s = K.seed(), t = new Date().toISOString(), AG = '77777777-7777-4777-8777-777777777777', at = `${P}/agreement/${AG}`; s.agreements = [{ id: AG, ref: 'MRE-2026-1', address: '12 Example Street, Testville', property_id: ID.P12, status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: t, updated_at: t, signed_at: t, countersigned_at: t }];
      s.agreement_people = [{ id: 'AP1', agreement_id: AG, position: 1, legal_name: 'Jo Sample', pref_name: 'Jo', email: 'jo@example.com', phone: '', user_id: null, signed_at: t }];
      await k.signIn(s); await k.go(at, 1500); await p.waitForSelector('#agNotes', { state: 'attached' }); await k.wait(1200); await open(); await p.$eval('#agAdjForm', x => { x.hidden = false; x.style.display = 'block'; }); await type('#agNotes', 'Ring the bank'); await k.wait(700); asked.length = 0; await k.go(P, 2500); await p.locator('[data-openlive],[data-agopen]').first().click(); await k.wait(3500);
      expect(await k.where() === at && await val('#agNotes') === 'Ring the bank' && await p.locator('.kp-cut').count() === 1, 'put back: ' + await val('#agNotes')); expect(((await kept())[at] || {})['#agNotes'] === 'Ring the bank', 'and kept');
    }]];
  for (const l of [parts.slice(0, 4), parts.slice(4)]) await Promise.all(l.map(x => part(x[0], x[1])));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
