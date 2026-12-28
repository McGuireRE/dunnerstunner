-- Undo of 117 (tenure in the comparison). Put the old page back and the old doc-prefill first: both read the new columns. The three replaced functions go
-- back to the text they had, checked; then 117's own functions, triggers and columns go, and with them every tenure looked up or tapped since (the
-- sellers' own, on the property profile, is not touched).
-- Once an appraisal has been SENT with 117 live (look 15), the old page draws that copy at look 1, so the sellers would see it change. This then stops.
-- Instead of the old page: keep src/appraisal-core.js (it draws look 15) but take 'title_type' out of its YOURS_KEYS, so drafts have no Tenure row; keep the
-- .apv-ten styles and the sellers' tap listener in app.js; take the "Tenure of this home" block and its look-up out of app.js. Publish that, put the old
-- doc-prefill back as above (it asks for the columns by name), then run this with, in the same call and before the block:
--   set local app.tenure_undo = 'the page still draws look 15';
do $undo$   -- one statement, so all of it happens or none of it
declare d text;
begin
  set local lock_timeout = '5s';
  if coalesce(current_setting('app.tenure_undo', true), '') <> 'the page still draws look 15' and exists (select 1 from public.appraisal_snapshots where (content->>'look')::int >= 15) then
    raise exception 'An appraisal has been sent with tenure in it (look 15). Nothing was undone: read the top of 117_tenure_undo.sql first';
  end if;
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
  drop function public.agent_comp_tenure(uuid, text, text, text, text), public.appraisal_comp_tenure(), public.tenure_address_moved(), public.tenure_known(text, text, uuid, uuid),
    public.tenure_give(text, text, uuid, uuid, text, text, boolean), public.tenure_same_home(text, text, text, text), public.tenure_key(text, text);
  alter table public.market_sales drop column tenure, drop column tenure_source;
  alter table public.for_sale_homes drop column tenure, drop column tenure_source;
  alter table public.appraisal_comps drop column tenure, drop column tenure_source;
end $undo$;
