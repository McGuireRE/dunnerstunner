// Item 2B (Tim, 2 December 2026, 6:41am; migration 053, look 10), against the mock database with invented data only.
// A. The softer standard blurb on the closing panel: the set-up and a new appraisal show it; Tim's own blurb is kept; a set-up holding the
//    earlier standard blurb word for word takes the new one (and is sealed with it); a copy sealed at look 8 or 9 still draws the earlier
//    standard blurb, word for word, where it holds none; the page's two blurbs are the database's (053).
// B. The closing paragraph fix (Tim hit it on live): the field and its block are now "Extra paragraph before the closing panel (optional)"
//    on the set-up and template screens; the closing panel's blurb has its hint; the closing panel sits right after "Sections and their
//    order", with a "Jump to" link at the top; fee wording typed anywhere but the two allowed places names the field that failed, marks and
//    focuses it, says where fees can go, and loses none of Tim's other edits; moving the words to the blurb saves everything.
// C. Presenting mode: the button opens the same overlay and asks "Who's answering?" (the owners with an email, never a contact, plus "All of
//    us together"); each answer is saved for that person, marked as answered with Tim in person; the same thank-you; "Someone else's
//    turn"; Tim's card shows the label and the shared set; a vendor's session can't call Tim's save; a co-owner can't read the other's
//    in-person answers; in-person answers feed only that person's suggestions. (The database's own rules, including a shared set visible
//    to its owners, are tested in tests/in-person-rollback.sql.)
// 390 px light and dark, and 820 px (tablet). Screenshots: tests/out/appraisal_inperson_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const mig = fs.readFileSync(path.join(__dirname, '..', 'migrations', '053_softer_blurb_in_person.sql'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000c9', P1 = '22222222-bbbb-4bbb-8bbb-0000000000c9', PL1 = '66666666-aaaa-4aaa-8aaa-0000000000c9';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com', CO = 'rb-co@example.com';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin and Casey', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 9 Together Street, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000b1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now },
    { id: '44444444-dddd-4ddd-8ddd-0000000000b2', property_id: P1, position: 2, legal_name: 'Casey Rbowner', pref_name: 'Casey', email: CO, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now },
    { id: '44444444-dddd-4ddd-8ddd-0000000000b3', property_id: P1, position: 3, legal_name: 'Sam Rbcontact', pref_name: '', email: 'rb-contact@example.com', phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'contact', created_at: now, updated_at: now },
    { id: '44444444-dddd-4ddd-8ddd-0000000000b4', property_id: P1, position: 4, legal_name: 'Nomail Rbowner', pref_name: '', email: '', phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  prelistings: [{ id: PL1, address: 'RB 9 Together Street, Rbvale', contact_name: 'Robin', contact_email: OWNER, status: 'appraisal', property_id: P1, answers: {}, appraisal: {}, plan: {}, created_at: now, updated_at: now }],
  qa_questions: [{ key: 'reason_selling', text: 'What has you thinking about selling?', kind: 'text', grp: 'goals', position: 40, vendor_visible: true, active: true },
    { key: 'client_heart', text: 'Client heart', kind: 'text', grp: 'first_visit', position: 250, vendor_visible: false, active: true },
    { key: 'tim_notes', text: 'Tim\'s notes', kind: 'text', grp: 'tim', position: 930, vendor_visible: false, active: true }],
  qa_answers: [{ id: 'QA1', question_key: 'reason_selling', property_id: P1, contact_id: null, value: 'RB we need to be closer to the grandchildren in Christchurch', source: 'questionnaire', source_ref: PL1, by_vendor: true, answered_at: now },
    { id: 'QA2', question_key: 'client_heart', property_id: P1, contact_id: null, value: 'RB-HEART private worry', source: 'first_visit', source_ref: null, by_vendor: false, answered_at: now },
    { id: 'QA3', question_key: 'tim_notes', property_id: P1, contact_id: null, value: 'RB-TIM-NOTE', source: 'tim', source_ref: null, by_vendor: false, answered_at: now },
    // the two owners share one contact record; the co-owner wrote this one
    { id: 'QA4', question_key: 'reason_selling', property_id: P1, contact_id: 'CT1', value: 'RB-CO-WORDS from the co-owner', source: 'appointment_confirmation', source_ref: null, by_vendor: true, recorded_by: CO, answered_at: now }],
  crm_contacts: [{ id: 'CT1', display_name: 'RB Robin and Casey' }], crm_contact_methods: [{ id: 'CM1', contact_id: 'CT1', kind: 'email', value_norm: OWNER }, { id: 'CM2', contact_id: 'CT1', kind: 'email', value_norm: CO }],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 9 Together Street, Rbvale', prepared_for: 'Robin and Casey', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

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
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('#apvBuild, #bn-apvBuild, .apv-doc-opened').forEach(x => x.remove()); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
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

  let d;

  const shot = (p, sel, name) => p.locator(sel).screenshot({ path: path.join(__dirname, 'out', 'appraisal_inperson_' + name + '.png') });
  const A0 = { core: fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8') };
  // ── A. the page's two standard blurbs are the database's, word for word ──
  const lit = re => { const m = re.exec(A0.core); return m ? m[1].replace(/\\'/g, "'") : ''; };
  const OLD = lit(/const CLOSER_BLURB_OLD = '((?:[^'\\]|\\.)*)';/), NEW = lit(/\n    feeBlurb: '((?:[^'\\]|\\.)*)',\n/);
  expect(NEW === "Until you've decided who you'd like to represent you, the fee can wait. The right agent is the one you trust to get you the best result, and that matters far more than who quotes the lowest number. When you're ready to list, we'll sit down together and talk it through properly. It's an important decision, so it's made with all owners present and confirmed in writing.", 'the new standard blurb, exactly as Tim wrote it');
  expect(/^Until you've decided who you want representing you/.test(OLD) && mig.includes("select '" + OLD.replace(/'/g, "''") + "'::text") && mig.includes("select '" + NEW.replace(/'/g, "''") + "'::text"), 'the database holds the same two blurbs');
  expect(!/—/.test(NEW) && !/[0-9$%]/.test(NEW), 'no em dash and no figure in the new blurb');

  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  // the drawing: sealed look 8 and 9 copies keep the earlier standard words; look 10 and live take the new; Tim's own words always kept
  out.looks = await p.evaluate(() => { const A = window.APPR, f = { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 540000 }] };
    const bl = (look, sec, live) => { const h = A.render(Object.assign({ address: 'RB', fields: f, sections: [sec] }, live ? { setup: { v: 1 } } : { look }), {}); const d = document.createElement('div'); d.innerHTML = h; return [...d.querySelectorAll('.apv-cp-blurb')].map(x => x.textContent).join('\n\n'); };
    return { l8: bl(8, { type: 'closer' }), l9: bl(9, { type: 'closer' }), l10: bl(10, { type: 'closer' }), live: bl(0, { type: 'closer' }, true), own9: bl(9, { type: 'closer', feeBlurb: 'RB my own words.' }), own10: bl(10, { type: 'closer', feeBlurb: 'RB my own words.' }),
      old9: bl(9, { type: 'closer', feeBlurb: A.CLOSER_BLURB_OLD }), oldLive: bl(0, { type: 'closer', feeBlurb: A.CLOSER_BLURB_OLD + '\n' }, true), setupOld: A.closerOf({ closer: { feeBlurb: A.CLOSER_BLURB_OLD } }).feeBlurb, setupOwn: A.closerOf({ closer: { feeBlurb: 'RB mine' } }).feeBlurb }; });
  const L = out.looks;
  expect(L.l8 === OLD && L.l9 === OLD, 'a copy sealed at look 8 or 9 with no words draws the earlier standard blurb, word for word');
  expect(L.l10 === NEW && L.live === NEW, 'look 10 and the live page draw the softer blurb');
  expect(L.own9 === 'RB my own words.' && L.own10 === 'RB my own words.' && L.old9 === OLD, 'words a copy holds are drawn as sealed');
  expect(L.oldLive === NEW && L.setupOld === NEW && L.setupOwn === 'RB mine', 'a live set-up holding the earlier standard words takes the new; Tim\'s own are kept');

  // ── B. the set-up screen ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500);
  out.setup = await p.evaluate(() => { const hs = [...document.querySelectorAll('#apsPage h2')].map(h => h.textContent.trim()), lab = document.querySelector('label[for="apsW_closing"]');
    const hint = document.querySelector('#apsCloseBlurbHint'), bl = document.querySelector('#apsCloseBlurb');
    return { hs, label: lab && lab.textContent.replace(/\s+/g, ' ').trim(), hint: hint && hint.textContent, described: bl.getAttribute('aria-describedby'), blurb: bl.value,
      order: [...document.querySelectorAll('#apsOrder li')].map(x => x.textContent.replace(/\s+/g, ' ').trim()).find(t => /closing panel/i.test(t)) || '',
      jumps: [...document.querySelectorAll('#apsJumps a')].map(a => a.textContent) }; });
  const SU = out.setup, iOrd = SU.hs.indexOf('Sections and their order'), iClose = SU.hs.indexOf('The closing panel');
  expect(/^Extra paragraph before the closing panel \(optional/.test(SU.label) && !SU.hs.includes('Closing paragraph'), 'the field is "Extra paragraph before the closing panel (optional)": ' + SU.label);
  expect(/^Extra paragraph before the closing panel \(optional\)/.test(SU.order), 'and so is its block in Sections and their order: ' + SU.order);
  expect(SU.hint === 'This is the blurb above your price and the button. Fees can be mentioned here in words.' && SU.described === 'apsCloseBlurbHint', 'the blurb\'s hint, read with the field');
  expect(iOrd >= 0 && iClose === iOrd + 1, 'the closing panel comes right after Sections and their order: ' + SU.hs.join(' | '));
  expect(SU.blurb === NEW, 'the set-up shows the softer standard blurb');
  expect(SU.jumps[0] === 'Closing panel and its blurb', 'a jump link at the top: ' + SU.jumps.join('|'));
  await p.click('#apsJumps a[data-aps-jump="apsCloseBlurb"]'); await wait(p, 300);
  out.jumped = await p.evaluate(() => document.activeElement && document.activeElement.id);
  expect(out.jumped === 'apsCloseBlurb', 'the jump link takes Tim straight to the blurb: ' + out.jumped);
  // Tim pastes the blurb into the extra paragraph, and changes other things too
  await p.fill('#apsLo0', '520000'); await p.fill('#apsHi0', '560000');
  await p.fill('#apsW_price', 'RB What buyers are likely to pay'); await p.fill('#apsW_closing', NEW); await p.fill('#apsCloseHeading', 'RB When you are ready');
  await p.fill('#apsPriTitle', 'RB Your priorities'); await p.fill('#apsNote', 'RB a note kept through the error.');
  await click(p, '#apsSave'); await wait(p, 800);
  out.feeErr = await p.evaluate(() => { const f = document.querySelector('#apsW_closing'), e = document.querySelector('#apsW_closingFeeErr'), m = document.querySelector('#apsSave') && document.querySelector('#apsSave').closest('.toolbar').parentElement.innerText;
    return { invalid: f.getAttribute('aria-invalid'), described: f.getAttribute('aria-describedby'), inline: e && e.textContent, role: e && e.getAttribute('role'), focus: document.activeElement && document.activeElement.id, msg: m,
      kept: [document.querySelector('#apsW_price').value, document.querySelector('#apsCloseHeading').value, document.querySelector('#apsPriTitle').value, document.querySelector('#apsNote').value, f.value.slice(0, 30)] }; });
  const FW = 'Fees can only be mentioned in the closing panel\'s blurb (under Closing panel) or the Your priorities opening line. Please move these words there.';
  expect(out.feeErr.invalid === 'true' && out.feeErr.inline === FW && out.feeErr.role === 'alert' && out.feeErr.described === 'apsW_closingFeeErr' && out.feeErr.focus === 'apsW_closing', 'the field that failed is marked, focused and says where fees can go: ' + JSON.stringify(out.feeErr));
  expect(out.feeErr.msg.includes('"Headings and standard wording: extra paragraph before the closing panel" mentions fees. ' + FW + ' Everything else you changed is still here.'), 'the save message names the field: ' + out.feeErr.msg.slice(0, 400));
  expect(out.feeErr.kept.join('|') === 'RB What buyers are likely to pay|RB When you are ready|RB Your priorities|RB a note kept through the error.|' + NEW.slice(0, 30), 'none of Tim\'s other edits is lost');
  d = await db(p);
  expect(!((d.appraisal_views[0].setup || {}).words || {}).price, 'nothing saved while the fee words are in the wrong place');
  if (!(await side(p))) await shot(p, '#apsWords', 'fee_error_390_light'); else expect(false, 'the set-up at 390 with the error: no sideways scroll');
  // the field's own error clears as the words go
  await p.fill('#apsW_closing', 'RB A last word before the panel.'); await wait(p, 100);
  expect(await p.evaluate(() => !document.querySelector('#apsW_closingFeeErr') && !document.querySelector('#apsW_closing').hasAttribute('aria-invalid')), 'the error clears once the fee words are gone');
  // the same rule for a question's helper line and a document title, named by where they are
  await p.fill('#apsPriH2', 'RB the fee'); await click(p, '#apsSave'); await wait(p, 600);
  out.feeQ = await p.evaluate(() => document.querySelector('#apsSave').closest('.toolbar').parentElement.innerText);
  expect(/"Your priorities: question 3, helper line" mentions fees/.test(out.feeQ) && await p.evaluate(() => document.activeElement.id === 'apsPriH2'), 'a question\'s helper line is named: ' + out.feeQ.slice(0, 200));
  await p.fill('#apsPriH2', '');
  // the opening line and the blurb may talk about fees in words
  await p.fill('#apsPriPre', 'RB We\'ll talk about the fee when you\'re ready.'); await p.fill('#apsCloseBlurb', NEW);
  await p.evaluate(() => { const r = document.querySelector('input[name="apsPlan"]'); if (r && !document.querySelector('input[name="apsPlan"]:checked')) r.click(); });
  await click(p, '#apsSave'); await wait(p, 1500);
  d = await db(p); let R = d.appraisal_views[0];
  expect(R.setup.words.price === 'RB What buyers are likely to pay' && R.setup.closer.heading === 'RB When you are ready' && R.setup.priorities.title === 'RB Your priorities' && R.setup.note === 'RB a note kept through the error.'
    && R.setup.words.closing === 'RB A last word before the panel.' && R.setup.closer.feeBlurb === NEW && /fee/.test(R.setup.priorities.feePreamble), 'once moved, everything saves together: ' + JSON.stringify(R.setup.words));
  // a set-up holding the earlier standard blurb (saved before 053) shows, writes and seals the new one
  await edit(p, `d.appraisal_views[0].setup.closer.feeBlurb = ${JSON.stringify(OLD)};`);
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(p, 1500);
  expect(await p.evaluate(() => document.querySelector('#apsCloseBlurb').value) === NEW, 'a set-up saved with the earlier standard blurb shows the new one');
  await click(p, '#apsSave'); await wait(p, 1500);
  d = await db(p); R = d.appraisal_views[0];
  expect(R.setup.closer.feeBlurb === NEW && R.sections.find(s => s.type === 'closer').feeBlurb === NEW, 'and saves it');
  await p.setViewportSize({ width: 390, height: 900 });
  await p.evaluate(() => document.querySelector('#apsJumps').scrollIntoView());
  await shot(p, '#apsJumps', 'jumps_390_light');
  await p.evaluate(() => document.querySelector('#apsCloseH').scrollIntoView());
  await shot(p, '#apsClose', 'closer_hint_390_light');

  // the template screen: the same label and the same rule
  await p.goto(PB + 'appraisals/templates'); await wait(p, 1500);
  d = await db(p); const t0 = d.appraisal_templates[0];
  await p.goto(PB + 'appraisals/templates/' + t0.id); await wait(p, 1800);
  out.tpl = await p.evaluate(() => ({ label: document.querySelector('label[for="apsW_closing"]').textContent.replace(/\s+/g, ' ').trim(), hint: (document.querySelector('#apsCloseBlurbHint') || {}).textContent,
    hs: [...document.querySelectorAll('#apsPage h2')].map(h => h.textContent.trim()), blurb: document.querySelector('#apsCloseBlurb').value }));
  expect(/^Extra paragraph before the closing panel \(optional/.test(out.tpl.label) && /^This is the blurb above your price/.test(out.tpl.hint || '') && out.tpl.hs.indexOf('The closing panel') === out.tpl.hs.indexOf('Sections and their order') + 1 && out.tpl.blurb === NEW,
    'the template screen: the same label, hint and place, and the new standard blurb: ' + JSON.stringify(out.tpl.hs));
  await p.fill('#aptName', 'RB tpl renamed'); await p.fill('#apsW_closing', 'RB our commission is fair');
  await click(p, '#apsSave'); await wait(p, 800);
  out.tplErr = await p.evaluate(() => ({ msg: document.querySelector('#apsSave').closest('.toolbar').parentElement.innerText, name: document.querySelector('#aptName').value, focus: document.activeElement.id }));
  expect(/"Headings and standard wording: extra paragraph before the closing panel" mentions fees/.test(out.tplErr.msg) && out.tplErr.name === 'RB tpl renamed' && out.tplErr.focus === 'apsW_closing', 'the template screen names the field too and keeps the new name: ' + out.tplErr.msg.slice(0, 160));
  await p.fill('#apsW_closing', ''); await click(p, '#apsSave'); await wait(p, 1200);
  d = await db(p); expect(d.appraisal_templates.find(t => t.id === t0.id).name === 'RB tpl renamed', 'then the template saves');

  // ── C. presenting: who's answering ──
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 2200);
  await p.locator('#apvDoc .apv-cp').scrollIntoViewIfNeeded();
  await click(p, '#apvDoc [data-pri-open]'); await wait(p, 800);
  out.who = await p.evaluate(() => { const o = document.querySelector('.qa-ov'); return { q: (o.querySelector('#qaWhoH') || {}).textContent, opts: [...o.querySelectorAll('[data-who]')].map(b => b.dataset.who + '=' + b.textContent), focus: document.activeElement && document.activeElement.id, preview: !!o.querySelector('.qa-preview') }; });
  expect(out.who.q === 'Who\'s answering?' && out.who.opts.join('|') === OWNER + '=Robin|' + CO + '=Casey|together=All of us together' && out.who.focus === 'qaWhoH' && !out.who.preview,
    'the overlay asks who is answering: each owner with an email (never a contact or an owner with no email), then all of us together: ' + JSON.stringify(out.who));
  expect(!(await side(p)), 'who\'s answering at 390: no sideways scroll');
  await shot(p, '.qa-card', 'who_390_light');
  await p.click('[data-who="' + OWNER + '"]'); await wait(p, 600);
  let o = await ov(p);
  out.robin = await p.evaluate(() => (document.querySelector('.qa-whonow') || {}).textContent);
  expect(out.robin === 'Answering: Robin, with Tim in person' && o.pre && !o.preview, 'Robin is answering, with Tim in person: ' + out.robin);
  await qa(p, 'start'); await wait(p, 300);
  await p.fill('#qaText', 'RB moving north for work'); await qa(p, 'next'); await wait(p, 600);
  await shot(p, '.qa-card', 'question_390_light');
  o = await ov(p); expect(/^2 of /.test(o.at), 'on to question 2: ' + o.at);
  // straight through to the end, answering nothing more
  for (let i = 0; i < 12 && !(await ov(p)).thanks; i++) { await qa(p, 'next'); await wait(p, 250); }
  o = await ov(p);
  expect(o.thanks === 'Thank you. Tim will be in touch shortly to talk through the next step.', 'the same thank-you: ' + o.thanks);
  out.other = await p.evaluate(() => !!document.querySelector('.qa-ov [data-qa="other"]'));
  expect(out.other, 'the thank-you offers "Someone else\'s turn"');
  await shot(p, '.qa-card', 'thanks_390_light');
  await qa(p, 'other'); await wait(p, 600);
  out.who2 = await p.evaluate(() => [...document.querySelectorAll('.qa-ov [data-who]')].map(b => b.textContent));
  expect(out.who2[0] === 'RobinCarry on' && out.who2[1] === 'Casey', 'back to who\'s answering, Robin marked as started: ' + JSON.stringify(out.who2));
  await p.click('[data-who="together"]'); await wait(p, 600);
  expect((await p.evaluate(() => document.querySelector('.qa-whonow').textContent)) === 'Answering: All of us together, with Tim in person', 'all of us together');
  await qa(p, 'start'); await wait(p, 300); await p.fill('#qaText', 'RB we all want a quiet sale'); await qa(p, 'next'); await wait(p, 600);
  await p.keyboard.press('Escape'); await wait(p, 200);
  // the dark screens and the tablet width
  const Dk = await mk(390, 'dark'); await signIn(Dk.p, TIM, await db(p));
  await Dk.p.goto(PB + 'appraisals/' + AV + '/present'); await wait(Dk.p, 2200);
  await Dk.p.locator('#apvDoc .apv-cp').scrollIntoViewIfNeeded(); await click(Dk.p, '#apvDoc [data-pri-open]'); await wait(Dk.p, 800);
  expect(!(await side(Dk.p)), '390 dark: no sideways scroll'); await Dk.p.locator('.qa-card').screenshot({ path: path.join(__dirname, 'out', 'appraisal_inperson_who_390_dark.png') });
  await Dk.p.click('[data-who="' + CO + '"]'); await wait(Dk.p, 600); await qa(Dk.p, 'start'); await wait(Dk.p, 300);
  await Dk.p.locator('.qa-card').screenshot({ path: path.join(__dirname, 'out', 'appraisal_inperson_question_390_dark.png') });
  await Dk.ctx.close();
  const T = await mk(820); await signIn(T.p, TIM, await db(p));
  await T.p.goto(PB + 'appraisals/' + AV + '/present'); await wait(T.p, 2200);
  await T.p.locator('#apvDoc .apv-cp').scrollIntoViewIfNeeded(); await click(T.p, '#apvDoc [data-pri-open]'); await wait(T.p, 800);
  out.tablet = await T.p.evaluate(() => { const bs = [...document.querySelectorAll('.qa-ov [data-who]')].map(b => b.getBoundingClientRect()); const c = document.querySelector('.qa-card').getBoundingClientRect();
    return { cols: new Set(bs.map(r => Math.round(r.left))).size, inside: bs.every(r => r.left >= c.left && r.right <= c.right + 0.5), cardW: Math.round(c.width) }; });
  expect(out.tablet.cols === 2 && out.tablet.inside && !(await side(T.p)), 'at tablet width: two columns of people, inside the card, no sideways scroll: ' + JSON.stringify(out.tablet));
  await T.p.locator('.qa-card').screenshot({ path: path.join(__dirname, 'out', 'appraisal_inperson_who_820_light.png') });
  await T.ctx.close();

  // what was saved
  d = await db(p);
  const rows = d.appraisal_priorities || [], rR = rows.find(r => r.email === OWNER), rT = rows.find(r => r.together);
  const aR = d.qa_answers.find(a => a.source === 'appraisal_priorities' && a.source_ref === (rR || {}).id), aT = d.qa_answers.find(a => a.source === 'appraisal_priorities' && a.source_ref === (rT || {}).id);
  expect(rR && rR.with_tim_by === TIM && rR.finished_at && rR.seen_at && !rR.together && (d.person_links || []).some(l => l.source_id === '44444444-dddd-4ddd-8ddd-0000000000b1' && l.contact_id === rR.contact_id), 'Robin\'s row: with Tim, finished, already seen (nothing on Needs you): ' + JSON.stringify(rR));
  expect(aR && aR.value.with_tim === true && aR.value.text === 'RB moving north for work' && aR.recorded_by === TIM && aR.by_vendor === true && aR.question_key === 'pri_prompt', 'Robin\'s answer: theirs, marked with Tim in person, recorded by Tim: ' + JSON.stringify(aR));
  expect(rT && rT.together && rT.members.join(',') === [CO, OWNER].sort().join(',') && aT && aT.value.with_tim === true, 'one shared set, linked to both owners: ' + JSON.stringify(rT && rT.members));
  expect(!rows.some(r => r.email === 'rb-contact@example.com'), 'never a row for a contact');
  out.calls = JSON.parse(await p.evaluate(() => localStorage.getItem('mockPriCalls') || '[]')).map(c => c.name);
  expect(out.calls.includes('agent_priorities_in_person_save') && out.calls.includes('agent_priorities_in_person_finish') && !out.calls.includes('vendor_priorities_save'), 'saved through Tim\'s functions only');

  // Tim's card
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  out.card = await p.evaluate(() => { const c = document.querySelector('#apPri'); return { heads: [...c.querySelectorAll('.ap-pri-p h3')].map(h => h.textContent), pills: c.querySelectorAll('[data-pri-inperson]').length, withTim: [...c.querySelectorAll('[data-pri-withtim]')].map(x => x.textContent), together: !!c.querySelector('[data-pri-together]') }; });
  expect(out.card.heads.includes('Robin') && out.card.heads.some(h => /^All of you together \(Casey, Robin\), \d/.test(h)) && out.card.together, 'Tim\'s card: Robin by name, and all of you together with the date: ' + JSON.stringify(out.card.heads));
  expect(out.card.pills >= 2 && out.card.withTim.length >= 2 && out.card.withTim.every(t => t === 'Answered with Tim in person'), 'each answer labelled "Answered with Tim in person": ' + JSON.stringify(out.card));
  await p.locator('#apPri').screenshot({ path: path.join(__dirname, 'out', 'appraisal_inperson_card_390_light.png') });
  // an owner added later: "All of us together" starts a new set for the new group (never merged), and the card shows both
  await edit(p, `d.property_people.push({ id: '44444444-dddd-4ddd-8ddd-0000000000b5', property_id: '${P1}', position: 5, legal_name: 'Dana Rbowner', pref_name: 'Dana', email: 'rb-dana@example.com', phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: '${now}', updated_at: '${now}' });`);
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 2200);
  await p.locator('#apvDoc .apv-cp').scrollIntoViewIfNeeded(); await click(p, '#apvDoc [data-pri-open]'); await wait(p, 800);
  out.who3 = await p.evaluate(() => [...document.querySelectorAll('.qa-ov [data-who]')].map(b => b.textContent));
  expect(out.who3.join('|') === 'RobinCarry on|Casey|Dana|All of us together', 'a new group of owners: all of us together starts afresh: ' + JSON.stringify(out.who3));
  await p.click('[data-who="together"]'); await wait(p, 600); await qa(p, 'start'); await wait(p, 300);
  expect(await p.evaluate(() => document.querySelector('#qaText').value === ''), 'none of the earlier group\'s answers shows');
  await p.fill('#qaText', 'RB with Dana now'); await qa(p, 'next'); await wait(p, 600); await p.keyboard.press('Escape'); await wait(p, 200);
  d = await db(p);
  out.sets = (d.appraisal_priorities || []).filter(r => r.together).map(r => r.members.join(','));
  expect(out.sets.length === 2 && out.sets.includes([CO, OWNER].sort().join(',')) && out.sets.includes(['rb-dana@example.com', CO, OWNER].sort().join(',')), 'two shared sets, each with exactly its owners: ' + JSON.stringify(out.sets));
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  out.card2 = await p.evaluate(() => [...document.querySelectorAll('#apPri [data-pri-together] h3')].map(h => h.textContent));
  expect(out.card2.length === 2 && out.card2.some(h => /^All of you together \(Casey, Robin\), \d/.test(h)) && out.card2.some(h => /^All of you together \(Casey, Dana, Robin\), \d/.test(h)), 'Tim\'s card shows both shared sets, each with its names and date: ' + JSON.stringify(out.card2));
  await p.locator('#apPri').screenshot({ path: path.join(__dirname, 'out', 'appraisal_inperson_card_two_sets_390_light.png') });
  // the suggestions: Robin's in-person answer feeds Robin's only, never Casey's, never the shared set
  await click(p, '#apPriSuggest'); await wait(p, 1500);
  const ai = JSON.parse(await p.evaluate(() => localStorage.getItem('mockPriAi') || '[]'));
  const fR = JSON.stringify((ai.find(x => x.email === OWNER) || {}).sources || []), fC = JSON.stringify((ai.find(x => x.email === CO) || {}).sources || []);
  expect(/"kind":"in_person"[^}]*RB moving north for work/.test(fR) && !/moving north/.test(fC) && !/quiet sale/.test(fR + fC), 'in-person answers feed only that person\'s suggestions: ' + fR.slice(0, 300));

  // a vendor can't save as Tim; a co-owner can't read the other's in-person answers
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await click(p, '#apSendBtn'); await wait(p, 2500);
  d = await db(p); const S = (d.appraisal_snapshots || [])[0];
  expect(S && S.content.look === 13 && S.content.sections.find(s => s.type === 'closer').feeBlurb === NEW, 'sealed at the current look (13 since 089) with the softer blurb');
  const V = await mk(390); await signIn(V.p, CO, await db(p));
  await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  out.vendor = await V.p.evaluate(async ([aid, sid]) => { const sb = window.supabase.createClient('x', 'y');
    const s1 = await sb.rpc('agent_priorities_in_person_save', { p_appraisal: aid, p_who: 'rb-co@example.com', p_key: 'pri_prompt', p_value: { text: 'RB sneaky' } });
    const s2 = await sb.rpc('agent_priorities_people', { p_appraisal: aid }); const s3 = await sb.rpc('agent_priorities_together_read', { p_appraisal: aid, p_who: 'rb-owner@example.com' });
    const r = await sb.rpc('vendor_priorities_read', { p_snapshot: sid }); const q = await sb.from('qa_answers').select('*');
    return { save: s1.error && s1.error.message, people: s2.error && s2.error.message, read: s3.error && s3.error.message, own: r.data && r.data.answers, rows: (q.data || []).length }; }, [AV, S.id]);
  expect(out.vendor.save === 'Agent only' && out.vendor.people === 'Agent only' && out.vendor.read === 'Agent only', 'a vendor\'s session can\'t call Tim\'s functions: ' + JSON.stringify(out.vendor));
  expect(out.vendor.own && !JSON.stringify(out.vendor.own).includes('moving north') && out.vendor.rows === 0, 'Casey never reads Robin\'s in-person answers');
  d = await db(V.p); expect(!d.qa_answers.some(a => a.value && a.value.text === 'RB sneaky'), 'nothing saved by the vendor\'s try');
  await V.ctx.close();
  await X.ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
