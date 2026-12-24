// The LockedOn feed's request handling (fn/lockedon_feed_handler.ts, part A2), with a fake database and no network: until the secret is known
// good every answer is 401 and the message is not read; it stops reading past 8,000 bytes; POST only; only the flat fields on the list pass, so LockedOn's own message (slash names, lists, a
// commission) is refused whole; missing and wrong values are refused with the field's name; a visit's day is the day in Dunedin; the database's
// own words never go back. What the database does with a message is in pipeline-map-rollback.sql. Everything here is invented.
const path = require('path');
(async () => {
  const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
  const F = await import(path.join(__dirname, '..', '..', 'fn', 'lockedon_feed_handler.ts'));
  const SECRET = 'a'.repeat(64), now = Date.parse('2026-12-25T03:00:00Z');
  const make = answer => { const got = []; return { got, h: F.makeHandler({ now: () => now, save: async (s, m) => { got.push({ s, m }); return answer || (s === SECRET ? { data: { is: 'new' }, error: null } : { data: { refused: 'secret' }, error: null }); }, known: async s => s === SECRET }) }; };
  const send = async (h, b, o = {}) => { const r = await h(new Request('https://x.supabase.co/functions/v1/lockedon-feed', { method: o.method || 'POST', headers: Object.assign({ 'Content-Type': 'application/json' }, o.secret === null ? {} : { 'x-lockedon-secret': o.secret || SECRET }), body: o.method === 'GET' ? undefined : typeof b === 'string' ? b : JSON.stringify(b) })); return { s: r.status, j: await r.json() }; };
  const PROP = { type: 'property', id: 'LO-1', said_at: '2026-12-25T10:15:00+13:00', status: ' Prospect ', address: '12 Example Street,  Testvale', name: 'Pat Example', email: 'pat@example.com', phone: '021 000 0001', do_not_contact: 'false', appraisal_on: '2026-12-20', listed_on: '' };

  let { h, got } = make(); let r = await send(h, PROP); out.property = got[0].m;
  ok(r.s === 200 && r.j.ok && r.j.result === 'new' && got[0].s === SECRET, 'a property message goes through: ' + JSON.stringify(r));
  ok(got[0].m.status === 'Prospect' && got[0].m.address === '12 Example Street, Testvale' && got[0].m.said_at === '2026-12-24T21:15:00.000Z' && got[0].m.dnc === false && got[0].m.appraisal_on === '2026-12-20' && !('listed_on' in got[0].m) && !('do_not_contact' in got[0].m), 'tidied, in the database\'s words');
  ({ h, got } = make()); for (const [b, o, s, what] of [[PROP, { secret: null }, 401, 'no secret'], [PROP, { secret: 'short' }, 401, 'a short secret'], [PROP, { method: 'GET' }, 405, 'a GET'], ['{"a":', {}, 400, 'not JSON'], [[PROP], {}, 400, 'a list'], ['x'.repeat(9000), {}, 413, 'too much'],
    // the wrong secret: 401 whatever else is wrong
    [PROP, { secret: 'b'.repeat(64) }, 401, 'the wrong secret'], [PROP, { secret: 'b'.repeat(64), method: 'GET' }, 401, 'the wrong secret, a GET'], [PROP, { secret: null, method: 'GET' }, 401, 'no secret, a GET'], ['{"a":', { secret: 'b'.repeat(64) }, 401, 'the wrong secret, not JSON'], [{ type: 'offer' }, { secret: 'b'.repeat(64) }, 401, 'the wrong secret, a wrong field'], ['x'.repeat(9000), { secret: 'b'.repeat(64) }, 401, 'the wrong secret, too much']]) { r = await send(h, b, o); ok(r.s === s, what + ': ' + r.s); }
  ok(!got.length, 'none of those reached the database');
  // the body is not touched until the secret is good, and reading stops soon after 8,000 bytes, however long the message says it is
  { const drip = secret => { let n = 0, off = false; const body = new ReadableStream({ pull(c) { n++; if (n > 500) c.close(); else c.enqueue(new Uint8Array(1000).fill(120)); }, cancel() { off = true; } }, { highWaterMark: 0 }); return { req: new Request('https://x.supabase.co/f', { method: 'POST', duplex: 'half', headers: { 'x-lockedon-secret': secret }, body }), n: () => n, off: () => off }; };
    const a = drip('b'.repeat(64)), ra = await h(a.req); ok(ra.status === 401 && a.n() === 0, 'with the wrong secret nothing is read: ' + a.n()); const b = drip(SECRET), rb = await h(b.req); out.read = b.n(); ok(rb.status === 413 && b.n() <= 10 && b.off(), 'it stops reading past 8,000 bytes: ' + b.n() + ' thousand read'); ok(!got.length, 'and nothing was saved'); }
  { let n = 0; const T = F.makeHandler({ known: async () => { throw new Error('down'); }, save: async () => { n++; return {}; } }); r = await send(T, PROP); ok(r.s === 401 && !n, 'the database not there to ask: 401: ' + r.s); }
  { const long = JSON.stringify(Object.assign({}, PROP, { name: '\u0101'.repeat(150) })); r = await send(h, long); ok(r.s === 200 && got[0].m.name === '\u0101'.repeat(150), 'macrons are read whole'); }
  // do not contact: anything but a plain no is a mark, and it is never refused for its words
  { const g = make(), v = async w => { g.got.length = 0; const q = await send(g.h, Object.assign({}, PROP, { do_not_contact: w })); return q.s === 200 && g.got[0].m.dnc; }; for (const w of ['maybe', 'Yes - do not contact', 'Do not call', 'Unsubscribed', 'opt-out', '2026-11-02', true, 1, '\u2713']) ok(await v(w) === true, 'a mark: ' + w); for (const w of ['', 'No', 'n', 'FALSE', '0', 0, false, null, '-', 'no.']) ok(await v(w) === false, 'not a mark: ' + w); }
  // LockedOn's own message, sent whole, is refused
  ({ h, got } = make());
  for (const [b, f, what] of [
    [{ 'properties/uuid': 'x', 'properties/status': 'Sold', id: '1' }, 'type', 'LockedOn\'s own message'],
    [Object.assign({}, PROP, { 'properties/status': 'Sold' }), 'properties/status', 'a slash name'],
    [Object.assign({}, PROP, { commission: '12000' }), 'commission', 'a commission'], [Object.assign({}, PROP, { solicitor: 'A Firm' }), 'solicitor', 'a solicitor'], [Object.assign({}, PROP, { name: [{ first: 'Pat' }] }), 'name', 'a list for a value'],
    [Object.assign({}, PROP, { id: '' }), 'id', 'no id'], [Object.assign({}, PROP, { status: null }), 'status', 'no status'], [Object.assign({}, PROP, { said_at: '25/12/2026 10:15' }), 'said_at', 'a time with no zone'], [Object.assign({}, PROP, { said_at: '2027-12-25T10:15:00Z' }), 'said_at', 'a time to come'],
    [Object.assign({}, PROP, { deleted: 'maybe' }), 'deleted', 'deleted neither yes nor no'], [Object.assign({}, PROP, { address: 'x'.repeat(301) }), 'address', 'too long'], [Object.assign({}, PROP, { on: '2026-12-20' }), 'on', 'a visit\'s field on a property'],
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
  { const T = F.makeHandler({ known: async () => true, save: async () => { throw new Error('Pat Example'); } }); r = await send(T, PROP); ok(r.s === 500 && !/Pat/.test(JSON.stringify(r.j)), 'a crash: 500 and no detail'); }
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
