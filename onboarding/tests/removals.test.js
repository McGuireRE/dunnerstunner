// 058: removals and the Healthy Homes start (Tim, 4 December 2026), against the mock database, with invented sample data only.
// Covers: the Appraisals list as compact rows under four chips with one "more" button a row; archive and back; a sent appraisal can be
// archived but never deleted, and archiving leaves its row and sealed copy exactly as they were; a never-sent draft deleted to Removed
// and brought back; the database's refusal shown under the button; a removed appraisal opened from an old link; the 30 days (off the
// list, no bring back, deleted for good with its comparables and photo files; a held one kept); the libraries fold; a property file
// started by mistake removed (only while nothing is signed, sent or filed), off Properties, Home, People and the First visit page, its
// address free again, its appraisal draft going and coming back with it; Bring back from Properties and from an old link, and refused
// when another file now has the address; Tim's own optional Healthy Homes start on a signed property, the reminder only once started;
// vendors reaching none of it; and no sideways scroll at 390 px in light and dark.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const now = new Date().toISOString(), ago = d => new Date(Date.now() - d * 864e5).toISOString();
const AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const av = (id, address, extra) => Object.assign({ id, property_id: null, title: address ? address + ': Market Appraisal' : 'Market appraisal', address, prepared_for: '', status: 'draft', kind: 'standard', fields: {}, sections: [], setup: {}, private_notes: '', created_at: now, updated_at: now }, extra || {});
const seed = () => ({
  properties: [prop('P1', '12 Sample Street, Liberton, Dunedin', { stage: 'signed' }), prop('P4', '7 Practice Lane, Dalmore, Dunedin'), prop('P5', '3 Example Road, Pine Hill, Dunedin')],
  property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '', user_id: 'v-1', role: 'owner', source: 'agreement', name_from: 'agreement' },
    { id: 'PP4', property_id: 'P4', position: 1, legal_name: 'Owner Four', pref_name: '', email: '', phone: '', user_id: null, role: 'owner', source: 'agent', name_from: 'agent' }],
  agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '12 Sample Street, Liberton, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: now, updated_at: now, signed_at: now, countersigned_at: now }],
  agreement_people: [{ id: 'AP1', agreement_id: 'A1', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '', user_id: 'v-1', signed_at: now }],
  agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [],
  property_inspections: [{ id: 'I4', property_id: 'P4', status: 'in_progress', started_at: now, finished_at: null, sent_at: null, facts: {}, declaration: {}, notes: {}, created_by: AGENT }],
  appraisal_views: [av('AV1', '3 Example Road, Pine Hill, Dunedin', { property_id: 'P5', prepared_for: 'Owner Two' }), av('AV2', '7 Practice Lane, Dalmore, Dunedin', { property_id: 'P4', updated_at: ago(3) }), av('AV3', '', { updated_at: ago(1) }),
    av('AV9', '9 Trial Terrace, Liberton, Dunedin', { status: 'sent', prepared_for: 'Owner Three', updated_at: ago(9) })],
  appraisal_snapshots: [{ id: 'S9', appraisal_id: 'AV9', chain_id: 'AV9', property_id: null, version: 1, content: { title: 'sealed' }, paths: [], recipients: [], sent_by: AGENT, sent_at: ago(9), sealed_at: ago(9), seal_sha256: 'abc' }],
  appraisal_comps: [{ id: 'C3', appraisal_id: 'AV3', position: 1, address: '1 Comparable Way', shown: true }, { id: 'C1', appraisal_id: 'AV1', position: 1, address: '2 Comparable Way', shown: true }],
  appraisal_media: [{ id: 'M3', appraisal_id: 'AV3', comp_id: 'C3', path: 'appraisals/AV3/comps/C3/one.jpg', position: 1 }],
  appraisal_assets: [], record_shelf: [],
});
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const wait = (p, ms) => p.waitForTimeout(ms || 700);
  const signIn = async (p, email, s) => { await p.goto(PB); await p.evaluate(([s, e, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: e === ag ? 'agent-1' : 'v-1', email: e } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [s || seed(), email, AGENT]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 900); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  // change the mock's own data in place (as another request would leave it), so the page's next call sees it
  const setDb = (p, fn, arg) => p.evaluate(([f, a]) => { const d = window.__mockDB; (new Function('d', 'a', f))(d, a); localStorage.setItem('mockdb', JSON.stringify(d)); }, [fn, arg]);
  const putDb = (p, k) => p.evaluate(k => { const d = window.__mockDB; Object.keys(d).forEach(x => { delete d[x]; }); Object.assign(d, k); localStorage.setItem('mockdb', JSON.stringify(d)); }, k);
  const rpc = (p, name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const chips = p => p.$$eval('#apvList [data-apvtab]', bs => bs.map(x => x.textContent.replace(/\s+/g, ' ').trim()).join('|'));
  const tab = async (p, k) => { await p.click(`#apvList [data-apvtab="${k}"]`); await wait(p, 500); };
  const more = async (p, id) => { await p.click(`#apvList [data-apvmore="${id}"]`); await wait(p, 150); };
  const actsOf = (p, id) => p.$$eval(`#apvAct-${id} .toolbar > *`, e => e.map(x => x.textContent.trim()));
  const doIt = async (p, id, what) => { await p.click(`#apvAct-${id} [data-apvdo="${what}"]`); await wait(p, 600); };
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `removals_${n}.png`), fullPage: true });

  for (const scheme of ['light', 'dark']) {
    // ── 1. The Appraisals list ──
    const A = await mk(390, scheme), p = A.p;
    await signIn(p, AGENT); await go(p, 'appraisals');
    out[scheme + 'Chips'] = await chips(p);
    expect(out[scheme + 'Chips'] === 'Drafts 3|Sent 1|Archived 0|Removed 0', scheme + ' chips with counts: ' + out[scheme + 'Chips']);
    const rows = await p.$$eval('#apvRows li[data-apvrow]', t => t.map(r => r.querySelector('.lt-t').innerText.replace(/\s+/g, ' ').trim() + ' / ' + r.querySelector('.lt-kind').textContent));
    out[scheme + 'Rows'] = rows;
    expect(rows.length === 3 && /^3 Example Road Pine Hill · Owner Two Updated today \/ Draft$/.test(rows[0]) && /^No address yet no owner yet Updated \d+ \w+( \d{4})? \/ Draft$/.test(rows[1]) && /^7 Practice Lane Dalmore · no owner yet Updated \d+ \w+( \d{4})? \/ Draft$/.test(rows[2]), scheme + ' rows: address, suburb, owner, when, Draft: ' + JSON.stringify(rows));
    expect(await p.$$eval('#apvRows .apv-act', t => t.every(x => x.hidden)), scheme + ' the actions start folded');
    expect(!!(await p.$('#apvNewRow a[data-plink="appraisals/new"]')) && (await p.textContent('#apvNewRow a')) === '+ New', scheme + ' one + New at the top');
    // the libraries left the foot of the list for My settings, behind the picture
    const libs = await p.$$eval('#acctMenu a', a => a.map(x => x.getAttribute('data-plink')));
    expect(!(await p.$('#apvLibs')) && ['appraisals/templates', 'appraisals/questions', 'appraisals/documents', 'appraisals/sales', 'appraisals/market', 'appraisals/reviews', 'settings/about', 'settings/report-picture'].every(x => libs.includes(x)), scheme + ' no fold of libraries; all of them in My settings: ' + libs.join('|'));
    expect(!(await side(p)), scheme + ' Appraisals list: no sideways scroll at 390');
    const tap = await p.$eval('#apvList [data-apvmore="AV1"]', x => { const r = x.getBoundingClientRect(); return [Math.round(r.width), Math.round(r.height)]; });
    expect(tap[0] >= 44 && tap[1] >= 44, scheme + ' the more button is a full tap target: ' + tap);
    // a draft: See their pages, Present, Archive, Delete
    await more(p, 'AV2');
    expect((await actsOf(p, 'AV2')).join('|') === 'See their pages|Present|Archive|Delete' && /Never sent, so it can be deleted. It sits in Removed for 30 days first/.test(await p.textContent('#apvAct-AV2')), scheme + ' a draft row: ' + (await actsOf(p, 'AV2')));
    expect(!(await side(p)), scheme + ' a row opened: no sideways scroll');
    if (scheme === 'light') await shot(p, 'list');
    await more(p, 'AV1');
    expect(await p.$eval('#apvAct-AV2', x => x.hidden) && !(await p.$eval('#apvAct-AV1', x => x.hidden)), scheme + ' one row open at a time');
    // archive and back
    await doIt(p, 'AV1', 'archive');
    expect((await chips(p)) === 'Drafts 2|Sent 1|Archived 1|Removed 0', scheme + ' archived: ' + (await chips(p)));
    let d = await db(p);
    expect(d.record_shelf.length === 1 && d.record_shelf[0].state === 'archived' && d.appraisal_views.find(v => v.id === 'AV1').status === 'draft', scheme + ' archiving writes only the shelf');
    await tab(p, 'archived'); await more(p, 'AV1');
    expect((await actsOf(p, 'AV1')).join('|') === 'See their pages|Present|Back to the list|Delete', scheme + ' an archived draft: ' + (await actsOf(p, 'AV1')));
    await doIt(p, 'AV1', 'unarchive');
    expect((await chips(p)) === 'Drafts 3|Sent 1|Archived 0|Removed 0' && (await db(p)).record_shelf.length === 0, scheme + ' back on the list');
    // a sent one: archive only, and nothing of it changes
    await tab(p, 'sent'); await more(p, 'AV9');
    const sentRow = await p.$eval('#apvRows li[data-apvrow="AV9"] .lt-t', r => r.innerText.replace(/\s+/g, ' ').trim());
    expect(/^9 Trial Terrace Liberton · Owner Three Sent \d+ \w+( \d{4})?$/.test(sentRow), scheme + ' a sent row: ' + sentRow);
    expect((await actsOf(p, 'AV9')).join('|') === 'Open|Their copy|Archive' && /so it can't be deleted\. Archiving takes it off this list; their link and sealed copy stay as they are/.test(await p.textContent('#apvAct-AV9')), scheme + ' a sent row has no Delete: ' + (await actsOf(p, 'AV9')));
    if (scheme === 'light') await shot(p, 'sent');
    const before = await db(p);
    await doIt(p, 'AV9', 'archive');
    d = await db(p);
    expect(JSON.stringify(d.appraisal_views.find(v => v.id === 'AV9')) === JSON.stringify(before.appraisal_views.find(v => v.id === 'AV9')) && JSON.stringify(d.appraisal_snapshots) === JSON.stringify(before.appraisal_snapshots), scheme + ' archiving a sent appraisal leaves its row and sealed copy untouched');
    expect((await chips(p)) === 'Drafts 3|Sent 0|Archived 1|Removed 0', scheme + ' the sent one is archived');
    let r = await rpc(p, 'agent_appraisal_shelve', { p_id: 'AV9', p_action: 'remove' });
    expect(/has been sent, so it can't be deleted/.test(r.err || ''), scheme + ' the database refuses to delete a sent appraisal: ' + JSON.stringify(r));
    expect((await db(p)).record_shelf.find(s => s.record_id === 'AV9').state === 'archived', scheme + ' and it stays archived');
    await rpc(p, 'agent_appraisal_shelve', { p_id: 'AV9', p_action: 'unarchive' });
    // delete a never-sent draft: Removed, with Bring back
    await tab(p, 'drafts'); await more(p, 'AV3'); await doIt(p, 'AV3', 'remove');
    expect((await chips(p)) === 'Drafts 2|Sent 1|Archived 0|Removed 1', scheme + ' deleted to Removed: ' + (await chips(p)));
    d = await db(p);
    expect(d.appraisal_views.some(v => v.id === 'AV3') && d.appraisal_comps.some(c => c.id === 'C3') && d.record_shelf.find(s => s.record_id === 'AV3').state === 'removed', scheme + ' nothing is deleted yet: it waits in Removed');
    await tab(p, 'removed');
    const goneRow = await p.$eval('#apvRows tr', t => t.innerText.replace(/\s+/g, ' ').trim());
    expect(/^No address yet Removed today · gone for good on \d+ \w+( \d{4})? Bring back$/.test(goneRow) && /wait here for 30 days, then they are deleted for good/.test(await p.textContent('#apvList')), scheme + ' the Removed list: ' + goneRow);
    expect(!(await side(p)), scheme + ' Removed: no sideways scroll');
    if (scheme === 'light') await shot(p, 'removed');
    // opened from an old link: the notice, in place of the page
    await go(p, 'appraisals/AV3');
    expect(!!(await p.$('#apvGone #apvBringBack')) && /is in Removed\. It is deleted for good on/.test(await p.textContent('#apvGone')) && !(await p.$('#apvDoc')), scheme + ' a removed appraisal opened by its link shows the notice');
    await go(p, 'appraisals/AV3/setup');
    expect(!!(await p.$('#apvGone')), scheme + ' and so does its set-up page');
    await p.click('#apvBringBack'); await wait(p);
    expect(!(await p.$('#apvGone')) && !(await db(p)).record_shelf.length, scheme + ' Bring back from the notice');
    // Bring back from the list
    await go(p, 'appraisals'); await more(p, 'AV3'); await doIt(p, 'AV3', 'remove'); await tab(p, 'removed');
    await p.click('#apvList [data-apvdo="restore"]'); await wait(p);
    expect((await chips(p)) === 'Drafts 3|Sent 1|Archived 0|Removed 0', scheme + ' brought back from the list: ' + (await chips(p)));
    // the database's own refusal shows under the button (Questions before we meet started from the draft)
    await setDb(p, "d.prelistings.push({ id: 'L1', address: 'x', contact_name: 'Owner Two', contact_email: 'owner.two@example.com', status: 'appraisal', property_id: 'P5', appraisal_id: 'AV1', answers: {}, plan: {}, created_at: a, updated_at: a });", now);
    await p.click('#apvAct-AV1 [data-apvdo="remove"]').catch(() => null); await go(p, 'appraisals'); await more(p, 'AV1');
    // the page already knows that one: its row offers Archive only, and says why
    expect((await actsOf(p, 'AV1')).join('|') === 'See their pages|Present|Archive' && /It can't be deleted: it is an update of an appraisal already sent, or Questions before we meet were started from it\. It can be archived\./.test(await p.textContent('#apvAct-AV1')), scheme + ' a draft the database would refuse has no Delete: ' + (await actsOf(p, 'AV1')));
    r = await rpc(p, 'agent_appraisal_shelve', { p_id: 'AV1', p_action: 'remove' });
    expect(/Questions before we meet were started from this appraisal, so it can't be deleted\. Archive it instead/.test(r.err || '') && !(await db(p)).record_shelf.length, scheme + ' and the database refuses it, moving nothing');
    // a refusal the page did not expect shows under the button
    await p.evaluate(() => localStorage.setItem('mockRpcError', JSON.stringify({ name: 'agent_appraisal_shelve', message: 'A vendor has answered or opened something on this appraisal, so it can\'t be deleted. Archive it instead' })));
    await more(p, 'AV3'); await p.click('#apvAct-AV3 [data-apvdo="remove"]'); await wait(p);
    expect(/A vendor has answered or opened something on this appraisal/.test(await p.textContent('#apvList')) && !(await db(p)).record_shelf.length, scheme + ' a refusal is shown, and nothing moved');
    await p.evaluate(() => localStorage.removeItem('mockRpcError'));
    await setDb(p, "d.prelistings = [];");
    // ── 2. The 30 days ──
    await go(p, 'appraisals'); await more(p, 'AV3'); await doIt(p, 'AV3', 'remove');
    await setDb(p, "d.record_shelf.forEach(s => { s.at = a; });", ago(29.9));
    await go(p, 'appraisals');
    expect((await chips(p)) === 'Drafts 2|Sent 1|Archived 0|Removed 1' && (await db(p)).appraisal_views.some(v => v.id === 'AV3'), scheme + ' day 29: still in Removed, still there');
    r = await rpc(p, 'agent_appraisal_purge', { p_id: 'AV3', p_dry: false });
    expect(/kept for 30 days first/.test(r.err || ''), scheme + ' not deleted for good before 30 days: ' + JSON.stringify(r));
    await setDb(p, "d.record_shelf.forEach(s => { s.at = a; });", ago(30.1));
    r = await rpc(p, 'agent_appraisal_shelve', { p_id: 'AV3', p_action: 'restore' });
    expect(/more than 30 days/.test(r.err || ''), scheme + ' after 30 days it can no longer be brought back: ' + JSON.stringify(r));
    await go(p, 'appraisals/AV3');
    expect(!!(await p.$('#apvGone')) && !(await p.$('#apvBringBack')) && /more than 30 days ago/.test(await p.textContent('#apvGone')), scheme + ' its old link says so, with no Bring back');
    await p.evaluate(() => localStorage.setItem('callLog', '[]'));
    await go(p, 'appraisals', 1500);
    d = await db(p);
    expect((await chips(p)) === 'Drafts 2|Sent 1|Archived 0|Removed 0', scheme + ' after 30 days it is off the Removed list: ' + (await chips(p)));
    expect(!d.appraisal_views.some(v => v.id === 'AV3') && !d.appraisal_comps.some(c => c.id === 'C3') && !d.appraisal_media.some(m => m.id === 'M3') && !d.record_shelf.length && d.appraisal_comps.some(c => c.id === 'C1') && d.appraisal_views.length === 3, scheme + ' and deleted for good, with its comparables and photo records, and nothing else');
    // one that something kept for good now points at is held: never deleted, off the lists
    await more(p, 'AV1'); await doIt(p, 'AV1', 'remove');
    await setDb(p, "d.record_shelf.forEach(s => { s.at = a; }); d.appraisal_priorities = [{ id: 'PR1', chain_id: 'AV1', property_id: 'P5', email: 'owner.two@example.com' }];", ago(31));
    await go(p, 'appraisals', 1500);
    d = await db(p);
    expect(d.appraisal_views.some(v => v.id === 'AV1') && d.appraisal_comps.some(c => c.id === 'C1') && /answered or opened/.test((d.record_shelf[0].kept || {}).held || ''), scheme + ' a draft a vendor has since answered on is held, not deleted: ' + JSON.stringify(d.record_shelf));
    expect((await chips(p)) === 'Drafts 1|Sent 1|Archived 0|Removed 0', scheme + ' and stays off the lists: ' + (await chips(p)));
    await A.ctx.close();

    // ── 3. A property file started by mistake ──
    const B = await mk(390, scheme), q = B.p;
    await signIn(q, AGENT); await go(q, '');
    expect(/Disclosures check started, not finished/.test(await q.textContent('#pNeeds')), scheme + ' Home shows the unfinished check on the mistaken file');
    await go(q, 'properties/P1', 1500);
    expect(/^This file is kept ?This file has been through signing, so it can't be removed\./.test((await q.$eval('#pfRmBox', x => x.textContent)).replace(/\s+/g, ' ').trim()) && !(await q.$('#pfRemove')), scheme + ' a signed property says why it is kept, with nothing to tap (096)');
    r = await rpc(q, 'agent_property_shelve', { p_id: 'P1', p_action: 'remove' });
    expect(/been through signing, so it can't be removed/.test(r.err || ''), scheme + ' and the database refuses it: ' + JSON.stringify(r));
    await go(q, 'properties/P4', 1500);
    const rmFold = await q.$eval('#pf-rm', x => ({ open: x.open, last: x === x.parentElement.lastElementChild, sum: x.querySelector('summary').innerText.replace(/\s+/g, ' ').trim() }));
    expect(!rmFold.open && rmFold.last && rmFold.sum === 'Remove this file Started by mistake?', scheme + ' the Remove fold is last, closed: ' + JSON.stringify(rmFold));
    await q.click('#pf-rm > summary'); await wait(q, 200);
    expect(/Remove this file\?\s*These go with it:\s*1 draft appraisal\s*1 disclosures check\s*1 person named on it\s*Owner Four\s*It waits in Removed for 30 days\. You can bring it all back until then\./.test(await q.textContent('#pf-rm')), scheme + ' the fold says what goes with it (096): ' + (await q.textContent('#pf-rm')).replace(/\s+/g, ' '));
    expect(!(await side(q)), scheme + ' the property file with the fold open: no sideways scroll');
    if (scheme === 'light') { await q.$eval('#pf-rm', x => x.scrollIntoView({ block: 'center' })); await q.screenshot({ path: path.join(__dirname, 'out', 'removals_file.png') }); }
    await q.click('#pfRemove'); await wait(q, 1200);
    out[scheme + 'After'] = await q.evaluate(() => location.pathname);
    expect(out[scheme + 'After'] === '/portal/properties', scheme + ' removing goes back to Properties: ' + out[scheme + 'After']);
    await q.click('#main [data-filter="all"]'); await wait(q);   // 096: he lands on Removed
    const list = await q.$eval('#main', m => m.innerText);
    expect(!/7 Practice Lane/.test(list.replace(/Removed[\s\S]*$/, '')) && /12 Sample Street/.test(list) && /Removed 1/.test(list.replace(/\s+/g, ' ')), scheme + ' off the list, with a Removed chip');
    d = await db(q);
    const sp = d.record_shelf.find(s => s.kind === 'property'), sa = d.record_shelf.find(s => s.kind === 'appraisal');
    expect(d.properties.find(x => x.id === 'P4').address === '' && sp.kept.address === '7 Practice Lane, Dalmore, Dunedin' && sp.label === '7 Practice Lane, Dalmore, Dunedin' && sa.record_id === 'AV2' && sa.kept.with_property === 'P4' && d.appraisal_views.some(v => v.id === 'AV2') && d.property_people.some(x => x.id === 'PP4'), scheme + ' the address is released and kept on the shelf; its draft goes with it; nothing is deleted');
    await go(q, '');
    expect(!/Disclosures check started/.test(await q.textContent('#pNeeds')), scheme + ' Home no longer shows work on the removed file');
    await go(q, 'people');
    expect(!/Owner Four/.test(await q.textContent('#main')) && /Owner One/.test(await q.textContent('#main')), scheme + ' People no longer lists the removed file\'s people');
    await go(q, 'appraisals');
    expect((await chips(q)) === 'Drafts 2|Sent 1|Archived 0|Removed 1', scheme + ' its appraisal draft is in Removed: ' + (await chips(q)));
    await tab(q, 'removed');
    const withFile = await q.$eval('#apvRows tr', t => t.innerText.replace(/\s+/g, ' ').trim());
    expect(/^7 Practice Lane, Dalmore, Dunedin Removed today with its property file · gone for good on .* Its file$/.test(withFile) && !(await q.$('#apvList [data-apvdo="restore"]')), scheme + ' shown as removed with its file, brought back only with it: ' + withFile);
    r = await rpc(q, 'agent_appraisal_shelve', { p_id: 'AV2', p_action: 'restore' });
    expect(/came off with its property file/.test(r.err || ''), scheme + ' the database says the same');
    await go(q, 'appraisals/AV2');
    expect(/came off with its property file/.test(await q.textContent('#apvGone')) && !(await q.$('#apvBringBack')), scheme + ' and so does its old link');
    // a removed file takes no new work, from an old link or a phone's saved list
    for (const [fn, args] of [['agent_fv_start', { p_id: 'FVX', p_property: 'P4', p_address: '', p_from: 'address', p_prelisting: null, p_started_at: now }], ['agent_inspection_start', { p_property: 'P4', p_address: null }], ['agent_appraisal_create', { p_property: 'P4', p_address: null }]]) {
      r = await rpc(q, fn, args); expect(/This property file is in Removed\. Bring it back first/.test(r.err || ''), scheme + ' ' + fn + ' is refused on a removed file: ' + JSON.stringify(r)); }
    r = await q.evaluate(async () => { const c = window.supabase.createClient('x', 'y'), o = {}; for (const t of ['agreements', 'prelistings', 'first_visits']) o[t] = ((await c.from(t).insert({ property_id: 'P4', address: '1 Sneak Street' })).error || {}).message || 'ALLOWED'; return o; });
    expect(Object.values(r).every(x => /in Removed/.test(x)), scheme + ' and so is a new agreement, questions or visit on it: ' + JSON.stringify(r));
    // and it never takes its address back: a draft agreement on it, changed from an old link, leaves the file's address released
    await setDb(q, "d.agreements.push({ id: 'A4', ref: 'MRE-2026-1004', property_id: 'P4', status: 'draft', address: '7 Practice Lane, Dalmore, Dunedin', config: {}, answers: {}, legal: {}, created_at: a, updated_at: a });", now);
    await q.evaluate(async () => { await window.supabase.createClient('x', 'y').from('agreements').update({ address: '7 Practice Lane, Dalmore, Dunedin', config: { title: 'OT1/1' } }).eq('id', 'A4'); });
    d = await db(q);
    expect(d.properties.find(x => x.id === 'P4').address === '' && d.properties.find(x => x.id === 'P4').title_ref === 'OT1/1', scheme + ' the address stays released while the rest of the change lands: ' + JSON.stringify(d.properties.find(x => x.id === 'P4').address));
    for (const a of ['properties/P4/agreement/A4', 'properties/P4/agreement/A4/edit', 'properties/P4/agreement/new', 'properties/P4/first-visit/new', 'properties/P4/offers/new']) { await go(q, a, 1000);
      expect(!!(await q.$('#pfGone')), scheme + ' ' + a + ' shows the Removed notice'); }
    await setDb(q, "d.agreements = d.agreements.filter(x => x.id !== 'A4'); d.agreement_people = (d.agreement_people || []).filter(x => x.agreement_id !== 'A4'); d.properties.find(x => x.id === 'P4').title_ref = null;");
    // the address is free again: a new file can start at it
    r = await rpc(q, 'agent_inspection_start', { p_property: null, p_address: '7 Practice Lane, Dalmore, Dunedin' });
    expect(!r.err && r.data && r.data.created_property === true, scheme + ' the same address starts a new file: ' + JSON.stringify(r));
    const newPid = r.data.property_id;
    // Bring back is refused while another file has the address, and says why
    await go(q, 'properties'); await q.click('#main [data-filter="removed"]'); await wait(q);
    const offRow = await q.$eval('#pOffList > .card', t => t.innerText.replace(/\s+/g, ' ').trim());
    expect(/^7 Practice Lane, Dalmore, Dunedin Removed today\. 30 days left to bring it back\. With 1 draft appraisal, 1 disclosures check, 1 person Bring it back$/.test(offRow) && /waits here for 30 days\. After that it stays hidden for good\. Nothing in it is wiped/.test(await q.textContent('#main')), scheme + ' Properties, Removed: ' + offRow);
    expect(!(await side(q)), scheme + ' Properties, Removed: no sideways scroll');
    if (scheme === 'light') await shot(q, 'properties_removed');
    await q.click('#pOffList [data-pback]'); await wait(q);
    expect(/Another property file now has this address \(7 Practice Lane, Dalmore, Dunedin\)/.test(await q.textContent('#main')) && (await db(q)).record_shelf.some(s => s.kind === 'property'), scheme + ' refused while another file has the address');
    await setDb(q, "d.properties = d.properties.filter(x => x.id !== a); d.property_inspections = d.property_inspections.filter(x => x.property_id !== a);", newPid);
    // from an old link: the notice, and Bring back
    await go(q, 'properties/P4', 1200);
    expect(!!(await q.$('#pfGone #pfBringBack')) && /This file is in Removed\. You can bring it back until/.test(await q.textContent('#pfGone')) && (await q.textContent('#pfGone h1')) === '7 Practice Lane, Dalmore, Dunedin', scheme + ' a removed file opened by its link shows the notice');
    await q.click('#pfBringBack'); await wait(q, 1500);
    d = await db(q);
    expect(d.properties.find(x => x.id === 'P4').address === '7 Practice Lane, Dalmore, Dunedin' && !d.record_shelf.length && (await q.textContent('h1')) === '7 Practice Lane, Dalmore, Dunedin' && !!(await q.$('#pf-rm')), scheme + ' brought back: its address, its page, and its appraisal draft off the shelf: ' + JSON.stringify(d.record_shelf));
    await go(q, 'appraisals');
    expect((await chips(q)) === 'Drafts 3|Sent 1|Archived 0|Removed 0', scheme + ' the draft is back on the list');
    // an archived draft that went with its file comes back archived; the 30 days apply to the file too
    await rpc(q, 'agent_appraisal_shelve', { p_id: 'AV2', p_action: 'archive' });
    await rpc(q, 'agent_property_shelve', { p_id: 'P4', p_action: 'remove' });
    await setDb(q, "d.record_shelf.forEach(s => { s.at = a; });", ago(31));
    r = await rpc(q, 'agent_property_shelve', { p_id: 'P4', p_action: 'restore' });
    expect(/more than 30 days/.test(r.err || ''), scheme + ' a file removed more than 30 days ago is not brought back here');
    await go(q, 'properties');
    expect(!(await q.$('#main [data-filter="removed"]')) && !/7 Practice Lane/.test(await q.textContent('#main')), scheme + ' and it has left the Removed list');
    await go(q, 'properties/P4', 1200);
    expect(!!(await q.$('#pfGone')) && !(await q.$('#pfBringBack')) && /more than 30 days ago/.test(await q.textContent('#pfGone')), scheme + ' its old link says so');
    await setDb(q, "d.record_shelf.forEach(s => { s.at = a; });", ago(2));
    await rpc(q, 'agent_property_shelve', { p_id: 'P4', p_action: 'restore' });
    d = await db(q);
    expect(d.record_shelf.length === 1 && d.record_shelf[0].record_id === 'AV2' && d.record_shelf[0].state === 'archived' && !d.record_shelf[0].kept.with_property, scheme + ' an archived draft comes back archived: ' + JSON.stringify(d.record_shelf));
    // each thing that keeps a file: something sent, signed or filed
    for (const [what, fn, re] of [
      ['a sent agreement', "d.agreements.push({ id: 'A4', property_id: 'P4', status: 'sent', address: 'x', config: {}, answers: {}, legal: {}, created_at: a })", /sent, signed or had an ID check/],
      ['questions sent', "d.prelistings.push({ id: 'L4', property_id: 'P4', status: 'appraisal', invited_at: a, contact_email: 'owner.four@example.com', answers: {}, plan: {} })", /Questions before we meet were sent for this file on \d+ \w+, so/],
      ['a sent appraisal', "d.appraisal_snapshots.push({ id: 'S4', appraisal_id: 'AV2', chain_id: 'AV2', property_id: 'P4', version: 1 })", /An appraisal was sent to the owner, so/],
      ['an offer', "(d.property_offers ||= []).push({ id: 'O4', property_id: 'P4', amount: 1, source: 'manual' })", /has an offer/],
      ['a document nobody can say who filed', "(d.property_documents ||= []).push({ id: 'D4', property_id: 'P4', folder: 'title', kind: 'Record of title', source: 'uploaded' })", /can't be told who filed "Record of title"/],
      ['a client sign-in', "d.property_people.find(x => x.id === 'PP4').user_id = 'v-9'", /client's sign-in is linked/]]) {
      const keep = await db(q); await setDb(q, fn, now);
      const c = await rpc(q, 'agent_property_removable', { p_id: 'P4' }), x = await rpc(q, 'agent_property_shelve', { p_id: 'P4', p_action: 'remove' });
      expect(c.data && c.data.ok === false && re.test(c.data.why) && re.test(x.err || ''), scheme + ' kept because of ' + what + ': ' + JSON.stringify([c, x]));
      await putDb(q, keep);
    }
    // photos alone do not keep a file
    await setDb(q, "(d.property_documents ||= []).push({ id: 'D5', property_id: 'P4', folder: 'photos', kind: 'Photo', source: 'uploaded', created_by: 'agent-test@example.com' }); (d.property_document_events ||= []).push({ id: 'E5', property_id: 'P4', document_id: 'D5', actor: 'agent-test@example.com', kind: 'added', at: '2026-12-01T00:00:00Z' })");
    expect((await rpc(q, 'agent_property_removable', { p_id: 'P4' })).data.ok === true, scheme + ' a file with only photos can still be removed');
    await B.ctx.close();

    // ── 4. Tim's own, optional Healthy Homes start ──
    const C = await mk(390, scheme), h = C.p;
    await signIn(h, AGENT); await go(h, '');
    expect(!/Healthy Homes/.test(await h.textContent('#pNeeds')), scheme + ' no Healthy Homes reminder before one is started');
    await go(h, 'properties/P4', 1500);
    expect(!(await h.$('#hhStart')), scheme + ' no Healthy Homes start on a property with no signed agreement');
    r = await rpc(h, 'agent_form_start', { p_property: 'P4', p_kind: 'healthy_homes' });
    expect(/after the agreement is signed/.test(r.err || ''), scheme + ' the database refuses it there');
    // with a newer draft agreement under way there is nothing to start it on (as on the page)
    await setDb(h, "d.agreements.push({ id: 'A1b', ref: 'MRE-2026-1009', property_id: 'P1', status: 'draft', address: 'x', config: {}, answers: {}, legal: {}, created_at: a, updated_at: a });", new Date(Date.now() + 60000).toISOString());
    r = await rpc(h, 'agent_form_start', { p_property: 'P1', p_kind: 'healthy_homes' });
    expect(/after the agreement is signed/.test(r.err || '') && !(await db(h)).property_forms.length, scheme + ' no start while a newer draft agreement is under way: ' + JSON.stringify(r));
    await setDb(h, "d.agreements = d.agreements.filter(x => x.id !== 'A1b');");
    r = await rpc(h, 'agent_form_start', { p_property: 'P1', p_kind: 'vendor_declaration' });
    expect(/Only the Healthy Homes checklist/.test(r.err || '') && !(await db(h)).property_forms.length, scheme + ' Tim cannot start the vendors\' declaration this way');
    await go(h, 'properties/P1', 1500);
    const fold = await h.$eval('#pf-forms', x => x.innerText.replace(/\s+/g, ' ').trim());
    expect(/Documents after signing None yet/.test(fold), scheme + ' the Documents after signing fold: ' + fold);
    await h.click('#pf-forms > summary'); await wait(h, 200);
    const tile = await h.$eval('#pf-forms .ptile', x => x.innerText.replace(/\s+/g, ' ').trim());
    expect(/The vendor fills in the Vendor Declaration from their agreement page\. Healthy Homes checklist Only if it is, or will be, a rental Start one$/.test(tile), scheme + ' the optional start: ' + tile);
    expect(!(await side(h)), scheme + ' the tile open: no sideways scroll');
    if (scheme === 'light') { await h.$eval('#pf-forms', x => x.scrollIntoView({ block: 'center' })); await h.screenshot({ path: path.join(__dirname, 'out', 'removals_hh.png') }); }
    await h.click('#hhStart'); await wait(h, 1500);
    d = await db(h);
    const fm = d.property_forms[0] || {};
    out[scheme + 'HH'] = await h.evaluate(() => location.pathname);
    expect(d.property_forms.length === 1 && fm.kind === 'healthy_homes' && fm.status === 'draft' && fm.agreement_id === 'A1' && fm.property_id === 'P1' && fm.created_by === AGENT && fm.form_version === 'HH-2026-11', scheme + ' one Healthy Homes checklist, started by Tim: ' + JSON.stringify(fm));
    expect(out[scheme + 'HH'] === '/portal/properties/P1/forms/' + fm.id, scheme + ' it opens the checklist: ' + out[scheme + 'HH']);
    expect(d.agreement_events.some(e => e.kind === 'form_started' && e.detail.form === 'healthy_homes' && e.detail.by === 'agent'), scheme + ' the start is on the agreement\'s record');
    r = await rpc(h, 'agent_form_start', { p_property: 'P1', p_kind: 'healthy_homes' });
    expect(r.data === fm.id && (await db(h)).property_forms.length === 1, scheme + ' starting again gives the same checklist');
    await go(h, 'properties/P1', 1500); await h.click('#pf-forms > summary'); await wait(h, 200);
    expect(!(await h.$('#hhStart')) && /Healthy Homes checklist and statement/.test(await h.textContent('#pf-forms')) && !!(await h.$(`#pf-forms [data-fopen="${fm.id}"]`)), scheme + ' once started, the tile shows the checklist and no start');
    await go(h, '');
    expect(/Do the Healthy Homes measurements/.test(await h.textContent('#pNeeds')) && /You started the checklist/.test(await h.textContent('#pNeeds')), scheme + ' Home reminds him only now, in his own words');
    await C.ctx.close();
  }

  // ── 5. Vendors reach none of it ──
  const V = await mk(390, 'light'), v = V.p;
  const s5 = seed(); s5.record_shelf.push({ kind: 'appraisal', record_id: 'AV1', state: 'archived', at: now, by: AGENT, label: 'x', kept: {} });
  await signIn(v, 'owner.one@example.com', s5); await v.goto(PB); await wait(v);
  const vr = await v.evaluate(async () => { const c = window.supabase.createClient('x', 'y'); const o = {};
    o.read = ((await c.from('record_shelf').select('*')).data || []).length;
    for (const [n, a] of [['agent_appraisal_shelve', { p_id: 'AV1', p_action: 'remove' }], ['agent_appraisal_purge', { p_id: 'AV1' }], ['agent_property_removable', { p_id: 'P4' }], ['agent_property_shelve', { p_id: 'P4', p_action: 'remove' }], ['agent_form_start', { p_property: 'P1', p_kind: 'healthy_homes' }]]) o[n] = ((await c.rpc(n, a)).error || {}).message || 'ALLOWED';
    return o; });
  out.vendor = vr;
  expect(vr.read === 0 && Object.entries(vr).every(([k, x]) => k === 'read' || x === 'Agent only'), 'a vendor reads nothing of the shelf and can call none of the functions: ' + JSON.stringify(vr));
  const dv = await db(v);
  expect(dv.record_shelf.length === 1 && !dv.property_forms.length && dv.properties.find(x => x.id === 'P4').address !== '', 'and nothing changed');
  await V.ctx.close();

  await b.close();
  out.errs = errs;
  console.log(JSON.stringify(out, null, 2));
})().catch(e => { console.log(JSON.stringify({ crashed: e.message, errs: ['crash'] }, null, 2)); process.exit(1); });
