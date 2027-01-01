// Pages that save as Tim types: the one copy of the store, the timer, the line at the top, the two-versions card, "Undo my changes", the mark for
// work that was cut off, and Home's list of it. The rules of a record are keep-core.js's; what a page's boxes are and which call saves them is the
// page's own (a kind). onboarding/AUTOSAVE-PLAN.md.
//   const KEEP = window.KEEPUI(H)
//     .kind(k, { fields: { box: { label, type } }, check(box, value, all), send(id, sent), settle(id, visit), hint })
//                              type 'words' saves a second after he stops; 'fig' (a figure, a date, a link) only once he leaves the box, so half a
//                              figure is never saved. send answers { data, error }, data as keep-core's sent() takes it
//     .mount({ kind, id, name, path, srv, boxes: { box: selector }, slot, saved(values) })   the page is drawn: his kept words go back in its boxes
//     .mount({ ..., read, last, draw, at: { box: where its note goes }, area, top })   a page of parts he adds, moves and removes (an appraisal's set-up, an
//                              agreement's terms). read() gives every box from the page; whatever differs from the last read is what he changed, and with
//                              the first change go the page's own suggestions the database holds nothing for. draw() draws the page again, asking peek()
//     .peek(kind, id)          the words of his still waiting, for a page of parts to draw with
//     a kind with local: true is kept on this device until he taps its page's own Save (it reaches someone, or can't be taken back), which then says
//     .put(kind, id, srv)      what the database holds now, so what went with that Save is let go of
//     .leave()                 the page is about to go: what waits is sent, and nothing is marked, as he left by his own tap
//     .began(kind, id)         what the database held when he began on each of the words still waiting
//     .drop(kind, id)          this record is finished with (the lead closed, the appraisal sent): nothing of it is kept
//     .home()                  fills Home's part (#pKeep)
//     .waiting()               how many records hold words the database hasn't got, for signing out
(function () {
  const PAUSE = 900, AWAY = 60000;   // AWAY: gone from the screen this long, and he was cut off; back sooner, he only looked at something else
  window.KEEPUI = function (H) {
    const K = window.KEEPC, { $, $$, esc } = H, KINDS = {}, MEM = {}, ON = new Map(), RUN = {}, OFFL = {}, T = {}, TOOK = {}; let JUMP = '';
    const pre = () => `mre-keep:${H.me()}:`, full = key => pre() + key, blank = v => v == null || v === '';
    const raw = k => { if (MEM[k]) return MEM[k]; try { return JSON.parse(localStorage.getItem(k) || 'null'); } catch (_) { return null; } };
    const read = key => raw(full(key));
    function write(r) { if (!H.me()) return; const k = full(r.key); try { if (K.idle(r) && !ON.has(r.key) && !r.ends) localStorage.removeItem(k); else localStorage.setItem(k, JSON.stringify(r)); delete MEM[k]; } catch (_) { MEM[k] = r; } }   // a full or blocked store: this tab's memory
    const gone = key => { const k = full(key); delete MEM[k]; try { localStorage.removeItem(k); } catch (_) { } };
    function all() { const p = pre(), ks = new Set(Object.keys(MEM)); try { for (let i = 0; i < localStorage.length; i++) ks.add(localStorage.key(i)); } catch (_) { } return [...ks].filter(k => k && k.startsWith(p)).map(raw).filter(r => r && r.key && KINDS[r.kind]); }
    const here = () => matchMedia('(max-width: 899px)').matches ? 'phone' : 'laptop', other = () => 'your other device';
    const at = t => H.apTime(t), when = t => H.nzDay(t) === H.nzDay(Date.now()) ? at(t) : `${at(t)} on ${H.shortDay(t)}`;
    const fld = (r, f) => { const k = KINDS[r.kind]; return (k.fields || {})[f] || (k.field ? k.field(f, r) : {}); }, typeOf = (r, f) => fld(r, f).type || 'words', labelOf = (r, f) => fld(r, f).label || 'This';
    // a price typed as $720,000 is kept as 720000, once it is a whole figure; anything else stays as typed, and is said to be wrong
    const tidy = (r, f, v) => { if (typeOf(r, f) !== 'fig' || !fld(r, f).money) return v; const n = String(v).replace(/[$,\s]/g, ''); return /^\d*$/.test(n) ? n : v; };

    /* ── sending ── */
    async function flush(key) {
      while (RUN[key]) await RUN[key];
      let r = read(key); if (!r || !K.pending(r)) return paint(key);
      if (KINDS[r.kind].local) return paint(key);   // kept on this device until he saves it
      if (H.offline()) { OFFL[key] = true; return paint(key); }
      let done; RUN[key] = new Promise(x => { done = x; }); const kind = KINDS[r.kind]; paint(key);
      try {
        for (let n = 0; n < 8; n++) {
          r = read(key); if (!r) break;
          const M = ON.get(key), typing = M && M.typing, s = K.next(r, (f, v, a) => f === typing && typeOf(r, f) === 'fig' ? 'typing' : kind.check ? kind.check(f, v, a) : '');
          Object.keys(r.bad).forEach(f => { if (r.bad[f] === 'typing') delete r.bad[f]; }); write(r); if (!s) break;
          let q; try { q = await kind.send(r.id, s); } catch (e) { q = { error: e }; }
          r = read(key) || r;
          if (q.error || !q.data) {
            if (H.netErr(q.error) || await H.refused(q.error)) { OFFL[key] = true; K.failed(r, s, ''); } else { OFFL[key] = false; K.failed(r, s, String((q.error && q.error.message) || 'try again.'), true); }
            write(r); break;
          }
          OFFL[key] = false; const was = K.clashes(r).length; K.sent(r, s, q.data, Date.now()); K.clashes(r).filter(f => (r.soft || {})[f]).forEach(f => K.pick(r, f, 'theirs')); write(r);   // a suggestion of the page's never argues with what he put there
          if (q.data.ok && kind.settle) { r.ends = s.visit; write(r); }   // this visit is owed its one line in the history, when it ends
          if (q.data.ok && M && M.o.saved) M.o.saved(Object.keys(r.srv).reduce((o, f) => { o[f] = K.shown(r, f); return o; }, {}), Object.keys(s.p), r.srv, q.data);
          if (K.clashes(r).length > was) clashDraw(key);
        }
      } finally { delete RUN[key]; done(); }
      paint(key);
    }
    const soon = (key, ms) => { clearTimeout(T[key]); T[key] = setTimeout(() => flush(key), ms); };
    function sync() { if (!H.on() || H.offline()) return; all().forEach(r => { if (r.ends && !K.pending(r)) return settle(r.key); if (K.pending(r) && !r.err && K.waiting(r).some(f => !(f in r.other) && !(f in r.bad))) flush(r.key); }); }

    /* ── the page ── */
    const boxOf = (M, f) => { const s = M.o.boxes[f]; return s ? $(s) : null; };
    const put = (el, v) => { const x = blank(v) ? '' : String(v); if (el.value !== x) el.value = x; };
    function mount(o) {
      if (o.read) return parts(o);
      const kind = KINDS[o.kind], key = `${o.kind}:${o.id}`, old = read(key), M = { o, key, typing: null, typedAt: 0, lastBox: '', els: {} };
      const r = K.opened(old || K.recNew(key, {}), o.srv, ON.has(key) && old ? old.visit : H.uid()); Object.assign(r, { kind: o.kind, id: o.id, name: o.name || r.name, path: o.path || r.path });
      const again = ON.get(key); if (again) { M.typedAt = again.typedAt; M.lastBox = again.lastBox; const was = (Object.values(again.els)[0] || document.body).closest('details'), s = $(o.slot), d = s && s.closest('details'); if (was && d && was !== d && was.open) d.open = true; }
      ON.set(key, M); write(r);
      Object.keys(o.boxes).forEach(f => { const el = boxOf(M, f); if (!el) return; M.els[f] = el; el.setAttribute('data-nodirty', ''); el.dataset.keep = f; put(el, K.shown(r, f));
        el.addEventListener('input', () => { const x = read(key) || r; M.typing = f; M.typedAt = Date.now(); M.lastBox = f; delete TOOK[key]; K.edit(x, f, tidy(x, f, el.value), M.typedAt); write(x); note(M, x, f); paint(key); if (typeOf(x, f) === 'words') soon(key, PAUSE); });
        el.addEventListener('focusout', () => { M.typing = null; const x = read(key); if (x && K.pending(x)) soon(key, 120); });
        el.addEventListener('change', () => { if (el.tagName === 'SELECT' || el.type === 'date') { M.typing = null; soon(key, 120); } }); });
      frame(M); banner(key); clashDraw(key); cutTo(key, o); paint(key); if (K.pending(r)) soon(key, 200);
      return r;
    }
    const cutTo = (key, o) => { if (JUMP !== key) return; JUMP = ''; const c = $(`[data-kpcut="${CSS.escape(key)}"]`), M = ON.get(key), r = read(key), two = r && M ? K.clashes(r).map(x => M.els[x] && $(`[data-kpclash="${CSS.escape(x)}"]`, M.els[x].parentElement)).find(Boolean) || null : null, f = r && M && !M.words && ([r.cut && r.cut.f].concat(Object.keys(r.v || {})).find(x => x && M.els[x])), el = f ? M.els[f] : null, to = c || two || el || $(o.slot);   // two: this record's own "changed on your other device", which stays by its box
      [c, two, el, el ? null : $(o.slot)].forEach(unfold); setTimeout(() => { const far = c && el && c.isConnected && el.isConnected && Math.abs(el.getBoundingClientRect().bottom - c.getBoundingClientRect().top) > innerHeight * .7, x = to; if (far) beside(c, el); if (x && x.isConnected) x.scrollIntoView({ block: 'center' }); }, 60); };   // a fold can be out of sight until it is opened, with what waits inside it
    // a long part of the page: the card comes down to the box it is about, above the row that box is in, so he sees both
    const beside = (c, el) => { const end = el.closest('details, section, .card'); let at = el; for (let x = el.parentElement; x && x !== end; x = x.parentElement) if (/grid|flex/.test(getComputedStyle(x).display)) at = x;
      const l = at === el && el.id && $(`label[for="${el.id}"]`); (l && l.parentElement === el.parentElement ? l : at).before(c); };
    const unfold = el => { for (let x = el; x; x = x.parentElement) { if (x.tagName === 'DETAILS') x.open = true; if (x.hidden && x.id) { const b = $(`button[aria-controls="${CSS.escape(x.id)}"]`); if (b) b.click(); } } };
    // a page of parts: one watch on the whole of it
    function parts(o) {
      const key = `${o.kind}:${o.id}`, old = read(key), again = ON.get(key), M = { o, key, typing: null, typedAt: again ? again.typedAt : 0, lastBox: again ? again.lastBox : '', els: {}, page: true };
      const r = K.opened(old || K.recNew(key, {}), o.srv, again && old ? old.visit : H.uid()); Object.assign(r, { kind: o.kind, id: o.id, name: o.name || r.name, path: o.path || r.path }); ON.set(key, M); write(r);
      M.last = o.read(); { const at = typeof o.at === 'function' ? o.at() : o.at; Object.keys(at).forEach(f => { const el = typeof at[f] === 'string' ? $(at[f]) : at[f]; if (el) M.els[f] = el; }); }
      const scan = ev => { if (!M.root.isConnected || ON.get(key) !== M) return; const now = o.read(), x = read(key) || r; Object.keys(M.last).forEach(f => { if (!(f in now)) now[f] = null; });   // a part he has taken out altogether
        const L = Object.keys(now).filter(f => !K.same(now[f], M.last[f])); if (o.seen) o.seen(); if (!L.length) return;
        x.soft = x.soft || {}; Object.keys(now).filter(f => !L.includes(f) && o.bare !== true && (K.blank(K.shown(x, f)) || (o.also || []).includes(f) && !K.same(K.shown(x, f), now[f])) && !K.blank(now[f]) && !(o.bare || []).includes(f)).forEach(f => { K.edit(x, f, now[f], Date.now()); x.soft[f] = 1; });
        M.last = now; M.typedAt = Date.now(); M.lastBox = L[L.length - 1]; M.typing = ev === 'input' ? M.lastBox : null; delete TOOK[key];
        L.forEach(f => { K.edit(x, f, now[f], M.typedAt); delete x.soft[f]; }); write(x); paint(key); if (!M.typing || typeOf(x, M.typing) === 'words') soon(key, ev === 'input' ? 1500 : 250); };
      // (after the page's own answer to a tap: taking a part away makes the box in it report a change half way through)
      M.root = $(o.area); if (!KINDS[o.kind].local) M.root.setAttribute('data-nodirty', '');
      M.root.addEventListener('input', e => scan(/^(radio|checkbox)$/.test(e.target.type) ? 'change' : 'input'));   // a tick is not typing: there is no box to leave
      M.root.addEventListener('change', () => setTimeout(() => scan('change'), 0)); M.root.addEventListener('click', () => setTimeout(() => scan('click'), 0)); M.scan = scan;
      M.root.addEventListener('focusout', () => { const x = read(key); M.typing = null; if (x && K.pending(x)) soon(key, 250); });
      frame(M); banner(key); clashDraw(key); cutTo(key, o); paint(key); if (K.pending(r)) soon(key, 200);
      if (again && again.last && (o.carry === undefined ? KINDS[o.kind].local : o.carry)) { M.last = again.last; scan('draw'); }   // drawn again by its own page, with what he has just added or taken away
      if (o.put && o.put.length) { M.last = Object.assign({}, M.last); o.put.forEach(f => { delete M.last[f]; }); scan('draw'); }   // typed on another page, and brought to this one
      return r;
    }
    // the undo row under the boxes, where the Save button was
    function frame(M) { const s = $(M.o.slot); if (!s) return; s.innerHTML = '<div class="toolbar kp-foot"><button class="btn ghost" type="button" data-kpundo hidden>Undo my changes</button><span class="small" data-kpsay role="status"></span></div>';
      $('[data-kpundo]', s).addEventListener('click', () => { const r = read(M.key); if (!r) return; if (TOOK[M.key]) { K.redo(r, TOOK[M.key], Date.now()); delete TOOK[M.key]; } else TOOK[M.key] = K.undo(r, Date.now());
        write(r); if (M.page) return again(M); fill(M, r); clashDraw(M.key); paint(M.key); flush(M.key); }); }
    // a page of parts is drawn again with what the record now holds, once it is sent if there is signal
    const again = async M => { await flush(M.key); if (ON.get(M.key) === M && M.root.isConnected) M.o.draw(); };
    const fill = (M, r) => M.page ? 0 : Object.keys(M.els).forEach(f => { put(M.els[f], K.shown(r, f)); note(M, r, f); });
    // why a box can't be used yet, under it
    function note(M, r, f) { const el = M.els[f]; if (!el) return; const nid = 'kpBad-' + String(f).replace(/[^\w-]/g, '-'); let n = $('#' + nid, el.parentElement); const no = r.bad[f]; if (!no) { if (n) n.remove(); if (!M.page) el.removeAttribute('aria-invalid'); return; }
      if (!n) { n = document.createElement('p'); n.className = 'small kp-bad'; n.id = nid; n.setAttribute('role', 'status'); el.insertAdjacentElement('afterend', n); } n.textContent = `Not used yet: ${no}`; if (!M.page) el.setAttribute('aria-invalid', 'true'); }
    // one box changed on two devices: both versions, and he chooses. Nothing is written over until he does
    function clashDraw(key) {
      const M = ON.get(key), r = read(key); if (!M || !r) return;
      if (M.page) K.clashes(r).forEach(f => { if (!M.els[f] && $(M.o.top)) M.els[f] = $(M.o.top); });   // a part drawn on another of its pages is settled at the top of this one
      Object.keys(M.els).forEach(f => { const el = M.els[f], old = $(`[data-kpclash="${f}"]`, el.parentElement); if (old) old.remove(); if (!(f in r.other)) return;
        el.insertAdjacentHTML('afterend', `<div class="card warnc tight kp-clash" data-kpclash="${esc(f)}" role="group" aria-label="${esc('Two versions of ' + labelOf(r, f))}"><p class="small"><b>${M.page && M.els[f] === $(M.o.top) ? esc(labelOf(r, f)) + ': you' : 'You'} also changed this on ${other()}.</b></p><p class="kp-other" translate="no">${blank(r.other[f]) ? '<i>Nothing: it was cleared there</i>' : esc((fld(r, f).say || String)(r.other[f]))}</p>
          <div class="toolbar"><button class="btn ghost" type="button" data-how="mine">Keep this one</button><button class="btn ghost" type="button" data-how="theirs">Use the other one</button>${(M.page ? fld(r, f).both : typeOf(r, f) === 'words') && !blank(r.other[f]) ? '<button class="btn ghost" type="button" data-how="both">Keep both</button>' : ''}</div></div>`);
        $$(`[data-kpclash="${f}"] [data-how]`, el.parentElement).forEach(b => b.addEventListener('click', () => { const x = read(key); K.pick(x, f, b.dataset.how); write(x); if (M.page) return again(M); fill(M, x); clashDraw(key); paint(key); el.focus({ preventScroll: true }); flush(key); }));
        const d = el.closest('details'); if (d) d.open = true; });
    }
    // "You were part way through this": where he was, and one tap to say it is finished
    function banner(key) {
      const M = ON.get(key), r = read(key), old = $(`[data-kpcut="${CSS.escape(key)}"]`), tag = $('.kp-here'); if (old) old.remove(); if (tag && M && Object.values(M.els).some(e => e.closest('details, section') && e.closest('details, section').contains(tag))) tag.remove();
      if (M && M.words && H.hushed && H.hushed()) { M.hushed = true; return; }   // 121: whose words they are is never on a map a buyer may be looking at
      if (!M || !r || !r.cut) return; const s = $(M.o.slot), top = M.words ? H.under() : M.o.top ? $(M.o.top) : s && (s.closest('details') || s.closest('section')); if (!top) return;
      const lost = M.words && !!W && W.key === key && !W.mine.size;   // nothing went back in a box
      const older = M.words && !lost && !!W && W.key === key && W.left.length > 0;
      top.insertAdjacentHTML('beforebegin', `<div class="card warnc tight kp-cut" data-kpcut="${esc(key)}" role="status"><p class="small"><b>${lost ? 'You typed this here at' : 'You were part way through this at'} ${esc(when(r.cut.at))}${lost ? ', and it isn\'t saved.' : '.'}</b> ${lost ? 'It isn\'t in its box now, so copy it from here if you still want it.' : KINDS[r.kind].local ? 'Everything you typed is here, but it isn\'t saved yet.' : 'Everything you typed is here. Carry on, or say it\'s finished.'}</p><div class="toolbar">${lost ? '' : '<button class="btn ghost" type="button" data-kpgo>Carry on</button>'}${KINDS[r.kind].local ? '' : '<button class="btn ghost" type="button" data-kpfin>It\'s finished</button>'}${M.words ? `<button class="btn ghost" type="button" data-kpdrop>${older ? 'Let it all go' : 'Let it go'}</button>` : ''}</div>${older ? '<p class="small" style="margin-top:12px">This was here too. It isn\'t in its box now:</p>' : ''}${M.words ? leftHTML(r) : ''}${older ? '<div class="toolbar"><button class="btn ghost" type="button" data-kpold>Let only this go</button></div>' : ''}</div>`);
      // twice, so a stray tap takes nothing. data-kpold: what is shown here and in no box, leaving what is in the boxes
      [['[data-kpdrop]', () => wordsDrop(key), older ? 'Tap again to remove everything you typed here' : 'Tap again to remove these words'], ['[data-kpold]', () => { const x = read(key); if (!x || !W || W.key !== key) return; W.left.forEach(q => takeOut(x, q)); W.left = []; write(x); banner(key); paint(key); }, 'Tap again to remove only this']].forEach(([q, go, sure]) => { const d = $(q, $(`[data-kpcut="${CSS.escape(key)}"]`)); if (d) d.addEventListener('click', () => { if (d.dataset.sure !== '1') { d.dataset.sure = '1'; d.textContent = sure; return; } go(); }); });
      const el = M.words ? (r.cut.f ? M.box(r.cut.f) : null) : M.els[r.cut.f], c = $(`[data-kpcut="${CSS.escape(key)}"]`), l = el && !M.page && el.id && $(`label[for="${el.id}"]`); if (l) l.insertAdjacentHTML('beforeend', '<span class="kp-here">You were here</span>');
      if ($('[data-kpgo]', c)) $('[data-kpgo]', c).addEventListener('click', () => { const d = top.closest('details'); if (d) d.open = true; unfold(el); if (el) { el.scrollIntoView({ block: M.page && el.offsetHeight > innerHeight * .6 ? 'start' : 'center' }); const b = M.page && !el.matches('input, textarea, select') ? $('input, textarea, select', el) : el; if (b) b.focus({ preventScroll: true }); } });
      if ($('[data-kpfin]', c)) $('[data-kpfin]', c).addEventListener('click', () => { const x = read(key); if (!x) return; K.finished(x); write(x); M.typedAt = 0; banner(key); say(M, 'Marked finished.'); });
    }
    const say = (M, t) => { const e = $(M.o.slot + ' [data-kpsay]'); if (e) e.textContent = t; };
    // the line at the top right, for every record on the page: the one that most needs him wins
    const RANK = { err: 4, warn: 3, busy: 2, ok: 1 };
    // a part of the page put away or drawn without its boxes (a goal folded shut) is no longer on the page: its words go, and it is let go of
    // Given two seconds first: a page being drawn again puts its boxes straight back, and that is the same visit
    const prune = () => ON.forEach((M, key) => { const L = Object.values(M.els); if (!L.length || L.some(e => e.isConnected)) { M.lost = 0; return; } M.typing = null;
      if (!M.lost) { M.lost = Date.now(); setTimeout(prune, 2100); } else if (Date.now() - M.lost > 2000) { ON.delete(key); letGo(M); } });
    function paint(key) {
      prune();
      const M = ON.get(key), r = M && read(key);
      if (M && r) { Object.keys(M.els).forEach(f => note(M, r, f)); const u = $(M.o.slot + ' [data-kpundo]'); if (u) { const n = K.changed(r).length; u.hidden = !n && !TOOK[key]; u.textContent = TOOK[key] ? 'Put my changes back' : 'Undo my changes'; } }
      const el = H.lineAt(); if (!el) return; let best = null;
      ON.forEach((m, k) => { const x = read(k); if (!x) return; const l = K.line(x, { off: OFFL[k] || H.offline(), local: KINDS[x.kind].local, busy: !!RUN[k], here: here(), time: at }); if (m.typing && l[0] === 'busy' && !RUN[k] && typeOf(x, m.typing) === 'fig') l[1] = 'Saves when you leave the box'; if (l[1] && (!best || RANK[l[0]] > RANK[best[0]] || (l[0] === 'ok' && best[0] === 'ok' && (x.saved || 0) > best[2]))) best = [l[0], l[1], x.saved || 0]; });
      el.hidden = !best; if (best) { el.dataset.kind = best[0]; if (el.textContent !== best[1]) el.textContent = best[1]; } else el.textContent = '';
    }

    /* ── cut off, and leaving ── */
    let hid = null;
    // only while he was in the middle of it: his cursor still in a box he had typed in, typing in the last minute, or words not yet saved
    // (one page, one mark: what he typed in last)
    function cutNow(t) { prune(); const L = [], last = Math.max(0, ...[...ON.values()].map(M => M.typedAt)); ON.forEach((M, key) => { const r = read(key); if (!r || r.cut || !M.typedAt || M.typedAt !== last) return; const inBox = M.lastBox && (M.els[M.lastBox] === document.activeElement || M.page && M.els[M.lastBox] && M.els[M.lastBox].contains(document.activeElement));
      if (!M.words && !inBox && t - M.typedAt > AWAY && !K.pending(r)) return; K.cut(r, M.typedAt, M.lastBox); write(r); L.push(key); }); return L; }
    let wordsT = 0; const soonWords = () => { if (W) W.paused = false; clearTimeout(wordsT); wordsT = setTimeout(wordsKeep, 350); };
    function away() { if (!H.on() || hid) return; wordsKeep(); const t = Date.now(); hid = { t, keys: cutNow(t) }; ON.forEach((M, key) => { clearTimeout(T[key]); flush(key); }); }
    function back() { const h = hid; hid = null; if (!h) return; const quick = Date.now() - h.t < AWAY; h.keys.forEach(key => { if (quick) { const r = read(key); if (r) { K.finished(r); write(r); } } else banner(key); }); sync(); }
    async function leave() { wordsLeave();  ON.forEach(M => { if (M.page) M.scan('click'); }); const L = [...ON.values()]; if (!L.length) return; hid = null; ON.clear(); L.forEach(M => clearTimeout(T[M.key]));
      const el = H.lineAt(); if (el) { el.hidden = true; el.textContent = ''; }
      // the next page may read what this one is sending: it waits for that, though not for long
      await Promise.race([Promise.all(L.map(letGo)), new Promise(x => setTimeout(x, 2500))]); }
    function letGo(M) { const r = read(M.key); if (!r) return; write(r); delete TOOK[M.key];
      return flush(M.key).then(() => settle(M.key)); }
    // a visit has ended: its line is asked for until it is written (the page was closed, or there was no signal)
    async function settle(key) { const r = read(key); if (!r || !r.ends || ON.has(key) || K.pending(r) || H.offline()) return; const v = r.ends; let q; try { q = await KINDS[r.kind].settle(r.id, v); } catch (e) { q = { error: e }; } const x = read(key); if (x && x.ends === v && !(q && q.error)) { delete x.ends; write(x); } }
    function start() {
      document.addEventListener('visibilitychange', () => document.visibilityState === 'hidden' ? away() : back()); window.addEventListener('pagehide', away); window.addEventListener('pageshow', back);
      window.addEventListener('online', sync); window.addEventListener('offline', () => ON.forEach((M, k) => paint(k)));
      document.addEventListener('input', () => soonWords()); setInterval(() => { if (W && !W.paused && (W.mine.size || W.left.length || H.dirty())) wordsKeep(); }, 1500);
      ['pointerdown', 'keydown'].forEach(t => document.addEventListener(t, e => { if (e.isTrusted) HANDS = Date.now(); }, true)); document.addEventListener('click', () => { if (wordsT) wordsKeep(); }, true);   // on the device before a button does anything with the page
      // a box drawn again by its page with his words still in it is the same box
      document.addEventListener('focusin', e => { const el = e.target; if (!W || !el.matches || !el.matches(TEXTY) || !H.root().contains(el)) return; const q = nameOf(el), m = W.mine.get(q); if (m && m.el !== el && el.value === ((read(W.key) || { v: {} }).v[q])) m.el = el; });
      let locked = false; setInterval(() => { const l = H.locked(); if (l && !locked) cutNow(Date.now()).forEach(banner); locked = l; }, 2000); setInterval(sync, 20000);
      window.addEventListener('storage', e => ON.forEach((M, key) => { if (e.key !== full(key)) return; const r = read(key); if (!r) return; if (!M.page) Object.keys(M.els).forEach(f => { if (M.els[f] !== document.activeElement) put(M.els[f], K.shown(r, f)); }); paint(key); }));   // another tab on this device shares the record
    }

    /* ── every other page with a Save of its own (a phone number, About, a message, legal wording): what is typed there and not saved ──
       Kept on this device under the page's address, and put back when that page is next open. Nothing is ever sent from here. A box goes from here
       only when TYPED says it has been saved (unsaved-core.js, let), when he has undone it or cancelled it, or when he lets it go: never because
       the page was drawn again. A box is put back only as the page opens, before he has touched it, and only where it is plainly the same one: the
       same name, the same label, in the same record's form (whoOf), holding what it held, and not in a form that is put away until he picks who it is for,
       nor one named only by its place in a list (part 2, owner 3), where another may stand by then. Otherwise his words are shown for him to copy. A tick or a choice
       can set something off on its page, so none is ever made for him: what he had chosen is shown the same way.
       W, the page he is on: mine: the boxes typed in here, by name, with the box itself; left: words not in a box now, shown to him. What is in
       the record and in neither is another tab's, and is left alone */
    let W = null, SINCE = 0, HANDS = 0;   // SINCE: when this page began to open or be drawn again. HANDS: his last tap or key
    const TEXTY = 'textarea, input:not([type]), input[type="text"], input[type="tel"], input[type="email"], input[type="url"], input[type="number"], input[type="date"], input[type="time"]';
    const all_ = q => { try { return $$(q, H.root()); } catch (_) { return []; } }, cutCard = key => $(`[data-kpcut="${CSS.escape(key)}"]`), squash = t => String(t || '').replace(/\s+/g, ' ').trim().slice(0, 80);
    function nameOf(el) {
      let q = '';
      if (el.id) q = '#' + CSS.escape(el.id);
      else { const d = [...el.attributes].filter(a => /^(data-|name$)/.test(a.name) && a.value && a.value.length < 80 || (a.name === 'value' && /^(radio|checkbox)$/.test(el.type))); if (d.length) q = el.tagName.toLowerCase() + d.map(a => `[${a.name}="${CSS.escape(a.value)}"]`).join(''); }
      return q && all_(q).length === 1 ? q : '';
    }
    // what the box is called, and what it is under: whose form it is (data-kpfor), or the heading nearest above it
    const saysOf = el => { const l = (el.id && $(`label[for="${CSS.escape(el.id)}"]`)) || el.closest('label'); return squash((l ? l.textContent : '') || el.getAttribute('aria-label') || el.placeholder); };
    function underOf(el) { const w = el.closest('[data-kpfor]'); if (w) return squash(w.dataset.kpfor); const R = H.root();
      for (let a = el.parentElement; a && a !== R; a = a.parentElement) { const h = [...a.children].filter(x => /^(H2|H3|H4|SUMMARY|LEGEND)$/.test(x.tagName) && (x.compareDocumentPosition(el) & 4)).pop(); if (h) return squash(h.textContent); } return ''; }
    // whose box it is: the record its form is for, by data-kpid (an id), or the ids forms already carry, or data-kpfor. With none of those, the heading
    // it is under. A box by the same name in another record's form is never the same box
    const FORMS = '[data-kpid], [data-kpfor], [data-lead], [data-for], [data-pc]', whoSays = el => { const l = []; for (let a = el.closest(FORMS); a; a = a.parentElement && a.parentElement.closest(FORMS)) { const d = a.dataset; l.push(d.kpid || d.lead || d.for || d.pc || d.kpfor || ''); } return l.join('/'); }, whoOf = el => whoSays(el) || 'under ' + underOf(el);
    const counted = q => /\d[a-z]{0,2}("\])?$/.test(q) && !/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}("\])?$/i.test(q.replace(/\\3(\d) /g, '$1'));   // not a record's own id
    const mayKeep = el => el.matches(TEXTY) && !el.closest('[data-nokeep]') && !/one-time-code|password|cc-/.test(el.getAttribute('autocomplete') || '');
    const heldBy = el => [...ON.values()].some(M => !M.words && KINDS[M.o.kind].local && Object.values(M.els).some(x => x.contains(el)));
    // OLD: a name no box answers to, so what is under it is shown to him and never put into a box
    const OLD = 'was:', NAMED = new WeakMap(), HOME = new WeakMap(), WROTE = new WeakMap(), chosen = el => el.tagName === 'SELECT' ? [...el.selectedOptions].map(o => o.textContent.trim()).filter(Boolean).join(', ') : el.type === 'checkbox' ? (el.checked ? 'Ticked' : 'Not ticked') : el.type === 'radio' ? (el.checked ? 'Chosen' : 'Not chosen') : '';
    // what is typed here and not saved: the boxes that can be kept (L), those undone or cancelled (off), and how many can't be kept (no)
    function typedHere(turning) {
      const L = {}, off = new Set(); let no = 0, held = 0; if (!H.dirty()) return { L, off, no, held };
      H.typed(turning).forEach(b => {
        const el = b.el; if (b.off) { const q = NAMED.get(b.first); if (q) off.add(q); return; }
        if (!el) { if (!NAMED.get(b.first)) no++; return; }   // drawn away: what was kept of it stays kept
        if (heldBy(el)) { held++; return; } if (W.not && W.not.get(b.first) === b.value) return;
        if (b.choice && el.tagName === 'SELECT' && !chosen(el)) off.add(nameOf(el));   // set back to blank: what he had chosen isn't his choice now
        const says = saysOf(el); if (b.choice ? !chosen(el) || !says : !mayKeep(el)) { no++; return; }
        const q = nameOf(el) || NAMED.get(b.first) || `${OLD}${says || 'A box'} ${all_('input, textarea, select').indexOf(el)}`; NAMED.set(b.first, q); HOME.set(b.first, W.key);
        L[q] = { el, first: b.first, says, under: underOf(el), who: whoOf(el), when: b.when, base: b.choice ? '' : b.base, value: b.choice ? chosen(el) : b.value, choice: b.choice };
      });
      // only a choice made, and no words: there is nothing worth copying, so it isn't kept, and leaving asks as it always has
      const qs = Object.keys(L); if (qs.length && qs.every(q => L[q].choice)) return { L: {}, off, no: no + qs.length, held };
      return { L, off, no, held };
    }
    // shown for him to copy, until the box holds just that (he, or the page, has put it back), or he lets it go
    const inBox = (r, q) => { const l = all_(q.split(OLD).join('')), el = l.length === 1 ? l[0] : null; return !!el && W.was.get(q) !== el && saysOf(el) === (r.says || {})[q] && whoOf(el) === (r.who || {})[q] && ((r.choice || {})[q] ? chosen(el) : el.value) === r.v[q]; };
    const PARTS = ['v', 'srv', 'base', 'says', 'under', 'who', 'choice'], takeOut = (r, q) => PARTS.forEach(k => { if (r[k]) delete r[k][q]; });
    // a box's words and whose they are, together: the same words typed for two records are two things
    const mark = (v, who) => v + '\u0000' + (who || ''), markOf = (r, x) => mark(r.v[x], (r.who || {})[x]), bareOf = x => x.split(OLD).join('');
    // what was saved, undone or cancelled goes, from its box or from beside it (but: a box he has typed in since). What another tab has put there stays
    const letWords = (r, q, marks, but) => Object.keys(r.v).forEach(x => { if (bareOf(x) === bareOf(q) && !(but && x === q) && marks.includes(markOf(r, x))) takeOut(r, x); });
    const aside = (r, q) => { let n = OLD + q; while (n in r.v) n = OLD + n; PARTS.forEach(k => { if (r[k] && q in r[k]) { r[k][n] = r[k][q]; delete r[k][q]; } }); return n; };
    const wordsOn = () => { const M = { o: { kind: 'page', id: W.path, top: '' }, key: W.key, page: true, words: true, typing: null, typedAt: 0, lastBox: '', els: {}, scan: () => wordsKeep(), box: q => all_(q)[0] }; ON.set(W.key, M); return M; };
    const cutHere = r => { const M = ON.get(W.key); K.cut(r, (M && M.typedAt) || r.at || Date.now(), (M && M.lastBox) || ''); };
    const dress = r => Object.assign(r, { kind: 'page', id: W.path, path: W.path, name: (W.turned || keyOf(H.path()) !== W.key ? '' : H.title()) || r.name, says: r.says || {}, under: r.under || {}, who: r.who || {}, choice: r.choice || {} });
    // older words of his for a box of this page that now holds others (Questions before we meet, once a file is chosen): kept with the page, and shown on
    // its card each time it opens, until he lets them go. false: they aren't kept, and the page has to show them itself
    function wordsAside(q, v) {
      if (!W || W.paused || !H.on() || keyOf(H.path()) !== W.key) return false; const el = all_(q)[0]; if (!el) return false; merge();
      const r = dress(read(W.key) || K.recNew(W.key, {})); let n = OLD + q; while (n in r.v && r.v[n] !== v) n = OLD + n;
      r.v[n] = v; r.srv[n] = ''; r.says[n] = saysOf(el); r.under[n] = underOf(el); r.who[n] = whoOf(el); if (el.tagName === 'SELECT') r.choice[n] = 1; r.base = Object.assign({}, r.srv); r.at = Date.now();
      if (!r.cut) K.cut(r, r.at, ''); write(r); W.left = [...new Set(W.left.concat(n))]; if (!ON.get(W.key)) wordsOn(); banner(W.key); paint(W.key); return !MEM[full(W.key)];
    }
    // brings the record up to what is on the page now, and writes it. Says how many boxes can't be kept
    function merge(turning) {
      if (keyOf(H.path()) === W.key) W.path = H.path(); const { L, off, no, held } = typedHere(turning), old = read(W.key), r = old || K.recNew(W.key, {}), was = JSON.stringify([r.v, r.srv]);
      dress(r);
      Object.keys(L).forEach(q => { const m = W.mine.get(q), n = L[q];
        const same = (m && m.el === n.el) || W.was.get(q) === n.el, its = mark(n.value, n.who);
        if (q in r.v && markOf(r, q) !== its && !(same && markOf(r, q) === W.wrote.get(q))) { const k = aside(r, q); W.left = W.left.filter(x => x !== q).concat(k); }   // another record's box by the same name, words from before, or what another tab has put here since
        W.left = W.left.filter(x => x !== q); W.mine.set(q, { el: n.el }); r.v[q] = n.value; if (n.base != null) W.unk.delete(q); else if (!(q in r.srv)) W.unk.add(q); r.srv[q] = n.base == null ? (r.srv[q] || '') : n.base; r.says[q] = n.says; r.under[q] = n.under; r.who[q] = n.who; W.wrote.set(q, its); WROTE.set(n.first, its); if (n.choice) r.choice[q] = 1; else delete r.choice[q];
        letWords(r, q, [its], true); });   // the very same words, back in their box
      W.done.forEach((t, q) => letWords(r, q, q in L ? [t] : [t, W.wrote.get(q)], q in L)); off.forEach(q => letWords(r, q, [W.wrote.get(q)], q in L));
      W.mine.forEach((m, q) => { if (q in L) return; const there = m.el.isConnected && H.root().contains(m.el);
        if (W.done.has(q) || off.has(q) || (!H.dirty() && there)) { W.mine.delete(q); letWords(r, q, [W.wrote.get(q)]); if (q in r.v) W.left.push(q); }   // saved, undone, cancelled, or the page says all of it is saved
        else if (!there) { W.mine.delete(q); if (r.v[q]) W.left.push(q); else takeOut(r, q); } });
      W.done.clear(); W.left = [...new Set(W.left)].filter(q => { if (!(q in r.v)) return false; if (!inBox(r, q)) return true; takeOut(r, q); return false; });
      if (!K.pending(r)) { if (old) gone(W.key); }
      else { if (W.left.length && !r.cut) K.cut(r, r.at || Date.now(), ''); if (!old || was !== JSON.stringify([r.v, r.srv])) { r.base = Object.assign({}, r.srv); r.at = Date.now(); } write(r); }
      return { L, no, held };
    }
    // writes what is typed here now, and says so on the page. true: every unsaved word on the page is on the device
    function wordsKeep() {
      clearTimeout(wordsT); wordsT = 0; if (!W || W.paused || !H.on()) return false; if (keyOf(H.path()) !== W.key) { moved(); return false; }
      const left = W.left.join(), { L, no, held } = merge(), qs = Object.keys(L).sort((a, b) => L[b].when - L[a].when);
      if (!W.mine.size && !W.left.length) { if (ON.delete(W.key)) { const c = cutCard(W.key); if (c) c.remove(); paint(''); } return !no && held > 0; }
      const M = ON.get(W.key) || wordsOn(); if (qs.length) { M.lastBox = qs[0]; M.typedAt = Math.max(M.typedAt, L[qs[0]].when); }
      // a card drawn before he typed is drawn again: its Let it go would now take the newer words too
      const card = cutCard(W.key); if (left !== W.left.join() || (W.left.length && (!card || !$('[data-kpold]', card) !== !W.mine.size))) banner(W.key); paint(W.key); return !no && !MEM[full(W.key)];
    }
    const keyOf = path => 'page:' + path.replace(/^(people\/[^/]+)\/goals\/.*$/, '$1') + H.sub(path), begin = path => { W = { key: keyOf(path), path, mine: new Map(), was: new Map(), wrote: new Map(), unk: new Set(), left: [], done: new Map(), turned: false, paused: false, not: null }; };
    function wordsOpen(path) {
      const same = W && W.key === keyOf(path) && !W.paused, not = same && W.fresh ? W.not : null; if (same && !W.turned && !W.fresh) return; wordsLeave(true); if (!H.on() || !H.keeps(path)) return; begin(path); W.not = not;
      const r = read(W.key); if (!r || !K.pending(r)) return;
      W.left = Object.keys(r.v); if (!r.cut) { K.cut(r, r.at || Date.now(), ''); write(r); } putBack(true);
      [400, 1200, 2500].forEach(ms => { const w = W; setTimeout(() => { if (W === w && !W.paused) putBack(); }, ms); });
    }
    // as the page opens, and for the moment after while it finishes drawing; never once he has touched it, when a form that opens may be another's
    function putBack(first) {
      const r = read(W.key); if (!r || !W.left.length) return; const n = W.left.length;
      if (HANDS <= SINCE) W.left = W.left.filter(q => {
        const l = q in r.v ? all_(q) : [], el = l.length === 1 ? l[0] : null; if (!el || (r.choice || {})[q] || !mayKeep(el) || saysOf(el) !== (r.says || {})[q] || whoOf(el) !== ((r.who || {})[q] || '') || (!whoSays(el) && (el.closest('[hidden]') || counted(q))) || (el.value || '') !== (r.srv[q] || '')) return true;
        W.mine.set(q, { el }); W.wrote.set(q, markOf(r, q)); el.dispatchEvent(new InputEvent('beforeinput', { bubbles: true })); el.value = r.v[q]; el.dispatchEvent(new Event('input', { bubbles: true })); return false; });
      if (n === W.left.length && !first) return;
      const M = ON.get(W.key) || wordsOn(); if (!r.cut.f || W.left.includes(r.cut.f)) { r.cut.f = Object.keys(r.v).find(q => !W.left.includes(q)) || ''; write(r); }
      M.lastBox = r.cut.f; banner(W.key); if (first) cutTo(W.key, M.o); paint(W.key);
    }
    // the page is about to be drawn again, or another in its place: what isn't saved is no longer in a box of this page
    function wordsTurn() { SINCE = Date.now(); if (!W || !H.on()) return; if (!W.paused) { if (keyOf(H.path()) !== W.key) return moved(); merge(true); } W.mine.forEach((m, q) => W.was.set(q, m.el)); W.left = [...new Set(W.left.concat([...W.mine.keys()]))]; W.mine.clear(); W.paused = false; W.turned = true; const r = read(W.key); if (r && W.left.length) { cutHere(r); write(r); } }
    // the page has given itself a new address (a new record, once saved): what is still unsaved stays under the old one, and it starts afresh.
    // What is in the boxes now belongs to the old address until he types in them again
    function moved() { merge(); const r = read(W.key), not = new WeakMap(); if (r && (W.mine.size || W.left.length)) { cutHere(r); write(r); } H.typed().forEach(b => not.set(b.first, b.value)); ON.delete(W.key); const c = cutCard(W.key); if (c) c.remove(); W = null; paint(''); const p = H.path(); if (H.keeps(p)) { begin(p); W.not = not; W.fresh = true; } }
    // a box has been saved. One kept under the address the page had before is taken from there
    function wordsSaved(el) { const q = NAMED.get(el), k = HOME.get(el); if (!q || !k) return; if (W && W.key === k && !W.paused) { W.done.set(q, WROTE.get(el)); soonWords(); return; } const r = read(k); if (r) { letWords(r, q, [WROTE.get(el)]); if (K.pending(r)) write(r); else gone(k); } }
    // he is going: every unsaved word is on the device, and stays there whatever the page does next. If he stays after all, typing takes it up again
    function wordsGo() { if (!wordsKeep()) return false; const r = read(W.key); if (r && W.mine.size) { cutHere(r); write(r); W.paused = true; } return true; }
    function wordsLeave(open) { if (!open) SINCE = Date.now(); if (!W) return; if (!W.paused && H.on()) { merge(); const r = read(W.key); if (r && K.pending(r) && (W.mine.size || W.left.length)) { cutHere(r); write(r); } } ON.delete(W.key); const c = cutCard(W.key); if (c) c.remove(); W = null; }
    // his "Let it go": every box as it was, and nothing of this page's kept
    function wordsDrop(key) {
      const r = read(key); if (!r || !W || W.key !== key) return; const mine = [...W.mine.entries()], left = W.left; W.left = []; W.mine.clear();
      mine.forEach(([q, m]) => { if (m.el.isConnected && !(r.choice || {})[q] && m.el.value === r.v[q] && !W.unk.has(q)) { m.el.value = r.srv[q] || ''; m.el.dispatchEvent(new Event('input', { bubbles: true })); } });
      mine.map(x => x[0]).filter(q => !(q in r.v) || markOf(r, q) === W.wrote.get(q)).concat(left).forEach(q => takeOut(r, q)); ON.delete(key); if (K.pending(r)) { r.cut = null; write(r); } else gone(key); const c = cutCard(key); if (c) c.remove(); paint(''); H.letGo();
    }
    // what couldn't go back in its own box, for him to copy
    const leftHTML = r => W && W.key === r.key ? W.left.map(q => `<p class="small"><b>${esc(labelOf(r, q))}</b></p><p class="kp-other" translate="no">${esc(r.v[q])}</p>`).join('') : '';
    KINDS.page = { local: true, field: (f, r) => { const s = (r.says || {})[f] || 'A box', u = (r.under || {})[f]; return { label: u && u !== s ? `${u}: ${s}` : s }; } };

    /* ── Home ── */
    function home() {
      const box = $('#pKeep'); if (!box) return 0; const L = all().filter(r => r.cut || K.pending(r)).sort((a, b) => ((b.cut || {}).at || b.at || 0) - ((a.cut || {}).at || a.at || 0));
      box.innerHTML = L.length ? `<h3 class="kp-h">Part way through</h3><ul class="needs">${L.map(r => `<li data-kp="${esc(r.key)}"><div class="what"><strong translate="no">${esc(r.name || 'A page')}</strong><span class="small">${esc(K.clashes(r).length ? 'Changed on two devices. Choose which to keep' : r.err ? 'Not saved: ' + r.err : r.cut ? `You were interrupted at ${when(r.cut.at)}. Your words are kept` : 'Kept on this device, not saved yet')}</span></div><span class="needbtns">${H.plink(r.path, 'Carry on', 'btn ghost rowgo')}${r.cut && !K.pending(r) ? '<button class="btn link" type="button" data-kpfin>It\'s finished</button>' : ''}</span>${r.err || KINDS[r.kind].local && K.pending(r) ? `<details class="kp-lost"><summary>What you typed</summary>${K.waiting(r).map(f => `<p class="small"><b>${esc(labelOf(r, f))}</b></p><p class="kp-other" translate="no">${esc((fld(r, f).say || String)(r.v[f] == null ? '' : r.v[f]))}</p>`).join('')}<button class="btn link" type="button" data-kpgone>Let it go</button></details>` : ''}</li>`).join('')}</ul>` : '';
      $$('.rowgo', box).forEach(a => a.addEventListener('click', () => { JUMP = a.closest('[data-kp]').dataset.kp; }));   // straight to where he was, not the top of the page
      $$('[data-kpfin]', box).forEach(b => b.addEventListener('click', () => { const key = b.closest('[data-kp]').dataset.kp, r = read(key); if (r) { K.finished(r); write(r); } home(); H.counted(); }));
      // what can't be saved any more (the lead has gone, the person was joined to another): his words to copy, and a way to be rid of them
      $$('[data-kpgone]', box).forEach(b => b.addEventListener('click', () => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = 'Tap again to remove these words'; return; } gone(b.closest('[data-kp]').dataset.kp); home(); H.counted(); }));
      return L.length;
    }
    // sent: the words as they went, where the database tidies them (a link, a trimmed line): a box still holding those is saved, not changed since
    const saved = (k, id, srv, sent) => { const key = `${k}:${id}`, r = read(key); if (!r) return; Object.keys(srv).forEach(f => { r.srv[f] = srv[f]; if (!(f in r.v)) return; if (K.same(r.v[f], srv[f]) || (sent && K.same(r.v[f], sent[f]))) delete r.v[f]; else r.base[f] = srv[f]; }); r.bad = {}; r.other = {}; r.open = {}; if (!K.pending(r)) { r.cut = null; const M = ON.get(key); if (M) M.typedAt = 0; } write(r); banner(key); paint(key); };
    // words waiting under one kind go to another, where his Save sends them (a draft someone else can see now)
    const hand = (a, b, id) => { const x = read(`${a}:${id}`); if (!x || !K.pending(x)) return; const y = read(`${b}:${id}`) || K.recNew(`${b}:${id}`, {}); Object.assign(y, { kind: b, id, name: y.name || x.name, path: y.path || x.path, at: x.at }); Object.keys(x.v).forEach(f => { if (f in y.v) return; y.v[f] = x.v[f]; y.base[f] = x.base[f]; }); y.cut = y.cut || x.cut || { at: x.at || Date.now(), f: '' }; write(y); ON.delete(x.key); clearTimeout(T[x.key]); gone(x.key); };
    // some of a local record's boxes are done with: saved by the page's own button, or cancelled
    const forget = (k, id, fs) => { const key = `${k}:${id}`, r = read(key), M = ON.get(key); if (!r) return; fs.forEach(f => ['v', 'base', 'open', 'other', 'bad', 'tried'].forEach(p => { delete r[p][f]; })); if (!K.pending(r)) { r.cut = null; if (M) M.typedAt = 0; } write(r); banner(key); paint(key); };
    // the boxes of a record still waiting to be saved, with what they are called and why one can't be used; and the box he was cut off in
    const left = (k, id) => { const r = read(`${k}:${id}`); return r ? K.waiting(r).map(f => ({ f, label: labelOf(r, f), why: r.bad[f] || '', two: f in r.other })) : []; }, cutAt = (k, id) => ((read(`${k}:${id}`) || {}).cut || {}).f || '';
    return { left, cutAt, wordsOpen, wordsGo,
      // for the browser's own question as the page closes
      wordsKept: () => wordsKeep(), wordsAside, wordsTurn,
      // Buyer-safe has gone on or off: the card with his words is taken out of the page, or put back
      wordsHush: () => { const M = W && ON.get(W.key); if (!M) return; if (H.hushed()) { if (cutCard(W.key)) banner(W.key); } else if (M.hushed) { M.hushed = false; banner(W.key); } },
      wordsSaved, whoSays, wordsLeft: () => W ? W.left.length : 0, wordsLeave: () => wordsLeave(), hand, put: saved, forget, jump: k => { const r = JUMP && read(JUMP); return r && r.kind === k ? r : null; }, held: (k, id) => { const r = read(`${k}:${id}`); return r ? Object.assign({}, r.srv, r.v) : {}; }, began: (k, id) => { const r = read(`${k}:${id}`); return r && K.pending(r) ? r.base : null; }, peek: (k, id) => { const r = read(`${k}:${id}`); return r && K.pending(r) ? r.v : null; }, clash: (k, id) => { const r = read(`${k}:${id}`); return r ? K.clashes(r).length : 0; }, kind: (k, d) => { KINDS[k] = d; }, mount, leave, home, start, sync, flushAll: () => { ON.forEach(M => { if (M.page) M.scan('click'); }); return Promise.all([...ON.keys()].map(flush)); }, drop: (k, id) => { const key = `${k}:${id}`; ON.delete(key); clearTimeout(T[key]); gone(key); paint(key); }, waiting: () => all().filter(K.pending).length, has: (k, id) => ON.has(`${k}:${id}`), count: () => all().filter(r => r.cut || K.pending(r)).length };
  };
})();
