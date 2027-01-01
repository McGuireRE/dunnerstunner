// 060: Works with no signal (Tim, 7 December 2026: "Yes. Save offline"; "With no signal too"), against the mock database, with invented
// sample data only ("Owner One", "21 Signal Street"). Covers: a quick capture saved with no signal is kept on the phone (the line shown,
// the form ready for the next one) and, back online, sends once with its key, then its screenshot uploads to the lead's property; a reply
// lost after the database saved it: sent again with the same key, the same lead, nothing made twice; a loose address match waits as
// "Needs your tap" ("Same place" uses that record, "It's a different property" makes the second); a screenshot never uploaded onto a
// property file (kept here with the file's line until Done); two kept captures, one refused: the other saves, nothing lost, "Open it"
// puts it back into quick capture; no IndexedDB: said plainly, the online save still works; the portal opened from closed with no
// signal (a stored sign-in): Home with "No signal", quick capture, the First visit, "This needs signal" elsewhere, carrying on when the
// signal returns; with no stored sign-in, the sign-in page says it needs signal; Home's Needs you counts captures that need his tap.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const SHOT = 'Post or listing screenshot';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' }), prop('PW', '5 Weak Road, Kenmure, Dunedin')], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [],
  lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [],
  record_shelf: [], crm_contacts: [], property_notes: [], property_documents: [] });
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
// navigator.onLine as the test says (fakeOffline): the page can still load from the test's routes while it believes it has no signal
const FAKE_ONLINE = () => { const d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'onLine'); Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get() { try { if (localStorage.getItem('fakeOffline') === '1') return false; } catch (_) { } return d.get.call(this); } }); };
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (o) => {
    o = o || {};
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: process.env.DC_SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.addInitScript(FAKE_ONLINE);
    // counts the asks for lasting storage (navigator.storage.persist)
    await ctx.addInitScript(() => { try { const s = navigator.storage; if (s && s.persist) { const f = s.persist.bind(s); s.persist = () => { window.__persist = (window.__persist || 0) + 1; return f(); }; } } catch (_) { } });
    if (o.noIdb) await ctx.addInitScript(() => { Object.defineProperty(window, 'indexedDB', { configurable: true, get() { throw new Error('IndexedDB is blocked here'); } }); });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found|ServiceWorker|service worker/i.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 700);
  const signIn = async (p, s) => { await p.goto(PB); await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [s || seed(), AGENT]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 1000); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const kept = p => p.evaluate(() => new Promise(res => { try { const r = indexedDB.open('mre-capture', 1); r.onupgradeneeded = () => { if (!r.result.objectStoreNames.contains('captures')) r.result.createObjectStore('captures', { keyPath: 'key' }); }; r.onsuccess = () => { const q = r.result.transaction('captures').objectStore('captures').getAll(); q.onsuccess = () => res(q.result); q.onerror = () => res(null); }; r.onerror = () => res(null); } catch (_) { res(null); } }));
  const text = (p, sel) => p.evaluate(s => { const e = document.querySelector(s); return e ? e.textContent.replace(/\s+/g, ' ').trim() : ''; }, sel);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const noSignal = async (ctx, p, on) => { if (on) { await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await ctx.setOffline(true); } else { await ctx.setOffline(false); await p.evaluate(() => { localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); }); } await wait(p, 300); };
  const fillCapture = async (p, o) => {
    await p.fill('#ldPlace', o.place || ''); if (o.notes) await p.fill('#ldNotes', o.notes);
    if (o.name || o.email || o.phone) { await p.click('#ldWho summary'); if (o.name) await p.fill('#ldName', o.name); if (o.email) await p.fill('#ldEmail', o.email); if (o.phone) await p.fill('#ldPhone', o.phone); }
    if (o.shot) await p.setInputFiles('#ldShot', { name: o.shot, mimeType: 'image/png', buffer: png });
  };

  // ── 1. captured with no signal: kept on the phone, said plainly, form ready; back online it sends once, with its key ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads/new', 1500);
    await noSignal(ctx, p, true);
    expect(await p.isVisible('#ldNoSig') && /Matches are checked when it sends/.test(await text(p, '#ldNoSig')), '1: no signal, the page says matches are checked when it sends');
    await fillCapture(p, { place: '21 Signal Street, Kenmure, Dunedin', notes: 'Signal test one', name: 'Owner One', phone: '021 555 0101', shot: 'post-one.png' });
    await p.click('#ldSave'); await wait(p, 1500);
    out.keptNote = await text(p, '#bn-ldSave'); out.keptLine = await text(p, '[data-capbox] .cap-sum');
    expect(/Kept on this phone/.test(out.keptNote), '1: said under Save: ' + out.keptNote);
    expect(/^1 capture kept on this phone\. It saves when the signal returns\./.test(out.keptLine) && !(await p.$('[data-capbox] [data-cap-send]')), '1: the line, and no Send now with no signal: ' + out.keptLine);
    expect((await p.inputValue('#ldPlace')) === '' && (await p.inputValue('#ldNotes')) === '' && !(await p.$eval('#ldSave', e => e.disabled)), '1: the form is ready for the next capture');
    let d = await db(p); expect(!(d.leads || []).some(l => l.notes === 'Signal test one'), '1: nothing reached the database with no signal');
    let k = await kept(p); expect(k && k.length === 1 && k[0].state === 'waiting' && /^[0-9a-f-]{36}$/.test(k[0].key) && k[0].p.client_key === k[0].key && !!k[0].shot, '1: kept on the phone with its key and its screenshot: ' + JSON.stringify(k && k.map(x => x.state)));
    const key1 = k[0].key;
    expect(/Waiting for signal/.test(await text(p, '[data-capbox] .cap-list')), '1: the fold says it waits for signal');
    // the screenshot is held in the upload queue, not sent
    expect(!(await p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]'))).some(x => /^up:/.test(x)), '1: nothing uploaded with no signal');
    await p.evaluate(() => localStorage.setItem('callLog', '[]'));
    // a slow line, and every way of sending set off while the first is still out: never two sends in flight at once
    await p.evaluate(() => localStorage.setItem('mockSlowRpc', JSON.stringify({ agent_lead_create: 1200 })));
    await noSignal(ctx, p, false);
    await p.evaluate(() => { window.dispatchEvent(new Event('online')); window.dispatchEvent(new Event('online')); const x = document.querySelector('[data-capbox] [data-cap-send]'); if (x) x.click(); });
    await wait(p, 4500);
    await p.evaluate(() => localStorage.removeItem('mockSlowRpc'));
    d = await db(p); const L = (d.leads || []).filter(l => l.notes === 'Signal test one');
    expect(L.length === 1 && L[0].client_key === key1, '1: back online it saved once, with the key: ' + L.length);
    k = await kept(p); expect(k && k.length === 0, '1: the phone\'s copy is gone once saved');
    expect(!(await p.$('[data-capbox] .cap-box')), '1: the line goes once nothing is kept');
    const docs = (d.property_documents || []).filter(x => x.kind === SHOT);
    expect(docs.length === 1 && docs[0].property_id === L[0].property_id, '1: the screenshot uploaded to the lead\'s property: ' + JSON.stringify(docs.map(x => x.property_id)));
    const log = await p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]'));
    out.flight = await p.evaluate(() => (window.__flight || {}).agent_lead_create || null);
    expect(out.flight && out.flight.max === 1, '1: never two sends in flight at once: ' + JSON.stringify(out.flight));
    expect((d.leads || []).length === 1 && log.indexOf('rpc:agent_lead_create') >= 0 && log.findIndex(x => /^up:/.test(x)) > log.indexOf('rpc:agent_lead_create'), '1: one lead, and the screenshot uploaded only after it: ' + log.join(','));
    expect(!(await side(p)), '1: no sideways scroll');
    await ctx.close();
  } catch (e) { errs.push('1 crashed: ' + e.message); }

  // ── 2. the reply lost after the database saved it: sent again with the same key, the same lead, nothing twice ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads/new', 1500);
    await p.evaluate(() => localStorage.setItem('mockLoseReply', 'agent_lead_create'));
    await fillCapture(p, { place: '22 Lost Reply Lane, Kenmure, Dunedin', notes: 'Reply lost', name: 'Owner Lost', email: 'owner.lost@example.com', phone: '021 555 0102' });
    await p.click('#ldSave'); await wait(p, 1500);
    const count = d => ({ leads: (d.leads || []).filter(l => l.notes === 'Reply lost').length, props: (d.properties || []).filter(x => /Lost Reply Lane/.test(x.address)).length,
      people: (d.crm_contacts || []).filter(c => c.display_name === 'Owner Lost').length, avenues: (d.crm_contact_methods || []).filter(m => /owner\.lost|0102/.test(m.value)).length,
      links: (d.person_links || []).filter(x => x.source === 'lead').length, owners: (d.crm_property_links || []).length, notes: (d.property_notes || []).length, touches: (d.crm_communications || []).length, steps: (d.crm_tasks || []).length });
    const c1 = count(await db(p)); out.lost1 = c1;
    expect(c1.leads === 1 && c1.people === 1, '2: the database saved it although the reply was lost: ' + JSON.stringify(c1));
    expect(/Kept on this phone/.test(await text(p, '#bn-ldSave')) && (await kept(p)).length === 1, '2: the page, hearing nothing, kept it on the phone');
    await p.click('[data-capbox] [data-cap-send]'); await wait(p, 2000);
    const c2 = count(await db(p)); out.lost2 = c2;
    expect(JSON.stringify(c1) === JSON.stringify(c2), '2: sent again, nothing made twice (lead, place, person, avenues, links, notes, touches, steps): ' + JSON.stringify(c2));
    expect((await kept(p)).length === 0, '2: the phone\'s copy is gone');
    // and straight to the database: the same key twice is the same id, already_saved
    const key = (await db(p)).leads.find(l => l.notes === 'Reply lost').client_key;
    const r = await p.evaluate(async k => { const c = window.supabase.createClient('x', 'y'); const a = await c.rpc('agent_lead_create', { p: { kind: 'seller', address: 'Anything else', notes: 'changed', client_key: k } }); return a.data; }, key);
    const d3 = await db(p);
    expect(r && r.already_saved === true && r.id === d3.leads.find(l => l.notes === 'Reply lost').id && JSON.stringify(count(d3)) === JSON.stringify(c1) && !d3.leads.some(l => l.notes === 'changed'), '2: the same key again returns that lead and changes nothing: ' + JSON.stringify(r));
    await ctx.close();
  } catch (e) { errs.push('2 crashed: ' + e.message); }

  // ── 3. a loose match: waits as "Needs your tap"; "Same place" uses that record; "It's a different property" makes the second ──
  try {
    // the signal is gone before quick capture opens, so the records were never read (no matches can be offered)
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads', 1500);
    await noSignal(ctx, p, true); await p.click('#ldList a[data-plink="leads/new"]'); await wait(p, 1200);
    await fillCapture(p, { place: '5 Weak Rd, Kenmure, Dunedin', notes: 'Loose one' }); await p.click('#ldSave'); await wait(p, 1000);
    await fillCapture(p, { place: '5 Weak Rd, Kenmure, Dunedin', notes: 'Loose two' }); await p.click('#ldSave'); await wait(p, 1000);
    expect(!(await p.$('#ldMatches .ld-prop, [data-ld-prop]')), '3: no matches offered with no signal');
    await noSignal(ctx, p, false); await wait(p, 3000);
    let k = await kept(p);
    expect(k.length === 2 && k.every(c => c.state === 'tap' && c.match === '5 Weak Road, Kenmure, Dunedin'), '3: both wait as needing his tap, with the match the database found: ' + JSON.stringify(k.map(c => [c.state, c.match])));
    out.tapLine = await text(p, '[data-capbox] .cap-sum');
    expect(/2 need your tap/.test(out.tapLine) && (await p.$$('[data-capbox] [data-cap-same]')).length === 2, '3: shown open with Same place and It\'s a different property: ' + out.tapLine);
    let d = await db(p); expect(!(d.leads || []).some(l => /Loose/.test(l.notes)), '3: nothing saved before his tap');
    // Home's Needs you counts them
    await go(p, '', 2000); out.homeNeeds = await text(p, '#pNeeds');
    expect((out.homeNeeds.match(/Kept capture: same place or a different property\?/g) || []).length === 2, '3: Home\'s Needs you lists the two: ' + out.homeNeeds);
    await go(p, 'leads', 2000);
    const keyOf = async note => (await kept(p)).find(c => c.p.notes === note).key;
    const kOne = await keyOf('Loose one'), kTwo = await keyOf('Loose two');
    await p.click(`[data-cap-same="${kOne}"]`); await wait(p, 2500);
    d = await db(p); const one = d.leads.find(l => l.notes === 'Loose one');
    expect(one && one.property_id === 'PW', '3: "Same place" saved the lead on that record: ' + JSON.stringify(one && one.property_id));
    await p.click(`[data-cap-diff="${kTwo}"]`); await wait(p, 2500);
    d = await db(p); const two = d.leads.find(l => l.notes === 'Loose two');
    const tp = two && d.properties.find(x => x.id === two.property_id);
    expect(two && two.property_id !== 'PW' && tp && tp.profile_only && tp.address === '5 Weak Rd, Kenmure, Dunedin', '3: "It\'s a different property" made the second record: ' + JSON.stringify(tp));
    expect((await kept(p)).length === 0 && d.leads.filter(l => /Loose/.test(l.notes)).length === 2, '3: both saved once, nothing left on the phone');
    await ctx.close();
  } catch (e) { errs.push('3 crashed: ' + e.message); }

  // ── 4. a screenshot is never uploaded onto a property file: kept here with the file's line until Done ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads', 1500);
    await noSignal(ctx, p, true); await p.click('#ldList a[data-plink="leads/new"]'); await wait(p, 1200);
    await fillCapture(p, { place: '3 Example Road, Pine Hill, Dunedin', notes: 'At a file', shot: 'file-post.png' }); await p.click('#ldSave'); await wait(p, 1200);
    await noSignal(ctx, p, false); await wait(p, 3500);
    const d = await db(p), l = (d.leads || []).find(x => x.notes === 'At a file');
    expect(l && l.property_id === 'P1' && l.became_file_at, '4: the lead saved at the file\'s address, "Now a property file"');
    expect(!(d.property_documents || []).some(x => x.kind === SHOT), '4: nothing uploaded onto the property file');
    out.fileCard = await text(p, '[data-capbox] .cap-card');
    expect(/the screenshot stays here: add it on the file/.test(out.fileCard) && !!(await p.$('[data-capbox] .cap-card img.cap-shot')), '4: the file\'s line, with the picture: ' + out.fileCard);
    expect(!(await p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]'))).some(x => /^up:/.test(x) || x === 'rpc:agent_repo_add'), '4: no upload at all');
    const k = await kept(p); expect(k.length === 1 && k[0].state === 'file', '4: it stays on the phone until Done');
    await p.click('[data-cap-done]'); await wait(p, 800);
    expect((await kept(p)).length === 0 && !(await p.$('[data-capbox] .cap-box')) && (await p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-repo', 1); r.onsuccess = () => { const q = r.result.transaction('queue').objectStore('queue').getAll(); q.onsuccess = () => res(q.result.length); }; r.onerror = () => res(-1); }))) === 0, '4: Done takes it and its screenshot off the phone');
    await ctx.close();
  } catch (e) { errs.push('4 crashed: ' + e.message); }

  // ── 5. two kept, one refused: the other saves; nothing lost; "Open it" puts it back into quick capture ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads/new', 1500);
    await noSignal(ctx, p, true);
    await fillCapture(p, { place: 'Kenmure', notes: 'Refused one', name: 'Owner Two', email: 'not an email' }); await p.click('#ldSave'); await wait(p, 1000);
    await fillCapture(p, { place: '40 Good Street, Kenmure, Dunedin', notes: 'Good one' }); await p.click('#ldSave'); await wait(p, 1000);
    expect(/^2 captures kept on this phone\. They save when the signal returns\./.test(await text(p, '[data-capbox] .cap-sum')), '5: two kept');
    await noSignal(ctx, p, false); await wait(p, 3500);
    let d = await db(p);
    expect((d.leads || []).filter(l => l.notes === 'Good one').length === 1 && !(d.leads || []).some(l => l.notes === 'Refused one'), '5: the good one saved; the refused one did not');
    let k = await kept(p); out.refused = k.map(c => [c.state, c.reason]);
    expect(k.length === 1 && k[0].state === 'refused' && /Check the email address/.test(k[0].reason), '5: the refused one stays, with the database\'s reason: ' + JSON.stringify(out.refused));
    expect(/1 didn't save/.test(await text(p, '[data-capbox] .cap-sum')) && !!(await p.$('[data-capbox] [data-cap-open]')), '5: said plainly, with Open it');
    await p.click('[data-capbox] [data-cap-open]'); await wait(p, 1500);
    expect((await p.inputValue('#ldNotes')) === 'Refused one' && (await p.inputValue('#ldEmail')) === 'not an email' && (await p.inputValue('#ldName')) === 'Owner Two' && /Check the email address/.test(await text(p, '#ldFromCap')), '5: Open it put everything back into quick capture');
    expect((await kept(p)).length === 1, '5: still kept while he fixes it');
    await p.fill('#ldEmail', 'owner.two@example.com'); await p.click('#ldSave'); await wait(p, 2000);
    d = await db(p);
    expect((d.leads || []).filter(l => l.notes === 'Refused one').length === 1 && (await kept(p)).length === 0, '5: fixed and saved once; the kept copy went with it');
    await ctx.close();
  } catch (e) { errs.push('5 crashed: ' + e.message); }

  // ── 5b. (after the review) a first send that saved, but came back as an error that is not a lost signal (a gateway error after the
  // database had finished): "Didn't save"; "Open it", a change, Save: the capture's own key, so the same lead, never a second ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads', 1500);
    await noSignal(ctx, p, true); await p.click('#ldList a[data-plink="leads/new"]'); await wait(p, 1200);
    await fillCapture(p, { place: 'Glenleith', notes: 'Gateway one', name: 'Owner Gate', phone: '021 555 0155' }); await p.click('#ldSave'); await wait(p, 1000);
    expect((await p.evaluate(() => window.__persist || 0)) >= 1, '5b: a kept capture (no screenshot) asks the browser to keep its storage');
    const key = (await kept(p))[0].key;
    await p.evaluate(() => { localStorage.setItem('mockLoseReply', 'agent_lead_create'); localStorage.setItem('mockLoseReplyMsg', 'Bad gateway (502)'); });
    await noSignal(ctx, p, false); await wait(p, 3000);
    let d = await db(p), k = await kept(p);
    expect((d.leads || []).filter(l => l.client_key === key).length === 1 && k.length === 1 && k[0].state === 'refused' && /502/.test(k[0].reason), '5b: saved on the server, "Didn\'t save" on the phone: ' + JSON.stringify(k.map(c => [c.state, c.reason])));
    await p.click('[data-capbox] [data-cap-open]'); await wait(p, 1500);
    await p.fill('#ldNotes', 'Gateway one, changed'); await p.click('#ldSave'); await wait(p, 2200);
    d = await db(p);
    out.gateway = { leads: (d.leads || []).filter(l => /Gateway one/.test(l.notes)).length, sameKey: (d.leads || []).filter(l => l.client_key === key).length, people: (d.crm_contacts || []).filter(c => c.display_name === 'Owner Gate').length, page: !!(await p.$('#ldPage')) };
    expect(out.gateway.leads === 1 && out.gateway.sameKey === 1 && out.gateway.people === 1 && out.gateway.page && (await kept(p)).length === 0, '5b: Open it and Save gave the same lead, not two: ' + JSON.stringify(out.gateway));
    await ctx.close();
  } catch (e) { errs.push('5b crashed: ' + e.message); }

  // ── 5c. the same, with a screenshot, at a property file's address: the form stays ("Lead saved ... the screenshot stays here"), so
  // it says there that the capture had already saved and his change is not on it ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, 'leads', 1500);
    await noSignal(ctx, p, true); await p.click('#ldList a[data-plink="leads/new"]'); await wait(p, 1200);
    await fillCapture(p, { place: '3 Example Road, Pine Hill, Dunedin', notes: 'File gateway', shot: 'file-gate.png' }); await p.click('#ldSave'); await wait(p, 1200);
    await p.evaluate(() => { localStorage.setItem('mockLoseReply', 'agent_lead_create'); localStorage.setItem('mockLoseReplyMsg', 'Bad gateway (502)'); });
    await noSignal(ctx, p, false); await wait(p, 3000);
    await p.click('[data-capbox] [data-cap-open]'); await wait(p, 1500);
    // the records are read now, so the address is offered as the file it is: chosen, as he has to before Save
    await p.click('#ldMatches [data-ld-prop]'); await wait(p, 300);
    await p.fill('#ldNotes', 'File gateway, changed'); await p.click('#ldSave'); await wait(p, 2200);
    out.again = await text(p, '#ldShotKept');
    const d = await db(p), L = (d.leads || []).filter(l => /File gateway/.test(l.notes));
    expect(L.length === 1 && L[0].notes === 'File gateway', '5c: the same lead, as first saved: ' + JSON.stringify(L.map(l => l.notes)));
    expect(/already saved/.test(out.again) && /change you made just now is not on it/.test(out.again) && /the screenshot stays here/.test(out.again), '5c: said on the page that his change is not on it: ' + out.again);
    expect(!(await side(p)), '5c: no sideways scroll');
    if (process.env.DC_SHOTS) { fs.mkdirSync(process.env.DC_SHOTS, { recursive: true }); await p.screenshot({ path: path.join(process.env.DC_SHOTS, 'item7-already-saved-light.png') }); }
    await ctx.close();
  } catch (e) { errs.push('5c crashed: ' + e.message); }

  // ── 3b. (after the review) "Same place" chooses the record the database named: the oldest of two at that address ──
  try {
    const s = seed(), t0 = '2026-01-01T00:00:00.000Z', t1 = '2026-06-01T00:00:00.000Z';
    s.properties.push(prop('PNEW', '7 Twin Road, Kenmure, Dunedin', { created_at: t1, updated_at: t1 }), prop('POLD', '7 Twin Road, Kenmure, Dunedin', { created_at: t0, updated_at: t0 }));   // the newer first, so no order would pick it
    const { ctx, p } = await mk(); await signIn(p, s); await go(p, 'leads', 1500);
    await noSignal(ctx, p, true); await p.click('#ldList a[data-plink="leads/new"]'); await wait(p, 1200);
    await fillCapture(p, { place: '7 Twin Rd, Kenmure, Dunedin', notes: 'Twin one' }); await p.click('#ldSave'); await wait(p, 1000);
    await noSignal(ctx, p, false); await wait(p, 3000);
    const k = await kept(p); expect(k.length === 1 && k[0].state === 'tap', '3b: waits for his tap');
    await p.click('[data-cap-same]'); await wait(p, 2500);
    const l = ((await db(p)).leads || []).find(x => x.notes === 'Twin one');
    expect(l && l.property_id === 'POLD', '3b: "Same place" used the oldest record, as the database named it: ' + JSON.stringify(l && l.property_id));
    await ctx.close();
  } catch (e) { errs.push('3b crashed: ' + e.message); }

  // ── 6. no IndexedDB: said plainly; the online save still works; a capture with no signal is kept in this tab ──
  try {
    const { ctx, p } = await mk({ noIdb: true }); await signIn(p); await go(p, 'leads/new', 1500);
    await fillCapture(p, { place: 'Opoho', notes: 'No store online' }); await p.click('#ldSave'); await wait(p, 1800);
    let d = await db(p); expect((d.leads || []).filter(l => l.notes === 'No store online').length === 1 && !!(await p.$('#ldPage')), '6: the online save works and opens the lead');
    await go(p, 'leads/new', 1500); await noSignal(ctx, p, true);
    await fillCapture(p, { place: 'Roslyn', notes: 'No store offline' }); await p.click('#ldSave'); await wait(p, 1200);
    out.noStore = await text(p, '[data-capbox] .cap-sum');
    expect(/1 capture kept on this phone/.test(out.noStore) && /can't keep them if the page closes, so keep it open/.test(out.noStore), '6: kept in this tab, and said plainly: ' + out.noStore);
    await noSignal(ctx, p, false); await wait(p, 3000);
    d = await db(p); expect((d.leads || []).filter(l => l.notes === 'No store offline').length === 1 && !(await p.$('[data-capbox] .cap-box')), '6: sent once the signal returned');
    await ctx.close();
  } catch (e) { errs.push('6 crashed: ' + e.message); }

  // ── 7. the portal opened from closed with no signal ──
  try {
    const { ctx, p } = await mk(); await signIn(p); await go(p, '', 2000);   // signed in here once with signal: this phone knows the agent
    expect((await p.evaluate(() => localStorage.getItem('mrePortalAgent'))) === AGENT, '7: the agent is remembered on this phone after a sign-in with signal');
    await p.evaluate(() => { localStorage.setItem('fakeOffline', '1'); localStorage.setItem('mockOffline', '1'); localStorage.setItem('callLog', '[]'); });
    await go(p, '', 2500);
    out.offHome = { bar: await text(p, '#offBar'), needs: await text(p, '#pNeeds') };
    expect(out.offHome.bar === 'No signal. Quick capture, Out and about, diary notes, letter batches and the First visit work; the rest opens when the signal returns.' && !!(await p.$('#pHome')) && /needs signal/.test(out.offHome.needs) && !(await p.$('#pNeeds .loading')) && !(await p.$('#slowBoot')), '7: Home opens with the No signal line and nothing loading: ' + JSON.stringify(out.offHome));
    expect(!(await p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]'))).some(x => /^rpc:/.test(x)), '7: nothing asked of the database');
    expect(await p.isVisible('#pNav'), '7: the menu is there');
    // quick capture works
    await p.click('#pOffNew a'); await wait(p, 1200);
    await fillCapture(p, { place: '30 Closed Road, Kenmure, Dunedin', notes: 'Opened offline' }); await p.click('#ldSave'); await wait(p, 1200);
    expect(/Kept on this phone/.test(await text(p, '#bn-ldSave')) && (await kept(p)).length === 1, '7: quick capture kept it on the phone');
    // a page that needs the records says so in one line
    await p.click('#pNav a[data-plink="properties"]'); await wait(p, 1200);
    out.needsSignal = await text(p, '#pNeedsSignal .lede');
    expect(/^This needs signal\./.test(out.needsSignal) && !(await p.$('#main .loading')), '7: a page that needs the records: ' + out.needsSignal);
    await p.click('#pNav a[data-plink="people"]'); await wait(p, 800);
    expect(!!(await p.$('#pNeedsSignal')), '7: People needs signal too');
    await p.click('#pNav a[data-plink="prospecting"]'); await wait(p, 800);
    expect(/Your leads need signal/.test(await text(p, '#ldListOff')) && /1 capture kept on this phone/.test(await text(p, '[data-capbox] .cap-sum')), '7: Leads shows what is kept on the phone');
    // the First visit works from the phone
    await go(p, 'processes/first-visit', 1800);
    expect(!!(await p.$('#fvStart')) && !(await p.$('#main .loading')), '7: the First visit opens');
    await p.click('#fvStartNone'); await wait(p, 1500); expect(!!(await p.$('#fvPage')), '7: a First visit starts on the phone');
    await p.click('#pNav a[data-plink="properties"]'); await wait(p, 800);
    // (after the review) a shaky signal: the online event comes, but the sign-in refresh fails for want of signal: it stays as opened
    // offline (no sign-in page), and tries again on the next online event
    await p.evaluate(() => { window.__noReload = 1; localStorage.setItem('mockSessionNetErr', '1'); localStorage.removeItem('fakeOffline'); localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); });
    await wait(p, 1500);
    expect(!!(await p.$('#offBar')) && !(await p.$('#loginEmail')) && !!(await p.$('#pNeedsSignal')), '7: a refresh that fails on a shaky signal keeps it as opened offline, not the sign-in page');
    // the signal returns: it carries on without a reload
    await p.evaluate(() => { localStorage.removeItem('mockSessionNetErr'); window.dispatchEvent(new Event('online')); });
    await wait(p, 3500);
    expect((await p.evaluate(() => window.__noReload)) === 1, '7: no reload');
    expect(!(await p.$('#offBar')) && !(await p.$('#pNeedsSignal')) && !!(await p.$('#main .view-pad, #main h1')), '7: the No signal line goes and the page that needed signal opens');
    const d = await db(p); expect((d.leads || []).filter(l => l.notes === 'Opened offline').length === 1 && (await kept(p)).length === 0, '7: the kept capture saved once the signal returned');
    // no stored sign-in and no signal: the sign-in page says it needs signal
    await p.evaluate(() => { localStorage.removeItem('mocksession'); localStorage.setItem('fakeOffline', '1'); localStorage.setItem('mockOffline', '1'); });
    await go(p, '', 1500);
    out.loginOff = await text(p, '#loginOff');
    expect(!!(await p.$('#loginEmail')) && await p.isVisible('#loginOff') && /Signing in needs signal/.test(out.loginOff) && !(await p.$('#offBar')), '7: no sign-in on the phone: the sign-in page says it needs signal: ' + out.loginOff);
    // a sign-in this phone never confirmed as the agent never opens the portal offline
    await p.evaluate(() => { localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-1', email: 'someone.else@example.com' } })); });
    await go(p, '', 1500);
    expect(!(await p.$('#offBar')) && !(await p.$('#pHome')), '7: someone else\'s stored sign-in does not open it offline');
    // (after the review) opened offline, then with signal the answer is a plain "no session" (signed out elsewhere): the sign-in page
    await p.evaluate(ag => { localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mrePortalAgent', ag); localStorage.setItem('fakeOffline', '1'); localStorage.setItem('mockOffline', '1'); }, AGENT);
    await go(p, '', 1500); expect(!!(await p.$('#offBar')), '7: opened offline again');
    await p.evaluate(() => { localStorage.setItem('mockSessionGone', '1'); localStorage.removeItem('fakeOffline'); localStorage.removeItem('mockOffline'); window.dispatchEvent(new Event('online')); });
    await wait(p, 2000);
    expect(!!(await p.$('#loginEmail')) && !(await p.$('#offBar')), '7: with signal and no session, the sign-in page');
    await p.evaluate(() => localStorage.removeItem('mockSessionGone'));
    await ctx.close();
  } catch (e) { errs.push('7 crashed: ' + e.message); }

  await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
