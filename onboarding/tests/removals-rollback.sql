-- Rollback test for migration 058 (removals and the Healthy Homes start). Run with onboarding/tests/removals-rollback.js, which puts
-- the whole migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the
-- exception message: values in lower case; a line in CAPITALS means a value was wrong or something that should have been refused was
-- allowed. The agent is simulated with request.jwt.claims. Test properties use made-up addresses only; nothing sends email.
do $t$
declare out text := ''; r jsonb; x text; n int; m int; k int; w int;
  agent_email text := (select email from public.agents order by created_at limit 1);
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := json_build_object('email', 'stranger@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; av0 text; av1 text; props0 bigint; avs0 bigint;
  a1 uuid; a2 uuid; a3 uuid; a9 uuid; p1 uuid; p3 uuid; ev0 bigint; pnew uuid; inew uuid; sprop uuid; sag uuid; fid uuid; fid2 uuid; before jsonb; fn text;
begin
  select count(*), md5(string_agg(snapshot_sha256, ',' order by id)) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)), md5(pg_get_functiondef('public.guard_appraisal_view()'::regprocedure)) into g0, av0;
  select count(*) into props0 from public.properties; select count(*) into avs0 from public.appraisal_views;

  execute $mig$__MIGRATION__$mig$;

  perform set_config('request.jwt.claims', agent, true);   -- run as the owner, so the checks can read the helpers; is_agent() reads the claims
  if (select count(*) from public.record_shelf) <> 0 then out := out || 'SHELF NOT EMPTY AFTER APPLYING; '; end if;
  -- applying it hides nothing: as Tim, every property and appraisal is still read
  execute 'set local role authenticated';
  select count(*) into n from public.properties; select count(*) into m from public.appraisal_views;
  execute 'reset role';
  out := out || 'tim reads ' || n || ' of ' || props0 || ' properties, ' || m || ' of ' || avs0 || ' appraisals; ';
  if n <> props0 or m <> avs0 then out := out || 'APPLYING IT HID A RECORD; '; end if;

  -- ── appraisals: archive, delete to Removed, bring back, the 30 days ──
  r := public.agent_appraisal_create(null, '11 Removal Road, Rollbackville'); a1 := (r->>'appraisal_id')::uuid; p1 := (r->>'property_id')::uuid;
  insert into public.appraisal_comps (appraisal_id, address) values (a1, '1 Comparable Way, Rollbackville');
  r := public.agent_appraisal_shelve(a1, 'archive');
  out := out || 'archive=' || coalesce(r->>'state', 'none') || ' ';
  if r->>'state' is distinct from 'archived' or (select label from public.record_shelf where record_id = a1) is distinct from '11 Removal Road, Rollbackville' then out := out || 'ARCHIVE WRONG; '; end if;
  r := public.agent_appraisal_shelve(a1, 'remove');
  if r->>'state' is distinct from 'removed' or (select kept->>'archived' from public.record_shelf where record_id = a1) is distinct from 'true' then out := out || 'REMOVE OF AN ARCHIVED DRAFT WRONG; '; end if;
  r := public.agent_appraisal_shelve(a1, 'restore');
  if r->>'state' is distinct from 'archived' then out := out || 'AN ARCHIVED DRAFT DID NOT COME BACK ARCHIVED; '; end if;
  r := public.agent_appraisal_shelve(a1, 'unarchive');
  out := out || 'unarchive=' || coalesce(r->>'state', 'none') || ' ';
  if r->>'state' is not null or exists (select 1 from public.record_shelf where record_id = a1) then out := out || 'UNARCHIVE WRONG; '; end if;
  r := public.agent_appraisal_shelve(a1, 'remove');
  out := out || 'remove=' || coalesce(r->>'state', 'none') || '; ';
  if not exists (select 1 from public.appraisal_views where id = a1) or not exists (select 1 from public.appraisal_comps where appraisal_id = a1) then out := out || 'REMOVE DELETED SOMETHING; '; end if;
  begin perform public.agent_appraisal_purge(a1, false); out := out || 'PURGED BEFORE 30 DAYS; '; exception when others then out := out || 'early purge refused (' || sqlerrm || '); '; end;
  begin perform public.agent_appraisal_shelve(a1, 'archive'); out := out || 'ARCHIVED A REMOVED ONE; '; exception when others then null; end;
  begin perform public.agent_appraisal_shelve(a1, 'burn'); out := out || 'UNKNOWN ACTION ALLOWED; '; exception when others then null; end;
  update public.record_shelf set at = now() - interval '30 days 1 hour' where record_id = a1;
  begin perform public.agent_appraisal_shelve(a1, 'restore'); out := out || 'BROUGHT BACK AFTER 30 DAYS; '; exception when others then out := out || 'late restore refused (' || sqlerrm || '); '; end;
  r := public.agent_appraisal_purge(a1, true);
  if r->>'ready' is distinct from 'true' or not exists (select 1 from public.appraisal_views where id = a1) then out := out || 'DRY RUN WRONG ' || r::text || '; '; end if;
  r := public.agent_appraisal_purge(a1, false);
  out := out || 'purged=' || coalesce(r->>'purged', '?') || '; ';
  if r->>'purged' is distinct from 'true' or exists (select 1 from public.appraisal_views where id = a1) or exists (select 1 from public.appraisal_comps where appraisal_id = a1)
     or exists (select 1 from public.record_shelf where record_id = a1) then out := out || 'PURGE LEFT SOMETHING; '; end if;
  if not exists (select 1 from public.properties where id = p1) then out := out || 'PURGE TOOK THE PROPERTY; '; end if;

  -- a draft a vendor has since answered on: held on the shelf, never deleted
  r := public.agent_appraisal_create(null, '15 Held Street, Rollbackville'); a3 := (r->>'appraisal_id')::uuid;
  r := public.agent_appraisal_shelve(a3, 'remove');
  update public.record_shelf set at = now() - interval '31 days' where record_id = a3;
  insert into public.appraisal_priorities (chain_id, property_id, email) values (a3, (select property_id from public.appraisal_views where id = a3), 'owner.rollback@example.com');
  r := public.agent_appraisal_purge(a3, true);
  out := out || 'held: ' || coalesce(r->>'why', 'NO') || '; ';
  if r->>'ready' is distinct from 'false' or not exists (select 1 from public.appraisal_views where id = a3) or (select kept->>'held' from public.record_shelf where record_id = a3) is null then out := out || 'A DRAFT A VENDOR ANSWERED ON WAS NOT HELD; '; end if;
  r := public.agent_appraisal_purge(a3, false);
  if r->>'purged' is distinct from 'false' or not exists (select 1 from public.appraisal_views where id = a3) then out := out || 'A HELD DRAFT WAS DELETED; '; end if;
  begin perform public.agent_appraisal_shelve(a3, 'archive'); out := out || 'ARCHIVED A HELD ONE; '; exception when others then null; end;
  begin perform public.agent_appraisal_shelve(a3, 'remove'); exception when others then out := out || 'REMOVE AGAIN CRASHED; '; end;

  -- a sent appraisal: archived, never deleted, and its row is not touched
  insert into public.appraisal_views (address, title) values ('9 Sent Street, Rollbackville', '9 Sent Street, Rollbackville: Market Appraisal') returning id into a9;
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a9; perform set_config('app.appraisal_send', '', true);
  select to_jsonb(v) into before from public.appraisal_views v where v.id = a9;
  r := public.agent_appraisal_shelve(a9, 'archive');
  if r->>'state' is distinct from 'archived' or (select to_jsonb(v) from public.appraisal_views v where v.id = a9) is distinct from before then out := out || 'ARCHIVING A SENT APPRAISAL CHANGED ITS ROW; '; end if;
  begin perform public.agent_appraisal_shelve(a9, 'remove'); out := out || 'DELETED A SENT APPRAISAL; '; exception when others then out := out || 'sent delete refused (' || sqlerrm || '); '; end;
  if (select state from public.record_shelf where record_id = a9) is distinct from 'archived' then out := out || 'A SENT ONE DID NOT STAY ARCHIVED; '; end if;
  -- put on the Removed shelf by hand and aged, the purge still holds it (the block is checked again there)
  update public.record_shelf set state = 'removed', at = now() - interval '40 days' where record_id = a9;
  r := public.agent_appraisal_purge(a9, false);
  if r->>'purged' is distinct from 'false' or not exists (select 1 from public.appraisal_views where id = a9) then out := out || 'PURGED A SENT APPRAISAL; '; end if;
  if (select to_jsonb(v) from public.appraisal_views v where v.id = a9) is distinct from before then out := out || 'A SENT ROW CHANGED; '; end if;

  -- ── a property file started by mistake ──
  r := public.agent_appraisal_create(p1, null); a2 := (r->>'appraisal_id')::uuid;
  r := public.agent_property_removable(p1);
  out := out || 'removable=' || (r->>'ok') || ' ';
  if r->>'ok' is distinct from 'true' then out := out || 'A FILE WITH ONLY A DRAFT WAS NOT REMOVABLE (' || (r->>'why') || '); '; end if;
  r := public.agent_property_shelve(p1, 'remove');
  out := out || 'file removed, drafts with it=' || (r->>'appraisals') || '; ';
  if r->>'state' is distinct from 'removed' or (r->>'appraisals')::int <> 1 or (select address from public.properties where id = p1) <> ''
     or (select kept->>'address' from public.record_shelf where kind = 'property' and record_id = p1) is distinct from '11 Removal Road, Rollbackville'
     or (select kept->>'with_property' from public.record_shelf where kind = 'appraisal' and record_id = a2) is distinct from p1::text then out := out || 'FILE REMOVAL WRONG; '; end if;
  if not public.property_is_removed(p1) or (public.agent_property_removable(p1))->>'removed' is distinct from 'true' then out := out || 'NOT SEEN AS REMOVED; '; end if;
  begin perform public.agent_appraisal_shelve(a2, 'restore'); out := out || 'A DRAFT CAME BACK WITHOUT ITS FILE; '; exception when others then out := out || 'draft alone refused (' || sqlerrm || '); '; end;
  -- Tim's own reads no longer see it, and he can't change it directly; every other file is still there; he can't write the shelf
  execute 'set local role authenticated';
  select count(*) into n from public.properties where id = p1;
  select count(*) into m from public.properties;
  update public.properties set address = 'x' where id = p1; get diagnostics k = row_count;
  select count(*) into w from public.record_shelf;
  begin insert into public.record_shelf (kind, record_id, state) values ('property', gen_random_uuid(), 'removed'); x := 'ALLOWED'; exception when others then x := 'refused'; end;
  begin update public.record_shelf set at = now() where record_id = p1; x := x || '/UPDATE ALLOWED'; exception when others then x := x || '/refused'; end;
  begin delete from public.record_shelf where record_id = p1; x := x || '/DELETE ALLOWED'; exception when others then x := x || '/refused'; end;
  execute 'reset role';
  out := out || 'tim sees the removed file ' || n || ' times, ' || m || ' others, updates ' || k || ', reads ' || w || ' shelf rows, writes ' || x || '; ';
  -- (the run has made two files of its own by now, p1 and the held draft's, and p1 is the one hidden)
  if n <> 0 or m <> props0 + 1 or k <> 0 or w < 2 or x <> 'refused/refused/refused' then out := out || 'HIDING OR SHELF PRIVILEGES WRONG; '; end if;
  -- a removed file takes no new work, and never takes its address back by itself
  x := '';
  begin perform public.agent_fv_start(gen_random_uuid(), p1, '', 'address', null, now()); x := x || 'VISIT ALLOWED '; exception when others then x := x || 'visit:' || sqlerrm || ' '; end;
  begin perform public.agent_inspection_start(p1, null); x := x || 'CHECK ALLOWED '; exception when others then null; end;
  begin perform public.agent_appraisal_create(p1, null); x := x || 'APPRAISAL ALLOWED '; exception when others then null; end;
  begin insert into public.agreements (property_id, address) values (p1, '11 Removal Road, Rollbackville'); x := x || 'AGREEMENT ALLOWED '; exception when others then null; end;
  begin insert into public.prelistings (property_id, address, contact_name, contact_email) values (p1, '11 Removal Road, Rollbackville', 'Owner Rollback', 'owner.rollback@example.com'); x := x || 'QUESTIONS ALLOWED '; exception when others then null; end;
  update public.properties set address = '11 Removal Road, Rollbackville', title_ref = 'RB1/1' where id = p1;
  out := out || 'new work on a removed file: ' || x || '; its address after a write: "' || (select address from public.properties where id = p1) || '", title ' || coalesce((select title_ref from public.properties where id = p1), 'none') || '; ';
  if x like '%ALLOWED%' or (select address from public.properties where id = p1) <> '' or (select title_ref from public.properties where id = p1) is distinct from 'RB1/1' then out := out || 'A REMOVED FILE TOOK NEW WORK OR ITS ADDRESS BACK; '; end if;
  -- a stranger (signed in, not an agent) reads nothing of the shelf and can call none of it
  perform set_config('request.jwt.claims', stranger, true);
  execute 'set local role authenticated';
  select count(*) into n from public.record_shelf;
  x := '';
  foreach fn in array array['select public.agent_appraisal_shelve($1, ''archive'')', 'select public.agent_appraisal_purge($1, true)', 'select public.agent_property_removable($1)', 'select public.agent_property_shelve($1, ''restore'')', 'select public.agent_form_start($1, ''healthy_homes'')'] loop
    begin execute fn using p1; x := x || 'ALLOWED '; exception when others then x := x || case when sqlerrm = 'Agent only' then 'no ' else 'OTHER(' || sqlerrm || ') ' end; end;
  end loop;
  begin perform public.property_remove_block(p1); x := x || 'HELPER CALLABLE '; exception when others then null; end;
  begin perform public.appraisal_delete_block(a2); x := x || 'HELPER CALLABLE '; exception when others then null; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'a stranger reads ' || n || ' shelf rows and is told: ' || x || '; ';
  if n <> 0 or btrim(x) <> 'no no no no no' then out := out || 'A STRANGER REACHED SOMETHING; '; end if;
  if has_table_privilege('anon', 'public.record_shelf', 'select') or has_function_privilege('anon', 'public.agent_appraisal_shelve(uuid, text)', 'execute')
     or has_function_privilege('anon', 'public.agent_appraisal_purge(uuid, boolean)', 'execute') or has_function_privilege('anon', 'public.agent_property_shelve(uuid, text)', 'execute')
     or has_function_privilege('anon', 'public.agent_property_removable(uuid)', 'execute') or has_function_privilege('anon', 'public.agent_form_start(uuid, text)', 'execute')
     or has_function_privilege('anon', 'public.property_is_removed(uuid)', 'execute') then out := out || 'ANON HAS A PRIVILEGE; '; end if;

  -- the address is free again: the same address starts a new file; then Bring back is refused until that file is out of the way
  r := public.agent_inspection_start(null, '11 Removal Road, Rollbackville'); pnew := (r->>'property_id')::uuid; inew := (r->>'inspection_id')::uuid;
  out := out || 'same address, new file=' || (r->>'created_property') || ' ';
  if r->>'created_property' is distinct from 'true' or pnew = p1 then out := out || 'THE ADDRESS WAS NOT FREED; '; end if;
  begin perform public.agent_property_shelve(p1, 'restore'); out := out || 'BROUGHT BACK ONTO A TAKEN ADDRESS; '; exception when others then out := out || 'restore refused (' || sqlerrm || '); '; end;
  update public.properties set address = '11 Removal Rd, Rollbackville' where id = pnew;   -- written another way, it is still the same address
  begin perform public.agent_property_shelve(p1, 'restore'); out := out || 'BROUGHT BACK ONTO THE SAME ADDRESS WRITTEN ANOTHER WAY; '; exception when others then null; end;
  r := public.agent_property_shelve(pnew, 'remove');   -- the second file (a check just started on it) is itself removable
  if r->>'state' is distinct from 'removed' then out := out || 'A FILE WITH ONLY A STARTED CHECK WAS NOT REMOVABLE; '; end if;
  r := public.agent_property_shelve(p1, 'restore');
  out := out || 'brought back, drafts with it=' || (r->>'appraisals') || '; ';
  if (select address from public.properties where id = p1) is distinct from '11 Removal Road, Rollbackville' or exists (select 1 from public.record_shelf where record_id in (p1, a2))
     or (r->>'appraisals')::int <> 1 or public.property_is_removed(p1) then out := out || 'BRING BACK WRONG; '; end if;
  -- after 30 days a removed file is not brought back here, and it is not deleted
  update public.record_shelf set at = now() - interval '31 days' where record_id = pnew;
  begin perform public.agent_property_shelve(pnew, 'restore'); out := out || 'A FILE CAME BACK AFTER 30 DAYS; '; exception when others then out := out || 'late file restore refused (' || sqlerrm || '); '; end;
  if not exists (select 1 from public.properties where id = pnew) or not exists (select 1 from public.property_inspections where id = inew) then out := out || 'A REMOVED FILE WAS DELETED; '; end if;

  -- what keeps a file: something signed, sent or recorded for good
  select a.property_id, a.id into sprop, sag from public.agreements a where a.status in ('signed', 'countersigned') order by a.created_at desc limit 1;
  if sprop is not null then
    r := public.agent_property_removable(sprop);
    out := out || 'a signed file: ' || coalesce(r->>'why', '') || '; ';
    if r->>'ok' is distinct from 'false' then out := out || 'A SIGNED FILE WAS REMOVABLE; '; end if;
    begin perform public.agent_property_shelve(sprop, 'remove'); out := out || 'A SIGNED FILE WAS REMOVED; '; exception when others then null; end;
  else out := out || 'no signed agreement on live to check against; '; end if;
  insert into public.properties (address) values ('13 Kept Street, Rollbackville') returning id into p3;
  if (public.agent_property_removable(p3))->>'ok' is distinct from 'true' then out := out || 'A BARE FILE WAS NOT REMOVABLE; '; end if;
  insert into public.property_events (property_id, actor, kind, detail) values (p3, 'test', 'stage_changed', '{}'::jsonb);
  r := public.agent_property_removable(p3);
  out := out || 'a file with history: ' || coalesce(r->>'why', '') || '; ';
  if r->>'ok' is distinct from 'false' then out := out || 'A FILE WITH A RECORDED HISTORY WAS REMOVABLE; '; end if;
  begin perform public.agent_property_shelve(p3, 'remove'); out := out || 'A FILE WITH HISTORY WAS REMOVED; '; exception when others then null; end;
  -- a sent appraisal keeps its file
  insert into public.appraisal_views (address, title, property_id) values ('11 Removal Road, Rollbackville', 'x', p1) returning id into a1;
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a1; perform set_config('app.appraisal_send', '', true);
  r := public.agent_property_removable(p1);
  out := out || 'a file with a sent appraisal: ' || coalesce(r->>'why', '') || '; ';
  if r->>'ok' is distinct from 'false' then out := out || 'A FILE WITH A SENT APPRAISAL WAS REMOVABLE; '; end if;

  -- ── Tim's own Healthy Homes start ──
  select a.property_id, a.id into sprop, sag from public.agreements a where a.status in ('signed', 'countersigned')
     and not exists (select 1 from public.property_forms f where f.agreement_id = a.id and f.kind = 'healthy_homes')
     and not exists (select 1 from public.agreements b where b.property_id = a.property_id and b.status not in ('ended', 'cancelled') and b.created_at > a.created_at)
   order by a.created_at desc limit 1;
  if sprop is not null then
    select count(*) into ev0 from public.agreement_events where agreement_id = sag;
    fid := public.agent_form_start(sprop, 'healthy_homes');
    fid2 := public.agent_form_start(sprop, 'healthy_homes');
    select kind || '/' || status || '/' || form_version || '/' || (created_by = agent_email)::text || '/' || (agreement_id = sag)::text into x from public.property_forms where id = fid;
    out := out || 'healthy homes started: ' || coalesce(x, 'NONE') || ', events +' || ((select count(*) from public.agreement_events where agreement_id = sag) - ev0) || '; ';
    if x is distinct from 'healthy_homes/draft/HH-2026-11/true/true' or fid2 is distinct from fid or (select count(*) from public.property_forms where agreement_id = sag and kind = 'healthy_homes') <> 1
       or not exists (select 1 from public.agreement_events where agreement_id = sag and kind = 'form_started' and detail->>'by' = 'agent' and detail->>'form' = 'healthy_homes') then out := out || 'HEALTHY HOMES START WRONG; '; end if;
    begin perform public.agent_form_start(sprop, 'vendor_declaration'); out := out || 'TIM STARTED THE VENDORS'' DECLARATION; '; exception when others then out := out || 'declaration refused (' || sqlerrm || '); '; end;
  else out := out || 'no signed agreement without a checklist on live to try the start on; '; end if;
  begin perform public.agent_form_start(p3, 'healthy_homes'); out := out || 'STARTED ONE WITH NO SIGNED AGREEMENT; '; exception when others then out := out || 'unsigned refused (' || sqlerrm || '); '; end;
  begin perform public.agent_form_start(pnew, 'healthy_homes'); out := out || 'STARTED ONE ON A REMOVED FILE; '; exception when others then null; end;

  -- nothing that protects signed or sent records moved
  select count(*), md5(string_agg(snapshot_sha256, ',' order by id)) into sig1, sigsha1 from public.signatures;
  if sig1 <> sig0 or sigsha1 is distinct from sigsha then out := out || 'SIGNATURES CHANGED; '; end if;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)), md5(pg_get_functiondef('public.guard_appraisal_view()'::regprocedure)) into g1, av1;
  out := out || 'guards ' || left(g1, 8) || ' ' || left(av1, 8);
  if g1 <> g0 or av1 <> av0 then out := out || ' A GUARD CHANGED'; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
