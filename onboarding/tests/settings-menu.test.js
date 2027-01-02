// "My settings", behind Tim's picture (SETTINGS-MENU-PLAN.md), against the mock database with made-up people and places. Covers: all
// eighteen rows open their page; the groups fold, one at a time, folded again on reopening; 44 px rows; no sideways scroll at 360 and
// 390; a short screen reaches Sign out; a laptop shows everything unfolded; Escape and focus; dark; unsaved words; Offer settings and
// the Clause library as pages of their own; the home's Offers tile; no fold of libraries left on Appraisals.
const path = require('path'), fs = require('fs');
const K = require('./diary-kit.js'), { ID, seed } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
fs.mkdirSync(path.join(__dirname, 'out'), { recursive: true });
const PAGES = [
  ['Appraisals', [['appraisals/templates', 'Templates'], ['appraisals/questions', 'Questions'], ['appraisals/documents', 'Standard documents'], ['appraisals/reviews', 'Google reviews'], ['appraisals/headers', 'Header library'], ['appraisals/examples', 'Example pictures']]],
  ['Fees, offers and timelines', [['settings/fee', 'Your usual fee'], ['settings/timeline', 'Timeline templates'], ['settings/offers', 'Offer settings'], ['settings/clauses', 'Clause library']]],
  ['Reports and sales', [['settings/report-picture', 'Sales report picture'], ['area-reports/links', 'Report links and QR codes'], ['appraisals/sales', 'Sales library'], ['appraisals/for-sale', 'For-sale list'], ['appraisals/market', 'Market figures']]],
  ['Connections', [['claude', 'Claude'], ['settings/dwellhub', 'DwellHub'], ['leads/lockedon', 'LockedOn']]],
];
const shown = (p, s) => p.$$eval(s, l => l.filter(e => e.getClientRects().length).length);
const small = (p, s) => p.$$eval(s, l => l.filter(e => e.getClientRects().length).map(e => [e.textContent.trim().slice(0, 30), Math.round(e.getBoundingClientRect().height)]).filter(x => x[1] < 44));
const open = async p => { if (!(await p.isVisible('#acctMenu'))) await p.click('#acctBtn'); };
const group = async (p, name) => { await open(p); const b = `#acctMenu .acct-g:has-text("${name}")`; if (await p.getAttribute(b, 'aria-expanded') !== 'true') await p.click(b); };
const row = (p, a) => p.click(`#acctMenu a[data-plink="${a}"]`);
// is the thing at its own middle, on the screen and not under a bar?
const reach = (p, s) => p.$eval(s, e => { e.scrollIntoView({ block: 'nearest' }); const r = e.getBoundingClientRect(), at = document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2); return r.top >= 0 && r.bottom <= window.innerHeight && (at === e || e.contains(at)); });
const inside = p => p.$eval('#acctMenu', m => { const r = m.getBoundingClientRect(); return r.left >= 0 && r.right <= document.documentElement.clientWidth && r.bottom <= window.innerHeight && m.scrollWidth <= m.clientWidth + 1; });

