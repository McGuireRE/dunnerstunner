-- Undo of 117 (tenure in the comparison). Put the old page back and the old doc-prefill first: both read the new columns. Copies sent at look 15 stay
-- as sealed. The three replaced functions go back to the text they had, checked; then 117's own functions, triggers and columns go, and with them
-- every tenure looked up or tapped since (the sellers' own, on the property profile, is not touched).
do $undo$   -- one statement, so all of it happens or none of it
declare d text;
begin
  set local lock_timeout = '5s';
  d := pg_get_functiondef('public.ap_subject(jsonb,boolean)'::regprocedure);
  d := replace(d, '''parking'', ''cv'', ''tenure'')', '''parking'', ''cv'')');
  d := replace(d, ' and (k <> ''tenure'' or v #>> ''{}'' in (''Freehold'', ''Leasehold'', ''Cross-lease'', ''Unit title'', ''Company share''))', '');
  execute d;
  d := pg_get_functiondef('public.agent_appraisal_new_version(uuid)'::regprocedure);
  d := replace(d, 'c.photo_hints, c.tenure, c.tenure_source)', 'c.photo_hints)');
  d := replace(d, 'photo_hints, tenure, tenure_source)', 'photo_hints)');
  execute d;
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, '''tenure'', c.tenure, ', '');
  d := replace(d, '''look'', 15,', '''look'', 14,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.ap_subject(jsonb,boolean)'::regprocedure)) <> '664d72b8e182adadee924c6c153965be'
     or md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure)) <> 'cd2c6a15d4a94b31bb48432f32608a51'
     or md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> 'be3cdf2c19df91fb557f1c9023f36f8b' then
    raise exception 'A function 117 replaced has been changed again since. Nothing was undone: take its lines out by hand';
  end if;
  drop trigger appraisal_comps_c_tenure on public.appraisal_comps;
  drop trigger market_sales_tenure on public.market_sales;
  drop trigger for_sale_homes_s_tenure on public.for_sale_homes;
  drop function public.agent_comp_tenure(uuid, text, text, text, text), public.appraisal_comp_tenure(), public.tenure_address_moved(), public.tenure_same_home(text, text, text, text);
  alter table public.market_sales drop column tenure, drop column tenure_source;
  alter table public.for_sale_homes drop column tenure, drop column tenure_source;
  alter table public.appraisal_comps drop column tenure, drop column tenure_source;
end $undo$;
