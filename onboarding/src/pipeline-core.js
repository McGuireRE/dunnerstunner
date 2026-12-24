// The pipeline on a map, by suburb and nearby, and LockedOn's file (082; onboarding/PIPELINE-PLAN.md, part A2). Rules only: no page, no
// database, no storage. Pages: pipeline-ui.js. The kinds, the never-a-lead words and the import's fields are the database's own
// (migrations/082_pipeline_map.sql).
(function () {
  // the three kinds, furthest last; a buyer has none
  const KINDS = [['lead', 'Lead'], ['appr', 'Appraisal'], ['list', 'Coming to market']];
  const KIND_TAG = { lead: 'Lead', appr: 'Appraisal', list: 'Coming' };
  const rank = k => ({ lead: 1, appr: 2, list: 3 }[k] || 0);

  // ── what Buyer-safe may say ──
  // an address taken apart into its street, with no number, unit, building or anything else, and its suburb. Anything it is not sure of is ''
  const TYPES = ['street', 'st', 'road', 'rd', 'avenue', 'ave', 'av', 'crescent', 'cres', 'cr', 'place', 'pl', 'terrace', 'tce', 'ter', 'drive', 'dr', 'lane', 'ln', 'highway', 'hwy', 'court', 'ct', 'crt', 'grove', 'gr', 'parade', 'pde', 'square', 'sq', 'close', 'cl', 'esplanade', 'esp', 'boulevard', 'blvd', 'way', 'rise', 'heights', 'hts', 'track', 'mews', 'row', 'view', 'walk', 'quay', 'loop', 'glade', 'glen'];
  const DIRS = ['north', 'south', 'east', 'west', 'upper', 'lower', 'extension'];
  const LONG = { st: 'Street', rd: 'Road', ave: 'Avenue', av: 'Avenue', cres: 'Crescent', cr: 'Crescent', pl: 'Place', tce: 'Terrace', ter: 'Terrace', dr: 'Drive', ln: 'Lane', hwy: 'Highway', ct: 'Court', crt: 'Court', gr: 'Grove', pde: 'Parade', sq: 'Square', cl: 'Close', esp: 'Esplanade', blvd: 'Boulevard', hts: 'Heights' };
  const CITY = /^(dunedin|dunedin city|otago|new zealand|nz|aotearoa|south island)$/i;
  const WORD = /^\p{L}[\p{L}'’.-]*$/u;
  const cap = w => /^[A-Z]{3,}$/.test(w) ? w[0] + w.slice(1).toLowerCase() : /^\p{Ll}/u.test(w) ? w[0].toUpperCase() + w.slice(1) : w;
  function streetIn(part) {
    const w = String(part || '').replace(/\//g, ' / ').split(/\s+/).filter(Boolean); let at = -1;
    w.forEach((x, i) => { if (TYPES.includes(x.toLowerCase().replace(/\./g, ''))) at = i; });
    if (at < 1) return '';
    // only what is between the house number and the street's own word: a building's or a person's name before the number is left out
    let from = -1; for (let i = 0; i < at; i++) if (/\d/.test(w[i])) from = i;
    if (from < 0) return '';
    const name = w.slice(from + 1, at); if (!name.length || name.length > 4 || !name.every(x => WORD.test(x) && x.length > 1)) return '';   // "14 A Example Street": the letter is part of the number
    const ty = w[at].toLowerCase().replace(/\./g, ''), dir = w[at + 1] && DIRS.includes(w[at + 1].toLowerCase()) ? ' ' + cap(w[at + 1]) : '';
    return name.map(cap).join(' ') + ' ' + (LONG[ty] || cap(ty)) + dir;
  }
  const cleanSub = s => { s = String(s || '').replace(/\b\d{4}\b/g, '').replace(/\s+/g, ' ').trim().replace(/\s+dunedin$/i, m => /^(north|south|east|west|central)\s+dunedin$/i.test(s) ? m : '').trim(); return s && s.length <= 40 && !CITY.test(s) && s.split(' ').every(x => WORD.test(x)) ? s.split(' ').map(cap).join(' ').replace(/^St\.? /, 'Saint ') : ''; };
  function parts(address) {
    const p = String(address || '').split(',').map(s => s.trim()).filter(Boolean); let street = '', suburb = '', i = 0;
    for (; i < Math.min(p.length, 3); i++) { street = streetIn(p[i]); if (street) break; if (/\d/.test(p[i]) && !/^(flat|unit|apartment|apt|level|lot)?\.?\s*[\dA-Za-z]{1,5}$/i.test(p[i])) break; }
    for (let j = (i < Math.min(p.length, 3) ? i : 0) + 1; j < p.length && !suburb; j++) if (!streetIn('1 ' + p[j])) suburb = cleanSub(p[j]);
    return { street, suburb };
  }
  const streetOf = a => parts(a).street;
  const suburbKey = s => String(s || '').toLowerCase().replace(/^(st\.?|saint) /, 'saint ').replace(/^(mt\.?|mount) /, 'mount ').replace(/[^\p{L}]+/gu, ' ').trim();
  // the timing, in words chosen here: nothing he typed is ever repeated, only a season, a month, a holiday or a year found in it
  const SEASON = '(spring|summer|autumn|winter|january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec)';
  const MONTH = { jan: 'January', feb: 'February', mar: 'March', apr: 'April', jun: 'June', jul: 'July', aug: 'August', sept: 'September', sep: 'September', oct: 'October', nov: 'November', dec: 'December' };
  function roughWhen(typed, target, today) {
    if (/^\d{4}-\d{2}-\d{2}$/.test(target || '') && target >= (today || '')) { const w = window.TLC ? window.TLC.around(target) : ''; if (w) return cap(w) + (target.slice(0, 4) !== String(today || '').slice(0, 4) ? ' ' + target.slice(0, 4) : ''); }
    const t = String(typed || '').toLowerCase(); let m;
    // "may" is a month only when it reads as one ("in May", "early May", "May 2027"), not "they may"
    const re = new RegExp('(?:\\b(early|mid|late)[\\s-]+)?\\b' + SEASON + '\\b(?:\\s+(20\\d\\d))?', 'g');
    while ((m = re.exec(t))) { if (m[2] === 'may' && !m[1] && !m[3] && !/\b(in|by|around|about|until|till|from|next|this)\s+$/.test(t.slice(0, m.index))) continue; if (m[2] === 'mar' && !m[1] && !m[3]) continue;
      const w = MONTH[m[2]] || m[2][0].toUpperCase() + m[2].slice(1), yr = m[3] || (/\bnext year\b/.test(t) ? 'next year' : ''), s = ['spring', 'summer', 'autumn', 'winter'].includes(m[2]) ? w.toLowerCase() : w; return cap((m[1] ? m[1] + ' ' : '') + s) + (yr ? (yr === 'next year' ? ', next year' : ' ' + yr) : ''); }
    if ((m = /\b(before|after|by) (christmas|easter|new year)\b/.exec(t))) return cap(m[1]) + ' ' + m[2].split(' ').map(cap).join(' ');
    if (/\bnext year\b/.test(t)) return 'Next year'; if (/\bthis year\b/.test(t)) return 'This year';
    if (/\b(asap|now|ready|straight ?away|immediately)\b/.test(t) && !/\bnot\b/.test(t)) return 'Soon';
    return '';
  }

  // ── places ──
  const R = 6371008.8, rad = d => d * Math.PI / 180;
  const metres = (a, b) => { const p = rad(b.lat - a.lat), q = rad(b.lon - a.lon), h = Math.sin(p / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(q / 2) ** 2; return 2 * R * Math.asin(Math.min(1, Math.sqrt(h))); };
  const spotKey = p => p.lon.toFixed(5) + ',' + p.lat.toFixed(5);
  // the fixed spot near a home that Buyer-safe shows: always the same for the same place, 70 to 130 m away. Homes at one place move together
  function near(p) { let h = 2166136261; for (const c of spotKey(p) + '|safe') { h ^= c.charCodeAt(0); h = Math.imul(h, 16777619) >>> 0; } h ^= h >>> 15; h = Math.imul(h, 2246822507) >>> 0; h ^= h >>> 13;
    const turn = (h & 0xffff) / 65536 * 2 * Math.PI, far = 70 + ((h >>> 16) & 0xffff) / 65536 * 60; return { lon: p.lon + far * Math.sin(turn) / (111320 * Math.cos(rad(p.lat))), lat: p.lat + far * Math.cos(turn) / 110574 }; }
  const saidMetres = m => m < 950 ? Math.max(10, Math.round(m / 10) * 10) + ' m' : (m / 1000).toFixed(1) + ' km';
  const roughMetres = m => 'about ' + (m < 950 ? Math.max(100, Math.round(m / 100) * 100) + ' m' : (Math.round(m / 500) / 2).toFixed(1).replace('.0', '') + ' km');

  // ── one home once, at its furthest stage ──
  // items: { key (the address key), pid, pk, ... }. Gives [{ key, main, all }], the furthest first in each
  function homes(items) { const by = new Map(), pid = new Map(), out = [];
    items.forEach(x => { let h = (x.key && by.get(x.key)) || (x.pid && pid.get(x.pid)); if (!h) out.push(h = { all: [] }); h.all.push(x); if (x.key) by.set(x.key, h); if (x.pid) pid.set(x.pid, h); });
    out.forEach(h => { h.all.sort((a, b) => rank(b.pk) - rank(a.pk) || (a.created_at < b.created_at ? 1 : -1)); h.main = h.all[0]; h.key = (h.all.find(x => x.key) || {}).key || null; });
    return out; }
  // homes by suburb, biggest first: [{ key, name, n, lead, appr, list, buyers }], those with only buyers after, and the unknown last
  function suburbs(list, buyers) { const m = new Map(), get = s => { const k = suburbKey(s); if (!m.has(k)) m.set(k, { key: k, name: s || '', n: 0, lead: 0, appr: 0, list: 0, who: new Set() }); return m.get(k); };
    list.forEach(h => { const s = get(h.suburb || ''); s.n++; s[h.main.pk]++; });
    buyers.forEach(b => (b.suburbs || []).forEach(s => { const c = cleanSub(s); if (c) get(c).who.add(b.id); }));
    return [...m.values()].map(s => Object.assign(s, { buyers: s.who.size })).sort((a, b) => (a.key ? 0 : 1) - (b.key ? 0 : 1) || b.n - a.n || b.buyers - a.buyers || a.name.localeCompare(b.name, 'en-NZ')); }

  // the background map's setting: only an https address with its three places in it, and the words it must always carry
  function tileSetting(raw) { let t = raw; if (typeof t === 'string') { try { t = JSON.parse(t); } catch (_) { return null; } } if (!t || typeof t !== 'object' || typeof t.url !== 'string') return null;
    if (!/^https:\/\/[^\s"'<>]+$/.test(t.url) || !['{z}', '{x}', '{y}'].every(x => t.url.includes(x)) || !String(t.attribution || '').trim()) return null;
    return { url: t.url, attribution: String(t.attribution).slice(0, 200), attribution_url: /^https:\/\/[^\s"'<>]+$/.test(t.attribution_url || '') ? t.attribution_url : '', max_zoom: Math.min(20, Math.max(10, +t.max_zoom || 18)) }; }

  // ── LockedOn's file ──
  const NEVER = /\b(sold|settled|live|for sale|on the market|under offer|under contract|unconditional|conditional)\b/;
  const never = s => NEVER.test(String(s || '').toLowerCase().replace(/(not yet|not|never|pre)[ -]+(sold|settled|live|on the market|for sale|unconditional)/g, ''));
  // comma, semicolon or tab, quotes, line breaks inside quotes, and the mark some programs put first
  function csv(text) { text = String(text || '').replace(/^\uFEFF/, ''); const first = text.slice(0, 5000).split(/\r?\n/)[0].replace(/"[^"]*"/g, ''), n = c => first.split(c).length, sep = [',', ';', '\t'].sort((a, b) => n(b) - n(a))[0];
    const rows = []; let row = [], v = '', q = false;
    for (let i = 0; i < text.length; i++) { const c = text[i];
      if (q) { if (c === '"') { if (text[i + 1] === '"') { v += '"'; i++; } else q = false; } else v += c; }
      else if (c === '"' && !v.trim()) { q = true; v = ''; } else if (c === sep) { row.push(v.trim()); v = ''; }
      else if (c === '\n' || c === '\r') { if (c === '\r' && text[i + 1] === '\n') i++; row.push(v.trim()); v = ''; rows.push(row); row = []; } else v += c; }
    if (v || row.length) { row.push(v.trim()); rows.push(row); }
    const full = rows.filter(r => r.some(x => x)); return { head: full[0] || [], rows: full.slice(1) }; }
  // the fields used, with the headings each may be under. Nobody has seen a real export, so these are plain guesses, always shown to correct
  const FIELDS = [['address', 'Address', [/^(property |full |display )?address$/, /^property$/, /address/]], ['unit', 'Unit or flat number', [/^(unit|flat)( (no|number))?$/]], ['number', 'Street number', [/^(street|house) (no|number)$/, /^number$/]], ['street', 'Street name', [/^street( name)?$/]], ['suburb', 'Suburb', [/^(property )?suburb$/, /suburb|locality/]],
    ['status', 'Status', [/^(property |listing )?status$/, /status|stage/]], ['name', 'Person\'s name', [/^(vendor|owner|contact|client)s?( name)?$/, /^(full |display )?name$/, /(vendor|owner|contact|client).*name/]], ['first', 'First name', [/^first ?name$|^given name$/, /first ?name/]], ['last', 'Last name', [/^(last ?name|surname|family name)$/, /last ?name|surname/]],
    ['email', 'Email', [/^e ?mail( address)?$/, /e ?mail/]], ['phone', 'Mobile or phone', [/^(mobile|cell)( phone| number)?$/, /mobile|cell/, /^phone( number)?$/, /phone/]], ['dnc', 'Do not contact', [/do ?not ?contact|^dnc$|opt(ed)? ?out|unsubscribed/]], ['id', 'LockedOn\'s number for the property', [/^(property )?(id|uuid)$/, /property.*(id|uuid)$/]], ['client_id', 'LockedOn\'s number for the person', [/(client|contact|vendor|owner) ?(id|uuid)$/]], ['appraisal_on', 'Appraisal date', [/apprais.*(date|on|appointment)|date.*apprais/]]];
  const headKey = h => String(h || '').toLowerCase().replace(/[_\-./]+/g, ' ').replace(/[^a-z0-9 ]+/g, '').replace(/\s+/g, ' ').trim();
  function columns(head) { const keys = head.map(headKey), used = new Set(), out = {}; for (let pass = 0; pass < 4; pass++) FIELDS.forEach(([f, , res]) => { if (f in out || !res[pass]) return; const i = keys.findIndex((k, j) => !used.has(j) && k && res[pass].test(k)); if (i >= 0) { out[f] = i; used.add(i); } });
    if ('first' in out && 'last' in out && 'name' in out && out.name >= 0 && !/name|vendor|owner/.test(keys[out.name])) delete out.name; return out; }
  const dayIn = v => { v = String(v || '').trim(); let m = /^(\d{4})-(\d{1,2})-(\d{1,2})/.exec(v), y, mo, d; if (m) [, y, mo, d] = m; else if ((m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})/.exec(v))) [, d, mo, y] = m; else return '';   // day first, as in New Zealand
    const s = `${y}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')}`, t = new Date(s + 'T00:00:00Z'); return !isNaN(t) && t.toISOString().slice(0, 10) === s ? s : ''; };
  // one line of the file as the database takes it
  function rowOf(r, cols, n) { const g = f => cols[f] == null || cols[f] < 0 ? '' : String(r[cols[f]] || '').replace(/\s+/g, ' ').trim(), sub = g('suburb');
    let ad = g('address'); if (!ad && g('street')) ad = [[g('unit') && g('number') ? g('unit').replace(/^(unit|flat|apt)\.?\s*/i, '') + '/' + g('number') : g('unit') || g('number'), g('street')].filter(Boolean).join(' ')].join('');
    if (ad && sub && !ad.toLowerCase().includes(sub.toLowerCase())) ad = ad.replace(/,\s*$/, '') + ', ' + sub;
    const o = { n, id: g('id'), status: g('status'), address: ad, name: g('name').replace(/^(\p{L}[\p{L}'’-]*(?: \p{L}[\p{L}'’-]*)?), ?(\p{L}[\p{L}'’ -]*)$/u, '$2 $1') || [g('first'), g('last')].filter(Boolean).join(' '), email: (g('email').split(/[;,\s]+/).find(x => x.includes('@')) || ''), phone: g('phone').split(/[;,/]| or /i)[0].trim(), dnc: /^(y|yes|true|1|x|do ?not ?contact|dnc|opted ?out)$/i.test(g('dnc')), client_id: g('client_id'), appraisal_on: dayIn(g('appraisal_on')) };
    const max = { id: 200, status: 100, address: 300, name: 200, email: 200, phone: 40, client_id: 200 }; Object.keys(o).forEach(k => { if (max[k]) o[k] = o[k].slice(0, max[k]); if (o[k] === '' || o[k] === false) delete o[k]; }); return o; }
  // each status word once, with how many, and what it is likely to mean: what he chose last time, else plain English, else he must say
  const guess = w => { const s = String(w || '').toLowerCase(); return never(s) ? 'never' : /\b(prospect|lead|potential|nurture)/.test(s) ? 'lead' : /apprais|valuation/.test(s) ? 'appr' : /coming (soon|to market)|pre[ -]?(market|list|launch)/.test(s) ? 'list' : /withdrawn|archived|lost|expired|cancelled|deleted|current|active|listed/.test(s) ? 'out' : ''; };
  function words(rows, before) { const m = new Map(); rows.forEach(r => { const w = r.status || '', k = w.toLowerCase(); if (!m.has(k)) m.set(k, { key: k, word: w, n: 0, stage: never(w) ? 'never' : before && k in before ? before[k] : guess(w) }); m.get(k).n++; }); return [...m.values()].sort((a, b) => b.n - a.n || (a.key < b.key ? -1 : 1)); }

  window.PIPE = { KINDS, KIND_TAG, rank, parts, streetOf, suburbKey, cleanSub, roughWhen, metres, near, spotKey, saidMetres, roughMetres, homes, suburbs, tileSetting, never, csv, FIELDS, columns, rowOf, dayIn, words, guess };
})();
