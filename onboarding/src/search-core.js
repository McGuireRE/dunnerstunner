// One search bar (114; onboarding/SEARCH-PLAN.md): the rules with no page in them. What the words are, where they are in a text, what a line is
// called, and the search of what still waits on this phone. The database (agent_search) decides what is found; this only marks and names it, the
// same way it matches there: from the start of a word, any order, plain endings, macrons, capitals and punctuation left out, "Street" and "St" one,
// a phone however it is spaced. Made with no AI. tests/search-core.test.js.
(function (root) {
  'use strict';
  const MAX = 200, LEAST = 2, WAIT = 280;
  const deMark = t => String(t == null ? '' : t).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  // as directory_fold in the database: words with single spaces between
  const fold = t => deMark(t).replace(/&/g, ' and ').replace(/['`\u00b4\u2018\u2019\u02bb\u02bc]/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
  const digits = t => String(t || '').replace(/\D/g, '');
  const enough = q => fold(q).replace(/ /g, '').length >= LEAST;
  const SHORT = [['street', 'st', 'str'], ['saint', 'st'], ['road', 'rd'], ['avenue', 'ave', 'av'], ['crescent', 'cres', 'cr'], ['place', 'pl'], ['terrace', 'tce', 'ter'], ['drive', 'dr'], ['lane', 'ln'], ['highway', 'hwy'], ['court', 'ct', 'crt'], ['grove', 'gr'],
    ['parade', 'pde'], ['square', 'sq'], ['close', 'cl'], ['esplanade', 'esp'], ['boulevard', 'blvd'], ['mount', 'mt'], ['heights', 'hts'], ['track', 'trk']];
  const stem = w => w.length > 3 && /(ch|sh|x|ss|zz)es$/.test(w) ? w.slice(0, -2) : w.length > 5 && /oes$/.test(w) ? w.slice(0, -2) : w.length > 3 && /[^sui]s$/.test(w) ? w.slice(0, -1) : w;
  const PHONE = /^(64|0)(2\d{7,9}|[34679]\d{7}|[58]0[08]\d{5,7})$/;   // typed beside a name, its pieces are one word (a date isn't one)
  const DATE = /^\d{1,2}[ .-]\d{1,2}[ .-](19|20)\d\d(?!\d)/;
  // each word typed: { s: starts with, or [whole words it also is], d: digits of a phone }
  function words(q) {
    const raw = String(q || '').slice(0, MAX), n = digits(raw), L = /^[0-9+() .-]+$/.test(raw.trim()) && !DATE.test(raw.trim()) && n.length >= 5 ? [n] : fold(raw.replace(/\d[\d ().+-]*\d/g, m => { const d = digits(m); return PHONE.test(d) && !DATE.test(m) ? d : m; })).split(' ').filter(Boolean);
    return L.map(w => { if (/^\d{5,}$/.test(w)) return { d: /^64\d{5}/.test(w) ? [w, '0' + w.slice(2)] : /^0\d{4}/.test(w) ? [w, '64' + w.slice(1)] : [w] };
      return { s: stem(w), also: SHORT.filter(g => g.includes(w)).flat().filter(x => x !== w && !(w === 'street' && x === 'saint') && !(w === 'saint' && x === 'street')) }; });
  }
  const is = (w, t) => w.d ? w.d.some(d => t.includes(d)) : t.startsWith(w.s) || w.also.includes(t);
  // every word typed is somewhere in it
  function has(text, q) { const W = words(q), T = fold(text).split(' '), n = digits(text); return !!W.length && W.every(w => w.d ? w.d.some(d => n.includes(d)) : T.some(t => is(w, t))); }
  // where they are: [[from, to]] in the text as written, in order, none over another
  function spots(text, q) {
    const W = words(q), t = String(text == null ? '' : text), out = []; let m;
    const put = (a, b) => { if (!out.some(([x, y]) => a < y && b > x)) out.push([a, b]); };
    if (W.some(w => w.d)) { const re = /[+(]?\d[\d ().+-]{3,}\d/g; while ((m = re.exec(t))) { const n = digits(m[0]); if (W.some(w => w.d && w.d.some(d => n.includes(d)))) put(m.index, m.index + m[0].length); } }
    const re = /[\p{L}\p{N}][\p{L}\p{N}\p{M}'\u2018\u2019\u02bb\u02bc]*/gu;
    while ((m = re.exec(t))) { const f = fold(m[0]); if (f && W.some(w => is(w, f))) put(m.index, m.index + m[0].replace(/['\u2018\u2019\u02bb\u02bc]+$/, '').length); }
    return out.sort((a, b) => a[0] - b[0]);
  }
  const esc = t => String(t).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  // the text made safe, with the words marked. Nothing in it is ever read as HTML
  function mark(text, q) { const t = String(text == null ? '' : text); let at = 0, h = ''; spots(t, q).forEach(([a, b]) => { h += esc(t.slice(at, a)) + '<mark>' + esc(t.slice(a, b)) + '</mark>'; at = b; }); return h + esc(t.slice(at)); }

  // what a line is called. how: the Diary's own word for a channel
  const REACH = { mobile: 'Mobile', phone: 'Phone', email: 'Email', address: 'Address', website: 'Website', social: 'Social' };
  const PLAIN = { notes: 'Your notes', claude: 'Your note, filed by Claude', tag: 'Tag', met: 'How you met', want: 'What they want', aka: 'Also known as', title: 'Owners on the title', check: 'Disclosures check, your notes', file: 'File', offer: 'Offer', pricing: 'Appraisal, your pricing notes' };
  const LEAD = { said: 'What tipped you off', notes: 'Lead notes', place: 'Lead, where', told: 'Lead, told by', signs: 'Lead, what you saw', closed: 'Lead, why it closed' };
  const THEIRS = { questionnaire: 'Questions before we meet', appraisal_priorities: 'Your priorities', appointment_confirmation: 'Before you met', seller_profile: 'Seller profile', quiet_list_seller_form: 'The Quiet List', quiet_list_listing: 'The Quiet List' };
  const PRO = { lawyer: 'Their specialities', agent: 'Agent', trade: 'What they do', phone: 'Phone', email: 'Email', why: 'Why you recommend them', name: 'On the register as', office: 'Office' };   // 115: somebody in Professionals
  const and = L => L.length < 2 ? L.join('') : L.slice(0, -1).join(', ') + ' and ' + L[L.length - 1];
  const long = t => { const x = String(t || '').trim(); return x.length > 90 ? x.slice(0, 88).replace(/\s\S*$/, '') + '...' : x; };
  function label(l, how) {
    const a = String(l.a || '').trim(), k = String(l.k || ''), w = l.w || [];
    if (k === 'diary') { const h = a === 'correction' ? 'a correction' : a.startsWith('=') ? a.slice(1).toLowerCase() : (how ? how(a) : a).toLowerCase(); return `Diary, ${h}${w.length ? ' with ' + and(w) : ''}`; }
    if (k === 'pro') return PRO[a] || 'Professionals';
    if (k === 'reach') return REACH[a] || 'Contact'; if (k === 'owner') return a === 'contact' ? 'Contact' : 'Owner'; if (k === 'fact') return a || 'About the home'; if (k === 'lead') return LEAD[a] || 'Lead';
    if (k === 'room') return 'Room by room, ' + a; if (k === 'homenote') return a === 'prospects' ? 'Property note, for prospects' : 'Property note, only yours'; if (k === 'visit') return a === 'next' ? 'First visit, what\'s next' : 'First visit notes';
    if (k === 'step') return a === 'done' ? 'Next step, done' : 'Next step'; if (k === 'appraisal') return 'Appraisal' + (a ? ', ' + long(a) : ''); if (k === 'comp') return 'Appraisal, comparable ' + long(a); if (k === 'comppricing') return 'Appraisal, your notes on ' + long(a);
    if (k === 'offer' && a === 'document') return 'Document';   // 123: any other document in Doc signer
    if (k === 'agreement') return 'Agreement' + (a ? ' ' + a : ''); if (k === 'file' && a && a !== 'Other') return 'File, ' + a; if (k === 'answer:first_visit') return 'First visit' + (a ? ', ' + long(a) : ''); if (k === 'answer:tim') return 'Your answers' + (a ? ', ' + long(a) : '');
    if (k.startsWith('answer:')) return 'Their answers' + (THEIRS[k.slice(7)] ? ', ' + THEIRS[k.slice(7)] : '');
    return PLAIN[k] || 'Found';
  }
  // the words shown: a form's answer comes with its question, for "Yes" says nothing by itself
  const said = l => /^answer:(?!first_visit$|tim$)/.test(l.k || '') && l.a ? `${long(l.a)} ${l.t}` : String(l.t || '');
  // the date beside it: a step is for a day, or was done on one. day(iso) writes one
  const when = (l, day) => !l.at ? '' : l.k === 'step' && l.a !== 'done' ? 'for ' + day(l.at) : day(l.at);

  // the groups in the order they show: one with a name found goes first
  const NAMES = { h: 'Properties', p: 'People', l: 'Lawyers and agents', o: 'Not on a profile yet' };
  function groups(r) {
    const by = { h: [], p: [], o: [], l: [] }, total = (r && r.total) || {}; ((r && r.found) || []).forEach(x => { if (by[x.k]) by[x.k].push(x); }); const L = (r && r.people) || {}; by.l = (L.rows || []).map(x => Object.assign({ k: 'l' }, x));
    return ['h', 'p', 'l', 'o'].filter(k => by[k].length).map((k, i) => ({ k, name: NAMES[k], rows: by[k], n: Math.max(by[k].length, +(k === 'l' ? L.n : total[k]) || 0), top: by[k].some(x => x.top), i })).sort((a, b) => (b.top - a.top) || (a.i - b.i));
  }
  const plural = (n, one, many) => `${n.toLocaleString('en-NZ')} ${n === 1 ? one : many}`;
  const also = r => { const a = (r && r.also) || {}; return [['sales', 'Sales library', +a.sales || 0], ['letters', 'Letters and flyers', +a.letters || 0]].filter(x => x[2]); };
  // what a screen reader is told
  function say(r) { const L = groups(r).map(g => g.k === 'h' ? plural(g.n, 'property', 'properties') : g.k === 'p' ? plural(g.n, 'person', 'people') : g.k === 'l' ? plural(g.n, 'lawyer or agent', 'lawyers and agents') : plural(g.n, 'other', 'others')).concat(also(r).map(x => plural(x[2], 'match', 'matches') + ' in ' + x[1])); return L.length ? 'Found ' + and(L) + '.' : 'Nothing found.'; }
  // a line of a pricing note, in a search of one home or person: only counted until he taps
  const secret = r => !!(r && r.only) ? ((r.found || [])[0] || { lines: [] }).lines.filter(l => l.private) : [];

  // what waits on this phone: a diary entry not sent yet, or a quick capture. [{ k, t, at, to }], newest first
  function waiting(list, q, only) {
    if (!enough(q)) return []; const str = o => Object.entries(o || {}).filter(([k, v]) => typeof v === 'string' && ['words', 'subject', 'name', 'first_name', 'last_name', 'said', 'notes', 'place', 'address', 'told_by', 'mobile', 'phone', 'email', 'suburb', 'street', 'who', 'how'].includes(k)).map(x => x[1]);
    return (list || []).filter(c => c && c.p && !(only && !(c.tags || []).some(t => t.id === only.id))).map(c => { const d = c.type === 'diary', L = str(c.p).concat(d ? str(c.p.met) : [c.place || '']).map(x => x.trim()).filter(Boolean), names = d ? (c.tags || []).map(t => t.label).filter(Boolean) : [];
      return { k: d ? 'diary' : 'lead', t: [...new Set(L)].join('. '), names, at: c.at, to: d ? 'diary' : 'leads' }; }).filter(x => has([x.t, x.names.join(' ')].join(' '), q)).sort((a, b) => a.at < b.at ? 1 : -1);
  }
  // the words round the first place found, for a long note still on the phone
  function snip(t, q) { const x = String(t || '').replace(/\s+/g, ' ').trim(); if (x.length <= 240) return x; const s = spots(x, q)[0], a = Math.max(0, (s ? s[0] : 0) - 60), c = x.slice(a, a + 220); return (a ? '...' + c.replace(/^\S*\s/, '') : c).replace(/\s\S*$/, '') + (a + 220 < x.length ? '...' : ''); }
  // the one person or home a page is about, from its address: { person } or { home }
  function about(path) { const m = /^(people|properties)\/([0-9a-fA-F-]{36})(?:[\/?]|$)/.exec(String(path || '')); return m ? (m[1] === 'people' ? { person: m[2] } : { home: m[2] }) : null; }

  root.SEARCH = { MAX, LEAST, WAIT, NAMES, fold, enough, words, has, spots, esc, mark, label, said, when, groups, also, say, secret, waiting, snip, about };
  if (typeof module === 'object' && module.exports) module.exports = root.SEARCH;
})(typeof window === 'undefined' ? globalThis : window);
