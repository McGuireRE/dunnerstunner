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
    function write(r) { const k = full(r.key); try { if (K.idle(r) && !ON.has(r.key) && !r.ends) localStorage.removeItem(k); else localStorage.setItem(k, JSON.stringify(r)); delete MEM[k]; } catch (_) { MEM[k] = r; } }   // a full or blocked store: this tab's memory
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
    const cutTo = (key, o) => { if (JUMP !== key) return; JUMP = ''; const c = $(`[data-kpcut="${CSS.escape(key)}"]`) || $('[data-kpclash]') || $(o.slot); setTimeout(() => { if (c && c.isConnected) c.scrollIntoView({ block: 'center' }); }, 60); };
    // a page of parts: one watch on the whole of it
    function parts(o) {
      const key = `${o.kind}:${o.id}`, old = read(key), again = ON.get(key), M = { o, key, typing: null, typedAt: again ? again.typedAt : 0, lastBox: again ? again.lastBox : '', els: {}, page: true };
      const r = K.opened(old || K.recNew(key, {}), o.srv, again && old ? old.visit : H.uid()); Object.assign(r, { kind: o.kind, id: o.id, name: o.name || r.name, path: o.path || r.path }); ON.set(key, M); write(r);
      M.last = o.read(); { const at = typeof o.at === 'function' ? o.at() : o.at; Object.keys(at).forEach(f => { const el = typeof at[f] === 'string' ? $(at[f]) : at[f]; if (el) M.els[f] = el; }); }
      const scan = ev => { if (!M.root.isConnected || ON.get(key) !== M) return; const now = o.read(), x = read(key) || r; Object.keys(M.last).forEach(f => { if (!(f in now)) now[f] = null; });   // a part he has taken out altogether
        const L = Object.keys(now).filter(f => !K.same(now[f], M.last[f])); if (o.seen) o.seen(); if (!L.length) return;
        x.soft = x.soft || {}; Object.keys(now).filter(f => !L.includes(f) && o.bare !== true && K.blank(K.shown(x, f)) && !K.blank(now[f]) && !(o.bare || []).includes(f)).forEach(f => { K.edit(x, f, now[f], Date.now()); x.soft[f] = 1; });
        M.last = now; M.typedAt = Date.now(); M.lastBox = L[L.length - 1]; M.typing = ev === 'input' ? M.lastBox : null; delete TOOK[key];
        L.forEach(f => { K.edit(x, f, now[f], M.typedAt); delete x.soft[f]; }); write(x); paint(key); if (!M.typing || typeOf(x, M.typing) === 'words') soon(key, ev === 'input' ? 1500 : 250); };
      // (after the page's own answer to a tap: taking a part away makes the box in it report a change half way through)
      M.root = $(o.area); if (!KINDS[o.kind].local) M.root.setAttribute('data-nodirty', '');
      M.root.addEventListener('input', () => scan('input')); M.root.addEventListener('change', () => setTimeout(() => scan('change'), 0)); M.root.addEventListener('click', () => setTimeout(() => scan('click'), 0)); M.scan = scan;
      M.root.addEventListener('focusout', () => { const x = read(key); M.typing = null; if (x && K.pending(x)) soon(key, 250); });
      frame(M); banner(key); clashDraw(key); cutTo(key, o); paint(key); if (K.pending(r)) soon(key, 200);
      if (again && again.last && (o.carry === undefined ? KINDS[o.kind].local : o.carry)) { M.last = again.last; scan('draw'); }   // drawn again by its own page, with what he has just added or taken away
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
      if (!M || !r || !r.cut) return; const s = $(M.o.slot), top = M.words ? H.under() : M.o.top ? $(M.o.top) : s && (s.closest('details') || s.closest('section')); if (!top) return;
      top.insertAdjacentHTML('beforebegin', `<div class="card warnc tight kp-cut" data-kpcut="${esc(key)}" role="status"><p class="small"><b>You were part way through this at ${esc(when(r.cut.at))}.</b> ${KINDS[r.kind].local ? 'Everything you typed is here, but it isn\'t saved yet.' : 'Everything you typed is here. Carry on, or say it\'s finished.'}</p><div class="toolbar"><button class="btn ghost" type="button" data-kpgo>Carry on</button>${KINDS[r.kind].local ? '' : '<button class="btn ghost" type="button" data-kpfin>It\'s finished</button>'}${M.words ? '<button class="btn ghost" type="button" data-kpdrop>Let it go</button>' : ''}</div>${M.words ? leftHTML(r) : ''}</div>`);
      { const d = $('[data-kpdrop]', $(`[data-kpcut="${CSS.escape(key)}"]`)); if (d) d.addEventListener('click', () => { if (d.dataset.sure !== '1') { d.dataset.sure = '1'; d.textContent = 'Tap again to remove these words'; return; } wordsDrop(key); }); }
      const el = M.words ? (r.cut.f ? M.box(r.cut.f) : null) : M.els[r.cut.f], c = $(`[data-kpcut="${CSS.escape(key)}"]`), l = el && !M.page && el.id && $(`label[for="${el.id}"]`); if (l) l.insertAdjacentHTML('beforeend', '<span class="kp-here">You were here</span>');
      $('[data-kpgo]', c).addEventListener('click', () => { const d = top.closest('details'); if (d) d.open = true; if (M.words) for (let x = el; x; x = x.parentElement) if (x.tagName === 'DETAILS') x.open = true; if (el) { el.scrollIntoView({ block: M.page && el.offsetHeight > innerHeight * .6 ? 'start' : 'center' }); const b = M.page && !el.matches('input, textarea, select') ? $('input, textarea, select', el) : el; if (b) b.focus({ preventScroll: true }); } });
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
    let wordsT = 0; const soonWords = () => { wordsAgain(); clearTimeout(wordsT); wordsT = setTimeout(wordsKeep, 350); };
    function away() { if (!H.on() || hid) return; wordsKeep(); const t = Date.now(); hid = { t, keys: cutNow(t) }; ON.forEach((M, key) => { clearTimeout(T[key]); flush(key); }); }
    function back() { const h = hid; hid = null; if (!h) return; const quick = Date.now() - h.t < AWAY; h.keys.forEach(key => { if (quick) { const r = read(key); if (r) { K.finished(r); write(r); } } else banner(key); }); sync(); }
    async function leave() { wordsLeave(); ON.forEach(M => { if (M.page) M.scan('click'); }); const L = [...ON.values()]; if (!L.length) return; hid = null; ON.clear(); L.forEach(M => clearTimeout(T[M.key]));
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
      document.addEventListener('input', () => soonWords()); setInterval(() => { if (W && (ON.has(W.key) || H.dirty())) wordsKeep(); }, 1500);
      let locked = false; setInterval(() => { const l = H.locked(); if (l && !locked) cutNow(Date.now()).forEach(banner); locked = l; }, 2000); setInterval(sync, 20000);
      window.addEventListener('storage', e => ON.forEach((M, key) => { if (e.key !== full(key)) return; const r = read(key); if (!r) return; if (!M.page) Object.keys(M.els).forEach(f => { if (M.els[f] !== document.activeElement) put(M.els[f], K.shown(r, f)); }); paint(key); }));   // another tab on this device shares the record
    }

    /* ── every other page with a Save of its own (a phone number, About, a message, legal wording): what is typed there and not saved ──
       Kept on this device under the page's address, and put back when that page is next open. Nothing is ever sent from here. Which boxes are still
       unsaved is TYPED's to say (unsaved-core.js), so a box goes from here as soon as the page has saved it. A box is put back only where it is plainly
       the same one: the same name, the same label, holding what it held. Otherwise his words are shown for him to copy. A tick or a choice can set
       something off on its page, so none is ever made for him: what he had chosen is shown the same way */
    let W = null;
    const TEXTY = 'textarea, input:not([type]), input[type="text"], input[type="tel"], input[type="email"], input[type="url"], input[type="number"], input[type="date"], input[type="time"]';
    const all_ = q => { try { return $$(q, H.root()); } catch (_) { return []; } }, cutCard = key => $(`[data-kpcut="${CSS.escape(key)}"]`);
    function nameOf(el) {
      let q = '';
      if (el.id) q = '#' + CSS.escape(el.id);
      else { const d = [...el.attributes].filter(a => /^(data-|name$)/.test(a.name) && a.value && a.value.length < 80 || (a.name === 'value' && /^(radio|checkbox)$/.test(el.type))); if (d.length) q = el.tagName.toLowerCase() + d.map(a => `[${a.name}="${CSS.escape(a.value)}"]`).join(''); }
      return q && all_(q).length === 1 ? q : '';
    }
    const saysOf = el => { const l = (el.id && $(`label[for="${CSS.escape(el.id)}"]`)) || el.closest('label'); return ((l ? l.textContent : '') || el.getAttribute('aria-label') || el.placeholder || '').replace(/\s+/g, ' ').trim().slice(0, 80); };
    const mayKeep = el => el.matches(TEXTY) && !el.closest('[data-nokeep]') && !/one-time-code|password|cc-/.test(el.getAttribute('autocomplete') || '');
    const heldBy = el => [...ON.values()].some(M => !M.words && KINDS[M.o.kind].local && Object.values(M.els).some(x => x.contains(el)));
    // what is typed here and not saved: the words that can be kept (L), and how many boxes can't be (no)
    function typedHere() {
      const L = {}; let no = 0; if (!H.dirty()) return { L, no };
      H.typed().forEach(b => {
        const el = b.el || b.first; if (b.el && heldBy(b.el)) return; let q = NAMED.get(b.first);
        if (b.el) {
          const says = saysOf(el); if (b.choice ? !chosen(el) || !says : !mayKeep(el)) { no++; return; }
          q = nameOf(el) || q || `${OLD}${says || 'A box'} ${all_('input, textarea, select').indexOf(el)}`; NAMED.set(b.first, q); W.seen[q] = says;
        }
        if (!q) { no++; return; } L[q] = { when: b.when, base: b.choice ? '' : b.base, value: b.choice ? (b.el ? chosen(el) : (L[q] || {}).value || '') : b.value, choice: b.choice };
        if (b.choice && !L[q].value) { delete L[q]; no++; }
      });
      // only a choice made, and no words: there is nothing worth copying, so it isn't kept, and leaving asks as it always has
      const qs = Object.keys(L); if (qs.length && qs.every(q => L[q].choice)) return { L: {}, no: no + qs.length };
      return { L, no };
    }
    // OLD: a name no box answers to, so what is under it is shown to him and never put into a box
    const OLD = 'was:', NAMED = new WeakMap(), chosen = el => el.tagName === 'SELECT' ? [...el.selectedOptions].map(o => o.textContent.trim()).filter(Boolean).join(', ') : el.type === 'checkbox' ? (el.checked ? 'Ticked' : 'Not ticked') : el.type === 'radio' ? (el.checked ? 'Chosen' : 'Not chosen') : '';
    // shown for him to copy, until the box holds just that (he has put it in himself), or he lets it go
    const stillLeft = (r, q) => { const l = all_(q.split(OLD).join('')), el = l.length === 1 ? l[0] : null; return !(el && saysOf(el) === (r.says || {})[q] && ((r.choice || {})[q] ? chosen(el) : el.value) === r.v[q]); };
    const wordsOn = () => { const M = { o: { kind: 'page', id: W.path, top: '' }, key: W.key, page: true, words: true, typing: null, typedAt: 0, lastBox: '', els: {}, scan: () => wordsKeep(), box: q => all_(q)[0] }; ON.set(W.key, M); return M; };
    const wordsGone = key => { ON.delete(key); gone(key); const c = cutCard(key); if (c) c.remove(); paint(''); };
    function wordsOpen(path) {
      W = null; if (!H.on() || !H.keeps(path)) return; const key = 'page:' + path, r = read(key); W = { key, path, seen: {}, left: [] };
      if (!r || !K.pending(r)) return;
      W.left = Object.keys(r.v); if (!r.cut) { r.cut = { at: r.at || Date.now(), f: '' }; write(r); } putBack(true);
      [400, 1200, 2500].forEach(ms => { const w = W; setTimeout(() => { if (W === w) putBack(); }, ms); });
    }
    // the page as it opens, and for the moment after while it finishes drawing. A box drawn later (another form opened) is never filled in: it may be another's
    function putBack(first) {
      const r = read(W.key); if (!r || !W.left.length) return; const n = W.left.length;
      W.left = W.left.filter(q => {
        const l = all_(q), el = l.length === 1 ? l[0] : null; if (!el || (r.choice || {})[q] || el === document.activeElement || !mayKeep(el) || saysOf(el) !== (r.says || {})[q] || (el.value || '') !== (r.srv[q] || '')) return true;
        W.seen[q] = r.says[q]; el.dispatchEvent(new InputEvent('beforeinput', { bubbles: true })); el.value = r.v[q]; el.dispatchEvent(new Event('input', { bubbles: true })); return false; });
      if (n === W.left.length && !first) return;
      const M = ON.get(W.key) || wordsOn(); if (!r.cut.f || W.left.includes(r.cut.f)) { r.cut.f = Object.keys(r.v).find(q => !W.left.includes(q)) || ''; write(r); }
      M.lastBox = r.cut.f; banner(W.key); if (first) cutTo(W.key, M.o); paint(W.key);
    }
    // writes what is typed here now. true: every unsaved word on the page is on the device
    function wordsKeep() {
      if (!W || W.paused) return false; if (H.path() !== W.path) { moved(); return false; }
      const { L, no } = typedHere(), old = read(W.key), qs = Object.keys(L).sort((a, b) => L[b].when - L[a].when), shown = W.left.length;
      if (old && shown) W.left = W.left.filter(q => q in old.v && stillLeft(old, q)).map(q => { if (!(q in L)) return q; let n = q; while (n in old.v || n in L) n = OLD + n; ['v', 'srv', 'says', 'choice'].forEach(k => { if (old[k] && q in old[k]) old[k][n] = old[k][q]; }); return n; });
      if (!qs.length && !W.left.length) { if (old) wordsGone(W.key); return !no; }
      const r = old || K.recNew(W.key, {}), v = {}, srv = {}; Object.assign(r, { kind: 'page', id: W.path, path: W.path, name: H.title() || r.name, says: r.says || {}, choice: r.choice || {} });
      W.left.forEach(q => { v[q] = r.v[q]; srv[q] = r.srv[q]; });
      qs.forEach(q => { v[q] = L[q].value; srv[q] = L[q].base == null ? (r.srv[q] || '') : L[q].base; r.says[q] = W.seen[q] || ''; if (L[q].choice) r.choice[q] = 1; else delete r.choice[q]; });
      if (JSON.stringify([v, srv]) !== JSON.stringify([r.v, r.srv])) { r.v = v; r.srv = srv; r.base = Object.assign({}, srv); r.at = Date.now(); write(r); }
      const M = ON.get(W.key) || wordsOn(); if (qs.length) { M.lastBox = qs[0]; M.typedAt = Math.max(M.typedAt, L[qs[0]].when); }
      if (shown !== W.left.length) banner(W.key); paint(W.key); return !no && !MEM[full(W.key)];
    }
    // the page has given itself a new address (a new record, once saved): what was kept under the old one goes if it was saved, and it starts afresh
    function moved() { const k = W.key, r = read(k), any = Object.keys(typedHere().L).length, left = W.left.length; ON.delete(k); W = null; if (r && !any && !left) wordsGone(k); else if (r) { K.cut(r, r.at, r.cut ? r.cut.f : ''); write(r); } const p = H.path(); if (H.keeps(p)) W = { key: 'page:' + p, path: p, seen: {}, left: read('page:' + p) ? Object.keys(read('page:' + p).v) : [] }; }
    // he is going: every unsaved word is on the device, and stays there whatever the page does next. If he stays after all, typing takes it up again
    function wordsGo() { if (!wordsKeep()) return false; const r = read(W.key); if (!r || !K.pending(r)) return false; const M = ON.get(W.key); K.cut(r, (M && M.typedAt) || r.at, (M && M.lastBox) || ''); write(r); W.paused = true; return true; }
    function wordsAgain() { if (!W || !W.paused) return; W.paused = false; const r = read(W.key), { L } = typedHere(); if (r) W.left = Object.keys(r.v).filter(q => !(q in L)); }
    // his "Let it go": every box as it was, and nothing kept
    function wordsDrop(key) {
      const r = read(key); if (!r) return; const left = W.left; W.left = [];
      Object.keys(r.v).forEach(q => { const el = left.includes(q) ? null : all_(q)[0]; if (el) { el.value = r.srv[q] || ''; el.dispatchEvent(new Event('input', { bubbles: true })); } }); wordsGone(key); H.letGo();
    }
    // what couldn't go back in its own box, for him to copy
    const leftHTML = r => { const L = W && W.key === r.key ? W.left : []; return L.length ? `<p class="small">This was here too. It isn't in its box now:</p>${L.map(q => `<p class="small"><b>${esc((r.says || {})[q] || 'A box')}</b></p><p class="kp-other" translate="no">${esc(r.v[q])}</p>`).join('')}` : ''; };
    function wordsLeave() { if (!W) return; if (W.paused) { W = null; return; } wordsKeep(); if (!W) return; const r = read(W.key), M = ON.get(W.key); if (r && K.pending(r)) { K.cut(r, (M && M.typedAt) || r.at, (M && M.lastBox) || ''); write(r); } W = null; }
    KINDS.page = { local: true, field: (f, r) => ({ label: (r.says || {})[f] || 'A box' }) };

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
    // some of a local record's boxes are done with: saved by the page's own button, or cancelled
    const forget = (k, id, fs) => { const key = `${k}:${id}`, r = read(key), M = ON.get(key); if (!r) return; fs.forEach(f => ['v', 'base', 'open', 'other', 'bad', 'tried'].forEach(p => { delete r[p][f]; })); if (!K.pending(r)) { r.cut = null; if (M) M.typedAt = 0; } write(r); banner(key); paint(key); };
    return { wordsOpen, wordsGo,
      // for the browser's own question as the page closes
      wordsKept: () => { const ok = wordsKeep(), r = W && read(W.key); return !!(ok && r && K.pending(r)); }, put: saved, forget, jump: k => { const r = JUMP && read(JUMP); return r && r.kind === k ? r : null; }, held: (k, id) => { const r = read(`${k}:${id}`); return r ? Object.assign({}, r.srv, r.v) : {}; }, peek: (k, id) => { const r = read(`${k}:${id}`); return r && K.pending(r) ? r.v : null; }, clash: (k, id) => { const r = read(`${k}:${id}`); return r ? K.clashes(r).length : 0; }, kind: (k, d) => { KINDS[k] = d; }, mount, leave, home, start, sync, flushAll: () => { ON.forEach(M => { if (M.page) M.scan('click'); }); return Promise.all([...ON.keys()].map(flush)); }, drop: (k, id) => { const key = `${k}:${id}`; ON.delete(key); clearTimeout(T[key]); gone(key); paint(key); }, waiting: () => all().filter(K.pending).length, has: (k, id) => ON.has(`${k}:${id}`), count: () => all().filter(r => r.cut || K.pending(r)).length };
  };
})();
