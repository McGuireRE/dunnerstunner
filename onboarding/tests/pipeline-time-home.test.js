// 084, part B: one home's timeline on its own page, with invented homes. Its touch points on the lines of the chart and in words under it, what it
// is tied in with and why, each opening that home; Add, Remove and Undo; nothing of it on an earlier round, on the lead page, or for a seller; every
// path leads to the page. A database without 084 has the page as it was. SHOTS=folder keeps the pictures.
const { chromium } = require('playwright'), path = require('path'); const H = require('./pipeline-time-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); }, shot = (T, n, full) => process.env.SHOTS ? T.p.screenshot({ path: path.join(process.env.SHOTS, n + '.png'), fullPage: !!full }) : null;
  for (const [width, scheme] of [[390, 'light'], [390, 'dark'], [1440, 'light']]) {
    const T = await H.open(b, { width, scheme, errs }), p = T.p, w = `${width} ${scheme}: `, ties = () => T.all('#htTies .ht-ties > li'), said = () => p.evaluate(() => document.body.innerText);
    await T.go('leads', 1300); await p.locator('.lt-time[href$="properties/P1/timeline/chart"]').first().click(); await T.wait(1300);
    ok(/properties\/P1\/timeline\/chart$/.test(p.url()), w + 'the tile\'s link opens the home\'s page: ' + p.url()); const top = await p.$eval('#tlGantt', e => Math.round(e.getBoundingClientRect().top)); ok(top > 40 && top < 260, w + 'at the chart: ' + top);
    await shot(T, `one-home-${width}-${scheme}`); await p.$eval('#htHome', e => e.scrollIntoView()); await p.evaluate(() => scrollBy(0, -120)); await T.wait(150); await shot(T, `one-home-ties-${width}-${scheme}`);
    const mk = await p.$$eval('#tlGantt .tlg-mark:not(.ht-key *)', l => l.map(e => e.className.replace('tlg-mark ', '').trim()).sort().join()); out.marks = mk; ok(mk === 'made,made,step,step,step late,task late', w + 'each on the chart: ' + mk); ok(/To do/.test(await T.txt('.ht-key')), w + 'with what they mean');
    const tp = out.touch = await T.txt('#htTp'); ok(tp.indexOf('Ask for the title') < tp.indexOf('Ring about the range') && tp.indexOf('Ring about the range') < tp.indexOf('Photos booked') && tp.indexOf('Photos booked') < tp.indexOf('First open home') && /Campaign step, 11am/.test(tp) && /Done 2/.test(tp) && /Talked the range through/.test(tp), w + 'in words, late first: ' + tp); ok(!/Only a note/.test(tp), w + 'a note is no touch');
    ok(await p.$eval('#htTp a', a => /leads\/L10$/.test(a.getAttribute('href'))), w + 'a task opens where it is kept');
    let l = out.ties = await ties(); ok(l.length === 3 && l.some(x => /9 Pretend Road.*May sell after them/.test(x)) && l.some(x => /1\/60 Madeup Drive.*Ben Invented told you about it/.test(x)) && l.some(x => /45 Invented Street.*linked: neighbour/.test(x)), w + 'tied in with, and why: ' + JSON.stringify(l)); ok((await p.$$eval('#htTies [data-tieoff]', x => x.length)) === 1, w + 'only his own can be taken off');
    ok(!(await T.side()), w + 'no sideways page');
    // off, and back
    await p.click('[data-tieoff="TI1"]'); await T.wait(500); ok((await ties()).length === 2 && /9 Pretend Road, St Clair taken off/.test(await T.txt('.ht-off')), w + 'taken off, and says so'); ok(await p.evaluate(() => document.activeElement && document.activeElement.matches('[data-tieundo]')), w + 'Undo is next to hand');
    await p.click('[data-tieundo="TI1"]'); await T.wait(500); ok((await ties()).length === 3 && !(await T.has('.ht-off')), w + 'Undo puts it back');
    await p.click('[data-tieoff="TI1"]'); await T.wait(400); await p.reload(); await T.wait(1500); ok((await ties()).length === 2 && await T.has('#htOff') && /Taken off 1/.test(await T.txt('#htOff summary')), w + 'kept as ended, with Undo still there after coming back'); await p.click('#htOff summary'); await p.click('[data-tieundo="TI1"]'); await T.wait(500); ok((await ties()).length === 3, w + 'and it works there too');
    // add
    await p.click('[data-tieadd]'); await T.wait(500); const op = () => T.all('.ht-opt'); let o = out.options = await op(); ok(o.length === 7 && /Same suburb/.test(o[0]) && !o.some(x => /201 Sample|9 Pretend/.test(x)), w + 'homes nearby first, never itself or one tied by hand: ' + JSON.stringify(o)); await shot(T, `tie-in-${width}-${scheme}`); ok(!(await T.side()), w + 'no sideways page in the sheet');
    await p.click('#htGo'); await T.wait(150); ok(/Choose the home first/.test(await said()), w + 'asks for the home'); await p.fill('#htQ', 'nowhere'); await T.wait(150); ok((await op()).length === 1, w + 'found by its address'); await p.click('.ht-opt'); await p.click('#htGo'); await T.wait(150); ok(/Say how they are tied/.test(await said()) && await p.evaluate(() => document.activeElement.id) === 'htW', w + 'and how');
    await p.fill('#htW', 'Her brother, <b>who</b> may buy it'); await p.click('#htGo'); await T.wait(700); l = await ties(); ok(l.length === 4 && l.some(x => /22 Nowhere Lane.*Her brother, <b>who<\/b> may buy it/.test(x)) && !(await T.has('#htAdd')), w + 'tied in, his words as he wrote them: ' + JSON.stringify(l));
    // each opens that home, and the tie reads from the other end
    await p.locator('#htTies a', { hasText: '22 Nowhere Lane' }).click(); await T.wait(1300); ok(/properties\/R6\/timeline\/chart$/.test(p.url()) && (await ties()).some(x => /201 Sample Road.*Her brother/.test(x)), w + 'the other home says it too: ' + p.url()); ok(/Nothing coming up/.test(await T.txt('#htTp')), w + 'no touch points says so');
    await T.go('properties/P2/timeline', 1300); l = out.p2 = await ties(); ok(l.some(x => /14 Example Road.*Ana Sample/.test(x)) && l.some(x => /201 Sample Road.*Ben Invented.*neighbour/.test(x)), w + 'the same person, and two people linked: ' + JSON.stringify(l));
    // nothing new on the lead page
    await T.go('leads/L10', 1300); ok(!(await T.has('#htHome')) && !(await T.has('.tlg-mark')) && !(await T.has('.ht-ties')) && !/Tied in with/.test(await said()), w + 'nothing of it on the lead page');
    await T.ctx.close(); }
  // an earlier round has none of it: touch points and ties are about now
  { const seed = () => { const s = H.seed(), x = H.line('P1', 9, { 1: [-900, -800, true], 5: [-800, -770, true] }, { cycle: 1, closed_at: H.ago(700) }); const t = s.property_timelines.find(t => t.property_id === 'P1'); t.cycle = 2; x.t.id = 'TP1old'; x.s.forEach(r => { r.timeline_id = 'TP1old'; }); s.property_timelines.push(x.t); s.timeline_stages.push(...x.s); return s; };
    const T = await H.open(b, { width: 390, scheme: 'light', errs, seed }); await T.go('properties/P1/timeline', 1300); ok(await T.has('#htHome'), 'this round has them'); const has = await T.p.evaluate(() => { const c = [...document.querySelectorAll('#tlPage select, #tlPage a, #tlPage button')].find(e => /round|earlier|time round/i.test(e.textContent)); if (!c) return null; if (c.tagName === 'SELECT') { c.value = 'TP1old'; c.dispatchEvent(new Event('change', { bubbles: true })); } else c.click(); return c.tagName; }); await T.wait(1300); out.round = has;
    ok(has && await T.has('#tlGantt') && !(await T.has('#htHome')) && !(await T.has('.tlg-mark')), 'an earlier round has none: ' + has); await T.ctx.close(); }
  // a refusal is said, and a database without 084
  { const T = await H.open(b, { width: 390, scheme: 'light', errs }); await T.p.evaluate(() => localStorage.setItem('mockNo084', '1')); await T.go('properties/P1/timeline/chart', 1300); ok(await T.has('#tlGantt') && !(await T.has('#htHome')) && !(await T.has('.tlg-mark')) && !(await T.has('.ht-key')), 'without 084 the page is as it was'); await T.ctx.close(); }
  // only his: every call is in the portal's own file, and the sellers' pages have no way to it
  { const fs = require('fs'), src = path.join(__dirname, '..', 'src'); const who = fs.readdirSync(src).filter(f => f.endsWith('.js') && /agent_home_t/.test(fs.readFileSync(path.join(src, f), 'utf8'))); out.who = who; ok(who.join() === 'pipeline-time.js', 'the functions are asked for in one place: ' + who); }
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.error(e); process.exit(1); });
