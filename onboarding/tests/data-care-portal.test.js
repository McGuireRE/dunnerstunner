// Data care, the portal's small fixes (DATA-CARE-PLAN.md part 2, items 6 and 8 to 11), at 390 x 844 against the mock database with
// invented people and places only:
//   6. a list refresh, or "Show on the card", that answers after he has moved to another lead leaves that lead's count, strip and
//      card picture alone;
//   8. a real sign-out reached while opened with no signal takes the "No signal" bar down;
//   9. a kept capture that sends itself says "Saved to Leads: ..." with a link where he is, and the "Kept on this phone" line goes;
//  10. a start that failed for want of signal: when the signal returns the red line goes and the button is there to press;
//  11. unticking an Accept box is not typing, so leaving asks nothing.
// DC_SHOTS=<folder> also saves pictures (light and dark, at twice the size). No sideways scroll anywhere.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const SHOTS = process.env.DC_SHOTS || '';
const out = {}, errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const seed = () => ({ properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
  cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [], crm_contacts: [], crm_contact_methods: [], property_notes: [], property_documents: [] });
const COUNCIL = { status: 'ok', asked: '14 Accept Road, Kenmure, Dunedin', matched_address: '14 Accept Road, Kenmure, Dunedin', council: 'Dunedin City Council', valuation_ref: '12345/678',
  values: [{ key: 'title_ref', field: 'title_ref', label: 'Title reference', value: 'OT1A/100', display: 'OT1A/100', group: 'Title and land', source_name: 'LINZ', as_of_label: '1 Dec 2026', fetched_at: now, kind: 'title' },
    { key: 'capital_value', label: 'Capital value', value: 780000, display: '$780,000', group: 'Council rating valuation', source_name: 'Dunedin City Council', as_of_label: '1 Sep 2025', fetched_at: now, kind: 'valuation' }],
  sources: [], links: [], info: [], credits: ['Sample council data'] };
// navigator.onLine as the test says (fakeOffline): the page can still load from the test's routes while it believes it has no signal
const FAKE_ONLINE = () => { const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } }); };

