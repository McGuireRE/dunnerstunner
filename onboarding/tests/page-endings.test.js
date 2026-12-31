// How pages end (Tim, 31 December 2026): the last thing on a page is a clear button, never a lone red link. A. Presenting: nothing of Tim's under the
// sellers' page, and Finish in the top bar, in reach wherever the page is scrolled to. B. The steps list ends on a button. C. The marketing packages
// page on a phone: the button on its own row, the company line under it. Invented data only. Screenshots: tests/out/campaign_end_*.png
const K = require('./campaign-seed.js'); const PK = 'https://packages.dunnerstunner.co.nz', { AV, TIM, PB, wait, signIn, side, shot, has, text } = K; const out = {}; const fs = require('fs'), path = require('path');
(async () => {
  const X = await K.open(), { expect, errs } = X;
  for (const [w, scheme] of [[390, 'light'], [390, 'dark'], [1280, 'light']]) {
    const A = await X.mk(w, scheme); await A.ctx.addInitScript(() => document.addEventListener('DOMContentLoaded', () => { const s = document.getElementById('bothPages'); if (s) s.remove(); }));   // one page at a time, as on the screen
    const p = A.p, at = `${w} ${scheme}: `, snap = n => p.screenshot({ path: path.join(__dirname, 'out', `campaign_end_${n}_${w}_${scheme}.png`) });
    await signIn(p, TIM, K.SEED()); await K.ready(p);
    // ── A ──
    await p.goto(PB + 'appraisals/' + AV + '/present'); await p.waitForSelector('.apv-fin'); await wait(p, 1500); await snap('present_top');
    await p.evaluate(() => window.scrollTo(0, document.body.scrollHeight)); await wait(p, 400);
    const f = await p.evaluate(() => { const e = document.querySelector('.apv-fin'), r = e.getBoundingClientRect(), t = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2); return { n: document.querySelectorAll('.apv-fin').length, h: r.height, top: r.top, over: !!t && e.contains(t), words: e.textContent, last: document.querySelector('#apvPage').lastElementChild.className }; });
    out[at + 'finish'] = f; expect(f.n === 1 && f.words === 'Finish' && f.h >= 44 && f.top >= 0 && f.top < 120 && f.over && /theme-float/.test(f.last), at + 'Finish is in reach at the foot of the page: ' + JSON.stringify(f));
    expect(!(await has(p, '.apv-exit, #apReadGo, #apTimRead')) && !(await side(p)), at + 'nothing of his under it, and no sideways scroll'); await snap('present_foot');
    await p.click('.apv-fin'); await wait(p, 900); expect(await p.evaluate(() => location.pathname) === '/portal/appraisals/' + AV && await has(p, '#apTimRead'), at + 'Finish opens his own page, with his read on it');
    // the next step is the last thing on each page, on his own page and presenting
    await p.goto(PB + 'appraisals/' + AV + '/present'); await p.waitForSelector('.apv-next'); await wait(p, 1200);
    for (const n of [1, 2, 3]) { if (n > 1) await p.click(`.apv-pages [data-apv-page="${n}"]`); await wait(p, 500); const e = await p.evaluate(() => { const vis = [...document.querySelectorAll('.apv-doc > .apv-page, .apv-doc > .apv-docs')].filter(x => x.offsetParent && x.getBoundingClientRect().height > 1); return { last: vis[vis.length - 1].firstElementChild.className || Object.keys(vis[vis.length - 1].firstElementChild.dataset).join(), order: vis.map(x => x.className + (x.dataset.page || '')).join(' ') }; });
      out[at + 'page ' + n] = e; expect(new RegExp(['', '^apv-next', 'apv-cp|qa-box', 'apv-page-h'][n]).test(e.last) && (n === 3 ? e.order === 'apv-page no-print3' : e.order.indexOf('apv-docs') > 0), at + `page ${n} ends on its next step, the documents above it (page three is the fee and the agreement alone): ` + JSON.stringify(e)); expect(!(await side(p)), at + `page ${n}: no sideways scroll`);
      if (n === 3) expect(await p.evaluate(() => !document.querySelector('.apv-jump').offsetParent && document.querySelector('[data-signup-box]').getBoundingClientRect().top < 420), at + 'page three opens on its own content');
      await p.evaluate(() => (document.querySelector('.apv-doc').dataset.on === '3' ? document.querySelector('.apv-pages') : document.querySelector('.apv-docs')).scrollIntoView({ block: 'start' })); await p.evaluate(() => window.scrollBy(0, -130)); await wait(p, 200); await snap('docs_p' + n); }
    // printing the agreement page prints it alone; printing the appraisal prints the rest, once
    await p.emulateMedia({ media: 'print' }); const pr = on => p.evaluate(on => { document.documentElement.classList.toggle('sg-print', on); const r = [...document.querySelectorAll('.apv-doc > .apv-page, .apv-doc > .apv-docs')].filter(x => x.getBoundingClientRect().height > 1).map(x => x.dataset.page || 'docs').join(); document.documentElement.classList.remove('sg-print'); return r; }, on);
    out[at + 'print'] = [await pr(true), await pr(false)]; expect(out[at + 'print'][0] === '3' && /^1,2,docs(,1)?,2$/.test(out[at + 'print'][1]), at + 'printed: ' + out[at + 'print'].join(' and ')); await p.emulateMedia({ media: 'screen' });
    await p.click('.apv-pages [data-apv-page="1"]'); await wait(p, 300); expect(await text(p, '.apv-next button') === 'Customising Your Campaign', at + 'Tim\'s words'); await p.click('.apv-next button'); await wait(p, 300); expect(await p.evaluate(() => document.querySelector('.apv-doc').dataset.on) === '2', at + 'and it opens page two');
    expect(await p.evaluate(() => [...document.querySelectorAll('.apv-doc-i')].every(i => { const b = i.querySelector('.apv-doc-btn').getBoundingClientRect(), t = i.querySelector('.apv-doc-t').getBoundingClientRect(); return b.height >= 44 && b.left >= t.right - 1 && b.width < 140; })), at + 'each document is one row, its button beside it');
    // an answer typed just before Finish is saved, and in his read
    await p.goto(PB + 'appraisals/' + AV + '/present'); await p.waitForSelector('[data-qa-box="heard"] [data-qb-who="all"], [data-qa-box="heard"] [data-qb-who]'); await wait(p, 1200); await p.evaluate(() => [...document.querySelectorAll('[data-qa-box="heard"] [data-qb-who]')].pop().click()); await wait(p, 500); await p.fill('#qb_pri_prompt_t', 'CM typed then finished'); await p.click('.apv-fin'); await p.waitForSelector('#apTimRead'); await wait(p, 1500);
    expect(((await K.db(p)).qa_answers || []).some(a => JSON.stringify(a.value).includes('CM typed then finished')), at + 'an answer typed just before Finish is saved');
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
