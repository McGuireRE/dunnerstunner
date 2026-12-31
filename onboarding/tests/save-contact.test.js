// (112, onboarding/SMALL-BUNDLE-PLAN.md; the bar, 30 Dec 2026) Tim's contact details on the sales report, clicked through on the built page
// (sales-report/index.html) against a pretend door. The bar along the foot (onboarding/src/contact-bar.js): in view at the top, half way and the very
// foot, never under the suburb's figures; what it says on a phone and a computer and where each part points; a tap on Save adds one line of help and
// takes nothing away; it covers nothing at the end of the page; gone while someone types on a phone, on paper, and from a text's own pages; "Save my
// contact" again beside his photo; no Save from a database before 112; no sideways scroll, both looks, light and dark. The file itself is
// contact-card-fn.test.js's, and the area reports' bar is area-report-page.test.js's.
// SC_SHOTS=<folder> keeps pictures. Made-up people; nothing is sent.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), PK = 'https://packages.dunnerstunner.co.nz', URL0 = PK + '/sales-report/', SHOTS = process.env.SC_SHOTS;
const page0 = fs.readFileSync(path.join(ROOT, 'sales-report', 'index.html'), 'utf8'), SB = (/fn: '(https:\/\/[^/']+)\/functions/.exec(page0) || [])[1], CARD = SB + '/functions/v1/contact-card/rb-agent.vcf';
const errs = [], out = {}; const expect = (ok, m) => { if (!ok) errs.push(m); };
const FACE = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 72 72"><rect width="72" height="72" fill="#c9c2b8"/><circle cx="36" cy="28" r="13" fill="#8a8178"/><path d="M12 72a24 24 0 0 1 48 0" fill="#8a8178"/></svg>';
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), day = n => new Date(Date.parse(today + 'T12:00:00Z') - n * 864e5).toISOString().slice(0, 10);
const rows = []; for (const [sub, n] of [['Rbvale', 9], ['Rbhill', 5]]) for (let i = 0; i < n; i++) rows.push([`00000000-0000-4000-8000-${String(rows.length + 1).padStart(12, '0')}`, `${i + 1} ${sub} Street`, sub, day(3 + i * 9), 500000 + i * 21000, 3, 110, 500, 20, 0]);
const ASK_T = { heading: 'Know what\'s sold near you', line: 'A short text when a sale is published.', button: 'Text me about sales near me', words: 'By tapping, you agree to texts.', call_words: 'We\'ll text you to confirm.' };
const contact = o => Object.assign({ name: 'Rb Agent', licence: 'Licensed REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', photo_path: 'profile/rb-1.jpg', about: { heading: 'A bit about me', body: 'I have sold homes in Rbvale for years.' }, card: { role: 'Real Estate Agent', company: 'Rb Real Estate', office: true, whatsapp: true } }, o);
const UA = { iphone: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1', android: 'Mozilla/5.0 (Linux; Android 15; SM-S921B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
  facebook: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 [FBAN/FBIOS;FBAV/490.0]', computer: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36' };
let C = contact(), asked = [], calls = [];
const door = b => { calls.push(b); const base = { ok: true, from: day(365), to: today, groups: [], look: { header: null, review: null, contact: C }, texts: { on: true, ask: ASK_T, signup: true, state: 'none' }, stamp: Date.now() + '.' + 'e'.repeat(32) };
  if (b.action === 'open') return Object.assign(base, { homes: rows.length, median: 560000, days: 20, suburbs: { Rbvale: 9, Rbhill: 5 } }, b.from === 'email' ? { reader: true, rows } : {});
  if (b.action === 'report') return Object.assign(base, { first_name: 'Robin', rows, consent_ask: { button: 'Yes', note: 'Once a month.' }, more: { wants: false, consent: false, email: true, address: false, timing: null, call: false, off: false } });
  return { ok: true, photos: {} }; };
(async () => {
  const b = await chromium.launch(), perr = [];
  const open = async (o = {}) => {
    const w = o.w || 390, ctx = await b.newContext({ viewport: { width: w, height: 844 }, userAgent: UA[o.ua || 'iphone'], colorScheme: o.scheme || 'light', hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(9000);
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(URL0 + '**', r => r.fulfill({ contentType: 'text/html', body: page0 }));
    await ctx.route(SB + '/storage/**', r => r.fulfill({ contentType: 'image/svg+xml', body: FACE }));
    await ctx.route(SB + '/functions/v1/contact-card/**', r => { asked.push(r.request().url()); return r.fulfill({ contentType: 'text/vcard; charset=utf-8', headers: { 'Content-Disposition': 'inline; filename="Rb Agent.vcf"' }, body: 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Rb Agent\r\nEND:VCARD\r\n' }); });
    await ctx.route(SB + '/functions/v1/sales-report', r => { const h = { 'Access-Control-Allow-Origin': PK, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      return r.request().method() === 'OPTIONS' ? r.fulfill({ status: 200, headers: h, body: 'ok' }) : r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(door(JSON.parse(r.request().postData() || '{}'))) }); });
    const p = await ctx.newPage(); p.on('pageerror', e => perr.push(String(e))); p.on('console', m => { if (m.type() === 'error' && !/404|Failed to load/.test(m.text())) perr.push(m.text()); });
    if (o.look) await ctx.addInitScript(l => { try { localStorage.setItem('ds-look', l); } catch (e) { } }, o.look);
    await p.goto(URL0 + (o.at || '#r=' + 'M'.repeat(43))); return { ctx, p }; };
  const text = (p, s) => p.evaluate(s => { const e = document.querySelector(s); return e ? e.innerText.replace(/\s+/g, ' ').trim() : ''; }, s), side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > innerWidth);
  const shot = async (p, n, sel) => { if (!SHOTS) return; fs.mkdirSync(SHOTS, { recursive: true }); await p.evaluate(s => { const e = document.querySelector(s); scrollTo(0, e.getBoundingClientRect().top + scrollY - 90); }, sel); await p.waitForTimeout(500); await p.screenshot({ path: path.join(SHOTS, n + '.png') }); };
  const tap = async (p, s) => { await p.click(s); await p.waitForFunction(q => { const h = document.querySelector(q === '#cbarGo' ? '#cbarHow' : '#svHow'); return h && h.innerText.trim(); }, s); };
  const to = (p, y) => p.evaluate(y => { document.documentElement.style.scrollBehavior = 'auto'; scrollTo(0, y === 'end' ? document.documentElement.scrollHeight : y === 'mid' ? document.documentElement.scrollHeight / 2 : 0); }, y);
  // the whole bar on the screen, along its foot, on top of whatever is behind it
  const inView = p => p.evaluate(() => { const b = document.querySelector('#cbar'); if (!b) return 'no bar'; const r = b.getBoundingClientRect(), e = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2); return r.height > 40 && Math.abs(r.bottom - innerHeight) < 2 && r.width >= document.documentElement.clientWidth - 1 && b.contains(e); });
  const shown = p => p.evaluate(() => { const b = document.querySelector('#cbar'); return !!b && getComputedStyle(b).display !== 'none' && b.offsetHeight > 0; });
  const PHONE = 'Rb Agent 021 000 0000 Call Save', HOW = 'When my card opens, scroll to the foot of it and tap Create New Contact.';
  try {
    // ── a phone: in view all the way down, and not under the figures ──
    let { ctx, p } = await open(); await p.waitForSelector('#subList'); let t = await text(p, '#cbar'); expect(t === PHONE, 'the bar on a phone: ' + t);
    for (const y of ['top', 'mid', 'end']) { await to(p, y); await p.waitForTimeout(80); const v = await inView(p); expect(v === true, 'in view at the ' + y + ': ' + v); }
    out.end = await p.evaluate(() => Math.round(document.querySelector('footer').getBoundingClientRect().bottom - document.querySelector('#cbar').getBoundingClientRect().top)); expect(Math.abs(out.end) <= 1, 'the page ends where the bar starts: ' + out.end);
    expect(await p.getAttribute('#cbarGo', 'href') === CARD && await p.getAttribute('#svGo2', 'href') === CARD, 'where Save points: ' + await p.getAttribute('#cbarGo', 'href'));
    expect(await p.evaluate(() => [...document.querySelectorAll('#cbar a')].filter(a => a.offsetHeight).every(a => /^tel:0210000000$/.test(a.getAttribute('href')) || a.id === 'cbarGo')), 'the number and Call ring him');
    expect(await p.evaluate(() => !document.querySelector('main').innerText.includes('Rb Agent') && !document.querySelector('main [href*="contact-card"]')), 'nothing of his among the figures');
    out.size = await p.evaluate(() => ['.cbar-b.cbar-n', '#cbarGo', '#svGo2'].map(s => Math.round(document.querySelector(s).getBoundingClientRect().height))); expect(out.size.every(h => h >= 44), 'big enough to tap: ' + out.size); expect(!(await side(p)), 'no sideways scroll'); await shot(p, 'bar-light', '.figs');
    // ── tapped: the file is asked for once, the page stays, help for this phone, and everything still there ──
    await tap(p, '#cbarGo'); t = await text(p, '#cbar'); expect(asked.length === 1 && asked[0] === CARD && t === HOW + ' Close ' + PHONE && await inView(p) === true, 'after a tap: ' + t + ' ' + asked.length);
    expect(await p.evaluate(() => document.activeElement.id) === 'cbarGo' && !(await side(p)) && calls.every(c => ['open', 'report', 'photos'].includes(c.action)), 'the focus stays on it, and nobody is told'); await shot(p, 'tapped-light', '.figs');
    await p.click('#cbarX'); expect(await text(p, '#cbar') === PHONE && await p.evaluate(() => document.activeElement.id) === 'cbarGo', 'the help closes, the bar stays');
    await p.selectOption('#pick', 'rbvale'); await p.waitForSelector('#tiles .tile'); expect(await text(p, '#cbar') === PHONE && await inView(p) === true, 'the same on a suburb');
    await p.reload(); await p.waitForSelector('#tiles .tile'); expect(await text(p, '#cbar') === PHONE, 'and on the next visit'); await ctx.close();
    // ── a computer: his company, number and email in words ──
    ({ ctx, p } = await open({ ua: 'computer', w: 1280 })); await p.waitForSelector('#subList'); t = await text(p, '#cbar'); expect(t === 'Rb Agent Rb Real Estate 021 000 0000 rb-agent@example.com Save my contact', 'the bar on a computer: ' + t);
    expect(await p.evaluate(() => !!document.querySelector('#cbar a[href="mailto:rb-agent@example.com"]')) && await inView(p) === true && !(await side(p)), 'his email, in view'); await shot(p, 'bar-computer', '.figs'); await ctx.close();
    for (const w of [701, 768, 841]) { ({ ctx, p } = await open({ ua: 'computer', w })); await p.waitForSelector('#cbarGo'); expect(!(await side(p)) && await p.evaluate(() => { const r = document.querySelector('#cbarGo').getBoundingClientRect(); return r.right <= innerWidth && document.querySelector('#cbar').offsetHeight < 70; }), w + ' px: one line, all on the screen'); await ctx.close(); }
    // ── beside his photo, on each kind of phone ──
    for (const [ua, says] of [['android', 'If my card doesn\'t open by itself, open the file your phone just downloaded, then tap Save.'], ['facebook', 'If nothing opened, open this page in your phone\'s own browser (it\'s in this app\'s menu) and tap it there.'], ['computer', 'Open the file that just downloaded to add me to your contacts.']]) {
      ({ ctx, p } = await open({ ua, w: ua === 'computer' ? 1280 : 390, at: '?r=x#r=' + 'M'.repeat(43) })); await p.waitForSelector('#svGo2'); await tap(p, '#svGo2'); expect(await text(p, '#svFoot') === 'Save my contact ' + says && !(await text(p, '#cbarHow')), ua + ': ' + await text(p, '#svFoot')); expect(!(await side(p)), ua + ': no sideways scroll'); if (ua === 'android') await shot(p, 'foot-light', '#aboutMe'); await ctx.close(); }
    // ── a reader from Tim's emails has it, and so does the open page before the form, where it makes way for typing ──
    ({ ctx, p } = await open({ at: '?from=email' })); await p.waitForSelector('#nextP'); expect(await inView(p) === true && !!(await p.$('#svGo2')), 'a reader from his emails has it'); await ctx.close();
    ({ ctx, p } = await open({ at: '?from=print-letters' })); await p.waitForSelector('#wallForm'); expect(await inView(p) === true && calls.some(c => c.from === 'print-letters'), 'before the form too, and the link\'s tag still goes to the door');
    await p.focus('#fn'); await p.waitForTimeout(50); expect(!(await shown(p)), 'out of the way while they type'); await p.evaluate(() => document.activeElement.blur()); await p.waitForTimeout(900); expect(await shown(p), 'and back after');   // a moment later, so a tap is never lost under it: contact-bar-tap.test.js
    await p.emulateMedia({ media: 'print' }); expect(!(await shown(p)), 'not on paper'); await p.emulateMedia({ media: null });
    await p.evaluate(() => document.body.classList.add('early')); await p.waitForTimeout(80); expect(!(await shown(p)) && await p.evaluate(() => !parseFloat(getComputedStyle(document.body).paddingBottom)), 'not on a text\'s own pages, and no gap left'); await ctx.close();
    // ── what is off isn't shown; from before 112 there is no Save ──
    C = contact({ phone: '', photo_path: null }); ({ ctx, p } = await open()); await p.waitForSelector('#cbar'); t = await text(p, '#cbar'); expect(t === 'Rb Agent Rb Real Estate Email Save' && !(await p.$('#cbar img')), 'only what is on: ' + t); await ctx.close();
    for (const card of [undefined, null]) { C = contact({ card }); ({ ctx, p } = await open()); await p.waitForSelector('#txBox'); t = await text(p, '#cbar'); expect(t === 'Rb Agent 021 000 0000 Call' && !(await p.$('#cbarGo, #svGo2')), 'no card, no Save: ' + t); await ctx.close(); }
    C = contact({ name: '<img src=x onerror=alert(1)>' }); ({ ctx, p } = await open()); await p.waitForSelector('#cbar'); expect(await p.evaluate(() => document.querySelector('.cbar-who b').children.length === 0), 'a name is only ever words'); await ctx.close(); C = contact();
    // ── the other looks, and a narrow phone ──
    for (const [scheme, look, w] of [['dark', '', 390], ['light', 'fun', 390], ['light', 'fun', 320], ['light', '', 320]]) { ({ ctx, p } = await open({ scheme, look, w })); await p.waitForSelector('#cbarGo'); expect((await p.evaluate(() => document.documentElement.dataset.look || '')) === (look || 'elegant') || !look, 'the look is on'); expect(!(await side(p)) && await p.evaluate(() => document.querySelector('#cbar').offsetHeight < 70 && document.querySelector('#cbarGo').getBoundingClientRect().right <= innerWidth), [scheme, look, w] + ': one line, no sideways scroll'); if (w === 390) { await shot(p, 'bar-' + (look || scheme), '.figs'); await tap(p, '#cbarGo'); await shot(p, 'tapped-' + (look || scheme), '.figs'); } await ctx.close(); }
  } catch (e) { errs.push('crashed: ' + (e && e.stack || e)); }
  expect(!perr.length, 'page errors: ' + perr.join(' | ')); await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})();
