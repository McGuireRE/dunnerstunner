// The sale texts' own page (078, onboarding/TEXT-SIGNUP-PLAN.md): sale-texts/. Everything it shows and checks comes from the shared form
// (sale-texts-form.js); the suburbs, the words, the stamp and whether texts are on come from the sales-report edge function ("open").
// A device that already holds a link of ours is pointed to it (the texts are changed or stopped there), never a second sign-up. It may be a
// sales report's or a sale texts' only: this page doesn't know, so it says nothing of either. Texts off or
// held, or a door that doesn't take the sign-up yet (signup): it says so and points to the emailed report, and nothing is kept.
(function () {
  'use strict';
  const X = window.TXF, esc = X.esc, $ = id => document.getElementById(id), box = $('box'), REPORT = '/sales-report/';
  const tag = X.from ? '?from=' + encodeURIComponent(X.from) : '';   // the tag goes with them to the emailed report
  const again = '<p><button class="btn" type="button" onclick="location.reload()">Try again</button></p>';
  const report = words => `<p style="margin:0"><a class="btn" id="toReport" href="${esc(REPORT + tag)}" data-look-link>${esc(words)}</a></p>`;
  const shown = html => { box.innerHTML = html; if (window.DS_LOOK && window.DS_LOOK.chosen()) { const a = $('toReport'); if (a) { const u = new URL(a.href); u.searchParams.set('look', window.DS_LOOK.chosen()); a.href = u.href; } } };
  const paused = p => { $('sample').hidden = true; shown(`<h2>${p ? 'Texts are paused' : 'Texts are paused just now'}</h2><p>${esc(p || 'Please try again another day.')} You can still have the Dunedin Sales Report by email: every home sold in the past year, with prices.</p>${report('Email me the report')}`); };
  async function start() {
    if (X.kept.get()) {
      $('sample').hidden = true;
      shown(`<h2>You've signed up on this device already</h2><p>Open your link to turn your texts on or off, or to change your suburbs.</p>${report('Open my link')}
        <p class="small" style="margin:12px 0 0">Not you? <button class="linkbtn" type="button" id="forget">Forget this link on this device</button></p>`);
      $('forget').addEventListener('click', () => { X.kept.set(''); $('sample').hidden = false; box.innerHTML = '<p class="busy" style="padding:0">Loading the suburbs…</p>'; start(); });
      return;
    }
    const j = await X.call({ action: 'open' });
    if (!j || j.ok !== true) { box.innerHTML = `<p class="err" role="alert">${esc(j && j.reason === 'network' ? 'We couldn\'t load this page. Check your connection and try again.' : X.sorry(j))}</p>${again}`; return; }
    X.setStamp(j.stamp);
    const r = X.reach((j.look || {}).contact);   // the ways to reach Tim that are public now; none, no line
    if (r) { $('askTim').innerHTML = `Thinking about your own home? Ask ${esc((((j.look || {}).contact || {}).name || 'Tim').split(' ')[0])} for a free appraisal: ${r}.`; $('askTim').hidden = false; }
    const c = (j.look || {}).contact || {}, T = j.texts || {}, n = j.suburbs || {}, E = X.entries(j.groups, Object.keys(n).filter(k => +n[k] > 0));
    $('foot').textContent = 'Free, from ' + (c.name || 'Tim McGuire') + ', McGuire Real Estate Limited' + (c.licence ? '. ' + c.licence.replace(/\.$/, '') : '') + '.';
    if (T.on !== true || T.signup !== true || !T.ask || !T.ask.button || !E.length) return paused();
    $('h1').textContent = T.ask.heading; $('line').textContent = T.ask.line; $('note').textContent = X.note(T.ask);
    // the example is in one of the suburbs on the list, never a real sale
    $('eg').textContent = (E.find(e => e.name === 'Roslyn') || E[0]).name;
    X.signup(box, { E, ask: T.ask, contact: c, off: () => paused(X.PAUSED), sent: yes => { $('intro').hidden = yes; $('sample').hidden = yes; box.classList.toggle('wall', !yes); if (yes) window.scrollTo(0, 0); } });
  }
  start();
})();
