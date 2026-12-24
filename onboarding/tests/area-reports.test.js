// 080, area reports in the portal, against the mock database with invented data only (Rb names, streets, phones and prices). Checks, at
// 390 px in light and dark: "Make an area report" on a seller's lead (never a buyer's), a person and a property; set up (what is on record
// fills in, the price boxes start empty, the count as he types and never a suggestion, one-suburb areas together, a fact filled in saved to
// the property too, a draft that saves as he goes and opens again, thrown away with two taps); check the sales (all ticked, sections
// labelled, leaving one out kept); the preview (the same drawing as the public page, no visit counted); making it, the link, his text, the
// email only when invited; "I've sent it" marks the lead and logs a touch, "Not sent after all" takes both back; the link off and on;
// "12 sales since" and Update it on the same link, the old copy unchanged; the list; a buyer from their person (20% to start, Widen, the
// listing rule: never a price range); refusals said on the page. Screenshots: tests/out/area_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), rd = (...p) => fs.readFileSync(path.join(ROOT, ...p), 'utf8');
const bundle = rd('onboarding', 'portal.js'), shell = rd('portal', 'index.html'), cat = rd('catalogue.js'), mock = rd('onboarding', 'tests', 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com';
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const ago = d => new Date(Date.now() - d * 864e5).toISOString(), day = d => new Date(Date.now() - d * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const sale = (i, address, suburb, d, price, x) => Object.assign({ id: 'S' + i, address, suburb, sold_on: day(d), price, bedrooms: 3, bathrooms: 1, living_areas: 1, floor_m2: 120, land_m2: 600, days_to_sell: 10 + i, property_type: 'House', method: 'Deadline Sale', source: 'reinz', gathered_at: ago(1), photos: [{ path: 'sales/rb/S' + i + '/1.jpg', position: 1 }, { path: 'sales/rb/S' + i + '/2.jpg', position: 2 }], photos_earlier: false, left_out: false, from_comps: false, past_year_in: false, created_at: ago(d), updated_at: ago(d) }, x || {});
const sales = [sale(1, '1 Rbvale Road', 'Rbvale', 20, 640000), sale(2, '2 Rbvale Road', 'Rbvale', 40, 655000, { floor_m2: 131 }), sale(3, '3 Rbvale Road', 'Rbvale', 60, 990000, { floor_m2: 240 }), sale(4, 'Lot 4 Rbvale Road', 'Rbvale', 80, 610000, { property_type: 'Section', floor_m2: null, bedrooms: null, photos: [] }),
  sale(5, '5 Rbclair Street', 'St Rbclair', 90, 670000, { floor_m2: 100 }), sale(6, '6 Rbclair Street', 'Saint Rbclair', 100, 450000, { floor_m2: 80 }), sale(7, '7 Rbhill Way', 'Rbhill', 30, 500000), sale(8, '8 Rbdale Way', 'Rbdale', 35, 510000), sale(9, '9 Rbvale Road', 'Rbvale', 500, 650000)];
const objects = {}; sales.forEach(s => s.photos.forEach(p => { objects[p.path] = { size: 9, mime: 'image/jpeg', bucket: 'sales-library' }; }));
['clips/rb1.mp4', 'clips/rb2.mp4'].forEach(p => { objects[p] = { size: 9, mime: 'video/mp4', bucket: 'header-library' }; }); ['stills/rb1.jpg', 'stills/rb2.jpg'].forEach(p => { objects[p] = { size: 9, mime: 'image/jpeg', bucket: 'header-library' }; });
const person = (id, first, x) => Object.assign({ id, kind: 'person', display_name: first + ' Rbtest', first_name: first, preferred_name: first, status: 'active', relationship: 'lead', marketing_consent: 'unknown', aml_status: 'none', notes: 'PRIVATE-NOTE hopes for a lot', created_at: ago(9), updated_at: ago(9) }, x || {});
const m = (id, c, kind, value, got) => ({ id, contact_id: c, kind, value, value_norm: value.replace(/\s/g, ''), is_primary: true, got: got || 'given', source: 'lead', created_at: ago(9) });
const lead = (id, kind, c, p, x) => Object.assign({ id, kind, status: 'open', place: 'PRIVATE-PLACE', property_id: p, contact_id: c, came_from: 'Letter', link: '', told_by: '', said: 'PRIVATE-SAID', notes: 'PRIVATE-NOTES', created_at: ago(9), updated_at: ago(9), created_by: AGENT }, x || {});
const fact = (id, key, value) => ({ v: { id, property_id: 'P1', key, value, source: 'agent', at: ago(9), created_at: ago(9) }, c: { property_id: 'P1', key, value_id: id, chosen_by: 'tim', chosen_at: ago(9) } });
const seed = () => ({
  properties: [{ id: 'P1', address: '10 Rbsample Street, Rbvale', stage: 'appraisal', profile_only: true, created_at: ago(9), updated_at: ago(9) }, { id: 'P2', address: '20 Rbowner Road, Saint Rbclair', stage: 'live', profile_only: false, created_at: ago(90), updated_at: ago(9) }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [],
  crm_contacts: [person('C1', 'Robin'), person('C2', 'Sam', { relationship: 'contact' }), person('C3', 'Pat')], crm_contact_methods: [m('M1', 'C1', 'email', 'rb-robin@example.com', 'found'), m('M2', 'C1', 'mobile', '029 9999 9901'), m('M3', 'C2', 'email', 'rb-sam@example.com')],
  leads: [lead('L1', 'seller', 'C1', 'P1'), lead('L2', 'buyer', 'C3', null)], lead_people: [{ id: 'LP1', lead_id: 'L1', contact_id: 'C1', part: 'owner', connect_first: true, created_at: ago(9) }, { id: 'LP2', lead_id: 'L2', contact_id: 'C3', part: 'buyer', connect_first: true, created_at: ago(9) }],
  person_links: [], crm_tasks: [], property_fact_values: [fact('F1', 'pBed', '3').v], property_profile: [fact('F1', 'pBed', '3').c],
  market_sales: sales, suburb_groups: [{ id: 'G1', name: 'Rbhill suburbs', kind: 'group', mode: 'one_suburb', suburbs: ['Rbdale', 'Rbhill'], note: '', created_at: ago(9), updated_at: ago(9) }], storageObjects: objects, storage_objects: objects,
  header_clips: [{ id: 'H1', title: 'Rb gardens', path: 'clips/rb1.mp4', still_path: 'stills/rb1.jpg', credit: 'Rb Tourism', is_default: true, sort_order: 1, archived_at: null, created_at: ago(9) }, { id: 'H2', title: 'Rb beach', path: 'clips/rb2.mp4', still_path: 'stills/rb2.jpg', credit: 'Rb Tourism', is_default: false, sort_order: 2, archived_at: null, created_at: ago(9) }],
  tim_reviews: [{ id: 'V1', reviewer: 'Rb A.', rating: 5, reviewed_on: day(30), body: 'Rb first words.', ticked: true, removed_at: null }, { id: 'V2', reviewer: 'Rb B.', rating: 5, reviewed_on: day(60), body: 'Rb second words, just as they were written.', ticked: true, removed_at: null }, { id: 'V3', reviewer: 'Rb C.', rating: 5, reviewed_on: day(5), body: 'Not ticked.', ticked: false, removed_at: null }],
});
(async () => {
  const b = await chromium.launch({ args: ['--no-sandbox'] });
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000);
    await ctx.route('**/*', r => { const u = r.request().url();
      if (u.startsWith('https://cdn.jsdelivr.net/')) return r.fulfill({ contentType: 'application/javascript', body: mock });
      if (u.startsWith(PK + '/onboarding/portal.js')) return r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle });
      if (u.startsWith(PK + '/catalogue.js')) return r.fulfill({ contentType: 'application/javascript', body: cat });
      if (u.startsWith(PK + '/portal')) return r.fulfill({ status: 200, contentType: 'text/html', body: shell });
      if (/^(data|blob):/.test(u)) return r.continue();
      return r.fulfill({ status: 404, body: '' }); });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message));
    p.on('console', x => { if (x.type() === 'error' && !/Failed to load resource|Failed to fetch|not found|404/.test(x.text())) errs.push(scheme + ' console: ' + x.text().slice(0, 300)); });
    await p.goto(PB); await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
    return { ctx, p };
  };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const put = (p, f, a) => p.evaluate(([f, a]) => { const d = JSON.parse(localStorage.getItem('mockdb')); new Function('d', 'a', f)(d, a); localStorage.setItem('mockdb', JSON.stringify(d)); }, [f, a]);
  const T = (p, s) => p.evaluate(s => (document.querySelector(s) || {}).innerText || '', s);
  const wide = async (p, w) => { const n = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth); expect(n <= 0, w + ': no sideways scroll at 390, over by ' + n); };
  const at = p => p.url().replace(PB, '');
  const saved = p => p.waitForFunction(() => (document.querySelector('#arMsg') || {}).textContent === 'Saved');
  const has = (t, l, w) => l.forEach(s => expect(t.includes(s), w + ' says "' + s + '": ' + t.slice(0, 700)));
  try {
    for (const scheme of ['light', 'dark']) {
      const { ctx, p } = await mk(scheme), shot = n => p.screenshot({ path: `area_${n}_${scheme}.png`, fullPage: true });
      // from the lead
      await p.goto(PB + 'leads/L2'); await p.waitForSelector('#ldPage'); expect(await p.locator('[data-armake]').count() === 0, 'a buyer\'s lead has no button: their person does');
      await p.goto(PB + 'leads/L1'); await p.waitForSelector('[data-armake]'); await wide(p, 'the lead'); await shot('lead');
      await p.click('[data-armake]'); await p.waitForSelector('#arSetup'); expect(/^area-reports\/[^/]+\/setup$/.test(at(p)), 'the steps have addresses: ' + at(p)); const RID = at(p).split('/')[1];
      let t = await T(p, '#arSetup'); has(t, ['Robin Rbtest', '10 Rbsample Street, Rbvale', 'Rbvale (main)', 'in the past year. Type both prices', 'Rb gardens · Rb A.', 'Not saved yet'], 'set up');
      expect(await p.inputValue('#arLow') === '' && await p.inputValue('#arHigh') === '' && await p.inputValue('#arBed') === '3', 'the price boxes start empty; what is on record is there');
      expect(await p.locator('#arAddr, input[name="arKind"], #arOwn, input[name="arTol"]').count() === 0, 'nothing of a buyer\'s on a lead\'s report');
      // the count, as he types
      await p.fill('#arLow', '600,000'); await p.fill('#arHigh', '700000'); await p.waitForFunction(() => /3 sales sit in that range, out of 4 sales/.test(document.querySelector('#arCount').innerText)); expect(!/suggest|recommend/i.test(await T(p, '#arSetup')), 'a count, never a suggestion');
      // suburbs: Saint and St are one; the group comes in together
      await p.fill('#arSubNew', 'st rbclair'); await p.press('#arSubNew', 'Enter'); await p.waitForFunction(() => /Saint Rbclair/.test(document.querySelector('#arSubs').innerText)); await p.fill('#arSubNew', 'Rbhill'); await p.click('#arSubAdd'); await p.waitForFunction(() => /Rbhill suburbs/.test(document.querySelector('#arSubs').innerText));
      let d = await db(p), r = d.area_reports[0]; expect(JSON.stringify(r.suburbs.map(x => x.toLowerCase())) === '["rbvale","saint rbclair","rbhill","rbdale"]', 'the suburbs kept, the group whole: ' + r.suburbs);
      expect(await p.inputValue('#arLow') === '600,000', 'the prices stay through the redraw'); await p.waitForFunction(() => /4 sales sit in that range, out of 8 sales/.test(document.querySelector('#arCount').innerText));
      await p.locator('#arSubs .ar-sub').nth(2).locator('[data-arsuboff]').click(); await p.waitForFunction(() => !/Rbhill/.test(document.querySelector('#arSubs').innerText)); d = await db(p); expect(d.area_reports[0].suburbs.length === 2, 'the whole group goes together too');
      // a fact the property lacks goes to its profile once
      await p.fill('#arFloor', '125'); await saved(p); d = await db(p); expect(d.area_reports[0].subject.floor_m2 === 125 && (d.property_fact_values || []).some(v => v.property_id === 'P1' && v.key === 'pFloor' && String(v.value) === '125'), 'the floor area is on the report and the property: ' + JSON.stringify(d.property_fact_values));
      await p.fill('#arFloor', 'abc'); await p.waitForSelector('#arMsg[data-kind="err"]'); expect(/Use numbers/.test(await T(p, '#arMsg')), 'a wrong box says why'); await p.fill('#arFloor', '125'); await saved(p);
      await p.click('#arLook summary'); await p.waitForSelector('#arClips img'); await p.click('#arClips label:has-text("Rb beach")'); await saved(p); await p.selectOption('#arRev', 'V2'); await p.waitForFunction(() => /just as they were written/.test(document.querySelector('.ar-rev').textContent)); expect(await p.locator('#arRev option').count() === 2, 'only ticked reviews');
      await p.fill('#arBook', 'http://rb'); await p.click('#arBookSave'); await p.waitForFunction(() => /Paste the whole link/.test(document.querySelector('#arBookFold').innerText)); await p.fill('#arBook', 'https://book.example.com/rb'); await p.click('#arBookSave'); await p.waitForFunction(() => /every seller's report/.test(document.querySelector('#arBookFold').innerText));
      await wide(p, 'set up'); await shot('setup');
      // the draft is kept: from the lead again, the same one
      await p.goto(PB + 'leads/L1'); await p.waitForSelector('.ar-lines li'); expect(/Draft/.test(await T(p, '.ar-slot')), 'a line on the lead'); await p.click('[data-armake]'); await p.waitForSelector('#arSetup'); expect(at(p) === `area-reports/${RID}/setup` && await p.inputValue('#arLow') === '600,000', 'the same draft opens again');
      // check the sales
      await p.click('#arNext'); await p.waitForSelector('#arSales'); t = await T(p, '#arSales'); has(t, ['4 sales in range', 'Bare section', 'No photos', 'Add photos', 'Have a look: one is a bare section and one has no photos', '4 photo tiles', 'Saint Rbclair'], 'check the sales');
      expect(await p.locator('[data-artick]:checked').count() === 4 && !/\bworth\b/i.test(t), 'every sale starts ticked');
      await p.locator('[data-artick="S2"]').uncheck(); await saved(p); expect(/3 photo tiles, 1 left out/.test(await T(p, '#arTicked')), 'left out: ' + await T(p, '#arTicked')); await wide(p, 'the sales'); await shot('sales');
      await p.click('[data-arsort="low"]'); expect((await p.locator('.ar-sale').first().innerText()).includes('Lot 4') && await p.locator('[data-artick="S2"]').isChecked() === false, 'sorted, his choice kept');
      // the preview, drawn as the page draws it
      await p.click('#arNext'); await p.waitForSelector('#arPreview .arp h1'); await p.locator('#arPreview .aph').first().scrollIntoViewIfNeeded(); await p.waitForSelector('#arPreview .aph img'); t = await T(p, '#arPreview .arp');
      has(t, ['Prepared for Robin Rbtest', 'A year of property sales in Rbvale', 'just as they were written', 'your home at 10 Rbsample Street', 'Video: Rb Tourism', '2 Rbvale Road'], 'the preview');
      const pv = await p.evaluate(() => ({ tiles: [...document.querySelectorAll('.atile h3')].map(x => x.textContent), rows: document.querySelectorAll('.arp tr[data-row]').length, dots: new Set([...document.querySelectorAll('.arp .mk-sale')].map(x => x.dataset.id)).size, book: (document.querySelector('[data-abook]') || {}).href, vid: (document.querySelector('[data-avid]') || {}).src || '' }));
      expect(pv.tiles.join() === '1 Rbvale Road,Lot 4 Rbvale Road,5 Rbclair Street' && pv.rows === 6 && pv.dots === 6 && pv.book === 'https://book.example.com/rb', 'the one left out keeps its row and its dot: ' + JSON.stringify(pv));
      expect(!/PRIVATE/.test(await p.evaluate(() => document.querySelector('.arp').innerHTML)), 'no words of his own in it'); await wide(p, 'the preview'); await shot('preview');
      d = await db(p); expect(!(d.area_report_copies || []).length && !(d.area_report_visits || []).length, 'a preview seals nothing and is no visit');
      // make it, and send it himself
      await p.locator('[data-armakeit]').first().click(); await p.waitForSelector('#arSend'); expect(at(p) === 'area-reports/' + RID, 'on to Send'); t = await T(p, '#arSend');
      has(t, ['Ready to send', 'portal.dunnerstunner.co.nz/area/10-rbsample-street-', 'Open a text to Robin', 'Nothing goes out by itself', 'Marks Robin "Prospective seller"', 'stays in Leads until you tap "I\'ve connected"', 'Not opened'], 'send');
      expect(await p.locator('#arMail').count() === 0, 'their email was found, not invited: no email offered');
      const link = await T(p, '#arUrl'), sms = await p.getAttribute('#arText', 'href'); expect(/^portal\.dunnerstunner\.co\.nz\/area\/10-rbsample-street-[A-Za-z0-9]{14}$/.test(link) && sms.startsWith('sms:+642999999901?') && decodeURIComponent(sms).includes('Hi Robin, ') && decodeURIComponent(sms).includes('https://' + link), 'the text holds the link: ' + sms);
      await wide(p, 'send'); await shot('send'); await p.check('input[name="arHow"][value="text"]'); await p.click('#arSent'); await p.waitForSelector('#arIsSent');
      d = await db(p); const touch = (d.crm_communications || []).filter(c => c.source === 'area_report'); expect(/Sent today, by text/.test(await T(p, '#arIsSent')) && d.leads[0].prospective_seller_at && d.leads[0].status === 'open' && !d.leads[0].connected_at && touch.length === 1 && touch[0].channel === 'sms' && touch[0].summary === 'Sent an area report: Rbvale, for 10 Rbsample Street', 'marked, the lead still a lead, one touch: ' + JSON.stringify(touch));
      expect(!(d.email_log || []).length && !(d.text_log || []).length, 'the portal sent nothing');
      await p.goto(PB + 'leads/L1'); await p.waitForSelector('#ldProspective'); expect(/Prospective seller/.test(await T(p, '.ar-slot')) && /Sent an area report/.test(await T(p, '#ldPage')), 'the lead shows the mark, and the touch'); await shot('lead_sent');
      await p.goto(PB + 'area-reports/' + RID); await p.click('#arUnsent'); await p.waitForSelector('#arSent'); d = await db(p); expect(!d.leads[0].prospective_seller_at && !(d.crm_communications || []).some(c => c.source === 'area_report') && !d.crm_contacts[0].last_contacted_at, '"Not sent after all" takes the mark and the touch back');
      await p.click('#arSent'); await p.waitForSelector('#arIsSent');
      // off and on
      await p.click('#arOff'); expect(await p.locator('#arIsOff').count() === 0, 'off asks twice'); await p.click('#arOff'); await p.waitForSelector('#arIsOff'); expect(await p.locator('#arCopy, #arText').count() === 0 && (await db(p)).area_reports[0].status === 'off', 'off: nothing to copy'); await p.click('#arOn'); await p.waitForSelector('#arCopy'); expect((await db(p)).area_reports[0].status === 'sent', 'on again, still sent');
      // sales since, a correction, visits, Update it
      const c1 = JSON.stringify((await db(p)).area_report_copies[0]);
      await put(p, "d.market_sales.push(Object.assign({},d.market_sales[0],{id:'S10',address:'10 Rbvale Road',price:620000})); d.market_sales[0].price=641000; d.area_report_visits=[{id:'VV1',report_id:a,visit:1,at:new Date(Date.now()-864e5).toISOString()},{id:'VV2',report_id:a,visit:2,at:new Date().toISOString()}]", RID);
      await p.goto(PB + 'area-reports'); await p.waitForSelector('#arRows'); t = await T(p, '#arRows'); has(t, ['Robin Rbtest', '10 Rbsample Street', 'sent today', 'Opened twice, last today', '1 sale since', 'Update it'], 'the list'); await wide(p, 'the list'); await shot('list');
      await p.goto(PB + 'area-reports/' + RID + '/copy'); await p.waitForSelector('#arPreview .arp h1'); expect(/\$640,000/.test(await T(p, '.arp')) && !/641,000|10 Rbvale Road/.test(await T(p, '.arp')), 'the sealed copy stays as it was sent, whatever the library says now');
      await p.goto(PB + 'area-reports/' + RID); await p.waitForSelector('#arUpdate'); await p.click('#arUpdate'); await p.waitForFunction(() => /No new sales since/.test((document.querySelector('#arUpd') || {}).innerText)); d = await db(p);
      expect(d.area_report_copies.length === 2 && JSON.stringify(d.area_report_copies[0]) === c1 && d.area_report_copies[1].content.rows.length === 7 && await T(p, '#arUrl') === link, 'Update it: a second copy on the same link, the first untouched');
      expect(await p.locator('#arBin').count() === 0, 'a made one has no throw away'); await p.goto(PB + `area-reports/${RID}/setup`); await p.waitForSelector('#arSetup'); expect(await p.locator('#arBin').count() === 0, 'nor on its set-up');

      // a buyer, from People, with New on the list
      await p.goto(PB + 'area-reports'); await p.click('#arNew'); await p.fill('#arNewQ', 'sam'); await p.click('[data-arwho="C2"]'); await p.waitForSelector('#arSetup'); await p.click('label:has(input[value="buyer"])'); await p.waitForSelector('#arAddr'); d = await db(p);
      expect(d.area_reports.length === 2 && d.area_reports[1].kind === 'buyer' && d.area_reports[1].lead_id === null, 'Looking to buy: one draft, not two: ' + d.area_reports.map(x => x.kind)); const BID = d.area_reports[1].id;
      expect(await p.locator('#arBook').count() === 0, 'a buyer\'s has no booking link to set'); await p.fill('#arSubNew', 'Rbvale'); await p.click('#arSubAdd'); await p.waitForFunction(() => /Rbvale/.test(document.querySelector('#arSubs').innerText));
      await p.fill('#arLow', '600000'); await p.fill('#arHigh', '650000'); await p.waitForFunction(() => /3 sales sit/.test(document.querySelector('#arCount').innerText)); await p.click('#arWiden'); await p.waitForFunction(() => /4 sales sit/.test(document.querySelector('#arCount').innerText)); expect(await p.inputValue('#arLow') === '540,000' && await p.inputValue('#arHigh') === '715,000', 'Widen: 10% more each side');
      await p.click('label:has(input[name="arBy"][value="floor"])'); await p.waitForSelector('input[name="arTol"]'); expect(await p.locator('input[name="arTol"]:checked').inputValue() === '20' && (await p.locator('input[name="arTol"]').count()) === 4, '10, 20, 30 or 40%, starting at 20%');
      await p.fill('#arAddr', '88 Rbother Lane, Rbvale'); await p.fill('#arFloor', '110'); await p.waitForFunction(() => /3 sales have|2 sales have/.test(document.querySelector('#arCount').innerText)); await shot('buyer'); await wide(p, 'a buyer\'s set-up');
      // the home is one of his own listings: floor area, and no price range left anywhere
      await p.fill('#arAddr', '20 Rbowner Rd, Saint Rbclair'); await p.press('#arAddr', 'Tab'); await p.waitForFunction(() => { const o = document.querySelector('#arOwn'); return o && o.checked && o.disabled; }); d = await db(p); r = d.area_reports[1]; expect(r.own_listing && r.choose_by === 'floor' && r.price_low === null && r.price_high === null && await p.locator('#arLow, input[name="arBy"]').count() === 0, 'his own listing: the price range is gone from the page and the record');
      await p.goto(PB + `area-reports/${BID}/preview`); await p.waitForSelector('#arCant'); expect(/Add the home's floor area first/.test(await T(p, '#arCant')), 'what is missing is said: ' + await T(p, '#arCant'));
      await p.goto(PB + `area-reports/${BID}/setup`); await p.waitForSelector('#arFloor'); await p.fill('#arFloor', '120'); await saved(p); await p.goto(PB + `area-reports/${BID}/preview`); await p.waitForSelector('.arp h1'); t = await T(p, '.arp'); expect(t.includes('I act for the sellers of 20 Rbowner Rd') && await p.locator('[data-abook]').count() === 0, 'the buyer\'s line, no booking'); await shot('preview_buyer');
      await p.locator('[data-armakeit]').first().click(); await p.waitForSelector('#arSend'); expect(await p.locator('#arMail').count() === 1 && await p.locator('#arText').count() === 0 && !/Prospective/.test(await T(p, '#arSend')), 'they gave their email: a drafted one is offered; no seller\'s mark');
      const ml = decodeURIComponent(await p.getAttribute('#arMail', 'href')); expect(ml.startsWith('mailto:rb-sam@example.com?subject=A year of property sales in Rbvale') && !/\u2014/.test(ml), 'the drafted email: ' + ml); await p.click('#arSent'); await p.waitForSelector('#arIsSent');
      d = await db(p); const bc = d.area_report_copies.find(c => c.report_id === BID).content; expect(!('range' in bc) && !('booking' in bc) && !/PRIVATE|600000|715000/.test(JSON.stringify(bc).replace(/"rows":.*?\]\],/, '')), 'the buyer\'s copy holds no range, no booking link and nothing private');
      await p.goto(PB + 'people/C2'); await p.waitForSelector('.ar-lines li'); expect(/for a buyer/.test(await T(p, '.ar-slot')), 'a line on the person'); await wide(p, 'the person'); await shot('person');
      // from the property; thrown away
      await p.goto(PB + 'properties/P2'); await p.waitForSelector('#pf-area'); expect(await p.locator('#pf-area .ar-slot').count() === 1, 'a fold on the property'); await p.click('#pf-area > summary'); await p.click('[data-armake]'); await p.waitForSelector('#arSetup'); await p.click('#arBin'); expect((await db(p)).area_reports.length === 3, 'throwing away asks twice'); await p.click('#arBin'); await p.waitForSelector('#arRows'); expect((await db(p)).area_reports.length === 2, 'the draft is gone');
      // the page can't write the tables or call the door's functions
      const no = await p.evaluate(async () => { const c = window.supabase.createClient('x', 'y'), o = []; for (const f of [() => c.from('area_reports').update({ status: 'off' }).eq('id', 'x'), () => c.from('area_report_copies').insert({ id: 'x' }), () => c.rpc('area_report_public_open', { p_code: 'x' })]) { try { const r = await f(); o.push(r.error ? r.error.message : 'let in'); } catch (e) { o.push(e.message); } } return o; }); expect(no.every(x => /denied/.test(x)), 'writes only through the functions: ' + no);
      await ctx.close();
    }
  } catch (e) { errs.push('crash: ' + e.stack.slice(0, 900)); }
  await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})();
