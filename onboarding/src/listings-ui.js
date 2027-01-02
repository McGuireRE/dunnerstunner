// New listings from his alert emails, and the 5-5-10 doors round them (141; LISTINGS-PLAN.md): Home's part, the list and its tabs, one listing with its street, and
// a door knock that works with no signal. Which doors are near is doors-core.js. Who is left out is only ever the database's answer, asked when the
// doors are drawn and each time a run opens: a door it leaves out says "leave out" and nothing of why. Only facts are shown: no photo, no advert's words, no agent's name.
//   const LST = window.LISTINGSUI(H)
//     .home()       Home's part (#pList): nothing at all when there is nothing. With no signal, only a run this phone holds
//     .list(tab)    new | market | unsold | runs
//     .one(id)      one listing: the facts, the 20 or 30 doors, before you go, Start knocking
//     .run(id)      the doors, one at a time. H.keep holds the run and every tap on this phone; a tap sends by itself, once, whenever there is signal
(function () {
  const SITE = { realestate: 'realestate.co.nz', trademe: 'Trade Me' }, TABS = [['new', 'New'], ['market', 'On the market'], ['unsold', 'Haven\'t sold'], ['runs', 'Your runs']];
  const SAY = { talked: 'Talked', nobody: 'Nobody home', card: 'Left a card', skip: 'Skipped' }, MON = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  window.LISTINGSUI = function (H) {
    const { $, $$, esc, sb, okId, atBtn, toast, plink } = H, D = window.DOORS;
    const n_ = (n, one, many) => `${n} ${n === 1 ? one : many || one + 's'}`, full = h => [h.address, h.suburb].filter(Boolean).join(', '), nt = t => `<span translate="no">${esc(t)}</span>`, day = d => H.shortDay(/T/.test(d) ? d : d + 'T12:00:00+12:00');
    const why = e => H.netErr(e) ? 'Not saved. Check you have signal, then try again.' : (e && e.message) || 'Not saved. Try again.', wait = ms => new Promise(r => setTimeout(r, ms));
    // { data } or { error }. "Busy, try again" is somebody else saving this second: asked again, a few times, before he is told
    async function ask(name, args) { let r; for (let i = 0; i < 4; i++) { try { r = await sb.rpc(name, args || {}); } catch (e) { r = { error: e }; } if (!r.error || !/^Busy, try again/.test(r.error.message || '')) break; await wait(400); } if (r.error) H.refused(r.error); return r; }
    async function tap(b, name, args) { b.disabled = true; atBtn(b, 'Saving...', 'busy'); const r = await ask(name, args); b.disabled = false; if (r.error || r.data == null) { atBtn(b, why(r.error), 'err'); return null; } atBtn(b, ''); return r.data; }
    const facts = h => [h.price_words || h.method || '', h.price && !/\d/.test(h.price_words || '') ? H.dollars(h.price) : '', h.agency].filter((x, i, a) => x && a.indexOf(x) === i), rooms = h => [h.home_type, h.bedrooms != null ? h.bedrooms + ' bed' : '', h.bathrooms != null ? +h.bathrooms + ' bath' : ''].filter(Boolean);
    const month = d => { const [y, m] = d.split('-').map(Number), now = new Date(), old = (now.getFullYear() - y) * 12 + now.getMonth() + 1 - m; return 'in ' + MON[m - 1] + (old > 10 ? ' ' + y : ''); };
    const short = L => (L || []).map(x => { const un = +x.unread || 0, cut = x.missing - un, mail = `${esc(SITE[x.site] || x.site)}'s email ${esc(day(x.on))}`; return `<p class="small ls-short" role="status">${cut > 0 ? `${mail} said ${n_(x.said, 'new home')} and listed ${x.listed + un}. ${n_(x.missing, 'is', 'are')} missing here${un ? `: ${n_(cut, 'wasn\'t', 'weren\'t')} in the email, and ${un} couldn't be read` : ''}. Splitting that search into smaller areas fixes ${un ? 'the first' : 'it'}.` : `${mail} had ${n_(un, 'home')} that couldn't be read, so ${un === 1 ? 'it isn\'t' : 'they aren\'t'} here. Look in the email.`}</p>`; }).join('');
    const row = (h, doors) => `<li data-ls="${esc(h.id)}"><div class="what"><strong>${plink('listings/' + h.id, nt(full(h)))}${h.fresh ? ' <span class="pill">New</span>' : ''}</strong><span class="small" translate="no">${esc(facts(h).join(' · '))}</span></div>${doors ? `<span class="needbtns">${plink('listings/' + h.id, 'Doors', 'btn ghost')}</span>` : ''}</li>`;

    // ── Home ──
    const runLine = (r, to) => { const L = live(r), done = L.filter(d => d.result).length; return `<div class="card tight ls-on"><div class="mt-run"><span>Door knocking around <b translate="no">${esc(r.address || 'a listing')}</b> · ${done} of ${L.length}</span><span class="needbtns">${plink('doors/' + to, 'Carry on', 'btn primary')}</span></div></div>`; };
    async function home() {
      const held = (await H.keep.runs().catch(() => [])).map(c => c.run).filter(r => r && !r.ended_at).sort((a, b) => a.started_at < b.started_at ? 1 : -1)[0]; let el = $('#pList'); if (!el) return;
      if (H.off()) { el.innerHTML = held ? runLine(held, held.id) : ''; return; }
      const r = await sb.rpc('agent_listings_home').then(x => x, e => ({ error: e })); el = $('#pList'); if (!el) return; const d = r.data;
      if (r.error || !d) { el.innerHTML = held ? runLine(held, held.id) : ''; return; }   // no answer, or a database without 141: nothing of this shows
      const going = d.open || (d.run ? [d.run.id] : []), ours = (await H.keep.all().catch(() => [])).map(c => c.run).filter(r => r && !going.includes(r.id)); ours.forEach(r => H.keep.drop(r.id).catch(() => {}));   // ended on his other device, whatever else is open
      const u = d.unsold || {}, n = (+u.ask || 0) + (+u.off || 0), run = d.run ? (held && held.id === d.run.id ? held : null) : null;
      el.innerHTML = (run ? runLine(run, run.id) : d.run ? `<div class="card tight ls-on"><div class="mt-run"><span>Door knocking around <b translate="no">${esc(d.run.address || 'a listing')}</b></span><span class="needbtns">${plink('doors/' + d.run.id, 'Carry on', 'btn primary')}</span></div></div>` : '')
        + (d.mine_n || d.rest_n || (d.short || []).length ? `<h3 id="d-list">New on the market</h3><div class="card tight"><p class="small ls-n">${d.mine_n ? `${n_(d.mine_n, 'new home')} in the suburbs you follow` : 'Nothing new in the suburbs you follow'}${d.rest_n ? `, and ${d.rest_n} elsewhere in Dunedin` : ''}.</p>${d.mine.length ? `<ul class="needs">${d.mine.map(h => row(h, true)).join('')}</ul>` : ''}${short(d.short)}<div class="toolbar">${plink('listings', d.mine_n + d.rest_n > d.mine.length ? 'See them all' : 'Open the list', 'btn link')}</div></div>` : '')
        + (n ? `<h3>Haven't sold</h3><div class="card tight"><ul class="needs"><li><div class="what">${[u.ask ? `${n_(u.ask, 'home')} on the market 12 weeks or more: still for sale?` : '', u.off ? `${n_(u.off, 'home')} came off the market` : ''].filter(Boolean).map(t => `<span class="ls-b">${esc(t)}</span>`).join('')}</div><span class="needbtns">${plink('listings/unsold', 'Look', 'btn ghost')}</span></li></ul></div>` : '');
    }

    // ── the list ──
    const tabs = at => `<div class="ls-tabs" role="group" aria-label="Show">${TABS.map(([k, t]) => plink(k === 'new' ? 'listings' : 'listings/' + k, t, 'btn ' + (k === at ? 'primary' : 'ghost')).replace('<a ', `<a ${k === at ? 'aria-current="page" ' : ''}`)).join('')}</div>`;
    let F = { suburb: '', agency: '', page: 0 }, SEQ = 0;
    async function list(tab, keep) {
      H.header('New listings', '', 0); H.actions(false); if (!keep) { F = { suburb: '', agency: '', page: 0 }; H.main().innerHTML = '<div class="loading">Loading...</div>'; }
      const at = H.at(), s = ++SEQ, runs = tab === 'runs', r = await ask(runs ? 'agent_door_runs' : 'agent_listings', runs ? {} : { p: Object.assign({ tab }, F) }); if (H.at() !== at || s !== SEQ) return;
      const shell = inner => { H.main().innerHTML = `<div class="view-pad ls-page" id="lsPage"><span class="agent-flag af-plain">Only you see this</span><h1>New listings</h1>${tabs(tab)}${inner}</div>`; if (!keep) H.top(); };
      if (r.error || !r.data) { shell(`<p>${H.off() || H.netErr(r.error) ? 'The list didn\'t load. Check you have signal, then try again.' : 'The list didn\'t load: ' + esc((r.error || {}).message || 'try again.')}</p><div class="toolbar"><button class="btn ghost" type="button" id="lsAgain">Try again</button></div>`); $('#lsAgain').addEventListener('click', () => list(tab)); return; }
      const d = r.data; if (runs) return shell(runsHTML(d)); const L = d.rows || [], sel = (id, label, all, O, v) => `<div><label class="f" for="${id}">${label}</label><select id="${id}" data-nodirty><option value="">${all}</option>${O.map(o => `<option value="${esc(o.name)}"${o.name.toLowerCase() === v.toLowerCase() ? ' selected' : ''}>${esc(o.name)} (${o.n})</option>`).join('')}</select></div>`;
      const pick = O => d.total || F.suburb || F.agency ? `<div class="row2 ls-pick">${sel('lsSub', 'Suburb', 'Every suburb', d.suburbs || [], F.suburb)}${sel('lsAg', 'Agency', 'Every agency', d.agencies || [], F.agency)}</div>` : '';
      const none = { new: 'Nothing new in the last two weeks. New homes come from your alert emails from realestate.co.nz and Trade Me.', market: 'No homes on the market here.', unsold: 'Nothing has been on the market for 12 weeks yet.' }[tab];
      const pager = d.total > d.size ? `<div class="toolbar sl-pager"><button class="btn ghost" type="button" data-lspg="-1"${d.page ? '' : ' disabled'}>Previous</button><span class="small">${d.page * d.size + 1} to ${Math.min(d.total, (d.page + 1) * d.size)} of ${d.total}</span><button class="btn ghost" type="button" data-lspg="1"${(d.page + 1) * d.size < d.total ? '' : ' disabled'}>Next</button></div>` : '';
      shell(`${tab === 'new' ? short(d.short) : ''}${pick()}${tab === 'unsold' && L.some(h => h.off && h.out === false) ? '<p class="small ls-guess" id="lsAgree">Check their agreement with the other agency has ended before you talk about selling.</p>' : ''}${L.length ? `<div class="card tight"><ul class="needs" id="lsRows">${L.map(h => tab === 'market' ? marketRow(h) : tab === 'unsold' ? unsoldRow(h) : row(h, h.mine)).join('')}</ul></div>${pager}` : `<div class="card note tight"><p class="small" id="lsNone">${none}</p></div>`}${tab === 'new' ? addHTML() + subsHTML(d.mine_suburbs || []) : ''}`);
      [['#lsSub', 'suburb'], ['#lsAg', 'agency']].forEach(([q, k]) => { const e = $(q); if (e) e.addEventListener('change', () => { F = Object.assign({}, F, { [k]: e.value, page: 0 }, k === 'suburb' ? { agency: '' } : {}); list(tab, true); }); });
      $$('[data-lspg]').forEach(b => b.addEventListener('click', () => { F.page += +b.dataset.lspg; list(tab, true).then(() => window.scrollTo({ top: 0 })); }));
      if (tab === 'unsold') unsoldWire(L); if (tab === 'new') { addWire(); subsWire(d.mine_suburbs || []); ask('agent_listings_looked'); }
    }
    const marketRow = h => `<li data-ls="${esc(h.id)}"><div class="what ls-wide"><strong>${plink('listings/' + h.id, nt(full(h)))}</strong><span class="small"><span translate="no">${esc(facts(h).join(' · '))}</span>${h.days != null ? ` · ${h.days ? n_(h.days, 'day') : 'today'}` : ''}</span>${h.days != null ? `<span class="ls-bar${h.days >= 84 ? ' hot' : ''}" aria-hidden="true"><i style="width:${Math.min(100, Math.max(2, Math.round(h.days / 90 * 100)))}%"></i></span>` : ''}</div></li>`;

    // ── haven't sold: his answers, each with an Undo until he leaves the page ──
    const btn = (a, t, c) => `<button class="btn ${c || 'ghost'}" type="button" data-lsans="${a}">${t}</button>`;
    function unsoldRow(h) {
      const head = sub => `<div class="what ls-wide"><strong>${plink('listings/' + h.id, nt(full(h)))}</strong><span class="small">${sub}</span>`;
      if (h.off) return `<li data-ls="${esc(h.id)}">${head(`Came off${h.off_on ? ' on ' + esc(day(h.off_on)) : ''}, not sold${h.agency ? ` · ${nt(h.agency)}` : ''}`)}${h.out !== false ? '<span class="ls-out">Leave out</span></div>' : `</div><span class="needbtns">${btn('lead', 'Make a lead', 'primary')}${plink('listings/' + h.id, 'Add to a run', 'btn ghost')}${btn('not_now', 'Not now')}</span>`}</li>`;
      return `<li data-ls="${esc(h.id)}">${head(`${h.days != null ? `${Math.floor(h.days / 7)} weeks on the market` : 'On the market'}${h.agency ? ` · ${nt(h.agency)}` : ''}`)}<span class="small">${h.ask ? 'Is it still for sale?' : `Still for sale${h.checked_on ? ', you said ' + esc(day(h.checked_on)) : ''}`}</span></div><span class="needbtns">${h.ask ? btn('still', 'Still for sale') : ''}${btn('off', 'Came off')}${btn('sold', 'Sold')}</span></li>`;
    }
    function unsoldWire(L) {
      const ul = $('#lsRows'); if (!ul) return;
      ul.addEventListener('click', async e => {
        const b = e.target.closest('[data-lsans]'), li = b && b.closest('[data-ls]'), h = li && L.find(x => x.id === li.dataset.ls); if (!h) return; const a = b.dataset.lsans;
        if (a === 'lead') return H.newLead(full(h), `Came off the market${h.off_on ? ' on ' + day(h.off_on) : ''}${h.agency ? ', was with ' + h.agency : ''}.`);
        const r = await tap(b, 'agent_listing_answer', { p_id: h.id, p_answer: a }); if (!r || !li.isConnected) return;
        if (a === 'back') return list('unsold', true);
        if (a === 'off') return list('unsold', true).then(() => { const x = $(`[data-ls="${CSS.escape(h.id)}"] .needbtns`); if (x) x.insertAdjacentHTML('beforeend', btn('back', 'Undo', 'link')); });
        li.innerHTML = `<div class="what"><strong translate="no">${esc(full(h))}</strong><span class="small" role="status">${{ still: 'Still for sale. You won\'t be asked again for 12 weeks.', sold: 'Marked sold.', not_now: 'Put away for now.' }[a]}</span></div>${a === 'still' ? '' : `<span class="needbtns">${btn('back', 'Undo', 'link')}</span>`}`;
      });
    }

    // ── added by hand, through the same way in as an email's ──
    const addHTML = () => `<details class="card tight ls-more" id="lsAdd"><summary>Add one by hand</summary><p class="small">Your alerts do this for you. This is for one you heard about yourself.</p><label class="f" for="lsA">Address</label><input type="text" id="lsA" maxlength="300" autocomplete="off" placeholder="40 Sample Street">
      <label class="f" for="lsS">Suburb</label><input type="text" id="lsS" maxlength="100" autocomplete="off" placeholder="Saint Clair"><div class="row2"><div><label class="f" for="lsG">Agency <span class="opt">(optional)</span></label><input type="text" id="lsG" maxlength="150" autocomplete="off"></div><div><label class="f" for="lsM">How it's being sold <span class="opt">(optional)</span></label><input type="text" id="lsM" maxlength="100" autocomplete="off" placeholder="Deadline sale"></div></div>
      <div class="toolbar"><button class="btn primary" type="button" id="lsAddGo">Add it</button></div></details>`;
    const addWire = () => $('#lsAddGo').addEventListener('click', async e => { const v = q => $(q).value.replace(/\s+/g, ' ').trim(), b = e.currentTarget; if (!v('#lsA')) return atBtn(b, 'Add the address.', 'err'); if (!v('#lsS')) return atBtn(b, 'Add the suburb.', 'err');
      const r = await tap(b, 'agent_listing_add', { p: { address: v('#lsA'), suburb: v('#lsS'), agency: v('#lsG'), method: v('#lsM') } }); if (!r) return; ['#lsA', '#lsS', '#lsG', '#lsM'].forEach(q => { const x = $(q); if (x) { x.value = ''; x.dispatchEvent(new Event('input', { bubbles: true })); } }); await H.nav('listings/' + r.id); toast(r.known ? 'That home was here already.' : 'Added.'); });
    const subsHTML = S => `<details class="card tight ls-more" id="lsSubs"><summary>The suburbs you follow <span class="small">(${S.length})</span></summary><p class="small">New homes here come first on Home, with their doors. Every other suburb is still in the list.</p><div class="ls-chips">${S.map(x => `<button class="chip" type="button" data-lsoff="${esc(x)}" aria-label="Stop following ${esc(x)}">${nt(x)} <span aria-hidden="true">✕</span></button>`).join('')}</div>
      <label class="f" for="lsSubNew">Add a suburb</label><div class="ls-addrow"><input type="text" id="lsSubNew" maxlength="60" data-nodirty autocomplete="off"><button class="btn ghost" type="button" id="lsSubGo">Add</button></div></details>`;
    const subsWire = S => { const put = async (b, L) => { const r = await tap(b, 'agent_listing_suburbs', { p_suburbs: L }); if (!r) return; await list('new', true); const d = $('#lsSubs'); if (d) d.open = true; };
      $$('[data-lsoff]').forEach(b => b.addEventListener('click', () => put(b, S.filter(x => x !== b.dataset.lsoff)))); $('#lsSubGo').addEventListener('click', e => { const v = $('#lsSubNew').value.trim(); if (!v) return atBtn(e.currentTarget, 'Type a suburb.', 'err'); put(e.currentTarget, S.concat(v)); }); };

    // ── one listing ──
    const where = h => (h.sites || []).filter(s => SITE[s.site]).map(s => s.link && /^https:\/\/(www\.)?(realestate|trademe)\.co\.nz\//.test(s.link) ? `<a href="${esc(s.link)}" target="_blank" rel="noopener noreferrer">${SITE[s.site]}</a>` : SITE[s.site]).join(' and ');
    const state = h => h.status === 'sold' ? 'Sold' : h.status === 'withdrawn' ? `Came off${h.off_on ? ' on ' + day(h.off_on) : ''}` : h.days == null ? 'On the market' : h.days ? `On the market ${n_(h.days, 'day')}` : 'On the market today';
    async function one(id) {
      H.header('Listing', '', 0); H.actions(false); const at = H.at(), r = await ask('agent_listing', { p_id: id }); if (H.at() !== at) return;
      if (r.error || !r.data) { const e = new Error('listing not found'); e.say = H.netErr(r.error) ? 'This page needs signal. Try again when you have it.' : (r.error && r.error.message) || 'That listing isn\'t here.'; throw e; }
      const h = r.data, p = D.parse(h.address), off = h.status === 'withdrawn', sold = h.status === 'sold';
      H.main().innerHTML = `<div class="view-pad ls-page" id="lsOne"><span class="agent-flag af-plain">Only you see this</span><h1 translate="no">${esc(h.address)}</h1><p class="lede" translate="no">${esc(h.suburb)}</p>
        <div class="card tight"><ul class="sec-l">${[['', state(h)], ['How', facts(h).slice(0, h.agency ? -1 : undefined).join(' · ')], ['Agency', h.agency], ['Home', rooms(h).join(' · ')]].filter(x => x[1]).map(([k, v]) => `<li><span class="sec-k">${k || 'Now'}</span><span class="sec-v" translate="no">${esc(v)}</span></li>`).join('')}${where(h) ? `<li><span class="sec-k">Advertised on</span><span class="sec-v">${where(h)}</span></li>` : ''}</ul></div>
        <div id="lsSame"></div><section id="lsDoors" aria-live="polite"></section></div>`; H.top();
      const el = $('#lsDoors');
      if (h.maybe && h.maybe.length) sames(h); if (sold) return; if (!p || !p.clean) { el.innerHTML = `<p class="small">${p ? 'That address can\'t be read for certain as a house number and a street' : 'There is no house number in that address'}, so there are no doors to work out.</p>`; return; }
      if (h.run) { el.innerHTML = `<div class="card tight"><p>You have a run here that isn't finished.</p><div class="toolbar">${plink('doors/' + h.run, 'Carry on', 'btn primary')}</div></div>`; return; }
      const go = () => doors(el, h, p, off, at); if (h.mine || off) return go();
      el.innerHTML = `<div class="card tight"><p class="small">${nt(h.suburb)} isn't a suburb you follow. You can still knock round it.</p><div class="toolbar"><button class="btn ghost" type="button" id="lsAnyway">Show the doors</button></div></div>`; $('#lsAnyway').addEventListener('click', go);
    }
    // the same number and street under the next suburb's name: his to say, with an Undo
    function sames(h) {
      const el = $('#lsSame'); el.innerHTML = h.maybe.map(x => `<div class="card tight"><p>Could be the same home as ${plink('listings/' + x.id, nt(full(x)))}.</p><div class="toolbar"><button class="btn ghost" type="button" data-lssame="${esc(x.id)}">It's the same home</button></div></div>`).join('');
      $$('[data-lssame]', el).forEach(b => b.addEventListener('click', async () => { const x = h.maybe.find(y => y.id === b.dataset.lssame), r = await tap(b, 'agent_listing_same', { p_id: h.id, p_other: x.id }); if (!r) return; await one(h.id); const e = $('#lsSame'); if (!e) return;
        e.insertAdjacentHTML('afterbegin', `<div class="card tight" role="status"><p>${nt(full(x))} and this are one home now.</p><div class="toolbar"><button class="btn link" type="button" id="lsTwo">Undo</button></div></div>`); $('#lsTwo').addEventListener('click', async ev => { if (await tap(ev.currentTarget, 'agent_listing_same', { p_id: h.id, p_other: x.id, p_back: true })) one(h.id); }); }));
    }
    const doorA = (d, p) => `${d.n}${d.to ? '-' + d.to : ''} ${p.street}`, WHAT = { met: k => `you met ${k.name || 'someone'} here`, lead: k => `a lead of yours${k.name ? ', ' + k.name : ''}`, person: k => `${k.name || 'someone'} is on your records`, letter: () => 'had your letter', flyer: () => 'had your flyer', knocked: k => `you knocked${k.result === 'nobody' ? ', nobody home,' : k.result === 'card' ? ' and left a card' : ''}` };
    const know = (d, link) => (d.know || []).filter(k => WHAT[k.what]).map(k => { const t = esc(WHAT[k.what](k) + (k.on ? ' ' + month(k.on) : '')); return link && okId(k.id) && ['met', 'person', 'lead'].includes(k.what) ? plink((k.what === 'lead' ? 'leads/' : 'people/') + k.id, t) : t; });
    async function doors(el, h, p, off, at) {
      el.innerHTML = '<p class="small">Working out the doors...</p>'; let c = null; try { const r = await sb.functions.invoke('property-lookup', { body: { mode: 'doors', address: [`${p.n} ${p.street}`, h.suburb].filter(Boolean).join(', ') } }); if (!r.error) c = r.data; } catch (_) { } if (H.at() !== at) return;
      const guess = !(c && c.ok && c.status === 'ok' && Array.isArray(c.doors) && c.doors.length), W = { 20: null, 30: null }; let size = 20;
      const mine = { n: p.n, side: 'self' }, work = s => { const w = guess ? D.guess(p.n, s) : D.pick(p.n, c.doors, s); if (off) { const i = w.walk.findIndex(d => d.side === 'over' || D.parse(d.n + ' x').num > p.num || (D.parse(d.n + ' x').num === p.num && D.parse(d.n + ' x').let > p.let)); w.walk.splice(i < 0 ? w.walk.length : i, 0, mine); } return w; };   // one that came off is a door to knock too
      W[20] = work(20); W[30] = work(30); const M = new Map();
      if (W[30].walk.length) { const A = W[30].walk.map(d => doorA(d, p)), r = await ask('agent_door_marks', { p_home: h.id, p_doors: A }); if (H.at() !== at) return;   // the 30 hold the 20, so one asking does for both
        // no answer on who to leave out means no doors are shown at all
        if (r.error || !Array.isArray(r.data) || r.data.length !== A.length) { el.innerHTML = `<div class="card warnc tight"><p>${esc(H.netErr(r.error) ? 'The doors need signal, so the ones to leave out can be checked.' : 'The doors to leave out couldn\'t be checked, so none are shown.')}</p><div class="toolbar"><button class="btn ghost" type="button" id="lsRetry">Try again</button></div></div>`; $('#lsRetry').addEventListener('click', () => doors(el, h, p, off, at)); return; }
        r.data.forEach((x, i) => M.set(W[30].walk[i].n, x)); }
      const key = (crypto.randomUUID ? crypto.randomUUID() : String(Math.random()).slice(2) + Date.now()), mk = d => M.get(d.n) || { out: true }, no = d => mk(d).out !== false || mk(d).listed;
      const cell = d => { const m = mk(d), c_ = m.out !== false ? 'x' : m.listed ? 'f' : (m.know || []).length ? 'k' : ''; return `<li class="${c_}"${d.side === 'self' ? ' data-self' : ''}><span aria-hidden="true">${esc(d.n)}</span><span class="sr">${esc(d.n)}${{ x: ', leave out', f: ', for sale', k: ', you know something here' }[c_] || ''}</span></li>`; };
      const draw = () => {
        const w = W[size], home = `<li class="L"><span aria-hidden="true">${esc(p.n)}</span><span class="sr">${esc(p.n)}, this listing</span></li>`, own = w.walk.filter(d => d.side !== 'over').map(d => d.side === 'self' ? '@' : d), i = w.own.findIndex(d => { const q = D.parse(d.n + ' x'); return q.num > p.num || (q.num === p.num && q.let > p.let); });
        if (!off) own.splice(i < 0 ? own.length : i, 0, '@'); const L = w.walk.filter(d => !no(d)), out = w.walk.filter(d => mk(d).out !== false), sale = w.walk.filter(d => mk(d).out === false && mk(d).listed), K = w.walk.filter(d => !no(d) && know(mk(d)).length), at20 = s => W[s].walk.length;
        el.innerHTML = `<h2>The doors round it</h2><div class="ls-size" role="group" aria-label="How many doors">${[20, 30].map(s => `<button class="btn ${s === size ? 'primary' : 'ghost'}" type="button" data-lssize="${s}" aria-pressed="${s === size}">${s} doors</button>`).join('')}</div>
          ${guess ? `<p class="small ls-guess" role="status"><strong>The numbers are a guess.</strong> ${c && c.ok ? 'The council\'s list doesn\'t have this street for certain' : 'The council\'s list didn\'t answer'}, so these are counted out from number ${esc(String(p.num))}. Skip any that aren't there.</p>` : ''}${c && c.cut && !guess ? '<p class="small">The council\'s list for this street is very long, so a number or two may be missing.</p>' : ''}
          ${w.walk.length ? `<div class="ls-street"><ol aria-label="Over the road">${w.over.map(cell).join('') || '<li class="none">Nothing over the road</li>'}</ol><p class="ls-road" translate="no">${esc(p.street)}</p><ol aria-label="This side">${own.map(d => d === '@' ? home : cell(d)).join('')}</ol></div>
          <p class="small ls-key"><span class="L">This listing</span><span class="x">Leave out</span>${K.length ? '<span class="k">You know something here</span>' : ''}${sale.length ? '<span class="f">For sale too</span>' : ''}</p>` : '<p>No other doors were found on this street.</p>'}
          ${at20(size) < size ? `<p class="small">${n_(at20(size), 'door')} here: the street ends, or has gaps.</p>` : ''}
          ${out.length || sale.length || K.length ? `<div class="card tight"><h3>Before you go</h3><ul class="ls-know">${out.length ? `<li><strong>Leave out:</strong> ${out.map(d => 'No. ' + esc(d.n)).join(', ')}</li>` : ''}${sale.length ? `<li><strong>For sale too, left out:</strong> ${sale.map(d => 'No. ' + esc(d.n)).join(', ')}</li>` : ''}${K.map(d => `<li><strong>No. ${esc(d.n)}:</strong> ${know(mk(d), true).join('; ')}</li>`).join('')}</ul></div>` : ''}
          ${L.length ? `<div class="toolbar"><button class="btn primary ls-go" type="button" id="lsGo">Start knocking (${n_(L.length, 'door')})</button></div>` : w.walk.length ? '<p>There are no doors left to knock here.</p>' : ''}`;
        $$('[data-lssize]', el).forEach(b => b.addEventListener('click', () => { size = +b.dataset.lssize; draw(); const x = $(`[data-lssize="${size}"]`, el); if (x) x.focus(); }));
        const g = $('#lsGo'); if (g) g.addEventListener('click', async () => { const r = await tap(g, 'agent_door_run_start', { p: { home: h.id, size, guess, key, doors: W[size].walk.map(d => Object.assign({ a: doorA(d, p), side: d.side }, d.flats ? { flats: d.flats } : {})) } }); if (!r) return; await hold(r, null, EP); H.nav('doors/' + r.id); });
      };
      draw();
    }

    // ── a run ──
    const live = r => (r.doors || []).filter(d => d.out === false && !d.listed);
    // the database's run with what this phone holds put over it: taps that haven't gone yet, the newest at each door, and which round he is on
    // ep: signing out moves it on, so an answer still on its way then is never kept on this phone
    let EP = 0, LIVE = null; const OLD = 600000;
    const forget = async () => { EP++; LIVE = null; for (const c of await H.keep.all().catch(() => [])) await H.keep.drop(c.run.id).catch(() => {}); };
    async function over(r, was, more) { const R = Object.assign({}, r, { checked: new Date().toISOString(), round: (was && was.round) || null }), T = (await H.keep.taps()).map(c => c.p); lay(R, T.concat(more || []).filter(p => p.run === R.id)); return R; }
    async function hold(r, was, ep) { const R = await over(r, was); if (ep === EP && !R.ended_at) await H.keep.put(R); return R; }
    window.addEventListener('online', () => { if (LIVE) LIVE(); }); document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible' && LIVE) LIVE(); });
    const lay = (R, T) => R.doors.forEach(d => T.filter(t => t.door === d.a).forEach(t => { if (!d.at || new Date(t.at) >= new Date(d.at)) { d.result = t.result; d.at = t.at; } }));
    const left = R => live(R).filter(d => !d.result || (R.round && d.result === 'nobody' && new Date(d.at) < new Date(R.round)));
    async function run(id) {
      H.header('Door knocking', '', 0); H.actions(false); const at = H.at(), kept = (await H.keep.runs()).map(c => c.run).find(x => x && x.id === id); const ep = EP; let R = null, stale = false, r = null;
      if (!H.off()) { r = await Promise.race([ask('agent_door_run', { p_id: id }), wait(12000).then(() => ({ error: new TypeError('Failed to fetch') }))]); if (r.data) R = await hold(r.data, kept, ep); }
      if (!R && kept && (!r || H.netErr(r.error))) { R = kept; stale = true; lay(R, (await H.keep.taps()).map(c => c.p).filter(p => p.run === id)); } if (H.at() !== at) return;
      if (!R) { H.main().innerHTML = `<div class="view-pad ls-page" id="lsRun"><h1>Door knocking</h1><p>${esc(!r || H.netErr(r.error) ? 'This run isn\'t on this phone, so it needs signal to open.' : (r.error && r.error.message) || 'That run isn\'t here.')}</p><div class="toolbar"><button class="btn ghost" type="button" id="drAgain">Try again</button></div></div>`; $('#drAgain').addEventListener('click', () => run(id)); return; }
      if (ep !== EP) return; if (R.ended_at) H.keep.drop(id).catch(() => {});
      let cur = null; const short_ = (R.address || '').trim() || 'a listing';
      const draw = focus => {
        const L = live(R), Q = left(R), done = L.filter(d => d.result).length, d = (cur && L.find(x => x.a === cur)) || (R.ended_at ? null : Q[0]), away = L.filter(x => x.result === 'nobody'), K = d ? know(d) : [], i = d ? L.indexOf(d) : -1;
        H.main().innerHTML = `<div class="view-pad ls-page" id="lsRun"><span class="agent-flag af-plain">Only you see this</span><h1>Door knocking</h1><p class="small ls-sig">${stale === 2 && !H.off() ? `The doors to leave out couldn't be checked just now. They were last checked ${esc(H.fmtDT(R.checked))}.` : stale || H.off() ? `No signal. Taps stay on this phone and send by themselves. The doors to leave out were last checked ${esc(H.fmtDT(R.checked))}.` : 'Works with no signal.'}</p>
          <div class="mt-run" id="drBar"><span>Around <b translate="no">${esc(short_)}</b> · <span id="drN">${done} of ${L.length}</span></span>${R.ended_at ? '<span class="pill">Ended</span>' : '<span class="needbtns"><button class="btn ghost" type="button" id="drEnd">End run</button></span>'}</div>${R.guess ? '<p class="small">The numbers are a guess. Skip any that aren\'t there.</p>' : ''}
          ${d ? `<section class="card ls-door" id="drDoor" aria-label="This door"><p class="small">${d.side === 'over' ? 'Over the road' : d.side === 'self' ? 'The home that came off' : 'The listing\'s side'}${i > 0 && L[i - 1].side !== 'over' && d.side === 'over' ? ': cross over' : ''}</p><h2 tabindex="-1" id="drNo"><span class="ls-big" translate="no">${esc(d.n)}</span> ${nt(d.a.replace(/^\S+\s*/, ''))}</h2>${d.flats ? `<p class="small">${d.flats} homes share this number.</p>` : ''}${K.length ? `<p class="small ls-k">${K.join('. ')}.</p>` : ''}${d.result ? `<p class="small">Now: ${SAY[d.result]}</p>` : ''}
            <div class="ls-acts"><button class="btn primary" type="button" data-dr="talked">Talked</button><button class="btn ghost" type="button" data-dr="nobody">Nobody home</button><button class="btn ghost" type="button" data-dr="card">Left a card</button><button class="btn ghost" type="button" data-dr="skip">Skip</button></div><p class="small ls-next" role="status">Talked opens your usual chips with the house number filled in.</p></section>`
            : `<section class="card ls-door" id="drDone"><h2 tabindex="-1" id="drNo">${R.ended_at ? 'This run has ended.' : L.length ? 'That\'s every door.' : 'There are no doors left to knock here.'}</h2>${!R.ended_at && away.length ? `<p>${n_(away.length, 'door')} had nobody home.</p><div class="toolbar"><button class="btn primary" type="button" id="drRound">Go round ${away.length === 1 ? 'it' : 'those'} again</button></div>` : ''}</section>`}
          <h3>All the doors</h3><ul class="needs ls-all">${R.doors.map(x => x.out !== false || x.listed ? `<li class="no"><span class="what"><strong>${esc(x.n)}</strong></span><span class="small">${x.out !== false ? 'Leave out' : 'For sale'}</span></li>` : `<li><button type="button" class="ls-pickd" data-drpick="${esc(x.a)}"${d && x.a === d.a ? ' aria-current="true"' : ''}><strong>${esc(x.n)}</strong><span class="small">${x.side === 'over' ? 'over the road' : ''}</span><span class="ls-res ${x.result || ''}">${x.result ? SAY[x.result] : 'To do'}</span></button></li>`).join('')}</ul><div data-capbox></div></div>`;
        if (focus) { window.scrollTo({ top: 0 }); const x = $('#drNo'); if (x) x.focus({ preventScroll: true }); }
      };
      draw(); H.top(); const page = () => !!$('#lsRun') && H.at() === at && ep === EP;
      // who to leave out may have changed since these doors were drawn. So it is asked again when the signal comes back, when he looks at the page again, and before the next door once
      // the last answer is ten minutes old (with no answer, not again for a minute). mine: the taps made here, so an answer that left the database before a tap got there never takes it off
      let busy = false, asking = null, again = false, tried = 0; const mine = [];
      const ask2 = () => asking || (asking = (async () => {
        tried = Date.now(); (await H.keep.taps()).forEach(c => mine.push(c.p));
        const x = await Promise.race([ask('agent_door_run', { p_id: id }), wait(8000).then(() => ({ error: new TypeError('Failed to fetch') }))]); if (!page()) return;
        if (!x.data) { stale = H.netErr(x.error) ? 1 : 2; return; }
        const N = await over(x.data, R, mine); if (!page()) return; R = N; stale = false; if (R.ended_at) { cur = null; await H.keep.drop(id).catch(() => {}); } else await H.keep.put(R);
      })().finally(() => { asking = null; }));
      const look = async () => {
        if (!page()) { if (LIVE === look) LIVE = null; return; } if (H.off() || R.ended_at) return; if (busy) { again = true; return; }
        const was = (left(R)[0] || {}).a; await ask2(); if (!page()) return; if (busy) { again = true; return; }
        const e = document.activeElement, k = e && e.closest('#lsRun') ? (e.dataset.dr ? `[data-dr="${e.dataset.dr}"]` : e.dataset.drpick ? `[data-drpick="${CSS.escape(e.dataset.drpick)}"]` : e.id ? '#' + e.id : '') : ''; draw(); const f = k && $(k); if (f) f.focus({ preventScroll: true });
        if (!cur && was && (left(R)[0] || {}).a !== was && live(R).every(x => x.a !== was)) toast('The doors to leave out have changed.');
      };
      LIVE = look;
      const fresh = async () => { if (H.off() || R.ended_at || Date.now() - new Date(R.checked) < OLD || Date.now() - tried < 60000) return; const n = $('#lsRun .ls-next'); if (n) n.textContent = 'Checking the next door...'; await ask2(); };
      const turn = async f => { busy = true; try { await f(); } finally { busy = false; if (again) { again = false; look(); } } };
      const main = $('#main'); if (run.on) main.removeEventListener('click', run.on);
      main.addEventListener('click', run.on = async e => {
        if (!page()) return;
        const b = e.target.closest('button'); if (!b || busy) return;
        if (b.dataset.drpick) return turn(async () => { await fresh(); if (!page()) return; cur = R.ended_at ? null : b.dataset.drpick; draw(true); });
        if (b.id === 'drRound') return turn(async () => { R.round = new Date().toISOString(); await H.keep.put(R); await fresh(); if (page()) draw(true); });
        if (b.id === 'drEnd') { if (H.off()) return atBtn(b, 'Ending it needs signal. It waits here until then.', 'err'); const x = await tap(b, 'agent_door_run_end', { p_id: id }); if (!x) return; R.ended_at = new Date().toISOString(); await H.keep.drop(id); toast('Run ended.'); if (page()) H.nav('listings/runs'); return; }
        const what = b.dataset.dr; if (!what) return; const L = live(R), d = (cur && L.find(x => x.a === cur)) || left(R)[0]; if (!d) return;
        return turn(async () => { const t = { key: crypto.randomUUID(), run: id, door: d.a, result: what, at: new Date().toISOString() }; if (what === 'talked') t.met_key = crypto.randomUUID();
          d.result = what; d.at = t.at; cur = null; mine.push(t); await H.keep.put(R); await H.keep.tap(t, [d.a, R.suburb].filter(Boolean).join(', '));
          if (what === 'talked') { const m = D.parse(d.a); return H.meet([m.street, R.suburb].filter(Boolean).join(', '), { no: m.n, key: t.met_key, run: id }); }
          await fresh(); if (page()) draw(true);
        });
      });
    }

    // ── his runs, and is it working ──
    const runsHTML = d => { const w = d.working || {}, L = d.runs || [], line = (k, v) => `<li><span class="sec-k">${k}</span><span class="sec-v">${+v || 0}</span></li>`;
      return `<div class="card tight"><h2>Last 90 days</h2><ul class="sec-l" id="lsWork">${line('New listings knocked around', w.listings)}${line('Doors knocked', w.doors)}${line('People you talked to', w.talked)}${line('New leads', w.leads)}${line('Came on the market since, at a door you knocked', w.came_on)}</ul></div>
        ${L.length ? `<div class="card tight"><ul class="needs" id="lsRuns">${L.map(r => `<li><div class="what"><strong>${plink('doors/' + r.id, nt([r.address || 'A listing', r.suburb].filter(Boolean).join(', ')))}</strong><span class="small">${esc(day(r.started_at))} · ${n_(r.done, 'door')}${r.talked ? ` · talked to ${r.talked}` : ''}</span></div>${r.ended_at ? '' : `<span class="needbtns">${plink('doors/' + r.id, 'Carry on', 'btn primary')}</span>`}</li>`).join('')}</ul></div>` : '<div class="card note tight"><p class="small">No runs yet. Open a new listing and tap Start knocking.</p></div>'}`; };
    return { home, list: t => list(t), one, run, forget };
  };
})();
