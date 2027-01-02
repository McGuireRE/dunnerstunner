/* The marketing plan a seller builds on page two of their appraisal, and the one Tim checks (Tim, 28 December 2026: "completed right there at the
   appraisal"; "I can review it and uh, make corrections after the fact as well"). The rules only: which items a plan starts with, which can't sit
   together, and what it costs. The items and their prices are catalogue.js's: there is no second list. plan-ui.js draws it.
   A plan: { base: 'digital' | 'premium' | 'elite' | null, band, sel: { item: how many }, prep: [work from "Before you sell"] }.
   The price, one rule on every screen (Tim, 2:58pm 1 January 2027: "never pay more with removal"): the package's price plus anything added, or
   every item at its own price, whichever is less. Something put in place of another of the same kind (Silver, then Gold) adds only the difference.
   Who supplies the LIM (Tim, 2 January 2027: "make it possible to deselect the LIM. we just need to ask whether they will supply, or leave to me"): sel holds
   lim (Tim orders it) or lim_own (the sellers supply it), never both, and one from before holds lim. It is their answer about the home, not a change to a
   package: a package stays itself, at its price less the LIM's own.
   From price list 3 (Tim, 2 January 2027: "let's black box each of the packages (no prices on components), and just list what each gets them. they can either
   choose the custom builder (default - prices on each component) or tap a button with the packages"): a plan is a package, whole, with anything extra on top, or
   it is a list of their own (base null). Nothing comes out of a package, and a list of their own never costs more than a package that holds all of it. A
   package's price there is without the LIM. Lists 1 and 2 keep the rule above.
   book: which price list it was chosen from (catalogue.js). A list keeps the prices it was chosen at until a package is tapped again. */
