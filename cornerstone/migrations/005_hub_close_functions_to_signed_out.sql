-- The new helper functions answer nothing useful to a signed-out visitor, but they should not be callable by one at all.
revoke execute on function public.leads_group(text), public.leads_role(text), public.is_leader(), public.has_office(text), public.in_group(text),
  public.can_edit_sop(text), public.sees_vetting(), public.sees_receipts(), public.runs_bookings(), public.vetting_states(),
  public.flag_supply(uuid, boolean), public.request_cover(uuid, text), public.cancel_cover(uuid) from public, anon;
