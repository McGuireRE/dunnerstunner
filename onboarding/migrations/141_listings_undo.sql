-- Undoes 141. Put the old page and the two old functions in fn/ (tell-claude, property-lookup) back first. Nothing kept is lost: what the alerts said, the runs and every tap at a door
-- stay in their tables, closed to everybody, with the filings; a table with nothing in it goes. A home an alert put on his For-sale list, and nobody has touched since, comes off it as one
-- removed; one he has answered about, run a door knock round, put on an appraisal or changed stays. It stops, with nothing undone, if any function it changed has been changed again since.
-- (To put 141 on again after that: the tables that stayed are still there, so its "create table" lines would have to come out first.)
set local lock_timeout = '5s';
do $off$
begin
  if not pg_try_advisory_xact_lock(hashtext('public.listings')) then raise exception 'Busy, try again'; end if;
  update public.for_sale_homes h set status = 'withdrawn', field_sources = h.field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'claude', 'at', now(), 'why', 'removed'))
   where h.source = 'alert' and h.status = 'for_sale' and h.checked_on is null and h.note = '' and h.photos = '[]' and h.tenure is null and h.listing_id is null and h.not_sale_ids = '{}'
     and not exists (select 1 from jsonb_each(h.field_sources) q where q.value->>'source' <> 'alert') and not exists (select 1 from public.appraisal_comps c where c.for_sale_id = h.id) and not exists (select 1 from public.door_runs d where d.home_id = h.id);
