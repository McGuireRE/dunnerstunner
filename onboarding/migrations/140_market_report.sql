-- 140: The Dunedin market report (onboarding/MARKET-REPORT-PLAN.md; Tim, 3 January 2027, 8:34am to 8:44am NZDT): part two of the dunnerstunner
-- report ("The market"), and a page with a link of its own for the sellers he chooses.
-- NOT applied. The number is settled at go-live.
--
-- Additive: three small new tables and new functions. No existing table, function, trigger, policy, check or stored row changes.
--
--   market_report        one row: the code in the report's link (14 letters and numbers, from a secure random source) and whether the link is on.
--                        One link for everyone Tim sends it to. It names nobody, so it is kept as it is and he can copy it again. "Make a new
--                        link" changes the code, and the old link then opens nothing. in_report: whether it shows as part two of the
--                        dunnerstunner report, a switch of its own. Part two opens for the readers the sales report opens for, and no one else:
--                        someone with a report link of their own (not one still at the email step), or from one of Tim's emails.
--   market_report_notes  Tim's words, one row a place on the page. draft is what he is typing (saved as he types, only he sees it). shown is what
--                        readers see, and changes only when he taps "Show readers these words".
--   market_report_cache  the page's figures, made again at most every five minutes, as report_cache (068) is for the sales report. So a Friday
--                        sales update, or a correction in the Sales library, is on the report within five minutes.
--
-- What the figures hold: the last 13 full months of home sales, read only through sales_library_read (Tim's corrections, his left-out sales and one
-- spelling a suburb applied), as day, price, suburb, bedrooms, bathrooms, floor, land, kind and days to sell. Never an address, an id, a
-- photo or the method of sale: REINZ has no "deadline sale", so methods are never compared (Tim, 3 January 2027).
--
-- "Ask Tim to call me" is the sales report's own sign-up and call (report_public_signup, report_public_more), called by the market-report door
-- with the tag market-report: one person, one lead, one step on Needs you, and nothing new kept here.
--
-- Nobody reaches a table: anonymous callers have only the door (service role), and Tim's page has the agent_market_report functions.

create table public.market_report (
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

-- a new code: 14 letters and numbers, about 83 bits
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

-- the last 13 full months: the first is there to compare with, the other 12 are the year the report is about
create function public.market_report_window(out from_on date, out to_on date) language sql stable set search_path = public as $$
  select (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '13 months')::date,
         (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '1 day')::date
$$;
-- rows: [days since from, price, suburb, bedrooms, bathrooms, floor, land, kind, days to sell], the newest last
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
  -- someone else is making them now: what is there will do, if it is this month's
  if not pg_try_advisory_xact_lock(hashtext('market-report-cache')) and c.id is not null and c.from_on = w.from_on then return c.figures; end if;
  f := public.market_report_figures();
  insert into public.market_report_cache (id, from_on, built_at, figures) values (1, w.from_on, clock_timestamp(), f)
  on conflict (id) do update set from_on = excluded.from_on, built_at = excluded.built_at, figures = excluded.figures;
  return f;
end $$;

-- ═══════════════ the door (service role only) ═══════════════
-- what a reader is given, either way in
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
-- part two of the dunnerstunner report. p_token: the reader's own report link; p_tag: the tag of one of Tim's emails. Nothing is kept about the visit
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
-- is this the report's own link, and on: asked again before a call is taken
create function public.market_report_public_ok(p_code text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.market_report m where m.id = 1 and m.is_on and m.code = p_code)
$$;

-- ═══════════════ Tim's own page ═══════════════
create function public.agent_market_report() returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.market_report;
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  select * into m from public.market_report where id = 1;
  return jsonb_build_object('code', m.code, 'on', m.is_on, 'in_report', m.in_report, 'figures', public.market_report_fresh(), 'contact', (public.report_look()->'contact') - 'about' - 'card',
    'notes', (select jsonb_object_agg(x.place, jsonb_build_object('draft', x.draft, 'shown', x.shown, 'shown_at', x.shown_at)) from public.market_report_notes x));
end $$;
-- his words as he types. p_was is what this screen last had: if another screen has changed them since, nothing is written over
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
-- "Show readers these words": exactly the words on his screen, or nothing changes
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
-- the link: on, off, or a new one (the old one stops). join and part: show it in the dunnerstunner report, or not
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
  public.agent_market_report_link(text) to authenticated;
