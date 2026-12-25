// 777 is one person's number and another's street number, so two match it.
// 099 (review, 25 December 2026): People and Leads with 1,000 more of each. A key in the search box takes tiles out and puts them back; it never
// draws one again (each is the very same element), reads nothing, and the counts and order stay right. Tiles and List. The time each key takes is
// reported, not judged, except that it must be far under what drawing them all took (over a second a key on a slowed processor).
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {}, N = 1000;
const seed = () => { const s = H.seed(), FI = ['Ana', 'Ben', 'Cass', 'Dev', 'Eve'], LA = ['Sampleton', 'Inventor', 'Madeupson', 'Pretendly'], SUB = ['Mornington', 'Brighton', 'Mosgiel', 'Saint Clair'];
  for (let i = 0; i < N; i++) { const id = 'X' + i;
    s.crm_contacts.push(Object.assign({}, s.crm_contacts[0], { id, display_name: `${FI[i % 5]} ${LA[(i >> 2) % 4]} ${i}`, relationship: ['lead', 'contact', 'client'][i % 3], created_at: H.ago(i % 200 + 1) }));
    s.properties.push(Object.assign({}, s.properties[1], { id: 'XP' + i, address: `${i + 100} Manytile Street, ${SUB[i % 4]}, Dunedin` }));
    s.crm_property_links.push(Object.assign({}, s.crm_property_links[3], { id: 'XL' + i, contact_id: id, property_id: 'XP' + i }));
    s.leads.push(Object.assign({}, s.leads[0], { id: 'XQ' + i, contact_id: id, property_id: 'XP' + i, source: ['letter', 'event'][i % 2], created_at: H.ago(i % 200 + 1) })); s.lead_people.push({ id: 'XK' + i, lead_id: 'XQ' + i, contact_id: id, part: 'owner', connect_first: true, created_at: H.ago(9) }); }
  return s; };
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  for (const [name, page, box, list, view] of [['people', 'people', '#pPeopleQ', '#pPeopleList', ''], ['leads', 'leads', '#ldQ', '#ldRows', 'tiles'], ['leads list', 'leads', '#ldQ', '#ldRows', 'list']]) {
    const T = await H.open(b, { width: 390, scheme: 'light', errs, seed }), p = T.p; p.setDefaultTimeout(120000);
    if (view) await p.evaluate(v => localStorage.setItem('mreLeadsView', JSON.stringify({ view: v })), view);
    await T.go(page, 500); await p.waitForSelector(list + ' > li'); await T.wait(5000);
    const all = await p.$$eval(list + ' > li', l => l.length); ok(all >= N, `${name}: everyone is there: ${all}`);
    const r = await p.evaluate(async ([box, list]) => { const q = document.querySelector(box), ul = () => [...document.querySelectorAll(list + ' > li')], before = ul(); before.forEach((n, i) => { n.__was = i; }); const reads = []; const f0 = window.fetch; window.fetch = (...a) => { reads.push(String(a[0])); return f0(...a); };
      const ms = [], say = []; const type = async v => { q.value = v; const t = performance.now(); q.dispatchEvent(new Event('input', { bubbles: true })); document.body.offsetHeight; ms.push(Math.round(performance.now() - t)); await new Promise(r => setTimeout(r, 60)); const l = ul(); say.push([v, l.length, l.every(n => n.__was !== undefined), l.every((n, i) => !i || n.__was > l[i - 1].__was)]); };
      for (const v of ['m', 'ma', 'man', 'many', 'manyt', 'manyt 7', 'manyt 77', 'manyt 777', 'manyt 77', 'manyt', 'm', '']) await type(v); const zz = (q.value = 'zzzz', q.dispatchEvent(new Event('input', { bubbles: true })), ul().length); await type(''); window.fetch = f0; return { ms, say, zz, reads: reads.length }; }, [box, list]);
    out[name] = r.ms.join(' ') + ' ms'; const at = Object.fromEntries(r.say.map(x => [x[0], x[1]]));
    ok(at.manyt >= N && at['manyt 777'] === 2 && at['manyt 77'] >= 19 && at['manyt 77'] < 60 && at[''] === all && r.zz === 0, `${name}: the right ones: ${JSON.stringify(r.say)}`);
    ok(r.say.every(x => x[2]), `${name}: no tile is drawn again as he types: ` + JSON.stringify(r.say.filter(x => !x[2]))); ok(r.say.every(x => x[3]), `${name}: and their order holds`); ok(!r.reads, `${name}: nothing is read: ${r.reads}`);
    ok(Math.max(...r.ms) < 400, `${name}: each key is quick: ${out[name]}`);
    // a filter draws them afresh, with the search still on
    await p.fill(box, 'manyt 777'); await T.wait(200); ok(/^2 of \d+ \w+ match\./.test(await T.txt('.lt-said')), `${name}: counted: ` + await T.txt('.lt-said')); await p.click(page === 'people' ? '[data-tf="who"][data-v="client"]' : '[data-tf="tab"][data-v="buyer"]'); await T.wait(600); ok((await p.$$(list + ' > li')).length === (page === 'people' ? 1 : 0), `${name}: with a chip as well`);
    await p.click('[data-tfclear]'); await T.wait(900); ok((await p.$$(list + ' > li')).length === all && (await p.inputValue(box)) === '', `${name}: Clear all brings everyone back`);
    if (page === 'people') { await p.click('#pPeopleFilter'); const t0 = Date.now(); await p.fill('#pPeopleHome', '1 file'); await T.wait(700); ok((await p.$$(list + ' > li')).length === 2, 'a street typed in the panel, after a short pause: ' + (await p.$$(list + ' > li')).length); }
    await T.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
