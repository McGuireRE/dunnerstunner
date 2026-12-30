// 115: the invented world the Professionals page is tried in (professionals.test.js, and its pictures): the people of tiles-help.js, with lawyers,
// agents and trades beside them. Nobody, no firm and no number here is real. Not a test itself (run-all.js reads *.test.js only).
const H = require('./tiles-help.js');
const reg = { source: 'nzls', first_seen: H.day(-60), last_seen: H.day(-19), gone_at: null, created_at: H.ago(60), updated_at: H.ago(19) }, rea = Object.assign({}, reg, { source: 'rea' });
const firm = (id, name, phone) => Object.assign({ id, name, phone: phone || '', address: '1 Example Street, Dunedin', postal_address: '' }, reg);
const law = (id, name, firm_id, areas, x) => Object.assign({ id, name, firm_id, areas: areas || [], property_section: false, accredited: false, phone: '', email: '', address: '', postal_address: '' }, reg, x || {});
const office = (id, agency, office_, company) => Object.assign({ id, agency, office: office_, company: company || agency + ' Limited' }, rea);
const agent = (id, name, agency_id, x) => Object.assign({ id, name, agency_id, licence_number: '9990' + id.slice(1) }, rea, x || {});
const pro = (id, contact_id, x) => Object.assign({ id, contact_id, lawyer_id: null, licensee_id: null, trades: [], why: '', starred_at: null, position: null, firm_seen: null, gone_seen: null, made_key: null, copied: [], created_at: H.ago(5), updated_at: H.ago(5) }, x);
const known = (id, name, business, x) => H.person(id, name, Object.assign({ relationship: 'contact', organisation_name: business || null, created_at: H.ago(5), lead_source: 'professional' }, x || {}));
const way = (id, contact_id, kind, value, x) => Object.assign({ id, contact_id, kind, value, value_norm: kind === 'email' ? value.toLowerCase() : value.replace(/[^0-9+]/g, ''), label: 'Work', is_primary: true, got: 'given', source: 'tim', created_at: H.ago(5) }, x || {});
const svg = b => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300">${b}</svg>`;
const ART = { 'people/K1/photos/p1.jpg': svg('<rect width="400" height="300" fill="#D8C3A5"/><path d="M80 300q120-150 240 0Z" fill="#33464E"/><circle cx="200" cy="130" r="62" fill="#B98462"/><path d="M138 125q62-95 124 0q-62-40-124 0Z" fill="#2F2420"/>'),
  'people/K3/photos/p1.jpg': svg('<rect width="400" height="300" fill="#D9E4E2"/><path d="M0 240H400V300H0Z" fill="#A8B58A"/><path d="M80 240V130L200 50 320 130V240M140 240V90M200 240V50M260 240V90M80 130H320M80 185H320" stroke="#B98A52" stroke-width="13" fill="none"/>') };
