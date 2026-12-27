// (112, onboarding/SMALL-BUNDLE-PLAN.md) "Save my contact" on the sales report, clicked through on the built page (sales-report/index.html) against a
// pretend door. Where the box sits (under the headline figures, above the texts), what it says and where it points; the one line it becomes, with help
// for the phone in hand; remembered on this phone; again beside his photo; suburbs, readers from Tim's emails, and never on the open page before the
// form; nothing at all from a database before 112; no sideways scroll, both looks, light and dark. The file itself is contact-card-fn.test.js's.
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
  const tap = async (p, s) => { await p.click(s); await p.waitForSelector('.sv-how'); };
  try {
    // ── under the headline figures, above the texts ──
    let { ctx, p } = await open(); await p.waitForSelector('#svBox'); let t = await text(p, '#svBox');
    expect(t === 'Rb Agent Real Estate Agent Rb Real Estate Save my contact Adds my mobile, email, WhatsApp and office to your contacts in one go, so you know who\'s calling.', 'the box: ' + t);
    expect(await p.getAttribute('#svGo', 'href') === CARD && await p.getAttribute('#svGo2', 'href') === CARD, 'where it points: ' + await p.getAttribute('#svGo', 'href'));
    out.order = await p.evaluate(() => ['.figs', '#svBox', '#txBox', '#subList', '#svGo2'].map(s => document.querySelector(s)).every((e, i, a) => e && (!i || a[i - 1].compareDocumentPosition(e) & 4))); expect(out.order, 'the figures, the box, the texts, the suburbs, then beside his photo');
    out.size = await p.evaluate(() => ['#svGo', '#svGo2'].map(s => Math.round(document.querySelector(s).getBoundingClientRect().height))); expect(out.size.every(h => h >= 44), 'big enough to tap: ' + out.size); expect(!(await side(p)), 'no sideways scroll'); await shot(p, 'box-light', '.figs');
    // ── tapped: the file is asked for once, the page stays, one line with help for this phone ──
    await tap(p, '#svGo'); t = await text(p, '#svCard'); expect(asked.length === 1 && asked[0] === CARD && !(await p.$('#svBox')) && t === 'When my card opens, scroll to the foot of it and tap Create New Contact. Need my details again? Save my contact', 'after a tap, on an iPhone: ' + t + ' ' + asked.length);
    expect(await p.evaluate(() => document.activeElement.id) === 'svGo' && !(await side(p)) && calls.every(c => ['open', 'report', 'photos'].includes(c.action)), 'the focus stays on it, and nobody is told'); await shot(p, 'tapped-light', '.figs');
    await p.selectOption('#pick', 'rbvale'); await p.waitForSelector('#tiles .tile'); expect(/^When my card opens/.test(await text(p, '#svCard')), 'and it stays so on a suburb');
    await p.reload(); await p.waitForSelector('#tiles .tile'); t = await text(p, '#svCard'); expect(t === 'Need my details again? Save my contact' && !(await p.$('.sv-how')), 'remembered on this phone: ' + t); await ctx.close();
    // ── beside his photo, on each kind of phone ──
    for (const [ua, says] of [['android', 'If my card doesn\'t open by itself, open the file your phone just downloaded, then tap Save.'], ['facebook', 'If nothing opened, open this page in your phone\'s own browser (it\'s in this app\'s menu) and tap it there.'], ['computer', 'Open the file that just downloaded to add me to your contacts.']]) {
      ({ ctx, p } = await open({ ua, w: ua === 'computer' ? 1280 : 390, at: '?r=x#r=' + 'M'.repeat(43) })); await p.waitForSelector('#svBox'); await tap(p, '#svGo2'); expect(await text(p, '#svFoot') === 'Save my contact ' + says && await text(p, '#svCard') === 'Need my details again? Save my contact', ua + ': ' + await text(p, '#svFoot')); expect(!(await side(p)), ua + ': no sideways scroll'); if (ua === 'android') await shot(p, 'foot-light', '#aboutMe'); await ctx.close(); }
    // ── a reader from Tim's emails has it; the open page before the form doesn't ──
    ({ ctx, p } = await open({ at: '?from=email' })); await p.waitForSelector('#svBox'); expect(!!(await p.$('#nextP')) && !!(await p.$('#svGo2')), 'a reader from his emails has it'); await ctx.close();
    ({ ctx, p } = await open({ at: '?from=print-letters' })); await p.waitForSelector('#wallForm'); expect(!(await p.$('#svGo, #svGo2, #svBox')) && calls.some(c => c.from === 'print-letters'), 'not before the form, and the link\'s tag still goes to the door'); await ctx.close();
    // ── what is off isn't promised; from before 112 there is no box ──
    C = contact({ phone: '', photo_path: null, card: { role: '', company: 'Rb Real Estate', office: false, whatsapp: false } }); ({ ctx, p } = await open()); await p.waitForSelector('#svBox'); t = await text(p, '#svBox'); expect(t === 'Rb Agent Rb Real Estate Save my contact Adds my email to your contacts in one go.' && !(await p.$('#svBox img')), 'only what is on: ' + t); await ctx.close();
    for (const card of [undefined, null]) { C = contact({ card }); ({ ctx, p } = await open()); await p.waitForSelector('#txBox'); expect(!(await p.$('#svGo, #svGo2, #svBox')) && !(await text(p, '#svFoot')), 'no card, no box'); await ctx.close(); } C = contact();
    // ── the other looks, and a narrow phone ──
    for (const [scheme, look, w] of [['dark', '', 390], ['light', 'fun', 390], ['light', '', 320]]) { ({ ctx, p } = await open({ scheme, look, w })); await p.waitForSelector('#svBox'); expect((await p.evaluate(() => document.documentElement.dataset.look || '')) === (look || 'elegant') || !look, 'the look is on'); expect(!(await side(p)), [scheme, look, w] + ': no sideways scroll'); if (w === 390) { await shot(p, 'box-' + (look || scheme), '.figs'); await tap(p, '#svGo'); await shot(p, 'tapped-' + (look || scheme), '.figs'); } await ctx.close(); }
  } catch (e) { errs.push('crashed: ' + (e && e.stack || e)); }
  expect(!perr.length, 'page errors: ' + perr.join(' | ')); await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})();
