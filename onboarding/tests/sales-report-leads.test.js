// 068, Tim's side of the Dunedin Sales Report, against the mock database with invented data only ("Robin Rbtest", "12 Rbsample
// Street"): a lead the report made shows in Leads with where it came from; "Ask Tim to call me" (its step due now) puts it on Home's
// Needs you; the lead's page has "From the sales report" with what they gave and did there (where they came in, the tick with its
// date and words, the suburbs looked at, the address and timing, the call and its email); a lead from anywhere else shows none of it;
// a sign-up that shares a mobile and name with someone on record is a NEW person with the ordinary "Same person?" question (second
// review: no join by mobile, no "Is this them?"), joined by Tim's one tap; (078) "Turn texts back on" for a stopped, checked number; (110) "Email not confirmed" while an email is only typed; no sideways scroll at 390 px in light and dark. Screenshots: tests/out/sales_report_lead_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const now = new Date().toISOString(), ago = h => new Date(Date.now() - h * 3600e3).toISOString();
const AGENT = 'agent-test@example.com';
const TXW = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.';
const dayShort = t => new Date(t).toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', timeZone: 'Pacific/Auckland' });
const WORDS = "Yes, send me Tim's monthly Dunedin market update. By email, once a month. Unsubscribe any time.";
const seed = () => ({
  properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
  cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [],
  crm_contacts: [{ id: 'C1', kind: 'person', display_name: 'Robin Rbtest', status: 'active', relationship: 'lead', marketing_consent: 'opted_in', aml_status: 'none', created_at: ago(5), updated_at: ago(5) },
    { id: 'C3', kind: 'person', display_name: 'Pat Rbmobile', legal_name: 'Pat Rbmobile', status: 'active', relationship: 'contact', marketing_consent: 'unknown', aml_status: 'none', created_at: ago(300), updated_at: ago(300) },
    { id: 'C4', kind: 'person', display_name: 'Pat Rbmobile', first_name: 'Pat', last_name: 'Rbmobile', status: 'active', relationship: 'lead', marketing_consent: 'unknown', aml_status: 'none', created_at: ago(3), updated_at: ago(3) },
    { id: 'C2', kind: 'person', display_name: 'Sam Rbother', status: 'active', relationship: 'lead', marketing_consent: 'unknown', aml_status: 'none', created_at: ago(9), updated_at: ago(9) }],
  crm_contact_methods: [{ id: 'M1', contact_id: 'C1', kind: 'email', value: 'rb-robin@example.com', value_norm: 'rb-robin@example.com', is_primary: true, got: 'given', source: 'lead' },
    { id: 'M2', contact_id: 'C1', kind: 'mobile', value: '029 9999 9901', value_norm: '02999999901', is_primary: true, got: 'given', source: 'lead' },
    { id: 'M3', contact_id: 'C3', kind: 'email', value: 'rb-pat-own@example.com', value_norm: 'rb-pat-own@example.com', is_primary: true, got: 'given', source: 'lead' },
    { id: 'M4', contact_id: 'C3', kind: 'mobile', value: '029 9999 9903', value_norm: '02999999903', is_primary: true, got: 'given', source: 'lead' },
    { id: 'M5', contact_id: 'C4', kind: 'email', value: 'rb-pat-new@example.com', value_norm: 'rb-pat-new@example.com', is_primary: true, got: 'given', source: 'lead' },
    { id: 'M6', contact_id: 'C4', kind: 'mobile', value: '029 9999 9903', value_norm: '02999999903', is_primary: true, got: 'given', source: 'lead' }],
  leads: [{ id: 'L1', kind: 'buyer', status: 'open', place: '', property_id: null, contact_id: 'C1', came_from: 'Dunedin sales report, printed QR code', link: '', told_by: '', said: 'Asked for the Dunedin sales report on 17 Dec 2026. Mainly selling. 17 Dec: Asked Tim to call them.', notes: '', created_at: ago(5), updated_at: ago(1), created_by: 'sales report' },
    { id: 'L3', kind: 'buyer', status: 'open', place: '', property_id: null, contact_id: 'C4', came_from: 'Dunedin sales report, online', link: '', told_by: '', said: 'Asked for the Dunedin sales report on 17 Dec 2026.', notes: '', connected_at: null, created_at: ago(3), updated_at: ago(3), created_by: 'sales report' },
    { id: 'L2', kind: 'buyer', status: 'open', place: '', property_id: null, contact_id: 'C2', came_from: 'Facebook group', link: '', told_by: '', said: '', notes: '', created_at: ago(9), updated_at: ago(9), created_by: AGENT }],
  lead_people: [{ id: 'LP3', lead_id: 'L3', contact_id: 'C4', part: 'buyer', connect_first: true, created_at: ago(3) }, { id: 'LP1', lead_id: 'L1', contact_id: 'C1', part: 'buyer', connect_first: true, created_at: ago(5) }, { id: 'LP2', lead_id: 'L2', contact_id: 'C2', part: 'buyer', connect_first: true, created_at: ago(9) }],
  person_links: [{ id: 'PL3', contact_id: 'C4', source: 'lead', source_id: 'L3', property_id: null, role: null, matched_by: 'new', doubt_contact_id: 'C3', created_at: ago(3),
      doubt: 'Same name and the same number as Pat Rbmobile, already on record. Check whether they are the same person.' },
    { id: 'PL3b', contact_id: 'C4', source: 'lead_person', source_id: 'LP3', property_id: null, role: null, matched_by: 'record' }, { id: 'PL1', contact_id: 'C1', source: 'lead', source_id: 'L1', property_id: null, role: null, matched_by: 'new' }, { id: 'PL2', contact_id: 'C2', source: 'lead', source_id: 'L2', property_id: null, role: null, matched_by: 'new' }],
  crm_tasks: [{ id: 'T1', title: 'Call them: they asked from the sales report', due_at: ago(1), done_at: null, contact_id: 'C1', property_id: null, lead_id: 'L1', source: 'sales_report', created_at: ago(1), updated_at: ago(1) }],
  report_signups: [{ id: 'S1', first_name: 'Robin', last_name: 'Rbtest', email: 'rb-robin@example.com', mobile: '029 9999 9901', mainly: 'selling', consent: true, consent_at: ago(5), consent_words: WORDS,
    via: 'print', tag: 'flyer', created_at: ago(5), opened_at: ago(4), last_opened_at: ago(2), open_count: 3, contact_id: 'C1', lead_id: 'L1', suburbs_viewed: ['saint-clair', 'pine-hill-suburbs'],
    address: '12 Rbsample Street, Rbvale', timing: 'soon', call_asked_at: ago(1), call_mailed_at: ago(1), call_mail_error: null, wants_update: true },
    { id: 'S2', first_name: 'Pat', last_name: 'Rbmobile', email: 'rb-pat-new@example.com', mobile: '029 9999 9903', mainly: null, wants_update: true, consent: false, consent_at: null, consent_words: null,
      via: 'online', tag: '', created_at: ago(3), opened_at: ago(3), last_opened_at: ago(3), open_count: 1, contact_id: 'C4', lead_id: 'L3', suburbs_viewed: [], address: '', timing: null,
      call_asked_at: null, call_mailed_at: null, call_mail_error: null }],
  // 071: S1 has texts on for Rbvale (checked), with six texts logged (only the 5 newest show); S2 stopped them by replying STOP
  report_texts: [{ id: 'RT1', signup_id: 'S1', suburb: 'Rbvale', mobile: '029 9999 9901', mobile_e164: '+642999999901', status: 'checked', consent_words: TXW, consent_at: ago(100), asked_at: ago(100), checked_at: ago(99), stopped_at: null, stop_how: null },
    { id: 'RT2', signup_id: 'S2', suburb: 'Rbhill', mobile: '029 9999 9903', mobile_e164: '+642999999903', status: 'stopped', consent_words: TXW, consent_at: ago(60), asked_at: ago(60), checked_at: null, stopped_at: ago(50), stop_how: 'reply' }],
  // (review) the log keeps a text's link with its code masked, as 071's report_text_queue stores it
  text_log: [1, 2, 3, 4, 5, 6].map(i => ({ id: 'TL' + i, to_norm: '+642999999901', body: 'Rb text number ' + i + ' Details: https://packages.dunnerstunner.co.nz/sales-report/?s=… Tim McGuire', purpose: i === 1 ? 'report_first' : 'report_sold',
    ref_kind: 'report_texts', ref_id: 'RT1', status: i === 5 ? 'failed' : i === 4 ? 'unknown' : 'sent', error: i === 5 ? 'MessageMedia said 500' : null, created_at: ago(100 - i * 10) }))
    // (review) S2's number asked to stop (its STOP reply noted for the number, for good)
    .concat([{ id: 'TLS', to_norm: '+642999999903', body: 'Replied: STOP', purpose: 'stop', status: 'note', ref_kind: null, ref_id: null, error: null, created_at: ago(50) }]),
  // (third review) the off switch (offer_settings.texts_on): on here; turned off below to see the line say so
  // (fourth review) and the replies read cleanly just now (texts not held); made stale below to see the line say texting is paused
  offer_settings: [{ id: true, texts_on: true, texts_replies_clean_at: new Date().toISOString() }],
});
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const txt = (p, s) => p.evaluate(s => { const f = s === '#pfTexts' && document.querySelector('#ldReport'); if (f) f.open = true; return (document.querySelector(s) || {}).innerText || ''; }, s);   // 105: what the sign-up said is a fold under What they get from you
  try {
    for (const scheme of ['light', 'dark']) {
      const { ctx, p } = await mk(390, scheme);
      await p.goto(PB);
      await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mreLeadsView', '{"view":"list"}'); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
      await p.goto(PB); await p.waitForTimeout(1200);
      const needs = await txt(p, '#pNeeds');
      expect(/Call them: they asked from the sales report/.test(needs), scheme + ': Home\'s Needs you shows the call request: ' + needs);
      await p.goto(PB + 'leads'); await p.waitForTimeout(1000);
      const l1 = await txt(p, 'li[data-lead="L1"]'), l2 = await txt(p, 'li[data-lead="L2"]');
      expect(/Dunedin sales report, printed QR code/.test(l1), scheme + ': Leads shows where the report\'s lead came from: ' + l1);
      expect(l2 && !/sales report/i.test(l2), scheme + ': another lead shows no such line');
      expect(!(await side(p)), scheme + ': Leads, no sideways scroll at 390');
      await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1200);
      const f = await txt(p, '#pfTexts');
      out[scheme] = f;
      expect(/From the sales report/.test(f) && /Printed QR code \(flyer\)/.test(f) && /rb-robin@example\.com/.test(f) && /029 9999 9901/.test(f) && /Mainly selling/.test(f), scheme + ': the fold: who, how they came in');
      expect(/3 times/.test(f) && /Saint Clair, Pine Hill Suburbs/.test(f) && /12 Rbsample Street, Rbvale/.test(f) && /In the next 6 months/.test(f) && /you were emailed/.test(f), scheme + ': the fold: opens, suburbs looked at, address, timing, the call and its email');
      expect(f.includes('Said yes on their report') && f.includes(WORDS), scheme + ': the fold: their yes on the report, with its date and the exact words');
      expect(await p.evaluate(() => !!document.querySelector('#pfConnect')), scheme + ': still a lead until "I\'ve connected"');
      // 071: the texts on the lead
      expect(f.includes('Rbvale, on since ' + dayShort(ago(99))) && f.includes('029 9999 9901 (checked by text)') && f.includes('Said yes ' + dayShort(ago(100)) + ': "' + TXW + '"'), scheme + ': 071 the fold: "Texts: Rbvale, on since", the mobile checked, the yes and its words: ' + f);
      const sentL = await p.$$eval('#ldReport .ld-texts li', ls => ls.map(l => l.innerText));
      expect(sentL.length === 5 && /Rb text number 6/.test(sentL[0]) && /Rb text number 2/.test(sentL[4]) && !sentL.some(x => /Rb text number 1 /.test(x)) && /Sold text · failed: MessageMedia said 500/.test(sentL[1]) && /Sold text · sent/.test(sentL[0]),
        scheme + ': 071 the fold: the texts sent, newest first, 5 at most, a failure with why: ' + JSON.stringify(sentL));
      expect(/Sold text · no answer from the sender \(it may have gone\)/.test(sentL[2]) && sentL.every(x => x.includes('?s=… Tim McGuire')), scheme + ': (review) a timeout shows as no answer; the links show masked: ' + JSON.stringify(sentL));
      expect(await p.textContent('#pfTexts [data-rstxstop]') === 'Stop texts to this number' && !/asked us to stop/.test(f), scheme + ': (review) "Stop texts to this number" on the texts');
      expect(!(await side(p)), scheme + ': the lead\'s page, no sideways scroll at 390');
      await p.screenshot({ path: 'sales_report_lead_' + scheme + '.png', fullPage: true });
      await p.goto(PB + 'leads/L2'); await p.waitForTimeout(1000);
      expect(!(await p.$('#ldReport')), scheme + ': a lead from elsewhere has no sales report fold');
      // second review: a sign-up sharing a mobile and name with someone on record is a new person, with the ordinary "Same person?"
      // question (no "Is this them?", no "Not them"); the form's tick shows as wanted only, never as a yes
      await p.goto(PB); await p.waitForTimeout(1000);
      const nd = await txt(p, '#pNeeds');
      expect(/Same person as Pat Rbmobile\?/.test(nd) && !/Joined by mobile/.test(nd), scheme + ': Needs you asks the ordinary "Same person?": ' + nd.slice(0, 300));
      await p.goto(PB + 'leads/L3'); await p.waitForTimeout(1200);
      const dq = await txt(p, '.ld-doubt');
      expect(/Same person as Pat Rbmobile/.test(dq) && /Same person/.test(dq) && /Someone else/.test(dq) && !/Is this them|Not them|Yes, it's them/.test(dq) && !(await p.$('[data-dunjoin]')), scheme + ': the lead asks "Same person?": ' + dq);
      const f3 = await txt(p, '#pfTexts');
      expect(/has not said yes on their report yet, so nothing is sent/.test(f3) && !/Said yes on their report/.test(f3), scheme + ': the fold: the form\'s tick is wanted only: ' + f3);
      expect(f3.includes('Rbhill, stopped (replied STOP ' + dayShort(ago(50)) + ')') && f3.includes('029 9999 9903 (not checked yet)') && !(await p.$('#ldReport .ld-texts')), scheme + ': 071 the fold: "stopped (replied STOP <date>)", no texts sent: ' + f3);
      expect(f3.includes('This number has asked us to stop texting it. Nothing more goes to it.') && !(await p.$('#pfTexts [data-rstxstop]')), scheme + ': (review) a number that asked to stop says so, with no stop button: ' + f3);
      expect(!(await side(p)), scheme + ': the question, no sideways scroll at 390');
      await p.screenshot({ path: 'sales_report_lead_same_' + scheme + '.png', fullPage: true });
      if (scheme === 'light') {
        const before = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
        expect(!before.crm_contact_methods.some(m => m.contact_id === 'C3' && m.value_norm === 'rb-pat-new@example.com') && before.crm_contacts.find(x => x.id === 'C3').marketing_consent === 'unknown',
          'before Tim says: nothing of the sign-up on the record that shares the mobile');
        await p.click('.ld-doubt [data-dsame]'); await p.waitForFunction(() => /Joined: one person now/.test(document.body.innerText));
        const db = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
        expect(db.leads.find(x => x.id === 'L3').contact_id === 'C3' && !db.person_links.find(x => x.id === 'PL3').doubt, 'Same person: one tap joins them, the lead on the record Tim had');
      } else {
        await p.click('.ld-doubt [data-dother]'); await p.waitForFunction(() => /Kept as two people/.test(document.body.innerText));
        const db = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
        expect(db.leads.find(x => x.id === 'L3').contact_id === 'C4' && !db.person_links.find(x => x.id === 'PL3').doubt, 'Someone else: kept as two people');
      }
      // 071: waiting, unchecked, and a call's text only (no suburb)
      if (scheme === 'light') {
        // 077: several suburbs: every one shown
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.report_texts.find(x => x.id === 'RT1').suburbs = ['Rbvale', 'Rbhill', 'Rbdale']; localStorage.setItem('mockdb', JSON.stringify(d)); });
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
        { const fx = await txt(p, '#pfTexts'); expect(/Rbvale, Rbhill, Rbdale, on since /.test(fx), '077 the fold: every suburb they chose: ' + fx); }
        // 131: when their Saturday text comes, 11am unless they chose
        expect(/, on since \d+ \w+, Saturdays at 11am/.test(await txt(p, '#pfTexts')), '131 the fold: 11am');
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.report_texts.find(x => x.id === 'RT1').text_hour = 17; localStorage.setItem('mockdb', JSON.stringify(d)); });
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000); { const fx = await txt(p, '#pfTexts'); expect(/, on since \d+ \w+, Saturdays at 5pm/.test(fx), '131 the fold: the time they chose: ' + fx); }
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); delete d.report_texts.find(x => x.id === 'RT1').suburbs; localStorage.setItem('mockdb', JSON.stringify(d)); });
        for (const [chg, want] of [[{ status: 'waiting', checked_at: null }, 'Rbvale, waiting (texted, not tapped yet)'], [{ status: 'unchecked', checked_at: null }, 'Rbvale, unchecked (the text was not tapped within 7 days; nothing more goes)'],
          [{ status: 'stopped', stop_how: 'page', stopped_at: ago(2) }, 'Rbvale, stopped (stopped on their report ' + dayShort(ago(2)) + ')'], [{ kind: 'call', status: 'waiting', suburb: null, consent_at: null, consent_words: null, checked_at: null }, 'No sold texts asked for. waiting (the call text, not tapped yet)']]) {
          await p.evaluate(c => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_texts.find(x => x.id === 'RT1'), c); localStorage.setItem('mockdb', JSON.stringify(d)); }, chg);
          await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
          const fx = await txt(p, '#pfTexts');
          expect(fx.includes(want), '071 the fold: ' + want + ': ' + fx);
          if (chg.status !== 'stopped') expect(fx.includes('029 9999 9901 (not checked yet)'), '071 the fold: not checked yet: ' + want);
        }
        // (second review) the sold texts and the call's own mobile, both shown; the checked one is the Mobile shown
        await p.evaluate(a => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_texts.find(x => x.id === 'RT1'), { kind: 'sold', status: 'checked', suburb: 'Rbvale', consent_at: a, consent_words: 'Rb words', checked_at: a, stopped_at: null, stop_how: null });
          d.report_texts.push({ id: 'RT1C', signup_id: 'S1', kind: 'call', suburb: null, mobile: '029 9999 9911', mobile_e164: '+642999999911', status: 'waiting', asked_at: a, checked_at: null, stopped_at: null, stop_how: null,
            call_words: "We'll text you to confirm. Reply STOP to end.", call_words_at: a });
          d.text_log.push({ id: 'TLC', to_norm: '+642999999911', body: 'Thanks Rb. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: https://packages.dunnerstunner.co.nz/sales-report/?s=\u2026 Reply STOP to end.',
            purpose: 'report_call', ref_kind: 'report_texts', ref_id: 'RT1C', status: 'sent', error: null, created_at: new Date().toISOString() });
          localStorage.setItem('mockdb', JSON.stringify(d)); }, ago(3));
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
        { const fx = await txt(p, '#pfTexts');
          expect(fx.includes('Rbvale, on since ' + dayShort(ago(3))) && fx.includes("The call's mobile 029 9999 9911: waiting (the call text, not tapped yet)") && fx.includes('029 9999 9901 (checked by text)')
            && /Call text · sent/.test(fx), '(second review) the fold: the sold texts, the call\'s own mobile and its text, the checked mobile shown: ' + fx); }
        expect(!(await side(p)), '071: the texts lines, no sideways scroll at 390');
        await p.screenshot({ path: 'sales_report_lead_texts_light.png', fullPage: true });
        // (third review) texting switched off: the sold texts say "on (texting is switched off)", never "on since"
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.offer_settings[0].texts_on = false; localStorage.setItem('mockdb', JSON.stringify(d)); });
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
        { const fx = await txt(p, '#pfTexts');
          expect(fx.includes('Rbvale, on (texting is switched off)') && !fx.includes('on since') && fx.includes("The call's mobile 029 9999 9911: waiting"), '(third review) texting switched off: the sold texts say so: ' + fx); }
        // (fourth review) texts held: no clean read of the replies in 2 hours, then starved: "on (texting is paused: replies to texts could not be read)"
        for (const held of [{ texts_replies_clean_at: new Date(Date.now() - 3 * 3600e3).toISOString() }, { texts_replies_clean_at: new Date().toISOString(), texts_replies_starved_at: new Date().toISOString() }]) {
          await p.evaluate((h) => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.offer_settings[0], { texts_on: true }, h); localStorage.setItem('mockdb', JSON.stringify(d)); }, held);
          await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
          const fx = await txt(p, '#pfTexts');
          expect(fx.includes('Rbvale, on (texting is paused: replies to texts could not be read)') && !fx.includes('on since') && !fx.includes('switched off'), '(fourth review) texts held: the sold texts say texting is paused: ' + JSON.stringify(held) + ' ' + fx);
          expect(!(await side(p)), '(fourth review) the paused line, no sideways scroll at 390');
        }
        // (fifth review) a waiting request says texting is paused too (still held: starved from the loop above)
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_texts.find(x => x.id === 'RT1'), { status: 'waiting', checked_at: null }); localStorage.setItem('mockdb', JSON.stringify(d)); });
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
        { const fx = await txt(p, '#pfTexts');
          expect(fx.includes('Rbvale, waiting (texted, not tapped yet) (texting is paused: replies to texts could not be read)') && fx.includes("The call's mobile 029 9999 9911: waiting (the call text, not tapped yet)")
            && !fx.includes("not tapped yet) (texting is paused", fx.indexOf("The call's mobile")), '(fifth review) texts held: a waiting request says texting is paused too (the call\'s line does not): ' + fx);
          expect(!(await side(p)), '(fifth review) the waiting paused line, no sideways scroll at 390'); }
        await p.evaluate(a => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_texts.find(x => x.id === 'RT1'), { status: 'checked', checked_at: a }); localStorage.setItem('mockdb', JSON.stringify(d)); }, ago(3));
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.offer_settings[0], { texts_on: true, texts_replies_clean_at: new Date().toISOString(), texts_replies_starved_at: null }); localStorage.setItem('mockdb', JSON.stringify(d)); });
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
        expect((await txt(p, '#pfTexts')).includes('Rbvale, on since '), '(fourth review) a clean read: on since again');
        // (review) Tim's "Stop texts to this number": asked once on the button, then stopped for good (agent_report_text_stop);
        // (second review) every number of the sign-up (the sold texts' and the call's)
        await p.click('#pfTexts [data-rstxstop]');
        expect(await p.textContent('#pfTexts [data-rstxstop]') === 'Tap again to stop all texts to this number', '(review) Tim\'s stop: asked once on the button');
        await p.click('#pfTexts [data-rstxstop]'); await p.waitForFunction(() => /asked us to stop texting it/.test(document.querySelector('#pfTexts').innerText));
        const db = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))), fs2 = await txt(p, '#pfTexts');
        expect(db.text_log.filter(g => g.to_norm === '+642999999901' && g.purpose === 'stop' && g.status === 'note').length === 1 && db.report_texts.find(x => x.id === 'RT1').stop_how === 'tim'
          && db.text_log.filter(g => g.to_norm === '+642999999911' && g.purpose === 'stop' && g.status === 'note').length === 1 && db.report_texts.find(x => x.id === 'RT1C').stop_how === 'tim'
          && fs2.includes('stopped (you stopped texts to this number ') && !(await p.$('#pfTexts [data-rstxstop]')), '(review) Tim\'s stop: noted for each number, the requests stopped, the fold says so: ' + fs2);
        await p.screenshot({ path: 'sales_report_lead_texts_stopped_light.png', fullPage: true });
        // 078: "Turn texts back on" for a stopped request whose number was checked: asked once on the button (only if they've asked him), then
        // on again, with who and when noted and nothing sent. After Tim's own stop, a STOP reply and a stop on the page
        const dbOf = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
        for (const how of ['tim', 'reply', 'page']) {
          if (how !== 'tim') { await p.evaluate(([h, a]) => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_texts.find(x => x.id === 'RT1'), { status: 'stopped', stop_how: h, stopped_at: a });
              if (h === 'reply') d.text_log.push({ id: 'TLR', to_norm: '+642999999901', body: 'Replied: STOP', purpose: 'stop', status: 'note', ref_kind: null, ref_id: null, error: null, created_at: a }); localStorage.setItem('mockdb', JSON.stringify(d)); }, [how, new Date().toISOString()]);
            await p.goto(PB + 'leads/L1'); await p.waitForSelector('#pfTexts [data-rstxstart]'); }
          const was = await dbOf(), notes = d => d.text_log.filter(g => g.purpose === 'stop_lifted' && g.to_norm === '+642999999901');
          expect(await p.textContent('#pfTexts [data-rstxstart]') === 'Turn texts back on', '078 stopped (' + how + '): the button to turn them back on');
          await p.click('#pfTexts [data-rstxstart]');
          expect(await p.textContent('#pfTexts [data-rstxstart]') === "Only if they've asked you to. Tap again to turn their texts back on" && notes(await dbOf()).length === notes(was).length && !(await side(p)), '078 (' + how + '): asked once, only if they have asked him, nothing done yet');
          if (how === 'reply') await p.locator('#pfTexts').screenshot({ path: 'sales_report_lead_texts_start_light.png' });
          await p.click('#pfTexts [data-rstxstart]'); await p.waitForFunction(() => /Rbvale, on since /.test((document.querySelector('#pfTexts') || {}).innerText || ''));
          const d = await dbOf(), t1 = d.report_texts.find(x => x.id === 'RT1'), f = await txt(p, '#pfTexts');
          expect(t1.status === 'checked' && t1.checked_at && !t1.stopped_at && !t1.stop_how && notes(d).length === notes(was).length + 1 && notes(d).pop().body.includes(AGENT) && d.text_log.filter(g => g.status !== 'note').length === was.text_log.filter(g => g.status !== 'note').length
            && !(await p.$('#pfTexts [data-rstxstart]')) && !!(await p.$('#pfTexts [data-rstxstop]')) && !/asked us to stop/.test(f), '078 (' + how + '): on again, noted with who, nothing sent: ' + f);
        }
        // 078: they stop again after his page was opened (it shows the stop on their report): his tap on that page is refused at the button, and
        // nothing is lifted. The page opened again shows it, and then he can
        const RSTXT = '#pfTexts [data-rstxstart]', body = () => p.evaluate(() => document.body.innerText + '\n' + (document.querySelector('#toast') || {}).textContent);
        const pageStop = async set => { await p.evaluate(([a, s]) => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_texts.find(x => x.id === 'RT1'), { status: 'stopped', stop_how: 'page', stopped_at: a }); Object.assign(d.offer_settings[0], s); localStorage.setItem('mockdb', JSON.stringify(d)); }, [new Date().toISOString(), set || {}]);
          await p.goto(PB + 'leads/L1'); await p.waitForSelector(RSTXT); };
        const rpc = (name, args) => p.evaluate(async ([n, a]) => { const sb = window.supabase.createClient('x', 'y'); return sb.rpc(n, a); }, [name, args]);
        await pageStop();
        const mark1 = await p.getAttribute(RSTXT, 'data-rstxmark'), lifts = d => d.text_log.filter(g => g.purpose === 'stop_lifted').length, n0 = lifts(await dbOf());
        await rpc('agent_report_text_stop', { p_signup: 'S1' });   // (a stop of the number, kept while his page is open)
        await p.click(RSTXT); await p.click(RSTXT); await p.waitForFunction(() => /They've stopped again since you opened this\. Reload the page to see it\./.test(document.querySelector('#pfTexts').innerText));
        { const d = await dbOf(); expect(mark1 && lifts(d) === n0 && d.report_texts.find(x => x.id === 'RT1').status === 'stopped' && !(await side(p)), '078: a stop since his page was opened: refused at the button, nothing lifted'); }
        await p.locator('#pfTexts').screenshot({ path: 'sales_report_lead_texts_again_light.png' });
        for (const v of [undefined, null, '', mark1]) { const x = await rpc('agent_report_text_start', { p_signup: 'S1', p_stop: v }); expect(x && x.error && (v ? /stopped again since you opened this/ : /^This page is out of date\. Reload it, then try again\.$/).test(x.error.message), '078: no value, or an older one, is refused: ' + JSON.stringify([v, x])); }
        await p.goto(PB + 'leads/L1'); await p.waitForSelector(RSTXT); const mark2 = await p.getAttribute(RSTXT, 'data-rstxmark');
        // one more STOP reply while it is stopped already: no new note, only the reply, and the page's value is another
        // (its time is on the page too, else he'd see the older stop's date and nothing new)
        const again = new Date(Date.now() + 3 * 3600e3).toISOString(), seen2 = await p.textContent('#pfTexts [data-rslast]');
        await p.evaluate(a => { const d = JSON.parse(localStorage.getItem('mockdb')); d.text_log.push({ id: 'TLR2', to_norm: '+642999999901', body: 'Stop.', purpose: 'reply', status: 'reply', reply_to: null, ref_kind: null, ref_id: null, error: null, created_at: a }); localStorage.setItem('mockdb', JSON.stringify(d)); }, again);
        await p.goto(PB + 'leads/L1'); await p.waitForSelector(RSTXT); const mark3 = await p.getAttribute(RSTXT, 'data-rstxmark');
        { const seen3 = await p.textContent('#pfTexts [data-rslast]'), z = { timeZone: 'Pacific/Auckland' }, want = 'Last stopped ' + new Date(again).toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', ...z }) + ', ' + new Date(again).toLocaleTimeString('en-NZ', { hour: 'numeric', minute: '2-digit', hour12: true, ...z }).replace(/\s/g, '').toLowerCase() + '.';
          expect(seen3 === want && seen2 !== seen3 && /^Last stopped \d+ \w+, \d+:\d\d[ap]m\.$/.test(seen2) && !(await side(p)), '078: the page says when they last asked to stop: ' + JSON.stringify([seen2, seen3, want])); }
        { const x = await rpc('agent_report_text_start', { p_signup: 'S1', p_stop: mark2 }); expect(mark2 !== mark1 && mark3 !== mark2 && x.error && /stopped again/.test(x.error.message), '078: one more STOP while stopped already is one he had not seen: ' + JSON.stringify([mark1, mark2, mark3, x])); }
        await p.click(RSTXT); await p.click(RSTXT); await p.waitForFunction(() => /Rbvale, on since /.test((document.querySelector('#pfTexts') || {}).innerText || '')); await p.waitForTimeout(2900);
        expect(lifts(await dbOf()) === n0 + 1 && /Texts are back on\. They get the next Saturday Sales Summary if there are new sales in their suburbs\./.test(await body()), '078: the page opened again: on, and they get the next one');
        // while texting is switched off, or held, no text is promised
        for (const set of [{ texts_on: false }, { texts_on: true, texts_replies_starved_at: new Date().toISOString() }]) {
          await pageStop(set); await p.click(RSTXT); await p.click(RSTXT); await p.waitForFunction(() => /Rbvale, on \(texting is /.test((document.querySelector('#pfTexts') || {}).innerText || '')); await p.waitForTimeout(2900);
          const w = await body(); expect(/Their texts are back on, but none go to anyone while texting is switched off or paused\./.test(w) && !/They get one when/.test(w) && !(await side(p)), '078: turned back on while texts are ' + (set.texts_on ? 'held' : 'off') + ': none promised');
        }
        await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.offer_settings[0], { texts_on: true, texts_replies_starved_at: null }); localStorage.setItem('mockdb', JSON.stringify(d)); });
        // never checked: no button, and the database refuses it too
        expect((await dbOf()).report_texts.find(x => x.id === 'RT2').checked_at === null, '078: the stopped one that was never checked');
        await p.goto(PB + 'leads/L3'); await p.waitForSelector('#ldReport'); await p.waitForTimeout(400);
        expect(/Rbhill, stopped/.test(await txt(p, '#pfTexts')) && !(await p.$('[data-rstxstart]')), '078: a number never checked: no button');
        const no = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); return sb.rpc('agent_report_text_start', { p_signup: 'S2' }); }); expect(no && no.error && /never checked/.test(no.error.message), '078: and it is refused: ' + JSON.stringify(no && no.error));
      }
      // Tim changes the person's name from the panel (072: the pen on Name opens the name editor in place): the person record takes it,
      // the report's own words stay as typed, and the editor says so
      {
        await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1000);
        expect(!!(await p.$('#ppCard [data-pen="names"][aria-label="Change name"]')) && !(await p.$('#ppEd')) && !(await p.$('#ppNameBtn')), scheme + ': name: a pen on Name, no editor open (the old Change name button is gone)');
        expect(await p.$('#ppAddM') && await p.$('#ppMSave') && await p.$('[data-pen="m:M1"]'), scheme + ': phone and email can still be added, and each changed with its pen');
        await p.click('#ppCard [data-pen="names"][aria-label="Change name"]');
        expect(await p.inputValue('#ppNFirst') === 'Robin' && await p.inputValue('#ppNLast') === 'Rbtest', scheme + ': name: the shown name split into first and last: ' + await p.inputValue('#ppNFirst') + '/' + await p.inputValue('#ppNLast'));
        expect((await txt(p, '#ppEd')).includes('From the sales report: they typed "Robin Rbtest". That stays on their report.'), scheme + ': name: the typed-name note: ' + await txt(p, '#ppEd'));
        await p.fill('#ppNFirst', '   '); await p.fill('#ppNLast', ''); await p.click('#ppNSave'); await p.waitForTimeout(300);
        const dbE = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
        expect(dbE.crm_contacts.find(x => x.id === 'C1').display_name === 'Robin Rbtest' && /Add their name/.test(await txt(p, '#ppEd')), scheme + ': name: an empty name is refused and nothing changes: ' + await txt(p, '#ppEd'));
        const mockRefused = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); const r = await sb.rpc('agent_contact_save', { p_contact: 'C1', p: { name: '  ' } }); const r2 = await sb.rpc('agent_contact_save', { p_contact: 'C1', p: { names: { first: ' ', last: '' } } }); return [r.error && r.error.message, r2.error && r2.error.message].join('|'); });
        expect(/^Add their name\|Add their name$/.test(mockRefused || ''), scheme + ': name: the database refuses an empty name too: ' + mockRefused);
        await p.click('#ppEd [data-edcancel]'); await p.click('#ppCard [data-pen="names"][aria-label="Change name"]');
        expect(!/Add their name/.test(await txt(p, '#ppEd')) && await p.inputValue('#ppNFirst') === 'Robin', scheme + ': name: Cancel then the pen again: no old error left, the current name back: ' + await txt(p, '#ppEd'));
        await p.fill('#ppNFirst', 'Robyn'); await p.fill('#ppNLast', 'Rbchanged');
        expect(!(await side(p)), scheme + ': name: editor open, no sideways scroll at 390');
        await p.screenshot({ path: 'sales_report_lead_name_open_' + scheme + '.png', fullPage: true });
        await p.click('#ppNSave'); await p.waitForFunction(() => { const t = document.querySelector('#ppCard [data-fact="names"]'); return t && t.innerText.includes('Saved.'); }); await p.waitForTimeout(300);
        expect(/Robyn Rbchanged/.test(await txt(p, '#ppCard')) && !(await p.$('#ppEd')), scheme + ': name: the panel shows the new name, the editor shut');
        expect(await p.evaluate(() => { const n = document.querySelector('#ppCard [data-fact="names"] .btn-note'); return !!n && !n.hidden && n.textContent === 'Saved.'; }), scheme + ': name: "Saved." shows at the Name tile');
        const after = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
        const c1 = after.crm_contacts.find(x => x.id === 'C1');
        expect(c1.display_name === 'Robyn Rbchanged' && c1.first_name === 'Robyn' && c1.last_name === 'Rbchanged', scheme + ': name: the person record has it, first and last too');
        expect((after.crm_contact_changes || []).some(x => x.contact_id === 'C1' && x.what === 'names' && x.label === 'Name: Robin Rbtest to Robyn Rbchanged'), scheme + ': name: the change is kept');
        const su = after.report_signups.find(x => x.id === 'S1');
        expect(su.first_name === 'Robin' && su.last_name === 'Rbtest' && su.email === 'rb-robin@example.com', scheme + ': name: report_signups untouched');
        expect(/Robin Rbtest/.test(await txt(p, '#pfTexts')), scheme + ': name: "From the sales report" still shows what they typed: ' + await txt(p, '#pfTexts'));
        expect(!(await side(p)), scheme + ': name: saved, no sideways scroll at 390');
        await p.screenshot({ path: 'sales_report_lead_name_saved_' + scheme + '.png', fullPage: true });
        await p.goto(PB + 'people/C1'); await p.waitForTimeout(1000);
        expect(/Robyn Rbchanged/.test(await txt(p, '#ppCard')) && !!(await p.$('#ppCard [data-pen="names"]')), scheme + ': name: the person page shows the new name and the same pen');
        expect(!(await side(p)), scheme + ': name: the person page, no sideways scroll at 390');
      }
      // 078: a sign-up from the sale texts' own page: no email, where it came in, its texts named; and one not opened yet, among Waiting to open
      await p.evaluate(at => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_signups.find(x => x.id === 'S2'), { email: null, way_in: 'texts_page', tag: 'facebook', wants_update: false, email_ask: 'rbasked@example.com', email_asked_at: at, email_proven_at: null });
        d.report_signups.push({ id: 'S9', first_name: 'Morgan', last_name: 'Rbtexter', email: null, mobile: '029 9999 9919', way_in: 'texts_panel', via: 'print', tag: 'sign', created_at: at, last_sent_at: at, opened_at: null, open_count: 0, suburbs_viewed: [], wants_update: false, consent: false });
        d.text_log.push({ id: 'TL78', to_norm: '+642999999903', body: 'You\'re already getting home sale texts in Rbhill.', purpose: 'report_again', ref_kind: 'report_texts', ref_id: 'RT2', status: 'sent', error: null, created_at: at }); localStorage.setItem('mockdb', JSON.stringify(d)); }, ago(1));
      await p.goto(PB + 'leads/L3'); await p.waitForSelector('#ldReport'); await p.waitForTimeout(400);
      const f78 = await txt(p, '#pfTexts');
      expect(/Sale texts page \(facebook\)/.test(f78) && /Not given: they signed up for the sale texts with a mobile only/.test(f78) && !/mailto:|null/.test(await p.innerHTML('#ldReport')) && /Signed up again · sent/.test(f78), scheme + ': 078 a sign-up with no email: ' + f78);
      expect(/Asked for the full report by email \d+ \w+( \d{4})?, not opened yet/.test(f78) && !/rbasked/.test(await p.innerHTML('#ldReport')) && /Opened their link/.test(f78), scheme + ': 078 the full report asked for by email, not opened yet: said, without the email itself: ' + f78);
      // 079: what they said of owning a home, in plain words; nothing when they weren't asked
      expect(!/Owns a home/.test(f78), scheme + ': 079 not asked: nothing shown: ' + f78);
      for (const [home, away, want] of [['in Rbvale', null, 'in Rbvale'], ['in Dunedin', null, 'in Dunedin'], ['elsewhere', null, 'elsewhere in Dunedin'], ['no', null, 'not in Dunedin'], ['no', 'no', 'not in Dunedin'], ['no', 'yes', 'somewhere else'], [null, 'yes', 'somewhere else'], ['in Rbvale', 'yes', 'in Rbvale'], [null, null, null]]) {
        await p.evaluate(([h, a]) => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_signups.find(x => x.id === 'S2'), { own_home: h, own_away: a }); localStorage.setItem('mockdb', JSON.stringify(d)); }, [home, away]);
        await p.goto(PB + 'leads/L3'); await p.waitForSelector('#ldReport'); await p.waitForTimeout(300);
        const said = await p.evaluate(() => { const e = [...document.querySelectorAll('#ldReport .pf-fact')].find(x => x.querySelector('.k').textContent === 'Owns a home'); return e ? e.querySelector('.v').textContent : null; });
        expect(said === want, scheme + ': 079 ' + [home, away] + ': ' + said); if (want === 'elsewhere in Dunedin') { expect(!(await side(p)), scheme + ': 079 no sideways scroll'); await p.locator('#pfTexts').screenshot({ path: 'sales_report_lead_owns_' + scheme + '.png' }); }
      }
      expect(!(await side(p)), scheme + ': 078 no sideways scroll'); await p.locator('#pfTexts').screenshot({ path: 'sales_report_lead_texts_page_' + scheme + '.png' });
      await p.goto(PB + 'leads'); await p.waitForTimeout(800); await p.click('[data-ldtab="report"]'); await p.waitForSelector('#ldWaits');
      const w78 = await txt(p, '#ldWaits');
      expect(/Morgan Rbtexter/.test(w78) && /Sale texts panel on the report, printed QR code \(sign\)/.test(w78) && /anyone can type a mobile\./.test(w78), scheme + ': 078 waiting to open, from the panel: ' + w78);
      // a first text that has not gone: said, with what happens next; one that went: nothing said
      const RT = { id: 'RT9', signup_id: 'S9', kind: 'sold', suburb: 'Rbhill', suburbs: ['Rbhill'], mobile: '029 9999 9919', mobile_e164: '+642999999919', status: 'waiting' }, G = (id, status, error) => ({ id, to_norm: '+642999999919', body: 'Rb', purpose: 'report_first', ref_kind: 'report_texts', ref_id: 'RT9', status, error, created_at: ago(1) });
      const NO = 'MessageMedia said 403: rb';
      for (const [logs, want] of [[[], /First text not sent yet: it should go in the morning\./], [[G('a', 'failed', 'Not sent: rb')], /First text not sent yet/], [[G('a', 'failed', NO)], /First text not sent: the texting company refused it\. It is tried again in the morning\./],
        [[G('a', 'failed', NO), G('b', 'failed', NO), G('c', 'failed', NO)], /refused it 3 times, so it is not tried again\./], [[G('a', 'failed', NO), G('b', 'sent', null)], null], [[G('a', 'unknown', 'Rb')], null],
        // stopped since: no morning text is promised
        [[G('a', 'failed', NO), Object.assign(G('s', 'note', null), { purpose: 'stop', ref_kind: null })], /First text not sent: this number has stopped our texts, so none goes\./]]) {
        await p.evaluate(([t, l]) => { const d = JSON.parse(localStorage.getItem('mockdb')); d.report_texts = d.report_texts.filter(x => x.id !== t.id).concat(t); d.text_log = d.text_log.filter(x => x.ref_id !== 'RT9').concat(l); localStorage.setItem('mockdb', JSON.stringify(d)); }, [RT, logs]);
        await p.goto(PB + 'leads'); await p.waitForTimeout(600); if (await p.$('[data-ldtab="report"][aria-pressed="false"]')) await p.click('[data-ldtab="report"]'); await p.waitForSelector('#ldWaits [data-rswait="S9"]'); const w = await txt(p, '#ldWaits [data-rswait="S9"]');
        expect(want ? want.test(w) : !/First text/.test(w), scheme + ': 078 waiting to open, its first text ' + JSON.stringify(logs.map(x => x.status)) + ': ' + w); expect(!(await side(p)), scheme + ': 078 waiting to open: no sideways scroll');
        if (logs.length === 3) await p.locator('#ldWaits').screenshot({ path: 'sales_report_waiting_unsent_' + scheme + '.png' });
      }
      // 110: in straight from the form: a lead at once, the email only typed. "Email not confirmed" with it on the lead's page, its tile, its row
      // and Needs you; as text, never a mailto, never on the person; all of it gone once their emailed link is opened
      await p.evaluate(([a, b]) => { const d = JSON.parse(localStorage.getItem('mockdb'));
        d.crm_contacts.push({ id: 'C5', kind: 'person', display_name: 'Alex Rbinstant', status: 'active', relationship: 'lead', marketing_consent: 'unknown', aml_status: 'none', created_at: a, updated_at: a });
        d.leads.push({ id: 'L5', kind: 'buyer', status: 'open', place: '', property_id: null, contact_id: 'C5', came_from: 'Dunedin sales report, online', link: '', told_by: '', said: '', notes: '', connected_at: null, created_at: a, updated_at: a, created_by: 'sales report' });
        d.lead_people.push({ id: 'LP5', lead_id: 'L5', contact_id: 'C5', part: 'buyer', connect_first: true, created_at: a });
        d.person_links.push({ id: 'PL5', contact_id: 'C5', source: 'lead', source_id: 'L5', property_id: null, role: null, matched_by: 'new' });
        d.crm_tasks.push({ id: 'T5', title: 'Call Alex', due_at: a, done_at: null, contact_id: 'C5', property_id: null, lead_id: 'L5', source: 'report_trail:1', created_at: a, updated_at: a });
        d.report_signups.push({ id: 'S5', first_name: 'Alex', last_name: 'Rbinstant', email: null, email_ask: 'rb-typed.with.a.long.name@example.com', instant_at: a, email_proven_at: null, mobile: null, mainly: null, wants_update: false, consent: false, via: 'online', way_in: 'report', tag: 'website',
          created_at: a, opened_at: a, last_opened_at: b, open_count: 1, contact_id: 'C5', lead_id: 'L5', suburbs_viewed: ['saint-clair'], address: '', timing: null });
        localStorage.setItem('mockdb', JSON.stringify(d)); }, [ago(30), ago(29)]);
      const TYPED = 'rb-typed.with.a.long.name@example.com', NOTC = 'Email not confirmed: ' + TYPED;
      const views = async nm => { const v = {};
        await p.goto(PB); await p.waitForFunction(() => /Call Alex/.test((document.querySelector('#pNeeds') || {}).innerText || '')); v.needs = await p.$$eval('#pNeeds li', ls => (ls.find(l => /Call Alex/.test(l.innerText)) || {}).innerText || ''); v.s1 = await side(p);
        await p.goto(PB + 'leads'); await p.waitForSelector('li[data-lead="L5"]'); v.row = await txt(p, 'li[data-lead="L5"]'); v.other = await txt(p, 'li[data-lead="L1"]'); v.s2 = await side(p);
        await p.evaluate(() => localStorage.setItem('mreLeadsView', '{"view":"tiles"}')); await p.goto(PB + 'leads'); await p.waitForSelector('li.lt[data-lead="L5"]'); v.tile = await txt(p, 'li.lt[data-lead="L5"]'); v.tileOther = await txt(p, 'li.lt[data-lead="L1"]'); v.s3 = await side(p);
        await p.locator('li.lt[data-lead="L5"]').screenshot({ path: 'sales_report_' + nm + '_tile_' + scheme + '.png' });
        await p.evaluate(() => localStorage.setItem('mreLeadsView', '{"view":"list"}'));
        await p.goto(PB + 'leads/L5'); await p.waitForSelector('#ldReport'); await p.waitForTimeout(400); v.open = await p.evaluate(() => { const f = document.querySelector('#ldReport'), o = f.open; f.open = true; return o; }); v.page = await txt(p, '#ldReport'); v.html = await p.innerHTML('#main'); v.rest = (await txt(p, '#main')).replace(v.page, ''); v.s4 = await side(p);
        await p.locator('#ldReport').screenshot({ path: 'sales_report_' + nm + '_lead_' + scheme + '.png' }); return v; };
      const v1 = await views('typed');
      expect(v1.needs.includes(NOTC) && v1.row.includes(NOTC) && v1.tile.includes(NOTC) && v1.page.includes(NOTC), scheme + ': 110 "Email not confirmed" with the typed email on Needs you, the row, the tile and the lead: ' + JSON.stringify([v1.needs, v1.row, v1.tile, v1.page]));
      expect(/This is what they typed\. It becomes their email here once they open the link we sent to it\./.test(v1.page) && /Opened the report/.test(v1.page) && !/Not given/.test(v1.page), scheme + ': 110 the lead says it is only typed: ' + v1.page); expect(v1.open, scheme + ': 110 and that is open on their page, not folded away');
      expect(!/mailto:/.test(v1.html) && !v1.rest.includes(TYPED), scheme + ': 110 the typed email is text only: no link to write to it, and nowhere else on the page');
      expect(!/not confirmed/.test(v1.other + v1.tileOther) && !v1.s1 && !v1.s2 && !v1.s3 && !v1.s4, scheme + ': 110 a confirmed lead says nothing; no sideways scroll: ' + JSON.stringify([v1.s1, v1.s2, v1.s3, v1.s4]));
      await p.evaluate(e => { const d = JSON.parse(localStorage.getItem('mockdb')); Object.assign(d.report_signups.find(x => x.id === 'S5'), { email: e, email_ask: null, email_proven_at: new Date().toISOString() });
        d.crm_contact_methods.push({ id: 'M9', contact_id: 'C5', kind: 'email', value: e, value_norm: e, is_primary: true, got: 'given', source: 'lead' }); localStorage.setItem('mockdb', JSON.stringify(d)); }, TYPED);
      const v2 = await views('confirmed');
      expect(!/not confirmed/i.test(v2.needs + v2.row + v2.tile + v2.page) && v2.html.includes('mailto:' + TYPED) && /Call Alex/.test(v2.needs), scheme + ': 110 once the link is opened it is gone, and the email is theirs: ' + JSON.stringify([v2.needs, v2.row, v2.tile, v2.page]));
      // 110: other phones that typed this lead's email: under the lead's own sign-up, marked not confirmed, with what each gave, a call whose email
      // to Tim failed, and its texts, which he can stop and turn back on. One that gave nothing under the same name is not listed; one that
      // opened the link is theirs. Another name is listed at once, by that name, and stays someone else once it has opened the link
      await p.evaluate(([e, a, b, w]) => { const d = JSON.parse(localStorage.getItem('mockdb')), R = (id, last, o) => Object.assign({ id, first_name: 'Alex', last_name: last, email: null, email_ask: e, instant_at: a, email_proven_at: null, repeat_of: 'S5', mobile: null, mainly: null, wants_update: false, consent: false, via: 'print', way_in: 'report', tag: 'sign',
          created_at: a, opened_at: a, last_opened_at: a, open_count: 1, contact_id: null, lead_id: null, suburbs_viewed: [], address: '', timing: null, more_at: null }, o || {});
        d.report_signups.push(R('S6', 'RB instánt', { more_at: b, address: '9 Rbother Street, Rbvale', timing: 'soon', call_asked_at: b, call_mail_error: 'SMTP down' }), R('S7', 'Rbinstant'), R('S8', 'Rbinstant', { email_proven_at: b }),
          R('SA', 'Rbpartner', { first_name: 'Sam' }), R('SB', 'Rbflatmate', { first_name: 'Kim', email_proven_at: b, more_at: b, address: '12 Rbflat Street, Rbvale', consent: true, consent_at: b, consent_words: 'Rb update words' }));
        d.report_texts.push({ id: 'RT6', signup_id: 'S6', kind: 'sold', suburb: 'Rbvale', suburbs: ['Rbvale'], mobile: '029 9999 9906', mobile_e164: '+642999999906', status: 'checked', consent_words: w, consent_at: a, asked_at: a, checked_at: a, stopped_at: null, stop_how: null });
        d.report_texts.push({ id: 'RT8', signup_id: 'S8', kind: 'sold', suburb: 'Rbvale', suburbs: ['Rbvale'], mobile: '029 9999 9908', mobile_e164: '+642999999908', status: 'checked', consent_words: w, consent_at: a, asked_at: a, checked_at: a, stopped_at: null, stop_how: null });
        localStorage.setItem('mockdb', JSON.stringify(d)); }, [TYPED, ago(20), ago(19), TXW]);
      await p.goto(PB + 'leads/L5'); await p.waitForSelector('[data-rsother="S6"]');
      const own = await txt(p, '#ldReport > .pf-facts'), o6 = await txt(p, '[data-rsother="S6"]'), o8 = await txt(p, '[data-rsother="S8"]'), ids = await p.$$eval('#ldReport [data-rsother]', l => l.map(x => x.dataset.rsother));
      const [oA, oB] = await Promise.all(['SA', 'SB'].map(async x => (await txt(p, `[data-rsother="${x}"]`)).replace(/\s+/g, ' ').trim()));
      expect(ids.join() === 'S6,S8,SA,SB' && !/RB instánt|Rbpartner|Rbflat|9 Rbother|9906/.test(own), scheme + ': 110 other phones: after the lead\'s own, those that gave something or have another name: ' + ids);
      expect(/^Another phone, not confirmed/.test(o6) && /so it may not be them/.test(o6) && /Alex RB instánt/.test(o6) && o6.includes(TYPED) && /9 Rbother Street, Rbvale/.test(o6) && /In the next 6 months/.test(o6) && /, the email to you failed/.test(o6) && /029 9999 9906 \(checked by text\)/.test(o6) && /Rbvale, on since /.test(o6) && !/Market update|Lives in|mailto/.test(o6 + await p.innerHTML('[data-rsother="S6"]')),
        scheme + ': 110 another phone: what it gave, the call email that failed, its texts: ' + o6);
      // 105: What they get from you lists the texts of phones known to be theirs; one not known to be them has its own in the fold only
      const gets = await p.$$eval('#pfTexts .pf-txt', l => l.map(x => x.dataset.signup).join()); expect(gets === 'S8' && !/Texts/.test(o8.replace(/Anything shown.*above\./, '')), scheme + ': 110 on What they get from you: ' + gets + ' ' + o8);
      expect(/^Another phone of theirs/.test(o8) && /so it is them\. Anything shown here is this phone.s own/.test(o8) && /029 9999 9908/.test(o8) && !/not confirmed/.test(o8), scheme + ': 110 a phone that opened the link: ' + o8);
      expect(/^Sam Rbpartner, not confirmed Gave this lead's email under another name on another phone, and has not opened the link/.test(oA) && oA.includes(TYPED + ' (typed)') && !/Market update/.test(oA), scheme + ': 110 another name, nothing else given: ' + oA);
      expect(/^Kim Rbflatmate, confirmed Gave this lead's email under another name on another phone, and has opened the link/.test(oB) && oB.includes(TYPED + ' (confirmed)') && /12 Rbflat Street, Rbvale/.test(oB) && /Market update Said yes on their report, .*Rb update words/.test(oB) && !/not confirmed|so it is them/.test(oB), scheme + ': 110 another name, confirmed: ' + oB);
      expect(!(await side(p)), scheme + ': 110 other phones: no sideways scroll'); await p.locator('#ldReport').screenshot({ path: 'sales_report_other_phone_' + scheme + '.png' });
      const B6 = '[data-rsother="S6"] ', rt6 = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')).report_texts.find(x => x.id === 'RT6'));
      // 110: its texts joined the sign-up's since the page was opened: one sentence, whichever button, and nothing changes
      const gone = on => p.evaluate(on => { window.__mockDB.report_texts.forEach(x => { if (on ? x.signup_id === 'S6x' : x.id === 'RT6') x.signup_id = on ? 'S6' : 'S6x'; }); }, on);
      const stale = async (btn, l) => { await gone(false); await p.click(B6 + btn); await p.click(B6 + btn); await p.waitForFunction(() => /This page is out of date\. Reload it and try again\./.test(document.body.innerText)); expect(!/No texts for them|never checked, so/.test(await p.innerText('body')), scheme + ': 110 out of date, ' + l); await gone(true); await p.reload(); await p.waitForSelector('[data-rsother="S6"]'); };
      await stale('[data-rstxstop]', 'stop');
      await p.click(B6 + '[data-rstxstop]'); await p.click(B6 + '[data-rstxstop]'); await p.waitForFunction(s => /asked us to stop texting it/.test((document.querySelector(s) || {}).innerText || ''), B6);
      expect((await rt6()).status === 'stopped' && (await rt6()).stop_how === 'tim', scheme + ': 110 Tim stops another phone\'s texts');
      await stale('[data-rstxstart]', 'turn back on');
      await p.click(B6 + '[data-rstxstart]'); await p.click(B6 + '[data-rstxstart]'); await p.waitForFunction(s => /Rbvale, on since /.test((document.querySelector(s) || {}).innerText || ''), B6);
      expect((await rt6()).status === 'checked' && !(await rt6()).stopped_at, scheme + ': 110 and turns them back on');
      // 110: a second number from the phone that signed up is not "another phone", confirmed or not; and a text that did not go, because whoever has
      // the number has stopped these texts, says so
      const comp = proven => p.evaluate(([e, a, w, b]) => { const d = JSON.parse(localStorage.getItem('mockdb')); d.report_signups = d.report_signups.filter(x => x.id !== 'SC'); d.report_texts = d.report_texts.filter(x => x.id !== 'RTC'); d.text_log = (d.text_log || []).filter(x => x.id !== 'TLC');
        d.report_signups.push({ id: 'SC', first_name: 'Alex', last_name: 'Rbinstant', email: null, email_ask: e, instant_at: a, email_proven_at: b, repeat_of: 'S5', via: 'online', way_in: 'report', tag: '', created_at: a, opened_at: a, suburbs_viewed: [], address: '' }); d.report_signups.find(x => x.id === 'S5').texts_row = 'SC';
        d.report_texts.push({ id: 'RTC', signup_id: 'SC', kind: 'sold', suburb: 'Rbvale', suburbs: ['Rbvale'], mobile: '029 9999 9911', mobile_e164: '+642999999911', status: 'waiting', consent_words: w, consent_at: a, asked_at: a, checked_at: null, stopped_at: null, stop_how: null });
        d.text_log.push({ id: 'TLC', to_norm: '+642999999911', body: 'No text went: whoever has this number has stopped these texts.', purpose: 'report_first', status: 'note', ref_kind: 'report_texts', ref_id: 'RTC', error: null, created_at: a }); localStorage.setItem('mockdb', JSON.stringify(d)); }, [TYPED, ago(18), TXW, proven ? ago(17) : null]);
      for (const proven of [false, true]) { await comp(proven); await p.goto(PB + 'leads/L5'); await p.waitForSelector('[data-rsother="SC"]'); const oC = (await txt(p, '[data-rsother="SC"]')).replace(/\s+/g, ' ').trim(), oT = (proven ? await txt(p, '#pfTexts .pf-txt[data-signup="SC"]') : oC).replace(/\s+/g, ' ');   // 105: once it is known to be theirs, its texts are on What they get from you
        expect(/^Another number from the phone that signed up The phone that signed up gave this mobile after another was given through the link we emailed, so both are kept\./.test(oC) && (proven ? /both numbers are theirs, and stopping the texts on their report stops both\./ : /has not opened the link itself yet, so this number may not be theirs\./).test(oC) && /029 9999 9911/.test(oC) && !/another phone|not confirmed|\(typed\)/i.test(oC), scheme + ': 110 a second number from the same phone: ' + oC);
        expect(/waiting \(no text went: whoever has this number has stopped these texts\)/.test(oT) && /First text · not sent/.test(oC) && !/sending|texted, not tapped/.test(oC) && !(await side(p)), scheme + ': 110 a text that did not go says so: ' + oT + ' ' + oC); }
      await p.locator('[data-rsother="SC"]').screenshot({ path: 'sales_report_second_number_' + scheme + '.png' });
      // 110: two goals joined, their two sign-ups on one lead, the same email confirmed on one: nowhere does it say "Email not confirmed". A
      // different email, really not confirmed, still says so
      const two = async e => { await p.evaluate(e => { const d = JSON.parse(localStorage.getItem('mockdb')), n = Object.assign({}, d.report_signups.find(x => x.id === 'S5'), { id: 'S9B', email: null, email_proven_at: null, last_name: 'Rbinstant', contact_id: 'C5', lead_id: 'L5', email_ask: e, created_at: new Date().toISOString() });
        d.report_signups = d.report_signups.filter(x => x.id !== 'S9B' && x.repeat_of !== 'S5').concat(n); localStorage.setItem('mockdb', JSON.stringify(d)); }, e); return views('joined'); };
      const v3 = await two(TYPED); expect(![v3.needs, v3.row, v3.tile, v3.page].some(x => /not confirmed/i.test(x)) && v3.html.includes('mailto:' + TYPED) && /\(confirmed on another sign-up on this lead\)/.test(v3.page) && !/mobile only/.test(v3.page), scheme + ': 110 two goals joined, one confirmed: ' + JSON.stringify([v3.needs, v3.row, v3.tile, v3.page]));
      const v4 = await two('rb-other-typed@example.com'); expect([v4.needs, v4.row, v4.tile, v4.page].every(x => x.includes('Email not confirmed: rb-other-typed@example.com')), scheme + ': 110 and another email that is not confirmed still says so: ' + JSON.stringify([v4.needs, v4.row, v4.tile, v4.page]));
      // nobody but Tim reads the sign-ups
      await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-1', email: 'rb-vendor@example.com' } }))); await p.goto(PB); await p.waitForTimeout(600);
      const r = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); return sb.rpc('agent_report_signups', { p_lead: 'L1' }); });
      expect(r && r.error, scheme + ': a vendor is refused the sign-ups');
      const r2 = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); return sb.rpc('agent_report_text_stop', { p_signup: 'S2' }); });
      expect(r2 && r2.error, scheme + ': (review) a vendor is refused Tim\'s stop');
      const r3 = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); return sb.rpc('agent_report_text_start', { p_signup: 'S1' }); });
      expect(r3 && r3.error && /Agent only/.test(r3.error.message), scheme + ': 078 a vendor is refused turning texts back on: ' + JSON.stringify(r3));
      await ctx.close();
    }
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
