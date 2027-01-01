// The sale texts' own form (078, onboarding/TEXT-SIGNUP-PLAN.md), built by build.py into the Dunedin Sales Report and the sale texts' page
// (sale-texts/). window.TXF holds
//   what both pages use: the calls to the sales-report edge function, where someone came in (?from=), the kept link, names and
//     mobiles as the door reads them, what a refusal says, the suburbs, the form stamp;
//   picker: 077's suburb picker, used by the report's card and by
//   signup: the sign-up form and "Check your phone", used by the page and by the panel on the public report.
window.TXF = (function () {
  'use strict';
  const C = window.SR_CONF || {}, $ = id => document.getElementById(id);
  const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const slug = s => String(s).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  const KEY = 'mreSalesReport';
  const kept = { get() { try { return localStorage.getItem(KEY) || ''; } catch (e) { return ''; } }, set(v) { try { if (v) localStorage.setItem(KEY, v); else localStorage.removeItem(KEY); } catch (e) { } } };
  // where they came in: the tag on the link, kept for this visit so a suburb link (or a reload) keeps it
  let from = (new URLSearchParams(location.search).get('from') || '').toLowerCase().replace(/[^a-z0-9-]/g, '').slice(0, 30);
  try { if (from) sessionStorage.setItem('mreSalesFrom', from); else from = sessionStorage.getItem('mreSalesFrom') || ''; } catch (e) { }
  const via = /^print/.test(from) ? 'print' : 'online', tag = from === 'print' || from === 'online' ? '' : from;

  async function call(body) {
    try {
      const r = await fetch(C.fn, { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: C.key }, body: JSON.stringify(body) });
      let j = null; try { j = await r.json(); } catch (_) { }
      return j && typeof j === 'object' ? j : { ok: false, reason: 'network' };
    } catch (_) { return { ok: false, reason: 'network' }; }
  }
  // a name as a phone types it: curly apostrophes, other hyphens and a non-breaking space made plain (the database does the same)
  const cleanName = v => String(v || '').replace(/[\u2019\u2018\u02BC]/g, "'").replace(/[\u2010\u2011\u2013]/g, '-').replace(/\u00A0/g, ' ').replace(/\s+/g, ' ').trim();
  const NAME_OK = /^\p{L}[\p{L} .'-]{0,59}$/u;
  // (071) each name at least 2 letters (letters counted, not characters), as the door and the database count them
  const letters = v => (String(v).match(/\p{L}/gu) || []).length;
  // what is wrong with these two names, or nothing
  const nameMiss = (a, b) => !a || !b ? 'Please add your first and last name' : !NAME_OK.test(a) || !NAME_OK.test(b) ? 'Please check your name: letters only'
    : letters(a) < 2 || letters(b) < 2 ? 'Please write your first and last name in full' : '';
  // (071) looks like initials (a soft check, asked once a send): two or three capitals and no lower case ("TJ", "A J B"), or a full stop
  const initials = v => /^\p{Lu}{2,3}$/u.test(String(v).replace(/ /g, '')) || String(v).includes('.');
  // (071) a NZ mobile, as the door and the database read one: 02x with 7 to 9 more digits, or +642...
  const nzMobile = v => { const d = String(v).replace(/[ ().-]/g, ''); return /^[0-9 +().-]{1,20}$/.test(String(v)) && (/^02[0-9]{7,9}$/.test(d) || /^\+642[0-9]{7,9}$/.test(d)); };
  const MOBILE_BAD = 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)';
  // (078) what a door that doesn't have an action yet answers (this page can be up before it): never said to anyone
  const OLD_DOOR = 'Bad request';
  const sorry = j => j && j.error && j.error !== OLD_DOOR ? j.error : ({ error: 'Something went wrong. Please try again.', busy_network: 'There have been a lot of requests from your network just now. Please try again in a few minutes.',
    busy_site: 'The report is very busy just now. Please try again later today.',
    off: 'Texts are not available just now.', too_many_emails: 'That\'s the most we send in a day. Check your inbox and your spam folder, or try again tomorrow.', too_many_texts: 'That is a lot of changes for one day. Please try again tomorrow.',
    texted_today: 'We can only text a number once a day. Please try again tomorrow.', number_stopped: 'That number has asked us to stop texting it.', phone_only: 'This link can\'t turn texts back on.', busy_texts: 'Texts are very busy just now. Please try again tomorrow.', busy: 'That didn\'t go through because it was busy for a moment. Please try again.', network: 'We couldn\'t reach the report. Check your connection and try again.' }[j && j.reason] || 'Something went wrong. Please try again in a minute.');

  // Tim's public phone and email, as he keeps them (About and contact: off means off), in one phrase; nothing when both are off
  const reach = c => [c && c.phone ? `call or text <a href="tel:${esc(String(c.phone).replace(/[^0-9+]/g, ''))}">${esc(c.phone)}</a>` : '', c && c.email ? `email <a href="mailto:${esc(c.email)}">${esc(c.email)}</a>` : ''].filter(Boolean).join(', or ');

  // (090) the small line under what a text is: the database's own, or the same words here while it has none
  const note = a => a.note || 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.';
  const PAUSED = 'Texts are paused just now, so nothing was sent and nothing was kept.';   // (078) the door said "off" when they tapped

  // the form stamp from "open": a page left open more than 12 hours asks for a fresh one first (the door takes one up to a day old).
  // The door also turns away a form sent under 3 seconds after its stamp was given out (a robot's speed), and a phone's autofill can
  // be that quick, so the form always waits until at least 3.5 seconds have passed since its stamp arrived.
  let stamp = '', stampAt = 0;
  const setStamp = s => { if (s) { stamp = s; stampAt = Date.now(); } };
  async function freshStamp() {
    if (!(stamp && Date.now() - stampAt < 12 * 3600e3)) { const j = await call({ action: 'open' }); if (j && j.ok === true) setStamp(j.stamp); }
    const wait = stampAt + 3500 - Date.now();
    if (wait > 0) await new Promise(r => setTimeout(r, wait));
    return stamp;
  }

  /* ───────── the suburbs (one entry per suburb, or per area that opens as one) ───────── */
  // names: the suburbs with a sale; each entry has its name, the suburbs in it and the note that lists them
  function entries(groups, names) {
    groups = (groups || []).filter(g => g && g.name && Array.isArray(g.suburbs) && g.suburbs.length);
    const inGroup = new Set(groups.flatMap(g => g.suburbs)), has = new Set(names);
    return groups.filter(g => g.suburbs.some(s => has.has(s))).map(g => ({ name: g.name, note: g.suburbs.join(', '), subs: g.suburbs, slug: slug(g.name) }))
      .concat(names.filter(n => !inGroup.has(n)).map(n => ({ name: n, subs: [n], slug: slug(n) }))).sort((a, b) => a.name.localeCompare(b.name));
  }
  const plainWords = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();   // "maori" finds a name with a macron
  const findWords = e => plainWords(e.name + ' ' + e.subs.join(' ') + (e.name.startsWith('Saint ') ? ' st ' + e.name.slice(6) : ''));   // "st clair" finds Saint Clair
  const andList = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];

  /* ───────── (077) the picker ───────── */
  // E: the entries; pick: the names chosen; open: the list is open (in the report's card it always is with none chosen). form: the sign-up
  // form's way: with none chosen it says how many they may choose, the find box is always there, and the list opens when it is tapped, so
  // the form stays short. It gives its html, and wire(set, keep): a tick or a chip changes only what is chosen here, by set(next, open),
  // which draws the card or form again; keep() first keeps what is typed. Nothing is ever sent from here.
  function picker(E, pick, open, form) {
    const box = E.length > 15, tuck = !!form && box && !open, listOpen = open || !pick.length || !!form;
    const html = `<div role="group" aria-labelledby="txSubH"><div class="tx-top"><span class="f" id="txSubH">Your suburbs</span><span class="small" id="txN">${pick.length || !form ? pick.length + ' chosen' : 'Choose as many as you like'}${pick.length > 1 ? ' <button class="linkbtn" type="button" id="txClear">Clear</button>' : ''}</span></div>
      ${pick.length ? `<div class="chips tx-got" id="txGot">${pick.map(n => `<button type="button" data-off="${esc(n)}" aria-label="${esc('Take off ' + n)}">${esc(n)}<span class="x" aria-hidden="true">×</span></button>`).join('')}</div>` : ''}
      ${listOpen ? `${box ? '<input class="t" id="txFind" type="search" aria-label="Find a suburb" placeholder="Find a suburb" autocomplete="off">' : ''}
        <ul class="tx-list" id="txList"${tuck ? ' hidden' : ''}>${E.map(e => `<li data-n="${esc(findWords(e))}"><label><input type="checkbox" value="${esc(e.name)}"${pick.includes(e.name) ? ' checked' : ''}>${esc(e.name)}</label></li>`).join('')}</ul><p class="small" id="txNone" hidden>No suburb matches that.</p>`
        : '<button class="linkbtn" type="button" id="txAdd">Add more suburbs</button>'}</div>`;
    const wire = (set, keep) => {
      const find = () => { const v = plainWords($('txFind').value.trim()); let n = 0; $('txList').querySelectorAll('li').forEach(li => { const ok = !v || li.dataset.n.includes(v); li.hidden = !ok; n += ok; }); $('txNone').hidden = n > 0; };
      const redraw = (next, openNow, focus, ticked) => { keep(); const l = $('txList'), at = l ? l.scrollTop : 0, top = l ? l.getBoundingClientRect().top : null, q = $('txFind') ? $('txFind').value : '', got = $('txGot') ? $('txGot').scrollTop : 0, more = next.length > pick.length; set(next, openNow);
        if ($('txGot')) $('txGot').scrollTop = more ? $('txGot').scrollHeight : got;   // (second review) one added is in view; one taken off leaves the rest where they were
        if ($('txFind') && q) { $('txFind').value = q; find(); } if ($('txList')) { $('txList').scrollTop = at;
          // (review) the chosen ones above it may take one more line or one less: the page moves with it, so the list stays under the thumb
          if (top != null && ticked) window.scrollBy(0, $('txList').getBoundingClientRect().top - top); }
        if (focus) { const f = focus(); if (f) f.focus({ preventScroll: true }); } };
      if (tuck) $('txFind').addEventListener('focus', () => { open = true; $('txList').hidden = false; });
      const first = () => $('txFind') || $('txList').querySelector('input');
      if ($('txFind')) $('txFind').addEventListener('input', find);
      if ($('txList')) $('txList').addEventListener('change', ev => { const n = ev.target.value;
        redraw(ev.target.checked ? pick.concat(n) : pick.filter(x => x !== n), true, () => $('txList').querySelector(`input[value="${CSS.escape(n)}"]`), true); });
      if ($('txGot')) $('txGot').addEventListener('click', ev => { const b = ev.target.closest('button[data-off]'); if (!b) return; const i = pick.indexOf(b.dataset.off); redraw(pick.filter(x => x !== b.dataset.off), open, () => { const bs = document.querySelectorAll('#txGot button'); return bs[Math.min(i, bs.length - 1)] || first(); }); });
      if ($('txClear')) $('txClear').addEventListener('click', () => redraw([], open, first));
      if ($('txAdd')) $('txAdd').addEventListener('click', () => redraw(pick, true, first));
    };
    return { html, wire };
  }

  /* ───────── (078) the sign-up form ───────── */
  // box: where it goes. o: E the entries, ask the words, panel (the panel on the public report; the page has its own heading), contact
  // (Tim's name and phone), off() the door says texts are paused, sent(yes) "Check your phone" is showing, or the form is back.
  function signup(box, o) {
    const S = { pick: [], open: false, first: '', last: '', mobile: '', touched: false, done: null };
    const tim = (o.contact && o.contact.name) || 'Tim McGuire', tel = o.contact && o.contact.phone ? `call or text ${esc(tim.split(' ')[0])} on <a href="tel:${esc(String(o.contact.phone).replace(/[^0-9+]/g, ''))}">${esc(o.contact.phone)}</a>` : `get in touch with ${esc(tim.split(' ')[0])}`;
    const keep = () => { if (!$('suForm')) return; S.first = $('suFn').value; S.last = $('suLn').value; S.mobile = $('txMo').value; };
    let nameOk = '';
    function form(msg) {
      const p = picker(o.E, S.pick, S.open, true);
      box.innerHTML = `${o.panel ? `<h2>${esc(o.ask.heading)}</h2><p>${esc(o.ask.line)}</p><p class="small">${esc(note(o.ask))}</p>` : ''}
        <form id="suForm" novalidate>${p.html}
        <div class="split"><div><label class="f" for="suFn">First name</label><input class="t" id="suFn" autocomplete="given-name" required maxlength="60" value="${esc(S.first)}"></div>
        <div><label class="f" for="suLn">Last name</label><input class="t" id="suLn" autocomplete="family-name" required maxlength="60" value="${esc(S.last)}"></div></div>
        <label class="f" for="txMo">Your mobile</label><input class="t" id="txMo" type="tel" autocomplete="tel" inputmode="tel" required maxlength="20" placeholder="021 123 4567" value="${esc(S.mobile)}">
        <div class="hp" aria-hidden="true"><label for="suWeb">Leave this empty</label><input type="text" id="suWeb" tabindex="-1" autocomplete="off"></div>
        <p class="err" id="suErr" role="alert"${msg ? '' : ' hidden'}>${esc(msg || '')}</p>
        <div class="ask" id="suAsk" hidden><p id="suQ"></p><div class="row"><button class="btn ghost" type="button" id="suFix">Fix my name</button><button class="btn" type="button" id="suYes">Yes, that's my name</button></div></div>
        <button class="btn" type="submit" id="suGo" style="width:100%;margin-top:14px">${esc(o.ask.button)}</button>
        <p class="fine">${esc(o.ask.words)}</p>
        <p class="fine">${esc(tim)} at McGuire Real Estate keeps your details to send you these texts, and may call you to follow up. Each text has a link to the home and its price.</p></form>`;
      p.wire((next, open) => { S.pick = next; S.open = open; S.touched = true; form(); }, keep);
      $('suForm').addEventListener('submit', ev => { ev.preventDefault(); send(); });
      $('suFix').addEventListener('click', () => { $('suAsk').hidden = true; $('suFn').focus(); });
      $('suYes').addEventListener('click', () => { nameOk = cleanName($('suFn').value) + '\n' + cleanName($('suLn').value); $('suAsk').hidden = true; send(); });
    }
    async function send() {
      keep();
      const v = { first: cleanName(S.first), last: cleanName(S.last), mobile: S.mobile.trim() }, err = $('suErr'), go = $('suGo');
      const bad = (m, id) => { err.textContent = m; err.hidden = false; const f = id && $(id); if (f) f.focus(); };
      $('suAsk').hidden = true;
      if (!S.pick.length) return bad('Please choose at least one suburb.', $('txFind') ? 'txFind' : '');
      const miss = nameMiss(v.first, v.last); if (miss) return bad(miss, letters(v.first) < 2 || !NAME_OK.test(v.first) ? 'suFn' : 'suLn');
      if (!nzMobile(v.mobile)) return bad(MOBILE_BAD, 'txMo');
      err.hidden = true;
      if ((initials(v.first) || initials(v.last)) && nameOk !== v.first + '\n' + v.last) {
        $('suQ').innerHTML = `<b>Just checking: is "${esc(v.first + ' ' + v.last)}" your full name?</b>`;
        $('suAsk').hidden = false; $('suYes').focus(); return;
      }
      nameOk = '';
      const web = $('suWeb').value, picked = S.pick.slice();
      go.disabled = true; go.textContent = 'Sending…'; box.querySelectorAll('#suForm input, #suForm button').forEach(b => { b.disabled = true; });
      const j = await call({ action: 'text_signup', first_name: v.first, last_name: v.last, mobile: v.mobile, suburbs: picked, via, tag, panel: !!o.panel, stamp: await freshStamp(), website: web });
      if (j && j.ok === true) { S.done = { first: v.first, mobile: v.mobile, pick: picked, later: j.later === true }; done(); return; }
      if (j && (j.reason === 'off' || j.error === OLD_DOOR) && o.off) return o.off();
      form(j && j.reason === 'busy_site' ? 'We\'re very busy just now. Please try again later today.' : sorry(j));
    }
    // the same words whatever the number (new, waiting, on already, or stopped), so the page never says whether a number is known. The last
    // line is there for everyone too: it helps someone whose number gets no new text (signed up lately: a first text's link works for 30 days,
    // and another is not always sent; or stopped: none is ever sent, and no earlier link works), and tells a stranger nothing.
    function done() {
      const d = S.done, H = o.panel ? 'h2' : 'h1';
      if (o.sent) o.sent(true);
      box.innerHTML = `<div id="suDone" role="status"><${H} tabindex="-1" id="suDoneH">${d.later ? 'Your text is on its way, ' + esc(d.first) : 'Check your phone, ' + esc(d.first)}</${H}>
        <p${o.panel ? '' : ' class="lede"'}>${d.later ? `Texts are very busy today, so yours should come to <b>${esc(d.mobile)}</b> in the morning. Tap the link in it to turn your texts on.` : `A text is on its way to <b>${esc(d.mobile)}</b>. Tap the link in it to turn your texts on.`}</p>
        <div class="card"><p><b>Your suburbs:</b> ${esc(andList(d.pick))}</p><p class="small">Nothing more is sent until you tap it.${d.later ? '' : ' It can take a minute or two.'}</p>
        <button class="btn ghost" type="button" id="suChange">Change my number</button></div>
        <p class="small" style="margin:14px 0 0">Nothing there? Check the number is right. If you signed up in the last 30 days, the link in that text still works, and another may not come. If you've stopped our texts, none will come and that link is off: ${tel} to turn them back on.</p></div>`;
      $('suChange').addEventListener('click', () => { S.done = null; form(); if (o.sent) o.sent(false); $('txMo').focus(); });
      $('suDoneH').focus();
    }
    form();
    // suggest: the suburb being looked at is chosen to start with, until they choose for themselves
    return { suggest(name) { if (S.touched || S.done) return; const next = name ? [name] : []; if (next.join() === S.pick.join()) return; keep(); S.pick = next; form(); } };
  }

  return { esc, slug, kept, via, tag, from, call, cleanName, nameMiss, initials, nzMobile, MOBILE_BAD, PAUSED, note, sorry, reach, setStamp, freshStamp, entries, plainWords, findWords, andList, picker, signup };
})();