function seed() {
  const s = H.seed();
  s.law_firms = [firm('F1', 'Example and Co Law', '03 555 0100'), firm('F2', 'Sample Legal', '03 555 0200'), firm('F3', 'Invented Family Law'), firm('F4', 'Testcase IP')];
  s.lawyers = [law('W1', 'Ari Example', 'F1', ['Property', 'Trusts and estates'], { phone: '021 555 0201', email: 'ari@example.com' }), law('W2', 'Bea Sample', 'F2', ['Property'], { property_section: true, phone: '03 555 0202', email: 'bea@example.com' }), law('W3', 'Cole Madeup', 'F2', ['Property', 'Company/Commercial']),
    law('W4', 'Dara Invented', 'F3', ['Family'], { phone: '027 555 0204' }), law('W5', 'Eli Pretend', 'F1', ['Relationship property', 'Family']), law('W6', 'Fern Testcase', 'F4', ['Intellectual property'], { email: 'fern@example.com' }), law('W7', 'Gil Placeholder', null, []),
    ...['Hal', 'Ida', 'Jem', 'Kaz', 'Lil', 'Moe', 'Nat', 'Oli'].map((n, i) => law('W1' + i, n + ' Fakelaw', 'F2', ['Property'])), law('W30', 'Gone Fakelaw', 'F2', ['Property'], { gone_at: H.ago(30) })];
  s.agencies = [office('G1', 'Sample Realty', 'City'), office('G2', 'Example Homes', 'South'), office('G3', 'McGuire Real Estate', 'Dunedin', 'McGuire Real Estate Limited')];
  s.licensees = [agent('A1', 'Hana Notreal', 'G1'), agent('A2', 'Ivo Sample', 'G1'), agent('A3', 'Jude Example', 'G2'), agent('A4', 'Our Fakeagent', 'G3')];
  s.licensee_details = [{ licensee_id: 'A1', agency_id: 'G1', phone: '027 555 0301', email: 'hana@example.com', page_url: 'https://sample-realty.example/team/hana', read_on: H.day(-2), own_phone: null, own_email: null }, { licensee_id: 'A3', agency_id: 'G1', phone: '027 555 0303', email: 'jude@example.com', page_url: 'https://sample-realty.example/team/jude', read_on: H.day(-9), own_phone: null, own_email: null }];
  s.lawyer_area_ideas = [{ id: 'I71', lawyer_id: 'W7', area: 'Employment', page_url: 'https://placeholder.example/people', read_on: H.day(-1), answer: null, added: false }, { id: 'I72', lawyer_id: 'W7', area: 'Conveyancing', page_url: 'https://placeholder.example/people', read_on: H.day(-1), answer: null, added: false }];
  s.directory_corrections = []; s.directory_runs = [{ id: 'U1', list: 'lawyers', source: 'nzls', gathered_on: H.day(-19), is_full: true, run_at: H.ago(19) }, { id: 'U2', list: 'agents', source: 'rea', gathered_on: H.day(-19), is_full: true, run_at: H.ago(19) }]; s.tap_list_extras = [];
  // K1 a starred lawyer with a photo; K3 and K4 starred trades; K5 a trade who is also selling a home (Ben, C2, has a lead); K6 a trade with no star
  s.crm_contacts.push(known('K1', 'Ari Example'), known('K3', 'Kit Mockup', 'Mockup Builders'), known('K4', 'Max Pretendpaint', 'Pretend Painting'), known('K6', 'Nia Testroof', 'Testcase Roofing'));
  s.crm_contact_methods.push(way('KM3', 'K3', 'mobile', '021 555 0403'), way('KM4', 'K4', 'mobile', '021 555 0404'), way('KM5', 'K4', 'email', 'max@example.com'), way('KM6', 'K6', 'phone', '03 555 0406'));
  s.professionals = [pro('O1', 'K1', { lawyer_id: 'W1', starred_at: H.ago(4), why: 'Quick, and explains things plainly.', firm_seen: 'F1' }), pro('O3', 'K3', { trades: ['Builders'], starred_at: H.ago(4), why: 'Turns up when they say they will.', position: 1 }), pro('O4', 'K4', { trades: ['Painters'], starred_at: H.ago(3), why: 'Tidy, and good at a quick freshen-up before photos.', position: 2 }),
    pro('O5', 'C2', { trades: ['Handymen'] }), pro('O6', 'K6', { trades: ['Roofers'] })];
  const docs = [H.pic('KD1', { contact_id: 'K1' }, 'people/K1/photos/p1.jpg'), H.pic('KD3', { contact_id: 'K3' }, 'people/K3/photos/p1.jpg')]; s.property_documents.push(...docs); docs.forEach(d => { s.storage_objects[d.path] = { bucket: 'property-files', mime: 'image/svg+xml', size: 900 }; });
  return s;
}
async function open(b, o) { const T = await H.open(b, Object.assign({ seed }, o)); await T.ctx.addInitScript(art => { Object.entries(art).forEach(([k, s]) => { window.__repoBlobs[k] = new Blob([s], { type: 'image/svg+xml' }); }); }, ART); return T; }
// the + on Trades drops a menu: someone, or a category
const plus = async (p, what = 'Someone you recommend') => { await p.click('#prosPage .add-btn'); await p.click(`.add-menu button >> text=${what}`); };
module.exports = Object.assign({}, H, { seed, open, plus });
