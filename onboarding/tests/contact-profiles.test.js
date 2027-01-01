// 072, Contact profiles (onboarding/CONTACT-PROFILES-PLAN.md, section C), against the mock database with invented people only ("Sam
// Ritchie", "Aroha Bennett", example.nz emails, 021 000 0000 numbers), at 390 px in light and dark: every pen and its editor (in place
// under its fact, one at a time, Escape and Cancel close it), the name split, the typed-name note, the copies onto the property file and
// their toast, the sign-in email confirm (with and without a sent appraisal), the refusals (another person's email linking to them, a
// sign-in email's removal, an agreement in progress, a joint legal name), Main and Opted out, temperature, how you met, emails from
// you, adding and removing someone around them (from People, someone new, a doubt refused with the person offered), the Changes fold
// with Undo (copies put back, the sign-in confirm again) and its refusal, the lead page's line to their page, no sideways scroll, and
// signed paperwork and signature pads untouched. Review round 2: an email on someone else's record refused for an add and for the Undo of
// a removal (each with the link to them), the Undo of taking off someone archived since refused, and an email copy leaving a row whose
// link waits on "The same email belongs to more than one person" (the question says so). Review round 3: emptying the legal name of
// someone on a property file refused in place; no Undo shown for an email change or removal whose old email is on someone else's record
// (shown again once they are archived), and an Undo offered before that happened refused with the link. Screenshots: tests/out/contact_profiles_*.
const plus = require('./add-kit.js');
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const ago = h => new Date(Date.now() - h * 3600e3).toISOString();
const AGENT = 'agent-test@example.com';
const PA = '7 Rbcalm Street, Rbvale', PB2 = '9 Rbquiet Road, Rbhill', PC = '3 Rbbusy Lane, Rbtown';
const HOST = 'Ana <b>"Rb" & \'Co\'</b>', HOST2 = 'Ana <u>Rb</u> "Co"';   // HOST2 has no "&": a new name with one reads as two people
const prop = (id, address) => ({ id, address, stage: 'agreement', stage_at: ago(500), title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, created_at: ago(500), updated_at: ago(500) });
const person = (id, name, x) => Object.assign({ id, kind: 'person', display_name: name, legal_name: null, preferred_name: null, relationship: 'contact', temperature: 'dormant', marketing_consent: 'unknown', lead_source: 'lead', status: 'active', aml_status: 'none', created_at: ago(600), updated_at: ago(600) }, x || {});
const meth = (id, cid, kind, value, x) => Object.assign({ id, contact_id: cid, kind, label: null, value, value_norm: kind === 'email' ? value : value.replace(/[^0-9]/g, ''), is_primary: true, opted_out_at: null, got: 'given', source: 'lead', created_at: ago(600) }, x || {});
const seed = () => ({
  properties: [prop('P1', PA), prop('P2', PB2), prop('P3', PC)],
  property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Samuel Ritchie', pref_name: 'Sam', email: 'sam.ritchie@example.nz', phone: '021 000 0001', role: 'owner', source: 'agreement', name_from: 'agreement', user_id: null, created_at: ago(500), updated_at: ago(500) },
    { id: 'PP2', property_id: 'P2', position: 1, legal_name: 'Aroha Bennett', pref_name: '', email: 'aroha@example.nz', phone: '', role: 'owner', source: 'agent', name_from: 'agent', user_id: null, created_at: ago(400), updated_at: ago(400) }],
  // Sam's agency agreement is signed (its people and signature never change); Mere's is a draft still to sign
  agreements: [{ id: 'AG1', property_id: 'P1', address: PA, ref: 'MRE-2026-1001', status: 'countersigned', config: {}, answers: {}, legal: {}, agreement_version: 'v3.15-26102026', created_at: ago(450), updated_at: ago(450) },
    { id: 'AG3', property_id: 'P3', address: PC, ref: 'MRE-2026-1003', status: 'draft', config: {}, answers: {}, legal: {}, agreement_version: 'v3.15-26102026', created_at: ago(20), updated_at: ago(20) }],
  agreement_people: [{ id: 'AP1', agreement_id: 'AG1', position: 1, legal_name: 'Samuel Ritchie', pref_name: 'Sam', email: 'sam.ritchie@example.nz', phone: '021 000 0001', signed_at: ago(440), user_id: null },
    { id: 'AP3', agreement_id: 'AG3', position: 1, legal_name: 'Mere Tane', pref_name: '', email: 'mere@example.nz', phone: '', signed_at: null, user_id: null }],
  signatures: [{ id: 'SG1', agreement_id: 'AG1', person_id: 'AP1', role: 'vendor', signed_at: ago(440), image: 'data:image/png;base64,AAAA', fingerprint: 'rbfp-0001' }],
  agreement_events: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [],
  crm_contacts: [person('C1', 'Sam Ritchie', { legal_name: 'Samuel Ritchie', lead_source: 'property_people' }), person('C2', 'Aroha Bennett', { legal_name: 'Aroha Bennett', relationship: 'lead', lead_source: 'property_people' }),
    person('C3', 'Kiri Walker'), person('C4', 'Lee Morgan'), person('C5', 'Pat Doubt'), person('C6', 'Mere Tane', { legal_name: 'Mere Tane', lead_source: 'agreement_people' }),
    // (review) a name made of the characters a page could mistake for its own markup: it must show as text everywhere
    person('C7', HOST)],
  crm_contact_methods: [meth('M1', 'C1', 'email', 'sam.ritchie@example.nz', { source: 'property_people' }), meth('M2', 'C1', 'mobile', '021 000 0001', { source: 'property_people' }),
    meth('M3', 'C1', 'email', 'sam.other@example.nz', { is_primary: false, created_at: ago(300) }), meth('M4', 'C2', 'email', 'aroha@example.nz', { source: 'property_people' }),
    meth('M5', 'C3', 'email', 'kiri@example.nz'), meth('M6', 'C5', 'email', 'pat@example.nz'), meth('M7', 'C6', 'email', 'mere@example.nz', { source: 'agreement_people' })],
  person_links: [{ id: 'PL1', source: 'property_people', source_id: 'PP1', contact_id: 'C1', property_id: 'P1', role: 'owner', matched_by: 'email', created_at: ago(500) },
    { id: 'PL2', source: 'property_people', source_id: 'PP2', contact_id: 'C2', property_id: 'P2', role: 'owner', matched_by: 'email', created_at: ago(400) }],
  leads: [{ id: 'L2', kind: 'buyer', status: 'open', place: 'Rbhill buyer', property_id: null, contact_id: 'C2', came_from: 'Open home', link: '', told_by: '', said: '', notes: '', created_at: ago(30), updated_at: ago(30), created_by: AGENT }],
  lead_people: [{ id: 'LP2', lead_id: 'L2', contact_id: 'C2', part: 'buyer', connect_first: true, created_at: ago(30) }],
  // the appraisal Tim sent Sam (sealed, to his email); none for Aroha
  appraisal_snapshots: [{ id: 'AS1', property_id: 'P1', chain_id: '11111111-1111-4111-8111-111111111111', version: 1, recipients: [{ email: 'sam.ritchie@example.nz', name: 'Sam' }], sealed_at: ago(48), created_at: ago(48) }],
  // what Sam typed on the sales report (it stays as typed)
  report_signups: [{ id: 'S1', first_name: 'Sammy', last_name: 'Ritchie', email: 'sam.ritchie@example.nz', mobile: '', contact_id: 'C1', lead_id: null, consent: false, created_at: ago(30) },
    { id: 'S2', first_name: '<i>Ana</i>', last_name: '"Rb" & Co', email: 'ana@example.nz', mobile: '', contact_id: 'C7', lead_id: null, consent: false, created_at: ago(20) }],
  // (review) Kiri has answered Tim's questions: any email of hers not marked found reads them
  qa_answers: [{ id: 'QA1', question_key: 'motivation', property_id: null, contact_id: 'C3', value: 'Rbtest answer', source: 'tim', source_ref: null, by_vendor: false, answered_at: ago(10), recorded_by: AGENT }],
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
  try {
    for (const scheme of ['light', 'dark']) {
      const { ctx, p } = await mk(390, scheme);
      const S = scheme + ': ';
      const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
      const txt = s => p.evaluate(s => (document.querySelector(s) || {}).innerText || '', s);
      const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
      const go = async (path, ms) => { await p.goto(PB + path); await p.waitForTimeout(ms || 1000); await p.evaluate(() => { document.querySelectorAll('#pf-around').forEach(x => { x.open = true; }); }); };   // 105: around them is a fold of the page
      const pen = label => p.click(`#ppCard .pp-pen[aria-label="${label}"]`);
      const noteAt = (fact, words) => p.waitForFunction(([f, w]) => { const n = document.querySelector(`#ppCard [data-fact="${f}"] .btn-note`); return !!n && !n.hidden && n.textContent === w; }, [fact, words], { timeout: 5000 }).then(() => true, () => false);
      const said = async sel => p.evaluate(s => [...document.querySelectorAll(s + ' .btn-note')].filter(n => !n.hidden).map(n => n.textContent).join(' | '), sel);
      const rpc = (name, args) => p.evaluate(([n, a]) => window.supabase.createClient('x', 'y').rpc(n, a), [name, args]);
      await p.goto(PB);
      await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
      await go('people/C1', 1300);
      const signed0 = await db().then(d => JSON.stringify([d.agreement_people.find(x => x.id === 'AP1'), d.signatures, d.appraisal_snapshots]));

      // ── the tiles, in order, each with its pen ──
      const keys = await p.$$eval('#pfContact .pf-facts > .pf-fact > .k', ks => ks.map(k => k.childNodes[0].textContent.trim()));
      expect(keys.slice(0, 4).join('|') === 'Name|Likes to be called|Legal name|Temperature' && !keys.includes('How you met') && /How you met/.test(await txt('#pfContact .pp-adds')) && /Contact|Lead/.test(await txt('#ppRel')) && !keys.includes('Firm'), S + 'the tiles in order (no Firm until one is set): ' + keys.join('|'));
      const pens = await p.$$eval('#ppCard .pp-pen', bs => bs.map(b => b.getAttribute('aria-label')));
      expect(['Change name', 'Change what they like to be called', 'Change legal name', 'Change temperature', 'Change emails from you', 'Change email sam.ritchie@example.nz', 'Change mobile 021 000 0001', 'Change notes'].every(l => pens.includes(l)) && !(await p.$('[data-fact] .pp-pen[aria-label="Change lead or contact"]')), S + 'a pen on each fact Tim can change, none on Lead or contact: ' + pens.join('|'));
      expect((await txt('#ppCard [data-fact="consent"]')).includes('Not asked') && /Main/.test(await txt('#ppCard [data-fact="m:M1"]')) && !/Main/.test(await txt('#ppCard [data-fact="m:M3"]')), S + 'Emails from you "Not asked", Main on the main email only');
      expect(!(await side()), S + 'the person page, no sideways scroll at 390');
      await p.screenshot({ path: 'contact_profiles_page_' + scheme + '.png', fullPage: true });

      // ── names: the editor in place under the tile tapped, the shown name split, the typed-name note, the file line ──
      await pen('Change legal name');
      expect(await p.evaluate(() => { const e = document.getElementById('ppEd'); return !!e && e.previousElementSibling.querySelector('.k').textContent.trim() === 'Legal name'; }), S + 'names: the editor opens under the Legal name tile');
      expect(await p.inputValue('#ppNFirst') === 'Sam' && await p.inputValue('#ppNLast') === 'Ritchie' && await p.inputValue('#ppNLegal') === 'Samuel Ritchie' && await p.inputValue('#ppNPref') === 'Sam', S + 'names: the shown name split (first Sam, last Ritchie), the legal name and the name the file gave them filled: ' + [await p.inputValue('#ppNFirst'), await p.inputValue('#ppNLast'), await p.inputValue('#ppNPref')].join('/'));
      const ned = await txt('#ppEd');
      expect(ned.includes('From the sales report: they typed "Sammy Ritchie". That stays on their report.') && ned.includes('A legal name or a name to call them by also goes on the property file for ' + PA + '. Signed paperwork keeps what was signed.') && ned.includes('as on their ID, for paperwork') && ned.includes('for lawyers and agents'), S + 'names: the typed-name note and the property file line: ' + ned);
      expect(!(await side()), S + 'names: editor open, no sideways scroll');
      await p.screenshot({ path: 'contact_profiles_names_' + scheme + '.png', fullPage: true });
      await p.keyboard.press('Escape');
      expect(!(await p.$('#ppEd')) && await p.evaluate(() => document.activeElement && document.activeElement.getAttribute('aria-label') === 'Change legal name'), S + 'names: Escape closes it, back on the pen');
      await pen('Change temperature'); await pen('Change name');
      expect((await p.$$('#ppEd')).length === 1 && await p.evaluate(() => document.getElementById('ppEd').previousElementSibling.dataset.fact === 'names'), S + 'one editor open at a time');
      await p.fill('#ppNLegal', 'Sam and Jo Ritchie'); await p.click('#ppNSave'); await p.waitForTimeout(300);
      expect(/One person's name only/.test(await txt('#ppEd')) && (await db()).crm_contacts.find(x => x.id === 'C1').legal_name === 'Samuel Ritchie', S + 'names: a joint legal name is refused, nothing changes: ' + await txt('#ppEd'));
      // (review 3) an emptied legal name would be filled again from the property file: refused in place, nothing changes
      await p.fill('#ppNLegal', ''); await p.click('#ppNSave'); await p.waitForTimeout(300);
      expect((await txt('#ppEd')).includes('Their legal name is on the property file for ' + PA + '. Change it to the right name instead of clearing it.') && (await db()).crm_contacts.find(x => x.id === 'C1').legal_name === 'Samuel Ritchie'
        && !((await db()).crm_contact_changes || []).length, S + 'review 3: emptying the legal name of someone on a property file is refused in place, nothing changes: ' + await txt('#ppEd'));
      expect(!(await side()), S + 'review 3: the refusal, no sideways scroll');
      await p.fill('#ppNLegal', 'Samuel James Ritchie'); await p.fill('#ppNPref', 'Sammy'); await p.fill('#ppNFirm', '');
      await p.click('#ppNSave');
      const copyMsg = 'Saved. Also changed on the property file for ' + PA + '.';
      expect(await noteAt('names', copyMsg), S + 'names: the toast at the Name tile says the copy went on the property file: ' + await said('#ppCard'));
      let d = await db(); const c1 = d.crm_contacts.find(x => x.id === 'C1'), pp1 = d.property_people.find(x => x.id === 'PP1');
      expect(c1.first_name === 'Sam' && c1.last_name === 'Ritchie' && c1.legal_name === 'Samuel James Ritchie' && c1.preferred_name === 'Sammy' && c1.display_name === 'Sam Ritchie', S + 'names: the person has them: ' + JSON.stringify(c1));
      expect(pp1.legal_name === 'Samuel James Ritchie' && pp1.name_from === 'tim' && pp1.pref_name === 'Sammy' && d.person_links.find(x => x.id === 'PL1').matched_by === 'email' && pp1.contact_id === 'C1', S + 'names: copied onto the property file row (as Tim\'s), still Sam\'s, its link\'s match as it was (review): ' + JSON.stringify([pp1, d.person_links.find(x => x.id === 'PL1')]));
      const chN = d.crm_contact_changes.find(x => x.contact_id === 'C1' && x.what === 'names');
      expect(chN && chN.label === 'First and last name: none to Sam / Ritchie; Likes to be called: Sam to Sammy; Legal name: Samuel Ritchie to Samuel James Ritchie' && chN.copies.length === 3, S + 'names: one change kept, with its copies: ' + JSON.stringify(chN && [chN.label, chN.copies]));
      expect((await txt('#ppCard [data-fact="names"]')).includes('Sam Ritchie') && (await txt('#ppCard')).includes('Samuel James Ritchie') && (await txt('#ppCard')).includes('Sammy'), S + 'names: the tiles show them');

      // ── temperature ──
      await pen('Change temperature');
      expect((await p.$$eval('#ppEd input[name="ppTempV"]', xs => xs.map(x => x.parentElement.textContent.trim()))).join('|') === 'Dormant|Warming|Has a timeframe|In a transaction', S + 'temperature: the four chips');
      await p.click('#ppEd label.chip:has(input[value="warming"])'); await p.click('#ppTSave');
      expect(await noteAt('temp', 'Saved.') && (await txt('#ppTemp')) === 'Warming', S + 'temperature: saved, the tile says Warming');

      // ── how you met: a chip is needed; a date and a note; Clear ──
      await plus(p, '.pp-adds [data-pen="how"]');   // 105: a blank fact waits behind the card's +
      expect((await p.$$('#ppEd input[name="ppHowV"]')).length === 12 && (await txt('#ppEd')).includes('Phoned in'), S + 'how you met: the twelve sources a lead has (099)');
      await p.click('#ppHSave'); await p.waitForTimeout(200);
      expect(/Choose how you met/.test(await txt('#ppEd')), S + 'how you met: a chip first');
      await p.click('#ppEd label.chip:has(input[value="open_home"])'); await p.fill('#ppHowOn', '2026-12-05'); await p.fill('#ppHowNote', 'Rbvale open home'); await p.click('#ppHSave');
      expect(await noteAt('how', 'Saved.') && /Open home, .*5 December 2026, Rbvale open home/.test(await txt('#ppHow')), S + 'how you met: the tile: ' + await txt('#ppHow'));
      await pen('Change how you met'); await p.click('#ppHClear');
      expect(!(await p.$('#ppHow')) && /How you met/.test(await txt('#pfContact .pp-adds')) && (await db()).crm_contacts.find(x => x.id === 'C1').how_met == null, S + 'how you met: Clear takes it off');

      // ── emails from you: Yes with how and when (noon that day in New Zealand); Not asked hides them ──
      await pen('Change emails from you');
      const today = await p.evaluate(() => new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }));
      expect(await p.$eval('#ppConMore', e => e.hidden) && (await txt('#ppEd')).includes('Nothing is sent, and nothing goes to ActivePipe or LockedOn by itself.'), S + 'emails from you: Not asked shows no how or when; the nothing-is-sent line');
      await p.click('#ppEd label.chip:has(input[value="opted_in"])');
      expect(!(await p.$eval('#ppConMore', e => e.hidden)) && await p.inputValue('#ppConOn') === today, S + 'emails from you: Yes asks how and when, today by default');
      await p.fill('#ppConHow', 'Ticked at the open home'); await p.fill('#ppConOn', '2026-12-05'); await p.click('#ppCSave');
      expect(await noteAt('consent', 'Saved.') && /^Yes, Ticked at the open home, .*5 December 2026$/.test(await txt('#ppConsent')), S + 'emails from you: the tile: ' + await txt('#ppConsent'));
      d = await db(); const cc = d.crm_contacts.find(x => x.id === 'C1');
      expect(cc.marketing_consent === 'opted_in' && cc.consent_source === 'Ticked at the open home' && cc.consent_at === '2026-12-04T23:00:00.000Z' && !d.email_log.length, S + 'emails from you: kept with noon in New Zealand, nothing sent: ' + cc.consent_at);

      // ── a mobile changed: the copy onto the file; a landline becomes a phone ──
      await pen('Change mobile 021 000 0001');
      await p.fill('#ppMEVal', '021 000 0099'); await p.click('#ppMESave');
      expect(await noteAt('m:M2', copyMsg) && (await db()).property_people.find(x => x.id === 'PP1').phone === '021 000 0099', S + 'mobile: saved with its copy onto the file: ' + await said('#ppCard'));
      await pen('Change mobile 021 000 0099'); await p.fill('#ppMEVal', '03 000 0001'); await p.click('#ppMESave');
      expect(await noteAt('m:M2', copyMsg) && /^Phone/.test(await txt('#ppCard [data-fact="m:M2"] .k')) && (await db()).crm_contact_methods.find(x => x.id === 'M2').kind === 'phone', S + 'a landline number: the mobile becomes a phone');

      // ── the sign-in email: the note, another person's email refused (linked), the confirm with the sent appraisal ──
      await pen('Change email sam.ritchie@example.nz');
      expect((await txt('#ppEd .pp-signin')) === 'Sam Ritchie signs in with this email. It opens their pages for ' + PA + '.', S + 'sign-in: the note first: ' + await txt('#ppEd .pp-signin'));
      await p.fill('#ppMEVal', 'kiri@example.nz'); await p.click('#ppMESave'); await p.waitForTimeout(300);
      expect(/That email is on Kiri Walker's record/.test(await txt('#ppEd')) && await p.$eval('#ppMEWho a', a => a.getAttribute('data-plink')) === 'people/C3', S + 'sign-in: another person\'s email is refused, with a link to them: ' + await txt('#ppEd'));
      await p.fill('#ppMEVal', 'sam.new@example.nz'); await p.click('#ppMESave'); await p.waitForSelector('#ppMEYes');
      const ask = await txt('#ppMEAsk');
      expect(ask.includes("Change the email Sam Ritchie uses for their property pages? Emails and new sign-in links will go to the new address. If they've already signed in with the old one, that sign-in still works. Nothing is sent to them.") && ask.includes("An appraisal you sent to the old email won't open after this. Send it again if they still need it."), S + 'sign-in: the confirm says what is true, with the sent appraisal line: ' + ask);
      expect((await db()).crm_contact_methods.find(x => x.id === 'M1').value === 'sam.ritchie@example.nz', S + 'sign-in: nothing changes before Yes');
      await p.screenshot({ path: 'contact_profiles_signin_' + scheme + '.png', fullPage: true });
      expect(!(await side()), S + 'sign-in: the confirm, no sideways scroll');
      await p.click('#ppMENo' + ', #ppMEAsk [data-askno]');
      expect(await p.$eval('#ppMEAsk', e => e.hidden), S + 'sign-in: Cancel closes the question');
      await p.click('#ppMESave'); await p.waitForSelector('#ppMEYes'); await p.click('#ppMEYes');
      expect(await noteAt('m:M1', copyMsg), S + 'sign-in: Yes, saved with the copy: ' + await said('#ppCard'));
      d = await db();
      expect(d.crm_contact_methods.find(x => x.id === 'M1').value === 'sam.new@example.nz' && d.property_people.find(x => x.id === 'PP1').email === 'sam.new@example.nz', S + 'sign-in: the person and the property file row both have the new email');
      expect(d.person_links.find(x => x.id === 'PL1').matched_by === 'email' && d.person_links.find(x => x.id === 'PL1').contact_id === 'C1', S + 'sign-in: after the email copy, the link\'s match is what it was (review)');
      expect(JSON.stringify([d.agreement_people.find(x => x.id === 'AP1'), d.signatures, d.appraisal_snapshots]) === signed0, S + 'sign-in: the signed agreement, its signature and the sent appraisal are untouched');
      await pen('Change email sam.new@example.nz'); await p.click('#ppMERm'); expect((await txt('#ppMERm')) === 'Tap again to remove', S + 'Remove asks twice'); await p.click('#ppMERm'); await p.waitForTimeout(300);
      expect((await txt('#ppEd')).includes('Sam Ritchie uses this email for their property pages. Change it to their new email instead, or take them off the property file.'), S + 'sign-in: its removal is refused: ' + await txt('#ppEd'));
      await p.click('#ppEd [data-edcancel]');

      // ── Main and Opted out, then Remove ──
      await pen('Change email sam.other@example.nz');
      expect(!(await p.$eval('#ppMEMain', e => e.checked)), S + 'main: the other email is not main');
      await p.click('#ppEd label.chip:has(#ppMEMain)'); await p.click('#ppEd label.chip:has(#ppMEOut)');
      await p.evaluate(() => { localStorage.setItem('mockRpcLog', '1'); localStorage.setItem('mockRpcCalls', '[]'); });
      await p.click('#ppMESave');
      expect(await noteAt('m:M3', 'Saved.') && /Main/.test(await txt('#ppCard [data-fact="m:M3"] .k')) && /Opted out/.test(await txt('#ppCard [data-fact="m:M3"] .k')) && !/Main/.test(await txt('#ppCard [data-fact="m:M1"] .k')), S + 'main and opted out: tagged on the tile, the old main no longer');
      const calls = await p.evaluate(() => { const l = JSON.parse(localStorage.getItem('mockRpcCalls') || '[]'); localStorage.removeItem('mockRpcLog'); return l; });
      d = await db(); const m3ch = d.crm_contact_changes.filter(x => x.target === 'M3').map(x => x.what);
      expect(calls.filter(n => n === 'agent_contact_method').length === 1 && m3ch.includes('method_main') && m3ch.includes('method_opt_out'), S + 'main and opted out: one Save is one call, each change kept (review): ' + calls.join(',') + ' / ' + m3ch.join(','));
      await pen('Change email sam.other@example.nz'); await p.click('#ppMERm'); await p.click('#ppMERm'); await p.waitForTimeout(900);
      expect(!(await p.$('#ppCard [data-fact="m:M3"]')) && !(await db()).crm_contact_methods.some(x => x.id === 'M3'), S + 'remove: gone after the second tap');
      expect(/Main/.test(await txt('#ppCard [data-fact="m:M1"] .k')) && (await db()).crm_contact_methods.filter(x => x.contact_id === 'C1' && x.kind === 'email' && x.is_primary).map(x => x.id).join() === 'M1', S + 'remove: the main one gone, the one left is main again (review)');

      // ── notes and what they want: the pens open their editor ──
      await pen('Change notes');
      expect(await p.$eval('#ppEdit', e => e.open) && await p.evaluate(() => document.activeElement && document.activeElement.id === 'ppNotes'), S + 'notes: the pen opens the notes editor');
      await p.fill('#ppNotes', 'Likes an early call'); await p.waitForTimeout(1500);   // 113: saves by itself
      expect((await txt('#ppNotesV')) === 'Likes an early call', S + 'notes: saved');
      expect(await p.$eval('#pfNotes [data-adder]', b => JSON.parse(b.dataset.adder).map(x => x[0]).join('|')) === 'A note on them|What they want if selling|What they want if buying', S + 'notes: the + offers a note and what they want');

      // ── people around them: from People, someone new, a doubt refused with the person offered, Remove ──
      await p.click('#ppArGo'); await p.waitForTimeout(300);
      expect((await txt('#ppArList')) === 'Type part of their name.', S + 'around: the search asks for part of a name first: ' + await txt('#ppArList'));
      await p.fill('#ppArQ', 'aroha'); await p.waitForSelector('#ppArList [data-arpick="C2"]');
      expect(/Lead/.test(await txt('#ppArList')), S + 'around: a lead is found too (review): ' + await txt('#ppArList'));
      await p.fill('#ppArQ', 'mere'); await p.waitForSelector('#ppArList [data-arpick="C6"]');
      await p.fill('#ppArQ', 'ritchie'); await p.waitForFunction(() => /Nobody in People by that name/.test(document.getElementById('ppArList').innerText));
      expect(!(await p.$('#ppArList [data-arpick="C1"]')), S + 'around: never them');
      await p.selectOption('#ppArAs', 'partner'); await p.fill('#ppArQ', 'lee'); await p.waitForSelector('#ppArList [data-arpick="C4"]');
      expect((await p.$$('#ppArList [data-arpick]')).length === 1, S + 'around: the search finds them by part of a name');
      await p.click('#ppArList [data-arpick="C4"]'); await p.waitForTimeout(900);
      expect(/Lee Morgan/.test(await txt('#ppAround')) && /Partner/.test(await txt('#ppAround')) && /Added to people around them\./.test(await said('.pp-argo')), S + 'around: Lee added as partner: ' + await txt('#ppAround'));
      await p.click('#ppArGo'); await p.click('#ppArBox label.chip:has(input[value="new"])'); await p.selectOption('#ppArAs', 'friend');
      await p.fill('#ppArName', 'Robin Other'); await p.fill('#ppArEm', 'pat@example.nz'); await p.click('#ppArAdd'); await p.waitForTimeout(400);
      expect((await txt('#ppArBox')).includes("There's already someone like this: Pat Doubt. Choose them from People instead.") && !!(await p.$('#ppArThem [data-arpick="C5"]')) && !(await db()).crm_contacts.some(x => x.display_name === 'Robin Other'), S + 'around: a doubt is refused, nobody made, the person offered: ' + await txt('#ppArBox'));
      await p.click('#ppArThem [data-arpick="C5"]'); await p.waitForTimeout(900);
      expect(/Pat Doubt/.test(await txt('#ppAround')), S + 'around: the offered person added');
      await p.click('#ppArGo'); await p.click('#ppArBox label.chip:has(input[value="new"])'); await p.selectOption('#ppArAs', 'family');
      await p.fill('#ppArName', 'Tama Ngata'); await p.fill('#ppArMob', '021 000 0077'); await p.click('#ppArAdd'); await p.waitForTimeout(900);
      d = await db(); const tama = d.crm_contacts.find(x => x.display_name === 'Tama Ngata');
      expect(tama && tama.relationship === 'lead' && tama.lead_source === 'tim' && d.crm_contact_methods.some(m => m.contact_id === tama.id && m.kind === 'mobile' && m.got === 'given') && /Tama Ngata/.test(await txt('#ppAround')), S + 'around: someone new is made (a lead, their mobile given) and added');
      await p.click('#ppArGo'); await p.click('#ppArBox label.chip:has(input[value="new"])'); await p.selectOption('#ppArAs', 'friend');
      await p.fill('#ppArName', 'kiri  walker'); await p.click('#ppArAdd'); await p.waitForSelector('#ppArAnyway');
      expect((await txt('#ppArBox')).includes("There's already someone called Kiri Walker. Choose them, or add a new person anyway.") && !!(await p.$('#ppArThem [data-arpick="C3"]')) && (await db()).crm_contacts.filter(x => /^kiri\s+walker$/i.test(x.display_name)).length === 1, S + 'around: someone new by the very name of someone in People is asked about, nobody made (review): ' + await txt('#ppArBox'));
      expect(!(await side()), S + 'around: the same-name question, no sideways scroll');
      await p.screenshot({ path: 'contact_profiles_samename_' + scheme + '.png', fullPage: true });
      await p.click('#ppArAnyway'); await p.waitForTimeout(900);
      expect((await db()).crm_contacts.filter(x => /^kiri\s+walker$/i.test(x.display_name)).length === 2 && /kiri\s+walker/i.test(await txt('#ppAround')), S + 'around: "Add a new person anyway" makes them');
      expect(!(await side()), S + 'around: no sideways scroll');
      const lee = await p.$('#ppAround li:has-text("Lee Morgan") [data-arrm]'); await lee.click(); await lee.click(); await p.waitForTimeout(900);
      expect(!/Lee Morgan/.test(await txt('#ppAround')) && /Taken off people around them\./.test(await said('.pp-argo')), S + 'around: Lee taken off after the second tap');

      // ── the Changes fold: newest 10, then the rest; Undo; a stale Undo refused ──
      expect(!(await p.$eval('#ppChanges', e => e.open)), S + 'changes: the fold is closed at first');
      d = await db(); const n = d.crm_contact_changes.filter(x => x.contact_id === 'C1').length;
      expect((await txt('#ppChanges summary')) === 'Changes ' + n && n > 10, S + 'changes: "Changes ' + n + '": ' + await txt('#ppChanges summary'));
      await p.click('#ppChanges > summary');
      expect((await p.$$('#ppChanges > ul > li')).length === 10 && (await txt('#ppChMore > summary')) === 'Show the other ' + (n - 10), S + 'changes: the newest 10, then "Show the other ' + (n - 10) + '"');
      const first = await txt('#ppChanges > ul > li');
      expect(/Taken off people around them: Lee Morgan \(partner\)/.test(first) && /^Today, \d/.test(first) && /Undo/.test(first), S + 'changes: the newest first, with its day and time and Undo: ' + first);
      await p.click('#ppChanges > ul > li:first-child [data-undo]');
      await p.waitForFunction(() => { const s = document.getElementById('ppChSaid'); return s && !s.hidden && s.textContent === 'Undone.'; });
      expect(/Lee Morgan/.test(await txt('#ppAround')) && await p.$eval('#ppChanges', e => e.open) && /^Undid: Taken off people around them: Lee Morgan/.test((await txt('#ppChanges > ul > li')).split('\n').slice(1).join(' ')), S + 'changes: Undo puts Lee back, the fold stays open, an "Undid:" line: ' + await txt('#ppChanges > ul > li'));
      expect(/Undone/.test(await txt('#ppChanges > ul > li:nth-child(2)')), S + 'changes: the undone line says Undone');
      // the email change: Undo asks again (the sign-in email), then the file's copy goes back too
      await p.evaluate(() => { const m = document.getElementById('ppChMore'); if (m) m.open = true; });
      const emRow = await p.$('#ppChanges li:has-text("Email: sam.ritchie@example.nz to sam.new@example.nz") [data-undo]');
      expect(!!emRow, S + 'changes: the email change can be undone');
      if (emRow) { await emRow.click(); await p.waitForSelector('#ppChanges [data-undoyes]');
        expect((await txt('.pp-chask')).includes('Change the email Sam Ritchie uses for their property pages?') && (await db()).crm_contact_methods.find(x => x.id === 'M1').value === 'sam.new@example.nz', S + 'changes: Undo of the sign-in email asks first, nothing changed yet');
        await p.click('#ppChanges [data-undoyes]');
        await p.waitForFunction(() => { const s = document.getElementById('ppChSaid'); return s && !s.hidden && /Undone/.test(s.textContent); });
        expect((await txt('#ppChSaid')) === 'Undone. Also put back on the property file for ' + PA + '.', S + 'changes: the email Undo says the file has it back: ' + await txt('#ppChSaid'));
        d = await db(); expect(d.crm_contact_methods.find(x => x.id === 'M1').value === 'sam.ritchie@example.nz' && d.property_people.find(x => x.id === 'PP1').email === 'sam.ritchie@example.nz', S + 'changes: the email is back on the person and the file'); }
      // the names change, undone: the copies go back to what the file had
      await p.evaluate(() => { const m = document.getElementById('ppChMore'); if (m) m.open = true; });
      const nmRow = await p.$('#ppChanges li:has-text("Legal name: Samuel Ritchie to Samuel James Ritchie") [data-undo]');
      expect(!!nmRow, S + 'changes: the names change can be undone');
      if (nmRow) { await nmRow.click(); await p.waitForFunction(() => { const s = document.getElementById('ppChSaid'); return s && !s.hidden && /Undone/.test(s.textContent); });
        d = await db(); const pp = d.property_people.find(x => x.id === 'PP1'), c = d.crm_contacts.find(x => x.id === 'C1');
        expect(pp.legal_name === 'Samuel Ritchie' && pp.name_from === 'agreement' && pp.pref_name === 'Sam' && c.legal_name === 'Samuel Ritchie' && c.preferred_name === 'Sam' && c.first_name == null, S + 'changes: the names Undo puts the file\'s names back: ' + JSON.stringify([pp.legal_name, pp.name_from, pp.pref_name, c.legal_name, c.preferred_name])); }
      // a stale Undo: the temperature changed again since the page was drawn
      await p.evaluate(() => { const m = document.getElementById('ppChMore'); if (m) m.open = true; });
      const tRow = await p.$('#ppChanges li:has-text("Temperature: Dormant to Warming") [data-undo]');
      expect(!!tRow, S + 'changes: the temperature change shows Undo');
      if (tRow) { await rpc('agent_contact_save', { p_contact: 'C1', p: { temperature: 'timeframe' } }); await tRow.click(); await p.waitForTimeout(400);
        expect((await p.evaluate(() => [...document.querySelectorAll('#ppChanges .btn-note')].map(n => n.textContent).join('|'))).includes('This was changed again since. Undo the newer change first.') && (await db()).crm_contacts.find(x => x.id === 'C1').temperature === 'timeframe', S + 'changes: a stale Undo is refused in place, nothing changed'); }
      expect(!(await side()), S + 'changes: open, no sideways scroll');
      await p.screenshot({ path: 'contact_profiles_changes_' + scheme + '.png', fullPage: true });
      // the change log itself: Tim reads it, nobody writes it directly
      const w = await p.evaluate(() => window.supabase.createClient('x', 'y').from('crm_contact_changes').delete().eq('contact_id', 'C1'));
      expect(w && w.error && (await db()).crm_contact_changes.some(x => x.contact_id === 'C1'), S + 'the change log can\'t be written directly');

      // ── an agreement in progress: its email is changed on the agreement first ──
      await go('people/C6');
      await pen('Change email mere@example.nz'); await p.fill('#ppMEVal', 'mere.new@example.nz'); await p.click('#ppMESave'); await p.waitForTimeout(300);
      expect((await txt('#ppEd')).includes('Mere Tane has an agreement in progress for ' + PC + '. Change their email on the agreement first.') && (await db()).crm_contact_methods.find(x => x.id === 'M7').value === 'mere@example.nz', S + 'an agreement in progress: refused, nothing changed: ' + await txt('#ppEd'));

      // ── (review) answers to your questions: an email that reads them is marked, and changing it asks first ──
      // (review 3) Pat also has Kiri's email on his record (as the lead screens can do), so the Undo of this change would be refused
      const setDb = f => p.evaluate(fs => { const d = JSON.parse(localStorage.getItem('mockdb')); (0, eval)('(' + fs + ')')(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, f.toString());
      await setDb(d => { d.crm_contact_methods.push({ id: 'M8', contact_id: 'C5', kind: 'email', label: null, value: 'kiri@example.nz', value_norm: 'kiri@example.nz', is_primary: false, opted_out_at: null, got: 'given', source: 'lead', created_at: new Date().toISOString() }); });
      await go('people/C3');
      await pen('Change email kiri@example.nz');
      expect((await txt('#ppEd .pp-signin')) === 'Kiri Walker signs in with this email. It opens their answers to your questions.', S + 'answers: the note says the email opens their answers: ' + await txt('#ppEd .pp-signin'));
      await p.fill('#ppMEVal', 'kiri.w@example.nz'); await p.click('#ppMESave'); await p.waitForSelector('#ppMEYes');
      expect((await txt('#ppMEAsk')).includes('Change the email Kiri Walker uses to see their answers to your questions? From now on they open with the new address, not the old one. Nothing is sent to them.') && (await db()).crm_contact_methods.find(x => x.id === 'M5').value === 'kiri@example.nz', S + 'answers: changing it asks first, nothing changed yet: ' + await txt('#ppMEAsk'));
      await p.click('#ppMEYes');
      expect(await noteAt('m:M5', 'Saved.') && (await db()).crm_contact_methods.find(x => x.id === 'M5').value === 'kiri.w@example.nz', S + 'answers: Yes, saved');
      await go('people/C3'); await p.click('#ppChanges > summary');
      const kiRow = 'Email: kiri@example.nz to kiri.w@example.nz';
      expect((await txt('#ppChanges')).includes(kiRow) && !(await p.$(`#ppChanges li:has-text("${kiRow}") [data-undo]`)), S + 'review 3: Pat has the old email, so the change shows no Undo: ' + await txt('#ppChanges > ul > li'));
      await setDb(d => { d.crm_contacts.find(x => x.id === 'C5').archived_at = new Date().toISOString(); });
      await go('people/C3'); await p.click('#ppChanges > summary');
      expect(!!(await p.$(`#ppChanges li:has-text("${kiRow}") [data-undo]`)), S + 'review 3: Pat archived, the Undo shows');
      await setDb(d => { d.crm_contacts.find(x => x.id === 'C5').archived_at = null; d.crm_contact_methods = d.crm_contact_methods.filter(x => x.id !== 'M8'); }); await go('people/C3');

      // ── (review) Lee: the main one removed hands main on, its Undo never leaves two; an undo can't be undone; an email the file took up
      // since can't be undone here ──
      let r1 = await rpc('agent_contact_method', { p_contact: 'C4', p: { kind: 'email', value: 'lee@example.nz', got: 'given' } }); const le1 = r1.data.id;
      r1 = await rpc('agent_contact_method', { p_contact: 'C4', p: { kind: 'email', value: 'lee.two@example.nz', got: 'given' } }); const le2 = r1.data.id;
      await rpc('agent_contact_method', { p_contact: 'C4', p: { remove: true, id: le1 } });
      const mains = async () => (await db()).crm_contact_methods.filter(x => x.contact_id === 'C4' && x.kind === 'email' && x.is_primary).map(x => x.id).join();
      expect(await mains() === le2, S + 'main: the main one removed, the one left is main');
      d = await db(); const rmCh = d.crm_contact_changes.find(x => x.contact_id === 'C4' && x.what === 'method_remove' && x.target === le1);
      await rpc('agent_person_change_undo', { p_change: rmCh.id, p_confirm: false });
      expect(await mains() === le1, S + 'main: its Undo gives main back, one main only');
      d = await db(); const unCh = d.crm_contact_changes.find(x => x.undo_of === rmCh.id);
      r1 = await rpc('agent_person_change_undo', { p_change: unCh.id, p_confirm: false });
      expect(r1.error && r1.error.message === "An undo can't be undone. Change it again instead.", S + 'undoing an undo: plain words: ' + JSON.stringify(r1.error));
      r1 = await rpc('agent_contact_method', { p_contact: 'C4', p: { remove: 'perhaps', id: le1 } });
      expect(r1.error && r1.error.message === "Something in that request wasn't right", S + 'a yes or no that isn\'t one: plain words: ' + JSON.stringify(r1.error));
      await rpc('agent_contact_method', { p_contact: 'C4', p: { edit: { id: le2, value: 'lee.new@example.nz' } } });
      const ins = await p.evaluate(() => window.supabase.createClient('x', 'y').from('property_people').insert({ id: 'PP9', property_id: 'P3', position: 2, legal_name: 'Lee Morgan', pref_name: '', email: 'lee.new@example.nz', phone: '', role: 'owner', source: 'agent', name_from: 'agent' }));
      d = await db();
      expect(!(ins && ins.error) && d.person_links.some(x => x.source === 'property_people' && x.source_id === 'PP9' && x.contact_id === 'C4'), S + 'the property file takes up Lee\'s new email: ' + JSON.stringify(ins && ins.error));
      await go('people/C4'); await p.click('#ppChanges > summary');
      const leRow = await p.$('#ppChanges li:has-text("Email: lee.two@example.nz to lee.new@example.nz") [data-undo]');
      expect(!!leRow, S + 'the email change shows Undo');
      if (leRow) { await leRow.click(); await p.waitForTimeout(400);
        expect((await p.evaluate(() => [...document.querySelectorAll('#ppChanges .btn-note')].map(n => n.textContent).join('|'))).includes('This email is now used for their property pages. Change it there, or edit it here instead of undoing.')
          && (await db()).crm_contact_methods.find(x => x.id === le2).value === 'lee.new@example.nz' && !(await p.$('.pp-chask')), S + 'its Undo is refused in place, no question asked, nothing changed (review)'); }

      // ── (review 2) an email on someone else's record: the add is refused with a link to them; so is the Undo of a removal; the Undo of
      // taking off someone archived since is refused ──
      const chNote = () => p.evaluate(() => [...document.querySelectorAll('#ppChanges .btn-note')].filter(n => !n.hidden).map(n => n.textContent).join('|'));
      await go('people/C4');
      await plus(p, '#ppAddM'); await p.selectOption('#ppMKind', 'email'); await p.fill('#ppMValue', 'Pat@Example.nz'); await p.click('#ppMSave'); await p.waitForTimeout(400);
      expect((await txt('#ppAddM')).includes("That email is on Pat Doubt's record") && await p.$eval('#ppMWho a', a => a.getAttribute('data-plink')).catch(() => '') === 'people/C5'
        && !(await db()).crm_contact_methods.some(x => x.contact_id === 'C4' && x.value_norm === 'pat@example.nz'), S + 'review 2: adding an email on someone else\'s record is refused, with a link to them: ' + await txt('#ppAddM'));
      expect(!(await side()), S + 'review 2: the add refused, no sideways scroll');
      r1 = await rpc('agent_contact_method', { p_contact: 'C4', p: { kind: 'email', value: 'lee.three@example.nz', got: 'given' } }); const le3 = r1.data.id;
      await rpc('agent_contact_method', { p_contact: 'C4', p: { remove: true, id: le3 } });
      await go('people/C4'); await p.click('#ppChanges > summary');
      const l3Row = await p.$('#ppChanges li:has-text("Removed email lee.three@example.nz") [data-undo]');
      expect(!!l3Row, S + 'review 2: the removal shows Undo');
      // (review 3) Kiri is given it while the page is open (the Undo was offered when it was drawn)
      r1 = await rpc('agent_contact_method', { p_contact: 'C3', p: { kind: 'email', value: 'lee.three@example.nz', got: 'given' } });
      expect(!r1.error, S + 'review 2: once Lee no longer has it, Kiri may be given it');
      if (l3Row) { await l3Row.click(); await p.waitForTimeout(400);
        expect((await chNote()).includes("That email is on Kiri Walker's record") && await p.$eval('#ppChanges .pp-chwho a', a => a.getAttribute('data-plink')).catch(() => '') === 'people/C3'
          && !(await db()).crm_contact_methods.some(x => x.contact_id === 'C4' && x.value_norm === 'lee.three@example.nz'), S + 'review 2: its Undo is refused, with a link to Kiri, nothing put back: ' + await chNote());
        expect(!(await side()), S + 'review 2: the Undo refused, no sideways scroll'); }
      await go('people/C4'); await p.click('#ppChanges > summary');
      expect((await txt('#ppChanges')).includes('Removed email lee.three@example.nz') && !(await p.$('#ppChanges li:has-text("Removed email lee.three@example.nz") [data-undo]')), S + 'review 3: drawn again, the removal shows no Undo while Kiri has the email');
      await rpc('agent_person_around', { p_contact: 'C4', p: { as: 'neighbour', contact_id: 'C5' } });
      d = await db(); const patRel = d.crm_relationships.find(x => x.from_contact_id === 'C4' && x.to_contact_id === 'C5' && x.relationship === 'neighbour');
      await rpc('agent_person_around', { p_contact: 'C4', p: { remove: true, id: patRel.id } });
      await setDb(d => { d.crm_contacts.find(x => x.id === 'C5').archived_at = new Date().toISOString(); });
      await go('people/C4'); await p.click('#ppChanges > summary');
      // (review 4) Pat archived since: no Undo shows; one sent anyway is refused in those words; brought back, it shows
      const patLine = 'Taken off people around them: Pat Doubt (neighbour)';
      expect((await txt('#ppChanges')).includes(patLine) && !(await p.$(`#ppChanges li:has-text("${patLine}") [data-undo]`)), S + 'review 4: taking Pat off, Pat archived since: no Undo shows');
      const patCh = (await db()).crm_contact_changes.find(x => x.contact_id === 'C4' && x.what === 'around_remove' && x.target === patRel.id);
      r1 = await rpc('agent_person_change_undo', { p_change: patCh.id, p_confirm: false });
      expect(r1.error && r1.error.message === "They're archived now. Bring them back from People's Archived fold first." && !(await db()).crm_relationships.some(x => x.id === patRel.id), S + 'review 2: its Undo sent anyway, Pat archived since, is refused: ' + JSON.stringify(r1.error));
      await setDb(d => { d.crm_contacts.find(x => x.id === 'C5').archived_at = null; });
      await go('people/C4'); await p.click('#ppChanges > summary');
      expect(!!(await p.$(`#ppChanges li:has-text("${patLine}") [data-undo]`)), S + 'review 4: Pat brought back, the Undo shows again');

      // ── (review 4) a legal name is kept only where a row's next save would fill it again: their lawyer details, an agreement in
      // progress; a file row with no legal name doesn't count ──
      const clearLegal = async who => { await go('people/' + who); await pen('Change legal name'); await p.fill('#ppNLegal', ''); await p.click('#ppNSave'); await p.waitForTimeout(400); };
      await setDb(d => { d.crm_contacts.push({ id: 'C8', kind: 'person', display_name: 'Lana Lawyer', legal_name: 'Lana Lawyer', preferred_name: null, relationship: 'contact', temperature: 'dormant', marketing_consent: 'unknown', lead_source: 'lawyer_link', status: 'active', aml_status: 'none', created_at: new Date().toISOString(), updated_at: new Date().toISOString() });
        d.lawyer_links.push({ id: 'LL1', agreement_id: 'AG1', lawyer_name: 'Lana Lawyer', firm: 'Rbfirm Law', email: 'lana@example.nz', phone: '021 000 0071', sent_at: new Date().toISOString(), open_count: 0 });
        d.person_links.push({ id: 'PL8', source: 'lawyer_link', source_id: 'LL1', contact_id: 'C8', property_id: 'P1', role: 'solicitor', matched_by: 'email', created_at: new Date().toISOString() }); });
      await clearLegal('C8');
      expect((await txt('#ppEd')).includes('Their legal name is on the lawyer details on the agreement for ' + PA + '. Change it to the right name instead of clearing it.') && (await db()).crm_contacts.find(x => x.id === 'C8').legal_name === 'Lana Lawyer',
        S + 'review 4: someone from a lawyer link: emptying the legal name is refused, naming their lawyer details: ' + await txt('#ppEd'));
      expect(!(await side()), S + 'review 4: the refusal, no sideways scroll');
      await clearLegal('C6');
      expect((await txt('#ppEd')).includes('Their legal name is on the agreement for ' + PC + '. Change it to the right name instead of clearing it.') && (await db()).crm_contacts.find(x => x.id === 'C6').legal_name === 'Mere Tane',
        S + 'review 4: someone on an agreement in progress: refused, naming the agreement: ' + await txt('#ppEd'));
      // (review 5) any agreement row linked to them counts, signed or not, whatever the agreement's status ("Save adjustments" and
      // aml_on_lock write signed rows, and person_link fills an empty legal name on an ended agreement too); matched on person_links only.
      // (The page reads the mock database as it opens, so each change is followed by opening the person's page.)
      const keepLegal = async (who, first, last, place, label) => {
        await go('people/' + who);
        const r = await rpc('agent_contact_save', { p_contact: who, p: { names: { first, last, legal: '' } } });
        expect(r.error && r.error.message === 'Their legal name is on the agreement for ' + place + '. Change it to the right name instead of clearing it.' && (await db()).crm_contacts.find(x => x.id === who).legal_name,
          S + 'review 5: ' + label + ': ' + JSON.stringify(r.error)); };
      await setDb(d => { d.agreements.find(x => x.id === 'AG3').status = 'ended'; });
      await keepLegal('C6', 'Mere', 'Tane', PC, 'Mere, unsigned on an ended agreement, is refused');
      await setDb(d => { d.agreements.find(x => x.id === 'AG3').status = 'draft'; d.property_people.find(x => x.id === 'PP1').role = 'former'; });
      expect((await db()).person_links.some(x => x.source === 'agreement_people' && x.source_id === 'AP1' && x.contact_id === 'C1'), S + 'review 5 set-up: Sam\'s signed row is linked to him');
      await keepLegal('C1', 'Sam', 'Ritchie', PA, 'Sam, signed on a countersigned agreement with his file row former, is refused');
      await setDb(d => { d.property_people.find(x => x.id === 'PP1').role = 'owner'; });
      // Mere's row with its link moved to someone else (its contact_id still hers) no longer counts: her legal name can be cleared
      await setDb(d => { d.agreement_people.find(x => x.id === 'AP3').contact_id = 'C6'; d.person_links.find(x => x.source === 'agreement_people' && x.source_id === 'AP3').contact_id = 'C4'; });
      await go('people/C6');
      r1 = await rpc('agent_contact_save', { p_contact: 'C6', p: { names: { first: 'Mere', last: 'Tane', legal: '' } } });
      expect(!r1.error && (await db()).crm_contacts.find(x => x.id === 'C6').legal_name == null, S + 'review 5: a row linked to someone else doesn\'t count, whatever its contact_id: ' + JSON.stringify(r1.error));
      await setDb(d => { d.person_links.find(x => x.source === 'agreement_people' && x.source_id === 'AP3').contact_id = 'C6'; d.crm_contacts.find(x => x.id === 'C6').legal_name = 'Mere Tane'; });
      await setDb(d => { d.crm_contacts.find(x => x.id === 'C3').legal_name = 'Kiri Walker';
        d.property_people.push({ id: 'PP11', property_id: 'P2', position: 3, legal_name: '', pref_name: '', email: '', phone: '', role: 'owner', source: 'appraisal', name_from: 'appraisal', user_id: null, created_at: new Date().toISOString(), updated_at: new Date().toISOString() });
        d.person_links.push({ id: 'PL11', source: 'property_people', source_id: 'PP11', contact_id: 'C3', property_id: 'P2', role: 'owner', matched_by: 'email', created_at: new Date().toISOString() }); });
      await clearLegal('C3');
      expect(await noteAt('names', 'Saved.') && (await db()).crm_contacts.find(x => x.id === 'C3').legal_name == null, S + 'review 4: a file row with no legal name doesn\'t count: Kiri\'s legal name is cleared: ' + await said('#ppCard'));
      // (review 4) name_from '' is not "from an appraisal" (SQL's coalesce passes over null only): a name of one person there counts
      await setDb(d => { Object.assign(d.property_people.find(x => x.id === 'PP11'), { legal_name: 'Kiri Walker', name_from: '' }); d.crm_contacts.find(x => x.id === 'C3').legal_name = 'Kiri Walker'; });
      await go('people/C3');
      r1 = await rpc('agent_contact_save', { p_contact: 'C3', p: { names: { first: 'Kiri', last: 'Walker', legal: '' } } });
      expect(r1.error && r1.error.message === 'Their legal name is on the property file for ' + PB2 + '. Change it to the right name instead of clearing it.' && (await db()).crm_contacts.find(x => x.id === 'C3').legal_name === 'Kiri Walker',
        S + 'review 4: a file row with name_from \'\' and source appraisal counts (not taken as from an appraisal): ' + JSON.stringify(r1.error));

      // ── (review) a name made of markup characters shows as text everywhere: the tile, the typed-name note, Changes, the around list ──
      const noTags = sel => p.evaluate(s => !document.querySelector(s + ' b, ' + s + ' i, ' + s + ' u, ' + s + ' img'), sel);
      await go('people/C7');
      expect((await txt('#ppCard [data-fact="names"]')).includes(HOST) && await noTags('#ppCard .pf-facts'), S + 'hostile name: the tile shows it as text: ' + await txt('#ppCard [data-fact="names"]'));
      await pen('Change name');
      expect((await txt('#ppEd .pp-typed')).includes('they typed "<i>Ana</i> "Rb" & Co".') && await noTags('#ppEd'), S + 'hostile name: the typed-name note shows it as text: ' + await txt('#ppEd .pp-typed'));
      await p.fill('#ppNFirst', 'Ana <u>Rb</u>'); await p.fill('#ppNLast', '"Co"'); await p.click('#ppNSave'); await p.waitForTimeout(900);
      await p.click('#ppChanges > summary');
      expect((await txt('#ppChanges')).includes('Name: ' + HOST + ' to ' + HOST2) && await noTags('#ppChanges') && await noTags('#ppCard .pf-facts'), S + 'hostile name: the Changes label shows it as text: ' + await txt('#ppChanges > ul > li'));
      await rpc('agent_person_around', { p_contact: 'C4', p: { as: 'friend', contact_id: 'C7' } });
      await go('people/C4');
      expect((await txt('#ppAround')).includes(HOST2) && await noTags('#ppAround'), S + 'hostile name: the around list shows it as text: ' + await txt('#ppAround'));
      await p.click('#ppArGo'); await p.click('#ppArBox label.chip:has(input[value="new"])');
      await p.fill('#ppArName', HOST2); await p.click('#ppArAdd'); await p.waitForSelector('#ppArAnyway');
      expect((await txt('#ppArBox')).includes("There's already someone called " + HOST2 + '. Choose them, or add a new person anyway.') && await noTags('#ppArBox'), S + 'hostile name: the same-name question shows it as text: ' + await txt('#ppArBox'));
      await p.click('#ppArBox label.chip:has(input[value="people"])'); await p.fill('#ppArQ', 'ana <u'); await p.waitForFunction(() => /Nobody in People by that name/.test(document.getElementById('ppArList').innerText));
      expect(await noTags('#ppArList') && !(await p.$('#ppArList [data-arpick="C7"]')), S + 'hostile name: already around them, so not offered; nothing drawn as markup');
      expect(!(await side()), S + 'hostile name: no sideways scroll');

      // ── the lead page: the same pens; a sign-in email with no appraisal sent; the line to their page ──
      await go('leads/L2', 1300);
      expect(/people\/C2/.test(await p.evaluate(() => location.pathname)) && !!(await p.$('#ppChanges')), S + 'a lead\'s address opens their one page, with the Changes fold (105)');
      await pen('Change email aroha@example.nz'); await p.fill('#ppMEVal', 'aroha.b@example.nz'); await p.click('#ppMESave'); await p.waitForSelector('#ppMEYes');
      expect(!(await txt('#ppMEAsk')).includes('appraisal') && (await txt('#ppMEAsk')).includes('Change the email Aroha Bennett uses for their property pages?'), S + 'lead page: the confirm with no appraisal line: ' + await txt('#ppMEAsk'));
      await p.click('#ppMEYes');
      expect(await noteAt('m:M4', 'Saved. Also changed on the property file for ' + PB2 + '.') && (await db()).property_people.find(x => x.id === 'PP2').email === 'aroha.b@example.nz', S + 'lead page: saved with its copy');
      expect(!(await side()), S + 'lead page: no sideways scroll');
      await p.screenshot({ path: 'contact_profiles_lead_' + scheme + '.png', fullPage: true });

      // ── (review 2) an email copy leaves a row whose link waits on "The same email belongs to more than one person", and the question says so ──
      const ins2 = await p.evaluate(() => window.supabase.createClient('x', 'y').from('property_people').insert({ id: 'PP10', property_id: 'P3', position: 2, legal_name: 'Aroha Bennett', pref_name: '', email: 'aroha.b@example.nz', phone: '', role: 'owner', source: 'agent', name_from: 'agent' }));
      d = await db();
      expect(!(ins2 && ins2.error) && d.person_links.some(x => x.source === 'property_people' && x.source_id === 'PP10' && x.contact_id === 'C2'), S + 'review 2: a second file row on Aroha');
      await setDb(d => { Object.assign(d.person_links.find(x => x.source === 'property_people' && x.source_id === 'PP10'), { doubt: 'The same email belongs to more than one person. Check this is the right one.', doubt_contact_id: 'C3', resolved_at: null }); });
      await go('people/C2');
      await pen('Change email aroha.b@example.nz'); await p.fill('#ppMEVal', 'aroha.c@example.nz'); await p.click('#ppMESave'); await p.waitForSelector('#ppMEYes');
      expect((await txt('#ppMEAsk .pp-askkept')) === PC + ": we're not sure that's them, so it stays as it is." && !(await txt('#ppMEAsk .pp-askkept')).includes(PB2), S + 'review 2: the question says the doubted place stays as it is: ' + await txt('#ppMEAsk'));
      expect(!(await side()), S + 'review 2: the question, no sideways scroll');
      await p.screenshot({ path: 'contact_profiles_doubtkept_' + scheme + '.png', fullPage: true });
      await p.click('#ppMEYes');
      expect(await noteAt('m:M4', 'Saved. Also changed on the property file for ' + PB2 + '.'), S + 'review 2: saved, copied to the other place only: ' + await said('#ppCard'));
      d = await db();
      expect(d.property_people.find(x => x.id === 'PP2').email === 'aroha.c@example.nz' && d.property_people.find(x => x.id === 'PP10').email === 'aroha.b@example.nz'
        && d.person_links.find(x => x.source_id === 'PP10').doubt === 'The same email belongs to more than one person. Check this is the right one.', S + 'review 2: the doubted row keeps the old email, its doubt still waiting');

      // ── signed paperwork untouched; signature pads stay white with dark ink ──
      d = await db();
      expect(JSON.stringify([d.agreement_people.find(x => x.id === 'AP1'), d.signatures, d.appraisal_snapshots]) === signed0 && d.agreement_people.find(x => x.id === 'AP3').email === 'mere@example.nz', S + 'the signed agreement, its signature, the sent appraisal and the draft agreement\'s person are untouched');
      const pad = await p.evaluate(() => { const w = document.createElement('div'); w.className = 'sig-wrap'; const c = document.createElement('canvas'); w.appendChild(c); document.body.appendChild(w); const bg = getComputedStyle(w).backgroundColor; w.remove(); return bg; });
      expect(pad === 'rgb(255, 255, 255)', S + 'a signature pad stays white: ' + pad);
      out[scheme] = { changes: n };
      await ctx.close();
    }
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
