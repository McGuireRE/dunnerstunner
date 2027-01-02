-- Rollback test for migration 139 (the shorter list of questions, every one his to change). tests/short-rollback.js puts the migration and its undo inside the block, so one statement applies
-- them, runs the checks and then raises, which undoes it all. Needs 128, 134 and 138. Invented homes, people and figures only; no email is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; s jsonb; f jsonb; old_set jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; aid2 uuid; aid3 uuid; sid uuid; sid2 uuid; u uuid; agent text; owner1 text;
  b_sets text; b_views text; b_snaps text; b_ans text; b_pri text; b_signup jsonb; b_funcs text; b_rest text; b_acl text; b_bank text; old_read jsonb; note constant text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  changed constant text[] := array['ask_set', 'ask_face', 'ask_problem', 'ask_answer', 'ask_defaults', 'agent_ask_defaults_save', 'agent_ask_save', 'ask_gate_put', 'vendor_ask_gate', 'vendor_appraisal_read'];
  fresh constant text[] := array['ask_std2', 'ask_choices', 'ask_set2', 'ask_up', 'ask_face2'];
begin
  select id into u from auth.users order by id limit 1; if u is null then u := '00000000-0000-4000-8000-0000000000e4'; insert into auth.users (id, email) values (u, 'rb-u1@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u, 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  -- one sent before this, and a draft with the longer list as its own
  insert into public.properties (address) values ('9 Rbshort Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbshort Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  old_set := public.ask_set('{"mode":"must"}'); old_set := public.ask_set(old_set - 'qs' || jsonb_build_object('qs', (select jsonb_agg(case when e->>'key' = 'pri_urge' then e || '{"known":{"pick":"I want to sell","note":"RB said so"}}' when e->>'key' in ('pri_by', 'pri_date') then e || '{"off":true}' else e end order by i) from jsonb_array_elements(old_set->'qs') with ordinality as a(e, i))));
  perform public.agent_ask_save(aid, old_set); j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections, asks) select pid, 'RB draft', address, prepared_for, 'draft', prepared_on, setup, fields, sections, old_set from public.appraisal_views where id = aid returning id into aid2;
  perform set_config('request.jwt.claims', owner1, true); old_read := public.vendor_priorities_read(sid); perform set_config('request.jwt.claims', '', true);
  select coalesce(md5(string_agg(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, '|' order by v.id)), '') into b_sets from public.appraisal_views v where v.asks is not null;
  select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) into b_views from public.appraisal_views v; select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) into b_snaps from public.appraisal_snapshots v;
  select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') into b_ans from public.qa_answers v; select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') into b_pri from public.appraisal_priorities v;
  select jsonb_agg(to_jsonb(q) order by q.id) into b_signup from public.signup_settings q; select md5(string_agg(to_jsonb(v)::text, '|' order by v.key)) into b_bank from public.qa_questions v;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(p.oid::text || coalesce(p.proacl::text, ''), ',' order by p.oid) into b_acl from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (changed);
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_rest from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (changed);

-- 139: the appraisal's questions boiled down, and every one his to change (Tim, 2 January 2027: "they need to be boiled down", "select or deselect every single one", "assign the
-- questions to whichever button i choose", "customize questions", and "assign questions to the opening of the appraisal"; "yes, build it" 2:17pm). The rules are onboarding/src/asks-core.js's
-- (v 2 there), and tests/asks-short-local.js compares the two. Notes: APPRAISAL-QUESTIONS-PLAN.md.
-- No table, no column and no row changes. A set of questions says which kind it is: v 1 is the 24 of 31 December, v 2 the 12 (and two kept switched off). Every set written before this is v 1
-- and is asked, answered and saved exactly as it was: every appraisal already sent, and a draft with questions of its own until he taps "Use the shorter list".
-- His default questions are read as v 2 from now on (ask_up brings his own words, choices and questions along), so an appraisal that follows them has the shorter list. The row itself is only
-- written when he next changes one, and keeps what was there beside it (was), for the undo.
-- New: ask_std2, ask_choices, ask_set2, ask_up, ask_face2, none of them open to anyone. Each function already there gets only its new line, checked first.
-- Needs 128, 134 and 138. Goes on BEFORE the page. A page opened before it can't save over the shorter list: it is told to reload.
set local lock_timeout = '5s';

-- the new question's name, so an answer has somewhere to go
insert into public.qa_questions (key, text, kind, grp, position, vendor_visible) values ('pri_o_offer', 'What have they suggested so far, on price, marketing and how to sell?', 'text', 'priorities', 858, true) on conflict (key) do nothing;

