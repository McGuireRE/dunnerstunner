// Professionals: the lawyers, agents and recommended trades beside People, on the same picture tiles (Tim, 28 December 2026; 115;
// PROFESSIONALS-PLAN.md). The headings, the order and the search are pros-core.js's (PROS); who they are, how to reach them and every save are the
// database's. This page shows what it says and passes his tap on. Every save shows Undo.
//   const PRU = window.PROSUI(H)
//     .view(side)             people/professionals and its sides: starred, lawyers, trades, agents
//     .entry(kind, id)        someone on a register with no profile here yet; it moves to people/<id> once they have one
//     .switchHTML(on)         People | Professionals, at the top of both pages
//     .only()                 the people who are professionals: a Set of their ids, for the People page (PROS.onPeople). null: a database before 115
//     .row(contact)           one person's row, or null
//     .cardsHTML(row, c)      their part of the person page (c: the person, for what its Contact card says already), and .wire(row, c, redraw)
//     .from(contact)          the list to go back up to from their page, or null for People. .people(): People itself was opened
//     .needs()                Home's "Needs you" lines: a starred lawyer who has moved or left
(function () {
  const P = window.PROS;
  window.PROSUI = function (H) {
    const { $, $$, esc, sb, okId, atBtn, plink } = H;
    const SIDES = [['starred', 'Starred', 'people/professionals'], ['lawyers', 'Lawyers', 'people/professionals/lawyers'], ['trades', 'Trades', 'people/professionals/trades'], ['agents', 'Agents', 'people/professionals/agents']];
    const KIND = { starred: '', lawyers: 'lawyer', trades: 'trade', agents: 'agent' }, REG = { lawyer: 'the Law Society register', agent: 'the REA register' };
    const FEW = 6;   // how many show under a heading before "Show all"
    const V = { d: null, side: 'starred', q: '', only: {}, open: new Set(), arrange: '', pics: null };
    let LAST = '', CARRY = '';   // words he was looking for on People, brought across once
    const say = (n, one, many) => `${n} ${n === 1 ? one : many || one + 's'}`, name = r => r.name || r.business || 'Name not known';
    const nm = t => `<span translate="no">${esc(t)}</span>`, day = d => d ? H.day(d) : '';
    const STAR = '<svg width="20" height="20" viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" aria-hidden="true"><path d="m12 3 2.8 5.8 6.3.9-4.6 4.4 1.1 6.3L12 17.4l-5.6 3 1.1-6.3L2.9 9.7l6.3-.9Z"/></svg>';
    const starHTML = r => !P.canStar(r) || (r.gone && !r.starred) ? '' : `<button class="pros-star" type="button" data-prostar="${esc(r.key)}" aria-pressed="${!!r.starred}" aria-label="${r.starred ? 'Take the star off' : 'Star'} ${esc(name(r))}" title="${r.starred ? 'You recommend them. Tap to take the star off' : 'Star them: someone you recommend'}">${STAR}</button>`;
    const regId = r => r.lawyer_id || r.licensee_id || null, mine = r => okId(r.contact_id) && !r.archived;
    const path = r => mine(r) ? 'people/' + r.contact_id : `people/professionals/${r.kind}/${regId(r)}`;
    const digits = t => String(t || '').replace(/\D/g, '').replace(/^(00)?64(?=\d{7})/, '0'), mobile = t => /^02/.test(digits(t));

    // ── what was done, with Undo: one line over the foot of the page, wherever the tile he tapped has gone. It outlives a redraw, not a new page ──
    let saidT = 0, saidAt = '';
    function said(msg, undo, ms) {
      let b = $('#prosSaid'); if (!b) { b = document.createElement('div'); b.id = 'prosSaid'; b.className = 'pros-said no-print'; b.setAttribute('role', 'status'); document.body.appendChild(b); }
      saidAt = H.at(); clearTimeout(saidT); b.hidden = false; b.innerHTML = `<span>${msg}</span>${undo ? '<button class="btn link" type="button">Undo</button>' : ''}`;
      const go = undo && b.querySelector('button'); if (go) go.addEventListener('click', async () => { clearTimeout(saidT); go.disabled = true; const why = await undo(); if (why === true) said('Undone.'); else if (why) said(esc(why), null, 9000); });   // said again, not written in: he may have gone to another page since
      saidT = setTimeout(quiet, ms || (undo ? 14000 : 5000));
    }
    const quiet = () => { const b = $('#prosSaid'); if (b) b.remove(); };
    // on every change of address: a line about another page goes, unless it is about the profile he was just taken to
    // arriving: another address is opening and the page he is on is still there. It is gone before the next one is drawn (113), so which it was is kept
    let STAY = false; const moved = arriving => { if (arriving) STAY = !!$('#prosPage'); if ($('#prosSaid') && saidAt !== H.at()) quiet(); };

    // ── the calls ──
    async function read() { try { const { data, error } = await sb.rpc('agent_professionals'); return error || !data || !Array.isArray(data.rows) ? { err: error || {} } : data; } catch (e) { return { err: e }; } }
    async function row(cid) { try { let r, s, n = 0; do { s = SAVED; r = await sb.rpc('agent_professional', { p_contact: cid }); } while (!r.error && s !== SAVED && ++n < 4); if (!r.error && r.data) r.data._s = s; return r.error ? null : r.data; } catch (_) { return null; } }   // read again if something was saved meanwhile
    const whyNot = (e, w = 'saved') => H.netErr(e) ? `Not ${w}. Check you have signal, then try again.` : ((e || {}).message || `Not ${w}. Try again.`) + (/[.!?]$/.test((e || {}).message || '.') ? '' : '.');
    // a save. If it fails once its button has gone (the list drawn again, or he is on another page), the line at the foot says so. who: whose it was
    async function call(btn, fn, args, who) { const at = H.at(), s = SAVED, x = await H.leadCall(btn, fn, args); if (x && x.row) x.row._s = s; if (!x && btn && (!btn.isConnected || H.at() !== at)) said(`${who ? nm(who) + ': ' : ''}${esc(whyNot(H.lastErr()))}`); return x; }
    // a call made from the line at the foot, which has no button of its own to speak under: true, or why not
    async function quietly(fn, args) { let r; try { r = await sb.rpc(fn, args); } catch (e) { r = { error: e }; } return !r.error ? true : whyNot(r.error, 'undone'); }
    // before: how they were, as the save gave it. after: what to draw again
    const undoOf = (cid, before, after) => !before ? null : async () => { const ok = await quietly('agent_professional_save', { p_contact: cid, p: { undo: before } }); if (ok === true) { SAVED++; await after(); } return ok; };

    // ── a sheet over the page, for a question ──
    function sheet(title, body, wire) {
      quiet();   // the line at the foot would sit over the sheet's own buttons
      const from = document.activeElement; let shut; const d = document.createElement('div'); d.className = 'tl-sheet'; d.id = 'prosSheet';
      d.innerHTML = `<div class="tl-sheet-in" role="dialog" aria-modal="true" aria-labelledby="prosSheetH"><div class="tl-sheet-top"><h2 id="prosSheetH" tabindex="-1">${title}</h2><button class="btn ghost" type="button" data-prosshut>Close</button></div><div class="tl-sheet-b">${body}</div></div>`;
      const old = $('#prosSheet'); if (old) old.remove(); (H.main() || document.body).appendChild(d);
      const done = new Promise(r => { shut = v => { if (!d.isConnected) return r(v); H.gone(d); d.remove(); if (from && from.isConnected) from.focus({ preventScroll: true }); r(v); }; });
      d.addEventListener('click', e => { if (e.target === d || e.target.closest('[data-prosshut]')) shut(null); });
      d.addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); shut(null); } if (e.key !== 'Tab') return;   // the keyboard stays in it
        const L = $$('button, input, a[href]', d).filter(x => !x.disabled && x.offsetParent), a = document.activeElement; if (e.shiftKey ? a === L[0] || !L.includes(a) : a === L[L.length - 1]) { e.preventDefault(); L[e.shiftKey ? L.length - 1 : 0].focus(); } });
      wire(d, shut); const h = $('#prosSheetH'); if (h) h.focus({ preventScroll: true }); return done;
    }

    // ── a profile of their own, made the first time he stars them, adds a trade or writes something. Asked first who they may already be. Gives the
    //    database's answer, or null when nothing was made ──
    const nameOf = (kind, id) => { const r = id && V.d && V.d.rows.find(x => x.kind === kind && regId(x) === id); return r ? name(r) : ''; };
    async function make(btn, kind, id, p) {
      const at = H.at(), r = await call(btn, 'agent_professional_make', { p_kind: kind, p_register: id, p }, p.name || p.business || nameOf(kind, id)); if (!r) return null;
      if (/^(ask|archived)$/.test(r.state) && (H.at() !== at || !btn.isConnected)) { said('Not saved yet: there is a question about who they are. Tap it again to answer.'); return null; }   // he has moved on: never over another page
      if (r.state === 'archived') return bringBack(r.contact_id, r.name, b => make(b, kind, id, p));
      if (r.state !== 'ask') return r;
      atBtn(btn, ''); const REL = { lead: 'Lead', contact: 'Contact', client: 'Client', customer: 'Customer' };
      return sheet('Same person?', `<p class="small">You may have them already. Nothing is joined until you say.</p><ul class="needs" id="prosMaybe">${(r.maybe || []).filter(m => okId(m.id)).map(m => `<li data-maybe="${esc(m.id)}"><div class="what"><strong translate="no">${esc(m.name || 'Name not known')}</strong><span class="small">${esc(m.why)}${m.business && m.business !== m.name ? ', ' + nm(m.business) : ''}. ${m.archived ? 'You archived them' : REL[m.relationship] || 'Contact'}</span></div><span class="needbtns"><button class="btn ghost" type="button" data-yes>${m.archived ? 'Bring them back' : 'Yes, them'}</button></span></li>`).join('')}</ul>
        <div class="toolbar"><button class="btn primary" type="button" id="prosFresh">No, somebody else</button></div>`, (d, shut) => {
        $$('[data-yes]', d).forEach(b => b.addEventListener('click', async () => { const m = r.maybe.find(x => x.id === b.closest('li').dataset.maybe); if (m.archived && !await call(b, 'agent_person_restore', { p_contact: m.id })) return; m.archived = false;
          const x = await make(b, kind, id, Object.assign({}, p, { contact: m.id })); if (x) shut(x); }));
        const f = $('#prosFresh', d); f.addEventListener('click', async () => { const x = await make(f, kind, id, Object.assign({}, p, { fresh: true })); if (x) shut(x); }); });
    }
    const bringBack = (cid, who, then) => sheet('Bring them back?', `<p>You archived ${nm(who || 'this person')}. Their profile comes back as it was, and this is added to it.</p><div class="toolbar"><button class="btn primary" type="button" id="prosBack">Bring them back</button></div>`, (d, shut) => {
      const b = $('#prosBack', d); b.addEventListener('click', async () => { if (!await call(b, 'agent_person_restore', { p_contact: cid })) return; const x = await then(b); if (x) shut(x); }); });

    // the star, from a tile or a profile. after(answer): draw it
    // more: words typed beside it that would go with the page
    async function star(btn, r, after, more) {
      const on = !r.starred; if (btn.disabled) return;
      const x = mine(r) ? await call(btn, 'agent_professional_save', { p_contact: r.contact_id, p: { starred: on } }, name(r)) : await make(btn, r.kind, regId(r), Object.assign({ starred: true }, more && more())); if (!x) return;
      const cid = mine(r) ? r.contact_id : x.contact_id, back = async () => after({ row: await row(cid), contact_id: cid });
      // someone new here keeps the profile it made them: Undo takes only the star off
      const undo = x.before ? undoOf(cid, x.before, back) : async () => { const ok = await quietly('agent_professional_save', { p_contact: cid, p: { starred: false } }); if (ok === true) { SAVED++; await back(); } return ok; };
      await after(Object.assign({ contact_id: cid }, x)); said(on ? `${nm(name(r))} is starred. They come first now.` : `The star is off ${nm(name(r))}.`, undo);
    }

    // ── the pages' top ──
    const switchHTML = on => `<nav class="pros-seg" aria-label="People or professionals">${[['people', 'People', 'people'], ['pros', 'Professionals', 'people/professionals']].map(([k, t, to]) => plink(to, t, k === on ? 'on' : '')).join('')}</nav>`;
    // plink has no room for aria-current
    const mark = root => $$('.pros-seg a.on', root).forEach(a => a.setAttribute('aria-current', 'page'));
    const here = () => !!$('#prosPage') && /^people\/professionals(?:$|\/(?:lawyers|trades|agents)$)/.test(H.at());

    // ── the tiles ──
    const badge = r => r.no_contact ? 'Do not contact' : r.moved ? (r.moved.gone ? 'Off the register' : 'Moved firm') : r.gone ? 'Off the register' : r.archived ? 'Archived' : r.own ? 'Your agency' : '';
    const picOf = r => { const D = V.pics; if (!D || !mine(r)) return null; return (D.circles && D.circles.people.get(r.contact_id)) || H.cardPic(D.by.get(r.contact_id)); };
    const face = r => { const d = picOf(r); return d ? H.picHTML(d, '') : `<span class="lt-ini" aria-hidden="true">${esc(H.initials(name(r)))}</span>`; };
    const does = r => P.heads(r).filter(h => h !== P.NONE).join(', ');
    function tile(r, star_) {
      const b = badge(r), l1 = r.kind === 'agent' ? [r.agency, r.office].filter(Boolean).join(', ') : r.business === r.name ? '' : r.business, l2 = V.side === 'starred' ? does(r) : r.starred ? r.why : '';
      return `<li class="lt pros-t" data-pros="${esc(r.key)}"><div class="lt-pic">${face(r)}${b ? `<span class="lt-kind">${b}</span>` : ''}</div>
        <div class="lt-t">${plink(path(r), `<strong translate="no">${mine(r) ? H.dncTag(r.contact_id) : ''}${esc(name(r))}</strong>`, 'lt-go')}${l1 ? `<span class="lt-l" translate="no">${esc(l1)}</span>` : ''}${l2 ? `<span class="lt-by pros-by">${esc(l2)}</span>` : ''}</div>${star_ === false ? '' : starHTML(r)}</li>`;
    }
    // putting the starred in order: no links to press by mistake, the drag of the photo grids, and arrows for anyone who can't drag
    const ordTile = (r, i, n) => `<li class="lt pros-t pros-ord" data-ord="${esc(r.key)}"><div class="lt-pic">${face(r)}<span class="lt-kind ord-n">${i + 1}</span></div><div class="lt-t"><strong translate="no">${esc(name(r))}</strong>
      <span class="pros-mv"><button class="btn ghost" type="button" data-mv="-1"${i ? '' : ' disabled'} aria-label="Move ${esc(name(r))} earlier">‹</button><button class="btn ghost" type="button" data-mv="1"${i < n - 1 ? '' : ' disabled'} aria-label="Move ${esc(name(r))} later">›</button></span></div></li>`;

    function groupHTML(g, kind) {
      const k = V.side + '|' + P.fold(g.head), first = g.rows.filter(P.starred).length, cut = Math.max(FEW, first), all = V.open.has(k) || g.rows.length <= cut + 1, L = all ? g.rows : g.rows.slice(0, cut), ord = V.arrange === kind && V.side === 'starred';
      const tool = V.side === 'starred' && g.rows.length > 1 && !V.q.trim() ? `<button class="chip lt-chip pros-arr" type="button" data-arrange="${kind}">${ord ? 'Done' : 'Put in order'}</button>`
        : V.side === 'trades' && g.head !== P.NONE ? window.ADDER.icon('pen', `data-rename="${esc(g.head)}"`, 'Rename', 'Rename ' + g.head) : '';
      return `<section class="pros-g" data-head="${esc(g.head)}"><div class="pros-gh"><h2>${esc(g.head)}</h2><span class="small">${g.rows.length}</span>${tool}</div>${ord ? '<p class="small">Press and hold a picture, then drag it. Or use the arrows.</p>' : ''}
        <ul class="lt-grid"${ord ? ` id="prosOrd" data-kind="${kind}"` : ''}>${ord ? L.map((r, i) => ordTile(r, i, L.length)).join('') : L.map(r => tile(r)).join('')}</ul>${all ? '' : `<button class="btn ghost pros-all" type="button" data-all="${esc(k)}">Show all ${g.rows.length}</button>`}</section>`;
    }
    const ideasOf = r => (r.ideas || []).filter(i => okId(i.id));
    const ideaHTML = (r, i, who) => `<li data-idea="${esc(i.id)}"><div class="what"><strong>${who ? nm(name(r)) : esc(i.area)}</strong><span class="small">${who ? `${esc(i.area)}${r.business ? ', ' + nm(r.business) : ''}. ` : ''}${/^https:\/\//.test(i.page || '') ? `<a href="${esc(i.page)}" target="_blank" rel="noopener noreferrer">Their firm's website</a>` : 'Their firm\'s website'}, read ${esc(day(i.read_on))}</span></div><span class="needbtns"><button class="btn ghost" type="button" data-ideayes="${esc(i.id)}" aria-label="Yes, ${esc(name(r))}: ${esc(i.area)}">Yes</button><button class="btn ghost" type="button" data-ideano="${esc(i.id)}" aria-label="No, not ${esc(name(r))}: ${esc(i.area)}">No</button></span></li>`;

    function draw() {
      const out = $('#prosOut'), D = V.d; if (!out || !D) return; const kind = KIND[V.side], q = V.q.trim(), rows = q ? D.rows.filter(r => P.finds(q, r)) : D.rows;
      const G = kind ? P.groups(rows, kind) : P.starGroups(rows), only = V.only[kind] && G.some(g => P.fold(g.head) === V.only[kind]) ? V.only[kind] : '', shown = only ? G.filter(g => P.fold(g.head) === only) : G;
      $('#prosTop').innerHTML = kind && G.length > 1 ? `<div class="lt-scroll" role="group" aria-label="${kind === 'agent' ? 'Agency' : kind === 'lawyer' ? 'Speciality' : 'Trade'}">${[['', 'All', null]].concat(G.map(g => [P.fold(g.head), g.head, g.rows.length])).map(([k, t, n]) => `<button class="chip lt-chip" type="button" data-only="${esc(k)}" aria-pressed="${k === only}">${esc(t)}${n == null ? '' : ` <span class="small">${n}</span>`}</button>`).join('')}</div>` : '';
      // the specialities waiting for his tick, at the top of Lawyers, a few at a time
      const wait = kind === 'lawyer' && !q ? D.rows.filter(r => r.kind === 'lawyer').flatMap(r => ideasOf(r).map(i => [r, i])) : [], ib = $('#prosIdeas'), was = ib.querySelector('details'), open = was && was.open;
      ib.innerHTML = wait.length ? `<details class="card tight" id="prosCheck"${open ? ' open' : ''}><summary>Specialities to check <span class="small">${wait.length}</span></summary><p class="small">Read from their firms' own websites. Nothing counts until you say yes.</p><ul class="needs">${wait.slice(0, 10).map(([r, i]) => ideaHTML(r, i, true)).join('')}</ul>${wait.length > 10 ? `<p class="small">The next ones come up as you go.</p>` : ''}</details>` : '';
      const n = new Set(shown.flatMap(g => g.rows.map(r => r.key))).size, WORD = { starred: ['person you recommend', 'people you recommend'], lawyers: ['lawyer'], trades: ['trade'], agents: ['agent'] }[V.side];
      // looked for on this side and not found: say where they are
      const else_ = !q ? [] : SIDES.slice(1).filter(s => s[0] !== V.side).map(s => [s, D.rows.filter(r => r.kind === KIND[s[0]] && P.finds(q, r)).length]).filter(x => x[1]);
      $('#prosN').innerHTML = q ? `${n ? `${say(n, 'match', 'matches')}.` : 'No one matches here.'}${else_.length ? ' ' + else_.map(([s, c]) => plink(s[2], `${c} under ${s[1]}`)).join(', ') + '.' : ''}` : '';
      const noOne = { starred: 'No one starred yet. Tap the star on a lawyer or a trade, and they show here first.', lawyers: 'No lawyers on the list yet.', trades: 'No trades yet. Tap the + at the top to add your first builder, painter or designer.', agents: 'No agents on the list yet.' }[V.side];
      out.innerHTML = shown.length ? shown.map(g => groupHTML(g, kind || (g.head === 'Lawyers' ? 'lawyer' : 'trade'))).join('') : q ? '' : `<div class="card tight"><p class="small" id="prosNone" style="margin:0">${noOne}</p></div>`;
      // on his list with nobody under them yet: one tap opens the form with it ticked
      const bare = V.side !== 'trades' || q || only ? [] : P.cats(D.trades, D.rows).flatMap(g => g.items).filter(i => i.on && !i.n);
      if (bare.length) out.insertAdjacentHTML('beforeend', `<section class="card tight" id="prosBare"><h2>No one yet</h2><p class="small">Tap one to add the first person.</p><div class="chip-row">${bare.map(i => `<button class="chip lt-chip" type="button" data-catfor="${esc(i.t)}" aria-label="Add someone under ${esc(i.t)}">${esc(i.t)}</button>`).join('')}</div></section>`);
      const rd = D.read || {}, all = D.rows.filter(r => r.kind === kind), reach = all.filter(r => r.phone || r.email).length;
      $('#prosFoot').innerHTML = kind === 'lawyer' && rd.lawyers ? `${say(all.length, WORD[0])}, from ${REG.lawyer}, read ${esc(day(rd.lawyers))}. ${plink('directory', 'See the register\'s list')}`
        : kind === 'agent' && rd.agents ? `${say(all.length, WORD[0])}, from ${REG.agent}, read ${esc(day(rd.agents))}. ${reach ? `${reach} ${reach === 1 ? 'has' : 'have'} a phone or email here, from their agency's own website or from you.` : 'No phone numbers or emails yet: the register has none.'} ${plink('directory/agents', 'See the register\'s list')}` : '';
      wireOut(); H.thumbs();
    }
    function wireOut() {
      const ul = $('#prosOrd'); if (!ul) return; const kind = ul.dataset.kind;
      window.DRAGORD.attach(ul, { item: '[data-ord]', onPreview: els => els.forEach((e, i) => { const n = e.querySelector('.ord-n'); if (n) n.textContent = i + 1; }), onOrder: ids => place(kind, ids) });
    }
    // one save at a time, always of the order as it is by then; if one doesn't save, back to the last that did
    const ORD = {};
    async function place(kind, ids, how) {
      quiet(); const D = V.d, O = ORD[kind] ||= { busy: false }, now = P.reorder(V.d.rows, kind, ids), cids = L => L.map(k => ((V.d || D).rows.find(r => r.key === k) || {}).contact_id).filter(okId);
      const set = L => { SAVED++; lay(kind, L); }, show = L => { set(L); if (here()) draw(); }; if (!O.busy) O.first = O.sure = P.reorder(V.d.rows, kind, []);
      set(now); draw(); const f = how && $(`[data-ord="${CSS.escape(how.key)}"] [data-mv="${how.by}"]`), g = f && f.disabled ? f.parentNode.querySelector('button:not([disabled])') : f; if (g) g.focus({ preventScroll: true });
      O.want = now; if (O.busy) return; O.busy = true; let ok = true;
      try { while (ok === true && O.want !== O.sure) { const L = O.want; ok = await soon(quietly('agent_professional_order', { p_contacts: cids(L) })); if (ok === true) O.sure = L; } } finally { O.busy = false; }
      const was = O.first, last = O.sure; if (ok === LATE) { show(last); said(NOANS); return void again(); } if (ok !== true) { show(last); return said(esc(String(ok).replace('undone', 'saved'))); }
      SAVED++; said('Order saved.', async () => { const back = await quietly('agent_professional_order', { p_contacts: cids(was) }); if (back === true) show(was); return back; });
    }
    // one row as the database has it now, in place of what the page had
    function put(x) { SAVED++; const D = V.d; if (!D) return; const cid = x.contact_id || (x.row || {}).contact_id, i = D.rows.findIndex(r => (x.row && r.key === x.row.key) || (cid && r.contact_id === cid)); if (x.row) { if (i < 0) D.rows.push(x.row); else D.rows[i] = x.row; } else if (i >= 0) D.rows.splice(i, 1); }
    // the whole list, read again if something was saved while it was on its way. take: an older reading never replaces a newer one
    let SAVED = 0, READS = 0, TOOK = 0;
    async function fresh() { let d, s, me, n = 0; do { s = SAVED; me = ++READS; d = await read(); } while (!d.err && s !== SAVED && ++n < 4); d.seq = me; d.saw = s; (d.rows || []).forEach(r => { r._s = s; }); return d; }
    // an order still on its way is laid over it again
    const lay = (kind, L) => V.d && L.forEach((k, i) => { const r = V.d.rows.find(x => x.key === k); if (r) r.position = i + 1; });
    const take = d => { if (d.err || d.seq < TOOK) return; TOOK = d.seq; V.d = d; Object.keys(ORD).forEach(k => { if (ORD[k].busy) lay(k, ORD[k].want); }); };
    async function again() { SAVED++; const d = await fresh(); take(d); if (!d.err && here()) draw(); }
    async function pics() {
      const ids = [...new Set((V.d ? V.d.rows : []).filter(mine).map(r => r.contact_id))]; if (!ids.length) { V.pics = { by: new Map(), circles: null }; return; }
      const [by, circles] = await Promise.all([H.picsLoad(ids, 'contact_id'), H.circles()]); V.pics = { by, circles }; if (!here()) return;
      calm();
    }
    // drawn again under him (the pictures came in, or a save from another page landed): the same button by its place is the one he was on
    function calm() { const F = () => $$('#prosOut a, #prosOut button'), i = F().indexOf(document.activeElement); draw(); if (i >= 0 && F()[i]) F()[i].focus({ preventScroll: true }); }

    // ── adding a trade ──
    let KEY = '', FOR = '';   // the page's own mark on exactly these words, so a tap sent twice never makes two, and changed words are never taken for the first ones
    const tradeList = () => { const X = (V.d && V.d.trades) || [], off = new Set(X.filter(t => t.hidden).map(t => P.fold(t.item))), seen = new Set();
      return P.TRADES.filter(t => !off.has(P.fold(t))).concat(X.filter(t => !t.hidden).map(t => t.item), ((V.d && V.d.rows) || []).flatMap(r => r.trades || [])).filter(t => P.fold(t) && !seen.has(P.fold(t)) && seen.add(P.fold(t))); };
    const pickHTML = (list, on, attr) => list.map(t => `<label class="chip"><input type="checkbox" ${attr}="${esc(t)}"${on.some(x => P.fold(x) === P.fold(t)) ? ' checked' : ''}>${esc(t)}</label>`).join('');
    const addHTML = () => `<details class="card tight add-src" id="prosAdd"><summary>Add someone you recommend</summary>
      <p class="small">A builder, painter, designer or anyone else. Lawyers and agents are on their lists already: find them there.</p>
      <label class="f" for="paName">Name</label><input type="text" id="paName" maxlength="200" autocomplete="off" autocapitalize="words">
      <label class="f" for="paBiz">Business <span class="opt">(either one will do)</span></label><input type="text" id="paBiz" maxlength="200" autocomplete="off" autocapitalize="words">
      <fieldset class="pros-pick"><legend class="f">What they do</legend><div class="chip-row" id="paTrades"></div><label class="f" for="paOther">Something else <span class="opt">(one or two words)</span></label><input type="text" id="paOther" maxlength="80" autocomplete="off" placeholder="Plumbers"></fieldset>
      <div class="row2 stack"><div><label class="f" for="paPhone">Phone</label><input type="tel" id="paPhone" maxlength="60" autocomplete="off"></div><div><label class="f" for="paEmail">Email</label><input type="email" id="paEmail" maxlength="254" autocomplete="off"></div></div>
      <label class="f" for="paWeb">Website</label><input type="text" id="paWeb" inputmode="url" maxlength="300" autocomplete="off" autocapitalize="none">
      <label class="f" for="paWhy">Why you recommend them <span class="opt">(your own line)</span></label><textarea id="paWhy" rows="2" maxlength="300"></textarea>
      <div class="chip-row"><label class="chip"><input type="checkbox" id="paStar" checked>Star them</label></div>
      <div class="toolbar"><button class="btn primary" type="button" id="paSave">Add</button></div></details>`;
    // the form's own chips, drawn again with what he has ticked kept. more: ticked as well
    const fillPick = more => { const box = $('#prosAdd'); if (box) $('#paTrades').innerHTML = pickHTML(tradeList(), $$('[data-pt]:checked', box).map(x => x.dataset.pt).concat(more || []), 'data-pt'); };
    let CATFOR = '';   // the one ticked for him by a tap under No one yet: the next tap there is instead of it, never as well. One he ticks himself stays
    const pickFor = t => { const was = CATFOR && $$('#prosAdd [data-pt]:checked').find(x => P.fold(x.dataset.pt) === P.fold(CATFOR)); if (was) was.checked = false; fillPick([t]); CATFOR = t; };
    function wireAdd() {
      const box = $('#prosAdd'), b = $('#paSave'); if (!box) return; const fill = () => fillPick();
      CATFOR = ''; $('#paTrades').addEventListener('change', () => { CATFOR = ''; }); fill(); box.addEventListener('toggle', () => { if (box.open) fill(); });
      b.addEventListener('click', async () => {
        const v = id => $('#' + id).value.replace(/\s+/g, ' ').trim(), trades = $$('[data-pt]:checked', box).map(x => x.dataset.pt).concat(v('paOther') || []);
        if (!v('paName') && !v('paBiz')) { atBtn(b, 'Add their name, or their business.', 'err'); return $('#paName').focus(); }
        if (!trades.length) return atBtn(b, 'Choose what they do.', 'err');
        const form = () => { const p = { trades: $$('[data-pt]:checked', box).map(x => x.dataset.pt).concat(v('paOther') || []), starred: $('#paStar').checked }; [['name', 'paName'], ['business', 'paBiz'], ['phone', 'paPhone'], ['email', 'paEmail'], ['website', 'paWeb'], ['why', 'paWhy']].forEach(([k, id]) => { if (v(id)) p[k] = v(id); }); return p; };
        const p = form(), words = JSON.stringify(p); if (!KEY || FOR !== words) { FOR = words; KEY = 'pros-' + (window.crypto && crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36) + Math.random().toString(36).slice(2, 12)); } p.key = KEY;
        const x = await make(b, 'trade', null, p); if (!x) return; KEY = ''; const more = box.isConnected && JSON.stringify(form()) !== words, had = x.before && x.before.now && Object.keys(x.before.now).some(k => JSON.stringify(x.before[k]) !== JSON.stringify(x.before.now[k])); const who = name(x.row || { name: p.name || p.business });
        if (!more) H.gone(box); await again();   // the list, with a trade of his own on it
        const note = `${nm(who)} is ${x.state !== 'there' ? 'added' : had ? 'here already, and updated' : 'on your list'}. ${plink('people/' + x.contact_id, 'Open their page')}`, undo = had ? undoOf(x.contact_id, x.before, again) : null;
        if (!here() || !box.isConnected) return said(note, undo); if (more) { atBtn(b, 'Added as it was when you tapped. What you have typed since is still here, not saved.', 'ok'); return said(note, undo); }
        $$('input[type="text"], input[type="tel"], input[type="email"], textarea', box).forEach(i => { i.value = ''; }); $$('[data-pt]', box).forEach(i => { i.checked = false; }); $('#paStar').checked = true; CATFOR = ''; atBtn(b, ''); box.open = false;
        V.only.trade = ''; if (V.side !== 'trades' && !(p.starred && V.side === 'starred')) await H.go('people/professionals/trades');
        said(note, undo);
      });
    }
    // ── his categories: ready-made ones a tap puts on his list or takes off, and his own words. Kept in tap_list_extras, list 'trades' (031 and 101's chips) ──
    async function catSet(b, t, on) {
      const f = P.fold(t), std = P.TRADES.find(x => P.fold(x) === f), had = V.d.trades.find(x => P.fold(x.item) === f), hid = !!(had && had.hidden);
      const p = std && (!on || hid) ? call(b, 'agent_tap_hide', { p_list: 'trades', p_item: std, p_on: !on }, t) : call(b, 'agent_tap_extra', { p_list: 'trades', p_item: had ? had.item : t, p_on: on }, t);
      const lay_ = x => { SAVED++; V.d.trades = V.d.trades.filter(e => P.fold(e.item) !== f).concat(on ? (std ? [] : { item: x.item || t, hidden: false }) : std ? { item: std, hidden: true } : []); atBtn(b, ''); fillPick(); if (here()) draw(); };
      const x = await soon(p);
      if (x === LATE) { b.disabled = false; if (b.isConnected) atBtn(b, NOANS, 'err'); else said(NOANS); p.then(y => { if (!y) return; lay_(y); if (b.dataset.cat) b.setAttribute('aria-pressed', String(on)); }); return false; }   // it may still land
      if (!x) return false; lay_(x); return true;
    }
    function categories() {
      if (!V.d) return said('Still loading. Try again in a moment.');
      const chip = i => `<button class="chip lt-chip" type="button" data-cat="${esc(i.t)}" aria-pressed="${i.on}">${esc(i.t)}${i.n ? ` <span class="small">${i.n}</span>` : ''}</button>`;
      return sheet('Categories', `<p class="small">Tap one to put it on your list, and tap it again to take it off.</p>
        <label class="f" for="pcNew">One of your own</label><div class="pros-own"><input type="text" id="pcNew" maxlength="80" autocomplete="off" placeholder="Pool builders"><button class="btn primary" type="button" id="pcAdd">Add</button></div>
        ${P.cats(V.d.trades, V.d.rows).reverse().map(g => `<section class="pros-cats" data-cats="${esc(g.head)}"${g.items.length ? '' : ' hidden'}><h3>${esc(g.head)}</h3><div class="chip-row">${g.items.map(chip).join('')}</div></section>`).join('')}`, d => {
        const b = $('#pcAdd', d), i = $('#pcNew', d), has = t => $$('[data-cat]', d).find(x => P.fold(x.dataset.cat) === P.fold(t)), under = t => V.d.rows.filter(r => (r.trades || []).some(x => P.fold(x) === P.fold(t))).length;
        d.addEventListener('click', async e => { const c = e.target.closest('[data-cat]'); if (!c || c.disabled) return; const on = c.getAttribute('aria-pressed') !== 'true', n = under(c.dataset.cat);
          if (!on && n) return atBtn(c, `${c.dataset.cat} stays: ${say(n, 'person is', 'people are')} under it.`, 'err');
          if (await catSet(c, c.dataset.cat, on)) { c.setAttribute('aria-pressed', String(on)); if (document.activeElement === document.body && c.isConnected) c.focus({ preventScroll: true }); } });
        i.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); b.click(); } });
        b.addEventListener('click', async () => { const t = i.value.replace(/\s+/g, ' ').trim(), c = has(t); if (!P.fold(t)) return atBtn(b, 'Type what they do.', 'err'); if (c && c.getAttribute('aria-pressed') === 'true') return atBtn(b, `${c.dataset.cat} is on your list already.`, 'ok');
          const w = c ? c.dataset.cat : t; if (!await catSet(b, w, true)) return; if (!d.isConnected) return said(`${esc(w)} is on your list.`);
          if (c) c.setAttribute('aria-pressed', 'true'); else { const s = $('[data-cats="Your own"]', d); s.hidden = false; s.querySelector('.chip-row').insertAdjacentHTML('beforeend', chip({ t: w, on: true, n: 0 })); }
          if (i.value.replace(/\s+/g, ' ').trim() === t) i.value = ''; atBtn(b, `${w} is on your list.`, 'ok'); i.focus({ preventScroll: true }); }); });
    }
    function rename(head) {
      return sheet('Rename a trade', `<div data-kpid="rename:${esc(P.fold(head))}" data-kpfor="${esc(head)}: its new name"><label class="f" for="prNew">New name for ${esc(head)}</label><input type="text" id="prNew" maxlength="80" value="${esc(head)}" autocomplete="off"></div><p class="small">Changes it for everyone under it.</p><div class="toolbar"><button class="btn primary" type="button" id="prSave">Save</button></div>`, (d, shut) => {
        const b = $('#prSave', d), i = $('#prNew', d); i.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); b.click(); } });
        b.addEventListener('click', async () => { const to = i.value.replace(/\s+/g, ' ').trim(); if (!to) return atBtn(b, 'Type its new name.', 'err'); if (to === head) return shut(null);
          const x = await call(b, 'agent_trade_rename', { p_from: head, p_to: to });
          if (!x) { const o = P.cats(V.d.trades, V.d.rows).flatMap(g => g.items).find(q => P.fold(q.t) === P.fold(to)); if (/^You already have/.test((H.lastErr() || {}).message || '') && !(o && o.on)) atBtn(b, `Someone you archived is still under ${to}. Choose another name.`, 'err'); return; }
          shut(x); V.only.trade = ''; await again();
          said(`${esc(head)} is ${esc(to)} now.`, async () => { const ok = await quietly('agent_trade_rename', { p_from: to, p_to: head }); if (ok === true) await again(); return ok; }); }); });
    }
    // ── chips, tapped as fast as he likes. One run at a time for each person's list, kept here and not on the page, because the page is drawn again
    //    part way: every tap shows at once and changes the one list, saves go one after another, and the page is drawn when nothing is left to save.
    //    Its Undo is a run too, so a chip tapped beside it is never saved with the old list.
    //    o: { now(): the list on the page, keep(list): the list as saved, draw(list), send(btn, list): its answer or null, redraw, still(), who } ──
    const RUNS = new Map(), KEPT = new Map(), DRAWN = new Map(), LATE = 'late';   // KEPT: each list as last saved, for a page whose own reading of it is older. DRAWN: each list's latest page
    // an answer that never comes holds nothing up for good
    const soon = p => Promise.race([p, new Promise(r => setTimeout(r, 15000, LATE))]), NOANS = 'No answer came back, so it may not be saved. Check you have signal, then look again.';
    const same = (a, b) => a.length === b.length && a.every(x => b.some(y => P.fold(x) === P.fold(y))), inn = (L, t) => L.some(x => P.fold(x) === P.fold(t));
    // before a person's part is drawn: a list saved after this row was read goes over it
    function laid(r) { [['t:' + r.contact_id, 'trades'], ['a:' + r.lawyer_id, 'areas']].forEach(([key, f]) => { const K = RUNS.get(key), k = KEPT.get(key); if (K) r[f] = K.sure; else if (k && r._s < k.seq) r[f] = k.list; }); return r; }
    function chips(key, o) {
      DRAWN.set(key, o); const was = RUNS.get(key); if (was) { was.o = o; o.keep(was.sure); o.draw(was.cur); }   // drawn again, or come back to, part way
      // change(run): what he tapped. Answers true or why not to an Undo, and nothing to a tap: the run says how it went itself
      const run = async (b, change, undoing) => {
        let K = RUNS.get(key); if (!K) { quiet(); const d = DRAWN.get(key), L = d.now(); RUNS.set(key, K = { o: d, base: L, sure: L, cur: L, jobs: [], ideas: new Map(), undrawn: false, no: '', miss: [] }); }   // the latest page, not the one an Undo was offered on
        K.silent = !!undoing; change(K); K.b = b; K.o.draw(K.cur); if (K.busy) return null; K.busy = true;
        const saved = () => { SAVED++; KEPT.set(key, { list: K.sure, seq: SAVED }); K.undrawn = true; K.o.keep(K.sure); }; let late = false;
        try {
          for (;;) {
            if (K.jobs.length) { const j = K.jobs.shift(), x = await soon(j(K)); if ((late = x === LATE)) break; if (x) { K.miss = K.miss.filter(m => m.id !== j.id); saved(); } else { K.no = whyNot(H.lastErr()); K.miss.push(Object.assign(() => true, { id: j.id })); } continue; }
            if (K.cur !== K.sure && same(K.cur, K.sure)) K.cur = K.sure;
            if (K.cur !== K.sure) {
              const want = K.cur, typed = K.typed, p = K.o.send(K.b, want); if (K.b) K.b.disabled = false; const x = await soon(p);   // the same chip can be tapped again meanwhile
              if ((late = x === LATE)) break; if (x) { K.sure = want; K.wrote = true; if (K.typed === typed) K.typed = null; saved(); } else { K.no = whyNot(H.lastErr()); const plus = want.filter(a => !inn(K.sure, a)), less = K.sure.filter(a => !inn(want, a)); K.miss.push(() => plus.some(a => !inn(K.sure, a)) || less.some(a => inn(K.sure, a))); K.cur = K.sure; K.o.draw(K.cur); } continue;
            }
            if (!K.undrawn) break; K.undrawn = false; await soon(K.o.redraw()); if (K.cur === K.sure && !K.jobs.length && !K.undrawn) break;
          }
        } finally { RUNS.delete(key); }
        const by = K.o.still() ? '' : nm(K.o.who) + ': '; if (late) { KEPT.delete(key); SAVED++; K.no = NOANS; if (K.b) atBtn(K.b, ''); K.o.draw(K.sure); K.o.redraw(); if (!K.silent) said(by + NOANS); }   // said first: the page then shows what is saved, once that can be read
        else if (!K.miss.some(m => m())) K.no = '';   // it failed, and was saved after all
        const t = K.typed && K.no && K.o.still() && $('#' + K.typed[0]); if (t && !t.value) t.value = K.typed[1];   // a word he typed that didn't save goes back in its box
        if (K.silent) return K.no ? K.no.replace('Not saved', 'Not undone') : true; if (late || !(K.wrote || K.ideas.size)) return null;   // nothing saved: the button has said why
        said(K.no ? `${by}One change isn't saved. ${esc(K.no)}` : by + (K.wrote ? 'Saved.' : [...K.ideas.values()].some(x => x) ? 'Added to their specialities.' : 'Left off.'),
          () => run(null, U => { K.ideas.forEach((_, id) => U.jobs.push(ideaJob(null, id, null, K.o.who))); U.sure = K.sure; U.cur = U.base = K.base; }, true));
        return null;
      };
      return { cur: () => (RUNS.get(key) || { cur: o.now() }).cur, tap: (b, L, typed) => { if (typed) { const e = $('#' + typed[0]); if (e) e.value = ''; } return run(b, K => { K.cur = L; K.typed = typed || K.typed; }); }, job: (b, f) => run(b, K => { K.jobs.push(f); }) };
    }
    // one suggestion answered: Yes, No, or neither again (Undo). What that did to the saved list is done to the list on screen too
    const ideaJob = (b, id, yes, who) => Object.assign(async K => { const x = await call(b, 'agent_area_idea', { p_id: id, p_yes: yes }, who); if (!x) return false; if (yes === null) K.ideas.delete(id); else K.ideas.set(id, yes);
      const L = ((x.v || {}).areas) || K.sure, plus = L.filter(a => !inn(K.sure, a)), less = K.sure.filter(a => !inn(L, a)); K.sure = L; K.cur = K.cur.filter(a => !inn(less, a)).concat(plus.filter(a => !inn(K.cur, a))); return true; }, { id });
    // a lawyer's specialities, from their page or from the ideas over the list: the same run
    const areas = (r, o) => chips('a:' + r.lawyer_id, Object.assign({ now: () => r.areas || [], keep: L => { r.areas = L; }, who: name(r), send: (b, L) => call(b, 'agent_directory_correct', { p_kind: 'lawyer', p_id: r.lawyer_id, p_field: 'areas', p_value: L }, name(r)) }, o));
    // Yes or No to a speciality read from a firm's website, in turn with the chips: a Yes adds to the list the next chip is saved with
    const idea = (b, r, A) => { b.disabled = true; return A.job(b, ideaJob(b, b.dataset.ideayes || b.dataset.ideano, !!b.dataset.ideayes, name(r))); };

    async function view(side) {
      const stay = STAY || !!$('#prosPage'); STAY = false; H.header('People', '', 0); H.actions(false); moved(); if (!stay || CARRY) V.q = CARRY; CARRY = ''; V.side = SIDES.some(s => s[0] === side) ? side : 'starred'; V.arrange = ''; LAST = V.side;
      const words = { starred: 'Name, business or speciality', lawyers: 'Name, firm or speciality', trades: 'Name, business or trade', agents: 'Name, agency or office' }[V.side];
      H.main().innerHTML = `<div class="view-pad" id="prosPage"><span class="agent-flag af-plain">Only you see this</span>
        <div class="add-head"><h1>People ${H.qm('The lawyers, agents and trades you know or recommend. Star the ones you recommend, and they come first under every heading. A tile opens their page, where you can add a photo, a header, notes and why you recommend them. Agents can\'t be starred: a competing agent isn\'t a recommendation.')}</h1>${window.ADDER.btn([['Someone you recommend', '#prosAdd', '#paName'], V.side === 'trades' && ['A category', '#prosCat']])}</div><button type="button" id="prosCat" hidden>Categories</button>${H.dncMiss()}
        ${switchHTML('pros')}<nav class="pros-seg pros-sides" aria-label="Which professionals">${SIDES.map(([k, t, to]) => plink(to, t, k === V.side ? 'on' : '')).join('')}</nav>
        ${addHTML()}<div class="lt-find no-print"><input type="search" id="prosQ" data-nodirty autocomplete="off" enterkeyhint="search" placeholder="${words}" aria-label="${words}" value="${esc(V.q)}"></div>
        <div id="prosTop"></div><p class="small pros-n" id="prosN" role="status"></p><div id="prosIdeas"></div><div id="prosOut"><div class="loading">Loading...</div></div><p class="small" id="prosFoot"></p></div>`;
      const page = $('#prosPage'); mark(page); wireAdd(); if (V.d) draw(); if (!stay) H.top();
      $('#prosQ').addEventListener('input', e => { V.q = e.target.value; V.arrange = ''; if (V.d) draw(); });
      page.addEventListener('click', e => { const t = s => e.target.closest(s), find = k => V.d.rows.find(r => r.key === k); let b;
        if ((b = t('[data-prostar]'))) return star(b, find(b.dataset.prostar), async x => { const k = b.dataset.prostar, head = (b.closest('[data-head]') || { dataset: {} }).dataset.head; put(x); if (here()) { draw(); if (!mine(find(k) || {})) return; } if (x.state === 'made') pics(); const n = here() && [...$$('[data-prostar]')].filter(y => y.dataset.prostar === k); if (n && n.length) (n.find(y => y.closest('[data-head]').dataset.head === head) || n[0]).focus({ preventScroll: true }); });
        if ((b = t('[data-only]'))) { const kind = KIND[V.side]; V.only[kind] = V.only[kind] === b.dataset.only ? '' : b.dataset.only; draw(); const c = $(`[data-only="${CSS.escape(V.only[kind])}"]`); if (c) { c.focus({ preventScroll: true }); c.scrollIntoView({ block: 'nearest', inline: 'nearest' }); } return; }
        if ((b = t('[data-all]'))) { V.open.add(b.dataset.all); const g = b.closest('[data-head]').dataset.head, at = b.closest('[data-head]').querySelectorAll('li').length; draw(); const s = $$('[data-head]').find(x => x.dataset.head === g), l = s && s.querySelectorAll('.lt-go')[at]; if (l) l.focus({ preventScroll: true }); return; }
        if ((b = t('[data-arrange]'))) { V.arrange = V.arrange === b.dataset.arrange ? '' : b.dataset.arrange; const k = b.dataset.arrange; draw(); const f = $(`[data-arrange="${k}"]`); if (f) f.focus({ preventScroll: true }); return; }
        if ((b = t('[data-mv]'))) { const li = b.closest('[data-ord]'), ids = $$('[data-ord]', li.parentNode).map(x => x.dataset.ord), i = ids.indexOf(li.dataset.ord), j = i + +b.dataset.mv; if (j < 0 || j >= ids.length) return; [ids[i], ids[j]] = [ids[j], ids[i]]; return place(li.parentNode.dataset.kind, ids, { key: li.dataset.ord, by: b.dataset.mv }); }
        if ((b = t('[data-rename]'))) return rename(b.dataset.rename);
        if (t('#prosCat')) return categories();
        if ((b = t('[data-catfor]'))) { const a = $('#prosAdd'); a.open = true; pickFor(b.dataset.catfor); a.scrollIntoView({ block: 'start' }); return $('#paName').focus({ preventScroll: true }); }
        if ((b = t('[data-ideayes], [data-ideano]'))) { const id = b.dataset.ideayes || b.dataset.ideano, r = V.d.rows.find(x => (x.ideas || []).some(i => i.id === id)); return r && idea(b, r, areas(r, { draw: () => {}, still: here, redraw: again })); } });
      const at = H.at(); let [d] = await Promise.all([fresh(), H.dncLoad()]); if (!d.err && d.saw !== SAVED) d = await fresh();   // something was saved while the other list was on its way
      if (H.at() !== at || !here()) return;
      if (d.err) { if (!V.d) $('#prosOut').innerHTML = `<div class="card warnc tight" id="prosErr"><p class="small" style="margin:0">${H.netErr(d.err) ? 'The list didn\'t load. Check you have signal, then open this page again.' : 'The list didn\'t load. Try again in a moment.'}</p></div>`; return; }
      take(d); const add = $('#prosAdd'); if (!add.open) add.dispatchEvent(new Event('toggle')); fillPick(); draw(); pics();
    }

    // ── on their page ──
    const fact = (k, v, w) => `<div class="pf-fact${w ? ' w' : ''}"><span class="k">${k}</span><span class="v">${v}</span></div>`;
    const TITLE = { lawyer: 'Lawyer', agent: 'Agent', trade: 'Trade or service' };
    // c: the person, or null on the page of someone with no profile yet
    // half: a word being typed in one of the two "something else" boxes outlives the page being drawn again
    let FOCUS = '';
    const half = (r, id) => { const o = $('#ppPros'), e = o && o.dataset.key === r.key && $('#' + id); if (!e) return ''; if (document.activeElement === e) FOCUS = id; return e.value ? ` value="${esc(e.value)}"` : ''; };
    function cardsHTML(r, c) {
      if (!r) return ''; laid(r); const M = (c && c.methods) || [], has = v => M.some(m => (digits(v).length > 5 && digits(m.value) === digits(v)) || String(m.value).toLowerCase() === String(v).toLowerCase()), D = r.details, law = r.kind === 'lawyer', ag = r.kind === 'agent', web = D && /^https:\/\//.test(D.page || '');
      const facts = [r.business && r.kind !== 'trade' && fact(law ? 'Firm' : 'Agency', nm(ag ? [r.agency, r.office].filter(Boolean).join(', ') : r.business), true), r.phone && !has(r.phone) && fact('Phone', H.telHTML(r.phone)), r.email && !has(r.email) && fact('Email', `<a href="${esc(H.mailto(r.email))}" translate="no">${esc(r.email)}</a>`, true), law && r.address && fact('Address', nm(r.address), true)].filter(Boolean).join('');
      const heads = P.heads(r).filter(h => h !== P.NONE), trades = r.kind === 'trade' ? tradeList().concat((r.trades || []).filter(t => !tradeList().some(x => P.fold(x) === P.fold(t)))) : [];
      const m = r.moved, note = m ? `<div class="card warnc tight pros-moved" id="prosMoved"><p class="small" style="margin:0">${m.gone ? `No longer on ${REG.lawyer}. Last seen on it ${esc(day(r.last_seen))}.` : `Moved from ${nm(m.was || 'no firm')} to ${nm(m.now || 'no firm given')}, on ${REG.lawyer}.`} They are still starred.</p><button class="btn ghost" type="button" id="prosSeen">Seen</button></div>` : r.gone ? `<p class="small" id="prosGone">No longer on ${REG[r.kind]}. Last seen on it ${esc(day(r.last_seen))}.</p>` : '';
      const from = !ag ? '' : D && D.read_on ? `<p class="small" id="prosFrom">${r.typed ? 'What you typed comes first. The rest is from' : 'From'} ${web ? `<a href="${esc(D.page)}" target="_blank" rel="noopener noreferrer">their agency's own website</a>` : 'their agency\'s own website'}, read ${esc(day(D.read_on))}. For calling or emailing them about one thing, not for bulk emails.</p>${D.was_at ? `<p class="small" id="prosWas">That was when they were at ${nm(D.was_at)}, so it may not reach them now${[D.old_phone, D.old_email].filter(Boolean).length ? ': ' + nm([D.old_phone, D.old_email].filter(Boolean).join(', ')) : ''}.</p>` : ''}` : r.phone || r.email ? '' : '<p class="small" id="prosFrom">No phone or email yet. The register has none.</p>';
      const own = ag && (r.typed || !c), locked = law && (r.section || r.accredited);   // the register says they are a property lawyer: that isn't his to turn off here
      const chips = law ? P.LAW.concat(heads.filter(h => !P.LAW.some(x => P.fold(x) === P.fold(h)))) : [];
      return `<section class="card tight" id="ppPros" data-key="${esc(r.key)}"><div class="add-head"><h2>${TITLE[r.kind]}</h2>${starHTML(r)}</div>
          <p class="pros-pills">${heads.filter(() => !ag).map(h => `<span class="pill">${esc(h)}</span>`).join('')}${r.starred ? '<span class="pill okp">You recommend</span>' : ''}${r.own ? '<span class="pill okp">Your agency</span>' : ''}${ag && r.licence ? `<span class="small">Licence ${esc(r.licence)}</span>` : ''}</p>${note}
          ${facts ? `<div class="pf-facts">${facts}</div>` : ''}${from}
          ${own ? `<details class="pf-edit" id="prosOwn"><summary>${r.phone || r.email ? 'Change their phone or email' : 'Add their phone or email'}</summary><label class="f" for="poPhone">Phone</label><input type="tel" id="poPhone" maxlength="60" autocomplete="off" value="${esc(r.phone || '')}"><label class="f" for="poEmail">Email</label><input type="email" id="poEmail" maxlength="254" autocomplete="off" value="${esc(r.email || '')}"><p class="small">What you type is kept as yours.</p><div class="toolbar"><button class="btn primary" type="button" id="poSave">Save</button>${r.typed ? `<button class="btn ghost" type="button" id="poWeb">${D && D.read_on ? 'Use their website\'s' : 'Take yours off'}</button>` : ''}</div></details>` : ''}
          <div class="toolbar pros-foot">${r.kind !== 'trade' ? `<button class="btn link" type="button" id="prosReg">Correct their register entry</button>` : ''}${c ? `<button class="btn link" type="button" id="prosOff">${r.kind === 'trade' ? 'Take them off Trades' : 'That\'s not them'}</button>` : ''}</div></section>
        ${ag ? '' : `<section class="card tight" id="ppWhy">${window.ADDER.head('Why you recommend them', !r.why && [['why you recommend them', '#prosWhy', '#pwT']], r.why && ['why you recommend them', '#prosWhy', '#pwT'])}<p id="prosWhyV"${r.why ? '' : ' class="small"'}>${r.why ? esc(r.why) : 'Nothing written yet.'}</p>
          <details class="pf-edit add-src" id="prosWhy"><summary>Your own line about them</summary><label class="f" for="pwT">Your own line about them</label><textarea id="pwT" rows="3" maxlength="300">${esc(r.why || '')}</textarea><div class="toolbar"><button class="btn primary" type="button" id="pwSave">Save</button></div></details></section>`}
        ${law ? `<section class="card tight" id="ppSpec"><h2>Specialities</h2><p class="small">Tap to change. An update from the register won't undo it.</p><div class="chip-row">${chips.map(h => { const on = heads.some(x => P.fold(x) === P.fold(h)), lk = locked && h === P.LAW[0]; return `<button class="chip lt-chip" type="button" data-spec="${esc(h)}" aria-pressed="${on}"${lk ? ' disabled title="The register lists them as a property lawyer"' : ''}>${esc(h)}</button>`; }).join('')}</div>
          <div class="pros-own"><input type="text" id="psOther"${half(r, 'psOther')} data-nodirty maxlength="100" autocomplete="off" placeholder="Another speciality" aria-label="Another speciality"><button class="btn ghost" type="button" id="psAdd">Add</button></div>
          ${ideasOf(r).length ? `<h3>To check</h3><ul class="needs" id="prosIdeaL">${ideasOf(r).map(i => ideaHTML(r, i, false)).join('')}</ul>` : ''}</section>` : ''}
        ${r.kind === 'trade' ? `<section class="card tight" id="ppTrade"><h2>What they do</h2><div class="chip-row">${trades.map(t => `<button class="chip lt-chip" type="button" data-trade="${esc(t)}" aria-pressed="${(r.trades || []).some(x => P.fold(x) === P.fold(t))}">${esc(t)}</button>`).join('')}</div>
          <div class="pros-own"><input type="text" id="ptOther"${half(r, 'ptOther')} data-nodirty maxlength="80" autocomplete="off" placeholder="Something else" aria-label="Something else they do"><button class="btn ghost" type="button" id="ptAdd">Add</button></div></section>` : ''}`;
    }
    // redraw(): draws their page again. On the page of someone with no profile yet, a save that makes one takes him to it
    function wire(r, c, redraw) {
      const box = $('#ppPros'); if (!r || !box) return; const cid = c && c.id, on = (id, f) => { const b = $('#' + id); if (b) b.addEventListener('click', () => f(b)); };
      if (V.d) put({ row: r });
      // a reply that lands once he has gone somewhere else changes nothing on screen. The profile it made counts as here: Undo draws it again
      const at = H.at(), still = () => H.at() === at;
      // a save landed. On one of the lists by now: the list shows it. redraw() itself does nothing once their page is left
      const re = async o => { SAVED++; if (here()) return again(); if (still() || c) return redraw(o); };
      const after = async x => { const to = !c && x && okId(x.contact_id) ? 'people/' + x.contact_id : ''; if (here()) return x && x.row && V.d ? calm() : again(); if (to) { if (still() || H.at() === to) await H.go(to, true); return; } if (still() || c) await redraw(); };
      const line = () => { const t = $('#pwT'), v = t && t.value.trim(); return !c && v && v !== (r.why || '') ? { why: v } : {}; };   // typed, not saved, on a page about to be left for their own
      const save = async (b, p, msg) => { const x = c ? await call(b, 'agent_professional_save', { p_contact: cid, p }, name(r)) : await make(b, r.kind, regId(r), p); if (!x) return; if (x.row && V.d) put(x); await after(x); said(still() ? msg : `${nm(name(r))}: ${msg}`, c ? undoOf(cid, x.before, re) : null); };
      const st = $('[data-prostar]', box); if (st) st.addEventListener('click', () => star(st, r, async x => { if (V.d) put(x); await after(x); const n = $('#ppPros [data-prostar]'); if (n && document.activeElement === document.body) n.focus({ preventScroll: true }); }, line));
      on('prosSeen', b => save(b, { seen: true }, 'Marked as seen.'));
      on('pwSave', b => { const t = $('#pwT').value.trim(); if (t === (r.why || '')) return atBtn(b, 'Nothing changed.', 'ok'); return save(b, { why: t }, 'Saved.'); });
      on('prosReg', () => H.register(r.kind === 'lawyer' ? 'lawyers' : 'agents', regId(r)));
      on('prosOff', b => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = r.kind === 'trade' ? 'Tap again to take them off' : `Tap again: they aren't this ${r.kind}`; return; } return save(b, r.kind === 'trade' ? { off: true } : { apart: true }, r.kind === 'trade' ? 'They are off Trades. Their page and everything on it stays.' : 'Taken apart from the register. This page stays, and the ' + r.kind + ' is on the list on their own.'); });
      // a trade: at least one, each saved as it is tapped. A lawyer's specialities are his correction of the register's (directory_corrections), so a refresh leaves them alone
      const f = P.fold, has = inn, T$ = $$('[data-trade]'), S$ = $$('[data-spec]');   // this drawing's own chips: never another person's
      const T = chips('t:' + cid, { now: () => r.trades || [], keep: L => { r.trades = L; }, draw: L => T$.forEach(b => b.setAttribute('aria-pressed', has(L, b.dataset.trade))), still, who: name(r), redraw: re,
        send: async (b, L) => { const x = await call(b, 'agent_professional_save', { p_contact: cid, p: { trades: L } }, name(r)); if (x && x.row) put(x); return x; } });
      const trades = (b, L, typed) => L.length ? T.tap(b, L, typed) : atBtn(b, 'Keep at least one, or take them off Trades.', 'err');
      T$.forEach(b => b.addEventListener('click', () => { const t = b.dataset.trade, L = T.cur(); return trades(b, has(L, t) ? L.filter(x => f(x) !== f(t)) : L.concat(t)); }));
      on('ptAdd', b => { const t = $('#ptOther').value.replace(/\s+/g, ' ').trim(); return !t ? atBtn(b, 'Type what they do.', 'err') : has(T.cur(), t) ? atBtn(b, 'That is there already.', 'ok') : trades(b, T.cur().concat(t), ['ptOther', t]); });
      const under = (L, h) => L.some(a => f(P.heading(a)) === f(h)), A = areas(r, { draw: L => S$.forEach(b => { if (!b.title) b.setAttribute('aria-pressed', under(L, b.dataset.spec)); }), still, redraw: re });
      S$.forEach(b => b.addEventListener('click', () => { const h = b.dataset.spec, L = A.cur(); return A.tap(b, under(L, h) ? L.filter(a => f(P.heading(a)) !== f(h)) : L.concat(h)); }));
      on('psAdd', b => { const t = $('#psOther').value.replace(/\s+/g, ' ').trim(); return !t ? atBtn(b, 'Type a speciality.', 'err') : has(A.cur(), t) ? atBtn(b, 'That is there already.', 'ok') : A.tap(b, A.cur().concat(t), ['psOther', t]); });
      if (FOCUS) { const e = $('#' + FOCUS); FOCUS = ''; if (e && (document.activeElement === document.body || !document.activeElement)) { e.focus({ preventScroll: true }); e.setSelectionRange(e.value.length, e.value.length); } }
      [['ptOther', 'ptAdd'], ['psOther', 'psAdd']].forEach(([i, b]) => { const x = $('#' + i); if (x) x.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); $('#' + b).click(); } }); });
      $$('#prosIdeaL [data-ideayes], #prosIdeaL [data-ideano]').forEach(b => b.addEventListener('click', () => idea(b, r, A)));
      const own = async (b, p, msg) => { const x = await call(b, 'agent_details_set', { p_licensee: r.licensee_id, p }, name(r)); if (!x) return; await re(c ? undefined : 'own'); said(still() ? msg : `${nm(name(r))}: ${msg}`, async () => { const ok = await quietly('agent_details_set', { p_licensee: r.licensee_id, p: { phone: x.before.phone, email: x.before.email } }); if (ok === true) await re(); return ok; }); };
      on('poSave', b => { const p = {}, ph = $('#poPhone').value.trim(), em = $('#poEmail').value.trim(); if (ph !== (r.phone || '')) p.phone = ph; if (em !== (r.email || '')) p.email = em; return Object.keys(p).length ? own(b, p, 'Saved as yours.') : atBtn(b, 'Nothing changed.', 'ok'); });
      on('poWeb', b => own(b, { phone: null, email: null }, 'Yours are taken off.'));
    }
    // the quick ways to reach someone on a register, before they have a profile
    const reachHTML = r => { if (r.no_contact) return ''; const b = (href, t) => `<a class="btn ghost" href="${esc(href)}">${t}</a>`, tel = H.dial(r.phone || ''), o = [tel && b('tel:' + tel, 'Call'), tel && !r.no_text && mobile(r.phone) && b('sms:' + tel, 'Text'), r.email && b(H.mailto(r.email), 'Email')].filter(Boolean); return o.length ? `<div class="toolbar pf-reach no-print" id="pfReach">${o.join('')}</div>` : ''; };
    async function entry(kind, id, o) {
      H.header('Person', '', 0); H.actions(false); moved(); const at = H.at(), key = (kind === 'lawyer' ? 'l:' : 'a:') + id, first = !$('#prosEntry'); if (first) H.main().innerHTML = '<div class="loading">Loading...</div>';
      const d = await fresh(); if (H.at() !== at) return; take(d);
      const r = (V.d && V.d.rows || []).find(x => x.key === key); if (!r) return H.missing(d.err ? 'This page didn\'t load. Check you have signal, then try again.' : '');
      if (mine(r)) return H.go('people/' + r.contact_id, true);
      const kept = first ? [] : ['pwT', 'poPhone', 'poEmail'].map(i => $('#' + i)).filter(e => e && e.value !== e.defaultValue && !(e.id !== 'pwT' && o === 'own')).map(e => [e.id, e.value]);   // half typed beside what was saved
      H.main().innerHTML = `<div class="view-pad ld-page" id="prosEntry">${H.headHTML({ kind: 'person', id: 'new-' + id, name: r.name, sub: `<span class="pill">${TITLE[kind]}</span>` })}
        ${reachHTML(r)}${cardsHTML(r, null)}
        <section class="card tight" id="prosMake"><h2>Photos, notes and history</h2><p class="small">${r.archived ? 'You archived their page. Bring it back to use it again.' : 'They are on the register list only. Give them a page here to add a photo, a header, notes and a diary.'}</p><div class="toolbar"><button class="btn ghost" type="button" id="prosMakeGo">${r.archived ? 'Bring their page back' : 'Give them a page'}</button></div></section></div>`;
      kept.forEach(([i, v]) => { const e = $('#' + i), t = e && e.closest('details'); if (e) { e.dispatchEvent(new InputEvent('beforeinput', { bubbles: true })); e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); if (t) t.open = true; } });   // put back as typed, so it still counts as not saved and stays kept (113)
      if (first) H.top(); wire(r, null, o => H.at() === at ? entry(kind, id, o) : Promise.resolve());
      const half = () => ['poPhone', 'poEmail'].some(i => { const e = $('#' + i); return e && e.value.trim() !== e.defaultValue; }), why = () => { const e = $('#pwT'), v = e && e.value.trim(); return v && v !== e.defaultValue ? { why: v } : {}; };
      const go = async b => { if (half()) return atBtn(b, 'Save the phone or email you typed first.', 'err'); const x = await make(b, kind, id, why()); if (x) { V.d = null; if (H.at() === at) H.go('people/' + x.contact_id, true); } }, m = $('#prosMakeGo'), c = $('[data-pf-circle]'); m.addEventListener('click', () => go(m));
      if (c) { c.setAttribute('aria-label', 'Give them a page, to add a photo'); c.addEventListener('click', () => go(m)); }
    }

    // ── for the People page and Home: small reads, never the whole list ──
    // someone with a next step of their own isn't only a professional
    async function only() { try { const { data, error } = await sb.from('professionals').select('contact_id'); if (error || !Array.isArray(data)) return null; const S = new Set(data.map(x => x.contact_id)); if (!S.size) return S;
        const t = await sb.from('crm_tasks').select('contact_id,done_at').in('contact_id', [...S]); (t.data || []).forEach(x => { if (!x.done_at) S.delete(x.contact_id); }); return S; } catch (_) { return null; } }
    async function needs() {
      try {
        const { data, error } = await sb.from('professionals').select('contact_id,lawyer_id,starred_at,firm_seen,gone_seen'); if (error) return []; const S = (data || []).filter(x => x.starred_at && okId(x.lawyer_id)); if (!S.length) return [];
        const L = new Map(((await sb.from('lawyers').select('id,firm_id,gone_at').in('id', S.map(x => x.lawyer_id))).data || []).map(l => [l.id, l])), when = t => t ? Date.parse(t) : 0;
        const M = S.map(x => [x, L.get(x.lawyer_id)]).filter(([x, l]) => l && ((x.firm_seen || null) !== (l.firm_id || null) || (l.gone_at && when(l.gone_at) !== when(x.gone_seen)))); if (!M.length) return [];
        const C = new Map(((await sb.from('crm_contacts').select('id,display_name,archived_at').in('id', M.map(([x]) => x.contact_id))).data || []).map(c => [c.id, c]));
        return M.filter(([x]) => C.get(x.contact_id) && !C.get(x.contact_id).archived_at).map(([x, l]) => ({ what: `${C.get(x.contact_id).display_name || 'A lawyer you starred'} ${l.gone_at ? 'is off the Law Society register' : 'has changed firm'}`, where: '', sub: 'A lawyer you recommend', goText: 'Have a look', go: () => H.go('people/' + x.contact_id) }));
      } catch (_) { return []; }
    }
    // the name an entry goes by, to open the register's list at it
    async function reg(id, law) { try { const [a, b] = await Promise.all([sb.from(law ? 'lawyers' : 'licensees').select('name,gone_at').eq('id', id).maybeSingle(), sb.from('directory_corrections').select('value').eq('record_id', id).eq('field', 'name').is('cleared_at', null)]); return a.data ? { name: String((((b.data || [])[0]) || {}).value || a.data.name), gone: !!a.data.gone_at } : null; } catch (_) { return null; } }
    // the way back up from a profile opened from one of these lists: that list, not People. LAST is put away once People itself is opened
    const from = cid => { const s = LAST && SIDES.find(x => x[0] === LAST); return s && (!V.d || V.d.rows.some(r => r.contact_id === cid)) ? [s[2], s[0] === 'starred' ? 'Professionals' : s[1]] : null; };
    return { from, people: () => { LAST = ''; }, reg, view, entry, switchHTML, mark, only, row, cardsHTML, wire, needs, moved, search: q => { CARRY = q; } };
  };
})();
