// The Lead tag (105; Tim, 25 December 2026: "Leads tab is just a filter for people or properties that have the lead tag"): who and what carries
// it, the tiles on Leads, and where a goal's old address lands. Rules only: no page, no database, no storage. The tag is worked out each time
// from what the database already keeps, never saved, so it can't disagree with it.
//   a goal: { id, kind, status, became_file_at, closed_reason, property_id, profile_only, contact_id, name, relationship, people: [{ contact_id, name, relationship, connect_first, archived }] }
(function () {
  const isOpen = l => !!l && l.status === 'open';
  // everyone on a goal, the one to connect with first in front; an answer without people has only its main person
  const peopleOf = l => { const list = Array.isArray(l.people) && l.people.length ? l.people : l.contact_id ? [{ contact_id: l.contact_id, name: l.name, relationship: l.relationship, connect_first: true }] : [];
    return list.filter(x => x && x.contact_id && !x.archived).slice().sort((a, b) => (b.connect_first ? 1 : 0) - (a.connect_first ? 1 : 0)); };
  // a person: on while they are a lead (only "I've connected" ends that) with a goal open. A goal whose home became a file still counts
  const personTagged = (p, goals) => !!p && !p.archived && p.relationship === 'lead' && (goals || []).some(isOpen);
  // a lead whose goals are all closed: off Leads, still in People, never called a contact
  const notConnected = (p, goals) => !!p && !p.archived && p.relationship === 'lead' && !(goals || []).some(isOpen);
  // a home: on while a selling goal is open on it and it is not a file. Connecting with its owner changes nothing here
  const goalTagsHome = l => isOpen(l) && l.kind === 'seller' && !l.became_file_at && !!l.property_id && l.profile_only !== false;
  const homeTagged = goals => (goals || []).some(goalTagsHome);
  // whose tile an open goal is on: the first person on it who carries the tag
  const holder = l => isOpen(l) ? peopleOf(l).find(x => x.relationship === 'lead') || null : null;

  // Leads, one tile each. show 'open' (tagged now), 'closed' or 'all'. A goal is on its tagged person's tile; with none, on its home's; a buyer
  // nobody has named yet is kept as 'who', so Tim can say who it is. A known buyer, or a file whose owners are all contacts, is on no tile
  function tiles(leads, show) { const by = new Map(), put = (key, kind, id, name, l, tagged) => { let t = by.get(key); if (!t) { t = { key, kind, id, name: name || '', tagged, goals: [] }; by.set(key, t); } t.tagged = t.tagged || tagged; t.goals.push(l); };
    (leads || []).forEach(l => { if (l && l.closed_reason === 'joined') return;   // joined to another goal (097), which is here
      const open = isOpen(l); if (show !== 'all' && open !== (show !== 'closed')) return;
      if (open) { const h = holder(l); if (h) return put('p:' + h.contact_id, 'person', h.contact_id, h.name, l, true); if (goalTagsHome(l)) return put('h:' + l.property_id, 'home', l.property_id, l.address || l.place, l, true);
        if (!peopleOf(l).length && !l.property_id) put('w:' + l.id, 'who', l.id, '', l, true); return; }
      const f = peopleOf(l)[0]; if (f) return put('p:' + f.contact_id, 'person', f.contact_id, f.name, l, false); if (l.property_id) return put('h:' + l.property_id, 'home', l.property_id, l.address || l.place, l, false); put('w:' + l.id, 'who', l.id, '', l, false); });
    return [...by.values()].map(t => { t.goals.sort((a, b) => (isOpen(b) ? 1 : 0) - (isOpen(a) ? 1 : 0)); t.more = t.goals.length - 1;
      const seen = new Set([t.id]); t.with = t.goals.flatMap(peopleOf).filter(x => !seen.has(x.contact_id) && seen.add(x.contact_id)).map(x => ({ id: x.contact_id, name: x.name || '' })); return t; }); }

  // the goals Leads lists, each told whose tile it is on (l.at): an open one is there while its person or its home carries the tag, a closed one is
  // there to look back at. filed: the homes on the page as property files already, whose own tile says it
  function listed(leads, filed) { const has = filed || new Set(), out = [];
    (leads || []).forEach(l => { if (l.home) return out.push(l); let [t] = tiles([l], 'all');
      if (!t && isOpen(l) && l.became_file_at && l.closed_reason !== 'joined') [t] = tiles([Object.assign({}, l, { status: 'closed' })], 'closed');   // now a property file: still among the closed, to look back at
      if (!t) return;
      const p = t.kind === 'person' ? peopleOf(l).find(x => x.contact_id === t.id) : null;
      const held = !!holder(l) && !!l.became_file_at && !has.has(l.property_id);   // no dot on the map: its home is past being a lead
      out.push(Object.assign(l, held ? { pk: '' } : {}, { held, at: { key: t.key, cid: p ? p.contact_id : null, name: p ? p.name || '' : '', rel: p ? p.relationship : null, to: tileTo(t) } })); });
    return out; }

  // where a tile opens, and where leads/<id> lands now: the person at that goal, else the home, else the page that asks who it is
  const tileTo = t => t.kind === 'person' ? 'people/' + t.id + '/goals/' + t.goals[0].id : t.kind === 'home' ? 'properties/' + t.id : 'leads/' + t.id;
  const goalTo = l => { const p = holder(l) || peopleOf(l)[0]; return p ? 'people/' + p.contact_id + '/goals/' + l.id : l.property_id ? 'properties/' + l.property_id : 'leads/' + l.id; };
  window.LTAG = { isOpen, peopleOf, personTagged, notConnected, goalTagsHome, homeTagged, holder, tiles, listed, tileTo, goalTo };
})();
