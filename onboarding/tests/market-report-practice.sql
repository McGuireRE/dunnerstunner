-- Rollback test for migration 140 (the Dunedin market report). Build it with onboarding/tests/market-report-rollback.js: the whole migration goes inside the
-- block, the checks run, and it raises at the end, so nothing is kept. Written to be the practice run on LIVE too, once Tim says so (whoever runs it
-- there, not the builder). It reads what is there and writes invented rows only (names Rbtest, emails at example.com, suburbs Rbvale), all undone.
-- It prints counts and true/false only, never a name, a figure or an address from a real row. CAPITALS mean something was wrong.
do $t$
declare bad int := 0; n int := 0; out text := ''; j jsonb; k jsonb; w record; c text; c2 text; ok boolean; v_x text; others text; rows0 int; t0 timestamptz; ms int; stamp text; lid uuid; em text := 'rbtest-' || substr(md5(random()::text), 1, 10) || '@example.com';
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated', 'aal', 'aal2')::text;
begin
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), '' order by p.oid)) into others from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  execute $mig$create table public.market_report (
  id integer primary key default 1 check (id = 1),
  code text not null check (code ~ '^[A-Za-z0-9]{14}$'),
  is_on boolean not null default false,
  in_report boolean not null default false,
  code_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.market_report_notes (
  place text primary key check (place in ('open', 'year', 'kinds', 'features', 'places', 'time', 'end')),
  draft text not null default '' check (length(draft) <= 4000),
  shown text not null default '' check (length(shown) <= 4000),
  shown_at timestamptz,
  updated_at timestamptz not null default now()
);
create table public.market_report_cache (
  id integer primary key default 1 check (id = 1),
  from_on date not null,
  built_at timestamptz not null,
  figures jsonb not null check (jsonb_typeof(figures) = 'object')
);
create trigger touch_market_report before update on public.market_report for each row execute function public.touch_updated();
create trigger touch_market_report_notes before update on public.market_report_notes for each row execute function public.touch_updated();
alter table public.market_report enable row level security;
alter table public.market_report_notes enable row level security;
alter table public.market_report_cache enable row level security;
revoke all on public.market_report, public.market_report_notes, public.market_report_cache from public, anon, authenticated, service_role;

create function public.market_report_new_code() returns text language plpgsql volatile security definer set search_path = public as $$
declare c text;
begin
  loop
    c := left(regexp_replace(encode(extensions.gen_random_bytes(32), 'base64'), '[^A-Za-z0-9]', '', 'g'), 14);
    exit when length(c) = 14;
  end loop;
  return c;
end $$;
insert into public.market_report (id, code) values (1, public.market_report_new_code());   -- both off until Tim turns them on
insert into public.market_report_notes (place) select unnest(array['open', 'year', 'kinds', 'features', 'places', 'time', 'end']);

create function public.market_report_window(out from_on date, out to_on date) language sql stable set search_path = public as $$
  select (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '13 months')::date,
         (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '1 day')::date
$$;
create function public.market_report_figures() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w record; g jsonb; r jsonb; m jsonb;
begin
  select * into w from public.market_report_window();
  select coalesce(jsonb_object_agg(lower(s.v), e->>'name'), '{}'::jsonb) into g
    from jsonb_array_elements(public.report_groups()) e cross join lateral jsonb_array_elements_text(e->'suburbs') s(v);
  select coalesce(jsonb_agg(jsonb_build_array(q.sold_on - w.from_on, q.price, coalesce(g->>lower(q.sub), q.sub), q.bedrooms, q.bathrooms, q.floor_m2, q.land_m2,
      case when q.ty in ('residence', 'house') then 'H' when q.ty = 'townhouse' then 'T' when q.ty in ('unit', 'flat') then 'U' when q.ty = 'apartment' then 'A' else 'O' end,
      q.days_to_sell) order by q.sold_on, q.price, q.id), '[]'::jsonb) into r
    from (select s.id, s.sold_on, s.price, public.report_suburb(s.suburb) sub, s.bedrooms, s.bathrooms, s.floor_m2, s.land_m2, lower(btrim(s.property_type)) ty, s.days_to_sell
            from public.sales_library_read('prospects') s
           where s.sold_on >= w.from_on and s.sold_on <= w.to_on and s.home and s.counts and not s.left_out and s.price > 0) q;
  select coalesce(jsonb_agg(e order by e->>'month'), '[]'::jsonb) into m from jsonb_array_elements(public.market_report_months('Dunedin')) e
   where (e->>'month')::date >= w.from_on - interval '2 months' and (e->>'month')::date <= w.to_on;
  return jsonb_build_object('from', w.from_on, 'to', w.to_on, 'rows', r, 'months', m);
end $$;
create function public.market_report_fresh() returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.market_report_cache; w record; f jsonb;
begin
  select * into w from public.market_report_window();
  select * into c from public.market_report_cache where id = 1;
  if c.id is not null and c.from_on = w.from_on and c.built_at > clock_timestamp() - interval '5 minutes' then return c.figures; end if;
  if not pg_try_advisory_xact_lock(hashtext('market-report-cache')) and c.id is not null and c.from_on = w.from_on then return c.figures; end if;
  f := public.market_report_figures();
  insert into public.market_report_cache (id, from_on, built_at, figures) values (1, w.from_on, clock_timestamp(), f)
  on conflict (id) do update set from_on = excluded.from_on, built_at = excluded.built_at, figures = excluded.figures;
  return f;
end $$;

create function public.market_report_page() returns jsonb language sql volatile security definer set search_path = public as $$
  select jsonb_build_object('ok', true, 'figures', public.market_report_fresh(),
    'notes', (select coalesce(jsonb_object_agg(x.place, jsonb_build_object('text', x.shown, 'on', (x.shown_at at time zone 'Pacific/Auckland')::date)), '{}'::jsonb) from public.market_report_notes x where btrim(x.shown) <> ''),
    'contact', (public.report_look()->'contact') - 'about' - 'card',
    'stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint))
$$;
create function public.market_report_public_open(p_code text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net('market:' || coalesce(p_net, ''));
begin
  if public.offer_hit_count('report_info', n, null, interval '10 minutes') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_info', n);
  if not public.market_report_public_ok(p_code) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  return public.market_report_page();
end $$;
create function public.market_report_public_part(p_token text, p_tag text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net('market:' || coalesce(p_net, '')); s public.report_signups; fine boolean := false;
begin
  if public.offer_hit_count('report_info', n, null, interval '10 minutes') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_info', n);
  if public.market_report_public_on() then
    if coalesce(p_token, '') <> '' then
      s := public.report_by_token(p_token);
      if public.report_joined(s) then s := public.report_by_token(public.report_mail_code(s)); end if;   -- as the report itself (110)
      fine := s.id is not null and s.opened_at is not null and not public.report_signup_wall(s);
    end if;
    fine := fine or coalesce(public.report_tag_reader(p_tag), false);
  end if;
  if not fine then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  return public.market_report_page();
end $$;
create function public.market_report_public_on() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select m.in_report from public.market_report m where m.id = 1), false)
$$;
create function public.market_report_public_ok(p_code text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.market_report m where m.id = 1 and m.is_on and m.code = p_code)
$$;

create function public.agent_market_report() returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.market_report;
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  select * into m from public.market_report where id = 1;
  return jsonb_build_object('code', m.code, 'on', m.is_on, 'in_report', m.in_report, 'figures', public.market_report_fresh(), 'contact', (public.report_look()->'contact') - 'about' - 'card',
    'notes', (select jsonb_object_agg(x.place, jsonb_build_object('draft', x.draft, 'shown', x.shown, 'shown_at', x.shown_at)) from public.market_report_notes x));
end $$;
create function public.agent_market_report_note(p_place text, p_text text, p_was text) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.market_report_notes; t text := coalesce(p_text, '');
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  if length(t) > 4000 then raise exception 'That is too long. Keep it under 4,000 letters'; end if;
  select * into x from public.market_report_notes where place = p_place for update;
  if x.place is null then raise exception 'Not found'; end if;
  if x.draft <> t then
    if x.draft is distinct from coalesce(p_was, '') then return jsonb_build_object('ok', false, 'reason', 'changed', 'draft', x.draft); end if;
    update public.market_report_notes set draft = t where place = p_place;
  end if;
  return jsonb_build_object('ok', true, 'draft', t, 'shown', x.shown);
end $$;
create function public.agent_market_report_show(p_place text, p_text text) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.market_report_notes;
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  select * into x from public.market_report_notes where place = p_place for update;
  if x.place is null then raise exception 'Not found'; end if;
  if x.draft is distinct from coalesce(p_text, '') then return jsonb_build_object('ok', false, 'reason', 'changed', 'draft', x.draft); end if;
  update public.market_report_notes set shown = draft, shown_at = now() where place = p_place;
  return jsonb_build_object('ok', true, 'draft', x.draft, 'shown', x.draft);
end $$;
create function public.agent_market_report_link(p_do text) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.market_report;
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  if p_do is null or p_do not in ('on', 'off', 'new', 'join', 'part') then raise exception 'Not found'; end if;
  update public.market_report set is_on = case p_do when 'on' then true when 'off' then false else is_on end, in_report = case p_do when 'join' then true when 'part' then false else in_report end,
    code = case when p_do = 'new' then public.market_report_new_code() else code end, code_at = case when p_do = 'new' then now() else code_at end
   where id = 1 returning * into m;
  return jsonb_build_object('ok', true, 'code', m.code, 'on', m.is_on, 'in_report', m.in_report);
end $$;

revoke all on function public.market_report_new_code(), public.market_report_window(), public.market_report_figures(), public.market_report_fresh(),
  public.market_report_page(), public.market_report_public_open(text, text), public.market_report_public_part(text, text, text), public.market_report_public_on(), public.market_report_public_ok(text), public.agent_market_report(), public.agent_market_report_note(text, text, text),
  public.agent_market_report_show(text, text), public.agent_market_report_link(text) from public, anon, authenticated, service_role;
grant execute on function public.market_report_public_open(text, text), public.market_report_public_part(text, text, text), public.market_report_public_on(), public.market_report_public_ok(text) to service_role;
grant execute on function public.agent_market_report(), public.agent_market_report_note(text, text, text), public.agent_market_report_show(text, text),
  public.agent_market_report_link(text) to authenticated;$mig$;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), '' order by p.oid)) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?market_report(_|$)' or p.proname = 'market_report_months' or p.proname = 'agent_market_report_months';
  n := n + 1; if v_x is distinct from others then bad := bad + 1; out := out || ' A FUNCTION THAT WAS THERE CHANGED;'; end if;

  -- nobody reaches a table, and a stranger runs nothing
  n := n + 1; if exists (select 1 from unnest(array['market_report', 'market_report_notes', 'market_report_cache']) t, unnest(array['anon', 'authenticated', 'service_role']) r where has_table_privilege(r, 'public.' || t, 'select, insert, update, delete'))
    then bad := bad + 1; out := out || ' A TABLE IS OPEN;'; end if;
  n := n + 1; if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?market_report(_|$)' and p.proname !~ '_months$' and has_function_privilege('anon', p.oid, 'execute')) then bad := bad + 1; out := out || ' ANON CAN RUN ONE;'; end if;
  n := n + 1; if has_function_privilege('authenticated', 'public.market_report_public_open(text, text)', 'execute') or has_function_privilege('authenticated', 'public.market_report_fresh()', 'execute') then bad := bad + 1; out := out || ' A SIGNED IN STRANGER CAN RUN THE DOOR;'; end if;
  perform set_config('request.jwt.claims', '{"email":"rb-nobody@example.com","role":"authenticated"}', true);
  foreach v_x in array array['select public.agent_market_report()', 'select public.agent_market_report_note(''open'', ''x'', '''')', 'select public.agent_market_report_show(''open'', '''')', 'select public.agent_market_report_link(''on'')'] loop
    n := n + 1; ok := false; begin execute v_x; exception when others then ok := sqlerrm = 'Not allowed'; end; if not ok then bad := bad + 1; out := out || ' NOT TIM, BUT LET IN;'; end if;
  end loop;

  -- the link: off to begin with, then on, then a new one that stops the old
  select code into c from public.market_report;
  n := n + 1; if (public.market_report_public_open(c, '203.0.113.9'))->>'reason' is distinct from 'closed' then bad := bad + 1; out := out || ' ON BEFORE TIM TURNED IT ON;'; end if;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_report_link('on');
  n := n + 1; if j->>'code' <> c or j->>'on' <> 'true' then bad := bad + 1; out := out || ' TURNING ON;'; end if;
  j := public.agent_market_report_link('new'); c2 := j->>'code';
  n := n + 1; if c2 = c or (public.market_report_public_open(c, '203.0.113.9'))->>'reason' is distinct from 'closed' or public.market_report_public_ok(c) or not public.market_report_public_ok(c2) then bad := bad + 1; out := out || ' THE OLD LINK STILL WORKS;'; end if;
  n := n + 1; ok := false; begin perform public.agent_market_report_link(null); exception when others then ok := true; end; if not ok then bad := bad + 1; out := out || ' NO ACTION TAKEN;'; end if;

  -- his words: saved as he types, shown only when he says, never over another screen's
  j := public.agent_market_report_note('open', 'Rb one', '');
  n := n + 1; if j->>'ok' <> 'true' or (public.market_report_public_open(c2, '203.0.113.9'))->'notes' <> '{}'::jsonb then bad := bad + 1; out := out || ' A DRAFT REACHED READERS;'; end if;
  j := public.agent_market_report_note('open', 'Rb two', '');
  n := n + 1; if j->>'reason' is distinct from 'changed' or j->>'draft' <> 'Rb one' then bad := bad + 1; out := out || ' WROTE OVER ANOTHER SCREEN;'; end if;
  n := n + 1; if (public.agent_market_report_show('open', 'Rb other'))->>'reason' is distinct from 'changed' then bad := bad + 1; out := out || ' SHOWED WORDS NOT ON HIS SCREEN;'; end if;
  perform public.agent_market_report_show('open', 'Rb one'); perform public.agent_market_report_note('open', 'Rb half typ', 'Rb one');
  n := n + 1; if (public.market_report_public_open(c2, '203.0.113.9'))->'notes' <> jsonb_build_object('open', jsonb_build_object('text', 'Rb one', 'on', (now() at time zone 'Pacific/Auckland')::date)) then bad := bad + 1; out := out || ' READERS SEE THE WRONG WORDS;'; end if;
  foreach v_x in array array['select public.agent_market_report_note(''nowhere'', ''x'', '''')', 'select public.agent_market_report_note(''year'', repeat(''x'', 4001), '''')'] loop
    n := n + 1; ok := false; begin execute v_x; exception when others then ok := true; end; if not ok then bad := bad + 1; out := out || ' TOOK A BAD NOTE;'; end if;
  end loop;

  -- the figures
  select * into w from public.market_report_window();
  n := n + 1; if w.from_on <> date_trunc('month', w.from_on)::date or (w.to_on + 1) <> (w.from_on + interval '13 months')::date or w.to_on >= (now() at time zone 'Pacific/Auckland')::date then bad := bad + 1; out := out || ' THE 13 MONTHS;'; end if;
  delete from public.market_report_cache where id = 1;
  rows0 := jsonb_array_length((public.market_report_fresh())->'rows');
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, floor_m2, land_m2, property_type, days_to_sell, source, source_ref)
  select 'Rbvale', d, 500001, '1 Rb Test Road, Rbvale', 3, 1, 100, 500, ty, 20, 'other', 'rbtest-' || gen_random_uuid() from (values (w.from_on, 'Residence'), (w.to_on, 'Townhouse'), (w.to_on, 'Unit'), (w.to_on, 'Apartment'), (w.from_on - 1, 'Residence'), (w.to_on + 1, 'Residence'), (w.to_on, 'Residential Section'), (w.to_on, 'Lifestyle Blocks')) v(d, ty);
  n := n + 1; if jsonb_array_length((public.market_report_fresh())->'rows') <> rows0 then bad := bad + 1; out := out || ' NOT KEPT FOR FIVE MINUTES;'; end if;
  update public.market_report_cache set built_at = now() - interval '6 minutes' where id = 1; t0 := clock_timestamp();
  j := public.market_report_fresh(); ms := extract(epoch from clock_timestamp() - t0) * 1000;
  n := n + 1; if jsonb_array_length(j->'rows') <> rows0 + 4 then bad := bad + 1; out := out || ' THE WRONG SALES: ' || (jsonb_array_length(j->'rows') - rows0) || ';'; end if;
  select string_agg(e->>7, '' order by e->>7) into v_x from jsonb_array_elements(j->'rows') e where e->>2 = 'Rbvale' and e->>1 = '500001';
  n := n + 1; if v_x is distinct from 'AHTU' then bad := bad + 1; out := out || ' THE KINDS: ' || coalesce(v_x, 'none') || ';'; end if;
  n := n + 1; if j::text ~* 'Rb Test Road' or exists (select 1 from jsonb_array_elements(j->'rows') e where jsonb_array_length(e) <> 9 or (e->>0)::int not between 0 and 400) then bad := bad + 1; out := out || ' AN ADDRESS OR AN ODD ROW;'; end if;
  n := n + 1; if jsonb_array_length(j->'months') not between 1 and 15 then bad := bad + 1; out := out || ' THE MONTHS;'; end if;
  k := public.market_report_public_open(c2, '203.0.113.9');
  n := n + 1; if k->>'ok' <> 'true' or k->'figures' <> j or k ? 'code' or k->'contact' ? 'about' or k->>'stamp' is null then bad := bad + 1; out := out || ' WHAT A READER IS GIVEN;'; end if;

  -- "Ask Tim to call me", as the door does it: the sales report's own sign-up, then its call
  stamp := public.report_stamp((extract(epoch from clock_timestamp() - interval '1 minute') * 1000)::bigint);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmarket', 'email', em, 'mobile', '029 9999 9911', 'mainly', 'selling', 'via', 'online', 'tag', 'market-report', 'stamp', stamp), '203.0.113.77', false, null);
  n := n + 1; if j->>'ok' <> 'true' or j->>'phone' is null then bad := bad + 1; out := out || ' THE SIGN-UP: ' || coalesce(j->>'reason', '') || ';'; end if;
  k := public.report_public_more(j->>'phone', '203.0.113.77', '{"call": "true"}'::jsonb);
  select lead_id into lid from public.report_signups where id = (j->>'id')::uuid;
  n := n + 1; if k->>'call_new' is distinct from 'true' or lid is null or not exists (select 1 from public.leads l where l.id = lid and l.came_from like '%(market-report)') or (select count(*) from public.crm_tasks t where t.lead_id = lid and t.done_at is null and t.due_at <= now()) <> 1
    then bad := bad + 1; out := out || ' THE CALL;'; end if;
  k := public.report_public_more(j->>'phone', '203.0.113.77', '{"call": "true"}'::jsonb);
  n := n + 1; if k->>'call_new' is not distinct from 'true' then bad := bad + 1; out := out || ' TOLD TIM TWICE;'; end if;

  -- part two of the dunnerstunner report: its own switch, and only for the readers the report itself opens for
  n := n + 1; if (public.market_report_public_part(j->>'phone', null, '203.0.113.11'))->>'reason' is distinct from 'closed' or (public.market_report_public_part(null, 'newsletter', '203.0.113.11'))->>'reason' is distinct from 'closed' then bad := bad + 1; out := out || ' PART TWO BEFORE HE TURNED IT ON;'; end if;
  k := public.agent_market_report_link('join'); n := n + 1; if k->>'in_report' <> 'true' or k->>'on' <> 'true' or not public.market_report_public_on() then bad := bad + 1; out := out || ' TURNING PART TWO ON;'; end if;
  n := n + 1; if (public.market_report_public_part(j->>'phone', null, '203.0.113.11'))->'figures' is null or (public.market_report_public_part('', 'newsletter', '203.0.113.11'))->>'ok' <> 'true' then bad := bad + 1; out := out || ' PART TWO SHUT TO A READER;'; end if;
  n := n + 1; if (public.market_report_public_part(repeat('a', 43), 'print', '203.0.113.11'))->>'ok' <> 'false' or (public.market_report_public_part(null, null, '203.0.113.11'))->>'ok' <> 'false' or (public.market_report_public_part('', '', '203.0.113.11'))->>'ok' <> 'false' then bad := bad + 1; out := out || ' PART TWO OPEN TO ANYONE;'; end if;
  update public.report_signups set instant_at = null, email = null, email_proven_at = null, way_in = 'texts_page' where id = (j->>'id')::uuid;
  n := n + 1; if (public.market_report_public_part(j->>'phone', null, '203.0.113.11'))->>'ok' <> 'false' then bad := bad + 1; out := out || ' PART TWO PAST THE EMAIL STEP;'; end if;
  perform public.agent_market_report_link('off'); n := n + 1; if (public.market_report_public_open(c2, '203.0.113.9'))->>'ok' <> 'false' or (public.market_report_public_part('', 'newsletter', '203.0.113.11'))->>'ok' <> 'true' then bad := bad + 1; out := out || ' THE TWO SWITCHES ARE TIED;'; end if;

  -- a busy network is slowed down
  for i in 1 .. 130 loop k := public.market_report_public_open('AAAAAAAAAAAAAA', '203.0.113.10'); end loop;
  n := n + 1; if k->>'reason' is distinct from 'busy_network' then bad := bad + 1; out := out || ' NO LIMIT;'; end if;
  raise exception 'ROLLBACK % of % passed, % wrong.% (figures made in % ms, % sales)', n - bad, n, bad, out, ms, rows0;
end $t$;
