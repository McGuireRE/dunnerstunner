// Wide layout, step 1 (Tim, 20 December 2026): the frame, Leads and Home. Against the mock database with invented people only.
// At 900 px and up on Tim's portal pages: the menu sits in the top bar between the logo and his picture (underline on the current page),
// Leads cards are one line (person left, goals right), Home is two columns (Needs you, Start), and the lists and files use the frame too (since 1 January 2027 every page does, see portal-wide-3). Under 900 px (phone, upright tablet) everything is as before: menu at the foot, one column. A vendor page has no portal menu.
// Set SHOTS_DIR to also write the pictures for a by-eye check.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const vendorHtml = fs.readFileSync(path.join(ROOT, 'onboarding', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const SHOTS = process.env.SHOTS_DIR || ''; const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' })], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
  prelistings: [], property_offers: [], appraisal_views: [], record_shelf: [], property_notes: [], crm_contacts: [], crm_contact_methods: [] });
const wait = (p, ms) => p.waitForTimeout(ms || 700);
(async () => {
  if (SHOTS) fs.mkdirSync(SHOTS, { recursive: true });
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, h, scheme, vendor) => {
    const ctx = await b.newContext({ viewport: { width: w, height: h }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    if (vendor) await ctx.route(PK + '/onboarding/', r => r.fulfill({ contentType: 'text/html', body: vendorHtml }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(`${w} ${scheme} page: ` + e.message)); p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const rpc = async (p, name, args) => { const r = await p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]); if (r.err) errs.push(name + ': ' + r.err); return r.data || {}; };
  // a signed-in portal with seven invented people: one with three goals, one with a buy and a sell, the rest with one goal each
  const portal = async (w, h, scheme) => {
    const { ctx, p } = await mk(w, h, scheme);
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mreLeadsView', '{"view":"list"}'); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seed(), AGENT]);
    await p.goto(PB + 'leads'); await wait(p, 1000);
    const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
    const mary = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '12 Sample Road, Brighton, Dunedin', name: 'Mary Sample', phone: '021 555 0101' } });
    await rpc(p, 'agent_lead_step', { p_id: mary.id, p: { title: 'Call Mary about number 12', due_on: today } });
    await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '14 Sample Road, Brighton, Dunedin', contact_id: mary.person.contact_id } });
    await rpc(p, 'agent_lead_create', { p: { kind: 'seller', place: 'A third place, address to find', contact_id: mary.person.contact_id } });
    const ana = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '8 Invented Street, Mosgiel, Dunedin', name: 'Ana Sample' } });
    const a2 = await rpc(p, 'agent_lead_create', { p: { kind: 'buyer', place: 'Mosgiel, 3 bedrooms or more', contact_id: ana.person.contact_id } });
    await rpc(p, 'agent_lead_step', { p_id: a2.id, p: { title: 'Send her new listings', due_on: '2026-12-31' } });
    await rpc(p, 'agent_person_connect', { p_contact: ana.person.contact_id });
    const solo = [['Owen Solo', '3 Solo Street, Kenmure, Dunedin'], ['Pia Pretend', '41 Make-believe Way, Roslyn, Dunedin'], ['Quinn Quill', '7 Fictional Close, St Clair, Dunedin'], ['Rae Imagined', '19 Notional Lane, Mornington, Dunedin'], ['Sam Standin', '5 Placeholder Place, Opoho, Dunedin']];
    for (const [name, address] of solo) { const l = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address, name } }); await rpc(p, 'agent_lead_step', { p_id: l.id, p: { title: 'Ring ' + name.split(' ')[0], due_on: '2026-12-30' } }); }
    return { ctx, p };
  };
  const go = async (p, a) => { await p.goto(PB + a); await wait(p, 1300); };
  const r = (p, sel) => p.evaluate(s => { const e = document.querySelector(s); if (!e) return null; const x = e.getBoundingClientRect(); return { l: x.left, r: x.right, t: x.top, b: x.bottom, w: x.width, h: x.height }; }, sel);
  const noSide = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) <= window.innerWidth);
  const snap = async (p, name) => { if (SHOTS) await p.screenshot({ path: path.join(SHOTS, name + '.png') }); };
  // the menu links, the logo showing, Tim's picture and every visible control in the bar's right group
  const bar = p => p.evaluate(() => {
    const box = e => { const x = e.getBoundingClientRect(); return { l: x.left, r: x.right, t: x.top, b: x.bottom }; };
    const vis = e => { const x = e.getBoundingClientRect(); return x.width > 0 && x.height > 0; };
    const links = [...document.querySelectorAll('#pNav a')].map(box);
    const logo = [...document.querySelectorAll('header.top .brand > img')].filter(vis).map(box)[0];
    const right = [...document.querySelectorAll('header.top .brand-right > *')].filter(vis).map(box);
    const av = document.querySelector('.acct-btn'); const nav = document.querySelector('#pNav');
    const cur = document.querySelector('#pNav a[aria-current="page"]');
    return { links, logo, right, av: av && vis(av) ? box(av) : null, navPos: getComputedStyle(nav).position, navPE: getComputedStyle(nav).pointerEvents, linkPE: getComputedStyle(document.querySelector('#pNav a')).pointerEvents,
      curUnder: cur ? getComputedStyle(cur).borderBottomWidth : null, curTop: cur ? getComputedStyle(cur).borderTopWidth : null, vh: innerHeight };
  });
  const frameChecks = async (p, w, tag) => {
    const x = await bar(p);
    expect(x.links.length === 5, `${tag}: five menu links, the Diary being part of Home`);
    expect(x.links.every(l => l.t < 80 && l.b - l.t >= 43.5), `${tag}: menu links sit in the top band and are 44 px tall (${JSON.stringify(x.links[0])})`);
    expect(x.navPos === 'fixed' && x.navPE === 'none' && x.linkPE === 'auto', `${tag}: menu box lets clicks through, links take them (${x.navPos} ${x.navPE} ${x.linkPE})`);
    expect(x.curUnder === '3px' && x.curTop === '0px', `${tag}: the current page has a 3 px underline, no top border (${x.curUnder} ${x.curTop})`);
    const first = Math.min(...x.links.map(l => l.l)), last = Math.max(...x.links.map(l => l.r));
    expect(x.logo && first >= x.logo.r + 4, `${tag}: menu clear of the logo (logo right ${x.logo && x.logo.r}, menu left ${first})`);
    const rl = x.right.length ? Math.min(...x.right.map(e => e.l)) : null;
    expect(rl !== null && last <= rl - 4, `${tag}: menu clear of the controls and picture (menu right ${last}, controls left ${rl})`);
    expect(!x.av || (x.av.r > last), `${tag}: Tim's picture, when shown, at the right of the bar`);
    expect(Math.max(...x.right.map(e => e.r)) > (w > 1196 ? (w + 1180) / 2 : w) - 40, `${tag}: the bar's right group reaches the right of the frame`);
    expect(x.logo && x.logo.l < 80 + (w > 1240 ? (w - 1180) / 2 : 0), `${tag}: logo at the left of the frame`);
    const hd = await r(p, 'header.top .top-inner'); expect(hd.w <= 1180.5 && (w < 1196 ? hd.w >= w - 1 : hd.w > 1179), `${tag}: the bar is the 1180 px frame (${hd.w})`);
    expect(await noSide(p), `${tag}: sideways scroll`);
    // a click in the bar's empty middle still reaches the header, not a hidden menu box
    const mid = await p.evaluate(([cx, cy]) => { const e = document.elementFromPoint(cx, cy); return e ? e.closest('#pNav') ? 'nav' : e.closest('header.top') ? 'header' : 'other' : 'none'; }, [Math.round((x.logo.r + first) / 2), 40]);
    expect(mid === 'header', `${tag}: a click beside the menu reaches the header (${mid})`);
    return x;
  };
  const leadsChecks = async (p, tag) => {
    const m = await r(p, 'main'); expect(m.w > 640.5 && m.w >= Math.min(1148, (await p.evaluate(() => innerWidth)) - 2), `${tag}: Leads uses the frame (main ${m.w})`);
    const cards = await p.$$eval('#ldRows li.ld-card', els => els.map(e => { const h = e.querySelector('.ld-head').getBoundingClientRect(), g = e.querySelector('.ld-goals').getBoundingClientRect(), c = e.getBoundingClientRect(); return { n: e.querySelectorAll('.ld-goals > li').length, ht: h.top, hb: h.bottom, hl: h.left, hw: h.width, gt: g.top, gb: g.bottom, gl: g.left, ct: c.top, cb: c.bottom }; }));
    expect(cards.length === 7, `${tag}: seven people on Leads (${cards.length})`);
    cards.forEach((c, i) => {
      expect(c.gl > c.hl + 200 && c.hw < 270, `${tag}: card ${i}: person left, goals right (head ${c.hl}/${c.hw}, goals ${c.gl})`);
      expect(Math.abs((c.ht + c.hb) / 2 - (c.gt + c.gb) / 2) < 10, `${tag}: card ${i}: person and goals share one line (centres ${(c.ht + c.hb) / 2} vs ${(c.gt + c.gb) / 2})`);
      if (c.n === 1) expect(c.cb - c.ct < 110, `${tag}: card ${i}: one-goal card is one tight line (${c.cb - c.ct})`);
    });
    expect(cards.some(c => c.n === 3), `${tag}: a person with three goals keeps them stacked on the right`);
    const three = cards.find(c => c.n === 3); expect(three && three.gb - three.gt > 120, `${tag}: three goals are stacked (${three && three.gb - three.gt})`);
    // seven one-goal leads fit on a 1440 x 900 screen: the first single-goal card's top plus seven of its height is inside the screen
    const one = cards.find(c => c.n === 1), vh = await p.evaluate(() => innerHeight); const base = cards[0].ct;
    if (vh >= 900) expect(base + 7 * (one.cb - one.ct) <= vh, `${tag}: seven one-goal leads fit with no scrolling (top ${base}, each ${one.cb - one.ct}, screen ${vh})`);
  };
  const homeChecks = async (p, tag) => {
    const m = await r(p, 'main'); expect(m.w > 640.5 && m.w >= Math.min(1148, (await p.evaluate(() => innerWidth)) - 2), `${tag}: Home uses the frame (main ${m.w})`);
    const n = await r(p, '#pHome .ph-diary'), s = await r(p, '#pHome .ph-feed');
    expect(n && s && s.l > n.r && Math.abs(n.t - s.t) < 6, `${tag}: Diary and Feed side by side, the Diary on the left, top-aligned (${JSON.stringify([n, s])})`);
    expect(Math.abs(n.w - s.w) < 2, `${tag}: equal columns (${n.w}, ${s.w})`);
    const t = await r(p, '#pHome .ph-tiles'); expect(t && t.b <= n.t + 1 && t.w >= s.r - n.l - 2, `${tag}: the tiles span above both columns`);
    const w = await p.evaluate(() => innerWidth), hi = await r(p, '#hdrHi'); expect(w >= 1100 || w < 900 ? hi.w > 0 : hi.w === 0, `${tag}: the greeting is in the header, away between 900 and 1099 (${hi.w})`);
    expect(await noSide(p), `${tag}: Home sideways scroll`);
  };

  // ── 1. 1440 x 900, light ──
  let A = await portal(1440, 900, 'light'), p = A.p;
  await go(p, 'leads');
  await frameChecks(p, 1440, '1440 Leads'); await leadsChecks(p, '1440 Leads'); await snap(p, 'leads-1440-light');
  await p.evaluate(() => { document.querySelector('#ldRows').scrollIntoView(); });
  await go(p, '');
  await frameChecks(p, 1440, '1440 Home'); await homeChecks(p, '1440 Home'); await snap(p, 'home-1440-light');
  await go(p, 'properties');
  { const m = await r(p, 'main'); expect(m.w > 1100, `1440 Properties: main uses the frame since step 2 (${m.w})`); await frameChecks(p, 1440, '1440 Properties'); await snap(p, 'properties-1440-light');
    const st = await p.evaluate(() => ({ pb: getComputedStyle(document.querySelector('main')).paddingBottom })); expect(st.pb === '140px', `1440 Properties: main bottom space back to normal (${st.pb})`); }
  await go(p, 'people'); { const m = await r(p, 'main'); expect(m.w > 1100, `1440 People: main uses the frame since step 2 (${m.w})`); }
  await go(p, 'appraisals'); { const m = await r(p, 'main'); expect(m.w > 1100, `1440 Appraisals: main uses the frame since step 2 (${m.w})`); }
  // a page with the step bar (a lead's own page does not; the new-lead form hides the menu or not, either way nothing overlaps): the toast and bar sit at the foot
  await go(p, 'leads');
  const act = await p.evaluate(() => { document.body.classList.add('x'); const a = document.querySelector('#actions'); return getComputedStyle(a).bottom; }); expect(act === '0px', `1440: the step bar sits at the bottom, not lifted (${act})`);
  const tb = await p.evaluate(() => getComputedStyle(document.querySelector('#toast')).bottom); expect(tb === '90px', `1440: toast at its normal height (${tb})`);
  await A.ctx.close();

  // ── 2. 900, 1024, 1280 light: the frame and no overlap ──
  for (const w of [900, 1024, 1280]) {
    A = await portal(w, 900, 'light'); p = A.p;
    await go(p, 'leads'); await frameChecks(p, w, `${w} Leads`); await leadsChecks(p, `${w} Leads`); if (w === 1024) await snap(p, 'leads-1024-light');
    await go(p, ''); await frameChecks(p, w, `${w} Home`); await homeChecks(p, `${w} Home`);
    await go(p, 'properties'); await frameChecks(p, w, `${w} Properties`);
    await A.ctx.close();
  }

  // ── 3. dark at 1440: renders, the menu is readable ──
  A = await portal(1440, 900, 'dark'); p = A.p;
  await go(p, 'leads'); await frameChecks(p, 1440, 'dark Leads'); await leadsChecks(p, 'dark Leads'); await snap(p, 'leads-1440-dark');
  const col = await p.evaluate(() => { const rgb = s => s.match(/[\d.]+/g).slice(0, 3).map(Number); const lum = c => { const f = v => { v /= 255; return v <= .03928 ? v / 12.92 : Math.pow((v + .055) / 1.055, 2.4); }; return .2126 * f(c[0]) + .7152 * f(c[1]) + .0722 * f(c[2]); };
    const a = document.querySelector('#pNav a:not([aria-current])'), cur = document.querySelector('#pNav a[aria-current]'); const bg = rgb(getComputedStyle(document.body).backgroundColor);
    const cr = (c) => { const l1 = lum(rgb(c)), l2 = lum(bg); return (Math.max(l1, l2) + .05) / (Math.min(l1, l2) + .05); };
    return { theme: document.documentElement.getAttribute('data-theme'), other: cr(getComputedStyle(a).color), cur: cr(getComputedStyle(cur).color), bg: getComputedStyle(document.body).backgroundColor }; });
  expect(col.theme === 'dark' || /^rgb\((\d+), (\d+), (\d+)\)$/.test(col.bg) && col.bg.match(/\d+/g).map(Number).every(v => v < 90), `dark: the page is dark (${JSON.stringify(col)})`);
  expect(col.other >= 3 && col.cur >= 4.5, `dark: the menu is readable (contrast ${col.other.toFixed(1)}, ${col.cur.toFixed(1)})`);
  await go(p, ''); await homeChecks(p, 'dark Home');
  await A.ctx.close();

  // ── 4. phone and upright tablet: as before ──
  for (const [w, h] of [[390, 844], [768, 1024]]) {
    A = await portal(w, h, 'light'); p = A.p;
    for (const pg of ['leads', '', 'properties']) {
      await go(p, pg); const tag = `${w} ${pg || 'home'}`;
      const m = await r(p, 'main'); expect(m.w <= 640.5, `${tag}: main max 640 (${m.w})`);
      const nv = await r(p, '#pNav a'); expect(nv && nv.b >= h - 4 && nv.t > h - 80, `${tag}: menu at the foot (${JSON.stringify(nv)})`);
      const nb = await p.evaluate(() => { const c = getComputedStyle(document.querySelector('#pNav a[aria-current]')); return [c.borderTopWidth, c.borderBottomWidth, getComputedStyle(document.querySelector('main')).paddingBottom, getComputedStyle(document.querySelector('#pNav')).backgroundColor]; });
      expect(nb[0] === '3px' && nb[1] === '0px' && nb[2] === '210px' && nb[3] !== 'rgba(0, 0, 0, 0)', `${tag}: foot menu looks as before (${nb})`);
      const hd = await r(p, 'header.top .top-inner'); expect(hd.w <= w + 0.5 && hd.w <= 640.5, `${tag}: the bar keeps its 640 column (${hd.w})`);
      expect(await noSide(p), `${tag}: sideways scroll`);
      if (pg === 'leads') {
        const c = await p.$$eval('#ldRows li.ld-card', els => els.map(e => { const h = e.querySelector('.ld-head').getBoundingClientRect(), g = e.querySelector('.ld-goals').getBoundingClientRect(); return h.bottom <= g.top + 1; }));
        expect(c.length === 7 && c.every(Boolean), `${tag}: Leads cards stack, head above goals (${c})`);
        if (w === 390) await snap(p, 'leads-390-light');
      }
      if (pg === '') {
        const n = await r(p, '#pHome .ph-diary'), s = await r(p, '#pHome .ph-feed'); expect(n.w === 0 && s.w > 300 - 1, `${tag}: one side at a time, the Feed first (${JSON.stringify([n, s])})`);
        const t = await r(p, '#pHome .ph-tiles'), sw = await r(p, '#pHome .ph-seg'); expect(t.b <= sw.t && sw.b <= s.t + 1, `${tag}: tiles, then the switch, then the Feed`);
        if (w === 390) await snap(p, 'home-390-light');
      }
    }
    await A.ctx.close();
  }

  // ── 5. a vendor page at 1440: no menu, the wide bar, and the sign-in box kept to a column ──
  { const V = await mk(1440, 900, 'light', true); p = V.p; await p.goto(PK + '/onboarding/'); await wait(p, 900);
    const v = await p.evaluate(() => ({ nav: !!document.querySelector('#pNav'), on: document.body.classList.contains('pnav-on'), main: document.querySelector('main').getBoundingClientRect().width, top: document.querySelector('.top-inner').getBoundingClientRect().width, pb: getComputedStyle(document.querySelector('main')).paddingBottom }));
    expect(!v.nav && !v.on, `vendor: no portal menu (${JSON.stringify(v)})`);
    expect(v.main <= 640.5 && v.top > 1179 && v.pb === '140px', `vendor: the bar is wide, the sign-in box a column (${JSON.stringify(v)})`);
    await V.ctx.close(); }

  await b.close();
  out.errs = errs; console.log(JSON.stringify(out, null, 1));
  if (errs.length) console.log(errs.join('\n'));
})().catch(e => { console.log('CRASH', e.stack); process.exit(1); });
