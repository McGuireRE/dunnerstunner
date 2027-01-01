// 099: what the Leads and People tile tests share (leads-tiles, lead-new-start, people-tiles, person-tags): one invented world and a phone
// or laptop page on it. Nobody and no place here is real; the pictures are drawn. Not a test itself (run-all.js reads *.test.js only).
const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const read = f => fs.readFileSync(f, 'utf8');
// PORTAL_BUNDLE is another built portal.js to try, to see a check fail on older code
const bundle = read(process.env.PORTAL_BUNDLE || path.join(__dirname, '..', 'portal.js')), shell = read(path.join(ROOT, 'portal', 'index.html')), cat = read(path.join(ROOT, 'catalogue.js')), mock = read(path.join(__dirname, 'mock.js'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com';
const nz = t => new Date(t).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const ago = d => new Date(Date.now() - d * 864e5).toISOString(), day = d => nz(Date.now() + d * 864e5), noon = d => day(d) + 'T00:00:00Z';   // midday or so in New Zealand

// drawn pictures: a house, a person, a chapel over the road
const svg = body => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300">${body}</svg>`;
const house = (sky, roof) => svg(`<rect width="400" height="300" fill="${sky}"/><rect y="210" width="400" height="90" fill="#9BBF86"/><rect x="110" y="140" width="180" height="90" fill="#F3EBDD"/><path d="M90 145 200 70 310 145Z" fill="${roof}"/><rect x="185" y="175" width="32" height="55" fill="#7A4A32"/>`);
const face = (bg, hair) => svg(`<rect width="400" height="300" fill="${bg}"/><path d="M100 300q100-130 200 0Z" fill="#5A6B7D"/><circle cx="200" cy="140" r="58" fill="#D9A987"/><path d="M142 135q58-90 116 0q-58-36-116 0Z" fill="${hair}"/>`);
const chapel = svg('<rect width="400" height="300" fill="#CFE4EA"/><rect y="230" width="400" height="70" fill="#7FB1C7"/><rect x="60" y="150" width="110" height="80" fill="#fff"/><path d="M50 152 115 105 180 152Z" fill="#C4573E"/><rect x="250" y="150" width="90" height="80" fill="#D7CDBB"/><path d="M240 152 295 100 350 152Z" fill="#8A7D6D"/><path d="M291 60h8v40h-8zM281 70h28v8h-28z" fill="#5B5147"/>');
const ART = { 'people/C1/photos/p1.jpg': face('#E8DCCB', '#4B3527'), 'people/C1/photos/p2.jpg': face('#D9E6DC', '#4B3527'), 'people/C6/photos/p1.jpg': face('#DCE6EF', '#B8923B'), 'R3/photos/p1.jpg': house('#D8E7F1', '#A2553F'), 'R5/photos/p1.jpg': house('#F0E4CC', '#4E5A63'),
  'R4/photos/p1.jpg': chapel, 'P1/photos/p1.jpg': house('#E3ECDF', '#6E4A7A'), 'R6/photos/p1.jpg': house('#E9E2F0', '#3F6E8F') };

const TILE = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256"><rect width="256" height="256" fill="#EDE9E1"/><path d="M0 60H256M0 188H256M70 0V256M196 0V256" stroke="#fff" stroke-width="9"/><rect x="84" y="74" width="98" height="100" fill="#DCE6CF"/></svg>';
const place = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: ago(9), created_at: ago(9), updated_at: ago(9), profile_only: true }, extra || {});
const person = (id, name, extra) => Object.assign({ id, kind: 'person', display_name: name, legal_name: null, preferred_name: null, first_name: null, last_name: null, organisation_name: null, status: 'active', relationship: 'lead', relationship_source: 'manual', temperature: 'dormant', temperature_source: 'manual', marketing_consent: 'unknown', aml_status: 'none', notes: '', how_met: null, created_at: ago(40), updated_at: ago(40), archived_at: null }, extra || {});
const lead = (id, kind, extra) => Object.assign({ id, kind, status: 'open', place: '', property_id: null, contact_id: null, came_from: '', link: '', told_by: '', told_by_contact_id: null, said: '', notes: '', connected_at: null, lockedon_added_at: null, became_file_at: null, closed_at: null, closed_reason: null, closed_note: '', created_at: ago(20), updated_at: ago(20), created_by: AGENT, source: null, signs: [] }, extra || {});
const on = (id, lead_id, contact_id, part, first) => ({ id, lead_id, contact_id, part, connect_first: first !== false, created_at: ago(20) });
const step = (id, lead_id, title, d) => ({ id, lead_id, contact_id: null, title, due_at: noon(d), done_at: null, created_at: ago(5) });
const pic = (id, own, p, extra) => Object.assign({ id, property_id: null, contact_id: null, kind: 'Photo', title: '', name: 'photo.jpg', path: p, thumb_path: p, bucket: 'property-files', mime_type: 'image/svg+xml', size: 900, archived_at: null, shared_at: null, created_at: ago(8), updated_at: ago(8), source: 'uploaded' }, own, extra || {});
const seed = () => { const docs = [pic('D1', { contact_id: 'C1' }, 'people/C1/photos/p1.jpg', { title: 'Ana at the market' }), pic('D2', { contact_id: 'C1' }, 'people/C1/photos/p2.jpg', { title: 'Ana, older photo', created_at: ago(30) }), pic('D3', { property_id: 'R3' }, 'R3/photos/p1.jpg'), pic('D4', { property_id: 'R4' }, 'R4/photos/p1.jpg'),
  pic('D5', { property_id: 'R5' }, 'R5/photos/p1.jpg'), pic('D6', { contact_id: 'C6' }, 'people/C6/photos/p1.jpg'), pic('D7', { property_id: 'P1' }, 'P1/photos/p1.jpg'), pic('D8', { property_id: 'R6' }, 'R6/photos/p1.jpg')];
return {
  properties: [place('R1', ''), place('R2', '14 Example Street, Mornington, Dunedin'), place('R3', '3 Sample Road, Saint Clair, Dunedin'), place('R4', ''), place('R5', '22 Example Esplanade, Brighton, Dunedin'), place('R6', '8 Invented Lane, Mornington, Dunedin'), place('R7', '5 Closed Close, Brighton, Dunedin'),
    place('R8', '9 Became Street, Mosgiel, Dunedin', { profile_only: false }), place('P1', '1 File Street, Mosgiel, Dunedin', { profile_only: false, stage: 'live' }), place('P2', '2 File Street, Mosgiel, Dunedin', { profile_only: false })],
  crm_contacts: [person('C1', 'Ana Sample'), person('C2', 'Ben Invented'), person('C3', 'Cass Madeup', { relationship: 'contact', how_met: 'open_home', created_at: ago(3) }), person('C4', 'Dev Example', { relationship: 'client', how_met: 'referral', created_at: ago(200) }), person('C5', 'Eve Fakename', { relationship: 'contact', created_at: ago(100) }), person('C6', 'Gus Pretend', { how_met: 'letter' })],
  crm_contact_methods: [{ id: 'M1', contact_id: 'C1', kind: 'mobile', value: '021 555 0101', value_norm: '0215550101', is_primary: true, source: 'tim', created_at: ago(40) }, { id: 'M2', contact_id: 'C3', kind: 'email', value: 'cass@example.com', value_norm: 'cass@example.com', is_primary: true, source: 'tim', created_at: ago(3) }],
  crm_tags: [{ id: 'T1', name: 'Church', created_at: ago(50) }, { id: 'T2', name: 'Gym', created_at: ago(50) }, { id: 'T3', name: 'Choir', created_at: ago(50) }],
  crm_contact_tags: [{ contact_id: 'C3', tag_id: 'T1', created_at: ago(2) }, { contact_id: 'C3', tag_id: 'T3', created_at: ago(2) }, { contact_id: 'C1', tag_id: 'T2', created_at: ago(2) }, { contact_id: 'C5', tag_id: 'T2', created_at: ago(2) }],
  crm_property_links: [{ id: 'I1', contact_id: 'C3', property_id: 'P1', role: 'open_home_attendee', is_current: true, started_on: day(-10), ended_on: null, source: 'tim', created_at: ago(10) }, { id: 'I2', contact_id: 'C5', property_id: 'P1', role: 'enquirer', is_current: true, started_on: day(-15), ended_on: null, source: 'tim', created_at: ago(15) },
    { id: 'I3', contact_id: 'C3', property_id: 'R5', role: 'viewing', is_current: true, started_on: day(-20), ended_on: null, source: 'tim', created_at: ago(20) }, { id: 'O1', contact_id: 'C4', property_id: 'P1', role: 'owner', is_current: true, started_on: null, ended_on: null, source: 'tim', created_at: ago(200) }],
  // Dev is on two files (one tile); Fay is on a file with no person record (she still shows)
  property_people: [{ id: 'PP1', property_id: 'P1', contact_id: 'C4', position: 1, legal_name: 'Dev Example', pref_name: '', role: 'owner', email: '', phone: '' }, { id: 'PP2', property_id: 'P2', contact_id: 'C4', position: 1, legal_name: 'Dev Example', pref_name: '', role: 'owner', email: '', phone: '' }, { id: 'PP3', property_id: 'P2', contact_id: null, position: 2, legal_name: 'Fay Onfile', pref_name: '', role: 'owner', email: '', phone: '' }],
  person_links: [{ id: 'PL1', source: 'property_people', source_id: 'PP1', contact_id: 'C4', property_id: 'P1', role: 'owner', matched_by: 'name', created_at: ago(200) }, { id: 'PL2', source: 'property_people', source_id: 'PP2', contact_id: 'C4', property_id: 'P2', role: 'owner', matched_by: 'name', created_at: ago(200) }],
  leads: [
    lead('L1', 'seller', { property_id: 'R1', contact_id: 'C1', source: 'referral', created_at: ago(30) }),                                              // Ana, selling, address not known
    lead('L2', 'buyer', { contact_id: 'C1', place: 'Three bedrooms in Mornington', source: 'referral', created_at: ago(12) }),                                      // Ana, also buying: one tile, "+ 1 more"
    lead('L3', 'seller', { property_id: 'R2', place: '', source: 'spotted', signs: ['skip'], created_at: ago(2) }),                                       // a place, no owner
    lead('L4', 'seller', { property_id: 'R3', source: 'online', created_at: ago(25) }),                                                                   // overdue
    lead('L5', 'seller', { property_id: 'R4', place: 'Over the road from Brighton Beach, next to the chapel', source: 'letter', signs: ['vacant'], created_at: ago(6) }),   // only a description
    lead('L6', 'seller', { property_id: 'R5', contact_id: 'C2', source: 'letter', created_at: ago(50) }),
    lead('L7', 'buyer', { contact_id: 'C6', place: '', came_from: 'Golden Letters, spring round', created_at: ago(4) }),                                   // a note, no source
    lead('L8', 'seller', { property_id: 'R6', came_from: 'Trade Me', signs: ['scaffolding', 'painting'], created_at: ago(60) }),                             // a note, no source
    lead('L9', 'seller', { property_id: 'R7', status: 'closed', closed_reason: 'no_reply', closed_at: ago(7), source: 'letter', created_at: ago(70) }),
    lead('L10', 'seller', { property_id: 'R8', contact_id: 'C4', source: 'referral', became_file_at: ago(9), created_at: ago(90) })],
  lead_people: [on('Q1', 'L1', 'C1', 'owner'), on('Q2', 'L2', 'C1', 'buyer'), on('Q3', 'L6', 'C2', 'owner'), on('Q4', 'L7', 'C6', 'buyer'), on('Q5', 'L10', 'C4', 'owner'), on('Q6', 'L6', 'C5', 'co_owner', false)],
  crm_tasks: [step('K1', 'L3', 'Call', 9), step('K2', 'L4', 'Second visit', -4), step('K3', 'L6', 'Call', 3), step('K4', 'L1', 'Send the area report', 0)],
  crm_communications: [{ id: 'CM1', channel: 'call', direction: 'out', occurred_at: ago(15), summary: 'Rang', created_at: ago(15) }], crm_communication_links: [{ id: 'CL1', communication_id: 'CM1', contact_id: 'C2', lead_id: 'L6', created_at: ago(15) }],
  crm_contact_changes: [], crm_profiles: [], crm_relationships: [], for_sale_homes: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], prelistings: [], property_offers: [], appraisal_views: [], record_shelf: [], property_notes: [], property_forms: [], cancellation_requests: [], prior_agency_notices: [],
  property_documents: docs, property_document_events: [], storage_objects: Object.fromEntries(docs.map(d => [d.path, { bucket: 'property-files', mime: 'image/svg+xml', size: 900 }])) }; };

