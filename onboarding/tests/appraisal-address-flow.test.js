// Appraisal and address flow (Tim, 4 December 2026), against the mock database, with invented sample data only.
// Covers: a new Questions before we meet started on a property fills sale method, price (both ranges, labelled "in current condition" and
// "with preparation", never "as is"), start date, marketing (the recommended plan's name and price, no fee) and the permanent link from the
// latest SENT and sealed appraisal, each marked to Tim; a newer archived appraisal and a draft are never the source; what Tim types wins
// and loses the mark; a saved set is never changed by itself and only offers the appraisal's value for a blank box. The shared "Already on
// file" picker on Questions before we meet and Let's agree from Processes: a file in Removed is never offered, choosing a file joins it,
// a typed address already on file can't make a second file (written the same, or "Rd" for "Road" until Tim says it's a different
// property). Agreement page 1 on a draft offers the appraisal's method, range middles and start as taps; nothing changes until tapped; a
// signed agreement offers nothing. The Offers tile's "Chattels buyers see" starts from the signed agreement's chattels while empty, saved
// only when Tim taps Save, and a saved list is kept. No sideways scroll at 390 px in light and dark.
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
const av = (id, address, extra) => Object.assign({ id, property_id: null, title: address + ': Market Appraisal', address, prepared_for: '', status: 'draft', kind: 'standard', fields: {}, sections: [], setup: {}, private_notes: '', created_at: now, updated_at: now }, extra || {});
const A1 = '12 Sample Road, Liberton, Dunedin';
const twoRanges = { ranges: [{ key: 'A', option: 'As it is', low: 540000, high: 600000 }, { key: 'B', option: 'With the work done', low: 580000, high: 630000 }], method: { name: 'Deadline sale', key: 'deadline', text: 'A deadline sale is recommended.' } };
const plans = rec => ({ type: 'plans', items: [{ key: 'essential', name: 'Essential', price: 2500, rec: rec === 'essential' }, { key: 'premium', name: 'Premium', price: 5800, rec: rec === 'premium' }] });
const snap = (id, aid, pid, sentAt, content) => ({ id, appraisal_id: aid, chain_id: aid, property_id: pid, version: 1, content, paths: [], recipients: [{ email: 'owner.one@example.com', name: 'Owner One' }], sent_by: AGENT, sent_at: sentAt, sealed_at: sentAt, seal_sha256: 'abc' });
const seed = () => ({
  properties: [prop('P1', A1, { stage: 'agreement', updated_at: ago(1) }), prop('P2', '7 Practice Lane, Dalmore, Dunedin'), prop('P3', '12 Sample Street, Liberton, Dunedin'), prop('P4', '20 Offer Avenue, Dalmore, Dunedin', { stage: 'live' })],
  property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '', user_id: null, role: 'owner', source: 'agent', name_from: 'agent' },
    { id: 'PP4', property_id: 'P4', position: 1, legal_name: 'Owner Four', pref_name: '', email: 'owner.four@example.com', phone: '', user_id: null, role: 'owner', source: 'agreement', name_from: 'agreement' }],
  agreements: [{ id: 'A2', ref: 'MRE-2026-2002', address: A1, property_id: 'P1', status: 'draft', config: { appr: 'done', ask: '', flat: '', thr: '250000', pct: '', aml: 'Manual', approach: 'invited' }, answers: {}, legal: {}, created_at: now, updated_at: now },
    { id: 'A4', ref: 'MRE-2026-2004', address: '20 Offer Avenue, Dalmore, Dunedin', property_id: 'P4', status: 'countersigned', config: { appr: 'done', ask: '700000', method: 'Auction' }, answers: { chattels: ['Blinds', 'Curtains', 'Dishwasher'], chatOther: 'The garden shed goes with the sellers' }, legal: {}, created_at: ago(20), updated_at: ago(20), signed_at: ago(20), countersigned_at: '2026-11-14T02:00:00Z' }],
  agreement_people: [{ id: 'AP2', agreement_id: 'A2', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '' },
    { id: 'AP4', agreement_id: 'A4', position: 1, legal_name: 'Owner Four', pref_name: '', email: 'owner.four@example.com', phone: '', signed_at: ago(20) }],
  agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], agreement_variations: [], property_forms: [], property_offers: [], offer_links: [],
  prelistings: [{ id: 'PL1', address: A1, contact_name: 'Owner One', contact_email: 'owner.one@example.com', status: 'appraisal', appraisal: { method: '', price: 'Around $600,000', start: '', marketing: '', note: '', link: '' }, answers: {}, plan: {}, property_id: 'P1', created_at: ago(2), updated_at: ago(2) }],
  appraisal_views: [av('AV1', A1, { property_id: 'P1', status: 'sent', updated_at: ago(5) }), av('AV2', A1, { property_id: 'P1', status: 'sent', updated_at: ago(1) }),
    av('AV3', A1, { property_id: 'P1', updated_at: now, fields: { ranges: [{ key: 'A', option: 'Your home', low: 900000, high: 950000 }], method: { name: 'Auction', key: 'auction' } } })],
  appraisal_snapshots: [
    snap('S1', 'AV1', 'P1', '2026-11-20T01:00:00Z', { v: 1, look: 10, title: A1, address: A1, fields: twoRanges, sections: [plans('premium'), { type: 'closer', start: '2027-02-14' }] }),
    // newer, but archived on the shelf: never the source
    snap('S2', 'AV2', 'P1', '2026-12-01T01:00:00Z', { v: 1, look: 10, title: A1, address: A1, fields: { ranges: [{ key: 'A', option: 'Your home', low: 700000, high: 750000 }], method: { name: 'Auction', key: 'auction' } }, sections: [plans('essential'), { type: 'closer', start: '2027-03-01' }] })],
  appraisal_comps: [], appraisal_media: [], appraisal_assets: [],
  record_shelf: [{ kind: 'appraisal', record_id: 'AV2', state: 'archived', at: now, by: AGENT, label: A1, kept: {} }, { kind: 'property', record_id: 'P3', state: 'removed', at: now, by: AGENT, label: '12 Sample Street', kept: {} }],
});
// the review's extra cases: a look 2 copy whose two ranges are two parts; three parts, one unnamed; a sent appraisal on the signed
// property; a sent (unsigned) agreement; a property whose only sent appraisal is archived
const extra = s => {
  const add = (k, ...rows) => { s[k] = (s[k] || []).concat(rows); };
  add('properties', prop('P5', '5 Two Part Lane, Liberton, Dunedin'), prop('P6', '6 Three Part Road, Liberton, Dunedin'), prop('P7', '7 Sent Close, Dalmore, Dunedin', { stage: 'agreement' }), prop('P8', '8 Archive Way, Dalmore, Dunedin'));
  add('appraisal_views', av('AV5', '5 Two Part Lane', { property_id: 'P5', status: 'sent' }), av('AV6', '6 Three Part Road', { property_id: 'P6', status: 'sent' }), av('AV4', '20 Offer Avenue', { property_id: 'P4', status: 'sent' }), av('AV7', '7 Sent Close', { property_id: 'P7', status: 'sent' }), av('AV8', '8 Archive Way', { property_id: 'P8', status: 'sent' }));
  add('appraisal_snapshots',
    snap('S5', 'AV5', 'P5', '2026-10-02T01:00:00Z', { v: 1, look: 2, title: 'P5', fields: { ranges: [{ key: 'A', option: 'House only', low: 400000, high: 450000 }, { key: 'B', option: 'House and back section', low: 520000, high: 560000 }], method: { name: 'Auction', key: 'auction' } }, sections: [] }),
    snap('S6', 'AV6', 'P6', '2026-11-02T01:00:00Z', { v: 1, look: 10, title: 'P6', fields: { ranges: [{ key: 'A', option: 'House', low: 400000, high: 450000 }, { key: 'B', option: '', low: 100000, high: 120000 }, { key: 'C', option: 'Both', low: 500000, high: 560000 }], method: { name: 'Tender', key: 'tender' } }, sections: [] }),
    snap('S4', 'AV4', 'P4', '2026-10-20T01:00:00Z', { v: 1, look: 10, title: 'P4', fields: twoRanges, sections: [plans('premium'), { type: 'closer', start: '2027-02-14' }] }),
    snap('S7', 'AV7', 'P7', '2026-11-10T01:00:00Z', { v: 1, look: 10, title: 'P7', fields: twoRanges, sections: [{ type: 'closer', start: '2027-02-14' }] }),
    snap('S8', 'AV8', 'P8', '2026-11-11T01:00:00Z', { v: 1, look: 10, title: 'P8', fields: twoRanges, sections: [] }));
  add('record_shelf', { kind: 'appraisal', record_id: 'AV8', state: 'archived', at: now, by: AGENT, label: 'P8', kept: {} });
  const dag = (id, pid, addr, status) => ({ id, ref: 'MRE-2026-' + id, address: addr, property_id: pid, status, config: { appr: 'done', ask: '', thr: '250000', aml: 'Manual', approach: 'invited' }, answers: {}, legal: {}, created_at: now, updated_at: now, sent_at: status === 'sent' ? now : null });
  add('agreements', dag('A5', 'P5', '5 Two Part Lane, Liberton, Dunedin', 'draft'), dag('A6', 'P6', '6 Three Part Road, Liberton, Dunedin', 'draft'), dag('A7', 'P7', '7 Sent Close, Dalmore, Dunedin', 'sent'), dag('A8', 'P8', '8 Archive Way, Dalmore, Dunedin', 'draft'));
  add('agreement_people', ...['A5', 'A6', 'A7', 'A8'].map(a => ({ id: 'AP' + a, agreement_id: a, position: 1, legal_name: 'Owner Nine', pref_name: '', email: 'owner.nine@example.com', phone: '' })));
  return s; };
