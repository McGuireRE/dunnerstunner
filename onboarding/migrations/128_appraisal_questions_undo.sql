-- Undoes 128: appraisals sent from here on are sealed at look 19 again, and the functions go back to what they were. Run it BEFORE the old page goes back. It stops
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
end $x$;
