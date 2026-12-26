// The Lead tag's rules (src/lead-tag-core.js, 105), on invented people and homes: what puts it on and takes it off, one tile each, and where an
// old lead address lands. No page and no database.
const fs = require('fs'), path = require('path');
global.window = {}; new Function(fs.readFileSync(path.join(__dirname, '..', 'src', 'lead-tag-core.js'), 'utf8'))();
const T = window.LTAG, errs = []; let n = 0; const is = (got, want, m) => { n++; if (JSON.stringify(got) !== JSON.stringify(want)) errs.push(`${m}: ${JSON.stringify(got)}`); };
const who = (id, rel, first, extra) => Object.assign({ contact_id: id, name: id + ' Sample', relationship: rel || 'lead', connect_first: first !== false }, extra);
const goal = (id, extra) => Object.assign({ id, kind: 'seller', status: 'open', became_file_at: null, property_id: 'H-' + id, profile_only: true, address: '', place: '', people: [] }, extra);
const keys = (l, s) => T.tiles(l, s).map(t => t.key), P = { relationship: 'lead' };

// a person
is(T.personTagged(P, [goal('1')]), true, 'a lead with an open goal carries it');
is(T.personTagged({ relationship: 'contact' }, [goal('1')]), false, '"I\'ve connected" takes it off');
is(T.personTagged(P, [goal('1', { became_file_at: 'x', profile_only: false })]), true, 'a First visit or appraisal does not take it off the person');
is([T.personTagged(P, [goal('1', { status: 'closed' })]), T.notConnected(P, [goal('1', { status: 'closed' })])], [false, true], 'closing the last goal does, and they read Not connected');
is(T.personTagged(P, [goal('1', { status: 'closed' }), goal('2')]), true, 'closing one of two does not');
is([T.personTagged(P, []), T.notConnected(P, [])], [false, true], 'someone around a lead, on no goal, never carries it');
is([T.personTagged({ relationship: 'lead', archived: true }, [goal('1')]), T.notConnected({ relationship: 'contact' }, [])], [false, false], 'not an archived one, and a contact is never Not connected');
is(['customer', 'client'].map(r => T.personTagged({ relationship: r }, [goal('1')])), [false, false], 'nor a customer or a client');

// a home
is(T.homeTagged([goal('1')]), true, 'a home to chase carries it, with no owner or address');
is(T.homeTagged([goal('1', { people: [who('A', 'contact')] })]), true, 'connecting with the owner leaves it on');
is(T.homeTagged([goal('1', { became_file_at: 'x' })]) || T.homeTagged([goal('1', { profile_only: false })]), false, 'a First visit or appraisal takes it off');
is(T.homeTagged([goal('1', { status: 'closed' })]), false, 'closing takes it off');
is(T.homeTagged([goal('1', { kind: 'buyer' })]) || T.homeTagged([]), false, 'a buyer never tags a home');

