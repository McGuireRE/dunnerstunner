// An agreement Tim and an owner change at the same moment (onboarding/src/two-hands-core.js): whose change goes where. Made-up answers and people only.
const assert = require('assert'), W = require('../src/two-hands-core.js'), out = {}, errs = [];
const t = (name, f) => { try { f(); out[name] = 'ok'; } catch (e) { errs.push(name + ': ' + e.message); } }, eq = assert.deepStrictEqual;
const G = [['a:wt', 'a:wtDetail'], ['a:gst', 'a:gstNo'], ['c:ask', 'c:askBasis'], ['c:ask', 'c:appr'], ['c:appr', 'c:apprUrl']], go = (b, m, th, o) => W.terms(b, m, th, Object.assign({ groups: G }, o));

t('only he changed it: his goes', () => { const r = go({ 'a:pBed': '3' }, { 'a:pBed': '4' }, { 'a:pBed': '3' }); eq(r.put, { 'a:pBed': '4' }); eq([r.took, r.his, r.two], [[], ['a:pBed'], []]); });
t('only an owner changed it: theirs stays, and comes to his page', () => { const r = go({ 'a:pBed': '3' }, { 'a:pBed': '3' }, { 'a:pBed': '5' }); eq(r.put, { 'a:pBed': '5' }); eq([r.took, r.his, r.two], [['a:pBed'], [], []]); });
t('each changed something else: both are kept', () => { const r = go({ 'a:pBed': '3', 'c:lim': '1' }, { 'a:pBed': '3', 'c:lim': '2' }, { 'a:pBed': '5', 'c:lim': '1' }); eq(r.put, { 'a:pBed': '5', 'c:lim': '2' }); eq(r.two, []); });
t('both changed it: his choice', () => { const r = go({ 'a:pBed': '3' }, { 'a:pBed': '4' }, { 'a:pBed': '5' }); eq([r.took, r.his, r.two], [[], ['a:pBed'], [['a:pBed']]]); });
t('both changed it to the same thing', () => eq(go({ 'a:pBed': '3' }, { 'a:pBed': '4' }, { 'a:pBed': '4' }).two, []));
t('an answer an owner took away stays away', () => { const r = go({ 'a:pLove': 'Sun' }, { 'a:pLove': 'Sun' }, {}); eq(r.put, {}); eq(r.took, ['a:pLove']); });
t('nothing there and an empty box are the same', () => eq(go({}, { 'a:pLove': '' }, { 'a:pLove': null }).his, []));
t('the page\'s own suggestion never argues with an owner', () => { const o = { auto: { 'a:chattels': ['Oven'], 'a:capacity': 'Owners' } }, r = go({}, { 'a:chattels': ['Oven'], 'a:capacity': 'Owners' }, { 'a:chattels': ['Curtains'] }, o); eq(r.put['a:chattels'], ['Curtains']); eq(r.put['a:capacity'], 'Owners'); eq([r.two, r.his], [[], []]); });
t('but one he changed is his', () => eq(go({}, { 'a:chattels': ['Oven', 'Heat pump'] }, { 'a:chattels': ['Curtains'] }, { auto: { 'a:chattels': ['Oven'] } }).two, [['a:chattels']]));
t('a Yes and its details are one thing', () => { const r = go({ 'a:wt': 'yes', 'a:wtDetail': 'One leak' }, { 'a:wt': 'no', 'a:wtDetail': 'One leak' }, { 'a:wt': 'yes', 'a:wtDetail': 'Two leaks' }); eq(r.two, [['a:wt', 'a:wtDetail']]); });
t('a Yes and details from an owner, untouched by him: both come', () => { const r = go({ 'a:wt': 'no' }, { 'a:wt': 'no', 'a:wtDetail': '' }, { 'a:wt': 'yes', 'a:wtDetail': 'A leak' }); eq(r.put, { 'a:wt': 'yes', 'a:wtDetail': 'A leak' }); eq(r.two, []); });
t('pairs that share an answer are one group', () => { eq(W.joined(G).length, 3); assert(W.joined(G).some(g => g.length === 4 && g.includes('c:askBasis') && g.includes('c:apprUrl'))); eq(W.joined([['a', 'b'], ['c', 'd'], ['b', 'c']]), [['a', 'b', 'c', 'd']]); });
t('ticks made on both are all kept, and one taken off is off', () => { eq(go({}, { 'a:guide': ['0', '10'] }, { 'a:guide': ['2', '0'] }).put['a:guide'], ['0', '2', '10']); eq(go({ 'a:acks': ['0', '1'] }, { 'a:acks': ['0'] }, { 'a:acks': ['0', '1', '2'] }).put['a:acks'], ['0', '2']); eq(go({}, { 'a:guide': [] }, { 'a:guide': ['0', '1'] }).put['a:guide'], ['0', '1']); });
t('how far they have got is theirs, unless he sets it, and is never asked about', () => { eq(go({ 'a:_step': 2 }, { 'a:_step': 2 }, { 'a:_step': 7 }).put, { 'a:_step': 7 }); const r = go({ 'a:_step': 2 }, { 'a:_step': 6 }, { 'a:_step': 7 }); eq(r.put, { 'a:_step': 6 }); eq(r.two, []); });
t('a fee the owners are choosing is never his to write', () => { const r = go({ 'c:pct': '2' }, { 'c:pct': '3' }, { 'c:pct': '1' }, { theirs: ['c:pct'] }); eq(r.put, { 'c:pct': '1' }); eq([r.his, r.two], [[], []]); });
t('false is an answer: a tick taken off by an owner stays off', () => { const r = go({ 'a:vQuotes': true }, { 'a:vQuotes': true }, { 'a:vQuotes': false }); eq(r.put, { 'a:vQuotes': false }); });

