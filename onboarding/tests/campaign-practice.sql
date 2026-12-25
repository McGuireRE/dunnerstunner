-- Rollback test for the Your campaign migration (098). Run with onboarding/tests/campaign-rollback.js, which puts the whole migration
-- inside the block (so one statement applies it, runs the checks and then raises, which undoes it all) and expands the two shorthands:
-- CHECK (condition, label) and REFUSED (statement, label). Nothing is kept.
-- Lower case reads as expected; a line in CAPITALS means a value was wrong or something that should have been refused was allowed; the
-- first line counts them.
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/campaign-practice.sql, this output kept in the repository). It reads what is already there only as counts and fingerprints, and
-- writes invented rows of its own inside the block (addresses "RB n Rbcampaign Street, Rbvale", names "Rb ..."), all undone by the final
-- raise. Nothing is emailed. It prints counts and true or false only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; x text; rid uuid;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  ann text := '{"email":"rb-ann@example.com","sub":"44444444-4444-4444-4444-444444444411","role":"authenticated"}';
  bea text := '{"email":"rb-bea@example.com","sub":"44444444-4444-4444-4444-444444444412","role":"authenticated"}';
  stranger text := '{"email":"rb-cp-stranger@example.com","sub":"44444444-4444-4444-4444-444444444413","role":"authenticated"}';
  replaced constant text[] := array['ap_pri_answer', 'vendor_priorities_read', 'vendor_priorities_save', 'appraisal_doc_opens_due', 'appraisal_snapshot_build', 'timeline_state', 'vendor_timelines_mine', 'appraisal_event_mine', 'timeline_json', 'timeline_segment_put', 'agent_timelines_brief', 'property_goes_with', 'double_side', 'double_plan'];
  added constant text[] := array['ap_closer_button_old', 'ap_closer_button_new', 'ap_pri_shared', 'ap_pri_places', 'appraisal_changes_claim', 'agent_timeline_template_part', 'agent_campaign_part', 'agent_campaign_package', 'agent_campaign_share', 'agent_campaign_show', 'campaign_seller_view', 'vendor_campaign_read', 'agent_campaign_calendar_new', 'campaign_calendar_read',
    'timeline_segment_steps', 'agent_campaign_part_undo', 'campaign_extra_priced', 'campaign_extras_held', 'agent_campaign_calendar_told', 'campaign_person_off', 'campaign_buyers_before', 'agent_campaign_buyers_ok', 'campaign_same_or_slip',
    'campaign_same_owner', 'timeline_on_market', 'timeline_round_moved', 'timeline_round_dates', 'timeline_round_day', 'timeline_round_open', 'campaign_package_there'];
  fns_before text; trg_before text; pol_before text; ags_before text; sig_before text; qa_before text; snap_before text; sent_before text; oth_before text; tpl_before text; ev_before text; st_before text; build_before jsonb; own_words text; upd_before text; snap jsonb; fell jsonb; ids uuid[]; pc uuid; tc uuid;
  pa uuid; pb uuid; t uuid; tb uuid; tw uuid; tm uuid; c record; a1 uuid; a2 uuid; a3 uuid; ch uuid; sn uuid; k1 text; k2 text; k3 text; old_btn constant text := 'You''re my preferred agent, let''s talk'; s8 text; td date; m int;
  idless constant text := '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|"calendar": "[^"]*"';   -- ids and keys are random, and can hold any digits
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'property_timelines' and column_name = 'campaign_shared_at') then raise exception 'STOPPED: Your campaign is already applied here'; end if;
  -- invented homes, one with two owners, and their appraisals: one with the standard button, one with Tim's own, one already sent
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 1 Rbcampaign Street, Rbvale') returning id into pa;
  insert into public.properties (address) values ('RB 2 Rbcampaign Street, Rbvale') returning id into pb;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pa, 1, 'Rb Ann Rbowner', 'Rb Ann', 'rb-ann@example.com', 'owner', 'appraisal'), (pa, 2, 'Rb Bea Rbowner', 'Rb Bea', 'rb-bea@example.com', 'owner', 'appraisal');
  insert into public.appraisal_views (updated_at, property_id, title, address, status, setup, sections) values
    (now() - interval '3 days', pa, 'Rb one', 'RB 1 Rbcampaign Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'closer', jsonb_build_object('heading', 'Rb heading', 'button', old_btn)), jsonb_build_array(jsonb_build_object('type', 'para', 'text', 'Rb words'), jsonb_build_object('type', 'closer', 'heading', 'Rb heading', 'button', old_btn))) returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections) values
    (pb, 'Rb two', 'RB 2 Rbcampaign Street, Rbvale', 'draft', '{"v":1,"closer":{"button":"Rb my own words"}}', '[{"type":"closer","button":"Rb my own words"}]') returning id into a2;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections) values
    (pa, 'Rb sent', 'RB 1 Rbcampaign Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'closer', jsonb_build_object('button', old_btn)), jsonb_build_array(jsonb_build_object('type', 'closer', 'button', old_btn))) returning id into a3;
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a3; perform set_config('app.appraisal_send', '', true);   -- as Send does it (037's guard)
  insert into public.appraisal_templates (updated_at, name, setup) values (now() - interval '3 days', 'Rb template', jsonb_build_object('v', 1, 'closer', jsonb_build_object('button', old_btn)));
  create temp table rb_when on commit drop as select id, updated_at from public.appraisal_views; create temp table rb_when_t on commit drop as select id, updated_at from public.appraisal_templates;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256, sent_at, sealed_at)
    values (a3, a3, pa, 1, jsonb_build_object('v', 1, 'look', 12, 'address', 'RB 1 Rbcampaign Street, Rbvale', 'sections', jsonb_build_array(jsonb_build_object('type', 'closer', 'button', old_btn))),
      '[{"email":"rb-ann@example.com","name":"Rb Ann"},{"email":"rb-bea@example.com","name":"Rb Bea"}]', 'rb-agent', repeat('a', 64), now(), now()) returning id into sn;
  ch := a3;
  select id into t from public.property_timelines where property_id = pa and closed_at is null;
  if t is null then t := public.timeline_start(pa, 'rb'); end if;
  build_before := public.appraisal_snapshot_build(a2, null);
  -- two homes from before 098: one withdrawn twenty days ago, one tapped forward and put back the same day
  insert into public.properties (address) values ('RB 4 Rbcampaign Street, Rbvale') returning id into pc; tw := public.timeline_start(pc, 'rb');
  insert into public.property_events (property_id, at, actor, kind, detail) values (pc, now() - interval '30 days', 'rb', 'timeline_stage', jsonb_build_object('timeline', tw, 'from', 4, 'to', 5, 'direction', 'forward')), (pc, now() - interval '20 days', 'rb', 'timeline_stage', jsonb_build_object('timeline', tw, 'from', 5, 'to', 4, 'direction', 'back'));
  insert into public.timeline_steps (timeline_id, stage, title, segment, done_at, created_at) values (tw, 5, 'Rb live', 'rb_seg', now() - interval '29 days', now() - interval '40 days'), (tw, 5, 'Rb live', 'rb_seg', null, now() - interval '5 days'); update public.property_timelines set stage = 4 where id = tw;
  insert into public.properties (address) values ('RB 5 Rbcampaign Street, Rbvale') returning id into pc; tm := public.timeline_start(pc, 'rb');
  insert into public.property_events (property_id, at, actor, kind, detail) values (pc, now() - interval '20 days', 'rb', 'timeline_stage', jsonb_build_object('timeline', tm, 'from', 4, 'to', 5, 'direction', 'forward')), (pc, now() - interval '20 days' + interval '1 second', 'rb', 'timeline_stage', jsonb_build_object('timeline', tm, 'from', 5, 'to', 4, 'direction', 'back'));
  -- and homes from before 098 with a template of theirs on. An offer that didn't go on, moved back the ordinary way (seven kinds); one withdrawn and relisted
  -- with its template left on and steps ticked since; and one where an offer fell over since the move back, by its own button. st: where it is now
  create temp table rb_old (what text, k text, st int, moves text, want text, id uuid) on commit drop;
  insert into rb_old values
    ('back to Negotiate', 'conditions', 6, '6>7@12,7>6@3', 'ticked 2 1 1 1'), ('back to On the market', 'conditions', 5, '6>7@12,7>5@3', 'ticked 2 1 1 1'), ('back to Preparation', 'conditions', 4, '6>7@12,7>4@3', 'ticked 2 1 1 1'),
    ('back to Negotiate from Settle', 'conditions', 6, '6>7@12,7>8@8,8>6@3', 'ticked 2 1 1 1'), ('back to Negotiate, and at Conditions again', 'conditions', 7, '6>7@12,7>6@5,6>7@4', 'ticked 2 1 1 1'),
    ('Conditions tapped and put back the same day', 'conditions', 6, '6>7@3,7>6@3', 'ticked 1 1 1 1'), ('back to Conditions from Settle, the same offer', 'conditions', 7, '6>7@12,7>8@8,8>7@3', 'ticked 1 1 1 1'),
    ('relisted, ticked since', 'sale_deadline', 5, '4>5@40,5>4@20,4>5@6', 'ticked 2 2 2 2 1 1 1 1 1 1'), ('back to Negotiate, then an offer that fell over', 'conditions', 6, '6>7@30,7>6@20,6>7@12', 'ticked 2 2 1 1');
  for c in select * from rb_old loop
    insert into public.properties (address) values ('RB 6 Rbcampaign Street, Rbvale') returning id into pc; m := (select count(*) from rb_old where id is not null); update rb_old set id = public.timeline_start(pc, 'rb') where what = c.what returning id into tc;
    update public.property_timelines set stage = c.st where id = tc; perform public.agent_timeline_segment(tc, c.k, true); update public.timeline_steps set created_at = now() - interval '50 days' where timeline_id = tc;
    -- ticked in the first time round (one of them, or the first four of the campaign), and since
    update public.timeline_steps set done_at = now() - case when c.k = 'conditions' and c.what not like '%fell over' then interval '10 days' else interval '25 days' end where timeline_id = tc and position < case when c.k = 'conditions' then 1 else 4 end;
    if c.what in ('relisted, ticked since', 'back to Negotiate, then an offer that fell over') then update public.timeline_steps set done_at = now() - interval '4 days' where timeline_id = tc and position = case when c.k = 'conditions' then 1 else 4 end; end if;
    insert into public.property_events (property_id, at, actor, kind, detail) select pc, now() - make_interval(days => split_part(v, '@', 2)::int) + o * interval '1 second', 'rb', 'timeline_stage', jsonb_build_object('timeline', tc, 'from', left(v, 1)::int, 'to', substr(v, 3, 1)::int, 'direction', case when substr(v, 3, 1) > left(v, 1) then 'forward' else 'back' end) from unnest(string_to_array(c.moves, ',')) with ordinality u(v, o);
    if c.what like '%fell over' then update public.property_timelines set offer_fell_at = now() - interval '2 days' where id = tc; end if;
  end loop;
  -- 075's own way of putting a template on, kept to measure against
  execute replace(pg_get_functiondef('public.timeline_segment_put(public.property_timelines,text,text)'::regprocedure), 'FUNCTION public.timeline_segment_put(', 'FUNCTION pg_temp.rb_075(');
  -- 097: doubled homes, each with a buyer plan from three days ago on the one kept. One pair is joined before 098 goes on, the rest after
  create temp table rb_dbl (k text, keep uuid, go uuid, who uuid, tl uuid) on commit drop;
  foreach x in array array['before', 'after', 'shared', 'nobody'] loop
    n := coalesce(n, 0) + 1; insert into public.properties (address) values (n || ' Rbdouble Street, Rbvale') returning id into pc; perform public.timeline_start(pc, 'rb');
    insert into public.properties (address) values (n || ' Rbdouble Street') returning id into tc; perform public.timeline_start(tc, 'rb');
    if x <> 'nobody' then insert into public.property_people (property_id, legal_name, email, role, created_at) values (pc, 'Rb Earlier Rbowner', 'rb-earlier@example.com', 'former', now() - interval '9 days'); end if;
    insert into public.property_people (property_id, legal_name, email, role, created_at) values (tc, 'Rb Dee Rbowner', 'rb-dee' || n || '@example.com', 'owner', now() - interval '9 days') returning id into rid;
    insert into public.buyer_plans (property_id, shots, private_note, vision, created_at) values (pc, '["Rb earlier owner''s own words"]', '', 'Rb vision', now() - interval '3 days');
    insert into rb_dbl select x, pc, tc, rid, t2.id from public.property_timelines t2 where t2.property_id = pc and t2.closed_at is null;
  end loop;
  n := null; perform set_config('request.jwt.claims', agent, true); select * into c from rb_dbl where k = 'before';
  j := public.agent_home_double_join(c.keep, c.go, public.agent_double_get('home', c.keep, c.go)->>'seen'); if j->>'state' <> 'joined' then raise exception 'the join before 098 did not go through: %', j; end if;
  -- what must not change
  select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (replaced);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into qa_before from public.qa_answers q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snap_before from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sent_before from public.appraisal_views q where q.status = 'sent';
  select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at')::text, '|' order by q.id), '')) into oth_before from public.appraisal_views q where q.status is distinct from 'sent' and position(old_btn in q.setup::text || q.sections::text) = 0;
  select md5(coalesce(string_agg((to_jsonb(q) - 'part')::text, '|' order by q.key), '')) into tpl_before from public.timeline_templates q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ev_before from public.appraisal_events q;
  select md5(coalesce(string_agg(public.timeline_state(q.id)::text, '|' order by q.id), '')) into st_before from public.property_timelines q;

  -- ── apply 098 ──
  execute $mig$set local lock_timeout = '5s';

do $$ declare r record; begin
  for r in select * from (values
      ('ap_pri_answer', 'd77108c9162e4a41ad4c054403804405'), ('vendor_priorities_read', 'db16824ad70e1cfe15d4eb8d77e91513'),
      ('vendor_priorities_save', '85489d214f034c283c3af68995abc715'), ('appraisal_doc_opens_due', '49cc44f078962ddb6e103c003193f8f5'),
      ('appraisal_snapshot_build', '566f250dd45488fbfbb34c81e824d853'), ('timeline_state', 'd6b7e7f80c16469ded7cd24f2051c308'),
      ('vendor_timelines_mine', '42921ff229b3a422f09ad5c99fa2bc17'), ('appraisal_event_mine', 'a48ba832eb6ea3c7731dbb4cc39ce033'),
      ('timeline_json', 'afb28db423391e5ea15fed232ab68042'), ('timeline_segment_put', '036a0e8fd90945366b7292f891d6d8cc'),
      ('agent_timelines_brief', '2d953c4ea4ef07fbbe603beccd1405ef'), ('property_goes_with', 'a6685643fd6b529e3dfb3c8811c4970a'),
      ('double_side', 'c1e38a23dc908ec8c4ad533cebb656f2'), ('double_plan', '25e0d72eac50a9ddf2cd0c59d021fb53')) v(fn, want) loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regproc)) is distinct from r.want then raise exception '% has changed since this was written, so nothing was applied', r.fn; end if;
  end loop;
end $$;

create function public.ap_closer_button_old() returns text language sql immutable set search_path = public as $$ select 'You''re my preferred agent, let''s talk'::text $$;
create function public.ap_closer_button_new() returns text language sql immutable set search_path = public as $$ select 'Let''s plan your campaign'::text $$;
revoke all on function public.ap_closer_button_old(), public.ap_closer_button_new() from public, anon, authenticated;

create function public.zz_campaign_keep_updated() returns trigger language plpgsql set search_path = public as $$ begin new.updated_at := old.updated_at; return new; end $$;
create trigger zz_campaign_keep_updated before update on public.appraisal_templates for each row execute function public.zz_campaign_keep_updated();
create trigger zz_campaign_keep_updated before update on public.appraisal_views for each row execute function public.zz_campaign_keep_updated();
update public.appraisal_templates set setup = jsonb_set(setup, '{closer,button}', to_jsonb(public.ap_closer_button_new()))
 where jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old();
update public.appraisal_views set setup = jsonb_set(setup, '{closer,button}', to_jsonb(public.ap_closer_button_new()))
 where status is distinct from 'sent' and jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old();
update public.appraisal_views v set sections = (select jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new())) else s end order by i) from jsonb_array_elements(v.sections) with ordinality as e(s, i))
 where v.status is distinct from 'sent' and jsonb_typeof(v.sections) = 'array'
   and exists (select 1 from jsonb_array_elements(v.sections) s where s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old());
drop trigger zz_campaign_keep_updated on public.appraisal_templates;
drop trigger zz_campaign_keep_updated on public.appraisal_views;
drop function public.zz_campaign_keep_updated();

create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int; dom int; dat date;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'how i would sell it'
        then jsonb_set(s, '{text}', to_jsonb('Recommended marketing method'::text)) else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case
        when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'my opinion of price'
          then jsonb_set(s, '{text}', to_jsonb('The price opinion'::text))
        when s->>'type' = 'para' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'whichever way you choose, you should know how each one works. my recommendation is marked.'
          then jsonb_set(s, '{text}', to_jsonb('Whichever way you choose, you should know how each one works. The recommended method is marked.'::text))
        when s->>'type' = 'list' and jsonb_typeof(s->'items') = 'array' and jsonb_array_length(s->'items') > 0
          then jsonb_set(s, '{items}', (select jsonb_agg(case when jsonb_typeof(it) = 'string' and lower(regexp_replace(it #>> '{}', '^\s+|\s+$', '', 'g')) = 'offers any time: i bring every one to you'
              then to_jsonb('Offers any time: every one is brought to you'::text) else it end order by j) from jsonb_array_elements(s->'items') with ordinality as q(it, j)))
        when s->>'type' = 'home' and lower(regexp_replace(coalesce(s->>'label', ''), '^\s+|\s+$', '', 'g')) = 'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.'
          then jsonb_set(s, '{label}', to_jsonb('A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'::text))
        else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'docs') then
    secs := secs || jsonb_build_array(public.appraisal_section_clean(jsonb_build_object('type', 'docs')));
  end if;
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'closer') then
    secs := secs || jsonb_build_array(jsonb_build_object('type', 'closer'));
  end if;
  select coalesce(jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new())) else s end order by i), '[]'::jsonb) into secs
    from jsonb_array_elements(secs) with ordinality as e(s, i);
  select coalesce(jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new())) else s end order by i), '[]'::jsonb) into secs
    from jsonb_array_elements(secs) with ordinality as e(s, i);
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  if coalesce(r.setup->>'v', '') <> '' and jsonb_typeof(flds->'method'->'text') = 'string' then
    x := btrim(flds->'method'->>'text');
    if x ~ '^I''d recommend a deadline sale, with offers due (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A deadline sale is recommended, ' || substr(x, length('I''d recommend a deadline sale, ') + 1);
    elsif x ~ '^I''d recommend a tender, closing (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A tender is recommended, ' || substr(x, length('I''d recommend a tender, ') + 1);
    elsif x ~ '^I''d recommend an auction (after the [a-z]+ open home|in (week|month) [0-9]+), while the first wave of buyers is at its strongest\.$' then
      x := 'An auction is recommended ' || substr(x, length('I''d recommend an auction ') + 1);
    elsif x ~ '^I''d recommend expressions of interest, closing (after the [a-z]+ open home|in (week|month) [0-9]+), so we can work with the best of the buyers on the terms\.$' then
      x := 'Expressions of interest are recommended, ' || substr(x, length('I''d recommend expressions of interest, ') + 1);
    elsif x = 'I''d recommend selling by negotiation, so buyers can make offers as soon as they are ready.' then
      x := 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.';
    else x := null; end if;
    if x is not null then flds := jsonb_set(flds, '{method,text}', to_jsonb(x)); end if;
    x := null;
  end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  for di in 0 .. jsonb_array_length(secs) - 1 loop
    if secs->di->>'type' = 'docs' then
      dz := public.ap_docs_seal(secs->di->'items', r.property_id, p_extras);
      secs := jsonb_set(secs, array[di::text, 'items'], dz->'items');
      paths := paths || (dz->'paths'); left_out := left_out || (dz->'left_out');
    end if;
  end loop;

  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by (status = 'listed'), position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    ad := null;
    if not c.ad_hidden and btrim(c.ad_text) <> '' then   -- 091: a hidden advert is never sealed
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    dom := null; dat := null;
    if c.status = 'listed' then
      dat := coalesce(r.prepared_on, (now() at time zone 'Pacific/Auckland')::date);
      dom := coalesce(c.days_on_market, case when c.listed_on is not null then greatest(0, dat - c.listed_on) end);
      if dom is null then dat := null; end if;
    end if;
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'days_on_market', dom, 'days_at', dat,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null,
      'compare_step', case when cmp is not null then c.compare_step end, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(e order by e->>'month'), '[]'::jsonb) into months
        from jsonb_array_elements(public.market_report_months(marea)) e
       where (e->>'month')::date >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role, 'bytes', a.size_bytes)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;
  for x in select distinct s->>'clip' from jsonb_array_elements(secs) s
            where s->>'type' = 'header' and s->>'src' = 'clip' and (s->>'clip') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' loop
    cp := public.ap_clip_copy(r.id, x::uuid);
    if cp is null then
      left_out := left_out || jsonb_build_object('what', 'header', 'why', 'The header clip from your library couldn''t be copied into the appraisal.');
    else
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header',
        'bytes', (select hc.size_bytes from public.header_clips hc where hc.id = x::uuid))));
      paths := paths || jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path');
      if cp->>'still_path' is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', cp->>'still_path'); end if;
    end if;
  end loop;

  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'reviews') then
    select greatest(1, least(12, coalesce((select (s->>'max')::int from jsonb_array_elements(secs) s where s->>'type' = 'reviews' and (s->>'max') ~ '^[0-9]{1,2}$' limit 1), 6))) into nmax;
    for rv in select * from public.tim_reviews where ticked and removed_at is null and rating between 1 and 5 order by reviewed_on desc, id loop
      exit when jsonb_array_length(reviews) >= nmax;
      if public.appraisal_wording_problem(jsonb_build_array(rv.body, rv.reviewer)) <> '' or public.appraisal_contact_problem(rv.body) then
        left_out := left_out || jsonb_build_object('what', 'review', 'reviewer', rv.reviewer, 'why', 'It mentions a fee or "as is", or holds a link, a phone number or an email.');
        continue;
      end if;
      reviews := reviews || jsonb_strip_nulls(jsonb_build_object('id', rv.id, 'reviewer', rv.reviewer, 'rating', rv.rating, 'reviewed_on', rv.reviewed_on, 'body', nullif(rv.body, ''),
        'url', case when rv.url ~ '^https://[^[:space:]"''<>]+$' then rv.url end, 'ticked', true));
    end loop;
  end if;

  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  sp := public.site_profile_public();
  if jsonb_typeof(sp) = 'object' then
    for k, v in select e.key, e.value from jsonb_each(case when jsonb_typeof(sp->'about') = 'object' then sp->'about' else '{}'::jsonb end) as e where e.key in ('tim', 'agency') and jsonb_typeof(e.value) = 'object' loop
      img := public.ap_site_copy(r.id, v->>'image_path');
      if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
      elsif coalesce(v->>'image_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your About image', 'why', 'It couldn''t be copied into the appraisal.'); end if;
      about := about || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('heading', public.ap_s(v->'heading'), 'body', public.ap_s(v->'body'), 'image', img)));
    end loop;
    img := public.ap_site_copy(r.id, sp->>'photo_path');
    if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
    elsif coalesce(sp->>'photo_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your profile picture', 'why', 'It couldn''t be copied into the appraisal.'); end if;
    site := jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(sp->'name'), 'licence', public.ap_s(sp->'licence'), 'phone', public.ap_s(sp->'phone'), 'email', public.ap_s(sp->'email'),
      'photo', img, 'about', about,
      'channels', (select coalesce(jsonb_agg(jsonb_build_object('key', ch->>'key', 'value', coalesce(ch->>'value', '')) order by i), '[]'::jsonb)
                     from jsonb_array_elements(case when jsonb_typeof(sp->'channels') = 'array' then sp->'channels' else '[]'::jsonb end) with ordinality as e(ch, i)
                    where jsonb_typeof(ch) = 'object' and ch->>'key' in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal'))));
    extras := extras || jsonb_build_object('site', site);
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 14, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;

create or replace function public.ap_pri_answer(q jsonb, v jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare o jsonb; t text; c text;
begin
  if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(v) is distinct from 'object' then return null; end if;
  o := jsonb_build_object('q', q->>'text', 'type', q->>'type');
  t := case when jsonb_typeof(v->'text') = 'string' then btrim(v->>'text') else '' end;
  if length(t) > 2000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  if t <> '' then o := o || jsonb_build_object('text', t); end if;
  if q->>'type' = 'choice' and jsonb_typeof(v->'choice') = 'string' and (q->'choices') ? (v->>'choice') then o := o || jsonb_build_object('choice', v->>'choice'); end if;
  if q->>'type' = 'date' and jsonb_typeof(v->'date') = 'string' and (v->>'date') ~ '^\d{4}-\d{2}-\d{2}$' then
    begin perform (v->>'date')::date; o := o || jsonb_build_object('date', v->>'date'); exception when others then null; end;
  end if;
  if q->>'type' = 'tick' and v->'ticked' = 'true'::jsonb then o := o || jsonb_build_object('ticked', true); end if;
  c := case when jsonb_typeof(v->'comment') = 'string' then btrim(v->>'comment') else '' end;   -- 098
  if length(c) > 500 then raise exception 'Keep the comment under 500 characters'; end if;
  if c <> '' then o := o || jsonb_build_object('comment', c); end if;
  if not (o ? 'text' or o ? 'choice' or o ? 'date' or o ? 'ticked' or o ? 'comment') then return null; end if;
  if v->'confirmed' = 'true'::jsonb then o := o || jsonb_build_object('confirmed', true);
  elsif v->'from_suggestion' = 'true'::jsonb then o := o || jsonb_build_object('from_suggestion', true); end if;
  return o;
end $$;

create function public.ap_pri_shared(p_chain uuid, p_email text) returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(r.id), '{}') from public.appraisal_priorities r where r.chain_id = p_chain and r.together and p_email <> '' and p_email = any (r.members)
    and exists (select 1 from public.property_people pp where pp.property_id = r.property_id and pp.role = 'owner' and lower(btrim(pp.email)) = p_email)
$$;
revoke all on function public.ap_pri_shared(uuid, text) from public, anon, authenticated;

create function public.ap_pri_places(p_set jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(q->>'key', case when q->>'key' = 'pri_deciders' then 'heard' when q->>'key' = 'pri_most_or_sooner' then 'price' when q->>'key' = 'pri_ready' then 'campaign'
      when q->>'key' = 'pri_met_all' then 'close' when q->>'counts' = 'motivation' then 'heard' when q->>'counts' = 'price' then 'price' when q->>'counts' = 'time' then 'campaign' else 'close' end), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_set->'qs') = 'array' then p_set->'qs' else '[]'::jsonb end) q where q->>'key' is not null
$$;
revoke all on function public.ap_pri_places(jsonb) from public, anon, authenticated;

create or replace function public.vendor_priorities_read(p_snapshot uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); r public.appraisal_priorities; ans jsonb := '{}'::jsonb; sug jsonb := '{}'::jsonb; sh jsonb;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select * into r from public.appraisal_priorities where chain_id = s.chain_id and email = em;
  if r.id is not null then
    select coalesce(jsonb_object_agg(a.question_key, a.value), '{}'::jsonb) into ans from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = r.id;
  end if;
  select coalesce(jsonb_object_agg(z.question_key, z.value), '{}'::jsonb) into sh from (
    select distinct on (a.question_key) a.question_key, a.value, a.answered_at from public.qa_answers a
     where a.source = 'appraisal_priorities' and a.source_ref = any (public.ap_pri_shared(s.chain_id, em)) order by a.question_key, a.answered_at desc) z
   where not exists (select 1 from public.qa_answers o where o.source = 'appraisal_priorities' and o.source_ref = r.id and o.question_key = z.question_key and o.answered_at >= z.answered_at);
  if r.id is not null then
    select coalesce(jsonb_object_agg(e.key, e.value->'answer'), '{}'::jsonb) into sug from jsonb_each(r.suggestions) e
     where e.value->'shown' = 'true'::jsonb and jsonb_typeof(e.value->'answer') = 'object' and not (ans ? e.key) and not (sh ? e.key);
  end if;
  return jsonb_build_object('set', (select jsonb_set(st, '{qs}', (select coalesce(jsonb_agg(q - 'counts' order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i)))
      from (select public.ap_pri_for(s.appraisal_id) as st) z), 'places', public.ap_pri_places(public.ap_pri_for(s.appraisal_id)),
    'answers', ans, 'shared', sh, 'suggestions', sug, 'finished', r.finished_at is not null,
    'campaign', (select t.property_id from public.property_timelines t where t.property_id = s.property_id and t.closed_at is null and t.campaign_shared_at is not null and public.timeline_party(s.property_id)));
end $$;

alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done',
  'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed'));

