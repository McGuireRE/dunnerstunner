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
  // a new appraisal, Back or Forward to an address (not a reload), and whether the page is shut to his taps
  const setup = async k => (await k.rpc('agent_appraisal_create', { p_property: ID.P14, p_address: null, p_kind: 'standard' })).data.appraisal_id, shut = p => p.evaluate(() => document.getElementById('main').inert);
  const goTo = (p, to) => p.evaluate(x => { history.pushState({ portal: x }, '', '/portal/' + x); dispatchEvent(new PopStateEvent('popstate', { state: { portal: x } })); }, to);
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
    }],
    // two goals at one home share every box, and the home's address: words typed on one are never put on the other
    ['two goals', async ({ k, p, expect, kept, val, asked, menu }) => {
      const s = K.seed(), t = new Date().toISOString(), at = 'properties/' + ID.P14; s.properties.find(x => x.id === ID.P14).profile_only = true; const L = [['55555555-5555-4555-8555-5555555555a1', ID.JO, 'seller', 'owner'], ['55555555-5555-4555-8555-5555555555a2', ID.ARI, 'buyer', 'buyer']];
      s.leads = L.map(([id, c, kind]) => ({ id, kind, status: 'open', place: '14 Example Street, Testville', property_id: ID.P14, contact_id: c, created_at: t, updated_at: t })); s.lead_people = L.map(([id, c, , part], i) => ({ id: 'LP' + i, lead_id: id, contact_id: c, part, connect_first: true, created_at: t }));
      const all = () => p.evaluate(() => document.querySelectorAll('#ldPage details').forEach(d => { d.open = true; })), lead = () => p.$eval('#ldPage', x => x.dataset.lead.slice(-2)), other = async () => { await p.locator('.pf-goal:not([open]) > summary').first().click(); await k.wait(2000); await all(); };
      await k.signIn(s); await k.go(at, 3000); const first = await lead(); await other(); const typedOn = await lead(); expect(typedOn !== first, 'the other goal is open'); await p.fill('#ldStepT', 'Show the green one'); await k.wait(700); asked.length = 0; await menu('people'); expect(!asked.length, 'leaving asks nothing');
      await k.go(at, 4000); await all(); expect(await lead() === first && await val('#ldStepT') === '' && /Buying, Ari/.test(await k.text('.kp-cut')) && /Show the green one/.test(await k.text('.kp-cut')), 'not on the other goal, and it says whose: ' + await val('#ldStepT') + await k.text('.kp-cut'));
      await p.fill('#ldStepT', 'Ring about the price'); await k.wait(700); { const v = Object.values((await kept())[at] || {}); expect(v.includes('Show the green one') && v.includes('Ring about the price'), 'both kept: ' + v.join(' | ')); }
      await p.click('#ldStepSave'); await k.wait(3000); const T = (await k.db()).crm_tasks.filter(x => /green one|the price/.test(x.title)); expect(T.length === 1 && T[0].title === 'Ring about the price' && T[0].lead_id.slice(-2) === first, 'only its own is saved, on its own goal: ' + JSON.stringify(T)); expect(Object.values((await kept())[at] || {}).join() === 'Show the green one', 'the other still waits: ' + JSON.stringify(await kept()));
    }],
    // one pen form serves every number on a person's page: another number's box is never his typing, and Let it go never writes in it
    ['pens', async ({ k, p, expect, type, kept, val, asked }) => {
      const s = K.seed(), t = new Date().toISOString(), at = 'people/' + ID.JO; s.crm_contact_methods = [['M1', 'mobile', '021 111 1111'], ['M2', 'phone', '03 222 2222']].map(([id, kind, value]) => ({ id, contact_id: ID.JO, kind, value, is_primary: id === 'M1', got: 'given', created_at: t }));
      const nums = async () => (await k.db()).crm_contact_methods.map(m => m.value).join('|'), drop = async () => { await p.locator('[data-kpdrop]').click(); await p.locator('[data-kpdrop]').click(); await k.wait(700); };
      await k.signIn(s); await k.go(at, 2500); await p.click('[data-pen="m:M1"]'); await p.locator('#ppMEVal').click(); await p.keyboard.press('End'); await p.keyboard.type('9'); await k.wait(700); await p.click('[data-pen="m:M2"]'); await k.wait(2000);
      expect(await val('#ppMEVal') === '03 222 2222' && Object.values((await kept())[at] || {}).join() === '021 111 11119' && /Change mobile 021 111 1111/.test(await k.text('.kp-cut')), 'the first number is kept, and says whose: ' + JSON.stringify(await kept()) + await k.text('.kp-cut')); await k.shot('keep_pens_390');
      await drop(); expect(await val('#ppMEVal') === '03 222 2222', 'Let it go leaves the other alone: ' + await val('#ppMEVal')); expect(!(await kept())[at], 'and nothing is kept'); await p.click('#ppMESave'); await k.wait(1500); expect(await nums() === '021 111 1111|03 222 2222', 'the numbers are as they were: ' + await nums());
      // the card on this page is under the dark header, not in it
      await p.$eval('#ppAddM', d => { d.open = true; }); await type('#ppMValue', '027 5'); await k.wait(700); await k.go('people', 1000); await k.go(at, 3500); expect(await val('#ppMValue') === '027 5' && await p.$eval('.kp-cut', c => !c.closest('.pf-head') && !!document.querySelector('.pf-head')), 'the card is clear of the header');
      asked.length = 0;
    }],
    // opening a goal on a person's page changes the address, not the page: his words stay one set
    ['a goal opened', async ({ k, p, expect, type, kept, val, menu, asked }) => {
      const s = K.seed(), t = new Date().toISOString(), L = '55555555-5555-4555-8555-555555555556', at = 'people/' + ID.ARI; s.leads.push({ id: L, kind: 'buyer', status: 'open', place: 'Farville', contact_id: ID.ARI, created_at: t, updated_at: t }); s.lead_people.push({ id: 'LP2', lead_id: L, contact_id: ID.ARI, part: 'buyer', connect_first: true, created_at: t });
      await k.signIn(s); await k.go(at, 2500); await p.$eval('#ppAddM', d => { d.open = true; }); await p.selectOption('#ppMKind', 'mobile'); await type('#ppMValue', '027 5'); await k.wait(700); await p.locator('.pf-goal:not([open]) > summary').first().click(); await k.wait(2000); expect(/goals/.test(await k.where()), 'the address names the goal');
      await p.locator('#ppMValue').click(); await p.keyboard.press('End'); await p.keyboard.type('55 0101'); await k.wait(700); expect(Object.keys(await kept()).join() === at && (await kept())[at]['#ppMValue'] === '027 555 0101', 'one set: ' + JSON.stringify(await kept()));
      await p.click('#ppMSave'); await k.wait(3500); expect(((await k.db()).crm_contact_methods || []).some(m => m.value === '027 555 0101'), 'saved'); expect(!Object.keys(await kept()).length, 'nothing is left: ' + JSON.stringify(await kept())); asked.length = 0; await menu(''); expect(!asked.length && !/Part way/.test(await k.text('#pKeep')), 'nor on Home');
    }],
    // each stage's sheet has the same note box
    ['stages', async ({ k, p, expect, kept, val }) => {
      const at = P + '/timeline'; await k.signIn(K.seed()); await k.go(at, 3000); const sheet = async n => { await p.evaluate(n => document.querySelector(`[data-tlstage="${n}"]`).click(), n); await k.wait(700); const b = p.locator('#tcStage'); if (await b.count()) { await b.click(); await k.wait(400); } };
      await sheet(4); await p.fill('#tsNote', 'Stage four note'); await p.click('#tsSave'); await k.wait(1500); await p.locator('[data-tlclose]').click().catch(() => 0); await sheet(3); await p.fill('#tsNote', 'Half a note'); await k.wait(700); await p.click('#tsCal'); await k.wait(700); await p.locator('[data-tlclose]').click(); await k.wait(500);
      await sheet(4); await k.wait(1800); expect(await val('#tsNote') === 'Stage four note' && Object.values((await kept())[at] || {}).join() === 'Half a note', 'stage 4 holds its own: ' + await val('#tsNote') + JSON.stringify(await kept())); await p.evaluate(() => { const b = document.querySelector('[data-kpdrop]'); b.click(); b.click(); }); await k.wait(600); expect(await val('#tsNote') === 'Stage four note', 'and Let it go leaves it: ' + await val('#tsNote'));
    }],
    // the reply form serves whichever letter he picks
    ['someone replied', async ({ k, p, expect, kept, val, asked, menu }) => {
      await k.signIn(K.seed()); await k.go('people', 1500); const day = new Date(Date.now() - 5 * 864e5).toLocaleDateString('en-CA'), at = 'prospecting/reply'; await k.rpc('agent_outreach_file', { p_batch: { format: 'mre.outreach/1', batch: 'hill', name: 'Hill 1', kind: 'letter', suburb: 'Hilltop', printed_on: day, rows: [{ walk: 1, address: '2 Sample Street', names: 'Ann Rbone' }, { walk: 2, address: '4 Pretend Street', names: 'Bob Rbtwo' }] } });
      const pick = async q => { await p.fill('#prRepQ', q); await k.wait(1200); await p.locator('#prRepFound .fs-row').first().click(); await k.wait(600); };
      await k.go(at, 1500); await pick('2 sample'); await p.fill('#prPhone', '021 000 9001'); await p.fill('#prNote', 'A price in autumn'); await k.wait(700); asked.length = 0; await menu(''); expect(!asked.length, 'leaving asks nothing');
      await k.go(at, 3500); expect(await p.locator('#prRepForm').isHidden() && /2 Sample Street.*021 000 9001/s.test(await k.text('.kp-cut')), 'shown, and whose: ' + await k.text('.kp-cut')); await pick('4 pretend'); await k.wait(1500); expect(await val('#prPhone') === '' && await val('#prNote') === '', 'another letter\'s form is empty: ' + await val('#prPhone') + await val('#prNote'));
      await p.locator('input[name="prSaid"]').first().check({ force: true }); await p.click('#prRepSave'); await k.wait(2500); expect(!(await k.db()).outreach_rows.some(x => /9001/.test(x.phone || '') || /autumn/.test(x.note || '')), 'and saving it takes none of them'); expect(Object.values((await kept())[at] || {}).includes('A price in autumn'), 'they still wait: ' + JSON.stringify(await kept()));
    }],
    // an owner taken off takes only their own words with them
    ['owners', async ({ k, p, expect, kept, open }) => {
      await k.signIn(K.seed()); await k.go(P, 2500); await open(); await p.locator('[data-pf="email"]').first().fill('j@example.com'); await p.click('#pfAddP'); await k.wait(300); await p.locator('[data-pf="legal_name"]').last().fill('Al Sample'); await k.wait(700); await p.locator('[data-pfrm]').first().click(); await k.wait(1500);
      expect(await p.locator('[data-pf="legal_name"]').first().inputValue() === 'Al Sample' && Object.values((await kept())[P] || {}).join() === 'Al Sample', 'the one left keeps theirs: ' + JSON.stringify(await kept())); expect(!/isn't in its box/.test(await k.text('#main')), 'and is not said to be missing: ' + await k.text('.kp-cut'));
    }],
    // the disclosures check saves itself: it is never "part way through"
    ['disclosures check', async ({ k, p, expect, kept, menu, asked }) => {
      await k.signIn(K.seed()); await k.go('processes/inspection', 2000); await p.fill('#insAddr', '99 Madeup Street'); await k.wait(700); expect(!!(await kept())['processes/inspection'], 'the address on the way in is kept'); await p.fill('#insAddr', ''); await p.click('#insAddr'); await p.keyboard.type('99 Madeup Street, Testville'); await k.wait(2500); await p.locator('#insNew').click(); await k.wait(3500);
      expect(/\/inspection\//.test(await k.where()), 'started'); await p.evaluate(() => document.querySelectorAll('#main details').forEach(d => { d.open = true; })); const x = p.locator('#main textarea:visible, #main input[type="text"]:visible').first(); if (await x.count()) { await x.click(); await p.keyboard.type('Carpet worn'); } await k.wait(2500); asked.length = 0; await menu(''); expect(!/Part way/.test(await k.text('#pKeep')) && !asked.length, 'nothing waits: ' + await k.text('#pKeep'));
    }],
    // two tabs, the same box: the later words never wipe out the earlier ones
    ['two tabs, one box', async ({ k, p, expect, kept, listen }) => {
      await k.signIn(K.seed()); await k.go('leads/new', 1500); const q = await k.ctx.newPage(); listen(q); await q.goto(await p.evaluate(() => location.href)); await q.waitForSelector('#ldNotes'); await q.waitForTimeout(800);
      await p.bringToFront(); await p.click('#ldNotes'); await p.keyboard.type('First tab'); await k.wait(700); await q.bringToFront(); await q.click('#ldNotes'); await q.keyboard.type('Second tab'); await q.waitForTimeout(700); await q.close({ runBeforeUnload: true }); await p.bringToFront(); await p.click('#ldNotes'); await p.keyboard.press('End'); await p.keyboard.type(' again'); await k.wait(900);
      const v = Object.values((await kept())['leads/new'] || {}); expect(v.includes('Second tab') && v.includes('First tab again'), 'both kept: ' + v.join(' | '));
    }],
    // saving, or closing, one record's form lets go of its own words and never of those kept for another
    ['saved beside it', async ({ k, p, expect, kept }) => {
      const s = K.seed(), t = new Date().toISOString(), at = 'people/' + ID.JO; s.crm_contact_methods = [['M1', 'mobile', '021 111 1111'], ['M2', 'phone', '03 222 2222']].map(([id, kind, value]) => ({ id, contact_id: ID.JO, kind, value, is_primary: id === 'M1', got: 'given', created_at: t }));
      await k.signIn(s); await k.go(at, 2500); await p.click('[data-pen="m:M1"]'); await p.locator('#ppMEVal').click(); await p.keyboard.press('End'); await p.keyboard.type('9'); await k.wait(700); await p.click('[data-pen="m:M2"]'); await k.wait(1500); await p.click('label:has(#ppMEOut)'); await k.wait(300); await p.click('#ppMESave'); await k.wait(3000);
      expect(Object.values((await kept())[at] || {}).includes('021 111 11119') && /021 111 11119/.test(await k.text('.kp-cut')), 'the first number still waits: ' + JSON.stringify(await kept()) + await k.text('.kp-cut')); expect((await k.db()).crm_contact_methods.some(m => m.id === 'M2' && (m.opted_out_at || m.opted_out)), 'the second is saved');
    }],
    ['a stage saved beside it', async ({ k, p, expect, kept, val }) => {
      const at = P + '/timeline', close = async () => { await p.locator('[data-tlclose]').click(); await k.wait(500); }; await k.signIn(K.seed()); await k.go(at, 3000); const sheet = async n => { await p.evaluate(n => document.querySelector(`[data-tlstage="${n}"]`).click(), n); await k.wait(700); const b = p.locator('#tcStage'); if (await b.count()) { await b.click(); await k.wait(400); } };
      const waits = async w => expect(Object.values((await kept())[at] || {}).includes('Half a note'), w + ', stage 3 still waits: ' + JSON.stringify(await kept())); await sheet(3); await p.fill('#tsNote', 'Half a note'); await k.wait(700); await p.click('#tsCal'); await k.wait(700); await close();
      await sheet(4); await k.wait(1000); await close(); await k.wait(700); await waits('stage 4 closed'); await sheet(4); await p.click('#tsSave'); await k.wait(2500); await waits('stage 4 saved');
      // a date picker sends no beforeinput: what it held is still known, and Let it go puts that back
      await p.goto('https://packages.dunnerstunner.co.nz/portal/' + at); await p.waitForSelector('[data-tlstage="4"]'); await k.wait(2500); await p.locator('[data-kpdrop]').click(); await p.locator('[data-kpdrop]').click(); await k.wait(500); await sheet(4); await p.fill('#tsS', '2027-03-01'); await p.click('#tsSave'); await k.wait(2000); if (!(await p.locator('#tsS').count())) await sheet(4);
      await p.locator('#tsS').click(); await p.keyboard.press('ArrowUp'); await k.wait(700); expect(await val('#tsS') !== '2027-03-01', 'the date is changed'); await p.evaluate(() => { const real = Date.now; let off = 0, v = 'hidden'; Date.now = () => real() + off; Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => v }); document.dispatchEvent(new Event('visibilitychange')); off = 90000; v = 'visible'; document.dispatchEvent(new Event('visibilitychange')); }); await k.wait(700);
      await p.evaluate(() => { const b = document.querySelector('[data-kpdrop]'); b.click(); b.click(); }); await k.wait(600); expect(await val('#tsS') === '2027-03-01', 'Let it go puts the date back: ' + await val('#tsS'));
    }],
    // the steps of a template move up as one is taken off: words go back to their own step, in their own template, or are shown
    ['template steps', async ({ k, p, expect, kept, menu, open }) => {
      const s = K.seed(), at = 'settings/timeline', mk = (key, name, position, steps) => ({ id: 'T' + position, key, kind: 'segment', name, blurb: '', part: null, position, lengths: {}, stages: [4], method: null, parts: [], archived_at: null, steps: steps.map((title, i) => ({ stage: 4, title, day: i, from: 'start' })) });
      s.timeline_templates = [mk('madeup_a', 'Photos', 1, ['Book the photographer', 'Photos taken', 'Photos back']), mk('madeup_b', 'Open homes', 2, ['Signs out', 'First open home', 'Ring everyone', 'Second open home'])];
      const times = () => p.$$eval('[data-trow]', l => l.filter(r => r.querySelector('[data-tr="time"]').value).map(r => r.querySelector('[data-tr="title"]').value + ' ' + r.querySelector('[data-tr="time"]').value).join()), A = p.locator('[data-tpl="madeup_a"]'), B = p.locator('[data-tpl="madeup_b"]');
      await k.signIn(s); await k.go(at, 2500); await open(); await B.locator('[data-tr="time"]').nth(2).fill('2.45pm'); await k.wait(600); await A.locator('[data-trrm]').first().click(); await A.locator('[data-tsave]').click(); await k.wait(2000); await menu('people'); await k.go(at, 4000); expect(await times() === 'Ring everyone 2.45pm', 'back on its own step: ' + await times());
      // its own template loses a step elsewhere: the step in its place isn't given them
      await k.go('people', 800); await k.rpc('agent_timeline_template_save', { p_key: 'madeup_b', p: { name: 'Open homes', blurb: '', lengths: {}, steps: ['First open home', 'Ring everyone', 'Second open home'].map((title, i) => ({ stage: 4, title, day: i + 1, from: 'start' })) } }); await k.go(at, 4000); expect(await times() === '' && /Open homes: Ring everyone.*2\.45pm/s.test(await k.text('.kp-cut')), 'shown, and whose, not put on another: ' + await times() + ' / ' + await k.text('.kp-cut'));
      expect(Object.values((await kept())[at] || {}).join() === '2.45pm', 'and still kept');
    }],
    // two tabs, the same box, and one saves at once: its own words go, the other's stay
    ['two tabs, one saves', async ({ k, p, expect, kept, listen }) => {
      const at = P + '/timeline'; await k.signIn(K.seed()); await k.go(at, 3000); const q = await k.ctx.newPage(); listen(q); await q.goto(await p.evaluate(() => location.href)); await q.waitForSelector('[data-tlstage="4"]'); await q.waitForTimeout(2000); const sheet = async x => { await x.evaluate(() => document.querySelector('[data-tlstage="4"]').click()); await x.waitForTimeout(700); };
      await p.bringToFront(); await sheet(p); await p.locator('#tsNote').click(); await p.keyboard.type('First tab'); await k.wait(700); await q.bringToFront(); await sheet(q); await q.locator('#tsNote').click(); await q.keyboard.type('Second tab'); await q.waitForTimeout(600); await q.close({ runBeforeUnload: true }); await p.bringToFront(); await p.click('#tsSave'); await k.wait(2500);
      expect(Object.values((await kept())[at] || {}).join() === 'Second tab', 'only the other tab\'s words wait: ' + JSON.stringify(await kept()));
    }],
    // the very same words for two records, in two tabs, are two things: saving one leaves the other
    ['the same words twice', async ({ k, p, expect, kept, listen }) => {
      const at = P + '/timeline'; await k.signIn(K.seed()); await k.go(at, 3000); const q = await k.ctx.newPage(); listen(q); await q.goto(await p.evaluate(() => location.href)); await q.waitForSelector('[data-tlstage="4"]'); await q.waitForTimeout(2000); const sheet = async (x, n) => { await x.evaluate(n => document.querySelector(`[data-tlstage="${n}"]`).click(), n); await x.waitForTimeout(700); const b = x.locator('#tcStage'); if (await b.count()) { await b.click(); await x.waitForTimeout(400); } };
      await p.bringToFront(); await sheet(p, 4); await p.fill('#tsNote', 'Rang them'); await k.wait(700); await q.bringToFront(); await sheet(q, 3); await q.fill('#tsNote', 'Rang them'); await q.waitForTimeout(600); await q.close({ runBeforeUnload: true }); await p.bringToFront(); await p.click('#tsSave'); await k.wait(2500);
      expect(Object.values((await kept())[at] || {}).join() === 'Rang them' && /3\. Appraise/.test(await k.text('.kp-cut')), 'stage 3 still waits: ' + JSON.stringify(await kept()) + await k.text('.kp-cut'));
    }],
    // a save answered after he has left and come back lets go of what it saved; and a box named by its own record's id is filled again
    ['a slow save', async ({ k, p, expect, kept, menu, open }) => {
      const s = K.seed(), t = new Date().toISOString(), at = 'people/' + ID.JO; s.crm_contact_methods = [{ id: 'M1', contact_id: ID.JO, kind: 'mobile', value: '021 111 1111', is_primary: true, got: 'given', created_at: t }];
      await k.signIn(s); await k.go(at, 2500); await p.click('[data-pen="m:M1"]'); await p.fill('#ppMEVal', '021 111 2222'); await k.wait(700); await k.set({ mockSlowRpc: { agent_contact_method: 6000 } }); await p.click('#ppMESave'); await k.wait(400); await menu('people'); await p.evaluate(() => history.back()); await k.wait(2500); expect(!!(await kept())[at], 'kept while it is still out'); await k.wait(5000);
      expect((await k.db()).crm_contact_methods[0].value === '021 111 2222' && !(await kept())[at] && !(await p.locator('.kp-cut').count()), 'saved, and nothing is said to be waiting: ' + JSON.stringify(await kept())); await k.set({ mockSlowRpc: null });
      await k.go('appraisals/templates', 2500); await open(); const id = await p.locator('[id^="tplName_"]').last().getAttribute('id'); await p.locator('#' + id).fill('Half a name'); await k.wait(700); await menu('people'); await k.go('appraisals/templates', 3500); expect(await p.locator('#' + id).inputValue() === 'Half a name', 'its own box again: ' + await p.locator('#' + id).inputValue());
    }],
    // the same line for two records on one page: saving the one leaves the other's on the device, whether or not its own form was open first
    ['the same line twice', async ({ k, p, expect, kept, menu, asked, open }) => {
      const s = K.seed(), at = 'settings/timeline', mk = (key, name, position) => ({ id: 'T' + position, key, kind: 'segment', name, blurb: '', part: null, position, lengths: {}, stages: [4], method: null, parts: [], archived_at: null, steps: [{ stage: 4, title: 'Step of ' + name, day: 0, from: 'start' }] });
      s.timeline_templates = [mk('madeup_a', 'Photos', 1), mk('madeup_b', 'Open homes', 2)]; await k.signIn(s); await k.go(at, 2500); await open();
      await p.fill('#tb-madeup_a', 'Used most weeks'); await p.fill('#tb-madeup_b', 'Used most weeks'); await k.wait(700); await p.locator('[data-tpl="madeup_b"] [data-tsave]').click(); await k.wait(2000);
      expect(JSON.stringify((await kept())[at]) === JSON.stringify({ '#tb-madeup_a': 'Used most weeks' }), 'only the saved one goes: ' + JSON.stringify(await kept())); asked.length = 0; await menu('people'); await k.go(at, 3500); expect(await p.inputValue('#tb-madeup_a') === 'Used most weeks', 'and the other is back');
      await open(); await p.locator('[data-tpl="madeup_a"] [data-tsave]').click(); await k.wait(2000); expect(!(await kept())[at], 'saved in its turn: ' + JSON.stringify(await kept()));
    }],
    // a document's Details: the kept words say whose they are, and the same note on two documents is two notes
    ['documents', async ({ k, p, expect, kept, menu }) => {
      const s = K.seed(), t = new Date().toISOString(), D = n => `aaaaaaaa-0000-4000-8000-00000000000${n}`; s.property_documents = [1, 2].map(n => ({ id: D(n), property_id: ID.P12, kind: 'Other', name: `paper${n}.pdf`, title: `Paper ${n}`, path: `x/paper${n}.pdf`, mime_type: 'application/pdf', size_bytes: 10, created_at: t, uploaded_by: 'agent' }));
      await k.signIn(s); await k.go(P, 3000); await p.evaluate(() => document.querySelectorAll('#main details').forEach(d => { d.open = true; })); const card = n => p.locator(`[data-doc="${D(n)}"]`).first();
      for (const n of [1, 2]) { await card(n).locator('[data-rp-edit]').click(); await card(n).locator('[data-re="caption"]').fill('From the council'); } await k.wait(700); await card(2).locator('[data-re-save]').click(); await k.wait(2500);
      expect((await k.db()).property_documents.find(d => d.id === D(2)).caption === 'From the council', 'the second is saved'); expect(JSON.stringify(Object.values((await kept())[P] || {})) === '["From the council"]', 'the first still waits: ' + JSON.stringify(await kept())); await menu('people'); await k.go(P, 3500);
      expect(/Paper 1: Note\s*From the council/.test(await k.text('.kp-cut')) && !/A box/.test(await k.text('.kp-cut')), 'and says whose it is: ' + await k.text('.kp-cut'));
    }],
    // a touch logged, or taken to the Diary as a note, with something else half typed: the line has gone where he sent it, and never comes back to be sent again
    ['a touch', async ({ k, p, expect, kept, val, menu }) => {
      const L = ID.LEAD, at = 'people/' + ID.ARI, go = async () => { await k.go(at + '/goals/' + L, 3000); await p.evaluate(() => { for (const s of ['#ldStepT', '#ldTouchSum']) for (let e = document.querySelector(s); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; }); }, line = async () => Object.entries((await kept())[at] || {}).filter(x => /ldTouchSum/.test(x[0])).map(x => x[1]).join();
      await k.signIn(K.seed()); await go(); await p.fill('#ldStepT', 'Send the plans'); await p.fill('#ldTouchSum', 'Rang about Saturday'); await k.wait(700); expect(await line() === 'Rang about Saturday', 'kept while it is typed'); await p.locator('#ldPage [data-touch="call"]').first().click(); await k.wait(3500);
      expect((await k.db()).crm_communications.filter(x => /Rang about Saturday/.test(x.summary || x.words || '')).length === 1, 'logged once'); expect(await line() === '', 'not kept as well: ' + JSON.stringify(await kept())); expect(Object.values((await kept())[at] || {}).includes('Send the plans'), 'the next step still waits'); await menu('people'); await go();
      expect(await val('#ldTouchSum') === '', 'and is not back in its box: ' + await val('#ldTouchSum')); await p.fill('#ldTouchSum', 'Keen on the garden'); await k.wait(700); await p.locator('#ldPage [data-dynote]').first().click(); await k.wait(2500); expect(/^diary\/new/.test(await k.where()) && await p.inputValue('#dyWords') === 'Keen on the garden', 'taken to the Diary: ' + await k.where()); expect(await line() === '', 'and not left behind: ' + JSON.stringify(await kept()));
    }],
    // Home's Carry on lands on the box that waits, though its fold is out of sight until it is opened
    ['carry on', async ({ k, p, expect, menu }) => {
      const L = ID.LEAD, at = 'people/' + ID.ARI + '/goals/' + L, seen = s => p.evaluate(s => { const e = document.querySelector(s), r = e && e.getBoundingClientRect(); return !!r && r.height > 0 && r.top > 0 && r.bottom < innerHeight; }, s);
      for (const [fold, box] of [['#ldSeenFold', '#lwMin'], ['#ppEdit', '#ppMax']]) {
        await k.signIn(K.seed()); await k.go(at, 2500); await require('./add-kit.js')(p, fold); await p.fill(box, '650k'); await p.locator(box).blur(); await k.wait(1500); await menu(''); await k.wait(800); expect(await p.locator('#pKeep .rowgo').count() === 1, box + ': on Home: ' + await k.text('#pKeep'));
        await p.locator('#pKeep .rowgo').first().click(); await k.wait(2500); expect(await p.$eval(fold, d => d.open) && await seen(box), box + ': its fold is open and the box is in sight'); expect(await p.inputValue(box) === '650k' && /as a number/.test(await k.text(fold)), 'with what he typed, and why it waits: ' + await k.text(fold)); }
      // and when he was cut off in the middle of it
      await k.signIn(K.seed()); await k.go(at, 2500); await require('./add-kit.js')(p, '#ldSeenFold'); await p.click('#lwMin'); await p.keyboard.type('650'); await p.reload(); await k.wait(2500); await k.go('', 2000); await p.locator('#pKeep .rowgo').first().click(); await k.wait(2500); expect(await seen('#lwMin') && await seen('[data-kpcut]') && await p.inputValue('#lwMin') !== '', 'cut off: on the box itself, with the card beside it: ' + await p.inputValue('#lwMin'));
    }],
    // the page still sending something else when he taps Write a note, and he goes elsewhere before the Diary opens: the line is still kept
    ['a note on its way', async ({ k, p, expect, kept, menu, val }) => {
      const at = 'people/' + ID.ARI; await k.signIn(K.seed()); await k.go(at + '/goals/' + ID.LEAD, 3000); await require('./add-kit.js')(p, '#ppEdit'); await p.evaluate(() => { for (let e = document.querySelector('#ldTouchSum'); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; });
      await k.set({ mockSlowRpc: { agent_person_keep: 1500 } }); await p.fill('#ldTouchSum', 'Keen on the garden'); await k.wait(700); await p.fill('#ppMax', '650000'); await p.locator('#ldPage [data-dynote]').first().click(); await k.wait(400); await menu('people'); await k.wait(3500);
      const L = Object.values((await kept())[at] || {}), D = await p.evaluate(() => JSON.stringify(localStorage)); expect(L.includes('Keen on the garden') || /mreDiaryDraft[\s\S]*Keen on the garden/.test(D), 'the line is in one place or the other: ' + JSON.stringify(await kept()));
    }],
    // a variation's Save is in the bar at the foot, outside the page: it takes everything on it, words that are in two of its boxes included
    ['a variation', async ({ k, p, expect, kept, menu }) => {
      const A = '77777777-7777-4777-8777-777777777777', V = '88888888-8888-4888-8888-888888888888', t = new Date().toISOString(), at = `properties/${ID.P12}/variations/${V}`, tick = x => p.locator(`label:has([data-vk="${x}"])`).click(), s = K.seed();
      s.agreements = [{ id: A, property_id: ID.P12, ref: 'MRE-1', address: '12 Example Street, Testville', status: 'countersigned', config: { flat: '10000', thr: '250000', pct: '3.95', ask: '1150000', method: 'Price by negotiation', start: '2026-10-20' }, answers: {}, legal: {}, signed_at: t, created_at: t, updated_at: t }];
      s.agreement_people = [{ id: 'P1', agreement_id: A, position: 1, legal_name: 'Jo Sample', email: 'jo@example.com', signed_at: t }]; s.agreement_variations = [{ id: V, agreement_id: A, number: 1, status: 'draft', changes: {}, summary: [], created_at: t }];
      await k.signIn(s); await k.go(at, 3000); await tick('other'); await p.fill('#vOther', 'More time to reach the right buyer, and the shed stays'); await p.fill('#vReason', 'More time'); await k.wait(700); expect(Object.values((await kept())[at] || {}).includes('More time'), 'kept until he saves'); await p.click('#back'); await k.wait(3000);
      const v = (await k.db()).agreement_variations[0]; expect(v.reason === 'More time' && /shed stays/.test(v.changes.other), 'saved'); expect(!(await kept())[at], 'and nothing of it still waits: ' + JSON.stringify(await kept())); await menu(''); expect(!/Part way/.test(await k.text('#pKeep')), 'nor says so on Home: ' + await k.text('#pKeep'));
      // words in a part he has unticked don't go with it, so they stay on the device
      await k.go(at, 3000); await tick('marketing'); await p.fill('#vMktDesc', 'Two more weeks of adverts'); await tick('marketing'); await p.fill('#vReason', 'More time to sell'); await k.wait(700); await p.click('#back'); await k.wait(3000); expect((await k.db()).agreement_variations[0].reason === 'More time to sell' && JSON.stringify(Object.values((await kept())[at] || {})) === '["Two more weeks of adverts"]', 'unticked words are kept, and only those: ' + JSON.stringify(await kept()));
    }],
    // an entry (and a quick capture) sent late, once the signal is back, carries its own words: the same line typed for someone else since is not it
    ['sent late', async ({ k, p, expect, kept, val }) => {
      const LB = '55555555-5555-4555-8555-5555555555b2', A = 'people/' + ID.ARI + '/goals/' + ID.LEAD, B = 'people/' + ID.JO + '/goals/' + LB, s = K.seed(), t = new Date().toISOString(), line = 'Rang about Saturday morning', open = () => p.evaluate(() => { for (let e = document.querySelector('#ldTouchSum'); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; }), has = async () => Object.values((await kept())['people/' + ID.JO] || {}).includes(line);
      s.leads.push(Object.assign({}, s.leads[0], { id: LB, contact_id: ID.JO, place: 'Banksia Bay', created_at: t, updated_at: t })); s.lead_people.push(Object.assign({}, s.lead_people[0], { id: 'LP2', lead_id: LB, contact_id: ID.JO }));
      await k.signIn(s); await k.go(B, 2500); await k.go(A, 2500); await open(); await k.signal(false); await p.fill('#ldTouchSum', line); await k.wait(500); await p.locator('#ldPage [data-touch="call"]').first().click(); await k.wait(1200); expect((await k.kept()).length === 1 && await val('#ldTouchSum') === '', 'the call waits on the phone');
      await p.fill('#ldTouchSum', line); await k.wait(300); await p.locator('#ldPage [data-touch="letter"]').first().click(); await k.wait(1200);
      await k.go('leads/new', 1500); await p.fill('#ldNotes', line); await k.wait(600); expect(Object.values((await kept())['leads/new'] || {}).includes(line), 'a page opened with no signal keeps what he types'); await p.locator('#ldSave').click(); await k.wait(1200); expect(!(await kept())['leads/new'], 'until he saves it'); expect((await k.kept()).length === 3, 'and a letter, and a quick capture');
      // the signal comes back. The first takes its time, and the other two go once he has typed the line for the other lead
      await k.set({ mockSlowRpc: { agent_diary_add: 6000 } }); await k.signal(true); await p.evaluate(B => { history.pushState({ portal: B }, '', '/portal/' + B); dispatchEvent(new PopStateEvent('popstate', { state: { portal: B } })); }, B); await p.waitForSelector('#ldTouchSum', { state: 'attached' }); await k.wait(700); await open();
      await p.fill('#ldTouchSum', line); await k.wait(700); expect(await has() && (await k.kept()).length === 3, 'typed for the other lead, and kept: ' + (await k.kept()).length); await k.set({ mockSlowRpc: null }); await k.wait(7500);
      const d = await k.db(); expect(d.crm_communications.filter(x => JSON.stringify(x).includes(line)).length === 2 && d.leads.length === 3, 'all three went when the signal came back: ' + d.crm_communications.length + ' ' + d.leads.length); expect(await has() && await val('#ldTouchSum') === line, 'and the other lead\'s line is still kept: ' + JSON.stringify(await kept()));
    }],
    // his notes on them just changed and still going up, nothing else typed but the line: Write a note, then somewhere else before it opens
    ['a note on a slow signal', async ({ k, p, expect, kept, menu }) => {
      const at = 'people/' + ID.ARI; await k.signIn(K.seed()); await k.go(at + '/goals/' + ID.LEAD, 3000); const add = require('./add-kit.js'); await add(p, '#ppEdit'); await p.fill('#ppNotes', 'Likes a garden'); await p.locator('#ppNotes').blur(); await k.wait(1500);
      await p.evaluate(() => { document.querySelector('#ppEdit').open = false; for (let e = document.querySelector('#ldTouchSum'); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; document.querySelectorAll('#ppEdit textarea').forEach(x => { x.defaultValue = x.value; }); });
      await k.set({ mockSlowRpc: { agent_person_keep: 2000, agent_person_keep_done: 2000 } }); await p.fill('#ldTouchSum', 'Keen on the garden'); await k.wait(100); await p.locator('#ldPage [data-dynote]').first().click(); await k.wait(300); await menu('people'); await k.wait(3500);
      const D = await p.evaluate(() => JSON.stringify(localStorage)); expect(Object.values((await kept())[at] || {}).includes('Keen on the garden') || /mreDiaryDraft[\s\S]*Keen on the garden/.test(D), 'the line is in one place or the other: ' + JSON.stringify(await kept()));
    }],
    // a browser with no store of its own lets go of the line only when it has sent: by then he may have typed on
    ['typed on', async ({ k, p, expect, val }) => {
      await p.addInitScript(() => { Object.defineProperty(window, 'indexedDB', { configurable: true, get() { throw new Error('blocked'); } }); }); await k.signIn(K.seed()); await k.go('people/' + ID.ARI + '/goals/' + ID.LEAD, 3000); await p.evaluate(() => { for (let e = document.querySelector('#ldTouchSum'); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; });
      await k.set({ mockSlowRpc: { agent_diary_add: 2000 } }); await p.fill('#ldTouchSum', 'Rang about Saturday'); await p.locator('#ldPage [data-touch="call"]').first().click(); await k.wait(400); await p.fill('#ldTouchSum', 'Ask for the report too'); await k.wait(4500);
      expect((await k.db()).crm_communications.filter(x => JSON.stringify(x).includes('Rang about Saturday')).length === 1, 'the call is logged'); expect(await val('#ldTouchSum') === 'Ask for the report too', 'and what he typed since is still there: ' + await val('#ldTouchSum'));
    }],
    // Carry on, with half a price range waiting and the letter changed on another device: each stays by its own box
    ['two things on an appraisal', async ({ k, p, expect, menu }) => {
      await k.signIn(K.seed()); await k.go('', 800); const id = (await k.rpc('agent_appraisal_create', { p_property: ID.P14, p_address: null, p_kind: 'standard' })).data.appraisal_id, at = `appraisals/${id}/setup`, av = async () => (await k.db()).appraisal_views.find(x => x.id === id);
      await k.go(at, 2500); await p.fill('#apsLo0', '520000'); await p.locator('#apsLo0').blur(); await k.wait(1200); const r = await av(); await k.rpc('agent_appraisal_keep', { p_id: id, p_seen: r.updated_at, p_setup: Object.assign({}, r.setup, { note: 'From the laptop.' }) });
      await p.fill('#apsNote', 'From the phone.'); await k.wait(2500); expect(await p.locator('.kp-clash').count() === 1, 'two letters: ' + await k.text('#pKeepLine')); await menu(''); await k.wait(800); await p.locator('#pKeep .rowgo').first().click(); await k.wait(3000); const by = await p.evaluate(() => { const c = document.querySelector('.kp-clash'), n = document.querySelector('#apsNote'); return !!c && !!n && n.parentElement === c.parentElement && !!(n.compareDocumentPosition(c) & 4); }); expect(by, 'the letter\'s two versions are under the letter');
    }],
    // a real tap, or a key, on the page he is leaving while the next one waits for a slow save: the next page still opens, and nothing typed goes nowhere
    ['a tap while it waits', async ({ k, p, expect }) => {
      await k.signIn(K.seed()); await k.go('', 800); const id = (await k.rpc('agent_appraisal_create', { p_property: ID.P14, p_address: null, p_kind: 'standard' })).data.appraisal_id; await k.go(`appraisals/${id}/setup`, 2500); await k.set({ mockSlowRpc: { agent_appraisal_keep: 2000 } });
      await p.click('#apsNote'); await p.keyboard.press('Control+End'); await p.keyboard.type(' Morning sun.'); const at = await p.locator('#apsNote').boundingBox(); await p.click('#pNav a[data-plink="people"]'); await k.wait(300); await p.mouse.click(at.x + 40, at.y + 20); await p.keyboard.type('Nowhere'); await k.wait(3500);
      const note = (await k.db()).appraisal_views.find(x => x.id === id).setup.note; expect(await k.where() === 'people' && !(await p.locator('#apsPage').count()), 'People is open: ' + await k.where() + ', ' + await k.text('#main h1')); expect(/Morning sun\.$/.test(note || ''), 'and what he typed before he left is saved: ' + String(note).slice(-30)); expect(!(await p.evaluate(() => document.getElementById('main').inert)), 'and can be used');
    }],
    ['a tap while the Diary waits', async ({ k, p, expect, kept }) => {
      const at = 'people/' + ID.ARI; await k.signIn(K.seed()); await k.go(at + '/goals/' + ID.LEAD, 3000); await require('./add-kit.js')(p, '#ppEdit'); await p.evaluate(() => { for (let e = document.querySelector('#ldTouchSum'); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; });
      await k.set({ mockSlowRpc: { agent_person_keep: 2000 } }); await p.fill('#ppMax', '650000'); await p.click('#ldTouchSum'); await p.keyboard.type('Keen on the garden'); await p.locator('#ldPage [data-dynote]').first().click(); await k.wait(300); await p.mouse.click(200, 400); await p.keyboard.type('x'); await k.wait(3500);
      expect(/^diary\/new/.test(await k.where()) && await p.locator('#dyWords').count() === 1 && await p.inputValue('#dyWords') === 'Keen on the garden', 'the Diary opens with the line: ' + await k.where()); expect(!Object.values((await kept())[at] || {}).includes('Keen on the garden'), 'and it is not left behind: ' + JSON.stringify(await kept()));
    }],
    // the wait is over and the next page is still reading: the one he left has gone, so nothing can be typed into it
    ['the page he left', async ({ k, p, expect }) => {
      await k.signIn(K.seed()); await k.go('', 800); const id = await setup(k), at = `appraisals/${id}/setup`; await k.go(at, 2500); await k.set({ mockSlowRpc: { agent_appraisal_keep: 500 }, mockReadDelay: 'record_shelf:3000' });
      const left = async to => { await p.click('#apsNote'); await p.keyboard.press('Control+End'); await p.keyboard.type(' Morning sun.'); const box = await p.locator('#apsNote').boundingBox(); await goTo(p, to); await k.wait(1300); await p.mouse.click(box.x + 40, box.y + 20); await p.keyboard.type('Nowhere');
        expect(!(await p.locator('#apsPage').count()) && /Loading/.test(await k.text('#main')), to.split('/').pop() + ': the page he left has gone: ' + (await k.text('#main')).slice(0, 80)); await k.set({ mockReadDelay: null }); await p.waitForSelector('#main h1', { timeout: 15000 }); await k.wait(500); expect(!(await p.locator('#main .loading').count()) && !(await shut(p)), to.split('/').pop() + ' opens, and can be used'); };
      await left('properties/' + ID.P14); expect(/Morning sun\.$/.test((await k.db()).appraisal_views.find(x => x.id === id).setup.note), 'what he typed first is saved'); await k.go(at, 2500); await k.set({ mockReadDelay: 'record_shelf:3000' }); await left(`appraisals/${id}/sections`);
    }],
    // Sign out while the next page waits, or reads: the sign-in page can be used, and nothing draws over it
    ['signed out while it waits', async ({ k, p, expect }) => {
      await k.signIn(K.seed()); await k.go('', 800); const id = await setup(k), login = () => p.locator('#main #loginEmail').count(); await k.go(`appraisals/${id}/setup`, 2500); await k.set({ mockSlowRpc: { agent_appraisal_keep: 2400 } });
      await p.click('#apsNote'); await p.keyboard.type('Sun. '); await p.click('#pNav a[data-plink="people"]'); await k.wait(300); await p.evaluate(() => document.getElementById('signOut').click()); await k.wait(1200); if (await login()) expect(!(await shut(p)), 'the sign-in page can be used straight away'); await k.wait(4500);
      expect(await login() === 1 && !(await shut(p)), 'People never draws over the sign-in page: ' + (await k.text('#main')).slice(0, 80));
    }],
    ['signed out while it reads', async ({ k, p, expect }) => {
      await k.signIn(K.seed()); await k.go('people', 1500); await k.set({ mockReadDelay: 'record_shelf:3000' }); await goTo(p, P); await k.wait(300); await p.evaluate(() => document.getElementById('signOut').click()); await k.wait(7000); expect(await p.locator('#main #loginEmail').count() === 1, 'the property file never draws over the sign-in page: ' + (await k.text('#main')).slice(0, 80));
    }],
    // Search opened, or another page tapped, while the next page waits
    ['search while it waits', async ({ k, p, expect }) => {
      await k.signIn(K.seed()); await k.go('', 800); const id = await setup(k), at = `appraisals/${id}/setup`; await k.go(at, 2500); await k.set({ mockSlowRpc: { agent_appraisal_keep: 1800 } }); const leave = async t => { await p.click('#apsNote'); await p.keyboard.type(t); await p.click('#pNav a[data-plink="people"]'); await k.wait(200); };
      await leave('Sun. '); await p.click('#hdrFind'); await p.waitForSelector('#srQ2'); await k.wait(3500); const has = await p.evaluate(() => document.activeElement.id); expect(await shut(p) && has === 'srQ2', 'People opens under Search, and doesn\'t take the cursor: ' + has); await p.click('[data-srdone]'); await k.wait(500); expect(!(await shut(p)) && await k.where() === 'people' && await p.locator('#main h1').count() > 0, 'and can be used once Search is closed: ' + await k.where());
      await goTo(p, at); await k.wait(2500); await leave('Rain. '); await p.click('#hdrFind'); await p.waitForSelector('#srQ2'); await p.click('[data-srdone]'); await k.wait(300); expect(await shut(p) && await p.locator('#apsPage').count() === 1, 'Search closed again while it still waits: the page he left stays shut'); await k.wait(3000); expect(!(await shut(p)), 'until People opens');
    }],
    ['a second tap while it waits', async ({ k, p, expect, asked }) => {
      await k.signIn(K.seed()); const at = 'people/' + ID.ARI; await k.go(at + '/goals/' + ID.LEAD, 3000); await require('./add-kit.js')(p, '#ppEdit'); await p.evaluate(() => { for (let e = document.querySelector('#ldTouchSum'); e; e = e.parentElement) if (e.tagName === 'DETAILS') e.open = true; });
      await k.set({ mockSlowRpc: { agent_person_keep: 2000 } }); asked.length = 0; await p.fill('#ppMax', '650000'); await p.click('#ldTouchSum'); await p.keyboard.type('Keen on the garden'); await p.click('#pNav a[data-plink="appraisals"]'); await k.wait(300); await p.click('#pNav a[data-plink="properties"]'); await k.wait(4000);
      expect(!asked.length && await k.where() === 'properties', 'nothing is asked, and it opens: ' + asked.join() + ' ' + await k.where()); expect(/Keen on the garden/.test(await p.evaluate(() => JSON.stringify(localStorage))), 'and the line is kept');
    }],
    // typed on a blank page, then a file on record chosen: his words go with that home, kept there, and never wait on the blank page for another home
    ['a file chosen for the questions', async ({ k, p, expect, kept, val, menu }) => {
      const blank = 'processes/appraisal', at = `properties/${ID.P12}/appraisal/new`, s = K.seed(); await k.signIn(s); await k.go(blank, 2000);
      await p.fill('#plAddr', '12 Example Street'); await p.fill('#plCName', 'Rob Typedname'); await p.fill('#plMkt', 'My own plan'); await p.fill('#plNote', 'Lovely to meet you both'); await k.wait(700); const pick = () => p.locator(`[data-pl-prop="${ID.P12}"]`).click();
      await k.set({ mockFailTable: 'property_people' }); await pick(); await k.wait(900); expect(await k.where() === blank && await val('#plNote') === 'Lovely to meet you both' && /Not opened/.test(await k.text('#main')) && !!(await kept())[blank], 'the file didn\'t open: he is still here, and so are his words: ' + await k.where() + ' ' + JSON.stringify(await kept()));
      await k.set({ mockFailTable: null }); await pick(); await k.wait(1800); const now = await kept(); expect(await k.where() === at && await val('#plNote') === 'Lovely to meet you both' && await val('#plMkt') === 'My own plan', 'carried over: ' + await k.where()); expect(!now[blank], 'nothing waits on the blank page: ' + JSON.stringify(now[blank])); expect(/Lovely to meet you both/.test(JSON.stringify(now[at])) && /My own plan/.test(JSON.stringify(now[at])), 'and what was carried is kept under this home before he types again: ' + JSON.stringify(now[at]));
      // away and back, then another home
      await menu('people'); await k.go(at, 2500); expect(await val('#plNote') === 'Lovely to meet you both', 'still there when he comes back'); await k.go(blank, 2500); const boxes = await p.$$eval('#main input:not([type=radio]):not([type=checkbox]), #main textarea', l => l.map(x => x.value).join('')); expect(!boxes && !(await p.locator('.kp-cut').count()), 'a blank page for another home is blank: ' + boxes);
      // the same file again, with other words: neither lot is lost, and the new ones are still there after he leaves
      await p.fill('#plAddr', '12 Example Street'); await p.fill('#plNote', 'A second note'); await p.fill('#plMkt', 'Another plan'); await k.wait(600); await pick(); await k.wait(1800); const both = 'Lovely to meet you both\n\nA second note'; expect(await val('#plNote') === both, 'a note keeps both: ' + await val('#plNote')); expect(await val('#plMkt') === 'Another plan' && /My own plan/.test(await k.text('[data-plalso]')), 'another box takes the new words, with the older under it: ' + await val('#plMkt'));
      await k.wait(600); await menu('people'); await k.go(at, 2500); expect(await val('#plNote') === both && await val('#plMkt') === 'Another plan', 'and they are there when he comes back: ' + await val('#plNote') + ' ' + await val('#plMkt'));
    }],
    // a sale method, and the words with it, back after a reload: the file takes them, and the blank page has nothing left
    ['a file chosen after a reload', async ({ k, p, expect, kept, val }) => {
      const blank = 'processes/appraisal'; await k.signIn(K.seed()); await k.go(blank, 2000); await p.fill('#plAddr', '12 Example Street'); await p.fill('#plNote', 'Lovely to meet you both'); await p.selectOption('#plMethod', 'Auction'); await k.wait(700); await k.go(blank, 3000); expect(/Auction/.test(JSON.stringify((await kept())[blank])), 'kept: ' + JSON.stringify(await kept()));
      await p.locator(`[data-pl-prop="${ID.P12}"]`).click(); await k.wait(2000); expect(await val('#plMethod') === 'Auction' && await val('#plNote') === 'Lovely to meet you both', 'both come with him: ' + await val('#plMethod') + ', ' + await val('#plNote')); expect(!(await kept())[blank], 'nothing waits on the blank page: ' + JSON.stringify((await kept())[blank]));
      // a slow file, and he goes somewhere else: it never opens over that page, and his words wait where he typed them
      await k.go(blank, 2000); await p.fill('#plAddr', '12 Example Street'); await p.fill('#plNote', 'For later'); await k.wait(600); await k.set({ mockReadDelay: 'property_people:2500' }); await p.locator(`[data-pl-prop="${ID.P12}"]`).click(); await k.wait(300); await goTo(p, 'people'); await k.wait(4500);
      expect(await k.where() === 'people' && !(await p.locator('#plNote').count()) && /For later/.test(JSON.stringify((await kept())[blank])), 'he stays where he went: ' + await k.where() + ' ' + JSON.stringify(await kept())); await k.set({ mockReadDelay: null });
    }],
    ['an agreement\'s file after a reload', async ({ k, p, expect, val }) => {
      const store = () => p.evaluate(() => JSON.stringify(Object.keys(localStorage).filter(x => /mre-keep/.test(x)).map(x => [x.replace(/^.*?:.*?:/, ''), JSON.parse(localStorage.getItem(x)).v]))), at = `properties/${ID.P12}/agreement/new`, pick = () => p.locator(`[data-t-prop="${ID.P12}"]`).first();
      await k.signIn(K.seed()); await k.go('processes/agreement', 2500); await p.fill('#tAddr', '12 Example Street'); await p.fill('#t_title', 'OT99/1'); await k.wait(700); await k.go('processes/agreement', 3000); expect(await val('#t_title') === 'OT99/1', 'back after a reload: ' + await val('#t_title')); await p.fill('#tAddr', '12 Example Street,'); await k.wait(300);
      // two taps while it is slow
      await k.set({ mockReadDelay: 'property_people:1500' }); await pick().click(); await k.wait(300); await pick().click(); await k.wait(4500); await k.set({ mockReadDelay: null }); expect(await k.where() === at && await val('#t_title') === 'OT99/1', 'the file has them: ' + await k.where() + ' ' + await val('#t_title')); const now = await store(); expect(new RegExp('new-' + ID.P12 + '[^\\]]*OT99').test(now) && !/agl:new-"/.test(now), 'kept under that home, and nowhere else: ' + now);
    }],
    // a slow file, and another home's agreement opened while it comes: the first never opens over it, nor takes its people
    ['a slow file for the agreement', async ({ k, p, expect }) => {
      const s = K.seed(); s.property_people.push({ id: 'PP9', property_id: ID.P14, legal_name: 'Second Homeowner', email: 'second@example.com', role: 'owner', position: 1 }); await k.signIn(s); await k.go('processes/agreement', 2500); await p.fill('#tAddr', '12 Example Street'); await p.fill('#t_title', 'OT99/1'); await k.wait(700); await k.set({ mockReadDelay: 'property_documents:6000' });
      await p.locator(`[data-t-prop="${ID.P12}"]`).click(); await k.wait(300); await k.set({ mockReadDelay: null }); await p.click('#tLeave'); await k.wait(900); await goTo(p, `properties/${ID.P14}/agreement/new`); await p.waitForFunction(() => (document.querySelector('[data-pk="legal_name"]') || {}).value === 'Second Homeowner'); await k.wait(6500); const now = await p.evaluate(() => JSON.stringify(localStorage)), who = await p.$$eval('[data-pk="legal_name"]', l => l.map(x => x.value).join());
      expect(await k.where() === `properties/${ID.P14}/agreement/new` && who === 'Second Homeowner', 'the second home\'s agreement stays: ' + await k.where() + ' ' + who); expect(!new RegExp('agl:new-' + ID.P12).test(now), 'nothing is kept under the first home');
    }],
    ['a file chosen for the agreement', async ({ k, p, expect, val }) => {
      const store = () => p.evaluate(() => JSON.stringify(Object.keys(localStorage).filter(x => /mre-keep/.test(x)).map(x => [x.replace(/^.*?:.*?:/, ''), JSON.parse(localStorage.getItem(x)).v]))), at = `properties/${ID.P12}/agreement/new`; await k.signIn(K.seed()); await k.go('processes/agreement', 2500);
      await p.fill('#tAddr', '12 Example Street'); await p.fill('[data-pk="legal_name"]', 'Rob Typedname'); await p.fill('#t_title', 'OT99/1'); await k.wait(700); await p.locator(`[data-t-prop="${ID.P12}"]`).click(); await k.wait(2200); const now = await store(); expect(await k.where() === at && await val('#t_title') === 'OT99/1', 'carried over: ' + await k.where() + ' ' + await val('#t_title')); expect(!/processes\/agreement|agl:new-"/.test(now) && !/Rob Typedname/.test(now), 'nothing waits on the blank page: ' + now); expect(/OT99\/1/.test(now), 'and what was carried is kept under this home: ' + now);
      await k.go('processes/agreement', 2500); expect(!(await val('#tAddr')) && !(await val('[data-pk="legal_name"]')) && !(await val('#t_title')), 'a blank page for another home is blank: ' + await val('#tAddr')); await k.go(at, 2500); expect(await val('#t_title') === 'OT99/1', 'and this home still has its own: ' + await val('#t_title'));
    }],
    ['a file chosen for a check', async ({ k, p, expect, kept, val }) => {
      const blank = 'processes/inspection'; await k.signIn(K.seed()); await k.go(blank, 2000); await p.fill('#insAddr', '12 Example'); await k.wait(700); await k.set({ mockFailRpc: 'agent_inspection_start' }); await p.locator(`[data-insp-prop="${ID.P12}"]`).click(); await k.wait(700); expect(!!(await kept())[blank], 'it didn\'t start: what he typed is kept');
      await k.set({ mockFailRpc: null }); await p.locator(`[data-insp-prop="${ID.P12}"]`).click(); await k.wait(2500); expect(/\/inspection\//.test(await k.where()) && !(await kept())[blank], 'started, and nothing waits on the blank page: ' + JSON.stringify(await kept())); await k.go(blank, 2000); expect(!(await val('#insAddr')), 'which is blank next time: ' + await val('#insAddr'));
    }],
    // the First visit keeps everything on the phone itself: nothing he has added there is "part way through"
    ['a first visit', async ({ k, p, expect, kept, menu }) => {
      await k.signIn(K.seed()); await k.go('processes/first-visit', 2000); await p.fill('#fvAddr', '99 Madeup Street, Testville'); await k.wait(600); await p.click('#fvStartAddr'); await k.wait(2500); const at = (await k.where()).replace(/\/(who|rooms|property)$/, '');
      await k.go(at + '/rooms', 2000); await p.click('#fvAddRoom'); await p.fill('#fvOtherRoom', 'Boat shed'); await k.wait(600); await p.click('#fvOtherAdd'); await k.wait(1500); expect(/Boat shed/.test(await k.text('#main')), 'the room');
      await k.go(at + '/property', 2000); await p.evaluate(() => { document.querySelectorAll('#main details').forEach(d => { d.open = true; }); }); const own = p.locator('[data-fvfact] [data-fvown-in]:visible').first(); await own.fill('Made up villa'); await k.wait(600); await own.locator('xpath=ancestor::*[contains(@class,"fv-own")][1]').locator('[data-fvown]').click(); await k.wait(2500);
      await menu(''); await k.wait(500); expect(!Object.keys(await kept()).length && !/Part way/.test(await k.text('#pKeep')), 'nothing waits: ' + JSON.stringify(await kept()));
    }]];
  for (const l of [parts.slice(0, 4), parts.slice(4, 9), parts.slice(9, 14), parts.slice(14, 18), parts.slice(18, 22), parts.slice(22, 26), parts.slice(26, 30), parts.slice(30, 34), parts.slice(34, 38), parts.slice(38, 42), parts.slice(42)]) await Promise.all(l.map(x => part(x[0], x[1])));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
