// The Professionals rules (src/pros-core.js), on their own in Node: headings from the register's words, starred first in his order, the
// search, the Starred side, who also shows on People, and the order after a drag. Made-up names only.
const fs = require('fs'), path = require('path');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
new Function(fs.readFileSync(path.join(__dirname, '..', 'src', 'pros-core.js'), 'utf8'))();
const P = globalThis.PROS, keys = g => g.rows.map(r => r.key).join('');
const law = (key, name, areas, o) => Object.assign({ key, name, business: 'Rb Law', kind: 'lawyer', areas }, o);
const R = [law('a', 'Ana Rbtest', ['Property', 'Lending']), law('b', 'Bo Rbtest', ['Family'], { starred: true }), law('c', 'Cy Rbtest', []), law('d', 'Di Rbtest', [], { property: true }), law('e', 'Eve Rbtest', ['Property', 'Family'], { starred: true, position: 2 }),
  law('f', 'Fay Rbtest', ['Property'], { starred: true, position: 1 }), law('g', 'Gus Rbtest', ['Immigration']), law('h', 'H\u0101na Rbtest', ['Company/Commercial', 'Bank/Finance']),
  { key: 'p', name: 'Pat Rbpaint', business: 'Rb Painting', kind: 'trade', trades: ['Painters'], starred: true, find: '021 555 0101' }, { key: 'q', name: '', business: 'Rb Lighting', kind: 'trade', trades: ['Lighting'] }, { key: 'r', name: 'Ro Rbroof', kind: 'trade', trades: ['roofers'] },
  { key: 'x', name: 'Xi Rbagent', kind: 'agent', agency: 'Rb Realty', starred: true }, { key: 'y', name: 'Al Rbagent', kind: 'agent', agency: 'Rb Realty' }, { key: 'z', name: 'Zed Rbagent', kind: 'agent', agency: 'An Agency' }];

const L = P.groups(R, 'lawyer'), at = h => L.find(g => g.head === h);
expect(L.map(g => g.head).join('|') === 'Property|Relationship and family|Business|Immigration|Not listed yet', 'headings in order, an unknown one kept, none listed last: ' + L.map(g => g.head).join('|'));
expect(keys(at('Property')) === 'fead', 'starred first in his order, then A to Z, one listing Property twice once: ' + keys(at('Property')));
expect(keys(at('Relationship and family')) === 'eb', 'a starred one not placed yet goes after those placed: ' + keys(at('Relationship and family')));
expect(keys(at('Business')) === 'h' && keys(at('Not listed yet')) === 'c', 'two register words, one heading');
expect(P.groups(R, 'lawyer', 'Property').length === 1, 'a chip keeps one heading');
expect(P.heading('Property') === 'Property' && P.heading('Intellectual Property') === 'Intellectual property' && P.heading('Relationship and family') === 'Relationship and family' && P.heading('constructor') === 'constructor', 'intellectual property is not property, and his own headings stay');
const T = P.groups(R, 'trade'); expect(T.map(g => g.head).join('|') === 'Painters|Roofers|Lighting', 'trades in the listed order, his own after: ' + T.map(g => g.head).join('|'));
const C = P.cats([{ item: 'Curtains', hidden: true }, { item: 'plumbers', hidden: false }, { item: 'Rb Zoo', hidden: false }, { item: 'Roofers', hidden: true }], R), cat = t => C.flatMap(g => g.items).find(i => i.t === t);
expect(C.map(g => g.head).join('|') === 'Trades|Property professionals|Your own' && C[2].items.map(i => i.t).join('|') === 'Lighting|Rb Zoo', 'categories: his own are what is not ready-made, A to Z: ' + C[2].items.map(i => i.t));
expect(cat('Builders').on && !cat('Curtains').on && cat('Plumbers').on && !cat('Surveyors').on && cat('Roofers').on && cat('Roofers').n === 1 && cat('Painters').n === 1 && cat('Lighting').on, 'categories: on from the start, hidden, added, not added, and one with somebody in it is always on');
expect(P.TRADES.every(t => P.MORE.some(m => m[1].includes(t))) && new Set(P.MORE.flatMap(m => m[1]).map(P.fold)).size === P.MORE.flatMap(m => m[1]).length && P.cats(null, null)[2].items.length === 0, 'categories: every first one is among them, each once');
const A = P.groups(R, 'agent'); expect(A.map(g => g.head + ':' + keys(g)).join('|') === 'An Agency:z|Rb Realty:yx', 'agents by agency, and a star on one counts for nothing');
expect(P.starGroups(R).map(g => g.head + ':' + keys(g)).join('|') === 'Lawyers:feb|Trades and services:p', 'the Starred side, each once, never an agent');
const hit = q => R.filter(r => P.finds(q, r)).map(r => r.key).join('');
expect(hit('relationship') === 'be' && hit('family') === 'be', 'either word finds them: ' + hit('relationship') + ' ' + hit('family'));
expect(hit('hana') === 'h' && hit('rb paint') === 'p' && hit('5550101') === 'p' && hit('021 555') === 'p', 'macrons, part words and digits');
expect(hit('') === R.map(r => r.key).join('') && hit('zzz') === '' && hit('...') === '', 'nothing typed keeps everyone; marks alone find no one');
expect(['021 555 0201', '+64 21 555 0201', '0064215550201'.slice(2)].every(q => P.finds(q, { name: 'A', kind: 'trade', find: '021 555 0201' }) && P.finds(q, { name: 'A', kind: 'trade', find: '+64 21 555 0201' })) && !P.finds('021 555 0202', { name: 'A', kind: 'trade', find: '+64 21 555 0201' }), 'a number with or without +64');
expect(!P.onPeople({ professional: true, relationship: 'contact' }) && P.onPeople({ professional: true, homes: [{}] }) && P.onPeople({ professional: true, relationship: 'lead' }) && P.onPeople({ relationship: 'contact' }), 'a professional who is also a client is on both sides');
expect(P.reorder(R, 'lawyer', ['e', 'f']).join('') === 'efb', 'a drag under one heading leaves the rest in place');
expect(P.reorder(R, 'lawyer', ['b', 'e']).join('') === 'fbe' && P.reorder(R, 'lawyer', ['zz', 'b']).join('') === 'feb', 'the ones not on screen keep theirs, and a stranger is ignored');
out.errs = errs; console.log(JSON.stringify(out, null, 1).replace('"errs": [\n ]', '"errs": []'));
