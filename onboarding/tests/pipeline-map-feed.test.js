// The LockedOn feed's request handling (fn/lockedon_feed_handler.ts, part A2), with a fake database and no network: POST only; no secret, or the
// wrong one, is refused and nothing is read back; only the flat fields on the list pass, so LockedOn's own message (slash names, lists, a
// commission) is refused whole; missing and wrong values are refused with the field's name; a visit's day is the day in Dunedin; the database's
// own words never go back. What the database does with a message is in pipeline-map-rollback.sql. Everything here is invented.
const path = require('path');
(async () => {
  const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
  const F = await import(path.join(__dirname, '..', '..', 'fn', 'lockedon_feed_handler.ts'));
  const SECRET = 'a'.repeat(64), now = Date.parse('2026-12-25T03:00:00Z');
  const make = answer => { const got = []; return { got, h: F.makeHandler({ now: () => now, save: async (s, m) => { got.push({ s, m }); return answer || (s === SECRET ? { data: { is: 'new' }, error: null } : { data: { refused: 'secret' }, error: null }); } }) }; };
  const send = async (h, b, o = {}) => { const r = await h(new Request('https://x.supabase.co/functions/v1/lockedon-feed', { method: o.method || 'POST', headers: Object.assign({ 'Content-Type': 'application/json' }, o.secret === null ? {} : { 'x-lockedon-secret': o.secret || SECRET }), body: o.method === 'GET' ? undefined : typeof b === 'string' ? b : JSON.stringify(b) })); return { s: r.status, j: await r.json() }; };
  const PROP = { type: 'property', id: 'LO-1', said_at: '2026-12-25T10:15:00+13:00', status: ' Prospect ', address: '12 Example Street,  Testvale', name: 'Pat Example', email: 'pat@example.com', phone: '021 000 0001', do_not_contact: 'false', appraisal_on: '2026-12-20', listed_on: '' };

  let { h, got } = make(); let r = await send(h, PROP); out.property = got[0].m;
  ok(r.s === 200 && r.j.ok && r.j.result === 'new' && got[0].s === SECRET, 'a property message goes through: ' + JSON.stringify(r));
  ok(got[0].m.status === 'Prospect' && got[0].m.address === '12 Example Street, Testvale' && got[0].m.said_at === '2026-12-24T21:15:00.000Z' && got[0].m.dnc === false && got[0].m.appraisal_on === '2026-12-20' && !('listed_on' in got[0].m) && !('do_not_contact' in got[0].m), 'tidied, in the database\'s words');
  ({ h, got } = make()); for (const [b, o, s, what] of [[PROP, { secret: null }, 401, 'no secret'], [PROP, { secret: 'short' }, 401, 'a short secret'], [PROP, { method: 'GET' }, 405, 'a GET'], ['{"a":', {}, 400, 'not JSON'], [[PROP], {}, 400, 'a list'], ['x'.repeat(9000), {}, 413, 'too much']]) { r = await send(h, b, o); ok(r.s === s, what + ': ' + r.s); }
  ok(!got.length, 'none of those reached the database'); r = await send(h, PROP, { secret: 'b'.repeat(64) }); ok(r.s === 401 && r.j.error === 'Not allowed', 'the wrong secret: 401');
  // LockedOn's own message, sent whole, is refused
  ({ h, got } = make());
  for (const [b, f, what] of [
    [{ 'properties/uuid': 'x', 'properties/status': 'Sold', id: '1' }, 'type', 'LockedOn\'s own message'],
    [Object.assign({}, PROP, { 'properties/status': 'Sold' }), 'properties/status', 'a slash name'],
    [Object.assign({}, PROP, { commission: '12000' }), 'commission', 'a commission'], [Object.assign({}, PROP, { solicitor: 'A Firm' }), 'solicitor', 'a solicitor'], [Object.assign({}, PROP, { name: [{ first: 'Pat' }] }), 'name', 'a list for a value'],
    [Object.assign({}, PROP, { id: '' }), 'id', 'no id'], [Object.assign({}, PROP, { status: null }), 'status', 'no status'], [Object.assign({}, PROP, { said_at: '25/12/2026 10:15' }), 'said_at', 'a time with no zone'], [Object.assign({}, PROP, { said_at: '2027-12-25T10:15:00Z' }), 'said_at', 'a time to come'],
    [Object.assign({}, PROP, { do_not_contact: 'maybe' }), 'do_not_contact', 'do not contact neither yes nor no'], [Object.assign({}, PROP, { address: 'x'.repeat(301) }), 'address', 'too long'], [Object.assign({}, PROP, { on: '2026-12-20' }), 'on', 'a visit\'s field on a property'],
    [{ type: 'inspection', id: 'V1', said_at: PROP.said_at, on: 'Saturday 2:00pm', address: PROP.address }, 'on', 'a visit with no day'], [{ type: 'inspection', id: 'V1', said_at: PROP.said_at, on: '2026-12-26', address: PROP.address }, 'on', 'a visit to come'], [{ type: 'inspection', id: 'V1', said_at: PROP.said_at, on: '2026-02-30', address: PROP.address }, 'on', 'a day that is not one'], [{ type: 'inspection', id: 'V1', said_at: PROP.said_at, on: '2026-12-20' }, 'address', 'a visit to nowhere'],
    [{ type: 'offer', id: '1' }, 'type', 'another kind']]) { r = await send(h, b); ok(r.s === 400 && r.j.field === f, what + ': ' + JSON.stringify(r)); }
  ok(!got.length, 'and nothing of any of them reached the database: ' + got.length);
  // the others
  ({ h, got } = make({ data: { is: 'here' }, error: null })); await send(h, { type: 'Client', id: 'C1', said_at: PROP.said_at, name: 'Pat Example', do_not_contact: true }); ok(got[0].m.type === 'client' && got[0].m.dnc === true, 'a client, with do not contact');
  await send(h, { type: 'inspection', id: 'V1', said_at: PROP.said_at, on: '2026-12-20T23:30:00Z', property_id: 'LO-1', name: 'Pat Example' }); ok(got[1].m.on === '2026-12-21', 'a visit\'s day is the day in Dunedin: ' + got[1].m.on);
  r = await send(h, { type: 'property', id: 'LO-1', said_at: PROP.said_at, deleted: 'Yes' }); ok(r.s === 200 && got[2].m.deleted === true, 'deleted needs no status');
  await send(h, Object.assign({}, PROP, { appraisal_on: 'next week' })); ok(!('appraisal_on' in got[3].m), 'a noted day that cannot be read is left out, not the message');
  // the database's words never go back
  for (const a of [{ data: null, error: { message: 'Pat Example already' } }, { data: null, error: null }]) { ({ h } = make(a)); r = await send(h, PROP); ok(r.s === 500 && !/Pat/.test(JSON.stringify(r.j)), 'not saved: 500 and no detail'); }
  ({ h } = make({ data: { refused: 'on' }, error: null })); r = await send(h, PROP); ok(r.s === 400, 'refused by the database: 400');
  { const T = F.makeHandler({ save: async () => { throw new Error('Pat Example'); } }); r = await send(T, PROP); ok(r.s === 500 && !/Pat/.test(JSON.stringify(r.j)), 'a crash: 500 and no detail'); }
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