alter table public.qa_answers add column first_at timestamptz;
alter table public.qa_answers alter column first_at set default now();

create or replace function public.appraisal_event_mine(p_event bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.appraisal_events e where e.id = p_event and e.kind not in ('sent', 'answer_changed') and e.notified_at is null
    and e.actor = lower(coalesce(auth.jwt()->>'email', '')))
$$;

create or replace function public.vendor_priorities_save(p_snapshot uuid, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); st jsonb; q jsonb; v jsonb; rid uuid; cid uuid; pos int;
  own jsonb; own_at timestamptz; own_first timestamptz; sh jsonb; sh_at timestamptz; prev jsonb; mine boolean; quiet constant text[] := '{confirmed,from_suggestion,with_tim,q,type}';
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  st := public.ap_pri_for(s.appraisal_id);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key and e->'off' is distinct from 'true'::jsonb;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  v := public.ap_pri_answer(q, p_value);
  if v is null then raise exception 'Add an answer first'; end if;
  if (v ? 'confirmed' or v ? 'from_suggestion') and not exists (select 1 from public.appraisal_priorities r where r.chain_id = s.chain_id and r.email = em
       and r.suggestions->p_key->'shown' = 'true'::jsonb) then
    raise exception 'There''s no suggestion to confirm for this question';
  end if;
  rid := public.ap_pri_row(s, em, st);
  select contact_id into cid from public.appraisal_priorities where id = rid;
  select a.value, a.answered_at, a.first_at into own, own_at, own_first from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = rid and a.question_key = p_key;
  select a.value, a.answered_at into sh, sh_at from public.qa_answers a
    where a.source = 'appraisal_priorities' and a.source_ref = any (public.ap_pri_shared(s.chain_id, em)) and a.question_key = p_key order by a.answered_at desc limit 1;
  mine := own is not null and (sh is null or own_at >= sh_at); prev := case when mine then own else sh end;
  if mine and (own - 'with_tim') = v then return jsonb_build_object('saved', true, 'at', own_at); end if;   -- the same again: nothing to change
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
    values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 700 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers as a (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, s.property_id, cid, v, 'appraisal_priorities', rid, true, em)
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), contact_id = coalesce(a.contact_id, excluded.contact_id), recorded_by = excluded.recorded_by;
  if prev is not null and (prev - quiet) is distinct from (v - quiet)
     and not (mine and not (own ? 'with_tim') and coalesce(own_first > now() - interval '10 minutes', false)
       and not exists (select 1 from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'answer_changed' and e.detail->>'key' = p_key))
     and not exists (select 1 from public.appraisal_events e where e.snapshot_id = s.id and e.actor = em and e.kind = 'answer_changed' and e.detail->>'key' = p_key and e.notified_at is null and e.seen_at is null) then
    insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail)
      values (s.id, s.chain_id, s.property_id, 'answer_changed', em, jsonb_build_object('version', s.version, 'key', p_key, 'question', left(q->>'text', 300)));
  end if;
  return jsonb_build_object('saved', true, 'at', now());
end $$;

create or replace function public.appraisal_doc_opens_due() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('snapshot_id', z.snapshot_id, 'actor', z.actor)), '[]'::jsonb) from (
    select q.snapshot_id, q.actor from (
      select o.snapshot_id, o.actor from public.appraisal_doc_opens o
       where not exists (select 1 from public.appraisal_doc_mail m where m.snapshot_id = o.snapshot_id and m.actor = o.actor and o.id = any(m.open_ids))
       group by o.snapshot_id, o.actor having min(o.at) <= now() - interval '10 minutes' limit 50) q
    union
    select c.snapshot_id, c.actor from (
      select e.snapshot_id, e.actor from public.appraisal_events e where e.kind = 'answer_changed' and e.notified_at is null
       group by e.snapshot_id, e.actor having min(e.at) <= now() - interval '10 minutes' limit 50) c) z
$$;
create function public.appraisal_changes_claim(p_snapshot uuid, p_actor text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ids bigint[]; first_at timestamptz; qs jsonb; em text := lower(btrim(coalesce(p_actor, '')));
begin
  perform pg_advisory_xact_lock(hashtextextended('appraisal_changes_mail:' || coalesce(p_snapshot::text, '') || ':' || em, 0));
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is null then return null; end if;
  select array_agg(e.id), min(e.at) into ids, first_at from public.appraisal_events e where e.snapshot_id = s.id and e.actor = em and e.kind = 'answer_changed' and e.notified_at is null;
  if ids is null or first_at > now() - interval '10 minutes' then return null; end if;
  update public.appraisal_events set notified_at = now() where id = any (ids);
  select jsonb_agg(z.question order by z.at) into qs from (select e.detail->>'question' as question, min(e.at) as at from public.appraisal_events e where e.id = any (ids) group by 1) z;
  return jsonb_build_object('questions', qs, 'address', s.content->>'address', 'appraisal_id', s.appraisal_id, 'property_id', s.property_id, 'version', s.version,
    'who', (select r->>'name' from jsonb_array_elements(s.recipients) r where lower(r->>'email') = em limit 1), 'email', em);
end $$;

alter table public.timeline_templates add column part text constraint timeline_templates_part_check check (part in ('prep', 'photos', 'market', 'settle'));
update public.timeline_templates set part = 'market' where key in ('sale_deadline', 'auction') and kind = 'segment';
update public.timeline_templates set part = 'settle' where key = 'settlement' and kind = 'segment';

insert into public.timeline_templates (key, kind, name, blurb, stages, parts, lengths, steps, method, position, updated_by, part)
select v.key, 'segment', v.name, v.blurb, v.stages::smallint[], '{}', v.lengths::jsonb, v.steps::jsonb, v.method::jsonb,
    (select coalesce(max(position), 0) from public.timeline_templates) + v.n, 'your campaign', v.part
from (values
  (1, 'light_tidy', 'prep', 'Light tidy', 'A tidy up and the garden, then ready', '{4}', '{"4":10}',
   '[{"stage":4,"title":"Tidy, clean and clear the benches","day":0},{"stage":4,"title":"Lawns and gardens tidied","day":4},{"stage":4,"title":"Walk through together before the photos","day":-7,"from":"end"}]', null),
  (2, 'declutter_style', 'prep', 'Declutter and style', 'Clear out, then style each room for the buyers you have in mind', '{4}', '{"4":21}',
   '[{"stage":4,"title":"Declutter, room by room","day":0},{"stage":4,"title":"Anything you won''t need goes to storage","day":7},{"stage":4,"title":"Rooms styled for the buyers we have in mind","day":-8,"from":"end"},{"stage":4,"title":"Walk through together before the photos","day":-7,"from":"end"}]', null),
  (3, 'repairs_first', 'prep', 'Repairs first', 'Small repairs and painting before the styling', '{4}', '{"4":35}',
   '[{"stage":4,"title":"List the repairs worth doing, and who will do them","day":0},{"stage":4,"title":"Repairs and painting done","day":-14,"from":"end"},{"stage":4,"title":"Declutter and clean","day":-10,"from":"end"},{"stage":4,"title":"Walk through together before the photos","day":-7,"from":"end"}]', null),
  (4, 'day_shoot', 'photos', 'Day shoot', 'Photos in good daylight', '{4}', '{}',
   '[{"stage":4,"title":"Photos in good daylight","day":-5,"from":"end"},{"stage":4,"title":"Photos ready for you to look over","day":-3,"from":"end"}]', null),
  (5, 'twilight', 'photos', 'Twilight', 'Daylight photos, and again at dusk', '{4}', '{}',
   '[{"stage":4,"title":"Photos in good daylight","day":-6,"from":"end"},{"stage":4,"title":"Twilight photos, lights on","day":-6,"from":"end"},{"stage":4,"title":"Photos ready for you to look over","day":-3,"from":"end"}]', null),
  (6, 'drone_3d', 'photos', 'Drone and 3D', 'Daylight photos, the home from above and a 3D walk through', '{4}', '{}',
   '[{"stage":4,"title":"Photos in good daylight","day":-6,"from":"end"},{"stage":4,"title":"Drone photos, on a still day","day":-6,"from":"end"},{"stage":4,"title":"3D walk through and floor plan","day":-5,"from":"end"},{"stage":4,"title":"Photos and tour ready for you to look over","day":-3,"from":"end"}]', null),
  (7, 'deadline_4wk', 'market', '4-week deadline', 'A deadline four weeks after going live', '{4,5,6}', '{"5":28}',
   '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},{"stage":5,"title":"Goes live online","day":0},{"stage":5,"title":"First open home","day":3,"time":"11am"},{"stage":5,"title":"Your weekly report","day":5},{"stage":5,"title":"Second open home","day":10,"time":"11am"},{"stage":5,"title":"Your weekly report","day":12},{"stage":5,"title":"Third open home","day":17,"time":"11am"},{"stage":5,"title":"Your weekly report","day":19},{"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},{"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},{"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]',
   '{"method":"deadline","from":"end","day":0,"time":"16:00"}'),
  (8, 'negotiation', 'market', 'Negotiation', 'Open to offers from the first day, with no finish date', '{4,5,6}', '{"5":42}',
   '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},{"stage":5,"title":"Goes live online","day":0},{"stage":5,"title":"First open home","day":3,"time":"11am"},{"stage":5,"title":"Your weekly report","day":5},{"stage":5,"title":"Second open home","day":10,"time":"11am"},{"stage":5,"title":"Your weekly report","day":12},{"stage":5,"title":"We look together at how it''s going, and what to change","day":21},{"stage":6,"title":"Each offer brought to you as it comes: you decide"}]',
   '{"method":"negotiation"}'),
  (9, 'section_campaign', 'market', 'Section', 'Bare land, priced, over a longer campaign', '{4,5,6}', '{"5":90}',
   '[{"stage":4,"title":"Boundaries marked and the section mown","day":0},{"stage":4,"title":"Photos and media","day":-5,"from":"end"},{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},{"stage":5,"title":"Goes live online","day":0},{"stage":5,"title":"Builders and developers told","day":2},{"stage":5,"title":"Your weekly report","day":7},{"stage":5,"title":"We look together at how it''s going, and what to change","day":28},{"stage":6,"title":"Each offer brought to you as it comes: you decide"}]',
   '{"method":"priced"}'),
  (10, 'settlement_4wk', 'settle', '4-week settlement', 'A quick settlement, four weeks from unconditional', '{8}', '{"8":28}',
   '[{"stage":8,"title":"About a week out: the buyers'' pre-settlement inspection","day":-7,"from":"end"},{"stage":8,"title":"Settlement day: your sale is complete","day":0,"from":"end"},{"stage":8,"title":"Keys handed to the buyers","day":0,"from":"end"},{"stage":8,"title":"Commission received","day":1,"from":"end","hidden":true}]', null),
  (11, 'settlement_long', 'settle', 'Long settlement', 'Three months from unconditional, for time to find the next home', '{8}', '{"8":90}',
   '[{"stage":8,"title":"Halfway: check in on your next home and the movers","day":-45,"from":"end"},{"stage":8,"title":"About a week out: the buyers'' pre-settlement inspection","day":-7,"from":"end"},{"stage":8,"title":"Settlement day: your sale is complete","day":0,"from":"end"},{"stage":8,"title":"Keys handed to the buyers","day":0,"from":"end"},{"stage":8,"title":"Commission received","day":1,"from":"end","hidden":true}]', null)
  ) v(n, key, part, name, blurb, stages, lengths, steps, method)
on conflict (key) do nothing;

create function public.agent_timeline_template_part(p_key text, p_part text) returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_part is not null and p_part not in ('prep', 'photos', 'market', 'settle') then raise exception 'Choose Preparation, Photos and media, On the market or Offers and settlement'; end if;
  update public.timeline_templates set part = p_part, updated_at = now(), updated_by = public.timeline_me() where key = p_key and kind = 'segment';
  if not found then raise exception 'That template isn''t on your list'; end if;
end $$;

alter table public.property_timelines add column campaign_package jsonb constraint property_timelines_campaign_package_check check (campaign_package is null or (jsonb_typeof(campaign_package) = 'object' and length(campaign_package::text) <= 8000)),
  add column campaign_shared_at timestamptz, add column campaign_shared_by text, add column campaign_buyers_ok_at timestamptz, add column campaign_undo jsonb,
  add column campaign_owner_new jsonb not null default '{}'::jsonb constraint property_timelines_campaign_owner_new_check check (jsonb_typeof(campaign_owner_new) = 'object');

update public.property_timelines t set campaign_owner_new = m.o from (
  select pp.property_id, jsonb_object_agg(pp.id::text, jsonb_build_object('owner', r.kept->'joined'->'at', 'came', r.kept->'joined'->'at')) o
    from public.record_shelf r cross join lateral jsonb_array_elements_text(r.kept->'joined'->'moved'->'property_people.property_id') i(id)
    join public.property_people pp on pp.id = i.id::uuid and pp.property_id = (r.kept->'joined'->>'to')::uuid
   where r.kind = 'property' and r.kept ? 'joined' group by pp.property_id) m
 where t.property_id = m.property_id and t.closed_at is null;

alter table public.timeline_stages add column time_round smallint constraint timeline_stages_time_round_check check (time_round >= 1), add column ran_to date,
  add column round_was jsonb constraint timeline_stages_round_was_check check (jsonb_typeof(round_was) = 'array');
alter table public.timeline_steps add column time_round smallint constraint timeline_steps_time_round_check check (time_round >= 1),
  add column round_was jsonb constraint timeline_steps_round_was_check check (jsonb_typeof(round_was) = 'array');

create or replace function public.timeline_state(p_timeline uuid) returns jsonb language sql stable security definer set search_path = public set timezone = 'UTC' as $$
  select jsonb_build_object('timeline', to_jsonb(t) - '{removed_batch,updated_at,campaign_package,campaign_shared_at,campaign_shared_by,campaign_buyers_ok_at,campaign_undo,campaign_owner_new}'::text[],
    'stages', (select jsonb_agg(to_jsonb(s) - array['updated_at', case when s.time_round is null then 'time_round' else '' end, case when s.ran_to is null then 'ran_to' else '' end, case when s.round_was is null then 'round_was' else '' end] order by s.stage) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - array['updated_at', case when x.time_round is null then 'time_round' else '' end, case when x.round_was is null then 'round_was' else '' end] order by x.id), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id))
  from public.property_timelines t where t.id = p_timeline $$;

create or replace function public.timeline_json(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'timeline', to_jsonb(t) - '{removed_batch,campaign_undo,campaign_owner_new}'::text[],
    'address', p.address, 'profile_only', p.profile_only, 'property_stage', p.stage, 'today', timeline_today(),
    'stages', (select coalesce(jsonb_agg(to_jsonb(s) - '{time_round,ran_to,round_was}'::text[] order by s.stage), '[]'::jsonb) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - '{time_round,round_was}'::text[] order by x.stage, x.on_date nulls last, x.position, x.created_at), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id),
    'comments', (select coalesce(jsonb_agg(to_jsonb(c) order by c.at desc), '[]'::jsonb) from public.timeline_comments c where c.timeline_id = t.id),
    'suggestion', public.timeline_suggestion(t),
    'cycles', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'cycle', o.cycle, 'stage', o.stage, 'closed_at', o.closed_at, 'created_at', o.created_at) order by o.cycle), '[]'::jsonb)
      from public.property_timelines o where o.property_id = t.property_id),
    'schedule', (select jsonb_build_object('agreement_id', a.id, 'ref', a.ref, 'countersigned_at', a.countersigned_at, 'method', a.config->>'method',
        'phases', timeline_len(a.config->'schedule'->'phases'), 'events', coalesce(timeline_len(a.config->'schedule'->'events'), 0))
      from public.agreements a where a.property_id = t.property_id and a.status = 'countersigned' and timeline_in_cycle(t.property_id, a.created_at)
        and timeline_len(a.config->'schedule'->'phases') >= 3
      order by a.countersigned_at desc limit 1),
    'removed', case when coalesce(timeline_len(t.removed_batch->'steps'), 0) > 0 then jsonb_build_object('at', t.removed_batch->'at', 'why', t.removed_batch->'why', 'steps', timeline_len(t.removed_batch->'steps')) end,
    'fell', case when t.removed_batch ? 'fell' then jsonb_build_object('at', t.removed_batch->'fell'->'at', 'from', t.removed_batch->'fell'->'from', 'to', t.removed_batch->'fell'->'to',
      'file', t.removed_batch->'fell'->'file', 'clean', timeline_fell_clean(t)) end,
    'accepted', (select jsonb_build_object('agreement_date', g.agreement_date, 'accepted_at', g.accepted_at, 'settlement', g.terms->'settlement')
      from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at)
        and g.accepted_at > coalesce(t.offer_fell_at, '-infinity'::timestamptz) order by g.accepted_at desc limit 1))
  from public.properties p where p.id = t.property_id $$;

create function public.timeline_on_market(p_timeline uuid, p_stage int) returns boolean language sql stable security definer set search_path = public as $$
  select p_stage >= 5 or exists (select 1 from public.timeline_steps x join public.timeline_stages s on s.timeline_id = x.timeline_id and s.stage = 5
    where x.timeline_id = p_timeline and x.stage = 5 and x.segment is not null and x.done_at is not null and coalesce(x.time_round, 1) = coalesce(s.time_round, 1)) $$;

create function public.timeline_round_moved() returns trigger language plpgsql security definer set search_path = public as $$
declare td date := public.timeline_today(); been smallint[]; s public.timeline_stages; ran boolean; up smallint[] := '{}'; here boolean := public.timeline_nzday(old.stage_at) < td;
begin
  select coalesce(array_agg(x.stage), '{}') into been from public.timeline_stages x where x.timeline_id = new.id and x.stage > new.stage and x.stage <= old.stage and (x.starts_on < td or (x.stage = old.stage and here));
  select * into s from public.timeline_stages where timeline_id = new.id and stage = 5;
  ran := public.timeline_on_market(new.id, case when s.ran_to = 'infinity' then 0 else old.stage end)
    and case when s.starts_on is null then here else s.starts_on < td or coalesce(s.starts_on > s.ran_to, false) end;
  if new.stage <= 4 and ran and (new.stage < 4 or old.stage > 4) then up := '{4,5,6}'; elsif new.stage < 4 and 4 = any (been) then up := '{4}'; end if;
  if new.stage < 3 and (up <> '{}' or been <> '{}') then up := up || '{1,2}'::smallint[]; end if;
  if new.stage <= 3 and old.stage >= 3 and (up <> '{}' or been <> '{}') then up := up || 3::smallint; end if;
  if new.stage < 7 and old.stage > 6 and (been && '{7,8}'::smallint[] or coalesce(new.offer_fell_at = now(), false)) then up := up || '{7,8}'::smallint[]; end if;
  if 9 = any (been) then up := up || 9::smallint; end if;
  update public.timeline_stages x set time_round = case when x.stage = any (up) then coalesce(x.time_round, 1) + 1 else x.time_round end, ran_to = null, round_was = null
    where x.timeline_id = new.id and (x.stage = any (up) or x.ran_to is not null or x.round_was is not null);
  update public.timeline_steps x set time_round = y.time_round, round_was = null from public.timeline_stages y
    where x.timeline_id = new.id and x.stage = any (up) and (x.stage not in (7, 8) or new.offer_fell_at is distinct from now()) and x.segment is not null and x.done_at is null and not x.edited and y.timeline_id = new.id and y.stage = x.stage;
  return null;
end $$;
create trigger timeline_round_moved after update of stage on public.property_timelines for each row when (new.stage < old.stage) execute function public.timeline_round_moved();

create function public.timeline_round_dates() returns trigger language plpgsql security definer set search_path = public as $$
declare td date := public.timeline_today(); h int; was jsonb := coalesce(old.round_was, '[]'::jsonb); this jsonb := jsonb_build_array(old.starts_on, old.ends_on, old.ran_to);
begin
  if was <> '[]'::jsonb and (was->-1) - 2 = jsonb_build_array(new.starts_on, new.ends_on) then
    new.ran_to := (was->-1->>2)::date; new.round_was := nullif(was - (-1), '[]'::jsonb); return new;
  end if;
  if jsonb_array_length(was) >= 40 then was := was - 0; end if;
  if old.ran_to = 'infinity' then   -- the dates it was waiting for
    if new.ends_on is null or new.ends_on >= td then new.ran_to := null; new.round_was := was || jsonb_build_array(this); end if;
    return new;
  end if;
  select stage into h from public.property_timelines where id = new.timeline_id;
  if (old.starts_on < td or old.ran_to is not null) and (h = new.stage or new.stage = 5 and public.timeline_on_market(new.timeline_id, h)) then
    new.ran_to := least(old.ran_to, coalesce(old.ends_on, td), new.ends_on, case when new.stage < 5 then td - 1 end); new.round_was := was || jsonb_build_array(this);
  end if;
  return new;
end $$;
create trigger timeline_round_dates before update on public.timeline_stages for each row
  when (new.stage in (1, 2, 3, 5) and (new.starts_on is distinct from old.starts_on or new.ends_on is distinct from old.ends_on)) execute function public.timeline_round_dates();

create function public.timeline_round_day() returns trigger language plpgsql security definer set search_path = public as $$
declare r smallint;
begin
  if old.round_was is not null and new.on_date is not distinct from (old.round_was->>0)::date then
    new.time_round := (old.round_was->>1)::smallint; new.round_was := null; return new;
  end if;
  select s.time_round into r from public.timeline_stages s where s.timeline_id = new.timeline_id and s.stage = new.stage;
  if new.on_date is not null and r > coalesce(old.time_round, 1) then new.time_round := r; new.round_was := jsonb_build_array(old.on_date, old.time_round); end if;
  return new;
end $$;
create trigger timeline_round_day before update on public.timeline_steps for each row
  when (new.segment is not null and new.done_at is null and new.on_date is distinct from old.on_date) execute function public.timeline_round_day();

create function public.timeline_round_open(t public.property_timelines, g public.timeline_templates) returns void language plpgsql security definer set search_path = public as $$
declare k int; grp smallint[]; s public.timeline_stages; past boolean; ran date;
begin
  foreach k in array case when t.stage <= 3 then array[t.stage::int, 5] else array[5] end loop
    grp := case when k = 5 then '{4,5,6}' when k = 3 then '{3}' else '{1,2}' end;
    continue when not exists (select 1 from jsonb_array_elements(g.steps) e where e->>'stage' = any (grp::text[]));
    select * into s from public.timeline_stages where timeline_id = t.id and stage = k;
    past := t.stage = 5 and k = 5 and s.ends_on < public.timeline_today() and s.ran_to is distinct from 'infinity' and not coalesce(s.starts_on > s.ran_to, false)
      and exists (select 1 from public.timeline_steps x join public.timeline_stages y on y.timeline_id = x.timeline_id and y.stage = x.stage
        where x.timeline_id = t.id and x.stage = any (grp) and x.segment is not null and (x.done_at is not null or x.edited) and coalesce(x.time_round, 1) = coalesce(y.time_round, 1));
    if s.starts_on > s.ran_to then ran := s.ran_to; elsif past then ran := s.ends_on; else continue; end if;
    update public.timeline_stages x set time_round = coalesce(x.time_round, 1) + 1, ran_to = case when x.stage = 5 and past then 'infinity'::date end, round_was = null where x.timeline_id = t.id and x.stage = any (grp);
    update public.timeline_steps x set time_round = y.time_round, round_was = null from public.timeline_stages y
      where x.timeline_id = t.id and x.stage = any (grp) and x.segment is not null and x.done_at is null and (not x.edited or x.on_date > ran) and y.timeline_id = t.id and y.stage = x.stage;
  end loop;
end $$;

with b as (
  select t.id, s.stage, max(e.at) as at from public.property_timelines t
    join public.property_events e on e.property_id = t.property_id and e.kind = 'timeline_stage' and e.detail->>'timeline' = t.id::text and e.detail->>'direction' = 'back'
    cross join lateral (select (e.detail->>'from')::int as f, (e.detail->>'to')::int as d) v
    join public.timeline_stages s on s.timeline_id = t.id and (v.d <= 4 and s.stage between case when v.d = 2 then 1 else v.d end and case when v.f >= 5 then 6 else v.f end
      or v.d <= 6 and v.f >= 7 and s.stage in (7, 8) and (t.offer_fell_at is null or e.at > t.offer_fell_at))
  where t.closed_at is null and not coalesce(t.removed_batch ? 'fell', false)
    and not exists (select 1 from public.property_events o where o.property_id = t.property_id and o.kind = 'timeline_stage' and o.detail->>'timeline' = t.id::text
      and (o.detail->>'to')::int = v.f and o.at <= e.at and timeline_nzday(o.at) = timeline_nzday(e.at))
  group by t.id, s.stage
), up as (update public.timeline_stages s set time_round = 2 from b where s.timeline_id = b.id and s.stage = b.stage)
update public.timeline_steps x set time_round = 2 from b where x.timeline_id = b.id and x.stage = b.stage and x.segment is not null and (x.created_at > b.at or x.done_at > b.at or x.done_at is null and not x.edited);

create function public.timeline_segment_steps(t public.property_timelines, g public.timeline_templates, p_by text, p_title text default null, p_again boolean default false) returns int language plpgsql security definer set search_path = public as $$
declare s jsonb; i int; st int; n int := 0; sr public.timeline_stages; sd int; fr text; ttl text; dy date; late boolean; hd boolean; r int; used uuid[] := '{}'; twin uuid;
begin
  for s, i in select e.value, e.o - 1 from jsonb_array_elements(g.steps) with ordinality as e(value, o) order by e.o loop
    st := public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages');
    sd := public.timeline_int(s->'day', -400, 400, 'A step''s day is a whole number of days, up to 400');
    ttl := left(btrim(s->>'title'), 200); fr := coalesce(s->>'from', 'start');
    hd := coalesce(public.timeline_bool(s->'hidden', 'Hide from seller is on or off'), false) and st between 3 and 8;
    if p_title is not null and ttl <> p_title then continue; end if;
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = st;
    r := coalesce(sr.time_round, 1);
    select x.id into twin from public.timeline_steps x
      cross join lateral (select coalesce(x.time_round, 1) = r and not (st in (7, 8) and x.time_round is null and coalesce(x.created_at <= t.offer_fell_at, false)) as now,
        x.stage = st and x.title = ttl and x.tpl_day is not distinct from sd and x.tpl_from is not distinct from fr as same) z
      where x.timeline_id = t.id and x.segment is not null and x.id <> all (used)
        and case when x.segment <> g.key then z.now and z.same and not (x.segment = any (t.segments)) and (x.done_at is not null or x.edited)
          else (z.now or (x.hidden and not hd and x.done_at is null and st not in (7, 8)))
            and (z.same or (x.position = i and (x.stage = st or x.edited) and (x.title = ttl or (x.tpl_day is not distinct from sd and x.tpl_from is not distinct from fr))
              and not exists (select 1 from jsonb_array_elements(g.steps) e where e->>'stage' = x.stage::text and left(btrim(e->>'title'), 200) = x.title
                and (e->>'day')::int is not distinct from x.tpl_day and coalesce(e->>'from', 'start') is not distinct from x.tpl_from))) end
      order by (x.segment = g.key) desc, z.now desc, z.same desc, (x.position = i) desc, x.position, x.id limit 1;
    if found then used := used || twin; continue; end if;
    if p_again and not exists (select 1 from public.timeline_steps x where x.timeline_id = t.id and (x.segment = g.key or x.segment <> all (t.segments)) and coalesce(x.time_round, 1) < r
      and x.stage = any (case when st <= 2 then '{1,2}' when st = 3 then '{3}' when st <= 6 then '{4,5,6}' when st <= 8 then '{7,8}' else '{9}' end::int[])) then continue; end if;
    dy := timeline_step_day(st, sr.starts_on, sr.ends_on, sd, s->>'from');
    late := st in (4, 5) and t.stage >= 6;
    if late and dy <= public.timeline_today() then dy := null; end if;
    insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, hidden, segment, tpl_day, tpl_from, after_campaign, position, created_by, time_round)
      values (t.id, st, ttl, dy, left(coalesce(s->>'time', ''), 20), hd, g.key, sd, fr, late, i, p_by, r) returning id into twin;
    used := used || twin; n := n + 1;
  end loop;
  return n;
