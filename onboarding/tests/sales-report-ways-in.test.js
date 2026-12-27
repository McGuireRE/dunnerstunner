// (110, onboarding/REPORT-WAYS-IN-PLAN.md) The sales report's ways in, clicked through on the built page (sales-report/index.html) against a
// pretend door that keeps sign-ups as migration 110 does: straight in from Tim's emails (each kind of ?from=), a name and an email for everyone
// else and the report at once, "You're in", send it again, a different email, the emailed link on the same phone and on another, a sale text's
// email step, what each kind of arrival leaves on the sign-up, reloads, a copied address, looks and sizes. The door from before 110 is
// sales-report.test.js's own. Nothing is sent.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), PK = 'https://packages.dunnerstunner.co.nz', URL0 = PK + '/sales-report/';
const page0 = fs.readFileSync(path.join(ROOT, 'sales-report', 'index.html'), 'utf8'), SB = (/fn: '(https:\/\/[^/']+)\/functions/.exec(page0) || [])[1];
const errs = [], out = {}; const expect = (ok, m) => { if (!ok) errs.push(m); };
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), day = n => new Date(Date.parse(today + 'T12:00:00Z') - n * 864e5).toISOString().slice(0, 10);
const rows = []; for (const [sub, n] of [['Rbvale', 9], ['Rbhill', 5]]) for (let i = 0; i < n; i++) rows.push([`00000000-0000-4000-8000-${String(rows.length + 1).padStart(12, '0')}`, `${i + 1} ${sub} Street`, sub, day(3 + i * 9), 500000 + i * 21000, 3, 110, 500, 20, i % 2 ? 0 : 2]);
const look = { header: null, review: null, contact: { name: 'Rb Agent', licence: 'Licensed REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com' } };
const ASK_T = { heading: 'Know what\'s sold near you', line: 'A short text when a sale is published.', button: 'Text me about sales near me', words: 'By tapping, you agree to texts.', call_words: 'We\'ll text you to confirm.' }, ASK = { button: 'Yes, send me the update', note: 'Once a month.' };
const READS = t => /^(email|newsletter|activepipe)$|^(email|activepipe)-/.test(t || '');

// the pretend door: sign-ups kept as 110 keeps them. code: a phone's own code (P...) or an emailed one (M...). A phone that has not opened the
// emailed link itself is answered the same whether or not it has been opened anywhere else
let S = [], calls = [], next = {}, noSignal = false; const code = (k, n) => (k + String(n).padStart(3, '0')).padEnd(43, 'x');
const reset = () => { S = []; calls = []; next = {}; };
const add = b => { const n = S.length + 1, em = b.email.toLowerCase(), known = S.find(s => !s.repeat && s.email === em), s = { n, phone: code('P', n), mail: code('M', n), first: b.first_name, email: em, wants: b.wants, tag: b.tag, via: b.via, repeat: known, confirmed: false, texts: { state: 'none', mobile: null }, more: { address: false, timing: null, call: false } }; S.push(s); return s; };
const report = (s, byPhone) => { const only = byPhone && !s.same; return { ok: true, first_name: s.first, from: day(365), to: today, rows, groups: [], look, consent_ask: ASK, more: Object.assign({}, s.more, { wants: !!s.wants, consent: !!s.consent && !only, email: s.confirmed && !only, off: false }),
  texts: Object.assign({ on: true, ask: ASK_T }, s.texts), ...(only ? { mail: { to: s.email, failed: !!s.failed } } : {}) }; };
