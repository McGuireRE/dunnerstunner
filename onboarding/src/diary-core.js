// The Diary (109, onboarding/DIARY-PLAN.md): the rules its screens share. Plain logic, no page and no database, so the Diary, the person,
// property and lead pages, Home and the tests all read the same ones. Every day and time is New Zealand's, wherever the phone is.
//
//   DY.kind(e) / DY.chips(e)   what an entry is called, and the chips tapped at a meeting
//   DY.CH / DY.HOW            how it happened, in plain words; HOW is the row of choices on the add screen
//   DY.how(ch)                "In person" for meeting, and so on
//   DY.head(entry, names)     the heading in two parts: { how: 'Call', rest: ' with Jo Sample' }
//   DY.day / time / dayText   a stored time as New Zealand's day ('2027-01-24'), clock ('3:40pm') and words ('Sun 24 Jan')
//   DY.happened(entry)        "Sun 24 Jan, 3:40pm"; an entry with a day and no time never shows a time
//   DY.late(n)                "Recorded 2 days later"; nothing on the same day
//   DY.clockOff(seconds)      how far out the phone's clock was when it sent an entry
//   DY.phoneSaved(entry)      when the phone saved it, only when that was over ten minutes before it arrived
//   DY.at(day, 'HH:MM')       a New Zealand day and clock time as an exact moment (daylight saving included)
//   DY.clean(words)           what the database keeps: line endings made alike, characters no keyboard types taken out, nothing trimmed
//   DY.isLong(words)          40 words or more: worth a few questions afterwards
//   DY.suggest(words, pool, on)   the people and places his words seem to name, best first. A suggestion only: he taps each one
(function (root) {
  'use strict';
  const TZ = 'Pacific/Auckland';
  const CH = { call: 'Call', meeting: 'In person', sms: 'Text', email: 'Email', open_home: 'Open home', door_knock: 'Door knock', letter: 'Letter', event: 'Event', note: 'Note to self',
    direct_message: 'Message', sighting: 'Sighting', other: 'Other' };
  const HOW = ['call', 'meeting', 'sms', 'email', 'open_home', 'door_knock', 'letter', 'note'];
  const how = ch => Object.prototype.hasOwnProperty.call(CH, ch) ? CH[ch] : 'Other';
  const MAX = 20000, LONG = 40;

  // a meeting saved with chips (101): how you met is its name when no other kind fits it, and the rest of the chips sit under its words
  const kind = e => { e = e || {}; const m = e.met || {}; return e.channel === 'other' && String(m.how || '').trim() || how(e.channel); };
  const chips = e => { const m = (e || {}).met; if (!m) return []; const out = []; [m.who].concat(Array.isArray(m.sit) ? m.sit : []).map(x => String(x || '').trim()).forEach(x => { if (x && !out.includes(x)) out.push(x); }); return out; };
  const list = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
  // the people an entry is about, by name; more than two: the first two and how many others
  const names = tags => { const n = (tags || []).filter(t => t.kind === 'person').map(t => String(t.label || '').trim()).filter(Boolean);
    return n.length > 3 ? list(n.slice(0, 2).concat([(n.length - 2) + ' others'])) : list(n); };
  function head(e, who) {
    e = e || {}; const w = who === undefined ? names(e.tags) : who, t = kind(e);
    if (e.corrects) return { how: 'Correction', rest: w ? ', ' + w : '' };
    if (!w) return { how: t, rest: '' };
    if (e.channel === 'note') return { how: t, rest: ' about ' + w };
    if (e.direction === 'in') return { how: t, rest: ' from ' + w };
    if (e.channel === 'letter') return { how: t, rest: ' to ' + w };
    if (['call', 'sms', 'email', 'direct_message'].includes(e.channel)) return { how: t, rest: ' with ' + w };
    return { how: t, rest: ', ' + w };
  }

  // ── days and times
  const PARTS = new Intl.DateTimeFormat('en-GB', { timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23' });
  const ms = t => t instanceof Date ? t.getTime() : typeof t === 'number' ? t : Date.parse(t);
  function parts(t) { const o = {}; PARTS.formatToParts(new Date(ms(t))).forEach(p => { o[p.type] = p.value; }); return o; }
  const okT = t => t != null && t !== '' && !isNaN(ms(t));
  const okD = d => typeof d === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(d) && new Date(d + 'T12:00:00Z').toISOString().slice(0, 10) === d;
  const day = t => { if (!okT(t)) return ''; const p = parts(t); return `${p.year}-${p.month}-${p.day}`; };
  const clock = t => { if (!okT(t)) return ''; const p = parts(t); return `${p.hour}:${p.minute}`; };
  const time = t => { if (!okT(t)) return ''; const p = parts(t), h = +p.hour; return `${h % 12 || 12}:${p.minute}${h < 12 ? 'am' : 'pm'}`; };
  const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'], WD = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const noon = d => new Date(d + 'T12:00:00Z');
  const add = (d, n) => { const x = noon(d); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
  // 'Sun 24 Jan', with the year when it is not this one
  function dayText(d, today) { if (!okD(d)) return ''; const x = noon(d), y = String(x.getUTCFullYear()); today = today || day(Date.now());
    return `${WD[x.getUTCDay()]} ${x.getUTCDate()} ${MON[x.getUTCMonth()]}${today.slice(0, 4) === y ? '' : ' ' + y}`; }
  function dayHead(d, today) { today = today || day(Date.now()); return d === today ? 'Today' : d === add(today, -1) ? 'Yesterday' : dayText(d, today); }
  const when = (t, today) => okT(t) ? `${dayText(day(t), today)}, ${time(t)}` : '';
  const happened = (e, today) => e && e.day_only ? dayText(day(e.happened_at), today) : when(e && e.happened_at, today);
  const late = n => { n = +n || 0; return n > 0 ? `Recorded ${n} day${n === 1 ? '' : 's'} later` : ''; };
  // the phone's clock was out when it sent this (seconds; minus is fast): the times from its clock were put right
  const clockOff = n => { const m = Math.round(Math.abs(+n || 0) / 60), h = Math.floor(m / 60), x = m % 60; if (!m) return '';
    const t = [h ? h + (h === 1 ? ' hour' : ' hours') : '', x ? x + (x === 1 ? ' minute' : ' minutes') : ''].filter(Boolean).join(' '); return `This phone's clock was ${t} ${n < 0 ? 'fast' : 'slow'} when it sent this, so the times it gave were put right. Check the day and time.`; };
  const phoneSaved = (e, today) => e && okT(e.phone_at) && okT(e.recorded_at) && ms(e.recorded_at) - ms(e.phone_at) > 10 * 60000 ? when(e.phone_at, today) : '';
  // the exact moment of a New Zealand day and clock time: the offset is read at the answer itself, so daylight saving is right on both sides
  function at(d, hm) {
    if (!okD(d) || !/^([01]\d|2[0-3]):[0-5]\d$/.test(String(hm || ''))) return null;
    const want = Date.parse(d + 'T' + hm + ':00Z'); let t = want;
    for (let i = 0; i < 3; i++) { const p = parts(t), shown = Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute); if (shown === want) break; t += want - shown; }
    return new Date(t).toISOString();
  }

  // ── his words
  const clean = t => { const v = String(t == null ? '' : t).replace(/\r\n?/g, '\n').replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g, ''); return v.replace(/[ \n\t]/g, '') === '' ? '' : v; };
  // counted as the database counts them: a picture character is one, not two
  const len = t => Array.from(String(t || '')).length;
  const count = t => (String(t || '').match(/\S+/g) || []).length;
  const isLong = t => count(t) >= LONG;
  // the start of a long entry for a list, cut between words; more says there is more of it
  function excerpt(t, n) { t = String(t || ''); n = n || 280; if (t.length <= n) return { text: t, more: false };
    const s = t.slice(0, n + 1), i = Math.max(s.lastIndexOf(' '), s.lastIndexOf('\n')); return { text: t.slice(0, i > n * 0.6 ? i : n).replace(/[\uD800-\uDBFF]$/, '').replace(/\s+$/, ''), more: true }; }

  // ── who and where, suggested from his words
  const flat = s => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[\u2018\u2019]/g, "'");
  const tokens = s => (flat(s).replace(/'s\b/gi, '').replace(/'/g, '').match(/[A-Za-z0-9]+/g) || []).map(w => ({ t: w.toLowerCase(), cap: /^[A-Z]/.test(w) }));
  // names that are also everyday words: only counted when written with a capital
  const COMMON = new Set('will mark may grace rose bill sunny hope faith joy dawn june april august summer art rob pat sue drew chase guy rich frank earnest penny ruby pearl ivy olive robin jack don ray gene dean chance hunter mason carter miles max van so an my no to in on by do he me we us it is as at be go or up the and for but not you all can had her was one our out day get has him his how man new now old see two way who boy did its let put say she too use home house street road place call open young long short brown green white black gray grey king knight law little low moon page park price reed ross sharp stone strong swift walker wall waters west wood woods field fields bond banks bush church cook day english french golding hall hill land lane may north price west best love loan'.split(' '));
  const TYPES = { street: 'st', st: 'st', road: 'rd', rd: 'rd', avenue: 'ave', ave: 'ave', av: 'ave', terrace: 'tce', tce: 'tce', ter: 'tce', place: 'pl', pl: 'pl', crescent: 'cres', cres: 'cres', cr: 'cres', drive: 'dr', dr: 'dr', lane: 'ln', ln: 'ln', court: 'ct', ct: 'ct', close: 'cl', cl: 'cl', way: 'way', grove: 'gr', gr: 'gr', highway: 'hwy', hwy: 'hwy', rise: 'rise', quay: 'quay', parade: 'pde', pde: 'pde', square: 'sq', sq: 'sq' };
  const isNum = t => /^\d+[a-z]?$/.test(t);
  function seqAt(W, S) { const out = []; if (!S.length) return out; for (let i = 0; i + S.length <= W.length; i++) { let y = true; for (let j = 0; j < S.length && y; j++) y = W[i + j].t === S[j]; if (y) out.push(i); } return out; }
  function scoreName(W, nm) {
    const N = tokens(nm).map(x => x.t); if (!N.length) return 0;
    if (N.length > 1 && seqAt(W, N).length) return 100;
    const hit = t => W.filter((x, i) => x.t === t && !(W[i + 1] && TYPES[W[i + 1].t])),   // "Example Street" is a street, not someone called Example
      first = hit(N[0]), last = N.length > 1 ? hit(N[N.length - 1]) : [];
    const cap = h => h.some(x => x.cap), plain = t => !COMMON.has(t);
    if (first.length && last.length && (cap(first) || cap(last) || (plain(N[0]) && plain(N[N.length - 1])))) return 80;
    if (first.length && N[0].length > 1) { if (cap(first)) return plain(N[0]) ? 50 : 20; if (plain(N[0])) return 35; }
    if (last.length && N[N.length - 1].length > 2 && cap(last)) return plain(N[N.length - 1]) ? 40 : 15;
    return 0;
  }
  // an address: the number must be right. "14 Example Street" never suggests number 12
  function scoreAddress(W, ad) {
    const A = tokens(String(ad || '').split(',')[0]).map(x => x.t); let i = A.findIndex(isNum); if (i < 0) i = -1;
    let nums = []; while (i >= 0 && i < A.length && isNum(A[i])) nums.push(A[i++]);
    let S = A.slice(i < 0 ? 0 : i), type = ''; if (S.length > 1 && TYPES[S[S.length - 1]]) type = TYPES[S.pop()];
    if (!S.length || (S.length === 1 && S[0].length < 3)) return 0;
    let best = 0;
    seqAt(W, S).forEach(p => {
      const after = W[p + S.length], at = after && TYPES[after.t]; if (type && at && at !== type) return;   // Example Road is not Example Street
      const said = []; for (let j = p - 1; j >= 0 && isNum(W[j].t); j--) said.unshift(W[j].t);
      if (said.length && nums.length) {
        if (said[said.length - 1] !== nums[nums.length - 1]) return;
        if (said.length > 1 && nums.length > 1 && said[said.length - 2] !== nums[nums.length - 2]) return;
        best = Math.max(best, said.length === nums.length ? 100 : 70); return;
      }
      if (said.length) return;
      if (at) best = Math.max(best, 45); else if (W[p].cap && !COMMON.has(S[0])) best = Math.max(best, 35);
    });
    return best;
  }
  const keyOf = t => t.kind + ':' + t.id;
  // pool: [{ kind, id, label, sub, names: [], address, links: ['property:<id>'] }]. on: what is ticked already (tags), left out here
  function suggest(words, pool, on, max) {
    const W = tokens(words), have = new Set((on || []).map(keyOf)), own = new Map(), by = new Map();
    if (!W.length) return [];
    (pool || []).forEach(p => { by.set(keyOf(p), p); own.set(keyOf(p), Math.max(0, ...(p.names || []).map(n => scoreName(W, n)), p.address ? scoreAddress(W, p.address) : 0)); });
    const scores = new Map(own);
    // someone linked to a place he named (or a place whose owner he named): one step only, never from another suggestion
    (pool || []).forEach(p => (p.links || []).forEach(l => { if (!by.has(l)) return; const a = own.get(l), b = own.get(keyOf(p)), k = keyOf(p);
      if (a >= 50) scores.set(k, Math.max(scores.get(k), b ? b + 10 : 30)); if (b >= 50) scores.set(l, Math.max(scores.get(l), a ? a + 10 : 30)); }));
    const O = { person: 0, property: 1, lead: 2, offer: 3 };
    return [...scores].filter(([k, s]) => s > 0 && !have.has(k)).map(([k, s]) => ({ p: by.get(k), s }))
      .sort((x, y) => y.s - x.s || O[x.p.kind] - O[y.p.kind] || String(x.p.label).localeCompare(String(y.p.label), 'en-NZ')).slice(0, max || 8).map(x => x.p);
  }
  // the search box on the same screen: every word he types must be in the name or the address
  function find(q, pool, on, max) {
    const T = tokens(q).map(x => x.t), have = new Set((on || []).map(keyOf)); if (!T.length) return [];
    return (pool || []).filter(p => !have.has(keyOf(p))).map(p => { const s = tokens([p.label, p.sub, p.address].concat(p.names || []).join(' ')).map(x => x.t); return T.every(t => s.some(w => w.startsWith(t))) ? p : null; })
      .filter(Boolean).slice(0, max || 12);
  }

  root.DY = { TZ, CH, HOW, MAX, LONG, how, kind, chips, names, head, day, clock, time, add, okDay: okD, dayText, dayHead, when, happened, late, phoneSaved, clockOff, at, clean, len, count, isLong, excerpt, tokens, suggest, find, keyOf };
})(typeof window !== 'undefined' ? window : globalThis);
if (typeof module !== 'undefined' && module.exports) module.exports = (typeof window !== 'undefined' ? window : globalThis).DY;
