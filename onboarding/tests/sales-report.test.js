// The Dunedin Sales Report's page (068): sales-report/index.html, built by build.py, against a fake sales-report edge function with
// invented sales only (every address Rb, suburbs Rbvale, St/Saint Rbclair, Rbhill and Rbdale). Checks: a page of its own (no portal
// script, no offline helper, no Google fonts, nothing from the portal shell); the teaser (city figures and suburb counts, never an
// address, price or photo; a link per suburb; the wall with the "I'd also like" tick empty (wanted only, never consent); the hidden field; the tag on
// the link: print or online); the sign-up (checked on the page, only the form's fields sent, check your email, send again); the
// emailed link (#r=: kept on this device, taken out of the address bar); the report (figures, a year of sales on the shared chart with a
// tap for the sale, chips, tiles with photos through the shared photo viewer, by bedrooms, the area that opens as one with its
// suburbs, every sale); the optional steps; the market update yes on the report (the door's exact words, first when they ticked the
// form); the form waits 3.5 seconds after its stamp; a broken link after the # (#%) read as no suburb; a link that isn't live; phone width 390 px with no sideways scroll, light and dark.
// The look switch (Tim, 19 Dec 2026): the page is elegant as it always was, plus a "More fun please" button at the right of the top bar; fun is the poster look of the front page
// (cream page, ink, Anybody and Hanken from the front page's folder, square corners, the wordmark, a flat band in the sky of the hour with that hour's scene at its foot, an ink footer with
// Powered by McGuire), the header video not loaded at all; one look.js built in from front/look.js; the choice kept on the device only, ?look= on arrival wins; fun reads well in dark mode too;
// the report, chips, tiles and photo viewer still work in fun; no sideways scroll at 360, 390 and 1440 in both looks, light and dark; the word "discreet" nowhere.
// The Riviera weather in the header (Tim, 20 Dec 2026): front/weather.js built in once; in fun the whole drawing of the hour sits over the crop, the weather
// runs behind the words with pause and fast forward, a squall darkens the strip above the drawing, cameos visit; the scene follows the clock while open;
// less motion is a still scene; elegant stands it still and clears it.
// Screenshots: tests/out/sales_report_* (sales_report_look_* for the two looks).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), vm = require('vm');
const ROOT = path.join(__dirname, '..', '..');
const page0 = fs.readFileSync(path.join(ROOT, 'sales-report', 'index.html'), 'utf8');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const SB = (/fn: '(https:\/\/[a-z0-9]+\.supabase\.co)\/functions\/v1\/sales-report'/.exec(page0) || [])[1];
const PK = 'https://packages.dunnerstunner.co.nz', URL0 = PK + '/sales-report/';
const TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX';
const WXJS = fs.readFileSync(path.join(ROOT, 'front', 'weather.js'), 'utf8');
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const day = n => new Date(Date.parse(today + 'T12:00:00Z') - n * 864e5).toISOString().slice(0, 10);
const yearAgo = (() => { const d = new Date(today + 'T12:00:00Z'); d.setUTCFullYear(d.getUTCFullYear() - 1); return d.toISOString().slice(0, 10); })();
// invented sales: [id, address, suburb, date, price, beds, floor, land, days, photos]
const rows = [];
const add = (n, sub, street, base, photos) => { for (let i = 0; i < n; i++) rows.push([`00000000-0000-4000-8000-${String(rows.length + 1).padStart(12, '0')}`, `${i + 1} Rb${street} Street`, sub, day(3 + i * 11), base + i * 23000, 2 + (i % 4), 90 + i * 3, 400 + i * 10, 10 + i, photos && i % 3 === 0 ? 2 : 0]); };
add(20, 'Rbvale', 'vale', 480000, true); add(14, 'Saint Rbclair', 'clair', 650000, true); add(6, 'Rbhill', 'hill', 520000, false); add(4, 'Rbdale', 'dale', 540000, false);
rows.sort((a, b) => a[3] < b[3] ? 1 : -1);
const counts = rows.reduce((o, r) => { o[r[2]] = (o[r[2]] || 0) + 1; return o; }, {});
const groups = [{ name: 'Rbhill suburbs', suburbs: ['Rbdale', 'Rbhill'] }];
const look = { header: { video: SB + '/storage/v1/object/sign/header-library/clips/rb.mp4?token=t', still: SB + '/storage/v1/object/sign/header-library/stills/rb.jpg?token=t', credit: 'DunedinNZ' },
  review: { reviewer: 'Rb T.', rating: 5, on: day(30), body: 'Rb was a pleasure to deal with. Invented words for a test.' },
  contact: { name: 'Rb Agent', licence: 'Licensed under the REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', photo_path: 'profile/rb.jpg', about: { heading: 'About Rb', body: 'Rb has sold homes in Rbvale for years.\n\nA second paragraph.', image_path: null } } };
