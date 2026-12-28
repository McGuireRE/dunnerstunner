/* The marketing plan a seller builds on page two of their appraisal, and the one Tim checks (Tim, 28 December 2026: "completed right there at the
   appraisal"; "I can review it and uh, make corrections after the fact as well"). The rules only: which items a plan starts with, which can't sit
   together, and what it costs. The items and their prices are catalogue.js's: there is no second list. plan-ui.js draws it.
   A plan: { base: 'digital' | 'premium' | 'elite' | null, band, sel: { item: how many }, prep: [work from "Before you sell"] }.
   A plan's own price holds while everything in it is still there, whatever is added. Take something out and each item counts at its own price
   (Tim, 9:23pm 28 December 2026: "yes"). */
(() => {
  const cat = () => ({ C: typeof CATALOGUE !== 'undefined' ? CATALOGUE : [], I: typeof ITEMS !== 'undefined' ? ITEMS : {}, P: typeof PACKAGES !== 'undefined' ? PACKAGES : {}, D: typeof DX_PRICE !== 'undefined' ? DX_PRICE : {} });
  const cents = n => Math.round(n * 100) / 100, has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  // the Trade Me price goes by what the home is expected to sell for: the middle of the first range,
  // as Your campaign works it out
  const bandOf = ranges => { const r = (ranges || []).filter(x => x && x.low > 0 && x.high > 0)[0], v = r ? (r.low + r.high) / 2 : 0; return !v ? 'tm_mid' : v <= 400000 ? 'tm_lo' : v <= 1000000 ? 'tm_mid' : 'tm_hi'; };
  const planItems = (key, band) => { const P = cat().P[key], o = {}; if (P) Object.entries(P.items).forEach(([k, q]) => { o[k === 'TM' ? band : k] = q; }); return o; };
  const start = (key, band) => ({ base: has(cat().P, key) ? key : null, band, sel: Object.assign({ lim: 1 }, planItems(key, band)), prep: [] });
  const tier = sel => Object.keys(sel).find(k => (cat().I[k] || {}).group === 'rc');
  // can this one be ticked now? Digital Exposure only goes with Bronze, Silver or Gold
  const open = (sel, id) => id !== 'rc_dx' || !!cat().D[tier(sel)];
  const unit = (id, sel) => id === 'rc_dx' ? cat().D[tier(sel)] || 0 : (cat().I[id] || {}).price || 0;
  function set(plan, id, n) {
    const { I, D } = cat(), i = I[id]; if (!i || i.fixed || i.required) return plan; const sel = Object.assign({}, plan.sel), q = Math.max(0, Math.min(i.qty ? i.max : 1, Math.round(+n) || 0));
    if (!q) delete sel[id]; else { if (!open(sel, id)) return plan; if (i.group) Object.keys(sel).forEach(k => { if ((I[k] || {}).group === i.group) delete sel[k]; }); sel[id] = q; }
    if (!D[tier(sel)]) delete sel.rc_dx;
    return Object.assign({}, plan, { sel });
  }
  // only what the list has now, in its order, so a plan saved before an item was dropped still opens
  function clean(p, band) {
    const { C, I, P } = cat(), src = (p && p.sel) || {}, sel = { lim: 1 }; C.forEach(s => s.items.forEach(i => { const n = Math.round(+src[i.id]); if (!i.fixed && n > 0) sel[i.id] = Math.min(i.qty ? i.max : 1, n); }));
    return { base: p && has(P, p.base) ? p.base : null, band: p && /^tm_(lo|mid|hi)$/.test(p.band || '') ? p.band : band || 'tm_mid', sel, prep: Array.isArray(p && p.prep) ? p.prep.map(String) : [], quoted: Object.assign({}, p && p.quoted) };
  }
  // what is in one and not the other: [{ id, was, now }]
  function diff(a, b) { const x = a || {}, y = b || {}; return Object.keys(cat().I).filter(k => (x[k] || 0) !== (y[k] || 0)).map(id => ({ id, was: x[id] || 0, now: y[id] || 0 })); }
  // Trade Me's price band isn't their choice, so a plan counts as whole whichever band it holds
  const same = sel => Object.fromEntries(Object.entries(sel).map(([k, v]) => [/^tm_/.test(k) ? 'tm' : k, v]));
  const whole = plan => { if (!plan.base) return false; const s = same(plan.sel); return Object.entries(same(planItems(plan.base, plan.band))).every(([k, q]) => (s[k] || 0) >= q); };
  // { total, items (each at its own price), saving, kept (the plan's own price still counts), ask: how many have no price yet }
  function price(plan) {
    const { I, P } = cat(), q = plan.quoted || {}; let items = 0, ask = 0;
    Object.entries(plan.sel).forEach(([id, n]) => { const i = I[id]; if (!i || i.fixed) return; if (i.poa) { if (+q[id] > 0) items += +q[id]; else ask++; } else items += unit(id, plan.sel) * n; });
    (plan.prep || []).forEach(w => { if (+q[w] > 0) items += +q[w]; else ask++; });
    const kept = whole(plan), b = kept ? planItems(plan.base, Object.keys(plan.sel).find(k => /^tm_/.test(k)) || plan.band) : null, full = b ? Object.entries(b).reduce((s, [id, n]) => s + unit(id, b) * n, 0) : 0;
    const saving = kept ? cents(Math.max(0, full - P[plan.base].price)) : 0;
    return { total: cents(items - saving), items: cents(items), saving, kept, ask };
  }
  const name = id => { const i = cat().I[id]; return !i ? id : i.name; };
  // the plan in a few words: "Premium", "Premium, with changes", "Built item by item"
  function title(plan) { const P = cat().P[plan.base]; return !P ? 'Built item by item' : diff(same(plan.sel), same(planItems(plan.base, plan.band))).length || Object.keys(same(plan.sel)).some(k => k === 'tm' && !same(planItems(plan.base, plan.band)).tm) || (plan.prep || []).length ? P.name + ', with changes' : P.name; }
  // what the vendor's save sends (vendor_appraisal_plan_save), and the marketing package the campaign and the agreement start from
  const toSave = plan => { const p = price(plan); return { sel: plan.sel, base: plan.base, band: plan.band, prep: plan.prep || [], total: p.total, on_request: p.ask }; };
  function toPackage(plan) { const { I } = cat(), base = whole(plan) ? planItems(plan.base, plan.band) : null, items = {}; Object.entries(plan.sel).forEach(([k, n]) => { if (k !== 'lim' && I[k]) items[k] = n; });
    return { pkg: base ? plan.base : null, band: Object.keys(items).find(k => /^tm_/.test(k)) || plan.band, items, quoted: Object.fromEntries(Object.entries(plan.quoted || {}).filter(([k, v]) => I[k] && I[k].poa && items[k] && +v > 0).map(([k, v]) => [k, String(v)])),
      extras: (plan.prep || []).map(w => ({ name: w.slice(0, 120), price: +(plan.quoted || {})[w] > 0 ? String((plan.quoted || {})[w]) : '' })), override: '' }; }
  // an amount as he types one: "1,250" and "$450" are amounts, and "450 to 500" isn't one yet
  const amount = v => { const t = String(v == null ? '' : v).trim().replace(/^\$\s*/, ''); return /^(\d+|\d{1,3}(,\d{3})+)(\.\d*)?$/.test(t) ? +t.replace(/,/g, '') : 0; }, unclear = v => !!String(v == null ? '' : v).trim() && !amount(v) && !/^[$0.\s]+$/.test(String(v));
  // the prices in a package, by item, or by work in this appraisal
  function packageQuotes(k, prep) { const q = {}; Object.entries((k && k.quoted) || {}).forEach(([id, v]) => { if (amount(v) > 0) q[id] = amount(v); });
    ((k && k.extras) || []).forEach(x => { const w = x && (prep || []).find(y => y.slice(0, 120).trim() === String(x.name || '').trim()); if (w && amount(x.price) > 0) q[w] = amount(x.price); }); return q; }
  // the other way: a package from Your campaign as a plan, or null when the plan can't hold all of it (a price he set for the whole, an extra that isn't
  // work in this appraisal, or a price such as "450 to 500"), so nothing of his is ever dropped without a word
  function fromPackage(k, prep) {
    if (!k || String(k.override || '').trim()) return null; const { I, P } = cat(), X = (k.extras || []).filter(x => x && String(x.name || '').trim()), names = X.map(x => (prep || []).find(w => w.slice(0, 120).trim() === String(x.name).trim()));
    const items = Object.entries(k.items || {}).filter(([, n]) => +n > 0); if (names.some(n => !n) || items.some(([id]) => !I[id]) || !(items.length + X.length) || X.some(x => unclear(x.price)) || Object.values(k.quoted || {}).some(unclear)) return null;
    return clean({ base: has(P, k.pkg) ? k.pkg : null, band: k.band, sel: Object.assign({ lim: 1 }, Object.fromEntries(items)), prep: names, quoted: packageQuotes(k, prep) });
  }
  // the example picture for each item, one set of 17 (several items can share one); none for a report or a search
  const PICS = [['photosign', 'Photo sign'], ['sign', 'For Sale sign'], ['pointers', 'Pointer signs'], ['brochure', 'Brochure'], ['flyer', 'Flyer'], ['trademe', 'Trade Me ad'], ['realestate', 'realestate.co.nz ad'], ['social', 'Social media post'], ['newspaper', 'Newspaper ad'],
    ['webpage', 'Web page for a home'], ['floorplan', 'Floor plan'], ['staging', 'Virtual staging'], ['tv', 'Television ad'], ['photos', 'Listing photos'], ['twilight', 'Twilight photo'], ['drone', 'Drone photo'], ['video', 'Video tour']];
  const PIC_OF = { photosign: 'photosign', stdsign: 'sign', pointers: 'pointers', brochures: 'brochure', flyers: 'flyer', tm_lo: 'trademe', tm_mid: 'trademe', tm_hi: 'trademe', audience: 'trademe', portals: 'realestate', rc_bronze: 'realestate', rc_silver: 'realestate', rc_gold: 'realestate', rc_plat: 'realestate', rc_dx: 'social',
    s1: 'social', s2: 'social', s3: 'social', star4: 'newspaper', star2: 'newspaper', starfull: 'newspaper', odt8: 'newspaper', odt4: 'newspaper', odt2: 'newspaper', odtfull: 'newspaper', community: 'newspaper', landing: 'webpage', tour3d: 'floorplan', rooms: 'floorplan', x_staging: 'staging', tv: 'tv',
    agentph: 'photos', m_launch: 'photos', x_extra10: 'photos', x_twilight: 'twilight', x_drone: 'drone', x_section: 'drone', m_pv: 'video', m_full: 'video', x_video: 'video', storyvideo: 'video' };
  const api = { bandOf, planItems, start, set, open, unit, clean, diff, whole, price, name, title, toSave, toPackage, fromPackage, packageQuotes, amount, PICS, PIC_OF };
  if (typeof window !== 'undefined') window.APL = api; if (typeof module !== 'undefined') module.exports = api;
})();
