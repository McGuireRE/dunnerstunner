// 121: what the People chart's test and pictures share: pipeline-time-help's invented world, with more people at each step. Names, streets and dates are made up.
// Not a test itself.
const H = require('./pipeline-time-help.js'), { ago, day, step, person, place, lead, on, line } = H;
const seed = () => { const s = H.seed(), add = (k, ...x) => { (s[k] = s[k] || []).push(...x); }; let n = 0;
  // o: [address, noted (days ago), relationship, connected (days ago), touches [[days ago, channel]], next [in days, what]]
  const one = (i, name, address, noted, o) => { o = o || {}; const c = 'C' + i, r = 'X' + i, l = 'G' + i; add('crm_contacts', person(c, name, Object.assign({ relationship: o.rel || 'lead', contact_since: o.since == null ? null : ago(o.since), created_at: ago(noted + 5) }, o.person)));
    add('properties', place(r, address, o.home)); add('leads', lead(l, 'seller', Object.assign({ property_id: r, contact_id: c, source: o.src || 'letter', created_at: ago(noted), connected_at: o.since == null ? null : ago(o.since) }, o.lead))); add('lead_people', on('N' + i, l, c, 'owner'));
    if (o.next) add('crm_tasks', step('S' + i, l, o.next[1], o.next[0]));
    (o.made || []).forEach(([d, ch, about]) => { const m = 'E' + (++n); add('crm_communications', { id: m, channel: ch || 'call', direction: 'out', occurred_at: ago(d), summary: '', created_at: ago(d) }); add('crm_communication_links', Object.assign({ id: 'F' + n, communication_id: m, contact_id: c, lead_id: null, property_id: null, role: 'about', created_at: ago(d) }, about || {})); }); };
  one(21, 'Cara Madeup', '3 Pretend Terrace, Mornington, Dunedin', 55, { rel: 'contact', since: 46, made: [[50, 'letter'], [46]], src: 'referral' });
  one(22, 'Erin Placeholder', '12 Sample Crescent, Roslyn, Dunedin', 60, { rel: 'contact', since: 52, made: [[58], [52, 'meeting'], [30], [9, 'sms']], next: [1, 'Coffee, talk dates'], src: 'relationship' });
  s.property_timelines.push(line('X22', 2, { 1: [-60, -30, true], 2: [-30, null, true] }, { target_kind: 'sold', target_date: day(50), created_at: ago(30) }).t);
  one(23, 'Finn Nowhere', '7 Sample Street, Mosgiel, Dunedin', 30, { made: [[27, 'letter'], [13, 'door_knock']], next: [9, 'Second letter'] }); add('crm_contacts', person('C24', 'Gita Nowhere')); add('lead_people', on('N24', 'G23', 'C24', 'co_owner', false));
  one(25, 'Hugo Example', '21 Invented Avenue, Musselburgh, Dunedin', 48, { rel: 'contact', made: [[48, 'event'], [18]], next: [17, 'Ring to say hello'], src: 'event' });
  one(26, 'Ivy Pretend', '5 Example Crescent, Waverley, Dunedin', 9, { rel: 'contact', since: 9, made: [[9]], next: [-1, 'Send the area report'], src: 'phone' }); add('crm_contact_methods', { id: 'M26', contact_id: 'C26', kind: 'mobile', value: '021 555 0126', value_norm: '0215550126', is_primary: true, source: 'tim', created_at: ago(9) });
  one(27, 'Jack Sample', '88 Madeup Street, Waverley, Dunedin', 36, { made: [[29]], src: 'online' }); add('properties', place('X37', '90 Madeup Street, Waverley, Dunedin')); add('leads', lead('G37', 'seller', { property_id: 'X37', contact_id: 'C27', source: 'online', created_at: ago(20) })); add('lead_people', on('N37', 'G37', 'C27', 'owner'));
  one(28, 'Kim Secret', '1 Quiet Lane, Waverley, Dunedin', 20, { person: { status: 'do_not_contact' }, made: [[15]] });
  one(29, 'Lou Backagain', '31 Example Rise, Kew, Dunedin', 45, { rel: 'contact', since: 40, made: [[40]], next: [4, 'Drop off sales nearby'], home: { profile_only: false, stage: 'appraisal' }, lead: { became_file_at: ago(20) } });
  s.property_timelines.push(line('X29', 2, {}, { stage_at: ago(3), created_at: ago(45) }).t);
  one(30, 'Mia Further', '32 Example Rise, Kew, Dunedin', 45, { rel: 'contact', since: 40, made: [[40]] }); s.property_timelines.push(line('X30', 3, {}, { stage_at: ago(3), created_at: ago(45) }).t);
  return s; };
module.exports = Object.assign({}, H, { seed, open: (b, o) => H.open(b, Object.assign({ seed, people: true }, o)) });
