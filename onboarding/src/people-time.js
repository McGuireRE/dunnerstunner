// Leads, Timeline, one row a person (121; onboarding/LEADS-CHART-PLAN.md): the drawing, the person's card and "Set next step". Who is on it and in what order is
// people-time-core.js; the chart itself (weeks, months, year, Today, the box that scrolls, Back) is the homes' own, PT.chart in pipeline-time.js. Nothing is kept
// here: the next step is the goal's own (agent_lead_step), the same one Home and the profile show.
(function () {
  window.PEOPLETIME = function (H) {
    const { $, $$, esc, atBtn, toast, plink, PT } = H, C = window.TLC, R = window.PTC, TL = window.TILES; let PICKED = null;
    const homeOf = l => H.tileAddr(l.address || l.place) || 'Address not known yet', nameOf = r => r.cid ? r.name : homeOf(r.goal);
    const legend = `<p class="small ht-key" aria-hidden="true">${[1, 2, 3, 4].map(k => `<span><i class="pe-b s${k}"></i>${R.STEPS[k]}</span>`).join('')}<span><i class="tlg-mark made"></i>You got in touch</span><span><i class="tlg-mark task"></i>Next step</span><span><i class="tlg-mark late"></i>Overdue</span><span><i class="pe-fu"></i>Follow-up due (4 to 6 weeks)</span><span><i class="pe-when"></i>When they want to sell</span><span><i class="ht-now"></i>Today</span></p>`;
    // the switch, and the order beside it on People. H.tfChip: kept with the other choices of the Leads page
    const chips = (st, k, list, label) => `<span class="ht-zoom" role="group" aria-label="${label}">${list.map(([v, t]) => H.tfChip(st, k, v, t)).join('')}</span>`;
    const top = (st, people) => `<div class="pe-ctl">${chips(st, 'rows', [['people', 'People'], ['property', 'Property']], 'What each row is')}${people ? `<span class="pe-ord"><span class="small" aria-hidden="true">Order</span>${chips(st, 'order', [['urgency', 'Urgency'], ['progress', 'Progress']], 'Order')}</span>` : ''}</div>`;

    // o: { st, D (PT.load), rows, dnc (how many are left out), empty, place, stepped(goal, step) }
    function draw(host, o) {
      const td = o.D.today, by = o.st.order, wide = PT.wide(), left = o.dnc ? `<p class="small pe-dnc">${o.dnc === 1 ? '1 person marked do not contact is' : `${o.dnc} people marked do not contact are`} not shown.</p>` : '';
      if (!o.rows.length) { host.innerHTML = `${top(o.st, true)}<div class="card note tight"><p class="small" style="margin:0">${o.empty}</p></div>${left}`; return; }
      const r = R.span(o.rows, td), pc = d => C.diff(r.from, d) / r.days * 100, at = d => Math.max(0, Math.min(100, pc(d))).toFixed(3) + '%', wd = (a, b) => (Math.min(100, pc(b)) - Math.max(0, pc(a))).toFixed(3) + '%', inside = d => d >= r.from && d < r.to;
      const track = x => x.bars.filter(b => b.to > r.from).map(b => `<i class="pe-b s${b.step}" style="left:${at(b.from)};width:${wd(b.from, b.to)}"></i>`).join('') + (x.follow && x.follow[1] > r.from ? `<i class="pe-fu" style="left:${at(x.follow[0])};width:${wd(...x.follow)}"></i>` : '')
        + x.touches.filter(inside).map(d => `<i class="tlg-mark made" style="left:${at(d)}"></i>`).join('') + (x.next && inside(x.next.day) ? `<i class="tlg-mark ${x.late ? 'late' : 'task'}" style="left:${at(x.next.day)}"></i>` : '')
        + (x.want && x.want.day && inside(x.want.day) ? `<i class="pe-when" style="left:${at(x.want.day)}"><span>${esc(x.want.say)}</span></i>` : '');
      const said = x => [x.cid && homeOf(x.goal), R.STEPS[x.step], x.next ? `${x.late ? 'overdue since' : 'next step'} ${C.short(x.next.day)}: ${x.next.title}` : 'no next step', x.last ? 'last in touch ' + R.ago(x.last, td) : 'no contact yet', x.want && 'wants to sell: ' + x.want.say].filter(Boolean).join('. ');
      const row = x => `<li class="ht-row" data-ht="${esc(x.key)}"><div class="ht-nm"><button type="button" class="ht-a"${wide ? '' : ' aria-haspopup="dialog"'}><strong translate="no">${esc(nameOf(x))}</strong><span class="ht-go${by === 'progress' && x.late ? ' late' : ''}" aria-hidden="true"><span>${esc(R.line(x, by, td))}</span></span><span class="tl-sr">${esc(said(x))}</span></button></div><div class="ht-tr" aria-hidden="true">${track(x)}</div></li>`;
      const { all, side } = PT.chart(host, { r, today: td, cls: 'pe', back: .48, top: top(o.st, true), legend, foot: left, place: o.place, label: 'Your leads, one row a person. It scrolls sideways.', side: 'The person picked',
        rows: R.groups(o.rows, by, td).map(([t, l]) => `<h3 class="pe-grp"><span>${t} <em>${l.length}</em></span></h3><ul class="ht-rows">${l.map(row).join('')}</ul>`).join('') });
      const find = k => o.rows.find(x => x.key === k), li = k => $$('.ht-row', all).find(x => x.dataset.ht === k);
      all.addEventListener('click', e => { const l = e.target.closest('.ht-row'), x = l && find(l.dataset.ht); if (x) (PT.wide() ? pick : sheet)(x); });

      // the card: who, where, how far along, what is next. el: where it is drawn; done: after a step is saved
      function card(el, x, title, done) {
        const td_ = o.D.today, g = x.goal, prof = window.LTAG.goalTo(g), src = TL.word(TL.SOURCES, TL.sourceOf(g)), road = R.STEPS.slice(1).concat('Appraisal'), more = x.goals.filter(l => l !== g && homeOf(l) !== homeOf(g));
        title(x.cid ? x.people.map(p => H.dncTag(p.contact_id)).join('') + `<span translate="no">${esc(R.names(x.people.map(p => p.name)) || 'Name not known')}</span>` : `<span translate="no">${esc(homeOf(g))}</span>`);
        el.innerHTML = `<p class="small pe-at"><span translate="no">${esc([x.cid ? homeOf(g) : 'Owner not known'].concat(more.map(homeOf)).join(' and '))}</span>${src ? ' · ' + esc(src) : ''}</p>
          <ol class="pe-road">${road.map((w, i) => `<li${i + 1 === x.step ? ' class="cur" aria-current="step"' : ''}><i${i < x.step ? ` class="pe-b s${i + 1}"` : ''}></i>${w}</li>`).join('')}</ol>
          <p><strong>Next:</strong> ${x.next ? `<span translate="no">${esc(x.next.title)}</span>, ${x.late ? '<span class="pe-late">was due ' : '<span>'}${esc(C.short(x.next.day))}</span>` : 'nothing set'}</p><p><strong>Last in touch:</strong> ${x.last ? R.ago(x.last, td_) : 'not yet'}</p>${x.want ? `<p><strong>Wants to sell:</strong> ${esc(x.want.say)}</p>` : ''}
          <div class="toolbar pe-go"><button type="button" class="btn ${x.next ? 'ghost' : 'primary'}" data-peset>${x.next ? 'Change next step' : 'Set next step'}</button>${x.cid ? '<a class="btn ghost" data-pecall style="visibility:hidden">Call</a>' : ''}${plink(prof, 'Open profile', 'btn ghost')}</div>`;
        $('[data-peset]', el).addEventListener('click', () => step(el, x, title, done, () => { card(el, x, title, done); $('[data-peset]', el).focus({ preventScroll: true }); }));
        // Call keeps its place while it is asked for, so nothing moves under his finger, and goes when there is no way to call them
        const b = $('[data-pecall]', el); if (b) H.callTo(x.cid).then(to => { if (!b.isConnected) return; if (to) { b.href = to; b.style.visibility = ''; } else b.remove(); }); }
      function step(el, x, title, done, back) {
        const td_ = o.D.today, days = [[1, 'Tomorrow'], [7, 'Next week'], [35, 'In 5 weeks']].map(([n, t]) => [C.add(td_, n), t]), words = ['Call', 'Text', 'Visit', 'Letter']; title('Next step');
        el.innerHTML = `<p class="small pe-at"><span translate="no">${esc(nameOf(x))}</span></p><div class="pe-pick" role="group" aria-label="What">${words.map(w => `<button type="button" class="chip lt-chip" data-pew="${w}">${w}</button>`).join('')}</div>
          <label class="f" for="peT">What to do</label><input type="text" id="peT" maxlength="200" autocomplete="off" value="${esc(x.next ? x.next.title : 'Call')}"><div class="pe-pick" role="group" aria-label="When">${days.map(([d, t]) => `<button type="button" class="chip lt-chip" data-ped="${d}">${t}</button>`).join('')}</div>
          <label class="f" for="peD">Day</label><input type="date" id="peD" value="${x.next && !x.late ? x.next.day : days[x.step === 3 ? 2 : 0][0]}"><div class="toolbar pe-go"><button type="button" class="btn primary" data-pesave>Save</button><button type="button" class="btn ghost" data-peback>Back</button></div>`;
        const t = $('#peT', el), d = $('#peD', el), save = $('[data-pesave]', el), press = () => { $$('[data-pew]', el).forEach(b => b.setAttribute('aria-pressed', String(b.dataset.pew === t.value.trim()))); $$('[data-ped]', el).forEach(b => b.setAttribute('aria-pressed', String(b.dataset.ped === d.value))); }; press();
        el.oninput = press; $('[data-pew]', el).focus({ preventScroll: true });
        const set = (i, v) => { i.value = v; i.dispatchEvent(new Event('input', { bubbles: true })); }; $$('[data-pew]', el).forEach(b => b.addEventListener('click', () => set(t, b.dataset.pew))); $$('[data-ped]', el).forEach(b => b.addEventListener('click', () => set(d, b.dataset.ped)));
        $('[data-peback]', el).addEventListener('click', () => { H.gone(el); back(); });
        save.addEventListener('click', async () => { if (!t.value.trim()) { atBtn(save, 'Say what the step is.', 'err'); return t.focus(); } if (!C.ok(d.value)) { atBtn(save, 'Choose the day.', 'err'); return d.focus(); }
          const l = await H.leadCall(save, 'agent_lead_step', { p_id: x.goal.id, p: { title: t.value.trim(), due_on: d.value } }); if (!l) return; const s = (Array.isArray(l) ? l : []).find(k => !k.done_at) || { title: t.value.trim(), due_at: d.value + 'T00:00:00Z' };
          done(); toast(`Saved. Next step ${C.short(H.nzDay(s.due_at))}.`); o.stepped(x.goal, { id: s.id, title: s.title, due_at: s.due_at }); const a = $$('.ht-row', host).find(z => z.dataset.ht === x.key), f = a && $('.ht-a', a); if (f) f.focus({ preventScroll: true }); }); }
      function sheet(x) { const d = H.sheet('', '<div class="pe-card" id="peCard"></div>'); if (!d) return; const h = $('#tlSheetH', d); card($('#peCard', d), x, t => { h.innerHTML = t; }, () => H.sheetClose());
        d.addEventListener('tlclosed', () => { const l = li(x.key), a = l && $('.ht-a', l); if (a) a.focus({ preventScroll: true }); }); }
      function pick(x) { PICKED = x.key; $$('.ht-row', all).forEach(l => { const on = l.dataset.ht === x.key, a = $('.ht-a', l); l.classList.toggle('on', on); if (on) a.setAttribute('aria-current', 'true'); else a.removeAttribute('aria-current'); });
        H.gone(side); side.innerHTML = '<div class="card tight pe-card"><h2></h2><div></div></div>'; const h = $('h2', side); card(h.nextElementSibling, x, t => { h.innerHTML = t; }, () => { }); }
      if (wide) pick(find(PICKED) || R.groups(o.rows, by, td)[0][1][0]); }
    return { draw, top };
  };
})();