end $$;
create or replace function public.timeline_segment_put(t public.property_timelines, p_key text, p_by text) returns int language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; n int := 0; sr public.timeline_stages; m text; fin timestamptz; d int; tm text; so date; again boolean := p_key = any (t.segments);
begin
  select * into g from public.timeline_templates where key = p_key and kind = 'segment' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  perform public.timeline_round_open(t, g);
  if again and not exists (select 1 from public.timeline_steps x join public.timeline_stages s on s.timeline_id = x.timeline_id and s.stage = x.stage
    where x.timeline_id = t.id and (x.segment = p_key or x.segment <> all (t.segments)) and coalesce(x.time_round, 1) < coalesce(s.time_round, 1)) then return 0; end if;
  perform public.timeline_template_check('segment', jsonb_build_object('steps', g.steps, 'method', g.method));
  n := public.timeline_segment_steps(t, g, p_by, null, again);
  if again and n = 0 then return 0; end if;
  m := g.method->>'method';
  if m is not null and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = 5;
    fin := null; d := coalesce(public.timeline_int(g.method->'day', -400, 400, 'The method''s day is a whole number of days, up to 400'), 0); tm := coalesce(g.method->>'time', '16:00');
    if timeline_is_ult(m) then
      if coalesce(g.method->>'from', 'end') = 'end' and sr.ends_on is not null then fin := ((sr.ends_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland';
      elsif coalesce(g.method->>'from', 'end') = 'start' and sr.starts_on is not null then fin := ((sr.starts_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland'; end if;
    end if;
    so := public.timeline_run_start(t.id, sr.starts_on);
    if fin is not null and (fin <= now() or (t.stage >= 6 and timeline_nzday(fin) <= timeline_today()) or (so is not null and timeline_nzday(fin) < so)) then fin := null; end if;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin,
        case when fin is not null then 'proposed' end, p_key, p_by);
  end if;
  if not again then update public.property_timelines set segments = segments || p_key where id = t.id; end if;
  return n;
end $$;

create function public.agent_campaign_part(p_timeline uuid, p_part text, p_key text) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; k text; n int := 0; ph int := 0; off_photos boolean := false; me text := public.timeline_me(); was jsonb; now_is jsonb; pick uuid := gen_random_uuid();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_part is null or p_part not in ('prep', 'photos', 'market', 'settle') then raise exception 'Choose Preparation, Photos and media, On the market or Offers and settlement'; end if;
  t := public.timeline_take(p_timeline);
  if p_key is not null and not exists (select 1 from public.timeline_templates g where g.key = p_key and g.part = p_part and g.kind = 'segment' and g.archived_at is null) then raise exception 'That template isn''t on your list for this part'; end if;
  was := public.timeline_state(t.id);
  foreach k in array t.segments loop
    if k is distinct from p_key and exists (select 1 from public.timeline_templates g where g.key = k and g.part = p_part) then
      perform public.timeline_segment_off(t.id, k); off_photos := off_photos or p_part = 'photos';
    end if;
  end loop;
  select * into t from public.property_timelines where id = t.id;
  if p_key is not null then n := public.timeline_segment_put(t, p_key, me); end if;
  if exists (select 1 from public.property_timelines x, unnest(x.segments) u join public.timeline_templates g on g.key = u and g.part = 'photos' where x.id = t.id) then
    delete from public.timeline_steps s using public.timeline_templates g where g.key = s.segment and g.part = 'market' and s.timeline_id = t.id and s.title = 'Photos and media' and s.done_at is null and not s.edited;
    get diagnostics ph = row_count;
  elsif off_photos then
    perform public.timeline_segment_steps(t, g, me, 'Photos and media') from public.timeline_templates g where g.key = any (t.segments) and g.part = 'market';
  end if;
  now_is := public.timeline_state(t.id);
  if now_is is distinct from was then
    update public.property_timelines set campaign_undo = jsonb_build_object('id', pick, 'part', p_part, 'before', was, 'after', md5(now_is::text)) where id = t.id;
  end if;
  return jsonb_build_object('ok', true, 'steps', n, 'photos', ph, 'undo', case when now_is is distinct from was then pick end);
end $$;
create function public.agent_campaign_part_undo(p_timeline uuid, p_pick uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; b jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline); b := t.campaign_undo->'before';
  if b is null then raise exception 'There is nothing to undo here'; end if;
  if t.campaign_undo->>'id' is distinct from p_pick::text then raise exception 'Another choice has been made since, perhaps on another device, so this one can''t be undone. Nothing was changed. Open this page again to see what is there now'; end if;
  if md5(public.timeline_state(t.id)::text) is distinct from t.campaign_undo->>'after' then raise exception 'The timeline has changed since, so it can''t all be put back as it was. Nothing was changed. You can choose the template again yourself'; end if;
  delete from public.timeline_steps x where x.timeline_id = t.id and not exists (select 1 from jsonb_array_elements(b->'steps') e where e->>'id' = x.id::text);
  insert into public.timeline_steps select (jsonb_populate_record(null::public.timeline_steps, e || jsonb_build_object('updated_at', now()))).* from jsonb_array_elements(b->'steps') e
    where not exists (select 1 from public.timeline_steps x where x.id::text = e->>'id');
  update public.timeline_steps x set time_round = (e->>'time_round')::smallint, round_was = nullif(e->'round_was', 'null') from jsonb_array_elements(b->'steps') e
    where x.timeline_id = t.id and x.id::text = e->>'id' and (x.time_round is distinct from (e->>'time_round')::smallint or x.round_was is distinct from nullif(e->'round_was', 'null'));
  update public.timeline_stages x set time_round = (e->>'time_round')::smallint, ran_to = (e->>'ran_to')::date, round_was = nullif(e->'round_was', 'null') from jsonb_array_elements(b->'stages') e
    where x.timeline_id = t.id and x.stage = (e->>'stage')::int
      and (x.time_round is distinct from (e->>'time_round')::smallint or x.ran_to is distinct from (e->>'ran_to')::date or x.round_was is distinct from nullif(e->'round_was', 'null'));
  delete from public.timeline_methods where timeline_id = t.id;
  insert into public.timeline_methods select (jsonb_populate_record(null::public.timeline_methods, e)).* from jsonb_array_elements(b->'methods') e;
  update public.property_timelines set segments = (jsonb_populate_record(null::public.property_timelines, b->'timeline')).segments, campaign_undo = null where id = t.id;
  if public.timeline_state(t.id) is distinct from b then raise exception 'It couldn''t all be put back as it was, so nothing was changed'; end if;
  return jsonb_build_object('ok', true, 'part', t.campaign_undo->'part');
end $$;

create function public.campaign_extra_priced(p_name text) returns boolean language plpgsql immutable set search_path = public as $$
declare x text := normalize(coalesce(p_name, ''), nfkc); r text;
  big constant text := '(eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million)';
  word constant text := '(one|two|three|four|five|six|seven|eight|nine|ten|' || big || ')';
  num constant text := '(\d{1,3}(,\d{3})+|\d+|' || word || '([ -](and )?' || word || ')*)';
  sort constant text := '((letterbox|colour|printed|glossy|a[0-6]|dl|3d|extra|large|small|professional|twilight|drone|aerial|social|street|corflute|sale|directional) ){0,3}';
  thing constant text := '(flyers?|brochures?|letters?|postcards?|cards?|leaflets?|booklets?|magazines|posters|prints|copies|homes|households|letterboxes|signs|signboards|boards|photoboards|flags|banners|photos?|images?|videos|clips|reels|posts|stories|ads|emails|words|views|impressions)';
begin
  x := regexp_replace(x, '\s+', ' ', 'g');
  if x ~ '[$£€¥¢%@]' or x ~* '\m(per\s?cents?|percent(age)?s?|pct|gst|fees?|commissions?|costs?|costing|prices?|priced|pricing|discount(s|ed)?|dollars?|bucks|cents?|nzd|aud|charges?|charged|surcharges?|quoted?|rebates?|refunds?|deposits?)\M'
     or x ~* ('\m' || num || ' ?(each|ea|apiece|per|grand)\M')                      -- 95 each
     or x ~* ('\m' || num || ' ?(x )?' || sort || thing || ' ?x ?\d') then return true; end if;   -- 2 signs x 95
  x := regexp_replace(x, '\m(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?|spring|summer|autumn|winter)[.,]? (?:202[6-9]|203[0-5])\M(?![.,:/]?\d)', '\1', 'gi');
  foreach r in array array[
    '\m360 ?(°|degrees?\M)', '\m360 (virtual )?(tours?|videos?|photos?|views?|walk)\M', '\m[48] ?k (video|drone|film|footage|photo|tour|walk)', '\m(video|film|footage|drone)s?,? (in )?[48] ?k\M',
    '\m([12]?\d|3[01])(st|nd|rd|th)?( of)? (jan(uary)?|feb(ruary)?|mar(ch)?|apr(il)?|may|june?|july?|aug(ust)?|sept?(ember)?|oct(ober)?|nov(ember)?|dec(ember)?)\M', '\m\d{1,2}(st|nd|rd|th)\M', '\m(1[0-2]|[1-9])([:.][0-5]\d)? ?(am|pm)\M',
    '\m\d+(\.\d+)? ?(mm|cm|m)? ?x ?\d+(\.\d+)? ?(mm|cm|m|metres?)\M', '\m\d+ ?(mm|cm|m2|sqm)\M', '\m\d{1,2}[ -]?(m|km|metres?)\M', '\m1 ?[/⁄] ?[248]\M',
    '\m\d{1,2}(\.\d)?[ -]?(seconds?|secs?|minutes?|mins?|sided)\M', '\m([1-9]|1\d|2[0-4])(\.\d)?[ -]?(hours?|hrs?)\M', '\m([1-9]|[12]\d|3[01]|60|90)[ -]?(days?|weeks?|months?)\M', '\m([1-9]|[1-3]\d|4[0-8])[ -]?pages?\M',
    '\m' || num || ' ?(x )?' || sort || thing || '\M', '\m' || thing || ' ?x ?' || num || '\M', '\ma[0-6]\M', '\m[23]d\M', '\mmp4\M', '\m(720|1080)p\M', '(^|[^\d.,:/])[1-9]\M(?![.,:/]?[\d|]| k\M)'] loop
    x := regexp_replace(x, r, '|', 'gi');
  end loop;
  return x ~ '\d' or x ~* ('\m' || big || '\M');
end $$;

create function public.campaign_extras_held(p_package jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_agg(e.v->>'name' order by e.i), '[]'::jsonb) from jsonb_array_elements(coalesce(p_package->'extras', '[]'::jsonb)) with ordinality e(v, i) where public.campaign_extra_priced(e.v->>'name') $$;

create function public.agent_campaign_package(p_timeline uuid, p_package jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; o jsonb; x record; e jsonb; items jsonb := '{}'::jsonb; ex jsonb := '[]'::jsonb; qu jsonb := '{}'::jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_package is not null and jsonb_typeof(p_package) <> 'null' then
    if jsonb_typeof(p_package) <> 'object' or jsonb_typeof(coalesce(p_package->'items', '{}'::jsonb)) <> 'object' or jsonb_typeof(coalesce(p_package->'extras', '[]'::jsonb)) <> 'array' or jsonb_typeof(coalesce(p_package->'quoted', '{}'::jsonb)) <> 'object' then raise exception 'That package doesn''t look right'; end if;
    for x in select key, value from jsonb_each(coalesce(p_package->'items', '{}'::jsonb)) loop
      if x.key !~ '^[a-z0-9_]{1,30}$' or jsonb_typeof(x.value) <> 'number' or (x.value #>> '{}') !~ '^[1-9][0-9]?$' then raise exception 'That package doesn''t look right'; end if;
      items := items || jsonb_build_object(x.key, x.value);
    end loop;
    for x in select key, value from jsonb_each(coalesce(p_package->'quoted', '{}'::jsonb)) loop
      if x.key !~ '^[a-z0-9_]{1,30}$' or jsonb_typeof(x.value) <> 'string' or length(x.value #>> '{}') > 20 then raise exception 'A quoted price is short, like $450'; end if;
      qu := qu || jsonb_build_object(x.key, x.value);
    end loop;
    for e in select value from jsonb_array_elements(coalesce(p_package->'extras', '[]'::jsonb)) loop
      if jsonb_typeof(e) <> 'object' or length(coalesce(e->>'name', '')) > 120 or length(coalesce(e->>'price', '')) > 20 then raise exception 'Keep each extra item to 120 letters and a short price'; end if;
      ex := ex || jsonb_build_object('name', btrim(coalesce(e->>'name', '')), 'price', btrim(coalesce(e->>'price', '')));
    end loop;
    if jsonb_array_length(ex) > 20 then raise exception 'Up to 20 extra items'; end if;
    o := jsonb_build_object('pkg', case when p_package->>'pkg' ~ '^[a-z0-9_]{1,30}$' then p_package->>'pkg' end, 'band', case when p_package->>'band' ~ '^[a-z0-9_]{1,30}$' then p_package->>'band' end,
      'items', items, 'extras', ex, 'quoted', qu, 'override', left(btrim(coalesce(p_package->>'override', '')), 20));
    if items = '{}'::jsonb and ex = '[]'::jsonb then o := null; end if;
  end if;
  if t.campaign_package is distinct from nullif(p_was, 'null'::jsonb) and t.campaign_package is distinct from o then return jsonb_build_object('ok', false, 'stale', true, 'package', t.campaign_package); end if;
  update public.property_timelines set campaign_package = o where id = t.id and campaign_package is distinct from o;
  return jsonb_build_object('ok', true, 'package', o, 'held', public.campaign_extras_held(o));
end $$;

create table public.campaign_calendars (
  timeline_id uuid primary key references public.property_timelines(id) on delete cascade,
  key text not null unique check (key ~ '^[A-Za-z0-9_-]{43}$'),
  made_at timestamptz not null default now(),
  off_at timestamptz                              -- an owner was taken off the file then, so the key changed: until Tim says the others have it
);
alter table public.campaign_calendars enable row level security;
revoke all on table public.campaign_calendars from public, anon, authenticated, service_role;

create function public.agent_campaign_share(p_timeline uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if coalesce(p_on, false) is distinct from (t.campaign_shared_at is not null) then
    update public.property_timelines set campaign_shared_at = case when p_on then now() end, campaign_shared_by = case when p_on then public.timeline_me() end where id = t.id returning * into t;
    insert into public.property_events (property_id, actor, kind, detail) values (t.property_id, public.timeline_me(), case when p_on then 'campaign_shared' else 'campaign_unshared' end, jsonb_build_object('timeline', t.id, 'cycle', t.cycle));
    delete from public.campaign_calendars where timeline_id = t.id;
    if p_on then insert into public.campaign_calendars (timeline_id, key) values (t.id, public.offer_token()); end if;
  end if;
  return jsonb_build_object('ok', true, 'shared_at', t.campaign_shared_at);
end $$;

create function public.agent_campaign_calendar_new(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; k text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  update public.campaign_calendars set key = public.offer_token(), made_at = now(), off_at = null where timeline_id = t.id and t.campaign_shared_at is not null returning key into k;
  if k is null then raise exception 'Share the campaign with them first'; end if;
  insert into public.property_events (property_id, actor, kind, detail) values (t.property_id, public.timeline_me(), 'campaign_calendar_new', jsonb_build_object('timeline', t.id, 'cycle', t.cycle));
  return jsonb_build_object('ok', true, 'calendar', k);
end $$;
create function public.agent_campaign_calendar_told(p_timeline uuid) returns void language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  update public.campaign_calendars set off_at = null where timeline_id = t.id;
end $$;
create function public.campaign_same_or_slip(a text, b text) returns boolean language plpgsql immutable set search_path = public as $$
declare x text := lower(regexp_replace(btrim(coalesce(a, '')), '\s+', ' ', 'g')); y text := lower(regexp_replace(btrim(coalesce(b, '')), '\s+', ' ', 'g'));
begin
  if x = y then return true; end if;
  if x = '' or y = '' or left(x, 1) <> left(y, 1) then return false; end if;
  while x <> '' and y <> '' and left(x, 1) = left(y, 1) loop x := substr(x, 2); y := substr(y, 2); end loop;
  while x <> '' and y <> '' and right(x, 1) = right(y, 1) loop x := left(x, -1); y := left(y, -1); end loop;
  return (length(x) <= 1 and length(y) <= 1) or (length(x) = 2 and x = reverse(y));
end $$;
create function public.campaign_same_owner(a text, b text) returns boolean language plpgsql immutable set search_path = public as $$
declare x text[]; y text[]; w text; i int := 2; ok boolean;
begin
  if regexp_replace(coalesce(a, ''), '\D', '', 'g') <> regexp_replace(coalesce(b, ''), '\D', '', 'g') then return false; end if;
  if public.campaign_same_or_slip(a, b) then return true; end if;
  x := array_replace(string_to_array(public.norm_name(regexp_replace(a, '[.,()''’]', '', 'g')), ' '), 'ltd', 'limited');
  y := array_replace(string_to_array(public.norm_name(regexp_replace(b, '[.,()''’]', '', 'g')), ' '), 'ltd', 'limited');
  if x = y then return true; end if;
  if (x || y) && '{trust,trusts,trustee,trustees,limited,company,co,inc,incorporated,corp,corporation,holding,holdings,partnership,estate,nominee,nominees,properties,investment,investments,group,society,foundation,llp,lp}'::text[] then return false; end if;
  if cardinality(x) > cardinality(y) then select y, x into x, y; end if;
  if cardinality(x) < 2 or x[1] <> y[1] or x[cardinality(x)] <> y[cardinality(y)] then return false; end if;
  foreach w in array x[2:cardinality(x) - 1] loop
    ok := false;
    while not ok and i < cardinality(y) loop
      ok := w = y[i] or (length(w) = 1 and left(y[i], 1) = w) or (length(y[i]) = 1 and left(w, 1) = y[i]); i := i + 1;
    end loop;
    if not ok then return false; end if;
  end loop;
  return true;
end $$;
create function public.campaign_person_off() returns trigger language plpgsql security definer set search_path = public as $$
declare tid uuid; cyc int; nn boolean := false; ne boolean := false; mk jsonb := '{}'::jsonb;
begin
  if tg_op = 'UPDATE' and new.property_id is distinct from old.property_id then
    update public.property_timelines set campaign_buyers_ok_at = case when old.role = 'contact' then campaign_buyers_ok_at end, campaign_owner_new = campaign_owner_new || jsonb_build_object(new.id::text, coalesce(campaign_owner_new->(new.id::text), '{}'::jsonb)
        || jsonb_build_object('owner', clock_timestamp(), 'came', clock_timestamp())) where property_id = new.property_id and closed_at is null;
  end if;
  if not exists (select 1 from public.properties where id = old.property_id) then return null; end if;
  if tg_op = 'UPDATE' and new.property_id is not distinct from old.property_id then
    begin
      nn := btrim(old.legal_name) <> '' and not public.campaign_same_owner(old.legal_name, new.legal_name);
      ne := btrim(old.email) <> '' and not public.campaign_same_or_slip(old.email, new.email);
      if btrim(old.email) = '' then ne := nn; elsif btrim(old.legal_name) = '' then nn := ne; end if;
      if nn then mk := mk || jsonb_build_object('name', clock_timestamp()); end if;
      if ne then mk := mk || jsonb_build_object('email', clock_timestamp()); end if;
      if old.role = 'contact' and new.role = 'owner' then mk := mk || jsonb_build_object('owner', clock_timestamp()); end if;
      if mk <> '{}'::jsonb then
        update public.property_timelines set campaign_owner_new = campaign_owner_new || jsonb_build_object(old.id::text, coalesce(campaign_owner_new->(old.id::text), '{}'::jsonb) || mk)
          where property_id = old.property_id and closed_at is null;
        update public.property_timelines set campaign_buyers_ok_at = null
          where property_id = old.property_id and closed_at is null and campaign_buyers_ok_at is not null and (nn or ne) and campaign_owner_new->(old.id::text) ?& array['name', 'email'];
      end if;
    exception when others then
      insert into public.shared_record_log (what, detail) values ('campaign_person_off', jsonb_build_object('property', old.property_id, 'error', sqlerrm));
    end;
  end if;
  if old.role = 'former' then return null; end if;
  if tg_op = 'UPDATE' and new.role <> 'former' and new.property_id is not distinct from old.property_id
     and (lower(btrim(new.email)) = lower(btrim(old.email)) or lower(btrim(new.legal_name)) = lower(btrim(old.legal_name))) then return null; end if;
  begin
    if tg_op = 'DELETE' or new.role = 'former' or new.property_id is distinct from old.property_id then
      update public.property_timelines set campaign_buyers_ok_at = null where property_id = old.property_id and closed_at is null and campaign_buyers_ok_at is not null;
    end if;
    if btrim(old.email) = '' and old.user_id is null then return null; end if;
    if btrim(old.email) <> '' and exists (select 1 from public.property_people pp where pp.property_id = old.property_id and pp.role <> 'former' and lower(btrim(pp.email)) = lower(btrim(old.email))) then return null; end if;
    update public.campaign_calendars k set key = public.offer_token(), made_at = now(), off_at = now() from public.property_timelines t
      where t.id = k.timeline_id and t.property_id = old.property_id and t.closed_at is null returning t.id, t.cycle into tid, cyc;
    if tid is not null then
      insert into public.property_events (property_id, actor, kind, detail) values (old.property_id, public.timeline_me(), 'campaign_calendar_new', jsonb_build_object('timeline', tid, 'cycle', cyc, 'why', 'owner_off'));
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('campaign_person_off', jsonb_build_object('property', old.property_id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger campaign_person_off after delete or update of role, email, legal_name, property_id on public.property_people for each row execute function public.campaign_person_off();
create or replace function public.agent_timelines_brief(p_properties uuid[] default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('timeline_id', t.id, 'property_id', t.property_id, 'address', p.address, 'stage', t.stage,
      'profile_only', p.profile_only, 'link_off_at', (select k.off_at from public.campaign_calendars k where k.timeline_id = t.id), 'suggestion', public.timeline_suggestion(t),
      'comments', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'words', c.words, 'stage', c.stage, 'at', c.at) order by c.at), '[]'::jsonb)
        from public.timeline_comments c where c.timeline_id = t.id and c.seen_at is null)) order by p.address), '[]'::jsonb)
    from public.property_timelines t join public.properties p on p.id = t.property_id
    where t.closed_at is null and (p_properties is null or t.property_id = any (p_properties))
      and not exists (select 1 from public.record_shelf r where r.kind = 'property' and r.record_id = t.property_id and r.state = 'removed'));
end $$;
create function public.campaign_calendar_read(p_key text) returns jsonb language sql stable security definer set search_path = public as $$
  select public.timeline_seller_view(t) from public.campaign_calendars k join public.property_timelines t on t.id = k.timeline_id
   where k.key = p_key and t.closed_at is null and t.campaign_shared_at is not null $$;

create function public.campaign_buyers_before(t public.property_timelines) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.buyer_plans b join public.properties p on p.id = b.property_id where b.property_id = t.property_id
    and (coalesce(b.created_at <= p.cycle_at, false)
      or exists (select 1 from public.property_people o where o.property_id = b.property_id and o.created_at <= b.created_at
             and not coalesce((t.campaign_owner_new->(o.id::text)->>'came')::timestamptz > b.created_at, false))
         and exists (select 1 from public.property_people o where o.property_id = b.property_id and o.role <> 'contact')
         and not exists (select 1 from public.property_people o cross join lateral (select t.campaign_owner_new->(o.id::text) as m) z
           where o.property_id = b.property_id and o.role = 'owner' and o.created_at <= b.created_at
             and not coalesce(least((z.m->>'name')::timestamptz, (z.m->>'email')::timestamptz) > b.created_at and z.m ?& array['name', 'email'], false)
             and not coalesce((z.m->>'owner')::timestamptz > b.created_at, false)))
    and not coalesce(t.campaign_buyers_ok_at > coalesce(p.cycle_at, '-infinity'), false)) $$;
create function public.agent_campaign_buyers_ok(p_timeline uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  update public.property_timelines set campaign_buyers_ok_at = case when p_on then clock_timestamp() end where id = t.id;
  return jsonb_build_object('ok', true);
end $$;

create function public.campaign_package_there(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.property_timelines t where t.property_id = p_property and t.campaign_package is not null) $$;
revoke all on function public.campaign_package_there(uuid) from public, anon, authenticated;

create or replace function public.double_side(p_kind text, p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts; p public.properties; l public.leads; o text[] := '{}'; w int := 0; n int; k int; f text := ''; s text; t record;
begin
  if p_kind = 'person' then
    select * into c from public.crm_contacts where id = p_id;
    for t in select m.value, m.kind, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = 0 then o := o || 'No phone number'::text; end if; n := w;
    for t in select m.value, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind = 'email' order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = n then o := o || 'No email'::text; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.crm_property_links x join public.properties q on q.id = x.property_id where x.contact_id = p_id and x.is_current and x.role in ('owner', 'vendor') and btrim(q.address) <> '';
    if n > 0 then o := o || (case when n = 1 then 'Owns ' || btrim(s) else 'Owns ' || n || ' homes' end); w := w + n; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.property_people x join public.properties q on q.id = x.property_id where x.role <> 'former' and x.contact_id = p_id and not public.property_is_removed(x.property_id);
    if n > 0 then o := o || (case when n = 1 then 'On the file for ' || coalesce(nullif(btrim(s), ''), 'a home with no address yet') else 'On ' || n || ' property files' end); w := w + n * 2; end if;
    select count(*) into n from public.person_links x where x.contact_id = p_id and x.source = 'lawyer_link'; if n > 0 then o := o || ('Lawyer on ' || public.double_n(n, 'file', 'files')); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.contact_id = p_id or g.id in (select x.lead_id from public.lead_people x where x.contact_id = p_id);
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    if btrim(coalesce(c.notes, '')) <> '' then o := o || '1 note'::text; w := w + 1; end if;
    select count(*) into n from public.property_documents x where x.contact_id = p_id and x.archived_at is null; if n > 0 then o := o || public.double_n(n, 'photo or document', 'photos and documents'); w := w + n; end if;
    if exists (select 1 from public.report_signups x where x.contact_id = p_id) then o := o || 'Signed up on the sales report'::text; w := w + 1; end if;
    select count(*) into n from public.area_reports x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    if c.marketing_consent = 'opted_out' then o := o || 'No emails from you'::text; end if;
    if c.status = 'do_not_contact' then o := o || 'Do not contact'::text; elsif c.status = 'deceased' then o := o || 'Has died'::text; end if;
    f := public.person_formal(p_id); if f <> '' then o := o || (upper(left(f, 1)) || substr(f, 2)); w := w + 5; end if;
    return jsonb_build_object('id', p_id, 'name', public.person_shown(p_id), 'lines', to_jsonb(o), 'weight', w, 'formal', f);
  elsif p_kind = 'home' then
    select * into p from public.properties where id = p_id;
    if p.profile_only then o := o || 'From a goal, not a property file yet'::text; else w := w + 2; end if;
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_id and d.archived_at is null;
    o := o || (case when n = 0 then 'No photos' else public.double_n(n, 'photo', 'photos') end); if k > 0 then o := o || public.double_n(k, 'document', 'documents'); end if; w := w + n + k;
    select count(*) into n from public.property_people x where x.property_id = p_id and x.role <> 'former'; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.property_id = p_id;
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(*) into n from public.first_visits x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'First visit', 'First visits'); w := w + n * 3; end if;
    select count(*) into n from public.appraisal_views x where x.property_id = p_id and x.status <> 'sent' and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = x.id and r.state = 'removed'); if n > 0 then o := o || public.double_n(n, 'draft appraisal', 'draft appraisals'); w := w + n * 2; end if;
    select count(*) into n from public.agreements x where x.property_id = p_id and x.status = 'draft' and x.sent_at is null; if n > 0 then o := o || public.double_n(n, 'draft agreement', 'draft agreements'); w := w + n * 2; end if;
    if public.home_holds(p_id, 'buyers') then o := o || 'Buyer plan'::text; w := w + 2; end if;
    if public.campaign_package_there(p_id) then o := o || 'Marketing package'::text; w := w + 2; end if;   -- 098
    select count(*) into n from public.area_reports x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    f := public.home_block_short(p_id); if f <> '' then o := o || f; w := w + 20; end if;
    return jsonb_build_object('id', p_id, 'name', btrim(p.address), 'lines', to_jsonb(o), 'weight', w, 'formal', f, 'file', not p.profile_only);
  end if;
  select * into l from public.leads where id = p_id;
  o := o || ('Started ' || public.shelf_day(l.created_at));
  if btrim(l.came_from) <> '' then o := o || left(l.came_from, 80); end if;
  select x.title, x.due_at into t from public.crm_tasks x where x.lead_id = p_id and x.done_at is null;
  if found then o := o || ('Next step: ' || left(t.title, 80) || coalesce(', ' || public.shelf_day(t.due_at), '')); w := w + 2; else o := o || 'No next step'::text; end if;
  select count(*) into n from public.lead_people x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
  select count(distinct x.communication_id) into n from public.crm_communication_links x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
  select count(*) into n from public.crm_tasks x where x.lead_id = p_id and x.done_at is not null; if n > 0 then o := o || public.double_n(n, 'step done', 'steps done'); w := w + n; end if;
  select count(*) + case when btrim(l.notes) <> '' then 1 else 0 end into n from public.property_notes x where x.lead_id = p_id and x.removed_at is null; if n > 0 then o := o || public.double_n(n, 'note', 'notes'); w := w + n; end if;
  select count(*) into n from public.area_reports x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
  if exists (select 1 from public.crm_profiles x where x.lead_id = p_id and public.want_words(x) <> '') then o := o || 'What they want is filled in'::text; w := w + 2; end if;
  if l.lockedon_added_at is not null then o := o || 'Added to LockedOn'::text; w := w + 1; end if;
  return jsonb_build_object('id', p_id, 'name', public.person_shown(l.contact_id), 'goal', l.kind, 'place', coalesce(nullif(btrim((select q.address from public.properties q where q.id = l.property_id)), ''), btrim(l.place)), 'lines', to_jsonb(o), 'weight', w, 'formal', '');
end $$;
create or replace function public.double_plan(p_kind text, p_keep uuid, p_go uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m text[] := '{}'; s text[] := '{}'; e text[] := '{}'; no text := ''; x text; n int; k int; kn text; gc public.crm_contacts; kc public.crm_contacts; kp public.properties; gp public.properties; gl public.leads; kl public.leads; r record; formal boolean; came text[]; had text[];
begin
  if p_kind = 'person' then
    kn := public.person_shown(p_keep);
    if public.person_formal(p_go) <> '' then no := 'The other record ' || public.person_formal(p_go) || ', so that one must be kept'; end if;
    select * into gc from public.crm_contacts where id = p_go; select * into kc from public.crm_contacts where id = p_keep;
    if btrim(coalesce(gc.notes, '')) <> '' then m := m || 'the note'::text; end if;
    select count(*) filter (where q.kind in ('mobile', 'phone')), count(*) filter (where q.kind = 'email') into n, k from public.crm_contact_methods q where q.contact_id = p_go
       and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.value_norm = q.value_norm and (z.kind = q.kind or (z.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone'))));
    if n > 0 then m := m || public.double_n(n, 'number', 'numbers'); end if; if k > 0 then m := m || public.double_n(k, 'email', 'emails'); end if;
    select count(*) into n from public.leads g where g.contact_id = p_go or g.id in (select y.lead_id from public.lead_people y where y.contact_id = p_go); if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.contact_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.contact_id = p_go and y.lead_id is null and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.property_documents y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'photo or document', 'photos and documents'); end if;
    select count(distinct y.property_id) into n from public.crm_property_links y where y.contact_id = p_go and y.is_current; if n > 0 then m := m || public.double_n(n, 'home they are linked to', 'homes they are linked to'); end if;
    select count(*) into n from public.crm_relationships y where (y.from_contact_id = p_go and y.to_contact_id <> p_keep) or (y.to_contact_id = p_go and y.from_contact_id <> p_keep); if n > 0 then m := m || public.double_n(n, 'person around them', 'people around them'); end if;
    select count(*) into n from public.area_reports y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if exists (select 1 from public.report_signups y where y.contact_id = p_go) then m := m || 'the sales report sign-up'::text; end if;
    if public.person_join_words(p_go, p_keep) <> '' then s := s || ('Where the two differ, ' || kn || ' keeps what is there and the other goes in the notes: ' || public.person_join_words(p_go, p_keep) || '.'); end if;
    if gc.marketing_consent = 'opted_out' or kc.marketing_consent = 'opted_out' or (kc.marketing_consent = 'opted_in' and (gc.status = 'do_not_contact' or exists (select 1 from public.crm_contact_methods y where y.contact_id = p_go and y.kind = 'email' and y.opted_out_at is not null))) or (gc.status = 'do_not_contact' and kc.status = 'deceased') then s := s || 'One of them said no to emails from you, so that stays a no.'::text; end if;
    if 'deceased' in (gc.status, kc.status) then s := s || 'Stays marked as having died.'::text; elsif 'do_not_contact' in (gc.status, kc.status) then s := s || 'Stays marked do not contact.'::text; end if;
    for r in select split_part(q.address, ',', 1) ad from public.property_people y join public.property_people z on z.property_id = y.property_id and z.contact_id = p_keep and z.role <> 'former' join public.properties q on q.id = y.property_id where y.contact_id = p_go and y.role <> 'former' group by q.address order by q.address loop
      s := s || ('Both are on the file for ' || coalesce(nullif(btrim(r.ad), ''), 'a home with no address yet') || ', so it lists the same person twice until you take one off there.'); end loop;
    e := array(select distinct q.value_norm from public.crm_contact_methods q where q.contact_id in (p_go, p_keep) and q.kind = 'email' and coalesce(q.value_norm, '') <> '' and q.got is distinct from 'found' order by 1);   -- as qa_mine reads them
  elsif p_kind = 'home' then
    select * into gp from public.properties where id = p_go; select * into kp from public.properties where id = p_keep;
    x := public.home_block_short(p_go);
    if x <> '' then no := x || ' (the other one), so that one must be kept';
    elsif kp.profile_only and not gp.profile_only then no := 'The other one is a property file, so that one must be kept';
    elsif public.home_holds(p_go, 'agreement') and not public.home_holds(p_keep, 'agreement') then no := 'The other one has a draft agreement, so that one must be kept';   -- these three write onto their own file as they are saved
    elsif public.home_holds(p_go, 'visit') and not public.home_holds(p_keep, 'visit') then no := 'The other one has a First visit or rooms, so that one must be kept';
    elsif public.home_holds(p_go, 'check') and not public.home_holds(p_keep, 'check') then no := 'The other one has a disclosures check, so that one must be kept';
    elsif public.home_holds(p_go, 'buyers') and not public.home_holds(p_keep, 'buyers') then no := 'The other one has a buyer plan, so that one must be kept'; end if;
    formal := public.property_remove_block(p_keep) <> '';
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_go;
    if n > 0 then m := m || public.double_n(n, 'photo', 'photos'); end if; if k > 0 then m := m || public.double_n(k, 'document', 'documents'); end if;
    select count(*) into n from public.leads g where g.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(*) into n from public.property_people y where y.property_id = p_go and y.role <> 'former' and not public.home_person_there(p_keep, y.id);
    if n > 0 then m := m || public.double_n(n, 'person', 'people'); if formal then s := s || 'People come across as a contact, not an owner, because this file has something signed or sent.'::text; end if; end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' is already on the one you keep, so is not added again.' else ' are already on the one you keep, so are not added again.' end); end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id) and not public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' was taken off the one you keep, so is not added again.' else ' were taken off the one you keep, so are not added again.' end); end if;
    for r in select coalesce(nullif(btrim(g.legal_name), ''), nullif(btrim(g.pref_name), ''), 'Someone on both') nm, case when btrim(coalesce(g.email, '')) <> '' and not bool_or(btrim(coalesce(z.email, '')) <> '') then btrim(g.email) end em,
               case when btrim(coalesce(g.phone, '')) <> '' and not bool_or(btrim(coalesce(z.phone, '')) <> '') then btrim(g.phone) end ph
               from public.property_people g join public.property_people z on z.property_id = p_keep and z.role <> 'former' and ((g.contact_id is not null and z.contact_id = g.contact_id) or (btrim(g.email) <> '' and lower(btrim(z.email)) = lower(btrim(g.email)))
                 or (btrim(g.legal_name) <> '' and public.norm_name(z.legal_name) = public.norm_name(g.legal_name) and (btrim(g.email) = '' or btrim(z.email) = '')))
              where g.property_id = p_go and g.role <> 'former' group by g.id, g.legal_name, g.pref_name, g.email, g.phone, g.position order by g.position, g.id loop
      if r.em is not null or r.ph is not null then s := s || ('For ' || r.nm || ', the one you keep has no ' || concat_ws(' or ', case when r.em is not null then 'email' end, case when r.ph is not null then 'phone number' end) || '. The other one has ' || concat_ws(' and ', r.em, r.ph) || ': add it yourself if you want it there.'); end if;
    end loop;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.property_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.property_id = p_go and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then m := m || public.double_n(n, 'answer you filled in', 'answers you filled in'); end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then s := s || (case when n = 1 then 'One answer is on both. The other one''s stays' else n || ' answers are on both. The other one''s stay' end || ' on the file in Removed.'); end if;
    select count(*) into n from public.appraisal_views y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'draft appraisal', 'draft appraisals'); end if;
    select count(*) into n from public.area_reports y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if no = '' and public.home_holds(p_go, 'buyers') then s := s || 'Both have a buyer plan. The other one''s stays on the file in Removed.'::text; end if;
    if no = '' and public.campaign_package_there(p_go) then s := s || (case when public.campaign_package_there(p_keep) then 'Both have a marketing package. The other one''s stays on the file in Removed.'
      else 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.' end); end if;   -- 098
    if no = '' and public.home_holds(p_go, 'visit') then s := s || 'Both have a First visit or rooms. The other one''s stay on the file in Removed.'::text; end if;
    if no = '' and exists (select 1 from public.agreements y where y.property_id = p_go) then s := s || 'Both have an agreement started. The other one''s draft stays on the file in Removed.'::text; end if;
    if exists (select 1 from public.prelistings y where y.property_id = p_go) then
      if public.home_holds(p_keep, 'appointment') then s := s || 'Both have an appointment. The other one''s stays on the file in Removed.'::text;
      elsif public.home_appointment_off(p_keep, p_go) <> '' then s := s || ('The other one''s appointment is with ' || public.home_appointment_off(p_keep, p_go) || ', who was taken off the one you keep, so it stays on the file in Removed.');
      else m := m || 'the appointment'::text; came := array(select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_go and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity')); end if; end if;
    had := array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_keep and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' union select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_keep and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity'));
    came := coalesce(came, '{}') || array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_go and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' and not public.home_person_there(p_keep, y.id));
    if not came <@ had then e := array(select distinct x1 from unnest(had || came) x1 order by 1); end if;
    if no = '' and public.home_holds(p_go, 'check') then s := s || 'Both have a disclosures check. The other one''s stays on the file in Removed.'::text; end if;
    select count(*) into n from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_go;
    if n > 0 then s := s || ('Each has its own timeline. The other one''s, with ' || public.double_n(n, 'step', 'steps') || ', stays on the file in Removed.'); end if;
    if exists (select 1 from public.property_fact_values y where y.property_id = p_go) or exists (select 1 from public.council_lookups y where y.property_id = p_go) or gp.found <> '{}'::jsonb
       or gp.description <> '{}'::jsonb or gp.disclosures <> '{}'::jsonb or btrim(coalesce(gp.title_ref, '')) <> '' then
      s := s || 'The facts about the home (rooms, title, council details) stay as they are on the one you keep. The other one''s stay on the file in Removed.'::text; end if;
    if public.sales_prop_key(gp.address) is not null and public.sales_prop_key(kp.address) is null and exists (select 1 from public.property_notes y where y.prop_key = public.sales_prop_key(gp.address) and y.removed_at is null) then
      s := s || 'The one you keep has no suburb. Its notes are kept under the full address, so add the suburb to see them there.'::text; end if;
  else
    select * into gl from public.leads where id = p_go; select * into kl from public.leads where id = p_keep;
    if btrim(gl.notes) <> '' or btrim(gl.said) <> '' then m := m || 'the notes'::text; end if;
    select count(*) into n from public.property_notes y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'note about the home', 'notes about the home'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.lead_id = p_go and y.done_at is not null; if n > 0 then m := m || public.double_n(n, 'step done', 'steps done'); end if;
    if exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null) then
      if exists (select 1 from public.crm_tasks y where y.lead_id = p_keep and y.done_at is null) then s := s || 'Both have a next step. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'the next step'::text; end if; end if;
    select count(*) into n from public.lead_people y where y.lead_id = p_go and not exists (select 1 from public.lead_people z where z.lead_id = p_keep and z.contact_id = y.contact_id); if n > 0 then m := m || public.double_n(n, 'more person', 'more people'); end if;
    if exists (select 1 from public.crm_profiles y where y.lead_id = p_go and public.want_words(y) <> '') then
      if exists (select 1 from public.crm_profiles y where y.lead_id = p_keep) then s := s || 'Both say what they want. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'what they want'::text; end if; end if;
    select count(*) into n from public.area_reports y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if gl.lockedon_added_at is not null then s := s || 'Nothing on LockedOn changes.'::text; end if;
  end if;
  if no = '' then
    x := public.double_strangers(p_kind, p_go);
    if x <> '' then no := 'The other one is also used by something newer that joining doesn''t know about yet (' || x || '), so it can''t be joined into this one'; end if;
  end if;
  return jsonb_build_object('ok', no = '', 'why', no, 'moves', to_jsonb(m), 'stays', to_jsonb(s), 'emails', to_jsonb(e));
