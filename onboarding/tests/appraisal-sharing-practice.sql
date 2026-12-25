-- Rollback test for migration 092 (share, update and withdraw a sent appraisal). Run with onboarding/tests/appraisal-sharing-rollback.js,
-- which puts the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all.
-- Nothing is kept: no table, no function, no row. The output is ONE line, the exception message: "all checks passed | ..." or
-- "PROBLEMS: n | ...". Every cell of the table in onboarding/APPRAISAL-SHARING-PLAN.md is asked as that person, signed in as the
-- authenticated role (rb_probe below; whatever a probe does is undone before the next).
-- Needs 074 applied, and 028 to 072's person records (on live they are; on the stand-in, tests/appraisal-sharing-chain.sh).
-- Written to run as the practice run on LIVE (once Tim says "ready", never the builder). It reads what is there only to show it doesn't
-- change, and writes invented rows of its own (addresses "RB ... Sharing Street", emails at example.com), all undone by the final raise.
-- Nothing is emailed: the notify function sends, and this never calls it.
do $t$
declare out text := ''; bad text := ''; x text; j jsonb; e jsonb; n int; r record; k int := 0;
  was jsonb := jsonb_build_object('agent_appraisal_send', 'b73e166e10b181f6ffa57767c0a57706', 'agreement_appr_link_ok', '6fb9b74ad87c6dbc5f8970f82622e35e', 'appraisal_doc_opens_claim', 'f951dfe4cb78853c110e89a259c745ad',
    'appraisal_vendor_can_read', 'a6c8a87dc92a085e8d006cc1615af730', 'appraisal_vendor_ok', '5370c51d0d703b10aa6e5fc536e21651', 'vendor_appraisal_ask_update', '79a507a1e64400f6fdba2ad6110a3aac',
    'vendor_appraisal_doc_open', '4aa26bf9e4c74a79289e3bf24f791a28', 'vendor_appraisal_read', '6dbd55222ba9b134ace6ee6f46af484d', 'vendor_appraisals_mine', 'dfb4ffecfda058461dc3bc1919459dcf', 'vendor_doc_opens_mine', '86ebebe95af9b3250a28fe917111494f',
    'vendor_appraisal_proceed', '9b833f9f2687b63d31d881aae2650edb', 'vendor_sign', 'c238e913a2afd8069d44712dc00b8867', 'agent_sign_in_person', 'e12f8712a6efa5a26a5162303fbe2e4a', 'require_open', '8a9610389f64bd443d5510b4de353bdb');
  claim_was text := 'fac87d7a188eeae732dac60f381c5026';   -- claim_my_agreements: its body only (it is in no migration); its kind and grants are compared before and after
  full_an jsonb := jsonb_build_object('guide', '["0","1","2","3","4","5","6","7"]'::jsonb, 'acks', '["0","1","2","3","4","5","6","7","8","9","10"]'::jsonb);
  ag4 uuid; ag5 uuid; ag6 uuid; sh_old uuid; ask text;
  names text[]; others text; acl text; trg text; snaps text; snap_ids uuid[]; guard text;
  pid uuid; doc uuid; ph text; v1 uuid; v2 uuid; v3 uuid; s1 uuid; s2 uuid; s3 uuid; chain uuid; ag uuid; ag2 uuid; ag3 uuid; sh_sam uuid; sh_una uuid; sh_eve uuid; sh_pat uuid; pl uuid; plb uuid; plc uuid; wid uuid; m1 uuid; m2 uuid; c0 int; c1 int;
  mail text := E'Hello,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'; seal1 text; cfg text; perma text;
  a_s text := 'list=own read=seller readv=seller readid=seller file=y doc=y docs=y pri=y pris=y prif=y proceed=y plan=y ask=current change=- share=y shares=y stop=y price=n tables=0 agent=0';
  a_no text := 'list=none read=- readv=- readid=- file=n doc=- docs=n pri=- pris=- prif=- proceed=- plan=- ask=- change=- share=- shares=- stop=- price=n tables=0 agent=0';
  a_sh text := 'list=shared read=shared readv=shared readid=shared file=y doc=y docs=y pri=- pris=- prif=- proceed=- plan=- ask=current change=y share=- shares=- stop=- price=n tables=0 agent=0';
  a_wd text := 'list=withdrawn read=notice readv=notice readid=notice file=n doc=- docs=n pri=- pris=- prif=- proceed=- plan=- ask=y change=- share=- shares=- stop=- price=n tables=0 agent=0';
  a_sg text := 'list=withdrawn read=notice readv=signed readid=signed file=y doc=y docs=y pri=- pris=- prif=- proceed=- plan=- ask=y change=- share=- shares=- stop=- price=n tables=0 agent=0';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  for r in select key, value from jsonb_each_text(was) loop
    select md5(pg_get_functiondef(p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.key;
    if x is distinct from r.value then raise exception 'STOPPED: % here is not the one 092 was written from (md5 %), so nothing was run', r.key, coalesce(x, 'none'); end if;
  end loop;
  select string_agg(md5(prosrc), ',') into x from pg_proc where pronamespace = 'public'::regnamespace and proname = 'claim_my_agreements';
  if x is distinct from claim_was then raise exception 'STOPPED: claim_my_agreements here is not the one 092 was written from (md5 %), so nothing was run', coalesce(x, 'none'); end if;
  names := array(select key from jsonb_each_text(was)) || 'claim_my_agreements'::text;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (names);
  select string_agg(p.proname || coalesce(p.proacl::text, '') || p.proowner || p.prosecdef || p.prorettype::text || case when p.proname = 'require_open' then '' else p.provolatile::text end || coalesce(p.proconfig::text, ''), ',' order by p.proname) into acl from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (names);
  select md5(string_agg(tgrelid::regclass::text || tgname || tgenabled::text || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')), coalesce(array_agg(q.id), '{}') into snaps, snap_ids from public.appraisal_snapshots q;
  guard := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));

  -- 092: share, update and withdraw a sent appraisal (onboarding/APPRAISAL-SHARING-PLAN.md; Tim, 16 to 23 December 2026). Written and tested
-- on the local stand-in only (tests/appraisal-sharing-rollback.js); NOT applied. The number is provisional.
--
-- Additive. No sealed copy changes and the seal is as it was. appraisal_snapshot_build is NOT touched (089 and 091 replace it).
--   named_shares            "share with a named person": one row per person and thing shared, general enough for a sale and purchase
--                           agreement or an offer round later (kind). Tim reads; only the functions write; kept.
--   appraisal_withdrawals   a withdrawal, beside the seal and never in it; never undone. It covers every version sent up to up_to_version.
--   appraisal_share_mail    one row per email about a share or a withdrawal: claimed once, its outcome recorded.
--   appraisal_events        four more kinds: shared, share_stopped, change_asked, withdrawn.
--   appraisal_vendor_ok     (037) stays the one gate for sellers and keeps its rule, moved word for word into appraisal_owner_ok (which takes
--                           the email); it now also says no to a withdrawn copy, so proceed, plan, priorities and "newest" close by themselves.
--   appraisal_reader_ok     the wider READING gate: the seller's gate, or a live named share of this very copy, or a seller whose own agreement,
--                           signed before the withdrawal, names this version's link. Only vendor_appraisal_read, appraisal_vendor_can_read,
--                           vendor_appraisal_doc_open and vendor_doc_opens_mine use it.
-- Replaced, each from its newest body, changed lines marked 092: appraisal_vendor_ok, agreement_appr_link_ok, vendor_appraisals_mine,
-- appraisal_vendor_can_read (037); vendor_appraisal_doc_open (049); vendor_doc_opens_mine, appraisal_doc_opens_claim (051);
-- agent_appraisal_send, vendor_appraisal_read, vendor_appraisal_ask_update (074); vendor_appraisal_proceed (037), which now waits its turn
-- with a withdrawal; and section 8, the agency agreement's own: vendor_sign (006), agent_sign_in_person (007), require_open and
-- claim_my_agreements (live's), so an agreement taken back is closed to the sellers by every route. No signing check is loosened.

-- ═══════════════ 1. the records ═══════════════
create table public.named_shares (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('appraisal')),                       -- widened when another thing can be shared
  subject_id uuid not null,                                                -- what is shared: for an appraisal, its chain
  copies uuid[] not null check (cardinality(copies) between 1 and 50),     -- the exact sealed copies they may open; only ever added to
  property_id uuid not null references public.properties(id),
  person_name text not null check (length(person_name) between 2 and 120),
  person_email text not null check (person_email = lower(person_email) and length(person_email) between 5 and 254),
  person_as text not null check (person_as in ('Lawyer', 'Accountant', 'Family', 'Trustee', 'Other adviser')),
  person_firm text not null default '' check (length(person_firm) <= 120),
  note text not null default '' check (length(note) <= 500),
  shared_by_email text not null check (length(shared_by_email) between 3 and 254),   -- the seller; the share lives only while they may open it
  shared_by_name text not null default '' check (length(shared_by_name) <= 200),
  made_by text not null,                                                   -- who pressed Share: the seller, or Tim for them
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  stopped_at timestamptz,
  stopped_by text,
  filed_at timestamptz                                                     -- when they were put in People
);
create index named_shares_subject_idx on public.named_shares (kind, subject_id, created_at);
create index named_shares_person_idx on public.named_shares (person_email) where stopped_at is null;
create index named_shares_property_idx on public.named_shares (property_id);

create table public.appraisal_withdrawals (
  id uuid primary key default gen_random_uuid(),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  snapshot_id uuid not null references public.appraisal_snapshots(id),     -- the newest version it covers
  up_to_version integer not null check (up_to_version between 1 and 1000),
  reason text not null check (reason in ('market', 'property', 'sellers', 'business', 'other')),
  message text not null check (length(btrim(message)) between 1 and 1500), -- what they are told
  private_note text not null default '' check (length(private_note) <= 2000),   -- only Tim ever sees it
  agreements uuid[] not null default '{}',                                 -- the unsigned agreements taken back with it
  held jsonb not null default '[]'::jsonb check (jsonb_typeof(held) = 'array'),   -- the figures taken out of Questions before we meet, as they were
  withdrawn_by text not null,
  withdrawn_at timestamptz not null default now(),
  unique (chain_id, up_to_version)
);
create index appraisal_withdrawals_property_idx on public.appraisal_withdrawals (property_id);

create table public.appraisal_share_mail (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('share', 'share_note', 'updated', 'change', 'withdrawn')),
  snapshot_id uuid not null references public.appraisal_snapshots(id),
  share_id uuid references public.named_shares(id),
  withdrawal_id uuid references public.appraisal_withdrawals(id),
  to_email text not null check (length(to_email) between 3 and 254),
  to_name text not null default '' check (length(to_name) <= 200),
  body text not null default '' check (length(body) <= 2000),              -- change: what was asked; share: the note to them
  by_name text not null default '' check (length(by_name) <= 200),         -- share: the seller who shared it this time
  status text not null default 'queued' check (status in ('queued', 'sending', 'sent', 'failed')),
  error text check (length(error) <= 2000),
  sent_at timestamptz,
  made_by text not null,
  made_at timestamptz not null default now(),
  check ((kind = 'withdrawn') = (withdrawal_id is not null)),
  check (kind = 'withdrawn' or share_id is not null)
);
create index appraisal_share_mail_snapshot_idx on public.appraisal_share_mail (snapshot_id);
create index appraisal_share_mail_open_idx on public.appraisal_share_mail (made_at) where status <> 'sent';
create unique index appraisal_share_mail_once on public.appraisal_share_mail (share_id, snapshot_id, kind) where kind in ('share', 'share_note', 'updated');
create unique index appraisal_share_mail_withdrawn_once on public.appraisal_share_mail (withdrawal_id, to_email) where kind = 'withdrawn';

alter table public.named_shares enable row level security;
alter table public.appraisal_withdrawals enable row level security;
alter table public.appraisal_share_mail enable row level security;
create policy named_shares_agent_read on public.named_shares for select to authenticated using (public.is_agent());
create policy appraisal_withdrawals_agent_read on public.appraisal_withdrawals for select to authenticated using (public.is_agent());
create policy appraisal_share_mail_agent_read on public.appraisal_share_mail for select to authenticated using (public.is_agent());
revoke all on table public.named_shares, public.appraisal_withdrawals, public.appraisal_share_mail from public, anon, authenticated;
grant select on table public.named_shares, public.appraisal_withdrawals, public.appraisal_share_mail to authenticated;
grant all on table public.named_shares, public.appraisal_withdrawals, public.appraisal_share_mail to service_role;

-- a share: kept; its copies only added to; its last day only moves later, and only as a copy is added (shared again with a newer version);
-- stopped once and for good; filed once; nothing else changes
create function public.guard_named_share() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then raise exception 'Records in named_shares are kept'; end if;
  if (to_jsonb(new) - 'copies' - 'expires_at' - 'stopped_at' - 'stopped_by' - 'filed_at') is distinct from (to_jsonb(old) - 'copies' - 'expires_at' - 'stopped_at' - 'stopped_by' - 'filed_at')
     or not (new.copies @> old.copies)
     or (new.expires_at is distinct from old.expires_at and (new.expires_at < old.expires_at or old.expires_at <= now() or old.stopped_at is not null or new.copies <@ old.copies))
     or (old.stopped_at is not null and (new.stopped_at is distinct from old.stopped_at or new.stopped_by is distinct from old.stopped_by or new.copies is distinct from old.copies))
     or (old.filed_at is not null and new.filed_at is distinct from old.filed_at) then
    raise exception 'Records in named_shares never change';
  end if;
  return new;
end $$;
revoke all on function public.guard_named_share() from public, anon, authenticated;
create trigger named_shares_guard before update or delete on public.named_shares for each row execute function public.guard_named_share();
create trigger appraisal_withdrawals_kept before update or delete on public.appraisal_withdrawals for each row execute function public.guard_appraisal_kept();
-- an email about a share: only its sending moves on, as appraisal_mail
create function public.guard_share_mail() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then raise exception 'Records in appraisal_share_mail are kept'; end if;
  if (to_jsonb(new) - 'status' - 'error' - 'sent_at') is distinct from (to_jsonb(old) - 'status' - 'error' - 'sent_at') then
    raise exception 'Records in appraisal_share_mail never change';
  end if;
  if new.status is distinct from old.status and not ((old.status in ('queued', 'failed') and new.status = 'sending')
     or (old.status = 'sending' and new.status in ('sent', 'failed'))) then
    raise exception 'That email can''t go from % to %', old.status, new.status;
  end if;
  return new;
end $$;
revoke all on function public.guard_share_mail() from public, anon, authenticated;
create trigger appraisal_share_mail_guard before update or delete on public.appraisal_share_mail for each row execute function public.guard_share_mail();

alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done',
  'shared', 'share_stopped', 'change_asked', 'withdrawn'));
alter table public.person_links drop constraint person_links_source_check;
alter table public.person_links add constraint person_links_source_check check (source in ('property_people', 'agreement_people', 'prelisting', 'offer_signer',
  'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'named_share'));

-- ═══════════════ 2. who may do what ═══════════════
-- the seller's rule (037's appraisal_vendor_ok, word for word, for the email it is given): a person this copy was sent to who is still an
-- owner or contact on the property. It does not ask whether the copy was withdrawn.
create function public.appraisal_owner_ok(p_snapshot uuid, p_email text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(p_email, '') <> '' and exists (
    select 1 from public.appraisal_snapshots s
     where s.id = p_snapshot
       and exists (select 1 from jsonb_array_elements(s.recipients) r where lower(r->>'email') = lower(p_email))
       and (exists (select 1 from public.property_people pp where pp.property_id = s.property_id and pp.role in ('owner', 'contact')
                     and pp.email <> '' and lower(pp.email) = lower(p_email))
         or (exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = s.property_id and pl.status <> 'closed' and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz) and lower(pl.contact_email) = lower(p_email))
             and not exists (select 1 from public.property_people f where f.property_id = s.property_id and f.role = 'former' and f.email <> '' and lower(f.email) = lower(p_email))))
       )
