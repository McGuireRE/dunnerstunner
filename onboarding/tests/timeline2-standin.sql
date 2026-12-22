-- A local PostgreSQL stand-in addition for migration 075's rollback test (tests/timeline2-rollback.js). LOCAL PostgreSQL ONLY, NEVER the
-- live project (live has all of this already). Chain: tests/timeline-standin.sql's (to 072), then 073 as a real migration, then this
-- file, then 074 as a real migration, then the block.
-- 075's "Offer fell over" calls agent_set_stage (009), which the chain leaves out, with agent_end_agency (002) that it can call; 074 needs
-- appraisal_expires_at (037). Each is copied word for word from its migration; agent_set_stage gives the live function's fingerprint
-- (md5 of pg_get_functiondef c72101951f4b9f8683a13a0e78cad184, read with a SELECT on 23 December 2026).
-- email_log (the emails sent; 058's property_remove_block reads it) is the live table's columns, empty, with nobody's direct access.
-- Build: psql -v ON_ERROR_STOP=1 -f this file.
create or replace function public.appraisal_expires_at(p_sealed_at timestamptz) returns timestamptz
language sql immutable set search_path = public as $$
  select ((p_sealed_at at time zone 'UTC') + interval '3 months') at time zone 'UTC'
$$;

create or replace function public.agent_end_agency(a uuid, reason text) returns void language plpgsql security definer set search_path = public as $$
declare pid uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.agreements set status = case when status = 'cancelled' then status else 'ended' end, ended_at = coalesce(ended_at, now()) where id = a returning property_id into pid;
  update public.aml_files set retain_until = (now() at time zone 'Pacific/Auckland')::date + interval '5 years' where agreement_id = a and retain_until is null;
  perform public.log_event(a, coalesce(auth.jwt()->>'email','agent'), 'agency_ended', jsonb_build_object('reason', reason));
  if pid is not null and not exists (select 1 from public.agreements x where x.property_id = pid and x.id <> a and x.status not in ('ended','cancelled')) then
    update public.properties set stage = case when reason = 'Sold and settled' then 'settled' else 'withdrawn' end, stage_at = now() where id = pid;
  end if;
end $$;
revoke all on function public.agent_end_agency(uuid, text) from public, anon;
grant execute on function public.agent_end_agency(uuid, text) to authenticated;

create or replace function public.agent_set_stage(pid uuid, p_stage text, p_reason text default null, p_confirmed boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  pr public.properties;
  why text := nullif(trim(coalesce(p_reason, '')), '');
  who text := coalesce(auth.jwt()->>'email', 'agent');
  live_ids uuid[]; newest uuid; x uuid; cur int; nxt int; went_back boolean := false;
  rk constant text[] := array['signed','live','under_offer','sold'];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_confirmed is not true then raise exception 'Please confirm the change first'; end if;
  if p_stage is null or p_stage not in ('live','under_offer','sold','settled','withdrawn') then raise exception 'That is not a stage you can set here'; end if;
  select * into pr from public.properties where id = pid for update;
  if not found then raise exception 'Property not found'; end if;
  if pr.stage in ('settled','withdrawn') then raise exception 'This property has finished. Start it again from an appraisal first'; end if;
  if pr.stage <> all (rk) then raise exception 'The agreement has to be signed and countersigned first'; end if;
  if pr.stage = p_stage then raise exception 'It is already at that stage'; end if;
  select array_agg(id order by created_at) into live_ids
    from public.agreements where property_id = pid and status not in ('ended','cancelled');
  if live_ids is null then raise exception 'There is no agreement in force on this property'; end if;
  select id into newest from public.agreements where id = any (live_ids) and status = 'countersigned' order by created_at desc, id limit 1;
  if newest is null then raise exception 'Countersign the agreement first'; end if;
  cur := array_position(rk, pr.stage);

  if p_stage in ('live','under_offer','sold') then
    nxt := array_position(rk, p_stage);
    if nxt < cur then
      went_back := true;
      if why is null or length(why) < 3 then raise exception 'Say why you are going back'; end if;
    elsif pr.stage = 'signed' and p_stage <> 'live' then
      raise exception 'Put it on the market first';
    end if;
    update public.properties set stage = p_stage, stage_at = now() where id = pid;
  elsif p_stage = 'settled' then
    if pr.stage <> 'sold' then raise exception 'Mark it sold before it is settled'; end if;
    foreach x in array live_ids loop perform public.agent_end_agency(x, 'Sold and settled'); end loop;
  else
    foreach x in array live_ids loop perform public.agent_end_agency(x, 'Withdrawn'); end loop;
  end if;

  insert into public.property_events (property_id, agreement_id, actor, kind, detail)
    values (pid, newest, who, case when went_back then 'stage_back' else 'stage_changed' end,
            jsonb_strip_nulls(jsonb_build_object('from', pr.stage, 'to', p_stage, 'reason', why)));
  perform public.log_event(newest, who, case when went_back then 'stage_back' else 'stage_changed' end,
            jsonb_strip_nulls(jsonb_build_object('from', pr.stage, 'to', p_stage, 'reason', why)));
  return jsonb_build_object('from', pr.stage, 'to', p_stage, 'agreement_id', newest);
end $$;
revoke execute on function public.agent_set_stage(uuid, text, text, boolean) from public, anon;
grant execute on function public.agent_set_stage(uuid, text, text, boolean) to authenticated;

create table if not exists public.email_log (
  id bigint generated always as identity primary key,
  agreement_id uuid references public.agreements(id),
  at timestamptz not null default now(),
  kind text not null,
  recipients text not null,
  subject text not null,
  ok boolean not null,
  error text
);
alter table public.email_log enable row level security;
revoke all on public.email_log from anon, authenticated;
