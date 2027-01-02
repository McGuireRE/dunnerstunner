// The Dunedin market report's page (140): market-report/index.html, built by build-market-report.py, with a fake door and invented sales only (made by a
// formula in real suburb names: no real sale). Checks: the link /market/<code> through the shell and back to its own address; a page of its own
// (noindex, no referrer, no Google fonts, no portal script for a reader); the two dead links; part two for someone who has the sales report, its tabs both
// ways, its suburb carried over, and everyone else sent to the report; the sales report's own tab only while Tim has it on; the report over a year
// that isn't a calendar one; every suburb, kind and split drawn with no broken figure; Tim's words only as shown, never read as code; "Ask Tim to call me"
// both ways in; Tim's view: saves as he types, shows readers only on his tap, never writes over another screen, the switches and a new link asked twice, and
// nothing without a sign-in; 320, 390 and 1280 px with no sideways scroll, light and dark. Shots: out/market_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), read = (...p) => fs.readFileSync(path.join(ROOT, ...p), 'utf8'), errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); };
const PORTAL = 'https://portal.dunnerstunner.co.nz', PK = 'https://packages.dunnerstunner.co.nz', CODE = 'Rb3kX9aB4cD7eF', TOK = 'Zq3_kX9-aB4cD7eF0gH2iJ5kL8mN1oP6qR9sT3uV7wX';
const pg = read('market-report', 'index.html'), sr = read('sales-report', 'index.html'), shell = read('404.html'), SB = /url: '(https:\/\/[a-z0-9]+\.supabase\.co)'/.exec(pg)[1];
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
// invented sales: a fixed random walk over sizes, kinds and suburbs, a little dearer with each month when rise is given
function figures(from, rise) {
  let z = 7; const rnd = () => (z = (z * 16807) % 2147483647) / 2147483647, subs = ['Saint Kilda', 'Mosgiel', 'Roslyn', 'Saint Clair', 'Pine Hill suburbs', 'Brockville', 'Port Chalmers', 'Middlemarch'], rows = [], d0 = Date.parse(from + 'T00:00:00Z'), end = new Date(d0); end.setUTCMonth(end.getUTCMonth() + 13); const days = (end - d0) / 864e5;
  for (let i = 0; i < 1100; i++) { const t = Math.floor(rnd() * days), s = subs[Math.floor(rnd() * (i % 9 ? 7 : 8))], k = 'HHHHHTUA'[Math.floor(rnd() * 8)], f = Math.round(k === 'H' ? 80 + rnd() * 160 : 45 + rnd() * 80), b = Math.max(1, Math.min(6, Math.round(f / 42 + rnd()))), l = k === 'H' ? Math.round(250 + rnd() * 1000) : k === 'T' ? 200 : null;
    rows.push([t, Math.round(Math.exp(13.2 + 0.75 * Math.log(f / 125) + subs.indexOf(s) * 0.03 + (rise || 0) * t / days + (rnd() - .5) * .25) / 1000) * 1000, s, i % 17 ? b : null, i % 3 ? 1 + (b > 3) : null, i % 19 ? f : null, l, k, i % 7 ? Math.round(5 + rnd() * rnd() * 140) : null]); }
  rows.sort((a, b) => a[0] - b[0]); const mo = i => { const x = new Date(d0); x.setUTCMonth(x.getUTCMonth() + i); return x.toISOString().slice(0, 10); };
  return { from, to: new Date(end - 864e5).toISOString().slice(0, 10), rows, months: Array.from({ length: 13 }, (_, i) => ({ area: 'Dunedin', month: mo(i), median: 600000 + i * 1000, lower_quartile: 500000, upper_quartile: 720000, sales: 180 + i, days_to_sell: 40 - i, bands: [] })) };
}
const today = '2026-12-31', day = n => new Date(Date.parse(today) - n * 864e5).toISOString().slice(0, 10), contact = { name: 'Rb Agent', licence: 'Licensed REAA 2008 (RB)', phone: '021 000 0000', email: 'rb-agent@example.com', photo_path: 'profile/rb.jpg' };
const srRows = Array.from({ length: 30 }, (_, i) => ['00000000-0000-4000-8000-' + String(i + 1).padStart(12, '0'), i + 1 + ' Rb Street', i % 2 ? 'Roslyn' : 'Mosgiel', day(3 + i * 9), 480000 + i * 9000, 3, 100 + i, 500, 20, 0]);
(async () => {
  const b = await chromium.launch({ args: ['--no-sandbox'] });
  let again = 0, on = true, part = true, F = figures('2025-12-01'), notes = { open: { text: 'Rb <b>opening</b> words.\n\nA second line.', on: '2027-01-03' }, time: { text: 'Rb on time.', on: '2027-01-03' } }, calls = [], reply = null, rpcs = [], T = null, rpcReply = null;
  const mk = async (o, store) => {
    const c = await b.newContext(Object.assign({ viewport: { width: 390, height: 844 } }, o || {})); c.setDefaultTimeout(8000); await c.grantPermissions(['clipboard-read', 'clipboard-write']);
    if (store) await c.addInitScript(s => { if (!sessionStorage.getItem('rbset')) { sessionStorage.setItem('rbset', '1'); Object.keys(s).forEach(k => localStorage.setItem(k, s[k])); } }, store);
    await c.route('**/*', async r => {
      const u = new URL(r.request().url()), j = a => r.fulfill({ status: 200, contentType: 'application/json', headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' }, body: JSON.stringify(a) });
      if (u.origin === SB) {
        if (r.request().method() === 'OPTIONS') return j({});
        const door = (/\/functions\/v1\/([a-z-]+)$/.exec(u.pathname) || [])[1];
        if (door) { const q = r.request().postDataJSON(); calls.push([door, q, r.request().headers().referer || '']); if (reply && q.action !== 'part') return j(reply);
          if (door === 'sales-report') return j(q.action === 'report' ? { ok: true, first_name: 'Robin', from: day(365), to: today, rows: srRows, groups: [], look: { contact }, more: {}, texts: { on: false } } : q.action === 'more' ? { ok: true, more: { call: true } } : { ok: true, from: day(365), to: today, homes: 30, median: 600000, days: 20, suburbs: { Roslyn: 15, Mosgiel: 15 }, groups: [], look: { contact }, stamp: '1.a' });
          if (q.action === 'part') return j({ ok: true, on: part });
          if (q.code ? q.code === CODE && on : part && (q.report === TOK || q.from === 'newsletter')) return j(q.action === 'call' ? again-- > 0 ? { ok: false, reason: 'again' } : { ok: true } : { ok: true, figures: F, notes, contact, stamp: '1.a' });
          return j({ ok: false, reason: 'closed' }); }
        return r.fulfill({ status: 200, contentType: 'image/png', body: PNG });
      }
      if (/supabase-js/.test(u.href)) return r.fulfill({ status: 200, contentType: 'text/javascript', body: `window.supabase={createClient:()=>({auth:{storageKey:'rb-auth',getSession:async()=>({data:{session:localStorage.getItem('rb-auth')?{access_token:'x.e30.x',user:{email:'rb-agent@example.com',factors:[]}}:null}})},rpc:(f,a)=>window.rbRpc(f,a||{})})};` });
      const f = path.join(ROOT, u.pathname); if (/\.(woff2|png|jpg|js)$/.test(u.pathname) && fs.existsSync(f)) return r.fulfill({ status: 200, contentType: { js: 'text/javascript', jpg: 'image/jpeg', png: 'image/png', woff2: 'font/woff2' }[u.pathname.split('.').pop()], headers: { 'access-control-allow-origin': '*' }, body: fs.readFileSync(f) });
      if (u.origin !== PORTAL && u.origin !== PK) return r.abort();
      if (u.pathname === '/market-report/' || u.pathname === '/sales-report/') return r.fulfill({ status: 200, contentType: 'text/html', body: u.pathname === '/market-report/' ? pg : sr });
      return r.fulfill({ status: 404, contentType: 'text/html', body: shell });
    });
    await c.exposeFunction('rbRpc', (f, a) => { rpcs.push([f, a]); if (rpcReply) { const x = rpcReply; rpcReply = null; return x; } const n = T && a.p_place ? T.notes[a.p_place] : null;
      if (!T) return { data: null, error: { message: 'Not allowed' } }; if (f === 'agent_market_report') return { data: JSON.parse(JSON.stringify(T)), error: null };
      if (f === 'agent_market_report_note') { if (n.draft !== a.p_text) { if (n.draft !== a.p_was) return { data: { ok: false, reason: 'changed', draft: n.draft }, error: null }; n.draft = a.p_text; } return { data: { ok: true }, error: null }; }
      if (f === 'agent_market_report_show') { if (n.draft !== a.p_text) return { data: { ok: false, reason: 'changed', draft: n.draft }, error: null }; n.shown = n.draft; return { data: { ok: true }, error: null }; }
      if (a.p_do === 'new') T.code = 'RbNewCode12345'; if (/^(on|off)$/.test(a.p_do)) T.on = a.p_do === 'on'; if (/^(join|part)$/.test(a.p_do)) T.in_report = a.p_do === 'join'; return { data: { ok: true, code: T.code, on: T.on, in_report: T.in_report }, error: null }; });
    const p = await c.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); return p;
  };
  const wide = p => p.evaluate(() => document.documentElement.scrollWidth - innerWidth), T_ = (p, s) => p.evaluate(x => document.querySelector(x).innerText, s), ready = p => p.waitForSelector('#page:not([hidden]) #csky svg');

  // the file
  expect(/noindex/.test(pg) && /name="referrer" content="no-referrer"/.test(pg) && !/og:|fonts\.google|portal\.js|sw\.js/.test(pg), 'a page of its own, for no search engine');
  const own = ['market-report.html', 'market-report.js', 'market-write.js', 'market-deep.js', 'market-stats.js'].map(f => read('onboarding', 'src', f)).join(''); expect(!/\u2014/.test(own), 'no em dash'); expect(!/St Clair|auction|deadline sale[^"]/i.test(pg.slice(pg.indexOf('<body>'), pg.indexOf('<script>', pg.indexOf('<body>')))), 'nothing compares ways of selling');

  // the link
  let p = await mk(); await p.goto(PORTAL + '/market/' + CODE); await ready(p);
  expect(p.url() === PORTAL + '/market/' + CODE, 'the link keeps its own address: ' + p.url());
  expect(calls.filter(c => c[1].action === 'open').length === 1 && calls[0][1].code === CODE && !calls[0][2], 'one open, no referrer: ' + JSON.stringify(calls));
  expect(/ in 2026(: a balanced market)?$/.test(await T_(p, '#h1')) && /balanced/.test(await T_(p, '#h1')) === /^Plenty of opportunity\. Every/.test(await T_(p, '#h1s')), 'a calendar year is called 2026: ' + await T_(p, '#h1')); expect((await p.textContent('#about1')).includes('from 1 December 2025 to the end of December 2026') && (await T_(p, '#shsay')).startsWith('July to December against January to June'), 'its months said');
  expect(!(await p.isVisible('#parts')) && !(await p.isVisible('#tbar')) && !(await p.isVisible('#suball')), 'the link is the market alone: no tabs, nothing of Tim\'s');
  expect((await p.evaluate(() => document.querySelector('[data-note=open] .txt').textContent)) === notes.open.text && !(await p.isVisible('[data-note=year]')) && (await T_(p, '[data-note=time]')).includes('Rb’s view, 3 January 2027'), 'his words as shown, as plain text, and an empty place takes no room');
  // every suburb, kind, bedroom count, split and compare: no broken figure
  const bad = await p.evaluate(async () => { const o = [], $ = i => document.getElementById(i), look = w => { const t = document.querySelector('main').innerText + [...document.querySelectorAll('main svg')].map(s => s.outerHTML).join(''), m = /.{0,30}(NaN|undefined|Infinity|null).{0,20}/.exec(t); if (m) o.push(w + ': ' + m[0]); }, z = ms => new Promise(r => setTimeout(r, ms));
    for (const s of [...$('hs').options].map(x => x.value)) { $('hs').value = s; $('hs').dispatchEvent(new Event('change')); await z(130); look(s); }
    for (const k of $('hk').querySelectorAll('button')) for (const n of [0, 2, 4]) for (const f of [40, 130, 320]) { k.click(); $('hb').querySelectorAll('button')[n].click(); $('hfl').value = f; $('hfl').dispatchEvent(new Event('input')); await z(125); look(k.innerText + n + f); }
    for (const d of $('dim').querySelectorAll('button')) for (const m of $('mea').querySelectorAll('button')) { d.click(); m.click(); look(d.innerText + m.innerText); } for (const t of $('tpick').querySelectorAll('button')) { t.click(); look(t.innerText); } $('pmore').click(); $('tmore').click(); document.querySelectorAll('#ptab th button').forEach(x => 0); look('all'); return o; });
  expect(!bad.length, 'a broken figure: ' + bad.slice(0, 4).join(' | '));
  for (const w of [320, 390, 1280]) { await p.setViewportSize({ width: w, height: 844 }); await p.waitForTimeout(350); expect(await wide(p) <= 0, 'sideways scroll at ' + w + ': ' + await wide(p)); }
  await p.setViewportSize({ width: 390, height: 844 });
  // the look a reader has chosen: elegant to start, fun on a tap, remembered, and shared with the other tab both ways
  expect(await p.evaluate(() => document.documentElement.dataset.look) === 'elegant' && !(await p.$('.wxs')) && await T_(p, '#kick') === 'dunnerstunner sales analysis', 'elegant to start, and its name on the link');
  await p.click('[data-look-btn]'); await p.waitForSelector('.wxs', { state: 'attached' }); const fun = await p.evaluate(() => ({ h: getComputedStyle(document.querySelector('#h1')).fontFamily, bg: getComputedStyle(document.body).backgroundColor, sky: document.querySelector('#hero').dataset.sky, on: document.querySelectorAll('#poster .scene.on').length, pic: getComputedStyle(document.querySelector('.hero .pic')).display }));
  expect(/Anybody/.test(fun.h) && fun.bg === 'rgb(255, 246, 224)' && /^[012]$/.test(fun.sky) && fun.on === 1 && fun.pic === 'none', 'the fun look: ' + JSON.stringify(fun));
  for (const w of [320, 390, 1280]) { await p.setViewportSize({ width: w, height: 844 }); await p.waitForTimeout(350); expect(await wide(p) <= 0, 'fun, sideways scroll at ' + w + ': ' + await wide(p)); } await p.setViewportSize({ width: 390, height: 844 });
  await p.reload(); await ready(p); expect(await p.evaluate(() => document.documentElement.dataset.look) === 'fun', 'the look is remembered'); await p.click('[data-look-btn]'); expect(await p.evaluate(() => document.documentElement.dataset.look) === 'elegant', 'and back');
  { const c = await mk({}, { mreSalesReport: TOK, 'ds-look': 'fun' }); await c.goto(PORTAL + '/market-report/'); await ready(c); expect(await c.evaluate(() => document.documentElement.dataset.look) === 'fun' && await T_(c, '#parts a[aria-current]') === 'dunnerstunner sales analysis' && !(await c.isVisible('#kick')), 'the tab opens in the look chosen on the report');
    await c.click('[data-look-btn]'); await c.click('#parts a'); await c.waitForSelector('#partM'); expect(await c.evaluate(() => document.documentElement.dataset.look) === 'elegant' && await c.textContent('#partM') === 'dunnerstunner sales analysis', 'and the report opens in the look chosen here'); await c.context().close(); }
  // the call
  await p.click('#ask'); await p.click('#ago'); expect((await T_(p, '#aerr')).includes('first and last name') && !calls.some(c => c[1].action === 'call'), 'the call is checked on the page first');
  await p.fill('#afn', 'Robin'); await p.fill('#aln', 'Rbtest'); await p.fill('#amo', '021 000 0001'); await p.fill('#aem', 'robin@example.com'); await p.click('#ago'); await p.waitForSelector('#asked:not([hidden])');
  const cl = calls.find(c => c[1].action === 'call'); expect(cl && cl[0] === 'market-report' && cl[1].code === CODE && cl[1].home.k === 'A' && cl[1].website === '' && (await T_(p, '#asked')).startsWith('Thanks. Rb will call you soon.'), 'the call goes with their home: ' + JSON.stringify(cl));
  await p.reload(); await ready(p); expect(!(await p.isVisible('#ask')) && await p.isVisible('#asked'), 'asked already: not offered twice'); await p.click('#reask'); expect(await p.isVisible('#amo') && !(await p.isVisible('#asked')), 'a wrong number can be put right'); await p.reload(); await ready(p); expect(await p.isVisible('#ask'), 'and it is offered again');
  // a page left open since yesterday: a new stamp, and the ask still goes
  p = await mk(); await p.goto(PORTAL + '/market/' + CODE); await ready(p); await p.click('#ask'); await p.fill('#afn', 'Robin'); await p.fill('#aln', 'Rbtest'); await p.fill('#amo', '021 000 0001'); await p.fill('#aem', 'robin@example.com'); await p.waitForTimeout(3600); again = 1; calls = []; await p.click('#ago'); await p.waitForSelector('#asked:not([hidden])');
  expect(calls.map(c => c[1].action).join() === 'call,open,call', 'a stale stamp is changed and sent again: ' + calls.map(c => c[1].action));
  // thin and odd figures: few of a kind, and land on no townhouse
  { const full = F; F = Object.assign({}, full, { rows: full.rows.filter((r, i) => r[7] !== 'A' || i < 40).map(r => r[7] === 'T' ? Object.assign(r.slice(), { 6: null }) : r) }); p = await mk(); await p.goto(PORTAL + '/market/' + CODE); await ready(p); await p.click('#hk button[data-v=A]'); await p.waitForTimeout(200);
    const t = await T_(p, '#home'); expect(/Too few apartments have sold/.test(t) && !/Infinity|NaN|\$0,000/.test(t) && !/^0 homes/.test(await T_(p, '#endsay')), 'too few to compare is said: ' + t.slice(0, 300)); await p.click('#dim button[data-v=kind]'); expect(!/A townhouse/.test(await p.innerHTML('#ceff')), 'what the model can\'t tell apart is left out, never shown as 0%');
    F = Object.assign({}, full, { rows: full.rows.map(r => r[7] === 'A' ? Object.assign(r.slice(), { 3: null, 5: null }) : r) }); p = await mk(); await p.goto(PORTAL + '/market/' + CODE); await ready(p); await p.click('#hk button[data-v=A]'); await p.waitForTimeout(150); const u = await T_(p, '#hsay'); expect(/apartments like yours sold across Dunedin\.$/.test(u), 'no sizes recorded: none said: ' + u); F = full; }
  { const full = F; F = Object.assign({}, full, { rows: full.rows.map(r => Object.assign(r.slice(), { 5: null })) }); p = await mk(); await p.goto(PORTAL + '/market/' + CODE); await p.waitForFunction(() => /aren’t ready/.test(document.body.innerText)); F = full; }
  // dead links
  for (const [u, n] of [['/market/Rb3kX9aB4cD7eZ', 1], ['/market/nope', 0], ['/market/', 0], ['/portal/market/x/y', 0]]) { calls = []; p = await mk(); await p.goto((u.startsWith('/portal') ? PK : PORTAL) + u); await p.waitForFunction(() => /isn’t working/.test(document.body.innerText)); expect(calls.length === n, u + ': ' + calls.length + ' calls'); }
  p = await mk(); reply = { ok: false, reason: 'error' }; await p.goto(PORTAL + '/market/' + CODE); await p.waitForSelector('#again'); reply = null; await p.click('#again'); await ready(p);

  // part two, from the report
  calls = []; p = await mk({}, { mreSalesReport: TOK }); await p.goto(PORTAL + '/sales-report/#roslyn'); await p.waitForSelector('#parts:not([hidden])'); expect(await wide(p) <= 0, 'the report with its tabs: no sideways scroll'); await p.screenshot({ path: path.join(__dirname, 'out', 'market_report_tab_390.png') });
  await p.click('#partM'); await ready(p); expect(p.url() === PORTAL + '/market-report/' && await p.isVisible('#parts') && await p.inputValue('#hs') === 'Roslyn', 'part two opens on the suburb they were looking at: ' + p.url() + await p.inputValue('#hs'));
  const op = calls.find(c => c[0] === 'market-report' && c[1].action === 'open'); expect(op[1].report === TOK && !op[1].code, 'with their own report link');
  await p.click('#ask'); expect(await p.locator('#askf input').count() === 1, 'their report knows them: only a mobile is asked'); await p.fill('#amo', '021 000 0001'); await p.click('#ago'); await p.waitForSelector('#asked:not([hidden])'); const mo = calls[calls.length - 1]; expect(mo[0] === 'sales-report' && mo[1].action === 'more' && mo[1].call === true && mo[1].token === TOK, 'and it is the report\'s own ask');
  await p.screenshot({ path: path.join(__dirname, 'out', 'market_part_end_390.png') });
  await p.click('#parts a'); await p.waitForSelector('#chart, .subs'); expect(p.url().startsWith(PORTAL + '/sales-report/'), 'and back to part one');
  part = false; p = await mk({}, { mreSalesReport: TOK }); await p.goto(PORTAL + '/sales-report/'); await p.waitForSelector('.subs'); await p.waitForTimeout(400); expect(!(await p.isVisible('#parts')), 'switched off: the report is as it was'); await p.goto(PORTAL + '/market-report/'); await p.waitForFunction(() => /isn’t open just now/.test(document.body.innerText)); part = true;
  p = await mk(); await p.goto(PORTAL + '/sales-report/'); await p.waitForSelector('#wall'); await p.waitForTimeout(300); expect(!(await p.isVisible('#parts')), 'no tabs before the sign-up'); await p.goto(PORTAL + '/market-report/'); await p.waitForURL('**/sales-report/'); 
  p = await mk({}, { mreSalesReader: 'newsletter' }); await p.goto(PORTAL + '/market-report/'); await ready(p); await p.click('#ask'); expect(await p.locator('#askf input:not([tabindex])').count() === 4, 'a reader of his emails gives a name, mobile and email');

  // another year, rising
  F = figures('2026-05-01', .2); p = await mk({ viewport: { width: 1280, height: 900 }, colorScheme: 'dark' }); await p.goto(PORTAL + '/market/' + CODE); await ready(p);
  expect(await T_(p, '#h1') === 'Dunedin prices rose over the year to May 2027', 'a year that isn\'t a calendar one: ' + await T_(p, '#h1')); expect((await T_(p, '#ysay')).includes('March to May came in') && (await T_(p, '#ysay')).includes('above June to August') && /June to August: median/.test(await p.innerHTML('#cmini')) && (await T_(p, '#shsay')).startsWith('December to May against June to November'), 'its quarters and halves said: ' + await T_(p, '#ysay'));
  await p.screenshot({ path: path.join(__dirname, 'out', 'market_dark_1280.png'), fullPage: true }); F = figures('2025-12-01');

  // Tim's side
  p = await mk(); await p.goto(PORTAL + '/market-report/#write'); await p.waitForFunction(() => /Open the portal first/.test(document.body.innerText)); expect(!rpcs.length, 'no sign-in: nothing is asked for');
  const N = {}; ['open', 'year', 'kinds', 'features', 'places', 'time', 'end'].forEach(k => { N[k] = { draft: k === 'open' ? 'Rb draft' : '', shown: '', shown_at: null }; }); T = { code: CODE, on: false, in_report: false, figures: F, contact, notes: N };
  p = await mk({}, { 'rb-auth': '1' }); await p.goto(PORTAL + '/market-report/#write'); await ready(p); await p.waitForSelector('#n-open');
  expect(await p.inputValue('#n-open') === 'Rb draft' && /don’t see this yet/.test(await T_(p, '#s-open')) && !(await p.isVisible('#b-year')) && !(await p.isVisible('#tcopy')), 'his suggested words wait, unseen');
  await p.screenshot({ path: path.join(__dirname, 'out', 'market_write_390.png') });
  await p.fill('#n-open', 'Rb new words'); await p.waitForFunction(() => /don’t see this yet/.test(document.querySelector('#s-open').innerText)); await p.waitForTimeout(900); expect(N.open.draft === 'Rb new words' && N.open.shown === '', 'saved as he types, for him alone');
  await p.click('#tread'); expect(!(await p.isVisible('[data-note=open]')), 'as a reader: not there yet'); await p.click('#tread'); await p.click('#b-open'); await p.waitForFunction(() => /Readers see these words/.test(document.querySelector('#s-open').innerText)); expect(N.open.shown === 'Rb new words', 'shown on his tap');
  await p.fill('#n-open', 'Rb straight away'); await p.click('#b-open'); await p.waitForFunction(() => /Readers see these words/.test(document.querySelector('#s-open').innerText)); expect(N.open.shown === 'Rb straight away', 'a tap before it has saved still shows exactly what is there');
  N.year.draft = 'Rb from his laptop'; await p.fill('#n-year', 'Rb from his phone'); await p.waitForSelector('#s-year [data-a=other]'); expect(N.year.draft === 'Rb from his laptop', 'another screen\'s words are not written over'); await p.click('#s-year [data-a=mine]'); await p.waitForTimeout(300); expect(N.year.draft === 'Rb from his phone', 'he picks');
  await p.click('#jump a'); await p.waitForTimeout(150); expect(p.url().endsWith('#write'), 'a section link keeps his view');
  await p.fill('#n-end', 'Rb goodbye'); await p.evaluate(() => { Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); }); await p.waitForTimeout(150); expect(N.end.draft === 'Rb goodbye', 'leaving the app saves at once'); await p.evaluate(() => { delete document.hidden; });
  rpcReply = { data: null, error: { message: 'fetch failed' } }; await p.fill('#n-time', 'Rb offline'); await p.waitForFunction(() => /Trying again/.test(document.querySelector('#s-time').innerText)); await p.waitForTimeout(4400); expect(N.time.draft === 'Rb offline', 'tried again by itself');
  await p.check('#tjoin'); await p.waitForFunction(() => /in the dunnerstunner report now/.test(document.querySelector('#tsaid').innerText)); await p.check('#ton'); await p.waitForSelector('#tcopy'); expect(T.in_report && T.on, 'two switches'); await p.click('#tcopy'); await p.waitForTimeout(100); expect(await p.evaluate(() => navigator.clipboard.readText()) === PORTAL + '/market/' + CODE, 'the link copied');
  await p.click('#tnew'); expect(T.code === CODE && /won’t be able to open it/.test(await T_(p, '#tsaid')), 'a new link is asked twice'); await p.click('#tnew'); await p.waitForFunction(() => /RbNewCode12345/.test(document.querySelector('#tbar').innerText)); expect(await wide(p) <= 0, 'his view: no sideways scroll'); await p.screenshot({ path: path.join(__dirname, 'out', 'market_write_on_390.png') });
  await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(errs, e); process.exit(1); });
