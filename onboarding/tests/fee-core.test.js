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
is(F.words({ flat: 9000, aboveType: 'none', min: 9500 }), '$9,000 flat fee, whatever the sale price, with a minimum of $9,500, plus GST', 'flat, with a minimum');
[[{}, 'the fee'], [null, 'the fee'], [{ flat: 1 }, 'the price it covers'], [{ flat: 1, thr: 2 }, 'the rate above that price'], [{ flat: 1, thr: 2, aboveType: 'amount' }, 'the amount above that price'], [{ flat: 1, aboveType: 'none' }, ''], [one, ''], [two, ''],
  [Object.assign({}, one, { thr2: 600000 }), 'the second rate'], [Object.assign({}, one, { pct2: 1 }), 'the price the second rate starts at'], [Object.assign({}, two, { thr2: 300000 }), 'a second price above the first']].forEach(([f, w]) => is(F.missing(f), w, 'missing ' + JSON.stringify(f)));
ok(F.same(one, Object.assign({ other: 1, min: '' }, one)) && !F.same(one, two), 'the same fee, or not');
console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
