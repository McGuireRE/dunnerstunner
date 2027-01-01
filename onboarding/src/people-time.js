// Leads, Timeline, one row a person (121; onboarding/LEADS-CHART-PLAN.md): the drawing, the person's card and "Set next step". Who is on it and in what order is
// people-time-core.js; the chart itself (weeks, months, year, Today, the box that scrolls, Back) is the homes' own, PT.chart in pipeline-time.js. Nothing is kept
// here: the next step is the goal's own (agent_lead_step), the same one Home and the profile show.
(function () {
  window.PEOPLETIME = function (H) {
    const { $, $$, esc, atBtn, toast, plink, PT } = H, C = window.TLC, R = window.PTC, TL = window.TILES; let PICKED = null, S = null; const BUSY = new Set();   // whose next step is on its way
    // S: the chart as it was last drawn, { o, host, all, side }
    // how to call someone, asked once for each reading of the page. null: it didn't load, so it is asked again
    let CALLS = new Map(), CALLSOF = null; const callTo = cid => { if (CALLSOF !== S.o.D) { CALLS = new Map(); CALLSOF = S.o.D; } if (!CALLS.has(cid)) CALLS.set(cid, H.callTo(cid).then(x => { if (x === null) CALLS.delete(cid); return x; })); return CALLS.get(cid); };
    const homeOf = l => H.tileAddr(l.address || l.place) || 'Address not known yet', nameOf = r => r.cid ? r.name : homeOf(r.goal);
    const legend = `<p class="small ht-key" aria-hidden="true">${[1, 2, 3, 4].map(k => `<span><i class="pe-b s${k}"></i>${R.STEPS[k]}</span>`).join('')}<span><i class="tlg-mark made"></i>You got in touch</span><span><i class="tlg-mark task"></i>Next step</span><span><i class="tlg-mark late"></i>Overdue</span><span><i class="pe-fu"></i>Follow-up due (4 to 6 weeks)</span><span><i class="pe-when"></i>When they want to sell</span><span><i class="ht-now"></i>Today</span></p>`;
    // the switch, and the order beside it on People. H.tfChip: kept with the other choices of the Leads page
    const chips = (st, k, list, label) => `<span class="ht-zoom" role="group" aria-label="${label}">${list.map(([v, t, own]) => H.tfChip(st, own || k, v, t)).join('')}</span>`;
    // 137: with an order by a day chosen in Arrange by, the chart goes by it, and its chip sits with the chart's own two. Tapping either of those goes back to it
    const top = (st, people) => `<div class="pe-ctl">${chips(st, 'rows', [['people', 'People'], ['property', 'Property']], 'What each row is')}${people ? `<span class="pe-ord"><span class="small" aria-hidden="true">Order</span>${chips(st, 'order', [['urgency', 'Urgency'], ['progress', 'Progress']].concat(TL.dated(st.by) ? [[st.by, TL.word(TL.LEAD_BY, st.by), 'by']] : []), 'Order')}</span>` : ''}</div>`;

    // o: { st, D (PT.load), rows, dnc (how many are left out), empty, place, stepped(goal, step) }
    function draw(host, o) {
      const td = o.D.today, by = TL.dated(o.st.by) ? o.st.by : o.st.order, wide = PT.wide(), left = o.dnc ? `<p class="small pe-dnc">${o.dnc === 1 ? '1 person marked do not contact is' : `${o.dnc} people marked do not contact are`} not shown.</p>` : '';
      const put = hold(host, wide);
      if (!o.rows.length) { S = { o, host, all: host, side: null }; host.innerHTML = `${top(o.st, true)}<div class="card note tight"><p class="small" style="margin:0">${o.empty}</p></div>${left}`; put(); return; }
      const r = R.span(o.rows, td), pc = d => C.diff(r.from, d) / r.days * 100, at = d => Math.max(0, Math.min(100, pc(d))).toFixed(3) + '%', wd = (a, b) => (Math.min(100, pc(b)) - Math.max(0, pc(a))).toFixed(3) + '%', inside = d => d >= r.from && d < r.to;
      const track = x => x.bars.filter(b => b.to > r.from).map(b => `<i class="pe-b s${b.step}" style="left:${at(b.from)};width:${wd(b.from, b.to)}"></i>`).join('') + (x.follow && x.follow[1] > r.from ? `<i class="pe-fu" style="left:${at(x.follow[0])};width:${wd(...x.follow)}"></i>` : '')
        + x.touches.filter(inside).map(d => `<i class="tlg-mark made" style="left:${at(d)}"></i>`).join('') + (x.next && (x.late ? x.next.day < r.to : inside(x.next.day)) ? `<i class="tlg-mark ${x.late ? 'late' : 'task'}" style="left:${x.late ? `max(10px, ${at(x.next.day)})` : at(x.next.day)}"></i>` : '')
        + (x.want && x.want.day && inside(x.want.day) ? `<i class="pe-when" style="left:${at(x.want.day)}"><span>${esc(x.want.say)}</span></i>` : '');
      const line = x => TL.dated(by) ? `${TL.dateWord(x.goals, by)} ${R.ago(H.nzDay(TL.dateOf(x.goals, by)), td)}` : R.line(x, by, td);
      const said = x => [x.cid && homeOf(x.goal), R.STEPS[x.step], x.next ? `${x.late ? 'overdue since' : 'next step'} ${C.short(x.next.day)}: ${x.next.title}` : 'no next step', x.last ? 'last in touch ' + R.ago(x.last, td) : 'no contact yet', x.want && 'wants to sell: ' + x.want.say, TL.dated(by) && line(x).toLowerCase()].filter(Boolean).join('. ');
      const row = x => `<li class="ht-row" data-ht="${esc(x.key)}"><div class="ht-nm"><button type="button" class="ht-a"${wide ? '' : ' aria-haspopup="dialog"'}><strong translate="no">${esc(nameOf(x))}</strong><span class="ht-go${by === 'progress' && x.late ? ' late' : ''}" aria-hidden="true"><span>${esc(line(x))}</span></span><span class="tl-sr">${esc(said(x))}</span></button></div><div class="ht-tr" aria-hidden="true">${track(x)}</div></li>`;
      const { all, side } = PT.chart(host, { r, today: td, cls: 'pe', back: .48, top: top(o.st, true), legend, foot: left, place: o.place, label: 'Your leads, one row a person. It scrolls sideways.', side: 'The person picked',
        rows: R.groups(o.rows, by, td).map(([t, l]) => `<h3 class="pe-grp"><span>${t} <em>${l.length}</em></span></h3><ul class="ht-rows">${l.map(row).join('')}</ul>`).join('') });
      S = { o, host, all, side }; put();
      all.addEventListener('click', e => { const l = e.target.closest('.ht-row'), x = l && find(l.dataset.ht); if (x) (PT.wide() ? pick : sheet)(x); });
      if (wide) pick(find(PICKED) || (card1(PICKED) || {})._x || R.groups(o.rows, by, td)[0][1][0]); }

    const find = k => S.o.rows.find(x => x.key === k), li = k => $$('.ht-row', S.host).find(x => x.dataset.ht === k), cards = h => $$('.pe-card[data-pek]', h), card1 = k => S.side && cards(S.side).find(c => c.dataset.pek === k);
    // the panel's cards: one a person, only the one picked in sight. A next step half typed stays in the page, out of sight, while he looks at someone else, searches or
    // changes the order, and it is there when he comes back to that person. Taken out before the chart is drawn again, and put back after, with the keyboard
    const half = c => !!c._half && (c._busy || c._half());
    function hold(host, wide) { const f = document.activeElement, keep = cards(host).filter(c => half(c) || wide && c._half && c.dataset.pek === PICKED), had = keep.some(c => c.contains(f)), sel = had && f.type === 'text' ? [f.selectionStart, f.selectionEnd] : null; keep.forEach(c => c.remove());
      return () => { if (!keep.length) return; let to = S.side; if (!to || !wide) { to = document.createElement('div'); to.hidden = true; host.appendChild(to); } keep.forEach(c => to.appendChild(c)); if (had && f.isConnected) { f.focus({ preventScroll: true }); if (sel) f.setSelectionRange(...sel); } }; }

    // the card: who, where, how far along, what is next. el: where it is drawn, on a sheet or in the panel
    function card(el, x, title) {
      x = find(x.key) || x; el._half = null; el._busy = false; el.dataset.pek = x.key; el._x = x; const box = el.closest('.tl-sheet') || el; box.dataset.kpid = 'step:' + x.goal.id; box.dataset.kpfor = nameOf(x) + ', next step';
      const td = S.o.D.today, g = x.goal, prof = window.LTAG.goalTo(g), src = TL.word(TL.SOURCES, TL.sourceOf(g)), road = R.STEPS.slice(1).concat('Appraisal'), more = x.goals.filter(l => l !== g && homeOf(l) !== homeOf(g)), body = $('.pe-body', el);
      const tags = x.people.map(p => H.dncTag(p.contact_id)), whole = x.people.map(p => String(p.name || '').trim() || 'Name not known');   // with a mark on one of several, each whole name has its own beside it
      title(!x.cid ? `<span translate="no">${esc(homeOf(g))}</span>` : tags.some(Boolean) && tags.length > 1 ? whole.map((n, i) => `<span translate="no">${esc(n)}</span>${tags[i]}`).join(' and ') : tags.join('') + `<span translate="no">${esc(R.names(x.people.map(p => p.name)) || 'Name not known')}</span>`);
      body.innerHTML = `<p class="small pe-at"><span translate="no">${esc([x.cid ? homeOf(g) : 'Owner not known'].concat(more.map(homeOf)).join(' and '))}</span>${src ? ' · ' + esc(src) : ''}</p>
        <ol class="pe-road">${road.map((w, i) => `<li${i + 1 === x.step ? ' class="cur" aria-current="step"' : ''}><i${i < x.step ? ` class="pe-b s${i + 1}"` : ''}></i>${w}</li>`).join('')}</ol>
        <p><strong>Next:</strong> ${x.next ? `<span translate="no">${esc(x.next.title)}</span>, ${x.late ? '<span class="pe-late">was due ' : '<span>'}${esc(C.short(x.next.day))}</span>` : 'nothing set'}</p><p><strong>Last in touch:</strong> ${x.last ? R.ago(x.last, td) : 'not yet'}</p>${x.want ? `<p><strong>Wants to sell:</strong> ${esc(x.want.say)}</p>` : ''}
        <div class="toolbar pe-go"><button type="button" class="btn ${x.next ? 'ghost' : 'primary'}" data-peset${BUSY.has(x.key) ? ' disabled' : ''}>${BUSY.has(x.key) ? 'Saving...' : x.next ? 'Change next step' : 'Set next step'}</button>${x.cid ? '<a class="btn ghost" data-pecall style="visibility:hidden">Call</a>' : ''}${plink(prof, 'Open profile', 'btn ghost')}</div>`;
      $('[data-peset]', body).addEventListener('click', () => step(el, x, title));
      // Call keeps its place while it is asked for, so nothing moves under his finger, and goes when there is no way to call them
      const b = $('[data-pecall]', body); if (b) callTo(x.cid).then(to => { if (!b.isConnected) return; if (to) { b.href = to; b.style.visibility = ''; } else b.remove(); }); }
    function step(el, x, title) {
      const td = S.o.D.today, days = [[1, 'Tomorrow'], [7, 'Next week'], [35, 'In 5 weeks']].map(([n, t]) => [C.add(td, n), t]), words = ['Call', 'Text', 'Visit', 'Letter'], body = $('.pe-body', el), id = x.goal.id; title('Next step');
      body.innerHTML = `<p class="small pe-at"><span translate="no">${esc(nameOf(x))}</span></p><div class="pe-pick" role="group" aria-label="What">${words.map(w => `<button type="button" class="chip lt-chip" data-pew="${w}">${w}</button>`).join('')}</div>
        <label class="f" for="peT-${esc(id)}">What to do</label><input type="text" id="peT-${esc(id)}" data-pet maxlength="200" autocomplete="off" value="${esc(x.next ? x.next.title : 'Call')}"><div class="pe-pick" role="group" aria-label="When">${days.map(([d, t]) => `<button type="button" class="chip lt-chip" data-ped="${d}">${t}</button>`).join('')}</div>
        <label class="f" for="peD-${esc(id)}">Day</label><input type="date" id="peD-${esc(id)}" data-pedate value="${x.next && !x.late ? x.next.day : days[x.step === 3 ? 2 : 0][0]}"><div class="toolbar pe-go"><button type="button" class="btn primary" data-pesave>Save</button><button type="button" class="btn ghost" data-peback>Back</button></div>`;
      const t = $('[data-pet]', body), d = $('[data-pedate]', body), save = $('[data-pesave]', body), back = $('[data-peback]', body), was = [t.value, d.value]; el._half = () => t.value !== was[0] || d.value !== was[1];
      const press = () => { $$('[data-pew]', body).forEach(b => b.setAttribute('aria-pressed', String(b.dataset.pew === t.value.trim()))); $$('[data-ped]', body).forEach(b => b.setAttribute('aria-pressed', String(b.dataset.ped === d.value))); }; press();
      body.oninput = press; $('[data-pew]', body).focus({ preventScroll: true });
      const set = (i, v) => { i.value = v; i.dispatchEvent(new Event('input', { bubbles: true })); }; $$('[data-pew]', body).forEach(b => b.addEventListener('click', () => set(t, b.dataset.pew))); $$('[data-ped]', body).forEach(b => b.addEventListener('click', () => set(d, b.dataset.ped)));
      back.addEventListener('click', () => { H.gone(el); card(el, x, title); $('[data-peset]', el).focus({ preventScroll: true }); });
      save.addEventListener('click', async () => { if (!t.value.trim()) { atBtn(save, 'Say what the step is.', 'err'); return t.focus(); } if (!C.ok(d.value)) { atBtn(save, 'Choose the day.', 'err'); return d.focus(); }
        const h = $('h2', el.closest('.tl-sheet') || el), sent = [t.value.trim(), d.value]; if (h) { h.tabIndex = -1; h.focus({ preventScroll: true }); } back.disabled = t.readOnly = d.readOnly = true; $$('.chip', body).forEach(b => { b.disabled = true; }); el._busy = true; BUSY.add(x.key);   // the keyboard stays on the card while it saves
        const l = await H.leadCall(save, 'agent_lead_step', { p_id: id, p: { title: sent[0], due_on: sent[1] } }), here = el.isConnected && !el.hidden && !el.closest('[hidden]');
        el._busy = false; BUSY.delete(x.key); const again = () => { const c = $('#peCard') || card1(x.key); if (c && c !== el && c.dataset.pek === x.key && !c._half) card(c, x, v => { (c.id ? $('#tlSheetH') : $('h2', c)).innerHTML = v; }); }, quiet = H.quiet();   // on a map a buyer may be looking at, nobody is named
        if (!l) { if (!here) H.note(quiet ? 'A next step was not saved. Check you have signal, then set it again.' : `Not saved for ${nameOf(x)}: ${sent[0]}, ${C.short(sent[1])}. ${H.why() || 'Check you have signal'}, then set it again.`, quiet || 8000); back.disabled = t.readOnly = d.readOnly = false; $$('.chip', body).forEach(b => { b.disabled = false; }); if (here && document.activeElement === h) save.focus({ preventScroll: true }); again(); return; }
        const s = (Array.isArray(l) ? l : []).find(k => !k.done_at) || { title: sent[0], due_at: sent[1] + 'T00:00:00Z' };
        // only this card is done with: he may have closed it and begun someone else's while it saved
        const mine = here && (!h || el.contains(document.activeElement) || document.activeElement === h || document.activeElement === document.body), now = el.closest('.tl-sheet'); el._half = null; H.gone(el); if (now && here) H.sheetClose();
        if (!quiet) (here ? toast : H.note)(`Saved${here ? '' : ` for ${nameOf(x)}`}. Next step ${C.short(H.nzDay(s.due_at))}.`); cards(document).forEach(c => { if (c !== el && c.dataset.pek === x.key && c.id !== 'peCard' && !half(c)) { H.gone(c); c.remove(); } }); S.o.stepped(x.goal, { id: s.id, title: s.title, due_at: s.due_at });
        again();
        const a = li(x.key), f = a && $('.ht-a', a); if (mine && f) f.focus({ preventScroll: true }); }); }
    function sheet(x) { const d = H.sheet('', '<div class="pe-card" id="peCard"><div class="pe-body"></div></div>'); if (!d) return; const h = $('#tlSheetH', d); card($('#peCard', d), x, t => { h.innerHTML = t; });
      // half typed beside the chart, before the page was made narrower: it goes on from there
      const was = cards(S.host).find(c => c.dataset.pek === x.key && half(c) && !c._busy), BOXES = ['[data-pet]', '[data-pedate]']; if (was) { const v = BOXES.map(q => $(q, was).value); H.gone(was); was.remove(); step($('#peCard', d), x, t => { h.innerHTML = t; });
        BOXES.forEach((q, i) => { const e = $(q, d); e.dispatchEvent(new InputEvent('beforeinput', { bubbles: true })); e.value = v[i]; e.dispatchEvent(new Event('input', { bubbles: true })); }); }
      d.addEventListener('tlclosed', () => { const l = li(x.key), a = l && $('.ht-a', l); if (a) a.focus({ preventScroll: true }); }); }
    function pick(x) { PICKED = x.key; $$('.ht-row', S.all).forEach(l => { const on = l.dataset.ht === x.key, a = $('.ht-a', l); l.classList.toggle('on', on); if (on) a.setAttribute('aria-current', 'true'); else a.removeAttribute('aria-current'); });
      cards(S.side).forEach(c => { const me = c.dataset.pek === x.key && c._half; if (!me && !half(c)) { H.gone(c); c.remove(); } else c.hidden = !me; }); if (card1(x.key)) return;
      const c = document.createElement('div'); c.className = 'card tight pe-card'; c.innerHTML = '<h2></h2><div class="pe-body"></div>'; S.side.prepend(c); card(c, x, t => { $('h2', c).innerHTML = t; }); }
    return { draw, top };
  };
})();
