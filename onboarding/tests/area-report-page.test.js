// An area report's public page (086): area-report/index.html, built by build.py, with a fake area-report door and invented sales only
// (every name Rb). Checks: the link /area/<words>-<code> through the shell (404.html) to the page and back to its own address, on the
// portal's address and while the page is only on packages.dunnerstunner.co.nz; one "open" call a load, made by the script only; the title,
// tags and source name nobody; noindex and no referrer; the seller's version (their home beside each sale, the booking link), the buyer's
// (never a booking link, facts only), the buyer's on Tim's own listing (the line, no price range); every sale in the chart and the full
// list, an unticked one only without a tile; sections and acreage marked and labelled; the chart's two views and a tap on a dot; photos asked
// as they come near, for the copy the page shows even when Tim updates it meanwhile, and shown in the shared viewer; the dead link's one plain page for unknown, turned off and badly shaped; a fault and a
// busy hour said differently, with Try again; text never read as code; 390 px with no sideways scroll, light and dark. Shots: out/area_page_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), read = (...p) => fs.readFileSync(path.join(ROOT, ...p), 'utf8');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const PORTAL = 'https://portal.dunnerstunner.co.nz', PK = 'https://packages.dunnerstunner.co.nz', CODE = 'Rb3kX9aB4cD7eF', LINK = '/area/1-rb-street-rbvale-' + CODE;
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
const pg = read('area-report', 'index.html'), shell = read('404.html');
const SB = /url: '(https:\/\/[a-z0-9]+\.supabase\.co)'/.exec(pg)[1];
const rows = [
  ['12 Rbvale Road', 'Rbvale', '2026-11-20', 640000, 3, 118, 612, 14, 'home', 3, false], ['3 Rb <b>Lane</b>', 'Rbvale', '2026-10-02', 655000, 3, 121, 540, null, 'home', 0, false],
  ['Lot 4 Rbvale Road', 'Rbvale', '2026-09-12', 300000, null, null, 710, 60, 'section', 0, false], ['90 Rbhill Way', 'Rbvale', '2026-08-01', 1450000, 5, 240, 21000, 41, 'acre', 1, false],
  ['7 Rbclair Street', 'Saint Rbclair', '2026-07-15', 648000, 4, 131, 480, 9, 'home', 2, true], ['9 Rbclair Street', 'Saint Rbclair', '2026-05-15', 980000, 4, 180, 700, 30, 'home', 1, false], ['2 Rb Block Road', 'Saint Rbclair', '2026-03-03', 650000, null, null, 42000, 100, 'lifestyle', 0, false]];
const base = { v: 1, kind: 'seller', own_listing: false, for: 'Rb Robin', made_on: '2026-12-19', from: '2025-12-19', to: '2026-12-19', subject: { address: '1 Rb Street, Rbvale', short: '1 Rb Street', bedrooms: 3, floor_m2: 120, land_m2: 600 },
  areas: [{ name: 'Rbvale', words: 'Rbvale', suburbs: ['Rbvale'], sold: 4, homes: 3, median: 655000, timed: 3, days: 14, quick: 2, low: 640000, high: 700000, sections: 1, acreage: 1 }, { name: 'Saint Rbclair', words: 'Saint Rbclair', suburbs: ['Saint Rbclair', 'St Rbclair'], sold: 3, homes: 2, median: null, timed: 2, days: null, quick: 1, low: null, high: null, sections: 0, acreage: 1 }],
  choose_by: 'price', range: { low: 600000, high: 700000 }, rows, picked: [0, 4, 6], tiles: [0, 4, 6], review: { reviewer: 'Rb T.', rating: 5, on: '2026-10-05', body: 'Rb words for a test.' },
  contact: { name: 'Rb Agent', licence: 'Licensed REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', photo_path: 'profile/rb.jpg', about: { heading: 'A bit about Rb', body: 'Rb sells homes.\n\nSecond paragraph.' } }, booking: 'https://book.example.com/rb' };
