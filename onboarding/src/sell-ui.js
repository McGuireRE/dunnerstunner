// The way of selling (120; Tim, 29 December 2026: "make the marketing method selectable, and allow me to default select/prefill one in the setup").
// The words, the groups and the card are appraisal-core.js's (APPR.WAYS, waysCard). What a seller picks is only ever a preference: the appraisal, the
// agreement and the calendar change when Tim taps "Use this".
//   const WAY = window.SELLUI(H)
//     .vendor(o)            a seller's own page: { doc, sid }. Each tap is kept by itself
//     .present(rec, o)      while Tim presents: { doc, done() }. A tap shows "Use this"
//     .told(host, rec, sd, done)   "What they'd like", for Tim: what each seller has picked that he hasn't used. Empty when there is nothing
//     .carry(rec, id)       the way he has used goes to the updated version he has just made
//     .picks(sd)            the newest pick of each seller since he last used one: [{ actor, method, e }]
//     .usedOn(sd, aid)      the way he has used for that sent appraisal, or null
//     .name(key)            its name
(function () {
  window.SELLUI = function (H) {
    const { sb, esc } = H, A = window.APPR, name = k => (A.wayOf(k) || {}).name || '', low = t => t.charAt(0).toLowerCase() + t.slice(1);
    const card = doc => doc && doc.querySelector('[data-ways]'), key = e => String(((e && e.detail) || {}).method || '');
    const byNew = (a, b) => +b.id - +a.id;
    const usedOn = (sd, aid) => { const ids = ((sd && sd.snaps) || []).filter(s => s.appraisal_id === aid).map(s => s.id), e = ((sd && sd.evs) || []).filter(x => x.kind === 'method_used' && ids.includes(x.snapshot_id)).sort(byNew)[0]; return e && A.wayOf(key(e)) ? key(e) : null; };
    function picks(sd) {
      const evs = ((sd && sd.evs) || []).slice().sort(byNew), used = evs.find(e => e.kind === 'method_used'), out = [];
      evs.filter(e => e.kind === 'method_chosen' && A.wayOf(key(e)) && (!used || +e.id > +used.id)).forEach(e => { if (!out.some(p => p.actor === e.actor)) out.push({ actor: e.actor, method: key(e), e }); });
      return out;
    }
    const now = (rec, sd) => { const s = rec.setup || {}; return (rec.status === 'sent' && usedOn(sd, rec.id)) || (A.wayOf(s.method) ? s.method : ''); };
    const show = (c, k) => c.querySelectorAll('.apv-way').forEach(l => { const on = l.dataset.way === k; l.classList.toggle('on', on); l.querySelector('input').checked = on; });
    const open = (c, on) => c.querySelectorAll('input[name="apvWay"]').forEach(i => { i.disabled = !on; });
    const say = (c, t, bad) => { const n = c.querySelector('[data-way-note]'); n.textContent = t; if (bad) n.dataset.kind = 'err'; else delete n.dataset.kind; return n; };

    function vendor(o) {
      const c = card(o.doc); if (!c) return; let want = null, busy = false;
      const read = async () => { say(c, ''); let d = null; try { const r = await sb.rpc('vendor_method_state', { p_snapshot: o.sid }); if (!r.error) d = r.data; } catch (_) { }
        if (!c.isConnected) return;
        if (!d) { const n = say(c, 'What you picked didn\'t load. ', true); n.insertAdjacentHTML('beforeend', '<button type="button" class="apl-chip" data-way-again>Try again</button>'); n.querySelector('button').addEventListener('click', read); return; }
        if (A.wayOf(d.method)) show(c, d.method); open(c, !d.closed); };
      // one at a time, and only the last one tapped: a quick second tap never arrives before the first
      const send = async () => { if (busy) return; busy = true;
        while (want) { const k = want; want = null; let r; try { r = await sb.rpc('vendor_method_choose', { p_snapshot: o.sid, p_method: k }); } catch (e) { r = { error: e }; }
          if (!c.isConnected) return; if (want) continue;
          if (r.error && /not found/i.test(r.error.message || '')) { open(c, false); say(c, 'Not saved: this page has changed since you opened it. Open it again.', true); }
          else if (r.error || !r.data) say(c, H.netErr(r.error) ? 'Not saved: there\'s no signal. Tap it again when you have it.' : 'Not saved: ' + String((r.error && r.error.message) || 'tap it again').replace(/\.?$/, '.'), true);
          else if (!r.data.ok) { open(c, false); await read(); say(c, 'Your agreement has gone to be signed, so this can\'t be changed here.', true); }
          else say(c, 'Saved.'); }
        busy = false; };
      // a tap on the one that didn't save is a tap too: it is already the one picked, so there is no change to hear
      c.addEventListener('click', e => { const i = e.target; if (i.name !== 'apvWay' || i.disabled) return; const n = c.querySelector('[data-way-note]'); if (i.closest('.on') && n.dataset.kind !== 'err') return; show(c, i.value); say(c, ''); want = i.value; send(); });
      read();
    }

    // what "Use this" did while he was presenting, kept for his own page: never said in front of the sellers. It goes once he has read it
    const LEFT = id => 'mre-way-note:' + id, leave = (id, x) => { try { sessionStorage.setItem(LEFT(id), JSON.stringify(x)); } catch (_) { } }, left = id => { try { return JSON.parse(sessionStorage.getItem(LEFT(id))) || {}; } catch (_) { return {}; } };

    // one draft's set-up takes a way of selling, read afresh so nothing the caller holds can be out of date. True once it is kept there
    async function put(id, k) {
      try { const s = await H.setupOf(id), was = x => (x == null ? null : x); if (!s || !s.v) return false; if (s.method === k) return true;
        const r = await H.keep(id, { p: { method: k, methodFigure: null }, was: { method: was(s.method), methodFigure: was(s.methodFigure) } }); return !r.error && !!(r.data && r.data.ok); } catch (_) { return false; }
    }

    // Tim's "Use this": this appraisal's own set-up while it is still a draft, and the newest copy they have, if one has been sent. { ok, msg }
    async function use(rec, sd, k) {
      if (!A.wayOf(k)) return { ok: false, msg: 'Not saved: choose one first.' };
      const s = rec.setup || {}, draft = rec.status !== 'sent', last = ((sd && sd.snaps) || [])[0], snap = last && !(draft && H.withdrawn(sd, last)) ? last : null; let said = null, also = '';
      if (draft && s.method !== k) {
        if (!s.v) return { ok: false, msg: 'This appraisal has no set-up steps, so there is nothing to change.' };
        const r = await H.keep(rec.id, { p: { method: k, methodFigure: null }, was: { method: s.method == null ? null : s.method, methodFigure: s.methodFigure == null ? null : s.methodFigure } });
        if (r.error || !r.data) return { ok: false, msg: H.netErr(r.error) ? 'Not saved: there\'s no signal. Try again when you have it.' : 'Not saved: ' + String((r.error && r.error.message) || 'try again').replace(/\.?$/, '.') };
        if (!r.data.ok) return { ok: false, msg: 'Not saved: this was changed on your other device. Open the page again to see it.' };
        if (r.data.row) Object.assign(rec, r.data.row);
      }
      if (snap) {
        // an updated version he has already started takes it as well, or the next one they get would go back to the old way
        let next = null; if (!draft) { try { const f = await H.sentData(rec.id); next = f.draft && f.draft.id !== rec.id ? f.draft.id : null; } catch (_) { also = 'If you\'ve started an updated version, check its way of selling in step 5.'; } }   // read now: it may have been started on his other device
        let r; try { r = await sb.rpc('agent_method_use', { p_snapshot: snap.id, p_method: k }); } catch (e) { r = { error: e }; }
        if (r.error || !r.data) { const t = H.netErr(r.error) ? 'there\'s no signal. Try again when you have it.' : String((r.error && r.error.message) || 'try again').replace(/\.?$/, '.'); return { ok: false, msg: (draft ? 'Saved on this appraisal, but not on the one they have: ' : 'Not saved: ') + t }; }
        said = r.data; if (next && !(await put(next, k))) also = 'The updated version you\'ve started didn\'t take it. Set it there, in step 5.'; if (sd && sd.evs) sd.evs.unshift({ id: said.event_id, snapshot_id: snap.id, kind: 'method_used', actor: '', at: new Date().toISOString(), detail: { method: k } });
      }
      const g = said && said.agreement;
      // note: something besides the agreement taking the new words
      const tell = un => [g === 'used' ? `Saved. Your draft agreement now says "${said.words}".` : 'Saved.', un ? `The date it had (${un}) was for the old way, so it's cleared.` : '', also,
        g === 'held' ? 'Someone has already agreed to the agreement, so its method stays as it was.' : g === 'out' ? 'The agreement has gone to be signed, so its method stays as it was.' : '',
        said && said.campaign ? 'Your campaign has its own sale method. Change it there if you need to.' : ''].filter(Boolean).join(' '), un = (said && said.undated) || '';
      return { ok: true, tell, undated: un, msg: tell(un), note: !!(also || (said && (said.undated || said.campaign)) || g === 'held' || g === 'out') };
    }

    function present(rec, o) {
      const c = card(o.doc); if (!c || !(rec.setup || {}).v) return; let sd = null, ready = false;
      const act = k => { const n = say(c, ''); if (!ready || !A.wayOf(k) || k === now(rec, sd)) return;
        n.insertAdjacentHTML('beforeend', '<button type="button" class="btn ghost" data-way-use>Use this</button>'); const b = n.querySelector('button');
        b.addEventListener('click', async () => { b.disabled = true; open(c, false); const r = await use(rec, sd, k), was = left(rec.id), un = r.undated || was.un || '';
          // a second change of mind before he has read the first: one note, with what is true now and any date that went
          if (r.ok && (r.note || was.msg)) leave(rec.id, { msg: r.tell(un), un });
          if (!c.isConnected) return; open(c, true); if (r.ok) { say(c, !r.note ? 'Saved.' : 'Saved. There\'s a note for you on your own page.'); } else { act(k); c.querySelector('[data-way-note]').insertAdjacentHTML('beforeend', `<span class="apv-way-e">${esc(r.msg)}</span>`); } }); };
      // the pick stays through a redraw of the page: o.at holds it
      c.addEventListener('change', e => { if (e.target.name === 'apvWay') { show(c, e.target.value); o.at.way = e.target.value; act(e.target.value); } });
      Promise.resolve(H.sentData(rec.id)).then(x => { if (!c.isConnected) return; sd = x; ready = true; const k = o.at.way || now(rec, sd); if (k) show(c, k); open(c, true); act(k); },
        () => { if (c.isConnected) say(c, 'The ways to sell can\'t be picked just now: there\'s no signal.', true); });
    }

    function told(host, rec, sd, done) {
      if (!host) return; const cur = now(rec, sd), L = picks(sd).filter(p => p.method !== cur), wd = sd && sd.snaps[0] && H.withdrawn(sd, sd.snaps[0]);
      const was = left(rec.id).msg; if (was) { host.innerHTML = `<section class="card" id="wayTold"><h2>Way of selling</h2><p role="status">${esc(was)}</p><button type="button" class="btn ghost" data-way-read>Got it</button></section>`;
        host.querySelector('button').addEventListener('click', () => { try { sessionStorage.removeItem(LEFT(rec.id)); } catch (_) { } told(host, rec, sd, done); }); return; }
      host.innerHTML = !L.length || wd ? '' : `<section class="card" id="wayTold"><h2>What they'd like</h2>${L.map((p, i) => { const s = sd.snaps.find(x => x.id === p.e.snapshot_id);
        return `<div class="way-row"><div><strong><span translate="no">${esc(H.who(s, p.actor))}</span>: ${esc(name(p.method))}</strong><span class="small">${cur ? 'You had ' + esc(low(name(cur))) : 'You hadn\'t picked one'}</span></div><button type="button" class="btn ghost" data-way-take="${i}">Use this</button></div>`; }).join('')}<p class="small" id="wayNote" role="status" hidden></p></section>`;
      host.querySelectorAll('[data-way-take]').forEach(b => b.addEventListener('click', async () => {
        const all = [...host.querySelectorAll('[data-way-take]')]; all.forEach(x => { x.disabled = true; }); const r = await use(rec, sd, L[+b.dataset.wayTake].method); if (!host.isConnected) return;
        if (!r.ok) { all.forEach(x => { x.disabled = false; }); const n = host.querySelector('#wayNote'); n.hidden = false; n.textContent = r.msg; return; }
        host.innerHTML = `<section class="card" id="wayTold"><h2>What they'd like</h2><p role="status">${esc(r.msg)}</p></section>`; if (done) done(L[+b.dataset.wayTake].method); }));
    }
    // an updated version is a copy of the set-up as it was sent: the way Tim has used since goes with it. True unless it couldn't be kept
    async function carry(rec, id) {
      let sd; try { sd = await H.sentData(rec.id); } catch (_) { return false; }
      const k = usedOn(sd, rec.id); return !k || put(id, k);
    }
    return { vendor, present, told, carry, picks, usedOn, name };
  };
})();
