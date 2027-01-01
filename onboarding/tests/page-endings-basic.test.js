// How a basic appraisal ends while Tim presents it (127; 31 December 2026: "if you've started one for that home" it goes on to the agreement, if not it ends at the
// documents). Made-up home, owner and sales, against the mock database. Screenshots: tests/out/campaign_end_basic_*.png
const Q0 = require('./quick-kit.js'), path = require('path'), errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); };
(async () => {
  const b = await Q0.chromium.launch();
  // ── D. a basic appraisal: it ends on the way to the agreement once one is started for that home, and at the documents when there is none ──
  for (const scheme of ['light', 'dark']) {
    const Q = await Q0.quick(b, errs, { scheme }), q = Q.p, end = () => q.evaluate(() => { const d = document.querySelector('.apv-doc'), e0 = d.lastElementChild, l = e0.dataset.page === 'price' ? e0.lastElementChild : e0; return { cls: l.className, words: l.textContent.replace(/\s+/g, ' ').trim(), docs: !!d.querySelector('[data-quiet]'), h: (l.querySelector('a') || l).getBoundingClientRect().height }; });
    const edit = f => q.evaluate(f => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', f))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, f); await Q.begin(); await Q.list(); await Q.range(); await Q.k.wait(1500); const id = (await Q.newest('appraisal_views')).id, ags = async () => (await Q.db()).agreements.length, n0 = await ags();
    await Q.k.go(`appraisals/${id}/present`, 2200); let e = await end(); out[scheme + ' basic'] = e; expect(/apv-next/.test(e.cls) && e.words === 'When you\'re readyOn to the agreement' && e.docs && e.h >= 44, 'a short one ends on the agreement, started or not: ' + JSON.stringify(e)); expect((await ags()) === n0, 'and presenting it starts nothing'); await Q.look('presenting a basic one');
    await q.evaluate(() => window.scrollTo(0, document.body.scrollHeight)); await Q.k.wait(300); await q.screenshot({ path: path.join(__dirname, 'out', `campaign_end_basic_390_${scheme}.png`) });
    await q.click('.apv-next a'); await q.waitForSelector('#qaGive'); const ag = (await Q.newest('agreements')).id; await Q.at(new RegExp(`/quick/${ag}/appraisal$`)); expect((await ags()) === n0 + 1 && !(await q.evaluate(() => document.body.classList.contains('apv-present'))), 'not given yet: its agreement is started, at the page that gives it to them');
    await edit(`const g = d.agreements.slice(-1)[0]; g.config = Object.assign({}, g.config, { appr: 'done' });`); await Q.k.go(`appraisals/${id}/present`, 2200); await q.click('.apv-next a'); await Q.at(new RegExp(`/quick/${ag}/table$`)); expect((await ags()) === n0 + 1 && await q.isVisible('.qk-rows') && !(await q.evaluate(() => document.body.classList.contains('apv-present'))), 'given: straight to the agreement, the same one');
    await edit(`d.agreements.slice(-1)[0].status = 'sent';`); await Q.k.go(`appraisals/${id}/present`, 2200); e = await end(); expect(/apv-docs/.test(e.cls), 'with them to sign already: it ends at the documents: ' + JSON.stringify(e));
  }
  await b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
