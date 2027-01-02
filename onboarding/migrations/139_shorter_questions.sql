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
