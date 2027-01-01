// A sent appraisal is current for three calendar months (Tim, 28 November 2026), worked out on the UTC calendar and clamped to the
// month's end, as the database does (037 appraisal_expires_at: Postgres's interval '3 months'). A seal on 29 or 30 November is three
// months old on 28 February (29 February in a leap year), never 1 or 2 March; 31 August gives 30 November, never 1 December.
// With the clock frozen on the 29th, 30th and 31st of several months: the page's own rule (apExpiresAt), the mock database's expiry on
// a real Send (vendor_appraisal_read), and the vendor's page (no bar a minute before, the bar from that moment) all agree with the
// table below. Since 074 this is the rule for copies sent before it (mockApOld here); a copy with its own last valid day is current to the
// end of that day in New Zealand: the page's __apEndsAt against the second table. (November has no 31st: 1 December is checked beside it.) Invented data only.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
// seal time (UTC) and its expiry: three months on, clamped to the month's end
const TABLE = [
  ['2026-08-29T03:00:00.000Z', '2026-11-29T03:00:00.000Z'], ['2026-08-30T03:00:00.000Z', '2026-11-30T03:00:00.000Z'], ['2026-08-31T03:00:00.000Z', '2026-11-30T03:00:00.000Z'],
  ['2026-10-29T03:00:00.000Z', '2027-01-29T03:00:00.000Z'], ['2026-10-31T22:30:00.000Z', '2027-01-31T22:30:00.000Z'],
  ['2026-11-29T03:00:00.000Z', '2027-02-28T03:00:00.000Z'], ['2026-11-30T03:00:00.000Z', '2027-02-28T03:00:00.000Z'], ['2026-11-30T23:30:00.000Z', '2027-02-28T23:30:00.000Z'],
  ['2026-12-01T03:00:00.000Z', '2027-03-01T03:00:00.000Z'], ['2026-12-29T03:00:00.000Z', '2027-03-29T03:00:00.000Z'], ['2026-12-31T03:00:00.000Z', '2027-03-31T03:00:00.000Z'],
  ['2027-03-31T03:00:00.000Z', '2027-06-30T03:00:00.000Z'], ['2027-05-31T03:00:00.000Z', '2027-08-31T03:00:00.000Z'],
  ['2027-11-29T03:00:00.000Z', '2028-02-29T03:00:00.000Z'], ['2027-11-30T03:00:00.000Z', '2028-02-29T03:00:00.000Z'], ['2028-08-31T03:00:00.000Z', '2028-11-30T03:00:00.000Z']];
// the last valid day (074) and the moment it is over: midnight in New Zealand, 11:00 UTC in summer time and 12:00 UTC in winter
// (summer time starts on 27 September 2026 and ends on 4 April 2027)
const DAYS = [['2027-02-03', '2027-02-03T11:00:00.000Z'], ['2026-07-15', '2026-07-15T12:00:00.000Z'], ['2026-09-26', '2026-09-26T12:00:00.000Z'], ['2026-09-27', '2026-09-27T11:00:00.000Z'],
  ['2027-04-03', '2027-04-03T11:00:00.000Z'], ['2027-04-04', '2027-04-04T12:00:00.000Z'], ['2026-12-31', '2026-12-31T11:00:00.000Z'], ['2028-02-29', '2028-02-29T11:00:00.000Z']];
// the same rule as tests/appraisal-send.test.js after(): months on, clamped, then days
const plusMonths = (iso, m) => { const t = new Date(iso), y = t.getUTCFullYear(), mm = t.getUTCMonth() + m, last = new Date(Date.UTC(y, mm + 1, 0)).getUTCDate(); t.setUTCFullYear(y, mm, Math.min(t.getUTCDate(), last)); return t; };
const AV = '11111111-aaaa-4aaa-8aaa-0000000000e1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000e1';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const SEED = at => ({ properties: [{ id: P1, address: 'RB 5 Expiry Road, Rbvale', ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: at, cycle_at: null, created_at: at, updated_at: at }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000e1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: at, updated_at: at }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'RB expiry', address: 'RB 5 Expiry Road, Rbvale', prepared_for: 'Robin', prepared_on: at.slice(0, 10), status: 'draft', created_by: TIM, created_at: at, updated_at: at,
    setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] }, sections: [{ type: 'para', text: 'RB thanks for having me through.' }] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] });