end $off$;
do $change$
declare r record; d text;
begin
  for r in select * from (values
    (1, 'public.for_sale_json(public.for_sale_homes, jsonb)', '5e6beb766dde93bb96a156500af62b5e', $a$'ask', h.status = 'for_sale' and td$a$, $b$'ask', h.status = 'for_sale' and not public.listing_followed(h.id) and td$b$),
    (2, 'public.agent_for_sale_list(jsonb)', '30a1c231f2fea27387e3c812e8518801', $a$>= 84 ask,$a$, $b$>= 84 and not public.listing_followed(h.id) ask,$b$),
    (3, 'public.agent_for_sale_list(jsonb)', '', $a$coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed'))$a$, $b$coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed')
        and case f->>'from' when 'mine' then not public.listing_only_alert(h) when 'alert' then public.listing_followed(h.id) else true end)   -- 141$b$),
    (4, 'public.agent_for_sale_near(uuid)', 'a3d29f6e856ed07311fd47c16cfd0b71', $a$then 1 else 2 end g$a$, $b$then case when public.listing_only_alert(h) then 3 else 1 end when public.listing_only_alert(h) then 4 else 2 end g$b$),
    (5, 'public.agent_for_sale_near(uuid)', '', $a$o.address collate "C", o.id) n from o)$a$, $b$o.address collate "C", o.id) n from o where o.g < 4)   -- 141: an alert's home comes after his own, and only near here$b$),
    (6, 'public.agent_for_sale_near(uuid)', '', $a$when 1 then 'suburb' else 'other' end$a$, $b$when 1 then 'suburb' when 3 then 'alert' else 'other' end$b$),
    (7, 'public.agent_for_sale_offer(uuid, jsonb)', '5ca61ad8bdd7cd27f9e1f59b148e37ba', $a$            gathered_at = greatest(h.gathered_at, x.gathered_at)
$a$, $b$            gathered_at = greatest(h.gathered_at, x.gathered_at), source = case when h.source = 'alert' then src else h.source end   -- 141: in his pack, so his now
$b$),
    (8, 'public.agent_for_sale_request(uuid, text[])', '20450e2975970be9135a78ba799a9b68', $a$      if found and h.status = 'for_sale' then
$a$, $b$      if found and h.status = 'for_sale' then
        if h.source = 'alert' then update public.for_sale_homes set source = 'tim' where id = h.id; end if;   -- 141: he asked for it by name, so it is his now
$b$),
    (9, 'public.claude_add(text, jsonb)', 'aca3da9ef81f53730925af555c3a8893', $a$    return public.claude_file('entry', 'waiting', ws, tg, dt, null, pr);
$a$, $b$    return public.claude_file('entry', 'waiting', ws, tg, dt, null, pr);
  elsif p_what = 'add_listings' then return public.claude_listings(p);   -- 141
$b$),
    (10, 'public.claude_do(text, text, jsonb)', '3e0ef643bb3887c5a046c0849dc66317', $a$where at > now() - interval '24 hours' order by$a$, $b$where at > now() - interval '24 hours' and kind <> 'listings' order by$b$),
    (11, 'public.claude_do(text, text, jsonb)', '', $a$and state in ('in', 'waiting') and id is distinct$a$, $b$and kind <> 'listings' and state in ('in', 'waiting') and id is distinct$b$),
    (12, 'public.claude_undo_do(uuid, text)', 'c0fc144cd191ae895ec46987017f0cce', $a$  if f.state = 'in' and f.kind = 'step' then
$a$, $b$  if f.state = 'in' and f.kind = 'listings' then md := md || public.listing_alert_undo((md->>'alert')::uuid);   -- 141
  elsif f.state = 'in' and f.kind = 'step' then
$b$),
    (13, 'public.agent_claude_undo(uuid, boolean)', '7d6e7b70bab5d385ecd9191fecb2c89e', $a$  if st = 'in' and f.kind = 'step' then
$a$, $b$  if st = 'in' and f.kind = 'listings' then perform public.listing_alert_back((md->>'alert')::uuid, md->'gone'); md := md - 'gone' - 'kept';   -- 141
  elsif st = 'in' and f.kind = 'step' then
$b$)) v(o, sig, print, find, put) order by o desc loop
    d := pg_get_functiondef(r.sig::regprocedure);
    if (length(d) - length(replace(d, r.put, ''))) <> length(r.put) then raise exception '% has been changed again since 141. Nothing was undone: take its words out by hand', r.sig; end if;
    execute replace(d, r.put, r.find);
    if r.print <> '' and (select md5(prosrc) from pg_proc where oid = r.sig::regprocedure) <> r.print then raise exception '% did not come back as it was. Nothing was undone', r.sig; end if;
  end loop;
  for r in select p.oid::regprocedure as sig from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname in ('agent_listings_home', 'agent_listings', 'agent_listings_looked', 'agent_listing_suburbs', 'agent_listing', 'agent_door_marks', 'agent_listing_add', 'agent_listing_answer',
      'agent_door_run_start', 'agent_door_run', 'agent_door_tick', 'agent_door_run_end', 'agent_door_runs', 'claude_listings', 'door_fits', 'door_might', 'door_numbers', 'door_marks', 'agent_listing_same', 'listing_same', 'listing_is_place', 'listing_out', 'door_person_no', 'door_read', 'door_run_json', 'listing_alert_back', 'listing_alert_undo', 'listing_count', 'listing_followed', 'listing_home_take', 'listing_json', 'listing_line', 'listing_link', 'listing_lock', 'listing_only_alert', 'listing_place', 'listing_price', 'listing_put', 'listing_short', 'listing_unsold')) order by p.proname in ('listing_only_alert', 'listing_json', 'door_run_json') desc loop execute format('drop function %s', r.sig); end loop;
end $change$;
do $tables$
declare t text; n bigint;
begin
  foreach t in array array['door_knocks', 'door_runs', 'listing_sightings', 'listing_alerts'] loop
    execute format('select count(*) from public.%I', t) into n;
    if n = 0 and not (t = 'door_runs' and to_regclass('public.door_knocks') is not null) and not (t = 'listing_alerts' and to_regclass('public.listing_sightings') is not null) then execute format('drop table public.%I', t);
    else execute format('revoke all on public.%I from authenticated', t); end if;
  end loop;
  drop table public.listing_settings;
  if not exists (select 1 from public.for_sale_homes where source = 'alert') then
    alter table public.for_sale_homes drop constraint for_sale_homes_source_check, add constraint for_sale_homes_source_check check (source in ('relab', 'reinz', 'report', 'tim', 'comp')); end if;
  if not exists (select 1 from public.claude_filings where kind = 'listings') then
    alter table public.claude_filings drop constraint claude_filings_kind_check, add constraint claude_filings_kind_check check (kind in ('note', 'contact', 'step', 'lead', 'entry', 'ask')); end if;
end $tables$;
