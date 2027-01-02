// The sellers' marketing plan (Tim, 28 December 2026: "completed right there at the appraisal"; "I can review it and uh, make corrections after the
// fact as well"). The rules and the money are plan-core.js's (APL), the items and prices catalogue.js's.
//   const PLU = window.PLANUI(H)
//     .attach(o)      the builder on page two of an appraisal, opened by any [data-plan-build] button in o.doc, drawn in its [data-plan-box]
//        o: { doc, mode: 'vendor' | 'tim' | 'read', key (whose draft, on this device), plans (the plans section's items), ranges, prep (work from
//        "Before you sell"), pics: () => Promise of { kind: address }, st: { mine, mine_id, mine_at, settled, settled_id, settled_at, closed }, load: () => Promise
//        of those as the database has them, send: (plan, st) => Promise of { ok, msg, stale, st }, reach }
//     .own(rec)       { load, send } for Tim's own page and presenting
//     .check(id)      "The marketing they chose": Tim's check of what each seller sent, for an appraisal
//     .examples()     the example pictures, one for each kind of marketing
//     .examplesNow()  Promise of { kind: address } of the ones he has now       .examplePaths()  their paths, for the copies made at Send
(function () {
  window.PLANUI = function (H) {
    const A = window.APL, PK = window.PACKUI(H), { $, $$, esc, sb } = H, nm = s => `<span translate="no">${esc(s)}</span>`;
    const cash = n => '$' + Number(n).toLocaleString('en-NZ', Math.round(n) === n ? {} : { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`, list = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
    const itemName = (id, n) => { const i = ITEMS[id]; return (i ? i.name : id) + (i && i.qty && n > 1 ? ` × ${n}` : ''); };
    const asks = p => p.ask ? `, plus ${plural(p.ask, 'quote')}` : '';
    const totalHTML = p => `<strong class="apl-n">${esc(cash(p.total))}</strong> <span>incl. GST${asks(p)}</span>`;
    const why = PK.why;
    const linesOf = (plan, whose) => CATALOGUE.flatMap(s => s.items).filter(i => plan.sel[i.id]).map(i => itemName(i.id, plan.sel[i.id])).concat(A.limOwn(plan) ? [`LIM report, supplied by ${whose}`] : [], plan.prep || []);
    const listHTML = plan => `<ul class="apl-list">${linesOf(plan, 'them').map(x => `<li>${esc(x)}</li>`).join('')}</ul>`;
    // what changed from one plan to another, in words: { added, out, lim: who supplies the LIM now, if that changed }. A different number of the same thing says both
    function changes(from, to) {
      const added = [], out = [], lim = A.limOwn(from) === A.limOwn(to) ? '' : A.limOwn(to) ? 'own' : 'tim', a = from.sel, b = to.sel, tm = k => /^tm_/.test(k);
      A.diff(a, b).forEach(d => { if (d.id === 'lim') return; if (tm(d.id) && Object.keys(d.now ? a : b).some(tm)) return; if (d.was && d.now) added.push(`${itemName(d.id)}: ${d.now} in place of ${d.was}`); else (d.now ? added : out).push(itemName(d.id, d.now || d.was)); });
      (to.prep || []).filter(x => !(from.prep || []).includes(x)).forEach(x => added.push(x)); (from.prep || []).filter(x => !(to.prep || []).includes(x)).forEach(x => out.push(x));
      return { added, out, lim };
    }
    const changeHTML = (c, who) => (!c.lim ? '' : `<p>${c.lim === 'tim' ? 'Tim will order' : who === 'Tim' ? 'You\'ll supply' : 'They\'ll supply'} the LIM report.</p>`) + (c.added.length ? `<p><strong>${who} added:</strong> ${esc(list(c.added))}.</p>` : '') + (c.out.length ? `<p><strong>${who} took out:</strong> ${esc(list(c.out))}.</p>` : '');

    // ── the draft on this device: what is ticked is never lost to a lost signal, a call or a closed page. Each says which lists it was started from
    // (tag), so one from before a newer list is offered, never put over it, whatever this device's clock says
    const store = { get(k) { try { const d = JSON.parse(localStorage.getItem('aplDraft:' + k) || 'null'); return d && d.plan && d.plan.sel ? d : null; } catch (_) { return null; } },
      put(k, plan, tag) { try { localStorage.setItem('aplDraft:' + k, JSON.stringify({ plan, tag: tag || '' })); } catch (_) { } }, drop(k) { try { localStorage.removeItem('aplDraft:' + k); } catch (_) { } } };
    const canon = x => x && typeof x === 'object' ? Array.isArray(x) ? x.map(canon) : Object.fromEntries(Object.keys(x).sort().map(k => [k, canon(x[k])])) : x, eq = (a, b) => JSON.stringify(canon(a || null)) === JSON.stringify(canon(b || null));
    const sameList = (a, b) => eq([a.sel, a.base || null, a.prep || []], [b.sel, b.base || null, b.prep || []]);
    const tagOf = st => [st.mine_id, st.settled_id].map(x => x || '').join('|');
    // a list as it was sent or settled: the total it was given then, though a price in the catalogue has changed since
    const asKept = p => typeof p.total === 'number' ? { total: p.total, ask: +p.on_request || 0 } : A.price(p);
    const keptLines = p => { const L = linesOf(A.clean(p), 'you'), gone = Object.keys(p.sel || {}).filter(k => !ITEMS[k] && k !== 'lim_own').length; return L.concat(gone ? [`${plural(gone, 'item')} no longer on the price list`] : []); };
    const keptHTML = p => `<ul class="apl-list">${keptLines(p).map(x => `<li>${esc(x)}</li>`).join('')}</ul>`;
    // only the work this version of the appraisal lists can be ticked; what else was on a list is named, never dropped without a word
    const usable = (p, prep) => { const keep = (p.prep || []).filter(x => prep.includes(x)), q = Object.assign({}, p.quoted); (p.prep || []).forEach(x => { if (!prep.includes(x)) delete q[x]; }); return Object.assign({}, p, { prep: keep, quoted: q }); };
    const gone = (p, prep) => (p.prep || []).filter(x => !prep.includes(x)), goneText = L => `${list(L)} ${L.length === 1 ? 'isn\'t' : 'aren\'t'} in the newest version of the appraisal, so ${L.length === 1 ? 'it isn\'t' : 'they aren\'t'} in the list below.`;

    // is this package in Your campaign the one he settled? One settled before 1 January 2027 was kept without its price list's number
    const samePack = (k, plan) => eq(k, A.toPackage(plan)) || (!plan.book && eq(k, A.toPackageOld(plan)));

    /* ── the list on a copy sent before look 21, kept as it was sent: in folds, below the swipe cards. Everywhere else has pack-ui.js's.
       E: { host, plan, prep, pics, quotes, ro, changed(plan) } ── */
    function editor(E) {
      let pics = {}; const refused = {}, ro = !!E.ro, opened = new Set(E.open || []);
      const inPlan = id => !!E.plan.sel[id];
      const picBtn = id => { const k = A.PIC_OF[id]; return k && pics[k] ? `<button type="button" class="apl-pic" data-pic="${esc(k)}" aria-label="See an example: ${esc(A.PICS.find(x => x[0] === k)[1])}"><img src="${esc(pics[k])}" alt="" loading="lazy"></button>` : ''; };
      const quoteBox = (k, on) => E.quotes && on ? `<label class="apl-q"><span>${k in refused ? 'One amount, please, such as 450' : 'Quote, incl. GST'}</span><input type="text" inputmode="decimal" data-nodirty data-quote="${esc(k)}" maxlength="10" value="${esc(k in refused ? refused[k] : (E.plan.quoted || {})[k] || '')}"${k in refused ? ' aria-invalid="true"' : ''} placeholder="$"></label>` : '';
      function row(i) {
        const on = inPlan(i.id), dx = i.id === 'rc_dx', can = A.open(E.plan.sel, i.id), fixed = i.fixed || i.required, n = E.plan.sel[i.id] || 0;
        const price = i.fixed ? 'Included' : i.id === 'lim' && A.limOwn(E.plan) ? cash(0) : i.poa ? ((E.plan.quoted || {})[i.id] ? cash((E.plan.quoted || {})[i.id]) : 'Quote') : dx && !can ? '' : cash(A.unit(i.id, E.plan.sel, A.bookOf(E.plan))) + (i.qty ? ` ${/^[aeiou]/i.test(i.unit[0]) ? 'an' : 'a'} ${i.unit[0]}` : '');
        const lim = i.id === 'lim' && A.limOwn(E.plan), desc = i.required ? lim ? 'You supply it' : 'Required for every campaign' : dx && !can ? (inPlan('rc_plat') ? 'Platinum already includes it' : 'Goes with Bronze, Silver or Gold') : i.group === 'trademe' ? '' : i.desc || '';
        const words = `<span class="apl-w"><span class="apl-t">${esc(i.name)}</span>${desc ? `<span class="small">${esc(desc)}</span>` : ''}</span><span class="apl-p">${esc(price)}</span>`;
        return `<li class="apl-row${on || i.fixed ? ' on' : ''}" data-item="${esc(i.id)}">${i.fixed ? `<div class="apl-l"><span class="apl-k" aria-hidden="true">✓</span>${words}</div>`
          : `<label class="apl-l"><input type="checkbox" data-nodirty data-tick="${esc(i.id)}"${on ? ' checked' : ''}${ro || fixed || (dx && !can) ? ' disabled' : ''}>${words}</label>`}${picBtn(i.id)}
          ${i.qty && on ? `<div class="apl-qty"><button type="button" data-step="-1" aria-label="One fewer: ${esc(i.name)}"${ro ? ' disabled' : ''}>−</button><span role="status">${esc(plural(n, i.unit[0]))}</span><button type="button" data-step="1" aria-label="One more: ${esc(i.name)}"${ro || n >= i.max ? ' disabled' : ''}>+</button></div>` : ''}${i.poa ? quoteBox(i.id, on) : ''}</li>`;
      }
      const secs = () => A.secs(A.bookOf(E.plan)).map((s, x) => ({ key: 's' + x, name: s.sec, note: s.note && !/^(No charge|Platinum)/.test(s.note) ? s.note : '', fixed: s.items.every(i => i.fixed),
        items: s.items.filter(i => i.group !== 'trademe' || i.id === E.plan.band) })).concat(E.prep.length ? [{ key: 'prep', name: 'Getting the home ready', prep: true }] : []);
      const count = s => s.prep ? (E.plan.prep || []).length : s.items.filter(i => inPlan(i.id)).length;
      const countText = s => s.fixed ? 'No charge' : count(s) ? `${count(s)} chosen` : 'None chosen';
      const body = s => s.prep ? `<p class="small">Work Tim has suggested. Each one is quoted before it counts.</p><ul class="apl-rows">${E.prep.map((w, i) => { const on = (E.plan.prep || []).includes(w), q = (E.plan.quoted || {})[w];
          return `<li class="apl-row${on ? ' on' : ''}" data-prep="${i}"><label class="apl-l"><input type="checkbox" data-nodirty data-work="${i}"${on ? ' checked' : ''}${ro ? ' disabled' : ''}><span class="apl-w"><span class="apl-t">${esc(w)}</span></span><span class="apl-p">${q ? esc(cash(q)) : 'Quote'}</span></label>${quoteBox(w, on)}</li>`; }).join('')}</ul>`
        : `${s.note ? `<p class="small">${esc(s.note)}</p>` : ''}<ul class="apl-rows">${s.items.map(row).join('')}</ul>`;
      const draw = () => { E.host.innerHTML = secs().map(s => `<details class="apl-sec" data-sec="${s.key}"${opened.has(s.key) ? ' open' : ''}><summary><span>${esc(s.name)}</span><span class="small" data-count>${countText(s)}</span></summary><div class="apl-in">${body(s)}</div></details>`).join('');
        E.host.querySelectorAll('.apl-sec').forEach(d => d.addEventListener('toggle', () => { if (d.isConnected) opened[d.open ? 'add' : 'delete'](d.dataset.sec); })); };
      // one tap redraws its own part of the list, and any other whose rows it changed, so the page never jumps
      const redraw = focus => { const S = secs(); S.forEach(s => { const d = E.host.querySelector(`[data-sec="${s.key}"]`); d.querySelector('[data-count]').textContent = countText(s); const n = body(s), box = d.querySelector('.apl-in'); if (box.dataset.was !== n) { box.innerHTML = n; box.dataset.was = n; } });
        if (focus) { const f = E.host.querySelector(focus); if (f && !f.disabled) f.focus({ preventScroll: true }); } };
      const put = (p, focus) => { E.plan = p; redraw(focus); E.changed(p); };
      E.host.onchange = e => { const t = e.target; if (ro) return; if (t.dataset.tick) put(A.set(E.plan, t.dataset.tick, t.checked ? 1 : 0), `[data-tick="${t.dataset.tick}"]`);
        if (t.dataset.work) { const w = E.prep[+t.dataset.work], L = (E.plan.prep || []).filter(x => x !== w); put(Object.assign({}, E.plan, { prep: t.checked ? E.prep.filter(x => x === w || L.includes(x)) : L }), `[data-work="${t.dataset.work}"]`); }
        // "450 to 500" isn't an amount: what he typed stays, and it says so
        if (t.dataset.quote) { const k = t.dataset.quote; if (t.value.trim() && !(E.plan.quoted || {})[k]) refused[k] = t.value; else delete refused[k]; const g = (E.plan.quoted || {})[k], li = t.closest('li'), bad = k in refused;
          // its own row only, in place: drawn again, the tick or box he is on his way to would be lost
          li.querySelector('.apl-p').textContent = g ? cash(g) : 'Quote'; t.closest('.apl-q').querySelector('span').textContent = bad ? 'One amount, please, such as 450' : 'Quote, incl. GST'; if (!bad) t.value = g || ''; t[bad ? 'setAttribute' : 'removeAttribute']('aria-invalid', 'true'); delete t.closest('.apl-in').dataset.was; } };
      E.host.oninput = e => { const t = e.target; if (!t.dataset.quote) return; const n = Math.round(A.amount(t.value) * 100) / 100, q = Object.assign({}, E.plan.quoted); if (n > 0 && n <= 1000000) { q[t.dataset.quote] = n; delete refused[t.dataset.quote]; } else delete q[t.dataset.quote]; E.plan = Object.assign({}, E.plan, { quoted: q }); E.changed(E.plan); };
      E.host.onclick = e => { const s = e.target.closest('[data-step]'), p = e.target.closest('[data-pic]');
        if (s && !ro) { const id = s.closest('[data-item]').dataset.item; put(A.set(E.plan, id, (E.plan.sel[id] || 0) + +s.dataset.step), `[data-item="${id}"] [data-step="${s.dataset.step}"]`); }
        if (p) { const k = p.dataset.pic, n = A.PICS.find(x => x[0] === k)[1]; H.look({ items: [{ src: pics[k], alt: n, caption: `${n}: an example, not your home` }], label: 'An example', opener: p }); } };
      draw(); Promise.resolve(E.pics ? E.pics() : {}).then(x => { if (!E.host.isConnected || !x || !Object.keys(x).length) return; pics = x; redraw(); }, () => { });
      return { set: p => { Object.keys(refused).forEach(k => { delete refused[k]; }); E.plan = p; redraw(); E.changed(p); }, plan: () => E.plan };
    }

    /* ── page two of an appraisal ── */
    function attach(o) {
      const box = o.doc && o.doc.querySelector('[data-plan-box]'); if (!box) return;
      // fresh: from look 21 the list is open from the start, with the packages as buttons. bk: the price list this copy was sent with
      const fresh = !(o.look < 21), bk = () => o.book || 1;
      const band = A.bandOf(o.ranges), prep = Array.from(new Set((o.prep || []).filter(Boolean))), st = o.st = o.st || {}, vendor = o.mode === 'vendor', read = () => o.mode === 'read' || !!st.closed;
      // the prices Tim has quoted count on any list opened here, for whatever of it is ticked: a seller's own list never holds them
      const priced = p => Object.assign({}, p, { quoted: Object.assign({}, st.settled ? st.settled.quoted : st.quotes) }), full = p => priced(A.clean(p, band)), begin = k => priced(A.start(k, band, bk(), st.own)), known = p => usable(full(p), prep), newer = () => !!st.mine && (!st.settled || String(st.mine_at) > String(st.settled_at));
      const offered = (o.plans || []).filter(p => PACKAGES[p.key]).map(p => p.key), first = ((o.plans || []).find(p => p.rec && PACKAGES[p.key]) || {}).key || (fresh && (o.plans || []).some(p => p.rec) ? '' : offered[0] || 'premium');
      // what he recommends: a package, or one with changes of his own (o.start: its ticks, with Trade Me as TM, whose band is the home's)
      const begun = () => !fresh || !o.start ? begin(first) : priced(A.recommended(first, band, o.start, bk()));
      // from price list 3 the list opens on Build your own, with nothing ticked unless he recommends a list of his own, and a package is a tap away (Tim, 2 January 2027)
      const boxed = fresh && A.boxed(bk()), mineToo = (o.plans || []).some(p => p.key === 'custom'), opens = () => { const r = begun(); return !boxed || !first || !mineToo || read() ? r : A.withLim(begin(''), A.limOwn(r)); };
      box.innerHTML = '<div data-apl="says"></div><div data-apl="build" class="no-print"></div>'; const says = box.querySelector('[data-apl="says"]'), build = box.querySelector('[data-apl="build"]');
      function sayDraw(note) {
        // nothing promises a change that can't be made: closed, an earlier version, or someone it is shared with
        o.doc.querySelectorAll('[data-plan-build]').forEach(b => { if (!read()) return; if (b.dataset.planBuild === 'custom') b.hidden = true; else b.textContent = 'See what\'s in it'; });
        const s = st.settled ? `<section class="apv-card apl-card" id="aplSettled"><h3 class="apv-h3">${st.sofar ? 'The plan so far' : 'Your plan, checked by Tim'}</h3>${st.settled_at ? `<p class="apv-note">${esc(H.when(st.settled_at))}</p>` : ''}${st.mine && !newer() ? changeHTML(changes(full(st.mine), full(st.settled)), 'Tim') || '<p>Everything you chose is in it.</p>' : ''}${keptHTML(st.settled)}<p>${totalHTML(asKept(st.settled))}</p></section>` : '';
        const m = newer() ? `<section class="apv-card apl-card" id="aplMine"><h3 class="apv-h3">${st.settled ? 'Your newer list' : 'Your list'}</h3><p class="apv-note">Sent to Tim ${esc(H.when(st.mine_at))}. He'll check it and add any quotes. Nothing is booked, and there's nothing to pay.</p>${fresh ? `<div class="apv-print-only">${keptHTML(st.mine)}</div>` : keptHTML(st.mine)}<p>${totalHTML(asKept(st.mine))}</p></section>` : '';
        says.innerHTML = (note ? `<p class="apl-said" role="status">${esc(note)}</p>` : '') + s + m + (st.closed && vendor ? `<p class="apv-note" id="aplClosed">Your agreement has been sent to be signed, so the list is closed. ${esc(o.reach || 'Get in touch with Tim')} to change it.</p>` : '');
        const c = o.doc.querySelector('.apv-plan[data-plan="custom"] [data-plan-build]'); if (c && vendor && !read() && (st.mine || store.get(o.key))) c.textContent = 'Change your list';
      }
      // the lists as the database has them now. Nothing opens over a list this page hasn't read yet
      let ed = null, busy = false, ready = !o.load || !!o.loaded, going = null;
      // the list that was sent, still on this device because the answer was lost: it isn't an unsent one. Once Tim has settled a
      // plan since, the same ticks ask for something back, so they stay
      const tidy = () => { const d = store.get(o.key); if (d && newer() && sameList(known(d.plan), known(st.mine))) store.drop(o.key); };
      const load = () => going = going || Promise.resolve().then(o.load).then(x => { ['mine', 'mine_id', 'mine_at', 'settled', 'settled_id', 'settled_at', 'closed', 'sofar', 'pkg', 'quotes', 'own'].forEach(k => { st[k] = x[k]; });   // own: they supply the LIM, answered before anything else was chosen. quotes: the package's own, when it holds something this list can't, so ticks kept here keep their prices
        ready = true; tidy(); if (box.isConnected && says.isConnected) sayDraw(); }).finally(() => { going = null; });
      async function open(key, quiet) {
        if (!ready) { build.innerHTML = '<section class="apv-card apl" id="aplBuild"><p id="aplWait" role="status" tabindex="-1">Getting your list...</p></section>'; if (!quiet) build.scrollIntoView({ block: 'center' });
          let bad = null; try { await load(); } catch (e) { bad = e; } if (!build.isConnected || !build.querySelector('#aplWait')) return;
          if (!ready) { build.querySelector('.apl').innerHTML = `<p id="aplWait" role="status">Your list didn\'t open${!bad || H.netErr(bad) ? ': there\'s no signal' : ''}. Anything you ticked on this device is kept.</p><button type="button" class="apl-chip" id="aplRetry">Try again</button>`; build.querySelector('#aplRetry').addEventListener('click', () => open(key, quiet)); if (fresh) o.doc.querySelectorAll('.apv-packs').forEach(x => x.classList.remove('apv-print-only')); return; }
          if (fresh) o.doc.querySelectorAll('.apv-packs').forEach(x => x.classList.add('apv-print-only')); }
        const ro = read(), had = ro ? null : store.get(o.key), mineKept = had && (had.tag || '') === tagOf(st) ? had.plan : null, late = had && !mineKept ? known(had.plan) : null;
        const from = mineKept || (newer() ? st.mine : st.settled || st.mine), lateLost = late ? gone(full(had.plan), prep) : [], own = from ? known(from) : null, start = own && !(ro && PACKAGES[key]) ? own : boxed && PACKAGES[key] && key === first ? begun() : PACKAGES[key] ? begin(key) : opens(), lost = own && start === own ? gone(full(from), prep) : [];
        const other = own && !ro && PACKAGES[key] && own.base !== key, h = ro ? `What's in ${PACKAGES[start.base] ? PACKAGES[start.base].name : 'it'}` : 'Build your own';
        const foot = `${ro || !o.send ? '' : `<button type="button" class="apv-cp-btn" id="aplSend">${vendor ? 'Send my choice to Tim' : 'Use this plan'}</button>`}<p class="apl-note" id="aplNote" role="status"></p>`;
        const notes = `${late ? '<p class="apv-note" id="aplLate">Different ticks are kept on this device. <button type="button" class="apl-chip" id="aplUse">Use those ticks</button></p>' : ''}${lateLost.length ? '<p class="apv-note" id="aplLateLost" hidden></p>' : ''}${lost.length ? `<p class="apv-note" id="aplLost">${esc(goneText(lost))}</p>` : ''}`;
        // what he settled, or what they sent, is already shown above: nothing more to read, and nothing to change
        if (fresh && ro && own) { build.innerHTML = ''; return; }
        const LEAD = ' Tick what you\'d like. The total changes as you go.';
        if (fresh) build.innerHTML = `<section class="apv-card apl" id="aplBuild" aria-label="Your marketing" tabindex="-1">${ro ? '' : `<p data-lead>${own ? 'This is your list so far.' : boxed && offered.length ? mineToo ? 'Build your own, or take a package.' : 'Choose a package. You can add to it.' : first || offered.length ? 'Start from a package, then tick what you\'d like.' : 'Tick what you\'d like.'}</p>${notes}`}<div id="aplPack"></div></section>`;
        else build.innerHTML = `<section class="apv-card apl" id="aplBuild" aria-label="${esc(h)}"><h3 class="apv-h3" tabindex="-1">${esc(h)}</h3>
          ${ro ? '' : `<p data-lead>${own ? 'This is your list so far.' : `It starts with everything in the ${esc(PACKAGES[start.base].name)} plan.`}${LEAD}</p>
          ${notes}
          <div class="apl-from" role="group" aria-label="Start again from a plan"><span class="small">${own ? 'Start again from' : 'Start from'}</span>${(offered.length ? offered : Object.keys(PACKAGES)).map(k => `<button type="button" class="apl-chip" data-from="${k}">${esc(PACKAGES[k].name)}</button>`).join('')}</div>${other ? `<p class="apv-note">Your ticks are kept. To see the ${esc(PACKAGES[key].name)} plan instead, tap it above.</p>` : ''}`}
          <div id="aplList"></div><div class="apl-tot"><div id="aplTot" role="status"></div>${foot}</div></section>`;
        const say = (t, k) => { const n = build.querySelector('#aplNote'); if (n) { n.textContent = t; n.dataset.kind = k || ''; } };
        const tot = p => { const x = A.price(p), w = why(p, x); build.querySelector('#aplTot').innerHTML = `${totalHTML(x)}${w ? `<span class="small">${esc(w)}</span>` : ''}`; };
        const rec = begun(), kept = p => { store.put(o.key, p, tagOf(st)); say(''); };
        if (fresh) ed = PK.list({ host: build.querySelector('#aplPack'), plan: start, prep, pics: o.pics, ro, packs: offered, book: bk(), rec: o.start || (boxed && (o.plans || []).some(p => p.rec && PACKAGES[p.key])) ? rec : null, noOwn: boxed && !mineToo, limFixed: !boxed && o.mode !== 'tim', line: vendor && first && (!boxed || (o.plans || []).some(p => p.rec && PACKAGES[p.key])) ? `Tim recommends ${A.title(rec)}` : '', foot, changed: kept });
        else { ed = editor({ host: build.querySelector('#aplList'), plan: start, prep, pics: o.pics, ro, open: ['s1', 's2'], changed: p => { tot(p); kept(p); } }); tot(start); }
        const lead = t => { build.querySelector('[data-lead]').textContent = t + (fresh ? '' : LEAD); };
        build.querySelectorAll('[data-from]').forEach(b => b.addEventListener('click', () => { ed.set(A.withLim(begin(b.dataset.from), A.limOwn(ed.plan()))); lead(`It starts with everything in the ${PACKAGES[b.dataset.from].name} plan.`); }));
        const u = build.querySelector('#aplUse'); if (u) u.addEventListener('click', () => { ed.set(late); lead('These are the ticks kept on this device.'); build.querySelector('#aplLate').remove(); const L = build.querySelector('#aplLateLost'), was = build.querySelector('#aplLost'); if (was) was.remove(); if (L) { L.textContent = goneText(lateLost); L.hidden = false; } (build.querySelector('.apv-h3') || build.querySelector('#aplBuild')).focus({ preventScroll: true }); });
        const s = build.querySelector('#aplSend'); if (s) s.addEventListener('click', async () => {
          if (busy) return; { const q = ed.plan(); if (boxed && !Object.keys(q.sel).some(k => k !== 'lim' && k !== 'lim_own') && !(q.prep || []).length) return say(offered.length ? 'Choose a package, or tick at least one thing, first.' : 'Tick at least one thing first.', 'err'); }
          busy = true; s.disabled = true; say(vendor ? 'Sending...' : 'Saving...'); const plan = ed.plan(); let r; try { r = await o.send(plan, st); } catch (e) { r = { ok: false, msg: H.netErr(e) ? '' : String((e && e.message) || '') }; } busy = false; if (!s.isConnected) return; s.disabled = false;
          if (r && r.stale) { say(r.msg, 'err'); build.querySelector('#aplNote').insertAdjacentHTML('beforeend', ' <button type="button" class="apl-chip" id="aplAgain">Show it</button>'); build.querySelector('#aplAgain').addEventListener('click', () => { ready = false; open(fresh ? '' : 'custom'); }); return; }
          if (!r || !r.ok) return say((r && r.msg) || `${vendor ? 'Not sent' : 'Not saved'}: there's no signal. Your ticks are kept on this device. Try again when you have it.`, 'err');
          // ticked again while it was on its way: that stays on the device, still to send
          const same = JSON.stringify(ed.plan()) === JSON.stringify(plan); Object.assign(st, r.st || {}); if (same) store.drop(o.key); else store.put(o.key, ed.plan(), tagOf(st));
          if (same) return attach(Object.assign({}, o, { st, loaded: true, said: r.msg })); say(r.msg + ' You have changed it since: send it again to update it.'); });
        if (quiet) return; const t = build.querySelector('.apv-h3') || build.querySelector('#aplBuild'); t.scrollIntoView({ block: 'start', behavior: 'auto' }); t.focus({ preventScroll: true });
      }
      sayDraw(o.said); if (o.said) says.querySelector('.apl-said').scrollIntoView({ block: 'start' });
      o.doc.querySelectorAll('[data-plan-build]').forEach(b => { b.onclick = () => open(b.dataset.planBuild); }); if (fresh) open('', true); else if (!ready) load().catch(() => { });
    }

    /* ── Tim's own pages ── */
    const pubPics = async () => { const { data, error } = await sb.from('site_profile').select('example_pictures'); if (error) throw error; const r = Array.isArray(data) ? data[0] : data; return (r && r.example_pictures) || {}; };
    const examplesNow = async () => { const e = await pubPics(); return Object.fromEntries(Object.entries(e).filter(([, v]) => v && v.path).map(([k, v]) => [k, H.pubUrl(v.path)])); };
    const examplePaths = async () => { try { return Object.values(await pubPics()).map(v => v && v.path).filter(Boolean); } catch (_) { return []; } };
    const timeline = async pid => { const { data, error } = await sb.rpc('agent_timeline_get', { p_property: pid }); if (error || !data || !data.timeline) throw error || new Error('The home\'s timeline didn\'t open. Try again.'); return data.timeline; };
    const settle = (snap, plan, seen, was, checked) => sb.rpc('agent_appraisal_plan_settle', { p_snapshot: snap, p_plan: Object.assign(A.toSave(plan), { quoted: plan.quoted || {} }), p_seen: seen, p_package: A.toPackage(plan), p_package_was: was || null, p_checked: !!checked });
    const settledForm = plan => Object.assign(A.toSave(plan), { quoted: plan.quoted || {} });

    // presenting, or on his own page: the plan they agree on there and then, for attach(): { load, send }. On a sent appraisal it is settled for its sellers
    // to see; before that it is kept as the home's marketing package, which the campaign and a new agreement start from, and is read back from there
    function own(rec) {
      let sd = null, sure = null; const home = H.okId(rec.property_id), prep = Array.from(new Set((rec.sections || []).filter(s => s && s.type === 'prep').flatMap(s => (s.items || []).map(i => String((i && i.what) || '').trim())).filter(Boolean)));
      const live = () => sd && sd.snaps[0] && sd.snaps[0].appraisal_id === rec.id ? sd.snaps[0] : null;
      const load = async () => { if (!home) return {}; const [d, closed, t] = await Promise.all([H.sentData(rec.id), H.outForSigning(rec.property_id), timeline(rec.property_id)]); sd = d; const last = live() && sd.plans.find(p => p.email === 'from-tim');
                // pkg: the package, only when what shows is that package. The newest thing agreed shows: the package, when it has changed since he settled one
        // one no seller has been sent moves to today's list first, as in Your campaign (the same check, and saved), so every page has the same one
        const k = last || closed ? t.campaign_package || null : await H.campMove(rec.property_id, t), p = A.fromPackage(k, prep), kept = last && (!k || samePack(k, A.clean(last.plan)));
        if (last && (kept || !p)) return { settled: last.plan, settled_id: last.id, settled_at: last.created_at, closed, pkg: kept ? k : null };
        return { own: A.onlyLim(k) && A.limOwn({ sel: k.items }), settled: p && settledForm(p), quotes: k ? A.packageQuotes(k, prep) : {}, settled_id: p ? JSON.stringify(canon(k)) : '', sofar: true, closed, pkg: p ? k : null }; };
      const send = async (plan, st) => {
        if (!home) return { ok: false, msg: 'This appraisal isn\'t on a home\'s file yet, so there is nowhere to keep the plan. Your ticks are kept on this device.' };
        const ps = await H.must(sb.from('properties').select('id,cycle_at').eq('id', rec.property_id)), cyc = ((ps || [])[0] || {}).cycle_at; if (cyc && String(live() ? live().sent_at : rec.created_at) < String(cyc)) return { ok: false, msg: 'This appraisal was for an earlier sale of this home, so its plan isn\'t used for this one.' };
        const t = await timeline(rec.property_id), was = t.campaign_package || null, snap = live(), last = sd && sd.plans.find(p => p.email === 'from-tim'), np = A.toPackage(plan);
        // a list a seller has sent that he hasn't settled, or a package already there that this page didn't start from: a second tap says yes
        const waiting = !!sd && sd.plans.some(p => p.email !== 'from-tim' && (!last || p.created_at > last.created_at)), other = was && !A.onlyLim(was) && !eq(was, np) && !eq(was, st.pkg), key = JSON.stringify([waiting, other && canon(was)]);
        if ((waiting || other) && sure !== key) { sure = key; return { ok: false, msg: waiting ? 'A list has already been sent to Tim, and he hasn\'t checked it yet. Tap again to use this plan now.' : 'A plan has already been chosen for this home. Tap again to use this one in its place.' }; }
        const moved = 'The campaign\'s package has changed since. Tap again to use this one in its place.';
        if (snap) { const { data, error } = await settle(snap.id, plan, sd.plans.map(p => p.id), was, false); if (error) throw error;
          if (!data.ok) return data.stale === 'plans' ? { ok: false, stale: true, msg: 'Not saved: a newer list has come in since this page opened. Your ticks are kept.' } : { ok: false, msg: moved };
          const s = { settled: settledForm(plan), settled_id: data.plan_id, settled_at: data.at, sofar: false, pkg: data.package }; sd.plans = sd.plans.filter(p => p.email !== 'from-tim').concat({ id: data.plan_id, email: 'from-tim', plan: s.settled, created_at: data.at }); return { ok: true, msg: 'That\'s your plan. Your campaign starts from it.', st: s }; }
        const { data, error } = await sb.rpc('agent_campaign_package', { p_timeline: t.id, p_package: np, p_was: was }); if (error) throw error; if (!data || !data.ok) return { ok: false, msg: moved };
        return { ok: true, msg: 'That\'s your plan. Your campaign starts from it.', st: { settled: settledForm(plan), settled_id: JSON.stringify(canon(data.package)), settled_at: null, sofar: true, pkg: data.package } }; };
      return { load, send };
    }

    async function check(id) {
      H.header('Marketing', '', 0); H.actions(false); document.body.classList.remove('apv-present'); H.main().innerHTML = '<div class="loading">Loading...</div>'; const seq = H.seq();
      const flag = '<span class="agent-flag af-plain">Only you see this</span>', back = H.plink(`appraisals/${id}`, 'Back to the appraisal', 'btn ghost');
      const stop = (h, t) => { H.main().innerHTML = `<div class="view-pad" id="aplNone">${flag}<h1>${h}</h1><p class="lede">${t}</p><div class="toolbar">${back}</div></div>`; H.top(); };
      let sd, snap, tl = null, closed = false, bad = null;
      try { sd = await H.sentData(id); snap = sd.snaps[0]; if (snap) { const s = await H.must(sb.from('appraisal_snapshots').select('id,property_id,appraisal_id,version,content').eq('id', snap.id)); snap = Object.assign({}, snap, Array.isArray(s) ? s[0] : s); tl = await timeline(snap.property_id); closed = await H.outForSigning(snap.property_id); } } catch (e) { bad = e; }
      if (seq !== H.seq()) return;
      if (bad) return stop('This didn\'t open', H.netErr(bad) ? 'This needs signal. Try again when you have it.' : esc(bad.message || 'Try again.'));
      if (!snap) return stop('Not sent yet', 'Sellers choose their marketing on the appraisal you send. Presenting it, you can choose it with them on page two.');
      if (H.withdrawn(sd, snap)) return stop('You have withdrawn this appraisal', 'They can\'t see a plan on it, so there is nothing to check here.');
      const c = snap.content || {}, shown = +c.look >= 16, secs = c.sections || [], band = A.bandOf((c.fields || {}).ranges), pls = secs.find(s => s.type === 'plans') || {}, bk = pls.book || 1, prep = Array.from(new Set(secs.filter(s => s.type === 'prep').flatMap(s => (s.items || []).map(i => String(i.what || '').trim())).filter(Boolean)));
      const last = sd.plans.find(p => p.email === 'from-tim') || null, L = sd.plans.filter(p => p.email !== 'from-tim').sort((a, b) => a.created_at < b.created_at ? -1 : 1).map(p => ({ id: p.id, who: H.who(snap, p.email), at: p.created_at, plan: A.clean(p.plan, band), raw: p.plan, newer: !!last && p.created_at > last.created_at }));
      const settled = last ? A.clean(last.plan, band) : null, key = 'tim:' + sd.chain, tag = [last].concat(L).map(x => x ? x.id : '').join('|'), had = closed ? null : store.get(key), draft = had && usable(A.clean(had.plan, band), prep), kept = draft && had.tag === tag ? draft : null, late = draft && !kept ? draft : null;
      let was = tl.campaign_package || null, ed = null; const first = n => String(n).includes('@') ? n : String(n).split(/\s+/)[0], differ = L.length > 1 && L.slice(1).some(x => { const d = changes(L[0].plan, x.plan); return d.lim || d.added.length || d.out.length; });
      const has = (p, k) => p.sel[k] || 0, tm = k => /^tm_/.test(k);
      const diffs = !differ ? [] : Object.keys(ITEMS).filter(k => !tm(k) && new Set(L.map(x => has(x.plan, k))).size > 1).map(k => [k === 'lim' ? 'LIM report ordered by you' : ITEMS[k].name, L.map(x => has(x.plan, k) ? ITEMS[k].qty ? String(has(x.plan, k)) : 'Yes' : 'No')])
        .concat(prep.filter(w => new Set(L.map(x => x.plan.prep.includes(w))).size > 1).map(w => [w, L.map(x => x.plan.prep.includes(w) ? 'Yes' : 'No')]));
      const rec = (pls.items || []).find(p => p.rec && PACKAGES[p.key]), recKey = rec ? rec.key : 'premium';
      const moved = was && !A.onlyLim(was) && !(settled && samePack(was, settled)), camp = moved ? A.fromPackage(was, prep) : null, use = p => usable(p, prep);
      // the prices he has already quoted come along with a seller's later list, for whatever is still on it
      // Your campaign's, when it has changed since he settled
      const quotes = moved ? A.packageQuotes(was, prep) : (settled && settled.quoted) || {}, withQuotes = p => { const q = Object.assign({}, quotes, p.quoted); Object.keys(q).forEach(k => { if (!p.sel[k] && !(p.prep || []).includes(k)) delete q[k]; }); return Object.assign({}, p, { quoted: q }); }, carried = (p, from) => from && Object.keys(p.quoted || {}).length > 0;
      // a package chosen before 1 January 2027 is added up as it was then in Your campaign, and by today's rule here: say so when that moves the total
      const campWas = camp ? H.campTotal(was) : 0, campNow = camp ? A.price(camp).total : 0, campMoved = camp && Math.abs(campWas - campNow) >= 0.01;
      const starts = (late ? [{ label: 'What you were part way through', plan: late }] : []).concat(L.map(x => ({ label: `${first(x.who)}'s list`, plan: withQuotes(use(x.plan)), theirs: true })), settled ? [{ label: 'What you settled', plan: use(settled) }] : [], camp ? [{ label: 'What\'s in Your campaign', plan: camp }] : [], [{ label: `The ${PACKAGES[recKey].name} package`, plan: A.start(recKey, band, bk, L.length ? A.limOwn(L[L.length - 1].plan) : A.limOwn(settled || camp || { sel: (was || {}).items })) }]);
      const begin = kept || (late ? null : settled && !L.some(x => x.newer) ? use(settled) : L.length ? differ ? null : withQuotes(use(L[L.length - 1].plan)) : camp || starts[starts.length - 1].plan), other = moved;
      H.main().innerHTML = `<div class="view-pad" id="aplCheck">${flag}<h1>The marketing they chose</h1><p class="lede">${nm(c.address || '')}</p>
        ${closed ? '<div class="card note tight"><p style="margin:0">The agreement has gone to be signed, so the plan is closed. Change the marketing on the agreement.</p></div>' : ''}
        ${L.length ? L.map(x => { const b = x.plan.base, d = b ? changes(A.start(b, x.plan.band, A.bookOf(x.plan)), x.plan) : null, p = asKept(x.raw), no = gone(x.plan, prep);
          return `<section class="card" data-list="${esc(x.id)}"><h2>${nm(first(x.who))}'s list${x.newer ? ' <span class="pill">New since you settled it</span>' : ''}</h2><p class="small">Sent ${esc(H.when(x.at))}</p><p><strong>${esc(A.title(x.plan))}</strong>: ${esc(cash(p.total))} incl. GST${asks(p)}</p>${d ? changeHTML(d, 'They') : ''}${no.length ? `<p class="small" data-gone>${esc(list(no))} ${no.length === 1 ? 'isn\'t' : 'aren\'t'} in the newest version of the appraisal, so ${no.length === 1 ? 'it' : 'they'} can't go in the plan.</p>` : ''}<details class="pf-edit"><summary>Everything on it</summary>${listHTML(x.plan)}</details></section>`; }).join('')
          : `<section class="card"><p style="margin:0">Nobody has sent you a list yet.${shown ? ' You can still set the plan here, and they\'ll see it on their appraisal.' : ''}</p></section>`}${shown ? '' : '<div class="card note tight" id="aplOld"><p style="margin:0">This appraisal was sent before the marketing plan became part of it, so they can\'t see a plan on their copy. What you settle here goes into Your campaign. To show it to them, send an updated version.</p></div>'}
        ${L.length > 1 ? differ ? `<section class="card" id="aplDiffer"><h2>Where they differ</h2><p class="small">Neither sees the other's list.</p><table><thead><tr><td></td>${L.map(x => `<th scope="col">${nm(first(x.who))}</th>`).join('')}</tr></thead><tbody>${diffs.map(([n, v]) => `<tr><td>${esc(n)}</td>${v.map(y => `<td>${y}</td>`).join('')}</tr>`).join('')}</tbody></table></section>` : '<p class="small" id="aplSame">They both chose the same things.</p>' : ''}
        ${closed ? '' : `<section class="card apl" id="aplSet"><h2>The plan you settle</h2><p class="small">${settled ? `${shown ? 'They\'ve seen the one you settled' : 'You settled one'} ${esc(H.when(last.created_at))}. ` : ''}Their own lists stay as they sent them.${shown ? ' They see what you add or take out, and when.' : ''}</p>${late ? '<p class="small" id="aplLate">A newer list has come in since you were part way through this. What you had is kept: choose where to start.</p>' : ''}
          <div class="apl-from" role="group" aria-label="Start from"><span class="small">Start from</span>${starts.map((s, i) => `<button type="button" class="apl-chip" data-start="${i}">${esc(s.label)}</button>`).join('')}</div><div id="aplWork"></div></section>`}
        <div class="toolbar">${back}</div></div>`;
      const say = (t, k) => { const n = $('#aplNote'); if (n) { n.textContent = t; n.dataset.kind = k || ''; } };
      const work = (plan, keep, theirs) => { const had = () => { $('#aplCarried').hidden = !carried(plan, theirs); };
        if (ed) { had(); ed.set(plan); return; }
        $('#aplWork').innerHTML = `${other ? `<p class="small" id="aplOther">${settled ? `The package in Your campaign has changed since you settled this${shown ? ', and they still see the plan you settled' : ''}.` : `Your campaign already has a marketing package${shown ? ', and they haven\'t been shown it' : ''}.`} Saving puts this one in its place${shown ? ' and shows it to them' : ''}.${campMoved ? ` It comes to ${esc(cash(campWas))} there, LIM included, and ${esc(cash(campNow))} here.` : ''}${camp ? '' : ' What is there now can\'t be started from here, because it has something in it this appraisal doesn\'t list, a price for the whole, or a price that isn\'t one amount.'}</p>` : ''}<p class="small" id="aplCarried" hidden>The quotes you gave before are filled in.</p><p class="small" id="aplAsk"></p><div id="aplPack"></div>`;
        const tot = p => { const x = A.price(p); $('#aplAsk').textContent = x.ask ? `${plural(x.ask, 'thing')} still ${x.ask === 1 ? 'has' : 'have'} no price.${shown ? ` They'll see ${x.ask === 1 ? 'it' : 'them'} as a quote to come.` : ''}` : ''; };
        ed = PK.list({ host: $('#aplPack'), plan, prep, pics: examplesNow, quotes: true, tim: true, packs: Object.keys(PACKAGES), book: bk, foot: `<button type="button" class="btn primary" id="aplSave">${shown ? 'Save and show them' : 'Save to Your campaign'}</button><p class="apl-note" id="aplNote" role="status"></p>`,
          changed: p => { tot(p); store.put(key, p, tag); say(shown ? 'Kept on this device. They see nothing until you save.' : 'Kept on this device until you save.'); } }); tot(plan);
        had(); if (keep) say('You were part way through this. What you changed is still here.');
        $('#aplSave').addEventListener('click', async () => { const b = $('#aplSave'), p = ed.plan(); b.disabled = true; say('Saving...'); let r; try { r = await settle(snap.id, p, sd.plans.map(x => x.id), was, true); } catch (e) { r = { error: e }; } if (!b.isConnected) return; b.disabled = false;
          if (r.error || !r.data) return say(H.netErr(r.error) ? 'Not saved: there\'s no signal. What you changed is kept on this device.' : 'Not saved: ' + String((r.error && r.error.message) || 'try again').replace(/\.?$/, '.'), 'err');
          if (r.data.stale === 'package') { was = r.data.package || null; return say('Not saved: the package in Your campaign has changed since you opened this. Save again to put this one in its place.', 'err'); }
          if (r.data.stale) { say('Not saved: a new list has come in since you opened this. What you changed is kept.', 'err'); $('#aplNote').insertAdjacentHTML('beforeend', ' <button type="button" class="btn link" id="aplAgain">Show it</button>'); $('#aplAgain').addEventListener('click', () => check(id)); return; }
          if (JSON.stringify(ed.plan()) === JSON.stringify(p)) store.drop(key); H.toast(shown ? 'Saved. They can see it on their appraisal now.' : 'Saved. It\'s in Your campaign now.'); if (seq === H.seq()) check(id); });
      };
      $$('[data-start]').forEach(b => b.addEventListener('click', () => work(starts[+b.dataset.start].plan, false, starts[+b.dataset.start].theirs))); if (!closed && begin) work(begin, !!kept, !kept && !late && !(settled && !L.some(x => x.newer)) && L.length > 0); H.top();
    }

    async function examples() {
      H.header('Example pictures', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>'; const seq = H.seq(); let have = null, bad = null; try { have = await pubPics(); } catch (e) { bad = e; } if (seq !== H.seq()) return;
      if (bad) { H.main().innerHTML = `<div class="view-pad"><h1>Example pictures</h1><p class="lede">${H.netErr(bad) ? 'This needs signal. Try again when you have it.' : 'This didn\'t open. Try again.'}</p></div>`; return; }
      const draw = () => { const n = A.PICS.filter(([k]) => have[k]).length; H.main().innerHTML = `<div class="view-pad" id="aplPics"><span class="agent-flag af-plain">Only you see this</span><h1>Example pictures</h1><p class="lede">One picture for each kind of marketing. Sellers can tap it when they build their own plan.</p>
        <p class="small" id="aplHave">${n} of ${A.PICS.length} added. One without a picture just shows its words. A change here reaches the next appraisal you send, never one already sent.</p><ul class="apl-ex">${A.PICS.map(([k, t]) => `<li data-kind="${k}">${have[k] ? `<img src="${esc(H.pubUrl(have[k].path))}" alt="">` : '<span class="apl-empty" aria-hidden="true"></span>'}<div><strong>${esc(t)}</strong><div class="apl-exb"><label class="btn ghost">${have[k] ? 'Replace' : 'Add'}<input type="file" accept="image/jpeg,image/png,image/webp" data-expic="${k}" class="apl-file" aria-label="${have[k] ? 'Replace' : 'Add'}: ${esc(t)}"></label>${have[k] ? `<button type="button" class="btn link" data-exoff="${k}">Remove</button>` : ''}</div><p class="small" data-exsay role="status"></p></div></li>`).join('')}</ul>
        <p class="small">Use your own work, or something you have permission to show. If it's another home's, check nothing on it is private.</p></div>`;
        $$('[data-expic]').forEach(f => f.addEventListener('change', () => { const file = f.files[0]; if (file) save(f.dataset.expic, file); }));
        $$('[data-exoff]').forEach(b => b.addEventListener('click', () => { if (!b.dataset.sure) { b.dataset.sure = '1'; b.textContent = 'Tap again to remove'; return; } save(b.dataset.exoff, null); })); };
      const save = async (k, file) => { const li = $(`#aplPics [data-kind="${k}"]`), say = t => { const e = li.querySelector('[data-exsay]'); if (e) e.textContent = t; }; li.querySelectorAll('input,button').forEach(x => { x.disabled = true; }); say(file ? 'Adding...' : 'Removing...');
        try { let path = null; if (file) { const r = await H.image(file, 1400); path = `about/example-${k}-${H.rand()}.jpg`; const up = await sb.storage.from('site-public').upload(path, r.blob, { contentType: r.mime || 'image/jpeg', upsert: false }); if (up.error) throw up.error; }
          const { data, error } = await sb.rpc('agent_example_picture', { p_kind: k, p_path: path }); if (error) throw error; const old = have[k] && have[k].path; have = data; if (old && old !== path) sb.storage.from('site-public').remove([old]).then(() => { }, () => { }); if (seq === H.seq()) draw(); }
        catch (e) { if (seq !== H.seq()) return; li.querySelectorAll('input,button').forEach(x => { x.disabled = false; }); say(H.netErr(e) ? 'Not saved: there\'s no signal. Try again when you have it.' : 'Not saved: ' + String((e && e.message) || 'try again').replace(/\.?$/, '.')); } };
      draw(); H.top();
    }
    return { attach, check, examples, examplesNow, examplePaths, own };
  };
})();
