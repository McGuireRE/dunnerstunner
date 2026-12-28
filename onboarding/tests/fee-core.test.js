// fee-core.js: made-up figures only. Tim's own are never in the repository.
const F = require('../src/fee-core.js'), errs = [], ok = (c, w) => { if (!c) errs.push(w); }, is = (a, b, w) => ok(a === b, `${w}: ${a}, not ${b}`);
const one = { flat: '10,000', thr: '$400,000', aboveType: 'pct', pct: '2' }, two = Object.assign({}, one, { thr2: '600000', pct2: '1.5' });
is(F.at(one, 300000), 10000, 'below the price'); is(F.at(one, 400000), 10000, 'on it'); is(F.at(one, 500000), 12000, 'above it');
is(F.at(two, 600000), 14000, 'at the second price'); is(F.at(two, 700000), 15500, 'the second rate'); is(F.at(two, 600000.01) >= F.at(two, 600000), true, 'never a drop');
is(F.at({ flat: 9000, aboveType: 'none' }, 2000000), 9000, 'flat'); is(F.at({ flat: 9000, thr: 500000, aboveType: 'amount', aboveAmt: 1000 }, 500001), 10000, 'a set amount above');
is(F.at(Object.assign({ min: 11000 }, one), 300000), 11000, 'the minimum'); is(F.at(Object.assign({ min: 11000 }, one), 500000), 12000, 'over the minimum'); is(F.at({ flat: 1, aboveType: 'none' }, 500000), 1, 'a nominal fee is never stopped');
{ const s = F.shown(one, 500000); is(s.gst, 1800, 'GST'); is(s.total, 13800, 'with GST'); is(s.keep, 486200, 'what they keep'); }
is(F.words(one), '$10,000 for a sale price up to $400,000, plus 2% of the portion above, plus GST', 'today\'s words');
is(F.words(two), '$10,000 for a sale price up to $400,000, plus 2% of the portion from there to $600,000, plus 1.5% of the portion above $600,000, plus GST', 'two rates');
is(F.words({ flat: 9000, aboveType: 'none', min: 9500 }), '$9,000 flat fee, whatever the sale price, plus GST', 'flat, the minimum left to its own term');
is(F.least({ min: '9500' }), 'The fee is never less than $9,500, plus GST, whatever the sale price', 'the minimum, on its own'); is(F.least(one), '', 'none');
is(F.full(Object.assign({ min: 11000 }, one)), F.words(one) + '. ' + F.least({ min: 11000 }), 'both on one line'); is(F.full(one), F.words(one), 'without one, as it always read');
// a percentage of the whole price, and the kicker's two rows
{ const w = { aboveType: 'whole', pct: '3', min: '9,000' }, k = { aboveType: 'split', pct: '1', thr: '400,000', pct2: '10', min: '9,000' };
  is(F.at(w, 500000), 15000, 'a percentage'); is(F.at(w, 200000), 9000, 'the minimum on it'); is(F.at(w, 555555), 16666.65, 'to the cent'); is(F.words(w), '3% of the sale price, plus GST', 'its words'); is(F.missing(w), '', 'whole'); is(F.missing({ aboveType: 'whole' }), 'the percentage', 'missing');
  is(F.at(k, 300000), 9000, 'the kicker, under its minimum'); is(F.at(k, 400000), 9000, 'at the amount'); is(F.at(Object.assign({}, k, { min: '' }), 400000), 4000, 'with no minimum'); is(F.at(k, 500000), 14000, 'over it'); is(F.at(k, 3000000), 264000, 'and on');
  is(F.at(Object.assign({}, k, { thr: '1,000,000' }), 950000), 9500, 'an amount above the price'); is(F.words(k), '1% of the first $400,000 of the sale price, plus 10% of any part above $400,000, plus GST', 'its words');
  is(F.missing(k), '', 'whole'); [['pct', 'the first percentage'], ['thr', 'the price it goes up to'], ['pct2', 'the second percentage']].forEach(([x, m]) => is(F.missing(Object.assign({}, k, { [x]: '' })), m, 'missing ' + x)); }
[[{}, 'the fee'], [null, 'the fee'], [{ flat: 1 }, 'the price it covers'], [{ flat: 1, thr: 2 }, 'the rate above that price'], [{ flat: 1, thr: 2, aboveType: 'amount' }, 'the amount above that price'], [{ flat: 1, aboveType: 'none' }, ''], [one, ''], [two, ''],
  [Object.assign({}, one, { thr2: 600000 }), 'the second rate'], [Object.assign({}, one, { pct2: 1 }), 'the price the second rate starts at'], [Object.assign({}, two, { thr2: 300000 }), 'a second price above the first']].forEach(([f, w]) => is(F.missing(f), w, 'missing ' + JSON.stringify(f)));
ok(F.same(one, Object.assign({ other: 1, min: '' }, one)) && !F.same(one, two), 'the same fee, or not');
// a few to choose from: the same helpers take them, and one alone is just that fee
{ const w = { aboveType: 'whole', pct: '3', min: '9,000' }, n = { aboveType: 'none', flat: '18,000', min: '9,000' }, o = F.join([w, n]); is(JSON.stringify(F.join([w])), JSON.stringify(w), 'one'); is(F.list(o).length, 2, 'two'); is(JSON.stringify(F.pick(o)), JSON.stringify({ offers: [F.pick(w), F.pick(n)] }), 'picked');
  is(F.full(o), 'A choice of 3% of the sale price, plus GST; or $18,000 flat fee, whatever the sale price, plus GST. The fee is never less than $9,000, plus GST, whatever the sale price', 'on one line, the minimum said once'); is(F.missing(o), '', 'whole'); is(F.missing(F.join([w, { aboveType: 'none' }])), 'the fee', 'one not finished'); is(F.missing({ offers: [] }), 'the fee', 'none'); ok(F.same(o, F.join([w, n])) && !F.same(o, w), 'the same, or not'); }
// the graph: only where it can be drawn truly, and never a broken figure in it
{ const G = require('../src/fee-graph.js'), k = (o, r) => G.html(Object.assign({ aboveType: 'split', pct: '1', thr: '400000', pct2: '10' }, o), r, true), R = { lo: 450000, hi: 500000 };
  ok(/<svg/.test(k({}, R)) && /<svg/.test(k({}, null)) && /<svg/.test(k({ thr: '900000', min: '9000' }, R)) && /<svg/.test(k({ thr: '100000' }, { lo: 450000, hi: 450000 })), 'drawn with a range, without one, and with the amount outside it');
  [{ pct2: '86.95652' }, { pct2: '120' }, { thr: '99999999999999' }, { min: '99999999999' }].forEach(o => { const h = k(o, R); ok(!/<svg/.test(h) && /<table/.test(h) && h.length < 9000 && !/NaN|\$-/.test(h), 'the table alone: ' + JSON.stringify(o)); }); ok(!/\$-/.test(k({ thr: '6', min: '5000' }, null)) && /<svg/.test(k({ thr: '6', min: '5000' }, null)), 'half typed, money below nothing reads -$'); ok(!/NaN|Infinity/.test(k({}, R) + k({ min: '9000' }, R)) && k({ pct: '' }, R) === '', 'no broken figure'); }
console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