const PERMA = PK + '/onboarding/?appraisal=AV1&v=1';
const PRICE = '$540,000 to $600,000 in current condition, $580,000 to $630,000 with preparation';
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
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const wait = (p, ms) => p.waitForTimeout(ms || 700);
  const signIn = async (p, s) => { await p.goto(PB); await p.evaluate(([s, e]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([e])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: e } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [s || extra(seed()), AGENT]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 1200); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const at = p => p.evaluate(() => location.pathname);
  const marks = p => p.$$eval('[data-apfrom]', n => n.filter(x => !x.hidden).map(x => x.getAttribute('data-apfrom') + ':' + x.textContent.replace(/\s+/g, ' ').trim()));
  const vals = p => p.evaluate(() => ['plMethod', 'plPrice', 'plStart', 'plMkt', 'plLink'].map(i => document.getElementById(i).value));

  for (const scheme of ['light', 'dark']) {
    const A = await mk(390, scheme), p = A.p; const L = scheme + ' ';
    // ── 5. a new set on a property with a sent appraisal ──
    await signIn(p); await go(p, 'properties/P1/appraisal/new', 1500);
    const v0 = await vals(p); out[scheme + 'NewVals'] = v0;
    expect(v0[0] === 'Deadline sale' && v0[1] === PRICE && v0[2] === '14 February 2027' && v0[3] === 'Premium, $5,800' && v0[4] === PERMA, L + 'a new set takes the sent appraisal\'s method, both ranges labelled, start, recommended plan and permanent link: ' + JSON.stringify(v0));
    expect(!/as is|as it is/i.test(v0.join(' ')), L + 'never "as is"');
    expect(!/\b(fee|fees|commission)\b/i.test(v0.join(' ')), L + 'no fee or commission in the boxes: ' + JSON.stringify(v0));
    out[scheme + 'PriceBox'] = await p.$eval('#plPrice', t => ({ tag: t.tagName, fits: t.scrollHeight <= t.clientHeight + 2, h: t.clientHeight }));
    expect(out[scheme + 'PriceBox'].tag === 'TEXTAREA' && out[scheme + 'PriceBox'].fits, L + 'the two-range price can be read whole in its box: ' + JSON.stringify(out[scheme + 'PriceBox']));
    await p.fill('#plPrice', PRICE.replace(', ', ',\n')); await wait(p, 200);
    expect((await marks(p)).some(x => x.startsWith('price:')), L + 'a line break in the price is a space: still the appraisal\'s value, still marked');
    const m0 = await marks(p); out[scheme + 'NewMarks'] = m0;
    expect(m0.length === 5 && m0.every(x => /From your appraisal of 20 November 2026$/.test(x)), L + 'each filled box is marked with the appraisal\'s date: ' + JSON.stringify(m0));
    expect(!(await p.$('[data-apuse]')), L + 'a new set has nothing to offer: it is filled');
    expect((await p.inputValue('#plCEmail')) === 'owner.one@example.com', L + 'the owner still comes from the file');
    if (scheme === 'light') await p.screenshot({ path: path.join(__dirname, 'out', 'aaf_new_set.png'), fullPage: true });
    // Tim's typing wins and loses the mark
    await p.fill('#plPrice', 'Offers over\n$560,000'); await wait(p, 200);
    const m1 = await marks(p); expect(m1.length === 4 && !m1.some(x => x.startsWith('price:')), L + 'the price Tim typed loses its mark: ' + JSON.stringify(m1));
    await p.click('#plSaveAp'); await wait(p, 1200);
    const d1 = await db(p), npl = d1.prelistings.find(x => x.id !== 'PL1');
    expect(npl && npl.property_id === 'P1' && npl.appraisal.price === 'Offers over $560,000' && npl.appraisal.method === 'Deadline sale' && npl.appraisal.link === PERMA && npl.appraisal.marketing === 'Premium, $5,800' && npl.appraisal.start === '14 February 2027', L + 'saved on the same file with Tim\'s price and the appraisal\'s other values: ' + JSON.stringify(npl && npl.appraisal));
    const m2 = await marks(p); out[scheme + 'SavedMarks'] = m2;
    expect(m2.length === 4 && !m2.some(x => x.startsWith('price:')), L + 'after saving the marks stay on the appraisal\'s values only: ' + JSON.stringify(m2));
    // a saved set: nothing changes by itself; a blank box offers the value
    await go(p, 'properties/P1/appraisal/PL1', 1500);
    const v1 = await vals(p); out[scheme + 'OldVals'] = v1;
    expect(v1[0] === '' && v1[1] === 'Around $600,000' && v1[2] === '' && v1[3] === '' && v1[4] === '', L + 'a saved set keeps exactly what it held: ' + JSON.stringify(v1));
    const offers = await p.$$eval('[data-apuse]', n => n.map(x => x.dataset.apuse)); out[scheme + 'Offers'] = offers;
    expect(offers.join() === 'method,start,marketing,link', L + 'its blank boxes offer the appraisal (Tim\'s price offers nothing): ' + offers.join());
    await p.click('[data-apuse="method"]'); await wait(p, 200);
    expect((await p.inputValue('#plMethod')) === 'Deadline sale' && (await marks(p)).some(x => /^method:From your appraisal/.test(x)), L + 'tapping uses it, marked');
    expect(JSON.stringify((await db(p)).prelistings.find(x => x.id === 'PL1').appraisal) === JSON.stringify(seed().prelistings[0].appraisal), L + 'and nothing is saved until Tim saves');
    // no sent appraisal (only a draft): nothing filled, nothing marked
    await go(p, 'properties/P2/appraisal/new', 1300);
    expect((await vals(p)).every(x => x === '') && !(await marks(p)).length, L + 'no sent appraisal: nothing filled');
    // a look 2 copy: its two ranges are two parts, each named by its part
    await go(p, 'properties/P5/appraisal/new', 1300);
    out[scheme + 'P5Price'] = await p.inputValue('#plPrice');
    expect(out[scheme + 'P5Price'] === '$400,000 to $450,000 (House only), $520,000 to $560,000 (House and back section)', L + 'an older two-part copy names its parts, not condition: ' + out[scheme + 'P5Price']);
    // three parts, one with no name: no price is made up, the rest still fills
    await go(p, 'properties/P6/appraisal/new', 1300);
    const v6 = await vals(p); out[scheme + 'P6'] = v6;
    expect(v6[1] === '' && v6[0] === 'Tender' && !(await marks(p)).some(x => x.startsWith('price:')), L + 'a part with no name leaves the price for Tim: ' + JSON.stringify(v6));
    expect(!(await side(p)), L + 'no sideways scroll on the two-part page');
    expect(!(await side(p)), L + 'no sideways scroll on Questions before we meet');

    // ── 6. Questions before we meet from Processes ──
    await go(p, 'processes/appraisal', 1300);
    await p.fill('#plAddr', '12 Sample Rd, Liberton'); await wait(p, 300);
    const pm = await p.$$eval('#plMatches [data-pl-prop]', n => n.map(x => x.dataset.plProp)); out[scheme + 'PlMatches'] = pm;
    expect(pm.includes('P1') && !pm.includes('P3'), L + 'the picker offers the file written another way and never one in Removed: ' + pm.join());
    if (scheme === 'light') await p.screenshot({ path: path.join(__dirname, 'out', 'aaf_pl_picker.png'), fullPage: true });
    await p.fill('#plCName', 'Owner One'); await p.fill('#plCEmail', 'owner.one@example.com');
    const before = (await db(p)).properties.length;
    await p.fill('#plAddr', A1); await wait(p, 300); await p.click('#plSaveAp'); await wait(p, 900);
    out[scheme + 'PlBlock'] = await p.textContent('#plApErr');
    expect(/already on file/.test(out[scheme + 'PlBlock']) && (await db(p)).properties.length === before && (await db(p)).prelistings.length === 2, L + 'the same address typed by hand makes no second file: ' + out[scheme + 'PlBlock']);
    await p.fill('#plAddr', '12 Sample Rd, Liberton, Dunedin'); await wait(p, 300);
    expect(!!(await p.$('#plDiffer')), L + '"Rd" for "Road" offers "It\'s a different property"');
    await p.click('#plSaveAp'); await wait(p, 700);
    expect(/looks like one on file/.test(await p.textContent('#plApErr')), L + 'and blocks until Tim chooses');
    await p.fill('#plCName', 'Owner Eight'); await p.fill('#plCEmail', 'owner.eight@example.com'); await p.fill('#plMkt', 'My own plan');
    await p.click('[data-pl-prop="P1"]'); await wait(p, 1500);
    expect((await at(p)) === '/portal/properties/P1/appraisal/new' && (await p.inputValue('#plPrice')) === PRICE, L + 'choosing the file joins it, with its appraisal\'s figures');
    out[scheme + 'PlCarry'] = [await p.inputValue('#plCName'), await p.inputValue('#plCEmail'), await p.inputValue('#plMkt'), await p.textContent('#plKept').catch(() => '')];
    expect(out[scheme + 'PlCarry'][0] === 'Owner Eight' && out[scheme + 'PlCarry'][1] === 'owner.eight@example.com' && out[scheme + 'PlCarry'][2] === 'My own plan' && /Owner One/.test(out[scheme + 'PlCarry'][3]) && /nothing on it was changed/.test(out[scheme + 'PlCarry'][3]), L + 'what Tim typed is kept, and he is told the file was not changed: ' + JSON.stringify(out[scheme + 'PlCarry']));
    expect((await db(p)).property_people.find(x => x.id === 'PP1').legal_name === 'Owner One', L + 'the file\'s owner is untouched');
    // a new address makes a new file, as before
    await go(p, 'processes/appraisal', 1300);
    await p.fill('#plAddr', '99 Fresh Street, Mornington, Dunedin'); await p.fill('#plCName', 'Owner Five'); await p.fill('#plCEmail', 'owner.five@example.com'); await wait(p, 200);
    expect(!(await p.$$('#plMatches [data-pl-prop]')).length, L + 'a new address matches nothing');
    await p.click('#plSaveAp'); await wait(p, 1200);
    const d2 = await db(p), fresh = d2.prelistings.find(x => x.address === '99 Fresh Street, Mornington, Dunedin');
    expect(fresh && fresh.property_id && !['P1', 'P2', 'P3', 'P4'].includes(fresh.property_id), L + 'a new address starts its own file');
    expect(!(await side(p)), L + 'no sideways scroll on the picker');

    // ── 6. Let's agree from Processes ──
    await signIn(p); await go(p, 'processes/agreement', 1500);
    await p.fill('#tAddr', '12 Sample Road, Liberton'); await wait(p, 300);
    const tm = await p.$$eval('#tMatches [data-t-prop]', n => n.map(x => x.dataset.tProp)); out[scheme + 'AgMatches'] = tm;
    expect(tm.includes('P1') && !tm.includes('P3'), L + 'Let\'s agree offers the file, never one in Removed: ' + tm.join());
    if (scheme === 'light') await p.screenshot({ path: path.join(__dirname, 'out', 'aaf_ag_picker.png'), fullPage: true });
    await p.fill('#tAddr', A1); await wait(p, 300);
    const nAg = (await db(p)).agreements.length;
    await p.click('#back'); await wait(p, 900);
    out[scheme + 'AgBlock'] = await p.textContent('.err');
    expect(/already on file/.test(out[scheme + 'AgBlock']) && (await db(p)).agreements.length === nAg, L + 'Save and close with the same address typed makes no agreement on a second file: ' + out[scheme + 'AgBlock']);
    await p.fill('[data-pk="legal_name"]', 'Owner Seven'); await p.fill('#t_title', 'OT123/45');
    await p.click('[data-t-prop="P1"]'); await wait(p, 1500);
    expect((await at(p)) === '/portal/properties/P1/agreement/new' && (await p.inputValue('#tAddr')) === A1, L + 'choosing the file starts the agreement on it');
    out[scheme + 'AgCarry'] = [await p.inputValue('[data-pk="legal_name"]'), await p.inputValue('#t_title'), await p.textContent('#tKept').catch(() => '')];
    expect(out[scheme + 'AgCarry'][0] === 'Owner Seven' && out[scheme + 'AgCarry'][1] === 'OT123/45' && /Owner One/.test(out[scheme + 'AgCarry'][2]), L + 'what Tim typed is carried onto the file\'s agreement: ' + JSON.stringify(out[scheme + 'AgCarry']));
    expect(!(await p.$('#tMatches')), L + 'and the picker is gone');
    // "It's a different property" lets a near match go ahead on its own file
    await go(p, 'processes/agreement', 1500);
    await p.fill('#tAddr', '12 Sample Rd, Liberton, Dunedin'); await wait(p, 300); await p.fill('[data-pk="legal_name"]', 'Owner Six');
    await p.click('#tDiffer'); await wait(p, 300);
    await p.click('#back'); await wait(p, 1500);
    const d3 = await db(p), nag = d3.agreements.find(x => x.address === '12 Sample Rd, Liberton, Dunedin');
    expect(nag && nag.property_id && nag.property_id !== 'P1', L + 'after "It\'s a different property" it saves on a new file');
    expect(!(await side(p)), L + 'no sideways scroll on Let\'s agree');

    // ── 8. agreement page 1 suggestions on a draft ──
    await signIn(p); await go(p, 'properties/P1/agreement/A2/edit', 1800);
    const rows = await p.$$eval('#tApSug [data-apsug]', n => n.map(x => x.dataset.apsug)); out[scheme + 'Sug'] = rows;
    out[scheme + 'SugText'] = await p.$eval('#tApSug', n => n.innerText.replace(/\s+/g, ' ').trim()).catch(() => '');
    expect(rows.join() === 'method,ask0,ask1,start', L + 'method, both range middles and the start are offered: ' + rows.join());
    expect(/From your appraisal of 20 November 2026/.test(out[scheme + 'SugText']) && /\$570,000/.test(out[scheme + 'SugText']) && /\$605,000/.test(out[scheme + 'SugText']) && /in current condition/.test(out[scheme + 'SugText']) && /with preparation/.test(out[scheme + 'SugText']) && /14 February 2027/.test(out[scheme + 'SugText']) && !/as is/i.test(out[scheme + 'SugText']), L + 'with their source and labels: ' + out[scheme + 'SugText']);
    expect((await p.inputValue('#t_method')) === '' && (await p.inputValue('#t_ask')) === '' && (await p.inputValue('#t_start')) === '', L + 'nothing is filled by itself');
    if (scheme === 'light') await p.screenshot({ path: path.join(__dirname, 'out', 'aaf_ag_suggest.png'), fullPage: true });
    await p.click('[data-apsug="method"]'); await wait(p, 200); await p.click('[data-apsug="ask1"]'); await wait(p, 200); await p.click('[data-apsug="start"]'); await wait(p, 200);
    out[scheme + 'Used'] = [await p.inputValue('#t_method'), await p.inputValue('#t_ask'), await p.inputValue('#t_askBasis'), await p.inputValue('#t_start')];
    expect(out[scheme + 'Used'].join('|') === 'Deadline sale|605000|median|2027-02-14', L + 'tapping uses each: ' + out[scheme + 'Used'].join('|'));
    expect((await p.$$eval('#tApSug [data-apsug]', n => n.map(x => x.dataset.apsug))).join() === 'ask0', L + 'a used one goes; the other range stays offered');
    expect(JSON.stringify((await db(p)).agreements.find(x => x.id === 'A2').config) === JSON.stringify(seed().agreements[0].config), L + 'nothing saved until Tim saves');
    await p.click('#back'); await wait(p, 1500);
    const c2 = (await db(p)).agreements.find(x => x.id === 'A2').config;
    expect(c2.method === 'Deadline sale' && c2.ask === '605000' && c2.askBasis === 'median' && c2.start === '2027-02-14', L + 'and Save keeps them');
    expect(!(await side(p)), L + 'no sideways scroll on agreement page 1');
    // a signed agreement offers nothing (P4 has a sent appraisal, so a card would have something to show)
    await go(p, 'properties/P4/agreement/A4/edit', 1500);
    expect(!(await p.$('#tApSug')) && !(await p.$('[data-apsug]')) && !(await p.$('#tApprUse')), L + 'a signed agreement offers nothing');
    // a sent agreement nobody has signed is not locked, so it is the risky case: still nothing
    await go(p, 'properties/P7/agreement/A7/edit', 1500);
    expect(!(await p.$('#tApSug')) && !(await p.$('[data-apsug]')) && !(await p.$('#tApprUse')), L + 'a sent agreement offers nothing');
    // a look 2 two-part copy on page 1: each middle named by its part
    await go(p, 'properties/P5/agreement/A5/edit', 1800);
    out[scheme + 'A5Sug'] = await p.$eval('#tApSug', n => n.innerText.replace(/\s+/g, ' ').trim()).catch(() => '');
    expect(/The middle of \$400,000 to \$450,000 \(House only\)/.test(out[scheme + 'A5Sug']) && /The middle of \$520,000 to \$560,000 \(House and back section\)/.test(out[scheme + 'A5Sug']) && !/current condition|with preparation/.test(out[scheme + 'A5Sug']), L + 'an older two-part copy names its parts on page 1: ' + out[scheme + 'A5Sug']);
    // three parts, one unnamed: no price offered, the method still is
    await go(p, 'properties/P6/agreement/A6/edit', 1800);
    out[scheme + 'A6Sug'] = await p.$$eval('#tApSug [data-apsug]', n => n.map(x => x.dataset.apsug)).catch(() => []);
    expect(out[scheme + 'A6Sug'].join() === 'method', L + 'a part with no name: no price offered: ' + out[scheme + 'A6Sug'].join());
    // every sent appraisal archived: the clause 23.1 button says so
    await go(p, 'properties/P8/agreement/A8/edit', 1800);
    await p.click('#tApprUse'); await wait(p, 900);
    out[scheme + 'ArchivedNote'] = await p.textContent('#bn-tApprUse').catch(() => '');
    expect(/all archived/.test(out[scheme + 'ArchivedNote']) && (await p.inputValue('#t_apprUrl')) === '', L + 'all archived is said plainly: ' + out[scheme + 'ArchivedNote']);
    // the clause 23.1 button uses the same rule: the archived newer copy is skipped
    await go(p, 'properties/P1/agreement/A2/edit', 1800);
    await p.click('#tApprUse'); await wait(p, 900);
    expect((await p.inputValue('#t_apprUrl')) === PERMA, L + '"Use the latest sealed appraisal" skips an archived appraisal: ' + await p.inputValue('#t_apprUrl'));

    // ── 9. Offers: chattels buyers see ──
    await go(p, 'properties/P4/offers', 1800);
    await p.evaluate(() => { const d = document.getElementById('offChD'); if (d) d.open = true; });
    out[scheme + 'Ch'] = await p.inputValue('#offCh');
    expect(out[scheme + 'Ch'] === 'Blinds\nCurtains\nDishwasher', L + 'an empty list starts from the signed agreement\'s chattels: ' + JSON.stringify(out[scheme + 'Ch']));
    out[scheme + 'ChFrom'] = await p.textContent('#offChFrom').catch(() => '');
    expect(/From the signed agency agreement of 14 November 2026/.test(out[scheme + 'ChFrom']) && /Not saved yet/.test(out[scheme + 'ChFrom']), L + 'marked, not saved: ' + out[scheme + 'ChFrom']);
    expect(/garden shed goes with the sellers/.test(await p.textContent('#offChD')), L + 'the agreement\'s other words shown beside it, not added');
    expect(!((await db(p)).offer_links || []).some(l => (l.chattels || []).length), L + 'nothing written by itself');
    if (scheme === 'light') await p.screenshot({ path: path.join(__dirname, 'out', 'aaf_offers_chattels.png'), fullPage: true });
    await p.fill('#offCh', 'Blinds\nCurtains\nDishwasher\nHeat pump'); await p.click('#offChSave'); await wait(p, 1500);
    const ol = ((await db(p)).offer_links || []).find(l => l.property_id === 'P4');
    expect(ol && JSON.stringify(ol.chattels) === JSON.stringify(['Blinds', 'Curtains', 'Dishwasher', 'Heat pump']), L + 'Save chattels saves Tim\'s list');
    await p.evaluate(() => { const d = document.getElementById('offChD'); if (d) d.open = true; });
    expect((await p.inputValue('#offCh')) === 'Blinds\nCurtains\nDishwasher\nHeat pump' && !(await p.$('#offChFrom')), L + 'a saved list is kept and no longer marked');
    // a list cleared on purpose stays empty: it never fills from the agreement again
    await p.fill('#offCh', ''); await p.click('#offChSave'); await wait(p, 1500);
    await go(p, 'properties/P4/offers', 1800); await p.evaluate(() => { const d = document.getElementById('offChD'); if (d) d.open = true; });
    expect((await p.inputValue('#offCh')) === '' && !(await p.$('#offChFrom')) && !(((await db(p)).offer_links || []).find(l => l.property_id === 'P4') || {}).chattels.length, L + 'a list cleared and saved stays empty');
    expect(!(await side(p)), L + 'no sideways scroll on the property page');
    await A.ctx.close();
  }
  await b.close();
  out.errs = errs;
  console.log(JSON.stringify(out, null, 2));
})().catch(e => { console.log(JSON.stringify({ crashed: e.message, errs: ['crash'] }, null, 2)); process.exit(1); });
