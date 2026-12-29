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
  // the first web address in what came across. A phone puts it in the words as often as in the box meant for it
  function linkIn(...parts) {
    for (const p of parts) for (const m of String(p || '').match(/https?:\/\/[^\s<>"]+/gi) || []) { const s = m.replace(/[)\].,;:!?'\u2019\u201d]+$/, ''); if (s.length <= 1000 && url(s)) return s; }
    return '';
  }
  // one listing, however its address is dressed: the numbers for a Trade Me ad, else the page without what only says how he got there
  function keyOf(link) {
    const u = url(String(link || '').trim()); if (!u) return ''; const h = u.hostname.toLowerCase().replace(/^(www|m|touch)\./, '');
    const tm = /(^|\.)trademe\.(co\.nz|nz)$/.test(h) && (/(?:\/listing\/|listing-|[?&]id=)(\d{6,})/i.exec(u.href) || [])[1]; if (tm) return 'trademe:' + tm;
    const q = [...u.searchParams].filter(([k]) => !/^(utm_|fb|gclid|gad_|mc_|ref|rf$|share|source$|src$|si$|mibextid|igsh)/i.test(k)).map(([k, v]) => k + '=' + v).sort().join('&');
    return h + u.pathname.replace(/\/+$/, '') + (q ? '?' + q : '');
  }
  const LISTS = /(^|\.)(trademe\.(co\.nz|nz)|realestate\.co\.nz|oneroof\.co\.nz|homes\.co\.nz|hougarden\.com|facebook\.com|fb\.me)$/;
  const isAd = link => { const u = url(link); return !!u && LISTS.test(u.hostname.toLowerCase()); };
  // street addresses in the words or the link, as plain text ("14 sample street"), for finding a lead he already has. Nothing else is kept
  const TYPE = 'street|st|road|rd|avenue|ave|crescent|cres|place|pl|terrace|tce|drive|dr|lane|ln|highway|court|ct|parade|pde|square|close|esplanade|way|grove|rise|view|heights|quay|mews|track|loop|row|hill|bank';
  function streets(...parts) {
    const out = [], plain = t => String(t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/['\u2019]/g, '');
    parts.forEach(p => { const t = plain(p), words = t.replace(/https?:\/\/\S+/g, m => { const u = url(m); return u ? ' . ' + decode(u.pathname).replace(/\//g, ' . ').replace(/[-_+]+/g, ' ') + ' . ' : ' '; });
      const re = new RegExp(`(?:^|[^a-z0-9/])(\\d{1,4}[a-z]?(?:/\\d{1,4}[a-z]?)?)\\s+((?:[a-z]+\\s+){1,3}?(?:${TYPE}))(?![a-z])`, 'g'); let m;
      while ((m = re.exec(words))) { const a = m[1] + ' ' + m[2].replace(/\s+/g, ' '); if (!out.includes(a)) out.push(a); if (out.length > 5) return; } });
    return out;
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
  // what is known of a link already on a lead: when it first came, and the last price he noted since
  function before(row) {
    const S = read((row || {}).notes).shares, at = S.map(s => s.how !== AGAIN).lastIndexOf(true), from = S.slice(Math.max(at, 0));
    return { on: at >= 0 ? S[at].on : from.length ? from[0].on : '', asking: from.map(s => s.asking).filter(Boolean).pop() || '', seen: from.length > 1 ? from[from.length - 1].on : '' };
  }
  const holds = (row, link) => { const k = keyOf(link); return !!k && [row.link].concat(String(row.notes || '').match(/https?:\/\/\S+/g) || []).some(x => x && keyOf(x) === k); };
  // one share onto a lead as the database has it now: { p, was } for agent_lead_keep, or { done } when it is there already (its answer was lost).
  // The new words go under everything he has; nothing of his is changed. A different link takes the old one's place, and the old one stays in the words
  function add(row, s) {
    const had = String(row.link || '').trim(), same = !!had && keyOf(had) === keyOf(s.link), on = day(s.at), asking = price(s.asking), words = line(s.words, 4000), own = w => w.split(BEFORE)[0].trim().replace(/\.$/, '');
    if (same && read(row.notes).shares.some(e => e.on === on && e.asking === asking && own(e.words) === own(words))) return { done: true };
    const old = had && !same ? BEFORE + had : '', body = [words, old].filter(Boolean).join(words && !/[.!?]$/.test(words) ? '. ' : ' ');
    const text = `\u2022 ${on}, ${same ? AGAIN : had ? OTHER : FIRST}${asking ? ` (asking ${asking})` : ''}${body ? ': ' + body : ''}`, notes = String(row.notes || '');
    const p = { notes: (notes.trim() ? notes.trimEnd() + ' ' : '') + text }, was = { notes }; if (!same) { p.link = s.link; was.link = had; }
    return { p, was };
  }
  root.SHAREIN = { linkIn, keyOf, isAd, streets, suburbIn, plainSub, kind, line, price, read, before, holds, add, day };
  if (typeof module === 'object' && module.exports) module.exports = root.SHAREIN;
})(typeof window === 'object' ? window : globalThis);
