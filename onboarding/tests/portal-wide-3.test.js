// Wide format on every page (Tim, 1 January 2027: "i want this change to be site wide", and for vendors' and buyers' pages "a wider format is fine").
// 1. Wide is the default from 900 px: a page nobody has laid out is 1180 px, while its paragraphs keep a reading width. Under 900 px it keeps its 640 px column.
// 2. The agreement's three pages in person, at 390, 820, 900 and 1440 px: two columns from 900 px, one below, no sideways scroll.
// 3. Signing at each of those widths: the ink lands under the pen, the signature is taken, and the other person's pad still works.
// Invented people only, against the mock database. Set SHOTS_DIR to also write the pictures.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(__dirname, '..', '..', 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', SHOTS = process.env.SHOTS_DIR || '';
const errs = [], out = { widths: {} }; const expect = (c, m) => { if (!c) errs.push(m); };
const wait = (p, ms) => p.waitForTimeout(ms);
(async () => {
  if (SHOTS) fs.mkdirSync(SHOTS, { recursive: true });
  const b = await chromium.launch();
  const run = async w => {
    const wide = w >= 900, phone = w < 500, t = w + ' px';
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, isMobile: phone, hasTouch: phone, deviceScaleFactor: phone ? 2 : 1 }); ctx.setDefaultTimeout(15000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.route(PK + '/onboarding/**', r => r.fulfill({ contentType: 'text/html', body: html }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(`${t} page: ${e.message}`));
    const frame = async name => { const [m, side] = await p.evaluate(() => [document.querySelector('main').getBoundingClientRect().width, document.documentElement.scrollWidth > innerWidth]);
      expect(wide ? m >= Math.min(1148, w - 2) : m <= 640.5, `${t} ${name}: ${wide ? 'uses the wide frame' : 'keeps its column'} (${m})`); expect(!side, `${t} ${name}: no sideways scroll`); };
    // every two-column block: side by side when wide, one under the other when not
    const cols = async (name, atLeast) => { const c = await p.evaluate(() => [...document.querySelectorAll('main .wc')].filter(e => e.offsetHeight && e.children.length === 2 && [...e.children].every(k => k.offsetHeight)).map(e => [...e.children].map(k => { const r = k.getBoundingClientRect(); return { l: r.left, r: r.right, t: r.top, b: r.bottom }; })));
      expect(c.length >= atLeast, `${t} ${name}: ${atLeast} two-column blocks or more (${c.length})`);
      c.forEach(([x, y], i) => expect(wide ? y.l >= x.r && Math.abs(x.t - y.t) < 2 : y.t >= x.b - 1 && Math.abs(x.l - y.l) < 2, `${t} ${name}: block ${i + 1} is ${wide ? 'side by side' : 'stacked'} (${JSON.stringify([x, y])})`)); };
    const snap = async n => { if (SHOTS) await p.screenshot({ path: path.join(SHOTS, `${n}-${w}.png`), fullPage: true }); };
    const tick = sel => p.$$eval(sel, els => els.forEach(el => { el.checked = true; el.dispatchEvent(new Event('change', { bubbles: true })); }));
    const go = async () => { await p.goto(PK + '/onboarding/'); await wait(p, 500); };
    await go(); await p.evaluate(() => { localStorage.clear(); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'hello@timmcguire.co.nz' } })); }); await go();

    // ── 1. a page nobody has laid out ──
    const bare = await p.evaluate(() => { const m = document.querySelector('main'), keep = [...m.childNodes]; m.innerHTML = '<div class="view-pad"><h1>New page</h1><p id="zzP">' + 'Some words to read. '.repeat(40) + '</p><div class="card" id="zzC">A card</div></div>';
      const g = id => document.getElementById(id).getBoundingClientRect().width, r = { main: m.getBoundingClientRect().width, p: g('zzP'), c: g('zzC') }; m.replaceChildren(...keep); return r; });
    expect(wide ? bare.main >= Math.min(1148, w - 2) && bare.c > 760 && bare.p <= 760.5 : bare.main <= 640.5, `${t}: a new page is ${wide ? 'wide, its words at a reading width' : 'a column'} (${JSON.stringify(bare)})`);

    // ── 2. the agreement in person ──
    await p.click('#navDash'); await wait(p, 500); await p.click('#newAg'); await wait(p, 400);
    await p.fill('#tAddr', '14 Invented Street, Dunedin'); await p.fill('#t_owners', 'Ana Sample, Bo Sample');
    await p.fill('#tPeople [data-pk=legal_name]', 'Ana Sample'); await p.fill('#tPeople [data-pk=email]', 'ana@example.com');
    await p.click('#tAddP'); await p.fill('#tPeople [data-i="1"] [data-pk=legal_name]', 'Bo Sample'); await p.fill('#tPeople [data-i="1"] [data-pk=email]', 'bo@example.com');
    await tick('[data-an=titleOk]'); await p.fill('#t_ask', '900000'); await p.fill('#t_pBed', '3'); await p.fill('#t_pBath', '1');
    for (const k of ['work', 'wt', 'meth', 'def']) await tick(`input[name=t_an_${k}][value=no]`);
    await require('./warm-kit.js').notSure(p);
    await frame('Property and people'); await cols('Property and people', 1); await snap('agreement-1');
    await require('./warm-kit.js').notSure(p); await wait(p, 200); await p.click('#next'); await wait(p, 500); await p.waitForSelector('#tFeeHow'); await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'pct'); await p.fill('#t_flat', '10000'); await p.fill('#t_pct', '3.5'); await wait(p, 150);
    await frame('Discussion'); await cols('Discussion', 1); await snap('agreement-2');
    await p.click('#next'); await wait(p, 500); await frame('Signing'); await cols('Signing', 2);

    // ── 3. signing ──
    for (const s of ['[data-tmulti=guide]', '[data-tmulti=acks]', 'input[name=tLegal][value=have]']) await tick(s);
    await p.selectOption('[data-idtype]', 'passport'); await tick('[data-idok]');
    const pads = await p.$$eval('canvas', cs => cs.filter(c => c.offsetWidth).map(c => { const r = c.getBoundingClientRect(); return { w: r.width, l: r.left, t: r.top }; }));
    expect(pads.length === 2, `${t}: two pads (${pads.length})`);
    if (pads.length === 2) expect(wide ? pads[1].l > pads[0].l + pads[0].w : pads[1].t > pads[0].t + 50 && Math.abs(pads[1].l - pads[0].l) < 2, `${t}: the pads are ${wide ? 'side by side' : 'stacked'} (${JSON.stringify(pads)})`);
    const draw = async who => { const cv = await p.$('canvas'); await cv.evaluate(e => e.scrollIntoView({ block: 'center' })); await wait(p, 120); const q = await cv.boundingBox();
      const x0 = q.x + 30, x1 = q.x + q.width - 40, y0 = q.y + q.height * .3, y1 = q.y + q.height * .7; await p.mouse.move(x0, y0); await p.mouse.down(); await p.mouse.move(x1, y1, { steps: 12 }); await p.mouse.up();
      // where the ink is on the screen: changed pixels, by the pad's own scale
      const ink = await cv.evaluate(c => { const r = c.getBoundingClientRect(), k = c.width / r.width, d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let a = 1e9, z = -1, u = 1e9, v = -1;
        for (let y = 0; y < c.height; y++) for (let x = 0; x < c.width; x++) { const i = (y * c.width + x) * 4; if (d[i + 3] > 128 && d[i] + d[i + 1] + d[i + 2] < 300) { if (x < a) a = x; if (x > z) z = x; if (y < u) u = y; if (y > v) v = y; } }
        return { l: r.left + a / k, r: r.left + z / k, t: r.top + u / k, b: r.top + v / k }; });
      const off = [ink.l - x0, ink.r - x1, ink.t - y0, ink.b - y1].map(Math.abs); expect(off.every(n => n < 6), `${t}: ${who}'s ink is where the pen was (${JSON.stringify({ ink, pen: [x0, x1, y0, y1] })})`); };
    await draw('Ana'); await snap('agreement-3');
    await p.click('[data-signnow]'); await wait(p, 3200);
    const db = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
    const signed = db.agreement_people.filter(x => x.signed_at).map(x => x.legal_name);
    expect(signed.join() === 'Ana Sample', `${t}: the first person's signature was taken (${signed.join()})`);
    expect(db.signatures.length === 1, `${t}: one signature kept (${db.signatures.length})`);
    // the page is drawn again after a signature: the second pad must be sized for where it now sits
    if (await p.$('canvas')) await draw('Bo'); else errs.push(`${t}: no pad for the second person`);
    await frame('Signing, one signed'); out.widths[w] = { bare, pads, signed };
    await ctx.close();
  };
  await Promise.all([run(390), run(820)]); await Promise.all([run(900), run(1440)]);
  await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { console.log('CRASH', e.stack); process.exit(1); });
