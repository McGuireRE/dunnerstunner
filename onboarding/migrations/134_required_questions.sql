-- 134: each question on an appraisal is required or can be skipped, in place of one setting for them all (Tim, 1 January 2027: "i would like to select
-- which questions are required, and which can be skipped"). Two functions learn one more thing about a question: must, true or false. No table, no column
-- and no row changes. A set written before this has no must, so each of its questions takes the set's old mode: nothing set up or sent behaves differently.
-- mode is still said, for a page that was open before this: none, must when every question asked is required, and skip otherwise. The same rules as
-- src/asks-core.js (clean, face); tests/asks-local.js compares the two. Needs 128. Goes on BEFORE the page: the page before this one reads
-- and asks the same with it. Neither old half keeps his choices though: a tab still open on the old page saves without them, so his devices are reloaded once
-- the page is on, and the new page with the old functions would lose them too.
set local lock_timeout = '5s';
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.ask_set(jsonb)', '48aff6adf64ba3faf3fd09eab40d1728', $b$pick text; note text; md text;
begin$b$, $a$pick text; note text; md text; dm jsonb;
begin$a$),
    ('public.ask_set(jsonb)', '', $b$else 'skip' end;
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('v', 1, 'mode', md, 'qs', std); end if;$b$, $a$else 'skip' end;
  dm := to_jsonb(md = 'must');   -- 134: what a question that doesn't say takes
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('v', 1, 'mode', md, 'qs', (select jsonb_agg(case when e->'keep' = 'true'::jsonb then e else e || jsonb_build_object('must', dm) end order by i) from jsonb_array_elements(std) with ordinality as a(e, i))); end if;$a$),
    ('public.ask_set(jsonb)', '', $b$n := n || jsonb_build_object('off', q->'off' is not distinct from 'true'::jsonb);$b$, $a$n := n || jsonb_build_object('off', q->'off' is not distinct from 'true'::jsonb, 'must', case when jsonb_typeof(q->'must') = 'boolean' then q->'must' else dm end);$a$),
    ('public.ask_set(jsonb)', '', $b$jsonb_agg(e || '{"off":true}'::jsonb order by i)$b$, $a$jsonb_agg(e || jsonb_build_object('off', true, 'must', dm) order by i)$a$),
    ('public.ask_set(jsonb)', '', $b$'[]'::jsonb);
  return jsonb_build_object('v', 1, 'mode', md,$b$, $a$'[]'::jsonb);
  if md <> 'none' then select case bool_and(e->'must' = 'true'::jsonb) when true then 'must' when false then 'skip' else md end into md from jsonb_array_elements(body) e where e->'off' = 'false'::jsonb; end if;
  return jsonb_build_object('v', 1, 'mode', md,$a$),
    ('public.ask_face(jsonb,boolean)', '20d3c6b6f58f7960bcc0b915d0986a0e', $b$'when', q->'when', 'keep', q->'keep');$b$, $a$'when', q->'when', 'keep', q->'keep') || case when q ? 'must' then jsonb_build_object('must', q->'must') else '{}'::jsonb end;$a$)
  ) as z(fn, was, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '134: % isn''t as 128 left it', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '134: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
  end loop;
end $x$;
