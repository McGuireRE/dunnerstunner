-- For a LOCAL PostgreSQL stand-in only, before 122 is tried on it: two functions live has and the stand-in template (sl_tpl) doesn't, word for word as live has them
-- (read there on 30 December 2026: vendor_set_legal a537585004acc7c0f2433ed2c444f39f, vendor_upsert_person 29cf1a0b43f7ae3709499ca3ffa1d1b1). Never run on live.
-- Used by tests/quick-listing-race.js and tests/quick-listing-local.js.
CREATE OR REPLACE FUNCTION public.vendor_set_legal(a uuid, choice text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.require_open(a);
  if choice not in ('have','waive') then raise exception 'Invalid choice'; end if;
  update public.agreements set status = 'sent', legal = legal || jsonb_build_object('choice', choice, 'decided_at', now()) where id = a;
  perform public.log_event(a, coalesce(auth.jwt()->>'email','vendor'), 'legal_advice', jsonb_build_object('choice', choice));
end $function$;
CREATE OR REPLACE FUNCTION public.vendor_upsert_person(a uuid, pid uuid, p_legal text, p_pref text, p_email text, p_phone text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare rid uuid;
begin
  perform public.require_open(a);
  if pid is null then
    insert into public.agreement_people (agreement_id, position, legal_name, pref_name, email, phone)
    values (a, coalesce((select max(position) from public.agreement_people where agreement_id = a),0)+1, p_legal, p_pref, p_email, p_phone)
    returning id into rid;
    perform public.log_event(a, coalesce(auth.jwt()->>'email','vendor'), 'person_added', jsonb_build_object('name', p_legal));
  else
    update public.agreement_people set legal_name = p_legal, pref_name = p_pref, phone = p_phone,
      email = case when user_id = auth.uid() then email else p_email end
     where id = pid and agreement_id = a returning id into rid;
  end if;
  return rid;
end $function$;
