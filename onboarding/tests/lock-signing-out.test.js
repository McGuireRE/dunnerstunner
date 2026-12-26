// The lock (100, SECURITY-PLAN.md part A): while someone signs on Tim's device it waits, and covers as soon as that page is left if 20 minutes have
// gone (the portal and packages); a page he only has open covers as any other. Five wrong PINs in a row, counted across reloads, sign out this
// device only, and nothing waiting on it is lost: inspection answers, a kept capture and its photo all send after the next sign-in. A forgotten PIN the
// same way. With no signal the sign-in still leaves the device. What was on its way when it covered carries on. The Saturday sales update runs behind the cover, by its own instructions. Invented sample data only.
require('./portal-security-rig.js')(async (S, step) => {
  const { out, expect, wait, mk, PB, ON, pane, pin, pass, ls } = S;
  const gone = p => S.until(p, () => !document.querySelector('#lkCover'));
  const drawOn = async (p, sel) => { await p.locator(sel).first().scrollIntoViewIfNeeded(); const b = await p.locator(sel).first().boundingBox(); await p.mouse.move(b.x + 20, b.y + 25); await p.mouse.down(); await p.mouse.move(b.x + 110, b.y + 55, { steps: 6 }); await p.mouse.up(); };
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
  const idb = (p, db, store) => p.evaluate(([db, store]) => new Promise(res => { const r = indexedDB.open(db); r.onsuccess = () => { const d = r.result; if (![...d.objectStoreNames].includes(store)) { d.close(); return res(-1); } const q = d.transaction(store).objectStore(store).getAll(); q.onsuccess = () => { d.close(); res(q.result.length); }; }; r.onerror = () => res(-1); }), [db, store]);

  await step('1 in person, portal', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await S.lockSet(p); await p.click('#pStart [data-step="homeAgree"] a'); await S.until(p, () => document.querySelector('#tAddr')); await p.fill('#tAddr', '9 Sample Rise, Dunedin');
    const other = await ctx.newPage(); await other.goto(PB); await wait(other, 900); expect(!(await pane(other)), '1: another tab, open'); await p.bringToFront();
    await pass(p, 25); expect(!(await pane(p)) && !!(await p.$('.ttabs')), '1: the appointment: 25 minutes on, not covered'); await wait(other, 300); expect((await pane(other)) === 'pin', '1: his other tab is'); await p.mouse.click(5, 300); await pass(p, 1); expect(!(await pane(p)), '1: a touch while they are there changes nothing');
    await S.set(p, { watchLeaks: '1' }); await p.click('#back'); await S.until(p, () => document.querySelector('#lkCover')); await wait(p, 900); const lk = await p.evaluate(() => window.__leaks.filter(x => !/9 Sample/.test(x))); expect((await pane(p)) === 'pin' && !lk.length, '1: left: covered before the next page is drawn: ' + JSON.stringify(lk.slice(0, 2)));
    await S.set(p, { watchLeaks: null }); await pin(p, '482615'); expect(await gone(p) && await gone(other), '1: one PIN opens both');
    // under 20 minutes: leaving covers nothing
    await p.goto(PB); await wait(p, 800); await p.click('#pStart [data-step="homeAgree"] a'); await S.until(p, () => document.querySelector('#tAddr')); await p.fill('#tAddr', '10 Sample Rise, Dunedin'); await pass(p, 10); await p.click('#back'); await wait(p, 900); expect(!(await pane(p)), '1: left after 10 minutes: no cover');
    // a form waiting for a vendor's signature: only open, it covers; drawn on, it waits, and covers when left
    await p.goto(PB + 'properties/P1/forms/F3'); await wait(p, 1000); expect(!!(await p.$('#main canvas[id^="fpad_"]')), '1: the form has a vendor\'s pad'); await pass(p, 21); expect((await pane(p)) === 'pin', '1: a page he only has open covers'); await pin(p, '482615'); await gone(p);
    await drawOn(p, '#main canvas[id^="fpad_"]'); await pass(p, 21); expect(!(await pane(p)) && !!(await p.$('#main .sig-wrap .unsaved')), '1: a vendor has drawn on it: it waits'); await p.click('#pExit'); expect(await S.until(p, () => document.querySelector('#lkCover')), '1: Stop signing here: covered'); await ctx.close();
  });

  await step('2 in person, packages', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(ON); await wait(p, 900); await S.lockSet(p); await p.click('#homeAgree'); await S.until(p, () => document.querySelector('.ttabs')); await pass(p, 25); expect(!(await pane(p)), '2: packages: the appointment waits'); await p.fill('#tAddr', '9 Sample Rise, Dunedin'); await p.click('#back'); expect(await S.until(p, () => document.querySelector('#lkCover')), '2: left: covered'); await pin(p, '482615'); await gone(p); await wait(p, 400);
    // (journey page: anyone may be reading it on his device)
    await p.goto(ON); await wait(p, 900); await p.click('#homeNeeds a'); await wait(p, 900); await pass(p, 21); expect((await pane(p)) === 'pin', '2: his dashboard covers'); await pin(p, '482615'); await gone(p);
    // a form drawn on, left, and opened again with nothing drawn: only open, so it covers. A signed agreement opened to read: the same
    const file = async () => { await p.goto(ON + '#'); await p.reload(); await wait(p, 900); await p.click('#homeDash2, #homeDash'); await wait(p, 700); await p.click('tr[data-prop="P1"]'); await S.until(p, () => document.querySelector('[data-fopen="F3"]')); }, PADS = '#main canvas[id^="fpad_"]';
    const form = async () => { await p.click('[data-fopen="F3"]'); await S.until(p, s => document.querySelector(s), PADS); await wait(p, 300); };
    await p.evaluate(db => localStorage.setItem('mockdb', JSON.stringify(Object.assign(JSON.parse(localStorage.getItem('mockdb')), db))), { property_inspections: [] }); await file(); await form(); await drawOn(p, PADS); await pass(p, 21); expect(!(await pane(p)) && !!(await p.$(PADS)), '2: a vendor has drawn on a form: it waits'); await p.mouse.click(5, 300);
    await p.locator('.brand img:visible').first().click(); expect(await S.until(p, () => document.querySelector('#lkCover')), '2: left: covered'); await pin(p, '482615'); await gone(p); await wait(p, 600); await p.click('#homeDash2, #homeDash'); await wait(p, 700); await p.click('tr[data-prop="P1"]'); await S.until(p, () => document.querySelector('[data-fopen="F3"]')); await form(); await pass(p, 21); expect((await pane(p)) === 'pin', '2: opened again with nothing drawn: covers'); await pin(p, '482615'); await gone(p);
    await file(); await p.click('[data-agopen="A1"]'); await S.until(p, () => document.querySelector('#editAg')); await p.click('#editAg'); await S.until(p, () => document.querySelector('.ttabs')); await wait(p, 300); expect(/Review only/.test(await S.text(p, '#main .agent-flag')), '2: the signed agreement, to read'); await pass(p, 21); expect((await pane(p)) === 'pin', '2: covers: nobody is signing'); await ctx.close();
  });

  await step('3 five wrong tries', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p, { also: { mockAuthEvents: '1' } }); await p.goto(PB); await wait(p, 900); await S.lockSet(p);
    // answers, a capture and its photo, all waiting with no signal
    await S.set(p, { fakeOffline: '1', mockOffline: '1' }); await p.goto(PB + 'leads/new'); await S.until(p, () => document.querySelector('#ldPlace')); await wait(p, 500); await p.fill('#ldPlace', '21 Sample Signal Street, Dunedin'); await p.fill('#ldNotes', 'Waiting sample'); await p.setInputFiles('#ldShot', { name: 'sample.png', mimeType: 'image/png', buffer: png }); await p.click('#ldSave'); await wait(p, 1500);
    await S.set(p, { fakeOffline: null, mockOffline: null, 'inspQ:I1': { row: JSON.parse(await ls(p, 'mockdb')).property_inspections[0], pending: { facts: {}, decl: { dux: { a: 'no', d: '' } }, notes: {}, t: { 'd:dux': new Date().toISOString() } } } });
    const caps0 = await idb(p, 'mre-capture', 'captures'), ph0 = await idb(p, 'mre-repo', 'queue').catch(() => -1); out.kept0 = [caps0, ph0]; expect(caps0 === 1 && ph0 === 1, '3: a capture and its photo are kept: ' + [caps0, ph0]);
    const other = await ctx.newPage(); await S.set(p, { fakeOffline: '1', mockOffline: '1' }); await other.goto(PB); await wait(other, 900);
    await pass(p, 21); expect((await pane(p)) === 'pin', '3: covered'); for (let i = 0; i < 2; i++) { await pin(p, '111111'); await S.until(p, n => new RegExp((5 - n) + ' tries left').test(document.querySelector('#lkCover').textContent), i + 1); } expect(/3 tries left/.test(await S.text(p, '#lkCover .lk-msg')), '3: said how many are left: ' + await S.text(p, '#lkCover .lk-msg'));
    await p.reload(); await S.until(p, () => document.querySelector('#lkCover')); for (let i = 2; i < 4; i++) { await pin(p, '111111'); await S.until(p, n => new RegExp((5 - n) + ' (try|tries) left').test(document.querySelector('#lkCover').textContent), i + 1); } expect(/1 try left/.test(await S.text(p, '#lkCover .lk-msg')), '3: counted across a reload');
    await S.set(p, { fakeOffline: null, mockOffline: null, inspOpen: 'I1:1' }); await pin(p, '111111'); expect(await S.until(p, () => document.querySelector('#loginEmail') && !document.querySelector('#lkCover'), null, 9000), '3: the fifth: the sign-in page');
    expect(/five wrong PIN tries/.test(await S.text(p, '#loginWhy')), '3: and it says why: ' + await S.text(p, '#loginWhy')); out.scopes = await ls(p, 'signOutLog'); expect(out.scopes === '["local"]' && (await ls(p, 'mocksession')) == null, '3: this device only: ' + out.scopes);
    expect((await ls(p, 'inspQ:I1')) != null && (await ls(p, 'inspOpen')) === 'I1:1' && (await idb(p, 'mre-capture', 'captures')) === caps0 && (await idb(p, 'mre-repo', 'queue').catch(() => -1)) === ph0, '3: the answers, the open inspection, the capture and its photo are all still here: ' + JSON.stringify([await ls(p, 'inspQ:I1'), await ls(p, 'inspOpen'), await idb(p, 'mre-capture', 'captures'), await idb(p, 'mre-repo', 'queue')]).slice(-200)); expect(!(await p.evaluate(() => Object.keys(localStorage).filter(k => /^mreLock/.test(k)).length)), '3: the lock\'s settings are gone');
    expect(await S.until(other, () => document.querySelector('#loginEmail')), '3: his other tab goes to the sign-in page too'); await other.close();
    // the next sign-in: offered a new lock, and what waited goes
    await S.set(p, { mocksession: { user: { id: 'agent-1', email: S.AGENT } }, mockLockOffer: '1' }); await p.evaluate(() => sessionStorage.clear()); await p.goto(PB); await S.until(p, () => document.querySelector('#lkCover')); expect((await pane(p)) === 'first', '3: signed in again: a new PIN is offered'); await p.click('[data-lk="later"]'); await wait(p, 2500);
    const d = await S.db(p); expect((d.leads || []).some(l => l.notes === 'Waiting sample') && d.property_inspections[0].declaration.dux && d.property_inspections[0].declaration.dux.a === 'no', '3: the capture and the answer have sent'); await ctx.close();
  });

  await step('4 forgotten, and no signal', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB + 'properties'); await wait(p, 900); await S.lockSet(p); await S.set(p, { 'inspQ:I1': { row: {}, pending: { facts: {}, decl: { dux: { a: 'no', d: '' } }, notes: {}, t: {} } }, fakeOffline: null, mockOffline: '1' });
    await pass(p, 21); await p.click('[data-lk="forgot"]'); expect(/still waiting on this device stay here/.test(await S.text(p, '#lkPane')), '4: says what stays'); await p.click('[data-lk="pinback"]'); expect((await pane(p)) === 'pin', '4: and Back'); await p.click('[data-lk="forgot"]'); await p.click('[data-lk="forgotgo"]');
    expect(await S.until(p, () => document.querySelector('#loginEmail') && !document.querySelector('#lkCover'), null, 9000) && (await ls(p, 'mocksession')) == null, '4: signed out, though the server never answered'); expect((await ls(p, 'inspQ:I1')) != null && /choose a new PIN/.test(await S.text(p, '#loginWhy')) && /properties/.test(await ls(p, 'portalReturn') || p.url()), '4: kept, said, and the page he was on is remembered'); await ctx.close();
    // five wrong with no signal, on packages (no offline copy to load again): the sign-in page is drawn there and then
    const c2 = await mk(), q = await c2.newPage(); await S.signIn(q); await q.goto(ON); await wait(q, 900); await S.lockSet(q); await S.set(q, { fakeOffline: '1', mockOffline: '1', mreLockFails: '4' }); await pass(q, 21); await pin(q, '111111');
    expect(await S.until(q, () => document.querySelector('#loginEmail') && !document.querySelector('#lkCover'), null, 9000) && (await ls(q, 'mocksession')) == null && !(await q.$('.home-tiles')), '4: five wrong with no signal: signed out on the device, nothing of his left on the page');
    // closed in the middle of being signed out: opening again finishes it
    await S.set(q, { fakeOffline: null, mockOffline: null, mocksession: { user: { id: 'agent-1', email: S.AGENT } } }); await q.reload(); await wait(q, 900); await S.lockSet(q); await S.set(q, { mreLockFails: '5', mreLockAt: '0' }); await q.reload(); expect(await S.until(q, () => document.querySelector('#loginEmail') && !document.querySelector('#lkCover'), null, 9000), '4: five on record and still signed in: signed out on opening'); await c2.close();
  });

  await step('5 work carries on', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await S.lockSet(p); await S.set(p, { mockOffline: '1', 'inspQ:I1': { row: JSON.parse(await ls(p, 'mockdb')).property_inspections[0], pending: { facts: {}, decl: { dux: { a: 'no', d: '' } }, notes: {}, t: { 'd:dux': new Date().toISOString() } } } });
    await pass(p, 21); expect(!!(await pane(p)), '5: covered'); await p.evaluate(() => { localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); }); await wait(p, 1500); const d = await S.db(p); expect(d.property_inspections[0].declaration.dux && d.property_inspections[0].declaration.dux.a === 'no' && !!(await pane(p)), '5: what waited is sent while the page is covered'); await ctx.close();
  });

  // ── 6. the Saturday sales update, with its own words from SALES-UPDATE-RUN.md: a cover doesn't stop it, a code being due does, with its own message ──
  await step('6 sales update', async () => {
    const md = require('fs').readFileSync(require('path').join(__dirname, '..', 'SALES-UPDATE-RUN.md'), 'utf8'), part = n => new RegExp('\\n' + n + '\\n```js\\n([\\s\\S]*?)```').exec(md)[1];
    // run as the browser tool runs it: the last line's value is the answer
    const go = (p, n) => p.evaluate(src => { const L = src.trim().split('\n'), i = L.pop(), k = i.lastIndexOf('; '); return new (Object.getPrototypeOf(async () => { }).constructor)(L.join('\n') + '\n' + i.slice(0, k + 1) + ' return ' + i.slice(k + 1))(); }, part(n).replace('\nJSON', ' JSON'));
    const exp = { expires_at: Math.floor(Date.now() / 1000) + 9e6 }, ctx = await mk(), p = await ctx.newPage(); await S.signIn(p, { session: exp }); await p.goto(PB + 'appraisals/sales'); await wait(p, 900); await S.lockSet(p); await pass(p, 25); expect(!!(await pane(p)), '6: covered');
    out.client = await go(p, 'PORTAL CLIENT'); out.start = await go(p, 'START'); expect(out.client === 'ready true' && /"err":null,"id":/.test(out.start) && !!(await pane(p)), '6: the run starts behind the cover: ' + out.client + ' ' + out.start); expect((await p.evaluate(async () => (await __c.rpc('agent_sales_run_fail', { p_id: __run.id, p_why: 'sample' })).error)) == null, '6: and records its end');
    const f = S.factors(), T = f.map(({ code, ...x }) => x); await S.signIn(p, { session: Object.assign({ aal: 'aal1', user: { id: 'agent-1', email: S.AGENT, factors: T } }, exp), also: { mockFactors: f } }); await p.goto(PB + 'appraisals/sales'); await S.until(p, () => document.querySelector('#codePage'));
    out.dueClient = await go(p, 'PORTAL CLIENT'); out.due = await go(p, 'START'); expect(out.dueClient === 'ready true' && /Agent only/.test(out.due) && /"Agent only" after `ready true`/.test(md), '6: a code is due: said as SALES-UPDATE-RUN.md has it: ' + out.due); await ctx.close();
  });
});
