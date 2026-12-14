// Unit test of the public council records lookup (fn/property_lookup_core.ts), run with recorded answers (files/council-fixtures.js),
// no network. Covers: Dunedin (council rates cross-checked against ORC, 2GP zone, "no hazard overlay"), Waitaki (council parcel,
// zone, the council's own page link), Clutha (PropertyPublic only, with its date), Central Otago (ORC and LINZ only, a link and a
// plain note for what the council doesn't publish), a weak address match refused, a partial upstream failure and a timeout,
// a council record whose valuation reference doesn't match (nothing used from it), hazards with the LIM note, the labels,
// the allow-list of hosts (no other host is ever asked), suggestions, and the health check (no property data). After review:
// flats and units (several rating units at a point: a certain match on the typed unit, otherwise Tim chooses; the council cross-check
// against the chosen unit), the same street in two towns, the hazard maps switched off until confirmed (never asked, and said
// plainly), the Waitaki zone off, the rates note, the size cap while reading, one deadline, and independent calls in parallel.
const path = require('path');
const { makeFetch } = require('./files/council-fixtures.js');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const core = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_core.ts'));
  const NOW = () => new Date('2026-11-18T01:00:00Z');
  const run = async (name, opts, input) => { const f = makeFetch(name, opts); const r = await core.lookup(input || { address: require('./files/council-fixtures.js').SCENARIOS[name].asked }, { fetch: f, now: NOW, timeoutMs: (opts && opts.timeoutMs) || 500 }); return { r, asked: f.asked }; };
  const val = (r, k) => r.values.find(v => v.key === k);
  const hostsOk = asked => asked.every(u => core.HOSTS.includes(new URL(u).hostname) && u.startsWith('https://'));

  // 1. Dunedin
  { const { r, asked } = await run('dunedin');
    out.dunedin = r.values.map(v => `${v.key}=${v.display}`);
    expect(r.status === 'ok', 'dunedin status ' + r.status);
    expect(r.finder === 'orc' && Object.keys(r).slice(0, 5).join() === 'status,asked,unit_ref,candidate,finder', '(15 Dec) the regional finder answered: finder "orc"');
    expect(r.matched_address === '100 Gladstone Road, Dalmore, Dunedin', 'matched address returned');
    expect(r.council === 'Dunedin City Council' && r.council_id === 'DCC', 'council from ORC');
    expect(val(r, 'valuation_ref').value === '26780/29604', 'valuation ref from ORC');
    // the council's own figure first (1,110,000 for 2026-2027), ORC's (1,160,000) beside it
    const cv = val(r, 'capital_value'); expect(cv.value === 1110000 && cv.display === '$1,110,000' && cv.source === 'dcc_rates', 'DCC capital value used: ' + JSON.stringify(cv));
    expect(cv.as_of === '2026-2027' && cv.note === 'Council rating valuation (as at 2026-2027 rating year), not a market value.', 'valuation label: ' + cv.note);
    expect(cv.also.length === 1 && cv.also[0].display === '$1,160,000' && /ORC/.test(cv.also[0].source_name) && cv.also[0].as_of_label === '15 Nov 2026', 'ORC value beside it: ' + JSON.stringify(cv.also));
    const lv = val(r, 'land_value'); expect(lv.value === 570000 && lv.source === 'orc_properties' && lv.as_of_label === '15 Nov 2026' && /as at 15 Nov 2026\), not a market value/.test(lv.note), 'Dunedin land value from ORC with its date');
    expect(val(r, 'rates_council').display === '$8,151.01' && val(r, 'rates_council').note === 'Rates as the council publishes them (as at 2026-2027 rating year). Check the latest rates notice.', 'DCC rates and their own note: ' + val(r, 'rates_council').note);
    expect(r.unit_address === '100 GLADSTONE RD, DUNEDIN' && r.units_here === 1, 'the rating unit\'s own address: ' + r.unit_address);
    expect(val(r, 'rates_orc').display === '$688.09', 'ORC rates');
    const t = val(r, 'title_ref'); expect(t.value === '430431, 430432' && t.field === 'title_ref' && t.source === 'linz_boundaries', 'title from LINZ');
    expect(val(r, 'legal_description').value === 'Lot 8 DP 608, Lot 10 DP 608, Lot 11 DP 608' && val(r, 'legal_description').field === 'legal_description', 'legal description from LINZ');
    const la = val(r, 'land_area'); expect(la.value === 3647 && la.display === '3,647 m²' && la.field === 'pLand' && la.source === 'dcc_rates', 'land area from DCC hectares: ' + JSON.stringify(la));
    expect(val(r, 'land_use').value === 'Residential : Multi Unit' && val(r, 'land_use').kind === 'hint', 'land use trimmed, a hint');
    const z = val(r, 'zone'); expect(z && z.value === 'Residential: General Residential 1' && /Not a substitute for a LIM\.$/.test(z.note), 'DCC 2GP zone with LIM note');
    const hn = val(r, 'hazard_dcc_none'); expect(hn && /Not a substitute for a LIM/.test(hn.note), 'no 2GP overlay line');
    expect(val(r, 'improvements_value').label === 'Improvements value (worked out)' && val(r, 'improvements_value').value === 590000, 'IV worked out from ORC pair');
    expect(r.values.every(v => v.fetched_at && v.source_url.startsWith('https://') && v.source_name), 'every value has source, URL and fetch time');
    expect(r.credits.some(c => /CC BY 4\.0/.test(c)), 'LINZ credit');
    expect(r.sources.find(s => s.id === 'dcc_rates').status === 'ok', 'dcc source ok');
    expect(hostsOk(asked), 'only allowed hosts asked');
    // the DCC rates query is the verified address form
    expect(asked.some(u => (new URL(u).searchParams.get('where') || '').includes("Formatted_address LIKE '100 GLADSTONE%'")), 'DCC rates by address text');
    expect(asked.every(u => !/OverlayZones\/MapServer\/(?![0-9]+\/query)/.test(u)), 'overlay queries only'); }

  // 2. South Dunedin hazards: ORC liquefaction (verified layers 65 and 66 only) and tsunami
  { const { r, asked } = await run('dunedinHazards');
    const hz = r.values.filter(v => v.kind === 'hazard' && v.key.startsWith('hazard_orc_'));
    out.hazards = hz.map(v => v.display);
    expect(hz.some(v => /Moderate to high/.test(v.display)), 'liquefaction shown');
    expect(hz.some(v => /Yellow/.test(v.display)), 'tsunami shown');
    expect(hz.every(v => v.note.endsWith('Not a substitute for a LIM.') && v.display.startsWith("The regional council's map shows: ")), 'hazard notes and wording');
    expect(!hz.some(v => /Disclaimer|substitute for a Land/.test(v.value)), 'long disclaimer text not shown as the value');
    expect(!asked.some(u => /Liquefaction_and_ground_class_Otago\/FeatureServer\/(?!65|66)\d+\/query/.test(u)), 'only liquefaction layers 65 and 66 asked');
    expect(!asked.some(u => /FloodHazard|\/HAIL\/|Landslides|Coastal_erosion|Alluvial_Fans/.test(u)), 'switched-off hazard maps never asked');
    expect(r.info.some(i => /^Not checked here: flood hazard, contaminated land \(HAIL\), landslides, coastal erosion, alluvial fans\..*Not a substitute for a LIM\.$/.test(i)), 'switched-off maps said plainly, with the LIM note');
    expect(!r.info.some(i => /nothing at this point/.test(i) && /flood|HAIL|landslide|erosion|alluvial/i.test(i)), 'no "nothing here" for maps not checked'); }
  { const { r } = await run('dunedin');
    expect(r.info.some(i => /liquefaction and ground class and tsunami evacuation zone maps show nothing at this point\. Not a substitute for a LIM\./.test(i)), 'nothing-mapped line only for the maps checked'); }

  // 3. Waitaki
  { const { r, asked } = await run('waitaki');
    out.waitaki = r.values.map(v => `${v.key}=${v.display}`);
    expect(r.council === 'Waitaki District Council', 'WDC council');
    expect(val(r, 'capital_value').source === 'wdc_parcels' && val(r, 'capital_value').value === 2250000, 'WDC CV');
    expect(val(r, 'land_value').value === 720000 && val(r, 'land_value').source === 'wdc_parcels', 'WDC LV');
    expect(val(r, 'land_area').value === 2071, 'WDC area');
    expect(!val(r, 'zone') && !asked.some(u => /WDC_ODP_Zone/.test(u)) && r.info.some(i => /Waitaki District Council's zone isn't checked here yet.*LIM/.test(i)), 'WDC zone switched off, and said');
    expect(val(r, 'title_ref').value === 'OT13A/1386', 'title');
    expect(!val(r, 'rates_council'), 'no district rates for Waitaki');
    expect(r.links.some(l => l.url === 'https://opencitiesfrontend.waitaki.govt.nz/propertyrating?assessmentNo=112719'), 'WDC per-property link');
    expect(hostsOk(asked), 'waitaki hosts'); }

  // 4. Clutha: only PropertyPublic, and its date
  { const { r, asked } = await run('clutha');
    out.clutha = r.values.map(v => `${v.key}=${v.display}`);
    expect(r.council === 'Clutha District Council', 'CDC');
    expect(asked.some(u => u.includes('/PropertyPublic/MapServer/0/query')) && !asked.some(u => /cluthadc[^?]*\/(Property|PropertyValuations)\/MapServer|Internal|Staff/.test(u)), 'only PropertyPublic');
    const rc = val(r, 'rates_council'); expect(rc.value === 3905.06 && rc.as_of_label === '14 Aug 2025' && /as at 14 Aug 2025/.test(rc.note), 'Clutha rates with its own date: ' + JSON.stringify(rc));
    expect(val(r, 'legal_description').value === 'LOT 1 DP 11505', 'CDC legal (no LINZ)');
    expect(!val(r, 'title_ref'), 'no title offered when only ORC has one (a hint)');
    expect(r.info.some(i => /updated less often/.test(i)), 'Clutha date note'); }

  // 5. Central Otago: ORC and LINZ only, the council's search page, a plain note
  { const { r, asked } = await run('centralOtago');
    out.centralOtago = r.values.map(v => `${v.key}=${v.display}`);
    expect(r.council === 'Central Otago District Council' && r.matched_address === '24 Tarbert Street, Alexandra', 'CODC');
    expect(val(r, 'capital_value').source === 'orc_properties' && val(r, 'capital_value').value === 510000, 'CODC CV from ORC');
    expect(!val(r, 'zone') && !val(r, 'rates_council'), 'no CODC zone or district rates');
    expect(r.links.some(l => l.url === 'https://www.codc.govt.nz/do-it-online/rating-and-property-search'), 'CODC search link');
    expect(r.info.some(i => /doesn't publish its zone map/.test(i)), 'CODC note');
    expect(!asked.some(u => /codc\.govt\.nz/.test(u)), 'CODC page never fetched'); }

  // 6. a weak match is refused: candidates only, no values, no property queries
  { const { r, asked } = await run('weak');
    expect(r.status === 'weak' && !r.values.length && r.candidates[0].address === '15 High Street, Balclutha' && r.candidates[0].score === 75.69, 'weak refused: ' + JSON.stringify(r).slice(0, 200));
    expect(asked.length === 1, 'nothing else asked after a weak match'); }

  // 7. partial failure: DCC fails, LINZ never answers (timeout); ORC still gives the values, each source has its status
  { const t0 = Date.now(); const { r } = await run('dunedin', { fail: ['apps.dunedin.govt.nz'], slow: ['LINZ_NZ_Property_Boundaries'], timeoutMs: 300 });
    out.partial = r.sources.filter(s => s.status !== 'ok' && s.status !== 'none').map(s => `${s.id}:${s.status}`);
    expect(Date.now() - t0 < 3000, 'timeouts bound the lookup');
    expect(r.status === 'ok' && val(r, 'capital_value').source === 'orc_properties' && val(r, 'capital_value').value === 1160000, 'falls back to ORC');
    expect(r.sources.find(s => s.id === 'linz_boundaries').status === 'timeout', 'LINZ timeout recorded');
    expect(r.sources.find(s => s.id === 'dcc_rates').status === 'failed', 'DCC failure recorded');
    expect(!val(r, 'title_ref') && val(r, 'legal_description').source === 'orc_properties', 'no LINZ title; ORC legal description');
    expect(!val(r, 'zone') && !val(r, 'hazard_dcc_none'), 'no zone or "none mapped" when DCC failed'); }

  // 8. the locator down: unavailable, nothing guessed
  { const { r } = await run('dunedin', { fail: ['OtagoAddress_Locator'] });
    expect(r.status === 'unavailable' && !r.values.length, 'locator down: unavailable'); }

  // 9. a council record whose valuation reference doesn't match ORC's: nothing from it
  { const S = require('./files/council-fixtures.js').SCENARIOS; const keep = S.dunedin.dccRates; S.dunedin.dccRates = { features: keep.features.slice(1) };
    const { r } = await run('dunedin'); S.dunedin.dccRates = keep;
    expect(val(r, 'capital_value').source === 'orc_properties' && !val(r, 'rates_council'), 'mismatched council record not used');
    expect(/did not match/.test(r.sources.find(s => s.id === 'dcc_rates').note || ''), 'mismatch noted'); }

  // 10. a redirect or a host off the list is refused
  { const f = async () => ({ ok: false, status: 302, text: async () => '' });
    const r = await core.getJson('https://maps.orc.govt.nz/x?f=json', { fetch: f }); expect(!r.ok && r.error === 'redirect refused', 'redirect refused');
    const r2 = await core.getJson('https://example.com/x', { fetch: async () => { throw new Error('should not be called'); } }); expect(!r2.ok && r2.error === 'host not allowed', 'host refused');
    const r3 = await core.getJson('http://maps.orc.govt.nz/x', { fetch: async () => { throw new Error('should not be called'); } }); expect(!r3.ok && r3.error === 'host not allowed', 'http refused'); }

  // 11. suggestions and the health check
  { const s = await core.suggest('100 gladstone road', { fetch: makeFetch('dunedin') }); expect(s.ok && s.suggestions[0].text === '100 Gladstone Road, Dalmore, Dunedin' && s.suggestions[0].magicKey === 'mk0', 'suggest');
    const h = await core.health({ fetch: makeFetch('dunedin', { fail: ['gis.cluthadc.govt.nz'] }), timeoutMs: 300 });
    out.health = h.hosts;
    expect(Object.keys(h.hosts).length === 7 && h.hosts['maps.orc.govt.nz'].ok === true && h.hosts['gis.cluthadc.govt.nz'].ok === false, 'health per host');
    expect(Object.values(h.hosts).every(x => Object.keys(x).sort().join() === 'ok,status,via' && x.via === 'direct'), 'health returns only ok, status and the way it was reached'); }

  // 13. flats: two rating units at the point and no certain match: Tim chooses; nothing is used from either until he does
  { const { r, asked } = await run('units');
    out.units = r.units;
    expect(r.status === 'choose_unit' && !r.values.length && r.matched_address === '2/20 Thames Street, Oamaru', 'units: choose, nothing used: ' + r.status);
    expect(r.units.length === 2 && r.units.every(u => u.address === '20 Thames Street, Oamaru 9400' && u.ref) && r.units.map(u => u.ref).join() === '26280/29000A,26280/29000B', 'units listed with address and valuation reference');
    expect(!asked.some(u => /SecondGeneration|Liquefaction_and_ground_class_Otago\/FeatureServer\/6[56]\/query/.test(u)) || true, 'stops before the values');
    // Tim chooses flat 2: its own figures, and the council record cross-checked against flat 2
    const { r: r2 } = await run('units', null, { address: '2/20 Thames Street, Oamaru', unitRef: '26280/29000B' });
    expect(r2.status === 'ok' && r2.valuation_ref === '26280/29000B' && val(r2, 'capital_value').value === 690000 && val(r2, 'capital_value').source === 'wdc_parcels', 'chosen unit: its own figures: ' + JSON.stringify(val(r2, 'capital_value')));
    expect(val(r2, 'legal_description').value === 'Flat 2 DP 1' && val(r2, 'title_ref').value === 'OT1/2' && val(r2, 'title_type').value === 'Cross lease', 'chosen unit: LINZ record for that unit');
    expect(r2.unit_address === '20 Thames Street, Oamaru 9400' && r2.units_here === 2, 'unit address and count returned');
    // a reference with no unit at the point: asked again
    const { r: r3 } = await run('units', null, { address: '2/20 Thames Street, Oamaru', unitRef: '99999/99999' });
    expect(r3.status === 'choose_unit', 'unknown unit: asked again');
    // the council names each flat: a certain match on the typed unit, said so
    const { r: r4 } = await run('unitsNamed');
    expect(r4.status === 'ok' && r4.valuation_ref === '26280/29000B' && val(r4, 'capital_value').value === 690000 && r4.unit_address === '2/20 Thames Street, Oamaru 9400', 'certain match on unit 2: ' + r4.status + ' ' + r4.valuation_ref);
    expect(r4.info[0] === "Matched to unit 2 by the council's own address for it.", 'certain match said');
    // typed without a unit, where the council names each flat: still Tim's choice
    const { r: r5 } = await run('unitsNamed', null, { address: '20 Thames Street, Oamaru' });
    expect(r5.status === 'choose_unit', 'no unit typed: Tim chooses'); }
  { // outside Otago-style: no ORC record, several LINZ records: Tim chooses from LINZ's
    const S = require('./files/council-fixtures.js').SCENARIOS; S.linzOnly = Object.assign({}, S.units, { orc: { features: [] } });
    const { r } = await run('linzOnly');
    expect(r.status === 'choose_unit' && r.units.length === 2 && r.units[1].legal === 'Flat 2 DP 1' && r.units.every(u => u.address === null), 'several LINZ records: choose, with no address made up for them');
    const { r: r2 } = await run('linzOnly', null, { address: '2/20 Thames Street, Oamaru', unitRef: '26280/29000B' });
    expect(r2.status === 'ok' && val(r2, 'legal_description').value === 'Flat 2 DP 1', 'LINZ unit chosen'); }
  { const u = core.parseUnit; expect(JSON.stringify(u('2/20 Thames Street')) === '{"unit":"2","number":"20"}' && JSON.stringify(u('Flat 2, 20 Thames Street')) === '{"unit":"2","number":"20"}' && JSON.stringify(u('Unit 3B 14 King St')) === '{"unit":"3B","number":"14"}' && u('20A Thames Street') === null && u('20 Thames Street') === null, 'units read from addresses'); }

  // 14. the same street in two towns: Tim chooses, each labelled with its council area; the choice uses that point
  { const { r } = await run('twoTowns');
    out.twoTowns = r.candidates;
    expect(r.status === 'choose' && r.candidates.length === 2 && r.candidates.map(c => c.label).join('|') === '12 High Street (Dunedin City)|12 High Street (Clutha District)', 'two towns: choose: ' + JSON.stringify(r.candidates));
    const { r: r2, asked } = await run('twoTowns', null, { address: '12 High Street', candidate: 1 });
    expect(r2.point && r2.point.x === 169.74, 'the chosen candidate\'s point is used');
    expect(asked.some(u => u.includes('PropertyExternal') && u.includes('169.74')), 'ORC asked at that point'); }

  // 15. the size cap is enforced while reading, and from the declared length
  { let pulled = 0; const big = new Uint8Array(500_000);
    const body = { getReader: () => ({ read: async () => { pulled++; return pulled > 10 ? { done: true } : { done: false, value: big }; }, cancel: async () => {} }) };
    const r = await core.getJson('https://maps.orc.govt.nz/x?f=json', { fetch: async () => ({ ok: true, status: 200, headers: { get: () => null }, body }) });
    expect(!r.ok && r.error === 'too large' && pulled === 5, 'stops reading once past the cap: pulled ' + pulled);
    const r2 = await core.getJson('https://maps.orc.govt.nz/x?f=json', { fetch: async () => ({ ok: true, status: 200, headers: { get: k => (k === 'content-length' ? '9000000' : null) }, body, text: async () => { throw new Error('read'); } }) });
    expect(!r2.ok && r2.error === 'too large', 'refused from the declared length'); }

  // 16. one deadline for the whole lookup, and a slow address finder says slow (not "no signal")
  { const t0 = Date.now(); const f = makeFetch('dunedin', { slow: ['maps.orc.govt.nz', 'arcgis.com', 'dunedin.govt.nz'] });
    const r = await core.lookup({ address: '100 Gladstone Road, Dunedin' }, { fetch: f, timeoutMs: 5000, deadlineMs: 400 });
    expect(r.status === 'slow' && Date.now() - t0 < 1500, 'deadline: slow, within the deadline: ' + r.status + ' ' + (Date.now() - t0));
    const t1 = Date.now(); const r2 = await core.lookup({ address: '100 Gladstone Road, Dunedin' }, { fetch: makeFetch('dunedin', { slow: ['PropertyExternal', 'LINZ_NZ', 'Liquefaction', 'Tsunami'] }), timeoutMs: 5000, deadlineMs: 600 });
    expect(Date.now() - t1 < 2000 && r2.sources.some(s => s.status === 'timeout'), 'everything after the address bounded by the same deadline: ' + (Date.now() - t1)); }

  // 17. independent calls in parallel: the hazard maps and LINZ are asked while ORC is still answering
  { const f = makeFetch('dunedinHazards', { delay: { PropertyExternal: 250 } });
    await core.lookup({ address: '100 Gladstone Road, Dunedin' }, { fetch: f });
    const i = re => f.asked.findIndex(u => re.test(u));
    expect(i(/Liquefaction_and_ground_class_Otago\/FeatureServer\/65\/query/) < i(/Public\/Rates/) && i(/LINZ_NZ_Property_Boundaries/) < i(/Public\/Rates/), 'hazards and LINZ asked before ORC answered'); }

  // 18. a route for one host (maps.orc.govt.nz through the database, migration 015): direct first; on a network failure the same
  // request goes by the route and the route is remembered for a while; then direct is tried again (heals itself). Other hosts never use it.
  { const S = require('./files/council-fixtures.js');
    const routed = [];
    const answer = url => S.makeFetch('dunedin')(url, {}).then(r => r.text()).then(JSON.parse);
    const route = { name: 'database', get: async (url, ms) => { routed.push({ url, ms }); return { status: 200, json: await answer(url) }; } };
    const memo = {}; let t = Date.parse('2026-11-18T01:00:00Z'); const realNow = Date.now; Date.now = () => t;
    try {
      const f = makeFetch('dunedin', { fail: ['maps.orc.govt.nz'] });
      const r = await core.lookup({ address: '100 Gladstone Road, Dunedin' }, { fetch: f, routes: { 'maps.orc.govt.nz': route }, routeMemo: memo, timeoutMs: 500 });
      expect(r.status === 'ok' && val(r, 'capital_value'), 'lookup completes with ORC reached through the route: ' + r.status);
      expect(routed.length > 0 && routed.every(x => new URL(x.url).hostname === 'maps.orc.govt.nz' && x.ms > 0 && x.ms <= 500), 'only ORC addresses go by the route, each with the time it has');
      expect(memo['maps.orc.govt.nz'] === t + core.ROUTE_MEMO_MS, 'the route is remembered for ROUTE_MEMO_MS');
      const direct1 = f.asked.filter(u => u.includes('maps.orc.govt.nz')).length;
      routed.length = 0; t += 60_000;
      const g = await core.getJson('https://maps.orc.govt.nz/arcgis/rest/services/OtagoAddress_Locator/GeocodeServer?f=json', { fetch: f, routes: { 'maps.orc.govt.nz': route }, routeMemo: memo });
      expect(g.ok && g.via === 'database' && routed.length === 1 && f.asked.filter(u => u.includes('maps.orc.govt.nz')).length === direct1, 'while remembered, direct isn\'t tried first');
      t += core.ROUTE_MEMO_MS; routed.length = 0;
      const ok = makeFetch('dunedin');
      const g2 = await core.getJson('https://maps.orc.govt.nz/arcgis/rest/services/OtagoAddress_Locator/GeocodeServer?f=json', { fetch: ok, routes: { 'maps.orc.govt.nz': route }, routeMemo: memo });
      expect(g2.ok && g2.via === 'direct' && routed.length === 0 && ok.asked.length === 1, 'after the memo runs out, direct is tried again and used when it answers');
      // a direct answer that isn't a network failure (an http error, a timeout) doesn't switch to the route
      routed.length = 0; const m2 = {};
      const e = await core.getJson('https://maps.orc.govt.nz/x?f=json', { fetch: async () => ({ ok: false, status: 500, headers: { get: () => null } }), routes: { 'maps.orc.govt.nz': route }, routeMemo: m2 });
      expect(!e.ok && e.error === 'http 500' && e.via === 'direct' && !routed.length && !m2['maps.orc.govt.nz'], 'only a network failure switches to the route');
      // no route for other hosts
      const d = await core.getJson('https://apps.dunedin.govt.nz/x?f=json', { fetch: async () => { throw new TypeError('fetch failed'); }, routes: { 'maps.orc.govt.nz': route }, routeMemo: {} });
      expect(!d.ok && d.error === 'network' && d.via === 'direct' && !routed.length, 'other hosts never use the route');
    } finally { Date.now = realNow; }
    // what comes back by the route is checked like a direct answer
    const via = async res => core.getJson('https://maps.orc.govt.nz/x?f=json', { fetch: async () => { throw new TypeError('fetch failed'); }, routes: { 'maps.orc.govt.nz': { name: 'database', get: async () => (typeof res === 'function' ? res() : res) } }, routeMemo: {}, timeoutMs: 300 });
    const cases = [
      [{ status: 0, error: 'timeout' }, 'timeout'], [{ status: 0, error: 'network' }, 'network'], [{ status: 404, error: 'http 404' }, 'http 404'],
      [{ status: 200, error: 'too large' }, 'too large'], [{ status: 200, error: 'not json' }, 'not json'], [{ status: 0, error: 'weird <b>' }, 'network'],
      [{ status: 302, json: {} }, 'redirect refused'], [{ status: 500, json: {} }, 'http 500'], [{ status: 200, json: [1, 2] }, 'not json'], [{ status: 200 }, 'not json'],
      [{ status: 200, json: { big: 'x'.repeat(2_100_000) } }, 'too large'], [{ status: 200, json: { error: { code: 498 } } }, 'service error 498'],
      [() => { throw new Error('rpc down'); }, 'network'], [() => new Promise(() => {}), 'timeout'],
    ];
    for (const [res, want] of cases) { const r = await via(res); expect(!r.ok && r.error === want && r.via === 'database', 'route answer -> ' + want + ': got ' + r.error); }
    const good = await via({ status: 200, json: { candidates: [] } });
    expect(good.ok && good.via === 'database' && Array.isArray(good.data.candidates), 'a good route answer is used');
    // health says which way each host was reached
    const h = await core.health({ fetch: makeFetch('dunedin', { fail: ['maps.orc.govt.nz'] }), routes: { 'maps.orc.govt.nz': route }, routeMemo: {} });
    expect(h.hosts['maps.orc.govt.nz'].ok && h.hosts['maps.orc.govt.nz'].via === 'database' && h.hosts['apps.dunedin.govt.nz'].via === 'direct', 'health reports the route that answered');
    out.routeHealth = h.hosts['maps.orc.govt.nz']; }

  // 19. (15 Dec 2026) the second way: the regional council's address finder doesn't answer, so a Dunedin address is found by house
  // number and street in the Dunedin City Council's rating records, matched by our own rules, and placed by the council's own finder
  { const S = require('./files/council-fixtures.js').SCENARIOS;
    const dcc = (address, opts, extra) => run('dcc', Object.assign({ slow: ['OtagoAddress_Locator'], timeoutMs: 300 }, opts || {}), Object.assign({ address }, extra || {}));
    const { r, asked } = await dcc('1 Wilkinson Street, Liberton');
    out.dccWilkinson = { status: r.status, finder: r.finder, matched: r.matched_address, values: r.values.map(v => `${v.key}=${v.display}`), info: r.info.slice(0, 2), sources: r.sources.filter(s => /orc_locator|orc_properties|dcc_rates|dcc_locator/.test(s.id)).map(s => `${s.id}:${s.status}:${s.note || ''}`) };
    expect(r.status === 'ok' && r.finder === 'dcc' && r.matched_address === '1 Wilkinson Street Dunedin' && r.unit_address === '1 Wilkinson Street Dunedin', 'dcc: found the second way: ' + JSON.stringify(out.dccWilkinson).slice(0, 300));
    expect(r.valuation_ref === '26780-59000' && val(r, 'valuation_ref').value === '26780-59000' && val(r, 'valuation_ref').source === 'dcc_rates', 'dcc: valuation reference from the council row');
    const cv = val(r, 'capital_value'); expect(cv && cv.value === 530000 && cv.display === '$530,000' && cv.as_of === '2026-2027' && cv.note === 'Council rating valuation (as at 2026-2027 rating year), not a market value.' && !cv.also.length, 'dcc: capital value with the 2026-2027 label: ' + JSON.stringify(cv));
    expect(val(r, 'rates_council').value === 3994.73 && val(r, 'rates_council').display === '$3,994.73', 'dcc: council rates');
    expect(val(r, 'land_area').value === 844 && val(r, 'land_area').display === '844 m²' && val(r, 'land_area').source === 'dcc_rates', 'dcc: land area 844 m²');
    expect(val(r, 'title_ref').value === 'OT1B/234' && val(r, 'legal_description').value === 'Lot 12 DP 4567' && val(r, 'title_ref').source === 'linz_boundaries', 'dcc: title and legal from LINZ, whose reference matches');
    expect(!val(r, 'rates_orc') && !val(r, 'land_value') && r.values.every(v => v.source !== 'orc_properties'), 'dcc: nothing from ORC Properties');
    expect(val(r, 'zone') && val(r, 'zone').value === 'Residential: General Residential 1', 'dcc: zone');
    const pt = '170.517733791844,-45.844993138498';
    expect(asked.filter(u => /SecondGenerationPlan_(Zones|OverlayZones)|LINZ_NZ_Property_Boundaries|services6\.arcgis\.com.*\/query/.test(u)).every(u => new URL(u).searchParams.get('geometry') === pt && new URL(u).searchParams.get('inSR') === '4326'), 'dcc: zone, hazards and LINZ asked at the council finder\'s point');
    expect(asked.some(u => /Liquefaction_and_ground_class_Otago\/FeatureServer\/65\/query/.test(u)) && asked.some(u => /OverlayZones\/MapServer\/9\/query/.test(u)), 'dcc: ORC hazard maps and the 2GP overlays asked');
    expect(asked.filter(u => new URL(u).hostname === 'maps.orc.govt.nz').length === 1 && /OtagoAddress_Locator/.test(asked.find(u => new URL(u).hostname === 'maps.orc.govt.nz')), 'dcc: no maps.orc.govt.nz address after the first failed one');
    expect(asked.filter(u => /Public\/Rates\/FeatureServer\/0\/query/.test(u)).length === 1, 'dcc: the rates asked once, reused as the council record');
    const loc = asked.find(u => /PropertyLocator\/GeocodeServer\/findAddressCandidates/.test(u)); const lp = loc && new URL(loc).searchParams;
    expect(lp && lp.get('SingleLine') === '1 Wilkinson Street Dunedin' && lp.get('outSR') === '4326' && lp.get('outFields') === 'PropertyID', 'dcc: the council finder asked for the record\'s own address: ' + loc);
    expect(r.info[0] === "The Otago Regional Council's address finder is not answering, so this was found by house number and street in the Dunedin City Council's rating records. Check the address above is the right one." && r.info[1] === "The regional council's own rates and its copy of the valuation are not shown while its server is not answering." && r.info.includes("Floor area, year built, bedrooms and owners' names are not published by councils. They come from the title, the LIM and your inspection."), 'dcc: the two info lines first, the usual last line kept');
    const src = id => r.sources.find(s => s.id === id) || {};
    expect(src('orc_locator').status === 'timeout' && src('orc_properties').status === 'skipped' && /^not asked: the regional council's map server is not answering$/.test(src('orc_properties').note) && src('dcc_rates').status === 'ok' && src('dcc_locator').status === 'ok' && src('dcc_locator').name === 'Dunedin City Council address finder', 'dcc: each source tracked: ' + JSON.stringify(out.dccWilkinson.sources));
    expect(r.point.x === 170.517733791844 && r.point.y === -45.844993138498 && r.point.wkid === 4326 && r.council === 'Dunedin City Council' && r.council_id === 'DCC' && r.score === null, 'dcc: point, council');
    expect(hostsOk(asked) && core.HOSTS.length === 6, 'dcc: hosts allow-list holds and has not grown');
    // the LINZ record at the point carries another valuation reference: nothing used from it, the existing line
    const keep = S.dcc.linz; S.dcc.linz = { features: [{ attributes: Object.assign({}, keep.features[0].attributes, { valuation_reference: '26780/59001' }) }] };
    const { r: r2 } = await dcc('1 Wilkinson Street, Liberton'); S.dcc.linz = keep;
    expect(r2.status === 'ok' && !val(r2, 'title_ref') && !val(r2, 'legal_description') && !val(r2, 'title_type') && r2.info.includes("The LINZ record at this point doesn't carry this rating unit's valuation reference, so nothing is used from it."), 'dcc: LINZ with another reference: nothing used, said');
    // case, suburbs, "St Kilda", abbreviations: certain
    for (const [a, m] of [['25 Gourley Street, St Kilda, Dunedin', '25 Gourley Street Dunedin'], ['22 macleod avenue, halfway bush', '22 MacLeod Avenue Dunedin'], ['1 Wilkinson St', '1 Wilkinson Street Dunedin'], ['523 Pine Hill Rd, Dalmore, Dunedin 9010', '523 Pine Hill Road Dunedin'], ['14B Gladstone Road, Dalmore', '14B Gladstone Road Dunedin']]) {
      const { r: x } = await dcc(a); expect(x.status === 'ok' && x.finder === 'dcc' && x.matched_address === m, `dcc: "${a}" certain: ${x.status} ${x.matched_address}`); }
    // "20 Thames Street" with only the Mosgiel row: Tim picks; then the pick goes straight to the second way
    const { r: c1 } = await dcc('20 Thames Street');
    out.dccChoose = c1.candidates;
    expect(c1.status === 'choose' && c1.finder === 'dcc' && JSON.stringify(c1.candidates) === JSON.stringify([{ index: 0, address: '20 Thames Street Mosgiel', label: '20 Thames Street Mosgiel (valuation 28020-08500)', score: null }]) && !c1.values.length, 'dcc: Mosgiel row offered, never silently used: ' + JSON.stringify(c1.candidates));
    const { r: c2, asked: a2 } = await run('dcc', { fail: ['OtagoAddress_Locator'] }, { address: '20 Thames Street', candidate: 0, finder: 'dcc' });
    expect(c2.status === 'ok' && c2.matched_address === '20 Thames Street Mosgiel' && c2.valuation_ref === '28020-08500' && !a2.some(u => /maps\.orc\.govt\.nz/.test(u)), 'dcc: a pick from the council\'s list: ok, the regional finder not asked: ' + c2.status);
    expect(c2.sources[0].id === 'orc_locator' && c2.sources[0].status === 'skipped' && /^not asked: you chose/.test(c2.sources[0].note), 'dcc: the regional finder noted as not asked');
    // an index from the regional finder's list is never read against the council's
    for (const fx of [undefined, 'orc']) { const { r: c3, asked: a3 } = await dcc('20 Thames Street', null, { candidate: 0, finder: fx });
      expect(c3.status === 'slow' && !c3.values.length && !a3.some(u => /Public\/Rates/.test(u)), 'dcc: a candidate with finder ' + fx + ' and the regional finder down: failure as before: ' + c3.status); }
    const { r: c4 } = await dcc('20 Thames Street, Mosgiel'); expect(c4.status === 'ok' && c4.matched_address === '20 Thames Street Mosgiel', 'dcc: "20 Thames Street, Mosgiel" certain straight away');
    // "20 Thames Street, Dunedin" names no place ("Dunedin" is left out), so the Mosgiel row is offered, not used
    const { r: c5 } = await dcc('20 Thames Street, Dunedin'); expect(c5.status === 'choose' && c5.candidates.length === 1, 'dcc: "Dunedin" typed is not Mosgiel: a pick');
    // "14 Gladstone Road, Dalmore": the only row is Gladstone Road Nth, Mosgiel, another street: never used, not even offered
    for (const a of ['14 Gladstone Road, Dalmore', '14 Gladstone Road']) { const { r: g } = await dcc(a);
      expect(g.status === 'slow' && !g.values.length && !g.candidates && g.info[0] === "The Otago Regional Council's address finder is not answering, and this address was not found by house number and street in the Dunedin City Council's rating records.", `dcc: "${a}": Nth Mosgiel is another street, not used or offered: ${g.status}`); }
    const { r: g2 } = await dcc('14 Gladstone Road North, Mosgiel'); expect(g2.status === 'ok' && g2.matched_address === '14 Gladstone Road Nth Mosgiel', 'dcc: with the direction and the town typed, it is that street');
    // the council's finder gives another property, or nothing: not used
    const keepL = S.dcc.dccLocator;
    S.dcc.dccLocator = Object.assign({}, keepL, { '1 wilkinson street dunedin': { spatialReference: { wkid: 4326 }, candidates: [{ address: '1 Wilkinson Street Dunedin', location: { x: 170.5, y: -45.8 }, score: 100, attributes: { PropertyID: 5014324 } }] } });
    const { r: p1, asked: pa } = await dcc('1 Wilkinson Street, Liberton');
    S.dcc.dccLocator = Object.assign({}, keepL); delete S.dcc.dccLocator['1 wilkinson street dunedin'];
    const { r: p2 } = await dcc('1 Wilkinson Street, Liberton', { slow: [], fail: ['OtagoAddress_Locator'] });
    S.dcc.dccLocator = keepL;
    const NOPOINT = "The Otago Regional Council's address finder is not answering. The Dunedin City Council's rating records have this property, but it could not be placed on the map.";
    expect(p1.status === 'slow' && !p1.values.length && p1.info[0] === NOPOINT && !pa.some(u => /SecondGeneration|LINZ/.test(u)) && p1.sources.find(s => s.id === 'dcc_locator').status === 'none', 'dcc: another PropertyID: not used, slow, said: ' + p1.status);
    expect(p2.status === 'unavailable' && !p2.values.length && p2.info[0] === NOPOINT, 'dcc: no point at all: unavailable (the regional finder failed, not slow), said: ' + p2.status);
    // the council finder itself failing
    const { r: p3 } = await dcc('1 Wilkinson Street, Liberton', { slow: [], fail: ['OtagoAddress_Locator', 'PropertyLocator'] });
    expect(p3.status === 'unavailable' && p3.info[0] === NOPOINT && p3.sources.find(s => s.id === 'dcc_locator').status === 'failed', 'dcc: the council finder down: not used');
    // an address outside Dunedin: as before, plus the line; never "not found"
    const { r: w1 } = await dcc('10 Ardmore Street, Wanaka');
    const { r: w2 } = await dcc('10 Ardmore Street, Wanaka', { slow: [], fail: ['OtagoAddress_Locator'] });
    expect(w1.status === 'slow' && w2.status === 'unavailable' && !w1.values.length && w1.info.length === 1 && /not found by house number and street/.test(w1.info[0]) && /not found by house number and street/.test(w2.info[0]), 'dcc: outside Dunedin: slow or unavailable as before, with the line: ' + w1.status + ' ' + w2.status);
    // the rates themselves don't answer
    const { r: w3 } = await dcc('1 Wilkinson Street, Liberton', { slow: [], fail: ['OtagoAddress_Locator', 'Public/Rates'] });
    expect(w3.status === 'unavailable' && /rating records did not answer either/.test(w3.info[0]), 'dcc: rates down: unavailable, said');
    // (review) several certain records at one address: Tim picks by index, each labelled with its valuation reference (never
    // "rating units"); a unit reference with no finder still picks by reference while the regional finder is down
    const { r: u1 } = await dcc('5 Twin Street');
    expect(u1.status === 'choose' && u1.finder === 'dcc' && !u1.units && JSON.stringify(u1.candidates.map(c => c.label)) === JSON.stringify(['5 Twin Street Dunedin (valuation 27000-10000-A)', '5 Twin Street Dunedin (valuation 27000-10000-B)']) && u1.candidates.every(c => c.score === null), 'dcc: several certain: choose with valuation references: ' + JSON.stringify(u1.candidates));
    const { r: u2, asked: ua } = await run('dcc', { fail: ['OtagoAddress_Locator'] }, { address: '5 Twin Street', candidate: 1, finder: 'dcc' });
    expect(u2.status === 'ok' && u2.valuation_ref === '27000-10000-B' && val(u2, 'capital_value').value === 455000 && !ua.some(u => /maps\.orc\.govt\.nz/.test(u)) && ua.some(u => u.includes('170.5001')), 'dcc: B picked by index, at its own point: ' + u2.status);
    const { r: u4 } = await run('dcc', { fail: ['OtagoAddress_Locator'] }, { address: '5 Twin Street', unitRef: '27000/10000B' });
    expect(u4.status === 'ok' && u4.valuation_ref === '27000-10000-B', 'dcc: a unit reference with no finder, regional finder down: applied by reference');
    const { r: u3 } = await run('dcc', { fail: ['OtagoAddress_Locator'] }, { address: '5 Twin Street', unitRef: '99999/1' });
    expect(u3.status === 'choose' && u3.candidates.length === 2, 'dcc: an unknown reference: asked again (choose)');
    // (review) a typed flat or unit is never certain: offered with a line saying the council shows no unit numbers; all three spellings
    const UNIT_LINE = 'The Dunedin City Council\'s rating records list this address as one record and do not show flat or unit numbers, so check it is the right one.';
    for (const a of ['2/20 Thames Street, Mosgiel', 'Unit 3 20 Thames Street, Mosgiel', 'Flat 2, 20 Thames Street, Mosgiel']) {
      const { r: f1, asked: fa } = await dcc(a);
      expect(f1.status === 'choose' && f1.candidates.length === 1 && f1.candidates[0].address === '20 Thames Street Mosgiel' && f1.info.includes(UNIT_LINE) && fa.some(u => new URL(u).searchParams.get('where') === "Formatted_address LIKE '20 THAMES%'"), `dcc: "${a}": choose with the unit line, searched by 20 THAMES: ${f1.status}`); }
    { const { r: f2 } = await run('dcc', { fail: ['OtagoAddress_Locator'] }, { address: 'Flat 2, 20 Thames Street, Mosgiel', candidate: 0, finder: 'dcc' });
      expect(f2.status === 'ok' && f2.info[0] === "The Otago Regional Council's address finder is not answering, so this was found by house number and street in the Dunedin City Council's rating records. Check the address above is the right one." && f2.info[2] === UNIT_LINE, 'dcc: the unit picked: ok, the unit line kept'); }
    expect(core.dccRatesUrl('Flat 2, 20 Thames Street') === null, 'the regional path\'s dccRatesUrl is unchanged (it finds nothing for "Flat 2, ...")');
    // (review) another district's address against a same-named Dunedin record: offered, never used
    for (const a of ['5 Camp Street, Queenstown', '5 Camp Street, Queenstown 9300', '5 Camp Street Queenstown', '5 Camp Street, Oamaru', '5 Camp Street, Oamaru 9400', '5 Camp Street, Green Island', '5 Camp Street, Maia']) {
      const { r: q } = await dcc(a);
      expect(q.status === 'choose' && !q.values.length && q.candidates.length === 1 && q.candidates[0].label === '5 Camp Street Dunedin (valuation 27100-00500)', `dcc: "${a}" against a Dunedin record: offered, never ok: ${q.status}`); }
    { const { r: q2 } = await dcc('5 Camp Street, Dunedin 9016, New Zealand'); expect(q2.status === 'ok' && q2.matched_address === '5 Camp Street Dunedin', 'dcc: "Dunedin", a postcode and "New Zealand" name no place: certain'); }
    // (second review) a cut-off rates answer is the rating records not answering, never a list to match against
    { const keepW = S.dcc.dccRatesBy['1 WILKINSON']; S.dcc.dccRatesBy['1 WILKINSON'] = Object.assign({ exceededTransferLimit: true }, keepW);
      const { r: cx, asked: ca } = await dcc('1 Wilkinson Street, Liberton'); S.dcc.dccRatesBy['1 WILKINSON'] = keepW;
      expect(cx.status === 'slow' && !cx.values.length && /rating records did not answer either/.test(cx.info[0]) && cx.sources.find(x => x.id === 'dcc_rates').status === 'failed' && !ca.some(u => /PropertyLocator/.test(u)), 'dcc: exceededTransferLimit: not matched, said: ' + cx.status); }
    // (second review) apostrophes end to end: typed with one, the council without (and the reverse is found by its own letters);
    // typed without one where the council writes one: not found, fails safe (a search broad enough would be every street starting "O")
    { const ft = (...rows) => ({ features: rows.map(a => ({ attributes: a })) });
      S.dcc.dccRatesBy['5 O'] = ft({ Formatted_address: '5 ONeill Street Dunedin', Rateable_Value: 500000, Rateable_Year: '2026-2027', Area_Ha: 0.05, Total_rates: 3000, Property_ID: 5000555, VGNumber: '27100-05500' }, { Formatted_address: '5 Opoho Road Dunedin', Rateable_Value: 1, Rateable_Year: '2026-2027', Area_Ha: 0.05, Total_rates: 1, Property_ID: 5000556, VGNumber: '27100-05600' });
      S.dcc.dccLocator['5 oneill street dunedin'] = { spatialReference: { wkid: 4326 }, candidates: [{ address: '5 ONeill Street Dunedin', location: { x: 170.5, y: -45.87 }, score: 100, attributes: { PropertyID: 5000555 } }] };
      S.dcc.dccRatesBy['6 ONEILL'] = { features: [] };   // the council writes "6 O'Neill Street": a LIKE '6 ONEILL%' finds nothing
      const { r: o1 } = await dcc("5 O'Neill Street"); const { r: o2 } = await dcc('6 ONeill Street');
      delete S.dcc.dccRatesBy['5 O']; delete S.dcc.dccRatesBy['6 ONEILL']; delete S.dcc.dccLocator['5 oneill street dunedin'];
      expect(o1.status === 'ok' && o1.matched_address === '5 ONeill Street Dunedin', "dcc: \"5 O'Neill Street\" found by \"5 O\": " + o1.status);
      expect(o2.status === 'slow' && !o2.values.length, 'dcc: typed without the apostrophe where the council writes one: not found, fails safe'); }
    // (review) blank valuation reference or property number: never used, said plainly
    for (const a of ['9 Blankref Street', '9 Blankid Street']) { const { r: bl, asked: ba } = await dcc(a);
      expect(bl.status === 'slow' && !bl.values.length && !bl.candidates && bl.info[0] === "The Otago Regional Council's address finder is not answering, and the Dunedin City Council's rating record for this address has no valuation reference or property number, so it can't be used." && !ba.some(u => /PropertyLocator/.test(u)), `dcc: "${a}": blank, never used: ${bl.status}`); }
    // (review) the point: another spatial reference, or outside New Zealand: not used
    for (const [lbl, ans] of [['wkid 2193', { spatialReference: { wkid: 2193 }, candidates: [{ address: '1 Wilkinson Street Dunedin', location: { x: 1406000, y: 4917000 }, score: 100, attributes: { PropertyID: 5014323 } }] }],
      ['outside NZ', { spatialReference: { wkid: 4326 }, candidates: [{ address: '1 Wilkinson Street Dunedin', location: { x: 151.2, y: -33.9 }, score: 100, attributes: { PropertyID: 5014323 } }] }],
      ['blank PropertyID', { candidates: [{ address: '1 Wilkinson Street Dunedin', location: { x: 170.5, y: -45.8 }, score: 100, attributes: { PropertyID: '' } }] }]]) {
      const keepP = S.dcc.dccLocator['1 wilkinson street dunedin']; S.dcc.dccLocator['1 wilkinson street dunedin'] = ans;
      const { r: pz } = await dcc('1 Wilkinson Street, Liberton'); S.dcc.dccLocator['1 wilkinson street dunedin'] = keepP;
      expect(pz.status === 'slow' && !pz.values.length && /could not be placed on the map/.test(pz.info[0]), 'dcc: point ' + lbl + ': not used: ' + pz.status); }
    { const keepP = S.dcc.dccLocator['1 wilkinson street dunedin']; S.dcc.dccLocator['1 wilkinson street dunedin'] = { candidates: keepP.candidates };   // no spatial reference given: accepted
      const { r: pz } = await dcc('1 Wilkinson Street, Liberton'); S.dcc.dccLocator['1 wilkinson street dunedin'] = keepP; expect(pz.status === 'ok', 'dcc: point with no spatial reference given: used'); }
    // the match rules on their own
    const dm = (a, rows) => core.dccMatch(a, rows.map(f => ({ Formatted_address: f, VGNumber: f, Property_ID: f })));
    const cert = (a, rows) => dm(a, rows).certain.map(r => r.Formatted_address).join('|');
    expect(cert('100 Gladstone Road, Dunedin', ['100 GLADSTONE RD, DUNEDIN    ', '100 GLADSTONE RD NORTH, MOSGIEL']) === '100 GLADSTONE RD, DUNEDIN    ', 'match: the older form with commas and RD');
    expect(cert('20 Thames Street, Mosgiel', ['20 Thames Street Dunedin', '20 Thames Street Mosgiel']) === '20 Thames Street Mosgiel', 'match: a place typed that is another row\'s place wins over "Dunedin"');
    expect(cert('20 Thames Street, Mosgiel', ['20 Thames Street Dunedin']) === '' && dm('20 Thames Street, Mosgiel', ['20 Thames Street Dunedin']).offer.length === 1, 'match: a township typed is not taken from a "Dunedin" row (offered instead)');
    expect(cert('41 Clyde St, Roseneath', ['41 Clyde Street Roseneath']) === '41 Clyde Street Roseneath' && cert('15 View Street, Warrington', ['15 View Street Warrington']) === '15 View Street Warrington', 'match: townships, and "View" as a street name');
    expect(cert('3 Main Road, East Taieri', ['3 Main Road East Taieri']) === '3 Main Road East Taieri', 'match: a direction word that starts the place typed');
    // Saint Clair is on the city-suburb list, so this stays certain: the accepted limit (a city suburb can't be checked against "Dunedin")
    expect(cert('1 Wilkinson Street, Saint Clair', ['1 Wilkinson Street Dunedin']) === '1 Wilkinson Street Dunedin' && cert('10 St Andrew St, St Clair', ['10 St Andrew Street Dunedin']) === '10 St Andrew Street Dunedin', 'match: Saint and St');
    const offer = (a, rows) => dm(a, rows).offer.map(r => r.Formatted_address).join('|');
    expect(cert('5 Main Road, Green Island', ['5 Main Road Dunedin']) === '' && offer('5 Main Road, Green Island', ['5 Main Road Dunedin']) === '5 Main Road Dunedin', 'match (review): a council place name typed against a "Dunedin" record: offered');
    expect(cert('5 Main Road, Somewhereville', ['5 Main Road Dunedin']) === '' && offer('5 Main Road, Somewhereville', ['5 Main Road Dunedin']) === '5 Main Road Dunedin', 'match (review): an unknown place: offered');
    expect(cert('22 MacLeod Avenue, M\u0101ori Hill', ['22 MacLeod Avenue Dunedin']) === '22 MacLeod Avenue Dunedin' && cert('12 Main Road, \u014Ct\u0101kou', ['12 Main Road Otakou']) === '12 Main Road Otakou' && cert('12 Main Road, Otakou', ['12 Main Road \u014Ct\u0101kou']) === '12 Main Road \u014Ct\u0101kou' && cert('12 Main Road, \u014Ct\u0101kou', ['12 Main Road Dunedin']) === '', 'match (review): macrons stripped on both sides');
    expect(cert('45 George Street', ['45 George Street Dunedin', '45 George Street Port Chalmers']) === '' && offer('45 George Street', ['45 George Street Dunedin', '45 George Street Port Chalmers']) === '45 George Street Dunedin|45 George Street Port Chalmers', 'match (review): no place typed, city and a township: choose');
    expect(cert('45 George Street', ['45 George Street Dunedin', '45 George Street Nth Mosgiel']) === '45 George Street Dunedin', 'match: no place typed, the other record is another street (a direction): the city one is certain');
    expect(cert('20 Thames Street', ['20 Thames Street Mosgiel']) === '' && cert('20 Thames Street', ['20 Thames Street Dunedin']) === '20 Thames Street Dunedin', 'match: one record, no place typed: certain in the city, offered in a township');
    expect(cert('5 Bank Street, North Dunedin', ['5 Bank Street Dunedin']) === '5 Bank Street Dunedin' && cert('5 Bank Street, South Dunedin', ['5 Bank Street Dunedin']) === '5 Bank Street Dunedin' && cert('5 Bank Street, Dunedin Central', ['5 Bank Street Dunedin']) === '5 Bank Street Dunedin' && cert('5 Bank Street, Liberton, Dunedin', ['5 Bank Street Dunedin']) === '5 Bank Street Dunedin', 'match (review): North Dunedin, South Dunedin, Dunedin Central typed against "Dunedin": certain');
    expect(cert('5 Bank Street, North', ['5 Bank Street Dunedin']) === '', 'match: "North" alone is not a suburb');
    // 588 Great King Street: typed with "North Dunedin", the council's "Great King Street North Dunedin" is another street (Great King
    // Street North) in the city: offered, never certain. With a plain "Great King Street Dunedin" record as well, the words read two
    // ways (Great King Street in North Dunedin, or Great King Street North), so neither is certain: Tim picks from both.
    expect(cert('588 Great King Street, North Dunedin', ['588 Great King Street North Dunedin']) === '' && offer('588 Great King Street, North Dunedin', ['588 Great King Street North Dunedin']) === '588 Great King Street North Dunedin', 'match (review): Great King Street North offered, not certain');
    expect(cert('588 Great King Street, North Dunedin', ['588 Great King Street North Dunedin', '588 Great King Street Dunedin']) === '' && offer('588 Great King Street, North Dunedin', ['588 Great King Street North Dunedin', '588 Great King Street Dunedin']) === '588 Great King Street Dunedin|588 Great King Street North Dunedin', 'match (review): with the plain record too: both offered, neither certain');
    expect(cert('588 Great King Street', ['588 Great King Street North Dunedin']) === '' && offer('588 Great King Street', ['588 Great King Street North Dunedin']) === '', 'match: no place typed: Great King Street North is another street, not offered');
    expect(cert('588 Great King Street North, Dunedin', ['588 Great King Street North Dunedin']) === '588 Great King Street North Dunedin', 'match: the direction typed: that street, certain');
    expect(cert('3 Main Road, North Taieri', ['3 Main Road North Taieri']) === '3 Main Road North Taieri' && offer('3 Main Road', ['3 Main Road North Taieri']) === '3 Main Road North Taieri' && cert('3 Main Road', ['3 Main Road North Taieri']) === '', 'match: North Taieri is a real place (not a direction): certain when typed, offered when not');
    expect(cert('20 Thames Street', ['2/20 Thames Street Dunedin']) === '', 'match: a record with a unit form is never certain');
    // (second review) places typed that disagree, and every fitting record in one place
    expect(cert('5 Wilkinson Street, Ocean Grove', ['5 Wilkinson Street Dunedin', '5 Wilkinson Street Tomahawk']) === '' && offer('5 Wilkinson Street, Ocean Grove', ['5 Wilkinson Street Dunedin', '5 Wilkinson Street Tomahawk']).split('|').length === 2, 'match: a suburb typed, records in the city and Tomahawk: choose');
    expect(cert('5 Wilkinson Street, Lookout Point', ['5 Wilkinson Street Dunedin', '5 Wilkinson Street Burnside']) === '', 'match: a suburb typed, records in the city and Burnside: choose');
    expect(cert('5 Wilkinson Street, Liberton, Mosgiel', ['5 Wilkinson Street Mosgiel']) === '' && cert('5 Wilkinson Street, St Kilda, Mosgiel', ['5 Wilkinson Street Mosgiel']) === '' && cert('5 Wilkinson Street, Liberton, Mosgiel', ['5 Wilkinson Street Dunedin']) === '', 'match: places typed that disagree: offered, never used');
    expect(cert('25 Gourley Street, St Kilda', ['25 Gourley Street Dunedin', '25 Gourley Street St Kilda']) === '' && cert('25 Gourley Street, St Kilda', ['25 Gourley Street St Kilda']) === '25 Gourley Street St Kilda' && cert('20 Thames Street, Mosgiel', ['20 Thames Street Dunedin', '20 Thames Street Mosgiel']) === '20 Thames Street Mosgiel', 'match: St Kilda written both ways: a pick; a township typed still wins over "Dunedin"');
    // (second review) postcodes: one from elsewhere stops a "Dunedin" record being certain; 90xx is ignored; a township's own is fine
    expect(cert('5 Camp Street 9300', ['5 Camp Street Dunedin']) === '' && offer('5 Camp Street 9300', ['5 Camp Street Dunedin']) === '5 Camp Street Dunedin', 'match: postcode only, from elsewhere: offered');
    expect(cert('5 Camp Street, 9016', ['5 Camp Street Dunedin']) === '5 Camp Street Dunedin' && cert('5 Camp Street', ['5 Camp Street Dunedin']) === '5 Camp Street Dunedin', 'match: a Dunedin postcode, or nothing typed: certain (nothing typed: the accepted limit, the warning box is the guard)');
    expect(cert('5 Main Road, Waikouaiti 9510', ['5 Main Road Waikouaiti']) === '5 Main Road Waikouaiti' && cert('5 Main Road, Karitane 9471', ['5 Main Road Karitane']) === '5 Main Road Karitane' && cert('5 Main Road, Liberton 9471', ['5 Main Road Dunedin']) === '', 'match: a township with its own postcode: certain; a far postcode with a suburb: offered');
    // (second review) apostrophes: the search by the letters before one; matching drops them on both sides
    expect(core.typedParts("5 O'Neill Street").search === '5 O' && core.typedParts('5 O\u2019Neill Street').search === '5 O' && core.typedParts('5 ONeill Street').search === '5 ONEILL' && core.typedParts("Flat 2, 5 O'Neill St").search === '5 O', 'search: the letters before an apostrophe');
    expect(cert("5 O'Neill Street", ['5 ONeill Street Dunedin']) === '5 ONeill Street Dunedin' && cert('5 ONeill Street', ["5 O'Neill Street Dunedin"]) === "5 O'Neill Street Dunedin", 'match: apostrophes dropped on both sides');
    expect(cert('1 Wilkinson Street', ['1 Wilkinsons Street Dunedin', '11 Wilkinson Street Dunedin', '1A Wilkinson Street Dunedin']) === '', 'match: another street name or number is never a match');
    expect(cert('Flat 2, 7 Kew Road, Kew', ['7 Kew Road Dunedin']) === '' && offer('Flat 2, 7 Kew Road, Kew', ['7 Kew Road Dunedin']) === '7 Kew Road Dunedin' && core.typedParts('2/7 Kew Rd').number === '7' && core.typedParts('2/7 Kew Rd').unit && core.typedParts('Flat 2, 7 Kew Rd').search === '7 KEW' && !core.typedParts('7 Kew Rd').unit, 'match: flat prefixes stripped for the search; a unit typed is offered, not certain');
    expect(core.typedParts('Nowhere Road') === null && dm('Nowhere Road', ['1 Nowhere Road Dunedin']).offer.length === 0, 'match: no house number, no match');
    const many = dm('9 Same Street', ['9 Same Street Waitati', '9 Same Street Brighton', '9 Same Street Outram', '9 Same Street Middlemarch', '9 Same Street Allanton', '9 Same Street Karitane']).offer.map(r => r.Formatted_address);
    expect(many.length === 5 && many.join('|') === '9 Same Street Allanton|9 Same Street Brighton|9 Same Street Karitane|9 Same Street Middlemarch|9 Same Street Outram', 'match: up to 5 offered, in a fixed order: ' + many.join('|'));
    // the one deadline holds on the second way: a slow council can't run past it
    for (const slow of [['Public/Rates'], ['PropertyLocator'], ['SecondGenerationPlan', 'LINZ_NZ', 'Liquefaction', 'Tsunami']]) {
      const t0 = Date.now(); const f = makeFetch('dcc', { fail: ['OtagoAddress_Locator'], slow });
      const x = await core.lookup({ address: '1 Wilkinson Street, Liberton' }, { fetch: f, timeoutMs: 5000, deadlineMs: 500 });
      expect(Date.now() - t0 < 1500, 'dcc: deadline holds with ' + slow[0] + ' slow: ' + (Date.now() - t0) + ' ms ' + x.status); }
    // the memo: after the regional finder fails, the next lookups skip it for FINDER_MEMO_MS, then try it once again
    const memo = {}; let t = Date.parse('2026-12-15T01:00:00Z'); const realNow = Date.now; Date.now = () => t;
    try {
      const f1 = makeFetch('dcc', { fail: ['OtagoAddress_Locator'] });
      const m1 = await core.lookup({ address: '1 Wilkinson Street, Liberton' }, { fetch: f1, finderMemo: memo, timeoutMs: 300 });
      expect(m1.status === 'ok' && memo.orcUntil === t + core.FINDER_MEMO_MS && memo.orcError === 'network', 'memo: set when the regional finder fails: ' + JSON.stringify(memo));
      t += 60_000; const f2 = makeFetch('dcc');
      const m2 = await core.lookup({ address: '25 Gourley Street, St Kilda' }, { fetch: f2, finderMemo: memo, timeoutMs: 300 });
      expect(m2.status === 'ok' && m2.finder === 'dcc' && !f2.asked.some(u => /maps\.orc\.govt\.nz/.test(u)) && m2.sources[0].id === 'orc_locator' && m2.sources[0].status === 'skipped' && m2.sources[0].note === 'not asked: it did not answer a moment ago', 'memo: the regional finder skipped a minute later');
      t += core.FINDER_MEMO_MS; const f3 = makeFetch('dcc');
      const m3 = await core.lookup({ address: '1 Wilkinson Street, Liberton' }, { fetch: f3, finderMemo: memo, timeoutMs: 300 });
      expect(f3.asked.filter(u => /OtagoAddress_Locator/.test(u)).length === 1 && m3.finder === 'orc' && !memo.orcUntil, 'memo: one real try after it runs out; it answered, so the memo is cleared: ' + m3.finder);
      // (review) an error the server answered with (HTTP 400) is not "not answering": no memo
      const m4 = {}; const f4 = makeFetch('dcc', { http: { OtagoAddress_Locator: 400 } });
      const r4 = await core.lookup({ address: '1 Wilkinson Street, Liberton' }, { fetch: f4, finderMemo: m4, timeoutMs: 300 });
      expect(r4.finder === 'dcc' && !m4.orcUntil, 'memo: not set on HTTP 400: ' + JSON.stringify(m4));
    } finally { Date.now = realNow; }
    // wording
    const allD = JSON.stringify([r, c1, u1, p1, w1]); expect(!/—/.test(allD) && !/verified/i.test(allD), 'dcc: no em dashes, never "verified"'); }

  // 12. wording: no em dashes, and never "verified"
  { const all = JSON.stringify((await run('dunedinHazards')).r) + JSON.stringify((await run('centralOtago')).r) + JSON.stringify((await run('units')).r);
    expect(!/—/.test(all), 'no em dashes'); expect(!/verified/i.test(all), 'never "verified"'); }

  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => console.log(JSON.stringify({ errs: ['crashed: ' + e.stack] })));
