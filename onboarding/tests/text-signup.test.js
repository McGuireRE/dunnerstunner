// The sale texts' own sign-up in the browser (078, onboarding/TEXT-SIGNUP-PLAN.md): the page sale-texts/index.html, the panel on the public
// Dunedin Sales Report, the pages a text's link opens (second part), and dunnerstunner.co.nz/texts (front/texts/), all built
// files against a fake sales-report edge function with invented suburbs, names and mobiles. No text or email is ever sent.
// Checks: the page (the words the database keeps, the picker short until tapped, "Choose as many as you like", the example text, no price
// anywhere, the share tags and picture); what is checked before anything is sent (a suburb, both names in full, the initials question, a
// New Zealand mobile), with what was typed kept; what is sent (only the form's fields, the tag, never an email); "Check your phone", the
// same words whatever the number; "in the morning" when the day's texts are used up; Change my number; refusals; texts off before and at
// the tap, nothing kept, with the way to the emailed report; ?from= kept through a reload; a device that holds a report link is sent to
// its report and never signs up twice; the panel (the suburb looked at chosen to start with, gone once the emailed form is sent, absent
// while texts are off, on an older door, and on a device with a link); the report's market update hidden for someone with no email; the
// forwarding page. (079, onboarding/ADDRESS-QUESTIONS-PLAN.md) Between "see more" and the email: do they own a home here, their address, one
// somewhere else; every path, back, reload, skip, a failed save, asked once, and old and new pages, door and database together.
// The pages a text opens: one home with its price and photo, a text of several (the others by address only), "Your texts are
// on" (change, stop, back on, paused, a number that stopped, a home gone since), "Would you like to see more?" straight to the report when the
// email is proven, else the email step and "Check your email" (send again, a different email, refusals); a reload of each shows it again, Back
// works, the code is never in the address; a kept link with no report behind it opens "Your texts are on"; an emailed link that is closed
// leaves the link kept before it, and one of the same sign-up leaves the phone its own code; a shared device's own report link is not lost; the free appraisal line, one tap. 390 px and 360 px with no sideways scroll, light, dark and fun, readable contrast. Pictures: tests/out/text_signup_*.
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
const ASK = { heading: 'Know what\'s sold near you', line: 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.', note: 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.', button: 'Text me about sales near me',
  words: 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.', call_words: "We'll text you to confirm. Reply STOP to end." };
// what a text's link gives (the fake door keeps the database's wall: nothing but this to someone with no proven email)
const ETOK = 'E'.repeat(43), OTHER = 'O'.repeat(43), CODES = { several: 'Rb_code-0001', one: 'Rb_code-0002', first: 'Rb_code-0003', gone: 'Rb_code-0004', call: 'Rb_code-0005', older: 'Rb_code-0006', nophoto: 'Rb_code-0008' };
const HOME = [rows[0][0], '12 Sample Street', 'Rbvale', day(5), 685000, 3, 120, 506, 24, 2];
const OTHERS = [{ address: '4 Sample Lane', suburb: 'Rbvale' }, { address: '9 Example Road', suburb: 'Rbvale' }];
const PIC = 'https://rbpics.example.com/';
// a sold date as the text and the page say it: its year only when it isn't this year's
const soldOn = d => new Date(d + 'T12:00:00Z').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', timeZone: 'UTC' }) + (d.slice(0, 4) === today.slice(0, 4) ? '' : ' ' + d.slice(0, 4));
const flat = s => s.replace(/\s+/g, ' ');
let wall, mailed, busyOnce, mail, oldDoor, photoWait, own78, errOnce, oldMore, moreFail, moreWait, lands;
const ASKS = () => { more = { call: false, off: false, email: false, own: null, away: null, address: false }; };
const STREET = 'Please add your street address, for example 12 Sample Street, Mornington';   // the database's own words (068)
let calls = [], texts, reply, tx, more, stampN = 0;
const fresh = () => { own78 = errOnce = oldMore = moreFail = false; moreWait = 0; oldDoor = false; lands = 'Rbvale'; photoWait = 0; wall = true; mailed = false; busyOnce = false; mail = { ok: true }; calls = []; texts = { on: true, signup: true, ask: ASK }; reply = { ok: true, later: false }; more = { address: true, own: 'here', away: null, timing: null, call: false, email: false };   // 079: answered already, so "see more" is the email step; ASKS (below) starts with none
 
  tx = { on: true, ask: ASK, state: 'on', suburb: 'Rbvale', suburbs: ['Rbvale', 'Saint Rbclair'], mobile: '029 9999 0001', checked: true, call_checked: true }; };
function fake(b) {
  calls.push(Object.assign({ at: Date.now() }, b));
  if (b.action === 'open') return Object.assign({ ok: true, from: day(365), to: today, homes: rows.length, median: 600000, days: 21, latest: rows[0][3], suburbs: counts, groups, look, stamp: String(1797539305950 + stampN++) + '.e8baebe4a3031e63d863a6229527794b' }, texts ? { texts } : {});
  if (oldDoor && /^text_(signup|email)$/.test(b.action)) return { error: 'Bad request' };   // live's door before 078: it has neither
  if (b.action === 'text_signup') return reply;
  if (b.action === 'signup') return { ok: true };
  const own = { first_name: 'Robin', texts: tx, suburbs: counts, groups, look: { contact: look.contact }, more };
  if (b.action === 'text_open') {
    const k = Object.keys(CODES).find(x => CODES[x] === b.code); if (!k) return { ok: false, reason: 'closed' };
    if (busyOnce) { busyOnce = busyOnce === 2 ? true : false; return { ok: false, reason: 'busy' }; }
    if (k === 'older') return { ok: true, token: TOK, suburb: 'Rbvale' };
    const view = k === 'first' || k === 'gone' || (k === 'call' && wall) ? 'on' : k === 'call' ? 'report' : 'home';
    return Object.assign({ ok: true, token: TOK, suburb: lands, view, open: !wall, gone: k === 'gone', home: view === 'home' ? k === 'nophoto' ? HOME.slice(0, 9).concat(0) : HOME : null, others: k === 'several' ? OTHERS : [] }, own);
  }
  if (b.action === 'text_email') return !wall ? { ok: true, open: true } : mail;
  // own78: as the database keeps the two codes of one sign-up apart: the phone's own (TOK) and the emailed link's (ETOK: no mobile, never on again)
  const as = c => own78 && c === ETOK ? Object.assign({}, tx, { mobile: null, call_mobile: null, hidden: true }) : tx;
  if (own78 && b.action === 'texts' && b.token === ETOK) { if (b.stop) { tx = Object.assign({}, tx, { state: 'stopped', checked: false }); return { ok: true, texts: as(ETOK) }; } if (tx.state === 'stopped') return { ok: false, reason: 'phone_only' }; }
  if (b.action === 'report' && errOnce) { errOnce = false; return { ok: false, reason: 'error' }; }
  if (own78 && b.action === 'report' && b.token === ETOK && mailed) { const mine = b.mine === TOK; return Object.assign({ ok: true, first_name: 'Robin', from: day(365), to: today, rows, groups, look, more, texts: as(mine ? TOK : ETOK) }, mine ? { mine: true } : {}); }
  if (b.action === 'texts') { if (b.hour) { if (+b.hour === 15) return { ok: false, reason: 'closed' }; tx = Object.assign({}, tx, { hour: +b.hour }); return { ok: true, texts: tx }; } if (b.stop) tx = Object.assign({}, tx, { state: 'stopped', checked: false }); else tx = Object.assign({}, tx, { state: 'on', suburbs: b.suburbs, suburb: b.suburbs[0] }); return { ok: true, texts: tx }; }
  if (b.action === 'report' && b.token === TOK && wall) return Object.assign({ ok: true, limited: true, from: day(365), to: today }, own);
  if (b.action === 'report' && b.token === ETOK && !mailed) return { ok: false, reason: 'closed' };
  if (b.action === 'report') return b.token === TOK || b.token === ETOK || b.token === OTHER ? { ok: true, first_name: b.token === OTHER ? 'Otherby' : 'Robin', from: day(365), to: today, rows, groups, look, more, consent_ask: { button: 'Yes, send me the update', note: 'By email.' }, texts: tx } : { ok: false, reason: 'closed' };
  if (b.action === 'more' && moreFail) return moreFail;
  if (b.action === 'more' && b.address && !/\d/.test(b.address)) return { ok: false, error: STREET };
  if (b.action === 'more') { more = Object.assign({}, more, b.call ? { call: true } : {}, b.address ? { address: true } : {}, oldMore ? {} : Object.assign({}, b.own ? { own: b.own } : {}, b.away ? { away: b.away } : {})); return { ok: true, more, mobile: { checked: true, mobile: '029 9999 0001' } }; }
  if (b.action === 'photos') return { ok: true, photos: Object.fromEntries((b.ids || []).filter(i => i === HOME[0]).map(i => [i, [PIC + 'a.svg', PIC + 'b.svg']])) };
  return { error: 'Bad request' };
}

// a text's link, as the newest migration writes it (078): never typed here
const PACK = 'https://packages.dunnerstunner.co.nz', LINK = [...read('onboarding/migrations/078_text_signup.sql').matchAll(/select '(https:\/\/[^']+\?s=)' \|\| p_code/g)].map(m => m[1]).join();

// ── the built files on their own ──
expect(SB, 'the page knows the database address');
expect(!/portal\.js|sw\.js|serviceWorker|supabase-js|fonts\.googleapis/.test(pageT) && !/__[A-Z_]{3,}__/.test(pageT), 'no portal script, offline helper, database library or Google fonts, nothing left unbuilt');
const form = read('onboarding/src/sale-texts-form.js');
expect(pageT.split(form).length === 2 && pageR.split(form).length === 2, 'one shared form file, built into the page and into the report');
const rjs = read('onboarding/src/sales-report.js');
expect(!/const redraw|tx-list|txFind"/.test(rjs), 'the report no longer has a picker of its own');
for (const [n, h] of [['page', pageT], ['forwarding page', pageF]]) {
  expect(!/\u2014|\u2013/.test(h) && !/[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]/.test(h), n + ': no dashes, no email address');
  expect(/og:title" content="Know what's sold near you"/.test(h) && /<title>Know what's sold near you · McGuire Real Estate</.test(h) && /og:image:alt" content="Know what's sold near you: /.test(h) && (h.match(/content="The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the Dunedin suburbs you choose /g) || []).length === 2 && /og:image" content="https:\/\/portal\.dunnerstunner\.co\.nz\/sale-texts\/share\.jpg"/.test(h) && /og:image:width" content="1200"/.test(h) && /twitter:card" content="summary_large_image"/.test(h)
    && /rel="canonical" href="https:\/\/portal\.dunnerstunner\.co\.nz\/sale-texts\/"/.test(h), n + ': the share preview, with its picture by its full address');
}
// (090, Tim, 25 December 2026: "not promise them the impossible") never again, anywhere public
const OLD_WORDS = /the moment a home|just sold|when a home sells|home sells/i, bare = h => h.replace(/<!--[\s\S]*?-->/g, '').split('\n').filter(l => !/^\s*\/\//.test(l)).join('\n');
const M90 = read('onboarding/migrations/090_sale_wording.sql');
for (const [n, h] of [['page', pageT], ['report', pageR], ['forwarding page', pageF], ['front page', read('front/index.html')], ['the text and the words to ask with (090)', M90.split('\n').filter(l => !/^\s*--/.test(l)).join('\n')]]) expect(!OLD_WORDS.test(bare(h)), n + ': never "the moment a home sells", "just sold" or news when a home sells: ' + (OLD_WORDS.exec(bare(h)) || [''])[0]);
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
    await ctx.route(URLR + '**', r => r.fulfill({ contentType: 'text/html', body: o.page || pageR }));
    // the same two pages at packages, where links sent before 078 open
    await ctx.route(PACK + '/sale-texts/**', r => r.fulfill({ contentType: 'text/html', body: pageT })); await ctx.route(PACK + '/sales-report/**', r => r.fulfill({ contentType: 'text/html', body: pageR }));
    await ctx.route('https://dunnerstunner.co.nz/texts/**', r => r.fulfill({ contentType: 'text/html', body: pageF }));
    for (const [from, dir] of [['https://packages.dunnerstunner.co.nz/onboarding/assets/fonts/', 'onboarding/assets/fonts/'], ['https://packages.dunnerstunner.co.nz/front/fonts/', 'front/fonts/'], ['https://packages.dunnerstunner.co.nz/onboarding/src/logo', 'onboarding/src/logo']])
      await ctx.route(from + '*', r => { const f = path.join(ROOT, dir.replace(/logo$/, ''), path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) ? r.fulfill({ headers: { 'Access-Control-Allow-Origin': '*' }, contentType: f.endsWith('.png') ? 'image/png' : 'font/woff2', body: fs.readFileSync(f) }) : r.fulfill({ status: 404, body: '' }); });
    await ctx.route(SB + '/functions/v1/sales-report', async r => {
      const h = { 'Access-Control-Allow-Origin': r.request().headers().origin === PACK ? PACK : HOST, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: h, body: 'ok' });
      if (o.down) return r.abort();
      if (moreWait && /"more"/.test(r.request().postData() || '')) await new Promise(f => setTimeout(f, moreWait));
      if (photoWait && /"photos"/.test(r.request().postData() || '')) await new Promise(f => setTimeout(f, photoWait));
      return r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(fake(JSON.parse(r.request().postData() || '{}'))) });
    });
    await ctx.route(PIC + '**', r => r.fulfill({ contentType: 'image/svg+xml', body: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 200"><path fill="#bcd6df" d="M0 0h300v200H0z"/><path fill="#8fae86" d="M0 142q80-26 160-8t140-10v76H0z"/><path fill="#f5efe4" d="M85 92h130v66H85z"/><path fill="#a5513f" d="M72 94l78-46 78 46z"/></svg>' }));
    const p = await ctx.newPage(), perr = []; p.on('pageerror', e => perr.push(String(e)));
    // (079) a question's buttons take no tap for half a second after it is drawn (a double tap, tested below): these tests read it first, as people do
    p.tapNow = p.click.bind(p); p.click = async (sel, opt) => { if (/data-own|#skip|#mailGo/.test(sel)) { await p.waitForSelector(sel); await p.waitForTimeout(520); } return p.tapNow(sel, opt); };
    if (o.token || o.fun) await p.addInitScript(([t, f]) => { try { if (t && !sessionStorage.getItem('once')) { localStorage.setItem('mreSalesReport', t); sessionStorage.setItem('once', '1'); } if (f) localStorage.setItem('ds-look', 'fun'); } catch (e) { } }, [o.token || '', !!o.fun]);
    await p.goto(url);
    return { ctx, p, perr, asked };
  }
  const side = p => p.evaluate(w => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > w, p.viewportSize().width);   // the phone's own width: a phone's view widens itself to a page too wide for it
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
    expect(t.includes(ASK.heading) && flat(t).includes(ASK.line + ' ' + ASK.note) && t.includes(ASK.words) && (await p.textContent('#suGo')) === ASK.button, 'page: the heading, the line, the small line, the button and the consent words are the database\'s own');
    expect(/Choose as many as you like/.test(t) && /What a text looks like/.test(t) && /Reply STOP to end\./.test(t) && !/\$\s?\d/.test(t), 'page: how many to choose, an example text, and no price anywhere');
    expect(/Saturday Sales Summary\. Sale published in [A-Z][\w ]+: 12 Sample Street, sold 14 December\. See the home and its price: \(your link\)/.test(t), 'page: the example text\'s new words');
    expect(/Thinking about your own home\? Ask Rb for a free appraisal: call or text 021 000 0000, or email rb-agent@example\.com\./.test(t) && (await p.getAttribute('#askTim a', 'href')) === 'tel:0210000000', 'page: the free appraisal line, with the public ways to reach Tim');
    expect(/Each text has a link to the home and its price\./.test(t) && !/link to the Dunedin Sales Report|in your (sales )?report/.test(t), 'page: nothing promises the report with the text');
    expect(t.includes('Rb Agent at McGuire Real Estate keeps your details to send you these texts, and may call you to follow up.'), 'page: said plainly that Tim may call');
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
    expect(/Check your phone, Robin/.test(t) && t.includes('A text is on its way to 029 9999 0001. Tap the link in it to turn your texts on.') && !/We've texted|We've sent/.test(t) && /Your suburbs: Saint Rbclair/.test(t) && /Nothing more is sent until you tap it\. It can take a minute or two\./.test(t), 'page: check your phone');
    expect(/If you signed up in the last 30 days, the link in that text still works, and another may not come\. If you've stopped our texts, none will come and that link is off: call or text Rb on 021 000 0000 to turn them back on\./.test(t) && !/What a text looks like/.test(t) && !t.includes(ASK.line), 'page: the lines for a number that gets no new text (signed up lately, or stopped), shown to everyone, and the rest of the page put away');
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
    expect(/Your text is on its way, TJ/.test(t) && /yours should come to \+64 29 9999 0002 in the morning\./.test(t) && !/goes to/.test(t) && !/We've texted/.test(t) && !/minute or two/.test(t) && /If you signed up in the last 30 days/.test(t), 'the day\'s texts used up: it goes in the morning, and the page says so');
    await shot(p, 'page_later_390');
    expect(!perr.length && !asked.some(u => /googleapis|gstatic|portal\.js/.test(u)), 'page: no page errors, nothing from Google or the portal: ' + perr.join(' | '));
    await ctx.close();

    // refusals: said plainly, the typing kept, and it can be sent again
    fresh(); ({ ctx, p, perr } = await open(URLT + '?from=print-flyer'));
    await p.waitForSelector('#suForm'); await p.focus('#txFind'); await p.check('#txList input[value="Rbvale"]'); await fill(p, 'Robin', 'Rbtest', '029 9999 0003');
    for (const [r, w] of [[{ ok: false, reason: 'busy_network' }, /from your network/], [{ ok: false, reason: 'busy_site' }, /very busy just now/], [{ ok: false, error: 'Please choose at least one suburb' }, /at least one suburb/], [{ ok: false, reason: 'error' }, /Something went wrong/]]) {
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
    for (const [n, v] of [['off', { on: false, signup: true, ask: ASK }], ['an older door', null], ['an older door on the new database', { on: true, ask: ASK }]]) {
      fresh(); texts = v; ({ ctx, p, perr } = await open(URLT));
      await p.waitForSelector('#toReport');
      expect(/Texts are paused just now/.test(await words(p)) && /Dunedin Sales Report by email/.test(await words(p)) && !(await p.$('#suForm')) && !(await p.isVisible('#sample')) && calls.length === 1, 'page, ' + n + ': paused, pointing to the emailed report, no form');
      if (n === 'off') { await p.click('#toReport'); await p.waitForSelector('#wallForm'); expect(await p.isHidden('#txPanel'), 'the report, texts off: no panel'); }
      expect(!perr.length, 'page, ' + n + ': no page errors: ' + perr.join(' | ')); await ctx.close();
    }
    // the door put back while the page was open: paused at the tap, never "Bad request"
    fresh(); oldDoor = true; ({ ctx, p } = await open(URLT)); await p.waitForSelector('#suForm'); await p.focus('#txFind'); await p.check('#txList input[value="Rbvale"]'); await fill(p, 'Robin', 'Rbtest', '029 9999 0006'); await p.click('#suGo'); await p.waitForSelector('#toReport');
    expect(/Texts are paused/.test(await words(p)) && /nothing was kept/.test(await words(p)) && !/Bad request/.test(await words(p)) && !(await p.$('#suForm')), 'the page, an older door at the tap: paused'); await ctx.close();
    // no signal
    fresh(); ({ ctx, p } = await open(URLT, { down: true })); await p.waitForSelector('#box .err');
    expect(/couldn't load this page/.test(await words(p)) && await p.isVisible('#box button'), 'no signal: said so, with Try again'); await ctx.close();

    // a device that already holds a report link
    fresh(); ({ ctx, p, perr } = await open(URLT, { token: TOK }));
    await p.waitForSelector('#toReport');
    expect(/You've signed up on this device already/.test(await words(p)) && /Open your link to turn your texts on or off, or to change your suburbs\./.test(await words(p)) && !/sales report/i.test(await p.textContent('#box')) && !(await p.$('#suForm')) && !calls.length && (await p.getAttribute('#toReport', 'href')) === '/sales-report/', 'a device with a link of ours: pointed to it, with nothing said of a report it may not open, and no second sign-up');
    await shot(p, 'page_has_link_390');
    await p.click('#forget'); await p.waitForSelector('#suForm');
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null && await p.isVisible('#sample'), 'forget this link: the sign-up is there for someone else');
    expect(!perr.length, 'a device with a link: no page errors: ' + perr.join(' | ')); await ctx.close();

    // (090) these pages up before the database's new words: the small line is there all the same, in the page's own words
    { const { note, ...before } = ASK; for (const [n, u, sel] of [['page', URLT, '#suForm'], ['panel', URLR, '#txPanel #suForm']]) {
      fresh(); texts = { on: true, signup: true, ask: before }; ({ ctx, p, perr } = await open(u)); await p.waitForSelector(sel);
      t = flat(await words(p)); expect(t.split(note).length === 2 && t.includes(ASK.line + ' ' + note) && !/undefined/.test(t) && !(await side(p)), n + ', a database without the small line: it is still shown, once');
      expect(!perr.length, n + ', a database without the small line: no page errors: ' + perr.join(' | ')); await ctx.close(); } }

    // ── the panel on the public report ──
    fresh(); ({ ctx, p, perr } = await open(URLR + '?from=qr-sign#saint-rbclair'));
    await p.waitForSelector('#txPanel #suForm');
    expect(await p.evaluate(() => document.querySelector('#wall').getBoundingClientRect().bottom < document.querySelector('#txPanel').getBoundingClientRect().top) && (await p.textContent('#txPanel h2')) === ASK.heading && flat(await words(p)).includes(ASK.line + ' ' + ASK.note), 'panel: under the emailed-report form, with its own heading, line and small line');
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
    fresh(); texts = { on: true, ask: ASK }; ({ ctx, p } = await open(URLR)); await p.waitForSelector('#wallForm'); expect(await p.isHidden('#txPanel'), 'panel: none on an older door that passes the new database\'s texts on'); await ctx.close();
    fresh(); wall = false; ({ ctx, p } = await open(URLR, { token: TOK })); await p.waitForSelector('#txBox'); expect(!(await p.$('#txPanel')) && !(await p.$('#suForm')), 'panel: never on a device that holds a report link'); 
    expect(await p.evaluate(() => { const c = document.querySelector('#txCard'), f = document.querySelector('.figs'); return !!(f.compareDocumentPosition(c) & Node.DOCUMENT_POSITION_FOLLOWING); }), 'the card keeps its place under the figures on a later visit');
    expect(!/market update/.test(await p.textContent('#moreSteps')), 'no email on file: the monthly email is not offered');
    await ctx.close();
    fresh(); wall = false; more.email = true; ({ ctx, p } = await open(URLR, { token: TOK })); await p.waitForSelector('#moreSteps .card'); expect(await p.isVisible('#updYes'), 'with an email it is offered as before'); await ctx.close();
    // an old text's link
    fresh(); ({ ctx, p } = await open(URLR + '?s=Rb_code-0009')); await p.waitForSelector('#suForm');
    expect(/That text link has expired or been turned off\. Give your name and email below and your report opens straight away\. For home sale texts, sign up under it\. If you've stopped our texts, signing up won't turn them back on: call or text Rb on 021 000 0000\./.test(await words(p)) && !/sign up again/.test(await words(p)), 'a text\'s link that isn\'t live: both ways back in, and nothing promised to someone who stopped'); await ctx.close();
    for (const [n, v, want, no] of [['texts off', { on: false, signup: true, ask: ASK }, /opens straight away\./, /sale texts, sign up|stopped our texts/], ['an older door', { on: true, ask: ASK }, /call or text Rb on 021 000 0000\./, /sale texts, sign up/]]) { fresh(); texts = v; ({ ctx, p } = await open(URLR + '?s=Rb_code-0009')); await p.waitForSelector('#wallForm'); const w = await p.textContent('#main [role=status]'); expect(want.test(w) && !no.test(w), 'a text\'s link that isn\'t live, ' + n + ': ' + w); await ctx.close(); }

    // ═══ second part: the pages a text's link opens ═══
    const go = async (code, o) => { fresh(); if (o && o.set) o.set(); const r = await open(URLR + '?s=' + code, o); await r.p.waitForSelector('#own'); return r; };
    const view = p => p.getAttribute('#own', 'data-view'), of = a => calls.filter(c => c.action === a), clean = p => !/[?&]s=|Rb_code/.test(p.url());
    const alone = p => p.evaluate(() => ['.hero', '#reviewBand', '#aboutBand', '#whoBox', '#moreBand', '#pin'].every(s => { const e = document.querySelector(s); return !e || !e.getClientRects().length; }) && !!document.querySelector('footer').getClientRects().length && [...document.querySelectorAll('h1')].filter(h => h.getClientRects().length).length <= 1);
    const looks = [['elegant', 'light'], ['elegant', 'dark'], ['fun', 'light']];
    // each page in all three looks, at 390 and 360: alone on the page, no sideways scroll, readable, big enough to tap
    const pages = {
      home: [CODES.one, async () => { }], several: [CODES.several, async () => { }], on: [CODES.first, async () => { }], gone: [CODES.gone, async () => { }],
      change: [CODES.first, async p => { await p.click('#txChange'); await p.waitForSelector('#txSave'); }],
      email: [CODES.one, async p => { await p.click('#seeMore'); await p.waitForSelector('#mailForm'); await p.click('#mailGo'); }],
      // 079, with a long suburb's name too
      own: [CODES.one, async p => { await p.click('#seeMore'); await p.waitForSelector('[data-own]'); }, () => { ASKS(); }],
      ownlong: [CODES.one, async p => { await p.click('#seeMore'); await p.waitForSelector('[data-own]'); }, () => { ASKS(); lands = 'Rbnorthumberland and Saint Rbclairville suburbs'; }],
      address: [CODES.one, async p => { await p.click('#seeMore'); await p.click('[data-own="here"]'); await p.waitForSelector('#adForm'); await p.click('#adGo'); }, () => { ASKS(); }],
      away: [CODES.one, async p => { await p.click('#seeMore'); await p.click('[data-own="no"]'); await p.waitForSelector('#skip'); }, () => { ASKS(); }],
      sent: [CODES.one, async p => { await p.click('#seeMore'); await p.fill('#mailEm', 'rb-robin@example.com'); await p.click('#mailGo'); await p.waitForSelector('#mailAgain'); }],
    };
    for (const [n, [code, to, set]] of Object.entries(pages)) for (const [lk, scheme] of looks) for (const w of [390, 360, 1280]) {
      ({ ctx, p, perr } = await go(code, { w, scheme, fun: lk === 'fun', set })); const id = `${n}, ${lk} ${scheme} ${w}`;
      await to(p); if (n === 'home' || n === 'several') await p.waitForSelector('#oneHome img'); await p.evaluate(() => document.fonts.ready);
      expect(await alone(p) && clean(p), id + ': only this page under the top bar, with the footer, and no code in the address');
      expect(!(await side(p)), id + ': no sideways scroll'); const lc = await lowContrast(p, '#own'); expect(!lc.length, id + ': readable: ' + lc.join(' | '));
      expect(await p.evaluate(() => [...document.querySelectorAll('#own button, #own input:not([type=checkbox])')].filter(e => e.getClientRects().length).every(e => e.getBoundingClientRect().height >= 39.5)), id + ': big enough to tap');
      if (w !== 360) await p.screenshot({ path: `text_signup_open_${n}_${lk}_${scheme}_${w}.png`, fullPage: true });
      expect(!perr.length, id + ': no page errors: ' + perr.join(' | ')); await ctx.close();
    }

    // one home: what it says, its photos, a reload
    ({ ctx, p, perr } = await go(CODES.one)); await p.waitForSelector('#oneHome img');
    t = (await p.innerText('#own')).replace(/\s+/g, ' ');
    expect(t.startsWith('Sold in Rbvale on ' + soldOn(HOME[3]) + ' 12 Sample Street') && /12 Sample Street, Rbvale \$685,000 Sold /.test(t) && /Bedrooms 3 Floor 120 m² Land 506 m² Time to sell 24 days/.test(t) && /Would you like to see more\? Every home sold in Rbvale in the past year, with prices\. The rest of Dunedin too\. Yes, show me more/.test(t) && /Thinking about your own home\? Ask Rb for a free appraisal/.test(t), 'one home: its words: ' + t);
    expect(of('photos').length === 1 && of('photos')[0].ids.join() === HOME[0] && of('photos')[0].token === TOK && of('photos')[0].suburb === 'rbvale' && !of('report').length, 'one home: its own photo is asked for and the report is not');
    await p.click('#oneHome .ph'); await p.waitForFunction(() => { const l = document.querySelector('.lbx'); return l && !l.hidden && /12 Sample Street, \$685,000, sold/.test(l.textContent); }); await p.keyboard.press('Escape');
    await p.reload(); await p.waitForSelector('#oneHome img'); expect(await view(p) === 'home' && /12 Sample Street, Rbvale/.test(await p.textContent('#oneHome')) && clean(p) && of('text_open').length === 2, 'one home: a reload shows the same home');
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === TOK && await p.evaluate(() => !JSON.stringify(localStorage).includes('Rb_code')), 'one home: the link is kept on the device, the code is not');
    // see more, with no proven email: the email step
    await p.click('#seeMore'); await p.waitForSelector('#mailForm');
    expect(/See the full report now/.test(await p.textContent('#own h1')) && /Every home sold in Rbvale and across Dunedin in the past year, with prices\. It opens as soon as you tap, and we'll email you the link too\./.test(await p.textContent('.lede')) && /We already have your name and mobile\./.test(await p.textContent('#mailForm')) && (await p.$$('#mailForm input')).length === 1 && await p.evaluate(() => document.activeElement.tagName) === 'H1', 'the email step: one field');
    await p.reload(); await p.waitForSelector('#mailForm'); expect(await view(p) === 'email', 'the email step: a reload shows it again');
    await p.goBack(); await p.waitForSelector('#oneHome'); expect(await view(p) === 'home', 'the email step: Back shows the home');
    const at = () => p.evaluate(() => { const e = document.activeElement; return e.tagName + ': ' + e.textContent; });
    await p.waitForFunction(() => document.activeElement.tagName === 'H1').catch(() => {}); expect(await at() === 'H1: 12 Sample Street, Rbvale', 'the email step: Back takes a screen reader to the home\'s heading: ' + await at());
    await p.goForward(); await p.waitForSelector('#mailForm'); expect(await at() === 'H1: See the full report now', 'and forward to the email step\'s: ' + await at());
    for (const bad of ['', 'nope', 'a@example.com, b@example.com']) { await p.fill('#mailEm', bad); await p.click('#mailGo'); expect(await p.textContent('#mailErr') === 'Please check your email address' && await p.isVisible('#mailErr') && !of('text_email').length, 'the email step: checked before anything is sent: ' + bad); }
    for (const [r, words2] of [[{ ok: false, reason: 'too_many_emails' }, /the most we send in a day/], [{ ok: false, error: "We couldn't send the email just now. Please try again in a few minutes." }, /couldn't send the email/]]) { mail = r; await p.fill('#mailEm', 'rb-robin@example.com'); await p.click('#mailGo'); await p.waitForFunction(() => !document.querySelector('#mailErr').hidden && !document.querySelector('#mailGo').disabled); expect(words2.test(await p.textContent('#mailErr')) && await p.inputValue('#mailEm') === 'rb-robin@example.com', 'the email step: refused, said plainly, the typing kept'); }
    mail = { ok: true }; calls = []; await p.click('#mailGo'); await p.waitForSelector('#mailAgain');
    expect(JSON.stringify(Object.keys(of('text_email')[0]).sort()) === '["action","at","email","token"]' && of('text_email')[0].token === TOK && of('text_email')[0].email === 'rb-robin@example.com', 'the email step: the link and the email only');
    t = await p.innerText('#own'); expect(/Check your email, Robin/.test(t) && /Your link is on its way to rb-robin@example\.com\./.test(t) && !/We've sent/.test(t) && /spam or promotions/.test(t), 'check your email: ' + t);
    await p.click('#mailAgain'); await p.waitForFunction(() => /On its way again\./.test(document.querySelector('#mailMsg').textContent)); expect(of('text_email').length === 2, 'check your email: sent again');
    await p.reload(); await p.waitForSelector('#mailAgain'); expect(/rb-robin@example\.com/.test(await p.textContent('#own')), 'check your email: a reload shows it again');
    await p.click('#mailOther'); await p.waitForSelector('#mailForm'); expect(await p.inputValue('#mailEm') === 'rb-robin@example.com', 'a different email: the field again, to correct');
    // opened on another device meanwhile: this one goes straight to the report
    wall = false; await p.click('#mailGo'); await p.waitForSelector('.figs'); expect(/in Rbvale/.test(await p.textContent('#h1')) && await p.isVisible('.hero') && !(await p.$('#own')), 'proven on another device meanwhile: the report');
    expect(!perr.length, 'one home and the email step: no page errors: ' + perr.join(' | ')); await ctx.close();

    // the emailed link: opened on the phone, and on another device
    fresh(); mailed = true; wall = false; more.email = true; tx = Object.assign({}, tx, { mobile: null, call_mobile: null, hidden: true });
    ({ ctx, p, perr } = await open(URLR + '#r=' + ETOK)); await p.waitForSelector('.figs');
    expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === ETOK && !/#r=/.test(p.url()) && !/null|undefined/.test(await p.innerText('#main')), 'the emailed link: the report, kept on that device, with no mobile shown');
    await p.waitForSelector('#callMe'); await p.click('#callMe'); await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#moreSteps').textContent)); expect(of('more').length === 1 && of('more')[0].mobile === undefined, 'the emailed link: asked to call with the mobile checked by text'); expect(!perr.length, 'the emailed link: ' + perr.join(' | ')); await ctx.close();
    // the emailed link can stop the texts and never turn them back on: no form, and who to ask instead
    for (const stopped of [false, true]) {
      fresh(); mailed = true; wall = false; tx = Object.assign({}, tx, { mobile: null, call_mobile: null, hidden: true }, stopped ? { state: 'stopped', checked: false } : {});
      ({ ctx, p, perr } = await open(URLR + '#r=' + ETOK)); await p.waitForSelector(stopped ? '#txOff' : '#txStop'); if (!stopped) { await p.click('#txStop'); await p.waitForSelector('#txOff'); }
      expect((await p.textContent('#txOff')) === "Texts are off. This link can't turn them back on: call or text 021 000 0000, or email rb-agent@example.com." && !(await p.$('#txGo')) && !(await p.$('#txBox input')) && !of('texts').some(c => !c.stop) && !(await side(p)) && !perr.length, 'the emailed link, ' + (stopped ? 'stopped' : 'its own stop') + ': no way to turn them on, and who to ask: ' + await p.textContent('#txBox')); await ctx.close();
    }
    // on the phone whose text it was: both links in one browser. The phone goes on with its own code, so everything there works, on again too
    const keptNow = q => q.evaluate(() => localStorage.getItem('mreSalesReport'));
    for (const [n, from] of [['on', 'on'], ['stopped before it', 'stopped'], ['the first try fails', 'error']]) {
      fresh(); own78 = true; ({ ctx, p, perr } = await open(URLR + '?s=' + CODES.first)); await p.waitForSelector('#own'); await p.close();
      mailed = true; wall = false; more.email = true; errOnce = from === 'error'; if (from === 'stopped') tx = Object.assign({}, tx, { state: 'stopped', checked: false }); calls = [];
      p = await ctx.newPage(); p.on('pageerror', e => perr.push(String(e))); await p.goto(URLR + '#r=' + ETOK);
      if (from === 'error') { await p.waitForSelector('#main .btn'); await p.click('#main .btn'); }
      await p.waitForSelector('#txBox'); expect(await keptNow(p) === TOK && !/#r=/.test(p.url()) && of('report')[0].token === ETOK && of('report')[0].mine === TOK && !(await p.$('#txOff')), 'both links on one phone, ' + n + ': the phone keeps its own code: ' + await keptNow(p));
      if (from !== 'stopped') { await p.click('#txStop'); await p.waitForSelector('#txGo'); }
      expect(/Texts are off\./.test(await p.textContent('#txBox')) && !/can't turn them back on/.test(await p.textContent('#txBox')) && await p.inputValue('#txMo') === '029 9999 0001' && !(await side(p)), 'both links on one phone, ' + n + ': stopped, and the way back on is there: ' + await p.textContent('#txBox'));
      await p.click('#txGo'); await p.waitForSelector('#txStop'); expect(of('texts').every(c => c.token === TOK) && of('texts').some(c => c.suburbs) && tx.state === 'on', 'both links on one phone, ' + n + ': on again, with the phone\'s own code');
      await p.reload(); await p.waitForSelector('#txStop'); expect(await keptNow(p) === TOK && of('report').pop().token === TOK && !perr.length, 'both links on one phone, ' + n + ': the same after a reload: ' + perr.join(' | ')); await ctx.close();
    }
    // a different sign-up's emailed link in that browser: its own code never stands in for the one kept before, nor that one for it
    fresh(); own78 = true; mailed = true; wall = false; ({ ctx, p, perr } = await open(URLR + '#r=' + ETOK, { token: OTHER })); await p.waitForSelector('#txStop'); await p.click('#txStop'); await p.waitForSelector('#txOff');
    expect(await keptNow(p) === ETOK && of('report')[0].mine === OTHER && !calls.some(c => c.token === OTHER) && !(await p.$('#txGo')) && !perr.length, 'another sign-up\'s emailed link in one browser: as on any other device, never with the code kept before: ' + await p.textContent('#txBox'));
    await p.reload(); await p.waitForSelector('#txOff'); expect(await keptNow(p) === ETOK && !calls.some(c => c.token === OTHER), 'another sign-up\'s emailed link: the same after a reload'); await ctx.close();
    // the emailed link never changes the number: with no mobile checked just now it asks for none, and a text that didn't go is asked for again for the one that signed up
    fresh(); mailed = true; wall = false; tx = Object.assign({}, tx, { state: 'waiting', texted: false, checked: false, call_checked: false, mobile: null, call_mobile: null, hidden: true });
    ({ ctx, p, perr } = await open(URLR + '#r=' + ETOK)); await p.waitForSelector('#txGo');
    expect(!(await p.$('#txMo')) && /Texts go to the mobile that signed up\. To change it, open the link in one of our texts on that phone\./.test(await p.textContent('#txBox')) && !(await side(p)), 'the emailed link: no mobile to type, and where it can be changed');
    await p.click('#txGo'); await p.waitForSelector('#txStop'); await p.click('#callMe'); await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#moreSteps').textContent));
    expect(of('texts')[0].mobile === '' && of('more')[0].mobile === undefined && !perr.length, 'the emailed link: on again and asked to call, with no number sent: ' + perr.join(' | ')); await ctx.close();
    fresh(); wall = false; tx = Object.assign({}, tx, { state: 'waiting', hidden: true, mobile: null }); mailed = true; ({ ctx, p } = await open(URLR + '#r=' + ETOK)); await p.waitForSelector('#txBox'); expect(!(await p.$('#txAgain')), 'the emailed link: no "Use a different number"'); await ctx.close();
    // closed (another email was asked for since): the link this device held is put back, and says so
    fresh(); ({ ctx, p, perr } = await open(URLR + '#r=' + ETOK, { token: TOK })); await p.waitForSelector('#own');
    expect(await view(p) === 'on' && /That emailed link isn't working any more\. Give your email again and the report opens\./.test(await p.textContent('#own')) && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === TOK, 'a closed emailed link: the phone\'s own link is not lost'); await ctx.close();
    fresh(); ({ ctx, p } = await open(URLR + '#r=' + ETOK)); await p.waitForSelector('#wallForm'); expect(/isn't working any more/.test(await words(p)) && await p.isVisible('.hero') && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null, 'a closed emailed link on a new device: the open page, as before'); await ctx.close();

    // the photo arriving after Back keeps the heading
    fresh(); photoWait = 900; ({ ctx, p } = await open(URLR + '?s=' + CODES.one)); await p.waitForSelector('#oneHome'); await p.click('#seeMore'); await p.waitForSelector('#mailForm'); await p.goBack(); await p.waitForSelector('#oneHome'); await p.waitForSelector('#oneHome img');
    expect(await p.evaluate(() => document.activeElement.tagName) === 'H1', 'Back before the photo has come: the heading keeps the place once it has'); await ctx.close();
    // an older door behind the new page: the email step says so plainly
    fresh(); oldDoor = true; ({ ctx, p } = await open(URLR, { token: TOK })); await p.waitForSelector('#own'); await p.click('#seeMore'); await p.fill('#mailEm', 'rb-robin@example.com'); await p.click('#mailGo'); await p.waitForFunction(() => !document.querySelector('#mailErr').hidden);
    expect(/Something went wrong\. Please try again in a minute\./.test(await p.textContent('#mailErr')), 'the email step on an older door: plain words, never "Bad request"'); await ctx.close();

    // several homes: the first in full, the others by address, one tap for more
    ({ ctx, p, perr } = await go(CODES.several)); t = (await p.innerText('#own')).replace(/\s+/g, ' ');
    expect(/12 Sample Street, Rbvale \$685,000/.test(t) && /2 more sold in Rbvale 4 Sample Lane 9 Example Road See these and more/.test(t) && !/Would you like to see more/.test(t) && (t.match(/\$/g) || []).length === 1, 'several homes: one price on the page: ' + t);
    await p.click('#seeMore'); await p.waitForSelector('#mailForm'); await ctx.close();
    // (090) sold in the last calendar year: the year said too
    { const was = HOME[3], y = +today.slice(0, 4) - 1; HOME[3] = y + '-12-14'; fresh(); ({ ctx, p } = await go(CODES.nophoto)); await p.waitForSelector('#oneHome'); t = flat(await words(p)); HOME[3] = was;
      expect(t.includes(' Sold in Rbvale on 14 December ' + y + ' No photo 12 Sample Street'), 'a home sold last calendar year: its year too: ' + t.slice(0, 80)); await ctx.close(); }
    fresh(); OTHERS.push(...Array.from({ length: 7 }, (_, i) => ({ address: (i + 20) + ' Sample Street', suburb: i ? 'Rbhill' : 'Rbdale' })));
    ({ ctx, p } = await open(URLR + '?s=' + CODES.several)); await p.waitForSelector('#others'); t = await p.innerText('#others'); expect(/^9 more sold\n/.test(t) && /4 Sample Lane, Rbvale\n9 Example Road, Rbvale\n20 Sample Street, Rbdale/.test(t) && /and 3 more/.test(t) && !(await side(p)), 'many homes in several suburbs: each says which, six named: ' + t); OTHERS.length = 2; await ctx.close();
    ({ ctx, p } = await go(CODES.nophoto)); await p.waitForFunction(() => /No photo/.test(document.querySelector('#oneHome').textContent)); await ctx.close();

    // a proven email: the same page for everyone, then the report at once, on that suburb; Back shows the home again
    ({ ctx, p, perr } = await go(CODES.one, { set: () => { wall = false; more.email = true; } })); expect(await view(p) === 'home' && !of('report').length, 'a proven email: the one-home page too');
    await p.click('#seeMore'); await p.waitForSelector('.figs'); expect(/A year of home sales in Rbvale/.test(await p.textContent('#h1')) && /#rbvale$/.test(p.url()) && await p.isVisible('.hero') && await p.isVisible('#moreSteps') && !of('text_email').length && await p.title() === 'Dunedin Sales Report · McGuire Real Estate', 'a proven email: "Yes, show me more" opens the report at once, on that suburb');
    expect(await p.evaluate(() => { const c = document.querySelector('#txCard'), f = document.querySelector('.figs'); return !!(f.compareDocumentPosition(c) & Node.DOCUMENT_POSITION_FOLLOWING); }), 'the report: the texts card in its usual place');
    await p.goBack(); await p.waitForSelector('#oneHome'); expect(await view(p) === 'home' && await alone(p), 'Back from the report: the home again'); await p.goForward(); await p.waitForSelector('.figs'); expect(/in Rbvale/.test(await p.textContent('#h1')), 'and forward to the report');
    await p.reload(); await p.waitForSelector('.figs'); expect(/in Rbvale/.test(await p.textContent('#h1')) && !perr.length, 'a reload of the report stays on it: ' + perr.join(' | ')); await ctx.close();
    ({ ctx, p } = { ctx: null, p: null }); fresh(); wall = false; ({ ctx, p } = await open(URLR + '?s=' + CODES.call)); await p.waitForSelector('.figs'); expect(/in Rbvale/.test(await p.textContent('#h1')) && clean(p), 'a call text\'s link: their report'); await ctx.close();
    fresh(); wall = false; ({ ctx, p } = await open(URLR + '?s=' + CODES.older)); await p.waitForSelector('.figs'); expect(/in Rbvale/.test(await p.textContent('#h1')) && clean(p), 'an older door (no page named): the report, as before'); await ctx.close();

    // the new page and database with the door put back to the one before 078 (it names no page): someone with no email sees "Your texts are on", never the report and never a broken page
    fresh(); ({ ctx, p, perr } = await open(URLR + '?s=' + CODES.older)); await p.waitForSelector('#own'); expect(await view(p) === 'on' && clean(p) && await alone(p) && !(await p.$('.figs')) && !/\$\s?\d/.test(await words(p)) && !perr.length, 'an older door, no email behind the link: "Your texts are on": ' + perr.join(' | ')); await ctx.close();

    // ═══ 079: the address questions, between "see more" and the email ═══
    {
      const head = p => p.textContent('#own h1'), btns = p => p.evaluate(() => [...document.querySelectorAll('#own [data-own]')].map(b => b.textContent)), txt = async p => (await p.evaluate(() => { const c = document.querySelector('#own').cloneNode(true); for (const e of c.querySelectorAll('button, h1, p, label, div')) e.after(' '); for (const e of c.querySelectorAll('[hidden]')) e.remove(); return c.textContent; })).replace(/\s+/g, ' ').trim();   // a space after each part
      const OWN = 'Do you own a home in Rbvale?', ADDR = "What's your address?", AWAY = 'Do you own a home somewhere else?', MAIL = 'See the full report now';
      // each arrives with its heading in focus, at the top, and nothing else on the page
      const onto = async (p, h, id) => { await p.waitForFunction(h => { const e = document.querySelector('#own h1'); return e && e.textContent === h; }, h).catch(() => {});
        const at = await p.evaluate(() => [document.activeElement.textContent, scrollY, document.querySelectorAll('#own h1').length]); expect(at[0] === h && at[1] === 0 && at[2] === 1 && clean(p) && !/\$|\u2014|\u2013|null|undefined/.test(await p.innerText('#main')), id + ': "' + h + '" with the heading in focus: ' + JSON.stringify(at) + ' ' + await head(p)); };
      const saved = () => of('more').map(c => { const o = Object.assign({}, c); delete o.at; delete o.action; delete o.token; return JSON.stringify(o); }).join(' '), begin = async (code, set, o) => { const r = await go(code, Object.assign({}, o, { set: () => { ASKS(); if (set) set(); } })); await r.p.click('#seeMore'); return r; };
      const settle = p => p.waitForTimeout(150);

      // yes, here: the words, then the address, then the email as it was
      ({ ctx, p, perr } = await begin(CODES.one)); await onto(p, OWN, 'own');
      expect(await txt(p) === OWN + " Tell us and we'll set your report up to suit. Yes, in Rbvale Yes, somewhere else in Dunedin I don't own a home in Dunedin" && !of('more').length, 'own: its words, one question, nothing sent yet: ' + await txt(p));
      await p.reload(); await p.waitForSelector('[data-own]'); expect(await view(p) === 'own' && await head(p) === OWN && clean(p), 'own: a reload stays put');
      await p.click('[data-own="here"]'); await onto(p, ADDR, 'address'); await settle(p);
      expect(saved() === '{"own":"here","own_in":"Rbvale"}', 'own: saved as they go on, with the suburb asked about: ' + saved());
      expect(await txt(p) === ADDR + ' Rb can pick out the sales most like your home. Your address Next Skip for now Want to know what it could sell for? Ask Rb for a free appraisal' && await p.getAttribute('#adIn', 'placeholder') === '12 Sample Street, Roslyn' && await p.getAttribute('#adIn', 'autocomplete') === 'street-address', 'address: its words, and the appraisal line\'s: ' + await txt(p));
      await p.reload(); await p.waitForSelector('#adForm'); expect(await view(p) === 'addr', 'address: a reload stays put');
      await p.goBack(); await onto(p, OWN, 'Back from the address'); await p.goBack(); await p.waitForSelector('#oneHome'); await p.goForward(); await onto(p, OWN, 'forward'); await p.goForward(); await onto(p, ADDR, 'forward again');
      // what can't be taken: why, under the box, what they typed still there, and Skip
      const bad = async (typed, want, sentToo) => { calls = []; await p.fill('#adIn', typed); await p.click('#adGo'); await p.waitForFunction(() => !document.querySelector('#adErr').hidden && !document.querySelector('#adGo').disabled);
        const under = await p.evaluate(() => { const a = document.querySelector('#adIn').getBoundingClientRect(), e = document.querySelector('#adErr').getBoundingClientRect(), n = document.querySelector('#adGo').getBoundingClientRect(); return e.top >= a.bottom && e.bottom <= n.top; });
        expect(await p.textContent('#adErr') === want && under && await p.inputValue('#adIn') === typed && await p.isVisible('#skip') && await p.textContent('#adGo') === 'Next' && of('more').length === (sentToo ? 1 : 0) && !(await side(p)), 'address, not taken: ' + JSON.stringify(typed) + ' ' + await p.textContent('#adErr')); };
      await bad('', 'Add your address, or tap Skip for now.'); await bad('   ', 'Add your address, or tap Skip for now.'); await bad('Sample Street', STREET, true);
      moreFail = { ok: false, reason: 'network' }; await bad('12 Sample Street, Rbvale', "We couldn't reach the report. Check your connection and try again.", true); moreFail = false;
      calls = []; await p.click('#adGo'); await onto(p, MAIL, 'the email'); expect(saved() === '{"address":"12 Sample Street, Rbvale"}', 'address: saved: ' + saved());
      expect(await txt(p) === MAIL + ' Every home sold in Rbvale and across Dunedin in the past year, with prices. It opens as soon as you tap, and we\'ll email you the link too. Email Show me the report We already have your name and mobile. Thinking about your own home? Ask Rb for a free appraisal', 'the email page as it was: ' + await txt(p));
      await p.fill('#mailEm', 'rb-robin@example.com'); await p.click('#mailGo'); await p.waitForSelector('#mailAgain'); expect(await p.textContent('#own h1') === 'Check your email, Robin', 'and on from there as before');
      // Back goes through each; everything answered, "see more" goes straight to the email, in this visit and on a new one
      await p.goBack(); await onto(p, ADDR, 'Back from the email'); await p.goBack(); await onto(p, OWN, 'and again'); await p.goBack(); await p.waitForSelector('#oneHome'); await p.click('#seeMore'); await onto(p, MAIL, 'all answered');
      expect(await p.evaluate(t => !JSON.stringify(Object.assign({}, sessionStorage)).includes(t), TOK), 'what this visit remembers doesn\'t hold their link'); expect(!perr.length, 'yes, here: no page errors: ' + perr.join(' | ')); await ctx.close();
      const kept079 = more; ({ ctx, p } = await go(CODES.first, { set: () => { more = kept079; } })); await p.click('#seeMore'); await onto(p, MAIL, 'all answered, a new visit'); expect(!of('more').length, 'asked once'); await ctx.close();

      // somewhere else in Dunedin, and the address skipped: for this visit only
      ({ ctx, p, perr } = await begin(CODES.several)); await onto(p, OWN, '"See these and more"'); await p.click('[data-own="elsewhere"]'); await onto(p, ADDR, 'elsewhere'); await p.click('#skip'); await onto(p, MAIL, 'skipped'); expect(saved() === '{"own":"elsewhere"}', 'elsewhere, skipped: only the answer is sent: ' + saved());
      await p.goBack(); await p.goBack(); await p.goBack(); await p.waitForSelector('#oneHome'); await p.click('#seeMore'); await onto(p, MAIL, 'skipped already, this visit'); await p.goBack(); await p.waitForSelector('#oneHome'); await p.reload(); await p.waitForSelector('#oneHome'); await p.click('#seeMore'); await onto(p, MAIL, 'skipped already, after a reload');
      const p2 = await ctx.newPage(); await p2.goto(URLR + '?s=' + CODES.first); await p2.waitForSelector('#seeMore'); await p2.click('#seeMore'); await onto(p2, ADDR, 'another visit goes on from the address'); expect(!perr.length, 'elsewhere: no page errors: ' + perr.join(' | ')); await ctx.close();

      // not in Dunedin: somewhere else, yes, no or skipped
      for (const [tap, want] of [['yes', '{"own":"no"} {"away":"yes"}'], ['no', '{"own":"no"} {"away":"no"}'], ['skip', '{"own":"no"}']]) {
        ({ ctx, p, perr } = await begin(CODES.one)); await onto(p, OWN, 'own'); await p.click('[data-own="no"]'); await onto(p, AWAY, 'away');
        expect(await txt(p) === AWAY + ' Outside Dunedin, in New Zealand or overseas. Yes No Skip', 'away: its words: ' + await txt(p));
        await p.reload(); await p.waitForSelector('#skip'); expect(await view(p) === 'away', 'away: a reload stays put');
        await p.click(tap === 'skip' ? '#skip' : `[data-own="${tap}"]`); await onto(p, MAIL, 'away, ' + tap); await settle(p); expect(saved() === want, 'away, ' + tap + ': ' + saved());
        await p.goBack(); await onto(p, AWAY, 'Back'); await p.goBack(); await onto(p, OWN, 'Back again');
        // a changed answer: the other way on from there, and it replaces the last
        await p.click('[data-own="here"]'); await onto(p, ADDR, 'changed'); await settle(p); expect(saved() === want + ' {"own":"here","own_in":"Rbvale"}' && more.own === 'here' && !perr.length, 'changed: ' + saved() + perr.join(' | ')); await ctx.close();
        ({ ctx, p } = await go(CODES.one, { set: () => { ASKS(); Object.assign(more, { own: 'no', away: tap === 'skip' ? null : tap }); } })); await p.click('#seeMore'); await onto(p, tap === 'skip' ? AWAY : MAIL, 'a new visit, away ' + tap); await ctx.close();
      }

      // no suburb to ask about: Dunedin, and one Yes
      ({ ctx, p } = await open(URLR, { token: (fresh(), ASKS(), tx.suburb = null, tx.suburbs = [], TOK) })); await p.waitForSelector('#seeMore'); await p.click('#seeMore'); await onto(p, 'Do you own a home in Dunedin?', 'no suburb');
      expect((await btns(p)).join('|') === "Yes|I don't own a home in Dunedin", 'no suburb: ' + await btns(p)); await p.click('[data-own="here"]'); await onto(p, ADDR, 'no suburb, yes'); await settle(p); expect(saved() === '{"own":"here"}', 'no suburb: none sent: ' + saved()); await ctx.close();
      // the first suburb they chose, for a text about none
      ({ ctx, p } = await open(URLR, { token: (fresh(), ASKS(), tx.suburbs = ['Saint Rbclair', 'Rbvale'], TOK) })); await p.waitForSelector('#seeMore'); await p.click('#seeMore'); await onto(p, 'Do you own a home in Saint Rbclair?', 'their first suburb'); await ctx.close();
      // a name is only ever words on the page
      ({ ctx, p, perr } = await begin(CODES.one, () => { lands = '<img src=x onerror=alert(1)>"Rb'; })); expect((await btns(p))[0] === 'Yes, in <img src=x onerror=alert(1)>"Rb' && !(await p.$('#own img')) && !perr.length, 'a suburb\'s name is never markup'); await ctx.close();

      // a save that fails, or is slow: they go on all the same, it is said to nobody, and it goes again with the next
      ({ ctx, p, perr } = await begin(CODES.one, () => { moreFail = { ok: false, reason: 'error' }; })); await p.click('[data-own="here"]'); await onto(p, ADDR, 'not saved'); await settle(p); expect(await p.isHidden('#adErr') && more.own === null, 'own, not saved: nothing said');
      moreFail = false; await bad('Sample Street', STREET, true); await p.fill('#adIn', '12 Sample Street, Rbvale'); calls = []; await p.click('#adGo'); await onto(p, MAIL, 'saved with the next'); expect(saved() === '{"own":"here","own_in":"Rbvale","address":"12 Sample Street, Rbvale"}' && more.own === 'here', 'own, not saved: it goes with the address: ' + saved()); await ctx.close();
      ({ ctx, p, perr } = await begin(CODES.one, () => { moreFail = { ok: false, reason: 'error' }; })); await p.click('[data-own="no"]'); await onto(p, AWAY, 'not saved'); await p.click('[data-own="yes"]'); await onto(p, MAIL, 'neither saved'); await p.reload(); await p.waitForSelector('#mailForm'); expect(await view(p) === 'email' && !perr.length, 'neither saved: the email all the same, and a reload keeps it: ' + perr.join(' | '));
      await p.goBack(); await p.goBack(); await p.goBack(); await p.waitForSelector('#oneHome'); await p.click('#seeMore'); await onto(p, MAIL, 'neither saved: not asked again this visit'); await ctx.close();
      ({ ctx, p, perr } = await begin(CODES.one, () => { moreWait = 700; })); { await p.waitForSelector('[data-own]'); await p.waitForTimeout(520); const t0 = Date.now(); await p.tapNow('[data-own="here"]'); await onto(p, ADDR, 'slow'); expect(Date.now() - t0 < 600, 'a slow save is not waited for: ' + (Date.now() - t0)); }
      // the address waits for its own answer; skipped, or gone back from, meanwhile: the late answer moves nobody
      await p.fill('#adIn', '12 Sample Street, Rbvale'); await p.click('#adGo'); expect(await p.textContent('#adGo') === 'Saving…' && await p.isEnabled('#skip'), 'address, slow: said so, with Skip still there'); await p.goBack(); await onto(p, OWN, 'Back while it saves'); await p.waitForTimeout(1600);
      expect(await head(p) === OWN && saved() === '{"own":"here","own_in":"Rbvale"} {"address":"12 Sample Street, Rbvale"}' && !perr.length, 'address, slow: in order, and they stay where they went: ' + saved() + perr.join(' | ')); await ctx.close();

      // an answer not saved goes again with a skip, and with the email
      ({ ctx, p, perr } = await begin(CODES.one, () => { moreFail = { ok: false, reason: 'error' }; })); await p.click('[data-own="here"]'); await onto(p, ADDR, 'not saved'); await settle(p); moreFail = false; calls = []; await p.click('#skip'); await onto(p, MAIL, 'skipped after'); await settle(p);
      expect(saved() === '{"own":"here","own_in":"Rbvale"}' && more.own === 'here' && !perr.length, 'own, not saved: it goes with the skip: ' + saved()); await ctx.close();
      ({ ctx, p, perr } = await begin(CODES.one, () => { moreFail = { ok: false, reason: 'error' }; })); await p.click('[data-own="here"]'); await onto(p, ADDR, 'not saved'); await p.click('#skip'); await onto(p, MAIL, 'skipped, not saved'); await settle(p); moreFail = false; calls = [];
      await p.fill('#mailEm', 'rb-robin@example.com'); await p.click('#mailGo'); await p.waitForSelector('#mailAgain'); await settle(p); expect(saved() === '{"own":"here","own_in":"Rbvale"}' && more.own === 'here' && of('text_email').length === 1 && !perr.length, 'own, not saved: it goes with the email: ' + saved()); await ctx.close();
      // a double tap answers one question only, wherever its second tap lands on the next page
      for (const fun of [false, true]) for (const [first, h, w] of [['no', AWAY, 390], ['no', AWAY, 360], ['here', ADDR, 390]]) {
        ({ ctx, p, perr } = await begin(CODES.one, null, { fun, w })); await onto(p, OWN, 'own'); await p.waitForTimeout(520);
        const at = await p.locator(`[data-own="${first}"]`).boundingBox(), x = at.x + at.width / 2, y = at.y + at.height / 2; calls = []; await p.touchscreen.tap(x, y); await p.waitForTimeout(150); await p.touchscreen.tap(x, y); await p.waitForTimeout(400);
        expect(await head(p) === h && saved() === (first === 'no' ? '{"own":"no"}' : '{"own":"here","own_in":"Rbvale"}') && !perr.length, 'double tap, ' + (fun ? 'fun ' : '') + w + ', ' + first + ': ' + await head(p) + ' ' + saved());
        // and the next real tap is taken
        await p.click('#skip'); await onto(p, MAIL, 'double tap, then a skip'); await ctx.close();
      }
      // the same for "Use a different email": never sent again to the address they are changing
      ({ ctx, p, perr } = await begin(CODES.one, () => { more.own = 'no'; more.away = 'no'; })); await onto(p, MAIL, 'the email'); await p.fill('#mailEm', 'rb-wrong@example.com'); await p.click('#mailGo'); await p.waitForSelector('#mailOther'); calls = [];
      await p.tapNow('#mailOther'); await p.waitForSelector('#mailForm'); await p.tapNow('#mailGo'); await p.waitForTimeout(300); expect(!of('text_email').length && await p.isHidden('#mailErr') && await view(p) === 'email', 'double tap, a different email: nothing sent, nothing said'); await ctx.close();
      // a skip before the failure is known: tried again all the same, once
      ({ ctx, p, perr } = await begin(CODES.one, () => { moreFail = { ok: false, reason: 'error' }; moreWait = 900; })); await p.click('[data-own="here"]'); await onto(p, ADDR, 'slow, not saved'); await p.click('#skip'); await onto(p, MAIL, 'skipped first'); await p.waitForTimeout(700); moreFail = false; await p.waitForTimeout(1500);
      expect(more.own === 'here' && of('more').length === 2 && !of('more').some(c => !c.own) && !perr.length, 'a slow failure, skipped: it goes again: ' + saved()); await ctx.close();
      // back to the address once it is kept: said so, not an empty box
      ({ ctx, p, perr } = await begin(CODES.one)); await p.click('[data-own="here"]'); await p.waitForSelector('#adForm'); await p.fill('#adIn', '12 Sample Street, Rbvale'); await p.click('#adGo'); await onto(p, MAIL, 'kept'); await p.goBack(); await onto(p, ADDR, 'back to it');
      expect(!(await p.$('#adIn')) && /Thanks\. .+ has your address\./.test(await p.innerText('#own')) && await p.textContent('#skip') === 'Next' && !(await side(p)), 'address, kept: ' + await p.innerText('#own')); await p.click('#skip'); await onto(p, MAIL, 'and on'); expect(!perr.length, 'no page errors: ' + perr.join(' | ')); await ctx.close();

      // the appraisal line on the address page: the same one tap
      ({ ctx, p } = await begin(CODES.one)); await p.click('[data-own="here"]'); await p.waitForSelector('#invGo'); await p.click('#invGo'); await p.waitForFunction(() => /Thanks\. Rb will call you soon\./.test(document.querySelector('#own').textContent)); expect(saved() === '{"own":"here","own_in":"Rbvale"} {"call":true,"about":"appraisal"}' && await p.isVisible('#adForm'), 'the appraisal line there: ' + saved()); await ctx.close();
      // their lead gone: nowhere to keep an answer, so straight to the email; a proven email: straight to the report, also from a question's reload
      ({ ctx, p } = await begin(CODES.one, () => { more.off = true; })); await onto(p, MAIL, 'no lead left'); await ctx.close();
      ({ ctx, p } = await begin(CODES.one)); await p.click('[data-own="here"]'); await p.waitForSelector('#adForm'); wall = false; await p.reload(); await p.waitForSelector('.figs'); expect(await p.isVisible('.hero') && !(await p.$('#own')), 'proven on another device meanwhile: a reload opens the report'); await ctx.close();

      // ── old and new together ──
      // the new page on today's door or database: both answers are dropped, the address is kept as ever, and the flow reaches the email
      for (const tap of ['here', 'no']) { ({ ctx, p, perr } = await begin(CODES.one, () => { oldMore = true; more = { call: false, off: false, email: false }; })); await onto(p, OWN, 'an older door'); await p.click(`[data-own="${tap}"]`); await onto(p, tap === 'no' ? AWAY : ADDR, 'an older door, ' + tap);
        if (tap === 'here') { await p.fill('#adIn', '12 Sample Street, Rbvale'); await p.click('#adGo'); } else await p.click('[data-own="yes"]'); await onto(p, MAIL, 'an older door, the email'); await p.reload(); await p.waitForSelector('#mailForm'); expect(more.own === undefined && !perr.length, 'an older door: ' + perr.join(' | ')); await ctx.close(); }
      // today's page (main before this job) on the new door and database: "see more" is the email, and what they add to "more" is not noticed
      const was = require('child_process').execFileSync('git', ['show', 'cb072b7:sales-report/index.html'], { cwd: ROOT, encoding: 'utf8', maxBuffer: 1 << 26 }), MAIL_WAS = 'Where should we send your report?';   // (110) that page's own heading
      ({ ctx, p, perr } = await begin(CODES.one, () => {}, { page: was })); await onto(p, MAIL_WAS, 'today\'s page'); expect(!of('more').length && !perr.length, 'today\'s page on the new door: as it is: ' + perr.join(' | ')); await ctx.close();
      // (undo) that page put back while someone is on a question: a reload gives them a page of the text's own, and on from there as before
      for (const [tap, sel] of [[null, '[data-own]'], ['here', '#adForm'], ['no', '#skip']]) { const back = { set: () => ASKS() }; ({ ctx, p, perr } = await go(CODES.one, back)); await p.click('#seeMore'); await p.waitForSelector('[data-own]'); if (tap) { await p.click(`[data-own="${tap}"]`); await p.waitForSelector(sel); }
        back.page = was; await p.reload(); await p.waitForSelector('#own h1'); const v = await view(p); if (await p.$('#seeMore')) await p.click('#seeMore'); await onto(p, MAIL_WAS, 'the older page put back at ' + sel + ' (' + v + ')'); expect(!perr.length, 'the older page put back: ' + perr.join(' | ')); await ctx.close(); }
      fresh(); ASKS(); wall = false; Object.assign(more, { own: 'no', away: 'yes', consent: false, wants: false, timing: null }); ({ ctx, p, perr } = await open(URLR, { token: TOK, page: was })); await p.waitForSelector('#moreForm'); expect(await p.isVisible('#ad') && !perr.length, 'today\'s report on the new door: ' + perr.join(' | ')); await ctx.close();
    }

    // ── one text's link across the two addresses ──
    expect(LINK === HOST + '/sales-report/?s=', 'a text\'s link opens on the site the sign-up page is on: ' + LINK);
    const keeps = p => p.evaluate(() => localStorage.getItem('mreSalesReport'));
    // a text's link, then the short address, the front page's button and the panel's page: they know this device
    fresh(); ({ ctx, p, perr } = await open(LINK + CODES.first)); await p.waitForSelector('#own'); expect(new URL(p.url()).origin === HOST && await keeps(p) === TOK, 'the link opens on portal and is kept there');
    for (const from of ['https://dunnerstunner.co.nz/texts/?from=card', URLT + '?from=front']) { await p.goto(from); await p.waitForSelector('#toReport'); expect(/You've signed up on this device already/.test(await words(p)) && !(await p.$('#suForm')), 'signed up already, from ' + from); }
    await p.click('#toReport'); await p.waitForSelector('#own'); expect(await view(p) === 'on' && p.url().startsWith(URLR) && !sent().length && !perr.length, 'and "Open my link" opens their texts: ' + p.url() + perr.join(' | '));
    // a link sent before 078, to packages: it opens the same page there and is kept there; the other site is another site, so it offers the form, and the link in that text brings them to portal for good
    await p.goto('about:blank'); await p.evaluate(() => 0); await ctx.close(); fresh(); ({ ctx, p, perr } = await open(PACK + '/sales-report/?s=' + CODES.one)); await p.waitForSelector('#oneHome img');
    expect(/12 Sample Street/.test(await p.textContent('#oneHome')) && new URL(p.url()).origin === PACK && clean(p) && await keeps(p) === TOK, 'a link already sent to packages works as it did');
    await p.reload(); await p.waitForSelector('#oneHome'); await p.goto(PACK + '/sale-texts/'); await p.waitForSelector('#toReport'); await p.goto(URLT); await p.waitForSelector('#suForm'); expect(await keeps(p) === null, 'each address keeps its own');
    await p.goto(LINK + CODES.first); await p.waitForSelector('#own'); await p.goto(URLT); await p.waitForSelector('#toReport'); expect(await keeps(p) === TOK && !perr.length, 'and the next text\'s link settles it on portal: ' + perr.join(' | ')); await ctx.close();
    // the report page not on portal (yet, or put back): the portal's shell takes the text's link to packages with its code, and it opens
    fresh(); ({ ctx, p, perr } = await open('about:blank')); { const shell = read('404.html'); await ctx.route(HOST + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell })); }
    await p.goto(LINK + CODES.one); await p.waitForSelector('#oneHome img'); expect(new URL(p.url()).origin === PACK && clean(p) && of('text_open').length === 1 && of('text_open')[0].code === CODES.one && !perr.length, 'the shell passes a text\'s link on, its code with it: ' + p.url() + perr.join(' | ')); await ctx.close();

    // "Your texts are on"
    ({ ctx, p, perr } = await go(CODES.first)); t = (await p.innerText('#own')).replace(/\s+/g, ' ');
    expect(await view(p) === 'on' && /^Your texts are on, Robin Your Saturday Sales Summary comes at about 11am if there are new sales published in Rbvale or Saint Rbclair\. Each text opens one home, with its price\. Change suburbs Stop texts Would you like to see more\?/.test(t) && !/isn't on our list/.test(t) && !(await p.$('#forget')), 'texts on: ' + t);
    await p.click('#txChange'); await p.waitForSelector('#txSave'); expect((await picked(p)).join() === 'Rbvale,Saint Rbclair', 'change suburbs: theirs are chosen');
    await p.click('#txClear'); await p.click('#txSave'); expect(/at least one suburb/.test(await p.textContent('#txErr')) && !of('texts').length, 'change suburbs: at least one');
    await p.check('#txList input[value="Rbsub A"]'); await p.check('#txList input[value="Rbhill suburbs"]'); await p.click('#txSave'); await p.waitForFunction(() => /new sales published in Rbsub A or Rbhill suburbs\./.test(document.querySelector('#own').textContent));
    expect(of('texts')[0].suburbs.join() === 'Rbsub A,Rbhill suburbs' && of('texts')[0].mobile === '' && of('texts')[0].token === TOK, 'change suburbs: saved');
    await p.click('#txStop'); await p.waitForSelector('#txStart'); t = await p.innerText('#own'); expect(/Your texts are off, Robin\s+We won't text you about sales\./.test(t) && t.includes('For Rbsub A and Rbhill suburbs. ' + ASK.words) && await p.isVisible('#seeMore'), 'stopped: off, and how to turn them back on, with the consent words: ' + t);
    await shot(p, 'open_off_390'); await p.click('#txStart'); await p.waitForSelector('#txStop'); expect(of('texts').length === 3 && of('texts')[2].suburbs.join() === 'Rbsub A,Rbhill suburbs', 'and back on');
    await p.click('#txChange'); await p.click('#txCancel'); expect(await p.isVisible('#txStop') && of('texts').length === 3, 'cancel: nothing changed');
    // 131: the time. None offered by a door from before it (above); else five, 11am to start with, one tap each, and the line says the new one
    expect(!(await p.$('#txTimes')), '131: no times from an older door'); await ctx.close();
    ({ ctx, p, perr } = await go(CODES.first, { set: () => { tx.hours = [9, 11, 13, 15, 17]; tx.hour = 11; } }));
    { const now = () => p.$eval('#txTimes [aria-pressed="true"]', e => e.textContent), all = await p.$$eval('#txTimes button', x => x.map(e => e.textContent).join());
      expect(all === '9am,11am,1pm,3pm,5pm' && await now() === '11am' && !(await p.evaluate(() => document.documentElement.scrollWidth > innerWidth)), '131: five times, 11am chosen: ' + all);
      await shot(p, 'open_times_390'); await p.click('#txTimes [data-hour="17"]'); await p.waitForFunction(() => /comes at about 5pm if/.test(document.querySelector('#own').textContent));
      const c = of('texts'); expect(c.length === 1 && c[0].hour === '17' && !('suburbs' in c[0]) && !('mobile' in c[0]) && await now() === '5pm' && /Saved\./.test(await p.textContent('#own')) && await p.evaluate(() => document.activeElement.dataset.hour) === '17', '131: 5pm kept, and said: ' + JSON.stringify(c));
      await p.click('#txTimes [data-hour="15"]'); await p.waitForSelector('#own .err'); expect(await now() === '5pm' && !/Saved\./.test(await p.textContent('#own')), '131: one that could not be kept says so, and the time stays'); }
    await ctx.close(); ({ ctx, p, perr } = await go(CODES.one, { set: () => { tx.hours = [9, 11, 13, 15, 17]; tx.hour = 11; } })); await p.click('#txTime'); await p.waitForSelector('#txTimes'); expect(await view(p) === 'on' && !perr.length, '131: the home a text opens leads to the times: ' + perr.join(' | '));
    await ctx.close(); ({ ctx, p, perr } = await go(CODES.one, { set: () => { tx.hours = [9, 11, 13, 15, 17]; tx.hour = 11; tx.state = 'stopped'; } })); expect(!(await p.$('#txTime')), '131: not once stopped');
    await ctx.close(); ({ ctx, p, perr } = await go(CODES.first));
    // the free appraisal line: one tap, the same call
    await p.click('#invGo'); await p.waitForFunction(() => /Thanks\. Rb will call you soon\./.test(document.querySelector('#own').textContent)); expect(of('more').length === 1 && JSON.stringify(Object.assign({}, of('more')[0], { at: 0 })) === JSON.stringify({ at: 0, action: 'more', token: TOK, call: true, about: 'appraisal' }) && !(await p.$('#invGo')), 'the appraisal line: one tap, one call: ' + JSON.stringify(of('more')));
    expect(!perr.length, 'texts on: no page errors: ' + perr.join(' | ')); await ctx.close();
    // that ask finished since (the door says so on the next open): the line is back, and asking again asks again
    ({ ctx, p } = await go(CODES.first, { set: () => { more.call = true; } })); expect(!(await p.$('#invGo')), 'asked, and still with Tim: no button'); more.call = false; await p.reload(); await p.waitForSelector('#invGo'); await p.click('#invGo'); await p.waitForFunction(() => /will call you soon/.test(document.querySelector('#own').textContent)); expect(of('more').length === 1, 'the ask finished: the line is back, and one more tap asks again'); await ctx.close();
    for (const [n, set, want, no] of [['asked already', () => { more.call = true; }, /Thanks\. Rb will call you soon\./, '#invGo'], ['no lead left', () => { more.off = true; }, /Ask Rb for a free appraisal: call or text 021 000 0000, or email rb-agent@example\.com\./, '#invGo'],
      ['texts paused', () => { tx.on = false; }, /Your texts are paused, Robin\s+Texts are paused for everyone just now\. Yours for Rbvale and Saint Rbclair start again by themselves\./, '#txChange'],
      ['a number that stopped', () => { tx.state = 'stopped'; tx.number_stopped = true; }, /Your number asked us to stop texting it\. To turn your texts back on, call or text 021 000 0000/, '#txStart'],
      ['the home gone since', null, /Sorry, that home isn't on our list any more, so we can't show it\.\s+Your texts are on, Robin/, '#oneHome']]) {
      ({ ctx, p, perr } = await go(n === 'the home gone since' ? CODES.gone : CODES.first, { set })); t = await p.innerText('#own'); expect(want.test(t) && !(await p.$(no)) && await p.isVisible('#seeMore') && !perr.length, n + ': ' + t); await ctx.close();
    }

    // a device that keeps a link with no report behind it opens /sales-report/
    fresh(); ({ ctx, p, perr } = await open(URLR, { token: TOK })); await p.waitForSelector('#own');
    expect(await view(p) === 'on' && await alone(p) && await p.isVisible('#seeMore') && await p.isVisible('#forget') && !of('photos').length && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === TOK, 'a kept link, texts only: "Your texts are on", not an error and not the public page');
    await p.click('#seeMore'); await p.waitForSelector('#mailForm'); await p.goBack(); await p.waitForFunction(() => document.querySelector('#own').dataset.view === 'on'); await p.goForward(); await p.waitForSelector('#mailForm'); await p.reload(); await p.waitForSelector('#mailForm');
    wall = false; await p.reload(); await p.waitForSelector('.figs'); expect(!perr.length, 'and once the email is proven, a reload opens the report: ' + perr.join(' | ')); await ctx.close();
    fresh(); ({ ctx, p } = await open(URLR, { token: TOK })); await p.waitForSelector('#forget'); await p.click('#forget'); await p.waitForSelector('#wallForm'); expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null && await p.isVisible('.hero'), 'forget this link: the open page'); await ctx.close();
    // a device that already keeps someone's report link: a text's link shows its home and doesn't take that link away
    ({ ctx, p } = await go(CODES.one, { token: OTHER })); expect(await p.evaluate(() => localStorage.getItem('mreSalesReport')) === OTHER && of('photos')[0].token === TOK, 'a report link already kept is not replaced by one with no report');
    await p.goto('about:blank'); await p.goto(URLR); await p.waitForSelector('.figs'); expect(/Hi Otherby/.test(await words(p)), 'and it still opens its own report'); await ctx.close();
    // busy for a moment, no signal, a code that isn't live
    fresh(); busyOnce = true; ({ ctx, p } = await open(URLR + '?s=' + CODES.one)); await p.waitForSelector('#oneHome'); expect(of('text_open').length === 2, 'busy for a moment: tried once more by itself'); await ctx.close();
    fresh(); busyOnce = 2; ({ ctx, p } = await open(URLR + '?s=' + CODES.one)); await p.waitForSelector('#main .err'); expect(/busy for a moment/.test(await words(p)) && clean(p) && await p.evaluate(() => localStorage.getItem('mreSalesReport')) === null, 'still busy: said so'); await p.click('#main button'); await p.waitForSelector('#oneHome'); await ctx.close();
    fresh(); ({ ctx, p } = await open(URLR + '?s=Rb_code-0009', { token: TOK })); await p.waitForSelector('#own'); expect(await view(p) === 'on', 'an old text\'s link on a device with a link: that link\'s own page'); await ctx.close();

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
      if (w !== 360) { await p.fill('#txMo', '029 9999 0001'); await p.click('#suGo'); await p.waitForSelector('#suDone a'); lc = await lowContrast(p, 'body'); expect(!lc.length, 'check your phone, page ' + n + ': readable, Tim\'s phone link too: ' + lc.join(' | '));
        if (lk === 'fun') expect(await p.evaluate(() => getComputedStyle(document.querySelector('#suDone a')).color === getComputedStyle(document.querySelector('#suDone h1')).color), 'check your phone, page ' + n + ': the phone link is the dark ink'); if (w === 390) await shot(p, 'page_sent_' + n); }
      expect(!perr.length, 'page ' + n + ': no page errors: ' + perr.join(' | ')); await ctx.close();
      fresh(); ({ ctx, p, perr } = await open(URLR + '#rbvale', { w, scheme, fun: lk === 'fun' })); await p.waitForSelector('#txPanel #suForm'); await p.evaluate(() => document.fonts.ready);
      expect(!(await side(p)), 'panel ' + n + ': no sideways scroll'); lc = await lowContrast(p, '#txPanel'); expect(!lc.length, 'panel ' + n + ': readable: ' + lc.join(' | '));
      if (w !== 360) await p.locator('#wallBand').screenshot({ path: 'text_signup_panel_' + n + '.png' });
      if (w === 390) { await fill(p, 'Robin', 'Rbtest', '029 9999 0001'); await p.click('#suGo'); await p.waitForSelector('#suDone a'); lc = await lowContrast(p, '#txPanel'); expect(!lc.length, 'check your phone, panel ' + n + ': readable: ' + lc.join(' | ')); }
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
