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
  // For everything he writes here, and the AI's alike. It flags; it never changes a word, and the list can't know every one. The AI's side
  // reads this same file (fn/buyer_plan_shared.ts). The edges of a word are worked out by letter, because \b doesn't know a macron; no
  // lookbehind, which older iPhones can't read.
  const words = src => new RegExp('(^|[^\\p{L}\\p{N}])(' + src + ')(?![\\p{L}\\p{N}])', 'iu');
  const PEOPLE = '(couples?|buyers?|people|folks?|owners?|residents?|adults?|generations?|downsizers?|upsizers?|professionals?|person|crowd|households?|neighbours?|communit(?:y|ies)|famil(?:y|ies)|wh[āa]nau|men|women|man|woman)';
  const THINGS = '(gardens?|maples?|cedar|oak|sandstone|marble|tiles?|appliances?|ovens?|cars?|made|style|styled|inspired|restaurants?|takeaways?|cuisine|food|kitchens?|cooking|ocean|summer|films?|art|rugs?|joinery|lanterns?|massage|soaking|tubs?|baths?|bathhouse|screens?|teak|slate|silk|vases?|furniture|cabinets?|supermarkets?|grocers?|grocery)';
  const NATIONS = '(?:chinese|indian|korean|japanese|filipin[oa]|vietnamese|thai|sri lankan|pakistani|samoan|tongan|fijian|polynesian|asian|african|arab|middle eastern|latino|hispanic)s?';
  const WHO_WORDS = [
    [words('young(?:er|est)?(?! (?:(?:fruit|native|street|specimen|citrus|apple|pear|plum|olive|garden|shade) )?(?:trees?|k[ōo]whai|plants?|plantings?|gardens?|orchards?|natives?|hedges?|vines?|bush|street|st|road|rd|avenue|place)(?!\\p{L}))|elderly|seniors?(?! (?:school|college))|senior citizens?|retir(?:e|es|ed|ing|ees?|ement(?! village))|pensioners?|kaum[āa]tua|millennials?|boomers?|gen ?[xyz]|teen(?:age(?:rs?)?|s)?|middle[- ]aged|(?:over|under)[- ]?[2-9][05][\'’]?s|[4-9][05][- ]?(?:plus|\\+)(?= ' + PEOPLE + '| (?:age|group|set|market|brigade|club)(?!\\p{L}| bookings?)| ?[.,;:!?)]| ?$)|(?:[2-9]0|twenty|thirty|forty|fifty|sixty|seventy)[- ]?somethings?|aged (?:over |under )?[2-9][0-9](?! ?(?:years?|yrs?|months?)(?!\\p{L})(?! ?(?:old|(?:and|or) (?:over|older|up|above)|plus|\\+)))|' + PEOPLE + ' aged (?:over |under )?[2-9][0-9]|in(?:to)? (?:their|your|his|her) (?:twenties|thirties|forties|fifties|sixties|seventies|eighties|nineties|[2-9]0s)|(?:old(?:er)?|mature|aged|aging|ageing) ' + PEOPLE), 'age'],
    // a family home or a family room is a kind of home and room; "a couple of" is a number
    [words('famil(?:y|ies)(?![ -](?:sized?|areas?|spaces?|homes?|rooms?|bathrooms?|living|lounge|dining|kitchen))|wh[āa]nau|tamariki|mokopuna|couples|couple(?! (?:of|more)(?![\\p{L}]))|married|widow(?:s|ed|er|ers)?|divorc(?:ed|ees?)|newlyweds?|singles|single (?:person|people|buyers?|parents?|mums?|dads?|professionals?|men|women)|bachelors?(?! (?:pad|flat))|parents?(?![\'’]? retreat)|grandparents?|mums?|dads?|mothers?(?!-in-law)|fathers?(?!-in-law| christmas)|grandkids?|grandchild(?:ren)?|kids?|children|child(?![- ](?:safe(?:ty)?|proof(?:ed)?)(?!\\p{L}))|toddlers?|babies|baby(?! grand)|little ones|empty[- ]nesters?|child[- ]free'), 'family status'],
    [words('ladies|women|gentlemen|men(?![\'’]?s? sheds?)|gays?|lesbians?|lgbt\\p{L}*|queer|(?:straight|same[- ]sex) ' + PEOPLE), 'sex or sexuality'],
    // Maori Hill is a suburb
    [words('m(?:ā|a)ori(?! hill)|p(?:ā|a)keh(?:ā|a)|pasifika|pacific islanders?|(?:' + NATIONS + ')(?![ -]' + THINGS + ')|europeans|russians|germans|(?:european|russian|german|french|dutch|brazilian|white|black|foreign|overseas|immigrant|migrant) ' + PEOPLE + '|immigrants?|migrants?|foreigners?|ethnic(?:ity|ities|ally)?'), 'ethnicity'],
    [words('christians?(?! (?:school|college|church))|catholics?(?! (?:school|college|church|cathedral))|muslims?|islam(?:ic)?|jewish|jews?|hindus?|buddhists?|sikhs?|religio(?:n|ns|us)|church[- ]?goers?|people of faith'), 'religion'],
    [words('able[- ]bodied|disabled|disabilit(?:y|ies)|handicapped|deaf|blind ' + PEOPLE + '|wheelchair(?:[- ]bound| users?)'), 'disability'],
    [words('(?:locals|kiwis|new zealanders|adults|owners) only|no (?:foreigners|immigrants|migrants|tenants|students)'), 'who is kept out']
  ];
  const PROMISE_WORDS = /\b(guarantee[sd]?|promise[sd]?|(sure|certain|bound) to (sell|fetch|achieve|get)|will (sell|fetch|achieve|attract|get) |record price|top dollar|(best|highest|premium) price)\b/i;
  const whoWords = text => { const t = str(text).normalize('NFC'), out = []; WHO_WORDS.forEach(([re, kind]) => { const m = re.exec(t); if (m) out.push({ kind, word: m[2].trim() }); }); return out; };
  function flags(text) {
    const t = str(text), out = whoWords(t).map(x => Object.assign(x, { text: '"' + x.word + '" says ' + (x.kind === 'who is kept out' ? 'who the home isn\'t for' : 'who the home suits by ' + x.kind) + '. Advertising can\'t do that (Human Rights Act). Describe the life instead.' }));
    const p = PROMISE_WORDS.exec(t); if (p) out.push({ kind: 'promise', word: p[0].trim(), text: '"' + p[0].trim() + '" reads as a promise about the result. Say what the home offers instead.' });
    return out;
  }
  // the same words in a buyer's card, the summary and the shared vision: these go on the appraisal, and into the signed Schedule 8
  function peopleFlags(text) { return whoWords(text).map(x => Object.assign(x, { text: '"' + x.word + '" describes ' + (x.kind === 'who is kept out' ? 'who to keep out' : 'people by ' + x.kind) + '. This goes on their appraisal and agreement, so describe the life they want instead.' })); }
  // everything to check on one buyer's card. The first card's own words are the sellers' about themselves, so only his uses and name are read
  const cardFlags = b => { const seen = new Set(); return peopleFlags([b.name, b.who, b.why].concat((b.uses || []).map(u => u.space + ': ' + u.use)).filter(Boolean).join('\n')).filter(x => !seen.has(x.kind) && seen.add(x.kind)); };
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
  const cut = (t, n) => t.length <= n ? t : t.slice(0, n - 3).replace(/\s+\S*$/, '') + '...';   // never part way through a word
  function copyOf(d) {
    if (!d) return null;
    const p = d.plan || {}, mine = wordsText(d);
    const people = (d.buyers || []).filter(b => b.chosen && (one(b.name) || b.kind === 'mirror')).map(b => ({
      name: one(b.name) || MIRROR, who: b.kind === 'mirror' ? cut(trim(b.who) || mine, 1200) : trim(b.who),
      uses: (b.uses || []).filter(u => u && one(u.space) && trim(u.use)).map(u => ({ space: one(u.space), use: trim(u.use) })) })).filter(b => b.name !== MIRROR || b.who || b.uses.length);   // a first card nobody has said anything about is left out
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
  // the person has come off the file, so the database can't take words of theirs: ask, rather than try for ever
  function wordsGone(r, k) { const w = r.words[k]; if (w) { w.other = ''; w.gone = true; } return r; }
  function wordsPick(r, k, mine) { const w = r.words[k]; if (!w || w.other === undefined) return r;
    if (w.gone) { delete r.words[k]; if (mine && trim(w.v)) { const had = trim((doc(r).words.find(x => !x.person) || {}).text); setWords(r, '', (had ? had + '\n\n' : '') + trim(w.v)); } return r; }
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
  // ── A clash: three copies of each part, the one he was reading (r.server), his, and the other device's (r.stale) ──
  // A list, or how a buyer would use each space, is put together line by line: what either device added stays, what either took off goes.
  // Where both changed the very same thing his is kept, and mergeOf names it, with the other device's words, before he chooses.
  const low = x => one(x).toLowerCase();
  function mergeList(was, mine, theirs) { const W = new Set((was || []).map(low)), M = new Set((mine || []).map(low)), T = new Set((theirs || []).map(low));
    return (theirs || []).filter(x => M.has(low(x)) || !W.has(low(x))).concat((mine || []).filter(x => !T.has(low(x)) && !W.has(low(x)))); }
  function mergeUses(was, mine, theirs, lost) { const at = (L, k) => (L || []).find(u => low(u.space) === k && trim(u.use)) || null, use = u => trim(u && u.use), ks = [], out = [];
    (theirs || []).concat(mine || []).forEach(u => { const k = low(u.space); if (k && !ks.includes(k)) ks.push(k); });
    ks.forEach(k => { const w = at(was, k), m = at(mine, k), t = at(theirs, k), mineSame = use(m) === use(w), theirsSame = use(t) === use(w), keep = mineSame ? t : m;
      if (!mineSame && !theirsSame && use(m) !== use(t)) lost(((m || t).space), use(t)); if (keep) out.push({ space: keep.space, use: keep.use }); });
    return out; }
  const LISTS = ['shots', 'tips', 'targets', 'spaces'], TEXTS = ['summary', 'headline', 'ad_line', 'vision', 'private_note'], CARD = ['name', 'who', 'why', 'note', 'premium_why'];
  // what "keep my changes as well" would save, and what of the other device's it would replace: { plan, buyers, clashes: [{ part, name, text }] }
  function mergeOf(r) {
    const s = r.stale; if (!s) return null; const was = r.server || {}, wp = was.plan || {}, tp = s.plan || {}, clashes = [], hit = (part, name, text) => clashes.push({ part, name: name || '', text: trim(text) });
    const plan = Object.assign({}, r.send && r.send.plan, r.plan), mine = over((r.send && r.send.buyers) || {}, r.buyers), buyers = {};
    // a part he touched and left as it was is no change of his: the other device's stands
    const mark = (part, name, o, k, w, t) => { if (!(k in o)) return; if (trim(o[k]) === trim(w[k])) delete o[k]; else if (trim(t[k]) !== trim(w[k]) && trim(t[k]) !== trim(o[k])) hit(part, name, t[k]); };
    TEXTS.forEach(k => mark(k, '', plan, k, wp, tp));
    // the tick belongs to one line: his counts only for the line that will stand, and it is said when a tick made there would come off
    if ('agreed' in plan) { const line = one('vision' in plan ? plan.vision : tp.vision), his = one(plan.agreed);
      if (his ? his !== line : !('vision' in plan) && (!wp.agreed_at || one(tp.vision) !== one(wp.vision))) { if (his) hit('agreed_mine', '', tp.vision); delete plan.agreed; }
      else if ((!his || line !== one(tp.vision)) && tp.agreed_at && (!wp.agreed_at || one(tp.vision) !== one(wp.vision))) hit('agreed_there', '', tp.vision); }
    LISTS.forEach(k => { if (k in plan) plan[k] = mergeList(wp[k], plan[k], tp[k]); });
    // both devices began the first card: one card
    { const m = (s.buyers || []).find(b => b.kind === 'mirror'), x = r.mirror && mine[r.mirror]; if (m && x && m.id !== r.mirror) { mine[m.id] = Object.assign({}, x, mine[m.id]); delete mine[m.id].kind; delete mine[r.mirror]; } }
    keys(mine).forEach(id => {
      let p = Object.assign({}, mine[id]); const w = (was.buyers || []).find(b => b.id === id), t = (s.buyers || []).find(b => b.id === id), name = one(p.name) || one((t || w || {}).name) || MIRROR;
      if (!t && w) {   // the other device took this buyer off
        if (p.removed) return;
        if (!CARD.concat(['uses']).some(k => k in p) && p.chosen !== true) return;   // only the order moved: it stays off
        buyers[id] = Object.assign({ kind: w.kind }, ...CARD.concat(['uses', 'chosen', 'position', 'premium']).filter(k => w[k] !== undefined).map(k => ({ [k]: w[k] })), p, { removed: false }); hit('back', name, ''); return;
      }
      if (t) {
        const b = w || {};
        if (p.removed) { if (w && CARD.concat(['uses']).some(k => flat(t[k]) !== flat(w[k]))) hit('off', name, ''); }
        else { if (w) ['chosen', 'position', 'premium'].forEach(k => { if (k in p && (p[k] || 0) === (w[k] || 0)) delete p[k]; }); CARD.forEach(k => mark('buyer_' + k, name, p, k, b, t));
          if ('uses' in p) p.uses = mergeUses(b.uses, p.uses, t.uses, (space, text) => hit('use:' + space, name, text)); }
      } else if (!p.removed) p = Object.assign({}, p, { removed: false });   // one of his the page never saw saved: if its save did land, and it was taken off there since, his words still show
      if (keys(p).length) buyers[id] = p;
    });
    return { plan, buyers, clashes };
  }
  // his answer: keep what he typed here, put together with the newest, or take the other device's
  function keepMine(r) { const s = r.stale; if (!s) return r; const m = mergeOf(r); r.plan = m.plan; r.buyers = m.buyers; r.send = null; r.base = s.version;
    r.server = Object.assign({}, r.server, s); r.stale = null; return r; }
  function takeTheirs(r) { const s = r.stale; if (!s) return r; r.plan = {}; r.buyers = {}; r.send = null; r.base = s.version; r.server = Object.assign({}, r.server, s); r.stale = null; return r; }

  root.BUYD = { STORY, STORY_TITLE, STORY_NOTE, ASK, ASK_HELP, GUIDE, SCHEDULE, MIRROR, MAX, LIMITS, WHO_WORDS, PROMISE_WORDS, flags, peopleFlags, cardFlags, headlineHint, spaces, wordsText, mirrorOf, copyOf, same, hasPlan, agreed, schedule8, has8, schedule8HTML,
    recNew, pending, doc, setPlan, setAgreed, setBuyer, setWords, nextSend, sendArgs, sent, unsend, wordsSent, wordsGone, wordsPick, read, mergeOf, keepMine, takeTheirs };
  if (typeof module !== 'undefined' && module.exports) module.exports = root.BUYD;
})(typeof window !== 'undefined' ? window : globalThis);
