// How pages end (Tim, 31 December 2026): the last thing on a page is a clear button, never a lone red link. A. Presenting: nothing of Tim's under the
// sellers' page, and Finish in the top bar, in reach wherever the page is scrolled to. B. The steps list ends on a button. C. The marketing packages
// page on a phone: the button on its own row, the company line under it. Invented data only. Screenshots: tests/out/campaign_end_*.png
const K = require('./campaign-seed.js'); const PK = 'https://packages.dunnerstunner.co.nz', { AV, TIM, PB, wait, signIn, side, shot, has, text } = K; const out = {}; const fs = require('fs'), path = require('path');
(async () => {
  const X = await K.open(), { expect, errs } = X;
  for (const [w, scheme] of [[390, 'light'], [390, 'dark'], [1280, 'light']]) {
    const A = await X.mk(w, scheme), p = A.p, at = `${w} ${scheme}: `, snap = n => p.screenshot({ path: path.join(__dirname, 'out', `campaign_end_${n}_${w}_${scheme}.png`) });
    await signIn(p, TIM, K.SEED()); await K.ready(p);
    // ── A ──
    await p.goto(PB + 'appraisals/' + AV + '/present'); await p.waitForSelector('.apv-fin'); await wait(p, 1500); await snap('present_top');
    await p.evaluate(() => window.scrollTo(0, document.body.scrollHeight)); await wait(p, 400);
    const f = await p.evaluate(() => { const e = document.querySelector('.apv-fin'), r = e.getBoundingClientRect(), t = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2); return { n: document.querySelectorAll('.apv-fin').length, h: r.height, top: r.top, over: !!t && e.contains(t), words: e.textContent, last: document.querySelector('#apvPage').lastElementChild.className }; });
    out[at + 'finish'] = f; expect(f.n === 1 && f.words === 'Finish' && f.h >= 44 && f.top >= 0 && f.top < 120 && f.over && /theme-float/.test(f.last), at + 'Finish is in reach at the foot of the page: ' + JSON.stringify(f));
    expect(!(await has(p, '.apv-exit, #apReadGo, #apTimRead')) && !(await side(p)), at + 'nothing of his under it, and no sideways scroll'); await snap('present_foot');
    await p.click('.apv-fin'); await wait(p, 900); expect(await p.evaluate(() => location.pathname) === '/portal/appraisals/' + AV && await has(p, '#apTimRead'), at + 'Finish opens his own page, with his read on it');
    // ── B ──
    await p.goto(PB + 'appraisals/' + AV + '/steps'); await p.waitForSelector('#stFoot a'); expect(await text(p, '#stFoot') === 'Everything on one page' && await p.evaluate(() => { const e = document.querySelector('#stFoot a'); return e.classList.contains('ghost') && e.getBoundingClientRect().height >= 44; }), at + 'the steps end on a button'); await shot(p, '#stFoot', `end_steps_${w}_${scheme}`);
    // ── C ──
    if (scheme === 'light') {
      await A.ctx.route(PK + '/', r => r.fulfill({ contentType: 'text/html', body: fs.readFileSync(path.join(__dirname, '..', '..', 'index.html'), 'utf8') }));
      await p.goto(PK + '/'); await wait(p, 700); const c = await p.evaluate(() => { const b = document.querySelector('.cover-cta').getBoundingClientRect(), t = document.querySelector('.cover-bottom p').getBoundingClientRect(), f = document.querySelector('.cover-bottom').getBoundingClientRect(); return { b: [b.left, b.top, b.width, b.height].map(Math.round), t: [t.left, t.top, t.width, t.height].map(Math.round), f: Math.round(f.width), clear: (() => { window.scrollTo(0, document.documentElement.scrollHeight); const q = document.querySelector('.print-fab'), z = document.querySelector('.cover-bottom p').getBoundingClientRect(); return !q || q.getBoundingClientRect().top >= z.bottom; })() }; });
      out[at + 'packages'] = c; expect(w > 700 ? Math.abs((c.b[1] + c.b[3] / 2) - (c.t[1] + c.t[3] / 2)) < 4 : c.b[2] >= c.f - 60 && c.t[1] >= c.b[1] + c.b[3] && c.clear, at + (w > 700 ? 'packages: side by side, as before: ' : 'packages: the button fills its row, the line under it: ') + JSON.stringify(c)); await shot(p, '.cover-bottom', `end_packages_${w}`);
    }
    await A.ctx.close();
  }
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
