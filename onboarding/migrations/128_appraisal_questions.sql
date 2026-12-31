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