create function public.ask_std2() returns jsonb language sql immutable set search_path = public as $f$ select '[
  {"lead":"So that I can shape everything around what matters to you...","choices":[{"t":"Settling an estate","d":"","n":"go","m":true},{"t":"Upsizing","d":"","n":"go","m":true},{"t":"Downsizing","d":"","n":"go","m":true},{"t":"Relocating for work","d":"","n":"go","m":true},{"t":"Relocating for lifestyle","d":"","n":"go","m":true},{"t":"Reducing debt","d":"","n":"go","m":true},{"t":"Realising an investment","d":"","n":"go","m":true}],"other":true,"off":false,"must":false,"counts":"motivation","again":"","key":"pri_goal","gate":"price","text":"what''s your main goal in selling?","type":"choice"},
  {"lead":"I''ll get the most the market has to offer, but to ensure I understand your situation...","choices":[],"other":false,"off":false,"must":false,"counts":"price","again":"","key":"pri_hand","gate":"price","text":"how much do you need in the hand for your next step, and what does it need to cover?","type":"money"},
  {"lead":"If we could design a campaign that fits your plans now...","choices":[{"t":"Yes","d":"","n":"go","m":false},{"t":"Not today","d":"","n":"later","m":false}],"other":false,"off":false,"must":false,"counts":"none","again":"If we could agree on a fair fee...","key":"pri_close","gate":"price","text":"are you comfortable signing an agreement to list today?","type":"choice","link":{"lead":"So that we can plan the day...","text":"if it all looks right, are you ready to sign with Tim that day?"}},
  {"lead":"So that I can customise the campaign to fit your plans...","choices":[],"other":false,"off":false,"must":false,"counts":"time","again":"","key":"pri_date","gate":"campaign","text":"is there a date you need to be sold by, and what happens if it passes?","type":"date"},
  {"lead":"So that I can set the right pace, and understand exactly what you want...","choices":[{"t":"It has to be sold","d":"The decision is out of my hands, and there''s a deadline I can''t move.","n":"go","m":true},{"t":"I have to sell","d":"Something has changed, like a job in another city or a separation.","n":"go","m":true},{"t":"I need to sell","d":"The property no longer suits. It''s too much to look after, the stairs are getting harder, I don''t feel settled here, or there''s an estate to finalise.","n":"go","m":true},{"t":"I want to sell","d":"There''s something better for us, like more room or being closer to the beach.","n":"go","m":false},{"t":"I feel like selling","d":"I''m ready for a change of area, or just a change.","n":"go","m":false},{"t":"I''m open to selling","d":"If the right buyer came along with the right price.","n":"go","m":false}],"other":false,"off":false,"must":false,"counts":"motivation","again":"","key":"pri_urge","gate":"campaign","text":"which of these sounds most like you?","type":"choice"},
  {"lead":"So that I know how to guide you when offers come in...","choices":[{"t":"Take it, if it still gets me to my next step","d":"","n":"go","m":true},{"t":"Talk it through before deciding","d":"","n":"go","m":true},{"t":"Wait for another buyer","d":"","n":"go","m":false},{"t":"Stay where I am","d":"","n":"go","m":false}],"other":false,"off":false,"must":false,"counts":"price","again":"","key":"pri_under","gate":"campaign","text":"if the best offer was a little under what you''d hoped, what would you most likely do?","type":"choice"},
  {"lead":"So that we start in the right place...","choices":[{"t":"Several buyers competing for it","d":"","n":"go","m":false},{"t":"A higher price, and time to wait for one buyer","d":"","n":"go","m":false}],"other":false,"off":true,"must":false,"counts":"none","again":"","key":"pri_start","gate":"campaign","text":"what would you rather see in the first two weeks?","type":"choice"},
  {"lead":"So that you have everything you need to compare...","choices":[{"t":"Yes, all of them","d":"","n":"go","m":false},{"t":"Still one or two to go","d":"","n":"others","m":false},{"t":"I''m only talking to you","d":"","n":"skip","m":false}],"other":false,"off":false,"must":false,"counts":"none","again":"","key":"pri_met_all","gate":"fee","text":"have you had appraisals from all the agents you intend to?","type":"choice"},
  {"lead":"So that I understand what matters to you in an agent...","choices":[],"other":false,"off":false,"must":false,"counts":"none","again":"","key":"pri_preferred","gate":"fee","text":"if all agents charged the same, who would be your pick?","type":"text"},
  {"lead":"So that everyone hears the same thing...","choices":[],"other":false,"off":false,"must":false,"counts":"none","again":"","key":"pri_here","gate":"fee","text":"who''s here today?","type":"who","link":{"lead":"So that everyone hears the same thing...","text":"who''s deciding, and can they all be there?"}},
  {"lead":"","choices":[],"other":false,"off":false,"must":false,"counts":"none","again":"","key":"pri_o_offer","gate":"others","text":"What have they suggested so far, on price, marketing and how to sell?","type":"text"},
  {"lead":"","choices":[],"other":false,"off":false,"must":false,"counts":"none","again":"","key":"pri_o_liked","gate":"others","text":"What did you like, and what hasn''t been covered?","type":"text"},
  {"lead":"","choices":[],"other":false,"off":false,"must":false,"counts":"none","again":"","key":"pri_o_fair","gate":"others","text":"What do you think is a fair fee to do the job properly?","type":"text"},
  {"lead":"","choices":[{"t":"Today","d":"","n":"go","m":false},{"t":"This week","d":"","n":"go","m":false},{"t":"In the next two weeks","d":"","n":"go","m":false},{"t":"Not sure yet","d":"","n":"go","m":false}],"other":false,"off":true,"must":false,"counts":"none","again":"","key":"pri_o_decide","gate":"others","text":"When do you plan to decide?","type":"choice"}
]'::jsonb $f$;

-- the choices as they are kept: no blanks, no repeats, at most 12. n: where one leads (only when they tap one). m: it meets its corner of his triangle
create function public.ask_choices(p jsonb, kind text) returns jsonb language plpgsql immutable set search_path = public as $f$
declare x jsonb; t text; d text; ts text[] := '{}'; ch jsonb := '[]'::jsonb; ob boolean;
begin
  if jsonb_typeof(p) is distinct from 'array' then return ch; end if;
  for x in select e from jsonb_array_elements(p) with ordinality as a(e, i) order by i loop
    ob := jsonb_typeof(x) = 'object'; t := public.ap_one(case when ob then x->'t' else x end); d := public.ap_one(case when ob then x->'d' end);
    if t <> '' and length(t) <= 80 and cardinality(ts) < 12 and not (t = any(ts)) then
      ts := ts || t; ch := ch || jsonb_build_array(jsonb_build_object('t', t, 'd', case when length(d) <= 200 then d else '' end,
        'n', case when kind = 'choice' and ob and jsonb_typeof(x->'n') = 'string' and x->>'n' in ('go', 'skip', 'others', 'later') then x->>'n' else 'go' end, 'm', ob and x->'m' is not distinct from 'true'::jsonb));
    end if;
  end loop;
  return ch;
end $f$;

