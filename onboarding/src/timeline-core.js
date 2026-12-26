// One timeline per property (073, job 2(a), Tim 22 December 2026): the shared timeline engine. Plain logic and one drawing, so Tim's
// timeline card, the one-home Gantt, the stage calendar, the seller's view and (later) Pipeline views' all-homes Gantt read the same
// rules. It knows nothing about the database: the page hands it the rows that agent_timeline_get or vendor_timeline_read return.
//
//   TLC.STAGES                  the nine stages: [{ n, key, name, seller }], Capture to Re-circle; the seller sees 3 to 8.  Stage 4 is
//                               Preparation (075), the pre-marketing period; its key stays 'list'.
//   TLC.METHODS                 the sale methods: { key: { name, ult, finish } }; ult (deadline, auction, tender, timed sale) has a
//                               finish date; a priced sale and one by negotiation never do.
//   TLC.day helpers             iso(d), parse(iso), add(iso, n), diff(a, b), fmt(iso) "Wed 20 Jan", short(iso) "20 Jan",
//                               around(iso) "mid January", span(a, b) "4 weeks 1 day", timeOf(ts) "4pm" (New Zealand time).
//   TLC.ghost(t, s)             a stage from Appraise on that hasn't happened and has no date: drawn as a dateless grey ghost.
//   TLC.timWhen(t, s, x)        Tim's words for a stage's dates ({ text, est }): "about 13 Jan" is an estimate ("by about 21 Jan" with
//                               only an end); Negotiate "when offers come"; Conditions and Settlement
//                               "set by the offer" until they have dates; Re-circle "after settlement".
//   TLC.sellerWhen(v, s)        the seller's words: "Done 18 Dec", "around mid January", "as they come in", "to be set by the offer",
//                               "by Thu 21 Jan" (Conditions or Settlement with only an end).
//   TLC.planBack(o)             places every stage BACKWARDS from their date: o { kind 'sold'|'settled', date, lengths {stage: days},
//                               stages (rows), current, today }. Sold: Conditions ends on the date; settled: Settlement does. Stages
//                               already reached keep their start. Returns { rows: [{stage, starts_on, ends_on, shift}], listBy, spare }.
//   TLC.drag(rows, n, mode, days, follow, current)   a drag on the Gantt: mode 'move' (the middle), 'start' or 'end' (stretch an end).
//                               follow: later bars move with it (an end or a move), or earlier ones (a start stretched earlier), never
//                               a stage already reached. Returns the changed rows [{stage, starts_on, ends_on, shift}].
//   TLC.over(rows, t)           days past the target (sold: Conditions' end; settled: Settlement's end), 0 when within.
//   TLC.gantt.html(m) / .wire(el, o)   the one-home Gantt (screens 9, 10, 11): bars, today line, red target line, Negotiate as a dot,
//                               ghosts, a fading open-ended Warm; m.quiet (the seller's): no month axis when every stage from
//                               Appraise on is a ghost. wire: drag the middle to move, either end to stretch; touch: press and
//                               hold, then drag; a tap opens the stage (o.onTap); o.onChange(changed) after a drag; o.follow() says
//                               whether later bars move with it. Bars are buttons: Enter opens the stage, so keyboard users change dates
//                               in the stage sheet's date fields.
//                               m.marks (108, Tim's own page only): touch points on the lines, [{ day, kind 'task'|'step'|'made', stage?, late? }].
//   TLC.markStage(m, k)         whose line a touch point sits on: a step's own stage; else the stage dated over that day, else the one the home is at.
//   TLC.goLive(rows, stage, today)   likely go-live, the start of Campaign: { day, conf, words } ("about 3 Feb", "3 Feb", "since 3 Feb",
//                               "was about 3 Feb"), or { day: null, words: 'no date yet' }. say: a whole phrase, "Go-live about 3 Feb".
//   TLC.line(m, r)              one home on one row (108, every home at once): the parts of gantt's own bars that fall inside r.
//   TLC.ticks(r, by)            the marks along the top of that chart: by 'week', 'month' or 'year'.
//   TLC.month(iso)              a month as weeks of days (Monday first) for the stage calendar (screen 8).
//   TLC.calItems(v)             the dated lines of a seller's view for a calendar: each dated step, and the running method's finish (once, where a step says the same); each with
//                               an id that stays the same when its date moves.
//   TLC.ics(o)                  an .ics calendar of those (RFC 5545): the one-off "Add to my calendar", and the calendar link (098,
//                               fn/campaign_calendar_handler.ts), which also gives it a name and how often to look again.
(function (root) {
  'use strict';
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const STAGES = [[1, 'capture', 'Capture'], [2, 'warm', 'Warm'], [3, 'appraise', 'Appraise'], [4, 'list', 'Preparation'], [5, 'campaign', 'Campaign'],
    [6, 'negotiate', 'Negotiate'], [7, 'conditions', 'Conditions'], [8, 'settle', 'Settle'], [9, 'recircle', 'Re-circle']].map(([n, key, name]) => ({ n, key, name, seller: n >= 3 && n <= 8 }));
  const SELLER_NAMES = { 3: 'Appraisal', 4: 'Preparation', 5: 'Your campaign', 6: 'Offers', 7: 'Conditions', 8: 'Settlement' };
  const METHODS = {
    deadline: { name: 'Deadline', ult: true, finish: 'Deadline for offers' },
    auction: { name: 'Auction', ult: true, finish: 'Auction' },
    tender: { name: 'Tender', ult: true, finish: 'Tender closes' },
    timed: { name: 'Timed sale', ult: true, finish: 'Timed sale ends' },
    priced: { name: 'Priced', ult: false, finish: '', long: 'Asking price' },
    negotiation: { name: 'By negotiation', ult: false, finish: '' },
  };
  const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const MON = MONTHS.map(m => m.slice(0, 3)), WD = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  // dates are plain calendar days ('YYYY-MM-DD'), worked on at noon UTC so no time zone ever moves them
  const ok = s => typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s);
  const parse = s => ok(s) ? Date.UTC(+s.slice(0, 4), +s.slice(5, 7) - 1, +s.slice(8, 10), 12) : NaN;
  const iso = ms => new Date(ms).toISOString().slice(0, 10);
  const add = (s, n) => ok(s) ? iso(parse(s) + n * 864e5) : null;
  const diff = (a, b) => Math.round((parse(b) - parse(a)) / 864e5);   // b - a, in days
  const D = s => new Date(parse(s));
  const fmt = s => ok(s) ? `${WD[D(s).getUTCDay()]} ${D(s).getUTCDate()} ${MON[D(s).getUTCMonth()]}` : '';
  const short = s => ok(s) ? `${D(s).getUTCDate()} ${MON[D(s).getUTCMonth()]}` : '';
  const monthYear = s => ok(s) ? `${MONTHS[D(s).getUTCMonth()]} ${D(s).getUTCFullYear()}` : '';
  const around = s => { if (!ok(s)) return ''; const d = D(s).getUTCDate(); return `${d <= 10 ? 'early' : d <= 20 ? 'mid' : 'late'} ${MONTHS[D(s).getUTCMonth()]}`; };
  const span = (a, b) => { const n = diff(a, b); if (!(n >= 0)) return ''; const w = Math.floor(n / 7), d = n % 7; return [w ? `${w} week${w === 1 ? '' : 's'}` : '', d || !w ? `${d} day${d === 1 ? '' : 's'}` : ''].filter(Boolean).join(' '); };
  // a stored time (timestamptz) as New Zealand's day and clock
  const nzParts = ts => { try { const f = new Intl.DateTimeFormat('en-NZ', { timeZone: 'Pacific/Auckland', year: 'numeric', month: '2-digit', day: '2-digit', hour: 'numeric', minute: '2-digit', hour12: true }).formatToParts(new Date(ts)); const g = t => (f.find(x => x.type === t) || {}).value || ''; return { day: `${g('year')}-${g('month')}-${g('day')}`, h: g('hour'), m: g('minute'), ap: g('dayPeriod').toLowerCase().replace(/\./g, '') }; } catch (_) { return null; } };
  const dayOf = ts => { const p = ts ? nzParts(ts) : null; return p ? p.day : null; };
  const timeOf = ts => { const p = ts ? nzParts(ts) : null; return p ? `${p.h}${p.m && p.m !== '00' ? ':' + p.m : ''}${p.ap}` : ''; };
  const name = n => (STAGES[n - 1] || {}).name || '';
  const row = (t, n) => (t.stages || []).find(s => +s.stage === n) || { stage: n };
  const method = t => { const ms = (t.methods || []); return ms.filter(m => !m.ended_on).slice(-1)[0] || null; };

  const ghost = (t, s) => +s.stage >= 3 && +s.stage > +t.timeline.stage && !s.starts_on && !s.ends_on;
  function timWhen(t, s, x) {
    x = x || {}; const n = +s.stage, cur = +t.timeline.stage, est = (s.starts_on && !s.start_confirmed) || (!s.starts_on && s.ends_on && !s.end_confirmed);
    if (n === 6) return { text: 'when offers come', est: false };
    if (n === 2 && cur === 2 && t.timeline.open_ended && !s.ends_on) return { text: `${s.starts_on ? short(s.starts_on) + ', ' : ''}nurturing, no date yet`, est: false };
    if ((n === 7 || n === 8) && !s.starts_on && !s.ends_on && n > cur) return { text: 'set by the offer', est: false };
    if (n === 9 && !s.starts_on) return { text: 'after settlement', est: false };
    if (!s.starts_on && !s.ends_on) return { text: n < cur ? 'done' : 'no date yet', est: false };
    const a = s.starts_on ? short(s.starts_on) : '', b = s.ends_on ? short(s.ends_on) : '';
    const about = est && n > cur;   // only an end: "by about 21 Jan"
    let text = a && b && a !== b && n !== cur ? `${a} to ${b}` : a || (about ? 'by about ' : 'by ') + b;
    if (n === 5 && x.method) text += x.method;
    if (n === cur) text += ', now';
    return { text: about && a ? 'about ' + text : text, est: about };
  }
  function sellerWhen(v, s) {
    const n = +s.stage, cur = +v.stage;
    if (n === 6) return { text: 'as they come in', est: false };
    if (s.by_offer) return { text: 'to be set by the offer', est: false };
    // the stage the home is at reads "now", never "done", even with no dates
    if (!s.starts_on && !s.ends_on) return { text: s.happened ? (n < cur ? 'done' : 'now') : 'no date yet', est: false, ghost: !s.happened };
    if (s.happened && n < cur) return { text: `Done ${short(s.starts_on || s.ends_on)}`, est: false };
    if (s.happened) return { text: `Now, since ${short(s.starts_on)}`, est: false };
    const d = s.starts_on || s.ends_on, conf = s.starts_on ? s.start_confirmed : s.end_confirmed;
    // Conditions and Settlement with only an end (the start isn't known): "by", so the end never reads as the start
    if (!s.starts_on && (n === 7 || n === 8)) return { text: 'by ' + (conf ? fmt(d) : 'around ' + around(d)), est: !conf };
    if (conf) return { text: n === 5 ? `from ${fmt(d)}` : fmt(d), est: false };
    return { text: (n === 5 ? 'from around ' : 'around ') + (n === 5 ? short(d) : around(d)), est: true };
  }
  const FALLBACK = { 2: 0, 3: 14, 4: 21, 5: 28, 7: 14, 8: 42 };
  const len = (o, n) => Math.max(1, +((o.lengths || {})[n]) || FALLBACK[n] || 14);
  function planBack(o) {
    const cur = +o.current || 1, rows = {}; const get = n => (o.stages || []).find(s => +s.stage === n) || {};
    // the stage their date ends: sold, Conditions; settled, Settlement
    const last = o.kind === 'settled' ? 8 : 7;
    let end = o.date;
    for (let n = last; n >= 3; n--) {
      if (n === 6) continue;
      const s = add(end, -len(o, n));
      if (n < cur) break;
      if (n === cur) { const was = get(n); rows[n] = { stage: n, starts_on: was.starts_on || o.today, ends_on: end < (was.starts_on || o.today) ? (was.starts_on || o.today) : end }; break; }
      rows[n] = { stage: n, starts_on: s, ends_on: end }; end = s;
    }
    if (o.kind === 'sold' && cur <= 8) rows[8] = { stage: 8, starts_on: o.date, ends_on: add(o.date, len(o, 8)) };
    const list = rows[4] ? rows[4].starts_on : null;
    const first = Object.values(rows).filter(r => r.stage > cur).map(r => r.starts_on).sort()[0] || null;
    const spare = first ? diff(o.today, first) : null;
    const out = Object.values(rows).sort((a, b) => a.stage - b.stage).map(r => { const was = get(r.stage); return Object.assign(r, { shift: was.starts_on && r.starts_on ? diff(was.starts_on, r.starts_on) : 0 }); });
    return { rows: out, listBy: list, spare };
  }
  function drag(rows, n, mode, days, follow, current) {
    const by = {}; (rows || []).forEach(s => { by[+s.stage] = { stage: +s.stage, starts_on: s.starts_on || null, ends_on: s.ends_on || null }; });
    const me = by[n]; if (!me || n === 6 || !days) return [];
    const changed = {}; const put = r => { changed[r.stage] = r; };
    const cur = +current || 0;
    const shiftOne = (r, d) => put({ stage: r.stage, starts_on: r.starts_on ? add(r.starts_on, d) : null, ends_on: r.ends_on ? add(r.ends_on, d) : null, shift: r.starts_on ? d : 0 });
    if (mode === 'move') shiftOne(me, days);
    else if (mode === 'start') { if (!me.starts_on) return []; let s = add(me.starts_on, days); if (me.ends_on && s > me.ends_on) s = me.ends_on; put({ stage: n, starts_on: s, ends_on: me.ends_on, shift: 0 }); days = diff(me.starts_on, s); }
    else if (mode === 'end') { if (!me.ends_on) return []; let e = add(me.ends_on, days); if (me.starts_on && e < me.starts_on) e = me.starts_on; put({ stage: n, starts_on: me.starts_on, ends_on: e, shift: 0 }); days = diff(me.ends_on, e); }
    if (follow && days) {
      const others = Object.values(by).filter(r => r.stage !== 6 && r.stage > cur && (r.starts_on || r.ends_on));
      if (mode === 'start') others.filter(r => r.stage < n).forEach(r => shiftOne(r, days));
      else others.filter(r => r.stage > n).forEach(r => shiftOne(r, days));
    }
    return Object.values(changed).sort((a, b) => a.stage - b.stage);
  }
  function over(rows, t) {
    const tl = t.timeline || t; if (!tl.target_date || tl.target_kind === 'none') return 0;
    const last = tl.target_kind === 'settled' ? 8 : 7; const s = (rows || []).find(r => +r.stage === last);
    return s && s.ends_on ? Math.max(0, diff(tl.target_date, s.ends_on)) : 0;
  }

  /* ── the one-home Gantt ── */
  // m: { stages (rows), current, today, target_kind, target_date, open_ended, method (the running one), lengths, editable, labels }
  // where the ghosts start: after the last dated stage, or today
  const ghostsFrom = m => [m.today].concat((m.stages || []).filter(s => s.starts_on || s.ends_on).map(s => s.ends_on || s.starts_on)).filter(ok).sort().slice(-1)[0];
  function range(m) {
    const ds = [m.today]; (m.stages || []).forEach(s => { if (s.starts_on) ds.push(s.starts_on); if (s.ends_on) ds.push(s.ends_on); }); if (m.target_date) ds.push(m.target_date);
    // touch points still to come make room for themselves, up to a year on; what is past or further off is in the list under the chart
    (m.marks || []).forEach(k => { if (k.day > m.today && diff(m.today, k.day) <= 366) ds.push(k.day); });
    const v = ds.filter(ok).sort(); let a = v[0], b = v[v.length - 1];
    const ghosts = (m.stages || []).filter(s => +s.stage >= 3 && +s.stage > +m.current && !s.starts_on && !s.ends_on && +s.stage !== 9);
    if (ghosts.length) { const need = ghosts.reduce((t, s) => t + (+s.stage === 6 ? 4 : len(m, +s.stage)), 0); if (diff(a, b) < need + 21) b = add(b, need + 21 - diff(a, b));
      const gx = ghostsFrom(m); if (diff(gx, b) < need) b = add(gx, need); }   // they are drawn one after the other from there: room for the last one too
    if (diff(a, b) < 56) b = add(a, 56);
    a = a.slice(0, 8) + '01'; const e = D(b); b = iso(Date.UTC(e.getUTCFullYear(), e.getUTCMonth() + 1, 1, 12));
    return { from: a, to: b, days: diff(a, b) };
  }
  // a touch point: on its own stage's line; else on the latest stage that is dated over that day, else on the stage the home is at
  function markStage(m, k) {
    if (k.stage) return +k.stage;
    const on = (m.stages || []).filter(s => +s.stage !== 6 && s.starts_on && s.starts_on <= k.day && ((s.ends_on || (+s.stage === +m.current ? k.day : s.starts_on)) >= k.day)).map(s => +s.stage);
    return on.length ? Math.max(...on) : +m.current;
  }
  function goLive(rows, stage, today) {
    const s = (rows || []).find(x => +x.stage === 5), day = s && s.starts_on; if (!ok(day)) return { day: null, conf: false, words: 'no date yet', say: 'No go-live date yet' };
    const conf = !!s.start_confirmed, far = Math.abs(diff(today, day)) > 300, d = short(day) + (far ? ' ' + day.slice(0, 4) : '');
    const since = +stage >= 5 && day <= today, words = since ? 'since ' + d : (day < today ? 'was ' : '') + (conf ? '' : 'about ') + d; return { day, conf, words, say: (since ? 'On the market ' : 'Go-live ') + words };
  }
  const pct = (r, d) => Math.max(0, Math.min(100, diff(r.from, d) / r.days * 100));
  function bars(m, r) {
    const cur = +m.current, out = []; let gx = ghostsFrom(m);
    let campEnd = null;
    STAGES.forEach(S => {
      const s = (m.stages || []).find(x => +x.stage === S.n) || { stage: S.n }; const n = S.n;
      if (n === 9 && !s.starts_on) { out.push({ n, kind: 'none' }); return; }
      if (n === 6) {
        const c5 = (m.stages || []).find(x => +x.stage === 5) || {}, c7 = (m.stages || []).find(x => +x.stage === 7) || {};
        const at = c5.ends_on || c7.starts_on || null;
        if (at) out.push({ n, kind: 'dot', left: pct(r, at), ghost: n > cur && !c5.ends_on });
        else { out.push({ n, kind: 'dot', left: pct(r, gx), ghost: true }); gx = add(gx, 4); }
        return;
      }
      if (ghost({ timeline: { stage: cur } }, s)) { const L = len(m, n); out.push({ n, kind: 'ghost', left: pct(r, gx), width: Math.max(2, diff(gx, add(gx, L)) / r.days * 100) }); gx = add(gx, L); return; }
      if (n === 2 && cur === 2 && m.open_ended && s.starts_on && !s.ends_on) { out.push({ n, kind: 'open', left: pct(r, s.starts_on), width: 100 - pct(r, s.starts_on) }); return; }
      if (!s.starts_on && !s.ends_on) { out.push({ n, kind: n <= cur ? 'done' : 'none' }); return; }
      const a = s.starts_on || s.ends_on, b = s.ends_on || (n === cur ? (m.today > a ? m.today : a) : a);
      if (n === 5) campEnd = b;
      out.push({ n, kind: 'bar', left: pct(r, a), width: Math.max(1.2, pct(r, add(b, 1)) - pct(r, a)), a: s.starts_on, b: s.ends_on, est: (s.starts_on && !s.start_confirmed) || (s.ends_on && !s.end_confirmed), seller: S.seller, past: n < cur, now: n === cur });
    });
    return out;
  }
  // the same bars on one row, for a chart whose days are r's: what falls outside is left out or cut at the edge
  function line(m, r) {
    const bs = bars(m, r), gh = bs.find(b => b.kind === 'ghost');   // nurturing with no end stops where the ghosts begin
    return bs.filter(b => b.left != null).map(b => {
      if (b.kind === 'open' && gh) b.width = Math.max(1.2, gh.left - b.left);
      if (b.kind === 'bar') { const a = b.a || b.b, z = b.b || (b.now && m.today > a ? m.today : a); if (z < r.from || a >= r.to) return null; }
      if (b.left >= 100) return null; return b.width == null ? b : Object.assign(b, { width: Math.min(b.width, 100 - b.left) });
    }).filter(Boolean);
  }
  // week: every Monday; month: every month; year: every month too, named when there is room. big: a new month (weeks) or a new year
  function ticks(r, by) {
    if (by !== 'week') return axis(r).map(a => { const d = iso(parse(r.from) + a.left / 100 * r.days * 864e5), jan = d.slice(5, 7) === '01'; return { left: a.left, day: d, label: a.label + (jan ? ' ' + d.slice(0, 4) : ''), big: jan }; });
    const out = []; let d = add(r.from, (8 - D(r.from).getUTCDay()) % 7); while (d < r.to) { out.push({ left: pct(r, d), day: d, label: short(d), big: +d.slice(8, 10) <= 7 }); d = add(d, 7); } return out;
  }
  function axis(r) { const out = []; let d = r.from; while (d < r.to) { out.push({ left: pct(r, d), label: MON[D(d).getUTCMonth()] }); const x = D(d); d = iso(Date.UTC(x.getUTCFullYear(), x.getUTCMonth() + 1, 1, 12)); } return out; }
  const gantt = {
    html(m) {
      const r = range(m), bs = bars(m, r), ax = axis(r), drop = r.days > 200 ? 3 : r.days > 120 ? 2 : 1;
      const today = `<i class="tlg-today" style="left:${pct(r, m.today).toFixed(2)}%" aria-hidden="true"></i>`;
      const tgt = m.target_date ? `<i class="tlg-target" style="left:${pct(r, add(m.target_date, 1)).toFixed(2)}%" aria-hidden="true"></i>` : '';
      const lab = n => (m.labels && m.labels[n]) || name(n);
      // touch points, when the page gives any: small diamonds on their lines. The list under the chart says what each is, so they are not read out
      const marks = {}; (m.marks || []).forEach(k => { if (!ok(k.day) || k.day < r.from || k.day >= r.to) return; const n = markStage(m, k); (marks[n] = marks[n] || []).push(`<i class="tlg-mark ${k.kind}${k.late ? ' late' : ''}" style="left:${pct(r, k.day).toFixed(2)}%" aria-hidden="true"></i>`); });
      const rows = bs.map(b => {
        const title = b.kind === 'bar' ? `${lab(b.n)}: ${[b.a && fmt(b.a), b.b && fmt(b.b)].filter(Boolean).join(' to ')}` : b.kind === 'dot' ? `${lab(b.n)}: no date, offers can't be promised` : b.kind === 'ghost' ? `${lab(b.n)}: no date yet` : b.kind === 'open' ? `${lab(b.n)}: nurturing, no date yet` : lab(b.n);
        let inner = '';
        if (b.kind === 'bar') inner = `<button type="button" class="tlg-bar${b.seller ? ' sb' : ' tb'}${b.est ? ' est' : ''}${b.now ? ' now' : ''}${m.editable ? ' drag' : ''}" data-tlg="${b.n}" style="left:${b.left.toFixed(2)}%;width:${b.width.toFixed(2)}%" aria-label="${esc(title)}">${m.editable ? '<span class="tlg-h l" aria-hidden="true"></span><span class="tlg-h r" aria-hidden="true"></span>' : ''}</button>`;
        else if (b.kind === 'dot') inner = `<button type="button" class="tlg-dot${b.ghost ? ' gh' : ''}" data-tlg="${b.n}" style="left:${b.left.toFixed(2)}%" aria-label="${esc(title)}"></button>`;
        else if (b.kind === 'ghost') inner = `<button type="button" class="tlg-ghost" data-tlg="${b.n}" style="left:${b.left.toFixed(2)}%;width:${b.width.toFixed(2)}%" aria-label="${esc(title)}"></button>`;
        else if (b.kind === 'open') inner = `<button type="button" class="tlg-open" data-tlg="${b.n}" style="left:${b.left.toFixed(2)}%;width:${b.width.toFixed(2)}%" aria-label="${esc(title)}"></button>`;
        else if (b.kind === 'done') inner = `<button type="button" class="tlg-done" data-tlg="${b.n}" aria-label="${esc(lab(b.n) + ': done, no dates')}"></button>`;
        if (m.only && !m.only.includes(b.n)) return '';
        return `<div class="tlg-row" data-tlg-row="${b.n}"><span class="tlg-lab">${esc(lab(b.n))}${b.kind === 'bar' && b.n === 5 && b.b ? ` <small>${esc(short(b.b))}</small>` : ''}${b.kind === 'bar' && b.n === 8 && b.b ? ` <small>${esc(short(b.b))}</small>` : ''}</span><span class="tlg-track">${inner}${today}${tgt}${marks[b.n] ? marks[b.n].join('') : ''}</span></div>`;
      }).join('');
      // m.quiet (the seller's Gantt): when every stage shown from Appraise on is a grey ghost, no month axis, so no timing is hinted
      const quiet = m.quiet && bs.filter(b => b.n >= 3 && b.n <= 8 && (!m.only || m.only.includes(b.n))).every(b => b.kind === 'ghost' || (b.kind === 'dot' && b.ghost) || b.kind === 'none');
      const axisRow = quiet ? '' : `<div class="tlg-row tlg-axis" aria-hidden="true"><span></span><span class="tlg-track tlg-ax">${ax.filter((a, i) => i % drop === 0).map(a => `<b style="left:${a.left.toFixed(2)}%">${a.label}</b>`).join('')}</span></div>`;
      return `<div class="tlg${quiet ? ' quiet' : ''}" data-from="${r.from}" data-days="${r.days}">${rows}${axisRow}<div class="tlg-tip" role="status" aria-live="polite" hidden></div></div>`;
    },
    // o: { stages (rows), current, target {kind, date}, follow(), onTap(n), onChange(changed, info), tip(n, row) }
    wire(el, o) {
      const g = el.querySelector('.tlg'); if (!g || g.dataset.wired) return; g.dataset.wired = '1';
      const tipEl = g.querySelector('.tlg-tip'); const from = g.dataset.from, days = +g.dataset.days;
      let st = null;
      const dayW = () => { const t = g.querySelector('.tlg-track'); return t ? t.getBoundingClientRect().width / days : 1; };
      const show = txt => { if (!tipEl) return; tipEl.hidden = !txt; tipEl.textContent = txt || ''; };
      const preview = (n, mode, d) => {
        const ch = drag(o.stages(), n, mode, d, o.follow ? o.follow() : true, o.current);
        const mine = ch.find(x => x.stage === n) || {}; const t = o.target ? o.target() : null;
        const rowsNow = o.stages().map(s => Object.assign({}, s, (ch.find(x => x.stage === +s.stage) || {})));
        const ov = t ? over(rowsNow, { timeline: t }) : 0;
        show(`${name(n)}: ${[mine.starts_on && fmt(mine.starts_on), mine.ends_on && fmt(mine.ends_on)].filter(Boolean).join(' to ')}${mine.starts_on && mine.ends_on ? ', ' + span(mine.starts_on, mine.ends_on) : ''}${ov ? `. ${ov} day${ov === 1 ? '' : 's'} past their date` : ''}`);
        // move the bars on screen as it goes
        ch.forEach(c => { const b = g.querySelector(`.tlg-bar[data-tlg="${c.stage}"]`); if (!b) return; const a = c.starts_on || c.ends_on, e = c.ends_on || a; b.style.left = (Math.max(0, diff(from, a)) / days * 100).toFixed(2) + '%'; b.style.width = Math.max(1.2, (diff(a, e) + 1) / days * 100).toFixed(2) + '%'; });
        return ch;
      };
      const start = (e, b) => {
        const n = +b.dataset.tlg, rect = b.getBoundingClientRect(), x = e.clientX - rect.left, edge = Math.min(14, rect.width / 4);
        const mode = !b.classList.contains('drag') ? 'tap' : x < edge ? 'start' : x > rect.width - edge ? 'end' : 'move';
        st = { n, mode, x0: e.clientX, y0: e.clientY, id: e.pointerId, b, live: false, held: e.pointerType !== 'touch', d: 0, ch: [] };
        if (e.pointerType === 'touch' && mode !== 'tap') st.timer = setTimeout(() => { if (st && !st.moved) { st.held = true; b.classList.add('held'); try { b.setPointerCapture(st.id); } catch (_) { } if (navigator.vibrate) try { navigator.vibrate(10); } catch (_) { } } }, 350);
        else if (mode !== 'tap') { try { b.setPointerCapture(e.pointerId); } catch (_) { } }
      };
      g.addEventListener('pointerdown', e => { const b = e.target.closest('[data-tlg]'); if (!b || e.button > 0) return; start(e, b); });
      g.addEventListener('pointermove', e => {
        if (!st || e.pointerId !== st.id) return; const dx = e.clientX - st.x0, dy = e.clientY - st.y0;
        if (!st.held) { if (Math.abs(dx) > 8 || Math.abs(dy) > 8) { st.moved = true; clearTimeout(st.timer); st.cancel = true; } return; }
        if (st.mode === 'tap' || st.cancel) return;
        if (!st.live && Math.abs(dx) < 4) return;
        st.live = true; e.preventDefault(); const d = Math.round(dx / dayW());
        if (d !== st.d) { st.d = d; st.ch = preview(st.n, st.mode, d); }
      });
      const end = e => {
        if (!st || (e && e.pointerId !== st.id)) return; clearTimeout(st.timer); const s = st; st = null; s.b.classList.remove('held');
        if (s.live && s.d) { if (o.onChange) o.onChange(s.ch, { stage: s.n, mode: s.mode, days: s.d }); return; }
        if (s.live) { show(''); if (o.onChange) o.onChange([], { stage: s.n }); return; }
        if (!s.cancel && e && e.type === 'pointerup' && o.onTap) o.onTap(s.n);
      };
      g.addEventListener('pointerup', end); g.addEventListener('pointercancel', e => { if (st) { st.cancel = true; st.live = false; } end(e); if (o.onChange) o.onChange([], {}); });
      // a bar is a button: Enter or Space opens its stage (keyboard users change dates there)
      g.addEventListener('keydown', e => { const b = e.target.closest('[data-tlg]'); if (!b || (e.key !== 'Enter' && e.key !== ' ')) return; e.preventDefault(); if (o.onTap) o.onTap(+b.dataset.tlg); });
      g.addEventListener('click', e => { if (e.detail === 0) return; e.preventDefault(); });
    },
  };

  // a month as weeks (Monday first), each day { iso, in: inside the month }
  function month(s) {
    const d = D(s), y = d.getUTCFullYear(), m = d.getUTCMonth(); const first = iso(Date.UTC(y, m, 1, 12)); const lead = (D(first).getUTCDay() + 6) % 7;
    let cur = add(first, -lead); const weeks = [];
    do { const w = []; for (let i = 0; i < 7; i++) { w.push({ iso: cur, in: D(cur).getUTCMonth() === m, d: D(cur).getUTCDate() }); cur = add(cur, 1); } weeks.push(w); } while (D(cur).getUTCMonth() === m);
    return { title: monthYear(first), weeks };
  }

  // what a seller's view (timeline_seller_view) puts in a calendar: [{ id, title, on_date, at_time }]. The id is the stage, the words and
  // which one of that name it is, in date order, so a moved step keeps it, and it never holds an id of the database's
  // the step that already says a running method's finish: its own words for it ("Deadline closes", "Auction day"), on the same day and not at
  // another time; or null. So one finish is never told twice on a day
  const SAYS = { deadline: /^(the )?deadline( (closes|closed|day|ends|for offers|sale closes))?$/i, auction: /^(the )?auction( day| night)?$/i, tender: /^(the )?tenders?( (closes?|closed|day|ends?))?$/i, timed: /^(the )?timed sale( (closes|ends|closed|ended|day))?$/i };
  function finishStep(v, m) {
    const re = (METHODS[m.method] || {}).ult && m.finish_at && !m.ended_on && SAYS[m.method]; if (!re) return null; const day = dayOf(m.finish_at), t = x => String(x || '').toLowerCase().replace(/[\s.]/g, '').replace(':00', '');
    for (const s of v.stages || []) for (const x of s.steps || []) if (x.on_date === day && re.test(String(x.title || '').trim()) && (!x.at_time || t(x.at_time) === t(timeOf(m.finish_at)))) return x;
    return null;
  }
  function calItems(v) {
    const said = (v.methods || []).map(m => finishStep(v, m)), out = [], n = {}, put = (kind, title, on_date, at_time) => { if (!ok(on_date)) return; const k = kind + '|' + String(title).trim().toLowerCase(); n[k] = (n[k] || 0) + 1; out.push({ id: k + '|' + n[k], title, on_date, at_time: at_time || '' }); };
    (v.stages || []).forEach(s => (s.steps || []).filter(x => !said.includes(x)).forEach(x => put(+s.stage, x.title, x.on_date, x.at_time)));
    (v.methods || []).forEach(m => { const M = METHODS[m.method] || {}; if (M.ult && m.finish_at && !m.ended_on) put('finish', M.finish, dayOf(m.finish_at), timeOf(m.finish_at)); });
    return out;
  }
  // two 32-bit mixes of the text (cyrb53's), in hex: a short name for an event that gives nothing away. Not a secret, and never used as one
  const mix = (s, seed) => { let a = 0xdeadbeef ^ seed, b = 0x41c6ce57 ^ seed; for (let i = 0; i < s.length; i++) { const c = s.charCodeAt(i); a = Math.imul(a ^ c, 2654435761); b = Math.imul(b ^ c, 1597334677); }
    a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909); b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909); return (b >>> 0).toString(16).padStart(8, '0') + (a >>> 0).toString(16).padStart(8, '0'); };
  // a calendar must hold something: with no dates yet, New Zealand's own time zone stands in
  const NZ_ZONE = ['BEGIN:VTIMEZONE', 'TZID:Pacific/Auckland', 'BEGIN:STANDARD', 'DTSTART:20080406T030000', 'RRULE:FREQ=YEARLY;BYMONTH=4;BYDAY=1SU', 'TZOFFSETFROM:+1300', 'TZOFFSETTO:+1200', 'TZNAME:NZST', 'END:STANDARD',
    'BEGIN:DAYLIGHT', 'DTSTART:20080928T020000', 'RRULE:FREQ=YEARLY;BYMONTH=9;BYDAY=-1SU', 'TZOFFSETFROM:+1200', 'TZOFFSETTO:+1300', 'TZNAME:NZDT', 'END:DAYLIGHT', 'END:VTIMEZONE'];
  // o { address, uid, items (calItems), name, refresh ('PT1H'), now }: whole-day events, the time in the words. Lines are folded at 75 bytes,
  // never inside a letter
  function ics(o) {
    const e = s => String(s == null ? '' : s).replace(/\\/g, '\\\\').replace(/;/g, '\\;').replace(/,/g, '\\,').replace(/\r\n|\r|\n/g, '\\n').replace(/[\u0000-\u001f\u007f]/g, ' ');
    const bytes = c => { const n = c.codePointAt(0); return n < 128 ? 1 : n < 2048 ? 2 : n < 65536 ? 3 : 4; };
    const fold = l => { let out = '', w = 0; for (const c of l) { const b = bytes(c); if (w + b > 75) { out += '\r\n '; w = 1; } out += c; w += b; } return out; };
    const stamp = new Date(o.now == null ? Date.now() : o.now).toISOString().replace(/[-:]/g, '').replace(/\.\d+Z$/, 'Z'), base = String(o.uid || 'timeline') + '|';
    const ev = (o.items || []).filter(x => ok(x.on_date)).map((x, i) => { const id = base + (x.id == null ? i + '|' + x.on_date : x.id); return ['BEGIN:VEVENT', `UID:${mix(id, 0)}${mix(id, 1)}@packages.dunnerstunner.co.nz`, `DTSTAMP:${stamp}`,
      `DTSTART;VALUE=DATE:${x.on_date.replace(/-/g, '')}`, `DTEND;VALUE=DATE:${add(x.on_date, 1).replace(/-/g, '')}`, `SUMMARY:${e(x.title + (x.at_time ? ', ' + x.at_time : ''))}`, o.address ? `LOCATION:${e(o.address)}` : '', 'TRANSP:TRANSPARENT', 'END:VEVENT'].filter(Boolean); });
    return ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//McGuire Real Estate//Your timeline//EN', 'CALSCALE:GREGORIAN', 'METHOD:PUBLISH', o.name ? `X-WR-CALNAME:${e(o.name)}` : '', o.name ? 'X-WR-TIMEZONE:Pacific/Auckland' : '',
      o.refresh ? `REFRESH-INTERVAL;VALUE=DURATION:${o.refresh}` : '', o.refresh ? `X-PUBLISHED-TTL:${o.refresh}` : ''].filter(Boolean).concat(...(ev.length ? ev : [NZ_ZONE]), ['END:VCALENDAR']).map(fold).join('\r\n') + '\r\n';
  }

  root.TLC = { STAGES, SELLER_NAMES, METHODS, name, row, method, ok, parse, iso, add, diff, fmt, short, around, span, monthYear, dayOf, timeOf,
    ghost, timWhen, sellerWhen, planBack, drag, over, range, bars, line, ticks, markStage, goLive, gantt, month, finishStep, calItems, ics, esc };
})(typeof window !== 'undefined' ? window : globalThis);
