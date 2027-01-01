// The appraisal's set-up as seven steps, then Check and send (Tim, 28 December 2026). The rules are steps-core.js's. A step has no boxes of its own:
// it opens two places on the page, and app.js draws the set-up (or Comparables) in one and Sections in the other, showing only that step's
// groups, so each box, check and save is the one it always was. Set-up boxes save as he types; "Looks right, next" saves the rest and ticks the step.
//   const STP = window.STEPUI(H)
//     .hub(id, tpl)      all the steps, how far he is, and the ways on
//     .step(id, n, tpl)  one step; n = APST.CHECK is Check and send
//     .extra(id, k)      one thing added to a short appraisal, on its own screen (138; the list of them is quick-ui.js's Add more)
//     .cardHTML(rec)     the progress card on the home's page        .on(rec)   whether an appraisal is set up this way (not sent, not loaded by hand)
//     .cutHere(k, id)    "Carry on" where he was cut off, when that is another step's box
(function () {
  window.STEPUI = function (H) {
    const S = window.APST, { $, $$, esc, plink } = H, on = r => !!(r && r.setup && r.setup.v) && r.status !== 'sent' && !window.APPR.isBasic(r.setup);   // (a short one has no steps: quick-ui.js)
   
    const base = (id, tpl) => `appraisals/${tpl ? 'templates/' : ''}${id}`, path = (id, n, tpl) => n === S.CHECK ? base(id, tpl) + '/check' : `${base(id, tpl)}/step/${n}`, pill = st => `<span class="pill st-pill" data-st="${st}">${S.PILL[st]}</span>`;
    async function load(id, tpl) { if (tpl) return H.tplRec(id); try { const d = await H.must(H.sb.from('appraisal_views').select('*').eq('id', id)); return (Array.isArray(d) ? d[0] : d) || null; } catch (_) { return null; } }
    const locked = (r, tpl) => tpl ? !!r.archived_at : r.status === 'sent', titleOf = (r, tpl) => tpl ? r.name : r.address || r.title || '';
    // the steps as a list: the whole of it on the hub, and down the side of a step on a laptop
    const listHTML = (r, tpl, at) => S.list(tpl).map(s => { const st = tpl ? '' : S.stateOf(r, s.n), need = tpl ? '' : S.needs(r, s.n);
      return `${s.page && !tpl ? `<li class="st-page">${esc(s.page)}</li>` : ''}<li>${plink(path(r.id, s.n, tpl), `<b class="st-num" aria-hidden="true">${st === 'done' ? '✓' : tpl ? '' : s.n}</b><span class="st-what"><strong>${esc(S.nameOf(s.n, tpl))}</strong>${at ? '' : `<span class="small">${esc(need ? 'Still needs ' + need + '.' : tpl ? '' : s.what)}</span>`}</span>${at || tpl ? st === 'done' ? '<span class="st-sr">Done</span>' : '' : pill(st)}`, `st-row${s.n === at ? ' on' : ''}${st ? ' is-' + st : ''}`).replace('<a ', s.n === at ? '<a aria-current="step" ' : '<a ')}</li>`; }).join('')
      + `<li>${plink(path(r.id, S.CHECK, tpl), `<b class="st-num" aria-hidden="true">${tpl ? '' : '›'}</b><span class="st-what"><strong>${esc(S.nameOf(S.CHECK, tpl))}</strong>${at ? '' : `<span class="small">${tpl ? '' : 'What is left, then send it or present it.'}</span>`}</span>`, `st-row${at === S.CHECK ? ' on' : ''}`).replace('<a ', at === S.CHECK ? '<a aria-current="step" ' : '<a ')}</li>`;
    const bar = r => `<div class="st-bar" role="img" aria-label="${S.doneCount(r)} of ${S.LAST} done">${S.STEPS.map(s => `<i class="${S.stateOf(r, s.n) === 'done' ? 'on' : ''}"></i>`).join('')}</div>`;
    const carry = r => { const n = S.next(r); return plink(path(r.id, n), n === S.CHECK ? 'Check and send' : S.doneCount(r) ? 'Carry on' : 'Start', 'btn primary'); };
    const cardHTML = r => `<div class="st-card" data-stcard="${esc(r.id)}"><p style="margin:0"><strong>${S.doneCount(r)} of ${S.LAST} done.</strong> ${esc(S.upNext(r))}</p>${bar(r)}<div class="toolbar" style="margin:8px 0 0">${carry(r)}${plink(`${base(r.id)}/steps`, 'All the steps', 'btn ghost')}${plink(base(r.id), 'See their pages', 'btn ghost')}</div></div>`;
    // an appraisal with no steps to show: sent, archived, or loaded by hand
    function noSteps(r, tpl) {
      const hand = !(r.setup && r.setup.v); H.actions(false);
      H.main().innerHTML = `<div class="view-pad" id="stNone"><span class="agent-flag af-plain">Only you see this</span><h1 translate="no">${esc(titleOf(r, tpl) || 'Appraisal')}</h1><div class="card note tight"><p class="small" style="margin:0">${hand ? 'This appraisal was loaded by hand, so it has no set-up steps.' : tpl ? 'This template is archived, so it can\'t be changed. Restore it on Templates to change it.' : 'This appraisal has been sent, so it can\'t be changed. A sent copy never changes.'}</p></div><div class="toolbar">${tpl ? plink('appraisals/templates', 'Templates', 'btn primary') : plink(base(r.id), 'Open the appraisal', 'btn primary')}</div></div>`; H.top();
    }
    async function hub(id, tpl) {
      H.header(tpl ? 'Template' : 'Appraisal', '', 0); H.actions(false); document.body.classList.remove('apv-present'); const seq = H.seq(), r = await load(id, tpl); if (seq !== H.seq()) return;
      if (!r) return H.missing(); if (!(r.setup && r.setup.v) || locked(r, tpl)) return noSteps(r, tpl);
      H.main().innerHTML = `<div class="view-pad st-hub" id="stHub"><span class="agent-flag af-plain">Only you see this</span><h1 translate="no">${esc(titleOf(r, tpl) || 'No address yet')}</h1>
        ${tpl ? '<p class="lede">What every new appraisal from this template starts with. Changing it never changes one already started.</p>' : `<p class="lede">${r.prepared_for ? `Appraisal for <span translate="no">${esc(r.prepared_for)}</span>. ` : ''}<strong>${S.doneCount(r)} of ${S.LAST} done.</strong> ${esc(S.upNext(r))}</p>${bar(r)}<div class="toolbar">${carry(r)}${plink(base(id), 'See their pages', 'btn ghost')}${plink(base(id) + '/present', 'Present', 'btn ghost')}</div>`}
        <ol class="st-list" id="stList">${listHTML(r, tpl)}</ol>
        <p class="small">In the order they read it. Go to any step, in any order.</p>
        <div class="toolbar" id="stFoot">${plink(tpl ? base(id, true) : base(id) + '/setup', 'Everything on one page', 'btn ghost')}${tpl ? plink('appraisals/templates', 'All templates', 'btn ghost') : ''}</div></div>`;
      H.top();
    }
    // what he can see beside a step's boxes, so he needn't go looking: read once the step is up, and never in its way
    const beside = { 1: '<div id="stFacts"></div>', 3: () => `<details class="pfold" id="stTabs"><summary><span class="pfold-t">Browser tabs to open</span><small class="pfold-f">REINZ first</small></summary><div class="pfold-b"><ul class="small">${H.tabs().map(t => `<li><strong>${esc(t[1])}</strong>. ${esc(t[2])}</li>`).join('')}</ul></div></details>`, 4: '<div id="stSold"></div>',
      5: r => H.okId(r.property_id) ? `<p class="small" id="stCal">Their dates week by week, and what happens in each, are on ${plink(`properties/${r.property_id}/campaign`, 'Your campaign', 'btn link')}.</p>` : '' };
    async function fill(r, n, shell) {
      const pid = r.property_id, put = (q, h) => { const e = $(q); if (e && shell.isConnected) e.innerHTML = h; }, money = v => window.APPR.dollars(v);
      if (n === 1 && H.okId(pid)) { let f = [], c = 0; try { f = await H.facts(pid); } catch (_) { } try { const { data } = await H.sb.from('property_documents').select('id,kind,archived_at').eq('property_id', pid); c = (data || []).filter(d => d.kind === 'Photo' && !d.archived_at).length; } catch (_) { }
        put('#stFacts', `<h2>The home</h2><div class="card tight"><p style="margin:0 0 6px"><strong translate="no">${esc(r.address || 'No address yet')}</strong></p>${f.length ? `<p class="small" style="margin:0 0 6px">${f.map(x => `${esc(x.label)}: ${esc(x.value)}`).join(' · ')}</p>` : '<p class="small" style="margin:0 0 6px">No details on its file yet.</p>'}<p class="small" style="margin:0">${c ? `${c} photo${c === 1 ? '' : 's'} on file.` : 'No photos on file yet.'} ${plink(`properties/${pid}`, 'Open its file', 'btn link')}</p></div>`); }
      if (n === 4) { let l = []; try { const { data } = await H.sb.from('appraisal_comps').select('id,address,price,sold_on,status,shown,position').eq('appraisal_id', r.id).order('position'); l = (data || []).filter(c => c.status !== 'listed' && c.shown !== false && +c.price > 0); } catch (_) { }
        const p = l.map(c => +c.price); put('#stSold', `<h2>What your comparables sold for</h2><div class="card tight">${l.length ? `<ul class="st-sold">${l.map(c => `<li><span translate="no">${esc(String(c.address || '').split(',')[0])}</span><span>${c.sold_on ? `<span class="small">${esc(H.fmtDate(c.sold_on))}</span> ` : ''}<strong>${esc(money(c.price))}</strong></span></li>`).join('')}</ul>${l.length > 1 ? `<p class="small" style="margin:6px 0 0">From ${esc(money(Math.min(...p)))} to ${esc(money(Math.max(...p)))}.</p>` : ''}` : '<p class="small" style="margin:0">No sold comparables yet.</p>'}<p class="small" style="margin:6px 0 0">${plink(path(r.id, 3), 'Change them in step 3', 'btn link')}</p></div>`); }
    }
    // Check and send: what it can't be written without, what he hasn't been to, and words of his that haven't gone in
    function checkHTML(r) {
      const K = H.keep(), miss = S.missing(r), look = S.STEPS.filter(s => S.stateOf(r, s.n) === 'look'), held = K.left('appr', r.id).filter(x => x.why || x.two).concat(K.left('absw', r.id)), li = (n, a, b) => `<li>${plink(path(r.id, n), `<span class="st-what"><strong>${esc(a)}</strong><span class="small">${esc(b)}</span></span><b aria-hidden="true">›</b>`, 'st-row')}</li>`;
      return `<div id="stCheck">${miss.length ? `<h2>Before it can go</h2><ul class="st-list">${miss.map(x => li(x.n, 'Choose ' + x.need, `Step ${x.n}: ${x.name}`)).join('')}</ul>` : `<div class="card tight st-ready" id="stReady"><p style="margin:0"><strong>Nothing it needs is missing.</strong> It can be sent or presented.</p></div>`}
        ${held.length ? `<h2>Typed, but not in it yet</h2><ul class="st-list" id="stHeld">${held.map(x => { const n = S.stepOf(x.f); return n ? li(n, x.label, x.two ? 'Changed on two devices: choose one' : x.why || `Kept on this device. Save it in step ${n}`) : ''; }).join('')}</ul>` : ''}
        ${look.length ? `<h2>Not looked at yet</h2><ul class="st-list" id="stLook">${look.map(s => li(s.n, S.nameOf(s.n), s.what)).join('')}</ul>` : ''}
        <div class="toolbar">${plink(base(r.id), 'See their pages', 'btn ghost')}${plink(base(r.id) + '/present', 'Present', 'btn ghost')}</div></div>`;
    }
    const say = (t, kind, later) => { const e = $('#stMsg'); if (!e) return; e.innerHTML = t ? `<div class="card ${kind === 'err' ? 'warnc' : 'note'} tight"><p style="margin:0">${esc(t)}</p>${later ? '<div class="toolbar" style="margin:8px 0 0"><button class="btn ghost" type="button" id="stLater">Leave it for later</button></div>' : ''}</div>` : ''; if (t) e.scrollIntoView({ block: 'center' }); if (later) $('#stLater').addEventListener('click', later); };
    // the step he has just looked at, onto the record as it is now
    async function tick(id, n) { for (let i = 0; i < 4; i++) { const r = await load(id); if (!r) return { error: { message: 'It isn\'t there any more.' } }; const t = S.tick(r, n); if (JSON.stringify(t) === JSON.stringify(r.setup.steps)) return {};
        const q = await H.sb.rpc('agent_appraisal_keep', { p_id: id, p_seen: r.updated_at, p_setup: Object.assign({}, r.setup, { steps: t }), p_fields: null, p_sections: null, p_title: null, p_prepared_for: null, p_private_notes: null }); if (q.error || !q.data) return { error: q.error || {} }; if (!q.data.moved) return {}; } return { error: { message: 'It is being changed on your other device. Try again.' } }; }
    async function step(id, n, tpl) {
      const seq = H.seq(), r = await load(id, tpl); if (seq !== H.seq()) return; if (!r) return H.missing(); if (!(r.setup && r.setup.v) || locked(r, tpl)) return noSteps(r, tpl);
      const chk = n === S.CHECK, s = S.step(n), sec = S.secKeys(n).length > 0 && !(tpl && n === 2), more = beside[n], x = tpl || !more ? '' : typeof more === 'function' ? more(r) : more, nx = S.near(n, 1, tpl), bk = S.near(n, -1, tpl), body = '<div id="stBody"><div class="loading">Loading...</div></div>', secs = sec ? '<div id="stSec"><div class="loading">Loading...</div></div>' : '';
      H.header(chk || tpl ? S.nameOf(n, tpl) : `Step ${n} of ${S.LAST}`, '', chk ? 100 : Math.round(n / (S.LAST + 1) * 100)); document.body.classList.remove('apv-present');
      H.main().innerHTML = `<div class="view-pad st" id="stPage" data-n="${n}"><nav class="st-side" aria-label="The steps"><ol class="st-list">${listHTML(r, tpl, n)}</ol></nav><div class="st-main"><span class="agent-flag af-plain">Only you see this</span><p class="small st-at">${tpl ? 'Template: ' : ''}<span translate="no">${esc(titleOf(r, tpl))}</span></p><h1>${esc(S.nameOf(n, tpl))}</h1>
        ${chk ? tpl ? '' : checkHTML(r) : tpl ? '' : `<p class="lede">${esc(s.what)}</p>`}${n === 1 ? '' : x}
        ${chk && !tpl ? `<details class="pfold" id="stMore"><summary><span class="pfold-t">Private notes</span><small class="pfold-f">Headings and order too</small></summary><div class="pfold-b">${body}</div></details>` : n === 1 ? body + x + secs : secs + body}
        <div id="stMsg" role="status"></div></div></div>`;
      const shell = $('#stPage'), go = p => H.portalNav(p);
      H.actions(true, 'Back', chk ? tpl ? 'Done' : S.missing(r).length ? `Go to step ${S.missing(r)[0].n}` : 'On to send' : tpl ? 'Next' : 'Looks right, next'); H.chrome();
      const next = async later => {
        if (!shell.isConnected) return; say(''); if (chk && !tpl && S.missing(r).length) return go(path(id, S.missing(r)[0].n));
        if (!later) {
          const a = H.secNow(), b = H.setNow(), no = (t, e) => say(t || (H.netErr(e) ? 'Not saved. Check you have signal, then try again.' : 'Not saved: ' + ((e && e.message) || 'try again.')), 'err');
          if ((sec && !a) || (n !== 3 && !b)) return no('This step is still loading. Try again in a moment.');
          if (b) { const bad = await b.save(); if (!shell.isConnected) return; if (bad) return no(bad); }
          if (a && a.dirty()) { const ok = await a.save($('#absSave')); if (!shell.isConnected) return; if (!ok) { const m = $('#bn-absSave'); return no((m && m._msg) || 'Not saved. Try again.'); } if (a.dirty()) return no('What you changed while it saved isn\'t saved yet. Tap next again.'); }
          if (!tpl && !chk) { const now = await load(id); if (!shell.isConnected) return; const need = now ? S.needs(now, n) : ''; if (need) return say(`This step still needs ${need}.`, 'err', () => next(true));
            const t = await tick(id, n); if (!shell.isConnected) return; if (t.error) return no('', t.error); }
        }
        return go(chk ? tpl ? 'appraisals/templates' : base(id) + '/send' : path(id, nx, tpl));
      };
      H.steer(() => go(bk ? path(id, bk, tpl) : base(id, tpl) + '/steps'), () => next(false));
      H.top(); if (!tpl) fill(r, n, shell);
      if (n === 3) await H.comps(id); else await H.setup(id, tpl);
      if (sec && shell.isConnected) await H.sections(id, tpl);
    }
    /* one short process (138): one of the things he can add to a short appraisal, or his fee, its template and the rest, on a screen of its own. The boxes, the checks and the saves are
       the set-up's and Sections' own, as on a step: this only opens the places they are drawn in, and says which of their groups to show (data-x). Done goes back to Add more */
    async function extra(id, k) {
      const A = window.APPR, seq = H.seq(), r = await load(id), back = base(id) + '/add'; if (seq !== H.seq()) return; if (!r) return H.missing(); if (!(r.setup && r.setup.v) || locked(r)) return noSteps(r);
      if (!S.X[k] || !A.isShort(r.setup) || (A.EXTRA_KEYS.includes(k) && !A.hasExtra(r.setup, k))) return H.instead(A.isBasic(r.setup) ? back : base(id) + '/steps');
      const n = S.XSTEP[k] || A.extraStep(k), set = k === 'comps' || S.extraKeys(k).length > 0, sec = S.extraSec(k).length > 0, name = S.XNAME[k] || A.extraName(k), own = A.EXTRA_KEYS.includes(k);
      H.header(r.address || 'Appraisal', '', 0); document.body.classList.remove('apv-present');
      H.main().innerHTML = `<div class="view-pad st st-x" id="stPage" data-n="${n}" data-x="${k}"><div class="st-main"><span class="agent-flag af-plain">Only you see this</span><h1>${esc(name)}</h1>
        ${sec ? '<div id="stSec"><div class="loading">Loading...</div></div>' : ''}${set ? '<div id="stBody"><div class="loading">Loading...</div></div>' : ''}<div id="stMsg" role="status"></div>${own ? '<div class="toolbar"><button class="btn link" type="button" id="stOff">Take this off</button></div>' : ''}</div></div>`;
      const shell = $('#stPage'), go = () => H.portalNav(back); H.actions(true, 'Back', 'Done'); H.chrome();
      const done = async off => {
        if (!shell.isConnected) return; say(''); const a = H.secNow(), b = H.setNow(), no = (t, e) => say(t || (H.netErr(e) ? 'Not saved. Check you have signal, then try again.' : 'Not saved: ' + ((e && e.message) || 'try again.')), 'err');
        if ((sec && !a) || (set && k !== 'comps' && !b)) return no('This is still loading. Try again in a moment.');
        if (b && set) { const bad = await b.save(); if (!shell.isConnected) return; if (bad) return no(bad); }
        if (a && a.dirty()) { const ok = await a.save($('#absSave')); if (!shell.isConnected) return; if (!ok) { const m = $('#bn-absSave'); return no((m && m._msg) || 'Not saved. Try again.'); } if (a.dirty()) return no('What you changed while it saved isn\'t saved yet. Tap Done again.'); }
        if (off) { const q = await H.extras(id, L => L.filter(x => x !== k)); if (!shell.isConnected) return; if (q.bad) return no(q.bad); }
        return go();
      };
      H.steer(go, () => done()); if (own) $('#stOff').addEventListener('click', () => done(true)); H.top();
      if (k === 'comps') await H.comps(id); else if (set) await H.setup(id);
      if (sec && shell.isConnected) await H.sections(id);
    }
    // "You were part way through this", where the box is another step's: its Carry on goes there
    function cutHere(kind, id, tpl) {
      const f = H.keep().cutAt(kind, id), n = f ? S.stepOf(f) : 0, shell = $('#stPage'), b = shell && $(`[data-kpcut="${CSS.escape(kind + ':' + id)}"] [data-kpgo]`, shell);
      if (b && shell.dataset.x) { const k = f ? S.extraOf(f) : '', x = shell.dataset.x; if (f && k !== x) b.outerHTML = plink(`${base(id)}/${k ? 'add/' + k : 'basic'}`, k ? 'Carry on with it' : 'Carry on with the appraisal', 'btn ghost'); return; }
      if (!b || !n || n === +shell.dataset.n) return;
      b.outerHTML = plink(path(id, n, tpl), `Carry on in ${n === S.CHECK ? 'Check and send' : 'step ' + n}`, 'btn ghost');
    }
    return { hub, step, extra, cardHTML, on, cutHere };
  };
})();
