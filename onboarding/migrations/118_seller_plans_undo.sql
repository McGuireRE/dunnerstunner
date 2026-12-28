-- Undo of 118 (sellers' plans on page two, Tim's check, the example pictures). Put the old page back first: the new one reads the new column and functions.
-- 118 comes off before 117: 117's own undo checks for the text this puts back.
-- Once an appraisal has been SENT with 118 live (look 16), the old page draws that copy at look 1, so the sellers would see it change. This then stops.
-- Instead of the old page: keep src/appraisal-core.js, which draws look 16, and take the three plan screens (src/plan-ui.js and what calls it) out of the page.
-- Publish that, then run this with, in the same call and before the block:  set local app.plans_undo = 'the page still draws look 16';
-- One thing stays as 118 left it, on purpose: vendor_appraisal_plan_save can't be called by someone not signed in (it refused them anyway).
-- What Tim settled and what sellers sent are records, and stay: the old page shows a row from 'from-tim' in "Plans they built" as one more plan. The example
-- pictures' list goes with its column; the files stay in site-public/about, and every sent copy keeps its own.
do $undo$   -- one statement, so all of it happens or none of it
declare d text;
begin
  set local lock_timeout = '5s';
  if coalesce(current_setting('app.plans_undo', true), '') <> 'the page still draws look 16' and exists (select 1 from public.appraisal_snapshots where (content->>'look')::int >= 16) then
    raise exception 'An appraisal has been sent with the new pages (look 16). Nothing was undone: read the top of 118_seller_plans_undo.sql first';
  end if;
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, $q$ in (public.ap_closer_button_old(), public.ap_closer_button_new())
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_16()))$q$, $q$ = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new()))$q$);
  d := regexp_replace(d, '  if exists \(select 1 from jsonb_array_elements\(secs\) s where s->>''type'' = ''plans''\) then   -- 118\n.*?\n  end if;\n\n', '');
  d := replace(d, '''look'', 16,', '''look'', 15,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '6dfe4b5bfdd0133152177947f3b9ef85' then
    raise exception 'appraisal_snapshot_build has been changed again since 118. Nothing was undone: take its lines out by hand'; end if;
  -- 037's, as it was
  execute $f$create or replace function public.vendor_appraisal_plan_save(p_snapshot uuid, p_plan jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); k text; v jsonb; pid uuid; ev bigint; clean jsonb := '{}'::jsonb; n int := 0;
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found or s.id is distinct from public.appraisal_vendor_newest(s.chain_id) then raise exception 'Not found'; end if;
  if p_plan is null or jsonb_typeof(p_plan) <> 'object' or jsonb_typeof(p_plan->'sel') is distinct from 'object' then raise exception 'That plan couldn''t be read. Build it again'; end if;
  for k, v in select * from jsonb_each(p_plan->'sel') loop
    n := n + 1;
    if n > 80 or k !~ '^[a-z0-9_]{1,40}$' or jsonb_typeof(v) <> 'number' or (v #>> '{}')::numeric <> round((v #>> '{}')::numeric) or (v #>> '{}')::numeric not between 1 and 99 then
      raise exception 'That plan couldn''t be read. Build it again';
    end if;
    clean := clean || jsonb_build_object(k, (v #>> '{}')::int);
  end loop;
  if n = 0 then raise exception 'Choose at least one item for your plan'; end if;
  if jsonb_typeof(p_plan->'total') is distinct from 'number' or (p_plan->>'total')::numeric not between 0 and 1000000 then raise exception 'That plan couldn''t be read. Build it again'; end if;
  -- one current plan per person per appraisal, the earlier ones kept as superseded; at most 10 saves per person per version
  perform pg_advisory_xact_lock(hashtext('appraisal plan ' || s.chain_id::text || ' ' || em));
  if (select count(*) from public.appraisal_vendor_plans where snapshot_id = s.id and email = em) >= 10 then
    -- how to reach Tim, as his switches are now (site_profile_public: off stays off); with every way off, a neutral line
    raise exception '%', 'Your plan has been saved 10 times, which is as many as can be kept. '
      || coalesce(nullif(public.appraisal_tim_reach(public.site_profile_public()), ''), 'Get in touch with Tim') || ' to change it';
  end if;
  update public.appraisal_vendor_plans set superseded_at = now() where chain_id = s.chain_id and email = em and superseded_at is null;
  insert into public.appraisal_vendor_plans (snapshot_id, chain_id, property_id, email, user_id, plan)
    values (s.id, s.chain_id, s.property_id, em, auth.uid(), jsonb_strip_nulls(jsonb_build_object('sel', clean,
      'band', case when coalesce(p_plan->>'band', '') ~ '^[a-z0-9_]{1,40}$' then p_plan->>'band' end, 'total', round((p_plan->>'total')::numeric, 2),
      'on_request', case when jsonb_typeof(p_plan->'on_request') = 'number' and (p_plan->>'on_request')::numeric between 0 and 80 then (p_plan->>'on_request')::int end)))
    returning id into pid;
  -- Tim is told once per person per copy; later saves show on his Needs you item and the appraisal page (they read the current plan)
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'plan_built', em, jsonb_build_object('plan_id', pid, 'total', round((p_plan->>'total')::numeric, 2)))
    on conflict (snapshot_id, actor) where kind = 'plan_built' do nothing returning id into ev;
  return jsonb_build_object('plan_id', pid, 'event_id', ev);
end $$$f$;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_appraisal_plan_save(uuid,jsonb)'::regprocedure)) <> '62298faf35cc2e6e8a1986162ddcda2c' then
    raise exception 'vendor_appraisal_plan_save did not come back as it was. Nothing was undone'; end if;
  drop function public.agent_appraisal_plan_settle(uuid, jsonb, uuid[], jsonb, jsonb, boolean), public.vendor_appraisal_plan(uuid), public.appraisal_plan_clean(jsonb, jsonb, boolean), public.appraisal_plan_closed(uuid),
    public.agent_example_picture(text, text), public.example_kind_ok(text), public.ap_closer_button_16();
  alter table public.site_profile drop constraint site_profile_example_pictures_ok, drop column example_pictures;
end $undo$;
