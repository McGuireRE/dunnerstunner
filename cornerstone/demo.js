// Demo mode (?demo): a made-up church so the app can be looked at without signing in. Nothing here is real and nothing is saved.
// It also copies the database's access rules closely enough that each made-up person sees what a real one would.
window.CS_DEMO = (function () {
  const uid = () => 'x' + Math.random().toString(36).slice(2, 10);
  let D = null, as = 'p1';
  const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
  const add = (d, n) => { const x = new Date(d + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10) };
  function build() {
    const t = today(), dow = new Date(t + 'T12:00:00Z').getUTCDay(), sun = n => add(t, ((7 - dow) % 7) + 7 * n);
    const P = [['p1', 'Alex', 'webmaster'], ['p2', 'Bea', 'admin'], ['p3', 'Cam', 'member'], ['p4', 'Dee', 'member'], ['p5', 'Eli', 'member'], ['p6', 'Fern', 'member'], ['p7', 'Gus', 'member'], ['p8', 'Hana', 'member']];
    const G = [['service', 'Sunday service', 10, true, 'Speaker and service lead'], ['music', 'Music', 20, true, 'Singers and musicians'], ['tech', 'Sound and slides', 30, true, null],
      ['hospitality', 'Communion and morning tea', 40, true, null], ['kids', "Children's ministry", 50, true, "Creche and kids' programme. Current police vetting is needed."],
      ['carpark', 'Car park', 60, true, null], ['building', 'Building care', 70, false, 'Cleaning the church building and the hall'], ['foodshare', 'Foodshare', 80, false, 'Food parcels for the community'], ['finance', 'Finance and admin', 90, false, null]];
    const R = [['lead', 'Lead', 1, 'music'], ['chooser', 'Song chooser', 2, 'music'], ['sound', 'Sound', 3, 'tech'], ['slides', 'Slides', 4, 'tech'], ['mic1', 'Mic 1', 5, 'music'], ['guitar', 'Guitar', 8, 'music'], ['piano', 'Piano', 9, 'music'],
      ['speaker', 'Speaker', 13, 'service'], ['service_lead', 'Service lead', 14, 'service'], ['communion', 'Communion setup', 20, 'hospitality'], ['morning_tea', 'Morning tea', 21, 'hospitality'],
      ['creche', 'Creche', 30, 'kids', true], ['kids_lead', "Kids' programme leader", 31, 'kids', true], ['kids_help', "Kids' helper", 32, 'kids', true], ['carpark', 'Car park', 40, 'carpark'],
      ['clean_main', 'Church building clean', 50, 'building'], ['clean_hall', 'Hall clean', 51, 'building'], ['food_pickup', 'Food pickup', 60, 'foodshare'], ['food_pack', 'Parcel packing', 61, 'foodshare']];
    const loc = [{ id: 'l1', name: 'Church building', address: '1 Example Street', notes: null, active: true }, { id: 'l2', name: 'Church hall', address: null, notes: null, active: true }, { id: 'l3', name: 'Car park', address: null, notes: null, active: true }];
    const sv = [-2, -1, 0, 1, 2, 3].map((n, i) => ({ id: 's' + i, date: sun(n), kind: 'sunday', title: null, passage: n >= 0 ? 'Psalm ' + (23 + n) : null, notes: n == 1 ? 'School holidays' : null, songs_confirmed_at: null, group_id: null, location_id: 'l1', start_time: '10:00:00', end_time: null }));
    sv.push({ id: 's9', date: add(sun(2), 5), kind: 'special', title: 'Carols evening', passage: null, notes: null, songs_confirmed_at: null, group_id: null, location_id: 'l2', start_time: '19:00:00', end_time: null });
    [0, 1, 2].forEach(n => sv.push({ id: 'c' + n, date: add(sun(n), -1), kind: 'special', title: 'Weekly clean', passage: null, notes: null, songs_confirmed_at: null, group_id: 'building', location_id: 'l1', start_time: null, end_time: null }));
    [0, 1].forEach(n => sv.push({ id: 'f' + n, date: add(sun(n), -3), kind: 'special', title: 'Foodshare day', passage: null, notes: null, songs_confirmed_at: null, group_id: 'foodshare', location_id: 'l2', start_time: '15:30:00', end_time: '17:00:00' }));
    const sl = []; const put = (s, r, p) => sl.push({ id: uid(), service_id: s, role_id: r, person_id: p });
    put('s2', 'lead', 'p4'); put('s2', 'mic1', 'p1'); put('s2', 'piano', 'p5'); put('s2', 'sound', 'p7'); put('s2', 'speaker', 'p2'); put('s2', 'service_lead', 'p1'); put('s2', 'communion', 'p5'); put('s2', 'morning_tea', 'p8'); put('s2', 'creche', 'p4'); put('s2', 'kids_lead', 'p3'); put('s2', 'carpark', 'p7');
    put('s3', 'lead', 'p1'); put('s3', 'guitar', 'p3'); put('s3', 'speaker', 'p2'); put('s3', 'morning_tea', 'p5'); put('s3', 'kids_lead', 'p3'); put('s3', 'carpark', 'p1');
    put('s4', 'lead', 'p4'); put('s4', 'piano', 'p5');
    put('c0', 'clean_main', 'p7'); put('c1', 'clean_main', 'p1'); put('c1', 'clean_hall', 'p8'); put('f0', 'food_pickup', 'p8'); put('f0', 'food_pack', 'p1'); put('f0', 'food_pack', 'p6');
    const pr = []; const can = (p, ...rs) => rs.forEach(r => pr.push({ person_id: p, role_id: r }));
    can('p1', 'lead', 'mic1', 'service_lead', 'carpark', 'clean_main', 'food_pack'); can('p2', 'speaker', 'service_lead'); can('p3', 'guitar', 'kids_lead', 'creche', 'kids_help');
    can('p4', 'lead', 'mic1', 'creche', 'kids_help'); can('p5', 'piano', 'communion', 'morning_tea'); can('p6', 'creche', 'kids_help', 'food_pack', 'mic1'); can('p7', 'sound', 'slides', 'carpark', 'clean_main', 'clean_hall'); can('p8', 'morning_tea', 'food_pickup', 'food_pack', 'clean_hall');
    const songs = [['g1', 'Morning Light', 'D', 'modern'], ['g2', 'Old Hundredth', 'G', 'old'], ['g3', 'River Song', 'A', 'modern'], ['g4', 'Abide', 'Eb', 'old'], ['g5', 'Steadfast', 'C', 'modern'], ['g6', 'Harvest Hymn', 'F', 'old'], ['g7', 'New Mercies', 'E', 'modern']];
    const pk = []; const pick = (s, g, i, b = 1) => pk.push({ id: uid(), service_id: s, song_id: g, position: i, bracket: b, key: null });
    pick('s0', 'g1', 1); pick('s0', 'g2', 2); pick('s1', 'g3', 1); pick('s1', 'g4', 2); pick('s2', 'g5', 1); pick('s2', 'g7', 2); pick('s2', 'g4', 1, 2);
    const sop = (id, title, g, body, aud = 'all') => ({ id, title, group_id: g, audience: aud, body, author: null, active: true, updated_at: new Date().toISOString(), updated_by: 'p8' });
    return {
      people: P.map(p => ({ id: p[0], name: p[1], level: p[2], active: true, phone: null, left_on: null })), person_emails: P.map(p => ({ email: p[1].toLowerCase() + '@example.com', person_id: p[0] })),
      groups: G.map(g => ({ id: g[0], name: g[1], sort: g[2], on_sunday: g[3], blurb: g[4], active: true })), roles: R.map(r => ({ id: r[0], label: r[1], sort: r[2], grp: r[3], needs_vetting: !!r[4], active: true })),
      group_leaders: [{ group_id: 'kids', person_id: 'p3' }, { group_id: 'building', person_id: 'p3' }, { group_id: 'foodshare', person_id: 'p8' }],
      offices: [{ person_id: 'p5', office: 'treasurer' }, { person_id: 'p8', office: 'sop_editor' }, { person_id: 'p2', office: 'hall_bookings' }],
      locations: loc, person_roles: pr, services: sv, slots: sl, away: [{ id: 'a1', person_id: 'p6', from_date: sun(1), to_date: sun(1), note: 'Camping' }],
      songs: songs.map(g => ({ id: g[0], title: g[1], key: g[2], era: g[3], preferred: true, sheet_url: null, active: true })), service_songs: pk,
      swaps: [{ id: 'w1', slot_id: sl.find(s => s.service_id == 's3' && s.role_id == 'kids_lead').id, requested_by: 'p3', note: 'Away that weekend', status: 'open', covered_by: null, created_at: new Date().toISOString() }],
      app_settings: [],
      sops: [sop('o1', 'Cleaning the church building', 'building', 'A made-up example.\n\n1. Vacuuming. The vacuum is in the kitchen cupboard. Vacuum weekly.\n\n2. Toilets. Clean weekly, restock toilet paper and hand soap.\n\n3. Rubbish. Empty both kitchen bins. Fresh bags are in the kitchen cupboard.\n\n4. Supplies. Flag anything running low on the Supplies page.'),
        sop('o2', 'Morning tea', 'hospitality', 'A made-up example.\n\n1. Check the morning tea cupboard for low supplies.\n2. Urn on by 9.30 am.\n3. Always put out some rice crackers.\n4. Keep receipts and lodge them on the Supplies page.'),
        sop('o3', 'Creche sign-in and sign-out', 'kids', 'A made-up example.\n\nEvery child is signed in by a parent and signed out to the same parent. Two vetted adults in the room at all times.'),
        sop('o4', 'Foodshare day', 'foodshare', 'A made-up example.\n\nPickup at 3.30 pm. Check chilled food is cold on arrival. Parcels packed by 4.30 pm.'),
        sop('o5', 'Paying invoices', 'finance', 'A made-up example. Only the finance team sees this one.', 'group')],
      sop_roles: [{ sop_id: 'o1', role_id: 'clean_main' }, { sop_id: 'o2', role_id: 'morning_tea' }, { sop_id: 'o3', role_id: 'creche' }, { sop_id: 'o3', role_id: 'kids_help' }, { sop_id: 'o4', role_id: 'food_pickup' }, { sop_id: 'o4', role_id: 'food_pack' }],
      sop_files: [],
      vetting: [{ id: 'v1', person_id: 'p3', name: 'Cam Example', processed_on: add(t, -400), note: null }, { id: 'v2', person_id: 'p4', name: 'Dee Example', processed_on: add(t, -1050), note: null },
        { id: 'v3', person_id: 'p6', name: 'Fern Example', processed_on: add(t, -1300), note: null }, { id: 'v4', person_id: null, name: 'Gus Example', processed_on: add(t, -200), note: null }],
      supplies: [['Tea', 'hospitality', 'l1', 'Supermarket', null, false], ['Coffee', 'hospitality', 'l1', 'Supermarket', null, true], ['Rice crackers', 'hospitality', 'l1', 'Supermarket', 'Always some', false], ['Communion cups (box of 1000)', 'hospitality', 'l1', 'Bookshop', null, false],
        ['Toilet paper', 'building', 'l1', null, null, false], ['Hand soap', 'building', 'l1', null, null, false], ['Vacuum cleaner bags', 'building', 'l2', 'Appliance shop', null, true], ['Rubbish bags', 'building', 'l2', null, null, false]]
        .map((x, i) => ({ id: 'u' + i, name: x[0], group_id: x[1], location_id: x[2], buy_from: x[3], keep: x[4], note: null, low: x[5], low_at: x[5] ? new Date().toISOString() : null, low_by: x[5] ? 'p7' : null, active: true, sort: i })),
      receipts: [{ id: 'r1', person_id: 'p8', amount: 23.4, what: 'Biscuits and milk', purchased_on: add(t, -3), group_id: 'hospitality', file_path: null, file_name: null, status: 'submitted', reply: null, paid_at: null, created_at: new Date().toISOString() },
        { id: 'r2', person_id: 'p1', amount: 41, what: 'Cleaning supplies', purchased_on: add(t, -12), group_id: 'building', file_path: null, file_name: null, status: 'reimbursed', reply: null, paid_at: new Date().toISOString(), created_at: new Date().toISOString() }],
      bookings: [{ id: 'b1', location_id: 'l2', date: add(t, 6), start_time: '18:00:00', end_time: '22:00:00', title: 'Private hire: engagement party', contact: 'Example hirer, 021 000 000', notes: 'Hirer cleans up afterwards', created_by: 'p2' },
        { id: 'b2', location_id: 'l2', date: add(t, 9), start_time: '09:30:00', end_time: '11:30:00', title: 'Playgroup', contact: null, notes: null, created_by: 'p2' }]
    };
  }
  const meP = () => D.people.find(p => p.id == as), isAdmin = () => meP().level != 'member', isWeb = () => meP().level == 'webmaster';
  const office = o => D.offices.some(x => x.person_id == as && x.office == o);
  const leads = g => isAdmin() || D.group_leaders.some(l => l.group_id == g && l.person_id == as);
  const isLeader = () => isAdmin() || D.group_leaders.some(l => l.person_id == as);
  const inGroup = g => leads(g) || D.person_roles.some(x => x.person_id == as && (D.roles.find(r => r.id == x.role_id) || {}).grp == g);
  const editSop = g => isAdmin() || office('sop_editor') || (g && leads(g));
  const vetExp = pid => { const ds = D.vetting.filter(v => v.person_id == pid && v.processed_on).map(v => add(v.processed_on, 1096)); return ds.length ? ds.sort().pop() : null };
  const vetOk = (pid, date) => { const e = vetExp(pid); return !!e && e >= date };
  function guardSlot(row) { const r = D.roles.find(x => x.id == row.role_id), sv = D.services.find(x => x.id == row.service_id);
    if (r && r.needs_vetting && !vetOk(row.person_id, sv.date)) throw new Error(D.people.find(p => p.id == row.person_id).name + ' needs current police vetting before going on this duty') }
  const api = {
    get as() { return as }, set as(v) { as = v },
    async load() { D = D || build(); const o = JSON.parse(JSON.stringify(D)), t = today();
      o.sops = o.sops.filter(s => (s.active || editSop(s.group_id)) && (s.audience == 'all' || isAdmin() || office('sop_editor') || (s.audience == 'group' && s.group_id && inGroup(s.group_id))));
      if (!(isWeb() || office('vetting_agent'))) o.vetting = [];
      if (!(isWeb() || office('treasurer'))) o.receipts = o.receipts.filter(r => r.person_id == as);
      const vs = {}; D.people.forEach(p => { const e = vetExp(p.id); if (e && (isLeader() || isWeb() || office('vetting_agent') || p.id == as)) vs[p.id] = e < t ? 'expired' : e < add(t, 90) ? 'due' : 'current' });
      return [o, [as], vs] },
    async ins(t, row) { if (t == 'slots') guardSlot(row); const r = { id: row.id || uid(), ...row }; D[t].push(r); return r },
    async upd(t, m, p) { D[t].filter(r => Object.keys(m).every(k => r[k] === m[k])).forEach(r => Object.assign(r, p)) },
    async del(t, m) { D[t] = D[t].filter(r => !Object.keys(m).every(k => r[k] === m[k])) },
    async rpc(n, a) {
      if (n == 'request_cover') { const s = D.slots.find(x => x.id == a.p_slot); D.swaps.push({ id: uid(), slot_id: s.id, requested_by: s.person_id, note: a.p_note, status: 'open', created_at: new Date().toISOString() }) }
      if (n == 'take_cover') { const w = D.swaps.find(x => x.id == a.p_swap); if (w.status != 'open') throw new Error('Someone has already covered this'); const s = D.slots.find(x => x.id == w.slot_id);
        guardSlot({ ...s, person_id: a.p_as || as }); s.person_id = a.p_as || as; w.status = 'covered'; w.covered_by = a.p_as || as }
      if (n == 'cancel_cover') D.swaps.find(x => x.id == a.p_swap).status = 'cancelled';
      if (n == 'confirm_songs') D.services.find(x => x.id == a.p_service).songs_confirmed_at = new Date().toISOString();
      if (n == 'flag_supply') { const u = D.supplies.find(x => x.id == a.p_id); u.low = a.p_low; u.low_at = a.p_low ? new Date().toISOString() : null; u.low_by = a.p_low ? as : null } },
    async upload(path, file) { return path },
    async fileUrl(path) { return null }
  };
  return api;
})();
