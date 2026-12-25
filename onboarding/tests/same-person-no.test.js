// 083 "Same person" never loses a no (25 December 2026), at 390 x 844, light and dark, against the mock database with invented people only.
// Tim taps Same person on a lead: a no to emails on the newer record (their answer, an address both have opted out, or do not contact)
// comes across to the record he had, and one plain line on the page says so and stays. With nothing said, or Someone else, nothing extra
// shows and nothing changes. A newer record something else still names is not archived, and the no comes across all the same. In a chain
// (C asks about B, B about A) the next question asks about the record he kept, and a question the kept one had about the newer is answered.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const read = f => fs.readFileSync(f, 'utf8');
const bundle = read(path.join(__dirname, '..', 'portal.js')), shell = read(path.join(ROOT, 'portal', 'index.html')), cat = read(path.join(ROOT, 'catalogue.js')), mock = read(path.join(__dirname, 'mock.js'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com';
const errs = [], out = { joins: [] }, expect = (c, m) => { if (!c) errs.push(m); }, ago = d => new Date(Date.now() - d * 864e5).toISOString();
const LINE = 'The newer record had a no to emails or was marked do not contact, so Emails from you says No now.', JOINED = 'Joined: one person now, with their goals together.';
const CASES = ['said no', 'address', 'do not contact', 'still named', 'nothing said', 'already no', 'someone else'];
const seed = () => { const db = { properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], prelistings: [], property_offers: [], appraisal_views: [], record_shelf: [], property_notes: [],
  crm_contacts: [], crm_contact_methods: [], leads: [], lead_people: [], person_links: [] };
  CASES.forEach((f, i) => { const K = 'K' + i, N = 'N' + i, name = 'Rnjoin ' + 'ABCDEFG'[i], person = (id, o) => db.crm_contacts.push(Object.assign({ id, kind: 'person', display_name: name, status: 'active', marketing_consent: 'unknown', aml_status: 'none', relationship: 'lead', created_at: ago(id[0] === 'K' ? 30 : 2), updated_at: ago(2) }, o));
    person(K, f === 'already no' ? { marketing_consent: 'opted_out', consent_source: 'Rn first no', consent_at: ago(20) } : { marketing_consent: 'opted_in', consent_source: 'Rn asked for them', consent_at: ago(20) });
    person(N, ['said no', 'still named', 'already no', 'someone else'].includes(f) ? { marketing_consent: 'opted_out', consent_source: 'Rn told you no', consent_at: ago(1) } : f === 'do not contact' ? { status: 'do_not_contact' } : {});
    const mail = (id, c, o) => db.crm_contact_methods.push({ id, contact_id: c, kind: 'email', value: `rnjoin${i}@example.test`, value_norm: `rnjoin${i}@example.test`, is_primary: true, source: 'lead', got: 'given', opted_out_at: o || null, created_at: ago(2) });
    mail('MK' + i, K); mail('MN' + i, N, f === 'address' ? ago(1) : null);
    db.leads.push({ id: 'L' + i, kind: 'seller', status: 'open', place: 'Rnvale', contact_id: N, created_at: ago(2), updated_at: ago(2) }); db.lead_people.push({ id: 'LP' + i, lead_id: 'L' + i, contact_id: N, part: 'main', connect_first: true, created_at: ago(2) });
    db.person_links.push({ id: 'PL' + i, contact_id: N, source: 'lead', source_id: 'L' + i, property_id: null, role: null, matched_by: 'new', doubt: 'Same name as ' + name + '.', doubt_contact_id: K, created_at: ago(2) });
    if (f === 'still named') db.person_links.push({ id: 'PX' + i, contact_id: N, source: 'offer_signer', source_id: 'X1', property_id: null, role: null, matched_by: 'new', doubt: null, doubt_contact_id: null, created_at: ago(2) }); });
  return db; };
(async () => {
  const b = await chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))), side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seed(), AGENT]);
    for (const [i, f] of CASES.entries()) {
      const at = `${scheme}, ${f}: `, same = f !== 'someone else', told = ['said no', 'address', 'do not contact', 'still named'].includes(f);
      try {
        await p.goto(PB + 'leads/L' + i); await p.click(same ? '.ld-doubt [data-dsame]' : '.ld-doubt [data-dother]');
        await p.waitForFunction(m => document.body.innerText.includes(m), same ? JOINED : 'Kept as two people.');
        await p.waitForTimeout(4500);   // longer than a passing message lasts: the line is still on the page
        const lines = await p.$$eval('#ldGoalPeople [data-nocame]', ls => ls.map(l => l.innerText)), d = await db(), k = d.crm_contacts.find(x => x.id === 'K' + i), n = d.crm_contacts.find(x => x.id === 'N' + i), h = (d.crm_contact_changes || []).filter(x => x.contact_id === k.id && x.what === 'consent');
        out.joins.push([scheme, f, lines, k.marketing_consent, k.status, !!n.archived_at]);
        expect(JSON.stringify(lines) === JSON.stringify(told ? [LINE] : []), at + 'the one line, only when a yes became a no: ' + JSON.stringify(lines));
        expect(k.marketing_consent === (told || f === 'already no' ? 'opted_out' : 'opted_in') && k.status === (f === 'do not contact' ? 'do_not_contact' : 'active') && (f !== 'already no' || k.consent_source === 'Rn first no'), at + 'the record he had: ' + JSON.stringify(k));
        expect(!!n.archived_at === (same && f !== 'still named') && d.leads.find(x => x.id === 'L' + i).contact_id === (same ? k.id : n.id), at + 'joined and archived as ever: ' + JSON.stringify(n));
        expect(!!(d.crm_contact_methods.find(x => x.id === 'MK' + i).opted_out_at) === (f === 'address'), at + 'the address both have is opted out only when it was on the newer one');
        expect(h.length === (told ? 1 : 0) && h.every(x => /^Emails from you: Yes to No/.test(x.label)), at + 'one line in their history: ' + JSON.stringify(h.map(x => x.label)));
        expect(!(await side()), at + 'no sideways scroll at 390');
        if (f === 'said no') await p.screenshot({ path: `same_person_no_${scheme}.png`, fullPage: true });
        if (told) { await p.goto(PB + 'people/K' + i); await p.waitForSelector('#ppConsent', { state: 'attached' }); const c = await p.textContent('#ppPage'); expect(/Emails from you\s*No/.test(c) && !/Emails from you\s*Yes(?! to)/.test(c), at + 'their page says No: ' + ((/Emails from you.{0,60}/.exec(c) || [])[0])); }
      } catch (e) { errs.push(at + 'crashed: ' + String(e.message).split('\n')[0]); }
    }
    // a chain of leads: C's goal asks about B, B's about A, and A's own goal asks about B. "Same person" on B, then on C, whose no is told.
    // Then the same with an AML file on B, which keeps B as its own record: C's question is left alone
    if (scheme === 'light') for (const aml of [false, true]) { const at = `chain${aml ? ', an AML file on the newer record' : ''}: `, X = aml ? 'Y' : 'X'; try {
      await p.evaluate(([X, aml]) => { const d = JSON.parse(localStorage.getItem('mockdb')), day = n => new Date(Date.now() - n * 864e5).toISOString();
        [['A', 'opted_in', 'B'], ['B', 'unknown', 'A'], ['C', 'opted_out', 'B']].forEach(([w, mc, ask], i) => { const id = X + w, nm = 'Rnchain ' + { A: 'Rnfirst', B: 'Rnsecond', C: 'Rnthird' }[w];
          d.crm_contacts.push({ id, kind: 'person', display_name: nm, status: 'active', marketing_consent: mc, consent_source: mc === 'unknown' ? null : 'Rn words', consent_at: mc === 'unknown' ? null : day(4), aml_status: 'none', relationship: 'lead', created_at: day(9 - i), updated_at: day(2) });
          d.leads.push({ id: 'L' + id, kind: 'seller', status: 'open', place: 'Rnvale', contact_id: id, created_at: day(2), updated_at: day(2) }); d.lead_people.push({ id: 'LP' + id, lead_id: 'L' + id, contact_id: id, part: 'main', connect_first: true, created_at: day(2) });
          d.person_links.push({ id: 'PL' + id, contact_id: id, source: 'lead', source_id: 'L' + id, property_id: null, role: null, matched_by: 'new', doubt: 'Same phone number.', doubt_contact_id: X + ask, created_at: day(2) }); });
        if (aml) d.aml_files.push({ id: 'AML1', agreement_id: 'none', contact_id: X + 'B', data: {}, created_at: day(1) }); localStorage.setItem('mockdb', JSON.stringify(d)); }, [X, aml]);
      const tap = async l => { await p.goto(PB + 'leads/L' + X + l); await p.click('.ld-doubt [data-dsame]'); await p.waitForFunction(m => document.body.innerText.includes(m), JOINED); };
      await tap('B'); let d = await db(); const con = w => d.crm_contacts.find(x => x.id === X + w), lk = w => d.person_links.find(x => x.id === 'PL' + X + w);
      expect(!!con('B').archived_at === !aml && lk('C').doubt === 'Same phone number.' && lk('C').doubt_contact_id === X + (aml ? 'B' : 'A'), at + 'the next question: ' + JSON.stringify([con('B'), lk('C')]));
      expect(aml ? lk('A').doubt_contact_id === X + 'B' : lk('A').doubt === null && lk('A').doubt_contact_id === null && lk('A').matched_by === 'tim', at + 'the kept one\'s own question: ' + JSON.stringify(lk('A')));
      await p.goto(PB + 'leads/L' + X + 'C'); await p.waitForSelector('.ld-doubt'); const row = await p.innerText('.ld-doubt'); expect(row.includes(aml ? 'Rnchain Rnsecond' : 'Rnchain Rnfirst'), at + 'the row names them: ' + row);
      if (!aml) { await p.goto(PB + 'leads/L' + X + 'A'); await p.waitForSelector('#ldGoalPeople'); expect(!(await p.$('.ld-doubt')), at + 'nothing to answer on the kept one\'s goal'); }
      await tap('C'); if (!aml) await p.waitForSelector('[data-nocame]'); d = await db(); const line = await p.$$eval('[data-nocame]', ls => ls.map(l => l.innerText)); out['chain' + (aml ? ' aml' : '')] = [row.split('\n')[0], line, con('A').marketing_consent, con('B').marketing_consent];
      expect(JSON.stringify(line) === JSON.stringify(aml ? [] : [LINE]) && con(aml ? 'B' : 'A').marketing_consent === 'opted_out' && !con('A').archived_at, at + 'the no: ' + JSON.stringify(out['chain' + (aml ? ' aml' : '')]));
    } catch (e) { errs.push(at + 'crashed: ' + String(e.message).split('\n')[0]); } }
    // quick capture at a property file's address, with a screenshot: the question is asked right there, and the line shows there too
    if (scheme === 'light') try {
      await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), t = new Date().toISOString(); d.properties.push({ id: 'P1', address: '3 Rnfile Road, Rnvale, Dunedin', title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'live', stage_at: t, created_at: t, updated_at: t });
        d.crm_contacts.push({ id: 'KC', kind: 'person', display_name: 'Rncap Rnone', status: 'active', marketing_consent: 'opted_in', aml_status: 'none', relationship: 'contact', created_at: t, updated_at: t }); localStorage.setItem('mockdb', JSON.stringify(d)); });
      await p.goto(PB + 'leads/new'); await p.waitForSelector('#ldPlace'); await p.fill('#ldPlace', '3 Rnfile Road, Rnvale, Dunedin'); await p.dispatchEvent('#ldPlace', 'input'); await p.waitForTimeout(400);
      const pk = await p.$('[data-ld-prop="P1"]'); if (pk) await pk.click(); await p.click('#ldWho summary'); await p.fill('#ldName', 'Rncap Rnone');
      await p.setInputFiles('#ldShot', { name: 'post.png', mimeType: 'image/png', buffer: await p.screenshot() }); await p.click('#ldSave'); await p.waitForSelector('#ldCapDoubt [data-dsame]');
      await p.evaluate(() => { const d = window.__mockDB, l = d.person_links.find(x => x.doubt_contact_id === 'KC'); d.crm_contacts.find(x => x.id === l.contact_id).marketing_consent = 'opted_out'; localStorage.setItem('mockdb', JSON.stringify(d)); });
      await p.click('#ldCapDoubt [data-dsame]'); await p.waitForFunction(m => (document.querySelector('#ldCapDoubt') || {}).innerText.includes(m), JOINED);
      out.capture = await p.innerText('#ldCapDoubt'); expect(out.capture.includes(LINE) && (await db()).crm_contacts.find(x => x.id === 'KC').marketing_consent === 'opted_out' && !(await side()), 'quick capture: the line shows there too: ' + out.capture);
    } catch (e) { errs.push('quick capture: crashed: ' + String(e.message).split('\n')[0]); }
    await ctx.close();
  }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); });
