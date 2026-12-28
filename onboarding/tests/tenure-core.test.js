// Tenure in the appraisal's comparison (117, look 15), without a browser or a database: the land records' answer (fn/property_lookup_core.ts and its
// handler), the seller's card and Tim's private note (appraisal-core.js), and what the draft is told (fn/prefill_shared.ts). Invented homes only.
const fs = require('fs'), path = require('path'), vm = require('vm');
const { makeFetch } = require('./files/council-fixtures.js');
(async () => {
  const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
  const C = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_core.ts')), H = await import(path.join(__dirname, '..', '..', 'fn', 'property_lookup_handler.ts')), S = await import(path.join(__dirname, '..', '..', 'fn', 'prefill_shared.ts'));
  const ctx = vm.createContext({ window: {}, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set });
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8'), ctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'src', 'appraisal-core.js'), 'utf8'), ctx); const A = ctx.window.APPR;

  // 1. the title types at a point
  const T = (...t) => { const r = C.tenureFrom(t.map(x => ({ title_type: x }))); return r.tenure || '?' + r.why; };
  ok(T('Freehold') === 'Freehold' && T('Freehold', 'Freehold') === 'Freehold', 'freehold'); ok(T('Cross Lease', 'Cross Lease', 'Cross Lease') === 'Cross-lease', 'a cross-lease block: every flat and the shared area');
  ok(T('Unit', 'Supplementary Record Sheet', 'Unit') === 'Unit title', 'units with their record sheet'); ok(T('Leasehold') === 'Leasehold', 'leasehold');
  ok(T('Freehold', 'Cross Lease') === '?mixed' && T('Freehold', 'Leasehold') === '?mixed' && T('Freehold', null) === '?mixed', 'two kinds, or one with no type: his to say');
  ok(T() === '?none' && T(null) === '?other' && T('Life Estate') === '?other' && T('Gazette Notice') === '?other' && T('Records Embodied in the Register') === '?other' && T('Supplementary Record Sheet') === '?other' && T('Freehold', 'Supplementary Record Sheet') === '?mixed', 'anything else is never guessed');

  // 2. the tenure mode: agent only, the finder and LINZ only, nothing kept
  const TOKEN = 'Bearer good', make = (sc, opts, types, extra) => { const f0 = makeFetch(sc, opts), saves = [], kept = []; H.resetHealthCache();
    const f = async (u, i) => { if (types && /Property_Boundaries/.test(u)) { f0.asked.push(u); const b = JSON.stringify(Object.assign({ features: types.map(t => ({ attributes: { title_type: t, title_no: 'T1', owners: 'Robin Rbowner' } })) }, extra)); return new Response(b, { status: 200 }); } return f0(u, i); };
    return { asked: f0.asked, saves, kept, h: H.makeHandler({ cors: {}, fetch: f, agent: async a => (a === TOKEN ? 'agent' : null), propertyExists: async () => true, recent: async () => { throw new Error('read'); }, save: async r => { saves.push(r); return { id: 'x', created_at: '' }; }, finderMemo: {}, putPoint: async (a, p) => { kept.push(p); return { data: p, error: null }; } }) }; };
  const post = async (m, address, auth) => { const r = await m.h(new Request('https://x.supabase.co/f', { method: 'POST', headers: auth === null ? {} : { Authorization: auth || TOKEN }, body: JSON.stringify({ mode: 'tenure', address }) })); return { s: r.status, j: await r.json() }; };
  const G = '100 Gladstone Road, Dunedin', F2 = 'Flat 2, 20 Thames Street, Oamaru';
  { const m = make('dunedin'), v = await post(m, G, null); ok(v.s === 403 && !m.asked.length, 'agent only');
    const r = await post(m, G); out.found = r.j; ok(JSON.stringify(r.j) === '{"ok":true,"status":"found","tenure":"Freehold"}', 'found: ' + JSON.stringify(r.j));
    ok(m.asked.length === 2 && /findAddressCandidates/.test(m.asked[0]) && /Property_Boundaries/.test(m.asked[1]) && !m.saves.length && !m.kept.length, 'two questions, nothing kept: ' + m.asked.length); }
  const why = async (m, a) => { const r = (await post(m, a)).j; ok(!/Rbowner|T1/.test(JSON.stringify(r)), 'no owner or title number comes back'); return r.tenure || (r.ok ? '?' + r.why : '!' + r.status); };
  ok(await why(make('dunedin', {}, ['Freehold', 'Cross Lease']), G) === '?mixed', 'more than one kind'); ok(await why(make('dunedin', {}, []), G) === '?none', 'no title there');
  ok(await why(make('dunedin', {}, ['Life Estate']), G) === '?other', 'a life estate'); ok(await why(make('dunedin', {}, ['Unit'], { exceededTransferLimit: true }), G) === '?mixed', 'a cut-off list is not trusted');
  ok(await why(make('dunedin'), '102 Gladstone Road, Dunedin') === '?address', 'another house number is never used'); ok(await why(make('weak'), '15 Clyde Street, Balclutha') === '?address', 'a weak match'); ok(await why(make('twoTowns'), '12 High Street') === '?address', 'the same street in two towns');
  { const m = make('units'); ok(await why(m, F2) === 'Cross-lease', 'the flat itself matched, in a block that is all cross-lease');
    const u = new URL(m.asked.find(x => /Property_Boundaries/.test(x))); ok(u.searchParams.get('outFields') === 'title_type' && u.searchParams.get('returnGeometry') === 'false', 'the land records are asked for the kind of title and nothing else: ' + u.search); }
  for (const t of [['Freehold'], ['Unit', 'Unit'], ['Cross Lease']]) ok(await why(make('dunedin', {}, t), 'Flat 2, 100 Gladstone Road, Dunedin') === '?unit', 'a flat matched only to its block is his to say: ' + t);
  for (const p of ['Villa 5, 100', 'Unit 2 of 100', 'Lot 3, 100', 'Rbhome, 100']) ok(/^\?/.test(await why(make('dunedin'), p + ' Gladstone Road, Dunedin')), 'something before the house number that was not matched is never guessed: ' + p);
  for (const p of ['100 Gladstone Road, Flat 2, Dunedin', '100 Gladstone Road Flat 2, Dunedin', '100 Gladstone Road (Unit 2), Dunedin', '100 Gladstone Road - rear, Dunedin', 'Level 2, 100 Gladstone Road, Dunedin', '100 Gladstone Road, 2, Dunedin', '100 Gladstone Road Townhouse 3, Dunedin', '100 Gladstone Road, Townhouse B, Dunedin', '100 Gladstone Road Lot 3, Dunedin', '100 Gladstone Road #2, Dunedin', '100 Gladstone Road 2, Dunedin', '100 Gladstone Road (2), Dunedin', '100 Gladstone Road, Suite B, Dunedin', '100 Gladstone Road, Upper, Dunedin', '100 Gladstone Road, B, Dunedin', '100 Gladstone Rd 2, Dunedin', '100 Gladstone Road, Penthouse, Dunedin', '1st Floor, 100 Gladstone Road, Dunedin', '2, 100 Gladstone Road, Dunedin', '100 Gladstone Road B, Dunedin']) ok(/^\?/.test(await why(make('dunedin'), p)), 'nor a part of it written after the street: ' + p);
  for (const p of ['100 Gladstone Road, Dunedin 9012, New Zealand', '100 Gladstone Rd, Dunedin', '100 Gladstone Road, RD 2, Dunedin 9076', '100 GLADSTONE ROAD DUNEDIN']) ok(await why(make('dunedin'), p) === 'Freehold', 'an ordinary address is still found: ' + p + ': ' + await why(make('dunedin'), p));
  for (const [p, w] of [['100 Gladstone Road, Dunedin 9012', ''], ['14 Front Street, Rbvale', ''], ['14 Upper Rbex Rd, Rbvale', ''], ['14 St Rbclair Road, Rbvale', ''], ['14 Block Road', ''], ['14 Highgate, Rbvale', ''], ['14 Highgate, Rbvale 9010, NZ', ''], ['14 Broadway', ''], ['14 Rbex Road, Upper Rbvale', ''], ['14 Highgate Flat 2, Rbvale', 'flat'], ['14 Highgate Unit B', 'unit'], ['14 Highgate, Flat 2, Rb Hill', 'flat'], ['14 Highgate Flat 2, Rb Hill', 'flat'], ['14 Highgate Flat 2 Rb Hill', 'flat'], ['14 Highgate Unit B Rb Hill', 'unit'], ['14 Highgate, Upper, Rb Hill', 'upper'], ['14 The Cove, Unit B, St Rbclair', 'unit'], ['14 Highgate, Rb Hill', ''], ['14 Highgate Rb Hill, Dunedin 9010', ''], ['14 The Cove, St Rbclair', ''], ['1st Floor, 14 Rbex Street', 'floor'], ['2nd Floor 14 Rbex Street', 'floor'], ['2, 14 Rbex Street', '14'], ['2B, 14 Rbex Street', '14'], ['2 14 Rbex Street', '14'], ['2.14 Rbex Street', '14'], ['14 Rbex Street B, Rbvale', 'b'], ['14 Rbex Street - B', 'b'], ['14 Highgate B', 'b'], ['14 Rbex Street, B Rbvale', 'b'], ['14 Rbex Street, Upper.', 'upper'], ['14 Rbex Street, Basement', 'basement'], ['14 Rbex Street, Duplex A', 'duplex'], ['14 Rbex Street, Tower B', 'tower'], ['14 Rbex Street, 1002', '1002'], ['14 Rbex Street, Penthouse', 'penthouse'], ['14 St. Rbmary\'s Rd., Rbvale', ''], ['14 Rbex Road, R.D. 2, Rbvale', ''], ['14 Rbex Road, R.D.2, Rbvale', ''], ['14 Broadway 2, Rbvale', '2'], ['14 Rbex Street, Upper', 'upper'], ['14 Rbex Street, B', 'b'], ['14 Rbway, Rbvale', ''], ['2/14 Rbex Street, Rbvale', ''], ['Flat 2, 14 Rbex Street, Rbvale', ''], ['14A Rbex Street', ''], ['14 State Highway 1, Rbvale', ''], ['14 Rbflat Road, Rbvale', ''], ['14-16 Rbex Street', '14-16'], ['Villa 5, 14 Rbex Street', 'villa 5'], ['14 Rbex Street, Flat 2', 'flat 2']]) ok(w ? C.partOf(p).includes(w.split(' ')[0]) : C.partOf(p) === '', 'what an address says beyond its number and street: ' + p + ': ' + C.partOf(p));
  ok(await why(make('units', {}, ['Freehold']), F2) === 'Freehold', 'the flat itself matched');
  ok(await why(make('dunedin', { fail: ['Property_Boundaries'] }), G) === '!unavailable', 'LINZ down is not an answer: ' + await why(make('dunedin', { fail: ['Property_Boundaries'] }), G)); ok((await post(make('dunedin'), 'x')).s === 400, 'no address: refused');

  // 3. the words: Tim's four lines as he approved them (8:10pm, 28 December 2026)
  ok(JSON.stringify(A.TENURE_WORDS) === JSON.stringify({ 'Freehold': 'The owner has the land and the home on it. It is the most common kind of ownership in New Zealand.',
    'Cross-lease': 'The owner has a share of the land with the other owners, and leases their own home, usually for 999 years. Changes to a home often need the other owners to agree, which can protect everyone.',
    'Unit title': 'The owner has their own unit and shares the common areas with the other owners. A body corporate usually looks after shared costs, insurance and upkeep.',
    'Leasehold': 'Someone else owns the land, and the owner of the home pays them rent for it.' }), 'the four lines, word for word');
  for (const v of ['Freehold', 'freehold', 'Cross Lease', 'Cross lease', 'Cross-lease', 'Unit', 'Unit title', 'Leasehold', 'Company share', 'Fee Simple, 1/1', '', null, 'Unknown', 'Life Estate', 3]) ok(A.tenureName(v) === S.tenureName(v), 'the page and the draft read it the same: ' + v);
  ok(A.tenureName('Cross Lease') === 'Cross-lease' && A.tenureName('Unit') === 'Unit title' && A.tenureName('Life Estate') === '' && A.tenureName('Freehold and leasehold') === '', 'one of ours, or nothing');

  // 4. the sellers' own: only the chosen value, never Relab's, the same on both sides
  const fact = (v, o) => Object.assign({ key: 'title_type', value: v, value_id: 'V', source: 'tim' }, o);
  for (const [f, w] of [[fact('Unit title'), 'Unit title'], [fact('Cross Lease', { source: 'council' }), 'Cross-lease'], [fact('Freehold', { source: 'relab' }), undefined], [fact('Freehold', { value_id: null }), undefined], [fact('Unknown'), undefined]])
    ok(A.subjectOf([f], [], false).tenure === w && S.yoursOf([f], [], false).tenure === w, 'theirs: ' + JSON.stringify(f));

  // 5. the card
  const c = (tenure, o) => Object.assign({ id: 'c1', status: 'sold', address: '12 Sample Street', price: 742000, bedrooms: 3, land_m2: 540, tenure, tenure_source: 'linz', compare_text: '' }, o), Y = tenure => ({ bedrooms: 3, tenure });
  const w = A.writeStandard({ v: 1, suburb: 'Saint Clair', note: 'Thanks.', preparedFor: 'Robin', campaign: { kind: 'standard' }, method: 'deadline', plan: 'digital', market: false }, [{ key: 'A', option: 'Your home', low: 640000, high: 700000 }], { address: '4 Example Road, Saint Clair', preparedOn: '2026-12-16', cat: { PACKAGES: { digital: { name: 'Digital', price: 1500, tagline: 'x', items: { TM: 1 } } }, ITEMS: {}, CATALOGUE: [{ items: [{ name: 'Photos' }] }] } });
  const card = (cc, y, look) => (/<article class="apv-comp[\s\S]*?<\/article>/.exec(A.render(Object.assign({ title: w.title, address: '4 Example Road, Saint Clair', prepared_on: '2026-12-16', setup: { v: 1 }, fields: w.fields, sections: w.sections }, look ? { look } : {}), { comps: [cc], subject: y, photos: {}, months: [], market: false })) || [''])[0];
  const row = h => (/<tr data-row="tenure">(.*?)<\/tr>/.exec(h) || [, ''])[1].replace(/<span class="apv-sr">.*?<\/span>/g, '').replace(/<\/td>/g, '|').replace(/<[^>]+>/g, '');
  const h1 = card(c('Cross-lease'), Y('Freehold')); out.row = row(h1);
  ok(row(h1) === 'Tenure|Cross-lease|Freehold|', 'both, last: ' + row(h1)); ok(h1.lastIndexOf('data-row=') === h1.indexOf('data-row="tenure"'), 'it is the last row');
  ok(/Yours is freehold/.test(h1) && !/tenure_source|linz/i.test(h1), 'the green line, and never where it came from');
  ok(!/Yours is freehold/.test(card(c('Freehold'), Y('Cross-lease'))) && !/is freehold/i.test(card(c('Freehold'), Y('Cross-lease'))), 'nothing the other way round');
  ok(!/Yours is freehold/.test(card(c(null), Y('Freehold'))) && !/Yours is freehold/.test(card(c('Freehold'), Y('Freehold'))), 'not when this one is unknown, or the same');
  ok(row(card(c(null), Y('Freehold'))) === 'Tenure|-|Freehold|' && row(card(c('Unit title'), Y())) === 'Tenure|Unit title|-|', 'a dash for the one not known'); ok(!/data-row="tenure"/.test(card(c(null), Y())), 'left off when neither is known');
  ok(row(card(c('Leasehold', { status: 'listed', method: 'Auction' }), Y('Freehold'))) === 'Tenure|Leasehold|Freehold|', 'a home for sale too'); ok(row(card(c('Cross-lease'), null)) === 'Tenure|Cross-lease|', 'with no figures of theirs, this home alone');
  ok(/<button[^>]*data-ten="Unit title"/.test(card(c('Unit title'), Y())) && !/<button[^>]*data-ten="Company share"/.test(card(c('Company share'), Y())), 'a tap where there is a line to read');
  const old = card(c('Cross-lease'), Y('Freehold'), 14); ok(!/tenure|apv-ten|Yours is freehold/i.test(old), 'a copy sealed at look 14 has none of it'); ok(!('tenure_source' in A.vendorComp(c('Freehold'))) && A.vendorComp(c('Freehold')).tenure === 'Freehold', 'what a seller may see');
  ok(A.LOOK === 15 && A.sealedLook({ look: 15 }) === 15, 'look 15');

  // 6. Tim's private note
  const n = (a, b) => { const r = A.tenureNote(a, b); return r.say + ' | ' + r.lines.map(x => x.split(':')[0]).join(','); };
  ok(/neither|either home, so the row is left off/.test(n('', '')) && /^Pick the tenure/.test(n('', 'Freehold')) && /property file yet/.test(n('Freehold', '')), 'notes when not known');
  ok(n('Freehold', 'Freehold') === 'Both homes are freehold. Nothing to weigh up. | ' && n('Cross-lease', 'Freehold') === 'This home is cross-lease and theirs is freehold. Weigh that when you set the scale. | Cross-lease', 'same, and in their favour');
  ok(n('Freehold', 'Unit title') === 'This home is freehold and theirs is unit title. The wording leaves this out. You may want to raise it in person. | Unit title' && /Cross-lease,Leasehold$/.test(n('Cross-lease', 'Leasehold')), 'the other way, with a line for each kind');

  // 7. what the draft is told: only the favourable case, on a home that has sold
  const D = (cc, mine) => S.draftInputs('compare', { appraisal: { setup: {} }, answers: [], visitNotes: [], facts: [fact(mine), { key: 'pLand', value: '600', value_id: 'x', source: 'tim' }], rooms: [], comps: [cc] }, null, 'c1');
  const good = D(c('Cross-lease'), 'Freehold'); ok(good.data.yours_is_freehold === true && good.ctx.freehold === true && !/Cross|tenure/i.test(JSON.stringify(good.data)), 'theirs freehold: said once, the other home\'s never named: ' + JSON.stringify(good.data));
  for (const [cc, mine] of [[c('Freehold'), 'Cross-lease'], [c('Freehold'), 'Freehold'], [c(null), 'Freehold'], [c('Unit title'), 'Leasehold'], [c('Cross-lease', { status: 'listed' }), 'Freehold']]) { const d = D(cc, mine); ok(!/freehold|lease|unit title|tenure/i.test(JSON.stringify(d.data) + JSON.stringify(d.inputs)) && !d.ctx.freehold, 'otherwise nothing is sent: ' + JSON.stringify(d.data)); }
  ok(S.draftInputs('compare', { appraisal: { setup: {} }, answers: [], visitNotes: [], facts: [fact('Freehold')], rooms: [], comps: [c('Cross-lease')] }, null, 'c1').empty, 'a tenure alone is not enough to draft from');
  const fl = (t, x) => S.compareFlags(t, x).some(y => /how a home is owned/.test(y));
  ok(fl('Yours is a cross-lease.', {}) && fl('This home is unit title.', { freehold: true }) && fl('Yours is freehold.', {}) && !fl('Yours is also freehold, which buyers often prefer.', { freehold: true }) && !fl('This home is much like yours.', {}), 'a draft that names it is flagged');
  for (const t of ['This home isn\u2019t freehold, while yours is.', "This home isn't freehold, while yours is.", 'This home is not freehold.', 'This home is freehold.', 'Yours is freehold, which this home is not.', 'It carries a body corp levy.', 'It sits on a ground lease.', 'This home is not held freehold.', 'It is not on a freehold title.', 'It comes without the freehold title.', 'Yours is freehold; this home isn\u2019t.', 'They have shared titles.']) ok(fl(t, { freehold: true }), 'nor how this one is owned, said the other way: ' + t);
  ok(!fl('This home is not new but yours is freehold.', { freehold: true }) && !fl('Yours is not only larger but freehold.', { freehold: true }), 'no false alarm');
  ok(!fl('Yours is freehold too, and not far from the beach.', { freehold: true }) && !fl('This home has less land, while yours is freehold.', { freehold: true }), 'theirs alone is fine');
  const cw = (tenure, compare_text) => ({ tenure, compare_text }), ST = 'Yours is also freehold, which buyers often prefer.';
  ok(A.tenureStale(cw('Freehold', ST), Y('Freehold')) && A.tenureStale(cw('Cross-lease', ST), Y('Unit title')) && !A.tenureStale(cw('Cross-lease', ST), Y('Freehold')) && !A.tenureStale(cw(null, ST), Y('Freehold')) && !A.tenureStale(cw('Freehold', 'Much alike.'), Y('Freehold')), 'wording that stopped being right is pointed out');
  ok(/yours_is_freehold/.test(S.DRAFT_SYSTEM.compare) && !/[\u2014\u2013]/.test(Object.values(A.TENURE_WORDS).join('') + A.tenureNote('Unit title', 'Leasehold').lines.join('')), 'the rule is in the instructions, and no dashes');
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
