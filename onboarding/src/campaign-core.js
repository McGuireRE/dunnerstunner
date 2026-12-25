/* Your campaign (job 2c, CAMPAIGN-PAGE-PLAN.md): the parts that need no page and no database (window.CPN). The page holds nothing of its
   own: the dates, steps and method are the timeline's, the buyers are buyer development's, the package has the agreement's own shape.

     CPN.PARTS                  the four pickers, in order: [{ key, name, stage }], the stage whose length a part's template sets
     CPN.templates(L, part)     that part's templates on Tim's list (not archived), in his order; label(g) with its length
     CPN.on(T, L, part)         the template of that part now on the home, or null
     CPN.lengths(T, L)          the stage lengths to plan back with: the home's whole template, then each part's own
     CPN.theirDates(rows)       the dates they gave, newest first, each once with whose it is: rows [{ who, with, value, at }] of pri_date answers;
                                gives [{ date, who, together }]
     CPN.gate(o)                is it time for the buyers step: { ok, why }; o { start, today, stage, ready, begun }
     CPN.weeks(v, shots)        the programme from the seller's own view (campaign_seller_view), by week
     CPN.about(title, words)    a comment on one line, as the timeline keeps it
     CPN.calLinks(fn, key, name)  the calendar link (section 5): { link, apple, google, outlook }, each opening that calendar's own "add this
                                calendar"; null for anything that isn't a key */
(function () {
  'use strict';
  const PARTS = [{ key: 'prep', name: 'Preparation', stage: 4 }, { key: 'photos', name: 'Photos and media', stage: 0 }, { key: 'market', name: 'On the market', stage: 5 }, { key: 'settle', name: 'Offers and settlement', stage: 8 }];
  const ISO = /^\d{4}-\d{2}-\d{2}$/, ms = s => Date.parse(s + 'T00:00:00Z'), add = (s, n) => new Date(ms(s) + n * 864e5).toISOString().slice(0, 10), diff = (a, b) => Math.round((ms(b) - ms(a)) / 864e5);
  const templates = (L, part) => (L || []).filter(g => g.kind === 'segment' && g.part === part && !g.archived_at).sort((a, b) => (+a.position || 0) - (+b.position || 0));
  const span = d => d % 7 ? d + ' days' : d / 7 + (d === 7 ? ' week' : ' weeks');
  // its length in the list, unless the name already says how long
  function label(g) { const p = PARTS.find(x => x.key === g.part), d = p && p.stage ? +((g.lengths || {})[p.stage]) : 0; return d > 0 && !/\d/.test(g.name) ? g.name + ' (' + span(d) + ')' : g.name; }
  const on = (T, L, part) => ((T.timeline || {}).segments || []).map(k => (L || []).find(g => g.key === k)).find(g => g && g.part === part) || null;
  function lengths(T, L) {
    const w = (L || []).find(g => g.key === (T.timeline || {}).template_key), o = Object.assign({}, (w && w.lengths) || {});
    PARTS.forEach(p => { const g = p.stage && on(T, L, p.key), d = g && +((g.lengths || {})[p.stage]); if (d > 0) o[p.stage] = d; }); return o;
  }
  const theirDates = rows => (rows || []).filter(r => r && r.value && ISO.test(String(r.value.date || ''))).sort((a, b) => a.at < b.at ? 1 : -1).filter((r, i, L) => L.findIndex(x => x.value.date === r.value.date && x.who === r.who) === i)
    .reduce((o, r) => { const x = o.find(y => y.date === r.value.date); if (!x) o.push({ date: r.value.date, who: r.who || '', together: !!(r.with || []).length }); else if (r.who && !x.together && !(r.with || []).length) x.who += ' and ' + r.who; return o; }, []);
  // within a month of the start, or they said they're ready now, or it has already begun
  function gate(o) {
    if (o.begun) return { ok: true, why: 'begun' }; if (o.ready) return { ok: true, why: 'ready' }; if (+o.stage >= 4) return { ok: true, why: 'started' };
    if (!ISO.test(String(o.start || ''))) return { ok: false, why: 'no start' };
    return diff(o.today, o.start) <= 31 ? { ok: true, why: 'soon' } : { ok: false, why: 'later' };
  }
  const monday = s => add(s, -((new Date(ms(s)).getUTCDay() + 6) % 7));
  const isPhotos = t => /photo/i.test(String(t || '')) && !/ready for you|before the photo/i.test(String(t || ''));
  // [{ week: Monday's date or null (no date yet), items: [{ stage, title, on_date, at_time, done, shots }] }], in order; then what has no date
  function weeks(v, shots) {
    const all = []; (v.stages || []).forEach(s => (s.steps || []).forEach(x => all.push({ stage: +s.stage, title: x.title, on_date: x.on_date || null, at_time: x.at_time || '', done: !!x.done })));
    const list = (shots || []).filter(Boolean), at = list.length ? all.find(x => x.stage <= 5 && isPhotos(x.title)) : null; if (at) at.shots = list;
    const by = {}; all.filter(x => x.on_date).forEach(x => { (by[monday(x.on_date)] ||= []).push(x); });
    const out = Object.keys(by).sort().map(w => ({ week: w, items: by[w].sort((a, b) => a.on_date < b.on_date ? -1 : a.on_date > b.on_date ? 1 : 0) }));
    const none = all.filter(x => !x.on_date); if (none.length) out.push({ week: null, items: none });
    return { weeks: out, shots: at ? [] : list };
  }
  const about = (title, words) => ('About "' + String(title || '').replace(/\s+/g, ' ').trim().slice(0, 120) + '": ' + String(words || '').trim()).slice(0, 1000);
  function calLinks(fn, key, name) {
    if (!/^[A-Za-z0-9_-]{43}$/.test(String(key || ''))) return null; const link = fn + '/' + key + '.ics', apple = link.replace(/^https:/, 'webcal:'), E = encodeURIComponent;
    return { link, apple, google: 'https://calendar.google.com/calendar/r?cid=' + E(apple), outlook: 'https://outlook.live.com/calendar/0/addfromweb?url=' + E(link) + '&name=' + E(name || 'Your campaign') };
  }
  window.CPN = { calLinks, PARTS, templates, label, on, lengths, theirDates, gate, weeks, monday, about, span };
})();