$$;
create function public.appraisal_withdrawn(p_snapshot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.appraisal_snapshots s join public.appraisal_withdrawals w on w.chain_id = s.chain_id and s.version <= w.up_to_version where s.id = p_snapshot)
$$;
-- 037's gate: the seller's rule for the signed-in person, and (092) never a withdrawn copy
create or replace function public.appraisal_vendor_ok(p_snapshot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and coalesce(auth.jwt()->>'email', '') <> ''
     and public.appraisal_owner_ok(p_snapshot, auth.jwt()->>'email') and not public.appraisal_withdrawn(p_snapshot)
$$;
-- the one exception after a withdrawal: a seller (the same rule as ever) who has themselves signed an agency agreement for this property
-- that names this exact version's permanent link. The link is kept in the agreement's config, frozen by guard_signed_agreement from the
-- first signature, so it is reliable; one typed by hand in any other form, an agreement still a draft or cancelled, or one whose
-- appraisal was "not yet given" (appr pending) opens nothing. Their own signature must have been there before the version was withdrawn
-- (the first withdrawal that covers it): signing afterwards never opens it again.
create function public.appraisal_signed_ok(p_snapshot uuid, p_email text, p_uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.appraisal_owner_ok(p_snapshot, p_email) and exists (
    select 1 from public.appraisal_snapshots s
      join public.agreements a on a.property_id = s.property_id
      join public.agreement_people ap on ap.agreement_id = a.id
     where s.id = p_snapshot and a.status in ('sent', 'parked', 'signed', 'countersigned', 'ended')
       and coalesce(a.config->>'appr', '') <> 'pending'
       and a.config->>'apprUrl' = 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || s.chain_id::text || '&v=' || s.version::text
       and ap.signed_at is not null and (lower(ap.email) = lower(p_email) or (p_uid is not null and ap.user_id = p_uid))
       and not exists (select 1 from public.appraisal_withdrawals w where w.chain_id = s.chain_id and w.up_to_version >= s.version and w.withdrawn_at < ap.signed_at))
$$;
-- the last New Zealand day a share is open
create function public.share_until(p_expires timestamptz) returns date
language sql stable set search_path = public as $$ select ((p_expires - interval '1 second') at time zone 'Pacific/Auckland')::date $$;
revoke all on function public.share_until(timestamptz) from public, anon, authenticated;
-- the live share that lets this email open this copy (null when none): not stopped, not run out, the seller who shared it still has their
-- own access, and the person isn't a former owner here. p_closed: count it even though the copy is withdrawn (for the notice only).
create function public.appraisal_share_of(p_snapshot uuid, p_email text, p_closed boolean default false) returns uuid
language sql stable security definer set search_path = public as $$
  select n.id from public.named_shares n
   where n.kind = 'appraisal' and p_snapshot = any (n.copies) and coalesce(p_email, '') <> '' and n.person_email = lower(p_email)
     and n.stopped_at is null and n.expires_at > now()
     and public.appraisal_owner_ok(p_snapshot, n.shared_by_email)
     and not exists (select 1 from public.property_people f where f.property_id = n.property_id and f.role = 'former' and f.email <> '' and lower(f.email) = n.person_email)
     and (p_closed or not public.appraisal_withdrawn(p_snapshot))
   order by n.expires_at desc, n.id limit 1
$$;
-- the newest version the person a share names can open now, through any live share of theirs, and until when (null: nothing).
-- p_max: count only versions up to this one
create function public.named_share_opens(p_share uuid, p_max integer default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('version', s.version, 'until', public.share_until(o.expires_at))
    from public.named_shares n join public.appraisal_snapshots s on s.chain_id = n.subject_id join public.named_shares o on o.id = public.appraisal_share_of(s.id, n.person_email)
   where n.id = p_share and n.kind = 'appraisal' and (p_max is null or s.version <= p_max) order by s.version desc limit 1
$$;
-- who may READ this copy: a seller, their own signed exception, or a live share. Never used to let anyone act.
create function public.appraisal_reader_ok(p_snapshot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and coalesce(auth.jwt()->>'email', '') <> '' and (public.appraisal_vendor_ok(p_snapshot)
    or public.appraisal_signed_ok(p_snapshot, auth.jwt()->>'email', auth.uid())
    or public.appraisal_share_of(p_snapshot, auth.jwt()->>'email') is not null)
$$;
revoke all on function public.appraisal_owner_ok(uuid, text), public.appraisal_withdrawn(uuid), public.appraisal_vendor_ok(uuid), public.appraisal_signed_ok(uuid, text, uuid),
  public.appraisal_share_of(uuid, text, boolean), public.named_share_opens(uuid, integer), public.appraisal_reader_ok(uuid) from public, anon, authenticated;

-- a withdrawn version's link can't be put on an agreement (037, with the last line)
create or replace function public.agreement_appr_link_ok(p_link text, p_property uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(p_link, '') ~ '^https://packages\.dunnerstunner\.co\.nz/onboarding/\?appraisal=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}&v=[1-9][0-9]{0,3}$'
     and exists (select 1 from public.appraisal_snapshots s
                  where s.chain_id = (substring(p_link from 'appraisal=([0-9a-f-]{36})'))::uuid
                    and s.version = (substring(p_link from '&v=([0-9]+)$'))::int and s.property_id = p_property
                    and not public.appraisal_withdrawn(s.id))   -- 092
$$;

-- ═══════════════ 3. reading ═══════════════
-- (037) a seller's appraisals; and (092) one shared with them, and one withdrawn (its notice only: the address and that it is closed)
create or replace function public.vendor_appraisals_mine() returns jsonb
language sql stable security definer set search_path = public as $$
  with me as (select lower(coalesce(auth.jwt()->>'email', '')) as em),
  q as (select s.id, s.chain_id, s.version, s.sent_at, s.content->>'address' as address, public.appraisal_vendor_ok(s.id) as mine,
          case when auth.uid() is not null then public.appraisal_share_of(s.id, me.em) end as share,
          auth.uid() is not null and public.appraisal_withdrawn(s.id) and (public.appraisal_owner_ok(s.id, me.em) or public.appraisal_share_of(s.id, me.em, true) is not null) as closed
          from public.appraisal_snapshots s, me
         where me.em <> '' and (s.recipients @> jsonb_build_array(jsonb_build_object('email', me.em))
            or exists (select 1 from jsonb_array_elements(s.recipients) r where lower(r->>'email') = me.em)
            or exists (select 1 from public.named_shares n where n.person_email = me.em and s.id = any (n.copies)))),
  best as (select distinct on (chain_id) * from q where mine or share is not null or closed order by chain_id, mine desc, (share is not null) desc, version desc)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('chain_id', b.chain_id, 'snapshot_id', b.id, 'address', b.address, 'version', b.version, 'sent_at', b.sent_at,
      'shared_by', case when not b.mine then (select coalesce(nullif(n.shared_by_name, ''), 'a client of Tim''s') from public.named_shares n where n.id = b.share) end,
      'withdrawn', case when not b.mine and b.share is null then true end)) order by b.sent_at desc), '[]'::jsonb) from best b
$$;

-- (074) the view, for each kind of reader. A seller: as before, and the earlier versions they may open. A shared person: the content, the
-- share's own details, nothing of the seller's, and no word of a version they weren't given. A withdrawn copy: the notice only. Everyone
-- else: Not found, whatever the reason.
create or replace function public.vendor_appraisal_read(p_id uuid, p_version integer default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare chain uuid; sid uuid; nid uuid; s public.appraisal_snapshots; n public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ev bigint; plan jsonb; pl uuid;
  vn integer;   -- 070: this visit's number for this person on this appraisal
  sh public.named_shares; role text; w public.appraisal_withdrawals; signed int; early jsonb; asked_was jsonb; av text;   -- 092
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  chain := public.appraisal_chain_of(p_id);
  if exists (select 1 from public.appraisal_snapshots where id = p_id) then sid := p_id;
  elsif p_version is not null then select id into sid from public.appraisal_snapshots where chain_id = chain and version = p_version;
  else
    sid := public.appraisal_vendor_newest(chain);
    -- 092: no copy of their own: the newest one shared with them, else the newest one that is closed to them
    if sid is null then select x.id into sid from public.appraisal_snapshots x where x.chain_id = chain and public.appraisal_share_of(x.id, em) is not null order by x.version desc limit 1; end if;
    if sid is null then select x.id into sid from public.appraisal_snapshots x where x.chain_id = chain and public.appraisal_withdrawn(x.id)
        and (public.appraisal_owner_ok(x.id, em) or public.appraisal_share_of(x.id, em, true) is not null) order by x.version desc limit 1; end if;
  end if;
  -- 092: how they may see it, in this order; the plan, their questions and the newest version are a seller's only
  if sid is null then raise exception 'Not found'; end if;
  if public.appraisal_vendor_ok(sid) then role := 'seller';
  elsif public.appraisal_share_of(sid, em) is not null then role := 'shared'; select * into sh from public.named_shares where id = public.appraisal_share_of(sid, em);
  elsif not public.appraisal_withdrawn(sid) then raise exception 'Not found';
  elsif p_id = sid or p_version is not null then   -- the exact version a signed agreement names; the plain link shows the notice
    if public.appraisal_signed_ok(sid, em, auth.uid()) then role := 'signed'; end if;
  end if;
  if role is null and not (public.appraisal_owner_ok(sid, em) or public.appraisal_share_of(sid, em, true) is not null) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = sid;
  nid := public.appraisal_vendor_newest(s.chain_id);
  if nid is null then select x.id into nid from public.appraisal_snapshots x where x.chain_id = s.chain_id and public.appraisal_share_of(x.id, em) is not null order by x.version desc limit 1; end if;   -- 092
  if role is null then   -- 092: the notice, and nothing of the appraisal but its address
    select * into w from public.appraisal_withdrawals x where x.chain_id = s.chain_id and x.up_to_version >= s.version order by x.up_to_version limit 1;
    select max(x.version) into signed from public.appraisal_snapshots x where x.chain_id = s.chain_id and public.appraisal_withdrawn(x.id) and public.appraisal_signed_ok(x.id, em, auth.uid());
    select * into n from public.appraisal_snapshots where id = nid;
    return jsonb_build_object('withdrawn', true, 'snapshot_id', s.id, 'chain_id', s.chain_id, 'version', s.version, 'address', s.content->>'address', 'message', w.message,
      'withdrawn_at', w.withdrawn_at, 'signed_version', signed, 'event_id', null,
      'asked', exists (select 1 from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'update_asked' and e.actor = em),
      'newest', case when n.id is not null then jsonb_build_object('snapshot_id', n.id, 'version', n.version, 'sent_at', n.sent_at) end);
  end if;
  if nid is null then nid := sid; end if;   -- 092
  select * into n from public.appraisal_snapshots where id = nid;
  -- 070: once per visit (all of one person's opens of this appraisal, any version, within an hour), even when two reads arrive together
  perform pg_advisory_xact_lock(hashtextextended('appraisal_visit:' || s.chain_id::text || ':' || em, 0));   -- 070
  if not exists (select 1 from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'opened' and e.at > now() - interval '1 hour') then   -- 070
    select count(*) + 1 into vn from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'opened';   -- 070
    insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'opened', em, jsonb_build_object('version', s.version, 'visit', vn)
        || case when role = 'shared' then jsonb_build_object('share_id', sh.id, 'name', sh.person_name, 'as', sh.person_as, 'by', sh.shared_by_name) else '{}'::jsonb end)   -- 070, 092
      returning id into ev;   -- 070
  end if;   -- 070
  if role = 'seller' then   -- 092: a seller's own plan and questions, never another reader's
    select p.plan into plan from public.appraisal_vendor_plans p where p.chain_id = s.chain_id and p.email = em and p.superseded_at is null;
    select pl2.id into pl from public.prelistings pl2 join public.properties p on p.id = pl2.property_id
     where pl2.property_id = s.property_id and pl2.status <> 'closed' and pl2.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
       and lower(pl2.contact_email) = em and pl2.appraisal_id is not null and public.appraisal_chain_of(pl2.appraisal_id) = s.chain_id order by pl2.created_at desc limit 1;
  end if;
  -- 092: the earlier versions they may still open, and (a shared person) what they have asked for
  select coalesce(jsonb_agg(jsonb_build_object('version', x.version, 'sealed_at', x.sealed_at) order by x.version desc), '[]'::jsonb) into early
    from public.appraisal_snapshots x where x.chain_id = s.chain_id and x.version < s.version and public.appraisal_reader_ok(x.id);
  if role = 'shared' then
    select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'text', e.detail->>'text') order by e.at), '[]'::jsonb) into asked_was from public.appraisal_events e
     where e.chain_id = s.chain_id and e.kind = 'change_asked' and e.actor = em;   -- their own words, whichever owner's share they came through
  end if;
  return jsonb_build_object('snapshot_id', s.id, 'chain_id', s.chain_id, 'version', s.version, 'sent_at', s.sent_at, 'sealed_at', s.sealed_at, 'seal_sha256', s.seal_sha256,
    'expires_at', public.appraisal_ends_at(s.sealed_at, s.content), 'content', s.content, 'plan', plan, 'prelisting_id', pl, 'event_id', ev,
    'asked', exists (select 1 from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'update_asked' and e.actor = em),
    'newest', jsonb_build_object('snapshot_id', n.id, 'version', n.version, 'sent_at', n.sent_at, 'expires_at', public.appraisal_ends_at(n.sealed_at, n.content)),
    'role', role, 'earlier', early,   -- 092
    'shared', case when role = 'shared' then jsonb_build_object('name', sh.person_name, 'by', sh.shared_by_name, 'until', public.share_until(sh.expires_at), 'asked', asked_was) end);   -- 092
end $$;