(() => {
  const cat = () => ({ C: typeof CATALOGUE !== 'undefined' ? CATALOGUE : [], I: typeof ITEMS !== 'undefined' ? ITEMS : {}, P: typeof PACKAGES !== 'undefined' ? PACKAGES : {}, D: typeof DX_PRICE !== 'undefined' ? DX_PRICE : {} });
  const now = () => typeof BOOK !== 'undefined' ? BOOK : 1, bookOf = p => { const b = Math.floor(+(p && p.book)); return b >= 1 && b <= now() ? b : 1; };
  const inBook = (kind, key, book) => typeof bookPrice !== 'undefined' ? bookPrice(kind, key, book) : ((kind === 'packages' ? cat().P : cat().I)[key] || {}).price || 0;
  // boxed: from list 3, a package is whole and shows no price on what is in it. packPrice: as it is named to people, without the LIM from list 3. packAll: with it
  const boxed = p => (typeof p === 'number' ? p : bookOf(p)) >= 3, packPrice = (key, book) => inBook('packages', key, book == null ? now() : book), packAll = (key, book) => packPrice(key, book) + (boxed(book) ? inBook('items', 'lim', book) : 0);
  // what is on a price list: an item can come (from) or go (last), and a list chosen before then keeps showing it
  const listed = (i, book) => { const b = book == null ? now() : book >= 1 ? Math.floor(book) : 1; return !!i && !(i.from > b) && !(i.last < b); }, secs = book => cat().C.map(s => Object.assign({}, s, { items: s.items.filter(i => listed(i, book)) })).filter(s => s.items.length);
  const cents = n => Math.round(n * 100) / 100, has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  // the Trade Me price goes by what the home is expected to sell for: the middle of the first range,
  // as Your campaign works it out
  const bandOf = ranges => { const r = (ranges || []).filter(x => x && x.low > 0 && x.high > 0)[0], v = r ? (r.low + r.high) / 2 : 0; return !v ? 'tm_mid' : v <= 400000 ? 'tm_lo' : v <= 1000000 ? 'tm_mid' : 'tm_hi'; };
  const holds = (key, band, book) => typeof packHolds !== 'undefined' ? packHolds(key, book, band) : (cat().P[key] || {}).items || {};
  const planItems = (key, band, book) => { const o = {}; if (cat().P[key]) Object.entries(holds(key, band, book || now())).forEach(([k, q]) => { o[k === 'TM' ? band : k] = q; }); return o; };
  // do the sellers supply the LIM, and the same plan with that answer
  const limOwn = p => +((p && p.sel) || {}).lim_own > 0;
  const withLim = (p, own) => { const sel = Object.assign(own ? { lim_own: 1 } : { lim: 1 }, p.sel); delete sel[own ? 'lim' : 'lim_own']; return Object.assign({}, p, { sel }); };
  const start = (key, band, book, own) => withLim({ book: book || now(), base: has(cat().P, key) ? key : null, band, sel: Object.assign({ lim: 1 }, planItems(key, band, book || now())), prep: [] }, own);
  // the package he recommends, with his own changes to it where he made any (ticks: every item in it, Trade Me as TM, whose band is the home's)
  // From list 3 the ticks beside a package are only what is on top of it
  const recommended = (key, band, ticks, book) => { const s = start(key, band, book); if (boxed(s) && s.base && ticks) { const sel = Object.assign({}, s.sel); Object.entries(ticks).forEach(([k, n]) => { if (k !== 'lim' && k !== 'lim_own') sel[k === 'TM' ? band : k] = (sel[k === 'TM' ? band : k] || 0) + n; }); return clean(withLim(Object.assign(s, { sel }), +ticks.lim_own > 0), band); } return ticks && Object.keys(ticks).length ? clean(Object.assign(s, { sel: Object.fromEntries(Object.entries(ticks).map(([k, n]) => [k === 'TM' ? band : k, n])) }), band) : s; };
  // what is on a plan that its package doesn't hold: { item: how many more }
  const extra = plan => { const b = planItems(plan.base, bandIn(plan), bookOf(plan)); return Object.fromEntries(Object.entries(plan.sel).map(([k, n]) => [k, k === 'lim' || k === 'lim_own' ? 0 : n - (b[k] || 0)]).filter(([, n]) => n > 0)); };
  const bandIn = plan => Object.keys(plan.sel).find(k => /^tm_/.test(k)) || plan.band;
  const ticksOf = plan => boxed(plan) && has(cat().P, plan.base) ? Object.assign(limOwn(plan) ? { lim_own: 1 } : {}, extra(plan)) : Object.fromEntries(Object.entries(plan.sel).map(([k, n]) => [/^tm_/.test(k) ? 'TM' : k, n]));
  // can it go on top of a package? Not a second of something it has one of (an upgrade, the photos, the social campaign, Trade Me)
  const fits = (plan, id) => { const { I } = cat(), i = I[id] || {}, b = planItems(plan.base, bandIn(plan), bookOf(plan)); return !(i.fixed || i.required) && listed(i, bookOf(plan)) && open(plan.sel, id) && !(i.group ? Object.keys(b).some(k => (I[k] || {}).group === i.group) : b[id] && !i.qty); };
  const tier = sel => Object.keys(sel).find(k => (cat().I[k] || {}).group === 'rc');
  // can this one be ticked now? Digital Exposure only goes with Bronze, Silver or Gold
  const open = (sel, id) => id !== 'rc_dx' || !!cat().D[tier(sel)];
  const unit = (id, sel, book) => id === 'rc_dx' ? cat().D[tier(sel)] || 0 : inBook('items', id, book == null ? now() : book);
  function set(plan, id, n) {
    const { I, D } = cat(), i = I[id]; if (!i || i.fixed || i.required || (n > 0 && !listed(i, bookOf(plan)))) return plan; const pk = boxed(plan) && has(cat().P, plan.base) ? planItems(plan.base, bandIn(plan), bookOf(plan)) : null; if (pk && !fits(plan, id)) return plan;
    const sel = Object.assign({}, plan.sel), q = Math.max(pk && pk[id] || 0, Math.min(i.qty ? i.max : 1, Math.round(+n) || 0));
    if (!q) delete sel[id]; else { if (!open(sel, id)) return plan; if (i.group) Object.keys(sel).forEach(k => { if ((I[k] || {}).group === i.group) delete sel[k]; }); sel[id] = q; }
    if (!D[tier(sel)]) delete sel.rc_dx;
    return Object.assign({}, plan, { sel });
  }
  // only what the list has now, in its order, so a plan saved before an item was dropped still opens
  function clean(p, band) {
    const { C, I, P } = cat(), src = (p && p.sel) || {}, sel = limOwn(p) ? { lim_own: 1 } : { lim: 1 }; C.forEach(s => s.items.forEach(i => { const n = Math.round(+src[i.id]); if (!i.fixed && i.id !== 'lim' && n > 0 && listed(i, bookOf(p))) sel[i.id] = Math.min(i.qty ? i.max : 1, n); }));
    const base = p && has(P, p.base) && (!boxed(p) || Object.entries(planItems(p.base, bandIn({ sel, band }), bookOf(p))).every(([k, q]) => k === 'lim' || (sel[k] || 0) >= q)) ? p.base : null;   // from list 3, one with something missing is a list of their own
    return { ...(p && p.book ? { book: bookOf(p) } : {}), base, band: p && /^tm_(lo|mid|hi)$/.test(p.band || '') ? p.band : band || 'tm_mid', sel, prep: Array.isArray(p && p.prep) ? p.prep.map(String) : [], quoted: Object.assign({}, p && p.quoted) };
  }
  // what is in one and not the other: [{ id, was, now }]
  function diff(a, b) { const x = a || {}, y = b || {}; return Object.keys(cat().I).filter(k => (x[k] || 0) !== (y[k] || 0)).map(id => ({ id, was: x[id] || 0, now: y[id] || 0 })); }
  // Trade Me's price band isn't their choice, and who supplies the LIM isn't part of a package, so a plan counts as whole whichever it holds
  const same = sel => Object.fromEntries(Object.entries(sel).map(([k, v]) => [/^tm_/.test(k) ? 'tm' : k === 'lim_own' ? 'lim' : k, v]));
  const whole = plan => { if (!plan.base) return false; const s = same(plan.sel); return Object.entries(same(planItems(plan.base, bandIn(plan), bookOf(plan)))).every(([k, q]) => k === 'lim' || (s[k] || 0) >= q); };
  // what each thing costs, an either-or group (the realestate.co.nz upgrade with its Digital Exposure, the media, the social campaign, Trade Me) being one thing
  const things = (sel, book) => { const o = {}; Object.entries(sel).forEach(([id, n]) => { const i = cat().I[id]; if (!i || i.fixed || i.poa) return; const g = id === 'rc_dx' ? 'rc' : i.group || id; o[g] = (o[g] || 0) + unit(id, sel, book) * n; }); return o; };
  // { total, items (each at its own price), saving, kept (the package's own price still holds the total), ask: how many have no price yet }
  function price(plan) {
    const { I, P } = cat(), q = plan.quoted || {}, book = bookOf(plan), mine = things(plan.sel, book); let ask = 0, quotes = 0;
    Object.keys(plan.sel).forEach(id => { if (!(I[id] || {}).poa) return; if (+q[id] > 0) quotes += +q[id]; else ask++; });
    (plan.prep || []).forEach(w => { if (+q[w] > 0) quotes += +q[w]; else ask++; });
    const own = Object.values(mine).reduce((s, n) => s + n, 0); let best = own;
    // what a package comes to with this list's extras on top of it
    const by = key => { const b = things(planItems(key, bandIn(plan), book), book); return packAll(key, book) - (limOwn(plan) ? unit('lim', plan.sel, book) : 0) + Object.entries(mine).reduce((s, [g, n]) => s + Math.max(0, n - (b[g] || 0)), 0); };
    if (boxed(book)) {
      if (has(P, plan.base)) { const t = by(plan.base); return { total: cents(t + quotes), items: cents(t + quotes), saving: 0, kept: true, ask }; }
      // cap: the package that holds all of a list of their own, where that is what the total stops at
      let cap = null; Object.keys(P).forEach(k => { const b = planItems(k, bandIn(plan), book); if (!Object.entries(plan.sel).every(([id, n]) => id === 'lim' || id === 'lim_own' || (I[id] || {}).poa || n <= (b[id] || 0))) return; const t = by(k); if (cents(t) < cents(best)) { best = t; cap = k; } }); return { total: cents(best + quotes), items: cents(own + quotes), saving: cents(own - best), kept: !!cap, cap, ask };
    }
    if (has(P, plan.base)) best = Math.min(own, by(plan.base));
    return { total: cents(best + quotes), items: cents(own + quotes), saving: cents(own - best), kept: has(P, plan.base) && cents(best) < cents(own), ask };
  }
  // the same list at today's prices, and whether that would move its total
  // An earlier package, whole, is today's with the same extras on it; one he had taken something out of is a list of their own. An item no longer on the list gives
  // way to what took its place (a realestate.co.nz upgrade to the basic listing), or comes off
  const carry = (sel, to) => { const o = {}; Object.entries(sel).forEach(([k, n]) => { const i = cat().I[k]; if (!i || listed(i, to)) o[k] = n; else if (i.then) o[i.then] = 1; }); return o; };
  const today = plan => { const to = now(); if (bookOf(plan) >= to) return Object.assign({}, plan, { book: to }); const sel = carry(plan.sel, to); if (!boxed(to) || !has(cat().P, plan.base)) return Object.assign({}, plan, { book: to, sel }); if (!whole(plan)) return Object.assign({}, plan, { book: to, base: null, sel });
    let p = Object.assign({}, plan, start(plan.base, bandIn(plan), to, limOwn(plan)), { prep: plan.prep || [], quoted: plan.quoted || {} }); Object.entries(carry(extra(plan), to)).forEach(([k, n]) => { p = set(p, k, (p.sel[k] || 0) + n); }); return p; }, stale = plan => bookOf(plan) < now() && price(plan).total !== price(today(plan)).total;
  // a campaign as Your campaign keeps it, brought on to today's list: its package or items, with its own extras, quotes and agreed total as they were. None stays none
  const campToday = k => { if (!k || bookOf(k) >= now()) return k || null; const p = today({ base: has(cat().P, k.pkg) ? k.pkg : null, band: k.band || 'tm_mid', book: k.book, sel: withLim({ sel: k.items || {} }, limOwn({ sel: k.items })).sel }), items = Object.assign({}, p.sel); delete items.lim;
    return Object.assign({}, k, { pkg: p.base, band: bandIn(p), items, book: now() }); };
  // what a whole package comes to, as the list adds it up: never more than its items at their own prices
  const packTotal = (key, band, book, own) => price(start(key, band || 'tm_mid', book, own)).total;
  // what the button for a package says: from list 3, its price without the LIM
  const button = (key, band, book, own) => boxed(book == null ? now() : book) ? packPrice(key, book) : packTotal(key, band, book, own);
  // the price list for a recommendation made at an earlier one and not sent yet: that one while it costs less, else today's
  const held = (plan, was) => { const p = Object.assign({}, plan, { book: was }); return bookOf(p) < now() && price(p).total < price(today(p)).total ? bookOf(p) : now(); };
  const name = id => { const i = cat().I[id]; return !i ? id : i.name; };
  // exactly what the package holds, whichever Trade Me band, and nothing else
  const pure = plan => { if (!has(cat().P, plan.base)) return false; const b = same(planItems(plan.base, bandIn(plan), bookOf(plan))); return !diff(same(plan.sel), b).length && !same(plan.sel).tm === !b.tm && !(plan.prep || []).length; };
  // the plan in a few words: "Premium", "Premium, with changes", "Built item by item"
  function title(plan) { const P = cat().P[plan.base]; return !P ? 'Built item by item' : pure(plan) ? P.name : P.name + (boxed(plan) ? ', with extras' : ', with changes'); }
  // what the vendor's save sends (vendor_appraisal_plan_save), and the marketing package the campaign and the agreement start from
  const toSave = plan => { const p = price(plan); return { book: bookOf(plan), sel: plan.sel, base: plan.base, band: plan.band, prep: plan.prep || [], total: p.total, on_request: p.ask }; };
  function toPackage(plan) { const { I, P } = cat(), items = {}; Object.entries(plan.sel).forEach(([k, n]) => { if (k !== 'lim' && I[k] || k === 'lim_own') items[k] = n; });
    return { book: bookOf(plan), pkg: has(P, plan.base) ? plan.base : null, band: Object.keys(items).find(k => /^tm_/.test(k)) || plan.band, items, quoted: Object.fromEntries(Object.entries(plan.quoted || {}).filter(([k, v]) => I[k] && I[k].poa && items[k] && +v > 0).map(([k, v]) => [k, String(v)])),
      extras: (plan.prep || []).map(w => ({ name: w.slice(0, 120), price: +(plan.quoted || {})[w] > 0 ? String((plan.quoted || {})[w]) : '' })), override: '' }; }
  // the package one settled before 1 January 2027 was kept as: no number for its price list, and its package's name only while everything was still in it
  const toPackageOld = plan => { const k = toPackage(plan); delete k.book; if (!whole(plan)) k.pkg = null; return k; };
  // an amount as he types one: "1,250" and "$450" are amounts, and "450 to 500" isn't one yet
  const amount = v => { const t = String(v == null ? '' : v).trim().replace(/^\$\s*/, ''); return /^(\d+|\d{1,3}(,\d{3})+)(\.\d*)?$/.test(t) ? +t.replace(/,/g, '') : 0; }, unclear = v => !!String(v == null ? '' : v).trim() && !amount(v) && !/^[$0.\s]+$/.test(String(v));
  // the prices in a package, by item, or by work in this appraisal
  function packageQuotes(k, prep) { const q = {}; Object.entries((k && k.quoted) || {}).forEach(([id, v]) => { if (amount(v) > 0) q[id] = amount(v); });
    ((k && k.extras) || []).forEach(x => { const w = x && (prep || []).find(y => y.slice(0, 120).trim() === String(x.name || '').trim()); if (w && amount(x.price) > 0) q[w] = amount(x.price); }); return q; }
  // a package in Your campaign with nothing chosen in it but who supplies the LIM: their answer, and no package
  const onlyLim = k => !!k && !has(cat().P, k.pkg) && !String(k.override || '').trim() && !(k.extras || []).some(x => x && String(x.name || '').trim()) && Object.entries(k.items || {}).every(([id, n]) => id === 'lim' || id === 'lim_own' || !(+n > 0));
  // the other way: a package from Your campaign as a plan, or null when the plan can't hold all of it (a price he set for the whole, an extra that isn't
  // work in this appraisal, or a price such as "450 to 500"), so nothing of his is ever dropped without a word
  function fromPackage(k, prep) {
    if (!k || String(k.override || '').trim()) return null; const { I, P } = cat(), X = (k.extras || []).filter(x => x && String(x.name || '').trim()), names = X.map(x => (prep || []).find(w => w.slice(0, 120).trim() === String(x.name).trim()));
    const items = Object.entries(k.items || {}).filter(([, n]) => +n > 0); if (names.some(n => !n) || items.some(([id]) => !I[id] && id !== 'lim_own') || onlyLim(k) || !(items.length + X.length) || X.some(x => unclear(x.price)) || Object.values(k.quoted || {}).some(unclear)) return null;
    return clean({ book: k.book, base: has(P, k.pkg) ? k.pkg : null, band: k.band, sel: Object.assign({ lim: 1 }, Object.fromEntries(items)), prep: names, quoted: packageQuotes(k, prep) });
  }
  // the example picture for each item, one set of 17 (several items can share one); none for a report or a search
  const PICS = [['photosign', 'Photo sign'], ['sign', 'For Sale sign'], ['pointers', 'Pointer signs'], ['brochure', 'Brochure'], ['flyer', 'Flyer'], ['trademe', 'Trade Me ad'], ['realestate', 'realestate.co.nz ad'], ['social', 'Social media post'], ['newspaper', 'Newspaper ad'],
    ['webpage', 'Web page for a home'], ['floorplan', 'Floor plan'], ['staging', 'Virtual staging'], ['tv', 'Television ad'], ['photos', 'Listing photos'], ['twilight', 'Twilight photo'], ['drone', 'Drone photo'], ['video', 'Video tour']];
  const PIC_OF = { photosign: 'photosign', stdsign: 'sign', pointers: 'pointers', brochures: 'brochure', flyers: 'flyer', tm_lo: 'trademe', tm_mid: 'trademe', tm_hi: 'trademe', audience: 'trademe', portals: 'realestate', rc_bronze: 'realestate', rc_silver: 'realestate', rc_gold: 'realestate', rc_plat: 'realestate', rc_dx: 'social',
    s1: 'social', s2: 'social', s3: 'social', star4: 'newspaper', star2: 'newspaper', starfull: 'newspaper', odt8: 'newspaper', odt4: 'newspaper', odt2: 'newspaper', odtfull: 'newspaper', rc_std: 'realestate', portals_int: 'realestate', community: 'newspaper', landing: 'webpage', tour3d: 'floorplan', rooms: 'floorplan', x_staging: 'staging', tv: 'tv',
    agentph: 'photos', m_launch: 'photos', x_extra10: 'photos', x_twilight: 'twilight', x_drone: 'drone', x_section: 'drone', m_pv: 'video', m_full: 'video', x_video: 'video', storyvideo: 'video' };
  const api = { listed, secs, campToday, bandOf, holds, planItems, limOwn, withLim, start, recommended, ticksOf, set, open, unit, clean, diff, whole, price, name, title, toSave, toPackage, toPackageOld, now, bookOf, packPrice, packTotal, button, boxed, extra, fits, onlyLim, today, stale, held, pure, fromPackage, packageQuotes, amount, PICS, PIC_OF };
  if (typeof window !== 'undefined') window.APL = api; if (typeof module !== 'undefined') module.exports = api;
})();
