// The doors of a street from the council's rating records (property-lookup's mode "doors", LISTINGS-PLAN.md), with made-up records in the shape the council's answers have
// (files/council-fixtures.js), no network: the question asked (numbers only, no owner and no value), the street and its place never mixed with another's, flats as one door, the pages
// read, and what is said when the council doesn't answer. NOT checked here: the council's real answer (its server can't be reached from a test), which is a go-live step.
const path = require('path');
(async () => {
  const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); };
  const C = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_core.ts')), H = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_handler.ts'));
  const recs = (...a) => a.map(x => ({ attributes: { Formatted_address: x } })), answer = (body, status = 200) => ({ ok: status < 300, status, headers: { get: () => null }, text: async () => JSON.stringify(body) });
  const put = (asked, ...a) => { const r = C.streetDoors(asked, a); return (r.unsure ? 'unsure ' : '') + r.doors.map(d => d.n + (d.to ? '-' + d.to : '') + (d.flats ? '(' + d.flats + ')' : '')).join(' '); };

  // the question
  for (const [a, w] of [['40 Sample Street, Kenmure', "'% SAMPLE%'"], ['40 Great Sample Street, Kenmure', "'% GREAT SAMPLE%'"], ['40 St Sample Road', "'% S% SAMPLE%'"], ['40 Mount Sample Road', "'% M% SAMPLE%'"], ["40 O'Sample Street", "'% O%SAMPLE%'"], ['2/40A Sample St', "'% SAMPLE%'"], ['40 S\u0101mple Street', "'% SAMPLE%'"], ['Flat 2, 40 Sample Street North', "'% SAMPLE%'"]])
    expect(C.doorsWhere(a) === 'Formatted_address LIKE ' + w, 'asked for ' + a + ': ' + C.doorsWhere(a));
  expect(C.doorsWhere('Sample Street') === null && /^Formatted_address LIKE '% [A-Z0-9% ]+%'$/.test(C.doorsWhere("40 Sample' OR 1=1 --")) && C.doorsWhere('') === null, 'no number: nothing asked; and no way out of the quotes');
  const u = new URL(C.doorsUrl(C.doorsWhere('40 Sample Street'), 300)); expect(u.hostname === 'apps.dunedin.govt.nz' && u.searchParams.get('outFields') === 'Formatted_address' && u.searchParams.get('returnGeometry') === 'false' && u.searchParams.get('resultOffset') === '300' && u.searchParams.get('resultRecordCount') === '300', 'only the address is asked for, a page at a time');

  // the street, and its place
  expect(put('40 Sample Street, Kenmure', '36 Sample Street Dunedin', '38A Sample Street Dunedin', '38 SAMPLE ST, DUNEDIN', '100 Sample Street Dunedin', '9 Sample Street Dunedin') === '9 36 38 38A 100', 'in order of number, either way of writing it');
  expect(put('40 Sample Street, Kenmure', '36 Sample Street Dunedin', '38 Sample Road Dunedin', '38 Sampler Street Dunedin', '42 Upper Sample Street Dunedin', '44 Sample Street North Dunedin') === '36', 'another street of a like name is not it');
  expect(put('40 Sample Street, Kenmure', '36 Sample Street Dunedin', '38 Sample Street Mosgiel', '42 Sample Street Port Chalmers') === '36', 'the same street in a township is not mixed in');
  expect(put('40 Sample Street, Mosgiel', '36 Sample Street Dunedin', '38 Sample Street Mosgiel') === '38', 'and the other way round');
  expect(put('40 Sample Street, St Kilda', '36 Sample Street Dunedin', '38 Sample Street Saint Kilda', '42 Sample Street Mosgiel') === '36 38', 'Saint Kilda: the council writes it either way');
  expect(put('40 Sample Street', '36 Sample Street Dunedin', '38 Sample Street Mosgiel') === 'unsure ' && put('40 Sample Street, Nowhere Bay', '36 Sample Street Dunedin', '38 Sample Street Mosgiel') === 'unsure ', 'no place, or one nobody knows: unsure when the name is in two places');
  expect(put('40 Sample Street', '36 Sample Street Dunedin') === '36' && put('40 Sample Street, Dunedin', '36 Sample Street Dunedin') === '36', 'and sure when it is in one');
  expect(put('40 Sample Street, Christchurch 8011', '36 Sample Street Dunedin') === 'unsure ', 'a postcode from elsewhere');
  expect(put('40 Sample Street, Kenmure', '36 Sample Street Dunedin', '1/38 Sample Street Dunedin', '2/38 Sample Street Dunedin', 'Flat 3 38 Sample Street Dunedin', '42-44 Sample Street Dunedin', 'Sample Street Dunedin', '') === '36 38(3) 42-44', 'flats are one door with how many, a range is one door, and a record with no number is none');

  // the pages read
  const asked = [], run = (fetch, o) => C.doors('40 Sample Street, Kenmure', { fetch: async url => { asked.push(url); return fetch(new URL(url), asked.length); }, ...o });
  const many = (from, n) => recs(...Array.from({ length: n }, (_, i) => `${from + i} Sample Street Dunedin`));
  let r = await run((x) => answer({ features: x.searchParams.get('resultOffset') === '0' ? many(1, 300) : many(301, 20) })); expect(r.ok && r.status === 'ok' && r.doors.length === 320 && asked.length === 2 && !r.cut, 'a full page means another');
  asked.length = 0; r = await run((x) => answer(x.searchParams.get('resultOffset') === '0' ? { features: many(1, 100), exceededTransferLimit: true } : { features: many(101, 5) })); expect(r.doors.length === 105 && new URL(asked[1]).searchParams.get('resultOffset') === '100', 'a smaller page that says there is more: on from where it stopped');
  asked.length = 0; r = await run((x) => answer({ features: many(1 + +x.searchParams.get('resultOffset'), 300) })); expect(asked.length === 2 && r.doors.length === 600 && r.cut === true, 'no more than 600 read, and it says so');
  asked.length = 0; r = await run(() => answer({ features: [], exceededTransferLimit: true })); expect(asked.length === 1 && r.ok && r.status === 'none' && !r.doors.length, 'nothing there, and no going round for ever');
  r = await run(() => answer({ features: recs('36 Sample Street Dunedin').map(f => ({ attributes: { ...f.attributes, Owner_Name: 'Someone', Capital_Value: 1 } })) })); expect(JSON.stringify(r) === '{"ok":true,"status":"ok","doors":[{"n":"36"}]}', 'numbers only come back, whatever was sent: ' + JSON.stringify(r));
  // no answer
  r = await run(() => { throw new TypeError('fetch failed'); }); expect(r.ok === false && r.status === 'unavailable' && !r.doors, 'the council is down: ' + JSON.stringify(r)); r = await run(() => answer({ error: { code: 500 } })); expect(!r.ok, 'an error in its answer'); r = await run(() => answer({}, 503)); expect(!r.ok, '503');
  r = await run(() => new Promise(() => {}), { timeoutMs: 30 }); expect(r.ok === false && r.status === 'timeout', 'too slow: ' + JSON.stringify(r));
  r = await run((x) => x.searchParams.get('resultOffset') === '0' ? answer({ features: many(1, 300) }) : answer({}, 500)); expect(r.ok === false, 'half a list is not handed over as the whole street');

  // the handler: agent only, nothing kept
  const kept = [], h = H.makeHandler({ cors: {}, agent: async a => (a === 'Bearer tim' ? 'rb-agent@example.com' : null), propertyExists: async () => { kept.push('p'); return true; }, recent: async () => { kept.push('r'); return []; }, save: async () => { kept.push('s'); return null; }, fetch: async () => answer({ features: recs('36 Sample Street Dunedin') }) });
  const post = (body, a) => h(new Request('https://x.example/property-lookup', { method: 'POST', headers: { 'content-type': 'application/json', ...(a ? { authorization: a } : {}) }, body: JSON.stringify(body) }));
  let q = await post({ mode: 'doors', address: '40 Sample Street, Kenmure' }); expect(q.status === 403 && !/36/.test(await q.text()), 'not Tim: refused'); q = await post({ mode: 'doors', address: '40 Sample Street, Kenmure' }, 'Bearer tim'); expect(q.status === 200 && (await q.json()).doors[0].n === '36' && !kept.length, 'Tim: the numbers, and nothing kept');
  q = await post({ mode: 'doors', address: '4' }, 'Bearer tim'); expect(q.status === 400, 'no address');
  out.asked = 'ok'; console.log(JSON.stringify({ out, errs }, null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crashed: ' + (e && e.stack || e)] }, null, 1)); process.exit(1); });