end $$;
revoke all on function public.double_side(text, uuid), public.double_plan(text, uuid, uuid) from public, anon, authenticated;

create or replace function public.property_goes_with(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare o jsonb := '[]'::jsonb; ids text := ''; n int; s text; nms jsonb; k int; g int; p public.properties;
begin
  select count(*), string_agg(f.id::text, ',' order by f.id) into n, s from public.first_visits f where f.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'visits', 'n', n, 'text', n || case when n = 1 then ' First visit' else ' First visits' end); end if; ids := ids || '|v' || coalesce(s, '');
  select count(*), string_agg(r.id::text, ',' order by r.id) into n, s from public.property_rooms r where r.property_id = p_id and r.archived_at is null and r.first_visit_id is null;
  if n > 0 then o := o || jsonb_build_object('key', 'rooms', 'n', n, 'text', n || case when n = 1 then ' room' else ' rooms' end); end if; ids := ids || '|r' || coalesce(s, '');
  select count(*), string_agg(v.id::text, ',' order by v.id) into n, s from public.appraisal_views v where v.property_id = p_id and v.status <> 'sent'
     and not exists (select 1 from public.record_shelf x where x.kind = 'appraisal' and x.record_id = v.id and x.state = 'removed');
  if n > 0 then o := o || jsonb_build_object('key', 'appraisals', 'n', n, 'text', n || case when n = 1 then ' draft appraisal' else ' draft appraisals' end); end if; ids := ids || '|a' || coalesce(s, '');
  select count(*), string_agg(a.id::text, ',' order by a.id) into n, s from public.agreements a where a.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'agreements', 'n', n, 'text', n || case when n = 1 then ' draft agreement' else ' draft agreements' end); end if; ids := ids || '|g' || coalesce(s, '');
  select count(*), string_agg(l.id::text, ',' order by l.id) into n, s from public.prelistings l where l.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'appointments', 'n', n, 'text', n || case when n = 1 then ' appointment' else ' appointments' end); end if; ids := ids || '|p' || coalesce(s, '');
  select count(*), string_agg(i.id::text, ',' order by i.id) into n, s from public.property_inspections i where i.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'checks', 'n', n, 'text', n || case when n = 1 then ' disclosures check' else ' disclosures checks' end); end if; ids := ids || '|i' || coalesce(s, '');
  select count(*) filter (where public.buyer_plan_there(p_id)), max(b.version::text) || coalesce((select string_agg(q.id::text || coalesce(q.removed_at::text, ''), ',' order by q.id) from public.buyer_profiles q where q.property_id = p_id), '') into n, s from public.buyer_plans b where b.property_id = p_id;   -- 085
  if n > 0 then o := o || jsonb_build_object('key', 'buyers', 'n', 1, 'text', '1 buyer plan'); end if; ids := ids || '|b' || coalesce(s, '');
  select count(*), string_agg(t.id::text, ',' order by t.id) into n, s from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'steps', 'n', n, 'text', n || case when n = 1 then ' timeline step' else ' timeline steps' end); end if; ids := ids || '|t' || coalesce(s, '');
  select count(*), string_agg(md5(tl.campaign_package::text), ',' order by tl.id) into n, s from public.property_timelines tl where tl.property_id = p_id and tl.campaign_package is not null;
  if n > 0 then o := o || jsonb_build_object('key', 'package', 'n', 1, 'text', '1 marketing package'); end if; ids := ids || '|m' || coalesce(s, '');
  select count(*) filter (where d.archived_at is null), string_agg(d.id::text || coalesce(d.archived_at::text, ''), ',' order by d.id),
         coalesce(jsonb_agg(left(coalesce(nullif(btrim(d.title), ''), nullif(btrim(d.kind), ''), d.name), 120) order by d.created_at, d.id) filter (where d.archived_at is null), '[]'::jsonb)
    into n, s, nms from public.property_documents d where d.property_id = p_id and d.kind is distinct from 'Photo';
  if n > 0 then o := o || jsonb_build_object('key', 'documents', 'n', n, 'text', n || case when n = 1 then ' document you filed' else ' documents you filed' end, 'short', n || case when n = 1 then ' document' else ' documents' end, 'names', nms); end if;
  ids := ids || '|d' || coalesce(s, '');
  select count(*) filter (where d.archived_at is null), string_agg(d.id::text || coalesce(d.archived_at::text, ''), ',' order by d.id)
    into n, s from public.property_documents d where d.property_id = p_id and d.kind = 'Photo';
  if n > 0 then o := o || jsonb_build_object('key', 'photos', 'n', n, 'text', n || case when n = 1 then ' photo' else ' photos' end); end if; ids := ids || '|f' || coalesce(s, '');
  select count(*), string_agg(md5(concat_ws('~', y.id, y.role, y.legal_name, y.pref_name, y.email, y.phone)), ',' order by y.id),
         coalesce(jsonb_agg(left(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), 'No name') || case when btrim(y.email) <> '' then ' (' || btrim(y.email) || ')' else '' end, 160) order by y.position, y.id), '[]'::jsonb)
    into n, s, nms from public.property_people y where y.property_id = p_id and y.role <> 'former';
  if n > 0 then o := o || jsonb_build_object('key', 'people', 'n', n, 'text', n || case when n = 1 then ' person named on it' else ' people named on it' end, 'short', n || case when n = 1 then ' person' else ' people' end, 'names', nms); end if;
  ids := ids || '|n' || coalesce(s, '');
  select count(*), string_agg(y.id::text, ',' order by y.id) into n, s from public.qa_answers y where y.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'answers', 'n', n, 'text', n || case when n = 1 then ' answer you filled in' else ' answers you filled in' end, 'short', n || case when n = 1 then ' answer' else ' answers' end); end if;
  ids := ids || '|q' || coalesce(s, '');
  select * into p from public.properties where id = p_id;
  select count(*), string_agg(y.id::text, ',' order by y.id) into n, s from public.property_fact_values y where y.property_id = p_id;
  if n > 0 or p.description <> '{}'::jsonb or p.found <> '{}'::jsonb or p.disclosures <> '{}'::jsonb or p.ownership <> '{}'::jsonb or btrim(concat_ws('', p.title_ref, p.legal_description, p.owners_on_title)) <> '' then
    o := o || jsonb_build_object('key', 'facts', 'n', 1, 'text', 'What is recorded about the home', 'short', 'facts about the home'); end if;
  ids := ids || '|h' || md5(concat_ws('~', s, p.description, p.found, p.disclosures, p.ownership, p.title_ref, p.legal_description, p.owners_on_title)) || '|l' || coalesce((select string_agg(l.id::text || l.status, ',' order by l.id) from public.leads l where l.property_id = p_id), '');
  select count(distinct x.communication_id) into k from public.crm_communication_links x where x.property_id = p_id or x.lead_id in (select l.id from public.leads l where l.property_id = p_id);
  select count(*) into g from public.leads l where l.property_id = p_id and l.status = 'open';
  select count(*) into n from public.area_reports r where r.property_id = p_id and r.status in ('ready', 'sent');   -- 086: made already, with a link that opens
  return jsonb_build_object('goes', o, 'touches', k, 'goals', g, 'reports', n, 'seen', md5(ids));
end $$;
revoke all on function public.property_goes_with(uuid) from public, anon, authenticated;

create function public.campaign_seller_view(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select public.timeline_seller_view(t) || jsonb_build_object('shared', t.campaign_shared_at is not null,
    'calendar', (select k.key from public.campaign_calendars k where k.timeline_id = t.id and t.campaign_shared_at is not null),
    'shots', case when public.campaign_buyers_before(t) then '[]'::jsonb else coalesce((select b.shots from public.buyer_plans b where b.property_id = t.property_id), '[]'::jsonb) end,
    'package', case when t.campaign_package is not null then jsonb_build_object('pkg', t.campaign_package->'pkg',
      'items', (select coalesce(jsonb_object_agg(case when i.key ~ '^tm_' then 'tm' else i.key end, i.value), '{}'::jsonb) from jsonb_each(t.campaign_package->'items') i),
      'extras', (select coalesce(jsonb_agg(jsonb_build_object('name', e.v->'name') order by e.i), '[]'::jsonb) from jsonb_array_elements(coalesce(t.campaign_package->'extras', '[]'::jsonb)) with ordinality e(v, i)
        where e.v->>'name' <> '' and not public.campaign_extra_priced(e.v->>'name'))) end) $$;
create function public.agent_campaign_show(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines; bf boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then return null; end if;
  bf := public.campaign_buyers_before(t);
  return public.campaign_seller_view(t) || jsonb_build_object('tim', jsonb_build_object('buyers_before', bf, 'buyers_ok', t.campaign_buyers_ok_at is not null,
    'shots_held', case when bf then (select jsonb_array_length(b.shots) from public.buyer_plans b where b.property_id = t.property_id) else 0 end,
    'extras_held', public.campaign_extras_held(t.campaign_package),
    'link_off_at', (select k.off_at from public.campaign_calendars k where k.timeline_id = t.id)));
end $$;
create function public.vendor_campaign_read(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if auth.uid() is null or p_property is null or not public.timeline_party(p_property) then raise exception 'Not found'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null and campaign_shared_at is not null;
  if not found then raise exception 'Not found'; end if;
  return public.campaign_seller_view(t);
end $$;
create or replace function public.vendor_timelines_mine() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address, 'campaign', t.campaign_shared_at is not null) order by p.address), '[]'::jsonb)
  from public.properties p join public.property_timelines t on t.property_id = p.id and t.closed_at is null
  where auth.uid() is not null and public.timeline_party(p.id) $$;

revoke all on function public.agent_timeline_template_part(text, text), public.agent_campaign_part(uuid, text, text), public.agent_campaign_part_undo(uuid, uuid), public.agent_campaign_package(uuid, jsonb, jsonb), public.agent_campaign_share(uuid, boolean),
  public.agent_campaign_calendar_new(uuid), public.agent_campaign_calendar_told(uuid), public.agent_campaign_buyers_ok(uuid, boolean),
  public.agent_campaign_show(uuid), public.vendor_campaign_read(uuid) from public, anon;
grant execute on function public.agent_timeline_template_part(text, text), public.agent_campaign_part(uuid, text, text), public.agent_campaign_part_undo(uuid, uuid), public.agent_campaign_package(uuid, jsonb, jsonb), public.agent_campaign_share(uuid, boolean),
  public.agent_campaign_calendar_new(uuid), public.agent_campaign_calendar_told(uuid), public.agent_campaign_buyers_ok(uuid, boolean),
  public.agent_campaign_show(uuid), public.vendor_campaign_read(uuid) to authenticated;
revoke all on function public.campaign_seller_view(public.property_timelines), public.campaign_buyers_before(public.property_timelines), public.campaign_extra_priced(text), public.campaign_extras_held(jsonb), public.campaign_person_off(), public.campaign_same_or_slip(text, text), public.campaign_same_owner(text, text),
  public.timeline_segment_steps(public.property_timelines, public.timeline_templates, text, text, boolean), public.timeline_round_open(public.property_timelines, public.timeline_templates),
  public.timeline_on_market(uuid, int), public.timeline_round_moved(), public.timeline_round_dates(), public.timeline_round_day(), public.appraisal_changes_claim(uuid, text), public.campaign_calendar_read(text) from public, anon, authenticated;
