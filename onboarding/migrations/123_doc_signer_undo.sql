-- Undoes 123. Put the old page back first. Nothing made with it is lost: the homes, sellers, offers, drafts and signed records stay, and an agreement made in Doc signer is
-- then an ordinary offer on its home. The two columns go only if nothing is kept in them; otherwise they stay as they are, read by nothing (and doc can still never be
-- changed on a Doc signer agreement outside the functions, by guard_offer's own rule for every offer).
-- Any other document (B2) stops it: while one is open, or one was ever sent to be signed or has a signed round, what is below is still needed to read, check and seal it, so
-- nothing is undone. One stopped before it was ever sent doesn't. doc_forms goes only if it is empty.
-- Once anything has been made with it, 123 can't simply be put on again after this: the columns (and doc_forms) kept here are already there, and 123 makes them new. Take those
-- lines out of it first.
set local lock_timeout = '5s';
do $x$ begin
  -- in this order, so one being sent this very moment is seen: 123's own functions take the offer first
  lock table public.property_offers in share row exclusive mode;
  if exists (select 1 from public.property_offers o where o.doc->>'kind' = 'any' and (o.status not in ('withdrawn', 'lapsed', 'declined') or exists (select 1 from public.offer_signings g where g.offer_id = o.id) or exists (select 1 from public.offer_rounds r where r.offer_id = o.id)))
    then raise exception 'A document that isn''t an agreement is in Doc signer, open or already sent to sign. Nothing was undone'; end if;
end $x$;
-- B2's words come out of each shared function again, by the same list turned round
do $x$ declare
  E text[][] := array[
    -- a document that isn't the agreement has no chattels to initial
    ['guard_offer_signing_chattels()', $a$if not whole then return new; end if;$a$, $b$if not whole or public.doc_any(new.offer_id) then return new; end if;$b$],
    -- nor the two guides, nor the reminder about chattels; and initials are drawn only when there is somewhere to put them
    ['offer_sign_do_tap(uuid,text)', $a$if g.round_no = 1 and (not exists$a$, $b$if g.round_no = 1 and not public.doc_any(g.offer_id) and (not exists$b$],
    ['offer_sign_do_tap(uuid,text)', $a$if g.side = 'vendor' and not exists$a$, $b$if g.side = 'vendor' and not public.doc_any(g.offer_id) and not exists$b$],
    ['offer_sign_do_tap(uuid,text)', $a$if ink->>'sig_png' is null or ink->>'init_png' is null then$a$, $b$if ink->>'sig_png' is null or (ink->>'init_png' is null and public.doc_place_initials(g.id, p_place)) then$b$],
    ['offer_sign_do_marks(uuid,text,text)', $a$if coalesce(p_init, '') !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_init) > 200000 or length(p_init) < 150 then$a$,
      $b$if (coalesce(p_init, '') <> '' or public.doc_init_needed(g.id, s.id)) and (coalesce(p_init, '') !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_init) > 200000 or length(p_init) < 150) then$b$],
    -- initials drawn later, for a change they are making: added beside the same signature, which stays as it was first used
    ['offer_sign_do_marks(uuid,text,text)', $a$if exists (select 1 from public.offer_sign_taps_live t where t.signer_id = s.id) then$a$,
      $b$if public.doc_any(g.offer_id) and public.offer_sign_ink(s.id)->>'init_png' is null and public.offer_sign_ink(s.id)->>'sig_png' = p_sig and coalesce(p_init, '') <> '' then insert into public.offer_sign_redraws (signing_id, signer_id, sig_png, init_png, by_name) values (g.id, s.id, p_sig, p_init, left(s.name, 254)); return; end if; if exists (select 1 from public.offer_sign_taps_live t where t.signer_id = s.id) then$b$],
    ['offer_sign_do_marks(uuid,text,text)', $a$set sig_png = p_sig, init_png = p_init, marks_at = now()$a$, $b$set sig_png = p_sig, init_png = nullif(p_init, ''), marks_at = now()$b$],
    -- it has no further terms to number
    ['offer_sign_do_change(uuid,uuid,text,integer,jsonb,uuid,jsonb)', $a$if p_kind = 'insert' and (p_geometry->>'text') ~ $a$, $b$if p_kind = 'insert' and not public.doc_any(g.offer_id) and (p_geometry->>'text') ~ $b$],
    ['offer_sign_do_change(uuid,uuid,text,integer,jsonb,uuid,jsonb)', $a$return jsonb_build_object('id', p_id, 'reopened', reopened,$a$, $b$return public.doc_any_json(g.offer_id) || jsonb_build_object('id', p_id, 'reopened', reopened,$b$],
    -- a phone or an email is often what a form is for
    ['offer_private_hit(uuid,text)', $a$if o.id is null or t = '' then return null; end if;$a$, $b$if o.id is null or t = '' or public.doc_any(o.id) then return null; end if;$b$],
    -- a date box is filled in, never tapped. A sale's places can't be of that kind (offer_sign_places_ok)
    ['offer_sign_required(uuid,integer)', $a$where g.id = p_signing and (e->>'signer')::int = p_position$a$, $b$where g.id = p_signing and (e->>'signer')::int = p_position and e->>'kind' <> 'date'$b$],
    -- what the signer's page and the locked copy are given: the document's own name, and the dates
    ['offer_sign_open(text,text,text)', $a$return jsonb_build_object('ok', true, 'first',$a$, $b$return public.doc_any_json(g.offer_id) || jsonb_build_object('ok', true, 'first',$b$],
    ['offer_sign_state(text,text)', $a$'signing', jsonb_build_object('status', g.status,$a$, $b$'signing', public.doc_any_json(g.offer_id) || jsonb_build_object('status', g.status,$b$],
    ['offer_round_material(uuid)', $a$return jsonb_build_object('signing_id', g.id, 'offer_id', o.id,$a$, $b$return public.doc_any_json(o.id) || jsonb_build_object('signing_id', g.id, 'offer_id', o.id,$b$],
    ['offer_round_material(uuid)', $a$'places', g.places || coalesce($a$, $b$'places', public.doc_dated(g.id, g.places) || coalesce($b$],
    ['offer_round_material(uuid)', $a$'taps', (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position, 'at', t.at)$a$, $b$'taps', public.doc_date_taps(g.id, true) || (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position, 'at', t.at)$b$],
    ['offer_doc_layers(uuid,integer)', $a$'places', g.places || coalesce($a$, $b$'places', public.doc_dated(g.id, g.places) || coalesce($b$],
    ['offer_doc_layers(uuid,integer)', $a$'taps', (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position)$a$, $b$'taps', public.doc_date_taps(g.id, false) || (select coalesce(jsonb_agg(jsonb_build_object('place_id', t.place_id, 'signer', s.position)$b$],
    -- the signed copy goes to each person who signed it, and to nobody else
    ['offer_mail_allowed(uuid,text,uuid)', $a$if p_kind in ('sign_link', 'reopened') then$a$,
      $b$if public.doc_any(o.id) and p_kind not in ('sign_link', 'reopened') then return coalesce((select array_agg(q.e) from (select coalesce(nullif(lower(trim(o.doc->'sides'->case g.side when 'vendor' then 1 else 0 end->(s.position - 1)->>'email')), ''), lower(trim(s.email)), '') e from public.offer_signers s join public.offer_signings g on g.id = s.signing_id where s.id = p_signer and g.offer_id = p_offer and s.finished_at is not null and s.void_at is null and p_kind = case g.side when 'vendor' then 'agreed_vendors' else 'agreed_purchasers' end) q where q.e <> ''), '{}'); end if; if p_kind in ('sign_link', 'reopened') then$b$],
    -- somebody who signs one is not a buyer of the home it is about, nor its owner
    ['person_link_after()', $a$if new.person_id is not null then select contact_id into pc$a$, $b$if public.doc_any(g.offer_id) then return null; end if; if new.person_id is not null then select contact_id into pc$b$],
    -- and it is no part of a sale: not on the timeline, and its own name wherever an offer would be called one
    ['timeline_json(property_timelines)', $a$from public.offer_agreements g where g.property_id = t.property_id and$a$, $b$from public.offer_agreements g where not public.doc_any(g.offer_id) and g.property_id = t.property_id and$b$],
    ['timeline_seller_view(property_timelines)', $a$from public.offer_agreements g where g.property_id = t.property_id and$a$, $b$from public.offer_agreements g where not public.doc_any(g.offer_id) and g.property_id = t.property_id and$b$],
    ['timeline_fell_clean(property_timelines)', $a$from public.offer_agreements g where g.property_id = t.property_id and$a$, $b$from public.offer_agreements g where not public.doc_any(g.offer_id) and g.property_id = t.property_id and$b$],
    ['search_rows()', $a$from public.property_offers o join public.properties p on p.id = o.property_id;$a$,
      $b$from public.property_offers o join public.properties p on p.id = o.property_id where not public.doc_any(o.id); return query select o.property_id, null::uuid, o.id, 'offer', 'document', null::jsonb, o.received_at, 'doc-signer/{pid}/' || o.id, false, array[o.doc->>'name', (select string_agg(x->>'name', ' and ') from jsonb_array_elements(o.doc->'sides') s, jsonb_array_elements(s) x), p.address], null::uuid, null::timestamptz from public.property_offers o join public.properties p on p.id = o.property_id where public.doc_any(o.id);$b$],
    ['diary_tags_json(uuid)', $a$'Offer, ' || to_char(f.received_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')$a$, $b$coalesce(case when public.doc_any(f.id) then f.doc->>'name' end, 'Offer, ' || to_char(f.received_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'))$b$],
    ['property_remove_block(uuid)', $a$if exists (select 1 from public.property_offers x where x.property_id = p_id) or exists$a$,
      $b$if exists (select 1 from public.property_offers x where x.property_id = p_id and public.doc_any(x.id)) then return 'A document for signing was made for this file, so this file can''t be removed'; end if; if exists (select 1 from public.property_offers x where x.property_id = p_id) or exists$b$]];
  i int; f regprocedure; d text;
begin
  for i in reverse array_length(E, 1)..1 loop
    f := ('public.' || E[i][1])::regprocedure; d := pg_get_functiondef(f);
    if length(d) - length(replace(d, E[i][3], '')) <> length(E[i][3]) then raise exception '% has been changed again since 123. Nothing was undone: take its words out by hand', E[i][1]; end if;
    execute replace(d, E[i][3], E[i][2]);
  end loop;
end $x$;
do $x$ declare
  P text[][] := array[
    ['guard_offer_signing_chattels()', '814003b5064412946bf1db9f9393a09a'],
    ['offer_sign_do_tap(uuid,text)', '09ddd1d0e2af8ccc1a035ea49f9b75bd'],
    ['offer_sign_do_marks(uuid,text,text)', '8eb5fb28b7175f5432cdebfcdb9c7a1f'],
    ['offer_sign_do_change(uuid,uuid,text,integer,jsonb,uuid,jsonb)', '18c596319c03bfda37b5b0648dab42d0'],
    ['offer_private_hit(uuid,text)', '01732657645fcca2a78276689e214aa6'],
    ['offer_sign_required(uuid,integer)', '3621c45bd12db672fc5ac10104273b44'],
    ['offer_sign_open(text,text,text)', '53bfc517bbaa01c45d7b60a81cb7c8d1'],
    ['offer_sign_state(text,text)', 'ec97881b4de3cdc34d511bb09763e761'],
    ['offer_round_material(uuid)', '02d069ef6f47f5fb411adb35959716fc'],
    ['offer_doc_layers(uuid,integer)', 'b9dd6eba1746d68d454a63250e426232'],
    ['offer_mail_allowed(uuid,text,uuid)', '0dbe89bd26189864b30922a222d1332d'],
    ['person_link_after()', 'c90e3096242a8319eec8385cdd45d359'],
    ['timeline_json(property_timelines)', 'b52165142cbc2d9f9c9e033b59090120'],
    ['timeline_seller_view(property_timelines)', '612d985ffd6de14a3c081a690672d467'],
    ['timeline_fell_clean(property_timelines)', '3284219042ccbd04fd37c67d0d5633f2'],
    ['search_rows()', '5990869cd7e22aa7fb4b66c0357cff6f'],
    ['diary_tags_json(uuid)', 'b897cd1abf77d92aecb25465420a1406'],
    ['property_remove_block(uuid)', '8656403efd5139bda40d98f73dabd2ae']];
  i int;
begin
  for i in 1..array_length(P, 1) loop
    if md5((select regexp_replace(regexp_replace(prosrc, '--[^\n]*', '', 'g'), '\s+', '', 'g') from pg_proc where oid = ('public.' || P[i][1])::regprocedure)) <> P[i][2] then raise exception '% has been changed again since 123. Nothing was undone: take its words out by hand', P[i][1]; end if;
  end loop;
end $x$;
drop trigger doc_any_final on public.offer_rounds;
drop trigger guard_doc_facts on public.offer_drafts;
drop function public.agent_doc_start(uuid, uuid, jsonb), public.agent_doc_places(uuid, jsonb, jsonb), public.agent_doc_release(uuid, text, jsonb, boolean), public.agent_doc_present(uuid, text, jsonb, boolean, boolean, boolean),
  public.offer_sign_doc(text), public.doc_any(uuid), public.doc_any_json(uuid), public.doc_init_needed(uuid, uuid), public.doc_place_initials(uuid, text), public.doc_dated(uuid, jsonb), public.doc_date_taps(uuid, boolean), public.doc_places(jsonb, text), public.doc_due(uuid, text), public.doc_sides_clean(jsonb), public.doc_boxes_clean(jsonb, jsonb, jsonb), public.doc_signing_put(public.property_offers, uuid, text, jsonb, jsonb, int, text, uuid, uuid, boolean, boolean, jsonb), public.doc_any_final(), public.doc_ready(jsonb),
  public.doc_out(uuid), public.doc_as_changed(jsonb), public.doc_settled(jsonb, uuid), public.doc_signed_as(jsonb, uuid), public.doc_keep(uuid, jsonb), public.agent_doc_leave(uuid);
do $x$ begin if not exists (select 1 from public.doc_forms) then drop table public.doc_forms; end if; end $x$;
drop trigger guard_doc_facts on public.offer_draft_approvals;
drop trigger guard_doc_facts on public.offer_signings;
do $x$ declare d text; c text := E'    if new.doc is not null then raise exception ''An agreement is started in Doc signer''; end if;   -- 123\n'; a int; b int; begin
  d := replace(pg_get_functiondef('public.guard_offer()'::regprocedure), c, '');
  a := position(E'  -- 123: the mark that it was made in Doc signer' in d); b := position(E'  if new.submission is distinct from old.submission and old.submission is not null then' in d);
  if a = 0 or b < a then raise exception 'guard_offer has been changed again since 123. Nothing was undone: take its lines out by hand'; end if;
  execute left(d, a - 1) || substr(d, b);
  execute replace(pg_get_functiondef('public.timeline_signs(uuid)'::regprocedure), ' and (o.doc is null or (o.doc->>''kind'' = ''sale'' and public.doc_listed(p_property))) and', ' and');
end $x$;
create or replace function public.is_property_party(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (
    exists (select 1 from public.property_people pp where pp.property_id = pid and pp.role <> 'former' and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email','')))))
    or exists (select 1 from public.agreements a where a.property_id = pid and a.status not in ('ended','cancelled') and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = pid and pl.status <> 'closed'
               and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
               and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email','')))));
$$;
drop function public.agent_doc_home(uuid, text, boolean), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid),
  public.guard_doc_facts(), public.doc_row(uuid, uuid), public.doc_owner_kept(uuid), public.doc_print(uuid, uuid), public.doc_facts_now(uuid, uuid), public.doc_listed(uuid);
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.guard_offer()'::regprocedure)) <> 'e7712193d88c156648eb376c65f671be' then raise exception 'guard_offer has been changed again since 123. Nothing was undone: take its lines out by hand'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.is_property_party(uuid)'::regprocedure)) <> '62dbf513444b28f5c14bc17d0564f948' then raise exception 'is_property_party did not come back as it was'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.timeline_signs(uuid)'::regprocedure)) <> '714cd63c557dc5d0513b7763b294eb46' then raise exception 'timeline_signs has been changed again since 123. Nothing was undone: take its line out by hand'; end if;
  if not exists (select 1 from public.property_offers where doc is not null) then alter table public.property_offers drop column doc; end if;
  if not exists (select 1 from public.properties where doc_draft is not null) then alter table public.properties drop column doc_draft; end if;
end $x$;
