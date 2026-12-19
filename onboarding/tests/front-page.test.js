// The public front page (front/index.html; Tim, 18 Dec 2026, with his contact card in place of the "presents" tab, 19 Dec 2026, 10:30am), against a fake About and
// contact (site_profile_public) with invented details only. Checks: a page of its own (no portal script, offline helper, database
// library or Google fonts; its own fonts; no email address or phone number written into it; no dashes); the name and no tab; his card on every scene (photo, name, phone); the
// scene by the New Zealand clock at each edge (5am, noon, 9pm), wherever the visitor is; Show me another goes round all three and
// stays put; the report button goes to the Dunedin Sales Report tagged as from the front page; "Who'd buy yours? Ask Tim" opens the
// ways to reach him in his order, built from About and contact only (Call, Text and Email with first words written, the others as
// their services write links, the sign-in form and anything unknown or malformed left out), Esc and "Back to the stunners" close it;
// with every way off it says so; when the details can't load it says so and Try again works; the footer's name and phone; Powered by
// McGuire and the licence line; no sideways scroll from 360 to 2560 px wide, open and closed.
// Riviera weather (Tim, 19 Dec 2026, 11:49am to 12:16pm): the afternoon house is a single bay villa (no coral or yellow); weather.js beside the page
// (no dashes, no contact details); the weather layer, the beach sign, cameos only where they belong, a pause and a fast forward button for
// every viewer; snow falls, settles and melts within 30 seconds (under 8 with fast forward); people who ask for less motion get a still scene.
// Pictures: tests/out/front_* (phone 390 x 844 and computer 1440 x 900, morning, afternoon and night, and the Ask Tim panel).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), DIR = path.join(ROOT, 'front');
const page0 = fs.readFileSync(path.join(DIR, 'index.html'), 'utf8');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const SB = (/sb: '(https:\/\/[a-z0-9]+\.supabase\.co)'/.exec(page0) || [])[1];
const URL0 = 'https://packages.dunnerstunner.co.nz/front/';
const SHOTS = !!process.env.FRONT_SHOTS;   // FRONT_SHOTS=1: the pictures for Tim at twice the size
// invented details: never Tim's own
const PROFILE = { name: 'Rb Agent', licence: 'Licensed (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', photo_path: 'profile/rb.jpg', about: {},
  channels: [{ key: 'call', value: '' }, { key: 'text', value: '' }, { key: 'email', value: '' }, { key: 'form', value: '' }, { key: 'whatsapp', value: '021000000' },
    { key: 'messenger', value: 'rb.agent' }, { key: 'signal', value: '+6421000000' }, { key: 'discord', value: 'x' }, { key: 'nosuch', value: 'x' }, { key: 'messenger', value: 'bad value!' }] };

// the page on its own
expect(SB && /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(SB), 'the page knows the database address');
expect(!/portal\.js|sw\.js|serviceWorker|supabase-js|fonts\.googleapis|fonts\.gstatic/.test(page0), 'no portal script, offline helper, database library or Google fonts');
const words0 = page0.replace(/<svg[\s\S]*?<\/svg>/g, '');   // the drawings' numbers aside
expect(!/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(page0) && !/\b0\d{1,2}[ -]?\d{3}[ -]?\d{4}\b|\+64\d{6,}/.test(words0), 'no email address or phone number written into the page');
expect(!/\u2014|\u2013/.test(page0), 'no dashes');
expect(/<link rel="canonical" href="https:\/\/dunnerstunner\.co\.nz\/">/.test(page0), 'the bare address is the canonical one');
expect((page0.match(/<svg class="scene"/g) || []).length === 3, 'three scenes');
for (const f of ['anybody-latin-wdth-normal.woff2', 'hanken-grotesk-latin-wght-normal.woff2', 'hanken-grotesk-latin-ext-wght-normal.woff2', 'OFL-Anybody.txt', 'OFL-Hanken-Grotesk.txt'])
  expect(fs.existsSync(path.join(DIR, 'fonts', f)) && page0.includes(f.endsWith('.txt') ? 'fonts' : 'fonts/' + f), 'its own font file and licence: ' + f);