const A = { id: '1', legal_name: 'Sam Rbtest', pref_name: '', email: 'sam@example.com', phone: '1' }, B = { id: '2', legal_name: 'Pat Rbtest', pref_name: '', email: 'pat@example.com', phone: '2' }, w = (p, o) => Object.assign({}, p, o);
t('a name an owner put right stays right', () => { const r = W.people([A, B], [A, B], [A, w(B, { legal_name: 'Patricia Rbtest' })], []); eq(r.list[1].legal_name, 'Patricia Rbtest'); eq(r.took, [{ id: '2', name: 'Patricia Rbtest', what: 'legal_name' }]); eq(r.two, []); });
t('his change to another box of the same person goes too', () => { const r = W.people([A], [w(A, { phone: '9' })], [w(A, { legal_name: 'Samuel Rbtest' })], []); eq([r.list[0].legal_name, r.list[0].phone], ['Samuel Rbtest', '9']); });
t('one box of one person, changed by both', () => { const r = W.people([A], [w(A, { phone: '9' })], [w(A, { phone: '8' })], []); eq(r.two, [{ id: '1', f: 'phone', name: 'Sam Rbtest', mine: '9', theirs: '8' }]); });
t('an email in capitals is the same email', () => { const r = W.people([A], [w(A, { email: 'SAM@example.com ' })], [A], []); eq([r.took, r.two], [[], []]); });
t('an owner added on a phone is kept, after the others and before one he has just added', () => { const r = W.people([A], [A, { legal_name: 'New Rbtest' }, { legal_name: '', email: '' }], [A, B], []); eq(r.list.map(p => p.legal_name), ['Sam Rbtest', 'Pat Rbtest', 'New Rbtest']); eq(r.took.map(x => x.what), ['new']); });
t('one he took off comes off', () => { const r = W.people([A, B], [A], [A, B], ['2']); eq([r.list.length, r.del, r.two], [1, ['2'], []]); });
t('one he took off, who has changed since: his choice', () => { const r = W.people([A, B], [A], [A, w(B, { phone: '7' })], ['2']); eq(r.two.map(x => [x.id, x.f]), [['2', 'off']]); });
t('one he took off, who has signed since, stays on', () => { const r = W.people([A, B], [A], [A, w(B, { signed_at: 'x' })], ['2']); eq([r.list.length, r.del], [2, []]); });
t('who has signed is as they signed', () => { const r = W.people([A], [w(A, { legal_name: 'Other' })], [w(A, { legal_name: 'Samuel Rbtest', signed_at: 'x' })], []); eq(r.list[0].legal_name, 'Samuel Rbtest'); eq(r.two, []); });
t('taken off on his other device: gone here too', () => { const r = W.people([A, B], [A, B], [A], []); eq([r.list.length, r.took[0].what], [1, 'off']); });
t('one he has just added is the very same one, so the id the database gives them reaches the page', () => { const n = { legal_name: 'New Rbtest' }, r = W.people([A], [A, n], [A], []); assert(r.list[1] === n); });
t('one he has just added, who is on it already by the same name and email, is not added twice', () => { const r = W.people([A], [A, { legal_name: 'Pat Rbtest', email: 'PAT@example.com', phone: '2' }], [A, B], []); eq(r.list.map(p => p.id), ['1', '2']); eq([r.took, r.two], [[], []]); });
t('the same name with another email, or none, is somebody else', () => { const n = { legal_name: 'Pat Rbtest', email: '' }, r = W.people([A], [A, n, { legal_name: 'Pat Rbtest', email: 'other@example.com' }], [A, B], []); eq(r.list.length, 4); });
t('moved between two reads', () => { assert(!W.moved([A, B], [B, A])); assert(W.moved([A], [w(A, { phone: '3' })])); assert(W.moved([A], [w(A, { signed_at: 'x' })])); assert(W.moved([A], [A, B])); });
console.log(JSON.stringify({ out, errs }, null, 1)); if (errs.length) process.exit(1);
