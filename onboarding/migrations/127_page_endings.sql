-- How a page ends (Tim, 31 December 2026: "looks good. for the full appraisals, "Customising Your Campaign" would be a good label for the next step").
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
