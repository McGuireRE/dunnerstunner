// The dunnerstunner reports page (31 December 2026), under Documents, Area reports: every link to the public report and every QR code, for all of Dunedin and for each suburb,
// and a way to start a report for someone from a suburb. Rules: report-links-core.js. Codes: qr.js, drawn here, so no link goes to an outside service.
// It writes nothing. The suburbs and counts come from the public report's own door (the same answer a visitor's phone gets), so a link listed here always lands on its suburb.
//   const RLU = window.RLINKSUI(H)
//     .card()                       the card at the top of the Area reports tab
//     .page() .suburb(slug) .code(slug, tag) .start(slug)      its four pages
//     .up(path)                     the way up from one of them, or null
(function () {
  window.RLINKSUI = function (H) {
    const X = window.RLINKS, { $, $$, esc } = H, HOME = 'area-reports/links', KICK = '<p class="rl-k">dunnerstunner report</p>';
    const nm = s => `<span translate="no">${esc(s)}</span>`, to = (sl, more) => `${HOME}/${sl}${more || ''}`, ALLOF = { name: 'All of Dunedin', slug: X.ALL, subs: [] };
    let KEPT = null;   // { at, E }: ten minutes, so going from page to page doesn't ask again
    async function read() {
      if (KEPT && Date.now() - KEPT.at < 6e5) return KEPT.E;
      try { const r = await fetch(H.fn, { method: 'POST', headers: { apikey: H.key, 'Content-Type': 'application/json' }, body: '{"action":"open"}' }), j = await r.json(); if (!j || j.ok !== true) return null; const E = X.entries(j); if (!E.length) return null; KEPT = { at: Date.now(), E }; return E; } catch (_) { return null; }
    }
    const name = sl => sl === X.ALL ? ALLOF.name : ((KEPT && X.at(KEPT.E, sl)) || {}).name || '';
    const up = path => { const m = /^area-reports\/links(?:\/([^/]+)(?:\/(.+))?)?$/.exec(path || ''); if (!m) return null; return !m[1] ? ['area-reports', 'Area reports'] : m[2] && m[1] !== X.ALL ? [to(m[1]), name(m[1]) || 'Suburb'] : [HOME, 'dunnerstunner reports']; };
    const card = () => `<div class="qk-ags rl-card">${H.plink(HOME, '<span><strong>dunnerstunner reports</strong><span class="small">Dunedin and every suburb: links and QR codes</span></span>', 'qk-ag')}</div>`;
    const flag = '<span class="agent-flag af-plain">Only you see this</span>', noLoad = '<div class="card warnc tight"><p class="small" style="margin:0">The suburbs didn\'t load. Check you have signal, then open this page again.</p></div>';
    const open = () => { const seq = H.seq(); H.header('dunnerstunner reports', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>'; return () => seq === H.seq(); };
    const draw = html => { H.main().innerHTML = `<div class="view-pad rl" data-nodirty>${flag}${html}</div>`; H.top(); };

    // the four sections, the same for Dunedin and for a suburb. Only one is open to begin with
    const folds = (e, first) => `<div class="pfolds">${X.GROUPS.map(g => `<details class="pfold" data-rlg="${g.key}"${g.key === first ? ' open' : ''}><summary><span class="pfold-t">${g.name}</span><small class="pfold-f">${g.links.length}</small></summary><div class="pfold-b"><p class="small" style="margin:8px 0 4px">${g.note}</p>
      ${g.links.map(([t, tag]) => `<div class="qk-row">${g.qr ? H.plink(to(e.slug, '/qr/' + tag), window.QR.svg(X.url(tag, e.slug), { label: t + ' QR code, make it big' }), 'rl-q') : ''}<span>${t}</span><button class="btn ghost" type="button" data-rlcopy="${esc(X.url(tag, e.slug))}" aria-label="Copy the ${esc(t)} link">Copy</button></div>`).join('')}</div></details>`).join('')}</div>`;
    const wire = () => $$('[data-rlcopy]').forEach(b => b.addEventListener('click', async () => { const was = b.dataset.was || (b.dataset.was = b.textContent), row = b.closest('.qk-row') || b.closest('.toolbar'); let ok = true; try { await navigator.clipboard.writeText(b.dataset.rlcopy); } catch (_) { ok = false; }
      clearTimeout(b.rlT); b.textContent = ok ? 'Copied' : was; const old = row.nextElementSibling; if (old && old.matches('.rl-hold')) old.remove();
      if (!ok) row.insertAdjacentHTML('afterend', `<p class="small rl-url rl-hold" role="status">Couldn't copy. Press and hold: ${esc(b.dataset.rlcopy)}</p>`); else b.rlT = setTimeout(() => { b.textContent = was; }, 1800); }));

    async function page() {
      const here = open(), E = await read(); if (!here()) return;
      const row = e => `<li>${H.plink(to(e.slug), `<span><strong translate="no">${esc(e.name)}</strong><span class="small">${e.subs.length > 1 ? nm(X.andList(e.subs)) + ' · ' : ''}${X.sales(e.n)}</span></span>`, 'qk-ag')}</li>`;
      draw(`<h1>dunnerstunner reports</h1><section class="card tight"><div class="p-head"><h2>All of Dunedin</h2><a class="btn ghost" href="${esc(X.url('email'))}" target="_blank" rel="noopener">Open</a></div>${folds(ALLOF, 'email')}</section>
        <h2>Suburbs</h2>${E ? `<input type="search" id="rlFind" maxlength="60" autocomplete="off" placeholder="Find a suburb" aria-label="Find a suburb" data-nodirty><p class="small" style="margin:8px 0 0">Homes sold in the past year.</p><ul class="qk-ags" id="rlSubs" aria-live="polite"></ul>` : noLoad}`);
      wire(); if (!E) return; const list = () => { const L = X.find(E, $('#rlFind').value); $('#rlSubs').innerHTML = L.length ? L.map(row).join('') : '<li class="small">No suburb by that name with a sale in the past year.</li>'; }; $('#rlFind').addEventListener('input', list); list();
    }
    // a suburb's own page and those under it: the entry, or the page said to be missing. An address that says a suburb inside an area shows the area
    async function entry(sl, all) { const here = open(); if (all && sl === X.ALL) return ALLOF; const E = await read(); if (!here()) return null; const e = E && X.at(E, sl); if (e) return e; if (E) H.missing(); else draw(noLoad); return null; }
    async function suburb(sl) {
      const e = await entry(sl); if (!e) return;
      draw(`${KICK}<h1 translate="no">${esc(e.name)}</h1><p class="small">${e.subs.length > 1 ? nm(X.andList(e.subs)) + '. ' : ''}${X.sales(e.n)}, past year</p>
        <div class="toolbar"><a class="btn ghost" id="rlOpen" href="${esc(X.url('email', e.slug))}" target="_blank" rel="noopener">Open the report</a>${H.plink(to(e.slug, '/new'), 'Start one for someone', 'btn primary')}</div><h2>Links and QR codes</h2>${folds(e, 'print')}`); wire();
    }
    async function code(sl, tag) {
      const t = X.print(tag); if (!t) return H.missing(); const e = await entry(sl, true); if (!e) return; const u = X.url(tag, e.slug);
      draw(`${KICK}<h1 translate="no">${esc(e.name)}</h1><p>${t}</p><div class="rl-big">${window.QR.svg(u, { label: 'QR code' })}</div><p class="small rl-url" id="rlUrl">${esc(u)}</p>
        <div class="toolbar"><button class="btn primary" type="button" id="rlSave">Save picture</button><button class="btn ghost" type="button" data-rlcopy="${esc(u)}">Copy link</button></div><p class="small" id="rlSaid" role="status">Test-scan a printed proof before a big run.</p>`); wire();
      $('#rlSave').addEventListener('click', async () => { try { H.save(await png(u), X.file(e.name, tag), 'image/png'); $('#rlSaid').textContent = 'Saved. Test-scan a printed proof before a big run.'; } catch (_) { $('#rlSaid').textContent = 'The picture didn\'t save. Try again.'; } });
    }
    // the code as a picture for print: whole dots, never blurred, with the white edge a scanner needs
    function png(u) { const q = window.QR.encode(u), edge = 4, n = q.size + edge * 2, s = Math.ceil(1500 / n), c = document.createElement('canvas'), g = c.getContext('2d'); c.width = c.height = n * s; g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height); g.fillStyle = '#000';
      q.modules.forEach((r, y) => r.forEach((on, x) => { if (on) g.fillRect((x + edge) * s, (y + edge) * s, s, s); })); return new Promise((ok, no) => c.toBlob(b => b ? ok(b) : no(new Error('no picture')), 'image/png')); }
    async function start(sl) {
      const e = await entry(sl); if (!e) return;
      draw(`${KICK}<h1>New report</h1><section class="card tight"><label class="f" for="rlWho" style="margin-top:0">Who is it for?</label><input type="text" id="rlWho" maxlength="120" autocomplete="off" placeholder="Part of their name" data-nodirty><ul class="needs" id="rlHits" aria-live="polite"></ul>
        <div class="qk-row rl-sub"><span><span class="small">Suburb</span><strong translate="no">${esc(e.name)}</strong></span>${H.plink(HOME, 'Change', 'btn ghost')}</div></section><p class="small">Next: set up, sales, preview, send.</p>`);
      H.who($('#rlWho'), $('#rlHits'), (b, id) => H.begin(b, id, e.subs));
    }
    return { card, page, suburb, code, start, up };
  };
})();
