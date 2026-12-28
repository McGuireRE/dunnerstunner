// Professionals: lawyers, agents and recommended trades on the People page's tiles (Tim, 28 December 2026; PROFESSIONALS-PLAN.md). Rules
// only: the headings, who comes first, the search, and which side of the People page someone shows on. No page, no database, no storage.
// A row, whichever list it came from:
//   { key, contact_id, name, business, kind: 'lawyer' | 'agent' | 'trade', areas: [], property, trades: [], agency, starred, position, find }
(function () {
  const NONE = 'Not listed yet';
  const LAW = ['Property', 'Relationship and family', 'Trusts and wills', 'Business', 'Employment', 'Intellectual property', 'Disputes and court'];
  const TRADES = ['Builders', 'Architects', 'Painters', 'Roofers', 'Handymen', 'Curtains', 'Designers'];
  // the categories he can put on his list with one tap (Tim, 9:15pm 28 December 2026: "add more caregories of tradespeople and property professionals too").
  // The ones in TRADES are on it from the start; anything else he types himself
  const MORE = [['Trades', ['Builders', 'Painters', 'Roofers', 'Handymen', 'Curtains', 'Plumbers', 'Electricians', 'Plasterers', 'Joiners', 'Tilers', 'Flooring', 'Glaziers', 'Drainlayers', 'Heat pumps', 'Insulation', 'Concrete and paving', 'Fencing', 'Gardeners', 'Landscapers', 'Arborists', 'Cleaners', 'House washing', 'Rubbish removal', 'Movers', 'Locksmiths']],
    ['Property professionals', ['Architects', 'Designers', 'Mortgage brokers', 'Registered valuers', 'Building inspectors', 'Surveyors', 'Quantity surveyors', 'Structural engineers', 'Draughtspeople', 'Planners', 'Home stagers', 'Photographers', 'Property managers', 'Insurance brokers', 'Accountants']]];
  // the register's word, folded, to his heading. A word not here is a heading of its own, so nothing a lawyer lists is ever lost
  const FROM = { 'property': 0, 'lending': 0, 'selling real estate': 0, 'family': 1, 'relationship property': 1, 'trusts and estates': 2, 'wills and estates': 2, 'company commercial': 3, 'bank finance': 3, 'tax': 3,
    'employment': 4, 'intellectual property': 5, 'civil litigation': 6, 'mediation': 6, 'arbitration': 6 };
  const clean = v => String(v == null ? '' : v).replace(/\s+/g, ' ').trim();
  const fold = v => clean(v).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/&/g, ' and ').replace(/['\u2018\u2019`]/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
  const once = list => { const seen = new Set(); return list.map(clean).filter(x => x && !seen.has(fold(x)) && seen.add(fold(x))); };
  const heading = area => { const f = fold(area), i = Object.prototype.hasOwnProperty.call(FROM, f) ? FROM[f] : -1; return i >= 0 ? LAW[i] : LAW.find(h => fold(h) === f) || clean(area); };
  // property: the directory's own mark, so a Property Law Section member with no area listed is still found under Property
  const lawHeads = r => { const h = once([...(r.property ? [LAW[0]] : []), ...(r.areas || []).map(heading)]); return h.length ? h : [NONE]; };
  const heads = r => r.kind === 'lawyer' ? lawHeads(r) : r.kind === 'agent' ? [clean(r.agency) || 'No agency given'] : (t => t.length ? t : [NONE])(once(r.trades || []));

  // a competing agent is never a recommendation
  const canStar = r => r.kind !== 'agent';
  const starred = r => canStar(r) && !!r.starred;
  const byName = (a, b) => clean(a.name || a.business).localeCompare(clean(b.name || b.business), 'en-NZ', { sensitivity: 'base' }) || String(a.key).localeCompare(String(b.key));
  // the starred first, in the order he dragged them to (one not placed yet goes after those that are), then everyone else A to Z
  const place = r => Number.isFinite(r.position) ? r.position : Infinity;
  const order = (a, b) => { const s = starred(b) - starred(a); if (s) return s; if (starred(a) && place(a) !== place(b)) return place(a) < place(b) ? -1 : 1; return byName(a, b); };

  // the headings of one side, in order: the known ones first as listed, any others A to Z, "Not listed yet" last; agencies all A to Z
  const known = kind => kind === 'lawyer' ? LAW : kind === 'trade' ? TRADES : [];
  function headOrder(kind) { const K = known(kind).map(fold), at = h => h === NONE ? 1e6 : (i => i < 0 ? 1e5 : i)(K.indexOf(fold(h))); return (a, b) => at(a) - at(b) || a.localeCompare(b, 'en-NZ', { sensitivity: 'base' }); }
  // [{ head, rows }]. Someone with several specialities is under each. only: one heading, from its chip
  function groups(rows, kind, only) { const by = new Map();
    rows.filter(r => r.kind === kind).forEach(r => heads(r).forEach(h => { const k = fold(h); if (!by.has(k)) by.set(k, { head: (known(kind).find(x => fold(x) === k)) || h, rows: [] }); by.get(k).rows.push(r); }));
    const o = headOrder(kind); return [...by.values()].filter(g => !only || fold(g.head) === fold(only)).sort((a, b) => o(a.head, b.head)).map(g => ({ head: g.head, rows: g.rows.sort(order) })); }
  // every category there is to choose from: [{ head, items: [{ t, on, n }] }]. extras: his own list, { item, hidden }. on: on his list, because it was
  // from the start and he hasn't hidden it, he added it, or somebody (n of them) is under it. "Your own" is what isn't in MORE, A to Z
  function cats(extras, rows) { const X = extras || [], n = new Map(), word = new Map(), std = new Set(TRADES.map(fold)), hid = new Set(X.filter(x => x.hidden).map(x => fold(x.item))), his = new Set(), all = new Set(MORE.flatMap(m => m[1]).map(fold));
    X.filter(x => !x.hidden && fold(x.item)).forEach(x => { his.add(fold(x.item)); word.set(fold(x.item), clean(x.item)); });
    (rows || []).filter(r => r.kind === 'trade').forEach(r => once(r.trades || []).forEach(t => { const k = fold(t); n.set(k, (n.get(k) || 0) + 1); if (!word.has(k)) word.set(k, t); }));
    const it = t => { const k = fold(t); return { t, n: n.get(k) || 0, on: n.has(k) || his.has(k) || (std.has(k) && !hid.has(k)) }; };
    return MORE.map(([head, L]) => ({ head, items: L.map(it) })).concat({ head: 'Your own', items: [...word].filter(([k]) => !all.has(k)).map(([, t]) => it(t)).sort((a, b) => a.t.localeCompare(b.t, 'en-NZ', { sensitivity: 'base' })) }); }
  // the Starred side: lawyers, then trades and services, each person once
  const starGroups = rows => [['Lawyers', 'lawyer'], ['Trades and services', 'trade']].map(([head, kind]) => ({ head, rows: rows.filter(r => r.kind === kind && starred(r)).sort(order) })).filter(g => g.rows.length);

  // every word typed is the start of a word in the name, business, a heading, the register's own word, or what the database gave to find
  // them by; a number is looked for by its digits. So "relationship" and "family" find the same lawyers
  function finds(q, r) { const f = fold(q); if (!f) return !clean(q); const text = ' ' + fold([r.name, r.business, r.agency, ...heads(r), ...(r.areas || []), ...(r.trades || []), r.find].filter(Boolean).join(' '));
    if (/^[\d\s()+-]+$/.test(clean(q))) { const d = f.replace(/ /g, ''); const T = text.replace(/(\d) (?=\d)/g, '$1'), n = d.replace(/^64(?=\d{7})/, '0'); return d.length >= 3 && [d, n].concat(/^0\d{4}/.test(n) ? '64' + n.slice(1) : []).some(x => T.includes(x)); }
    return f.split(' ').every(w => text.includes(' ' + w)); }

  // the People side: everyone but those who are only a professional. One with a goal, a home or a next step (PROSUI.only) is on both, as the one person
  const onPeople = p => !p.professional || p.relationship === 'lead' || !!(p.leads || []).length || !!(p.homes || []).length || !!p.onfile;

  // his order after a drag. ids: the keys on screen under one heading, as dropped. The others starred of that kind keep their places
  function reorder(rows, kind, ids) { const all = rows.filter(r => r.kind === kind && starred(r)).sort(order).map(r => r.key), want = ids.filter(k => all.includes(k)), set = new Set(want); let i = 0; return all.map(k => set.has(k) ? want[i++] : k); }

  const api = { NONE, LAW, TRADES, MORE, cats, fold, heading, heads, canStar, starred, order, groups, starGroups, finds, onPeople, reorder };
  if (typeof window !== 'undefined') window.PROS = api; else globalThis.PROS = api;
})();
