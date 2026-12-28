// One search bar for the whole portal (114; onboarding/SEARCH-PLAN.md; Tim, 28 December 2026: "Build it, all as recommended"). The bar at the top of
// Home, and the same one behind the magnifier beside his picture on every other page. The database's agent_search finds; the rules with no page in
// them are in search-core.js (window.SEARCH); this draws it. What he types is only ever in this page's memory: never in the address, the history or
// anything stored, and gone when he signs out. Nothing here is ever on a page somebody else is looking at.
//   const SR = window.SEARCHUI(H)
//     .barHTML()                 Home's bar and the place its results go
//     .home(rest)                wires them. rest: what the results stand in place of
//     .button(host, before)      the magnifier; .sync(on) shows it or not, called whenever the header is
//     .forget()                  the words and what was found, gone
// H: { $, $$, ask(name, args) -> { data, error }, off(), at(), nav(path), over(o), kept() -> [], how(channel), day(iso), stage(key), netErr(e), quiet(), link(path, html, cls), openPerson(list, id, name), openSales(q), openLetters(q) }
(function () {
  'use strict';
  window.SEARCHUI = function (H) {
    const S = window.SEARCH, { $, $$ } = H, esc = S.esc;
    const MAG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><circle cx="10" cy="10" r="7"/><path d="m15.5 15.5 6 6"/></svg>';
    const HOUSE = [['#f3b78c', '#fff8ec', '#c23a25'], ['#39707a', '#e9d9c0', '#2b2a28'], ['#e9dcc6', '#fff8ec', '#39707a']].map(([bg, c, r]) => `<svg viewBox="0 0 60 60" aria-hidden="true"><path fill="${bg}" d="M0 0h60v60H0z"/><g transform="translate(10 6)"><path d="M0 22h40v30H0z" fill="${c}"/><path d="M-4 23 20 2l24 21z" fill="${r}"/><path d="M16 34h9v18h-9z" fill="${r}"/><path d="M4 29h8v8H4zM29 29h8v8h-8z" fill="#ffe3a8"/></g></svg>`);
    const blank = () => ({ q: '', chip: 'all', res: null, of: '', state: '', err: '', open: new Set(), shown: false, all: false, wait: [], y: 0, typed: 0, asked: 0, seq: 0, key: '' });
    let HOME = blank(), COVER = blank(); const LIVE = new Set();
    const initials = n => { const w = String(n || '').replace(/[^\p{L}\p{N}\s]/gu, ' ').trim().split(/\s+/).filter(Boolean); return ((w[0] || '?')[0] + (w.length > 1 ? w[w.length - 1][0] : '')).toUpperCase(); };
    const hue = id => HOUSE[[...String(id)].reduce((a, c) => a + c.charCodeAt(0), 0) % HOUSE.length];

    const boxHTML = (id, q) => `<div class="find"><label class="sr" for="${id}">Search everything</label><input type="search" id="${id}" data-nodirty autocomplete="off" autocapitalize="none" spellcheck="false" enterkeyhint="search" maxlength="${S.MAX}" placeholder="${window.innerWidth >= 900 ? 'Search people, properties, lawyers, or any word in your notes' : 'Search names, places or any word'}" value="${esc(q)}">${MAG}<button type="button" class="x" data-srx aria-label="Clear the search"${q ? '' : ' hidden'}>&times;</button></div>
      <p class="sr" role="status" data-srsay></p><div data-srband></div><div class="res" data-srres translate="no" hidden></div>`;

    // ── what was found ──
    const lineHTML = (l, q) => { const d = S.when(l, H.day), name = S.label(l, H.how); return H.link(l.to, `<small>${S.mark(name, q)}${d ? ' · ' + esc(d) : ''}</small><span>${S.mark(S.said(l), q)}</span>`, 'ln'); };
    function cardHTML(x, st) {
      const q = st.of, id = x.k + x.id, one = !!(st.res && st.res.only), open = st.open.has(id), hid = one ? x.lines.filter(l => l.private) : [], L = one ? x.lines.filter(l => !l.private) : x.lines, show = open ? L : L.slice(0, 3), more = Math.max(0, x.n - hid.length - show.length);
      const who = x.k === 'o' ? '' : H.link(x.to, `<span class="pt">${x.k === 'h' ? hue(x.id) : esc(initials(x.name))}</span><span><b>${S.mark(x.name, q)}</b><small>${S.mark([x.sub, x.k === 'h' ? H.stage(x.stage) : ''].filter(Boolean).join(' · '), q)}</small></span>`, 'who');
      return `<div class="hit" data-srhit="${esc(id)}">${who}${show.map(l => lineHTML(l, q)).join('')}${hid.length && !st.shown ? `<button type="button" class="ln" data-srshow><b>${hid.length} private note${hid.length === 1 ? '' : 's'}</b><small>Tap to show ${hid.length === 1 ? 'it' : 'them'}, when nobody is looking</small></button>` : hid.map(l => lineHTML(l, q)).join('')}${!more ? '' : open ? `<p class="ln small">${more} more ${more === 1 ? 'isn\'t' : 'aren\'t'} shown. Add a word to narrow it.</p>` : `<button type="button" class="ln more" data-srmore="${esc(id)}">and ${more} more</button>`}</div>`;
    }
    const lawHTML = (x, q) => `<div class="hit">${H.link(x.list === 'agents' ? 'directory/agents' : 'directory', `<span class="pt">${esc(initials(x.name))}</span><span><b>${S.mark(x.name, q)}</b><small>${S.mark([x.list === 'agents' ? 'Agent' : 'Lawyer', x.sub].filter(Boolean).join(' · '), q)}</small></span>`, 'who').replace('<a ', `<a data-srlaw="${esc(x.list + ':' + x.id)}" `)}</div>`;
    const groupHTML = (g, st) => `<section>${st.res.only ? '' : `<h3>${g.name}<small>${g.n.toLocaleString('en-NZ')}</small></h3>`}${g.rows.map(x => g.k === 'l' ? lawHTML(x, st.of) : cardHTML(x, st)).join('')}${g.n > g.rows.length ? `<p class="small">The first ${g.rows.length} show. Add a word to narrow it.</p>` : ''}</section>`;
    const waitHTML = st => !st.wait.length ? '' : `<section data-srwait><h3>Waiting on this phone<small>${st.wait.length}</small></h3>${st.wait.map(w => `<div class="hit">${H.link(w.to, `<small>${w.k === 'diary' ? 'Diary note' : 'Quick capture'}, not sent yet · ${esc(H.day(w.at))}${w.names.length ? ' · ' + S.mark(w.names.join(', '), st.q) : ''}</small><span>${S.mark(S.snip(w.t, st.q), st.q)}</span>`, 'ln')}</div>`).join('')}</section>`;
    const box = (b, t, more) => `<div class="off"><p><b>${b}</b></p><p>${t}</p>${more || ''}</div>`, again = '<button type="button" class="btn ghost" data-sragain>Try again</button>';
    function resHTML(st) {
      if (st.state === 'off') return box('Searching needs signal.', 'The full lists aren\'t kept on this phone, in case it\'s lost. Your words stay in the bar, and it searches by itself when signal is back.', H.off() ? '' : again) + (waitHTML(st) || '<p class="small">Nothing waiting on this phone has those words.</p>');
      if (st.state === 'err') return box('That search didn\'t work.', esc(st.err) || 'Your words are still in the bar.', again) + waitHTML(st);
      if (!st.res) return '<p class="small" data-srbusy>Searching...</p>' + waitHTML(st);
      const G = S.groups(st.res), al = S.also(st.res), chips = G.length > 1; if (st.chip !== 'all' && !(chips && G.some(g => g.k === st.chip))) st.chip = 'all';
      if (!G.length && !al.length) return waitHTML(st) || box(`Nothing found for &ldquo;${esc(st.of)}&rdquo;.`, 'Try fewer words, or just the start of a name.');
      const L = G.filter(g => st.chip === 'all' || g.k === st.chip), alH = al.length && st.chip === 'all' ? `<section><h3>Also in</h3>${al.map(([k, t, n]) => H.link(k === 'sales' ? 'appraisals/sales' : 'prospecting/outreach', `<span>${t}</span><b>${n.toLocaleString('en-NZ')}</b>`, 'also').replace('<a ', `<a data-sralso="${k}" `)).join('')}</section>` : '';
      const first = L.length ? groupHTML(L[0], st) : '', rest = L.slice(1).map(g => groupHTML(g, st)).join('') + alH;
      return `${chips ? `<div class="chip-row ld-tabs sr-chips" role="group" aria-label="Show">${[['all', 'All']].concat(G.map(g => [g.k, g.name])).map(([k, t]) => `<button type="button" class="chip" data-srchip="${k}" aria-pressed="${st.chip === k}">${t}</button>`).join('')}</div>` : ''}${waitHTML(st)}${first && rest ? `<div class="two"><div>${first}</div><div>${rest}</div></div>` : `<div>${first}${rest}</div>`}`;
    }

    // ── one bar. o: { only: { person | home } or null, onShow(on), go(path, prep): how a result is opened }
    function mount(host, st, o) {
      const i = $('input[type="search"]', host), x = $('[data-srx]', host), out = $('[data-srres]', host), band = $('[data-srband]', host), says = $('[data-srsay]', host); let t = 0;
      const live = { host, st, look: () => look(true) }; LIVE.forEach(l => { if (l.st === st) LIVE.delete(l); }); LIVE.add(live);
      const mine = () => LIVE.has(live) && host.isConnected, on = () => S.enough(st.q);
      const bandDraw = () => { if (!o.only) return; const n = o.only.person ? 'person' : 'home'; band.innerHTML = `<div class="only"><span>Searching <b>${st.all ? 'everything' : 'only this ' + n}</b></span><button type="button" class="btn" data-srall>${st.all ? 'Only this ' + n : 'Search everything'}</button></div>`; };
      function draw(tell) { x.hidden = !i.value; out.hidden = !on(); if (o.onShow) o.onShow(on()); const h = on() ? resHTML(st) : ''; if (out._h !== h) { out._h = h; out.innerHTML = h; }
        if (!on()) says.textContent = ''; else if (tell) says.textContent = st.state === 'off' ? 'Searching needs signal.' : st.state === 'err' ? 'That search didn\'t work.' : S.say(st.res) + (st.wait.length ? ` ${st.wait.length} waiting on this phone.` : ''); }
      async function look(quiet) {
        clearTimeout(t); const me = ++st.seq, q = st.q, only = o.only && !st.all ? o.only : null; if (!on()) { st.res = null; st.shown = false; st.state = ''; st.wait = []; return draw(); }
        const here = () => me === st.seq && mine(); st.asked = Date.now(); if (!quiet && !st.res) { st.state = ''; draw(); } out.setAttribute('aria-busy', 'true');
        const ids = only ? { id: only.person || only.home } : null; let w = []; try { w = S.waiting(await H.kept(), q, ids); } catch (_) { } if (!here()) return; st.wait = w;
        let r; if (H.off()) r = { off: true }; else { try { r = await H.ask('agent_search', { p_q: q, p_opts: only || {} }); } catch (e) { r = { error: e }; } }
        if (!here()) return;   // he has typed on, or left: an older answer never lands over a newer one
        out.removeAttribute('aria-busy');
        if (r.off || (r.error && (H.off() || H.netErr(r.error)))) { st.state = 'off'; st.res = null; } else if (r.error || !r.data) { st.state = 'err'; st.res = null; st.err = String((r.error && r.error.message) || ''); }
        else { if (st.of !== q) { st.open = new Set(); st.shown = false; } st.state = 'ok'; st.res = r.data; st.of = q; st.err = ''; }
        draw(true);
      }
      i.addEventListener('input', () => { st.q = i.value.trim().slice(0, S.MAX); st.typed = Date.now(); clearTimeout(t); st.seq++; x.hidden = !i.value; if (!on()) return look(); if (!st.res && st.state !== 'off') st.state = ''; draw(); t = setTimeout(look, S.WAIT); });
      const clear = () => { i.value = ''; st.q = ''; st.y = 0; st.chip = 'all'; look(); i.focus(); };
      i.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); if (on()) look(); i.blur(); } else if (e.key === 'Escape' && !o.cover && i.value) { e.preventDefault(); clear(); } });
      host.onclick = e => {
        const b = e.target.closest('button, a'); if (!b || !host.contains(b)) return; const d = b.dataset;
        if ('srx' in d) return clear(); if ('sragain' in d) { st.state = ''; st.res = null; draw(); return look(); }
        if ('srall' in d) { st.all = !st.all; st.res = null; st.chip = 'all'; st.shown = false; bandDraw(); look(); return i.focus({ preventScroll: true }); }
        const keep = f => { const y = b.getBoundingClientRect().top, at = [...out.querySelectorAll('button, a')].indexOf(b); f(); draw(); const n = out.querySelectorAll('button, a')[at]; if (n) { n.focus({ preventScroll: true }); (o.cover ? host.closest('.bd-over') : window).scrollBy(0, n.getBoundingClientRect().top - y); } };   // what he tapped stays under his finger
        if (d.srchip) return keep(() => { st.chip = d.srchip; }); if (d.srmore) return keep(() => { st.open.add(d.srmore); }); if ('srshow' in d) return keep(() => { st.shown = true; });
        if (d.plink == null || e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;   // a new tab opens the address itself
        e.preventDefault(); st.typed = 0; st.y = window.scrollY; const [list, id] = String(d.srlaw || '').split(':'), law = id && ((st.res.people || {}).rows || []).find(p => p.id === id), q = st.of;
        o.go(d.plink, () => { if (law) H.openPerson(list, id, law.name); else if (d.sralso === 'sales') H.openSales(q); else if (d.sralso === 'letters') H.openLetters(q); });
      };
      bandDraw(); draw(); if (on()) look(true); return { i };
    }
    // signal back: whatever says it needs signal looks again by itself. A failed look that wasn't for want of signal waits for Try again
    const retry = now => LIVE.forEach(async l => { if (!l.host.isConnected) return LIVE.delete(l);
      if (l.st.wait.length && l.st.state === 'ok') { let w = null; try { w = await H.kept(); } catch (_) { } if (w && S.waiting(w, l.st.q).length < l.st.wait.length) return l.look(); }   // one that was waiting has gone: it is among what is found now
      if (l.st.state === 'off' && !H.off() && (now === true || Date.now() - l.st.asked > 10000)) l.look(); });
    window.addEventListener('online', () => setTimeout(() => retry(true), 50)); setInterval(retry, 3000);

    const barHTML = () => `<div class="sr-bar" id="srHome">${boxHTML('srQ', HOME.q)}</div>`;
    function home(rest) {
      const host = $('#srHome'); if (!host) return; const y = HOME.y, was = Date.now() - HOME.typed < 4000; HOME.y = 0;
      const m = mount(host, HOME, { onShow: on => { rest.hidden = on; }, go: (path, prep) => { prep(); H.nav(path); } });
      if (S.enough(HOME.q)) { if (y) requestAnimationFrame(() => window.scrollTo(0, y)); if (was) m.i.focus({ preventScroll: true }); }   // the page drawn again while he was typing (signal came back)
    }
    // the magnifier's search, over the page he is on. His words stay for that person, home or the whole portal until he looks from somewhere else
    function open() {
      if (H.quiet()) return; const only = S.about(H.at()), key = JSON.stringify(only); if (COVER.key !== key) COVER = Object.assign(blank(), { key }); const st = COVER; st.all = false; st.shown = false; st.res = st.res && !!st.res.only === !!only ? st.res : null; let to = null;
      H.over({ id: 'srOver', label: 'Search', html: `<div class="view-pad sr-page"><div class="bd-top sr-top"><h2>Search</h2><button type="button" class="btn ghost" data-srdone>Done</button></div><div class="sr-bar">${boxHTML('srQ2', st.q)}</div></div>`,
        mount(host, close) { $('[data-srdone]', host).addEventListener('click', close); mount($('.sr-bar', host), st, { only, cover: true, go: (path, prep) => { to = { path, prep }; close(); } }).i.focus({ preventScroll: true }); },
        shut() { if (to) { to.prep(); H.nav(to.path); } } });
    }
    let BTN = null;
    function button(host, before) { BTN = document.createElement('button'); BTN.type = 'button'; BTN.id = 'hdrFind'; BTN.className = 'hdr-find no-print'; BTN.hidden = true; BTN.setAttribute('aria-label', 'Search'); BTN.innerHTML = MAG; BTN.addEventListener('click', open); host.insertBefore(BTN, before); }
    const sync = on => { if (BTN) BTN.hidden = !on || H.quiet(); };
    const forget = () => { [HOME, COVER].forEach(s => { s.seq++; }); HOME = blank(); COVER = blank(); LIVE.clear(); };
    return { barHTML, home, button, sync, forget };
  };
})();
