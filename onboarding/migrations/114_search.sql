-- 114 (provisional until go-live): one search bar (onboarding/SEARCH-PLAN.md). Tim, 28 December 2026, card: "Build it, all as recommended".
-- Written and tested on the local stand-in only (tests/search-build.sh, tests/search-rollback.js). NOT applied.
--
-- Additive and READ ONLY. Five new functions, all `stable`, so none of them can write. No table, index, trigger, policy or grant is added to
-- or changed on anything already here, and no function already here is replaced. Undo: tests/search-undo.sql.
--
--   agent_search(p_q, p_opts)   the one the page calls. Tim only (is_agent). p_opts: { person: id } or { home: id } to look at only that one.
--   search_words(q)             the words typed, each as one pattern: from the start of a word, plain endings off, a street's short forms, a phone
--   search_walk(j)              the words in a section of an appraisal (or a tapped list) that somebody reads, by the names the page uses
--   search_rows()               every line that can be found, with whose it is, what it is, when, and where it opens
--   search_snip(t, rx)          the words round the first place it was found
--
-- WHAT STAYS OUT (Tim's yes to questions 3 and 4). search_rows is the only thing that reads his records for this, so what it doesn't name can't
-- be found: diary_personal (not even that there is one); aml_files, aml_events, the aml_ columns, and any file that is an ID or AML record;
-- an offer's amount, conditions and notes; everything in an agreement but its reference, its people and its address; codes, tokens, hashes,
-- signatures, links, ids and file paths; the wellbeing documents; anything in Removed. A person or a home joined to another is the one kept.
-- agent_directory's, agent_outreach's and the Sales library's own rules are used for what only those pages show.

set local lock_timeout = '5s';

-- ── 1. What was typed ─────────────────────────────────────────────────────────────────────────────
-- One pattern for each word, matched against directory_fold(text). 'pumps' and 'pump' are one; 'street' is 'st' (appraisal_addr_parts' own
-- short forms, as agent_outreach reads them); five digits or more are looked for with the spaces out (search_rows' text has them beside it).
create function public.search_words(p_q text) returns text[] language plpgsql immutable set search_path = public as $$
declare w text; s text; c text; x text; alt text[]; out text[] := '{}'; ws text[]; d text;
  long constant text[] := array['street', 'road', 'avenue', 'crescent', 'place', 'terrace', 'drive', 'lane', 'highway', 'court', 'grove', 'parade', 'square', 'close', 'esplanade', 'boulevard', 'mount', 'heights', 'track', 'saint'];
begin
  -- a phone number and nothing else: one word, however it is spaced
  if btrim(coalesce(p_q, '')) ~ '^[0-9+() .-]+$' and btrim(p_q) !~ '^[0-9]{1,2}[ .-][0-9]{1,2}[ .-](19|20)[0-9]{2}\M' and length(regexp_replace(p_q, '[^0-9]', '', 'g')) >= 5 then ws := array[regexp_replace(p_q, '[^0-9]', '', 'g')];
  else
    -- a phone number typed beside a name: its pieces are one word
    s := p_q;
    for x in select m[1] from regexp_matches(p_q, '([0-9][0-9 ().+-]*[0-9])', 'g') m loop
      d := regexp_replace(x, '[^0-9]', '', 'g'); if d ~ '^(64|0)(2[0-9]{7,9}|[34679][0-9]{7}|[58]0[08][0-9]{5,7})$' and x !~ '^[0-9]{1,2}[ .-][0-9]{1,2}[ .-](19|20)[0-9]{2}\M' then s := replace(s, x, d); end if;   -- (not a date)
    end loop;
    ws := array_remove(string_to_array(public.directory_fold(s), ' '), '');
  end if;
  foreach w in array coalesce(ws, '{}') loop
    if w ~ '^[0-9]{5,}$' then
      d := w; alt := array[d];
      if d ~ '^64[0-9]{5}' then alt := alt || ('0' || substr(d, 3)); elsif d ~ '^0[0-9]{4}' then alt := alt || ('64' || substr(d, 2)); end if;
      out := out || ('(' || array_to_string(alt, '|') || ')'); continue;
    end if;
    s := case when w ~ '^[a-z0-9]+$' then case when w ~ '(ch|sh|x|ss|zz)es$' then left(w, -2) when length(w) > 5 and w ~ 'oes$' then left(w, -2)
      when length(w) > 3 and w ~ '[^sui]s$' then left(w, -1) else w end else regexp_replace(w, '([][\\.^$*+?(){}|-])', '\\\1', 'g') end;
    alt := array[s];
    c := split_part(public.appraisal_addr_parts('1 x ' || w)->>'street', ' ', 2);   -- 103's way
    if c <> '' and w ~ '^[a-z]+$' then
      if c <> w then alt := alt || (c || '\M'); end if;
      foreach x in array long loop
        if x <> w and split_part(public.appraisal_addr_parts('1 x ' || x)->>'street', ' ', 2) = c and not (w = 'street' and x = 'saint') and not (w = 'saint' and x = 'street') then alt := alt || (x || '\M'); end if;
      end loop;
    end if;
    out := out || ('\m(' || array_to_string(alt, '|') || ')');
  end loop;
  return out;
end $$;

-- ── 2. The words somebody reads in a piece of an appraisal ────────────────────────────────────────
-- By name, in reading order, never a dump of keys: ids, kinds, prices, pictures, clips, links and the fee blurb are not in the list, so not read.
create function public.search_walk(j jsonb) returns text language plpgsql immutable set search_path = public as $$
declare k text; o text;
begin
  if j is null then return ''; end if;
  if jsonb_typeof(j) = 'string' then
    return btrim(regexp_replace(regexp_replace(regexp_replace(regexp_replace(j #>> '{}', '\{\{[^}]*\}\}', ' ', 'g'), '\[([^]]*)\]\([^)]*\)', '\1', 'g'), '\m(https?://|www\.)\S+', ' ', 'gi'), '\*+', '', 'g'));
  elsif jsonb_typeof(j) = 'array' then
    return coalesce((select string_agg(t.x, '. ' order by e.n) from jsonb_array_elements(j) with ordinality e(v, n) cross join lateral (select public.search_walk(e.v) x) t where t.x <> ''), '');
  elsif jsonb_typeof(j) = 'object' then
    foreach k in array array['title', 'heading', 'name', 'option', 'what', 'label', 'tagline', 'subtitle', 'wording', 'text', 'paras', 'how', 'suits', 'know', 'who', 'why', 'cost', 'involves', 'tag', 'tags', 'items', 'details', 'rows', 'bars', 'included', 'caption', 'markerLabel', 'trickle', 'tail', 'start', 'signoff', 'choice'] loop
      if j ? k then o := concat_ws('. ', o, nullif(public.search_walk(j->k), '')); end if;
    end loop;
    return coalesce(o, '');
  end if;
  return '';
end $$;

-- ── 3. Every line that can be found ───────────────────────────────────────────────────────────────
--   pid, cid   the home and the person it is about, as filed (agent_search follows a joined one to the one kept)
--   rid        the thing itself, for one with neither: an entry with nobody tagged, a visit not filed yet
--   k, a       what it is, and which one (a room, a question, a heading); w: who else was there [{ id, n }]
--   go         where it opens; {pid} and {cid} are filled in with the one kept. Null: the profile
--   t          its words, best first. All of them together must hold every word typed; the first that holds one is shown
--   n1         an appraisal's own: chain and version, so only the newest that matches is shown
create function public.search_rows() returns table (pid uuid, cid uuid, rid uuid, k text, a text, w jsonb, at timestamptz, go text, private boolean, t text[], grp uuid, ver timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare off_ uuid[] := array(select l.id from public.claude_filings z join public.leads l on l.id::text = z.made->>'lead' where z.kind = 'lead' and z.state = 'undone' and l.status = 'closed' and l.closed_note = 'Undone: Claude had started it');   -- a lead Claude started and he took back (111), unless he has opened it again since
begin
  -- people
  return query select null::uuid, c.id, null::uuid, 'notes'::text, ''::text, null::jsonb, null::timestamptz, null::text, false, array[c.notes, c.summary], null::uuid, null::timestamptz
    from public.crm_contacts c where c.archived_at is null and btrim(concat(c.notes, c.summary)) <> '';
  return query select null::uuid, m.contact_id, null::uuid, 'reach', m.kind, null::jsonb, null::timestamptz, null::text, false, array[m.value], null::uuid, null::timestamptz from public.crm_contact_methods m;
  return query select null::uuid, x.contact_id, null::uuid, 'tag', '', null::jsonb, null::timestamptz, null::text, false, array[g.name], null::uuid, null::timestamptz from public.crm_contact_tags x join public.crm_tags g on g.id = x.tag_id;
  return query select null::uuid, c.id, null::uuid, 'met', coalesce(c.how_met, ''), null::jsonb, c.met_on::timestamp at time zone 'Pacific/Auckland', null::text, false, array[c.how_met_note], null::uuid, null::timestamptz
    from public.crm_contacts c where c.archived_at is null and btrim(coalesce(c.how_met_note, '')) <> '';
  return query select null::uuid, f.contact_id, null::uuid, 'want', '', null::jsonb, null::timestamptz, case when f.lead_id is not null then 'people/{cid}/goals/' || f.lead_id end, false,
      array[f.notes, f.motivation, f.timeframe, array_to_string(f.suburbs, ', '), (select string_agg(e.value #>> '{}', '. ' order by e.key) from jsonb_each(case when jsonb_typeof(f.criteria) = 'object' then f.criteria else '{}'::jsonb end) e where jsonb_typeof(e.value) = 'string' and e.key !~ '(_by|_id)$')], null::uuid, null::timestamptz
    from public.crm_profiles f left join public.leads l on l.id = f.lead_id where l.closed_reason is distinct from 'joined' and (l.id = any (off_)) is not true and (l.property_id is null or not public.property_is_removed(l.property_id));
  -- a person joined to another: any name of theirs the one kept doesn't have, so the old name still finds them
  return query select null::uuid, c.id, null::uuid, 'aka', '', null::jsonb, null::timestamptz, null::text, false, array[public.contact_who(c)], null::uuid, null::timestamptz
    from public.crm_contacts c join public.crm_contacts y on y.id = public.person_kept(c.id) and y.id <> c.id
   where c.archived_at is not null and position(' ' || public.directory_fold(public.contact_who(c)) || ' ' in ' ' || public.directory_fold(concat_ws(' ', y.display_name, y.legal_name, y.preferred_name, y.first_name, y.last_name)) || ' ') = 0;
  -- and a home joined to another, by the address it had (kept in Removed's own row, as the join takes it off the home), if the one kept doesn't say it
  return query select b.id, null::uuid, null::uuid, 'aka', '', null::jsonb, null::timestamptz, null::text, false, array[b.was], null::uuid, null::timestamptz
    from (select p0.id, coalesce(nullif(btrim(p0.address), ''), btrim(s.kept->>'address')) was, public.diary_home_kept(p0.id) y from public.properties p0 left join public.record_shelf s on s.kind = 'property' and s.record_id = p0.id where p0.replaced_by is not null) b
    join public.properties p on p.id = b.y and p.id <> b.id
   where b.was <> '' and exists (select 1 from unnest(public.search_words(b.was)) x where public.directory_fold(p.address) !~ x);

  -- homes (an owner's name is on the home's own name line, so here it is only what that doesn't say)
  return query select x.property_id, null::uuid, null::uuid, 'owner', x.role, null::jsonb, null::timestamptz, null::text, false, array[case when x.role <> 'owner' or (x.contact_id is not null and position(' ' || public.directory_fold(x.legal_name) || ' ' in ' ' || public.directory_fold((select public.contact_who(c) from public.crm_contacts c where c.id = public.person_kept(x.contact_id))) || ' ') = 0) then nullif(btrim(x.legal_name), '') end, case when position(' ' || public.directory_fold(x.pref_name) || ' ' in ' ' || public.directory_fold(x.legal_name) || ' ') = 0 then nullif(btrim(x.pref_name), '') end, x.phone, x.email], null::uuid, null::timestamptz
    from public.property_people x where x.role <> 'former';
  return query select p.id, null::uuid, null::uuid, 'title', '', null::jsonb, null::timestamptz, null::text, false, array[p.owners_on_title], null::uuid, null::timestamptz from public.properties p where btrim(coalesce(p.owners_on_title, '')) <> '';
  -- the facts on its page: the one he chose for each, or the newest where he hasn't
  return query select f.property_id, null::uuid, null::uuid, 'fact', coalesce(pk.label, f.label, ''), null::jsonb, null::timestamptz, null::text, false, array[coalesce(nullif(btrim(f.display), ''), public.search_walk(f.value), '')], null::uuid, null::timestamptz
    from (select distinct on (v.property_id, v.key) v.* from public.property_fact_values v left join public.property_profile c on c.property_id = v.property_id and c.key = v.key
           where v.value is not null and (c.value_id is null or c.value_id = v.id) order by v.property_id, v.key, v.recorded_at desc, v.id desc) f
    left join public.profile_keys pk on pk.key = f.key where f.key !~* '^(aml|id)_';
  return query select r.property_id, null::uuid, r.first_visit_id, 'room', r.label, null::jsonb, r.updated_at, 'properties/{pid}/first-visit/' || v.id || '/rooms', false,
      array[r.notes, public.search_walk(r.features), r.use_now, r.measurements, r.tim_note, r.vendor_view, r.label], null::uuid, null::timestamptz
    from public.property_rooms r left join public.first_visits v on v.id = r.first_visit_id where r.archived_at is null;
  return query select i.property_id, null::uuid, i.id, 'check', e.key, null::jsonb, coalesce(i.updated_at, i.started_at), 'properties/{pid}/inspection/' || i.id, false, array[e.value #>> '{}'], null::uuid, null::timestamptz
    from public.property_inspections i cross join lateral jsonb_each(case when jsonb_typeof(i.notes) = 'object' then i.notes else '{}'::jsonb end) e where jsonb_typeof(e.value) = 'string';
  -- his notes on an address: on its home; on its lead; on the sale it was written beside
  return query with pk as materialized (select p.id, public.sales_prop_key(p.address) key from public.properties p where btrim(p.address) <> '' and not public.property_is_removed(p.id))
    select coalesce(h.id, l.property_id), case when h.id is null and l.property_id is null then l.contact_id end, coalesce(s.id, l.id), 'homenote', n.audience, null::jsonb, n.created_at, case when h.id is null and l.id is not null then 'leads/' || l.id when h.id is null and s.id is not null then 'appraisals/sales/' || s.id end, n.audience = 'private', array[n.body], null::uuid, null::timestamptz
    from public.property_notes n left join public.leads l on l.id = n.lead_id
    left join lateral (select pk.id from pk where pk.key = n.prop_key order by pk.id limit 1) h on true
    left join lateral (select ms.id from public.market_sales ms where h.id is null and l.id is null and (ms.addr_key = n.prop_key or n.prop_key = 'sale:' || ms.id) order by ms.sold_on desc, ms.id limit 1) s on true
   where n.removed_at is null;

  -- leads, for everyone on them and for their home. A lead joined to another is left out: its words went with it (097)
  return query with who as (select l.id, l.contact_id c from public.leads l where l.contact_id is not null union select lp.lead_id, lp.contact_id from public.lead_people lp),
    b as (select l.*, v.pp, v.cc from public.leads l cross join lateral (select l.property_id pp, null::uuid cc where l.property_id is not null union all select null, who.c from who where who.id = l.id
            union all select null, null where l.property_id is null and not exists (select 1 from who where who.id = l.id)) v
          where l.closed_reason is distinct from 'joined' and l.id <> all (off_) and (l.property_id is null or not public.property_is_removed(l.property_id)))
    select b.pp, b.cc, b.id, 'lead', x.a, null::jsonb, b.created_at, case when b.cc is not null then 'people/{cid}/goals/' || b.id else 'leads/' || b.id end, false, x.t, null::uuid, null::timestamptz
      from b cross join lateral (values ('said', array[b.said]), ('notes', array[b.notes]), ('place', array[case when b.pp is null then b.place end]),
        ('told', array[nullif(concat_ws(', ', nullif(btrim(b.told_by), ''), (select public.contact_who(c) from public.crm_contacts c where c.id = b.told_by_contact_id and c.archived_at is null)), '')]),
        ('signs', array[(select string_agg(case s when 'vacant' then 'Looks vacant' when 'skip' then 'Skip out the front' when 'tidy' then 'Tidy-ups' when 'garden' then 'Garden or landscaping' when 'building' then 'Building works' when 'painting' then 'Painting and touch-ups' else initcap(s) end, ', ') from unnest(b.signs) s where s <> 'other')]),
        ('closed', array[b.closed_note])) x(a, t) where btrim(coalesce(x.t[1], '')) <> '';

  -- the Diary: his words, what the entry was about, the chips tapped, his answers, and the newest account he APPROVED. Never what he keeps apart
  return query with e as (select m.id, m.channel, m.occurred_at, m.day_only, m.corrects, m.met, m.summary, m.subject,
        case when exists (select 1 from public.crm_communication_links x where x.communication_id = m.id) then m.id else coalesce(m.corrects, m.id) end tags_of from public.crm_communications m),
    g as (select x.communication_id, x.contact_id c, x.property_id p from public.crm_communication_links x
          union select x.communication_id, lp.contact_id, l.property_id from public.crm_communication_links x join public.leads l on l.id = x.lead_id left join public.lead_people lp on lp.lead_id = l.id
          union select x.communication_id, null, o.property_id from public.crm_communication_links x join public.property_offers o on o.id = x.offer_id),
    v as (select g.communication_id, g.p pp, null::uuid cc from g where g.p is not null union select g.communication_id, null, g.c from g where g.c is not null)
    select v.pp, v.cc, e.id, 'diary', case when e.corrects is not null then 'correction' when e.channel = 'other' and btrim(coalesce(e.met->>'how', '')) <> '' then '=' || (e.met->>'how') else e.channel end,
      (select jsonb_agg(distinct jsonb_build_object('id', ct.id, 'n', public.contact_who(ct))) from g join public.crm_contacts ct on ct.id = public.person_kept(g.c) where g.communication_id = e.tags_of and ct.archived_at is null),
      e.occurred_at, 'diary/' || coalesce(e.corrects, e.id), false,
      array[e.summary, e.subject, nullif(concat_ws(', ', e.met->>'who', public.search_walk(e.met->'sit'), e.met->>'place', e.met->>'street', e.met->>'how'), ''),
        (select string_agg(q.answer, E'\n' order by q.at, q.n) from public.diary_answers q where q.communication_id = e.id and q.answer <> ''),
        (select q.body from public.diary_accounts q where q.communication_id = e.id and q.approved_at is not null order by q.version desc limit 1)], null::uuid, null::timestamptz
    from e left join v on v.communication_id = e.tags_of;

  -- a note Claude filed for him (111), while it stands: under whoever it is about. One he took back is not read
  return query with f as (select z.id, z.at, z.words, z.tags from public.claude_filings z where z.kind = 'note' and z.state = 'in' and btrim(z.words) <> ''),
    g as (select f.id, e.v->>'kind' kd, public.diary_uuid(e.v->>'id') i from f cross join lateral jsonb_array_elements(case when jsonb_typeof(f.tags) = 'array' then f.tags else '[]'::jsonb end) e(v)),
    v as (select g.id, g.i pp, null::uuid cc from g where g.kd = 'property' and g.i is not null union select g.id, null, g.i from g where g.kd = 'person' and g.i is not null
          union select g.id, l.property_id, null from g join public.leads l on l.id = g.i where g.kd = 'lead' and l.id <> all (off_) and l.property_id is not null
          union select g.id, null, l.contact_id from g join public.leads l on l.id = g.i where g.kd = 'lead' and l.id <> all (off_) and l.contact_id is not null
          union select g.id, null, lp.contact_id from g join public.lead_people lp on lp.lead_id = g.i where g.kd = 'lead' and lp.lead_id <> all (off_))
    select v.pp, v.cc, f.id, 'claude', '', null::jsonb, f.at, null::text, false, array[f.words], null::uuid, null::timestamptz from f join v on v.id = f.id;

  -- the first visit's notes, and what was asked and answered: on a visit, on the forms sellers fill in, and Your priorities
  return query select v.property_id, null::uuid, v.id, 'visit', x.a, null::jsonb, v.started_at, 'properties/{pid}/first-visit/' || v.id, false, array[x.t], null::uuid, null::timestamptz
    from public.first_visits v cross join lateral (values ('notes', v.notes), ('next', v.next_note)) x(a, t) where btrim(coalesce(x.t, '')) <> '';
  return query select v.pp, v.cc, x.source_ref, 'answer:' || x.source, coalesce(nullif(x.value->>'q', ''), q.text, ''), null::jsonb, x.answered_at,
      case x.source when 'first_visit' then (select 'properties/' || case when v.pp is null then public.diary_home_kept(f.property_id)::text else '{pid}' end || '/first-visit/' || f.id from public.first_visits f where f.id = x.source_ref)
        when 'questionnaire' then (select 'properties/' || case when x.property_id = r.property_id and v.pp is not null then '{pid}' else r.property_id::text end || '/appraisal/' || r.id from public.prelistings r where r.id = x.source_ref and r.property_id is not null)
        when 'appraisal_priorities' then (select 'appraisals/' || s.appraisal_id from public.appraisal_priorities r join public.appraisal_snapshots s on s.id = r.snapshot_id where r.id = x.source_ref) end,
      x.question_key = 'client_heart', array[case when x.source = 'appraisal_priorities' then nullif(concat_ws('. ', x.value->>'choice', x.value->>'text'), '') else public.search_walk(x.value) end], null::uuid, null::timestamptz
    from public.qa_answers x left join public.qa_questions q on q.key = x.question_key
    cross join lateral (select x.property_id pp, null::uuid cc where x.property_id is not null union all select null, x.contact_id where x.contact_id is not null) v
   where x.property_id is null or not public.property_is_removed(x.property_id) or v.pp is not null;

  -- next steps, to do and done
  return query with b as (select t0.id, t0.title, t0.notes, t0.due_at, t0.done_at, coalesce(t0.property_id, l.property_id) p, t0.contact_id c, t0.lead_id, t0.communication_id m from public.crm_tasks t0 left join public.leads l on l.id = t0.lead_id where l.closed_reason is distinct from 'joined' and (l.id = any (off_)) is not true),
    v as (select b.id, b.p pp, null::uuid cc from b where b.p is not null union select b.id, null, b.c from b where b.c is not null union select b.id, null, lp.contact_id from b join public.lead_people lp on lp.lead_id = b.lead_id
          union select b.id, null, l.contact_id from b join public.leads l on l.id = b.lead_id where l.contact_id is not null
          union select b.id, x.property_id, null from b join public.crm_communication_links x on x.communication_id = b.m where b.p is null and b.c is null and b.lead_id is null and x.property_id is not null
          union select b.id, null, x.contact_id from b join public.crm_communication_links x on x.communication_id = b.m where b.p is null and b.c is null and b.lead_id is null and x.contact_id is not null)
    select v.pp, v.cc, b.id, 'step', case when b.done_at is null then 'todo' else 'done' end, null::jsonb, coalesce(b.done_at, b.due_at), case when v.id is null then case when b.lead_id is not null then 'leads/' || b.lead_id when b.m is not null then 'diary/' || b.m end end, false, array[b.title, b.notes], null::uuid, null::timestamptz
      from b left join v on v.id = b.id where b.p is null or not public.property_is_removed(b.p) or v.pp is not null;

  -- appraisals: the words somebody reads, his comparables, and his own pricing notes (private). One in Removed is not read
  return query with av as (select x.id, x.property_id, x.title, x.address, x.prepared_for, x.sections, x.fields, x.private_notes, coalesce(x.updated_at, x.created_at) at, public.ap_pri_chain(x.id) ch, x.created_at made from public.appraisal_views x
        where not exists (select 1 from public.record_shelf s where s.kind = 'appraisal' and s.record_id = x.id and s.state = 'removed')),
    sec as (select av.id, e.s, e.n, (count(*) filter (where e.s->>'type' = 'heading') over (partition by av.id order by e.n)) h from av cross join lateral jsonb_array_elements(case when jsonb_typeof(av.sections) = 'array' then av.sections else '[]'::jsonb end) with ordinality e(s, n)),
    txt as (select sec.id, sec.n, case when sec.s->>'type' in ('panel', 'campaign', 'wave') and btrim(coalesce(sec.s->>'title', '')) <> '' then sec.s->>'title' else first_value(case when sec.s->>'type' = 'heading' then sec.s->>'text' end) over (partition by sec.id, sec.h order by sec.n) end h, public.search_walk(sec.s) t
              from sec where coalesce(sec.s->>'type', '') not in ('video', 'pvideo', 'reviews'))
    select av.property_id, null::uuid, av.id, 'appraisal', x.h, null::jsonb, av.at, 'appraisals/' || av.id, false, array[x.t], av.ch, av.made
      from av cross join lateral (select -1::bigint n, '' h, concat_ws(', ', nullif(btrim(av.title), ''), 'for ' || nullif(btrim(av.prepared_for), ''), nullif(btrim(av.address), '')) t
        union all select 0, 'Sale method', concat_ws('. ', av.fields->'method'->>'name', public.search_walk(av.fields->'method'->'text'))
        union all select 0, 'The options', public.search_walk(av.fields->'ranges') union all select txt.n, coalesce(public.search_walk(to_jsonb(txt.h)), ''), txt.t from txt where txt.id = av.id) x where x.t <> ''
    union all select av.property_id, null, av.id, 'pricing', '', null::jsonb, av.at, 'appraisals/' || av.id, true, array[av.private_notes], av.ch, av.made from av where btrim(coalesce(av.private_notes, '')) <> ''
    union all select av.property_id, null, av.id, 'comp', c.address, null::jsonb, av.at, 'appraisals/' || av.id || '/comps', false, array[c.compare_text, c.ad_text, concat_ws(', ', nullif(c.address, ''), nullif(c.suburb, ''))], av.ch, av.made from av join public.appraisal_comps c on c.appraisal_id = av.id
    union all select av.property_id, null, av.id, 'comppricing', c.address, null::jsonb, av.at, 'appraisals/' || av.id || '/comps', true, array[c.private_note], av.ch, av.made from av join public.appraisal_comps c on c.appraisal_id = av.id where btrim(coalesce(c.private_note, '')) <> '';

  -- files, by their title or name. An ID, an AML record, or anything filed as one or named like one, never; nor an offer's file, whose name can say how much
  return query select d.property_id, case when d.property_id is null then d.contact_id end, d.id, 'file', d.kind, null::jsonb, d.created_at, case when d.property_id is not null then 'properties/{pid}/documents' end, false, array[d.title, d.name], null::uuid, null::timestamptz
    from public.property_documents d where d.archived_at is null and coalesce(d.kind, '') <> 'Offer'
      -- (words run together, as phones and scanners name files, are taken apart first: photoID, AMLform, ID2)
      and regexp_replace(regexp_replace(regexp_replace(concat_ws(' ', d.kind, d.title, d.name), '([[:lower:]])([[:upper:]])', '\1 \2', 'g'), '([[:upper:]])([[:upper:]][[:lower:]])', '\1 \2', 'g'), '[^[:alpha:]]+', ' ', 'g')
        !~* '(\m(aml|cdd|i ?ds?|identity|identification|(customer|client) due diligence)\M|\m(aml|cdd)|photo ?id|id ?card|birth ?cert|proof ?of ?address|driver ?s? ?lic|passport|licen[cs]e)'
      and concat_ws(' ', d.title, d.name) !~ '(AML|CDD|(^|[^A-Z])ID([^A-Z]|$))'
      and not (concat_ws(' ', d.title, d.name) ~* 'offer' and concat_ws(' ', d.title, d.name) ~ '[0-9]');
  -- an offer by who it is from or the address, and nothing else about it
  return query select o.property_id, null::uuid, o.id, 'offer', '', null::jsonb, o.received_at, 'properties/{pid}/offers/' || o.id, false,
      array['Offer from ' || coalesce(nullif((select string_agg(btrim(concat_ws(' ', b->>'first', b->>'last')), ' and ' order by n) from jsonb_array_elements(case when jsonb_typeof(o.submission->'purchasers') = 'array' then o.submission->'purchasers' else '[]'::jsonb end) with ordinality u(b, n)
          where btrim(concat_ws(' ', b->>'first', b->>'last')) <> ''), ''), nullif(btrim(o.buyer_ref), ''), 'a buyer'), nullif(btrim(o.submission->>'entity'), ''), p.address], null::uuid, null::timestamptz
    from public.property_offers o join public.properties p on p.id = o.property_id;
  -- an agreement by its reference, its people or its address, and nothing else in it
  return query with ap as (select x.agreement_id, string_agg(coalesce(nullif(btrim(x.legal_name), ''), btrim(x.pref_name)), ' and ' order by x.position) names from public.agreement_people x group by x.agreement_id)
    select v.pp, v.cc, g.id, 'agreement', coalesce(g.ref, ''), null::jsonb, g.created_at, case when g.property_id is not null then 'properties/' || case when v.pp is not null then '{pid}' else public.diary_home_kept(g.property_id)::text end || '/agreement/' || g.id end, false,
      array[nullif(concat_ws(', ', ap.names, g.address), ''), g.ref, (select string_agg(x.pref_name, ' ') from public.agreement_people x where x.agreement_id = g.id)], null::uuid, null::timestamptz
    from public.agreements g left join ap on ap.agreement_id = g.id
    cross join lateral (select g.property_id pp, null::uuid cc where g.property_id is not null union all select distinct null::uuid, x.contact_id from public.agreement_people x where x.agreement_id = g.id and x.contact_id is not null) v
   where g.property_id is null or not public.property_is_removed(public.diary_home_kept(g.property_id));
end $$;

-- ── 4. The words round where it was found: about 220 letters, cut between words ────────────────────
create function public.search_snip(p_t text, p_rx text[]) returns text language plpgsql immutable set search_path = public as $$
declare t text := btrim(regexp_replace(normalize(coalesce(p_t, ''), NFC), '\s+', ' ', 'g')); f text; r text; i int; at int[] := '{}'; best int := 1; n int := 0; m int; a int; b int;
begin
  if length(t) <= 240 then return t; end if;
  f := translate(lower(regexp_replace(normalize(t, NFD), U&'[\0300-\036F]', '', 'g')), U&'\2018\2019', '''''');   -- one letter for one, so a place in it is the same place in t
  -- obrien finds O'Brien, as directory_fold does
  foreach r in array p_rx loop
    if r !~ '^\\m' then r := regexp_replace(r, '([0-9])(?=[0-9])', '\1[ ().+-]*', 'g'); end if;   -- a phone, however it is spaced
    i := regexp_instr(f, regexp_replace(r, '([a-z])(?=[a-z])', '\1''?', 'g')); if i > 0 then at := at || i; end if; end loop;
  foreach i in array at loop select count(*) into m from unnest(at) x where x between i and i + 160; if m > n then n := m; best := i; end if; end loop;
  a := greatest(1, best - 60); b := least(length(t), a + 220);
  if a > 1 then i := position(' ' in substr(t, a, 30)); if i > 0 and a + i <= best then a := a + i; end if; end if;
  if b < length(t) then i := position(' ' in reverse(substr(t, b - 30, 31))); if i > 0 then b := b - i; end if; end if;
  return case when a > 1 then '...' else '' end || btrim(substr(t, a, b - a + 1)) || case when b < length(t) then '...' else '' end;
end $$;

-- ── 5. The search ─────────────────────────────────────────────────────────────────────────────────
-- { q, only: null | { k, id, name }, total: { h, p, o }, found: [{ k: h home | p person | o neither yet, id, name, sub, stage, to, top, n, lines:
--   [{ k, a, w, at, to, private, t }] }], people: { n, rows: [{ list, id, name, sub, top }] }, also: { letters, sales } }
create function public.agent_search(p_q text, p_opts jsonb default '{}'::jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o jsonb := case when jsonb_typeof(p_opts) = 'object' then p_opts else '{}'::jsonb end; rx text[]; ho uuid := public.diary_uuid(p_opts->>'home'); pe uuid := public.diary_uuid(p_opts->>'person'); one boolean; dg boolean; res jsonb; tot jsonb; law jsonb := null; also jsonb := null; onl jsonb := null; q text; qf text; nl int; ns int; each_ int; cap int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_q, '')) > 200 then raise exception 'That search is too long'; end if;
  if p_opts <> '{}'::jsonb and (jsonb_typeof(p_opts) <> 'object' or exists (select 1 from jsonb_object_keys(o) z where z not in ('home', 'person'))) then raise exception 'Choose who or where from the list'; end if;
  if (o ? 'home' and ho is null) or (o ? 'person' and pe is null) or (ho is not null and pe is not null) then raise exception 'Choose who or where from the list'; end if;   -- never everyone's by mistake
  one := ho is not null or pe is not null; ho := public.diary_home_kept(ho); if pe is not null then pe := public.person_kept(pe); end if;
  each_ := case when one then 60 else 12 end; cap := 30;
  if length(replace(public.directory_fold(p_q), ' ', '')) < 2 then return jsonb_build_object('q', coalesce(p_q, ''), 'only', null, 'total', jsonb_build_object('h', 0, 'p', 0, 'o', 0), 'found', '[]'::jsonb, 'people', jsonb_build_object('n', 0, 'rows', '[]'::jsonb), 'also', jsonb_build_object('letters', 0, 'sales', 0)); end if;
  rx := public.search_words(p_q); dg := exists (select 1 from unnest(rx) r where r !~ '^\\m');   -- a phone number is in there

  with recursive
  -- each home and person as filed, and the one kept in its place. x: it is in Removed, and not joined to one that isn't
  hm as materialized (select p.id, y.id kept, public.property_is_removed(y.id) x from public.properties p join public.properties y on y.id = public.diary_home_kept(p.id)),
  pm as materialized (select c.id, y.id kept, y.archived_at is not null
      or (not exists (select 1 from public.crm_communication_links z join public.crm_communications m on m.id = z.communication_id where z.contact_id = y.id and m.met is not null)   -- the People list's own rule (101)
          and exists (select 1 from public.person_links z where z.contact_id = y.id) and not exists (select 1 from public.person_links z where z.contact_id = y.id and (z.property_id is null or not public.property_is_removed(z.property_id)))) x
      from public.crm_contacts c join public.crm_contacts y on y.id = case when c.archived_at is null then c.id else public.person_kept(c.id) end),
  own as materialized (select z.p, string_agg(z.n, ', ' order by z.o, z.n) names from (select q0.p, q0.n, min(q0.o) o from (
        select hm.kept p, public.contact_who(c) n, 1 o from public.crm_property_links x join hm on hm.id = x.property_id join pm on pm.id = x.contact_id and not pm.x join public.crm_contacts c on c.id = pm.kept where x.is_current and x.role in ('owner', 'vendor')
        union all select hm.kept, coalesce(nullif(btrim(x.legal_name), ''), btrim(x.pref_name)), 2 from public.property_people x join hm on hm.id = x.property_id where x.role = 'owner' and (x.contact_id is null or not exists (select 1 from public.crm_property_links y where y.contact_id = x.contact_id and y.property_id = x.property_id and y.is_current and y.role in ('owner', 'vendor')))) q0
      where q0.n <> '' group by q0.p, q0.n) z group by z.p),
  prof as materialized (
    select 'h' k, p.id, btrim(p.address) name, coalesce(own.names, '') sub, p.stage, 'properties/' || p.id go, public.directory_fold(p.address) nf, public.directory_fold(p.address || ' ' || coalesce(own.names, '')) f
      from hm join public.properties p on p.id = hm.id and hm.kept = hm.id and not hm.x left join own on own.p = p.id where btrim(coalesce(p.address, '')) <> '' and (ho is null and pe is null or p.id = ho)
    union all select 'p', c.id, public.contact_who(c), s.sub, null, 'people/' || c.id, s.nf, s.nf || ' ' || public.directory_fold(s.sub)
      from pm join public.crm_contacts c on c.id = pm.id and pm.kept = pm.id and not pm.x
      cross join lateral (select concat_ws(' · ', nullif(btrim(c.organisation_name), ''), coalesce(
            (select 'Owns ' || min(p.address) from public.crm_property_links x join hm on hm.id = x.property_id and not hm.x join public.properties p on p.id = hm.kept where x.contact_id = c.id and x.is_current and x.role in ('owner', 'vendor') and btrim(p.address) <> ''),
            (select case l.kind when 'buyer' then 'Buying' else 'Lead' end || coalesce(', ' || nullif(btrim(l.place), ''), '') from public.leads l where l.status = 'open' and (l.contact_id = c.id or exists (select 1 from public.lead_people lp where lp.lead_id = l.id and lp.contact_id = c.id)) and (l.property_id is null or not public.property_is_removed(l.property_id)) order by l.created_at desc limit 1))) sub,
          public.directory_fold(concat_ws(' ', c.display_name, c.legal_name, c.preferred_name, c.first_name, c.last_name)) nf) s
     where ho is null and pe is null or c.id = pe),
  -- every line, on the profile it belongs to. One about a home in Removed goes with it, but for an entry in his Diary, which is also about its people
  raw as materialized (select r.*, hm.kept hk, pm.kept pk, hm.x hx, pm.x px from public.search_rows() r left join hm on hm.id = r.pid left join pm on pm.id = r.cid),
  ln as materialized (
    select row_number() over () i, l.*, public.directory_fold(array_to_string(l.t, ' ', '')) || case when dg and l.t::text ~ '[0-9]' then ' ' || regexp_replace(array_to_string(l.t, ' | ', ''), '([0-9)])[ ().-]+(?=[0-9(])|\+', '\1', 'g') else '' end f
      from (select 'h' pk_, raw.hk id, raw.* from raw where raw.pid is not null and not raw.hx
        union all select 'p', raw.pk, raw.* from raw where raw.pid is null and raw.cid is not null and not raw.px
        union all select 'o', raw.rid, raw.* from raw where raw.pid is null and raw.cid is null and raw.rid is not null and raw.go is not null) l
     where not one or l.id = coalesce(ho, pe) and l.pk_ = case when ho is not null then 'h' else 'p' end),
  -- a line about a place with no address yet has no page of its own: it stands by itself, unless a person has it too
  ln2 as (select ln.i, ln.k, ln.a, ln.w, ln.at, ln.private, ln.t, ln.grp, ln.ver, ln.rid, ln.hk, ln.pk, ln.f, case when ln.pk_ = 'h' and prof.id is null then replace(ln.go, 'properties/{pid}/first-visit/', 'processes/first-visit/') else ln.go end go, case when ln.pk_ = 'h' and prof.id is null then 'o' else ln.pk_ end g, case when ln.pk_ = 'h' and prof.id is null then ln.rid else ln.id end gid, prof.f pf
      from ln left join prof on prof.k = ln.pk_ and prof.id = ln.id
     where prof.id is not null or ln.pk_ = 'o' or (ln.pk_ = 'h' and not one and ln.rid is not null and ln.go is not null and (position('{pid}' in ln.go) = 0 or ln.go ~ '/first-visit/') and not exists (select 1 from ln z where z.pk_ = 'p' and z.rid = ln.rid and z.k = ln.k))),
  hit as materialized (select x.*, row_number() over (partition by x.g, x.gid, x.k, x.a, x.f, x.at order by x.i) dup from ln2 x
     where x.f ~ any (rx) and not exists (select 1 from unnest(rx) r where not (x.f ~ r or coalesce(x.pf, '') ~ r))),
  -- an appraisal with several versions: the newest that has it, and its own words once
  ver as (select h.*, first_value(h.rid) over (partition by h.g, h.gid, h.grp order by h.ver desc, h.rid) newest, row_number() over (partition by h.g, h.gid, h.rid, case when h.k = 'appraisal' then 0 else h.i end order by h.i) sec from hit h where h.dup = 1),
  lines as (select v.*, row_number() over (partition by v.g, v.gid order by v.k = 'agreement' or v.k = 'offer', v.at desc nulls last, v.i) rn, count(*) over (partition by v.g, v.gid) n from ver v where v.grp is null or (v.rid = v.newest and v.sec = 1)),
  best as (select l.g, l.gid, max(l.n) n, max(least(l.at, now())) at from lines l group by l.g, l.gid),
  who as (select prof.k, prof.id, prof.name, prof.sub, prof.stage, prof.go, coalesce(best.n, 0) n, best.at, not exists (select 1 from unnest(rx) r where not prof.nf ~ r) top, best.gid is null and exists (select 1 from unnest(rx) r where not prof.f ~ r) miss
            from prof left join best on best.g = prof.k and best.gid = prof.id
          union all select 'o', best.gid, '', '', null, null, best.n, best.at, false, false from best where best.g = 'o'),
  sorted as (select w.*, row_number() over (partition by w.k order by w.top desc, position(public.directory_fold(p_q) || ' ' in public.directory_fold(w.name) || ' ') = 1 and w.top desc, w.at desc nulls last, w.name, w.id) o, count(*) over (partition by w.k) tot from who w where not w.miss)
  select coalesce(jsonb_agg(jsonb_build_object('k', s.k, 'id', s.id, 'name', s.name, 'sub', s.sub, 'stage', s.stage, 'to', s.go, 'top', s.top, 'n', s.n,
      'lines', (select coalesce(jsonb_agg(jsonb_build_object('k', l.k, 'a', l.a, 'at', l.at, 'private', l.private, 'to', coalesce(replace(replace(l.go, '{pid}', coalesce(l.hk::text, '')), '{cid}', coalesce(l.pk::text, '')), s.go),
            'w', (select jsonb_agg(e.v->>'n' order by e.v->>'n') from jsonb_array_elements(coalesce(l.w, '[]'::jsonb)) e(v) where e.v->>'id' <> s.id::text),
            't', public.search_snip((select u.x from unnest(l.t) with ordinality u(x, n) where btrim(coalesce(u.x, '')) <> '' order by (select count(*) from unnest(rx) r where public.directory_fold(u.x) ~ r or (r !~ '^\\m' and regexp_replace(u.x, '[^0-9]', '', 'g') ~ r)) desc, u.n limit 1), rx)) order by l.rn), '[]'::jsonb)
          from lines l where l.g = s.k and l.gid = s.id and l.rn <= each_)) order by s.k, s.o) filter (where s.o <= cap), '[]'::jsonb),
    jsonb_build_object('h', coalesce(max(s.tot) filter (where s.k = 'h'), 0), 'p', coalesce(max(s.tot) filter (where s.k = 'p'), 0), 'o', coalesce(max(s.tot) filter (where s.k = 'o'), 0))
    into res, tot from sorted s;

  if one then
    if ho is not null then select jsonb_build_object('k', 'h', 'id', p.id, 'name', p.address) into onl from public.properties p where p.id = ho and not public.property_is_removed(p.id);
    else select jsonb_build_object('k', 'p', 'id', c.id, 'name', public.contact_who(c)) into onl from public.crm_contacts c where c.id = pe and c.archived_at is null; end if;
    return jsonb_build_object('q', p_q, 'only', onl, 'total', tot, 'found', case when onl is null then '[]'::jsonb else res end);
  end if;

  -- lawyers and agents still on the registers, with his corrections (081's own readers)
  with d as (select 'lawyers' list, x.id, x.name, x.firm sub, x.phone from public.directory_lawyers_read(false) x union all select 'agents', x.id, x.name, concat_ws(', ', nullif(x.agency, ''), nullif(x.office, '')), '' from public.directory_licensees_read(false) x),
  m as (select d.*, not exists (select 1 from unnest(rx) r where not public.directory_fold(d.name) ~ r) top from d where not exists (select 1 from unnest(rx) r where not public.directory_fold(d.name || ' ' || d.sub) || ' ' || regexp_replace(d.phone, '[^0-9]', '', 'g') ~ r)),
  z as (select m.*, row_number() over (order by m.top desc, m.name, m.id) o from m)
  select jsonb_build_object('n', count(*), 'rows', coalesce(jsonb_agg(jsonb_build_object('list', z.list, 'id', z.id, 'name', z.name, 'sub', z.sub, 'top', z.top) order by z.o) filter (where z.o <= 20), '[]'::jsonb)) into law from z;

  -- how many each of these pages finds with the very same words, by the page's own rule. (The Sales library's own function costs a second)
  nl := coalesce((public.agent_outreach(p_q, '{"limit": 1}'::jsonb)->>'total')::int, 0);
  q := lower(btrim(p_q)); if q ~ '\m(st\.?|saint)\s' then qf := regexp_replace(q, '\m(st\.?|saint)\s+', 'saint ', 'g'); end if;
  with c as (select sc.* from public.sale_corrections sc where sc.cleared_at is null and sc.field in ('address', 'suburb')),
  s as (select lower(coalesce(case when f.a is null then ms.address else f.a #>> '{}' end, '') || ' ' || coalesce(f.s #>> '{}', ms.suburb)) v from public.market_sales ms
    left join lateral (select (array_agg(z.value) filter (where z.field = 'address'))[1] a, (array_agg(z.value) filter (where z.field = 'suburb'))[1] s from (select distinct on (c.field) c.field, c.value from c
        where c.sale_id = ms.id or (c.sale_id is null and c.prop_key = coalesce(ms.addr_key, 'sale:' || ms.id) and c.sold_on <= ms.sold_on) order by c.field, (c.sale_id is null), c.sold_on desc, c.set_at desc, c.id) z) f on true)
  select count(*) into ns from s where position(q in s.v) > 0 or (qf is not null and position(qf in regexp_replace(s.v, '\m(st\.?|saint)\s+', 'saint ', 'g')) > 0);
  return jsonb_build_object('q', p_q, 'only', null, 'total', tot, 'found', res, 'people', law, 'also', jsonb_build_object('letters', nl, 'sales', ns));
end $$;

-- ── 6. Who may call what: the one function, by someone signed in (it asks is_agent itself). The rest, nobody ────────────────────────
do $x$ declare f text; begin
  foreach f in array array['search_words(text)', 'search_walk(jsonb)', 'search_rows()', 'search_snip(text,text[])', 'agent_search(text,jsonb)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f);
  end loop;
end $x$;
grant execute on function public.agent_search(text, jsonb) to authenticated;
