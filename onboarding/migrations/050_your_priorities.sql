-- 050: the closing panel and "Your priorities" (Tim, 1 December 2026, with his changes of 4:22pm). Builds on 049. Additive only: one new
-- table, new functions, nine new rows in the question bank, one check widened (qa_answers.source gains 'appraisal_priorities'), and four
-- functions replaced with only what must change. No existing row, column, policy, trigger or signed-record protection is changed, and no
-- copy already sealed changes (a copy sealed before draws as it was sealed: before look 8 it keeps its closing line).
--
-- The closing panel ends every appraisal written from its set-up: a heading, a blurb, the price range, three tiles (sale method, proposed
-- start, marketing expenses), a button and a sign-off. Its words are Tim's (setup.closer, editable on the set-up screens and in templates)
-- and are written into one "closer" section, sealed at Send. The blurb may talk about the fee in words, never a figure. The button opens
-- "Your priorities": questions one at a time, answered by the signed-in vendor and saved as they go into the question bank (qa_answers,
-- the one store for the person and the property, which LW4's presentation mode and the appointment confirmations will share). The set of
-- questions is Tim's (setup.priorities, editable, with a stable key per question) and is read from the sent appraisal's own set-up, which
-- never changes once sent; it is NOT part of the sealed copy, and neither are the answers. The set a vendor saw is kept with their answers.
-- Tim's view (agent only): each answer and when, his triangle (Time, Motivation, Price: the portal suggests, he ticks), and Needs you
-- when a vendor finishes. AI suggestions (doc-prefill, Haiku, logged) are drafted only from what the vendor has told Tim in writing and
-- the What I heard lines he ticked for them to see; a suggestion reaches the vendor only once Tim ticks it ("shown"), and counts as an
-- answer only once the vendor confirms or changes it.
--
--   appraisal_wording_problem (033's text) replaced: the same rule, except that text kept under the keys feeBlurb (the closing panel's blurb)
--                        and feePreamble (Your priorities' opening line) may name the fee and is refused instead for any figure (a digit, $, %,
--                        "per cent"); "as is" is refused everywhere as before. Every caller (the set-up guard, saving, templates, Send) reads it.
--   ap_one, ap_pri_set   (new) the question set cleaned exactly as onboarding/src/qa-core.js priSet cleans it (a test compares them).
--   appraisal_section_clean  (049's text) replaced with only: a "closer" section keeps its four words and its start date.
--   appraisal_snapshot_build (049's text) replaced with only: an appraisal written from its set-up with no closer section gets one with the
--                        standard words, last; the content carries look 8.
--   appraisal_template_clean (049's text) replaced with only: a template keeps closer (its four words) and priorities (ap_pri_set).
--   appraisal_priorities (new table) one row per person per appraisal (chain): the set they saw, when they started, finished, and Tim's
--                        own: his corner ticks, the AI suggestions with their sources and whether he ticked each to show, Needs you seen.
--                        Tim reads; nobody writes directly; vendors have no policy.
--   vendor_priorities_read, vendor_priorities_save, vendor_priorities_finish (new) for a signed-in person who may read that copy
--                        (appraisal_vendor_ok): their own answers and the ticked suggestions' words only (never a source, a corner or
--                        anyone else's answer); a save is checked against the question it answers.
--   agent_priorities_corner, agent_priorities_show, agent_priorities_seen (new, Tim only).
--   appraisal_priorities_inputs, appraisal_priorities_suggest_save (new, the service role only: the doc-prefill function).
--   qa_answers_priorities_own (new RESTRICTIVE select policy on qa_answers, with qa_priorities_mine): an answer to Your priorities is read
--                        only by Tim or by the person who gave it (their own row), never by someone who merely shares their contact
--                        record; every other source reads exactly as before.

alter table public.qa_answers drop constraint qa_answers_source_check;
alter table public.qa_answers add constraint qa_answers_source_check check (source in ('appointment_confirmation', 'first_visit', 'questionnaire', 'quiet_list_seller_form', 'quiet_list_listing', 'seller_profile', 'tim', 'appraisal_priorities'));
insert into public.qa_questions (key, text, kind, grp, position, vendor_visible) values
  ('pri_prompt', 'What''s prompting the move?', 'text', 'priorities', 600, true),
  ('pri_date', 'Is there a date you''re working toward, and what happens if it passes?', 'text', 'priorities', 610, true),
  ('pri_price', 'Where do you see the price landing?', 'text', 'priorities', 620, true),
  ('pri_most_or_sooner', 'Which matters more to you: walking away with the most in your hand, or having the property sold and off your hands sooner?', 'choice', 'priorities', 630, true),
  ('pri_other_props', 'Do you have any other properties you''re planning to sell now or soon?', 'choice', 'priorities', 640, true),
  ('pri_ready', 'Once you''ve chosen your agent, are you ready to get started straight away?', 'choice', 'priorities', 650, true),
  ('pri_met_all', 'Have you met with everyone you planned to?', 'choice', 'priorities', 660, true),
  ('pri_deciders', 'Is anyone else part of deciding who to list with?', 'choice', 'priorities', 670, true),
  ('pri_preferred', 'If every agent charged the same, who would you most like to work with?', 'text', 'priorities', 680, true)
on conflict (key) do nothing;

create function public.ap_one(v jsonb) returns text language sql immutable set search_path = public as $$
  select case when jsonb_typeof(v) = 'string' then btrim(regexp_replace(v #>> '{}', '\s+', ' ', 'g')) else '' end
$$;
revoke all on function public.ap_one(jsonb) from public, anon, authenticated;

create function public.ap_pri_set(p jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare std constant jsonb := '[{"choices":[],"tick":"","help":"","off":false,"key":"pri_prompt","text":"What''s prompting the move?","type":"text","counts":"motivation"},{"choices":[],"tick":"","help":"","off":false,"key":"pri_date","text":"Is there a date you''re working toward, and what happens if it passes?","type":"date","counts":"time"},{"choices":[],"tick":"Happy to be guided by the market","help":"","off":false,"key":"pri_price","text":"Where do you see the price landing?","type":"tick","counts":"price"},{"choices":["The most in my hand","Sold and off my hands sooner","A bit of both"],"tick":"","help":"","off":false,"key":"pri_most_or_sooner","text":"Which matters more to you: walking away with the most in your hand, or having the property sold and off your hands sooner?","type":"choice","counts":"none"},{"choices":["Yes","No","Maybe"],"tick":"","help":"","off":false,"key":"pri_other_props","text":"Do you have any other properties you''re planning to sell now or soon?","type":"choice","counts":"none"},{"choices":["Yes","Within a few weeks","Not sure yet"],"tick":"","help":"","off":false,"key":"pri_ready","text":"Once you''ve chosen your agent, are you ready to get started straight away?","type":"choice","counts":"time"},{"choices":["Yes","Still one or two to see"],"tick":"","help":"","off":false,"key":"pri_met_all","text":"Have you met with everyone you planned to?","type":"choice","counts":"none"},{"choices":["Yes","No"],"tick":"","help":"","off":false,"key":"pri_deciders","text":"Is anyone else part of deciding who to list with?","type":"choice","counts":"none"},{"choices":[],"tick":"","help":"","off":false,"key":"pri_preferred","text":"If every agent charged the same, who would you most like to work with?","type":"text","counts":"none"}]'::jsonb;
  q jsonb; x jsonb; qs jsonb := '[]'::jsonb; seen text[] := '{}'; chs text[]; k text; tx text; ty text; c text; hp text; tk text; n int := 0; ti text; pre text; th text;
begin
  if jsonb_typeof(p) is distinct from 'object' then p := '{}'::jsonb; end if;
  ti := public.ap_one(p->'title'); if ti = '' or length(ti) > 80 then ti := 'Your priorities'; end if;
  pre := public.ap_one(p->'feePreamble'); if pre = '' or length(pre) > 600 then pre := 'You''ll be well looked after. We''ll talk about fees when you''re ready to list, and these few questions help Tim understand where you''re at. There are no wrong answers, and nothing here commits you to anything.'; end if;
  th := public.ap_one(p->'thanks'); if th = '' or length(th) > 300 then th := 'Thank you. Tim will be in touch shortly to talk through the next step.'; end if;
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('title', ti, 'feePreamble', pre, 'thanks', th, 'qs', std); end if;
  for q in select e from jsonb_array_elements(p->'qs') e loop
    exit when n >= 20;
    continue when jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(q->'key') is distinct from 'string';
    k := q->>'key';
    continue when not (exists (select 1 from jsonb_array_elements(std) s where s->>'key' = k) or k ~ '^pri_c_[a-z0-9]{6,12}$') or k = any(seen);
    tx := public.ap_one(q->'text'); continue when tx = '' or length(tx) > 300;
    ty := case when jsonb_typeof(q->'type') = 'string' and q->>'type' in ('text', 'choice', 'date', 'tick') then q->>'type' else 'text' end;
    chs := '{}';
    if jsonb_typeof(q->'choices') = 'array' then
      for x in select e from jsonb_array_elements(q->'choices') e loop
        c := public.ap_one(x);
        if c <> '' and length(c) <= 60 and not (c = any(chs)) and cardinality(chs) < 6 then chs := chs || c; end if;
      end loop;
    end if;
    if k = 'pri_preferred' then ty := 'text'; end if;   -- Tim, 4 November 2026: anything about other agents is open text
    if ty = 'choice' and cardinality(chs) < 2 then ty := 'text'; end if;
    hp := public.ap_one(q->'help'); if length(hp) > 200 then hp := ''; end if;
    tk := public.ap_one(q->'tick'); if ty <> 'tick' then tk := ''; elsif tk = '' or length(tk) > 80 then tk := 'Happy to be guided by the market'; end if;
    seen := seen || k; n := n + 1;
    qs := qs || jsonb_build_array(jsonb_build_object('key', k, 'text', tx, 'type', ty, 'choices', case when ty = 'choice' then to_jsonb(chs) else '[]'::jsonb end, 'tick', tk, 'help', hp,
      'off', coalesce(q->'off' = 'true'::jsonb, false), 'counts', case when jsonb_typeof(q->'counts') = 'string' and q->>'counts' in ('time', 'motivation', 'price', 'none') then q->>'counts' else 'none' end));
  end loop;
  return jsonb_build_object('title', ti, 'feePreamble', pre, 'thanks', th, 'qs', qs);
end $$;
revoke all on function public.ap_pri_set(jsonb) from public, anon, authenticated;

create or replace function public.appraisal_wording_problem(p jsonb) returns text
language sql immutable set search_path = public as $$
  with recursive w(v, fee) as (
    select coalesce(p, 'null'::jsonb), false
    union all
    select e.value, w.fee or coalesce(e.key in ('feeBlurb', 'feePreamble'), false)
      from w cross join lateral (select o.key, o.value from jsonb_each(case when jsonb_typeof(w.v) = 'object' then w.v else '{}'::jsonb end) o
                                 union all select null::text, a.value from jsonb_array_elements(case when jsonb_typeof(w.v) = 'array' then w.v else '[]'::jsonb end) a) e
  ), s as (
    select coalesce(string_agg(v #>> '{}', ' ') filter (where not fee), '') as t, coalesce(string_agg(v #>> '{}', ' ') filter (where fee), '') as f
      from w where jsonb_typeof(v) = 'string'
  )
  select case
    when s.t ~* '\mas[[:space:]-]+is\M' or s.f ~* '\mas[[:space:]-]+is\M' then 'Please write "current condition" rather than "as is".'
    when s.t ~* '\m(fees?|commissions?)\M' then 'Fees and commission are never shown on an appraisal.'
    when s.f ~ '[0-9$%]' or s.f ~* '\mper ?cent\M' or s.f ~* '\mpercent\M' then 'The closing words and the opening line of Your priorities can mention fees, but never a figure. Take out any numbers, dollar signs or percentages.'
    else '' end
  from s
$$;
revoke all on function public.appraisal_wording_problem(jsonb) from public, anon, authenticated;

create or replace function public.appraisal_section_clean(s jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare t text; o jsonb; x jsonb;
begin
  if jsonb_typeof(s) is distinct from 'object' then return null; end if;
  t := s->>'type';
  o := case
    when t in ('heading', 'note', 'byline') then jsonb_build_object('text', public.ap_s(s->'text'))
    when t = 'para' then jsonb_build_object('text', public.ap_s(s->'text'), 'cls', public.ap_s(s->'cls'))
    when t = 'list' then jsonb_build_object('items', public.ap_lines(s->'items'), 'ordered', public.ap_b(s->'ordered'))
    when t in ('table', 'methods') then jsonb_build_object('head', public.ap_lines_opt(s->'head'), 'rows', public.ap_rows(s->'rows'))
    when t = 'ranges' then jsonb_build_object('head', public.ap_lines_opt(s->'head'))
    when t = 'method' then '{}'::jsonb
    when t = 'opinion' then jsonb_build_object('head', public.ap_lines_opt(s->'head'), 'table', public.ap_b(s->'table'), 'wording', public.ap_s(s->'wording'))
    -- the personal video (038's look): YouTube or Vimeo only, the id (and Vimeo's hash) in the forms the page builds links from
    when t = 'pvideo' then case
        when s->>'provider' = 'youtube' and coalesce(s->>'id', '') ~ '^[A-Za-z0-9_-]{11}$' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'provider', 'youtube', 'id', s->>'id')
        when s->>'provider' = 'vimeo' and coalesce(s->>'id', '') ~ '^[0-9]{6,12}$' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'provider', 'vimeo', 'id', s->>'id',
          'hash', case when coalesce(s->>'hash', '') ~ '^[0-9a-f]{6,20}$' then s->>'hash' end) end
    when t in ('wave', 'campaign') then jsonb_build_object('title', public.ap_s(s->'title'), 'subtitle', public.ap_s(s->'subtitle'), 'marker', public.ap_n(s->'marker'),
        'markerLabel', public.ap_s(s->'markerLabel'), 'trickle', public.ap_s(s->'trickle'), 'tail', public.ap_s(s->'tail'), 'caption', public.ap_s(s->'caption'),
        'bars', (select coalesce(jsonb_agg(jsonb_build_object('label', public.ap_s(b->'label'), 'pct', public.ap_n(b->'pct')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'bars') = 'array' then s->'bars' else '[]'::jsonb end) with ordinality as e(b, i) where jsonb_typeof(b) = 'object'))
    when t = 'methodcards' then jsonb_build_object('rec', public.ap_s(s->'rec'),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('key', public.ap_s(m->'key'), 'name', public.ap_s(m->'name'), 'how', public.ap_s(m->'how'), 'suits', public.ap_s(m->'suits'), 'know', public.ap_s(m->'know')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(m, i) where jsonb_typeof(m) = 'object'))
    when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('key', public.ap_s(p->'key'), 'name', public.ap_s(p->'name'), 'price', public.ap_n(p->'price'), 'tagline', public.ap_s(p->'tagline'),
                    'items', public.ap_lines(p->'items'), 'rec', public.ap_b(p->'rec')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(p, i) where jsonb_typeof(p) = 'object'))
    when t = 'panel' then jsonb_build_object('title', public.ap_s(s->'title'), 'items', public.ap_lines(s->'items'))
    when t = 'header' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'src', public.ap_s(s->'src'), 'asset', public.ap_s(s->'asset'), 'clip', public.ap_s(s->'clip'),
        'url', case when s->>'url' ~ '^https://[^[:space:]"''<>]+$' then s->'url' end, 'kind', public.ap_s(s->'kind'), 'credit', public.ap_s(s->'credit'),
        'focus', case when jsonb_typeof(s->'focus') = 'object' then jsonb_build_object('x', public.ap_n(s->'focus'->'x'), 'y', public.ap_n(s->'focus'->'y')) end,
        'zoom', public.ap_n(s->'zoom'), 'bright', public.ap_n(s->'bright'), 'speed', public.ap_n(s->'speed'))
    when t = 'intro' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'asset', public.ap_s(s->'asset'))
    when t = 'heard' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'items', public.ap_lines(s->'items'))
    when t = 'home' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'label', public.ap_s(s->'label'), 'photos', public.ap_lines(s->'photos'),
        'details', (select coalesce(jsonb_agg(jsonb_build_array(d->0, d->1) order by i), '[]'::jsonb)
                      from jsonb_array_elements(case when jsonb_typeof(s->'details') = 'array' then s->'details' else '[]'::jsonb end) with ordinality as e(d, i)
                     where jsonb_typeof(d) = 'array' and jsonb_typeof(d->0) = 'string' and jsonb_typeof(d->1) = 'string'),
        'ad', case when jsonb_typeof(s->'ad') = 'object' and coalesce(s->'ad'->'ticked', 'true'::jsonb) = 'true'::jsonb
                   then jsonb_build_object('title', public.ap_s(s->'ad'->'title'), 'paras', public.ap_lines(s->'ad'->'paras')) end)
    when t = 'buyers' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'text', public.ap_s(s->'text'), 'tags', public.ap_lines(s->'tags'))
    when t = 'reviews' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'max', public.ap_n(s->'max'))
    -- 047: Before you sell: each recommendation's what to do (required), why, rough cost, who can do it and its tag, nothing else
    when t = 'prep' then jsonb_build_object('items', (select coalesce(jsonb_agg(jsonb_build_object('what', public.ap_s(q->'what'), 'why', public.ap_s(q->'why'), 'cost', public.ap_s(q->'cost'),
          'who', public.ap_s(q->'who'), 'tag', case when q->>'tag' = 'plan' then 'plan' else 'rec' end) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(q, i)
                  where jsonb_typeof(q) = 'object' and jsonb_typeof(q->'what') = 'string' and btrim(q->>'what') <> ''))
    -- 049: Key documents: each item's id, kind, title and what it points to (a standard document, a PDF on the property file, or an https
    -- link), nothing else; the two Real Estate Authority guides always there (public.ap_docs_items)
    when t = 'docs' then jsonb_build_object('items', public.ap_docs_items(s->'items'))
    -- 050: the closing panel: its four words (text only) and the proposed start date (a calendar date), nothing else
    when t = 'closer' then jsonb_build_object('heading', public.ap_s(s->'heading'), 'feeBlurb', public.ap_s(s->'feeBlurb'), 'button', public.ap_s(s->'button'), 'signoff', public.ap_s(s->'signoff'),
        'start', case when jsonb_typeof(s->'start') = 'string' and (s->>'start') ~ '^\d{4}-\d{2}-\d{2}$' then s->'start' end)
    else null end;
  if o is null then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object('type', t) || o);
end $$;

create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 043: the headings about the seller (Tim, 30 November 2026): an appraisal written from its set-up before then says "How I would
  -- sell it"; it is sealed with "Recommended marketing method", as its live page draws it (appraisal-core.js RENAMED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'how i would sell it'
        then jsonb_set(s, '{text}', to_jsonb('Recommended marketing method'::text)) else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 046: the wording about the seller (Tim, 1 December 2026): the words the set-up wrote before then are sealed with the new words, as
  -- the live page draws them (appraisal-core.js REWORDED)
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
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- 049: Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"): an appraisal written from its set-up with
  -- no list of its own gets the standard list (the two Real Estate Authority guides, the sample agency agreement and the marketing
  -- packages), at the end, as the live page draws it (appraisal-core.js docsDefault)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'docs') then
    secs := secs || jsonb_build_array(public.appraisal_section_clean(jsonb_build_object('type', 'docs')));
  end if;
  -- 050: the closing panel (Tim, 1 December 2026): an appraisal written from its set-up with none gets the panel with the standard words,
  -- last, as the live page draws it (appraisal-core.js CLOSER)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'closer') then
    secs := secs || jsonb_build_array(jsonb_build_object('type', 'closer'));
  end if;
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  -- 046: the recommended method's sentence exactly as the set-up wrote it, with the new words and the rest kept (appraisal-core.js REMETHOD)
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
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- 049: Key documents, frozen as they are now: a standard document by its versioned file on the site, a PDF on the property file by its
  -- path (sealed with the other files), a link as typed. A PDF that is no longer on the file, or can't be shared, is left out and listed.
  for di in 0 .. jsonb_array_length(secs) - 1 loop
    if secs->di->>'type' = 'docs' then
      dz := public.ap_docs_seal(secs->di->'items', r.property_id, p_extras);
      secs := jsonb_set(secs, array[di::text, 'items'], dz->'items');
      paths := paths || (dz->'paths'); left_out := left_out || (dz->'left_out');
    end if;
  end loop;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    -- how it compares: Tim's ticked wording only, and it must pass both checks
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    -- another agency's advertisement is a quote: shown only when it passes both checks, otherwise left out and listed for Tim
    ad := null;
    if btrim(c.ad_text) <> '' then
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- Public monthly figures only, never market_sales.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median, 'lower_quartile', mm.lower_quartile,
          'upper_quartile', mm.upper_quartile, 'sales', mm.sales, 'days_to_sell', mm.days_to_sell, 'bands', mm.bands, 'source', mm.source, 'gathered_at', mm.gathered_at)) order by mm.month), '[]'::jsonb)
        into months from public.market_months mm
       where mm.area = marea and mm.month >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role, 'bytes', a.size_bytes)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;
  -- 041: a header from the library: the byte-for-byte copy made at Send in the appraisal's own folder (ap_clip_copy), frozen by path, so
  -- a later change to the library never changes a sent copy. Not copied: left out, and listed for Tim.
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

  -- the mockup's photos: photos on this property's file, not removed, as chosen in the sections
  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  -- Tim's ticked Google reviews, newest first, as they are now: a review that fails either check is left out and listed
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

  -- ── what the look (038) also draws, frozen as it was at sending ──
  -- the vendor's own figures for the "Yours" column, only beside shown comparables (the live page works them out only then)
  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  -- everything that sold in their suburb in the past year, and in suburbs Tim has joined with it as one (039: appraisal_suburb_sales,
  -- the same function Tim's live page reads through agent_appraisal_suburb_sales, so the sealed copy draws what the live page drew)
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  -- Tim's About and contact as the public saw it at that moment (038 site_profile_public: off stays off), its drawn fields only, and his
  -- picture and About images from the copies made at Send (a picture not copied is left out, and listed for Tim)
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

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 8, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

create or replace function public.appraisal_template_clean(p jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare o jsonb := jsonb_build_object('v', 1); k text; h jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return o; end if;
  foreach k in array array['note', 'priceWording', 'method', 'plan', 'plansOff', 'basis', 'dalmore'] loop
    if p ? k then o := o || jsonb_build_object(k, p->k); end if;
  end loop;
  if jsonb_typeof(p->'prep') = 'array' then
    select coalesce(jsonb_agg((select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(a.v) e where e.key in ('what', 'why', 'cost', 'who', 'tag')) order by a.n), '[]'::jsonb)
      into h from jsonb_array_elements(p->'prep') with ordinality as a(v, n) where jsonb_typeof(a.v) = 'object';
    o := o || jsonb_build_object('prep', h);
  end if;
  if jsonb_typeof(p->'words') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'words') e where e.key in ('price', 'sell', 'methods', 'methodsBlurb', 'plans', 'panelTitle', 'panel', 'closing');
    o := o || jsonb_build_object('words', h);
  end if;
  if jsonb_typeof(p->'order') = 'array' then
    select coalesce(jsonb_agg(a.v order by a.n), '[]'::jsonb) into h from jsonb_array_elements(p->'order') with ordinality as a(v, n)
     where jsonb_typeof(a.v) = 'string' and a.v #>> '{}' in ('letter', 'intro', 'heard', 'home', 'buyers', 'prep', 'price', 'sell', 'methods', 'plans', 'panel', 'reviews', 'closing', 'docs');
    o := o || jsonb_build_object('order', h);
  end if;
  if jsonb_typeof(p->'off') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'off') e where e.key in ('sell', 'methods', 'plans', 'panel');
    o := o || jsonb_build_object('off', h);
  end if;
  -- 049: Key documents: a template holds the standard documents and links only (a PDF belongs to one property's file)
  if jsonb_typeof(p->'docs') = 'array' then
    select coalesce(jsonb_agg(i order by n), '[]'::jsonb) into h from jsonb_array_elements(public.ap_docs_items(p->'docs')) with ordinality as a(i, n) where i->>'kind' <> 'file';
    o := o || jsonb_build_object('docs', h);
  end if;
  -- 050: the closing panel's words (the four known keys, text only) and the Your priorities set (public.ap_pri_set)
  if jsonb_typeof(p->'closer') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'closer') e where e.key in ('heading', 'feeBlurb', 'button', 'signoff') and jsonb_typeof(e.value) = 'string';
    o := o || jsonb_build_object('closer', h);
  end if;
  if jsonb_typeof(p->'priorities') = 'object' then o := o || jsonb_build_object('priorities', public.ap_pri_set(p->'priorities')); end if;
  if p ? 'header' then o := o || jsonb_build_object('header', 'claude'); end if;
  if jsonb_typeof(p->'headerOpt') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'headerOpt') e where e.key in ('clip', 'focus', 'zoom', 'bright', 'speed');
    o := o || jsonb_build_object('headerOpt', h);
  end if;
  if p ? 'reviews' then o := o || jsonb_build_object('reviews', jsonb_build_object('on', coalesce(p->'reviews'->>'on', '') = 'true')); end if;
  if p ? 'home' then o := o || jsonb_build_object('home', jsonb_build_object('on', coalesce(p->'home'->>'on', '') = 'true')); end if;
  return o;
