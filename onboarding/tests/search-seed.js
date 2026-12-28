// Made-up people and places for the search bar's page test and its pictures (114). Not a test itself.
const K = require('./diary-kit.js'), { ID } = K;
const u = n => `${String(n).repeat(8)}-${String(n).repeat(4)}-4${String(n).repeat(3)}-8${String(n).repeat(3)}-${String(n).repeat(12)}`;
const X = { AP: 'a1a1a1a1-a1a1-4a1a-8a1a-a1a1a1a1a1a1', FV: 'b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2', RM: 'c3c3c3c3-c3c3-4c3c-8c3c-c3c3c3c3c3c3', LAW: 'd4d4d4d4-d4d4-4d4d-8d4d-d4d4d4d4d4d4', FIRM: 'e5e5e5e5-e5e5-4e5e-8e5e-e5e5e5e5e5e5', LAW2: 'f6f6f6f6-f6f6-4f6f-8f6f-f6f6f6f6f6f6', D1: u(7), D2: u(8), D3: u(9), CMP: 'abababab-abab-4bab-8bab-abababababab' };
function seed() {
  const s = K.seed(), t = new Date().toISOString(), ago = n => new Date(Date.now() - n * 864e5).toISOString(), day = t.slice(0, 10);
  s.crm_contacts[0].notes = 'Prefers a text to a call. Asked twice about the heat pump.';
  s.crm_contact_methods = [{ id: 'M1', contact_id: ID.JO, kind: 'mobile', value: '021 555 0147', created_at: t }];
  s.crm_communications.push({ id: X.D1, channel: 'meeting', direction: 'internal', occurred_at: ago(4), summary: 'At the kitchen table: the heat pump is two years old, and the grandchildren love the garden.', source: 'diary', created_at: ago(4) },
    { id: X.D2, channel: 'call', direction: 'internal', occurred_at: ago(12), summary: 'Must have heat pumps and off-street parking.', source: 'diary', created_at: ago(12) },
    { id: X.D3, channel: 'note', direction: 'internal', occurred_at: ago(20), summary: 'Somebody at the market asked about a heat pump. No name.', source: 'diary', created_at: ago(20) });
  s.crm_communication_links.push({ id: 'K2', communication_id: X.D1, contact_id: ID.JO, role: 'about' }, { id: 'K3', communication_id: X.D1, property_id: ID.P12, role: 'about' }, { id: 'K4', communication_id: X.D2, contact_id: ID.ARI, role: 'about' });
  s.diary_personal = [{ id: 'DP1', communication_id: X.D1, client_key: u(1), body: 'Zebra words kept apart', at: t, by: 'x' }];
  s.first_visits = [{ id: X.FV, property_id: ID.P12, notes: 'Heat pump in the lounge. The wood burner wants checking before photos.', started_at: ago(30), created_at: ago(30), updated_at: ago(30) }];
  s.property_rooms = [{ id: X.RM, property_id: ID.P12, first_visit_id: X.FV, base: 'bedroom', label: 'Bedroom 2', notes: 'Afternoon sun, and its own small heat pump.', features: [], updated_at: ago(30), created_at: ago(30) }];
  s.crm_tasks = [{ id: 'T1', title: 'Ring about the heat pump service', contact_id: ID.JO, property_id: ID.P12, due_at: new Date(Date.now() + 9 * 864e5).toISOString(), created_at: t, updated_at: t }];
  s.appraisal_views = [{ id: X.AP, property_id: ID.P12, title: 'Appraisal', address: '12 Example Street, Testville', prepared_for: 'Jo Sample', status: 'draft', sections: [{ type: 'heading', text: 'What buyers will love' }, { type: 'para', text: 'A warm home, with a heat pump in the lounge & <i>sun</i> all day.' }], fields: {}, setup: {}, private_notes: 'Added a little for the heat pump. Secretpricing words.', created_at: ago(8), updated_at: ago(8) }];
  s.appraisal_comps = []; s.property_documents = [{ id: 'DOC1', property_id: ID.P12, kind: 'LIM report', name: 'lim.pdf', title: 'LIM for Example Street', path: 'x/lim.pdf', created_at: ago(3) }];
  s.law_firms = [{ id: X.FIRM, name: 'Imaginary Law', phone: '03 555 0188', address: '', postal_address: '', source: 'nzls', first_seen: day, last_seen: day }];
  s.lawyers = [['Morgan Placeholder', X.LAW], ['Riley Placeholder', X.LAW2]].map(([name, id]) => ({ id, name, firm_id: X.FIRM, areas: ['Property'], property_section: true, accredited: false, phone: '', email: 'made-up@example.com', address: '', postal_address: '', source: 'nzls', first_seen: day, last_seen: day }));
  s.market_sales = [1, 2, 3].map(n => ({ id: 'S' + n, suburb: 'Pumpville', sold_on: ago(40).slice(0, 10), price: 500000 + n, address: n + ' Heat Pump Lane', source: 'other', source_ref: 'M' + n, gathered_at: t, created_at: t, updated_at: t, left_out: false }));
  return s;
}
module.exports = { K, ID, X, seed };
