// The Sales library and the for-sale list (113, AUTOSAVE-PLAN.md): they feed the public report, the sale texts and his appraisals, so a
// correction is still Tim's own tap, and what he typed is kept on this device until then. At 390 px, light and dark, against the mock database.
// Made-up homes.
const K = require('./diary-kit.js');
const errs = [], S1 = '11111111-6666-4aaa-8aaa-000000000001', H1 = '11111111-5555-4aaa-8aaa-000000000001', now = new Date().toISOString(), day = n => new Date(Date.now() - n * 864e5).toISOString().slice(0, 10);
const seed = () => Object.assign(K.seed(), { sale_corrections: [], property_notes: [], suburb_groups: [], market_months: [], appraisal_comps: [],
  market_sales: [{ id: S1, suburb: 'Testville', sold_on: day(20), price: 600000, address: '31 Example Street', bedrooms: 3, bathrooms: 1, living_areas: null, floor_m2: 90, land_m2: null, property_type: 'House', days_to_sell: null, method: 'Auction', ad_text: '', source: 'reinz', source_ref: null, listing_id: null, gathered_at: now, photos: [], photos_earlier: false, field_sources: {}, from_comps: false, past_year_in: false, left_out: false, created_at: now, updated_at: now }],
  for_sale_homes: [{ id: H1, address: '32 Example Street', suburb: 'Testville', listing_id: null, status: 'for_sale', offered_for: null, offered_for_more: [], method: 'Asking price', price: 500000, listed_on: day(20), bedrooms: null, bathrooms: null, living_areas: null, floor_m2: null, land_m2: null, cv: null, agency: '', ad_text: '', source: 'relab', source_ref: null, source_url: null, gathered_at: null, photos: [], field_sources: {}, note: '', sale_id: null, sold_marked_at: null, not_sale_ids: [], checked_on: null, created_at: now, updated_at: now }] });
(async () => {
  const b = await K.chromium.launch();
  await Promise.all(['light', 'dark'].map(async scheme => {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    const line = () => k.text('#pKeepLine'), val = s => p.inputValue(s), fixes = async () => (await k.db()).sale_corrections, page = 'appraisals/sales/' + S1, fine = async w => expect(!(await k.side()), 'sideways scroll: ' + w);
    // a sale's figures: half way through a correction, the page goes, and it is all there again
    await k.signIn(seed()); await k.go(page, 1800); await p.click('#slPen'); await k.wait(700); await p.fill('#slIn-bedrooms', '4'); await p.fill('#slEditNote', 'A sleepout'); await p.click('#slAdEdit summary'); await p.fill('#slAdIn', 'Sunny and warm.'); await p.fill('#slNote', 'New roof'); await k.wait(1500);
    expect(!(await fixes()).length && !(await k.db()).property_notes.length && /Kept on this phone until you save/.test(await line()), 'nothing goes by itself: ' + await line()); await k.go('', 1500); expect(/Sale: 31 Example Street/.test(await k.text('#pKeep')), 'on Home: ' + await k.text('#pKeep'));
    await p.click('#pKeep .rowgo'); await k.wait(1800); expect(await val('#slIn-bedrooms') === '4' && await val('#slEditNote') === 'A sleepout' && await val('#slAdIn') === 'Sunny and warm.' && await val('#slNote') === 'New roof' && await p.locator('#slAdIn').isVisible(), 'all back'); await fine('a sale'); await p.screenshot({ path: __dirname + '/out/keep_sale_' + scheme + '.png' });
    // each of his taps saves its own part, and keeps the rest
    await p.click('#slEditSave'); await k.wait(1800); let L = await fixes(); expect(L.length === 1 && L[0].field === 'bedrooms' && L[0].note === 'A sleepout', 'the figure: ' + JSON.stringify(L.map(x => x.field))); expect(!(await p.locator('#slIn-bedrooms').count()) && await val('#slNote') === 'New roof' && await val('#slAdIn') === 'Sunny and warm.', 'the rest still waits');
    await p.click('#slNoteAdd'); await k.wait(1500); expect((await k.db()).property_notes.length === 1 && await val('#slNote') === '', 'the note'); if (!(await p.$eval('#slAdEdit', e => e.open))) await p.click('#slAdEdit summary'); await p.click('#slAdSave'); await k.wait(1500); expect((await fixes()).some(x => x.field === 'ad_text') && await p.locator('#pKeepLine').isHidden(), 'the advert: ' + await line());
    // Cancel lets the figures go
    await p.click('#slPen'); await k.wait(700); await p.fill('#slIn-price', '1'); await p.click('#slEditCancel'); await k.wait(900); await k.go(page, 1500); expect(!(await p.locator('#slIn-price').count()) && await p.locator('#pKeepLine').isHidden(), 'cancelled: ' + await line());
    // the for-sale list: the same, and Home goes straight to the home
    await k.go('appraisals/for-sale', 1500); await p.click('#fsOpen-' + H1); await k.wait(900); await p.fill('#fsPrice', '510000'); await p.fill('#fsNote', 'Ask about the drive'); await k.wait(1500); const h = async () => (await k.db()).for_sale_homes[0]; expect((await h()).price === 500000 && /until you save/.test(await line()), 'waits: ' + await line());
    await k.go('', 1500); await p.click('#pKeep .rowgo'); await k.wait(1800); expect(await p.locator('#fsPrice').count() === 1 && await val('#fsPrice') === '510000' && await val('#fsNote') === 'Ask about the drive', 'back at that home'); await fine('the for-sale list'); await p.screenshot({ path: __dirname + '/out/keep_fsale_' + scheme + '.png' });
    await p.click('#fsSave'); await k.wait(1500); expect((await h()).price === 510000 && (await h()).note === 'Ask about the drive' && await p.locator('#pKeepLine').isHidden(), 'saved: ' + await line()); await k.go('', 1500); expect(!(await p.locator('#pKeep [data-kp]').count()), 'Home is clear: ' + await k.text('#pKeep'));
    await k.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