(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 900 } }); ctx.setDefaultTimeout(10000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
  await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
  await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
  const wait = ms => p.waitForTimeout(ms || 600);
  const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]);

  // ── the rule itself, with the clock frozen on each seal date: the page's apExpiresAt, and this test's own helper ──
  await p.goto(PB); await as(TIM, SEED(TABLE[0][0]));
  const bad = [];
  for (const [seal, want] of TABLE) {
    await p.clock.setFixedTime(new Date(seal)); await p.goto(PB); await wait(300);
    const page = await p.evaluate(() => window.__apExpiresAt(new Date(Date.now()).toISOString()).toISOString());
    if (page !== want || plusMonths(seal, 3).toISOString() !== want) bad.push(seal + ': page ' + page + ', helper ' + plusMonths(seal, 3).toISOString() + ', want ' + want);
  }
  out.rule = TABLE.length - bad.length + ' of ' + TABLE.length;
  expect(!bad.length, 'three months on, clamped to the month\'s end (never rolling into the next month): ' + bad.join(' | '));
  expect(plusMonths('2026-11-29T03:00:00.000Z', 3).toISOString() !== new Date(Date.UTC(2027, 2, 1, 3)).toISOString(), 'a seal on 29 November is not three months old on 1 March');

  // ── a copy with its own last valid day (074), whichever way the page has it; a copy without one keeps the three months ──
  out.days = await p.evaluate(l => l.map(([d, want]) => { const at = '2026-05-01T00:00:00.000Z', f = window.__apEndsAt;
    return [f({ sealed_at: at, content: { valid_until: d } }), f({ sealed_at: at, valid_until: d }), f({ sealed_at: at, expires_at: want, content: { valid_until: d } })].every(x => x.toISOString() === want) ? '' : d + ' want ' + want + ' got ' + f({ sealed_at: at, valid_until: d }).toISOString(); }).filter(Boolean), DAYS);
  expect(!out.days.length, 'the end of the last valid day in New Zealand: ' + out.days.join(' | '));
  out.oldStill = await p.evaluate(t => t.every(([s, w]) => [{ sealed_at: s }, { sealed_at: s, content: {} }, { sealed_at: s, valid_until: null }].every(x => window.__apEndsAt(x).toISOString() === w)), TABLE);
  expect(out.oldStill, 'no last valid day: the three months, as before');

  // ── a real Send with the clock frozen on month ends: the mock database's expiry, and the vendor's page either side of it ──
  out.sends = [];
  for (const [seal, want] of TABLE.filter(([s]) => /^(2026-08-31|2026-11-29|2026-11-30T03|2026-12-31|2027-11-30)/.test(s))) {
    await p.clock.setFixedTime(new Date(seal)); await p.goto(PB); await as(TIM, SEED(seal)); await p.evaluate(() => localStorage.setItem('mockApOld', '1')); await p.goto(PB); await wait(600);   // sent as before 074
    const sent = await p.evaluate(async id => { const c = window.supabase.createClient(); const r = await c.rpc('agent_appraisal_send', { p_id: id, p_recipients: ['rb-owner@example.com'], p_subject: 'RB', p_body: 'RB [the appraisal link]' }); return r.error ? { err: r.error.message } : r.data; }, AV);
    const d = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))); const S = (d.appraisal_snapshots || [])[0];
    await as(OWNER); await p.goto(OB + '?appraisal=' + AV); await wait(1200);
    const read = await p.evaluate(async id => { const c = window.supabase.createClient(); const r = await c.rpc('vendor_appraisal_read', { p_id: id }); return r.data ? r.data.expires_at : (r.error && r.error.message); }, AV);
    await p.clock.setFixedTime(new Date(new Date(want).getTime() - 60e3)); await p.goto(OB + '?appraisal=' + AV); await wait(1200);
    const before = !!(await p.$('#apvExpired'));
    await p.clock.setFixedTime(new Date(want)); await p.goto(OB + '?appraisal=' + AV); await wait(1200);
    const at = !!(await p.$('#apvExpired'));
    const row = { seal, sealed: S && S.sealed_at, expires: read, before, at };
    out.sends.push(row);
    expect(!sent.err && S && S.sealed_at === seal && read === want && !before && at,
      'sealed ' + seal + ': expires ' + want + ' (no bar a minute before, the bar from then): ' + JSON.stringify(Object.assign({ sendErr: sent.err }, row)));
  }
  expect(out.sends.length === 5, 'five month-end sends checked: ' + out.sends.length);
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
