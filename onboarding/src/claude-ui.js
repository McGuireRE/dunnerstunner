// Tell Claude, Tim's side (111; onboarding/TELL-CLAUDE-PLAN.md): what Claude filed, on Home and on the page it was filed on, each with Undo; what
// waits for his yes; the page where he connects Claude and turns it off; and the photo link's landing. The rules are the database's: this page only
// shows what it says and passes his tap on. Claude's words are shown as plain text, never as anything else.
//   const CLU = window.CLAUDEUI(H)
//     .home(counted)          reads and draws Home's two parts (#pClaudeW, #pClaude), and says how many wait. Never waited on by the rest of the page
//     .slot(kind, id)         the "From Claude" part of a person's, home's or lead's page: empty and hidden until .about finds something
//     .about(redraw)          fills the slot on the page now; redraw(words) draws the page again after an Undo that changes it
//     .tags()                 the mark beside a next step that came from Claude, wherever a goal is open
//     .view(connect, state)   the page "Claude": connect is there only when Claude sent him here to approve it
//     .photos(id, name)       the card at the top of a home opened from Claude's photo link
(function () {
  const CALLBACK = 'https://claude.ai/api/mcp/auth_callback', CONNECTORS = 'https://claude.ai/customize/connectors';
  window.CLAUDEUI = function (H) {
    const { $, $$, esc, sb, atBtn, toast, plink, okId } = H;
    const n_ = (n, one, many) => `${n} ${n === 1 ? one : many || one + 's'}`, pill = '<span class="pill cl-tag">From Claude</span>';
    const KIND = { note: 'Note', contact: 'Added', step: 'Next step', lead: 'New lead', entry: 'Diary entry', ask: 'Request', listings: 'New listings' };
    const HOW = { call: 'Phone call', meeting: 'Meeting', sms: 'Text', email: 'Email', open_home: 'Open home', door_knock: 'Door knock', letter: 'Letter', direct_message: 'Direct message', note: 'Note', other: 'Note' };
    const why = e => H.netErr(e) ? 'Not saved. Check you have signal, then try again.' : (e && e.message) || 'Not saved. Try again.';
    // null: no answer, or a database without 111. Then nothing of this shows, and the rest of the page is as it was
    async function read(name, args) { try { const { data, error } = await sb.rpc(name, args || {}); if (error) { H.refused(error); return null; } return data || null; } catch (_) { return null; } }
    async function tap(b, name, args) {
      b.disabled = true; atBtn(b, 'Saving...', 'busy'); let r; try { r = await sb.rpc(name, args); } catch (e) { r = { error: e }; } b.disabled = false;
      if (r.error || !r.data) { H.refused(r.error); atBtn(b, why(r.error), 'err'); return null; } atBtn(b, ''); return r.data;
    }
    // who and where: each once, the person first, each a link to their page
    const TO = { person: 'people/', property: 'properties/', lead: 'leads/' };
    const about = f => { const A = (f.about || []).filter(x => String(x.name || '').trim()), seen = new Set(); return ['person', 'property', 'lead'].flatMap(k => A.filter(x => x.kind === k)).filter(x => !seen.has(x.name) && seen.add(x.name)); };
    const aboutHTML = f => about(f).map(x => okId(x.id) && TO[x.kind] ? plink(TO[x.kind] + x.id, `<span translate="no">${esc(x.name)}</span>`) : `<span translate="no">${esc(x.name)}</span>`).join(', ');
    const dayTxt = d => d ? H.shortDay(d + 'T12:00:00+12:00') : '', due = f => f.kind === 'step' && (f.detail || {}).due_on ? ` · ${esc(dayTxt(f.detail.due_on))}` : '';
    const words = t => `<span class="cl-w" translate="no">${esc(t)}</span>`;
    const undoRow = (f, who) => `<li data-cl="${esc(f.id)}"${f.state === 'undone' ? ' class="cl-un"' : ''}><div class="what"><strong>${KIND[f.kind] || 'Note'}${due(f)}</strong>${words(f.words)}${who ? `<span class="small">${aboutHTML(f)}</span>` : ''}</div><span class="needbtns">${f.state === 'undone' ? '<span class="small">Undone</span><button class="btn ghost" type="button" data-clback>Put back</button>' : '<button class="btn ghost" type="button" data-clundo>Undo</button>'}</span></li>`;

    // ── Home ──
    let HOME = null, SEQ = 0; const EDIT = new Map(), SURE = new Map();   // EDIT: an entry he is changing, by id, so a redraw never loses it. SURE: a change the database asked about first
    async function home(counted) {
      const s = ++SEQ, d = await read('agent_claude_home'); if (s !== SEQ || !$('#pClaudeW')) return;
      HOME = d && Array.isArray(d.waiting) && Array.isArray(d.today) ? d : { waiting: [], today: [] };
      home.counted = counted; await reach(HOME.waiting); if (s === SEQ && $('#pClaudeW')) draw();
    }
    // a message is his to send, from his own phone: the number or address on their record now, and only where the portal would offer it anyway
    const SEND = new Map();
    async function reach(list) {
      await Promise.all(list.filter(f => f.kind === 'ask' && (f.detail || {}).what === 'message' && okId(f.detail.person)).map(async f => {
        const id = f.detail.person, [c, r] = await Promise.all([read('agent_person_get', { p_contact: id }), read('agent_person_reach', { p_contact: id })]), text = f.detail.how === 'text';
        if (!c || !r) return SEND.set(f.id, { say: 'Their details didn\'t load. Try again when you have signal.' });
        const no = new Set(r.text_no || []), ms = (c.methods || []).filter(m => text ? ['mobile', 'phone'].includes(m.kind) && !no.has(m.id) : m.kind === 'email').sort((a, b) => (b.is_primary ? 1 : 0) - (a.is_primary ? 1 : 0)), m = ms[0];
        SEND.set(f.id, !r.ok || (!text && !r.email) ? { say: 'They have asked not to be contacted, so there is no button to send it.' } : !m ? { say: text ? 'There is no mobile to text on their record.' : 'There is no email on their record.' }
          : { to: m.value, href: text ? `sms:${H.nzIntl(m.value)}?&body=${encodeURIComponent(f.words)}` : `mailto:${encodeURIComponent(m.value).replace(/%40/g, '@')}?body=${encodeURIComponent(f.words)}` }); }));
    }
    const ASK = { remove_contact: ['Yes, remove it', 'Keep both', 'Removed.'], change_contact: ['Yes, change it', 'Keep it as it is', 'Changed.'], change_step: ['Yes, change it', 'Keep the old one', 'Next step changed.'], message: ['I\'ve sent it', 'Don\'t send it', 'Ticked off.'], other: ['Done', 'Leave it', 'Ticked off.'] };
    function waitHTML(f) {
      const d = f.detail || {}, who = aboutHTML(f);
      if (f.kind === 'entry') { const ed = EDIT.get(f.id);
        return `<li class="cl-wait" data-cl="${esc(f.id)}"><div class="what"><strong>Diary entry to check</strong><span class="small">${esc(HOW[d.how] || 'Note')}${who ? ' with ' + who : ''}${d.on ? ' · ' + esc(dayTxt(d.on)) : ''}</span>
          ${ed == null ? words(f.words) : `<label class="sr" for="clE-${esc(f.id)}">The entry</label><textarea id="clE-${esc(f.id)}" rows="5" maxlength="10000">${esc(ed)}</textarea>`}${d.step ? `<span class="small">Next step: <span translate="no">${esc(d.step.title)}</span>, ${esc(dayTxt(d.step.due_on))}</span>` : ''}</div>
          <span class="needbtns"><button class="btn primary" type="button" data-clyes>${ed == null ? 'Keep it' : 'Save and keep it'}</button>${ed == null ? '<button class="btn ghost" type="button" data-cledit>Change it</button>' : ''}<button class="btn link" type="button" data-clno>Leave it out</button></span></li>`; }
      const a = ASK[d.what] || ASK.other, S = SEND.get(f.id), sure = SURE.get(f.id);
      const h = d.what === 'message' ? (d.how === 'text' ? 'Text to send' : 'Email to send') : d.what === 'change_step' ? 'Change the next step?' : d.what === 'other' ? 'Claude is asking' : '';
      return `<li class="cl-wait" data-cl="${esc(f.id)}"><div class="what">${h ? `<strong>${h}</strong>${words(f.words)}` : `<strong translate="no">${esc(f.words)}</strong>`}${d.what === 'change_step' && d.due_on ? `<span class="small">For ${esc(dayTxt(d.due_on))}.${d.was && d.was.title ? ` It takes the place of <span translate="no">${esc(d.was.title)}</span>, ${esc(dayTxt(d.was.due_on))}.` : ''}</span>` : ''}${who ? `<span class="small">${d.what === 'message' ? 'To ' : ''}${who}${S && S.to ? `, <span translate="no">${esc(S.to)}</span>` : ''}</span>` : ''}${S && S.say ? `<span class="small">${esc(S.say)}</span>` : ''}${sure ? `<span class="small cl-sure" role="status">${esc(sure)}</span>` : ''}</div>
        <span class="needbtns">${S && S.href ? `<a class="btn primary" href="${esc(S.href)}" data-clsend>${d.how === 'text' ? 'Open the text' : 'Open the email'}</a>` : ''}<button class="btn ${S && S.href ? 'ghost' : 'primary'}" type="button" data-clyes>${sure ? 'Change it anyway' : a[0]}</button><button class="btn ghost" type="button" data-clno>${a[1]}</button></span></li>`;
    }
    function draw() {
      const w = $('#pClaudeW'), t = $('#pClaude'), W = HOME.waiting, T = HOME.today, names = [...new Set(T.filter(f => f.state !== 'undone').map(f => (about(f)[0] || {}).name).filter(Boolean))];
      const had = document.activeElement && (w.contains(document.activeElement) || t.contains(document.activeElement));
      w.innerHTML = W.length ? `<div class="card tight"><ul class="needs">${W.map(waitHTML).join('')}</ul></div>` : '';
      t.innerHTML = T.length ? `<h3 id="d-claude" tabindex="-1">From Claude today</h3><div class="card tight">${names.length ? `<p class="small cl-names" translate="no">${esc(names.length > 4 ? names.slice(0, 3).join(', ') + ' and ' + (names.length - 3) + ' more' : names.length > 1 ? names.slice(0, -1).join(', ') + ' and ' + names[names.length - 1] : names[0])}</p>` : ''}<ul class="needs">${T.slice(0, 6).map(f => undoRow(f, true)).join('')}</ul>${T.length > 6 ? `<details class="cl-more"><summary>${T.length - 6} more</summary><ul class="needs">${T.slice(6).map(f => undoRow(f, true)).join('')}</ul></details>` : ''}</div>` : '';
      w.onclick = onWait; w.oninput = e => { const li = e.target.closest('[data-cl]'); if (li && e.target.tagName === 'TEXTAREA') EDIT.set(li.dataset.cl, e.target.value); };
      t.onclick = e => undoTap(e, (f, was) => { HOME.today = HOME.today.filter(x => x.id !== f.id); if (f.state === 'waiting') HOME.waiting.push(f); else HOME.today.splice(was, 0, f); draw(); }, HOME.today);
      if (home.counted) home.counted(W.length); if (had) { const h = $('#d-claude') || $('#d-needs'); if (h) h.focus({ preventScroll: true }); }
    }
    async function onWait(e) {
      const b = e.target.closest('button'), li = b && b.closest('[data-cl]'), id = li && li.dataset.cl, f = li && HOME.waiting.find(x => x.id === id); if (!f) return;
      if ('cledit' in b.dataset) { EDIT.set(id, f.words); draw(); const x = $('#clE-' + CSS.escape(id)); if (x) x.focus(); return; }
      const yes = 'clyes' in b.dataset; if (!yes && !('clno' in b.dataset)) return;
      const ed = EDIT.get(id), p = f.kind === 'entry' ? (ed != null ? { words: ed } : {}) : SURE.has(id) ? { confirm: true } : {};
      if (yes && ed != null && !ed.trim()) return atBtn(b, 'Write a few words first.', 'err');
      const r = await tap(b, yes ? 'agent_claude_yes' : 'agent_claude_no', yes ? { p_id: id, p } : { p_id: id }); if (!r) return;
      if (yes && r.needs_confirm) { SURE.set(id, 'They sign in with this email, so their own pages here would move to the new one.'); if ($('#pClaudeW')) draw(); return; }
      H.gone(li); EDIT.delete(id); SURE.delete(id); HOME.waiting = HOME.waiting.filter(x => x.id !== id);
      toast(!yes ? (f.kind === 'entry' ? 'Left out of the Diary.' : 'Left as it was.') : f.kind === 'entry' ? 'Kept in the Diary.' : (ASK[(f.detail || {}).what] || ASK.other)[2]);
      if (yes && f.kind === 'entry') H.diary(); if ($('#pClaudeW')) draw();
    }
    async function undoTap(e, done, list) {
      const b = e.target.closest('[data-clundo], [data-clback]'), li = b && b.closest('[data-cl]'); if (!li) return; const back = 'clback' in b.dataset, was = Math.max(0, list.findIndex(x => x.id === li.dataset.cl));
      const r = await tap(b, 'agent_claude_undo', { p_id: li.dataset.cl, p_back: back }); if (!r) return; toast(back ? 'Put back.' : 'Undone.'); if (li.isConnected) done(r, was);
    }

    // ── on a person's, home's or lead's page ──
    let STEPS = [];
    const slot = (kind, id, bare) => okId(id) ? `<section class="${bare ? 'cl-slot' : 'card tight cl-slot'} no-print" data-clabout="${kind}:${esc(id)}" hidden></section>` : '';
    async function aboutPage(redraw) {
      const el = $('#main [data-clabout]'); STEPS = []; if (!el) return; const [kind, id] = el.dataset.clabout.split(':'), all = await read('agent_claude_about', { p_kind: kind, p_id: id }); if (!el.isConnected || !Array.isArray(all)) return;
      STEPS = all.filter(f => f.kind === 'step' && f.state === 'in').map(f => (f.made || {}).task).filter(Boolean); tags();
      let L = all.filter(f => f.state === 'in' && ['note', 'contact', 'step', 'lead'].includes(f.kind));
      const when = f => { const other = about(f).filter(x => x.id !== id && x.kind !== 'lead'); return undoRow(f).replace('</div><span class="needbtns">', `<span class="small">${esc(H.fmtDT(f.at))}${other.length ? ' · ' + other.map(x => `<span translate="no">${esc(x.name)}</span>`).join(', ') : ''}</span></div><span class="needbtns">`); };
      const paint = () => { el.hidden = !L.length; el.innerHTML = !L.length ? '' : `<h2>From Claude</h2><ul class="needs">${L.slice(0, 5).map(when).join('')}</ul>${L.length > 5 ? `<details class="cl-more"><summary>${L.length - 5} earlier</summary><ul class="needs">${L.slice(5).map(when).join('')}</ul></details>` : ''}`; };
      paint(); el.onclick = e => undoTap(e, f => { L = L.filter(x => x.id !== f.id); STEPS = STEPS.filter(x => x !== (f.made || {}).task); paint(); if (f.kind !== 'note' && redraw) redraw(true); }, L);
    }
    function tags() { $$('#main [data-step]').forEach(v => { const on = !!v.dataset.step && STEPS.includes(v.dataset.step), t = $('.cl-tag', v); if (on && !t) v.insertAdjacentHTML('beforeend', ' ' + pill); else if (!on && t) t.remove(); }); }

    // ── the page "Claude" ──
    const LIMITS = `<div class="card tight cl-can"><h2>What Claude can do</h2><ul><li>Add notes, phone numbers, emails, next steps and new leads. Each one has an Undo.</li><li>Put Diary entries and requests on your Home, where they wait for your yes.</li><li>File the new homes in your listing alert emails. Undo takes that email's homes off again.</li><li>Look up people's names and homes' addresses, so it files things in the right place. If someone isn't a lead, it's told only their name, whether they're marked do not contact or archived, and their home if two people share that name. If you give it a number or email, it's told if that's already on someone.</li><li>Read an open lead's basics back to you: name, address, phone, email, last note and next step. On a lead Claude started, it reads back only the phone and email you gave it, unless you have your own lead open for that person.</li></ul>
      <h2>What it can't do</h2><p>Send, sign, seal, delete or replace anything, or open the rest of the portal.</p></div>`;
    const b64 = a => btoa(String.fromCharCode(...a)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    function viewAsk(challenge, state) {
      const back = q => { const u = new URL(CALLBACK); Object.entries(q).forEach(([k, v]) => u.searchParams.set(k, v)); if (state) u.searchParams.set('state', state); return u.href; };
      H.main().innerHTML = `<div class="view-pad cl-page" id="clAsk"><h1>Connect Claude</h1><p class="lede">Only approve this if you just tapped Connect in Claude.</p>${LIMITS}
        <p>Anyone using your Claude account could look those up and add things. It stays connected until you turn it off here.</p><p class="small" id="clTakes" hidden>This takes over from the connection you have now.</p>
        <div class="toolbar"><button class="btn primary" type="button" id="clYes">Approve</button><button class="btn ghost" type="button" id="clNot">Not now</button></div></div>`;
      H.top(); read('agent_claude_state').then(s => { const x = $('#clTakes'); if (x && s && s.on) x.hidden = false; });
      const leave = (u, say) => { H.setAddr('claude', 'replace'); H.main().innerHTML = `<div class="view-pad cl-page" id="clGone"><h1>${say}</h1><p>Taking you back to Claude.</p><p><a href="${esc(u)}">Tap here if it doesn't open</a></p></div>`; H.go(u); };
      $('#clNot').addEventListener('click', () => leave(back({ error: 'access_denied' }), 'Not connected'));
      $('#clYes').addEventListener('click', async e => {   // the code goes to Claude in the address; the database is given only its print
        const code = b64(crypto.getRandomValues(new Uint8Array(32))), print = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(code))), x => x.toString(16).padStart(2, '0')).join('');
        if (await tap(e.target, 'agent_claude_approve', { p: { redirect: CALLBACK, challenge, print } })) leave(back({ code }), 'Approved'); });
    }
    async function view(challenge, state) {
      H.header('Claude', '', 0); H.actions(false); if (challenge) return viewAsk(challenge, state); const at = H.at();
      H.main().innerHTML = '<div class="loading">Loading...</div>'; const s = await read('agent_claude_state'); if (H.at() !== at) return;
      if (!s) { H.main().innerHTML = '<div class="view-pad cl-page" id="clPage"><h1>Claude</h1><p>This page didn\'t load. Check you have signal, then try again.</p><div class="toolbar"><button class="btn ghost" type="button" id="clAgain">Try again</button></div></div>'; $('#clAgain').addEventListener('click', () => view()); return; }
      const k = s.week || {}, row = (t, v) => `<li><span class="sec-k">${t}</span><span class="sec-v">${v}</span></li>`, more = [['contact', 'Numbers and emails'], ['entry', 'Diary entries'], ['ask', 'Requests']].filter(x => +k[x[0]]);
      const how = `<ol class="cl-how"><li>On a computer, open <a href="${CONNECTORS}" target="_blank" rel="noopener">Claude's connectors page</a>.</li><li>If "Portal" is there, tap Connect. If it isn't, add a custom connector with the name Portal and this address:<span class="cl-url"><code translate="no">${esc(H.address)}</code><button class="btn ghost" type="button" id="clCopy">Copy</button></span></li><li>It brings you back here to approve it. After that it works on your phone too.</li></ol>`;
      H.main().innerHTML = `<div class="view-pad cl-page" id="clPage"><h1>Claude</h1><p class="lede">Tell Claude about a person, a home or a lead, and it files it here for you.</p>
        <section class="card tight"><ul class="sec-l"><li><span class="sec-k">Connection</span><span class="sec-v"><span class="pill${s.on ? ' okp' : ''}" id="clOn">${s.on ? 'Connected' : 'Off'}</span></span></li>
          ${s.on ? row('Connected since', esc(H.fmtDT(s.since))) + row('Last used', s.last_used_at ? esc(H.fmtDT(s.last_used_at)) : 'Not yet') : s.off_at ? row('Turned off', esc(H.fmtDT(s.off_at))) : ''}</ul>
          ${s.on ? '<div class="toolbar"><button class="btn ghost" type="button" id="clOff">Turn off</button></div><p class="small">Turning it off ends it at once. Everything already filed stays.</p>' : `<h2>${s.off_at ? 'Turn it on again' : 'Turn it on'}</h2>${s.off_why === 'reused' ? '<p class="small">It was turned off by itself, because an old pass was used again. That can mean someone copied it.</p>' : ''}${how}`}</section>
        <section class="card tight"><h2>This week</h2><ul class="sec-l" id="clWeek">${row('Notes', +k.note || 0)}${row('Next steps', +k.step || 0)}${row('Leads', +k.lead || 0)}${more.map(x => row(x[1], +k[x[0]])).join('')}${row('Undone', +k.undone || 0)}</ul></section>${LIMITS}</div>`;
      const off = $('#clOff'); if (off) off.addEventListener('click', async () => { if (off.dataset.sure !== '1') { off.dataset.sure = '1'; off.textContent = 'Tap again to turn it off'; return; } if (await tap(off, 'agent_claude_off', {})) { toast('Claude is off.'); view(); } });
      const cp = $('#clCopy'); if (cp) cp.addEventListener('click', async () => { try { await navigator.clipboard.writeText(H.address); atBtn(cp, 'Copied.', 'ok'); } catch (_) { atBtn(cp, 'Press and hold the address to copy it.', 'err'); } });
      H.top();
    }

    // ── the photo link ──
    function photos(id, name) {
      const pg = $('#main .view-pad'); if (!pg || !okId(id)) return;
      pg.insertAdjacentHTML('afterbegin', `<section class="card tight cl-photos no-print" id="clPhotos"><h2>Photos for <span translate="no">${esc(name || 'this home')}</span></h2><div class="toolbar"><label class="btn primary file-btn">Choose photos<input type="file" accept="image/*" multiple data-nodirty id="clPick"></label></div><p class="small" id="clPicked" role="status">They stay private until you share them.</p></section>`);
      let n = 0; $('#clPick').addEventListener('change', async e => { const files = Array.from(e.target.files || []); e.target.value = ''; if (!files.length) return; const say = t => { const x = $('#clPicked'); if (x) x.textContent = t; };
        say('Getting them ready...'); const r = await H.addPhotos(files, id); n += r.added;
        say(`${n ? `${n_(n, 'photo')} added${navigator.onLine === false ? '. They send when the signal returns' : ''}. Private until you share them.` : ''}${r.refused.length ? ` ${n_(r.refused.length, 'file')} couldn't be added.` : ''}`.trim()); });
      H.top();
    }
    return { home, slot, about: aboutPage, tags, view, photos, waiting: () => HOME ? HOME.waiting.length : 0 };
  };
})();
