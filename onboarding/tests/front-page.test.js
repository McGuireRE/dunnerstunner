// The public front page (front/index.html; Tim, 18 Dec 2026, with his contact card in place of the "presents" tab, 19 Dec 2026, 10:30am), against a fake About and
// contact (site_profile_public) with invented details only. Checks: a page of its own (no portal script, offline helper, database
// library or Google fonts; its own fonts; no email address or phone number written into it; no dashes); the name and no tab; his card on every scene (photo, name, phone); the
// scene by the New Zealand clock at each edge (5am, noon, 9pm), wherever the visitor is; Show me another goes round all three and
// stays put; the report button goes to the Dunedin Sales Report tagged as from the front page; "Text me about sales near me" (Tim, 23 and 25 Dec 2026) to the texts' own page the same way; "Who'd buy yours? Ask Tim" opens the
// ways to reach him in his order, built from About and contact only (Call, Text and Email with first words written, the others as
// their services write links, the sign-in form and anything unknown or malformed left out), Esc and "Back to the stunners" close it;
// with every way off it says so; when the details can't load it says so and Try again works; the footer's name and phone; Powered by
// McGuire and the licence line; no sideways scroll from 360 to 2560 px wide, open and closed.
// Riviera weather (Tim, 19 Dec 2026, 11:49am to 12:16pm): the afternoon house is a single bay villa (no coral or yellow); weather.js beside the page
// (no dashes, no contact details); the weather layer, the beach sign, cameos only where they belong, a pause and a fast forward button for
// every viewer; snow falls, settles and melts within 30 seconds (under 8 with fast forward); people who ask for less motion get a still scene.
// The look switch (Tim, 19 Dec 2026, 12:23pm to 12:33pm): "Less fun please" / "More fun please", one button top left; front/look.js sets data-look on <html> (fun
// here by default), a visitor's choice kept on their device only (localStorage, works without it), ?look= on arrival wins, and the report link carries the choice only once
// made; elegant is a fine line drawing, Cormorant and Barlow, the appraisal colours (light and dark), the McGuire logo, its own fonts and no Google; weather stands still and nothing
// shows, back in fun it runs again (still for less motion); no sideways scroll at 360, 390 and 1440 in both looks; the word "discreet" and dashes nowhere.
// Pictures: tests/out/front_* (phone 390 x 844 and computer 1440 x 900, morning, afternoon and night, and the Ask Tim panel; look_* for fun and elegant, light and dark).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), DIR = path.join(ROOT, 'front');
const page0 = fs.readFileSync(path.join(DIR, 'index.html'), 'utf8');
const DEF = 'a beautiful Dunedin thing, especially in reference to a gorgeous property or day. Or wave. Or view. Or pretty much anything from Dunedin.';   // Tim, 19 Dec 2026, 1:45pm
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
// the look switch's files: one small script in the head, the elegant fonts and their licences beside the page, the logos
const look0 = fs.readFileSync(path.join(DIR, 'look.js'), 'utf8');
expect(/<script src="look\.js" data-default="fun"><\/script>/.test(page0) && page0.indexOf('look.js') < page0.indexOf('<style>'), 'look.js is in the head, before the styles, and the front page starts in fun');
expect(!/\u2014|\u2013/.test(look0) && !/fetch\(|XMLHttpRequest|sendBeacon/.test(look0) && /localStorage/.test(look0) && /try/.test(look0), 'look.js: no dashes, sends nothing anywhere, storage inside try');
for (const f of ['cormorant-garamond-latin-400-normal.woff2', 'cormorant-garamond-latin-500-normal.woff2', 'cormorant-garamond-latin-400-italic.woff2', 'barlow-latin-400-normal.woff2', 'barlow-latin-500-normal.woff2', 'barlow-latin-600-normal.woff2', 'OFL-Cormorant-Garamond.txt', 'OFL-Barlow.txt', '../logo-light.png', '../logo-dark.png'])
  expect(fs.existsSync(path.join(DIR, 'fonts', f)), 'the elegant look\'s own file beside the page: ' + f);
for (const f of ['cormorant-garamond-latin-ext-400-normal.woff2', 'barlow-latin-ext-600-normal.woff2', 'cormorant-garamond-latin-ext-400-italic.woff2'])
  expect(page0.includes("url('fonts/" + f + "')"), 'declared from the page\'s own folder: ' + f);
for (const [name, txt] of [['index.html', page0], ['weather.js', wx00()], ['look.js', look0]]) expect(!/discreet/i.test(txt), 'the word "discreet" is nowhere in front/' + name);
function wx00() { return fs.readFileSync(path.join(DIR, 'weather.js'), 'utf8'); }
// the share picture (Tim, 19 Dec 2026, 11:23am): one 1200 x 630 JPEG beside the page, named by its full address
{ const img = fs.readFileSync(path.join(DIR, 'share.jpg'));
  const sof = (() => { for (let i = 2; i < img.length - 9; i++) if (img[i] === 0xFF && (img[i + 1] === 0xC0 || img[i + 1] === 0xC2)) return { h: img.readUInt16BE(i + 5), w: img.readUInt16BE(i + 7) }; return {}; })();
  expect(img[0] === 0xFF && img[1] === 0xD8 && sof.w === 1200 && sof.h === 630 && img.length < 300000, 'the share picture is a 1200 x 630 JPEG under 300 KB: ' + JSON.stringify(sof) + ' ' + img.length);
  expect(/<meta property="og:image" content="https:\/\/dunnerstunner\.co\.nz\/share\.jpg">/.test(page0) && /og:image:width" content="1200"/.test(page0) && /og:image:height" content="630"/.test(page0) && /twitter:card" content="summary_large_image"/.test(page0), 'the share picture named in the page, with its size'); }
const DSOUND_NAMES = ['Saint Clair Jangle', 'Octagon Drone', 'Peninsula Fuzz'];
const wx0 = fs.readFileSync(path.join(DIR, 'weather.js'), 'utf8');
expect(/<script src="weather\.js" defer><\/script>/.test(page0), 'the weather layer is loaded from beside the page');
expect(!/\u2014|\u2013/.test(wx0) && !/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(wx0) && !/fetch\(|XMLHttpRequest/.test(wx0), 'weather.js: no dashes, no contact details, fetches nothing');
expect(wx0.length < 40000, 'weather.js is light: ' + wx0.length + ' bytes');
// Dunedin Sound music (Tim, 20 Dec 2026): one small script after the weather, original tunes made in the browser, nothing fetched or remembered
const mu0 = fs.readFileSync(path.join(DIR, 'music.js'), 'utf8');
expect(/<script src="weather\.js" defer><\/script>\n<script src="music\.js" defer><\/script>/.test(page0), 'the music is loaded from beside the page, after the weather');
expect(!/\u2014|\u2013/.test(mu0) && !/fetch\(|XMLHttpRequest|sendBeacon|localStorage|sessionStorage|indexedDB|new Audio|\.mp3|\.mid\b/.test(mu0), 'music.js: no dashes, fetches nothing, remembers nothing, no sound files');
expect(mu0.length < 20000, 'music.js is light: ' + mu0.length + ' bytes');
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
    ctx.on('request', r => reqs.push(r.url()));   // every request the page makes, whichever stand-in answers it
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' }));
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
      expect((await p.textContent('.cap:not([hidden]) .tk1')) === 'Every home is somebody’s stunner.', 'the tagline above the Who-do line');
      expect(/^This home is for someone /.test(await p.textContent('#who')), 'the Who-do line reads "This home is for someone ..." (Tim, 20 Dec 2026): ' + await p.textContent('#who'));
      const rep = await p.getAttribute('.doors a', 'href');
      expect(rep === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front', 'the report button, tagged as from the front page: ' + rep);
      expect((await p.$$('.doors a, .doors button')).length === 3, 'three buttons');
      // Tim, 23 Dec 2026: the home sale texts' own button, between the two
      const tb = await p.evaluate(() => { const l = [...document.querySelectorAll('.doors a, .doors button')], e = l[1], c = getComputedStyle(e); return { t: l.map(x => x.textContent.trim()), href: e.getAttribute('href'), bg: c.backgroundColor, fg: c.color, sizes: l.map(x => { const r = x.getBoundingClientRect(); return [Math.round(r.top), r.height]; }), lines: Math.round(l.reduce((m, x) => Math.max(m, x.scrollHeight), 0)) }; });
      expect(tb.t[1] === 'Text me about sales near me' && tb.href.split('&')[0] === 'https://portal.dunnerstunner.co.nz/sale-texts/?from=front' && tb.bg === 'rgb(138, 219, 230)' && tb.fg === 'rgb(11, 42, 58)', 'the texts button sits between the two, tagged as from the front page, in its own blue: ' + JSON.stringify(tb));
      expect(tb.sizes.every(x => x[1] >= 44), 'every button is big enough to tap: ' + JSON.stringify(tb.sizes));
      expect(await p.$eval('.foot svg', e => e.getAttribute('aria-label')) === 'Powered by McGuire Real Estate', 'Powered by McGuire at the foot');
      // badge links (Tim, 20 Dec 2026): the McGuire badges go to mcguire.co.nz, in a new tab
      const bl = await p.evaluate(() => ['.s-logo', '.foot .pw-a'].map(q => { const a = document.querySelector(q); return a && [a.tagName, a.getAttribute('href'), a.target, a.rel, a.getAttribute('aria-label')].join('|'); }));
      expect(bl[0] === 'A|https://mcguire.co.nz/|_blank|noopener|McGuire Real Estate (opens in a new tab)' && bl[1] === 'A|https://mcguire.co.nz/|_blank|noopener|Powered by McGuire Real Estate (opens in a new tab)' && !!(await p.$('.foot .pw-a > svg')), 'badge links: the logo and Powered by McGuire open mcguire.co.nz in a new tab: ' + bl.join(' / '));
      await p.waitForFunction(() => !document.getElementById('card').hidden);
      const lic = await p.textContent('#licence');
      expect(lic === 'McGuire Real Estate Limited, licensed (REAA 2008).', 'the footer: the licence line (his name and phone are on the card): ' + lic);
      expect(s.calls.length === 1 && s.calls[0].method === 'POST' && /^sb_publishable_/.test(s.calls[0].key || ''), 'About and contact read once, with the public key');
      expect(await noScroll(p), 'phone, morning: no sideways scroll');
      out.shot = SHOTS; await p.screenshot({ path: 'front_phone_morning.png' });
      // Show me another: round all three, then back
      // a round button in the top row (Tim, 20 Dec 2026), the side button hidden in fun, so the card has the row
      const ic = await p.evaluate(() => { const b = document.getElementById('anotherIc'), r = b.getBoundingClientRect();
        return { inBar: b.parentElement.classList.contains('wxbar') && b.parentElement.firstElementChild === b, label: b.getAttribute('aria-label'), round: getComputedStyle(b).borderRadius, w: r.width, h: r.height,
          side: getComputedStyle(document.getElementById('another')).display }; });
      expect(ic.inBar && ic.label === 'Show me another' && ic.round === '50%' && ic.w >= 38 && ic.h >= 38 && ic.side === 'none', 'Show me another: a round button first in the top row: ' + JSON.stringify(ic));
      const seen = [];
      for (let i = 0; i < 3; i++) { await p.click('#anotherIc'); seen.push((await scene(p)).n); }
      expect(seen.join() === '1,2,0', 'Show me another goes round all three: ' + seen);
      await p.click('#anotherIc');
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

    // ===== the look switch =====
    const fnt = u => /\.woff2$/.test(u) ? u.split('/').pop() : '';
    const html = p => p.evaluate(() => document.documentElement.getAttribute('data-look'));
    const btnText = p => p.$eval('.mood-btn', e => e.innerText.trim());
    const cs = (p, sel, prop) => p.$eval(sel, (e, pr) => getComputedStyle(e)[pr], prop);
    const gone = (p, sel) => p.$$eval(sel, es => es.length > 0 && es.every(e => getComputedStyle(e).display === 'none'));
    const overlap = (a, b) => !(a.right <= b.left || b.right <= a.left || a.bottom <= b.top || b.bottom <= a.top);
    // fun by default: the poster as ever, no elegant fonts or logo fetched
    {
      const s = await open({ at: nz(7) }), p = s.page;
      expect(await html(p) === 'fun' && await btnText(p) === 'Less fun please', 'look: fun by default, the button says Less fun please: ' + await html(p) + ' / ' + await btnText(p));
      expect(await p.$eval('.mood-btn', e => e.tagName === 'BUTTON' && e.type === 'button'), 'look: the switch is a real button');
      expect(await p.getAttribute('.doors a', 'href') === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front', 'look: before any choice the report link carries no look');
      expect(!(await p.evaluate(() => localStorage.getItem('ds-look'))), 'look: nothing is stored until they choose');
      expect(await gone(p, '.s-logo'), 'look: the McGuire logo is not shown in fun');
      expect(await p.evaluate(() => getComputedStyle(document.documentElement).colorScheme) === 'light only', 'look: fun asks phones that darken pages to leave the poster colours alone');
      // phones (Tim, 19 Dec 2026, 2:00pm): not over the sun; one line that scrolls after the tagline, a tap holds it
      const t = await p.evaluate(() => { const e = document.getElementById('tick'), k = e.querySelector('.tk'), c = getComputedStyle(k), r = e.getBoundingClientRect();
        return { def: getComputedStyle(document.getElementById('def')).display, txt: e.querySelector('.tkr').innerText.replace(/\s+/g, ' ').trim(), copy: e.querySelector('.tkcopy').getAttribute('aria-hidden'),
          h: r.height, ws: getComputedStyle(e).whiteSpace, anim: c.animationName, play: c.animationPlayState, sunTop: document.querySelector('.scene.on').getBoundingClientRect().top }; });
      expect(t.def === 'none', 'phone fun: the definition is not under the name, over the sun');
      expect(t.txt === 'Every home is somebody’s stunner. · dunnerstunner noun ' + DEF + ' ·', 'phone fun: the tagline, then his definition, on the scrolling line: ' + t.txt);
      expect(t.ws === 'nowrap' && t.h < 30 && t.anim === 'tick' && t.play === 'running' && t.copy === 'true', 'phone fun: one line, scrolling, its loop copy hidden from screen readers: ' + JSON.stringify(t));
      await p.click('#tick');
      expect(await p.evaluate(() => getComputedStyle(document.querySelector('#tick .tk')).animationPlayState) === 'paused', 'phone fun: a tap holds the scroll');
      await p.click('#tick');
      expect(await p.evaluate(() => getComputedStyle(document.querySelector('#tick .tk')).animationPlayState) === 'running', 'phone fun: a second tap lets it run');
      { const c = await open({ w: 1440, h: 900, at: nz(7) }), q = c.page;
        const d = await q.evaluate(() => { const e = document.getElementById('def'), w = document.querySelector('.wm').getBoundingClientRect(), r = e.getBoundingClientRect(); return { t: e.innerText.replace(/\s+/g, ' ').trim(), pos: getComputedStyle(e.querySelector('.pos')).fontStyle, vis: getComputedStyle(e).display, inside: r.left >= w.left - 1 && r.right <= w.right + 1, below: r.top >= w.bottom - 1, tk2: getComputedStyle(document.querySelector('#tick .tk2')).display, lead: document.querySelector('#tick').innerText.trim() }; });
        expect(d.t === 'noun ' + DEF && d.pos === 'italic' && d.vis !== 'none' && d.inside && d.below, 'computer fun: the definition under the name, in his words, no wider than the name: ' + JSON.stringify(d));
        expect(d.tk2 === 'none' && d.lead === 'Every home is somebody’s stunner.', 'computer fun: the tagline alone above the Who-do line, no scroll');
        await c.ctx.close(); }
      { const c = await open({ at: nz(7), rm: true }), q = c.page;
        const r = await q.evaluate(() => { const e = document.getElementById('tick'); return { anim: getComputedStyle(e.querySelector('.tk')).animationName, ws: getComputedStyle(e).whiteSpace, copy: getComputedStyle(e.querySelector('.tkcopy')).display, def: getComputedStyle(document.getElementById('def')).display }; });
        expect(r.anim === 'none' && r.ws === 'normal' && r.copy === 'none' && r.def === 'none', 'phone fun, less motion: no scroll, the tagline and definition simply wrap: ' + JSON.stringify(r));
        await c.ctx.close(); }
      expect(s.reqs.every(u => !/cormorant|barlow|logo-(light|dark)/.test(u)), 'look: fun visitors download none of the elegant fonts or logos: ' + s.reqs.filter(u => /cormorant|barlow|logo-/.test(u)).join(' '));
      const st = await p.evaluate(() => WX.state());
      expect(st.look === 'fun' && st.running, 'look: the weather runs in fun: ' + JSON.stringify(st));
      const m = await p.$eval('.mood-btn', e => { const c = getComputedStyle(e), r = e.getBoundingClientRect(); return { bg: c.backgroundColor, bd: c.borderTopColor + ' ' + c.borderTopWidth, rad: c.borderTopLeftRadius, ff: c.fontFamily, fw: c.fontWeight, fs: c.fontSize, h: r.height, l: r.left, t: r.top }; });
      expect(m.bg === 'rgb(255, 246, 224)' && m.bd === 'rgb(11, 42, 58) 2px' && m.rad === '0px' && /Hanken/.test(m.ff) && m.fw === '700' && m.fs === '15px' && m.h >= 40 && m.l === 12 && m.t === 12, 'look: the fun button is cream with a 2px ink border, square, Hanken 700 15px, 40px high, 12px in: ' + JSON.stringify(m));
      await s.ctx.close();
    }
    // the choice: switches at once with no reload, is saved, keeps focus, and the link carries it
    {
      const s = await open({ at: nz(7) }), p = s.page;
      await p.waitForSelector('#card:not([hidden])');
      await p.evaluate(() => { window.__same = 1; });
      let navs = 0; p.on('framenavigated', () => navs++);
      await p.click('.mood-btn');
      expect(await html(p) === 'elegant' && await btnText(p) === 'More fun please', 'look: one tap makes it elegant, the button says More fun please');
      expect(await p.evaluate(() => window.__same === 1) && navs === 0, 'look: it switches with no reload');
      expect(await p.evaluate(() => localStorage.getItem('ds-look')) === 'elegant', 'look: the choice is saved on the device');
      expect(await p.evaluate(() => document.activeElement === document.querySelector('.mood-btn')), 'look: focus stays on the button');
      expect(await p.getAttribute('.doors a', 'href') === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front&look=elegant', 'look: once they have chosen, the report link carries it: ' + await p.getAttribute('.doors a', 'href'));
      expect(await p.getAttribute('.doors a.tx', 'href') === 'https://portal.dunnerstunner.co.nz/sale-texts/?from=front&look=elegant', 'look: and so does the texts link');
      await p.mouse.move(200, 500);
      await p.waitForFunction(() => document.fonts.check('500 20px "Cormorant Garamond"') && document.fonts.check('600 17px Barlow')); await p.evaluate(() => document.fonts.ready);
      // elegant: the look of the appraisals
      const e = await p.evaluate(() => {
        const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr], r = sel => document.querySelector(sel).getBoundingClientRect();
        const sc = document.querySelector('.scene.on'), kids = [...sc.children].slice(0, 4).map(k => getComputedStyle(k).display);
        const shapes = [...sc.querySelectorAll(':scope > path:nth-child(n+5), :scope > rect:nth-child(n+5)')].slice(0, 6).map(k => { const c = getComputedStyle(k); return [c.fill, c.stroke, c.strokeWidth, c.vectorEffect]; });
        return { bg: g('main', 'backgroundColor'), htmlBg: getComputedStyle(document.documentElement).backgroundColor, wmFont: g('.wm', 'fontFamily'), wmW: g('.wm', 'fontWeight'), wmH: r('.wm').height, wmFs: parseFloat(g('.wm', 'fontSize')),
          spans: [...document.querySelectorAll('.wm span')].map(x => getComputedStyle(x).display).join(), tag: document.getElementById('def').innerText.replace(/\s+/g, ' ').trim(), tagFont: g('.def', 'fontFamily'), tagStyle: g('.def .pos', 'fontStyle'), posFont: g('.def .pos', 'fontFamily'), tagColor: g('.def', 'color'), tagAlign: g('.def', 'textAlign'),
          lead: getComputedStyle(document.querySelector('#stunners .lead')).display, say: g('.say', 'fontFamily'), sayW: g('.say', 'fontWeight'), kids, shapes, op: g('.scene.on', 'opacity'),
          door: [g('.doors a', 'backgroundColor'), g('.doors a', 'color'), g('.doors a', 'borderRadius'), g('.doors a', 'fontFamily'), g('.doors a', 'fontWeight')], door2: [g('.doors button', 'backgroundColor'), g('.doors button', 'borderTopColor'), g('.doors button', 'borderTopWidth'), g('.doors button', 'borderRadius')],
          card: [g('.card', 'backgroundColor'), g('.card', 'borderTopColor'), g('.card', 'borderTopWidth')], foot: [g('.foot', 'backgroundColor'), g('.foot', 'borderTopWidth'), g('.foot p', 'color')], footSvg: getComputedStyle(document.querySelector('.foot svg path[fill="#FFF6E0"]')).fill,
          logo: (() => { const i = document.querySelector('.s-logo img'), b = i.getBoundingClientRect(); return { src: i.currentSrc.split('/').pop(), h: b.height, nat: i.naturalWidth, right: innerWidth - b.right, vis: getComputedStyle(i.parentElement).display }; })(),
          btn: [g('.mood-btn', 'backgroundColor'), g('.mood-btn', 'borderTopColor'), g('.mood-btn', 'borderTopWidth'), g('.mood-btn', 'borderRadius'), g('.mood-btn', 'fontFamily'), g('.mood-btn', 'fontWeight')],
          doorsVis: getComputedStyle(document.querySelector('.doors')).display, cardVis: !document.getElementById('card').hidden };
      });
      expect(e.bg === 'rgb(247, 245, 242)' && e.htmlBg === 'rgb(247, 245, 242)', 'elegant: the appraisal page colour behind it: ' + e.bg);
      expect(/Cormorant/.test(e.wmFont) && e.wmW === '500' && e.spans === 'inline,inline' && e.wmH < e.wmFs * 1.4, 'elegant: the name in Cormorant 500 on one line: ' + JSON.stringify([e.wmFont, e.wmW, e.spans, e.wmH, e.wmFs]));
      expect(e.tag === 'noun ' + DEF && /Barlow/.test(e.tagFont) && /Cormorant/.test(e.posFont) && e.tagStyle === 'italic' && e.tagColor === 'rgb(110, 106, 101)' && e.tagAlign === 'center', 'elegant: the definition under the name, Barlow, muted, centred, noun in Cormorant italic: ' + JSON.stringify([e.tag, e.tagFont, e.tagStyle, e.tagColor, e.tagAlign]));
      expect(e.lead !== 'none' && /Cormorant/.test(e.say) && e.sayW === '500', 'elegant: the lead line stays above the Who-do line, which is Cormorant 500');
      expect(e.kids.every(d => d === 'none'), 'elegant: the sky, rays, sun and cut-out sun mark are hidden: ' + e.kids);
      expect(e.shapes.length > 3 && e.shapes.every(x => x[0] === 'none' && x[1] === 'rgb(43, 42, 40)' && x[2] === '1.2px' && x[3] === 'non-scaling-stroke'), 'elegant: every other shape is a 1.2px ink line, no fill: ' + JSON.stringify(e.shapes.slice(0, 2)));
      expect(Math.abs(Number(e.op) - 0.42) < 0.01, 'elegant: the drawing is faint: ' + e.op);
      expect(e.door[0] === 'rgb(194, 58, 37)' && e.door[1] === 'rgb(255, 255, 255)' && e.door[2] === '6px' && /Barlow/.test(e.door[3]) && e.door[4] === '600', 'elegant: the report door is a red filled button, Barlow 600, 6px corners: ' + JSON.stringify(e.door));
      expect(e.door2[0] === 'rgb(255, 255, 255)' && e.door2[1] === 'rgb(43, 42, 40)' && e.door2[2] === '1px' && e.door2[3] === '6px', 'elegant: Ask Tim is a white outlined button: ' + JSON.stringify(e.door2));
      expect(e.card[0] === 'rgb(255, 255, 255)' && e.card[1] === 'rgb(228, 224, 218)' && e.card[2] === '1px' && e.cardVis, 'elegant: Tim\'s card is white with a 1px line: ' + JSON.stringify(e.card));
      expect(e.foot[0] === 'rgb(247, 245, 242)' && e.foot[1] === '1px' && e.foot[2] === 'rgb(110, 106, 101)' && e.footSvg === 'rgb(43, 42, 40)', 'elegant: the footer on the page colour with a top line, Powered by McGuire in charcoal, licence muted: ' + JSON.stringify([e.foot, e.footSvg]));
      expect(e.logo.src === 'logo-light.png' && e.logo.h === 28 && e.logo.nat === 622 && e.logo.right === 12, 'elegant: the McGuire logo top right, 28px high on a phone (light version): ' + JSON.stringify(e.logo));
      expect(e.btn[0] === 'rgb(255, 255, 255)' && e.btn[1] === 'rgb(43, 42, 40)' && e.btn[2] === '1px' && e.btn[3] === '6px' && /Barlow/.test(e.btn[4]) && e.btn[5] === '600', 'elegant: the button is white, 1px ink border, 6px corners, Barlow 600: ' + JSON.stringify(e.btn));
      // the weather and everything that moves is gone
      expect(await gone(p, '.wxs') && await gone(p, '.wxc') && await gone(p, '.wxpause'), 'elegant: no weather layer, no canvas, no pause or fast forward');
      expect(await p.$$eval('.scene .wxfx', es => es.every(x => getComputedStyle(x).display === 'none')), 'elegant: no snow shapes in the drawing');
      const st = await p.evaluate(() => WX.state());
      expect(st.look === 'elegant' && !st.running && !st.weather && st.level === 0 && st.cameos.length === 0, 'elegant: WX.state() shows nothing running: ' + JSON.stringify(st));
      expect(await p.evaluate(() => WX.weather('squall') === false && WX.cameo('penguin') === false), 'elegant: no weather or cameo can start');
      const ink = await p.evaluate(() => { const c = document.querySelector('canvas.wxc'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n; });
      expect(ink === 0, 'elegant: the canvas is clear');
      await p.waitForTimeout(500);
      const st2 = await p.evaluate(() => WX.state()); expect(st2.cameos.length === 0 && !st2.weather, 'elegant: still nothing after a moment');
      // the own fonts, never Google's
      const loaded = s.reqs.map(fnt).filter(Boolean);
      expect(loaded.some(f => /^cormorant-garamond-latin-500/.test(f)) && loaded.some(f => /^barlow-latin-600/.test(f)) && s.reqs.every(u => !/googleapis|gstatic/.test(u)), 'elegant: Cormorant and Barlow from the page\'s own folder, nothing from Google: ' + loaded.join(' '));
      expect(s.reqs.some(u => /logo-light\.png/.test(u)) && !s.reqs.some(u => /logo-dark\.png/.test(u)), 'elegant: only the light logo is fetched in light mode');
      // it all still works: Show me another, the card, Ask Tim
      const seen = []; for (let i = 0; i < 3; i++) { await p.click('#another'); seen.push((await scene(p)).n); }
      expect(seen.join() === '1,2,0', 'elegant: Show me another still goes round all three: ' + seen);
      await p.click('#ask'); await p.waitForSelector('#ways a');
      expect((await p.$$('#ways a')).length === 6 && await p.isHidden('#stunners'), 'elegant: Ask Tim still opens the ways');
      const wayLook = await p.$eval('#ways a', e => { const c = getComputedStyle(e); return [c.backgroundColor, c.color, c.borderTopWidth, c.borderRadius]; });
      expect(wayLook[0] === 'rgb(255, 255, 255)' && wayLook[1] === 'rgb(43, 42, 40)' && wayLook[3] === '6px', 'elegant: the ways are restyled and readable: ' + wayLook);
      await p.keyboard.press('Escape'); expect(await p.isVisible('#stunners'), 'elegant: Esc still closes it');
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      // and back: the fun poster, the weather runs again
      await p.click('.mood-btn');
      expect(await html(p) === 'fun' && await btnText(p) === 'Less fun please' && await p.evaluate(() => localStorage.getItem('ds-look')) === 'fun', 'look: back to fun, saved');
      expect(await p.getAttribute('.doors a', 'href') === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front&look=fun', 'look: the link carries fun now they have chosen it');
      const back = await p.evaluate(() => ({ st: WX.state(), vis: ['.wxs', '.wxc', '.wxpause'].map(x => getComputedStyle(document.querySelector(x)).display !== 'none') }));
      expect(back.st.look === 'fun' && back.st.running && !back.st.lessMotion && back.vis.every(Boolean), 'fun again: the weather layer and buttons are back and it runs: ' + JSON.stringify(back));
      expect(await p.evaluate(() => WX.weather('squall')), 'fun again: a squall can start');
      await p.waitForTimeout(1200);
      const rain = await p.evaluate(() => { const c = document.querySelector('canvas.wxc'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n; });
      expect(rain > 50, 'fun again: the rain falls: ' + rain);
      expect(await p.evaluate(() => getComputedStyle(document.querySelector('.s-logo')).display) === 'none' , 'fun again: no elegant logo');
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // Dunedin Sound music: silent until tapped, every visit; the speaker, fast forward and pause in one row level with the look switch
    for (const [w, h] of [[360, 640], [390, 844], [1440, 900]]) {
      const s = await open({ w, h, at: nz(15) }), p = s.page, label = 'music ' + w;
      await p.waitForFunction(() => window.DSOUND && window.WX);
      const st0 = await p.evaluate(() => DSOUND.state());
      expect(!st0.playing && !st0.ctx, label + ': silent on arrival, no sound made or prepared: ' + JSON.stringify(st0));
      expect(await p.getAttribute('.wxsnd', 'aria-pressed') === 'false' && await p.getAttribute('.wxsnd', 'aria-label') === 'Play some music', label + ': the speaker reads Play some music');
      const row = await p.evaluate(() => { const b = e => { const r = e.getBoundingClientRect(); return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, width: r.width, height: r.height }; };
        return { mood: b(document.querySelector('.mood-btn')), kids: [...document.querySelector('.wxbar').children].map(e => e.className), btns: [...document.querySelectorAll('.wxbar > button')].map(b), wm: b(document.querySelector('.wm')) }; });
      expect(row.kids.join() === 'anotherIc,wxsnd,wxpause wxff,wxpause', label + ': one row: show me another, music, fast forward, pause: ' + row.kids);
      const mid = x => (x.top + x.bottom) / 2;
      expect(row.btns.every(x => x.width >= 44 && x.height >= 44 && x.right <= w && x.left > row.mood.right && Math.abs(mid(x) - mid(row.mood)) <= 4), label + ': all four on screen, 44px, to the right of the switch and level with it: ' + JSON.stringify(row));
      expect(row.btns.every(x => !overlap(x, row.wm)), label + ': the row does not cover the name');
      await p.click('.wxsnd'); await p.waitForTimeout(300);
      const st1 = await p.evaluate(() => DSOUND.state());
      expect(st1.playing && st1.ctx && await p.getAttribute('.wxsnd', 'aria-pressed') === 'true' && await p.getAttribute('.wxsnd', 'aria-label') === 'Mute the music', label + ': a tap plays: ' + JSON.stringify(st1));
      const now = await p.evaluate(() => { const n = document.querySelector('.wxnow'); return { on: n.classList.contains('on'), t: n.textContent }; });
      expect(now.on && /An original tune in the Dunedin Sound style/.test(now.t) && DSOUND_NAMES.some(n => now.t.includes(n)), label + ': it says what is playing: ' + now.t);
      expect(await noScroll(p), label + ': playing, no sideways scroll');
      await p.click('.wxsnd');
      expect(!(await p.evaluate(() => DSOUND.state().playing)) && await p.getAttribute('.wxsnd', 'aria-label') === 'Play some music', label + ': a second tap mutes');
      if (w === 390) {
        // the weather buttons still work from the row
        await p.click('.wxpause:not(.wxff)');
        expect(!(await p.evaluate(() => WX.state().running)), label + ': pause still stops the weather from the row');
        await p.click('.wxpause:not(.wxff)');
        // elegant stops it and hides the row; back in fun it stays silent
        await p.click('.wxsnd'); await p.click('.mood-btn'); await p.waitForTimeout(200);
        expect(!(await p.evaluate(() => DSOUND.state().playing)) && await gone(p, '.wxbar') && await gone(p, '.wxnow'), label + ': elegant stops the music and hides the row');
        await p.click('.mood-btn'); await p.waitForTimeout(200);
        expect(!(await p.evaluate(() => DSOUND.state().playing)) && !(await gone(p, '.wxbar')), label + ': back in fun, the row is back and it stays silent');
        // silent on every visit, even after it was playing
        await p.click('.wxsnd'); await p.reload(); await p.waitForFunction(() => window.DSOUND);
        const st2 = await p.evaluate(() => DSOUND.state());
        expect(!st2.playing && !st2.ctx, label + ': silent again on the next visit: ' + JSON.stringify(st2));
      }
      expect(!s.perr.length, label + ': no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // the saved choice is used on the next load, with no flash (set before the page paints); ?look= on arrival wins and is saved
    {
      const s = await open({ at: nz(15) }), p = s.page;
      await p.click('.mood-btn');
      await p.reload(); await p.evaluate(() => document.fonts.ready);
      expect(await html(p) === 'elegant' && await btnText(p) === 'More fun please' && (await p.evaluate(() => WX.state().look)) === 'elegant', 'look: the saved choice is used on the next load');
      expect(await p.getAttribute('.doors a', 'href') === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front&look=elegant', 'look: and carried on the report link');
      await s.ctx.close();
      // the attribute is there before the body is parsed (no flash): the first thing the page does
      const s2 = await open({ at: nz(15) });
      await s2.page.evaluate(() => localStorage.setItem('ds-look', 'elegant'));
      await s2.page.addInitScript(() => { document.addEventListener('readystatechange', () => { if (!window.__early && document.readyState === 'interactive') window.__early = document.documentElement.getAttribute('data-look'); }); window.__first = null; new MutationObserver(() => { if (!window.__first && document.body) window.__first = document.documentElement.getAttribute('data-look'); }).observe(document, { childList: true, subtree: true }); });
      await s2.page.reload();
      expect(await s2.page.evaluate(() => window.__first === 'elegant'), 'look: the look is set before the page body appears (no flash of the wrong look)');
      await s2.ctx.close();
      // ?look= wins over what was saved, and is saved
      const s3 = await open({ at: nz(15), q: '?look=elegant' });
      expect(await html(s3.page) === 'elegant' && await s3.page.evaluate(() => localStorage.getItem('ds-look')) === 'elegant', 'look: ?look=elegant on arrival wins and is saved');
      expect(await s3.page.getAttribute('.doors a', 'href') === 'https://portal.dunnerstunner.co.nz/sales-report/?from=front&look=elegant', 'look: arriving with a look counts as a choice for the link');
      await s3.page.goto(URL0 + '?look=fun'); await s3.page.evaluate(() => document.fonts.ready);
      expect(await html(s3.page) === 'fun' && await s3.page.evaluate(() => localStorage.getItem('ds-look')) === 'fun', 'look: ?look=fun beats a saved elegant, and is saved');
      await s3.page.goto(URL0 + '?look=wild');
      expect(await html(s3.page) === 'fun', 'look: an unknown ?look= is ignored (the saved choice stands)');
      await s3.page.evaluate(() => localStorage.setItem('ds-look', 'elegant')); await s3.page.goto(URL0 + '?look=wild');
      expect(await html(s3.page) === 'elegant', 'look: an unknown ?look= leaves a saved choice alone');
      expect(!s3.perr.length, 'no page errors: ' + s3.perr.join(' | '));
      await s3.ctx.close();
    }
    // no storage at all (a private window that blocks it): both looks still work, nothing breaks
    {
      const s = await open({ at: nz(15) }), p = s.page;
      await p.addInitScript(() => { Object.defineProperty(window, 'localStorage', { get() { throw new Error('blocked'); } }); });
      await p.reload();
      expect(await html(p) === 'fun', 'look: with storage blocked it starts in fun');
      await p.click('.mood-btn');
      expect(await html(p) === 'elegant' && await btnText(p) === 'More fun please', 'look: with storage blocked the switch still works');
      expect(!s.perr.length, 'no page errors with storage blocked: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // dark mode: the poster is the same; elegant takes the appraisal dark colours
    {
      const s = await open({ at: nz(7), scheme: 'dark' }), p = s.page;
      const fun = await p.evaluate(() => ({ bg: getComputedStyle(document.documentElement).backgroundColor, main: getComputedStyle(document.querySelector('main')).backgroundColor, door: getComputedStyle(document.querySelector('.doors a')).backgroundColor }));
      expect(fun.bg === 'rgb(11, 42, 58)' && fun.door === 'rgb(255, 181, 46)', 'dark: the fun poster is the same as in light: ' + JSON.stringify(fun));
      await p.click('.mood-btn'); await p.mouse.move(200, 500); await p.evaluate(() => document.fonts.ready);
      const e = await p.evaluate(() => { const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr]; return { bg: g('main', 'backgroundColor'), htmlBg: g('html', 'backgroundColor'), wm: g('.wm', 'color'), muted: g('.def', 'color'), door: [g('.doors a', 'backgroundColor'), g('.doors a', 'color')], door2: [g('.doors button', 'backgroundColor'), g('.doors button', 'color'), g('.doors button', 'borderTopColor')], card: g('.card', 'backgroundColor'), line: g('.card', 'borderTopColor'), foot: g('.foot', 'borderTopColor'), logo: document.querySelector('.s-logo img').currentSrc.split('/').pop(), btn: [g('.mood-btn', 'backgroundColor'), g('.mood-btn', 'color')], svg: getComputedStyle(document.querySelectorAll('.scene.on > path')[4]).stroke }; });
      expect(e.bg === 'rgb(24, 23, 22)' && e.htmlBg === 'rgb(24, 23, 22)' && e.wm === 'rgb(242, 238, 233)' && e.muted === 'rgb(168, 162, 155)', 'dark elegant: page, ink and muted colours: ' + JSON.stringify([e.bg, e.wm, e.muted]));
      expect(e.door[0] === 'rgb(240, 100, 76)' && e.door[1] === 'rgb(24, 23, 22)', 'dark elegant: the report door is the lighter red with dark text: ' + e.door);
      expect(e.door2[0] === 'rgb(34, 33, 32)' && e.door2[1] === 'rgb(242, 238, 233)' && e.card === 'rgb(34, 33, 32)' && e.line === 'rgb(58, 56, 53)' && e.foot === 'rgb(58, 56, 53)', 'dark elegant: surfaces and lines: ' + JSON.stringify([e.door2, e.card, e.line]));
      expect(e.logo === 'logo-dark.png' && e.svg === 'rgb(242, 238, 233)', 'dark elegant: the dark logo, the drawing in light ink: ' + e.logo + ' ' + e.svg);
      expect(e.btn[0] === 'rgb(34, 33, 32)' && e.btn[1] === 'rgb(242, 238, 233)', 'dark elegant: the button on the dark surface: ' + e.btn);
      await s.ctx.close();
    }
    // less motion: still in fun; elegant clears it; back in fun it is still again
    {
      const s = await open({ rm: true, q: '?scene=afternoon' }), p = s.page;
      await p.waitForFunction(() => window.WX);
      await p.click('.mood-btn'); await p.waitForTimeout(200);
      let st = await p.evaluate(() => WX.state());
      expect(st.look === 'elegant' && !st.running && st.cameos.length === 0, 'less motion, elegant: nothing standing or moving: ' + JSON.stringify(st));
      await p.click('.mood-btn'); await p.waitForTimeout(300);
      st = await p.evaluate(() => WX.state());
      expect(st.look === 'fun' && st.lessMotion && !st.running && st.cameos.join() === 'umbrellas,sealion' && await p.getAttribute('.wxpause:not(.wxff)', 'aria-label') === 'Play the weather', 'less motion, back in fun: still, as before: ' + JSON.stringify(st));
      expect(!(await p.evaluate(() => WX.weather('hail'))), 'less motion, back in fun: no weather starts by itself');
      await s.ctx.close();
    }
    // a visitor who has the elegant look saved and arrives on a short clock: no scene logic breaks (Show me another while elegant, then fun)
    {
      const s = await open({ at: nz(7), q: '?look=elegant' }), p = s.page;
      await p.click('#another'); await p.click('#another');
      await p.click('.mood-btn'); await p.waitForTimeout(300);
      const st = await p.evaluate(() => WX.state());
      expect(st.scene === 2 && st.look === 'fun' && st.running && !st.lessMotion, 'look: a scene picked in elegant is the scene in fun, and the weather runs: ' + JSON.stringify(st));
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // small phones (Tim, 20 Dec 2026: a friend's phone cut his name): the name fits, the top row's buttons never touch the look switch,
    // and on short screens the scrolling line gives way to the Who-do line
    for (const [w, h] of [[320, 568], [360, 640], [390, 844]]) {
      const s = await open({ at: nz(7), w, h }), p = s.page;
      await p.waitForFunction(() => !document.getElementById('card').hidden);
      const r = await p.evaluate(() => { const n = document.getElementById('cardName'), m = document.querySelector('.mood-btn').getBoundingClientRect(), bar = document.querySelector('.wxbar').getBoundingClientRect();
        const wm = document.querySelector('.wm').getBoundingClientRect(), sun = [...document.querySelectorAll('.scene.on circle, .scene.on use')].map(e => e.getBoundingClientRect()).filter(x => x.width > 60).sort((a, b) => b.width - a.width)[0];
        return { clear: !sun || wm.bottom <= sun.top + 2, cut: n.scrollWidth > n.clientWidth + 1, gap: bar.left - m.right, tick: getComputedStyle(document.getElementById('tick')).display, who: getComputedStyle(document.getElementById('who')).display }; });
      expect(r.clear && !r.cut && r.gap >= 4 && r.who === 'none' && (h <= 700 ? r.tick === 'none' : r.tick !== 'none'), `small phones ${w}x${h}: name whole, top row clear, no Who-do line on phones (Tim 7:13pm), scrolling line only when there is room: ` + JSON.stringify(r));
      expect(await noScroll(p), `small phones ${w}x${h}: no sideways scroll`);
      await s.ctx.close();
    }
    // layout: no sideways scroll at 360, 390 and 1440, both looks, light and dark, open and closed; the button never covers the name or the weather buttons
    for (const look of ['fun', 'elegant']) for (const scheme of ['light', 'dark']) for (const [w, h] of [[360, 640], [390, 844], [1440, 900]]) {
      const s = await open({ w, h, at: nz(15), q: '?look=' + look, scheme }), p = s.page;
      await p.waitForSelector('#card:not([hidden])'); await p.evaluate(() => document.fonts.ready);
      expect(await noScroll(p), `look ${look} ${scheme} ${w} x ${h}: no sideways scroll`);
      await p.click('#ask'); await p.waitForSelector('#ways a');
      expect(await noScroll(p), `look ${look} ${scheme} ${w} x ${h}, Ask Tim open: no sideways scroll`);
      await p.click('#ask');
      const r = await p.evaluate(() => { const b = e => { const r = e.getBoundingClientRect(); return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, width: r.width, height: r.height }; };
        return { btn: b(document.querySelector('.mood-btn')), wm: b(document.querySelector('.wm')), tag: b(document.getElementById('def')), logo: b(document.querySelector('.s-logo')), pauses: [...document.querySelectorAll('.wxpause')].map(b) }; });
      expect(r.btn.height >= 40 && r.btn.left >= 0 && r.btn.right <= w, `look ${look} ${w}: the button is 40px high and on screen`);
      expect(!overlap(r.btn, r.wm), `look ${look} ${scheme} ${w} x ${h}: the button does not cover the name: ${JSON.stringify([r.btn, r.wm])}`);
      if (look === 'elegant' || w > 700) expect(!overlap(r.btn, r.tag) && r.tag.height > 0, `look ${look} ${scheme} ${w} x ${h}: the definition shows and the button does not cover it`);
      if (look === 'fun') expect(r.pauses.length === 2 && r.pauses.every(x => !overlap(r.btn, x)), `look fun ${w}: the weather buttons do not collide with the switch`);
      if (look === 'elegant') expect(!overlap(r.btn, r.logo) && r.logo.width > 0 && !overlap(r.logo, r.wm), `look elegant ${w}: the logo and the switch do not collide, or cover the name`);
      expect(!s.perr.length, 'no page errors: ' + s.perr.join(' | '));
      await s.ctx.close();
    }
    // pictures
    for (const [w, h, label] of [[390, 844, 'phone'], [1440, 900, 'computer']]) {
      for (const [look, scheme] of [['fun', 'light'], ['elegant', 'light'], ['elegant', 'dark']]) {
        const s = await open({ w, h, at: nz(7), q: '?look=' + look, scheme }); await s.page.waitForSelector('#card:not([hidden])'); await s.page.evaluate(() => document.fonts.ready);
        await s.page.screenshot({ path: `front_look_${look}_${label}${look === 'elegant' ? '_' + scheme : ''}.png` }); await s.ctx.close();
      }
    }
  } catch (e) { errs.push('crashed: ' + (e && e.stack || e)); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { "errs": errs }), null, 2).replace('"errs": [\n  ]', '"errs": []'));
})();