function door(b) {
  calls.push(b); const T = { on: true, ask: ASK_T, signup: true };
  if (next[b.action]) { const f = next[b.action]; delete next[b.action]; const r = f(b); if (r) return r; }
  if (b.action === 'open') return Object.assign({ ok: true, from: day(365), to: today, homes: rows.length, median: 560000, days: 20, suburbs: { Rbvale: 9, Rbhill: 5 }, groups: [], look, texts: T, stamp: Date.now() + '.' + 'e'.repeat(32) }, READS(b.from) ? { reader: true, rows } : {});
  if (b.action === 'signup') { const s = add(b); return b.now === true ? { ok: true, token: s.phone, mailed: true } : { ok: true }; }
  const byP = S.find(s => s.phone === b.token), byM = S.find(s => s.mail === b.token && !s.repeat), s = byP || byM;
  if (b.action === 'photos') { if (!s && !(b.from && READS(b.from) && !b.token)) return { ok: false, reason: 'closed' }; const p = {}; b.ids.forEach(i => { p[i] = [SB + '/storage/v1/object/sign/sales-library/' + i + '.jpg']; }); return { ok: true, photos: p }; }
  if (b.action === 'text_open') { const n = add({ first_name: 'Robin', email: '', tag: '' }); n.wall = true; return { ok: true, token: n.phone, suburb: 'Rbvale', view: 'on', open: false, first_name: 'Robin', home: null, others: [], texts: { on: true, ask: ASK_T, state: 'on', suburb: 'Rbvale', suburbs: ['Rbvale'] }, suburbs: { Rbvale: 9 }, groups: [], more: { own: 'no', away: 'no', call: false, off: false, email: false }, look: { contact: look.contact } }; }
  if (!s) return { ok: false, reason: 'closed' };
  if (b.action === 'report') { if (byM) { s.confirmed = true; const r1 = S.find(x => x.repeat === s && x.phone === b.mine); if (b.mine === s.phone) { s.same = true; s.failed = false; return Object.assign(report(s, true), { mine: true }); }
    if (r1) { r1.same = true; if (r1.texts.state !== 'none') { s.texts = r1.texts; r1.texts = { state: 'none', mobile: null }; } } }   // that phone's texts are theirs now
    return report(s, !!byP); }
  if (b.action === 'texts') { s.texts = b.stop ? { state: 'stopped', mobile: s.texts.mobile } : { state: 'on', suburb: b.suburbs[0], suburbs: b.suburbs, mobile: b.mobile || s.texts.mobile }; return { ok: true, texts: Object.assign({ on: true, ask: ASK_T }, s.texts) }; }
  if (b.action === 'text_email') { if (!byP || s.same) return { ok: true, open: true }; 
    const em = b.email.toLowerCase(); if (!s.wall && em !== s.email) return { ok: false, reason: 'other_email' };   // an open report keeps its email, whatever is so of it
    s.wall = false; s.email = em; s.failed = !!s.failNext; delete s.failNext; return { ok: true, open: true, now: true, token: s.phone, mailed: !s.failed }; }
  if (b.action === 'more') { if (b.consent) { if (byP && !s.same) return { ok: true, more: report(s, true).more }; s.consent = true; } if (b.address) s.more.address = true; if (b.timing) s.more.timing = b.timing; return { ok: true, more: report(s, !!byP).more }; }
  return { error: 'Bad request' };
}