// the tiles
is(keys([goal('1', { people: [who('A')] })]), ['p:A'], 'owner and home both tagged: one tile, the owner\'s');
is(keys([goal('1', { people: [who('A', 'contact')] })]), ['h:H-1'], 'once connected, the home\'s');
is(keys([goal('1')]), ['h:H-1'], 'no owner known: the home\'s');
{ const t = T.tiles([goal('1', { people: [who('B', 'lead', false), who('A')] })]); is([t.length, t[0].id, t[0].with.map(x => x.id)], [1, 'A', ['B']], 'two leads on one goal: one tile, the one to connect with first, naming the other'); }
is(keys([goal('1', { people: [who('A', 'contact'), who('B', 'lead', false)] })]), ['p:B'], 'connecting with one leaves the other\'s tile');
{ const t = T.tiles([goal('1', { people: [who('A')] }), goal('2', { kind: 'buyer', property_id: null, people: [who('A')] })]); is([t.length, t[0].more], [1, 1], 'several goals, one tile, "+ 1 more"'); }
is(keys([goal('1', { people: [who('A')], became_file_at: 'x', profile_only: false })]), ['p:A'], 'an unconnected owner stays after the home is a file');
is(keys([goal('1', { people: [who('A', 'contact')], became_file_at: 'x', profile_only: false }), goal('2', { kind: 'buyer', property_id: null, people: [who('A', 'contact')] })]), [], 'a contact\'s file, and a known buyer, are on no tile');
is(keys([goal('1', { kind: 'buyer', property_id: null })]), ['w:1'], 'a buyer nobody has named is kept');
is(keys([goal('1', { people: [who('A', 'lead', true, { archived: true })] })]), ['h:H-1'], 'an archived owner has no tile');
is(keys([goal('1', { people: undefined, contact_id: 'A', name: 'A', relationship: 'lead' })]), ['p:A'], 'an answer without people uses its main person');
{ const l = [goal('1', { people: [who('A')] }), goal('2', { status: 'closed', people: [who('A')] }), goal('3', { status: 'closed' })];
  is([keys(l), keys(l, 'closed'), keys(l, 'all')], [['p:A'], ['p:A', 'h:H-3'], ['p:A', 'h:H-3']], 'Open, Closed and All'); is(T.tiles(l, 'all').map(t => t.tagged), [true, false], 'a closed one carries no tag'); is(T.tiles(l, 'all')[0].goals.map(g => g.id), ['1', '2'], 'the open goal first'); }

// where they open
is(T.tiles([goal('1', { people: [who('A')] }), goal('2'), goal('3', { kind: 'buyer', property_id: null })]).map(T.tileTo), ['people/A/goals/1', 'properties/H-2', 'leads/3'], 'a tile opens the person at the goal, the home, or the page that asks who');
is([goal('1', { people: [who('A', 'contact')] }), goal('2', { status: 'closed', people: [who('A')] }), goal('3'), goal('4', { kind: 'buyer', property_id: null })].map(T.goalTo), ['people/A/goals/1', 'people/A/goals/2', 'properties/H-3', 'leads/4'], 'an old lead address lands on the right profile');
is([keys([goal('1', { status: 'closed', closed_reason: 'joined' })], 'all'), keys([goal('1', { status: 'closed', closed_reason: 'joined' })], 'closed')], [[], []], 'a goal joined to another is on no tile');

// what Leads lists, each told whose tile it is on
const L = (l, filed) => T.listed(l, filed);
is(L([goal('1', { people: [who('A')] })]).map(x => [x.at, x.held]), [[{ key: 'p:A', cid: 'A', name: 'A Sample', rel: 'lead', to: 'people/A/goals/1' }, false]], 'listed under its person');
is(L([goal('1')]).map(x => [x.at.key, x.at.cid, x.at.to]), [['h:H-1', null, 'properties/H-1']], 'listed under its home when nobody is known');
is(L([goal('1', { people: [who('A', 'contact')], kind: 'buyer', property_id: null }), goal('2', { status: 'closed', closed_reason: 'joined' })]), [], 'a known buyer and a joined goal are not listed');
is(L([goal('1', { people: [who('A', 'contact')], became_file_at: 'x', profile_only: false })]).map(x => [x.status, x.at.key]), [['open', 'p:A']], 'a contact\'s home that became a file is kept to look back at, itself unchanged');
is(L([goal('1', { people: [who('A')], became_file_at: 'x', profile_only: false, pk: 'dot' })]).map(x => [x.held, x.pk]), [[true, '']], 'an unconnected owner of a filed home: listed, with no dot on the map');
is(L([goal('1', { people: [who('A')], became_file_at: 'x', profile_only: false, pk: 'dot' })], new Set(['H-1'])).map(x => [x.held, x.pk]), [[false, 'dot']], 'but not held back when the file is on the page');
is(L([{ home: true, id: 'h' }]), [{ home: true, id: 'h' }], 'a home row passes through'); is(L(null), [], 'nothing listed from nothing');
is([T.tiles(null), T.tiles([])], [[], []], 'nothing gives nothing');
console.log(JSON.stringify({ checks: n, errs }, null, 1));
