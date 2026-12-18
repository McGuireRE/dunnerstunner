// The Dunedin Sales Report's page (068): sales-report/index.html, built by build.py, against a fake sales-report edge function with
// invented sales only (every address Rb, suburbs Rbvale, St/Saint Rbclair, Rbhill and Rbdale). Checks: a page of its own (no portal
// script, no offline helper, no Google fonts, nothing from the portal shell); the teaser (city figures and suburb counts, never an
// address, price or photo; a link per suburb; the wall with the "I'd also like" tick empty (wanted only, never consent); the hidden field; the tag on
// the link: print or online); the sign-up (checked on the page, only the form's fields sent, check your email, send again); the
// emailed link (#r=: kept on this device, taken out of the address bar); the report (figures, a year of sales on the shared chart with a
// tap for the sale, chips, tiles with photos through the shared photo viewer, by bedrooms, the area that opens as one with its
// suburbs, every sale); the optional steps; the market update yes on the report (the door's exact words, first when they ticked the
// form); the form waits 3.5 seconds after its stamp; a broken link after the # (#%) read as no suburb; a link that isn't live; phone width 390 px with no sideways scroll, light and dark.
// Screenshots: tests/out/sales_report_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), vm = require('vm');
const ROOT = path.join(__dirname, '..', '..');
const page0 = fs.readFileSync(path.join(ROOT, 'sales-report', 'index.html'), 'utf8');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const SB = (/fn: '(https:\/\/[a-z0-9]+\.supabase\.co)\/functions\/v1\/sales-report'/.exec(page0) || [])[1];
const PK = 'https://packages.dunnerstunner.co.nz', URL0 = PK + '/sales-report/';
const TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX';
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
const ASK = { button: "Yes, send me Tim's monthly Dunedin market update", note: 'By email, once a month. Unsubscribe any time.' };
let calls = [], live = true, more = { address: false, timing: null, call: false }, stampN = 0, reportErr = false, busyN = 0;   // busyN: the next answers to report or more are "busy" (seventh review)
function fake(b) {
  b.__t = Date.now(); calls.push(b);
  if (b.action === 'open') return { ok: true, from: yearAgo, to: today, homes: rows.length, median: 600000, days: 21, latest: rows[0][3], suburbs: counts, groups, look, stamp: String(1797539305950 + stampN++) + '.e8baebe4a3031e63d863a6229527794b' };
  if (b.action === 'signup') return { ok: true };
  if ((b.action === 'report' || b.action === 'more') && busyN > 0) { busyN--; return { ok: false, reason: 'busy' }; }
  if (b.action === 'report' && reportErr) return { ok: false, reason: 'error' };
  if (b.action === 'report') return b.token === TOK && live ? { ok: true, first_name: 'Robin', from: yearAgo, to: today, rows, groups, look, more, consent_ask: ASK } : { ok: false, reason: 'closed' };
  if (b.action === 'photos') { const p = {}; (b.ids || []).forEach(id => { p[id] = [SB + '/storage/v1/object/sign/sales-library/sales/' + id + '/a.jpg?token=t', SB + '/storage/v1/object/sign/sales-library/sales/' + id + '/b.jpg?token=t']; }); return { ok: true, photos: p }; }
  if (b.action === 'more') { if (b.address) more.address = true; if (b.timing) more.timing = b.timing; if (b.call) more.call = true; if (b.consent === true) more.consent = true; return { ok: true, more }; }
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
// the built page on its own
expect(SB && /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(SB), 'the page knows the database address');
expect(!/portal\.js|sw\.js|serviceWorker|supabase-js|fonts\.googleapis/.test(page0), 'no portal script, offline helper, database library or Google fonts in the page');
expect(/<link rel="canonical" href="https:\/\/portal\.dunnerstunner\.co\.nz\/sales-report\/">/.test(page0) && /og:title/.test(page0), 'the permalink is the page\'s canonical address, with a link preview');
// the share preview (Tim, 18 Dec 2026, design C): one 1200 x 630 picture beside the page, named in the page by its full permalink address
{ const img = fs.readFileSync(path.join(ROOT, 'sales-report', 'share.jpg'));
  const sof = (() => { for (let i = 2; i < img.length - 9; i++) if (img[i] === 0xFF && (img[i + 1] === 0xC0 || img[i + 1] === 0xC2)) return { h: img.readUInt16BE(i + 5), w: img.readUInt16BE(i + 7) }; return {}; })();
  expect(img[0] === 0xFF && img[1] === 0xD8 && sof.w === 1200 && sof.h === 630 && img.length < 400000, 'the share picture is a 1200 x 630 JPEG under 400 KB: ' + JSON.stringify(sof) + ' ' + img.length);
  expect(/<meta property="og:image" content="https:\/\/portal\.dunnerstunner\.co\.nz\/sales-report\/share\.jpg">/.test(page0) && /og:image:width" content="1200"/.test(page0) && /og:image:height" content="630"/.test(page0) && /twitter:card" content="summary_large_image"/.test(page0), 'the link preview names the share picture by its full address, with its size'); }
expect(!/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(page0) && !/\u2014|\u2013/.test(page0), 'no email address written into the page, no dashes');
expect(page0.length < 140000, 'the page is light: ' + page0.length + ' bytes');
expect(/\.lbx-img/.test(page0) && /--accent-fill/.test(page0) && /barlow-latin-400-normal\.woff2/.test(page0), 'the portal\'s own photo viewer, colours and fonts');

(async () => {
  const b = await chromium.launch();
  async function open(o) {
    o = o || {};
    const ctx = await b.newContext({ viewport: { width: o.w || 390, height: 860 }, colorScheme: o.scheme || 'light', hasTouch: (o.w || 390) < 500, isMobile: (o.w || 390) < 500 }); ctx.setDefaultTimeout(10000);
    const reqs = [];
    ctx.on('request', r => reqs.push(r.url()));
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(URL0 + '**', r => r.fulfill({ contentType: 'text/html', body: page0 }));
    await ctx.route(PK + '/onboarding/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(SB + '/storage/**', r => r.fulfill({ contentType: 'image/png', body: PNG }));
    await ctx.route(SB + '/functions/v1/sales-report', async r => {
      const h = { 'Access-Control-Allow-Origin': PK, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: h, body: 'ok' });
      const body = JSON.parse(r.request().postData() || '{}'); if (o.slow) await new Promise(x => setTimeout(x, o.slow));
      return r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(fake(body)) });
    });
    const p = await ctx.newPage(); const perr = []; p.on('pageerror', e => perr.push(String(e))); p.on('console', m => { if (m.type() === 'error' && !/404|Failed to load resource/.test(m.text())) perr.push(m.text()); });
    if (o.token) await p.addInitScript(t => { try { localStorage.setItem('mreSalesReport', t); } catch (e) { } }, o.token);
    await p.goto(o.url || URL0);
    return { ctx, p, perr, reqs };
  }
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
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
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.fill('#mo', '029 9999 9901');
    await p.click('.seg label:has(input[value="selling"])');
    await p.click('#wallGo'); await p.waitForSelector('#sentH');
    const su = calls.find(c => c.action === 'signup');
    expect(su && su.first_name === 'Robin' && su.email === 'rb-robin@example.com' && su.mobile === '029 9999 9901' && su.mainly === 'selling' && su.wants === false && !('consent' in su) && su.via === 'print' && su.tag === '' && su.website === '' && /^\d{13}\./.test(su.stamp), 'sign-up: the form\'s fields, the tick unticked, print from the tag, the stamp: ' + JSON.stringify(su));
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
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.fill('#mo', '029 9999 9901'); await p.check('#ok');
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
    await p.click('#callMe'); await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#moreSteps').innerText));
    expect(calls.some(c => c.action === 'more' && c.call === true && c.token === TOK), 'optional: Ask Tim to call me');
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
      expect(p.url() === host + '/sales-report/?from=print' && calls.some(c => c.action === 'report' && c.token === TOK), 'the shell sends ' + start.split('#')[0] + ' to the page, with its tag and link: ' + p.url());
      await ctx.close();
    }
    // ── review fixes ──
    // a name typed on an iPhone: O’Neill (curly apostrophe) and a non-breaking hyphen are taken, sent plain; anything else checked on the page
    calls = [];
    ({ ctx, p, perr } = await open({}));
    await p.waitForSelector('#wallForm');
    await p.fill('#fn', 'Rb<b>'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.fill('#mo', '029 9999 9901');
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
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.fill('#mo', '029 9999 9901');
    const first = calls.find(c => c.action === 'open');
    await p.click('#wallGo'); await p.waitForSelector('#sentH', { timeout: 15000 });
    const opens = calls.filter(c => c.action === 'open'), su4 = calls.find(c => c.action === 'signup');
    expect(opens.length === 2 && su4 && su4.stamp !== '' && calls.indexOf(su4) > calls.indexOf(opens[1]), 'the form after 12 hours: a fresh stamp first: ' + calls.map(c => c.action).join(','));
    await ctx.close();
    // autofill: a form filled and sent at once still waits until 3.5 seconds after its stamp, so the door's 3 second check never trips
    calls = [];
    ({ ctx, p, perr } = await open({}));
    await p.waitForSelector('#wallForm');
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.fill('#mo', '+44 7700 900123');
    await p.click('#wallGo'); await p.waitForSelector('#sentH', { timeout: 15000 });
    { const op = calls.find(c => c.action === 'open'), su5 = calls.find(c => c.action === 'signup');
      expect(op && su5 && su5.__t - op.__t >= 3500 && /^\d{13}\./.test(su5.stamp) && calls.filter(c => c.action === 'open').length === 1, 'autofill: the form waits 3.5 seconds after its stamp before it goes: ' + (su5 && op ? su5.__t - op.__t : 'none') + ' ms');
      expect(su5 && su5.mobile === '+44 7700 900123', 'a mobile from overseas (+ and the country code) is taken on the page'); }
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
