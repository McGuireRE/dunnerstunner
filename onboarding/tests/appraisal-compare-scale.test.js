// The comparison scale and reason chips on an appraisal's comparables (066, look 12, Tim, 16 December 2026: "a 7 point slider ...
// by default, comparable"; "just a couple of taps"), against the mock database, with made-up homes only (Saint Clair).
// Covers, in the browser at 390 px: (1) Tim's Comparables screen: the scale and both chip lists on sold and for-sale rows, the likely
// list first and the other one tap away, the "Smaller than theirs, yet stronger" heading only when their home has more bedrooms or floor;
// one tap sets the step and it is still there when the screen is drawn again from the database; Clear puts it back to not set; chips
// toggle and persist, two quick taps both kept; an own chip is added to his list, tapped here, and offered on the next comparable; the
// for-sale and never-named hints; moving the scale on ticked wording unticks it in the same update and says so; the row's tick writes
// compare_ticked and refuses wording that breaks the rules; a failed save (no signal) puts the control back and says so; saving the Edit
// form keeps the step and chips; the helper paragraph's words; (2) the vendor's draft view: the tag for each of the seven steps only when
// ticked AND set, none for a ticked comparable with no step, and no chip text anywhere; (3) Send seals look 12 with compare_step beside
// ticked wording only and never a chip; the vendor's page and Tim's copy show the tags; the seven steps in a sealed copy; a look 11 copy
// draws no tag; (4) a sent appraisal shows the scale read-only; (5) no sideways scroll on Tim's screen or the vendor's page, light and
// dark. Screenshots: tests/out/appraisal_compare_scale_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000c6', P1 = '22222222-bbbb-4bbb-8bbb-0000000000c6';
const S1 = '33333333-cccc-4ccc-8ccc-0000000000c1', S2 = '33333333-cccc-4ccc-8ccc-0000000000c2', S3 = '33333333-cccc-4ccc-8ccc-0000000000c3', L1 = '33333333-cccc-4ccc-8ccc-0000000000c4';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const TAGS = { '-3': 'This home has a clear edge', '-2': 'This home has the edge', '-1': 'This home has a slight edge', '0': 'Much alike', '1': 'Yours has a slight edge', '2': 'Yours has the edge', '3': 'Yours has a clear edge' };
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Saint Clair', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Deadline sale', days_to_sell: 20, days_on_market: null, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  compare_step: null, compare_lifted: [], compare_held: [], private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const SETUP = { v: 1, suburb: 'Saint Clair', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: '4 Example Road, Saint Clair', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000c6', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  // their home: three bedrooms (Tim's room calls), so a comparable with two is smaller
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [], property_profile: [], tap_list_extras: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '4 Example Road, Saint Clair', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [comp(S1, 1, '12 Sample Street, Saint Clair', 742000, { bedrooms: 2, floor_m2: 110, compare_text: 'This home is much like yours, with a little less room.', compare_ticked: true }),
    comp(S2, 2, '5 Example Terrace, Saint Clair', 655000, { bedrooms: 4, compare_text: 'This home has an extra bedroom compared with yours.' }),
    comp(S3, 3, '20 Model Road, Saint Clair', 610000, { compare_text: 'This home is a good guide for yours.', compare_ticked: true }),
    comp(L1, 4, '8 Placeholder Place, Saint Clair', 695000, { status: 'listed', sold_on: null, listed_on: day(26), method: 'Enquiries over', days_to_sell: null, ring: '750m', source: 'tim', compare_text: 'Buyers will weigh this home against yours.', compare_ticked: true })],
  appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], appraisal_reports: [], market_sales: [] });
