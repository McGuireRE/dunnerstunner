// The sale texts' own sign-up in the browser (078, onboarding/TEXT-SIGNUP-PLAN.md): the page sale-texts/index.html, the panel on the public
// Dunedin Sales Report, the card at the top of a report just opened from a text, and dunnerstunner.co.nz/texts (front/texts/), all built
// files against a fake sales-report edge function with invented suburbs, names and mobiles. No text or email is ever sent.
// Checks: the page (the words the database keeps, the picker short until tapped, "Choose as many as you like", the example text, no price
// anywhere, the share tags and picture); what is checked before anything is sent (a suburb, both names in full, the initials question, a
// New Zealand mobile), with what was typed kept; what is sent (only the form's fields, the tag, never an email); "Check your phone", the
// same words whatever the number; "in the morning" when the day's texts are used up; Change my number; refusals; texts off before and at
// the tap, nothing kept, with the way to the emailed report; ?from= kept through a reload; a device that holds a report link is sent to
// its report and never signs up twice; the panel (the suburb looked at chosen to start with, gone once the emailed form is sent, absent
// while texts are off, on an older door, and on a device with a link); the report's market update hidden for someone with no email; the
// forwarding page. 390 px and 360 px with no sideways scroll, light, dark and fun, readable contrast. Pictures: tests/out/text_signup_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), read = f => fs.readFileSync(path.join(ROOT, f), 'utf8');
const pageT = read('sale-texts/index.html'), pageR = read('sales-report/index.html'), pageF = read('front/texts/index.html');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const SB = (/fn: '(https:\/\/[a-z0-9]+\.supabase\.co)\/functions\/v1\/sales-report'/.exec(pageT) || [])[1];
const HOST = 'https://portal.dunnerstunner.co.nz', URLT = HOST + '/sale-texts/', URLR = HOST + '/sales-report/';
const TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX';
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), day = n => new Date(Date.parse(today + 'T12:00:00Z') - n * 864e5).toISOString().slice(0, 10);
// 18 suburbs, so the find box shows; two of them open as one area
const NAMES = ['Rbvale', 'Saint Rbclair', 'Rbhill', 'Rbdale'].concat(Array.from({ length: 14 }, (_, i) => 'Rbsub ' + String.fromCharCode(65 + i)));
const counts = Object.fromEntries(NAMES.map((n, i) => [n, 3 + i])), groups = [{ name: 'Rbhill suburbs', suburbs: ['Rbdale', 'Rbhill'] }];
const rows = NAMES.flatMap((n, k) => [0, 1, 2].map(i => [`00000000-0000-4000-8000-${String(k * 3 + i + 1).padStart(12, '0')}`, `${i + 1} Rb${k} Street`, n, day(5 + i * 20), 500000 + k * 9000 + i * 20000, 3, 110, 500, 20, 0]));
const look = { header: null, review: null, contact: { name: 'Rb Agent', licence: 'Licensed under the REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', about: { heading: 'About Rb', body: 'Rb has sold homes for years.' } } };
const ASK = { heading: 'Know the moment a home sells near you', line: 'A short text when a home sells in the suburbs you choose, with a link to see it in your report.', button: 'Text me when a home sells',
  words: 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.', call_words: "We'll text you to confirm. Reply STOP to end." };
let calls = [], texts, reply, tx, more, stampN = 0;
const fresh = () => { calls = []; texts = { on: true, ask: ASK }; reply = { ok: true, later: false }; more = { address: false, timing: null, call: false, email: false };
  tx = { on: true, ask: ASK, state: 'on', suburb: 'Rbvale', suburbs: ['Rbvale', 'Saint Rbclair'], mobile: '029 9999 0001', checked: true, call_checked: true }; };
function fake(b) {
  calls.push(Object.assign({ at: Date.now() }, b));
  if (b.action === 'open') return Object.assign({ ok: true, from: day(365), to: today, homes: rows.length, median: 600000, days: 21, latest: rows[0][3], suburbs: counts, groups, look, stamp: String(1797539305950 + stampN++) + '.e8baebe4a3031e63d863a6229527794b' }, texts ? { texts } : {});
  if (b.action === 'text_signup') return reply;
  if (b.action === 'signup') return { ok: true };
  if (b.action === 'text_open') return b.code === 'Rb_code-0001' ? { ok: true, token: TOK, suburb: 'Rbvale' } : { ok: false, reason: 'closed' };
  if (b.action === 'texts') { if (b.stop) tx = Object.assign({}, tx, { state: 'stopped', checked: false }); else tx = Object.assign({}, tx, { suburbs: b.suburbs, suburb: b.suburbs[0] }); return { ok: true, texts: tx }; }
  if (b.action === 'report') return b.token === TOK ? { ok: true, first_name: 'Robin', from: day(365), to: today, rows, groups, look, more, consent_ask: { button: 'Yes, send me the update', note: 'By email.' }, texts: tx } : { ok: false, reason: 'closed' };
  if (b.action === 'photos') return { ok: true, photos: {} };
  return { error: 'Bad request' };
}

// ── the built files on their own ──
expect(SB, 'the page knows the database address');
expect(!/portal\.js|sw\.js|serviceWorker|supabase-js|fonts\.googleapis/.test(pageT) && !/__[A-Z_]{3,}__/.test(pageT), 'no portal script, offline helper, database library or Google fonts, nothing left unbuilt');
const form = read('onboarding/src/sale-texts-form.js');
expect(pageT.split(form).length === 2 && pageR.split(form).length === 2, 'one shared form file, built into the page and into the report');
const rjs = read('onboarding/src/sales-report.js');
expect(!/const redraw|tx-list|txFind"/.test(rjs), 'the report no longer has a picker of its own');
for (const [n, h] of [['page', pageT], ['forwarding page', pageF]]) {
  expect(!/\u2014|\u2013/.test(h) && !/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(h), n + ': no dashes, no email address');
  expect(/og:title" content="Know the moment a home sells near you"/.test(h) && /og:image" content="https:\/\/portal\.dunnerstunner\.co\.nz\/sale-texts\/share\.jpg"/.test(h) && /og:image:width" content="1200"/.test(h) && /twitter:card" content="summary_large_image"/.test(h)
    && /rel="canonical" href="https:\/\/portal\.dunnerstunner\.co\.nz\/sale-texts\/"/.test(h), n + ': the share preview, with its picture by its full address');
}
expect(pageT.length < 72000 && pageF.length < 5000, 'both are light: ' + pageT.length + ', ' + pageF.length);
{ const img = fs.readFileSync(path.join(ROOT, 'sale-texts', 'share.jpg'));
  const sof = (() => { for (let i = 2; i < img.length - 9; i++) if (img[i] === 0xFF && (img[i + 1] === 0xC0 || img[i + 1] === 0xC2)) return { h: img.readUInt16BE(i + 5), w: img.readUInt16BE(i + 7) }; return {}; })();
  expect(sof.w === 1200 && sof.h === 630 && img.length < 300000, 'the share picture is 1200 x 630, under 300 KB: ' + JSON.stringify(sof)); }

(async () => {
  const b = await chromium.launch();
  async function open(url, o) {
    o = o || {};
    const ctx = await b.newContext({ viewport: { width: o.w || 390, height: 860 }, colorScheme: o.scheme || 'light', hasTouch: (o.w || 390) < 500, isMobile: (o.w || 390) < 500 }); ctx.setDefaultTimeout(10000);
    const asked = []; ctx.on('request', r => asked.push(r.url()));
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(URLT + '**', r => r.fulfill({ contentType: 'text/html', body: pageT }));
    await ctx.route(URLR + '**', r => r.fulfill({ contentType: 'text/html', body: pageR }));
    await ctx.route('https://dunnerstunner.co.nz/texts/**', r => r.fulfill({ contentType: 'text/html', body: pageF }));
    for (const [from, dir] of [['https://packages.dunnerstunner.co.nz/onboarding/assets/fonts/', 'onboarding/assets/fonts/'], ['https://packages.dunnerstunner.co.nz/front/fonts/', 'front/fonts/'], ['https://packages.dunnerstunner.co.nz/onboarding/src/logo', 'onboarding/src/logo']])
      await ctx.route(from + '*', r => { const f = path.join(ROOT, dir.replace(/logo$/, ''), path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) ? r.fulfill({ headers: { 'Access-Control-Allow-Origin': '*' }, contentType: f.endsWith('.png') ? 'image/png' : 'font/woff2', body: fs.readFileSync(f) }) : r.fulfill({ status: 404, body: '' }); });
    await ctx.route(SB + '/functions/v1/sales-report', async r => {
      const h = { 'Access-Control-Allow-Origin': HOST, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: h, body: 'ok' });
      if (o.down) return r.abort();
      return r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(fake(JSON.parse(r.request().postData() || '{}'))) });
    });
    const p = await ctx.newPage(), perr = []; p.on('pageerror', e => perr.push(String(e)));
    if (o.token || o.fun) await p.addInitScript(([t, f]) => { try { if (t && !sessionStorage.getItem('once')) { localStorage.setItem('mreSalesReport', t); sessionStorage.setItem('once', '1'); } if (f) localStorage.setItem('ds-look', 'fun'); } catch (e) { } }, [o.token || '', !!o.fun]);
    await p.goto(url);
    return { ctx, p, perr, asked };
  }
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const words = p => p.evaluate(() => document.body.innerText);
  const picked = p => p.evaluate(() => [...document.querySelectorAll('#txGot button')].map(x => x.dataset.off));
  const err = p => p.evaluate(() => { const e = document.querySelector('#suErr'); return e && !e.hidden ? e.textContent : ''; });
  const sent = () => calls.filter(c => c.action === 'text_signup');
  const fill = async (p, f, l, m) => { await p.fill('#suFn', f); await p.fill('#suLn', l); await p.fill('#txMo', m); };
  const shot = (p, n) => p.screenshot({ path: 'text_signup_' + n + '.png', fullPage: true });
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
    // ── the page ──
    fresh();
    let { ctx, p, perr, asked } = await open(URLT + '?from=Facebook');
    await p.waitForSelector('#suForm');
    let t = await words(p);
    expect(t.includes(ASK.heading) && t.includes(ASK.line) && t.includes(ASK.words) && (await p.textContent('#suGo')) === ASK.button, 'page: the heading, the line, the button and the consent words are the database\'s own');
    expect(/Choose as many as you like/.test(t) && /What a text looks like/.test(t) && /Reply STOP to end\./.test(t) && !/\$\s?\d/.test(t), 'page: how many to choose, an example text, and no price anywhere');
    expect(/Free, from Rb Agent, McGuire Real Estate Limited\. Licensed under the REAA 2008 \(RB\)\./.test(t), 'page: who it is from, with the licence line');
    expect(await p.isVisible('#txFind') && !(await p.isVisible('#txList')), 'page: the list of suburbs stays closed until the find box is tapped');
    expect(await p.evaluate(() => { const r = document.querySelector('#suWeb').getBoundingClientRect(); return r.right < 0 || r.width <= 1; }), 'page: the hidden field is out of sight');
    expect(!(await p.$('#suForm input[type=email]')) && !/email/i.test(await p.textContent('#suForm')), 'page: no email is asked for');
    // checked before anything is sent, the typing kept
    await p.click('#suGo'); expect(/choose at least one suburb/.test(await err(p)) && await p.isVisible('#txList'), 'page: a suburb first, and the list opens');
    await p.fill('#txFind', 'st rbcl');
    expect(await p.evaluate(() => [...document.querySelectorAll('#txList li')].filter(l => !l.hidden).map(l => l.textContent).join()) === 'Saint Rbclair', 'page: "st" finds Saint');
    await p.check('#txList input[value="Saint Rbclair"]'); await p.fill('#txFind', ''); await p.check('#txList input[value="Rbhill suburbs"]');
    expect((await picked(p)).join() === 'Saint Rbclair,Rbhill suburbs' && /2 chosen/.test(await p.textContent('#txN')), 'page: two chosen, the area as one');
    await fill(p, 'Robin', '', '029 9999 0001'); await p.click('#suGo'); expect(/first and last name/.test(await err(p)), 'page: both names');
    await fill(p, 'R', 'Rbtest', '029 9999 0001'); await p.click('#suGo'); expect(/in full/.test(await err(p)), 'page: names in full');
    await fill(p, 'Robin', 'Rbtest', '03 999 9999'); await p.click('#suGo'); expect(/check your mobile number/.test(await err(p)), 'page: a New Zealand mobile');
    await fill(p, 'RB', 'Rbtest', '029 9999 0001'); await p.click('#txGot button[data-off="Rbhill suburbs"]');
    expect(await p.inputValue('#suFn') === 'RB' && await p.inputValue('#txMo') === '029 9999 0001', 'page: taking a suburb off keeps what was typed');
    await p.click('#suGo'); expect(/is "RB Rbtest" your full name\?/.test(await p.textContent('#suQ')) && await p.isVisible('#suAsk'), 'page: a name that looks like initials is asked about once');
    await p.click('#suFix'); await p.fill('#suFn', 'Robin');
    expect(sent().length === 0, 'page: nothing sent until all is well');
    await p.click('#suGo'); await p.waitForSelector('#suDone');
    const s1 = sent()[0], op = calls.find(c => c.action === 'open');
    expect(sent().length === 1 && s1.at - op.at >= 3300, 'page: sent once, and never at a robot\'s speed: ' + (s1 && s1.at - op.at));
    expect(s1 && JSON.stringify(Object.keys(s1).filter(k => k !== 'at').sort()) === JSON.stringify(['action', 'first_name', 'last_name', 'mobile', 'panel', 'stamp', 'suburbs', 'tag', 'via', 'website']), 'page: only the form\'s fields are sent: ' + JSON.stringify(Object.keys(s1 || {})));
    expect(s1 && s1.first_name === 'Robin' && s1.last_name === 'Rbtest' && s1.mobile === '029 9999 0001' && s1.suburbs.join() === 'Saint Rbclair' && s1.tag === 'facebook' && s1.via === 'online' && s1.panel === false && s1.website === '' && /^\d{13}\./.test(s1.stamp), 'page: what is sent: ' + JSON.stringify(s1));
    t = await words(p);
    expect(/Check your phone, Robin/.test(t) && t.includes("We've texted 029 9999 0001. Tap the link in the text to turn your texts on.") && /Your suburbs: Saint Rbclair/.test(t) && /Nothing more is sent until you tap it\. It can take a minute or two\./.test(t), 'page: check your phone');
    expect(/If you've stopped our texts before, none will come: call or text Rb on 021 000 0000/.test(t) && !/What a text looks like/.test(t) && !t.includes(ASK.line), 'page: the one line for a stopped number, shown to everyone, and the rest of the page put away');
    expect(await p.evaluate(() => document.activeElement && document.activeElement.id) === 'suDoneH' && await p.evaluate(() => [...document.querySelectorAll('h1')].filter(h => h.getClientRects().length).length) === 1, 'page: a screen reader is taken to the one heading');
    expect(!(await side(p)), 'check your phone: no sideways scroll'); await shot(p, 'page_sent_elegant_light_390');
    const doneWords = await p.textContent('#suDone');
    // change my number: the form again with everything still in it
    await p.click('#suChange');
    expect(await p.inputValue('#suFn') === 'Robin' && await p.inputValue('#txMo') === '029 9999 0001' && (await picked(p)).join() === 'Saint Rbclair' && await p.isVisible('#h1') && await p.isVisible('#sample'), 'change my number: the form is back as it was left');
    // the same number again, whatever the database made of it: the very same words (its answer holds nothing else to show)
    await p.click('#suGo'); await p.waitForSelector('#suDone');
    expect(await p.textContent('#suDone') === doneWords, 'a number sent twice gets the very same words');
    // ?from= is kept through a reload that has lost it
    await p.goto(URLT); await p.waitForSelector('#suForm'); fresh(); await p.reload(); await p.waitForSelector('#suForm');
    await p.focus('#txFind'); await p.check('#txList input[value="Rbvale"]'); await fill(p, 'TJ', "O\u2019Rbneill", '+64 29 9999 0002');
    reply = { ok: true, later: true };
    await p.click('#suGo'); await p.click('#suYes'); await p.waitForSelector('#suDone');
    expect(sent()[0].tag === 'facebook' && sent()[0].first_name === 'TJ' && sent()[0].last_name === "O'Rbneill", 'the tag is kept through a reload, and "Yes, that\'s my name" sends it');
    t = await words(p);
    expect(/Your text is on its way, TJ/.test(t) && /goes to \+64 29 9999 0002 in the morning/.test(t) && !/We've texted/.test(t) && !/minute or two/.test(t), 'the day\'s texts used up: it goes in the morning, and the page says so');
    await shot(p, 'page_later_390');
    expect(!perr.length && !asked.some(u => /googleapis|gstatic|portal\.js/.test(u)), 'page: no page errors, nothing from Google or the portal: ' + perr.join(' | '));
    await ctx.close();

    // refusals: said plainly, the typing kept, and it can be sent again
    fresh(); ({ ctx, p, perr } = await open(URLT + '?from=print-flyer'));
    await p.waitForSelector('#suForm'); await p.focus('#txFind'); await p.check('#txList input[value="Rbvale"]'); await fill(p, 'Robin', 'Rbtest', '029 9999 0003');
    for (const [r, w] of [[{ ok: false, reason: 'busy_network' }, /from your network/], [{ ok: false, reason: 'busy_site' }, /very busy just now/], [{ ok: false, error: 'Please choose at least one suburb' }, /at least one suburb/], [{ ok: false, reason: 'error' }, /Something went wrong/], [{ error: 'Bad request' }, /Bad request|Something went wrong/]]) {
      reply = r; await p.click('#suGo'); await p.waitForFunction(() => { const e = document.querySelector('#suErr'), g = document.querySelector('#suGo'); return e && !e.hidden && g && !g.disabled; });
      expect(w.test(await err(p)) && await p.inputValue('#txMo') === '029 9999 0003' && (await picked(p)).join() === 'Rbvale', 'refused, said plainly, the typing kept: ' + JSON.stringify(r) + ' ' + await err(p));
    }
    expect(sent()[0].via === 'print' && sent()[0].tag === 'print-flyer', 'a printed link is noted as print');
    // turned off between the page opening and the tap
    reply = { ok: false, reason: 'off' }; await p.click('#suGo'); await p.waitForSelector('#toReport');
    t = await words(p);
    expect(/Texts are paused/.test(t) && /nothing was kept/.test(t) && (await p.getAttribute('#toReport', 'href')) === '/sales-report/?from=print-flyer' && !(await p.$('#suForm')), 'texts off at the tap: paused, nothing kept, the way to the emailed report with the tag');
    await shot(p, 'page_paused_390');
    await ctx.close();

    // texts off, held, or an older door: paused from the start, nothing asked for
    for (const [n, v] of [['off', { on: false, ask: ASK }], ['an older door', null]]) {
      fresh(); texts = v; ({ ctx, p, perr } = await open(URLT));
      await p.waitForSelector('#toReport');
      expect(/Texts are paused just now/.test(await words(p)) && /Dunedin Sales Report by email/.test(await words(p)) && !(await p.$('#suForm')) && !(await p.isVisible('#sample')) && calls.length === 1, 'page, ' + n + ': paused, pointing to the emailed report, no form');
      if (n === 'off') { await p.click('#toReport'); await p.waitForSelector('#wallForm'); expect(await p.isHidden('#txPanel'), 'the report, texts off: no panel'); }
      expect(!perr.length, 'page, ' + n + ': no page errors: ' + perr.join(' | ')); await ctx.close();
    }
    // no signal
    fresh(); ({ ctx, p } = await open(URLT, { down: true })); await p.waitForSelector('#box .err');
    expect(/couldn't load this page/.test(await words(p)) && await p.isVisible('#box button'), 'no signal: said so, with Try again'); await ctx.close();

    // a device that already holds a report link
    fresh(); ({ ctx, p, perr } = await open(URLT, { token: TOK }));
    await p.waitForSelector('#toReport');
    expect(/You already have your sales report/.test(await words(p)) && !(await p.$('#suForm')) && !calls.length && (await p.getAttribute('#toReport', 'href')) === '/sales-report/', 'a device with a report link: pointed to the report, no second sign-up');
    await shot(p, 'page_has_link_390');
    await p.click('#forget'); await p.waitForSelector('#suForm');
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null && await p.isVisible('#sample'), 'forget this link: the sign-up is there for someone else');
    expect(!perr.length, 'a device with a link: no page errors: ' + perr.join(' | ')); await ctx.close();

    // ── the panel on the public report ──
    fresh(); ({ ctx, p, perr } = await open(URLR + '?from=qr-sign#saint-rbclair'));
    await p.waitForSelector('#txPanel #suForm');
    expect(await p.evaluate(() => document.querySelector('#wall').getBoundingClientRect().bottom < document.querySelector('#txPanel').getBoundingClientRect().top) && (await p.textContent('#txPanel h2')) === ASK.heading, 'panel: under the emailed-report form, with its own heading');
    expect((await picked(p)).join() === 'Saint Rbclair', 'panel: the suburb looked at is chosen to start with');
    await p.fill('#suFn', 'Robin'); await p.fill('#fn', 'Robin');
    await p.evaluate(() => { location.hash = '#rbvale'; }); await p.waitForFunction(() => document.querySelector('#txGot button').dataset.off === 'Rbvale');
    expect((await picked(p)).join() === 'Rbvale' && await p.inputValue('#suFn') === 'Robin' && await p.inputValue('#fn') === 'Robin', 'panel: it follows the suburb looked at, both forms keeping what was typed');
    await p.focus('#txFind'); await p.check('#txList input[value="Rbsub B"]');
    await p.evaluate(() => { location.hash = '#rbsub-c'; }); await p.waitForTimeout(200);
    expect((await picked(p)).join() === 'Rbvale,Rbsub B', 'panel: once they have chosen for themselves, looking at another suburb changes nothing');
    await fill(p, 'Robin', 'Rbtest', '029 9999 0004'); await p.click('#suGo'); await p.waitForSelector('#suDone');
    const s2 = sent()[0];
    expect(sent().length === 1 && s2.panel === true && s2.tag === 'qr-sign' && s2.suburbs.join() === 'Rbvale,Rbsub B' && !calls.some(c => c.action === 'signup'), 'panel: what is sent says it came from the panel: ' + JSON.stringify(s2));
    expect(/Check your phone, Robin/.test(await p.textContent('#txPanel')) && await p.isVisible('#wallForm') && !(await side(p)), 'panel: check your phone, in place');
    await p.locator('#txPanel').screenshot({ path: 'text_signup_panel_sent_390.png' });
    await p.evaluate(() => { location.hash = '#rbvale'; }); await p.waitForTimeout(150); expect(await p.isVisible('#suDone'), 'panel: looking at a suburb doesn\'t undo it');
    await ctx.close();
    // the emailed form sent: the panel goes, and comes back with "Use a different email"
    fresh(); ({ ctx, p } = await open(URLR)); await p.waitForSelector('#suForm');
    await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'rb-robin@example.com'); await p.click('#wallGo'); await p.waitForSelector('#sentH');
    expect(await p.isHidden('#txPanel') && sent().length === 0, 'the emailed form sent: the panel goes'); await p.click('#other'); expect(await p.isVisible('#suForm'), 'and is back with "Use a different email"'); await ctx.close();
    // texts off at the tap, in the panel
    fresh(); ({ ctx, p } = await open(URLR + '#rbvale')); await p.waitForSelector('#suForm'); reply = { ok: false, reason: 'off' };
    await fill(p, 'Robin', 'Rbtest', '029 9999 0005'); await p.click('#suGo'); await p.waitForFunction(() => /paused/.test(document.querySelector('#txPanel').textContent));
    expect(await p.isVisible('#wallForm') && !(await p.$('#suForm')), 'panel: texts off at the tap, the emailed report still there'); await ctx.close();
    // an older door, and a device with a link
    fresh(); texts = null; ({ ctx, p } = await open(URLR)); await p.waitForSelector('#wallForm'); expect(await p.isHidden('#txPanel'), 'panel: none on an older door'); await ctx.close();
    fresh(); ({ ctx, p } = await open(URLR, { token: TOK })); await p.waitForSelector('#txBox'); expect(!(await p.$('#txPanel')) && !(await p.$('#suForm')), 'panel: never on a device that holds a report link'); 
    expect(await p.evaluate(() => { const c = document.querySelector('#txCard'), f = document.querySelector('.figs'); return !!(f.compareDocumentPosition(c) & Node.DOCUMENT_POSITION_FOLLOWING); }), 'the card keeps its place under the figures on a later visit');
    expect(!/market update/.test(await p.textContent('#moreSteps')), 'no email on file: the monthly email is not offered');
    await ctx.close();
    fresh(); more.email = true; ({ ctx, p } = await open(URLR, { token: TOK })); await p.waitForSelector('#moreSteps .card'); expect(await p.isVisible('#updYes'), 'with an email it is offered as before'); await ctx.close();
    // an old text's link
    fresh(); ({ ctx, p } = await open(URLR + '?s=Rb_code-0009')); await p.waitForSelector('#suForm');
    expect(/That text link has expired\..*For home sale texts, sign up again under it\./.test(await words(p)), 'an old text\'s link: both ways back in'); await ctx.close();

    // ── the tap: the report opens with the texts said first ──
    for (const [lk, scheme] of [['elegant', 'light'], ['elegant', 'dark'], ['fun', 'light']]) {
      fresh(); ({ ctx, p, perr } = await open(URLR + '?s=Rb_code-0001', { scheme, fun: lk === 'fun' })); await p.waitForSelector('#txBox');
      t = await p.textContent('#txBox');
      expect(/Texts on for Rbvale and Saint Rbclair\./.test(t) && /Your sales report is open too: every home sold in the past year, with prices\./.test(t) && await p.isVisible('#txChange') && await p.isVisible('#txStop'), lk + ' ' + scheme + ', the tap: what is on, and the ways to change it: ' + t);
      expect(await p.evaluate(() => { const c = document.querySelector('#txCard'), l = document.querySelector('.lede'); return !!(c.compareDocumentPosition(l) & Node.DOCUMENT_POSITION_FOLLOWING); }) && /in Rbvale/.test(await p.textContent('#h1')) && !/s=Rb_code/.test(p.url()), 'the tap: first on the page, on their suburb, the code out of the address');
      expect(!(await side(p)), 'the tap: no sideways scroll'); const lc = await lowContrast(p, '#txBox'); expect(!lc.length, lk + ' ' + scheme + ', the tap: readable: ' + lc.join(' | '));
      await p.screenshot({ path: `text_signup_tap_${lk}_${scheme}_390.png` });
      if (lk === 'fun') { await p.click('#txChange'); await p.waitForSelector('#txSave'); expect((await p.textContent('#txBox h3')) === ASK.heading, 'the tap: Change suburbs, with its heading'); await p.check('#txList input[value="Rbsub A"]'); await p.click('#txSave'); await p.waitForFunction(() => /Texts on for Rbvale, Saint Rbclair and Rbsub A/.test(document.querySelector('#txBox').textContent)); await p.click('#txStop'); await p.waitForFunction(() => /Texts are off/.test(document.querySelector('#txBox').textContent)); }
      expect(!perr.length, 'the tap: no page errors: ' + perr.join(' | ')); await ctx.close();
    }

    // ── every look: the page and the panel, no sideways scroll, readable ──
    for (const w of [390, 360, 1280]) for (const [lk, scheme] of [['elegant', 'light'], ['elegant', 'dark'], ['fun', 'light'], ['fun', 'dark']]) {
      const n = `${lk}_${scheme}_${w}`;
      fresh(); ({ ctx, p, perr } = await open(URLT, { w, scheme, fun: lk === 'fun' })); await p.waitForSelector('#suForm'); await p.evaluate(() => document.fonts.ready);
      expect(!(await side(p)), 'page ' + n + ': no sideways scroll'); if (w !== 360) await shot(p, 'page_empty_' + n);
      await p.focus('#txFind'); for (const v of ['Rbvale', 'Saint Rbclair', 'Rbhill suburbs', 'Rbsub A', 'Rbsub N']) await p.check(`#txList input[value="${v}"]`);
      await fill(p, 'Robin', 'Rbtest-Rbtesterson', '029 9999 0001'); await p.fill('#txMo', '1'); await p.click('#suGo');
      expect(!(await side(p)), 'page ' + n + ', filled: no sideways scroll'); let lc = await lowContrast(p, 'body'); expect(!lc.length, 'page ' + n + ': readable: ' + lc.join(' | '));
      expect(await p.evaluate(() => [...document.querySelectorAll('#suForm button, #suForm input:not([type=checkbox]):not(#suWeb), #txList label')].filter(e => e.getClientRects().length && !e.closest('[hidden]')).every(e => e.getBoundingClientRect().height >= 39.5)), 'page ' + n + ': big enough to tap');
      if (w === 390) await shot(p, 'page_filled_' + n);
      expect(!perr.length, 'page ' + n + ': no page errors: ' + perr.join(' | ')); await ctx.close();
      fresh(); ({ ctx, p, perr } = await open(URLR + '#rbvale', { w, scheme, fun: lk === 'fun' })); await p.waitForSelector('#txPanel #suForm'); await p.evaluate(() => document.fonts.ready);
      expect(!(await side(p)), 'panel ' + n + ': no sideways scroll'); lc = await lowContrast(p, '#txPanel'); expect(!lc.length, 'panel ' + n + ': readable: ' + lc.join(' | '));
      if (w !== 360) await p.locator('#wallBand').screenshot({ path: 'text_signup_panel_' + n + '.png' });
      expect(!perr.length, 'panel ' + n + ': no page errors: ' + perr.join(' | ')); await ctx.close();
    }
    // the look button, and the look carried to the report
    fresh(); ({ ctx, p } = await open(URLT)); await p.waitForSelector('#suForm'); await p.fill('#suFn', 'Robin'); await p.click('[data-look-btn]');
    expect(await p.getAttribute('html', 'data-look') === 'fun' && await p.inputValue('#suFn') === 'Robin', 'the look button works, the typing kept'); await ctx.close();

    // ── dunnerstunner.co.nz/texts ──
    for (const [q, want] of [['', URLT], ['?from=facebook', URLT + '?from=facebook'], ['?from=card&look=fun&x=1', URLT + '?from=card&look=fun']]) {
      fresh(); ({ ctx, p } = await open('https://dunnerstunner.co.nz/texts/' + q)); await p.waitForSelector('#suForm');
      expect(p.url() === want, 'forwarded with its tag: ' + q + ' to ' + p.url());
      await ctx.close();
    }
    // the shell (404.html): an address under sale-texts/ that isn't the page goes to it, with its tag, as the report's does
    for (const start of ['https://packages.dunnerstunner.co.nz/portal/sale-texts/?from=card', 'https://portal.dunnerstunner.co.nz/sale-texts/?from=card']) {
      fresh(); ({ ctx, p } = await open('about:blank')); const shell = read('404.html');
      await ctx.route('https://portal.dunnerstunner.co.nz/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell })); await ctx.route('https://packages.dunnerstunner.co.nz/portal/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
      await ctx.route('https://packages.dunnerstunner.co.nz/sale-texts/**', r => r.fulfill({ contentType: 'text/html', body: pageT }));
      await p.goto(start); await p.waitForSelector('#h1'); expect(p.url() === 'https://packages.dunnerstunner.co.nz/sale-texts/?from=card', 'the shell sends ' + start + ' to the page: ' + p.url());
      await ctx.close();
    }
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
