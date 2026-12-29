// Share to Portal (Tim, 30 December 2026, "Build now"): the rules of what comes in from the phone's Share button, with no page in them.
// A listing's link goes on a lead with Tim's own words; photos go to a home or a person. An ad's wording, photos and contact details never come
// across: what the phone hands over beside the link is looked at once, on the phone, for a street address, and then let go of.
// The database keeps a lead's notes as one line, so each share is one dated piece of it, which reads plainly there and is laid out by read():
//   • 30 December 2026, with the link (asking $649,000): Tidy, new roof by the look of it.
// Tested in sharein-core.test.js.
(function (root) {
  'use strict';
  const NZ = { timeZone: 'Pacific/Auckland' }, FIRST = 'with the link', OTHER = 'with a new link', AGAIN = 'the same link again', BEFORE = 'The link before: ';
  const day = t => new Date(t).toLocaleDateString('en-NZ', Object.assign({ day: 'numeric', month: 'long', year: 'numeric' }, NZ));
  const url = s => { try { const u = new URL(s); return /^https?:$/.test(u.protocol) && u.hostname.includes('.') && !u.username && !u.password ? u : null; } catch (_) { return null; } };
  // a sentence's own full stop or bracket after a web address isn't part of it; one the address opened itself is
  const trim = m => { let s = m; for (;;) { const t = s.replace(/[.,;:!?'\u2019\u201d\]]+$/, ''), u = t.endsWith(')') && (t.match(/\(/g) || []).length < (t.match(/\)/g) || []).length ? t.slice(0, -1) : t; if (u === s) return s; s = u; } };
  // the first web address in what came across. A phone puts it in the words as often as in the box meant for it
  function linkIn(...parts) {
    for (const p of parts) for (const m of String(p || '').match(/https?:\/\/[^\s<>"]+/gi) || []) { const s = trim(m); if (s.length <= 1000 && url(s)) return s; }
    return '';
  }
  // one listing, however its address is dressed: its number on a site known here, else the whole address without the names (these exactly) that only
  // say how he got there. Two that can't be told to be one are two: then nothing of either is lost
  const TRACK = /^(utm_\w+|fbclid|gclid|gclsrc|dclid|gbraid|wbraid|gad_source|gad_campaignid|msclkid|mc_cid|mc_eid|igsh|igshid|mibextid|ref_src|ref_url|_ga|_gl|rf)$/i;
  function keyOf(link) {
    const u = url(String(link || '').trim()); if (!u) return ''; const h = u.hostname.toLowerCase().replace(/^(www|m|touch)\./, '');
    const tm = /(^|\.)trademe\.(co\.nz|nz)$/.test(h) && (/(?:\/listing\/|listing-|[?&]id=)(\d{6,})/i.exec(u.href) || [])[1]; if (tm) return 'trademe:' + tm;
    const re = h === 'realestate.co.nz' && (/^\/(\d{6,})(?:\/|$)/.exec(u.pathname) || [])[1]; if (re) return 'realestate:' + re;
    const q = [...u.searchParams].filter(([k]) => !TRACK.test(k)).map(([k, v]) => k + '=' + v).sort().join('&');
    return h + u.pathname.replace(/\/+$/, '') + (q ? '?' + q : '') + (/^#!?\//.test(u.hash) ? u.hash.replace(/\/+$/, '') : '');
  }
  // photos of his own sometimes come with a link to the album they are in. Any other link with a picture is taken as an ad, and its picture stays with it
  const ALBUM = /(^|\.)(photos\.google\.com|photos\.app\.goo\.gl|icloud\.com|onedrive\.live\.com|1drv\.ms|dropbox\.com)$/;
  const isAd = link => { const u = url(link); return !!u && !ALBUM.test(u.hostname.toLowerCase()); };
  // street addresses in the words or the link, with the suburb when it is given straight after ("14 sample street|kenmure"), only for finding a lead he
  // already has. Nothing else is kept. A flat in a link is 2-14-sample-street: read as 2/14, never as 14
  const TYPE = 'street|st|road|rd|avenue|ave|crescent|cres|place|pl|terrace|tce|drive|dr|lane|ln|highway|court|ct|parade|pde|square|close|esplanade|way|grove|rise|view|heights|quay|mews|track|loop|row|hill|bank';
  function streets(...parts) {
    const out = [], add = (t, near) => { const re = new RegExp(`(?:^|[^a-z0-9/-])(\\d{1,4}[a-z]?(?:[/-]\\d{1,4}[a-z]?)?)\\s+((?:[a-z]+\\s+){1,3}?(?:${TYPE}))(?![a-z])(?:${near}([a-z]+(?: [a-z]+){0,2}))?`, 'g'); let m;
      while ((m = re.exec(t)) && out.length < 6) { const a = m[1] + ' ' + m[2].replace(/\s+/g, ' ') + '|' + plainSub(m[3]); if (!out.some(x => x.startsWith(a.split('|')[0] + '|') && (x === a || a.endsWith('|')))) out.push(a); } };
    parts.forEach(p => { const t = String(p || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/['\u2019]/g, ''), flat = x => x.replace(/\b(?:unit|flat|apartment|apt)[\s-]+(\d{1,4}[a-z]?)[\s,-]+(?=\d)/g, '$1/');
      (t.match(/https?:\/\/\S+/g) || []).forEach(m => { const u = url(m); if (u) decode(u.pathname).split('/').forEach(x => add(flat(x).replace(/(^|-)(\d{1,4}[a-z]?)-(\d{1,4}[a-z]?)-(?=[a-z])/, '$1$2/$3-').replace(/[-_+\s]+/g, ' '), '\\s+')); });
      add(flat(t.replace(/https?:\/\/\S+/g, ' . ')), '\\s*,\\s*'); });
    return out;
  }
  // the addresses that came across and a lead's: 'same', 'maybe' (offered, never chosen for him) or ''. The same is the number, the street and the suburb,
  // with nothing else that came across saying otherwise (another address, another suburb, or the one a Trade Me link names).
  // match: the portal's own address match, on number and street
  function sameHome(list, link, address, suburb, match) {
    const sub = plainSub(suburb), named = suburbIn(link), at = (list || []).map(x => { const [a, near] = String(x).split('|'); return !match(a, address) ? '' : near && sub && (near + ' ').startsWith(sub + ' ') ? 'same' : near ? 'other' : 'maybe'; });
    return !at.some(Boolean) ? '' : at.includes('same') && !at.includes('') && !at.includes('other') && (!named || named === sub) ? 'same' : 'maybe';
  }
  const decode = s => { try { return decodeURIComponent(s); } catch (_) { return s; } };
  // the suburb a Trade Me link names (its app hands over no street address): "saint clair"
  const plainSub = t => String(t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim().replace(/^st /, 'saint ');
  const suburbIn = link => { const u = url(link), m = u && /^trademe:/.test(keyOf(link)) && /\/property\/.*\/([a-z][a-z0-9-]*)\/([a-z][a-z0-9-]*)\/listing\//i.exec(u.pathname); return m && !/^(sale|rent|otago)$/i.test(m[1]) ? plainSub(m[2]) : ''; };
  // what came across is a link, photos, or nothing the portal can keep. The photos of an ad stay with the ad
  function kind(rec, files) {
    const link = linkIn(rec.url, rec.text, rec.title), n = (files || []).filter(f => /^image\//i.test(f.type || '') || /\.(jpe?g|png|webp|heic|heif)$/i.test(f.name || '')).length;
    return link && (!n || isAd(link)) ? { is: 'link', link, left: n } : n ? { is: 'photos', n } : { is: 'none' };
  }
  // his words as one line: a new line he typed starts a new sentence
  const line = (t, max) => { const x = String(t || '').replace(/\u2022/g, '-').split(/[\r\n]+/).map(s => s.replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/ {2,}/g, ' ').trim()).filter(Boolean).reduce((a, s) => !a ? s : a + (/[.!?,:;]$/.test(a) ? ' ' : '. ') + s, ''); return max ? x.slice(0, max).trim() : x; };
  const price = t => line(t, 100).replace(/[()]/g, ' ').replace(/ {2,}/g, ' ').replace(/^asking\s+/i, '').trim();
  const ENTRY = new RegExp(`(?:^|\\s)\u2022\\s+(?=\\d{1,2} [A-Z][a-z]+ \\d{4}, (?:${FIRST}|${OTHER}|${AGAIN})(?: \\(asking |: |\\s*$|\\s+\u2022))`);
  // the notes as they are shown: his older words, then each share
  function read(notes) {
    const [own, ...rest] = String(notes || '').split(ENTRY);
    return { own: own.trim(), shares: rest.map(t => { const m = new RegExp(`^(\\d{1,2} [A-Z][a-z]+ \\d{4}), (${FIRST}|${OTHER}|${AGAIN})(?: \\(asking ([^()]*)\\))?(?:: ([\\s\\S]*))?$`).exec(t.trim()); return m ? { on: m[1], how: m[2], asking: m[3] || '', words: (m[4] || '').trim() } : { on: '', how: '', asking: '', words: t.trim() }; }) };
  }
  // the shares of one link: each new link starts a group, and the one after it says which link it took the place of
  function groups(row) {
    const G = []; read((row || {}).notes).shares.forEach(s => { if (s.how !== AGAIN || !G.length) G.push({ link: '', list: [], over: s.words.includes(BEFORE) ? s.words.split(BEFORE).pop().trim() : '' }); G[G.length - 1].list.push(s); });
    G.forEach((g, i) => { g.link = i === G.length - 1 ? (row || {}).link || '' : G[i + 1].over; }); return G;
  }
  const sharesOf = (row, link) => { const k = keyOf(link); return groups(row).filter(g => !!k && keyOf(g.link) === k).flatMap(g => g.list); };
  // what is known of a link already on a lead: when it first came, and the last price he noted for it
  function before(row, link) { const L = sharesOf(row, link); return { on: L.length ? L[0].on : '', asking: L.map(s => s.asking).filter(Boolean).pop() || '' }; }
  const holds = (row, link) => { const k = keyOf(link); return !!k && [row.link].concat(String(row.notes || '').match(/https?:\/\/\S+/g) || []).some(x => x && keyOf(x) === k); };
  // one share onto a lead as the database has it now: { p, was } for agent_lead_keep, or { done } when it is there already (its answer was lost).
  // The new words go under everything he has; nothing of his is changed. A different link takes the old one's place, and the old one stays in the words
  function add(row, s) {
    const had = String(row.link || '').trim(), same = !!had && keyOf(had) === keyOf(s.link), on = day(s.at), asking = price(s.asking), words = line(s.words, 8000), own = w => w.split(BEFORE)[0].trim().replace(/\.$/, '');
    if ((same || asking || words) && sharesOf(row, s.link).some(e => e.on === on && e.asking === asking && own(e.words) === own(words))) return { done: true };
    const old = had && !same ? BEFORE + had : '', body = [words, old].filter(Boolean).join(words && !/[.!?]$/.test(words) ? '. ' : ' ');
    const text = `\u2022 ${on}, ${same ? AGAIN : had ? OTHER : FIRST}${asking ? ` (asking ${asking})` : ''}${body ? ': ' + body : ''}`, notes = String(row.notes || '');
    const p = { notes: (notes.trim() ? notes.trimEnd() + ' ' : '') + text }, was = { notes }; if (!same) { p.link = s.link; was.link = had; }
    return { p, was };
  }
  root.SHAREIN = { linkIn, keyOf, isAd, streets, suburbIn, plainSub, sameHome, trim, kind, line, price, read, before, holds, add, day };
  if (typeof module === 'object' && module.exports) module.exports = root.SHAREIN;
})(typeof window === 'object' ? window : globalThis);
