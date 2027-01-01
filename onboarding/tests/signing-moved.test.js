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
      await Q.begin(); await k.go(`properties/${P.FILE}/agreement/new`, 1500); await p.locator('#tPeople [data-pk="legal_name"]').first().waitFor(); await pick('[data-c="appr"][value="pending"]'); await pick('[data-an="titleOk"]'); for (const q of ['work', 'wt', 'meth', 'def']) await pick(`[data-an="${q}"][value="no"]`); await require('./warm-kit.js').notSure(p);
      await p.click('#tAddP'); await p.fill('#tPeople [data-i="1"] [data-pk=legal_name]', 'Pat Rbtest Sample'); await p.fill('#tPeople [data-i="1"] [data-pk=email]', 'pat@example.com'); await p.click('#next'); await p.waitForSelector('#t_vNotice', { timeout: 15000 });
      await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'whole'); await p.fill('#t_pct', '1.11'); if (!mkt) await pick('[data-c="mktMode"][value="later"]'); await p.click('#next'); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
      await p.click('[data-tickall="guide"]'); await p.click('[data-tickall="acks"]'); await pick('[name="tLegal"][value="waive"]');
      await f({ Q, p, k, expect, pick, ag, sigs, change, signHere, onPhone, h1, toSign });
    } catch (e) { mine.push(name + ' stopped: ' + String(e.stack || e).slice(0, 700) + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300) + ' | ' + await Q.errText().catch(() => '')); }
    errs.push(...mine.filter(m => !/console: .*agreement_moved/.test(m)).map(m => m.startsWith(name) ? m : name + ': ' + m)); await k.ctx.close();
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
    // his page has looked, and is saving the owners, when the answer changes on a phone: written as the second owner's place in the list is
    await change(`let n = 7; Object.defineProperty(w[1], 'position', { enumerable: true, configurable: true, get: () => n, set: v => { n = v; a.legal = Object.assign({}, a.legal, { choice: 'have' }); } });`, g.id);
    await signHere(); await k.wait(3000); expect(!(await sigs()).length && STOP.test(await Q.errText()) && await p.locator('[name="tLegal"][value="have"]').isChecked(), 'stopped, and shown it: ' + await Q.errText()); await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1 && s[0].snapshot.front_page.legal === 'Received' && (await ag()).legal.choice === 'have', 'then signed to it'); });

  await step('further on, on their phone', false, async X => {
    const { k, expect, change, signHere, sigs, Q } = X, g = await out(X); await change(`a.answers = Object.assign({}, a.answers, { _step: 8 }); w[0].signed_at = new Date().toISOString();`, g.id); await signHere(); await k.wait(3500); expect((await sigs()).length === 1, 'how far they had got is no change, and is not written again: ' + await Q.errText()); });

  await step('opened while on hold', false, async X => {
    const { p, k, expect, change, ag, Q } = X, g = await out(X); await change(`a.status = 'parked'; a.legal = Object.assign({}, a.legal, { lawyer: 'Rb Lawyer' });`, g.id); await k.go('properties/' + P.FILE, 900); await k.go(`properties/${P.FILE}/agreement/${g.id}/edit/3`, 1500); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
    await p.click('#tSendPhones'); await k.wait(2000); expect((await ag()).status === 'parked' && /with their lawyer/.test(await Q.errText()), 'not sent, and he is told why: ' + await Q.errText()); await X.pick('[name="tLegal"][value="waive"]'); await p.click('#tSendPhones'); await k.wait(2500); expect((await ag()).status === 'sent', 'with the answer, it goes: ' + (await ag()).status); });

  // 126: the very last moment. The page has looked, and the signature is on its way, when another device changes the agreement: the database compares the two and refuses it
  const last = (X, id, js) => X.p.evaluate(([i, c]) => { window.__asSigning = D => { const a = D.agreements.find(x => x.id === i), w = D.agreement_people.filter(x => x.agreement_id === i); new Function('a', 'w', 'D', c)(a, w, D); }; }, [id, js]);
  // what was signed is what the agreement says, exactly, but for what is no part of it
  const exact = async (X, s) => { const g = await X.ag(), sort = v => JSON.stringify(v, (_, x) => x && typeof x === 'object' && !Array.isArray(x) ? Object.keys(x).sort().reduce((o, k) => Object.assign(o, { [k]: x[k] }), {}) : x), t = o => sort(Object.fromEntries(Object.entries(o).filter(([k]) => k !== '_step' && k !== 'agent_notes'))), w = (await X.k.db()).agreement_people.filter(x => x.agreement_id === g.id);
    X.expect(!!s && t(s.snapshot.config) === t(g.config) && t(s.snapshot.answers) === t(g.answers) && s.snapshot.address === g.address && s.snapshot.legal_choice === g.legal.choice && sort(s.snapshot.people.map(x => [x.legal_name, x.email])) === sort(w.map(x => [x.legal_name, x.email])), 'the signed copy is the agreement: ' + JSON.stringify([[...new Set(Object.keys((s || {}).snapshot ? Object.assign({}, s.snapshot.config, g.config, s.snapshot.answers, g.answers) : {}))].filter(k => sort([(s.snapshot.config || {})[k], (s.snapshot.answers || {})[k]]) !== sort([g.config[k], g.answers[k]])), s && s.snapshot.address, g.address, s && s.snapshot.legal_choice, g.legal, s && s.snapshot.people, w.map(x => [x.legal_name, x.email, x.position])])); };
  const LAST = { 'an answer': `a.answers = Object.assign({}, a.answers, { pBed: '9' });`, 'a term': `a.config = Object.assign({}, a.config, { pct: '1.23' });`, 'the address': `a.address = '9 Rbtest Moved Street, Dunedin';`, 'legal advice': `a.legal = Object.assign({}, a.legal, { choice: 'have' });`,
    'a name': `w[1].legal_name = 'Patricia Rbtest Sample';`, 'an email': `w[1].email = 'pat.other@example.com';`, 'an owner added': `D.agreement_people.push(Object.assign({}, w[1], { id: 'rb-third', legal_name: 'Third Rbtest', email: 'third@example.com', position: 3 }));` };
  for (const n of Object.keys(LAST)) await step('last moment here, ' + n, false, async X => {
    const { p, k, expect, signHere, sigs, Q } = X, g = await out(X); await last(X, g.id, LAST[n]); await signHere(); await p.waitForFunction(() => /has changed since/.test(document.querySelector('#main .err') && document.querySelector('#main .err').textContent), null, { timeout: 15000 }).catch(() => null);
    expect(STOP.test(await Q.errText()) && !(await sigs()).length && !(await k.db()).agreement_people.some(x => x.agreement_id === g.id && x.signed_at), 'refused, and nothing signed: ' + await Q.errText());
    if (n === 'the address') expect(/9 Rbtest Moved Street/.test(await k.text('#tFrontDv')), 'the page says it as it is now'); if (n === 'a term') expect(/1\.23/.test(await k.text('#tFrontDv')), 'and the fee'); if (n === 'a name') expect(/Patricia Rbtest Sample/.test(await k.text('#tFrontDv')), 'and the name'); if (n === 'legal advice') expect(await p.locator('[name="tLegal"][value="have"]').isChecked(), 'and the answer');
    if (process.env.SHOTS && n === 'a term') await p.screenshot({ path: process.env.SHOTS + '/here.png' });
    await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 1, 'then signed: ' + await Q.errText()); await exact(X, s[0]); });

  await step('last moment here, nothing that counts', false, async X => {
    const { k, expect, signHere, sigs, Q } = X, g = await out(X); await last(X, g.id, `a.answers = Object.assign({}, a.answers, { _step: 3, pLove: '' }); a.config = Object.assign({}, a.config, { agent_notes: 'x', methodDate: null });`); await signHere(); await k.wait(3500); expect((await sigs()).length === 1, 'how far someone has got, an empty box and his own notes stop nobody: ' + await Q.errText()); });

  await step('last moment here, a lawyer', false, async X => {
    const { p, k, expect, signHere, sigs, ag, Q } = X, g = await out(X); await last(X, g.id, `a.status = 'parked'; a.answers = Object.assign({}, a.answers, { pBed: '9' });`); await signHere(); await k.wait(3000);
    expect(!(await sigs()).length && /just gone to a lawyer/.test(await Q.errText()) && (await ag()).status === 'parked', 'refused, and told why: ' + await Q.errText()); });

  await step('last moment, no signal to read it again', false, async X => {
    const { p, k, expect, signHere, sigs, Q } = X, g = await out(X); await last(X, g.id, `a.answers = Object.assign({}, a.answers, { pBed: '9' }); localStorage.setItem('mockFailTable', 'agreements');`); await signHere(); await k.wait(3000); await p.evaluate(() => localStorage.removeItem('mockFailTable'));
    expect(!(await sigs()).length && /so nothing was signed/.test(await Q.errText()), 'told that nothing was signed: ' + await Q.errText()); await signHere(); await k.wait(3000); expect(!(await sigs()).length && STOP.test(await Q.errText()), 'the next try finds it, and shows it: ' + await Q.errText()); await signHere(); await k.wait(3500); expect((await sigs()).length === 1, 'then signed: ' + await Q.errText()); });

  for (const n of Object.keys(LAST)) await step('last moment on their phone, ' + n, false, async X => {
    const { p, k, expect, sigs, ag, onPhone, h1, toSign, Q } = X; await p.click('#tSendPhones'); await k.wait(2000); const g = await ag(); await onPhone(); await toSign(); await Q.sign('#sig0'); await last(X, g.id, n === 'an email' ? `w[0].email = 'sam.other@example.com';` : n === 'a name' ? `w[0].legal_name = 'Samuel Rbtest Corrected';` : LAST[n]); await p.click('#next'); await k.wait(2500);
    const said = await k.text('#main .err'); expect(!(await sigs()).length && /Read it again, then sign/.test(said) && /Review and sign/.test(await h1()), 'refused, and shown it again: ' + said + ' | ' + await h1());
    if (n === 'the address') expect(/9 Rbtest Moved Street/.test(await k.text('#main')), 'as it is now'); if (n === 'a name') expect(/Samuel Rbtest Corrected/.test(await k.text('#main')), 'with the name');
    if (process.env.SHOTS && n === 'the address') await p.screenshot({ path: process.env.SHOTS + '/phone.png' });
    await Q.sign('#sig0'); await p.click('#next'); await k.wait(3500); const s = await sigs(); expect(s.length === 1, 'then signed: ' + await k.text('#main .err').catch(() => '')); await exact(X, s[0]); });

  await step('both, one after the other', true, async X => {
    const { p, k, expect, signHere, sigs, ag, Q } = X; await signHere(); await k.wait(3500); const one = await sigs(); expect(one.length === 1, 'the first signs a draft with the usual answers: ' + await Q.errText()); await exact(X, one[0]);
    await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 2 && (await ag()).status === 'signed', 'and the second: ' + await Q.errText()); await exact(X, s[1]); });

  await step('another answer tapped while it saves', false, async X => {
    const { p, k, expect, signHere, sigs, ag, Q } = X, g = await out(X); await p.evaluate(i => { const D = window.__mockDB, a = D.agreements.find(x => x.id === i); a.legal = {}; localStorage.setItem('mockdb', JSON.stringify(D)); }, g.id); await k.go('properties/' + P.FILE, 900); await k.go(`properties/${P.FILE}/agreement/${g.id}/edit/3`, 1500); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
    await X.pick('[name="tLegal"][value="waive"]'); await p.evaluate(() => { localStorage.setItem('mockSlowRpc', JSON.stringify({ agent_set_legal: 2500 })); document.addEventListener('click', e => { if (e.target.closest('[data-signnow]')) setTimeout(() => { const h = document.querySelector('[name="tLegal"][value="have"]'); h.checked = true; h.dispatchEvent(new Event('change', { bubbles: true })); window.__tapped = window.__mockDB.agreements.some(a => a.legal && a.legal.choice) ? 0 : 1; }, 1600); }, true); });
    await signHere(); await k.wait(6000); const s = await sigs(); expect(await p.evaluate(() => window.__tapped === 1), 'tapped in time'); expect(s.length === 1 && s[0].snapshot.front_page.legal === 'Chose to go ahead without it' && s[0].snapshot.legal_choice === 'waive' && (await ag()).legal.choice === 'waive', 'the front page they signed says what the agreement says: ' + JSON.stringify([s.map(x => [x.snapshot.front_page.legal, x.snapshot.legal_choice]), (await ag()).legal]) + await Q.errText()); });

  await step('a new price list between the two', true, async X => {
    const { p, k, expect, change, signHere, sigs, ag, Q } = X; await signHere(); await k.wait(3500); expect((await sigs()).length === 1, 'the first signs: ' + await Q.errText()); const g = await ag();
    // as if the prices had gone up since: what is on the agreement was worked out at the old ones
    await change(`const c = JSON.parse(JSON.stringify(a.config)); c.campaign.snapshot.total -= 1; c.pkg = 'Campaign|' + c.campaign.snapshot.total; a.config = c;`, g.id); await p.evaluate(() => { const D = window.__mockDB; D.signatures[0].snapshot.config = JSON.parse(JSON.stringify(D.agreements.find(x => x.id === D.signatures[0].agreement_id).config)); localStorage.setItem('mockdb', JSON.stringify(D)); });
    await k.go('properties/' + P.FILE, 900); await k.go(`properties/${P.FILE}/quick/${g.id}/sign`, 1500); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
    const was = (await ag()).config.campaign.snapshot.total; expect((await k.text('#tFrontDv')).replace(/,/g, '').includes(String(was).replace(/\.0+$/, '')), 'the page shows the price they signed to: ' + was);
    await signHere(); await k.wait(3500); const s = await sigs(); expect(s.length === 2 && (await ag()).status === 'signed' && s[1].snapshot.config.campaign.snapshot.total === was, 'the second signs the first time, to the same prices: ' + s.length + ' ' + await Q.errText()); await exact(X, s[1]); });

  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ errs: [String(e.stack || e)] })); process.exit(1); });
