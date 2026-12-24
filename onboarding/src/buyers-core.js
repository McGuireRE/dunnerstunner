/* buyers-core.js: Buyer development (onboarding/BUYER-DEVELOPMENT-PLAN.md), the parts that need no page: the story, the words that can't
   go in advertising, the spaces of a home, the copy an appraisal or an agreement carries, and the record kept on this device until it is
   saved. Loaded by the portal and by the tests (node). Nothing here talks to the database. */
(function (root) {
  'use strict';
  // Tim's own record of one sale, word for word. It is kept here once; do not add to it.
  const STORY_TITLE = 'Big enough to swing a cat';
  const STORY = 'In 2008, as the financial crisis hit, I had a neat but basic 90 square metre home to sell on a modest street of ex-state homes in Lower Hutt. Then the owner showed me the garage: three bays, 200 square metres, truck-height doors, a workshop and a soundproofed band room. So we didn\'t photograph a house. We photographed a life: his 60s American truck at the door, a guitar on its stand, the dog asleep on the concrete. The headline was "Big enough to swing a cat". Eleven groups came to the first open home, and ten of them were there for that garage: mechanics, builders, a plumber, an electrician. Eight made offers that day. That\'s why we start with who will love your home, and what they\'d do here.';
  const STORY_NOTE = 'Every home and market is different. This is one sale, not a promise.';
  const ASK = 'Who did you have in mind for this home?';
  const ASK_HELP = 'Who you were when you bought it and why it appealed, or who you pictured when you did it up.';
  const GUIDE = 'A guide to who the marketing is aimed at. It is not a promise about who will buy or what they will pay.';
  const SCHEDULE = 'Marketing Development';
  const MIRROR = 'Someone like you';
  const MAX = 5;   // besides the person they had in mind
  const LIMITS = { name: 80, who: 600, why: 600, use: 400, space: 60, premium_why: 200, note: 1000, summary: 1500, headline: 120, ad_line: 400, vision: 300, private_note: 4000, line: 300, words: 4000 };

  const str = v => String(v == null ? '' : v), trim = v => str(v).trim(), one = v => str(v).replace(/\s+/g, ' ').trim();

  // ── Words that can't say who a home suits (the Human Rights Act 1993), and words that promise ──
  // For the headline, the ad line and the campaign lists: his own words and the AI's alike. It flags; it never changes a word. The same
  // list is in fn/buyer_plan_shared.ts, and a test compares the two.
  const WHO_WORDS = [
    [/\b(young(er|est)?|elderly|seniors?|senior citizens?|retired|retirees?|retirement|pensioners?|millennials?|boomers?|gen ?[xyz]|teen(age(rs?)?|s)?|middle[- ]aged|over[- ]?[4-9]0s|(old(er)?|mature|aged) (couples?|buyers?|people|folks?|owners?))\b/i, 'age'],
    [/\b(famil(y|ies)(?! (room|bathroom|living|lounge|dining|kitchen))|couples?|married|newlyweds?|singles|single (person|people|buyers?|parents?|mums?|dads?|professionals?)|bachelors?|parents?|grandparents?|mums?|dads?|kids?|child(ren)?|empty[- ]nesters?|child[- ]free)\b/i, 'family status'],
    [/\b(m(ā|a)ori|p(ā|a)keh(ā|a)|pasifika|pacific islanders?|(asian|chinese|indian|korean|japanese|european|african|white|black|foreign) (buyers?|famil(y|ies)|people|couples?|owners?|communit(y|ies))|immigrants?|migrants?|foreigners?|ethnic\w*)\b/i, 'ethnicity'],
    [/\b(christians?|catholics?|muslims?|jewish|hindus?|buddhists?|sikhs?|religio(n|us)|church[- ]?goers?|people of faith)\b/i, 'religion'],
    [/\b(able[- ]bodied|disabled|disabilit(y|ies)|handicapped)\b/i, 'disability']
  ];
  const PROMISE_WORDS = /\b(guarantee[sd]?|promise[sd]?|(sure|certain|bound) to (sell|fetch|achieve|get)|will (sell|fetch|achieve|attract|get) |record price|top dollar|(best|highest|premium) price)\b/i;
  function flags(text) {
    const t = str(text), out = [];
    WHO_WORDS.forEach(([re, kind]) => { const m = re.exec(t); if (m) out.push({ kind, word: m[0].trim(), text: '"' + m[0].trim() + '" says who the home suits by ' + kind + '. Advertising can\'t do that (Human Rights Act). Describe the life instead.' }); });
    const p = PROMISE_WORDS.exec(t); if (p) out.push({ kind: 'promise', word: p[0].trim(), text: '"' + p[0].trim() + '" reads as a promise about the result. Say what the home offers instead.' });
    return out;
  }
  // the headline: 5 to 7 words, starting "To". A hint, never a rule.
  function headlineHint(text) {
    const t = one(text); if (!t) return '';
    const n = t.split(' ').length, bits = [];
    if (!/^to\b/i.test(t)) bits.push('start with "To"'); if (n < 5 || n > 7) bits.push('keep it to 5 to 7 words (this is ' + n + ')');
    return bits.length ? 'It works best if you ' + bits.join(' and ') + '.' : '';
  }

  // ── The home's spaces: its rooms, its outdoor and extra spaces, and any Tim added ──
  const listOf = v => Array.isArray(v) ? v.map(x => one(x && typeof x === 'object' ? (x.label || x.name || x.text || '') : x)).filter(Boolean)
    : str(v).split(/[,;\n]+/).map(one).filter(Boolean);
  const cap = s => s ? s.charAt(0).toUpperCase() + s.slice(1) : s;
  function spaces(rooms, facts, added, uses) {
    const out = [], seen = new Set(), put = s => { const t = cap(one(s)).slice(0, LIMITS.space), k = t.toLowerCase(); if (t && !seen.has(k)) { seen.add(k); out.push(t); } };
    (rooms || []).forEach(r => put(r && r.label));
    const fact = k => (facts || []).find(f => f && f.key === k && f.value_id !== null && f.source !== 'relab');
    ['extra_spaces', 'garaging', 'outdoor'].forEach(k => { const f = fact(k); if (!f) return;
      if (k === 'garaging') { if (one(Array.isArray(f.value) ? f.value.join(' ') : f.value) && !/^(no|none|0)\b/i.test(one(f.value)) && !out.some(s => /garage/i.test(s))) put('Garage'); return; }
      listOf(f.value).forEach(x => { if (!/^(no|none)\b/i.test(x)) put(x); }); });
    if (!out.length) ['Living areas', 'Kitchen', 'Bedrooms', 'Outdoors'].forEach(put);
    (added || []).forEach(put);
    (uses || []).forEach(u => put(u && u.space));   // a space already written about is never dropped from the page
    return out;
  }

  // ── The seller's own words, as one text ──
  // words: [{person, text}] from agent_buyers_get; the home's as a whole first, then each person's
  const wordsText = d => ((d && d.words) || []).map(w => trim(w.text)).filter(Boolean).join('\n\n');
  const mirrorOf = d => ((d && d.buyers) || []).find(b => b.kind === 'mirror') || null;

  // ── The copy an appraisal or an agreement carries ──
  // Only the chosen buyers, in the order of the cards (never the order of who'd pay more), and only what a seller may read
  function copyOf(d) {
    if (!d) return null;
    const p = d.plan || {}, mine = wordsText(d);
    const people = (d.buyers || []).filter(b => b.chosen && (one(b.name) || b.kind === 'mirror')).map(b => ({
      name: one(b.name) || MIRROR, who: b.kind === 'mirror' ? (trim(b.who) || mine).slice(0, 1200) : trim(b.who),
      uses: (b.uses || []).filter(u => u && one(u.space) && trim(u.use)).map(u => ({ space: one(u.space), use: trim(u.use) })) }));
    const o = { people, summary: trim(p.summary), vision: one(p.vision) };
    return people.length || o.summary || o.vision ? o : null;
  }
  // the same content, whatever order the database keeps its keys in
  const flat = v => Array.isArray(v) ? '[' + v.map(flat).join(',') + ']' : v && typeof v === 'object' ? '{' + Object.keys(v).sort().map(k => JSON.stringify(k) + ':' + flat(v[k])).join(',') + '}' : JSON.stringify(v === undefined ? null : v);
  const same = (a, b) => flat(a || null) === flat(b || null);
  const hasPlan = d => !!(d && (((d.buyers || []).some(b => b.chosen)) || (d.plan && (trim(d.plan.summary) || trim(d.plan.vision)))));
  const agreed = d => !!(d && d.plan && d.plan.agreed_at && one(d.plan.vision));
  // Schedule 8 as the agreement's set-up keeps it: what a seller may read, and the day it was agreed
  function schedule8(d) { const c = copyOf(d); return c ? { buyers: c.people, summary: c.summary, vision: c.vision, agreed_at: (d.plan && d.plan.agreed_at) || null } : null; }
  const has8 = m => !!(m && typeof m === 'object' && !Array.isArray(m) && ((Array.isArray(m.buyers) && m.buyers.length) || trim(m.summary) || trim(m.vision)));
  // Schedule 8 on every screen that shows Schedule 7. t: the page's translator for the fixed words (what Tim and the seller wrote stays theirs)
  function schedule8HTML(m, h) {
    if (!has8(m)) return '';
    const esc = h.esc, t = h.t || (x => x), para = x => trim(x).split(/\n{2,}/).filter(Boolean).map(p => '<p>' + esc(p).replace(/\n/g, '<br>') + '</p>').join('');
    return '<div class="s8">' + (trim(m.summary) ? '<div translate="no">' + para(m.summary) + '</div>' : '')
      + (Array.isArray(m.buyers) ? m.buyers : []).map(b => '<div class="s8-b" translate="no"><p><strong>' + esc(b.name) + '</strong></p>' + (trim(b.who) ? para(b.who) : '')
        + ((b.uses || []).length ? '<ul>' + b.uses.map(u => '<li><strong>' + esc(u.space) + ':</strong> ' + esc(u.use) + '</li>').join('') + '</ul>' : '') + '</div>').join('')
      + (trim(m.vision) ? '<p><strong>' + esc(t('Our shared vision')) + ':</strong> <span translate="no">' + esc(one(m.vision)) + '</span></p>' : '')
      + '<p class="small">' + esc(t(GUIDE)) + '</p></div>';
  }

  // ── The record kept on this device ──
  // One per home and person signed in: the newest read from the database, and what has been typed since. A send in the air is kept whole
  // under its own id (so the same send twice counts once); typing meanwhile waits beside it. Nothing typed leaves it until it is saved.
  //   { pid, base, server, plan: {}, buyers: { id: {...} }, words: { key: { v, was } }, send: null | { id, base, plan, buyers }, stale: null | {...}, err }
  const PLAN_KEYS = ['summary', 'headline', 'ad_line', 'vision', 'agreed', 'shots', 'tips', 'targets', 'spaces', 'private_note'];
  const recNew = pid => ({ pid, base: 0, server: null, plan: {}, buyers: {}, words: {}, send: null, stale: null, err: '' });
  const keys = o => Object.keys(o || {});
  const pending = r => !!(r && (r.send || keys(r.plan).length || keys(r.buyers).length || keys(r.words).length));
  const over = (a, b) => { const o = Object.assign({}, a); keys(b).forEach(k => { o[k] = Object.assign({}, o[k], b[k]); }); return o; };
  // what the page shows: the database's copy with everything typed since laid over it
  function doc(r) {
    const s = (r && r.server) || {}, patchP = Object.assign({}, r.send && r.send.plan, r.plan), patchB = over((r.send && r.send.buyers) || {}, r.buyers);
    const plan = Object.assign({ summary: '', headline: '', ad_line: '', vision: '', agreed_at: null, shots: [], tips: [], targets: [], spaces: [], private_note: '' }, s.plan);
    PLAN_KEYS.forEach(k => { if (k !== 'agreed' && k in patchP) { if (k === 'vision' && one(patchP.vision) !== one(plan.vision)) plan.agreed_at = null; plan[k] = patchP[k]; } });
    if ('agreed' in patchP) plan.agreed_at = one(patchP.agreed) && one(patchP.agreed) === one(plan.vision) ? (plan.agreed_at || r.at || new Date().toISOString()) : null;
    const buyers = ((s.buyers) || []).map(b => Object.assign({}, b, patchB[b.id])), have = new Set(buyers.map(b => b.id));
    keys(patchB).forEach(id => { if (!have.has(id) && patchB[id].kind) buyers.push(Object.assign({ id, name: '', who: '', why: '', uses: [], chosen: false, position: 0, premium: null, premium_why: '', note: '' }, patchB[id])); });
    // the first card is always there: until something is said about it, it has no row of its own (r.mirror is the id it will have)
    if (r.mirror && !buyers.some(b => b.kind === 'mirror')) buyers.unshift({ id: r.mirror, kind: 'mirror', name: '', who: '', why: '', uses: [], chosen: false, position: 0, premium: null, premium_why: '', note: '' });
    const live = buyers.filter(b => !b.removed).sort((a, b) => (b.kind === 'mirror') - (a.kind === 'mirror') || (a.position || 0) - (b.position || 0));
    const words = (s.words || []).map(w => ({ person: w.person || null, text: w.text, at: w.at }));
    keys(r.words).forEach(k => { const w = words.find(x => (x.person || '') === k); if (w) w.text = r.words[k].v; else words.push({ person: k || null, text: r.words[k].v, at: null }); });
    return Object.assign({}, s, { plan, buyers: live, words });
  }
  function setPlan(r, k, v) { r.plan[k] = v; if (k === 'vision') r.plan.agreed = ''; r.err = ''; return r; }   // another line is never the one that was agreed
  function setAgreed(r, on) { const v = one(doc(r).plan.vision); r.plan.agreed = on ? v : ''; if (on) r.at = new Date().toISOString(); r.err = ''; return r; }
  function setBuyer(r, id, patch) { if (id === r.mirror && !(((r.server || {}).buyers) || []).some(b => b.id === id)) patch = Object.assign({ kind: 'mirror' }, patch); r.buyers[id] = Object.assign({}, r.buyers[id], patch); r.err = ''; return r; }
  function setWords(r, person, v) { const k = person || '', was = r.words[k] ? r.words[k].was : trim((((r.server || {}).words || []).find(w => (w.person || '') === k) || {}).text); r.words[k] = Object.assign({}, r.words[k], { v, was }); if (trim(v) === was && r.words[k].other === undefined) delete r.words[k]; r.err = ''; return r; }
  // the next send: the one already in the air, or everything typed so far
  function nextSend(r, newId) {
    if (!r.send && (keys(r.plan).length || keys(r.buyers).length)) { r.send = { id: newId(), base: r.base, plan: r.plan, buyers: r.buyers }; r.plan = {}; r.buyers = {}; }
    return r.send;
  }
  const sendArgs = (r, s) => ({ p_property: r.pid, p_version: s.base, p_save: s.id, p_plan: s.plan, p_buyers: keys(s.buyers).map(id => Object.assign({ id }, s.buyers[id])) });
  // the seller's words came back: saved, or changed on another device since the page read them
  function wordsSent(r, k, v, res) {
    const w = r.words[k]; if (!w) return r;
    if (res && res.ok === false) { w.other = str(res.text); return r; }
    const L = ((r.server || (r.server = {})).words || []).filter(x => (x.person || '') !== k); if (trim(res && res.text)) L.push({ person: k || null, text: res.text, at: res.at || null });
    r.server.words = L; if (w.v === v) delete r.words[k]; else { w.was = trim(res && res.text); delete w.other; } return r;
  }
  function wordsPick(r, k, mine) { const w = r.words[k]; if (!w || w.other === undefined) return r;
    if (mine) { w.was = trim(w.other); delete w.other; } else { const o = w.other; delete r.words[k]; wordsPut(r, k, o); } return r; }
  function wordsPut(r, k, t) { const L = ((r.server || (r.server = {})).words || []).filter(x => (x.person || '') !== k); if (trim(t)) L.push({ person: k || null, text: t, at: null }); r.server.words = L; }
  // the send came back: saved, or refused because another device saved first (what was typed goes back beside the rest, and the page asks)
  function sent(r, id, res) {
    if (!r.send || r.send.id !== id) return r;
    if (res && res.ok) { r.base = res.version; r.server = Object.assign({}, r.server, { plan: res.plan, buyers: res.buyers, version: res.version }); r.send = null; r.err = ''; r.stale = null; return r; }
    unsend(r); if (res && res.stale) r.stale = { plan: res.plan, buyers: res.buyers, version: res.version }; return r;
  }
  // a send that was refused: back to waiting, under anything typed since
  function unsend(r) { if (r.send) { r.plan = Object.assign({}, r.send.plan, r.plan); r.buyers = over(r.send.buyers, r.buyers); r.send = null; } return r; }
  // the database read again: with nothing waiting it is simply the newest; with something waiting, a newer version is a clash to ask about
  function read(r, s) {
    if (!keys(r.plan).length && !keys(r.buyers).length && !r.send) { r.base = s.version || 0; r.stale = null; }
    else if (!r.send && (s.version || 0) !== r.base) r.stale = { plan: s.plan, buyers: s.buyers, version: s.version || 0 };
    const keep = r.stale || (r.send && (s.version || 0) !== r.base);
    r.server = keep && r.server ? Object.assign({}, s, { plan: r.server.plan, buyers: r.server.buyers, version: r.server.version }) : s;
    r.err = r.err || ''; return r;
  }
  // his answer to a clash: keep what he typed here (only the parts he changed go over the newest), or take the other device's
  function keepMine(r) { const s = r.stale; if (!s) return r; unsend(r); r.base = s.version;
    { const m = (s.buyers || []).find(b => b.kind === 'mirror'), mine = r.mirror && r.buyers[r.mirror]; if (m && mine && m.id !== r.mirror) { r.buyers[m.id] = Object.assign({}, mine, r.buyers[m.id]); delete r.buyers[m.id].kind; delete r.buyers[r.mirror]; } }   // both devices began the first card: one card
    r.server = Object.assign({}, r.server, s); r.stale = null; return r; }
  function takeTheirs(r) { const s = r.stale; if (!s) return r; r.plan = {}; r.buyers = {}; r.send = null; r.base = s.version; r.server = Object.assign({}, r.server, s); r.stale = null; return r; }

  root.BUYD = { STORY, STORY_TITLE, STORY_NOTE, ASK, ASK_HELP, GUIDE, SCHEDULE, MIRROR, MAX, LIMITS, WHO_WORDS, PROMISE_WORDS, flags, headlineHint, spaces, wordsText, mirrorOf, copyOf, same, hasPlan, agreed, schedule8, has8, schedule8HTML,
    recNew, pending, doc, setPlan, setAgreed, setBuyer, setWords, nextSend, sendArgs, sent, unsend, wordsSent, wordsPick, read, keepMine, takeTheirs };
  if (typeof module !== 'undefined' && module.exports) module.exports = root.BUYD;
})(typeof window !== 'undefined' ? window : globalThis);
