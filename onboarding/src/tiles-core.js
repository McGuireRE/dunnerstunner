// Leads and People as picture tiles (099; Tim, 22 December 2026: "Storyboard nailed it"): the one source list, the signs, what a search and
// the filters keep, the order, one tile per person, and the source suggested from a note. Rules only: no page, no database, no storage.
// Pages: viewLeads, viewLeadNew, viewLead, viewPortalPeople and the person page in app.js. The keys are the database's own
// (crm_sources, lead_sign_keys in migrations/099_leads_cards.sql).
(function () {
  const SOURCES = [['spotted', 'Spotted it'], ['letter', 'Golden Letters'], ['door_knocking', 'Door knocking'], ['event', 'Event'], ['community_group', 'Community group'], ['referral', 'Referral'],
    ['relationship', 'Relationship'], ['online', 'Online'], ['sales_report', 'Sales report'], ['phone', 'Phoned in'], ['open_home', 'Open home'], ['other', 'Other']];
  const SIGNS = [['vacant', 'Looks vacant'], ['skip', 'Skip out the front'], ['tidy', 'Tidy-ups'], ['garden', 'Garden or landscaping'], ['building', 'Building works'], ['scaffolding', 'Scaffolding'], ['painting', 'Painting and touch-ups'], ['other', 'Other']];
  const STARTS = [['person', 'Person'], ['property', 'Property'], ['description', 'Description']];
  const HOWS = [['enquired', 'Enquired'], ['open_home', 'Open home'], ['viewing', 'Private viewing']];
  const ADDED = [['', 'Any time'], ['week', 'This week'], ['month', 'This month'], ['3m', 'Last 3 months'], ['pick', 'Pick dates']];
  const TODO = [['owner', 'Owner'], ['address', 'Address'], ['photo', 'Photo']];
  const LEAD_BY = [['due', 'Next step due'], ['tasks', 'Most tasks outstanding'], ['touch', 'Longest since last in touch'], ['new', 'Date added, newest'], ['old', 'Date added, oldest'], ['upd', 'Last updated, newest'], ['updold', 'Last updated, oldest'], ['suburb', 'Suburb'], ['golive', 'Likely go-live'], ['closed', 'Date closed']];   // golive needs 108, upd and updold 137
  const PEOPLE_BY = [['name', 'Name'], ['new', 'Date added, newest'], ['old', 'Date added, oldest'], ['suburb', 'Suburb'], ['interest', 'Latest interest']];
  const word = (list, k) => (list.find(x => x[0] === k) || ['', ''])[1];

  // what the filters say when nothing is chosen; view and by are how it is shown, the rest is what is kept
  const leadNone = () => ({ view: 'tiles', src: '', tab: 'all', show: 'open', start: '', signs: [], todo: [], added: '', from: '', to: '', tags: [], home: '', suburb: '', by: 'due', off: [], rows: 'people', order: 'urgency' });   // rows and order (121): Timeline's switch, and the order on People
  const peopleNone = () => ({ who: 'all', how: '', added: '', from: '', to: '', tags: [], home: '', suburb: '', by: 'name' });
  // a stored choice read back: only what is known, so an older or damaged one never breaks the page
  const KNOWN = { view: ['tiles', 'list', 'map', 'suburbs', 'timeline'], rows: ['people', 'property'], order: ['urgency', 'progress'], off: ['lead', 'appr', 'list'], src: SOURCES, how: SOURCES, tab: ['all', 'seller', 'buyer', 'report'], show: ['open', 'closed', 'all'], start: STARTS, signs: SIGNS, todo: TODO, added: ADDED, who: ['all', 'lead', 'contact', 'client'] };
  const keyIn = (list, v) => list.some(x => (Array.isArray(x) ? x[0] : x) === v);
  const readBack = (none, raw) => { const out = none(), n0 = none(); let j = null; try { j = JSON.parse(raw || 'null'); } catch (_) { }
    if (j && typeof j === 'object') Object.keys(out).forEach(k => { const v = j[k]; if (Array.isArray(out[k])) { if (Array.isArray(v)) out[k] = v.filter(x => typeof x === 'string').slice(0, 40); } else if (typeof v === 'string') out[k] = v.slice(0, 120);
      const ok = k === 'by' ? (n0.who ? PEOPLE_BY : LEAD_BY) : KNOWN[k]; if (!ok) return;
      if (Array.isArray(out[k])) out[k] = out[k].filter(x => keyIn(ok, x)); else if (out[k] && !keyIn(ok, out[k])) out[k] = n0[k]; });
    return out; };
  // the filters in the panel that are not as they start (the dot on the Filter button); the source row, chips and view are on the page itself
  const panelOn = (st, none) => { const n = none(); return Object.keys(n).filter(k => !['view', 'src', 'tab', 'who', 'from', 'to', 'off', 'rows', 'order'].includes(k)).filter(k => JSON.stringify(st[k]) !== JSON.stringify(n[k])); };

  // a goal starts from a person once there is one, else from its address, else it is only a description
  const hasAddress = l => !!String((l && l.address) || '').trim();
  const startOf = l => l.home ? 'property' : l.contact_id ? 'person' : hasAddress(l) || (l.property_id && l.profile_only === false) ? 'property' : 'description';
  const isReport = l => /^Dunedin sales report/.test(l.came_from || '');
  const sourceOf = l => l.source || (isReport(l) ? 'sales_report' : '');
  const isOpen = l => l.status === 'open' && (!l.became_file_at || !!l.held);   // held (105): its home is a file now, and the person is still a lead

  // search: every word typed must be somewhere in it; a typed number is looked for by its digits too ("021 555 01" finds 02155501...)
  const findIn = (q, text) => { q = String(q || '').toLowerCase().replace(/\s+/g, ' ').trim(); if (!q) return true; text = String(text || '');
    if (/^[\d\s()+-]+$/.test(q)) { const d = q.replace(/\D/g, ''); if (d.length >= 3 && text.replace(/(\d)[\s-]+(?=\d)/g, '$1').includes(d)) return true; }
    return q.split(' ').every(w => text.includes(w)); };
  const DAY = 864e5;
  const nzDay = t => new Date(t).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
  const addedIn = (at, st, now) => { if (!st.added) return true; if (!at) return false; const d = nzDay(at), t = nzDay(now || Date.now());
    if (st.added === 'week') { const x = new Date(t + 'T00:00:00Z'), back = (x.getUTCDay() + 6) % 7; return d >= new Date(+x - back * DAY).toISOString().slice(0, 10); }   // from Monday
    if (st.added === 'month') return d.slice(0, 7) === t.slice(0, 7);
    if (st.added === '3m') { const x = new Date(t + 'T00:00:00Z'); x.setUTCMonth(x.getUTCMonth() - 3); return d >= x.toISOString().slice(0, 10); }
    return (!st.from || d >= st.from) && (!st.to || d <= st.to); };
  const anyOf = (want, have) => !want.length || want.some(x => have.includes(x));
  const homeIs = (h, list) => { h = String(h || '').toLowerCase().trim(); return !h || (list || []).some(i => String(i.address || '').toLowerCase().includes(h)); };

  // does one goal stay? skip: leave one filter out (for the counts on that filter's own chips). ctx: { q, suburbs(l), photo(l), now }
  function leadFits(l, st, ctx, skip) { ctx = ctx || {}; const on = k => k !== skip;
    if (on('show') && !(st.show === 'all' || (st.show === 'closed' ? !isOpen(l) : isOpen(l)))) return false;
    if (l.dup && st.show !== 'closed') return false;   // 107: its home is here as a property file, at a further stage (pipeline-ui.js, join)
    if ((st.off || []).length && l.pk && st.off.includes(l.pk)) return false;   // the colour key: a kind he has tapped off. A buyer has none
    if (on('src') && st.src && sourceOf(l) !== st.src) return false;
    if (on('tab') && st.tab !== 'all' && !(st.tab === 'report' ? sourceOf(l) === 'sales_report' || isReport(l) : l.kind === st.tab)) return false;
    if (st.start && startOf(l) !== st.start) return false;
    if (!anyOf(st.signs, l.signs || [])) return false;
    if (st.todo.length && !st.todo.some(k => k === 'owner' ? !l.contact_id : k === 'address' ? l.kind === 'seller' && !hasAddress(l) : !(ctx.photo && ctx.photo(l)))) return false;
    if (!addedIn(l.created_at, st, ctx.now)) return false;
    if (!anyOf(st.tags, (l.tags || []).map(t => t.name))) return false;
    if (!homeIs(st.home, l.interests)) return false;
    if (st.suburb && !(ctx.suburbs && ctx.suburbs(l).includes(st.suburb))) return false;
    return findIn(ctx.q, l.find == null ? [l.name, l.place, l.address, l.came_from].filter(Boolean).join(' ').toLowerCase() : l.find); }

  const cmp = (a, b) => a < b ? -1 : a > b ? 1 : 0;
  const newest = (a, b) => cmp(b.created_at || '', a.created_at || '');
  // 137: the orders by a day, which Timeline's People follows too. worked: when Tim, or Claude for him, last did something on it (agent_lead_updates); not there when
  // nothing has been done since it was added. dateOf: the day a tile or a row goes by, for the goals on it
  const DATED = ['new', 'old', 'upd', 'updold'], dated = by => DATED.includes(by), workedAt = l => Date.parse(l.worked || '') > Date.parse(l.created_at || '') ? l.worked : l.created_at || '', at = t => Date.parse(t) || 0;
  const dateOf = (goals, by) => { const l = goals.map(by === 'upd' || by === 'updold' ? workedAt : g => g.created_at || '').filter(Boolean).sort((a, b) => at(a) - at(b)); return (by === 'old' ? l[0] : l[l.length - 1]) || ''; };
  const dateWord = (goals, by) => (by === 'upd' || by === 'updold') && goals.some(l => workedAt(l) !== (l.created_at || '') && workedAt(l) === dateOf(goals, by)) ? 'Updated' : 'Added';
  const byUpd = (a, b) => at(workedAt(b)) - at(workedAt(a)) || newest(a, b);
  function leadOrder(by, ctx) { const sub = l => (ctx && ctx.suburbs && ctx.suburbs(l)[0]) || '~';
    const due = (a, b) => (a.step ? 0 : 1) - (b.step ? 0 : 1) || (a.step && b.step ? cmp(a.step.due_at, b.step.due_at) : 0) || newest(a, b);
    return { due, tasks: (a, b) => (b.tasks_open || 0) - (a.tasks_open || 0) || (b.tasks_overdue || 0) - (a.tasks_overdue || 0) || due(a, b),
      // never in touch counts from the day it was added
      touch: (a, b) => cmp(a.last_touch || a.created_at || '', b.last_touch || b.created_at || '') || due(a, b),
      new: newest, old: (a, b) => -newest(a, b), upd: byUpd,
      // within a tile the one updated last still comes first, so someone rung today is never at the top as the longest left alone
      updold: Object.assign((a, b) => -byUpd(a, b), { within: byUpd }), suburb: (a, b) => cmp(sub(a), sub(b)) || due(a, b),
      // the start of Campaign (l.golive, TLC.goLive), soonest first; a home with no date, and a buyer, last
      golive: (a, b) => cmp((a.golive || {}).day || '~', (b.golive || {}).day || '~') || due(a, b), closed: (a, b) => cmp(b.closed_at || b.became_file_at || '', a.closed_at || a.became_file_at || '') || due(a, b) }[by] || due; }

  // one tile per person (Tim, 8 December 2026), under the person to connect with first; a goal with nobody on it is its own. all: every
  // goal the page has; keep: the ones that stay. A tile shows the first that stays, and counts the person's others in the same state
  function leadTiles(all, keep, order, scope) { const by = new Map(), out = [], key = l => l.home ? l.id : l.at ? l.at.key : l.contact_id || 'lead:' + l.id;   // 105: whose tile it is on (l.at) is the Lead tag's to say (lead-tag-core.js)
      // 107: a property file is a tile of its own, never folded into a person's
    keep.forEach(l => { const k = key(l); let c = by.get(k); if (!c) { c = { key: k, cid: l.at ? l.at.cid : (!l.home && l.contact_id) || null, name: l.at ? l.at.name : l.name, rel: l.at ? l.at.rel : l.relationship, goals: [], more: 0 }; by.set(k, c); out.push(c); } c.goals.push(l); });
    all.forEach(l => { const c = by.get(key(l)); if (c && (!scope || scope(l))) (c.all ||= []).push(l); });   // read once, however many tiles there are
    out.forEach(c => { c.goals.sort((a, b) => (isOpen(a) ? 0 : 1) - (isOpen(b) ? 0 : 1) || (order.within || order)(a, b)); c.main = c.goals[0]; c.all ||= []; c.more = Math.max(0, c.all.length - 1); });
    return out.sort((a, b) => order(a.main, b.main)); }
  // the tasks on a tile, each counted once however many of its goals it shows on
  const tileTasks = goals => ({ open: new Set(goals.flatMap(g => g.task_ids || [])).size, late: new Set(goals.flatMap(g => g.task_late_ids || [])).size });

  // ── People: one tile a person; p: { name, relationship, how_met, created_at, tags, interests, homes, find } ──
  function peopleFits(p, st, ctx, skip) { ctx = ctx || {};
    if (skip !== 'who' && st.who !== 'all' && !(st.who === 'lead' ? p.relationship === 'lead' : st.who === 'client' ? ['customer', 'client'].includes(p.relationship) : (p.relationship || 'contact') === 'contact')) return false;
    if (st.how && p.how_met !== st.how) return false;
    if (!addedIn(p.created_at, st, ctx.now) || !anyOf(st.tags, (p.tags || []).map(t => t.name)) || !homeIs(st.home, p.interests)) return false;
    if (st.suburb && !(ctx.suburbs && ctx.suburbs(p).includes(st.suburb))) return false;
    return findIn(ctx.q, p.find || String(p.name || '').toLowerCase()); }
  // everyone on People, each once: the person records (agent_people_cards, or before 099 the plain list), and the names on property files.
  // files: [{ contact_id, name, pref, role, property_id, address }]. A name with no person record is its own tile, once however many files
  function peopleAll(cards, files) { const by = new Map(), out = cards.map(c => { const p = Object.assign({ tags: [], interests: [], leads: [] }, c, { homes: (c.homes || []).slice(), pref: '' }); by.set(p.id, p); return p; });
    const low = v => String(v || '').replace(/\s+/g, ' ').trim().toLowerCase();
    files.forEach(f => { const k = f.contact_id || 'file:' + low(f.name); let p = by.get(k);
      if (!p) { p = { id: f.contact_id || null, key: k, name: f.name, relationship: f.relationship || 'contact', onfile: !f.contact_id, how_met: null, created_at: null, tags: [], interests: [], homes: [], leads: [], pref: '', find: low(f.name) }; by.set(k, p); out.push(p); }
      // his record may be kept under what they go by: the tile says their full name first, as the list always did
      if (f.pref && low(f.pref) === low(p.name) && f.name && low(f.name) !== low(p.name)) { p.pref = p.name; p.name = f.name; } else if (f.pref && low(f.pref) !== low(p.name)) p.pref = f.pref;
      const h = p.homes.find(x => x.property_id === f.property_id); if (h) Object.assign(h, { part: f.role, profile_only: false }); else p.homes.push({ property_id: f.property_id, address: f.address, part: f.role, is_current: f.role !== 'former', profile_only: false });
      p.find = [p.find, low(f.name), low(f.pref), low(f.address)].filter(Boolean).join(' '); });
    // the homes they own now first, a property file before a place only on their profile
    out.forEach(p => p.homes.sort((a, b) => (b.is_current !== false) - (a.is_current !== false) || (a.profile_only ? 1 : 0) - (b.profile_only ? 1 : 0)));
    return out; }
  // the interest a tile speaks of: the newest in the home being looked for, else the newest
  const interestOf = (p, st) => (p.interests || []).find(i => homeIs(st && st.home, [i])) || null;
  function peopleOrder(by, ctx, st) { const nm = p => String(p.name || '').trim(), name = (a, b) => (nm(a) ? 0 : 1) - (nm(b) ? 0 : 1) || nm(a).localeCompare(nm(b), 'en-NZ', { sensitivity: 'base' });
    const on = p => (interestOf(p, st) || {}).on || '', sub = p => (ctx && ctx.suburbs && ctx.suburbs(p)[0]) || '~';
    return { name, new: (a, b) => newest(a, b) || name(a, b), old: (a, b) => cmp(a.created_at || '~', b.created_at || '~') || name(a, b), suburb: (a, b) => cmp(sub(a), sub(b)) || name(a, b), interest: (a, b) => cmp(on(b), on(a)) || name(a, b) }[by] || name; }
  const initials = n => String(n || '').trim().split(/\s+/).filter(w => /^\p{L}/u.test(w)).map(w => w[0].toUpperCase()).filter((x, i, a) => i === 0 || i === a.length - 1).join('');

  // a source suggested from the free note, for Tim to tick; '' when the note doesn't say. The first that fits wins
  const HINTS = [['letter', /golden|\bletters?\b|letter ?(box|drop)|mail ?(out|drop)|flyer/], ['sales_report', /sales report/], ['open_home', /open home|openhome/], ['door_knocking', /door/],
    ['online', /facebook|\bfb\b|trade ?me|instagram|marketplace|messenger|neighbourly|online|website|web ?site|one ?roof|realestate|google|linked ?in|tik ?tok|email/],
    ['referral', /word of mouth|referr?|recommend|told me|mentioned|introduc|passed on/], ['phone', /phone|\brang\b|\bring\b|\bcall|voicemail|\btext/],
    ['community_group', /church|\bclub\b|rotary|\bgym\b|choir|community|school|kindy|\bgroup\b|\bteam\b|sports?/], ['event', /event|expo|\bfair\b|market day|seminar|auction|function|party|bbq/],
    ['relationship', /friend|family|past client|previous client|former client|old client|\bknow\b|colleague|neighbour|relation/], ['spotted', /spotted|drove|driv(e|ing)|walk|\bsaw\b|noticed|\bsign\b|passing|vacant|skip/]];
  const suggest = note => { const t = String(note || '').toLowerCase(); const h = HINTS.find(x => x[1].test(t)); return h ? h[0] : ''; };
  // the leads still to be given a source: a note, no source, not one the sales report made (those say so already), and not one joined to
  // another goal (097), which took its note
  const toSuggest = leads => leads.filter(l => !sourceOf(l) && l.closed_reason !== 'joined' && String(l.came_from || '').trim());

  // a tag as the database keeps it, and as it compares two (crm_tag_clean and crm_tag_fold in 099): nothing unseen, accents one way, any space
  // is one space; then in lower case
  const tagClean = v => String(v || '').replace(/[\u00AD\u200B-\u200F\u202A-\u202E\u2060\u2066-\u2069\uFEFF]/g, '').normalize('NFC').replace(/[\s\u0085]+/g, ' ').trim();
  const tagFold = v => tagClean(v).toLowerCase();

  window.TILES = { SOURCES, SIGNS, STARTS, HOWS, ADDED, TODO, LEAD_BY, PEOPLE_BY, word, leadNone, peopleNone, readBack, panelOn, hasAddress, startOf, isReport, sourceOf, isOpen, findIn, addedIn, homeIs, leadFits, dated, dateOf, dateWord, leadOrder, leadTiles, tileTasks,
    peopleFits, peopleAll, interestOf, peopleOrder, initials, suggest, toSuggest, tagClean, tagFold };
})();
