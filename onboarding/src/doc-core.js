// Doc signer (Tim, 30 December 2026: "sales and purchase agreements in the past that aren't tied to an address that's listed with me"): its rules and its words, with
// nothing about the page or the database in here, so they are tested alone (doc-core.test.js). The pages are doc-ui.js; the drafting, signing and sealing are the offers'.
//   DOC.rows(D)                  the list: every sale agreement with a draft or a signing, and everything made here, newest first
//   DOC.state(X)                 where one is up to: { text, hot, step }   step: 'offer' | 'draft' | 'signing'
//   DOC.listed(p, ags)           an agency agreement in force for this round of owners (the database's doc_listed)
//   DOC.names(text)              the sellers' names as a blank has them printed, one each
//   DOC.address(text)            the address as a blank has it printed
//   DOC.bad(box, value)          why a box of Home and sellers can't be saved yet, or ''
//   DOC.short(facts)             the first thing Home and sellers still needs before the offer: { box, text }, or null
//   DOC.lawyers(rows, q)         the Lawyers list, for the picker
//   DOC.print(places)            what a part filled blank says about the home: { address, names }
(function (root) {
  'use strict';
  const tidy = s => String(s == null ? '' : s).replace(/\s+/g, ' ').trim(), low = s => tidy(s).toLowerCase(), EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
  const PAPER = 'Sale and purchase agreement', NOT_LISTED = 'Not listed with you';
  const HOLDERS = [['nzret', 'Your usual trust account'], ['vendor_lawyer', 'The sellers\' lawyer']];
  const and = a => a.length > 1 ? a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1] : a[0] || '', first = n => tidy(n).split(' ')[0] || '';
  const newest = (l, k) => (l || []).slice().sort((a, b) => (String(a[k] || '') < String(b[k] || '') ? 1 : -1))[0] || null;
  const listed = (p, ags) => (ags || []).some(a => a.property_id === (p || {}).id && a.status === 'countersigned' && (!p.cycle_at || String(a.created_at) >= String(p.cycle_at)));
  const OUT = { withdrawn: 'Withdrawn', lapsed: 'Lapsed', declined: 'Declined' }, LIVE = ['ready', 'signing', 'held', 'complete'];
  // X: { offer, drafts, signings, signers, rounds, agreement }, that offer's own
  function state(X) {
    const o = X.offer || {}, sgs = X.signings || [], live = newest(sgs.filter(g => LIVE.includes(g.status)), 'released_at'), last = newest(X.rounds, 'locked_at');
    if (X.agreement) return { text: 'Signed by everyone', step: 'signing', done: true };
    if (OUT[o.status]) return { text: OUT[o.status], step: 'offer', done: true };
    if (live) {
      const who = (X.signers || []).filter(s => s.signing_id === live.id && !s.void_at && !s.finished_at).sort((a, b) => (a.position || 0) - (b.position || 0)).map(s => first(s.name)).filter(Boolean);
      if (live.status === 'held') return { text: 'A change for you to check', hot: true, step: 'signing', signing: live.id };
      return { text: live.status === 'ready' ? 'Ready to sign' : who.length ? `With ${and(who)} to sign` : 'Everyone has signed', hot: live.status === 'ready', step: 'signing', signing: live.id };
    }
    // a round sealed: signed by one side, sent back changed, or the same version signed by both
    if (last) {
      const side = last.side === 'vendor' ? 'sellers' : 'buyers', n = +last.doc_round || 1;
      if (n > 1 && !last.changes && !(last.outstanding || []).length) return { text: 'Signed by everyone', hot: true, step: 'signing', signing: last.signing_id };
      return { text: n > 1 ? `Counteroffer from the ${side}` : `Signed by the ${side}`, hot: true, step: 'signing', signing: last.signing_id };
    }
    return { text: 'Draft', step: (X.drafts || []).length ? 'draft' : 'offer' };
  }
  // D: { props, offers, drafts, signings, signers, rounds, agreed, ags, gone }
  function rows(D) {
    const P = new Map((D.props || []).map(p => [p.id, p])), of = (l, id) => (l || []).filter(x => x.offer_id === id), gone = D.gone || new Set(), out = [];
    const row = (p, more) => out.push(Object.assign({ pid: p.id, address: tidy(p.address) || 'No address yet', paper: PAPER, listed: listed(p, D.ags) }, more));
    (D.props || []).filter(p => p.doc_draft && !gone.has(p.id)).forEach(p => row(p, { id: 'home:' + p.id, at: p.doc_draft.at || p.updated_at || '', text: 'Draft', to: 'doc-signer/' + p.id }));
    (D.offers || []).forEach(o => { const p = P.get(o.property_id); if (!p || gone.has(p.id) || o.suspected_spam || o.source === 'manual' || !o.source || (o.doc && o.doc.kind !== 'sale')) return;
      const drafts = of(D.drafts, o.id), signings = of(D.signings, o.id); if (!o.doc && !drafts.length && !signings.length) return;
      const rounds = of(D.rounds, o.id), s = state({ offer: o, drafts, signings, signers: D.signers, rounds, agreement: of(D.agreed, o.id)[0] }), base = `properties/${p.id}/offers/${o.id}`, dr = drafts.slice().sort((a, b) => b.number - a.number)[0];
      row(p, { id: o.id, buyer: tidy(o.buyer_ref), made: !!o.doc, at: [o.received_at].concat(drafts.map(d => d.created_at), signings.map(g => g.released_at), rounds.map(r => r.locked_at)).filter(Boolean).sort().pop() || '', text: s.text, hot: !!s.hot, done: !!s.done,
        to: s.step === 'signing' && s.signing ? `${base}/signing/${s.signing}` : s.step === 'draft' ? `${base}/draft/${dr.id}` : base }); });
    out.sort((a, b) => (a.at < b.at ? 1 : a.at > b.at ? -1 : a.id < b.id ? -1 : 1));
    const n = {}; out.forEach(r => { n[r.pid] = (n[r.pid] || 0) + 1; }); out.forEach(r => { if (n[r.pid] < 2) delete r.buyer; });   // the buyer, only where one home has more than one
    return out;
  }
  // "First Last & Other Last", "First and Other Last": one name each where that is plain. A trust or a company stays whole, and so does anything that can't be told apart
  function names(text) {
    const t = tidy(text).replace(/\s*\b(?:and\/or nominee)\b.*$/i, '').replace(/[,;&\s]+$/, ''); if (!t) return [];
    if (/\b(?:limited|ltd|trust|trusts|trustees?|estate|incorporated|company|as)\b/i.test(t)) return [t];
    const l = t.split(/\s*(?:,|;|&|\band\b)\s*/i).map(tidy).filter(Boolean);
    if (l.length < 2) return [t];
    // "Sam and Alex Sample": the first has no surname, so it takes the last one's
    const end = l[l.length - 1].split(' '), sur = end.length > 1 ? end[end.length - 1] : '';
    return l.some(x => !x.includes(' ')) ? (sur && l.slice(0, -1).every(x => !x.includes(' ')) ? l.map(x => x.includes(' ') ? x : `${x} ${sur}`) : [t]) : l;
  }
  const address = t => { const a = tidy(t).replace(/^[:\s]+|[,;\s]+$/g, ''); return a.length >= 5 && a.length <= 300 && /\d/.test(a) ? a : ''; };
  const print = places => { const at = k => ((places || []).find(p => p.id === k) || {}).printed || ''; return { address: address(at('prop_address')), names: names(at('vendor')).slice(0, 12) }; };
  // the seller rows as they are kept: no line breaks, no doubled spaces, the empty ones left out
  const sellers = l => (l || []).map(s => ({ id: s.id, name: tidy(s.name), email: tidy(s.email) })).filter(s => s.name || s.email);
  function bad(box, v) {
    if (box === 'address') return tidy(v).length < 5 ? 'Type the address.' : '';
    if (box === 'sellers') { const l = v || []; for (const s of l) { if (!tidy(s.name)) return `Add the full legal name${tidy(s.email) ? ' for ' + tidy(s.email) : ''}, or take that seller off.`; if (tidy(s.email) && !EMAIL.test(tidy(s.email))) return `Check the email for ${tidy(s.name)}.`; }
      const n = l.map(s => low(s.name)), e = l.map(s => low(s.email)).filter(Boolean); if (new Set(n).size < n.length) return 'One seller is there twice.'; if (new Set(e).size < e.length) return 'Two sellers share an email. Leave one of them empty.'; }
    if (box === 'lawyer') { const e = tidy((v || {}).email); if (e && !EMAIL.test(e)) return 'Check the lawyer\'s email.'; }
    return '';
  }
  function short(f) {
    const L = sellers(f.sellers); if (tidy(f.address).length < 5) return { box: 'address', text: 'Add the address.' };
    if (!L.length) return { box: 'sellers', text: 'Add the seller\'s full legal name.' };
    for (const b of ['address', 'sellers', 'lawyer']) { const t = bad(b, b === 'sellers' ? L : f[b]); if (t) return { box: b, text: t }; }
    return f.holder ? null : { box: 'holder', text: 'Choose who holds the deposit.' };
  }
  // his starred ones first, then those who do property, then the rest, each by name. q: what he has typed
  const lawyers = (l, q) => { const w = low(q).split(' ').filter(Boolean), rank = r => (r.starred ? 0 : r.property ? 1 : 2);
    return (l || []).filter(r => r.kind === 'lawyer' && !r.archived && !r.no_contact && (tidy(r.name) || tidy(r.business)) && w.every(x => low(`${r.name} ${r.business} ${r.find || ''}`).includes(x)))
      .sort((a, b) => rank(a) - rank(b) || (low(a.name) < low(b.name) ? -1 : 1)).map(r => ({ key: r.key, starred: !!r.starred, person: tidy(r.name), firm: tidy(r.business), email: low(r.email), phone: tidy(r.phone) })); };
  // the sellers' lawyer as the drafting takes one (draft-core's pickVendorLawyer), and the home and sellers as it takes them (planHome)
  const lawyerFor = d => { const l = (d || {}).lawyer || {}; return l.person || l.firm || l.email || l.phone ? { firm: l.firm || '', person: l.person || '', email: l.email || '', phone: l.phone || '', source: 'Home and sellers' } : null; };
  const homeFor = (now, holders) => ({ vendors: sellers(now.sellers).map(s => s.name).filter(Boolean), address: now.address || '', legal: now.legal || '', title: now.title || '', holder: now.holder || '', holder_text: now.holder ? tidy((holders || {})[now.holder]) : '' });
  const API = { PAPER, NOT_LISTED, HOLDERS, rows, state, listed, names, address, print, sellers, bad, short, lawyers, lawyerFor, homeFor, and, first };
  root.DOC = API;
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
