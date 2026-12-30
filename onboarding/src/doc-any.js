// Any other document in Doc signer (migration 123, part B2; onboarding/QUICK-LISTING-PLAN.md): a PDF of Tim's, with a box where each person signs, signed by one side or two.
// The rounds, the seal, the lock and a change sent back are the offers' own; the signing screens are app.js's (signFlow). Here: taking the PDF in, and its one page, which is
// the page with its boxes until it goes out, then who has signed and what is next. Nothing here sends anything he hasn't read. Rules and words: doc-core.js. The boxes: box-ui.js
//   const ANY = window.DOCANY(H)      H: what doc-ui.js is given, with its own go, call, why, share and the signing's helpers under H.any
//     .check(file)                    a PDF nobody could sign is refused, plainly
//     .prepare(R)                     R: { file, bytes, pages }: a form's answers drawn on, turned, cropped and offset pages made upright, and the print it is known by
//     .flatSale(R) .asItCame(...)     the same for a form on an agreement, and the file as it came kept beside it
//     .askHTML(P, C) .askWire()       on Start: its name and who signs     .begin(pid, P, A, say)   filed and started: its id
//     .open(pid, oid, more)           its page
(function () {
  window.DOCANY = function (H) {
    const D = window.DOC, G = H.any, { $, $$, esc, sb } = H, nm = s => `<span translate="no">${esc(s)}</span>`, tidy = s => String(s || '').replace(/\s+/g, ' ').trim(), rid = () => crypto.randomUUID(), copy = x => JSON.parse(JSON.stringify(x)), same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
    const LIVE = ['ready', 'signing', 'held', 'complete'], SIDES = ['purchaser', 'vendor'], other = s => s === 'vendor' ? 'purchaser' : 'vendor', boxId = () => 'b' + rid().replace(/-/g, '').slice(0, 11), EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
    const HURT = 'That PDF is damaged, so it won\'t open. Try another copy of it.';

    /* ── taking the PDF in ── */
    async function check(f) {
      if (!f.size) throw new Error('That file is empty. Try another copy of it.'); if (f.size > G.max) throw new Error('That file is over 25 MB.');
      const b = new Uint8Array(await f.arrayBuffer()); if (!String.fromCharCode(...b.subarray(0, 1024)).includes('%PDF')) throw new Error('That isn\'t a PDF. Save it as a PDF and put that in.');
      let lib; try { lib = await G.pdfjs(); } catch (_) { throw new Error(G.noLib); }
      let d; try { d = await lib.getDocument(Object.assign({ data: b, isEvalSupported: false, verbosity: 0 }, G.pdfOpts)).promise; } catch (e) { throw new Error(e && e.name === 'PasswordException' ? 'That PDF is locked with a password. Save a copy without one and put that in.' : HURT); }
      if (!d.numPages) throw new Error('That PDF has no pages.'); if (d.numPages > 400) throw new Error('That PDF has more than 400 pages.');
    }
    const AGAIN = 'Print it to a new PDF and put that in.', SIGNED = 'That PDF has already been signed digitally. ' + AGAIN, LIVE_FORM = 'That PDF is a kind of form that can\'t be signed here. ' + AGAIN, STUCK = 'That PDF has a form on it that wouldn\'t come across. ' + AGAIN;
    // a form's answers are drawn on its page and its fields go, before anything is signed. Null: nothing on it to do. The one that came is kept beside it (asItCame)
    async function flat(bytes) {
      const L = await G.pdflib(), doc = await L.PDFDocument.load(bytes, { updateMetadata: false }); let r; try { r = D.flatten(L, doc); } catch (_) { throw new Error(STUCK); }
      if (r === 'signed' || r === 'xfa') throw new Error(r === 'signed' ? SIGNED : LIVE_FORM); if (!r) return null; let out;
      try { out = await doc.save({ updateFieldAppearances: false }); const N = L.PDFName, back = await L.PDFDocument.load(out, { updateMetadata: false }); if (back.catalog.has(N.of('AcroForm')) || back.getPageCount() !== doc.getPageCount() || back.getPages().some(p => on(L, p).includes('/Widget'))) throw 0; } catch (_) { throw new Error(STUCK); } return out;
    }
    const on = (L, p) => { const a = p.node.Annots(), N = L.PDFName; return a ? Array.from({ length: a.size() }, (_, k) => { const x = a.lookup(k); return String(x && x.get ? x.get(N.of('Subtype')) : ''); }) : []; };   // what is stuck on top of a page
    // an agreement that came with a form on it: the same, before it is read and filed. One that can't be opened here is left for the filling in to say so, as before
    async function flatSale(R) { let L; try { L = await G.pdflib(); await L.PDFDocument.load(R.bytes, { updateMetadata: false }); } catch (_) { return R; } const b = await flat(R.bytes); if (!b) return R; const N = await H.blankRead(new File([b], R.file.name, { type: 'application/pdf' })); return Object.assign(N, { original: R.bytes }); }
    const asItCame = (pid, bytes, file, name) => put(pid, bytes, file.replace(/(\.pdf)?$/i, ' (as it came).pdf'), name + ', as it came');
    // a page that is turned, cut down, off to one side or measured the wrong way round is drawn upright on a new page, so ink lands where he put the box. The words and lines on it are the same ones
    async function prepare(R) {
      let L; try { L = await G.pdflib(); } catch (_) { throw new Error(G.noLib); }
      const load = b => L.PDFDocument.load(b, { updateMetadata: false }), N = L.PDFName, unit = p => { const u = p.node.lookup(N.of('UserUnit')); return u && u.asNumber ? u.asNumber() : 1; }, plans = d => d.getPages().map(p => D.upright({ media: p.getMediaBox(), crop: p.getCropBox(), turn: p.getRotation().angle, unit: unit(p) }));
      let doc; try { doc = await load(R.bytes); if (doc.getPageCount() !== R.pages.length) throw new Error('pages'); } catch (e) { throw new Error(/encrypt/i.test(String(e && e.message)) ? 'That PDF is locked, so nobody can sign on it. Save an unlocked copy and put that in.' : HURT); }
      const lost = 'That PDF has a sideways page with notes or a form on it that wouldn\'t come across. ' + AGAIN; let bytes = R.bytes, P = R.pages; const f = await flat(bytes); if (f) { bytes = f; doc = await load(bytes); }
      const plan = plans(doc), pages = doc.getPages();
      if (plan.some(Boolean)) {
        // a comment on top of a page isn't part of it and would be lost: refused, so nobody signs less than he put in
        if (plan.some((u, i) => u && on(L, pages[i]).some(t => !['/Link', '/Popup'].includes(t)))) throw new Error(lost);
        try { for (const [i, u] of plan.entries()) { if (!u) continue; const p = doc.getPage(i), e = p.node.Contents() ? await doc.embedPage(p, u.box) : null; doc.removePage(i); const q = doc.insertPage(i, [u.w, u.h]); q.setCropBox(0, 0, u.w, u.h); q.setRotation(L.degrees(0)); if (e) q.drawPage(e, { x: u.x, y: u.y, width: u.dw, height: u.dh, rotate: L.degrees(u.rotate) }); }
          bytes = await doc.save({ updateFieldAppearances: false }); if (plans(await load(bytes)).some(Boolean)) throw 0; } catch (_) { throw new Error(lost); }
      }
      if (bytes !== R.bytes) try { P = await G.readPages(bytes); } catch (_) { throw new Error(lost); }
      if (P.some(p => p.w < 50 || p.h < 50 || p.w > 5000 || p.h > 5000)) throw new Error('One of its pages is too big or too small to sign on.');
      const t = D.prints(P.map((p, i) => ({ w: p.w, h: p.h, items: R.pages[i].items }))), enc = s => new TextEncoder().encode(s), print = t ? await G.sha(enc(t.head + '|' + await G.sha(enc(t.words)))) : null;
      const known = print ? ((await soft(sb.from('doc_forms').select('id,name,pages,boxes').eq('print', print).is('away_at', null), [])) || [])[0] || null : null;
      const rows = known ? [0, 1].map(s => Math.max(0, ...(known.boxes || []).filter(b => +b.side === s).map(b => +b.pos))) : [1, 0];
      return { key: rid(), name: known ? known.name : D.docName(R.file.name), file: R.file.name, bytes, original: bytes === R.bytes ? null : R.bytes, pages: P, print, known, sides: rows.filter((n, i) => !i || n).map(n => Array.from({ length: Math.max(1, n) }, () => ({ id: rid(), name: '', email: '' }))) };
    }
    const soft = async (q, none) => { try { const { data, error } = await q; return error ? none : data; } catch (_) { return none; } };
    async function put(pid, bytes, name, title) {
      const key = rid(), sha = await G.sha(bytes), path = G.paths(pid, key, 'Other', name, 'application/pdf').path, up = await sb.storage.from('property-files').upload(path, new Blob([bytes], { type: 'application/pdf' }), { contentType: 'application/pdf', upsert: false }).catch(e => ({ error: e }));
      if (up.error) throw new Error('The document didn\'t save. Check you have signal, then try again.');
      return { doc: await H.must(sb.rpc('agent_repo_add', { p_property: pid, p_item: { key, kind: 'Other', name, title, path, mime_type: 'application/pdf', size_bytes: bytes.length, sha256: sha } })), path, sha };
    }
    async function begin(pid, P, A, say) {
      say('Saving it...'); if (!P.filed || P.filed.pid !== pid) { const f = await put(pid, P.bytes, P.file, A.name); P.filed = { pid, id: f.doc.id, path: f.path, sha: f.sha }; }
      if (P.original && !P.kept) { await asItCame(pid, P.original, P.file, A.name); P.kept = true; }
      await G.confirm(P.filed.path, P.filed.sha); const r = await H.call('agent_doc_start', { p_property: pid, p_key: P.key, p: { name: A.name, document_id: P.filed.id, sizes: P.pages.map(p => [p.w, p.h]), print: P.print, sides: A.sides } });
      if (r.error || !r.data) throw new Error(H.why(r.error, 'Not started yet.')); return r.data.offer_id;
    }

    /* ── its name and who signs: on Start, and on its own page ── */
    const nameHTML = (v, saves) => `<label class="f" for="daName" style="margin-top:0">What it's called</label><input type="text" id="daName"${saves ? ' data-nodirty' : ''} autocomplete="off" maxlength="120" value="${esc(v)}">`;
    // locked: the sides that have signed, whose names stay as they are
    function who(box, sides, locked, changed) {
      const S = copy(sides).map(s => s.length ? s : [{ id: rid(), name: '', email: '' }]), no = i => (locked || []).includes(i), own = changed ? ' data-nodirty' : '';   // his page here saves as he goes
      const pull = () => { $$('[data-dap]', box).forEach(c => { const [i, j] = c.dataset.dap.split('.'), p = S[i][j]; p.name = no(+i) ? p.name : $('[data-k=name]', c).value; p.email = $('[data-k=email]', c).value; }); return S; };
      const row = (p, i, j) => `<div class="qk-owner" data-dap="${i}.${j}">${no(i) ? `<p style="margin:8px 0 0" translate="no"><b>${esc(p.name)}</b></p>` : `<label class="f" for="daN${i}${j}">Name</label><input type="text" id="daN${i}${j}"${own} data-k="name" autocomplete="off" maxlength="200" value="${esc(p.name)}">`}<label class="f" for="daE${i}${j}">Email, to sign on their own phone</label><input type="email" id="daE${i}${j}"${own} data-k="email" autocomplete="off" maxlength="254" value="${esc(p.email)}">${!no(i) && (S[i].length > 1 || i) ? `<button class="btn link" type="button" data-darm="${i}.${j}">Take them off</button>` : ''}</div>`;
      const draw = at => { box.innerHTML = S.map((s, i) => `<div data-daside="${i}"><p class="qk-h"${i ? ' style="margin-top:16px"' : ''}>${S.length < 2 ? 'Who signs' : i ? 'Who signs after them' : 'Who signs first'}</p>${s.map((p, j) => row(p, i, j)).join('')}${no(i) || s.length > 11 ? '' : `<button class="btn link" type="button" data-daadd="${i}">+ Someone who signs with them</button>`}</div>`).join('') + (S.length < 2 && !(locked || []).length ? '<button class="btn link" type="button" id="daTwo">+ Someone who signs after them</button>' : '');
        const add = (i, fresh) => { pull(); if (fresh) S.push([]); S[i].push({ id: rid(), name: '', email: '' }); draw(`#daN${i}${S[i].length - 1}`); if (changed) changed(); };
        $$('[data-daadd]', box).forEach(b => b.addEventListener('click', () => add(+b.dataset.daadd))); const t = $('#daTwo', box); if (t) t.addEventListener('click', () => add(1, true));
        $$('[data-darm]', box).forEach(b => b.addEventListener('click', () => { pull(); const [i, j] = b.dataset.darm.split('.').map(Number); S[i].splice(j, 1); if (!S[i].length) S.splice(i, 1); draw(); if (changed) changed(); })); const f = at && $(at, box); if (f) f.focus(); };
      draw(); if (changed) box.addEventListener('input', () => changed());
      return { all: () => pull().map(s => s.map(p => ({ id: p.id, name: tidy(p.name), email: tidy(p.email).toLowerCase() }))), fill: names => { pull(); const free = S[0].filter(p => !tidy(p.name)); names.forEach(n => { const p = free.shift(); if (p) Object.assign(p, n); else S[0].push(Object.assign({ id: rid() }, n)); }); draw(); if (changed) changed(); } };
    }
    // empty rows nobody filled in are left out; a second side with nobody in it isn't a side. on: who is on it already. Emptying one of those isn't taking them off
    const cleanSides = (s, on) => s.map(l => l.filter(p => p.name || p.email || (on && on.has(p.id)))).filter((l, i) => !i || l.length);
    const askHTML = P => `<div class="card tight" id="daAsk">${nameHTML(P.name)}${P.known ? '<p class="small" id="daKnown">You\'ve used this form before, so its places are ready.</p>' : ''}<div id="daWho" style="margin-top:14px"></div><div id="dsOwners"></div></div>`;
    const askWire = P => { const W = who($('#daWho'), P.sides); return { fill: W.fill, read: () => ({ name: tidy($('#daName').value), sides: cleanSides(W.all()) }), bad: () => { const n = tidy($('#daName').value); if (!n) return ['#daName', 'Add what it\'s called.']; const t = D.whoBad(cleanSides(W.all())); return t ? ['#daWho input', t] : null; } }; };

    /* ── its page ── */
    const LEFT = {};   // by document: the round after which something he hadn't sent, kept only on this device, could no longer be used
    const NOW = {}, KEEP = () => H.keep();   // the page he is on
    // what the keeping engine is told about it (app.js). id: home/document/how many rounds were sealed when he began
    const FLD = ['name', 'sides', 'boxes', 'remember'], keeps = { fields: { name: { label: 'What it\'s called', type: 'fig' }, sides: { label: 'Who signs', type: 'fig', say: v => D.and(D.everyone(v).map(p => p.name || p.email)) }, boxes: { label: 'The boxes', say: v => `${(v || []).length} box${(v || []).length === 1 ? '' : 'es'}` }, remember: { label: 'Remember these places', say: v => v ? 'Yes' : 'No' } },
      check: (f, v) => f === 'sides' ? D.whoBad(v) : f === 'name' && !tidy(v) ? 'Add what it\'s called.' : '',
      send: async (id, s) => { const r = await H.call('agent_doc_places', { p_offer: id.split('/')[1], p: s.p, p_was: s.was }); if (r.error || !r.data || !r.data.ok) { if (r.error && NOW.kid === id && NOW.moved && /They have signed this|was stopped/.test(r.error.message || '')) NOW.moved(); return r; }
        const d = D.asNow(r.data.doc); return { data: { ok: true, doc: r.data.doc, now: FLD.reduce((o, k) => Object.assign(o, { [k]: d[k] }), {}) } }; } };
    async function read(pid, oid) {
      const by = (t, c, o) => H.must(o ? sb.from(t).select(c).eq('offer_id', oid).order(o) : sb.from(t).select(c).eq('offer_id', oid)), [o, ps, signings, rounds, docs, ags, drafts, mails, asks, sets] = await Promise.all([H.must(sb.from('property_offers').select('*').eq('id', oid).single()), H.must(sb.from('properties').select('id,address').eq('id', pid)),
        by('offer_signings', '*', 'released_at'), by('offer_rounds', '*', 'number'), by('offer_documents', '*', 'number'), by('offer_agreements', '*'), by('offer_drafts', '*', 'number'), by('offer_mail_drafts', '*', 'created_at'), by('offer_sign_asks', '*', 'at').catch(() => []), soft(sb.from('offer_settings').select('link_changes_default'), [])]);
      if (!o || o.property_id !== pid || !D.isAny(o)) return null; const ids = signings.map(g => g.id), signers = ids.length ? await H.must(sb.from('offer_signers').select(G.cols).in('signing_id', ids).order('position')) : [], blank = await H.must(sb.from('offer_blanks').select('*').eq('id', o.doc.blank_id).single());
      return { o, pid, oid, address: ((ps || [])[0] || {}).address || '', signings, signers, rounds, docs, ag: (ags || [])[0] || null, draft: drafts[drafts.length - 1] || null, mails, asks: asks || [], blank, changes: (((sets || [])[0]) || {}).link_changes_default === true };
    }
    const sideOf = (doc, s) => (doc.sides || [])[s === 'vendor' ? 1 : 0] || [], call = (l, doc) => D.and(l.map(p => D.callOf(p, doc.sides)));
    async function open(pid, oid, more) {
      const seq = H.seq(), m = more || {}; NOW.kid = NOW.moved = null; await KEEP().leave(); if (seq !== H.seq()) return; H.header('Doc signer', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>'; const X = await read(pid, oid); if (seq !== H.seq()) return; if (!X) return H.missing(); H.known(oid);
      const done = new Set(X.rounds.map(r => r.signing_id)); X.live = X.signings.filter(g => LIVE.includes(g.status) && !done.has(g.id)).pop() || null; X.doc = X.o.doc; X.last = X.rounds[X.rounds.length - 1] || null; X.two = X.doc.sides.length > 1;
      // now: the document with what he has changed since it went out. What is out, and what they see, is X.doc. Once a round is sealed, what he hadn't sent goes
      X.now = D.asNow(X.doc); X.kid = `${pid}/${oid}/${X.rounds.length}`; const over = X.ag || ['withdrawn', 'lapsed', 'declined'].includes(X.o.status); for (let n = 0; n < X.rounds.length + (over ? 1 : 0); n++) { if (KEEP().peek('docany', `${pid}/${oid}/${n}`)) LEFT[oid] = X.rounds.length; KEEP().drop('docany', `${pid}/${oid}/${n}`); } X.kept = KEEP().peek('docany', X.kid) || {}; X.unsent = !!X.doc.next || Object.keys(X.kept).length > 0;
      // the last of a side has just signed: the server makes the sealed copy
      if (X.live && X.live.status === 'complete' && !m.tried) { H.main().innerHTML = '<div class="loading" id="sgLocking">Everyone has signed. Sealing it...</div>'; X.lockSay = await G.offerCall('offer-sign', { action: 'lock', signing_id: X.live.id }); if (seq !== H.seq()) return; return open(pid, oid, Object.assign({}, m, { tried: true, lockSay: X.lockSay })); }
      X.here = () => seq === H.seq(); X.again = (o) => open(pid, oid, o); H.header(X.doc.name, '', 0); X.lockSay = m.lockSay;
      if (over) return drawDone(X, m); if (X.live && !m.edit) return drawLive(X, m); return drawPlaces(X, m);
    }
    const head = (X, name) => `<h1 translate="no">${esc(name || X.doc.name)}</h1><p class="small" style="margin-top:0" translate="no">${esc(X.address)}</p>`;
    // each round, with who has signed
    function cards(X) {
      const card = (g, r) => { const n = (r || g).doc_round || g.round_no || 1, P = X.signers.filter(s => s.signing_id === g.id && !s.void_at), rest = P.filter(s => !s.finished_at), turn = !r && g.method === 'in_person' && ['ready', 'signing'].includes(g.status);
        return `<div class="card qk-rows" data-daround="${n}"><h2 style="margin-top:0">${X.two ? `Round ${n}${n > 1 && r && r.changes ? ', changed' : ''}` : 'Signing'}</h2>${P.map(s => `<div class="qk-row"><span>${nm(s.name)}</span>${turn && !s.finished_at && s !== rest[0] ? `<button class="btn link" type="button" data-daturn="${s.id}">Start ${nm(D.first(s.name))}'s turn</button>` : `<span class="${r || s.finished_at ? 'qk-ok' : 'small'}">${r || s.finished_at ? 'Signed' : s.verified_at || s.consent_at ? 'Has it open' : 'Waiting'}</span>`}</div>`).join('')}${r ? '<p class="small" style="margin:8px 0 0">Sealed. It can\'t change now.</p>' : ''}</div>`; };
      return `<div id="daRounds">${X.rounds.map(r => card(X.signings.find(g => g.id === r.signing_id) || {}, r)).join('')}${X.live ? card(X.live, null) : ''}</div>`;
    }
    const foot = (X, stop) => `<button class="btn ghost" type="button" id="daShare">Save or share the PDF</button>${H.plink('doc-signer', 'Back to Documents', 'btn ghost')}${stop ? '<button class="btn link" type="button" id="daStop">Stop this one</button>' : ''}`;
    const slug = X => G.slug(X.doc.name + ' ' + X.address);
    function footWire(X) {
      const file = async () => X.ag ? { bytes: await G.file(X.ag.path, X.ag.sha256), name: `Signed-${slug(X)}.pdf` } : X.last ? { bytes: await G.file(X.last.path, X.last.sha256), name: `${X.two ? 'Round-' + (X.last.doc_round || 1) + '-' : 'Signed-'}${slug(X)}.pdf` } : { bytes: await G.blank(X.blank), name: `${slug(X)}.pdf` };
      const s = $('#daShare'), b = $('#daStop'); s.addEventListener('click', () => H.share(s, file)); if (!b) return;
      b.addEventListener('click', async () => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = X.live || X.last ? 'Tap again to stop it. Any links stop working' : 'Tap again to stop it'; return; } b.disabled = true; const r = await H.call('agent_offer_status', { p_offer: X.oid, p_status: 'withdrawn', p_at: new Date().toISOString(), p_note: null }); if (r.error) { b.disabled = false; return H.atBtn(b, H.why(r.error, 'Not stopped.'), 'err'); } if (X.here()) X.again(); });
    }
    const mailsOf = X => { const g = X.live && X.live.id; return X.mails.filter(x => x.status !== 'void' && (X.ag ? /^agreed_/.test(x.kind) : x.signing_id === g)); };

    /* ── out to be signed ── */
    function drawLive(X, m) {
      const g = X.live, S = X.signers.filter(s => s.signing_id === g.id && !s.void_at), todo = S.filter(s => !s.finished_at), names = call(todo, X.doc), open_ = ['ready', 'signing'].includes(g.status), M = mailsOf(X), waiting = M.some(x => x.status === 'draft'), asks = X.asks.filter(a => S.some(s => s.id === a.signer_id)), unsealed = g.status === 'complete' && X.lockSay && !X.lockSay.ok && /fall off the page/.test(X.lockSay.error || '');
      const main = open_ && todo.length && g.method === 'in_person' ? `<button class="btn primary" type="button" data-daturn="${todo[0].id}">Start ${nm(D.first(todo[0].name))}'s turn</button>` : open_ && todo.length && !waiting ? `<button class="btn primary" type="button" id="daLinks">${M.some(x => x.status === 'sent') ? `Remind ${nm(names)}` : `Send ${nm(names)} the link`}</button>` : g.status === 'complete' ? '<button class="btn primary" type="button" id="daLock">Seal it</button>' : '';
      H.main().innerHTML = `<div class="view-pad dr-page" id="daLive">${head(X)}${cards(X)}
        ${asks.map(a => `<div class="card note tight" data-daask><p style="margin:0"><b>${nm((S.find(s => s.id === a.signer_id) || {}).name || '')} says</b></p><p style="margin:4px 0 0">${esc(a.text)}</p></div>`).join('')}
        ${X.unsent && open_ ? '<div class="card note tight" id="daUnsent"><p class="small" style="margin:0">You\'ve changed it since it went out. They have it as it went out until you send it again.</p></div>' : ''}
        ${g.status === 'held' ? '<div class="card note tight"><p class="small" style="margin:0">A mark was made on it, so signing has stopped.</p><div class="toolbar"><button class="btn ghost" type="button" id="daReset">Start this round again</button></div></div>' : ''}
        ${unsealed ? '<div class="card note tight" id="daUnsealed"><p class="small" style="margin:0">Something written on it runs off the page, so it can\'t be sealed. They need to sign this round again without it.</p><div class="toolbar"><button class="btn ghost" type="button" id="daReset">Start this round again</button></div></div>' : ''}
        ${G.mailHTML(M, waiting ? 'Ready to send' : 'Emails', 'sgMail', waiting ? 'Read it, then press Send.' : '', true)}
        <div class="toolbar" id="daBar">${main}${open_ ? '<button class="btn ghost" type="button" id="daEdit">Change it</button>' : ''}${foot(X, true)}</div></div>`;
      H.top(); footWire(X); G.mailWire(M, () => X.again()); if (X.lockSay && !X.lockSay.ok && $('#daLock')) H.atBtn($('#daLock'), X.lockSay.error || 'It wasn\'t sealed yet. Tap to try again.', 'err');
      $$('[data-daturn]').forEach(b => b.addEventListener('click', () => turn(X, g, b.dataset.daturn, b)));
      const on = (q, f) => { const b = $(q); if (b) b.addEventListener('click', () => f(b)); };
      on('#daLinks', async b => { b.disabled = true; try { await links(X, g); if (X.here()) X.again(); } catch (e) { b.disabled = false; H.atBtn(b, H.why(e, 'Not ready yet.'), 'err'); } });
      on('#daEdit', () => X.again({ edit: true })); on('#daLock', () => X.again());
      on('#daReset', async b => { b.disabled = true; const r = await H.call('agent_signing_revert_round', { p_signing: g.id, p_reason: unsealed ? 'It could not be sealed' : 'A mark was made on it' }); if (r.error) { b.disabled = false; return H.atBtn(b, H.why(r.error, 'Not done.'), 'err'); } if (X.here()) X.again(); });
    }
    async function turn(X, g, id, b) { b.disabled = true; const r = g.status === 'ready' ? await H.call('agent_signing_start', { p_signing: g.id }) : {}; if (r.error) { b.disabled = false; return H.atBtn(b, H.why(r.error, 'Not started.'), 'err'); } if (X.here()) G.turn(g.id, id); }
    const links = (X, g) => G.links(Object.assign({}, g, { doc: X.doc.name }), { address: X.address });

    /* ── signed by everyone, or stopped ── */
    function drawDone(X, m) {
      const M = mailsOf(X), asked = M.length > 0;
      H.main().innerHTML = `<div class="view-pad dr-page" id="daDone">${head(X)}${X.ag ? '<div class="card okc tight" id="daFinal"><p style="margin:0"><b>Signed by everyone</b></p><p class="small" style="margin:4px 0 0">It is locked, so it can\'t change.</p>' + (X.doc.left || LEFT[X.oid] === X.rounds.length ? '<p class="small" id="daLeft" style="margin:4px 0 0">What you changed while it was out wasn\'t used. This is as they signed it.</p>' : '') + '</div>' : '<div class="card note tight" id="daStopped"><p style="margin:0">Stopped. Any links no longer work.</p></div>'}${X.rounds.length ? cards(X) : ''}
        ${X.ag ? G.mailHTML(M, 'Their copies', 'sgMail', M.some(x => x.status === 'draft') ? 'Read each one, then press Send.' : '', true) : ''}<div class="toolbar">${X.ag && !asked ? '<button class="btn primary" type="button" id="daCopies">Send everyone their copy</button>' : ''}${foot(X, false)}</div></div>`; H.top(); footWire(X); if (X.ag) G.mailWire(M, () => X.again());
      const c = $('#daCopies'); if (c) c.addEventListener('click', async () => { c.disabled = true; try { let n = 0; await G.agentLoad(); for (const [i, side] of SIDES.entries()) { const g = X.signings.filter(x => x.side === side && X.rounds.some(r => r.signing_id === x.id)).pop(); if (!g) continue;
          for (const s of X.signers.filter(y => y.signing_id === g.id && !y.void_at).map(y => Object.assign({}, y, { email: ((X.doc.sides[i] || [])[y.position - 1] || {}).email || y.email })).filter(y => y.email)) { const w = G.mail.docCopyDraft({ first: D.first(s.name), doc: X.doc.name, address: X.address }); await H.must(sb.rpc('agent_mail_draft_add', { p_offer: X.oid, p_kind: i ? 'agreed_vendors' : 'agreed_purchasers', p_signer: s.id, p_to: [s.email], p_cc: [], p_subject: w.subject, p_body: w.body, p_attach: { path: X.ag.path, sha256: X.ag.sha256, name: `${X.doc.name.replace(/[^A-Za-z0-9 ,.-]+/g, '').slice(0, 80) || 'Signed copy'}.pdf` } })); n++; } }
        if (!X.here()) return; if (!n) { c.disabled = false; return H.atBtn(c, 'Nobody who signed has an email here. Save or share the PDF instead.', 'err'); } X.again(); } catch (e) { c.disabled = false; H.atBtn(c, H.why(e, 'Not ready yet.'), 'err'); } });
    }

    /* ── the page with its boxes ── */
    async function drawPlaces(X, m) {
      const R = X.rounds, signed = SIDES.filter(s => R.some(r => r.side === s)), side = X.last ? other(X.last.side) : 'purchaser', locked = signed.map(s => SIDES.indexOf(s)), fixed = signed.includes(side), doc = Object.assign(copy(X.now), copy(X.kept)), P = { srv: copy(X.now) };
      // who signs as he last typed it, and as it last made sense: a box is only for somebody with a name
      let typed = doc.sides; if (D.whoBad(typed)) doc.sides = copy(X.now.sides);
      const T = { me: null }, people = () => doc.sides.filter((_, i) => !locked.includes(i)).flat(), mine = () => new Set(people().map(p => p.id)), sizes = X.blank.sizes, sd = () => sideOf(doc, side);
      let layers = [], st = null; if (R.length) { layers = (await G.layers(X.oid)).layers || []; if (!X.here()) return; st = G.nego.standing(layers); } const changed = X.last && layers.length ? [...new Set((layers[layers.length - 1].marks || []).map(k => k.page))].sort((a, b) => a - b) : [];
      let page = changed[0] || (doc.boxes.filter(b => mine().has(b.who)).sort((a, b) => a.page - b.page)[0] || { page: 1 }).page;
      H.main().innerHTML = `<div class="view-pad dr-page" id="daPlaces">${head(X, doc.name)}<div id="daTop" hidden></div>${X.last ? `<div class="card note tight" id="daBack"><p style="margin:0"><b>${changed.length ? 'Changed' : 'Signed'} by ${nm(call(sideOf(doc, X.last.side), doc))}.</b> Look it over, then send it to ${nm(call(sd(), doc))}.</p>${!X.live && (X.doc.left || LEFT[X.oid] === R.length) ? '<p class="small" id="daLeft" style="margin:4px 0 0">Some of what you changed while it was out wasn\'t used. Check the names, emails and boxes before you send it.</p>' : ''}</div>` : ''}
        <div class="dr-nav"${sizes.length < 2 ? ' data-one' : ''}><label class="sr" for="daPage">Page</label><select id="daPage"${sizes.length < 2 ? ' hidden' : ''}></select><span class="dr-zoom"><button class="btn link" type="button" id="daOut" aria-label="Zoom out">&minus;</button><span id="daZoom">100%</span><button class="btn link" type="button" id="daIn" aria-label="Zoom in">+</button></span></div>
        <div id="daCanvas" class="dr-holder"></div>
        ${fixed ? '' : `<div class="da-tools" id="daTools"><div id="daPeople" class="da-people" role="group" aria-label="Who the box is for"></div><div class="da-two"><button class="btn ghost" type="button" id="daSig">+ Signature</button><button class="btn ghost" type="button" id="daInit">+ Initials</button></div><p class="small" id="daSay" role="status" aria-live="polite"></p><button class="btn link" type="button" id="daOff" hidden>Take this box off</button></div>`}
        ${doc.print && !R.length ? `<label class="choice cb" id="daRem"><input type="checkbox" id="daRemember" data-nodirty${doc.remember ? ' checked' : ''}><span class="mark"></span><span><span class="ct">Remember these places for this form</span></span></label>` : ''}
        ${R.length ? `<label class="choice cb"><input type="checkbox" id="daChanges" data-nodirty${X.changes ? ' checked' : ''}><span class="mark"></span><span><span class="ct">They can change it from their link</span></span></label>` : ''}
        <div class="toolbar" id="daBar"><button class="btn primary" type="button" id="daSend">Send to sign</button><button class="btn ghost" type="button" id="daHere">Sign on this device</button></div>
        <details class="card tight" id="daNames"><summary>Its name and who signs</summary>${R.length ? '' : nameHTML(doc.name, true)}<div id="daWho" style="margin-top:14px"></div></details><div id="daSlot"></div>${R.length ? cards(X) : ''}
        <div class="toolbar">${X.live ? '<button class="btn ghost" type="button" id="daLeave">Leave it as it went out</button>' : ''}${foot(X, true)}</div></div>`;
      H.top(); footWire(X); const lv = $('#daLeave'); if (lv) lv.addEventListener('click', async () => { lv.disabled = true; await KEEP().flushAll(); const r = await H.call('agent_doc_leave', { p_offer: X.oid }); if (r.error) { lv.disabled = false; return H.atBtn(lv, H.why(r.error, 'Not put back yet.'), 'err'); } KEEP().drop('docany', X.kid); if (X.here()) X.again(); }); const pageEl = $('#daPlaces'), here = () => pageEl.isConnected && X.here(), say = t => { const e = $('#daSay'); if (e) e.textContent = t; };

      // it saves as he goes, on the engine Home and sellers uses: kept on this device from the first moment, sent, sent again, and offered back if he was cut off
      const save = () => pageEl.dispatchEvent(new Event('change')), flush = async () => { await KEEP().flushAll(); return KEEP().peek('docany', X.kid) ? 'Not saved yet. See the top of the page.' : ''; };

      const boxes = () => doc.boxes.filter(b => mine().has(b.who)), at = k => doc.boxes.find(b => b.id === k), sideAt = b => doc.sides.findIndex(s => s.some(p => p.id === b.who)), bytes = await G.blank(X.blank).catch(e => { $('#daCanvas').innerHTML = `<p class="small err">${esc(e.message || G.noLib)}</p>`; return null; }); if (!here() || !bytes) return;
      const options = () => { $('#daPage').innerHTML = sizes.map((_, i) => { const n = i + 1, c = boxes().filter(b => b.page === n).length; return `<option value="${n}"${n === page ? ' selected' : ''}>Page ${n}${changed.includes(n) ? ', changed' : c ? ` (${c})` : ''}</option>`; }).join(''); };
      const off = k => { if (!at(k)) return false; doc.boxes = doc.boxes.filter(b => b.id !== k); save(); options(); say('Taken off.'); return true; };
      // a date still beside its signature (as spot() set them down) goes where the signature goes; moved on its own, it stays where he put it
      const beside = s => { const n = (a, b) => Math.abs(a - b) < 0.3, b = s.kind === 'signature' && doc.boxes.find(d => d.kind === 'date' && d.who === s.who && d.page === s.page && (n(d.x, s.x + s.w + 12) && n(d.y, D.r1(s.y + (s.h - d.h) / 2)) || n(d.x, s.x) && n(d.y + d.h + 6, s.y))); return b ? { b, x: b.x - s.x, y: b.y - s.y } : null; };
      const put = (k, b) => { const s = at(k), d = b.w === s.w && b.h === s.h && (T.pair || beside(s)), c = S.cur(); Object.assign(s, { x: b.x, y: b.y, w: b.w, h: b.h }); if (!d || !c) return; d.b.x = D.r1(Math.max(0, Math.min(c.W - d.b.w, b.x + d.x))); d.b.y = D.r1(Math.max(0, Math.min(c.H - d.b.h, b.y + d.y))); S.place(d.b.id); };
      const S = window.BOXUI({ holder: $('#daCanvas'), render: G.render, bytes: async () => bytes, key: 'any-' + X.blank.id, noLib: G.noLib, free: true, fixed: fixed, first: () => page, zoom: { in: $('#daIn'), out: $('#daOut'), say: $('#daZoom') },
        list: n => fixed ? [] : boxes().filter(b => b.page === n).map(b => { return { k: b.id, b, label: D.boxLabel(b, doc.sides), text: D.boxLabel(b, doc.sides, true), cls: `da-mk da-s${sideAt(b)}${b.kind === 'initial' ? ' da-i' : b.kind === 'date' ? ' da-d' : ''}` }; }),
        get: k => { const b = at(k); return { x: b.x, y: b.y, w: b.w, h: b.h }; }, min: k => D.MIN[at(k).kind], put, keep: k => { const b = copy(at(k)), d = beside(b), was = d && copy(d.b); T.pair = d; return () => { Object.assign(at(k), b); if (d) Object.assign(d.b, was); T.pair = null; }; }, make: () => null, remove: off,
        done: () => { T.pair = null; save(); }, sync: k => { const b = $('#daOff'); if (b) b.hidden = !k; const x = k && at(k); if (x && T.me !== x.who) { T.me = x.who; chips(); } }, painted: cur => { if (st) G.layer(cur, st, cur.n, null); cur.wrapEl.dataset.any = '1'; } });
      const go = n => { page = n; S.select(null); options(); return S.paint(n); }; $('#daPage').addEventListener('change', e => go(+e.target.value)); options(); S.paint(page); if (m.note) say(m.note);
      // who the next box is for: asked only where there is more than one person
      const chips = () => { const e = $('#daPeople'), l = people(); if (!e) return; if (!l.some(p => p.id === T.me)) T.me = (D.needBox(l, doc.boxes)[0] || l[0] || {}).id || null; e.hidden = l.length < 2; e.innerHTML = l.length < 2 ? '' : l.map(p => `<button class="btn ${p.id === T.me ? 'primary' : 'ghost'}" type="button" data-dame="${p.id}" aria-pressed="${p.id === T.me}">${nm(D.callOf(p, doc.sides) || 'No name yet')}</button>`).join(''); $$('[data-dame]', e).forEach(b => b.addEventListener('click', () => { T.me = b.dataset.dame; T.picked = true; chips(); const n = $(`[data-dame="${T.me}"]`); if (n) n.focus(); })); }; chips();
      // the middle of what he can see of the page, clear of the bars at the top and bottom of the screen, in points from the bottom of the page. Null: none of it
      const seen = (r, cur) => { const on = y => { const e = document.elementFromPoint(r.left + r.width / 2, y); return !!e && cur.wrapEl.contains(e); }; let t = Math.max(r.top, 0), b = Math.min(r.bottom, innerHeight); while (t < b && !on(t + 1)) t += 8; while (b > t && !on(b - 1)) b -= 8; return b - t > 12 ? cur.H - ((t + b) / 2 - r.top) / r.height * cur.H : null; };
      const add = kind => { const cur = S.cur(); if (!cur) return; if (!T.me) { $('#daNames').open = true; return say('Add who signs first.'); } const r = cur.wrapEl.getBoundingClientRect(), mid = seen(r, cur), made = D.spot(kind, { n: cur.n, w: cur.W, h: cur.H }, doc.boxes, mid).map(x => Object.assign({ id: boxId(), who: T.me }, x));
        doc.boxes = doc.boxes.concat(made); save(); options(); S.select(made[0].id); { const e = S.el(made[0].id), q = e && e.getBoundingClientRect(), o = q && document.elementFromPoint(q.left + q.width / 2, q.top + q.height / 2); if (e && !(o && e.contains(o))) e.scrollIntoView({ block: 'center' }); } say('Drag it to where it goes.'); ['#daSend', '#daHere'].forEach(q => H.atBtn($(q), '')); };
      if (!fixed) { // one tap each: whoever still has nowhere to sign is next, unless he has just chosen who
        $('#daSig').addEventListener('click', () => { const need = D.needBox(people(), doc.boxes); if (!T.picked && need.length && !need.some(p => p.id === T.me)) { T.me = need[0].id; chips(); } T.picked = false; add('signature'); }); $('#daInit').addEventListener('click', () => add('initial')); $('#daOff').addEventListener('click', () => { if (off(S.sel())) S.select(null); }); if (!m.note) say(boxes().length ? doc.known && !R.length ? 'These are the places from last time. Drag one to move it.' : 'Drag a box to move it.' : 'Add a box, then drag it to where they sign.'); }
      const rm = $('#daRemember'); if (rm) rm.addEventListener('change', () => { doc.remember = rm.checked; });
      const W = who($('#daWho'), typed, locked, () => { names(); save(); }), nameI = $('#daName'); let NB = '';
      const names = () => { const on = new Set(D.everyone(doc.sides).map(q => q.id)), s = typed = cleanSides(W.all(), on); if (nameI && tidy(nameI.value)) { doc.name = tidy(nameI.value); $('h1', pageEl).textContent = doc.name; }
        NB = D.whoBad(s) || (nameI && !tidy(nameI.value) ? 'Add what it\'s called.' : ''); if (D.whoBad(s) || same(s, doc.sides)) return; doc.sides = s; const all = new Set(D.everyone(s).map(q => q.id)); doc.boxes = doc.boxes.filter(b => all.has(b.who)); S.layer(); chips(); options(); };
      if (nameI) nameI.addEventListener('input', names);
      const F = ['sides', 'boxes'].concat(nameI ? ['name'] : [], rm ? ['remember'] : []), only = d => F.reduce((o, k) => Object.assign(o, { [k]: d[k] }), {});
      NOW.kid = X.kid; NOW.moved = m.moved ? null : () => { if (here()) X.again({ moved: true, edit: true }); };
      KEEP().mount({ kind: 'docany', id: X.kid, name: doc.name, path: `doc-signer/${X.pid}/${X.oid}`, srv: only(X.now), slot: '#daSlot', area: '#daPlaces', top: '#daTop', bare: true, at: Object.assign({ sides: '#daWho' }, nameI ? { name: '#daName' } : {}),
        read: () => copy(only(Object.assign({}, doc, { sides: typed }, nameI ? { name: tidy(nameI.value) } : {}))), saved: (_, __, ___, d) => { P.srv = D.asNow(d.doc); }, draw: () => { if (here()) X.again(m); } });

      let sure = false; const send = async (method, b) => {
        const all = ['#daSend', '#daHere'].map(q => $(q)), stop = (t, q) => { all.forEach(x => { x.disabled = false; }); H.atBtn(b, t, 'err'); if (q) { $('#daNames').open = true; const e = $(q); if (e) e.focus(); } };
        names(); if (NB) return stop(NB, '#daWho input'); const need = D.needBox(people(), doc.boxes); if (need.length && !fixed) { T.me = need[0].id; chips(); return stop(`Place a signature box for ${call(need, doc)}.`); }
        const S_ = sd(), mail = method === 'link' && S_.find(p => !EMAIL.test(p.email)); if (mail) return stop(`Add ${D.callOf(mail, doc.sides)}'s email, or sign on this device.`, `#daE${side === 'vendor' ? 1 : 0}${S_.indexOf(mail)}`);
        all.forEach(x => { x.disabled = true; }); H.atBtn(b, method === 'link' ? 'Getting it ready...' : 'Opening...', 'busy'); const bad = await flush(); if (!here()) return; if (bad) return stop(bad);
        let r; if (!R.length) r = await H.call('agent_doc_release', { p_offer: X.oid, p_method: method, p_seen: { name: P.srv.name, sides: P.srv.sides, boxes: P.srv.boxes }, p_again: sure });
        else { let q; try { q = G.nego.presentAny({ doc: P.srv, side, layers, pages: await G.readPages(bytes) }); } catch (e) { return here() && stop(H.why(e, 'Not ready yet.')); } if (q.blocking.length) return stop(q.blocking[0].why); r = await H.call('agent_doc_present', { p_offer: X.oid, p_method: method, p_places: q.change, p_checked: true, p_changes: !!($('#daChanges') || {}).checked, p_again: sure }); }
        if (!here()) return; if (r.error || !r.data) return stop(H.why(r.error, 'Not ready yet.')); if (!r.data.ok) { sure = true; return stop(`${r.data.started} has started signing it. Tap again to start over with this one.`); }
        const g = (await soft(sb.from('offer_signings').select('*').eq('id', r.data.id), []) || [])[0], ps = (await soft(sb.from('offer_signers').select('id,position').eq('signing_id', r.data.id).order('position'), [])) || []; if (!here()) return;
        X.doc = P.srv; if (method === 'link') { try { if (g) await links(X, g); } catch (_) { } return here() && X.again(); }
        if (g && ps.length === 1) { await KEEP().leave(); return here() && turn(X, g, ps[0].id, b); } X.again(); };
      $('#daSend').addEventListener('click', e => send('link', e.currentTarget)); $('#daHere').addEventListener('click', e => send('in_person', e.currentTarget));
    }
    return { check, prepare, flatSale, asItCame, askHTML, askWire, begin, open, keeps };
  };
})();