-- a v 2 set made whole: the same rule as ASK.clean2
create function public.ask_set2(p jsonb) returns jsonb language plpgsql immutable set search_path = public as $f$
declare std constant jsonb := public.ask_std2(); gates constant text[] := array['open', 'price', 'campaign', 'fee', 'others']; q jsonb; s jsonb; n jsonb; ch jsonb; k text; ld text; tx text; ag text; ty text; pick text; note text; md text; dm jsonb; seen text[] := '{}'; body jsonb := '[]'::jsonb; cnt int := 0; who boolean := false; gt boolean;
begin
  md := case when jsonb_typeof(p->'mode') = 'string' and p->>'mode' in ('must', 'skip', 'none') then p->>'mode' else 'skip' end; dm := to_jsonb(md = 'must');
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('v', 2, 'mode', md, 'qs', (select jsonb_agg(e || jsonb_build_object('must', dm) order by i) from jsonb_array_elements(std) with ordinality as a(e, i))); end if;
  for q in select e from jsonb_array_elements(p->'qs') with ordinality as a(e, i) order by i loop
    exit when cnt >= 40;
    continue when jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(q->'key') is distinct from 'string';
    k := q->>'key'; continue when k = any(seen); s := null;
    select e into s from jsonb_array_elements(std) e where e->>'key' = k;
    ld := public.ap_one(q->'lead'); tx := public.ap_one(q->'text'); ag := public.ap_one(q->'again'); gt := coalesce(jsonb_typeof(q->'gate') = 'string' and q->>'gate' = any(gates), false);
    continue when s is null and not (k ~ '^pri_c_[a-z0-9]{6,12}$' and gt and tx <> '' and length(tx) <= 300);
    n := coalesce(s, jsonb_build_object('key', k, 'gate', q->'gate', 'lead', '', 'text', '', 'type', 'text', 'choices', '[]'::jsonb, 'other', false, 'off', false, 'must', false, 'counts', 'none', 'again', ''));
    if gt then n := n || jsonb_build_object('gate', q->'gate'); end if;
    if ld <> '' and length(ld) <= 200 then n := n || jsonb_build_object('lead', ld); end if;
    if tx <> '' and length(tx) <= 300 then n := n || jsonb_build_object('text', tx); end if;
    if ag <> '' and length(ag) <= 200 then n := n || jsonb_build_object('again', ag); end if;
    ty := case when jsonb_typeof(q->'type') = 'string' and q->>'type' in ('text', 'choice', 'many', 'date', 'money', 'who') then q->>'type' else n->>'type' end;
    if ty = 'who' then if who then ty := 'text'; elsif n->>'gate' = 'others' then n := n || '{"gate":"fee"}'::jsonb; end if; who := true; end if;   -- that page can't ask it
    if ty in ('choice', 'many') then
      ch := public.ask_choices(q->'choices', ty); if jsonb_array_length(ch) >= 2 then n := n || jsonb_build_object('choices', ch); elsif s is null or jsonb_array_length(s->'choices') < 2 then ty := 'text'; end if;
    end if;
    if ty not in ('choice', 'many') then n := n || '{"choices":[]}'::jsonb; end if;
    n := n || jsonb_build_object('type', ty, 'other', ty = 'choice' and q->'other' is not distinct from 'true'::jsonb, 'off', q->'off' is not distinct from 'true'::jsonb, 'must', case when jsonb_typeof(q->'must') = 'boolean' then q->'must' else dm end);
    if s ? 'link' then
      ld := public.ap_one(case when jsonb_typeof(q->'link') = 'object' then q->'link'->'lead' end); tx := public.ap_one(case when jsonb_typeof(q->'link') = 'object' then q->'link'->'text' end);
      n := n || jsonb_build_object('link', jsonb_build_object('lead', case when ld <> '' and length(ld) <= 200 then ld else s->'link'->>'lead' end, 'text', case when tx <> '' and length(tx) <= 300 then tx else s->'link'->>'text' end));
    end if;
    if jsonb_typeof(q->'known') = 'object' then
      pick := case when ty = 'choice' and jsonb_typeof(q->'known'->'pick') = 'string' and exists (select 1 from jsonb_array_elements(n->'choices') c where c->>'t' = q->'known'->>'pick') then q->'known'->>'pick' else '' end;
      note := public.ap_one(q->'known'->'note'); if length(note) > 300 then note := ''; end if;
      if pick <> '' or note <> '' then n := n || jsonb_build_object('known', jsonb_build_object('pick', pick, 'note', note)); end if;
    end if;
    seen := seen || k; cnt := cnt + 1; body := body || jsonb_build_array(n);
  end loop;
  body := body || coalesce((select jsonb_agg(e || jsonb_build_object('off', true, 'must', dm) || case when who and e->>'type' = 'who' then '{"type":"text"}'::jsonb else '{}'::jsonb end order by i) from jsonb_array_elements(std) with ordinality as a(e, i) where not (e->>'key' = any(seen))), '[]'::jsonb);
  if md <> 'none' then select case bool_and(e->'must' = 'true'::jsonb) when true then 'must' when false then 'skip' else md end into md from jsonb_array_elements(body) e where e->'off' = 'false'::jsonb; end if;
  return jsonb_build_object('v', 2, 'mode', md, 'qs', body);
end $f$;

-- a v 1 set as v 2: the same rule as ASK.shorter
create function public.ask_up(p jsonb) returns jsonb language plpgsql immutable set search_path = public as $f$
declare s jsonb; n jsonb; a jsonb; w jsonb; x jsonb; spoke jsonb; qs jsonb := '[]'::jsonb; k text; g text; pick text; note text; ons int; allk boolean;
  f constant jsonb := '{"pri_hand":["pri_hand","pri_cover"],"pri_close":["pri_close","pri_o_sign"],"pri_date":["pri_date","pri_by"],"pri_met_all":["pri_met_all","pri_spoke"],"pri_o_offer":["pri_o_price","pri_o_marketing","pri_o_campaign"],"pri_o_liked":["pri_o_liked","pri_o_thought","pri_o_missed"],"pri_o_fair":["pri_o_fair","pri_o_cheap"]}';
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_set2(p); end if;
  s := public.ask_set(p);
  foreach g in array array['price', 'campaign', 'fee', 'others'] loop
    for n in select e from jsonb_array_elements(public.ask_std2()) with ordinality as z(e, i) where e->>'gate' = g order by i loop
      k := n->>'key'; a := null; w := null; spoke := null;
      select e into a from jsonb_array_elements(s->'qs') e where e->>'key' = k; select e into w from jsonb_array_elements(public.ask_std()) e where e->>'key' = k;
      if a is not null then
        if a->'lead' <> w->'lead' then n := n || jsonb_build_object('lead', a->'lead'); end if; if a->'text' <> w->'text' then n := n || jsonb_build_object('text', a->'text'); end if;
        if a->'locked' = 'false'::jsonb and a->'type' = n->'type' and jsonb_array_length(a->'choices') > 0 and a->'choices' <> w->'choices' then
          n := n || jsonb_build_object('choices', (select jsonb_agg(c || jsonb_build_object('n', 'go', 'm', a->>'counts' <> 'none' and i <= (a->>'meets')::int) order by i) from jsonb_array_elements(a->'choices') with ordinality as z(c, i))); end if;
      end if;
      select count(*), coalesce(bool_and(e ? 'known'), false) into ons, allk from jsonb_array_elements(s->'qs') e where e->'off' = 'false'::jsonb and coalesce(f->k, jsonb_build_array(k)) ? (e->>'key');
      n := n || jsonb_build_object('off', k = 'pri_o_decide' or ons = 0, 'must', exists (select 1 from jsonb_array_elements(s->'qs') e where e->'off' = 'false'::jsonb and e->'must' is not distinct from 'true'::jsonb and coalesce(f->k, jsonb_build_array(k)) ? (e->>'key')));
      if k = 'pri_met_all' then select e into spoke from jsonb_array_elements(s->'qs') e where e->>'key' = 'pri_spoke'; end if;
      if spoke->'off' = 'false'::jsonb and spoke->'known'->>'pick' = 'No' then n := n || jsonb_build_object('known', jsonb_build_object('pick', 'I''m only talking to you', 'note', spoke->'known'->'note'));
      elsif k in ('pri_met_all', 'pri_close') then
        if a ? 'known' then n := n || jsonb_build_object('known', (a->'known') || case when k = 'pri_met_all' and a->'known'->>'pick' = 'Yes' then '{"pick":"Yes, all of them"}'::jsonb else '{}'::jsonb end); end if;
      elsif ons > 0 and allk then
        pick := case when exists (select 1 from jsonb_array_elements(n->'choices') c where c->>'t' = a->'known'->>'pick') then a->'known'->>'pick' else '' end;
        select left(coalesce(string_agg(v.t, '. ' order by z.o, v.o), ''), 300) into note from jsonb_array_elements_text(coalesce(f->k, jsonb_build_array(k))) with ordinality as z(key, o) join jsonb_array_elements(s->'qs') e on e->>'key' = z.key and e->'off' = 'false'::jsonb
          cross join lateral (values (1, case when e->>'key' = k and pick <> '' then '' else e->'known'->>'pick' end), (2, e->'known'->>'note')) v(o, t) where v.t <> '';
        n := n || jsonb_build_object('known', jsonb_build_object('pick', pick, 'note', note));
      end if;
      qs := qs || jsonb_build_array(n);
    end loop;
    for x in select e from jsonb_array_elements(s->'qs') with ordinality as z(e, i) where e->>'key' ~ '^pri_c_' and e->>'gate' = g order by i loop
      qs := qs || jsonb_build_array((x - array['step', 'meets', 'locked', 'tim', 'keep', 'when']) || jsonb_build_object('choices', (select coalesce(jsonb_agg(c || '{"n":"go","m":false}'::jsonb order by i), '[]'::jsonb) from jsonb_array_elements(x->'choices') with ordinality as z(c, i))));
    end loop;
  end loop;
  return public.ask_set2(jsonb_build_object('v', 2, 'mode', s->'mode', 'qs', qs));
