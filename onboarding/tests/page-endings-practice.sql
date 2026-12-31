-- Migration 127's practice run. page-endings-rollback.js puts the migration and its undo in, and writes page-endings-practice.sql. It ends by raising, so nothing is kept.
-- It makes no appraisal and sends nothing: it asks the sealing function (which only reads) what it would seal for every appraisal there is, before and after.
do $rb$
declare out text := ''; bad text := ''; n int := 0; was jsonb; now jsonb; snaps text; views text; said text; acl text; r record;
begin
  -- every build reads the whole Sales library, about a second each on live, so there it is run in three goes, each with a third of the appraisals:
  --   set local app.endings_part = '0';  then '1', then '2'. With no part set it does them all
  create temp table rb_was on commit drop as select v.id, null::jsonb c, null::text e from (select id, (row_number() over (order by id) - 1) % 3 k from public.appraisal_views) v
    where coalesce(current_setting('app.endings_part', true), '') = '' or v.k::text = current_setting('app.endings_part', true);
  for r in select id from rb_was loop begin was := public.appraisal_snapshot_build(r.id, null); update rb_was set c = was where id = r.id; exception when others then said := sqlerrm; update rb_was set e = said where id = r.id; end; end loop;
  select md5(coalesce(string_agg(to_jsonb(s)::text, '|' order by s.id), '')) into snaps from public.appraisal_snapshots s; select md5(coalesce(string_agg(to_jsonb(v)::text, '|' order by v.id), '')) into views from public.appraisal_views v;
  select coalesce(proacl::text, '') || prosecdef::text || provolatile::text || coalesce(array_to_string(proconfig, ','), '') into acl from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if exists (select 1 from rb_was where c is not null and c->'content'->>'look' is distinct from '18') then bad := bad || 'before: not every one at 18; '; end if; n := n + 1;

  execute $m$-- How a page ends (Tim, 31 December 2026: "looks good. for the full appraisals, "Customising Your Campaign" would be a good label for the next step").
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
end $x$;
$m$;

  for r in select * from rb_was loop
    begin now := public.appraisal_snapshot_build(r.id, null); said := null; exception when others then now := null; said := sqlerrm; end;
    if said is distinct from r.e or (r.c is not null and (now->'content'->>'look' is distinct from '19' or jsonb_set(now, '{content,look}', '18') is distinct from r.c)) then bad := bad || 'something other than the look changed on one; '; end if; n := n + 1;
  end loop;
  if snaps is distinct from (select md5(coalesce(string_agg(to_jsonb(s)::text, '|' order by s.id), '')) from public.appraisal_snapshots s) then bad := bad || 'a sent copy changed; '; end if; n := n + 1;
  if views is distinct from (select md5(coalesce(string_agg(to_jsonb(v)::text, '|' order by v.id), '')) from public.appraisal_views v) then bad := bad || 'an appraisal changed; '; end if; n := n + 1;
  if acl is distinct from (select coalesce(proacl::text, '') || prosecdef::text || provolatile::text || coalesce(array_to_string(proconfig, ','), '') from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) then bad := bad || 'who may use it changed; '; end if; n := n + 1;
  begin execute $m$-- How a page ends (Tim, 31 December 2026: "looks good. for the full appraisals, "Customising Your Campaign" would be a good label for the next step").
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
end $x$;
$m$; bad := bad || 'a second time was not refused; '; exception when others then if sqlerrm not like '%has changed since 127 was written%' then bad := bad || 'second time: ' || sqlerrm || '; '; end if; end; n := n + 1;

  execute $u$-- Undoes 127: appraisals sent from here on are sealed at look 18 again. Run it BEFORE the old page goes back. It stops if an appraisal has been sent at look 19, because
-- the page before 127 would draw that one at look 1: leave the new page in place instead (it draws both), or take a copy and ask Tim before going further.
-- With the new page staying, and only the number to go back:  set local app.endings_undo = 'the page still draws look 19';
set local lock_timeout = '5s';
do $x$ declare d text; begin
  if coalesce(current_setting('app.endings_undo', true), '') <> 'the page still draws look 19' and exists (select 1 from public.appraisal_snapshots where (content->>'look')::int >= 19) then
    raise exception 'An appraisal has been sent at look 19, so 127 stays'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '13d5391d2fd0b2cb15f069a27888a4d2' then
    raise exception 'appraisal_snapshot_build has been changed again since 127. Nothing was undone: take its line out by hand'; end if;
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''look'', 19,', '''look'', 18,'); execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '58c55aa80dcd34c74e1542ff3143f363' then
    raise exception '127 undo: appraisal_snapshot_build did not come back as 122 left it'; end if;
end $x$;
$u$;
  for r in select * from rb_was where c is not null loop if public.appraisal_snapshot_build(r.id, null) is distinct from r.c then bad := bad || 'the undo left a difference; '; end if; n := n + 1; end loop;
  raise exception 'ROLLBACK % checks right, % of % could be sealed (part %, % appraisals in all). WRONG: %', n, (select count(*) from rb_was where c is not null), (select count(*) from rb_was), coalesce(nullif(current_setting('app.endings_part', true), ''), 'all'), (select count(*) from public.appraisal_views), coalesce(nullif(bad, ''), 'none');
end $rb$;