// a page on the portal: o { width, scheme, scale, seed, errs }
async function open(b, o) {
  const phone = o.width < 700, ctx = await b.newContext({ viewport: { width: o.width || 390, height: phone ? 844 : 900 }, colorScheme: o.scheme || 'light', hasTouch: phone, isMobile: phone, deviceScaleFactor: o.scale || 1 }); ctx.setDefaultTimeout(8000);
  // nothing leaves the test: an address not answered below (the live Supabase project, portal.dunnerstunner.co.nz) gets a plain 404, and is noted in T.out
  const out = []; await ctx.route('**/*', r => { out.push(r.request().url()); return r.fulfill({ status: 404, body: '' }); });
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
  await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  // 107: Leaflet from this repository, and a street map drawn here (never the real one: anything asked of a LINZ address is a fault)
  await ctx.route(PK + '/onboarding/assets/leaflet/**', r => { const f = path.join(__dirname, '..', 'assets', 'leaflet', path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) && !(o.net || {}).noLeaflet ? r.fulfill({ contentType: f.endsWith('.css') ? 'text/css' : 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: read(f) }) : r.fulfill({ status: 404, body: '' }); });
  await ctx.route('https://tiles.example.test/**', r => (o.net || {}).noTiles ? r.fulfill({ status: 500, body: '' }) : r.fulfill({ contentType: 'image/svg+xml', body: TILE }));
  await ctx.route(/linz\.govt\.nz/, r => { o.errs.push('the real LINZ map was asked for'); return r.abort(); });
  await ctx.addInitScript(art => { window.__repoBlobs = Object.fromEntries(Object.entries(art).map(([k, s]) => [k, new Blob([s], { type: 'image/svg+xml' })])); }, ART);
  const p = await ctx.newPage(), errs = o.errs, tag = (o.scheme || '') + (o.width || '');
  p.on('pageerror', e => errs.push(`${tag} page: ${e.message}`)); p.on('dialog', d => d.accept());
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push(`${tag} console: ${m.text().slice(0, 300)}`); });
  const T = { ctx, p, out, wait: ms => p.waitForTimeout(ms || 500) };
  T.go = async (a, ms) => { await p.goto(PB + a); await T.wait(ms || 900); };
  T.db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  T.rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args || {}]);
  T.txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  T.all = s => p.$$eval(s, l => l.map(e => e.textContent.replace(/\s+/g, ' ').trim()));
  T.side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  T.has = async s => !!(await p.$(s));
  await p.goto(PB);
  await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [(o.seed || seed)(), AGENT]);
  return T;
}
module.exports = { open, seed, place, person, lead, on, step, pic, ago, day, nz, PB, PK, AGENT };
