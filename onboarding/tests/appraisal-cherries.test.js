// The cherries edition of the price estimate graphic (Tim, 30 November 2026: "Can we make a cherries edition of the price estimate
// graphic?"; 12:31pm: "what i really want to convey, is that the cherry on top is found within the estimate range"), against the mock
// database with invented data and Tim's own photo (onboarding/assets/cherries.webp). The range bracket from just under the bottom of the top
// cherry (his lower figure; Tim, 3:01pm) to its top (his upper figure), the labels and the screen-reader text, one graphic
// per option, phone 390 px and wide 1280 px, light and dark, print, the coloured pyramid when the photo can't load, the live page and
// the sealed copy drawing alike, and the downloaded sealed file carrying the photo itself. Screenshots: tests/out/cherries_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), crypto = require('crypto');
const CHERRY_FILE = require('fs').readFileSync(require('path').join(__dirname, '..', 'assets', 'cherries.webp'));
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const { pairLayout, checkPair } = require('./cherry-pair-check.js');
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
  // single line breaks (parasNl, lw3-look 4920694) in the draft ad and the buyers text (the ad ends with a call to action: no {{reach}} in a home advertisement)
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
  const mk = async (w, scheme, noPhoto) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', acceptDownloads: true, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000); await require("./both-pages.js")(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    // Tim's cherries photo, served as the site serves it (or missing, for the fallback)
    await ctx.route(PK + '/onboarding/assets/cherries.webp', r => noPhoto ? r.fulfill({ status: 404, body: '' }) : r.fulfill({ contentType: 'image/webp', headers: { 'Access-Control-Allow-Origin': '*' }, body: CHERRY_FILE }));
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
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `cherries_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // the appraisal as drawn, every image or file link replaced by its place (links are made fresh each time), ids left as they are
  // (the vendor's own "Build your own plan" link, added to their page after drawing, is left out of the comparison)
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const sha = t => crypto.createHash('sha256').update(t, 'utf8').digest('hex');


  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  // what each cherries figure shows: which drawing, the bracket, the figures and labels (with their drawn size on screen)
  const cher = p => p.evaluate(() => Array.from(document.querySelectorAll('#apvDoc .apv-opinion .apv-cher')).map(f => {
    const svg = Array.from(f.querySelectorAll('.apv-cher-svg')).find(s => getComputedStyle(s).display !== 'none'), r = f.getBoundingClientRect();
    if (!svg || f.classList.contains('failed')) return { failed: f.classList.contains('failed'), fb: !!f.querySelector('.apv-cher-fb') && getComputedStyle(f.querySelector('.apv-cher-fb')).display !== 'none' };
    const k = svg.getBoundingClientRect().width / svg.viewBox.baseVal.width, img = svg.querySelector('image'), iy = +img.getAttribute('y');
    const br = svg.querySelector('.apv-cher-br'), m = /M[\d.]+ ([\d.]+) h18 V([\d.]+)/.exec(br.getAttribute('d'));
    const texts = Array.from(svg.querySelectorAll('text')).map(t => ({ t: t.textContent, y: +t.getAttribute('y'), cls: t.getAttribute('class') || '', px: Math.round(parseFloat(getComputedStyle(t).fontSize) * k * 10) / 10, fill: getComputedStyle(t).fill }));
    return { wide: svg.classList.contains('cv-w'), alt: svg.getAttribute('aria-label'), role: svg.getAttribute('role'), cap: (f.querySelector('.apv-pyr-cap') || {}).textContent || '', top: m ? +m[1] - iy : null, low: m ? +m[2] - iy : null,
      texts, smallest: Math.min(...texts.map(x => x.px)), left: Math.round(r.left), w: Math.round(r.width), right: Math.round(r.right), fb: getComputedStyle(f.querySelector('.apv-cher-fb')).display !== 'none', iy }; }));
  const ALT = 'Appraisal range $555,000 to $595,000. The cherry on top, set by competition between buyers, is within the range.';
  const check = (c, label) => {
    const T = t => c.texts.find(x => x.t === t), hi = c.texts.find(x => /apv-cher-hi/.test(x.cls)), lo = c.texts.find(x => /apv-cher-lo/.test(x.cls));
    expect(c.role === 'img' && c.alt === ALT, label + ': the screen-reader text: ' + c.alt);
    // in the photo's own pixels (his original less 220 rows): the top of the top cherry at 80 (300), just under its bottom at 200 (420)
    // (Tim, 30 November 2026, 3:01pm: "the base range goes under the bottom of the top cherry, and the to the top remains where it is")
    expect(c.top === 80 && c.low === 200, label + ': the bracket wraps the top cherry alone, from just under its bottom to its top: ' + JSON.stringify([c.top, c.low]));
    expect(hi && hi.t === '$595,000' && Math.abs(hi.y - c.iy - 80) <= 40 && lo && lo.t === '$555,000' && Math.abs(lo.y - c.iy - 200) <= 50, label + ': the figures at the top and the foot of the bracket: ' + JSON.stringify([hi, lo]));
    // the short bracket: the top label above its line, the bottom label below its line, "Appraisal range" between the figures
    const TL = T('Top of range'), BL = T('Got to be better than'), AR = T('Appraisal range');
    expect(TL && BL && AR && TL.y < c.iy + 80 && BL.y > lo.y && AR.y > hi.y && AR.y < lo.y, label + ': top label above, bottom label below, "Appraisal range" between: ' + JSON.stringify([TL && TL.y, hi && hi.y, AR && AR.y, lo && lo.y, BL && BL.y]));
    expect(!c.texts.some(x => /\$/.test(x.t) && x.y < c.iy + 80 - 1), label + ': the cherry on top carries no number of its own');
    const words = c.texts.map(x => x.t).join(' | ');
    expect(T('Top of range') && T('Got to be better than') && T('Appraisal range') && T('Cherry on top') && T('Widest base: the most buyers') && /within the range/.test(words) && /set by competition/.test(words) && !/my range/i.test(words), label + ': the labels, in Tim\'s words ("within the range", never "my range"): ' + words);
    expect(/apv-cher-a/.test(T('Cherry on top').cls), label + ': "Cherry on top" in the accent colour');
  };

  // ── Tim writes it ──
  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  let C = await cher(p); out.c390 = C;
  expect(C.length === 1 && !C[0].wide && !C[0].fb, 'phone: one cherries figure, the narrow drawing, no pyramid: ' + JSON.stringify(C.map(x => [x.wide, x.failed, x.fb])));
  if (C[0] && C[0].texts) { check(C[0], 'phone'); expect(C[0].smallest >= 12 && C[0].right <= 390, 'phone: every label at least 12 px on screen (smallest ' + C[0].smallest + '), inside the screen'); }
  out.pw = await p.evaluate(() => document.querySelector('#apvDoc .apv-pw').innerText.trim().slice(0, 120));
  expect(/^How buyers set the price\./.test(out.pw), 'Tim\'s price wording unchanged beside it');
  expect(!(await side(p)), 'phone: no sideways scroll at 390'); await p.locator('#apvDoc .apv-opinion').screenshot({ path: path.join(__dirname, 'out', 'cherries_390_light.png') });
  // print: the wide drawing, the photo printed, labels legible
  await p.emulateMedia({ media: 'print' }); C = await cher(p); out.print = C.map(x => [x.wide, x.smallest]);
  // (paper the width of a phone screen keeps the narrow drawing; a full page takes the wide one: both checked)
  expect(C.length === 1 && !C[0].fb && C[0].smallest >= 12, 'print at phone width: the photo printed, the labels legible (smallest ' + (C[0] && C[0].smallest) + ' px)');
  if (C[0] && C[0].texts) check(C[0], 'print');
  await p.pdf({ path: path.join(__dirname, 'out', 'cherries_print.pdf') }).catch(() => {});
  await p.emulateMedia({ media: 'screen' });
  // present view
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 1800);
  C = await cher(p); expect(C.length === 1 && C[0].texts && !C[0].fb, 'presenting: the cherries');
  await X.ctx.close();

  // ── wide, light and dark ──
  const D0 = await (async () => { X = await mk(390); p = X.p; await signIn(p, TIM, SEED()); await p.goto(PB + 'appraisals'); await wait(p, 600);
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
      const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
      Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
    const d = await db(p); await X.ctx.close(); return d; })();
  for (const scheme of ['light', 'dark']) {
    X = await mk(1280, scheme); p = X.p; await signIn(p, TIM, D0);
    await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
    C = await cher(p); out['c1280' + scheme] = C.map(x => [x.wide, x.smallest]);
    expect(C.length === 1 && C[0].wide && !C[0].fb, scheme + ', wide: the wide drawing');
    if (C[0] && C[0].texts) { check(C[0], 'wide ' + scheme); expect(C[0].smallest >= 13, 'wide ' + scheme + ': labels at least 13 px (smallest ' + C[0].smallest + ')'); }
    if (scheme === 'dark' && C[0] && C[0].texts) { const k = C[0].texts.find(x => x.t === 'Top of range'); expect(k && k.fill !== 'rgb(110, 106, 101)' && k.fill !== 'rgb(43, 42, 40)', 'dark: the labels follow the dark theme: ' + (k && k.fill)); }
    if (scheme === 'light') { await p.emulateMedia({ media: 'print' }); const P = await cher(p); out.print1280 = P.map(x => [x.wide, x.smallest]);
      expect(P.length === 1 && P[0].wide && !P[0].fb && P[0].smallest >= 12, 'print on a full page: the wide drawing, the photo printed, labels legible (smallest ' + (P[0] && P[0].smallest) + ' px)'); if (P[0] && P[0].texts) check(P[0], 'print, full page');
      await p.pdf({ path: path.join(__dirname, 'out', 'cherries_print_page.pdf') }).catch(() => {}); await p.emulateMedia({ media: 'screen' }); }
    expect(!(await side(p)), scheme + ', wide: no sideways scroll'); await p.locator('#apvDoc .apv-opinion').screenshot({ path: path.join(__dirname, 'out', 'cherries_1280_' + scheme + '.png') });
    await X.ctx.close();
  }
  X = await mk(390, 'dark'); p = X.p; await signIn(p, TIM, D0);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  C = await cher(p); expect(C.length === 1 && C[0].texts && C[0].smallest >= 12 && !(await side(p)), 'phone, dark: the cherries, readable, no sideways scroll');
  await p.locator('#apvDoc .apv-opinion').screenshot({ path: path.join(__dirname, 'out', 'cherries_390_dark.png') });
  await X.ctx.close();

  // ── two options: one each, labelled; stacked on a phone, side by side wide ──
  const D2 = JSON.parse(JSON.stringify(D0)); D2.appraisal_views[0].fields.ranges = [{ key: 'A', option: 'Current condition', involves: '', low: 540000, high: 580000 }, { key: 'B', option: 'With light preparation', involves: '', low: 575000, high: 620000 }];
  // (Tim, 1 December 2026: "the misalignment of the two piles because of the differing sizes is not visually appealing"): side by side,
  // the plates on one line and the headings on one row; the explainer and the base caption once for the pair; no words overlapping;
  // on a phone stacked, each with its heading. Light and dark, and the fallback pyramids on the same rule.
  for (const w of [390, 1280]) for (const scheme of ['light', 'dark']) {
    X = await mk(w, scheme); p = X.p; await signIn(p, TIM, D2);
    await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
    C = await cher(p); const tag = w + ' ' + scheme; out['two' + w + scheme] = C.map(x => ({ cap: x.cap, wide: x.wide, left: x.left, smallest: x.smallest, alt: x.alt }));
    // from look 6 (047) the first is the smaller "as it is" pile, and each caption carries its figures (appraisal-before-you-sell.test.js)
    expect(C.length === 2 && C[0].cap === 'Current condition $540,000 to $580,000' && C[1].cap === 'With light preparation $575,000 to $620,000' && C.every(x => !x.wide) && /\$540,000 to \$580,000/.test(C[0].alt) && /\$575,000 to \$620,000/.test(C[1].alt)
      && (w === 390 ? C[0].left === C[1].left : C[1].left > C[0].left + 100) && C.every(x => x.smallest >= 12), 'two options at ' + tag + ': one each, labelled, ' + (w === 390 ? 'stacked' : 'side by side') + ', readable: ' + JSON.stringify(out['two' + w + scheme]));
    // each keeps its own bracket round its top cherry, its figures beside it
    C.forEach((c, i) => { const hi = c.texts && c.texts.find(x => /apv-cher-hi/.test(x.cls)), lo = c.texts && c.texts.find(x => /apv-cher-lo/.test(x.cls)), k = i ? 1 : 0.7;
      expect(c.top === Math.round(80 * k) && c.low === Math.round(200 * k) && hi && lo && hi.t === (i ? '$620,000' : '$580,000') && lo.t === (i ? '$575,000' : '$540,000'), 'two options at ' + tag + ', pile ' + (i + 1) + ': its own bracket round its top cherry, its figures beside it: ' + JSON.stringify([c.top, c.low, hi && hi.t, lo && lo.t])); });
    const L = await pairLayout(p); out['pair' + w + scheme] = L && Object.assign({}, L, { overlaps: L.overlaps.length, spill: L.spill.length });
    checkPair(L, 'two options at ' + tag, w > 760, expect);
    if (scheme === 'dark') { const k = await p.evaluate(() => getComputedStyle(document.querySelector('#apvDoc .apv-cher-keyk')).color); expect(k === 'rgb(226, 182, 99)', 'dark: the explainer in the dark accent: ' + k); }
    expect(!(await side(p)), 'two options at ' + tag + ': no sideways scroll');
    await p.locator('#apvDoc .apv-opinion').screenshot({ path: path.join(__dirname, 'out', 'cherries_two_' + w + (scheme === 'light' ? '' : '_dark') + '.png') });
    await X.ctx.close();
  }
  // the fallback pyramids for a pair: the same layout
  X = await mk(1280, 'light', true); p = X.p; await signIn(p, TIM, D2);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  { const L = await pairLayout(p); out.pairFallback = L && Object.assign({}, L, { overlaps: L.overlaps.length, spill: L.spill.length });
    expect(await p.evaluate(() => document.querySelectorAll('#apvDoc .apv-cher.failed').length === 2), 'no photo, two options: both piles fall back to the pyramid');
    checkPair(L, 'two options, no photo, 1280', true, expect); }
  await X.ctx.close();

  // ── the photo can't load: the coloured pyramid, on the new rule ──
  X = await mk(390, 'light', true); p = X.p; await signIn(p, TIM, D0);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  C = await cher(p); out.fallback = C;
  const fbPyr = await p.evaluate(() => { const s = document.querySelector('#apvDoc .apv-cher .apv-pyr-svg'), br = s && /^M[\d.]+,([\d.]+) h8/.exec(s.querySelector('.apv-pyr-br').getAttribute('d')), red = s && s.querySelector('.apv-pyr-red').getAttribute('points').split(' ').map(pt => +pt.split(',')[1]);
    return s ? { alt: s.getAttribute('aria-label'), top: br && +br[1], tip: Math.min(...red), words: Array.from(s.querySelectorAll('text')).map(t => t.textContent).join(' | ') } : null; });
  expect(C.length === 1 && C[0].failed && C[0].fb && fbPyr && fbPyr.alt === ALT && fbPyr.top === fbPyr.tip && /within the range/.test(fbPyr.words) && !/my range/i.test(fbPyr.words), 'no photo: the coloured pyramid instead, its range to the tip of the red peak, the same words: ' + JSON.stringify(fbPyr));
  expect(!(await side(p)), 'the fallback: no sideways scroll at 390'); await p.locator('#apvDoc .apv-opinion').screenshot({ path: path.join(__dirname, 'out', 'cherries_fallback_390.png') });
  await X.ctx.close();

  // ── Send: the sealed copy and the vendor's page draw exactly as the live page; the downloaded file carries the photo ──
  X = await mk(390); p = X.p; await signIn(p, TIM, D0);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000); const live = await drawn(p);
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  const copy = await drawn(p); out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same && /apv-cher-img/.test(copy), 'the sealed copy draws the cherries exactly as the live page did');
  const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#apvSealDown')]); const file = fs.readFileSync(await dl.path(), 'utf8');
  out.fileHas = { embedded: (file.match(/<image class="apv-cher-img" href="data:image\/webp;base64,/g) || []).length, remote: /href="https:\/\/packages\.dunnerstunner\.co\.nz\/onboarding\/assets\/cherries\.webp"/.test(file), failed: / apv-cher failed/.test(file) };
  expect(out.fileHas.embedded === 2 && !out.fileHas.remote && !out.fileHas.failed, 'the downloaded sealed file carries the photo itself, so it stands alone: ' + JSON.stringify(out.fileHas));
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000);
  out.vendorSame = (await drawn(Y.p)) === live;
  expect(out.vendorSame, 'the vendor\'s page draws the cherries exactly the same');
  await Y.ctx.close(); await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
