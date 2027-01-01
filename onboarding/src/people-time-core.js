// Leads, Timeline, one row a person (121; onboarding/LEADS-CHART-PLAN.md): who is on the chart, the step each is at, the groups and the order. Rules only: no
// page, no database, no storage. The steps are worked out each time from what is on record and never saved: they sit inside Capture and Warm, and the nine
// stages (TLC.STAGES) are not touched. The page: people-time.js.
//   PTC.rows(goals, o)      goals: the leads as the page has them, open selling ones. o { today, tracks (agent_lead_tracks' leads), dnc(id), homePk(goal),
//                           nzDay(time) }. Gives { rows, dnc }: a row a person (or a home nobody is on), and the rows left out as do not contact
//   PTC.groups(rows, by, today)   by 'urgency' or 'progress': [[heading, rows]], the empty ones left out. by a day (TILES.dated, 137): one group, in that order
//   PTC.beyond(goal, track, homePk)   its home is at Appraisal or further on, so Property has it
//   PTC.span(rows, today)   the days the chart covers
(function () {
  const C = window.TLC, STEPS = ['', 'New', 'Reaching out', 'In touch', 'Timing given'], SLOW = [28, 42];   // his slow burn: 4 to 6 weeks (21 December 2026)
  const low = (...d) => d.filter(C.ok).sort()[0] || null, high = (...d) => d.filter(C.ok).sort().pop() || null;

  // stage 3 is Appraise. A file, or a home LockedOn or its agreement puts at Appraisal or Coming to market, is there too, whatever its timeline says; unless he has
  // moved the home back to Capture or Warm since it became a file: he decided it is not yet
  function beyond(l, t, homePk) { const s = +t.stage || 0; if (s >= 3) return true; if (s && l.became_file_at && Date.parse(t.stage_at) > Date.parse(l.became_file_at)) return false;
    return !!l.became_file_at || ['appr', 'list'].includes(l.pk) || ['appr', 'list'].includes(homePk); }

  // "Finn and Gita Nowhere" when they share a last name, else each whole name
  function names(list) { const l = list.map(n => String(n || '').trim()).filter(Boolean), last = l.map(n => n.split(/\s+/).pop()), same = l.length > 1 && l.every(n => /\s/.test(n)) && last.every(x => x === last[0]);
    const w = same ? l.map((n, i) => i < l.length - 1 ? n.replace(/\s+\S+$/, '') : n) : l; return w.length > 1 ? w.slice(0, -1).join(', ') + ' and ' + w[w.length - 1] : w[0] || ''; }

  // a time to sell: a target date, words with a time in them, or marked as having a timeframe. since: the earliest day one of those was on record
  function timing(t, today) { const typed = window.PIPE.roughWhen(t.words, '', today), days = [t.target && t.target_on, typed && t.words_on, t.warm_on].filter(C.ok); if (!t.target && !typed && !t.warm_on) return null;
    return { since: low(...days), day: t.target || null, say: window.PIPE.roughWhen(t.words, t.target, today) || (t.target ? C.short(t.target) + (t.target.slice(0, 4) !== today.slice(0, 4) ? ' ' + t.target.slice(0, 4) : '') : '') }; }

  function row(key, p, goals, o) {
    const td = o.today, T = goals.map(l => o.tracks[l.id] || {}), noted = low(...goals.map(l => o.nzDay(l.created_at))) || td, on = d => high(noted, low(d, td));   // never before the day noted, never after today
    const seen = new Set(), touches = T.flatMap(t => t.touches || []).filter(([d, c]) => { const k = d + c; return C.ok(d) && d <= td && !seen.has(k) && seen.add(k); }).map(x => x[0]).sort();
    const first = touches[0], linked = low(...T.map(t => t.connected)), times = T.map(t => timing(t, td)).filter(Boolean), since = low(...times.map(t => t.since));
    // the day each step began, and the furthest reached. A bar runs to the next step that counts, so a step passed on the same day, or after a further one, has none
    const at = [null, noted, first ? on(first) : null, linked ? on(linked) : null, times.length ? on(since || noted) : null]; let step = 1; at.forEach((d, i) => { if (d) step = i; });
    const bars = []; at.forEach((d, i) => { if (!d) return; const to = low(...at.slice(i + 1), td); if (to > d) bars.push({ step: i, from: d, to }); });
    const steps = goals.filter(l => l.step && l.step.due_at).sort((a, b) => a.step.due_at < b.step.due_at ? -1 : a.step.due_at > b.step.due_at ? 1 : 0), goal = steps[0] || goals[0], last = touches[touches.length - 1] || null;
    const next = steps[0] ? { day: o.nzDay(goal.step.due_at), title: goal.step.title } : null, want = times.slice().sort((a, b) => (a.day || '~') < (b.day || '~') ? -1 : 1).find(t => t.say) || null;
    const people = []; goals.forEach(l => window.LTAG.peopleOf(l).forEach(x => { if (!people.some(y => y.contact_id === x.contact_id)) people.push(x); }));
    const from = step === 3 && !next ? last || at[3] : null;
    return { key, cid: p ? p.contact_id : null, name: p ? names(people.filter(x => x.contact_id === p.contact_id || !o.dnc(x.contact_id)).map(x => x.name)) || 'Name not known' : '', people, goals, goal, noted, bars, step, touches, last, next, want, follow: from ? [C.add(from, SLOW[0]), C.add(from, SLOW[1])] : null,
      late: next && next.day < td ? C.diff(next.day, td) : 0 }; }

  function rows(goals, o) { const by = new Map(); let dnc = [];
    goals.forEach(l => { if (!l || l.home || l.kind !== 'seller' || l.status !== 'open' || beyond(l, o.tracks[l.id] || {}, o.homePk(l))) return;
      const p = window.LTAG.peopleOf(l)[0] || null, key = p ? 'p:' + p.contact_id : l.property_id ? 'h:' + l.property_id : 'w:' + l.id; if (!by.has(key)) by.set(key, { p, ls: [] }); by.get(key).ls.push(l); });
    const all = [...by].map(([key, x]) => row(key, x.p, x.ls, o)); dnc = all.filter(r => r.cid && o.dnc(r.cid)); return { rows: all.filter(r => !dnc.includes(r)), dnc }; }

  const quiet = r => r.last || r.noted, cmp = (a, b) => a < b ? -1 : a > b ? 1 : 0;
  function groups(rs, by, today) { if (window.TILES && window.TILES.dated(by)) { const T = window.TILES, k = r => Date.parse(T.dateOf(r.goals, by)) || 0, up = by === 'old' || by === 'updold' ? 1 : -1; return rs.length ? [[T.word(T.LEAD_BY, by), rs.slice().sort((a, b) => up * (k(a) - k(b)))]] : []; }
    const soon = (a, b) => cmp(a.next ? a.next.day : '~', b.next ? b.next.day : '~') || cmp(quiet(a), quiet(b)), week = C.add(today, 6);
    const g = by === 'progress' ? [4, 3, 2, 1].map(k => [STEPS[k], rs.filter(r => r.step === k).sort(soon)])
      : [['Overdue', rs.filter(r => r.next && r.next.day < today).sort(soon)], ['Due this week', rs.filter(r => r.next && r.next.day >= today && r.next.day <= week).sort(soon)], ['No next step', rs.filter(r => !r.next).sort((a, b) => cmp(quiet(a), quiet(b)))], ['Coming up', rs.filter(r => r.next && r.next.day > week).sort(soon)]];
    return g.filter(x => x[1].length); }

  // from the month the first of them was noted, three months back at most (as Property's), to a little past the last thing on it: 14 weeks on at least, three years at most
  function span(rs, today) { let a = today, b = C.add(today, 98); rs.forEach(r => { a = low(a, r.noted, r.next && r.next.day); b = high(b, r.next && C.add(r.next.day, 14), r.want && r.want.day && C.add(r.want.day, 45), r.follow && C.add(r.follow[1], 7)); });
    a = high(a, C.add(today, -92)).slice(0, 8) + '01'; b = low(b, C.add(today, 1095)); return { from: a, to: b, days: C.diff(a, b) }; }

  const ago = (d, today) => { const n = C.diff(d, today); return n <= 0 ? 'today' : n === 1 ? 'yesterday' : n < 14 ? n + ' days ago' : Math.round(n / 7) + ' weeks ago'; };
  const over = n => `Overdue ${n} day${n === 1 ? '' : 's'}`;
  // the line under the name: by urgency the step, by progress what is next
  const line = (r, by, today) => by === 'progress' ? (!r.next ? 'No next step' : r.late ? over(r.late) : `${C.short(r.next.day)}: ${r.next.title}`) : STEPS[r.step] + (r.next ? '' : r.last ? ', ' + ago(r.last, today) : ', no contact yet');
  window.PTC = { STEPS, beyond, names, timing, rows, groups, span, ago, over, line };
})();
