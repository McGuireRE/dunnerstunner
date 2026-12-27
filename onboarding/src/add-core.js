// The one Add button (Tim, 28 December 2026: "many menus across Portal are cluttered with text ... replace with an add button. if needed,
// create a dropdown for multiple options off the add button"). A card's red "Add ..." lines become one + at the top right of its heading.
// With one thing to add, a tap opens it; with several, a tap drops a short menu. It never saves and never draws a form: it only opens the
// fold, or presses the button, that the page already has (class "add-src": out of sight until it is open).
//   ADDER.head(titleHTML, items)   the heading row: the h2 and its +. No items (or none that hold): just the h2
//   ADDER.btn(items)               the + alone
//   ADDER.pill(attrs, label)       "+ Add" at the foot of a list being filled in, where the next blank line appears. label: said in full to a screen reader
//   ADDER.head(title, items, pen)  the same with a pen before the +, for what is there already. pen: one item, or false
//   ADDER.pen(item)                the pen alone. A tap opens the fold it names, a second tap puts it away
//   ADDER.icon(kind, attrs, word, full)   a small icon in place of a red word on a row. kind: 'bin', 'up', 'down' or 'pen'. The word stays in the
//                                  button for a screen reader, and full (what it does, to what) is its tooltip. A button that asks "Tap again
//                                  to remove" (data-sure) shows those words as soon as it asks. A bin is only for what asks first or can be
//                                  put back: where one tap takes something away for good, the word "Remove" stays
// items: [[label, selector, focus?], ...], anything false left out. selector: a <details> or a button in the same card; focus: the box to land in
(function () {
  'use strict';
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const PLUS = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>';
  const PEN = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg>';
  const low = t => t.charAt(0).toLowerCase() + t.slice(1);
  const pen = it => it ? `<button class="add-btn add-pen no-print" type="button" data-adder="${esc(JSON.stringify([it]))}" aria-label="${esc('Change ' + low(it[0]))}" title="${esc('Change ' + low(it[0]))}" aria-expanded="false">${PEN}</button>` : '';
  const icon = (kind, attrs, word, full) => `<button class="btn link ic ic-${kind}" type="button" ${attrs} title="${esc(full || word)}">${esc(word)}</button>`;
  const btn = items => { const L = (items || []).filter(Boolean); if (!L.length) return '';
    const one = L.length === 1, say = one ? 'Add ' + low(L[0][0]) : 'Add';
    return `<button class="add-btn no-print" type="button" data-adder="${esc(JSON.stringify(L))}" aria-label="${esc(say)}" title="${esc(say)}"${one ? '' : ' aria-haspopup="menu"'} aria-expanded="false">${PLUS}</button>`; };
  const head = (title, items, p) => { const b = pen(p) + btn(items); return b ? `<div class="add-head"><h2>${title}</h2>${p ? `<span class="add-two">${b}</span>` : b}</div>` : `<h2>${title}</h2>`; };
  const pill = (attrs, label) => `<button class="add-pill" type="button" ${attrs} aria-label="${esc(label)}">${PLUS}<span>Add</span></button>`;

  const itemsOf = b => { try { return JSON.parse(b.dataset.adder) || []; } catch (_) { return []; } };
  const find = (b, sel) => { const card = b.closest('.card, section'); return (card && card.querySelector(sel)) || document.querySelector(sel); };
  let MENU = null, FROM = null, AT = 0;
  const shut = back => { if (!MENU) return; const f = FROM; MENU.remove(); MENU = FROM = null; if (f && f.isConnected) { f.setAttribute('aria-expanded', 'false'); if (back) f.focus({ preventScroll: true }); } };

  function press(b, it, only) {
    const el = find(b, it[1]); if (!el) return;
    if (el.tagName === 'DETAILS') {
      if (el.open && only) { el.open = false; return; }   // the same + again puts it away
      el.open = true; const f = (it[2] && el.querySelector(it[2])) || [...el.querySelectorAll('input:not([type="hidden"]), select, textarea')].find(x => x.offsetParent);
      el.scrollIntoView({ block: 'nearest' }); if (f) f.focus(); return; }
    // a button out of sight can't take the focus back when its box is put away: the + does
    el.focus = o => (b.isConnected ? b : document.querySelector('[data-adder]') || document.body).focus(o);
    el.click(); if (it[2]) { const f = document.querySelector(it[2]); if (f) f.focus(); }
  }
  function drop(b, L) {
    shut(); const m = document.createElement('div'); m.className = 'add-menu no-print'; m.setAttribute('role', 'menu'); m.setAttribute('aria-label', 'Add');
    m.innerHTML = L.map((it, i) => `<button type="button" role="menuitem" tabindex="-1" data-addi="${i}">${esc(it[0])}</button>`).join(''); document.body.appendChild(m);
    const r = b.getBoundingClientRect(), vw = document.documentElement.clientWidth, h = m.offsetHeight, under = r.bottom + 6;
    m.style.left = Math.max(12, Math.min(r.right - m.offsetWidth, vw - m.offsetWidth - 12)) + 'px';
    m.style.top = (under + h > window.innerHeight - 8 && r.top - h - 6 > 0 ? r.top - h - 6 : under) + 'px';
    MENU = m; FROM = b; AT = r.top; b.setAttribute('aria-expanded', 'true'); m.firstElementChild.focus({ preventScroll: true });
  }
  document.addEventListener('click', e => { const t = e.target.closest ? e.target : null; if (!t) return;
    const pick = MENU && t.closest('[data-addi]');
    if (pick && MENU.contains(pick)) { const b = FROM, it = itemsOf(b)[+pick.dataset.addi]; shut(true); return press(b, it, false); }
    const b = t.closest('[data-adder]'), was = FROM; if (MENU && !MENU.contains(t)) shut();
    if (!b || b === was) return;
    const L = itemsOf(b); if (L.length === 1) press(b, L[0], true); else drop(b, L); });
  document.addEventListener('keydown', e => { if (!MENU) return; const L = [...MENU.children], i = L.indexOf(document.activeElement);
    if (e.key === 'Escape') { e.preventDefault(); return shut(true); } if (e.key === 'Tab') return shut(true);
    const to = { ArrowDown: (i + 1) % L.length, ArrowUp: (i - 1 + L.length) % L.length, Home: 0, End: L.length - 1 }[e.key]; if (to != null) { e.preventDefault(); L[to].focus(); } });
  // put away once its + has moved from where it was tapped, never by the tail end of a scroll that was over before the tap
  window.addEventListener('scroll', () => { if (MENU && (!FROM.isConnected || Math.abs(FROM.getBoundingClientRect().top - AT) > 8)) shut(); }, { passive: true }); window.addEventListener('resize', () => shut());
  // a fold opened or shut any way at all: its + says which, and takes the focus when the fold is put away under it
  document.addEventListener('toggle', e => { const d = e.target; if (!d.matches || !d.matches('details.add-src')) return; const card = d.closest('.card, section'); if (!card) return;
    const b = [...card.querySelectorAll('[data-adder]')].find(x => itemsOf(x).some(it => find(x, it[1]) === d)); if (!b) return;
    if (itemsOf(b).length === 1) b.setAttribute('aria-expanded', String(d.open));
    const a = document.activeElement; if (!d.open && (a === document.body || d.contains(a))) b.focus({ preventScroll: true }); }, true);

  window.ADDER = { btn, head, pill, pen, icon };
})();
