// The sealed copy carries the whole look (lw3e on lw3-look, 28 November 2026), against the mock database, with invented data only.
// Tim's live page and the copy sealed when he presses Send draw exactly the same appraisal: the "Yours" figures on each comparable,
// everything that sold in the suburb in the past year with full addresses (and the suburbs Tim joins as one, Tim 29 November 2026), the personal video, Tim's About and contact as they were (a switch
// that was off stays off), the ticked comparison only, and the price wording and pyramid. Images are compared by place, not by link
// (every link is made fresh). Then Tim changes his picture, name and switches, a sale is added, the property's figures change and the
// appraisal's record is edited behind the guard: the sealed copy, its About overlay and its seal are as they were.
// Screenshots: tests/out/appraisal_sealed_look_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), crypto = require('crypto');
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
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const LM = (() => { const y = +today.slice(0, 4), m = +today.slice(5, 7); return m === 1 ? (y - 1) + '-12' : y + '-' + String(m - 1).padStart(2, '0'); })();
// the past year (Tim, 29 November 2026): 12 calendar months back from today in New Zealand (clamped to the month's end), to today
const FROM = (() => { const y = +today.slice(0, 4) - 1, m = +today.slice(5, 7), d = +today.slice(8, 10), last = new Date(Date.UTC(y, m, 0)).getUTCDate(); return y + '-' + String(m).padStart(2, '0') + '-' + String(Math.min(d, last)).padStart(2, '0'); })();
const before = iso => new Date(Date.parse(iso + 'T12:00:00Z') - 864e5).toISOString().slice(0, 10);
const sale1 = (i, suburb, on, price, address) => ({ id: 'MS' + i, suburb, sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 100 + i, land_m2: 500 + i, property_type: 'house', days_to_sell: 10 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
// Rbvale joined with Rbhill and Rbridge as one suburb (invented names); Othervale is in no group
const JOINED = [sale1(10, 'Rbhill', day(0), 501000, 'RB 1 Hill Road, Rbhill'), sale1(11, 'Rbhill', day(2), 502000, 'RB 2 Hill Road, Rbhill'), sale1(12, '\u00a0rbhill\t ', day(40), 503000, 'RB 3 Hill Road, Rbhill'),
  Object.assign(sale1(13, 'Rbhill', day(100), 504000, 'RB 4 Hill Road, Rbhill'), { property_type: '' }), sale1(14, 'Rbridge', day(150), 505000, 'RB 5 Ridge Road, Rbridge'), sale1(15, 'Rbridge', day(200), 506000, 'RB 6 Ridge Road, Rbridge'),
  sale1(16, 'Rbhill', day(250), 507000, 'RB 7 Hill Road, Rbhill'), sale1(17, 'Rbvale', day(300), 508000, 'RB 8 Vale Road, Rbvale'),
  sale1(18, 'Rbvale', FROM, 509000, 'RB-EDGE-IN, Rbvale'), sale1(19, 'Rbvale', before(FROM), 510000, 'RB-EDGE-OUT, Rbvale'), sale1(20, 'Rbhill', day(-1), 511000, 'RB-FUTURE, Rbhill'),
  sale1(21, 'Othervale', day(5), 512000, 'RB-NOT-JOINED, Othervale'),
  // homes only (040, Tim 30 November 2026): a lifestyle block and a section are never counted; a sale Tim left out is not either;
  // a blank type (RB 4 Hill Road above) counts as a home
  Object.assign(sale1(22, 'Rbvale', day(6), 1250000, 'RB-LIFESTYLE, Rbvale'), { property_type: 'Lifestyle' }), Object.assign(sale1(23, 'Rbhill', day(8), 210000, 'RB-SECTION, Rbhill'), { property_type: 'Residential section' }),
  Object.assign(sale1(24, 'Rbvale', day(9), 93000, 'RB-LEFT-OUT, Rbvale'), { left_out: true, left_out_by: 'agent-test@example.com', left_out_at: now })];
const AV = '11111111-aaaa-4aaa-8aaa-0000000000a1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000a1', C1 = '33333333-cccc-4ccc-8ccc-0000000000a1', C2 = '33333333-cccc-4ccc-8ccc-0000000000a2';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
const svg = c => `<svg xmlns="http://www.w3.org/2000/svg" width="900" height="600"><rect width="100%" height="100%" fill="${c}"/></svg>`;
const BLOBS = { [`appraisals/${AV}/comps/${C1}/p0.svg`]: svg('#b85c46'), [`appraisals/${AV}/comps/${C2}/p0.svg`]: svg('#6b8fa8') };
const fv = (id, key, value, source) => ({ id, property_id: P1, key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const pr = (key, vid) => ({ property_id: P1, key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: false });
const comp = (id, i, address, price, o) => Object.assign({ id, appraisal_id: AV, position: i + 1, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + i), listed_on: null,
  method: 'Private treaty', days_to_sell: 20, bedrooms: 3 + i, bathrooms: 1 + i, floor_m2: 120 + i * 30, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  private_note: 'TIM-ONLY ' + id, ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const sale = (i, suburb, month, dd, price, address, bed) => ({ id: 'MS' + i, suburb, sold_on: month + '-' + String(dd).padStart(2, '0'), price, address, bedrooms: bed, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i * 10, property_type: 'house', days_to_sell: 20 + i, source: 'reinz', source_ref: 'RB-' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false,
  pvideo: { provider: 'vimeo', id: '123456789', hash: 'abc123def0' },
  // single line breaks (parasNl, lw3-look 4920694) in the draft ad and the buyers text, (the ad ends with a call to action: the home advertisement never holds {{reach}}; it is drawn from the comparables' and the buyers' wording and a paragraph below)
  home: { on: true, ad: { ticked: true, title: 'RB ad title', body: 'RB-AD line one\nRB-AD line two. Contact Tim, today.\n\nRB-AD second para' } },
  buyers: { ticked: true, text: 'RB-BUY first line\nRB-BUY second line\n\nRB-BUY next para', tags: ['RB-TAG one'] } };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Seal Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000a1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council'), fv('F4', 'capital_value', '610000', 'council')],
  property_profile: [pr('pBath', 'F1'), pr('pLand', 'F2'), pr('capital_value', 'F4')],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Seal Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: 'RB-PRIVATE', fields: {}, sections: [] }],
  appraisal_comps: [comp(C1, 0, 'RB 12 Seal Road, Rbvale', 560000, { compare_text: 'RB-TICKED: a little smaller than yours. RB-CMP-REACH, {{reach}}.', compare_ticked: true, ad_text: 'RB-AD-COMP: a sunny home.\nRB-AD-COMP-REACH, {{reach}}.' }), comp(C2, 1, 'RB 30 Seal Road, Rbvale', 590000, { compare_text: 'RB-UNTICKED draft', compare_ticked: false })],
  appraisal_media: [{ id: 'M1', appraisal_id: AV, comp_id: C1, path: `appraisals/${AV}/comps/${C1}/p0.svg`, cover: true, position: 0, source: 'upload', created_at: now }, { id: 'M2', appraisal_id: AV, comp_id: C2, path: `appraisals/${AV}/comps/${C2}/p0.svg`, cover: true, position: 0, source: 'upload', created_at: now }],
  storage_objects: { [`appraisals/${AV}/comps/${C1}/p0.svg`]: { size: 900, mime: 'image/svg+xml', bucket: 'appraisal-media' }, [`appraisals/${AV}/comps/${C2}/p0.svg`]: { size: 900, mime: 'image/svg+xml', bucket: 'appraisal-media' },
    'profile/rb-me.png': { size: 70, mime: 'image/png', bucket: 'site-public' }, 'about/rb-tim.png': { size: 70, mime: 'image/png', bucket: 'site-public' } },
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: 'profile/rb-me.png',
    about: { tim: { heading: 'About RB Tim', body: 'RB about words.\n\nA second paragraph.', image_path: 'about/rb-tim.png' }, agency: { heading: '', body: 'RB agency words.', image_path: null } },
    channels: [{ key: 'call', on: false }, { key: 'text', on: true }, { key: 'email', on: true }, { key: 'form', on: true }, { key: 'whatsapp', on: false, value: '+64 27 000 2222' }, { key: 'telegram', on: true, value: 'rbtester' }], updated_at: now }],
  suburb_groups: [{ id: 'G1', name: 'RB one area', kind: 'never_mix', mode: 'one_suburb', suburbs: ['Rbridge\t', 'Rbvale', '\u00a0Rbhill'], note: '', created_at: now, updated_at: now }],
  market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  market_sales: JOINED.concat([sale(1, 'Rbvale', LM, 3, 548000, 'RB 2 Seal Road, Rbvale', 3), sale(2, 'Rbvale', LM, 9, 560000, 'RB 12 Seal Road, Rbvale', 3), sale(3, 'Rbvale', LM, 21, 612000, 'RB 9 Other Street, Rbvale', 4), sale(4, 'Othervale', LM, 5, 999000, 'RB-OTHER-SUBURB', 5)]) });