end $$;
revoke all on function public.appraisal_template_clean(jsonb) from public, anon, authenticated;

-- ═══════════════ Your priorities: one row per person per appraisal (chain) ═══════════════
create table public.appraisal_priorities (
  id uuid primary key default gen_random_uuid(),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  snapshot_id uuid references public.appraisal_snapshots(id),        -- the copy they last answered from
  email text not null check (length(email) between 3 and 254),
  contact_id uuid references public.crm_contacts(id) on delete set null,
  qset jsonb not null default '{}'::jsonb check (jsonb_typeof(qset) = 'object' and length(qset::text) <= 60000),   -- the set they saw
  started_at timestamptz,
  updated_at timestamptz not null default now(),
  finished_at timestamptz,
  seen_at timestamptz,                                                 -- Tim ticked the Needs you item
  seen_by text,
  corners jsonb not null default '{}'::jsonb check (jsonb_typeof(corners) = 'object' and length(corners::text) <= 2000),           -- Tim's ticks
  suggestions jsonb not null default '{}'::jsonb check (jsonb_typeof(suggestions) = 'object' and length(suggestions::text) <= 60000),  -- AI drafts, with sources
  suggested_at timestamptz,
  suggest_model text,
  unique (chain_id, email)
);
create index appraisal_priorities_property_idx on public.appraisal_priorities (property_id);
create index appraisal_priorities_needs_idx on public.appraisal_priorities (finished_at) where seen_at is null;
alter table public.appraisal_priorities enable row level security;
create policy appraisal_priorities_agent_read on public.appraisal_priorities for select to authenticated using (public.is_agent());
revoke all on table public.appraisal_priorities from public, anon;
revoke insert, update, delete, truncate, trigger, references on table public.appraisal_priorities from authenticated;
grant select on table public.appraisal_priorities to authenticated;
grant all on table public.appraisal_priorities to service_role;

