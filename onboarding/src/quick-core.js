// The quick listing (Tim, 30 December 2026: "if someone says, hey, I want you to list my house, I need to get things going straight away"): its rules and
// its words, with nothing about the page or the database in here, so they are tested alone (quick-core.test.js). The pages are quick-ui.js.
//   QL.suggest(home, rows, o)    which recent sales to offer first: how alike they are, then how new. Never how near his range: comparables chosen to match a
//                                price prove nothing
//   QL.mid(low, high)            the middle of a range, to the nearest thousand: the price the commission example uses
//   QL.status(ag, people)        an agreement's state in plain words, for the list of them
//   QL.people(rows)              who he typed: { people, bad }
//   QL.hazards(an) .visits(an)   two of the lines they sign, as fn/pdf.ts prints them from the same answers
//   QL.missing(t)                the agreement's own checks (tValidate, tFilled), in words that fit one page
(function (root) {
  'use strict';
  const num = v => { const n = parseFloat(String(v == null ? '' : v).replace(/[^0-9.]/g, '')); return n > 0 ? n : 0; }, tidy = s => String(s == null ? '' : s).replace(/\s+/g, ' ').trim(), low = s => tidy(s).toLowerCase();
  const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/, PICK = 3, SHOW = 8;
  // the kind of home, the few that matter here: a flat isn't like a house
  const kindOf = k => { const s = low(k); return !s ? '' : /unit|apartment|flat/.test(s) ? 'unit' : /town/.test(s) ? 'townhouse' : /lifestyle/.test(s) ? 'lifestyle' : /section|land/.test(s) ? 'section' : /house|home|dwelling|residence/.test(s) ? 'house' : ''; };
  // how unlike, 0 to 8: two each for bedrooms, floor, land and kind. What isn't known counts for one, so a home known to be alike comes before one that might be
  const off = (a, b, at) => { const x = num(a), y = num(b); if (!x || !y) return 1; const d = Math.abs(x - y) / Math.max(x, y); return d <= at[0] ? 0 : d <= at[1] ? 1 : 2; };
  function unlike(home, r) {
    const h = home || {}, bed = num(h.bedrooms) && num(r.bedrooms) ? Math.min(2, Math.abs(num(h.bedrooms) - num(r.bedrooms))) : 1, a = kindOf(h.kind), b = kindOf(r.property_type) || kindOf(r.kind);
    return bed + off(h.floor_m2, r.floor_m2, [0.15, 0.35]) + off(h.land_m2, r.land_m2, [0.2, 0.5]) + (!a || !b ? 1 : a === b ? 0 : 2);
  }
  // a home nothing is known about yet is taken to be the suburb's usual one, so the first ticks aren't its smallest unit and its largest house
  const blank = h => !['bedrooms', 'floor_m2', 'land_m2'].some(k => num(h[k])) && !kindOf(h.kind), middle = a => { const s = a.filter(Boolean).sort((x, y) => x - y); return s.length ? s[Math.floor((s.length - 1) / 2)] : 0; };
  const usual = L => { const n = {}; L.forEach(r => { const k = kindOf(r.property_type) || kindOf(r.kind); if (k) n[k] = (n[k] || 0) + 1; }); return { bedrooms: middle(L.map(r => num(r.bedrooms))), floor_m2: middle(L.map(r => num(r.floor_m2))), land_m2: middle(L.map(r => num(r.land_m2))), kind: Object.keys(n).sort((a, b) => n[b] - n[a])[0] || '' }; };
  // o.same(a, b): one home, however its address is written. Never the home itself, nor one with no price or date, nor one he has left out of his figures
  function suggest(home, rows, o) {
    const same = (o && o.same) || ((a, b) => low(a) === low(b)), h = home || {}, seen = new Set();
    const L = (rows || []).filter(r => r && r.id && num(r.price) && /^\d{4}-\d{2}-\d{2}/.test(r.sold_on || '') && r.home !== false && !r.left_out && !(h.id && r.property_id === h.id) && !(h.address && same(h.address, r.address)) && !seen.has(r.id) && seen.add(r.id)), like = blank(h) ? usual(L) : h;
    return L.map(r => ({ r, d: unlike(like, r) })).sort((x, y) => x.d - y.d || (x.r.sold_on < y.r.sold_on ? 1 : x.r.sold_on > y.r.sold_on ? -1 : 0) || (low(x.r.address) < low(y.r.address) ? -1 : 1)).map(x => x.r);
  }
  // a year, or two, before a New Zealand day
  const since = (day, months) => { const [y, m, d] = String(day).slice(0, 10).split('-').map(Number), t = new Date(Date.UTC(y, m - 1 - months, 1)), last = new Date(Date.UTC(t.getUTCFullYear(), t.getUTCMonth() + 1, 0)).getUTCDate(); t.setUTCDate(Math.min(d, last)); return t.toISOString().slice(0, 10); };
  const mid = (a, b) => num(a) && num(b) ? String(Math.round((num(a) + num(b)) / 2000) * 1000) : '';
  const and = a => a.length > 1 ? a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1] : a[0] || '';
  const first = p => tidy(p && p.pref_name) || tidy(p && p.legal_name).split(' ')[0] || '', names = l => and((l || []).map(first).filter(Boolean));
  const HOW = [['printed', 'Printed copy'], ['relab', 'Relab'], ['reinz', 'REINZ'], ['other', 'Another service']], howName = k => (HOW.find(x => x[0] === k) || [])[1] || '';
  const linkBad = u => !tidy(u) ? '' : /^https:\/\/[^\s"'<>]+\.[^\s"'<>]+$/.test(tidy(u)) && tidy(u).length <= 1000 ? '' : 'The link needs to start with https://';
  // his range: whole dollars, the low one below the high one
  function range(a, b) {
    const bad = v => tidy(v) && !/^\$?\s?\d[\d,\s]*$/.test(tidy(v)), lo = Math.round(num(a)), hi = Math.round(num(b));
    if (bad(a) || bad(b)) return { bad: 'Type each figure in whole dollars, such as 600,000.' };
    if (!lo || !hi) return { bad: 'Add your range: from, and to.', none: !lo && !hi };
    if (lo >= hi) return { bad: 'The first figure needs to be below the second.' };
    return { low: lo, high: hi };
  }
  function people(rows) {
    const out = []; let bad = '', at = -1; const say = (t, i) => { if (!bad) { bad = t; at = i; } };
    (rows || []).forEach((x, i) => { const n = tidy(x.legal_name), e = low(x.email); if (!n && !e) return;
      if (!n) say('Add the full legal name for ' + e + '.', i); else if (e && !EMAIL.test(e)) say('Check the email for ' + n + '.', i);
      else if (out.some(p => low(p.legal_name) === low(n))) say(n + ' is there twice.', i); else if (e && out.some(p => p.email === e)) say('Two owners share an email. Leave one of them empty.', i);
      out.push({ legal_name: n, pref_name: tidy(x.pref_name), email: e, phone: tidy(x.phone) }); });
    if (!out.length) say('Add the owner\'s full legal name.', 0);
    return { people: out, bad, at };
  }
  const STATUS = { draft: 'Draft', sent: 'With them to sign', parked: 'With their lawyer', signed: 'Signed: countersign', countersigned: 'Signed', ended: 'Ended', cancelled: 'Ended' };
  const status = ag => STATUS[(ag || {}).status] || 'Draft', ended = ag => ['ended', 'cancelled'].includes((ag || {}).status);
  // the last page of the three a quick draft was on, from what it holds: its appraisal settled or not, then the table, then signing
  const DISCLOSE = ['work', 'wt', 'meth', 'def'];
  function where(ag, people) {
    const c = (ag || {}).config || {}, a = (ag || {}).answers || {};
    if ((people || []).some(p => p.signed_at) || ['signed', 'countersigned'].includes((ag || {}).status)) return 'sign';
    if (['guide', 'acks'].some(k => (a[k] || []).length)) return 'sign';
    return c.appr === 'done' || c.quick && c.quick.later || a.titleOk || DISCLOSE.some(k => a[k]) ? 'table' : 'appraisal';
  }
  // the full page's words name its pages, which aren't here
  const SAY = [[/^Add the asking price or appraised value/, 'Add the price for the dollar example, under "Your fee", or choose "Give it later" for the appraisal.'], [/^Confirm ownership/, 'Tick who owns it.'], [/^Answer the property questions/, 'Answer all four questions.'],
    [/^Add details for anything answered Yes/, 'Add the details for anything answered Yes.'], [/^Add the sellers/, 'Add the owners first.'], [/^Add an email/, 'Everyone still to sign needs an email. Add it on the agreement\'s own page.'],
    [/^Tick each section of the plain-English guide/, 'Tick that you\'ve been through each part together.'], [/^Tick each item under "Before signing"/, 'Tick each thing that happened, or stop and fix anything that didn\'t.']];
  const missing = t => { const s = tidy(t).replace(/ \(page \d\)$/, ''); return (SAY.find(x => x[0].test(s)) || [])[1] || s.replace(/ on page \d/g, ''); };
  // Schedule 2 "Hazards (clause 16.2)", letter for letter; and the first four lines of Schedule 3, in short. fn/pdf.ts reads an answer nobody gave the same way
  const hazards = a => ((a || {}).hazards || []).join(', ') + ((a || {}).hazOther ? '. ' + a.hazOther : '') || 'None identified';
  const visits = a => { const v = a || {}, n = tidy(v.vNotice) || 'Same day is fine'; return ['Quotes for a buyer ' + (v.vQuotes === false ? 'not allowed' : 'allowed'), 'sales assessments ' + (v.vSales ? 'allowed' : 'not'), v.vNotify === false ? 'not notified first' : 'notified first', /^\d+ hours$/.test(n) ? n + '\' notice' : n.charAt(0).toLowerCase() + n.slice(1)].join(', '); };
  const API = { suggest, unlike, kindOf, since, mid, and, first, names, HOW, howName, linkBad, range, people, status, ended, where, missing, hazards, visits, DISCLOSE, PICK, SHOW, EMAIL }; root.QL = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