grant execute on function public.appraisal_changes_claim(uuid, text), public.campaign_calendar_read(text) to service_role;$mig$;

  -- 1. nothing that was there changed
  if coalesce(((select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (replaced || added)) = fns_before), false) then out := out || 'every other function as it was; '; else bad := bad + 1; out := out || 'EVERY OTHER FUNCTION AS IT WAS IS WRONG; '; end if;
  if coalesce(((select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname not in ('campaign_person_off', 'timeline_round_moved', 'timeline_round_dates', 'timeline_round_day')) = trg_before), false) then out := out || 'every trigger as it was, and none of its own left behind but the one on people taken off and the three that keep the time rounds; '; else bad := bad + 1; out := out || 'EVERY TRIGGER AS IT WAS, AND NONE OF ITS OWN LEFT BEHIND BUT THE ONE ON PEOPLE TAKEN OFF AND THE THREE THAT KEEP THE TIME ROUNDS IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before), false) then out := out || 'every policy as it was; '; else bad := bad + 1; out := out || 'EVERY POLICY AS IT WAS IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q) = ags_before), false) then out := out || 'no agreement changed; '; else bad := bad + 1; out := out || 'NO AGREEMENT CHANGED IS WRONG; '; end if;
  if coalesce(((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before), false) then out := out || 'no signature changed; '; else bad := bad + 1; out := out || 'NO SIGNATURE CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'first_at')::text, '|' order by q.id), '')) from public.qa_answers q) = qa_before and not exists (select 1 from public.qa_answers where first_at is not null)), false) then out := out || 'no answer changed, and none reads as just given; '; else bad := bad + 1; out := out || 'NO ANSWER CHANGED, AND NONE READS AS JUST GIVEN IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q) = snap_before), false) then out := out || 'no sealed copy changed; '; else bad := bad + 1; out := out || 'NO SEALED COPY CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q where q.status = 'sent') = sent_before), false) then out := out || 'no sent appraisal changed; '; else bad := bad + 1; out := out || 'NO SENT APPRAISAL CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at')::text, '|' order by q.id), '')) from public.appraisal_views q where q.status is distinct from 'sent' and position(old_btn in q.setup::text || q.sections::text) = 0 and q.id <> a1 and position('Let''s plan your campaign' in q.setup::text || q.sections::text) = 0) = oth_before), false) then out := out || 'no other appraisal changed; '; else bad := bad + 1; out := out || 'NO OTHER APPRAISAL CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg((to_jsonb(q) - 'part')::text, '|' order by q.key), '')) from public.timeline_templates q where q.updated_by <> 'your campaign') = tpl_before), false) then out := out || 'no template he had changed, but for its part; '; else bad := bad + 1; out := out || 'NO TEMPLATE HE HAD CHANGED, BUT FOR ITS PART IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q) = ev_before), false) then out := out || 'no event changed; '; else bad := bad + 1; out := out || 'NO EVENT CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(regexp_replace(public.timeline_state(q.id)::text, ', "time_round": 2', '', 'g'), '|' order by q.id), '')) from public.property_timelines q) = st_before), false) then out := out || 'every timeline''s state reads as it did, but for a home that had moved back; '; else bad := bad + 1; out := out || 'EVERY TIMELINE''S STATE READS AS IT DID, BUT FOR A HOME THAT HAD MOVED BACK IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.timeline_stages where ran_to is not null) and not exists (select 1 from public.timeline_stages s join public.property_timelines q on q.id = s.timeline_id where s.time_round is not null and (q.closed_at is not null or coalesce(q.removed_batch ? 'fell', false)
    or not exists (select 1 from public.property_events e where e.property_id = q.property_id and e.kind = 'timeline_stage' and e.detail->>'direction' = 'back')))), false) then out := out || 'and only a home that had moved back is on its second time round; '; else bad := bad + 1; out := out || 'AND ONLY A HOME THAT HAD MOVED BACK IS ON ITS SECOND TIME ROUND IS WRONG; '; end if;
  if coalesce(((select string_agg(stage || ':' || coalesce(time_round, 1), ',' order by stage) from public.timeline_stages where timeline_id = tw) = '1:1,2:1,3:1,4:2,5:2,6:2,7:1,8:1,9:1' and (select string_agg(coalesce(time_round, 1) || case when done_at is null then ' to do' else ' ticked' end, ', ' order by created_at) from public.timeline_steps where timeline_id = tw) = '1 ticked, 2 to do'
    and not exists (select 1 from public.timeline_stages where timeline_id = tm and time_round is not null)), false) then out := out || 'a home withdrawn before this: its steps from then belong to the campaign before, and a stage tapped and put back the same day doesn''t count; '; else bad := bad + 1; out := out || 'A HOME WITHDRAWN BEFORE THIS: ITS STEPS FROM THEN BELONG TO THE CAMPAIGN BEFORE, AND A STAGE TAPPED AND PUT BACK THE SAME DAY DOESN''T COUNT IS WRONG; '; end if;
  -- the template off and on: how many of each of its steps, in its order. One the first time round had, and has again: 2
  for c in select * from rb_old loop
    begin
      perform public.agent_timeline_segment(c.id, c.k, false); perform public.agent_timeline_segment(c.id, c.k, true); perform public.agent_timeline_segment(c.id, c.k, false); perform public.agent_timeline_segment(c.id, c.k, true);
      select 'ticked ' || string_agg(z.ct::text, ' ' order by z.position) into x from (select position, count(*) ct from public.timeline_steps where timeline_id = c.id group by position) z; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then x := sqlerrm; end if; end;
    if x = c.want then out := out || 'before 098, ' || c.what || ': ' || x || '; '; else bad := bad + 1; out := out || upper('before 098, ' || c.what) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  if coalesce(((select count(*) from public.property_timelines where campaign_shared_at is not null or campaign_package is not null) = 0), false) then out := out || 'nothing shared and no package made for any home; '; else bad := bad + 1; out := out || 'NOTHING SHARED AND NO PACKAGE MADE FOR ANY HOME IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.appraisal_views v join rb_when w using (id) where v.updated_at is distinct from w.updated_at) and not exists (select 1 from public.appraisal_templates v join rb_when_t w using (id) where v.updated_at is distinct from w.updated_at) and (select updated_at < now() - interval '2 days' from public.appraisal_views where id = a1) and (select updated_at < now() - interval '2 days' and setup->'closer'->>'button' = 'Let''s plan your campaign' from public.appraisal_templates where name = 'Rb template')), false) then out := out || 'when he last changed each appraisal and template stays; '; else bad := bad + 1; out := out || 'WHEN HE LAST CHANGED EACH APPRAISAL AND TEMPLATE STAYS IS WRONG; '; end if;
  if coalesce(((select count(*) from public.timeline_templates where updated_by = 'your campaign') = 11), false) then out := out || 'eleven templates added; '; else bad := bad + 1; out := out || 'ELEVEN TEMPLATES ADDED IS WRONG; '; end if;
  begin perform public.timeline_template_check('segment', to_jsonb(g)) from public.timeline_templates g where g.updated_by = 'your campaign'; exception when others then bad := bad + 1; out := out || 'A NEW TEMPLATE IS NOT RIGHT; '; end;

  -- 2. the button: the standard words take the new ones, his own stay, and a new copy is sealed with look 14
  if coalesce(((select setup->'closer'->>'button' = 'Let''s plan your campaign' and sections->1->>'button' = 'Let''s plan your campaign' and sections->1->>'heading' = 'Rb heading' from public.appraisal_views where id = a1)), false) then out := out || 'an unsent appraisal takes the new button; '; else bad := bad + 1; out := out || 'AN UNSENT APPRAISAL TAKES THE NEW BUTTON IS WRONG; '; end if;
  if coalesce(((select setup->'closer'->>'button' = 'Rb my own words' from public.appraisal_views where id = a2)), false) then out := out || 'his own button stays; '; else bad := bad + 1; out := out || 'HIS OWN BUTTON STAYS IS WRONG; '; end if;
  j := public.appraisal_snapshot_build(a2, null);
  if coalesce(((build_before->'content'->>'look') = '13' and (j->'content'->>'look') = '14' and jsonb_set(j, '{content,look}', '13') = build_before), false) then out := out || 'only the look number changes on a copy with his own button; '; else bad := bad + 1; out := out || 'ONLY THE LOOK NUMBER CHANGES ON A COPY WITH HIS OWN BUTTON IS WRONG; '; end if;
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'closer', 'button', '  You''re my preferred agent,  let''s talk ')) where id = a1;
  if coalesce(((select x1->>'button' from jsonb_array_elements(public.appraisal_snapshot_build(a1, null)->'content'->'sections') x1 where x1->>'type' = 'closer') = 'Let''s plan your campaign'), false) then out := out || 'the old standard button is sealed as the new one; '; else bad := bad + 1; out := out || 'THE OLD STANDARD BUTTON IS SEALED AS THE NEW ONE IS WRONG; '; end if;
  if coalesce((position('pri_' in public.appraisal_snapshot_build(a1, null)::text) = 0), false) then out := out || 'no question goes into a sealed copy; '; else bad := bad + 1; out := out || 'NO QUESTION GOES INTO A SEALED COPY IS WRONG; '; end if;

  -- 3. comments, and answering
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  j := public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb downsizing","comment":"Rb  by winter "}');
  j := public.vendor_priorities_read(sn);
  if coalesce((j->'answers'->'pri_prompt'->>'comment' = 'Rb  by winter' and j->'answers'->'pri_prompt'->>'text' = 'Rb downsizing'), false) then out := out || 'a comment is kept with its answer; '; else bad := bad + 1; out := out || 'A COMMENT IS KEPT WITH ITS ANSWER IS WRONG; '; end if;
  if coalesce((not ((j->'set')::text like '%"counts"%') and j->'places'->>'pri_prompt' = 'heard' and j->'places'->>'pri_price' = 'price' and j->'places'->>'pri_date' = 'campaign' and j->'places'->>'pri_met_all' = 'close' and j->'places'->>'pri_deciders' = 'heard' and j->'places'->>'pri_most_or_sooner' = 'price' and j->'places'->>'pri_other_props' = 'close'), false) then out := out || 'each box''s place, and never the triangle; '; else bad := bad + 1; out := out || 'EACH BOX''S PLACE, AND NEVER THE TRIANGLE IS WRONG; '; end if;
  j := public.vendor_priorities_save(sn, 'pri_ready', '{"comment":"Rb only a comment"}');
  if coalesce(((public.vendor_priorities_read(sn)->'answers'->'pri_ready'->>'comment') = 'Rb only a comment'), false) then out := out || 'a comment on its own is kept; '; else bad := bad + 1; out := out || 'A COMMENT ON ITS OWN IS KEPT IS WRONG; '; end if;
  begin perform public.vendor_priorities_save(sn, 'pri_ready', jsonb_build_object('comment', repeat('x', 501))); bad := bad + 1; out := out || 'A COMMENT OVER 500 LETTERS WAS ALLOWED; '; exception when others then out := out || 'a comment over 500 letters: refused; '; end;
  begin perform public.vendor_priorities_save(sn, 'pri_ready', '{"comment":"  "}'); bad := bad + 1; out := out || 'AN EMPTY ANSWER WAS ALLOWED; '; exception when others then out := out || 'an empty answer: refused; '; end;
  execute 'reset role';
  if coalesce(((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 0), false) then out := out || 'a first answer is not a change; '; else bad := bad + 1; out := out || 'A FIRST ANSWER IS NOT A CHANGE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb downsizing, a bit more","comment":"Rb by winter"}');
  execute 'reset role';
  if coalesce(((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 0), false) then out := out || 'finishing a first answer within ten minutes is not a change; '; else bad := bad + 1; out := out || 'FINISHING A FIRST ANSWER WITHIN TEN MINUTES IS NOT A CHANGE IS WRONG; '; end if;
  -- first given eleven minutes ago, and still being written: the ten minutes are counted from the first save, not the last
  update public.qa_answers set first_at = now() - interval '11 minutes' where source = 'appraisal_priorities' and question_key = 'pri_ready' and source_ref in (select id from public.appraisal_priorities where chain_id = ch);
  begin
    perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
    perform public.vendor_priorities_save(sn, 'pri_ready', '{"comment":"Rb only a comment, longer"}');
    execute 'reset role';
    if (select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 1 then raise exception 'as expected'; end if;
    raise exception 'no note';
  exception when others then n := case when sqlerrm = 'as expected' then 1 else 0 end; end;
  if coalesce((n = 1), false) then out := out || 'eleven minutes after the first answer is a change, however lately it was last saved; '; else bad := bad + 1; out := out || 'ELEVEN MINUTES AFTER THE FIRST ANSWER IS A CHANGE, HOWEVER LATELY IT WAS LAST SAVED IS WRONG; '; end if;
  -- an hour later
  update public.qa_answers set answered_at = now() - interval '1 hour', first_at = now() - interval '1 hour' where source = 'appraisal_priorities' and source_ref in (select id from public.appraisal_priorities where chain_id = ch);
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb downsizing, a bit more","comment":"Rb by winter"}');
  execute 'reset role';
  if coalesce(((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 0), false) then out := out || 'saving the same words again is not a change; '; else bad := bad + 1; out := out || 'SAVING THE SAME WORDS AGAIN IS NOT A CHANGE IS WRONG; '; end if;
  if coalesce(((select answered_at < now() - interval '50 minutes' from public.qa_answers where question_key = 'pri_prompt' and source = 'appraisal_priorities' and source_ref in (select id from public.appraisal_priorities where chain_id = ch))), false) then out := out || 'and leaves the answer as it was; '; else bad := bad + 1; out := out || 'AND LEAVES THE ANSWER AS IT WAS IS WRONG; '; end if;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb a new job"}');
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb a new job up north"}');
  perform public.vendor_priorities_save(sn, 'pri_ready', '{"choice":"Yes"}');
  execute 'reset role';
  select count(*), string_agg(detail::text, '') into n, x from public.appraisal_events where kind = 'answer_changed' and chain_id = ch;
  if coalesce((n = 2 and x not like '%new job%' and x not like '%"Yes"%' and x like '%prompting%'), false) then out := out || 'two changed questions, two notes, and never the answer; '; else bad := bad + 1; out := out || 'TWO CHANGED QUESTIONS, TWO NOTES, AND NEVER THE ANSWER IS WRONG; '; end if;
  if coalesce((not exists (select 1 from jsonb_array_elements(public.appraisal_doc_opens_due()) d where d->>'snapshot_id' = sn::text)), false) then out := out || 'not due in the first ten minutes; '; else bad := bad + 1; out := out || 'NOT DUE IN THE FIRST TEN MINUTES IS WRONG; '; end if;
  if coalesce((public.appraisal_changes_claim(sn, 'rb-ann@example.com') is null), false) then out := out || 'and can''t be taken yet; '; else bad := bad + 1; out := out || 'AND CAN''T BE TAKEN YET IS WRONG; '; end if;
  -- ten minutes on (the notes themselves never change, so older ones are written for this)
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, at, detail) values (sn, ch, pa, 'answer_changed', 'rb-ann@example.com', now() - interval '11 minutes', '{"key":"pri_date","question":"Rb when"}');
  if coalesce(((select count(*) from jsonb_array_elements(public.appraisal_doc_opens_due()) d where d->>'snapshot_id' = sn::text) = 1), false) then out := out || 'due ten minutes after the first, one line for the person; '; else bad := bad + 1; out := out || 'DUE TEN MINUTES AFTER THE FIRST, ONE LINE FOR THE PERSON IS WRONG; '; end if;
  j := public.appraisal_changes_claim(sn, 'RB-Ann@example.com');
  if coalesce((jsonb_array_length(j->'questions') = 3 and j->>'who' = 'Rb Ann' and j->>'property_id' = pa::text and j::text not like '%new job%'), false) then out := out || 'one email for all of them: the questions and who, never an answer; '; else bad := bad + 1; out := out || 'ONE EMAIL FOR ALL OF THEM: THE QUESTIONS AND WHO, NEVER AN ANSWER IS WRONG; '; end if;
  if coalesce((public.appraisal_changes_claim(sn, 'rb-ann@example.com') is null and not exists (select 1 from jsonb_array_elements(public.appraisal_doc_opens_due()) d where d->>'snapshot_id' = sn::text)), false) then out := out || 'taken once; '; else bad := bad + 1; out := out || 'TAKEN ONCE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_ready', '{"choice":"Not sure yet"}');
  execute 'reset role';
  if coalesce(((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and notified_at is null) = 1), false) then out := out || 'a change after the email is a new one, even straight away; '; else bad := bad + 1; out := out || 'A CHANGE AFTER THE EMAIL IS A NEW ONE, EVEN STRAIGHT AWAY IS WRONG; '; end if;
  begin delete from public.appraisal_events where chain_id = ch; bad := bad + 1; out := out || 'DELETING A NOTE WAS ALLOWED; '; exception when others then out := out || 'deleting a note: refused; '; end;
  select id into n from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and notified_at is null limit 1;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  if coalesce((not public.appraisal_event_mine(n)), false) then out := out || 'a changed answer isn''t hers to report: the ten-minute email carries it; '; else bad := bad + 1; out := out || 'A CHANGED ANSWER ISN''T HERS TO REPORT: THE TEN-MINUTE EMAIL CARRIES IT IS WRONG; '; end if;
  execute 'reset role';

  -- 4. answered together: the seller sees it, and changing it leaves the shared one alone
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_priorities_in_person_save(a3, 'together', 'pri_price', '{"ticked":true,"comment":"Rb if it''s fair"}');
  perform public.agent_priorities_in_person_save(a3, 'together', 'pri_other_props', '{"choice":"No"}');
  execute 'reset role';
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  j := public.vendor_priorities_read(sn);
  if coalesce((j->'shared'->'pri_price'->>'comment' = 'Rb if it''s fair' and j->'answers' = '{}'::jsonb and position('new job' in j::text) = 0), false) then out := out || 'an owner sees what they answered together, and never the other owner''s own; '; else bad := bad + 1; out := out || 'AN OWNER SEES WHAT THEY ANSWERED TOGETHER, AND NEVER THE OTHER OWNER''S OWN IS WRONG; '; end if;
  perform public.vendor_priorities_save(sn, 'pri_price', '{"ticked":true,"comment":"Rb if it''s fair"}');
  execute 'reset role';
  if coalesce(((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and actor = 'rb-bea@example.com') = 0), false) then out := out || 'agreeing with the shared answer is not a change; '; else bad := bad + 1; out := out || 'AGREEING WITH THE SHARED ANSWER IS NOT A CHANGE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_other_props', '{"choice":"Yes"}');
  j := public.vendor_priorities_read(sn);
  if coalesce((j->'answers'->'pri_other_props'->>'choice' = 'Yes' and not (j->'shared' ? 'pri_other_props')), false) then out := out || 'their own newer answer takes over on their page; '; else bad := bad + 1; out := out || 'THEIR OWN NEWER ANSWER TAKES OVER ON THEIR PAGE IS WRONG; '; end if;
  execute 'reset role';
  if coalesce(((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and actor = 'rb-bea@example.com') = 1), false) then out := out || 'changing a shared answer is a change; '; else bad := bad + 1; out := out || 'CHANGING A SHARED ANSWER IS A CHANGE IS WRONG; '; end if;
  if coalesce(((select a.value->>'choice' from public.qa_answers a join public.appraisal_priorities r on r.id = a.source_ref where r.chain_id = ch and r.together and a.question_key = 'pri_other_props') = 'No'), false) then out := out || 'the shared answer itself stays; '; else bad := bad + 1; out := out || 'THE SHARED ANSWER ITSELF STAYS IS WRONG; '; end if;
  update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com';
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  begin j := public.vendor_priorities_read(sn); exception when others then j := '{"shared":{}}'; end;
  execute 'reset role';
  if coalesce((j->'shared' = '{}'::jsonb), false) then out := out || 'no longer an owner: no shared answers; '; else bad := bad + 1; out := out || 'NO LONGER AN OWNER: NO SHARED ANSWERS IS WRONG; '; end if;
  update public.property_people set role = 'owner' where property_id = pa and email = 'rb-bea@example.com';
  perform set_config('request.jwt.claims', stranger, true); execute 'set local role authenticated';
  begin perform public.vendor_priorities_read(sn); bad := bad + 1; out := out || 'A STRANGER READING THE ANSWERS WAS ALLOWED; '; exception when others then out := out || 'a stranger reading the answers: refused; '; end;
  begin perform public.appraisal_changes_claim(sn, 'rb-ann@example.com'); bad := bad + 1; out := out || 'A VISITOR TAKING THE EMAIL WAS ALLOWED; '; exception when others then out := out || 'a visitor taking the email: refused; '; end;
  execute 'reset role';

  -- 5. the pickers, by the timeline's own rules
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  j := public.agent_campaign_part(t, 'market', 'deadline_4wk');
  if coalesce(((select segments @> '{deadline_4wk}' from public.property_timelines where id = t) and exists (select 1 from public.timeline_methods where timeline_id = t and method = 'deadline' and ended_on is null)), false) then out := out || 'a campaign template goes on, with its method; '; else bad := bad + 1; out := out || 'A CAMPAIGN TEMPLATE GOES ON, WITH ITS METHOD IS WRONG; '; end if;
  select id into rid from public.timeline_steps where timeline_id = t and title = 'First open home';
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'title', 'Rb first open home, moved'));
  perform public.agent_timeline_step(t, '{"action":"add","stage":5,"title":"Rb my own step"}');
  j := public.agent_campaign_part(t, 'photos', 'twilight');
  if coalesce(((j->>'photos') = '1' and not exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Photos and media') and exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Twilight photos, lights on')), false) then out := out || 'the photo plan takes the place of the plain photos step; '; else bad := bad + 1; out := out || 'THE PHOTO PLAN TAKES THE PLACE OF THE PLAIN PHOTOS STEP IS WRONG; '; end if;
  if coalesce(((select removed_batch is null from public.property_timelines where id = t)), false) then out := out || 'and the timeline''s own last batch is left alone; '; else bad := bad + 1; out := out || 'AND THE TIMELINE''S OWN LAST BATCH IS LEFT ALONE IS WRONG; '; end if;
  j := public.agent_campaign_part(t, 'market', 'auction');
  if coalesce(((select segments @> '{auction,twilight}' and not (segments @> '{deadline_4wk}') from public.property_timelines where id = t) and (select count(*) from public.timeline_methods where timeline_id = t and ended_on is null and method = 'auction') = 1), false) then out := out || 'swapping takes the old one off, method and all; '; else bad := bad + 1; out := out || 'SWAPPING TAKES THE OLD ONE OFF, METHOD AND ALL IS WRONG; '; end if;
  if coalesce((exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Rb first open home, moved') and exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Rb my own step') and not exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Photos and media')), false) then out := out || 'his own and changed steps stay, and the photo plan still stands; '; else bad := bad + 1; out := out || 'HIS OWN AND CHANGED STEPS STAY, AND THE PHOTO PLAN STILL STANDS IS WRONG; '; end if;
  select md5(string_agg(starts_on::text || ends_on::text, ',' order by stage)) into x from public.timeline_stages where timeline_id = t;
  j := public.agent_campaign_part(t, 'settle', 'settlement_long');
  if coalesce(((select md5(string_agg(starts_on::text || ends_on::text, ',' order by stage)) from public.timeline_stages where timeline_id = t) is not distinct from x), false) then out := out || 'a picker never moves a stage''s dates; '; else bad := bad + 1; out := out || 'A PICKER NEVER MOVES A STAGE''S DATES IS WRONG; '; end if;
  j := public.agent_campaign_part(t, 'settle', null);
  if coalesce(((select not (segments @> '{settlement_long}') from public.property_timelines where id = t)), false) then out := out || 'and can be taken off; '; else bad := bad + 1; out := out || 'AND CAN BE TAKEN OFF IS WRONG; '; end if;
  begin perform public.agent_campaign_part(t, 'settle', 'auction'); bad := bad + 1; out := out || 'A TEMPLATE FROM ANOTHER PART WAS ALLOWED; '; exception when others then out := out || 'a template from another part: refused; '; end;
  -- swapping, and Undo, with a hidden, a changed and a ticked step on the template
  execute 'reset role';
  j := public.agent_campaign_part(t, 'photos', null);
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = t and title = 'Photos and media') = 1), false) then out := out || 'no photo plan: the campaign''s plain photos step comes back, once; '; else bad := bad + 1; out := out || 'NO PHOTO PLAN: THE CAMPAIGN''S PLAIN PHOTOS STEP COMES BACK, ONCE IS WRONG; '; end if;
  j := public.agent_campaign_part(t, 'market', null); j := public.agent_campaign_part(t, 'market', 'negotiation');
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Your weekly report' order by position limit 1; perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'hidden', true));
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Goes live online'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'title', 'Rb live at last'));
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title like 'Your listing words%'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', rid, 'done', true));
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Second open home'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'remove', 'id', rid));
  snap := public.timeline_state(t); select count(*) into n from public.timeline_steps where timeline_id = t and segment = 'negotiation';
  j := public.agent_campaign_part(t, 'market', 'auction');
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation') = 3 and public.timeline_state(t) is distinct from snap), false) then out := out || 'swapped: the hidden, changed and ticked steps stay; '; else bad := bad + 1; out := out || 'SWAPPED: THE HIDDEN, CHANGED AND TICKED STEPS STAY IS WRONG; '; end if;
  begin perform public.agent_campaign_part_undo(t, gen_random_uuid()); bad := bad + 1; out := out || 'UNDO OF A PICK THAT ISN''T THE LAST ONE WAS ALLOWED; '; exception when others then out := out || 'undo of a pick that isn''t the last one: refused; '; end; begin perform public.agent_campaign_part_undo(t, null); bad := bad + 1; out := out || 'UNDO THAT DOESN''T SAY WHICH PICK WAS ALLOWED; '; exception when others then out := out || 'undo that doesn''t say which pick: refused; '; end;
  j2 := public.agent_campaign_part_undo(t, (j->>'undo')::uuid);
  if coalesce((public.timeline_state(t) = snap and (select campaign_undo is null from public.property_timelines where id = t)), false) then out := out || 'undo: exactly what was there, the hidden one hidden, the changed one changed, the one he took off still off; '; else bad := bad + 1; out := out || 'UNDO: EXACTLY WHAT WAS THERE, THE HIDDEN ONE HIDDEN, THE CHANGED ONE CHANGED, THE ONE HE TOOK OFF STILL OFF IS WRONG; '; end if;
  begin perform public.agent_campaign_part_undo(t, (j->>'undo')::uuid); bad := bad + 1; out := out || 'A SECOND UNDO WAS ALLOWED; '; exception when others then out := out || 'a second undo: refused; '; end;
  -- two devices: the other one picks after this one, so this one's Undo is refused and the other's is not
  j := public.agent_campaign_part(t, 'market', 'auction'); j2 := public.agent_campaign_part(t, 'photos', 'twilight'); x := public.timeline_state(t)::text;
  begin perform public.agent_campaign_part_undo(t, (j->>'undo')::uuid); s8 := 'undone'; exception when others then s8 := sqlerrm; end;
  if coalesce((s8 like 'Another choice has been made since%' and public.timeline_state(t)::text = x and (j->>'undo') is distinct from (j2->>'undo')), false) then out := out || 'one device''s undo never takes back another device''s pick, and says so; '; else bad := bad + 1; out := out || 'ONE DEVICE''S UNDO NEVER TAKES BACK ANOTHER DEVICE''S PICK, AND SAYS SO IS WRONG; '; end if;
  j := public.agent_campaign_part(t, 'photos', 'twilight'); if coalesce((j->'undo' = 'null'::jsonb), false) then out := out || 'a pick that changes nothing has nothing to undo; '; else bad := bad + 1; out := out || 'A PICK THAT CHANGES NOTHING HAS NOTHING TO UNDO IS WRONG; '; end if;
  perform public.agent_campaign_part_undo(t, (j2->>'undo')::uuid); if coalesce(((select segments @> '{auction}' and not (segments @> '{twilight}') from public.property_timelines where id = t)), false) then out := out || 'the last pick''s own undo still works; '; else bad := bad + 1; out := out || 'THE LAST PICK''S OWN UNDO STILL WORKS IS WRONG; '; end if; perform public.agent_campaign_part(t, 'market', null); perform public.agent_campaign_part(t, 'market', 'negotiation');
  j := public.agent_campaign_part(t, 'market', 'auction'); j := public.agent_campaign_part(t, 'market', 'negotiation');
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation') = 9 and (select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Your weekly report' and hidden) = 1
    and (select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Your weekly report') = 2 and not exists (select 1 from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Goes live online')
    and (select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title like 'Your listing words%') = 1), false) then out := out || 'the template chosen again: a hidden, changed or ticked step is neither doubled nor brought back; '; else bad := bad + 1; out := out || 'THE TEMPLATE CHOSEN AGAIN: A HIDDEN, CHANGED OR TICKED STEP IS NEITHER DOUBLED NOR BROUGHT BACK IS WRONG; '; end if;
  j := public.agent_campaign_part(t, 'market', 'auction');
  perform public.agent_timeline_step(t, '{"action":"add","stage":5,"title":"Rb added since"}'); snap := public.timeline_state(t);
  begin perform public.agent_campaign_part_undo(t, (j->>'undo')::uuid); bad := bad + 1; out := out || 'UNDO ONCE SOMETHING ELSE HAS CHANGED WAS ALLOWED; '; exception when others then out := out || 'undo once something else has changed: refused; '; end;
  if coalesce((public.timeline_state(t) = snap and position('campaign_undo' in public.agent_timeline_get(pa)::text) = 0), false) then out := out || 'and then nothing moves, and what undo keeps isn''t sent to his screens; '; else bad := bad + 1; out := out || 'AND THEN NOTHING MOVES, AND WHAT UNDO KEEPS ISN''T SENT TO HIS SCREENS IS WRONG; '; end if;
  -- the timeline's own Templates sheet, by the same rule
  j := public.agent_timeline_segment(t, 'conditions', true); select id into rid from public.timeline_steps where timeline_id = t and segment = 'conditions' order by position limit 1; select count(*) into n from public.timeline_steps where timeline_id = t and segment = 'conditions';
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'hidden', true));
  perform public.agent_timeline_segment(t, 'conditions', false); perform public.agent_timeline_segment(t, 'conditions', true);
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = t and segment = 'conditions') = n and (select hidden from public.timeline_steps where id = rid)), false) then out := out || 'the templates sheet no longer doubles a hidden step either; '; else bad := bad + 1; out := out || 'THE TEMPLATES SHEET NO LONGER DOUBLES A HIDDEN STEP EITHER IS WRONG; '; end if;
  perform public.agent_timeline_segment(t, 'conditions', false); perform public.agent_timeline_step(t, jsonb_build_object('action', 'remove', 'id', rid));
  -- a home part way through its campaign, and one that comes back months later (its own home, each case undone again)
  td := public.timeline_today(); insert into public.properties (address) values ('RB 3 Rbcampaign Street, Rbvale') returning id into pc;
  tc := public.timeline_start(pc, 'rb'); update public.property_timelines set stage = 5 where id = tc;
  update public.timeline_stages set starts_on = td - 40, ends_on = td - 11 where timeline_id = tc and stage = 4; update public.timeline_stages set starts_on = td - 10, ends_on = td + 18 where timeline_id = tc and stage = 5;
  perform public.agent_campaign_part(tc, 'market', 'deadline_4wk'); update public.timeline_steps set done_at = on_date::timestamptz + interval '12 hours' where timeline_id = tc and on_date < td;
  select count(*) into n from public.timeline_steps where timeline_id = tc and done_at is not null; select count(*) into m from public.timeline_steps where timeline_id = tc;
  if coalesce((n = 5 and m = 12), false) then out := out || 'a campaign under way: five of its twelve steps ticked; '; else bad := bad + 1; out := out || 'A CAMPAIGN UNDER WAY: FIVE OF ITS TWELVE STEPS TICKED IS WRONG; '; end if;
  perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
  if coalesce(((j->>'steps')::int = 7 and (select count(*) = 12 and count(done_at) = 5 from public.timeline_steps where timeline_id = tc)), false) then out := out || 'off and straight back on: nothing is doubled; '; else bad := bad + 1; out := out || 'OFF AND STRAIGHT BACK ON: NOTHING IS DOUBLED IS WRONG; '; end if;
  begin
    -- preparation ended four days later than planned, one step moved by hand to the day before and ticked, one ticked ahead of its day, and the Negotiate step ticked
    update public.timeline_stages set ends_on = td - 7 where timeline_id = tc and stage = 4;
    update public.timeline_steps set on_date = on_date - 1, edited = true where timeline_id = tc and title = 'First open home'; update public.timeline_steps set done_at = now() where timeline_id = tc and (stage = 6 or title = 'Second open home');
    perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    if coalesce(((select count(*) = 12 and count(done_at) = 7 from public.timeline_steps where timeline_id = tc)), false) then out := out || 'nor when a stage ended late, he moved one himself, ticked one ahead, or ticked the one with no date; '; else bad := bad + 1; out := out || 'NOR WHEN A STAGE ENDED LATE, HE MOVED ONE HIMSELF, TICKED ONE AHEAD, OR TICKED THE ONE WITH NO DATE IS WRONG; '; end if;
    perform public.agent_timeline_clear_steps(tc); perform public.agent_timeline_segment(tc, 'deadline_4wk', true);
    if coalesce(((select count(*) = 12 and count(done_at) = 7 from public.timeline_steps where timeline_id = tc)), false) then out := out || 'nor after clear all steps, from the templates sheet; '; else bad := bad + 1; out := out || 'NOR AFTER CLEAR ALL STEPS, FROM THE TEMPLATES SHEET IS WRONG; '; end if;
    -- the deadline moved two weeks out after it was ticked: the campaign has it already
    update public.timeline_steps set done_at = now(), on_date = td - 1 where timeline_id = tc and title = 'Deadline closes'; perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    if coalesce(((select count(*) = 1 from public.timeline_steps where timeline_id = tc and title = 'Deadline closes')), false) then out := out || 'a deadline ticked and then put back is still this campaign''s one deadline; '; else bad := bad + 1; out := out || 'A DEADLINE TICKED AND THEN PUT BACK IS STILL THIS CAMPAIGN''S ONE DEADLINE IS WRONG; '; end if;
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  -- everything ticked, a third of a year ago; one hidden and one changed that were never ticked
  update public.timeline_steps set done_at = coalesce(on_date, td - 2)::timestamptz + interval '12 hours' where timeline_id = tc; update public.timeline_steps set done_at = null, hidden = true, edited = true where timeline_id = tc and title = 'Third open home';
  update public.timeline_steps set on_date = on_date - 120, done_at = done_at - interval '120 days' where timeline_id = tc; update public.timeline_stages set starts_on = starts_on - 120, ends_on = ends_on - 120 where timeline_id = tc and stage in (4, 5);
  begin
    -- its new dates first, then the template
    update public.property_timelines set stage = 4 where id = tc; update public.timeline_stages set starts_on = td + 3, ends_on = td + 20 where timeline_id = tc and stage = 4; update public.timeline_stages set starts_on = td + 21, ends_on = td + 49 where timeline_id = tc and stage = 5;
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    if coalesce(((j->>'steps')::int = 11 and (select count(*) = 11 and min(on_date) = td + 15 and max(on_date) = td + 49 from public.timeline_steps where timeline_id = tc and done_at is null and not edited)
      and (select count(*) from public.timeline_steps where timeline_id = tc and done_at is not null) = 11 and (select count(*) from public.timeline_steps where timeline_id = tc and title = 'Third open home') = 1), false) then out := out || 'a home that comes back months later gets the template''s steps again on their new days, the old ticked ones stay, and the hidden one stays as it was; '; else bad := bad + 1; out := out || 'A HOME THAT COMES BACK MONTHS LATER GETS THE TEMPLATE''S STEPS AGAIN ON THEIR NEW DAYS, THE OLD TICKED ONES STAY, AND THE HIDDEN ONE STAYS AS IT WAS IS WRONG; '; end if;
    perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    if coalesce(((select count(*) from public.timeline_steps where timeline_id = tc) = 23), false) then out := out || 'and once more, still not doubled; '; else bad := bad + 1; out := out || 'AND ONCE MORE, STILL NOT DOUBLED IS WRONG; '; end if;
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- the other way round, as the plan sheet does it and as the page reads from the top: the template first, on the old dates, then the new dates
    update public.property_timelines set stage = 4 where id = tc; update public.timeline_stages set ends_on = null where timeline_id = tc and stage = 4;
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    perform public.agent_timeline_dates(tc, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', td + 3, 'ends_on', td + 20), jsonb_build_object('stage', 5, 'starts_on', td + 21, 'ends_on', td + 49)));
    if coalesce(((j->>'steps')::int = 11 and (select count(*) = 11 and min(on_date) = td + 15 and max(on_date) = td + 49 from public.timeline_steps where timeline_id = tc and done_at is null and not edited)), false) then out := out || 'the same when the template goes on before the new dates; '; else bad := bad + 1; out := out || 'THE SAME WHEN THE TEMPLATE GOES ON BEFORE THE NEW DATES IS WRONG; '; end if;
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- never moved off On the market, its end four months gone: the next campaign's, preparation and all
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    if coalesce(((j->>'steps')::int = 11 and (select count(*) from public.timeline_steps where timeline_id = tc and stage = 4) = 4), false) then out := out || 'and when it was never moved off on the market; '; else bad := bad + 1; out := out || 'AND WHEN IT WAS NEVER MOVED OFF ON THE MARKET IS WRONG; '; end if;
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- a whole-home template: applied, everything ticked, cleared, and applied again for the next time; then Nurture by itself
    perform public.agent_campaign_part(tc, 'market', null); delete from public.timeline_steps where timeline_id = tc; update public.property_timelines set segments = '{}', stage = 8 where id = tc;
    update public.timeline_stages set starts_on = td - 300, ends_on = td - 250 where timeline_id = tc and stage in (1, 2); update public.timeline_stages set starts_on = td - 100 + stage, ends_on = td - 95 + stage where timeline_id = tc and stage in (7, 8);
    j := public.agent_timeline_whole(tc, 'residential'); m := (j->>'steps')::int; update public.timeline_steps set done_at = coalesce(on_date, td - 100)::timestamptz + interval '12 hours' where timeline_id = tc;
    select count(*) into n from public.timeline_steps where timeline_id = tc and segment = 'nurture';
    perform public.agent_timeline_move(tc, 3, 'Rb sale fell over, starting again'); perform public.agent_timeline_clear_steps(tc); j := public.agent_timeline_whole(tc, 'residential');
    if coalesce((n > 0 and m > n and (j->>'steps')::int = m - n and not exists (select 1 from public.timeline_steps where timeline_id = tc and segment = 'nurture' and done_at is null)), false) then out := out || 'a whole-home template again: every part still to come goes in, and the nurture he has been through isn''t doubled; '; else bad := bad + 1; out := out || 'A WHOLE-HOME TEMPLATE AGAIN: EVERY PART STILL TO COME GOES IN, AND THE NURTURE HE HAS BEEN THROUGH ISN''T DOUBLED IS WRONG; '; end if;
    perform public.agent_timeline_move(tc, 2, 'Rb not ready yet'); update public.timeline_stages set starts_on = td, ends_on = null where timeline_id = tc and stage in (1, 2);
    perform public.agent_timeline_segment(tc, 'nurture', false); j := public.agent_timeline_segment(tc, 'nurture', true);
    if coalesce(((j->>'steps')::int = n and (select count(*) from public.timeline_steps where timeline_id = tc and segment = 'nurture') = 2 * n), false) then out := out || 'nurture again from today: all of its steps, on their new days; '; else bad := bad + 1; out := out || 'NURTURE AGAIN FROM TODAY: ALL OF ITS STEPS, ON THEIR NEW DAYS IS WRONG; '; end if;
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  -- the table of cases: a template always gives this time round all its steps, exactly once. Each on its own invented home, undone again. It goes on (first), what
  -- was due is ticked, pre happens, the template comes off and goes on again, post happens; then every step of the template is looked for by its
  -- place in it, never by its time round, so the answer doesn't lean on the rule it is testing. fresh: a new campaign, so each step still to do
  -- once, on the day the new dates give; otherwise each there once in all, ticked, moved and hidden ones too. Beside each, what 075 puts in
  execute $f$create function pg_temp.rb_bars(p_t uuid, b int[]) returns void language sql as $b$ select public.agent_timeline_dates(p_t, (select jsonb_agg(jsonb_build_object('stage', 3 + i, 'starts_on', public.timeline_today() + b[2 * i - 1], 'ends_on', public.timeline_today() + b[2 * i])) from generate_series(1, cardinality(b) / 2) i)) $b$$f$;
  execute $f$create function pg_temp.rb_tick(p_t uuid) returns void language sql as $b$ update public.timeline_steps set done_at = on_date::timestamptz + interval '12 hours' where timeline_id = p_t and on_date < public.timeline_today() and done_at is null $b$$f$;
  execute $f$create function pg_temp.rb_again(p_t uuid, k text) returns int language plpgsql as $b$ begin if exists (select 1 from public.property_timelines where id = p_t and k = any (segments)) then perform public.agent_timeline_segment(p_t, k, false); end if; return (public.agent_timeline_segment(p_t, k, true)->>'steps')::int; end $b$$f$;
  execute $f$create function pg_temp.rb_look(p_t uuid, k text, fresh boolean) returns text language sql as $b$
    select coalesce(nullif(concat_ws(', ', 'doubled: ' || string_agg(w, ' + ') filter (where c > 1), 'missing: ' || string_agg(w, ' + ') filter (where c = 0), 'on another day: ' || string_agg(w, ' + ') filter (where c = 1 and off)), ''), 'all there, once') from (
      select e.value->>'title' as w, count(x.id) as c, bool_or(fresh and not x.edited and x.on_date is distinct from public.timeline_step_day(s.stage, s.starts_on, s.ends_on, (e.value->>'day')::int, e.value->>'from')) as off
        from public.timeline_templates g cross join lateral jsonb_array_elements(g.steps) with ordinality e(value, i) join public.timeline_stages s on s.timeline_id = p_t and s.stage = (e.value->>'stage')::int
        left join public.timeline_steps x on x.timeline_id = p_t and x.segment = g.key and x.position = e.i - 1 and (not fresh or x.done_at is null and (x.hidden or not x.edited))
        where g.key = k group by e.i, e.value) q $b$$f$;
  execute $f$create function pg_temp.rb_case(st int, b int[], first text, pre text, k text, fresh boolean, post text) returns text language plpgsql as $b$
    declare p uuid; t uuid; n int; n0 int; r text; q text; row public.property_timelines; begin
      begin
        insert into public.properties (address) values ('RB 9 Rbcase Street, Rbvale') returning id into p; t := public.timeline_start(p, 'rb');
        update public.property_timelines set stage = st where id = t; if b is not null then perform pg_temp.rb_bars(t, b); end if;
        foreach q in array regexp_split_to_array(first, ';\s*') loop if q <> '' then execute replace(q, '$t', quote_literal(t) || '::uuid'); end if; end loop;
        perform pg_temp.rb_tick(t);
        foreach q in array regexp_split_to_array(pre, ';\s*') loop if q <> '' then execute replace(q, '$t', quote_literal(t) || '::uuid'); end if; end loop;
        begin
          if exists (select 1 from public.property_timelines where id = t and k = any (segments)) then perform public.timeline_segment_off(t, k); end if;
          select * into row from public.property_timelines where id = t; n0 := pg_temp.rb_075(row, k, 'rb'); raise exception 'undo';
        exception when others then if sqlerrm <> 'undo' then return '075 stopped: ' || sqlerrm; end if; end;
        n := pg_temp.rb_again(t, k);
        foreach q in array regexp_split_to_array(post, ';\s*') loop if q <> '' then execute replace(q, '$t', quote_literal(t) || '::uuid'); end if; end loop;
        r := n || ' in (075: ' || n0 || '), ' || pg_temp.rb_look(t, k, fresh);
        -- and once more, straight off and on: still all there once
        perform pg_temp.rb_again(t, k); q := pg_temp.rb_look(t, k, fresh); if q <> 'all there, once' then r := r || ', and once more: ' || q; end if;
        raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then return 'stopped: ' || sqlerrm; end if; end;
      return r; end $b$$f$;
  -- the same words, day and start in several stages
  insert into public.timeline_templates (key, kind, name, stages, steps, part) values ('rb_calls', 'segment', 'Rb calls', '{4,5,6,7,8}', '[{"stage":4,"day":0,"title":"Phone call with you"},{"stage":5,"day":0,"title":"Phone call with you"},{"stage":5,"day":7,"title":"Phone call with you"},{"stage":7,"day":0,"title":"Phone call with you"},{"stage":8,"day":0,"title":"Phone call with you"},{"stage":6,"title":"Offers day"}]', 'market');
  -- a fresh home: every template on the list, step for step what 075 puts in
  select string_agg(g.key || ' ' || z.r, ', ' order by g.position) into x from public.timeline_templates g cross join lateral (select pg_temp.rb_case(4, '{0,13,14,42}', '', '', g.key, true, '') as r) z
    where g.kind = 'segment' and g.archived_at is null and g.updated_by in ('migration 073', 'migration 075', 'your campaign', '') and z.r <> (jsonb_array_length(g.steps) || ' in (075: ' || jsonb_array_length(g.steps) || '), all there, once');
  if coalesce((x is null and pg_temp.rb_case(4, '{0,13,14,42}', '', '', 'rb_calls', true, '') = '6 in (075: 6), all there, once'), false) then out := out || 'a fresh home gets every step of every template, the same words in several stages too, as 075 gives them; '; else bad := bad + 1; out := out || 'A FRESH HOME GETS EVERY STEP OF EVERY TEMPLATE, THE SAME WORDS IN SEVERAL STAGES TOO, AS 075 GIVES THEM IS WRONG; '; end if; if x is not null then out := out || x || '; '; end if;
  for c in select * from (values
      -- what; stage; bars (4 starts, ends, 5 starts, ends, days from today); first; pre; template; fresh; post; want in
      ('off and straight back on', 5, '{-31,-11,-10,18}'::int[], 'select pg_temp.rb_again($t, ''deadline_4wk'')', '', 'deadline_4wk', false, '', 7),
      ('the calls, off and straight back on', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''rb_calls'')', '', 'rb_calls', false, '', 3),
      ('a step moved by hand and ticked', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set on_date = on_date - 8, edited = true where timeline_id = $t and title = ''Second open home''', '', 'deadline_4wk', false, '', 8),
      ('a step moved by hand, not ticked', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = $t and title = ''Second open home''', 'deadline_4wk', false, '', 8),
      ('a step he hid', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set hidden = true, edited = true where timeline_id = $t and title = ''Third open home''', 'deadline_4wk', false, '', 8),
      ('a step given other words, and one moved to another stage', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set title = ''Rb other words'', edited = true where timeline_id = $t and title = ''Third open home''; update public.timeline_steps set stage = 4, edited = true where timeline_id = $t and title = ''Second open home''', 'deadline_4wk', false, '', 7),
      ('undated, ticked five weeks ago', 4, null, 'select pg_temp.rb_again($t, ''repairs_first''); update public.timeline_steps set done_at = now() - interval ''35 days'' where timeline_id = $t and position < 2', '', 'repairs_first', false, '', 2),
      ('undated, then dated', 4, null, 'select pg_temp.rb_again($t, ''repairs_first''); update public.timeline_steps set done_at = now() - interval ''35 days'' where timeline_id = $t and position < 2', 'select pg_temp.rb_bars($t, ''{-5,20}'')', 'repairs_first', false, '', 2),
      ('the photos plan on and off', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_campaign_part($t, ''photos'', ''twilight''); select public.agent_campaign_part($t, ''photos'', null)', 'deadline_4wk', false, '', 10),
      ('the photos plan on and off, Preparation a week late', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{-20,8,9,37}''); select public.agent_campaign_part($t, ''photos'', ''twilight''); select public.agent_campaign_part($t, ''photos'', null)', 'deadline_4wk', false, '', 10),
      ('swapped for another part way through, and back', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_campaign_part($t, ''market'', ''auction''); select public.agent_campaign_part($t, ''market'', null)', 'deadline_4wk', false, '', 7),
      ('On the market tapped and put back the same day', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 5, null, null); select public.agent_timeline_move($t, 4, ''Rb slip'', null)', 'deadline_4wk', false, '', 10),
      ('back to On the market from Negotiate', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 6, null, null); select public.agent_timeline_move($t, 5, ''Rb offers came to nothing'', null)', 'deadline_4wk', false, '', 7),
      ('the stage left at Preparation, the campaign over yesterday', 4, '{-49,-30,-29,-1}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', '', 'deadline_4wk', false, '', 1),
      ('settlement, off and on', 8, '{-90,-70,-69,-41,null,null,-40,-20,-19,3}', 'select pg_temp.rb_again($t, ''settlement'')', '', 'settlement', false, '', null),
      ('Nurture, off and on', 2, null, 'update public.timeline_stages set starts_on = public.timeline_today() - 50 where timeline_id = $t and stage in (1, 2); select pg_temp.rb_again($t, ''nurture'')', '', 'nurture', false, '', 4),
      ('Nurture twice, left at Warm, started again today', 2, null, 'update public.timeline_stages set starts_on = public.timeline_today() - 300 where timeline_id = $t and stage in (1, 2); select pg_temp.rb_again($t, ''nurture'')', 'update public.timeline_stages set starts_on = public.timeline_today() where timeline_id = $t and stage = 2', 'nurture', true, '', 7),
      ('Nurture twice, back from Appraise', 3, null, 'update public.timeline_stages set starts_on = public.timeline_today() - 300 where timeline_id = $t and stage in (1, 2); update public.timeline_stages set starts_on = public.timeline_today() - 9 where timeline_id = $t and stage = 3; select pg_temp.rb_again($t, ''nurture'')', 'select public.agent_timeline_move($t, 2, ''Rb not yet'', null)', 'nurture', true, '', 7),
      ('withdrawn with no dates at all', 5, null, 'update public.property_timelines set stage_at = now() - interval ''10 days'' where id = $t; select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set done_at = now() - interval ''9 days'' where timeline_id = $t and position < 6', 'select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); update public.timeline_stages set starts_on = null, ends_on = null where timeline_id = $t and stage = 4', 'deadline_4wk', true, '', 12),
      ('withdrawn from Preparation', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''light_tidy'')', 'select public.agent_timeline_move($t, 3, ''Rb changed their minds'', null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'light_tidy', true, '', 3),
      ('withdrawn and back, a moved step not ticked', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = $t and title in (''First open home'', ''Deadline closes'')', 'update public.timeline_steps set done_at = null where timeline_id = $t and edited; select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12),
      ('withdrawn and back, a hidden step', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set done_at = null, hidden = true, edited = true where timeline_id = $t and title = ''Third open home''; select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 11),
      ('a third campaign, soon after the second', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); select pg_temp.rb_bars($t, ''{-20,-6,-5,23}''); select pg_temp.rb_again($t, ''deadline_4wk''); update public.property_timelines set stage = 5 where id = $t; select pg_temp.rb_tick($t); select public.agent_timeline_move($t, 4, ''Rb withdrawn again'', null); select pg_temp.rb_bars($t, ''{3,11,12,40}'')', 'deadline_4wk', true, '', 12),
      ('left On the market, new dates twice over', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{-60,-41,-40,-12}''); select pg_temp.rb_again($t, ''deadline_4wk''); select pg_temp.rb_tick($t); select pg_temp.rb_bars($t, ''{3,11,12,40}'')', 'deadline_4wk', true, '', 12),
      ('left On the market, the end changed first and then the start', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''ends_on'', public.timeline_today() + 80)); select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today() + 52)); select public.agent_timeline_stage_set($t, 4, jsonb_build_object(''ends_on'', public.timeline_today() + 51))', 'deadline_4wk', true, '', 12),
      ('dates dragged away and put back', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{30,51,52,80}''); select pg_temp.rb_bars($t, ''{-31,-11,-10,18}'')', 'deadline_4wk', false, '', 7),
      ('a moved step carried along with its bar', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = $t and title = ''Second open home''; select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today() + 2, ''ends_on'', public.timeline_today() + 30, ''shift_steps'', true))', 'deadline_4wk', false, '', 8),
      ('gone live today with no end, then the real start set to later', 4, '{-20,1,null,null}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set done_at = now() where timeline_id = $t and stage = 4', 'select public.agent_timeline_move($t, 5, null, null); select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today() + 3))', 'deadline_4wk', false, '', 10),
      ('gone live today with an end, then the whole campaign put off', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set done_at = now() where timeline_id = $t and stage = 4', 'select public.agent_timeline_move($t, 5, null, null); select pg_temp.rb_bars($t, ''{-20,34,35,63}'')', 'deadline_4wk', false, '', 10),
      ('Nurture started today, then started later', 2, null, 'update public.timeline_stages set starts_on = public.timeline_today() where timeline_id = $t and stage = 2; select pg_temp.rb_again($t, ''nurture''); update public.timeline_steps set done_at = now() where timeline_id = $t and position = 0', 'update public.timeline_stages set starts_on = public.timeline_today() + 3 where timeline_id = $t and stage = 2', 'nurture', false, '', 6),
      ('back to Preparation by mistake and forward again the same day, which is a new campaign', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 4, ''Rb slip'', null); select public.agent_timeline_move($t, 5, null, null)', 'deadline_4wk', true, '', 12),
      ('the same campaign, longer: the end gone by moved out first', 5, '{-60,-31,-30,-2}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''ends_on'', public.timeline_today() + 14))', 'deadline_4wk', false, '', 1),
      ('live ten days with no end, then a new start', 5, '{-31,-11,-10,null}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12),
      ('live ten days, the start put to today and then to later', 5, '{-31,-11,-10,null}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today())); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12),
      ('left at Negotiate, new dates first', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 6, null, null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12)
    ) v(what, st, bars, first, pre, k, fresh, post, want) loop
    x := pg_temp.rb_case(c.st, c.bars, c.first, c.pre, c.k, c.fresh, c.post);
    if x like coalesce(c.want::text, '%') || ' in (075: %), all there, once' then out := out || c.what || ': ' || x || '; '; else bad := bad + 1; out := out || upper(c.what) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  -- a stage early or late: Preparation with the campaign after it (home at Preparation), the campaign (On the market three days), and a 90-day one. Moved past
  -- the day it was running to, or so early that it is over, it is the next campaign's
  for c in select v.*, k, dir from unnest(array[1, 4, 7, 14, 30]) k, (values (1, 'late'), (-1, 'early')) d(sg, dir), lateral (values
      ('Preparation', 4, array[-20,1,2,30], array[-20 - case when sg < 0 then 30 else 0 end, 1 + sg * k, 2 + sg * k, 30 + sg * k], 'deadline_4wk', false),
      ('the campaign', 5, array[-31,-4,-3,25], array[-31 - case when sg < 0 then 30 else 0 end, -4 + sg * k, -3 + sg * k, 25 + sg * k], 'deadline_4wk', k = 30),
      ('a 90-day campaign', 5, array[-31,-4,-3,87], array[-31 - case when sg < 0 then 30 else 0 end, -4 + sg * k, -3 + sg * k, 87 + sg * k], 'section_campaign', false)) v(what, st, b0, b1, key, fresh) order by v.what, d.sg, k loop
    x := pg_temp.rb_case(c.st, c.b0, 'select pg_temp.rb_again($t, ' || quote_literal(c.key) || ')', 'select pg_temp.rb_bars($t, ' || quote_literal(c.b1::text) || ')', c.key, c.fresh, '');
    if x like '% in (075: %), all there, once' and (not c.fresh or x like '12 in%') then out := out || c.what || ' ' || c.k || ' days ' || c.dir || ': ' || x || '; '; else bad := bad + 1; out := out || upper(c.what || ' ' || c.k || ' days ' || c.dir) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  -- a home relaunched so many days after its four-week campaign went live: moved back or left On the market, the new dates first or the template first. Left where it
  -- was with the campaign still running, the template first can only read as off and on again (nothing says otherwise yet), so it is chosen once more after the dates
  for c in select a, w.home, w.mv, o.ord, o.dates_first, (w.mv is null and not o.dates_first and a <= 28) as running from unnest(array[10, 20, 26, 28, 29, 56, 120, 148]) a,
      (values ('moved back to Preparation', 4), ('moved back to Appraise', 3), ('left where it was', null)) w(home, mv), (values ('dates first', true), ('template first', false)) o(ord, dates_first) order by w.mv nulls last, o.dates_first, a loop
    s8 := 'select pg_temp.rb_bars($t, ''{30,51,52,80}'')';
    x := pg_temp.rb_case(5, array[-c.a - 21, -c.a - 1, -c.a, 28 - c.a], 'select pg_temp.rb_again($t, ''deadline_4wk'')',
      'update public.timeline_steps set done_at = now() - make_interval(days => ' || greatest(c.a - 28, 0) || ') where timeline_id = $t and stage = 6; ' || coalesce('select public.agent_timeline_move($t, ' || c.mv || ', ''Rb withdrawn'', null)', '') || case when c.dates_first then '; ' || s8 else '' end,
      'deadline_4wk', true, case when not c.dates_first then s8 else '' end || case when c.running then '; select pg_temp.rb_again($t, ''deadline_4wk'')' else '' end);
    if x like (case when c.running then '%' else '12' end || ' in (075: 12), all there, once') then out := out || 'relaunched at ' || c.a || ' days, ' || c.home || ', ' || c.ord || case when c.running then ' and again after them' else '' end || ': ' || x || '; ';
    else bad := bad + 1; out := out || upper('relaunched at ' || c.a || ' days, ' || c.home || ', ' || c.ord) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  -- more than one template at work: a swap part way through, a whole home, an offer that fell over, and the Undo. rb_any: each step of the template once, whichever template brought it
  execute $f$create function pg_temp.rb_any(p_t uuid, k text) returns text language sql as $b$
    select coalesce(nullif(concat_ws(', ', 'doubled: ' || string_agg(w, ' + ') filter (where c > 1), 'missing: ' || string_agg(w, ' + ') filter (where c = 0)), ''), 'all there, once') from (
      select e.value->>'title' as w, count(x.id) as c from public.timeline_templates g cross join lateral jsonb_array_elements(g.steps) with ordinality e(value, i)
        left join public.timeline_steps x on x.timeline_id = p_t and x.stage = (e.value->>'stage')::int and x.title = e.value->>'title' and x.tpl_day is not distinct from (e.value->>'day')::int and x.tpl_from = coalesce(e.value->>'from', 'start')
        where g.key = k group by e.i, e.value) q $b$$f$;
  execute $f$create function pg_temp.rb_home(st int, b int[]) returns uuid language plpgsql as $b$ declare p uuid; t uuid; begin
    insert into public.properties (address) values ('RB 9 Rbcase Street, Rbvale') returning id into p; t := public.timeline_start(p, 'rb'); update public.property_timelines set stage = st, stage_at = now() - interval '9 days' where id = t; perform pg_temp.rb_bars(t, b); return t; end $b$$f$;
  declare h uuid; a text; s1 jsonb; to_ int; begin
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); a := (public.agent_campaign_part(h, 'market', 'auction')->>'steps') || ' in, ' || pg_temp.rb_any(h, 'auction');
      a := a || ', and back: ' || (public.agent_campaign_part(h, 'market', 'deadline_4wk')->>'steps') || ' in, ' || pg_temp.rb_any(h, 'deadline_4wk'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '6 in, all there, once, and back: 7 in, all there, once'), false) then out := out || 'a deadline campaign swapped for an auction ten days in; '; else bad := bad + 1; out := out || 'A DEADLINE CAMPAIGN SWAPPED FOR AN AUCTION TEN DAYS IN IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(4, '{-20,1,null,null}'); perform pg_temp.rb_again(h, 'deadline_4wk'); update public.timeline_steps set done_at = now() where timeline_id = h and stage = 4; perform public.agent_timeline_move(h, 5, null, null);
      perform public.agent_timeline_stage_set(h, 5, jsonb_build_object('starts_on', public.timeline_today() + 3)); a := (public.agent_campaign_part(h, 'market', 'negotiation')->>'steps') || ' in, ' || pg_temp.rb_any(h, 'negotiation'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '7 in, all there, once'), false) then out := out || 'gone live today with no end, the real start set to later, then swapped: the two ticked in preparation stay as they are; '; else bad := bad + 1; out := out || 'GONE LIVE TODAY WITH NO END, THE REAL START SET TO LATER, THEN SWAPPED: THE TWO TICKED IN PREPARATION STAY AS THEY ARE IS WRONG; '; end if; out := out || '(' || a || '); ';
    foreach to_ in array '{2,3,4}'::int[] loop
      begin
        h := pg_temp.rb_home(5, '{-60,-41,-40,-12}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); a := (public.agent_campaign_part(h, 'market', 'negotiation')->>'steps') || ' in'; update public.timeline_steps set done_at = now() where timeline_id = h and segment = 'negotiation' and stage < 6;
        perform public.agent_timeline_move(h, to_, 'Rb withdrawn', null); a := a || ', then ' || pg_temp.rb_again(h, 'negotiation') || ' in'; perform pg_temp.rb_bars(h, '{30,51,52,94}'); a := a || ', ' || pg_temp.rb_look(h, 'negotiation', true) || ', and again: ' || pg_temp.rb_again(h, 'negotiation') || ', ' || pg_temp.rb_look(h, 'negotiation', true); raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
      if coalesce((a = '9 in, then 9 in, all there, once, and again: 9, all there, once'), false) then out := out || 'the deadline gone by, on with negotiation and no new end, its steps ticked, then withdrawn; '; else bad := bad + 1; out := out || 'THE DEADLINE GONE BY, ON WITH NEGOTIATION AND NO NEW END, ITS STEPS TICKED, THEN WITHDRAWN IS WRONG; '; end if; out := out || '(back to ' || to_ || ': ' || a || '); ';
    end loop;
    begin
      h := pg_temp.rb_home(5, '{-60,-41,-40,-12}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); a := (public.agent_campaign_part(h, 'market', 'negotiation')->>'steps') || ' in'; update public.timeline_steps set done_at = now() where timeline_id = h and segment = 'negotiation' and stage = 4;
      perform public.agent_timeline_move(h, 4, 'Rb not yet', null); a := a || ', then ' || (public.agent_campaign_part(h, 'market', 'deadline_4wk')->>'steps') || ' in'; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '9 in, then 10 in'), false) then out := out || 'the next campaign chosen but not begun, only its two in preparation ticked, then moved back: still the same one; '; else bad := bad + 1; out := out || 'THE NEXT CAMPAIGN CHOSEN BUT NOT BEGUN, ONLY ITS TWO IN PREPARATION TICKED, THEN MOVED BACK: STILL THE SAME ONE IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-160,-131,-130,-102}'); perform public.agent_timeline_whole(h, 'residential'); s1 := public.timeline_state(h); a := (public.agent_timeline_whole(h, 'residential')->>'steps') || case when public.timeline_state(h) = s1 then ' and nothing changed' else ' and something changed' end; perform pg_temp.rb_tick(h);
      perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{30,51,52,80}'); a := a || '; chosen again: ' || (public.agent_timeline_whole(h, 'residential')->>'steps') || ' in, ' || pg_temp.rb_look(h, 'sale_deadline', true) || '/' || pg_temp.rb_any(h, 'conditions') || '/' || pg_temp.rb_any(h, 'settlement') || '/' || pg_temp.rb_any(h, 'nurture');
      raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '0 and nothing changed; chosen again: 9 in, all there, once/all there, once/all there, once/all there, once'), false) then out := out || 'a whole-home template chosen twice, then once more after coming back to the market with its parts still on; '; else bad := bad + 1; out := out || 'A WHOLE-HOME TEMPLATE CHOSEN TWICE, THEN ONCE MORE AFTER COMING BACK TO THE MARKET WITH ITS PARTS STILL ON IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-160,-131,-130,-102}'); perform public.agent_timeline_whole(h, 'residential'); perform pg_temp.rb_tick(h); perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{30,51,52,80}'); perform public.agent_timeline_whole(h, 'larger');
      a := pg_temp.rb_look(h, 'auction', true) || '/' || pg_temp.rb_any(h, 'conditions'); perform public.agent_timeline_clear_steps(h); perform public.agent_timeline_whole(h, 'residential'); a := a || '; cleared, then the first: ' || pg_temp.rb_look(h, 'sale_deadline', true) || '/' || pg_temp.rb_any(h, 'conditions');
      raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = 'all there, once/all there, once; cleared, then the first: all there, once/all there, once'), false) then out := out || 'back to the market with another whole-home template; '; else bad := bad + 1; out := out || 'BACK TO THE MARKET WITH ANOTHER WHOLE-HOME TEMPLATE IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); perform public.agent_timeline_segment(h, 'deadline_4wk', false); a := (public.agent_timeline_whole(h, 'residential')->>'steps') || ' in'; perform pg_temp.rb_tick(h); s1 := public.timeline_state(h);
      perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{30,51,52,80}'); a := a || ', chosen again: ' || (public.agent_timeline_segment(h, 'sale_deadline', true)->>'steps') || ' in, ' || pg_temp.rb_look(h, 'sale_deadline', true) || ', and again: ' || (public.agent_timeline_segment(h, 'sale_deadline', true)->>'steps'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a like '% in, chosen again: % in, all there, once, and again: 0'), false) then out := out || 'a whole-home template that took over from another part way through still gives the next campaign every step; '; else bad := bad + 1; out := out || 'A WHOLE-HOME TEMPLATE THAT TOOK OVER FROM ANOTHER PART WAY THROUGH STILL GIVES THE NEXT CAMPAIGN EVERY STEP IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(7, '{-90,-70,-69,-41,null,null,-9,5}'); perform public.agent_timeline_whole(h, 'residential'); perform pg_temp.rb_tick(h); perform public.agent_timeline_move(h, 5, 'Rb not this buyer', null); perform public.agent_timeline_whole(h, 'residential');
      a := pg_temp.rb_look(h, 'conditions', true) || ' of ' || (select count(*) from public.timeline_steps where timeline_id = h and segment = 'conditions'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = 'all there, once of 6'), false) then out := out || 'moved back from conditions with its template left on, and chosen again: two ticked for the first buyer, four for the next; '; else bad := bad + 1; out := out || 'MOVED BACK FROM CONDITIONS WITH ITS TEMPLATE LEFT ON, AND CHOSEN AGAIN: TWO TICKED FOR THE FIRST BUYER, FOUR FOR THE NEXT IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h);
      perform pg_temp.rb_bars(h, '{-60,-41,-40,-12}'); perform pg_temp.rb_bars(h, '{30,51,52,80}'); perform pg_temp.rb_bars(h, '{-60,-41,-40,-12}'); perform pg_temp.rb_bars(h, '{-31,-11,-10,18}');
      a := case when public.timeline_state(h) = s1 then 'exactly as it was' else 'not as it was' end; perform public.agent_timeline_stage_set(h, 5, '{"starts_on":null}'); perform public.agent_timeline_stage_set(h, 5, jsonb_build_object('starts_on', public.timeline_today() + 2));
      a := a || ', then going live late: ' || pg_temp.rb_again(h, 'deadline_4wk') || ' in, ' || pg_temp.rb_look(h, 'deadline_4wk', false); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = 'exactly as it was, then going live late: 7 in, all there, once'), false) then out := out || 'dates dragged twice and undone twice; '; else bad := bad + 1; out := out || 'DATES DRAGGED TWICE AND UNDONE TWICE IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = h and title = 'Second open home'; perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); s1 := public.timeline_state(h);
      perform public.agent_timeline_dates(h, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', public.timeline_today() + 52, 'ends_on', public.timeline_today() + 80, 'shift', 62))); select count(*) into n from public.timeline_steps where timeline_id = h and title = 'Second open home' and time_round = 2;
      perform public.agent_timeline_dates(h, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', public.timeline_today() - 10, 'ends_on', public.timeline_today() + 18, 'shift', -62)));
      a := n || ', ' || case when public.timeline_state(h) = s1 then 'exactly as it was' else 'not as it was' end; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '1, exactly as it was'), false) then out := out || 'a step moved by hand goes along with the next campaign''s dates, and back again with the undo; '; else bad := bad + 1; out := out || 'A STEP MOVED BY HAND GOES ALONG WITH THE NEXT CAMPAIGN''S DATES, AND BACK AGAIN WITH THE UNDO IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{-20,-6,-5,23}');
      perform public.agent_timeline_move(h, 5, null, null); update public.timeline_steps set done_at = now() where timeline_id = h and done_at is null and title in ('Second open home', 'All offers presented: you decide to accept, decline or counter');
      n := pg_temp.rb_again(h, 'deadline_4wk'); select string_agg(z.ct::text, ' ' order by z.position) into a from (select position, count(*) ct from public.timeline_steps where timeline_id = h group by position) z; a := n || ' in, there: ' || a; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '10 in, there: 2 2 2 2 2 1 1 1 1 1 1 1'), false) then out := out || 'the template left on while the home came back, its steps ticked in the second campaign, then off and on: the first campaign''s five are kept and none of the second''s doubles; '; else bad := bad + 1; out := out || 'THE TEMPLATE LEFT ON WHILE THE HOME CAME BACK, ITS STEPS TICKED IN THE SECOND CAMPAIGN, THEN OFF AND ON: THE FIRST CAMPAIGN''S FIVE ARE KEPT AND NONE OF THE SECOND''S DOUBLES IS WRONG; '; end if; out := out || '(' || a || '); ';
    foreach to_ in array '{5,6}'::int[] loop
      begin
        h := pg_temp.rb_home(5, '{-60,-31,-30,-2}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); update public.property_timelines set stage = 7 where id = h; perform pg_temp.rb_bars(h, '{-60,-31,-30,-2,null,null,-9,5}'); perform pg_temp.rb_again(h, 'conditions'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h);
        perform public.agent_timeline_offer_fell(h, to_, array(select id from public.timeline_steps where timeline_id = h and stage in (7, 8) and done_at is null)); a := (public.agent_timeline_segment(h, 'conditions', true)->>'steps') || ' in, ' || pg_temp.rb_look(h, 'conditions', true) || '; off and on: ' || pg_temp.rb_again(h, 'conditions') || ', ' || pg_temp.rb_look(h, 'conditions', true) || '; the campaign: ' || pg_temp.rb_again(h, 'deadline_4wk') || ', ' || pg_temp.rb_any(h, 'deadline_4wk'); raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
      if coalesce((a like '4 in, all there, once; off and on: 4, all there, once; the campaign: 1, all there, once'), false) then out := out || 'an offer fell over, the next offer gets all its steps; '; else bad := bad + 1; out := out || 'AN OFFER FELL OVER, THE NEXT OFFER GETS ALL ITS STEPS IS WRONG; '; end if; out := out || '(back to ' || to_ || ': ' || a || '); ';
    end loop;
    begin
      h := pg_temp.rb_home(7, '{-90,-70,-69,-41,null,null,-9,5}'); perform pg_temp.rb_again(h, 'conditions'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h); perform public.agent_timeline_offer_fell(h, 6); perform public.agent_timeline_offer_fell_undo(h);
      a := case when public.timeline_state(h) = s1 then 'exactly as it was' else 'not as it was' end || ', then off and on: ' || pg_temp.rb_again(h, 'conditions') || ' in, ' || pg_temp.rb_any(h, 'conditions'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a like 'exactly as it was, then off and on: _ in, all there, once'), false) then out := out || 'it didn''t fall over after all; '; else bad := bad + 1; out := out || 'IT DIDN''T FALL OVER AFTER ALL IS WRONG; '; end if; out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-60,-41,-40,-12}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h); j := public.agent_campaign_part(h, 'market', 'auction'); a := (j->>'steps') || ' in';
      perform public.agent_campaign_part_undo(h, (j->>'undo')::uuid); a := a || case when public.timeline_state(h) = s1 then ', exactly as it was' else ', not as it was' end; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    if coalesce((a = '11 in, exactly as it was'), false) then out := out || 'the undo of a choice that started the next campaign; '; else bad := bad + 1; out := out || 'THE UNDO OF A CHOICE THAT STARTED THE NEXT CAMPAIGN IS WRONG; '; end if; out := out || '(' || a || '); ';
  end;
  -- "Photos and media" after both templates go off and on, and the timeline's own last batch, which the pickers never touch
  update public.property_timelines set removed_batch = '{"why":"rb","fell":{"rb":1}}' where id = t;
  for i in 1..2 loop
    perform public.agent_campaign_part(t, 'market', 'deadline_4wk'); perform public.agent_campaign_part(t, 'photos', 'twilight'); perform public.agent_campaign_part(t, 'market', null); perform public.agent_campaign_part(t, 'photos', null);
  end loop;
  perform public.agent_campaign_part(t, 'photos', 'day_shoot'); perform public.agent_campaign_part(t, 'market', 'deadline_4wk'); perform public.agent_campaign_part(t, 'photos', null);
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = t and title = 'Photos and media' and not (segment = 'negotiation')) = 1), false) then out := out || 'the plain photos step is there once, however often both go off and on; '; else bad := bad + 1; out := out || 'THE PLAIN PHOTOS STEP IS THERE ONCE, HOWEVER OFTEN BOTH GO OFF AND ON IS WRONG; '; end if;
  if coalesce(((select removed_batch = '{"why":"rb","fell":{"rb":1}}' from public.property_timelines where id = t)), false) then out := out || 'and what "put them back" and "offer fell over" hold is untouched; '; else bad := bad + 1; out := out || 'AND WHAT "PUT THEM BACK" AND "OFFER FELL OVER" HOLD IS UNTOUCHED IS WRONG; '; end if;
  update public.property_timelines set removed_batch = null where id = t; execute 'set local role authenticated';
  begin perform public.agent_campaign_part(t, 'nope', null); bad := bad + 1; out := out || 'A PART THAT ISN''T ONE WAS ALLOWED; '; exception when others then out := out || 'a part that isn''t one: refused; '; end;
  perform public.agent_timeline_template_part('conditions', 'settle');
  if coalesce(((select part from public.timeline_templates where key = 'conditions') = 'settle'), false) then out := out || 'he can put a template under a part; '; else bad := bad + 1; out := out || 'HE CAN PUT A TEMPLATE UNDER A PART IS WRONG; '; end if;
  begin perform public.agent_timeline_template_part('residential', 'market'); bad := bad + 1; out := out || 'A WHOLE-HOME TEMPLATE UNDER A PART WAS ALLOWED; '; exception when others then out := out || 'a whole-home template under a part: refused; '; end;

  -- 6. the package, and sharing
  j := public.agent_campaign_package(t, '{"pkg":"premium","band":"tm_mid","items":{"tm_mid":1,"m_pv":1,"star4":2},"extras":[{"name":"Rb extra","price":"$450"},{"name":"Rb flag, $85","price":""},{"name":"Rb set up fee","price":""}],"quoted":{"community":"$300"},"override":"$5,900","private":"Rb secret"}', null);
  if coalesce((j->'package'->'items'->>'star4' = '2' and j->'package'->>'override' = '$5,900' and not (j->'package' ? 'private')), false) then out := out || 'the package is kept, and nothing else with it; '; else bad := bad + 1; out := out || 'THE PACKAGE IS KEPT, AND NOTHING ELSE WITH IT IS WRONG; '; end if;
  begin perform public.agent_campaign_package(t, '{"items":{"m_pv":"one"}}', j->'package'); bad := bad + 1; out := out || 'A PACKAGE THAT ISN''T ONE WAS ALLOWED; '; exception when others then out := out || 'a package that isn''t one: refused; '; end;
  -- two devices: the second had read it before the first saved
  j2 := public.agent_campaign_package(t, '{"items":{"m_pv":1}}', null);
  if coalesce((j2->>'ok' = 'false' and j2->>'stale' = 'true' and j2->'package' = j->'package' and j->'held' = '["Rb flag, $85","Rb set up fee"]' and (select campaign_package = j->'package' from public.property_timelines where id = t)), false) then out := out || 'a save from a screen that hadn''t seen the newer package is refused, and the newer one comes back; '; else bad := bad + 1; out := out || 'A SAVE FROM A SCREEN THAT HADN''T SEEN THE NEWER PACKAGE IS REFUSED, AND THE NEWER ONE COMES BACK IS WRONG; '; end if;
  if coalesce((public.agent_campaign_package(t, j->'package', null)->>'ok' = 'true'), false) then out := out || 'the same one sent twice is fine; '; else bad := bad + 1; out := out || 'THE SAME ONE SENT TWICE IS FINE IS WRONG; '; end if;
  execute 'reset role';
  -- the one list of names, with the browser's (tests/campaign-extras-cases.js); a wrong one is named
  select string_agg(v, ' | ') into x from unnest(array['Flag $85', 'Flag 85.00', 'Signs, 10% off', 'Ten per cent off', 'Plus GST', 'Admin fee', 'Commission', 'Flag 450', 'Flag 5 900', 'Flag 5k', 'Flag ＄８５', 'Flag, cost price', 'Two hundred dollars', '300 flyers for 450', '450 flyers, 95 each', 'Photo boards 85 each', 'Sign ninety five', 'Sign 95', 'Sign, 95', 'Photo boards 85', 'Flyers 300', 'Flyers 300 95', '2 signs, 85 each', '2 signs at 95', '2 signs x 95', 'Signs 2 x 95', '2 x 95', 'Photos, 20', 'Twilight drone 2 hours x 95', 'Drone 150 hour', 'Drone 95 hr', 'Stylist 95 day', 'Video for social, 4K', 'Sign 2,50 photos', 'Drone, 95 per hour', 'Drone 95/hour', 'Stylist 450 day', 'Sign 360', 'Drone photos 4k', 'Drone 5 k', 'Two grand on styling', '10 grand', 'Sign ninety-five', 'Flyers, two hundred and fifty', 'Signs, nine each', '300 flyers for fifty', 'Video, eleven hundred', '1,250', 'Video 1.2m', 'Banner 9.50', 'Sign nz95', 'NZD95 sign', 'Sign 80-95', 'Sign 25 marketing', '2 signs 450', 'Drone 1250, 2 hours', 'Brochures x 200, 450', 'Flag 95c', 'Herald half page 1250 ex', 'Sign 1 250', 'Video, half price', '¥900 flag', 'Sign 2027', 'Sign, 2027', 'March sign 2027', 'Magazine March 2,027', 'Magazine March 2027 95', 'Magazine March 2027.50', 'Magazine March 2050', 'Magazine March 450', 'Magazine March 2027 each', 'Magazine 2027 March']) v where not public.campaign_extra_priced(v); if x is not null then out := out || 'SHOWN THAT SHOULD BE HELD: ' || x || '; '; end if;
  if coalesce((x is null), false) then out := out || 'a name with a price, a percentage or a fee in it, or a number that could be one, is held back; '; else bad := bad + 1; out := out || 'A NAME WITH A PRICE, A PERCENTAGE OR A FEE IN IT, OR A NUMBER THAT COULD BE ONE, IS HELD BACK IS WRONG; '; end if;
  select string_agg(v, ' | ') into x from unnest(array['Second signboard', '300 letterbox flyers', 'Sign 1200 x 900 mm', '360 tour', '4K video', 'Twilight drone, 2 hours', 'NZ Herald, half page', 'Paid social posts', 'Coffee cart', '1,000 flyers', 'Drone video 4K', 'Brochures x 200', 'Video 1.5 minutes', '2nd sign', '2 x signs', '2 signs', 'Flags x 4', '4 feather flags', '500 A4 brochures', 'A4 brochures x 200', 'A3 poster', 'DL flyers', '24 photos', '24 professional photos', '10 twilight photos', '10-second reel', '30 second video', '90 minute photo shoot', '10 day social boost', '2 week magazine ad', '8 page brochure', '16-page magazine', '1/4 page ad', '½ page ad', '3D floor plan', '360 degree photos', '3m flag', 'Banner 2.4 x 1.2 m', 'Sign 900mm x 600mm', 'Letters to 250 homes', 'Magazine, 15 March', 'Open home, 11.30am', 'Twenty photos', 'Two hundred flyers', 'Fifty-five postcards', 'One more signboard', 'Stage 2 photos', '5 star styling', 'Styling for 3 rooms', '2 hour shoot', '60 day campaign', 'Drone 1.5 hours', 'Marching band', 'Magazine March 2027', 'Magazine, 15 March 2027', 'Spring 2027 campaign', 'NZ Herald, Sept 2026', 'Magazine, March 2027, half page', '']) v where public.campaign_extra_priced(v); if x is not null then out := out || 'HELD THAT SHOULD BE SHOWN: ' || x || '; '; end if;
  if coalesce((x is null and not public.campaign_extra_priced(null)), false) then out := out || 'and a count, a size, a length of time or a plain name isn''t; '; else bad := bad + 1; out := out || 'AND A COUNT, A SIZE, A LENGTH OF TIME OR A PLAIN NAME ISN''T IS WRONG; '; end if;
  execute 'set local role authenticated';
  s8 := regexp_replace(public.agent_campaign_show(pa)::text, idless, '', 'g');
  if coalesce((s8 like '%Rb extra%' and s8 not like '%450%' and s8 not like '%5,900%' and s8 not like '%300%'), false) then out := out || 'what they''d see names the items and never a price; '; else bad := bad + 1; out := out || 'WHAT THEY''D SEE NAMES THE ITEMS AND NEVER A PRICE IS WRONG; '; end if;
  j := public.agent_campaign_show(pa);
  if coalesce((j->'package' = '{"pkg":"premium","items":{"tm":1,"m_pv":1,"star4":2},"extras":[{"name":"Rb extra"}]}' and position('tm_mid' in (j->'package')::text) = 0), false) then out := out || 'nor the price band, the trade me line that gives it away, or an extra named with a price; '; else bad := bad + 1; out := out || 'NOR THE PRICE BAND, THE TRADE ME LINE THAT GIVES IT AWAY, OR AN EXTRA NAMED WITH A PRICE IS WRONG; '; end if;
  if coalesce((j->'tim'->'extras_held' = '["Rb flag, $85","Rb set up fee"]'), false) then out := out || 'and tim is told which extras are held back; '; else bad := bad + 1; out := out || 'AND TIM IS TOLD WHICH EXTRAS ARE HELD BACK IS WRONG; '; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  begin perform public.vendor_campaign_read(pa); bad := bad + 1; out := out || 'A SELLER BEFORE IT IS SHARED WAS ALLOWED; '; exception when others then out := out || 'a seller before it is shared: refused; '; end;
  if coalesce(((select (e->>'campaign')::boolean from jsonb_array_elements(public.vendor_timelines_mine()) e where e->>'property_id' = pa::text) is false), false) then out := out || 'their own page says it isn''t shared; '; else bad := bad + 1; out := out || 'THEIR OWN PAGE SAYS IT ISN''T SHARED IS WRONG; '; end if;
  if coalesce((public.vendor_priorities_read(sn)->'campaign' = 'null'::jsonb), false) then out := out || 'and the appraisal''s button has nothing to open yet; '; else bad := bad + 1; out := out || 'AND THE APPRAISAL''S BUTTON HAS NOTHING TO OPEN YET IS WRONG; '; end if;
  begin perform public.agent_campaign_share(t, true); bad := bad + 1; out := out || 'A SELLER SHARING IT THEMSELVES WAS ALLOWED; '; exception when others then out := out || 'a seller sharing it themselves: refused; '; end;
  begin perform public.agent_campaign_part_undo(t, null); bad := bad + 1; out := out || 'A SELLER UNDOING A PICK WAS ALLOWED; '; exception when others then out := out || 'a seller undoing a pick: refused; '; end; begin perform public.agent_campaign_buyers_ok(t, true); bad := bad + 1; out := out || 'A SELLER PASSING THE BUYER PLAN WAS ALLOWED; '; exception when others then out := out || 'a seller passing the buyer plan: refused; '; end;
  begin perform public.agent_campaign_package(t, null, null); bad := bad + 1; out := out || 'A SELLER CHANGING THE PACKAGE WAS ALLOWED; '; exception when others then out := out || 'a seller changing the package: refused; '; end;
  begin perform public.agent_campaign_show(pa); bad := bad + 1; out := out || 'A SELLER AT TIM''S DOOR WAS ALLOWED; '; exception when others then out := out || 'a seller at tim''s door: refused; '; end;
  execute 'reset role';
  if coalesce(((select count(*) from public.campaign_calendars) = 0), false) then out := out || 'no calendar link before it is shared; '; else bad := bad + 1; out := out || 'NO CALENDAR LINK BEFORE IT IS SHARED IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  if coalesce((public.agent_campaign_show(pa)->'calendar' = 'null'::jsonb), false) then out := out || 'nor for tim; '; else bad := bad + 1; out := out || 'NOR FOR TIM IS WRONG; '; end if;
  begin perform public.agent_campaign_calendar_new(t); bad := bad + 1; out := out || 'A NEW LINK BEFORE IT IS SHARED WAS ALLOWED; '; exception when others then out := out || 'a new link before it is shared: refused; '; end;
  execute 'reset role';
  -- a plan from before this round of owners began, as the property's own row still holds it
  insert into public.buyer_plans (property_id, shots, private_note, vision, created_at) values (pa, '["Rb earlier owner''s own words"]', '', 'Rb vision', now() - interval '3 days');
  update public.property_people set created_at = now() - interval '9 days' where property_id = pa;
  if coalesce((public.agent_campaign_show(pa)->'shots' = '["Rb earlier owner''s own words"]' and (public.agent_campaign_show(pa)->'tim'->>'buyers_before') = 'false'), false) then out := out || 'the first round''s own plan shows; '; else bad := bad + 1; out := out || 'THE FIRST ROUND''S OWN PLAN SHOWS IS WRONG; '; end if;
  begin
    update public.properties set cycle_at = now() - interval '1 day' where id = pa;
    select id into tb from public.property_timelines where property_id = pa and closed_at is null;
    perform public.agent_campaign_share(tb, true);
    j := public.agent_campaign_show(pa); perform set_config('request.jwt.claims', ann, true); j2 := public.vendor_campaign_read(pa); perform set_config('request.jwt.claims', agent, true);
    n := case when tb <> t and j->'shots' = '[]' and j2->'shots' = '[]' and position('earlier owner' in j2::text) = 0 and not (j2 ? 'tim') and j->'tim'->>'buyers_before' = 'true' and j->'tim'->>'shots_held' = '1' then 1 else 0 end;
    perform public.agent_campaign_buyers_ok(tb, true); j := public.agent_campaign_show(pa);
    n := n + case when jsonb_array_length(j->'shots') = 1 and j->'tim'->>'buyers_before' = 'false' then 2 else 0 end;
    update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com'; j := public.agent_campaign_show(pa);
    n := n + case when j->'shots' = '[]' and j->'tim'->>'buyers_before' = 'true' then 4 else 0 end;
    raise exception 'done %', n;
  exception when others then x := sqlerrm; end;
  if coalesce((x in ('done 1', 'done 3', 'done 5', 'done 7')), false) then out := out || 'a new round never sees the earlier owners'' shot list, and tim is told how many shots are held; '; else bad := bad + 1; out := out || 'A NEW ROUND NEVER SEES THE EARLIER OWNERS'' SHOT LIST, AND TIM IS TOLD HOW MANY SHOTS ARE HELD IS WRONG; '; end if;
  if coalesce((x in ('done 2', 'done 3', 'done 6', 'done 7')), false) then out := out || 'until he says it is right for these owners; '; else bad := bad + 1; out := out || 'UNTIL HE SAYS IT IS RIGHT FOR THESE OWNERS IS WRONG; '; end if;
  if coalesce((x in ('done 4', 'done 5', 'done 6', 'done 7')), false) then out := out || 'and an owner taken off asks him again; '; else bad := bad + 1; out := out || 'AND AN OWNER TAKEN OFF ASKS HIM AGAIN IS WRONG; '; end if;
  begin
    update public.property_people set role = 'former' where property_id = pa; insert into public.property_people (property_id, position, legal_name, email, role, source) values (pa, 3, 'Rb Cat Rbowner', 'rb-cat@example.com', 'owner', 'appraisal');
    x := public.agent_campaign_show(pa)->>'shots'; raise exception 'undo';
  exception when others then null; end;
  if coalesce((x = '[]'), false) then out := out || 'nor do owners swapped over without a new round being started; '; else bad := bad + 1; out := out || 'NOR DO OWNERS SWAPPED OVER WITHOUT A NEW ROUND BEING STARTED IS WRONG; '; end if;
  -- one case each, undone again: w what was done to the file, and whether the plan is still these owners' own. Ann and Bea were its owners when it was started
  declare c record; got text; k uuid; begin
    for c in select * from (values
        ('both rows typed over', false, 'update public.property_people set legal_name = ''Rb Cat Newhome'', email = ''rb-cat@example.com'' where id = $1; update public.property_people set legal_name = ''Rb Dan Newhome'', email = ''rb-dan@example.com'' where id = $2'),
        ('one row typed over, the other set aside', false, 'update public.property_people set legal_name = ''Rb Cat Newhome'', email = ''rb-cat@example.com'' where id = $1; update public.property_people set role = ''former'' where id = $2'),
        ('typed over in two goes, the name first', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Cat Newhome'' where id = $1; update public.property_people set email = ''rb-cat@example.com'' where id = $1'),
        ('typed over with no email to go by', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set email = '''' where id = $1; update public.property_people set legal_name = ''Rb Cat Newhome'' where id = $1'),
        ('all new, with a helper there from the start', false, 'insert into public.property_people (property_id, position, legal_name, email, role, source, created_at) select property_id, 3, ''Rb Helper'', ''rb-helper@example.com'', ''contact'', ''appraisal'', now() - interval ''9 days'' from public.property_people where id = $1; update public.property_people set role = ''former'' where id in ($1, $2); insert into public.property_people (property_id, position, legal_name, email, role, source) select property_id, 4, ''Rb Cat Newhome'', ''rb-cat@example.com'', ''owner'', ''appraisal'' from public.property_people where id = $1'),
        ('a helper made the owner since', false, 'update public.property_people set role = ''former'' where id = $1; update public.property_people set role = ''contact'' where id = $2; update public.property_people set role = ''owner'' where id = $2'),
        ('one row typed over, the other owner still here', true, 'update public.property_people set legal_name = ''Rb Cat Newhome'', email = ''rb-cat@example.com'' where id = $1'),
        ('a new owner joins', true, 'insert into public.property_people (property_id, position, legal_name, email, role, source) select property_id, 4, ''Rb Cat Newhome'', ''rb-cat@example.com'', ''owner'', ''appraisal'' from public.property_people where id = $1'),
        ('slips put right in the name and the email together', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Rbownr'', email = ''rb-nan@example.com'' where id = $1'),
        ('a middle name, and a new email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Rbowner'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''Rb Ann Jane Rbowner'', email = ''rb-new@example.com'' where id = $1'),
        ('the middle name another one, and a new email', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Jane Rbowner'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''Rb Ann Kate Rbowner'', email = ''rb-new@example.com'' where id = $1'),
        ('one family trust typed over another', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''The Rbash Family Trust'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''The Rbelm Family Trust'', email = ''rb-new@example.com'' where id = $1'),
        ('a trust with a new email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''The Rbash Family Trust'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''The Rbash Family Trust'', email = ''rb-new@example.com'' where id = $1'),
        ('one numbered company typed over another', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rbash Trustees 1 Limited'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''Rbash Trustees 2 Limited'', email = ''rb-new@example.com'' where id = $1'),
        ('a new surname, the same email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Married'' where id = $1'),
        ('an email filled in', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set email = '''' where id = $1; update public.property_people set email = ''rb-other@example.com'' where id = $1')
      ) v(what, theirs, sq) loop
      begin
        for x in select regexp_split_to_table(replace(replace(c.sq, '$1', quote_literal((select id from public.property_people where property_id = pa and email = 'rb-ann@example.com'))), '$2', quote_literal((select id from public.property_people where property_id = pa and email = 'rb-bea@example.com'))), '; ') loop execute x; end loop;
        j := public.agent_campaign_show(pa); got := case when (j->'tim'->>'buyers_before') = 'false' and jsonb_array_length(j->'shots') = 1 then 'theirs' when (j->'tim'->>'buyers_before') = 'true' and j->'shots' = '[]' then 'earlier' else 'neither' end;
        -- a plan started after all that is theirs, whoever is there now
        update public.buyer_plans set created_at = clock_timestamp() + interval '1 second' where property_id = pa; if (public.agent_campaign_show(pa)->'tim'->>'buyers_before') <> 'false' then got := got || ', and a new plan is held'; end if;
        raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then got := sqlerrm; end if; end;
      if got = (case when c.theirs then 'theirs' else 'earlier' end) then out := out || c.what || ': ' || got || '; '; else bad := bad + 1; out := out || upper(c.what) || ' IS WRONG (' || got || '); '; end if;
    end loop;
    select string_agg(v.a || ' / ' || v.b, ', ') into x from (values ('Rb Rbowner', 'Rb Ann Rbowner', true), ('Rb A. Rbowner', 'Rb Ann Rbowner', true), ('Rb Ann Jane Rbowner', 'Rb Jane Rbowner', true), ('Rbash Holdings Ltd', 'Rbash Holdings Limited', true), ('Rb Ann Rbowner', 'rb  ann RBOWNER', true),
        ('Rb Ann Rbowner', 'Rb Jane Rbowner', false), ('Rb Ann Jane Rbowner', 'Rb Jane Ann Rbowner', false), ('Rb', 'Rbash', false), ('The Rbash Family Trust', 'The Rbash Trust', false), ('Rb Ann Rbowner', 'Rb Ann Rbowner Trust', false), ('Rb Ann Rbowner', '', false), ('Rb Ann Rbowner', null, false)) v(a, b, same)
      where public.campaign_same_owner(v.a, v.b) is distinct from v.same or public.campaign_same_owner(v.b, v.a) is distinct from v.same;
    if coalesce((x is null), false) then out := out || 'names: the same owner with a middle name or an initial more or less, another when the middle names differ or it is another trust; '; else bad := bad + 1; out := out || 'NAMES: THE SAME OWNER WITH A MIDDLE NAME OR AN INITIAL MORE OR LESS, ANOTHER WHEN THE MIDDLE NAMES DIFFER OR IT IS ANOTHER TRUST IS WRONG; '; end if; out := out || coalesce('BUT ' || x || '; ', '');
    -- his word for it is asked for again once the row is someone else's, and kept through a slip put right
    begin
      update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com'; perform public.agent_campaign_buyers_ok(t, true); update public.property_timelines set campaign_owner_new = '{}' where id = t;
      update public.property_people set legal_name = 'Rb Ann Rbownr', email = 'rb-nan@example.com' where property_id = pa and email = 'rb-ann@example.com'; n := case when (select campaign_buyers_ok_at is not null from public.property_timelines where id = t) then 1 else 0 end;
      update public.property_people set legal_name = 'Rb Cat Newhome', email = 'rb-cat@example.com' where property_id = pa and email = 'rb-nan@example.com'; n := n + case when (select campaign_buyers_ok_at is null from public.property_timelines where id = t) then 2 else 0 end;
      x := (select campaign_owner_new::text from public.property_timelines where id = t); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then n := -1; end if; end;
    if coalesce((n = 3 and position('Rb ' in x) = 0 and position('rb-' in x) = 0), false) then out := out || 'his word is kept through a slip put right and asked for again after a new owner, and only times are kept, no name or email; '; else bad := bad + 1; out := out || 'HIS WORD IS KEPT THROUGH A SLIP PUT RIGHT AND ASKED FOR AGAIN AFTER A NEW OWNER, AND ONLY TIMES ARE KEPT, NO NAME OR EMAIL IS WRONG; '; end if;
    if coalesce((position('campaign_owner_new' in public.agent_timeline_get(pa)::text) = 0 and position('campaign_owner_new' in public.timeline_state(t)::text) = 0), false) then out := out || 'and none of it reaches his screens or spoils an undo; '; else bad := bad + 1; out := out || 'AND NONE OF IT REACHES HIS SCREENS OR SPOILS AN UNDO IS WRONG; '; end if;
  end;
  delete from public.buyer_plans where property_id = pa;
  insert into public.buyer_plans (property_id, shots, private_note, vision) values (pa, '["Rb the deck at five o''clock"]', 'Rb private', 'Rb vision');
  update public.timeline_steps set hidden = true where timeline_id = t and title = 'Rb my own step';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, true); perform public.agent_campaign_share(t, true);
  execute 'reset role';
  if coalesce(((select count(*) from public.property_events where property_id = pa and kind = 'campaign_shared') = 1), false) then out := out || 'sharing is noted once; '; else bad := bad + 1; out := out || 'SHARING IS NOTED ONCE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  j := public.vendor_campaign_read(pa);
  if coalesce((public.vendor_priorities_read(sn)->>'campaign' = pa::text), false) then out := out || 'the appraisal''s button now has the campaign to open; '; else bad := bad + 1; out := out || 'THE APPRAISAL''S BUTTON NOW HAS THE CAMPAIGN TO OPEN IS WRONG; '; end if;
  if coalesce((j->'shots'->>0 = 'Rb the deck at five o''clock' and j->>'shared' = 'true' and j->'package'->'items'->>'m_pv' = '1'), false) then out := out || 'shared: the shot list and what is in the package; '; else bad := bad + 1; out := out || 'SHARED: THE SHOT LIST AND WHAT IS IN THE PACKAGE IS WRONG; '; end if;
  s8 := regexp_replace(j::text, idless, '', 'g');
  if coalesce((j::text not like '%Rb private%' and j::text not like '%Rb vision%' and j::text not like '%Rb my own step%' and s8 not like '%450%' and j::text not like '%downsizing%' and j::text not like '%corners%'), false) then out := out || 'never a private note, a hidden step, a price or an answer; '; else bad := bad + 1; out := out || 'NEVER A PRIVATE NOTE, A HIDDEN STEP, A PRICE OR AN ANSWER IS WRONG; '; end if;
  k1 := j->>'calendar';
  if coalesce(((j - 'shots' - 'package' - 'shared' - 'calendar') = public.vendor_timeline_read(pa)), false) then out := out || 'the dates and steps are exactly their timeline''s; '; else bad := bad + 1; out := out || 'THE DATES AND STEPS ARE EXACTLY THEIR TIMELINE''S IS WRONG; '; end if;
  if coalesce(((select (e->>'campaign')::boolean from jsonb_array_elements(public.vendor_timelines_mine()) e where e->>'property_id' = pa::text)), false) then out := out || 'and their own page says so; '; else bad := bad + 1; out := out || 'AND THEIR OWN PAGE SAYS SO IS WRONG; '; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', stranger, true); execute 'set local role authenticated';
  begin perform public.vendor_campaign_read(pa); bad := bad + 1; out := out || 'A STRANGER WAS ALLOWED; '; exception when others then out := out || 'a stranger: refused; '; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  begin perform public.vendor_campaign_read(pa); bad := bad + 1; out := out || 'A VISITOR WAS ALLOWED; '; exception when others then out := out || 'a visitor: refused; '; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  if coalesce((public.agent_campaign_show(pa)->>'calendar' = k1), false) then out := out || 'tim and the sellers have the same calendar link; '; else bad := bad + 1; out := out || 'TIM AND THE SELLERS HAVE THE SAME CALENDAR LINK IS WRONG; '; end if;
  execute 'reset role';

  -- 7. the calendar link (section 5): made on sharing, only the timeline's own answer, replaced, and gone when sharing stops
  if coalesce((k1 ~ '^[A-Za-z0-9_-]{43}$' and length(decode(translate(k1, '-_', '+/') || '=', 'base64')) = 32), false) then out := out || 'the key is 256 random bits; '; else bad := bad + 1; out := out || 'THE KEY IS 256 RANDOM BITS IS WRONG; '; end if;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  j2 := public.vendor_timeline_read(pa);
  begin perform public.campaign_calendar_read(k1); bad := bad + 1; out := out || 'A SELLER AT THE CALENDAR APP''S DOOR WAS ALLOWED; '; exception when others then out := out || 'a seller at the calendar app''s door: refused; '; end;
  begin perform public.agent_campaign_calendar_new(t); bad := bad + 1; out := out || 'A SELLER MAKING A NEW LINK WAS ALLOWED; '; exception when others then out := out || 'a seller making a new link: refused; '; end;
  begin perform 1 from public.campaign_calendars; bad := bad + 1; out := out || 'A SELLER READING THE KEYS WAS ALLOWED; '; exception when others then out := out || 'a seller reading the keys: refused; '; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  begin perform public.campaign_calendar_read(k1); bad := bad + 1; out := out || 'A VISITOR AT THE CALENDAR APP''S DOOR WAS ALLOWED; '; exception when others then out := out || 'a visitor at the calendar app''s door: refused; '; end;
  begin perform public.agent_campaign_calendar_new(t); bad := bad + 1; out := out || 'A VISITOR MAKING A NEW LINK WAS ALLOWED; '; exception when others then out := out || 'a visitor making a new link: refused; '; end;
  begin perform 1 from public.campaign_calendars; bad := bad + 1; out := out || 'A VISITOR READING THE KEYS WAS ALLOWED; '; exception when others then out := out || 'a visitor reading the keys: refused; '; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  begin perform public.campaign_calendar_read(k1); bad := bad + 1; out := out || 'TIM AT THE CALENDAR APP''S DOOR WAS ALLOWED; '; exception when others then out := out || 'tim at the calendar app''s door: refused; '; end;
  begin perform 1 from public.campaign_calendars; bad := bad + 1; out := out || 'TIM READING THE KEYS WAS ALLOWED; '; exception when others then out := out || 'tim reading the keys: refused; '; end;
  if coalesce((position(k1 in public.agent_timeline_get(pa)::text) = 0), false) then out := out || 'the key is not in the timeline his screens read; '; else bad := bad + 1; out := out || 'THE KEY IS NOT IN THE TIMELINE HIS SCREENS READ IS WRONG; '; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true); execute 'set local role service_role';
  j := public.campaign_calendar_read(k1);
  if coalesce((j = j2 and j::text like '%Rb first open home, moved%'), false) then out := out || 'the key gives exactly what the seller''s own timeline gives; '; else bad := bad + 1; out := out || 'THE KEY GIVES EXACTLY WHAT THE SELLER''S OWN TIMELINE GIVES IS WRONG; '; end if;
  if coalesce((j::text not like '%Rb my own step%' and j::text not like '%Rb the deck%' and j::text not like '%Rb extra%' and position(k1 in j::text) = 0), false) then out := out || 'nothing hidden, no shot list, no package, and not the key itself; '; else bad := bad + 1; out := out || 'NOTHING HIDDEN, NO SHOT LIST, NO PACKAGE, AND NOT THE KEY ITSELF IS WRONG; '; end if;
  if coalesce((public.campaign_calendar_read(null) is null and public.campaign_calendar_read('') is null and public.campaign_calendar_read(repeat('A', 43)) is null and public.campaign_calendar_read(lower(k1)) is null), false) then out := out || 'not a key, or not the right one: nothing; '; else bad := bad + 1; out := out || 'NOT A KEY, OR NOT THE RIGHT ONE: NOTHING IS WRONG; '; end if;
  begin perform 1 from public.campaign_calendars; bad := bad + 1; out := out || 'THE SERVICE ROLE READING THE KEYS WAS ALLOWED; '; exception when others then out := out || 'the service role reading the keys: refused; '; end;
  execute 'reset role';
  update public.timeline_steps set hidden = true where timeline_id = t and title = 'Rb first open home, moved';
  execute 'set local role service_role';
  if coalesce((public.campaign_calendar_read(k1)::text not like '%Rb first open home, moved%'), false) then out := out || 'a step he hides goes from the calendar; '; else bad := bad + 1; out := out || 'A STEP HE HIDES GOES FROM THE CALENDAR IS WRONG; '; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  k2 := public.agent_campaign_calendar_new(t)->>'calendar';
  if coalesce((k2 ~ '^[A-Za-z0-9_-]{43}$' and k2 <> k1 and public.agent_campaign_show(pa)->>'calendar' = k2), false) then out := out || 'he can make a new link; '; else bad := bad + 1; out := out || 'HE CAN MAKE A NEW LINK IS WRONG; '; end if;
  perform public.agent_campaign_share(t, true);
  if coalesce((public.agent_campaign_show(pa)->>'calendar' = k2), false) then out := out || 'sharing what is already shared leaves the link alone; '; else bad := bad + 1; out := out || 'SHARING WHAT IS ALREADY SHARED LEAVES THE LINK ALONE IS WRONG; '; end if;
  execute 'reset role';
  execute 'set local role service_role';
  if coalesce((public.campaign_calendar_read(k1) is null and public.campaign_calendar_read(k2) is not null), false) then out := out || 'and the old one stops at once; '; else bad := bad + 1; out := out || 'AND THE OLD ONE STOPS AT ONCE IS WRONG; '; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, false);
  execute 'reset role';
  execute 'set local role service_role';
  if coalesce((public.campaign_calendar_read(k2) is null), false) then out := out || 'stop sharing: the link stops; '; else bad := bad + 1; out := out || 'STOP SHARING: THE LINK STOPS IS WRONG; '; end if;
  execute 'reset role';
  if coalesce(((select count(*) from public.campaign_calendars) = 0), false) then out := out || 'and nothing of it is kept; '; else bad := bad + 1; out := out || 'AND NOTHING OF IT IS KEPT IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, true); k3 := public.agent_campaign_show(pa)->>'calendar';
  execute 'reset role';
  execute 'set local role service_role';
  if coalesce((k3 not in (k1, k2) and public.campaign_calendar_read(k1) is null and public.campaign_calendar_read(k2) is null and public.campaign_calendar_read(k3) is not null), false) then out := out || 'shared again: a new link, and the old ones stay dead; '; else bad := bad + 1; out := out || 'SHARED AGAIN: A NEW LINK, AND THE OLD ONES STAY DEAD IS WRONG; '; end if;
  execute 'reset role';
  if coalesce((not exists (select 1 from public.property_events e where e.property_id = pa and (position(k1 in e.detail::text) > 0 or position(k2 in e.detail::text) > 0 or position(k3 in e.detail::text) > 0)) and (select count(*) from public.property_events where property_id = pa and kind = 'campaign_calendar_new') = 1), false) then out := out || 'a new link is noted once, and no key is in the history; '; else bad := bad + 1; out := out || 'A NEW LINK IS NOTED ONCE, AND NO KEY IS IN THE HISTORY IS WRONG; '; end if;
  -- an owner taken off the file: the link everyone had stops at once, and Tim is told once
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  if coalesce((public.agent_campaign_show(pa)->'tim'->'link_off_at' = 'null'::jsonb), false) then out := out || 'nobody has been taken off yet; '; else bad := bad + 1; out := out || 'NOBODY HAS BEEN TAKEN OFF YET IS WRONG; '; end if;
  update public.property_people set phone = '021 000 000', legal_name = 'Rb Bea Rbowner-Smith' where property_id = pa and email = 'rb-bea@example.com';
  update public.property_people set email = 'rb-bea2@example.com' where property_id = pa and email = 'rb-bea@example.com'; update public.property_people set email = 'rb-bea@example.com' where property_id = pa and email = 'rb-bea2@example.com';
  if coalesce((public.agent_campaign_show(pa)->>'calendar' = k3), false) then out := out || 'a corrected name, phone or email leaves the link alone; '; else bad := bad + 1; out := out || 'A CORRECTED NAME, PHONE OR EMAIL LEAVES THE LINK ALONE IS WRONG; '; end if;
  update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com';
  j := public.agent_campaign_show(pa); k2 := j->>'calendar';
  if coalesce((k2 is not null and k2 <> k3 and j->'tim'->>'link_off_at' is not null and (select b->>'link_off_at' is not null from jsonb_array_elements(public.agent_timelines_brief(array[pa])) b)), false) then out := out || 'taken off: a new link, and tim''s page and his home say so; '; else bad := bad + 1; out := out || 'TAKEN OFF: A NEW LINK, AND TIM''S PAGE AND HIS HOME SAY SO IS WRONG; '; end if;
  execute 'reset role'; execute 'set local role service_role';
  if coalesce((public.campaign_calendar_read(k3) is null and public.campaign_calendar_read(k2) is not null), false) then out := out || 'the link she had opens nothing from that moment; '; else bad := bad + 1; out := out || 'THE LINK SHE HAD OPENS NOTHING FROM THAT MOMENT IS WRONG; '; end if;
  execute 'reset role';
  if coalesce(((select count(*) from public.property_events where property_id = pa and kind = 'campaign_calendar_new' and detail->>'why' = 'owner_off' and position(k2 in detail::text) = 0) = 1), false) then out := out || 'noted in the history, without the key; '; else bad := bad + 1; out := out || 'NOTED IN THE HISTORY, WITHOUT THE KEY IS WRONG; '; end if;
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  begin perform public.vendor_campaign_read(pa); bad := bad + 1; out := out || 'SOMEONE TAKEN OFF OPENING THE PAGE WAS ALLOWED; '; exception when others then out := out || 'someone taken off opening the page: refused; '; end; begin perform public.agent_campaign_calendar_told(t); bad := bad + 1; out := out || 'A SELLER CLEARING TIM''S NOTE WAS ALLOWED; '; exception when others then out := out || 'a seller clearing tim''s note: refused; '; end;
  execute 'reset role'; perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  if coalesce((public.vendor_campaign_read(pa)->>'calendar' = k2 and position('link_off_at' in public.vendor_campaign_read(pa)::text) = 0), false) then out := out || 'the others find the new one on their page; '; else bad := bad + 1; out := out || 'THE OTHERS FIND THE NEW ONE ON THEIR PAGE IS WRONG; '; end if;
  execute 'reset role'; perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_calendar_told(t);
  if coalesce((public.agent_campaign_show(pa)->'tim'->'link_off_at' = 'null'::jsonb and public.agent_campaign_show(pa)->>'calendar' = k2), false) then out := out || 'told: the note goes and the link stays; '; else bad := bad + 1; out := out || 'TOLD: THE NOTE GOES AND THE LINK STAYS IS WRONG; '; end if;
  update public.property_people set role = 'owner' where property_id = pa and email = 'rb-bea@example.com';
  if coalesce((public.agent_campaign_show(pa)->>'calendar' = k2), false) then out := out || 'putting her back changes nothing; '; else bad := bad + 1; out := out || 'PUTTING HER BACK CHANGES NOTHING IS WRONG; '; end if;
  delete from public.property_people where property_id = pa and email = 'rb-bea@example.com';
  execute 'reset role';
  k3 := public.agent_campaign_show(pa)->>'calendar'; if coalesce((k3 <> k2), false) then out := out || 'deleted instead of set aside: the same; '; else bad := bad + 1; out := out || 'DELETED INSTEAD OF SET ASIDE: THE SAME IS WRONG; '; end if;
  -- a home that is sold on: the next round of owners never opens the last one's
  perform public.timeline_start(pb, 'rb'); select id into tb from public.property_timelines where property_id = pb and closed_at is null;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(tb, true); k1 := public.agent_campaign_show(pb)->>'calendar';
  execute 'reset role';
  if coalesce((k1 <> k3 and public.campaign_calendar_read(k1)->>'property_id' = pb::text and public.campaign_calendar_read(k3)->>'property_id' = pa::text), false) then out := out || 'each home has its own link; '; else bad := bad + 1; out := out || 'EACH HOME HAS ITS OWN LINK IS WRONG; '; end if;
  update public.property_timelines set closed_at = now() where id = tb;
  if coalesce((public.campaign_calendar_read(k1) is null), false) then out := out || 'a closed round''s link opens nothing; '; else bad := bad + 1; out := out || 'A CLOSED ROUND''S LINK OPENS NOTHING IS WRONG; '; end if;

  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, false);
  execute 'reset role';
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  begin perform public.vendor_campaign_read(pa); bad := bad + 1; out := out || 'A SELLER ONCE IT IS NO LONGER SHARED WAS ALLOWED; '; exception when others then out := out || 'a seller once it is no longer shared: refused; '; end;
  execute 'reset role';

  -- with the jobs ahead of it: 092's kinds of event are still allowed, and 096's list of what goes with a removed file names a package
  if coalesce(((select bool_and(position('''' || k || '''' in pg_get_constraintdef(kc.oid)) > 0) from pg_constraint kc, unnest(array['shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed', 'expiry_done']) k
    where kc.conrelid = 'public.appraisal_events'::regclass and kc.conname = 'appraisal_events_kind_check')), false) then out := out || 'every kind of appraisal event is allowed, the sharing ones too; '; else bad := bad + 1; out := out || 'EVERY KIND OF APPRAISAL EVENT IS ALLOWED, THE SHARING ONES TOO IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 3 Rbcampaign Street, Rbvale') returning id into rid; perform public.timeline_start(rid, 'rb'); select id into tm from public.property_timelines where property_id = rid and closed_at is null;
  j := public.property_goes_with(rid); if coalesce((position('marketing package' in j::text) = 0), false) then out := out || 'no package chosen: none on the list of what goes with a removed file; '; else bad := bad + 1; out := out || 'NO PACKAGE CHOSEN: NONE ON THE LIST OF WHAT GOES WITH A REMOVED FILE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  j2 := public.agent_campaign_package(tm, '{"pkg":"rb","items":{"rb_one":1}}', null);
  execute 'reset role';
  j2 := public.property_goes_with(rid); if coalesce((j2->'goes' @> '[{"key":"package","n":1,"text":"1 marketing package"}]' and j2->>'seen' <> j->>'seen' and public.property_remove_block(rid) = ''), false) then out := out || 'a chosen package is on the list, and the file can still be removed; '; else bad := bad + 1; out := out || 'A CHOSEN PACKAGE IS ON THE LIST, AND THE FILE CAN STILL BE REMOVED IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated'; perform public.agent_campaign_share(tm, true); execute 'reset role';
  if coalesce((public.property_remove_block(rid) <> ''), false) then out := out || 'a campaign that was shared keeps its file; '; else bad := bad + 1; out := out || 'A CAMPAIGN THAT WAS SHARED KEEPS ITS FILE IS WRONG; '; end if;

  -- 097: two doubled homes joined. The person who comes across keeps the day their row was made, and still never sees the shot list an earlier
  -- owner of the home kept gave; and a package chosen on the one that goes is said on both sides before he taps
  select * into c from rb_dbl where k = 'before'; if coalesce((public.agent_campaign_show(c.keep)->'tim'->>'buyers_before' = 'true'), false) then out := out || 'homes joined before 098 went on: the earlier owner''s shot list is held from who came across; '; else bad := bad + 1; out := out || 'HOMES JOINED BEFORE 098 WENT ON: THE EARLIER OWNER''S SHOT LIST IS HELD FROM WHO CAME ACROSS IS WRONG; '; end if;
  select * into c from rb_dbl where k = 'after'; select id into tw from public.property_timelines where property_id = c.go and closed_at is null;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_buyers_ok((select id from public.property_timelines where property_id = c.keep and closed_at is null), true); perform public.agent_campaign_package(tw, '{"pkg":"rb","items":{"rb_one":1}}', null);
  j := public.agent_double_get('home', c.keep, c.go); j2 := case when j->'a'->>'id' = c.keep::text then j->'a' else j->'b' end;
  if coalesce((j->>'state' = 'ready' and (case when j->'a'->>'id' = c.keep::text then j->'b' else j->'a' end)->'lines' ? 'Marketing package' and not (j2->'lines' ? 'Marketing package') and j2->'keep'->'stays' ? 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.'), false) then out := out || 'a doubled home''s package is on its side, and he is told it stays behind; '; else bad := bad + 1; out := out || 'A DOUBLED HOME''S PACKAGE IS ON ITS SIDE, AND HE IS TOLD IT STAYS BEHIND IS WRONG; '; end if;
  j := public.agent_home_double_join(c.keep, c.go, j->>'seen');
  execute 'reset role';
  if coalesce((j->>'state' = 'joined' and (select property_id = c.keep and role = 'owner' and created_at < now() - interval '8 days' from public.property_people where id = c.who)), false) then out := out || 'joined, and the person comes across as an owner with their old date; '; else bad := bad + 1; out := out || 'JOINED, AND THE PERSON COMES ACROSS AS AN OWNER WITH THEIR OLD DATE IS WRONG; '; end if;
  j := public.agent_campaign_show(c.keep); if coalesce((j->'shots' = '[]' and j->'tim'->>'buyers_before' = 'true' and j->'tim'->>'buyers_ok' = 'false'), false) then out := out || 'and the earlier owner''s shot list is held from them, whatever he had said before they came; '; else bad := bad + 1; out := out || 'AND THE EARLIER OWNER''S SHOT LIST IS HELD FROM THEM, WHATEVER HE HAD SAID BEFORE THEY CAME IS WRONG; '; end if;
  perform public.agent_campaign_buyers_ok(c.tl, true); if coalesce((jsonb_array_length(public.agent_campaign_show(c.keep)->'shots') = 1), false) then out := out || 'until he says it is right for them; '; else bad := bad + 1; out := out || 'UNTIL HE SAYS IT IS RIGHT FOR THEM IS WRONG; '; end if;
  -- already shared, so an owner is brought in as a contact: held all the same, and once made an owner
  select * into c from rb_dbl where k = 'shared'; perform public.agent_campaign_buyers_ok(c.tl, true); perform public.agent_campaign_share(c.tl, true);
  j := public.agent_home_double_join(c.keep, c.go, public.agent_double_get('home', c.keep, c.go)->>'seen');
  if coalesce((j->>'state' = 'joined' and (select property_id = c.keep and role = 'contact' from public.property_people where id = c.who) and public.agent_campaign_show(c.keep)->'shots' = '[]'), false) then out := out || 'an owner brought in as a contact to a campaign already shared: the shot list is held again; '; else bad := bad + 1; out := out || 'AN OWNER BROUGHT IN AS A CONTACT TO A CAMPAIGN ALREADY SHARED: THE SHOT LIST IS HELD AGAIN IS WRONG; '; end if;
  update public.property_people set role = 'owner' where id = c.who; if coalesce((public.agent_campaign_show(c.keep)->'shots' = '[]'), false) then out := out || 'and once made an owner; '; else bad := bad + 1; out := out || 'AND ONCE MADE AN OWNER IS WRONG; '; end if;
  select * into c from rb_dbl where k = 'nobody'; j := public.agent_home_double_join(c.keep, c.go, public.agent_double_get('home', c.keep, c.go)->>'seen');
  if coalesce((j->>'state' = 'joined' and jsonb_array_length(public.agent_campaign_show(c.keep)->'shots') = 1), false) then out := out || 'a plan made with nobody on the file isn''t an earlier owner''s, whoever comes across; '; else bad := bad + 1; out := out || 'A PLAN MADE WITH NOBODY ON THE FILE ISN''T AN EARLIER OWNER''S, WHOEVER COMES ACROSS IS WRONG; '; end if;

  raise exception 'ROLLBACK % wrong. %', bad, out;
end $t$;
