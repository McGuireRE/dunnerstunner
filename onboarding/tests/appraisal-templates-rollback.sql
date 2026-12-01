-- Rollback test for migration 048 (appraisal templates). Run with onboarding/tests/appraisal-templates-rollback.js, which puts the
-- whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is
-- kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs the stand-in chain to 047 (local PostgreSQL only, never
-- live): tests/appraisal-send-standin.sql says how it is built, then 037 and 039 to 047. Invented data only (every name marked RB).
do $t$
declare out text := ''; x text; n int; j jsonb; j2 jsonb; tp uuid; tp2 uuid; rest uuid; hill uuid; aid uuid; aid2 uuid; nprops int;
  fns_before text; views_before text; snaps_before text; trg_before text; create_before text;
begin
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'agent_appraisal_create';
  select coalesce(string_agg(to_jsonb(v)::text, '|' order by id), '') into views_before from public.appraisal_views v;
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  create_before := pg_get_functiondef('public.agent_appraisal_create(uuid,text,text,boolean)'::regprocedure);

  $mig$__MIGRATION__$mig$;

  -- nothing existing changed
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'agent_appraisal_create'
    and p.proname not in ('appraisal_template_clean', 'agent_appraisal_templates_list', 'agent_appraisal_template_save', 'agent_appraisal_template_duplicate', 'agent_appraisal_template_archive', 'agent_appraisal_template_set_default');
  if x is distinct from fns_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select coalesce(string_agg(to_jsonb(v)::text, '|' order by id), '') into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged; '; end if;
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname <> 'appraisal_templates_touch';
  if x is distinct from trg_before then out := out || 'A TRIGGER CHANGED; '; else out := out || 'every trigger kept (the signed-record guards included); '; end if;
  -- agent_appraisal_create: the 034 body plus only the template lines
  x := pg_get_functiondef('public.agent_appraisal_create(uuid,text,text,boolean,uuid)'::regprocedure);
  x := replace(x, ', p_template uuid DEFAULT NULL::uuid', '');
  x := replace(x, E'\n  tset jsonb := jsonb_build_object(''v'', 1); tp public.appraisal_templates;', '');
  x := replace(x, E'\n  if p_template is not null then\n    select * into tp from public.appraisal_templates where id = p_template and archived_at is null;\n    if not found then raise exception ''That template isn''''t available. Choose another''; end if;\n    tset := public.appraisal_template_clean(tp.setup) || jsonb_build_object(''template'', jsonb_build_object(''id'', tp.id, ''name'', tp.name));\n  end if;', '');
  x := replace(x, ', k, tset, ''draft'')', ', k, jsonb_build_object(''v'', 1), ''draft'')');
  if x = create_before then out := out || 'create: the 034 body plus only the template lines; '; else out := out || 'CREATE CHANGED BEYOND THE TEMPLATE; '; end if;
  if to_regprocedure('public.agent_appraisal_create(uuid,text,text,boolean)') is null then out := out || 'the old four-argument create replaced (calls without a template still work by default); '; else out := out || 'TWO CREATE FUNCTIONS; '; end if;

  -- the table: RLS on, Tim reads, nobody writes directly, anon nothing
  if (select relrowsecurity from pg_class where oid = 'public.appraisal_templates'::regclass) then out := out || 'rls on; '; else out := out || 'RLS OFF; '; end if;
  if has_table_privilege('anon', 'public.appraisal_templates', 'select') or has_table_privilege('authenticated', 'public.appraisal_templates', 'insert')
     or has_table_privilege('authenticated', 'public.appraisal_templates', 'update') or has_table_privilege('authenticated', 'public.appraisal_templates', 'delete')
    then out := out || 'TABLE GRANTS TOO WIDE; '; else out := out || 'signed-in users may only read, anon nothing; '; end if;
  select count(*) into n from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_appraisal_templates_list', 'agent_appraisal_template_save', 'agent_appraisal_template_duplicate', 'agent_appraisal_template_archive', 'agent_appraisal_template_set_default', 'agent_appraisal_create', 'appraisal_template_clean')
    and (has_function_privilege('anon', p.oid, 'execute') or not p.prosecdef and p.proname <> 'appraisal_template_clean' or coalesce(array_to_string(p.proconfig, ','), '') not like '%search_path%');
  if n = 0 then out := out || 'functions: security definer, search_path set, never anon; '; else out := out || 'FUNCTION SETTINGS WRONG (' || n || '); '; end if;
  if has_function_privilege('authenticated', 'public.appraisal_template_clean(jsonb)', 'execute') then out := out || 'CLEAN CALLABLE; '; end if;

  -- the seeds
  select count(*) into n from public.appraisal_templates;
  select id into hill from public.appraisal_templates where name = 'Pine Hill suburbs';
  select id into rest from public.appraisal_templates where name = 'Rest of Dunedin';
  if n = 3 and (select suburbs from public.appraisal_templates where id = hill) = array['Pine Hill', 'Liberton', 'Dalmore'] and (select is_default from public.appraisal_templates where id = rest)
     and (select count(*) from public.appraisal_templates where is_default) = 1
     and (select setup->>'dalmore' from public.appraisal_templates where id = hill) = 'true' and (select setup->>'dalmore' from public.appraisal_templates where id = rest) = 'true'
     and (select setup->'home'->>'on' = 'true' and setup->'reviews'->>'on' = 'true' from public.appraisal_templates where name = 'Bespoke')
     and (select bool_and(setup = public.appraisal_template_clean(setup)) from public.appraisal_templates)
    then out := out || 'three seeds: Pine Hill suburbs, Rest of Dunedin the fallback, Bespoke with the extras on, each keeping the Dalmore line (shown only in the Pine Hill suburbs), set-up only; ';
    else out := out || 'SEEDS WRONG; '; end if;
  if exists (select 1 from public.appraisal_templates where (setup::text) ~* '\m(fees?|commissions?)\M' or setup::text ~* '\mas[[:space:]-]+is\M' or setup::text ~ '\mRB\M' or setup::text ~* 'rbvale|@') then out := out || 'SEED WORDING WRONG; '; end if;

  -- inside prep, words, order and off only the known keys survive (the review of dd83f29); the client's APPR.templateClean gives the same
  j := public.appraisal_template_clean('{"v":1,"prep":[{"what":"RB a","why":"RB b","cost":"c","who":"d","tag":"plan","secret":"RB-X","private":"RB-Y"},"RB not an item",5,{"what":"RB e","nested":{"x":1}}],"words":{"price":"RB p","panel":["RB l"],"evil":"RB-Z","closing":"RB c"},"order":["price","nope",3,"panel",{"k":1}],"off":{"panel":true,"price":true,"zz":1},"dalmore":true}'::jsonb);
  if j = '{"v":1,"prep":[{"what":"RB a","why":"RB b","cost":"c","who":"d","tag":"plan"},{"what":"RB e"}],"words":{"price":"RB p","panel":["RB l"],"closing":"RB c"},"order":["price","panel"],"off":{"panel":true},"dalmore":true}'::jsonb
     and public.appraisal_template_clean('{"prep":"RB","words":[1],"order":{"a":1},"off":[1]}'::jsonb) = '{"v":1}'::jsonb
    then out := out || 'nested unknown keys dropped, wrong shapes left out; '; else out := out || 'NESTED CLEAN WRONG: ' || j::text || '; '; end if;

  -- as someone who isn't Tim: refused everywhere, and the table reads empty
  perform set_config('request.jwt.claims', '{"email":"rb-someone@example.test","sub":"00000000-0000-4000-8000-000000000099"}', true);
  n := 0;
  begin perform public.agent_appraisal_templates_list(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_appraisal_template_save(null, 'RB x', null, null); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_appraisal_template_duplicate(hill); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_appraisal_template_archive(hill); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_appraisal_template_set_default(hill); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_appraisal_create(null, 'RB 1 Nope Street, Rbvale', 'standard', false, hill); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  if n = 6 then out := out || 'not Tim: all six refused; '; else out := out || 'NOT TIM GOT THROUGH (' || n || '); '; end if;
  perform set_config('role', 'authenticated', true);
  select count(*) into n from public.appraisal_templates;
  perform set_config('role', 'postgres', true);
  if n = 0 then out := out || 'not Tim reads none; '; else out := out || 'NOT TIM READ TEMPLATES; '; end if;

  -- as Tim
  perform set_config('request.jwt.claims', '{"email":"agent@example.test","sub":"00000000-0000-4000-8000-000000000001"}', true);
  perform set_config('role', 'authenticated', true);
  select count(*) into n from public.appraisal_templates;
  perform set_config('role', 'postgres', true);
  if n = 3 then out := out || 'Tim reads all three; '; else out := out || 'TIM READS ' || n || '; '; end if;
  j := public.agent_appraisal_templates_list();
  if jsonb_array_length(j) = 3 and j->0->>'name' = 'Rest of Dunedin' then out := out || 'list: the fallback first; '; else out := out || 'LIST WRONG: ' || j::text || '; '; end if;
  -- new from blank, rename, suburbs cleaned, anything not set-up left out
  j := public.agent_appraisal_template_save(null, '  RB   lifestyle  ', null, null); tp := (j->>'id')::uuid;
  if j->>'name' = 'RB lifestyle' and j->'setup' = '{"v":1}'::jsonb and not (j->>'is_default')::boolean then out := out || 'new from blank; '; else out := out || 'NEW WRONG: ' || j::text || '; '; end if;
  j := public.agent_appraisal_template_save(tp, 'RB lifestyle blocks', array[' Rbvale ', '', 'rbvale', 'Rb  Hill'], '{"v":1,"note":"RB note","suburb":"Rbvale","preparedFor":"RB owner","ranges":[1],"fields":{"x":1},"tabs":{"reinz":true},"pvideo":{"id":"1"},"heard":{"lines":[{"text":"RB"}]},"buyers":{"text":"RB"},"header":"own","headerOpt":{"asset":"RB-ASSET","clip":"c1","zoom":2,"url":"https://x"},"home":{"on":true,"photos":["p"],"ad":{"title":"RB"}},"reviews":{"on":true,"ids":[1]},"words":{"price":"RB price"},"order":["price"],"off":{"panel":true}}'::jsonb);
  if j->>'name' = 'RB lifestyle blocks' and j->'suburbs' = '["Rbvale", "Rb Hill"]'::jsonb
     and j->'setup' = '{"v":1,"note":"RB note","header":"claude","headerOpt":{"clip":"c1","zoom":2},"home":{"on":true},"reviews":{"on":true},"words":{"price":"RB price"},"order":["price"],"off":{"panel":true}}'::jsonb
    then out := out || 'renamed, suburbs cleaned, set-up only (no suburb, owner, figures, photos, upload or lines heard); '; else out := out || 'SAVE WRONG: ' || j::text || '; '; end if;
  begin perform public.agent_appraisal_template_save(tp, null, null, '{"v":1,"note":"RB sold as is"}'::jsonb); out := out || 'AS IS SAVED; ';
  exception when others then if sqlerrm like '%current condition%' then out := out || '"as is" refused; '; else out := out || 'AS IS ERROR ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_appraisal_template_save(tp, 'RB our fee', null, null); out := out || 'FEE SAVED; ';
  exception when others then if sqlerrm like '%Fees and commission%' then out := out || 'a fee refused; '; else out := out || 'FEE ERROR ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_appraisal_template_save(tp, '   ', null, null); out := out || 'BLANK NAME SAVED; ';
  exception when others then if sqlerrm like 'Give the template a name%' then out := out || 'a blank name refused; '; else out := out || 'NAME ERROR ' || sqlerrm || '; '; end if; end;
  -- duplicate
  j := public.agent_appraisal_template_duplicate(hill); tp2 := (j->>'id')::uuid;
  if j->>'name' = 'Copy of Pine Hill suburbs' and j->'suburbs' = '[]'::jsonb and j->'setup' = (select setup from public.appraisal_templates where id = hill) and not (j->>'is_default')::boolean
    then out := out || 'duplicated; '; else out := out || 'DUPLICATE WRONG; '; end if;
  -- the default
  begin perform public.agent_appraisal_template_archive(rest); out := out || 'DEFAULT ARCHIVED; ';
  exception when others then if sqlerrm like 'This is the fallback%' then out := out || 'the fallback can''t be archived; '; else out := out || 'ARCHIVE ERROR ' || sqlerrm || '; '; end if; end;
  perform public.agent_appraisal_template_set_default(tp);
  if (select array_agg(id) from public.appraisal_templates where is_default) = array[tp] then out := out || 'one fallback at a time; '; else out := out || 'DEFAULT WRONG; '; end if;
  -- archive (never deleted), hidden from the list, can't be changed, used or made the default; restore
  j := public.agent_appraisal_template_archive(tp2);
  if j->>'archived_at' is not null and exists (select 1 from public.appraisal_templates where id = tp2) and jsonb_array_length(public.agent_appraisal_templates_list()) = 4 and jsonb_array_length(public.agent_appraisal_templates_list(true)) = 5
    then out := out || 'archived, kept, listed only when asked; '; else out := out || 'ARCHIVE WRONG; '; end if;
  begin perform public.agent_appraisal_template_save(tp2, 'RB x', null, null); out := out || 'ARCHIVED SAVED; ';
  exception when others then if sqlerrm like 'This template is archived%' then out := out || 'an archived one can''t be changed; '; else out := out || 'ARCHIVED SAVE ERROR ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_appraisal_template_set_default(tp2); out := out || 'ARCHIVED MADE DEFAULT; ';
  exception when others then if sqlerrm like 'This template is archived%' then out := out || 'nor made the fallback; '; else out := out || 'ARCHIVED DEFAULT ERROR ' || sqlerrm || '; '; end if; end;
  select count(*) into nprops from public.properties;
  begin perform public.agent_appraisal_create(null, 'RB 2 Archived Street, Rbvale', 'standard', false, tp2); out := out || 'ARCHIVED USED; ';
  exception when others then if sqlerrm like 'That template isn''t available%' then out := out || 'nor used; '; else out := out || 'ARCHIVED CREATE ERROR ' || sqlerrm || '; '; end if; end;
  if (select count(*) from public.properties) = nprops then out := out || 'nothing made; '; else out := out || 'A PROPERTY WAS MADE; '; end if;
  j := public.agent_appraisal_template_archive(tp2, false);
  if j->>'archived_at' is null then out := out || 'restored; '; else out := out || 'RESTORE WRONG; '; end if;
  -- a new appraisal: a copy of its template's set-up, with which one it began from
  j := public.agent_appraisal_create(null, 'RB 3 Copy Street, Dalmore, Dunedin', 'standard', false, hill); aid := (j->>'appraisal_id')::uuid;
  j2 := (select setup from public.appraisal_views where id = aid);
  if j2 = (select setup from public.appraisal_templates where id = hill) || jsonb_build_object('template', jsonb_build_object('id', hill, 'name', 'Pine Hill suburbs'))
    then out := out || 'a new appraisal gets a copy of its template; '; else out := out || 'COPY WRONG: ' || j2::text || '; '; end if;
  -- a later change to the template never reaches it
  perform public.agent_appraisal_template_save(hill, 'RB Pine Hill renamed', null, '{"v":1,"note":"RB changed later"}'::jsonb);
  if (select setup from public.appraisal_views where id = aid) = j2 then out := out || 'a later template edit leaves it alone; '; else out := out || 'THE APPRAISAL FOLLOWED THE TEMPLATE; '; end if;
  -- no template: exactly as before
  j := public.agent_appraisal_create(null, 'RB 4 Plain Street, Rbvale', 'standard'); aid2 := (j->>'appraisal_id')::uuid;
  if (select setup from public.appraisal_views where id = aid2) = '{"v":1}'::jsonb then out := out || 'no template: as before; '; else out := out || 'NO TEMPLATE WRONG; '; end if;
  -- the rest of what the 034 function did still holds
  begin perform public.agent_appraisal_create(null, 'RB 4 Plain Street, Rbvale', 'standard', false, rest); out := out || 'DUPLICATE ADDRESS MADE; ';
  exception when others then if sqlerrm like 'That address is already on file%' then out := out || 'an address on file still refused; '; else out := out || 'DUP ERROR ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_appraisal_create(null, 'RB 5 As Is Street, Rbvale', 'standard', false, rest); out := out || 'WORDING ADDRESS MADE; ';
  exception when others then if sqlerrm like '%current condition%' then out := out || 'the wording guard still runs; '; else out := out || 'WORDING ERROR ' || sqlerrm || '; '; end if; end;
  raise exception 'ROLLBACK %', out;
end $t$;
