// 081 beside the jobs that go live before it, against the mock database with the invented world in tiles-help.js.
//   the picture   a home's photos have one order (082): its tile on Leads, and on People for someone met through it, shows its main photo, asks
//                 for the small preview and not the full photo; the newest while no order is set; a picture he picked comes first, and once
//                 that is removed the main photo again.
//   joined goals  a goal closed as joined to another (097) says so on its tile, in the List view, and is never asked for a source.
//   doubles       joining two people, two homes or two goals (097) keeps the tags, the interests (the later date), the picked picture, the source and
//                 the signs, and the tiles and the filters show them on the one kept.
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  const doc = (id, own, thumb, extra) => Object.assign({ id, property_id: null, contact_id: null, kind: 'Photo', title: '', name: id + '.jpg', path: thumb.replace('.jpg', '-full.jpg'), thumb_path: thumb, bucket: 'property-files', mime_type: 'image/svg+xml', size: 900, archived_at: null, shared_at: null, created_at: H.ago(8), updated_at: H.ago(8), source: 'agent' }, own, extra || {});
  // Ben's home: D5 (8 days old), then E1 (older) and E2 (newest). The previews are drawn pictures of tiles-help.js
  const seed = more => () => { const s = H.seed(); s.property_documents.push(doc('E1', { property_id: 'R5' }, 'R4/photos/p1.jpg', { created_at: H.ago(20) }), doc('E2', { property_id: 'R5' }, 'R6/photos/p1.jpg', { created_at: H.ago(1) }));
    s.property_documents.forEach(d => { s.storage_objects[d.path] = s.storage_objects[d.thumb_path] = { bucket: 'property-files', mime: 'image/svg+xml', size: 900 }; }); if (more) more(s); return s; };
  const watch = T => T.ctx.addInitScript(() => { window.__asked = []; const t = setInterval(() => { if (!window.supabase || window.supabase.__a) return; window.supabase.__a = 1; clearInterval(t); const c0 = window.supabase.createClient;
    window.supabase.createClient = (...a) => { const c = c0(...a), f = c.storage.from.bind(c.storage); c.storage.from = n => { const s = f(n); ['createSignedUrl', 'createSignedUrls'].forEach(k => { const o = s[k]; if (o) s[k] = function (p, ...x) { window.__asked.push(...[].concat(p)); return o.call(s, p, ...x); }; }); return s; }; return c; }; }, 1); });
  const shown = (T, li) => T.p.$eval(li + ' img.lt-img', i => ({ doc: i.dataset.doc, src: !!i.getAttribute('src'), w: i.naturalWidth })).catch(() => ({}));
  const order = (T, set) => T.p.evaluate(set => { const d = window.__mockDB; d.property_documents.forEach(x => { if (x.id in set) x.position = set[x.id]; }); localStorage.setItem('mockdb', JSON.stringify(d)); }, set);

  // ── the picture ──
  const T = await H.open(b, { width: 390, scheme: 'light', errs, seed: seed() }); await watch(T); const LI = 'li[data-lead="L6"]', PI = 'li[data-contact="C2"]';
  await T.go('leads', 1500); out.newest = await shown(T, LI); ok(out.newest.doc === 'E2' && out.newest.src && out.newest.w > 0, 'no order set: the newest photo: ' + JSON.stringify(out.newest));
  await order(T, { E1: 1, E2: 2, D5: 3 });
  for (const [page, li] of [['leads', LI], ['people', PI]]) { await T.go(page, 1500); const s = await shown(T, li), asked = await T.p.evaluate(() => window.__asked); out[page] = s;
    ok(s.doc === 'E1' && s.src && s.w > 0, page + ': the main photo, once the home has an order: ' + JSON.stringify(s)); ok(asked.includes('R4/photos/p1.jpg') && !asked.some(x => /-full\.jpg$/.test(x)), page + ': the previews are asked for, never the full photos: ' + JSON.stringify(asked)); }
  await T.rpc('agent_lead_card', { p_id: 'L6', p_doc: 'D5' }); for (const [page, li] of [['leads', LI], ['people', PI]]) { await T.go(page, 1400); ok((await shown(T, li)).doc === 'D5', page + ': the one he picked comes first'); }
  await T.p.evaluate(at => { const d = window.__mockDB; d.property_documents.find(x => x.id === 'D5').archived_at = at; localStorage.setItem('mockdb', JSON.stringify(d)); }, H.ago(0)); for (const [page, li] of [['leads', LI], ['people', PI]]) { await T.go(page, 1400); ok((await shown(T, li)).doc === 'E1', page + ': that one removed, the main photo again'); }
  await T.ctx.close();

  // ── a goal joined to another, by the check for doubles ──
  const goal = (id, extra) => Object.assign({ id, kind: 'seller', status: 'open', place: '', property_id: null, contact_id: null, came_from: '', link: '', told_by: '', told_by_contact_id: null, said: '', notes: '', connected_at: null, lockedon_added_at: null, became_file_at: null, closed_at: null, closed_reason: null, closed_note: '', created_at: H.ago(5), updated_at: H.ago(5), created_by: H.AGENT, source: null, signs: [] }, extra);
  const J = await H.open(b, { width: 390, scheme: 'dark', errs, seed: seed(s => {
    s.leads.push(goal('G1', { property_id: 'R5', contact_id: 'C2', source: 'online', signs: ['skip', 'painting'], came_from: 'An advert' })); s.leads.find(l => l.id === 'L6').signs = ['vacant'];
    s.leads.push(goal('G2', { property_id: 'R1', contact_id: 'C1', signs: ['garden'], came_from: 'Rang from a flyer' })); s.lead_people.push({ id: 'Q7', lead_id: 'G1', contact_id: 'C2', part: 'owner', connect_first: true, created_at: H.ago(5) }, { id: 'Q8', lead_id: 'G2', contact_id: 'C1', part: 'owner', connect_first: true, created_at: H.ago(5) });
    // Cass a second time, and 1 File Street written another way
    s.crm_contacts.push(Object.assign({}, s.crm_contacts[2], { id: 'C7', display_name: 'Cass M', how_met: null, card_doc_id: 'E3' })); s.crm_contact_methods.push({ id: 'M7', contact_id: 'C7', kind: 'email', value: 'cass@example.com', value_norm: 'cass@example.com', is_primary: true, source: 'tim', created_at: H.ago(1) });
    s.crm_tags.push({ id: 'T4', name: 'Bowls', created_at: H.ago(9) }); s.crm_contact_tags.push({ contact_id: 'C7', tag_id: 'T4', created_at: H.ago(2) }); s.property_documents.push(doc('E3', { contact_id: 'C7' }, 'people/C7/photos/e3.jpg', { source: 'uploaded' }));
    s.properties.push(Object.assign({}, s.properties.find(p => p.id === 'P1'), { id: 'P3', address: '1 File St, Mosgiel, Dunedin', stage: 'appraisal' }));
    const int = (id, contact_id, property_id, role, d) => s.crm_property_links.push({ id, contact_id, property_id, role, is_current: true, started_on: H.day(d), ended_on: null, source: 'tim', created_at: H.ago(-d) });
    int('I7', 'C7', 'P1', 'open_home_attendee', -3); int('I8', 'C7', 'R3', 'enquirer', -2); int('I9', 'C5', 'P3', 'enquirer', -4); }) });
  const p = J.p, tap = async (k, v) => { await p.locator(`[data-tf="${k}"][data-v="${v}"]`).first().click(); await J.wait(200); };
  const join = async (kind, keep, go) => { const g = await J.rpc('agent_double_get', { p_kind: kind, p_a: keep, p_b: go }), r = await J.rpc(`agent_${kind}_double_join`, { p_keep: keep, p_go: go, p_seen: (g.data || {}).seen }); ok(r.data && r.data.state === 'joined', `${kind}: joined: ${JSON.stringify([g.data && g.data.state, g.data && g.data.stop, r.err, r.data && r.data.state])}`); return J.db(); };
  await J.go('leads', 1200); let d = await join('goal', 'L6', 'G1'); const k = d.leads.find(l => l.id === 'L6'); ok(k.source === 'letter' && k.signs.join() === 'vacant,skip,painting' && /source: Online/.test(k.notes) && /came from/.test(k.notes) === false, 'two goals: the kept one keeps its source, the other is in the notes, the signs of both: ' + JSON.stringify([k.source, k.signs, k.notes]));
  d = await join('goal', 'G2', 'L1'); const g2 = d.leads.find(l => l.id === 'G2'); ok(g2.source === 'referral' && g2.signs.join() === 'garden' && !/source:/.test(g2.notes), 'and one with no source takes the other\'s: ' + JSON.stringify([g2.source, g2.signs, g2.notes]));
  await J.go('leads', 1500); await p.click('#ldFilter').catch(() => {}); await J.wait(200); await tap('show', 'closed');
  ok(/Closed .* · Joined to another goal/.test(await J.txt('li[data-lead="G1"]')) && !(await J.side()), 'its tile says it was joined: ' + await J.txt('li[data-lead="G1"]')); await tap('view', 'list');
  ok(/Joined to another goal/.test(await J.txt('#ldClosed')), 'and so does the List view: ' + await J.txt('#ldClosed')); await tap('view', 'tiles'); await tap('show', 'open'); ok((await J.db()).leads.find(l => l.id === 'G1').source === 'online', 'the joined one is left as it was');
  // with no source, only a note: the open ones are asked about, the joined one is not
  await p.evaluate(() => { const d = window.__mockDB; d.leads.find(l => l.id === 'G1').source = null; localStorage.setItem('mockdb', JSON.stringify(d)); }); await J.go('leads', 1400); ok(/2 leads have a note but no source/.test(await J.txt('#ldSug summary')) && !(await J.has('[data-sug="G1"]')), 'a joined goal is never asked for a source: ' + await J.txt('#ldSug summary'));

  // ── two people ──
  d = await join('person', 'C3', 'C7'); const at = (c, h, r) => { const x = d.crm_property_links.find(y => y.contact_id === c && y.property_id === h && y.role === r); return x ? `${x.started_on} ${x.is_current}` : 'none'; };
  ok(at('C3', 'P1', 'open_home_attendee') === H.day(-3) + ' true' && at('C3', 'R3', 'enquirer') === H.day(-2) + ' true' && at('C7', 'P1', 'open_home_attendee') === H.day(-3) + ' false', 'two people: the later date, and the home only the other was interested in: ' + JSON.stringify([at('C3', 'P1', 'open_home_attendee'), at('C3', 'R3', 'enquirer'), at('C7', 'P1', 'open_home_attendee')]));
  await J.go('people', 1500); out.kept = await shown(J, 'li[data-contact="C3"]'); ok(out.kept.doc === 'E3' && !(await J.has('li[data-contact="C7"]')), 'one tile, with the picture picked for the other record: ' + JSON.stringify(out.kept));
  await p.click('#pPeopleFilter'); await J.wait(150); await tap('tags', 'Bowls'); ok(JSON.stringify(await J.all('#pPeopleList .lt-go')) === '["Cass Madeup"]', 'and found by the other record\'s tag: ' + JSON.stringify(await J.all('#pPeopleList .lt-go')));

  // ── two homes ──
  d = await join('home', 'P1', 'P3'); ok(at('C5', 'P1', 'enquirer') === H.day(-4) + ' true' && at('C5', 'P3', 'enquirer') === H.day(-4) + ' false', 'two homes: someone interested in both has one interest, the later date: ' + JSON.stringify([at('C5', 'P1', 'enquirer'), at('C5', 'P3', 'enquirer')]));
  await J.ctx.close(); await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
