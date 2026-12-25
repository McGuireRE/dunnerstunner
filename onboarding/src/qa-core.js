/* The question engine (migration 050, Tim, 1 December 2026): one place for a set of questions a vendor answers one at a time, so "Your
   priorities" on the appraisal, and later LW4's presentation mode and the appointment confirmations, share it. No database or page state
   here: the set's shape and its cleaning rule (the same as 050's ap_pri_set, which a test compares), what an answer may hold, the
   suggestions for Tim's triangle, and the overlay itself (opened by the page with what to load and where to save).

   A set: { title, feePreamble, thanks, qs: [{ key, text, type, choices, tick, help, off, counts }] }
     type    text (open text only), choice (tap choices plus text), date (a date plus text), tick (a tick plus text)
     counts  which corner of Tim's triangle it can suggest: time, motivation, price or none. For a choice question that counts toward a
             corner, the first choice is the one that meets it.
     key     stable: an answer stays attached when the wording changes; Tim's own questions get pri_c_xxxxxxxx.
   An answer: { q (the wording they saw), type, text, choice, date, ticked, confirmed (a suggestion they confirmed as it was), from_suggestion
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
  const LEN = { title: 80, feePreamble: 600, thanks: 300, text: 300, help: 200, choice: 60, tick: 80, answer: 2000 };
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
    { key: 'pri_met_all', text: 'Have you met with everyone you planned to?', type: 'choice', choices: ['Yes', 'Still one or two to see'], counts: 'none' },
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
  const shownQs = set => (set && set.qs || []).filter(q => !q.off);
  // what an answer to q may hold (050 vendor_priorities_save checks the same); returns the value or null when there is nothing in it
  function answerOf(q, v) {
    if (!q || !v || typeof v !== 'object') return null;
    const text = String(v.text == null ? '' : v.text).trim().slice(0, LEN.answer), o = { q: q.text, type: q.type };
    if (text) o.text = text;
    if (q.type === 'choice' && q.choices.includes(v.choice)) o.choice = v.choice;
    if (q.type === 'date' && /^\d{4}-\d{2}-\d{2}$/.test(String(v.date || ''))) o.date = v.date;
    if (q.type === 'tick' && v.ticked === true) o.ticked = true;
    if (!o.text && !o.choice && !o.date && !o.ticked) return null;
    if (v.confirmed === true) o.confirmed = true; else if (v.from_suggestion === true) o.from_suggestion = true;
    return o;
  }
  // an answer in words, for Tim's card
  const answerWords = a => !a ? '' : [a.choice, a.date ? longDay(a.date) : '', a.ticked ? (a.tickLabel || DEFAULT_TICK) : '', a.text].filter(Boolean).join('. ');
  const longDay = d => { const x = new Date(String(d) + 'T12:00:00'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }); };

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

  /* ── the overlay: one question at a time, Back and Next, "3 of 9", a close button; Esc closes; focus stays inside and goes back to
     the button that opened it (the shared pattern of lightbox-core.js). o: { set, load: async () => ({ answers, suggestions }),
     save: async (key, value) => ({ ok, message }), finish: async () => ({ ok }), preview: bool, opener }
     053: presenting mode adds who: { load: async () => ({ people: [{ id, name, started }], together_started }), pick: async (id) => ({ set,
     answers, finished }) }. The overlay first asks "Who's answering?" (each owner, or "All of us together"); save and finish then get the
     chosen id as a last argument, every screen says who is answering with Tim, and the thank-you offers "Someone else's turn". ── */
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
  const whoName = id => id === TOGETHER ? TOGETHER_NAME : ((st.people || []).find(p => p.id === id) || {}).name || '';
  function paintWho() {
    const body = box.querySelector('#qaBody'), ps = st.people || [];
    box.querySelector('.qa-title').textContent = st.set.title;
    const opt = (id, name, started) => '<button type="button" class="qa-who-b" data-who="' + esc(id) + '"><span>' + esc(name) + '</span>' + (started ? '<span class="qa-who-s">Carry on</span>' : '') + '</button>';
    body.innerHTML = '<h3 class="qa-q" id="qaWhoH" tabindex="-1">Who\'s answering?</h3><p class="qa-help">Answers are saved for the person you choose, as answered with Tim in person.</p>'
      + '<div class="qa-who" role="group" aria-labelledby="qaWhoH">' + ps.map(p => opt(p.id, p.name, p.started)).join('') + opt(TOGETHER, TOGETHER_NAME, st.togetherStarted) + '</div>'
      + (ps.length ? '' : '<p class="qa-help">No owner on the property file has an email yet, so only "All of us together" can be chosen.</p>') + '<p class="qa-msg" role="status"></p>';
    body.querySelectorAll('[data-who]').forEach(b => b.addEventListener('click', () => pickWho(b.dataset.who)));
    const f = body.querySelector('#qaWhoH'); if (f) f.focus();
  }
  async function pickWho(id) {
    const s0 = st; say('Opening...', '');
    let r = null; try { r = await st.who.pick(id); } catch (e) { if (st === s0) say((e && e.message) || 'This didn\'t open. Check you have signal, then try again.', 'err'); return; }
    if (st !== s0) return;
    st.whoId = id; st.answers = (r && r.answers) || {}; st.suggestions = {}; st.draft = {}; st.editing = {}; if (r && r.set) st.set = priSet(r.set);
    st.i = r && r.finished && shownQs(st.set).every(q => st.answers[q.key]) ? shownQs(st.set).length : -1; paint();
  }
  function paint() {
    if (st.who && !st.whoId) return paintWho();
    const qs = shownQs(st.set), body = box.querySelector('#qaBody');
    box.querySelector('.qa-title').textContent = st.set.title;
    const pv = (st.preview ? '<p class="qa-preview">Preview: this is how the seller sees it. Nothing you enter here is saved.</p>' : '')
      + (st.whoId ? '<p class="qa-whonow">Answering: <strong>' + esc(whoName(st.whoId)) + '</strong>, with Tim in person</p>' : '');
    if (st.i < 0) {
      body.innerHTML = pv + '<p class="qa-pre">' + esc(st.set.feePreamble) + '</p><div class="qa-nav"><span></span><button type="button" class="qa-btn primary" data-qa="start">' + (Object.keys(st.answers).length ? 'Carry on' : 'Start') + '</button></div><p class="qa-msg" role="status"></p>';
    } else if (st.i >= qs.length) {
      body.innerHTML = pv + '<p class="qa-thanks" tabindex="-1">' + esc(st.set.thanks) + '</p><div class="qa-nav">' + (st.who ? '<button type="button" class="qa-btn" data-qa="other">Someone else\'s turn</button>' : '<span></span>') + '<button type="button" class="qa-btn primary" data-qa="close">Close</button></div>';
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
    if (!st.preview) { const r = await st.save(q.key, val, st.whoId); if (!r || !r.ok) { say((r && r.message) || 'That didn\'t save. Check you have signal, then try again.', 'err'); return false; } }
    st.answers[q.key] = val; delete st.draft[q.key]; return true;
  }
  async function act(k) {
    const qs = shownQs(st.set), q = qs[st.i];
    if (k === 'close') return close();
    if (k === 'other') { st.whoId = ''; st.i = -1; try { const w = await st.who.load(); if (st) { st.people = w.people || []; st.togetherStarted = !!w.together_started; } } catch (_) { } return st && paint(); }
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
  async function done() { if (!st.preview && st.finish) { try { await st.finish(st.whoId); } catch (_) { } } st.i = shownQs(st.set).length; paint(); }
  async function open(o) {
    if (typeof document === 'undefined') return false;
    if (!box) build();
    if (st) close(true);
    st = { set: priSet(o.set), preview: !!o.preview, save: o.save, finish: o.finish, who: o.who || null, whoId: '', people: [], togetherStarted: false, opener: o.opener || document.activeElement, answers: {}, suggestions: {}, draft: {}, editing: {}, i: -1, overflow: document.documentElement.style.overflow };
    box.hidden = false; document.documentElement.style.overflow = 'hidden'; document.documentElement.classList.add('qa-on');
    box.querySelector('#qaBody').innerHTML = '<p class="qa-pre">Loading...</p>'; box.querySelector('.qa-title').textContent = st.set.title; box.querySelector('.qa-x').focus();
    if (o.who) { try { const w = await o.who.load(); if (!st) return false; st.people = (w && w.people) || []; st.togetherStarted = !!(w && w.together_started); }
      catch (e) { if (!st) return false; box.querySelector('#qaBody').innerHTML = '<p class="qa-msg" data-kind="err">' + esc((e && e.message) || 'This didn\'t open. Check you have signal, then try again.') + '</p>'; return true; } }
    else if (o.load) { try { const r = await o.load(); if (!st) return false; if (r && r.set) st.set = priSet(r.set); st.answers = (r && r.answers) || {}; st.suggestions = (r && r.suggestions) || {}; if (r && r.finished && shownQs(st.set).every(q => st.answers[q.key])) st.i = shownQs(st.set).length; }
      catch (e) { if (!st) return false; box.querySelector('#qaBody').innerHTML = '<p class="qa-msg" data-kind="err">' + esc((e && e.message) || 'This didn\'t open. Check you have signal, then try again.') + '</p>'; return true; } }
    paint(); return true;
  }
  function close(quiet) {
    if (!st) return; const s = st; st = null; box.hidden = true; document.documentElement.style.overflow = s.overflow || ''; document.documentElement.classList.remove('qa-on');
    box.querySelector('#qaBody').innerHTML = ''; box.querySelector('.qa-title').textContent = '';   // no question or name stays behind
    if (!quiet && s.opener && s.opener.focus && document.contains(s.opener)) s.opener.focus({ preventScroll: true });
  }
  window.QA = { STANDARD, STD_KEYS, TYPES, TYPE_NAMES, COUNTS, COUNT_NAMES, LEN, MAX_QS, MIN_CH, MAX_CH, DEFAULT_TITLE, DEFAULT_PREAMBLE, DEFAULT_THANKS, DEFAULT_TICK, OTHER_AGENTS_NOTE, LOCKED_TEXT,
    TOGETHER, TOGETHER_NAME, keyOk, newKey, priSet, shownQs, answerOf, answerWords, longDay, triangle, triangleLine, triangleSvg, money, open, close, get isOpen() { return !!st; } };
})();
