-- Rollback test for migration 060 (Works with no signal: the capture key). Run with onboarding/tests/capture-key-rollback.js, which puts
-- the whole migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. Needs 059 applied first
-- (on live it is; on the local stand-in chain: tests/leads-standin.sql, then 058, then 059). The output is the exception message:
-- values in lower case; a line in CAPITALS means a value was wrong or something that should have been refused was allowed. The agent
-- is simulated with request.jwt.claims. Made-up names and addresses only ("Owner One", "21 Signal Street"); nothing sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; r3 jsonb; n int; c0 jsonb; c1 jsonb; b0 text; b1 text; a0 text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; leads0 bigint;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select prosrc into b0 from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  select coalesce(proacl::text, '') into a0 from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  select count(*) into leads0 from public.leads;
  if to_regprocedure('public.agent_lead_met(uuid,uuid)') is null then out := out || 'AGENT_LEAD_MET WAS ALREADY GONE; '; end if;

  execute $mig$__MIGRATION__$mig$;

  -- the function is the file's, and differs from before only by the lines marked 060 (comment lines aside)
  select prosrc into b1 from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  if md5(b1) <> md5($b$__BODY__$b$) then out := out || 'AGENT_LEAD_CREATE IS NOT THE FILE''S; '; end if;
  if md5(regexp_replace(regexp_replace(b1, E'\\n[^\\n]*-- 060[^\\n]*', '', 'g'), E'\\n[ ]*--[^\\n]*', '', 'g')) <> md5(regexp_replace(b0, E'\\n[ ]*--[^\\n]*', '', 'g')) then out := out || 'AGENT_LEAD_CREATE CHANGED MORE THAN THE 060 LINES; '; end if;
  out := out || 'body ' || left(md5(b1), 8) || ' (before ' || left(md5(b0), 8) || '); ';
  -- the same security as before
  select p.prosecdef and p.proconfig = array['search_path=public'] into ok from pg_proc p where p.oid = 'public.agent_lead_create(jsonb)'::regprocedure;
  if not ok then out := out || 'NOT SECURITY DEFINER WITH ITS SEARCH PATH; '; end if;
  if has_function_privilege('anon', 'public.agent_lead_create(jsonb)', 'execute') or not has_function_privilege('authenticated', 'public.agent_lead_create(jsonb)', 'execute') then out := out || 'GRANTS CHANGED; '; end if;
  if (select coalesce(proacl::text, '') from pg_proc where oid = 'public.agent_lead_create(jsonb)'::regprocedure) <> a0 then out := out || 'THE ACL CHANGED: ' || a0 || '; '; end if;
  if to_regprocedure('public.agent_lead_met(uuid,uuid)') is not null then out := out || 'AGENT_LEAD_MET STILL THERE; '; end if;
  if not exists (select 1 from pg_indexes where tablename = 'leads' and indexname = 'leads_client_key' and indexdef ilike '%unique%where (client_key is not null)%') then out := out || 'NO UNIQUE INDEX ON THE KEY; '; end if;
  if (select count(*) from public.leads where client_key is not null) <> 0 or (select count(*) from public.leads) <> leads0 then out := out || 'APPLYING IT CHANGED A LEAD; '; end if;

  perform set_config('request.jwt.claims', agent, true);
  -- not an agent: refused before anything, key or not
  perform set_config('request.jwt.claims', json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
  begin perform public.agent_lead_create('{"kind":"buyer","place":"Opoho","client_key":"k-stranger-0001"}'); out := out || 'A STRANGER SAVED A LEAD; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);

  -- the counts that must not move on a repeat
  c0 := jsonb_build_object('leads', (select count(*) from public.leads), 'props', (select count(*) from public.properties), 'people', (select count(*) from public.crm_contacts),
    'avenues', (select count(*) from public.crm_contact_methods), 'plinks', (select count(*) from public.person_links), 'owners', (select count(*) from public.crm_property_links),
    'notes', (select count(*) from public.property_notes), 'touches', (select count(*) from public.crm_communications), 'steps', (select count(*) from public.crm_tasks));

  -- a key: one lead, the key on it
  r := public.agent_lead_create('{"kind":"seller","address":"21 Signal Street, Kenmure, Dunedin","notes":"Kept on the phone","name":"Owner One","phone":"021 555 0101","email":"owner.one@example.com","client_key":"7f1c2a9e-0b1d-4c55-9a77-000000000001"}');
  if (select client_key from public.leads where id = (r->>'id')::uuid) is distinct from '7f1c2a9e-0b1d-4c55-9a77-000000000001' then out := out || 'THE KEY IS NOT ON THE LEAD; '; end if;
  if r ? 'already_saved' then out := out || 'A FIRST SAVE SAYS ALREADY SAVED; '; end if;
  c1 := jsonb_build_object('leads', (select count(*) from public.leads), 'props', (select count(*) from public.properties), 'people', (select count(*) from public.crm_contacts),
    'avenues', (select count(*) from public.crm_contact_methods), 'plinks', (select count(*) from public.person_links), 'owners', (select count(*) from public.crm_property_links),
    'notes', (select count(*) from public.property_notes), 'touches', (select count(*) from public.crm_communications), 'steps', (select count(*) from public.crm_tasks));
  out := out || 'first send ' || (c1->>'leads')::int - (c0->>'leads')::int || ' lead, ' || (c1->>'people')::int - (c0->>'people')::int || ' person; ';
  -- the same key again (even with other words): the same lead, the same shape, already_saved, nothing made or changed
  r2 := public.agent_lead_create('{"kind":"seller","address":"99 Other Street, Kenmure, Dunedin","notes":"Different words","name":"Owner Nine","phone":"021 555 0199","client_key":"7f1c2a9e-0b1d-4c55-9a77-000000000001"}');
  if r2->>'id' <> r->>'id' or r2->>'property_id' is distinct from r->>'property_id' or (r2->>'already_saved') <> 'true' or (r2->>'file') is distinct from (r->>'file')
     or (r2->'person'->>'contact_id') is distinct from (r->'person'->>'contact_id') then out := out || 'THE REPEAT IS NOT THE SAME LEAD: ' || r2::text || '; '; end if;
  if not (r2 ?& array['id', 'property_id', 'matched', 'made', 'person', 'file']) then out := out || 'THE REPEAT IS NOT IN THE SAME SHAPE; '; end if;
  if jsonb_build_object('leads', (select count(*) from public.leads), 'props', (select count(*) from public.properties), 'people', (select count(*) from public.crm_contacts),
    'avenues', (select count(*) from public.crm_contact_methods), 'plinks', (select count(*) from public.person_links), 'owners', (select count(*) from public.crm_property_links),
    'notes', (select count(*) from public.property_notes), 'touches', (select count(*) from public.crm_communications), 'steps', (select count(*) from public.crm_tasks)) <> c1 then out := out || 'THE REPEAT MADE SOMETHING; '; end if;
  if (select notes from public.leads where id = (r->>'id')::uuid) <> 'Kept on the phone' then out := out || 'THE REPEAT CHANGED THE LEAD; '; end if;
  if exists (select 1 from public.properties where address ilike '99 Other Street%') or exists (select 1 from public.crm_contacts where display_name = 'Owner Nine') then out := out || 'THE REPEAT MADE A PLACE OR A PERSON; '; end if;
  out := out || 'repeat same id ' || (r2->>'id' = r->>'id') || '; ';

  -- no key: exactly as before (two saves, two leads, no key)
  r := public.agent_lead_create('{"kind":"buyer","place":"Opoho","notes":"No key"}');
  r2 := public.agent_lead_create('{"kind":"buyer","place":"Opoho","notes":"No key"}');
  if r->>'id' = r2->>'id' or (select count(*) from public.leads where notes = 'No key' and client_key is null) <> 2 or r ? 'already_saved' then out := out || 'NO KEY DOES NOT BEHAVE AS BEFORE; '; end if;
  -- an empty key is no key
  r := public.agent_lead_create('{"kind":"buyer","place":"Opoho","notes":"Empty key","client_key":""}');
  if (select client_key from public.leads where id = (r->>'id')::uuid) is not null then out := out || 'AN EMPTY KEY WAS STORED; '; end if;
  -- different keys: two leads
  r := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","notes":"Key A","client_key":"key-aaaaaaaa"}');
  r2 := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","notes":"Key B","client_key":"key-bbbbbbbb"}');
  if r->>'id' = r2->>'id' or (select count(*) from public.leads where notes in ('Key A', 'Key B')) <> 2 then out := out || 'DIFFERENT KEYS DID NOT MAKE TWO LEADS; '; end if;
  -- a key that is not a key is refused, and saves nothing
  n := (select count(*) from public.leads);
  begin perform public.agent_lead_create('{"kind":"buyer","place":"Roslyn","client_key":"bad key; drop"}'); out := out || 'A BAD KEY WAS TAKEN; '; exception when others then null; end;
  begin perform public.agent_lead_create('{"kind":"buyer","place":"Roslyn","client_key":"short"}'); out := out || 'A SHORT KEY WAS TAKEN; '; exception when others then null; end;
  if (select count(*) from public.leads) <> n then out := out || 'A REFUSED KEY SAVED SOMETHING; '; end if;
  -- a refusal keeps nothing under the key: the loose match refused, then the same key with "different" saves
  insert into public.properties (address, stage) values ('5 Weak Road, Kenmure, Dunedin', 'appraisal');
  begin perform public.agent_lead_create('{"kind":"seller","address":"5 Weak Rd, Kenmure, Dunedin","client_key":"key-loose-0001"}'); out := out || 'THE LOOSE MATCH WAS NOT REFUSED; ';
  exception when others then if sqlerrm not like '%looks like one on record%' then out := out || 'LOOSE MATCH: ' || sqlerrm || '; '; end if; end;
  if exists (select 1 from public.leads where client_key = 'key-loose-0001') then out := out || 'A REFUSAL KEPT THE KEY; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"5 Weak Rd, Kenmure, Dunedin","different":true,"client_key":"key-loose-0001"}');
  r2 := public.agent_lead_create('{"kind":"seller","address":"5 Weak Rd, Kenmure, Dunedin","different":true,"client_key":"key-loose-0001"}');
  if r->>'id' <> r2->>'id' or (r2->>'already_saved') <> 'true' or (select count(*) from public.properties where address = '5 Weak Rd, Kenmure, Dunedin') <> 1 then out := out || 'THE DIFFERENT-PROPERTY REPEAT MADE A SECOND RECORD; '; end if;
  -- at a property file's address: the repeat says file, as the first did
  r := public.agent_lead_create('{"kind":"seller","address":"5 Weak Road, Kenmure, Dunedin","client_key":"key-file-00001"}');
  r2 := public.agent_lead_create('{"kind":"seller","address":"5 Weak Road, Kenmure, Dunedin","client_key":"key-file-00001"}');
  if (r->>'file') <> 'true' or (r2->>'file') <> 'true' or r2->>'id' <> r->>'id' then out := out || 'THE FILE MARK DIFFERS ON A REPEAT; '; end if;
  -- the unique index holds whatever writes it
  begin update public.leads set client_key = 'key-aaaaaaaa' where notes = 'Key B'; out := out || 'TWO LEADS TOOK ONE KEY; '; exception when unique_violation then null; end;

  -- signed records untouched
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  out := out || 'guard ' || left(g1, 8) || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
