-- 136: the line beside the kicker (Tim, 5:44pm and his card at 5:58pm, 1 January 2027: "Yes, always show it").
-- His usual percentage is private. This hands that one figure, and nothing else of his settings, to a seller whose last page is open to them now
-- (signup_live: their own email, his tap, their code, the hour), and only when a kicker is on that page. Null otherwise. It changes nothing.
create function public.vendor_kicker_beside(p_snapshot uuid) returns text language sql stable security definer set search_path = public as $$
  select nullif(btrim(s.usual->>'pct'), '') from public.signup_live(p_snapshot, true) o join public.agreements ag on ag.id = o.agreement_id cross join public.signup_settings s
   where ag.config->>'aboveType' = 'split' or exists (select 1 from jsonb_array_elements(coalesce(o.offers, '[]'::jsonb)) v where v->>'aboveType' = 'split')
   limit 1 $$;
revoke all on function public.vendor_kicker_beside(uuid) from public, anon, authenticated;
grant execute on function public.vendor_kicker_beside(uuid) to authenticated;