(async () => {
  const b = await chromium.launch();
  const mk = async w => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    await ctx.route(/youtube|vimeo|ytimg/, r => r.fulfill({ contentType: 'text/html', body: '<!doctype html><title>stand-in player</title>' }));
    await ctx.addInitScript(([bl, png]) => { window.__repoBlobs = window.__repoBlobs || {}; Object.entries(bl).forEach(([k, v]) => { window.__repoBlobs[k] = new Blob([v], { type: 'image/svg+xml' }); });
      const u = Uint8Array.from(atob(png), c => c.charCodeAt(0)); ['profile/rb-me.png', 'about/rb-tim.png'].forEach(k => { window.__repoBlobs[k] = new Blob([u], { type: 'image/png' }); }); }, [BLOBS, PNG]);
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_sealed_look_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // the appraisal as drawn, every image or file link replaced by its place (links are made fresh each time), ids left as they are
  // (the vendor's own "Build your own plan" link, added to their page after drawing, is left out of the comparison)
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const sha = t => crypto.createHash('sha256').update(t, 'utf8').digest('hex');

  // ── Tim writes it, and reads his live page ──
  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    // a line built round {{reach}} (how to reach Tim, as his switches allow), so the test sees the contact line it renders
    w.sections.push({ type: 'para', text: 'RB-REACH: any questions, {{reach}}.' });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  // the API's row limit, made small: the live page must still draw every sale (it reads them as one value, as the sealed copy is built)
  await p.evaluate(() => localStorage.setItem('mockRowCap', '5'));
  out.capped = await p.evaluate(async () => { const c = window.supabase.createClient(); const r = await c.from('market_sales').select('*'); return r.data.length; });
  expect(out.capped === 5, 'the mock enforces the row limit on a table read: ' + out.capped);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800); await shot(p, 'live');
  const live = await drawn(p);
  out.live = { length: live.length, yours: /Yours/.test(live), suburb: /Every home sold in Rbvale, Rbhill and Rbridge in the past year/.test(live), video: /apv-pvideo/.test(live), pyramid: /apv-pyr/.test(live), wording: /How buyers set the price\./.test(live) };
  expect(Object.values(out.live).every(Boolean) && /RB-TICKED: a little smaller than yours\./.test(live) && !/RB-UNTICKED draft/.test(live) && /RB 9 Other Street, Rbvale/.test(live) && /RB Tim/.test(live) && /027 000 1111/.test(live),
    'the live page draws the whole look (Yours, the joined suburbs\' past year with addresses, the video, the pyramid and wording, the ticked comparison, Tim\'s contact): ' + JSON.stringify(out.live));
  expect(!/RB-LIFESTYLE|RB-SECTION|RB-LEFT-OUT/.test(live), 'homes only, and never a sale Tim left out (040)');
  expect(!/RB-OTHER-SUBURB|RB-NOT-JOINED/.test(live), 'only the suburb\'s own sales, and its joined suburbs\'');
  // the past year: a sale exactly 12 months ago is in, a day older is out, a future-dated one is out; newest first, comparables marked
  out.liveRows = await p.evaluate(() => Array.from(document.querySelectorAll('#apvDoc .apv-suburb tbody tr')).map(r => r.children[1].textContent));
  out.liveTiles = await p.evaluate(() => Array.from(document.querySelectorAll('#apvDoc .apv-suburb .mk-tile')).map(t => t.querySelector('.k').textContent + '=' + t.querySelector('.s').textContent));
  out.liveLede = await p.evaluate(() => [document.querySelector('#apvDoc .apv-suburb .apv-lede').textContent, document.querySelector('#apvDoc .apv-suburb .apv-note').textContent]);
  const TO = new Date(today + 'T12:00:00Z').toLocaleDateString('en-NZ', { month: 'long', year: 'numeric', timeZone: 'UTC' });
  expect(out.liveRows.length === 12 && out.liveRows.includes('RB-EDGE-IN, Rbvale') && !out.liveRows.some(r => /RB-EDGE-OUT|RB-FUTURE/.test(r)) && out.liveRows[0] === 'RB 1 Hill Road, Rbhill' && out.liveRows[11] === 'RB-EDGE-IN, Rbvale'
    && out.liveRows.includes('RB 3 Hill Road, Rbhill') && out.liveRows.filter(r => /^Comparable \d/.test(r)).length === 1, 'the past year, newest first, past the row limit (tabs and non-breaking spaces in names matched): 12 months ago in, a day older out, a future date out, joined suburbs in, the comparable marked: ' + JSON.stringify(out.liveRows));
  expect(out.liveTiles.join('|') === 'Homes sold=Past 12 months|Median sale price=Past 12 months|Lowest to highest=Past 12 months|Median days to sell=Past 12 months'
    && out.liveLede[0] === 'Every home sold in Rbvale, Rbhill and Rbridge in the 12 months to ' + TO + ', not only the comparables above, so you can see the whole picture.'
    && out.liveLede[1] === 'Source: REINZ, home sales recorded for Rbvale, Rbhill and Rbridge in the 12 months to ' + TO + '.', 'the tiles, lede and source speak of the past year: ' + JSON.stringify([out.liveTiles, out.liveLede]));
  out.liveCut = await p.evaluate(() => ({ shown: Array.from(document.querySelectorAll('#apvDoc .apv-suburb tbody tr')).filter(r => r.offsetParent !== null).length, btn: (document.querySelector('#apvDoc [data-apv-suball]') || {}).textContent || '' }));
  expect(out.liveCut.shown === 10 && out.liveCut.btn === 'Show all 12 sales', 'on screen: the newest ten, then Show all: ' + JSON.stringify(out.liveCut));
  const plain = h => h.replace(/<[^>]+>/g, ''); out.reachLive = (/RB-REACH: any questions, ([^.]*)\./.exec(plain(live)) || [])[1];
  expect(out.reachLive === 'text me on 027 000 1111' && !/\{\{reach\}\}/.test(live), 'the contact line renders as the switches allow (Call off, Text on): ' + out.reachLive);
  out.compLive = { cmp: /RB-TICKED: a little smaller than yours\. RB-CMP-REACH, text me on (<span translate="no">)?027 000 1111(<\/span>)?\./.test(live), ad: /RB-AD-COMP: a sunny home\.<br>RB-AD-COMP-REACH, text me on (<span translate="no">)?027 000 1111(<\/span>)?\./.test(live) };
  expect(out.compLive.cmp && out.compLive.ad, 'the comparables\' own {{reach}} (how it compares, and the advertisement) draws as the switches allow: ' + JSON.stringify(out.compLive));
  out.breaksLive = { ad: /RB-AD line one<br>RB-AD line two\. Contact Tim, today\.<\/p><p>RB-AD second para<\/p>/.test(live), buyers: /RB-BUY first line<br>RB-BUY second line<\/p><p>RB-BUY next para<\/p>/.test(live) };
  expect(out.breaksLive.ad && out.breaksLive.buyers, 'single line breaks in the ad and buyers text draw as line breaks on the live page: ' + JSON.stringify(out.breaksLive));

  // ── Send ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  let d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  expect(!!S, 'sent and sealed');
  out.sealedKeys = S ? Object.keys(S.content).filter(k => ['subject', 'suburbSales', 'site'].includes(k)) : [];
  expect(S && S.content.subject && S.content.subject.bedrooms === 3 && S.content.subject.bathrooms === 2 && S.content.subject.land_m2 === 760 && !('cv' in S.content.subject), 'Yours sealed: bedrooms from the room calls, the chosen figures, no rating valuation unless shown: ' + JSON.stringify(S && S.content.subject));
  expect(S && S.content.suburbSales && S.content.suburbSales.from === FROM && S.content.suburbSales.to === today && S.content.suburbSales.area === 'Rbvale, Rbhill and Rbridge' && JSON.stringify(S.content.suburbSales.suburbs) === '["Rbvale","Rbhill","Rbridge"]' && S.content.suburbSales.rows.length === 12 && S.content.suburbSales.rows[0].address === 'RB 1 Hill Road, Rbhill' && S.content.suburbSales.rows.every(r => !('source_ref' in r) && !('id' in r) && !('property_type' in r)), 'the suburb\'s sales sealed: the past year, the joined suburbs, newest first, drawn fields only: ' + JSON.stringify(S && S.content.suburbSales && Object.assign({}, S.content.suburbSales, { rows: S.content.suburbSales.rows.length })));
  expect(S && S.content.site && S.content.site.phone === '027 000 1111' && S.content.site.photo === `appraisals/${AV}/site/profile-rb-me.png` && S.content.site.about.tim.image === `appraisals/${AV}/site/about-rb-tim.png`
    && JSON.stringify(S.content.site.channels) === JSON.stringify([{ key: 'text', value: '' }, { key: 'email', value: '' }, { key: 'form', value: '' }, { key: 'telegram', value: 'rbtester' }]) && !JSON.stringify(S.content.site).includes('+64 27 000 2222'),
    'Tim\'s About and contact sealed as they were, off staying off, with copies of his pictures: ' + JSON.stringify(S && S.content.site));
  expect(S && d.storage_objects[`appraisals/${AV}/site/profile-rb-me.png`] && S.files.some(f => f.path === `appraisals/${AV}/site/profile-rb-me.png`) && S.files.some(f => f.path === `appraisals/${AV}/site/about-rb-tim.png`), 'the picture copies are in the appraisal\'s own folder, and sealed');
  expect(S && S.content.sections.some(s => s.type === 'pvideo' && s.provider === 'vimeo' && s.id === '123456789' && s.hash === 'abc123def0') && S.content.sections.some(s => s.type === 'opinion' && /How buyers set the price\./.test(s.wording || '')), 'the video and the price wording sealed');
  const c1S = S && (S.content.comps || []).find(c => c.id === C1);
  expect(c1S && c1S.compare_text === 'RB-TICKED: a little smaller than yours. RB-CMP-REACH, {{reach}}.' && c1S.ad_text === 'RB-AD-COMP: a sunny home.\nRB-AD-COMP-REACH, {{reach}}.', 'the comparables\' wording sealed with {{reach}} as typed (drawn from the sealed contact): ' + JSON.stringify(c1S && [c1S.compare_text, c1S.ad_text]));
  const hmS = S && S.content.sections.find(s => s.type === 'home'), byS = S && S.content.sections.find(s => s.type === 'buyers');
  expect(hmS && hmS.ad && JSON.stringify(hmS.ad.paras) === JSON.stringify(['RB-AD line one\nRB-AD line two. Contact Tim, today.', 'RB-AD second para']) && byS && byS.text === 'RB-BUY first line\nRB-BUY second line\n\nRB-BUY next para',
    'the ad and buyers text sealed with their single line breaks, the ad ends with its call to action, no contact line in it: ' + JSON.stringify([hmS && hmS.ad, byS && byS.text]));
  expect(S && !JSON.stringify(S.content).includes('RB-UNTICKED') && !JSON.stringify(S.content).includes('TIM-ONLY') && !JSON.stringify(S.content).includes('RB-PRIVATE'), 'nothing Tim keeps to himself');

  // ── the sealed copy draws exactly as the live page did ──
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800); await shot(p, 'copy');
  const copy = await drawn(p);
  out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same, 'Tim\'s look at the sealed copy draws exactly as his live page did at Send');
  const chk = await p.evaluate(async id => { const c = window.supabase.createClient(); return (await c.rpc('agent_appraisal_seal_check', { p_snapshot: id })).data; }, S.id);
  const st = JSON.parse(chk.seal_text);
  expect(chk.ok && sha(chk.seal_text) === S.seal_sha256 && st.content.site && st.content.suburbSales && st.content.subject && st.files.some(f => /\/site\//.test(f.path)), 'the seal covers the look\'s fields and the picture copies');

  // ── the vendor's own page draws the same ──
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000); await shot(Y.p, 'vendor');
  const vend = await drawn(Y.p); out.vendorSame = vend === live;
  if (!out.vendorSame) { let i = 0; while (i < vend.length && vend[i] === live[i]) i++; out.vendorDiff = { at: i, live: live.slice(Math.max(0, i - 150), i + 250), vendor: vend.slice(Math.max(0, i - 150), i + 250) }; }
  expect(out.vendorSame, 'the vendor\'s page draws exactly the same');
  // the vendor's page: ten on screen, every row in print, and Show all opens the rest (no sideways scroll either way)
  const rowsShown = q => q.evaluate(() => Array.from(document.querySelectorAll('#apvDoc .apv-suburb tbody tr')).filter(r => r.offsetParent !== null).length);
  out.vendorCut = { screen: await rowsShown(Y.p) }; await Y.p.emulateMedia({ media: 'print' }); out.vendorCut.print = await rowsShown(Y.p); await Y.p.emulateMedia({ media: 'screen' });
  out.vendorCut.side = await Y.p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  await Y.p.click('#apvDoc [data-apv-suball]'); await wait(Y.p, 300); out.vendorCut.all = await rowsShown(Y.p); out.vendorCut.btnGone = !(await Y.p.$('#apvDoc [data-apv-suball]'));
  expect(out.vendorCut.screen === 10 && out.vendorCut.print === 12 && out.vendorCut.all === 12 && out.vendorCut.btnGone && !out.vendorCut.side, 'the vendor\'s page: ten on screen, all twelve in print, Show all opens the rest: ' + JSON.stringify(out.vendorCut));
  await Y.p.click('[data-about-open]'); await wait(Y.p, 600);
  out.vendorAbout = (await Y.p.textContent('#aboutDlg')).replace(/\s+/g, ' ');
  out.vendorChans = await Y.p.evaluate(() => [...document.querySelectorAll('#aboutDlg [data-ch]')].map(x => x.dataset.ch).join());
  expect(/RB Tim/.test(out.vendorAbout) && /About RB Tim/.test(out.vendorAbout) && out.vendorChans === 'text,email,telegram', 'the vendor\'s About overlay: as sealed, Call off staying off: ' + out.vendorChans);
  await Y.ctx.close();

  // ── later: Tim changes his picture, name and switches, a sale is added, the property's figures change, and the record is edited ──
  await edit(p, `const s = d.site_profile[0]; delete d.storage_objects[s.photo_path]; s.photo_path = 'profile/rb-new.png'; s.name = 'RB Renamed'; s.phone = '027 999 9999';
    s.about = { tim: { heading: 'RB new about', body: 'RB new words.', image_path: null } }; s.channels = [{ key: 'call', on: true }, { key: 'text', on: true }, { key: 'email', on: false }];
    d.market_sales.push({ id: 'MS9', suburb: 'Rbvale', sold_on: '${day(1)}', price: 700000, address: 'RB-LATER-SALE', bedrooms: 5, bathrooms: 3, source: 'reinz' });
    d.property_fact_values.push({ id: 'F9', property_id: '${P1}', key: 'pFloor', value: '333', source: 'tim' }); d.property_profile.push({ property_id: '${P1}', key: 'pFloor', value_id: 'F9', chosen_by: 'tim', chosen_at: '${now}' });
    d.appraisal_views[0].setup.pvideo = { provider: 'youtube', id: 'Rb_Later-12' }; d.appraisal_views[0].sections = d.appraisal_views[0].sections.filter(x => x.type !== 'pvideo');`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  const after = await drawn(p); out.afterSame = after === copy;
  out.reachAfter = (/RB-REACH: any questions, ([^.]*)\./.exec(plain(after)) || [])[1];
  expect(out.reachAfter === 'text me on 027 000 1111' && !/\{\{reach\}\}|027 999 9999|call or text/.test(after), 'the sealed contact line stays as it rendered at Send, not today\'s switches or phone: ' + out.reachAfter);
  expect(/RB-CMP-REACH, text me on (<span translate="no">)?027 000 1111/.test(after) && /RB-AD-COMP-REACH, text me on (<span translate="no">)?027 000 1111/.test(after), 'the comparables\' contact line in the sealed copy stays as at Send');
  expect(out.afterSame, 'after Tim\'s later changes the sealed copy draws exactly as before');
  await p.click('[data-about-open]'); await wait(p, 600);
  out.copyAbout = (await p.textContent('#aboutDlg')).replace(/\s+/g, ' ');
  expect(/RB Tim/.test(out.copyAbout) && !/RB Renamed|RB new about|027 999 9999/.test(out.copyAbout), 'its About overlay: as sealed, not today\'s: ' + out.copyAbout.slice(0, 200));
  const chk2 = await p.evaluate(async id => { const c = window.supabase.createClient(); return (await c.rpc('agent_appraisal_seal_check', { p_snapshot: id })).data; }, S.id);
  expect(chk2.ok && chk2.files_ok, 'and its seal still matches, every file as sealed');
  expect(!(await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth)), 'the copy: no sideways scroll at 390 px');
  await X.ctx.close();

  // ── every way to reach Tim off (Call, Text and Email): the live page drops only the sentence holding {{reach}} (a backstop), but Send
  // refuses while {{reach}} is in the wording (lw3-look 081a5d9's REACH_OFF), on the page and again in the database (a page loaded
  // before a switch went off can't get round it). With the token taken out it sends, sealed with no way to reach him; when Tim turns
  // the switches back on later, the sealed copy draws exactly as it did at Send and never shows the raw token.
  const OFF = SEED(); OFF.appraisal_comps[0].compare_text = 'RB-TICKED: a little smaller than yours.'; OFF.appraisal_comps[0].ad_text = '';
  OFF.site_profile[0].channels = [{ key: 'call', on: false }, { key: 'text', on: false }, { key: 'email', on: false }, { key: 'form', on: true }];
  const Z = await mk(390); const q = Z.p;
  await signIn(q, TIM, OFF);
  await q.goto(PB + 'appraisals'); await wait(q, 600);
  await q.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    w.sections.push({ type: 'para', text: 'RB-KEEP stays. Any questions, {{reach}}. RB-AFTER stays too.' });
    w.sections.push({ type: 'para', text: 'RB-GONE: any questions, {{reach}}.' });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await q.goto(PB + 'appraisals/' + AV); await wait(q, 1800);
  const liveTok = await drawn(q); const liveTokText = plain(liveTok).replace(/\s+/g, ' ');
  out.offLive = { keep: /RB-KEEP stays\. RB-AFTER stays too\./.test(liveTokText), gone: !/RB-GONE/.test(liveTokText), noQuestions: !/Any questions/.test(liveTokText), noToken: !/\{\{reach\}\}/.test(liveTok),
    adLine: /RB-AD line one<br>RB-AD line two\. Contact Tim, today\.<\/p><p>RB-AD second para<\/p>/.test(liveTok), buyers: /RB-BUY first line<br>RB-BUY second line<\/p>/.test(liveTok) };
  expect(Object.values(out.offLive).every(Boolean), 'all ways off: the live page drops only the sentence holding {{reach}} (and a paragraph that was only that sentence): ' + JSON.stringify(out.offLive));
  const REACH_OFF = await q.evaluate(() => window.APPR.REACH_OFF);
  await q.goto(PB + 'appraisals/' + AV + '/send'); await wait(q, 1500);
  await q.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await q.click('#apSendBtn'); await wait(q, 1500);
  out.offRefused = (await q.textContent('#apSendPage')).includes(REACH_OFF);
  out.offCalls = await q.evaluate(() => JSON.parse(localStorage.getItem('mockApCalls') || '[]').filter(c => c.name === 'agent_appraisal_send').length);
  d = await db(q);
  expect(REACH_OFF && out.offRefused && out.offCalls === 0 && !(d.appraisal_snapshots || []).length && d.appraisal_views[0].status !== 'sent', 'all ways off with {{reach}} in the wording: Send refuses on the page (the database not asked), in the set-up page\'s words, and nothing is sealed: ' + out.offCalls);
  // the database refuses too: the same call a page loaded before the switches went off would make
  const rpcOff = await q.evaluate(async ([id]) => { const c = window.supabase.createClient(); const r = await c.rpc('agent_appraisal_send', { p_id: id, p_recipients: ['rb-owner@example.com'], p_subject: 'RB', p_body: 'RB [the appraisal link]' }); return { err: r.error && r.error.message, data: !!r.data }; }, [AV]);
  d = await db(q);
  expect(rpcOff.err === REACH_OFF && !rpcOff.data && !(d.appraisal_snapshots || []).length, 'the database refuses {{reach}} with every way off, in the same words: ' + JSON.stringify(rpcOff));
  // small build 1: the advertisement never carries the contact line, so Send refuses a draft whose ticked advertisement holds {{reach}},
  // wherever Sections was not reopened; it does not block when the advertisement is unticked or the mockup is off
  const calls0 = await q.evaluate(() => JSON.parse(localStorage.getItem('mockApCalls') || '[]').filter(c => c.name === 'agent_appraisal_send').length);
  const sendAd = async () => { await q.goto(PB + 'appraisals/' + AV + '/send'); await wait(q, 1500);
    await q.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
    await q.click('#apSendBtn'); await wait(q, 1200);
    return { page: await q.textContent('#apSendPage'), link: await q.evaluate(() => { const a = document.querySelector('#apSendDone a[data-plink]'); return a ? a.dataset.plink : null; }),
      calls: await q.evaluate(() => JSON.parse(localStorage.getItem('mockApCalls') || '[]').filter(c => c.name === 'agent_appraisal_send').length) }; };
  const ADMSG = /The mockup advertisement holds your contact line \(\{\{reach\}\}\)\. The advertisement doesn't say how to reach you\. Open Sections, end it with a call to action such as "Contact \w+, today\.", save, then send\./;
  await edit(q, `d.appraisal_views[0].setup.home.ad.body += ' Ring {{reach}}'; d.appraisal_views[0].setup.home.ad.ticked = true; d.appraisal_views[0].setup.home.on = true;`);
  out.sendAdOn = await sendAd();
  expect(ADMSG.test(out.sendAdOn.page) && out.sendAdOn.link === 'appraisals/' + AV + '/sections' && out.sendAdOn.calls === calls0, 'Send refuses a ticked advertisement holding {{reach}}, in plain words with a way to Sections, and asks the database for nothing: ' + JSON.stringify(out.sendAdOn));
  await edit(q, `d.appraisal_views[0].setup.home.ad.ticked = false;`);
  out.sendAdUnticked = await sendAd(); expect(!ADMSG.test(out.sendAdUnticked.page), 'an unticked advertisement is not sent, so not blocked: ' + out.sendAdUnticked.page.slice(-200));
  await edit(q, `d.appraisal_views[0].setup.home.ad.ticked = true; d.appraisal_views[0].setup.home.on = false;`);
  out.sendAdOff = await sendAd(); expect(!ADMSG.test(out.sendAdOff.page), 'with the mockup off the advertisement is not sent, so not blocked');
  await edit(q, `d.appraisal_views[0].setup.home.on = true;`);
  out.sendAdOn2 = await sendAd();
  await q.evaluate(() => (document.getElementById('apSendPage').scrollIntoView(), 0)); await q.evaluate(() => { Array.from(document.querySelectorAll('body *')).forEach(e => { const c = getComputedStyle(e).position; if (c === 'sticky' || c === 'fixed') e.style.visibility = 'hidden'; }); const b = document.getElementById('apSendBtn'); window.scrollTo(0, b.getBoundingClientRect().top + window.scrollY - 420); });
  await wait(q, 300); await q.screenshot({ path: path.join(__dirname, 'out', 'send_refuses_390.png') });
  expect(ADMSG.test(out.sendAdOn2.page), 'ticked again with the mockup on: refused again');
  await edit(q, `d.appraisal_views[0].setup.home.ad.body = d.appraisal_views[0].setup.home.ad.body.replace(' Ring {{reach}}', '');`);
  // Tim takes {{reach}} out (the set-up's ad and his own lines); now it sends, sealed with no way to reach him
  await edit(q, `const r = d.appraisal_views[0]; Object.assign(r, JSON.parse(JSON.stringify({ setup: r.setup, sections: r.sections }).replace(/, \\{\\{reach\\}\\}/g, '')));`);
  await q.goto(PB + 'appraisals/' + AV); await wait(q, 1800);
  const liveOff = await drawn(q); const liveOffText = plain(liveOff).replace(/\s+/g, ' ');
  expect(/RB-KEEP stays\. Any questions\. RB-AFTER stays too\./.test(liveOffText) && /RB-GONE: any questions\./.test(liveOffText) && /RB-AD line one<br>RB-AD line two\. Contact Tim, today\.<\/p>/.test(liveOff) && !/\{\{reach\}\}/.test(liveOff),
    'the token taken out: the live page draws Tim\'s lines as written, line breaks kept');
  // a ticked "how it compares" is sealed too, so {{reach}} there is refused by the database as well; an unticked one is never sealed
  await edit(q, `d.appraisal_comps[0].compare_text = 'RB-TICKED: a little smaller than yours. Questions, {{reach}}.'; d.appraisal_comps[1].compare_text = 'RB-UNTICKED, {{reach}}.';`);
  // on the page first (the shown comparables' wording counts there too), without asking the database
  const callsBefore = await q.evaluate(() => JSON.parse(localStorage.getItem('mockApCalls') || '[]').filter(c => c.name === 'agent_appraisal_send').length);
  await q.goto(PB + 'appraisals/' + AV + '/send'); await wait(q, 1500);
  await q.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await q.click('#apSendBtn'); await wait(q, 1500);
  out.cmpPage = { refused: (await q.textContent('#apSendPage')).includes(REACH_OFF), calls: (await q.evaluate(() => JSON.parse(localStorage.getItem('mockApCalls') || '[]').filter(c => c.name === 'agent_appraisal_send').length)) - callsBefore };
  expect(out.cmpPage.refused && out.cmpPage.calls === 0, 'a ticked comparison with {{reach}} and every way off: the Send page refuses, without asking the database: ' + JSON.stringify(out.cmpPage));
  const rpcCmp = await q.evaluate(async ([id]) => { const c = window.supabase.createClient(); const r = await c.rpc('agent_appraisal_send', { p_id: id, p_recipients: ['rb-owner@example.com'], p_subject: 'RB', p_body: 'RB [the appraisal link]' }); return { err: r.error && r.error.message, data: !!r.data }; }, [AV]);
  expect(rpcCmp.err === REACH_OFF && !rpcCmp.data, 'the database refuses {{reach}} in a ticked comparison with every way off: ' + JSON.stringify(rpcCmp));
  await edit(q, `d.appraisal_comps[0].compare_text = 'RB-TICKED: a little smaller than yours.';`);
  await q.goto(PB + 'appraisals/' + AV + '/send'); await wait(q, 1500);
  await q.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await q.click('#apSendBtn'); await wait(q, 2500);
  d = await db(q); const S2 = (d.appraisal_snapshots || [])[0];
  expect(S2 && S2.content.site && !(S2.content.site.channels || []).some(c => ['call', 'text', 'email'].includes(c.key)) && !JSON.stringify(S2.content).includes('{{reach}}'), 'sent without the token, sealed with every way off: ' + JSON.stringify(S2 && S2.content.site && S2.content.site.channels));
  await q.goto(PB + 'appraisals/' + AV + '/copy'); await wait(q, 1800);
  const copyOff = await drawn(q); out.offSame = copyOff === liveOff;
  if (!out.offSame) { let i = 0; while (i < copyOff.length && copyOff[i] === liveOff[i]) i++; out.offDiff = { at: i, live: liveOff.slice(Math.max(0, i - 120), i + 200), copy: copyOff.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.offSame && !/\{\{reach\}\}/.test(copyOff), 'all ways off: the sealed copy draws exactly as the live page did at Send, with no raw token');
  await edit(q, `d.site_profile[0].channels = [{ key: 'call', on: true }, { key: 'text', on: true }, { key: 'email', on: true }];`);
  await q.goto(PB + 'appraisals/' + AV + '/copy'); await wait(q, 1800);
  const copyOff2 = await drawn(q); out.offAfterSame = copyOff2 === copyOff;
  expect(out.offAfterSame && !/call or text|027 000 1111|\{\{reach\}\}/.test(copyOff2), 'switches back on later: the sealed copy draws exactly as at Send, not today\'s switches');
  const Y2 = await mk(390); await signIn(Y2.p, OWNER, await db(q));
  await Y2.p.goto(OB + '?appraisal=' + AV); await wait(Y2.p, 2000);
  const vendOff = await drawn(Y2.p); out.offVendorSame = vendOff === copyOff;
  expect(out.offVendorSame && !/\{\{reach\}\}/.test(vendOff), 'the vendor\'s page: the same sealed copy, no raw token');
  await Y2.ctx.close(); await Z.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