// the share picture (Tim, 19 Dec 2026, 11:23am): one 1200 x 630 JPEG beside the page, named by its full address
{ const img = fs.readFileSync(path.join(DIR, 'share.jpg'));
  const sof = (() => { for (let i = 2; i < img.length - 9; i++) if (img[i] === 0xFF && (img[i + 1] === 0xC0 || img[i + 1] === 0xC2)) return { h: img.readUInt16BE(i + 5), w: img.readUInt16BE(i + 7) }; return {}; })();
  expect(img[0] === 0xFF && img[1] === 0xD8 && sof.w === 1200 && sof.h === 630 && img.length < 300000, 'the share picture is a 1200 x 630 JPEG under 300 KB: ' + JSON.stringify(sof) + ' ' + img.length);
  expect(/<meta property="og:image" content="https:\/\/dunnerstunner\.co\.nz\/share\.jpg">/.test(page0) && /og:image:width" content="1200"/.test(page0) && /og:image:height" content="630"/.test(page0) && /twitter:card" content="summary_large_image"/.test(page0), 'the share picture named in the page, with its size'); }
const wx0 = fs.readFileSync(path.join(DIR, 'weather.js'), 'utf8');
expect(/<script src="weather\.js" defer><\/script>/.test(page0), 'the weather layer is loaded from beside the page');
expect(!/\u2014|\u2013/.test(wx0) && !/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(wx0) && !/fetch\(|XMLHttpRequest/.test(wx0), 'weather.js: no dashes, no contact details, fetches nothing');
expect(wx0.length < 40000, 'weather.js is light: ' + wx0.length + ' bytes');
expect(!/#FF6F4E/.test(page0) && /Illustration of a single bay villa on the sand/.test(page0), 'the afternoon house is a single bay villa, not the coral one');
expect(page0.length < 90000, 'the page is light: ' + page0.length + ' bytes');

// NZ times as instants (December: NZDT, UTC+13)
const nz = (h, m) => new Date(Date.UTC(2026, 11, 19, h - 13, m || 0));

(async () => {
  const b = await chromium.launch();
  async function open(o) {
    o = o || {};
    const w = o.w || 390, h = o.h || 844, phone = w < 500;
    const ctx = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: SHOTS ? 2 : 1, hasTouch: phone, isMobile: phone, timezoneId: o.tz || 'Pacific/Auckland', colorScheme: o.scheme || 'light', reducedMotion: o.rm ? 'reduce' : 'no-preference' });
    ctx.setDefaultTimeout(10000);
    const reqs = [];
    await ctx.route('**/*', r => { reqs.push(r.request().url()); return r.fulfill({ status: 404, body: '' }); });
    await ctx.route(URL0 + '**', r => {
      const u = new URL(r.request().url()), f = u.pathname.replace('/front/', '') || 'index.html';
      const p = path.join(DIR, f); if (!p.startsWith(DIR) || !fs.existsSync(p)) return r.fulfill({ status: 404, body: '' });
      return r.fulfill({ contentType: f.endsWith('.html') ? 'text/html' : f.endsWith('.js') ? 'text/javascript' : f.endsWith('.svg') ? 'image/svg+xml' : f.endsWith('.woff2') ? 'font/woff2' : 'text/plain', body: fs.readFileSync(p) });
    });
    const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
    await ctx.route(SB + '/storage/v1/object/public/site-public/**', r => o.noPic ? r.fulfill({ status: 404, body: '' }) : r.fulfill({ contentType: 'image/png', body: PNG }));
    const calls = [];
    await ctx.route(SB + '/rest/v1/rpc/site_profile_public', async r => {
      const h0 = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*' };
      if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: h0, body: '' });
      calls.push({ method: r.request().method(), key: r.request().headers().apikey, body: r.request().postData() });
      if (o.slow) await new Promise(res => setTimeout(res, o.slow));
      if (o.fail && o.fail.n-- > 0) return r.fulfill({ status: 500, headers: h0, body: '{}' });
      return r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h0), body: JSON.stringify(o.profile || PROFILE) });
    });
    const page = await ctx.newPage(), perr = [];
    page.on('pageerror', e => perr.push(String(e)));
    if (o.at) await page.clock.setFixedTime(o.at);
    await page.goto(URL0 + (o.q || ''));
    await page.evaluate(() => document.fonts.ready);
    return { ctx, page, reqs, calls, perr };
  }
  const scene = page => page.evaluate(() => ({ n: document.getElementById('poster').dataset.scene, on: [...document.querySelectorAll('.scene')].filter(s => getComputedStyle(s).display !== 'none').length, who: document.getElementById('who').textContent }));
  const noScroll = page => page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth);
  try {
    // the clock: each edge, in New Zealand time, and the same for a visitor in London
    for (const [hh, mm, want, tz] of [[4, 59, '2'], [5, 0, '0'], [11, 59, '0'], [12, 0, '1'], [20, 59, '1'], [21, 0, '2'], [7, 0, '0', 'Europe/London'], [22, 30, '2', 'America/New_York']]) {
      const s = await open({ at: nz(hh, mm), tz });
      const sc = await scene(s.page);
      expect(sc.n === want && sc.on === 1, `clock: ${hh}:${String(mm).padStart(2, '0')} NZ${tz ? ' seen from ' + tz : ''} shows scene ${want}, got ${JSON.stringify(sc)}`);
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // phone, morning: the look, the buttons, Show me another, Ask Tim
    {
      const s = await open({ at: nz(7) }), p = s.page;
      expect(!(await p.$('.tab')) && (await p.textContent('h1')).replace(/\s/g, '') === 'dunnerstunner', 'the name, and no presents tab');
      const wmFont = await p.$eval('.wm', e => getComputedStyle(e).fontFamily), font = await p.evaluate(() => document.fonts.check('900 20px Anybody') && document.fonts.check('600 17px "Hanken Grotesk"'));
      expect(/Anybody/.test(wmFont) && font, 'the brand fonts are loaded from the page\'s own folder');
      expect(s.reqs.every(u => !/googleapis|gstatic/.test(u)), 'nothing fetched from Google');
      await p.waitForSelector('#card:not([hidden])');
      const card = await p.evaluate(() => ({ src: document.getElementById('cardPic').getAttribute('src'), alt: document.getElementById('cardPic').alt, shown: !document.getElementById('cardPic').hidden, round: getComputedStyle(document.getElementById('cardPic')).borderRadius, name: document.getElementById('cardName').textContent, tel: document.querySelector('#cardReach a') && document.querySelector('#cardReach a').getAttribute('href'), phone: document.getElementById('cardReach').textContent }));
      expect(card.src === SB + '/storage/v1/object/public/site-public/profile/rb.jpg' && card.alt === 'Rb Agent' && card.shown && card.round === '50%' && card.name === 'Rb Agent' && card.tel === 'tel:+64210000000' && card.phone === '021 000 0000', 'his card: face in a circle, name and phone, from About and contact: ' + JSON.stringify(card));
      expect((await p.textContent('.cap:not([hidden]) .lead')) === 'Every home is somebody’s stunner.', 'the tagline above the Who-do line');
      const rep = await p.getAttribute('.doors a', 'href');
      expect(rep === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front', 'the report button, tagged as from the front page: ' + rep);
      expect((await p.$$('.doors a, .doors button')).length === 2, 'two buttons');
      expect(await p.$eval('.foot svg', e => e.getAttribute('aria-label')) === 'Powered by McGuire Real Estate', 'Powered by McGuire at the foot');
      await p.waitForFunction(() => !document.getElementById('card').hidden);
      const lic = await p.textContent('#licence');
      expect(lic === 'McGuire Real Estate Limited, licensed (REAA 2008).', 'the footer: the licence line (his name and phone are on the card): ' + lic);
      expect(s.calls.length === 1 && s.calls[0].method === 'POST' && /^sb_publishable_/.test(s.calls[0].key || ''), 'About and contact read once, with the public key');
      expect(await noScroll(p), 'phone, morning: no sideways scroll');
      out.shot = SHOTS; await p.screenshot({ path: 'front_phone_morning.png' });
      // Show me another: round all three, then back
      const seen = [];
      for (let i = 0; i < 3; i++) { await p.click('#another'); seen.push((await scene(p)).n); }
      expect(seen.join() === '1,2,0', 'Show me another goes round all three: ' + seen);
      await p.click('#another');
      await p.clock.setFixedTime(nz(22)); await p.clock.runFor(61000);
      expect((await scene(p)).n === '1', 'once they have picked one, the clock leaves it alone');
      // Ask Tim
      await p.click('#ask');
      expect(await p.getAttribute('#ask', 'aria-expanded') === 'true' && (await p.textContent('#ask')) === 'Back to the stunners' && await p.isHidden('#stunners'), 'Ask Tim opens in place; the button says Back to the stunners');
      const ways = await p.$$eval('#ways a', a => a.map(x => [x.textContent, x.getAttribute('href'), x.getAttribute('target')]));
      out.ways = ways;
      const want = [['Call', 'tel:+64210000000', null],
        ['Text', 'sms:+64210000000?&body=' + encodeURIComponent('Hi Tim, who’d buy mine? It’s at '), null],
        ['Email', 'mailto:rb-agent@example.com?subject=' + encodeURIComponent('Who’d buy mine?') + '&body=' + encodeURIComponent('Hi Tim,\n\nMy place is at '), null],
        ['WhatsApp', 'https://wa.me/6421000000?text=' + encodeURIComponent('Hi Tim, who’d buy mine? It’s at '), '_blank'],
        ['Messenger', 'https://m.me/rb.agent', '_blank'],
        ['Signal', 'https://signal.me/#p/+6421000000', '_blank']];
      expect(JSON.stringify(ways) === JSON.stringify(want), 'the ways to reach him, in his order, first words written, no form, nothing unknown or malformed: ' + JSON.stringify(ways));
      expect(await noScroll(p), 'phone, Ask Tim open: no sideways scroll');
      const bottom = await p.evaluate(() => { const r = document.querySelector('.foot').getBoundingClientRect(); return r.bottom <= window.innerHeight + 1; });
      expect(bottom, 'phone, Ask Tim open: everything still fits on the screen');
      await p.screenshot({ path: 'front_phone_ask_tim.png' });
      await p.keyboard.press('Escape');
      expect(await p.isHidden('#askTim') && (await p.textContent('#ask')) === 'Who’d buy yours? Ask Tim', 'Esc closes it');
      await p.click('#ask'); await p.click('#ask');
      expect(await p.isHidden('#askTim') && await p.isVisible('#stunners'), 'Back to the stunners closes it');
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // phone pictures, afternoon and night; computer pictures, all three
    for (const [w, h, label] of [[390, 844, 'phone'], [1440, 900, 'computer']]) {
      for (const [name, at] of [['morning', nz(7)], ['afternoon', nz(15)], ['night', nz(22)]]) {
        if (label === 'phone' && name === 'morning') continue;
        const s = await open({ w, h, at });
        await s.page.waitForFunction(() => !document.getElementById('card').hidden);
        expect(await noScroll(s.page), `${label}, ${name}: no sideways scroll`);
        await s.page.screenshot({ path: `front_${label}_${name}.png` });
        if (label === 'computer' && name === 'afternoon') { await s.page.click('#ask'); await s.page.waitForSelector('#ways a'); await s.page.screenshot({ path: 'front_computer_ask_tim.png' }); }
        expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
        await s.ctx.close();
      }
    }
    // the photo won't load: the card keeps his name and phone, no broken picture
    { const s = await open({ at: nz(15), noPic: true }); await s.page.waitForSelector('#card:not([hidden])'); await s.page.waitForTimeout(300);
      expect(await s.page.isHidden('#cardPic') && (await s.page.textContent('#cardName')) === 'Rb Agent', 'no photo: the card without a broken picture'); await s.ctx.close(); }
    // ?scene= shows that one
    { const s = await open({ q: '?scene=night', at: nz(7) }); expect((await scene(s.page)).n === '2', '?scene=night shows the night'); await s.ctx.close(); }
    // every width, open and closed, and short screens
    for (const [w, h] of [[360, 640], [375, 667], [390, 844], [430, 932], [700, 900], [768, 1024], [1024, 768], [1280, 800], [1920, 1080], [2560, 1440]]) {
      const s = await open({ w, h, at: nz(15) });
      expect(await noScroll(s.page), `${w} x ${h}: no sideways scroll`);
      await s.page.click('#ask'); await s.page.waitForSelector('#ways a');
      expect(await noScroll(s.page), `${w} x ${h}, Ask Tim open: no sideways scroll`);
      const fits = await s.page.evaluate(() => [...document.querySelectorAll('#ways a, .doors a, .doors button')].every(e => { const r = e.getBoundingClientRect(); return r.width > 0 && r.right <= window.innerWidth + 1 && r.height >= 44; }));
      expect(fits, `${w} x ${h}: every button on screen and big enough to tap`);
      await s.ctx.close();
    }
    // every way switched off in About and contact
    {
      const s = await open({ at: nz(15), profile: { name: 'Rb Agent', phone: '', email: '', channels: [] } });
      await s.page.click('#ask');
      await s.page.waitForFunction(() => /aren’t showing/.test(document.getElementById('ways').textContent));
      expect((await s.page.$$('#ways a')).length === 0 && (await s.page.textContent('#cardReach')) === 'McGuire Real Estate' && !(await s.page.$('#cardReach a')), 'every way off: no links, a plain line, the card without a phone');
      await s.ctx.close();
    }
    // the details can't load: it says so, and Try again works
    {
      const s = await open({ at: nz(15), fail: { n: 2 } });
      await s.page.waitForTimeout(300);
      expect(await s.page.isHidden('#card') && (await s.page.textContent('#licence')) === 'McGuire Real Estate Limited, licensed (REAA 2008).', 'not loaded: no card, the licence line alone');
      await s.page.click('#ask');
      await s.page.waitForSelector('#again');
      expect(/didn’t load/.test(await s.page.textContent('#ways')), 'not loaded: it says so');
      await s.page.click('#again');
      await s.page.waitForSelector('#ways a[data-way="call"]');
      expect((await s.page.$$('#ways a')).length === 6, 'Try again loads the ways');
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // slow: "Just a moment" while it loads, then the ways
    {
      const s = await open({ at: nz(15), slow: 1500 });
      await s.page.click('#ask');
      expect(/Just a moment/.test(await s.page.textContent('#ways')), 'slow: Just a moment while it loads');
      await s.page.waitForSelector('#ways a[data-way="call"]');
      expect(s.calls.length === 1, 'slow: read once, not twice');
      await s.ctx.close();
    }
    // Riviera weather
    for (const [w, h] of [[390, 844], [1440, 900]]) {
      const s = await open({ w, h }), p = s.page, label = w < 500 ? 'phone' : 'computer';
      await p.waitForFunction(() => window.WX);
      await p.evaluate(() => WX.setAuto(false));
      const lay = await p.evaluate(() => ({ svg: !!document.querySelector('svg.wxs'), cv: !!document.querySelector('canvas.wxc'),
        pause: document.querySelector('.wxpause:not(.wxff)').getAttribute('aria-label'), ff: document.querySelector('.wxff').getAttribute('aria-label'),
        sign: [...document.querySelectorAll('svg.wxs text')].map(t => t.textContent).join(' '), st: WX.state() }));
      expect(lay.svg && lay.cv && lay.pause === 'Pause the weather' && lay.ff === 'Fast forward the weather' && lay.st.running && !lay.st.lessMotion, label + ': the weather layer and its two buttons: ' + JSON.stringify(lay));
      expect(lay.sign === 'RIVIERA OF THE SOUTH', label + ': the beach sign says Riviera of the South: ' + lay.sign);
      const btns = await p.$$eval('.wxpause', bs => bs.map(b => { const r = b.getBoundingClientRect(); return r.width >= 44 && r.height >= 44 && r.right <= innerWidth; }));
      expect(btns.length === 2 && btns.every(Boolean), label + ': both buttons on screen and big enough to tap');
      // cameos where they belong
      await p.evaluate(() => { while (document.getElementById('poster').dataset.scene !== '2') document.getElementById('another').click(); });
      const night = await p.evaluate(() => [WX.cameo('umbrellas'), WX.cameo('surfer'), WX.cameo('penguin'), WX.cameo('sealion')]);
      expect(night.join() === 'false,false,true,true', label + ': at night no umbrellas or surfer; penguins and a sea lion: ' + night);
      await p.evaluate(() => { while (document.getElementById('poster').dataset.scene !== '1') document.getElementById('another').click(); });
      const day = await p.evaluate(() => [WX.cameo('umbrellas'), WX.cameo('surfer'), WX.cameo('tui'), WX.cameo('umbrellas')]);
      expect(day.join() === 'true,true,true,false', label + ': on the beach umbrellas, a surfer and a tui, never two of a kind: ' + day);
      // a squall, then snow with fast forward: falls, settles and melts within 30 seconds (under 8 at four times)
      expect(await p.evaluate(() => WX.weather('squall')), label + ': a squall starts');
      await p.waitForTimeout(1500);
      const rain = await p.evaluate(() => { const c = document.querySelector('canvas.wxc'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n; });
      expect(rain > 50, label + ': the squall draws rain: ' + rain);
      expect(!(await p.evaluate(() => WX.weather('snow'))), label + ': one weather at a time');
      await p.waitForFunction(() => !WX.state().weather, null, { timeout: 20000 });
      await p.click('.wxff');
      expect(await p.getAttribute('.wxff', 'aria-pressed') === 'true' && (await p.evaluate(() => WX.state().speed)) === 4, label + ': fast forward runs it four times as fast');
      const t0 = Date.now(); await p.evaluate(() => WX.weather('snow'));
      await p.waitForFunction(() => WX.state().level === 1, null, { timeout: 8000 });
      if (label === 'phone') await p.screenshot({ path: 'front_phone_snow.png' });
      await p.waitForFunction(() => WX.state().level === 0 && !WX.state().weather, null, { timeout: 12000 });
      const secs = (Date.now() - t0) / 1000;
      expect(secs < 9, label + ': snow comes and goes within 30 seconds (' + secs.toFixed(1) + 's at four times)');
      // pause stops it; play starts it again
      await p.click('.wxpause:not(.wxff)');
      expect(await p.getAttribute('.wxpause:not(.wxff)', 'aria-label') === 'Play the weather' && !(await p.evaluate(() => WX.state().running)), label + ': pause stops the weather');
      await p.click('.wxpause:not(.wxff)');
      expect(await p.evaluate(() => WX.state().running), label + ': play starts it again');
      expect(await noScroll(p), label + ': weather on, no sideways scroll');
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // less motion: a still summer scene, nothing moving, the play button offered
    {
      const s = await open({ rm: true, q: '?scene=afternoon' }), p = s.page;
      await p.waitForFunction(() => window.WX); await p.waitForTimeout(600);
      const st = await p.evaluate(() => WX.state());
      const ink = await p.evaluate(() => { const c = document.querySelector('canvas.wxc'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n; });
      expect(st.lessMotion && !st.running && st.cameos.join() === 'umbrellas,sealion' && ink === 0 && await p.getAttribute('.wxpause:not(.wxff)', 'aria-label') === 'Play the weather', 'less motion: a still beach with umbrellas and a sea lion, no weather, a play button: ' + JSON.stringify(st) + ' ' + ink);
      expect(!(await p.evaluate(() => WX.weather('hail'))), 'less motion: no weather starts by itself');
      await p.screenshot({ path: 'front_phone_less_motion.png' });
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
  } catch (e) { errs.push('crashed: ' + (e && e.stack || e)); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { "errs": errs }), null, 2).replace('"errs": [\n  ]', '"errs": []'));
})();