end $f$;

-- what is asked of a v 2 set, and all a seller is ever given: the same rule as ASK.face2
create function public.ask_face2(p jsonb, p_tim boolean) returns jsonb language plpgsql immutable set search_path = public as $f$
declare s constant jsonb := public.ask_set2(p); q jsonb; o jsonb; nx text; n text; on1 jsonb; qs jsonb := '[]'::jsonb; who jsonb := '[]'::jsonb; sign jsonb := '[]'::jsonb; gone text[] := '{}'; still boolean := false; st int := 0; lat boolean;
begin
  if s->>'mode' = 'none' then return jsonb_build_object('v', 2, 'mode', 'none', 'still', false, 'qs', '[]'::jsonb); end if;
  select coalesce(jsonb_agg(e order by z), '[]'::jsonb) into on1 from jsonb_array_elements(s->'qs') with ordinality as a(e, z) where e->'off' = 'false'::jsonb;
  for q in select e from jsonb_array_elements(on1) with ordinality as a(e, z) order by z loop
    if q->>'gate' = 'others' then st := greatest(st, case q->>'key' when 'pri_o_liked' then 1 when 'pri_o_fair' then 2 when 'pri_o_decide' then 2 else 0 end); end if;
    continue when q->>'key' = any(gone);
    -- what "Then skip the next question" skips: the one straight after it in his list, on or off. Never who's here, or signing (ASK.skipsTo)
    nx := ''; if q->>'type' = 'choice' and q->'choices' @> '[{"n":"skip"}]'::jsonb then
      nx := coalesce((select case when x.e->'off' = 'false'::jsonb and x.e->>'type' <> 'who' and not (x.e->>'type' = 'choice' and x.e->'choices' @> '[{"n":"later"}]'::jsonb) then x.e->>'key' else '' end
        from jsonb_array_elements(s->'qs') with ordinality as x(e, z), jsonb_array_elements(s->'qs') with ordinality as me(e, z) where me.e->'key' = q->'key' and x.z > me.z and x.e->'gate' = q->'gate' order by x.z limit 1), ''); end if;
    n := case when q ? 'known' then coalesce((select c->>'n' from jsonb_array_elements(q->'choices') c where q->>'type' = 'choice' and c->>'t' = q->'known'->>'pick'), 'go') else '' end;
    if n = 'skip' and nx <> '' then gone := gone || nx; end if; if n = 'others' then still := true; end if;
    continue when q ? 'known' and n <> 'later';
    lat := q->>'type' = 'choice' and q->'choices' @> '[{"n":"later"}]'::jsonb;
    o := jsonb_build_object('key', q->'key', 'gate', q->'gate', 'step', case when q->>'gate' = 'others' then st else 0 end, 'lead', q->'lead', 'text', q->'text', 'type', q->'type', 'choices', (select coalesce(jsonb_agg(c - 'm' order by z), '[]'::jsonb) from jsonb_array_elements(q->'choices') with ordinality as a(c, z)),
      'other', q->'other', 'must', q->'must', 'again', q->'again', 'skips', nx, 'keep', q->>'type' = 'who');
    if n = 'later' then o := o || jsonb_build_object('gate', 'fee', 'step', 0, 'lead', case when q->>'again' <> '' then q->'again' else q->'lead' end); end if;
    if not coalesce(p_tim, false) and (q->>'type' = 'who' or (q->>'key' = 'pri_close' and lat)) then
      o := o || '{"gate":"fee","step":0,"keep":true}'::jsonb || coalesce(q->'link', '{}'::jsonb); if q->>'type' = 'who' then who := who || jsonb_build_array(o); else sign := sign || jsonb_build_array(o); end if;
    else qs := qs || jsonb_build_array(o); end if;
  end loop;
  return jsonb_build_object('v', 2, 'mode', s->'mode', 'still', still, 'qs', qs || who || sign);
end $f$;

