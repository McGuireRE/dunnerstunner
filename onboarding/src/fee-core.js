// The fee, worked out in one place: what an agreement's figures come to at a price, in dollars and in words. No figure of Tim's is kept
// here (the repository is public): his usual ones are private, in the portal. An agreement's config holds a fee as it always has:
//   flat, thr (up to this price), aboveType: 'pct' | 'amount' | 'none', pct (of the part above thr), aboveAmt
// and may now hold (Tim, 9:01pm 28 December 2026: "not always linear", with a minimum):
//   thr2, pct2   a second rate, on the part above a second price       min   the least it comes to. Every figure is before GST
(function (root) {
  'use strict';
  const num = v => parseFloat(String(v == null ? '' : v).replace(/[^0-9.]/g, '')) || 0, cents = n => Math.round(n * 100) / 100, GST = 0.15;
  const money = n => '$' + Number(n).toLocaleString('en-NZ', Number.isInteger(n) ? {} : { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const type = f => ['pct', 'amount', 'none'].includes(f && f.aboveType) ? f.aboveType : 'pct', second = f => type(f) === 'pct' && num(f.thr2) > 0 && num(f.pct2) > 0;
  // before GST, at a sale price
  function at(f, price) {
    const p = num(price), flat = num(f.flat), thr = num(f.thr), t = type(f); let fee = flat;
    if (t === 'amount' && p > thr) fee += num(f.aboveAmt);
    if (t === 'pct' && p > thr) { const top = second(f) ? Math.max(thr, Math.min(p, num(f.thr2))) : p; fee += (top - thr) * num(f.pct) / 100 + (p - top) * num(f.pct2) / 100; }
    return cents(Math.max(fee, num(f.min)));
  }
  // { price, fee, gst, total, keep }: what the seller pays, and has left before anything else is paid
  const shown = (f, price) => { const p = num(price), fee = at(f, p), gst = cents(fee * GST); return { price: p, fee, gst, total: cents(fee + gst), keep: cents(p - fee - gst) }; };
  // what is still missing before anyone can be shown it, or agree to it, in words; '' when it is whole
  function missing(f) {
    const t = type(f || {}); if (!f || !num(f.flat)) return 'the fee'; if (t === 'none') return ''; if (!num(f.thr)) return 'the price it covers'; if (t === 'amount') return num(f.aboveAmt) ? '' : 'the amount above that price'; if (!num(f.pct)) return 'the rate above that price';
    const a = num(f.thr2) > 0, b = num(f.pct2) > 0; return a === b ? a && num(f.thr2) <= num(f.thr) ? 'a second price above the first' : '' : a ? 'the second rate' : 'the price the second rate starts at';
  }
  // an agreement with neither a second rate nor a minimum reads exactly as it always has
  function words(f) {
    const t = type(f), m = num(f.min) ? `, with a minimum of ${money(num(f.min))}` : ''; if (t === 'none') return `${money(num(f.flat))} flat fee, whatever the sale price${m}, plus GST`;
    const base = `${money(num(f.flat))} for a sale price up to ${money(num(f.thr))}`; if (t === 'amount') return `${base}, plus a further ${money(num(f.aboveAmt))} if the sale price is above that${m}, plus GST`;
    return second(f) ? `${base}, plus ${num(f.pct)}% of the portion from there to ${money(num(f.thr2))}, plus ${num(f.pct2)}% of the portion above ${money(num(f.thr2))}${m}, plus GST` : `${base}, plus ${f.pct}% of the portion above${m}, plus GST`;
  }
  const KEYS = ['flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min'];
  // only the fee's own figures, in a fixed order: two fees are the same when these are
  const pick = f => Object.fromEntries(KEYS.filter(k => f && f[k] != null && String(f[k]).trim() !== '').map(k => [k, String(f[k]).trim()])), same = (a, b) => JSON.stringify(pick(a)) === JSON.stringify(pick(b));
  const API = { at, shown, missing, words, pick, same, KEYS }; root.FEE = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
