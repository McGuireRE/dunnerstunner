-- Takes migration 115 (Professionals) off. The page goes back first. Nothing he added is lost: the four tables stay, read by nothing, and the people he
-- added stay in People. While it is off, joining
-- two people leaves the star and trades of the one that goes on its archived record. 115 can't be applied again over the tables, so to start clean, drop them only once he says what is in them can go.
begin;
set local lock_timeout = '5s';
do $x$ begin if (select md5(p.prosrc) from pg_proc p where p.oid = 'public.person_join_carry(uuid,uuid)'::regprocedure) <> 'ed6305f7e2e5e498666260dc45c5e688' then
  raise exception 'STOPPED: a later job has changed person_join_carry. Take 115''s marked line out of the text that is there now, by hand'; end if; end $x$;
create or replace function public.person_join_carry(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
begin
  if p_dup is null or p_target is null or p_dup = p_target then return; end if;
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, notes, source)
  select p_target, x.property_id, x.role, true, x.started_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.role in ('enquirer', 'open_home_attendee', 'viewing') and x.is_current
  on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else excluded.started_on end, is_current = true, ended_on = null;
  update public.crm_contacts t set card_doc_id = d.card_doc_id from public.crm_contacts d where t.id = p_target and d.id = p_dup and t.card_doc_id is null and public.person_card_fits(p_target, d.card_doc_id);
  perform public.lockedon_join(p_dup, p_target);   -- 107: and what LockedOn has said of them
end $$;
-- double_known keeps its line while the table is there: a join of someone with a row in it would otherwise be refused, as the check for doubles asks
do $x$ declare f text := pg_get_functiondef('public.double_plan(text,uuid,uuid)'::regprocedure); g text; begin
  g := (select string_agg(l, E'\n' order by o) from regexp_split_to_table(f, E'\n') with ordinality q(l, o) where l !~ '-- 115$'); if g = f then raise exception 'double_plan has no line of 115''s'; end if; execute g;
end $x$;
-- the search bar as 114 has it: a professional is found as a register row again
do $x$ begin execute public.professional_search_text('public.search_rows()', false); execute public.professional_search_text('public.agent_search(text,jsonb)', false); end $x$;
drop function public.professional_no_text(text), public.professional_brief(uuid), public.professional_lines(), public.professional_search_text(text, boolean), public.agent_professionals(), public.agent_professional_make(text, uuid, jsonb), public.agent_professional_save(uuid, jsonb), public.agent_professional_order(uuid[]), public.agent_trade_rename(text, text),
  public.agent_details_file(jsonb), public.agent_details_set(uuid, jsonb), public.agent_area_ideas_file(jsonb), public.agent_area_idea(uuid, boolean), public.agent_professional(uuid), public.professional_rows(uuid),
  public.professional_maybe(text, text, text, text, text), public.professional_put(uuid, jsonb), public.professional_join(uuid, uuid), public.professional_join_no(uuid, uuid), public.professional_take(uuid[]),
  public.professional_state(public.professionals), public.professional_kind(public.professionals), public.professional_trades(jsonb), public.professional_page_ok(text), public.agent_professional_site(text, boolean, date, text),
  public.professional_join_says(uuid, uuid), public.professional_regrow(text, uuid, uuid), public.professional_open(text, text[]), public.professional_shut(),
  public.professional_no(uuid, text), public.professional_lists(jsonb, text), public.professional_before(jsonb, uuid), public.professional_said(jsonb), public.professional_ungrow(text, uuid, uuid, jsonb), public.professional_uncopy(uuid, text[]),
  public.professional_left(public.professionals);
commit;
