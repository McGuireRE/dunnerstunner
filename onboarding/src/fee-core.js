// The fee, worked out in one place: what an agreement's figures come to at a price, in dollars and in words. No figure of Tim's is kept
// here (the repository is public): his usual ones are private, in the portal. An agreement's config holds a fee as it always has:
//   flat, thr (up to this price), aboveType: 'pct' | 'amount' | 'none', pct (of the part above thr), aboveAmt
// and may now hold (Tim, 9:01pm 28 December 2026: "not always linear", with a minimum):
//   thr2, pct2   a second rate, on the part above a second price       min   the least it comes to. Every figure is before GST
// and, since 29 December 2026 (Tim, 7:24am and 7:31am), two shapes with no set amount in them:
//   'whole'   pct of the whole sale price
//   'split'   pct up to thr, and pct2 of the part above it: the kicker, in two rows
// The minimum is its own term (Tim, 7:40am: "stated as a terms and condition and not part of the statement of the fee"): words() leaves it out and
// least() says it, so a page that shows one shows both. full() is the two together, for anywhere with room for only one line
// More than one can be offered for the sellers to choose from (Tim, 7:34am, "make them selectable"): { offers: [a fee, a fee] }, never in an agreement's own config,
// which holds the one they settle on. pick, same, missing and full take either; list() gives the fees in it and join() is the way back
(function (root) {
  'use strict';
  const num = v => parseFloat(String(v == null ? '' : v).replace(/[^0-9.]/g, '')) || 0, cents = n => Math.round(n * 100) / 100, GST = 0.15;
  const money = n => '$' + Number(n).toLocaleString('en-NZ', Number.isInteger(n) ? {} : { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const type = f => ['pct', 'amount', 'none', 'whole', 'split'].includes(f && f.aboveType) ? f.aboveType : 'pct', second = f => type(f) === 'pct' && num(f.thr2) > 0 && num(f.pct2) > 0;
  // before GST, at a sale price
  function at(f, price) {
    const p = num(price), flat = num(f.flat), thr = num(f.thr), t = type(f); if (t === 'whole' || t === 'split') return cents(Math.max(t === 'whole' ? p * num(f.pct) / 100 : Math.min(p, thr) * num(f.pct) / 100 + Math.max(0, p - thr) * num(f.pct2) / 100, num(f.min)));
    let fee = flat;
    if (t === 'amount' && p > thr) fee += num(f.aboveAmt);
    if (t === 'pct' && p > thr) { const top = second(f) ? Math.max(thr, Math.min(p, num(f.thr2))) : p; fee += (top - thr) * num(f.pct) / 100 + (p - top) * num(f.pct2) / 100; }
    return cents(Math.max(fee, num(f.min)));
  }
  // { price, fee, gst, total, keep }: what the seller pays, and has left before anything else is paid
  const shown = (f, price) => { const p = num(price), fee = at(f, p), gst = cents(fee * GST); return { price: p, fee, gst, total: cents(fee + gst), keep: cents(p - fee - gst) }; };
  // what is still missing before anyone can be shown it, or agree to it, in words; '' when it is whole
  function missing(f) {
    if (f && Array.isArray(f.offers)) return f.offers.map(missing).find(Boolean) || (f.offers.length ? '' : 'the fee');
    const t = type(f || {}); if (t === 'whole') return num(f.pct) ? '' : 'the percentage';
    if (t === 'split') return !num(f.pct) ? 'the first percentage' : !num(f.thr) ? 'the price it goes up to' : num(f.pct2) ? '' : 'the second percentage';
    if (!f || !num(f.flat)) return 'the fee'; if (t === 'none') return ''; if (!num(f.thr)) return 'the price it covers'; if (t === 'amount') return num(f.aboveAmt) ? '' : 'the amount above that price'; if (!num(f.pct)) return 'the rate above that price';
    const a = num(f.thr2) > 0, b = num(f.pct2) > 0; return a === b ? a && num(f.thr2) <= num(f.thr) ? 'a second price above the first' : '' : a ? 'the second rate' : 'the price the second rate starts at';
  }
  // an agreement with neither a second rate nor a minimum reads exactly as it always has
  // (one with no figure in it at all has none to say: one short process, 138, starts an agreement without his fee)
  function words(f) {
    if (!f || !['flat', 'pct', 'aboveAmt', 'pct2'].some(k => String(f[k] == null ? '' : f[k]).trim())) return 'Not filled in yet';
    const t = type(f); if (t === 'none') return `${money(num(f.flat))} flat fee, whatever the sale price, plus GST`; if (t === 'whole') return `${num(f.pct)}% of the sale price, plus GST`;
    if (t === 'split') return `${num(f.pct)}% of the first ${money(num(f.thr))} of the sale price, plus ${num(f.pct2)}% of any part above ${money(num(f.thr))}, plus GST`;
    const base = `${money(num(f.flat))} for a sale price up to ${money(num(f.thr))}`; if (t === 'amount') return `${base}, plus a further ${money(num(f.aboveAmt))} if the sale price is above that, plus GST`;
    return second(f) ? `${base}, plus ${num(f.pct)}% of the portion from there to ${money(num(f.thr2))}, plus ${num(f.pct2)}% of the portion above ${money(num(f.thr2))}, plus GST` : `${base}, plus ${f.pct}% of the portion above, plus GST`;
  }
  const least = f => num(f && f.min) ? `The fee is never less than ${money(num(f.min))}, plus GST, whatever the sale price` : '', one = f => words(f) + (least(f) ? `. ${least(f)}` : '');
  const full = f => { const L = list(f); return L.length < 2 ? one(L[0] || f) : `A choice of ${L.map(words).join('; or ')}${least(L[0]) ? `. ${least(L[0])}` : ''}`; };
  const KEYS = ['flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min'];
  // only the fee's own figures, in a fixed order: two fees are the same when these are
  const pick = f => f && Array.isArray(f.offers) ? { offers: f.offers.map(pick) } : Object.fromEntries(KEYS.filter(k => f && f[k] != null && String(f[k]).trim() !== '').map(k => [k, String(f[k]).trim()])), same = (a, b) => JSON.stringify(pick(a)) === JSON.stringify(pick(b));
  const list = f => f && Array.isArray(f.offers) ? f.offers.map(pick) : [pick(f)], join = L => L.length === 1 ? L[0] : { offers: L };
  const API = { at, shown, missing, words, least, full, type, pick, same, list, join, KEYS }; root.FEE = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
