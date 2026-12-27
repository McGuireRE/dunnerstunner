// Home and the Diary as one page (Tim's drawing, "Build it"), against the mock database, with made-up people and places only. Covers:
// the menu of five; '' shows the Feed and 'diary' the Diary, the address following the switch, kept through a refresh; the diary's
// search and filter cleared on '' and kept on 'diary'; the three tiles, one panel at a time; a run on; the news split off Needs you,
// and Done redrawing only the feed; the account menu (About, lock, light or dark, Sign out with what it asks), gone in person, outside
// the portal and on sign-in pages; with no signal; 360, 390, 900, 1000 and 1280 px, light and dark, 44 px targets.
const path = require('path');
const K = require('./diary-kit.js'), { ID, AGENT, seed } = K;
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const APP = '77777777-7777-4777-8777-777777777777', CHAIN = '88888888-8888-4888-8888-888888888888', SNAP = '99999999-9999-4999-8999-999999999999';
const MSG = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', PRI = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
function full() {
  const s = seed(), t = new Date().toISOString();
  s.appraisal_snapshots = [{ id: SNAP, appraisal_id: APP, chain_id: CHAIN, version: 1, property_id: ID.P14, recipients: [{ email: 'casey@example.com', name: 'Casey Placeholder' }], sealed_at: t, content: {} }];
  s.appraisal_priorities = [{ id: PRI, chain_id: CHAIN, property_id: ID.P14, email: 'casey@example.com', finished_at: t, seen_at: null }];
  s.contact_messages = [{ id: MSG, name: 'Sam Invented', preferred: 'call', sent_at: t, done_at: null, page: '/appraisals', message: 'A made-up message.' }];
  return s;
}
const seen = (p, s) => p.isVisible(s);
const small = (p, s) => p.$$eval(s, l => l.filter(e => e.getClientRects().length).map(e => [e.id || e.textContent.trim().slice(0, 30), Math.round(e.getBoundingClientRect().height)]).filter(x => x[1] < 44));

