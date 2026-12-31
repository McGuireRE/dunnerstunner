// The downloaded sealed copy of an appraisal sent with separate pages (looks 16 and up) shows every page, not only page one: the file has no tabs to
// turn them with (1 January 2027). Only the file: the copy on the screen still opens on page one, and nothing sent or sealed changes. A copy from before
// there were pages is as it was. Invented data only. Pictures: tests/out/saved_*.
const fs = require('fs'), path = require('path'), K = require('./campaign-seed.js'); const { AV, TIM, PB, wait, db, edit, signIn } = K; const out = {}; let errs = [];
(async () => {
  const X = await K.open(), { expect } = X; errs = X.errs; const p = (await X.mk(390)).p, copy = PB + 'appraisals/' + AV + '/copy';
  await signIn(p, TIM, K.SEED()); await K.ready(p); await K.send(p);
  const now = (await db(p)).appraisal_snapshots[0].content.look; expect(now >= 18, 'sent with separate pages: ' + now);
  // what a page shows: each part with its page, and whether it is on show; every section heading; anything left to tap
  const seen = f => f.evaluate(() => { const on = x => x.offsetHeight > 0, doc = document.querySelector('.apv-doc'); return { on: [...new Set([...doc.querySelectorAll('.apv-page')].filter(on).map(x => x.dataset.page))].sort().join(), hidden: [...doc.querySelectorAll('.apv-page, h2')].filter(x => x.textContent.trim() && !on(x)).map(x => (x.dataset.page || '') + x.textContent.slice(0, 40)),
    heads: [...doc.querySelectorAll('h2')].filter(on).map(x => x.textContent.trim()), taps: doc.querySelectorAll('button, .apv-pages, .apv-next').length, wide: document.documentElement.scrollWidth > 390, price: /\$520,000/.test(doc.innerText) }; });
  for (const look of [...new Set([15, 16, 17, 18, 19, now])].filter(l => l <= now)) {
    await edit(p, `d.appraisal_snapshots[0].content.look = ${look};`); const was = JSON.stringify((await db(p)).appraisal_snapshots);
    await p.goto(copy); await wait(p, 1800); await p.evaluate(() => { const s = document.getElementById('bothPages'); if (s) s.remove(); });   // the shared style that shows both would go into the file too
    const screen = await seen(p), [dl] = await Promise.all([p.waitForEvent('download', { timeout: 15000 }), p.click('#apvSealDown')]), html = fs.readFileSync(await dl.path(), 'utf8');
    for (const scheme of look === 18 ? ['light', 'dark'] : ['light']) {
      const { ctx, p: f } = await X.mk(390, scheme); await f.setContent(html); await f.evaluate(() => { const s = document.getElementById('bothPages'); if (s) s.remove(); }); const s = await seen(f); out[look + scheme] = Object.assign({ screen: screen.on }, s);
      if (look < 16) expect(s.on === '' && s.heads.length > 3 && !s.hidden.length, look + ': one long page, as it was: ' + JSON.stringify(s));
      else { expect(screen.on === '1', look + ': on the screen it still opens on page one: ' + screen.on); expect(s.on === (look >= 20 ? '1,2,price' : '1,2'), look + ' ' + scheme + ': the file shows every page: ' + s.on);
        expect(!s.hidden.length && s.heads.includes('What it takes to get it seen'), look + ': nothing in it is hidden: ' + s.hidden); }
      expect(!s.taps && !s.wide && s.price, look + ' ' + scheme + ': nothing to tap that does nothing, no sideways scroll, the price there: ' + JSON.stringify([s.taps, s.wide, s.price]));
      if (look === 18) await f.screenshot({ path: path.join(__dirname, 'out', 'saved_' + scheme + '_390.png'), fullPage: true }); await ctx.close(); }
    expect(JSON.stringify((await db(p)).appraisal_snapshots) === was, look + ': what was sent and sealed is untouched');
  }
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), out, errs: errs.concat('crashed') })); process.exit(1); });
