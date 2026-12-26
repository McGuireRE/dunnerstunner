// Tim, 27 December 2026 ("I've seen this a few times on various Pages can you look into it"): "Still loading" came up on a page he had
// only just tapped, because the 20 seconds were counted once, from the opening of the portal, and the page's answer was then thrown away.
// Each wait now has its own 20 seconds, and a late answer still draws the page. Real time, so about 50 seconds. SHOTS_DIR=folder keeps pictures.
const { chromium } = require('playwright'), path = require('path'), H = require('./tiles-help.js');
const errs = [], out = {}, SHOTS = process.env.SHOTS_DIR || '';
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  const slow = (T, ms) => T.p.evaluate(v => v ? localStorage.setItem('mockReadDelay', v) : localStorage.removeItem('mockReadDelay'), ms ? 'appraisal_views:' + ms : '');
  const state = T => T.p.evaluate(() => ({ at: location.pathname, slow: !!document.querySelector('#slowBoot'), loading: !!document.querySelector('#main > .loading'), list: !!document.querySelector('#apvList') }));
  const tap = T => T.p.evaluate(() => document.querySelector('#pNav a[data-plink="appraisals"]').click());

  await Promise.all([
    // 1. tapped 18 seconds after opening, answered 5 seconds later: 20 seconds after opening falls inside that wait
    (async () => { const T = await H.open(b, { width: 390, scheme: 'dark', errs, scale: SHOTS ? 2 : 1 }), t0 = Date.now(); await T.go('', 1500); ok(await T.has('#pHome'), '1: Home is open');
      await slow(T, 5000); await T.wait(Math.max(0, 18000 - (Date.now() - t0))); await tap(T); await T.wait(4000);
      out.during = await state(T); if (SHOTS) await T.p.screenshot({ path: path.join(SHOTS, 'tap-at-18s-during.png') });
      ok(out.during.loading && !out.during.slow, '1: a page tapped 4 seconds ago is just loading: ' + JSON.stringify(out.during));
      await T.wait(3500); out.after = await state(T); if (SHOTS) await T.p.screenshot({ path: path.join(SHOTS, 'tap-at-18s-after.png') });
      ok(out.after.list && !out.after.slow && /\/appraisals$/.test(out.after.at), '1: and it opens when its answer comes: ' + JSON.stringify(out.after));
      await T.ctx.close(); })(),
    // 2. a page that really is slow says so after its own 20 seconds, and still opens when the answer comes
    (async () => { const T = await H.open(b, { width: 390, scheme: 'light', errs, scale: SHOTS ? 2 : 1 }); await T.go('', 3000);
      await slow(T, 26000); await tap(T); await T.wait(17500); const early = await state(T); ok(early.loading && !early.slow, '2: nothing said before its 20 seconds: ' + JSON.stringify(early));
      await T.wait(5000); out.slow = await state(T); if (SHOTS) await T.p.screenshot({ path: path.join(SHOTS, 'really-slow.png') });
      ok(out.slow.slow && !(await T.p.isVisible('#main > .loading')) && (await T.p.isVisible('#slowReload')) && !(await T.side()), '2: Still loading, with Reload, and no "Loading..." beside it: ' + JSON.stringify(out.slow));
      await T.wait(6000); out.late = await state(T); ok(out.late.list && !out.late.slow, '2: the late answer still opens the page: ' + JSON.stringify(out.late));
      // Reload works, and the page comes straight up
      await slow(T, 24000); await T.p.reload(); await T.p.waitForSelector('#slowReload', { timeout: 26000 }); await slow(T, 0);
      await Promise.all([T.p.waitForNavigation(), T.p.click('#slowReload')]); await T.wait(2000); const r = await state(T); ok(r.list && !r.slow, '2: Reload opens the page: ' + JSON.stringify(r));
      await T.ctx.close(); })()]);
  await b.close();
  console.log(JSON.stringify({ errs, out }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
