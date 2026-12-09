// Walks the demo (made-up church) at phone width as each kind of person, and fails on any page error or sideways scroll.
// Run: node cornerstone/tests/hub.test.js   (set SHOTS=dir to keep pictures)
const path = require('path'), http = require('http'), fs = require('fs');
const { chromium } = require(process.env.PLAYWRIGHT || '/opt/npm-tools/node_modules/playwright');
const root = path.join(__dirname, '..'), shots = process.env.SHOTS;
const types = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.webmanifest': 'application/manifest+json' };
const srv = http.createServer((q, s) => { let f = decodeURIComponent(q.url.split('?')[0]); if (f.endsWith('/')) f += 'index.html';
  fs.readFile(path.join(root, f), (e, b) => { if (e) { s.writeHead(404); s.end() } else { s.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' }); s.end(b) } }) });
(async () => {
  await new Promise(r => srv.listen(0, r)); const url = 'http://localhost:' + srv.address().port + '/?demo';
  const browser = await chromium.launch({ channel: 'chrome' }), errs = [], notes = [];
  const run = async (scheme) => {
    const page = await browser.newPage({ viewport: { width: 390, height: 844 }, colorScheme: scheme, deviceScaleFactor: 2 });
    page.on('pageerror', e => errs.push(String(e))); page.on('console', m => { if (m.type() == 'error') errs.push(m.text()) });
    await page.goto(url); await page.waitForSelector('nav button');
    const wide = async tag => { const w = await page.evaluate(() => document.documentElement.scrollWidth); if (w > 390) errs.push(tag + ' scrolls sideways: ' + w) };
    const shot = async name => { await wide(name); if (!(shots && scheme == 'light')) return;
      const st = await page.addStyleTag({ content: 'nav{position:static!important}#toast{display:none!important}body{padding-bottom:0!important}' });
      await page.screenshot({ path: path.join(shots, name + '.png'), fullPage: true }); await st.evaluate(n => n.remove()) };
    const tab = async t => { await page.click(`nav button[data-v="${t}"]`); await page.waitForTimeout(60) };
    const as = async name => { const v = await page.$eval('[data-c=demoas]', (s, n) => [...s.options].find(o => o.text.startsWith(n)).value, name); await page.selectOption('[data-c=demoas]', v); await page.waitForTimeout(120) };
    const has = async (t, want = true) => { const ok = (await page.locator('#app').innerText()).includes(t); if (ok != want) errs.push((want ? 'missing: ' : 'should not show: ') + t) };
    const fill = async (k, v) => page.fill(`#dlg [name="${k}"]`, v);
    const ok = async () => { await page.click('#dlg button.pri'); await page.waitForTimeout(150) };

    // webmaster: every page
    await shot('1-home'); await has('My next duties'); await has('Needs attention');
    await tab('roster'); await shot('2-roster'); await has('Sunday service'); await has('Weekly clean');
    await page.click('.filters button[data-g="kids"]'); await page.waitForTimeout(60); await shot('3-roster-kids'); await has("Kids' programme leader");
    await page.click('button[data-a="edit"]'); await page.waitForTimeout(60); await shot('4-edit-roster'); await has("Who's on");
    // vetting guard: Fern's vetting has lapsed, so she is greyed out for Creche
    const dis = await page.$eval('select[data-role="creche"]', s => [...s.options].filter(o => o.disabled).map(o => o.text).join('|')); if (!/Fern/.test(dis)) errs.push('lapsed vetting not blocked: ' + dis);
    await page.click('button[data-a="back"] >> nth=0');
    await tab('sops'); await shot('5-howto'); await has('Cleaning the church building');
    await page.click('.line.tap >> nth=0'); await page.waitForTimeout(60); await shot('6-howto-open');
    await page.click('button[data-a="editsop"]'); await page.waitForTimeout(60); await shot('7-howto-edit'); await page.fill('#st', 'Morning tea, updated'); await page.click('button[data-a="savesop"]'); await page.waitForTimeout(200); await has('Morning tea, updated');
    await page.click('button[data-a="sopactive"]'); await ok(); await has('Removed guides');
    await page.click('button[data-a="newsop"]'); await page.fill('#st', 'Locking up'); await page.fill('#sbd', 'Check every door. See https://example.com/keys for the key list.'); await page.click('button[data-a="savesop"]'); await page.waitForTimeout(200); await has('Locking up');
    await tab('supplies'); await shot('8-supplies'); await has('To buy'); await has('Receipts to reimburse');
    await page.click('button[data-a="newreceipt"]'); await fill('amount', '18.90'); await fill('what', 'Milk and tea'); await shot('9-receipt-form'); await ok(); await has('Milk and tea');
    await tab('more'); await shot('10-more');
    for (const s of ['songs', 'away', 'people', 'groups', 'hall', 'vetting', 'settings']) { await tab('more'); await page.click(`[data-a="go"][data-s="${s}"]`); await page.waitForTimeout(80); await shot('11-' + s) }
    // groups: add a group, a duty, then remove the duty
    await tab('more'); await page.click('[data-s="groups"]'); await page.click('button[data-a="editgroup"][data-id="new"]'); await fill('name', 'Welcome team'); await ok(); await has('Welcome team');
    await page.click('.card:has(h2:text("Welcome team")) button[data-a="editduty"]'); await fill('label', 'Door greeter'); await ok(); await has('Door greeter');
    await page.click('.card:has(h2:text("Welcome team")) .line button[data-a="editduty"]'); await page.uncheck('#dlg [name="active"]'); await ok(); await has('removed');
    // hall: clash warning
    await tab('more'); await page.click('[data-s="hall"]'); await page.click('button[data-a="editbooking"][data-id="new"]');
    const d0 = await page.evaluate(() => S.bookings[0].date); await fill('title', 'Clashing booking'); await fill('date', d0); await fill('start_time', '19:00'); await fill('end_time', '20:00'); await ok(); await has('That overlaps', false);
    if (!(await page.locator('#dlg').innerText()).includes('overlaps')) errs.push('no clash warning'); await page.click('#dlgx');
    // vetting: link the unlinked record
    await tab('more'); await page.click('[data-s="vetting"]'); await has('Not linked to a person yet'); await page.selectOption('[data-c=vetlink]', { index: 1 }); await page.waitForTimeout(200); await has('Not linked to a person yet', false);

    // leader of kids and building: rosters own groups only, sees states not dates
    await as('Cam'); await tab('home'); await shot('12-leader-home');
    await tab('more'); await page.click('[data-s="vetting"]'); await has('vetting agent'); await has('Vetting records', false); await shot('13-leader-vetting');
    await tab('roster'); await has('Add dates for a group'); await has('Add a Sunday', false);
    await page.click('button[data-a="adddates"]'); await fill('title', 'Spring clean'); await page.selectOption('#dlg [name="n"]', '4'); await shot('14-add-dates'); await ok(); await has('Spring clean');
    await tab('supplies'); await has('Receipts to reimburse', false);

    // plain member: sees own duties, can ask for cover, cannot edit
    await as('Dee'); await tab('home'); await shot('15-member-home'); await has('Creche');
    await page.click('.line:has(b:text-is("Creche")) button[data-a="cant"] >> nth=0'); await fill('note', 'Out of town'); await ok(); await has('cover asked');
    await tab('roster'); if (await page.locator('button[data-a="edit"]').count()) errs.push('member can edit roster');
    await tab('sops'); await has('Paying invoices', false); if (await page.locator('button[data-a="newsop"]').count()) errs.push('member can add SOP');
    await tab('more'); await has('Police vetting', false);
    // someone vetted takes the cover; someone unvetted is refused
    await as('Fern'); await tab('home'); await page.click('button[data-a="take"] >> nth=0'); await page.waitForTimeout(250);
    if (!(await page.locator('#toast').innerText()).includes('police vetting')) errs.push('unvetted cover not refused');
    // treasurer
    await as('Eli'); await tab('supplies'); await has('Receipts to reimburse'); await page.click('button[data-a="paid"] >> nth=0'); await ok(); await shot('16-treasurer');
    await page.close();
  };
  await run('light'); await run('dark');
  // The real page (no ?demo) must start and offer sign-in without touching anyone's data.
  const real = await browser.newPage({ viewport: { width: 390, height: 844 } }); real.on('pageerror', e => errs.push('real: ' + e));
  await real.goto(url.replace('?demo', '')); await real.waitForSelector('#em'); if (!(await real.locator('#app').innerText()).includes('Email me a link')) errs.push('real page: no sign-in'); await real.close();
  await browser.close(); srv.close();
  console.log(JSON.stringify({ notes, "errs": errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ "errs": ['crashed: ' + (e.stack || e)] }, null, 1)); process.exit(1) });
