-- Rollback test for migration 056 (the DwellHub connection). Run with onboarding/tests/dwellhub-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept and
-- nothing is sent anywhere: no call leaves the database (the cron job is only scheduled, and is gone with the rollback). The output is
-- the exception message: lower case reads as expected; a line in CAPITALS means something was wrong. Needs 054, 055 and 052.
-- Self-contained: it makes every row it needs (invented data only, every address RB). The agent is the first row of public.agents.
do $t$
declare out text := ''; x text; n int; n2 int; j jsonb; r record; v text;
  s1 uuid; s2 uuid; s3 uuid; s4 uuid; lg jsonb; items jsonb; h1 text; cl uuid; g bigint;
  sales_before text; corr_before text; fn_before text; trg_before text; pol_before text; cron_before text; sec_before text; vault_before int;
  agent_email text := (select email from public.agents order by created_at limit 1);
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  vendor text := json_build_object('email', 'rb-vendor@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  st text := 'RBSTATE' || repeat('a', 40); vf text := repeat('v', 64);
begin
  select count(*) || ':' || md5(coalesce(string_agg(md5(to_jsonb(s)::text), ',' order by id), '')) into sales_before from public.market_sales s;
  select count(*) || ':' || md5(coalesce(string_agg(md5(to_jsonb(c)::text), ',' order by id), '')) into corr_before from public.sale_corrections c;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fn_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select string_agg(polrelid::regclass::text || '.' || polname, ',' order by polrelid::regclass::text, polname) into pol_before from pg_policy;
  select string_agg(jobname || '|' || schedule || '|' || md5(command), ',' order by jobname) into cron_before from cron.job;
  select string_agg(name || ':' || md5(value), ',' order by name) into sec_before from public.app_secrets;
  select count(*) into vault_before from vault.secrets;

  $mig$__MIGRATION__$mig$;

  -- ── nothing already there changed ──
  select count(*) || ':' || md5(coalesce(string_agg(md5(to_jsonb(s)::text), ',' order by id), '')) into x from public.market_sales s;
  if x is distinct from sales_before then out := out || 'A STORED SALE CHANGED; '; else out := out || 'every stored sale unchanged; '; end if;
  select count(*) || ':' || md5(coalesce(string_agg(md5(to_jsonb(c)::text), ',' order by id), '')) into x from public.sale_corrections c;
  if x is distinct from corr_before then out := out || 'A CORRECTION CHANGED; '; else out := out || 'corrections unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not like 'dwellhub\_%' and p.proname not in ('agent_dwellhub_status', 'agent_dwellhub_ok');
  if x is distinct from fn_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname <> 'dwellhub_link_touch';
  if x is distinct from trg_before then out := out || 'AN EXISTING TRIGGER CHANGED; '; else out := out || 'every existing trigger unchanged; '; end if;
  select string_agg(polrelid::regclass::text || '.' || polname, ',' order by polrelid::regclass::text, polname) into x from pg_policy;
  if x is distinct from pol_before then out := out || 'THE POLICIES CHANGED; '; else out := out || 'no policy added or changed; '; end if;
  select string_agg(jobname || '|' || schedule || '|' || md5(command), ',' order by jobname) into x from cron.job where jobname <> 'dwellhub-sweep';
  if x is distinct from cron_before then out := out || 'ANOTHER CRON JOB CHANGED; '; else out := out || 'other cron jobs unchanged; '; end if;
  select string_agg(name || ':' || md5(value), ',' order by name) into x from public.app_secrets where name <> 'dwellhub_sweep_cron';
  if x is distinct from sec_before then out := out || 'ANOTHER SECRET CHANGED; '; else out := out || 'other secrets unchanged; '; end if;
  select count(*) into n from vault.secrets;
  if n <> vault_before then out := out || 'THE MIGRATION PUT SOMETHING IN THE VAULT; '; else out := out || 'vault untouched by applying; '; end if;

  -- ── shape: Row Level Security, privileges, functions ──
  for r in select t from unnest(array['dwellhub_link', 'dwellhub_pending', 'dwellhub_sent', 'dwellhub_sends']) t loop
    select relrowsecurity::text into x from pg_class where oid = ('public.' || r.t)::regclass;
    select count(*) into n from information_schema.role_table_grants where table_schema = 'public' and table_name = r.t and grantee in ('anon', 'authenticated', 'service_role', 'PUBLIC');
    select count(*) into n2 from pg_policy where polrelid = ('public.' || r.t)::regclass;
    if x <> 'true' or n <> 0 or n2 <> 0 then out := out || upper(r.t) || ' IS OPEN (rls ' || x || ', grants ' || n || ', policies ' || n2 || '); '; end if;
  end loop;
  out := out || 'four tables: rls on, no policy, nothing granted; ';
  select string_agg(p.proname, ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'dwellhub\_%' or p.proname in ('agent_dwellhub_status', 'agent_dwellhub_ok'))
    and (has_function_privilege('anon', p.oid, 'execute') or (p.proname not in ('agent_dwellhub_status', 'agent_dwellhub_ok') and has_function_privilege('authenticated', p.oid, 'execute')));
  if x is not null then out := out || 'CALLABLE WHEN IT SHOULD NOT BE: ' || x || '; '; else out := out || 'functions: none for anon; only the status for signed-in users; '; end if;
  select string_agg(p.proname, ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'dwellhub\_%' and has_function_privilege('service_role', p.oid, 'execute');
  if x is distinct from 'dwellhub_cron_secret,dwellhub_mark,dwellhub_outbox,dwellhub_pending_put,dwellhub_pending_take,dwellhub_refresh_claim,dwellhub_refresh_release,dwellhub_send_begin,dwellhub_send_end,dwellhub_set_status,dwellhub_tokens_get,dwellhub_tokens_save'
    then out := out || 'THE SERVICE ROLE''S FUNCTIONS ARE NOT AS WRITTEN: ' || coalesce(x, 'none') || '; '; else out := out || 'service role: the twelve it needs, never the raw token reader; '; end if;
  select count(*) into n from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'dwellhub\_%' or p.proname in ('agent_dwellhub_status', 'agent_dwellhub_ok'))
    and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%pg_temp');
  if n <> 0 then out := out || 'A FUNCTION HAS NO SEARCH PATH ENDING IN PG_TEMP (' || n || '); '; else out := out || 'every function sets its search path, pg_temp last; '; end if;
  select schedule || '|' || active::text into x from cron.job where jobname = 'dwellhub-sweep';
  if x is distinct from '17 15 * * *|true' then out := out || 'THE SWEEP JOB IS NOT AS WRITTEN: ' || coalesce(x, 'none') || '; '; else out := out || 'sweep job: daily 15:17 UTC; '; end if;
  if length(public.dwellhub_cron_secret()) <> 64 then out := out || 'THE SWEEP SECRET IS NOT 64 CHARACTERS; '; else out := out || 'sweep secret: 64 characters, made here; '; end if;
  if public.dwellhub_sweep_due() then out := out || 'THE SWEEP IS DUE WITH NO CONNECTION; '; else out := out || 'sweep not due with no connection; '; end if;

  -- ── the address split ──
  if public.dwellhub_addr('12 Rbrata Street') is distinct from array['12', 'Rbrata Street'] or public.dwellhub_addr('2/14B Rbrata Street, Rbvale') is distinct from array['2/14B', 'Rbrata Street']
     or public.dwellhub_addr('10 - 12 Rb Road') is distinct from array['10-12', 'Rb Road'] or public.dwellhub_addr('Flat 2, 14 Rb Road') is distinct from array[null, 'Flat 2, 14 Rb Road']
     or public.dwellhub_addr('Rb Station Road') is distinct from array[null, 'Rb Station Road'] or (public.dwellhub_addr('  '))[2] is not null
     or public.dwellhub_addr('67 A Rbcargill Street') is distinct from array['67 A', 'Rbcargill Street'] or public.dwellhub_addr('1 / 254 B Rbmiddleton Road') is distinct from array['1/254 B', 'Rbmiddleton Road']
     or public.dwellhub_addr('16 Arran Street') is distinct from array['16', 'Arran Street'] or public.dwellhub_addr('19 B Esplanade') is distinct from array['19 B', 'Esplanade']
     or public.dwellhub_addr('7 E Street') is distinct from array['7 E', 'Street']
    then out := out || 'THE ADDRESS SPLIT IS WRONG; '; else out := out || 'address split: number as REINZ writes it ("67 A", "1/254 B", "23B"), street, anything else whole; '; end if;
  -- every live sale: no street left starting with a lone letter, and the forms counted
  select count(*) into n from public.dwellhub_current() c where c.rec->>'street' ~ '^[A-Za-z]\s';
  select count(*) into n2 from public.dwellhub_current() c where c.rec->>'street_number' ~ '\s[A-Za-z]$';
  if n <> 0 then out := out || n || ' LIVE SALES STILL HAVE A LETTER AT THE START OF THE STREET; '; else out := out || 'live: no street starts with a lone letter (' || n2 || ' numbers keep REINZ''s spaced letter); '; end if;

  -- ── who may look ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_dwellhub_status();
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n from public.dwellhub_current();
  if j->>'status' <> 'none' or (j->>'library')::int <> n or (j->>'waiting')::int <> n or (j->>'waiting_known')::int <> 0 or (j->>'held')::int <> 0 or j::text ~* 'token|dha_|dhr_'
    then out := out || 'TIM''S STATUS IS WRONG AT THE START: ' || left(j::text, 200) || '; '; else out := out || 'status at the start: not connected, ' || n || ' sales would be sent, none held; '; end if;
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  begin j := public.agent_dwellhub_status(); out := out || 'A VENDOR SAW THE STATUS; '; exception when others then out := out || 'a vendor: status refused; '; end;
  begin perform 1 from public.dwellhub_link; out := out || 'A VENDOR READ THE LINK; '; exception when others then null; end;
  begin perform 1 from public.dwellhub_sent; out := out || 'A VENDOR READ WHAT WAS SENT; '; exception when others then null; end;
  begin perform public.dwellhub_tokens_get(); out := out || 'A VENDOR CALLED THE TOKEN FUNCTION; '; exception when others then null; end;
  begin perform public.dwellhub_tokens_read(); out := out || 'A VENDOR READ THE TOKENS; '; exception when others then null; end;
  begin perform public.dwellhub_outbox(5, 'all'); out := out || 'A VENDOR READ THE OUTBOX; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);
  begin perform public.dwellhub_tokens_get(); out := out || 'TIM''S BROWSER COULD CALL THE TOKEN FUNCTION; '; exception when others then null; end;
  begin if public.agent_dwellhub_ok() then out := out || 'Tim: the quick check answers yes; '; end if; exception when others then out := out || 'TIM''S QUICK CHECK REFUSED HIM; '; end;
  perform set_config('request.jwt.claims', vendor, true);
  begin perform public.agent_dwellhub_ok(); out := out || 'A VENDOR PASSED THE QUICK CHECK; '; exception when others then out := out || 'a vendor: quick check refused; '; end;
  perform set_config('request.jwt.claims', agent, true);
  begin perform 1 from public.dwellhub_link; out := out || 'TIM''S BROWSER COULD READ THE LINK TABLE; '; exception when others then null; end;
  execute 'reset role'; perform set_config('request.jwt.claims', '', true);
  out := out || 'tables and token functions: closed to vendors and to Tim''s own browser; ';
  begin
    execute 'set local role service_role';
    begin perform public.dwellhub_tokens_read(); out := out || 'THE SERVICE ROLE COULD CALL THE RAW TOKEN READER; '; exception when others then null; end;
    begin perform 1 from public.dwellhub_link; out := out || 'THE SERVICE ROLE COULD READ THE LINK TABLE DIRECTLY; '; exception when others then null; end;
    begin j := public.dwellhub_tokens_get(); out := out || 'the service role: its own functions only, never a table or the raw reader; '; exception when others then out := out || 'THE SERVICE ROLE COULD NOT CALL ITS OWN FUNCTION; '; end;
    execute 'reset role';
  exception when others then execute 'reset role'; out := out || 'COULD NOT ACT AS THE SERVICE ROLE (' || sqlerrm || '); '; end;

  -- ── what is sent: sale facts only ──
  select string_agg(distinct k, ',' order by k) into x from public.dwellhub_current() c, jsonb_object_keys(c.rec) k;
  if exists (select 1 from public.dwellhub_current() c, jsonb_object_keys(c.rec) k where k not in ('id', 'street_number', 'street', 'suburb', 'sale_price', 'sale_date', 'days_to_sell', 'category', 'method', 'bedrooms', 'floor_area', 'land_area_m2'))
    then out := out || 'SOMETHING ELSE WOULD BE SENT: ' || x || '; '; else out := out || 'sent fields: ' || coalesce(x, 'none') || '; '; end if;
  if exists (select 1 from public.dwellhub_current() c where c.rec->>'street' is null or c.rec->>'suburb' is null or (c.rec->>'sale_price')::int < 1000 or c.rec->>'sale_date' !~ '^\d{4}-\d\d-\d\d$' or length(c.rec->>'id') <> 36)
    then out := out || 'A SALE WOULD GO WITHOUT WHAT DWELLHUB NEEDS; '; else out := out || 'every sale has id, street, suburb, price and date; '; end if;
  if exists (select 1 from public.dwellhub_current() c join public.market_sales ms on ms.id = c.sale_id where ms.left_out) then out := out || 'A LEFT-OUT SALE WOULD BE SENT; '; else out := out || 'left-out sales are not sent; '; end if;

  -- ── the round trip ──
  perform public.dwellhub_pending_put(st, vf, agent_email);
  v := public.dwellhub_pending_take(st, 'rb-someone-else@example.com');
  if v is not null then out := out || 'ANOTHER PERSON TOOK THE VERIFIER; '; end if;
  if public.dwellhub_pending_take(st, agent_email) is not null then out := out || 'A STATE WORKED TWICE; '; else out := out || 'a state tried by someone else is spent; '; end if;
  perform public.dwellhub_pending_put(st, vf, agent_email);
  v := public.dwellhub_pending_take(st, agent_email);
  if v is distinct from vf or public.dwellhub_pending_take(st, agent_email) is not null then out := out || 'THE VERIFIER DID NOT COME BACK ONCE; '; else out := out || 'the verifier comes back once, to the person who started; '; end if;
  perform public.dwellhub_pending_put(st, vf, agent_email); update public.dwellhub_pending set created_at = now() - interval '16 minutes';
  if public.dwellhub_pending_take(st, agent_email) is not null then out := out || 'AN OLD STATE STILL WORKED; '; else out := out || 'a state older than 15 minutes is refused; '; end if;

  -- ── the tokens: in the vault, one refresh at a time ──
  j := public.dwellhub_tokens_get();
  if j->>'status' <> 'none' or j->>'access' is not null then out := out || 'TOKENS BEFORE ANY CONNECTION; '; end if;
  if (public.dwellhub_refresh_claim()->>'ok')::boolean then out := out || 'A REFRESH CLAIM WITH NO CONNECTION; '; end if;
  perform public.dwellhub_tokens_save('dha_RBACCESS1', 3600, 'dhr_RBREFRESH1', 2592000, agent_email);
  j := public.dwellhub_tokens_get();
  if j->>'status' <> 'connected' or j->>'access' <> 'dha_RBACCESS1' or j::text like '%dhr_%' or (j->>'refreshing')::boolean
     or (j->>'access_expires_at')::timestamptz not between now() + interval '59 minutes' and now() + interval '61 minutes'
    then out := out || 'THE SAVED TOKENS DID NOT READ BACK RIGHT: ' || left(regexp_replace(j::text, 'dh[ar]_\w+', 'x', 'g'), 200) || '; '; else out := out || 'connected: the access token reads back, the refresh token never; '; end if;
  select count(*) into n from vault.secrets where name = 'dwellhub_tokens';
  if n <> 1 or exists (select 1 from public.dwellhub_link l where to_jsonb(l)::text ~ 'dha_|dhr_') or (select secret from vault.secrets where name = 'dwellhub_tokens') like '%dhr_%'
    then out := out || 'THE TOKENS ARE NOT ONLY IN THE VAULT, ENCRYPTED; '; else out := out || 'tokens: one vault secret, encrypted at rest, none in any table; '; end if;
  g := (public.dwellhub_tokens_get()->>'gen')::bigint;
  j := public.dwellhub_refresh_claim(); cl := (j->>'claim')::uuid;
  if not (j->>'ok')::boolean or j->>'refresh' <> 'dhr_RBREFRESH1' or cl is null then out := out || 'THE FIRST CLAIM DID NOT GET THE REFRESH TOKEN AND A CLAIM ID; '; end if;
  j := public.dwellhub_refresh_claim();
  if (j->>'ok')::boolean or j->>'state' <> 'busy' or j ? 'refresh' then out := out || 'A SECOND CLAIM GOT THROUGH: ' || (j - 'refresh')::text || '; '; else out := out || 'one refresh at a time: the second claim is told busy and gets no token; '; end if;
  perform public.dwellhub_refresh_release(gen_random_uuid());
  if (public.dwellhub_refresh_claim()->>'ok')::boolean then out := out || 'ANOTHER RUN RELEASED THIS RUN''S CLAIM; '; end if;
  perform public.dwellhub_refresh_release(cl);
  j := public.dwellhub_refresh_claim(); cl := (j->>'claim')::uuid;
  if not (j->>'ok')::boolean then out := out || 'A RELEASED CLAIM COULD NOT BE TAKEN AGAIN; '; end if;
  if public.dwellhub_tokens_save('dha_RBWRONG', 3600, 'dhr_RBWRONG', 2592000, null, gen_random_uuid()) then out := out || 'A REFRESH SAVED UNDER ANOTHER CLAIM; '; end if;
  if not public.dwellhub_tokens_save('dha_RBACCESS2', 3600, 'dhr_RBREFRESH2', 2592000, null, cl) then out := out || 'A REFRESH UNDER ITS OWN CLAIM WAS REFUSED; '; end if;
  j := public.dwellhub_tokens_get();
  if j->>'access' <> 'dha_RBACCESS2' or (j->>'refreshing')::boolean or (select connected_by from public.dwellhub_link) <> agent_email or (j->>'gen')::bigint <> g
    then out := out || 'A REFRESH DID NOT SAVE THE NEW PAIR AND RELEASE; '; else out := out || 'a refresh saves only under its own claim, keeps the generation, and releases; '; end if;
  if public.dwellhub_tokens_save('dha_RBAGAIN', 3600, 'dhr_RBAGAIN', 2592000, null, cl) then out := out || 'A CLAIM WAS USED TWICE; '; end if;
  select count(*) into n from vault.secrets where name = 'dwellhub_tokens';
  if n <> 1 then out := out || 'A REFRESH MADE A SECOND VAULT SECRET; '; end if;
  -- waiting keeps the tokens; a status that is not one of the five is refused
  perform public.dwellhub_set_status('waiting', 'RB waiting');
  j := public.dwellhub_tokens_get();
  if j->>'status' <> 'waiting' or j->>'access' <> 'dha_RBACCESS2' then out := out || 'WAITING LOST THE TOKENS; '; else out := out || 'waiting keeps the connection; '; end if;
  begin perform public.dwellhub_set_status('rb-other', ''); out := out || 'AN UNKNOWN STATUS WAS TAKEN; '; exception when others then null; end;
  if public.dwellhub_set_status('reconnect', 'RB old run', g - 1) or (select status from public.dwellhub_link) <> 'waiting' then out := out || 'AN OLD GENERATION CHANGED THE STATUS; '; else out := out || 'a run from an older generation changes nothing; '; end if;
  perform public.dwellhub_set_status('connected', '', g);
  -- review finding 1: a refresh out when Tim taps Stop. The late answer is dropped and it stays stopped.
  j := public.dwellhub_refresh_claim(); cl := (j->>'claim')::uuid;
  perform public.dwellhub_set_status('stopped', 'RB stopped mid refresh');
  if public.dwellhub_tokens_save('dha_RBLATE', 3600, 'dhr_RBLATE', 2592000, null, cl) or (select status from public.dwellhub_link) <> 'stopped'
     or exists (select 1 from vault.secrets where name = 'dwellhub_tokens') or public.dwellhub_sweep_due()
    then out := out || 'A LATE REFRESH UNDID THE STOP; '; else out := out || 'Stop during a refresh: the late pair is dropped, still stopped, no tokens; '; end if;
  if public.dwellhub_set_status('connected', '', null) then out := out || 'A STOPPED CONNECTION WAS SET CONNECTED WITHOUT TOKENS; '; end if;
  -- and Tim connecting again while an old run's refresh is out: the old run can neither save over nor wipe the new connection
  perform public.dwellhub_tokens_save('dha_RBOLD', 3600, 'dhr_RBOLD', 2592000, agent_email); g := (public.dwellhub_tokens_get()->>'gen')::bigint;
  j := public.dwellhub_refresh_claim(); cl := (j->>'claim')::uuid;
  perform public.dwellhub_tokens_save('dha_RBNEW', 3600, 'dhr_RBNEW', 2592000, agent_email);
  if public.dwellhub_tokens_save('dha_RBLATE', 3600, 'dhr_RBLATE', 2592000, null, cl) or public.dwellhub_set_status('reconnect', 'RB old run lost its answer', g)
     or public.dwellhub_tokens_get()->>'access' <> 'dha_RBNEW' or (select status from public.dwellhub_link) <> 'connected'
    then out := out || 'AN OLD RUN TOUCHED THE NEW CONNECTION; '; else out := out || 'connecting again: an old run can neither save over nor wipe the new connection; '; end if;
  -- a claim nobody finished: the token may have been used, so it is thrown away
  perform public.dwellhub_refresh_claim(); update public.dwellhub_link set refresh_claimed_at = now() - interval '3 minutes';
  j := public.dwellhub_refresh_claim();
  select count(*) into n from vault.secrets where name = 'dwellhub_tokens';
  if (j->>'ok')::boolean or j->>'state' <> 'reconnect' or n <> 0 or (select status from public.dwellhub_link) <> 'reconnect' or public.dwellhub_tokens_get()->>'access' is not null
    then out := out || 'A STALE REFRESH DID NOT END THE CONNECTION; '; else out := out || 'a refresh left unfinished for 2 minutes: reconnect, tokens thrown away; '; end if;
  -- connecting again keeps what was sent, and stopping throws the tokens away
  perform public.dwellhub_tokens_save('dha_RBACCESS3', 3600, 'dhr_RBREFRESH3', 2592000, agent_email);

  -- ── sending: the outbox and DwellHub's answers ──
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, floor_m2, land_m2, property_type, days_to_sell, source, source_ref, method)
    values ('Rbvale', current_date + 1, 610000, '12 Rbrata Street', 3, 140.5, 607, 'Residence', 24, 'other', 'RB-DH-1', 'Auction') returning id into s1;
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref) values ('Rbvale', current_date + 1, 720000, '2/14B Rbrata Street, Rbvale', 'other', 'RB-DH-2') returning id into s2;
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref) values ('Rbvale', current_date + 1, 830000, 'Flat 3, 9 Rbrata Street', 'other', 'RB-DH-3') returning id into s3;
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref) values ('Rbvale', current_date + 1, 500, '1 Rbtoken Street', 'other', 'RB-DH-4') returning id into s4;
  j := public.dwellhub_outbox(5, 'trial');
  if jsonb_array_length(j->'items') <> 5 or (j->>'waiting')::int <> (select count(*) from public.dwellhub_current())
     or not (j->'items' @> jsonb_build_array(jsonb_build_object('id', s1)) and j->'items' @> jsonb_build_array(jsonb_build_object('id', s2)) and j->'items' @> jsonb_build_array(jsonb_build_object('id', s3)))
     or j->'items' @> jsonb_build_array(jsonb_build_object('id', s4))
    then out := out || 'THE TRIAL BATCH IS NOT THE FIVE NEWEST: ' || left(j::text, 300) || '; '; else out := out || 'a trial: the five newest, and a $500 sale is never sent; '; end if;
  select i->'rec' into lg from jsonb_array_elements(j->'items') i where i->>'id' = s1::text;
  if lg is distinct from jsonb_build_object('id', s1::text, 'street_number', '12', 'street', 'Rbrata Street', 'suburb', 'Rbvale', 'sale_price', 610000, 'sale_date', to_char(current_date + 1, 'YYYY-MM-DD'),
       'days_to_sell', 24, 'category', 'Residence', 'method', 'Auction', 'bedrooms', 3, 'floor_area', 140.5, 'land_area_m2', 607.0)
    then out := out || 'A SALE''S RECORD IS NOT AS DWELLHUB READS IT: ' || lg::text || '; '; else out := out || 'a sale''s record: DwellHub''s fields exactly; '; end if;
  if (public.dwellhub_outbox(500, 'known')->>'waiting')::int <> 0 then out := out || 'KNOWN SCOPE OFFERED A NEW SALE; '; else out := out || 'before the full send, a change-only send offers nothing new; '; end if;
  begin perform public.dwellhub_outbox(5, 'everything'); out := out || 'AN UNKNOWN SCOPE WAS TAKEN; '; exception when others then null; end;
  lg := public.dwellhub_send_begin('trial', agent_email);
  if lg->>'send_id' !~ '^portal-\d{4}-\d\d-\d\d-[0-9a-f]{8}$' then out := out || 'THE SEND ID IS NOT AS WRITTEN; '; end if;
  select jsonb_agg(jsonb_build_object('id', i->>'id', 'hash', i->>'hash')) into items from jsonb_array_elements(j->'items') i where i->>'id' in (s1::text, s2::text, s3::text);
  j := public.dwellhub_mark((lg->>'id')::uuid, items, jsonb_build_array(
    jsonb_build_object('id', s1::text, 'status', 'added'), jsonb_build_object('id', s2::text, 'status', 'added'),
    jsonb_build_object('id', s3::text, 'status', 'rejected', 'reason', 'RB reason'),
    jsonb_build_object('id', gen_random_uuid()::text, 'status', 'added'), jsonb_build_object('id', 'not-an-id', 'status', 'added')));
  perform public.dwellhub_send_end((lg->>'id')::uuid, '', false);
  select count(*) into n from public.dwellhub_sent;
  if n <> 3 or j is distinct from '{"added":2,"rejected":1}'::jsonb or (select added || '/' || rejected || '/' || (finished_at is not null)::text from public.dwellhub_sends where id = (lg->>'id')::uuid) <> '2/1/true'
    then out := out || 'DWELLHUB''S ANSWERS WERE NOT FILED RIGHT: ' || j::text || ' rows ' || n || '; '; else out := out || 'answers filed: two added, one rejected, strangers ignored, the log counted; '; end if;
  j := public.dwellhub_outbox(500, 'known');
  if (j->>'waiting')::int <> 0 then out := out || 'A SENT OR REJECTED SALE WAS OFFERED AGAIN UNCHANGED; '; else out := out || 'nothing is sent twice unchanged, a rejected sale included; '; end if;
  -- Tim corrects a sale: it goes again; his note never does
  select hash into h1 from public.dwellhub_sent where sale_id = s1;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_sale_correct(s1, 'bedrooms', to_jsonb('4'::text), 'RB PRIVATE NOTE');
  perform public.agent_sale_correct(s3, 'address', to_jsonb('9 Rbrata Street'::text), '');
  j := public.agent_dwellhub_status();
  perform set_config('request.jwt.claims', '', true);
  if (j->>'held')::int <> 2 or (j->>'waiting_known')::int <> 2 or jsonb_array_length(j->'rejected') <> 1 or j->'rejected'->0->>'reason' <> 'RB reason' or jsonb_array_length(j->'sends') <> 1
    then out := out || 'TIM''S STATUS AFTER A TRIAL IS WRONG: ' || left(j::text, 300) || '; '; else out := out || 'status: 2 held, 2 changes waiting, the rejected sale and its reason, the send; '; end if;
  j := public.dwellhub_outbox(500, 'known');
  if jsonb_array_length(j->'items') <> 2 or j::text like '%RB PRIVATE NOTE%' or not exists (select 1 from jsonb_array_elements(j->'items') i where i->>'id' = s1::text and (i->'rec'->>'bedrooms')::int = 4 and i->>'hash' <> h1)
     or not exists (select 1 from jsonb_array_elements(j->'items') i where i->>'id' = s3::text and i->'rec'->>'street_number' = '9')
    then out := out || 'A CORRECTION DID NOT GO AGAIN AS CORRECTED: ' || left(j::text, 300) || '; '; else out := out || 'a correction goes again with Tim''s value; a fixed rejected sale goes again; no note; '; end if;
  select jsonb_agg(jsonb_build_object('id', i->>'id', 'hash', i->>'hash')) into items from jsonb_array_elements(j->'items') i;
  -- review finding 3: DwellHub refuses s1's change, so it still holds the earlier version
  perform public.dwellhub_mark((lg->>'id')::uuid, items, jsonb_build_array(jsonb_build_object('id', s1::text, 'status', 'rejected', 'reason', 'RB clash'), jsonb_build_object('id', s3::text, 'status', 'added')));
  if (select held_hash from public.dwellhub_sent where sale_id = s1) is distinct from h1 or (select status from public.dwellhub_sent where sale_id = s1) <> 'rejected'
    then out := out || 'A REFUSED CHANGE LOST WHAT DWELLHUB HOLDS; '; else out := out || 'a refused change: still held at the earlier version; '; end if;
  -- left out of appraisals: removed from DwellHub; counted again: sent again
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_market_sale_leave_out(s2, true);
  perform set_config('request.jwt.claims', '', true);
  j := public.dwellhub_outbox(500, 'known');
  if jsonb_array_length(j->'items') <> 1 or j->'items'->0->'rec' is distinct from jsonb_build_object('id', s2::text, 'deleted', true)
    then out := out || 'A LEFT-OUT SALE WAS NOT SENT AS A REMOVAL: ' || left(j::text, 200) || '; '; else out := out || 'left out: sent as a removal, and nothing but its id; '; end if;
  perform public.dwellhub_mark((lg->>'id')::uuid, jsonb_build_array(jsonb_build_object('id', s2::text, 'hash', null)), jsonb_build_array(jsonb_build_object('id', s2::text, 'status', 'removed')));
  if exists (select 1 from public.dwellhub_sent where sale_id = s2) or (public.dwellhub_outbox(500, 'known')->>'waiting')::int <> 0 then out := out || 'A REMOVED SALE IS STILL HELD; '; else out := out || 'removed: no longer held; '; end if;
  -- a sale Tim removes from the library altogether
  perform set_config('request.jwt.claims', agent, true);
  delete from public.market_sales where id = s1;
  perform set_config('request.jwt.claims', '', true);
  j := public.dwellhub_outbox(500, 'known');
  if jsonb_array_length(j->'items') <> 1 or j->'items'->0->'rec' is distinct from jsonb_build_object('id', s1::text, 'deleted', true) then out := out || 'A SALE REMOVED FROM THE LIBRARY WAS NOT SENT AS A REMOVAL; '; else out := out || 'removed from the library after a refused change: the removal still goes; '; end if;
  -- the first full send is done only when a full send ends cleanly with nothing waiting
  perform public.dwellhub_send_end((lg->>'id')::uuid, '', true);
  if (select full_sent_at from public.dwellhub_link) is not null then out := out || 'FULL SEND MARKED DONE WITH SALES WAITING; '; end if;
  insert into public.dwellhub_sent (sale_id, hash, held_hash, status) select c.sale_id, c.hash, c.hash, 'added' from public.dwellhub_current() c on conflict (sale_id) do update set hash = excluded.hash, held_hash = excluded.held_hash, status = 'added';
  delete from public.dwellhub_sent where sale_id = s1;
  perform public.dwellhub_send_end((lg->>'id')::uuid, 'RB error', true);
  if (select full_sent_at from public.dwellhub_link) is not null then out := out || 'FULL SEND MARKED DONE AFTER AN ERROR; '; end if;
  perform public.dwellhub_send_end((lg->>'id')::uuid, '', false);
  if (select full_sent_at from public.dwellhub_link) is not null then out := out || 'FULL SEND MARKED DONE BY A PARTIAL SEND; '; end if;
  perform public.dwellhub_send_end((lg->>'id')::uuid, '', true);
  if (select full_sent_at from public.dwellhub_link) is null or not public.dwellhub_sweep_due() then out := out || 'FULL SEND NOT MARKED DONE; '; else out := out || 'first full send: marked done only when all is sent cleanly; then the sweep is due; '; end if;
  -- after the full send a change-only send takes new sales too (the function asks for 'all')
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref) values ('Rbvale', current_date + 2, 640000, '30 Rbrata Street', 'other', 'RB-DH-5');
  if (public.dwellhub_outbox(500, 'all')->>'waiting')::int <> 1 then out := out || 'A NEW SALE AFTER THE FULL SEND IS NOT WAITING; '; else out := out || 'after it, a new sale waits to go by itself; '; end if;

  -- stop: the tokens go, what was sent is kept for a reconnection
  select count(*) into n from public.dwellhub_sent;
  perform public.dwellhub_set_status('stopped', 'RB stopped');
  select count(*) into n2 from vault.secrets where name = 'dwellhub_tokens';
  if n2 <> 0 or public.dwellhub_tokens_get()->>'access' is not null or (select count(*) from public.dwellhub_sent) <> n or public.dwellhub_sweep_due()
    then out := out || 'STOP DID NOT THROW THE TOKENS AWAY AND KEEP THE RECORD; '; else out := out || 'stopped: tokens thrown away, the record of what was sent kept, no sweep; '; end if;

  raise exception 'ROLLBACK %', out;
end $t$;
