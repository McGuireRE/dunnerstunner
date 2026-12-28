-- Undoes 119. Put the old page back first. It stops if anyone has agreed by tapping: that is a signed record and stays, and so does what made it.
-- Requests for a fee discussion are history too: it stops if there are any. Take a copy and ask Tim before going further.
set local lock_timeout = '5s';
do $x$ begin
  if exists (select 1 from public.signatures where snapshot->>'signing_method' = 'Agreed by tapping') then raise exception 'Someone has agreed by tapping, so 119 stays'; end if;
  if exists (select 1 from public.appraisal_events where kind in ('fee_asked', 'fee_offered')) then raise exception 'There are requests for a fee discussion, so 119 stays'; end if;
end $x$;
drop function public.vendor_signup_agree(uuid, jsonb, jsonb, text), public.vendor_signup_tick(uuid, text, jsonb), public.vendor_signup_read(uuid), public.vendor_signup_state(uuid), public.signup_live(uuid, boolean), public.signin_code_at(), public.signup_code_claim(uuid),
  public.agent_signup_close(uuid), public.agent_signup_open(uuid, uuid, uuid, text, jsonb), public.agent_fee_offer(uuid, text), public.vendor_fee_ask(uuid, jsonb), public.agent_agreement_summary(text, int, text, text, boolean),
  public.agent_signup_settings_save(jsonb, jsonb), public.fee_pick(jsonb), public.fee_missing(jsonb), public.fee_num(jsonb);
drop table public.signup_opens, public.agreement_summaries, public.signup_settings;
alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed'));
