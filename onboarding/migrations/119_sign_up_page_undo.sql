-- Undoes 119. If 126 (the signing check) is on, take that off first: it leaves a tapped signature to 119's own check. Put the old page back first. It stops if anyone has agreed by tapping: that is a signed record and stays, and so does what made it.
-- Requests for a fee discussion are history too: it stops if there are any. Take a copy and ask Tim before going further.
-- An agreement whose owners were still choosing between fees is left with no fee on it: Tim fills one in, as he does for any other draft.
-- Once an appraisal has been SENT with 119 live (look 17), the old page draws that copy at look 1, so the sellers would see it change. This then stops, as
-- 118's undo does. Instead of the old page: keep src/appraisal-core.js, which draws look 17, and take the sign-up screens (src/signup-ui.js and what calls
-- it) out of the page. Publish that, then run this with, in the same call and first:  set local app.signup_undo = 'the page still draws look 17';
set local lock_timeout = '5s';
do $x$ begin
  if exists (select 1 from public.signatures where snapshot->>'signing_method' = 'Agreed by tapping') then raise exception 'Someone has agreed by tapping, so 119 stays'; end if;
  if exists (select 1 from public.appraisal_events where kind in ('fee_asked', 'fee_offered')) then raise exception 'There are requests for a fee discussion, so 119 stays'; end if;
  if coalesce(current_setting('app.signup_undo', true), '') <> 'the page still draws look 17' and exists (select 1 from public.appraisal_snapshots where (content->>'look')::int >= 17) then
    raise exception 'An appraisal has been sent with the new closing words (look 17). Nothing was undone: read the top of 119_sign_up_page_undo.sql first'; end if;
end $x$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, $q$ in (public.ap_blurb_old(), public.ap_blurb_new())
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_17()))$q$, $q$ = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new()))$q$);
  d := replace(d, '''look'', 17,', '''look'', 16,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> 'f2aacb7e39f4f21212bc91007cc75ef0' then
    raise exception 'appraisal_snapshot_build has been changed again since 119. Nothing was undone: take its lines out by hand'; end if;
end $x$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.ap_pri_set(jsonb)'::regprocedure);
  if (length(d) - length(replace(d, 'Have you spoken to all the agents you plan to?', ''))) <> length('Have you spoken to all the agents you plan to?') or position('Still one or two to go' in d) = 0 then raise exception '119: ap_pri_set is not as expected. Nothing was undone: take its new question out by hand'; end if;
  execute replace(replace(d, 'Have you spoken to all the agents you plan to?', 'Have you met with everyone you planned to?'), 'Still one or two to go', 'Still one or two to see');
end $x$;
drop function public.ap_blurb_17();
drop trigger agreements_offers on public.agreements; drop trigger agreement_people_offers on public.agreement_people; drop function public.signup_offers_hold(), public.signup_people_moved(), public.signup_unsettled(public.agreements);
drop trigger signatures_tapped on public.signatures; drop function public.guard_tapped_signature();
drop function public.vendor_fee_choose(uuid, jsonb), public.agent_fee_together(uuid, timestamptz, jsonb, boolean), public.agent_fee_set(uuid, timestamptz, jsonb), public.signup_settle(uuid, boolean), public.vendor_signup_agree(uuid, jsonb, jsonb, text), public.vendor_signup_tick(uuid, text, jsonb), public.vendor_signup_read(uuid), public.vendor_signup_state(uuid), public.signup_live(uuid, boolean), public.signup_seen(public.agreements), public.signup_agreed(uuid), public.signup_choices(public.agreements), public.signup_chosen(uuid), public.signin_code_at(), public.signup_code_claim(uuid),
  public.agent_signup_close(uuid), public.agent_signup_open(uuid, uuid, uuid, text, jsonb), public.agent_fee_offer(uuid, text), public.vendor_fee_ask(uuid, jsonb), public.agent_agreement_summary(text, int, text, text, boolean),
  public.agent_signup_settings_save(jsonb, jsonb), public.fee_offered(jsonb, jsonb), public.fee_begun(jsonb), public.fee_put(jsonb, jsonb), public.fee_pick(jsonb), public.fee_missing(jsonb), public.fee_num(jsonb);
drop table public.signup_offers, public.signup_opens, public.agreement_summaries, public.signup_settings;
alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed'));
