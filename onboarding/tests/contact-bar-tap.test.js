// (31 Dec 2026) The contact bar never takes a tap meant for something else. On a phone the bar (onboarding/src/contact-bar.js) steps aside while someone
// types. It used to come back the instant the box was left, over whatever sat at the foot of the screen, so a tap there straight after typing was lost:
// "See the full report" did nothing. Here, on the built sales report (sales-report/index.html) against a pretend door, before the form and on the report itself,
// each box is typed in, then each thing that can be tapped is put at the foot of the screen, just above the edge, and pressed: with a finger and with a
// mouse, quickly and slowly, at 320 and 390 px. Every press has to reach it. Then the bar comes back by itself. The area reports have no box to type
// in, so there the bar never moves; that is checked too, and that the sale texts page has no bar. Made-up people; nothing is sent.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), PK = 'https://packages.dunnerstunner.co.nz', URL0 = PK + '/sales-report/', page0 = fs.readFileSync(path.join(ROOT, 'sales-report', 'index.html'), 'utf8'), SB = (/fn: '(https:\/\/[^/']+)\/functions/.exec(page0) || [])[1];
const errs = [], out = { presses: 0 }; const expect = (ok, m) => { if (!ok) errs.push(m); };
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), day = n => new Date(Date.parse(today + 'T12:00:00Z') - n * 864e5).toISOString().slice(0, 10);
const rows = []; for (const [sub, n] of [['Rbvale', 9], ['Rbhill', 5]]) for (let i = 0; i < n; i++) rows.push([`00000000-0000-4000-8000-${String(rows.length + 1).padStart(12, '0')}`, `${i + 1} ${sub} Street`, sub, day(3 + i * 9), 500000 + i * 21000, 3, 110, 500, 20, 0]);
const C = { name: 'Rb Agent', licence: 'Licensed REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', about: { heading: 'A bit about me', body: 'I have sold homes in Rbvale for years.' }, card: { role: 'Real Estate Agent', company: 'Rb Real Estate', office: true, whatsapp: true } };
const ASK_T = { heading: 'Know what\'s sold near you', line: 'A short text when a sale is published.', button: 'Text me about sales near me', words: 'By tapping, you agree to texts.', call_words: 'We\'ll text you to confirm.' };
const door = b => { const base = { ok: true, from: day(365), to: today, groups: [], look: { header: null, review: null, contact: C }, texts: { on: true, ask: ASK_T, signup: true, state: 'none' }, stamp: Date.now() + '.' + 'e'.repeat(32) };
  if (b.action === 'open') return Object.assign(base, { homes: rows.length, median: 560000, days: 20, suburbs: { Rbvale: 9, Rbhill: 5 } });
  if (b.action === 'report') return Object.assign(base, { first_name: 'Robin', rows, consent_ask: { button: 'Yes', note: 'Once a month.' }, more: { wants: false, consent: false, email: true, address: false, timing: null, call: false, off: false } });
  return { ok: true, photos: {} }; };