-- (037) a file in a copy they may read: the reading gate (092)
create or replace function public.appraisal_vendor_can_read(p_snapshot uuid, p_bucket text, p_path text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(p_bucket, '') in ('appraisal-media', 'appraisal-video', 'property-files') and coalesce(p_path, '') <> '' and position('..' in p_path) = 0
     and exists (select 1 from public.appraisal_snapshots s where s.id = p_snapshot and public.appraisal_reader_ok(s.id)
                  and s.paths @> jsonb_build_array(jsonb_build_object('bucket', p_bucket, 'path', p_path)))
$$;
-- (049) a document opened, by anyone who may read the copy (092)
create or replace function public.vendor_appraisal_doc_open(p_snapshot uuid, p_item text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ttl text;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_reader_ok(p_snapshot) then raise exception 'Not found'; end if;
  if public.is_agent() then return jsonb_build_object('logged', false); end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select i->>'title' into ttl from jsonb_array_elements(coalesce(s.content->'sections', '[]'::jsonb)) sec, jsonb_array_elements(case when jsonb_typeof(sec->'items') = 'array' then sec->'items' else '[]'::jsonb end) i
   where sec->>'type' = 'docs' and i->>'id' = p_item limit 1;
  if ttl is null then raise exception 'Not found'; end if;
  if (select count(*) from public.appraisal_doc_opens o where o.snapshot_id = s.id and o.actor = em and o.at > now() - interval '1 hour') >= 60 then
    return jsonb_build_object('logged', false);
  end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor) values (s.id, s.chain_id, s.property_id, p_item, left(ttl, 200), em);
  return jsonb_build_object('logged', true);
end $$;
-- (051)
create or replace function public.vendor_doc_opens_mine(p_snapshot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_snapshot is not null and public.appraisal_reader_ok(p_snapshot) and not public.is_agent()
$$;
-- (051), naming a shared person (092)
create or replace function public.appraisal_doc_opens_claim(p_snapshot uuid, p_actor text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ids bigint[]; first_at timestamptz; ops jsonb; em text := lower(btrim(coalesce(p_actor, '')));
begin
  perform pg_advisory_xact_lock(hashtextextended('appraisal_doc_mail:' || coalesce(p_snapshot::text, '') || ':' || em, 0));
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is null then return null; end if;
  select array_agg(o.id order by o.at), min(o.at) into ids, first_at from public.appraisal_doc_opens o
   where o.snapshot_id = s.id and o.actor = em and not exists (select 1 from public.appraisal_doc_mail m where m.snapshot_id = s.id and m.actor = em and o.id = any(m.open_ids));
  if ids is null or first_at > now() - interval '10 minutes' then return null; end if;
  ids := ids[1:200];
  insert into public.appraisal_doc_mail (snapshot_id, actor, open_ids) values (s.id, em, ids);
  select jsonb_agg(jsonb_build_object('item', o.item, 'title', o.title, 'at', o.at) order by o.at) into ops from public.appraisal_doc_opens o where o.id = any(ids);
  return jsonb_build_object('opens', ops, 'address', s.content->>'address', 'appraisal_id', s.appraisal_id, 'version', s.version,
    'who', coalesce((select r->>'name' from jsonb_array_elements(s.recipients) r where lower(r->>'email') = em limit 1),
                    (select n.person_name from public.named_shares n where n.person_email = em and s.id = any (n.copies) order by n.created_at desc limit 1)), 'email', em);   -- 092
end $$;

-- (074) "Ask for an updated report": also on a withdrawn copy, and by a person it was shared with. It returns no content.
create or replace function public.vendor_appraisal_ask_update(p_snapshot uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; n public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ev bigint;
  closed boolean; share uuid; det jsonb;   -- 092
begin
  if auth.uid() is null or em = '' or p_snapshot is null then raise exception 'Not found'; end if;
  closed := public.appraisal_withdrawn(p_snapshot);   -- 092
  if not public.appraisal_owner_ok(p_snapshot, em) then share := public.appraisal_share_of(p_snapshot, em, true); if share is null then raise exception 'Not found'; end if; end if;   -- 092
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not closed and now() < public.appraisal_ends_at(s.sealed_at, s.content) then raise exception 'This appraisal is still current'; end if;
  -- an old version, when a newer one they may open is still current: that newer one is their answer
  select x.* into n from public.appraisal_snapshots x where x.chain_id = s.chain_id and (public.appraisal_vendor_ok(x.id) or public.appraisal_share_of(x.id, em) is not null) order by x.version desc limit 1;   -- 092
  if n.version > s.version and now() < public.appraisal_ends_at(n.sealed_at, n.content) then
    raise exception 'There''s a newer version of this appraisal, which is still current';
  end if;
  det := jsonb_build_object('version', s.version);
  if share is not null then select det || jsonb_build_object('share_id', x.id, 'name', x.person_name, 'as', x.person_as, 'by', x.shared_by_name) into det from public.named_shares x where x.id = share; end if;   -- 092
  if closed then det := det || '{"withdrawn": true}'::jsonb; end if;   -- 092
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'update_asked', em, det)
    on conflict (snapshot_id, actor) where kind = 'update_asked' do nothing returning id into ev;
  return jsonb_build_object('event_id', ev, 'asked', true);
end $$;

-- ═══════════════ 4. sharing ═══════════════
-- one at a time per appraisal: sharing, stopping a share, "I'd like to proceed", sending an updated version, and withdrawing. Always taken
-- first; a seller's own hold (named_share_make) only after it, so two can never wait for each other.
create function public.share_hold(p_chain uuid) returns void
language sql security definer set search_path = public as $$ select pg_advisory_xact_lock(hashtextextended('named_share:' || p_chain::text, 0)) $$;

-- puts the person in People once, as the seller's lawyer or adviser: found by email first (person_find), never added to marketing, and
-- never waiting for a person Tim is working on. The locks are taken in 072's order and without waiting (their email's matching lock, the
-- person, their ways to reach them); a few short tries, then left for later (agent_named_shares_file). Never stops a share.
create function public.named_share_file(p_share uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare n public.named_shares; cid uuid; seller uuid; i int; got boolean := false; was text := current_setting('lock_timeout');
begin
  select * into n from public.named_shares where id = p_share;
  if n.id is null or n.filed_at is not null then return n.filed_at is not null; end if;
  for i in 1 .. 4 loop
    begin
      perform set_config('lock_timeout', '200ms', true);
      if not pg_try_advisory_xact_lock(hashtext('lw0-person:' || n.person_email)) then raise exception using errcode = 'lock_not_available', message = 'The email is busy'; end if;
      perform 1 from public.crm_contacts ct where ct.id in (select m.contact_id from public.crm_contact_methods m where m.kind = 'email' and m.value_norm = n.person_email) order by ct.id for no key update nowait;
      perform 1 from public.crm_contact_methods m where m.contact_id in (select x.contact_id from public.crm_contact_methods x where x.kind = 'email' and x.value_norm = n.person_email) order by m.id for update nowait;
      cid := public.person_link('named_share', n.id, n.property_id, n.person_name, null, n.person_email, null, true, case when n.person_as = 'Lawyer' then 'solicitor' else 'other' end, true);
      if cid is not null then
        if n.person_firm <> '' then update public.crm_contacts set organisation_name = n.person_firm where id = cid and coalesce(organisation_name, '') = ''; end if;
        -- beside the seller who shared it, where that seller is already a person
        select l.contact_id into seller from public.person_links l join public.property_people pp on l.source = 'property_people' and l.source_id = pp.id
         where pp.property_id = n.property_id and lower(pp.email) = lower(n.shared_by_email) order by pp.position limit 1;
        if seller is not null and seller <> cid then
          insert into public.crm_relationships (from_contact_id, to_contact_id, relationship, started_on)
            select seller, cid, case n.person_as when 'Lawyer' then 'lawyer' when 'Family' then 'family' else 'other' end, current_date
             where not exists (select 1 from public.crm_relationships r where (r.from_contact_id = seller and r.to_contact_id = cid) or (r.from_contact_id = cid and r.to_contact_id = seller))
            on conflict (from_contact_id, to_contact_id, relationship) do nothing;
        end if;
        update public.named_shares set filed_at = now() where id = n.id;
      end if;
      got := cid is not null;
      perform set_config('lock_timeout', was, true);
      exit;
    exception
      when lock_not_available then got := false;
      when others then got := false; exit;
    end;
    if i < 4 then perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.2) * (0.8 + random() * 0.4)); end if;
  end loop;
  return got;
end $$;

-- the rules for a share, whoever makes it. Returns the share's id and its emails. Someone who can open this very copy is refused; someone
-- with a live share of an older (or withdrawn) copy only is given this one for 30 days from today, and emailed: on the same share when the
-- same seller shares again, on a share of its own when it is another owner.
create function public.named_share_make(p_snapshot uuid, p_seller text, p_name text, p_email text, p_as text, p_firm text, p_note text, p_agent boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; nm text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')); em text := lower(btrim(coalesce(p_email, '')));
  fm text := btrim(regexp_replace(coalesce(p_firm, ''), '\s+', ' ', 'g')); nt text := btrim(coalesce(p_note, '')); sel text := lower(p_seller); me text := lower(coalesce(auth.jwt()->>'email', ''));
  own text[]; sname text; old public.named_shares; sid uuid; ends timestamptz; ids uuid[]; mid uuid; ev bigint;
begin
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if length(nm) < 2 or length(nm) > 120 then raise exception 'Add their full name'; end if;
  if nm ~ '[<>@\\/]' or nm ~ '[[:cntrl:]]' or nm ~* '(https?:|www\.)' then raise exception 'Type just their name'; end if;
  if public.person_joint(nm) then raise exception 'One person at a time: share with each of them separately'; end if;
  if length(em) > 254 or em !~ '^[^@[:space:]<>",;:\\]+@[^@[:space:]<>",;:\\]+\.[^@[:space:]<>",;:\\]+$' then raise exception 'Check their email address'; end if;
  if coalesce(p_as, '') not in ('Lawyer', 'Accountant', 'Family', 'Trustee', 'Other adviser') then raise exception 'Choose who they are'; end if;
  if length(fm) > 120 or fm ~ '[<>@[:cntrl:]]' or fm ~* '(https?:|www\.)' then raise exception 'Type just the firm''s name'; end if;
  if length(nt) > 500 then raise exception 'Keep the note under 500 characters'; end if;
  if nt ~* '(https?://|www\.)' then raise exception 'Leave web links out of the note'; end if;
  select a.emails into own from public.offer_agent_own() a;
  if em = any (coalesce(own, '{}')) or exists (select 1 from public.agents a where lower(btrim(a.email)) = em) or exists (select 1 from public.site_profile p where lower(btrim(p.email)) = em) then
    raise exception 'That''s Tim''s own email. He has this already'; end if;
  if em = sel or exists (select 1 from public.appraisal_snapshots x, jsonb_array_elements(x.recipients) r where x.chain_id = s.chain_id and lower(r->>'email') = em)
     or exists (select 1 from public.property_people pp where pp.property_id = s.property_id and lower(btrim(pp.email)) = em)
     or exists (select 1 from public.prelistings pl where pl.property_id = s.property_id and lower(btrim(pl.contact_email)) = em) then
    raise exception 'That email belongs to an owner here, so there''s no need to share it with them. Text Tim if they can''t open it'; end if;
  perform public.share_hold(s.chain_id);
  if not p_agent then perform pg_advisory_xact_lock(hashtextextended('named_share_seller:' || me, 0)); end if;   -- the day's limit is per seller, over every appraisal
  if public.appraisal_withdrawn(s.id) or not public.appraisal_owner_ok(s.id, sel) then raise exception 'Not found'; end if;
  if exists (select 1 from public.appraisal_snapshots x where x.chain_id = s.chain_id and x.version > s.version and public.appraisal_owner_ok(x.id, sel)) then
    raise exception 'There''s a newer version of this appraisal. Open that one to share it'; end if;
  select n.* into old from public.named_shares n where n.id = public.appraisal_share_of(s.id, em);
  if old.id is not null then raise exception '% can already open this, until %', old.person_name, to_char(public.share_until(old.expires_at), 'FMDD FMMonth'); end if;
  -- this seller's own live share of another copy: this copy goes on it. Another owner's share is left alone: a share lives by the one who made it
  select n.* into old from public.named_shares n where n.kind = 'appraisal' and n.subject_id = s.chain_id and n.person_email = em and n.stopped_at is null and n.expires_at > now()
     and lower(n.shared_by_email) = sel order by n.expires_at desc, n.id limit 1 for update;
  -- each person counts once, however many copies they have
  if (select count(distinct n.person_email) from public.named_shares n where n.kind = 'appraisal' and n.subject_id = s.chain_id and n.stopped_at is null and n.expires_at > now() and n.person_email <> em) >= 6 then
    raise exception 'This is already shared with 6 people. Stop one before sharing with another'; end if;
  if old.id is null and (select count(*) from public.named_shares n where n.kind = 'appraisal' and n.subject_id = s.chain_id) >= 20 then raise exception 'This has been shared as many times as it can be. Get in touch with Tim'; end if;
  if not p_agent and (select count(distinct e.detail->>'share_id') from public.appraisal_events e where e.kind = 'shared' and e.actor = me and e.at > now() - interval '24 hours'
      and e.detail->>'share_id' is distinct from old.id::text) >= 5 then
    raise exception 'You can share with 5 people in a day. Try again tomorrow, or ask Tim to share it for you'; end if;
  select coalesce(nullif(btrim(r->>'name'), ''), split_part(sel, '@', 1)) into sname from jsonb_array_elements(s.recipients) r where lower(r->>'email') = sel limit 1;
  sname := left(coalesce(sname, ''), 200);
  ends := ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland';   -- 30 days: to the end of the 30th
  if old.id is not null then
    update public.named_shares set copies = copies || s.id, expires_at = greatest(expires_at, ends) where id = old.id;
    sid := old.id; nm := old.person_name; fm := old.person_firm;
  else
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, person_firm, note, shared_by_email, shared_by_name, made_by, expires_at)
      values ('appraisal', s.chain_id, array[s.id], s.property_id, nm, em, p_as, fm, nt, sel, sname, me, ends) returning id into sid;
  end if;
  insert into public.appraisal_share_mail (kind, snapshot_id, share_id, to_email, to_name, body, by_name, made_by) values ('share', s.id, sid, em, nm, nt, sname, me) returning id into mid; ids := array[mid];
  insert into public.appraisal_share_mail (kind, snapshot_id, share_id, to_email, to_name, by_name, made_by) values ('share_note', s.id, sid, sel, sname, sname, me) returning id into mid; ids := ids || mid;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by)
    values (s.id, s.chain_id, s.property_id, 'shared', me, jsonb_build_object('version', s.version, 'share_id', sid, 'name', nm, 'as', coalesce(old.person_as, p_as), 'firm', fm, 'by', sname),
      case when p_agent then now() end, case when p_agent then now() end, case when p_agent then me end) returning id into ev;
  perform public.named_share_file(sid);
  return jsonb_build_object('share_id', sid, 'mail_ids', to_jsonb(ids), 'event_id', case when p_agent then null else ev end, 'until', public.share_until((select expires_at from public.named_shares where id = sid)));
end $$;
revoke all on function public.share_hold(uuid), public.named_share_file(uuid), public.named_share_make(uuid, text, text, text, text, text, text, boolean) from public, anon, authenticated;

-- a seller shares the newest copy they may open
create function public.vendor_appraisal_share(p_snapshot uuid, p_name text, p_email text, p_as text, p_firm text default '', p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare chain uuid;
begin
  if auth.uid() is null or p_snapshot is null or public.is_agent() or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select chain_id into chain from public.appraisal_snapshots where id = p_snapshot;
  if p_snapshot is distinct from public.appraisal_vendor_newest(chain) then raise exception 'There''s a newer version of this appraisal. Open that one to share it'; end if;
  return public.named_share_make(p_snapshot, auth.jwt()->>'email', p_name, p_email, p_as, p_firm, p_note, false);
end $$;
-- Tim shares it for one of the sellers it was sent to
create function public.agent_appraisal_share(p_snapshot uuid, p_for text, p_name text, p_email text, p_as text, p_firm text default '', p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is null then raise exception 'Not found'; end if;
  if public.appraisal_withdrawn(s.id) then raise exception 'You withdrew this appraisal. Send an updated version first'; end if;
  if not public.appraisal_owner_ok(s.id, p_for) then raise exception 'Choose one of the owners you sent this version to'; end if;
  if exists (select 1 from public.appraisal_snapshots x where x.chain_id = s.chain_id and x.version > s.version and public.appraisal_owner_ok(x.id, p_for)) then raise exception 'There''s a newer version of this appraisal. Share that one'; end if;
  return public.named_share_make(s.id, p_for, p_name, p_email, p_as, p_firm, p_note, true);
end $$;

-- who can see it: for every owner it was sent to (never a shared person, never another reader). No email addresses. opened_at: when that
-- person last opened any of it. On a live one: current, whether they can open the newest copy this owner has; version, the newest one they can open (null: none), never one newer than that.
create function public.vendor_appraisal_shares(p_snapshot uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare chain uuid; em text := lower(coalesce(auth.jwt()->>'email', '')); ag uuid; ls jsonb; top integer;
begin
  if auth.uid() is null or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select chain_id into chain from public.appraisal_snapshots where id = p_snapshot;
  select version into top from public.appraisal_snapshots where id = public.appraisal_vendor_newest(chain);
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'name', n.person_name, 'as', n.person_as, 'firm', n.person_firm, 'by', case when lower(n.shared_by_email) = em then 'you' else n.shared_by_name end,
      'at', n.created_at, 'until', coalesce((o.j->>'until')::date, public.share_until(n.expires_at)), 'version', (o.j->>'version')::int, 'current', coalesce((o.j->>'version')::int = top, false), 'state', case when n.stopped_at is not null then 'stopped' when n.expires_at <= now() then 'ended'
          when exists (select 1 from unnest(n.copies) c where public.appraisal_owner_ok(c, n.shared_by_email)) then 'live' else 'ended' end,
      'stopped_at', n.stopped_at, 'stopped_by', case when n.stopped_by is null then null when lower(n.stopped_by) = em then 'you' when exists (select 1 from public.agents a where lower(a.email) = lower(n.stopped_by)) then 'Tim'
          else coalesce((select nullif(btrim(r->>'name'), '') from public.appraisal_snapshots x, jsonb_array_elements(x.recipients) r where x.chain_id = chain and lower(r->>'email') = lower(n.stopped_by) limit 1), 'another owner') end,
      'opened_at', (select max(e.at) from public.appraisal_events e where e.chain_id = chain and e.kind = 'opened' and e.actor = n.person_email and e.detail ? 'share_id' and (n.stopped_at is null or e.at <= n.stopped_at))) order by n.created_at desc), '[]'::jsonb)
    into ls from public.named_shares n left join lateral (select case when n.stopped_at is null and n.expires_at > now() then public.named_share_opens(n.id, top) end as j) o on true
   where n.kind = 'appraisal' and n.subject_id = chain;
  -- once a draft agency agreement has been sent to them: the share screen offers to send that too, by its own lawyer link
  select a.id into ag from public.agreements a join public.appraisal_snapshots s on s.id = p_snapshot and a.property_id = s.property_id join public.agreement_people ap on ap.agreement_id = a.id
   where a.status in ('sent', 'parked') and (ap.user_id = auth.uid() or lower(ap.email) = em) order by a.created_at desc limit 1;
  return jsonb_build_object('people', ls, 'agreement_id', ag);
end $$;

-- stop a share: Tim, or any owner it was sent to who may still open one of its copies. At once, and for
-- good, with any other live share of this appraisal the same person has (another owner's), so "can't open it any more" is true.
create function public.appraisal_share_stop(p_share uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n public.named_shares; me text := lower(coalesce(auth.jwt()->>'email', '')); s public.appraisal_snapshots; ag boolean := public.is_agent();
begin
  if auth.uid() is null or me = '' then raise exception 'Not found'; end if;
  select * into n from public.named_shares where id = p_share and kind = 'appraisal';
  if n.id is null or not (ag or exists (select 1 from public.appraisal_snapshots x where x.chain_id = n.subject_id and public.appraisal_vendor_ok(x.id))) then raise exception 'Not found'; end if;
  perform public.share_hold(n.subject_id);
  select * into n from public.named_shares where id = p_share for update;
  if n.stopped_at is not null then return jsonb_build_object('stopped', true, 'already', true); end if;
  update public.named_shares set stopped_at = now(), stopped_by = me
   where id = n.id or (kind = n.kind and subject_id = n.subject_id and person_email = n.person_email and stopped_at is null and expires_at > now());
  select * into s from public.appraisal_snapshots where id = n.copies[cardinality(n.copies)];
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by)
    values (s.id, s.chain_id, s.property_id, 'share_stopped', me, jsonb_build_object('version', s.version, 'share_id', n.id, 'name', n.person_name, 'as', n.person_as), now(), now(), me);
  return jsonb_build_object('stopped', true, 'already', false);
end $$;

-- "Anything you'd like changed?": a shared person's words, to Tim and to the seller who shared it. It changes nothing.
create function public.vendor_appraisal_change_ask(p_snapshot uuid, p_text text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n public.named_shares; s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); t text := btrim(coalesce(p_text, '')); ev bigint; mid uuid;
begin
  if auth.uid() is null or em = '' or p_snapshot is null then raise exception 'Not found'; end if;
  select * into n from public.named_shares where id = public.appraisal_share_of(p_snapshot, em) for update;
  if n.id is null then raise exception 'Not found'; end if;
  if t = '' then raise exception 'Type what you''d like changed first'; end if;
  if length(t) > 1500 then raise exception 'Keep it under 1,500 characters'; end if;
  if t ~* '(https?://|www\.)' then raise exception 'Leave web links out. You can reply to the email with them'; end if;
  if (select count(*) from public.appraisal_events e where e.chain_id = n.subject_id and e.kind = 'change_asked' and e.actor = em and e.at > now() - interval '24 hours') >= 3
     or (select count(*) from public.appraisal_events e where e.chain_id = n.subject_id and e.kind = 'change_asked' and e.actor = em) >= 10 then
    raise exception 'Tim has your earlier messages. Reply to the email to add to them'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail)
    values (s.id, s.chain_id, s.property_id, 'change_asked', em, jsonb_build_object('version', s.version, 'share_id', n.id, 'name', n.person_name, 'as', n.person_as, 'by', n.shared_by_name, 'text', t)) returning id into ev;
  insert into public.appraisal_share_mail (kind, snapshot_id, share_id, to_email, to_name, body, made_by) values ('change', s.id, n.id, n.shared_by_email, n.shared_by_name, t, em) returning id into mid;
  return jsonb_build_object('event_id', ev, 'mail_ids', jsonb_build_array(mid), 'at', now());
end $$;

-- Tim's list: for each live share of an appraisal, the newest version that person can open now and until when, or null when nothing
create function public.agent_appraisal_shares_open(p_chain uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_object_agg(n.id, public.named_share_opens(n.id)), '{}'::jsonb) from public.named_shares n
     where n.kind = 'appraisal' and n.subject_id = p_chain and n.stopped_at is null and n.expires_at > now());
end $$;

-- anyone shared with who isn't in People yet (a person was busy at the time): put there now
create function public.agent_named_shares_file() returns integer
language plpgsql security definer set search_path = public as $$
declare r record; k int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  for r in select id from public.named_shares where filed_at is null order by created_at limit 20 loop if public.named_share_file(r.id) then k := k + 1; end if; end loop;
  return k;
end $$;
revoke all on function public.vendor_appraisal_share(uuid, text, text, text, text, text), public.agent_appraisal_share(uuid, text, text, text, text, text, text), public.vendor_appraisal_shares(uuid),
  public.appraisal_share_stop(uuid), public.vendor_appraisal_change_ask(uuid, text), public.agent_named_shares_file(), public.agent_appraisal_shares_open(uuid) from public, anon;
grant execute on function public.vendor_appraisal_share(uuid, text, text, text, text, text), public.agent_appraisal_share(uuid, text, text, text, text, text, text), public.vendor_appraisal_shares(uuid),
  public.appraisal_share_stop(uuid), public.vendor_appraisal_change_ask(uuid, text), public.agent_named_shares_file(), public.agent_appraisal_shares_open(uuid) to authenticated;

