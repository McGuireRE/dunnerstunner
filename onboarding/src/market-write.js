// Tim's side of the Dunedin market report (140): the report's own page at /market-report/#write, for someone signed in to the portal on this address.
// It is the quiet list page's way of knowing him (quiet/ql.js): the same kept sign-in, the same lock and the same sign-in code (lock-core.js), and the
// database decides (is_agent). No sign-in, or a code still due: it says to open the portal first.
//   his words   a box at each place. They save as he types (agent_market_report_note), for his eyes only. "Show readers these words" puts exactly what
//               is in the box on the report (agent_market_report_show). Words changed on another screen are never written over: he picks.
//   the switches   the link (on, off, copy, a new one) and whether it shows in the dunnerstunner report (agent_market_report_link)
(function () {
  'use strict';
  const PORTAL = 'https://portal.dunnerstunner.co.nz/', ASK = { open: 'Your opening words. What should someone thinking of selling take from this year?', year: 'What did you see on the ground this year that the figures don’t show?', kinds: 'Who’s buying which homes? What’s in demand, and what’s slow?', features: 'What’s worth doing before selling, and what isn’t?', places: 'Which suburbs are you watching, and why?', time: 'What makes the difference between a quick sale and a slow one?', end: 'Your sign-off. Why talk to you first?' };
  const script = src => new Promise((ok, no) => { const s = document.createElement('script'); s.src = src; s.onload = ok; s.onerror = () => no(new Error('no script')); document.head.appendChild(s); });
  let H, sb, W = null, reading = false; const S = {};   // S[place] = { draft: what the database last had, shown, text: what is in the box, busy, t, other }

  async function start(h) {
    H = h; const first = () => h.plain('Open the portal first', 'Your words open once you’re signed in to the portal on this phone. Then come back to this page.', `<p><a class="btn" href="${PORTAL}">Open the portal</a></p>`);
    const wrong = () => h.plain('Something went wrong', 'Check your connection, then try again.', '<p><button class="btn" type="button" onclick="location.reload()">Try again</button></p>');
    try { if (!window.supabase) await script(h.C.sbjs); if (!window.MRELOCK) await script(h.C.lock); } catch (_) { return wrong(); }
    sb = window.supabase.createClient(h.C.url, h.C.key); const { data } = await sb.auth.getSession(), ses = data && data.session, LK = window.MRELOCK;
    if (!ses || LK.codeDue(ses)) return first();
    const stored = () => { try { return !!localStorage.getItem(sb.auth.storageKey); } catch (_) { return false; } };
    const r = await sb.rpc('agent_market_report'); if (r.error) return /Not allowed|JWT/i.test(r.error.message) ? first() : wrong();
    LK.start({ who: String(ses.user.email || '').toLowerCase(), session: ses, offer: false, toast: () => { }, leave: () => location.reload(), gone: () => setTimeout(() => { if (!stored()) location.reload(); }, 1200), signOut: async () => { try { await sb.auth.signOut({ scope: 'local' }); } catch (_) { } } });
    W = r.data; Object.keys(W.notes).forEach(k => { S[k] = Object.assign({ text: W.notes[k].draft }, W.notes[k]); });
    bar(); try { h.draw({ figures: W.figures, contact: W.contact }); } catch (e) { console.error(e); return h.plain('The figures aren’t ready', 'Please try again in a few minutes. The switches above still work.'); } h.$('ask').disabled = true; boxes();   // the switches first: he can always turn it off
    addEventListener('beforeunload', e => { if (Object.values(S).some(s => s.text !== s.draft)) { e.preventDefault(); e.returnValue = ''; } });
    // leaving the app saves at once; the section links keep #write, so a reload comes back here
    document.addEventListener('visibilitychange', () => { if (document.hidden) Object.keys(S).forEach(save); }); addEventListener('hashchange', () => { if (location.hash !== '#write') history.replaceState(null, '', '#write'); });
    addEventListener('online', () => Object.keys(S).forEach(save));
  }

  /* ───────── the switches ───────── */
  const link = () => 'https://portal.dunnerstunner.co.nz/market/' + W.code;
  function bar(said) {
    const { $, esc } = H, b = $('tbar'); b.hidden = false;
    b.innerHTML = `<div class="wrap"><p class="tl"><b>Only you see this.</b> ${reading ? 'This is how a reader sees it.' : 'Write in the dashed boxes. Readers see your words once you show them.'} <button type="button" id="tread">${reading ? 'Back to writing' : 'See it as a reader'}</button></p>`
      + (reading ? '' : `<div class="tsw"><label><input type="checkbox" id="tjoin"${W.in_report ? ' checked' : ''}> Show it in the dunnerstunner report, as “dunnerstunner sales analysis”</label><label><input type="checkbox" id="ton"${W.on ? ' checked' : ''}> The link for sellers is on</label></div>`
        + (W.on ? `<p class="tl"><span class="lk">${esc(link())}</span> <button type="button" id="tcopy">Copy link</button> <button type="button" id="tnew">Make a new link</button></p>` : ''))
      + `<p class="tl" role="status" id="tsaid">${esc(said || '')}</p></div>`;
    $('tread').addEventListener('click', () => { reading = !reading; bar(); boxes(); });
    if (reading) return;
    const go = async (act, words) => { const r = await sb.rpc('agent_market_report_link', { p_do: act }); if (r.error) return bar('That didn’t save. Please try again.'); Object.assign(W, { code: r.data.code, on: r.data.on, in_report: r.data.in_report }); bar(words); };
    $('tjoin').addEventListener('change', e => go(e.target.checked ? 'join' : 'part', e.target.checked ? 'It’s in the dunnerstunner report now.' : 'It’s out of the dunnerstunner report.'));
    $('ton').addEventListener('change', e => go(e.target.checked ? 'on' : 'off', e.target.checked ? 'The link is on.' : 'The link is off. Anyone who opens it is told it isn’t working.'));
    if ($('tcopy')) { $('tcopy').addEventListener('click', async () => { try { await navigator.clipboard.writeText(link()); $('tsaid').textContent = 'Copied.'; } catch (_) { $('tsaid').textContent = 'Press and hold the link to copy it.'; } });
      // asked once more on the page itself: everyone who has the old link loses it
      $('tnew').addEventListener('click', e => { const t = e.currentTarget; if (t.dataset.sure) return go('new', 'That’s the new link. The old one has stopped working.'); t.dataset.sure = '1'; t.textContent = 'Yes, stop the old link'; $('tsaid').textContent = 'Anyone you sent the old link to won’t be able to open it.'; }); }
  }

  /* ───────── his words ───────── */
  function boxes() {
    const { $, esc } = H;
    if (reading) { const v = {}; Object.keys(S).forEach(k => { v[k] = { text: S[k].shown, on: S[k].shown_at ? new Date(S[k].shown_at).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) : '' }; }); return H.drawNotes(v); }
    const pic = H.pic(W.contact);
    document.querySelectorAll('[data-note]').forEach(box => { const k = box.dataset.note, s = S[k]; box.hidden = false; if (box.parentElement.hasAttribute('data-wrapnote')) box.parentElement.hidden = false;
      box.innerHTML = `<div class="note${pic ? '' : ' nopic'}">${pic ? `<img src="${esc(pic)}" alt="" width="64" height="64">` : ''}<div><p class="who">Your view</p><textarea id="n-${k}" aria-label="Your words here" maxlength="4000" placeholder="${esc(ASK[k])}"></textarea><p class="st" id="s-${k}" role="status"></p><p class="ac"><button class="btn ghost" type="button" id="b-${k}"></button></p></div></div>`;
      const t = $('n-' + k); t.value = s.text; say(k);
      t.addEventListener('input', () => { s.text = t.value; clearTimeout(s.t); say(k); s.t = setTimeout(() => save(k), 700); });
      $('b-' + k).addEventListener('click', () => show(k)); });
  }
  const stale = s => s.shown.trim() && s.shown_at && s.shown_at.slice(0, 7) < new Date(Date.now() - 864e5 / 2).toISOString().slice(0, 7);
  function say(k, words) {
    const s = S[k], e = H.$('s-' + k), b = H.$('b-' + k); if (!e) return; const same = s.text.trim() === s.shown.trim();
    e.textContent = words || (s.other != null ? '' : s.text !== s.draft ? 'Saving' : same ? (s.shown.trim() ? 'Readers see these words.' + (stale(s) ? ' The figures have moved on a month since, so check they still fit.' : '') : '') : s.shown.trim() ? 'Saved. Readers still see your earlier words.' : 'Saved. Readers don’t see this yet.');
    b.hidden = same || s.other != null; b.textContent = s.text.trim() ? 'Show readers these words' : 'Take my words off the report';
    if (s.other != null) { e.innerHTML = 'These words were changed on another screen. <button type="button" class="lnk" data-a="mine">Keep what’s here</button> <button type="button" class="lnk" data-a="other">Use the other words</button>';
      e.querySelectorAll('button').forEach(x => x.addEventListener('click', () => { s.draft = s.other; if (x.dataset.a === 'other') { s.text = s.other; H.$('n-' + k).value = s.text; } s.other = null; say(k); save(k); })); }
  }
  // one save at a time for each box, always with what is in it now. Gives true once the database has exactly that
  async function save(k) {
    const s = S[k]; clearTimeout(s.t); if (s.busy) { await s.busy; return s.text === s.draft || save(k); } if (s.text === s.draft) return true; if (s.other != null) return false;
    const text = s.text; let r; s.busy = (async () => { try { r = await sb.rpc('agent_market_report_note', { p_place: k, p_text: text, p_was: s.draft }); } catch (e) { r = { error: e }; } })(); await s.busy; s.busy = null;
    if (r.error) { say(k, 'Not saved yet. Trying again.'); s.t = setTimeout(() => save(k), 4000); return false; }
    if (r.data.ok !== true) { s.other = r.data.draft; say(k); return false; }
    s.draft = text; say(k); return s.text === text || save(k);
  }
  async function show(k) {
    const s = S[k], b = H.$('b-' + k); b.disabled = true;
    if (await save(k)) { const text = s.text; let r; try { r = await sb.rpc('agent_market_report_show', { p_place: k, p_text: text }); } catch (e) { r = { error: e }; }
      if (r.error) say(k, 'That didn’t go. Please try again.'); else if (r.data.ok !== true) { s.other = r.data.draft; say(k); } else { s.shown = text; s.shown_at = new Date().toISOString(); say(k); } }
    b.disabled = false;
  }
  window.MRW = { start };
})();
