set local statement_timeout = '60s';
-- The rollback test for 114 (one search bar). Built into one block by search-rollback.js; raises at the end, so nothing is kept.
-- Every place that is searched has one made-up word of its own planted in it (qz...), and so has every place that is not. All names are made up.
do $t$
declare out text := ''; good int := 0; bad int := 0; agent text; j jsonb; j2 jsonb; x text; r record; n0 bigint; n1 bigint; t0 timestamptz; part int; parts int; ldu uuid; ldr uuid; fu uuid; hj uuid;
  h1 uuid; h2 uuid; hgone uuid; hold uuid; hblank uuid; p1 uuid; p2 uuid; pold uuid; parch uuid; pgone uuid; ld uuid; ld2 uuid; ld3 uuid; ldj uuid; e1 uuid; e2 uuid; e3 uuid; e4 uuid; e5 uuid; v1 uuid := gen_random_uuid(); v2 uuid := gen_random_uuid(); ins uuid; pre uuid;
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; ag uuid; ofr uuid; tg uuid; sl uuid; law uuid; lic uuid; fv uuid; ag2 uuid; rm uuid := gen_random_uuid();
begin
  -- in pieces, for live, where the whole of it is too slow for one go: `set local qz.part = '3/8'` before this block runs the third of eight
  -- (every place and everything left out shared over the first six, how words match in the seventh, the rest in the eighth). Unset: all of it.
  parts := coalesce(nullif(split_part(current_setting('qz.part', true), '/', 2), '')::int, 1); part := coalesce(nullif(split_part(current_setting('qz.part', true), '/', 1), '')::int, 1);
  if parts not in (1, 8) or part not between 1 and parts then raise exception 'qz.part is not a piece of eight'; end if;
  set local lock_timeout = '5s';

create function public.search_words(p_q text) returns text[] language plpgsql immutable set search_path = public as $$
declare w text; s text; c text; x text; alt text[]; out text[] := '{}'; ws text[]; d text;
  long constant text[] := array['street', 'road', 'avenue', 'crescent', 'place', 'terrace', 'drive', 'lane', 'highway', 'court', 'grove', 'parade', 'square', 'close', 'esplanade', 'boulevard', 'mount', 'heights', 'track', 'saint'];
begin
  if btrim(coalesce(p_q, '')) ~ '^[0-9+() .-]+$' and btrim(p_q) !~ '^[0-9]{1,2}[ .-][0-9]{1,2}[ .-](19|20)[0-9]{2}\M' and length(regexp_replace(p_q, '[^0-9]', '', 'g')) >= 5 then ws := array[regexp_replace(p_q, '[^0-9]', '', 'g')];
  else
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

