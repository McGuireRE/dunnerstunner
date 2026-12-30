// The pipeline's pages (107; onboarding/PIPELINE-PLAN.md, part A2): Map and Suburbs on Leads, What's nearby, and LockedOn. The rules are in
// pipeline-core.js; app.js hands in what it already has (H) and keeps the Leads page itself.
//
// Buyer-safe: one switch for the Map, Suburbs and What's nearby. On whenever he comes to one of them from anywhere else, and again whenever the
// app has been in the background, whatever was being waited for. While it is on, nothing private is in the page at all, not only out of sight:
// what the map needs stays in this script's memory, a dot carries only its place in the list, a street or a suburb is said only when it is known
// to be one, and a home is drawn in the middle of its 150 m square, with any others in it. Tiles and List are Tim's own and are never on a
// screen with a buyer.
(function () {
  window.PIPEUI = function (H) {
    const { $, $$, esc, sb, plink, atBtn, toast, okId } = H, P = window.PIPE, TL = window.TILES;
    const LEAFLET = 'https://packages.dunnerstunner.co.nz/onboarding/assets/leaflet/';   // absolute: the portal is served from other addresses too
    const DUNEDIN = [-45.874, 170.503];
    const n_ = (n, one, many) => `${n} ${n === 1 ? one : many || one + 's'}`;
    const dot = k => `<span class="pl-dot pl-${k}" aria-hidden="true"></span>`;
    const tag = k => `<span class="pl-tag pl-${k}">${P.KIND_TAG[k]}</span>`;
    const kindWord = k => (P.KINDS.find(x => x[0] === k) || ['', 'Lead'])[1];
    const nap = ms => new Promise(r => setTimeout(r, ms));

    // ── Buyer-safe ──
    // MAP: the map or the suburbs on the page now. AWAY: how many times the app has been left, so what began before then can tell. NEXT: What's
    // nearby opened from a map with Buyer-safe off
    let SAFE = true, AWAY = 0, MAP = null, NEXT = null;
    const hidden = () => document.visibilityState === 'hidden';
    // a page with Buyer-safe on is up: only messages known to name nobody may show over it (say), and what was showing goes (H.hush)
    const quiet = () => SAFE && ((!!MAP && MAP.host.isConnected) || /^leads\/near\//.test(H.at() || '')), say = (msg, kind) => toast(msg, kind, true);
    const back = () => { AWAY++; NEXT = null; SAFE = true; if (quiet()) H.hush(); if (!MAP) return; if (!MAP.host.isConnected) return MAP.end(); MAP.away(); };
    document.addEventListener('visibilitychange', back); window.addEventListener('pagehide', back); window.addEventListener('pageshow', e => { if (e.persisted) back(); });
    const safeOn = () => { SAFE = true; };
    const safeBtn = '<button type="button" class="pm-safe" data-pmsafe role="switch"></button>', saySafe = b => { b.setAttribute('aria-checked', String(SAFE)); b.textContent = SAFE ? 'Buyer-safe on' : 'Buyer-safe off'; };

    // ── what was read ──
    // null: a database without 107, or no answer. Leads is then as it was, with no Map or Suburbs
    async function load(near) { try { const { data, error } = await sb.rpc('agent_pipeline', near ? { p_near: near } : {}); if (error || !data || !Array.isArray(data.homes)) return null; data.leads = data.leads || {}; data.points = data.points || {}; data.tried = new Set(); data.known = new Set((data.suburbs || []).map(P.suburbKey).filter(Boolean)); data.roads = new Set(data.streets || []); HAS = true; return data; } catch (_) { return null; } }
    // the leads, with what 107 knows of each, and the property files at Appraisal or Coming to market beside them. An open lead at one of those
    // homes gives way to its file (dup). One that became a file stays under Closed as before: "Now a property file"
    function join(all, X) {
      const hs = X.homes.filter(h => okId(h.property_id)), pids = new Set(hs.map(h => h.property_id)), by = new Map(all.map(l => [l.id, l]));
      all.forEach(l => { const x = X.leads[l.id] || {}; l.key = x.key || null; l.memo = x.note || ''; l.timeframe = x.timeframe || ''; l.target = x.target || ''; l.wants = x.suburbs || [];
        if (l.kind === 'seller') { l.pk = x.lo || 'lead'; l.dup = TL.isOpen(l) && pids.has(l.property_id); } });
      return all.concat(hs.map(h => { const l = by.get(h.lead_id) || {}, who = (h.people || []).filter(p => okId(p.contact_id)), first = who[0] || {};
        return { id: 'home:' + h.property_id, home: h.property_id, kind: 'seller', status: 'open', became_file_at: null, address: h.address || '', place: '', property_id: h.property_id, profile_only: false, pk: h.pk, stage: h.stage, key: h.key || null,
          contact_id: first.contact_id || null, name: first.name || '', people: who, source: l.source || null, came_from: l.came_from || '', signs: l.signs || [], card_doc_id: l.card_doc_id || null, person_card_doc_id: l.person_card_doc_id || null,
          lead: TL.isOpen(l) && l.id ? l.id : null, tags: h.tags || [], interests: h.interests || [], tasks_open: h.tasks_open, tasks_overdue: h.tasks_overdue, task_ids: h.task_ids, task_late_ids: h.task_late_ids, step: h.step || null, last_touch: h.last_touch || null,
          created_at: h.created_at, find: [h.find, l.find].filter(Boolean).join(' '), memo: TL.isOpen(l) ? (X.leads[l.id] || {}).note || '' : '', timeframe: h.timeframe || '', target: h.target || '', wants: [] }; })); }
    // the lead a file still has open: its next step and touches are kept there
    const itsLead = (l, cls) => l.home && okId(l.lead) ? plink('leads/' + l.lead, 'Its lead', cls || 'btn ghost lt-file') : '';
    // whose home it is, for a tile
    const whose = l => (l.people || []).map(p => p.name).filter(Boolean).slice(0, 2).join(' and ') || 'Owner not known';

    // the homes behind a list of leads and files: each once, at its furthest stage
    function groups(list, X) { const today = H.nzDayOf(Date.now());
      return P.homes(list.filter(l => l.pk && TL.isOpen(l)).map(l => ({ l, key: l.key, pid: l.property_id, pk: l.pk, created_at: l.created_at }))).map(h => { const ls = h.all.map(x => x.l), l = ls[0], withKey = ls.find(x => x.key) || l;
        const addr = String(withKey.address || withKey.place || '').trim(), where = P.parts(addr), w = ls.find(x => x.timeframe || x.target) || {};
        // with Buyer-safe on, the street and suburb are only the known ones: every place that says either reads them here
        const said = () => SAFE ? P.safeParts(addr, (g.pt || {}).matched, { street: !!h.key && X.roads.has(h.key), suburbs: X.known }) : where;
        const g = { key: h.key, pk: h.main.pk, l, ls, addr, get street() { return said().street; }, get suburb() { return said().suburb; }, typed: w.timeframe || '', target: w.target || '', when: P.roughWhen(w.timeframe, w.target, today), get pt() { const p = h.key && X.points[h.key]; return p && p.state === 'found' && p.lon != null ? p : null; }, get look() { return h.key ? X.points[h.key] || null : null; } }; return g; }); }
    // a home's picture, the very one its tile on Leads shows (H.leadPic): its place holds an empty box until the pictures are known, and nothing at all is
    // there with Buyer-safe on, for a photo can say whose home it is. D: the pictures read so far, by place and by person, or null
    const picFor = (g, D) => { if (!D) return ''; for (const l of g.ls) { const h = H.leadPic(l, D); if (h) return h; } return ''; };
    const picBox = (g, i, D, cls) => { if (SAFE) return ''; const h = picFor(g, D); return `<span class="pm-pic ${cls}" data-pmpic="${i}"${h ? '' : ' hidden'}>${h}</span>`; };
    const picFill = (root, gs, D) => { if (SAFE || !root) return; $$('[data-pmpic]', root).forEach(x => { const g = gs[+x.dataset.pmpic], h = x.hidden && g ? picFor(g, D) : ''; if (h) { x.innerHTML = h; x.hidden = false; } }); H.thumbs(); };
    // where a home is drawn
    const at = g => SAFE ? P.near(g.pt) : g.pt;
    const safeName = g => [g.street, g.suburb].filter(Boolean).join(', ') || 'Street not certain';

    // ── the row of views, the colour key ──
    // time (108): Timeline is one of them, except while Buyer-safe is on over the Map or Suburbs, which doesn't cover it
    const viewsHTML = (st, time, noKey) => `<div class="pv-views" role="group" aria-label="How they show">${[['tiles', 'Tiles'], ['list', 'List'], ['map', 'Map'], ['suburbs', 'Suburbs']].concat(time && !(SAFE && ['map', 'suburbs'].includes(st.view)) ? [['timeline', 'Timeline']] : []).map(([k, t]) => H.tfChip(st, 'view', k, t)).join('')}</div>${noKey ? '' : `
      <div class="pv-key" role="group" aria-label="Tap a kind to hide it, and again to show it">${P.KINDS.map(([k, t]) => H.tfChip(st, 'off', k, dot(k) + t)).join('')}</div>`}`;   // noKey (121): the kinds are the homes', so not on Timeline's People

    // takes parts of a page out of the page, and puts them back where they were
    const veil = nodes => { let marks = null; return on => { if (on === !!marks) return; if (on) marks = nodes.map(x => { const c = document.createComment(''); x.replaceWith(c); return c; }); else { marks.forEach((c, i) => c.replaceWith(nodes[i])); marks = null; } }; };

    // ── Suburbs ──
    function suburbsHTML(gs, list, X) {
      const rows = P.suburbs(gs.map(g => ({ main: { pk: g.pk }, suburb: g.suburb })), list.filter(l => l.kind === 'buyer' && TL.isOpen(l)).map(l => ({ id: l.contact_id || l.id, suburbs: l.wants || [] })), SAFE ? X.known : null);
      if (!rows.length) return '<div class="card note tight"><p class="small" style="margin:0">No homes to count here.</p></div>';
      return `<ul class="ps" id="psRows">${rows.map(s => { const says = [s.lead && n_(s.lead, 'lead'), s.appr && n_(s.appr, 'appraisal'), s.list && `${s.list} coming`, s.buyers && `${n_(s.buyers, 'buyer')} looking`].filter(Boolean).join(' · '), go = s.key && s.n;
        const inner = `<span class="ps-h"><strong>${esc(s.name || 'Suburb not known')}</strong><span class="ps-n">${s.n}</span></span>${s.n ? `<span class="ps-bar" aria-hidden="true">${P.KINDS.map(([k]) => s[k] ? `<i class="pl-${k}" style="flex-grow:${s[k]}"></i>` : '').join('')}</span>` : ''}<span class="small">${says}</span>`;
        return `<li>${go ? `<button type="button" class="ps-row" data-ps="${esc(s.key)}" aria-label="${esc(`${s.name}: ${says}. Open on the map`)}">${inner}</button>` : `<div class="ps-row">${inner}</div>`}</li>`; }).join('')}</ul>`; }
    // o: { X, all() the homes, goals() the leads they came from, line(safe), onSafe(on) }
    function suburbs(host, o) { if (MAP) MAP.end(); if (hidden()) SAFE = true;
      host.innerHTML = `<div class="pm-bar no-print"><span></span>${safeBtn}</div><p class="small pm-line" data-pmline role="status"></p><div data-psout></div>`; const q = s => host.querySelector(s), M = { kind: 'suburbs', host };
      const paint = () => { if (MAP !== M || !host.isConnected) return; saySafe(q('[data-pmsafe]')); host.classList.toggle('safe', SAFE); q('[data-pmline]').textContent = o.line(SAFE); q('[data-psout]').innerHTML = suburbsHTML(o.all(), o.goals(), o.X); };
      host.onclick = e => { if (!e.target.closest('[data-pmsafe]') || (SAFE && hidden())) return; SAFE = !SAFE; if (SAFE) H.hush(); o.onSafe(SAFE); paint(); };
      Object.assign(M, { redraw: paint, away: () => { o.onSafe(SAFE); paint(); }, end: () => { if (MAP === M) MAP = null; } }); MAP = M; o.onSafe(SAFE); paint(); if (SAFE) H.hush(); return M; }

    // ── the map ──
    let LIB = null;   // Leaflet, fetched the first time a map opens and not before
    const lib = () => window.L && window.L.map ? Promise.resolve(window.L) : LIB = LIB || Promise.all([['link', { rel: 'stylesheet', href: LEAFLET + 'leaflet.css' }], ['script', { src: LEAFLET + 'leaflet.js' }]].map(([t, a]) => new Promise((ok, no) => { const e = Object.assign(document.createElement(t), a); e.onload = ok; e.onerror = () => { e.remove(); no(new Error('no map')); }; document.head.appendChild(e); }))).then(() => window.L).catch(e => { LIB = null; throw e; });

    // o: { X, onSafe(on), dots() the homes to draw, all() the homes it speaks for, line(safe) a line to say, near, after() after a change }
    function mount(host, o) {
      if (MAP) MAP.end(); if (hidden()) SAFE = true;
      const X = o.X, set = P.tileSetting(X.tiles), M = { kind: 'map', host, who: 'homes' };
      let map = null, marks = null, labels = null, ring = null, plain = false, open = null, pin = null, focus = o.focus || null, touched = false, busy = false, ended = false, L = null, spots = [];
      host.innerHTML = `<div class="pm-bar no-print">${o.near ? o.near.bar() : `<div class="pm-who" role="group" aria-label="What the dots are"><button type="button" class="chip lt-chip" data-pmwho="homes">Property</button><button type="button" class="chip lt-chip" data-pmwho="people">People</button></div>`}${safeBtn}</div>
        <p class="small pm-line" data-pmline role="status"></p>
        <div class="pm-wrap"><div class="pm-map" data-pmmap role="region" aria-label="Map"></div><div class="pm-focus" data-pmfocus hidden></div><div class="pm-cross" data-pmcross hidden aria-hidden="true"></div><div class="pm-card" data-pmcard hidden></div></div>
        <div data-pmmiss></div>`;
      const q = s => host.querySelector(s), live = () => !ended && host.isConnected && MAP === M, mapEl = q('[data-pmmap]');
      const shown = () => o.dots().filter(g => !focus || P.suburbKey(g.suburb) === focus.key);
      const ll = p => [p.lat, p.lon], spotOf = g => (SAFE ? 'near ' : '') + P.spotKey(at(g)), where = gs => [...new Set(gs.map(safeName))].join('; ');

      // the homes at one place (with Buyer-safe on, in one square) share a dot; the furthest stage gives its colour
      function place() { const by = new Map(); shown().forEach(g => { if (!g.pt) return; const k = spotOf(g); if (!by.has(k)) by.set(k, { k, gs: [] }); by.get(k).gs.push(g); });
        spots = [...by.values()]; spots.forEach(s => { s.gs.sort((a, b) => P.rank(b.pk) - P.rank(a.pk)); s.pk = s.gs[0].pk; s.at = at(s.gs[0]); });
        if (M.who === 'people') spots = SAFE ? [] : spots.map(s => { const who = new Map(); s.gs.forEach(g => g.ls.forEach(l => (l.people && l.people.length ? l.people : l.contact_id ? [{ contact_id: l.contact_id, name: l.name }] : []).forEach(p => { if (!okId(p.contact_id)) return; if (!who.has(p.contact_id)) who.set(p.contact_id, { id: p.contact_id, name: p.name, part: p.part, gs: [] }); const w = who.get(p.contact_id); if (!w.gs.includes(g)) w.gs.push(g); }))); return Object.assign(s, { who: [...who.values()] }); }).filter(s => s.who.length); }
      function draw() { if (!map) return; place(); marks.clearLayers();
        spots.forEach((s, i) => { const c = M.who === 'people' ? s.who.length : s.gs.length, txt = c > 1 ? c : M.who === 'people' ? TL.initials(s.who[0].name) || '?' : '', first = s.gs[0];
          const say = M.who === 'people' ? s.who.map(w => w.name || 'Name not known').join(', ') : c > 1 ? `${c} homes here, ${SAFE ? where(s.gs) : H.tileAddr(first.addr)}` : `${kindWord(s.pk)}: ${SAFE ? safeName(first) : H.tileAddr(first.addr)}`;
          const m = L.marker(ll(s.at), { icon: L.divIcon({ className: 'pm-hit', iconSize: [36, 36], html: `<span class="pm-dot pl-${s.pk}${txt === '' ? '' : ' n'}${s.k === open ? ' on' : ''}">${esc(String(txt))}</span>` }), keyboard: true, riseOnHover: true, zIndexOffset: s.k === open ? 1000 : 0 }).addTo(marks), e = m.getElement();
          e.setAttribute('aria-label', say); e.dataset.i = i; m.on('click', () => tap(i)); e.addEventListener('keydown', ev => { if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); tap(i); } }); });
        if (o.near) { const c = o.near.home(); if (ring) ring.remove(); if (o.near.here) o.near.here.remove(); ring = null;
          if (c.pt) { ring = L.circle(ll(at(c)), { radius: o.near.far(), interactive: false, className: 'pm-ring' }).addTo(map); o.near.here = L.marker(ll(at(c)), { icon: L.divIcon({ className: 'pm-hit', iconSize: [36, 36], html: '<span class="pm-dot pm-here"></span>' }), interactive: false, keyboard: false }).addTo(map); } }
        names(); }
      // on a plain background, each suburb's name stands in the middle of its homes
      function names() { labels.clearLayers(); if (!plain) return; const by = new Map(); o.all().forEach(g => { if (!g.pt || !g.suburb) return; const k = P.suburbKey(g.suburb); if (!by.has(k)) by.set(k, { name: g.suburb, ps: [] }); by.get(k).ps.push(at(g)); });
        by.forEach(s => L.marker([Math.max(...s.ps.map(p => p.lat)), s.ps.reduce((t, p) => t + p.lon, 0) / s.ps.length], { icon: L.divIcon({ className: 'pm-sub', iconSize: [0, 0], html: `<span>${esc(s.name)}</span>` }), interactive: false, keyboard: false }).addTo(labels)); }
      function fit() { if (!map) return; if (o.near) { const c = o.near.home(); if (c.pt) map.fitBounds(L.latLng(ll(at(c))).toBounds(o.near.far() * 2.1), { animate: false }); return; }
        const ps = spots.length ? spots.map(s => ll(s.at)) : M.who === 'people' ? shown().filter(g => g.pt).map(g => ll(at(g))) : []; if (ps.length) map.fitBounds(ps, { padding: [34, 34], maxZoom: 15, animate: false }); else map.setView(DUNEDIN, 12, { animate: false }); }
      function zoomTop() { if (map) map.setMaxZoom(SAFE ? Math.min(16, set ? set.max_zoom : 16) : set ? set.max_zoom : 18); }

      const timing = g => [g.typed, g.target ? 'aiming for ' + H.around(g.target) : ''].filter(Boolean).join(' · ');
      function card() { const c = q('[data-pmcard]'), s = spots.find(x => x.k === open); c.hidden = !s || !!pin; if (!s || pin) { c.innerHTML = ''; return; }
        const x = '<button type="button" class="pm-x" data-pmclose aria-label="Close">×</button>';
        if (SAFE) { c.innerHTML = `${x}${s.gs.length > 1 ? `<p class="small pm-many">${s.gs.length} homes here</p>` : ''}${s.gs.map(g => `<div class="pm-one">${tag(g.pk)}<h3>${esc(safeName(g))}</h3><p class="small">${esc(g.when || 'Timing not certain yet')}</p></div>`).join('')}<p class="small pm-note">Buyer-safe: no names, numbers or notes</p>`; return; }
        if (M.who === 'people') { c.innerHTML = x + s.who.map(w => `<div class="pm-one"><h3>${plink('people/' + w.id, `<span translate="no">${H.dncTag(w.id)}${esc(w.name || 'Name not known')}</span>`)}</h3>${w.gs.map(g => `<p class="small">${tag(g.pk)} <span translate="no">${esc(H.tileAddr(g.addr))}</span>${timing(g) ? ' · ' + esc(timing(g)) : ''}</p>`).join('')}</div>`).join(''); return; }
        c.innerHTML = `${x}${s.gs.length > 1 ? `<p class="small pm-many">${s.gs.length} homes here</p>` : ''}${s.gs.map((g, i) => { const l = g.l, memo =(g.ls.find(z => z.memo) || {}).memo || '', pid = (g.ls.find(z => okId(z.property_id)) || {}).property_id;
          return `<div class="pm-one">${picBox(g, i, o.docs && o.docs(), 'pm-one-pic')}${tag(g.pk)}<h3 translate="no">${esc(H.tileAddr(g.addr) || 'Address not known yet')}</h3><p class="small">${esc(timing(g) || 'No timing noted yet')}</p>
            <div class="pm-private"><strong translate="no">${H.whoseHTML({ people: g.ls.flatMap(z => z.people || (z.contact_id ? [z] : [])).filter((p, i, a) => a.findIndex(z => z.contact_id === p.contact_id) === i) })}</strong>${memo ? `<span translate="no">${esc(memo)}</span>` : ''}</div>
            <div class="pm-acts">${plink(l.home ? 'properties/' + l.home : 'leads/' + l.id, 'Open', 'btn primary')}${pid && !(o.near && o.near.home().pid === pid) ? `<button type="button" class="btn ghost" data-pmnear="${esc(pid)}">What's nearby</button>` : ''}${pid ? H.itsTime(pid, 'btn ghost') : ''}${itsLead(l, 'btn ghost')}${g.ls.slice(1).filter(z => !z.home && z.id !== l.lead && okId(z.id)).map(z => plink('leads/' + z.id, 'The lead here too', 'btn ghost')).join('')}<button type="button" class="btn link" data-pmmove="${o.all().indexOf(g)}">Move the dot</button></div></div>`; }).join('')}`; H.thumbs(); }
      // the pictures have come in since the card was opened
      function pics() { const s = live() && !SAFE && !pin && M.who === 'homes' && spots.find(x => x.k === open); if (s) picFill(q('[data-pmcard]'), s.gs, o.docs && o.docs()); }
      function tap(i) { if (pin) return; const s = spots[i]; if (!s) return; open = open === s.k ? null : s.k; draw(); card(); if (open) { const b = q('[data-pmclose]'); if (b) b.focus({ preventScroll: true }); if (map) { const y = map.latLngToContainerPoint(ll(s.at)).y, h = q('[data-pmcard]').offsetHeight + 44, max = mapEl.clientHeight - h; if (y > max && max > 30) map.panBy([0, y - max + 20], { animate: false }); } q('[data-pmcard]').scrollIntoView({ block: 'nearest' }); } }

      // ── homes with no place on the map yet ──
      const misses = () => o.all().filter(g => !g.pt), pending = g => g.key && (!g.look || (g.look.state === 'none' && Date.now() - new Date(g.look.looked_at || 0) > 30 * 864e5)) && !X.tried.has(g.key);
      function miss() { const box = q('[data-pmmiss]'), ms = misses(), was = $('details', box), wasOpen = !!was && was.open; if (!ms.length) { box.innerHTML = ''; return; }
        if (SAFE) { box.innerHTML = `<p class="small pm-missn">${n_(ms.length, 'home is', 'homes are')} not on the map yet.</p>`; return; }
        const all = o.all(); box.innerHTML = `<details class="card tight pm-miss" id="pmMiss"${wasOpen ? ' open' : ''}><summary>Not on the map yet <span class="small">${ms.length}</span></summary><ul class="needs">${ms.map(g => { const i = all.indexOf(g), k = g.look, own = g.l.home ? 'properties/' + g.l.home : 'leads/' + g.l.id;
          const opts = k && k.state === 'check' ? k.options || [] : [];
          return `<li data-pmm="${i}"><div class="what">${plink(own, `<strong translate="no">${esc(H.tileAddr(g.addr) || whose(g.l))}</strong>`)}<span class="small">${!g.key ? 'Needs a street address first. Open it to add one.' : opts.length ? 'Which one is it?' : k ? 'The address finder didn\'t find it for certain.' : 'Not looked for yet.'}</span>
            ${g.key ? `<div class="chip-row">${opts.map((x, j) => `<button type="button" class="chip" data-pmopt="${j}"><span translate="no">${esc(x.label)}</span></button>`).join('')}<button type="button" class="chip" data-pmpin>Put it on the map myself</button>${k ? '<button type="button" class="chip" data-pmagain>Look again</button>' : ''}</div>` : ''}</div></li>`; }).join('')}</ul></details>`; }

      function line() { const bits = [o.line(SAFE)].filter(Boolean);
        if (M.who === 'people' && SAFE) bits.push('People show only with Buyer-safe off, so nobody\'s name is ever on a screen a buyer can see.');
        if (!set) bits.push('The street map is not set up yet, so the homes are on a plain background.'); else if (plain) bits.push('The street map isn\'t loading, so the homes are on a plain background.');
        if (busy) bits.push('Finding the rest on the map…'); q('[data-pmline]').textContent = bits.join(' '); }
      function bar() { saySafe(q('[data-pmsafe]')); $$('[data-pmwho]', host).forEach(x => x.setAttribute('aria-pressed', String(x.dataset.pmwho === M.who)));
        // the suburb he came for, in the words that may be said now; one that is not known to be a suburb is let go
        if (focus) { const g = o.all().find(x => P.suburbKey(x.suburb) === focus.key); if (g) focus = { key: focus.key, name: g.suburb }; else if (SAFE) focus = null; }
        const f = q('[data-pmfocus]'); f.hidden = !focus; f.innerHTML = focus ? `<strong>${esc(focus.name)}</strong> <span class="small">${n_(shown().length, 'home')}</span><button type="button" class="pm-x" data-pmwide aria-label="Show everywhere">×</button>` : ''; host.classList.toggle('safe', SAFE); }
      function paint(refit) { if (!live()) return; bar(); line(); draw(); if (open && !spots.some(s => s.k === open)) open = null; if (refit) fit(); card(); miss(); if (o.after) o.after(); }

      // the ones with no place yet are looked for one at a time while the map is on the screen: 12 at most each time it opens, and it stops when the finder does not answer
      async function ask(g, more) { try { const { data, error } = await sb.functions.invoke('property-lookup', { body: Object.assign({ mode: 'point', address: g.addr }, more) }); if (error || !data || data.ok !== true) return null; if (data.point) X.points[g.key] = data.point; return data; } catch (_) { return null; } }
      async function fill() { if (busy || !map) return; let n = 0, bad = 0; const on = () => live() && document.visibilityState !== 'hidden' && navigator.onLine !== false && !pin; X.asked = X.asked || 0;
        while (X.asked < 12 && bad < 2 && on()) { const g = misses().find(pending); if (!g) break; busy = true; n++; X.asked++; X.tried.add(g.key); line(); const d = await ask(g); if (!live()) return; bad = d ? 0 : bad + 1; if (d && g.pt) paint(!touched); else miss(); await nap(200); }
        busy = false; if (n && live()) { line(); miss(); } }

      // put by hand: the map moves under a cross
      function pinStart(g) { pin = { g }; open = null; touched = true; if (g.pt) map.setView(ll(g.pt), Math.max(map.getZoom(), 17), { animate: false }); q('[data-pmcross]').hidden = false; draw(); card(); const f = q('[data-pmfocus]'); f.hidden = false; f.innerHTML = '';
        f.insertAdjacentHTML('beforeend', `<p>Move the map until the cross is on <strong translate="no">${esc(H.tileAddr(g.addr))}</strong>.</p><div class="pm-acts"><button type="button" class="btn primary" data-pmput>Put it here</button><button type="button" class="btn ghost" data-pmstop>Cancel</button>${g.pt && g.pt.from === 'hand' ? '<button type="button" class="btn link" data-pmfind>Let the address finder place it</button>' : ''}</div>`); q('.pm-wrap').classList.add('pinning'); mapEl.scrollIntoView({ block: 'nearest' }); }
      function pinEnd() { if (!pin) return; pin = null; q('[data-pmcross]').hidden = true; q('.pm-wrap').classList.remove('pinning'); }
      async function pinPut(b) { const g = pin.g, c = map.getCenter(), r = await H.leadCall(b, 'agent_map_point', { p: { address: g.addr, state: 'found', from: 'hand', lon: +c.lng.toFixed(6), lat: +c.lat.toFixed(6) } }); if (!r) return; X.points[g.key] = r; if (!live()) return; pinEnd(); if (!SAFE) open = spotOf({ pt: r }); paint(); say('It\'s on the map.'); }
      async function again(b, g) { const r = await H.leadCall(b, 'agent_map_point', { p: { address: g.addr, forget: true } }, 'Looking...'); if (!r) return; delete X.points[g.key]; X.tried.add(g.key); if (b.isConnected) { b.disabled = true; atBtn(b, 'Looking...', 'busy'); } const d = await ask(g); if (!live()) return; pinEnd(); paint(); say(!d ? 'The address finder didn\'t answer. Try again soon.' : g.pt ? 'Found. It\'s on the map.' : 'Still not certain. You can put it on the map yourself.', d ? undefined : 'err'); }

      // an open card stays with its home, whose spot is another one now
      function setSafe(on) { if (SAFE === on || (!on && hidden())) return; const y = q('.pm-wrap').getBoundingClientRect().top, g = ((spots.find(s => s.k === open) || {}).gs || [])[0]; SAFE = on; if (on) H.hush(); open = g && !(on && M.who === 'people') ? spotOf(g) : null; if (on) pinEnd(); zoomTop(); if (o.onSafe) o.onSafe(on); paint(); if (o.near && !touched) fit();
        const d = q('.pm-wrap').getBoundingClientRect().top - y; if (d) window.scrollBy(0, d); }   // what comes and goes above the map doesn't move it
      host.onclick = async e => { const t = s => { const b = e.target.closest(s); return b && host.contains(b) ? b : null; }; let b;
        if (t('[data-pmsafe]')) return setSafe(!SAFE);
        if (t('[data-pmretry]')) return start();
        if ((b = t('[data-pmwho]'))) { M.who = b.dataset.pmwho; open = null; pinEnd(); return paint(); }
        if (t('[data-pmclose]')) { const i = spots.findIndex(s => s.k === open); open = null; draw(); card(); const m = host.querySelector(`.pm-hit[data-i="${i}"]`); if (m) m.focus({ preventScroll: true }); return; }
        if (t('[data-pmwide]')) { focus = null; open = null; touched = false; return paint(true); }
        if ((b = t('[data-pmnear]'))) { NEXT = SAFE ? null : { pid: b.dataset.pmnear, at: Date.now(), away: AWAY }; return H.portalNav('leads/near/' + b.dataset.pmnear); }
        if (t('[data-pmstop]')) { pinEnd(); return paint(); }
        if ((b = t('[data-pmput]')) && pin) return pinPut(b);
        if ((b = t('[data-pmfind]')) && pin) return again(b, pin.g);
        if (!map || SAFE) return;
        if ((b = t('[data-pmmove]'))) { const g = o.all()[+b.dataset.pmmove]; if (g && g.key) pinStart(g); return; }
        const li = t('[data-pmm]'), g = li && o.all()[+li.dataset.pmm]; if (!g) return;
        if (t('[data-pmpin]')) return pinStart(g);
        if ((b = t('[data-pmagain]'))) return again(b, g);
        if ((b = t('[data-pmopt]'))) { const x = (g.look && g.look.options || [])[+b.dataset.pmopt]; if (!x) return; b.disabled = true; atBtn(b, 'Looking...', 'busy'); const d = await ask(g, { candidate: x.index, finder: x.finder, expect: x.label }); if (!live()) return; if (g.pt) { paint(true); say('It\'s on the map.'); } else { paint(); say(d ? 'That one has changed. Look again, or put it on the map yourself.' : 'The address finder didn\'t answer. Try again soon.', 'err'); } }
      };

      async function start() { mapEl.innerHTML = '<p class="small pm-wait">Opening the map…</p>'; bar(); line(); miss();
        try { L = await lib(); } catch (_) { if (live()) mapEl.innerHTML = '<div class="pm-wait"><p>The map couldn\'t open. Check you have signal.</p><button type="button" class="btn ghost" data-pmretry>Try again</button></div>'; return; }
        if (!live() || map) return; mapEl.innerHTML = '';
        map = L.map(mapEl, { zoomControl: false, minZoom: 5, maxZoom: 18, zoomSnap: 0.5, zoomAnimation: !matchMedia('(prefers-reduced-motion: reduce)').matches }); L.control.zoom({ position: 'topright' }).addTo(map); map.attributionControl.setPrefix(false); labels = L.layerGroup().addTo(map); marks = L.layerGroup().addTo(map); zoomTop(); map.setView(DUNEDIN, 12, { animate: false });
        mapEl.addEventListener('pointerdown', () => { touched = true; }, true); mapEl.addEventListener('wheel', () => { touched = true; }, { passive: true, capture: true });
        // the map's own words must always show, and link to their terms. Tiles that don't come leave a plain background, never an empty page
        if (set) { let good = 0, bad = 0; const flat = on => { if (plain !== on && live()) { plain = on; mapEl.classList.toggle('plain', on); line(); names(); } };
          const y = L.tileLayer(set.url, { attribution: set.attribution_url ? `<a href="${esc(set.attribution_url)}" target="_blank" rel="noopener">${esc(set.attribution)}</a>` : esc(set.attribution), maxNativeZoom: set.max_zoom, maxZoom: 18 });
          y.on('loading', () => { good = bad = 0; }).on('tileload', () => { good++; flat(false); }).on('tileerror', () => { bad++; }).on('load', () => flat(!good && bad > 0)); y.addTo(map); setTimeout(() => { if (live() && !good) flat(true); }, 8000); }
        else { plain = true; mapEl.classList.add('plain'); }
        paint(true); fill(); }

      Object.assign(M, { start, fill, pics, redraw:refit => paint(refit), setFocus: f => { focus = f; open = null; touched = false; paint(true); }, setSafe,
        away: () => { pinEnd(); open = null; zoomTop(); if (o.onSafe) o.onSafe(SAFE); paint(); fill(); },   // Buyer-safe is on by now (back)
        end: () => { if (ended) return; ended = true; if (map) try { map.remove(); } catch (_) { } map = null; if (MAP === M) MAP = null; } });
      MAP = M; if (SAFE) H.hush(); if (o.onSafe) o.onSafe(SAFE); start(); return M;
    }
    const stop = () => { if (MAP) MAP.end(); };

    // ── What's nearby ── one home in the middle, a ring, and the other homes inside it, nearest first
    // its button is there only once this database is known to have 107: until the answer is in, an empty place holds its spot, and without 107 nothing shows
    let HAS = null, asking = false, NEARS = 0; const nearLink = (pid, cls) => plink('leads/near/' + pid, 'What\'s nearby', cls || 'btn ghost');
    async function askHas() { if (asking) return; asking = true; try { const { error } = await sb.from('map_points').select('addr_key').limit(1); if (!error) HAS = true; else if (/PGRST205|42P01|schema cache|does not exist/.test(`${error.code || ''} ${error.message || ''}`)) HAS = false; } catch (_) { } asking = false;
      setTimeout(() => { if (HAS) $$('[data-pnwait]').forEach(x => { x.outerHTML = nearLink(x.dataset.pnwait, x.dataset.cls); }); }, 0); }
    const nearBtn = (pid, cls) => { if (!okId(pid) || HAS === false) return ''; if (HAS) return nearLink(pid, cls); askHas(); return `<span hidden data-pnwait="${esc(pid)}" data-cls="${esc(cls || '')}"></span>`; };
    async function viewNear(pid) {
      // Buyer-safe is off here only when he came from a map with it off and the app has not been left since: that is looked at after the wait, not before it
      stop(); SAFE = true; H.hush(); const n = NEXT && NEXT.pid === pid && Date.now() - NEXT.at < 10000 ? NEXT : null, me = ++NEARS; NEXT = null;
      H.header('What\'s nearby', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>';
      const [X, all0] = await Promise.all([load(pid), H.leadsLoad(), H.dncLoad()]); if (H.at() !== 'leads/near/' + pid || me !== NEARS) return;
      if (!X || !X.near) return H.missing('That home didn\'t open. Check you have signal, then try again.');
      const all = join(all0, X), none = TL.leadNone(), here = groups([{ pk: 'lead', status: 'open', key: X.near.key, address: X.near.address, property_id: pid, id: pid, people: [] }], X)[0]; here.pid = pid; if (X.near.profile_only === false) here.l.home = pid; else { const l = all0.find(l => l.property_id === pid); if (l) here.l.id = l.id; }
      const others = groups(all.filter(l => TL.leadFits(l, none, {})), X).filter(g => !(here.key && g.key === here.key) && !g.ls.some(l => l.property_id === pid)); let far = 1000;
      // with Buyer-safe on, who is inside the ring and how far are worked out between the spots drawn, so neither says more than they do
      const inside = () => !here.pt ? [] : others.filter(g => g.pt).map(g => ({ g, m: P.metres(at(here), at(g)) })).filter(x => x.m <= far).sort((a, b) => a.m - b.m);
      SAFE = !(n && n.away === AWAY && !hidden());
      H.main().innerHTML = '<div class="view-pad pn" id="pnPage"><div id="pnTop"></div><div class="pm near" id="pnMap"></div><div id="pnList"></div></div>';
      // the pictures of the homes in the ring, read only once Buyer-safe is off, and each only once
      const D = { by: new Map(), byC: new Map() }, asked = new Set();
      const picsIn = async list => { const want = list.flatMap(g => g.ls).filter(l => !asked.has(l.id)); if (!want.length) return; want.forEach(l => asked.add(l.id));
        const got = await H.picsOf(want); got.by.forEach((v, k) => D.by.set(k, v)); got.byC.forEach((v, k) => D.byC.set(k, v)); if (me !== NEARS || SAFE || !$('#pnList')) return; picFill($('#pnList'), inside().map(x => x.g), D); M.pics(); };
      const after = () => { const l = inside(), km = far / 1000;
        $('#pnTop').innerHTML = `${SAFE ? '' : '<span class="agent-flag af-plain">Only you see this</span>'}<h1>Near <span${SAFE ? '' : ' translate="no"'}>${esc(SAFE ? safeName(here) === 'Street not certain' ? 'this home' : safeName(here) : H.tileAddr(X.near.address) || 'this home')}</span></h1><p class="small">Within about ${km} km · ${n_(l.length, 'other home')}</p>`;
        $('#pnList').innerHTML = `${SAFE ? '' : H.dncMiss()}${l.length ? `<ul class="needs pn-rows">${l.map(({ g, m }, i) => `<li>${dot(g.pk)}${picBox(g, i, D, 'pn-pic')}<div class="what">${SAFE ? `<strong>${esc(safeName(g))}</strong><span class="small">${kindWord(g.pk)} · ${esc(g.when || 'timing not certain yet')}</span>` : `${plink(g.l.home ? 'properties/' + g.l.home : 'leads/' + g.l.id, `<strong translate="no">${esc(H.tileAddr(g.addr))}</strong>`)}<span class="small">${kindWord(g.pk)} · <span translate="no">${H.whoseHTML(g.l)}</span>${g.typed || g.when ? ' · ' + esc(g.typed || g.when) : ''}</span>${H.itsTime((g.ls.find(z => okId(z.property_id)) || {}).property_id, 'pn-time')}`}</div><span class="small pn-m">${SAFE ? P.roughMetres(m) : P.saidMetres(m)}</span></li>`).join('')}</ul>` : `<div class="card note tight"><p class="small" style="margin:0">${here.pt ? `Nothing else of yours within about ${km} km.` : SAFE ? 'This home is not on the map yet.' : 'This home is not on the map yet. Place it under the map, then what is around it shows here.'}</p></div>`}
          <div class="toolbar"><button type="button" class="btn ghost" id="pnFar">${far === 1000 ? 'Widen to 2 km' : 'Back to 1 km'}</button></div>`;
        $('#pnFar').onclick = () => { far = far === 1000 ? 2000 : 1000; M.redraw(true); }; if (!SAFE) { H.thumbs(); picsIn(l.map(x => x.g)); } };
      const M = mount($('#pnMap'), { X, all: () => [here].concat(others), dots: () => inside().map(x => x.g), line: () => '', after, docs: () => D, near: { home: () => here, far: () => far, bar: () => '<span></span>' } });
      after(); H.top(); }

    // ── LockedOn ── what waits for him, the file, and what was brought in
    const ISWORD = { here: 'Already here', new: 'New', check: 'To check', out: 'Left out' }, FACT = { address: 'Address', name: 'Name', email: 'Email', phone: 'Phone' };
    const day = t => H.shortDay(t), PART = 100, MARKS = 20;   // rows at a time, and marks in them, as each one is looked for in every letter filed: 107's lockedon_run takes no more, so a part is done well inside the time a call has
    // the database stops a call that runs too long, and keeps nothing of it. Said in plain words, and the button is still there to try again
    const tooLong = e => !!e && (e.code === '57014' || /statement timeout|canceling statement/i.test(e.message || ''));
    async function call(btn, name, args, busy, undone) { const r = await H.leadCall(btn, name, args, busy); if (!r && tooLong(H.lastErr()) && btn.isConnected) atBtn(btn, `That took too long and was stopped, so ${undone || 'nothing was saved'}. Try it again.`, 'err'); return r; }
    async function viewLockedOn() {
      H.header('LockedOn', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>';
      let slow = false; const read = async () => { try { const { data, error } = await sb.rpc('agent_lockedon'); slow = tooLong(error); return error ? null : data; } catch (_) { return null; } };
      let D = await read(); if (H.at() !== 'leads/lockedon') return;
      if (!D) { H.main().innerHTML = `<div class="view-pad lo"><h1>LockedOn</h1><p id="loShut">${slow ? 'This page took too long to open.' : 'This page didn\'t open. Check you have signal.'}</p><button type="button" class="btn" id="loAgain">Try again</button></div>`; $('#loAgain').onclick = () => viewLockedOn(); return; }
      H.main().innerHTML = `<div class="view-pad lo" id="loPage"><span class="agent-flag af-plain">Only you see this</span><h1>LockedOn</h1><p class="small">What LockedOn says fills blanks here. It never changes what you have, and nothing is sent back to it.</p>
        <div id="loWait"></div><section class="card tight" id="loFile"></section><div id="loRuns"></div></div>`;
      const page = $('#loPage'), ok = () => page.isConnected;

      // the ones only he can answer
      const b = (body, text, main) => `<button type="button" class="chip${main ? ' lo-main' : ''}" data-loa="${esc(JSON.stringify(body))}">${text}</button>`;
      // before he taps: LockedOn says do not contact of whoever this row is, or of one of those he can pick
      const mayMark = (x, on, now) => now ? ' · do not contact already' : on && !(x.fields || {}).dnc ? ' · do not contact' : '';
      // names in a sentence, two records of one name said to be two
      const people = l => [...new Set(l)].map(n => { const k = l.filter(x => x === n).length; return k > 1 ? `${n} (${k === 2 ? 'both' : 'all ' + k} records)` : n; }).join(', ');
      const saysHTML = x => { const f = x.fields || {}, a = (x.asks || []).find(q => q.ask === 'person'), some = a && ((a.options || []).some(o => o.dnc) || a.new_dnc); if (!x.says && !some) return '';
        const lead = /^LockedOn says do not contact/.test(x.reason || '') ? '' : 'LockedOn says do not contact. ';
        return `<span class="small lo-dnc" data-losays>${a && !f.dnc ? 'LockedOn says do not contact of the ones marked so below.' : lead + (a ? 'The mark goes on whoever you say this is.' : 'The mark stays with this person, whatever you choose here.')}</span>`; };
      const askHTML = (x, a) => { const name = v => `<span translate="no">${esc(v)}</span>`, o = a.options || [], fresh = () => b({ person: 'new' }, 'Someone new' + mayMark(x, a.new_dnc)) + b({ person: 'none' }, 'Leave the person off');
        // someone here with only the email, number or name of a person LockedOn marks: the mark is theirs only if he says so
        if (a.ask === 'marked') return `<p class="small lo-q">Is this the person LockedOn means? Emails and calls to them are off until you say. Letters stop only in the marked name.</p><div class="chip-row">${b({ same: true }, 'Yes, it is them')}${b({ same: false }, 'No, not them')}</div>`;
        if (a.ask === 'address') return `<label class="f">The address<input type="text" data-nodirty data-load maxlength="300" value="${esc((x.fields || {}).address || '')}" placeholder="12 Example Street, Suburb"></label><div class="chip-row"><button type="button" class="chip" data-loadgo>Use this address</button></div>`;
        if (a.ask === 'property' && !o.length) return `<div class="chip-row">${b({ property: 'different' }, 'It is a home of its own')}</div>`;   // the home it was like has gone since
        if (a.ask === 'property') return `<p class="small lo-q">Is it one of these homes?</p><div class="chip-row">${o.map(p => b({ property: p.id }, 'Yes, ' + name(H.tileAddr(p.label)))).join('')}${b({ property: 'different' }, 'No, a different home')}</div>`;
        if (a.ask === 'closed') return `<div class="chip-row">${b({ closed: 'new' }, 'Start a new lead there')}</div>`;
        if (a.ask === 'stage') return `<p class="small lo-q">What does "${name(x.status || 'no status')}" mean?</p><div class="chip-row">${P.KINDS.map(([k, t]) => b({ stage: k }, t)).join('')}</div>`;
        // a mark can be for two people, and for someone he has archived: tick each, the likely ones ticked already
        if (a.ask === 'person' && (x.fields || {}).dnc && o.length) return `<fieldset class="lo-who"><legend class="small lo-q">Who is it? Tick everyone the do-not-contact mark is for.</legend>${o.map(p => `<label class="lo-tick"><input type="checkbox" data-nodirty data-lowho value="${esc(p.id)}"${p.likely ? ' checked' : ''}><span>${name(p.label || 'Name not known')}${mayMark(x, p.dnc, p.on)}</span></label>`).join('')}</fieldset><div class="chip-row"><button type="button" class="chip lo-main" data-lomark>Mark as do not contact</button>${x.kind === 'property' ? fresh() : ''}</div>`;
        if (a.ask === 'person' && x.kind === 'client' && !o.length) return `<p class="small lo-q">Nobody here fits now.${(x.fields || {}).dnc ? ' The do-not-contact mark waits here until somebody does.' : ''}</p>`;
        if (a.ask === 'person') return `<p class="small lo-q">Who is it?</p><div class="chip-row">${o.map(p => b({ person: p.id }, name(p.label || 'Name not known') + mayMark(x, p.dnc, p.on))).join('')}${x.kind === 'property' ? fresh() : ''}</div>`;
        if (a.ask === 'other') return `<div class="chip-row">${b({ other: 'add' }, 'Add them to your lead')}${b({ other: 'skip' }, 'Keep just yours')}</div>`;
        return ''; };
      function wait() { $('#loWait').innerHTML = D.checks.length ? `<section class="card tight"><h2>To check <span class="small">${D.waiting}</span></h2><ul class="needs lo-list">${D.checks.map(x => { const f = x.fields || {}, asks = x.asks || [], seen = asks.some(a => ['seen', 'visit'].includes(a.ask));
        if (x.kind === 'mark') { const w = x.person || {}, t = `<strong translate="no">${esc(w.label || 'Name not known')}</strong>`; return `<li data-lo="${esc(x.id)}"><div class="what">${okId(w.id) ? plink('people/' + w.id, t) : t}<span class="small">${esc(x.reason)}</span><span class="small">LockedOn, ${esc(day(x.said_at))}</span>${asks.map(a => askHTML(x, a)).join('')}</div></li>`; }
        return `<li data-lo="${esc(x.id)}"><div class="what"><strong translate="no">${esc(H.tileAddr(f.address) || f.name || 'No address')}</strong><span class="small">${esc(x.reason)}</span><span class="small" translate="no">${[f.address && f.name, f.email, f.phone].concat((f.more || {}).email, (f.more || {}).phone, x.status && `"${x.status}"`).filter(Boolean).map(esc).join(' · ')}</span><span class="small">LockedOn, ${esc(day(x.said_at))}${x.lead_id ? ' · ' + plink('leads/' + x.lead_id, 'Your lead') : ''}</span>${saysHTML(x)}
          ${asks.map(a => askHTML(x, a)).join('')}<div class="chip-row">${seen ? b({ seen: true }, 'Seen, nothing to change', true) : ''}${b({ out: true }, 'Leave it out')}</div></div></li>`; }).join('')}</ul></section>` : ''; }
      async function settle(btn, id, body) { const r = await call(btn, 'agent_lockedon_settle', { p_id: id, p: body }); if (!r) return; const d = await read(); if (!ok()) return; if (d) { D = d; wait(); runs(); }
        // whoever his answer marked, or closed until he says, by name: never without a word
        const on = r.marked || [], ask = r.asking || [], told = (on.length ? ` Marked do not contact: ${people(on)}.` : '') + (ask.length ? ` Emails and calls to ${ask.join(' and ')} are off until you say in To check if it is them. Letters stop only in the marked name.` : '');
        toast(((body.same === true ? on.length ? '' : 'Marked do not contact.' : body.same === false ? 'Saved. What the mark had closed is open again.' : r.is === 'new' ? 'Brought in as a lead.' : r.is === 'out' ? 'Left out.' : r.is === 'check' ? 'Saved. One more question.' : 'Done.') + (r.why && ['new', 'here'].includes(r.is) ? ` ${r.why}.` : '') + told).trim()); }
      $('#loWait').addEventListener('click', e => { const li = e.target.closest('[data-lo]'), a = e.target.closest('[data-loa]'), g = e.target.closest('[data-loadgo]'), m = e.target.closest('[data-lomark]'); if (!li) return;
        if (m) { const ids = $$('[data-lowho]:checked', li).map(i => i.value); return ids.length ? settle(m, li.dataset.lo, { mark: ids }) : atBtn(m, 'Tick who it is first.', 'err'); }
        if (a) { const p = JSON.parse(a.dataset.loa), x = D.checks.find(c => c.id === li.dataset.lo) || {};
          // a do-not-contact mark that came with only a name has nothing to be kept by: he is told before the tap that takes it away
          if (x.alone && (p.out || p.seen || p.person === 'none' || p.other === 'skip')) { if (!confirm(`${(x.fields || {}).name || 'This person'} is marked do not contact, with only their name to go by, so there is nothing to keep the mark by. If you go on, the mark goes too.`)) return; p.gone = true; }
          settle(a, li.dataset.lo, p); } else if (g) { const v = $('[data-load]', li).value.trim(); if (!v) return atBtn(g, 'Type the address first.', 'err'); settle(g, li.dataset.lo, { address: v }); } });

      // the imports so far
      function runs() { const li = r => `<li><div class="what"><strong>${n_(r.rows, 'row')}</strong><span class="small">${esc(day(r.at))} · ${n_(r.made, 'new lead')}</span></div><button type="button" class="btn ghost" data-loundo="${esc(r.run)}">Undo</button></li>`, top = D.runs.slice(0, 5), old = D.runs.slice(5);
        $('#loRuns').innerHTML = D.runs.length ? `<section class="card tight"><h2>Brought in</h2><ul class="needs">${top.map(li).join('')}</ul>${old.length ? `<details class="lo-old"><summary>Earlier ones <span class="small">${old.length}</span></summary><ul class="needs">${old.map(li).join('')}</ul></details>` : ''}<p class="small">Undo works while nothing has been added to what an import made, or changed on what it filled. When a later import has the same homes or people in it, undo that one first. An import that answered something waiting in To check stays. So does every do-not-contact mark.</p></section>` : ''; }
      $('#loRuns').addEventListener('click', async e => { const u = e.target.closest('[data-loundo]'); if (!u) return; if (!confirm('Take this import back out? The leads, people and places it made go, and the blanks it filled, and nothing else.')) return;
        const r = await call(u, 'agent_lockedon_undo', { p_run: u.dataset.loundo }, 'Undoing...', 'nothing was taken out'); if (!r) return; toast(`Undone. ${n_(r.leads, 'lead')} taken back out.`); const d = await read(); if (ok() && d) { D = d; wait(); runs(); } });

      // the file: its columns, its status words, then the check list
      let F = null; const box = $('#loFile');
      const pick = msg => { F = null; box.innerHTML = `<h2>Bring in a file</h2><p class="small">Add the file you exported from LockedOn, saved as a CSV. If it is an Excel file, open it, choose Save As, then CSV. Nothing is saved until you have seen the check list.</p>
        <label class="btn primary file-btn">Choose the file<input type="file" accept=".csv,text/csv,text/plain" data-nodirty id="loPick"></label>${msg ? `<p class="btn-note" data-kind="err" role="alert">${esc(msg)}</p>` : ''}`; };
      // F.read: every column that is read, from the ones chosen. A marked second person is a row of their own (_of the one they are on), numbered after all the lines
      const rowsNow = () => { F.read = P.reads(F.head, F.cols); let n = F.rows.length; return F.rows.flatMap((r, i) => P.rowsOf(r, F.read, i + 1).map((o, k) => k ? Object.assign(o, { n: ++n }) : o)); }, lineOf = r => (r._of || r).n, partEnd = at => { let i = at, m = 0; while (i < F.all.length && i - at < PART && (F.all[i].dnc ? ++m : m) <= MARKS) i++; return i; }, part = () => F.all.slice(F.at, partEnd(F.at));
      // whose number a plain "ID" is, which only he can say: not used until he does. And a number of a home's that stands beside two
      const idHTML = () => { const i = F.ask, now = i < 0 ? '' : ['client_id', 'id'].find(f => F.cols[f] === i) || '', col = i >= 0 ? i : F.cols.id, two = P.twoHomes(F.rows, F.cols, col), h = n => `"<span translate="no">${esc(F.head[n])}</span>"`, r = i < 0 ? null : F.rows.find(x => x[i]);
        return (i < 0 ? '' : `<label class="f lo-idis" id="loIdIs"><span>Under ${h(i)}${r ? `, such as <span translate="no">${esc(String(r[i]).slice(0, 40))}</span>` : ''}: is this the person's number, or the property's?</span><select data-nodirty data-loid><option value="">Don't use it</option><option value="client_id"${now === 'client_id' ? ' selected' : ''}>The person's</option><option value="id"${now === 'id' ? ' selected' : ''}>The property's</option></select></label>`)
          + (two ? `<p class="small lo-not" id="loNot">One number under ${h(col)} is beside more than one address. ${i >= 0 && now !== 'id' ? 'That is usual for a person with two homes.' : 'You will be asked about those homes one by one.'}</p>` : ''); };
      const heads = l => `<span translate="no">${esc(l.map(i => F.head[i]).join(', '))}</span>`;
      const marksHTML = () => { const n = F.all.filter(r => r.dnc).length, two = F.all.filter(r => r._two).length; return `<p class="small lo-marks" id="loMarks">${F.cols.dnc == null && !F.read.two.length ? 'No column says who not to contact. If your file has one, choose it under Columns.' : n ? `<strong>${n_(n, 'do-not-contact mark')} in this file.</strong> Anything written there counts, except a plain no.` : two ? '' : 'No do-not-contact marks in this file.'}${two ? ` <strong>${n_(two, 'home has a mark', 'homes have a mark')} for a second person</strong> the file says nothing else of. The check list says which.` : ''}</p>`; };
      // what is read besides the ones chosen, and what isn't
      const readHTML = () => { const t = F.read.two, l = [...new Set(t.flatMap(g => [g.name, g.first, g.last, g.client_id].concat(g.email, g.phone, g.dnc)))].filter(i => i != null).sort((a, b) => a - b); return (l.length ? `<p class="small" id="loTwo">Read for the second person, and only for a do-not-contact mark of theirs: ${heads(l)}.</p>` : '') + `<p class="small" id="loNone">${F.read.none.length ? `Not used: ${heads(F.read.none)}.` : 'Every column is used.'}</p>`; };
      function setup() { const all = F.all = rowsNow().filter(r => r.address || r.name || r.email || r.phone || r.status); if (F.next) F.at = (i => i < 0 ? all.length : i)(all.findIndex(r => lineOf(r) >= F.next));   // (a column chosen again part way can add or take away second people: on from the same line)
        const before = Object.assign({}, D.words, F.chose); const lines = all.filter(r => !r._of); F.words = P.words(lines, before);
        const eg = i => { const r = F.rows.find(x => x[i]); return r ? String(r[i]).slice(0, 40) : ''; }, able = 'address' in F.cols || 'street' in F.cols;
        box.innerHTML = `<h2>${esc(F.name)} <span class="small">${n_(lines.length, 'row')}</span></h2><details class="lo-cols"${able && 'status' in F.cols ? '' : ' open'}><summary>Columns <span class="small">Check each is the right one</span></summary>
          <div class="lo-fields">${P.FIELDS.map(([k, t]) => `<label class="f">${esc(t)}<select data-nodirty data-loc="${k}"><option value="">Not in the file</option>${F.head.map((h, i) => k === 'client_id' && P.idOf(P.headKey(h)) === 'id' ? '' : `<option value="${i}"${F.cols[k] === i ? ' selected' : ''}>${esc(h || 'Column ' + (i + 1))}</option>`).join('')}</select><span class="small" translate="no">${k in F.cols ? esc(eg(F.cols[k])) : ''}</span>${(l => l.length ? `<span class="small" data-loalso="${k}">Also read for this: ${heads(l)}</span>` : '')(k === 'dnc' ? F.read.also : F.read.more[k] || [])}</label>`).join('')}</div><p class="small">The first email and phone filled in go on the person. Any others are only checked against do-not-contact marks.</p>${readHTML()}</details>${idHTML()}${marksHTML()}
          <h3>What each status means</h3><p class="small">These are the words in your file. Choose what each one is here. Any you leave are put to you one by one.</p>
          <ul class="needs lo-words">${F.words.map((w, i) => `<li><div class="what"><strong translate="no">${esc(w.word || 'No status')}</strong><span class="small">${n_(w.n, 'row')}</span></div>${w.stage === 'never' ? '<span class="small">Always left out</span>' : `<select data-nodirty data-low="${i}" aria-label="What ${esc(w.word || 'no status')} means"><option value="">Ask me</option>${P.KINDS.concat([['out', 'Leave out']]).map(([k, t]) => `<option value="${k}"${w.stage === k ? ' selected' : ''}>${t}</option>`).join('')}</select>`}</li>`).join('')}</ul>
          ${able ? '' : '<p class="small lo-need">Choose which column has the address.</p>'}<div class="toolbar"><button type="button" class="btn primary" id="loCheck"${able && F.all.length ? '' : ' disabled'}>Show the check list</button><button type="button" class="btn link" data-loother>Choose another file</button></div>`; }
      // (names: the marks earlier parts of this file gave with only a name, that nobody here had. Whoever has come in since is asked about)
      const body = () => Object.assign({ rows: part().map(P.sent), words: Object.fromEntries(F.words.filter(w => w.stage && w.stage !== 'never').map(w => [w.key, w.stage])), said_at: F.said }, F.names.length ? { marks: F.names } : {});
      // the marks in these rows, and what becomes of each
      const markSay = { carried: 'carried onto the person here', waits: 'waiting with their row in To check', asks: 'waiting in To check, to say who it is', kept: 'not in the portal, kept for if they are ever brought in', none: 'nobody here has that name, and no email or number was read for them, so the mark can\'t be kept', nobody: 'the row names nobody, so the mark can\'t be kept' };
      const saysOf = (r, x) => markSay[r.dnc === 'none' && !x.name ? 'nobody' : r.dnc];
      const markLine = (R, by) => { const m = Object.assign({}, R.marks); if (!R.marks) return ''; m.nobody = R.rows.filter(r => r.dnc === 'none' && !(by.get(r.n) || {}).name).length; m.none -= m.nobody; const p = Object.keys(markSay).filter(k => m[k]).map(k => `${m[k]} ${markSay[k]}`); return `<p class="small lo-marks" id="loMarks">${m.found ? `<strong>${n_(m.found, 'do-not-contact mark')} found.</strong> ${p.join('; ')}.` : 'No do-not-contact marks found.'}</p>`; };
      // by name, right above the button: whose mark goes nowhere. And one from an earlier part whose person this part may have brought in
      const named = l => [...new Set(l.filter(Boolean))].map(n => `<span translate="no">${esc(n)}</span>`).join(', ');
      const lostHTML = (R, by) => { const lost = R.rows.filter(r => r.dnc === 'none').map(r => by.get(r.n) || {}), none = lost.filter(x => x.name && !x._had).map(x => x.name), late = (R.earlier || []).filter(x => x.dnc && x.dnc !== 'none').map(x => x.name), at = x => H.tileAddr((x._of || x).address) || 'Row ' + (x._of || x).n;
        const bare = lost.filter(x => !x.name && !x._had).map(at), had = lost.filter(x => x._had), two = part().filter(x => x._two), p = t => `<p class="small">${t}</p>`;
        const l = [none.length && p(`<strong>Marked do not contact, with only a name:</strong> ${named(none)}. Nobody here has that name, so the portal can't keep the mark. Letters stop where the file gives a full name, but if they come in later, mark them yourself.`),
          bare.length && p(`<strong>Marked do not contact, with nobody named:</strong> ${named(bare)}. The portal can't keep the mark. If you know who it is, mark them yourself.`),
          two.length && p(`<strong>The second person there is marked do not contact</strong> (${named(two.flatMap(x => x._two))}), and the file says nothing else of them: ${named(two.map(at))}. The mark is not put on the first person. If you know who it is, mark them yourself.`),
          had.length && p(`<strong>Marked do not contact, with something in the file that can't be read as an email or a number:</strong> ${had.map(x => `${named([x.name || at(x)])}, under ${named(x._had)}`).join('; ')}. As it is, the portal can't keep the mark. Choose the right column under Columns, or mend it in the file, then look again.`)].filter(Boolean).join('');
        return `${late.length ? `<p class="small lo-late" id="loLate">Marked do not contact in an earlier part, with only a name: ${named(late)}. Somebody of that name is here now, so To check will ask if it is them.</p>` : ''}${l ? `<div class="card note tight lo-lost" id="loLost">${l}</div>` : ''}`; };
      // one row of the check list. A second person's says whose home it is, and whom the mark goes on when that is more than one
      const rowHTML = (r, x) => { const two = x._of, t = two ? x.name || x.email || x.phone || 'Name not known' : H.tileAddr(x.address) || x.name || 'Row ' + r.n, mk = r.marked || [], as = r.asking || [];
        return `<li><div class="what"><strong translate="no">${esc(t)}</strong><span class="small"${two ? '' : ' translate="no"'}>${two ? `The second person at <span translate="no">${esc(H.tileAddr(two.address) || 'row ' + two.n)}</span>, read only for the mark` : esc([x.address && x.name, x.status && `"${x.status}"`].filter(Boolean).join(' · '))}</span>${r.why && !(two && r.is === 'out') ? `<span class="small">${esc(r.why)}</span>` : ''}${x.dnc ? `<span class="small lo-dnc">Do not contact${r.dnc ? ': ' + saysOf(r, x) : ''}</span>` : ''}${mk.length ? `<span class="small lo-dnc" data-lomarked>It goes on <span translate="no">${esc(people(mk))}</span>.</span>` : ''}${as.length ? `<span class="small lo-dnc" data-loasking><span translate="no">${esc(people(as))}</span> has the same email or number under another name. Emails and calls to them are off until you say in To check if it is them. Letters stop only in the marked name.</span>` : ''}</div></li>`; };
      function check(R) { F.R = R; const by = new Map(part().map(r => [r.n, r])), more = partEnd(F.at) < F.all.length; let parts = 0, now = 1; for (let i = 0; i < F.all.length; i = partEnd(i)) { parts++; if (i < F.at) now++; }
        box.innerHTML = `<h2>Check list${parts > 1 ? ` <span class="small">Part ${now} of ${parts}, up to ${PART} rows at a time</span>` : ''}</h2><p class="small">Nothing is saved yet.</p>${markLine(R, by)}
          ${['new', 'check', 'here', 'out'].map(k => { const l = R.rows.filter(r => r.is === k), say = { new: 'become leads', check: 'one by one, after', here: 'only blanks are filled', out: 'no lead is made' }[k];
            return `<details class="lo-grp" data-log="${k}"${k === 'new' && l.length && l.length <= 12 ? ' open' : ''}><summary>${ISWORD[k]} <strong>${R.counts[k]}</strong> <span class="small">${say}</span></summary>${l.length ? `<ul class="needs">${l.map(r => rowHTML(r, by.get(r.n) || {})).join('')}</ul>` : ''}</details>`; }).join('')}
          ${lostHTML(R, by)}<div class="toolbar"><button type="button" class="btn primary" id="loIn"${R.counts.new + R.counts.check + R.counts.here + R.counts.out ? '' : ' disabled'}>Bring them in</button><button type="button" class="btn link" data-loback>Change the columns or words</button></div>`;
        box.dataset.more = more ? '1' : ''; box.scrollIntoView({ block: 'start' }); }
      async function look(btn) { const R = await call(btn, 'agent_lockedon_check', { p: body() }, 'Looking at each row...'); if (R && ok() && F) check(R); }
      pick(); wait(); runs(); H.top();
      box.addEventListener('change', async e => { const i = e.target;
        if (i.id === 'loPick') { const f = i.files[0]; if (!f) return; if (f.size > 8e6) return pick('That file is too big to be a list of properties.');
          const raw = new Uint8Array(await f.arrayBuffer()); if (!ok()) return; if ((raw[0] === 0x50 && raw[1] === 0x4B) || (raw[0] === 0xD0 && raw[1] === 0xCF)) return pick('That is an Excel file. Open it, choose Save As, then CSV, and add that one.');
          if (P.wide(raw)) return pick('That file is saved as Unicode text (UTF-16), which this can\'t read. Open it in Excel, choose Save As, then CSV UTF-8, and add that one.');
          let t; try { t = new TextDecoder('utf-8', { fatal: true }).decode(raw); } catch (_) { t = new TextDecoder('windows-1252').decode(raw); }
          const c = P.csv(t); if (c.open) return pick(`That file is broken: a quotation mark on line ${c.open} is never closed, so its rows can't be told apart. Export it from LockedOn again, or mend that line, and add it again. Nothing was read from it.`); if (c.head.length < 2 || !c.rows.length) return pick('That file has no rows this can read. It needs a line of headings, then a line for each property.');
          F = { name: f.name, head: c.head, rows: c.rows, cols: P.columns(c.head), ask: P.askId(c.head), chose: {}, at: 0, names: [], said: new Date(Math.min(f.lastModified || Date.now(), Date.now())).toISOString() }; return setup(); }
        if (i.dataset.loc) { if (i.value === '') delete F.cols[i.dataset.loc]; else F.cols[i.dataset.loc] = +i.value; const k = i.dataset.loc; if (k === 'dnc') F.at = F.next = 0;   /* (the marks in the lines before would never be sent: from the top again, where a line already in changes nothing else) */ setup(); $('.lo-cols', box).open = true; const s = $(`[data-loc="${k}"]`, box); if (s) s.focus({ preventScroll: true }); }
        if (i.hasAttribute('data-loid')) { ['id', 'client_id'].forEach(f => { if (F.cols[f] === F.ask) delete F.cols[f]; }); if (i.value) F.cols[i.value] = F.ask; const o = $('.lo-cols', box).open; setup(); $('.lo-cols', box).open = o; $('[data-loid]', box).focus({ preventScroll: true }); }
        if (i.dataset.low) { const w = F.words[+i.dataset.low]; w.stage = i.value; F.chose[w.key] = i.value; } });
      box.addEventListener('click', async e => { const btn = e.target.closest('button'); if (!btn) return;
        if (btn.hasAttribute('data-loother')) return pick();
        if (btn.hasAttribute('data-loback')) return setup();
        if (btn.id === 'loCheck' || btn.id === 'loNext') return look(btn);
        if (btn.id !== 'loIn') return;
        const r = await call(btn, 'agent_lockedon_import', { p: Object.assign(body(), { mark: F.R.mark }) }, 'Bringing them in...', 'none of this part was brought in'); if (!r || !ok()) return;
        const c = r.counts, rows = new Map(part().map(x => [x.n, x.name])); F.names = [...new Set((r.earlier || []).filter(x => x.dnc === 'none').map(x => x.name).concat((r.rows || []).filter(x => x.dnc === 'none').map(x => rows.get(x.n))).filter(Boolean))].slice(-200); F.at = partEnd(F.at); F.next = F.at < F.all.length ? lineOf(F.all[F.at]) : Infinity; const more = F.at < F.all.length; box.innerHTML = `<h2>Brought in</h2><p id="loDone">${n_(c.new, 'new lead')}, ${c.here} already here, ${c.check} to check, ${c.out} left out.</p><div class="toolbar">${more ? `<button type="button" class="btn primary" id="loNext">Check the next ${partEnd(F.at) - F.at}</button>` : plink('leads', 'See them on Leads', 'btn primary')}<button type="button" class="btn link" data-loother>Bring in another file</button></div>`;
        const d = await read(); if (ok() && d) { D = d; wait(); runs(); } });
    }
    // Home's Needs you: one line, however many wait
    async function needs() { try { const { data, error } = await sb.from('lockedon_records').select('id').eq('state', 'check').limit(201); const n = !error && Array.isArray(data) ? data.length : 0;
      return n ? [{ what: `LockedOn: ${n > 200 ? 'over 200' : n} to check`, where: 'LockedOn', sub: 'LockedOn said something the portal can\'t match for certain.', hot: false, go: () => H.portalNav('leads/lockedon') }] : []; } catch (_) { return []; } }

    return { quiet, load, join, groups, whose, itsLead, tag, dot, viewsHTML, veil, safeOn, suburbs, mount, stop, nearBtn, viewNear, viewLockedOn, needs };
  };
})();
