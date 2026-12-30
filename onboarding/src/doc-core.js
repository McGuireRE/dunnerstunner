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
// Any other document: a PDF of his, signed where he puts the boxes, by one side or two (kind 'any'; the pages are doc-any.js, the boxes box-ui.js)
//   DOC.isAny(o)                 is this row one?     DOC.anyBlanks(offers)  the ids of their PDFs                DOC.docName(file)       its name, from the file's
//   DOC.asNow(doc)               with what he has changed since it went out over what is out
//   DOC.prints(pages)            { head, words } its print is made from, or null when it has too few words to know it again (a scan)
//   DOC.upright(p)               how a turned, cropped or offset page is put on an upright one, or null when it is upright already
//   DOC.flatten(L, doc)          a form's answers drawn on the page and its fields gone: 'signed', 'xfa', or whether anything changed
//   DOC.spot(kind, page, boxes, mid)  where a new box goes, sized to its page      DOC.boxLabel(b, sides, short)  what is written on it (short: a small box's letters)
//   DOC.whoBad(sides)            why the names can't be used yet, or ''     DOC.needBox(sides, boxes)  those with nowhere to sign
(function (root) {
  'use strict';
  const tidy = s => String(s == null ? '' : s).replace(/\s+/g, ' ').trim(), low = s => tidy(s).toLowerCase(), EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
  const PAPER = 'Sale and purchase agreement', OTHER = 'Any other document', NOT_LISTED = 'Not listed with you';
  const HOLDERS = [['nzret', 'Your usual trust account'], ['vendor_lawyer', 'The sellers\' lawyer']];
  const and = a => a.length > 1 ? a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1] : a[0] || '', first = n => tidy(n).split(' ')[0] || '';
  const newest = (l, k) => (l || []).slice().sort((a, b) => (String(a[k] || '') < String(b[k] || '') ? 1 : -1))[0] || null;
  const listed = (p, ags) => (ags || []).some(a => a.property_id === (p || {}).id && a.status === 'countersigned' && (!p.cycle_at || String(a.created_at) >= String(p.cycle_at)));
  const OUT = { withdrawn: 'Withdrawn', lapsed: 'Lapsed', declined: 'Declined' }, LIVE = ['ready', 'signing', 'held', 'complete'];
  // X: { offer, drafts, signings, signers, rounds, agreement }, that offer's own
  const isAny = o => !!o && !!o.doc && o.doc.kind === 'any';
  const anyBlanks = l => new Set((l || []).filter(isAny).map(o => o.doc.blank_id));   // their PDFs are kept beside the agreement blanks: these aren't any
  function state(X) {
    if (isAny(X.offer)) return anyState(X);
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
  // the same for any other document: who it is with, by name, and never as a buyer or a seller
  function anyState(X) {
    const o = X.offer, sides = o.doc.sides || [], live = newest((X.signings || []).filter(g => LIVE.includes(g.status)), 'released_at'), last = newest(X.rounds, 'locked_at'), of = s => and((sides[s === 'vendor' ? 1 : 0] || []).map(p => first(p.name)));
    if (X.agreement) return { text: 'Signed by everyone', done: true };
    if (OUT[o.status]) return { text: 'Stopped', done: true };
    if (live) { const who = (X.signers || []).filter(s => s.signing_id === live.id && !s.void_at && !s.finished_at).sort((a, b) => (a.position || 0) - (b.position || 0)).map(s => first(s.name)).filter(Boolean);
      return live.status === 'held' ? { text: 'A change for you to check', hot: true, signing: live.id } : live.status === 'ready' ? { text: 'Ready to sign', hot: true, signing: live.id } : { text: who.length ? `Waiting for ${and(who)}` : 'Everyone has signed', signing: live.id }; }
    if (last) return { text: last.changes ? `Changed by ${of(last.side)}` : `Signed by ${of(last.side)}`, hot: true, signing: last.signing_id };
    return { text: 'Draft' };
  }
  // D: { props, offers, drafts, signings, signers, rounds, agreed, ags, gone }
  function rows(D) {
    const P = new Map((D.props || []).map(p => [p.id, p])), of = (l, id) => (l || []).filter(x => x.offer_id === id), gone = D.gone || new Set(), out = [];
    const row = (p, more) => out.push(Object.assign({ pid: p.id, address: tidy(p.address) || 'No address yet', paper: PAPER, listed: listed(p, D.ags) }, more));
    (D.props || []).filter(p => p.doc_draft && !gone.has(p.id)).forEach(p => row(p, { id: 'home:' + p.id, at: p.doc_draft.at || p.updated_at || '', text: 'Draft', to: 'doc-signer/' + p.id }));
    (D.offers || []).forEach(o => { const p = P.get(o.property_id); if (!p || gone.has(p.id) || o.suspected_spam || o.source === 'manual' || !o.source || (o.doc && !['sale', 'any'].includes(o.doc.kind))) return;
      const drafts = of(D.drafts, o.id), signings = of(D.signings, o.id); if (!o.doc && !drafts.length && !signings.length) return;
      const rounds = of(D.rounds, o.id), s = state({ offer: o, drafts, signings, signers: D.signers, rounds, agreement: of(D.agreed, o.id)[0] }), any = isAny(o), base = any ? `doc-signer/${p.id}/${o.id}` : `properties/${p.id}/offers/${o.id}`, dr = drafts.slice().sort((a, b) => b.number - a.number)[0];
      if (any) return row(p, { id: o.id, any: true, name: tidy(o.doc.name), paper: OTHER, made: true, at: [o.received_at].concat(signings.map(g => g.released_at), rounds.map(r => r.locked_at)).filter(Boolean).sort().pop() || '', text: s.text, hot: !!s.hot, done: !!s.done, to: base });
      row(p, { id: o.id, buyer: tidy(o.buyer_ref), made: !!o.doc, at: [o.received_at].concat(drafts.map(d => d.created_at), signings.map(g => g.released_at), rounds.map(r => r.locked_at)).filter(Boolean).sort().pop() || '', text: s.text, hot: !!s.hot, done: !!s.done,
        to: s.step === 'signing' && s.signing ? `${base}/signing/${s.signing}` : s.step === 'draft' ? `${base}/draft/${dr.id}` : base }); });
    out.sort((a, b) => (a.at < b.at ? 1 : a.at > b.at ? -1 : a.id < b.id ? -1 : 1));
    const n = {}; out.forEach(r => { if (!r.any) n[r.pid] = (n[r.pid] || 0) + 1; }); out.forEach(r => { if (n[r.pid] < 2) delete r.buyer; });   // the buyer, only where one home has more than one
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
  // the seller rows as they are kept: no line breaks, no doubled spaces, the empty ones left out. saved: the ids already on file. Emptying one of those isn't taking them off: the row
  // stays, and asks for the name (bad)
  const sellers = (l, saved) => (l || []).map(s => ({ id: s.id, name: tidy(s.name), email: tidy(s.email) })).filter(s => s.name || s.email || (saved && saved.has(s.id)));
  function bad(box, v) {
    if (box === 'address') return tidy(v).length < 5 ? 'Type the address.' : '';
    if (box === 'sellers') { const l = v || []; for (const s of l) { if (!tidy(s.name) && !tidy(s.email)) return 'Type the seller\'s full legal name.'; if (!tidy(s.name)) return `Add the full legal name${tidy(s.email) ? ' for ' + tidy(s.email) : ''}, or take that seller off.`; if (tidy(s.email) && !EMAIL.test(tidy(s.email))) return `Check the email for ${tidy(s.name)}.`; }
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

  /* ───── any other document ───── */
  // the document as he has it now: what he has changed since it went out, over what went out (the database's doc_as_changed)
  const asNow = d => { const x = Object.assign({}, d, (d || {}).next); delete x.next; return x; };
  const docName = f => { const t = tidy(String(f || '').replace(/\.pdf$/i, '').replace(/[_+]+/g, ' ').replace(/([A-Za-z])-(?=[A-Za-z])/g, '$1 ').replace(/\s*\(\d+\)$/, '')).slice(0, 120); return t ? t[0].toUpperCase() + t.slice(1) : ''; };
  const r1 = n => Math.round(n * 10) / 10;
  // the page count and sizes, and its words in order, spaces and capitals aside. Only a fingerprint of either is ever kept (doc_forms)
  const prints = pages => { const words = (pages || []).map(p => tidy((p.items || []).map(i => i.s).join(' ')).toLowerCase()).join(' | '); return words.replace(/[^a-z]+/g, ' ').trim().split(' ').length < 12 ? null : { head: JSON.stringify([pages.length, pages.map(p => [r1(p.w), r1(p.h)])]), words }; };
  // p: { media, crop: { x, y, width, height }, turn (degrees clockwise, as the page says), unit }. The new page is w by h; the part that shows is drawn at x, y, turned by `rotate`
  function upright(p) {
    // corners written the other way round (a width or a height below nothing) are the same page, but ink measured from them goes off it: put in order, and always redrawn
    const inOrder = q => ({ x: Math.min(q.x, q.x + q.width), y: Math.min(q.y, q.y + q.height), width: Math.abs(q.width), height: Math.abs(q.height) }), back = q => !!q && (q.width < 0 || q.height < 0);
    const m = inOrder(p.media), c = inOrder(p.crop || p.media), u = p.unit || 1, turn = (((p.turn || 0) % 360) + 360) % 360, near = (a, b) => Math.abs(a - b) < 0.01;
    const l = Math.max(m.x, c.x), b = Math.max(m.y, c.y), r = Math.min(m.x + m.width, c.x + c.width), t = Math.min(m.y + m.height, c.y + c.height), box = r > l && t > b ? { left: l, bottom: b, right: r, top: t } : { left: m.x, bottom: m.y, right: m.x + m.width, top: m.y + m.height };
    if (!turn && !back(p.media) && !back(p.crop) && near(u, 1) && near(box.left, 0) && near(box.bottom, 0) && near(m.x, 0) && near(m.y, 0) && near(box.right, m.width) && near(box.top, m.height)) return null;
    const w = (box.right - box.left) * u, h = (box.top - box.bottom) * u, side = turn === 90 || turn === 270;
    return { box, w: side ? h : w, h: side ? w : h, dw: w, dh: h, x: turn === 180 ? w : turn === 270 ? h : 0, y: turn === 90 ? w : turn === 180 ? h : 0, rotate: turn ? -turn : 0 };
  }
  // L: pdf-lib. doc: a PDF it has open. What a form shows (and a stamp, or words typed over the page) is drawn on the page itself and the fields go, so nothing can be filled in
  // afterwards or sit over a signature. 'signed' or 'xfa': one nobody should sign here. Otherwise whether anything changed. Throws where something wouldn't come across
  function flatten(L, doc) {
    const N = s => L.PDFName.of(s), C = doc.context, A = doc.catalog, at = (d, k) => (d && d.get ? C.lookup(d.get(N(k))) : undefined), isD = x => x instanceof L.PDFDict, dict = x => isD(x) ? x : x instanceof L.PDFStream ? x.dict : null, str = x => x && x.asString ? x.asString().replace(/^\//, '') : '', num = x => x && x.asNumber ? x.asNumber() : 0;
    const form = dict(at(A, 'AcroForm')), perms = dict(at(A, 'Perms')), rights = new Set(perms ? ['UR3', 'UR'].map(k => at(perms, k)).filter(Boolean) : []);   // a form Adobe has let people save isn't one anybody has signed
    const signs = d => isD(d) && !rights.has(d) && (['Sig', 'DocTimeStamp'].includes(str(at(d, 'Type'))) || (d.has(N('ByteRange')) && d.has(N('Contents'))));
    for (const [, o] of C.enumerateIndirectObjects()) if (signs(o) || (isD(o) && signs(at(o, 'V')))) return 'signed';
    if (form && (form.has(N('XFA')) || String(at(A, 'NeedsRendering')) === 'true')) return 'xfa';
    // what a field says is on the field, or on the one it is part of
    const up = (d, k) => { for (let i = 0; d && i < 20; i++, d = dict(at(d, 'Parent'))) { const v = at(d, k); if (v !== undefined) return v; } }, OVER = ['Widget', 'FreeText', 'Stamp', 'Ink', 'Line', 'Square', 'Circle', 'Polygon', 'PolyLine', 'Highlight', 'Underline', 'StrikeOut', 'Squiggly', 'Caret'];
    const look = d => { const ap = dict(at(d, 'AP')); if (!ap) return null; const raw = ap.get(N('N')), n = C.lookup(raw); if (n instanceof L.PDFStream) return { ref: raw, s: n }; if (!isD(n)) return null; const k = N(str(at(d, 'AS')) || 'Off'), one = C.lookup(n.get(k)); return one instanceof L.PDFStream ? { ref: n.get(k), s: one } : null; };
    const says = d => { const v = up(d, 'V'), t = str(up(d, 'FT')); return t === 'Btn' ? !(num(up(d, 'Ff')) & 65536) && !!v && str(v) !== 'Off' && !(dict(at(d, 'AP')) && at(at(d, 'AP'), 'N')) : ['Tx', 'Ch'].includes(t) && !!v && (v.size ? v.size() > 0 : !!tidy(v.decodeText ? v.decodeText() : str(v))); };
    const mute = d => { const l = look(d); if (!l) return true; try { return !/\bT[jJ]\b|['"]\s|\bDo\b/.test(new TextDecoder('latin1').decode(L.decodePDFRawStream(l.s).decode())); } catch (_) { return false; } };
    const pages = doc.getPages().map(p => { const l = p.node.Annots(), all = l ? Array.from({ length: l.size() }, (_, i) => ({ raw: l.get(i), d: dict(C.lookup(l.get(i))) })).filter(x => x.d) : []; return { p, all, over: all.filter(x => { const t = str(at(x.d, 'Subtype')); return t === 'Widget' || (OVER.includes(t) && look(x.d)); }) }; });
    if (!pages.some(q => q.over.length)) { if (!form || !(at(form, 'Fields') && at(form, 'Fields').size())) return false; A.delete(N('AcroForm')); return true; }
    const seen = pages.flatMap(q => q.over.map(x => x.d)).filter(d => !(num(at(d, 'F')) & 34)), want = new Set(seen.filter(d => str(at(d, 'Subtype')) === 'Widget' && says(d) && (String(form && at(form, 'NeedAppearances')) === 'true' || mute(d))));
    if (want.size) { const F = doc.getForm(), font = F.getDefaultFont(); F.getFields().forEach(f => { if (f.acroField.getWidgets().some(w => want.has(w.dict))) f.defaultUpdateAppearances(font); }); if ([...want].some(d => !look(d))) throw new Error('form'); }
    for (const q of pages) { if (!q.over.length) continue;
      for (const { d } of q.over) { const l = seen.includes(d) && look(d), R = at(d, 'Rect'), B = l && at(l.s.dict, 'BBox'); if (!l || !R || !B) continue; const nums = a => Array.from({ length: a.size() }, (_, i) => num(a.lookup(i))), [r0, r1_, r2, r3] = nums(R), b = nums(B), m0 = at(l.s.dict, 'Matrix'), m = m0 ? nums(m0) : [1, 0, 0, 1, 0, 0];
        // as every reader puts one on its page: its own box, turned as it says, stretched to the field's
        const pt = [[b[0], b[1]], [b[2], b[1]], [b[2], b[3]], [b[0], b[3]]].map(([x, y]) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]]), x0 = Math.min(...pt.map(t => t[0])), y0 = Math.min(...pt.map(t => t[1])), w = Math.max(...pt.map(t => t[0])) - x0, h = Math.max(...pt.map(t => t[1])) - y0; if (!(w > 0 && h > 0)) continue;
        const sx = Math.abs(r2 - r0) / w, sy = Math.abs(r3 - r1_) / h; l.s.dict.set(N('Type'), N('XObject')); l.s.dict.set(N('Subtype'), N('Form')); if (!l.s.dict.has(N('Resources')) && form && at(form, 'DR')) l.s.dict.set(N('Resources'), form.get(N('DR')));
        q.p.pushOperators(L.pushGraphicsState(), L.concatTransformationMatrix(sx, 0, 0, sy, Math.min(r0, r2) - x0 * sx, Math.min(r1_, r3) - y0 * sy), L.drawObject(q.p.node.newXObject('Flat', l.ref)), L.popGraphicsState()); }
      const rest = q.all.filter(x => !q.over.includes(x)).map(x => x.raw); if (rest.length) q.p.node.set(N('Annots'), C.obj(rest)); else q.p.node.delete(N('Annots')); }
    ['AcroForm', 'Perms'].forEach(k => A.delete(N(k))); return true;
  }
  const SIZE = { signature: [160, 28], date: [90, 20], initial: [40, 20] }, MIN = { signature: { w: 40, h: 12 }, date: { w: 80, h: 12 }, initial: { w: 14, h: 10 } };
  // near the middle of what he is looking at, clear of the boxes there: a signature with its date beside it (under it on a narrow page), or initials. A bigger page gets bigger
  // boxes, so they are the same size on his screen; a narrow one gets boxes that fit it, never smaller than the database takes. A page too small for a date has none
  function spot(kind, page, boxes, mid) {
    const { w: W, h: H } = page, k = Math.max(1, Math.min(W, H) / 595), fit = q => [Math.min(W, Math.max(MIN[q].w, Math.min(SIZE[q][0] * k, W - 20))), Math.min(H, Math.max(MIN[q].h, SIZE[q][1] * k))].map(r1);
    const [w, h] = fit(kind), [dw, dh] = fit('date'), sig = kind === 'signature', wide = sig && w + 12 + dw + 40 <= W, dated = sig && (wide || (W >= MIN.date.w && h + 6 + dh <= H)), bw = !dated ? w : wide ? w + 12 + dw : Math.max(w, dw), bh = !dated || wide ? h : h + 6 + dh;
    const here = (boxes || []).filter(b => b.page === page.n), hits = (x, y) => here.some(b => x < b.x + b.w + 4 && b.x < x + bw + 4 && y < b.y + b.h + 4 && b.y < y + bh + 4), x0 = Math.max(0, Math.min((W - bw) / 2, 40)), y0 = Math.max(0, Math.min(H - bh, (mid == null ? H / 2 : mid) - bh / 2)); let at = [x0, y0];
    out: for (let i = 0; i < 60; i++) for (const s of i ? [-1, 1] : [1]) for (const x of [x0, Math.max(0, W - bw - 40), Math.max(0, (W - bw) / 2)]) { const y = y0 + s * i * 16 * k; if (y < 0 || y + bh > H || hits(x, y)) continue; at = [x, y]; break out; }
    const [x, y] = at.map(r1), one = { kind, page: page.n, x, y: dated && !wide ? r1(y + dh + 6) : y, w, h }; return dated ? [one, { kind: 'date', page: page.n, x: wide ? r1(x + w + 12) : x, y: wide ? r1(y + (h - dh) / 2) : y, w: dw, h: dh }] : [one];
  }
  const everyone = sides => (sides || []).flat();
  const callOf = (p, sides) => { const f = first(p.name); return everyone(sides).filter(q => first(q.name).toLowerCase() === f.toLowerCase()).length > 1 ? tidy(p.name) : f; };   // two Sams go by their whole names
  // the letters a small box has room for: SS, or more of the first name where two people share them, or the whole name where even that is shared
  const letters = (p, sides) => { const w = q => tidy(q.name).split(' ').filter(Boolean), of = n => q => { const l = w(q); return l.length ? l[0].slice(0, n) + (l.length > 1 ? l[l.length - 1][0].toUpperCase() : '') : ''; }, rest = everyone(sides).filter(q => q.id !== p.id);
    for (let n = 1; n < 5; n++) { const f = of(n), t = f(p); if (t && !rest.some(q => low(f(q)) === low(t))) return n === 1 ? t.toUpperCase() : t; } return callOf(p, sides); };
  // short: what is written on the box itself. The whole of it is what a screen reader says
  function boxLabel(b, sides, short) { const all = everyone(sides), p = all.find(q => q.id === b.who), n = p ? callOf(p, sides) : '', many = all.length > 1;
    if (short && p && (b.kind === 'initial' || (many && b.kind === 'date'))) return (b.kind === 'initial' ? '' : 'Date ') + letters(p, sides); return b.kind === 'signature' ? `${n} signs` : b.kind === 'initial' ? `${n} initials` : many ? `Date, ${n}` : 'Date'; }
  function whoBad(sides) {
    const seen = new Set(); if (!everyone(sides).length || !(sides[0] || []).length) return 'Add who signs.';
    for (const p of everyone(sides)) { if (!tidy(p.name)) return tidy(p.email) ? `Add the name for ${tidy(p.email)}.` : 'Add who signs.'; if (tidy(p.email) && !EMAIL.test(tidy(p.email))) return `Check the email for ${tidy(p.name)}.`; const k = low(p.name) + '|' + low(p.email); if (seen.has(k)) return `${tidy(p.name)} is there twice.`; seen.add(k); }
    return '';
  }
  const needBox = (people, boxes) => (people || []).filter(p => !(boxes || []).some(b => b.who === p.id && b.kind === 'signature'));
  const API = { OTHER, isAny, anyBlanks, asNow, docName, prints, upright, flatten, SIZE, MIN, spot, everyone, callOf, boxLabel, whoBad, needBox, r1, PAPER, NOT_LISTED, HOLDERS, rows, state, listed, names, address, print, sellers, bad, short, lawyers, lawyerFor, homeFor, and, first };
  root.DOC = API;
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