-- the set a person sees for one copy: the sent appraisal's own set-up (it never changes once sent), cleaned, with any question, line or
-- choice holding a link, a phone number or an email left out (the title, opening line and thank-you go back to the standard words)
create function public.ap_pri_for(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare st jsonb; o jsonb;
begin
  select public.ap_pri_set(v.setup->'priorities') into st from public.appraisal_views v where v.id = p_appraisal;
  if st is null then st := public.ap_pri_set(null); end if;
  o := public.ap_pri_set(jsonb_build_object(
    'title', case when public.appraisal_contact_problem(st->>'title') then '' else st->>'title' end,
    'feePreamble', case when public.appraisal_contact_problem(st->>'feePreamble') then '' else st->>'feePreamble' end,
    'thanks', case when public.appraisal_contact_problem(st->>'thanks') then '' else st->>'thanks' end,
    'qs', (select coalesce(jsonb_agg(q order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i)
            where public.appraisal_contact_find(jsonb_build_array(q->'text', q->'help', q->'tick', q->'choices')) is null)));
  return o;
end $$;
revoke all on function public.ap_pri_for(uuid) from public, anon, authenticated;

-- an answer as it may be kept: the wording they saw, the type, and only what the type allows; null when there is nothing in it
create function public.ap_pri_answer(q jsonb, v jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare o jsonb; t text;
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
  if not (o ? 'text' or o ? 'choice' or o ? 'date' or o ? 'ticked') then return null; end if;
  if v->'confirmed' = 'true'::jsonb then o := o || jsonb_build_object('confirmed', true);
  elsif v->'from_suggestion' = 'true'::jsonb then o := o || jsonb_build_object('from_suggestion', true); end if;
  return o;
end $$;
revoke all on function public.ap_pri_answer(jsonb, jsonb) from public, anon, authenticated;

-- only the person who gave a Your priorities answer (or Tim) reads it directly, even when two owners share one contact record (qa_vendor,
-- 028, lets anyone whose email is on the contact read its answers); answers from every other source are untouched by this policy
create function public.qa_priorities_mine(p_ref uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_ref is not null and coalesce(auth.jwt()->>'email', '') <> ''
     and exists (select 1 from public.appraisal_priorities r where r.id = p_ref and r.email = lower(auth.jwt()->>'email'))
$$;
revoke all on function public.qa_priorities_mine(uuid) from public, anon;
grant execute on function public.qa_priorities_mine(uuid) to authenticated;
create policy qa_answers_priorities_own on public.qa_answers as restrictive for select to authenticated
  using (public.is_agent() or source <> 'appraisal_priorities' or public.qa_priorities_mine(source_ref));

-- ═══════════════ the vendor's functions ═══════════════
-- the set for this copy, the person's own answers, and the words of the suggestions Tim ticked to show (never their sources), only for
-- questions they haven't answered. Returns {set, answers, suggestions, finished}.
create function public.vendor_priorities_read(p_snapshot uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); r public.appraisal_priorities; ans jsonb := '{}'::jsonb; sug jsonb := '{}'::jsonb;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select * into r from public.appraisal_priorities where chain_id = s.chain_id and email = em;
  if r.id is not null then
    select coalesce(jsonb_object_agg(a.question_key, a.value), '{}'::jsonb) into ans from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = r.id;
    select coalesce(jsonb_object_agg(e.key, e.value->'answer'), '{}'::jsonb) into sug from jsonb_each(r.suggestions) e
     where e.value->'shown' = 'true'::jsonb and jsonb_typeof(e.value->'answer') = 'object' and not (ans ? e.key);
  end if;
  -- the set without "counts toward" (Tim's triangle is his own: nothing of it reaches the vendor)
  return jsonb_build_object('set', (select jsonb_set(st, '{qs}', (select coalesce(jsonb_agg(q - 'counts' order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i)))
      from (select public.ap_pri_for(s.appraisal_id) as st) z), 'answers', ans, 'suggestions', sug, 'finished', r.finished_at is not null);
end $$;
revoke all on function public.vendor_priorities_read(uuid) from public, anon;
grant execute on function public.vendor_priorities_read(uuid) to authenticated;

-- the person's row for this copy's appraisal, made when they first answer (the set they saw kept with it)
create function public.ap_pri_row(s public.appraisal_snapshots, em text, st jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare rid uuid; cid uuid;
begin
  select pl.contact_id into cid from public.person_links pl join public.property_people pp on pl.source = 'property_people' and pl.source_id = pp.id
   where pp.property_id = s.property_id and pp.email <> '' and lower(pp.email) = em order by pp.position limit 1;
  insert into public.appraisal_priorities as a (chain_id, property_id, snapshot_id, email, contact_id, qset, started_at, updated_at)
    values (s.chain_id, s.property_id, s.id, em, cid, st, now(), now())
  on conflict (chain_id, email) do update set snapshot_id = excluded.snapshot_id, qset = excluded.qset, contact_id = coalesce(a.contact_id, excluded.contact_id),
    started_at = coalesce(a.started_at, now()), updated_at = now()
  returning id into rid;
  return rid;
end $$;
revoke all on function public.ap_pri_row(public.appraisal_snapshots, text, jsonb) from public, anon, authenticated;

-- saves one answer as they go (so a half-finished set is kept), into the question bank for the person and the property. Returns {saved, at}.
create function public.vendor_priorities_save(p_snapshot uuid, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); st jsonb; q jsonb; v jsonb; rid uuid; cid uuid; pos int;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  st := public.ap_pri_for(s.appraisal_id);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key and e->'off' is distinct from 'true'::jsonb;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  v := public.ap_pri_answer(q, p_value);
  if v is null then raise exception 'Add an answer first'; end if;
  -- "confirmed" or "changed from a suggestion" only where Tim ticked a suggestion for this question for this person
  if (v ? 'confirmed' or v ? 'from_suggestion') and not exists (select 1 from public.appraisal_priorities r where r.chain_id = s.chain_id and r.email = em
       and r.suggestions->p_key->'shown' = 'true'::jsonb) then
    raise exception 'There''s no suggestion to confirm for this question';
  end if;
  rid := public.ap_pri_row(s, em, st);
  select contact_id into cid from public.appraisal_priorities where id = rid;
  -- a question of Tim's own joins the bank the first time it is answered (its wording then; each answer keeps the wording its person saw)
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
    values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 700 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers as a (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, s.property_id, cid, v, 'appraisal_priorities', rid, true, em)
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), contact_id = coalesce(a.contact_id, excluded.contact_id), recorded_by = excluded.recorded_by;
  return jsonb_build_object('saved', true, 'at', now());
end $$;
revoke all on function public.vendor_priorities_save(uuid, text, jsonb) from public, anon;
grant execute on function public.vendor_priorities_save(uuid, text, jsonb) to authenticated;

-- they reached the end: recorded once (Tim's Needs you), whatever they answered. Returns {finished}.
create function public.vendor_priorities_finish(p_snapshot uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); rid uuid;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  rid := public.ap_pri_row(s, em, public.ap_pri_for(s.appraisal_id));
  update public.appraisal_priorities set finished_at = coalesce(finished_at, now()) where id = rid;
  return jsonb_build_object('finished', true);
end $$;
revoke all on function public.vendor_priorities_finish(uuid) from public, anon;
grant execute on function public.vendor_priorities_finish(uuid) to authenticated;

-- ═══════════════ Tim's functions ═══════════════
-- his tick on a corner of the triangle (time, motivation, price): his decision, never the portal's
create function public.agent_priorities_corner(p_id uuid, p_corner text, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_priorities;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_corner, '') not in ('time', 'motivation', 'price') then raise exception 'Choose Time, Motivation or Price'; end if;
  update public.appraisal_priorities set corners = corners || jsonb_build_object(p_corner, jsonb_build_object('on', coalesce(p_on, false), 'at', now(), 'by', coalesce(auth.jwt()->>'email', '')))
   where id = p_id returning * into r;
  if r.id is null then raise exception 'Not found'; end if;
  return r.corners;
end $$;
revoke all on function public.agent_priorities_corner(uuid, text, boolean) from public, anon;
grant execute on function public.agent_priorities_corner(uuid, text, boolean) to authenticated;

-- his tick on a suggestion: shown to the vendor ("From what you've told Tim so far: ...") or not
create function public.agent_priorities_show(p_id uuid, p_key text, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_priorities;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_priorities where id = p_id for update;
  if r.id is null or not (r.suggestions ? coalesce(p_key, '')) then raise exception 'Not found'; end if;
  update public.appraisal_priorities set suggestions = jsonb_set(suggestions, array[p_key, 'shown'], to_jsonb(coalesce(p_on, false))) where id = p_id returning * into r;
  return r.suggestions->p_key;
end $$;
revoke all on function public.agent_priorities_show(uuid, text, boolean) from public, anon;
grant execute on function public.agent_priorities_show(uuid, text, boolean) to authenticated;

-- "Done" on the Needs you item
create function public.agent_priorities_seen(p_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.appraisal_priorities set seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, auth.jwt()->>'email') where id = p_id;
  return found;
end $$;
revoke all on function public.agent_priorities_seen(uuid) from public, anon;
grant execute on function public.agent_priorities_seen(uuid) to authenticated;

-- ═══════════════ for the doc-prefill function (the service role only) ═══════════════
-- who the suggestions are for (the people the newest copy went to; before sending, the owners and contacts with an email) and, for each,
-- ONLY what that person has told Tim in writing (their answers to the questions before we meet, the appointment confirmation and the
-- Quiet List seller form: vendor-visible questions, the vendor's own words). Per person, never per contact record: their own Questions
-- before we meet (its contact email is theirs), or an answer they wrote themselves (recorded_by is their email), so a co-owner who shares
-- the contact record never feeds the other's suggestions and the What I heard lines Tim ticked for them to see. Never
-- Tim's notes, the client heart, Relab, a first-visit note or anything agent-only. Returns [{email, set, sources: [{n, kind, question, text}]}].
create function public.appraisal_priorities_inputs(p_chain uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views; sn public.appraisal_snapshots; em text; ems text[] := '{}'; out jsonb := '[]'::jsonb; src jsonb; heard jsonb; st jsonb;
begin
  select * into v from public.appraisal_views where id = p_chain;
  if v.id is null or v.property_id is null then raise exception 'Not found'; end if;
  select * into sn from public.appraisal_snapshots where chain_id = p_chain order by version desc limit 1;
  if sn.id is not null then
    select coalesce(array_agg(lower(r->>'email')), '{}') into ems from jsonb_array_elements(sn.recipients) r;
    select coalesce(jsonb_agg(l), '[]'::jsonb) into heard from jsonb_array_elements(sn.content->'sections') x, jsonb_array_elements(case when jsonb_typeof(x->'items') = 'array' then x->'items' else '[]'::jsonb end) l
     where x->>'type' = 'heard' and jsonb_typeof(l) = 'string';
    st := public.ap_pri_for(sn.appraisal_id);
  else
    select coalesce(array_agg(distinct lower(pp.email)), '{}') into ems from public.property_people pp where pp.property_id = v.property_id and pp.role in ('owner', 'contact') and pp.email <> '';
    select coalesce(jsonb_agg(l), '[]'::jsonb) into heard from jsonb_array_elements(v.sections) x, jsonb_array_elements(public.ap_lines(x->'items')) l where x->>'type' = 'heard';
    st := public.ap_pri_for(v.id);
  end if;
  foreach em in array ems loop
    select coalesce(jsonb_agg(jsonb_build_object('kind', a.source, 'question', q.text, 'text', left(case when jsonb_typeof(a.value) = 'string' then a.value #>> '{}' else a.value::text end, 1500)) order by q.position, a.answered_at), '[]'::jsonb) into src
      from public.qa_answers a join public.qa_questions q on q.key = a.question_key
     where a.property_id = v.property_id and a.by_vendor and q.vendor_visible and a.source in ('questionnaire', 'appointment_confirmation', 'quiet_list_seller_form')
       and ((a.source = 'questionnaire' and exists (select 1 from public.prelistings pl where pl.id = a.source_ref and lower(pl.contact_email) = em))
         or (a.source <> 'questionnaire' and lower(coalesce(a.recorded_by, '')) = em));
    src := src || (select coalesce(jsonb_agg(jsonb_build_object('kind', 'heard', 'question', 'What I heard from you', 'text', left(h #>> '{}', 1500))), '[]'::jsonb) from jsonb_array_elements(heard) h);
    out := out || jsonb_build_array(jsonb_build_object('email', em, 'set', st, 'sources', (select coalesce(jsonb_agg(x || jsonb_build_object('n', i) order by i), '[]'::jsonb) from jsonb_array_elements(src) with ordinality as e(x, i))));
  end loop;
  return out;
end $$;
revoke all on function public.appraisal_priorities_inputs(uuid) from public, anon, authenticated;
grant execute on function public.appraisal_priorities_inputs(uuid) to service_role;

-- saves the AI's suggestions for one person, each checked against its question and with its sources (only the kinds above). A suggestion
-- Tim already ticked to show is kept; the rest are replaced. p_suggestions: {key: {answer: {...}, sources: [{kind, question, text}]}}.
-- Returns the number saved.
create function public.appraisal_priorities_suggest_save(p_chain uuid, p_email text, p_suggestions jsonb, p_model text) returns integer
language plpgsql security definer set search_path = public as $$
declare v public.appraisal_views; sn public.appraisal_snapshots; em text := lower(btrim(coalesce(p_email, ''))); st jsonb; keep jsonb := '{}'::jsonb; k text; x jsonb; q jsonb; a jsonb; srcs jsonb; n int := 0; rid uuid; old jsonb;
begin
  select * into v from public.appraisal_views where id = p_chain;
  if v.id is null or v.property_id is null or em = '' then raise exception 'Not found'; end if;
  if jsonb_typeof(p_suggestions) is distinct from 'object' or length(p_suggestions::text) > 50000 then raise exception 'Bad suggestions'; end if;
  select * into sn from public.appraisal_snapshots where chain_id = p_chain order by version desc limit 1;
  st := public.ap_pri_for(coalesce(sn.appraisal_id, v.id));
  select suggestions into old from public.appraisal_priorities where chain_id = p_chain and email = em;
  select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into keep from jsonb_each(coalesce(old, '{}'::jsonb)) e where e.value->'shown' = 'true'::jsonb;
  for k, x in select e.key, e.value from jsonb_each(p_suggestions) e loop
    continue when keep ? k;
    select e into q from jsonb_array_elements(st->'qs') e where e->>'key' = k and e->'off' is distinct from 'true'::jsonb;
    continue when q is null;
    a := public.ap_pri_answer(q, x->'answer'); continue when a is null;
    a := a - 'q' - 'type' - 'confirmed' - 'from_suggestion';
    select coalesce(jsonb_agg(jsonb_build_object('kind', y->>'kind', 'question', left(coalesce(y->>'question', ''), 300), 'text', left(coalesce(y->>'text', ''), 500))), '[]'::jsonb) into srcs
      from jsonb_array_elements(case when jsonb_typeof(x->'sources') = 'array' then x->'sources' else '[]'::jsonb end) y
     where y->>'kind' in ('questionnaire', 'appointment_confirmation', 'quiet_list_seller_form', 'heard');
    continue when jsonb_array_length(srcs) = 0;   -- a suggestion with nothing the vendor said behind it is never kept
    keep := keep || jsonb_build_object(k, jsonb_build_object('answer', a, 'sources', srcs, 'shown', false, 'at', now()));
    n := n + 1;
  end loop;
  insert into public.appraisal_priorities as r (chain_id, property_id, snapshot_id, email, qset, suggestions, suggested_at, suggest_model)
    values (p_chain, v.property_id, sn.id, em, st, keep, now(), left(coalesce(p_model, ''), 80))
  on conflict (chain_id, email) do update set suggestions = excluded.suggestions, suggested_at = now(), suggest_model = excluded.suggest_model, updated_at = now();
  return n;
end $$;
revoke all on function public.appraisal_priorities_suggest_save(uuid, text, jsonb, text) from public, anon, authenticated;
grant execute on function public.appraisal_priorities_suggest_save(uuid, text, jsonb, text) to service_role;
