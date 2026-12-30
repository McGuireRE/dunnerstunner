// The contact bar (Tim, 30 Dec 2026): his face, name, number and "Save my contact" along the foot of every public report, in view the whole way
// down. One file for the sales report and the area reports, built into each page by build.py. It is the reader's page only, never the portal's preview.
//   CBAR.show({ name, company, phone, email, pic, href })   draws the bar, or draws it again; no name takes it away. href: his contact card's
//                                                            address (fn/contact_card.ts); none, and there is no Save button
//   CBAR.href(fnRoot, name)                                  that address
//   CBAR.how()                                               one line on keeping the card, for the phone in hand
// A tap on Save adds that line above the bar, with a way to close it, and changes nothing else. Nobody is told, and nothing is kept.
(function () {
  'use strict';
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const css = `
.cbar { position: fixed; left: 0; right: 0; bottom: 0; z-index: 60; background: var(--bg); color: var(--ink); border-top: 1px solid var(--line); box-shadow: 0 -2px 8px rgba(0, 0, 0, .08); font: 400 14.5px/1.25 var(--body);
  padding: 8px max(16px, 5vw, env(safe-area-inset-right, 0px)) calc(8px + env(safe-area-inset-bottom, 0px)) max(16px, 5vw, env(safe-area-inset-left, 0px)); }
.cbar * { box-sizing: border-box; }
.cbar-in, .cbar-how { max-width: 1040px; margin: 0 auto; display: flex; align-items: center; gap: 10px; }
.cbar img { width: 42px; height: 42px; border-radius: 50%; object-fit: cover; flex: none; background: #FFFFFF; }
.cbar-who { flex: 1 1 auto; min-width: 0; }
.cbar-who b { display: block; font-size: 15.5px; font-weight: 600; overflow-wrap: anywhere; }
.cbar a { color: var(--ink); text-decoration: none; }
.cbar-l { white-space: nowrap; font-size: 16.5px; font-weight: 600; min-height: 44px; display: inline-flex; align-items: center; }
.cbar a.cbar-l:hover { text-decoration: underline; }
.cbar-num { white-space: nowrap; }
.cbar a.cbar-b { display: inline-flex; align-items: center; justify-content: center; min-height: 44px; padding: 0 14px; border: 1px solid var(--ink); border-radius: 10px; font-size: 16px; font-weight: 600; white-space: nowrap; flex: none; }
.cbar a.cbar-go { background: var(--accent-fill); border-color: var(--accent-fill); color: var(--on-accent); }
.cbar a:focus-visible, .cbar button:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
.cbar-how { justify-content: space-between; margin-bottom: 6px; }
.cbar-how p { margin: 0; }
.cbar-how button { font: 600 14.5px var(--body); color: var(--ink); background: none; border: 0; min-width: 44px; min-height: 44px; padding: 0 4px; text-decoration: underline; cursor: pointer; flex: none; }
[data-look="fun"] .cbar { border-top-width: 2px; }
[data-look="fun"] .cbar a.cbar-b { border-width: 2px; border-radius: 0; font-weight: 700; }
[data-look="fun"] .cbar a.cbar-go { font-size: 19px; }   /* large text, so white on the poster red reads (AA) */
@media (max-width: 700px) { .cbar-w { display: none !important; } }
@media (min-width: 701px) { .cbar-n { display: none !important; } .cbar-in { gap: 18px; } }
@media (min-width: 701px) and (max-width: 840px) { .cbar-m { display: none !important; } }
@media (max-width: 350px) { .cbar img { display: none; } }
@media (max-width: 700px) { .cbar.typing { display: none; } }   /* a phone's keyboard is up: the room is theirs */
@media (max-height: 340px) { .cbar { position: static; } }      /* a phone on its side: only at the foot */
@media print { .cbar { display: none !important; } }
`;
  const how = () => { const u = navigator.userAgent || '';
    if (/FBAN|FBAV|Instagram|MicroMessenger|; wv\)/.test(u)) return 'If nothing opened, open this page in your phone\'s own browser (it\'s in this app\'s menu) and tap it there.';
    if (/iPhone|iPad|iPod/.test(u) || (/Macintosh/.test(u) && navigator.maxTouchPoints > 1)) return 'When my card opens, scroll to the foot of it and tap Create New Contact.';
    if (/Android/.test(u)) return 'If my card doesn\'t open by itself, open the file your phone just downloaded, then tap Save.';
    return 'Open the file that just downloaded to add me to your contacts.'; };
  const slug = s => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  const href = (root, name) => root.replace(/\/$/, '') + '/contact-card/' + (slug(name) || 'contact') + '.vcf';
  let bar = null, told = false;
  // the page keeps room for the bar at its very foot, and a jump down the page never lands under it
  const room = () => { const st = bar && getComputedStyle(bar), h = st && st.display !== 'none' && st.position === 'fixed' ? bar.offsetHeight : 0; document.body.style.paddingBottom = h ? h + 'px' : ''; document.documentElement.style.scrollPaddingBottom = h ? h + 8 + 'px' : ''; };
  function make() {
    const s = document.createElement('style'); s.textContent = css; document.head.appendChild(s);
    bar = document.createElement('aside'); bar.className = 'cbar'; bar.id = 'cbar'; document.body.appendChild(bar);
    if ('ResizeObserver' in window) new ResizeObserver(room).observe(bar);
    window.addEventListener('resize', room);
    const types = e => !!(e && e.matches && e.matches('textarea, input:not([type="checkbox"]):not([type="radio"]):not([type="button"]):not([type="submit"])'));
    // it steps aside at once for typing, and comes back only when the tap that ended the typing is over: back any sooner, it would sit over the button being tapped and the tap would be lost
    let press = false, wait = 0;
    const set = on => { clearTimeout(wait); bar.classList.toggle('typing', on); room(); };
    const back = () => { clearTimeout(wait); wait = setTimeout(() => { if (!press) set(types(document.activeElement)); }, 400); };
    document.addEventListener('focusin', e => { if (types(e.target)) set(true); else back(); });
    document.addEventListener('focusout', back);
    document.addEventListener('pointerdown', () => { press = true; }, true);
    ['pointerup', 'pointercancel'].forEach(t => document.addEventListener(t, () => { press = false; back(); }, true));
    bar.addEventListener('click', e => {
      if (e.target.closest('#cbarX')) { told = false; help(); const g = document.getElementById('cbarGo'); if (g) g.focus({ preventScroll: true }); return; }
      // the link does its own work; the help comes just after
      if (e.target.closest('#cbarGo')) setTimeout(() => { told = true; help(); }, 400);
    });
  }
  function help() {
    const h = bar.querySelector('#cbarHow'); if (!h) return;
    h.innerHTML = told ? '<div class="cbar-how"><p>' + esc(how()) + '</p><button type="button" id="cbarX">Close</button></div>' : ''; room();
  }
  function show(k) {
    k = k || {}; const name = String(k.name || '').trim();
    if (!name) { if (bar) { bar.hidden = true; bar.innerHTML = ''; room(); } return; }
    if (!bar) make();
    const first = name.split(/\s+/)[0], tel = String(k.phone || '').replace(/[^0-9+]/g, ''), call = tel ? 'href="tel:' + esc(tel) + '"' : '', mail = /^[^@\s]+@[^@\s]+$/.test(k.email || '') ? 'href="mailto:' + esc(k.email) + '"' : '';
    bar.hidden = false; bar.setAttribute('aria-label', 'Contact ' + name);
    bar.innerHTML = '<div id="cbarHow" role="status"></div><div class="cbar-in">' + (k.pic ? '<img src="' + esc(k.pic) + '" alt="" width="42" height="42">' : '')
      + '<div class="cbar-who"><b translate="no">' + esc(name) + '</b>' + (tel ? '<a class="cbar-n cbar-num" ' + call + '>' + esc(k.phone) + '</a>' : '') + (k.company ? '<span class="' + (tel ? 'cbar-w' : '') + '">' + esc(k.company) + '</span>' : '') + '</div>'
      + (tel ? '<a class="cbar-l cbar-w" ' + call + '>' + esc(k.phone) + '</a>' : '') + (mail ? '<a class="cbar-l cbar-w cbar-m" ' + mail + '>' + esc(k.email) + '</a>' : '')
      + (tel ? '<a class="cbar-b cbar-n" ' + call + ' aria-label="Call ' + esc(first) + ' on ' + esc(k.phone) + '">Call</a>' : mail ? '<a class="cbar-b cbar-n" ' + mail + '>Email</a>' : '')
      + (k.href ? '<a class="cbar-b cbar-go" id="cbarGo" href="' + esc(k.href) + '" aria-label="Save my contact">Save<span class="cbar-w">&nbsp;my contact</span></a>' : '') + '</div>';
    help();
  }
  window.CBAR = { show, href, how };
})();
