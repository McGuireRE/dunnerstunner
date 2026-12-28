/* The question engine (migration 050, Tim, 1 December 2026): one place for a set of questions a vendor answers one at a time, so "Your
   priorities" on the appraisal, and later LW4's presentation mode and the appointment confirmations, share it. No database or page state
   here: the set's shape and its cleaning rule (the same as 050's ap_pri_set, which a test compares), what an answer may hold, the
   suggestions for Tim's triangle, and the overlay itself (opened by the page with what to load and where to save).

   A set: { title, feePreamble, thanks, qs: [{ key, text, type, choices, tick, help, off, counts }] }
     type    text (open text only), choice (tap choices plus text), date (a date plus text), tick (a tick plus text)
     counts  which corner of Tim's triangle it can suggest: time, motivation, price or none. For a choice question that counts toward a
             corner, the first choice is the one that meets it.
     key     stable: an answer stays attached when the wording changes; Tim's own questions get pri_c_xxxxxxxx.
   An answer: { q (the wording they saw), type, text, choice, date, ticked, comment (a short one beside it, 098), confirmed (a suggestion they confirmed as it was), from_suggestion
   (one they changed) }. Hard rules (Tim, 4 November 2026): never a preset name of an agent or agency, never a list of possible concerns,
   so "who would you most like to work with" is open text only; the wording is collaborative; nothing a vendor sees says or hints that
   their answers decide anything about fees. */
