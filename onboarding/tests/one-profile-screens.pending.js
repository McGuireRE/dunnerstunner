// The screens' checks for ONE-PROFILE-PLAN.md, written ahead of the build. NOT run by run-all.js until it is renamed one-profile-screens.test.js, which is
// part of building the screens. Needs tests/tiles-help.js (Pipeline views, 081) and, in mock.js, stand-ins for 105 and 106's functions that
// answer as the database does. People and homes are tiles-help's invented ones: Ana (C1) sells R1 (L1) and buys (L2); Ben (C2) and Eve (C5) share L6 on R5; L3
// is a home with no owner; Dev (C4) is a contact on a file.
// The names the page must carry: [data-pf-head] the header, [data-pf-circle], [data-pf-name], [data-goal="<lead>"] (a details), #pfTexts, #pfConnect, #pfUndo,
// [data-pf-pictures], [data-pf-people] on a home's page.
const { open, PB, launch } = require('./tiles-help.js');
const errs = [], out = { errs }, ok = (c, m) => { if (!c) errs.push(m); };
(async () => {
  const b = await (launch ? launch() : require('playwright').chromium.launch());
  try {
    for (const [width, scheme] of [[390, 'light'], [390, 'dark'], [1280, 'light']]) {
      const o = await open(b, { width, scheme, errs }), p = o.page || o, at = () => new URL(p.url()).pathname.replace(/^.*?\/portal\//, '');
      const to = async (h, wait) => { await p.goto(PB + h); await p.waitForSelector(wait || '[data-pf-name]', { timeout: 8000 }); };
      const name = () => p.textContent('[data-pf-name]').then(t => t.trim());
      const flat = async m => ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), m + ' scrolls sideways at ' + width);
      // every way in lands on the one page
      for (const from of ['leads', 'people', 'properties/R1', 'leads/L1', 'leads/L2', 'people/C1/goals/L2']) {
        await to(from, from.includes('/') ? '[data-pf-name]' : '.tile, [data-tile]');
        if (!/^(leads|people)\//.test(from)) await p.getByText('Ana Sample', { exact: false }).first().click();
        await p.waitForFunction(() => /Ana Sample/.test((document.querySelector('[data-pf-name]') || {}).textContent || ''), null, { timeout: 8000 }).catch(() => {});
        ok(await name() === 'Ana Sample' && /^people\/C1/.test(at()), from + ' landed on ' + at());
      }
      ok(await p.$eval('[data-goal="L2"]', e => e.open), 'the goal named in the address isn\'t open'); await flat('person');
      await to('leads/L1'); await p.goBack().catch(() => {}); ok(!/^leads\/L1$/.test(at()), 'Back bounces through the old lead address');
      // one of everything
      await to('people/C1'); for (const t of ['Contact', 'Notes', 'Properties']) ok(await p.locator('h2, h3, summary', { hasText: new RegExp('^\\s*' + t + '\\s*$') }).count() === 1, t + ' isn\'t there exactly once');
      ok(await p.locator('#pfTexts').count() === 1 && (await p.locator('#pfTexts').boundingBox()).y < 1100, 'the texts switch isn\'t near the top');
      // connected and back
      await p.click('#pfConnect'); await p.waitForSelector('#pfUndo'); await p.click('#pfUndo'); await p.waitForSelector('#pfConnect');
      // two owners, one goal; no owner; a file
      for (const c of ['C2', 'C5']) { await to('people/' + c); ok(await p.locator('[data-goal="L6"]').count() === 1, c + ' doesn\'t show the shared goal'); }
      await to('leads/L3'); ok(/^properties\/R2/.test(at()), 'a home with no owner landed on ' + at()); await flat('home');
      await to('properties/P1'); ok(await p.locator('[data-pf-people] a[href*="people/C4"]').count() === 1, 'the owner\'s name on a file isn\'t a link');
      // pictures: none, one, two; header full width; a video is muted, looped, with one Pause
      await to('people/C1'); const head = await p.locator('[data-pf-head]').boundingBox(); ok(head && head.x <= 0.5 && head.width >= await p.evaluate(() => document.documentElement.clientWidth) - 1, 'the header isn\'t full width');
      await to('people/C2'); ok(/^[A-Z]{1,2}$/.test((await p.textContent('[data-pf-circle]')).trim()), 'no photo, and no initials');
      await p.evaluate(() => { const v = [...document.querySelectorAll('[data-pf-head] video, [data-pf-circle] video')]; window.__v = v.every(x => x.muted && x.loop && x.playsInline); }); ok(await p.evaluate(() => window.__v), 'a video with sound, or not looped');
      for (const list of ['leads', 'people', 'properties']) { await to(list, '.tile, [data-tile]'); ok(await p.locator('video').count() === 0, list + ' loads a video'); await flat(list); }
      await (o.ctx || p.context()).close();
    }
  } catch (e) { errs.push(String(e.message || e).split('\n')[0]); }
  await b.close(); console.log(JSON.stringify(out, null, 1));
})();
