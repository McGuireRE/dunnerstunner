// The appraisal's last page, "The finer details" (119; Tim, 28 December 2026): rules and words only, no page and no database. Which parts the terms are
// folded into and which clauses each holds, the questions before a fee discussion, and the note a seller gets when it isn't time yet. The exact
// wording is assets/agreement-<version>.json, made from the agreement's own PDF (src/agreement_text.py); the fee is fee-core.js.
(function (root) {
  'use strict';
  const WHEN = ['Within 3 months', '3 to 6 months', 'Over 6 months', 'Not sure yet'];
  // the note, word for word as Tim was shown it (28 December, 8:31pm: "a series of questions", "Through conditional logic")
  const NOT_YET = 'Thanks for asking about my fee. I\'ll go through it with you when everyone who\'s deciding can be there and you\'re ready to choose an agent. That way we can settle it properly that day, in writing. Let me know when you\'re there, or call me with any questions before then.';
  // look 20 (1 January 2027): the button is about the agreement, so the note is too. It shows when someone who's deciding can't be there
  const NOT_YET_20 = 'Thanks for letting me know. I\'ll go through the agreement with you when everyone who\'s deciding can be there. That way we can settle it properly that day, in writing. Let me know when you\'re all free, or call me with any questions before then.';
  // his three rules: all three a yes, or it isn't time. The database works the same out for itself (vendor_fee_ask)
  const RULES = [['everyone', 'Everyone who\'s deciding will be there', 'someone who\'s deciding can\'t be there yet'], ['choice', 'You\'re the agent they\'d choose', 'they\'re still choosing an agent'], ['ready', 'They\'re ready to sign that day', 'they\'re not ready to sign that day']];
  const missing = d => RULES.filter(([k]) => !d || d[k] !== true).map(r => r[2]), joined = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
  // 128: from look 20 there are two, and a quote for a seller who isn't ready or still has agents to see
  const says2 = d => (d.changed ? 'They changed their mind. ' : '') + (d.yes === true ? 'Everyone can be there, and they\'re ready to sign.' : d.quote === true ? d.ready === false ? 'Not ready to sign yet, so they\'re expecting your quote.' : 'Still seeing other agents, so they\'re expecting your quote.' : d.everyone === false ? 'Someone who\'s deciding can\'t be there yet.' : 'They didn\'t say if they\'re ready.');
  // what they tapped: the button says something else from look 20
  const asked = d => d && d.v === 2 ? 'asked to go through the agreement' : 'asked for a fee discussion';
  const says = d => d && d.v === 2 ? says2(d) : d && d.yes === true ? 'Ready on all counts.' : `Not yet, because ${joined(missing(d))}.`;

  // The terms, folded. n: the summary's number in the database (0 to 7 are the plain-English guide's own parts, so its words start the summary). A
  // clause is in one part only, and every clause is in one (a test checks). at: clauses, or [clause, first item, last item] for part of one
  const PARTS = [
    { n: 0, title: 'What you\'re appointing us to do', at: [1, [2, '2.1', '2.1']] },
    { n: 1, title: 'How long it runs, and how it ends', at: [[2, '2.2', '']] },
    { n: 8, title: 'Other agents, and two commissions', at: [3], draft: ['Tell Tim about any other agency agreement before you agree.', ['If another agency\'s agreement is still running, or it introduced your buyer, you could owe two commissions.']] },
    { n: 9, title: 'The sale method', at: [4], draft: ['How the home is offered for sale: by deadline, negotiation, auction or another way.', ['The method is the one you and Tim choose together.', 'If it goes to auction, you set the reserve in writing before the day.']] },
    { n: 2, title: 'What you pay', at: [5, 6, 7] }, { n: 3, title: 'Your deposit', at: [8] }, { n: 4, title: 'What you\'re confirming', at: [9, 10] }, { n: 5, title: 'What we must tell buyers', at: [11] },
    { n: 6, title: 'Identity, privacy, photos and safety', at: [12, 13, 14, 15, 16] }, { n: 10, title: 'Notices, and general terms', at: [17, 18], draft: ['How notices are given, and what carries on after the agreement ends.', ['A notice can be given by hand, by mail or by email.', 'A notice to any one of you counts as notice to all of you.', 'If the agreement ends, commission already earned and agreed marketing costs are still owed.']] }, { n: 7, title: 'Buyers we meet, and if we ever want to buy', at: [19, 20, 21] }, { n: 11, title: 'What you acknowledge, and the appraisal', at: [22, 23], draft: ['What Tim must have done before you agree. Only say yes to what has actually happened.', ['He recommended legal advice, and gave you time to get it.', 'He gave you both Real Estate Authority guides, and told you how complaints work.', 'He explained when two commissions could be owed, and when the agreement ends.', 'He gave you a written appraisal, and suggested tax advice and a LIM report.']] }];
  // the clauses a part holds, from the agreement's own text
  const itemsOf = (c, a) => { if (!Array.isArray(a)) return c.items; const key = s => String(s).split('.').map(Number), cmp = (x, y) => { const p = key(x), q = key(y); for (let i = 0; i < Math.max(p.length, q.length); i++) { const d = (p[i] || 0) - (q[i] || 0); if (d) return d; } return 0; };
    const from = a[1], to = a[2]; return c.items.filter(i => i.n ? cmp(i.n, from) >= 0 && (!to || cmp(i.n, to) <= 0 || String(i.n).startsWith(to + '.')) : !to); };
  const clausesOf = (part, text) => part.at.map(a => { const c = text.clauses.find(x => +x.n === (Array.isArray(a) ? a[0] : a)); return c ? { n: c.n, title: c.title, items: itemsOf(c, a) } : null; }).filter(c => c && c.items.length);
  const titleOf = (part, text) => part.title || clausesOf(part, text).map((c, i) => { const t = String(c.title).trim(), s = t === t.toUpperCase() ? t.charAt(0) + t.slice(1).toLowerCase() : t; return i ? s.charAt(0).toLowerCase() + s.slice(1) : s; }).join(', and ');
  const clauseWords = part => { const L = part.at.map(a => Array.isArray(a) ? a[2] ? a[1] : `${a[0]}` : String(a)); return L.length === 1 ? `Clause ${L[0]}` : L.length > 2 && L.every(x => /^\d+$/.test(x)) ? `Clauses ${L[0]} to ${L[L.length - 1]}` : `Clauses ${L.join(' and ')}`; };
  // a first draft of a part's summary: the plain-English guide's own words, its first line the short one. Nobody but Tim sees it until he ticks it
  const draftOf = (part, guide) => { const g = part.n < 8 ? guide[part.n] : null, d = part.draft; return g ? { gist: g[2][0], more: g[2].slice(1).join('\n') } : d ? { gist: d[0], more: d[1].join('\n') } : { gist: '', more: '' }; };

  // the sale prices the fee is worked out at: the ends of his range, and either side of it
  const near = n => Math.round(n / 5000) * 5000;
  const prices = ranges => { const R = (ranges || []).filter(r => r && +r.low > 0 && +r.high > 0); if (!R.length) return []; const lo = Math.min(...R.map(r => +r.low)), hi = Math.max(...R.map(r => +r.high));
    return [near(lo * 0.85), lo, hi, near(hi * 1.1)].filter((p, i, a) => a.indexOf(p) === i); };
  // the whole of his range, every option in it: { lo, hi }, or null before there is one
  const span = ranges => { const R = (ranges || []).filter(r => r && +r.low > 0 && +r.high > 0); return R.length ? { lo: Math.min(...R.map(r => +r.low)), hi: Math.max(...R.map(r => +r.high)) } : null; };
  const API = { WHEN, NOT_YET, NOT_YET_20, RULES, missing, says, asked, PARTS, clausesOf, titleOf, clauseWords, draftOf, prices, span };
  root.SGN = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