// (071) the texts card: its words as the database gives them; tx is the request's state as the door answers it
const ASK_T = { heading: 'Know what\'s sold near you', line: 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.', note: 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.', button: 'Text me about sales near me',
  words: 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.', call_words: "We'll text you to confirm. Reply STOP to end." };
let tx = { on: false, state: 'none', unchecked: false, suburb: null, mobile: null, checked: false }, txReply = null, landSub = 'Rbvale', rowsNow = null;   // rowsNow (077): other sales for one check
const txOut = () => Object.assign({ ask: ASK_T }, tx);
const ASK = { button: "Yes, send me Tim's monthly Dunedin market update", note: 'By email, once a month. Unsubscribe any time.' };
let calls = [], live = true, more = { address: false, timing: null, call: false }, stampN = 0, reportErr = false, busyN = 0;   // busyN: the next answers to report or more are "busy" (seventh review)
function fake(b) {
  b.__t = Date.now(); calls.push(b);
  if (b.action === 'open') return { ok: true, from: yearAgo, to: today, homes: rows.length, median: 600000, days: 21, latest: rows[0][3], suburbs: counts, groups, look, stamp: String(1797539305950 + stampN++) + '.e8baebe4a3031e63d863a6229527794b' };
  if (b.action === 'signup') return { ok: true };
  if ((b.action === 'report' || b.action === 'more') && busyN > 0) { busyN--; return { ok: false, reason: 'busy' }; }
  if (b.action === 'report' && reportErr) return { ok: false, reason: 'error' };
  if (b.action === 'report') return b.token === TOK && live ? { ok: true, first_name: 'Robin', from: yearAgo, to: today, rows: rowsNow || rows, groups, look, more, consent_ask: ASK, texts: txOut() } : { ok: false, reason: 'closed' };
  if (b.action === 'texts') {
    if (txReply) { const r = txReply; txReply = null; return r; }
    if (b.stop === true) tx = Object.assign({}, tx, { state: 'stopped', checked: false });
    else if (b.hour) tx = Object.assign({}, tx, { hour: +b.hour });   // 131
    else if (tx.state === 'on' && b.mobile === '') tx = Object.assign({}, tx, { suburb: b.suburbs[0], suburbs: b.suburbs });
    else tx = Object.assign({}, tx, { state: 'waiting', suburb: b.suburbs[0], suburbs: b.suburbs, mobile: b.mobile, checked: false, unchecked: false });
    return { ok: true, texts: txOut() };
  }
  if (b.action === 'text_open') return b.code === 'Rb_code-0001' ? { ok: true, token: TOK, suburb: landSub } : { ok: false, reason: 'closed' };
  if (b.action === 'photos') { const p = {}; (b.ids || []).forEach(id => { p[id] = [SB + '/storage/v1/object/sign/sales-library/sales/' + id + '/a.jpg?token=t', SB + '/storage/v1/object/sign/sales-library/sales/' + id + '/b.jpg?token=t']; }); return { ok: true, photos: p }; }
  if (b.action === 'more') { if (b.address) more.address = true; if (b.timing) more.timing = b.timing; if (b.call) more.call = true; if (b.consent === true) more.consent = true;
    return Object.assign({ ok: true, more }, b.call ? { mobile: { mobile: b.mobile || tx.call_mobile || tx.mobile, checked: !b.mobile && tx.call_checked === true } } : {}); }
  return { error: 'Bad request' };
}

// the chart on its own (market-core.js in a sandbox)
{
  const ctx = { window: {}, console }; vm.createContext(ctx); vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8'), ctx);
  const M = ctx.window.MKT;
  const pts = [{ id: 'a', price: 500000, date: day(10), label: '1 Rb Street', on: true }, { id: 'b', price: 600000, date: day(100), label: '2 Rb Street' }, { id: 'c', price: 9000000, date: day(200), label: '3 Rb <Street>' }];
  const h = M.yearSales(pts, { from: yearAgo, to: today, shade: { from: day(90) }, onWords: 'Sold in the last three months' });
  expect((h.match(/class="mk-sale/g) || []).length === 6 && (h.match(/class="mk-sale on"/g) || []).length === 2, 'chart: each sale drawn on the phone and the wide drawing, the chosen one picked out');
  expect(h.includes('3 Rb &lt;Street&gt;') && !h.includes('<Street>'), 'chart: labels escaped');
  const many = Array.from({ length: 40 }, (_, i) => ({ id: 'm' + i, price: 500000 + i * 5000, date: day(5 + i * 8), label: i + ' Rb Street' })).concat([{ id: 'dear', price: 9000000, date: day(50), label: 'Dear Rb Street' }]);
  const hm = M.yearSales(many, { from: yearAgo, to: today });
  expect(/Dear Rb Street: \$9,000,000, [^<]*\(above the top of the chart\)/.test(hm) && !/\$9M/.test(hm), 'chart: one very dear sale sits on the edge and says so, and doesn\'t stretch the scale');
  expect((h.match(/class="mk-shade"/g) || []).length === 2 && h.includes('Sold in the last three months'), 'chart: the latest months shaded, the key in plain words');
  expect(M.yearSales([], {}) === '', 'chart: nothing to draw, nothing drawn');
  const hb = M.yearSales(pts, { from: yearAgo, to: today, shade: { lo: 450000, hi: 550000 } });
  expect(/class="mk-shade" x="46" y=/.test(hb), 'chart: a price band shaded across the width');
}
// the look switch is built in from the one source
{ const lj = fs.readFileSync(path.join(ROOT, 'front', 'look.js'), 'utf8');
  expect(page0.includes(lj) && page0.split(lj).length === 2 && /<script data-default="elegant">/.test(page0), 'look: front/look.js built in once, the report starting elegant');
  expect(!/discreet/i.test(page0), 'the word "discreet" is nowhere in the sales report');
  expect((page0.match(/<svg class="scene" data-n="[012]" viewBox="0 0 1280 800"/g) || []).length === 3 && /<path id="hsSun"/.test(page0) && !/<template id="heroScenes">/.test(page0), 'look: the three scenes of the hour are in the page whole, the sun mark once');
  expect(!page0.includes(WXJS.slice(0, 400)) && /wx: 'https:\/\/packages\.dunnerstunner\.co\.nz\/front\/weather\.js'/.test(page0), 'weather: front/weather.js is loaded from the front page\'s folder, never copied in (Tim, 20 Dec 2026)');
  expect(/\.wxpause \{/.test(page0) && /\.wxff \{/.test(page0), 'weather: its rules (pause and fast forward buttons) come from the front page');
  expect(/https:\/\/packages\.dunnerstunner\.co\.nz\/front\/fonts\/anybody-latin-wdth-normal\.woff2/.test(page0) && /https:\/\/packages\.dunnerstunner\.co\.nz\/front\/fonts\/hanken-grotesk-latin-wght-normal\.woff2/.test(page0), 'look: the fun fonts are the front page\'s, by absolute address'); }
// the built page on its own
expect(SB && /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(SB), 'the page knows the database address');
expect(!/portal\.js|sw\.js|serviceWorker|supabase-js|fonts\.googleapis/.test(page0), 'no portal script, offline helper, database library or Google fonts in the page');
expect(/<link rel="canonical" href="https:\/\/portal\.dunnerstunner\.co\.nz\/sales-report\/">/.test(page0) && /og:title/.test(page0), 'the permalink is the page\'s canonical address, with a link preview');
// the share preview (Tim, 18 Dec 2026, design C): one 1200 x 630 picture beside the page, named in the page by its full permalink address
{ const img = fs.readFileSync(path.join(ROOT, 'sales-report', 'share.jpg'));
  const sof = (() => { for (let i = 2; i < img.length - 9; i++) if (img[i] === 0xFF && (img[i + 1] === 0xC0 || img[i + 1] === 0xC2)) return { h: img.readUInt16BE(i + 5), w: img.readUInt16BE(i + 7) }; return {}; })();
  expect(img[0] === 0xFF && img[1] === 0xD8 && sof.w === 1200 && sof.h === 630 && img.length < 400000, 'the share picture is a 1200 x 630 JPEG under 400 KB: ' + JSON.stringify(sof) + ' ' + img.length);
  // 082: or, once Tim has saved one and build.py's SHARE_PICTURE is on, the saved picture's one public address (tests/share-picture.test.js)
  const saved = +/^SHARE_PICTURE = (\d+)$/m.exec(fs.readFileSync(path.join(ROOT, 'onboarding', 'src', 'build.py'), 'utf8'))[1], pic = saved ? SB + '/storage/v1/object/public/site-public/share/sales-report.jpg?v=' + saved : 'https://portal.dunnerstunner.co.nz/sales-report/share.jpg';
  expect(page0.includes('<meta property="og:image" content="' + pic + '">') && /og:image:width" content="1200"/.test(page0) && /og:image:height" content="630"/.test(page0) && /twitter:card" content="summary_large_image"/.test(page0), 'the link preview names the share picture by its full address, with its size'); }
expect(!/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(page0) && !/\u2014|\u2013/.test(page0), 'no email address written into the page, no dashes');
expect(page0.length < 194000, 'the page is light (it carries the three fun scenes, the sun mark kept once, the texts card with 077\'s suburb picker, and 078\'s sign-up panel): ' + page0.length + ' bytes');
expect(/\.lbx-img/.test(page0) && /--accent-fill/.test(page0) && /barlow-latin-400-normal\.woff2/.test(page0), 'the portal\'s own photo viewer, colours and fonts');

const nzAt = (h, m) => new Date(Date.UTC(2026, 11, 19, h - 13, m || 0));   // an instant, by the New Zealand clock (December: UTC+13)
(async () => {
  const b = await chromium.launch();
  const picked = p => p.evaluate(() => [...document.querySelectorAll('#txGot button')].map(b => b.dataset.off));   // 077: the suburbs chosen on the card
  const only = async (p, n) => { if (await p.$('#txAdd')) await p.click('#txAdd'); if (await p.$('#txClear')) await p.click('#txClear'); for (const v of await picked(p)) if (v !== n) await p.click(`#txGot button[data-off="${v}"]`); await p.check(`#txList input[value="${n}"]`); };
  async function open(o) {
    o = o || {};
    const ctx = await b.newContext({ viewport: { width: o.w || 390, height: 860 }, colorScheme: o.scheme || 'light', hasTouch: (o.w || 390) < 500, isMobile: (o.w || 390) < 500 }); ctx.setDefaultTimeout(10000);
    const reqs = [];
    ctx.on('request', r => reqs.push(r.url()));
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(URL0 + '**', r => r.fulfill({ contentType: 'text/html', body: page0 }));
    await ctx.route(PK + '/onboarding/**', r => r.fulfill({ status: 404, body: '' }));
    // the real logo and lettering, so the top bar is measured as people see it
    await ctx.route(/\/onboarding\/(src\/logo-(light|dark)\.png|assets\/fonts\/[a-z0-9-]+\.woff2)$/, r => { const f = new URL(r.request().url()).pathname; return r.fulfill({ contentType: f.endsWith('.png') ? 'image/png' : 'font/woff2', headers: { 'access-control-allow-origin': '*' }, body: fs.readFileSync(path.join(ROOT, f)) }); });
    await ctx.route(PK + '/front/weather.js', r => r.fulfill({ contentType: 'text/javascript', body: WXJS }));
    await ctx.route(SB + '/storage/**', r => r.fulfill({ contentType: 'image/png', body: PNG }));
    await ctx.route(SB + '/functions/v1/sales-report', async r => {
      const h = { 'Access-Control-Allow-Origin': PK, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: h, body: 'ok' });
      const body = JSON.parse(r.request().postData() || '{}'); if (o.slow) await new Promise(x => setTimeout(x, o.slow));
      return r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(fake(body)) });
    });
    const p = await ctx.newPage(); const perr = []; p.on('pageerror', e => perr.push(String(e))); p.on('console', m => { if (m.type() === 'error' && !/404|Failed to load resource/.test(m.text())) perr.push(m.text()); });
    if (o.token) await p.addInitScript(t => { try { localStorage.setItem('mreSalesReport', t); } catch (e) { } }, o.token);
    if (o.clock) await p.clock.install({ time: o.clock }); else if (o.at) await p.clock.setFixedTime(o.at);
    await p.goto(o.url || URL0);
    return { ctx, p, perr, reqs };
  }
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  // (second review) readable contrast: every visible piece of text under sel (words, a field's value, a button) against the colour it
  // sits on (the backgrounds behind it blended), at least 4.5 to 1 (3 to 1 for large text, WCAG AA). Answers the ones that fall short.
  const lowContrast = (p, sel) => p.evaluate(sel => {
    const parse = c => { const m = /rgba?\(([^)]+)\)/.exec(c || ''); if (!m) return null; const a = m[1].split(/[\s,\/]+/).filter(Boolean).map(Number); return { r: a[0], g: a[1], b: a[2], a: a.length > 3 ? a[3] : 1 }; };
    const lum = c => { const f = v => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }; return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); };
    const over = (top, under) => ({ r: top.r * top.a + under.r * (1 - top.a), g: top.g * top.a + under.g * (1 - top.a), b: top.b * top.a + under.b * (1 - top.a), a: 1 });
    const bgOf = el => {
      const layers = [];
      for (let e = el; e; e = e.parentElement) { const c = parse(getComputedStyle(e).backgroundColor); if (c && c.a > 0) { layers.push(c); if (c.a >= 1) break; } }
      let out = { r: 255, g: 255, b: 255, a: 1 };
      for (let i = layers.length - 1; i >= 0; i--) out = over(layers[i], out);
      return out;
    };
    const ratio = (x, y) => { const a = lum(x), b = lum(y); return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05); };
    const root = document.querySelector(sel), bad = [];
    if (!root) return ['nothing at ' + sel];
    for (const el of [root, ...root.querySelectorAll('*')]) {
      const cs = getComputedStyle(el);
      if (!el.getClientRects().length || cs.visibility === 'hidden' || cs.display === 'none') continue;
      const field = /^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test(el.tagName);
      const words = [...el.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
      if (!field && !words) continue;
      if (el.tagName === 'INPUT' && !el.value) continue;
      const bg = bgOf(el), fg = over(parse(cs.color) || { r: 0, g: 0, b: 0, a: 1 }, bg), r = ratio(fg, bg);
      const big = parseFloat(cs.fontSize) >= 24 || (parseFloat(cs.fontSize) >= 18.66 && +cs.fontWeight >= 700);
      if (r < (big ? 3 : 4.5)) bad.push((el.id || el.tagName.toLowerCase() + (el.className ? '.' + String(el.className).split(' ')[0] : '')) + ' ' + r.toFixed(2) + ': ' + (el.value || el.textContent).trim().slice(0, 40));
    }
    return bad;
  }, sel);
  try {
    // ── the teaser and the wall ──
    calls = [];
    let { ctx, p, perr, reqs } = await open({ url: URL0 + '?from=print#saint-rbclair' });
    await p.waitForSelector('#wallForm');
    const t = await p.evaluate(() => document.body.innerText);
    expect(/44 home|44/.test(t) && t.includes('$600,000') && t.includes('21 days'), 'teaser: the city figures');
    expect(t.includes('Saint Rbclair') && t.includes('14 home sales') && t.includes('Rbhill suburbs') && t.includes('10 home sales'), 'teaser: suburbs with their sale counts, the area as one');
    expect(!/Rbvale Street|Rbclair Street|\$650,000|sales-library/.test(await p.content()), 'teaser: no address, price or photo of any sale');
    expect(/14 home sales in Saint Rbclair/.test(await p.textContent('#wall')), 'teaser: the suburb link (#saint-rbclair) names the suburb at the wall');
    expect(await p.isChecked('#ok') === false && /^I'd also like Rb's monthly Dunedin market update\. You can say yes to it on your report\.$/.test(await p.textContent('#okWords'))
      && /only sent if you say yes to it on your report/.test(await p.textContent('#wallForm')), 'wall: the tick starts empty, and says it is only a wish (the yes is on the report)');
    expect(await p.evaluate(() => { const r = document.querySelector('#website').getBoundingClientRect(); return r.right < 0 || r.width <= 1; }), 'wall: the hidden field is out of sight');
    expect(await p.evaluate(() => !!document.querySelector('#hero video') && document.querySelector('.credit').textContent === 'Video: DunedinNZ'), 'the header clip with its credit');
    expect(await p.evaluate(() => document.querySelector('#review').innerText.includes('Rb T.') && document.querySelector('#aboutMe').innerText.includes('About Rb')), 'the review and the about from the profile');
    expect(!(await side(p)), 'teaser: no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_teaser_390.png', fullPage: true });
    expect(!reqs.some(u => /portal\.js|sw\.js|fonts\.googleapis|supabase-js/.test(u)), 'teaser: nothing of the portal is loaded: ' + reqs.filter(u => /portal|sw\.js/.test(u)).join(' '));
    expect(await p.evaluate(async () => !navigator.serviceWorker || (await navigator.serviceWorker.getRegistrations()).length === 0), 'teaser: no offline helper registered');
    // #st-rbclair opens Saint Rbclair too; the picker and the list follow
    await p.evaluate(() => { location.hash = 'st-rbclair'; }); await p.waitForTimeout(100);
    expect(/in Saint Rbclair/.test(await p.textContent('#wall')), 'teaser: the old "st-" link opens the same suburb');
    await p.evaluate(() => { location.hash = 'rbdale'; }); await p.waitForTimeout(100);
    expect(/10 home sales in Rbhill suburbs/.test(await p.textContent('#wall')), 'teaser: a member suburb opens its area');
    // the sign-up: checked on the page first
    await p.click('#wallGo');
    expect(/first and last name/.test(await p.textContent('#wallErr')) && !calls.some(c => c.action === 'signup'), 'wall: an empty form is checked on the page, nothing sent');
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com');
    await p.click('.seg label:has(input[value="selling"])');
    await p.click('#wallGo'); await p.waitForSelector('#sentH');
    const su = calls.find(c => c.action === 'signup');
    expect(su && su.first_name === 'Robin' && su.email === 'rb-robin@example.com' && !('mobile' in su) && su.mainly === 'selling' && su.wants === false && !('consent' in su) && su.via === 'print' && su.tag === '' && su.website === '' && /^\d{13}\./.test(su.stamp), 'sign-up: the form\'s fields, the tick unticked, print from the tag, the stamp: ' + JSON.stringify(su));
    expect(/Check your email, Robin/.test(await p.textContent('#wall')) && /rb-robin@example\.com/.test(await p.textContent('#wall')), 'sign-up: check your email, with the address');
    calls = []; await p.click('#again'); await p.waitForTimeout(150);
    expect(calls.filter(c => c.action === 'signup').length === 1 && /Sent again/.test(await p.textContent('#againMsg')), 'sign-up: send it again');
    await p.screenshot({ path: 'sales_report_sent_390.png' });
    expect(!perr.length, 'teaser: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // another tag: online, with the tag kept
    calls = [];
    ({ ctx, p, perr } = await open({ url: URL0 + '?from=Newsletter' }));
    await p.waitForSelector('#wallForm');
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.check('#ok');
    await p.click('#wallGo'); await p.waitForSelector('#sentH');
    const su2 = calls.find(c => c.action === 'signup');
    expect(su2 && su2.via === 'online' && su2.tag === 'newsletter' && su2.wants === true && !('consent' in su2), 'sign-up: online with its tag, and the tick sent as "wants", never as consent');
    await ctx.close();

    // ── the emailed link: the report ──
    calls = [];
    ({ ctx, p, perr, reqs } = await open({ url: URL0 + '#r=' + TOK }));
    await p.waitForSelector('#subList');
    expect(await p.evaluate(() => location.hash === '' && localStorage.getItem('mreSalesReport')) === TOK, 'the link: kept on this device, taken out of the address bar');
    expect(calls[0] && calls[0].action === 'report' && calls[0].token === TOK && !calls.some(c => c.action === 'open'), 'the link: the report asked for with it');
    const lt = await p.evaluate(() => document.body.innerText);
    expect(/Hi Robin/.test(lt) && lt.includes('44') && /homes sold across Dunedin/.test(lt), 'report: hello, and the Dunedin figures');
    await p.click('a[href="#saint-rbclair"]'); await p.waitForSelector('#tiles .tile');
    expect(await p.evaluate(() => document.querySelectorAll('#chart svg.mk-v').length === 2 && document.querySelectorAll('#chart svg.mk-v.n .mk-sale').length === 14), 'report: a year of sales on the shared chart (14 sales)');
    await p.waitForFunction(() => document.querySelector('#tiles .ph img'));
    const ph = calls.filter(c => c.action === 'photos');
    expect(ph.length >= 1 && ph.every(c => c.token === TOK && c.ids.length <= 24) && ph.some(c => c.suburb === 'saint-rbclair'), 'report: photos asked for the shown tiles only, with the suburb noted');
    expect(await p.evaluate(() => document.querySelectorAll('#tiles .tile').length) <= 12, 'report: at most 12 tiles at first');
    await p.click('#tiles .ph'); await p.waitForSelector('.lbx:not([hidden])');
    expect(/1 of 2/.test(await p.textContent('.lbx-at')), 'report: a photo opens the shared photo viewer');
    await p.keyboard.press('Escape'); await p.waitForSelector('.lbx', { state: 'hidden' });
    await p.click('#chart svg.mk-v.n .mk-sale.on');
    expect(/Rbclair Street.*\$[0-9,]+, sold/.test(await p.textContent('#saleAt')), 'report: a tap on a dot names the sale');
    const chips = await p.$$eval('#chips button', bs => bs.map(x => x.textContent));
    await p.click('#chips button[data-k="0"]');
    expect(chips.length >= 2 && await p.getAttribute('#chips button[data-k="0"]', 'aria-pressed') === 'true' && /^Sales /.test(await p.textContent('#tilesH')), 'report: a price band chip: ' + chips.join(', '));
    const tr = await p.evaluate(() => document.body.innerText);
    expect(/By bedrooms/.test(tr) && /All homes/.test(tr) && /Every home sold in the past year/.test(tr) && (await p.$$('#tAll tbody tr')).length === 14, 'report: by bedrooms and every sale');
    expect(!(await side(p)), 'report: no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_suburb_390.png', fullPage: true });
    // the area that opens as one
    await p.selectOption('#pick', 'rbhill-suburbs'); await p.waitForFunction(() => /Rbhill suburbs/.test(document.querySelector('#h1').textContent));
    expect(/Suburb by suburb/.test(await p.evaluate(() => document.body.innerText)) && (await p.$$('#tAll tbody tr')).length === 10, 'report: the area with its suburbs, counted together');
    // the optional steps
    // (seventh review) the first answer "busy": the page tries once more by itself, and it goes through
    calls = []; busyN = 1;
    await p.click('#callMe'); await p.waitForSelector('#callMo');
    expect(await p.textContent('label[for="callMo"]') === 'Your mobile, so Rb can call you' && !calls.length, '(071) optional: no checked mobile: the call button asks for one first');
    expect(!(await p.$('#callWords')), '(review) call: texts off: no "We\'ll text you" line (no text goes)');
    await p.fill('#callMo', '029 9999 9904'); await p.click('#callGo');
    await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#moreSteps').innerText));
    expect(calls.some(c => c.action === 'more' && c.call === true && c.token === TOK && c.mobile === '029 9999 9904'), 'optional: Ask Tim to call me, with the mobile');
    expect(calls.filter(c => c.action === 'more' && c.call === true).length === 2 && calls[1].__t - calls[0].__t >= 1200, 'optional: "busy" once: tried again by itself after a moment');
    // still "busy" on the second try: they are told plainly, their answers stay on the form, and their next tap saves them
    calls = []; busyN = 2;
    await p.fill('#ad', '12 Rbsample Street, Rbvale'); await p.selectOption('#wh', 'soon'); await p.click('#moreGo');
    await p.waitForFunction(() => !document.querySelector('#moreErr').hidden);
    expect(await p.textContent('#moreErr') === 'That didn\'t go through because it was busy for a moment. Please try again.' && await p.inputValue('#ad') === '12 Rbsample Street, Rbvale'
      && await p.inputValue('#wh') === 'soon' && calls.filter(c => c.action === 'more').length === 2 && !(await p.isDisabled('#moreGo')), 'optional: "busy" twice: told plainly, the answers still on the form');
    expect(!(await side(p)), 'optional: the busy line, no sideways scroll at 390');
    await p.click('#moreGo');
    await p.waitForFunction(() => /has your address/.test(document.querySelector('#moreSteps').innerText));
    expect(calls.some(c => c.action === 'more' && c.address === '12 Rbsample Street, Rbvale' && c.timing === 'soon'), 'optional: the address and timing');
    // the market update: asked on the report only, with the door's exact words; not ticked on the form, so after the other steps
    expect(await p.evaluate(() => { const k = [...document.querySelectorAll('#moreSteps > .card')]; return k.length === 3 && k[2].id === 'updCard'; })
      && (await p.textContent('#updYes')) === ASK.button && (await p.textContent('#updNote')) === ASK.note, 'market update: on the report, after the other steps, the button in the door\'s exact words');
    calls = []; await p.click('#updYes'); await p.waitForFunction(() => /has your yes/.test(document.querySelector('#updCard').innerText));
    expect(calls.length === 1 && calls[0].action === 'more' && calls[0].consent === true && calls[0].token === TOK && !('call' in calls[0]) && !('address' in calls[0]), 'market update: the tap sends the yes with their token, nothing else');
    expect(!(await side(p)), 'market update: no sideways scroll at 390');
    expect(!reqs.some(u => /portal\.js|sw\.js|fonts\.googleapis/.test(u)), 'report: nothing of the portal is loaded');
    expect(!perr.length, 'report: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // dark, coming back with the kept link
    ({ ctx, p, perr } = await open({ token: TOK, scheme: 'dark', url: URL0 + '#saint-rbclair' }));
    await p.waitForSelector('#tiles .tile');
    expect(await p.evaluate(() => getComputedStyle(document.body).backgroundColor) === 'rgb(24, 23, 22)', 'dark: the portal\'s dark page colour');
    expect(!(await side(p)), 'dark: no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_suburb_390_dark.png', fullPage: true });
    expect(!perr.length, 'dark: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // ── (071) names in full, the initials question, no mobile on the form ──
    calls = [];
    ({ ctx, p, perr } = await open({}));
    await p.waitForSelector('#wallForm');
    expect(!(await p.$('#mo')) && !/Mobile/.test(await p.textContent('#wallForm')), '071 wall: no mobile on the form');
    await p.fill('#em', 'rb-robin@example.com');
    for (const [f, l] of [['J', 'Rbtest'], ['J.', 'Rbtest'], ['Robin', 'R']]) {
      await p.fill('#fn', f); await p.fill('#ln', l); await p.click('#wallGo');
      expect(await p.textContent('#wallErr') === 'Please write your first and last name in full' && !calls.some(c => c.action === 'signup'), '071 wall: a name under 2 letters: ' + f + ' ' + l);
    }
    for (const [f, l] of [['TJ', 'Rbtest'], ['T.J.', 'Rbtest'], ['Robin', 'RBT'], ['A J B', 'Rbtest']]) {
      await p.fill('#fn', f); await p.fill('#ln', l); await p.click('#wallGo');
      expect(await p.isVisible('#nameAsk') && await p.isHidden('#wallErr') && (await p.innerHTML('#nameQ')) === '<b>Just checking: is "' + f + ' ' + l + '" your full name?</b>'
        && await p.textContent('#nameFix') === 'Fix my name' && await p.textContent('#nameYes') === "Yes, that's my name" && !calls.some(c => c.action === 'signup'), '071 wall: looks like initials, asked in bold only: ' + f + ' ' + l);
    }
    expect(await p.evaluate(() => { const a = document.querySelector('#nameAsk'), b = document.querySelector('#wallGo'); return (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING) && a.children.length === 2 && a.querySelectorAll('p').length === 1 && a.querySelectorAll('button').length === 2; }),
      '071 wall: the question sits above the button, with no explanation sentence');
    expect(!(await side(p)), '071 wall: the name question, no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_name_check_390.png' });
    await p.click('#nameFix');
    expect(await p.isHidden('#nameAsk') && await p.evaluate(() => document.activeElement.id) === 'fn' && !calls.some(c => c.action === 'signup'), '071 wall: "Fix my name": the question goes, the first name has the focus');
    // (review) iOS Safari before 16 has no requestSubmit(): "Yes, that's my name" still sends
    await p.evaluate(() => { delete HTMLFormElement.prototype.requestSubmit; });
    await p.fill('#fn', 'TJ'); await p.fill('#ln', 'Rbtest'); await p.click('#wallGo'); await p.waitForSelector('#nameAsk:not([hidden])');
    await p.click('#nameYes'); await p.waitForSelector('#sentH', { timeout: 15000 });
    { const su6 = calls.filter(c => c.action === 'signup');
      expect(su6.length === 1 && su6[0].first_name === 'TJ' && su6[0].last_name === 'Rbtest' && !('mobile' in su6[0]), '071 wall: "Yes, that\'s my name": sent as typed, once'); }
    for (const [f, l] of [['Jo', 'Ng'], ['Ōma', 'Rbtest'], ['Robin', "O'Neill"]]) {
      await p.click('#other'); await p.waitForSelector('#wallForm'); calls = [];
      await p.fill('#fn', f); await p.fill('#ln', l); await p.fill('#em', 'rb-robin@example.com'); await p.click('#wallGo'); await p.waitForSelector('#sentH', { timeout: 15000 });
      expect(calls.some(c => c.action === 'signup' && c.first_name === f && c.last_name === l), '071 wall: an ordinary short name goes without a question: ' + f + ' ' + l);
    }
    expect(!perr.length, '071 wall: no page errors: ' + perr.join(' | '));
    await ctx.close();

    // ── (071) "Know what's sold near you" ──
    tx = { on: true, state: 'none', unchecked: false, suburb: null, mobile: null, checked: false }; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK, url: URL0 + '#saint-rbclair' }));
    await p.waitForSelector('#txBox');
    expect(await p.evaluate(() => { const f = document.querySelector('main .figs'), c = document.querySelector('#txCard'); return f.nextElementSibling === c && c.compareDocumentPosition(document.querySelector('#chart')) & Node.DOCUMENT_POSITION_FOLLOWING; }),
      '071 card: straight under the headline figures (his details are in the bar along the foot, never here), above the chart');
    expect(await p.textContent('#txBox h3') === ASK_T.heading && (await p.textContent('#txBox')).includes(ASK_T.line + ASK_T.note) && await p.textContent('#txGo') === ASK_T.button && await p.textContent('#txBox .fine') === ASK_T.words,
      '071 card: the heading, the line, the small line, the button and the consent words, exactly as the door gives them');
    expect(JSON.stringify(await picked(p)) === '["Saint Rbclair"]' && !(await p.$('#txList')) && /1 chosen/.test(await p.textContent('#txN')), '077 card: the suburb looked at chosen, the list folded away');
    await p.click('#txAdd'); await p.waitForSelector('#txList');
    expect(JSON.stringify(await p.$$eval('#txList input', o => o.map(x => [x.value, x.checked]))) === JSON.stringify([['Rbhill suburbs', false], ['Rbvale', false], ['Saint Rbclair', true]]) && !(await p.$('#txFind')),
      '077 card: the report\'s own suburb entries (an area as one) to tick; no find box for a short list');
    // tick another, take the first off; nothing left: said plainly, nothing sent
    await p.fill('#txMo', '029 9999 9901');
    await p.check('#txList input[value="Rbvale"]');
    expect(JSON.stringify(await picked(p)) === '["Saint Rbclair","Rbvale"]' && /2 chosen/.test(await p.textContent('#txN')) && await p.inputValue('#txMo') === '029 9999 9901'
      && await p.evaluate(() => document.activeElement.value) === 'Rbvale', '077 card: a second suburb ticked: both shown, counted, the mobile typed so far kept, the focus where it was');
    expect(!(await side(p)), '077 card: choosing, no sideways scroll at 390');
    await p.locator('#txCard').screenshot({ path: 'sales_report_texts_choosing_390.png' });
    await p.click('#txGot button[data-off="Saint Rbclair"]');
    expect(JSON.stringify(await picked(p)) === '["Rbvale"]' && !(await p.isChecked('#txList input[value="Saint Rbclair"]')), '077 card: a chosen suburb tapped comes off, its tick too');
    await p.check('#txList input[value="Rbhill suburbs"]'); await p.click('#txClear');
    expect(JSON.stringify(await picked(p)) === '[]' && /0 chosen/.test(await p.textContent('#txN')), '077 card: Clear takes them all off');
    await p.click('#txGo');
    expect(await p.textContent('#txErr') === 'Please choose at least one suburb.' && !calls.some(c => c.action === 'texts'), '077 card: none chosen: said, nothing sent');
    await p.check('#txList input[value="Saint Rbclair"]'); await p.fill('#txMo', '');
    expect(await p.getAttribute('#txMo', 'type') === 'tel' && await p.inputValue('#txMo') === '', '071 card: a mobile field, empty');
    expect(!(await side(p)), '071 card: not asked, no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_texts_ask_390.png', fullPage: true });
    for (const bad of ['', '09 999 9999', '+44 7700 900123', '029 99']) {
      await p.fill('#txMo', bad); await p.click('#txGo');
      expect(/^Please check your mobile number/.test(await p.textContent('#txErr')) && !calls.some(c => c.action === 'texts'), '071 card: not a NZ mobile, checked on the page: ' + JSON.stringify(bad));
    }
    await only(p, 'Rbvale'); await p.check('#txList input[value="Rbhill suburbs"]'); await p.fill('#txMo', '029 9999 9901'); await p.click('#txGo');
    await p.waitForFunction(() => /We've texted you/.test(document.querySelector('#txBox').innerText));
    { const c = calls.filter(x => x.action === 'texts');
      expect(c.length === 1 && c[0].token === TOK && c[0].suburb === 'Rbvale' && JSON.stringify(c[0].suburbs) === '["Rbvale","Rbhill suburbs"]' && c[0].mobile === '029 9999 9901' && !('stop' in c[0]), '077 card: the tap sends every suburb chosen (and the first, for an older door) and mobile with their token: ' + JSON.stringify(c)); }
    expect((await p.textContent('#txBox [role="status"]')) === "We've texted you. Tap the link in the text to turn it on." && !(await p.$('#txGo')), '071 card: waiting');
    expect(!(await side(p)), '071 card: waiting, no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_texts_waiting_390.png' });
    await p.click('#txAgain'); await p.waitForSelector('#txGo');
    expect(await p.inputValue('#txMo') === '029 9999 9901', '071 card: waiting, "Use a different number" shows the form with the number they gave');
    txReply = { ok: false, reason: 'texted_today' }; await p.click('#txGo');
    await p.waitForFunction(() => document.querySelector('#txErr') && !document.querySelector('#txErr').hidden);
    // (third review) only the limit, nothing about a link or another sign-up having texted it
    expect(await p.textContent('#txErr') === 'We can only text a number once a day. Please try again tomorrow.' && !(await p.isDisabled('#txGo')), '071 card: a limit said plainly, the button again: ' + await p.textContent('#txErr'));
    txReply = { ok: false, reason: 'number_stopped' }; await p.click('#txGo');
    await p.waitForFunction(() => /asked us to stop/.test(document.querySelector('#txErr').textContent));
    expect(await p.textContent('#txErr') === 'That number has asked us to stop texting it.', '(review) card: a number that asked to stop, said simply');
    expect(!perr.length, '071 card: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // (077) a long list: a find box; a typed word keeps the ticks made before it, and "st" finds Saint
    rowsNow = Array.from({ length: 20 }, (_, i) => [`00000000-0000-4000-9000-${String(i).padStart(12, '0')}`, (i + 1) + ' Rb Street', i === 19 ? 'Saint Rbclair' : 'Rbtown ' + String.fromCharCode(65 + i), day(3 + i), 500000 + i, 3, 90, 400, 10, 0]);
    tx = { on: true, state: 'none', unchecked: false, suburb: null, mobile: null, checked: false }; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#txList');
    expect(JSON.stringify(await picked(p)) === '[]' && /0 chosen/.test(await p.textContent('#txN')) && !!(await p.$('#txFind')), '077 card: no suburb looked at: none chosen, the list open with a find box');
    await p.check('#txList input[value="Rbtown C"]'); await p.fill('#txFind', 'st rb');
    expect(JSON.stringify(await p.$$eval('#txList li:not([hidden]) input', o => o.map(x => x.value))) === '["Saint Rbclair"]', '077 card: "st" finds Saint');
    await p.check('#txList input[value="Saint Rbclair"]');
    expect(JSON.stringify(await picked(p)) === '["Rbtown C","Saint Rbclair"]' && await p.inputValue('#txFind') === 'st rb' && await p.$$eval('#txList li:not([hidden])', l => l.length) === 1, '077 card: ticked while finding: both chosen, the find kept');
    // (review) the list stays where it is while the chosen ones above it take more lines; many chosen keep to a few lines
    await p.fill('#txFind', ''); await p.locator('#txList').scrollIntoViewIfNeeded();
    { const tops = []; const at = () => p.evaluate(() => Math.round(document.querySelector('#txList').getBoundingClientRect().top)); const t0 = await at();
      for (const v of ['Rbtown A', 'Rbtown B', 'Rbtown D', 'Rbtown E', 'Rbtown F']) { await p.evaluate(v => document.querySelector(`#txList input[value="${v}"]`).click(), v); tops.push(await at() - t0); }
      expect(tops.every(t => Math.abs(t) <= 1), '077 (review) card: the list does not move under the thumb: ' + tops);
      expect(await p.evaluate(() => document.querySelector('#txGot').getBoundingClientRect().height) <= 160, '077 (review) card: many chosen keep to a few lines'); }
    // (second review) many chosen: the newest in view; one taken off from the end leaves the rest where they were, the next one along focused
    { const all = await p.$$eval('#txList input', o => o.map(x => x.value)), was = await picked(p);
      for (const v of all) if (!was.includes(v)) await p.evaluate(v => document.querySelector(`#txList input[value="${v}"]`).click(), v);
      const inView = v => p.evaluate(v => { const g = document.querySelector('#txGot').getBoundingClientRect(), b = document.querySelector(`#txGot button[data-off="${v}"]`).getBoundingClientRect(); return b.top >= g.top - 1 && b.bottom <= g.bottom + 1; }, v);
      const full = await picked(p); expect(full.length === 20 && await inView(full[19]), '077 (second review) card: the newest chosen is in view');
      await p.evaluate(() => { document.querySelector('#txGot').scrollTop -= 60; });
      const y0 = await p.evaluate(() => document.querySelector('#txGot').scrollTop);
      await p.evaluate(v => document.querySelector(`#txGot button[data-off="${v}"]`).click(), full[14]);
      const y1 = await p.evaluate(() => document.querySelector('#txGot').scrollTop);
      expect(y0 > 0 && Math.abs(y1 - y0) <= 47 && await p.evaluate(() => document.activeElement.dataset.off) === full[15], '077 (second review) card: one taken off, the rest stay, the next one focused: ' + [y0, y1]);
      await p.click('#txClear'); for (const v of was) await p.check(`#txList input[value="${v}"]`); }
    await p.fill('#txMo', '029 9999 9907'); await p.evaluate(() => { location.hash = 'rbtown-c'; }); await p.waitForFunction(() => /Rbtown C/.test(document.querySelector('#h1').textContent));
    expect(await p.inputValue('#txMo') === '029 9999 9907' && (await picked(p)).length === 7, '077 (review) card: another suburb opened: the mobile typed and the suburbs chosen are still there');
    await p.fill('#txFind', 'zzz'); expect(await p.isVisible('#txNone') && !(await side(p)), '077 card: nothing found is said');
    await p.fill('#txFind', ''); await p.locator('#txCard').screenshot({ path: 'sales_report_texts_find_390.png' });
    expect(!perr.length, '077 card: no page errors: ' + perr.join(' | '));
    await ctx.close(); rowsNow = null;
    // (review) the first text didn't go: only the failure, with the form to try again (never "We've texted you" above it)
    tx = { on: true, state: 'none', unchecked: false, suburb: null, mobile: null, checked: false }; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#txGo');
    txReply = { ok: false, error: "We couldn't send the text just now. Please try again in a few minutes.", texts: Object.assign({ ask: ASK_T }, tx, { state: 'waiting', suburb: 'Rbvale', mobile: '029 9999 9901' }) };
    await only(p, 'Rbvale'); await p.fill('#txMo', '029 9999 9901'); await p.click('#txGo');
    await p.waitForFunction(() => /couldn't send/.test(document.querySelector('#txBox').innerText));
    expect(!/We've texted you/.test(await p.textContent('#txBox')) && await p.textContent('#txErr') === "We couldn't send the text just now. Please try again in a few minutes."
      && !(await p.isDisabled('#txGo')) && await p.inputValue('#txMo') === '029 9999 9901', '(review) card: a failed first text shows only the failure, the form again with their number: ' + await p.textContent('#txBox'));
    await p.click('#txGo'); await p.waitForFunction(() => /We've texted you/.test(document.querySelector('#txBox').innerText));
    expect(calls.filter(c => c.action === 'texts').length === 2, '(review) card: they can try again at once');
    expect(!perr.length, '071 card: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // on: "Change suburb" and "Stop texts"; stopped: the button again
    tx = { on: true, state: 'on', unchecked: false, suburb: 'Rbvale', mobile: '029 9999 9901', checked: true, call_mobile: '029 9999 9901', call_checked: true }; calls = [];
    const keepOn = more; more = { address: false, timing: null, call: false };
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#txBox');
    expect(await p.textContent('#txBox [role="status"]') === 'Texts on for Rbvale.' && await p.textContent('#txChange') === 'Change suburbs' && await p.textContent('#txStop') === 'Stop texts', '071 card: on, with "Change suburbs" and "Stop texts"');
    expect(!(await side(p)), '071 card: on, no sideways scroll at 390');
    // 131: the times, only when the door gives them; one tap keeps one
    expect(!(await p.$('#txTimes')), '131 card: an older door, no times'); await ctx.close();
    Object.assign(tx, { hours: [9, 11, 13, 15, 17], hour: 11 }); calls = []; ({ ctx, p, perr } = await open({ token: TOK })); await p.waitForSelector('#txTimes');
    expect(await p.$$eval('#txTimes button', x => x.map(e => e.textContent + (e.getAttribute('aria-pressed') === 'true' ? '*' : '')).join()) === '9am,11am*,1pm,3pm,5pm' && !(await side(p)), '131 card: five times, 11am chosen');
    await p.click('#txTimes [data-hour="9"]'); await p.waitForFunction(() => /Saved\./.test(document.querySelector('#txBox').innerText));
    { const c = calls.filter(x => x.action === 'texts'); expect(c.length === 1 && c[0].hour === '9' && !('suburbs' in c[0]) && await p.textContent('#txTimes [aria-pressed="true"]') === '9am' && /Texts on for Rbvale\./.test(await p.textContent('#txBox')) && !perr.length, '131 card: 9am kept: ' + JSON.stringify(c)); }
    delete tx.hours; delete tx.hour; calls = []; await ctx.close(); ({ ctx, p, perr } = await open({ token: TOK })); await p.waitForSelector('#txBox');
    await p.screenshot({ path: 'sales_report_texts_on_390.png' });
    // a checked mobile: "Ask Tim to call me" behaves as it always has
    { calls = []; await p.click('#callMe'); await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#moreSteps').innerText));
      expect(!(await p.$('#callMo')) && calls.some(c => c.action === 'more' && c.call === true && !('mobile' in c)), '071 call: a checked mobile, no field: the call goes as before'); }
    calls = [];
    await p.click('#txChange'); await p.waitForSelector('#txSave');
    expect(JSON.stringify(await picked(p)) === '["Rbvale"]' && !!(await p.$('#txList')) && !(await p.$('#txMo')) && await p.textContent('#txBox .fine') === ASK_T.words, '077 card: change suburbs: the suburbs only, their own chosen (kept as the one suburb before 077), the list open, the consent words under Save');
    await p.check('#txList input[value="Saint Rbclair"]'); await p.click('#txCancel');
    expect(await p.textContent('#txBox [role="status"]') === 'Texts on for Rbvale.' && !calls.some(c => c.action === 'texts'), '077 card: Cancel changes nothing');
    await p.click('#txChange'); await p.waitForSelector('#txSave');
    expect(JSON.stringify(await picked(p)) === '["Rbvale"]', '077 card: and nothing of it is remembered');
    await p.check('#txList input[value="Saint Rbclair"]'); await p.check('#txList input[value="Rbhill suburbs"]'); await p.click('#txSave');
    await p.waitForFunction(() => /Texts on for Rbvale, Saint Rbclair and Rbhill suburbs\./.test(document.querySelector('#txBox').innerText));
    expect(calls.some(c => c.action === 'texts' && JSON.stringify(c.suburbs) === '["Rbvale","Saint Rbclair","Rbhill suburbs"]' && c.suburb === 'Rbvale' && c.mobile === ''), '077 card: all three sent (the number kept)');
    await p.locator('#txCard').screenshot({ path: 'sales_report_texts_on_three_390.png' });
    await p.click('#txStop'); await p.waitForFunction(() => /Texts are off\./.test(document.querySelector('#txBox').innerText));
    expect(calls.some(c => c.action === 'texts' && c.stop === true && !('suburb' in c)) && await p.textContent('#txGo') === ASK_T.button && await p.inputValue('#txMo') === '029 9999 9901', '071 card: stop: "Texts are off." and the button again, their number kept');
    expect(!(await side(p)), '071 card: stopped, no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_texts_stopped_390.png' });
    expect(!perr.length, '071 card on: no page errors: ' + perr.join(' | '));
    await ctx.close(); more = keepOn;
    // a call with no checked mobile: a mobile that isn't one is checked on the page
    { const keepM = more; more = { address: false, timing: null, call: false };
      tx = { on: true, state: 'none', unchecked: false, suburb: null, mobile: '029 9999 9905', checked: false };
      ({ ctx, p, perr } = await open({ token: TOK }));
      await p.waitForSelector('#callMe'); calls = [];
      await p.click('#callMe'); await p.waitForSelector('#callMo');
      expect(await p.inputValue('#callMo') === '029 9999 9905', '071 call: the mobile they gave before is filled in (not checked yet)');
      expect(await p.textContent('#callWords') === "We'll text you to confirm. Reply STOP to end." && await p.evaluate(() => { const w = document.querySelector('#callWords'), b = document.querySelector('#callGo'), m = document.querySelector('#callMo');
        return !!(m.compareDocumentPosition(w) & Node.DOCUMENT_POSITION_FOLLOWING) && !!(w.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING); }), '(review) call: "We\'ll text you to confirm. Reply STOP to end." under the mobile field, as the database keeps it');
      await p.fill('#callMo', '12'); await p.click('#callGo');
      expect(/^Please check your mobile number/.test(await p.textContent('#callErr')) && !calls.length, '071 call: not a NZ mobile, checked on the page');
      expect(!(await side(p)), '071 call: the mobile field, no sideways scroll at 390');
      await p.screenshot({ path: 'sales_report_call_mobile_390.png' });
      expect(!perr.length, '071 call: no page errors: ' + perr.join(' | '));
      await ctx.close(); more = keepM; }
    // texts off: no card, except (second review) someone whose texts are on or waiting sees only "Stop texts", and it works
    for (const st of ['none', 'stopped']) {
      tx = { on: false, state: st, suburb: st === 'none' ? null : 'Rbvale', mobile: '029 9999 9901', checked: false };
      ({ ctx, p, perr } = await open({ token: TOK }));
      await p.waitForSelector('#subList');
      expect(!(await p.$('#txBox')), '071 card: texts off, ' + st + ': no card');
      await ctx.close();
    }
    for (const st of ['on', 'waiting']) {
      tx = { on: false, state: st, suburb: 'Rbvale', mobile: '029 9999 9901', checked: st === 'on' }; calls = [];
      ({ ctx, p, perr } = await open({ token: TOK }));
      await p.waitForSelector('#txBox');
      const bt = await p.$$eval('#txBox button', bs => bs.map(x => x.textContent));
      expect(JSON.stringify(bt) === '["Stop texts"]' && await p.textContent('#txBox h3') === ASK_T.heading && !(await p.$('#txBox p')) && !(await p.$('#txSubH')) && !(await p.$('#txMo')),
        '(second review) card: texts off, ' + st + ': only "Stop texts" (nothing else): ' + JSON.stringify(bt) + ' ' + await p.textContent('#txBox'));
      await p.click('#txStop'); await p.waitForFunction(() => /Texts are off\./.test(document.querySelector('#txBox').innerText));
      expect(calls.some(c => c.action === 'texts' && c.stop === true) && !(await p.$('#txStop')), '(second review) card: texts off, ' + st + ': the stop is sent, and said');
      expect(!(await side(p)) && !perr.length, '(second review) card: texts off, ' + st + ': no sideways scroll, no page errors: ' + perr.join(' | '));
      if (st === 'on') await p.locator('#txCard').screenshot({ path: 'sales_report_texts_off_stopped_390.png' });
      await ctx.close();
    }
    // (second review) a reload after a failed first text: the form again with "We couldn't send the text. Please try again.", their number in it
    tx = { on: true, state: 'waiting', unchecked: false, suburb: 'Rbvale', mobile: '029 9999 9901', checked: false, texted: false }; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#txBox');
    expect(!/We've texted you/.test(await p.textContent('#txBox')) && await p.textContent('#txErr') === "We couldn't send the text. Please try again." && !(await p.$eval('#txErr', e => e.hidden))
      && await p.inputValue('#txMo') === '029 9999 9901' && JSON.stringify(await picked(p)) === '["Rbvale"]' && !!(await p.$('#txGo')), '(second review) card: a reload after a failed text offers the form again: ' + await p.textContent('#txBox'));
    // a number this request texted before: no second text, "We've already texted that number. Tap the link in that text to turn it on."
    txReply = { ok: true, already_texted: true, texts: Object.assign({ ask: ASK_T }, tx, { state: 'waiting', texted: true, mobile: '029 9999 9901' }) };
    await p.click('#txGo'); await p.waitForFunction(() => /already texted/.test(document.querySelector('#txBox').innerText));
    expect(await p.textContent('#txBox [role="status"]') === "We've already texted that number. Tap the link in that text to turn it on." && !(await p.$('#txGo')) && !!(await p.$('#txAgain')),
      '(second review) card: a number already texted is said plainly, with "Use a different number"');
    expect(!(await side(p)), '(second review) card: already texted, no sideways scroll at 390');
    await p.locator('#txCard').screenshot({ path: 'sales_report_texts_already_390.png' });
    expect(!perr.length, '(second review) card: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // (second review) a chosen suburb that has left the report (no sale in a year) is not lost by a change
    tx = { on: true, state: 'on', unchecked: false, suburb: 'Rbgone', suburbs: ['Rbgone', 'Rbvale'], mobile: '029 9999 9901', checked: true }; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#txChange'); await p.click('#txChange'); await p.waitForSelector('#txSave'); await p.check('#txList input[value="Saint Rbclair"]'); await p.click('#txSave');
    await p.waitForFunction(() => /Texts on for Rbgone, Rbvale and Saint Rbclair\./.test(document.querySelector('#txBox').innerText));
    expect(!perr.length, '077 (second review) card: no page errors: ' + perr.join(' | ')); await ctx.close();
    // a number that asked us to stop: said on the card itself
    tx = { on: true, state: 'stopped', unchecked: false, suburb: 'Rbvale', mobile: '029 9999 9901', checked: false, number_stopped: true };
    { const keepM = more; more = { address: false, timing: null, call: false };
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#txBox');
    expect(await p.textContent('#txBox [role="status"]') === 'That number has asked us to stop texting it.' && !!(await p.$('#txGo')), '(second review) card: a number that asked us to stop says so on the card, with the form for another number');
    // (second review) a call with a new number never changes the card: still stopped, and the call's own number is the one kept for the call
      calls = [];
      await p.click('#callMe'); await p.waitForSelector('#callMo');
      await p.fill('#callMo', '029 9999 9952'); await p.click('#callGo'); await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#moreSteps').innerText));
      expect(await p.textContent('#txBox [role="status"]') === 'That number has asked us to stop texting it.' && !calls.some(c => c.action === 'texts')
        && await p.evaluate(() => document.querySelector('#txMo').value) === '029 9999 9901', '(second review) a call with a new number leaves the card as it was (no texts call, its number unchanged)');
      more = keepM; }
    await ctx.close();
    // a text's link (?s=<code>): their own link kept, the code out of the address bar, the report opened; an expired code: the teaser
    tx = { on: true, state: 'on', unchecked: false, suburb: 'Rbvale', mobile: '029 9999 9901', checked: true }; calls = [];
    ({ ctx, p, perr } = await open({ url: URL0 + '?s=Rb_code-0001&from=sms' }));
    await p.waitForSelector('#txBox');
    expect(calls[0].action === 'text_open' && calls[0].code === 'Rb_code-0001' && calls[1].action === 'report' && calls[1].token === TOK, '071 code link: swapped for their own link, then the report: ' + calls.map(c => c.action).join(','));
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === TOK && await p.evaluate(() => location.search) === '' && await p.evaluate(() => sessionStorage.getItem('mreSalesFrom')) === 'sms', '071 code link: the link kept on this device, ?s= taken out of the address bar (110: and the tag, kept by this tab)');
    expect(/Texts on for Rbvale\./.test(await p.textContent('#txBox')), '071 code link: the card says texts are on');
    expect(await p.evaluate(() => location.hash) === '#rbvale' && await p.textContent('#h1') !== 'A year of home sales, suburb by suburb', '077 code link: opens on the suburb the text was about: ' + await p.textContent('#h1'));
    await ctx.close();
    calls = [];
    ({ ctx, p, perr } = await open({ url: URL0 + '?s=Rb_code-0009' }));
    await p.waitForSelector('#wallForm');
    expect(/That text link has expired/.test(await p.evaluate(() => document.body.innerText)) && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null && await p.evaluate(() => location.search) === ''
      && calls.some(c => c.action === 'open'), '071 code link: expired: the teaser, with a plain note, nothing kept');
    await ctx.close();
    calls = [];
    ({ ctx, p, perr } = await open({ url: URL0 + '?s=not-a-code' }));
    await p.waitForSelector('#wallForm');
    expect(!calls.some(c => c.action === 'text_open') && await p.evaluate(() => location.search) === '', '071 code link: not a code: never sent, taken out of the address bar');
    await ctx.close();
    calls = [];
    ({ ctx, p, perr } = await open({ token: TOK, url: URL0 + '?s=Rb_code-0009' }));
    await p.waitForSelector('#subList');
    expect(calls.some(c => c.action === 'report' && c.token === TOK), '071 code link: expired, with a link already kept here: their report');
    await ctx.close();
    // both looks, light and dark, at 390: the card in each state, the name question and the call's mobile field: on screen, no sideways
    // scroll, (second review) readable contrast for every piece of text, and a picture of each
    const STATES = { none: {}, waiting: { suburb: 'Saint Rbclair', mobile: '029 9999 9901' }, on: { suburb: 'Saint Rbclair', mobile: '029 9999 9901', checked: true },
      stopped: { suburb: 'Saint Rbclair', mobile: '029 9999 9901' }, failed: { state: 'waiting', suburb: 'Saint Rbclair', mobile: '029 9999 9901', texted: false },
      number_stopped: { state: 'stopped', suburb: 'Saint Rbclair', mobile: '029 9999 9901', number_stopped: true }, off_stop_only: { on: false, state: 'on', suburb: 'Saint Rbclair', mobile: '029 9999 9901', checked: true } };
    const keepLoop = more;
    for (const lk of ['elegant', 'fun']) for (const scheme of ['light', 'dark']) {
      for (const st of Object.keys(STATES)) {
        more = { address: false, timing: null, call: false };
        tx = Object.assign({ on: true, state: st, unchecked: false, suburb: null, mobile: null, checked: false }, STATES[st]);
        const { ctx, p, perr } = await open({ at: nzAt(22), scheme, url: URL0 + '?look=' + lk + '#saint-rbclair', token: TOK });
        await p.waitForSelector('#txBox'); await p.evaluate(() => document.fonts.ready);
        if (st === 'waiting') { txReply = { ok: true, already_texted: true, texts: Object.assign({ ask: ASK_T }, tx) }; await p.click('#txAgain'); await p.click('#txGo'); await p.waitForFunction(() => /already texted/.test(document.querySelector('#txBox').innerText)); }
        const r = await p.evaluate(() => { const b = document.querySelector('#txBox').getBoundingClientRect(), cs = getComputedStyle(document.querySelector('#txBox')); return { in: b.left >= 0 && b.right <= innerWidth, bg: cs.backgroundColor, ink: cs.color }; });
        expect(!(await side(p)) && r.in && r.bg !== r.ink, `071 card ${st}, ${lk} ${scheme} 390: on screen, no sideways scroll`);
        const low = await lowContrast(p, '#txBox');
        expect(!low.length, `(second review) card ${st}, ${lk} ${scheme}: every piece of text readable (contrast): ` + low.join(' | '));
        await p.locator('#txCard').screenshot({ path: `sales_report_texts_${st}_${lk}_${scheme}_390.png` });
        if (st === 'none') {   // (077) choosing: the chips and the open list
          await p.click('#txAdd'); await p.check('#txList input[value="Rbvale"]');
          const lowL = await lowContrast(p, '#txBox');
          expect(!(await side(p)) && !lowL.length, `077 card choosing, ${lk} ${scheme} 390: no sideways scroll, readable: ` + lowL.join(' | '));
          await p.locator('#txCard').screenshot({ path: `sales_report_texts_choosing_${lk}_${scheme}_390.png` });
        }
        if (st === 'stopped') {
          // the call's mobile field (no checked mobile), under the card
          await p.click('#callMe'); await p.waitForSelector('#callMo'); await p.fill('#callMo', '12'); await p.click('#callGo');
          await p.locator('#callMo').scrollIntoViewIfNeeded();
          const card = '#moreSteps .card:has(#callMo)';
          const lowC = await lowContrast(p, card);
          expect(!(await side(p)) && !lowC.length && await p.evaluate(() => { const b = document.querySelector('#callMo').getBoundingClientRect(); return b.left >= 0 && b.right <= innerWidth; }),
            `(second review) call mobile field, ${lk} ${scheme} 390: on screen, no sideways scroll, readable: ` + lowC.join(' | '));
          await p.locator(card).screenshot({ path: `sales_report_call_mobile_${lk}_${scheme}_390.png` });
        }
        expect(!perr.length, `071 card ${st}, ${lk} ${scheme}: no page errors: ` + perr.join(' | '));
        await ctx.close();
      }
      const { ctx, p, perr } = await open({ scheme, url: URL0 + '?look=' + lk });
      await p.waitForSelector('#wallForm');
      await p.fill('#fn', 'TJ'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.click('#wallGo'); await p.waitForSelector('#nameAsk:not([hidden])');
      expect(!(await side(p)) && await p.evaluate(() => { const b = document.querySelector('#nameAsk').getBoundingClientRect(); return b.left >= 0 && b.right <= innerWidth; }), `071 name question, ${lk} ${scheme} 390: on screen, no sideways scroll`);
      const lowN = await lowContrast(p, '#nameAsk');
      expect(!lowN.length, `(second review) name question, ${lk} ${scheme}: every piece of text readable (contrast): ` + lowN.join(' | '));
      await p.locator('#nameAsk').screenshot({ path: `sales_report_name_check_${lk}_${scheme}_390.png` });
      expect(!perr.length, `071 name question, ${lk} ${scheme}: no page errors: ` + perr.join(' | '));
      await ctx.close();
    }
    tx = { on: false, state: 'none', unchecked: false, suburb: null, mobile: null, checked: false }; more = keepLoop;

    // a wide screen
    ({ ctx, p, perr } = await open({ token: TOK, w: 1280, url: URL0 + '#rbvale' }));
    await p.waitForSelector('#tiles .tile');
    expect(await p.evaluate(() => getComputedStyle(document.querySelector('#chart svg.mk-v.w')).display) === 'block', 'wide: the wide chart');
    await p.screenshot({ path: 'sales_report_suburb_1280.png' });
    await ctx.close();
    // the shell (404.html, and the portal's not-found page before the page is copied there) sends any address under sales-report/ to the page
    const shell = fs.readFileSync(path.join(ROOT, '404.html'), 'utf8');
    for (const [start, host] of [[PK + '/portal/sales-report/?from=print#r=' + TOK, PK], ['https://portal.dunnerstunner.co.nz/sales-report/?from=print#r=' + TOK, PK]]) {
      calls = [];
      ({ ctx, p, perr } = await open({ url: 'about:blank' }));
      await ctx.route(PK + '/portal/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
      await ctx.route('https://portal.dunnerstunner.co.nz/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
      await p.goto(start); await p.waitForSelector('#subList');
      expect(p.url() === host + '/sales-report/' && await p.evaluate(() => sessionStorage.getItem('mreSalesFrom')) === 'print' && calls.some(c => c.action === 'report' && c.token === TOK), 'the shell sends ' + start.split('#')[0] + ' to the page, with its tag and link: ' + p.url());
      await ctx.close();
    }
    // ── review fixes ──
    // a name typed on an iPhone: O’Neill (curly apostrophe) and a non-breaking hyphen are taken, sent plain; anything else checked on the page
    calls = [];
    ({ ctx, p, perr } = await open({}));
    await p.waitForSelector('#wallForm');
    await p.fill('#fn', 'Rb<b>'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com');
    await p.click('#wallGo');
    expect(/check your name/.test(await p.textContent('#wallErr')) && !calls.some(c => c.action === 'signup'), 'wall: a name that is not letters is checked on the page');
    // (third review) the email's one strict shape, checked on the page as the door and the database check it
    await p.fill('#fn', 'Robin');
    for (const bad of ['rb-robin@example.com,', 'rb-robin@example.com;rb-x.example', 'rb-robin@example.com, rb-x@example.com', 'Rb <rb-robin@example.com>', 'rb(robin)@example.com', 'rb-robin@example', 'rb-robin@example.c']) {
      await p.fill('#em', bad); await p.click('#wallGo');
      expect(/check your email address/.test(await p.textContent('#wallErr')) && !calls.some(c => c.action === 'signup'), 'wall: an email that is not one plain address is checked on the page: ' + bad);
    }
    await p.fill('#em', 'Rb-Robin@Mail.Example.com');
    await p.fill('#fn', 'Rbtest\u2011Ann'); await p.fill('#ln', 'O\u2019Neill');
    await p.click('#wallGo'); await p.waitForSelector('#sentH');
    const su3 = calls.find(c => c.action === 'signup');
    expect(su3 && su3.email === 'Rb-Robin@Mail.Example.com', 'wall: an ordinary email in capitals is taken (the door lower-cases it)');
    expect(su3 && su3.first_name === 'Rbtest-Ann' && su3.last_name === "O'Neill", 'wall: O\u2019Neill and a non-breaking hyphen, as a phone types them, are sent plain: ' + JSON.stringify(su3 && [su3.first_name, su3.last_name]));
    // a page left open over 12 hours asks for a fresh form stamp before "Send it again" (and waits a moment so the door takes it)
    calls = [];
    await p.evaluate(() => { const real = Date.now; Date.now = () => real() + 13 * 3600e3; });
    await p.click('#again'); await p.waitForFunction(() => /Sent again/.test(document.querySelector('#againMsg').textContent), null, { timeout: 15000 });
    const ai = calls.findIndex(c => c.action === 'open'), si = calls.findIndex(c => c.action === 'signup');
    expect(ai >= 0 && si > ai && calls[si].stamp !== su3.stamp && /^\d{13}\./.test(calls[si].stamp), 'sent again after 12 hours: a fresh stamp asked for first: ' + calls.map(c => c.action).join(','));
    expect(!perr.length, 'review fixes, wall: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // and so does the form itself
    calls = [];
    ({ ctx, p, perr } = await open({}));
    await p.waitForSelector('#wallForm');
    await p.evaluate(() => { const real = Date.now; Date.now = () => real() + 13 * 3600e3; });
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com');
    const first = calls.find(c => c.action === 'open');
    await p.click('#wallGo'); await p.waitForSelector('#sentH', { timeout: 15000 });
    const opens = calls.filter(c => c.action === 'open'), su4 = calls.find(c => c.action === 'signup');
    expect(opens.length === 2 && su4 && su4.stamp !== '' && calls.indexOf(su4) > calls.indexOf(opens[1]), 'the form after 12 hours: a fresh stamp first: ' + calls.map(c => c.action).join(','));
    await ctx.close();
    // autofill: a form filled and sent at once still waits until 3.5 seconds after its stamp, so the door's 3 second check never trips
    calls = [];
    ({ ctx, p, perr } = await open({}));
    await p.waitForSelector('#wallForm');
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com');
    await p.click('#wallGo'); await p.waitForSelector('#sentH', { timeout: 15000 });
    { const op = calls.find(c => c.action === 'open'), su5 = calls.find(c => c.action === 'signup');
      expect(op && su5 && su5.__t - op.__t >= 3500 && /^\d{13}\./.test(su5.stamp) && calls.filter(c => c.action === 'open').length === 1, 'autofill: the form waits 3.5 seconds after its stamp before it goes: ' + (su5 && op ? su5.__t - op.__t : 'none') + ' ms');
      expect(su5 && !('mobile' in su5) && !(await p.$('#mo')), '(071) the form asks no mobile and sends none'); }
    await ctx.close();
    // a database error while opening the report: said plainly, and the link is kept on this device
    reportErr = true; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('main .err');
    expect(/Something went wrong\. Please try again\./.test(await p.textContent('main .err')) && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === TOK
      && !!(await p.$('main button.btn')) && !calls.some(c => c.action === 'open'), 'report error: said plainly, the link kept, a Try again button');
    await ctx.close(); reportErr = false;
    // "Not you? Forget this link": the kept link goes and the open page comes back
    calls = [];
    ({ ctx, p, perr } = await open({ url: URL0 + '#r=' + TOK }));
    await p.waitForSelector('#forget');
    expect(/Not Robin\?/.test(await p.textContent('.forget')), 'report: "Not Robin? Forget this link on this device"');
    await p.click('#forget'); await p.waitForSelector('#wallForm');
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null && calls.some(c => c.action === 'open'), 'forget: the link gone from this device, back to the open page');
    expect(!perr.length, 'forget: no page errors: ' + perr.join(' | '));
    await ctx.close();
    // a lead Tim no longer has: the report still opens, the optional steps are off, forgetting still offered
    const keep = more; more = { address: false, timing: null, call: false, off: true, wants: true };
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#forget');
    expect(!(await p.$('#moreForm')) && !(await p.$('#callMe')) && !(await p.$('#updCard')) && !!(await p.$('#subList')), 'a lead that is gone: the report, no optional steps');
    await ctx.close();
    // ticked "I'd also like" on the form: the question comes first on the report (the form's tick never says yes for them)
    more = { address: false, timing: null, call: false, consent: false, wants: true };
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#updYes');
    expect(await p.evaluate(() => document.querySelector('#moreSteps').firstElementChild.id === 'updCard') && /Would you like Rb's monthly Dunedin market update\?/.test(await p.textContent('#updCard')),
      'ticked on the form: the market update question first on the report');
    expect(!(await side(p)), 'ticked on the form: no sideways scroll at 390');
    await p.screenshot({ path: 'sales_report_update_first_390.png', fullPage: true });
    await ctx.close(); more = keep;

    // (fourth review) a broken link after the # (#%, a cut-off character): read as no suburb, never a page error
    ({ ctx, p, perr } = await open({ url: URL0 + '#%' }));
    await p.waitForSelector('#wallForm');
    expect(!perr.length && !/home sales in /.test(await p.textContent('#wall')), 'a broken # on the open page: the wall as for no suburb, no page error: ' + perr.join(' | '));
    await ctx.close();
    ({ ctx, p, perr } = await open({ token: TOK, url: URL0 + '#%E0%A4%A' }));
    await p.waitForSelector('#subList');
    expect(!perr.length && !(await p.$('#tiles .tile')), 'a broken # on the report: the landing with the suburb list, no page error: ' + perr.join(' | '));
    await p.evaluate(() => { location.hash = 'saint-rbclair'; }); await p.waitForSelector('#tiles .tile');
    await p.evaluate(() => { location.hash = '%'; }); await p.waitForSelector('#subList');
    expect(!perr.length && !(await p.$('#tiles .tile')), 'a broken # after a suburb: back to the landing, no page error: ' + perr.join(' | '));
    await ctx.close();

    // (seventh review) the first open answered "busy" once: tried again by itself, and the report opens
    calls = []; busyN = 1;
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#subList');
    expect(calls.filter(c => c.action === 'report').length === 2 && !perr.length, 'report: "busy" once: tried again by itself, the report opens');
    await ctx.close();
    // "busy" twice: told plainly, with Try again, and the link kept
    calls = []; busyN = 2;
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForFunction(() => /busy for a moment/.test(document.body.innerText));
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === TOK && !!(await p.$('button.btn')) && !perr.length, 'report: "busy" twice: told plainly, Try again, the link kept');
    await ctx.close(); busyN = 0;


    // ===== the look switch =====
    const lookOf = p => p.evaluate(() => document.documentElement.getAttribute('data-look'));
    const btnT = p => p.$eval('.mood-btn', e => e.innerText.trim());
    const cstyle = (p, sel, pr) => p.$eval(sel, (e, x) => getComputedStyle(e)[x], pr);
    const hide = (p, sel) => p.$$eval(sel, es => es.length > 0 && es.every(e => getComputedStyle(e).display === 'none'));
    const vids = reqs => reqs.filter(u => /rb\.mp4|stills\/rb\.jpg/.test(u));
    // elegant by default: as it always was, with the button at the right of the top bar
    {
      calls = [];
      let { ctx, p, perr, reqs } = await open({ at: nzAt(7) });
      await p.waitForSelector('#subList'); await p.waitForSelector('#heroVid');
      expect(await lookOf(p) === 'elegant' && await btnT(p) === 'More fun please', 'look: elegant by default, the button says More fun please: ' + await lookOf(p) + ' / ' + await btnT(p));
      const bar = await p.evaluate(() => { const r = document.querySelector('.mood-btn').getBoundingClientRect(), c = getComputedStyle(document.querySelector('.mood-btn')), hd = document.querySelector('header.top .wrap').getBoundingClientRect(), lg = document.querySelector('.logo.lt').getBoundingClientRect();
        return { tag: document.querySelector('.mood-btn').tagName, right: r.right, hdRight: hd.right, mid: innerWidth / 2, top: r.top, hdBottom: hd.bottom, logoLeft: lg.left, bg: c.backgroundColor, bd: c.borderTopColor + ' ' + c.borderTopWidth, rad: c.borderTopLeftRadius, ff: c.fontFamily, h: r.height }; });
      expect(bar.tag === 'BUTTON' && bar.right > bar.mid && bar.right <= bar.hdRight && bar.top < bar.hdBottom && bar.h >= 40, 'look: the button is a real button on the right of the top bar: ' + JSON.stringify(bar));
      expect(bar.bg === 'rgb(255, 255, 255)' && bar.bd === 'rgb(43, 42, 40) 1px' && bar.rad === '6px' && /Barlow/.test(bar.ff), 'look: Barlow, white, 1px border, 6px corners: ' + JSON.stringify(bar));
      const el = await p.evaluate(() => ({ bg: getComputedStyle(document.body).backgroundColor, font: getComputedStyle(document.querySelector('h1')).fontFamily, logo: getComputedStyle(document.querySelector('.logo.lt')).display, wmk: getComputedStyle(document.querySelector('.wmk')).display,
        scene: getComputedStyle(document.getElementById('heroScene')).display + getComputedStyle(document.getElementById('poster')).visibility, vid: !!document.querySelector('video'), pw: getComputedStyle(document.querySelector('.pw')).display, sky: document.getElementById('hero').getAttribute('data-sky'), foot: getComputedStyle(document.querySelector('footer.band')).backgroundColor }));
      expect(el.bg === 'rgb(247, 245, 242)' && /Cormorant/.test(el.font) && el.logo !== 'none' && el.wmk === 'block' && el.scene === 'nonehidden' && el.vid && el.pw === 'none' && el.sky === null, 'look: elegant is the page as it was, with the name beside the logo (logo, Cormorant, the video, no scene, no Powered mark): ' + JSON.stringify(el));
      for (const wd of [320, 390]) { const v0 = p.viewportSize(); await p.setViewportSize({ width: wd, height: 844 }); await p.evaluate(() => document.fonts.ready);
      const elName = await p.evaluate(() => { const w = document.querySelector('header.top .wmk'), a = w.getBoundingClientRect(), l = document.querySelector('.logo.lt').getBoundingClientRect(); return { text: w.innerText, font: getComputedStyle(w).fontFamily, at: [innerWidth, l.right, a.left, a.right, a.height, w.scrollWidth, w.clientWidth, document.documentElement.scrollWidth].map(Math.round), ok: w.scrollWidth <= w.clientWidth + 1 && getComputedStyle(w).textDecorationLine === 'none' && l.right < a.left && a.right <= innerWidth - 16 && a.height < 40 && document.documentElement.scrollWidth <= innerWidth }; });
      expect(elName.text === 'dunnerstunner report' && /Cormorant/.test(elName.font) && elName.ok, 'elegant: "dunnerstunner report" beside the McGuire logo, on one line, nothing off the side: ' + JSON.stringify(elName)); await p.setViewportSize(v0); }
      const elb = await p.evaluate(() => ['.mg-a', 'a.wmk', '.pw-a'].map(q => { const a = document.querySelector(q); return [getComputedStyle(a).display, a.getAttribute('href'), a.target].join('|'); }));
      expect(elb[0] === 'block|https://mcguire.co.nz/|_blank' && elb[1] === 'block|https://dunnerstunner.co.nz/|_blank' && elb[2].startsWith('none|') && !(await p.$('header.top a[href="#"]')), 'badge links in elegant: the McGuire logo opens mcguire.co.nz and the name dunnerstunner.co.nz, each in a new tab; no Powered mark: ' + elb.join(' / '));
      await p.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight / 2)); await p.waitForFunction(() => !document.getElementById('pin').hidden);
      const pinE = await p.evaluate(() => { const pin = document.getElementById('pin'); return [getComputedStyle(pin.querySelector('a.wmk')).display, getComputedStyle(pin.querySelector('.pin-svg')).display, pin.querySelector('.pin-mg').getAttribute('href')].join('|'); });
      expect(pinE === 'block|block|https://mcguire.co.nz/', 'pinned bar in elegant: the name and the McGuire logo: ' + pinE);
      await p.evaluate(() => window.scrollTo(0, 0)); await p.waitForFunction(() => document.getElementById('pin').hidden);
      expect(vids(reqs).length >= 1 && reqs.every(u => !/front\/fonts\/(anybody|hanken)|front\/weather\.js/.test(u)), 'look: elegant fetches none of the fun fonts, nor the weather: ' + reqs.filter(u => /front\/fonts/.test(u)).join(' '));
      expect(await p.evaluate(() => localStorage.getItem('ds-look')) === null && !perr.length, 'look: nothing stored until they choose: ' + perr.join(' | '));
      // one tap: fun, at once, no reload, saved, focus kept; the video is taken out
      await p.evaluate(() => { window.__same = 1; }); let navs = 0; p.on('framenavigated', () => navs++);
      await p.click('.mood-btn'); await p.mouse.move(200, 600);
      expect(await lookOf(p) === 'fun' && await btnT(p) === 'Less fun please', 'look: one tap makes it fun, the button says Less fun please');
      expect(await p.evaluate(() => window.__same === 1) && navs === 0 && await p.evaluate(() => localStorage.getItem('ds-look')) === 'fun', 'look: no reload, and the choice is saved on the device');
      expect(await p.evaluate(() => document.activeElement === document.querySelector('.mood-btn')), 'look: focus stays on the button');
      expect(await p.evaluate(() => !document.querySelector('video') && !document.querySelector('.vbtn') && !document.querySelector('.credit') && !document.querySelector('.poster')), 'look: fun takes the header video out (nothing keeps playing hidden)');
      await p.evaluate(() => document.fonts.ready);
      const fun = await p.evaluate(() => { const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr], hero = document.getElementById('hero');
        return { bg: g('body', 'backgroundColor'), ink: g('body', 'color'), body: g('body', 'fontFamily'), h1: g('h1', 'fontFamily'), h1w: g('h1', 'fontWeight'), heroBg: g('#hero', 'backgroundColor'), heroInk: g('#hero h1', 'color'), sky: hero.dataset.sky,
          logos: [...document.querySelectorAll('.logo')].map(x => getComputedStyle(x).display).join(), wmk: g('.wmk', 'display'), wmkFont: g('.wmk', 'fontFamily'), wmkText: document.querySelector('.wmk').innerText,
          scene: document.querySelectorAll('#poster svg.scene.on').length, vb: document.querySelector('#poster svg.scene.on').getAttribute('viewBox'), hidden: document.querySelector('#poster svg.scene.on').getAttribute('aria-hidden'),
          sunUse: !!document.querySelector('#poster .scene.on use'), sunBox: (() => { const u = document.querySelector('#poster .scene.on use').getBoundingClientRect(); return u.width > 40 && u.height > 40; })(),
          foot: g('footer.band', 'backgroundColor'), footInk: g('footer.band', 'color'), pw: g('.pw', 'display'), pwLabel: document.querySelector('.pw').getAttribute('aria-label'), btn: [g('.mood-btn', 'backgroundColor'), g('.mood-btn', 'borderTopColor'), g('.mood-btn', 'borderTopWidth'), g('.mood-btn', 'borderRadius'), g('.mood-btn', 'fontFamily')],
          overflowOK: document.documentElement.scrollWidth <= innerWidth, heroH: hero.getBoundingClientRect().height };
      });
      expect(fun.bg === 'rgb(255, 246, 224)' && fun.ink === 'rgb(11, 42, 58)' && /Hanken/.test(fun.body) && /Anybody/.test(fun.h1) && fun.h1w === '900', 'fun: cream page, ink, Hanken body, Anybody 900 headings: ' + JSON.stringify([fun.bg, fun.ink, fun.body, fun.h1, fun.h1w]));
      expect(fun.logos === 'none,none' && fun.wmk === 'block' && /Anybody/.test(fun.wmkFont) && fun.wmkText.replace(/\s+/g, ' ') === 'dunnerstunner report', 'fun: the logo gives way to the name, "dunnerstunner report": ' + JSON.stringify([fun.logos, fun.wmkText]));
      expect(fun.heroBg === 'rgb(255, 181, 46)' && fun.heroInk === 'rgb(11, 42, 58)' && fun.sky === '0', 'fun: a flat morning band with ink text at 7am: ' + JSON.stringify([fun.heroBg, fun.heroInk, fun.sky]));
      expect(fun.scene === 1 && fun.vb === '0 0 1280 800' && fun.hidden === 'true' && fun.sunUse && fun.sunBox, 'fun: the scene of the hour at the foot, cropped to the whole sun and house: ' + JSON.stringify([fun.scene, fun.vb, fun.sunUse, fun.sunBox]));
      // the Riviera weather in the band (Tim, 20 Dec 2026): the whole drawing laid exactly over the crop, the weather running, behind the words
      await p.waitForFunction(() => !!window.WX); const wxs = await p.evaluate(() => { const s = document.querySelector('#poster .scene.on').getBoundingClientRect(), c = document.querySelector('#heroScene .hs').getBoundingClientRect(), k = c.width / 800, h = document.getElementById('hero').getBoundingClientRect();
        const b = [...document.querySelectorAll('#poster .wxpause')].map(x => { const r = x.getBoundingClientRect(); return { in: r.top >= h.top && r.bottom <= h.bottom && r.left >= 0 && r.right <= innerWidth, w: r.width, pe: getComputedStyle(x).pointerEvents, label: x.getAttribute('aria-label') }; });
        return { fit: [s.left - (c.left - 240 * k), s.top - (c.top - 190 * k), s.width - 1280 * k].map(v => Math.abs(v) < 1.5), state: window.WX && window.WX.state(), b, cv: !!document.querySelector('#poster canvas.wxc'), ov: !!document.querySelector('#poster svg.wxs'),
          z: [getComputedStyle(document.querySelector('#hero .in')).zIndex, getComputedStyle(document.getElementById('poster')).zIndex], hiddenCrop: getComputedStyle(document.querySelector('#heroScene .hs')).height }; });
      expect(wxs.fit.every(Boolean) && wxs.state && wxs.state.look === 'fun' && wxs.state.running && wxs.state.scene === 0 && wxs.cv && wxs.ov && wxs.z.join() === '2,1', 'weather: the morning drawing sits over the crop, the weather runs behind the words: ' + JSON.stringify(wxs));
      expect(wxs.b.length === 2 && wxs.b.every(x => x.in && x.w >= 44 && x.pe === 'auto') && wxs.b.some(x => /^Pause/.test(x.label || '')) && wxs.b.some(x => /Fast forward/.test(x.label || '')), 'weather: pause and fast forward buttons in the band, 44px, tappable: ' + JSON.stringify(wxs.b));
      expect(await p.evaluate(() => window.WX.weather('squall')), 'weather: a squall can blow through the report header');
      await p.waitForTimeout(2500);
      const sq = await p.evaluate(() => ({ st: window.WX.state(), dim: Number(getComputedStyle(document.getElementById('poster'), '::before').opacity), gap: parseFloat(getComputedStyle(document.getElementById('poster'), '::before').height) }));
      expect(sq.st.weather === 'squall' && sq.dim > 0 && sq.gap > 0, 'weather: the squall darkens the strip of band above the drawing too: ' + JSON.stringify(sq));
      await p.click('#poster .wxpause:not(.wxff)');
      expect(await p.evaluate(() => !window.WX.state().running), 'weather: the pause button stops it');
      await p.click('#poster .wxpause:not(.wxff)');
      expect(await p.evaluate(() => window.WX.state().running), 'weather: and plays it again');
      // (077) asked for, or already here: the visit's own chance may have sent the penguin first, and then asking again answers false
      expect(await p.evaluate(() => { window.WX.cameo('penguin'); return window.WX.state().cameos.includes('penguin'); }), 'weather: a cameo can visit the report header');
      expect(fun.foot === 'rgb(11, 42, 58)' && fun.footInk === 'rgb(255, 246, 224)' && fun.pw === 'block' && fun.pwLabel === 'Powered by McGuire Real Estate', 'fun: an ink footer with cream text and the Powered by McGuire mark: ' + JSON.stringify([fun.foot, fun.footInk, fun.pw]));
      // badge links (Tim, 20 Dec 2026): McGuire badges to mcguire.co.nz, the dunnerstunner name to dunnerstunner.co.nz carrying the look, all in a new tab
      const bl = await p.evaluate(() => ['.mg-a', 'a.wmk', '.pw-a'].map(q => { const a = document.querySelector(q), b = a.getBoundingClientRect(); return [getComputedStyle(a).display, a.getAttribute('href'), a.target, a.rel, a.getAttribute('aria-label'), b.width > 0].join('|'); }));
      expect(bl[0].split('|')[0] === 'none' && bl[1] === 'block|https://dunnerstunner.co.nz/?look=fun|_blank|noopener|dunnerstunner report (opens in a new tab)|true' && bl[2] === 'block|https://mcguire.co.nz/|_blank|noopener|Powered by McGuire Real Estate (opens in a new tab)|true' && !!(await p.$('.pw-a > svg.pw')), 'badge links in fun: the name opens dunnerstunner.co.nz, Powered by McGuire opens mcguire.co.nz: ' + bl.join(' / '));
      // the pinned bar (Tim, 20 Dec 2026, "Slim bar at the top"): hidden at the top, shown once the header has scrolled away
      expect(await p.evaluate(() => getComputedStyle(document.documentElement).colorScheme) === 'light only', 'fun: phones that darken pages are asked to leave the poster colours alone');
      const pin0 = await p.evaluate(() => document.getElementById('pin').hidden);
      await p.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight / 2)); await p.waitForFunction(() => !document.getElementById('pin').hidden);
      const pin1 = await p.evaluate(() => { const pin = document.getElementById('pin'), r = pin.getBoundingClientRect(), w = pin.querySelector('a.wmk'), m = pin.querySelector('.pin-mg'), lt = pin.querySelector('.pin-svg'), cur = pin.querySelector('.pin-svg path[fill="currentColor"]');
        return { pos: getComputedStyle(pin).position, top: r.top, h: r.height, w: [getComputedStyle(w).display, w.getAttribute('href'), w.target].join('|'), m: [m.getAttribute('href'), m.target, m.rel].join('|'), lt: getComputedStyle(lt).display, name: w.innerText.replace(/\s+/g, ' '), clear: w.getBoundingClientRect().right + 8 <= m.getBoundingClientRect().left && w.getBoundingClientRect().height <= 44, ink: !!cur && getComputedStyle(lt).color === getComputedStyle(document.body).color, wide: document.documentElement.scrollWidth <= innerWidth }; });
      expect(pin0 === true && pin1.pos === 'fixed' && pin1.top === 0 && pin1.h <= 52 && pin1.w === 'block|https://dunnerstunner.co.nz/?look=fun|_blank' && pin1.m === 'https://mcguire.co.nz/|_blank|noopener' && pin1.lt === 'block' && pin1.ink && pin1.wide && pin1.name === 'dunnerstunner report' && pin1.clear, 'pinned bar in fun: hidden at the top, then pinned with the name and the McGuire logo, both linking out: ' + JSON.stringify([pin0, pin1]));
      await p.evaluate(() => window.scrollTo(0, 0)); await p.waitForFunction(() => document.getElementById('pin').hidden);
      // "dunnerstunner report" (Tim, 31 Dec 2026): one line on a phone, above the suburb picker and the switch, and the sale texts' own page keeps the name alone
      const row = await p.evaluate(() => { const a = document.querySelector('header.top .wmk').getBoundingClientRect(), b = document.querySelector('.mood-btn').getBoundingClientRect(); return a.height < 24 && a.right <= innerWidth - 16 && b.top >= a.bottom; });
      const tx = require('fs').readFileSync(require('path').join(__dirname, '..', '..', 'sale-texts', 'index.html'), 'utf8');
      expect(row && /class="wmk"[^>]*aria-label="dunnerstunner \(opens in a new tab\)">dunnerstunner<\/a>/.test(tx) && !tx.includes('wmk-r'), 'fun: the name is on one line at 390, clear of the switch, and the sale texts page is unchanged');
      expect(fun.btn[0] === 'rgb(255, 246, 224)' && fun.btn[1] === 'rgb(11, 42, 58)' && fun.btn[2] === '2px' && fun.btn[3] === '0px' && /Hanken/.test(fun.btn[4]), 'fun: the button is cream with a 2px ink border, square, Hanken: ' + JSON.stringify(fun.btn));
      // the teaser's controls in fun: square, an accent button with white text, readable inputs
      const ctl = await p.evaluate(() => { const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr]; return { btn: [g('#wallGo', 'backgroundColor'), g('#wallGo', 'color'), g('#wallGo', 'borderRadius')], inp: [g('#wallForm input.t', 'backgroundColor'), g('#wallForm input.t', 'color'), g('#wallForm input.t', 'borderRadius')], wall: g('.wall', 'borderRadius'), sub: g('#subList a', 'borderRadius'), fig: g('.fg .v', 'fontFamily') }; });
      expect(ctl.btn[0] === 'rgb(235, 74, 51)' && ctl.btn[1] === 'rgb(255, 255, 255)' && ctl.btn[2] === '0px', 'fun: the accent button is #EB4A33 with white text, square: ' + ctl.btn);
      expect(ctl.inp[0] === 'rgb(255, 255, 255)' && ctl.inp[1] === 'rgb(11, 42, 58)' && ctl.inp[2] === '0px' && ctl.wall === '0px' && ctl.sub === '0px' && /Anybody/.test(ctl.fig), 'fun: inputs readable (ink on white), square cards: ' + JSON.stringify(ctl));
      expect(await side(p) === false, 'fun: no sideways scroll at 390');
      expect(reqs.some(u => /front\/fonts\/anybody/.test(u)) && reqs.some(u => /front\/fonts\/hanken/.test(u)), 'fun: Anybody and Hanken come from the front page\'s folder');
      await p.screenshot({ path: 'sales_report_look_fun_390.png', fullPage: true });
      expect(!perr.length, 'no page errors: ' + perr.join(' | '));
      // and back: the video returns, the scene goes
      await p.click('.mood-btn');
      expect(await lookOf(p) === 'elegant' && await btnT(p) === 'More fun please' && await p.evaluate(() => localStorage.getItem('ds-look')) === 'elegant', 'look: back to elegant, saved');
      await p.waitForSelector('#heroVid');
      expect(await p.evaluate(() => getComputedStyle(document.getElementById('poster')).visibility === 'hidden' && !document.getElementById('hero').dataset.sky && !!document.querySelector('.vbtn')), 'look: back in elegant the video and its button return, the scene goes');
      expect(await p.evaluate(() => { const s = window.WX.state(); return s.look === 'elegant' && !s.running && !s.weather && !s.cameos.length; }), 'weather: in elegant it stands still and clears');
      await p.mouse.move(200, 600); await p.screenshot({ path: 'sales_report_look_elegant_390.png', fullPage: true });
      expect(!perr.length, 'no page errors: ' + perr.join(' | '));
      await ctx.close();
    }
    // the saved choice is used on the next load; ?look= on arrival wins and is saved; fun never asks for the video
    {
      let { ctx, p, perr, reqs } = await open({ at: nzAt(7), url: URL0 + '?look=fun' });
      await p.waitForSelector('#subList');
      expect(await lookOf(p) === 'fun' && await p.evaluate(() => localStorage.getItem('ds-look')) === 'fun', 'look: ?look=fun on arrival wins and is saved');
      expect(vids(reqs).length === 0 && await p.evaluate(() => !document.querySelector('video')), 'look: arriving in fun, the video and its still are never asked for: ' + vids(reqs).join(' '));
      await p.reload(); await p.waitForSelector('#subList');
      expect(await lookOf(p) === 'fun' && await btnT(p) === 'Less fun please', 'look: the saved choice is used on the next load');
      await p.goto(URL0 + '?look=elegant'); await p.waitForSelector('#subList');
      expect(await lookOf(p) === 'elegant' && await p.evaluate(() => localStorage.getItem('ds-look')) === 'elegant', 'look: ?look=elegant beats a saved fun, and is saved');
      await p.goto(URL0 + '?look=wild'); await p.waitForSelector('#subList');
      expect(await lookOf(p) === 'elegant', 'look: an unknown ?look= is ignored');
      // the "from" tag still works beside it
      calls = []; await p.goto(URL0 + '?from=front&look=fun'); await p.waitForSelector('#subList'); await p.waitForSelector('#wallForm');
      expect(await lookOf(p) === 'fun', 'look: ?from=front&look=fun: the look is taken, beside the tag');
      expect(!perr.length, 'no page errors: ' + perr.join(' | '));
      await ctx.close();
      // storage blocked: the page and the switch still work
      ({ ctx, p, perr } = await open({ at: nzAt(7) }));
      await p.addInitScript(() => { Object.defineProperty(window, 'localStorage', { get() { throw new Error('blocked'); } }); });
      await p.reload(); await p.waitForSelector('#subList');
      await p.click('.mood-btn');
      expect(await lookOf(p) === 'fun' && await btnT(p) === 'Less fun please' && !perr.length, 'look: with storage blocked the switch still works: ' + perr.join(' | '));
      await ctx.close();
    }
    // the sky of the hour, by the New Zealand clock: 5am to noon, noon to 9pm, 9pm to 5am
    for (const [h, m, sky, bg, ink] of [[4, 59, '2', 'rgb(44, 42, 120)', 'rgb(255, 246, 224)'], [5, 0, '0', 'rgb(255, 181, 46)', 'rgb(11, 42, 58)'], [11, 59, '0', 'rgb(255, 181, 46)', 'rgb(11, 42, 58)'], [12, 0, '1', 'rgb(138, 219, 230)', 'rgb(11, 42, 58)'],
      [20, 59, '1', 'rgb(138, 219, 230)', 'rgb(11, 42, 58)'], [21, 0, '2', 'rgb(44, 42, 120)', 'rgb(255, 246, 224)']]) {
      const { ctx, p } = await open({ at: nzAt(h, m), url: URL0 + '?look=fun' });
      await p.waitForSelector('#subList');
      await p.waitForFunction(() => !!window.WX); 
      const r = await p.evaluate(() => ({ sky: document.getElementById('hero').dataset.sky, bg: getComputedStyle(document.getElementById('hero')).backgroundColor, ink: getComputedStyle(document.querySelector('#hero h1')).color, kick: getComputedStyle(document.querySelector('#hero .kick')).color,
        scene: document.querySelector('#poster .scene.on').dataset.n, on: document.querySelectorAll('#poster .scene.on').length, ds: document.getElementById('poster').dataset.scene, wx: window.WX.state().scene }));
      expect(r.sky === sky && r.scene === sky && r.on === 1 && r.ds === sky && String(r.wx) === sky && r.bg === bg && r.ink === ink && r.kick === ink, `fun at ${h}:${String(m).padStart(2, '0')} NZ: sky ${sky}, band ${bg}, text ${ink}: ${JSON.stringify(r)}`);
      await ctx.close();
    }
    // left open past noon, the band and its scene follow the clock (Tim, 20 Dec 2026: "changing scenes")
    {
      const { ctx, p, perr } = await open({ clock: nzAt(11, 59), url: URL0 + '?look=fun' });
      await p.waitForSelector('#subList');
      await p.waitForFunction(() => !!window.WX); const before = await p.evaluate(() => [document.getElementById('hero').dataset.sky, document.querySelector('#poster .scene.on').dataset.n, window.WX.state().scene].join());
      await p.clock.runFor(2 * 60000);
      const after = await p.evaluate(() => [document.getElementById('hero').dataset.sky, document.querySelector('#poster .scene.on').dataset.n, window.WX.state().scene, document.querySelectorAll('#poster .scene.on').length].join());
      expect(before === '0,0,0' && after === '1,1,1,1' && !perr.length, 'weather: left open past noon, morning turns to afternoon, band, scene and weather together: ' + before + ' -> ' + after + ' ' + perr.join(' | '));
      await ctx.close();
    }
    // asking for less motion: a still summer scene, no weather running
    {
      const { ctx, p, perr } = await open({ at: nzAt(15), url: URL0 + '?look=fun' });
      await p.emulateMedia({ reducedMotion: 'reduce' }); await p.reload(); await p.waitForSelector('#subList');
      await p.waitForFunction(() => !!window.WX); const s = await p.evaluate(() => window.WX.state());
      expect(s.lessMotion && !s.running && s.scene === 1 && !perr.length, 'weather: less motion gives a still scene: ' + JSON.stringify(s) + perr.join(' | '));
      await ctx.close();
    }
    // fun in the visitor's dark mode: the poster is the same
    {
      const { ctx, p, perr } = await open({ at: nzAt(15), scheme: 'dark', url: URL0 + '?look=fun' });
      await p.waitForSelector('#subList');
      const r = await p.evaluate(() => { const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr]; return { bg: g('body', 'backgroundColor'), ink: g('body', 'color'), hero: g('#hero', 'backgroundColor'), inp: [g('#wallForm input.t', 'backgroundColor'), g('#wallForm input.t', 'color')], sub: [g('#subList a', 'backgroundColor'), g('#subList a', 'color')], foot: g('footer.band', 'backgroundColor'), scheme: g('html', 'colorScheme'), muted: g('.fg .k', 'color') }; });
      expect(r.bg === 'rgb(255, 246, 224)' && r.ink === 'rgb(11, 42, 58)' && r.hero === 'rgb(138, 219, 230)' && r.inp.join() === 'rgb(255, 255, 255),rgb(11, 42, 58)' && r.sub.join() === 'rgb(255, 255, 255),rgb(11, 42, 58)' && r.foot === 'rgb(11, 42, 58)' && r.scheme === 'light only', 'fun in dark mode: the same poster, inputs and cards readable: ' + JSON.stringify(r));
      await ctx.close();
      const d = await open({ at: nzAt(15), scheme: 'dark', url: URL0 + '?look=elegant' });
      await d.p.waitForSelector('#subList');
      const e = await d.p.evaluate(() => { const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr]; return { bg: g('body', 'backgroundColor'), btn: [g('.mood-btn', 'backgroundColor'), g('.mood-btn', 'color'), g('.mood-btn', 'borderTopColor')] }; });
      expect(e.bg === 'rgb(24, 23, 22)' && e.btn.join() === 'rgb(34, 33, 32),rgb(242, 238, 233),rgb(242, 238, 233)', 'elegant in dark mode: the dark page, the button on the dark surface: ' + JSON.stringify(e));
      await d.ctx.close();
    }
    // the report in fun: figures, suburb link, chart, chips, tiles and the photo viewer all still work
    {
      calls = [];
      const { ctx, p, perr } = await open({ at: nzAt(15), token: TOK, url: URL0 + '?look=fun#saint-rbclair' });
      await p.waitForSelector('#tiles .tile'); await p.waitForFunction(() => document.querySelector('#tiles .ph img'));
      expect(await p.evaluate(() => document.querySelectorAll('#chart svg.mk-v.n .mk-sale').length === 14 && document.querySelectorAll('#chips button').length >= 2), 'fun report: the year of sales on the chart, the chips');
      const t = await p.evaluate(() => { const g = (sel, pr) => getComputedStyle(document.querySelector(sel))[pr]; return { tile: [g('#tiles .tile', 'borderRadius'), g('#tiles .tile', 'backgroundColor')], price: g('#tiles .tile .p', 'fontFamily'), chip: g('#chips button', 'borderRadius') }; });
      expect(t.tile[0] === '0px' && t.tile[1] === 'rgb(255, 255, 255)' && /Anybody/.test(t.price) && t.chip === '0px', 'fun report: square tiles and chips, Anybody prices: ' + JSON.stringify(t));
      await p.click('#tiles .ph'); await p.waitForSelector('.lbx:not([hidden])');
      expect(/1 of 2/.test(await p.textContent('.lbx-at')), 'fun report: a photo still opens the shared photo viewer');
      await p.keyboard.press('Escape'); await p.waitForSelector('.lbx', { state: 'hidden' });
      await p.click('#chart svg.mk-v.n .mk-sale.on');
      expect(/Rbclair Street.*\$[0-9,]+, sold/.test(await p.textContent('#saleAt')), 'fun report: a tap on a dot still names the sale');
      expect(!(await side(p)), 'fun report: no sideways scroll at 390');
      expect(await p.$eval('#hero h1', e => /Saint Rbclair/.test(e.textContent)) && await p.evaluate(() => document.querySelectorAll('#poster .scene.on').length === 1), 'fun report: the heading changes and the scene stays');
      expect(await p.evaluate(() => { const s = document.querySelector('#poster .scene.on').getBoundingClientRect(), c = document.querySelector('#heroScene .hs').getBoundingClientRect(), k = c.width / 800; return Math.abs(s.top - (c.top - 190 * k)) < 1.5 && Math.abs(s.left - (c.left - 240 * k)) < 1.5; }), 'weather: with the suburb\'s longer heading the drawing still sits over the crop');
      await p.screenshot({ path: 'sales_report_look_fun_report_390.png', fullPage: true });
      expect(!perr.length, 'no page errors: ' + perr.join(' | '));
      await ctx.close();
    }
    // layout: no sideways scroll at 360, 390 and 1440, both looks, light and dark, on the teaser and the report
    for (const look of ['elegant', 'fun']) for (const scheme of ['light', 'dark']) for (const w of [360, 390, 1440]) {
      for (const [what, opts] of [['teaser', {}], ['report', { token: TOK }]]) {
        const { ctx, p, perr } = await open({ at: nzAt(22), w, scheme, url: URL0 + '?look=' + look + (what === 'report' ? '#saint-rbclair' : ''), token: opts.token });
        await p.waitForSelector(what === 'report' ? '#tiles .tile' : '#subList'); await p.evaluate(() => document.fonts.ready);
        expect(!(await side(p)), `look ${look} ${scheme} ${w}, ${what}: no sideways scroll`);
        const r = await p.evaluate(() => { const b = document.querySelector('.mood-btn').getBoundingClientRect(); return { h: b.height, l: b.left, r: b.right, on: b.right <= innerWidth && b.left >= 0 }; });
        expect(r.on && r.h >= 40, `look ${look} ${w}, ${what}: the switch is on screen and 40px high`);
        expect(!perr.length, 'no page errors: ' + perr.join(' | '));
        await ctx.close();
      }
    }

    // a link that isn't live
    live = false; calls = [];
    ({ ctx, p, perr } = await open({ token: TOK }));
    await p.waitForSelector('#wallForm');
    expect(/isn't working any more/.test(await p.evaluate(() => document.body.innerText)) && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null && calls.some(c => c.action === 'open'), 'a link that isn\'t live: the teaser, the kept link forgotten');
    await ctx.close(); live = true;
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
