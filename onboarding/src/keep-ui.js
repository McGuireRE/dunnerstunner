// Pages that save as Tim types: the one copy of the store, the timer, the line at the top, the two-versions card, "Undo my changes", the mark for
// work that was cut off, and Home's list of it. The rules of a record are keep-core.js's; what a page's boxes are and which call saves them is the
// page's own (a kind). onboarding/AUTOSAVE-PLAN.md.
//   const KEEP = window.KEEPUI(H)
//     .kind(k, { fields: { box: { label, type } }, check(box, value, all), send(id, sent), settle(id, visit), hint })
//                              type 'words' saves a second after he stops; 'fig' (a figure, a date, a link) only once he leaves the box, so half a
//                              figure is never saved. send answers { data, error }, data as keep-core's sent() takes it
//     .mount({ kind, id, name, path, srv, boxes: { box: selector }, slot, saved(values) })   the page is drawn: his kept words go back in its boxes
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
    function write(r) { const k = full(r.key); try { if (K.idle(r) && !ON.has(r.key)) localStorage.removeItem(k); else localStorage.setItem(k, JSON.stringify(r)); delete MEM[k]; } catch (_) { MEM[k] = r; } }   // a full or blocked store: this tab's memory
    const gone = key => { const k = full(key); delete MEM[k]; try { localStorage.removeItem(k); } catch (_) { } };
    function all() { const p = pre(), ks = new Set(Object.keys(MEM)); try { for (let i = 0; i < localStorage.length; i++) ks.add(localStorage.key(i)); } catch (_) { } return [...ks].filter(k => k && k.startsWith(p)).map(raw).filter(r => r && r.key && KINDS[r.kind]); }
    const here = () => matchMedia('(max-width: 899px)').matches ? 'phone' : 'laptop', other = () => 'your other device';
    const at = t => H.apTime(t), when = t => H.nzDay(t) === H.nzDay(Date.now()) ? at(t) : `${at(t)} on ${H.shortDay(t)}`;
    const typeOf = (r, f) => ((KINDS[r.kind].fields[f] || {}).type) || 'words', labelOf = (r, f) => (KINDS[r.kind].fields[f] || {}).label || 'This';
    // a price typed as $720,000 is kept as 720000, once it is a whole figure; anything else stays as typed, and is said to be wrong
    const tidy = (r, f, v) => { if (typeOf(r, f) !== 'fig' || !(KINDS[r.kind].fields[f] || {}).money) return v; const n = String(v).replace(/[$,\s]/g, ''); return /^\d*$/.test(n) ? n : v; };

    /* ── sending ── */
    async function flush(key) {
      while (RUN[key]) await RUN[key];
      let r = read(key); if (!r || !K.pending(r)) return paint(key);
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
          OFFL[key] = false; const was = K.clashes(r).length; K.sent(r, s, q.data, Date.now()); write(r);
          if (q.data.ok && M && M.o.saved) M.o.saved(Object.keys(r.srv).reduce((o, f) => { o[f] = K.shown(r, f); return o; }, {}), Object.keys(s.p), r.srv);
          if (K.clashes(r).length > was) clashDraw(key);
        }
      } finally { delete RUN[key]; done(); }
      paint(key);
    }
    const soon = (key, ms) => { clearTimeout(T[key]); T[key] = setTimeout(() => flush(key), ms); };
    function sync() { if (!H.on() || H.offline()) return; all().forEach(r => { if (K.pending(r) && !r.err && K.waiting(r).some(f => !(f in r.other) && !(f in r.bad))) flush(r.key); }); }

    /* ── the page ── */
    const boxOf = (M, f) => { const s = M.o.boxes[f]; return s ? $(s) : null; };
    const put = (el, v) => { const x = blank(v) ? '' : String(v); if (el.value !== x) el.value = x; };
    function mount(o) {
      const kind = KINDS[o.kind], key = `${o.kind}:${o.id}`, old = read(key), M = { o, key, typing: null, typedAt: 0, lastBox: '', els: {} };
      const r = K.opened(old || K.recNew(key, {}), o.srv, ON.has(key) && old ? old.visit : H.uid()); Object.assign(r, { kind: o.kind, id: o.id, name: o.name || r.name, path: o.path || r.path });
      const again = ON.get(key); if (again) { M.typedAt = again.typedAt; M.lastBox = again.lastBox; const was = (Object.values(again.els)[0] || document.body).closest('details'), s = $(o.slot), d = s && s.closest('details'); if (was && d && was !== d && was.open) d.open = true; }
      ON.set(key, M); write(r);
      Object.keys(o.boxes).forEach(f => { const el = boxOf(M, f); if (!el) return; M.els[f] = el; el.setAttribute('data-nodirty', ''); el.dataset.keep = f; put(el, K.shown(r, f));
        el.addEventListener('input', () => { const x = read(key) || r; M.typing = f; M.typedAt = Date.now(); M.lastBox = f; delete TOOK[key]; K.edit(x, f, tidy(x, f, el.value), M.typedAt); write(x); note(M, x, f); paint(key); if (typeOf(x, f) === 'words') soon(key, PAUSE); });
        el.addEventListener('focusout', () => { M.typing = null; const x = read(key); if (x && K.pending(x)) soon(key, 120); });
        el.addEventListener('change', () => { if (el.tagName === 'SELECT' || el.type === 'date') { M.typing = null; soon(key, 120); } }); });
      frame(M); banner(key); clashDraw(key); if (JUMP === key) { JUMP = ''; const c = $(`[data-kpcut="${CSS.escape(key)}"]`) || $('[data-kpclash]') || $(o.slot); setTimeout(() => { if (c && c.isConnected) c.scrollIntoView({ block: 'center' }); }, 60); } paint(key); if (K.pending(r)) soon(key, 200);
      return r;
    }
    // the undo row under the boxes, where the Save button was
    function frame(M) { const s = $(M.o.slot); if (!s) return; s.innerHTML = '<div class="toolbar kp-foot"><button class="btn ghost" type="button" data-kpundo hidden>Undo my changes</button><span class="small" data-kpsay role="status"></span></div>';
      $('[data-kpundo]', s).addEventListener('click', () => { const r = read(M.key); if (!r) return; if (TOOK[M.key]) { K.redo(r, TOOK[M.key], Date.now()); delete TOOK[M.key]; } else TOOK[M.key] = K.undo(r, Date.now());
        write(r); fill(M, r); clashDraw(M.key); paint(M.key); flush(M.key); }); }
    const fill = (M, r) => Object.keys(M.els).forEach(f => { put(M.els[f], K.shown(r, f)); note(M, r, f); });
    // why a box can't be used yet, under it
    function note(M, r, f) { const el = M.els[f]; if (!el) return; let n = $(`#kpBad-${f}`, el.parentElement); const no = r.bad[f]; if (!no) { if (n) n.remove(); el.removeAttribute('aria-invalid'); return; }
      if (!n) { n = document.createElement('p'); n.className = 'small kp-bad'; n.id = `kpBad-${f}`; n.setAttribute('role', 'status'); el.insertAdjacentElement('afterend', n); } n.textContent = `Not used yet: ${no}`; el.setAttribute('aria-invalid', 'true'); }
    // one box changed on two devices: both versions, and he chooses. Nothing is written over until he does
    function clashDraw(key) {
      const M = ON.get(key), r = read(key); if (!M || !r) return;
      Object.keys(M.els).forEach(f => { const el = M.els[f], old = $(`[data-kpclash="${f}"]`, el.parentElement); if (old) old.remove(); if (!(f in r.other)) return;
        el.insertAdjacentHTML('afterend', `<div class="card warnc tight kp-clash" data-kpclash="${esc(f)}" role="group" aria-label="${esc('Two versions of ' + labelOf(r, f))}"><p class="small"><b>You also changed this on ${other()}.</b></p><p class="kp-other" translate="no">${blank(r.other[f]) ? '<i>Nothing: it was cleared there</i>' : esc(r.other[f])}</p>
          <div class="toolbar"><button class="btn ghost" type="button" data-how="mine">Keep this one</button><button class="btn ghost" type="button" data-how="theirs">Use the other one</button>${typeOf(r, f) === 'words' && !blank(r.other[f]) ? '<button class="btn ghost" type="button" data-how="both">Keep both</button>' : ''}</div></div>`);
        $$(`[data-kpclash="${f}"] [data-how]`, el.parentElement).forEach(b => b.addEventListener('click', () => { const x = read(key); K.pick(x, f, b.dataset.how); write(x); fill(M, x); clashDraw(key); paint(key); el.focus({ preventScroll: true }); flush(key); }));
        const d = el.closest('details'); if (d) d.open = true; });
    }
    // "You were part way through this": where he was, and one tap to say it is finished
    function banner(key) {
      const M = ON.get(key), r = read(key), old = $(`[data-kpcut="${CSS.escape(key)}"]`), tag = $('.kp-here'); if (old) old.remove(); if (tag && M && Object.values(M.els).some(e => e.closest('details, section') && e.closest('details, section').contains(tag))) tag.remove();
      if (!M || !r || !r.cut) return; const s = $(M.o.slot), top = s && (s.closest('details') || s.closest('section')); if (!top) return;
      top.insertAdjacentHTML('beforebegin', `<div class="card warnc tight kp-cut" data-kpcut="${esc(key)}" role="status"><p class="small"><b>You were part way through this at ${esc(when(r.cut.at))}.</b> Everything you typed is here. Carry on, or say it's finished.</p><div class="toolbar"><button class="btn ghost" type="button" data-kpgo>Carry on</button><button class="btn ghost" type="button" data-kpfin>It's finished</button></div></div>`);
      const el = M.els[r.cut.f], c = $(`[data-kpcut="${CSS.escape(key)}"]`), l = el && el.id && $(`label[for="${el.id}"]`); if (l) l.insertAdjacentHTML('beforeend', '<span class="kp-here">You were here</span>');
      $('[data-kpgo]', c).addEventListener('click', () => { const d = top.closest('details'); if (d) d.open = true; if (el) { el.scrollIntoView({ block: 'center' }); el.focus({ preventScroll: true }); } });
      $('[data-kpfin]', c).addEventListener('click', () => { const x = read(key); if (!x) return; K.finished(x); write(x); M.typedAt = 0; banner(key); say(M, 'Marked finished.'); });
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
      ON.forEach((m, k) => { const x = read(k); if (!x) return; const l = K.line(x, { off: OFFL[k] || H.offline(), busy: !!RUN[k], here: here(), time: at }); if (m.typing && l[0] === 'busy' && !RUN[k] && typeOf(x, m.typing) === 'fig') l[1] = 'Saves when you leave the box'; if (l[1] && (!best || RANK[l[0]] > RANK[best[0]] || (l[0] === 'ok' && best[0] === 'ok' && (x.saved || 0) > best[2]))) best = [l[0], l[1], x.saved || 0]; });
      el.hidden = !best; if (best) { el.dataset.kind = best[0]; if (el.textContent !== best[1]) el.textContent = best[1]; } else el.textContent = '';
    }

    /* ── cut off, and leaving ── */
    let hid = null;
    // only while he was in the middle of it: his cursor still in a box he had typed in, typing in the last minute, or words not yet saved
    // (one page, one mark: what he typed in last)
    function cutNow(t) { prune(); const L = [], last = Math.max(0, ...[...ON.values()].map(M => M.typedAt)); ON.forEach((M, key) => { const r = read(key); if (!r || r.cut || !M.typedAt || M.typedAt !== last) return; const inBox = M.lastBox && M.els[M.lastBox] === document.activeElement;
      if (!inBox && t - M.typedAt > AWAY && !K.pending(r)) return; K.cut(r, M.typedAt, M.lastBox); write(r); L.push(key); }); return L; }
    function away() { if (!H.on() || hid) return; const t = Date.now(); hid = { t, keys: cutNow(t) }; ON.forEach((M, key) => { clearTimeout(T[key]); flush(key); }); }
    function back() { const h = hid; hid = null; if (!h) return; const quick = Date.now() - h.t < AWAY; h.keys.forEach(key => { if (quick) { const r = read(key); if (r) { K.finished(r); write(r); } } else banner(key); }); sync(); }
    async function leave() { const L = [...ON.values()]; if (!L.length) return; hid = null; ON.clear(); L.forEach(M => clearTimeout(T[M.key]));
      const el = H.lineAt(); if (el) { el.hidden = true; el.textContent = ''; }
      L.forEach(letGo); }
    function letGo(M) { const r = read(M.key); if (!r) return; const kind = KINDS[r.kind], visit = r.visit, id = r.id, typed = !!M.typedAt; write(r); delete TOOK[M.key];
      flush(M.key).then(() => { const x = read(M.key); if (kind.settle && typed && !(x && K.pending(x))) kind.settle(id, visit); }); }
    function start() {
      document.addEventListener('visibilitychange', () => document.visibilityState === 'hidden' ? away() : back()); window.addEventListener('pagehide', away); window.addEventListener('pageshow', back);
      window.addEventListener('online', sync); window.addEventListener('offline', () => ON.forEach((M, k) => paint(k)));
      let locked = false; setInterval(() => { const l = H.locked(); if (l && !locked) cutNow(Date.now()).forEach(banner); locked = l; }, 2000); setInterval(sync, 20000);
      window.addEventListener('storage', e => ON.forEach((M, key) => { if (e.key !== full(key)) return; const r = read(key); if (!r) return; Object.keys(M.els).forEach(f => { if (M.els[f] !== document.activeElement) put(M.els[f], K.shown(r, f)); }); paint(key); }));   // another tab on this device shares the record
    }

    /* ── Home ── */
    function home() {
      const box = $('#pKeep'); if (!box) return 0; const L = all().filter(r => r.cut || K.pending(r)).sort((a, b) => ((b.cut || {}).at || b.at || 0) - ((a.cut || {}).at || a.at || 0));
      box.innerHTML = L.length ? `<h3 class="kp-h">Part way through</h3><ul class="needs">${L.map(r => `<li data-kp="${esc(r.key)}"><div class="what"><strong translate="no">${esc(r.name || 'A page')}</strong><span class="small">${esc(K.clashes(r).length ? 'Changed on two devices. Choose which to keep' : r.err ? 'Not saved: ' + r.err : r.cut ? `You were interrupted at ${when(r.cut.at)}. Your words are kept` : 'Kept on this device, not saved yet')}</span></div><span class="needbtns">${H.plink(r.path, 'Carry on', 'btn ghost rowgo')}${r.cut && !K.pending(r) ? '<button class="btn link" type="button" data-kpfin>It\'s finished</button>' : ''}</span>${r.err ? `<details class="kp-lost"><summary>What you typed</summary>${K.waiting(r).map(f => `<p class="small"><b>${esc(labelOf(r, f))}</b></p><p class="kp-other" translate="no">${esc(r.v[f])}</p>`).join('')}<button class="btn link" type="button" data-kpgone>Let it go</button></details>` : ''}</li>`).join('')}</ul>` : '';
      $$('.rowgo', box).forEach(a => a.addEventListener('click', () => { JUMP = a.closest('[data-kp]').dataset.kp; }));   // straight to where he was, not the top of the page
      $$('[data-kpfin]', box).forEach(b => b.addEventListener('click', () => { const key = b.closest('[data-kp]').dataset.kp, r = read(key); if (r) { K.finished(r); write(r); } home(); H.counted(); }));
      // what can't be saved any more (the lead has gone, the person was joined to another): his words to copy, and a way to be rid of them
      $$('[data-kpgone]', box).forEach(b => b.addEventListener('click', () => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = 'Tap again to remove these words'; return; } gone(b.closest('[data-kp]').dataset.kp); home(); H.counted(); }));
      return L.length;
    }
    return { kind: (k, d) => { KINDS[k] = d; }, mount, leave, home, start, sync, flushAll: () => Promise.all([...ON.keys()].map(flush)), drop: (k, id) => { const key = `${k}:${id}`; ON.delete(key); clearTimeout(T[key]); gone(key); paint(key); }, waiting: () => all().filter(K.pending).length, has: (k, id) => ON.has(`${k}:${id}`), count: () => all().filter(r => r.cut || K.pending(r)).length };
  };
})();
