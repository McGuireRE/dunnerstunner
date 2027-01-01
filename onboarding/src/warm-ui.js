// Insulation, heating and windows on a page (migration 133): the same five questions on Tim's agreement page, his quick listing and the owner's phone. The rules and
// the words are warm-core.js. Each question keeps its answer, in words, in one hidden box with the page's own mark on it (data-an for Tim, data-a for an owner), so the
// page reads, saves, compares and undoes it as it does any other box. Detail shows only once it is needed.
//   WARMUI.on(ag, an)                   whether this agreement is asked the questions: an agreement already sent or signed when they came in keeps its one box
//   WARMUI.gap(ag, an)                  the first of them still to answer before anyone signs, or ''
//   WARMUI.ask(ag)                      on the page: takes them to the first one still to answer, and says so. False when there is none
//   WARMUI.html(mark, an, { locked })   the questions, with "Anything else?" last          WARMUI.wire(root)   once they are on the page
//   WARMUI.pump(box, { an, off, add })  Tim only: a heat pump stays with the house but isn't under Heating
//   WARMUI.offers(list)                 [[where, words, { yes }]]: what the agreement says, offered under a box of another form that is still empty. Nothing goes in until it's tapped
(function () {
  const W = window.WARM, esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])), $ = (s, r) => (r || document).querySelector(s), $$ = (s, r) => [...(r || document).querySelectorAll(s)];
  const SOME = ['Yes', 'Partly'], PLACES = W.ROOM.slice(0, -1);
  const must = ag => !ag || !ag.id || ag.home_questions === true, on = (ag, an) => must(ag) || W.has(an), gap = (ag, an) => must(ag) ? W.missing(an) : '';
  // t: 'radio' for the answer itself, which is never un-tapped; 'checkbox' for the rest. f: what it sets, "room:Heat pump"
  const chips = (k, f, list, is, label, t) => `<div class="ipick" role="${t === 'radio' ? 'radiogroup' : 'group'}" aria-label="${esc(label)}">${list.map(x => `<label class="ichip"><input type="${t || 'checkbox'}"${t === 'radio' ? ` name="wm_${k}"` : ''} data-wf="${esc(f)}" value="${esc(x)}"${is(x) ? ' checked' : ''}><span>${esc(x)}</span></label>`).join('')}</div>`;
  const q = (t, opt) => `<div class="wm-l">${esc(t)}${opt ? ' <span class="opt">(optional)</span>' : ''}</div>`, box = (f, v, label, o) => `<input type="text" data-wf="${esc(f)}" value="${esc(v || '')}" aria-label="${esc(label)}" maxlength="${(o || {}).max || W.WORDS}"${(o || {}).num ? ' inputmode="numeric"' : ''}>`;
  const words = (f, v, label) => v ? q('In your own words', 1) + box(f, v, label + ': in your own words') : `<button class="btn link wm-w" type="button" data-wwords="${esc(f)}" data-wlabel="${esc(label)}">Describe it in your own words</button>`;
  const rooms = (k, f, got, off, label) => { const own = got.filter(x => !W.ROOM.includes(x)), list = (off === undefined ? PLACES : W.ROOM).concat(own); return chips(k, f, off === undefined ? list : list.concat(W.OFF), x => x === W.OFF ? !!off : got.includes(x), label); };
  const blank = k => W.INS.includes(k) ? { a: '', kind: '', year: '', how: '', w: '' } : k === 'hHeat' ? [] : { a: '', g: {}, f: {}, retro: false, w: '' };

  const more = {
    ins: (k, v) => !SOME.includes(v.a) ? '' : `<div class="wm-more">${q('How do you know?')}${chips(k, 'how', W.HOW, x => v.how === x, W.LABEL[k] + ': How do you know?')}${q('What kind?', 1)}${chips(k, 'kind', W.KIND, x => v.kind === x, W.LABEL[k] + ': What kind?')}${q('Roughly what year?', 1)}${box('year', v.year, W.LABEL[k] + ': Roughly what year?', { num: 1, max: 12 })}${words('w', v.w, W.LABEL[k])}</div>`,
    heat: (k, l) => W.HEAT.map(h => l.find(x => x.h === h)).filter(x => x && x.h !== W.NONE).map(x => `<div class="wm-more" data-wheat="${esc(x.h)}"><div class="wm-h">${esc(x.h === W.OTHER ? 'Other heating' : x.h)}</div>${x.h === W.OTHER ? q('What is it?') + box('what:' + x.h, x.what, 'What is it?', { max: 80 }) : ''}
      ${x.h === 'Central heating' ? q('What does it run on?') + chips(k, 'on:' + x.h, W.ON, y => x.on === y, x.h + ': What does it run on?') + q('How does the heat come out?') + chips(k, 'out:' + x.h, W.OUT, y => x.out.includes(y), x.h + ': How does the heat come out?') : ''}${q('Where?')}${rooms(k, 'room:' + x.h, x.rooms, x.off, x.h + ': Where?')}${words('w:' + x.h, x.w, x.h)}</div>`).join(''),
    win: (k, v) => !v.a ? '' : `<div class="wm-more">${v.a === 'A mix' ? `${q('Which do you have?')}${chips(k, 'g', W.MIX, x => !!v.g[x], 'Which do you have?')}<div data-wsub="g">${sub.g(k, v)}</div>` : ''}${q('Frames', 1)}${chips(k, 'f', W.FRAME, x => !!v.f[x], 'Frames')}<div data-wsub="f">${sub.f(k, v)}</div><div data-wsub="retro">${sub.retro(k, v)}</div>${words('w', v.w, 'Windows')}</div>`,
  };
  const which = (k, n, x, got) => `<div class="wm-l"><span>${esc(x)}</span><span>: </span><span>which rooms?</span></div>` + rooms(k, n + 'r:' + x, got, undefined, x);
  const sub = { g: (k, v) => W.MIX.filter(x => v.g[x]).map(x => which(k, 'g', x, v.g[x])).join(''), f: (k, v) => { const l = W.FRAME.filter(x => v.f[x] && x !== 'Not sure'); return l.length > 1 ? l.map(x => which(k, 'f', x, v.f[x])).join('') : ''; },
    retro: (k, v) => v.a === 'Double' || (v.a === 'A mix' && v.g.Double) ? q('Double glazing added later?', 1) + chips(k, 'retro', [W.RETRO], () => v.retro, 'Double glazing added later?') : '' };
  const sort = k => W.INS.includes(k) ? 'ins' : k === 'hHeat' ? 'heat' : 'win';
  function part(mark, k, an) {
    const raw = typeof (an || {})[k] === 'string' ? an[k] : '', v = W.parse(k, raw) || blank(k), s = sort(k), title = s === 'ins' ? (k === 'hWalls' ? 'Walls' : W.PLACE[k]) : s === 'heat' ? 'Tap all you have' : 'Glazing';
    const list = s === 'ins' ? (k === 'hUnder' ? W.HAVE.concat(W.SLAB) : W.HAVE) : s === 'heat' ? W.HEAT : W.GLASS;
    return `<div class="wm" data-wm="${k}"><input type="hidden" id="wm_${k}" data-${mark}="${k}" value="${esc(raw)}"><div class="wm-q">${esc(title)}</div>${chips(k, 'a', list, x => s === 'heat' ? v.some(y => y.h === x) : v.a === x, W.LABEL[k], s === 'heat' ? 'checkbox' : 'radio')}<div data-wmore>${more[s](k, v)}</div>${raw.trim() && !W.parse(k, raw) ? `<p class="small"><span>Written before: </span><span translate="no">${esc(raw)}</span></p>` : ''}</div>`;
  }
  // nothing can change here any more: what it says, as it will be printed
  const read = an => (W.rows(an) || []).map(([h, l]) => `<div class="fact"><div class="k">${esc(h)}</div><div class="v" style="font-weight:400" translate="no">${l.map(esc).join('<br>')}</div></div>`).join('');
  function html(mark, an, o) {
    if ((o || {}).locked) return `<div class="card tight facts">${read(an) || '<p class="small">Not answered</p>'}</div>`; const p = k => part(mark, k, an);
    return `<div class="wm-all"><div><h3>Insulation</h3><div class="card tight">${W.INS.map(p).join('')}</div></div><div class="wm-heat"><h3>Heating</h3><div class="card tight">${p('hHeat')}</div></div><div><h3>Windows</h3><div class="card tight">${p('hWin')}</div></div>
      <div><label class="f" for="wm_note">Anything else? <span class="opt">(optional)</span></label><input type="text" id="wm_note" data-${mark}="pHeat" value="${esc((an || {}).pHeat || '')}"></div></div>`;
  }
  // "c. 2016" is about 2016. "Before 1978" isn't, so it says nothing (their own words can), and nothing has been done yet next year
  const aYear = x => { const y = (/^\s*(?:(?:c|ca|circa|about|around|approx|roughly)\b\.?|~)?\s*(\d{4})\s*$/i.exec(x) || ['', ''])[1]; return +y > new Date().getFullYear() ? '' : y; };
  const flip = (a, x, yes) => yes ? (a.includes(x) ? a : a.concat(x)) : a.filter(y => y !== x);
  // one tap or one letter typed: what is kept changes first, then the detail under it is drawn, so whoever listens on the page reads the new answer
  function wireOne(el) {
    const k = el.dataset.wm, s = sort(k), held = $(`#wm_${k}`, el), v = { now: W.parse(k, held.value) || blank(k) }, room = $('[data-wmore]', el), part2 = n => { const d = $(`[data-wsub="${n}"]`, el); if (d) d.innerHTML = sub[n](k, v.now); };
    const only = (f, x) => $$(`[data-wf="${CSS.escape(f)}"]`, el).forEach(i => { if (i.value !== x) i.checked = false; }), keep = () => { held.value = W.format(k, v.now); };
    const set = t => {
      const [f, h] = t.dataset.wf.split(/:(.*)/s), x = t.value, yes = t.checked, n = v.now, typed = t.type === 'text', one = y => { if (yes) only(t.dataset.wf, y); return yes ? y : ''; };
      if (s === 'heat') {
        if (f === 'a') { if (yes && x === W.NONE) { v.now = [{ h: x }]; only('a', x); } else { v.now = n.filter(y => y.h !== W.NONE && y.h !== x); if (yes) { v.now.push({ h: x, what: '', on: '', out: [], rooms: [], off: false, w: '' }); $$('[data-wf="a"]', el).forEach(i => { if (i.value === W.NONE) i.checked = false; }); } } keep(); room.innerHTML = more.heat(k, v.now); return; }
        const y = n.find(z => z.h === h); if (!y) return; if (typed) y[f] = x; else if (f === 'on') y.on = one(x); else if (f === 'out') y.out = flip(y.out, x, yes); else if (x === W.OFF) y.off = yes; else y.rooms = flip(y.rooms, x, yes); return keep();
      }
      if (f === 'a') { if (s === 'ins') { if (SOME.includes(n.a)) v.was = n; v.now = SOME.includes(x) ? Object.assign(SOME.includes(n.a) ? n : v.was || n, { a: x }) : Object.assign(blank(k), { a: x }); }   // a slip onto None and back loses nothing
       else v.now = Object.assign(n, { a: x, g: x === 'A mix' ? n.g : {}, retro: x === 'Double' && n.retro }); keep(); room.innerHTML = more[s](k, v.now); return; }
      if (typed) n[f] = f === 'year' ? aYear(x) : x; else if (s === 'ins') n[f] = one(x); else if (f === 'retro') n.retro = yes;
      else if (f === 'g') { if (yes) n.g[x] = []; else delete n.g[x]; if (!n.g.Double) n.retro = false; part2('g'); part2('retro'); }
      else if (f === 'f') { if (yes && x === 'Not sure') { n.f = { [x]: [] }; only('f', x); } else { delete n.f['Not sure']; if (yes) { n.f[x] = []; $$('[data-wf="f"]', el).forEach(i => { if (i.value === 'Not sure') i.checked = false; }); } else delete n.f[x]; } part2('f'); }
      else if (f === 'gr' || f === 'fr') { const o = n[f[0]]; if (o[h]) o[h] = flip(o[h], x, yes); }
      keep();
    };
    el.addEventListener('input', e => { if (e.target.dataset.wf) set(e.target); });
    // a year left half typed says nothing, so it doesn't stay on the page looking as if it does
    el.addEventListener('change', e => { if (e.target.dataset.wf === 'year') e.target.value = W.year(aYear(e.target.value)); });
    el.addEventListener('click', e => { const b = e.target.closest('[data-wwords]'); if (!b) return; const d = document.createElement('div'); d.innerHTML = q('In your own words', 1) + box(b.dataset.wwords, '', b.dataset.wlabel + ': in your own words'); b.replaceWith(d); $('input', d).focus(); });
  }
  // the first one still to answer, shown where it is. True when there is one
  function ask(ag) {
    if (!must(ag)) return false; const el = $$('[data-wm]').find(x => !W.parse(x.dataset.wm, $(`#wm_${x.dataset.wm}`, x).value)); $$('.wm-miss').forEach(x => x.remove()); if (!el) return false;
    el.insertAdjacentHTML('beforeend', '<p class="wm-miss" role="alert">Please answer this one.</p>'); el.addEventListener('input', () => $$('.wm-miss', el).forEach(x => x.remove()), { once: true });
    el.scrollIntoView({ block: 'center' }); const i = $('input[data-wf]', el); if (i) i.focus({ preventScroll: true }); return true;
  }
  const wire = root => $$('[data-wm]', root || document).forEach(wireOne);

  function pump(el, o) {
    if (!el) return; const draw = () => { const yes = W.pump(o.an()); if (!yes) { el.innerHTML = ''; return; } if (el.firstChild) return;
      el.innerHTML = '<div class="card warnc tight"><p class="small" style="margin:0">Heat pump stays with the house, but it isn\'t under Heating.</p><div class="toolbar"><button class="btn ghost" type="button" data-wpump="add">Add it to Heating</button><button class="btn ghost" type="button" data-wpump="off">Take it off the list</button></div></div>';
      $('[data-wpump="add"]', el).addEventListener('click', () => { const c = $('[data-wm="hHeat"] [data-wf="a"][value="Heat pump"]'); if (c && !c.checked) c.click(); draw(); }); $('[data-wpump="off"]', el).addEventListener('click', () => { o.off(); draw(); }); };
    draw(); (el.closest('.view-pad') || document).addEventListener('change', () => { if (el.isConnected) draw(); });
  }

  function offers(list) {
    list.forEach(([at, t, o]) => { const el = typeof at === 'string' ? $(at) : at; if (!el || !t || String(el.value || '').trim() || (el.nextElementSibling || {}).className === 'wm-offer') return; const d = document.createElement('div'); d.className = 'wm-offer';
      d.innerHTML = `<button class="btn link" type="button"><span>Use what the agreement says</span><span>: </span><span translate="no">${esc(t)}</span></button>`; el.after(d); el.addEventListener('input', () => { d.hidden = !!el.value.trim(); });
      $('button', d).addEventListener('click', () => { if ((o || {}).yes) { const r = $(o.yes); if (r && !r.checked) r.click(); } el.value = t; ['input', 'change'].forEach(n => el.dispatchEvent(new Event(n, { bubbles: true }))); d.hidden = true; }); });
  }
  window.WARMUI = { on, gap, ask, html, wire, pump, offers };
})();
