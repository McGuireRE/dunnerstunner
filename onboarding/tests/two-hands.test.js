// Tim's appointment pages and an owner's phone, open on one agreement at the same moment (Tim, 31 December 2026: "please schedule that fix"). He writes only what he
// changed; what an owner changed stays, and comes onto his page; one thing changed by both waits for his choice. The owner's page here is the real one, in its own window:
// the two share a database through send(), as two devices do. The rules alone: two-hands-core.test.js. Invented data only.
const K = require('./quick-kit.js'), { P } = K, sellers = require('fs').readFileSync(require('path').join(__dirname, '..', 'index.html'), 'utf8'), only = process.argv.slice(2);
const PHONE = 'https://packages.dunnerstunner.co.nz/onboarding/', TABLES = ['agreements', 'agreement_people', 'agreement_events', 'signatures', 'lawyer_links'];
(async () => {
  const errs = [], b = await K.chromium.launch(), jobs = [];
  const step = (name, f, o) => { if (!only.length || only.some(x => name.includes(x))) jobs.push(() => run(name, f, o || {})); };
  async function run(name, f, o) {
    const mine = [], Q = await K.quick(b, mine, Object.assign({ tag: name + ' ' }, o)), { p, k, expect } = Q, pick = v => p.click(`label:has(> input${v})`), tab = async (n, w) => { await p.click(`[data-tp="${n}"]`); await k.wait(w || 1500); };
    const ag = async () => (await k.db()).agreements.filter(x => x.property_id === P.FILE).slice(-1)[0], folk = async () => { const g = await ag(); return (await k.db()).agreement_people.filter(x => x.agreement_id === g.id).sort((x, y) => x.position - y.position); };
    const send = async (from, to) => { const d = await from.evaluate(T => T.map(t => [t, window.__mockDB[t] || []]), TABLES); await to.evaluate(l => { l.forEach(([t, v]) => { window.__mockDB[t] = v; }); localStorage.setItem('mockdb', JSON.stringify(window.__mockDB)); }, d); };
    // changed on another device, as the database would have it afterwards
    const change = s => p.evaluate(([js, pid]) => { const D = window.__mockDB, a = D.agreements.filter(x => x.property_id === pid).slice(-1)[0], w = D.agreement_people.filter(x => x.agreement_id === a.id); new Function('a', 'w', 'D', js)(a, w, D); a.updated_at = new Date().toISOString(); localStorage.setItem('mockdb', JSON.stringify(D)); }, [s, P.FILE]);
    // the owner's phone: Pat, signed in, on their own agreement
    async function phone() {
      const me = await p.evaluate(() => localStorage.getItem('mocksession')); await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-pat', email: 'pat@example.com' } })));
      await k.ctx.route(PHONE, r => r.fulfill({ contentType: 'text/html', body: sellers })); const v = await k.ctx.newPage(); v.on('pageerror', e => mine.push('phone: ' + e.message)); await v.goto(PHONE); await v.waitForSelector('#main h1'); await v.waitForTimeout(900); await send(v, p); await p.evaluate(s => localStorage.setItem('mocksession', s), me);
      const h1 = () => v.evaluate(() => (document.querySelector('#main h1') || {}).innerText || ''), to = async re => { for (let i = 0; i < 9 && !re.test(await h1()); i++) { await v.click('#back'); await v.waitForTimeout(300); } if (!re.test(await h1())) for (let i = 0; i < 9 && !re.test(await h1()); i++) { await v.click('#next'); await v.waitForTimeout(400); } expect(re.test(await h1()), 'the phone is at ' + re + ': ' + await h1()); };
      return { v, h1, to, next: async () => { await send(p, v); await v.click('#next'); await v.waitForTimeout(700); await send(v, p); } };
    }
    try {
      await Q.begin(); await k.go(`properties/${P.FILE}/agreement/new`, 1500); await p.locator('#tPeople [data-pk="legal_name"]').first().waitFor(); await pick('[data-c="appr"][value="pending"]'); await pick('[data-an="titleOk"]'); for (const q of ['work', 'wt', 'meth', 'def']) await pick(`[data-an="${q}"][value="no"]`);
      await p.click('#tAddP'); await p.fill('#tPeople [data-i="1"] [data-pk=legal_name]', 'Pat Rbtest Sample'); await p.fill('#tPeople [data-i="1"] [data-pk=email]', 'pat@example.com'); await p.click('#next'); await p.waitForSelector('#t_vNotice', { timeout: 15000 });
      await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'whole'); await p.fill('#t_pct', '1.11'); await pick('[data-c="mktMode"][value="later"]'); await p.click('#next'); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
      await pick('[name="tLegal"][value="waive"]'); await p.click('#tSendPhones'); await k.wait(2000); expect((await ag()).status === 'sent', 'out on their phones'); const id = (await ag()).id, open = async (n, w) => { await k.go(`properties/${P.FILE}/agreement/${id}/edit${n ? '/' + (n + 1) : ''}`, w || 1500); await p.waitForSelector('[data-tp]', { timeout: 15000 }); };
      await f({ Q, p, k, expect, pick, tab, ag, folk, send, change, phone, open, id });
    } catch (e) { mine.push(name + ' stopped: ' + String(e.stack || e).slice(0, 700) + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300) + ' | ' + await Q.errText().catch(() => '')); }
    errs.push(...mine.filter(m => !(o.refused && /console: .*(has been signed|Failed to fetch)/.test(m))).map(m => m.startsWith(name) ? m : name + ': ' + m)); await k.ctx.close();
  }
  const own = (p, i, f) => p.inputValue(`#tPeople [data-i="${i}"] [data-pk="${f}"]`), two = k => k.text('#tTwo');

  // the fault itself: he has page 1 open, an owner answers on their phone, and he moves on to page 2
  for (const scheme of ['light', 'dark']) step('two devices ' + scheme, async X => {
    const { Q, p, k, expect, tab, ag, folk, phone, open, send } = X; await open(0); const o = await phone();
    await o.to(/Your property/); await o.v.fill('#main [data-a="pBath"]', '2'); await o.v.click('label:has(> input[data-a="wt"][value="yes"])'); await o.v.fill('#main [data-a="wtDetail"]', 'A leak by the back door, fixed'); await o.next(); expect((await ag()).answers.wtDetail === 'A leak by the back door, fixed', 'the owner has said so: ' + JSON.stringify((await ag()).answers.wtDetail));
    await p.fill('#t_pHeat', 'Heat pump'); await tab(1); let g = await ag(); expect(g.answers.wt === 'yes' && g.answers.wtDetail === 'A leak by the back door, fixed' && g.answers.pBath === '2', 'nobody wrote over it: ' + JSON.stringify([g.answers.wt, g.answers.wtDetail, g.answers.pBath])); expect(g.answers.pHeat === 'Heat pump' && g.config.pct === '1.11', 'and his own change is saved');
    expect(await p.locator('#t_vNotice').count() === 1 && !(await Q.errText()).match(/Not saved/), 'on he goes: ' + await Q.errText()); expect(/kept: .*Weathertightness/.test(await k.text('body')), 'he is told once'); await tab(0); expect(await p.locator('[data-an="wt"][value="yes"]').isChecked() && await p.inputValue('#t_wtDetail') === 'A leak by the back door, fixed' && await p.inputValue('#t_pBath') === '2', 'and it is on his page');
    // back again with nothing changed: nothing is written, and nothing is said
    const at = (await ag()).updated_at; await tab(1); await tab(0); expect((await ag()).updated_at === at, 'nothing to save, nothing written');
    // the owner puts a name right, and adds someone
    await send(p, o.v); await o.to(/About you/); const c = o.v.locator('#people .card').last(); await c.locator('[data-pk="legal_name"]').fill('Patricia Rbtest Sample'); await c.locator('[data-pk="phone"]').fill('021 000 0001'); await o.v.click('#addPerson'); const nw = o.v.locator('#people .card').last(); await nw.locator('[data-pk="legal_name"]').fill('Lee Rbtest Sample'); await nw.locator('[data-pk="email"]').fill('lee@example.com'); await o.next();
    expect((await folk()).length === 3, 'three owners now'); await p.fill('#tPeople [data-i="0"] [data-pk="phone"]', '021 000 0002'); await tab(1); const l = await folk(); expect(l.map(x => x.legal_name).join() === 'Sam Rbtest Sample,Patricia Rbtest Sample,Lee Rbtest Sample' && l[1].phone === '021 000 0001' && l[0].phone === '021 000 0002', 'every name and number: ' + JSON.stringify(l.map(x => [x.position, x.legal_name, x.phone])));
    await tab(0); expect(await own(p, 1, 'legal_name') === 'Patricia Rbtest Sample' && await own(p, 2, 'legal_name') === 'Lee Rbtest Sample', 'all on his page');
    // and what he changes after that is only his
    await p.fill('#t_pBath', '3'); await tab(1); g = await ag(); expect(g.answers.pBath === '3' && g.answers.wt === 'yes', 'his turn: ' + g.answers.pBath); }, { scheme });

  // both changed the same thing
  for (const scheme of ['light', 'dark']) step('the same answer ' + scheme, async X => {
    const { Q, p, k, expect, tab, ag, folk, change, open, pick } = X; await open(0); await change(`a.answers = Object.assign({}, a.answers, { pBath: '2', wt: 'yes', wtDetail: 'A leak' }); w[1].phone = '021 000 0001';`); const was = JSON.stringify(await ag());
    await p.fill('#t_pBath', '4'); await p.fill('#t_pYear', '1950'); await p.fill('#tPeople [data-i="1"] [data-pk="phone"]', '021 000 0009'); await tab(1);
    expect(JSON.stringify(await ag()) === was && (await folk())[1].phone === '021 000 0001', 'nothing written until he chooses'); expect(await p.locator('#t_pBath').count() === 1 && await p.locator('#tTwo [data-two]').count() === 2, 'still here, with two to choose: ' + await two(k)); expect(/Bathrooms/.test(await two(k)) && /Pat Rbtest Sample: mobile/.test(await two(k)) && !/Weathertightness/.test(await two(k)), 'named: ' + await two(k));
    await Q.look('two versions ' + scheme); if (process.env.SHOTS_DIR) { await p.locator('#tTwo').scrollIntoViewIfNeeded(); await p.screenshot({ path: process.env.SHOTS_DIR + '/card_' + scheme + '.png' }); } await p.click('#tTwo [data-two="0"] [data-twopick="mine"]'); await k.wait(300); expect(await p.locator('#tTwo [data-two]').count() === 1 && await p.inputValue('#t_pBath') === '4' && await p.inputValue('#t_pYear') === '1950', 'one down, and what he typed is still there'); await p.click('#tTwo [data-two="0"] [data-twopick="theirs"]'); await k.wait(300); expect(await p.locator('#tTwo').count() === 0 && await own(p, 1, 'phone') === '021 000 0001', 'theirs is in the box');
    await tab(1); const g = await ag(); expect(g.answers.pBath === '4' && g.answers.pYear === '1950' && g.answers.wtDetail === 'A leak' && (await folk())[1].phone === '021 000 0001' && await p.locator('#t_vNotice').count() === 1, 'then it saves: ' + JSON.stringify([g.answers.pBath, g.answers.pYear, g.answers.wtDetail]) + await two(k));
    // a Yes and its details are one question
    await tab(0); await change(`a.answers = Object.assign({}, a.answers, { wtDetail: 'Two leaks' });`); await pick('[data-an="wt"][value="no"]'); await tab(1); expect(/Two leaks/.test(await two(k)) && await p.locator('#tTwo [data-two]').count() === 1, 'his No, beside their details: ' + await two(k)); await p.click('#tTwo [data-twopick="theirs"]'); await k.wait(300); await tab(1); expect((await ag()).answers.wt === 'yes' && (await ag()).answers.wtDetail === 'Two leaks', 'theirs, whole'); }, { scheme });

  // typed, and left on this phone without a Save. The owner changes it before he is back
  step('kept words', async X => {
    const { p, k, expect, tab, ag, folk, change, open } = X; await open(0); await p.fill('#t_pHeat', 'Heat pump'); await p.fill('#t_pYear', '1950'); await p.fill('#tPeople [data-i="0"] [data-pk="phone"]', '021 000 0003'); await k.wait(600); await k.go('', 1500); expect((await ag()).answers.pHeat !== 'Heat pump', 'not saved');
    await change(`a.answers = Object.assign({}, a.answers, { pHeat: 'Log burner' }); D.agreement_people.push(Object.assign({}, w[1], { id: 'new-owner', legal_name: 'Lee Rbtest Sample', email: 'lee@example.com', position: 3 })); w[1].legal_name = 'Patricia Rbtest Sample';`); await open(0, 2500); expect(await p.inputValue('#t_pHeat') === 'Heat pump', 'his words are back');
    await tab(1); expect(/Log burner/.test(await two(k)) && (await ag()).answers.pHeat === 'Log burner', 'and theirs is shown beside them: ' + await two(k)); await p.click('#tTwo [data-twopick="theirs"]'); await k.wait(300); expect(await p.inputValue('#t_pHeat') === 'Log burner' && await p.inputValue('#t_pYear') === '1950', 'theirs in the box, the rest still his');
    // closed again before he saves: what he chose stands
    await k.go('', 1200); await open(0, 2500); expect(await p.inputValue('#t_pHeat') === 'Log burner' && await p.inputValue('#t_pYear') === '1950', 'his choice stands'); await tab(1); const l = await folk(), g = await ag(); expect(g.answers.pHeat === 'Log burner' && g.answers.pYear === '1950', 'saved: ' + JSON.stringify([g.answers.pHeat, g.answers.pYear]) + await two(k));
    expect(l.length === 3 && l[1].legal_name === 'Patricia Rbtest Sample' && l[0].phone === '021 000 0003', 'nobody taken off, no name put back: ' + JSON.stringify(l.map(x => [x.legal_name, x.phone]))); });

  // one he takes off while they change something, and one who signs first
  step('taken off', async X => {
    const { p, k, expect, tab, folk, change, open } = X; await open(0); await p.click('#tPeople [data-rm="1"]'); await change(`w[1].phone = '021 000 0004';`); await tab(1); expect((await folk()).length === 2 && /Taken off/.test(await two(k)), 'asked first: ' + await two(k)); await p.click('#tTwo [data-twopick="theirs"]'); await k.wait(300); expect(await own(p, 1, 'phone') === '021 000 0004', 'back on the page'); await tab(1); expect((await folk()).length === 2, 'and still on it');
    await tab(0); await p.click('#tPeople [data-rm="1"]'); await tab(1); expect((await folk()).length === 1, 'taken off, with nothing else changed'); });

  // between the look and the write
  step('in between', async X => {
    const { p, k, expect, tab, ag, open, id } = X; await open(0); await p.fill('#t_pHeat', 'Heat pump');
    await p.evaluate(id => { const a = window.__mockDB.agreements.find(x => x.id === id); let t = a.updated_at, n = 0; Object.defineProperty(a, 'updated_at', { enumerable: true, configurable: true, set: v => { t = v; }, get: () => { if (window.__armed && ++n === 2) { window.__armed = false; a.answers = Object.assign({}, a.answers, { pBath: '5' }); t = new Date(Date.now() + 5).toISOString(); } return t; } }); window.__armed = true; }, id);
    await tab(1); const g = await ag(); expect(await p.evaluate(() => window.__armed === false) && g.answers.pBath === '5' && g.answers.pHeat === 'Heat pump', 'looked at again, and both are kept: ' + JSON.stringify([g.answers.pBath, g.answers.pHeat])); });

  // the agreement is saved and then the signal goes, before the people are: his own change is never shown to him as somebody else's
  step('half saved', async X => {
    const { p, k, expect, tab, ag, folk, open } = X; await open(0); await p.fill('#t_pBath', '4'); await p.fill('#tPeople [data-i="0"] [data-pk="phone"]', '021 000 0005'); await p.evaluate(() => { const l = window.__mockDB.agreement_people, was = l[l.length - 2]; let v = was.phone, no = true; Object.defineProperty(was, 'phone', { enumerable: true, configurable: true, get: () => v, set: x => { if (no) { no = false; throw new Error('Failed to fetch'); } v = x; } }); });
    await tab(1); expect((await ag()).answers.pBath === '4' && await p.locator('#t_pBath').count() === 1, 'half of it went, and he is still here'); await p.fill('#t_pBath', '5'); await tab(1); expect((await ag()).answers.pBath === '5' && (await folk())[0].phone === '021 000 0005' && !(await two(k)), 'then all of it, with no question: ' + (await ag()).answers.pBath + (await folk())[0].phone + await two(k)); }, { refused: true });

  // one has signed on their phone, after changing an answer
  step('signed since', async X => {
    const { Q, p, k, expect, tab, ag, change, open } = X; await open(0); await change(`a.answers = Object.assign({}, a.answers, { pBath: '2', guide: ['0','1','2','3','4','5','6','7'], acks: ['0','1','2','3','4','5','6','7','8','9','10'] }); w[1].signed_at = new Date().toISOString();`); const was = JSON.stringify((await ag()).answers);
    await tab(1); expect(await p.locator('#t_vNotice').count() === 1 && !/Not saved/.test(await Q.errText()), 'he can still look through it: ' + await Q.errText()); expect(JSON.stringify((await ag()).answers) === was, 'nothing on it is touched'); await p.fill('#t_vNotes', 'Cat inside'); await tab(0); expect(/Someone has signed/.test(await Q.errText()) && JSON.stringify((await ag()).answers) === was, 'and a change is refused, in words: ' + await Q.errText()); }, { refused: true });

  // the phone gets to sign: what it signs is what the agreement says after both of them
  step('ticks and signing', async X => {
    const { p, k, expect, tab, ag, change, open } = X; await open(2); await p.click('[data-tickall="guide"]'); await change(`a.answers = Object.assign({}, a.answers, { acks: ['0','1','2'], _step: 7 });`); await tab(1); const g = await ag(); expect(g.answers.guide.length === 8 && g.answers.acks.join() === '0,1,2' && g.answers._step === 7, 'his ticks and theirs, and where they had got to: ' + JSON.stringify([g.answers.guide, g.answers.acks, g.answers._step])); await tab(2); expect(await p.locator('[data-tmulti="acks"]:checked').count() === 3, 'on his page'); });

  // on the short page
  step('the quick page', async X => {
    const { Q, p, k, expect, ag, change, id } = X; await k.go(`properties/${P.FILE}/quick/${id}/table`, 1800); await p.waitForSelector('#qkPage [data-an="wt"]', { state: 'attached', timeout: 15000 }); await change(`a.answers = Object.assign({}, a.answers, { wt: 'yes', wtDetail: 'A leak' });`); await p.click('label:has(> input[data-an="meth"][value="yes"])'); await p.fill('#t_methDetail', 'Tested, clear'); await p.click('#next'); await k.wait(1800);
    const g = await ag(); expect(g.answers.wtDetail === 'A leak' && g.answers.wt === 'yes' && g.answers.methDetail === 'Tested, clear', 'both are kept: ' + JSON.stringify([g.answers.wt, g.answers.wtDetail, g.answers.methDetail]) + await Q.errText()); expect(/quick\/.*\/sign/.test(await k.where()), 'and on to Sign: ' + await k.where()); });

  while (jobs.length) await Promise.all(jobs.splice(0, 3).map(f => f()));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ errs: [String(e.stack || e)] })); process.exit(1); });
