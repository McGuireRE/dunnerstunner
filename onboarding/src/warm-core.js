// Insulation, heating and windows, each its own answer on an agreement (migration 133; Tim, 1 January 2027: "it is very important in Dunedin to ensure these are
// parsed out and well described"). The rules and the words alone, with nothing about the page or the database, so they are tested alone (warm-core.test.js).
// The pages are warm-ui.js. fn/pdf.ts reads this same file for the agreement's PDF. fv_warm in migration 133 holds the same rules for a First visit's taps (tests/warm-local.js keeps the two the same).
//
// An answer is kept as plain words, so the property file, its history and every list that shows a fact can show it as it is:
//   hCeil, hUnder, hWalls   "Yes; blanket or segments; about 2016; certificate or invoice. In their words: “Wool”"      "Not sure"      "Concrete floor"
//   hHeat                   "Central heating (runs on diesel; radiators; lounge, hallway) · Wood burner (lounge). In their words: “New in 2019”"
//   hWin                    "A mix: triple (main bedroom), double (lounge, kitchen); fitted into the older frames; frames: timber, aluminium"
//   WARM.parse(key, words)      what was answered, or null when it isn't an answer         WARM.format(key, answer)   the words for it, '' for none
//   WARM.missing(answers)       the first question with no answer, in words, or ''         WARM.has(answers)          whether any of the five is there
//   WARM.rows(answers)          the agreement's own wording: [[heading, [lines]]], or null when none of the five is there, so an older agreement reads as it always did
//   WARM.short(answers)         the same in a few words, for a file, an appraisal or a recap: [[heading, words]]
//   WARM.fact(key, words)       one of them in a few words, for a list of a home's facts. '' when it is nothing to show a buyer
//   WARM.offers(answers)        what the Vendor Declaration and Healthy Homes can be offered: { insulation, glazing, burner, c2, c3, u2, u3, w1, h2, gtype, ceil, under, wall, heater }
//   WARM.pump(answers)          a heat pump stays with the house, but there is none under Heating
(function (root) {
  'use strict';
  const INS = ['hCeil', 'hUnder', 'hWalls'], KEYS = INS.concat('hHeat', 'hWin'), LABEL = { hCeil: 'Ceiling insulation', hUnder: 'Underfloor insulation', hWalls: 'Wall insulation', hHeat: 'Heating', hWin: 'Windows' }, PLACE = { hCeil: 'Ceiling', hUnder: 'Underfloor', hWalls: 'Walls' };
  const SLAB = 'Concrete floor', HAVE = ['Yes', 'Partly', 'None', 'Not sure'], KIND = ['Blanket or segments', 'Loose-fill', 'Polystyrene', 'Foil', 'Not sure'], HOW = ['Certificate or invoice', 'Seen it', 'Was told'];
  const NONE = 'No fixed heating', OTHER = 'Other', OFF = 'Not working or not used', HEAT = ['Heat pump', 'Ducted heat pump', 'Central heating', 'Wood burner', 'Multi-fuel burner', 'Pellet fire', 'Open fire', 'Gas heater', 'Night store heater', 'Panel heater', 'Underfloor heating', 'Heat transfer system', 'Ventilation system', OTHER, NONE];
  const ROOM = ['Lounge', 'Dining', 'Kitchen', 'Hallway', 'Main bedroom', 'Other bedrooms', 'Bathroom', 'Whole home'], ON = ['Gas', 'Diesel', 'Heat pump', 'Wood or pellets', 'Electricity', 'Not sure'], OUT = ['Radiators', 'Underfloor', 'Ducted vents'];
  const GLASS = ['Single', 'Double', 'Triple', 'A mix', 'Not sure'], MIX = ['Triple', 'Double', 'Single'], FRAME = ['Timber', 'Aluminium', 'Thermally broken aluminium', 'uPVC', 'Not sure'], RETRO = 'Fitted into the older frames';
  const low = s => !s ? '' : /^[A-Z]{2}/.test(s) ? s : s[0].toLowerCase() + s.slice(1), up = s => s ? s[0].toUpperCase() + s.slice(1) : '', and = a => a.length > 1 ? a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1] : a[0] || '';
  const find = (list, s) => list.find(x => x.toLowerCase() === String(s || '').trim().toLowerCase()) || '', order = (list, a) => list.filter(x => a.includes(x)).concat(a.filter((x, i) => !list.includes(x) && a.indexOf(x) === i));
  // his or their own words, on one line, without the marks that say where they begin and end
  const tidy = (s, n) => String(s == null ? '' : s).replace(/[“”]/g, '"').replace(/ ?· ?/g, ', ').replace(/\s+/g, ' ').trim().slice(0, n).trim(), name = s => tidy(String(s == null ? '' : s).replace(/[();]/g, ' '), 80), SAYS = '. In their words: “', WORDS = 300;
  const room = s => tidy(String(s || '').replace(/[();,·]/g, ' '), 40);
  const say = (base, w) => { const t = tidy(w, WORDS); return base && t ? `${base}${SAYS}${t}”` : base; };
  const cut = s => { const t = String(s == null ? '' : s).trim(), i = t.indexOf(SAYS); return i < 0 || !t.endsWith('”') ? [t, ''] : [t.slice(0, i), t.slice(i + SAYS.length, -1)]; };
  const year = y => /^(18|19|20)\d\d$/.test(String(y || '').trim()) ? String(y).trim() : '';
  // "timber (bathroom), aluminium": names, each with its rooms
  const listed = (o, list) => order(list, Object.keys(o)).map(k => low(k) + ((o[k] || []).length ? ` (${order(ROOM, o[k]).map(low).join(', ')})` : '')).join(', ');
  function unlisted(s, list) { const o = {}, re = /\s*([^(),]+?)\s*(?:\(([^()]*)\))?\s*(?:,|$)/y; let m; re.lastIndex = 0; while (re.lastIndex < s.length) { m = re.exec(s); if (!m || !m[0]) return null; const k = find(list, m[1]); if (!k) return null; o[k] = rooms(m[2]); } return Object.keys(o).length ? o : null; }
  const rooms = s => String(s || '').split(',').map(x => x.trim()).filter(Boolean).map(x => find(ROOM, x) || up(x));

  function parseIns(key, t) {
    const [b, w] = cut(t), p = b.split('; '), a = find(key === 'hUnder' ? HAVE.concat(SLAB) : HAVE, p[0]), v = { a, kind: '', year: '', how: '', w };
    if (!a) return null; if (!['Yes', 'Partly'].includes(a)) return p.length > 1 ? null : v;
    for (const x of p.slice(1)) { const k = x === 'kind not sure' ? 'Not sure' : find(KIND, x), y = /^about (\d{4})$/.exec(x), h = find(HOW, x); if (k) v.kind = k; else if (y && year(y[1])) v.year = y[1]; else if (h) v.how = h; else return null; }
    return v;
  }
  function formatIns(key, v) {
    if (!v || !v.a || (v.a === SLAB && key !== 'hUnder')) return ''; const more = ['Yes', 'Partly'].includes(v.a);
    return say([v.a].concat(more ? [v.kind === 'Not sure' ? 'kind not sure' : low(v.kind), year(v.year) ? 'about ' + year(v.year) : '', low(v.how)].filter(Boolean) : []).join('; '), more ? v.w : '');
  }
  // what they have, in the list's order: [{ h, what, on, out, rooms, off, w }]
  function parseHeat(t) {
    const s = String(t == null ? '' : t).trim(); if (!s) return null; const out = [];
    for (const x of s.split(' · ')) { const [b, w] = cut(x), m = /^([^(]+?)(?: \(([^()]*)\))?$/.exec(b); if (!m) return null; const o = /^other: (.+)$/i.exec(m[1]), h = o ? OTHER : find(HEAT, m[1]); if (!h || out.some(y => y.h === h)) return null;
      const v = { h, what: o ? o[1] : '', on: '', out: [], rooms: [], off: false, w };
      (m[2] || '').split(/[;,]/).map(y => y.trim()).filter(Boolean).forEach(y => { const r = /^runs on (.+)$/i.exec(y); if (r && h === 'Central heating' && find(ON, r[1])) v.on = find(ON, r[1]); else if (h === 'Central heating' && find(OUT, y)) v.out.push(find(OUT, y)); else if (find([OFF], y)) v.off = true; else v.rooms.push(find(ROOM, y) || up(y)); });
      out.push(v); }
    return out.length > 1 && out.some(y => y.h === NONE) ? null : out;
  }
  function formatHeat(l) {
    const a = (l || []).filter(v => v && HEAT.includes(v.h)), use = a.some(v => v.h === NONE) ? [{ h: NONE }] : HEAT.map(h => a.find(v => v.h === h)).filter(Boolean);
    return use.map(v => { if (v.h === NONE) return NONE; const c = v.h === 'Central heating', p = [c && v.on ? 'runs on ' + low(v.on) : '', c ? order(OUT, v.out || []).map(low).join(', ') : '', order(ROOM, (v.rooms || []).map(room).filter(Boolean)).map(low).join(', '), v.off ? low(OFF) : ''].filter(Boolean).join('; ');
      return say((v.h === OTHER && name(v.what) ? 'Other: ' + name(v.what) : v.h) + (p ? ` (${p})` : ''), v.w); }).join(' · ');
  }
  // { a, g: { Double: [rooms] }, f: { Timber: [rooms] }, retro, w }
  function parseWin(t) {
    const [b, w] = cut(t), p = b.split('; '), m = /^(a mix): (.+)$/i.exec(p[0]), a = m ? 'A mix' : find(GLASS, p[0]), v = { a, g: {}, f: {}, retro: false, w }; if (!a) return null;
    if (m) { v.g = unlisted(m[2], MIX); if (!v.g) return null; }
    for (const x of p.slice(1)) { if (find([RETRO], x)) v.retro = true; else if (/^frames: /i.test(x)) { v.f = unlisted(x.slice(8), FRAME); if (!v.f) return null; } else return null; }
    return v;
  }
  function formatWin(v) {
    if (!v || !GLASS.includes(v.a)) return ''; const g = v.a === 'A mix' ? listed(v.g || {}, MIX) : '', f = v.f && v.f['Not sure'] ? 'not sure' : listed(v.f || {}, FRAME), dbl = v.a === 'Double' || (v.a === 'A mix' && !!(v.g || {}).Double);
    return say([v.a + (g ? ': ' + g : ''), v.retro && dbl ? low(RETRO) : '', f ? 'frames: ' + f : ''].filter(Boolean).join('; '), v.w);
  }
  const parse = (k, t) => typeof t !== 'string' || !t.trim() ? null : INS.includes(k) ? parseIns(k, t) : k === 'hHeat' ? parseHeat(t) : k === 'hWin' ? parseWin(t) : null;
  const format = (k, v) => INS.includes(k) ? formatIns(k, v) : k === 'hHeat' ? formatHeat(v) : k === 'hWin' ? formatWin(v) : '';
  const given = (an, k) => typeof (an || {})[k] === 'string' && !!an[k].trim(), has = an => KEYS.some(k => given(an, k));
  const missing = an => { const k = KEYS.find(x => !parse(x, (an || {})[x])); return k ? LABEL[k].toLowerCase() : ''; };

  /* the agreement's wording, on the page and in the PDF */
  const own = w => w ? ` In the Client's words: “${w}”` : '', list = a => and(a.map(low)), at = a => a && a.length ? ` (${list(a)})` : '';
  function insSays(v) {
    if (v.a === SLAB) return 'concrete floor'; if (v.a === 'None') return 'no insulation known to the Client'; if (v.a === 'Not sure') return 'not known to the Client';
    const d = [v.kind && v.kind !== 'Not sure' ? low(v.kind) : '', v.year ? 'about ' + v.year : ''].filter(Boolean).join(', '), t = (v.a === 'Partly' ? 'partly insulated' : 'insulated') + (d ? ` (${d})` : '');
    return v.how === HOW[0] ? t + '. The Client has a certificate or invoice' : v.how === HOW[1] ? t + ', seen by the Client' : v.how === HOW[2] ? 'the Client was told it is ' + t : 'the Client believes it is ' + t;
  }
  const heatSays = v => { if (v.h === NONE) return 'No fixed heating.'; const p = [v.on === 'Not sure' ? 'what it runs on is not known to the Client' : v.on ? 'runs on ' + low(v.on) : '', list(v.out), list(v.rooms), v.off ? low(OFF) : ''].filter(Boolean).join('; '); return (v.h === OTHER ? up(v.what) || 'Other heating' : v.h) + (p ? ` (${p})` : '') + '.' + own(v.w); };
  function winSays(v) {
    const o = [], f = Object.keys(v.f), g = Object.keys(v.g);
    if (v.a === 'Not sure') o.push('Glazing: not known to the Client.'); else if (v.a !== 'A mix') o.push(v.a + ' glazed.'); else if (!g.length) o.push('A mix of glazing.'); else g.forEach(k => o.push(v.g[k].length ? `${k} glazed${at(v.g[k])}.` : `Partly ${low(k)} glazed.`));   // in a mix, one with no rooms is never said of the whole home
    if (v.retro) o.push('Double glazing fitted into the older frames.');
    if (f.length < 2) f.forEach(k => o.push(k === 'Not sure' ? 'Frames: not known to the Client.' : `${k} frames.`));
    else { const some = f.filter(k => !v.f[k].length); f.filter(k => v.f[k].length).forEach(k => o.push(`${k} frames${at(v.f[k])}.`)); if (some.length) o.push(some.length < 2 ? `Some ${low(some[0])} frames.` : up(list(some)) + ' frames.'); }
    if (v.w) o.push(own(v.w).trim()); return o;
  }
  // words that aren't one of the answers (nothing on a page makes any) are printed as they stand, never left out
  function rows(an) {
    if (!has(an)) return null; const v = k => parse(k, an[k]), raw = k => given(an, k) ? [String(an[k]).trim()] : ['–'];
    const out = [['Insulation', INS.map(k => { const x = v(k); return `${PLACE[k]}: ${x ? insSays(x) + '.' + own(x.w) : raw(k)[0]}`; })], ['Heating', v('hHeat') ? v('hHeat').map(heatSays) : raw('hHeat')], ['Windows', v('hWin') ? winSays(v('hWin')) : raw('hWin')]];
    const n = String(an.pHeat || '').trim(); if (n) out.push(['Heating and insulation notes', [n]]); return out;
  }

  /* in a few words */
  const insShort = v => v.a === SLAB ? 'concrete floor' : [low(v.a), v.kind && v.kind !== 'Not sure' ? low(v.kind) : '', v.year ? 'about ' + v.year : ''].filter(Boolean).join(', ');
  const heatShort = v => { const p = [v.on && v.on !== 'Not sure' ? low(v.on) : '', list(v.out), list(v.rooms), v.off ? low(OFF) : ''].filter(Boolean).join('; '); return (v.h === OTHER ? name(v.what) || 'Other heating' : v.h) + (p ? ` (${p})` : ''); };
  const winShort = v => { const g = Object.keys(v.g), f = Object.keys(v.f).filter(k => k !== 'Not sure'); return [v.a === 'Not sure' ? 'Glazing not sure' : v.a !== 'A mix' ? v.a + ' glazed' : g.length ? up(and(g.map(k => v.g[k].length ? low(k) + at(v.g[k]) : 'partly ' + low(k)))) + ' glazed' : 'A mix of glazing', v.retro ? low(RETRO) : '', f.length ? and(f.map(low)) + ' frames' : ''].filter(Boolean).join(', '); };
  const shorts = an => { const v = k => parse(k, (an || {})[k]), o = [], i = INS.filter(v).map(k => `${low(PLACE[k])} ${insShort(v(k))}`); if (i.length) o.push(['Insulation', up(i.join('; '))]); if (v('hHeat')) o.push(['Heating', up(v('hHeat').map((x, n) => n ? low(heatShort(x)) : heatShort(x)).join(', '))]); if (v('hWin')) o.push(['Windows', winShort(v('hWin'))]); return o; };
  const short = an => { const o = shorts(an), n = String((an || {}).pHeat || '').trim(); return n ? o.concat([[o.length ? 'Heating and insulation notes' : 'Heating and insulation', n]]) : o; };

  // one of them on its own, as a fact to show a buyer: '' where there is nothing to say
  const fact = (k, t) => { const v = parse(k, t); if (!v) return ''; if (INS.includes(k)) return ['Yes', 'Partly', SLAB].includes(v.a) ? up(insShort(v)) : ''; if (k === 'hHeat') return v[0].h === NONE ? '' : v.map((x, n) => n ? low(heatShort(x)) : heatShort(x)).join(', '); return v.a === 'Not sure' ? '' : winShort(v); };
  const FIRE = ['Wood burner', 'Multi-fuel burner', 'Pellet fire', 'Open fire'];
  function offers(an) {
    const v = k => parse(k, (an || {})[k]), o = {}, s = Object.fromEntries(shorts(an)), h = v('hHeat'), w = v('hWin'), put = (k, t) => { if (t) o[k] = t; };
    put('insulation', s.Insulation); put('glazing', s.Windows); if (h) { put('burner', up(h.filter(x => FIRE.includes(x.h) || (x.h === OTHER && /fire|burner|stove/i.test(x.what))).map(heatShort).map((x, i) => i ? low(x) : x).join(', ')));
      const live = h.filter(x => x.h !== NONE && x.h !== 'Ventilation system' && x.h !== 'Heat transfer system' && !x.off); put('h2', live.map(heatShort).join(', ')); put('heater', o.h2); }
    [['hCeil', 'c'], ['hUnder', 'u']].forEach(([k, c]) => { const x = v(k); if (!x || !['Yes', 'Partly'].includes(x.a)) return; put(c + '2', x.year ? 'Installed about ' + x.year : ''); put(c + '3', x.kind !== 'Not sure' && x.kind); });
    if (v('hUnder') && v('hUnder').a === SLAB) put('under', 'N/A'); if (v('hWalls')) put('w1', up(insShort(v('hWalls'))));
    if (w && w.a !== 'Not sure') put('gtype', w.a === 'A mix' ? s.Windows : w.a + ' glazed'); return o;
  }
  // "Heat pump" is ticked in the chattels to begin with, whatever the home has
  const pump = an => { const h = parse('hHeat', (an || {}).hHeat); return !!h && ((an || {}).chattels || []).includes('Heat pump') && !h.some(x => /heat pump/i.test(x.h) || x.on === 'Heat pump' || /heat pump/i.test(x.what)); };

  /* a First visit's taps: rooms [{ base, label, features }], and the two lists. What a tap can't say is left for the owner (fv_warm in migration 133 is the same) */
  const TAP = { 'Heat pump': 'Heat pump', 'Woodburner': 'Wood burner', 'Panel heater': 'Panel heater', 'Underfloor heating': 'Underfloor heating', 'Ventilation': 'Ventilation system' }, BASE = { living: 'Lounge', open_plan: 'Open plan living', lounge: 'Lounge', dining: 'Dining', kitchen: 'Kitchen', hallway: 'Hallway', bedroom: 'Other bedrooms', bathroom: 'Bathroom' };
  const roomOf = r => /master|main bed/i.test(r.label || '') ? 'Main bedroom' : BASE[r.base] || find(ROOM, room(r.label)) || room(r.label);
  function fromVisit(list, ins, glz) {
    const o = {}, I = ins || [], G = glz || [], R = list || [], spots = I.filter(x => ['Ceiling', 'Underfloor', 'Walls'].includes(x)), part = I.includes('Partial');
    if (!I.includes('None seen') && !(part && spots.length > 1)) spots.forEach(x => { o[{ Ceiling: 'hCeil', Underfloor: 'hUnder', Walls: 'hWalls' }[x]] = part ? 'Partly' : 'Yes'; });
    const H = Object.keys(TAP).concat('Fireplace').map(f => ({ h: TAP[f] || OTHER, what: TAP[f] ? '' : 'Fireplace', rooms: R.filter(r => (r.features || []).includes(f)).map(roomOf).filter(Boolean), n: R.filter(r => (r.features || []).includes(f)).length })).filter(x => x.n);
    const t = formatHeat(H); if (t) o.hHeat = t;
    const g = MIX.filter(x => G.includes(x) || (x === 'Double' && G.includes('Retrofit double'))), a = G.includes('Mixed') || g.length > 1 ? 'A mix' : g[0] || '';
    if (a) o.hWin = formatWin({ a, g: Object.fromEntries(g.map(x => [x, []])), retro: G.includes('Retrofit double'), f: G.includes('Thermal break') ? { 'Thermally broken aluminium': [] } : {} });
    return o;
  }
  const API = { KEYS, INS, LABEL, PLACE, SLAB, HAVE, KIND, HOW, HEAT, NONE, OTHER, OFF, ROOM, ON, OUT, GLASS, MIX, FRAME, RETRO, WORDS, parse, format, has, missing, rows, short, fact, offers, pump, fromVisit, tidy, year };
  root.WARM = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
