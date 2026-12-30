// The links to the dunnerstunner report (Tim, 31 December 2026: "one new page" with every version and every suburb, "with all the QR codes too"): the rules only, no page.
// One public report, many ways in: ?from=<tag> says where somebody came from (REPORT-WAYS-IN-PLAN.md), #<suburb> opens it at a suburb.
//   RLINKS.GROUPS            the four sections: { key, name, note, qr, links: [[name, tag], ...] }
//   RLINKS.url(tag, slug)    the address; no slug: all of Dunedin
//   RLINKS.entries(open)     the suburbs from the public report's own door: { name, slug, subs, n }, an area that opens as one being one entry
//   RLINKS.at(E, slug)       the entry a slug means, as the report reads it: its own, a suburb inside an area, or "st-" for "saint-"
//   RLINKS.find(E, words)    the search
// The slugs, the areas and the search words must match the public report's (sale-texts-form.js): report-links.test.js holds the two together.
(function (root) {
  'use strict';
  const BASE = 'https://portal.dunnerstunner.co.nz/sales-report/', ALL = 'dunedin';
  const FORM = 'Asks for a name and email first.';
  const GROUPS = [
    { key: 'email', name: 'By email', note: 'Opens with no form. Only for your own emails.', links: [['Email you write yourself', 'email'], ['Email signature', 'email-signature'], ['Email newsletter', 'email-newsletter'], ['ActivePipe campaigns', 'activepipe']] },
    { key: 'text', name: 'By text', note: FORM, links: [['Text message', 'text'], ['WhatsApp', 'whatsapp']] },
    { key: 'online', name: 'Online', note: FORM, links: [['Facebook page or profile', 'facebook'], ['Facebook groups', 'facebook-group'], ['Facebook ads', 'facebook-ad'], ['Messenger', 'messenger'], ['Instagram', 'instagram'], ['LinkedIn', 'linkedin'], ['TikTok', 'tiktok'], ['YouTube', 'youtube'], ['Neighbourly', 'neighbourly'], ['Google Business Profile', 'google'], ['Your own website', 'website']] },
    { key: 'print', name: 'In print, with QR codes', note: FORM + ' Tap a code to make it big.', qr: true, links: [['Print, general', 'print'], ['Golden Letters', 'print-letter'], ['Flyers', 'print-flyer'], ['Printed newsletter', 'print-newsletter'], ['Business card', 'print-card'], ['Signs', 'print-sign'], ['Open homes', 'print-openhome']] },
  ];
  const slug = s => String(s).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  const plain = s => String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const url = (tag, sl) => `${BASE}?from=${tag}${sl && sl !== ALL ? '#' + sl : ''}`;
  const print = tag => (GROUPS[3].links.find(l => l[1] === tag) || [])[0] || '';
  function entries(j) {
    const n = (j && j.suburbs) || {}, names = Object.keys(n).filter(k => +n[k] > 0), has = new Set(names);
    const groups = ((j && j.groups) || []).filter(g => g && g.name && Array.isArray(g.suburbs) && g.suburbs.length), inside = new Set(groups.flatMap(g => g.suburbs));
    const one = (name, subs) => ({ name, slug: slug(name), subs, n: subs.reduce((a, s) => a + (+n[s] || 0), 0) });
    return groups.filter(g => g.suburbs.some(s => has.has(s))).map(g => one(g.name, g.suburbs)).concat(names.filter(x => !inside.has(x)).map(x => one(x, [x]))).sort((a, b) => a.name.localeCompare(b.name));
  }
  const at = (E, s) => { s = String(s || '').replace(/^st-/, 'saint-'); return E.find(e => e.slug === s) || E.find(e => e.subs.some(x => slug(x) === s)) || null; };
  const words = e => plain(e.name + ' ' + e.subs.join(' ') + (e.name.startsWith('Saint ') ? ' st ' + e.name.slice(6) : ''));
  const find = (E, q) => { const w = plain(q).trim().replace(/\s+/g, ' ').replace(/^st\. ?/, 'st ').trim(); return w ? E.filter(e => words(e).includes(w)) : E; };
  const sales = n => n + (n === 1 ? ' sale' : ' sales');
  const andList = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
  const file = (name, tag) => `qr-${slug(name)}-${slug(print(tag) || tag)}.png`;
  const RLINKS = { BASE, ALL, GROUPS, slug, url, print, entries, at, find, sales, andList, file };
  if (typeof module !== 'undefined' && module.exports) module.exports = RLINKS; else root.RLINKS = RLINKS;
})(typeof window !== 'undefined' ? window : globalThis);