-- his defaults are the shorter list, and every function already there learns which kind of set it has
create or replace function public.ask_defaults() returns jsonb language sql stable security definer set search_path = public as $f$ select public.ask_up((select asks from public.signup_settings where id)) $f$;
do $x$
declare r record; d text; f text;
begin
  for r in select * from (values
    ('public.ask_set(jsonb)', '5e62ff8063882c6e859bfb9e01c2e15f', $b$md text; dm jsonb;
begin$b$, $a$md text; dm jsonb;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_set2(p); end if;   -- 139$a$),
    ('public.ask_face(jsonb,boolean)', 'f1bc72ae10dc7926eee9a280de6c7876', $b$none boolean;
begin$b$, $a$none boolean;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_face2(p, p_tim); end if;   -- 139$a$),
    ('public.ask_problem(jsonb)', 'aa2f543e607e1914d60dd4c81a84610f', $b$select q->'lead' as x union all select q->'text'$b$, $a$select q->'lead' as x union all select q->'again' union all select q->'link'->'lead' union all select q->'link'->'text' union all select q->'text'$a$),
    ('public.ask_answer(jsonb,jsonb)', '0e5d802c6e8ed0f0a3bf97ed3b68ea97', $b$n numeric;
begin$b$, $a$n numeric; m text;
begin$a$),
    ('public.ask_answer(jsonb,jsonb)', '', $b$then o := o || jsonb_build_object('choice', c); elsif q->'other'$b$, $a$then o := o || jsonb_build_object('choice', c);
      if v->>'was' <> c and exists (select 1 from jsonb_array_elements(q->'choices') e where e->'t' = v->'was') then o := o || jsonb_build_object('was', v->'was'); end if;   -- 139: what they said the first time
    elsif q->'other'$a$),
    ('public.ask_answer(jsonb,jsonb)', '', $b$'FM999,999,999')); end if;
    end if;$b$, $a$'FM999,999,999')); end if;
    end if;
    m := left(case when jsonb_typeof(v->'more') = 'string' then btrim(v->>'more', E' \t\n\r') else '' end, 1900);   -- 139: a few words beside the figure
    if m <> '' then o := o || jsonb_build_object('more', m, 'text', coalesce(o->>'text' || '. ', '') || m); end if;$a$),
    ('public.agent_ask_defaults_save(jsonb)', '58fc39e2b11bc67149c734c5e48c75a3', $b$bad := public.ask_problem(p);$b$, $a$if p->'v' is distinct from '2'::jsonb then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  bad := public.ask_problem(p);$a$),
    ('public.agent_ask_defaults_save(jsonb)', '', $b$set asks = s, updated_by$b$, $a$set asks = s || jsonb_build_object('was', case when asks->'v' = '2'::jsonb then coalesce(asks->'was', '{}'::jsonb) else asks end), updated_by$a$),
    ('public.agent_ask_save(uuid,jsonb)', '28c207233a52789362c0aecc72fe79a9', $b$  update public.appraisal_views set asks = p where$b$, $a$  if p is not null and p->'v' is distinct from '2'::jsonb and (v.asks is null or v.asks->'v' = '2'::jsonb) then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  update public.appraisal_views set asks = p where$a$),
    ('public.ask_gate_put(uuid,jsonb)', 'df1f08af2bc608f31a798f97f6900ca0', $b$if gt in ('price', 'campaign',$b$, $a$if gt in ('open', 'price', 'campaign',$a$),
    ('public.vendor_ask_gate(uuid,jsonb)', '5df2d83046d34caacc39f6f9ba6f7348', $b$not in ('price', 'campaign', 'others')$b$, $a$not in ('open', 'price', 'campaign', 'others')$a$)
    , ('public.vendor_appraisal_read(uuid,integer)', 'd8f9e4e8ed93d31d8b69e238805db7c3', $b$    'role', role, 'earlier', early,   -- 092$b$, $a$    -- 139: only whether something is asked before page one, so that page isn't shown first. A seller's own copy only
    'asks_open', role = 'seller' and public.ask_look(s) and exists (select 1 from public.appraisal_views v, jsonb_array_elements(public.ask_face(public.ask_for(v), false)->'qs') q where v.id = s.appraisal_id and q->>'gate' = 'open'),
    'role', role, 'earlier', early,   -- 092$a$)
  ) as z(fn, was, a, b) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '% has changed since 139 was written. Bring its new lines in first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.a, '')) <> length(r.a) then raise exception '139: a line of % isn''t where it was: %', r.fn, left(r.a, 60); end if;
    execute replace(d, r.a, r.b);
  end loop;
  foreach f in array array['ask_std2()', 'ask_choices(jsonb,text)', 'ask_set2(jsonb)', 'ask_up(jsonb)', 'ask_face2(jsonb,boolean)'] loop execute format('revoke all on function public.%s from public, anon, authenticated', f); end loop;
end $x$;

  -- ── what it leaves alone ──
  if coalesce(( b_views = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) from public.appraisal_views v) and b_snaps = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) from public.appraisal_snapshots v)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal and no sent copy changed'); end if;
  if coalesce(( b_ans = (select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') from public.qa_answers v) and b_pri = (select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') from public.appraisal_priorities v)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no answer and no record of one changed'); end if;
  if coalesce(( b_signup = (select jsonb_agg(to_jsonb(q) order by q.id) from public.signup_settings q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his settings stay as they were'); end if;
  if coalesce(( b_sets = (select coalesce(md5(string_agg(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, '|' order by v.id)), '') from public.appraisal_views v where v.asks is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every appraisal with questions of its own asks exactly what it did'); end if;
  if coalesce(( b_rest = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (changed || fresh))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only the ten functions changed'); end if;
  if coalesce(( (select count(*) = 5 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (fresh))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the new ones are for the database only'); end if;
  if coalesce(( b_acl = (select string_agg(p.oid::text || coalesce(p.proacl::text, ''), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (changed)) and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (changed) and p.proname <> 'vendor_appraisal_read' and (has_function_privilege('anon', p.oid, 'execute') or (p.proname like 'ask\_%' and has_function_privilege('authenticated', p.oid, 'execute'))))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nobody new can call the ten'); end if;
  if coalesce(( not exists (select 1 from jsonb_array_elements(public.ask_std2()) e where e->>'type' <> 'who' and not exists (select 1 from public.qa_questions q where q.key = e->>'key'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every question on the shorter list is in the bank'); end if;

  begin   -- all of this is undone before the undo is tried
    -- ── the copy sent before ──
    perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_priorities_read(sid) = old_read), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the copy sent before reads the same to its seller'); end if;
    perform public.vendor_priorities_save(sid, 'pri_goal', '{"choice":"Downsizing"}'); if coalesce(( public.vendor_priorities_read(sid)->'answers'->'pri_goal'->>'choice' = 'Downsizing'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and takes an answer'); end if;

    -- ── his defaults ──
    perform set_config('request.jwt.claims', agent, true); s := public.agent_ask_defaults();
    if coalesce(( s->'v' = '2' and (select count(*) >= 14 and count(*) = count(distinct e->>'key') and count(*) filter (where e ? 'locked' or e ? 'known') = 0 from jsonb_array_elements(s->'qs') e)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his defaults are the shorter list, each question once'); end if;
    update public.signup_settings set asks = '{}' where id; s := public.agent_ask_defaults(); if coalesce(( (select count(*) filter (where e->'off' = 'false') = 12 and count(*) = 14 from jsonb_array_elements(s->'qs') e) and s = public.ask_set2('{}')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('untouched, twelve are asked and two are off'); end if;
    update public.signup_settings set asks = old_set - 'qs' || jsonb_build_object('qs', (select jsonb_agg(e - 'known' order by i) from jsonb_array_elements(old_set->'qs') with ordinality as a(e, i)) || '[{"key":"pri_c_rbrbrb1","gate":"price","lead":"RB","text":"RB his own?","type":"text"}]') where id; s := public.agent_ask_defaults();
    if coalesce(( (select bool_and(e->'must' = 'true' or e->'off' = 'true' or e->>'type' = 'who') from jsonb_array_elements(s->'qs') e) and s->'qs' @> '[{"key":"pri_date","off":true},{"key":"pri_c_rbrbrb1","gate":"price","text":"RB his own?"}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he had set up comes along'); end if;
    begin execute  format('select public.agent_ask_defaults_save(%L)', public.ask_set('{}')); bad := bad || E'\n' || upper('a page opened before this can''t save the longer list over it') || ' WAS ALLOWED'; exception when others then if position('Reload it first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a page opened before this can''t save the longer list over it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
    s := jsonb_set(s, '{qs}', (select jsonb_agg(case when e->>'key' = 'pri_urge' then e || '{"gate":"open","must":true}' when e->>'key' = 'pri_goal' then e || '{"type":"text","text":"RB what matters?"}' when e->>'key' in ('pri_here', 'pri_close') then e || '{"off":true}' when e->>'key' = 'pri_under' then e || '{"gate":"price","known":{"pick":"","note":"RB private"}}' else e end order by i) from jsonb_array_elements(s->'qs') with ordinality as a(e, i)));
    f := public.agent_ask_defaults_save(s); if coalesce(( f = public.agent_ask_defaults() and f->'qs' @> '[{"key":"pri_urge","gate":"open","must":true},{"key":"pri_goal","type":"text","text":"RB what matters?","choices":[]},{"key":"pri_here","off":true},{"key":"pri_close","off":true},{"key":"pri_under","gate":"price"}]' and f::text not like '%RB private%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('any question can be moved, switched off and changed'); end if;
    if coalesce(( (select asks->'was'->'v' = '1' and asks->'was' @> '{"qs":[{"key":"pri_c_rbrbrb1"}]}' from public.signup_settings where id) and not (f ? 'was')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the longer list he had is kept beside it, and nobody is told'); end if;
    perform public.agent_ask_defaults_save(f); if coalesce(( (select asks->'was'->'v' = '1' from public.signup_settings where id)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and still is after another save'); end if;
    begin execute  format('select public.agent_ask_defaults_save(%L)', jsonb_set(f, '{qs,0,again}', '"Call 021 123 4567"')); bad := bad || E'\n' || upper('a phone number in the line said when it is asked again') || ' WAS ALLOWED'; exception when others then if position('can''t hold a link' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a phone number in the line said when it is asked again') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_ask_defaults_save(%L)', jsonb_set(f, '{qs,0,link}', '{"lead":"rb@example.com","text":"RB?"}')); bad := bad || E'\n' || upper('or in the words on a seller''s own link') || ' WAS ALLOWED'; exception when others then if position('can''t hold a link' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('or in the words on a seller''s own link') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

    -- ── a draft of its own from before, and one that follows his defaults ──
    if coalesce(( public.agent_ask_read(aid2)->'face' = public.ask_face(old_set, true) and not (public.agent_ask_read(aid2)->'face' ? 'v')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft with the longer list keeps it'); end if;
    f := public.agent_ask_save(aid2, public.ask_up(old_set)); if coalesce(( f->'v' = '2' and f->'qs' @> '[{"key":"pri_urge","known":{"pick":"I want to sell","note":"RB said so"}},{"key":"pri_date","off":true}]' and public.agent_ask_read(aid2)->'face'->'v' = '2'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('until he takes the shorter one, with what he knew'); end if;
    begin execute  format('select public.agent_ask_save(%L, %L)', aid2, old_set); bad := bad || E'\n' || upper('and no going back from an old page') || ' WAS ALLOWED'; exception when others then if position('Reload it first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and no going back from an old page') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
    insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB two', address, prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid3;
    f := public.agent_ask_read(aid3)->'face'; if coalesce(( f = public.ask_face(public.agent_ask_defaults(), true) and f->'qs' @> '[{"key":"pri_urge","gate":"open","must":true}]' and not f->'qs' @> '[{"key":"pri_here"}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft follows his defaults'); end if;
    perform public.agent_ask_save(aid3, public.ask_set2('{"v":2}')); perform public.agent_ask_gate(aid3, '{"gate":"open","skipped":["pri_urge"]}'); if coalesce(( public.agent_ask_read(aid3)->'gates'->'open'->'skipped' = '["pri_urge"]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the opening is a place of its own'); end if;
    perform public.agent_ask_answer(aid3, 'pri_hand', '{"amount":350000,"more":" For the next deposit "}'); if coalesce(( public.agent_ask_read(aid3)->'answers'->'pri_hand' @> '{"amount":350000,"more":"For the next deposit","text":"$350,000. For the next deposit"}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a figure, and a few words'); end if;
    perform public.agent_ask_answer(aid3, 'pri_close', '{"choice":"Yes","was":"Not today"}'); if coalesce(( public.agent_ask_read(aid3)->'answers'->'pri_close' @> '{"choice":"Yes","was":"Not today"}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('asked again, both answers are kept'); end if;
    perform public.agent_ask_answer(aid3, 'pri_o_offer', '{"text":"RB about the same"}'); if coalesce(( public.agent_ask_read(aid3)->'answers'->'pri_o_offer'->>'text' = 'RB about the same'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the new question takes an answer'); end if;
    begin execute  format('select public.agent_ask_answer(%L, %L, %L)', aid3, 'pri_here', '{"text":"RB"}'); bad := bad || E'\n' || upper('who''s here is never an answer') || ' WAS ALLOWED'; exception when others then if position('isn''t on this appraisal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('who''s here is never an answer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

    -- ── sent ──
    j := public.agent_appraisal_send(aid3, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid2 := (j->>'snapshot_id')::uuid;
    perform set_config('request.jwt.claims', owner1, true); j := public.vendor_priorities_read(sid2); f := j->'asks';
    if coalesce(( f->'v' = '2' and f::text not like '%counts%' and f::text not like '%"m"%' and f->'qs' @> '[{"key":"pri_close","gate":"fee","keep":true},{"key":"pri_here","gate":"fee","keep":true}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller is given the shorter list, and nothing of what counts'); end if;
    if coalesce(( public.vendor_appraisal_read(sid2)->'asks_open' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing is asked before their page one'); end if;
    perform public.vendor_ask_gate(sid2, '{"gate":"open","skipped":[]}'); if coalesce(( public.vendor_priorities_read(sid2)->'gates' ? 'open'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their opening is on record'); end if;
    perform public.vendor_priorities_save(sid2, 'pri_met_all', '{"choice":"I''m only talking to you"}'); if coalesce(( public.vendor_priorities_read(sid2)->'answers'->'pri_met_all'->>'choice' = 'I''m only talking to you'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their answer is kept'); end if;
    begin execute  format('select public.vendor_priorities_save(%L, %L, %L)', sid2, 'pri_close', '{"choice":"Yes"}'); bad := bad || E'\n' || upper('signing is asked at the button, and not kept as an answer') || ' WAS ALLOWED'; exception when others then if position('isn''t on this appraisal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signing is asked at the button, and not kept as an answer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
    if coalesce(( (public.vendor_fee_ask(sid2, '{"v":2,"ready":true,"everyone":true}')->>'yes')::boolean and public.vendor_fee_ask(sid2, '{"v":2}') is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the agreement''s button still asks for him'); end if;
    perform set_config('request.jwt.claims', agent, true); begin execute  format('select public.agent_ask_save(%L, %L)', aid3, public.ask_set2('{"v":2}')); bad := bad || E'\n' || upper('a sent one stays as it is') || ' WAS ALLOWED'; exception when others then if position('has been sent' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a sent one stays as it is') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
    j := public.agent_appraisal_new_version(aid3); if coalesce(( (select asks = public.ask_set2('{"v":2}') and status = 'draft' from public.appraisal_views where id = (j->>'appraisal_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an updated version starts with the same questions'); end if;
    perform public.agent_ask_save((j->>'appraisal_id')::uuid, jsonb_set(public.ask_set2('{"v":2}'), '{qs,0,gate}', '"open"')); j := public.agent_appraisal_send((j->>'appraisal_id')::uuid, array['rb-owner@example.com'], 'Your appraisal: RB', note);
    perform set_config('request.jwt.claims', owner1, true); f := public.vendor_appraisal_read((j->>'snapshot_id')::uuid); if coalesce(( f->'asks_open' = 'true' and f::text not like '%"counts"%' and not (f ? 'asks')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with a question at the opening, their page is told only that there is one'); end if; perform set_config('request.jwt.claims', agent, true);
    j := public.agent_appraisal_new_version(aid); if coalesce(( (select asks = old_set from public.appraisal_views where id = (j->>'appraisal_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and one of an older copy with the older ones'); end if;
    perform set_config('request.jwt.claims', '', true); begin execute $u139$-- Undoes 139: back to the 24 questions of 128 and 134. Put the old page back FIRST, then reload every device Tim has it open on
-- (a page still open from 139 would save a shorter list that the older rule reads as the longer one), then run this; before 138's, 134's or 128's undo, if those go too.
-- It stops if an appraisal, sent or not, holds the shorter list: the old page can't ask it, and a sent copy is never changed. Before the first one is sent, tap "Go back to your defaults" on a
-- draft to take it off. His defaults go back to the questions he had before. Answers already given stay on file.
set local lock_timeout = '5s';
do $x$
declare r record; d text; n int;
begin
  select count(*) into n from public.appraisal_views where asks->'v' = '2'::jsonb;
  if n > 0 then raise exception '139 undo: % appraisal(s) hold the shorter list, so the old page couldn''t ask their questions. Leave 139 on', n; end if;
  update public.signup_settings set asks = coalesce(asks->'was', '{}'::jsonb) where id and asks->'v' = '2'::jsonb;
  for r in select * from (values
    ('public.vendor_appraisal_read(uuid,integer)', '44da7dfa7abf1b08898bf3aacedde55d', 'd8f9e4e8ed93d31d8b69e238805db7c3', $b$    -- 139: only whether something is asked before page one, so that page isn't shown first. A seller's own copy only
    'asks_open', role = 'seller' and public.ask_look(s) and exists (select 1 from public.appraisal_views v, jsonb_array_elements(public.ask_face(public.ask_for(v), false)->'qs') q where v.id = s.appraisal_id and q->>'gate' = 'open'),
    'role', role, 'earlier', early,   -- 092$b$, $a$    'role', role, 'earlier', early,   -- 092$a$),
    ('public.vendor_ask_gate(uuid,jsonb)', 'e6c781316026ba5586b9ed71ee201880', '5df2d83046d34caacc39f6f9ba6f7348', $b$not in ('open', 'price', 'campaign', 'others')$b$, $a$not in ('price', 'campaign', 'others')$a$),
    ('public.ask_gate_put(uuid,jsonb)', 'db77a2ec076af59b441becc1f1215a2c', 'df1f08af2bc608f31a798f97f6900ca0', $b$if gt in ('open', 'price', 'campaign',$b$, $a$if gt in ('price', 'campaign',$a$),
    ('public.agent_ask_save(uuid,jsonb)', 'a82f2031cd6de9ff66f650df7ffec772', '28c207233a52789362c0aecc72fe79a9', $b$  if p is not null and p->'v' is distinct from '2'::jsonb and (v.asks is null or v.asks->'v' = '2'::jsonb) then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  update public.appraisal_views set asks = p where$b$, $a$  update public.appraisal_views set asks = p where$a$),
    ('public.agent_ask_defaults_save(jsonb)', '5ac511695dd1f02765f62c53fe869209', '', $b$set asks = s || jsonb_build_object('was', case when asks->'v' = '2'::jsonb then coalesce(asks->'was', '{}'::jsonb) else asks end), updated_by$b$, $a$set asks = s, updated_by$a$),
    ('public.agent_ask_defaults_save(jsonb)', '', '58fc39e2b11bc67149c734c5e48c75a3', $b$if p->'v' is distinct from '2'::jsonb then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  bad := public.ask_problem(p);$b$, $a$bad := public.ask_problem(p);$a$),
    ('public.ask_answer(jsonb,jsonb)', '285dd58695e31c924daf4c45784d1f52', '', $b$'FM999,999,999')); end if;
    end if;
    m := left(case when jsonb_typeof(v->'more') = 'string' then btrim(v->>'more', E' \t\n\r') else '' end, 1900);   -- 139: a few words beside the figure
    if m <> '' then o := o || jsonb_build_object('more', m, 'text', coalesce(o->>'text' || '. ', '') || m); end if;$b$, $a$'FM999,999,999')); end if;
    end if;$a$),
    ('public.ask_answer(jsonb,jsonb)', '', '', $b$then o := o || jsonb_build_object('choice', c);
      if v->>'was' <> c and exists (select 1 from jsonb_array_elements(q->'choices') e where e->'t' = v->'was') then o := o || jsonb_build_object('was', v->'was'); end if;   -- 139: what they said the first time
    elsif q->'other'$b$, $a$then o := o || jsonb_build_object('choice', c); elsif q->'other'$a$),
    ('public.ask_answer(jsonb,jsonb)', '', '0e5d802c6e8ed0f0a3bf97ed3b68ea97', $b$n numeric; m text;
begin$b$, $a$n numeric;
begin$a$),
    ('public.ask_problem(jsonb)', '5be98b2e2230680c941306340f98f23f', 'aa2f543e607e1914d60dd4c81a84610f', $b$select q->'lead' as x union all select q->'again' union all select q->'link'->'lead' union all select q->'link'->'text' union all select q->'text'$b$, $a$select q->'lead' as x union all select q->'text'$a$),
    ('public.ask_face(jsonb,boolean)', '8cc2b28c13b459488216af51f79e034b', 'f1bc72ae10dc7926eee9a280de6c7876', $b$none boolean;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_face2(p, p_tim); end if;   -- 139$b$, $a$none boolean;
begin$a$),
    ('public.ask_set(jsonb)', '5e6714981b0a2676ab9c5bb665716cd1', '5e62ff8063882c6e859bfb9e01c2e15f', $b$md text; dm jsonb;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_set2(p); end if;   -- 139$b$, $a$md text; dm jsonb;
begin$a$)
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '139 undo: % has changed since. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '139 undo: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '139 undo: % did not come back as it was', r.fn; end if;
  end loop;
end $x$;
create or replace function public.ask_defaults() returns jsonb language sql stable security definer set search_path = public as $f$ select public.ask_set((select asks from public.signup_settings where id)) $f$;
drop function public.ask_face2(jsonb, boolean); drop function public.ask_up(jsonb); drop function public.ask_set2(jsonb); drop function public.ask_choices(jsonb, text); drop function public.ask_std2();
delete from public.qa_questions q where key = 'pri_o_offer' and not exists (select 1 from public.qa_answers a where a.question_key = q.key);$u139$; bad := bad || ' | the undo went ahead with the shorter list sent'; exception when others then if coalesce(( sqlerrm like '139 undo: % appraisal(s) hold the shorter list%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the undo stops once one has been sent'); end if; end;
    raise exception 'RB inner';
  exception when others then if sqlerrm <> 'RB inner' then bad := bad || ' | stopped: ' || sqlerrm; end if; end;

  -- ── and back ──
  perform set_config('request.jwt.claims', agent, true); perform public.agent_ask_defaults_save(public.agent_ask_defaults()); perform set_config('request.jwt.claims', '', true);
  execute $u139$-- Undoes 139: back to the 24 questions of 128 and 134. Put the old page back FIRST, then reload every device Tim has it open on
-- (a page still open from 139 would save a shorter list that the older rule reads as the longer one), then run this; before 138's, 134's or 128's undo, if those go too.
-- It stops if an appraisal, sent or not, holds the shorter list: the old page can't ask it, and a sent copy is never changed. Before the first one is sent, tap "Go back to your defaults" on a
-- draft to take it off. His defaults go back to the questions he had before. Answers already given stay on file.
set local lock_timeout = '5s';
do $x$
declare r record; d text; n int;
begin
  select count(*) into n from public.appraisal_views where asks->'v' = '2'::jsonb;
  if n > 0 then raise exception '139 undo: % appraisal(s) hold the shorter list, so the old page couldn''t ask their questions. Leave 139 on', n; end if;
  update public.signup_settings set asks = coalesce(asks->'was', '{}'::jsonb) where id and asks->'v' = '2'::jsonb;
  for r in select * from (values
    ('public.vendor_appraisal_read(uuid,integer)', '44da7dfa7abf1b08898bf3aacedde55d', 'd8f9e4e8ed93d31d8b69e238805db7c3', $b$    -- 139: only whether something is asked before page one, so that page isn't shown first. A seller's own copy only
    'asks_open', role = 'seller' and public.ask_look(s) and exists (select 1 from public.appraisal_views v, jsonb_array_elements(public.ask_face(public.ask_for(v), false)->'qs') q where v.id = s.appraisal_id and q->>'gate' = 'open'),
    'role', role, 'earlier', early,   -- 092$b$, $a$    'role', role, 'earlier', early,   -- 092$a$),
    ('public.vendor_ask_gate(uuid,jsonb)', 'e6c781316026ba5586b9ed71ee201880', '5df2d83046d34caacc39f6f9ba6f7348', $b$not in ('open', 'price', 'campaign', 'others')$b$, $a$not in ('price', 'campaign', 'others')$a$),
    ('public.ask_gate_put(uuid,jsonb)', 'db77a2ec076af59b441becc1f1215a2c', 'df1f08af2bc608f31a798f97f6900ca0', $b$if gt in ('open', 'price', 'campaign',$b$, $a$if gt in ('price', 'campaign',$a$),
    ('public.agent_ask_save(uuid,jsonb)', 'a82f2031cd6de9ff66f650df7ffec772', '28c207233a52789362c0aecc72fe79a9', $b$  if p is not null and p->'v' is distinct from '2'::jsonb and (v.asks is null or v.asks->'v' = '2'::jsonb) then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  update public.appraisal_views set asks = p where$b$, $a$  update public.appraisal_views set asks = p where$a$),
    ('public.agent_ask_defaults_save(jsonb)', '5ac511695dd1f02765f62c53fe869209', '', $b$set asks = s || jsonb_build_object('was', case when asks->'v' = '2'::jsonb then coalesce(asks->'was', '{}'::jsonb) else asks end), updated_by$b$, $a$set asks = s, updated_by$a$),
    ('public.agent_ask_defaults_save(jsonb)', '', '58fc39e2b11bc67149c734c5e48c75a3', $b$if p->'v' is distinct from '2'::jsonb then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  bad := public.ask_problem(p);$b$, $a$bad := public.ask_problem(p);$a$),
    ('public.ask_answer(jsonb,jsonb)', '285dd58695e31c924daf4c45784d1f52', '', $b$'FM999,999,999')); end if;
    end if;
    m := left(case when jsonb_typeof(v->'more') = 'string' then btrim(v->>'more', E' \t\n\r') else '' end, 1900);   -- 139: a few words beside the figure
    if m <> '' then o := o || jsonb_build_object('more', m, 'text', coalesce(o->>'text' || '. ', '') || m); end if;$b$, $a$'FM999,999,999')); end if;
    end if;$a$),
    ('public.ask_answer(jsonb,jsonb)', '', '', $b$then o := o || jsonb_build_object('choice', c);
      if v->>'was' <> c and exists (select 1 from jsonb_array_elements(q->'choices') e where e->'t' = v->'was') then o := o || jsonb_build_object('was', v->'was'); end if;   -- 139: what they said the first time
    elsif q->'other'$b$, $a$then o := o || jsonb_build_object('choice', c); elsif q->'other'$a$),
    ('public.ask_answer(jsonb,jsonb)', '', '0e5d802c6e8ed0f0a3bf97ed3b68ea97', $b$n numeric; m text;
begin$b$, $a$n numeric;
begin$a$),
    ('public.ask_problem(jsonb)', '5be98b2e2230680c941306340f98f23f', 'aa2f543e607e1914d60dd4c81a84610f', $b$select q->'lead' as x union all select q->'again' union all select q->'link'->'lead' union all select q->'link'->'text' union all select q->'text'$b$, $a$select q->'lead' as x union all select q->'text'$a$),
    ('public.ask_face(jsonb,boolean)', '8cc2b28c13b459488216af51f79e034b', 'f1bc72ae10dc7926eee9a280de6c7876', $b$none boolean;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_face2(p, p_tim); end if;   -- 139$b$, $a$none boolean;
begin$a$),
    ('public.ask_set(jsonb)', '5e6714981b0a2676ab9c5bb665716cd1', '5e62ff8063882c6e859bfb9e01c2e15f', $b$md text; dm jsonb;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_set2(p); end if;   -- 139$b$, $a$md text; dm jsonb;
begin$a$)
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '139 undo: % has changed since. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '139 undo: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '139 undo: % did not come back as it was', r.fn; end if;
  end loop;
end $x$;
create or replace function public.ask_defaults() returns jsonb language sql stable security definer set search_path = public as $f$ select public.ask_set((select asks from public.signup_settings where id)) $f$;
drop function public.ask_face2(jsonb, boolean); drop function public.ask_up(jsonb); drop function public.ask_set2(jsonb); drop function public.ask_choices(jsonb, text); drop function public.ask_std2();
delete from public.qa_questions q where key = 'pri_o_offer' and not exists (select 1 from public.qa_answers a where a.question_key = q.key);$u139$;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undone, every function is as it was'); end if;
  if coalesce(( (select jsonb_agg(e->'asks') from jsonb_array_elements(b_signup) e) = (select jsonb_agg(to_jsonb(q)->'asks' order by q.id) from public.signup_settings q) and b_bank = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.key)) from public.qa_questions v)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his defaults are what they were'); end if;
  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
