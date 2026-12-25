// 081, part 1 (Tim, 22 December 2026: "Storyboard nailed it"): the Leads page as picture tiles, against the mock database with the invented
// world in tiles-help.js. One tile a person ("+ 1 more"), a tile for a place with no owner and for a description; kind, source, name, one line;
// the picture (picked for the lead, picked for the person, newest) and the camera square; search, the source row and its counts, Selling and
// Buying, every filter in the panel, "2 of 7 match" and Clear all, the removable chips; Arrange by and the tile's line; Closed and "Now a
// property file"; the List view; what stays on the phone (never the search words); Suggest sources; an older database; no sideways scroll at 390.
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  const T = await H.open(b, { width: 390, scheme: 'light', errs }), p = T.p;
  const names = () => T.all('#ldRows .lt-go'), tap = async (k, v) => { await p.locator(`[data-tf="${k}"][data-v="${v}"]`).first().click(); await T.wait(200); }, said = () => T.txt('.lt-said');
  const is = async (want, m) => { const n = await names(); ok(JSON.stringify([...n].sort()) === JSON.stringify([...want].sort()), `${m}: ${JSON.stringify(n)}`); };
  const S3 = '3 Sample Road, Saint Clair', E14 = '14 Example Street, Mornington', CH = 'Over the road from Brighton Beach, next to the chapel', I8 = '8 Invented Lane, Mornington', ANA = 'Ana Sample', BEN = 'Ben Invented', GUS = 'Gus Pretend';
  // 101 puts the homes at Appraisal and Coming to market on this page as well (pipeline-leads.test.js). Here, a database without it: Leads is
  // exactly as 081 made it
  await p.evaluate(() => localStorage.setItem('mockNo101', '1')); await T.go('leads', 1500);

  // ── the tiles ──
  out.tiles = await T.all('#ldRows > li.lt');
  ok(JSON.stringify(await names()) === JSON.stringify([S3, ANA, BEN, E14, GUS, CH, I8]), 'open leads, next step due first: ' + JSON.stringify(await names()));
  ok(await p.$$eval('#ldRows li[data-person="C1"]', l => l.length) === 1 && /Selling \+ 1 more/.test(await T.txt('li[data-person="C1"]')), 'Ana has one tile for her two goals, "+ 1 more"');
  const kinds = await p.$$eval('#ldRows > li', l => l.map(x => [x.dataset.lead, (x.querySelector('.lt-kind') || {}).textContent, (x.querySelector('.lt-src') || {}).textContent || '']));
  ok(JSON.stringify(kinds) === JSON.stringify([['L4', 'Property', 'Online'], ['L1', 'Person', 'Referral'], ['L6', 'Person', 'Golden Letters'], ['L3', 'Property', 'Spotted it'], ['L7', 'Person', ''], ['L5', 'Description', 'Golden Letters'], ['L8', 'Property', '']]), 'each tile says what it starts from and where it came from: ' + JSON.stringify(kinds));
  ok(/Address not known yet/.test(await T.txt('li[data-lead="L1"]')) && /Skip out the front · Owner not known/.test(await T.txt('li[data-lead="L3"]')) && /Overdue: Second visit/.test(await T.txt('li[data-lead="L4"] .lt-by.late')) && /Call · /.test(await T.txt('li[data-lead="L3"] .lt-by')), 'the small line: what is missing, the sign, and the next step, overdue in the accent');
  const pics = () => p.$$eval('#ldRows > li', l => Object.fromEntries(l.map(x => [x.dataset.lead, (x.querySelector('img.lt-img') || { dataset: {} }).dataset.doc || (x.querySelector('.lt-cam input[data-ldcam]') ? 'camera' : '')])));
  ok(JSON.stringify(await pics()) === JSON.stringify({ L4: 'D3', L1: 'D1', L6: 'D5', L3: 'camera', L7: 'D6', L5: 'D4', L8: 'D8' }), 'pictures: the place, or the person when the place has none, and a camera square when there is none: ' + JSON.stringify(await pics()));
  ok(await p.$$eval('img.lt-img', l => l.every(i => i.getAttribute('src'))), 'every picture has its link');
  const grid = await p.$$eval('#ldRows > li', l => l.slice(0, 3).map(x => { const r = x.getBoundingClientRect(), q = x.querySelector('.lt-pic').getBoundingClientRect(); return { x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), pic: q.height / r.height }; }));
  ok(grid[0].y === grid[1].y && grid[1].x > grid[0].x + 100 && grid[2].y > grid[0].y && grid.every(g => g.pic > 0.4), 'two across on a phone, the picture first: ' + JSON.stringify(grid));
  ok(!(await T.side()), 'no sideways scroll at 390');
  ok(await p.$eval('#ldSrc', e => e.scrollWidth > e.clientWidth), 'the source row scrolls inside itself');
  // the picture he picked for the person comes before the newest, and one picked for the lead before both
  await T.rpc('agent_person_card', { p_contact: 'C1', p_doc: 'D2' }); await T.go('leads', 1200); ok((await pics()).L1 === 'D2', 'the picture picked for the person shows on her tile');
  // a tap on a tile opens the lead; the camera takes a photo onto the place without leaving
  await p.setInputFiles('li[data-lead="L3"] input[data-ldcam="R2"]', { name: 'front.jpg', mimeType: 'image/jpeg', buffer: Buffer.from(await p.evaluate(async () => { const c = document.createElement('canvas'); c.width = 400; c.height = 300; c.getContext('2d').fillRect(0, 0, 400, 300); const bl = await new Promise(r => c.toBlob(r, 'image/jpeg', .8)); return Array.from(new Uint8Array(await bl.arrayBuffer())); })) });
  await p.waitForFunction(() => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).some(d => d.property_id === 'R2'), null, { timeout: 12000 }).catch(() => errs.push('the photo taken on a tile is filed on its place'));
  ok(await T.has('li[data-lead="L3"] img.lt-img'), 'and shows on the tile at once'); await tap('src', 'spotted'); ok(await T.has('li[data-lead="L3"] img.lt-img'), 'and stays there while he filters'); await tap('src', '');

  // ── the source row, the kinds, search ──
  out.sources = await T.all('#ldSrc [data-tf="src"]');
  ok(JSON.stringify(out.sources) === JSON.stringify(['All 7', 'Spotted it 1', 'Golden Letters 2', 'Referral 1', 'Online 1']), 'sources in use, each with its tiles: ' + JSON.stringify(out.sources));
  ok(JSON.stringify(await T.all('[data-ldtab]')) === JSON.stringify(['Selling 6', 'Buying 2']), 'Selling and Buying count tiles, with no second All: ' + JSON.stringify(await T.all('[data-ldtab]')));
  ok(!(await T.has('.lt-said')), 'nothing said while nothing is chosen');
  await tap('src', 'letter'); await is([BEN, CH], 'Golden Letters'); ok(/^2 of 2 leads match\. Clear all$/.test(await said()), 'counted: ' + await said());
  await p.fill('#ldQ', 'brighton'); await T.wait(200); await is([BEN, CH], 'source and search together');
  await p.fill('#ldQ', 'chapel brigh'); await T.wait(200); await is([CH], 'every word typed is looked for'); ok(/^1 of 2 leads matches\./.test(await said()), '"1 of 2 leads matches": ' + await said());
  ok(await p.evaluate(() => document.activeElement.id === 'ldQ'), 'the search box keeps the cursor');
  await tap('src', 'letter'); await is([CH], 'a second tap on the source goes back to all'); await p.fill('#ldQ', '021 555'); await T.wait(200); await is([ANA], 'a number finds its person');
  await p.fill('#ldQ', 'zzz'); await T.wait(200); ok(/No leads match\./.test(await T.txt('#ldOut')) && /^0 of 7 leads match\./.test(await said()), 'nothing found is said');
  await p.click('[data-tfclear]'); await T.wait(200); ok((await names()).length === 7 && (await p.inputValue('#ldQ')) === '', 'Clear all clears the search too');
  await tap('tab', 'buyer'); await is([ANA, GUS], 'Buying'); ok(/^Buying \+ 1 more/.test(await T.txt('li[data-person="C1"] .lt-l')), 'under Buying her tile speaks of the buying'); await tap('tab', 'buyer'); await is([S3, ANA, BEN, E14, GUS, CH, I8], 'a second tap goes back');

  // ── the filter panel ──
  const dot = () => p.$eval('#ldFilter', e => e.classList.contains('on') && e.getAttribute('aria-label') === 'Filter, changed');
  ok(!(await dot()) && (await p.$eval('#ldFp', e => e.hidden)), 'the panel starts shut, with no dot'); await p.click('#ldFilter'); await T.wait(150);
  out.rows = await T.all('#ldFp .lt-fk'); ok(JSON.stringify(out.rows) === JSON.stringify(['Show', 'Starts from', 'Tipped off by', 'Still to find', 'Date added', 'Tags', 'Interested in', 'Suburb', 'Arrange by']), 'the panel rows: ' + out.rows);
  ok(!(await T.side()), 'no sideways scroll with the panel open');
  await tap('start', 'description'); await is([CH], 'starts from a description'); ok(await dot(), 'the Filter button gets its dot'); await tap('start', 'property'); await is([S3, E14, I8], 'a property'); await tap('start', 'person'); await is([ANA, BEN, GUS], 'a person'); await tap('start', '');
  await tap('signs', 'skip'); await tap('signs', 'painting'); await is([E14, I8], 'tipped off by any of the signs chosen'); ok((await T.all('.lt-x')).join('|') === 'Skip out the front ×|Painting and touch-ups ×', 'each is a chip with a cross'); await p.click('[data-tfx="signs"][data-v="skip"]'); await T.wait(150); await is([I8], 'the cross takes one off');
  ok((await p.getAttribute('#ldFp [data-tf="signs"][data-v="skip"]', 'aria-pressed')) === 'false' && !(await p.$eval('#ldFp', e => e.hidden)), 'and in the panel too'); await tap('signs', '');
  await tap('todo', 'owner'); await is([S3, E14, CH, I8], 'owner still to find'); await tap('todo', 'owner'); await tap('todo', 'address'); await is([ANA, CH], 'address still to find'); await tap('todo', 'address');
  await tap('todo', 'photo'); const ph = await names(); ok(!ph.includes(S3) && !ph.includes(CH), 'photo still to find leaves out those with one: ' + JSON.stringify(ph)); await tap('todo', 'photo');
  await tap('added', '3m'); ok((await names()).length === 7, 'all were added in the last 3 months'); await tap('added', 'pick'); ok(await p.isVisible('[data-tfi="from"]'), 'Pick dates shows two dates');
  await p.fill('[data-tfi="from"]', H.day(-13)); await p.fill('[data-tfi="to"]', H.day(-1)); await T.wait(200); await is([ANA, E14, GUS, CH], 'between the dates (Ana by her buying)'); await tap('added', ''); ok(!(await p.isVisible('[data-tfi="from"]')), 'and hides them again');
  await tap('tags', 'Gym'); await is([ANA, BEN], 'a tag, of anyone on the lead'); await tap('tags', '');
  await p.fill('#ldHome', 'file st'); await T.wait(200); await is([BEN], 'interested in a home, by part of its street'); await p.fill('#ldHome', ''); await T.wait(150);
  await p.selectOption('[data-tfi="suburb"]', 'Mornington'); await T.wait(200); await is([ANA, E14, I8], 'a suburb: its places, and a buyer whose words name it'); await p.click('[data-tfclear]'); await T.wait(200); ok(!(await dot()) && (await p.inputValue('[data-tfi="suburb"]')) === '', 'Clear all empties the panel');

  // ── Arrange by, and the line that says so ──
  await tap('by', 'tasks'); ok(/1 task to do, 1 overdue/.test(await T.txt('li[data-lead="L4"] .lt-by')) && (await names())[0] === S3, 'most tasks outstanding, the overdue first'); await tap('by', 'touch'); ok(/Last in touch /.test(await T.txt('li[data-lead="L6"] .lt-by')) && /Not in touch yet/.test(await T.txt('li[data-lead="L4"] .lt-by')), 'last in touch');
  await tap('by', 'new'); ok((await names())[0] === E14 && /^Added /.test(await T.txt('li[data-lead="L3"] .lt-by')), 'date added, newest'); await tap('by', 'old'); ok((await names())[0] === I8, 'oldest'); await tap('by', 'suburb'); ok((await names())[0] === BEN || (await names())[0] === CH, 'suburb, a to z: ' + (await names())[0]);
  // ── Show: Closed and All ──
  await tap('show', 'closed'); await is(['5 Closed Close, Brighton', 'Dev Example'], 'closed, and now property files'); ok(/Closed .* · No reply/.test(await T.txt('li[data-lead="L9"]')) && /Now a property file/.test(await T.txt('li[data-lead="L10"]')) && await T.has('li[data-lead="L10"] a[data-plink="properties/R8"]'), 'each says which, and the property file keeps its button');
  await tap('show', 'all'); ok((await names()).length === 9, 'All shows both'); await p.click('#ldFp [data-tfdone]'); ok(await p.$eval('#ldFp', e => e.hidden), 'Done shuts the panel');

  // ── what stays on the phone ──
  await tap('src', 'letter'); await p.fill('#ldQ', 'brighton'); await T.go('leads', 1200); ok((await names()).length === 3 && (await p.inputValue('#ldQ')) === '' && await dot(), 'the choices are kept, the search words are not: ' + JSON.stringify(await names()));
  await p.evaluate(() => localStorage.setItem('mreLeadsView', '{"src":"nonsense","signs":7,"view":"list","by":')); await T.go('leads', 1200); ok((await names()).length === 7, 'a damaged choice starts as normal');
  // ── the List view: today's rows ──
  await tap('view', 'list'); ok(await T.has('#ldRows.ld-rows > li.ld-card[data-person="C1"] .ld-goals > li[data-lead="L2"]') && (await p.$$('#ldRows li.ld-card')).length === 7, 'the List view has a card a person with her goals inside'); await p.fill('#ldQ', 'mornington'); await T.wait(200); ok((await p.$$('#ldRows li.ld-card')).length === 3 && !(await T.has('li[data-lead="L1"]')), 'and is searched the same way'); await p.click('[data-tfclear]'); await T.wait(200); ok(await T.has('#ldRows.ld-rows'), 'Clear all keeps the view'); await tap('view', 'tiles');

  // ── Suggest sources ──
  ok(/2 leads have a note but no source/.test(await T.txt('#ldSug summary')), 'two leads have a note and no source'); await p.click('#ldSug summary');
  ok(await p.$$eval('#ldSug [data-sugon]', l => l.length === 2 && l.every(x => !x.checked)) && (await p.inputValue('[data-sug="L7"] select')) === 'letter' && (await p.inputValue('[data-sug="L8"] select')) === 'online', 'suggested from the note, nothing ticked');
  await p.click('#ldSugSave'); await T.wait(200); ok(/Tick the ones to save first/.test(await T.txt('#ldSug')) && !(await T.db()).leads.find(l => l.id === 'L7').source, 'Save with nothing ticked saves nothing');
  await p.check('#ldSugAll'); ok(await p.$$eval('#ldSug [data-sugon]', l => l.every(x => x.checked)) && (await T.txt('#ldSugSave')) === 'Save 2', 'Tick all'); await p.selectOption('[data-sug="L8"] select', 'other'); await p.uncheck('[data-sug="L7"] [data-sugon]'); await p.click('#ldSugSave'); await T.wait(1200);
  const d = await T.db(); ok(d.leads.find(l => l.id === 'L8').source === 'other' && d.leads.find(l => l.id === 'L8').came_from === 'Trade Me' && !d.leads.find(l => l.id === 'L7').source && /1 lead has a note/.test(await T.txt('#ldSug summary')), 'only the ticked one is saved, its note stays, and the card counts what is left');
  await T.ctx.close();

  // ── an older database: agent_leads as before 081 (no sources, no words to search) still shows its leads ──
  const O = await H.open(b, { width: 390, scheme: 'dark', errs, seed: () => { const s = H.seed(); s.leads.forEach(l => { delete l.source; delete l.signs; }); return s; } });
  await O.p.evaluate(() => { window.__old = 1; localStorage.setItem('mockNo101', '1'); }); await O.ctx.addInitScript(() => { const t = setInterval(() => { if (!window.supabase || window.supabase.__w) return; const c0 = window.supabase.createClient; window.supabase.__w = 1; clearInterval(t);
    window.supabase.createClient = (...a) => { const c = c0(...a), r0 = c.rpc.bind(c); c.rpc = async (n, x) => { const r = await r0(n, x); if (n === 'agent_leads' && Array.isArray(r.data)) r.data = r.data.map(l => { const o = Object.assign({}, l); ['source', 'signs', 'last_touch', 'tasks_open', 'tasks_overdue', 'task_ids', 'task_late_ids', 'tags', 'interests', 'person_card_doc_id', 'find'].forEach(k => delete o[k]); return o; }); return r; }; return c; }; }, 1); });
  await O.go('leads', 1500); ok((await O.p.$$('#ldRows > li.lt')).length === 7 && !(await O.has('#ldSug')) && !(await O.has('#ldSrc')), 'an older database: the tiles show, with no source row and nothing to suggest'); await O.p.fill('#ldQ', 'mornington'); await O.wait(200); ok((await O.p.$$('#ldRows > li.lt')).length === 3, 'and search works from the names and places');
  await O.ctx.close();
  // ── a laptop: more across ──
  const W = await H.open(b, { width: 1440, scheme: 'light', errs }); await W.go('leads', 1500);
  const ys = await W.p.$$eval('#ldRows > li', l => l.map(x => Math.round(x.getBoundingClientRect().y))); out.across = ys.filter(y => y === ys[0]).length; ok(out.across >= 4 && !(await W.side()), 'more across on a laptop: ' + out.across);
  await W.ctx.close(); await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