// every chip text tapped in this test: none may ever reach a vendor
const CHIPS = ['Renovated kitchen', 'Views', 'Superior presentation', 'Drainage issues', 'Steep driveway', 'Character bay window', 'Dated or original'];

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|sent copy never changes/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_compare_scale_${n}.png`), fullPage: true });
  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) await el.screenshot({ path: path.join(__dirname, 'out', `appraisal_compare_scale_${n}.png`) }); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  // a change made behind an open page, as another tab or request would leave it: in the mock's own data (the page's copy of the database)
  const behind = (p, fn) => p.evaluate(s => { (new Function('d', s))(window.__mockDB); }, fn);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const cmpOf = async (p, id) => (await db(p)).appraisal_comps.find(c => c.id === id);
  // one row's block, as Tim sees it
  const blk = (p, id) => p.evaluate(cid => { const el = document.getElementById('cmpScale-' + cid); if (!el) return null;
    const t = s => ((el.querySelector(s) || {}).textContent || '').replace(/\s+/g, ' ').trim();
    return { radios: [...el.querySelectorAll('[role=radiogroup] [role=radio]')].map(r => r.getAttribute('aria-label') + (r.getAttribute('aria-checked') === 'true' ? '*' : '') + (r.disabled ? '!' : '')),
      group: !!el.querySelector('[role=radiogroup][aria-labelledby="cmpScH-' + cid + '"]'), head: t('h4'), says: t('.cmp-says strong'), clear: !!el.querySelector('[data-cmp-clear]'),
      ends: [...el.querySelectorAll('.stp-ends span')].map(x => x.textContent).join('|'),
      lists: [...el.querySelectorAll('h4[id^="cmpChH-"]')].map(h => h.textContent), more: t('[data-cmp-more]'),
      on: [...el.querySelectorAll('.cmp-chip[aria-pressed="true"]')].map(x => x.textContent), chips: [...el.querySelectorAll('.cmp-chip')].map(x => x.textContent),
      hints: [...el.querySelectorAll('.cmp-hint')].map(x => x.textContent), note: t('.cmp-scale-note'), noteKind: (el.querySelector('.cmp-scale-note') || {}).dataset ? el.querySelector('.cmp-scale-note').dataset.kind || '' : '',
      tick: el.querySelector('[data-cmp-tick]') ? el.querySelector('[data-cmp-tick]').checked : null, sees: t('.cmp-sees'), line: t('.cmp-cmpline'),
      pill: !!document.querySelector('#cmpPills-' + cid + ' .okp'), tall: Math.min(...[...el.querySelectorAll('.stp-b')].map(x => x.getBoundingClientRect().height)) }; }, id);
  const step = async (p, id, v) => { await p.click(`#cmpStp-${id} .stp-b[data-stp-v="${v}"]`); await wait(p, 400); };
  const chip = async (p, id, k, v, ms) => { await p.click(`#cmpScale-${id} [data-cmp-chip="${k}"][data-v="${v}"]`); await wait(p, ms == null ? 400 : ms); };
  const tagsOf = p => p.evaluate(() => Object.fromEntries([...document.querySelectorAll('#apvDoc .apv-comp')].map(c => [c.querySelector('h3').textContent, (c.querySelector('.apv-tag.edge') || {}).textContent || ''])));
  const docHtml = p => p.evaluate(() => (document.querySelector('#apvDoc') || {}).innerHTML || '');

  // ── 1. Tim's Comparables screen ──
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 690000, high: 740000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  const openComps = async (q) => { await q.goto(PB + 'appraisals/' + AV + '/comps'); await wait(q, 1500); };
  await openComps(p); await shot(p, 'screen_390_light');
  let a = await blk(p, S1), l = await blk(p, L1); out.first = { a, l };
  expect(a && a.group && a.radios.join('|') === 'Much inferior|Inferior|Slightly inferior|Comparable|Slightly superior|Superior|Much superior' && a.ends === 'Inferior|Comparable|Superior' && a.head === 'Their home, against this one',
    'a sold row: the heading, seven steps in a radiogroup and the end words: ' + JSON.stringify(a));
  expect(a.says === 'Not set yet. Tap where their home sits.' && !a.clear && a.lists.join('|') === 'What lifted this home?' && a.more === 'What held this home back?' && a.tall >= 44, 'not set: nothing chosen, the likely list first, the other one tap away, tap targets 44 px tall: ' + JSON.stringify(a));
  expect(l && l.radios.length === 7 && l.lists.join('|') === 'What lifted this home?' && l.chips.length === 9, 'a for-sale row has the scale and the chips too: ' + JSON.stringify(l));
  expect(a.chips.join('|') === 'Superior presentation|Renovated kitchen|Renovated bathroom|Sunny or sheltered|Indoor-outdoor flow|Garage, sleepout, extras|Superior location|Views|Outdoor living', 'the lifted list in Tim\'s order: ' + a.chips.join('|'));
  out.helper = await p.evaluate(() => [...document.querySelectorAll('#main p.small')].map(x => x.textContent).find(t => /The AI drafts how each home compares/.test(t)) || '');
  expect(/Set the scale and tap a reason or two first, and the draft follows them\./.test(out.helper) && /Faults of their home never go on the page: they go to your private note\./.test(out.helper) && !/Weak points/.test(out.helper), 'the helper paragraph: ' + out.helper);
  expect(!(await side(p)), 'Tim\'s screen: no sideways scroll at 390 px, light');

  // one tap: slightly inferior on ticked wording; the wording is unticked in the same update and he is told
  await step(p, S1, -1); a = await blk(p, S1); let c1 = await cmpOf(p, S1); out.step1 = { a, c1: [c1.compare_step, c1.compare_ticked] };
  expect(c1.compare_step === -1 && c1.compare_ticked === false && a.says === 'Theirs is slightly inferior' && a.clear && a.radios[2] === 'Slightly inferior*', 'one tap sets the step and saves it: ' + JSON.stringify(out.step1));
  expect(a.note === 'You moved the scale, so the wording is unticked. Read it again or draft it again, then tick it.' && a.tick === false && !a.pill, 'ticked wording unticked by the move, said so, the "Comparison ticked" pill gone: ' + JSON.stringify(a));
  expect(a.lists[0] === 'Smaller than theirs, yet stronger. What lifted it?', 'theirs slightly inferior to a home with fewer bedrooms: the "Smaller than theirs" heading: ' + a.lists.join('|'));
  out.focus = await p.evaluate(() => document.activeElement && document.activeElement.getAttribute('aria-label'));
  // another row, the same step, but not smaller than theirs: the plain heading
  await step(p, S2, -1); let a2 = await blk(p, S2);
  expect(a2.lists[0] === 'What lifted this home?' && (await cmpOf(p, S2)).compare_step === -1 && (await cmpOf(p, S2)).compare_ticked === false, 'not smaller than theirs: the plain heading: ' + a2.lists.join('|'));
  // drawn again from the database: still there
  await openComps(p); a = await blk(p, S1);
  expect(a.says === 'Theirs is slightly inferior' && a.radios[2] === 'Slightly inferior*' && a.note === '', 'drawn again from the database, the step is still there: ' + JSON.stringify(a));

  // chips toggle and persist; two quick taps are both kept
  await chip(p, S1, 'l', 'Renovated kitchen', 0); await chip(p, S1, 'l', 'Views', 0); await chip(p, S1, 'l', 'Superior presentation', 900);
  c1 = await cmpOf(p, S1); a = await blk(p, S1);
  expect(c1.compare_lifted.join('|') === 'Renovated kitchen|Views|Superior presentation' && a.on.join('|') === 'Superior presentation|Renovated kitchen|Views', 'three quick taps, all saved: ' + JSON.stringify([c1.compare_lifted, a.on]));
  await chip(p, S1, 'l', 'Superior presentation'); c1 = await cmpOf(p, S1);
  expect(c1.compare_lifted.join('|') === 'Renovated kitchen|Views' && c1.compare_ticked === false && c1.compare_step === -1, 'tapped again: off; chips never untick or move anything: ' + JSON.stringify(c1.compare_lifted));
  // the other list is one tap away; opened, it stays open while it holds a tapped chip
  await p.click('#cmpMore-' + S1); await wait(p, 300); a = await blk(p, S1);
  expect(a.lists.join('|') === 'Smaller than theirs, yet stronger. What lifted it?|What held this home back?' && !a.more && a.chips.includes('Drainage issues'), 'the held-back list opened: ' + JSON.stringify(a.lists));
  await chip(p, S1, 'h', 'Drainage issues'); await chip(p, S1, 'h', 'Dated or original'); a = await blk(p, S1); c1 = await cmpOf(p, S1);
  expect(c1.compare_held.join('|') === 'Drainage issues|Dated or original' && a.hints.join('|') === 'Building, consent and drainage issues are never named in writing: the wording says only that buyers allowed for some work.', 'a never-named chip: saved, with the hint under the list: ' + JSON.stringify(a.hints));
  await openComps(p); a = await blk(p, S1);
  expect(a.lists.length === 2 && a.on.join('|') === 'Renovated kitchen|Views|Dated or original|Drainage issues', 'drawn again: both lists shown (one holds tapped chips), the taps kept: ' + JSON.stringify(a));
  // a home for sale with a held-back chip: the steering hint
  await p.click('#cmpMore-' + L1); await wait(p, 300); await chip(p, L1, 'h', 'Steep driveway'); l = await blk(p, L1);
  expect(l.hints.join('|') === 'A drawback of a home still for sale steers the verdict only. It is never written.' && (await cmpOf(p, L1)).compare_held.join() === 'Steep driveway', 'a home for sale with a drawback: the hint: ' + JSON.stringify(l.hints));
  // above zero: what held it back shows first
  await step(p, L1, 2); l = await blk(p, L1);
  expect(l.lists[0] === 'What held this home back?' && l.says === 'Theirs is superior' && (await cmpOf(p, L1)).compare_ticked === false, 'theirs superior: what held this home back shows first: ' + JSON.stringify(l.lists));
  // Clear: back to not set
  await p.click('#cmpClear-' + L1); await wait(p, 500); l = await blk(p, L1);
  expect((await cmpOf(p, L1)).compare_step === null && l.says === 'Not set yet. Tap where their home sits.' && !l.radios.some(r => r.endsWith('*')) && !l.clear, 'Clear puts it back to not set: ' + JSON.stringify(l));
  // the arrow keys move it
  await p.focus(`#cmpStp-${S3} .stp-b[data-stp-v="0"]`); await p.keyboard.press('ArrowRight'); await wait(p, 500);
  let c3 = await cmpOf(p, S3); out.keys = [c3.compare_step, await p.evaluate(() => document.activeElement && document.activeElement.getAttribute('aria-label'))];
  expect(c3.compare_step === 1 && out.keys[1] === 'Slightly superior' && c3.compare_ticked === false, 'an arrow key moves the scale, the focus follows: ' + JSON.stringify(out.keys));
  await p.keyboard.press('ArrowLeft'); await wait(p, 500); c3 = await cmpOf(p, S3);
  expect(c3.compare_step === 0, 'and back to Comparable: ' + c3.compare_step);

  // his own chip: added to his list, tapped here, offered on the next comparable
  await p.click(`#cmpScale-${S1} [data-cmp-own="l"] summary`); await p.fill(`#cmpScale-${S1} [data-fvown-in="comp_lifted"]`, 'Character bay window'); await p.click('#cmpOwn-l-' + S1); await wait(p, 900);
  let d = await db(p); c1 = d.appraisal_comps.find(c => c.id === S1); a = await blk(p, S1); a2 = await blk(p, S2);
  expect((d.tap_list_extras || []).some(x => x.list === 'comp_lifted' && x.item === 'Character bay window') && c1.compare_lifted.includes('Character bay window') && a.on.includes('Character bay window'), 'his own chip: on his list for good, and tapped here: ' + JSON.stringify(c1.compare_lifted));
  expect(a2.chips.includes('Character bay window') && !a2.on.includes('Character bay window'), 'the next comparable offers it: ' + JSON.stringify(a2.chips));
  out.ownNote = await p.evaluate(id => (document.getElementById('bn-cmpOwn-l-' + id) || {}).textContent || '', S1);
  expect(/Added "Character bay window" to your list/.test(out.ownNote), 'the add says so: ' + out.ownNote);

  // the row's tick: writes compare_ticked; refuses wording that breaks the rules
  a = await blk(p, S1);
  expect(a.tick === false && a.sees === 'The vendor will see: "This home has a slight edge", once ticked', 'the row tick and what the vendor will see: ' + JSON.stringify([a.tick, a.sees]));
  await p.click('#cmpScale-' + S1 + ' .cmp-tick .ct'); await wait(p, 600); a = await blk(p, S1); c1 = await cmpOf(p, S1);
  expect(c1.compare_ticked === true && a.tick === true && a.pill && a.sees === 'The vendor will see: "This home has a slight edge"', 'ticked from the row: saved: ' + JSON.stringify([c1.compare_ticked, a.sees]));
  await edit(p, `d.appraisal_comps.find(c => c.id === '${S2}').compare_text = 'Sold as is, much like yours.';`);
  await openComps(p); const up0 = (await cmpOf(p, S2)).updated_at;
  await p.click('#cmpScale-' + S2 + ' .cmp-tick .ct'); await wait(p, 500); a2 = await blk(p, S2);
  expect(a2.tick === false && /current condition/.test(a2.note) && a2.noteKind === 'err' && (await cmpOf(p, S2)).compare_ticked === false && (await cmpOf(p, S2)).updated_at === up0, 'wording that breaks the rules is refused from the row, as the Edit form refuses it: ' + JSON.stringify(a2.note));
  await edit(p, `d.appraisal_comps.find(c => c.id === '${S2}').compare_text = 'This home has an extra bedroom compared with yours.';`);

  // a failed save (no signal): the control goes back and he is told
  await openComps(p);
  await p.evaluate(() => localStorage.setItem('mockOffline', '1'));
  await step(p, S3, -3); await wait(p, 300); let a3 = await blk(p, S3);
  expect((await cmpOf(p, S3)).compare_step === 0 && a3.radios[3] === 'Comparable*' && a3.says === 'Theirs is comparable' && a3.note === 'Not saved. Check you have signal, then try again.' && a3.noteKind === 'err', 'no signal: the scale goes back, and says so: ' + JSON.stringify(a3));
  await chip(p, S3, 'l', 'Views', 700); a3 = await blk(p, S3);
  expect(!a3.on.includes('Views') && (await cmpOf(p, S3)).compare_lifted.length === 0, 'no signal: a chip goes back too: ' + JSON.stringify(a3.on));
  await p.evaluate(() => localStorage.removeItem('mockOffline'));
  await step(p, S3, -3); expect((await cmpOf(p, S3)).compare_step === -3, 'signal back: the tap saves');

  // saving the Edit form keeps the step and the chips
  await p.click('#cmpEdit-' + S1); await wait(p, 500);
  await p.fill('#cfCmp', 'This home has fewer bedrooms than yours, and a renovated kitchen buyers valued.'); await p.click('#cfSave'); await wait(p, 900);
  c1 = await cmpOf(p, S1);
  expect(c1.compare_step === -1 && c1.compare_lifted.join('|') === 'Renovated kitchen|Views|Character bay window' && c1.compare_held.join('|') === 'Drainage issues|Dated or original' && c1.compare_text.startsWith('This home has fewer'), 'the Edit form saved its wording and left the step and chips alone: ' + JSON.stringify(c1));
  await shotEl(p, `li[data-cmp="${S1}"]`, 'sold_row_390_light'); await shotEl(p, `li[data-cmp="${L1}"]`, 'sale_row_390_light');
  expect(!(await side(p)), 'Tim\'s screen with both lists open: no sideways scroll at 390 px');

  // ── 2. the vendor's draft view: the tag only beside ticked wording with a step; never a chip ──
  // S1 ticked, -1; S2 unticked, -1; S3 ticked, -3; L1 ticked (unticked by the moves, ticked again here), no step
  await edit(p, `d.appraisal_comps.find(c => c.id === '${L1}').compare_ticked = true; d.appraisal_comps.find(c => c.id === '${S3}').compare_ticked = true;`);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  let T = await tagsOf(p); out.draftTags = T;
  expect(T['12 Sample Street, Saint Clair'] === TAGS['-1'] && T['5 Example Terrace, Saint Clair'] === '' && T['20 Model Road, Saint Clair'] === TAGS['-3'] && T['8 Placeholder Place, Saint Clair'] === '', 'the draft view: a tag only when ticked and set: ' + JSON.stringify(T));
  let H = await docHtml(p); out.leakDraft = CHIPS.filter(x => H.includes(x));
  expect(!out.leakDraft.length && !/compare_lifted|compare_held/.test(H), 'no chip text anywhere on the vendor\'s draft view: ' + out.leakDraft);
  for (const s of Object.keys(TAGS)) {
    await edit(p, `d.appraisal_comps.find(c => c.id === '${S1}').compare_step = ${s};`); await p.reload(); await wait(p, 1500);
    T = await tagsOf(p); expect(T['12 Sample Street, Saint Clair'] === TAGS[s], 'step ' + s + ' draws "' + TAGS[s] + '": ' + T['12 Sample Street, Saint Clair']);
  }
  await edit(p, `d.appraisal_comps.find(c => c.id === '${S1}').compare_step = -1;`);

  // ── 3. Send: look 16 (118), the step beside ticked wording only, never a chip ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  d = await db(p); const SN = (d.appraisal_snapshots || [])[0];
  const sc = SN && Object.fromEntries(SN.content.comps.map(c => [c.address.split(',')[0], c.compare_step === undefined ? 'none' : c.compare_step]));
  out.sealed = sc;
  expect(SN && SN.content.look === 21 && sc['12 Sample Street'] === -1 && sc['5 Example Terrace'] === 'none' && sc['20 Model Road'] === -3 && sc['8 Placeholder Place'] === 'none', 'sealed at the current look (21), the step only beside ticked wording: ' + JSON.stringify(sc));
  const sj = SN ? JSON.stringify(SN.content) : ''; out.leakSealed = CHIPS.filter(x => sj.includes(x));
  expect(!out.leakSealed.length && !/compare_lifted|compare_held/.test(sj), 'no chip anywhere in the sealed content: ' + out.leakSealed);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  T = await tagsOf(p); expect(T['12 Sample Street, Saint Clair'] === TAGS['-1'] && T['20 Model Road, Saint Clair'] === TAGS['-3'] && T['5 Example Terrace, Saint Clair'] === '', 'Tim\'s copy shows the sealed tags: ' + JSON.stringify(T));
  for (const scheme of ['light', 'dark']) {
    const Y = await mk(390, scheme); await signIn(Y.p, OWNER, await db(p));
    await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'vendor_390_' + scheme);
    await shotEl(Y.p, `#apvDoc .apv-comp[data-comp="${S1}"]`, 'vendor_card_390_' + scheme);
    T = await tagsOf(Y.p); H = await docHtml(Y.p);
    expect(T['12 Sample Street, Saint Clair'] === TAGS['-1'] && T['20 Model Road, Saint Clair'] === TAGS['-3'] && T['5 Example Terrace, Saint Clair'] === '' && T['8 Placeholder Place, Saint Clair'] === '', scheme + ': the vendor\'s page shows the tags as sealed: ' + JSON.stringify(T));
    expect(!CHIPS.some(x => H.includes(x)), scheme + ': no chip text on the vendor\'s page');
    out['pill_' + scheme] = await Y.p.evaluate(() => { const t = document.querySelector('#apvDoc .apv-tag.edge'), cs = t && getComputedStyle(t), card = t && t.closest('.apv-comp');
      return t ? { color: cs.color, border: cs.borderTopColor, bg: getComputedStyle(card).backgroundColor, inside: t.getBoundingClientRect().right <= card.getBoundingClientRect().right + 0.5 } : null; });
    expect(out['pill_' + scheme] && out['pill_' + scheme].color !== out['pill_' + scheme].bg && out['pill_' + scheme].inside, scheme + ': the tag is readable and inside its card: ' + JSON.stringify(out['pill_' + scheme]));
    expect(!(await side(Y.p)), 'the vendor\'s page: no sideways scroll at 390 px, ' + scheme);
    // the print view keeps the tag (an outline, so a printer that leaves backgrounds out still shows it)
    if (scheme === 'light') { await Y.p.emulateMedia({ media: 'print' }); out.printTag = await Y.p.evaluate(() => { const t = document.querySelector('#apvDoc .apv-tag.edge'); return t ? getComputedStyle(t).display !== 'none' && t.getBoundingClientRect().width > 0 : false; });
      expect(out.printTag, 'the tag shows in print'); await Y.p.emulateMedia({ media: 'screen' }); }
    await Y.ctx.close();
  }
  // the seven steps in a sealed copy
  for (const s of Object.keys(TAGS)) {
    await edit(p, `d.appraisal_snapshots[0].content.comps.find(c => c.id === '${S1}').compare_step = ${s};`); await p.reload(); await wait(p, 1500);
    T = await tagsOf(p); expect(T['12 Sample Street, Saint Clair'] === TAGS[s], 'a sealed copy, step ' + s + ': ' + T['12 Sample Street, Saint Clair']);
  }
  // a copy sealed at look 11 draws no tag, even with a step in it
  await edit(p, `d.appraisal_snapshots[0].content.look = 11;`); await p.reload(); await wait(p, 1500);
  T = await tagsOf(p); expect(Object.values(T).every(x => x === ''), 'a look 11 copy draws no tag: ' + JSON.stringify(T));
  await edit(p, `d.appraisal_snapshots[0].content.look = 12; d.appraisal_snapshots[0].content.comps.find(c => c.id === '${S1}').compare_step = -1;`);

  // ── 4. a sent appraisal: the scale read-only, the chips as words ──
  await openComps(p); a = await blk(p, S1); out.ro = a;
  expect(a && a.radios.length === 7 && a.radios.every(r => r.endsWith('!')) && a.radios[2] === 'Slightly inferior*!' && a.says === 'Theirs is slightly inferior' && !a.clear && !a.chips.length && a.tick === null
    && a.hints.join('|') === 'What lifted this home: Renovated kitchen, Views, Character bay window.|What held this home back: Drainage issues, Dated or original.', 'sent: what was set, disabled, the chips as words, nothing to change: ' + JSON.stringify(a));
  try { await p.evaluate(id => document.querySelector(`#cmpStp-${id} .stp-b[data-stp-v="2"]`).click(), S1); } catch (_) { }
  await wait(p, 400); expect((await cmpOf(p, S1)).compare_step === -1, 'a sent appraisal\'s step never changes');
  expect(!(await p.$('[data-chipedit]')) && !(await p.$('[data-cmp-own]')), 'and no chips to edit or add to there');
  expect(!(await side(p)), 'sent: no sideways scroll at 390 px');
  await X.ctx.close();

  // ── 5. Tim's screen in dark ──
  const Z = await mk(390, 'dark'); await signIn(Z.p, TIM, SEED());
  await edit(Z.p, `d.appraisal_comps.find(c => c.id === '${S1}').compare_step = -1; d.appraisal_comps.find(c => c.id === '${S1}').compare_lifted = ['Renovated kitchen']; d.appraisal_comps.find(c => c.id === '${L1}').compare_step = 1; d.appraisal_comps.find(c => c.id === '${L1}').compare_held = ['Steep driveway'];`);
  await openComps(Z.p); await shot(Z.p, 'screen_390_dark');
  await shotEl(Z.p, `li[data-cmp="${S1}"]`, 'sold_row_390_dark'); await shotEl(Z.p, `li[data-cmp="${L1}"]`, 'sale_row_390_dark');
  out.dark = await Z.p.evaluate(id => { const on = document.querySelector(`#cmpStp-${id} .stp-b[aria-checked="true"] i`), chip = document.querySelector(`#cmpScale-${id} .cmp-chip[aria-pressed="true"]`), off = document.querySelector(`#cmpScale-${id} .cmp-chip[aria-pressed="false"]`);
    return { dot: on && getComputedStyle(on).backgroundColor, chipBg: chip && getComputedStyle(chip).backgroundColor, chipFg: chip && getComputedStyle(chip).color, offBg: off && getComputedStyle(off).backgroundColor, dark: matchMedia('(prefers-color-scheme: dark)').matches }; }, S1);
  expect(out.dark.dark && out.dark.chipBg !== out.dark.chipFg && out.dark.chipBg !== out.dark.offBg && out.dark.dot, 'dark: the chosen step and tapped chips stand out: ' + JSON.stringify(out.dark));
  expect(!(await side(Z.p)), 'Tim\'s screen: no sideways scroll at 390 px, dark');
  await Z.ctx.close();

  // ── 6. drafting: Draft all still drafts every unticked row, and a draft waits for a tap still saving ──
  const W = await mk(390); const q = W.p; await signIn(q, TIM, SEED());
  await edit(q, `const c3 = d.appraisal_comps.find(c => c.id === '${S3}'); c3.compare_ticked = false; c3.compare_text = ''; d.appraisal_comps.find(c => c.id === '${L1}').compare_ticked = false; d.appraisal_comps.find(c => c.id === '${S2}').compare_step = 1;`);
  await openComps(q);
  await q.click('#cmpDraftAll'); await wait(q, 2000);
  d = await db(q); const drafted = d.appraisal_drafts.filter(x => x.part === 'compare').map(x => x.inputs.comp).sort();
  out.draftAll = { drafted, note: await q.evaluate(() => (document.getElementById('bn-cmpDraftAll') || {}).textContent || ''), ticked: d.appraisal_comps.map(c => [c.position, c.compare_ticked]) };
  expect(drafted.join() === [S2, S3, L1].sort().join() && /Drafted 3 of 3\./.test(out.draftAll.note) && /1 ticked, so kept/.test(out.draftAll.note), 'Draft all drafts every unticked row (the ticked one kept): ' + JSON.stringify(out.draftAll));
  expect(d.appraisal_comps.filter(c => c.id !== S1).every(c => c.compare_ticked === false && /^This home \(/.test(c.compare_text)) && d.appraisal_comps.find(c => c.id === S1).compare_ticked === true, 'each drafted row unticked with its new wording; the ticked one untouched');
  const S2d = d.appraisal_drafts.find(x => x.inputs.comp === S2);
  expect(S2d && S2d.inputs.scale === true && !S2d.inputs.lifted, 'the draft read the step set on that row: ' + JSON.stringify(S2d && S2d.inputs));
  expect(d.appraisal_comps.find(c => c.id === S2).compare_step === 1, 'drafting never moves the scale');
  // a chip tapped while its save is slow: Draft waits for it, so the draft reads it
  await openComps(q);
  await q.evaluate(() => localStorage.setItem('mockCompDelay', '1500'));
  await chip(q, S3, 'l', 'Views', 0); await chip(q, S3, 'l', 'Renovated kitchen', 0);
  out.saving = await q.evaluate(id => [...document.querySelectorAll(`#cmpScale-${id} .cmp-chip[aria-pressed="true"]`)].map(x => x.textContent), S3);
  await q.click(`[data-cmp-draft="${S3}"]`); await wait(q, 300);
  out.waitNote = await q.evaluate(id => (document.getElementById('bn-cmpDraft-' + id) || {}).textContent || '', S3);
  await wait(q, 4500); await q.evaluate(() => localStorage.removeItem('mockCompDelay'));
  d = await db(q); const last = d.appraisal_drafts.filter(x => x.part === 'compare' && x.inputs.comp === S3).pop(), c3d = d.appraisal_comps.find(c => c.id === S3);
  out.waited = { saving: out.saving, note: out.waitNote, inputs: last && last.inputs, lifted: c3d.compare_lifted, n: d.appraisal_drafts.filter(x => x.inputs.comp === S3).length };
  expect(out.saving.join('|') === 'Renovated kitchen|Views' && /Saving your taps first/.test(out.waitNote), 'the draft button waits while the taps save, and says so: ' + JSON.stringify(out.waited));
  expect(out.waited.n === 2 && last.inputs.lifted === 2 && c3d.compare_lifted.join('|') === 'Views|Renovated kitchen' && c3d.compare_ticked === false, 'then drafts, reading both chips: ' + JSON.stringify(out.waited));
  // Draft all waits too
  await openComps(q);
  await q.evaluate(() => localStorage.setItem('mockCompDelay', '1500'));
  await chip(q, L1, 'l', 'Views', 0); await q.click('#cmpDraftAll'); await wait(q, 300);
  const allNote = await q.evaluate(() => (document.getElementById('bn-cmpDraftAll') || {}).textContent || '');
  await wait(q, 5000); await q.evaluate(() => localStorage.removeItem('mockCompDelay'));
  d = await db(q); const lastL = d.appraisal_drafts.filter(x => x.part === 'compare' && x.inputs.comp === L1).pop();
  expect(/Saving your taps first/.test(allNote) && lastL && lastL.inputs.lifted === 1 && d.appraisal_comps.find(c => c.id === L1).compare_lifted.join() === 'Views', 'Draft all waits for a tap still saving, then reads it: ' + JSON.stringify([allNote, lastL && lastL.inputs]));
  // ── 7. after the first review: the tag and the words can never disagree, whatever this page last knew of the tick ──
  // (a) wording ticked in another tab after this page was drawn: a move of the scale here unticks it all the same
  await openComps(q);
  await behind(q, `const c = d.appraisal_comps.find(c => c.id === '${S2}'); c.compare_ticked = true; c.compare_text = 'This home and yours are much alike.'; c.compare_step = 1;`);
  let pre = await blk(q, S2);
  await step(q, S2, -2);
  let c2 = await cmpOf(q, S2);
  expect(c2.compare_text === 'This home and yours are much alike.', 'the change made behind the page was really there: ' + c2.compare_text);
  out.staleTab = { pageKnewTicked: pre.tick, step: c2.compare_step, ticked: c2.compare_ticked };
  expect(pre.tick !== true && c2.compare_step === -2 && c2.compare_ticked === false, 'wording ticked elsewhere is unticked by a move of the scale on a page that did not know: ' + JSON.stringify(out.staleTab));
  // (b) the Edit form saved with its box ticked while a chip is still saving: the next move of the scale still unticks
  await openComps(q);
  await q.click(`#cmpEdit-${S3}`); await wait(q, 500);
  await q.evaluate(() => localStorage.setItem('mockCompDelay', '1500'));
  await chip(q, S3, 'l', 'Outdoor living', 0);
  await q.evaluate(() => { document.querySelector('#cfCmp').value = 'This home and yours are much alike.'; const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); document.querySelector('#cfSave').click(); });
  await wait(q, 4000); await q.evaluate(() => localStorage.removeItem('mockCompDelay'));
  let c3e = await cmpOf(q, S3), b3 = await blk(q, S3);
  expect(c3e.compare_ticked === true && c3e.compare_lifted.includes('Outdoor living') && b3.tick === true && b3.on.includes('Outdoor living'), 'the Edit form waits for the chip, saves ticked, and the row shows what the database holds: ' + JSON.stringify([c3e.compare_ticked, c3e.compare_lifted, b3.tick, b3.on]));
  await step(q, S3, 2);
  c3e = await cmpOf(q, S3); b3 = await blk(q, S3);
  expect(c3e.compare_step === 2 && c3e.compare_ticked === false && /wording is unticked/.test(b3.note), 'then a move of the scale unticks it and says so: ' + JSON.stringify([c3e.compare_step, c3e.compare_ticked, b3.note]));
  // (c) a lifted reason of his own that names a never-named matter: he is told it is left out of the draft
  await edit(q, `d.appraisal_comps.find(c => c.id === '${S3}').compare_lifted = ['Views', 'New drains'];`);
  await openComps(q);
  b3 = await blk(q, S3);
  expect(b3.hints.some(h => /left out of the draft/.test(h)) && b3.on.includes('New drains'), 'a lifted reason naming a drainage matter shows the left-out hint: ' + JSON.stringify(b3.hints));
  expect(!(await side(q)), 'no sideways scroll with the hint');
  await W.ctx.close();

  // ── 8. after the second review: a draft's own warnings stay on its row, and a tick is only ever of the words on the screen ──
  const V = await mk(390); const v = V.p; await signIn(v, TIM, SEED());
  const PROB = 'It says "inferior" or "superior". Say it kindly instead: "this home has the edge" or "yours has the edge".';
  const flagsOn = (pg, id) => pg.evaluate(cid => { const el = document.getElementById('cmpFlags-' + cid); return el ? [...el.querySelectorAll('li')].map(x => x.textContent) : null; }, id);
  await edit(v, `const c3 = d.appraisal_comps.find(c => c.id === '${S3}'); c3.compare_ticked = false; c3.compare_text = ''; d.appraisal_comps.find(c => c.id === '${L1}').compare_ticked = false;`);
  await v.evaluate(pr => localStorage.setItem('draftResult_compare', JSON.stringify({ text: 'This home is inferior to yours in size.', private_note: '', problems: [pr] })), PROB);
  await openComps(v);
  expect((await flagsOn(v, S2)) === null && (await flagsOn(v, S1)) === null, 'no draft yet: no note on any row');
  // (a) Draft all: the count says how many have something to check, and each drafted row carries the warning itself
  await v.click('#cmpDraftAll'); await wait(v, 2000);
  out.flagAll = { note: await v.evaluate(() => (document.getElementById('bn-cmpDraftAll') || {}).textContent || ''), s1: await flagsOn(v, S1), s2: await flagsOn(v, S2), s3: await flagsOn(v, S3), l1: await flagsOn(v, L1) };
  expect(/Drafted 3 of 3\./.test(out.flagAll.note) && /3 drafts have something to check: see the note on those rows\./.test(out.flagAll.note), 'Draft all says how many drafts have something to check: ' + out.flagAll.note);
  expect([out.flagAll.s2, out.flagAll.s3, out.flagAll.l1].every(x => x && x.length === 1 && x[0] === PROB) && out.flagAll.s1 === null, 'each drafted row shows the warning; the ticked row, not drafted, shows none: ' + JSON.stringify(out.flagAll));
  expect(/Check this draft before you tick it/.test(await v.evaluate(id => document.getElementById('cmpFlags-' + id).textContent, S2)), 'the note\'s heading');
  expect(!(await side(v)), 'no sideways scroll with the notes on the rows');
  await shotEl(v, `li[data-cmp="${S2}"]`, 'draft_note_row_390');
  // it is still there when the page is opened again (kept with the draft, not in a passing message)
  await openComps(v);
  expect(((await flagsOn(v, S2)) || [])[0] === PROB && ((await flagsOn(v, L1)) || [])[0] === PROB, 'the warning is still on the row when the page is opened again');
  // the row's own tick still refuses wording that breaks the rules; the note stays
  // once the wording is changed, the note (about the old words) goes
  await edit(v, `d.appraisal_comps.find(c => c.id === '${S2}').compare_text = 'This home has an extra bedroom, while yours has the bigger section.';`);
  await openComps(v);
  expect((await flagsOn(v, S2)) === null && ((await flagsOn(v, S3)) || []).length === 1, 'a row whose wording has changed since the draft shows no note; the others keep theirs');
  // (b) one draft: the message points to the note on the row
  await v.evaluate(() => { window.confirm = () => true; });
  await v.click(`[data-cmp-draft="${S2}"]`); await wait(v, 1500);
  out.flagOne = { note: await v.evaluate(id => (document.getElementById('bn-cmpDraft-' + id) || {}).textContent || '', S2), row: await flagsOn(v, S2) };
  expect(/There is something to check: see the note on this row\./.test(out.flagOne.note) && out.flagOne.row && out.flagOne.row[0] === PROB, 'a single draft points to the note on its row: ' + JSON.stringify(out.flagOne));
  // a clean draft: no note, and the plain message
  await v.evaluate(() => localStorage.setItem('draftResult_compare', JSON.stringify({ text: 'This home has one more bedroom, while yours has the bigger section.', private_note: '', problems: [] })));
  await v.click(`[data-cmp-draft="${S2}"]`); await wait(v, 1500);
  out.cleanOne = { note: await v.evaluate(id => (document.getElementById('bn-cmpDraft-' + id) || {}).textContent || '', S2), row: await flagsOn(v, S2) };
  expect(/^Drafted\. It is unticked: read it, change it if you like, then tick it\.$/.test(out.cleanOne.note.trim()) && out.cleanOne.row === null, 'a clean draft has no note and the plain message: ' + JSON.stringify(out.cleanOne));
  // (c) a tick is only of the words on the screen: wording drafted or changed elsewhere since the page was drawn is not ticked
  await openComps(v);
  const shownBefore = (await blk(v, S2)).line;
  await v.evaluate(pr => localStorage.setItem('draftResult_compare', JSON.stringify({ text: 'This home is superior to yours.', private_note: '', problems: [pr] })), PROB);
  // another tab drafts this row again (the draft row and the new wording land in the database behind this page)
  await behind(v, `const c = d.appraisal_comps.find(c => c.id === '${S2}'); c.compare_text = 'This home is superior to yours.'; c.compare_ticked = false;
    d.appraisal_drafts.push({ id: 'dr-elsewhere', appraisal_id: '${AV}', part: 'compare', result: { text: 'This home is superior to yours.', private_note: '', problems: [${JSON.stringify(PROB)}] }, inputs: { comp: '${S2}', questions: [], facts: [], visit_notes: false }, model: 'x', made_by: '${TIM}', made_at: new Date(Date.now() + 1000).toISOString() });`);
  // two chips tapped just before the tick (the first still saving): the tick is refused, the taps are kept
  await v.evaluate(() => localStorage.setItem('mockCompDelay', '500'));
  await chip(v, S2, 'l', 'Views', 0); await chip(v, S2, 'l', 'Renovated kitchen', 0);
  await v.click(`#cmpTick-${S2}`, { force: true }); await wait(v, 3500); await v.evaluate(() => localStorage.removeItem('mockCompDelay'));
  let c2g = await cmpOf(v, S2), b2g = await blk(v, S2);
  expect(c2g.compare_lifted.join('|') === 'Views|Renovated kitchen' && b2g.on.join('|') === 'Renovated kitchen|Views', 'chips tapped with a tick that is refused are saved and still shown: ' + JSON.stringify([c2g.compare_lifted, b2g.on]));
  out.guard = { shownBefore, ticked: c2g.compare_ticked, text: c2g.compare_text, tick: b2g.tick, note: b2g.note, kind: b2g.noteKind, line: b2g.line, flags: await flagsOn(v, S2), pill: b2g.pill };
  expect(/one more bedroom/.test(shownBefore) && c2g.compare_ticked === false && c2g.compare_text === 'This home is superior to yours.', 'wording changed elsewhere is not ticked by a tick on a page that showed other words: ' + JSON.stringify(out.guard));
  expect(b2g.tick === false && !b2g.pill && /Not ticked: its wording or its scale changed since you opened this page\. Read it again here, then tick it\./.test(b2g.note) && b2g.noteKind === 'err' && /superior to yours/.test(b2g.line), 'he is told, the row shows the newer wording, and nothing is ticked: ' + JSON.stringify(out.guard));
  expect(out.guard.flags && out.guard.flags[0] === PROB, 'and the newer draft\'s own warning shows with it: ' + JSON.stringify(out.guard.flags));
  // a later draft that never reached the row (no signal, or ticked meanwhile) does not hide the warning about the words that are there
  await edit(v, `d.appraisal_drafts.push({ id: 'dr-lost', appraisal_id: '${AV}', part: 'compare', result: { text: 'This home and yours are much alike in every way.', private_note: '', problems: [] }, inputs: { comp: '${L1}', questions: [], facts: [], visit_notes: false }, model: 'x', made_by: '${TIM}', made_at: new Date(Date.now() + 5000).toISOString() });`);
  await openComps(v);
  out.lostDraft = { l1: await flagsOn(v, L1), text: (await cmpOf(v, L1)).compare_text };
  expect(/inferior to yours/.test(out.lostDraft.text) && out.lostDraft.l1 && out.lostDraft.l1[0] === PROB, 'the row still holds the first draft, so its warning still shows though a later draft exists: ' + JSON.stringify(out.lostDraft));
  // the check read the scale where it was when drafted: once the scale moves, the note says so
  const oldNote = (pg, id) => pg.evaluate(cid => !!document.querySelector('#cmpFlags-' + cid + ' .cmp-flags-old'), id);
  expect((await oldNote(v, L1)) === false, 'scale not moved since the draft: the note stands as it is');
  await step(v, L1, 1);
  expect((await oldNote(v, L1)) === true && /Draft it again to check it against where the scale is now/.test(await v.evaluate(id => document.getElementById('cmpFlags-' + id).textContent, L1)), 'scale moved since the draft: the note says it was checked at the old setting');
  expect(!(await side(v)), 'no sideways scroll with the longer note');
  // held-back hints: on a sold home a building reason says "some work", a reason about the neighbours or a hazard says it is left out;
  // on a home for sale only the for-sale hint shows (no drawback is written at all)
  await edit(v, `d.appraisal_comps.find(c => c.id === '${S3}').compare_held = ['Drainage issues', 'Building site next door', 'Steep driveway']; d.appraisal_comps.find(c => c.id === '${L1}').compare_held = ['Drainage issues', 'Flood zone'];`);
  await openComps(v);
  out.heldHints = { sold: (await blk(v, S3)).hints, sale: (await blk(v, L1)).hints };
  expect(out.heldHints.sold.some(h => /buyers allowed for some work/.test(h)) && out.heldHints.sold.some(h => /hazard, the surroundings or insurance is left out of the draft/.test(h)), 'a sold home: both hints: ' + JSON.stringify(out.heldHints.sold));
  expect(out.heldHints.sale.some(h => /still for sale steers the verdict only/.test(h)) && !out.heldHints.sale.some(h => /some work|left out of the draft/.test(h)), 'a home for sale: only the for-sale hint: ' + JSON.stringify(out.heldHints.sale));
  // the words on the screen, unchanged in the database, tick as before
  await edit(v, `d.appraisal_comps.find(c => c.id === '${S3}').compare_text = 'This home and yours are much alike.';`);
  await openComps(v);
  await v.click(`#cmpTick-${S3}`, { force: true }); await wait(v, 700);
  let c3g = await cmpOf(v, S3), b3g = await blk(v, S3);
  expect(c3g.compare_ticked === true && b3g.tick === true && b3g.pill, 'wording that is the same in the database ticks as before: ' + JSON.stringify([c3g.compare_ticked, b3g.tick, b3g.note]));
  // unticking never needs the words to match
  await behind(v, `d.appraisal_comps.find(c => c.id === '${S3}').compare_text = 'This home and yours are much alike, each in its own way.';`);
  await v.click(`#cmpTick-${S3}`, { force: true }); await wait(v, 700);
  c3g = await cmpOf(v, S3);
  expect(c3g.compare_ticked === false, 'an untick always goes through: ' + c3g.compare_ticked);
  // (d) the Edit form saved while a move of the scale is still saving: the move still unticks (one queue per comparable)
  await edit(v, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.compare_ticked = false; c.compare_step = null;`);
  await openComps(v);
  await v.click(`#cmpEdit-${S1}`); await wait(v, 500);
  await v.evaluate(() => { localStorage.setItem('mockCompDelay', '600'); localStorage.setItem('mockCompFormDelay', '1500'); });
  await v.evaluate(() => { const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); document.querySelector('#cfSave').click(); });
  await wait(v, 150);
  await v.evaluate(id => { const bt = document.querySelector(`#cmpStp-${id} .stp-b[data-stp-v="2"]`); if (bt) bt.click(); }, S1);
  await wait(v, 5000); await v.evaluate(() => { localStorage.removeItem('mockCompDelay'); localStorage.removeItem('mockCompFormDelay'); });
  let c1g = await cmpOf(v, S1);
  out.race = { step: c1g.compare_step, ticked: c1g.compare_ticked, note: await v.evaluate(id => (document.getElementById('bn-cmpEdit-' + id) || {}).textContent || '', S1) };
  // (the form's update is made to answer 1.5 seconds slower than the tap's: without the one queue it would land last and tick the wording beside the new step)
  expect(c1g.compare_step === 2 && c1g.compare_ticked === false, 'a move of the scale during an Edit save lands after it and unticks: ' + JSON.stringify(out.race));
  expect(/Saved\. You moved the scale while it saved, so the wording is unticked\./.test(out.race.note), 'and the Saved message says the wording is unticked: ' + out.race.note);
  // (e) a comparable from the Sales library: a figure changed in the form is first saved in the library; a move of the scale tapped
  // during that lands before the form's own update, and the form's tick (read before the move) does not put the tick back
  await edit(v, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.compare_ticked = false; c.compare_step = null; c.sale_id = 'MS1'; (d.sale_corrections = d.sale_corrections || []); (d.property_notes = d.property_notes || []);
    d.market_sales = [{ id: 'MS1', suburb: 'Saint Clair', sold_on: c.sold_on, price: c.price, address: '12 Sample Street', bedrooms: 2, bathrooms: 1, floor_m2: 110, land_m2: 640, property_type: 'House', days_to_sell: 20, method: 'Deadline sale', living_areas: null, listing_id: null, photos: [], photos_earlier: false, field_sources: {}, source: 'reinz', source_ref: 'RB-R1', gathered_at: c.created_at, left_out: false, created_at: c.created_at, updated_at: c.created_at }];`);
  await openComps(v);
  await v.click(`#cmpEdit-${S1}`); await wait(v, 500);
  await v.evaluate(id => { document.querySelector('#cfBeds').value = '4'; const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); document.querySelector('#cfSave').click(); document.querySelector(`#cmpStp-${id} .stp-b[data-stp-v="-1"]`).click(); }, S1);
  await wait(v, 2500);
  d = await db(v); c1g = d.appraisal_comps.find(c => c.id === S1);
  out.libRace = { step: c1g.compare_step, ticked: c1g.compare_ticked, corrections: (d.sale_corrections || []).length };
  expect(out.libRace.corrections >= 1, 'the figure was saved in the Sales library first: ' + JSON.stringify(out.libRace));
  expect(c1g.compare_step === -1 && c1g.compare_ticked === false, 'a move of the scale during the library save is not ticked over by the form: ' + JSON.stringify(out.libRace));
  await V.ctx.close();

  // ── 9. after the fourth review: a tick is never written beside words or a step he was not looking at, and no tap is lost ──
  const U = await mk(390); const u = U.p; await signIn(u, TIM, SEED());
  await openComps(u);
  // (a) the scale moved elsewhere (another tab, his phone) since this page was drawn: the tick is refused, and the row shows that step
  await behind(u, `const c = d.appraisal_comps.find(c => c.id === '${S2}'); c.compare_step = 2; c.compare_ticked = false;`);
  await u.click(`#cmpTick-${S2}`, { force: true }); await wait(u, 900);
  let u2 = await cmpOf(u, S2), ub = await blk(u, S2);
  out.stepGuard = { ticked: u2.compare_ticked, step: u2.compare_step, tick: ub.tick, says: ub.says, note: ub.note };
  expect(u2.compare_ticked === false && u2.compare_step === 2 && ub.tick === false && ub.says === 'Theirs is superior' && /Not ticked: its wording or its scale changed since you opened this page/.test(ub.note), 'a tick beside a step this page did not show is refused, and the row shows the step the database holds: ' + JSON.stringify(out.stepGuard));
  // (b) new wording written and ticked elsewhere: the tick here is refused, and he is told it is ticked (not "Not ticked")
  await behind(u, `const c = d.appraisal_comps.find(c => c.id === '${S2}'); c.compare_text = 'This home and yours are much alike.'; c.compare_ticked = true;`);
  await u.click(`#cmpTick-${S2}`, { force: true }); await wait(u, 900);
  u2 = await cmpOf(u, S2); ub = await blk(u, S2);
  out.tickedElsewhere = { ticked: u2.compare_ticked, tick: ub.tick, note: ub.note, line: ub.line };
  expect(u2.compare_ticked === true && ub.tick === true && /^Its wording or its scale changed since you opened this page, and it is ticked\. Read it again here\.$/.test(ub.note) && /much alike/.test(ub.line), 'wording ticked elsewhere: he is told it is ticked, and sees it: ' + JSON.stringify(out.tickedElsewhere));
  // (c) the tick alone is lost (no signal) after the chips sent with it were saved: the chips stay, and the message says which is which
  await u.click(`#cmpTick-${S2}`, { force: true }); await wait(u, 700);
  expect((await cmpOf(u, S2)).compare_ticked === false, 'unticked again for the next check');
  await u.evaluate(() => { localStorage.setItem('mockTickOffline', '1'); localStorage.setItem('mockCompDelay', '400'); });
  await chip(u, S2, 'h', 'Steep driveway', 0); await chip(u, S2, 'h', 'Parking', 0);
  await u.click(`#cmpTick-${S2}`, { force: true }); await wait(u, 3000);
  await u.evaluate(() => { localStorage.removeItem('mockTickOffline'); localStorage.removeItem('mockCompDelay'); });
  u2 = await cmpOf(u, S2); ub = await blk(u, S2);
  out.tickLost = { ticked: u2.compare_ticked, held: u2.compare_held, on: ub.on, tick: ub.tick, note: ub.note };
  expect(u2.compare_ticked === false && u2.compare_held.join('|') === 'Steep driveway|Parking' && ub.on.includes('Steep driveway') && ub.on.includes('Parking') && ub.tick === false && ub.note === 'Not ticked. Check you have signal, then tick it again. Your other taps are saved.', 'a lost tick keeps the chips saved with it and says so: ' + JSON.stringify(out.tickLost));
  await u.click(`#cmpTick-${S2}`, { force: true }); await wait(u, 700);
  expect((await cmpOf(u, S2)).compare_ticked === true, 'signal back: the tick saves');
  // (d) the row's own tick box tapped while the Edit form saves: his later tap stands
  await openComps(u);
  await u.click(`#cmpEdit-${S1}`); await wait(u, 500);
  await u.evaluate(() => { localStorage.setItem('mockCompFormDelay', '1500'); document.querySelector('#cfSave').click(); });
  await wait(u, 150);
  await u.click(`#cmpTick-${S1}`, { force: true });
  await wait(u, 4000); await u.evaluate(() => localStorage.removeItem('mockCompFormDelay'));
  let u1 = await cmpOf(u, S1), ub1 = await blk(u, S1);
  out.rowTickDuringForm = { ticked: u1.compare_ticked, tick: ub1.tick, pill: ub1.pill };
  expect(u1.compare_ticked === false && ub1.tick === false && !ub1.pill, 'an untick tapped on the row while the Edit form saves is kept (the form saved it ticked first): ' + JSON.stringify(out.rowTickDuringForm));
  // (e) the open Edit form's own tick box, ticked but not saved: a move of the scale unticks it and says so
  await u.click(`#cmpEdit-${S1}`); await wait(u, 500);
  await u.evaluate(() => { const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); });
  await step(u, S1, 1);
  out.formBox = { box: await u.evaluate(() => document.querySelector('#cfTick').checked), note: (await blk(u, S1)).note };
  expect(out.formBox.box === false && /You moved the scale, so the wording is unticked/.test(out.formBox.note), 'a move of the scale unticks the open form\'s box too: ' + JSON.stringify(out.formBox));
  await u.evaluate(() => document.querySelector('#cfSave').click()); await wait(u, 1200);
  u1 = await cmpOf(u, S1);
  expect(u1.compare_step === 1 && u1.compare_ticked === false, 'and the form then saves it unticked beside the new step: ' + JSON.stringify([u1.compare_step, u1.compare_ticked]));
  // (f) a tick still waiting to save when the page is drawn again with wording changed elsewhere: it is of the words he saw as he
  // tapped, so it is refused (it never ticks the newer words the redraw brought in)
  await edit(u, `const c = d.appraisal_comps.find(c => c.id === '${S2}'); c.compare_ticked = false; c.compare_text = 'This home has one more bedroom, while yours has the bigger section.';`);
  await openComps(u);
  expect((await blk(u, S2)).tick === false, 'set up: the row starts unticked');
  await u.evaluate(() => localStorage.setItem('mockCompDelay', '4000'));
  await chip(u, S2, 'h', 'Access', 0);
  await u.click(`#cmpTick-${S2}`, { force: true });
  await behind(u, `d.appraisal_comps.find(c => c.id === '${S2}').compare_text = 'This home and yours are much alike in every way.';`);
  await u.click(`#cmpEdit-${S1}`);   // opening the editor draws the page again from the database, while the tick waits its turn
  await u.waitForSelector('#cmpEditor'); await wait(u, 600);
  const midway = await blk(u, S2);
  expect(/much alike in every way/.test(midway.line) && (await cmpOf(u, S2)).compare_held.length === 2, 'the redraw brought in the newer words while the chip and the tick were still waiting to save: ' + JSON.stringify(midway.line));
  await wait(u, 9000); await u.evaluate(() => localStorage.removeItem('mockCompDelay'));   // the chip's save, then the tick's, each 4 seconds
  u2 = await cmpOf(u, S2); ub = await blk(u, S2);
  out.tickTextGuard = { ticked: u2.compare_ticked, text: u2.compare_text, held: u2.compare_held, note: ub.note };
  expect(u2.compare_ticked === false && /much alike in every way/.test(u2.compare_text) && u2.compare_held.includes('Access') && /Not ticked: its wording or its scale changed since you opened this page/.test(ub.note), 'a tick is of the words he saw as he tapped, even after a redraw: ' + JSON.stringify(out.tickTextGuard));
  // (g) the Edit form saved ticked after the scale was moved on another screen: saved unticked, and he is told
  await u.click('#cfCancel').catch(() => { }); await wait(u, 300);
  await edit(u, `const c = d.appraisal_comps.find(c => c.id === '${S1}'); c.compare_ticked = false; c.compare_step = 1;`);
  await openComps(u);
  await u.click(`#cmpEdit-${S1}`); await wait(u, 500);
  await behind(u, `d.appraisal_comps.find(c => c.id === '${S1}').compare_step = -2;`);
  await u.evaluate(() => { document.querySelector('#cfCmp').value = 'This home and yours are much alike.'; const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); document.querySelector('#cfSave').click(); });
  await wait(u, 1500);
  u1 = await cmpOf(u, S1); ub1 = await blk(u, S1);
  out.formStepGuard = { step: u1.compare_step, ticked: u1.compare_ticked, text: u1.compare_text, says: ub1.says, msg: await u.evaluate(id => (document.getElementById('bn-cmpEdit-' + id) || {}).textContent || '', S1) };
  expect(u1.compare_step === -2 && u1.compare_ticked === false && u1.compare_text === 'This home and yours are much alike.' && ub1.says === 'Theirs is inferior', 'the form never ticks beside a step moved on another screen; its words are saved unticked: ' + JSON.stringify(out.formStepGuard));
  expect(/Saved, but not ticked: the scale was moved on another screen since you opened this\./.test(out.formStepGuard.msg), 'and he is told: ' + out.formStepGuard.msg);
  // the form ticked with the scale where he saw it still ticks as before
  await u.click(`#cmpEdit-${S1}`); await wait(u, 500);
  await u.evaluate(() => { const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); document.querySelector('#cfSave').click(); });
  await wait(u, 1500);
  u1 = await cmpOf(u, S1);
  expect(u1.compare_step === -2 && u1.compare_ticked === true, 'with the scale unmoved, the form ticks as before: ' + JSON.stringify([u1.compare_step, u1.compare_ticked]));
  // (h) the comparable removed on another screen while its form is open: he is told it is no longer here (never "the scale was moved")
  await u.click(`#cmpEdit-${L1}`); await wait(u, 500);
  await behind(u, `d.appraisal_comps = d.appraisal_comps.filter(c => c.id !== '${L1}');`);
  await u.evaluate(() => { const t = document.querySelector('#cfTick'); if (!t.checked) t.click(); document.querySelector('#cfSave').click(); });
  await wait(u, 1200);
  out.goneForm = await u.evaluate(id => (document.getElementById('bn-cfSave') || document.getElementById('bn-cmpEdit-' + id) || {}).textContent || '', L1);
  expect(/no longer here/.test(out.goneForm) && !/scale was moved/.test(out.goneForm), 'a comparable removed elsewhere: he is told it is no longer here: ' + out.goneForm);
  expect(!(await side(u)), 'no sideways scroll after these');
  await U.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
