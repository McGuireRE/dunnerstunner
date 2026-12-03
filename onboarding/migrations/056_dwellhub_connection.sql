-- 056: SL4, the DwellHub connection (Tim, 3 December 2026: "build it now"). The portal sends the Sales library's sales to DwellHub's
-- agent data intake, as any agent's own system would (DwellHub's brief: docs/portal-connection-brief.md in the DwellHub code, change
-- 381). DwellHub is a separate company: no shared database, code or keys, and DwellHub never calls the portal.
--
-- Additive only: four new tables, new functions, one secret in Supabase Vault (made at the first connection, never by this file), one
-- row in app_secrets (052) and one daily cron job. Nothing existing is changed or dropped; no sale, correction or note is written.
-- Applying it sends nothing: there is no connection until Tim taps Connect DwellHub and approves on DwellHub.
--
--   dwellhub_link      one row: where the connection stands (none, connected, waiting = DwellHub wants its updated undertaking ticked,
--                      reconnect, stopped), when the tokens end, the one-at-a-time refresh claim, and when the first full send finished.
--                      The tokens themselves are never in a table: they are one secret in Supabase Vault (encrypted at rest), read only
--                      by the security-definer functions below, which only the service role (the dwellhub function) may call.
--   dwellhub_pending   a connection being asked for: the state and the verifier the function made, for the 15 minutes the round trip
--                      may take. Taken once; old ones are swept.
--   dwellhub_sent      what DwellHub holds from the portal: one row per sale sent, with the fingerprint of what was sent and DwellHub's
--                      answer. A sale is sent again only when what would be sent differs; a sale that has left what is sent (removed
--                      from the library, or "Leave out of appraisals": not a true market sale) is sent as a removal.
--   dwellhub_sends     Tim's log: one line per send (added, changed, unchanged, removed, not found, rejected, or why it stopped).
--   dwellhub_current() what is sent: every sale the library counts, through the one reader (Tim's corrections applied, no notes), as
--                      DwellHub's fields. Sale facts only: no photos, no advertisement wording, no names, no listing reference.
--   dwellhub_outbox / dwellhub_mark   the next batch (removals first, then new and changed sales), and filing DwellHub's answers.
--   agent_dwellhub_status()   Tim's screen. Never returns a token.
--   cron "dwellhub-sweep"     once a day, only when connected and the first full send is done: posts to the dwellhub function, which
--                      sends anything changed and keeps the connection alive. Its secret is made here by the database (as 052).
--
--   generations         every fresh connection, stop and reconnect moves dwellhub_link.gen on, and each refresh holds a claim id. A
--                      refresh is saved only while its own claim is current and the connection is still connected or waiting, and a
--                      status change from a running call only while the generation it started with is current. So a slow call can never
--                      undo Tim's Stop, or overwrite or wipe a newer connection (review of 3 December 2026, finding 1).
--   held                dwellhub_sent.held_hash is the last version DwellHub took; hash is the last one sent. A change DwellHub refuses
--                      leaves the sale held, so a later removal is still sent (review finding 3).
--
-- Nothing here is granted to anon or authenticated except agent_dwellhub_status and agent_dwellhub_ok (both check is_agent()).

-- ═══════════════ tables ═══════════════
create table public.dwellhub_link (
  one boolean primary key default true check (one),
  status text not null default 'none' check (status in ('none', 'connected', 'waiting', 'reconnect', 'stopped')),
  note text not null default '' check (length(note) <= 400),
  access_expires_at timestamptz,
  refresh_expires_at timestamptz,
  refreshed_at timestamptz,
  refresh_claimed_at timestamptz,
  claim_id uuid,
  gen bigint not null default 0,
  connected_at timestamptz,
  connected_by text check (length(connected_by) <= 254),
  full_sent_at timestamptz,
  updated_at timestamptz not null default now()
);
insert into public.dwellhub_link (one) values (true);
create trigger dwellhub_link_touch before update on public.dwellhub_link for each row execute function public.touch_updated();

create table public.dwellhub_pending (
  state text primary key check (state ~ '^[A-Za-z0-9_-]{32,200}$'),
  verifier text not null check (verifier ~ '^[A-Za-z0-9._~-]{43,128}$'),
  created_by text not null check (length(created_by) between 1 and 254),
  created_at timestamptz not null default now()
);

create table public.dwellhub_sent (
  sale_id uuid primary key,
  hash text,                    -- the last version sent
  held_hash text,               -- the last version DwellHub took (null: DwellHub doesn't hold it)
  status text not null check (status in ('added', 'changed', 'unchanged', 'rejected')),
  reason text not null default '' check (length(reason) <= 300),
  sent_at timestamptz not null default now()
);

create table public.dwellhub_sends (
  id uuid primary key default gen_random_uuid(),
  send_id text not null check (send_id ~ '^[A-Za-z0-9._:-]{1,64}$'),
  trigger text not null check (trigger in ('trial', 'all', 'changes', 'sweep')),
  started_by text not null default '' check (length(started_by) <= 254),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  added integer not null default 0, changed integer not null default 0, unchanged integer not null default 0,
  removed integer not null default 0, not_found integer not null default 0, rejected integer not null default 0,
  error text not null default '' check (length(error) <= 400)
);
create index dwellhub_sends_started_idx on public.dwellhub_sends (started_at desc);

alter table public.dwellhub_link enable row level security;
alter table public.dwellhub_pending enable row level security;
alter table public.dwellhub_sent enable row level security;
alter table public.dwellhub_sends enable row level security;
-- no policies and nothing granted: only the security-definer functions below read or write them
revoke all on table public.dwellhub_link, public.dwellhub_pending, public.dwellhub_sent, public.dwellhub_sends from public, anon, authenticated, service_role;

-- ═══════════════ what is sent ═══════════════
-- an address's street number and street, as DwellHub's street_number and street: "12 Rata Street", "2/14 Rata Street, Roslyn" and
-- "67 A Cargill Street" split. A letter after the number stays as REINZ writes it ("67 A", "23B"), so it matches the copies Tim uploaded
-- from REINZ's own files; only spaces round "/" and "-" are closed up. Anything else (a flat written out, a lot, no number) goes whole.
create function public.dwellhub_addr(p text) returns text[] language sql immutable set search_path = public, pg_temp as $$
  select case when m is null then array[null, nullif(btrim(coalesce(p, '')), '')]
    else array[regexp_replace(regexp_replace(m[1], '\s*([/-])\s*', '\1', 'g'), '\s+', ' ', 'g'), btrim(m[2])] end
    from (select regexp_match(btrim(split_part(coalesce(p, ''), ',', 1)),
      '^((?:[0-9]+(?:\s?[A-Za-z])?\s*/\s*)?[0-9]+(?:\s?[A-Za-z])?(?:\s*-\s*[0-9]+(?:\s?[A-Za-z])?)?)\s+(\S.*)$') m) q
$$;
revoke all on function public.dwellhub_addr(text) from public, anon, authenticated, service_role;

-- every sale the library counts, as DwellHub's fields, with a fingerprint of exactly what would be sent. Left out: a sale Tim marked
-- "Leave out of appraisals" (not a true market sale; DwellHub has no flag for one, so it would count in its medians), and anything
-- DwellHub would refuse (no street, no suburb, a price under $1,000).
create function public.dwellhub_current() returns table (sale_id uuid, rec jsonb, hash text)
language sql stable security definer set search_path = public, pg_temp as $$
  select x.id, x.rec, md5(x.rec::text) from (
    select r.id, jsonb_strip_nulls(jsonb_build_object('id', r.id::text,
        'street_number', (public.dwellhub_addr(r.address))[1], 'street', (public.dwellhub_addr(r.address))[2], 'suburb', btrim(r.suburb),
        'sale_price', r.price, 'sale_date', to_char(r.sold_on, 'YYYY-MM-DD'), 'days_to_sell', r.days_to_sell,
        'category', nullif(btrim(coalesce(r.property_type, '')), ''), 'method', nullif(btrim(coalesce(r.method, '')), ''),
        'bedrooms', r.bedrooms, 'floor_area', r.floor_m2, 'land_area_m2', r.land_m2)) rec
      from public.sales_library_read('export') r
     where r.counts and not r.left_out and r.price >= 1000 and r.sold_on is not null
       and btrim(coalesce(r.suburb, '')) <> '' and (public.dwellhub_addr(r.address))[2] is not null) x
$$;
revoke all on function public.dwellhub_current() from public, anon, authenticated, service_role;

-- the next batch. Scope 'all': everything not yet sent or changed; 'known': only sales DwellHub already holds (changes and removals),
-- which is what a correction sends before the first full send; 'trial': as 'all' (the caller asks for a handful).
-- Removals come first. Each item: { id, hash, rec }.
create function public.dwellhub_outbox(p_limit integer, p_scope text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare lim integer := greatest(1, least(coalesce(p_limit, 500), 500)); res jsonb;
begin
  if p_scope not in ('all', 'known', 'trial') then raise exception 'Unknown scope'; end if;
  with cur as materialized (select * from public.dwellhub_current()),
  del as (select s.sale_id, row_number() over (order by s.sale_id) rn from public.dwellhub_sent s
           where s.held_hash is not null and not exists (select 1 from cur c where c.sale_id = s.sale_id)),
  up as (select c.sale_id, c.rec, c.hash, row_number() over (order by (s.sale_id is null), (c.rec->>'sale_date') desc, c.sale_id) rn
           from cur c left join public.dwellhub_sent s on s.sale_id = c.sale_id
          where (s.sale_id is null and p_scope in ('all', 'trial')) or (s.sale_id is not null and s.hash is distinct from c.hash)),
  nd as (select count(*)::integer n from del), nu as (select count(*)::integer n from up)
  select jsonb_build_object('waiting', nd.n + nu.n,
      'items', coalesce((select jsonb_agg(q.x order by q.o, q.rn) from (
          select 0 o, d.rn, jsonb_build_object('id', d.sale_id, 'hash', null, 'rec', jsonb_build_object('id', d.sale_id::text, 'deleted', true)) x from del d where d.rn <= lim
          union all
          select 1, u.rn, jsonb_build_object('id', u.sale_id, 'hash', u.hash, 'rec', u.rec) from up u where u.rn <= lim - least(lim, nd.n)) q), '[]'::jsonb))
    into res from nd, nu;
  return res;
end $$;

-- file DwellHub's answers for one batch. p_items is what was sent ([{ id, hash }]); p_results is DwellHub's results ([{ id, status,
-- reason }]). An answer for an id that was not in the batch is ignored.
create function public.dwellhub_mark(p_send uuid, p_items jsonb, p_results jsonb) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare r record; n jsonb := '{}'::jsonb; k text;
begin
  -- a refused sale DwellHub never held, and no longer in the library: nothing to send or show
  delete from public.dwellhub_sent s where s.held_hash is null and not exists (select 1 from public.market_sales ms where ms.id = s.sale_id);
  for r in select (i->>'id')::uuid id, i->>'hash' hash, x->>'status' status, left(coalesce(x->>'reason', ''), 300) reason
             from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) i
             join jsonb_array_elements(coalesce(p_results, '[]'::jsonb)) x on x->>'id' = i->>'id'
            where (i->>'id') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  loop
    if r.status in ('added', 'changed', 'unchanged') and r.hash is not null then
      insert into public.dwellhub_sent (sale_id, hash, held_hash, status, reason, sent_at) values (r.id, r.hash, r.hash, r.status, '', now())
        on conflict (sale_id) do update set hash = excluded.hash, held_hash = excluded.held_hash, status = excluded.status, reason = '', sent_at = now();
    elsif r.status = 'rejected' then
      -- refused: DwellHub still holds whatever it held before (held_hash is kept), so a later removal still goes
      insert into public.dwellhub_sent (sale_id, hash, held_hash, status, reason, sent_at) values (r.id, r.hash, null, 'rejected', r.reason, now())
        on conflict (sale_id) do update set hash = excluded.hash, status = 'rejected', reason = excluded.reason, sent_at = now();
    elsif r.status in ('removed', 'not_found') then
      delete from public.dwellhub_sent where sale_id = r.id;
    else continue;
    end if;
    k := r.status; n := n || jsonb_build_object(k, coalesce((n->>k)::integer, 0) + 1);
  end loop;
  update public.dwellhub_sends set added = added + coalesce((n->>'added')::integer, 0), changed = changed + coalesce((n->>'changed')::integer, 0),
      unchanged = unchanged + coalesce((n->>'unchanged')::integer, 0), removed = removed + coalesce((n->>'removed')::integer, 0),
      not_found = not_found + coalesce((n->>'not_found')::integer, 0), rejected = rejected + coalesce((n->>'rejected')::integer, 0)
    where id = p_send;
  return n;
end $$;

-- ═══════════════ the send log ═══════════════
create function public.dwellhub_send_begin(p_trigger text, p_by text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_id uuid := gen_random_uuid(); v_send text;
begin
  v_send := 'portal-' || to_char(now() at time zone 'Pacific/Auckland', 'YYYY-MM-DD') || '-' || left(replace(v_id::text, '-', ''), 8);
  insert into public.dwellhub_sends (id, send_id, trigger, started_by) values (v_id, v_send, p_trigger, left(coalesce(p_by, ''), 254));
  return jsonb_build_object('id', v_id, 'send_id', v_send);
end $$;
-- p_full: the send was of everything; when it ended cleanly with nothing left waiting, the first full send is done
create function public.dwellhub_send_end(p_id uuid, p_error text, p_full boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.dwellhub_sends set finished_at = now(), error = left(coalesce(p_error, ''), 400) where id = p_id;
  if coalesce(p_full, false) and coalesce(p_error, '') = '' and (public.dwellhub_outbox(1, 'all')->>'waiting')::integer = 0 then
    update public.dwellhub_link set full_sent_at = coalesce(full_sent_at, now()) where one;
  end if;
end $$;

-- ═══════════════ the round trip and the tokens ═══════════════
create function public.dwellhub_pending_put(p_state text, p_verifier text, p_by text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  delete from public.dwellhub_pending where created_at < now() - interval '15 minutes';
  insert into public.dwellhub_pending (state, verifier, created_by) values (p_state, p_verifier, p_by);
end $$;
-- taken once, by the person who started it, within 15 minutes; otherwise nothing
create function public.dwellhub_pending_take(p_state text, p_by text) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare v text;
begin
  delete from public.dwellhub_pending where state = p_state returning case when created_by = p_by and created_at > now() - interval '15 minutes' then verifier end into v;
  return v;
end $$;

-- the tokens: one Vault secret, {"a": access, "r": refresh}
create function public.dwellhub_tokens_read() returns jsonb
language sql stable security definer set search_path = public, vault, pg_temp as $$
  select d.decrypted_secret::jsonb from vault.decrypted_secrets d where d.name = 'dwellhub_tokens'
$$;
create function public.dwellhub_tokens_drop() returns void
language sql security definer set search_path = public, vault, pg_temp as $$
  delete from vault.secrets where name = 'dwellhub_tokens'
$$;
-- a new pair, saved before it is used. p_by: a fresh connection (Tim just approved), which starts a new generation; null: a refresh,
-- saved only while p_claim is still the current claim and the connection is still connected or waiting. Otherwise (Tim stopped it, or
-- connected again, while this refresh was out) nothing is saved and the answer is false: the pair is dropped. Releases the claim.
create function public.dwellhub_tokens_save(p_access text, p_access_secs integer, p_refresh text, p_refresh_secs integer, p_by text, p_claim uuid default null) returns boolean
language plpgsql security definer set search_path = public, vault, pg_temp as $$
declare sid uuid; body text := jsonb_build_object('a', p_access, 'r', p_refresh)::text; l public.dwellhub_link;
begin
  if coalesce(p_access, '') = '' or coalesce(p_refresh, '') = '' then raise exception 'No tokens to save'; end if;
  select * into l from public.dwellhub_link where one for update;
  if p_by is null and (l.status not in ('connected', 'waiting') or l.claim_id is null or l.claim_id is distinct from p_claim) then return false; end if;
  select s.id into sid from vault.secrets s where s.name = 'dwellhub_tokens';
  if sid is null then perform vault.create_secret(body, 'dwellhub_tokens', 'The portal''s DwellHub connection (056)');
  else perform vault.update_secret(sid, body); end if;
  update public.dwellhub_link set status = case when p_by is not null or status not in ('connected', 'waiting') then 'connected' else status end,
      note = case when p_by is not null then '' else note end,
      access_expires_at = now() + make_interval(secs => greatest(coalesce(p_access_secs, 0), 0)),
      refresh_expires_at = now() + make_interval(secs => greatest(coalesce(p_refresh_secs, 0), 0)),
      refreshed_at = now(), refresh_claimed_at = null, claim_id = null,
      gen = case when p_by is not null then gen + 1 else gen end,
      connected_at = case when p_by is not null then now() else connected_at end,
      connected_by = case when p_by is not null then left(p_by, 254) else connected_by end
    where one;
  return true;
end $$;
-- where the connection stands, with the access token while there is one (never the refresh token)
create function public.dwellhub_tokens_get() returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('status', l.status, 'access', case when l.status in ('connected', 'waiting') then public.dwellhub_tokens_read()->>'a' end,
      'access_expires_at', l.access_expires_at, 'refresh_expires_at', l.refresh_expires_at, 'full_sent_at', l.full_sent_at,
      'refreshing', l.refresh_claimed_at is not null, 'gen', l.gen, 'now', now())
    from public.dwellhub_link l where l.one
$$;
-- one refresh at a time: the caller that gets the claim gets the refresh token. A claim nobody finished within 2 minutes means a
-- refresh may have reached DwellHub with its answer lost; that token must never be tried again, so the connection asks for a reconnect.
create function public.dwellhub_refresh_claim() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.dwellhub_link; c uuid := gen_random_uuid();
begin
  select * into l from public.dwellhub_link where one for update;
  if l.status not in ('connected', 'waiting') then return jsonb_build_object('ok', false, 'state', 'reconnect'); end if;
  if l.refresh_claimed_at is null then
    update public.dwellhub_link set refresh_claimed_at = now(), claim_id = c where one;
    return jsonb_build_object('ok', true, 'claim', c, 'refresh', public.dwellhub_tokens_read()->>'r');
  end if;
  if l.refresh_claimed_at < now() - interval '2 minutes' then
    perform public.dwellhub_set_status('reconnect', 'The connection stopped part way through renewing itself.', l.gen);
    return jsonb_build_object('ok', false, 'state', 'reconnect');
  end if;
  return jsonb_build_object('ok', false, 'state', 'busy');
end $$;
-- only when DwellHub answered that it did not do the refresh (busy or unavailable), so the same token is still good; only its own claim
create function public.dwellhub_refresh_release(p_claim uuid) returns void
language sql security definer set search_path = public, pg_temp as $$
  update public.dwellhub_link set refresh_claimed_at = null, claim_id = null where one and claim_id = p_claim
$$;
-- 'reconnect', 'stopped' and 'none' throw the tokens away and start a new generation; 'waiting' and 'connected' keep them. p_gen: the
-- generation the calling run started with; if the connection has moved on since (Tim stopped it, or connected again), nothing changes
-- and the answer is false. Tim's own Stop passes null, so it always takes effect.
create function public.dwellhub_set_status(p_status text, p_note text, p_gen bigint default null) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.dwellhub_link;
begin
  if p_status not in ('none', 'connected', 'waiting', 'reconnect', 'stopped') then raise exception 'Unknown status'; end if;
  select * into l from public.dwellhub_link where one for update;
  if p_gen is not null and l.gen <> p_gen then return false; end if;
  if p_status in ('none', 'reconnect', 'stopped') then
    perform public.dwellhub_tokens_drop();
    update public.dwellhub_link set status = p_status, note = left(coalesce(p_note, ''), 400), access_expires_at = null, refresh_expires_at = null,
        refresh_claimed_at = null, claim_id = null, gen = gen + 1 where one;
  else
    if l.status not in ('connected', 'waiting') then return false; end if;
    update public.dwellhub_link set status = p_status, note = left(coalesce(p_note, ''), 400) where one;
  end if;
  return true;
end $$;

-- ═══════════════ Tim's screen ═══════════════
create function public.agent_dwellhub_status() returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare l public.dwellhub_link; w integer; wk integer;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.dwellhub_link where one;
  w := (public.dwellhub_outbox(1, 'all')->>'waiting')::integer;
  wk := (public.dwellhub_outbox(1, 'known')->>'waiting')::integer;
  return jsonb_build_object('status', l.status, 'note', l.note, 'connected_at', l.connected_at, 'connected_by', l.connected_by,
    'full_sent_at', l.full_sent_at, 'refresh_expires_at', l.refresh_expires_at,
    'held', (select count(*) from public.dwellhub_sent s where s.held_hash is not null),
    'waiting', w, 'waiting_known', wk,
    'library', (select count(*) from public.dwellhub_current()),
    'rejected', coalesce((select jsonb_agg(jsonb_build_object('id', s.sale_id, 'address', ms.address, 'suburb', ms.suburb, 'reason', s.reason) order by s.sent_at desc, s.sale_id)
        from (select x.* from public.dwellhub_sent x where x.status = 'rejected' and exists (select 1 from public.market_sales y where y.id = x.sale_id)
              order by x.sent_at desc limit 50) s join public.market_sales ms on ms.id = s.sale_id), '[]'::jsonb),
    'sends', coalesce((select jsonb_agg(to_jsonb(q) order by q.started_at desc) from (select d.send_id, d.trigger, d.started_at, d.finished_at, d.added, d.changed, d.unchanged,
        d.removed, d.not_found, d.rejected, d.error from public.dwellhub_sends d order by d.started_at desc limit 5) q), '[]'::jsonb));
end $$;
-- the dwellhub function's quick check that the caller is Tim (the status reads the whole library, about 2 seconds)
create function public.agent_dwellhub_ok() returns boolean
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return true;
end $$;

revoke all on function public.dwellhub_outbox(integer, text), public.dwellhub_mark(uuid, jsonb, jsonb), public.dwellhub_send_begin(text, text),
  public.dwellhub_send_end(uuid, text, boolean), public.dwellhub_pending_put(text, text, text), public.dwellhub_pending_take(text, text),
  public.dwellhub_tokens_read(), public.dwellhub_tokens_drop(), public.dwellhub_tokens_save(text, integer, text, integer, text, uuid),
  public.dwellhub_tokens_get(), public.dwellhub_refresh_claim(), public.dwellhub_refresh_release(uuid), public.dwellhub_set_status(text, text, bigint),
  public.agent_dwellhub_status(), public.agent_dwellhub_ok() from public, anon, authenticated, service_role;
-- the dwellhub function (service role) is the only caller; dwellhub_tokens_read and dwellhub_tokens_drop stay internal (nobody may call
-- them directly, the service role included: they are reached only through the definer functions above)
grant execute on function public.dwellhub_outbox(integer, text), public.dwellhub_mark(uuid, jsonb, jsonb), public.dwellhub_send_begin(text, text),
  public.dwellhub_send_end(uuid, text, boolean), public.dwellhub_pending_put(text, text, text), public.dwellhub_pending_take(text, text),
  public.dwellhub_tokens_save(text, integer, text, integer, text, uuid), public.dwellhub_tokens_get(), public.dwellhub_refresh_claim(),
  public.dwellhub_refresh_release(uuid), public.dwellhub_set_status(text, text, bigint) to service_role;
grant execute on function public.agent_dwellhub_status(), public.agent_dwellhub_ok() to authenticated;

-- ═══════════════ the daily sweep ═══════════════
-- its secret is made here, by the database, and is never in the repo or a test (052's app_secrets: no policies, nothing granted)
insert into public.app_secrets (name, value)
  values ('dwellhub_sweep_cron', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
  on conflict (name) do nothing;
create function public.dwellhub_cron_secret() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select value from public.app_secrets where name = 'dwellhub_sweep_cron'
$$;
revoke all on function public.dwellhub_cron_secret() from public, anon, authenticated, service_role;
grant execute on function public.dwellhub_cron_secret() to service_role;
-- whether the sweep has anything to do: connected, and the first full send is done (before that, nothing is sent without Tim)
create function public.dwellhub_sweep_due() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.dwellhub_link l where l.one and l.status in ('connected', 'waiting') and l.full_sent_at is not null)
$$;
revoke all on function public.dwellhub_sweep_due() from public, anon, authenticated, service_role;
-- 15:17 UTC is about 4am in Dunedin, summer and winter
select cron.unschedule(jobid) from cron.job where jobname = 'dwellhub-sweep';
select cron.schedule('dwellhub-sweep', '17 15 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/dwellhub',
  body := jsonb_build_object('action', 'sweep', 'secret', public.dwellhub_cron_secret()),
  headers := '{"content-type":"application/json","apikey":"sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1"}'::jsonb,
  timeout_milliseconds := 120000)
  where public.dwellhub_sweep_due()$cron$);