create function public.search_rows() returns table (pid uuid, cid uuid, rid uuid, k text, a text, w jsonb, at timestamptz, go text, private boolean, t text[], grp uuid, ver timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare off_ uuid[] := array(select l.id from public.claude_filings z join public.leads l on l.id::text = z.made->>'lead' where z.kind = 'lead' and z.state = 'undone' and l.status = 'closed' and l.closed_note = 'Undone: Claude had started it');   -- a lead Claude started and he took back (111), unless he has opened it again since
begin
  return query select null::uuid, c.id, null::uuid, 'notes'::text, ''::text, null::jsonb, null::timestamptz, null::text, false, array[c.notes, c.summary], null::uuid, null::timestamptz
    from public.crm_contacts c where c.archived_at is null and btrim(concat(c.notes, c.summary)) <> '';
  return query select null::uuid, m.contact_id, null::uuid, 'reach', m.kind, null::jsonb, null::timestamptz, null::text, false, array[m.value], null::uuid, null::timestamptz from public.crm_contact_methods m;
  return query select null::uuid, x.contact_id, null::uuid, 'tag', '', null::jsonb, null::timestamptz, null::text, false, array[g.name], null::uuid, null::timestamptz from public.crm_contact_tags x join public.crm_tags g on g.id = x.tag_id;
  return query select null::uuid, c.id, null::uuid, 'met', coalesce(c.how_met, ''), null::jsonb, c.met_on::timestamp at time zone 'Pacific/Auckland', null::text, false, array[c.how_met_note], null::uuid, null::timestamptz
    from public.crm_contacts c where c.archived_at is null and btrim(coalesce(c.how_met_note, '')) <> '';
  return query select null::uuid, f.contact_id, null::uuid, 'want', '', null::jsonb, null::timestamptz, case when f.lead_id is not null then 'people/{cid}/goals/' || f.lead_id end, false,
      array[f.notes, f.motivation, f.timeframe, array_to_string(f.suburbs, ', '), (select string_agg(e.value #>> '{}', '. ' order by e.key) from jsonb_each(case when jsonb_typeof(f.criteria) = 'object' then f.criteria else '{}'::jsonb end) e where jsonb_typeof(e.value) = 'string' and e.key !~ '(_by|_id)$')], null::uuid, null::timestamptz
    from public.crm_profiles f left join public.leads l on l.id = f.lead_id where l.closed_reason is distinct from 'joined' and (l.id = any (off_)) is not true and (l.property_id is null or not public.property_is_removed(l.property_id));
  return query select null::uuid, c.id, null::uuid, 'aka', '', null::jsonb, null::timestamptz, null::text, false, array[public.contact_who(c)], null::uuid, null::timestamptz
    from public.crm_contacts c join public.crm_contacts y on y.id = public.person_kept(c.id) and y.id <> c.id
   where c.archived_at is not null and position(' ' || public.directory_fold(public.contact_who(c)) || ' ' in ' ' || public.directory_fold(concat_ws(' ', y.display_name, y.legal_name, y.preferred_name, y.first_name, y.last_name)) || ' ') = 0;
  return query select b.id, null::uuid, null::uuid, 'aka', '', null::jsonb, null::timestamptz, null::text, false, array[b.was], null::uuid, null::timestamptz
    from (select p0.id, coalesce(nullif(btrim(p0.address), ''), btrim(s.kept->>'address')) was, public.diary_home_kept(p0.id) y from public.properties p0 left join public.record_shelf s on s.kind = 'property' and s.record_id = p0.id where p0.replaced_by is not null) b
    join public.properties p on p.id = b.y and p.id <> b.id
   where b.was <> '' and exists (select 1 from unnest(public.search_words(b.was)) x where public.directory_fold(p.address) !~ x);

  return query select x.property_id, null::uuid, null::uuid, 'owner', x.role, null::jsonb, null::timestamptz, null::text, false, array[case when x.role <> 'owner' or (x.contact_id is not null and position(' ' || public.directory_fold(x.legal_name) || ' ' in ' ' || public.directory_fold((select public.contact_who(c) from public.crm_contacts c where c.id = public.person_kept(x.contact_id))) || ' ') = 0) then nullif(btrim(x.legal_name), '') end, case when position(' ' || public.directory_fold(x.pref_name) || ' ' in ' ' || public.directory_fold(x.legal_name) || ' ') = 0 then nullif(btrim(x.pref_name), '') end, x.phone, x.email], null::uuid, null::timestamptz
    from public.property_people x where x.role <> 'former';
  return query select p.id, null::uuid, null::uuid, 'title', '', null::jsonb, null::timestamptz, null::text, false, array[p.owners_on_title], null::uuid, null::timestamptz from public.properties p where btrim(coalesce(p.owners_on_title, '')) <> '';
  return query select f.property_id, null::uuid, null::uuid, 'fact', coalesce(pk.label, f.label, ''), null::jsonb, null::timestamptz, null::text, false, array[coalesce(nullif(btrim(f.display), ''), public.search_walk(f.value), '')], null::uuid, null::timestamptz
    from (select distinct on (v.property_id, v.key) v.* from public.property_fact_values v left join public.property_profile c on c.property_id = v.property_id and c.key = v.key
           where v.value is not null and (c.value_id is null or c.value_id = v.id) order by v.property_id, v.key, v.recorded_at desc, v.id desc) f
    left join public.profile_keys pk on pk.key = f.key where f.key !~* '^(aml|id)_';
  return query select r.property_id, null::uuid, r.first_visit_id, 'room', r.label, null::jsonb, r.updated_at, 'properties/{pid}/first-visit/' || v.id || '/rooms', false,
      array[r.notes, public.search_walk(r.features), r.use_now, r.measurements, r.tim_note, r.vendor_view, r.label], null::uuid, null::timestamptz
    from public.property_rooms r left join public.first_visits v on v.id = r.first_visit_id where r.archived_at is null;
  return query select i.property_id, null::uuid, i.id, 'check', e.key, null::jsonb, coalesce(i.updated_at, i.started_at), 'properties/{pid}/inspection/' || i.id, false, array[e.value #>> '{}'], null::uuid, null::timestamptz
    from public.property_inspections i cross join lateral jsonb_each(case when jsonb_typeof(i.notes) = 'object' then i.notes else '{}'::jsonb end) e where jsonb_typeof(e.value) = 'string';
  return query with pk as materialized (select p.id, public.sales_prop_key(p.address) key from public.properties p where btrim(p.address) <> '' and not public.property_is_removed(p.id))
    select coalesce(h.id, l.property_id), case when h.id is null and l.property_id is null then l.contact_id end, coalesce(s.id, l.id), 'homenote', n.audience, null::jsonb, n.created_at, case when h.id is null and l.id is not null then 'leads/' || l.id when h.id is null and s.id is not null then 'appraisals/sales/' || s.id end, n.audience = 'private', array[n.body], null::uuid, null::timestamptz
    from public.property_notes n left join public.leads l on l.id = n.lead_id
    left join lateral (select pk.id from pk where pk.key = n.prop_key order by pk.id limit 1) h on true
    left join lateral (select ms.id from public.market_sales ms where h.id is null and l.id is null and (ms.addr_key = n.prop_key or n.prop_key = 'sale:' || ms.id) order by ms.sold_on desc, ms.id limit 1) s on true
   where n.removed_at is null;

  return query with who as (select l.id, l.contact_id c from public.leads l where l.contact_id is not null union select lp.lead_id, lp.contact_id from public.lead_people lp),
    b as (select l.*, v.pp, v.cc from public.leads l cross join lateral (select l.property_id pp, null::uuid cc where l.property_id is not null union all select null, who.c from who where who.id = l.id
            union all select null, null where l.property_id is null and not exists (select 1 from who where who.id = l.id)) v
          where l.closed_reason is distinct from 'joined' and l.id <> all (off_) and (l.property_id is null or not public.property_is_removed(l.property_id)))
    select b.pp, b.cc, b.id, 'lead', x.a, null::jsonb, b.created_at, case when b.cc is not null then 'people/{cid}/goals/' || b.id else 'leads/' || b.id end, false, x.t, null::uuid, null::timestamptz
      from b cross join lateral (values ('said', array[b.said]), ('notes', array[b.notes]), ('place', array[case when b.pp is null then b.place end]),
        ('told', array[nullif(concat_ws(', ', nullif(btrim(b.told_by), ''), (select public.contact_who(c) from public.crm_contacts c where c.id = b.told_by_contact_id and c.archived_at is null)), '')]),
        ('signs', array[(select string_agg(case s when 'vacant' then 'Looks vacant' when 'skip' then 'Skip out the front' when 'tidy' then 'Tidy-ups' when 'garden' then 'Garden or landscaping' when 'building' then 'Building works' when 'painting' then 'Painting and touch-ups' else initcap(s) end, ', ') from unnest(b.signs) s where s <> 'other')]),
        ('closed', array[b.closed_note])) x(a, t) where btrim(coalesce(x.t[1], '')) <> '';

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

  return query with f as (select z.id, z.at, z.words, z.tags from public.claude_filings z where z.kind = 'note' and z.state = 'in' and btrim(z.words) <> ''),
    g as (select f.id, e.v->>'kind' kd, public.diary_uuid(e.v->>'id') i from f cross join lateral jsonb_array_elements(case when jsonb_typeof(f.tags) = 'array' then f.tags else '[]'::jsonb end) e(v)),
    v as (select g.id, g.i pp, null::uuid cc from g where g.kd = 'property' and g.i is not null union select g.id, null, g.i from g where g.kd = 'person' and g.i is not null
          union select g.id, l.property_id, null from g join public.leads l on l.id = g.i where g.kd = 'lead' and l.id <> all (off_) and l.property_id is not null
          union select g.id, null, l.contact_id from g join public.leads l on l.id = g.i where g.kd = 'lead' and l.id <> all (off_) and l.contact_id is not null
          union select g.id, null, lp.contact_id from g join public.lead_people lp on lp.lead_id = g.i where g.kd = 'lead' and lp.lead_id <> all (off_))
    select v.pp, v.cc, f.id, 'claude', '', null::jsonb, f.at, null::text, false, array[f.words], null::uuid, null::timestamptz from f join v on v.id = f.id;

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

  return query with b as (select t0.id, t0.title, t0.notes, t0.due_at, t0.done_at, coalesce(t0.property_id, l.property_id) p, t0.contact_id c, t0.lead_id, t0.communication_id m from public.crm_tasks t0 left join public.leads l on l.id = t0.lead_id where l.closed_reason is distinct from 'joined' and (l.id = any (off_)) is not true),
    v as (select b.id, b.p pp, null::uuid cc from b where b.p is not null union select b.id, null, b.c from b where b.c is not null union select b.id, null, lp.contact_id from b join public.lead_people lp on lp.lead_id = b.lead_id
          union select b.id, null, l.contact_id from b join public.leads l on l.id = b.lead_id where l.contact_id is not null
          union select b.id, x.property_id, null from b join public.crm_communication_links x on x.communication_id = b.m where b.p is null and b.c is null and b.lead_id is null and x.property_id is not null
          union select b.id, null, x.contact_id from b join public.crm_communication_links x on x.communication_id = b.m where b.p is null and b.c is null and b.lead_id is null and x.contact_id is not null)
    select v.pp, v.cc, b.id, 'step', case when b.done_at is null then 'todo' else 'done' end, null::jsonb, coalesce(b.done_at, b.due_at), case when v.id is null then case when b.lead_id is not null then 'leads/' || b.lead_id when b.m is not null then 'diary/' || b.m end end, false, array[b.title, b.notes], null::uuid, null::timestamptz
      from b left join v on v.id = b.id where b.p is null or not public.property_is_removed(b.p) or v.pp is not null;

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

  return query select d.property_id, case when d.property_id is null then d.contact_id end, d.id, 'file', d.kind, null::jsonb, d.created_at, case when d.property_id is not null then 'properties/{pid}/documents' end, false, array[d.title, d.name], null::uuid, null::timestamptz
    from public.property_documents d where d.archived_at is null and coalesce(d.kind, '') <> 'Offer'
      and regexp_replace(regexp_replace(regexp_replace(concat_ws(' ', d.kind, d.title, d.name), '([[:lower:]])([[:upper:]])', '\1 \2', 'g'), '([[:upper:]])([[:upper:]][[:lower:]])', '\1 \2', 'g'), '[^[:alpha:]]+', ' ', 'g')
        !~* '(\m(aml|cdd|i ?ds?|identity|identification|(customer|client) due diligence)\M|\m(aml|cdd)|photo ?id|id ?card|birth ?cert|proof ?of ?address|driver ?s? ?lic|passport|licen[cs]e)'
      and concat_ws(' ', d.title, d.name) !~ '(AML|CDD|(^|[^A-Z])ID([^A-Z]|$))'
      and not (concat_ws(' ', d.title, d.name) ~* 'offer' and concat_ws(' ', d.title, d.name) ~ '[0-9]');
  return query select o.property_id, null::uuid, o.id, 'offer', '', null::jsonb, o.received_at, 'properties/{pid}/offers/' || o.id, false,
      array['Offer from ' || coalesce(nullif((select string_agg(btrim(concat_ws(' ', b->>'first', b->>'last')), ' and ' order by n) from jsonb_array_elements(case when jsonb_typeof(o.submission->'purchasers') = 'array' then o.submission->'purchasers' else '[]'::jsonb end) with ordinality u(b, n)
          where btrim(concat_ws(' ', b->>'first', b->>'last')) <> ''), ''), nullif(btrim(o.buyer_ref), ''), 'a buyer'), nullif(btrim(o.submission->>'entity'), ''), p.address], null::uuid, null::timestamptz
    from public.property_offers o join public.properties p on p.id = o.property_id;
  return query with ap as (select x.agreement_id, string_agg(coalesce(nullif(btrim(x.legal_name), ''), btrim(x.pref_name)), ' and ' order by x.position) names from public.agreement_people x group by x.agreement_id)
    select v.pp, v.cc, g.id, 'agreement', coalesce(g.ref, ''), null::jsonb, g.created_at, case when g.property_id is not null then 'properties/' || case when v.pp is not null then '{pid}' else public.diary_home_kept(g.property_id)::text end || '/agreement/' || g.id end, false,
      array[nullif(concat_ws(', ', ap.names, g.address), ''), g.ref, (select string_agg(x.pref_name, ' ') from public.agreement_people x where x.agreement_id = g.id)], null::uuid, null::timestamptz
    from public.agreements g left join ap on ap.agreement_id = g.id
    cross join lateral (select g.property_id pp, null::uuid cc where g.property_id is not null union all select distinct null::uuid, x.contact_id from public.agreement_people x where x.agreement_id = g.id and x.contact_id is not null) v
   where g.property_id is null or not public.property_is_removed(public.diary_home_kept(g.property_id));
end $$;

create function public.search_snip(p_t text, p_rx text[]) returns text language plpgsql immutable set search_path = public as $$
declare t text := btrim(regexp_replace(normalize(coalesce(p_t, ''), NFC), '\s+', ' ', 'g')); f text; r text; i int; at int[] := '{}'; best int := 1; n int := 0; m int; a int; b int;
begin
  if length(t) <= 240 then return t; end if;
  f := translate(lower(regexp_replace(normalize(t, NFD), U&'[\0300-\036F]', '', 'g')), U&'\2018\2019', '''''');   -- one letter for one, so a place in it is the same place in t
  foreach r in array p_rx loop
    if r !~ '^\\m' then r := regexp_replace(r, '([0-9])(?=[0-9])', '\1[ ().+-]*', 'g'); end if;   -- a phone, however it is spaced
    i := regexp_instr(f, regexp_replace(r, '([a-z])(?=[a-z])', '\1''?', 'g')); if i > 0 then at := at || i; end if; end loop;
  foreach i in array at loop select count(*) into m from unnest(at) x where x between i and i + 160; if m > n then n := m; best := i; end if; end loop;
  a := greatest(1, best - 60); b := least(length(t), a + 220);
  if a > 1 then i := position(' ' in substr(t, a, 30)); if i > 0 and a + i <= best then a := a + i; end if; end if;
  if b < length(t) then i := position(' ' in reverse(substr(t, b - 30, 31))); if i > 0 then b := b - i; end if; end if;
  return case when a > 1 then '...' else '' end || btrim(substr(t, a, b - a + 1)) || case when b < length(t) then '...' else '' end;
end $$;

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
  raw as materialized (select r.*, hm.kept hk, pm.kept pk, hm.x hx, pm.x px from public.search_rows() r left join hm on hm.id = r.pid left join pm on pm.id = r.cid),
  ln as materialized (
    select row_number() over () i, l.*, public.directory_fold(array_to_string(l.t, ' ', '')) || case when dg and l.t::text ~ '[0-9]' then ' ' || regexp_replace(array_to_string(l.t, ' | ', ''), '([0-9)])[ ().-]+(?=[0-9(])|\+', '\1', 'g') else '' end f
      from (select 'h' pk_, raw.hk id, raw.* from raw where raw.pid is not null and not raw.hx
        union all select 'p', raw.pk, raw.* from raw where raw.pid is null and raw.cid is not null and not raw.px
        union all select 'o', raw.rid, raw.* from raw where raw.pid is null and raw.cid is null and raw.rid is not null and raw.go is not null) l
     where not one or l.id = coalesce(ho, pe) and l.pk_ = case when ho is not null then 'h' else 'p' end),
  ln2 as (select ln.i, ln.k, ln.a, ln.w, ln.at, ln.private, ln.t, ln.grp, ln.ver, ln.rid, ln.hk, ln.pk, ln.f, case when ln.pk_ = 'h' and prof.id is null then replace(ln.go, 'properties/{pid}/first-visit/', 'processes/first-visit/') else ln.go end go, case when ln.pk_ = 'h' and prof.id is null then 'o' else ln.pk_ end g, case when ln.pk_ = 'h' and prof.id is null then ln.rid else ln.id end gid, prof.f pf
      from ln left join prof on prof.k = ln.pk_ and prof.id = ln.id
     where prof.id is not null or ln.pk_ = 'o' or (ln.pk_ = 'h' and not one and ln.rid is not null and ln.go is not null and (position('{pid}' in ln.go) = 0 or ln.go ~ '/first-visit/') and not exists (select 1 from ln z where z.pk_ = 'p' and z.rid = ln.rid and z.k = ln.k))),
  hit as materialized (select x.*, row_number() over (partition by x.g, x.gid, x.k, x.a, x.f, x.at order by x.i) dup from ln2 x
     where x.f ~ any (rx) and not exists (select 1 from unnest(rx) r where not (x.f ~ r or coalesce(x.pf, '') ~ r))),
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

  with d as (select 'lawyers' list, x.id, x.name, x.firm sub, x.phone from public.directory_lawyers_read(false) x union all select 'agents', x.id, x.name, concat_ws(', ', nullif(x.agency, ''), nullif(x.office, '')), '' from public.directory_licensees_read(false) x),
  m as (select d.*, not exists (select 1 from unnest(rx) r where not public.directory_fold(d.name) ~ r) top from d where not exists (select 1 from unnest(rx) r where not public.directory_fold(d.name || ' ' || d.sub) || ' ' || regexp_replace(d.phone, '[^0-9]', '', 'g') ~ r)),
  z as (select m.*, row_number() over (order by m.top desc, m.name, m.id) o from m)
  select jsonb_build_object('n', count(*), 'rows', coalesce(jsonb_agg(jsonb_build_object('list', z.list, 'id', z.id, 'name', z.name, 'sub', z.sub, 'top', z.top) order by z.o) filter (where z.o <= 20), '[]'::jsonb)) into law from z;

  nl := coalesce((public.agent_outreach(p_q, '{"limit": 1}'::jsonb)->>'total')::int, 0);
  q := lower(btrim(p_q)); if q ~ '\m(st\.?|saint)\s' then qf := regexp_replace(q, '\m(st\.?|saint)\s+', 'saint ', 'g'); end if;
  with c as (select sc.* from public.sale_corrections sc where sc.cleared_at is null and sc.field in ('address', 'suburb')),
  s as (select lower(coalesce(case when f.a is null then ms.address else f.a #>> '{}' end, '') || ' ' || coalesce(f.s #>> '{}', ms.suburb)) v from public.market_sales ms
    left join lateral (select (array_agg(z.value) filter (where z.field = 'address'))[1] a, (array_agg(z.value) filter (where z.field = 'suburb'))[1] s from (select distinct on (c.field) c.field, c.value from c
        where c.sale_id = ms.id or (c.sale_id is null and c.prop_key = coalesce(ms.addr_key, 'sale:' || ms.id) and c.sold_on <= ms.sold_on) order by c.field, (c.sale_id is null), c.sold_on desc, c.set_at desc, c.id) z) f on true)
  select count(*) into ns from s where position(q in s.v) > 0 or (qf is not null and position(qf in regexp_replace(s.v, '\m(st\.?|saint)\s+', 'saint ', 'g')) > 0);
  return jsonb_build_object('q', p_q, 'only', null, 'total', tot, 'found', res, 'people', law, 'also', jsonb_build_object('letters', nl, 'sales', ns));
end $$;

do $x$ declare f text; begin
  foreach f in array array['search_words(text)', 'search_walk(jsonb)', 'search_rows()', 'search_snip(text,text[])', 'agent_search(text,jsonb)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f);
  end loop;
end $x$;
grant execute on function public.agent_search(text, jsonb) to authenticated;
  select jsonb_build_object('role', 'authenticated', 'aal', 'aal2', 'email', a.email, 'sub', gen_random_uuid())::text into agent from public.agents a order by a.created_at limit 1;
  -- found(word, h or p or o, id, line, only): is that profile found, with a line of that sort (and, with only, in the search of just that one)?
  create function pg_temp.qzf(w text, k text, id uuid, line text, opts jsonb default '{}') returns jsonb language sql as $f$
    select e.v || jsonb_build_object('line', l.v) from jsonb_array_elements(public.agent_search(w, opts)->'found') e(v) left join lateral (select z.v from jsonb_array_elements(e.v->'lines') z(v) where line is null or z.v->>'k' = line limit 1) l on true
     where e.v->>'k' = k and e.v->>'id' = id::text and (line is null or l.v is not null) $f$;
  create function pg_temp.qzn(w text, opts jsonb default '{}') returns boolean language sql as $f$
    select a->'found' = '[]'::jsonb and a->'total' = '{"h":0,"p":0,"o":0}'::jsonb and coalesce(a->'people'->>'n', '0') = '0' and coalesce(a->'also'->>'letters', '0') = '0' and coalesce(a->'also'->>'sales', '0') = '0' from (select public.agent_search(w, opts) a) z $f$;

  -- ── who may ask ──
  perform set_config('request.jwt.claims', '', true);
  begin perform public.agent_search('sample'); bad := bad + 1; out := out || 'NOT SIGNED IN WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'not signed in: refused; '; good := good + 1; else bad := bad + 1; out := out || 'NOT SIGNED IN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform set_config('request.jwt.claims', '{"role":"authenticated","aal":"aal2","email":"qz-nobody@example.com","sub":"00000000-0000-4000-8000-000000000001"}', true);
  begin perform public.agent_search('sample'); bad := bad + 1; out := out || 'SIGNED IN, BUT NOT THE AGENT WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'signed in, but not the agent: refused; '; good := good + 1; else bad := bad + 1; out := out || 'SIGNED IN, BUT NOT THE AGENT FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  -- (somebody with a code set up: live has one already; only the stand-in needs one made)
  select f.user_id into law from auth.mfa_factors f where f.status::text = 'verified' limit 1;
  if law is null then law := gen_random_uuid(); insert into auth.mfa_factors (user_id, status) values (law, 'verified'); end if;
  perform set_config('request.jwt.claims', (agent::jsonb || jsonb_build_object('aal', 'aal1', 'sub', law))::text, true);
  begin perform public.agent_search('sample'); bad := bad + 1; out := out || 'THE AGENT WITHOUT HIS CODE WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'the agent without his code: refused; '; good := good + 1; else bad := bad + 1; out := out || 'THE AGENT WITHOUT HIS CODE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce((not has_function_privilege('anon', 'public.agent_search(text,jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_search(text,jsonb)', 'execute')), false) then out := out || 'only somebody signed in may call it; '; good := good + 1; else bad := bad + 1; out := out || 'ONLY SOMEBODY SIGNED IN MAY CALL IT IS WRONG; '; end if;
  if coalesce(((select count(*) = 4 and bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('search_words', 'search_walk', 'search_rows', 'search_snip'))), false) then out := out || 'nobody may call the four helpers; '; good := good + 1; else bad := bad + 1; out := out || 'NOBODY MAY CALL THE FOUR HELPERS IS WRONG; '; end if;
  if coalesce(((select count(*) = 5 and bool_and(p.provolatile in ('s', 'i')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_search', 'search_words', 'search_walk', 'search_rows', 'search_snip'))), false) then out := out || 'all five are read only by their making; '; good := good + 1; else bad := bad + 1; out := out || 'ALL FIVE ARE READ ONLY BY THEIR MAKING IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);

  -- ── made-up records, a word in each place ──
  insert into public.properties (address, stage) values ('12 Qzexample Street, Qzville', 'live') returning id into h1;
  insert into public.properties (address, stage) values ('120 Qzexample Street, Qzville', 'appraisal') returning id into h2;
  insert into public.properties (address, stage) values ('9 Qzgone Road, Qzville', 'live') returning id into hgone;
  insert into public.properties (address, replaced_by) values ('', h1) returning id into hold;
  insert into public.properties (address) values ('') returning id into hblank;
  update public.properties set owners_on_title = 'Qztitleowner' where id = h1;
  insert into public.crm_contacts (display_name, first_name, last_name, legal_name, preferred_name, organisation_name, notes, summary, how_met_note) values ('Jo Qzsample', 'Jo', 'Qzsample', 'Joanna Qzlegal', 'Qzpref', 'Qzorganisation', 'Has a heat pump. Qzpersonnote.', 'Qzsummary', 'Qzhowmet') returning id into p1;
  insert into public.crm_contacts (display_name, notes) values ('Wiremu Qzwhānau', 'nothing much') returning id into p2;
  insert into public.crm_contacts (display_name, notes, archived_at, custom) values ('Josephine Qzoldname', 'Qzoldpersonnote', now(), jsonb_build_object('joined_to', p1)) returning id into pold;
  insert into public.crm_contacts (display_name, notes, archived_at) values ('Qzarchived Person', 'Qzarchivednote', now()) returning id into parch;
  insert into public.crm_contacts (display_name, notes) values ('Qzremoved Person', 'Qzremovedpersonnote') returning id into pgone;
  insert into public.crm_contact_methods (contact_id, kind, value) values (p1, 'mobile', '021 555 01 47'), (p1, 'email', 'qzemail@example.com'), (pold, 'phone', '(03) 555-0199');
  insert into public.crm_tags (name) values ('Qztag') returning id into tg; insert into public.crm_contact_tags (contact_id, tag_id) values (p1, tg);
  insert into public.crm_profiles (contact_id, profile_type, motivation, suburbs, criteria) values (p1, 'buyer', 'Qzmotivation', array['Qzsuburbwanted'], '{"timeframe":"Qztimeframe","timeframe_by":"Qzplumbing"}');
  insert into public.crm_property_links (contact_id, property_id, role, is_current) values (p1, h1, 'owner', true), (pgone, hgone, 'owner', true);
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (pgone, 'property_people', gen_random_uuid(), hgone, 'owner', 'tim');
  insert into public.property_people (property_id, role, legal_name, pref_name) values (h2, 'owner', 'Sam Qztypedowner', 'Sam');
  insert into public.property_fact_values (property_id, key, value, display, label, source, recorded_at) values (h1, 'pHeat', '"Qzoldheat"', 'Qzoldheat', 'Heating', 'council', now() - interval '2 days'), (h1, 'pHeat', '"Qznewheat"', 'Qznewheat', 'Heating', 'council', now());
  insert into public.property_rooms (id, property_id, base, label, notes, tim_note, features) values (rm, hold, 'kitchen', 'Qzscullery', 'Qzroomnotes under the window', 'Qzroomtim', '["Qzfeature"]');
  insert into public.property_rooms (id, property_id, base, label, notes, archived_at) values (gen_random_uuid(), h1, 'lounge', 'Lounge', 'Qzroomgone', now());
  insert into public.property_inspections (property_id, created_by, notes) values (h1, 'tim', '{"roof":"Qzdisclosure"}') returning id into ins;
  insert into public.property_notes (prop_key, body, created_by, audience) values (public.sales_prop_key('12 Qzexample Street, Qzville'), 'Qzhomeprivate', 'tim', 'private'), (public.sales_prop_key('12 Qzexample Street, Qzville'), 'Qzhomeprospects', 'tim', 'prospects');
  insert into public.property_notes (prop_key, body, created_by, audience, removed_at) values (public.sales_prop_key('12 Qzexample Street, Qzville'), 'Qzhomenotegone', 'tim', 'private', now());
  insert into public.leads (kind, property_id, contact_id, said, notes, told_by, signs) values ('seller', h1, p1, 'Qzsaid', 'Qzleadnotes', 'Qztoldby', array['scaffolding']) returning id into ld;
  insert into public.leads (kind, contact_id, place, notes) values ('buyer', p2, 'Qzplacewanted', 'Qzbuyernotes') returning id into ld2;
  insert into public.lead_people (lead_id, contact_id, part) values (ld, p2, 'co_owner');
  insert into public.leads (kind, notes) values ('buyer', 'Qznobodylead') returning id into ld3;
  insert into public.leads (kind, property_id, notes, status, closed_at, closed_reason) values ('seller', h1, 'Qzjoinedlead', 'closed', now(), 'joined') returning id into ldj;
  insert into public.crm_communications (channel, summary, subject, occurred_at) values ('call', 'Talked about the heat pumps and Qzdiarywords', 'Qzdiarysubject', now() - interval '3 days') returning id into e1;
  insert into public.crm_communication_links (communication_id, contact_id) values (e1, p1); insert into public.crm_communication_links (communication_id, contact_id) values (e1, p2); insert into public.crm_communication_links (communication_id, property_id) values (e1, h1);
  insert into public.diary_answers (communication_id, batch, n, question, answer, by) values (e1, gen_random_uuid(), 1, 'Which?', 'Qzdiaryanswer', 'tim');
  insert into public.diary_accounts (communication_id, version, made_by, body, basis) values (e1, 1, 'tim', 'Qzapproved account', 'x'); update public.diary_accounts set approved_at = now(), approved_by = 'tim' where communication_id = e1;
  insert into public.diary_accounts (communication_id, version, made_by, body, basis) values (e1, 2, 'ai', 'Qznotapproved', 'x');
  insert into public.diary_personal (communication_id, client_key, body, by) values (e1, gen_random_uuid(), 'Qzkeptapart', 'tim');
  insert into public.claude_filings (kind, state, words, tags, print) values ('note', 'in', 'Qzclaudenote', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', p1), jsonb_build_object('kind', 'property', 'id', h1)), 'qz1'), ('note', 'undone', 'Qzclaudeundone', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', p1)), 'qz2'), ('entry', 'waiting', 'Qzclaudewaiting', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', p1)), 'qz3');
  -- a lead Claude started and he took back, as 111's undo leaves it; and one he took back and then opened again
  insert into public.leads (kind, property_id, contact_id, said, notes, status, closed_at, closed_reason, closed_note) values ('seller', h2, p2, 'Qztookbacksaid', 'Qztookbacknotes', 'closed', now(), 'other', 'Undone: Claude had started it') returning id into ldu;
  insert into public.leads (kind, property_id, contact_id, said) values ('seller', h2, p2, 'Qzopenedagain') returning id into ldr;
  insert into public.claude_filings (kind, state, words, made, print) values ('lead', 'undone', 'x', jsonb_build_object('lead', ldu), 'qz4'), ('lead', 'undone', 'x', jsonb_build_object('lead', ldr), 'qz5');
  insert into public.claude_filings (kind, state, words, tags, print) values ('note', 'in', 'Qztookbackclaude', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', ldu)), 'qz6'), ('note', 'in', 'Qzleadclaude', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', ld)), 'qz7');
  insert into public.crm_tasks (title, lead_id, due_at, source) values ('Qztookbackstep', ldu, now(), 'lead');
  insert into public.crm_contact_methods (contact_id, kind, value) values (p2, 'mobile', '0225550123');
  -- a home joined to another by the portal's own join, which takes its address off it
  insert into public.properties (address) values ('31 Qzkeeper Street') returning id into hj;
  foreach x in array array['31 Qzkeeper Street, Qzoldaddress', '31 Qzkeeper St'] loop
    insert into public.properties (address) values (x) returning id into ldr; j := public.agent_double_get('home', hj, ldr); j := public.agent_home_double_join(hj, ldr, j->>'seen');
    if j->>'state' is distinct from 'joined' or (select btrim(address) <> '' or replaced_by <> hj from public.properties where id = ldr) then raise exception 'the join in the test did not go: % %', x, j; end if;
  end loop;
  -- taken back, opened again, worked, and closed by himself: his, so it is found
  insert into public.leads (kind, contact_id, property_id, said, status, closed_at, closed_reason, closed_note) values ('seller', p2, h2, 'Qzhisagain', 'closed', now(), 'other', 'Qzhisown closing words') returning id into ldr;
  insert into public.claude_filings (kind, state, words, made, print) values ('lead', 'undone', 'x', jsonb_build_object('lead', ldr), 'qz8');
  insert into public.property_documents (property_id, name, title, path, kind) values (h1, 'AML_qzunderaml_x.pdf', 'Scan', 'x/1.pdf', 'Other'), (h1, 'Qzscan ID.pdf', 'Scan', 'x/2.pdf', 'Other'), (h1, 'x.pdf', 'Qzbirth birth certificate', 'x/3.pdf', 'Other'), (h1, 'x.pdf', 'Qzcdd customer due diligence', 'x/4.pdf', 'Other'), (h1, 'x.pdf', 'Qzkindid', 'x/5.pdf', 'ID'),
    (h1, 'x.pdf', 'Qzofferfile $777,000', 'x/6.pdf', 'Offer'), (h1, 'Offer_qzamountname_777,000.pdf', 'Scan', 'x/7.pdf', 'Other'), (h1, 'photoID_qzrunid.jpg', 'Scan', 'x/9.pdf', 'Other'), (h1, 'AMLform qzrunaml.pdf', 'Scan', 'x/10.pdf', 'Other'), (h1, 'x.pdf', 'Qzdotid I.D. scan', 'x/11.pdf', 'Other'), (h1, 'photoid qzlowid.jpg', 'Scan', 'x/15.pdf', 'Other'), (h1, 'amlform qzlowaml.pdf', 'Scan', 'x/16.pdf', 'Other'), (h1, 'BirthCert qzruncert.pdf', 'Scan', 'x/12.pdf', 'Other'), (h1, '750k offer qzamountfirst.pdf', 'Scan', 'x/13.pdf', 'Other'), (h1, 'Counteroffer 1.2mil qzamountcounter.pdf', 'Scan', 'x/14.pdf', 'Other'), (h1, 'x.pdf', 'Qzplainfile of the midden', 'x/8.pdf', 'Other');
  insert into public.crm_communications (channel, summary, occurred_at) values ('call', repeat('Lorem ipsum dolor ', 40) || 'Ring them on 021 555 0777', now() - interval '9 days') returning id into fu; insert into public.crm_communication_links (communication_id, contact_id) values (fu, p2);
  insert into public.crm_communications (channel, summary, corrects) values ('call', 'Qzcorrection', e1) returning id into e2;
  insert into public.crm_communications (channel, summary, met) values ('door_knock', 'Qzmetwords', '{"who":"Qzwho","place":"Qzplacemet","how":"Knocked","sit":["Qzchip"]}') returning id into e3;
  insert into public.crm_communications (channel, summary) values ('call', 'Qzstillshown') returning id into e4;
  insert into public.crm_communication_links (communication_id, property_id) values (e4, hgone); insert into public.crm_communication_links (communication_id, contact_id) values (e4, p2);
  insert into public.first_visits (id, property_id, notes, next_note) values (v1, h1, 'Qzvisitnotes', 'Qzvisitnext'), (v2, hblank, 'Qzunfiled', '');
  insert into public.property_rooms (id, property_id, base, label, notes, first_visit_id) values (gen_random_uuid(), hblank, 'lounge', 'Lounge', 'Qzunfiledroom', v2);
  insert into public.prelistings (address, contact_email, property_id) values ('12 Qzexample Street, Qzville', 'qz@example.com', h1) returning id into pre;
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor) values ('best_of_home', h1, '"Qzvisitanswer"', 'first_visit', v1, false),  ('client_heart', h1, '"Qzheartwords"', 'first_visit', v1, false), ('story_use', h1, '["Qzformanswer"]', 'questionnaire', pre, true),
    ('goals', h1, '{"q":"What matters most?","type":"triangle","text":"Qztriangle","choice":"Price","email":"Qzpristray"}', 'appraisal_priorities', gen_random_uuid(), true);
  insert into public.crm_tasks (title, notes, contact_id, due_at) values ('Qzstep', 'Qzstepnotes', p1, now() + interval '9 days'); insert into public.crm_tasks (title, contact_id, done_at) values ('Qzdonestep', p1, now() - interval '9 days');
  insert into public.appraisal_views (property_id, title, address, prepared_for, sections, fields, private_notes) values (h1, 'Qzapptitle', '12 Qzexample Street, Qzville', 'Qzpreparedfor',
    '[{"type":"heading","text":"Qzheading","key":"Qzkeyname"},{"type":"para","text":"Qzpara with **bold** and {{Qztoken}} and [a page](https://qzlink.example.com/x)"},{"type":"list","items":["Qzlistitem"]},{"type":"table","rows":[["Qzcell","1"]]},{"type":"methodcards","items":[{"name":"Auction","how":"Qzmethodhow","key":"Qzmkey"}]},{"type":"video","src":"https://qzvideo.example.com","title":"Qzvideo"},{"type":"closer","heading":"Qzcloser","feeBlurb":"Qzcommission"},{"type":"home","label":"1","photos":[{"src":"qzpath/qzphoto.jpg"}]}]',
    '{"method":{"key":"Qzfkey","name":"Qzmethodname","text":"x"},"ranges":[{"option":"Qzoption","involves":"Qzinvolves","key":"Qzrkey"}]}', 'Qzpricing one') returning id into a1;
  insert into public.appraisal_comps (appraisal_id, address, suburb, ad_text, compare_text, private_note) values (a1, '5 Qzcomp Road', 'Qzville', 'Qzadvert', 'Qzcompare', 'Qzcompprivate');
  insert into public.appraisal_views (property_id, title, address, sections, fields) values (h1, 'Second', '12 Qzexample Street, Qzville', '[{"type":"para","text":"Qzversions two"}]', '{}') returning id into a2;
  update public.appraisal_views set sections = sections || '[{"type":"para","text":"Qzversions one"}]', created_at = now() - interval '5 days' where id = a1;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (a2, a1, a1, 'tim');
  insert into public.appraisal_views (property_id, title, address, sections, fields, private_notes) values (h1, 'Qzremovedapp', '12 Qzexample Street, Qzville', '[]', '{}', 'Qzremovedpricing') returning id into a3;
  insert into public.appraisal_comps (appraisal_id, address, private_note) values (a3, '5 Qzremovedcomp Road', 'Qzremovedcompnote');
  insert into public.record_shelf (kind, record_id, state) values ('appraisal', a3, 'removed');
  insert into public.appraisal_views (title, address, sections, fields) values ('Qznohomeapp', '1 Qznohome Road', '[]', '{}') returning id into a4;
  insert into public.property_documents (property_id, name, title, path, kind) values (h1, 'qzfilename.pdf', 'Qzfiletitle', 'qzstoredpath/a.pdf', 'LIM report'), (h1, 'qzidfile.pdf', 'Qzidtitle', 'x/b.pdf', 'Identity document'), (h1, 'qzamlfile.pdf', 'Qzamltitle', 'x/c.pdf', 'AML record'), (h1, 'Qzpassport passport scan.pdf', 'Passport', 'x/d.pdf', 'Other');
  insert into public.property_documents (contact_id, name, title, path, kind, bucket, source) values (p1, 'qzpersonfile.pdf', 'Qzpersonfile', 'people/' || p1 || '/docs/e.pdf', 'Other', 'property-files', 'uploaded');
  perform set_config('offers.fn', 'on', true);
  insert into public.property_offers (property_id, buyer_ref, amount, conditions, notes, submission, details) values (h1, 'Qzbuyerref', 777123, 'Qzoffercondition', 'Qzoffernotes', '{"purchasers":[{"first":"Pat","last":"Qzpurchaser","email":"qzoffermail@example.com"}],"entity":"Qzentity Limited","message":"Qzoffermessage"}', '{"terms":"Qzofferterms"}') returning id into ofr;
  perform set_config('offers.fn', '', true);
  insert into public.agreements (address, property_id, status, config, answers, legal) values ('12 Qzexample Street, Qzville', h1, 'draft', '{"commission":"Qzagcommission"}', '{"fee":"Qzagfee"}', '{"text":"Qzaglegal"}') returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, pref_name) values (ag, 1, 'Qzsigner Legal', 'Qzsignerpref');
  insert into public.aml_files (agreement_id, data) values (ag, '{"notes":"Qzamldata"}');
  insert into public.property_rooms (id, property_id, base, label, notes) values (gen_random_uuid(), hgone, 'lounge', 'Lounge', 'Qzgoneroom');
  insert into public.record_shelf (kind, record_id, state) values ('property', hgone, 'removed');
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref, ad_text) values ('Qzsaletown', current_date - 9, 500000, '3 Qzsale Road', 'other', 'QZ-1', 'Qzsaleadvert'), ('Qzsaletown', current_date - 8, 500000, '4 Qzsale Road', 'other', 'QZ-2', '');
  insert into public.lawyers (name, email, phone, source, first_seen, last_seen) values ('Lee Qzlawyer', 'qzl@example.com', '03 555 0188', 'nzls', current_date, current_date) returning id into law;
  insert into public.lawyers (name, email, source, first_seen, last_seen, gone_at) values ('Lee Qzgonelawyer', 'qzg@example.com', 'nzls', current_date, current_date, now());
  insert into public.licensees (name, licence_number, source, first_seen, last_seen) values ('Max Qzagent', '99887766', 'rea', current_date, current_date) returning id into lic;

  select sum(s.n_tup_ins + s.n_tup_upd + s.n_tup_del) into n0 from pg_stat_xact_all_tables s;
  -- ── every place: the word, whose profile, the sort of line, where it opens ──
  for r in select v.* from (select u.*, row_number() over () n_ from (values
      ('qzsample', 'p', p1, null, null), ('qzlegal', 'p', p1, null, null), ('qzpref', 'p', p1, null, null), ('qzorganisation', 'p', p1, null, null), ('qzpersonnote', 'p', p1, 'notes', 'people/' || p1), ('qzsummary', 'p', p1, 'notes', null), ('qzhowmet', 'p', p1, 'met', null),
      ('0215550147', 'p', p1, 'reach', null), ('021 555-0147', 'p', p1, 'reach', null), ('+64 21 555 0147', 'p', p1, 'reach', null), ('55501', 'p', p1, 'reach', null), ('qzemail', 'p', p1, 'reach', null), ('5550199', 'p', p1, 'reach', null), ('qztag', 'p', p1, 'tag', null), ('qzmotivation', 'p', p1, 'want', null), ('qzsuburbwanted', 'p', p1, 'want', null), ('qztimeframe', 'p', p1, 'want', null), ('qzoldname', 'p', p1, 'aka', null),
      ('qzexample', 'h', h1, null, null), ('qztitleowner', 'h', h1, 'title', null), ('qztypedowner', 'h', h2, null, null), ('qznewheat', 'h', h1, 'fact', null), ('qzroomnotes', 'h', h1, 'room', null), ('qzroomtim', 'h', h1, 'room', null), ('qzfeature', 'h', h1, 'room', null), ('qzscullery', 'h', h1, 'room', null), ('qzdisclosure', 'h', h1, 'check', 'properties/' || h1 || '/inspection/' || ins), ('qzhomeprivate', 'h', h1, 'homenote', null), ('qzhomeprospects', 'h', h1, 'homenote', null),
      ('qzsaid', 'h', h1, 'lead', 'leads/' || ld), ('qzsaid', 'p', p1, 'lead', 'people/' || p1 || '/goals/' || ld), ('qzleadnotes', 'p', p2, 'lead', null), ('qztoldby', 'h', h1, 'lead', null), ('scaffolding', 'h', h1, 'lead', null), ('qzbuyernotes', 'p', p2, 'lead', 'people/' || p2 || '/goals/' || ld2), ('qzplacewanted', 'p', p2, 'lead', null), ('qznobodylead', 'o', ld3, 'lead', 'leads/' || ld3),
      ('qzdiarywords', 'p', p1, 'diary', 'diary/' || e1), ('qzdiarywords', 'p', p2, 'diary', null), ('qzdiarywords', 'h', h1, 'diary', null), ('qzdiarysubject', 'h', h1, 'diary', null), ('qzdiaryanswer', 'h', h1, 'diary', null), ('qzapproved', 'h', h1, 'diary', null), ('qzcorrection', 'h', h1, 'diary', 'diary/' || e1), ('qzmetwords', 'o', e3, 'diary', 'diary/' || e3), ('qzwho', 'o', e3, 'diary', null), ('qzplacemet', 'o', e3, 'diary', null), ('qzchip', 'o', e3, 'diary', null), ('qzstillshown', 'p', p2, 'diary', null),
      ('qzvisitnotes', 'h', h1, 'visit', 'properties/' || h1 || '/first-visit/' || v1), ('qzvisitnext', 'h', h1, 'visit', null), ('qzunfiled', 'o', v2, 'visit', 'processes/first-visit/' || v2), ('qzunfiledroom', 'o', v2, 'room', 'processes/first-visit/' || v2 || '/rooms'), ('qzvisitanswer', 'h', h1, 'answer:first_visit', 'properties/' || h1 || '/first-visit/' || v1), ('qzformanswer', 'h', h1, 'answer:questionnaire', 'properties/' || h1 || '/appraisal/' || pre), ('qztriangle', 'h', h1, 'answer:appraisal_priorities', null),
      ('qzstep', 'p', p1, 'step', null), ('qzstepnotes', 'p', p1, 'step', null), ('qzdonestep', 'p', p1, 'step', null),
      ('qzapptitle', 'h', h1, 'appraisal', 'appraisals/' || a1), ('qzpreparedfor', 'h', h1, 'appraisal', null), ('qzheading', 'h', h1, 'appraisal', null), ('qzpara', 'h', h1, 'appraisal', null), ('qzlistitem', 'h', h1, 'appraisal', null), ('qzcell', 'h', h1, 'appraisal', null), ('qzmethodhow', 'h', h1, 'appraisal', null), ('qzcloser', 'h', h1, 'appraisal', null), ('qzmethodname', 'h', h1, 'appraisal', null), ('qzoption', 'h', h1, 'appraisal', null), ('qzinvolves', 'h', h1, 'appraisal', null), ('qznohomeapp', 'o', a4, 'appraisal', 'appraisals/' || a4),
      ('qzopenedagain', 'h', h2, 'lead', null), ('qzhisagain', 'p', p2, 'lead', null), ('qzhisown', 'p', p2, 'lead', null), ('qzleadclaude', 'h', h1, 'claude', null), ('qzleadclaude', 'p', p1, 'claude', null), ('qzoldaddress', 'h', hj, 'aka', 'properties/' || hj), ('qzplainfile', 'h', h1, 'file', null), ('qzwhanau 022 555 0123', 'p', p2, 'reach', null), ('0215550777', 'p', p2, 'diary', null),
      ('qzclaudenote', 'h', h1, 'claude', 'properties/' || h1), ('qzclaudenote', 'p', p1, 'claude', 'people/' || p1), ('qzheartwords', 'h', h1, 'answer:first_visit', null),
      ('qzcomp', 'h', h1, 'comp', 'appraisals/' || a1 || '/comps'), ('qzcompare', 'h', h1, 'comp', null), ('qzadvert', 'h', h1, 'comp', null), ('qzpricing', 'h', h1, 'pricing', null), ('qzcompprivate', 'h', h1, 'comppricing', null),
      ('qzfiletitle', 'h', h1, 'file', 'properties/' || h1 || '/documents'), ('qzfilename', 'h', h1, 'file', null), ('qzpersonfile', 'p', p1, 'file', 'people/' || p1), ('qzpurchaser', 'h', h1, 'offer', 'properties/' || h1 || '/offers/' || ofr), ('qzsigner', 'h', h1, 'agreement', 'properties/' || h1 || '/agreement/' || ag), ('qzsignerpref', 'h', h1, 'agreement', null)) u(w, k, id, line, go)) v where parts = 1 or (part < 7 and v.n_ % 6 = part - 1) loop
    j := pg_temp.qzf(r.w, r.k, r.id, r.line);
    if j is null or (r.go is not null and j->'line'->>'to' is distinct from r.go) then bad := bad + 1; out := out || 'NOT FOUND, OR OPENS THE WRONG PAGE: ' || r.w || ' ' || r.k || ' ' || coalesce(r.line, '') || ' ' || coalesce(j::text, 'none') || '; '; else good := good + 1; end if;
  end loop;
  out := out || 'every place looked in, one word each; ';

  -- ── everything left out ──
  for r in select v.w, v.why from (select u.*, row_number() over () n_ from (values ('qzkeptapart', 'what he keeps apart'), ('qznotapproved', 'an account he hasn''t approved'), ('qzamldata', 'an aml file'), ('qzidtitle', 'an identity document'), ('qzidfile', 'its name'), ('qzamltitle', 'an aml record'), ('qzamlfile', 'its name'), ('qzpassport', 'a passport filed as other'),
      ('777123', 'an offer''s amount'), ('qzoffercondition', 'its conditions'), ('qzoffernotes', 'its notes'), ('qzoffermessage', 'its message'), ('qzofferterms', 'its terms'), ('qzoffermail', 'its email'), ('qzagcommission', 'commission'), ('qzagfee', 'a fee'), ('qzaglegal', 'an agreement''s wording'), ('qzcommission', 'the fee blurb in an appraisal'),
      ('qztoken', 'a token'), ('qzlink', 'a link'), ('qzvideo', 'a clip'), ('qzphoto', 'a photo''s place'), ('qzkeyname', 'a key'), ('qzmkey', 'a method''s key'), ('qzfkey', 'a field''s key'), ('qzrkey', 'an option''s key'), ('qzstoredpath', 'a stored path'), ('qzplumbing', 'who set a time frame'), ('qzpristray', 'the rest of a priorities answer'),
      ('qztookback', 'all of a lead Claude started and he took back'), ('qzunderaml', 'an aml file by its name'), ('qzscan', 'an id by its name'), ('qzbirth', 'a birth certificate'), ('qzrunid', 'photoID'), ('qzlowid', 'photoid'), ('qzlowaml', 'amlform'), ('qzrunaml', 'AMLform'), ('qzdotid', 'I.D.'), ('qzruncert', 'BirthCert'), ('qzamountfirst', 'an amount before the word'), ('qzamountcounter', 'a counteroffer'), ('qzcdd', 'due diligence'), ('qzkindid', 'a file kept as ID'), ('qzofferfile', 'an offer''s own file'), ('qzamountname', 'an offer''s amount in a name'), ('777,000', 'that amount'),
      ('qzgone', 'a home in removed'), ('qzclaudeundone', 'a claude note taken back'), ('qzclaudewaiting', 'a claude entry still waiting for him'), ('qzgoneroom', 'its rooms'), ('qzremoved', 'a person only on it'), ('qzremovedpersonnote', 'their notes'), ('qzremovedapp', 'an appraisal in removed'), ('qzremovedpricing', 'its pricing notes'), ('qzremovedcomp', 'its comparables'), ('qzremovedcompnote', 'their private notes'), ('qzarchived', 'a person put away'), ('qzarchivednote', 'their notes'),
      ('qzjoinedlead', 'a lead joined to another'), ('qzoldpersonnote', 'an old record''s own notes'), ('qzroomgone', 'a room taken off'), ('qzhomenotegone', 'a note removed'), ('qzoldheat', 'a fact replaced'), ('qzgonelawyer', 'a lawyer off the register'), ('qzsaleadvert', 'a sale''s advert'), (h1::text, 'an id'), ('qznosuchword', 'nothing')) u(w, why)) v where parts = 1 or (part < 7 and v.n_ % 6 = part - 1) loop
    if pg_temp.qzn(r.w) and (parts > 1 or pg_temp.qzn(r.w, jsonb_build_object('home', h1)) and pg_temp.qzn(r.w, jsonb_build_object('person', p1))) then good := good + 1; else bad := bad + 1; out := out || 'FOUND WHAT STAYS OUT: ' || r.w || ' (' || r.why || ') ' || left((public.agent_search(r.w)->'found')::text, 400) || '; '; end if;
  end loop;
  out := out || 'nothing found of all that stays out; ';
  x := (public.agent_search('qzpurchaser'))::text || (public.agent_search('qzexample'))::text || (public.agent_search('qzexample', jsonb_build_object('home', h1)))::text;
  if coalesce((x !~* '(777123|qzoffer(condition|notes|message|terms|mail)|qzag(fee|commission|legal)|qzkeptapart)'), false) then out := out || 'an offer found by its buyer says nothing else about it; '; good := good + 1; else bad := bad + 1; out := out || 'AN OFFER FOUND BY ITS BUYER SAYS NOTHING ELSE ABOUT IT IS WRONG; '; end if;
  if coalesce(((pg_temp.qzf('qzpurchaser', 'h', h1, 'offer')->'line'->>'t') = 'Offer from Pat Qzpurchaser'), false) then out := out || 'it says only who it is from; '; good := good + 1; else bad := bad + 1; out := out || 'IT SAYS ONLY WHO IT IS FROM IS WRONG; '; end if;

  if parts = 1 or part = 7 then
  -- ── how words match ──
  x := pg_temp.qzf('0215550777', 'p', p2, 'diary')->'line'->>'t';
  if coalesce((position('021 555 0777' in x) > 0 and length(x) < 260), false) then out := out || 'a number deep in a long note is in the words shown; '; good := good + 1; else bad := bad + 1; out := out || 'A NUMBER DEEP IN A LONG NOTE IS IN THE WORDS SHOWN IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('heat pump', 'p', p1, 'diary') is not null and pg_temp.qzf('PUMPS, heat!', 'p', p1, 'notes') is not null), false) then out := out || 'any order, capitals, commas and a plain s; '; good := good + 1; else bad := bad + 1; out := out || 'ANY ORDER, CAPITALS, COMMAS AND A PLAIN S IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('qzwhanau', 'p', p2, null)->>'top' = 'true' and pg_temp.qzf('qzwhānau', 'p', p2, null) is not null), false) then out := out || 'with or without a macron; '; good := good + 1; else bad := bad + 1; out := out || 'WITH OR WITHOUT A MACRON IS WRONG; '; end if;
  if coalesce((pg_temp.qzn('zroomnotes') and pg_temp.qzf('qzroomn', 'h', h1, 'room') is not null), false) then out := out || 'from the start of a word, not its middle; '; good := good + 1; else bad := bad + 1; out := out || 'FROM THE START OF A WORD, NOT ITS MIDDLE IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('12 qzexample st', 'h', h1, null)->>'top' = 'true' and pg_temp.qzf('qzexample street', 'h', h1, null) is not null), false) then out := out || 'st and street are one; '; good := good + 1; else bad := bad + 1; out := out || 'ST AND STREET ARE ONE IS WRONG; '; end if;
  if coalesce(((select count(*) from public.search_rows() z where z.k = 'aka' and z.pid is not null and z.t[1] ~ 'Qzkeeper') = 1), false) then out := out || 'an old address the one kept already says is not said again; '; good := good + 1; else bad := bad + 1; out := out || 'AN OLD ADDRESS THE ONE KEPT ALREADY SAYS IS NOT SAID AGAIN IS WRONG; '; end if;
  if coalesce((array_to_string(public.search_words('02/12/2024 9:30'), ' ') !~ '[0-9]{5}' and array_to_string(public.search_words('jo 02-12-2024 9'), ' ') !~ '[0-9]{5}' and array_to_string(public.search_words('02-12-2024'), ' ') !~ '[0-9]{5}' and array_to_string(public.search_words('jo +64 21 555 0147'), ' ') ~ '64215550147'), false) then out := out || 'a date is not a phone number; '; good := good + 1; else bad := bad + 1; out := out || 'A DATE IS NOT A PHONE NUMBER IS WRONG; '; end if;
  if coalesce((public.agent_search('12 Qzexample Street')->'found'->0->>'id' = h1::text), false) then out := out || 'number 12 comes before number 120; '; good := good + 1; else bad := bad + 1; out := out || 'NUMBER 12 COMES BEFORE NUMBER 120 IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('jo qzroomnotes', 'h', h1, 'room') is not null and pg_temp.qzf('qzsample qzdiarywords', 'p', p1, 'diary') is not null), false) then out := out || 'a name and a word together; '; good := good + 1; else bad := bad + 1; out := out || 'A NAME AND A WORD TOGETHER IS WRONG; '; end if;
  if coalesce((pg_temp.qzn('qzroomnotes qzdisclosure')), false) then out := out || 'two words in two different lines are not one find; '; good := good + 1; else bad := bad + 1; out := out || 'TWO WORDS IN TWO DIFFERENT LINES ARE NOT ONE FIND IS WRONG; '; end if;
  if coalesce(((public.agent_search('q'))->'found' = '[]'::jsonb and (public.agent_search(null))->'found' = '[]'::jsonb and (public.agent_search('  !! '))->'found' = '[]'::jsonb and (public.agent_search('%_'))->'found' = '[]'::jsonb), false) then out := out || 'under two letters, it doesn''t look; '; good := good + 1; else bad := bad + 1; out := out || 'UNDER TWO LETTERS, IT DOESN''T LOOK IS WRONG; '; end if;
  if coalesce((jsonb_typeof(public.agent_search('a.b*c(d[e]{2}\1|$^ ''" <b>')->'found') = 'array'), false) then out := out || 'odd marks are only marks; '; good := good + 1; else bad := bad + 1; out := out || 'ODD MARKS ARE ONLY MARKS IS WRONG; '; end if;
  begin perform public.agent_search(repeat('a', 201)); bad := bad + 1; out := out || 'OVER 200 LETTERS WAS ALLOWED; '; exception when others then if position('too long' in sqlerrm) > 0 then out := out || 'over 200 letters: refused; '; good := good + 1; else bad := bad + 1; out := out || 'OVER 200 LETTERS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  j := public.agent_search('qz');
  if coalesce(((select bool_and(t.ok) from (select (e.v->>'top')::boolean <= lag((e.v->>'top')::boolean, 1, true) over (partition by e.v->>'k' order by e.n) ok from jsonb_array_elements(j->'found') with ordinality e(v, n)) t)), false) then out := out || 'names first; '; good := good + 1; else bad := bad + 1; out := out || 'NAMES FIRST IS WRONG; '; end if;
  if coalesce(((j->'total'->>'h')::int >= 2 and jsonb_array_length((select e.v->'lines' from jsonb_array_elements(j->'found') e(v) where e.v->>'id' = h1::text)) = 12 and (select (e.v->>'n')::int from jsonb_array_elements(j->'found') e(v) where e.v->>'id' = h1::text) > 12), false) then out := out || 'twelve lines come, and how many there are; '; good := good + 1; else bad := bad + 1; out := out || 'TWELVE LINES COME, AND HOW MANY THERE ARE IS WRONG; '; end if;

  -- ── one thing, once; the versions of an appraisal; the one kept ──
  j := pg_temp.qzf('qzversions', 'h', h1, 'appraisal');
  if coalesce(((j->>'n')::int = 1 and j->'line'->>'to' = 'appraisals/' || a2), false) then out := out || 'an appraisal with two versions is there once, its newest; '; good := good + 1; else bad := bad + 1; out := out || 'AN APPRAISAL WITH TWO VERSIONS IS THERE ONCE, ITS NEWEST IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('qzpara', 'h', h1, 'appraisal')->'line'->>'to' = 'appraisals/' || a1), false) then out := out || 'and an older one where only it has the words; '; good := good + 1; else bad := bad + 1; out := out || 'AND AN OLDER ONE WHERE ONLY IT HAS THE WORDS IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('qzpara', 'h', h1, 'appraisal')->'line'->>'a' = 'Qzheading'), false) then out := out || 'it says which heading; '; good := good + 1; else bad := bad + 1; out := out || 'IT SAYS WHICH HEADING IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('qzdiarywords', 'p', p1, 'diary')->'line'->'w' = '["Wiremu Qzwhānau"]'::jsonb and jsonb_array_length(pg_temp.qzf('qzdiarywords', 'h', h1, 'diary')->'line'->'w') = 2), false) then out := out || 'a diary line says who with; '; good := good + 1; else bad := bad + 1; out := out || 'A DIARY LINE SAYS WHO WITH IS WRONG; '; end if;
  if coalesce(((select count(*) from jsonb_array_elements(public.agent_search('qzoldname')->'found')) = 1 and (select count(*) from jsonb_array_elements(public.agent_search('qzroomnotes')->'found')) = 1), false) then out := out || 'a joined person or home is only ever the one kept; '; good := good + 1; else bad := bad + 1; out := out || 'A JOINED PERSON OR HOME IS ONLY EVER THE ONE KEPT IS WRONG; '; end if;
  if coalesce((position('Qzremoved' in public.agent_search('qzstillshown')::text) = 0 and position('Qzgone Road' in public.agent_search('qzstillshown')::text) = 0), false) then out := out || 'an entry about a removed home doesn''t name it; '; good := good + 1; else bad := bad + 1; out := out || 'AN ENTRY ABOUT A REMOVED HOME DOESN''T NAME IT IS WRONG; '; end if;

  insert into public.crm_communications (channel, summary, occurred_at) values ('call', 'Qzrang, no answer', now() - interval '6 days') returning id into e5; insert into public.crm_communication_links (communication_id, contact_id) values (e5, p1);
  insert into public.crm_communications (channel, summary, occurred_at) values ('call', 'Qzrang, no answer', now() - interval '5 days') returning id into e5; insert into public.crm_communication_links (communication_id, contact_id) values (e5, p1);
  if coalesce(((pg_temp.qzf('qzrang', 'p', p1, 'diary')->>'n')::int = 2), false) then out := out || 'the same words on two days are two lines; '; good := good + 1; else bad := bad + 1; out := out || 'THE SAME WORDS ON TWO DAYS ARE TWO LINES IS WRONG; '; end if;
  select sum(s.n_tup_ins + s.n_tup_upd + s.n_tup_del) into n0 from pg_stat_xact_all_tables s;

  end if;
  if parts = 1 or part = 8 then
  -- ── only this one ──
  j := public.agent_search('qzdiarywords', jsonb_build_object('person', pold));
  if coalesce((j->'only'->>'id' = p1::text and jsonb_array_length(j->'found') = 1 and j->'found'->0->>'id' = p1::text and not (j ? 'people') and not (j ? 'also')), false) then out := out || 'only this person, even by an old record''s id, and no lawyers or counts; '; good := good + 1; else bad := bad + 1; out := out || 'ONLY THIS PERSON, EVEN BY AN OLD RECORD''S ID, AND NO LAWYERS OR COUNTS IS WRONG; '; end if;
  j := public.agent_search('qzpricing', jsonb_build_object('home', h1));
  if coalesce((j->'found'->0->'lines'->0->>'private' = 'true' and j->'only'->>'k' = 'h'), false) then out := out || 'a pricing note in a search of one home is marked private; '; good := good + 1; else bad := bad + 1; out := out || 'A PRICING NOTE IN A SEARCH OF ONE HOME IS MARKED PRIVATE IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('qzcompprivate', 'h', h1, 'comppricing')->'line'->>'private' = 'true' and pg_temp.qzf('qzhomeprivate', 'h', h1, 'homenote')->'line'->>'private' = 'true'), false) then out := out || 'so are a comparable''s, and a property note only he sees; '; good := good + 1; else bad := bad + 1; out := out || 'SO ARE A COMPARABLE''S, AND A PROPERTY NOTE ONLY HE SEES IS WRONG; '; end if;
  if coalesce((pg_temp.qzf('qzheartwords', 'h', h1, 'answer:first_visit')->'line'->>'private' = 'true' and pg_temp.qzf('qzvisitanswer', 'h', h1, 'answer:first_visit')->'line'->>'private' = 'false'), false) then out := out || 'the client heart is private, another answer isn''t; '; good := good + 1; else bad := bad + 1; out := out || 'THE CLIENT HEART IS PRIVATE, ANOTHER ANSWER ISN''T IS WRONG; '; end if;
  if coalesce((public.agent_search('qzgone', jsonb_build_object('home', hgone))->'only' = 'null'::jsonb and public.agent_search('qzroom', jsonb_build_object('home', hgone))->'found' = '[]'::jsonb), false) then out := out || 'nothing for a home in removed; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING FOR A HOME IN REMOVED IS WRONG; '; end if;
  begin perform public.agent_search('sample', jsonb_build_object('Home', h1)); bad := bad + 1; out := out || 'A CHOICE IT DOESN''T KNOW WAS ALLOWED; '; exception when others then if position('from the list' in sqlerrm) > 0 then out := out || 'a choice it doesn''t know: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A CHOICE IT DOESN''T KNOW FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_search('sample', '{"home":null}'); bad := bad + 1; out := out || 'A HOME WITH NO ID WAS ALLOWED; '; exception when others then if position('from the list' in sqlerrm) > 0 then out := out || 'a home with no id: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A HOME WITH NO ID FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_search('sample', '[1]'); bad := bad + 1; out := out || 'NOT A CHOICE AT ALL WAS ALLOWED; '; exception when others then if position('from the list' in sqlerrm) > 0 then out := out || 'not a choice at all: refused; '; good := good + 1; else bad := bad + 1; out := out || 'NOT A CHOICE AT ALL FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_search('sample', '{"home":"12"}'); bad := bad + 1; out := out || 'A BROKEN ID IS REFUSED, NEVER EVERYTHING WAS ALLOWED; '; exception when others then if position('from the list' in sqlerrm) > 0 then out := out || 'a broken id is refused, never everything: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A BROKEN ID IS REFUSED, NEVER EVERYTHING FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_search('sample', jsonb_build_object('home', h1, 'person', p1)); bad := bad + 1; out := out || 'BOTH AT ONCE WAS ALLOWED; '; exception when others then if position('from the list' in sqlerrm) > 0 then out := out || 'both at once: refused; '; good := good + 1; else bad := bad + 1; out := out || 'BOTH AT ONCE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  -- ── lawyers and agents, letters, sales ──
  j := public.agent_search('qzlawyer');
  if coalesce((j->'people'->>'n' = '1' and j->'people'->'rows'->0->>'list' = 'lawyers' and j->'people'->'rows'->0->>'id' = law::text and (j->'people'->'rows'->0->>'top')::boolean), false) then out := out || 'a lawyer by name; '; good := good + 1; else bad := bad + 1; out := out || 'A LAWYER BY NAME IS WRONG; '; end if;
  if coalesce((public.agent_search('qzagent')->'people'->'rows'->0->>'list' = 'agents' and public.agent_search('035550188')->'people'->>'n' = '1'), false) then out := out || 'an agent by name, a lawyer by phone; '; good := good + 1; else bad := bad + 1; out := out || 'AN AGENT BY NAME, A LAWYER BY PHONE IS WRONG; '; end if;
  if coalesce((public.agent_search('qzsale')->'also'->>'sales' = '2' and (public.agent_search('qzsale')->'also'->>'sales')::int = (public.agent_sales_library('{"q":"qzsale"}')->>'total')::int), false) then out := out || 'sales: the same number as the sales library''s own; '; good := good + 1; else bad := bad + 1; out := out || 'SALES: THE SAME NUMBER AS THE SALES LIBRARY''S OWN IS WRONG; '; end if;
  if coalesce(((public.agent_search('street')->'also'->>'letters')::int = (public.agent_outreach('street', '{"limit":1}')->>'total')::int), false) then out := out || 'letters: the same number as prospecting''s own; '; good := good + 1; else bad := bad + 1; out := out || 'LETTERS: THE SAME NUMBER AS PROSPECTING''S OWN IS WRONG; '; end if;
  if coalesce((length(public.search_snip(repeat('Lorem ipsum dolor ', 60) || 'the Qzsnīp word ' || repeat('sit amet elit ', 60), public.search_words('qzsnip'))) between 100 and 240 and position('Qzsnīp' in public.search_snip(repeat('Lorem ipsum dolor ', 60) || 'the Qzsnīp word ' || repeat('sit amet elit ', 60), public.search_words('qzsnip'))) > 0), false) then out := out || 'long words are cut round what was found; '; good := good + 1; else bad := bad + 1; out := out || 'LONG WORDS ARE CUT ROUND WHAT WAS FOUND IS WRONG; '; end if;
  if coalesce((position('O''Qzbrien' in public.search_snip(repeat('Lorem ipsum dolor ', 60) || 'the O''Qzbrien roof ' || repeat('sit amet elit ', 60), public.search_words('oqzbrien'))) > 0), false) then out := out || 'an apostrophe too; '; good := good + 1; else bad := bad + 1; out := out || 'AN APOSTROPHE TOO IS WRONG; '; end if;

  end if;
  select sum(s.n_tup_ins + s.n_tup_upd + s.n_tup_del) into n1 from pg_stat_xact_all_tables s;
  if coalesce((n1 = n0), false) then out := out || 'nothing was written; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING WAS WRITTEN IS WRONG; '; end if;
  t0 := clock_timestamp(); perform public.agent_search('heat pump'); out := out || 'one search: ' || round(extract(epoch from clock_timestamp() - t0) * 1000) || ' ms; ';
  raise exception 'ROLLBACK % good, % WRONG: %', good, bad, out;
end $t$;