(function () {
  'use strict';
  const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const one = v => typeof v === 'string' ? v.replace(/\s+/g, ' ').trim() : '';
  const TYPES = ['text', 'choice', 'date', 'tick'], COUNTS = ['time', 'motivation', 'price', 'none'];
  const TYPE_NAMES = { text: 'Open text only', choice: 'Tap choices plus text', date: 'A date plus text', tick: 'A tick plus text' };
  const COUNT_NAMES = { time: 'Time', motivation: 'Motivation', price: 'Price', none: 'None' };
  const LEN = { title: 80, feePreamble: 600, thanks: 300, text: 300, help: 200, choice: 60, tick: 80, answer: 2000, comment: 500 };
  const MAX_QS = 20, MIN_CH = 2, MAX_CH = 6;
  const DEFAULT_TITLE = 'Your priorities';
  // Tim, 1 December 2026, 4:22pm: "commission will be discussed when they have decided it is time to list... i warmly tell them i will
  // look after them, and we will chat about fees when they are ready"
  const DEFAULT_PREAMBLE = 'You\'ll be well looked after. We\'ll talk about fees when you\'re ready to list, and these few questions help Tim understand where you\'re at. There are no wrong answers, and nothing here commits you to anything.';
  const DEFAULT_THANKS = 'Thank you. Tim will be in touch shortly to talk through the next step.';
  const DEFAULT_TICK = 'Happy to be guided by the market';
  const OTHER_AGENTS_NOTE = 'Keep anything about other agents as open text.';
  const LOCKED_TEXT = ['pri_preferred'];   // Tim, 4 November 2026: anything about other agents is open text, never presets
  const STANDARD = () => [
    { key: 'pri_prompt', text: 'What\'s prompting the move?', type: 'text', counts: 'motivation' },
    { key: 'pri_date', text: 'Is there a date you\'re working toward, and what happens if it passes?', type: 'date', counts: 'time' },
    { key: 'pri_price', text: 'Where do you see the price landing?', type: 'tick', tick: DEFAULT_TICK, counts: 'price' },
    { key: 'pri_most_or_sooner', text: 'Which matters more to you: walking away with the most in your hand, or having the property sold and off your hands sooner?', type: 'choice', choices: ['The most in my hand', 'Sold and off my hands sooner', 'A bit of both'], counts: 'none' },
    { key: 'pri_other_props', text: 'Do you have any other properties you\'re planning to sell now or soon?', type: 'choice', choices: ['Yes', 'No', 'Maybe'], counts: 'none' },
    { key: 'pri_ready', text: 'Once you\'ve chosen your agent, are you ready to get started straight away?', type: 'choice', choices: ['Yes', 'Within a few weeks', 'Not sure yet'], counts: 'time' },
    { key: 'pri_met_all', text: 'Have you spoken to all the agents you plan to?', type: 'choice', choices: ['Yes', 'Still one or two to go'], counts: 'none' },
    { key: 'pri_deciders', text: 'Is anyone else part of deciding who to list with?', type: 'choice', choices: ['Yes', 'No'], counts: 'none' },
    { key: 'pri_preferred', text: 'If every agent charged the same, who would you most like to work with?', type: 'text', counts: 'none' },
  ].map(q => Object.assign({ choices: [], tick: '', help: '', off: false }, q));
  const STD_KEYS = STANDARD().map(q => q.key);
  const KEY_RE = /^(pri_c_[a-z0-9]{6,12})$/;
  const keyOk = k => STD_KEYS.includes(k) || KEY_RE.test(String(k || ''));
  const newKey = () => 'pri_c_' + (Date.now().toString(36) + Math.random().toString(36).slice(2)).replace(/[^a-z0-9]/g, '').slice(-10).padStart(8, 'x');
  // the cleaning rule (050 ap_pri_set): anything missing, blank or too long goes back to the standard wording; a question with no wording,
  // a key that isn't stable or is repeated, is left out; tap choices only on a choice question (two to six, each up to 60 characters,
  // else it is open text); the preferred agent is always open text; no question list at all: the standard nine
  function priSet(p0) {
    const p = p0 && typeof p0 === 'object' && !Array.isArray(p0) ? p0 : {};
    const pick = (v, max, d) => { const t = one(v); return t && t.length <= max ? t : d; };
    const o = { title: pick(p.title, LEN.title, DEFAULT_TITLE), feePreamble: pick(p.feePreamble, LEN.feePreamble, DEFAULT_PREAMBLE), thanks: pick(p.thanks, LEN.thanks, DEFAULT_THANKS), qs: [] };
    if (!Array.isArray(p.qs)) { o.qs = STANDARD(); return o; }
    const seen = [];
    for (const q of p.qs) {
      if (o.qs.length >= MAX_QS) break;
      if (!q || typeof q !== 'object' || Array.isArray(q) || !keyOk(q.key) || seen.includes(q.key)) continue;
      const text = one(q.text); if (!text || text.length > LEN.text) continue;
      let type = TYPES.includes(q.type) ? q.type : 'text';
      const choices = Array.isArray(q.choices) ? q.choices.map(one).filter((c, i, a) => c && c.length <= LEN.choice && a.indexOf(c) === i).slice(0, MAX_CH) : [];
      if (LOCKED_TEXT.includes(q.key)) type = 'text';
      if (type === 'choice' && choices.length < MIN_CH) type = 'text';
      const help = one(q.help).length <= LEN.help ? one(q.help) : '';
      seen.push(q.key);
      o.qs.push({ key: q.key, text, type, choices: type === 'choice' ? choices : [], tick: type === 'tick' ? pick(q.tick, LEN.tick, DEFAULT_TICK) : '', help, off: q.off === true, counts: COUNTS.includes(q.counts) ? q.counts : 'none' });
    }
    return o;
  }
  // Tim, 7:49am, 29 December 2026: "it just isn't clear quite what that is asking". A draft or a template still holding the question exactly as it was takes the
  // new words; one he has worded himself keeps his. Never used on a set already sent
  const OLD_MET = JSON.stringify(['Have you met with everyone you planned to?', ['Yes', 'Still one or two to see']]);
  const newer = set => Object.assign({}, set, { qs: (set.qs || []).map(q => q.key === 'pri_met_all' && JSON.stringify([q.text, q.choices]) === OLD_MET ? Object.assign({}, q, (({ text, choices }) => ({ text, choices }))(STANDARD().find(x => x.key === q.key))) : q) });
  const shownQs = set => (set && set.qs || []).filter(q => !q.off);
  // what an answer to q may hold (050 vendor_priorities_save checks the same); returns the value or null when there is nothing in it
  function answerOf(q, v) {
    if (!q || !v || typeof v !== 'object') return null;
    const text = String(v.text == null ? '' : v.text).trim().slice(0, LEN.answer), o = { q: q.text, type: q.type };
    if (text) o.text = text;
    if (q.type === 'choice' && q.choices.includes(v.choice)) o.choice = v.choice;
    if (q.type === 'date' && /^\d{4}-\d{2}-\d{2}$/.test(String(v.date || ''))) o.date = v.date;
    if (q.type === 'tick' && v.ticked === true) o.ticked = true;
    const cm = String(v.comment == null ? '' : v.comment).trim().slice(0, LEN.comment); if (cm) o.comment = cm;
    if (!o.text && !o.choice && !o.date && !o.ticked && !o.comment) return null;
    if (v.confirmed === true) o.confirmed = true; else if (v.from_suggestion === true) o.from_suggestion = true;
    return o;
  }
  // an answer in words, for Tim's card
  const answerWords = a => !a ? '' : [a.choice, a.date ? longDay(a.date) : '', a.ticked ? (a.tickLabel || DEFAULT_TICK) : '', a.text, a.comment].filter(Boolean).join('. ');
  const longDay = d => { const x = new Date(String(d) + 'T12:00:00'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }); };

  /* where on the appraisal page a question's box sits (098, the database's ap_pri_places): heard (under What I heard from you), price (under
     the price), campaign (under the campaign length and method) or close (the closing panel) */
  const PLACES = ['heard', 'price', 'campaign', 'close'];
  const PLACE_OF = { pri_deciders: 'heard', pri_most_or_sooner: 'price', pri_ready: 'campaign', pri_met_all: 'close' };
  const placeOf = q => PLACE_OF[q && q.key] || ({ motivation: 'heard', price: 'price', time: 'campaign' })[q && q.counts] || 'close';
  const placesOf = set => Object.fromEntries((set && set.qs || []).map(q => [q.key, placeOf(q)]));

  /* ── Tim's triangle (agent only): Time, Motivation and Price. The portal SUGGESTS each corner from the questions set to count toward it;
     Tim ticks each himself, and the portal takes no action toward the vendor. ── */
  const CHANGE_OF_SCENE = /^(just )?(a |for a )?(change of scene(ry)?|fancy a change|want a change|need a change|seeing what it'?s worth|just looking|curious|testing the market|see what happens)\.?$/i;
  const money = t => { const m = /\$?\s*(\d[\d,]*(?:\.\d+)?)\s*(k|m|million|thousand)?\b/i.exec(String(t || '').replace(/(\d),(\d{3})/g, '$1$2')); if (!m) return null;
    let n = parseFloat(m[1].replace(/,/g, '')); const u = (m[2] || '').toLowerCase(); if (u === 'k' || u === 'thousand') n *= 1e3; if (u === 'm' || u === 'million') n *= 1e6; if (n < 1000 && !u) n *= n < 10 ? 1e6 : 1e3; return n; };
  const dollars = n => '$' + Math.round(n).toLocaleString('en-NZ');
  // set: the set they saw; answers: { key: answer }; ranges: the appraisal's ranges. Returns { time, motivation, price }, each
  // { met: true | false | null (nothing to go on), why }
  function triangle(set, answers, ranges) {
    const A = answers || {}, qs = (set && set.qs) || [], hi = Math.max(0, ...((ranges || []).map(r => +r.high || 0)));
    const out = {};
    for (const corner of ['time', 'motivation', 'price']) {
      let best = null;
      for (const q of qs.filter(x => x.counts === corner)) {
        const a = A[q.key]; if (!a) continue;
        let r = null;
        if (q.type === 'choice' && a.choice) r = a.choice === q.choices[0] ? { met: true, why: '"' + a.choice + '"' } : { met: false, why: '"' + a.choice + '"' };
        if (!r && corner === 'time' && q.type === 'date' && a.date) r = a.text ? { met: true, why: 'A date (' + longDay(a.date) + ') with a consequence: ' + a.text.slice(0, 90) } : { met: false, why: 'A date (' + longDay(a.date) + '), but nothing on what happens if it passes' };
        if (!r && corner === 'price' && a.ticked) r = { met: true, why: 'Happy to be guided by the market' };
        if (!r && corner === 'price' && a.text) { const n = money(a.text); r = n == null ? { met: null, why: 'No figure to compare: "' + a.text.slice(0, 60) + '"' } : !hi ? { met: null, why: 'Expects about ' + dollars(n) + '; no range to compare it with' }
          : n <= hi ? { met: true, why: 'Expects about ' + dollars(n) + ', within or below the range' } : { met: false, why: 'Expects about ' + dollars(n) + ', above the range' }; }
        if (!r && corner === 'motivation' && a.text) { const t = a.text.trim(), words = t.split(/\s+/).length;
          r = CHANGE_OF_SCENE.test(t) ? { met: false, why: 'A change of scene alone is a weaker motivation' } : words >= 4 ? { met: true, why: 'A real reason: ' + t.slice(0, 90) } : { met: null, why: 'Only a few words: "' + t + '"' }; }
        if (!r && a.text && corner === 'time') r = { met: null, why: '"' + a.text.slice(0, 80) + '"' };
        if (r && (!best || (r.met === true && best.met !== true) || (best.met === null && r.met === false))) best = r;
      }
      out[corner] = best || { met: null, why: 'Not answered yet' };
    }
    return out;
  }
  // Tim's plain line, from his own ticks
  const triangleLine = n => n >= 3 ? 'Three of three: ready for the fee conversation' : n === 2 ? 'Two of three: ready for the fee conversation' : n === 1 ? 'One of three: keep the conversation going' : 'None of three yet: keep the conversation going';
  // the triangle drawn: corners Time (top), Motivation (bottom left) and Price (bottom right), each filled when Tim has ticked it; a text
  // summary for screen readers. ticks: { time, motivation, price } booleans
  function triangleSvg(ticks) {
    const t = ticks || {}, P = { time: [140, 42], motivation: [52, 184], price: [228, 184] }, L = { time: 'Time', motivation: 'Motivation', price: 'Price' };
    const n = ['time', 'motivation', 'price'].filter(k => t[k]).length;
    const alt = 'Triangle: ' + ['time', 'motivation', 'price'].map(k => L[k] + (t[k] ? ' ticked' : ' not ticked')).join(', ') + '. ' + triangleLine(n) + '.';
    return '<svg class="qa-tri" viewBox="0 0 280 222" role="img" aria-label="' + esc(alt) + '"><title>' + esc(alt) + '</title>'
      + '<polygon class="qa-tri-edge" points="140,42 52,184 228,184"/>'
      + ['time', 'motivation', 'price'].map(k => '<circle class="qa-tri-dot' + (t[k] ? ' on' : '') + '" data-corner="' + k + '" cx="' + P[k][0] + '" cy="' + P[k][1] + '" r="15"/>'
        + (t[k] ? '<path class="qa-tri-tick" d="M' + (P[k][0] - 6) + ' ' + P[k][1] + ' l4 5 l9 -10"/>' : '')
        + '<text class="qa-tri-l" x="' + P[k][0] + '" y="' + (k === 'time' ? 16 : 216) + '" text-anchor="middle">' + L[k] + '</text>').join('') + '</svg>';
  }

  /* ── the boxes (098): the same questions, each beside the part of the page it is about. The page says where (o.hosts: { heard, price,
     campaign, close }: elements to fill; one that's missing sends its questions to close) and what to load and save, as the overlay
     below. Saved as they go, one at a time, in order; what hasn't saved is kept on the device (o.keep) until it has, says so, and
     goes again when the signal is back. Beside each kept answer is the saved one it was written over (was): if a different one has been saved
     since, from another device or with Tim, that newer one stays, and what was kept here is shown under it for them to choose. o: { set, places, hosts, keep, preview, load, save, who: { load, pick }, whoId (already chosen), onWho }. Presenting,
     who: the first box touched asks who's answering, and every box then answers for them.
     Returns { flush, who, stop }. ── */
  const KEEP = 'qaKept:';
  const kept = { read: k => { try { return JSON.parse(localStorage.getItem(KEEP + k)) || {}; } catch (_) { return {}; } },
    write: (k, v) => { try { if (Object.keys(v).length) localStorage.setItem(KEEP + k, JSON.stringify(v)); else localStorage.removeItem(KEEP + k); return true; } catch (_) { return false; } } };
  const sameAnswer = (a, b) => ['text', 'choice', 'date', 'ticked', 'comment'].every(f => ((a || {})[f] || '') === ((b || {})[f] || ''));
  function boxes(o) {
    const B = { set: priSet(o.set), places: o.places || placesOf(priSet(o.set)), answers: {}, suggestions: {}, dirty: {}, note: {}, whoId: '', people: [], loaded: !o.load && !o.who, failed: '', picking: false, busy: false, dead: false, timer: 0, open: {}, change: {}, seed: {}, was: {}, clash: {}, off: false };
    const hosts = o.hosts || {}, id = (k, x) => 'qb_' + k + '_' + x;
    const at = q => { const p = B.places[q.key] || 'close'; return hosts[p] ? p : 'close'; };
    const keepKey = () => o.preview || !o.keep ? '' : o.keep + (o.who ? '|' + B.whoId : '');
    const stash = () => { const k = keepKey(); return !k || kept.write(k, Object.assign({}, B.dirty, Object.keys(B.dirty).length ? { '~was': B.was } : {}, Object.keys(B.clash).length ? { '~clash': B.clash } : {})); };
    // what this device holds, against what is saved now: the same goes, one written over the answer still there is sent, and any other waits for a choice
    function settle(dirty, was) {
      B.dirty = {}; B.was = {};
      Object.keys(dirty).filter(k => k[0] !== '~').forEach(k => { const d = dirty[k], a = B.answers[k] || null; if (a && sameAnswer(d, a) && !d.confirmed) return;
        if (!a || (was[k] !== undefined && sameAnswer(a, was[k]))) { B.dirty[k] = d; B.was[k] = a; } else B.clash[k] = d; });
      Object.keys(B.clash).forEach(k => { if (sameAnswer(B.clash[k], B.answers[k])) delete B.clash[k]; }); stash();
    }
    const holds = () => { const k = keepKey(), m = k ? kept.read(k) : {}; B.clash = m['~clash'] || {}; settle(m, m['~was'] || {}); };
    const val = q => B.dirty[q.key] || B.answers[q.key] || B.seed[q.key] || {};
    const words = (q, s) => [s.choice, s.date ? longDay(s.date) : '', s.ticked ? (q.tick || DEFAULT_TICK) : '', s.text, s.comment].filter(Boolean).join('. ');
    const note = q => B.note[q.key] || {};
    function form(q) {
      const v = val(q), n = note(q), sug = !B.answers[q.key] && !B.dirty[q.key] && !B.change[q.key] ? B.suggestions[q.key] : null;
      const head = '<div class="qb-q" data-qb="' + esc(q.key) + '"><h4 class="qb-t" id="' + id(q.key, 'h') + '">' + esc(q.text) + '</h4>' + (q.help ? '<p class="qa-help">' + esc(q.help) + '</p>' : '');
      const cl = B.clash[q.key] ? '<div class="qa-sug qb-clash" role="group" aria-label="An answer kept on this device"><p class="qa-sug-h">This was written on this device before it could be saved. Since then, the answer above was saved.</p><p class="qa-sug-t">' + esc(words(q, B.clash[q.key])) + '</p><div class="qb-row"><button type="button" class="qa-btn" data-qb-mine>Use this instead</button><button type="button" class="qa-btn" data-qb-theirs>Keep the answer above</button></div></div>' : '';
      const foot = cl + '<p class="qb-s" role="status" data-kind="' + esc(n.k || '') + '">' + esc(n.t || '') + (n.again ? ' <button type="button" class="qb-again" data-qb-again>Try again</button>' : '') + '</p></div>';
      if (sug) return head + '<div class="qa-sug"><p class="qa-sug-h">From what you\'ve told Tim so far:</p><p class="qa-sug-t">' + esc(words(q, sug)) + '</p><p class="qa-sug-q">Is that still right?</p><div class="qb-row"><button type="button" class="qa-btn primary" data-qb-yes>Yes, that\'s right</button><button type="button" class="qa-btn" data-qb-change>Change it</button></div></div>' + foot;
      const lab = 'aria-labelledby="' + id(q.key, 'h') + '"';
      const ch = q.type === 'choice' ? '<div class="qa-choices" role="radiogroup" ' + lab + '>' + q.choices.map((c, i) => '<button type="button" class="qa-chip" role="radio" aria-checked="' + (v.choice === c) + '" data-choice="' + esc(c) + '" tabindex="' + (v.choice === c || (!q.choices.includes(v.choice) && !i) ? 0 : -1) + '">' + esc(c) + '</button>').join('') + '</div>' : '';
      const dt = q.type === 'date' ? '<label class="qa-f" for="' + id(q.key, 'd') + '">A date</label><input type="date" id="' + id(q.key, 'd') + '" data-qb-f="date" value="' + esc(v.date || '') + '">' : '';
      const tk = q.type === 'tick' ? '<label class="qa-tick"><input type="checkbox" data-qb-f="ticked"' + (v.ticked ? ' checked' : '') + '> ' + esc(q.tick || DEFAULT_TICK) + '</label>' : '';
      const tx = q.type !== 'choice' || v.text ? '<label class="qa-f" for="' + id(q.key, 't') + '">' + (q.type === 'text' ? 'Your answer' : q.type === 'tick' ? 'Or in your own words' : 'In your own words') + '</label><textarea id="' + id(q.key, 't') + '" data-qb-f="text" rows="2" maxlength="' + LEN.answer + '">' + esc(v.text || '') + '</textarea>' : '';
      const cm = v.comment || B.open[q.key] ? '<label class="qa-f" for="' + id(q.key, 'c') + '">Your comment</label><textarea id="' + id(q.key, 'c') + '" data-qb-f="comment" rows="2" maxlength="' + LEN.comment + '">' + esc(v.comment || '') + '</textarea>' : '<button type="button" class="qb-add" data-qb-comment>Add a comment</button>';
      return head + ch + dt + tk + tx + cm + foot;
    }
    const whoWord = () => B.whoId === TOGETHER ? TOGETHER_NAME : ((B.people || []).find(p => p.id === B.whoId) || {}).name || '';
    function inner(p) {
      const qs = shownQs(B.set).filter(q => at(q) === p); if (!qs.length) return '';
      const pv = o.preview ? '<p class="qa-preview">This is how the seller sees it. Nothing you enter here is saved.</p>' : '';
      if (B.failed) return pv + '<p class="qa-msg" data-kind="err">' + esc(B.failed) + '</p><div class="qb-row"><button type="button" class="qa-btn" data-qb-reload>Try again</button></div>';
      if (!B.loaded) return '<p class="qa-help">Loading...</p>';
      if (o.who && (!B.whoId || B.picking === p)) return '<h4 class="qb-t">' + (B.whoId ? 'Who\'s answering now?' : qs.map(q => esc(q.text)).join('<br>')) + '</h4><p class="qa-help">Who\'s answering? Saved for them, as answered with Tim in person.</p><div class="qa-who" role="group" aria-label="Who\'s answering?">'
        + B.people.map(x => '<button type="button" class="qa-who-b" data-qb-who="' + esc(x.id) + '"><span>' + esc(x.name) + '</span></button>').join('') + '<button type="button" class="qa-who-b" data-qb-who="' + TOGETHER + '"><span>' + TOGETHER_NAME + '</span></button></div><p class="qa-msg" role="status">' + esc(B.note.who || '') + '</p>';
      return pv + (o.who ? '<p class="qa-whonow">Answering: <strong translate="no">' + esc(whoWord()) + '</strong> <button type="button" class="qb-again" data-qb-turn>Change</button></p>' : '') + qs.map(form).join('');
    }
    function paint(only) {
      if (B.dead) return;
      PLACES.forEach(p => { const h = hosts[p]; if (!h || (only && only !== p)) return; const t = inner(p); h.hidden = !t; if (!t) { h.innerHTML = ''; return; }
        const f = document.activeElement && h.contains(document.activeElement) ? document.activeElement : null, fid = f && (f.id || ''), sel = fid && 'selectionStart' in f && f.tagName === 'TEXTAREA' ? [f.selectionStart, f.selectionEnd] : null, ch = f && f.dataset.choice, fq = f && f.closest('[data-qb]');
        h.innerHTML = t; wire(h, p);
        if (f) { const g = fid ? document.getElementById(fid) : ch != null && fq ? [...h.querySelectorAll('[data-qb="' + fq.dataset.qb + '"] .qa-chip')].find(x => x.dataset.choice === ch) : null; if (g) { g.focus({ preventScroll: true }); if (sel) try { g.setSelectionRange(sel[0], sel[1]); } catch (_) { } } } });
    }
    // only the status line, so nothing being typed is ever redrawn
    function tell(key, t, k, again) { B.note[key] = { t, k, again }; PLACES.forEach(p => { const h = hosts[p], e = h && h.querySelector('[data-qb="' + key + '"] .qb-s'); if (!e) return; e.dataset.kind = k || ''; e.textContent = t || ''; if (again) { e.insertAdjacentHTML('beforeend', ' <button type="button" class="qb-again" data-qb-again>Try again</button>'); e.querySelector('button').addEventListener('click', () => flush()); } }); }
    function set(q, f, v, wait) {
      if (!B.dirty[q.key]) B.was[q.key] = B.answers[q.key] || null;
      const d = B.dirty[q.key] = Object.assign({}, val(q)); if (f) d[f] = v; delete d.confirmed; delete d.q; delete d.type; delete d.with_tim;
      if (B.change[q.key]) d.from_suggestion = true;
      const held = stash(); tell(q.key, o.preview ? '' : held ? 'Saving...' : 'Saving... Keep this page open: this device can\'t hold your answer.', '');
      clearTimeout(B.timer); B.timer = setTimeout(flush, wait ? 900 : 0);
    }
    function wire(h, p) {
      const q0 = e => { const x = e.closest('[data-qb]'); return x && B.set.qs.find(q => q.key === x.dataset.qb); };
      h.querySelectorAll('.qa-chip').forEach(b => { const q = q0(b), pick = () => { set(q, 'choice', b.dataset.choice); h.querySelectorAll('[data-qb="' + q.key + '"] .qa-chip').forEach(x => { const on = x.dataset.choice === b.dataset.choice; x.setAttribute('aria-checked', String(on)); x.tabIndex = on ? 0 : -1; }); };
        b.addEventListener('click', pick); b.addEventListener('keydown', e => { const d = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (!d) return; e.preventDefault(); const all = [...b.parentNode.children], n = all[(all.indexOf(b) + d + all.length) % all.length]; n.focus(); n.click(); }); });
      h.querySelectorAll('[data-qb-f]').forEach(i => { const q = q0(i), f = i.dataset.qbF; if (f === 'ticked') i.addEventListener('change', () => set(q, f, i.checked)); else if (f === 'date') i.addEventListener('change', () => set(q, f, i.value)); else { i.addEventListener('input', () => set(q, f, i.value, true)); i.addEventListener('change', () => { if (B.dirty[q.key]) flush(); }); } });
      h.querySelectorAll('[data-qb-comment]').forEach(b => b.addEventListener('click', () => { const q = q0(b); B.open[q.key] = true; paint(p); const c = document.getElementById(id(q.key, 'c')); if (c) c.focus(); }));
      h.querySelectorAll('[data-qb-again]').forEach(b => b.addEventListener('click', () => flush()));
      h.querySelectorAll('[data-qb-yes]').forEach(b => b.addEventListener('click', () => { const q = q0(b); B.was[q.key] = B.answers[q.key] || null; B.dirty[q.key] = Object.assign({}, B.suggestions[q.key], { confirmed: true }); stash(); paint(p); flush(); }));
      h.querySelectorAll('[data-qb-change]').forEach(b => b.addEventListener('click', () => { const q = q0(b); B.change[q.key] = true; B.seed[q.key] = B.suggestions[q.key]; paint(p); const g = h.querySelector('[data-qb="' + q.key + '"] input, [data-qb="' + q.key + '"] textarea, [data-qb="' + q.key + '"] .qa-chip'); if (g) g.focus(); }));
      h.querySelectorAll('[data-qb-mine], [data-qb-theirs]').forEach(b => b.addEventListener('click', () => { const q = q0(b), mine = B.clash[q.key], use = b.hasAttribute('data-qb-mine'); delete B.clash[q.key]; if (use) { B.was[q.key] = B.answers[q.key] || null; B.dirty[q.key] = mine; } stash(); paint(p); if (use) flush();
        const g = h.querySelector('[data-qb="' + q.key + '"] input, [data-qb="' + q.key + '"] textarea, [data-qb="' + q.key + '"] .qa-chip[tabindex="0"]'); if (g) g.focus({ preventScroll: true }); }));
      h.querySelectorAll('[data-qb-who]').forEach(b => b.addEventListener('click', () => pick(b.dataset.qbWho, p)));
      h.querySelectorAll('[data-qb-turn]').forEach(b => b.addEventListener('click', async () => { if (await flush()) { B.picking = p; paint(p); } }));
      h.querySelectorAll('[data-qb-reload]').forEach(b => b.addEventListener('click', start));
    }
    async function pick(w, p) {
      B.note.who = 'Opening...'; paint(p); let r = null;
      try { r = await o.who.pick(w); } catch (e) { B.note.who = (e && e.message) || 'This didn\'t open. Try again.'; return paint(p); }
      if (B.dead) return; B.whoId = w; B.picking = false; B.note = {}; B.change = {}; B.open = {}; B.answers = (r && r.answers) || {}; B.suggestions = {}; if (r && r.set) B.set = priSet(r.set);
      B.off = false; holds(); if (o.onWho) o.onWho(w, whoWord()); paint(); flush();
    }
    // one at a time, in order; a value typed over while its save was on the way goes again after it
    let running = null;
    // no signal earlier: read what is saved now before anything kept here is sent
    async function reread() {
      let r; try { r = o.who ? await o.who.pick(B.whoId) : o.load ? await o.load() : null; } catch (_) { return false; } if (B.dead || !r) return !B.dead;
      if (!o.who) B.data = r; B.answers = Object.assign({}, r.answers || {}, o.who ? {} : r.shared || {}); const c = Object.keys(B.clash).length, had = Object.keys(B.dirty); B.off = false; settle(B.dirty, B.was); had.filter(k => !B.dirty[k]).forEach(k => tell(k, 'Saved', 'ok')); if (Object.keys(B.clash).length !== c) paint(); return true;
    }
    function flush() {
      clearTimeout(B.timer); if (running) return running.then(() => Object.keys(B.dirty).length ? flush() : true);
      running = (async () => { let ok = true;
        if (B.off && Object.keys(B.dirty).length && !(await reread())) { Object.keys(B.dirty).forEach(k => tell(k, 'Not saved yet. Check you have signal, then try again.', 'err', true)); return false; }
        for (const key of Object.keys(B.dirty)) {
          const q = B.set.qs.find(x => x.key === key && !x.off), d = B.dirty[key]; if (!q) { delete B.dirty[key]; continue; }
          const s = B.suggestions[key], v = answerOf(q, d.from_suggestion && s && sameAnswer(d, s) ? Object.assign({}, d, { confirmed: true }) : d);
          if (!v) { delete B.dirty[key]; stash(); tell(key, B.answers[key] ? 'An answer can be changed, but not left empty. Your earlier one is still saved.' : '', B.answers[key] ? 'err' : ''); continue; }
          if (sameAnswer(v, B.answers[key]) && !v.confirmed) { delete B.dirty[key]; stash(); tell(key, o.preview ? '' : 'Saved', 'ok'); continue; }
          if (o.preview) { B.answers[key] = v; delete B.dirty[key]; continue; }
          let r = null; try { r = await o.save(key, v, B.whoId); } catch (_) { r = null; }
          if (B.dead) return false;
          if (!r || !r.ok) { ok = false; tell(key, (r && r.message) || 'Not saved yet. Check you have signal, then try again.', 'err', true); if (!r || r.offline) { B.off = true; Object.keys(B.dirty).filter(k => k !== key).forEach(k => tell(k, 'Not saved yet.', 'err', true)); break; } continue; }
          B.answers[key] = v; B.was[key] = v; if (B.dirty[key] === d) { delete B.dirty[key]; delete B.was[key]; tell(key, 'Saved', 'ok'); } stash();
        } return ok; })().finally(() => { running = null; });
      return running.then(ok => ok && Object.keys(B.dirty).length ? flush() : ok);
    }
    const back = () => { if (Object.keys(B.dirty).length) flush(); };
    async function start() {
      B.failed = ''; paint();
      try {
        if (o.who) { const w = await o.who.load(); B.people = (w && w.people) || []; if (o.whoId && (o.whoId === TOGETHER || B.people.some(x => x.id === o.whoId))) { B.loaded = true; return pick(o.whoId); } }
        else if (o.load) { const r = B.data = await o.load(); if (r && r.set) B.set = priSet(r.set); if (r && r.places) B.places = r.places; B.answers = Object.assign({}, (r && r.answers) || {}, (r && r.shared) || {}); B.suggestions = (r && r.suggestions) || {}; }
        B.loaded = true;
      } catch (e) { B.failed = (e && e.message) || 'This didn\'t open. Check you have signal, then try again.'; }
      if (B.dead) return; if (!o.who && B.loaded) holds(); paint(); if (!o.who) back();
    }
    window.addEventListener('online', back); start();
    return { flush, start, get whoId() { return B.whoId; }, get set() { return B.set; }, get data() { return B.data || null; }, get waiting() { return Object.keys(B.dirty).length; }, stop() { stash(); B.dead = true; clearTimeout(B.timer); window.removeEventListener('online', back); } };
  }

  /* ── the overlay: one question at a time, Back and Next, "3 of 9", a close button; Esc closes; focus stays inside and goes back to
     the button that opened it (the shared pattern of lightbox-core.js). o: { set, load: async () => ({ answers, suggestions }),
     save: async (key, value) => ({ ok, message }), finish: async () => ({ ok }), preview: bool, opener }
     098: only for a copy sealed before the boxes (look 13 and below) and as Tim's preview; presenting, the boxes ask who is answering. ── */
  let box = null, st = null;
  function build() {
    box = document.createElement('div'); box.className = 'qa-ov'; box.hidden = true;
    box.setAttribute('role', 'dialog'); box.setAttribute('aria-modal', 'true');
    box.innerHTML = '<div class="qa-card"><div class="qa-top"><h2 class="qa-title" id="qaTitle"></h2><button type="button" class="qa-x" aria-label="Close">×</button></div><div class="qa-body" id="qaBody"></div></div>';
    box.setAttribute('aria-labelledby', 'qaTitle');
    document.body.appendChild(box);
    box.addEventListener('click', e => { if (e.target === box || e.target.closest('.qa-x')) close(); });
    box.addEventListener('keydown', e => {
      if (e.key === 'Escape') { e.preventDefault(); close(); return; }
      if (e.key === 'Tab') { const f = [...box.querySelectorAll('button, input, textarea, select, [tabindex="0"]')].filter(x => !x.disabled && x.offsetParent !== null);
        if (!f.length) return; const i = f.indexOf(document.activeElement); e.preventDefault(); f[(i + (e.shiftKey ? -1 : 1) + f.length) % f.length].focus(); }
    });
    document.addEventListener('focusin', e => { if (st && !box.contains(e.target)) { const x = box.querySelector('.qa-x'); if (x) x.focus(); } });
  }
  const say = (t, k) => { const m = box.querySelector('.qa-msg'); if (m) { m.textContent = t || ''; m.dataset.kind = k || ''; } };
  const TOGETHER = 'together', TOGETHER_NAME = 'All of us together';
  function paint() {
    const qs = shownQs(st.set), body = box.querySelector('#qaBody');
    box.querySelector('.qa-title').textContent = st.set.title;
    const pv = st.preview ? '<p class="qa-preview">Preview: this is how the seller sees it. Nothing you enter here is saved.</p>' : '';
    if (st.i < 0) {
      body.innerHTML = pv + '<p class="qa-pre">' + esc(st.set.feePreamble) + '</p><div class="qa-nav"><span></span><button type="button" class="qa-btn primary" data-qa="start">' + (Object.keys(st.answers).length ? 'Carry on' : 'Start') + '</button></div><p class="qa-msg" role="status"></p>';
    } else if (st.i >= qs.length) {
      body.innerHTML = pv + '<p class="qa-thanks" tabindex="-1">' + esc(st.set.thanks) + '</p><div class="qa-nav">' + '<span></span><button type="button" class="qa-btn primary" data-qa="close">Close</button></div>';
    } else {
      const q = qs[st.i], a = st.answers[q.key] || {}, sug = !st.answers[q.key] && !st.editing[q.key] ? (st.suggestions || {})[q.key] : null, d = st.draft[q.key] || a;
      const ch = q.type === 'choice' ? '<div class="qa-choices" role="radiogroup" aria-labelledby="qaQ">' + q.choices.map(c => '<button type="button" class="qa-chip" role="radio" aria-checked="' + (d.choice === c) + '" data-choice="' + esc(c) + '">' + esc(c) + '</button>').join('') + '</div>' : '';
      const dt = q.type === 'date' ? '<label class="qa-f" for="qaDate">A date <span class="qa-opt">(optional)</span></label><input type="date" id="qaDate" value="' + esc(d.date || '') + '">' : '';
      const tk = q.type === 'tick' ? '<label class="qa-tick"><input type="checkbox" id="qaTick"' + (d.ticked ? ' checked' : '') + '> ' + esc(q.tick || DEFAULT_TICK) + '</label>' : '';
      const tx = '<label class="qa-f" for="qaText">' + (q.type === 'text' ? 'Your answer' : 'Anything to add <span class="qa-opt">(optional)</span>') + '</label><textarea id="qaText" rows="3" maxlength="' + LEN.answer + '">' + esc(d.text || '') + '</textarea>';
      const sg = sug ? '<div class="qa-sug"><p class="qa-sug-h">From what you\'ve told Tim so far:</p><p class="qa-sug-t">' + esc([sug.choice, sug.date ? longDay(sug.date) : '', sug.ticked ? (q.tick || DEFAULT_TICK) : '', sug.text].filter(Boolean).join('. ')) + '</p><p class="qa-sug-q">Is that still right?</p>'
        + '<div class="qa-nav"><button type="button" class="qa-btn primary" data-qa="yes">Yes, that\'s right</button><button type="button" class="qa-btn" data-qa="change">Change it</button></div></div>' : '';
      body.innerHTML = pv + '<p class="qa-at" aria-live="polite">' + (st.i + 1) + ' of ' + qs.length + '</p><h3 class="qa-q" id="qaQ" tabindex="-1">' + esc(q.text) + '</h3>' + (q.help ? '<p class="qa-help">' + esc(q.help) + '</p>' : '')
        + (sg || ch + dt + tk + tx) + '<div class="qa-nav"><button type="button" class="qa-btn" data-qa="back">Back</button>' + (sg ? '' : '<button type="button" class="qa-btn primary" data-qa="next">' + (st.i === qs.length - 1 ? 'Finish' : 'Next') + '</button>') + '</div><p class="qa-msg" role="status"></p>';
      body.querySelectorAll('.qa-chip').forEach(b => b.addEventListener('click', () => { read(); const dr = st.draft[q.key] = Object.assign({}, st.draft[q.key] || a); dr.choice = dr.choice === b.dataset.choice ? '' : b.dataset.choice;
        body.querySelectorAll('.qa-chip').forEach(x => x.setAttribute('aria-checked', String(x.dataset.choice === dr.choice))); }));
    }
    body.querySelectorAll('[data-qa]').forEach(b => b.addEventListener('click', () => act(b.dataset.qa)));
    const f = body.querySelector('#qaQ, .qa-thanks, [data-qa="start"]'); if (f) f.focus();
  }
  function read() {
    const qs = shownQs(st.set), q = qs[st.i]; if (!q || !box.querySelector('#qaText')) return;
    const dr = st.draft[q.key] = Object.assign({}, st.draft[q.key] || st.answers[q.key] || {});
    dr.text = box.querySelector('#qaText').value; const dt = box.querySelector('#qaDate'), tk = box.querySelector('#qaTick');
    if (dt) dr.date = dt.value; if (tk) dr.ticked = tk.checked;
  }
  async function keep(q, v) {
    const val = answerOf(q, v); if (!val) return true;
    const prev = st.answers[q.key]; if (prev && JSON.stringify(prev) === JSON.stringify(val)) return true;
    if (!st.preview) { const r = await st.save(q.key, val); if (!r || !r.ok) { say((r && r.message) || 'That didn\'t save. Check you have signal, then try again.', 'err'); return false; } }
    st.answers[q.key] = val; delete st.draft[q.key]; return true;
  }
  async function act(k) {
    const qs = shownQs(st.set), q = qs[st.i];
    if (k === 'close') return close();
    if (k === 'start') { st.i = Math.max(0, qs.findIndex(x => !st.answers[x.key])); if (st.i < 0 || !qs.length) st.i = 0; return paint(); }
    if (k === 'change') { const s = (st.suggestions || {})[q.key] || {}; st.editing[q.key] = true; st.draft[q.key] = Object.assign({ from_suggestion: true }, s); return paint(); }
    if (k === 'yes') { const s = (st.suggestions || {})[q.key] || {}; if (!(await keep(q, Object.assign({}, s, { confirmed: true })))) return; st.i++; return st.i >= qs.length ? done() : paint(); }
    if (k === 'back') { read(); if (q && st.draft[q.key] && !(await keep(q, st.draft[q.key]))) return; st.i--; return paint(); }
    if (k === 'next') {
      read(); const dr = st.draft[q.key];
      if (dr && dr.from_suggestion) { const s = (st.suggestions || {})[q.key] || {}; if (['text', 'choice', 'date', 'ticked'].every(f => (dr[f] || '') === (s[f] || ''))) { dr.confirmed = true; delete dr.from_suggestion; } }
      if (dr && !(await keep(q, dr))) return; st.i++; return st.i >= qs.length ? done() : paint();
    }
  }
  async function done() { if (!st.preview && st.finish) { try { await st.finish(); } catch (_) { } } st.i = shownQs(st.set).length; paint(); }
  async function open(o) {
    if (typeof document === 'undefined') return false;
    if (!box) build();
    if (st) close(true);
    st = { set: priSet(o.set), preview: !!o.preview, save: o.save, finish: o.finish, opener: o.opener || document.activeElement, answers: {}, suggestions: {}, draft: {}, editing: {}, i: -1, overflow: document.documentElement.style.overflow };
    box.hidden = false; document.documentElement.style.overflow = 'hidden'; document.documentElement.classList.add('qa-on');
    box.querySelector('#qaBody').innerHTML = '<p class="qa-pre">Loading...</p>'; box.querySelector('.qa-title').textContent = st.set.title; box.querySelector('.qa-x').focus();
    if (o.load) { try { const r = await o.load(); if (!st) return false; if (r && r.set) st.set = priSet(r.set); st.answers = (r && r.answers) || {}; st.suggestions = (r && r.suggestions) || {}; if (r && r.finished && shownQs(st.set).every(q => st.answers[q.key])) st.i = shownQs(st.set).length; }
      catch (e) { if (!st) return false; box.querySelector('#qaBody').innerHTML = '<p class="qa-msg" data-kind="err">' + esc((e && e.message) || 'This didn\'t open. Check you have signal, then try again.') + '</p>'; return true; } }
    paint(); return true;
  }
  function close(quiet) {
    if (!st) return; const s = st; st = null; box.hidden = true; document.documentElement.style.overflow = s.overflow || ''; document.documentElement.classList.remove('qa-on');
    box.querySelector('#qaBody').innerHTML = ''; box.querySelector('.qa-title').textContent = '';   // no question or name stays behind
    if (!quiet && s.opener && s.opener.focus && document.contains(s.opener)) s.opener.focus({ preventScroll: true });
  }
  window.QA = { STANDARD, newer, STD_KEYS, TYPES, TYPE_NAMES, COUNTS, COUNT_NAMES, LEN, MAX_QS, MIN_CH, MAX_CH, DEFAULT_TITLE, DEFAULT_PREAMBLE, DEFAULT_THANKS, DEFAULT_TICK, OTHER_AGENTS_NOTE, LOCKED_TEXT,
    TOGETHER, TOGETHER_NAME, keyOk, newKey, priSet, shownQs, answerOf, answerWords, PLACES, placeOf, placesOf, boxes, longDay, triangle, triangleLine, triangleSvg, money, open, close, get isOpen() { return !!st; } };
})();
