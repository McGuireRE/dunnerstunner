-- Rollback test for migration 128 (the questions between an appraisal's pages). tests/asks-rollback.js puts the migration (and 127, if it isn't on yet) and the undo inside
-- the block, so one statement applies them, runs the checks and then raises, which undoes it all. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; s jsonb; f jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid0 uuid; a2 uuid; chain uuid; sid uuid; sid0 uuid; rid uuid; n int; u uuid[]; k text; fset jsonb;
  agent text; owner1 text; owner2 text; stranger text; b_snaps text; b_views text; b_pri text; b_ans text; b_ev text; b_set text; b_funcs text; copy0 text; note constant text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
begin
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  stranger := replace(owner1, 'rb-owner', 'rb-stranger');
  if position('''look'', 18,' in (select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) > 0 then execute $m127$-- How a page ends (Tim, 31 December 2026: "looks good. for the full appraisals, "Customising Your Campaign" would be a good label for the next step").
-- One number, and nothing else: appraisals sent from here on are sealed at look 19 (they were 18), so the page draws them with the key documents above the
-- next step and the new button. No stored row changes, and a copy already sent keeps its number, so it draws exactly as it was sent.
-- Replaced, checked first: appraisal_snapshot_build (122's text). Undo: 127_page_endings_undo.sql.
-- The page goes live first: it draws 18 and 19 both, but the page before it reads a 19 as the oldest look there is.
set local lock_timeout = '5s';
do $x$ declare d text; a text := '''look'', 18,'; begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '58c55aa80dcd34c74e1542ff3143f363' then
    raise exception 'appraisal_snapshot_build has changed since 127 was written. Bring its new lines in first'; end if;
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '127: appraisal_snapshot_build isn''t as expected'; end if;
  execute replace(d, a, '''look'', 19,');
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '13d5391d2fd0b2cb15f069a27888a4d2' then raise exception '127: appraisal_snapshot_build did not come out as written'; end if;
end $x$;$m127$; end if;
  insert into public.properties (address) values ('9 Rbask Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbask Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'priorities', public.ap_pri_set(null)),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid0;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid0, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', note); sid0 := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_priorities_save(sid0, 'pri_prompt', '{"text":"RB an old answer"}'); f := public.vendor_priorities_read(sid0);
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_pri from public.appraisal_priorities q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_ans from public.qa_answers q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_set from public.signup_settings q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';

-- 128: the questions between an appraisal's pages (Tim, 31 December 2026, "Build it" 5:54pm). Every question leaves the body of the appraisal and pops up
-- from the button to the next page. The rules are onboarding/src/asks-core.js's, and tests/asks-local.js compares the two. Notes: APPRAISAL-QUESTIONS-PLAN.md.
-- Additive. It reuses what is there: the set-up page's one row of his own settings (signup_settings), the appraisal, the row for each person's answers
-- (appraisal_priorities) and the one store of answers (qa_answers). No new table. A copy already sent keeps its look and its own questions.
--   signup_settings.asks          his default questions. {} until he changes one: the standard ones
--   appraisal_views.asks          one appraisal's own questions, with what he knows already. Null: it follows his defaults, until it is sent, when it keeps
--                                 the ones he had that day (appraisal_views_asks). Never sealed, never in a copy, never in a share
--   appraisal_priorities.gates    what was skipped, who was there, ready or not, and a change of mind
--   appraisal_priorities.quote_at, quote_done_at    he owes them a quote, until he ticks it off
-- Needs 127 (look 19) first. Undone, it leaves its columns, so it can go on again. The page goes live first, and draws 18 to 20.
set local lock_timeout = '5s';

alter table public.signup_settings add column if not exists asks jsonb not null default '{}'::jsonb constraint signup_settings_asks_check check (jsonb_typeof(asks) = 'object' and length(asks::text) <= 60000);
alter table public.appraisal_views add column if not exists asks jsonb constraint appraisal_views_asks_check check (asks is null or (jsonb_typeof(asks) = 'object' and length(asks::text) <= 60000));
alter table public.appraisal_priorities add column if not exists gates jsonb not null default '{}'::jsonb constraint appraisal_priorities_gates_check check (jsonb_typeof(gates) = 'object' and length(gates::text) <= 8000),
  add column if not exists quote_at timestamptz, add column if not exists quote_done_at timestamptz;
-- answers given while no owner has an email on file yet: a shared set with nobody's email on it, which only Tim can read
alter table public.appraisal_priorities drop constraint appraisal_priorities_together_ck;
alter table public.appraisal_priorities add constraint appraisal_priorities_together_ck check (together = (email like 'together:%') and (together or cardinality(members) = 0) and cardinality(members) <= 20);

insert into public.qa_questions (key, text, kind, grp, position, vendor_visible) values
  ('pri_goal', 'What''s your main goal in selling?', 'choice', 'priorities', 800, true),
  ('pri_hand', 'How much do you need in the hand for your next step to work?', 'text', 'priorities', 805, true),
  ('pri_cover', 'What does that money need to cover?', 'text', 'priorities', 810, true),
  ('pri_close', 'Are you comfortable signing an agreement to list today?', 'choice', 'priorities', 815, true),
  ('pri_by', 'When do you need to have your property sold by?', 'choice', 'priorities', 820, true),
  ('pri_date', 'Is there a date you''re working toward, and what happens if it passes?', 'text', 'priorities', 825, true),
  ('pri_urge', 'Which of these sounds most like you?', 'choice', 'priorities', 830, true),
  ('pri_under', 'If the best offer was a little under what you''d hoped, what would you most likely do?', 'choice', 'priorities', 835, true),
  ('pri_start', 'What would you rather see in the first two weeks?', 'choice', 'priorities', 840, true),
  ('pri_spoke', 'Have you spoken to any other agents?', 'choice', 'priorities', 845, true),
  ('pri_met_all', 'Have you had appraisals from all the agents you intend to?', 'choice', 'priorities', 850, true),
  ('pri_preferred', 'If all agents charged the same, who would be your pick?', 'text', 'priorities', 855, true),
  ('pri_o_price', 'What price range have the other agents given you?', 'text', 'priorities', 860, true),
  ('pri_o_marketing', 'What have they quoted for marketing?', 'text', 'priorities', 865, true),
  ('pri_o_campaign', 'What sort of campaign did they suggest?', 'text', 'priorities', 870, true),
  ('pri_o_thought', 'What did you think of what they offered?', 'text', 'priorities', 875, true),
  ('pri_o_liked', 'Which of their suggestions did you like?', 'text', 'priorities', 880, true),
  ('pri_o_missed', 'Is there anything you feel hasn''t been covered?', 'text', 'priorities', 885, true),
  ('pri_o_fair', 'What do you think is a fair fee?', 'text', 'priorities', 890, true),
  ('pri_o_cheap', 'What would seem too cheap to do the job properly?', 'text', 'priorities', 895, true),
  ('pri_o_decide', 'When do you plan to decide?', 'choice', 'priorities', 900, true),
  ('pri_o_sign', 'If we could agree on a fair fee, are you comfortable signing an agreement to list today?', 'choice', 'priorities', 905, true)
on conflict (key) do nothing;

create function public.ask_std() returns jsonb language sql immutable set search_path = public as $f$ select '[
  {"step":0,"lead":"So that I can shape everything around what matters to you...","choices":[{"t":"Settling an estate","d":""},{"t":"Upsizing","d":""},{"t":"Downsizing","d":""},{"t":"Relocating for work","d":""},{"t":"Relocating for lifestyle","d":""},{"t":"Reducing debt","d":""},{"t":"Realising an investment","d":""}],"other":true,"off":false,"counts":"motivation","meets":7,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_goal","gate":"price","text":"what''s your main goal in selling?","type":"choice"},
  {"step":0,"lead":"I''ll get the most the market has to offer, but to ensure I understand your situation...","choices":[],"other":false,"off":false,"counts":"price","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_hand","gate":"price","text":"how much do you need in the hand for your next step to work?","type":"money"},
  {"step":0,"lead":"So that we''re working to the right figure...","choices":[{"t":"Repaying the mortgage","d":""},{"t":"The next home","d":""},{"t":"Other debts","d":""},{"t":"Shares for family or an estate","d":""},{"t":"Moving and settling in","d":""},{"t":"Money left over to enjoy","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_cover","gate":"price","text":"what does that money need to cover?","type":"many"},
  {"step":0,"lead":"If we could design a campaign that fits your plans now...","choices":[{"t":"Yes","d":""},{"t":"Not today","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":true,"tim":true,"keep":false,"when":"","key":"pri_close","gate":"price","text":"are you comfortable signing an agreement to list today?","type":"choice"},
  {"step":0,"lead":"So that I can customise the campaign to fit your plans...","choices":[{"t":"As soon as possible","d":""},{"t":"Within three months","d":""},{"t":"Three to six months","d":""},{"t":"Later than that","d":""},{"t":"No set time","d":""}],"other":false,"off":false,"counts":"time","meets":2,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_by","gate":"campaign","text":"when do you need to have your property sold by?","type":"choice"},
  {"step":0,"lead":"So that nothing catches you out along the way...","choices":[],"other":false,"off":false,"counts":"time","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_date","gate":"campaign","text":"is there a date you''re working toward, and what happens if it passes?","type":"date"},
  {"step":0,"lead":"So that I can set the right pace, and understand exactly what you want...","choices":[{"t":"It has to be sold","d":"The decision is out of my hands, and there''s a deadline I can''t move."},{"t":"I have to sell","d":"Something has changed, like a job in another city or a separation."},{"t":"I need to sell","d":"The property no longer suits. It''s too much to look after, the stairs are getting harder, I don''t feel settled here, or there''s an estate to finalise."},{"t":"I want to sell","d":"There''s something better for us, like more room or being closer to the beach."},{"t":"I feel like selling","d":"I''m ready for a change of area, or just a change."},{"t":"I''m open to selling","d":"If the right buyer came along with the right price."}],"other":false,"off":false,"counts":"motivation","meets":3,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_urge","gate":"campaign","text":"which of these sounds most like you?","type":"choice"},
  {"step":0,"lead":"So that I know how to guide you when offers come in...","choices":[{"t":"Take it, if it still gets me to my next step","d":""},{"t":"Talk it through before deciding","d":""},{"t":"Wait for another buyer","d":""},{"t":"Stay where I am","d":""}],"other":false,"off":false,"counts":"price","meets":2,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_under","gate":"campaign","text":"if the best offer was a little under what you''d hoped, what would you most likely do?","type":"choice"},
  {"step":0,"lead":"So that we start in the right place...","choices":[{"t":"Several buyers competing for it","d":""},{"t":"A higher price, and time to wait for one buyer","d":""}],"other":false,"off":true,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_start","gate":"campaign","text":"what would you rather see in the first two weeks?","type":"choice"},
  {"step":0,"lead":"So that I don''t go over what you''ve already covered...","choices":[{"t":"Yes","d":""},{"t":"No","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":true,"tim":false,"keep":false,"when":"","key":"pri_spoke","gate":"fee","text":"have you spoken to any other agents?","type":"choice"},
  {"step":0,"lead":"So that you have everything you need to compare...","choices":[{"t":"Yes","d":""},{"t":"Still one or two to go","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":true,"tim":false,"keep":false,"when":"pri_spoke","key":"pri_met_all","gate":"fee","text":"have you had appraisals from all the agents you intend to?","type":"choice"},
  {"step":0,"lead":"So that I understand what matters to you in an agent...","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"pri_spoke","key":"pri_preferred","gate":"fee","text":"if all agents charged the same, who would be your pick?","type":"text"},
  {"step":0,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_price","gate":"others","text":"What price range have the other agents given you?","type":"text"},
  {"step":0,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_marketing","gate":"others","text":"What have they quoted for marketing?","type":"text"},
  {"step":0,"lead":"","choices":[{"t":"Deadline sale","d":""},{"t":"Auction","d":""},{"t":"Negotiation","d":""},{"t":"A set price","d":""},{"t":"Tender","d":""},{"t":"They didn''t say","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_campaign","gate":"others","text":"What sort of campaign did they suggest?","type":"many"},
  {"step":1,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_thought","gate":"others","text":"What did you think of what they offered?","type":"text"},
  {"step":1,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_liked","gate":"others","text":"Which of their suggestions did you like?","type":"text"},
  {"step":1,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_missed","gate":"others","text":"Is there anything you feel hasn''t been covered?","type":"text"},
  {"step":2,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_fair","gate":"others","text":"What do you think is a fair fee?","type":"text"},
  {"step":2,"lead":"","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_cheap","gate":"others","text":"What would seem too cheap to do the job properly?","type":"text"},
  {"step":2,"lead":"","choices":[{"t":"Today","d":""},{"t":"This week","d":""},{"t":"In the next two weeks","d":""},{"t":"Not sure yet","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":false,"when":"","key":"pri_o_decide","gate":"others","text":"When do you plan to decide?","type":"choice"},
  {"step":2,"lead":"","choices":[{"t":"Yes","d":""},{"t":"Not today","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":true,"tim":true,"keep":false,"when":"","key":"pri_o_sign","gate":"others","text":"If we could agree on a fair fee, are you comfortable signing an agreement to list today?","type":"choice"},
  {"step":0,"lead":"So that everyone hears the same thing...","choices":[],"other":false,"off":false,"counts":"none","meets":1,"locked":false,"tim":false,"keep":true,"when":"","key":"pri_here","gate":"fee","text":"who''s here today?","type":"who","link":{"lead":"So that everyone hears the same thing...","text":"who''s deciding, and can they all be there?"}},
  {"step":0,"lead":"So that we can plan the rest of today...","choices":[{"t":"Yes","d":""},{"t":"Not yet","d":""}],"other":false,"off":false,"counts":"none","meets":1,"locked":true,"tim":false,"keep":true,"when":"","key":"pri_sign","gate":"fee","text":"if it all looks right, are you ready to sign with Tim today?","type":"choice","link":{"lead":"So that we can plan the day...","text":"if it all looks right, are you ready to sign with Tim that day?"}}
]'::jsonb $f$;

-- a set made whole: the same rule as ASK.clean
create function public.ask_set(p jsonb) returns jsonb language plpgsql immutable set search_path = public as $f$
declare std constant jsonb := public.ask_std(); q jsonb; s jsonb; n jsonb; x jsonb; k text; ld text; tx text; t text; d text; ch jsonb; seen text[] := '{}'; ts text[]; body jsonb := '[]'::jsonb; ends jsonb := '{}'::jsonb; cnt int := 0; pick text; note text; md text;
begin
  if jsonb_typeof(p) is distinct from 'object' then p := '{}'::jsonb; end if;
  md := case when p->>'mode' in ('must', 'skip', 'none') and jsonb_typeof(p->'mode') = 'string' then p->>'mode' else 'skip' end;
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('v', 1, 'mode', md, 'qs', std); end if;
  for q in select e from jsonb_array_elements(p->'qs') with ordinality as a(e, i) order by i loop
    exit when cnt >= 40;
    continue when jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(q->'key') is distinct from 'string';
    k := q->>'key'; continue when k = any(seen);
    select e into s from jsonb_array_elements(std) e where e->>'key' = k;
    continue when s is null and not (k ~ '^pri_c_[a-z0-9]{6,12}$' and jsonb_typeof(q->'gate') is not distinct from 'string' and q->>'gate' in ('price', 'campaign', 'fee', 'others'));
    ld := public.ap_one(q->'lead'); tx := public.ap_one(q->'text');
    continue when s is null and (tx = '' or length(tx) > 300);
    n := coalesce(s, jsonb_build_object('key', k, 'gate', q->>'gate', 'step', case when q->>'gate' = 'others' then case when q->'step' in ('0'::jsonb, '1'::jsonb, '2'::jsonb) then q->'step' else '2'::jsonb end else '0'::jsonb end,
      'lead', '', 'text', '', 'type', case when jsonb_typeof(q->'type') = 'string' and q->>'type' in ('text', 'choice', 'many', 'date', 'money') then q->>'type' else 'text' end,
      'choices', '[]'::jsonb, 'other', false, 'off', false, 'counts', 'none', 'meets', 1, 'locked', false, 'tim', false, 'keep', false, 'when', ''));
    if ld <> '' and length(ld) <= 200 then n := n || jsonb_build_object('lead', ld); end if;
    if tx <> '' and length(tx) <= 300 then n := n || jsonb_build_object('text', tx); end if;
    if n->>'type' in ('choice', 'many') and n->'locked' = 'false'::jsonb then
      ch := '[]'::jsonb; ts := '{}';
      if jsonb_typeof(q->'choices') = 'array' then
        for x in select e from jsonb_array_elements(q->'choices') with ordinality as a(e, i) order by i loop
          t := public.ap_one(case when jsonb_typeof(x) = 'object' then x->'t' else x end); d := public.ap_one(case when jsonb_typeof(x) = 'object' then x->'d' end);
          if t <> '' and length(t) <= 80 and cardinality(ts) < 12 and not (t = any(ts)) then ts := ts || t; ch := ch || jsonb_build_array(jsonb_build_object('t', t, 'd', case when length(d) <= 200 then d else '' end)); end if;
        end loop;
      end if;
      if cardinality(ts) >= 2 then n := n || jsonb_build_object('choices', ch); elsif s is null then n := n || '{"type":"text"}'::jsonb; end if;
    end if;
    if s is null then n := n || jsonb_build_object('other', n->>'type' = 'choice' and q->'other' is not distinct from 'true'::jsonb); end if;
    if n->'keep' = 'false'::jsonb then
      n := n || jsonb_build_object('off', q->'off' is not distinct from 'true'::jsonb);
      if jsonb_typeof(q->'known') = 'object' then
        pick := case when n->>'type' = 'choice' and jsonb_typeof(q->'known'->'pick') = 'string' and exists (select 1 from jsonb_array_elements(n->'choices') c where c->>'t' = q->'known'->>'pick') then q->'known'->>'pick' else '' end;
        note := public.ap_one(q->'known'->'note'); if length(note) > 300 then note := ''; end if;
        if pick <> '' or note <> '' then n := n || jsonb_build_object('known', jsonb_build_object('pick', pick, 'note', note)); end if;
      end if;
    end if;
    seen := seen || k; cnt := cnt + 1;
    if n->'keep' = 'true'::jsonb then ends := ends || jsonb_build_object(k, n); else body := body || jsonb_build_array(n); end if;
  end loop;
  body := body || coalesce((select jsonb_agg(e || '{"off":true}'::jsonb order by i) from jsonb_array_elements(std) with ordinality as a(e, i) where e->'keep' = 'false'::jsonb and not (e->>'key' = any(seen))), '[]'::jsonb);
  return jsonb_build_object('v', 1, 'mode', md, 'qs', body || coalesce((select jsonb_agg(coalesce(ends->(e->>'key'), e) order by i) from jsonb_array_elements(std) with ordinality as a(e, i) where e->'keep' = 'true'::jsonb), '[]'::jsonb));
end $f$;

-- what can't go in front of a seller, in Tim's words, or ''
create function public.ask_problem(p jsonb) returns text language sql immutable set search_path = public as $f$
  with w as (select public.ap_one(v.x) as t from jsonb_array_elements(case when jsonb_typeof(p->'qs') = 'array' then p->'qs' else '[]'::jsonb end) q
    cross join lateral (select q->'lead' as x union all select q->'text' union all select c->k from jsonb_array_elements(case when jsonb_typeof(q->'choices') = 'array' then q->'choices' else '[]'::jsonb end) c, unnest(array['t', 'd']) k where jsonb_typeof(c) = 'object') v)
  select coalesce((select case when public.appraisal_contact_problem(t) then 'A question can''t hold a link, a phone number or an email: "' || left(t, 60) || '"' else 'Please write "current condition" rather than "as is"' end
    from w where public.appraisal_contact_problem(t) or t ~* '\mas[[:space:]-]+is\M' limit 1), '')
$f$;

-- what is asked, and all a seller is ever given: the same rule as ASK.face
create function public.ask_face(p jsonb, p_tim boolean) returns jsonb language plpgsql immutable set search_path = public as $f$
declare s constant jsonb := public.ask_set(p); q jsonb; w jsonb; o jsonb; met jsonb; spoke jsonb; clo jsonb; qs jsonb := '[]'::jsonb; none boolean;
begin
  if s->>'mode' = 'none' then return jsonb_build_object('mode', 'none', 'still', false, 'qs', '[]'::jsonb); end if;
  select e into met from jsonb_array_elements(s->'qs') e where e->>'key' = 'pri_met_all'; select e into spoke from jsonb_array_elements(s->'qs') e where e->>'key' = 'pri_spoke'; select e into clo from jsonb_array_elements(s->'qs') e where e->>'key' = 'pri_close';
  none := spoke->'off' = 'false'::jsonb and coalesce(spoke->'known'->>'pick', '') = 'No';
  for q in select e from jsonb_array_elements(s->'qs') with ordinality as a(e, i) order by i loop
    continue when q->'off' = 'true'::jsonb or q ? 'known' or (q->'tim' = 'true'::jsonb and not coalesce(p_tim, false));
    continue when q->>'key' = 'pri_sign' and clo->'off' = 'false'::jsonb and coalesce(clo->'known'->>'pick', '') = 'Yes';
    o := jsonb_build_object('key', q->'key', 'gate', q->'gate', 'step', q->'step', 'lead', q->'lead', 'text', q->'text', 'type', q->'type', 'choices', q->'choices', 'other', q->'other', 'when', q->'when', 'keep', q->'keep');
    if q->>'when' <> '' then
      select e into w from jsonb_array_elements(s->'qs') e where e->>'key' = q->>'when';
      continue when w->'off' = 'false'::jsonb and coalesce(w->'known'->>'pick', '') not in ('', 'Yes');
      if w->'off' = 'true'::jsonb or w ? 'known' then o := o || '{"when":""}'::jsonb; end if;
    end if;
    if q ? 'link' and not coalesce(p_tim, false) and exists (select 1 from jsonb_array_elements(public.ask_std()) e where e->>'key' = q->>'key' and e->>'text' = q->>'text') then o := o || (q->'link'); end if;
    qs := qs || jsonb_build_array(o);
  end loop;
  return jsonb_build_object('mode', s->'mode', 'still', met->'off' = 'false'::jsonb and coalesce(met->'known'->>'pick', '') = 'Still one or two to go' and not none, 'qs', qs);
end $f$;

-- what an answer may hold: the same rule as ASK.answerOf. choice is always words, so everything that reads answers can read it
create function public.ask_answer(q jsonb, v jsonb) returns jsonb language plpgsql immutable set search_path = public as $f$
declare o jsonb; t text; c text; ty text := q->>'type'; l jsonb; n numeric;
begin
  if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(v) is distinct from 'object' then return null; end if;
  o := jsonb_build_object('q', q->>'text', 'type', ty); t := case when jsonb_typeof(v->'text') = 'string' then btrim(v->>'text', E' \t\n\r') else '' end; c := case when jsonb_typeof(v->'choice') = 'string' then v->>'choice' else '' end;
  if length(t) > 2000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  if ty = 'text' and t <> '' then o := o || jsonb_build_object('text', t);
  elsif ty = 'choice' then
    if exists (select 1 from jsonb_array_elements(q->'choices') e where e->>'t' = c) then o := o || jsonb_build_object('choice', c); elsif q->'other' = 'true'::jsonb and t <> '' then o := o || jsonb_build_object('text', t); end if;
  elsif ty = 'many' and jsonb_typeof(v->'choices') = 'array' then
    select jsonb_agg(e->'t' order by i), string_agg(e->>'t', ', ' order by i) into l, c from jsonb_array_elements(q->'choices') with ordinality as a(e, i) where v->'choices' @> jsonb_build_array(e->'t');
    if l is not null then o := o || jsonb_build_object('choices', l, 'choice', c); end if;
  elsif ty = 'date' then
    if c = 'No particular date' then o := o || jsonb_build_object('choice', c);
    else
      if jsonb_typeof(v->'date') = 'string' and (v->>'date') ~ '^\d{4}-\d{2}-\d{2}$' then begin perform (v->>'date')::date; o := o || jsonb_build_object('date', v->>'date'); exception when others then null; end; end if;
      if t <> '' then o := o || jsonb_build_object('text', t); end if;
    end if;
  elsif ty = 'money' then
    if c = 'Not sure yet' then o := o || jsonb_build_object('choice', c);
    elsif jsonb_typeof(v->'amount') = 'number' then n := (v->>'amount')::numeric; if n > 0 and n <= 100000000 and n = trunc(n) then o := o || jsonb_build_object('amount', n::bigint, 'text', '$' || to_char(n, 'FM999,999,999')); end if;
    end if;
  end if;
  return case when o ? 'text' or o ? 'choice' or o ? 'date' then o end;
end $f$;

-- his defaults now, and one appraisal's own: its copy, or the defaults it still follows. A basic appraisal starts with nothing asked
create function public.ask_defaults() returns jsonb language sql stable security definer set search_path = public as $f$ select public.ask_set((select asks from public.signup_settings where id)) $f$;
create function public.ask_for(v public.appraisal_views) returns jsonb language sql stable security definer set search_path = public as $f$
  select case when v.asks is not null then public.ask_set(v.asks) when v.setup->'basic' is not distinct from 'true'::jsonb then public.ask_defaults() || '{"mode":"none"}'::jsonb else public.ask_defaults() end
$f$;
-- the asked questions as the older functions know a set, so one save, one record of a changed answer and one store serve both. counts and meets stay for his
-- own page (vendor_priorities_read takes them off)
create function public.ask_flat(p jsonb, p_tim boolean) returns jsonb language sql immutable set search_path = public as $f$
  select jsonb_build_object('v', 2, 'title', 'Your questions', 'feePreamble', '', 'thanks', 'Thank you. Tim will be in touch shortly to talk through the next step.',
    'qs', (select coalesce(jsonb_agg(f || jsonb_build_object('off', false, 'counts', (select e->'counts' from jsonb_array_elements(public.ask_set(p)->'qs') e where e->>'key' = f->>'key')) order by i), '[]'::jsonb)
             from jsonb_array_elements(public.ask_face(p, p_tim)->'qs') with ordinality as a(f, i) where f->'keep' = 'false'::jsonb))
$f$;

-- an appraisal's own questions, kept whole however they are written; and as it is sent, the ones it goes with
create function public.appraisal_asks_kept() returns trigger language plpgsql security definer set search_path = public as $f$
declare bad text;
begin
  if tg_op = 'UPDATE' and old.status = 'sent' then return new; end if;   -- guard_appraisal_view refuses it, in its own words
  if new.asks is not null and (tg_op = 'INSERT' or new.asks is distinct from old.asks) then
    bad := public.ask_problem(new.asks); if bad <> '' then raise exception '%', bad; end if; new.asks := public.ask_set(new.asks);
  end if;
  if tg_op = 'UPDATE' and new.status = 'sent' and new.asks is null then new.asks := public.ask_for(new); end if;
  return new;
end $f$;
create trigger appraisal_views_asks before insert or update on public.appraisal_views for each row execute function public.appraisal_asks_kept();

-- his pages
create function public.agent_ask_defaults() returns jsonb language plpgsql stable security definer set search_path = public as $f$
begin if not public.is_agent() then raise exception 'Agent only'; end if; return public.ask_defaults(); end $f$;
create function public.agent_ask_defaults_save(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $f$
declare bad text; s jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(p->'qs') is distinct from 'array' or length(p::text) > 60000 then raise exception 'Those questions couldn''t be read'; end if;
  bad := public.ask_problem(p); if bad <> '' then raise exception '%', bad; end if;
  s := public.ask_set(p); s := jsonb_set(s, '{qs}', (select jsonb_agg(e - 'known' order by i) from jsonb_array_elements(s->'qs') with ordinality as a(e, i)));   -- what he knows is about one home
  update public.signup_settings set asks = s, updated_by = auth.jwt()->>'email', updated_at = now() where id;
  return s;
end $f$;
-- p null: back to following his defaults
create function public.agent_ask_save(p_appraisal uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $f$
declare v public.appraisal_views;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p is not null and (jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(p->'qs') is distinct from 'array' or length(p::text) > 60000) then raise exception 'Those questions couldn''t be read'; end if;
  select * into v from public.appraisal_views where id = p_appraisal for update; if v.id is null then raise exception 'Appraisal not found'; end if;
  if v.status = 'sent' then raise exception 'This appraisal has been sent, so its questions stay as they are. An updated version can change them'; end if;
  update public.appraisal_views set asks = p where id = v.id returning * into v;
  return public.ask_for(v);
end $f$;

-- what a popup says when it closes, kept on that person's own row. p: { gate, skipped: [keys], ready, everyone, here: [names], changed, quote, ago }
-- ago: how long it waited on a device with no signal, in milliseconds. It counts from when it was said, so a late one never goes over a newer one. Two said
-- together can arrive a moment out of step, so only one more than two minutes older is late
create function public.ask_gate_put(rid uuid, p jsonb) returns void language plpgsql security definer set search_path = public as $f$
declare r public.appraisal_priorities; g jsonb; one jsonb; gt text := p->>'gate'; t timestamptz := clock_timestamp(); slack constant interval := '2 minutes'; was timestamptz; quote boolean; done boolean := false;
begin
  if jsonb_typeof(p->'ago') = 'number' then t := t - make_interval(secs => least(greatest((p->>'ago')::numeric, 0), 31536000000)::double precision / 1000); end if;
  select * into r from public.appraisal_priorities where id = rid for update; g := r.gates; was := coalesce((g->gt->>'at')::timestamptz, '-infinity');
  if gt in ('price', 'campaign', 'fee', 'others') and was <= t + slack then
    one := jsonb_build_object('at', greatest(t, was)); done := gt in ('fee', 'others');
    if jsonb_typeof(p->'skipped') = 'array' then one := one || jsonb_build_object('skipped', (select coalesce(jsonb_agg(distinct e), '[]'::jsonb) from (select e from jsonb_array_elements(p->'skipped') e where jsonb_typeof(e) = 'string' and (e #>> '{}') ~ '^pri_[a-z0-9_]{2,24}$' limit 40) z)); end if;
    if jsonb_typeof(p->'ready') = 'boolean' then one := one || jsonb_build_object('ready', p->'ready'); end if;
    if jsonb_typeof(p->'everyone') = 'boolean' then one := one || jsonb_build_object('everyone', p->'everyone'); end if;
    if jsonb_typeof(p->'here') = 'array' then one := one || jsonb_build_object('here', (select coalesce(jsonb_agg(left(public.ap_one(e), 120)), '[]'::jsonb) from (select e from jsonb_array_elements(p->'here') e where public.ap_one(e) <> '' limit 12) z)); end if;
    g := g || jsonb_build_object(gt, one);
  end if;
  -- a change of mind counts until they say not ready, or he promises a quote, and the last word wins whoever's row it is on (no: taken back)
  was := coalesce((g->'changed'->>'at')::timestamptz, '-infinity');
  if was <= t + slack then
    if p->'ready' = 'false'::jsonb or p->'quote' = 'true'::jsonb or p->'changed' = 'false'::jsonb then g := g || jsonb_build_object('changed', jsonb_build_object('at', greatest(t, was), 'no', true));
    elsif p->'changed' = 'true'::jsonb then g := g || jsonb_build_object('changed', jsonb_build_object('at', greatest(t, was))); end if;
  end if;
  -- a quote promised before he ticked it off, or before everyone was there and ready, is not owed again. An owner's email added later starts another row for the
  -- room (a set of answers belongs to the owners it was given by), so the room's rows count together
  quote := coalesce(p->'quote' = 'true'::jsonb, false) and not exists (select 1 from public.appraisal_priorities x where (x.id = rid or (r.together and x.together and x.chain_id = r.chain_id))
    and (x.quote_done_at > t + slack or (x.gates->'fee'->'ready' = 'true'::jsonb and x.gates->'fee'->'everyone' = 'true'::jsonb and (x.gates->'fee'->>'at')::timestamptz > t + slack)));
  update public.appraisal_priorities set gates = g, updated_at = now(),
    finished_at = case when done or quote then coalesce(finished_at, now()) else finished_at end,
    quote_at = case when quote and (quote_at is null or quote_done_at is not null) then t else quote_at end,
    quote_done_at = case when quote then null when done and gt = 'fee' and quote_at <= t + slack and p->'ready' = 'true'::jsonb and p->'everyone' = 'true'::jsonb then coalesce(quote_done_at, now()) else quote_done_at end
   where id = rid;
  -- everyone there, and ready: nobody is waiting for a quote, whichever row it was promised on
  if r.together and done and gt = 'fee' and p->'ready' = 'true'::jsonb and p->'everyone' = 'true'::jsonb then
    update public.appraisal_priorities set quote_done_at = now() where chain_id = r.chain_id and id <> rid and quote_at <= t + slack and quote_done_at is null; end if;
end $f$;

-- presenting: the questions, what was said in the room (nobody is asked twice), and where they are, as said there too.
-- alone: which questions only an owner on their own has answered, and never what they said. latest: everything, the newest of each, for his own page before he goes
create function public.agent_ask_read(p_appraisal uuid) returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare v public.appraisal_views; ans jsonb; g jsonb; own jsonb; latest jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal);
  select coalesce(jsonb_object_agg(z.question_key, z.value) filter (where z.together), '{}'::jsonb), coalesce(jsonb_agg(z.question_key order by z.question_key) filter (where not z.together), '[]'::jsonb) into ans, own
    from (select distinct on (a.question_key) a.question_key, a.value, x.together from public.qa_answers a join public.appraisal_priorities x on x.id = a.source_ref
    where a.source = 'appraisal_priorities' and x.chain_id = public.ap_pri_chain(v.id) order by a.question_key, x.together desc, a.answered_at desc) z;
  select coalesce(jsonb_object_agg(z.question_key, z.value), '{}'::jsonb) into latest from (select distinct on (a.question_key) a.question_key, a.value from public.qa_answers a join public.appraisal_priorities x on x.id = a.source_ref
    where a.source = 'appraisal_priorities' and x.chain_id = public.ap_pri_chain(v.id) order by a.question_key, a.answered_at desc) z;
  select coalesce(jsonb_object_agg(z.key, z.value), '{}'::jsonb) into g from (select distinct on (e.key) e.key, e.value from public.appraisal_priorities x cross join jsonb_each(x.gates) e
    where x.chain_id = public.ap_pri_chain(v.id) and x.together order by e.key, (e.value->>'at')::timestamptz desc) z;
  return jsonb_build_object('face', public.ask_face(public.ask_for(v), true), 'answers', ans, 'alone', own, 'latest', latest, 'gates', g);
end $f$;
-- answered with Tim in the room: for all of them together, whether or not anyone's email is on file yet
create function public.agent_ask_answer(p_appraisal uuid, p_key text, p_value jsonb) returns jsonb language plpgsql security definer set search_path = public as $f$
declare v public.appraisal_views; st jsonb; q jsonb; a jsonb; rid uuid; pos int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  v := public.ap_pri_view(p_appraisal); st := public.ask_flat(public.ask_for(v), true);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  a := public.ask_answer(q, p_value); if a is null then raise exception 'Add an answer first'; end if;
  rid := public.ap_pri_row_tim(v, public.ap_pri_who(v.property_id, 'together'), st);
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible) values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 900 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, v.property_id, a || '{"with_tim":true}'::jsonb, 'appraisal_priorities', rid, true, lower(coalesce(auth.jwt()->>'email', '')))
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), recorded_by = excluded.recorded_by;
  return jsonb_build_object('saved', true, 'at', now());
end $f$;
create function public.agent_ask_gate(p_appraisal uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $f$
declare v public.appraisal_views; rid uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' or length(p::text) > 4000 then raise exception 'That couldn''t be read'; end if;
  v := public.ap_pri_view(p_appraisal); rid := public.ap_pri_row_tim(v, public.ap_pri_who(v.property_id, 'together'), public.ask_flat(public.ask_for(v), true)); perform public.ask_gate_put(rid, p);
  update public.appraisal_priorities set seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, auth.jwt()->>'email') where id = rid and finished_at is not null;   -- he was there
  return '{"saved":true}'::jsonb;
end $f$;
create function public.agent_ask_quote_done(p_id uuid) returns boolean language plpgsql security definer set search_path = public as $f$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.appraisal_priorities set quote_done_at = coalesce(quote_done_at, now()), seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, auth.jwt()->>'email') where id = p_id and quote_at is not null; return found;
end $f$;

-- a seller's own link. The page draws popups only for a copy sealed at look 20 or later, and so does this
create function public.ask_look(s public.appraisal_snapshots) returns boolean language sql immutable set search_path = public as $f$ select case when jsonb_typeof(s.content->'look') = 'number' then (s.content->>'look')::numeric >= 20 else false end $f$;
create function public.ask_gates_of(p_chain uuid, p_email text) returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare g jsonb;
begin
  -- the last word on each, of what was said with the others and on their own. Who was in the room is Tim's own note
  select coalesce(jsonb_object_agg(z.key, z.value), '{}'::jsonb) into g from (select distinct on (e.key) e.key, e.value from public.appraisal_priorities x cross join jsonb_each(x.gates) e
    where x.id = any (public.ap_pri_shared(p_chain, p_email)) or (x.chain_id = p_chain and x.email = p_email) order by e.key, (e.value->>'at')::timestamptz desc) z;
  return case when g ? 'fee' then jsonb_set(g, '{fee}', (g->'fee') - 'here') else g end;
end $f$;
create function public.vendor_ask_gate(p_snapshot uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $f$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot; if not public.ask_look(s) then raise exception 'Not found'; end if;
  if jsonb_typeof(p) is distinct from 'object' or length(p::text) > 4000 or coalesce(p->>'gate', '') not in ('price', 'campaign', 'others') then raise exception 'That couldn''t be read'; end if;
  perform public.ask_gate_put(public.ap_pri_row(s, em, public.ap_pri_for(s.appraisal_id)), jsonb_build_object('gate', p->'gate', 'skipped', p->'skipped', 'ago', p->'ago')); return '{"saved":true}'::jsonb;
end $f$;
-- the fee button on their own link: who can be there, and whether they are ready (vendor_fee_ask checks which copy it is and holds the chain first)
create function public.ask_fee_asked(s public.appraisal_snapshots, em text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $f$
declare here jsonb; det jsonb; yes boolean; ev bigint; last public.appraisal_events; b text;
begin
  if not public.ask_look(s) then raise exception 'Not found'; end if;
  foreach b in array array['everyone', 'ready', 'sample', 'quote', 'changed'] loop if coalesce(jsonb_typeof(p->b), 'null') not in ('null', 'boolean') then raise exception 'That couldn''t be read'; end if; end loop;
  if jsonb_typeof(coalesce(p->'here', '[]'::jsonb)) <> 'array' or length(coalesce(p->>'other', '')) > 200 or length(p::text) > 4000 then raise exception 'That couldn''t be read'; end if;
  select coalesce(jsonb_agg(lower(r->>'email') order by i), '[]'::jsonb) into here from jsonb_array_elements(s.recipients) with ordinality as x(r, i) where coalesce(p->'here', '[]'::jsonb) @> to_jsonb(i - 1);
  yes := coalesce(p->'everyone' = 'true'::jsonb and p->'ready' = 'true'::jsonb, false);
  det := jsonb_strip_nulls(jsonb_build_object('v', 2, 'version', s.version, 'here', here, 'everyone', p->'everyone', 'ready', p->'ready', 'sample', coalesce(p->'sample' = 'true'::jsonb, false), 'quote', coalesce(p->'quote' = 'true'::jsonb, false), 'changed', coalesce(p->'changed' = 'true'::jsonb, false), 'yes', yes,
    'other', nullif(btrim(coalesce(p->>'other', '')), '')));
  select * into last from public.appraisal_events where chain_id = s.chain_id and actor = em and kind = 'fee_asked' order by id desc limit 1;
  if last.id is not null and last.snapshot_id = s.id and last.detail = det and last.at > now() - interval '1 day' then return jsonb_build_object('yes', yes, 'event_id', case when last.notified_at is null then last.id end); end if;   -- the same again, its answer lost
  if (select count(*) from public.appraisal_events where chain_id = s.chain_id and actor = em and kind = 'fee_asked' and at > now() - interval '1 day') >= 10 then raise exception 'You''ve asked a few times today. Please call Tim'; end if;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'fee_asked', em, det) returning id into ev;
  perform public.ask_gate_put(public.ap_pri_row(s, em, public.ap_pri_for(s.appraisal_id)), jsonb_strip_nulls(jsonb_build_object('gate', 'fee', 'skipped', p->'skipped', 'ready', p->'ready', 'everyone', p->'everyone', 'changed', nullif(p->'changed', 'false'::jsonb), 'quote', p->'quote')));
  return jsonb_build_object('yes', yes, 'event_id', ev);
end $f$;

-- the functions already there, each with only its new line. Checked before, so nothing of another job's is written over
do $x$
declare r record; d text; n int; f text;
begin
  for r in select * from (values
    ('public.appraisal_snapshot_build(uuid,jsonb)', '13d5391d2fd0b2cb15f069a27888a4d2', $a$'look', 19,$a$, $b$'look', 20,$b$),
    ('public.ap_pri_for(uuid)', '4a3cf8218d408c02911224f645410475', $a$begin
  select public.ap_pri_set(v.setup->'priorities')$a$, $b$begin
  -- 128: a copy sent since the questions moved to the buttons has its own set, kept as it was sent
  select public.ask_flat(v.asks, false) into st from public.appraisal_views v where v.id = p_appraisal and v.status = 'sent' and v.asks is not null; if st is not null then return st; end if;
  select public.ap_pri_set(v.setup->'priorities')$b$),
    ('public.ap_pri_answer(jsonb,jsonb)', '262d41f827af752ab35177eeb7e2a16d', $a$begin
  if jsonb_typeof(q)$a$, $b$begin
  if q ? 'gate' then return public.ask_answer(q, v); end if;   -- 128
  if jsonb_typeof(q)$b$),
    ('public.ap_pri_who(uuid,text)', '7792a1bfd2c617eee77a4ceada681098', $a$    if cardinality(public.ap_pri_group(p_property)) = 0 then raise exception 'No owner on the property file has an email yet'; end if;
$a$, ''),
    ('public.vendor_priorities_read(uuid)', '38ccdf3d406e4c93e4d720fa15594969', $a$'finished', r.finished_at is not null,$a$, $b$'finished', r.finished_at is not null,
    -- 128: the popups' own questions and where they are, on a copy that has them
    'asks', case when public.ask_look(s) then (select public.ask_face(public.ask_for(v), false) from public.appraisal_views v where v.id = s.appraisal_id) end, 'gates', case when public.ask_look(s) then public.ask_gates_of(s.chain_id, em) end,$b$),
    ('public.vendor_fee_ask(uuid,jsonb)', '775bc20ad6eacae82b83da87b70a2327', $a$then raise exception 'Not found'; end if;
  if jsonb_typeof(p) is distinct$a$, $b$then raise exception 'Not found'; end if;
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_fee_asked(s, em, p); end if;   -- 128
  if jsonb_typeof(p) is distinct$b$),
    ('public.agent_appraisal_new_version(uuid)', '23acfe4cc92f53b5acd96b14ea29f7dc', $a$fields, setup, kind, private_notes)
$a$, $b$fields, setup, kind, private_notes, asks)
$b$),
    ('public.agent_appraisal_new_version(uuid)', '', $a$r.kind, r.private_notes) returning$a$, $b$r.kind, r.private_notes, r.asks) returning$b$)
  ) as z(fn, was, a, b) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '% has changed since 128 was written. Bring its new lines in first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if (length(d) - length(replace(d, r.a, ''))) <> length(r.a) then raise exception '128: % isn''t as expected', r.fn; end if;
    execute replace(d, r.a, r.b);
  end loop;
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'ask\_%' or p.proname like 'agent\_ask\_%' or p.proname in ('vendor_ask_gate', 'appraisal_asks_kept')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    if f ~ '^(public\.)?(agent_|vendor_)' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
  if (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'ask\_%' or p.proname like 'agent\_ask\_%' or p.proname in ('vendor_ask_gate', 'appraisal_asks_kept'))) <> 21 then raise exception '128: a function is missing'; end if;
end $x$;

  -- ── what it leaves alone ──
  if coalesce(( b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_views = (select md5(string_agg((to_jsonb(q) - 'asks')::text, '|' order by q.id)) from public.appraisal_views q) and not exists (select 1 from public.appraisal_views where asks is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal changed'); end if;
  if coalesce(( b_pri = (select md5(string_agg((to_jsonb(q) - 'gates' - 'quote_at' - 'quote_done_at')::text, '|' order by q.id)) from public.appraisal_priorities q) and b_ans = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.qa_answers q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no one''s answers changed'); end if;
  if coalesce(( b_ev = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no event changed'); end if;
  if coalesce(( b_set = (select md5(string_agg((to_jsonb(q) - 'asks')::text, '|' order by q.id)) from public.signup_settings q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his settings stay'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'ask\_%' or p.proname like 'agent\_ask\_%' or p.proname in ('vendor_ask_gate', 'appraisal_asks_kept')) and has_function_privilege('anon', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call any of it'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'ask\_%' or p.proname = 'appraisal_asks_kept') and has_function_privilege('authenticated', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the working parts are for the database only'); end if;
  if coalesce(( (select count(*) = 8 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'agent\_ask\_%' or p.proname = 'vendor_ask_gate') and p.prosecdef and has_function_privilege('authenticated', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the seven are his and the sellers'''); end if;
  if coalesce(( not exists (select 1 from jsonb_array_elements(public.ask_std()) e where e->'keep' = 'false'::jsonb and not exists (select 1 from public.qa_questions q where q.key = e->>'key'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every standard question is in the bank'); end if;

  -- ── a copy sent before this one ──
  perform set_config('request.jwt.claims', owner1, true);
  if coalesce(( public.vendor_priorities_read(sid0) = f || '{"asks":null,"gates":null}'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an older copy reads as it did, with none of the new questions'); end if;
  perform public.vendor_priorities_save(sid0, 'pri_prompt', '{"text":"RB another"}'); if coalesce(( public.vendor_priorities_read(sid0)->'answers'->'pri_prompt'->>'text' = 'RB another'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and still takes an answer'); end if;
  begin execute  format('select public.vendor_ask_gate(%L, %L)', sid0, '{"gate":"price"}'); bad := bad || E'\n' || upper('a popup on an older copy') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a popup on an older copy') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_priorities_save(%L, %L, %L)', sid0, 'pri_goal', '{"choice":"Upsizing"}'); bad := bad || E'\n' || upper('a new question on an older copy') || ' WAS ALLOWED'; exception when others then if position('isn''t on this appraisal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new question on an older copy') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_fee_ask(%L, %L)', sid0, '{"v":2,"ready":true,"everyone":true}'); bad := bad || E'\n' || upper('the new way of asking for the fee on an older copy') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the new way of asking for the fee on an older copy') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( (public.vendor_fee_ask(sid0, '{"everyone":true,"choice":true,"ready":true,"when":"Within 3 months","here":[0]}')->>'yes')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the old way of asking still works'); end if;

  -- ── his defaults ──
  perform set_config('request.jwt.claims', agent, true);
  s := public.agent_ask_defaults(); if coalesce(( s->'qs' = public.ask_std() and s->>'mode' = 'skip'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the standard ones until he changes one'); end if;
  s := jsonb_set(s, '{qs,0,lead}', '"RB so that I know..."'); s := jsonb_set(s, '{qs,1,known}', '{"pick":"","note":"RB private"}'); s := jsonb_set(s, '{qs}', '[{"key":"pri_c_rbrbrb1","gate":"price","lead":"RB","text":"RB his own?","type":"choice","choices":["A","B"]}]'::jsonb || (s->'qs')); s := s || '{"mode":"must"}';
  s := public.agent_ask_defaults_save(s); if coalesce(( s = public.agent_ask_defaults() and s->'qs'->1->>'lead' = 'RB so that I know...' and s->>'mode' = 'must' and s::text not like '%RB private%' and s->'qs'->0->>'key' = 'pri_c_rbrbrb1'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('saved, and what he knows about one home left out'); end if;
  begin execute  format('select public.agent_ask_defaults_save(%L)', jsonb_set(s, '{qs,0,text}', '"Call me on 021 123 4567?"')); bad := bad || E'\n' || upper('a phone number in a question') || ' WAS ALLOWED'; exception when others then if position('can''t hold a link' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a phone number in a question') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_ask_defaults_save(%L)', jsonb_set(s, '{qs,0,choices,0,t}', '"Sold as is"')); bad := bad || E'\n' || upper('"as is" in one') || ' WAS ALLOWED'; exception when others then if position('current condition' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('"as is" in one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  'select public.agent_ask_defaults_save(''[]'')'; bad := bad || E'\n' || upper('not a set') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not a set') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── one appraisal's own ──
  insert into public.properties (address) values ('10 Rbask Street, Rbvale') returning id into pid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB', '10 Rbask Street, Rbvale', prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid0 returning id into aid;
  j := public.agent_ask_read(aid); if coalesce(( j->'face' = public.ask_face(s, true) and j->'answers' = '{}' and j->'gates' = '{}' and (select asks is null from public.appraisal_views where id = aid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft follows his defaults'); end if;
  -- presenting before any owner's email is on file (the fault he hit, 31 December 2026)
  j := public.agent_ask_answer(aid, 'pri_goal', '{"choice":"Downsizing"}'); if coalesce(( (j->>'saved')::boolean and public.agent_ask_read(aid)->'answers'->'pri_goal'->>'choice' = 'Downsizing'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no owner''s email yet: it saves'); end if;
  if coalesce(( (select count(*) = 1 and bool_and(together and cardinality(members) = 0 and qset->>'v' = '2') from public.appraisal_priorities where property_id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and is nobody''s to read but his'); end if;
  perform public.agent_ask_gate(aid, '{"gate":"price","skipped":["pri_hand","not one",7]}'); if coalesce(( public.agent_ask_read(aid)->'gates'->'price'->'skipped' = '["pri_hand"]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what was skipped is kept'); end if;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  j := public.agent_ask_read(aid); if coalesce(( j->'answers'->'pri_goal'->>'choice' = 'Downsizing' and j->'gates' ? 'price'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email added after: nothing asked twice'); end if;
  -- every answer in this one practice gets the same time, so the first is put a minute back, as it would be in real use. Without it, which is newest is a coin toss (it was, on live)
  update public.qa_answers set answered_at = answered_at - interval '1 minute' where property_id = pid and source = 'appraisal_priorities' and question_key = 'pri_goal';
  perform public.agent_ask_answer(aid, 'pri_goal', '{"text":"RB something else"}'); if coalesce(( public.agent_ask_read(aid)->'answers'->'pri_goal'->>'text' = 'RB something else' and not (public.agent_ask_read(aid)->'answers'->'pri_goal' ? 'choice')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed: the newest is the one read'); end if;
  perform public.agent_ask_answer(aid, 'pri_c_rbrbrb1', '{"choice":"B"}'); if coalesce(( public.agent_ask_read(aid)->'answers'->'pri_c_rbrbrb1'->>'choice' = 'B'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his own question is answered'); end if;
  perform public.agent_ask_answer(aid, 'pri_close', '{"choice":"Not today"}'); begin execute  format('select public.agent_ask_answer(%L, %L, %L)', aid, 'pri_close', '{"choice":"Maybe"}'); bad := bad || E'\n' || upper('a choice that isn''t there') || ' WAS ALLOWED'; exception when others then if position('Add an answer first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a choice that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_ask_answer(%L, %L, %L)', aid, 'pri_sign', '{"choice":"Yes"}'); bad := bad || E'\n' || upper('who''s here is not an answer') || ' WAS ALLOWED'; exception when others then if position('isn''t on this appraisal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('who''s here is not an answer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  s := public.agent_ask_read(aid); fset := public.ask_defaults(); fset := jsonb_set(fset, '{qs}', (select jsonb_agg(case when e->>'key' = 'pri_urge' then e || '{"known":{"pick":"I want to sell","note":"RB told me on the phone"}}' when e->>'key' = 'pri_by' then e || '{"off":true}' else e end order by i) from jsonb_array_elements(fset->'qs') with ordinality as a(e, i)));
  s := public.agent_ask_save(aid, fset || '{"mode":"skip"}'); if coalesce(( (select asks = s from public.appraisal_views where id = aid) and s::text like '%RB told me on the phone%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its own set, with what he knows'); end if;
  f := public.agent_ask_read(aid)->'face'; if coalesce(( f->>'mode' = 'skip' and not exists (select 1 from jsonb_array_elements(f->'qs') e where e->>'key' in ('pri_urge', 'pri_by')) and f::text not like '%RB told me%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('neither what he knows nor what he switched off is asked'); end if;
  if coalesce(( public.agent_ask_defaults()->>'mode' = 'must'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his defaults don''t change with it'); end if;
  begin execute  format('select public.agent_ask_save(%L, %L)', aid, jsonb_set(s, '{qs,0,text}', '"rb@example.com?"')); bad := bad || E'\n' || upper('an email address in one') || ' WAS ALLOWED'; exception when others then if position('can''t hold a link' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email address in one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.appraisal_views set title = 'RB again' where id = aid; if coalesce(( (select asks = s from public.appraisal_views where id = aid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('saving the rest of the set-up leaves them'); end if;
  if coalesce(( public.agent_ask_save(aid, null) = public.ask_defaults()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('back to his defaults when he says so'); end if; if coalesce(( (select asks is null from public.appraisal_views where id = aid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and follows them again'); end if; perform public.agent_ask_save(aid, s);
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB basic', address, prepared_for, 'draft', prepared_on, setup || '{"basic":true}', fields, sections from public.appraisal_views where id = aid returning id into a2;
  if coalesce(( public.agent_ask_read(a2)->'face' = '{"mode":"none","still":false,"qs":[]}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a basic appraisal asks nothing'); end if; delete from public.appraisal_views where id = a2;

  -- ── not ready today: a quote, and a change of mind ──
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"everyone":true,"here":["Robin","A friend"]}'); perform public.agent_ask_gate(aid, '{"quote":true}');
  select id into rid from public.appraisal_priorities where property_id = pid and quote_at is not null; if coalesce(( rid is not null and (select quote_done_at is null and finished_at is not null and seen_at is not null from public.appraisal_priorities where id = rid) and public.agent_ask_quote_done(rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a quote is owed, and it is his to tick off'); end if; if coalesce(( (select quote_done_at is not null from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('ticked off'); end if;
  perform public.agent_ask_gate(aid, '{"quote":true}'); if coalesce(( (select quote_done_at is null from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('asked for again: owed again'); end if;
  perform public.agent_ask_gate(aid, '{"changed":true}'); if coalesce(( (select quote_done_at is null from public.appraisal_priorities where id = rid) and public.agent_ask_read(aid)->'gates' @? '$.changed ? (!(exists(@.no)))'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change of mind: kept, and the quote he promised is still his to do'); end if;
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":false}'); if coalesce(( (select quote_done_at is null from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone still away: owed yet'); end if; perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":true,"changed":true}'); if coalesce(( (select quote_done_at is not null from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('everyone here and ready: nothing owed'); end if;
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false}'); if coalesce(( not (public.agent_ask_read(aid)->'gates' @? '$.changed ? (!(exists(@.no)))')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and back again'); end if; perform public.agent_ask_gate(aid, '{"changed":true}'); perform public.agent_ask_gate(aid, '{"changed":false}'); if coalesce(( not (public.agent_ask_read(aid)->'gates' @? '$.changed ? (!(exists(@.no)))')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change of mind taken back'); end if; perform public.agent_ask_gate(aid, '{"changed":true}'); perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"changed":true}'); if coalesce(( not (public.agent_ask_read(aid)->'gates' @? '$.changed ? (!(exists(@.no)))')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not ready beats a change of mind said with it'); end if; 
  -- said ten minutes ago on a device with no signal, and here only now
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":true}'); perform public.agent_ask_gate(aid, '{"changed":true}'); update public.appraisal_priorities set quote_done_at = clock_timestamp() where id = rid; select gates into f from public.appraisal_priorities where id = rid;
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"everyone":true,"ago":600000}'); perform public.agent_ask_gate(aid, '{"quote":true,"ago":600000}'); if coalesce(( (select gates = f and quote_done_at is not null from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a late one never goes over a newer one'); end if;
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"ago":1500}'); perform public.agent_ask_gate(aid, '{"quote":true,"ago":3000}'); if coalesce(( (select gates->'fee'->'ready' = 'false' and gates->'changed' ? 'no' and quote_done_at is null and (gates->'fee'->>'at')::timestamptz >= (f->'fee'->>'at')::timestamptz from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two said together, a moment out of step, both count'); end if; perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"ago":-900000}'); if coalesce(( (select (gates->'fee'->>'at')::timestamptz <= clock_timestamp() from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('never later than now'); end if;
  perform public.agent_ask_gate(aid, '{"gate":"fee","everyone":false}'); update public.appraisal_priorities set quote_at = null, quote_done_at = null, gates = jsonb_set(gates, '{changed,at}', to_jsonb(clock_timestamp() - interval '1 day')) where id = rid; perform public.agent_ask_gate(aid, '{"quote":true,"ago":600000}'); if coalesce(( (select quote_at is not null and quote_done_at is null from public.appraisal_priorities where id = rid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a promise that arrives late still stands, when all that came after is that someone was away'); end if;
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 3, 'Drew Rbthird', 'rb-third@example.com', 'owner'); perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":true}'); if coalesce(( not exists (select 1 from public.appraisal_priorities where property_id = pid and quote_at is not null and quote_done_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner''s email added since: everyone ready, so nothing is owed on the room''s earlier record either'); end if;
  perform public.agent_ask_gate(aid, '{"quote":true,"ago":600000}'); if coalesce(( not exists (select 1 from public.appraisal_priorities where property_id = pid and quote_at is not null and quote_done_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor owed again by one that comes late'); end if; delete from public.property_people where property_id = pid and position = 3; perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"everyone":true,"here":["Robin","A friend"]}');
  begin execute  format('select public.agent_ask_gate(%L, %L)', aid, '[]'); bad := bad || E'\n' || upper('not a popup''s record') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not a popup''s record') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── sent ──
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid; select chain_id, md5(content::text) into chain, copy0 from public.appraisal_snapshots where id = sid;
  if coalesce(( (select (content->>'look')::int = 20 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent at look 20'); end if; if coalesce(( (select content::text not like '%RB told me%' and not (content ? 'asks') and content::text not like '%pri_c_rbrbrb1%' from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing of the questions in the sealed copy'); end if;
  if coalesce(( (select asks = s from public.appraisal_views where id = aid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it keeps the set it was sent with'); end if; begin execute  format('select public.agent_ask_save(%L, %L)', aid, s); bad := bad || E'\n' || upper('its questions changed after') || ' WAS ALLOWED'; exception when others then if position('has been sent' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its questions changed after') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('update public.appraisal_views set asks = null where id = %L', aid); bad := bad || E'\n' || upper('and not behind his back either') || ' WAS ALLOWED'; exception when others then if position('' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and not behind his back either') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_ask_read(null)'); bad := bad || E'\n' || upper('a seller reads his side') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller reads his side') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); foreach k in array array['select public.agent_ask_defaults()', 'select public.agent_ask_defaults_save(''{"qs":[]}'')', format('select public.agent_ask_read(%L)', aid), format('select public.agent_ask_save(%L, null)', aid), format('select public.agent_ask_answer(%L, ''pri_goal'', ''{"text":"x"}'')', aid), format('select public.agent_ask_gate(%L, ''{}'')', aid), format('select public.agent_ask_quote_done(%L)', rid)] loop begin execute  k; bad := bad || E'\n' || upper('a seller: ' || k) || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller: ' || k) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; end loop;

  -- ── a seller's own link ──
  j := public.vendor_priorities_read(sid); f := j->'asks'; if coalesce(( f->>'mode' = 'skip' and not exists (select 1 from jsonb_array_elements(f->'qs') e where e->>'key' in ('pri_close', 'pri_o_sign', 'pri_urge', 'pri_by', 'pri_start')) and (select e->>'text' like 'who''s deciding%' from jsonb_array_elements(f->'qs') e where e->>'key' = 'pri_here')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they get the questions, in the words for a link, and none that are only for the room'); end if;
  if coalesce(( j::text not like '%RB told me%' and j::text not like '%"known"%' and j::text not like '%"counts"%' and j::text not like '%"meets"%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nothing of his own'); end if; if coalesce(( j->'shared'->'pri_goal'->>'text' = 'RB something else' and not (j->'gates'->'fee' ? 'here') and j->'gates' ? 'fee'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what they said together comes with it, and not who he noted was there'); end if;
  perform public.vendor_priorities_save(sid, 'pri_hand', '{"amount":350000}'); if coalesce(( public.vendor_priorities_read(sid)->'answers'->'pri_hand' = '{"q":"how much do you need in the hand for your next step to work?","type":"money","text":"$350,000","amount":350000}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their answer'); end if;
  perform public.vendor_priorities_save(sid, 'pri_cover', '{"choices":["The next home","Repaying the mortgage","nonsense"]}'); if coalesce(( public.vendor_priorities_read(sid)->'answers'->'pri_cover'->>'choice' = 'Repaying the mortgage, The next home'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('several at once, in the question''s order'); end if;
  perform public.vendor_priorities_save(sid, 'pri_goal', '{"choice":"Upsizing"}'); if coalesce(( (select count(*) = 1 from public.appraisal_events where snapshot_id = sid and kind = 'answer_changed' and detail->>'key' = 'pri_goal')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing one given with him tells him once'); end if; begin execute  format('select public.vendor_priorities_save(%L, %L, %L)', sid, 'pri_urge', '{"choice":"I want to sell"}'); bad := bad || E'\n' || upper('what he knows can''t be answered') || ' WAS ALLOWED'; exception when others then if position('isn''t on this appraisal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he knows can''t be answered') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_ask_gate(sid, '{"gate":"campaign","skipped":["pri_date"],"ready":true,"quote":true}'); j := public.vendor_priorities_read(sid)->'gates'; if coalesce(( j->'campaign'->'skipped' = '["pri_date"]' and not (j->'campaign' ? 'ready')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what they skipped, and nothing else from it'); end if; begin execute  format('select public.vendor_ask_gate(%L, %L)', sid, '{"gate":"fee"}'); bad := bad || E'\n' || upper('the fee is not a plain popup') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the fee is not a plain popup') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":false,"here":[0,1],"quote":true}'); if coalesce(( not (j->>'yes')::boolean and (select detail = '{"v":2,"yes":false,"here":["rb-owner@example.com","rb-other@example.com"],"quote":true,"ready":false,"sample":false,"changed":false,"version":1,"everyone":true}' from public.appraisal_events where id = (j->>'event_id')::bigint) and exists (select 1 from public.appraisal_priorities where chain_id = chain and email = 'rb-owner@example.com' and quote_at is not null and quote_done_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not ready: asked, not a yes, and a quote owed'); end if;
  j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0,1],"changed":true}'); if coalesce(( (j->>'yes')::boolean and public.vendor_priorities_read(sid)->'gates' @? '$.changed ? (!(exists(@.no)))' and exists (select 1 from public.appraisal_priorities where chain_id = chain and email = 'rb-owner@example.com' and quote_done_at is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change of mind on the link'); end if;
  j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0],"changed":false}'); if coalesce(( public.vendor_priorities_read(sid)->'gates' @? '$.changed ? (!(exists(@.no)))'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('asking again without saying so doesn''t take it back'); end if; j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0,1],"changed":true}');
  select count(*) into n from public.appraisal_events where chain_id = chain and kind = 'fee_asked'; perform public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0,1],"changed":true}'); if coalesce(( n = (select count(*) from public.appraisal_events where chain_id = chain and kind = 'fee_asked')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same again is one, not two'); end if;
  j := public.vendor_fee_ask(sid, '{"v":2}'); if coalesce(( (j->>'event_id') is not null and not (j->>'yes')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with nothing asked (his choice), he is still told'); end if; begin execute  format('select public.vendor_fee_ask(%L, %L)', sid, '{"v":2,"ready":"yes"}'); bad := bad || E'\n' || upper('not a yes or a no') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not a yes or a no') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', stranger, true); begin execute  format('select public.vendor_priorities_read(%L)', sid); bad := bad || E'\n' || upper('a stranger reads') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger reads') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_ask_gate(%L, %L)', sid, '{"gate":"price"}'); bad := bad || E'\n' || upper('a stranger skips') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger skips') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_fee_ask(%L, %L)', sid, '{"v":2}'); bad := bad || E'\n' || upper('a stranger asks') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger asks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true); begin execute  format('select public.vendor_ask_gate(%L, %L)', sid, '{"gate":"price"}'); bad := bad || E'\n' || upper('nobody signed in skips') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in skips') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  'select public.agent_ask_defaults()'; bad := bad || E'\n' || upper('nobody signed in reads his') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in reads his') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_priorities_read(sid); if coalesce(( j->'answers' = '{}' and not (j->'gates' @? '$.changed ? (!(exists(@.no)))') and j::text not like '%350,000%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the other owner sees none of the first''s own'); end if;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_ask_read(aid); if coalesce(( j->'alone' = '["pri_cover", "pri_hand"]' and not (j->'answers' ? 'pri_hand') and j->'latest'->'pri_hand'->>'amount' = '350000' and j->'answers'->'pri_goal'->>'text' = 'RB something else' and not (j->'gates' ? 'campaign') and not (j->'gates' @? '$.changed ? (!(exists(@.no)))')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('presenting: which are one owner''s own, for his screen to leave out, and the room''s word before theirs'); end if;
  perform public.agent_ask_answer(aid, 'pri_hand', '{"amount":400000}'); j := public.agent_ask_read(aid); if coalesce(( j->'alone' = '["pri_cover"]' and j->'answers'->'pri_hand'->>'amount' = '400000'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('said in the room after: no longer theirs alone'); end if;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":false}'); if coalesce(( not (public.vendor_priorities_read(sid)->'gates' @? '$.changed ? (!(exists(@.no)))')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the last word on their own link'); end if; perform set_config('request.jwt.claims', agent, true); perform public.agent_ask_gate(aid, '{"changed":true}'); perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_priorities_read(sid)->'gates' @? '$.changed ? (!(exists(@.no)))'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and a later one in the room counts for them too'); end if;
  perform set_config('request.jwt.claims', agent, true); update public.appraisal_priorities set quote_at = now() - interval '1 hour', quote_done_at = null where property_id = pid and not together; perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":true}'); if coalesce(( not exists (select 1 from public.appraisal_priorities where property_id = pid and not together and quote_done_at is null) and exists (select 1 from public.appraisal_priorities where property_id = pid and not together)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('everyone in the room and ready: a quote one of them asked for on their own link is done with too'); end if;

  -- ── an updated version, and one sent while still following his defaults ──
  perform set_config('request.jwt.claims', agent, true); j := public.agent_appraisal_new_version(aid); a2 := (j->>'appraisal_id')::uuid; if coalesce(( (select asks = s from public.appraisal_views where id = a2) and public.agent_ask_read(a2)->'answers'->'pri_hand'->>'amount' = '400000'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an updated version takes its questions with it, and nobody is asked twice'); end if;
  if coalesce(( public.agent_ask_save(a2, null) = public.ask_defaults()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and can have its own from here'); end if; perform public.agent_appraisal_send(a2, array['rb-owner@example.com'], 'Your appraisal: RB', note); if coalesce(( (select asks = public.ask_defaults() from public.appraisal_views where id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent while following his defaults: it keeps that day''s'); end if;
  perform public.agent_ask_defaults_save(public.ask_defaults() || '{"mode":"none"}'); if coalesce(( (select asks->>'mode' = 'must' from public.appraisal_views where id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing them after doesn''t change it'); end if; if coalesce(( (select md5(content::text) = copy0 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first sent copy never changed'); end if;

  -- ── the undo ──
  begin
execute $u128$-- Undoes 128: appraisals sent from here on are sealed at look 19 again, and the functions go back to what they were. Run it BEFORE the old page goes back. It stops
-- if an appraisal has been sent at look 20, because the page before 128 would draw that one at look 1: leave the new page in place instead, or ask Tim first.
-- The columns stay: his prepared questions, what he noted he knows and any quote owed are real records. So do the answers, which every page can read.
set local lock_timeout = '5s';
do $x$
declare r record; d text; f text;
begin
  if exists (select 1 from public.appraisal_snapshots s where case when jsonb_typeof(s.content->'look') = 'number' then (s.content->>'look')::numeric >= 20 else false end) and coalesce(current_setting('app.asks_undo', true), '') <> 'the page still draws look 20' then
    raise exception 'An appraisal has been sent at look 20, so 128 stays'; end if;
  drop trigger if exists appraisal_views_asks on public.appraisal_views;
  for r in select * from (values
    ('public.appraisal_snapshot_build(uuid,jsonb)', '179d7044be6421b8273f0adb5f677eae', '13d5391d2fd0b2cb15f069a27888a4d2', $b$'look', 20,$b$, $a$'look', 19,$a$),
    ('public.ap_pri_for(uuid)', 'b352a30b040b493fe41cec776d3cd7c6', '4a3cf8218d408c02911224f645410475', $b$  -- 128: a copy sent since the questions moved to the buttons has its own set, kept as it was sent
  select public.ask_flat(v.asks, false) into st from public.appraisal_views v where v.id = p_appraisal and v.status = 'sent' and v.asks is not null; if st is not null then return st; end if;
$b$, ''),
    ('public.ap_pri_answer(jsonb,jsonb)', '71d204fe8e32946afd414a0cebe7bf7e', '262d41f827af752ab35177eeb7e2a16d', $b$  if q ? 'gate' then return public.ask_answer(q, v); end if;   -- 128
$b$, ''),
    ('public.ap_pri_who(uuid,text)', '10ef1d1ede3f7bab5084abb8c60e15d8', '7792a1bfd2c617eee77a4ceada681098', $b$  if w = 'together' then
$b$, $a$  if w = 'together' then
    if cardinality(public.ap_pri_group(p_property)) = 0 then raise exception 'No owner on the property file has an email yet'; end if;
$a$),
    ('public.vendor_priorities_read(uuid)', 'fc811cd40ebc669fdb4d27ddfae7fed3', '38ccdf3d406e4c93e4d720fa15594969', $b$
    -- 128: the popups' own questions and where they are, on a copy that has them
    'asks', case when public.ask_look(s) then (select public.ask_face(public.ask_for(v), false) from public.appraisal_views v where v.id = s.appraisal_id) end, 'gates', case when public.ask_look(s) then public.ask_gates_of(s.chain_id, em) end,$b$, ''),
    ('public.vendor_fee_ask(uuid,jsonb)', 'a8fb60d882e82b29216db11f6b1f4628', '775bc20ad6eacae82b83da87b70a2327', $b$  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_fee_asked(s, em, p); end if;   -- 128
$b$, ''),
    ('public.agent_appraisal_new_version(uuid)', '31b6d96f0a490e2a59b4abc3f99b7176', '', $b$fields, setup, kind, private_notes, asks)
$b$, $a$fields, setup, kind, private_notes)
$a$),
    ('public.agent_appraisal_new_version(uuid)', '', '23acfe4cc92f53b5acd96b14ea29f7dc', $b$r.kind, r.private_notes, r.asks) returning$b$, $a$r.kind, r.private_notes) returning$a$)
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '% has changed since 128. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if (length(d) - length(replace(d, r.b, ''))) <> length(r.b) then raise exception '128 undo: % isn''t as expected', r.fn; end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '128 undo: % did not come back as it was', r.fn; end if;
  end loop;
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'agent\_ask\_%' or p.proname in ('vendor_ask_gate', 'appraisal_asks_kept')) loop execute format('drop function %s', f); end loop;
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'ask\_%' loop execute format('drop function %s', f); end loop;
  if not exists (select 1 from public.appraisal_priorities where together and cardinality(members) = 0) then
    alter table public.appraisal_priorities drop constraint appraisal_priorities_together_ck;
    alter table public.appraisal_priorities add constraint appraisal_priorities_together_ck check (((together = (email like 'together:%')) and (together or (cardinality(members) = 0)) and ((not together) or ((cardinality(members) >= 1) and (cardinality(members) <= 20))) and (cardinality(members) <= 20)));
  end if;
end $x$;$u128$;
    bad := bad || E'\nTHE UNDO DID NOT STOP FOR A COPY SENT AT LOOK 20';
  exception when others then if sqlerrm like '%sent at look 20, so 128 stays%' then n_ok := n_ok + 1; else bad := bad || E'\nTHE UNDO STOPPED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('app.asks_undo', 'the page still draws look 20', true);
execute $u128$-- Undoes 128: appraisals sent from here on are sealed at look 19 again, and the functions go back to what they were. Run it BEFORE the old page goes back. It stops
-- if an appraisal has been sent at look 20, because the page before 128 would draw that one at look 1: leave the new page in place instead, or ask Tim first.
-- The columns stay: his prepared questions, what he noted he knows and any quote owed are real records. So do the answers, which every page can read.
set local lock_timeout = '5s';
do $x$
declare r record; d text; f text;
begin
  if exists (select 1 from public.appraisal_snapshots s where case when jsonb_typeof(s.content->'look') = 'number' then (s.content->>'look')::numeric >= 20 else false end) and coalesce(current_setting('app.asks_undo', true), '') <> 'the page still draws look 20' then
    raise exception 'An appraisal has been sent at look 20, so 128 stays'; end if;
  drop trigger if exists appraisal_views_asks on public.appraisal_views;
  for r in select * from (values
    ('public.appraisal_snapshot_build(uuid,jsonb)', '179d7044be6421b8273f0adb5f677eae', '13d5391d2fd0b2cb15f069a27888a4d2', $b$'look', 20,$b$, $a$'look', 19,$a$),
    ('public.ap_pri_for(uuid)', 'b352a30b040b493fe41cec776d3cd7c6', '4a3cf8218d408c02911224f645410475', $b$  -- 128: a copy sent since the questions moved to the buttons has its own set, kept as it was sent
  select public.ask_flat(v.asks, false) into st from public.appraisal_views v where v.id = p_appraisal and v.status = 'sent' and v.asks is not null; if st is not null then return st; end if;
$b$, ''),
    ('public.ap_pri_answer(jsonb,jsonb)', '71d204fe8e32946afd414a0cebe7bf7e', '262d41f827af752ab35177eeb7e2a16d', $b$  if q ? 'gate' then return public.ask_answer(q, v); end if;   -- 128
$b$, ''),
    ('public.ap_pri_who(uuid,text)', '10ef1d1ede3f7bab5084abb8c60e15d8', '7792a1bfd2c617eee77a4ceada681098', $b$  if w = 'together' then
$b$, $a$  if w = 'together' then
    if cardinality(public.ap_pri_group(p_property)) = 0 then raise exception 'No owner on the property file has an email yet'; end if;
$a$),
    ('public.vendor_priorities_read(uuid)', 'fc811cd40ebc669fdb4d27ddfae7fed3', '38ccdf3d406e4c93e4d720fa15594969', $b$
    -- 128: the popups' own questions and where they are, on a copy that has them
    'asks', case when public.ask_look(s) then (select public.ask_face(public.ask_for(v), false) from public.appraisal_views v where v.id = s.appraisal_id) end, 'gates', case when public.ask_look(s) then public.ask_gates_of(s.chain_id, em) end,$b$, ''),
    ('public.vendor_fee_ask(uuid,jsonb)', 'a8fb60d882e82b29216db11f6b1f4628', '775bc20ad6eacae82b83da87b70a2327', $b$  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_fee_asked(s, em, p); end if;   -- 128
$b$, ''),
    ('public.agent_appraisal_new_version(uuid)', '31b6d96f0a490e2a59b4abc3f99b7176', '', $b$fields, setup, kind, private_notes, asks)
$b$, $a$fields, setup, kind, private_notes)
$a$),
    ('public.agent_appraisal_new_version(uuid)', '', '23acfe4cc92f53b5acd96b14ea29f7dc', $b$r.kind, r.private_notes, r.asks) returning$b$, $a$r.kind, r.private_notes) returning$a$)
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '% has changed since 128. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if (length(d) - length(replace(d, r.b, ''))) <> length(r.b) then raise exception '128 undo: % isn''t as expected', r.fn; end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '128 undo: % did not come back as it was', r.fn; end if;
  end loop;
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'agent\_ask\_%' or p.proname in ('vendor_ask_gate', 'appraisal_asks_kept')) loop execute format('drop function %s', f); end loop;
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'ask\_%' loop execute format('drop function %s', f); end loop;
  if not exists (select 1 from public.appraisal_priorities where together and cardinality(members) = 0) then
    alter table public.appraisal_priorities drop constraint appraisal_priorities_together_ck;
    alter table public.appraisal_priorities add constraint appraisal_priorities_together_ck check (((together = (email like 'together:%')) and (together or (cardinality(members) = 0)) and ((not together) or ((cardinality(members) >= 1) and (cardinality(members) <= 20))) and (cardinality(members) <= 20)));
  end if;
end $x$;$u128$;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undone: every function is as it was'); end if;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
