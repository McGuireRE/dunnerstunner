// A shared step scale (066, Tim, 16 December 2026: "create a 7 point slider ... by default, comparable"): a short row of steps to tap,
// the middle one a little larger, the chosen one filled, with words under the two ends and the middle. It knows nothing about what the
// steps mean, so any page can use it (the appraisal's comparables first; the buyer area report later). Its look is in styles.html
// (.stp and the rest), from the page's own colours, light and dark.
//
//   STEPSCALE.html(o)   the markup. o: { id, steps: [[value, label], ...], value (one of the values, or null for none chosen yet),
//        ends: [left, middle, right] (words under the scale; any may be ''), label (the group's name for a screen reader) or
//        labelledby (the id of a heading that names it), disabled (drawn read-only: nothing can be chosen), mid (the index of the
//        larger middle step; default the centre), cls (the page's own extra class) }. Each step is a radio button with its label as
//        its name; the group is a radiogroup. A value of null draws nothing chosen.
//   STEPSCALE.wire(el, o)   wires a scale already on the page: a tap on a step, or the arrow keys (Home and End too) on the focused one,
//        chooses it at once and calls o.onPick(value, before), before being the value chosen until then (null for none). The page
//        decides what to save; if the save fails, it puts the scale back with STEPSCALE.set(el, before). Wiring twice does nothing more.
//   STEPSCALE.set(el, value)   shows value as chosen (null: none), without calling onPick.
//   STEPSCALE.value(el)   the value shown as chosen, or null.
// The steps sit in one row of equal columns, each at least 44 px tall, so seven fit a 390 px phone with room to spare and never
// scroll sideways. Only one step is in the tab order at a time (the chosen one, else the middle): the arrow keys move between them.
(function (root) {
  'use strict';
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const key = v => v == null ? '' : String(v);
  function html(o) {
    o = o || {};
    const steps = o.steps || [], mid = o.mid != null ? o.mid : Math.floor((steps.length - 1) / 2);
    const at = steps.findIndex(s => o.value != null && key(s[0]) === key(o.value)), focus = at >= 0 ? at : mid;
    const ends = o.ends || [];
    return '<div class="stp' + (o.cls ? ' ' + esc(o.cls) : '') + (o.disabled ? ' ro' : '') + '"' + (o.id ? ' id="' + esc(o.id) + '"' : '') + ' data-stp>'
      + '<div class="stp-row" role="radiogroup"' + (o.labelledby ? ' aria-labelledby="' + esc(o.labelledby) + '"' : ' aria-label="' + esc(o.label || 'Scale') + '"') + (o.disabled ? ' aria-disabled="true"' : '') + '>'
      + steps.map((s, i) => '<button type="button" role="radio" class="stp-b' + (i === mid ? ' mid' : '') + '" data-stp-v="' + esc(key(s[0])) + '" aria-checked="' + (i === at) + '" aria-label="' + esc(s[1]) + '" title="' + esc(s[1]) + '"'
        + ' tabindex="' + (i === focus ? 0 : -1) + '"' + (o.disabled ? ' disabled' : '') + '><i aria-hidden="true"></i></button>').join('')
      + '</div>'
      + (ends.some(Boolean) ? '<div class="stp-ends" aria-hidden="true"><span>' + esc(ends[0] || '') + '</span><span>' + esc(ends[1] || '') + '</span><span>' + esc(ends[2] || '') + '</span></div>' : '')
      + '</div>';
  }
  const btns = el => Array.prototype.slice.call(el.querySelectorAll('.stp-b'));
  // the value as the page gave it: a whole number stays a number ("-1" comes back as -1)
  const read = b => { const v = b.getAttribute('data-stp-v'); return /^-?\d+$/.test(v) ? +v : v; };
  function value(el) { const b = btns(el).find(x => x.getAttribute('aria-checked') === 'true'); return b ? read(b) : null; }
  function set(el, v) {
    const bs = btns(el); if (!bs.length) return;
    const at = bs.findIndex(b => v != null && b.getAttribute('data-stp-v') === key(v));
    const mid = Math.max(0, bs.findIndex(b => b.classList.contains('mid')));
    bs.forEach((b, i) => { b.setAttribute('aria-checked', String(i === at)); b.tabIndex = i === (at >= 0 ? at : mid) ? 0 : -1; });
  }
  function wire(el, o) {
    if (!el || el._stp) return; el._stp = true; o = o || {};
    const pick = (b, focus) => {
      if (!b || b.disabled) return;
      const before = value(el), v = read(b);
      if (focus) b.focus();
      if (before === v) return;
      set(el, v);
      if (typeof o.onPick === 'function') o.onPick(v, before);
    };
    el.addEventListener('click', e => { const b = e.target.closest('.stp-b'); if (b && el.contains(b)) pick(b, false); });
    el.addEventListener('keydown', e => {
      const b = e.target.closest('.stp-b'); if (!b) return;
      const bs = btns(el).filter(x => !x.disabled), i = bs.indexOf(b); if (i < 0) return;
      const to = { ArrowRight: i + 1, ArrowDown: i + 1, ArrowLeft: i - 1, ArrowUp: i - 1, Home: 0, End: bs.length - 1 }[e.key];
      if (to == null) return;
      e.preventDefault();
      pick(bs[Math.max(0, Math.min(bs.length - 1, to))], true);
    });
  }
  root.STEPSCALE = { html, wire, set, value };
})(typeof window !== 'undefined' ? window : globalThis);
