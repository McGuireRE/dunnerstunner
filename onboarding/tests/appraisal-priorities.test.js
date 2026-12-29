// The closing panel and "Your priorities" (Tim, 1 December 2026, with his changes of 4:22pm; migration 050, look 8), against the mock
// database with invented data only.
// A. The panel: heading, blurb, both ranges named, three tiles (sale method, proposed start, marketing), the button, the sign-off; Tim's
//    words from the set-up and from a template; no fee, rate or commission figure anywhere.
// B. The editor (appraisal and template): title, opening line, thank-you; each question's wording, answer type, choices, tick, helper,
//    counts toward and on or off; add, remove, reorder, reset; "Preview as the seller" saves nothing; a template's set copied to a new
//    appraisal and later template edits not reaching it.
// C. The overlay on the vendor's page: one question at a time, "3 of 9", Back and Next, keyboard (Tab stays inside, Esc closes, focus goes
//    back), saved as they go, resumed; the preferred-agent question open text only; the same thank-you whatever they answer.
// D. Suggestions: drafted only from allowed sources, shown only once Tim ticks them, confirmed or changed by the vendor.
// E. Tim's card: answers with the wording they saw and when, the triangle with suggestions (driven by "counts toward") and his ticks, the
//    plain line, Needs you; a vendor can never read any of it. Sealed copies: look 8 draws as live; look 7 keeps its closing line.
// 390 px light and dark. Screenshots: tests/out/appraisal_pri_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '050_your_priorities.sql'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000b8', P1 = '22222222-bbbb-4bbb-8bbb-0000000000b8', PL1 = '66666666-aaaa-4aaa-8aaa-0000000000b8';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com', CO = 'rb-co@example.com';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin and Casey', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 8 Panel Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000b1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now },
    { id: '44444444-dddd-4ddd-8ddd-0000000000b2', property_id: P1, position: 2, legal_name: 'Casey Rbowner', pref_name: 'Casey', email: CO, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  prelistings: [{ id: PL1, address: 'RB 8 Panel Road, Rbvale', contact_name: 'Robin', contact_email: OWNER, status: 'appraisal', property_id: P1, answers: {}, appraisal: {}, plan: {}, created_at: now, updated_at: now }],
  qa_questions: [{ key: 'reason_selling', text: 'What has you thinking about selling?', kind: 'text', grp: 'goals', position: 40, vendor_visible: true, active: true },
    { key: 'client_heart', text: 'Client heart', kind: 'text', grp: 'first_visit', position: 250, vendor_visible: false, active: true },
    { key: 'tim_notes', text: 'Tim\'s notes', kind: 'text', grp: 'tim', position: 930, vendor_visible: false, active: true }],
  qa_answers: [{ id: 'QA1', question_key: 'reason_selling', property_id: P1, contact_id: null, value: 'RB we need to be closer to the grandchildren in Christchurch', source: 'questionnaire', source_ref: PL1, by_vendor: true, answered_at: now },
    { id: 'QA2', question_key: 'client_heart', property_id: P1, contact_id: null, value: 'RB-HEART private worry', source: 'first_visit', source_ref: null, by_vendor: false, answered_at: now },
    { id: 'QA3', question_key: 'tim_notes', property_id: P1, contact_id: null, value: 'RB-TIM-NOTE', source: 'tim', source_ref: null, by_vendor: false, answered_at: now },
    // the two owners share one contact record; the co-owner wrote this one
    { id: 'QA4', question_key: 'reason_selling', property_id: P1, contact_id: 'CT1', value: 'RB-CO-WORDS from the co-owner', source: 'appointment_confirmation', source_ref: null, by_vendor: true, recorded_by: CO, answered_at: now }],
  crm_contacts: [{ id: 'CT1', display_name: 'RB Robin and Casey' }], crm_contact_methods: [{ id: 'CM1', contact_id: 'CT1', kind: 'email', value_norm: OWNER }, { id: 'CM2', contact_id: 'CT1', kind: 'email', value_norm: CO }],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 8 Panel Road, Rbvale', prepared_for: 'Robin and Casey', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

(async () => {
  // ── the shared rules: the drawing's standard set is the one the database seeds and cleans to ──
  const W = {}; new Function('window', fs.readFileSync(path.join(__dirname, '..', 'src', 'qa-core.js'), 'utf8'))(W); const Q = W.QA;
  // 119 words one of the nine again: the function there, with that change made to it
  const m119 = fs.readFileSync(path.join(__dirname, '..', 'migrations', '119_sign_up_page.sql'), 'utf8'), re = /execute replace\(replace\(d, '(.*?)', '(.*?)'\), '(.*?)', '(.*?)'\);/.exec(m119);
  const stdSql = JSON.parse(/std constant jsonb := '(.*?)'::jsonb;/.exec(mig)[1].replace(/''/g, "'").replace(re[1], re[2]).replace(re[3], re[4]));
  { const old = Q.priSet({ qs: Q.STANDARD().map(q => q.key === 'pri_met_all' ? Object.assign({}, q, { text: re[1], choices: ['Yes', re[3]] }) : q) }), own = Q.priSet({ qs: old.qs.map(q => q.key === 'pri_met_all' ? Object.assign({}, q, { text: 'RB his own words' }) : q) });
    expect(JSON.stringify(Q.newer(old)) === JSON.stringify(Q.priSet({ qs: Q.STANDARD() })) && Q.newer(own).qs.some(q => q.text === 'RB his own words'), 'a draft holding the old question takes the new one; his own words stay'); }
  expect(JSON.stringify(stdSql) === JSON.stringify(Q.STANDARD()), 'the database\'s standard nine are qa-core\'s, word for word');
  expect(mig.includes(Q.DEFAULT_PREAMBLE.replace(/'/g, "''")) && mig.includes(Q.DEFAULT_THANKS) && !/commission precisely/.test(mig + fs.readFileSync(path.join(__dirname, '..', 'src', 'qa-core.js'), 'utf8')), 'the opening line and thank-you are the same; "work out the commission precisely" is gone everywhere');
  expect(!/commission/i.test(Q.DEFAULT_PREAMBLE) && !/fee/i.test(Q.DEFAULT_THANKS) && /well looked after/.test(Q.DEFAULT_PREAMBLE), 'the opening line promises nothing about commission; the thank-you nothing about fees: ' + Q.DEFAULT_PREAMBLE);
  // counts toward drives the triangle, whatever the questions are
  const custom = Q.priSet({ qs: [{ key: 'pri_c_money01', text: 'RB what figure?', type: 'text', counts: 'price' }, { key: 'pri_c_when0001', text: 'RB when?', type: 'choice', choices: ['Now', 'Later'], counts: 'time' }, { key: 'pri_c_why00001', text: 'RB why?', type: 'text', counts: 'motivation' }] });
  const tri = Q.triangle(custom, { pri_c_money01: { text: 'about $500,000' }, pri_c_when0001: { choice: 'Now' }, pri_c_why00001: { text: 'change of scene' } }, [{ low: 480000, high: 520000 }]);
  expect(tri.price.met === true && tri.time.met === true && tri.motivation.met === false && /weaker/.test(tri.motivation.why), 'counts toward drives the suggestions for Tim\'s own questions: ' + JSON.stringify(tri));
  const tri2 = Q.triangle(custom, { pri_c_money01: { text: '$650k' }, pri_c_when0001: { choice: 'Later' } }, [{ low: 480000, high: 520000 }]);
  expect(tri2.price.met === false && tri2.time.met === false && tri2.motivation.met === null, 'above the range, a later choice, nothing on motivation: ' + JSON.stringify(tri2));
  expect(Q.priSet({ qs: [{ key: 'pri_preferred', text: 'Who?', type: 'choice', choices: ['RB Agency A', 'RB Agency B'] }] }).qs[0].type === 'text', 'the preferred-agent question is always open text');

  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message + ' @ ' + String(e.stack || '').split('\n').slice(1, 3).join(' | ')));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.length, email: em } })); }, [seed || null, email, TIM]); };
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('.qa-box, #apvBuild, #bn-apvBuild, .apv-doc-opened').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = true; x.setAttribute('disabled', ''); if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const click = (p, sel) => p.evaluate(s => document.querySelector(s).click(), sel);
  const panel = p => p.evaluate(() => { const c = document.querySelector('#apvDoc .apv-cp'); if (!c) return null;
    return { order: [...c.children].map(x => x.tagName.toLowerCase() + '.' + (x.className || '')), heading: c.querySelector('h2').textContent, blurb: [...c.querySelectorAll('.apv-cp-blurb')].map(x => x.textContent).join('\n\n'),
      ranges: [...c.querySelectorAll('.apv-cp-r')].map(x => x.textContent), tiles: [...c.querySelectorAll('.apv-cp-tile')].map(x => x.textContent), button: c.querySelector('.apv-cp-btn').textContent, sign: c.querySelector('.apv-cp-sign').textContent,
      last: !c.nextElementSibling, text: c.textContent }; });
  const ov = p => p.evaluate(() => { const o = document.querySelector('.qa-ov'); if (!o || o.hidden) return null; return { title: o.querySelector('.qa-title').textContent, at: (o.querySelector('.qa-at') || {}).textContent || '', q: (o.querySelector('.qa-q') || {}).textContent || '',
    pre: (o.querySelector('.qa-pre') || {}).textContent || '', thanks: (o.querySelector('.qa-thanks') || {}).textContent || '', chips: [...o.querySelectorAll('.qa-chip')].map(x => x.textContent), sug: (o.querySelector('.qa-sug') || {}).textContent || '',
    preview: !!o.querySelector('.qa-preview'), focusIn: o.contains(document.activeElement) }; });
  const qa = (p, k) => p.evaluate(k => document.querySelector(`.qa-ov [data-qa="${k}"]`).click(), k);

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  // ── B. the editor on the appraisal's set-up ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500);
  out.setupDefaults = await p.evaluate(() => ({ heading: document.querySelector('#apsCloseHeading').value, button: document.querySelector('#apsCloseButton').value, sign: document.querySelector('#apsCloseSignoff').value,
    blurb: document.querySelector('#apsCloseBlurb').value, title: document.querySelector('#apsPriTitle').value, pre: document.querySelector('#apsPriPre').value, thanks: document.querySelector('#apsPriThanks').value,
    qs: [...document.querySelectorAll('#apsPriList .aps-pri')].map(x => x.dataset.priKey) }));
  const S0 = out.setupDefaults;
  expect(S0.heading === 'When you\'re ready, so is Tim' && S0.button === 'Let\'s talk about next steps' && S0.sign === 'Looking forward to working with you' && S0.blurb === "You're welcome to ask about my fee. Once you're ready to choose an agent, we'll sit down with everyone who's deciding, go through it properly and settle it that day, in writing. You're welcome to get legal advice first.",
    'the panel\'s standard words: ' + JSON.stringify([S0.heading, S0.button, S0.sign]));
  expect(S0.title === 'Your priorities' && S0.pre === Q.DEFAULT_PREAMBLE && S0.thanks === Q.DEFAULT_THANKS && S0.qs.length === 9, 'the standard set in the editor');
  expect(await p.evaluate(() => document.querySelector('#apsPriT8').disabled && /never offer names of agents/.test(document.querySelector('[data-pri-i="8"]').textContent)), 'the preferred-agent question is locked to open text, with the reason');
  expect(await p.evaluate(() => [...document.querySelectorAll('[data-pri-choices]:not([hidden]) .aps-pri-note')].length >= 1 && document.querySelector('[data-pri-choices]:not([hidden]) .aps-pri-note').textContent === 'Keep anything about other agents as open text.'), 'the reminder beside tap choices');
  // the counts toward pre-set: 1 Motivation, 2 Time, 3 Price, 6 Time, the rest None
  expect(JSON.stringify(await p.evaluate(() => [...Array(9).keys()].map(i => document.querySelector('#apsPriN' + i).value))) === JSON.stringify(['motivation', 'time', 'price', 'none', 'none', 'time', 'none', 'none', 'none']), 'counts toward pre-set on the standard nine');
  // reset first (after a change), then edit, add, remove, reorder, switch off
  await p.fill('#apsPriQ0', 'RB changed then reset'); await click(p, '#apsPriReset'); await wait(p, 150);
  expect(await p.evaluate(() => document.querySelector('#apsPriQ0').value) === 'What\'s prompting the move?', 'reset brings back the standard questions');
  await p.fill('#apsPriTitle', 'RB Your priorities'); await p.fill('#apsPriThanks', 'RB Thank you. Tim will be in touch shortly to talk through the next step.');
  await p.fill('#apsPriQ0', 'RB What\'s prompting the move?');
  await click(p, '#apsPriAdd'); await wait(p, 150);
  await p.fill('#apsPriQ9', 'RB How did you find this appraisal?'); await p.selectOption('#apsPriT9', 'choice'); await wait(p, 100);
  await p.fill('#apsPriC9', 'RB Clear\nRB Too long'); await p.fill('#apsPriH9', 'RB a helper line'); await p.selectOption('#apsPriN9', 'none');
  await click(p, '[data-aps-pri-up="9"]'); await wait(p, 150);   // it moves above the preferred-agent question
  await click(p, '[data-aps-pri-rm="4"]'); await wait(p, 150);   // "other properties" goes
  await p.evaluate(() => { const c = document.querySelector('#apsPriOn5'); if (c.checked) c.click(); });   // "met everyone" switched off (it is 6th now)
  out.editor = await p.evaluate(() => [...document.querySelectorAll('#apsPriList .aps-pri')].map((x, i) => x.dataset.priKey + (document.querySelector('#apsPriOn' + i).checked ? '' : ':off')));
  const addedKey = out.editor[7];
  expect(out.editor.join(',') === `pri_prompt,pri_date,pri_price,pri_most_or_sooner,pri_ready,pri_met_all:off,pri_deciders,${addedKey},pri_preferred` && /^pri_c_[a-z0-9]{6,12}$/.test(addedKey), 'edited, added, removed, reordered and switched off: ' + out.editor.join(','));
  // preview as the seller saves nothing
  await p.evaluate(() => document.querySelector('#apsPriPreview').click()); await wait(p, 400);
  out.preview = await ov(p);
  expect(out.preview && out.preview.preview && out.preview.title === 'RB Your priorities', 'the preview opens the overlay as the seller sees it: ' + JSON.stringify(out.preview));
  await qa(p, 'start'); await wait(p, 150); await p.fill('#qaText', 'RB preview typing'); await qa(p, 'next'); await wait(p, 300);
  out.previewAt = (await ov(p)).at;
  await p.keyboard.press('Escape'); await wait(p, 200);
  let d = await db(p);
  expect(out.previewAt === '2 of 8' && !(d.appraisal_priorities || []).length && !(d.qa_answers || []).some(a => a.source === 'appraisal_priorities') && !JSON.parse(await p.evaluate(() => localStorage.getItem('mockPriCalls') || '[]')).length, 'the preview moves on but saves nothing (8 questions on show): ' + out.previewAt);
  // the panel's words and start date
  await p.fill('#apsCloseSignoff', 'RB Looking forward to working with you'); await p.fill('#apsStart', '2027-02-15');
  await p.fill('#apsCloseBlurb', S0.blurb.replace('the fee can wait.', 'the fee can wait, 2%.'));
  await p.fill('#apsLo0', '520000'); await p.fill('#apsHi0', '560000');
  await click(p, '#apsAddPart'); await wait(p, 150); await p.fill('#apsLo1', '565000'); await p.fill('#apsHi1', '610000');
  await click(p, '#apsSave'); await wait(p, 800);
  out.figure = await p.evaluate(() => document.body.innerText.includes('never a figure'));
  expect(out.figure, 'a figure in the blurb is refused');
  await p.fill('#apsCloseBlurb', S0.blurb); await click(p, '#apsSave'); await wait(p, 1500);
  d = await db(p); let R = d.appraisal_views[0];
  out.saved = { closer: R.setup.closer, start: R.setup.startDate, qs: R.setup.priorities.qs.map(q => q.key + ':' + q.counts + (q.off ? ':off' : '')), last: R.sections[R.sections.length - 1] };
  expect(R.setup.closer.signoff === 'RB Looking forward to working with you' && R.setup.startDate === '2027-02-15' && R.setup.priorities.title === 'RB Your priorities' && R.setup.priorities.qs.length === 9
    && R.setup.priorities.qs[7].choices.join('|') === 'RB Clear|RB Too long' && R.setup.priorities.qs[7].help === 'RB a helper line' && R.setup.priorities.qs[5].off === true, 'saved with the set-up: ' + JSON.stringify(out.saved.qs));
  expect(out.saved.last.type === 'closer' && out.saved.last.start === '2027-02-15' && out.saved.last.signoff === 'RB Looking forward to working with you' && !('priorities' in out.saved.last), 'the panel written last with its start; the questions never written into the sections');
  await p.locator('#apsPri').screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_editor_390_light.png') });
  expect(!(await side(p)), 'the set-up screen at 390 px: no sideways scroll');

  // ── A. the panel, live ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2000);
  const live = await drawn(p);
  out.panel = await panel(p);
  const P = out.panel;
  expect(P && P.order.join(',') === 'h2.,p.apv-cp-blurb,div.apv-cp-range,ul.apv-cp-tiles,p.apv-cp-act no-print,p.apv-cp-sign', 'the order: heading, blurb, range, tiles, button, sign-off: ' + JSON.stringify(P && P.order));
  expect(P && P.heading === 'When you\'re ready, so is Tim' && P.button === 'Request a fee discussion' && P.sign === 'RB Looking forward to working with you' && P.blurb === S0.blurb, 'Tim\'s words, the standard ones where he left them');
  expect(P && P.ranges.join('|') === 'As it is$520,000 to $560,000|With the work done$565,000 to $610,000', 'both ranges, named: ' + JSON.stringify(P && P.ranges));
  expect(P && P.tiles.length === 3 && /^Sale method/.test(P.tiles[0]) && P.tiles[1] === 'Proposed start15 February 2027' && /^Marketing expenses\$[\d,]+.*incl\. GST$/.test(P.tiles[2]), 'three tiles from the records: ' + JSON.stringify(P && P.tiles));
  expect(P && P.last, 'the panel ends the appraisal');
  // every sentence on the page that names a fee, a rate or commission holds no figure (the buyer-visit graph's percentages are not fees)
  out.feeFig = await p.evaluate(() => { const D = document.querySelector('#apvDoc'), t = D.innerText.replace(/Ways to pay[\s\S]*?recommends them on merit\./, '');   // 118: what paying through List Now costs isn't Tim's fee
    const sents = [...D.querySelectorAll('p, li, h2, h3, td, th, dd, figcaption')].map(x => x.closest('.apv-pay') ? '' : x.textContent.replace(/\s+/g, ' ')).filter(x => /\b(fees?|commissions?|rates? of)\b/i.test(x));
    return { sents: sents.length, figure: sents.filter(x => /[0-9$%]|per ?cent/i.test(x)), commission: /commission/i.test(t) }; });
  expect(out.feeFig.sents >= 1 && !out.feeFig.figure.length && !out.feeFig.commission, 'no fee, rate or commission figure anywhere on the page: ' + JSON.stringify(out.feeFig));
  out.chips = await p.evaluate(() => [...document.querySelectorAll('.apv-jump .apv-chip')].map(x => x.textContent));
  expect(out.chips.slice(-2).join() === 'Next step,Documents', 'a jump chip: ' + out.chips.join('|'));
  expect(!(await side(p)), '390 light: no sideways scroll');
  await p.locator('#apvDoc .apv-cp').screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_panel_390_light.png') });
  // 098: on Tim's own page the button opens Your campaign for the property (the set-up keeps the preview of the questions)
  await click(p, '#apvDoc [data-pri-open]'); await wait(p, 300); expect(/four quick questions/.test(await p.evaluate(() => document.querySelector('#apvPage').textContent)), 'since 119 the button there says what sellers get');
  await click(p, '#apOwnPlan'); await wait(p, 1500);
  expect(new URL(p.url()).pathname.endsWith('properties/' + P1 + '/campaign') && await p.evaluate(() => !!document.querySelector('#cpPage')), 'on Tim\'s page the button under it opens Your campaign: ' + p.url());

  // ── B. a template: Tim's words and questions, copied to a new appraisal; later edits never reach it ──
  await p.goto(PB + 'appraisals/templates'); await wait(p, 1500);
  d = await db(p); const t0 = d.appraisal_templates[0];
  await p.goto(PB + 'appraisals/templates/' + t0.id); await wait(p, 1800);
  expect(await p.evaluate(() => !!document.querySelector('#apsPri') && !!document.querySelector('#apsCloseHeading') && !document.querySelector('#apsStart')), 'a template has the same editors (no start date: that belongs to one appraisal)');
  await p.fill('#apsCloseHeading', 'RB-TPL When you\'re ready'); await p.fill('#apsPriQ0', 'RB-TPL What\'s prompting it?');
  await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); let t1 = d.appraisal_templates.find(t => t.id === t0.id);
  expect(t1.setup.closer.heading === 'RB-TPL When you\'re ready' && t1.setup.priorities.qs[0].text === 'RB-TPL What\'s prompting it?', 'the template keeps its panel words and questions');
  out.made = await p.evaluate(async ([tid, pid]) => { const sb = window.supabase.createClient('x', 'y'); const r = await sb.rpc('agent_appraisal_create', { p_property: pid, p_address: null, p_kind: 'standard', p_different: true, p_template: tid }); return r.data; }, [t0.id, P1]);
  d = await db(p); const nA = d.appraisal_views.find(v => v.id === (out.made && out.made.appraisal_id));
  expect(nA && nA.setup.priorities && nA.setup.priorities.qs[0].text === 'RB-TPL What\'s prompting it?' && nA.setup.closer.heading === 'RB-TPL When you\'re ready', 'a new appraisal copies the template\'s set and words');
  await p.goto(PB + 'appraisals/templates/' + t0.id); await wait(p, 1800);
  await p.fill('#apsPriQ0', 'RB-TPL changed later'); await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p);
  expect(d.appraisal_views.find(v => v.id === nA.id).setup.priorities.qs[0].text === 'RB-TPL What\'s prompting it?', 'a later template edit never changes an appraisal already started');

  // ── D. suggestions: drafted only from allowed sources, shown only once ticked ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await click(p, '#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  expect(S && S.content.look >= 8 && S.content.sections.some(s => s.type === 'closer' && s.start === '2027-02-15') && !JSON.stringify(S.content).includes('RB What\'s prompting') && !JSON.stringify(S.content).includes('feePreamble'), 'sealed (look 8 from 050, 9 from 051) with the panel; the questions are not part of the sealed copy');
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  out.same = (await drawn(p)) === live;
  expect(out.same, 'the copy sealed now draws exactly as the live page did');
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  await click(p, '#apPriSuggest'); await wait(p, 1500);
  out.priAi = JSON.parse(await p.evaluate(() => localStorage.getItem('mockPriAi') || '[]'));
  const sentText = JSON.stringify(out.priAi);
  expect(/grandchildren/.test(sentText) && !/RB-HEART|RB-TIM-NOTE/.test(sentText), 'the AI is given only what they told Tim in writing: ' + sentText.slice(0, 300));
  const forOwner = JSON.stringify((out.priAi.find(x => x.email === OWNER) || {}).sources || []), forCo = JSON.stringify((out.priAi.find(x => x.email === CO) || {}).sources || []);
  expect(!/RB-CO-WORDS/.test(forOwner) && /RB-CO-WORDS/.test(forCo) && !/grandchildren/.test(forCo), 'per person, never per shared contact: the co-owner\'s words never feed the owner\'s suggestions (nor the other way)');
  d = await db(p);
  const rowO = (d.appraisal_priorities || []).find(r => r.email === OWNER);
  expect(rowO && rowO.suggestions.pri_prompt && rowO.suggestions.pri_prompt.shown === false && rowO.suggestions.pri_prompt.sources[0].kind === 'questionnaire' && (d.ai_calls || []).some(c => c.purpose === 'appraisal priorities prefill'), 'a suggestion with its source, unticked, the call logged');
  // from here the copy they have is one sealed before the question boxes (098, look 13): its own button, and the questions one at a time
  await edit(p, `const c = d.appraisal_snapshots[0].content; c.look = 12; delete c.sections.find(s => s.type === 'closer').button;`);
  // a vendor before Tim ticks: no suggestion
  const V = await mk(390); await signIn(V.p, OWNER, await db(p));
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  expect(!!(await panel(V.p)), 'the vendor\'s sealed copy has the panel');
  await V.p.locator('#apvDoc .apv-cp').scrollIntoViewIfNeeded();
  await V.p.click('#apvDoc [data-pri-open]'); await wait(V.p, 600);
  let o = await ov(V.p);
  expect(o && !o.preview && o.title === 'RB Your priorities' && o.pre === Q.DEFAULT_PREAMBLE && o.focusIn, 'the vendor sees the title and opening line, focus inside: ' + JSON.stringify(o));
  await qa(V.p, 'start'); await wait(V.p, 300); o = await ov(V.p);
  expect(o.at === '1 of 8' && o.q === 'RB What\'s prompting the move?' && !o.sug, 'one question at a time, "1 of 8"; an unticked suggestion never shows: ' + JSON.stringify(o));
  // a confirmation with no suggestion behind it is refused
  out.badConfirm = await V.p.evaluate(async () => { const sid = JSON.parse(localStorage.getItem('mockdb')).appraisal_snapshots[0].id; const r = await window.supabase.createClient('x', 'y').rpc('vendor_priorities_save', { p_snapshot: sid, p_key: 'pri_ready', p_value: { choice: 'Yes', confirmed: true } }); return r.error ? r.error.message : 'saved'; });
  expect(/no suggestion to confirm/.test(out.badConfirm), 'a confirmation with no suggestion is refused: ' + out.badConfirm);
  // keyboard: Tab stays inside; Esc closes and focus goes back to the button
  for (let i = 0; i < 8; i++) await V.p.keyboard.press('Tab');
  expect((await ov(V.p)).focusIn, 'Tab stays inside the overlay');
  await V.p.keyboard.press('Escape'); await wait(V.p, 200);
  out.afterEsc = await V.p.evaluate(() => ({ closed: document.querySelector('.qa-ov').hidden, back: document.activeElement && document.activeElement.matches('[data-pri-open]') }));
  expect(out.afterEsc.closed && out.afterEsc.back, 'Esc closes and focus goes back to the button: ' + JSON.stringify(out.afterEsc));
  // Tim ticks the suggestion to show
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  await p.evaluate(e => { const r = [...document.querySelectorAll('[data-pri-row]')].find(x => /Robin/.test(x.textContent)) || document; r.querySelector('[data-pri-show="pri_prompt"]').click(); }, OWNER); await wait(p, 600);
  // ── C. the vendor answers ── (their device reads the database as it is now)
  await signIn(V.p, OWNER, await db(p)); await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  await V.p.click('#apvDoc [data-pri-open]'); await wait(V.p, 600); await qa(V.p, 'start'); await wait(V.p, 300);
  o = await ov(V.p);
  expect(/^From what you've told Tim so far:/.test(o.sug) && /grandchildren/.test(o.sug) && /Is that still right\?/.test(o.sug), 'a ticked suggestion shows as "From what you\'ve told Tim so far: ... Is that still right?": ' + o.sug);
  await V.p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_suggestion_390_light.png') });
  await qa(V.p, 'yes'); await wait(V.p, 400);
  o = await ov(V.p);
  expect(o.at === '2 of 8', 'confirmed, and on to the next: ' + o.at);
  await V.p.fill('#qaDate', '2027-03-01'); await V.p.fill('#qaText', 'RB settlement on our new place, and we lose it if we miss it'); await qa(V.p, 'next'); await wait(V.p, 400);
  await V.p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_question_390_light.png') });
  await V.p.evaluate(() => document.querySelector('#qaTick').click()); await qa(V.p, 'next'); await wait(V.p, 400);
  o = await ov(V.p); expect(o.at === '4 of 8' && o.chips.length === 3, 'tap choices on question 4: ' + JSON.stringify(o.chips));
  await qa(V.p, 'back'); await wait(V.p, 300); o = await ov(V.p);
  expect(o.at === '3 of 8' && await V.p.evaluate(() => document.querySelector('#qaTick').checked), 'Back keeps what they chose');
  await qa(V.p, 'next'); await wait(V.p, 300);
  await V.p.evaluate(() => document.querySelector('.qa-chip').click()); await qa(V.p, 'next'); await wait(V.p, 300);
  await V.p.evaluate(() => [...document.querySelectorAll('.qa-chip')].find(x => x.textContent === 'Yes').click()); await qa(V.p, 'next'); await wait(V.p, 300);
  // half-finished: close, then come back to where they were
  await V.p.keyboard.press('Escape'); await wait(V.p, 200);
  let dv = await db(V.p);
  out.saves = JSON.parse(await V.p.evaluate(() => localStorage.getItem('mockPriCalls') || '[]')).filter(c => c.name === 'vendor_priorities_save').map(c => c.a.p_key);
  expect(out.saves.join(',') === 'pri_prompt,pri_date,pri_price,pri_most_or_sooner,pri_ready', 'saved as they go: ' + out.saves.join(','));
  await V.p.click('#apvDoc [data-pri-open]'); await wait(V.p, 600);
  o = await ov(V.p); expect(/Carry on/.test(await V.p.evaluate(() => document.querySelector('[data-qa="start"]').textContent)), 'coming back offers Carry on');
  await qa(V.p, 'start'); await wait(V.p, 300); o = await ov(V.p);
  expect(o.at === '6 of 8' && o.q === 'Is anyone else part of deciding who to list with?', 'resumed at the first unanswered question: ' + JSON.stringify([o.at, o.q]));
  await V.p.evaluate(() => [...document.querySelectorAll('.qa-chip')].find(x => x.textContent === 'No').click()); await qa(V.p, 'next'); await wait(V.p, 300);
  o = await ov(V.p); expect(o.q === 'RB How did you find this appraisal?' && o.chips.join('|') === 'RB Clear|RB Too long', 'Tim\'s own question with its choices');
  await qa(V.p, 'next'); await wait(V.p, 300);
  o = await ov(V.p);
  expect(o.q === 'If every agent charged the same, who would you most like to work with?' && o.chips.length === 0 && await V.p.evaluate(() => !document.querySelector('.qa-ov select, .qa-ov [role="radiogroup"]')), 'the preferred-agent question is open text only, no presets');
  await V.p.fill('#qaText', 'RB someone we trust'); await qa(V.p, 'next'); await wait(V.p, 500);
  o = await ov(V.p);
  out.thanks1 = o.thanks;
  expect(o.thanks === 'RB Thank you. Tim will be in touch shortly to talk through the next step.' && !/score|triangle|qualif|fee/i.test(await V.p.evaluate(() => document.querySelector('.qa-ov').textContent)), 'the thank-you, with no score, triangle or sign of qualifying: ' + o.thanks);
  await V.p.screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_thanks_390_light.png') });
  expect(!(await side(V.p)), 'the vendor\'s page at 390: no sideways scroll');
  dv = await db(V.p);
  const ansO = (dv.qa_answers || []).filter(a => a.source === 'appraisal_priorities');
  expect(ansO.length === 7 && ansO.find(a => a.question_key === 'pri_prompt').value.confirmed === true && ansO.find(a => a.question_key === 'pri_prompt').value.q === 'RB What\'s prompting the move?', 'answers in the question bank, with the wording they saw, the suggestion confirmed');
  expect((dv.appraisal_priorities || []).find(r => r.email === OWNER).finished_at, 'finished recorded');
  // a vendor can't read Tim's rows
  out.vRead = await V.p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); const a = await sb.from('appraisal_priorities').select('*'); const b = await sb.from('qa_answers').select('*'); const r = await sb.rpc('vendor_priorities_read', { p_snapshot: JSON.parse(localStorage.getItem('mockdb')).appraisal_snapshots[0].id });
    return { rows: (a.data || []).length, bank: (b.data || []).length, read: JSON.stringify(r.data || {}) }; });
  expect(out.vRead.rows === 0 && out.vRead.bank === 0 && !/corners|sources|counts|motivation|shown|triangle/.test(out.vRead.read), 'a vendor never reads the triangle, the ticks or the suggestions\' sources: ' + JSON.stringify([out.vRead.rows, out.vRead.bank]));
  await V.ctx.close();
  // the co-owner answers differently and sees the same thank-you; never the first owner's answers or the suggestion
  const C2 = await mk(390); await signIn(C2.p, CO, dv);
  await C2.p.goto(OB + '?appraisal=' + AV); await wait(C2.p, 2500);
  await C2.p.click('#apvDoc [data-pri-open]'); await wait(C2.p, 600); await qa(C2.p, 'start'); await wait(C2.p, 300);
  o = await ov(C2.p); expect(!o.sug && !(await C2.p.evaluate(() => document.querySelector('#qaText').value)), 'another owner sees neither the first owner\'s answers nor their suggestion');
  out.coRead = await C2.p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); const a = await sb.from('qa_answers').select('*'); const r = await sb.rpc('vendor_priorities_read', { p_snapshot: JSON.parse(localStorage.getItem('mockdb')).appraisal_snapshots[0].id }); return { bank: (a.data || []).length, read: JSON.stringify(r.data || {}) }; });
  expect(out.coRead.bank === 0 && !/grandchildren|RB someone we trust/.test(out.coRead.read), 'the co-owner reads none of the owner\'s answers, directly or through any function: ' + JSON.stringify(out.coRead).slice(0, 200));
  await C2.p.fill('#qaText', 'change of scene'); await qa(C2.p, 'next'); await wait(C2.p, 300);
  for (let i = 0; i < 7; i++) { await qa(C2.p, 'next'); await wait(C2.p, 250); }
  o = await ov(C2.p);
  expect(o.thanks === out.thanks1, 'the same thank-you, whatever they answer');
  dv = await db(C2.p); await C2.ctx.close();

  // ── E. Tim's card, the triangle and Needs you ──
  await signIn(p, TIM, dv);
  await p.goto(PB); await wait(p, 2000);
  out.needs = await p.evaluate(() => ((document.querySelector('#pNewsList') || {}).textContent || '').includes('Robin finished Your priorities'));
  expect(out.needs, 'a Needs you item when a vendor finishes');
  // Tim changes nothing on a sent appraisal; a later version could change the wording: his card shows what they saw
  await edit(p, `d.appraisal_views.find(v => v.id === '${AV}').setup.priorities.qs[0].text = 'RB a later wording';`);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2500);
  out.card = await p.evaluate(() => { const r = [...document.querySelectorAll('[data-pri-row]')].find(x => /Robin/.test(x.querySelector('h3').textContent)); if (!r) return null;
    return { sug: [...r.querySelectorAll('[data-pri-sug]')].map(x => x.dataset.priSug + '=' + x.textContent), line: r.querySelector('[data-pri-line]').textContent, quiet: (r.querySelector('.ap-pri-quiet') || {}).textContent || '',
      first: (r.querySelector('[data-pri-ans="pri_prompt"]') || {}).textContent || '', svg: (r.querySelector('svg.qa-tri') || {}).getAttribute ? r.querySelector('svg.qa-tri').getAttribute('aria-label') : '' }; });
  const K = out.card;
  expect(K && /RB What's prompting the move\?/.test(K.first) && !/later wording/.test(K.first) && /Confirmed your suggestion/.test(K.first), 'each answer with the wording they saw, when, and a confirmed suggestion marked: ' + (K && K.first));
  expect(K && /^time=Suggested: met\./.test(K.sug[0]) && /^motivation=Suggested: met\./.test(K.sug[1]) && /^price=Suggested: met\. Happy to be guided/.test(K.sug[2]), 'the portal suggests each corner with a reason: ' + JSON.stringify(K && K.sug));
  expect(K && K.line === 'None of three yet: keep the conversation going' && /Time not ticked, Motivation not ticked, Price not ticked/.test(K.svg), 'nothing ticked until Tim ticks it; a text summary for screen readers');
  expect(K && /Who they'd most like to work with: RB someone we trust/.test(K.quiet) && /Anyone else deciding/.test(K.quiet), 'quietly: who else decides, their preferred agent: ' + (K && K.quiet));
  await p.evaluate(() => { const r = [...document.querySelectorAll('[data-pri-row]')].find(x => /Robin/.test(x.querySelector('h3').textContent)); r.querySelector('[data-pri-corner="time"]').click(); }); await wait(p, 700);
  await p.evaluate(() => { const r = [...document.querySelectorAll('[data-pri-row]')].find(x => /Robin/.test(x.querySelector('h3').textContent)); r.querySelector('[data-pri-corner="motivation"]').click(); }); await wait(p, 700);
  out.line = await p.evaluate(() => { const r = [...document.querySelectorAll('[data-pri-row]')].find(x => /Robin/.test(x.querySelector('h3').textContent)); return { line: r.querySelector('[data-pri-line]').textContent, on: r.querySelectorAll('.qa-tri-dot.on').length }; });
  expect(out.line.line === 'Two of three: ready for the fee conversation' && out.line.on === 2, 'Tim\'s two ticks fill two corners: ' + JSON.stringify(out.line));
  out.casey = await p.evaluate(() => { const r = [...document.querySelectorAll('[data-pri-row]')].find(x => /Casey/.test(x.querySelector('h3').textContent)); return r ? r.querySelector('[data-pri-sug="motivation"]').textContent : ''; });
  expect(/not met\. A change of scene alone is a weaker motivation/.test(out.casey), 'a change of scene alone is suggested as weaker: ' + out.casey);
  expect(!(await side(p)), 'Tim\'s page at 390 light: no sideways scroll');
  await p.locator('[data-pri-row]').first().screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_triangle_390_light.png') });
  // dark: the panel and the triangle
  const Dk = await mk(390, 'dark'); await signIn(Dk.p, TIM, await db(p));
  await Dk.p.goto(PB + 'appraisals/' + AV); await wait(Dk.p, 2500);
  expect(!(await side(Dk.p)), '390 dark: no sideways scroll');
  out.dark = await Dk.p.evaluate(() => { const c = document.querySelector('#apvDoc .apv-cp'), dot = document.querySelector('.qa-tri-dot.on'), l = document.querySelector('.qa-tri-l');
    return { bg: getComputedStyle(c).backgroundColor, ink: getComputedStyle(c.querySelector('h2')).color, dot: dot && getComputedStyle(dot).fill, label: l && getComputedStyle(l).fill }; });
  expect(out.dark.bg !== 'rgb(255, 255, 255)' && out.dark.ink !== 'rgb(0, 0, 0)' && out.dark.label !== 'rgb(0, 0, 0)', 'dark mode: the panel and the triangle follow the theme: ' + JSON.stringify(out.dark));
  await Dk.p.locator('#apvDoc .apv-cp').screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_panel_390_dark.png') });
  await Dk.p.locator('[data-pri-row]').first().screenshot({ path: path.join(__dirname, 'out', 'appraisal_pri_triangle_390_dark.png') });
  await Dk.ctx.close();
  // Done takes it off Needs you
  await p.evaluate(() => { const b = [...document.querySelectorAll('[data-pri-seen]')][0]; if (b) b.click(); }); await wait(p, 600);
  await p.goto(PB); await wait(p, 2000);
  out.needs2 = await p.evaluate(() => ((document.querySelector('#pHome .ph-feed') || {}).textContent || '').includes('Robin finished Your priorities'));
  expect(!out.needs2, 'Done takes it off Needs you');

  // ── a copy sealed before (look 7) keeps its closing line ──
  await edit(p, `const s = d.appraisal_snapshots[0]; s.content.look = 7; s.content.sections = s.content.sections.filter(x => x.type !== 'closer');`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2000);
  out.old = await p.evaluate(() => ({ cp: !!document.querySelector('#apvDoc .apv-cp'), close: (document.querySelector('#apvDoc .apv-close') || {}).textContent || '' }));
  expect(!out.old.cp && /^When you're ready, so is TimQuestions at any stage\?/.test(out.old.close), 'a look 7 copy keeps its closing line and has no panel: ' + JSON.stringify(out.old));
  out.core = await p.evaluate(() => { const A = window.APPR; const sec = { type: 'closer' };
    return { seven: /apv-cp/.test(A.render({ address: 'RB', setup: { v: 1 }, look: 7, fields: {}, sections: [sec] }, {})), hand: /apv-cp/.test(A.render({ address: 'RB', setup: {}, fields: {}, sections: [{ type: 'para', text: 'RB' }] }, {})) }; });
  expect(!out.core.seven && !out.core.hand, 'a look 7 copy never draws the panel, and a hand-loaded appraisal gets none');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify(Object.assign(out, { crashed: String(e && e.stack || e), errs: errs.concat(['crashed']) }), null, 1)); process.exit(1); });
