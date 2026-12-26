// The pipeline on a map, by suburb and nearby, and LockedOn's file (107; onboarding/PIPELINE-PLAN.md, part A2). Rules only: no page, no
// database, no storage. Pages: pipeline-ui.js. The kinds, the never-a-lead words and the import's fields are the database's own
// (migrations/107_pipeline_map.sql).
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
  // what Buyer-safe may say of where a home is. What he typed can hold anything ("14 Example Road, Ana Sample"), so a word of it is only said
  // when something else knows it: the address the finder matched, or a street or suburb the portal already holds (k: { street: true when this
  // home's street is known, suburbs: the known ones, as suburbKey writes them }). Anything else is ''
  function safeParts(typed, matched, k) { const t = parts(typed), m = parts(matched), all = ' ' + suburbKey(matched) + ' ', inIt = s => !!s && all.includes(' ' + suburbKey(s) + ' ');
    return { street: m.street || (t.street && k && k.street ? t.street : ''), suburb: m.suburb || (t.suburb && (inIt(t.suburb) || (k && k.suburbs && k.suburbs.has(suburbKey(t.suburb)))) ? t.suburb : '') }; }
  // the timing, in words chosen here: nothing he typed is ever repeated, only a season, a month, a holiday or a year found in it
  const SEASON = '(spring|summer|autumn|winter|january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec)';
  const MONTH = { jan: 'January', feb: 'February', mar: 'March', apr: 'April', jun: 'June', jul: 'July', aug: 'August', sept: 'September', sep: 'September', oct: 'October', nov: 'November', dec: 'December' };
  const DAYS = new RegExp('^(?:[^a-z0-9]|\\b(?:early|mid|late|or|and|to|maybe|probably|perhaps|sometime|around|20\\d\\d|' + SEASON.slice(1, -1) + ')\\b)+$');
  const NAMES = ['spring', 'summer', 'autumn', 'winter', 'march', 'mar', 'april', 'may', 'june', 'jun', 'july', 'august', 'jan', 'dec'];
  // a time he says it is not: "not in April", "never before Easter", "won't sell until June", "October is no good". What comes after a stop, a "but" or a
  // "maybe" is a new thought ("not now, maybe April"). denied: the words before a time deny it. ruledOut: the words after it do
  const NO = '\\b(?:not|no|never|cannot|without|except|avoid|avoiding|(?:won|don|can|isn|doesn|didn|wouldn|couldn|shouldn|aren|wasn|hasn|haven|ain)[\'\u2019]?t)\\b';
  const denied = was => new RegExp(NO).test(was.split(/[,.;:!?()\n\u2013\u2014]|\s-\s|\b(?:but|maybe|perhaps|probably|then|rather|instead|more like)\b/).pop());
  const ruledOut = on => new RegExp('^\\s+(?:(?:is|was|will|would|be|just|definitely|really)\\s+)*' + NO + '(?!\\s+(?:before|later|earlier|until|till|' + SEASON.slice(1, -1) + ')\\b)').test(on);
  function roughWhen(typed, target, today) {
    if (/^\d{4}-\d{2}-\d{2}$/.test(target || '') && target >= (today || '')) { const w = window.TLC ? window.TLC.around(target) : ''; if (w) return cap(w) + (target.slice(0, 4) !== String(today || '').slice(0, 4) ? ' ' + target.slice(0, 4) : ''); }
    const t = String(typed || '').toLowerCase(), only = DAYS.test(t), year = w => [...t.matchAll(new RegExp('\\b' + w + ' year\\b', 'g'))].some(x => !denied(t.slice(0, x.index)) && !ruledOut(t.slice(x.index + x[0].length))), nextYear = year('next'); let m;   // only: nothing typed but months, seasons and the like
    // a month or season that is also a name or a word (April, June, Summer, "they may") only counts when it reads as a time: by itself, or with a
    // year, or after in, by, before, around, early, late, maybe and the like, and not when more of a name or what they want follows, in capitals
    // or not ("Maybe April Sample", "maybe april sample", "in April's view"): after it comes the end, a stop, or a word that goes on about time
    const re = new RegExp('(?:\\b(early|mid|late)[\\s-]+)?\\b' + SEASON + '\\b(?:\\s+(20\\d\\d))?', 'g');
    while ((m = re.exec(t))) { const end = m.index + m[0].length, on = t.slice(end), was = t.slice(0, m.index), no = denied(was), from = /\b(before|until|till|(?:earlier|sooner) than)\s+$/.test(was);
      if ((no && !from) || ruledOut(on)) continue;
      if (NAMES.includes(m[2]) && !only && !m[3] && !/^\s+next year\b/.test(on) && ((!m[1] && !/\b(in|by|before|after|until|till|around|towards?|during|over|maybe|next|this|(end|start|beginning|middle) of|(earlier|sooner) than)\s+$/.test(was)) || /\blook(s|ed|ing)? after\s+$/.test(was)
        || /^['\u2019]|^\s+[A-Z][a-z]/.test(String(typed).slice(end)) || /^\s+(wants?|says?|said|is|has|will|would|thinks?|needs?|hopes?|rang|called|asked)\b/.test(on)
        || (!m[1] && /^\s+[a-z]/.test(on) && !new RegExp('^\\s+(?:once|when|after|before|until|unless|if|while|because|depending|then|maybe|probably|perhaps|hopefully|sometime|latest|onwards?|this year|next|sale|for|at the|we|they|she|he|i|their|her|his|or (?:early |mid |late )?' + SEASON + ')\\b').test(on)))) continue;
      const w = MONTH[m[2]] || m[2][0].toUpperCase() + m[2].slice(1), yr = m[3] || (nextYear ? 'next year' : ''), s = ['spring', 'summer', 'autumn', 'winter'].includes(m[2]) ? w.toLowerCase() : w;
      // before, after and not until change what it means; until by itself is roughly then
      const b = /\b(before|after)\s+$/.exec(was), pre = no ? 'not before ' : b ? b[1] + ' ' : '';
      return cap(pre + (m[1] ? m[1] + ' ' : '') + s) + (yr ? (yr === 'next year' ? ', next year' : ' ' + yr) : ''); }
    for (m of t.matchAll(/\b(before|after|by|until|till) (christmas|easter|new year)\b/g)) { const no = denied(t.slice(0, m.index)), day = m[2].split(' ').map(cap).join(' ');
      if (no ? /^(after|by)$/.test(m[1]) : /^(until|till)$/.test(m[1])) continue; return (no ? 'Not before' : cap(m[1])) + ' ' + day; }
    if (nextYear) return 'Next year'; if (year('this')) return 'This year';
    if (/\b(asap|now|ready|straight ?away|immediately)\b/.test(t) && !new RegExp(NO).test(t)) return 'Soon';
    return '';
  }

  // ── places ──
  const R = 6371008.8, rad = d => d * Math.PI / 180;
  const metres = (a, b) => { const p = rad(b.lat - a.lat), q = rad(b.lon - a.lon), h = Math.sin(p / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(q / 2) ** 2; return 2 * R * Math.asin(Math.min(1, Math.sqrt(h))); };
  const spotKey = p => p.lon.toFixed(5) + ',' + p.lat.toFixed(5);
  // the spot Buyer-safe shows: the middle of the 150 m square the home is in. The squares are the same for everyone and every home in one shares
  // its spot, so the spot says which square and nothing more, though how it is worked out is public
  const SQUARE = 150;
  function near(p) { const h = SQUARE / 110574, lat = (Math.floor(p.lat / h) + 0.5) * h, w = SQUARE / (111320 * Math.cos(rad(lat))); return { lon: (Math.floor(p.lon / w) + 0.5) * w, lat }; }
  const saidMetres = m => m < 950 ? Math.max(10, Math.round(m / 10) * 10) + ' m' : (m / 1000).toFixed(1) + ' km';
  const roughMetres = m => 'about ' + (m < 950 ? Math.max(100, Math.round(m / 100) * 100) + ' m' : (Math.round(m / 500) / 2).toFixed(1).replace('.0', '') + ' km');

  // ── one home once, at its furthest stage ──
  // items: { key (the address key), pid, pk, ... }. Gives [{ key, main, all }], the furthest first in each
  function homes(items) { const by = new Map(), pid = new Map(), out = [];
    items.forEach(x => { let h = (x.key && by.get(x.key)) || (x.pid && pid.get(x.pid)); if (!h) out.push(h = { all: [] }); h.all.push(x); if (x.key) by.set(x.key, h); if (x.pid) pid.set(x.pid, h); });
    out.forEach(h => { h.all.sort((a, b) => rank(b.pk) - rank(a.pk) || (a.created_at < b.created_at ? 1 : -1)); h.main = h.all[0]; h.key = (h.all.find(x => x.key) || {}).key || null; });
    return out; }
  // homes by suburb, biggest first: [{ key, name, n, lead, appr, list, buyers }], those with only buyers after, and the unknown last. known: with
  // Buyer-safe on, the only suburbs a buyer's may be counted under
  function suburbs(list, buyers, known) { const m = new Map(), get = s => { const k = suburbKey(s); if (!m.has(k)) m.set(k, { key: k, name: s || '', n: 0, lead: 0, appr: 0, list: 0, who: new Set() }); return m.get(k); };
    list.forEach(h => { const s = get(h.suburb || ''); s.n++; s[h.main.pk]++; });
    buyers.forEach(b => (b.suburbs || []).forEach(s => { const c = cleanSub(s); if (c && (!known || known.has(suburbKey(c)))) get(c).who.add(b.id); }));
    return [...m.values()].map(s => Object.assign(s, { buyers: s.who.size })).sort((a, b) => (a.key ? 0 : 1) - (b.key ? 0 : 1) || b.n - a.n || b.buyers - a.buyers || a.name.localeCompare(b.name, 'en-NZ')); }

  // the background map's setting: only an https address with its three places in it, and the words it must always carry
  function tileSetting(raw) { let t = raw; if (typeof t === 'string') { try { t = JSON.parse(t); } catch (_) { return null; } } if (!t || typeof t !== 'object' || typeof t.url !== 'string') return null;
    if (!/^https:\/\/[^\s"'<>]+$/.test(t.url) || !['{z}', '{x}', '{y}'].every(x => t.url.includes(x)) || !String(t.attribution || '').trim()) return null;
    return { url: t.url, attribution: String(t.attribution).slice(0, 200), attribution_url: /^https:\/\/[^\s"'<>]+$/.test(t.attribution_url || '') ? t.attribution_url : '', max_zoom: Math.min(20, Math.max(10, +t.max_zoom || 18)) }; }

  // ── LockedOn's file ──
  const NEVER = /\b(sold|settled|live|for sale|on the market|under offer|under contract|unconditional|conditional)\b/;
  const never = s => NEVER.test(String(s || '').toLowerCase().replace(/(not yet|not|never|pre)[ -]+(sold|settled|live|on the market|for sale|unconditional)/g, ''));
  // comma, semicolon or tab, quotes, line breaks inside quotes, and the mark some programs put first. open: the line a quotation mark was opened on
  // when it is never closed, or is closed in the middle of something, so the rows after it can't be told apart
  function csv(text) { text = String(text || '').replace(/^\uFEFF/, ''); const first = text.slice(0, 5000).split(/\r?\n/)[0].replace(/"[^"]*"/g, ''), n = c => first.split(c).length, sep = [',', ';', '\t'].sort((a, b) => n(b) - n(a))[0];
    const rows = []; let row = [], v = '', q = false, was = false, line = 1, from = 0, open = 0;   // was: this field was in quotes, and they have closed
    for (let i = 0; i < text.length; i++) { const c = text[i]; if (c === '\r' || (c === '\n' && text[i - 1] !== '\r')) line++;
      if (q) { if (c === '"') { if (text[i + 1] === '"') { v += '"'; i++; } else { q = false; was = true; } } else v += c; continue; }
      if (c === sep || c === '\n' || c === '\r') was = false; else if (was) { if (c.trim() && !open) open = from; }
      if (c === '"' && !v.trim() && !was) { q = true; v = ''; from = line; } else if (c === sep) { row.push(v.trim()); v = ''; }
      else if (c === '\n' || c === '\r') { if (c === '\r' && text[i + 1] === '\n') i++; row.push(v.trim()); v = ''; rows.push(row); row = []; } else v += c; }
    if (v || row.length) { row.push(v.trim()); rows.push(row); } if (q && !open) open = from;
    const full = rows.filter(r => r.some(x => x)); return { head: full[0] || [], rows: full.slice(1), open }; }
  // a file saved as UTF-16 ("Unicode text"): its mark at the front, or the empty bytes plain letters have in it
  const wide = raw => (raw[0] === 0xFF && raw[1] === 0xFE) || (raw[0] === 0xFE && raw[1] === 0xFF) || raw.slice(0, 2000).some(x => x === 0);
  // a heading that is about not contacting someone, whatever it is called
  const NOT = /\b(do ?not|dont) ?(contact|call|e ?mail|mail|text|txt|sms|phone|ring|market|send)|\bdn[ce]\b|\bopt(ed|ing)? ?out|\bunsubscribed?\b|no contact/;
  // the fields used, with the headings each may be under. Nobody has seen a real export, so these are plain guesses, always shown to correct
  const FIELDS = [['address', 'Address', [/^(property |full |display )?address$/, /^property$/, /address/]], ['unit', 'Unit or flat number', [/^(unit|flat)( (no|number))?$/]], ['number', 'Street number', [/^(street|house) (no|number)$/, /^number$/]], ['street', 'Street name', [/^street( name)?$/]], ['suburb', 'Suburb', [/^(property )?suburb$/, /suburb|locality/]],
    ['status', 'Status', [/^(property |listing )?status$/, /status|stage/]], ['name', 'Person\'s name', [/^(vendor|owner|contact|client)s?( name)?$/, /^(full |display )?name$/, /(vendor|owner|contact|client).*name/]], ['first', 'First name', [/^first ?name$|^given name$/, /first ?name/]], ['last', 'Last name', [/^(last ?name|surname|family name)$/, /last ?name|surname/]],
    ['email', 'Email', [/^e ?mail( address)?$/, /e ?mail/]], ['phone', 'Mobile or phone', [/^(mobile|cell)( phone| number)?$/, /mobile|cell/, /^phone( number)?$/, /phone/]], ['dnc', 'Do not contact', [/do ?not ?contact|^dnc$/, NOT]], ['id', 'LockedOn\'s number for the property', [/^property (id|uuid)$/, /(property|listing).*(id|uuid)$/]], ['client_id', 'LockedOn\'s number for the person', [/(client|contact|vendor|owner|person) ?(id|uuid)$/]], ['appraisal_on', 'Appraisal date', [/apprais.*(date|on|appointment)|date.*apprais/]]];
  // whose number a heading says it is: a home's ('id'), a person's ('client_id'), '' when it is a plain "ID", or names both, so only Tim can say,
  // and null when it is no number of LockedOn's. One that says property is never read as a person's
  const idOf = k => { if (!/(^| )(id|uuid)$/.test(k)) return null; const h = /\b(property|properties|listing)\b/.test(k), p = /\b(client|contact|vendor|owner|person)\b/.test(k); return h && p ? '' : h ? 'id' : p ? 'client_id' : /^((lockedon|locked on|record|unique) )?(id|uuid)$/.test(k) ? '' : null; };
  // a heading as plain words: PropertyID, clientId and contactid are "property id", "client id" and "contact id" too
  const WHOSE = '(?:propert(?:y|ies)|listing|client|contact|vendor|owner|person|lockedon|record|unique)';
  const headKey = h => String(h || '').replace(/([a-z0-9])([A-Z])/g, '$1 $2').replace(/([A-Z])([A-Z][a-z]{2})/g, '$1 $2').toLowerCase().replace(/[_\-./]+/g, ' ').replace(/[^a-z0-9 ]+/g, '').replace(/\s+/g, ' ').trim()
    .replace(new RegExp(`(^| )(${WHOSE}+)(id|uuid)$`), (_, a, w, id) => a + w.replace(new RegExp(WHOSE, 'g'), '$& ') + id);
  // the second person a heading is about ("Vendor 2 Phone", "Second Owner", "Partner Mobile", "Do Not Contact Vendor 2"), as '2', '3' and so on, or ''.
  // "Phone 2" is the same person's second phone, unless the file names a second person the same way ("Name 2")
  const PERSON = '(?:vendor|owner|client|contact|person|seller|name|surname)', NTH = { two: '2', second: '2', '2nd': '2', other: '2', co: '2', joint: '2', three: '3', third: '3', '3rd': '3' };
  const personIn = k => { k = k.replace(NOT, ' '); let m = new RegExp(`\\b${PERSON}s? ?([2-9]|two|three)\\b`).exec(k) || /\b(second|2nd|third|3rd|other|co|joint) ?(?:vendor|owner|client|person|seller|contact(?! (?:no|number|phone|e ?mail|mobile)\b))/.exec(k); return m ? NTH[m[1]] || m[1] : /\b(partner|spouse|husband|wife)s?\b/.test(k) ? '2' : ''; };
  const second = head => { const ks = head.map(headKey), two = ks.map(personIn), named = new Set(two.filter((n, i) => n && !/phone|mobile|mail/.test(ks[i].replace(NOT, ' ')) && !NOT.test(ks[i]))); return two.map((n, i) => { const m = n || !named.size ? null : /(?:^|[a-z ])([2-9])$/.exec(ks[i]); return m && named.has(m[1]) ? m[1] : n; }); };
  function columns(head) { const keys = head.map(headKey), two = second(head), used = new Set(), out = {}; for (let pass = 0; pass < 4; pass++) FIELDS.forEach(([f, , res]) => { if (f in out || !res[pass]) return; const i = keys.findIndex((k, j) => !used.has(j) && k && !(two[j] && OWN.includes(f)) && (f === 'dnc' || !NOT.test(k)) && (!['phone', 'email'].includes(f) || ways(k) === f) && (!['id', 'client_id'].includes(f) || idOf(k) === f) && res[pass].test(k)); if (i >= 0) { out[f] = i; used.add(i); } });
    if (!('phone' in out)) { const i = keys.findIndex((k, j) => !used.has(j) && !two[j] && ways(k) === 'phone'); if (i >= 0) out.phone = i; }
    if ('first' in out && 'last' in out && 'name' in out && out.name >= 0 && !/name|vendor|owner/.test(keys[out.name])) delete out.name; return out; }
  // the other columns about not contacting someone: a mark in any of them counts. None when he has said the file has no such column. One about the
  // second person is theirs, and never counts against the first
  const alsoNot = (head, cols) => { if (cols.dnc == null || cols.dnc < 0) return []; const two = second(head); return head.map((h, i) => i).filter(i => i !== cols.dnc && !two[i] && NOT.test(headKey(head[i])) && !FIELDS.some(([f]) => cols[f] === i)); };
  // the fields that are a person's, and so the second person's when a heading says so
  const OWN = ['name', 'first', 'last', 'email', 'phone', 'dnc', 'client_id'];
  // a phone or an email that is nobody's here: the agent's, the lawyer's, a tenant's
  const THEIRS = /\b(agents?|sales ?(person|people)|solicitors?|lawyers?|conveyancers?|tenants?|buyers?|purchasers?|agency|branch|(property )?managers?|refer(rer|red|ral)|staff|accountants?|brokers?|fax|facsimile)\b/;
  // a heading that is a phone number's or an email's, and not only about one ("Phone Type", "Email Opened")
  const ABOUT = /\b(type|notes?|status|consent|dates?|preferred|preference|ext|extension|verified|valid|sent|opened|clicked|bounced?|country|code|subscribed|campaigns?|template|on|at)$/;
  const ways = k => NOT.test(k) || THEIRS.test(k) || ABOUT.test(k) ? '' : /e ?mail/.test(k) ? 'email' : /phone|mobile|landline|\b(mob|cell|tel|ph|after ?hours|whats ?app)\b|\bcontact (no|number)s?\b|^(home|work)( (no|number))?$/.test(k) ? 'phone' : '';
  // every column that is read, from the ones chosen: also (more about not contacting), more (their other phones and emails), two (the second person's,
  // read only for a mark in one of theirs), left (columns not read that may still say how to reach them), and none (every column not read at all)
  function reads(head, cols) { const c = {}; FIELDS.forEach(([f]) => { if (cols[f] != null) c[f] = cols[f]; }); const keys = head.map(headKey), who = second(head), used = new Set(Object.values(c)), free = i => !used.has(i), at = head.map((h, i) => i);
    c.also = alsoNot(head, c); c.also.forEach(i => used.add(i));
    c.more = { email: [], phone: [] }; ['email', 'phone'].forEach(f => { if (c[f] == null) return; c.more[f] = at.filter(i => free(i) && !who[i] && ways(keys[i]) === f); c.more[f].forEach(i => used.add(i)); });
    c.two = [...new Set(who.filter(Boolean))].sort().map(n => { const mine = at.filter(i => free(i) && who[i] === n), dnc = mine.filter(i => NOT.test(keys[i])); if (!dnc.length) return null;
      const g = { dnc, email: [], phone: [] }; mine.forEach(i => { const k = keys[i], w = ways(k); if (NOT.test(k) || THEIRS.test(k)) return; if (w) g[w].push(i); else if (idOf(k) === 'client_id') g.client_id = g.client_id == null ? i : g.client_id; else { const f = ABOUT.test(k) || /\bid$/.test(k) ? '' : /first ?name|given/.test(k) ? 'first' : /last ?name|surname|family/.test(k) ? 'last' : /name|^(second |2nd |other |co |joint )?(vendor|owner|client|contact|person|seller|partner|spouse|husband|wife)s?( ?([2-9]|two|three))?$/.test(k) ? 'name' : ''; if (f && g[f] == null) g[f] = i; else return; } used.add(i); });
      dnc.forEach(i => used.add(i)); return g; }).filter(Boolean);
    c.none = at.filter(i => free(i) && keys[i]); c.left = c.none.filter(i => !who[i] && (ways(keys[i]) || ['', 'client_id'].includes(idOf(keys[i])))); c.head = head; return c; }
  // anything but a plain no is a mark: the database's own rule (lockedon_marked)
  const marked = v => !['', 'no', 'n', 'false', 'f', '0'].includes(String(v == null ? '' : v).toLowerCase().replace(/^[\s.\-\u2013\u2014]+|[\s.\-\u2013\u2014]+$/g, ''));
  const dayIn = v => { v = String(v || '').trim(); let m = /^(\d{4})-(\d{1,2})-(\d{1,2})/.exec(v), y, mo, d; if (m) [, y, mo, d] = m; else if ((m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})/.exec(v))) [, d, mo, y] = m; else return '';   // day first, as in New Zealand
    const s = `${y}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')}`, t = new Date(s + 'T00:00:00Z'); return !isNaN(t) && t.toISOString().slice(0, 10) === s ? s : ''; };
  // the numbers in what a phone column says, each as it is written there. A New Zealand number that Excel took the first nought from gets it back, by its
  // length: a mobile (2x) or a landline (3, 4, 6, 7, 9). "+64 (0)21" and "0064 21" are "+64 21". A date, or a number Excel cut short (2.11E+08), is none
  function phones(v) { return String(v || '').split(/[;,/|&\r\n]| or | and /i).map(x => x.trim().replace(/^(\d{7,})\.0+$/, '$1')).filter(x => !/^\d{4}-\d{1,2}-\d{1,2}\b|\dE\+?\d/i.test(x)).map(x => { let t = ((/(?:\+|\(\+?)?\(?\d[\d\s().\u2010-\u2015-]*\d/.exec(x) || [''])[0]).replace(/\s+/g, ' ').trim(); const d = () => t.replace(/\D/g, '');
      if (/^\(?(00\s?64|\+\s?64[\s).-]*\(?0)/.test(t) || (/^64/.test(t) && (/^64[\s.-]*\(0\)/.test(t) || /^640\d{8,}$/.test(d())))) t = '+64 ' + t.replace(/^\(?(\+|00)?\s?64\)?[\s.-]*(\(0\)|0)?[\s.-]*/, '');
      else if (/^[^0+]/.test(t) && (/^2\d{7,9}$/.test(d()) || /^[34679]\d{7}$/.test(d()))) t = /^\(/.test(t) ? '(0' + t.slice(1) : '0' + t;
      return d().length >= 7 && d().length <= 15 ? t.slice(0, 40) : ''; }).filter(Boolean); }
  const emails = v => String(v || '').split(/[;,\s|]+/).map(x => x.replace(/^mailto:/i, '').replace(/^[<("']+|[>)"'.]+$/g, '')).filter(x => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(x) && x.length <= 200);
  // all of them, over their columns: the first goes on the person, the rest count for a mark
  const every = (r, cs, read, key) => { const seen = new Set(), out = []; cs.filter(i => i != null && i >= 0).forEach(i => read(r[i]).forEach(x => { const k = key(x); if (!seen.has(k)) { seen.add(k); out.push(x); } })); return out; };
  const sameNo = x => x.replace(/[^0-9+]/g, '').replace(/^\+64/, '0'), sameMail = x => x.toLowerCase();
  const fewer = (o, e, h) => { if (e.length) o.email = e[0]; if (h.length) o.phone = h[0]; const m = {}; if (e.length > 1) m.email = e.slice(1, 7); if (h.length > 1) m.phone = h.slice(1, 7); if (m.email || m.phone) o.more = m; };
  const tidy = v => String(v || '').replace(/\s+/g, ' ').trim(), turned = v => tidy(v).replace(/^(\p{L}[\p{L}'’-]*(?: \p{L}[\p{L}'’-]*)?), ?(\p{L}[\p{L}'’ -]*)$/u, '$2 $1');
  const had = (o, r, cols, at) => { if (o.email || o.phone || o.client_id) return; const l = at.filter((i, k) => i != null && i >= 0 && at.indexOf(i) === k && /\d|@/.test(r[i] || '')); if (l.length) o._had = l.map(i => cols.head[i]); };
  // a line of the file as the rows the database takes: its own, and one for a second person it marks and can say something of (_of: the row they are on).
  // What begins with _ is for the page only (sent takes it off). _two: the headings that mark a second person the row says nothing of. _had: the
  // headings that hold something about how to reach a marked person that is not used or could not be read, so a name is not all LockedOn gave
  function rowsOf(r, cols, n) { const o = rowOf(r, cols, n), l = [o], h = i => cols.head[i];
    (cols.two || []).forEach(g => { const at = g.dnc.filter(i => marked(r[i])); if (!at.length) return; const p = { name: (turned(r[g.name]) || [tidy(r[g.first]), tidy(r[g.last])].filter(Boolean).join(' ')).slice(0, 200), dnc: true, _of: o }; if (g.client_id != null && tidy(r[g.client_id])) p.client_id = tidy(r[g.client_id]).slice(0, 200);
      fewer(p, every(r, g.email, emails, sameMail), every(r, g.phone, phones, sameNo)); if (!p.name) delete p.name; had(p, r, cols, g.email.concat(g.phone)); if (p.name || p.email || p.phone || p.client_id) l.push(p); else o._two = (o._two || []).concat(at.map(h)); });
    if (o.dnc) had(o, r, cols, [cols.email, cols.phone].concat(cols.more ? cols.more.email.concat(cols.more.phone) : [], cols.left || []));
    return l; }
  const sent = o => Object.fromEntries(Object.entries(o).filter(([k]) => k[0] !== '_'));
  // one line of the file as the database takes it
  function rowOf(r, cols, n) { const g = f => cols[f] == null || cols[f] < 0 ? '' : tidy(r[cols[f]]), sub = g('suburb');
    let ad = g('address'); if (!ad && g('street')) ad = [[g('unit') && g('number') ? g('unit').replace(/^(unit|flat|apt)\.?\s*/i, '') + '/' + g('number') : g('unit') || g('number'), g('street')].filter(Boolean).join(' ')].join('');
    if (ad && sub && !ad.toLowerCase().includes(sub.toLowerCase())) ad = ad.replace(/,\s*$/, '') + ', ' + sub;
    const o = { n, id: g('id'), status: g('status'), address: ad, name: turned(g('name')) || [g('first'), g('last')].filter(Boolean).join(' '), email: '', phone: '', dnc: [cols.dnc].concat(cols.also || []).some(i => i != null && i >= 0 && marked(r[i])), client_id: g('client_id'), appraisal_on: dayIn(g('appraisal_on')) };
    const m = cols.more || { email: [], phone: [] }; fewer(o, every(r, [cols.email].concat(m.email), emails, sameMail), every(r, [cols.phone].concat(m.phone), phones, sameNo));
    const max = { id: 200, status: 100, address: 300, name: 200, client_id: 200 }; Object.keys(o).forEach(k => { if (max[k]) o[k] = o[k].slice(0, max[k]); if (o[k] === '' || o[k] === false) delete o[k]; }); return o; }
  // the column he has to be asked about, or -1: whose its number is can't be told from its heading. Until he says, it is not used
  const askId = head => head.findIndex(h => idOf(headKey(h)) === '');
  // a home as the database knows one (map_key: sales_addr_fold, then the portal's own reading of an address), so one written two ways is one home
  const fold = a => String(a || '').toLowerCase().replace(/^\s*(flat|unit|apartment|apt)\.?\s*(?=([0-9]+[a-z]?|[a-z])\s*\/)/, '').replace(/^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+/, '$2/')
    .replace(/(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)/g, '').replace(/^(\s*(?:[0-9]+[a-z]?\s*\/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])/, '$1$2');
  const homeAt = a => { const p = window.APPR.addrParts(fold(a)); return p.num && p.street ? { at: p.num + ' ' + p.street, sub: p.suburb || '', key: p.num + ' ' + p.toks } : null; };
  // a number in a column that stands beside two different homes, or '': worth telling him, and never enough to say whose number it is
  function twoHomes(rows, cols, col) { const by = new Map(); if (col == null || col < 0) return '';
    for (const r of rows) { const id = String(r[col] || '').trim(), h = id && homeAt(rowOf(r, cols, 0).address); if (!h) continue; const l = by.get(id) || []; if (l.some(x => x.at !== h.at || (x.sub && h.sub && x.sub !== h.sub))) return id; l.push(h); by.set(id, l); }
    return ''; }
  // each status word once, with how many, and what it is likely to mean: what he chose last time, else plain English, else he must say
  const guess = w => { const s = String(w || '').toLowerCase(); return never(s) ? 'never' : /\b(prospect|lead|potential|nurture)/.test(s) ? 'lead' : /apprais|valuation/.test(s) ? 'appr' : /coming (soon|to market)|pre[ -]?(market|list|launch)/.test(s) ? 'list' : /withdrawn|archived|lost|expired|cancelled|deleted|current|active|listed/.test(s) ? 'out' : ''; };
  function words(rows, before) { const m = new Map(); rows.forEach(r => { const w = r.status || '', k = w.toLowerCase(); if (!m.has(k)) m.set(k, { key: k, word: w, n: 0, stage: never(w) ? 'never' : before && k in before ? before[k] : guess(w) }); m.get(k).n++; }); return [...m.values()].sort((a, b) => b.n - a.n || (a.key < b.key ? -1 : 1)); }

  window.PIPE = { KINDS, KIND_TAG, rank, parts, safeParts, streetOf, suburbKey, cleanSub, roughWhen, metres, near, spotKey, saidMetres, roughMetres, homes, suburbs, tileSetting, never, csv, wide, FIELDS, columns, alsoNot, reads, phones, emails, rowsOf, sent, marked, idOf, headKey, askId, homeAt, twoHomes, rowOf, dayIn, words, guess };
})();
