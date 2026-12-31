// Share to Portal (Tim, 30 December 2026, "Build now"; drawn first, order of steps his "Yes and yes"): the page the phone's Share button opens.
// The portal's phone helper puts what was shared in IndexedDB 'mre-share' and opens share/<its key>. A link goes on a lead, with his own words, through the
// lead's own save (agent_lead_keep) and, with no signal, the kept captures' queue. Photos go through the one uploader. The rules are in
// sharein-core.js. What was shared stays on this phone until it is filed or he says not to keep it, and Home says so.
//   const SHI = window.SHAREINUI(H)
//     .view(key)        the page
//     .put(p)           one link onto its lead now: { data: { id } } or { error }, as a database call answers
//     .needs()          what waits on this phone, for Home's Needs you
//     .opened(from, at) he has opened a lead, a home or a person: remembered on this phone (which one and when, never a name) to offer first
//     .notesHTML(text)  a lead's notes, each share under the last with its date
(function () {
  window.SHAREINUI = function (H) {
    const S = window.SHAREIN, { $, $$, esc, sb, okId, atBtn } = H, n_ = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`, off = () => H.off();
    const nzDay = t => new Date(t).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), today = () => nzDay(Date.now());

    // ── what was shared, on this phone ──
    let DB = null;
    const db = () => DB || (DB = new Promise((ok, no) => { try { const r = indexedDB.open('mre-share', 1); r.onupgradeneeded = () => { r.result.createObjectStore('shares', { keyPath: 'key' }); r.result.createObjectStore('files', { keyPath: 'key' }); }; r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); } catch (e) { no(e); } }).catch(e => { DB = null; throw e; }));
    async function store(name, mode, fn) { const d = await db(); return new Promise((ok, no) => { const tx = d.transaction(name, mode); let out; const q = fn(tx.objectStore(name)); if (q) q.onsuccess = () => { out = q.result; }; tx.oncomplete = () => ok(out); tx.onerror = tx.onabort = () => no(tx.error); }); }
    const range = key => IDBKeyRange.bound(key + ':', key + ':\uffff');
    const filesOf = async key => (await store('files', 'readonly', s => s.getAll(range(key)))) || [];
    async function drop(key) { if (!key) return; try { await store('files', 'readwrite', s => { s.delete(range(key)); }); await store('shares', 'readwrite', s => { s.delete(key); }); } catch (_) { } }
    // what it is, looked at once: then only the link and any street address in it are left, never the words that came with it
    async function look(key) {
      const r = await store('shares', 'readonly', s => s.get(key)); if (!r || !H.me() || (r.by && r.by !== H.me())) return null; const files = await filesOf(key); if (r.is) return Object.assign(r, { files });   // by: the sign-in that first opened it
      const k = S.kind(r, files), o = { key, at: r.at, by: H.me(), is: k.is, link: k.link || '', left: k.left || 0, over: r.over || 0, streets: k.is === 'link' ? S.streets(r.title, r.text, r.link, k.link) : [] };
      if (k.is !== 'photos') await store('files', 'readwrite', s => { s.delete(range(key)); });
      await store('shares', 'readwrite', s => { s.put(o); }); return Object.assign({ files: k.is === 'photos' ? files : [] }, o);
    }
    async function needs() {
      let L = []; try { L = (await store('shares', 'readonly', s => s.getAll())) || []; } catch (_) { return []; } const out = [];
      for (const r of L.filter(r => !ADDING.has(r.key)).sort((a, b) => a.at < b.at ? -1 : 1)) { const x = await look(r.key).catch(() => null); if (!x) continue; if (x.is === 'none' || (x.is === 'photos' && !x.files.length)) { await drop(r.key); continue; }
        out.push({ what: x.is === 'link' ? 'A link you shared isn\'t on a lead yet' : `${n_(x.files.length, 'photo')} you shared ${x.files.length === 1 ? 'isn\'t' : 'aren\'t'} filed yet`, where: x.is === 'link' ? short(x.link) : '', sub: 'On this phone, ' + H.fmtDT(x.at), hot: true, go: () => H.nav('share/' + r.key) }); }
      return out;
    }

    const count = async () => (await needs()).length + ADDING.size;
    const ADDING = new Map();   // photos on their way to the uploader now: share -> { i, n }, or { held } for ones only this page holds. It carries on when he leaves the page

    // ── the ones he opened last, on this phone: which and when, never a name ──
    const OPK = () => 'mreOpened:' + H.me(), openedAll = () => { try { const L = JSON.parse(localStorage.getItem(OPK()) || '[]'); return Array.isArray(L) ? L : []; } catch (_) { return []; } };
    function opened(from, at) {
      const ids = []; [from, at].forEach(p => { p = String(p || ''); const m = /^leads\/(?!(?:new|lockedon|met)$)([A-Za-z0-9_-]+)$/.exec(p) || /^people\/[A-Za-z0-9_-]+\/goals\/([A-Za-z0-9_-]+)$/.exec(p), q = /^people\/(?!professionals(?:\/|$))([A-Za-z0-9_-]+)(?:\/goals\/|$)/.exec(p), h = /^properties\/([A-Za-z0-9_-]+)(?:\/|$)/.exec(p); if (m) ids.push('l:' + m[1]); if (q) ids.push('c:' + q[1]); if (h) ids.push('p:' + h[1]); });
      if (!ids.length || !H.me()) return; const now = Date.now(), L = [...new Set(ids)].map(k => [k, now]).concat(openedAll().filter(x => !ids.includes(x[0]))).slice(0, 40); try { localStorage.setItem(OPK(), JSON.stringify(L)); } catch (_) { }
    }
    const openedAt = keys => Math.max(0, ...openedAll().filter(x => keys.includes(x[0])).map(x => +x[1] || 0));
    const openedSay = t => { const d = Math.round((Date.parse(today()) - Date.parse(nzDay(t))) / 864e5); return d <= 0 ? 'Opened today' : d === 1 ? 'Opened yesterday' : d < 7 ? 'Opened on ' + new Date(t).toLocaleDateString('en-NZ', { weekday: 'long', timeZone: 'Pacific/Auckland' }) : 'Opened on ' + H.shortDay(t); };

    // ── the leads, with who and where. Held in this page's memory only, so it can still be offered if the signal goes ──
    let LEADS = null, LEADS_ME = '';
    async function leads() {
      if (off()) return LEADS_ME === H.me() ? LEADS : null; const r = await H.ask('agent_leads'); await H.dncLoad(); if (r.error || !Array.isArray(r.data)) return LEADS_ME === H.me() ? LEADS : null; LEADS_ME = H.me();
      return (LEADS = r.data.filter(l => okId(l.id) && l.closed_reason !== 'joined').map(l => { const ps = (l.people || []).filter(x => x.name), p = ps.find(x => x.connect_first) || ps[0] || (l.name ? { contact_id: l.contact_id, name: l.name } : null), place = String(l.address || l.place || '').trim(), names = ps.length ? ps.map(x => x.name) : p ? [p.name] : [];
        return { id: l.id, kind: l.kind, closed: l.status === 'closed', address: String(l.address || '').trim(), pid: okId(l.property_id) ? l.property_id : null, cid: p && okId(p.contact_id) ? p.contact_id : okId(l.contact_id) ? l.contact_id : null, who: p, first: p ? firstOf(p.name) : '', at: l.updated_at || l.created_at || '', due: l.step && l.step.due_at && l.status !== 'closed' ? l.step : null,
          t: p ? p.name : place ? H.tileAddr(place) : 'Owner not known', sub: [l.kind === 'buyer' ? 'Buying' : '', p && place ? H.tileAddr(place) : ''].filter(Boolean).join(' · '), find: names.concat(place).join(' '), keys: ['l:' + l.id].concat(okId(l.property_id) ? ['p:' + l.property_id] : [], ps.map(x => 'c:' + x.contact_id)) }; }));
    }
    const firstOf = n => String(n || '').trim().split(/\s+/)[0] || '', short = l => { const x = String(l).replace(/^https?:\/\/(www\.)?/, '').replace(/[?#].*$/, '').replace(/\/$/, ''), a = x.split('/'); return x.length <= 46 ? x : a.length > 2 && a[0].length + a[a.length - 1].length < 50 ? a[0] + '/.../' + a[a.length - 1] : x.slice(0, 43) + '...'; };
    const byAt = (a, b) => (b.op - a.op) || (a.at < b.at ? 1 : -1);
    // one address and another: the same home, or the same street and number where one doesn't say its suburb
    const sameAs = (x, l) => l.address ? S.sameHome(x.streets, x.link, l.address, H.suburbOf(l.address), H.addrMatch) : '';

    // ── the page's pieces ──
    const page = (id, h, inner) => { H.header(h, '', 0); H.actions(false); H.main().innerHTML = `<div class="view-pad si-page" id="${id}"><span class="agent-flag af-plain">Only you see this</span><h1>${h}</h1>${inner}</div>`; H.top(); };
    const linkHTML = x => `<p class="si-link" translate="no">${esc(short(x.link))}</p>`;
    const pick = (r, on) => `<label class="choice"><input type="radio" name="siWho" value="${esc(r.key || r.id)}" data-nodirty${on ? ' checked' : ''}><span class="mark"></span><span><span class="ct" translate="no">${r.who ? H.dncTag(r.who.contact_id) : ''}${esc(r.t)}</span>${[r.sub ? `<span class="cd" translate="no">${esc(r.sub)}</span>` : '', r.why ? `<span class="cd si-why">${esc(r.why)}</span>` : ''].join('')}</span></label>`;
    const dropBtn = t => `<div class="toolbar si-drop"><button class="btn ghost" type="button" id="siDrop">Don't keep ${t}</button></div>`;
    const wireDrop = (key, gone) => { const b = $('#siDrop'); if (b) b.addEventListener('click', async () => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = 'Tap again to be sure'; return; } await drop(key); if (gone) await gone(); H.clean(); H.nav(''); }); };
    const nothing = (id, h, say, again) => page(id, h, `<p class="lede">${say}</p>${again || ''}<div class="toolbar">${H.plink('', 'Home', 'btn primary')}</div>`);
    // a list to choose from, with a search under it. rows: the ones offered; all: everything the search looks in. It keeps what he chose
    function chooser(host, { rows, all, sel, word, changed }) {
      const F = window.SEARCH, by = new Map(all.concat(rows).map(r => [r.key || r.id, r])); let shown = rows.slice(), q = '';
      host.innerHTML = `<div class="choices" role="radiogroup" aria-labelledby="siWhich" id="siRows"></div><label class="sr" for="siFind">${word}</label><input type="search" id="siFind" autocomplete="off" placeholder="${word}" data-nodirty><p class="small" id="siNone" role="status"></p>`;
      // the one chosen is always in sight, whatever is searched for
      const draw = () => { const now = by.get(sel), hits = q ? all.filter(r => F.has(r.find, q)).sort((a, b) => F.has(b.t, q) - F.has(a.t, q)).slice(0, 8) : [], L = !q ? shown : now && !hits.includes(now) ? hits.concat(now) : hits; $('#siRows').innerHTML = L.map(r => pick(r, (r.key || r.id) === sel)).join(''); $('#siNone').textContent = q && F.enough(q) && !hits.length ? 'Nothing matches.' : ''; };
      host.addEventListener('change', e => { if (e.target.name !== 'siWho') return; sel = e.target.value; const r = by.get(sel); if (q && !shown.includes(r)) shown = [r].concat(shown); changed(r); });
      $('#siFind').addEventListener('input', () => { q = $('#siFind').value.trim(); if (q && !F.enough(q)) return; draw(); });
      draw(); if (sel) changed(by.get(sel));
    }
    const noList = (what, it) => off() ? `<p class="small" id="siNoSig">${what} need signal. ${it} kept on this phone, and they show here when the signal returns.</p>` : `<p class="small" id="siNoSig">${what} didn't load. ${it} kept on this phone.</p><div class="toolbar"><button class="btn ghost" type="button" id="siRetry">Try again</button></div>`;
    const wireRetry = f => { const b = $('#siRetry'); if (b) b.addEventListener('click', f); };
    // a page that couldn't read his records opens again when the signal is back, if he is still on it
    function whenBack(id, again) { const f = () => { if (!$('#' + id)) return window.removeEventListener('online', f); setTimeout(() => { if ($('#' + id) && !off()) { window.removeEventListener('online', f); again(); } }, 600); }; window.addEventListener('online', f); }

    // ── a link ──
    // one link onto its lead as it is now. Changed on another device meanwhile: read again, so nothing of either is lost
    async function put(p) {
      for (let i = 0; i < 4; i++) {
        let r; try { r = await sb.from('leads').select('id,link,notes,closed_reason').eq('id', p.lead).limit(1); } catch (e) { r = { error: e }; } if (r.error) return { error: r.error };
        // no row is the answer to a sign-in that needs its code again, too: only the lead's own function says that it has gone
        const row = (r.data || [])[0]; if (!row) { let g; try { g = await H.rpc('agent_lead_get', { p_id: p.lead }); } catch (e) { g = { error: e }; } return g.error && !/not found/i.test(g.error.message || '') ? { error: g.error } : { error: { message: g.error || !g.data ? 'That lead isn\'t there now. Choose another one.' : 'Busy, try again' } }; }
        if (row.closed_reason === 'joined') return { error: { message: 'That lead has been joined to another one since. Choose the lead again.' } };
        const a = S.add(row, p); if (a.done) return { data: { id: p.lead } };
        let k; try { k = await H.rpc('agent_lead_keep', { p_id: p.lead, p: a.p, p_was: a.was }); } catch (e) { k = { error: e }; } if (k.error) return { error: k.error };
        if ((k.data || {}).ok) return { data: { id: p.lead } };
      }
      return { error: { message: 'Busy, try again' } };
    }
    // the leads that hold this link already, the open and newest first
    async function known(x, L) { if (!L || off()) return []; try { const { data, error } = await sb.from('leads').select('id,link,notes'); return error ? [] : L.map(l => ({ l, row: (data || []).find(r => r.id === l.id) })).filter(o => o.row && S.holds(o.row, x.link)).sort((a, b) => (a.l.closed - b.l.closed) || (a.l.at < b.l.at ? 1 : -1)); } catch (_) { return []; } }

    async function viewLink(x) {
      const at = H.at(), L = await leads(), K = x.lead ? [] : await known(x, L); if (H.at() !== at) return;
      if (x.lead && L && L.some(l => l.id === x.lead)) return words(x, L.find(l => l.id === x.lead), null, L);
      if (K.length && !K[0].l.closed) return words(x, K[0].l, K[0].row, L);   // a closed one is offered, never opened for him: he may have an open one for that home
      x.on = K.map(k => k.l.id); which(x, L);
    }
    function which(x, L) {
      const on = x.on || [], homes = (L || []).filter(l => on.includes(l.id) && l.pid).map(l => l.pid);
      const sub = S.suburbIn(x.link), rows = (L || []).map(l => { const s = sameAs(x, l), op = openedAt(l.keys), near = !s && !!sub && !l.closed && S.plainSub(H.suburbOf(l.address)) === sub; const has = on.includes(l.id), twin = !has && homes.includes(l.pid); return Object.assign({}, l, { s: has || twin ? 1 : s === 'same' ? 2 : s ? 1 : 0, near, op, why: has ? 'Closed, with this link on it already' : twin ? 'Same home as a closed lead that has this link' : near ? 'Same suburb as the link' + (op ? '. ' + openedSay(op) : '') : s === 'same' ? 'Same address as the link' : s ? 'Same street and number as the link' : op ? openedSay(op) : l.closed ? 'Closed' : '' }); });
      const hit = rows.filter(r => r.s).sort((a, b) => (a.closed - b.closed) || (b.s - a.s) || byAt(a, b)), rest = rows.filter(r => !r.s && !r.closed).sort((a, b) => (b.near - a.near) || byAt(a, b)), offer = hit.slice(0, 3).concat(rest).slice(0, Math.max(5, Math.min(hit.length, 3) + 2)), one = x.chosen || (hit.length && hit[0].s === 2 && !hit[0].closed && hit.filter(h => h.s === 2 && !h.closed).length === 1 ? hit[0].id : '');
      if (x.chosen && !offer.some(r => r.id === x.chosen)) { const r = rows.find(r => r.id === x.chosen); if (r) offer.unshift(r); }
      page('siLink', 'Save this link', `${linkHTML(x)}${x.left ? '<p class="small">Only the link comes across. The ad\'s photos and wording stay with the ad.</p>' : ''}
        ${L ? `<h2 id="siWhich">Which lead?</h2><div id="siPick"></div>` : noList('Your leads', 'This link is')}
        <div class="toolbar">${L ? '<button class="btn primary" type="button" id="siNext">Next</button>' : ''}<button class="btn ghost" type="button" id="siNew">Start a new lead</button></div>${dropBtn('it')}`);
      let sel = null; if (L) { chooser($('#siPick'), { rows: offer, all: rows.sort(byAt), sel: one, word: 'Search your leads', changed: r => { sel = r; } });
        $('#siNext').addEventListener('click', async () => { const b = $('#siNext'); if (!sel) return atBtn(b, 'Choose the lead first.', 'err'); x.chosen = sel.id; let row = null; if (!off()) { b.disabled = true; try { row = ((await sb.from('leads').select('id,link,notes').eq('id', sel.id).limit(1)).data || [])[0] || null; } catch (_) { } if (!b.isConnected) return; } words(x, sel, row && S.holds(row, x.link) ? row : null, L); }); }
      else { whenBack('siLink', () => viewLink(x)); wireRetry(() => viewLink(x)); }
      $('#siNew').addEventListener('click', () => { H.clean(); const ask = S.price(x.asking); H.newLead(x.link, [ask ? `Asking ${ask}.` : '', String(x.words || '').trim()].filter(Boolean).join(' '), () => finished(x)); }); wireDrop(x.key, x.kept);
    }
    // it has gone where it was going: taken off this phone
    const finished = async x => { await drop(x.key); if (x.kept) await x.kept(); };
    // row: the lead as it is, when it holds this link already
    function words(x, l, row, L) {
      const was = row ? S.before(row, x.link) : null, mine = l.first ? `${l.first}'s lead` : 'this lead', at = H.at();
      page('siWords', 'Save this link', `${linkHTML(x)}${row ? `<p class="si-again" id="siAgain">${was.on ? `You saved this on ${esc(was.on)}` : 'This link is on this lead already'}</p>` : ''}
        <p class="si-who" translate="no"><strong>${l.who ? H.dncTag(l.who.contact_id) : ''}${esc(l.t)}</strong>${l.sub || l.closed ? `<span class="small">${esc([l.sub, l.closed ? 'Closed lead' : ''].filter(Boolean).join(' · '))}</span>` : ''}</p>
        ${row ? `<p class="small si-then">Asking then: <strong translate="no" id="siThen">${esc(was.asking || 'Not noted')}</strong></p>` : ''}
        <label class="f" for="siAsk">${row ? 'Asking now' : 'Asking price'} <span class="opt">(optional)</span></label><input type="text" id="siAsk" maxlength="100" autocomplete="off" value="${esc(x.asking || '')}">
        <label class="f" for="siNote">${row ? 'What\'s changed' : 'What you noticed'} <span class="opt">(optional)</span></label><textarea id="siNote" rows="4" maxlength="4000" autocapitalize="sentences">${esc(x.words || '')}</textarea>
        <p class="small">${row ? 'Your note goes under the old one, with today\'s date.' : 'In your own words. The ad can be taken down at any time, and your note stays.'}</p>
        <div class="toolbar"><button class="btn primary" type="button" id="siSave">${row ? 'Add to' : 'Save to'} <span translate="no">${esc(mine)}</span></button><button class="btn ghost" type="button" id="siOther">Another lead</button></div>
        <p class="small">No signal? It waits on your phone and saves by itself.</p>`);
      const take = () => { x.asking = $('#siAsk').value; x.words = $('#siNote').value; };
      $('#siOther').addEventListener('click', () => { take(); which(x, L); });
      $('#siSave').addEventListener('click', async () => {
        const b = $('#siSave'); take(); b.disabled = true; atBtn(b, 'Saving...', 'busy'); await H.flush();   // what he typed on that lead goes first
        const p = { lead: l.id, link: x.link, asking: S.price(x.asking), words: S.line(x.words, 8000), at: new Date().toISOString() }, r = off() ? { net: true } : await put(p);
        if (r.net || (r.error && H.netErr(r.error))) { let c = null; try { c = await H.keep(p, [l.t, l.sub].filter(Boolean).join(', ')); } catch (_) { }
          if (!c || c.memOnly) { if (c) await H.unkeep(c.key); b.disabled = false; return atBtn(b, 'Not kept: this phone is out of space. Everything you typed is still here, so save it once you have signal.', 'err'); }
          await finished(x); H.clean(); if (H.at() === at) nothing('siKept', 'Save this link', 'Kept on this phone. It saves by itself when the signal returns.'); return; }
        if (r.error) { H.refused(r.error); b.disabled = false; return atBtn(b, 'Not saved. ' + (/agent only|jwt|expired/i.test(r.error.message || '') ? 'Sign in again, then tap this again.' : r.error.message || 'Try again.'), 'err'); }
        await finished(x); H.clean(); if (H.at() !== at) return; await H.nav('leads/' + l.id); H.toast(row ? 'Added under your last note.' : 'Link saved.');
      });
      if (window.matchMedia('(min-width: 900px)').matches) $('#siAsk').focus();
    }

    // ── photos ──
    async function viewPhotos(x) {
      const at = H.at(), n = x.files.length; if (ADDING.has(x.key)) return busy(x.key); if (!n) { await drop(x.key); return viewGone(); }
      const [L, pool, V] = await Promise.all([leads(), H.pool(), H.visits()]); if (H.at() !== at) return;
      const M = new Map(), put = r => { const o = M.get(r.key); if (o) { ['why', 'who'].forEach(k => { if (!o[k]) o[k] = r[k]; }); o.today = o.today || r.today; o.find += ' ' + r.find; if (o.closed && !r.closed) Object.assign(o, { closed: false, sub: r.sub, to: r.to }); } else M.set(r.key, r); };
      V.filter(v => v.started_at && nzDay(v.started_at) === today()).forEach(v => put({ key: v.server && okId(v.pid) ? 'p:' + v.pid : 'v:' + v.id, visit: v.server ? null : v, t: v.address ? H.tileAddr(v.address) : 'First visit, no address yet', sub: '', why: 'Today\'s visit', today: 2, find: v.address || '', to: v.server && okId(v.pid) ? 'properties/' + v.pid : 'processes/first-visit/' + v.id }));
      (L || []).filter(l => l.kind === 'buyer' ? l.cid : l.pid).sort((a, b) => (a.closed - b.closed) || (!!b.due - !!a.due)).forEach(l => { const buy = l.kind === 'buyer', due = l.due && nzDay(l.due.due_at) === today(), home = l.address ? H.tileAddr(l.address) : ''; put({ key: buy ? 'c:' + l.cid : 'p:' + l.pid, shot: true, who: buy ? l.who : null, t: buy ? l.t : home || l.t, sub: buy ? l.sub : [home && l.who ? l.who.name : '', l.closed ? 'Closed lead' : 'Lead'].filter(Boolean).join(' · '), why: due ? 'Today: ' + l.due.title : '', today: due ? 1 : 0, find: l.find, at: l.at, to: 'leads/' + l.id, closed: l.closed }); });
      (pool || []).filter(t => t.kind !== 'lead').forEach(t => put({ key: (t.kind === 'person' ? 'c:' : 'p:') + t.id, shot: t.kind === 'person', who: t.kind === 'person' ? { contact_id: t.id } : null, t: t.kind === 'person' ? t.label : H.tileAddr(t.label), sub: t.sub || '', find: [t.label].concat(t.names || []).join(' '), at: '', to: (t.kind === 'person' ? 'people/' : 'properties/') + t.id }));
      const all = [...M.values()].map(r => { r.op = openedAt([r.key]); if (!r.why && r.op) r.why = openedSay(r.op); r.today = r.today || 0; r.at = r.at || ''; return r; }).sort((a, b) => (b.today - a.today) || byAt(a, b)), rows = all.filter(r => r.today || r.op).slice(0, 5), top = rows.filter(r => r.today === (rows[0] || {}).today), one = rows.length && rows[0].today && top.length === 1 ? rows[0].key : '';
      const show = n > 4 ? 3 : n, urls = x.files.slice(0, show).map(f => URL.createObjectURL(f.file));
      page('siPhotos', `Add ${n_(n, 'photo')}`, `<div class="si-pics">${urls.map((u, i) => `<img src="${esc(u)}" alt="Photo ${i + 1}" decoding="async">`).join('')}${n > show ? `<span class="si-more">+${n - show}</span>` : ''}</div>${x.over ? `<p class="small rq-err">Only the first ${n} came across. Share the other ${x.over} again.</p>` : ''}
        ${all.length ? '<h2 id="siWhich">Which home or person?</h2><div id="siPick"></div>' : noList('Your homes and people', 'These are')}
        ${all.length ? '<div class="toolbar"><button class="btn primary" type="button" id="siAdd">Add them</button></div><p class="small" id="siSay" role="status">Private until you share them.</p>' : ''}${dropBtn(n === 1 ? 'it' : 'them')}`);
      $$('.si-pics img').forEach(i => { i.addEventListener('load', () => URL.revokeObjectURL(i.src)); i.addEventListener('error', () => { URL.revokeObjectURL(i.src); i.replaceWith(Object.assign(document.createElement('span'), { className: 'si-more', textContent: 'Photo' })); }); });
      wireDrop(x.key); if (!L || !pool) whenBack('siPhotos', () => viewPhotos(x)); wireRetry(() => viewPhotos(x)); if (!all.length) return;
      let sel = null; const name = r => r.key[0] === 'c' ? firstOf(r.t) : r.t.split(',')[0]; chooser($('#siPick'), { rows, all, sel: one, word: 'Search homes and people', changed: r => { sel = r; const b = $('#siAdd'); if (b) b.innerHTML = `Add ${n_(n, 'photo')} to <span translate="no">${esc(name(r))}</span>`; } });
      $('#siAdd').addEventListener('click', async () => {
        const b = $('#siAdd'), r = sel, me = H.me(); if (!r) return atBtn(b, 'Choose a home or a person first.', 'err'); b.disabled = true; $$('#siPhotos input, #siDrop').forEach(i => { i.disabled = true; });
        // one adding at a time for a share, on this page or another tab: a second tap waits its turn and finds nothing left to add
        const one = f => navigator.locks ? navigator.locks.request('mre-share:' + x.key, { ifAvailable: true }, k => k ? f() : null) : f(); ADDING.set(x.key, { i: 0, n });
        let R = null, broke = false; try { R = await one(() => add(x, r, i => { ADDING.set(x.key, { i, n }); atBtn(b, `Getting them ready: ${i} of ${n}`, 'busy'); const s = $('#siBusy .lede'); if (s) s.textContent = busySay(x.key); })); } catch (_) { broke = true; } finally { if (!(ADDING.get(x.key) || {}).held) ADDING.delete(x.key); }
        if (H.at() !== at || H.me() !== me) return; H.clean(); if (broke) { H.toast('That stopped part way. The ones still here can be added again.', 'err'); return view(x.key); } if (!R) return nothing('siDone', 'Already on their way', 'These are being added in another window of the portal.'); if (!R.n1 && !R.no.length) return nothing('siDone', 'Nothing left to add', 'These were added, or taken off this phone, in another window of the portal.');
        nothing('siDone', R.n1 ? 'Photos added' : 'Not added', `${R.n1 ? `${n_(R.n1, 'photo')} added to <strong translate="no">${esc(r.t)}</strong>. ${R.held ? '' : off() ? 'They upload when the signal returns. ' : 'They upload by themselves. '}Private until you share them.` : ''}${R.held ? ' This phone is short of space, so leave the portal open until they have uploaded. If you close it first, Home still has them to add.' : ''}${R.no.length ? ` ${n_(R.no.length, 'photo')} couldn't be added: ${esc([...new Set(R.no.map(m => m.replace(/^[^:]*:\s*/, '')))].join(' '))}` : ''}`, `<div class="toolbar">${H.plink(r.to, r.key[0] === 'c' ? 'Open the person' : r.visit ? 'Open the visit' : 'Open the home', 'btn ghost')}</div>`);
      });
    }
    const busySay = key => { const a = ADDING.get(key) || {}; return a.held ? 'Your photos are still to upload. This phone is short of space, so leave the portal open until they have.' : `Your photos are being added: ${a.i || 1} of ${a.n || 1}. You can leave this page.`; };
    const busy = key => nothing('siBusy', 'Adding your photos', busySay(key));
    // each photo keeps one key from the moment it was shared, so the database files it once however often it is sent. The original here is let go of
    // only when the uploader has its own copy stored; one the phone has no room for stays here until it has uploaded
    async function add(x, r, tell) {
      const who = H.me(), ctx = r.visit ? await H.visitCtx(r.visit) : r.key[0] === 'c' ? { cid: r.key.slice(2) } : { pid: r.key.slice(2) }, no = [], held = []; let n1 = 0, i = 0;
      const gone = async f => { await store('files', 'readwrite', s => { s.delete(f.key); }).catch(() => { }); }, left = async () => (await filesOf(x.key).catch(() => [])).length;
      const now = new Set((await filesOf(x.key)).map(f => f.key));
      for (const f of x.files) { if (H.me() !== who) return { n1, no, held: 0 };   // signed out part way: the rest stay here, his, for next time
        tell(++i); if (!now.has(f.key)) continue;
        const file = f.file.name ? f.file : new File([f.file], f.name || 'photo.jpg', { type: f.type }), a = await H.addPhotos([file], Object.assign({ kind: r.shot ? H.kind(file) : 'Photo', key: f.id, by: who }, ctx));
        if (!a.added) { no.push(a.refused[0] || 'A photo couldn\'t be read.'); await gone(f); continue; }
        n1++; if (a.items[0].memOnly) held.push([a.items[0], f]); else await gone(f); }
      if (!held.length) await drop(x.key);
      else { ADDING.set(x.key, { held: true }); (async () => {   // no store to look in: this page asks until each has uploaded or stopped, however long the signal takes
        for (let L = held; ;) { await H.settled(L.map(h => h[0])); for (const [it, f] of L) if (it.state === 'saved') await gone(f); L = L.filter(h => ['waiting', 'uploading'].includes(h[0].state)); if (!L.length) break; await new Promise(y => setTimeout(y, 1500)); }
        if (!(await left())) await drop(x.key); })().catch(() => { }).finally(() => ADDING.delete(x.key)); }
      return { n1, no, held: held.length };
    }

    const viewGone = () => nothing('siGone', 'Share to Portal', 'Nothing is waiting here. It has been filed, or it was taken off this phone.');
    // kept: one that was kept with no signal and then refused, opened again to put right ({ lead, link, asking, words }, and what lets go of it)
    async function view(key, kept) {
      H.main().innerHTML = '<div class="loading">Loading...</div>';
      if (kept) return viewLink({ key: null, link: kept.p.link, asking: kept.p.asking, words: kept.p.words, streets: [], chosen: kept.p.lead, lead: kept.p.lead, kept: kept.gone });
      if (key === 'lost') return nothing('siLost', 'Share to Portal', 'That didn\'t come across. Go back and share it again.');
      if (key === 'full') return nothing('siLost', 'Share to Portal', 'That wasn\'t kept. There are already 30 things you shared waiting here. File some of them, or tap Don\'t keep, then share it again. They are listed on Home.');
      let x = null; try { x = key ? await look(key) : null; } catch (_) { return nothing('siLost', 'Share to Portal', 'This phone couldn\'t open what you shared. Share it again.'); }
      if (!x) return viewGone(); if (x.is === 'link') return viewLink(x); if (x.is === 'photos') return viewPhotos(x);
      await drop(key); nothing('siNothing', 'Share to Portal', 'There was no link or photo in that, so nothing was kept. Portal takes a link to a listing, or photos.');
    }
    const notesHTML = t => { const r = S.read(t); if (!r.own && !r.shares.length) return 'None yet'; const web = w => String(w).split(/(https?:\/\/[^\s<>"]+)/g).map((t, i) => { if (i % 2 === 0) return esc(t); const u = S.trim(t); return `<a href="${esc(u)}" target="_blank" rel="noopener noreferrer">${esc(short(u))}</a>${esc(t.slice(u.length))}`; }).join('');
      return `${r.own ? `<span class="si-own">${esc(r.own)}</span>` : ''}${r.shares.map(s => `<span class="si-note">${web([s.asking ? `Asking ${s.asking}.` : '', s.words].filter(Boolean).join(' ')) || 'Seen again'}${s.on ? `<span class="small">${esc(s.on)}, ${esc(s.how)}</span>` : ''}</span>`).join('')}`; };
    return { view, put, needs, count, opened, notesHTML };
  };
})();
