// Screen economy, pass 1 (Tim, 3 December 2026), against the mock database: "show the facts, fold the forms".
// Covers, in the portal: the plain "Only you see this" label gone from every page while labels that say more stay; Processes as
// one row each, about one phone screen, with each explanation under its question mark (tap opens, tap again or Escape closes, a
// tap elsewhere closes, the row itself still starts the process); Home with whole rows that open and three Start links; Forms
// rows that open; no sideways scroll at 390 px, light and dark. Pass 2: the property file with one stage line, the next step
// open, every other tile folded to one line with its key fact, and the facts once in two columns. And at /onboarding (not the
// portal): everything as before.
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
    property_offers: [], offer_blanks: [], offer_drafts: [],
    property_inspections: [{ id: 'I1', property_id: 'P1', status: 'in_progress', facts: {}, declaration: {}, notes: {}, photos: [], stamps: {}, applied: {}, conflicts: {}, resolved: {}, sent_form_id: null, sent_at: null, created_by: 'agent-test@example.com', started_at: now, finished_at: null, created_at: now, updated_at: now }],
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
    o.start = await p.$$eval('#pHome #pStart .p-step a', l => l.map(a => [a.textContent.replace(/^\d/, ''), a.getAttribute('data-plink')]));   // the step number comes first (Home takes Processes); Start's own pills only, not the Look up row under it (8 Dec 2026)
    o.lookUp = await p.$$eval('#pHome #pLookUp .p-step a', l => l.map(a => [a.textContent.trim(), a.getAttribute('data-plink')]));
    o.needs = await p.$$eval('#pNeeds .needs li', l => l.map(li => { const g = li.querySelector('.rowgo'), cs = g && getComputedStyle(g); return { what: li.querySelector('.what strong').textContent, go: !!g, name: g ? g.textContent : '', fs: cs ? cs.fontSize : '', h: Math.round(li.getBoundingClientRect().height) }; }));
    await shot(p, `home_${scheme}`);
    expect(o.homeFlags === 0, scheme + ' Home: the plain label is gone: ' + o.homeFlags);
    expect(JSON.stringify(o.start) === JSON.stringify([['First visit', 'processes/first-visit'], ['Appraisal report', 'appraisals/new'], ['Questions before we meet', 'processes/appraisal'], ['Disclosures check', 'processes/inspection'], ["Let's agree", 'processes/agreement'], ['Forms', 'processes/forms'], ['Draft an offer', 'processes/offer']]), scheme + ' Home: seven Start links: ' + JSON.stringify(o.start));
    expect(JSON.stringify(o.lookUp) === JSON.stringify([['Sales library', 'appraisals/sales'], ['Lawyers and agents', 'directory'], ['Someone replied', 'prospecting/reply']]), scheme + ' Home: three Look up links under Start, the Sales library, Lawyers and agents and Someone replied: ' + JSON.stringify(o.lookUp));
    expect(o.needs.length >= 2 && o.needs.every(n => n.go && n.name === 'Open' && n.fs === '0px'), scheme + ' Home: each item keeps its Open button for screen readers, shown as a chevron: ' + JSON.stringify(o.needs));
    expect(!o.homeSide, scheme + ' Home: no sideways scroll');
    // a tap on the words of a row (not on the chevron) opens it
    const first = await p.$('#pNeeds .needs li .what strong'); o.firstNeed = await first.textContent(); const fb = await first.boundingBox();
    await p.mouse.click(fb.x + 10, fb.y + fb.height / 2); await wait(p, 900); o.afterRow = await at(p);
    expect(o.afterRow !== '/portal/', scheme + ' Home: tapping a row opens it: ' + o.firstNeed + ' -> ' + o.afterRow);

    // 059: the Processes page is gone (its address opens Home); its question marks are on Home's Start pills, the balloons as before
    await open(p, 'processes');
    o.proc = await p.evaluate(() => { const m = document.getElementById('pStart'), steps = Array.from(m.querySelectorAll('.p-step'));
      return { steps: steps.length, qms: m.querySelectorAll('.qm').length, pairs: steps.every(s => { const q = s.querySelector('.qm'); return !!q && q.previousElementSibling && q.previousElementSibling.tagName === 'A' && q.dataset.qm.length > 20; }), home: !!document.getElementById('pHome'), proc: !!document.getElementById('pProc') }; });
    o.procSide = await side(p);
    await shot(p, `processes_${scheme}`);
    expect(o.proc.home && !o.proc.proc && o.proc.steps === 7 && o.proc.qms === 7 && o.proc.pairs && (await at(p)) === '/portal/', scheme + ' /processes opens Home: seven steps, each with its question mark holding its explanation: ' + JSON.stringify(o.proc));
    expect(!o.procSide, scheme + ' Home: no sideways scroll');
    const qmOf = id => `#pStart [data-step="${id}"] .qm`;
    await p.$eval('#pStart', e => e.scrollIntoView({ block: 'center' })); await wait(p, 300);   // Home is longer than the old page: in view first, as a scroll closes a balloon
    await p.tap(qmOf('homeInspect')); await wait(p, 200); o.tip1 = await tip(p); await p.screenshot({ path: path.join(__dirname, 'out', `screen-economy_processes_tip_${scheme}.png`) });   // the screen only: a full-page picture scrolls, which closes a balloon
    expect(o.tip1 && /Vendor Declaration answers/.test(o.tip1.text) && o.tip1.left >= 8 && o.tip1.right <= 382 && (await at(p)) === '/portal/', scheme + ' the question mark opens its balloon inside the screen and does not start the process: ' + JSON.stringify(o.tip1));
    o.expanded = await p.getAttribute(qmOf('homeInspect'), 'aria-expanded');
    await p.tap(qmOf('homeInspect')); await wait(p, 200); expect(o.expanded === 'true' && (await tip(p)) === null, scheme + ' a second tap closes it');
    await p.tap(qmOf('homeAgree')); await wait(p, 200); await p.tap(qmOf('homeFirst')); await wait(p, 200); o.tip2 = await tip(p);
    expect(o.tip2 && /Loose notes/.test(o.tip2.text) && (await p.$$('.qm-tip')).length === 1 && (await p.getAttribute(qmOf('homeAgree'), 'aria-expanded')) === 'false', scheme + ' one balloon at a time: ' + JSON.stringify(o.tip2));
    await p.keyboard.press('Escape'); await wait(p, 150); expect((await tip(p)) === null, scheme + ' Escape closes it');
    await p.tap(qmOf('homeOffer')); await wait(p, 200); o.tip3 = await tip(p); expect(o.tip3 && /offer/.test(o.tip3.text) && o.tip3.bottom <= 844, scheme + ' the last step\'s balloon stays on screen: ' + JSON.stringify(o.tip3));
    await p.tap('#pHome h1'); await wait(p, 200); expect((await tip(p)) === null, scheme + ' a tap elsewhere closes it');
    await p.tap(qmOf('homeFirst')); await wait(p, 150); await p.tap('#pStart [data-step="homeInspect"] a'); await wait(p, 900); o.rowGo = await at(p);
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
    // ── pass 1b ──
    // one bar at the foot: on a step-by-step page the menu steps aside and the step bar gains Home
    const foot = () => p.evaluate(() => { const vis = el => !!el && !el.hidden && getComputedStyle(el).display !== 'none', n = document.getElementById('pNav'), a = document.getElementById('actions'), h = document.getElementById('actHome');
      return { nav: vis(n), bar: vis(a), home: vis(h), barBottom: vis(a) ? Math.round(a.getBoundingClientRect().bottom) : null, homeW: vis(h) ? Math.round(h.getBoundingClientRect().width) : 0 }; });
    await open(p, 'properties/P1/inspection/I1', 1100); o.stepFoot = await foot(); await p.screenshot({ path: path.join(__dirname, 'out', `economy_stepbar_${scheme}.png`) });   // the phone's screen, so the bar shows at its foot
    expect(!o.stepFoot.nav && o.stepFoot.bar && o.stepFoot.home && o.stepFoot.barBottom === 844 && o.stepFoot.homeW >= 44 && !(await side(p)), scheme + ' step page: one bar at the foot, with Home: ' + JSON.stringify(o.stepFoot));
    await p.click('#actHome'); await wait(p, 900); o.homeFromStep = [await at(p), await foot()];
    expect(o.homeFromStep[0] === '/portal/' && o.homeFromStep[1].nav && !o.homeFromStep[1].home, scheme + ' Home in the step bar goes Home, and the menu comes back: ' + JSON.stringify(o.homeFromStep));
    // Properties: no count tiles; chips carry the counts; one + New with a short menu; tiles that open
    await open(p, 'properties', 900);
    o.props = await p.evaluate(() => ({ stats: document.querySelectorAll('#main .stats, #main .stat').length, chips: Array.from(document.querySelectorAll('#main .chip-row .chip')).map(c => c.textContent.replace(/\s+/g, ' ').trim()), menuShut: document.getElementById('pNewMenu').hidden,
      head: !!document.querySelector('#main thead') && getComputedStyle(document.querySelector('#main thead')).display, rows: Array.from(document.querySelectorAll('#main li[data-prop]')).map(r => [r.querySelector('strong').textContent, (r.querySelector('.lt-l') || {}).textContent || '', Math.round(r.getBoundingClientRect().height)]), toolbar: !!document.querySelector('#main .toolbar #newAg') }));
    expect(o.props.stats === 0 && JSON.stringify(o.props.chips) === JSON.stringify(['All 2', 'Before signing 1', 'Signed 1', 'Finished 0']) && o.props.menuShut && !o.props.head && !o.props.toolbar, scheme + ' Properties: chips with counts, no count tiles, + New shut: ' + JSON.stringify(o.props));
    expect(o.props.rows.length === 2 && o.props.rows.every(r => !/,/.test(r[0]) && r[1] && !/Dunedin/.test(r[1]) && r[2] <= 300) && o.props.rows.some(r => /Owner One|Onie/.test(r[1]) && /MRE-2026-1001/.test(r[1])), scheme + ' Properties: street on its own line, the rest below, on a tile: ' + JSON.stringify(o.props.rows));
    await p.click('#pNew'); await wait(p, 200); o.newMenu = await p.$$eval('#pNewMenu:not([hidden]) button', l => l.map(b => b.textContent)); await shot(p, `properties_${scheme}`);
    expect(JSON.stringify(o.newMenu) === JSON.stringify(['Disclosures check', 'Questions before we meet', "Let's agree: new agreement"]) && !(await side(p)), scheme + ' + New opens a short menu: ' + JSON.stringify(o.newMenu));
    await p.click('#main h1'); await wait(p, 200); expect(await p.$eval('#pNewMenu', m => m.hidden), scheme + ' a tap elsewhere shuts the menu');
    await p.click('#pNew'); await wait(p, 200); await p.click('#newPl'); await wait(p, 900); o.newGo = await at(p);
    expect(o.newGo === '/portal/processes/appraisal', scheme + ' + New, Questions before we meet: starts it: ' + o.newGo);
    await open(p, 'properties', 900); await p.click('li[data-prop="P1"]'); await wait(p, 900);
    expect((await at(p)) === '/portal/properties/P1', scheme + ' a row opens its property');
    // the property file: explanations under question marks
    // ── pass 2: the property file folds ──
    // one stage line, the next step open, every other tile on one line with its key fact, explanations on the folded lines
    await p.waitForSelector('#pfProfGrid, #pfProfile .pf-none, #pfProfile p');
    const folds = () => p.evaluate(() => Array.from(document.querySelectorAll('.pfold')).map(f => [f.dataset.pfold, f.querySelector('.pfold-t').textContent.replace('?', '').trim(), (f.querySelector('.pfold-f') || {}).textContent || '', f.open, !!f.querySelector(':scope > summary .qm')]));
    o.pf = await p.evaluate(() => { const m = document.getElementById('main'), vis = e => !!e && e.offsetParent !== null;
      return { strip: !!m.querySelector('.stg-strip'), stage: m.querySelector('.pf-stage').innerText.replace(/\s+/g, ' '), move: vis(document.getElementById('pfMove')), next: vis(m.querySelector('.pf-next [data-agopen]')), chips: Array.from(m.querySelectorAll('.pf-jump .chip')).map(c => c.textContent),
        h2: Array.from(m.querySelectorAll('h2')).filter(vis).map(h => h.textContent.trim()), limitsShown: /up to 25 MB each/.test(m.innerText), dwellhub: !!Array.from(m.querySelectorAll('#repo h3')).find(h => /^Property file for DwellHub/.test(h.textContent) && h.querySelector('.qm')),
        h: Math.round(m.querySelector('.pf-page').getBoundingClientRect().height), rowH: Math.max(...Array.from(m.querySelectorAll('.pfold:not([open])')).map(f => Math.round(f.getBoundingClientRect().height))) }; });
    o.folds = await folds(); await shot(p, `property_${scheme}`);
    expect(!o.pf.strip && /^On the market since /.test(o.pf.stage) && o.pf.move && o.pf.next, scheme + ' property file: one stage line with Move to, and the next step open: ' + JSON.stringify(o.pf));
    expect(JSON.stringify(o.pf.chips) === JSON.stringify(['Selling', 'Property', 'Owners', 'Disclosures', 'Files']) && JSON.stringify(o.pf.h2) === '["People"]' && !o.pf.limitsShown && o.pf.dwellhub, scheme + ' property file: jump chips, no long headings or explanations: ' + JSON.stringify(o.pf));
    expect(JSON.stringify(o.folds.map(f => f[0])) === JSON.stringify(['tl', 'dy', 'fv', 'apr', 'buy', 'cp', 'area', 'off', 'forms', 'prop', 'own', 'insp', 'cr', 'files', 'stage', 'hist', 'rm']) && o.folds.every(f => f[3] === (f[0] === 'prop')), scheme + ' property file: every tile folds, only Property open: ' + JSON.stringify(o.folds));
    const ff = Object.fromEntries(o.folds.map(f => [f[0], f]));
    expect(ff.off[2] === 'Form off · no offers' && ff.own[2] === 'Onie' && ff.insp[2] === 'Started, not finished' && ff.cr[2] === 'Not looked up' && ff.files[2] === 'None yet' && ff.stage[1] === 'Stage' && ff.stage[2] === 'On the market' && ff.hist[2] === 'Agreement countersigned' && ff.forms[2] === '0 of 1 signed' && ff.rm[2] === 'Kept', scheme + ' property file: each folded line carries its key fact: ' + JSON.stringify(o.folds));
    expect(ff.prop[4] && ff.cr[4] && ff.files[4], scheme + ' property file: explanations sit on the folded lines: ' + JSON.stringify(o.folds));
    expect(o.pf.h <= 844 * 2.2 && o.pf.rowH <= 60, scheme + ' property file: about two phone screens with the full-width header Tim asked for on 25 December and the Diary line (it was 6.6), one line per folded tile: ' + JSON.stringify([o.pf.h, o.pf.rowH]));
    // a question mark on a folded line opens its balloon, not the tile
    await p.tap('#pf-files > summary .qm'); await wait(p, 200); o.pfTip = await tip(p);
    expect(o.pfTip && /25 MB each/.test(o.pfTip.text) && /Only you see these until you share one/.test(o.pfTip.text) && !(await p.$eval('#pf-files', f => f.open)), scheme + ' the photos balloon keeps the privacy line and leaves the tile shut: ' + JSON.stringify(o.pfTip));
    await p.keyboard.press('Escape');
    // a jump chip opens its tile; Move to opens the stage tile with its moves; a redraw keeps the open tiles open
    await p.click('[data-pfjump="files"]'); await wait(p, 300);
    expect(await p.$eval('#pf-files', f => f.open && f.querySelector('[data-repo-in="camera"]').offsetParent !== null), scheme + ' the Files chip opens Photos and documents');
    await p.click('#pfMove'); await wait(p, 300); o.moves = await p.$$eval('#pf-stage[open] [data-stg]', l => l.filter(b => b.offsetParent !== null).map(b => b.textContent));
    expect(JSON.stringify(o.moves) === JSON.stringify(['Under offer', 'Sold', 'Withdraw it']), scheme + ' Move to opens the stage tile with its moves: ' + JSON.stringify(o.moves));
    await p.click('#pf-stage [data-stg="under_offer"]'); await wait(p, 200); await p.click('#stgYes'); await wait(p, 1200);
    o.afterMove = await p.evaluate(() => ({ stage: document.querySelector('.pf-stage').innerText.replace(/\s+/g, ' '), open: Array.from(document.querySelectorAll('.pfold[open]')).map(f => f.dataset.pfold) }));
    expect(/^Under offer since /.test(o.afterMove.stage) && JSON.stringify(o.afterMove.open) === JSON.stringify(['prop', 'files', 'stage']), scheme + ' after a move the stage line follows and the open tiles stay open: ' + JSON.stringify(o.afterMove));
    // a link to a part of the file opens that part
    await open(p, 'properties/P1/offers', 1100); expect(await p.$eval('#pf-off', f => f.open) && !(await side(p)), scheme + ' the offers link opens the Offers tile');
    // the facts once, in two columns: the profile's value where it has one, else the file's own; empty ones on one line
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); const x = d.properties.find(r => r.id === 'P1'); x.title_ref = 'OT1/1'; x.description = { pType: 'House', pBed: '3', pBath: '1', pLand: '640' }; localStorage.setItem('mockdb', JSON.stringify(d)); });
    await open(p, 'properties/P1', 1200);
    o.facts = await p.evaluate(() => { const g = document.getElementById('pfProfGrid'), cs = Array.from(g.querySelectorAll('.pf-fact')), r = cs.map(c => c.getBoundingClientRect());
      return { keys: cs.map(c => c.dataset.prof), twoCols: r.length > 1 && Math.round(r[0].top) === Math.round(r[1].top) && r[1].left > r[0].right, none: (document.querySelector('#pfProfile .pf-none') || {}).textContent || '', table: !!document.querySelector('#main table.sum'), fact: document.querySelector('#pf-prop .pfold-f').textContent, edit: !!document.getElementById('pfEdit') }; });
    await shot(p, `property_facts_${scheme}`);
    expect(new Set(o.facts.keys).size === o.facts.keys.length && ['title_ref', 'pType', 'pBed', 'pBath', 'pLand'].every(k => o.facts.keys.includes(k)) && o.facts.twoCols && !o.facts.table && !o.facts.edit, scheme + ' property file: each fact once, in two columns: ' + JSON.stringify(o.facts));
    expect(/^Not given: /.test(o.facts.none) && /construction/.test(o.facts.none) && !/bedrooms/i.test(o.facts.none) && o.facts.fact === '3 bed · 1 bath · 640 m²' && !(await side(p)), scheme + ' property file: empty facts on one line, key fact on the folded line: ' + JSON.stringify(o.facts));
    // before an agreement: the form folds under the facts, and Save still saves it
    await open(p, 'properties/P2', 1200);
    o.p2 = await p.evaluate(() => ({ edit: document.getElementById('pfEdit').open, save: document.getElementById('pfSave').offsetParent !== null, stage: document.querySelector('.pf-stage').innerText.replace(/\s+/g, ' '), move: !!document.getElementById('pfMove') }));
    await p.fill('#pfd_pBed', '4'); await p.click('#pfSave'); await wait(p, 1200);
    o.p2after = await p.evaluate(() => ({ bed: JSON.parse(localStorage.getItem('mockdb')).properties.find(r => r.id === 'P2').description.pBed, cell: (document.querySelector('#pfProfile [data-prof="pBed"] .v') || {}).textContent || '', edit: document.getElementById('pfEdit').open }));
    expect(o.p2.edit && o.p2.save && !o.p2.move && /^Questionnaire since /.test(o.p2.stage), scheme + ' a new property: the form is open (nothing to show yet), no Move to: ' + JSON.stringify(o.p2));
    expect(o.p2after.bed === '4' && /^4/.test(o.p2after.cell) && !o.p2after.edit && !(await side(p)), scheme + ' Save keeps what was typed, shows it as a fact and folds the form: ' + JSON.stringify(o.p2after));
    // ── pass 3: the agreement page folds (Tim, 3 December 2026, "yes, let's go") ──
    // the key terms on top, the next step open, every other part on one line with its key fact; a part that needs Tim opens by itself
    await open(p, 'properties/P1/agreement/A1', 1100);
    const agFolds = () => p.evaluate(() => Array.from(document.querySelectorAll('.ag-page .pfold')).map(f => [f.dataset.agfold, (f.querySelector('.pfold-f') || {}).textContent || '', f.open]));
    o.ag = await p.evaluate(() => { const m = document.getElementById('main'), vis = e => !!e && e.offsetParent !== null;
      return { stage: m.querySelector('.pf-stage').innerText.replace(/\s+/g, ' '), terms: Array.from(m.querySelectorAll('#agTerms .pf-fact .k')).map(k => k.textContent), next: vis(document.getElementById('agNext')),
        boxes: Array.from(m.querySelectorAll('input, textarea, select')).filter(vis).length, chips: Array.from(m.querySelectorAll('.pf-jump .chip')).map(c => c.textContent), end: !!document.getElementById('endBtn').closest('details[open]'), h: document.documentElement.scrollHeight }; });
    o.agFolds = await agFolds(); await shot(p, `agreement_${scheme}`);
    expect(/^countersigned MRE-2026-1001/.test(o.ag.stage) && JSON.stringify(o.ag.terms) === JSON.stringify(['Commission', 'Asking price', 'Marketing', 'Costs on signing', 'Legal advice', 'All signed']) && o.ag.next, scheme + ' agreement: one status line, the key terms on top and the next step: ' + JSON.stringify(o.ag));
    expect(o.ag.boxes === 0 && !o.ag.end && JSON.stringify(o.ag.chips) === JSON.stringify(['People', 'After signing', 'Lawyer', 'Description', 'Record']) && o.ag.h <= 844 * 3 && !(await side(p)), scheme + ' agreement: no boxes to fill until asked, End agency folded away, jump chips, under three phone screens (it was about eight): ' + JSON.stringify(o.ag));
    const af = Object.fromEntries(o.agFolds.map(f => [f[0], f]));
    expect(JSON.stringify(o.agFolds.map(f => f[0])) === JSON.stringify(['people', 'after', 'vars', 'law', 'adj', 'terms', 'desc', 'sigs', 'rec', 'end']), scheme + ' agreement: the folds, End agency last: ' + JSON.stringify(o.agFolds));
    // open by themselves: People (an ID not checked), Variations (a draft), Signatures and copies (the signed copy not emailed); the rest shut
    expect(JSON.stringify(o.agFolds.filter(f => f[2]).map(f => f[0])) === JSON.stringify(['people', 'vars', 'sigs']) && af.people[1] === '1 of 1 signed · ID 0 of 1' && /copy not emailed/.test(af.sigs[1]) && af.law[1] === 'None yet' && af.adj[1] === 'No private notes' && af.after[1] === '0 of 1 signed' && af.vars[1] === '1 variation · Draft, not issued', scheme + ' agreement: parts that need Tim open, each line with its key fact: ' + JSON.stringify(o.agFolds));
    // the description: empty rows named once, the rest in two columns
    await p.click('[data-agjump="desc"]'); await wait(p, 300);
    o.desc = await p.evaluate(() => ({ open: document.getElementById('ag-desc').open, keys: Array.from(document.querySelectorAll('#ag-desc .pf-fact .k')).map(k => k.textContent), none: (document.querySelector('#ag-desc .pf-none') || {}).textContent || '', table: !!document.querySelector('#ag-desc table') }));
    expect(o.desc.open && o.desc.none === 'Not given: construction, buyers will love, chattels, work done, weathertightness, methamphetamine, defects or notices, hazards' && !o.desc.keys.some(k => /^(Construction|Hazards|Chattels)$/.test(k)) && o.desc.keys.includes('Visiting professionals') && o.desc.keys.includes('Listing came about') && !o.desc.table, scheme + ' agreement: the description chip opens it; empty rows on one Not given line: ' + JSON.stringify(o.desc));
    // the lawyer form waits behind a button
    await p.click('#ag-law > summary'); o.law = [await p.isVisible('#afwdN')]; await p.click('#agLawBtn'); o.law.push(await p.isVisible('#afwdN'), await p.isVisible('#afwdGo'));
    expect(JSON.stringify(o.law) === JSON.stringify([false, true, true]), scheme + ' agreement: the lawyer form shows only after Send to a lawyer: ' + JSON.stringify(o.law));
    // the adjustments show as facts; Change opens the form; Save keeps it, redraws, and the fold stays open with the form put away
    // (tapped at its left end: the question mark on this line opens its balloon, not the fold)
    await p.click('#ag-adj > summary', { position: { x: 12, y: 20 } }); o.adj =[await p.isVisible('#agNotes')]; await p.click('#agAdjBtn'); o.adj.push(await p.isVisible('#agNotes'));
    await p.fill('#agNotes', 'Prefers a call after 5pm'); await p.click('#saveAdj'); await wait(p, 1200);
    o.adjAfter = await p.evaluate(() => ({ notes: JSON.parse(localStorage.getItem('mockdb')).agreements.find(a => a.id === 'A1').config.agent_notes, open: document.getElementById('ag-adj').open, fact: document.querySelector('#ag-adj .pfold-f').textContent, form: !document.getElementById('agAdjForm').hidden, shown: /Prefers a call after 5pm/.test(document.getElementById('ag-adj').innerText), law: document.getElementById('ag-law').open }));
    expect(JSON.stringify(o.adj) === JSON.stringify([false, true]) && o.adjAfter.notes === 'Prefers a call after 5pm' && o.adjAfter.open && o.adjAfter.fact === 'Private notes kept' && !o.adjAfter.form && o.adjAfter.shown && o.adjAfter.law, scheme + ' agreement: adjustments as facts, saved, the open folds stay open: ' + JSON.stringify([o.adj, o.adjAfter]));
    // End agency in its own fold: its button still asks for the reason before anything ends
    await p.click('#ag-end > summary'); await p.click('#endBtn'); await wait(p, 200);
    expect(await p.isVisible('#ag-end #endReason') && await p.isVisible('#doEnd') && (await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')).agreements.find(a => a.id === 'A1').status)) === 'countersigned', scheme + ' agreement: End agency opens its form in its fold and ends nothing yet');
    // printing opens every fold
    await p.evaluate(() => window.dispatchEvent(new Event('beforeprint'))); o.print = await p.$$eval('.ag-page .pfold', l => l.every(f => f.open));
    expect(o.print, scheme + ' agreement: printing opens every fold');
    // About and contact: explanations under question marks
    await open(p, 'settings/about', 1000);
    o.about = await p.evaluate(() => ({ h1: !!document.querySelector('#spPage h1 .qm'), lede: !!document.querySelector('#spPage .lede'), reach: !!Array.from(document.querySelectorAll('#spPage h2')).find(h => /^Ways to reach you/.test(h.textContent) && h.querySelector('.qm')), pic: !!Array.from(document.querySelectorAll('#spPage h2')).find(h => /^Your picture/.test(h.textContent) && h.querySelector('.qm')) }));
    expect(o.about.h1 && !o.about.lede && o.about.reach && o.about.pic && !(await side(p)), scheme + ' About and contact: ' + JSON.stringify(o.about));

    // Pass 4 (Tim, 4 December 2026). Healthy Homes in the portal: three steps, a note box on demand, step 3 filled from page 2
    await open(p, 'properties/P1/forms/F1', 1000);
    const hhNow = () => p.evaluate(() => { const vis = e => !!e && e.getClientRects().length > 0, q = s => document.querySelector(s);
      return { steps: document.querySelectorAll('[data-hstep]').length, on: (q('[data-hstep][aria-current="step"]') || {}).dataset ? q('[data-hstep][aria-current="step"]').dataset.hstep : '', pages: [1, 2, 3].map(n => vis(q('[data-hpage="' + n + '"]'))).join(),
        items: document.querySelectorAll('.hhq[data-hk]').length, notes: Array.from(document.querySelectorAll('[data-hn]')).filter(vis).length, add: Array.from(document.querySelectorAll('[data-hnote]')).filter(vis).length,
        next: vis(q('#hNext')) ? q('#hNext').textContent : '', ready: vis(q('#hReady')), screens: Math.round(document.documentElement.scrollHeight / 844 * 10) / 10 }; });
    const chip = (name, v) => p.click(`label.chip:has(input[name="${name}"][value="${v}"])`);
    const s3 = k => p.evaluate(key => { const vis = e => !!e && e.getClientRects().length > 0, i = document.querySelector('#hs-' + key), box = document.querySelector('[data-hsyn="' + key + '"]');
      if (i) return { v: i.value, tag: vis(i.parentElement.querySelector('.hh-from2')) }; const c = box.querySelector('input[type=radio]:checked'), d = box.querySelector('[data-hsd]'); return { v: c ? c.value : '', tag: vis(box.querySelector('.hh-from2')), det: vis(d) }; }, k);
    o.hh1 = await hhNow();
    expect(o.hh1.steps === 3 && o.hh1.on === '1' && o.hh1.pages === 'true,false,false' && o.hh1.items === 20 && o.hh1.notes === 0 && o.hh1.add === 20 && o.hh1.next === 'Next: Heating worksheet' && !o.hh1.ready && !(await side(p)), scheme + ' Healthy Homes: step 1 alone, no note boxes until asked: ' + JSON.stringify(o.hh1));
    await shot(p, `hh_step1_${scheme}`);
    await p.click('.hhq[data-hk="ins3"] [data-hnote]'); await p.fill('.hhq[data-hk="ins3"] [data-hn]', 'RB no underfloor insulation');
    await p.click('[data-hstep="3"]'); await wait(p, 200); await p.click('#hReady'); await wait(p, 400);
    o.hhMiss = { err: await p.textContent('#hErr'), now: (await hhNow()).on };
    expect(/Mark each item on the checklist/.test(o.hhMiss.err) && o.hhMiss.now === '1', scheme + ' Healthy Homes: Ready with items unmarked goes back to step 1 and says so: ' + JSON.stringify(o.hhMiss));
    await p.$$eval('.hhq[data-hk] input[value="Y"]', l => l.forEach(i => i.click())); await chip('hc_ins3', 'N');
    await p.click('#hNext'); await wait(p, 300); o.hh2 = await hhNow();
    expect(o.hh2.on === '2' && o.hh2.pages === 'false,true,false' && o.hh2.next === 'Next: Statement' && !(await side(p)), scheme + ' Healthy Homes: step 2: ' + JSON.stringify(o.hh2));
    await p.fill('[data-hw="ceil"]', 'R3.3'); await p.fill('[data-hw="heater"]', 'Heat pump, 6.0 kW'); await p.fill('#hReq', '5.4'); await chip('hr_tol', 'N'); await chip('hw_exempt', 'N');
    await shot(p, `hh_step2_${scheme}`);
    await p.click('#hNext'); await wait(p, 300); o.hh3 = await hhNow();
    o.from2 = { h1: await s3('h1'), h2: await s3('h2'), h3: await s3('h3'), h4: await s3('h4'), c1: await s3('c1'), u1: await s3('u1'), c4: await s3('c4') };
    expect(o.hh3.on === '3' && o.hh3.pages === 'false,false,true' && o.hh3.ready && !o.hh3.next, scheme + ' Healthy Homes: step 3 has the Ready button: ' + JSON.stringify(o.hh3));
    expect(JSON.stringify(o.from2) === JSON.stringify({ h1: { v: '5.4', tag: true }, h2: { v: 'Heat pump, 6.0 kW', tag: true }, h3: { v: 'N', tag: true, det: true }, h4: { v: 'N', tag: true, det: false }, c1: { v: 'R3.3', tag: true }, u1: { v: '', tag: false }, c4: { v: '', tag: false, det: false } }), scheme + ' Healthy Homes: step 3 is filled from page 2 and marked: ' + JSON.stringify(o.from2));
    expect(!(await side(p)), scheme + ' Healthy Homes: step 3: no sideways scroll'); await shot(p, `hh_step3_${scheme}`);
    // Tim's own answer stays his; page 2 no longer moves it; cleared, it follows again
    await p.fill('#hs-c1', 'R4.0'); await chip('hs_h3', 'Y'); o.own = { c1: await s3('c1'), h3: await s3('h3') };
    await p.click('[data-hstep="2"]'); await p.fill('[data-hw="ceil"]', 'R3.6'); await p.fill('[data-hw="heater"]', 'Heat pump, 7.1 kW'); await p.click('[data-hstep="3"]'); await wait(p, 200);
    o.own2 = { c1: await s3('c1'), h2: await s3('h2'), h3: await s3('h3') };
    expect(!o.own.c1.tag && !o.own.h3.tag && o.own2.c1.v === 'R4.0' && o.own2.h2.v === 'Heat pump, 7.1 kW' && o.own2.h2.tag && o.own2.h3.v === 'Y', scheme + ' Healthy Homes: his own answers hold while the rest follow page 2: ' + JSON.stringify([o.own, o.own2]));
    await p.fill('#hs-c1', ''); await p.press('#hs-c1', 'Tab'); await chip('hs_h3', 'Y'); await wait(p, 200); o.back = { c1: await s3('c1'), h3: await s3('h3') };
    expect(o.back.c1.v === 'R3.6' && o.back.c1.tag && o.back.h3.v === 'N' && o.back.h3.tag, scheme + ' Healthy Homes: cleared, an answer follows page 2 again: ' + JSON.stringify(o.back));
    // Y / N / N/A on step 3: details open with an answer; a second tap clears
    await chip('hs_d1', 'Y'); await p.fill('[data-hsyn="d1"] [data-hsd]', 'Blocked off'); await chip('hs_c4', 'Y'); await chip('hs_c4', 'Y'); await chip('hs_m1', 'Y');
    o.yn = { d1: await s3('d1'), c4: await s3('c4') };
    expect(o.yn.d1.v === 'Y' && o.yn.d1.det && o.yn.c4.v === '', scheme + ' Healthy Homes: details with an answer, and a second tap clears: ' + JSON.stringify(o.yn));
    await p.click('#hReady'); await wait(p, 900);
    o.hhSaved = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')).property_forms.find(f => f.id === 'F1'));
    const sv = o.hhSaved.agent_data || {};
    expect(o.hhSaved.status === 'ready' && Object.keys(sv).sort().join() === 'assessedBy,assessedOn,c,res,st,ws' && sv.st.h1 === '5.4' && sv.st.h2 === 'Heat pump, 7.1 kW' && sv.st.h3 === 'N' && sv.st.h4 === 'N' && sv.st.c1 === 'R3.6' && sv.st.u1 === '' && sv.st.d1 === 'Y: Blocked off' && sv.st.c4 === '' && sv.st.m1 === 'Y'
      && sv.c.ins3.a === 'N' && sv.c.ins3.n === 'RB no underfloor insulation' && sv.c.heat1.a === 'Y' && sv.ws.ceil === 'R3.6' && sv.res.req === '5.4' && sv.res.tol === 'N' && Object.values(sv.st).every(x => typeof x === 'string'),
      scheme + ' Healthy Homes: saved as the same record as ever, step 3 as plain text: ' + JSON.stringify(sv.st));
    // opened again: where it was left, the note box open because it has a note
    await open(p, 'properties/P1/forms/F1', 1000); await p.click('[data-hstep="3"]'); await wait(p, 200);
    o.again = { d1: await s3('d1'), c1: await s3('c1'), h3: await s3('h3'), note: await p.evaluate(() => { const i = document.querySelector('.hhq[data-hk="ins3"] [data-hn]'); return [i.value, !i.hidden, !!document.querySelector('.hhq[data-hk="ins3"] [data-hnote]')]; }) };
    expect(o.again.d1.v === 'Y' && o.again.d1.det && (await p.inputValue('[data-hsyn="d1"] [data-hsd]')) === 'Blocked off' && o.again.c1.v === 'R3.6' && o.again.c1.tag && o.again.h3.v === 'N' && o.again.note.join() === 'RB no underfloor insulation,true,false', scheme + ' Healthy Homes: opened again as saved: ' + JSON.stringify(o.again));
    // An older draft, saved by the long page with sentences where step 3 now has buttons (review, 4 December 2026): opened and saved
    // untouched, every word stays exactly as it was; nothing is read as Y or N unless it plainly is; page 2 never writes over it
    const OLD = { h3: 'Top-up allowance used, 0.4 kW', h4: 'n/a', c4: 'Yes', u4: 'No underfloor insulation', u5: 'Not sure', m1: 'Yes - to stormwater', m2: 'NA', m3: 'No, quote arranged', v1: 'Y', d1: 'No-one uses it, blocked off', d2: 'N.B. draughty back door', c1: 'R2.9 (1998)', h1: '' };
    await p.evaluate(old => { const d = JSON.parse(localStorage.getItem('mockdb')), f = d.property_forms.find(x => x.id === 'F1'); f.status = 'draft'; f.agent_data.res.tol = 'Y'; f.agent_data.ws.exempt = 'N'; f.agent_data.st = Object.assign({}, old); localStorage.setItem('mockdb', JSON.stringify(d)); }, OLD);
    await open(p, 'properties/P1/forms/F1', 1000); await p.click('#hSave'); await wait(p, 700);
    const stNow = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')).property_forms.find(f => f.id === 'F1').agent_data.st);
    o.old1 = await stNow();
    expect(Object.keys(OLD).every(k => k === 'h1' ? o.old1.h1 === '5.4' : o.old1[k] === OLD[k]), scheme + ' Healthy Homes: an older draft saved untouched keeps its words (the empty one takes page 2): ' + JSON.stringify(o.old1));
    await p.click('[data-hstep="3"]'); await wait(p, 200);
    o.oldShow = { h3: await s3('h3'), h4: await s3('h4'), c4: await s3('c4'), m1: await s3('m1'), d1: await s3('d1'), d2: await s3('d2'), u4: await s3('u4'), d1txt: await p.inputValue('[data-hsyn="d1"] [data-hsd]'), c1: await s3('c1') };
    expect(o.oldShow.h3.v === '' && !o.oldShow.h3.tag && o.oldShow.h4.v === 'N/A' && !o.oldShow.h4.tag && o.oldShow.c4.v === 'Y' && o.oldShow.m1.v === 'Y' && o.oldShow.d1.v === '' && o.oldShow.d1txt === 'No-one uses it, blocked off' && o.oldShow.d2.v === '' && o.oldShow.u4.v === '' && o.oldShow.c1.v === 'R2.9 (1998)' && !o.oldShow.c1.tag,
      scheme + ' Healthy Homes: an older draft shows an answer only where it plainly is one, and page 2 does not take it over: ' + JSON.stringify(o.oldShow));
    // page 2 changes; one answer is changed by Tim; only that one, and the answer following page 2, are rewritten
    await p.click('[data-hstep="2"]'); await chip('hr_tol', 'N'); await p.fill('#hReq', '6.1'); await p.click('[data-hstep="3"]'); await chip('hs_m1', 'N'); await p.click('#hSave'); await wait(p, 700);
    o.old2 = await stNow();
    expect(Object.keys(OLD).every(k => k === 'h1' ? o.old2.h1 === '6.1' : k === 'm1' ? o.old2.m1 === 'N: to stormwater' : o.old2[k] === OLD[k]), scheme + ' Healthy Homes: only the answer Tim changed is rewritten: ' + JSON.stringify(o.old2));
    // details typed under an answer that follows page 2 make it Tim's own: page 2 no longer changes it, on this visit or the next
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), f = d.property_forms.find(x => x.id === 'F1'); f.agent_data.st.h3 = ''; f.agent_data.res.tol = 'Y'; localStorage.setItem('mockdb', JSON.stringify(d)); });
    await open(p, 'properties/P1/forms/F1', 1000); await p.click('[data-hstep="3"]'); await wait(p, 200); o.det0 = await s3('h3');
    await p.fill('[data-hsyn="h3"] [data-hsd]', '0.4 kW top-up'); o.det1 = await s3('h3');
    await p.click('[data-hstep="2"]'); await chip('hr_tol', 'N'); await p.click('#hSave'); await wait(p, 700); o.det2 = (await stNow()).h3;
    await open(p, 'properties/P1/forms/F1', 1000); await p.click('[data-hstep="2"]'); await chip('hr_tol', 'N/A'); await p.click('#hSave'); await wait(p, 700); o.det3 = (await stNow()).h3;
    expect(o.det0.v === 'Y' && o.det0.tag && o.det1.v === 'Y' && !o.det1.tag && o.det2 === 'Y: 0.4 kW top-up' && o.det3 === 'Y: 0.4 kW top-up', scheme + ' Healthy Homes: details make a following answer his own: ' + JSON.stringify([o.det0, o.det1, o.det2, o.det3]));
    await p.click('[data-hstep="3"]'); await wait(p, 200);
    // the space bar on the chosen answer clears it
    await p.focus('input[name="hs_c4"][value="Y"]'); await p.keyboard.press(' '); o.space = await s3('c4');
    expect(o.space.v === '', scheme + ' Healthy Homes: the space bar clears the chosen answer: ' + JSON.stringify(o.space));
    // Ready with no assessor goes back to step 1, where that box is
    await p.click('[data-hstep="1"]'); await p.fill('#hAss', ''); await p.click('[data-hstep="3"]'); await p.click('#hReady'); await wait(p, 400);
    o.noAss = { on: (await hhNow()).on, err: await p.textContent('#hErr'), focus: await p.evaluate(() => document.activeElement && document.activeElement.id) };
    expect(o.noAss.on === '1' && /Add who assessed it/.test(o.noAss.err) && o.noAss.focus === 'hAss', scheme + ' Healthy Homes: Ready with no assessor goes to that box: ' + JSON.stringify(o.noAss));
    // About and contact: moving a way keeps the page where it was, and the focus on that way's arrow
    await open(p, 'settings/about', 1000); await p.evaluate(() => document.querySelector('[data-ch-dn="1"]').scrollIntoView({ block: 'center' })); const y0 = await p.evaluate(() => window.scrollY);
    await p.click('[data-ch-dn="1"]'); await wait(p, 300); o.mv = await p.evaluate(() => ({ y: window.scrollY, focus: document.activeElement.getAttribute('data-ch-dn'), order: Array.from(document.querySelectorAll('.sp-ch li')).slice(0, 3).map(l => l.dataset.ch).join() }));
    expect(Math.abs(o.mv.y - y0) < 4 && o.mv.focus === '2' && y0 > 100, scheme + ' About and contact: a move keeps the scroll and the focus: ' + JSON.stringify([y0, o.mv]));
    await A.ctx.close();
  }

  // /onboarding (not the portal): as before
  process.stderr.write('onboarding\n');
  const B = await mk(390, 'light'), q = B.p; await signIn(q, PK + '/onboarding/'); await q.goto(PK + '/onboarding/'); await wait(q, 900);
  await q.click('#navDash'); await wait(q, 900);
  out.onb = await q.evaluate(() => { const g = document.querySelector('.needs [data-need]'), f = Array.from(document.querySelectorAll('.agent-flag')).find(e => e.textContent.trim() === 'Only you see this');
    return { portal: document.body.classList.contains('portal'), flag: !!f && getComputedStyle(f).display !== 'none', open: g ? [g.textContent, getComputedStyle(g).fontSize !== '0px', Math.round(g.getBoundingClientRect().width) > 40] : null,
      stats: document.querySelectorAll('#main .stat').length, buttons: ['newInsp', 'newPl', 'newAg'].every(id => { const b = document.getElementById(id); return !!b && b.offsetParent !== null; }), head: getComputedStyle(document.querySelector('#main thead')).display, home: !!document.getElementById('actHome') }; });
  expect(!out.onb.portal && out.onb.flag && out.onb.open && out.onb.open[0] === 'Open' && out.onb.open[1] && out.onb.open[2], 'onboarding: the label and the Open buttons are as before: ' + JSON.stringify(out.onb));
  expect(out.onb.stats === 4 && out.onb.buttons && out.onb.head !== 'none' && !out.onb.home, 'onboarding: the Dashboard tiles, table and three start buttons as before, no step-bar Home: ' + JSON.stringify(out.onb));
  await q.click('tr[data-prop="P2"]'); await wait(q, 1200);
  out.onbPf = await q.evaluate(() => ({ strip: !!document.querySelector('.stg-strip .stg.on'), folds: document.querySelectorAll('.pfold, .pf-jump, .pf-stage').length, tiles: document.querySelectorAll('.ptiles > .ptile').length, h2: Array.from(document.querySelectorAll('#main h2')).map(h => h.textContent.replace('?', '').trim()), table: !!document.getElementById('pfProfile'), save: !!document.getElementById('pfSave') }));
  expect(out.onbPf.strip && out.onbPf.folds === 0 && out.onbPf.tiles >= 5 && ['Owners', 'The property', 'Property profile', 'Photos and documents'].every(t => out.onbPf.h2.includes(t)) && out.onbPf.save, 'onboarding: the property file is the long page as before: ' + JSON.stringify(out.onbPf));
  await B.ctx.close();

  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); await b.close();
})().catch(e => { errs.push('crashed: ' + (e && e.stack || e)); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(1); });