(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };

  await part('1 the menu', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go('');
    await p.click('#acctBtn');
    expect(await text('#acctMenu .acct-title') === 'My settings', '1: the title');
    const drawn = await p.$$eval('#acctMenu .acct-group', l => l.map(g => [g.querySelector('.acct-g span').textContent, [...g.querySelectorAll('a')].map(a => [a.getAttribute('data-plink'), a.textContent]), +g.querySelector('.acct-g small').textContent]));
    expect(JSON.stringify(drawn.map(x => x.slice(0, 2))) === JSON.stringify(PAGES) && drawn.every(x => x[2] === x[1].length), '1: four groups, their pages in order, each counted: ' + JSON.stringify(drawn));
    expect(JSON.stringify(await p.$$eval('#acctMenu .acct-foot > *', l => l.map(x => x.textContent))) === JSON.stringify(['About and contact', 'Lock and sign-in code', 'Dark mode', 'Sign out']), '1: then About, the lock, the switch and Sign out');
    const state = () => p.$$eval('#acctMenu .acct-group', l => l.map(g => g.querySelector('.acct-g').getAttribute('aria-expanded') + ':' + !!g.querySelector('a').getClientRects().length).join());
    const FOLDED = 'false:false,false:false,false:false,false:false';
    expect(await state() === FOLDED && !(await shown(p, '#acctMenu .acct-gh')), '1: all folded: ' + await state());
    await p.click('#acctMenu .acct-g >> nth=0'); expect(await state() === 'true:true,false:false,false:false,false:false', '1: one opens');
    await p.click('#acctMenu .acct-g >> nth=2'); expect(await state() === 'false:false,false:false,true:true,false:false', '1: one at a time');
    await p.click('#acctMenu .acct-g >> nth=2'); expect(await state() === FOLDED, '1: and shuts again');
    await p.click('#acctMenu .acct-g >> nth=1'); await p.keyboard.press('Escape');
    expect(!(await p.isVisible('#acctMenu')) && await p.evaluate(() => document.activeElement.id) === 'acctBtn' && await p.getAttribute('#acctBtn', 'aria-expanded') === 'false', '1: Escape shuts it and gives focus back');
    await p.keyboard.press('Enter'); expect(await p.isVisible('#acctMenu') && await state() === FOLDED, '1: folded again on reopening');
    await p.focus('#acctMenu .acct-g >> nth=3'); await p.keyboard.press('Enter'); await p.keyboard.press('Tab');
    expect(await p.evaluate(() => document.activeElement.getAttribute('data-plink')) === 'claude', '1: by keyboard, into the group it opened');
    await p.click('main', { position: { x: 5, y: 400 } }).catch(() => { }); await p.mouse.click(4, 600);
    expect(!(await p.isVisible('#acctMenu')), '1: a tap elsewhere shuts it');
    for (const w of [390, 360]) {
      await p.setViewportSize({ width: w, height: 844 }); await open(p);
      for (let i = 0; i < 4; i++) {
        await p.click(`#acctMenu .acct-g >> nth=${i}`);
        const s = await small(p, '#acctMenu :is(a, button)');
        expect(!s.length, `1: ${w}: 44 px rows: ${JSON.stringify(s)}`);
        expect(!(await k.side()) && await inside(p), `1: ${w}: group ${i} open, no sideways scroll, inside the screen`);
      }
      const width = await p.$eval('#acctMenu', m => m.getBoundingClientRect().width); expect(width >= w - 40, `1: ${w}: the menu spans the screen less a small margin: ${width}`);
      await p.screenshot({ path: path.join(__dirname, 'out', `settings_menu_${w}.png`) });
      await p.keyboard.press('Escape');
    }
    // a short screen: the menu scrolls inside itself, above the portal's own bar
    await p.setViewportSize({ width: 390, height: 600 }); await open(p);
    expect(await reach(p, '#acctOut'), '1: 390 x 600: Sign out is reached, folded');
    await group(p, 'Appraisals');
    expect(await p.$eval('#acctMenu', m => m.scrollHeight > m.clientHeight) && await inside(p) && await reach(p, '#acctOut'), '1: 390 x 600: with a group open it scrolls, and Sign out is reached');
    await p.screenshot({ path: path.join(__dirname, 'out', 'settings_menu_short.png') });
    await p.keyboard.press('Escape');
    // a laptop: four columns, nothing folded, plain headings
    for (const [w, h] of [[1280, 800], [900, 700]]) {
      await p.setViewportSize({ width: w, height: h }); await go(''); await p.click('#acctBtn');
      expect(await shown(p, '#acctMenu .acct-list a') === 18 && !(await shown(p, '#acctMenu .acct-g')) && await shown(p, '#acctMenu [role="heading"].acct-gh') === 4, `1: ${w}: all 18, nothing folded, plain headings`);
      expect(await p.$$eval('#acctMenu .acct-group', l => new Set(l.map(g => Math.round(g.getBoundingClientRect().left))).size === 4 && new Set(l.map(g => Math.round(g.getBoundingClientRect().top))).size === 1), `1: ${w}: four columns`);
      const s = await small(p, '#acctMenu :is(a, button)'); expect(!s.length, `1: ${w}: 44 px rows: ${JSON.stringify(s)}`);
      expect(!(await k.side()) && await inside(p) && await reach(p, '#acctOut') && await reach(p, '#acctMenu a[data-plink="appraisals/templates"]'), `1: ${w}: on the screen, nothing over it`);
      await p.screenshot({ path: path.join(__dirname, 'out', `settings_menu_${w}.png`) });
      await p.keyboard.press('Escape');
    }
    await k.ctx.close();
  });

  await part('2 every row', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go('');
    out.rows = 0;
    for (const [name, pages] of PAGES) for (const [at, title] of pages) {
      await group(p, name); await row(p, at); await wait(900); await p.waitForFunction(() => !document.querySelector('#main > .loading')).catch(() => { });
      const ok = await p.evaluate(() => !document.querySelector('#pMissing') && !document.querySelector('#main > .loading') && document.querySelector('#main').textContent.trim().length > 20);
      expect(await k.where() === at && ok && !(await p.isVisible('#acctMenu')), `2: ${title} opens at ${at}: ${await k.where()} ${(await text('#main')).slice(0, 120)}`);
      expect(!(await k.side()), `2: ${title}: no sideways scroll`); out.rows++;
    }
    expect(out.rows === 18, '2: eighteen rows');
    await group(p, 'Connections'); expect(await p.isVisible('#acctMenu'), '2: the menu on the last of them'); await p.keyboard.press('Escape');
    await p.click('#acctBtn'); await row(p, 'settings/about'); await wait(900);
    expect(await k.where() === 'settings/about' && !!(await p.$('#spPage')), '2: About and contact goes to its edit page');
    await go('appraisals'); expect(!!(await p.$('#apvList')) && !(await p.$('#apvLibs')), '2: no Libraries and settings on Appraisals');
    // an unsaved page asks before leaving, as it does from anywhere else
    await go('settings/clauses'); await p.$eval('[data-tactive="electrical"]', e => e.click());
    k.answer = false; k.asked.length = 0; await group(p, 'Appraisals'); await row(p, 'appraisals/templates'); await wait(700);
    expect(k.asked.length === 1 && /not saved/.test(k.asked[0]) && await k.where() === 'settings/clauses' && !(await p.isVisible('#acctMenu')), '2: an unsaved page asks, and No stays: ' + k.asked);
    k.answer = true; await group(p, 'Appraisals'); await row(p, 'appraisals/templates'); await wait(900);
    expect(await k.where() === 'appraisals/templates', '2: Yes goes');
    await k.ctx.close();
  });

  await part('3 offer settings', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed());
    // the home's tile: its own link, holidays and chattels stay; the rest is a link away
    await go('properties/' + ID.P12 + '/offers'); await p.click('#offSetD summary');
    expect(!!(await p.$('#offProv')) && !!(await p.$('#offChD')) && !(await p.$('#offKs, #offNgLink, #offNgResign, [data-offw], #offWSave')), '3: the tile no longer holds those boxes');
    await p.click('#offSetD a[data-plink="settings/offers"]'); await wait(900);
    expect(await k.where() === 'settings/offers' && !!(await p.$('#ofSet')) && await p.getAttribute('#pUp', 'data-plink') === '', '3: Offer settings, up to Home');
    expect(await p.inputValue('#offKs') === '15' && !(await p.isChecked('#offNgLink')) && !(await p.isChecked('#offNgResign')) && (await p.$$('[data-offw]')).length === 4, '3: the starting values');
    expect(!(await k.side()), '3: no sideways scroll');
    // each part saves
    await p.fill('#offKs', '20'); await p.click('#offKsSave'); await wait(500);
    await p.$eval('#offNgLink', e => e.click()); await wait(400); await p.$eval('#offNgResign', e => e.click()); await wait(400);
    await p.fill('#offW_sale', 'Made-up sale wording for the purchaser.'); await p.click('#offWSave'); await wait(500);
    let d = await k.db(), s = d.offer_settings[0];
    expect(s.ks_warn_working_days === 20 && s.link_changes_default === true && s.resign_every_round === true, '3: days and both ticks saved: ' + JSON.stringify(s));
    expect(d.offer_clauses.some(c => c.key === 'sale' && c.wording === 'Made-up sale wording for the purchaser.'), '3: wording saved');
    await go('settings/offers');
    expect(await p.inputValue('#offKs') === '20' && await p.isChecked('#offNgLink') && await p.inputValue('#offW_sale') === 'Made-up sale wording for the purchaser.', '3: and shown again');
    await p.screenshot({ path: path.join(__dirname, 'out', 'settings_offers.png'), fullPage: true });
    // left unsaved: the words are kept on the phone and come back, as everywhere in the portal
    await p.fill('#offW_technical', 'Half a made-up thought'); k.asked.length = 0; await group(p, 'Appraisals'); await row(p, 'appraisals/templates'); await wait(900);
    await go('settings/offers', 2000); expect(await p.inputValue('#offW_technical') === 'Half a made-up thought', '3: unsaved words are kept and put back: ' + await p.inputValue('#offW_technical'));
    // where the phone can't keep them, leaving asks; once saved it doesn't
    const noStore = () => p.evaluate(() => { const set = Storage.prototype.setItem; Storage.prototype.setItem = function (key, v) { if (String(key).startsWith('mre-keep:')) throw new Error('full'); return set.call(this, key, v); }; localStorage.clearKeep = Object.keys(localStorage).filter(x => x.startsWith('mre-keep:')).forEach(x => localStorage.removeItem(x)); });
    const leave = async () => { k.asked.length = 0; await group(p, 'Fees, offers'); await row(p, 'settings/fee'); await wait(900); };
    for (const [box, words, save] of [['#offW_sdd', 'Another made-up clause wording.', '#offWSave'], ['#offKs', '25', '#offKsSave']]) {
      await go('settings/offers'); await noStore(); await p.fill(box, words); k.answer = false; await leave();
      expect(k.asked.length === 1 && await k.where() === 'settings/offers', `3: ${box} unsaved asks: ${k.asked}`);
      await p.click(save); await wait(600); k.answer = true; await leave();
      expect(!k.asked.length && await k.where() === 'settings/fee', `3: ${box} saved is let go: ${k.asked}`);
    }
    // a read that fails is said, never a starting value shown as his
    for (const table of ['offer_settings', 'offer_clauses']) {
      await go(''); await k.set({ mockFailTable: table }); await group(p, 'Fees, offers'); await row(p, 'settings/offers'); await wait(900);
      expect(/didn't load/.test(await text('#ofSet')) && !(await p.$('#offKs, #offNgLink, [data-offw]')), `3: ${table} not read: said, and no boxes: ${await text('#ofSet')}`);
      await k.set({ mockFailTable: null }); await p.click('#ofSetAgain'); await wait(900);
      expect(await p.inputValue('#offKs') === '25', '3: Try again reads it');
    }
    // no row at all is not his settings either
    await k.set({ mockNoRow: 'offer_settings' }); await go('settings/offers');
    expect(/didn't load/.test(await text('#ofSet')) && !(await p.$('#offKs')), '3: no row: said, and no boxes: ' + await text('#ofSet'));
    await k.ctx.close();
  });

  await part('4 clause library', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(seed()); await go('');
    await group(p, 'Fees, offers'); await row(p, 'settings/clauses'); await wait(900);
    expect(!!(await p.$('#drLib')) && !(await p.$('#drLibBack')) && await p.getAttribute('#pUp', 'data-plink') === '', '4: the library with no home behind it, up to Home');
    expect(!/Offers tile/.test(await text('#drLib')) && !!(await p.$('#drLib [data-term="electrical"] a[data-plink="settings/offers"]')), '4: wording is changed in Offer settings, linked');
    expect(!(await k.side()), '4: no sideways scroll');
    await p.fill('#drNtTitle', 'Pets'); await p.fill('#drNtWord', 'Made-up pets wording.'); await p.click('#drLibSave'); await wait(1200);
    expect((await k.db()).offer_terms.some(t => t.key === 'std_pets' && t.wording === 'Made-up pets wording.'), '4: it saves');
    expect(await k.where() === 'settings/clauses' && !!(await p.$('[data-term="std_pets"]')) && !(await p.$('#drLibBack')) && await p.isVisible('#pUp'), '4: and stays at its address: ' + await k.where());
    await p.screenshot({ path: path.join(__dirname, 'out', 'settings_clauses.png') });
    k.asked.length = 0; await p.click('#drLib [data-term="electrical"] a[data-plink="settings/offers"]'); await wait(900);
    expect(await k.where() === 'settings/offers' && !k.asked.length, '4: nothing unsaved after saving, and the link goes');
    for (const table of ['offer_terms', 'offer_clauses']) {
      await k.set({ mockFailTable: table }); await go('settings/clauses');
      expect(/didn't load/.test(await text('#drLib')) && !(await p.$('#drLibSave')), `4: ${table} not read: said, and nothing to save: ${await text('#drLib')}`);
      await k.set({ mockFailTable: null }); await p.click('#drLibAgain'); await wait(900); expect(!!(await p.$('[data-term="std_pets"]')) && await k.where() === 'settings/clauses', '4: Try again reads it');
    }
    // under a home it keeps its address and Back button
    await go(`properties/${ID.P12}/offers/clauses`); expect(!!(await p.$('#drLibBack')), '4: under a home, Back stays');
    await k.ctx.close();
  });

  await part('5 dark', async () => {
    const k = await K.kit(b, errs, { scheme: 'dark' }), { p, go } = k; await k.signIn(seed()); await go('');
    await group(p, 'Reports and sales');
    const lum = await p.$eval('#acctMenu', m => { const n = s => s.match(/\d+/g).slice(0, 3).reduce((a, x) => a + +x, 0) / 3; return [n(getComputedStyle(m).backgroundColor), n(getComputedStyle(m.querySelector('a')).color), n(getComputedStyle(m.querySelector('.acct-title')).color), n(getComputedStyle(m.querySelector('.acct-g')).color)]; });
    expect(lum[0] < 80 && lum.slice(1).every(x => x > 160), '5: dark menu, light words: ' + lum);
    await p.screenshot({ path: path.join(__dirname, 'out', 'settings_menu_dark.png') });
    await k.ctx.close();
  });

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