(async () => {
  const b = await K.chromium.launch(), part = async (n, f) => { try { await f(); } catch (e) { errs.push(n + ' stopped: ' + e.message.slice(0, 500)); } };

  await part('1', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(full()); await go('');
    out.menu = await p.$$eval('#pNav a', l => l.map(a => a.textContent.trim())); expect(JSON.stringify(out.menu) === JSON.stringify(['Home', 'Properties', 'People', 'Prospecting', 'Appraisals']), '1: five in the menu: ' + out.menu);
    const lit = () => p.$$eval('#pNav a[aria-current="page"]', l => l.map(a => a.textContent.trim()).join());
    expect(await lit() === 'Home', '1: Home is lit');
    expect(await p.getAttribute('#pHome', 'data-tab') === 'feed' && await seen(p, '.ph-feed') && !(await seen(p, '#dyPage')), '1: Home opens on the Feed');
    expect(await seen(p, '#hdrHi') && /^(Morning|Afternoon|Evening), Tim$/.test(await text('#hdrHi')) && await p.getAttribute('#hdrHi', 'aria-hidden') === 'true', '1: the greeting is in the header');
    expect(/^(Morning|Afternoon|Evening), Tim$/.test(await p.textContent('#pHome h1')) && await p.$eval('#pHome h1', h => h.classList.contains('sr')), '1: and a real h1 is kept, out of sight');
    expect(!(await seen(p, 'header.top .bar')) && !(await seen(p, 'header.top .sub-row')), '1: no progress line or page name on Home');
    expect(!(await p.$('#pSetUp')) && !(await p.$('#pHome .qm')), '1: no Settings row and no question marks');

    // the feed: what needs him, then the news
    out.needs = await p.$$eval('#pNeeds .what strong', l => l.map(x => x.textContent)); out.news = await p.$$eval('#pNewsList .what strong', l => l.map(x => x.textContent));
    expect(JSON.stringify(out.needs) === JSON.stringify(['Message from Sam Invented']), '1: Needs you: ' + out.needs);
    expect(JSON.stringify(out.news) === JSON.stringify(['Casey Placeholder finished Your priorities']) && await seen(p, '#pNews'), '1: News: ' + out.news);
    expect(await text('[data-phtab="feed"] .ph-n') === '1', '1: the count is Needs you only');
    await p.screenshot({ path: path.join(__dirname, 'out', 'home_feed.png'), fullPage: true });

    // the switch: no redraw, the address follows, and a refresh keeps the side
    await p.evaluate(() => { document.querySelector('#pHome').__same = 1; });
    await p.click('[data-phtab="diary"]'); await wait(300);
    expect(await k.where() === 'diary' && await seen(p, '#dyPage') && !(await seen(p, '.ph-feed')) && await p.evaluate(() => document.querySelector('#pHome').__same === 1), '1: the Diary side, the same page');
    expect(await p.getAttribute('[data-phtab="diary"]', 'aria-pressed') === 'true' && await p.getAttribute('[data-phtab="feed"]', 'aria-pressed') === 'false' && await lit() === 'Home' && !(await p.isVisible('#pUp')), '1: pressed, Home still lit, no up link');
    expect((await p.$$('#dyList li')).length === 1 && await text('#d-diary') === 'Diary' && await text('#dyPage .ph-head a') === 'Write a note', '1: the diary column');
    expect(JSON.stringify(await p.$$eval('[data-dyf]', l => l.map(x => x.textContent.trim()))) === JSON.stringify(['All', 'Calls', 'In person', 'To approve']), '1: All takes the place of Everything');
    expect(await p.$$eval('[data-dyf]', l => new Set(l.map(x => Math.round(x.getBoundingClientRect().top))).size) === 1, '1: the four fit on one row at 390 px');
    await p.screenshot({ path: path.join(__dirname, 'out', 'home_diary.png'), fullPage: true });
    await p.reload(); await wait(1200); expect(await k.where() === 'diary' && await p.getAttribute('#pHome', 'data-tab') === 'diary', '1: a refresh keeps the Diary');
    await p.click('[data-phtab="feed"]'); await wait(200); expect(await k.where() === '' && await seen(p, '.ph-feed'), '1: and back to the Feed');

    // the search and filter: kept on 'diary', cleared on ''
    await p.click('[data-phtab="diary"]'); await p.fill('#dyQ', 'golden'); await wait(900); await p.click('[data-dyf="calls"]'); await wait(500);
    await p.click('#dyPage .ph-head a'); await wait(); expect(await k.where() === 'diary/new' && await lit() === 'Home', '1: Write a note, Home lit');
    await p.goBack(); await wait(1000); expect(await k.where() === 'diary' && await p.inputValue('#dyQ') === 'golden' && await p.getAttribute('[data-dyf="calls"]', 'aria-pressed') === 'true', '1: back on diary they stay');
    await p.click('[data-dyf=""]'); await wait(500); await p.fill('#dyQ', ''); await wait(900); await p.click('#dyList li a'); await wait(900);
    expect(await lit() === 'Home' && await text('#pUp') === '‹ Diary' || /Diary/.test(await text('#pUp')), '1: an entry has its up link to Diary, Home lit');
    await p.click('#pUp'); await wait(900); expect(await k.where() === 'diary' && !!(await p.$('#pHome[data-tab="diary"]')), '1: the up link comes to the Diary side');
    await p.fill('#dyQ', 'golden'); await wait(900); await p.click('#pNav a[data-plink=""]'); await wait(1200);
    expect(await p.getAttribute('#pHome', 'data-tab') === 'feed' && await p.inputValue('#dyQ') === '' && await p.getAttribute('[data-dyf=""]', 'aria-pressed') === 'true', '1: Home clears the search');

    // Done redraws the feed only
    await p.click('[data-phtab="diary"]'); await p.fill('#dyQ', 'golden'); await wait(900); await p.click('[data-phtab="feed"]'); await wait(200);
    await p.evaluate(() => { document.querySelector('#dyList li').__same = 1; });
    await p.click('#pNewsList [data-needdone]'); await wait(1200);
    expect(!(await seen(p, '#pNews')) && (await p.$$('#pNeeds .needs li')).length === 1 && !!(await k.db()).appraisal_priorities[0].seen_at, '1: Done on news: gone, and only it');
    await p.click('#pNeeds [data-needdone]'); await wait(1200);
    expect(/Nothing waiting on you\./.test(await text('#pNeeds')) && await text('[data-phtab="feed"] .ph-n') === '' && !(await seen(p, '[data-phtab="feed"] .ph-n')), '1: nothing left, and no count at none');
    expect(await p.evaluate(() => document.querySelector('#dyList li').__same === 1) && await p.inputValue('#dyQ') === 'golden' && await k.where() === '', '1: the diary was not redrawn');
    await k.ctx.close();
  });

  await part('2 tiles', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(full()); await go('');
    expect(JSON.stringify(await p.$$eval('.ph-tile', l => l.map(x => x.querySelector('span').firstChild.textContent))) === JSON.stringify(['Out and about', 'Start', 'Look up']), '2: the three tiles in order');
    const open = () => p.$$eval('.ph-tile', l => l.map(x => x.getAttribute('aria-expanded') + ':' + !document.getElementById(x.getAttribute('aria-controls')).hidden));
    expect(JSON.stringify(await open()) === JSON.stringify(['false:false', 'false:false', 'false:false']), '2: all shut: ' + await open());
    expect(!!(await p.$('#pStart')) && !!(await p.$('#pLookUp')) && !!(await p.$('#mtCard')), '2: all the panels are there');
    await p.click('[data-phtile="start"]'); expect(JSON.stringify(await open()) === JSON.stringify(['false:false', 'true:true', 'false:false']), '2: Start opens');
    out.start = await p.$$eval('#pStart .p-step', l => l.map(s => [s.querySelector('.n').textContent, s.querySelector('.ph-nm').textContent, s.querySelector('small').textContent]));
    expect(out.start.length === 7 && out.start[0].join('|') === '1|First visit|Notes, rooms and photos, without signal too' && out.start[6].join('|') === '7|Draft an offer|For a buyer who is ready', '2: seven steps: ' + JSON.stringify(out.start));
    expect(!!(await p.$('#pStart + #pSoon')) && !(await p.$eval('#pSoon', d => d.open)) && /Listing, in order\./.test(await text('#pStartNote')), '2: Coming soon folded after them');
    expect(!(await small(p, '#pStart a, .ph-tile, .ph-seg button, #dyPage .ph-head a, #acctBtn')).length, '2: 44 px targets: ' + JSON.stringify(await small(p, '#pStart a, .ph-tile, .ph-seg button, #acctBtn')));
    await p.focus('[data-phtile="look"]'); await p.keyboard.press('Shift+Tab'); await p.keyboard.press('Tab'); expect(await p.$eval('[data-phtile="look"]', e => getComputedStyle(e).outlineStyle !== 'none'), '2: focus shows');
    await p.keyboard.press('Enter'); expect(JSON.stringify(await open()) === JSON.stringify(['false:false', 'false:false', 'true:true']), '2: one at a time');
    expect(JSON.stringify(await p.$$eval('#pLookUp .p-step a', l => l.map(a => [a.querySelector('.ph-nm').textContent, a.getAttribute('data-plink')]))) === JSON.stringify([['Sales library', 'appraisals/sales'], ['Lawyers and agents', 'directory'], ['Someone replied', 'prospecting/reply']]), '2: Look up, the Sales library first');
    await p.click('[data-phtile="look"]'); expect(JSON.stringify(await open()) === JSON.stringify(['false:false', 'false:false', 'false:false']), '2: a second tap shuts it');
    await p.click('[data-phtile="out"]'); expect(JSON.stringify(await p.$$eval('#mtCard a .ph-nm', l => l.map(a => a.textContent))) === JSON.stringify(['Door knocking', 'An event', 'Just one person']), '2: Out and about');
    // a run: the tile names it, and its panel starts open
    await p.click('#mtCard a[data-plink="leads/met/door"]'); await wait(); await p.fill('#mtName', 'Sample Street, Testville'); await p.click('#mtGo'); await wait(); await go('');
    expect(await seen(p, '.ph-tile.on small') && /Sample Street/.test(await text('.ph-tile.on small')) && await seen(p, '#pTileOut #mtRun'), '2: a run on: named on the tile, open');
    expect(await seen(p, '#mtCard a[data-plink="leads/met"]') && await seen(p, '#mtCard a[data-plink="leads/met/one"]') && await seen(p, '#mtCard [data-metend]'), '2: Carry on, one person, End run');
    await p.screenshot({ path: path.join(__dirname, 'out', 'home_run.png'), fullPage: true });
    await p.click('[data-phtab="diary"]'); await wait(200); await p.click('#mtCard [data-metend]'); await wait(1200);
    expect(await k.where() === 'diary' && !(await p.$('.ph-tile.on')) && !(await seen(p, '#pTileOut')), '2: End run from the Diary side stays there');
    await k.ctx.close();
  });

  await part('3 the account menu', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(full()); await go('');
    expect(await seen(p, '#acctBtn') && await p.textContent('#acctBtn') === 'T' && await p.getAttribute('#acctBtn', 'aria-label') === 'Your menu' && await p.getAttribute('#acctBtn', 'aria-haspopup') === 'true', '3: the round button');
    expect(!(await seen(p, '#signOut')) && !(await seen(p, '#themeBtn')) && !(await seen(p, '#hdrAvatar')), '3: the header\'s own buttons stand aside');
    await p.click('#acctBtn'); expect(await p.getAttribute('#acctBtn', 'aria-expanded') === 'true' && await seen(p, '#acctMenu'), '3: it opens');
    out.acct = await p.$$eval('#acctMenu > *', l => l.filter(x => !x.hidden).map(x => x.textContent)); expect(JSON.stringify(out.acct) === JSON.stringify(['Lock and sign-in code', 'Claude', 'Dark mode', 'Sign out']), '3: no About with no picture or words: ' + out.acct);
    expect(!(await small(p, '#acctMenu > *')).length, '3: 44 px rows');
    await p.click('#acctMenu [data-theme-toggle]'); expect(await p.evaluate(() => document.documentElement.getAttribute('data-theme')) === 'dark' && await text('#acctMenu [data-theme-toggle]') === 'Light mode', '3: dark, and the words follow');
    await p.screenshot({ path: path.join(__dirname, 'out', 'home_menu_dark.png') });
    await p.click('#acctMenu [data-theme-toggle]'); expect(await text('#acctMenu [data-theme-toggle]') === 'Dark mode', '3: and light again');
    await p.keyboard.press('Escape'); expect(!(await seen(p, '#acctMenu')) && await p.evaluate(() => document.activeElement.id) === 'acctBtn', '3: Escape shuts it and gives focus back');
    await p.click('#acctBtn'); await p.click('#d-needs'); expect(!(await seen(p, '#acctMenu')), '3: a tap elsewhere shuts it');
    await p.click('#acctBtn'); await p.click('#acctMenu a'); await wait(); expect(await k.where() === 'settings/security' && !(await seen(p, '#acctMenu')) && await seen(p, '#acctBtn') && !(await seen(p, '#hdrHi')), '3: the lock page, the menu shut, no greeting off Home');
    expect(await seen(p, 'header.top .sub-row'), '3: the page name is back off Home');
    await p.click('#acctBtn'); await p.goBack(); await wait(1000); expect(!(await seen(p, '#acctMenu')), '3: moving page shuts it');
    // About, once there is something to show
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.site_profile = [{ id: true, name: 'Tim McGuire', licence: '', phone: '', email: '', photo_path: 'profile/made-up.png', about: {}, channels: [] }]; localStorage.setItem('mockdb', JSON.stringify(d)); });
    await go(''); expect(!!(await p.$('#acctBtn img')), '3: his picture on the button'); await p.click('#acctBtn'); expect(await seen(p, '#acctAbout'), '3: About and contact');
    await p.click('#acctAbout'); await wait(); expect(await seen(p, '#aboutDlg') && /Tim McGuire/.test(await text('#aboutDlg')), '3: it opens what the picture opened');
    await p.keyboard.press('Escape'); expect(!(await seen(p, '#aboutDlg')) && await p.evaluate(() => document.activeElement.id) === 'acctBtn', '3: and focus comes back');
    // in person, and the presentation: the header as it always was
    await go('processes/agreement', 1500); expect(!(await seen(p, '#acctBtn')) && await seen(p, '#signOut') && !(await p.evaluate(() => document.body.classList.contains('acct-on'))), '3: not in person');
    // Sign out asks what it asked before
    await go('diary/new'); await p.fill('#dyWords', 'A made-up note not finished.'); await wait(600); await go('');
    k.answer = false; k.asked.length = 0; await p.click('#acctBtn'); await p.click('#acctOut'); await wait(500);
    expect(k.asked.length === 1 && /1 diary note not finished on this phone\. It stays here/.test(k.asked[0]) && !!(await p.$('#pHome')), '3: it asks first, and No keeps him in: ' + k.asked);
    k.answer = true; await p.click('#acctBtn'); await p.click('#acctOut'); await wait(1500);
    expect(!!(await p.$('#loginEmail')) && !(await seen(p, '#acctBtn')) && !(await seen(p, '#hdrHi')) && !(await p.evaluate(() => /acct-on|home-on/.test(document.body.className))), '3: signed out: the sign-in page as it was');
    await k.ctx.close();
  });

  await part('4 no signal', async () => {
    const k = await K.kit(b, errs), { p, wait, text, go } = k; await k.signIn(full()); await go('');
    await k.set({ fakeOffline: '1', mockOffline: '1' }); await p.reload(); await wait(2000);
    expect(!!(await p.$('#pOffNew')) && await seen(p, '.ph-tiles') && /The rest of this list needs signal\./.test(await text('#pNeeds')) && !(await seen(p, '#pNews')), '4: the feed says it needs signal, the tiles show');
    await p.click('[data-phtab="diary"]'); await wait(300); expect(!!(await p.$('#dyListOff')) && await k.where() === 'diary', '4: the diary column as it was offline');
    expect(await seen(p, '#acctBtn') && !(await k.side()), '4: the menu button, no sideways scroll');
    await k.signal(true); await wait(1500); expect((await p.$$('#dyList li')).length === 1 && await p.getAttribute('#pHome', 'data-tab') === 'diary', '4: signal back: read again, the same side');
    await k.ctx.close();
  });

  for (const scheme of ['light', 'dark']) await part('5 widths ' + scheme, async () => {
    const k = await K.kit(b, errs, { scheme }), { p, wait, go } = k; await k.signIn(full());
    for (const w of [360, 390, 900, 1000, 1280]) {
      await p.setViewportSize({ width: w, height: 860 }); const tag = `5 ${scheme} ${w}`;
      for (const a of ['', 'diary']) {
        await go(a); expect(!(await k.side()), tag + ' /' + a + ': no sideways scroll');
        for (const t of ['out', 'start', 'look']) { await p.click(`[data-phtile="${t}"]`); expect(!(await k.side()), tag + ': no sideways scroll with ' + t + ' open'); }
        await p.click('[data-phtile="look"]');
      }
      const v = await p.evaluate(() => { const r = s => { const e = document.querySelector(s); return e && e.getClientRects().length ? e.getBoundingClientRect().toJSON() : null; }; return { d: r('#dyPage'), f: r('.ph-feed'), seg: r('.ph-seg'), hi: r('#hdrHi'), btn: r('#acctBtn'), logo: r('.brand img.logo-light') || r('.brand img.logo-dark') }; });
      if (w >= 900) expect(v.d && v.f && !v.seg && v.d.right < v.f.left && Math.abs(v.d.width - v.f.width) < 2 && Math.abs(v.d.top - v.f.top) < 2, tag + ': two equal columns, Diary left, no switch: ' + JSON.stringify(v));
      else expect(v.d && !v.f && v.seg, tag + ': one side at a time (on diary)');
      if (w >= 900 && w < 1100) expect(!v.hi, tag + ': no greeting between 900 and 1099');
      else expect(v.hi && v.logo && v.logo.right < v.hi.left && v.hi.right < v.btn.left && Math.abs((v.logo.top + v.logo.bottom) / 2 - (v.btn.top + v.btn.bottom) / 2) < 6, tag + ': logo, greeting and button on one row: ' + JSON.stringify(v));
      await p.screenshot({ path: path.join(__dirname, 'out', `home_${w}_${scheme}.png`) });
    }
    await k.ctx.close();
  });

  // older entries: scrolling loads them on a phone, only the button from 900 px
  await part('6 older', async () => {
    const s = seed(), t = Date.now(); for (let i = 0; i < 60; i++) s.crm_communications.push({ id: `cccccccc-cccc-4ccc-8ccc-${String(i).padStart(12, '0')}`, channel: 'call', direction: 'out', occurred_at: new Date(t - i * 36e5).toISOString(), summary: 'Made-up call ' + i, source: 'diary', created_at: new Date(t - i * 36e5).toISOString() });
    const k = await K.kit(b, errs), { p, wait, go } = k; await k.signIn(s);
    const scroll = async () => { await p.evaluate(() => window.scrollTo(0, document.body.scrollHeight)); await wait(900); };
    await p.setViewportSize({ width: 1280, height: 800 }); await go(''); const n = (await p.$$('#dyList li')).length; await scroll();
    expect(n === 40 && (await p.$$('#dyList li')).length === 40, '6: laptop: scrolling loads nothing more: ' + n);
    await p.click('#dyOlder'); await wait(900); expect((await p.$$('#dyList li')).length === 61, '6: the button does');
    await p.setViewportSize({ width: 390, height: 844 }); await go('diary'); await scroll(); expect((await p.$$('#dyList li')).length === 61, '6: phone: scrolling loads them');
    await k.ctx.close();
  });

  await b.close(); console.log(JSON.stringify({ ...out, errs }, null, 1));
})();
