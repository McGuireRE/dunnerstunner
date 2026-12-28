// Tim, 27 December 2026 ("I would like this look applied to all profile cards under properties and appraisals too"): the Properties and
// Appraisals lists as the picture tiles of Leads and People. The home's picture, the camera where there is none (its photo goes onto the
// home), a plain house for an appraisal with no home on file, what each tile says, where a tap goes, an appraisal's actions under its row,
// Removed still plain rows, no sideways scroll at 390 in light and dark, and more across on a laptop. SHOTS_DIR=folder keeps pictures.
const { chromium } = require('playwright'), path = require('path'), H = require('./tiles-help.js');
const errs = [], out = {}, SHOTS = process.env.SHOTS_DIR || '';
const av = (id, property_id, address, extra) => Object.assign({ id, property_id, title: 'Market appraisal', address, prepared_for: '', status: 'draft', kind: 'standard', fields: {}, sections: [], setup: {}, private_notes: '', created_at: H.ago(9), updated_at: H.ago(4) }, extra);
const seed = () => { const s = H.seed();
  s.appraisal_views = [av('AV1', 'P1', '1 File Street, Mosgiel, Dunedin', { prepared_for: 'Dev Example', updated_at: H.ago(1), setup: { v: 1 } }), av('AV2', 'P2', '2 File Street, Mosgiel, Dunedin', { updated_at: H.ago(2) }), av('AV3', null, '', { updated_at: H.ago(3) }),
    av('AV4', 'P2', '2 File Street, Mosgiel, Dunedin'), av('AV9', 'P1', '1 File Street, Mosgiel, Dunedin', { status: 'sent' })];
  s.appraisal_snapshots = [{ id: 'S9', appraisal_id: 'AV9', chain_id: 'AV9', property_id: 'P1', version: 1, content: {}, paths: [], recipients: [], sent_at: H.ago(9), sealed_at: H.ago(9) }];
  s.agreements = [{ id: 'A1', ref: 'MRE-2026-1001', address: '1 File Street, Mosgiel, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: H.ago(5), updated_at: H.ago(5) }];
  s.appraisal_versions = []; s.appraisal_comps = []; s.appraisal_media = []; s.appraisal_assets = []; return s; };
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  await Promise.all([['light', 390], ['dark', 390], ['light', 1280]].map(async ([scheme, width]) => {
    const T = await H.open(b, { width, scheme, errs, seed, scale: SHOTS ? 2 : 1 }), p = T.p, S = `${scheme} ${width}: `, at = () => p.evaluate(() => location.pathname);
    const shot = n => SHOTS ? p.screenshot({ path: path.join(SHOTS, `${n}-${scheme}-${width}.png`) }) : null;
    const pics = sel => p.$$eval(sel, l => Object.fromEntries(l.map(x => [x.dataset.prop || x.dataset.apvrow, (x.querySelector('img.lt-img') || { dataset: {} }).dataset.doc || (x.querySelector('.lt-cam') ? 'camera' : x.querySelector('.lt-ini svg') ? 'house' : 'nothing')])));
    const cols = s => p.$eval(s, e => getComputedStyle(e).gridTemplateColumns.split(' ').length);

    // ── Properties ──
    await T.go('properties', 1500); await shot('properties');
    const tiles = await pics('#pPropTiles > li'); if (width === 390) out[scheme] = tiles;
    ok(tiles.P1 === 'D7' && tiles.P2 === 'camera' && tiles.R3 === 'D3' && (await T.txt('li[data-prop="R3"] .lt-kind')) === 'Lead', S + 'the home\'s picture, or the camera; a home from a lead beside the files (105): ' + JSON.stringify(tiles));
    ok(await p.$eval('li[data-prop="P1"] img.lt-img', i => i.naturalWidth > 0), S + 'the picture is drawn');
    const says = await T.txt('li[data-prop="P1"] .lt-t');
    ok((await T.txt('li[data-prop="P1"] .lt-kind')) === 'On the market' && /^1 File StreetMosgiel · Dev · MRE-2026-1001Updated /.test(says) && !/Dunedin/.test(says), S + 'its stage, street, suburb, owners, reference and date: ' + says);
    ok(!(await T.side()) && ((await cols('#pPropTiles')) === (width === 390 ? 2 : 5) || (width > 390 && (await cols('#pPropTiles')) >= 4)), S + 'two across on a phone, more on a laptop: ' + await cols('#pPropTiles'));
    ok(await p.$eval('li[data-prop="P1"] a.lt-go', a => a.getAttribute('href')) === '/portal/properties/P1', S + 'a plain address on the tile');
    await p.click('[data-filter="signed"]'); await T.wait(900); ok(JSON.stringify(await pics('#pPropTiles > li')) === '{"P1":"D7"}', S + 'a chip keeps only its homes, with their pictures');
    await p.click('[data-filter="all"]'); await T.wait(900);
    await p.locator('li[data-prop="P1"]').scrollIntoViewIfNeeded(); await p.evaluate(() => document.querySelector('li[data-prop="P1"]').scrollIntoView({ block: 'center' })); { const r = await p.locator('li[data-prop="P1"] .lt-pic').boundingBox(); await p.mouse.click(r.x + 60, r.y + r.height / 2); } await T.wait(900); ok((await at()) === '/portal/properties/P1', S + 'a tap on the picture opens the file: ' + await at());

    // ── Appraisals ──
    await T.go('appraisals', 1500); await shot('appraisals');
    const a = await pics('#apvRows > li.lt'); ok(JSON.stringify(a) === JSON.stringify({ AV1: 'D7', AV2: 'camera', AV3: 'house', AV4: 'camera' }), S + 'the home\'s picture, the camera, or a plain house: ' + JSON.stringify(a));
    ok((await T.txt('li[data-apvrow="AV1"] .lt-kind')) === 'Draft' && /^1 File StreetMosgiel · Dev ExampleUpdated /.test(await T.txt('li[data-apvrow="AV1"] .lt-t')) && /^No address yetno owner yet/.test(await T.txt('li[data-apvrow="AV3"] .lt-t')), S + 'what a tile says: ' + await T.txt('li[data-apvrow="AV1"] .lt-t'));
    // the actions: a full line under the tile's row, and the tile beside it stays beside it
    const box = s => p.$eval(s, e => { const r = e.getBoundingClientRect(); return { l: r.left, r: r.right, t: r.top, b: r.bottom }; });
    const n0 = await box('li[data-apvrow="AV2"]'); await p.click('[data-apvmore="AV1"]'); await T.wait(200); await shot('appraisals-more');
    const act = await box('#apvAct-AV1'), one = await box('li[data-apvrow="AV1"]'), two = await box('li[data-apvrow="AV2"]'), grid = await box('#apvRows');
    ok((await at()) === '/portal/appraisals' && act.t >= one.b && act.r - act.l >= grid.r - grid.l - 2 && two.t === one.t && two.l === n0.l && !(await T.side()), S + 'the actions open under the row: ' + JSON.stringify([one, two, act]));
    ok((await T.all('#apvAct-AV1 .toolbar > *')).join('|') === 'See their pages|Present|Archive|Delete', S + 'a draft\'s actions');
    await p.click('[data-apvmore="AV1"]'); await T.wait(100); ok(await p.$eval('#apvAct-AV1', x => x.hidden), S + 'and shut again');
    // a photo taken on a tile goes onto the home, and both its appraisals show it
    await p.setInputFiles('li[data-apvrow="AV2"] [data-homecam]', { name: 'front.png', mimeType: 'image/png', buffer: PNG }); await T.wait(2500);
    const filed = (await T.db()).property_documents.filter(d => d.property_id === 'P2'); ok(filed.length === 1 && filed[0].kind === 'Photo', S + 'one photo filed on the home: ' + JSON.stringify(filed.map(d => d.kind)));
    ok(!(await T.has('li[data-apvrow="AV2"] .lt-cam')) && !(await T.has('li[data-apvrow="AV4"] .lt-cam')) && (await at()) === '/portal/appraisals', S + 'and both appraisals of it show it');
    await T.go('properties', 1500); ok((await pics('#pPropTiles > li')).P2 === filed[0].id, S + 'and so does its Properties tile');
    await T.go('appraisals', 1200); await p.click('[data-apvtab="sent"]'); await T.wait(900);
    ok(JSON.stringify(await pics('#apvRows > li.lt')) === '{"AV9":"D7"}' && /Sent \d+/.test(await T.txt('li[data-apvrow="AV9"] .lt-by')) && (await T.txt('li[data-apvrow="AV9"] .lt-kind')) === 'Sent', S + 'the sent one: ' + await T.txt('li[data-apvrow="AV9"]'));
    await p.click('[data-apvtab="drafts"]'); await T.wait(500); await p.click('[data-apvmore="AV3"]'); await p.click('#apvAct-AV3 [data-apvdo="remove"]'); await T.wait(700); await p.click('[data-apvtab="removed"]'); await T.wait(500);
    ok((await p.$$('#apvRows tr')).length === 1 && !(await T.has('.lt')) && !(await T.side()), S + 'Removed stays plain rows');
    await p.click('[data-apvtab="drafts"]'); await T.wait(600); await p.click('li[data-apvrow="AV1"] .lt-go'); await T.wait(700); ok((await at()) === '/portal/appraisals/AV1/steps' && (await T.has('#stHub')), S + 'a tap on a draft opens its steps (118)');
    await T.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1));
})().catch(e => { console.error(e); process.exit(1); });