(async () => {
  const b = await chromium.launch();
  const ctx0 = async (o = {}) => {
    const ctx = await b.newContext({ viewport: { width: o.w || 390, height: 860 }, colorScheme: o.scheme || 'light', hasTouch: (o.w || 390) < 500, isMobile: (o.w || 390) < 500 }); ctx.setDefaultTimeout(9000);
    await ctx.route('**/*', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(URL0 + '**', r => r.fulfill({ contentType: 'text/html', body: page0 }));
    await ctx.route(SB + '/storage/**', r => r.fulfill({ contentType: 'image/png', body: PNG }));
    await ctx.route(SB + '/functions/v1/sales-report', async r => {
      const h = { 'Access-Control-Allow-Origin': PK, 'Access-Control-Allow-Headers': 'apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
      if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: h, body: 'ok' });
      if (noSignal) return r.abort();
      return r.fulfill({ status: 200, headers: Object.assign({ 'Content-Type': 'application/json' }, h), body: JSON.stringify(door(JSON.parse(r.request().postData() || '{}'))) });
    });
    return ctx;
  };
  const perr = [];
  const go = async (ctx, q) => { const p = await ctx.newPage(); p.on('pageerror', e => perr.push(String(e))); p.on('console', m => { if (m.type() === 'error' && !/404|Failed to load/.test(m.text())) perr.push(m.text()); }); await p.goto(URL0 + (q || '')); return p; };
  const fill = async (p, em, f = 'Robin', l = 'Rbtest') => { await p.fill('#fn', f); await p.fill('#ln', l); await p.fill('#em', em); await p.click('#wallGo'); };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > innerWidth), text = (p, s) => p.evaluate(s => document.querySelector(s).innerText.replace(/\s+/g, ' ').trim(), s);
  const keptP = p => p.evaluate(() => localStorage.getItem('mreSalesReport')), last = a => calls.filter(c => c.action === a).pop();
  try {
    expect(/<meta name="robots" content="noindex">/.test(page0), 'the report page asks not to be listed by search engines');

    // ── print, texts, websites, the dunnerstunner page, or no tag: a name and an email, and in at once ──
    reset(); let ctx = await ctx0(), p = await go(ctx, '?from=print-letters#rbvale'); await p.waitForSelector('#wallForm');
    let t = await text(p, '#wall');
    expect(/See the full report now/.test(t) && /It opens as soon as you tap\. We'll email you the link too\./.test(t) && await text(p, '#wallGo') === 'Show me the report' && !/20 seconds|arrives by email|Mobile/i.test(t) && !/\u2014|\u2013/.test(t), 'the form says it opens now: ' + t);
    expect(!(await p.content()).includes('1 Rbvale Street') && calls[0].from === 'print-letters', 'no sale before that');
    await p.screenshot({ path: 'sales_report_ways_form_390.png', fullPage: true });
    await p.check('#ok'); await p.fill('#fn', 'Sarah'); await p.fill('#ln', 'Rbtest'); await p.fill('#em', 'Rb-Sarah@example.com');
    await p.evaluate(() => { const g = document.querySelector('#wallGo'); g.click(); g.click(); }); await p.waitForSelector('#inBand'); await p.waitForSelector('#tiles .tile');
    const su = calls.filter(c => c.action === 'signup');
    expect(su.length === 1 && su[0].now === true && su[0].via === 'print' && su[0].tag === 'print-letters' && S.length === 1, 'a double tap is one sign-up, with where they came from: ' + JSON.stringify(su));
    t = await text(p, '#inBand');
    expect(/^×? ?You're in, Sarah\. Here's your report\. Your link to come back any time goes to rb-sarah@example\.com\. If it isn't there in a few minutes, look in junk, spam or promotions\. Send it again Use a different email$/.test(t), 'You\'re in: ' + t);
    expect(await keptP(p) === S[0].phone && p.url() === URL0 + '#rbvale' && await p.evaluate(() => sessionStorage.getItem('mreSalesFrom')) === 'print-letters', 'this phone keeps its own code; the tag has left the address bar, and their suburb is open: ' + p.url());
    expect(!(await p.content()).includes(S[0].mail) && (await text(p, '#main')).includes('1 Rbvale Street') && await p.evaluate(() => document.activeElement.id) === 'inH', 'the sales are there, the emailed code nowhere');
    expect(await p.isVisible('#txMo') && !(await p.$('#wallForm')) && !(await p.$('#callMo')), 'the mobile is asked by the texts card, once');
    expect(/One more step: open the link in the email/.test(await text(p, '#moreSteps')) && !(await p.$('#updYes')), 'the market update waits for the email');
    expect(!(await side(p)), 'no sideways scroll at 390'); await p.screenshot({ path: 'sales_report_ways_in_390.png' });
    // a reload, and closing the message
    await p.reload(); await p.waitForSelector('#inBand'); expect(last('report').token === S[0].phone && !(await p.$('#wallForm')), 'a reload opens the report again'); await p.click('#inX'); await p.reload(); await p.waitForSelector('#tiles .tile'); expect(!(await p.$('#inBand')), 'closed, it stays closed');
    // the address as copied from this phone, opened by someone else: the form
    { const c2 = await ctx0(), q = await go(c2, p.url().slice(URL0.length)); await q.waitForSelector('#wallForm'); expect(!(await q.content()).includes('1 Rbvale Street'), 'a copied address asks the next person'); await c2.close(); }

    // ── the emailed link, on this phone: the same person, so the phone keeps its own code and the update opens ──
    { const q = await go(ctx, '#r=' + S[0].mail); await q.waitForSelector('#updYes');
      expect(await keptP(q) === S[0].phone && !(await q.$('#inBand')) && !q.url().includes('#r='), 'their emailed link on the same phone: confirmed, the message gone'); await q.click('#updYes'); await q.waitForFunction(() => /has your yes/.test(document.querySelector('#moreSteps').innerText)); expect(S[0].consent === true, 'and the market update can be said yes to'); }
    await ctx.close();

    // ── an email someone else already has: the same screen, word for word, and only what was typed here ──
    ctx = await ctx0(); p = await go(ctx); await p.waitForSelector('#wallForm'); await fill(p, 'rb-sarah@example.com', 'Tom'); await p.waitForSelector('#inBand'); const known = [await text(p, '#inBand'), await text(p, '#main'), await text(p, '#moreSteps')];
    expect(S[1].repeat === S[0] && await keptP(p) === S[1].phone, 'a repeat has a code of its own'); await ctx.close();
    ctx = await ctx0(); p = await go(ctx); await p.waitForSelector('#wallForm'); await fill(p, 'rb-brand-new@example.com', 'Tom'); await p.waitForSelector('#inBand'); const fresh = [await text(p, '#inBand'), await text(p, '#main'), await text(p, '#moreSteps')];
    expect(JSON.stringify(known).split('rb-sarah@example.com').join('X') === JSON.stringify(fresh).split('rb-brand-new@example.com').join('X') && !/Sarah/.test(JSON.stringify(known).split('rb-sarah@example.com').join('')), 'a known email and a new one look the same');

    // ── another phone with that email turns texts on, then opens the emailed link: their report has the texts, to change or stop ──
    { const c2 = await ctx0(), q = await go(c2, '#rbvale'); await q.waitForSelector('#wallForm'); await fill(q, 'rb-sarah@example.com', 'Tom'); await q.waitForSelector('#inBand'); await q.waitForSelector('#txBox #txMo'); const me = S[S.length - 1]; await q.fill('#txBox #txMo', '029 9999 9902');
      await q.click('#txGo'); await q.waitForSelector('#txStop'); expect(me.repeat === S[0] && me.texts.state === 'on', 'a repeat turns its own texts on');
      const q2 = await go(c2, '#r=' + S[0].mail); await q2.waitForSelector('#txStop'); expect(/^Texts on for|Texts on for/.test(await text(q2, '#txBox')) && await keptP(q2) === S[0].mail && !(await q2.$('#inBand')) && last('report').mine === me.phone, 'their link on that phone: the texts are on their report: ' + await text(q2, '#txBox'));
      await q2.click('#txStop'); await q2.waitForFunction(() => /Texts are off/.test(document.querySelector('#txBox').innerText)); expect(last('texts').token === S[0].mail && S[0].texts.state === 'stopped', 'and can be stopped there'); await c2.close(); S.pop(); }

    // ── send it again, and an email that didn't go. What it says is so whether or not that address has had its three for today ──
    const again = (q, em) => q.waitForFunction(e => document.querySelector('#inBand').innerText.replace(/\s+/g, ' ').includes(`Another is on its way to ${e}, unless it has had 3 from us today.`), em);
    await p.click('#inAgain'); await again(p, 'rb-brand-new@example.com'); expect(last('text_email').token === S[2].phone && last('text_email').email === 'rb-brand-new@example.com' && await keptP(p) === S[2].phone, 'send it again');
    S[2].failNext = true; await p.click('#inAgain'); await p.waitForFunction(() => /didn't go/.test(document.querySelector('#inBand').innerText));
    expect(/The email with your link to rb-brand-new@example\.com didn't go\. Send it again/.test(await text(p, '#inBand')) && await p.isVisible('#tiles, .subs'), 'an email that did not go is said; the report stays open'); await p.screenshot({ path: 'sales_report_ways_failed_390.png' });
    next.text_email = () => ({ ok: false, reason: 'too_many_emails' }); await p.click('#inAgain'); await p.waitForSelector('#inErr:not([hidden])'); expect(/most we send in a day/.test(await text(p, '#inErr')), 'three a day');
    // the link opened on another phone meanwhile: this one is not told, by what it shows, by "Send it again" or by a reload
    S[2].failed = false; await p.reload(); await p.waitForSelector('#inBand'); const b4 = [await text(p, '#inBand'), await text(p, '#moreSteps'), await text(p, '#txCard')];
    { const c2 = await ctx0(), q = await go(c2, '#r=' + S[2].mail); await q.waitForSelector('#tiles, .subs'); expect(S[2].confirmed && !(await q.$('#inBand')), 'their link on another phone: the report, confirmed'); await c2.close(); }
    await p.reload(); await p.waitForSelector('#inBand'); expect(JSON.stringify([await text(p, '#inBand'), await text(p, '#moreSteps'), await text(p, '#txCard')]) === JSON.stringify(b4), 'opened elsewhere: this phone reads the same as before');
    await p.click('#inAgain'); await again(p, 'rb-brand-new@example.com'); expect(last('text_email').token === S[2].phone, 'and "Send it again" answers the same');

    // ── "Use a different email" is the form again: their name in it, the email empty; and the same whatever is so of the one it leaves ──
    { const band = q => text(q, '#inBand'), had = await keptP(p), n0 = calls.length;
      await p.click('#inOther'); await p.waitForSelector('#inBand #wallForm');
      expect(await p.inputValue('#fn') === 'Tom' && await p.inputValue('#ln') === 'Rbtest' && await p.inputValue('#em') === '' && await p.evaluate(() => document.activeElement.id) === 'em' && (await p.$$('#wallForm')).length === 1, 'the form, with their name and no email');
      t = await band(p); expect(/^Use a different email Your report starts afresh with it\. Anything you've asked for already still stands, but won't show here\./.test(t) && /Show me the report/.test(t) && !/\u2014|\u2013/.test(t), 'and it says what will happen: ' + t);
      expect(!(await side(p)), 'the form at the top fits'); await p.screenshot({ path: 'sales_report_ways_other_390.png' });
      // cancelled: the report they had, and nothing asked of the door
      await p.click('#inNo'); await p.waitForSelector('#inOther'); expect(await band(p) === b4[0] && await keptP(p) === had && calls.length === n0 && await p.evaluate(() => document.activeElement.id) === 'inOther' && await p.isVisible('#tiles, .subs'), 'cancelled: as it was');
      // refused, by the page, by the limits, and with no signal: said on the form, which stays filled in, and the report they had is still there
      await p.click('#inOther'); const send = async em => { await p.fill('#em', em); await p.click('#wallGo'); await p.waitForSelector('#wallErr:not([hidden])'); return text(p, '#wallErr'); };
      expect(/check your email/i.test(await send('nope')) && !calls.slice(n0).some(c => c.action === 'signup'), 'an email that is not one');
      for (const reason of ['busy_network', 'busy_site']) { next.signup = () => ({ ok: false, reason }); const say = await send('rb-moved@example.com'); expect(say.length > 20 && await p.inputValue('#em') === 'rb-moved@example.com' && await keptP(p) === had && await p.isVisible('#tiles, .subs') && (await p.$('#wallGo:not([disabled])')), 'refused, ' + reason + ': ' + say); await p.evaluate(() => { document.querySelector('#wallErr').hidden = true; }); }
      noSignal = true; const say = await send('rb-moved@example.com'); noSignal = false; expect(say.length > 20 && await keptP(p) === had && await p.isVisible('#tiles, .subs'), 'no signal: ' + say);
      await p.click('#inNo'); await p.waitForSelector('#inOther'); await p.reload(); await p.waitForSelector('#inBand'); expect(last('report').token === had && await band(p) === b4[0], 'and after a reload it is the report they had');
      // sent: the ordinary sign-up with the code it had beside it, a new code kept, and a fresh report
      const change = async (q, em, first) => { await q.click('#inOther'); await q.fill('#em', em); if (first) await q.fill('#fn', first); await q.click('#wallGo'); await q.waitForFunction(e => ((document.querySelector('#inBand') || {}).innerText || '').includes('goes to ' + e), em, { timeout: 15000 }); await q.waitForSelector('#txBox'); return JSON.stringify([await band(q), await text(q, '#main'), await text(q, '#moreSteps')]).split(em).join('X'); };
      const n1 = calls.length, moved = await change(p, 'rb-moved@example.com'), me = S[S.length - 1], did = calls.slice(n1).filter(c => ['signup', 'text_email', 'report'].includes(c.action)), sg = did[0];
      expect(did.map(c => c.action).join() === 'signup,report' && sg.old === had && sg.first_name === 'Tom' && sg.last_name === 'Rbtest' && sg.email === 'rb-moved@example.com' && sg.now === true && sg.stamp && did[1].token === me.phone, 'sent: the form, with the old code: ' + JSON.stringify(did));
      expect(me.email === 'rb-moved@example.com' && await keptP(p) === me.phone && me.phone !== had && S[2].email === 'rb-brand-new@example.com', 'a new sign-up and code; the old one as it was');
      const c2 = await ctx0(), q = await go(c2); await q.waitForSelector('#wallForm'); await fill(q, 'rb-slip@example.com', 'Tom'); await q.waitForSelector('#inBand'); expect(!('old' in last('signup')), 'the first form carries no code');
      await q.fill('#txBox #txMo', '029 9999 9903'); const n2 = calls.length, slip = await change(q, 'rb-slipped@example.com');
      expect(moved === slip && calls.slice(n2).filter(c => ['signup', 'text_email', 'report'].includes(c.action)).map(c => c.action).join() === did.map(c => c.action).join() && await q.inputValue('#txBox #txMo') === '', 'the same page and the same calls, whether the email it leaves was opened elsewhere or never: ' + moved + ' ' + slip);
      // the name corrected there is the name next time; forgotten with the link
      await change(q, 'rb-slipped2@example.com', 'Thomas'); await q.reload(); await q.waitForSelector('#inOther'); await q.click('#inOther'); expect(await q.inputValue('#fn') === 'Thomas' && await q.inputValue('#ln') === 'Rbtest', 'the name typed last'); await q.click('#inNo');
      await q.click('#forget'); await q.waitForSelector('#wallForm'); expect(await q.evaluate(() => localStorage.getItem('mreSalesName')) === null && await keptP(q) === null, 'forgotten on this device: the name too'); await c2.close();
      await p.reload(); await p.waitForSelector('#inBand'); expect(last('report').token === me.phone && /rb-moved@example\.com/.test(await band(p)), 'a reload goes on with the new code');
      next.text_email = () => ({ ok: true, open: true, now: true, mailed: true }); await p.click('#inAgain'); await again(p, 'rb-moved@example.com'); expect(await keptP(p) === me.phone, 'an answer with no code (an older door): the page keeps its own'); S[2] = me; }
    S[2].same = true; await p.click('#inAgain'); await p.waitForSelector('#inBand', { state: 'detached' }); await ctx.close();   // opened on this phone itself, in another tab
    ctx = await ctx0(); next.signup = body => { const s = add(body); s.failed = true; return { ok: true, token: s.phone, mailed: false }; }; p = await go(ctx); await p.waitForSelector('#wallForm'); await fill(p, 'rb-fail@example.com'); await p.waitForSelector('#inBand'); expect(/didn't go/.test(await text(p, '#inBand')) && await p.isVisible('.subs'), 'a first email that did not go: in anyway'); await ctx.close();

    // ── busy for a moment, and someone taken for a robot ──
    reset(); ctx = await ctx0(); p = await go(ctx); await p.waitForSelector('#wallForm'); next.signup = () => ({ ok: false, reason: 'busy' }); await fill(p, 'rb-busy@example.com'); await p.waitForSelector('#inBand', { timeout: 15000 }); expect(calls.filter(c => c.action === 'signup').length === 2 && S.length === 1, 'busy: tried once more by itself'); await ctx.close();
    ctx = await ctx0(); p = await go(ctx); await p.waitForSelector('#wallForm'); next.signup = () => ({ ok: true, token: 'F'.repeat(43), mailed: true }); await fill(p, 'rb-slow@example.com'); await p.waitForSelector('#wallErr:not([hidden])', { timeout: 15000 });
    expect(/try again/i.test(await text(p, '#wallErr')) && await p.inputValue('#em') === 'rb-slow@example.com' && await keptP(p) === null, 'a code that opens nothing: said kindly, the form as they filled it in, nothing kept'); await p.click('#wallGo'); await p.waitForSelector('#inBand', { timeout: 15000 }); await ctx.close();

    // ── every kind of arrival: the right way in, its tag on the sign-up, and still there after a reload ──
    out.arrivals = [];
    for (const [q, way, via, tag] of [['?from=print', 'form', 'print', ''], ['?from=print-flyer', 'form', 'print', 'print-flyer'], ['?from=text', 'form', 'online', 'text'], ['?from=front', 'form', 'online', 'front'], ['?from=website', 'form', 'online', 'website'], ['?from=facebook-ad', 'form', 'online', 'facebook-ad'], ['', 'form', 'online', ''],
      ['?from=email', 'in', 'online', 'email'], ['?from=email-december', 'in', 'online', 'email-december'], ['?from=newsletter', 'in', 'online', 'newsletter'], ['?from=activepipe', 'in', 'online', 'activepipe'], ['?from=ActivePipe-spring', 'in', 'online', 'activepipe-spring']]) {
      reset(); ctx = await ctx0(); p = await go(ctx, q); await p.waitForSelector('#wallForm');
      const inn = await p.evaluate(() => /Street/.test(document.querySelector('#main').innerText) || document.querySelector('#h1').textContent === 'A year of home sales, suburb by suburb');
      expect(inn === (way === 'in') && (way === 'in' ? p.url() === URL0 : p.url() === URL0 + q), (q || 'no tag') + ': ' + way + ' ' + p.url());
      await p.reload(); await p.waitForSelector('#wallForm'); expect(await p.evaluate(() => document.querySelector('#wallGo').textContent) === (way === 'in' ? 'Email me my link' : 'Show me the report'), (q || 'no tag') + ': the same after a reload');
      await fill(p, 'rb-arrive@example.com'); await p.waitForSelector('#inBand', { timeout: 15000 }); const s = last('signup'); expect(s.via === via && s.tag === tag, (q || 'no tag') + ': on the sign-up: ' + s.via + ' ' + s.tag); expect(p.url() === URL0, (q || 'no tag') + ': gone from the address bar: ' + p.url());
      out.arrivals.push([q, way, s.via, s.tag].join(' ')); await ctx.close();
    }

    // ── a reader of Tim's emails: the report, and nothing about them ──
    reset(); ctx = await ctx0(); p = await go(ctx, '?from=email-december#rbvale'); await p.waitForSelector('#tiles .tile'); await p.waitForFunction(() => document.querySelector('#tiles .ph img'));
    expect(calls.filter(c => c.action === 'photos').every(c => c.from === 'email-december' && !('token' in c) && !('suburb' in c) && c.ids.length) && !calls.some(c => c.action === 'signup' || c.action === 'report'), 'a reader: photos by the tag, nothing kept');
    expect(!(await p.$('#txBox')) && !(await p.$('#moreForm')) && !(await p.$('#callMe')) && !(await p.$('#inBand')) && !(await p.$('#forget')) && await keptP(p) === null && !/Mobile/.test(await text(p, '#moreSteps')), 'a reader: no texts card, no steps, no mobile');
    expect(/^Want this for next time\?/.test(await text(p, '#wall')) && await text(p, '#wallGo') === 'Email me my link' && p.url() === URL0 + '#rbvale', 'a reader is offered it for next time: ' + await text(p, '#wall'));
    expect(!(await side(p)), 'a reader: no sideways scroll'); await p.click('#nextGo'); expect(await p.evaluate(() => document.activeElement.id) === 'fn', 'the line by the figures goes to the form'); await p.screenshot({ path: 'sales_report_ways_reader_390.png', fullPage: true });
    { const q = await go(ctx); await q.waitForSelector('#nextGo'); expect(last('open').from === 'email-december', 'next time, with no tag: straight in again');
      await fill(q, 'rb-reader@example.com'); await q.waitForSelector('#inBand', { timeout: 15000 }); expect(last('signup').tag === 'email-december' && await q.isVisible('#txMo') && await keptP(q) === S[0].phone && !(await q.$('#nextGo')), 'signed up: a report of their own, the email they came from on it, and then the mobile');
      await q.click('#forget'); await q.waitForSelector('#nextGo'); expect(await keptP(q) === null, 'forgotten on this device: still a reader'); }
    { const c2 = await ctx0(), q = await go(c2, p.url().slice(URL0.length)); await q.waitForSelector('#wallForm'); expect(await text(q, '#wallGo') === 'Show me the report', 'a reader\'s address, copied: the next person gets the form'); await c2.close(); }
    await ctx.close();

    // ── a sale text's email step: the report at once ──
    reset(); ctx = await ctx0(); p = await go(ctx, '?s=Rb_code-0001'); await p.waitForSelector('#seeMore'); await p.waitForTimeout(550); await p.click('#seeMore'); await p.waitForSelector('#mailForm');
    t = await text(p, '#own'); expect(/See the full report now/.test(t) && /opens as soon as you tap/.test(t) && await text(p, '#mailGo') === 'Show me the report', 'a text\'s email step: ' + t); await p.screenshot({ path: 'sales_report_ways_text_390.png' });
    await p.waitForTimeout(550); await p.fill('#mailEm', 'rb-text@example.com'); await p.click('#mailGo'); await p.waitForSelector('#inBand', { timeout: 15000 });
    expect(/You're in, Robin/.test(await text(p, '#inBand')) && /rb-text@example\.com/.test(await text(p, '#inBand')) && (await text(p, '#main')).includes('1 Rbvale Street') && !/Check your email/.test(await text(p, 'body')), 'a text\'s email step opens the report, on its suburb, with the same message'); await ctx.close();

    // ── looks and sizes ──
    for (const lk of ['elegant', 'fun']) for (const scheme of ['light', 'dark']) for (const w of [320, 390, 1440]) {
      reset(); ctx = await ctx0({ w, scheme }); p = await go(ctx, '?look=' + lk); await p.waitForSelector('#wallForm'); expect(!(await side(p)), `${lk} ${scheme} ${w}: the form fits`);
      await fill(p, 'a-rather-long-invented-address-for-a-narrow-phone@example-of-a-long-name.example.com'); await p.waitForSelector('#inBand', { timeout: 15000 }); expect(!(await side(p)), `${lk} ${scheme} ${w}: You're in fits`);
      const m = await p.evaluate(() => { const L = c => { const a = c.match(/[\d.]+/g).map(Number).slice(0, 3).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : Math.pow((v + .055) / 1.055, 2.4); }); return .2126 * a[0] + .7152 * a[1] + .0722 * a[2]; }, box = document.querySelector('#inBox'), bg = getComputedStyle(box).backgroundColor, B = L(bg);
        const small = [...box.querySelectorAll('button')].filter(e => { const r = e.getBoundingClientRect(); return r.height < 40 || r.width < 40; }).length, low = [...box.querySelectorAll('h2, p, .in-x')].filter(e => e.offsetParent && !e.hidden).map(e => { const F = L(getComputedStyle(e).color); return (Math.max(F, B) + .05) / (Math.min(F, B) + .05); }); return { bg, small, low: Math.min(...low) }; });
      expect(m.small === 0 && (m.low >= 4.5 || /, 0(\.\d+)?\)$/.test(m.bg)), `${lk} ${scheme} ${w}: easy to read and to tap: ` + JSON.stringify(m)); if (w === 390) await p.screenshot({ path: `sales_report_ways_${lk}_${scheme}.png` });
      await p.click('#inOther'); await p.waitForSelector('#inNo'); expect(!(await side(p)), `${lk} ${scheme} ${w}: the form in the message fits`); if (w === 390) await p.locator('#inBand').screenshot({ path: `sales_report_ways_other_${lk}_${scheme}.png` }); await ctx.close();
    }
    expect(!perr.length, 'no page errors: ' + perr.join(' | '));
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
