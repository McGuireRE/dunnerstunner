// Nobody signs to words that weren't on the screen. The agreement is out on two phones and open on Tim's device at the same moment: an owner changes the answer about legal
// advice, or puts their own name right, signs, and the other owner then signs with Tim. They are stopped once, shown it as it is now, and then sign to that. On their own phones:
// looking back at a page that is only there to read is no change, and one owner's lawyer being asked stops the other from signing. Invented data only.
const K = require('./quick-kit.js'), { P } = K, sellers = require('fs').readFileSync(require('path').join(__dirname, '..', 'index.html'), 'utf8'), only = process.argv.slice(2);
(async () => {
  const errs = [], b = await K.chromium.launch(), PHONE = 'https://packages.dunnerstunner.co.nz/onboarding/';
  const step = async (name, mkt, f) => {
    if (only.length && !only.some(x => name.includes(x))) return; const mine = [], Q = await K.quick(b, mine, { tag: name + ' ' }), { p, k, expect } = Q, pick = v => p.click(`label:has(> input${v})`);
    const ag = async () => (await k.db()).agreements.filter(x => x.property_id === P.FILE).slice(-1)[0], sigs = async () => (await k.db()).signatures;
    // another device: the agreement as the database has it, changed
    const change = async (s, id) => p.evaluate(([js, i]) => { const D = window.__mockDB, a = D.agreements.find(x => x.id === i), w = D.agreement_people.filter(x => x.agreement_id === i); new Function('a', 'w', js)(a, w); localStorage.setItem('mockdb', JSON.stringify(D)); }, [s, id]);
    const signHere = async () => { const c = p.locator('[data-signer]').filter({ has: p.locator('canvas') }).last(); await c.locator('[data-idtype]').selectOption('passport'); if (!(await c.locator('[data-idok]').isChecked())) await c.locator('label:has([data-idok])').first().click(); await Q.sign('#' + await c.locator('canvas').getAttribute('id')); await c.locator('[data-signnow]').click(); };
    const onPhone = async () => { await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-pat', email: 'pat@example.com' } }))); await k.ctx.route(PHONE, r => r.fulfill({ contentType: 'text/html', body: sellers })); await p.goto(PHONE); await p.waitForSelector('#main h1'); await k.wait(900); };
    const h1 = () => k.text('#main h1'), toSign = async () => { for (let i = 0; i < 9 && !/Review and sign/.test(await h1()); i++) { await p.click('#next'); await k.wait(400); } expect(/Review and sign/.test(await h1()), 'at the signing page: ' + await h1()); };
    try {
      await Q.begin(); await k.go(`properties/${P.FILE}/agreement/new`, 1500); await p.locator('#tPeople [data-pk="legal_name"]').first().waitFor(); await pick('[data-c="appr"][value="pending"]'); await pick('[data-an="titleOk"]'); for (const q of ['work', 'wt', 'meth', 'def']) await pick(`[data-an="${q}"][value="no"]`);
      await p.click('#tAddP'); await p.fill('#tPeople [data-i="1"] [data-pk=legal_name]', 'Pat Rbtest Sample'); await p.fill('#tPeople [data-i="1"] [data-pk=email]', 'pat@example.com'); await p.click('#next'); await p.waitForSelector('#t_vNotice', { timeout: 15000 });
      await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'whole'); await p.fill('#t_pct', '1.11'); if (!mkt) await pick('[data-c="mktMode"][value="later"]'); await p.click('#next'); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
      await p.click('[data-tickall="guide"]'); await p.click('[data-tickall="acks"]'); await pick('[name="tLegal"][value="waive"]');
      await f({ Q, p, k, expect, pick, ag, sigs, change, signHere, onPhone, h1, toSign });
    } catch (e) { mine.push(name + ' stopped: ' + String(e.stack || e).slice(0, 700) + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300) + ' | ' + await Q.errText().catch(() => '')); }
    errs.push(...mine.map(m => m.startsWith(name) ? m : name + ': ' + m)); await k.ctx.close();
  };
  // sent to their phones, then opened again on his device at the signing page
  const out = async (X) => { await X.p.click('#tSendPhones'); await X.k.wait(2000); const g = await X.ag(); X.expect(g.status === 'sent' && g.legal.choice === 'waive', 'out on their phones: ' + JSON.stringify([g.status, g.legal])); await X.k.go(`properties/${P.FILE}/agreement/${g.id}/edit/3`, 1500); await X.p.waitForSelector('[data-signnow]', { timeout: 15000 }); X.expect(await X.p.locator('[data-signnow]').count() === 2, 'both to sign'); return g; };
  const STOP = /The agreement has changed since this page was opened/;

  await step('legal advice', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q } = X, g = await out(X); await change(`a.legal = Object.assign({}, a.legal, { choice: 'have' }); w[0].signed_at = new Date().toISOString();`, g.id);
    await signHere(); await p.waitForFunction(() => /has changed since/.test(document.querySelector('#main').textContent), null, { timeout: 15000 }); expect(STOP.test(await Q.errText()) && !(await sigs()).length, 'stopped, nothing signed: ' + await Q.errText());
    expect(/had legal advice/.test(await k.text('#tLawSet')) && await p.locator('[data-signnow]').count() === 1, 'the page has the answer the first one signed to: ' + await k.text('#tLawSet'));
    await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && !/without/.test(s[0].snapshot.front_page.legal) && (await ag()).legal.choice === 'have', 'then signed to it: ' + JSON.stringify(s.map(x => x.snapshot.front_page.legal))); });

  await step('legal advice before anyone signs', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q, pick } = X, g = await out(X); await change(`a.legal = Object.assign({}, a.legal, { choice: 'have' });`, g.id);
    await signHere(); await p.waitForFunction(() => /has changed since/.test(document.querySelector('#main').textContent), null, { timeout: 15000 }); expect(STOP.test(await Q.errText()) && !(await sigs()).length && await p.locator('[name="tLegal"][value="have"]').isChecked(), 'stopped, and their answer is on the page');
    // he asks them, and it is the other after all: his pick is what is signed and what the agreement says
    await pick('[name="tLegal"][value="waive"]'); await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && /without/.test(s[0].snapshot.front_page.legal) && (await ag()).legal.choice === 'waive', 'then signed to what the page says: ' + JSON.stringify([s.map(x => x.snapshot.front_page.legal), (await ag()).legal])); });

  await step('a name', false, async X => {
    const { p, k, expect, change, signHere, sigs, Q } = X, g = await out(X); await change(`w[0].legal_name = 'Samuel Rbtest Corrected'; w[0].signed_at = new Date().toISOString();`, g.id);
    await signHere(); await p.waitForFunction(() => /has changed since/.test(document.querySelector('#main').textContent), null, { timeout: 15000 }); expect(STOP.test(await Q.errText()) && !(await sigs()).length && /Samuel Rbtest Corrected/.test(await k.text('#tFrontDv')), 'stopped, and the new name is on the front page');
    await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && /Samuel Rbtest Corrected/.test(s[0].snapshot.front_page.client), 'then signed to it'); });

  await step('nothing changed', false, async X => {
    const { k, expect, change, signHere, sigs } = X, g = await out(X); await change(`w[0].signed_at = new Date().toISOString();`, g.id); await signHere(); await k.wait(3500); expect((await sigs()).length === 1, 'the other one has only signed: no stop'); });

  await step('looking back', true, async X => {
    const { p, k, expect, sigs, ag, onPhone, h1, toSign, Q } = X; await p.locator('[data-idtype]').first().selectOption('passport'); await p.locator('label:has([data-idok])').first().click(); await Q.sign('canvas[id^="pad_"]'); await p.locator('[data-signnow]').first().click(); await p.waitForFunction(() => document.querySelectorAll('[data-signnow]').length === 1, null, { timeout: 20000 });
    await k.wait(400); await p.click('#tSendPhones'); await k.wait(2000); expect((await ag()).answers.mkt === undefined, 'nobody has answered for the marketing'); await onPhone(); for (let i = 0; i < 9 && !/Marketing and costs/.test(await h1()); i++) { await p.click('#back'); await k.wait(300); } expect(/Marketing and costs/.test(await h1()) && await p.locator('#mktTable tr').count() > 0, 'back at the marketing, there to read');
    await toSign(); await Q.sign('#sig0'); await p.click('#next'); await k.wait(3500); expect((await sigs()).length === 2, 'signed the first time: ' + await Q.errText()); });

  await step('with a lawyer', false, async X => {
    const { p, k, expect, sigs, change, ag, onPhone, h1, toSign, Q } = X; await p.click('#tSendPhones'); await k.wait(2000); const g = await ag(); await onPhone(); await toSign(); await Q.sign('#sig0'); await change(`a.status = 'parked'; a.legal = Object.assign({}, a.legal, { lawyer: 'Rb Lawyer' });`, g.id);
    await p.click('#next'); await k.wait(2500); expect(!(await sigs()).length && /Paused while your lawyer/.test(await h1()), 'the other owner has just sent it to a lawyer: signing waits: ' + await h1());
    await p.click('#next'); await k.wait(500); await toSign(); await Q.sign('#sig0'); await p.click('#next'); await k.wait(3500); expect((await sigs()).length === 1, 'they have heard back, and it goes on as before: ' + await Q.errText()); });

  // the same, with a look at another page of the agreement in between: that saves and reads it again, and then the page is drawn as it is now
  const round = async X => { await X.p.click('[data-tp="1"]'); await X.p.waitForSelector('#t_vNotice', { timeout: 15000 }); await X.p.click('[data-tp="2"]'); await X.p.waitForSelector('[data-signnow]', { timeout: 15000 }); await X.k.wait(300); };
  await step('round by another page, signed', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q } = X, g = await out(X); await change(`a.legal = Object.assign({}, a.legal, { choice: 'have' }); w[0].legal_name = 'Samuel Rbtest Corrected'; w[0].signed_at = new Date().toISOString();`, g.id);
    await round(X);
    expect(/had legal advice/.test(await k.text('#tLawSet')) && /Samuel Rbtest Corrected/.test(await k.text('#tFrontDv')), 'the page says it as it is now'); await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && s[0].snapshot.front_page.legal === 'Received' && /Samuel Rbtest Corrected/.test(s[0].snapshot.front_page.client) && (await ag()).legal.choice === 'have', 'and that is what is signed: ' + JSON.stringify(s.map(x => x.snapshot.front_page)) + await Q.errText()); });

  await step('round by another page, not signed', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag } = X, g = await out(X); await change(`a.legal = Object.assign({}, a.legal, { choice: 'have' });`, g.id); await round(X); expect(await p.locator('[name="tLegal"][value="have"]').isChecked(), 'their answer is the one on the page'); await signHere(); await k.wait(3500); const s = await sigs();
    expect(s.length === 1 && s[0].snapshot.front_page.legal === 'Received' && (await ag()).legal.choice === 'have', 'nobody wrote over it: ' + JSON.stringify([s.map(x => x.snapshot.front_page.legal), (await ag()).legal])); });

  await step('to their phones, answer changed', false, async X => {
    const { p, k, expect, change, ag } = X, g = await out(X); await change(`a.legal = Object.assign({}, a.legal, { choice: 'have' });`, g.id); await p.click('#tSendPhones'); await k.wait(2500); expect((await ag()).legal.choice === 'have', 'sent again: their answer stands: ' + JSON.stringify((await ag()).legal)); });

  await step('a lawyer, on his device', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q, pick } = X, g = await out(X); await change(`a.status = 'parked'; a.legal = Object.assign({}, a.legal, { lawyer: 'Rb Lawyer' });`, g.id); await pick('[name="tLegal"][value="have"]');
    await signHere(); await p.waitForFunction(() => /just gone to a lawyer/.test(document.querySelector('#main').textContent), null, { timeout: 15000 }); expect(!(await sigs()).length && (await ag()).status === 'parked' && /Paused for legal advice/.test(await k.text('#main')) && !(await p.locator('[name="tLegal"]:checked').count()), 'signing waits, still on hold, and the answer is asked again: ' + (await ag()).status);
    await signHere(); await k.wait(1500); expect(!(await sigs()).length && (await ag()).status === 'parked', 'no answer, no signature: ' + await Q.errText());
    // they decide on the same answer as before
    await pick('[name="tLegal"][value="waive"]'); await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && /without/.test(s[0].snapshot.front_page.legal) && (await ag()).status === 'sent', 'heard back, the same answer: signed: ' + JSON.stringify([s.length, (await ag()).status]) + await Q.errText()); });

  await step('a lawyer, to their phones', false, async X => {
    const { p, k, expect, change, ag, Q, pick } = X, g = await out(X); await change(`a.status = 'parked'; a.legal = Object.assign({}, a.legal, { lawyer: 'Rb Lawyer' });`, g.id); await pick('[name="tLegal"][value="have"]'); await p.click('#tSendPhones'); await k.wait(2500); expect((await ag()).status === 'parked' && /just gone to a lawyer/.test(await Q.errText()), 'still on hold: ' + (await ag()).status + await Q.errText()); });

  await step('the quick page', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q } = X, g = await out(X), at = `properties/${P.FILE}/quick/${g.id}/sign`; await k.go(at, 1500); await p.waitForSelector('[data-signnow]', { timeout: 15000 }); await change(`a.legal = Object.assign({}, a.legal, { choice: 'have' }); w[0].signed_at = new Date().toISOString();`, g.id);
    await signHere(); await p.waitForFunction(() => /has changed since/.test(document.querySelector('#main').textContent), null, { timeout: 15000 }); expect(!(await sigs()).length && /had legal advice/.test(await k.text('#tLawSet')), 'stopped'); await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && s[0].snapshot.front_page.legal === 'Received' && (await ag()).legal.choice === 'have', 'then signed to it: ' + await Q.errText()); });

  await step('with a lawyer, a page earlier', false, async X => {
    const { p, k, expect, change, ag, onPhone, h1, sigs, Q } = X; await p.click('#tSendPhones'); await k.wait(2000); const g = await ag(); await onPhone(); for (let i = 0; i < 9 && !(await p.locator('input[name="legal"]').count()); i++) { await p.click(/Review and sign|identity/i.test(await h1()) ? '#back' : '#next'); await k.wait(400); } expect(await p.locator('input[name="legal"]').count() > 0, 'at Before you sign: ' + await h1());
    await change(`a.status = 'parked'; a.legal = Object.assign({}, a.legal, { lawyer: 'Rb Lawyer' });`, g.id); await p.click('label:has(> input[name="legal"][value="have"])'); await p.click('#next'); await k.wait(1500); expect((await ag()).status === 'parked' && /Paused while your lawyer/.test(await h1()), 'still on hold: ' + (await ag()).status + ' ' + await h1());
    await p.click('#next'); await k.wait(500); await X.toSign(); expect((await ag()).status === 'sent', 'heard back, the same answer as before takes it off hold: ' + (await ag()).status); await Q.sign('#sig0'); await p.click('#next'); await k.wait(3500); expect((await sigs()).length === 1, 'signed: ' + await Q.errText()); });

  await step('while it saves', false, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q } = X, g = await out(X);
    // his page has looked, and is saving the owners, when the answer changes on a phone: written as the second owner's name is
    await change(`let n = w[1].legal_name; Object.defineProperty(w[1], 'legal_name', { enumerable: true, configurable: true, get: () => n, set: v => { n = v; a.legal = Object.assign({}, a.legal, { choice: 'have' }); } });`, g.id);
    await signHere(); await k.wait(3000); expect(!(await sigs()).length && STOP.test(await Q.errText()) && await p.locator('[name="tLegal"][value="have"]').isChecked(), 'stopped, and shown it: ' + await Q.errText()); await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && s[0].snapshot.front_page.legal === 'Received' && (await ag()).legal.choice === 'have', 'then signed to it'); });

  await step('further on, on their phone', false, async X => {
    const { k, expect, change, signHere, sigs, Q } = X, g = await out(X); await change(`a.answers = Object.assign({}, a.answers, { _step: 8 }); w[0].signed_at = new Date().toISOString();`, g.id); await signHere(); await k.wait(3500); expect((await sigs()).length === 1, 'how far they had got is no change, and is not written again: ' + await Q.errText()); });

  await step('opened while on hold', false, async X => {
    const { p, k, expect, change, ag, Q } = X, g = await out(X); await change(`a.status = 'parked'; a.legal = Object.assign({}, a.legal, { lawyer: 'Rb Lawyer' });`, g.id); await k.go('properties/' + P.FILE, 900); await k.go(`properties/${P.FILE}/agreement/${g.id}/edit/3`, 1500); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
    await p.click('#tSendPhones'); await k.wait(2000); expect((await ag()).status === 'parked' && /with their lawyer/.test(await Q.errText()), 'not sent, and he is told why: ' + await Q.errText()); await X.pick('[name="tLegal"][value="waive"]'); await p.click('#tSendPhones'); await k.wait(2500); expect((await ag()).status === 'sent', 'with the answer, it goes: ' + (await ag()).status); });

  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ errs: [String(e.stack || e)] })); process.exit(1); });