(async () => {
  if (SHOTS) fs.mkdirSync(SHOTS, { recursive: true });
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme || 'light', hasTouch: true, isMobile: true, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.addInitScript(FAKE_ONLINE);
    const p = await ctx.newPage(); const dialogs = [];
    p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => { dialogs.push(d.message()); d.accept(); });
    return { ctx, p, dialogs };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 700);
  const signIn = async (p, s) => { await p.goto(PB); await p.evaluate(([s, ag, cr]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', JSON.stringify(cr)); }, [s || seed(), AGENT, { '14 accept road kenmure dunedin': COUNCIL }]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 1200); };
  // moving between pages as a tap on a portal link does (no reload)
  const nav = async (p, a, ms) => { await p.evaluate(a => { const l = document.createElement('a'); l.href = '/portal/' + a; l.dataset.plink = a; l.textContent = 'x'; document.body.appendChild(l); l.click(); l.remove(); }, a); await wait(p, ms === undefined ? 1200 : ms); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const rpc = (p, name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); if (r.error) throw new Error(n + ': ' + r.error.message); return r.data; }, [name, args]);
  const set = (p, k, v) => p.evaluate(([k, v]) => { if (v == null) localStorage.removeItem(k); else localStorage.setItem(k, v); }, [k, v]);
  const text = (p, sel) => p.evaluate(s => { const e = document.querySelector(s); return e && !e.hidden ? e.textContent.replace(/\s+/g, ' ').trim() : ''; }, sel);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const noSignal = async (ctx, p, on) => { if (on) { await set(p, 'mockOffline', '1'); await ctx.setOffline(true); } else { await ctx.setOffline(false); await set(p, 'mockOffline', null); await p.evaluate(() => window.dispatchEvent(new Event('online'))); } await wait(p, 300); };
  // the signal comes back to a page that never lost its connection flag (the call itself failed): the online event alone
  const signalBack = async p => { await p.evaluate(() => window.dispatchEvent(new Event('online'))); await wait(p, 300); };
  const snap = async (p, name, sel) => {
    expect(!(await side(p)), name + ': sideways scroll');
    if (!SHOTS) return;
    await p.evaluate(s => { const e = s ? document.querySelector(s) : null; window.scrollTo(0, e ? Math.max(0, e.getBoundingClientRect().top + window.scrollY - 220) : 0); }, sel || ''); await wait(p, 300);
    await p.screenshot({ path: path.join(SHOTS, name + '.png') });
  };

  // ── 6. a slow list refresh and a slow pick for the circle (106) that answer after he has moved to another home ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads');
    const a = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '8 Invented Street, Mosgiel, Dunedin' } });
    const z = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '22 Madeup Road, Mosgiel, Dunedin' } });
    await p.evaluate(([pa, pz]) => { const d = window.__mockDB, at = n => new Date(Date.now() - n * 60000).toISOString();
      const doc = (id, pid, n) => ({ id, property_id: pid, contact_id: null, kind: 'Photo', folder: 'photos', name: id + '.jpg', path: `properties/${pid}/photos/${id}.jpg`, thumb_path: `properties/${pid}/photos/${id}.thumb.jpg`, bucket: 'property-files', source: 'uploaded', mime_type: 'image/jpeg', size_bytes: 10, created_at: at(n) });
      d.property_documents = [doc('aaaaaaaa-0000-4000-8000-000000000001', pa, 1), doc('aaaaaaaa-0000-4000-8000-000000000002', pa, 2), doc('aaaaaaaa-0000-4000-8000-000000000003', pa, 3),
        doc('bbbbbbbb-0000-4000-8000-000000000001', pz, 4), doc('bbbbbbbb-0000-4000-8000-000000000002', pz, 5)];
      localStorage.setItem('mockdb', JSON.stringify(d)); }, [a.property_id, z.property_id]);
    const zPage = () => p.evaluate(() => ({ lead: (document.getElementById('ldPage') || {}).dataset?.lead, count: (document.getElementById('ldRepoN') || {}).textContent,
      strip: [...document.querySelectorAll('#ldPics [data-strip-doc]')].map(x => x.dataset.stripDoc.slice(0, 1) + x.dataset.stripDoc.slice(-1)),
      // 082: a place's photos are tiles; the dots open one photo's own buttons
      list: [...document.querySelectorAll('#repoPhotos [data-ord]')].map(x => x.dataset.ord.slice(0, 1) + x.dataset.ord.slice(-1)),
      circle: (document.querySelector('[data-pf-circle] img') || {}).src || '' }));
    await nav(p, 'leads/' + z.id, 1500); const z0 = (await zPage()).circle; expect(!!z0, '6: the second home has a circle picture');
    const openFold = () => p.evaluate(() => { document.getElementById('ldRepo').open = true; });
    const right = v => v.lead === z.id && v.count === '2' && v.strip.join() === 'b1,b2' && v.list.join() === 'b2,b1' && v.circle === z0;
    // the refresh after Remove is slow; he opens the other lead before it answers
    await nav(p, 'leads/' + a.id); await openFold();
    await set(p, 'mockReadDelay', 'property_documents:1800');
    await p.click('#repoPhotos [data-ord-more="aaaaaaaa-0000-4000-8000-000000000003"]'); await p.click('#repoOne [data-rp-archive]'); await wait(p, 250);
    await set(p, 'mockReadDelay', null);
    await nav(p, 'leads/' + z.id, 700);
    const before = await zPage(); expect(right(before), '6: the second lead drawn: ' + JSON.stringify(before));
    await wait(p, 1800);
    out.refresh = await zPage();
    expect(right(out.refresh), '6: a late list refresh left the other lead\'s count, strip and list alone: ' + JSON.stringify(out.refresh));
    // a pick for the circle is slow; he opens the other home before it answers
    await nav(p, 'leads/' + a.id); await openFold();
    await set(p, 'mockSlowRpc', JSON.stringify({ agent_profile_picture: 1800 }));
    await p.click('[data-pf-circle]'); await wait(p, 900); await p.click('label:has(input[value="doc:aaaaaaaa-0000-4000-8000-000000000002"])'); await wait(p, 150);
    await nav(p, 'leads/' + z.id, 700); await wait(p, 1900);
    out.card = await zPage();
    expect(right(out.card), '6: a late pick left the other home\'s circle alone: ' + JSON.stringify(out.card));
    const cp = (await rpc(p, 'agent_profile_pics', { p_contact: null, p_property: a.property_id })); expect(((cp.circle || {}).doc) === 'aaaaaaaa-0000-4000-8000-000000000002', '6: the pick itself was still saved on the first home: ' + JSON.stringify(cp.circle));
    await ctx.close();
  } catch (e) { errs.push('6 crashed: ' + e.message); }

  // ── 8. opened with no signal, then a real sign-out: the "No signal" bar goes with it ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, '', 1800);
    await set(p, 'fakeOffline', '1'); await set(p, 'mockOffline', '1'); await go(p, '', 1800);
    expect(!!(await p.$('#offBar')), '8: opened with no signal');
    // what the real client does on a sign-out: the stored sign-in goes, getSession answers none, and SIGNED_OUT is fired
    await p.evaluate(() => { localStorage.removeItem('mocksession'); localStorage.setItem('mockSessionGone', '1'); (window.__authL || []).forEach(f => f('SIGNED_OUT', null)); }); await wait(p, 900);
    out.signedOut = { bar: !!(await p.$('#offBar')), login: !!(await p.$('#loginEmail')) };
    expect(out.signedOut.login && !out.signedOut.bar, '8: the sign-in page, with no "No signal" bar over it: ' + JSON.stringify(out.signedOut));
    await snap(p, 'item8-signed-out-offline-light');
    await ctx.close();
  } catch (e) { errs.push('8 crashed: ' + e.message); }

  // ── 9. a kept capture sends itself: said where he is, with a link; the "Kept on this phone" line goes ──
  for (const scheme of ['light', 'dark']) try {
    const { ctx, p } = await mk(scheme); await signIn(p); await go(p, 'leads/new', 1500);
    await noSignal(ctx, p, true);
    await p.fill('#ldPlace', '21 Signal Street, Kenmure, Dunedin'); await p.click('#ldSave'); await wait(p, 1200);
    expect(/^Kept on this phone/.test(await text(p, '#bn-ldSave')), '9: kept, and said under Save');
    expect(!(await p.$('#capSent')), '9: nothing said as saved while it waits');
    await noSignal(ctx, p, false);
    await p.waitForSelector('#capSent', { timeout: 8000 }); await wait(p, 300);
    let d = await db(p); const l = d.leads[0];
    out['sent ' + scheme] = { line: await text(p, '#capSent'), kept: await text(p, '#bn-ldSave'), href: await p.getAttribute('#capSent a', 'href') };
    expect(out['sent ' + scheme].line === 'Saved to Leads: 21 Signal Street, Kenmure, Dunedin' && out['sent ' + scheme].href === '/portal/leads/' + l.id, '9: "Saved to Leads" with a link to the lead: ' + JSON.stringify(out['sent ' + scheme]));
    expect(out['sent ' + scheme].kept === '', '9: the "Kept on this phone" line is taken down');
    await snap(p, 'item9-saved-on-new-lead-' + scheme);
    await p.click('#capSent a'); await p.waitForSelector('#ldPage', { timeout: 8000 }); await wait(p, 300);
    expect(!(await p.$('#capSent')), '9: the line goes once he has moved on');
    // somewhere else when it sends: said there
    await nav(p, 'leads/new'); await noSignal(ctx, p, true);
    await p.fill('#ldPlace', 'Roslyn'); await p.click('#ldSave'); await wait(p, 1200);
    await nav(p, '');
    await noSignal(ctx, p, false);
    await p.waitForSelector('#capSent', { timeout: 8000 }); await wait(p, 900);
    expect((await text(p, '#capSent')) === 'Saved to Leads: Roslyn' && !!(await p.$('#pHome')), '9: said on Home, where he is: ' + await text(p, '#capSent'));
    await snap(p, 'item9-saved-on-home-' + scheme);
    await nav(p, 'leads');
    expect(!(await p.$('#capSent')), '9: gone on the next page');
    await ctx.close();
  } catch (e) { errs.push('9 ' + scheme + ' crashed: ' + e.message); }

  // ── 10. a start that failed for want of signal: the red line goes when the signal returns, and the button is there ──
  for (const scheme of ['light', 'dark']) try {
    const { ctx, p } = await mk(scheme); await signIn(p); await go(p, 'processes/inspection', 1500);
    await set(p, 'mockOffline', '1');
    await p.fill('#insAddr', '5 Sample Terrace, Dunedin'); await p.click('#insNew'); await wait(p, 900);
    const note = () => text(p, '#bn-insNew');
    expect(/^No signal\. Starting needs a connection/.test(await note()), '10: the check\'s start says no signal: ' + await note());
    await snap(p, 'item10-start-no-signal-' + scheme, '#insNew');
    await set(p, 'mockOffline', null); await signalBack(p);
    out['start ' + scheme] = { note: await note(), disabled: await p.isDisabled('#insNew') };
    expect(out['start ' + scheme].note === '' && !out['start ' + scheme].disabled, '10: the line gone and the button offered: ' + JSON.stringify(out['start ' + scheme]));
    await snap(p, 'item10-start-signal-back-' + scheme, '#insNew');
    await p.click('#insNew'); await p.waitForSelector('#main .insp', { timeout: 8000 });
    // a new appraisal the same way; a refusal that is not about signal stays
    await nav(p, 'appraisals/new', 1500);
    await set(p, 'mockRpcError', JSON.stringify({ name: 'agent_appraisal_create', message: 'Failed to fetch' }));
    await p.fill('#apsAddr', '7 Sample Terrace, Dunedin'); await p.click('#apsNewAddr'); await wait(p, 900);
    expect(/^No signal\./.test(await text(p, '#bn-apsNewAddr')), '10: a new appraisal says no signal: ' + await text(p, '#bn-apsNewAddr'));
    await set(p, 'mockRpcError', null); await signalBack(p);
    expect((await text(p, '#bn-apsNewAddr')) === '' && !(await p.isDisabled('#apsNewAddr')), '10: its line gone too');
    await set(p, 'mockRpcError', JSON.stringify({ name: 'agent_appraisal_create', message: 'A refusal of another kind' }));
    await p.click('#apsNewAddr'); await wait(p, 900); await signalBack(p);
    expect((await text(p, '#bn-apsNewAddr')) === 'A refusal of another kind', '10: any other refusal stays where it is: ' + await text(p, '#bn-apsNewAddr'));
    // the sign-in page
    await set(p, 'mockRpcError', null); await p.evaluate(() => localStorage.removeItem('mocksession')); await set(p, 'fakeOffline', '1'); await go(p, '', 1500);
    await p.fill('#loginEmail', 'someone@example.com'); await p.click('#loginBtn'); await wait(p, 300);
    expect(/^No signal\./.test(await text(p, '#loginErr')), '10: sign-in says no signal');
    await set(p, 'fakeOffline', null); await signalBack(p);
    expect((await text(p, '#loginErr')) === '' && (await text(p, '#loginOff')) === '' && !(await p.isDisabled('#loginBtn')), '10: sign-in lines gone when the signal returns');
    await ctx.close();
  } catch (e) { errs.push('10 ' + scheme + ' crashed: ' + e.message); }

  // ── 11. unticking an Accept box is not typing ──
  try {
    const { ctx, p, dialogs } = await mk(); await signIn(p); await go(p, 'leads');
    const a = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '14 Accept Road, Kenmure, Dunedin' } });
    const open = async () => { await nav(p, 'leads/' + a.id, 0); await p.waitForSelector('#ldProfile [data-pfct]', { timeout: 8000 }); await wait(p, 600); };
    const leave = async () => { dialogs.length = 0; await p.click('#pNav a[data-plink="prospecting"]'); await wait(p, 900); return dialogs.filter(m => /not saved yet/.test(m)).length + (await p.evaluate(() => { const L = Object.keys(localStorage).filter(k => /page:/.test(k) && Object.keys(JSON.parse(localStorage.getItem(k)).v).length); L.forEach(k => localStorage.removeItem(k)); return L.length; })); };   // 113: kept on the device counts as asking did
    await open(); await p.uncheck('#ldProfile [data-pfct="capital_value"]');
    out.askedProfile = await leave();
    expect(out.askedProfile === 0 && !(await p.$('#ldPage')), '11: unticking a council value, then leaving, asks nothing: ' + out.askedProfile);
    await open(); await p.click('#ldCouncilFold summary'); await p.waitForSelector('#ldCouncil [data-cr-tick]'); await p.uncheck('#ldCouncil [data-cr-tick="title_ref"]');
    out.askedCard = await leave();
    expect(out.askedCard === 0 && !(await p.$('#ldPage')), '11: nor on the public records card: ' + out.askedCard);
    await open(); await p.fill('#ldTouchSum', 'typed and not saved');
    out.askedTyped = await leave();
    expect(out.askedTyped === 1, '11: real typing is still noticed: ' + out.askedTyped);
    await ctx.close();
  } catch (e) { errs.push('11 crashed: ' + e.message); }

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
