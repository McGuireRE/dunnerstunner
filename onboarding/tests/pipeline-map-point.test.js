// The point-only mode of the property lookup (fn/property_lookup_core.ts, fn/property_lookup_handler.ts; the map on Leads, part A2), with the
// recorded council answers and no network: agent only; only the finder is asked, never a council record; a sure answer is kept as found; a
// weak one, a double one and one on another house number are kept to pick from, never placed; the one picked is used only when it is still
// what was picked; nothing found is kept as none; a finder that does not answer keeps nothing; nothing goes in council_lookups; the full
// lookup is as it was. No browser and no database: agent_map_point is a fake here (its own checks are in pipeline-map-rollback.sql).
const path = require('path');
const { makeFetch } = require('./files/council-fixtures.js');
(async () => {
  const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_handler.ts')), C = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_core.ts'));
  const TOKEN = 'Bearer good-agent-token';
  const make = (scenario, opts, put) => { const kept = [], saves = [], f = makeFetch(scenario, opts); H.resetHealthCache();
    const h = H.makeHandler({ cors: {}, fetch: f, agent: async a => (a === TOKEN ? 'agent@example.com' : null), propertyExists: async () => true, recent: async () => [], save: async r => { saves.push(r); return { id: 'L1', created_at: new Date().toISOString() }; }, finderMemo: {},
      putPoint: async (auth, p) => { kept.push({ auth, p }); return put || { data: { key: 'k', state: p.state }, error: null }; } });
    return { h, f, kept, saves }; };
  const post = async (h, b, auth) => { const r = await h(new Request('https://x.supabase.co/f', { method: 'POST', headers: Object.assign({ 'Content-Type': 'application/json' }, auth === null ? {} : { Authorization: auth || TOKEN }), body: JSON.stringify(Object.assign({ mode: 'point' }, b)) })); return { s: r.status, j: await r.json() }; };
  const RECORDS = /PropertyExternal|Property_Boundaries|Rates\/FeatureServer|SecondGeneration|services6/;

  { const { h, f, kept } = make('dunedin'); const r = await post(h, { address: '100 Gladstone Road, Dunedin' }, null), v = await post(h, { address: '100 Gladstone Road, Dunedin' }, 'Bearer vendor'); ok(r.s === 403 && v.s === 403 && !f.asked.length && !kept.length, 'agent only'); }
  { const { h, f, kept, saves } = make('dunedin'); const r = await post(h, { address: '100 Gladstone Road, Dunedin' }); out.found = r.j;
    ok(r.j.status === 'found' && kept.length === 1 && kept[0].auth === TOKEN && kept[0].p.state === 'found' && kept[0].p.lon === 170.516076 && kept[0].p.lat === -45.8508 && kept[0].p.matched === '100 Gladstone Road, Dalmore, Dunedin' && kept[0].p.from === 'finder', 'found, and kept with the caller\'s own sign-in: ' + JSON.stringify(kept));
    ok(f.asked.length === 1 && !f.asked.some(u => RECORDS.test(u)), 'one question, no council record: ' + f.asked.length); ok(!saves.length, 'nothing in council_lookups'); }
  { const { h, kept } = make('weak'); const r = await post(h, { address: '15 Clyde Street, Balclutha' }); ok(r.j.status === 'check' && kept[0].p.state === 'check' && kept[0].p.options[0].label === '15 High Street, Balclutha' && kept[0].p.lon === undefined, 'a weak answer is one to pick from: ' + JSON.stringify(kept[0].p));
    const p = await post(h, { address: '15 Clyde Street, Balclutha', candidate: 0, finder: 'orc', expect: '15 High Street, Balclutha' }); ok(p.j.status === 'found' && kept[1].p.lon === 169.7385, 'the weak one picked by Tim is placed');
    const q = await post(h, { address: '15 Clyde Street, Balclutha', candidate: 0, finder: 'orc', expect: '15 George Street, Balclutha' }); ok(q.j.status === 'check', 'a pick that is no longer what was picked is not placed: ' + q.j.status);
    const z = await post(h, { address: '15 Clyde Street, Balclutha', candidate: 0 }); ok(z.j.status === 'check', 'an index with no words is not a pick'); }
  { const { h, kept } = make('twoTowns'); const r = await post(h, { address: '12 High Street' }); const o = kept[0].p.options; out.double = o; ok(r.j.status === 'check' && o.length === 2 && /Dunedin City/.test(o[0].label) && /Clutha/.test(o[1].label), 'the same words in two towns: both offered, with the area');
    const p = await post(h, { address: '12 High Street', candidate: 1, finder: 'orc', expect: o[1].label }); ok(p.j.status === 'found' && kept[1].p.lon === 169.74, 'the town picked is placed'); const q = await post(h, { address: '12 High Street', candidate: 0, finder: 'orc', expect: o[1].label }); ok(q.j.status === 'check', 'the other town under the same words is not'); }
  { const { h, kept } = make('dunedin'); const r = await post(h, { address: '102 Gladstone Road, Dunedin' }); ok(r.j.status === 'check' && kept[0].p.state === 'check', 'another house number is never placed: ' + r.j.status);
    const { h: h2, kept: k2 } = make('dunedin'); const q = await post(h2, { address: '100A Gladstone Road, Dunedin' }); ok(q.j.status === 'check' && k2[0].p.state === 'check' && k2[0].p.lon === undefined, '100A is not 100: ' + q.j.status); }
  { const { h, kept } = make('units'); const r = await post(h, { address: 'Flat 2, 20 Thames Street, Oamaru' }); ok(r.j.status === 'found' && kept[0].p.lat === -45.0972, 'a flat is placed at its building'); }
  { const f0 = makeFetch('dunedin'); const none = async u => /findAddressCandidates/.test(u) ? { ok: true, status: 200, json: async () => ({ spatialReference: { wkid: 4326 }, candidates: [] }), text: async () => '{"candidates":[]}' } : f0(u); const kept = []; H.resetHealthCache();
    const h = H.makeHandler({ cors: {}, fetch: none, agent: async () => 'a', propertyExists: async () => true, recent: async () => [], save: async () => null, finderMemo: {}, putPoint: async (a, p) => { kept.push(p); return { data: { state: p.state }, error: null }; } });
    const r = await post(h, { address: '1 Nowhere Street, Dunedin' }); ok(r.j.status === 'none' && kept[0].state === 'none', 'nothing found is kept as none: ' + JSON.stringify(r.j)); }
  { const { h, kept } = make('dunedin', { fail: ['OtagoAddress_Locator'], slow: [] }); const r = await post(h, { address: '20 Nothing Street, Dunedin' }); ok(r.j.ok === false && !kept.length, 'no answer: nothing is kept, so it is asked again: ' + JSON.stringify(r.j)); }
  { const { h } = make('dunedin', {}, { data: null, error: { message: 'no' } }); const r = await post(h, { address: '100 Gladstone Road, Dunedin' }); ok(r.j.ok === false && r.j.status === 'not_saved', 'a point that could not be kept is not shown as kept'); }
  { const { h } = make('dunedin'); const r = await post(h, { address: 'x' }); ok(r.s === 400, 'no address: refused'); }
  { const f = makeFetch('weak'); const r = await C.lookup({ address: '15 Clyde Street, Balclutha', candidate: 0 }, { fetch: f }); ok(r.status === 'choose', 'the full lookup still never takes a weak pick: ' + r.status); }
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