const buyer = Object.assign({}, base, { kind: 'buyer' }); delete buyer.booking;
const own = Object.assign({}, buyer, { own_listing: true, choose_by: 'floor', floor_tol: 20, picked: [0, 1, 4], tiles: [1, 0, 4] }); delete own.range;
(async () => {
  const b = await chromium.launch({ args: ['--no-sandbox'] });
  let content = base, reply = null, calls = [], onPortal = true, version = 4, kept = {};   // kept: {version: content}, as the database keeps every copy
  const mk = async o => {
    const c = await b.newContext(Object.assign({ viewport: { width: 390, height: 844 } }, o || {})); c.setDefaultTimeout(10000);
    await c.route('**/*', async r => {
      const u = new URL(r.request().url());
      if (u.origin === SB) {
        if (/\/functions\/v1\/area-report$/.test(u.pathname)) {
          if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 200, headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' } });
          const q = r.request().postDataJSON(); calls.push({ q, ref: r.request().headers().referer || '' }); let a;
          if (q.code !== CODE) a = { ok: false, reason: 'closed' }; else if (reply) a = reply;
          else if (q.action === 'open') { kept[version] = content; a = { ok: true, version, content, header: { video: SB + '/storage/v1/object/sign/header-library/clips/rb.mp4?token=t', still: SB + '/storage/v1/object/sign/header-library/stills/rb.jpg?token=t', credit: 'Rb Tourism' } }; }
          else if (!kept[q.version]) a = { ok: false, reason: 'closed' };
          else a = { ok: true, photos: Object.fromEntries(q.tiles.map(i => [i, Array.from({ length: rows[i][9] }, (_, n) => SB + '/storage/v1/object/sign/sales-library/sales/rb/v' + q.version + '-' + i + '-' + n + '.jpg?token=t')])) };
          return r.fulfill({ status: 200, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' }, body: JSON.stringify(a) });
        }
        return /\.mp4/.test(u.pathname) ? r.fulfill({ status: 404, body: '' }) : r.fulfill({ status: 200, contentType: 'image/png', body: PNG });
      }
      if (/\.woff2$/.test(u.pathname)) return r.fulfill({ status: 200, contentType: 'font/woff2', headers: { 'access-control-allow-origin': '*' }, body: fs.readFileSync(path.join(ROOT, u.pathname)) });
      if (/\.png$/.test(u.pathname)) return r.fulfill({ status: 200, contentType: 'image/png', body: PNG });
      if ((u.origin === PORTAL && onPortal || u.origin === PK) && u.pathname === '/area-report/') return r.fulfill({ status: 200, contentType: 'text/html', body: pg });
      if (u.origin === PORTAL || u.origin === PK) return r.fulfill({ status: 404, contentType: 'text/html', body: shell });
      return r.abort();
    });
    const p = await c.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); return p;
  };
  const txt = p => p.evaluate(() => document.getElementById('area').innerText);
  const wide = p => p.evaluate(() => document.documentElement.scrollWidth - innerWidth);

  // the page itself, before any script
  expect(/<meta name="robots" content="noindex/.test(pg) && /<meta name="referrer" content="no-referrer">/.test(pg) && !/og:|twitter:/.test(pg), 'noindex, no referrer, no share tags');
  expect(/<title>Area report · McGuire Real Estate<\/title>/.test(pg) && !/portal\.js|sw\.js|fonts\.google/.test(pg), 'a page of its own, its title naming nobody');
  expect(!/\u2014/.test(read('onboarding', 'src', 'area-report-core.js') + read('onboarding', 'src', 'area-report.js') + read('onboarding', 'src', 'area-report.html') + read('onboarding', 'src', 'contact-bar.js')), 'no em dash in its wording');
  expect(!/\bworth\b|should offer|valued at/i.test(read('onboarding', 'src', 'area-report-core.js')), 'nothing says what a home is worth or what to offer');

  // the seller's version, through the link
  let p = await mk(); calls = []; await p.goto(PORTAL + LINK); await p.waitForSelector('.arp');
  expect(p.url() === PORTAL + LINK, 'the link keeps its own address: ' + p.url());
  expect(calls.filter(c => c.q.action === 'open').length === 1 && calls[0].q.code === CODE && !calls[0].ref, 'one open a load, with no referrer: ' + JSON.stringify(calls[0]));
  expect(await p.title() === 'Area report · McGuire Real Estate', 'the title still names nobody');
  let t = await txt(p); out.text = t.length;
  for (const s of ['Prepared for Rb Robin · 19 December 2026', 'A year of property sales in Rbvale', 'Rb words for a test.', 'Google review, October 2026', 'Sales between $600,000 and $700,000', 'home median in Rbvale', 'your home at 1 Rb Street', '1 bare section and 1 lifestyle, rural or larger property', 'not an appraisal of 1 Rb Street', 'A bit about Rb', 'or book a time with me', 'Sale figures from REINZ', 'Header video: Rb Tourism', 'McGuire Real Estate Limited, licensed REAA 2008 (RB)', '19 December 2026']) expect(t.includes(s), 'the seller\'s report says: ' + s);
  // "dunnerstunner report" beside the McGuire logo (Tim, 31 Dec 2026: "make the header ubiquitous")
  for (const w of [320, 390, 1280]) { const v0 = p.viewportSize(); await p.setViewportSize({ width: w, height: 844 });
    const nm = await p.evaluate(() => { const a = document.querySelector('.atop .aname'), r = a.getBoundingClientRect(), l = [...document.querySelectorAll('.atop .alogo')].find(e => e.getClientRects().length), b = l && l.getBoundingClientRect(); return { text: a.innerText, ok: !!b && a.scrollWidth <= a.clientWidth + 1 && b.right < r.left && r.right <= innerWidth - 16 && r.height < 40 && document.documentElement.scrollWidth <= innerWidth }; });
    expect(nm.text === 'dunnerstunner report' && nm.ok, 'the name sits beside the McGuire logo on one line at ' + w + ': ' + JSON.stringify(nm)); await p.setViewportSize(v0); }
  expect(await p.getAttribute('[data-abook]', 'href') === 'https://book.example.com/rb', 'the booking link');
  expect(!t.includes('I act for the sellers') && !/\bworth\b/i.test(t), 'no buyer line');
  const at = await p.evaluate(() => ({ tiles: [...document.querySelectorAll('.atile')].map(e => e.dataset.tile), rows: document.querySelectorAll('[data-aall] tr[data-row]').length, dots: new Set([...document.querySelectorAll('.mk-sale')].map(e => e.dataset.id)).size, oth: new Set([...document.querySelectorAll('.mk-sale.oth')].map(e => e.dataset.id)).size, on: new Set([...document.querySelectorAll('.mk-sale.on')].map(e => e.dataset.id)).size, hl: document.querySelectorAll('tr.hl').length }));
  expect(at.tiles.join() === '0,4,6' && at.rows === 7 && at.dots === 7 && at.oth === 3 && at.on === 3 && at.hl === 3, 'every sale in the chart and the list, the ticked ones as tiles, sections and acreage hollow: ' + JSON.stringify(at));
  t = await p.locator('.atile').first().innerText();
  for (const s of ['12 Rbvale Road', '$640,000', 'Sold in 14 days', 'This one', 'Yours', '118 m²', '2 m² less floor area than yours', '12 m² more land than yours']) expect(t.includes(s), 'a tile says: ' + s + ' in ' + t);
  expect(/Lifestyle block/.test(await p.locator('.atile').nth(2).innerText()) && /4\.2 ha/.test(await p.locator('.atile').nth(2).innerText()), 'a lifestyle block is labelled, its land in hectares');
  expect(/From an earlier listing/i.test(await p.locator('.atile').nth(1).innerText()), 'photos from an earlier listing say so');
  expect(await p.locator('.arp b').count() === 0 && (await p.locator('[data-row="1"]').textContent()).includes('<b>Lane</b>'), 'an address is never read as code');
  const sub = await p.locator('[data-asub] tbody tr').allInnerTexts(); expect(/655,000/.test(sub[0]) && /n\/a/.test(sub[1]), 'suburb by suburb: a median only from three homes: ' + sub);
  await p.click('[data-aview="main"]'); expect(await p.evaluate(() => new Set([...document.querySelectorAll('.mk-sale')].map(e => e.dataset.id)).size) === 4 && await p.locator('[data-aall] tr[data-row]').count() === 7, 'Rbvale only: the chart changes, the list does not');
  await p.click('[data-aview="all"]');
  await p.evaluate(() => { const d = [...document.querySelectorAll('.mk-sale[data-id="0"]')].find(e => e.getBoundingClientRect().width > 0); d.dispatchEvent(new MouseEvent('click', { bubbles: true })); });
  expect(/12 Rbvale Road, Rbvale: \$640,000, 20 Nov 2026, 118 m² floor/.test(await p.locator('[data-aat]').innerText()), 'a tap on a dot says the sale: ' + await p.locator('[data-aat]').innerText());
  await p.locator('[data-aph="0"]').scrollIntoViewIfNeeded(); await p.waitForSelector('[data-aph="0"] img');
  const ph = calls.filter(c => c.q.action === 'photos'); const asked = ph.flatMap(c => c.q.tiles); expect(asked.includes(0) && !asked.includes(6) && new Set(asked).size === asked.length, 'photos: each tile asked for once, never one that has none: ' + JSON.stringify(ph));
  // Tim taps "Update it" while this page is open: the photos asked for next are still those of the copy on the page
  version = 5; kept[5] = Object.assign({}, base, { rows: rows.slice().reverse() }); await p.locator('[data-aph="4"]').scrollIntoViewIfNeeded(); await p.waitForSelector('[data-aph="4"] img');
  expect(calls.filter(c => c.q.action === 'photos').every(c => c.q.version === 4) && /\/v4-4-0\.jpg/.test(await p.getAttribute('[data-aph="4"] img', 'src')), 'updated while open: still this copy\'s photos: ' + JSON.stringify(calls.slice(-2)) + await p.getAttribute('[data-aph="4"] img', 'src')); version = 4;
  await p.click('[data-aph="0"]'); await p.waitForSelector('.lbx'); expect(/1 of 3|1 \/ 3/.test(await p.locator('.lbx').innerText()), 'the shared photo viewer: ' + await p.locator('.lbx').innerText()); await p.keyboard.press('Escape');
  expect(await wide(p) <= 0, 'no sideways scroll at 390: ' + await wide(p));
  await p.evaluate(() => scrollTo(0, 0)); await p.screenshot({ path: 'area_page_seller_light.png', fullPage: true });
  // Tim's details along the foot (onboarding/src/contact-bar.js, 30 Dec 2026), in view all the way down; how it behaves is save-contact.test.js's
  const cbar = p => p.evaluate(() => { const b = document.querySelector('#cbar'); if (!b) return ''; const r = b.getBoundingClientRect(); return Math.abs(r.bottom - innerHeight) < 2 && b.contains(document.elementFromPoint(r.width / 2, r.top + r.height / 2)) ? b.innerText.replace(/\s+/g, ' ').trim() : 'out of view'; });
  for (const y of [0, 0.5, 1]) { await p.evaluate(y => scrollTo(0, document.documentElement.scrollHeight * y), y); await p.waitForTimeout(80); expect(await cbar(p) === 'Rb Agent 021 000 0000 Call Save', 'his details in view at ' + y + ': ' + await cbar(p)); }
  expect(await p.getAttribute('#cbarGo', 'href') === SB + '/functions/v1/contact-card/rb-agent.vcf' && await p.evaluate(() => Math.abs(document.querySelector('.afoot').getBoundingClientRect().bottom - document.querySelector('#cbar').getBoundingClientRect().top) <= 1), 'Save opens his contact card, and the page ends above the bar');
  await p.reload(); await p.waitForSelector('.arp'); expect(p.url() === PORTAL + LINK && calls.filter(c => c.q.action === 'open').length === 2, 'a reload opens the same link again');
  expect(await p.evaluate(c => !JSON.stringify(Object.assign({}, localStorage, sessionStorage)).includes(c), CODE), 'the code is not kept on the device');
  await p.context().close();

  // the buyer's versions
  content = buyer; p = await mk({ colorScheme: 'dark' }); await p.goto(PORTAL + LINK); await p.waitForSelector('.arp'); t = await txt(p);
  expect(await p.locator('[data-abook]').count() === 0 && !/book a time|written appraisal in your hands/i.test(t) && !/Yours|your home/.test(t) && t.includes('No. 1') && t.includes('than No. 1'), 'a buyer\'s report: no booking link, and the home named, never "yours"');
  expect(await wide(p) <= 0, 'dark, 390: no sideways scroll'); await p.screenshot({ path: 'area_page_buyer_dark.png', fullPage: true });
  content = Object.assign({}, buyer, { booking: 'https://book.example.com/rb' }); await p.reload(); await p.waitForSelector('.arp'); expect(await p.locator('[data-abook]').count() === 0, 'even a copy that held one would never show a buyer a booking link');
  content = own; await p.reload(); await p.waitForSelector('.arp'); t = await txt(p);
  expect(t.includes('I act for the sellers of 1 Rb Street, so this report gives facts only. A lawyer, lender or registered valuer can advise you independently.'), 'Tim\'s own listing: who he acts for');
  expect(t.includes('within 20% of 1 Rb Street') && t.includes('96 m² to 144 m²') && !/600,000 and|Sales between/.test(t) && await p.locator('.mk-shade, .mk-band').count() === 0, 'chosen by floor area, with no price range anywhere: ' + t.slice(0, 900));
  await p.context().close();

  // before the page is copied to the portal's own address, and on a computer
  onPortal = false; content = base; p = await mk({ viewport: { width: 1280, height: 900 } }); calls = []; await p.goto(PORTAL + LINK); await p.waitForSelector('.arp'); expect(p.url() === PK + LINK && calls.length >= 1 && calls[0].q.code === CODE, 'the page only on packages: the link still opens: ' + p.url());
  expect(await cbar(p) === 'Rb Agent McGuire Real Estate 021 000 0000 rb-agent@example.com Save my contact', 'his details on a computer: ' + await cbar(p));
  expect(await wide(p) <= 0, '1280: no sideways scroll'); await p.screenshot({ path: 'area_page_seller_wide.png', fullPage: true }); onPortal = true; await p.context().close();

  // links that open nothing
  p = await mk(); const plain = [];
  for (const u of ['/area/1-rb-street-Rb3kX9aB4cD7eZ', '/area/' + CODE, '/area/rb-short', '/area/', '/area', '/area/1-rb%20street-' + CODE, '/area/x/y-' + CODE]) { calls = []; await p.goto(PORTAL + u); await p.waitForFunction(() => /isn't working|Something/.test(document.body.innerText)); plain.push(await txt(p)); if (!/eZ$/.test(u)) expect(!calls.length, 'badly shaped: nothing is asked: ' + u); }
  reply = { ok: false, reason: 'closed' }; await p.goto(PORTAL + LINK); await p.waitForFunction(() => /isn't working/.test(document.body.innerText)); plain.push(await txt(p));
  expect(new Set(plain).size === 1 && /This link isn't working\s+Ask Tim for a new one\./.test(plain[0]), 'unknown, turned off and badly shaped: one plain page: ' + JSON.stringify([...new Set(plain)]));
  expect(!(await p.$('#cbar')), 'a link that opens nothing has no bar');
  await p.screenshot({ path: 'area_page_dead.png' });
  reply = { ok: false, reason: 'error' }; await p.goto(PORTAL + '/area-report/#x'); await p.goto(PORTAL + LINK); await p.waitForSelector('#again'); expect(/Something went wrong/.test(await txt(p)), 'a fault is never told as a dead link');
  reply = null; await p.click('#again'); await p.waitForSelector('.arp'); expect(true, 'Try again opens it');
  reply = { ok: false, reason: 'busy_network' }; await p.goto(PORTAL + '/area-report/'); await p.goto(PORTAL + LINK); await p.waitForSelector('#again'); expect(/Very busy just now/.test(await txt(p)), 'busy'); reply = null;
  await p.context().close();

  // a page a robot loads without running its script asks nothing
  p = await mk({ javaScriptEnabled: false }); calls = []; await p.goto(PORTAL + '/area-report/#1-rb-street-' + CODE); expect(!calls.length, 'loaded without its script: no visit'); await p.context().close();
  await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { errs.push('crash: ' + e.stack); console.log(JSON.stringify({ errs }, null, 1)); process.exit(1); });