-- ═══════════════ 5. the emails ═══════════════
-- may the signed-in person set this email going: Tim any of them; anyone else only one they made themselves, the first time
create function public.share_mail_mine(p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.appraisal_share_mail m where m.id = p_id
    and (public.is_agent() or (m.status = 'queued' and m.made_by = lower(coalesce(auth.jwt()->>'email', '')))))
$$;
-- (the notify function, as the service) takes one email to send, once, with what it says. One whose share has since been stopped, or whose
-- copy has been withdrawn, is not sent: {skip: why}. Null when it is already going or gone.
create function public.share_mail_take(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.appraisal_share_mail; n public.named_shares; s public.appraisal_snapshots; w public.appraisal_withdrawals; why text;
begin
  update public.appraisal_share_mail set status = 'sending', error = null where id = p_id and status in ('queued', 'failed') returning * into m;
  if m.id is null then return null; end if;
  select * into s from public.appraisal_snapshots where id = m.snapshot_id;
  -- an update: the share they open it through (two owners may share with one person), so the email and the page say the same day and name
  if m.share_id is not null then select * into n from public.named_shares where id = coalesce(case when m.kind = 'updated' then public.appraisal_share_of(m.snapshot_id, m.to_email) end, m.share_id); end if;
  if m.withdrawal_id is not null then select * into w from public.appraisal_withdrawals where id = m.withdrawal_id; end if;
  if m.kind in ('share', 'updated') and public.appraisal_share_of(m.snapshot_id, m.to_email) is null then why := 'Their access had stopped, so nothing was sent'; end if;
  if m.kind in ('share_note', 'change') and not public.appraisal_owner_ok(m.snapshot_id, m.to_email) then why := 'They can''t open this appraisal any more, so nothing was sent'; end if;
  if why is not null then
    update public.appraisal_share_mail set status = 'failed', error = why where id = m.id;
    return jsonb_build_object('skip', why);
  end if;
  return jsonb_build_object('id', m.id, 'kind', m.kind, 'to', m.to_email, 'name', m.to_name, 'address', s.content->>'address', 'chain_id', s.chain_id, 'version', s.version,
    'by', coalesce(nullif(m.by_name, ''), n.shared_by_name), 'by_tim', case when n.id is not null then exists (select 1 from public.agents a where lower(btrim(a.email)) = m.made_by) end, 'person', n.person_name, 'as', n.person_as,
    'note', case when m.kind = 'share' then m.body end,
    'until', case when n.id is not null then public.share_until(n.expires_at) end, 'changed', s.content->>'whats_changed', 'text', m.body, 'message', w.message);
end $$;
create function public.share_mail_done(p_id uuid, p_ok boolean, p_error text default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare k int;
begin
  update public.appraisal_share_mail set status = case when p_ok then 'sent' else 'failed' end, sent_at = case when p_ok then now() end, error = case when p_ok then null else left(coalesce(p_error, 'It didn''t send'), 500) end
   where id = p_id and status = 'sending';
  get diagnostics k = row_count; return k = 1;
end $$;
-- one left "sending" (the send was cut off): Tim checked and it did not arrive
create function public.agent_share_mail_unstick(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.appraisal_share_mail set status = 'failed', error = 'Checked by Tim: it did not arrive' where id = p_id and status = 'sending';
  if not found then raise exception 'That email isn''t waiting on a check'; end if;
end $$;
revoke all on function public.share_mail_mine(uuid), public.agent_share_mail_unstick(uuid) from public, anon;
grant execute on function public.share_mail_mine(uuid), public.agent_share_mail_unstick(uuid) to authenticated;
revoke all on function public.share_mail_take(uuid), public.share_mail_done(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.share_mail_take(uuid), public.share_mail_done(uuid, boolean, text) to service_role;

-- ═══════════════ 6. an updated version ═══════════════
-- send (074), with "What's changed" sealed in the copy (p_extras.whatChanged, an updated version only) and the live shares ticked on the
-- Send page given this version too (p_extras.shares): the lines marked 092. No shares sent: nobody shared with gets it, and they keep the
-- version they had. Their days are not restarted.
create or replace function public.agent_appraisal_send(p_id uuid, p_recipients text[], p_subject text, p_body text, p_extras jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; built jsonb; chain uuid; ver int; sid uuid; mid uuid; em text; nm text; rec jsonb := '[]'::jsonb; ems text[] := '{}'; prob text;
  sealed timestamptz; files jsonb; pths jsonb; missing text;
  nzd date; vd date;   -- 074: today in New Zealand, and the last day this copy is valid
  chg text; sv jsonb; shr public.named_shares; smid uuid; smids uuid[] := '{}'; schg uuid[] := '{}'; sh_id uuid;   -- 092
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id for update;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status = 'sent' then raise exception 'This appraisal has already been sent. To change it, make an updated version'; end if;
  if not (r.setup ? 'v') then raise exception 'Only an appraisal written from its set-up page can be sent'; end if;
  if r.property_id is null then raise exception 'This appraisal isn''t on a property file, so there is no one to send it to'; end if;
  if (case when jsonb_typeof(r.fields->'ranges') = 'array' then jsonb_array_length(r.fields->'ranges') else 0 end) = 0 then raise exception 'Add your price range on the set-up page first'; end if;
  if coalesce(array_length(p_recipients, 1), 0) = 0 then raise exception 'Choose who it goes to'; end if;
  if array_length(p_recipients, 1) > 10 then raise exception 'At most 10 people at once'; end if;
  foreach em in array p_recipients loop
    em := lower(btrim(coalesce(em, '')));
    if em = '' or em = any(ems) then continue; end if;
    select nullif(btrim(coalesce(nullif(pp.pref_name, ''), pp.legal_name)), '') into nm from public.property_people pp
     where pp.property_id = r.property_id and pp.role in ('owner', 'contact') and pp.email <> '' and lower(pp.email) = em order by pp.position limit 1;
    if not found then
      select nullif(btrim(pl.contact_name), '') into nm from public.prelistings pl join public.properties p on p.id = pl.property_id
       where pl.property_id = r.property_id and pl.status <> 'closed' and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
         and lower(pl.contact_email) = em order by pl.created_at desc limit 1;
      if not found then raise exception '% isn''t an owner or contact on this property. Add them to the property file first', em; end if;
    end if;
    ems := ems || em; rec := rec || jsonb_strip_nulls(jsonb_build_object('email', em, 'name', nm));
  end loop;
  if jsonb_array_length(rec) = 0 then raise exception 'Choose who it goes to'; end if;
  if length(btrim(coalesce(p_subject, ''))) = 0 then raise exception 'Add a subject'; end if;
  if position('[the appraisal link]' in coalesce(p_body, '')) = 0 then raise exception 'Keep [the appraisal link] in the email: it becomes their link when it goes'; end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(p_subject, p_body));
  if prob <> '' then raise exception 'The email: %', prob; end if;
  if p_body ~ '\[Tim to [^]]*\]' then raise exception 'Fill or delete the marked blanks in the email first'; end if;

  -- 074: how long it is valid for: the date Tim saw on the Send page (p_extras.validUntil, a New Zealand day), or six weeks from today when
  -- the page sent none (a page loaded before this change). One that isn't a real date, isn't after today, or is over 12 months away is
  -- refused, and nothing is sent.
  nzd := (now() at time zone 'Pacific/Auckland')::date;
  vd := nzd + 42;
  if jsonb_typeof(p_extras) = 'object' and p_extras ? 'validUntil' then
    if jsonb_typeof(p_extras->'validUntil') is distinct from 'string' or (p_extras->>'validUntil') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
       or not pg_input_is_valid(p_extras->>'validUntil', 'date') then
      raise exception 'Choose the date this appraisal is valid until';
    end if;
    vd := (p_extras->>'validUntil')::date;
    if vd <= nzd then raise exception 'The valid until date has to be after today. Choose a later date'; end if;
    if vd > (nzd + interval '12 months')::date then raise exception 'The valid until date can be at most 12 months away. Choose an earlier date'; end if;
  end if;

  -- 092: what has changed since the version they have, in Tim's words, checked as the rest of the appraisal's wording is
  if jsonb_typeof(p_extras) = 'object' and p_extras ? 'whatChanged' then
    if jsonb_typeof(p_extras->'whatChanged') is distinct from 'string' then raise exception 'What''s changed couldn''t be read. Type it again'; end if;
    chg := btrim(p_extras->>'whatChanged');
    if length(chg) > 1500 then raise exception 'Keep "What''s changed" under 1,500 characters'; end if;
    prob := public.appraisal_wording_problem(to_jsonb(chg));
    if prob <> '' then raise exception 'What''s changed: %', prob; end if;
    if public.appraisal_contact_problem(chg) then raise exception 'What''s changed holds a link, a phone number or an email, which don''t belong on an appraisal'; end if;
  end if;
  if jsonb_typeof(p_extras) = 'object' and jsonb_typeof(p_extras->'shares') = 'array' then
    if jsonb_array_length(p_extras->'shares') > 20 then raise exception 'That''s too many people at once'; end if;
    for sv in select x from jsonb_array_elements(p_extras->'shares') x loop
      if jsonb_typeof(sv) is distinct from 'string' or not pg_input_is_valid(sv #>> '{}', 'uuid') then raise exception 'Choose again who it is shared with'; end if;
      sh_id := (sv #>> '{}')::uuid;
      if not (sh_id = any (schg)) then schg := schg || sh_id; end if;
    end loop;
  end if;
  perform public.share_hold(public.appraisal_chain_of(r.id));

  built := public.appraisal_snapshot_build(r.id, p_extras);
  built := jsonb_set(built, '{content,valid_until}', to_jsonb(to_char(vd, 'YYYY-MM-DD')));   -- 074: sealed inside the copy; set here and nowhere else
  built := built #- '{content,whats_changed}';   -- 092: likewise
  if coalesce(chg, '') <> '' and exists (select 1 from public.appraisal_snapshots x where x.chain_id = public.appraisal_chain_of(r.id)) then
    built := jsonb_set(built, '{content,whats_changed}', to_jsonb(chg));
  end if;
  -- {{reach}} in Tim's wording (the sealed sections, figures and comparables, his ticked "how it compares" among them, or his set-up)
  -- while the contact being sealed has no way to reach him (Call, Text and Email all off): the contact line would come out as nothing,
  -- so the send is refused in the set-up page's own words (appraisal-core.js REACH_OFF), even from a page loaded before a switch went off
  if public.appraisal_reach_off(built->'content'->'site')
     and position('{{reach}}' in jsonb_build_array(built->'content'->'sections', built->'content'->'fields', built->'content'->'comps', r.setup)::text) > 0 then
    raise exception '%', 'Your contact line ({{reach}}) is in your wording, but Call, Text and Email are all switched off. Turn one on in your settings, or take {{reach}} out.';
  end if;
  -- the copy's wording is limited to 2 MB (photos and videos are files, not counted): said plainly, not as the table's check
  if length((built->'content')::text) > 2000000 then
    raise exception 'This appraisal is too long to send (its wording is over 2 MB). Shorten or remove some sections, then send again';
  end if;
  chain := public.appraisal_chain_of(r.id);
  select coalesce(max(version), 0) + 1 into ver from public.appraisal_snapshots where chain_id = chain;
  -- sealed now: each listed file as storage holds it (size and storage's checksum), and the fingerprint over the whole. An empty entry is
  -- never sealed, and a listed file missing from storage stops the send, named, so nothing is sealed that isn't there.
  select coalesce(jsonb_agg(p order by i), '[]'::jsonb) into pths from jsonb_array_elements(built->'paths') with ordinality as e(p, i)
   where coalesce(p->>'bucket', '') <> '' and coalesce(p->>'path', '') <> '';
  select p->>'path' into missing from jsonb_array_elements(pths) p
   where not exists (select 1 from storage.objects o where o.bucket_id = p->>'bucket' and o.name = p->>'path') limit 1;
  if missing is not null then
    raise exception 'A file in this appraisal is missing: %. Upload it again or take it out, then send again', regexp_replace(missing, '^.*/', '');
  end if;
  sealed := now();
  select coalesce(jsonb_agg(jsonb_build_object('bucket', p->>'bucket', 'path', p->>'path', 'size', o.metadata->'size', 'etag', o.metadata->'eTag') order by i), '[]'::jsonb) into files
    from jsonb_array_elements(pths) with ordinality as e(p, i)
    join storage.objects o on o.bucket_id = p->>'bucket' and o.name = p->>'path';
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, left_out, sent_by, sealed_at, files, seal_sha256)
    values (r.id, chain, r.property_id, ver, built->'content', pths, rec, built->'left_out', coalesce(auth.jwt()->>'email', 'agent'),
      sealed, files, public.appraisal_seal_of(ver, sealed, built->'content', files, rec, coalesce(auth.jwt()->>'email', 'agent')))
    returning id into sid;
  insert into public.appraisal_mail (snapshot_id, to_addr, subject, body, made_by)
    values (sid, ems, btrim(p_subject), p_body, coalesce(auth.jwt()->>'email', 'agent')) returning id into mid;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by)
    values (sid, chain, r.property_id, 'sent', coalesce(auth.jwt()->>'email', 'agent'), jsonb_build_object('version', ver, 'to', jsonb_array_length(rec)), now(), now(), coalesce(auth.jwt()->>'email', 'agent'));
  -- 092: the live shares ticked: this copy added to what they may open, and an email of their own. One that has stopped, run out, or
  -- belongs to a seller this version wasn't sent to is left as it was. Someone two owners share with gets one email.
  foreach sh_id in array schg loop
    select * into shr from public.named_shares where id = sh_id and kind = 'appraisal' and subject_id = chain and stopped_at is null and expires_at > now() for update;
    if shr.id is null or not public.appraisal_owner_ok(sid, shr.shared_by_email) then continue; end if;
    update public.named_shares set copies = copies || sid where id = shr.id;
    if exists (select 1 from public.appraisal_share_mail m where m.snapshot_id = sid and m.kind = 'updated' and m.to_email = shr.person_email) then continue; end if;
    insert into public.appraisal_share_mail (kind, snapshot_id, share_id, to_email, to_name, made_by)
      values ('updated', sid, shr.id, shr.person_email, shr.person_name, lower(coalesce(auth.jwt()->>'email', 'agent'))) returning id into smid;
    smids := smids || smid;
  end loop;
  -- 'sent' only here, and only for this statement: the setting is put back before anything else in the transaction runs
  perform set_config('app.appraisal_send', 'on', true);
  update public.appraisal_views set status = 'sent' where id = r.id;
  perform set_config('app.appraisal_send', '', true);
  return jsonb_build_object('snapshot_id', sid, 'chain_id', chain, 'version', ver, 'mail_id', mid, 'recipients', rec, 'left_out', built->'left_out',
    'sealed_at', sealed, 'seal_sha256', (select seal_sha256 from public.appraisal_snapshots where id = sid), 'share_mail_ids', to_jsonb(smids));   -- 092
end $$;

-- ═══════════════ 7. withdrawing ═══════════════
-- Tim only. Closes every version sent so far, for good. p_version: the newest version he was looking at. p_agreements: the unsigned
-- agreements he ticked to take back. Each goes back to a draft of Tim's: out of the sellers' view, its lawyer links closed, and the
-- withdrawn link off it. One anybody has signed is never touched: the whole withdrawal stops and says so.
create function public.agent_appraisal_withdraw(p_chain uuid, p_version integer, p_reason text, p_message text, p_private text default '', p_agreements uuid[] default '{}') returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; wid uuid; me text := coalesce(auth.jwt()->>'email', 'agent'); prob text; aid uuid; a public.agreements; pl record; hold jsonb := '[]'::jsonb; r record; ids uuid[] := '{}'; mid uuid; ags uuid[]; tell jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_chain is null then raise exception 'Only a sent appraisal can be withdrawn'; end if;
  perform public.share_hold(p_chain);
  select * into s from public.appraisal_snapshots where chain_id = p_chain order by version desc limit 1;
  if s.id is null then raise exception 'Only a sent appraisal can be withdrawn'; end if;
  if s.version is distinct from p_version then raise exception 'There''s a newer version of this appraisal. Look at that one first'; end if;
  if public.appraisal_withdrawn(s.id) then raise exception 'You have already withdrawn this appraisal'; end if;
  if coalesce(p_reason, '') not in ('market', 'property', 'sellers', 'business', 'other') then raise exception 'Choose what has changed'; end if;
  if btrim(coalesce(p_message, '')) = '' then raise exception 'Add what to tell them'; end if;
  if length(btrim(p_message)) > 1500 then raise exception 'Keep what you tell them under 1,500 characters'; end if;
  if length(coalesce(p_private, '')) > 2000 then raise exception 'Keep your private note under 2,000 characters'; end if;
  prob := public.appraisal_wording_problem(to_jsonb(p_message));
  if prob <> '' then raise exception 'What to tell them: %', prob; end if;
  -- the agreements ticked, held first, in one order
  ags := array(select distinct x from unnest(coalesce(p_agreements, '{}')) x where x is not null order by x);
  foreach aid in array ags loop
    select * into a from public.agreements where id = aid for update;
    if a.id is null or a.property_id is distinct from s.property_id then raise exception 'That agreement isn''t on this property'; end if;
    perform 1 from public.agreement_people where agreement_id = aid order by id for update;
    if a.status not in ('draft', 'sent', 'parked') or exists (select 1 from public.agreement_people where agreement_id = aid and signed_at is not null) then
      raise exception 'The agreement has been signed, so it stays as it is. Untick it, then withdraw the appraisal'; end if;
  end loop;
  -- Questions before we meet holds a copy of the price, method and campaign, from "I'd like to proceed" (vendor_appraisal_proceed) or put there
  -- by Tim with this appraisal's link: taken out of every one tied to this appraisal, and kept here for Tim
  for pl in select id, appraisal from public.prelistings where property_id = s.property_id and appraisal ?| array['price', 'method', 'marketing']
      and (appraisal->>'from_appraisal' = p_chain::text or appraisal->>'link' like 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || p_chain::text || '%'
        or (appraisal_id is not null and public.appraisal_chain_of(appraisal_id) = p_chain)) for update loop
    hold := hold || jsonb_build_object('prelisting_id', pl.id, 'appraisal', pl.appraisal);
    update public.prelistings set appraisal = (appraisal - 'price' - 'method' - 'marketing') || '{"withdrawn": true}'::jsonb where id = pl.id;
  end loop;
  -- everyone who could open any of it, worked out before it closes
  select coalesce(jsonb_object_agg(q.em, q.nm), '{}'::jsonb) into tell from (select distinct on (lower(x->>'email')) lower(x->>'email') as em, coalesce(x->>'name', '') as nm
      from public.appraisal_snapshots v, jsonb_array_elements(v.recipients) x
     where v.chain_id = p_chain and not public.appraisal_withdrawn(v.id) and public.appraisal_owner_ok(v.id, x->>'email') order by lower(x->>'email'), v.version desc) q;
  select coalesce(jsonb_object_agg(q.em, q.nm), '{}'::jsonb) || tell into tell from (select distinct on (n.person_email) n.person_email as em, n.person_name as nm from public.named_shares n
     where n.kind = 'appraisal' and n.subject_id = p_chain and exists (select 1 from unnest(n.copies) c where public.appraisal_share_of(c, n.person_email) = n.id) order by n.person_email, n.created_at desc) q;
  insert into public.appraisal_withdrawals (chain_id, property_id, snapshot_id, up_to_version, reason, message, private_note, agreements, held, withdrawn_by, withdrawn_at)
    values (p_chain, s.property_id, s.id, s.version, p_reason, btrim(p_message), btrim(coalesce(p_private, '')), ags, hold, me, clock_timestamp()) returning id into wid;
  foreach aid in array ags loop
    select * into a from public.agreements where id = aid;
    update public.agreements set status = 'draft', config = case when config->>'apprUrl' like 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || p_chain::text || '&v=%' then config - 'apprUrl' else config end where id = aid;
    -- one already a draft too: a seller who signed in before claim_my_agreements was corrected (section 8) may still be tied to it
    update public.agreement_people set user_id = null where agreement_id = aid and user_id is not null and signed_at is null;
    update public.lawyer_links set expires_at = now() where agreement_id = aid and expires_at > now();
    perform public.log_event(aid, me, 'taken_back', jsonb_build_object('was', a.status, 'why', 'The appraisal was withdrawn', 'withdrawal_id', wid));
  end loop;
  for r in select key as em, value as nm from jsonb_each_text(tell) order by key loop
    insert into public.appraisal_share_mail (kind, snapshot_id, withdrawal_id, to_email, to_name, made_by) values ('withdrawn', s.id, wid, r.em, left(r.nm, 200), me) returning id into mid;
    ids := ids || mid;
  end loop;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by)
    values (s.id, p_chain, s.property_id, 'withdrawn', me, jsonb_build_object('version', s.version, 'reason', p_reason, 'told', coalesce(array_length(ids, 1), 0), 'taken_back', coalesce(array_length(ags, 1), 0)), now(), now(), me);
  return jsonb_build_object('withdrawal_id', wid, 'mail_ids', to_jsonb(ids), 'taken_back', to_jsonb(ags));
end $$;
revoke all on function public.agent_appraisal_withdraw(uuid, integer, text, text, text, uuid[]) from public, anon;
grant execute on function public.agent_appraisal_withdraw(uuid, integer, text, text, text, uuid[]) to authenticated;

-- "I'd like to proceed" (037), the lines marked 092 added
create or replace function public.vendor_appraisal_proceed(p_snapshot uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); pl public.prelistings; nm text; ev bigint; rng jsonb;
  plan_name text; addr text;
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found or s.id is distinct from public.appraisal_vendor_newest(s.chain_id) then raise exception 'Not found'; end if;
  perform public.share_hold(s.chain_id);   -- 092: one at a time with a withdrawal, then look again: it may have closed while this waited
  if s.id is distinct from public.appraisal_vendor_newest(s.chain_id) then raise exception 'Not found'; end if;   -- 092
  select pl2.* into pl from public.prelistings pl2 join public.properties p on p.id = pl2.property_id
   where pl2.property_id = s.property_id and pl2.status <> 'closed' and pl2.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
     and lower(pl2.contact_email) = em order by pl2.created_at desc limit 1;
  if pl.id is null then
    select nullif(btrim(pp.legal_name), '') into nm from public.property_people pp where pp.property_id = s.property_id and pp.role in ('owner', 'contact') and lower(pp.email) = em order by pp.position limit 1;
    rng := (select q from jsonb_array_elements(coalesce(s.content->'fields'->'ranges', '[]'::jsonb)) q limit 1);
    select x->>'name' into plan_name from jsonb_array_elements(coalesce(s.content->'sections', '[]'::jsonb)) sec, jsonb_array_elements(coalesce(sec->'items', '[]'::jsonb)) x
     where sec->>'type' = 'plans' and (x->>'rec')::boolean is true limit 1;
    select address into addr from public.properties where id = s.property_id;
    insert into public.prelistings (address, contact_name, contact_email, property_id, appraisal_id, status, proceeded_at, appraisal)
      values (coalesce(nullif(addr, ''), s.content->>'address', ''), nm, em, s.property_id, s.appraisal_id, 'appraisal', now(),
        jsonb_strip_nulls(jsonb_build_object('price', case when rng is not null and jsonb_typeof(rng->'low') = 'number' and jsonb_typeof(rng->'high') = 'number'
            then '$' || to_char((rng->>'low')::numeric, 'FM999,999,999') || ' to $' || to_char((rng->>'high')::numeric, 'FM999,999,999') end,
          'method', s.content->'fields'->'method'->>'name', 'marketing', plan_name, 'from_appraisal', s.chain_id)))
      returning * into pl;
  elsif pl.appraisal_id is null then
    update public.prelistings set appraisal_id = s.appraisal_id where id = pl.id;
  end if;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'proceeded', em, jsonb_build_object('prelisting_id', pl.id))
    on conflict (chain_id, actor) where kind = 'proceeded' do nothing returning id into ev;
  return jsonb_build_object('prelisting_id', pl.id, 'event_id', ev);
end $$;

-- ═══════════════ 8. an agreement taken back is closed to the sellers ═══════════════
-- Being a party (is_party) is agreement_people.user_id and nothing else, and every rule on the agreement and what hangs off it asks
-- is_party. Taking one back clears it; these make sure nothing puts it back, or signs or re-opens the agreement, on the way through.
-- claim_my_agreements: live's body (md5 of prosrc fac87d7a188eeae732dac60f381c5026, read 24 December 2026; it was in no migration), which
-- also claimed Tim's drafts. Now only an agreement that has gone out is claimed; a draft is claimed once it is sent (again). It holds the
-- agreements first (as a withdrawal does), so one being taken back at that moment is seen as the draft it has become. Written with the
-- attributes every function of its kind here has (security definer, search_path public, volatile); its grants stay as they are.
create or replace function public.claim_my_agreements() returns setof uuid
language plpgsql security definer set search_path to 'public' as $function$
declare em text := lower(coalesce(auth.jwt()->>'email',''));
begin
  if auth.uid() is null or em = '' then return; end if;
  perform 1 from public.agreements a where a.status <> 'draft'   -- 092
     and exists (select 1 from public.agreement_people p where p.agreement_id = a.id and lower(p.email) = em and p.user_id is null) order by a.id for key share;
  update public.agreement_people set user_id = auth.uid()
   where lower(email) = em and user_id is null
     and exists (select 1 from public.agreements a where a.id = agreement_id and a.status <> 'draft');   -- 092
  return query select distinct p.agreement_id from public.agreement_people p
    join public.agreements a on a.id = p.agreement_id
   where p.user_id = auth.uid() and a.status <> 'draft';
end $function$;
-- require_open (live's), first in everything a seller changes on an agreement (answers, people, legal advice, sending it to their lawyer,
-- signing): it now holds the agreement and looks again, so none of them can land on, or re-open, one being taken back. It was "stable",
-- which can't hold a row; its callers all write.
create or replace function public.require_open(a uuid) returns void
language plpgsql volatile security definer set search_path to 'public' as $function$
begin
  if not public.is_party(a) then raise exception 'Not your agreement'; end if;
  perform 1 from public.agreements where id = a for no key update;   -- 092
  if not exists (select 1 from public.agreements where id = a and status in ('sent','parked')) then
    raise exception 'This agreement can no longer be changed';
  end if;
end $function$;
-- vendor_sign (006), the lines marked 092 changed or added; every check it makes is as it was
create or replace function public.vendor_sign(a uuid, p_image_path text, p_snapshot jsonb, p_user_agent text)
 returns jsonb language plpgsql security definer set search_path to 'public', 'extensions' as $function$
declare me public.agreement_people; ag public.agreements; remaining int; dl timestamptz; k text;
begin
  perform public.require_open(a);
  select * into ag from public.agreements where id = a for no key update;   -- 092: held, so nobody takes it back while it is being signed
  if ag.id is null or ag.status not in ('sent', 'parked') then raise exception 'This agreement can no longer be changed'; end if;   -- 092: looked at again after any wait
  if coalesce(ag.legal->>'choice','') not in ('have','waive') then raise exception 'Legal advice question not answered'; end if;
  if jsonb_typeof(ag.answers->'guide') is distinct from 'array' or jsonb_typeof(ag.answers->'acks') is distinct from 'array' then
    raise exception 'Please go through each part of the agreement before signing';
  end if;
  for k in select generate_series(0, 7)::text loop
    if not (ag.answers->'guide') ? k then raise exception 'Please go through each part of the agreement before signing'; end if;
  end loop;
  for k in select generate_series(0, 10)::text loop
    if not (ag.answers->'acks') ? k then raise exception 'Please tick each item on the Before you sign page first'; end if;
  end loop;
  select * into me from public.agreement_people where agreement_id = a and user_id = auth.uid() limit 1;
  if me.id is null then raise exception 'Signer not found'; end if;
  if me.signed_at is not null then raise exception 'Already signed'; end if;
  insert into public.signatures (agreement_id, person_id, signer_role, signer_name, image_path, snapshot, snapshot_sha256, user_agent)
  values (a, me.id, 'client', me.legal_name, p_image_path, p_snapshot, encode(digest(p_snapshot::text, 'sha256'),'hex'), p_user_agent);
  update public.agreement_people set signed_at = now() where id = me.id;
  perform public.log_event(a, coalesce(auth.jwt()->>'email','vendor'), 'signed', jsonb_build_object('name', me.legal_name));
  select count(*) into remaining from public.agreement_people where agreement_id = a and signed_at is null and legal_name <> '';
  if remaining = 0 then
    dl := public.cooling_off_deadline(now(), coalesce((ag.config->>'approach') = 'unsolicited', false));
    update public.agreements set status = 'signed', signed_at = now(), cooling_off_until = dl where id = a;
    perform public.log_event(a, 'system', 'all_signed', jsonb_build_object('cooling_off_until', dl));
  end if;
  return jsonb_build_object('remaining', remaining, 'cooling_off_until', dl);
end $function$;
-- agent_sign_in_person (007), on Tim's device, likewise
create or replace function public.agent_sign_in_person(a uuid, pid uuid, p_image_path text, p_snapshot jsonb, p_user_agent text)
 returns jsonb language plpgsql security definer set search_path to 'public', 'extensions' as $function$
declare pr public.agreement_people; ag public.agreements; remaining int; dl timestamptz; k text;
  seen text;   -- 092
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  select status into seen from public.agreements where id = a;   -- 092
  select * into ag from public.agreements where id = a for no key update;   -- 092: held, so it isn't taken back while it is being signed
  if ag.status = 'draft' and seen is distinct from 'draft' then raise exception 'This agreement was taken back just now, so it wasn''t signed. Open it again to see it'; end if;   -- 092
  if ag.id is null or ag.status not in ('draft','sent') then raise exception 'This agreement can no longer be signed'; end if;
  if coalesce(ag.legal->>'choice','') not in ('have','waive') then raise exception 'Legal advice question not answered'; end if;
  if jsonb_typeof(ag.answers->'guide') is distinct from 'array' or jsonb_typeof(ag.answers->'acks') is distinct from 'array' then
    raise exception 'Tick each section of the plain-English guide once you''ve been through it together';
  end if;
  for k in select generate_series(0, 7)::text loop
    if not (ag.answers->'guide') ? k then raise exception 'Tick each section of the plain-English guide once you''ve been through it together'; end if;
  end loop;
  for k in select generate_series(0, 10)::text loop
    if not (ag.answers->'acks') ? k then raise exception 'Tick each item under "Before signing" first'; end if;
  end loop;
  select * into pr from public.agreement_people where id = pid and agreement_id = a;
  if pr.id is null or coalesce(pr.legal_name,'') = '' then raise exception 'Signer not found'; end if;
  if pr.signed_at is not null then raise exception 'Already signed'; end if;
  if p_image_path not like 'agreements/' || a::text || '/signatures/%' then raise exception 'Bad signature path'; end if;
  update public.agreements set status = 'sent', sent_at = coalesce(sent_at, now()) where id = a and status = 'draft';
  insert into public.signatures (agreement_id, person_id, signer_role, signer_name, image_path, snapshot, snapshot_sha256, user_agent)
  values (a, pr.id, 'client', pr.legal_name, p_image_path, p_snapshot || jsonb_build_object('signing_method', 'In person, on the licensee''s device', 'witnessed_by', 'Timothy McGuire'), encode(digest((p_snapshot || jsonb_build_object('signing_method', 'In person, on the licensee''s device', 'witnessed_by', 'Timothy McGuire'))::text, 'sha256'),'hex'), p_user_agent);
  update public.agreement_people set signed_at = now() where id = pr.id;
  perform public.log_event(a, coalesce(auth.jwt()->>'email','agent'), 'signed', jsonb_build_object('name', pr.legal_name, 'method', 'in person on licensee device'));
  select count(*) into remaining from public.agreement_people where agreement_id = a and signed_at is null and legal_name <> '';
  if remaining = 0 then
    dl := public.cooling_off_deadline(now(), coalesce((ag.config->>'approach') = 'unsolicited', false));
    update public.agreements set status = 'signed', signed_at = now(), cooling_off_until = dl where id = a;
    perform public.log_event(a, 'system', 'all_signed', jsonb_build_object('cooling_off_until', dl));
  end if;
  return jsonb_build_object('remaining', remaining, 'cooling_off_until', dl);
end $function$;

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (names)
     and p.proname not in ('guard_named_share', 'guard_share_mail', 'appraisal_owner_ok', 'appraisal_withdrawn', 'appraisal_signed_ok', 'appraisal_share_of', 'appraisal_reader_ok', 'share_until', 'share_hold', 'named_share_file', 'named_share_make', 'named_share_opens', 'agent_appraisal_shares_open',
       'vendor_appraisal_share', 'agent_appraisal_share', 'vendor_appraisal_shares', 'appraisal_share_stop', 'vendor_appraisal_change_ask', 'agent_named_shares_file', 'share_mail_mine', 'share_mail_take', 'share_mail_done', 'agent_share_mail_unstick', 'agent_appraisal_withdraw');
  if x is distinct from others then bad := bad || 'another function changed; '; end if;
  select string_agg(p.proname || coalesce(p.proacl::text, '') || p.proowner || p.prosecdef || p.prorettype::text || case when p.proname = 'require_open' then '' else p.provolatile::text end || coalesce(p.proconfig::text, ''), ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (names);
  if x is distinct from acl then bad := bad || 'a replaced function''s grants or kind changed; '; end if;
  select md5(string_agg(tgrelid::regclass::text || tgname || tgenabled::text || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into x from pg_trigger where not tgisinternal and tgrelid not in ('public.named_shares'::regclass, 'public.appraisal_withdrawals'::regclass, 'public.appraisal_share_mail'::regclass);
  if x is distinct from trg then bad := bad || 'an existing trigger changed; '; end if;
  for r in select p.proname, p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('guard_named_share', 'guard_share_mail', 'appraisal_owner_ok', 'appraisal_withdrawn', 'appraisal_vendor_ok', 'appraisal_signed_ok',
      'appraisal_share_of', 'appraisal_reader_ok', 'share_until', 'share_hold', 'named_share_file', 'named_share_make', 'named_share_opens', 'share_mail_take', 'share_mail_done') loop
    if has_function_privilege('anon', r.oid, 'execute') or has_function_privilege('authenticated', r.oid, 'execute') then bad := bad || r.proname || ' can be called from outside; '; end if;
  end loop;
  for r in select p.proname, p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_appraisal_share', 'agent_appraisal_share', 'vendor_appraisal_shares', 'appraisal_share_stop', 'vendor_appraisal_change_ask',
      'agent_named_shares_file', 'agent_appraisal_shares_open', 'share_mail_mine', 'agent_share_mail_unstick', 'agent_appraisal_withdraw') loop
    if has_function_privilege('anon', r.oid, 'execute') or not has_function_privilege('authenticated', r.oid, 'execute') then bad := bad || r.proname || ' grants; '; end if;
  end loop;
  select count(*) into n from pg_class c where c.oid in ('public.named_shares'::regclass, 'public.appraisal_withdrawals'::regclass, 'public.appraisal_share_mail'::regclass) and c.relrowsecurity
    and not has_table_privilege('anon', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert') and not has_table_privilege('authenticated', c.oid, 'update') and not has_table_privilege('authenticated', c.oid, 'delete');
  if n <> 3 then bad := bad || 'the new tables'' protection; '; end if;
  out := out || 'migration applied: only what it names changed, new internals callable by nobody, 3 tables protected; ';

  -- signs in as a person (rb-<name>@example.com, each with a fixed made-up user id)
  create function pg_temp.rb_as(who text) returns void language sql as $p$
    select set_config('request.jwt.claims', case when who = '' then '' else jsonb_build_object('sub', md5('rb092' || who)::uuid, 'email', 'rb-' || who || '@example.com', 'role', 'authenticated')::text end, true) $p$;
  -- asks everything as one person, as the authenticated role, then undoes whatever it did and answers in one line
  create function pg_temp.rb_probe(who text, p_chain uuid, p_snap uuid, p_ver int, p_path text, p_share uuid) returns text language plpgsql as $p$
  declare o text := ''; j jsonb; n int; q record; pr text; m int;
  begin
    perform pg_temp.rb_as(who); execute 'set local role authenticated';
    begin
      j := public.vendor_appraisals_mine();
      select case when y->>'withdrawn' = 'true' then 'withdrawn' when y ? 'shared_by' then 'shared' else 'own' end into o from jsonb_array_elements(j) y where y->>'chain_id' = p_chain::text;
      o := 'list=' || coalesce(o, 'none');
      for q in select * from (values ('read', 'select public.vendor_appraisal_read($1)'), ('readv', 'select public.vendor_appraisal_read($1, $3)'), ('readid', 'select public.vendor_appraisal_read($2)')) v(k, s) loop
        begin
          execute q.s into j using p_chain, p_snap, p_ver;
          o := o || ' ' || q.k || '=' || case when j->>'withdrawn' = 'true' then 'notice' else j->>'role' end;
          if j->>'withdrawn' = 'true' and (j ? 'content' or j ? 'plan' or j::text like '%5200%' or j::text like '%RB words%' or j::text like '%rbprivate%') then o := o || '(LEAK)'; end if;
          if j->>'role' in ('shared', 'signed') and (j->>'plan' is not null or j->>'prelisting_id' is not null) then o := o || '(LEAK)'; end if;
          if j->>'role' is not null and j->'content'->>'address' is null then o := o || '(EMPTY)'; end if;
        exception when others then o := o || ' ' || q.k || '=' || case when sqlerrm = 'Not found' then '-' else sqlerrm end; end;
      end loop;
      o := o || ' file=' || case when public.appraisal_vendor_can_read(p_snap, 'property-files', p_path) then 'y' else 'n' end;
      begin perform public.vendor_appraisal_doc_open(p_snap, 'rea_agency'); o := o || ' doc=y'; exception when others then o := o || ' doc=' || case when sqlerrm = 'Not found' then '-' else sqlerrm end; end;
      o := o || ' docs=' || case when public.vendor_doc_opens_mine(p_snap) then 'y' else 'n' end;
      -- figures copied into Questions before we meet, read straight from the table (before anything below makes one)
      select count(*) into n from public.prelistings l where l.appraisal->>'from_appraisal' = p_chain::text and (l.appraisal ? 'price' or l.appraisal ? 'method' or l.appraisal ? 'marketing');
      pr := case when n > 0 then 'y' else 'n' end;
      -- acting: "y" when it got past the door (even to be told something else), "-" when it was turned away
      for q in select * from (values ('pri', 'select public.vendor_priorities_read($1)::text'), ('pris', 'select public.vendor_priorities_save($1, ''rb_none'', ''{"text":"RB"}'')::text'), ('prif', 'select public.vendor_priorities_finish($1)::text'),
          ('proceed', 'select public.vendor_appraisal_proceed($1)::text'), ('plan', 'select public.vendor_appraisal_plan_save($1, ''{"sel":{"rb_item":1},"total":100}'')::text'), ('ask', 'select public.vendor_appraisal_ask_update($1)::text'),
          ('change', 'select public.vendor_appraisal_change_ask($1, ''RB change'')::text'), ('share', 'select public.vendor_appraisal_share($1, ''Rob Rbnew'', ''rb-new@example.com'', ''Family'')::text'),
          ('shares', 'select public.vendor_appraisal_shares($1)::text'), ('stop', 'select public.appraisal_share_stop($2)::text')) v(k, s) loop
        begin execute q.s using p_snap, p_share; o := o || ' ' || q.k || '=y';
        exception when others then o := o || ' ' || q.k || '=' || case when sqlerrm = 'Not found' then '-' when sqlerrm = 'This appraisal is still current' then 'current' when sqlerrm = 'That question isn''t on this appraisal' or sqlerrm like 'Tim has your earlier messages%' then 'y' else sqlerrm end; end;
      end loop;
      o := o || ' price=' || pr;
      select (select count(*) from public.appraisal_snapshots) + (select count(*) from public.appraisal_events) + (select count(*) from public.appraisal_mail) + (select count(*) from public.appraisal_vendor_plans) + (select count(*) from public.appraisal_doc_opens)
        + (select count(*) from public.appraisal_doc_mail) + (select count(*) from public.appraisal_priorities) + (select count(*) from public.appraisal_versions) + (select count(*) from public.named_shares) + (select count(*) from public.appraisal_withdrawals)
        + (select count(*) from public.appraisal_share_mail) + (select count(*) from storage.objects so where so.bucket_id in ('appraisal-media', 'appraisal-video', 'property-files', 'header-library')) into m;
      n := 0;
      for q in select * from (values ('select public.agent_appraisal_withdraw($1, 1, ''market'', ''RB'')::text'), ('select public.agent_appraisal_share($2, ''rb-ann@example.com'', ''Rob Rbnew'', ''rb-new@example.com'', ''Family'')::text'),
          ('select public.agent_appraisal_seal_check($2)::text'), ('select public.agent_named_shares_file()::text'), ('select public.agent_appraisal_shares_open($1)::text'), ('select public.agent_share_mail_unstick($1)::text'), ('select public.agent_appraisal_new_version($1)::text')) v(s) loop
        begin execute q.s using p_chain, p_snap; n := n + 1; exception when others then if sqlerrm <> 'Agent only' then n := n + 1; end if; end;
      end loop;
      o := o || ' tables=' || m || ' agent=' || n;
      raise exception using errcode = 'RB092', message = o;
    exception when sqlstate 'RB092' then o := sqlerrm; end;
    execute 'reset role'; perform pg_temp.rb_as('');
    return o;
  end $p$;

  -- ── the fixtures: three owners, a sent appraisal with a photo and the key documents ──
  insert into public.agents (email, name) values ('rb-gus@example.com', 'RB Agent');
  insert into public.properties (address) values ('RB 22 Sharing Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Ann Rbshare', 'Ann', 'rb-ann@example.com', 'owner', 'agreement'),
    (pid, 2, 'Bob Rbshare', 'Bob', 'rb-bob@example.com', 'owner', 'agreement'), (pid, 3, 'Fay Rbshare', 'Fay', 'rb-fay@example.com', 'owner', 'agreement');
  for r in select id, legal_name, email from public.property_people where property_id = pid loop
    if not exists (select 1 from public.person_links l where l.source = 'property_people' and l.source_id = r.id) then perform public.person_link('property_people', r.id, pid, r.legal_name, null, r.email, null, false, 'owner', true); end if;
  end loop;
  ph := 'properties/' || pid || '/photos/rb-front.jpg';
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', ph, '{"size":1000,"mimetype":"image/jpeg","eTag":"\"rb\""}');
  insert into public.property_documents (property_id, kind, name, path, bucket, mime_type, room, source) values (pid, 'Photo', 'rb-front.jpg', ph, 'property-files', 'image/jpeg', 'Front', 'uploaded') returning id into doc;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB v1', 'RB 22 Sharing Street, Rbvale', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}],"method":{"name":"Deadline sale"}}',
      jsonb_build_array('{"type":"para","text":"RB words."}'::jsonb, jsonb_build_object('type', 'home', 'photos', jsonb_build_array(doc::text)))) returning id into v1;
  perform pg_temp.rb_as('gus');
  j := public.agent_appraisal_send(v1, array['rb-ann@example.com', 'rb-bob@example.com', 'rb-fay@example.com'], 'Your appraisal: RB', mail, '{"whatChanged":"RB never on a first version"}');
  s1 := (j->>'snapshot_id')::uuid; chain := (j->>'chain_id')::uuid; seal1 := j->>'seal_sha256';
  if j->'share_mail_ids' <> '[]' or (select content ? 'whats_changed' from public.appraisal_snapshots where id = s1) then bad := bad || 'a first version has no "what''s changed" and no shares; '; end if;
  if not exists (select 1 from public.appraisal_snapshots where id = s1 and paths @> jsonb_build_array(jsonb_build_object('path', ph))) then bad := bad || 'the fixture''s photo isn''t in the copy; '; end if;

  -- ── sharing ──
  select count(*) into c0 from public.crm_contacts;
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated';
  e := public.vendor_appraisal_share(s1, '  Sam   Rbtaylor ', 'RB-Sam@Example.com', 'Lawyer', 'Rb Law', 'Tell me what you think.');
  execute 'reset role'; sh_sam := (e->>'share_id')::uuid;
  select * into r from public.named_shares where id = sh_sam;
  if r.person_name <> 'Sam Rbtaylor' or r.person_email <> 'rb-sam@example.com' or r.copies <> array[s1] or r.shared_by_email <> 'rb-ann@example.com' or r.shared_by_name <> 'Ann' or r.subject_id <> chain
     or r.expires_at <> ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland' or (e->>'until')::date <> (now() at time zone 'Pacific/Auckland')::date + 30 then bad := bad || 'the share as kept; '; end if;
  if (select count(*) from public.appraisal_share_mail where share_id = sh_sam and status = 'queued' and ((kind = 'share' and to_email = 'rb-sam@example.com') or (kind = 'share_note' and to_email = 'rb-ann@example.com'))) <> 2 then bad := bad || 'the share''s two emails; '; end if;
  if not exists (select 1 from public.appraisal_events where id = (e->>'event_id')::bigint and kind = 'shared' and actor = 'rb-ann@example.com' and notified_at is null and seen_at is null and detail->>'name' = 'Sam Rbtaylor') then bad := bad || 'Tim''s line for the share; '; end if;
  -- People: once, as the seller's lawyer, never marketed to
  select count(*) into c1 from public.crm_contacts;
  select count(*) into n from public.person_links l join public.crm_contacts c on c.id = l.contact_id join public.crm_property_links p on p.contact_id = c.id and p.property_id = pid and p.role = 'solicitor'
     join public.crm_relationships q on q.to_contact_id = c.id and q.relationship = 'lawyer' join public.person_links sl on sl.contact_id = q.from_contact_id and sl.source = 'property_people'
     where l.source = 'named_share' and l.source_id = sh_sam and c.marketing_consent = 'unknown' and c.organisation_name = 'Rb Law' and c.relationship <> 'lead';
  if c1 <> c0 + 1 or n <> 1 or r.filed_at is null then bad := bad || 'Sam in People once, as Ann''s lawyer (' || (c1 - c0) || ', ' || n || '); '; end if;
  -- refusals, each in plain words
  for r in select * from (values ('Sam Rbtaylor', 'rb-sam@example.com', 'Lawyer', 'can already open this'), ('Bob', 'rb-bob@example.com', 'Family', 'belongs to an owner'), ('Tim', 'rb-gus@example.com', 'Family', 'Tim''s own email'), ('Me', 'rb-ann@example.com', 'Family', 'belongs to an owner'),
      ('X', 'rb-x@example.com', 'Family', 'full name'), ('Xi and Yo Rb', 'rb-x@example.com', 'Family', 'One person at a time'), ('Xi www.rb.co', 'rb-x@example.com', 'Family', 'just their name'), ('Xi Rb', 'rb-x@example', 'Family', 'Check their email'),
      ('Xi Rb', 'rb-x@example.com, rb-y@example.com', 'Family', 'Check their email'), ('Xi Rb', 'rb-x@example.com', 'Real estate agent', 'Choose who they are')) v(nm, em, a, want) loop
    begin perform public.vendor_appraisal_share(s1, r.nm, r.em, r.a); bad := bad || 'shared with ' || r.nm || '; '; exception when others then if position(r.want in sqlerrm) = 0 then bad := bad || r.nm || ' refused as: ' || sqlerrm || '; '; end if; end;
  end loop;
  begin perform public.vendor_appraisal_share(s1, 'Xi Rb', 'rb-x@example.com', 'Family', '', 'See https://rb.example'); bad := bad || 'a link in a note; '; exception when others then if sqlerrm !~ 'web links' then bad := bad || sqlerrm || '; '; end if; end;
  perform pg_temp.rb_as('gus'); sh_una := (public.agent_appraisal_share(s1, 'rb-ann@example.com', 'Una Rbstopped', 'rb-una@example.com', 'Accountant')->>'share_id')::uuid;
  if exists (select 1 from public.appraisal_events where kind = 'shared' and detail->>'share_id' = sh_una::text and seen_at is null) then bad := bad || 'Tim''s own share waits on his list; '; end if;
  begin perform public.agent_appraisal_share(s1, 'rb-zed@example.com', 'Xi Rb', 'rb-x@example.com', 'Family'); bad := bad || 'Tim shared for a stranger; '; exception when others then null; end;
  perform pg_temp.rb_as('fay'); sh_pat := (public.vendor_appraisal_share(s1, 'Pat Rbformer', 'rb-pat@example.com', 'Family')->>'share_id')::uuid;
  -- one that ran out yesterday (time can't be waited for, and a share never changes)
  insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, shared_by_name, made_by, created_at, expires_at)
    values ('appraisal', chain, array[s1], pid, 'Eve Rbended', 'rb-eve@example.com', 'Trustee', 'rb-ann@example.com', 'Ann', 'rb-ann@example.com', now() - interval '31 days', now() - interval '1 second') returning id into sh_eve;
  out := out || 'shared, filed in People once, the refusals said plainly; ';

  -- ── every cell, before anything is withdrawn ──
  x := pg_temp.rb_probe('ann', chain, s1, 1, ph, sh_sam); if x <> a_s then bad := bad || 'SELLER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('bob', chain, s1, 1, ph, sh_sam); if x <> a_s then bad := bad || 'CO-OWNER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('sam', chain, s1, 1, ph, sh_sam); if x <> a_sh then bad := bad || 'SHARED: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('una', chain, s1, 1, ph, sh_sam); if x <> a_sh then bad := bad || 'SHARED BY TIM: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('pat', chain, s1, 1, ph, sh_sam); if x <> a_sh then bad := bad || 'SHARED BY FAY: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('eve', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'RUN OUT: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('zed', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'STRANGER: ' || x || '; '; end if; k := k + 1;
  -- nobody signed in
  begin perform public.vendor_appraisal_read(chain); bad := bad || 'read with nobody signed in; '; exception when others then null; end;

  -- the visit: logged once an hour, with who they are; a document opened by a shared person is named in Tim's email
  perform pg_temp.rb_as('sam');
  j := public.vendor_appraisal_read(chain); e := public.vendor_appraisal_read(chain);
  select detail into x from public.appraisal_events where id = (j->>'event_id')::bigint;
  if e->>'event_id' is not null or x::jsonb->>'name' <> 'Sam Rbtaylor' or x::jsonb->>'share_id' <> sh_sam::text or j->'shared'->>'by' <> 'Ann' or (j->'shared'->>'until')::date <> (now() at time zone 'Pacific/Auckland')::date + 30 then bad := bad || 'Sam''s visit: ' || coalesce(x, 'none') || '; '; end if;
  if not public.appraisal_event_mine((j->>'event_id')::bigint) then bad := bad || 'Sam can''t tell Tim of his own visit; '; end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor, at) values (s1, chain, pid, 'rea_agency', 'RB guide', 'rb-sam@example.com', now() - interval '20 minutes');
  if public.appraisal_doc_opens_claim(s1, 'rb-sam@example.com')->>'who' is distinct from 'Sam Rbtaylor' then bad := bad || 'the document email''s name; '; end if;

  -- a change asked for: kept, to Tim and to Ann; capped at three a day
  e := public.vendor_appraisal_change_ask(s1, 'RB please check the floor area.');
  if not exists (select 1 from public.appraisal_events where id = (e->>'event_id')::bigint and kind = 'change_asked' and detail->>'text' = 'RB please check the floor area.' and seen_at is null)
     or not exists (select 1 from public.appraisal_share_mail where id = (e->'mail_ids'->>0)::uuid and kind = 'change' and to_email = 'rb-ann@example.com' and body = 'RB please check the floor area.') then bad := bad || 'the change asked for; '; end if;
  if public.vendor_appraisal_read(chain)->'shared'->'asked'->0->>'text' <> 'RB please check the floor area.' then bad := bad || 'Sam sees what he asked; '; end if;
  perform public.vendor_appraisal_change_ask(s1, 'RB two'); perform public.vendor_appraisal_change_ask(s1, 'RB three');
  begin perform public.vendor_appraisal_change_ask(s1, 'RB four'); bad := bad || 'a fourth change in a day; '; exception when others then null; end;

  -- the emails: only the person who made one may set it going, once; Tim any; stopped before it goes: not sent
  select id into m1 from public.appraisal_share_mail where share_id = sh_sam and kind = 'share'; select id into m2 from public.appraisal_share_mail where share_id = sh_una and kind = 'share';
  perform pg_temp.rb_as('zed'); if public.share_mail_mine(m1) then bad := bad || 'a stranger set an email going; '; end if;
  perform pg_temp.rb_as('sam'); if public.share_mail_mine(m1) then bad := bad || 'Sam set Ann''s email going; '; end if;
  perform pg_temp.rb_as('ann'); if not public.share_mail_mine(m1) or public.share_mail_mine(m2) then bad := bad || 'Ann''s own emails; '; end if;
  j := public.share_mail_take(m1);
  if j->>'to' <> 'rb-sam@example.com' or j->>'by' <> 'Ann' or j->>'note' <> 'Tell me what you think.' or (j->>'by_tim')::boolean or j::text ~ '(520,?000|RB words)' or public.share_mail_take(m1) is not null then bad := bad || 'the email taken once: ' || j::text || '; '; end if;
  if not public.share_mail_done(m1, true) or public.share_mail_done(m1, true) or public.share_mail_take(m1) is not null then bad := bad || 'the email sent once; '; end if;

  -- ── stopping: any owner it was sent to; at once; the person and nobody else ──
  perform pg_temp.rb_as('bob');
  j := public.vendor_appraisal_shares(s1);
  if jsonb_array_length(j->'people') <> 4 or j::text like '%example.com%' or not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'name' = 'Sam Rbtaylor' and p->>'by' = 'Ann' and p->>'state' = 'live' and p->>'opened_at' is not null)
     or not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'name' = 'Eve Rbended' and p->>'state' = 'ended') then bad := bad || 'Bob''s list of who can see it: ' || j::text || '; '; end if;
  perform public.appraisal_share_stop(sh_una);
  if public.appraisal_share_stop(sh_una)->>'already' <> 'true' then bad := bad || 'stopped twice; '; end if;
  x := pg_temp.rb_probe('una', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'STOPPED: ' || x || '; '; end if; k := k + 1;
  if public.share_mail_take(m2)->>'skip' is null then bad := bad || 'an email to someone stopped would have gone; '; end if;
  perform pg_temp.rb_as('ann'); if not exists (select 1 from jsonb_array_elements(public.vendor_appraisal_shares(s1)->'people') p where p->>'name' = 'Una Rbstopped' and p->>'state' = 'stopped' and p->>'stopped_by' = 'Bob') then bad := bad || 'who stopped it; '; end if;
  begin update public.named_shares set stopped_at = null, stopped_by = null where id = sh_una; bad := bad || 'a stopped share was opened again; '; exception when others then null; end;
  begin update public.named_shares set expires_at = now() + interval '1 year' where id = sh_eve; bad := bad || 'a share was made longer; '; exception when others then null; end;
  begin delete from public.named_shares where id = sh_eve; bad := bad || 'a share was deleted; '; exception when others then null; end;
  -- an owner set aside: they lose it, and so does the person they shared with
  update public.property_people set role = 'former' where property_id = pid and email = 'rb-fay@example.com';
  x := pg_temp.rb_probe('fay', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'FORMER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('pat', chain, s1, 1, ph, sh_sam); if x <> a_no then bad := bad || 'SHARED BY A FORMER OWNER: ' || x || '; '; end if; k := k + 1;
  -- five a day for a seller
  perform pg_temp.rb_as('bob');
  begin
    for n in 1 .. 6 loop perform public.vendor_appraisal_share(s1, 'Cap Rbcap', 'rb-cap' || n || '@example.com', 'Family'); end loop; bad := bad || 'no cap on sharing; ';
  exception when others then if sqlerrm !~ '(5 people in a day|6 people)' then bad := bad || 'the cap: ' || sqlerrm || '; '; end if; end;
  out := out || 'stopped, run out and former owners all closed; ';

  -- ── an updated version: Sam ticked, so he gets it; what's changed sealed as its own key; nobody else's days or copies change ──
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) select property_id, 'RB v2', address, 'draft', setup, fields, sections from public.appraisal_views where id = v1 returning id into v2;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (v2, v1, chain, 'rb-gus@example.com');
  perform pg_temp.rb_as('fay'); perform pg_temp.rb_as('ann'); sh_pat := (public.vendor_appraisal_share(s1, 'Kim Rbkept', 'rb-kim@example.com', 'Family')->>'share_id')::uuid;
  perform pg_temp.rb_as('gus');
  begin perform public.agent_appraisal_send(v2, array['rb-ann@example.com'], 'RB', mail, '{"whatChanged":"See www.rb.example"}'); bad := bad || 'a link in what''s changed; '; exception when others then if sqlerrm !~ 'What''s changed' then bad := bad || sqlerrm || '; '; end if; end;
  begin perform public.agent_appraisal_send(v2, array['rb-ann@example.com'], 'RB', mail, '{"whatChanged":"My commission is lower"}'); bad := bad || 'a fee in what''s changed; '; exception when others then if sqlerrm !~ 'What''s changed' then bad := bad || sqlerrm || '; '; end if; end;
  j := public.agent_appraisal_send(v2, array['rb-ann@example.com', 'rb-bob@example.com'], 'Updated: RB', mail, jsonb_build_object('whatChanged', 'The floor area is corrected.', 'shares', jsonb_build_array(sh_sam, sh_una, sh_eve, gen_random_uuid())));
  s2 := (j->>'snapshot_id')::uuid;
  if (select content->>'whats_changed' from public.appraisal_snapshots where id = s2) <> 'The floor area is corrected.' or not (public.agent_appraisal_seal_check(s2)->>'ok')::boolean or not (public.agent_appraisal_seal_check(s1)->>'ok')::boolean
     or (select seal_sha256 from public.appraisal_snapshots where id = s1) <> seal1 then bad := bad || 'the two seals; '; end if;
  if jsonb_array_length(j->'share_mail_ids') <> 1 or (select copies from public.named_shares where id = sh_sam) <> array[s1, s2] or (select copies from public.named_shares where id = sh_pat) <> array[s1]
     or (select expires_at from public.named_shares where id = sh_sam) <> ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland' then bad := bad || 'who got version 2; '; end if;
  perform pg_temp.rb_as('sam'); j := public.vendor_appraisal_read(chain);
  if (j->>'version')::int <> 2 or j->'earlier'->0->>'version' <> '1' or (j->'newest'->>'version')::int <> 2 then bad := bad || 'Sam''s version 2; '; end if;
  perform pg_temp.rb_as('kim'); j := public.vendor_appraisal_read(chain);
  if (j->>'version')::int <> 1 or (j->'newest'->>'version')::int <> 1 or j::text like '%floor area is corrected%' then bad := bad || 'Kim keeps version 1 and isn''t told of 2; '; end if;
  begin perform public.vendor_appraisal_read(chain, 2); bad := bad || 'Kim opened version 2; '; exception when others then null; end;
  if public.appraisal_vendor_can_read(s2, 'property-files', ph) then bad := bad || 'Kim can have version 2''s photos; '; end if;
  perform pg_temp.rb_as('ann'); j := public.vendor_appraisal_read(chain);
  if (j->>'version')::int <> 2 or j->'earlier'->0->>'version' <> '1' then bad := bad || 'Ann''s earlier version; '; end if;
  begin perform public.vendor_appraisal_share(s1, 'Old Rbold', 'rb-old@example.com', 'Family'); bad := bad || 'an old version was shared; '; exception when others then if sqlerrm !~ 'newer version' then bad := bad || sqlerrm || '; '; end if; end;
  out := out || 'version 2 to those ticked only, both seals match; ';

  -- ── someone holding only the old version, shared with again: the same share, this copy too, 30 days from today, and emailed (all undone after) ──
  begin
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, note, shared_by_email, shared_by_name, made_by, created_at, expires_at)
      values ('appraisal', chain, array[s1], pid, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', 'RB first note', 'rb-ann@example.com', 'Ann', 'rb-ann@example.com', now() - interval '20 days', now() + interval '10 days') returning id into sh_old;
    perform pg_temp.rb_as('ann'); j := public.vendor_appraisal_shares(s2);
    if not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'id' = sh_old::text and p->>'state' = 'live' and p->>'current' = 'false' and p->>'version' = '1')
       or not exists (select 1 from jsonb_array_elements(j->'people') p where p->>'id' = sh_sam::text and p->>'current' = 'true' and p->>'version' = '2')
       or exists (select 1 from jsonb_array_elements(j->'people') p where p->>'state' <> 'live' and (p->>'current' = 'true' or p->>'version' is not null)) then bad := bad || 'the list doesn''t say who can open the current copy: ' || j::text || '; '; end if;
    perform pg_temp.rb_as('gus'); j := public.agent_appraisal_shares_open(chain);
    if j->sh_old::text->>'version' <> '1' or j->sh_sam::text->>'version' <> '2' or j ? sh_una::text or j ? sh_eve::text then bad := bad || 'Tim''s list of what each can open: ' || j::text || '; '; end if;
    -- six people hold a live share already: the seventh is refused, but someone counted once already is not
    select count(distinct person_email) into n from public.named_shares where subject_id = chain and stopped_at is null and expires_at > now();
    for n in n + 1 .. 6 loop insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, made_by, expires_at) values ('appraisal', chain, array[s2], pid, 'Six Rbsix', 'rb-six' || n || '@example.com', 'Family', 'rb-ann@example.com', 'rb-gus@example.com', now() + interval '9 days'); end loop;
    perform pg_temp.rb_as('ann');
    begin perform public.vendor_appraisal_share(s2, 'Sev Rbseven', 'rb-seven@example.com', 'Family'); bad := bad || 'a seventh person; '; exception when others then if sqlerrm !~ '6 people' then bad := bad || sqlerrm || '; '; end if; end;
    -- by the other owner: a share of its own, which lives when Ann stops being an owner; hers is left as it was
    begin
      select count(*) into c0 from public.named_shares; cfg := (select to_jsonb(q)::text from public.named_shares q where q.id = sh_old);
      perform pg_temp.rb_as('bob'); e := public.vendor_appraisal_share(s2, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', '', 'RB Bob''s note');
      if (e->>'share_id')::uuid = sh_old or (select count(*) from public.named_shares) <> c0 + 1 or (select to_jsonb(q)::text from public.named_shares q where q.id = sh_old) <> cfg
         or not exists (select 1 from public.named_shares where id = (e->>'share_id')::uuid and copies = array[s2] and shared_by_email = 'rb-bob@example.com') then bad := bad || 'the other owner''s share isn''t its own; '; end if;
      perform pg_temp.rb_as('older'); if public.vendor_appraisal_read(chain)->'shared'->>'by' <> 'Bob' or public.vendor_appraisal_read(chain, 1)->'shared'->>'by' <> 'Ann' or jsonb_array_length(public.vendor_appraisals_mine()) <> 1 then bad := bad || 'who shared each version; '; end if;
      perform public.vendor_appraisal_change_ask(s1, 'RB asked through Ann'); if public.vendor_appraisal_read(chain)->'shared'->'asked'->0->>'text' is distinct from 'RB asked through Ann' then bad := bad || 'what they asked for, seen from the other share; '; end if;
      perform pg_temp.rb_as('bob'); select count(*) into n from jsonb_array_elements(public.vendor_appraisal_shares(s2)->'people') p where p->>'name' = 'Old Rbolder' and p->>'current' = 'true' and p->>'opened_at' is not null; if n <> 2 then bad := bad || 'both shares in the list: ' || n || '; '; end if;
      update public.property_people set role = 'former' where property_id = pid and lower(email) = 'rb-ann@example.com';
      perform pg_temp.rb_as('older'); if public.vendor_appraisal_read(chain)->>'version' <> '2' then bad := bad || 'the other owner''s share went with Ann; '; end if;
      begin perform public.vendor_appraisal_read(chain, 1); bad := bad || 'Ann''s share outlived her; '; exception when others then null; end;
      perform pg_temp.rb_as('bob'); perform public.appraisal_share_stop((e->>'share_id')::uuid);
      if exists (select 1 from public.named_shares where person_email = 'rb-older@example.com' and stopped_at is null) then bad := bad || 'stopping one left the other; '; end if;
      raise exception using errcode = 'RB095';
    exception when sqlstate 'RB095' then null; end;
    perform pg_temp.rb_as('ann'); select count(*) into c0 from public.named_shares;   -- by the same owner: the person keeps the one share
    e := public.vendor_appraisal_share(s2, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', '', 'RB second note');
    select * into r from public.named_shares where id = sh_old;
    if (e->>'share_id')::uuid <> sh_old or (select count(*) from public.named_shares) <> c0 or r.copies <> array[s1, s2] or r.expires_at <> ((now() at time zone 'Pacific/Auckland')::date + 31)::timestamp at time zone 'Pacific/Auckland'
       or (e->>'until')::date <> (now() at time zone 'Pacific/Auckland')::date + 30 or r.stopped_at is not null then bad := bad || 'shared again with a newer version: ' || to_jsonb(r)::text || '; '; end if;
    if not exists (select 1 from public.appraisal_events where id = (e->>'event_id')::bigint and kind = 'shared' and actor = 'rb-ann@example.com' and detail->>'version' = '2' and detail->>'by' = 'Ann') then bad := bad || 'Tim isn''t told it was shared again; '; end if;
    j := public.share_mail_take((e->'mail_ids'->>0)::uuid);
    if j->>'to' <> 'rb-older@example.com' or j->>'version' <> '2' or j->>'by' <> 'Ann' or j->>'note' <> 'RB second note' or (select to_email from public.appraisal_share_mail where id = (e->'mail_ids'->>1)::uuid) <> 'rb-ann@example.com' then bad := bad || 'the email when shared again: ' || coalesce(j::text, 'none') || '; '; end if;
    begin perform public.vendor_appraisal_share(s2, 'Old Rbolder', 'rb-older@example.com', 'Lawyer'); bad := bad || 'the same copy twice; '; exception when others then if sqlerrm !~ 'can already open this' then bad := bad || sqlerrm || '; '; end if; end;
    perform pg_temp.rb_as('older'); if public.vendor_appraisal_read(chain)->>'version' <> '2' or public.vendor_appraisal_read(chain, 1)->>'role' <> 'shared' then bad := bad || 'they can''t open both; '; end if;
    perform pg_temp.rb_as('ann'); if not exists (select 1 from jsonb_array_elements(public.vendor_appraisal_shares(s2)->'people') p where p->>'id' = sh_old::text and p->>'current' = 'true') then bad := bad || 'the list after sharing again; '; end if;
    -- its last day never moves alone, nor earlier
    begin update public.named_shares set expires_at = expires_at + interval '1 day' where id = sh_old; bad := bad || 'a share made longer by itself; '; exception when others then null; end;
    -- a second live share of the same person (one whose seller wasn't sent this copy): stopping either closes everything
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, made_by, expires_at) values ('appraisal', chain, array[s1], pid, 'Old Rbolder', 'rb-older@example.com', 'Lawyer', 'rb-bob@example.com', 'rb-bob@example.com', now() + interval '9 days');
    perform public.appraisal_share_stop(sh_old);
    perform pg_temp.rb_as('older'); begin perform public.vendor_appraisal_read(chain); bad := bad || 'stopped, but another share still opened it; '; exception when others then null; end;
    raise exception using errcode = 'RB094';
  exception when sqlstate 'RB094' then null; end;
  if exists (select 1 from public.named_shares where person_email = 'rb-older@example.com') then bad := bad || 'the shared-again check left something; '; end if;
  out := out || 'shared again: the same share gets the newer version, 30 days from today; ';
  perform pg_temp.rb_as('ann');

  -- ── the agreements before the withdrawal: Bob signed one naming version 1; Ann hasn't signed hers, already sent and with her lawyer ──
  perform public.vendor_appraisal_proceed(s2);
  select id, appraisal into pl, e from public.prelistings where property_id = pid and contact_email = 'rb-ann@example.com';
  if e->>'price' is null then bad := bad || 'the fixture''s price; '; end if;
  perform public.vendor_appraisal_plan_save(s2, '{"sel":{"rb_item":1},"total":100}');
  perform pg_temp.rb_as('gus');
  insert into auth.users (id) values (md5('rb092ann')::uuid), (md5('rb092bob')::uuid);
  perma := 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || chain || '&v=';
  insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', perma || '1')) returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (ag, 1, 'Bob Rbshare', 'rb-bob@example.com', md5('rb092bob')::uuid);
  update public.agreements set status = 'sent' where id = ag; update public.agreement_people set signed_at = now() where agreement_id = ag; update public.agreements set status = 'signed', signed_at = now() where id = ag;
  insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', perma || '2')) returning id into ag2;
  insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (ag2, 1, 'Ann Rbshare', 'rb-ann@example.com', md5('rb092ann')::uuid);
  update public.agreements set status = 'parked', sent_at = now() where id = ag2;
  insert into public.lawyer_links (agreement_id, lawyer_name, email, expires_at) values (ag2, 'Lou Rblaw', 'rb-lou@example.com', now() + interval '20 days');
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated'; select count(*) into n from public.agreements where id = ag2; execute 'reset role'; if n <> 1 then bad := bad || 'the fixture''s agreement isn''t Ann''s to read; '; end if;
  if public.vendor_appraisal_shares(s2)->>'agreement_id' is distinct from ag2::text then bad := bad || 'the share screen doesn''t offer her agreement; '; end if;
  perform pg_temp.rb_as('gus');
  -- one Tim leaves out of the withdrawal, naming version 1, which Ann signs only afterwards; and a draft an earlier sign-in had already tied to her
  insert into public.agreements (address, property_id, status, config, answers, legal) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'apprUrl', perma || '1'), full_an, '{"choice":"waive"}') returning id into ag4;
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag4, 1, 'Ann Rbshare', 'rb-ann@example.com');
  insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', jsonb_build_object('appr', 'done', 'ask', '575000', 'apprUrl', perma || '2')) returning id into ag5;
  insert into public.agreement_people (agreement_id, position, legal_name, email, user_id) values (ag5, 1, 'Ann Rbshare', 'rb-ann@example.com', md5('rb092ann')::uuid);
  -- claiming: never a draft; one that has gone out, yes
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated'; perform public.claim_my_agreements(); select count(*) into n from public.agreements where id = ag4; execute 'reset role';
  if n <> 0 or (select user_id from public.agreement_people where agreement_id = ag4) is not null then bad := bad || 'a draft never sent was claimed; '; end if;
  update public.agreements set status = 'sent' where id = ag4;
  execute 'set local role authenticated'; select count(*) into n from public.claim_my_agreements() c where c = ag4; if n <> 1 or not exists (select 1 from public.agreements where id = ag4) then bad := bad || 'one sent isn''t claimed; '; end if; execute 'reset role';
  perform pg_temp.rb_as('gus');
  select to_jsonb(a)::text || (select to_jsonb(p)::text from public.agreement_people p where p.agreement_id = a.id) into cfg from public.agreements a where a.id = ag;

  if pg_temp.rb_probe('ann', chain, s2, 2, ph, sh_sam) !~ 'price=y' then bad := bad || 'the probe can''t see the figures before they go; '; end if;

  perform pg_temp.rb_as('gus');
  -- Questions before we meet that Tim made himself, with this appraisal's link and figures; and one with figures of another kind
  insert into public.prelistings (address, contact_name, contact_email, property_id, status, appraisal) values ('RB 22 Sharing Street, Rbvale', 'Bob Rbshare', 'rb-bob@example.com', pid, 'appraisal', jsonb_build_object('price', '$1 to $2', 'marketing', 'RB', 'note', 'RB kept', 'link', perma || '1')) returning id into plb;
  insert into public.prelistings (address, contact_name, contact_email, property_id, status, appraisal) values ('RB 22 Sharing Street, Rbvale', 'Bob Rbshare', 'rb-bob@example.com', pid, 'closed', '{"price":"RB other"}') returning id into plc;
  -- ── withdrawing ──
  begin perform public.agent_appraisal_withdraw(chain, 1, 'market', 'RB'); bad := bad || 'withdrew without seeing version 2; '; exception when others then null; end;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'rubbish', 'RB'); bad := bad || 'no reason chosen; '; exception when others then null; end;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'market', '  '); bad := bad || 'nothing to tell them; '; exception when others then null; end;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'market', 'RB', '', array[ag]); bad := bad || 'took back a signed agreement; '; exception when others then if sqlerrm !~ 'has been signed' then bad := bad || sqlerrm || '; '; end if; end;
  if exists (select 1 from public.appraisal_withdrawals where chain_id = chain) then bad := bad || 'a refused withdrawal left something; '; end if;
  j := public.agent_appraisal_withdraw(chain, 2, 'market', 'RB the market has moved.', 'rbprivate reason', array[ag2, ag5]); wid := (j->>'withdrawal_id')::uuid;
  if (select string_agg(to_email, ',' order by to_email) from public.appraisal_share_mail where withdrawal_id = wid) is distinct from 'rb-ann@example.com,rb-bob@example.com,rb-kim@example.com,rb-sam@example.com' then bad := bad || 'who was told: ' || (select string_agg(to_email, ',' order by to_email) from public.appraisal_share_mail where withdrawal_id = wid) || '; '; end if;
  e := public.share_mail_take((j->'mail_ids'->>0)::uuid); if e->>'message' <> 'RB the market has moved.' or e::text like '%rbprivate%' then bad := bad || 'the withdrawal''s email; '; end if;
  begin perform public.agent_appraisal_withdraw(chain, 2, 'market', 'RB'); bad := bad || 'withdrawn twice; '; exception when others then null; end;
  begin update public.appraisal_withdrawals set message = 'x' where id = wid; bad := bad || 'a withdrawal was changed; '; exception when others then null; end;
  begin delete from public.appraisal_withdrawals where id = wid; bad := bad || 'a withdrawal was undone; '; exception when others then null; end;
  -- Ann signs, after the withdrawal, the agreement he left as it was: properly signed, every check still made, and it opens nothing (every cell below)
  perform pg_temp.rb_as('ann');
  for r in select * from (values ('{"guide":["0"],"acks":[]}'::jsonb, 'waive', 'each part'), (full_an - 'acks', 'waive', 'each part'), (full_an || '{"acks":["0"]}'::jsonb, 'waive', 'tick each item'), (full_an, '', 'Legal advice')) v(an, lg, want) loop
    begin
      update public.agreements set answers = r.an, legal = jsonb_build_object('choice', r.lg) where id = ag4;
      begin perform public.vendor_sign(ag4, 'agreements/' || ag4 || '/signatures/rb.png', '{"rb":1}', 'RB'); ask := 'signed'; exception when others then ask := sqlerrm; end;
      raise exception using errcode = 'RB095', message = ask;
    exception when sqlstate 'RB095' then if position(r.want in sqlerrm) = 0 then bad := bad || 'signing without ' || r.want || ': ' || sqlerrm || '; '; end if; end;
  end loop;
  execute 'set local role authenticated'; j := public.vendor_sign(ag4, 'agreements/' || ag4 || '/signatures/rb.png', '{"rb":1}', 'RB'); execute 'reset role';
  if (j->>'remaining')::int <> 0 or (select status from public.agreements where id = ag4) <> 'signed' or not exists (select 1 from public.signatures where agreement_id = ag4 and snapshot_sha256 = encode(extensions.digest('{"rb": 1}'::jsonb::text, 'sha256'), 'hex')) then bad := bad || 'signing as before: ' || j::text || '; '; end if;
  update public.agreement_people set signed_at = clock_timestamp() where agreement_id = ag4;   -- the whole block is one moment to now(), so the real time is put on it
  begin perform public.vendor_sign(ag4, 'x', '{"rb":1}', 'RB'); bad := bad || 'signed twice; '; exception when others then null; end;
  -- every cell again, for version 1 (which Bob's signed agreement names) and version 2
  for n in 1 .. 2 loop
    x := pg_temp.rb_probe('ann', chain, case n when 1 then s1 else s2 end, n, ph, sh_sam); if x <> a_wd then bad := bad || 'WITHDRAWN SELLER v' || n || ': ' || x || '; '; end if; k := k + 1;
    x := pg_temp.rb_probe('bob', chain, case n when 1 then s1 else s2 end, n, ph, sh_sam); if x <> (case n when 1 then a_sg else a_wd end) then bad := bad || 'WITHDRAWN SIGNED SELLER v' || n || ': ' || x || '; '; end if; k := k + 1;
    x := pg_temp.rb_probe('sam', chain, case n when 1 then s1 else s2 end, n, ph, sh_sam); if x <> a_wd then bad := bad || 'WITHDRAWN SHARED v' || n || ': ' || x || '; '; end if; k := k + 1;
    foreach x in array array['una', 'eve', 'fay', 'pat', 'zed'] loop if pg_temp.rb_probe(x, chain, case n when 1 then s1 else s2 end, n, ph, sh_sam) <> a_no then bad := bad || 'WITHDRAWN ' || x || ' v' || n || ': ' || pg_temp.rb_probe(x, chain, s1, 1, ph, sh_sam) || '; '; end if; k := k + 1; end loop;
  end loop;
  x := pg_temp.rb_probe('kim', chain, s1, 1, ph, sh_sam); if x <> a_wd then bad := bad || 'WITHDRAWN KIM: ' || x || '; '; end if; k := k + 1;
  perform pg_temp.rb_as('bob'); if public.vendor_appraisal_read(chain)->>'signed_version' is distinct from '1' then bad := bad || 'Bob''s notice names his agreement''s version; '; end if;
  -- someone Bob shares with has nothing after it, even though Bob himself still opens it (a share made straight in the table, as the page can't)
  insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, shared_by_name, made_by, expires_at) values ('appraisal', chain, array[s1], pid, 'Jan Rbjan', 'rb-jan@example.com', 'Lawyer', 'rb-bob@example.com', 'Bob', 'rb-bob@example.com', now() + interval '9 days');
  x := pg_temp.rb_probe('jan', chain, s1, 1, ph, sh_sam); if x <> a_wd then bad := bad || 'SHARED BY THE SIGNED SELLER: ' || x || '; '; end if; k := k + 1;
  -- the exception fails closed: free text, another form of the link, not yet given, not signed by them
  perform pg_temp.rb_as('bob');
  for r in select * from (values ('{"appr":"pending"}'), ('{"apprUrl":"See the appraisal"}'), ('{"apprUrl":"' || replace(perma, 'https', 'http') || '1"}'), ('{"apprUrl":"' || replace(perma, '&v=', '') || '"}')) v(c) loop
    begin
      insert into public.agreements (address, property_id, status, config) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', '{"appr":"done"}') returning id into ag3;
      alter table public.agreements disable trigger agreements_appr_link; alter table public.agreements disable trigger guard_signed_agreement;
      update public.agreements set config = jsonb_build_object('appr', 'done', 'apprUrl', perma || '2') || r.c::jsonb, status = 'signed' where id = ag3;
      insert into public.agreement_people (agreement_id, position, legal_name, email, signed_at) values (ag3, 1, 'Bob Rbshare', 'rb-bob@example.com', now());
      begin j := public.vendor_appraisal_read(chain, 2); if j->>'withdrawn' is distinct from 'true' then x := 'open'; else x := 'closed'; end if; exception when others then x := 'closed'; end;
      raise exception using errcode = 'RB093', message = x;
    exception when sqlstate 'RB093' then if sqlerrm <> 'closed' then bad := bad || 'the exception opened for ' || r.c || '; '; end if; end;
  end loop;
  -- the agreements: the unsigned one back to a draft, out of Ann's sight, its lawyer link closed, the link off it; the signed one untouched
  perform pg_temp.rb_as('gus');
  if not exists (select 1 from public.agreements a where a.id = ag2 and a.status = 'draft' and not a.config ? 'apprUrl' and a.config->>'ask' = '575000') or exists (select 1 from public.lawyer_links where agreement_id = ag2 and expires_at > now())
     or not exists (select 1 from public.agreement_events where agreement_id = ag2 and kind = 'taken_back') then bad := bad || 'the draft agreement taken back; '; end if;
  if (select to_jsonb(a)::text || (select to_jsonb(p)::text from public.agreement_people p where p.agreement_id = a.id) from public.agreements a where a.id = ag) is distinct from cfg then bad := bad || 'the signed agreement changed; '; end if;
  begin update public.agreements set config = config || jsonb_build_object('apprUrl', perma || '2') where id = ag2; bad := bad || 'a withdrawn version''s link went on an agreement; '; exception when others then null; end;
  -- closed to Ann by every route: she signs in again (which claims), then asks the tables and the functions directly
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated';
  if exists (select 1 from public.claim_my_agreements() c where c in (ag2, ag5)) then bad := bad || 'the agreement taken back was claimed again; '; end if;
  select (select count(*) from public.agreements where id in (ag2, ag5)) + (select count(*) from public.agreement_people where agreement_id in (ag2, ag5)) + (select count(*) from public.lawyer_links where agreement_id in (ag2, ag5)) into n;
  if n <> 0 or public.is_party(ag2) or public.is_party(ag5) then bad := bad || 'Ann still reads the agreement taken back (' || n || ' rows); '; end if;
  execute 'reset role';
  for r in select * from (values ('select public.vendor_sign($1, ''x'', ''{}'', ''RB'')::text'), ('select public.vendor_send_to_lawyer($1, ''Lou'', '''', ''rb-lou@example.com'')::text'), ('select public.require_open($1)::text')) v(s) loop
    begin execute r.s using ag2; bad := bad || 'Ann could still: ' || r.s || '; '; exception when others then if sqlerrm <> 'Not your agreement' then bad := bad || r.s || ': ' || sqlerrm || '; '; end if; end;
  end loop;
  -- sent again, she claims it and reads it as any other
  perform pg_temp.rb_as('gus'); update public.agreements set status = 'sent' where id = ag2;
  perform pg_temp.rb_as('ann'); execute 'set local role authenticated';
  select count(*) into n from public.claim_my_agreements() c where c = ag2;
  if n <> 1 or not exists (select 1 from public.agreements where id = ag2) then bad := bad || 'sent again, but she can''t claim it; '; end if;
  execute 'reset role';
  -- in person, on Tim's device: a draft is signed as before, each check still made
  perform pg_temp.rb_as('gus');
  insert into public.agreements (address, property_id, status, config, answers, legal) values ('RB 22 Sharing Street, Rbvale', pid, 'draft', '{"appr":"done"}', '{}', '{"choice":"waive"}') returning id into ag6;
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag6, 1, 'Bob Rbshare', 'rb-bob@example.com') returning id into sh_old;
  begin perform public.agent_sign_in_person(ag6, sh_old, 'agreements/' || ag6 || '/signatures/rb.png', '{"rb":1}', 'RB'); bad := bad || 'signed in person with nothing read; '; exception when others then if sqlerrm !~ 'plain-English guide' then bad := bad || sqlerrm || '; '; end if; end;
  update public.agreements set answers = full_an where id = ag6;
  -- (029's guard on every signature: in person, the ID Tim checked is kept in the signed record)
  j := public.agent_sign_in_person(ag6, sh_old, 'agreements/' || ag6 || '/signatures/rb.png', jsonb_build_object('rb', 1, 'id_check', jsonb_build_object('type', 'passport', 'checked', true, 'by', 'RB Agent', 'at', now())), 'RB');
  if (j->>'remaining')::int <> 0 or (select status from public.agreements where id = ag6) <> 'signed' then bad := bad || 'signing in person as before: ' || j::text || '; '; end if;
  if not exists (select 1 from public.appraisal_withdrawals w where w.id = wid and exists (select 1 from jsonb_array_elements(w.held) h where h->'appraisal'->>'price' is not null and h->>'prelisting_id' = pl::text) and exists (select 1 from jsonb_array_elements(w.held) h where h->'appraisal'->>'price' = '$1 to $2' and h->>'prelisting_id' = plb::text)) then bad := bad || 'the held figures; '; end if;
  if (select appraisal - 'link' from public.prelistings where id = plb) is distinct from '{"note":"RB kept","withdrawn":true}'::jsonb or (select appraisal->>'price' from public.prelistings where id = plc) is distinct from 'RB other' then bad := bad || 'the figures Tim put in Questions before we meet; '; end if;
  -- Tim keeps the sealed copy, and its fingerprint still matches
  perform pg_temp.rb_as('gus'); if not (public.agent_appraisal_seal_check(s1)->>'ok')::boolean or not (public.agent_appraisal_seal_check(s2)->>'ok')::boolean then bad := bad || 'a withdrawn copy''s seal; '; end if;
  begin perform public.agent_appraisal_share(s2, 'rb-ann@example.com', 'Xi Rb', 'rb-x@example.com', 'Family'); bad := bad || 'Tim shared a withdrawn copy; '; exception when others then null; end;
  out := out || 'withdrawn: closed to everyone but the seller whose signed agreement names it, 4 told, the signed agreement untouched; ';

  -- ── version 3 after it opens normally, and the earlier two stay closed ──
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) select property_id, 'RB v3', address, 'draft', setup, fields, sections from public.appraisal_views where id = v1 returning id into v3;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (v3, v2, chain, 'rb-gus@example.com');
  -- someone two owners share with, both ticked: the new copy goes on both shares, with one email
  begin
    insert into public.named_shares (kind, subject_id, copies, property_id, person_name, person_email, person_as, shared_by_email, shared_by_name, made_by, expires_at)
      select 'appraisal', q.subject_id, q.copies, q.property_id, q.person_name, q.person_email, q.person_as, 'rb-bob@example.com', 'Bob', 'rb-bob@example.com', now() + interval '9 days' from public.named_shares q where q.id = sh_sam returning id into sh_old;
    j := public.agent_appraisal_send(v3, array['rb-ann@example.com', 'rb-bob@example.com'], 'Updated: RB', mail, jsonb_build_object('shares', jsonb_build_array(sh_old, sh_sam)));
    if jsonb_array_length(j->'share_mail_ids') <> 1 or (select count(*) from public.named_shares q where q.id in (sh_sam, sh_old) and (j->>'snapshot_id')::uuid = any (q.copies)) <> 2 then bad := bad || 'two owners'' shares of one person, sent an update: ' || j::text || '; '; end if;
    -- the email says the same day and name as the page they open
    select to_jsonb(q) into e from public.named_shares q where q.id = public.appraisal_share_of((j->>'snapshot_id')::uuid, (select person_email from public.named_shares where id = sh_sam));
    j := public.share_mail_take((j->'share_mail_ids'->>0)::uuid);
    if (e->>'id')::uuid = sh_old or j->>'by' is distinct from e->>'shared_by_name' or (j->>'until')::date is distinct from public.share_until((e->>'expires_at')::timestamptz) then bad := bad || 'the update''s email names another share: ' || coalesce(j::text, 'none') || '; '; end if;
    raise exception using errcode = 'RB096';
  exception when sqlstate 'RB096' then null; end;
  j := public.agent_appraisal_send(v3, array['rb-ann@example.com', 'rb-bob@example.com'], 'Updated: RB', mail, jsonb_build_object('shares', jsonb_build_array(sh_sam))); s3 := (j->>'snapshot_id')::uuid;
  x := pg_temp.rb_probe('ann', chain, s3, 3, ph, sh_sam); if x <> a_s then bad := bad || 'VERSION 3 SELLER: ' || x || '; '; end if; k := k + 1;
  x := pg_temp.rb_probe('sam', chain, s3, 3, ph, sh_sam); if x <> a_sh then bad := bad || 'VERSION 3 SHARED: ' || x || '; '; end if; k := k + 1;
  perform pg_temp.rb_as('ann'); j := public.vendor_appraisal_read(chain, 2); if j->>'withdrawn' <> 'true' or j->'newest'->>'version' <> '3' then bad := bad || 'version 2 after version 3; '; end if;
  if public.vendor_appraisal_read(chain)->'earlier' <> '[]' then bad := bad || 'a withdrawn version is listed as an earlier one; '; end if;
  -- Kim holds only a withdrawn version: said so, and given version 3 on the same share
  perform pg_temp.rb_as('gus');
  if public.agent_appraisal_shares_open(chain)->sh_pat::text is distinct from 'null'::jsonb then bad := bad || 'Tim''s list says Kim can open something; '; end if;
  e := public.agent_appraisal_share(s3, 'rb-ann@example.com', 'Kim Rbkept', 'rb-kim@example.com', 'Family');
  if (e->>'share_id')::uuid <> sh_pat or (select copies from public.named_shares where id = sh_pat) <> array[s1, s3] or (public.share_mail_take((e->'mail_ids'->>1)::uuid)->>'by_tim')::boolean is distinct from true then bad := bad || 'Kim given version 3; '; end if;
  x := pg_temp.rb_probe('kim', chain, s3, 3, ph, sh_sam); if x <> a_sh then bad := bad || 'VERSION 3 KIM: ' || x || '; '; end if; k := k + 1;
  out := out || 'version 3 opens normally, for one who held a withdrawn version too; ';

  if (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q where q.id = any (snap_ids)) <> snaps then bad := bad || 'a sealed copy already there changed; '; end if;
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) <> guard then bad := bad || 'the signing guard changed; '; end if;
  perform pg_temp.rb_as('');
  raise exception 'ROLLBACK %', case when bad = '' then 'all checks passed' else 'PROBLEMS: ' || bad end || ' | ' || k || ' people asked everything; ' || out;
end $t$;