const BOX = 'textarea, input:not([type="checkbox"]):not([type="radio"]):not([type="button"]):not([type="submit"])', TAP = 'button, a[href], summary, label, select, input[type="checkbox"], input[type="radio"]';
(async () => {
  const b = await chromium.launch(), perr = [];
  const open = async (w, at) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 700 }, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(9000);
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' })); await ctx.route(URL0 + '**', r => r.fulfill({ contentType: 'text/html', body: page0 }));
    await ctx.route(SB + '/functions/v1/sales-report', r => { const h = { 'Access-Control-Allow-Origin': PK, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      return r.request().method() === 'OPTIONS' ? r.fulfill({ status: 200, headers: h, body: 'ok' }) : r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(door(JSON.parse(r.request().postData() || '{}'))) }); });
    const p = await ctx.newPage(); p.on('pageerror', e => perr.push(String(e))); await p.goto(URL0 + at); await p.waitForSelector('#cbar'); return { ctx, p, cdp: await ctx.newCDPSession(p) }; };
  const shown = p => p.evaluate(() => { const e = document.querySelector('#cbar'); return !!e && getComputedStyle(e).display !== 'none' && e.offsetHeight > 0; });
  const press = async (o, how, x, y, ms) => {
    if (how === 'mouse') { await o.p.mouse.move(x, y); await o.p.mouse.down(); await o.p.waitForTimeout(ms); await o.p.mouse.up(); }
    else { await o.cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] }); await o.p.waitForTimeout(ms); await o.cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); }
    await o.p.waitForTimeout(40); };
  // every box, then every thing to tap at the foot. The press is only watched for: nothing on the page acts on it, so the page stays as it is
  const audit = async (o, tag, how, ms) => {
    const { p } = o; await p.evaluate(([B, T]) => { document.documentElement.style.scrollBehavior = 'auto'; const s = document.createElement('style'); s.textContent = 'body::after{content:"";display:block;height:900px}'; document.head.appendChild(s);
      const see = e => e.getClientRects().length && !e.disabled && e.getBoundingClientRect().height > 8 && e.getBoundingClientRect().left >= 0 && getComputedStyle(e).visibility !== 'hidden';
      window.__see = () => ({ box: [...document.querySelectorAll(B)].filter(e => see(e) && e.tabIndex >= 0), tap: [...document.querySelectorAll(T)].filter(e => see(e) && !e.closest('#cbar')) });
      window.__hit = null; addEventListener('click', e => { window.__hit = e.target; e.preventDefault(); e.stopImmediatePropagation(); }, true); addEventListener('mousedown', e => { if (e.target.closest('select')) e.preventDefault(); }, true); }, [BOX, TAP]);
    const n = await p.evaluate(() => { const s = window.__see(); window.__b = s.box; window.__t = s.tap; return [s.box.length, s.tap.length]; }); expect(n[0] > 0 && n[1] > 3, tag + ': boxes and things to tap: ' + n);
    const seen = new Set();
    for (let i = 0; i < n[1]; i++) {
      const at = await p.evaluate(([i, j]) => { document.activeElement.blur(); const e = window.__t[i], b = window.__b[j]; const kind = e.tagName + '.' + e.className + '#' + (e.id || ''); const r0 = e.getBoundingClientRect(); return { kind, fits: r0.height < 400 && !!b }; }, [i, i % n[0]]);
      const k = at.kind.replace(/#$/, ''); if (!at.fits || seen.has(k)) continue; seen.add(k);
      const box = await p.evaluate(([i, j]) => { const e = window.__t[i], bx = window.__b[j]; bx.focus({ preventScroll: true }); const r = e.getBoundingClientRect(); scrollBy(0, r.bottom - innerHeight + 8); const q = e.getClientRects()[0], x = q.left + Math.min(q.width / 2, 60), y = q.top + q.height / 2, top = document.elementFromPoint(x, y); window.__hit = null; window.__top = top; return { x, y, focus: document.activeElement === bx, on: !!top && (e.contains(top) || top.contains(e)), low: innerHeight - y }; }, [i, i % n[0]]);
      if (!box.focus || !box.on || box.low < 0 || box.low > 90) { (out.passed_over = out.passed_over || {})[k + (box.focus ? '' : ' focus') + (box.on ? '' : ' covered') + ' ' + Math.round(box.low)] = 1; continue; }
      expect(!(await shown(p)), tag + ': the bar is away while they type');
      await press(o, how, box.x, box.y, ms); out.presses++;
      const got = await p.evaluate(i => { const e = window.__t[i], h = window.__hit; return !!h && (e.contains(h) || h === window.__top || (e.tagName === 'SELECT' && document.activeElement === e)) && !h.closest('#cbar'); }, i);
      expect(got, tag + ', ' + how + ' ' + ms + ' ms: a press on ' + k + ' at the foot, straight after typing, is lost'); }
    out[tag + ' ' + how + ' ' + ms] = seen.size;
    await p.evaluate(() => document.activeElement.blur()); await p.waitForFunction(() => getComputedStyle(document.querySelector('#cbar')).display !== 'none'); };
  try {
    for (const w of [320, 390]) for (const [how, ms] of [['finger', 60], ['finger', 600], ['mouse', 80], ['mouse', 600]]) {
      let o = await open(w, '?from=print-letters'); await o.p.waitForSelector('#wallGo'); await audit(o, w + ' before the form', how, ms); await o.ctx.close();
      o = await open(w, '#r=' + 'M'.repeat(43)); await o.p.waitForSelector('#txBox'); await o.p.waitForSelector('#subList'); await audit(o, w + ' the report', how, ms); await o.ctx.close(); }
    // ── the real thing: the form filled in, the button at the foot, one tap opens the report ──
    for (const w of [320, 390]) for (const low of [6, 20, 40, 60, 90]) for (const how of ['finger', 'mouse']) {
      const o = await open(w, '?from=print-letters'), p = o.p; await p.waitForSelector('#wallGo'); await p.fill('#fn', 'Robin'); await p.fill('#ln', 'Rbson'); await p.fill('#em', 'rb-robin@example.com');
      const at = await p.evaluate(low => { document.documentElement.style.scrollBehavior = 'auto'; const e = document.querySelector('#wallGo'); scrollBy(0, e.getBoundingClientRect().bottom - innerHeight + low); const r = e.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2, f: document.activeElement.id }; }, low);
      expect(at.f === 'em', 'still in the last box: ' + at.f); await press(o, how, at.x, at.y, 80); await p.waitForTimeout(100);
      const said = await p.evaluate(() => { const g = document.querySelector('#wallGo'); return g ? g.textContent + (g.disabled ? ' (sending)' : '') : 'opened'; });
      expect(said === 'opened' || /\(sending\)$/.test(said), w + ' px, ' + low + ' from the foot, ' + how + ': one tap sends the form: ' + said); await o.ctx.close(); }
    // ── from box to box it stays away; left for good, it is back ──
    { const o = await open(390, '?from=print-letters'), p = o.p; await p.waitForSelector('#fn'); await p.focus('#fn'); await p.waitForTimeout(600); await p.focus('#ln'); for (let i = 0; i < 6; i++) { expect(!(await shown(p)), 'from box to box it stays away'); await p.waitForTimeout(100); }
      await p.evaluate(() => document.activeElement.blur()); await p.waitForTimeout(900); expect(await shown(p), 'left for good, it is back'); await o.ctx.close(); }
    // ── the other two public pages ──
    const area = ['area-report.html', 'area-report.js', 'area-report-core.js'].map(f => fs.readFileSync(path.join(ROOT, 'onboarding', 'src', f), 'utf8')).join('\n');
    expect(!/<(input|textarea)\b/i.test(area), 'an area report has no box to type in, so its bar never moves: if one is added, press the buttons on that page here too');
    expect(!/CBAR\.show/.test(fs.readFileSync(path.join(ROOT, 'sale-texts', 'index.html'), 'utf8')), 'the sale texts page has no bar: if it gets one, press the buttons on that page here too');
  } catch (e) { errs.push('crashed: ' + (e && e.stack || e)); }
  expect(!perr.length, 'page errors: ' + perr.slice(0, 3).join(' | ')); await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})();
