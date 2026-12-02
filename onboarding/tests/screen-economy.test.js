// Screen economy, pass 1 (Tim, 3 December 2026), against the mock database: "show the facts, fold the forms".
// Covers, in the portal: the plain "Only you see this" label gone from every page while labels that say more stay; Processes as
// one row each, about one phone screen, with each explanation under its question mark (tap opens, tap again or Escape closes, a
// tap elsewhere closes, the row itself still starts the process); Home with whole rows that open and three Start links; Forms
// rows that open; no sideways scroll at 390 px, light and dark. And at /onboarding (not the portal): everything as before.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const notFound = fs.readFileSync(path.join(ROOT, '404.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: notFound }));
    await ctx.route(PK + '/onboarding/**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/portal**', r => { const u = new URL(r.request().url()); if (u.pathname === '/portal/' || u.pathname === '/portal/index.html') return r.fulfill({ contentType: 'text/html', body: shell }); return r.fulfill({ status: 404, contentType: 'text/html', body: notFound }); });
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => { errs.push('page: ' + e.message); }); p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, window.innerWidth) > 390);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `economy_${n}.png`), fullPage: true });
  const at = p => p.evaluate(() => location.pathname);
  const now = new Date().toISOString();
  const prop = (id, address, stage) => ({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage, stage_at: now, created_at: now, updated_at: now });
  const seed = {
    properties: [prop('P1', '12 Sample Road, Dunedin', 'live'), prop('P2', '3 Example Street, Dunedin', 'questionnaire')],
    property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Owner One', pref_name: 'Onie', email: 'owner1@example.com', phone: '021 000 0000', user_id: 'v-1', role: 'owner', source: 'agreement', name_from: 'agreement' },
      { id: 'PP2', property_id: 'P2', position: 1, legal_name: 'Owner Two', pref_name: '', email: 'owner2@example.com', phone: '', user_id: null, role: 'owner', source: 'appraisal', name_from: 'appraisal' }],
    agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '12 Sample Road, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: now, updated_at: now, signed_at: now, countersigned_at: now }],
    agreement_people: [{ id: 'AP1', agreement_id: 'A1', position: 1, legal_name: 'Owner One', pref_name: 'Onie', email: 'owner1@example.com', phone: '021 000 0000', user_id: 'v-1', signed_at: now }],
    agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [],
    prelistings: [{ id: 'L1', address: '3 Example Street, Dunedin', property_id: 'P2', contact_name: 'Owner Two', contact_email: 'owner2@example.com', status: 'submitted', appraisal: {}, answers: {}, plan: {}, created_at: now, updated_at: now }],
    agreement_variations: [{ id: 'V1', agreement_id: 'A1', number: 1, status: 'draft', changes: {}, created_at: now, updated_at: now }],
    property_forms: [{ id: 'F1', agreement_id: 'A1', property_id: 'P1', kind: 'healthy_homes', status: 'draft', data: {}, agent_data: {}, created_at: now, updated_at: now }],
    property_offers: [], offer_blanks: [], offer_drafts: [], property_inspections: [],
  };
  const signIn = async (p, base) => { await p.goto(base); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, seed); };
  const open = async (p, addr, ms) => { await p.goto(PB + addr); await wait(p, ms || 800); };
  const plainFlags = p => p.evaluate(() => Array.from(document.querySelectorAll('.agent-flag')).filter(e => e.textContent.trim() === 'Only you see this' && getComputedStyle(e).display !== 'none' && e.offsetParent !== null).length);
  const tip = p => p.evaluate(() => { const t = document.getElementById('qmTip'); if (!t) return null; const r = t.getBoundingClientRect(); return { text: t.textContent, left: Math.round(r.left), right: Math.round(r.right), top: Math.round(r.top), bottom: Math.round(r.bottom) }; });

  for (const scheme of ['light', 'dark']) {
    process.stderr.write(scheme + '\n');
    const A = await mk(390, scheme), p = A.p; await signIn(p, PB);
    const o = out[scheme] = {};

    // Home: no label, whole rows open, three Start links
    await open(p, ''); await p.waitForSelector('#pNeeds .needs li, #pNeeds .okc');
    o.homeFlags = await plainFlags(p); o.homeSide = await side(p);
    o.start = await p.$$eval('#pHome .p-short a', l => l.map(a => [a.textContent, a.getAttribute('data-plink')]));
    o.needs = await p.$$eval('#pNeeds .needs li', l => l.map(li => { const g = li.querySelector('.rowgo'), cs = g && getComputedStyle(g); return { what: li.querySelector('.what strong').textContent, go: !!g, name: g ? g.textContent : '', fs: cs ? cs.fontSize : '', h: Math.round(li.getBoundingClientRect().height) }; }));
    await shot(p, `home_${scheme}`);
    expect(o.homeFlags === 0, scheme + ' Home: the plain label is gone: ' + o.homeFlags);
    expect(JSON.stringify(o.start) === JSON.stringify([['First visit', 'processes/first-visit'], ['Appraisal report', 'appraisals/new'], ['Disclosures check', 'processes/inspection']]), scheme + ' Home: three Start links: ' + JSON.stringify(o.start));
    expect(o.needs.length >= 2 && o.needs.every(n => n.go && n.name === 'Open' && n.fs === '0px'), scheme + ' Home: each item keeps its Open button for screen readers, shown as a chevron: ' + JSON.stringify(o.needs));
    expect(!o.homeSide, scheme + ' Home: no sideways scroll');
    // a tap on the words of a row (not on the chevron) opens it
    const first = await p.$('#pNeeds .needs li .what strong'); o.firstNeed = await first.textContent(); const fb = await first.boundingBox();
    await p.mouse.click(fb.x + 10, fb.y + fb.height / 2); await wait(p, 900); o.afterRow = await at(p);
    expect(o.afterRow !== '/portal/', scheme + ' Home: tapping a row opens it: ' + o.firstNeed + ' -> ' + o.afterRow);

    // Processes: one row each, explanations under question marks
    await open(p, 'processes');
    o.proc = await p.evaluate(() => { const m = document.getElementById('pProc'), tiles = Array.from(m.querySelectorAll('.home-tile'));
      return { flags: 0, h: Math.round(m.getBoundingClientRect().height), tiles: tiles.length, qms: m.querySelectorAll('.qm').length, pairs: tiles.every(t => t.nextElementSibling && t.nextElementSibling.classList.contains('qm') && t.nextElementSibling.dataset.qm === t.querySelector('.txt').textContent),
        txtShown: tiles.filter(t => getComputedStyle(t.querySelector('.txt')).display !== 'none').length, maxRow: Math.max(...tiles.map(t => Math.round(t.getBoundingClientRect().height))), intro: !!m.querySelector(':scope > p.small'),
        qmSize: (() => { const r = m.querySelector('.qm').getBoundingClientRect(); return [Math.round(r.width), Math.round(r.height)]; })() }; });
    o.procFlags = await plainFlags(p); o.procSide = await side(p);
    await shot(p, `processes_${scheme}`);
    expect(o.proc.tiles === 9 && o.proc.qms === 9 && o.proc.pairs && o.proc.txtShown === 0 && !o.proc.intro, scheme + ' Processes: nine rows, each with its question mark holding its explanation: ' + JSON.stringify(o.proc));
    expect(o.proc.h <= 844 && o.proc.maxRow <= 84, scheme + ' Processes: about one phone screen (it was 3.4), no row taller than two lines of title: ' + JSON.stringify(o.proc));
    expect(!o.procSide && o.procFlags === 0, scheme + ' Processes: no sideways scroll, no label');
    await p.tap('#homeInspect + .qm'); await wait(p, 200); o.tip1 = await tip(p); await shot(p, `processes_tip_${scheme}`);
    expect(o.tip1 && /Vendor Declaration answers/.test(o.tip1.text) && o.tip1.left >= 8 && o.tip1.right <= 382 && (await at(p)) === '/portal/processes', scheme + ' the question mark opens its balloon inside the screen and does not start the process: ' + JSON.stringify(o.tip1));
    o.expanded = await p.getAttribute('#homeInspect + .qm', 'aria-expanded');
    await p.tap('#homeInspect + .qm'); await wait(p, 200); expect(o.expanded === 'true' && (await tip(p)) === null, scheme + ' a second tap closes it');
    await p.tap('#homeAgree + .qm'); await wait(p, 200); await p.tap('#homeFirst + .qm'); await wait(p, 200); o.tip2 = await tip(p);
    expect(o.tip2 && /Loose notes/.test(o.tip2.text) && (await p.$$('.qm-tip')).length === 1 && (await p.getAttribute('#homeAgree + .qm', 'aria-expanded')) === 'false', scheme + ' one balloon at a time: ' + JSON.stringify(o.tip2));
    await p.keyboard.press('Escape'); await wait(p, 150); expect((await tip(p)) === null, scheme + ' Escape closes it');
    await p.tap('#soonDesk + .qm'); await wait(p, 200); o.tip3 = await tip(p); expect(o.tip3 && /Not built yet/.test(o.tip3.text) && o.tip3.bottom <= 844, scheme + ' a balloon near the foot stays on screen: ' + JSON.stringify(o.tip3));
    await p.tap('#pProc h1'); await wait(p, 200); expect((await tip(p)) === null, scheme + ' a tap elsewhere closes it');
    await p.tap('#homeFirst + .qm'); await wait(p, 150); await p.tap('#homeInspect'); await wait(p, 900); o.rowGo = await at(p);
    expect(o.rowGo === '/portal/processes/inspection' && (await tip(p)) === null, scheme + ' the row still starts its process, and the balloon goes with the page: ' + o.rowGo);

    // Forms: rows open; the explanation is under a question mark beside the title
    await open(p, 'processes/forms'); await p.waitForSelector('#pForms');
    o.forms = await p.evaluate(() => ({ intro: !!document.querySelector('#pForms > p.small'), qm: !!document.querySelector('#pForms h1 .qm'), rows: document.querySelectorAll('#pForms .needs li .rowgo').length }));
    await shot(p, `forms_${scheme}`);
    expect(!o.forms.intro && o.forms.qm && o.forms.rows === 1 && !(await side(p)), scheme + ' Forms: ' + JSON.stringify(o.forms));
    const fw = await (await p.$('#pForms .needs li .what')).boundingBox(); await p.mouse.click(fw.x + 8, fw.y + 8); await wait(p, 900); o.formGo = await at(p);
    expect(o.formGo === '/portal/properties/P1/forms/F1', scheme + ' Forms: tapping the row opens the form: ' + o.formGo);

    // the other pages that carried the plain label
    o.flags = {};
    for (const a of ['properties', 'people', 'appraisals', 'properties/P1', 'settings/about', 'sales']) { await open(p, a, 900); o.flags[a] = [await plainFlags(p), await side(p)]; }
    await shot(p, `sales_${scheme}`);
    expect(Object.values(o.flags).every(([n, s]) => n === 0 && !s), scheme + ' no plain label and no sideways scroll on the other pages: ' + JSON.stringify(o.flags));
    await A.ctx.close();
  }

  // /onboarding (not the portal): as before
  process.stderr.write('onboarding\n');
  const B = await mk(390, 'light'), q = B.p; await signIn(q, PK + '/onboarding/'); await q.goto(PK + '/onboarding/'); await wait(q, 900);
  await q.click('#navDash'); await wait(q, 900);
  out.onb = await q.evaluate(() => { const g = document.querySelector('.needs [data-need]'), f = Array.from(document.querySelectorAll('.agent-flag')).find(e => e.textContent.trim() === 'Only you see this');
    return { portal: document.body.classList.contains('portal'), flag: !!f && getComputedStyle(f).display !== 'none', open: g ? [g.textContent, getComputedStyle(g).fontSize !== '0px', Math.round(g.getBoundingClientRect().width) > 40] : null }; });
  expect(!out.onb.portal && out.onb.flag && out.onb.open && out.onb.open[0] === 'Open' && out.onb.open[1] && out.onb.open[2], 'onboarding: the label and the Open buttons are as before: ' + JSON.stringify(out.onb));
  await B.ctx.close();

  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); await b.close();
})().catch(e => { errs.push('crashed: ' + (e && e.stack || e)); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(1); });
