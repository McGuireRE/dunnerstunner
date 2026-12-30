// Pipeline views, part B (108; onboarding/PIPELINE-PLAN.md): a home's touch points and what it is tied in with, on its own timeline page, and
// every home's timeline at once on Leads. All paths lead to the one home: a row here opens that home's timeline page, and nothing here keeps or
// changes a date. The stages are drawn with the shared timeline engine (timeline-core.js, TLC). app.js hands in what it already has (H).
//
// Only Tim sees any of it. Buyer-safe does not cover this view, so the choice of it goes while Buyer-safe is on (pipeline-ui.js, viewsHTML).
(function () {
  window.PIPETIME = function (H) {
    const { $, $$, esc, sb, okId, plink, atBtn, toast } = H, C = window.TLC, P = window.PIPE, TL = window.TILES;
    const no = v => `<span translate="no">${esc(v)}</span>`, dot = k => k ? `<span class="pl-dot pl-${k}" aria-hidden="true"></span>` : '<span class="pl-dot ht-none" aria-hidden="true"></span>';
    const link = (pid, text, cls) => okId(pid) ? plink(`properties/${pid}/timeline/chart`, text || 'Its timeline', cls || 'btn ghost lt-file') : '';
    const wide = () => document.body.classList.contains('pnav-on') && matchMedia('(min-width: 900px)').matches;

    // ── what was read. null: a database without 108. Everything here is then left out and the pages are as they were. false: it didn't load ──
    const none = e => e && (e.code === 'PGRST202' || /could not find the function/i.test(e.message || '')) ? null : false;
    // tracks (121): what the People chart needs, or null on a database without it, or false when it didn't load. It comes by itself, so the homes never wait for it:
    // undefined until then, and tracksIn says when
    async function load() { const t = tracksLoad(), D = await homesLoad(); if (D) D.tracksIn = t.then(x => { D.tracks = x; return x; }); return D; }
    async function tracksLoad() { try { const { data, error } = await sb.rpc('agent_lead_tracks'); return error || !data || typeof data.leads !== 'object' || !data.leads ? none(error) : data.leads; } catch (e) { return none(e); } }
    async function homesLoad() { try { const { data, error } = await sb.rpc('agent_home_timelines'); if (error || !data || !Array.isArray(data.homes)) return none(error); data.by = new Map(data.homes.map(h => [h.property_id, h])); return data; } catch (e) { return none(e); } }
    async function ask(pid) { try { const { data, error } = await sb.rpc('agent_home_ties', { p_property: pid }); return error || !data || !Array.isArray(data.ties) ? none(error) : data; } catch (e) { return none(e); } }
    // one home. When another record is at the same address (a lead beside its file), what is noted on that one shows with it, each thing once. Its
    // ties stay its own. part: what is on one of the others didn't load
    async function home(pid) { const h = await ask(pid); if (!h) return h; const same = h.same = (h.same || []).filter(o => okId(o.property_id)); h.steps = same.flatMap(o => o.steps || []);
      (await Promise.all(same.map(o => ask(o.property_id)))).forEach(o => { if (!o) { h.part = true; return; } ['tasks', 'made'].forEach(k => { const l = h[k] || [], has = new Set(l.map(x => x.id)); h[k] = l.concat((o[k] || []).filter(x => !has.has(x.id))); }); });
      return h; }
    // Likely go-live for each lead and file: the start of Campaign. Only an open one has it
    const goLives = (all, D) => all.forEach(l => { const h = l.pk && TL.isOpen(l) ? D.by.get(l.property_id) : null; l.golive = l.pk ? C.goLive(h && h.stages, h && h.stage, D.today) : null; });

    // ── touch points: open tasks by their due day, the timeline's own steps, and the calls and visits made ──
    const CH = { call: 'Call', meeting: 'Met', door_knock: 'Knocked on the door', open_home: 'Open home' };
    function touches(T, h) { const td = T.today;
      return (h.tasks || []).map(k => ({ day: k.day || null, kind: 'task', late: !!k.day && k.day < td, title: k.title, to: okId(k.lead_id) ? 'leads/' + k.lead_id : okId(k.contact_id) ? 'people/' + k.contact_id : '' }))
        .concat((T.steps || []).concat(h.steps || []).filter(x => x.on_date).map(x => ({ day: x.on_date, kind: x.done_at ? 'made' : 'step', stage: +x.stage, late: !x.done_at && x.on_date < td, title: x.title, at: x.at_time || '', step: true })))
        .concat((h.made || []).map(m => ({ day: m.day, kind: 'made', title: CH[m.channel] || 'In touch', who: m.who || '', summary: m.summary || '' }))); }
    const marks = (T, h) => T && h && !T.timeline.closed_at ? touches(T, h).filter(k => k.day) : [];
    const keyHTML = '<p class="small ht-key" aria-hidden="true"><span><i class="tlg-mark task"></i>To do</span><span><i class="tlg-mark late"></i>Overdue</span><span><i class="tlg-mark step"></i>Step</span><span><i class="tlg-mark made"></i>Done</span></p>';
    const tpRow = k => `<li><span class="ht-day${k.late ? ' late' : ''}">${k.late ? 'Overdue<br>' : ''}${k.day ? esc(k.late || k.kind === 'made' ? C.short(k.day) : C.fmt(k.day)) : 'No day set'}</span><div class="what">${k.to ? plink(k.to, `<strong translate="no">${esc(k.title)}</strong>`) : `<strong translate="no">${esc(k.title)}</strong>`}<span class="small">${k.kind === 'task' ? 'To do' : k.step ? `${esc(C.name(k.stage))} step${k.at ? ', ' + esc(k.at) : ''}${k.kind === 'made' ? ', done' : ''}` : [k.who && no(k.who), k.summary && no(k.summary)].filter(Boolean).join(' · ')}</span></div></li>`;
    const rows = l => `<ul class="needs ht-tp">${l.map(tpRow).join('')}</ul>`;
    const sameHTML = h => { const o = h.same || [], n = o.length; return !n ? '' : `<p class="small ht-same">${n > 1 ? `${n + 1} records are at this address. What is noted on any of them shows here.` : 'Two records are at this address. What is noted on either shows here.'}${h.part ? ' <strong>What is on the other one didn\'t load. Open this page again to see it.</strong>' : ''} ${o.map((x, i) => link(x.property_id, n > 1 ? `Open record ${i + 2}` : 'Open the other one', 'btn link')).join(' ')}</p>`; };
    function touchesHTML(T, h, most) { const l = touches(T, h), late = l.filter(k => k.late), ahead = l.filter(k => !k.late && k.kind !== 'made'), done = l.filter(k => k.kind === 'made').sort((a, b) => a.day < b.day ? 1 : -1);
      const by = (a, b) => (a.day || '9999') < (b.day || '9999') ? -1 : (a.day || '9999') > (b.day || '9999') ? 1 : 0, next = late.sort(by).concat(ahead.sort(by)), n = next.length <= most + 1 ? next.length : most;
      return `<h2>Touch points</h2>${sameHTML(h)}${next.length ? rows(next.slice(0, n)) : '<p class="small">Nothing coming up. A task for this home or its people, or a step with a day, shows here.</p>'}
        ${next.length > n ? `<details class="ht-fold"><summary>${next.length - n} more</summary>${rows(next.slice(n))}</details>` : ''}${done.length ? `<details class="ht-fold"><summary>Done <span class="small">${done.length}</span></summary>${rows(done)}</details>` : ''}`; }

    // ── tied in with ── each with the reason, in words: who, and what the records say, or his own
    const WANTS = { enquired: ['asked about it', 'asked about this home'], open_home: ['came to its open home', 'came to the open home here'], viewing: ['viewed it', 'viewed this home'] };
    function whyHTML(w) { const who = w.who ? no(w.who) : 'Its owner', d = w.day ? `, ${esc(C.short(w.day))}` : '';
      if (w.kind === 'hand') return `<span translate="no">${esc(w.word)}</span>`;
      if (w.kind === 'wants') return `${who}${w.mine ? '' : ', who owns it,'} ${(WANTS[w.word] || WANTS.enquired)[w.mine ? 0 : 1]}${d}`;
      if (w.kind === 'owns') return `${who} owns both`;
      if (w.kind === 'told') return w.mine ? `${who} told you about it` : `${who}, who owns it, told you about this home`;
      return `${who} and ${w.who2 ? no(w.who2) : 'its owner'} are linked: ${esc(String(w.word || 'connected').replace(/_/g, ' '))}`; }
    const FILE = { live: 'On the market', under_offer: 'Under offer', sold: 'Sold', settled: 'Settled' };
    const nameOf = o => H.tileAddr(o.address) || o.place || 'Address not known yet';
    const whenOf = (o, td) => FILE[o.file_stage] || (o.pk ? C.goLive(o.go ? [{ stage: 5, starts_on: o.go, start_confirmed: o.go_confirmed }] : [], o.stage, td).say : 'Not a lead now');
    const OLD = '<p class="small card note tight ht-old" role="status">This list didn\'t load again just now, so it may have changed. Check you have signal, then open this page again.</p>';
    function tiesHTML(h, td, edit, off, old) {
      const tie = o => { const mine = o.why.find(w => w.tie); return `<li data-tie="${esc(mine ? mine.tie : '')}">${dot(o.pk)}<div class="what">${link(o.property_id, `<strong translate="no">${esc(nameOf(o))}</strong>`, 'ht-tl')}${o.why.map(w => `<span class="small ht-why">${whyHTML(w)}</span>`).join('')}<span class="small">${esc(whenOf(o, td))}</span></div>${edit && mine ? `<span class="needbtns"><button type="button" class="btn ghost" data-tieoff="${esc(mine.tie)}" aria-label="Remove the tie to ${esc(nameOf(o))}">Remove</button></span>` : ''}</li>`; };
      const was = (h.ended || []).filter(e => e.id !== off), just = (h.ended || []).find(e => e.id === off), un = e => `<button type="button" class="btn link" data-tieundo="${esc(e.id)}" aria-label="Undo: tie in ${esc(nameOf(e))} again">Undo</button>`;
      return `<h2>Tied in with</h2>${old ? OLD : ''}${edit && just ? `<p class="small card note tight ht-off" role="status">${no(nameOf(just))} taken off. ${un(just)}</p>` : ''}
        ${h.ties.length ? `<ul class="needs ht-ties">${h.ties.map(tie).join('')}</ul>` : '<p class="small">Nothing yet. Homes the same people own or want, and linked owners, show here by themselves.</p>'}
        ${edit && was.length ? `<details class="ht-fold" id="htOff"><summary>Taken off <span class="small">${was.length}</span></summary><ul class="needs">${was.map(e => `<li><div class="what"><strong translate="no">${esc(nameOf(e))}</strong><span class="small" translate="no">${esc(e.words)}</span></div>${un(e)}</li>`).join('')}</ul></details>` : ''}
        ${edit ? '<div class="toolbar"><button type="button" class="btn ghost" id="htTie" data-tieadd>Tie in another home</button></div>' : ''}`; }

    // ── on the home's own page (under the chart). V: { pid, T, home, homeOld }, the page's own state. homeOld: it was read before, but not this time ──
    const pageHTML = V => V.T.timeline.closed_at || V.home == null ? '' : !V.home ? '<div class="card note tight" id="htGone"><p class="small" style="margin:0">Its touch points and what it is tied in with didn\'t load. Check you have signal, then open this page again.</p></div>'
      : `<div class="ht-two" id="htHome"><section class="card tight" id="htTp">${touchesHTML(V.T, V.home, 4)}</section><section class="card tight" id="htTies">${tiesHTML(V.home, V.T.today, true, null, V.homeOld)}</section></div>`;
    const took = (V, h) => { V.homeOld = !h && !!V.home; if (h) V.home = h; };
    function pageWire(V) { const box = $('#htTies'); if (!box) return;
      const paint = (off, foc) => { if (!box.isConnected) return; box.innerHTML = tiesHTML(V.home, V.T.today, true, off, V.homeOld); const f = foc && ($(foc, box) || $('#htTie', box)); if (f) f.focus({ preventScroll: true }); };
      const again = async (off, foc) => { took(V, await home(V.pid)); paint(off, foc); };
      box.onclick = async e => { const t = s => e.target.closest(s); let b;
        if ((b = t('[data-tieoff]'))) { const id = b.dataset.tieoff; if (await H.leadCall(b, 'agent_home_tie', { p: { do: 'remove', id } })) await again(id, `[data-tieundo="${CSS.escape(id)}"]`); return; }
        if ((b = t('[data-tieundo]'))) { const id = b.dataset.tieundo; if (await H.leadCall(b, 'agent_home_tie', { p: { do: 'undo', id } })) { await again(null, `[data-tieoff="${CSS.escape(id)}"]`); toast('Tied in again.'); } return; }
        // the button has the keyboard first (Safari doesn't give it on a tap), so closing the sheet gives it back
        if ((b = t('[data-tieadd]'))) { b.focus({ preventScroll: true }); addSheet(V, async () => { await again(null, '[data-tieadd]'); toast('Tied in.'); }); } }; }
    // the homes he could mean: every one on record, those on the same street or in the same suburb first
    async function addSheet(V, done) {
      const d = H.sheet('Tie in another home', '<div id="htAdd"><p class="small">Loading...</p></div>'); if (!d) return; const box = $('#htAdd', d), all = async q => { const { data, error } = await q; if (error) throw error; return data || []; };
      let l; try { const [ps, ls, sh] = await Promise.all([all(sb.from('properties').select('id,address,stage,profile_only')), all(sb.from('leads').select('property_id,place,kind,status')), all(sb.from('record_shelf').select('kind,record_id,state').eq('kind', 'property'))]);
        const gone = new Set(sh.filter(x => x.state === 'removed').map(x => x.record_id)), word = new Map(ls.filter(x => x.kind === 'seller' && x.place).map(x => [x.property_id, x.place])), tied = new Set(V.home.ties.filter(o => o.why.some(w => w.tie)).map(o => o.property_id)), me = P.parts(V.T.address || '');
        l = ps.filter(p => p.id !== V.pid && okId(p.id) && !gone.has(p.id) && !tied.has(p.id) && (p.address || word.has(p.id))).map(p => { const a = P.parts(p.address || ''), st = !!me.street && a.street.toLowerCase() === me.street.toLowerCase(), su = !!me.suburb && P.suburbKey(a.suburb) === P.suburbKey(me.suburb);
          return { id: p.id, name: nameOf({ address: p.address, place: word.get(p.id) }), near: st && su ? 0 : su ? 1 : 2, say: st && su ? 'Same street' : su ? 'Same suburb' : '' }; }).sort((a, b) => a.near - b.near || a.name.localeCompare(b.name, 'en-NZ', { numeric: true }));
      } catch (_) { if (box.isConnected) box.innerHTML = '<p>The homes didn\'t load. Check you have signal, then try again.</p>'; return; }
      if (!box.isConnected) return; let pick = '';
      box.innerHTML = `<p class="small">For what no record says. Homes the same people own or want are tied in by themselves.</p><label class="f" for="htQ">Which home?</label><input type="text" inputmode="search" data-nodirty id="htQ" autocomplete="off" placeholder="Street or number"><div id="htL" class="ht-opts" role="radiogroup" aria-label="Which home?"></div>
        <label class="f" for="htW">How are they tied?</label><input type="text" id="htW" maxlength="300" placeholder="A neighbour who may sell after them"><div class="toolbar"><button type="button" class="btn primary" id="htGo">Tie them in</button></div>`;
      const q = $('#htQ', d), list = () => { const f = l.filter(x => x.id !== pick && TL.findIn(q.value, x.name.toLowerCase())), on = l.find(x => x.id === pick), m = (on ? [on] : []).concat(f.slice(0, 7));
        $('#htL', d).innerHTML = m.map(x => `<label class="ht-opt"><input type="radio" name="htO" value="${esc(x.id)}"${x.id === pick ? ' checked' : ''}><span translate="no">${esc(x.name)}</span><span class="small">${x.say}</span></label>`).join('') + (f.length > 7 ? `<p class="small">${f.length - 7} more. Type part of the address to find one.</p>` : m.length ? '' : '<p class="small">No other home on record matches.</p>'); };
      q.addEventListener('input', list); $('#htL', d).addEventListener('change', e => { pick = e.target.value; }); list();
      const go = $('#htGo', d); go.addEventListener('click', async () => { const w = $('#htW', d); if (!pick) return atBtn(go, 'Choose the home first.', 'err'); if (!w.value.trim()) { atBtn(go, 'Say how they are tied, in a few words.', 'err'); return w.focus(); }
        if (await H.leadCall(go, 'agent_home_tie', { p: { do: 'add', property: V.pid, other: pick, words: w.value.trim() } })) { H.sheetClose(); done(); } }); }

    // ── every home at once ──
    const ZOOM = [['week', 'Weeks'], ['month', 'Months'], ['year', 'Year']], DAYW = { week: 11, month: 4, year: 1.3 }, LANES = 4;   // points a day
    const zoomKept = v => { try { if (v) localStorage.setItem('mreTlZoom', v); else { const z = localStorage.getItem('mreTlZoom'); if (DAYW[z]) return z; } } catch (_) { } return 'month'; };
    let ZOOMED = null, PICKED = null;
    const model = (h, D) => ({ stages: h.stages || [], current: +h.stage, today: D.today, target_kind: h.target_kind || 'none', target_date: h.target_date || null, open_ended: !!h.open_ended, lengths: (D.lengths || {})[h.template_key] || {} });
    // the days the chart covers: from the month the earliest of them began (three months back at most) to the last thing on it (three years at most)
    function span(rs, D) { const td = D.today; let a = td, b = C.add(td, 180);
      rs.forEach(r => { if (!r.m) return; const o = C.range(r.m), end = [o.to].concat(r.tp.map(k => C.add(k.day, 14))); if (o.from < a) a = o.from; end.forEach(x => { if (x > b) b = x; }); });
      const lo = C.add(td, -92), hi = C.add(td, 1095); if (a < lo) a = lo; if (b > hi) b = hi; a = a.slice(0, 8) + '01'; return { from: a, to: b, days: C.diff(a, b) }; }
    // the ties between the rows shown: each group joined together takes a lane, so its line runs down the side past the rows between
    function lanes(rs, D) { const at = new Map(), up = rs.map((_, i) => i), top = i => { while (up[i] !== i) i = up[i]; return i; };
      rs.forEach((r, i) => { r.lane = []; r.with = []; r.pids.forEach(p => at.set(p, i)); });
      (D.ties || []).forEach(([a, b]) => { const i = at.get(a), j = at.get(b); if (i == null || j == null || i === j) return; if (!rs[i].with.includes(j)) { rs[i].with.push(j); rs[j].with.push(i); } up[top(i)] = top(j); });
      const gs = new Map(); rs.forEach((r, i) => { if (!r.with.length) return; const t = top(i); if (!gs.has(t)) gs.set(t, []); gs.get(t).push(i); });
      const ends = []; [...gs.values()].forEach(g => { let n = ends.findIndex(e => e < g[0]); if (n < 0) n = ends.length; if (n >= LANES) { g.forEach(i => { rs[i].more = true; }); return; } ends[n] = g[g.length - 1]; for (let i = g[0]; i <= g[g.length - 1]; i++) rs[i].lane.push([n, g.includes(i), i === g[0], i === g[g.length - 1]]); });
      return ends.length; }
    // what is ahead on every record of a home, soonest first, each thing once
    const ahead = (pids, D) => { const has = new Set(); return pids.flatMap(p => (D.by.get(p) || {}).touches || []).filter(k => { const s = [k.day, k.kind, k.title].join('|'); return !has.has(s) && has.add(s); }).sort((a, b) => a.day < b.day ? -1 : a.day > b.day ? 1 : 0); };
    // a go-live gone by with the home not yet at Campaign was only ever meant
    const gone = g => g.words.startsWith('was '), liveWords = g => !g.day ? 'No date yet' : gone(g) ? 'Was to go live ' + g.words.slice(4) : 'Live ' + g.words;
    const legend = '<p class="small ht-key" aria-hidden="true"><span><i class="ht-b"></i>Confirmed</span><span><i class="ht-b est"></i>Estimate</span><span><i class="ht-b gh"></i>No date yet</span><span><i class="tlg-mark task"></i>Touch point</span><span><i class="ht-now"></i>Today</span></p>';

    // where he is on it: the first row in sight and how high it stands, and the day at the chart's left edge. Back puts them back (app.js, portalNav)
    function place() { const a = $('#htAll'), b = a && $('.ht-box', a), W = a && a.parentNode._ht, l = a ? $$('.ht-row', a) : []; if (!W || !l.length) return null;
      const ax = $('.ht-axis', a), hd = (parseFloat(getComputedStyle(ax).top) || 0) + ax.offsetHeight, li = l.find(x => x.getBoundingClientRect().top >= hd - 1) || l[l.length - 1];
      return { y: Math.round(scrollY), row: li.dataset.ht, top: Math.round(li.getBoundingClientRect().top), from: W.r.from, day: Math.round(b.scrollLeft / W.w * W.r.days * 100) / 100 }; }
    function back(at) { const a = $('#htAll'); if (!at || !a) return false; const li = $$('.ht-row', a).find(x => x.dataset.ht === at.row); window.scrollTo(0, li ? scrollY + li.getBoundingClientRect().top - (+at.top || 0) : +at.y || 0); return true; }

    // the chart itself, the homes' and the people's (121): the zoom, Today, the months along the top, the box that scrolls sideways and the panel beside it.
    // o: { r (its days), today, rows (html), label, side, legend, place; cls, top and foot (html), lanes, back (how much of the box is before Today, 0 to 1) }. Gives { all, side }
    function chart(host, o) { const r = o.r, pc = d => C.diff(r.from, d) / r.days * 100, was = host.querySelector('.ht-box'), keep = was && host._ht && host._ht.zoom ? { left: was.scrollLeft, from: host._ht.r.from } : null;
      ZOOMED = ZOOMED || zoomKept();
      host.innerHTML = `<div class="ht-all${o.cls ? ' ' + o.cls : ''}" id="htAll"><div class="ht-main">${o.top || ''}<div class="ht-bar"><div class="ht-zoom" role="group" aria-label="How much time fits across">${ZOOM.map(([k, t]) => `<button type="button" class="chip lt-chip" data-htzoom="${k}">${t}</button>`).join('')}</div><button type="button" class="btn link" data-httoday>Today</button></div>
        <div class="ht-axis" aria-hidden="true"><div class="ht-in"><span class="ht-nm"></span><div class="ht-ticks"></div></div></div>
        <div class="ht-box" tabindex="0" role="region" aria-label="${esc(o.label)}"><div class="ht-in"><div class="ht-lines" aria-hidden="true"></div>${o.rows}</div></div>${o.legend}${o.foot || ''}</div><aside class="ht-side" id="htSide" aria-label="${esc(o.side)}"></aside></div>`;
      const all = $('#htAll', host), box = $('.ht-box', all), ax = $('.ht-axis', all), W = { r, w: 0, zoom: null }; host._ht = W; all.style.setProperty('--gt', o.lanes ? o.lanes * 7 + 3 + 'px' : '0px');
      const hd = document.querySelector('header.top'); all.style.setProperty('--hd', (hd ? hd.offsetHeight : 0) + 'px');
      // how wide a day is: never less than fills the box. Today stays where it is while it can be seen, else the middle does
      function zoom(z, first) { const nm = $('.ht-box .ht-nm', all).offsetWidth, room = box.clientWidth - nm, now = pc(o.today) / 100, seen = first ? 0 : now * W.w - box.scrollLeft, pin = seen >= 0 && seen <= room ? [now, seen] : [first ? 0 : (box.scrollLeft + room / 2) / W.w, room / 2]; W.zoom = z; W.w = Math.max(room, Math.round(r.days * DAYW[z])); all.style.setProperty('--w', W.w + 'px');
        $$('[data-htzoom]', all).forEach(b => b.setAttribute('aria-pressed', String(b.dataset.htzoom === z)));
        const tk = C.ticks(r, z), step = W.w / tk.length < 34 ? 3 : W.w / tk.length < 60 ? 2 : 1, on = tk.filter((t, i) => z === 'week' || step === 1 || (+t.day.slice(5, 7) - 1) % step === 0);
        $('.ht-ticks', all).innerHTML = on.map(t => `<b style="left:${t.left.toFixed(3)}%">${esc(t.label)}</b>`).join('');
        $('.ht-lines', all).innerHTML = on.map(t => `<i${t.big ? ' class="big"' : ''} style="left:${t.left.toFixed(3)}%"></i>`).join('') + `<i class="now" style="left:${pc(o.today).toFixed(3)}%"></i>`;
        if (!first) box.scrollLeft = pin[0] * W.w - pin[1]; ax.scrollLeft = box.scrollLeft; }
      const today = () => { box.scrollLeft = Math.max(0, pc(o.today) / 100 * W.w - (o.back ? (box.clientWidth - $('.ht-box .ht-nm', all).offsetWidth) * o.back : Math.min(60, (box.clientWidth - 130) / 5))); };
      zoom(ZOOMED, true); if (keep) box.scrollLeft = keep.left + C.diff(r.from, keep.from) / r.days * W.w; else if (o.place && C.ok(o.place.from)) box.scrollLeft = (C.diff(r.from, o.place.from) + (+o.place.day || 0)) / r.days * W.w; else today(); ax.scrollLeft = box.scrollLeft;
      box.addEventListener('scroll', () => { ax.scrollLeft = box.scrollLeft; }, { passive: true });
      all.addEventListener('click', e => { const b = e.target.closest('[data-htzoom]'); if (b) { ZOOMED = b.dataset.htzoom; zoomKept(ZOOMED); return zoom(ZOOMED); } if (e.target.closest('[data-httoday]')) today(); });
      return { all, side: $('#htSide', all) }; }

    // o: { homes (PUI.groups), D (load), empty, place, top (the People and Property switch, 121) }. D undefined: it is still loading. false: it didn't load
    function draw(host, o) {
      if (!o.D) { host.innerHTML = `${o.top || ''}<div class="card note tight" id="htWait"><p class="small" style="margin:0" role="status">${o.D === undefined ? 'Loading the timelines...' : 'The timelines didn\'t load. Check you have signal, then try again.'}</p>${o.D === undefined ? '' : '<div class="toolbar"><button type="button" class="btn ghost" data-htagain>Try again</button></div>'}</div>`; return; }
      const D = o.D, rs = o.homes.map(g => { const pids = [...new Set(g.ls.map(l => l.property_id).filter(okId))], pid = pids.find(p => (D.by.get(p) || {}).stage) || pids[0], h = D.by.get(pid) || null, m = h && h.stage ? model(h, D) : null, a = H.tileAddr(g.addr) || H.whose(g.l);
        return { g, pids, pid, h, m, name: a, short: P.parts(g.addr).street ? a.split(',')[0] : a, tp: ahead(pids, D), go: C.goLive(m && m.stages, h && h.stage, D.today) }; }).filter(r => r.pid);
      if (!rs.length) { host.innerHTML = `${o.top || ''}<div class="card note tight"><p class="small" style="margin:0">${o.empty || 'No homes to show here.'}</p></div>`; return; }
      const nl = lanes(rs, D), r = span(rs, D), pc = d => C.diff(r.from, d) / r.days * 100;
      const track = x => !x.m ? '<span class="small ht-nil">No timeline yet</span>' : C.line(x.m, r).map(b => b.kind === 'dot' ? `<i class="ht-n${b.ghost ? ' gh' : ''}" style="left:${b.left.toFixed(3)}%"></i>` : `<i class="ht-b${b.kind === 'ghost' ? ' gh' : b.kind === 'open' ? ' op' : ''}${b.est ? ' est' : ''}${b.now ? ' now' : ''}${b.past ? ' past' : ''}" style="left:${b.left.toFixed(3)}%;width:${b.width.toFixed(3)}%"></i>`).join('')
          + (x.m.target_date && x.m.target_date < r.to && x.m.target_date >= r.from ? `<i class="ht-tg" style="left:${pc(C.add(x.m.target_date, 1)).toFixed(3)}%"></i>` : '') + x.tp.filter(k => k.day < r.to).map(k => `<i class="tlg-mark ${k.kind === 'step' ? 'step' : 'task'}" style="left:${pc(k.day).toFixed(3)}%"></i>`).join('');
      const said = x => { const k = x.tp[0]; return [P.KINDS.find(z => z[0] === x.g.pk)[1], x.m && 'at ' + C.name(x.m.current), x.m && x.m.target_date && `${x.m.target_kind === 'settled' ? 'settled' : 'sold'} by ${C.short(x.m.target_date)}`, k && `next touch point ${C.short(k.day)}: ${k.title}`, x.with.length && `tied in with ${x.with.map(i => rs[i].short).join(', ')}`].filter(Boolean).join('. '); };
      const row = (x, i) => `<li class="ht-row pl-${x.g.pk}" data-ht="${esc(x.pid)}"><div class="ht-nm">${x.lane.map(([n, me, a, z]) => `<i class="ht-l${me ? ' me' : ''}${a ? ' a' : ''}${z ? ' z' : ''}" style="left:${n * 7 + 3}px"></i>`).join('')}${x.m ? link(x.pid, `<strong translate="no">${esc(x.short)}</strong><span class="ht-go${gone(x.go) ? ' was' : ''}">${dot(x.g.pk)}<span>${esc(liveWords(x.go))}${x.more ? ' · tied' : ''}</span></span><span class="tl-sr">${esc(said(x))}</span>`, 'ht-a')
          : plink(x.g.l.home ? 'properties/' + x.g.l.home : 'leads/' + x.g.l.id, `<strong translate="no">${esc(x.short)}</strong><span class="ht-go">${dot(x.g.pk)}<span>No date yet</span></span>`, 'ht-a')}</div><div class="ht-tr" aria-hidden="true">${track(x)}</div></li>`;
      const { all, side } = chart(host, { r, today: D.today, top: o.top, legend, place: o.place, lanes: nl, label: 'Every home\'s timeline. It scrolls sideways.', side: 'The home picked', rows: `<ul class="ht-rows">${rs.map(row).join('')}</ul>` });
      all.addEventListener('click', e => { const li = e.target.closest('.ht-row'), a = li && $('.ht-a', li); if (!a || e.button || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
        // on a laptop a tap shows the home beside the list; on a phone, and from the panel, it opens the home's own page
        const x = rs.find(z => z.pid === li.dataset.ht); if (wide() && x && x.m) { e.preventDefault(); return pick(x); } if (!e.target.closest('a')) a.click(); });
      async function pick(x) { PICKED = x.pid; $$('.ht-row', all).forEach(li => { const on = li.dataset.ht === x.pid; li.classList.toggle('on', on); const a = $('.ht-a', li); if (on) a.setAttribute('aria-current', 'true'); else a.removeAttribute('aria-current'); });
        const top = `<div class="ht-sh">${window.PIPE.KIND_TAG[x.g.pk] ? `<span class="pl-tag pl-${x.g.pk}">${P.KIND_TAG[x.g.pk]}</span>` : ''}<h2 translate="no">${esc(x.name)}</h2><p class="small">${esc(`${H.whose(x.g.l)} · ${x.go.say}`)}</p></div>`, foot = `<div class="toolbar">${link(x.pid, 'Its timeline', 'btn primary')}${plink(x.g.l.home ? 'properties/' + x.g.l.home : 'leads/' + x.g.l.id, x.g.l.home ? 'Property file' : 'Its lead', 'btn ghost')}</div>`;
        side.innerHTML = `<div class="card tight">${top}<div data-htg><p class="small">Loading...</p>${foot}</div></div>`; const mine = () => side.isConnected && PICKED === x.pid;
        let got = (D.seen = D.seen || new Map()).get(x.pid);
        if (!got) { let T = null; try { const { data, error } = await sb.rpc('agent_timeline_get', { p_property: x.pid, p_timeline: null }); if (!error && data) T = data; } catch (_) { } const h = T ? await home(x.pid) : null; if (T && h) D.seen.set(x.pid, got = { T, h }); if (!mine()) return; if (!got) { $('[data-htg]', side).innerHTML = '<p class="small">It didn\'t load. Check you have signal, then tap the home again.</p>' + foot; return; } }
        const T = got.T, g = $('[data-htg]', side); if (!g) return; g.innerHTML = `<div class="ht-sg">${C.gantt.html(Object.assign(model({ stages: T.stages, stage: T.timeline.stage, target_kind: T.timeline.target_kind, target_date: T.timeline.target_kind !== 'none' ? T.timeline.target_date : null, open_ended: T.timeline.open_ended, template_key: T.timeline.template_key }, D), { marks: marks(T, got.h) }))}</div>${foot}${touchesHTML(T, got.h, 3)}${tiesHTML(got.h, T.today, false)}`;
        C.gantt.wire(g, { stages: () => T.stages, current: +T.timeline.stage, onTap: () => H.portalNav(`properties/${x.pid}/timeline/chart`) }); }
      if (wide()) { const x = rs.find(z => z.pid === PICKED && z.m) || rs.find(z => z.m); if (x) pick(x); else side.innerHTML = ''; }
    }
    return { load, chart, wide, home, took, place, back, goLives, link, marks, keyHTML, pageHTML, pageWire, draw };
  };
})();
