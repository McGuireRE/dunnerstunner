-- A local PostgreSQL stand-in addition for migrations 096 and 097's tests (tests/data-care-2-rollback.js, tests/doubles-race.js). LOCAL
-- PostgreSQL ONLY, NEVER the live project (live has all of this already). Chain: tests/data-care-build.sh's dcb, then
-- timeline-standin.sql, 073, timeline2-standin.sql, 075, then this file, then 079.
-- What the chain leaves out and a removal or a join looks at: the tables an owner's visit to an appraisal fills (037, 049, 050, 070), the
-- reports read for an appraisal (035), the council's use log (013), a few newer columns, and every guard trigger that is on live for the
-- tables a join writes to and that the chain did not have (aml_lock_guard and aml_on_lock have no migration file). These are the LIVE
-- definitions, read with SELECTs on pg_catalog on 24 December 2026 (nothing was written to the live project; no row was read).
-- Build: psql -v ON_ERROR_STOP=1 -f this file.
alter table public.first_visits add column if not exists own_counts text[] not null default '{}';
alter table public.property_rooms add column if not exists cars smallint check (cars >= 0 and cars <= 20);
alter table public.prelistings add column if not exists appraisal_id uuid references public.appraisal_views(id);
alter table public.qa_answers drop constraint if exists qa_answers_source_check;
alter table public.qa_answers add constraint qa_answers_source_check CHECK ((source = ANY (ARRAY['appointment_confirmation'::text, 'first_visit'::text, 'questionnaire'::text, 'quiet_list_seller_form'::text, 'quiet_list_listing'::text, 'seller_profile'::text, 'tim'::text, 'appraisal_priorities'::text])));
CREATE TABLE public.appraisal_doc_opens (
    id bigint NOT NULL,
    snapshot_id uuid NOT NULL,
    chain_id uuid NOT NULL,
    property_id uuid NOT NULL,
    item text NOT NULL,
    title text NOT NULL,
    actor text NOT NULL,
    at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT appraisal_doc_opens_actor_check CHECK (((length(actor) >= 3) AND (length(actor) <= 254))),
    CONSTRAINT appraisal_doc_opens_item_check CHECK ((item ~ '^[a-z0-9_-]{1,40}$'::text)),
    CONSTRAINT appraisal_doc_opens_title_check CHECK (((length(title) >= 1) AND (length(title) <= 200)))
);
ALTER TABLE public.appraisal_doc_opens ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.appraisal_doc_opens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);
CREATE TABLE public.appraisal_events (
    id bigint NOT NULL,
    snapshot_id uuid NOT NULL,
    chain_id uuid NOT NULL,
    property_id uuid NOT NULL,
    kind text NOT NULL,
    actor text NOT NULL,
    at timestamp with time zone DEFAULT now() NOT NULL,
    detail jsonb DEFAULT '{}'::jsonb NOT NULL,
    notified_at timestamp with time zone,
    seen_at timestamp with time zone,
    seen_by text,
    CONSTRAINT appraisal_events_actor_check CHECK (((length(actor) >= 1) AND (length(actor) <= 254))),
    CONSTRAINT appraisal_events_detail_check CHECK (((jsonb_typeof(detail) = 'object'::text) AND (length((detail)::text) <= 4000))),
    CONSTRAINT appraisal_events_kind_check CHECK ((kind = ANY (ARRAY['sent'::text, 'opened'::text, 'proceeded'::text, 'plan_built'::text, 'update_asked'::text, 'expiry_done'::text])))
);
ALTER TABLE public.appraisal_events ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.appraisal_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);
CREATE TABLE public.appraisal_priorities (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    chain_id uuid NOT NULL,
    property_id uuid NOT NULL,
    snapshot_id uuid,
    email text NOT NULL,
    contact_id uuid,
    qset jsonb DEFAULT '{}'::jsonb NOT NULL,
    started_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    finished_at timestamp with time zone,
    seen_at timestamp with time zone,
    seen_by text,
    corners jsonb DEFAULT '{}'::jsonb NOT NULL,
    suggestions jsonb DEFAULT '{}'::jsonb NOT NULL,
    suggested_at timestamp with time zone,
    suggest_model text,
    together boolean DEFAULT false NOT NULL,
    members text[] DEFAULT '{}'::text[] NOT NULL,
    with_tim_at timestamp with time zone,
    with_tim_by text,
    CONSTRAINT appraisal_priorities_corners_check CHECK (((jsonb_typeof(corners) = 'object'::text) AND (length((corners)::text) <= 2000))),
    CONSTRAINT appraisal_priorities_email_check CHECK (((length(email) >= 3) AND (length(email) <= 254))),
    CONSTRAINT appraisal_priorities_qset_check CHECK (((jsonb_typeof(qset) = 'object'::text) AND (length((qset)::text) <= 60000))),
    CONSTRAINT appraisal_priorities_suggestions_check CHECK (((jsonb_typeof(suggestions) = 'object'::text) AND (length((suggestions)::text) <= 60000))),
    CONSTRAINT appraisal_priorities_together_ck CHECK (((together = (email ~~ 'together:%'::text)) AND (together OR (cardinality(members) = 0)) AND ((NOT together) OR ((cardinality(members) >= 1) AND (cardinality(members) <= 20))) AND (cardinality(members) <= 20)))
);
CREATE TABLE public.appraisal_reports (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    appraisal_id uuid NOT NULL,
    document_id uuid NOT NULL,
    result jsonb NOT NULL,
    model text NOT NULL,
    pages integer,
    read_by text NOT NULL,
    read_at timestamp with time zone DEFAULT now() NOT NULL,
    imported jsonb,
    imported_by text,
    imported_at timestamp with time zone,
    CONSTRAINT appraisal_reports_imported_check CHECK (((imported IS NULL) OR ((jsonb_typeof(imported) = 'object'::text) AND (length((imported)::text) <= 20000)))),
    CONSTRAINT appraisal_reports_model_check CHECK (((length(model) >= 1) AND (length(model) <= 100))),
    CONSTRAINT appraisal_reports_pages_check CHECK (((pages >= 1) AND (pages <= 1000))),
    CONSTRAINT appraisal_reports_read_by_check CHECK (((length(read_by) >= 1) AND (length(read_by) <= 254))),
    CONSTRAINT appraisal_reports_result_check CHECK (((jsonb_typeof(result) = 'object'::text) AND (length((result)::text) <= 500000)))
);
CREATE TABLE public.appraisal_vendor_plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    snapshot_id uuid NOT NULL,
    chain_id uuid NOT NULL,
    property_id uuid NOT NULL,
    email text NOT NULL,
    user_id uuid,
    plan jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    superseded_at timestamp with time zone,
    CONSTRAINT appraisal_vendor_plans_email_check CHECK (((length(email) >= 3) AND (length(email) <= 254))),
    CONSTRAINT appraisal_vendor_plans_plan_check CHECK (((jsonb_typeof(plan) = 'object'::text) AND (length((plan)::text) <= 20000)))
);
CREATE TABLE public.council_use_log (
    id bigint NOT NULL,
    property_id uuid NOT NULL,
    lookup_id uuid,
    kind text NOT NULL,
    keys jsonb DEFAULT '[]'::jsonb NOT NULL,
    detail jsonb DEFAULT '{}'::jsonb NOT NULL,
    actor text NOT NULL,
    at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT council_use_log_kind_check CHECK ((kind = ANY (ARRAY['used'::text, 'removed'::text, 'cleared'::text])))
);
ALTER TABLE public.council_use_log ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.council_use_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);
ALTER TABLE ONLY public.appraisal_doc_opens
    ADD CONSTRAINT appraisal_doc_opens_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.appraisal_events
    ADD CONSTRAINT appraisal_events_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.appraisal_priorities
    ADD CONSTRAINT appraisal_priorities_chain_id_email_key UNIQUE (chain_id, email);
ALTER TABLE ONLY public.appraisal_priorities
    ADD CONSTRAINT appraisal_priorities_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.appraisal_reports
    ADD CONSTRAINT appraisal_reports_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.appraisal_vendor_plans
    ADD CONSTRAINT appraisal_vendor_plans_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.council_use_log
    ADD CONSTRAINT council_use_log_pkey PRIMARY KEY (id);
CREATE INDEX appraisal_doc_opens_actor_idx ON public.appraisal_doc_opens USING btree (snapshot_id, actor, at);
CREATE INDEX appraisal_doc_opens_chain_idx ON public.appraisal_doc_opens USING btree (chain_id, at);
CREATE INDEX appraisal_events_chain_idx ON public.appraisal_events USING btree (chain_id, at);
CREATE UNIQUE INDEX appraisal_events_expiry_once ON public.appraisal_events USING btree (snapshot_id) WHERE (kind = 'expiry_done'::text);
CREATE INDEX appraisal_events_open_idx ON public.appraisal_events USING btree (at) WHERE (seen_at IS NULL);
CREATE INDEX appraisal_events_opened_visit ON public.appraisal_events USING btree (chain_id, actor, at) WHERE (kind = 'opened'::text);
CREATE UNIQUE INDEX appraisal_events_plan_once ON public.appraisal_events USING btree (snapshot_id, actor) WHERE (kind = 'plan_built'::text);
CREATE UNIQUE INDEX appraisal_events_proceeded_once ON public.appraisal_events USING btree (chain_id, actor) WHERE (kind = 'proceeded'::text);
CREATE UNIQUE INDEX appraisal_events_update_once ON public.appraisal_events USING btree (snapshot_id, actor) WHERE (kind = 'update_asked'::text);
CREATE INDEX appraisal_priorities_needs_idx ON public.appraisal_priorities USING btree (finished_at) WHERE (seen_at IS NULL);
CREATE INDEX appraisal_priorities_property_idx ON public.appraisal_priorities USING btree (property_id);
CREATE INDEX appraisal_reports_appraisal_idx ON public.appraisal_reports USING btree (appraisal_id, read_at);
CREATE INDEX appraisal_vendor_plans_chain_idx ON public.appraisal_vendor_plans USING btree (chain_id, email, created_at);
CREATE UNIQUE INDEX appraisal_vendor_plans_current ON public.appraisal_vendor_plans USING btree (chain_id, email) WHERE (superseded_at IS NULL);
CREATE INDEX council_use_log_property_idx ON public.council_use_log USING btree (property_id, at DESC);
ALTER TABLE ONLY public.appraisal_doc_opens
    ADD CONSTRAINT appraisal_doc_opens_chain_id_fkey FOREIGN KEY (chain_id) REFERENCES public.appraisal_views(id);
ALTER TABLE ONLY public.appraisal_doc_opens
    ADD CONSTRAINT appraisal_doc_opens_property_id_fkey FOREIGN KEY (property_id) REFERENCES public.properties(id);
ALTER TABLE ONLY public.appraisal_doc_opens
    ADD CONSTRAINT appraisal_doc_opens_snapshot_id_fkey FOREIGN KEY (snapshot_id) REFERENCES public.appraisal_snapshots(id);
ALTER TABLE ONLY public.appraisal_events
    ADD CONSTRAINT appraisal_events_chain_id_fkey FOREIGN KEY (chain_id) REFERENCES public.appraisal_views(id);
ALTER TABLE ONLY public.appraisal_events
    ADD CONSTRAINT appraisal_events_property_id_fkey FOREIGN KEY (property_id) REFERENCES public.properties(id);
ALTER TABLE ONLY public.appraisal_events
    ADD CONSTRAINT appraisal_events_snapshot_id_fkey FOREIGN KEY (snapshot_id) REFERENCES public.appraisal_snapshots(id);
ALTER TABLE ONLY public.appraisal_priorities
    ADD CONSTRAINT appraisal_priorities_chain_id_fkey FOREIGN KEY (chain_id) REFERENCES public.appraisal_views(id);
ALTER TABLE ONLY public.appraisal_priorities
    ADD CONSTRAINT appraisal_priorities_contact_id_fkey FOREIGN KEY (contact_id) REFERENCES public.crm_contacts(id) ON DELETE SET NULL;
ALTER TABLE ONLY public.appraisal_priorities
    ADD CONSTRAINT appraisal_priorities_property_id_fkey FOREIGN KEY (property_id) REFERENCES public.properties(id);
ALTER TABLE ONLY public.appraisal_priorities
    ADD CONSTRAINT appraisal_priorities_snapshot_id_fkey FOREIGN KEY (snapshot_id) REFERENCES public.appraisal_snapshots(id);
ALTER TABLE ONLY public.appraisal_reports
    ADD CONSTRAINT appraisal_reports_appraisal_id_fkey FOREIGN KEY (appraisal_id) REFERENCES public.appraisal_views(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.appraisal_reports
    ADD CONSTRAINT appraisal_reports_document_id_fkey FOREIGN KEY (document_id) REFERENCES public.property_documents(id);
ALTER TABLE ONLY public.appraisal_vendor_plans
    ADD CONSTRAINT appraisal_vendor_plans_chain_id_fkey FOREIGN KEY (chain_id) REFERENCES public.appraisal_views(id);
ALTER TABLE ONLY public.appraisal_vendor_plans
    ADD CONSTRAINT appraisal_vendor_plans_property_id_fkey FOREIGN KEY (property_id) REFERENCES public.properties(id);
ALTER TABLE ONLY public.appraisal_vendor_plans
    ADD CONSTRAINT appraisal_vendor_plans_snapshot_id_fkey FOREIGN KEY (snapshot_id) REFERENCES public.appraisal_snapshots(id);
ALTER TABLE ONLY public.council_use_log
    ADD CONSTRAINT council_use_log_lookup_id_fkey FOREIGN KEY (lookup_id) REFERENCES public.council_lookups(id);
ALTER TABLE ONLY public.council_use_log
    ADD CONSTRAINT council_use_log_property_id_fkey FOREIGN KEY (property_id) REFERENCES public.properties(id);
ALTER TABLE public.appraisal_doc_opens ENABLE ROW LEVEL SECURITY;
CREATE POLICY appraisal_doc_opens_agent_read ON public.appraisal_doc_opens FOR SELECT TO authenticated USING (public.is_agent());
ALTER TABLE public.appraisal_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY appraisal_events_agent_read ON public.appraisal_events FOR SELECT TO authenticated USING (public.is_agent());
ALTER TABLE public.appraisal_priorities ENABLE ROW LEVEL SECURITY;
CREATE POLICY appraisal_priorities_agent_read ON public.appraisal_priorities FOR SELECT TO authenticated USING (public.is_agent());
ALTER TABLE public.appraisal_reports ENABLE ROW LEVEL SECURITY;
CREATE POLICY appraisal_reports_agent_read ON public.appraisal_reports FOR SELECT TO authenticated USING (public.is_agent());
ALTER TABLE public.appraisal_vendor_plans ENABLE ROW LEVEL SECURITY;
CREATE POLICY appraisal_vendor_plans_agent_read ON public.appraisal_vendor_plans FOR SELECT TO authenticated USING (public.is_agent());
ALTER TABLE public.council_use_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY cul_agent_read ON public.council_use_log FOR SELECT USING (public.is_agent());
CREATE OR REPLACE FUNCTION public.is_confirmed(chk jsonb, k text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce(jsonb_typeof(coalesce(chk, '{}'::jsonb) -> k) = 'object', false);
$function$
;
CREATE OR REPLACE FUNCTION public.latest_inspection(pid uuid)
 RETURNS property_inspections
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.property_inspections; m jsonb;
begin
  select pi.* into r from public.property_inspections pi join public.properties p on p.id = pi.property_id
   where pi.property_id = pid and pi.started_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
   order by coalesce(pi.finished_at, pi.updated_at) desc, pi.started_at desc limit 1;
  if r.id is null then return r; end if;
  select coalesce(jsonb_object_agg(y.key, y.val) filter (where not public.jblank(y.val)), '{}'::jsonb) into m from (
    select distinct on (x.key) x.key, x.val from (
      select k.key, pi.declaration -> k.key as val, coalesce(public.stamp_ts(pi.stamps ->> ('d:' || k.key)), pi.updated_at) as t
        from public.property_inspections pi join public.properties p on p.id = pi.property_id,
        lateral (select jsonb_object_keys(pi.declaration) as key union select substr(s, 3) from jsonb_object_keys(pi.stamps) s where s like 'd:%') k
       where pi.property_id = pid and pi.started_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
    ) x order by x.key, x.t desc) y;
  r.declaration := m;
  return r;
end $function$
;
CREATE OR REPLACE FUNCTION public.agreement_appr_link_ok(p_link text, p_property uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(p_link, '') ~ '^https://packages\.dunnerstunner\.co\.nz/onboarding/\?appraisal=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}&v=[1-9][0-9]{0,3}$'
     and exists (select 1 from public.appraisal_snapshots s
                  where s.chain_id = (substring(p_link from 'appraisal=([0-9a-f-]{36})'))::uuid
                    and s.version = (substring(p_link from '&v=([0-9]+)$'))::int and s.property_id = p_property)
$function$
;
CREATE OR REPLACE FUNCTION public.inspection_merge_decl(d jsonb, i property_inspections)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ans jsonb := coalesce(d->'answers', '{}'::jsonb); pre jsonb := coalesce(d->'pre', '{}'::jsonb); chk jsonb := coalesce(d->'checked', '{}'::jsonb);
  nt jsonb := coalesce(d->'noted', '{}'::jsonb); k text; v jsonb; cur jsonb; tims boolean; added int := 0; updated int := 0; kept jsonb := '[]'::jsonb;
begin
  d := coalesce(d, '{}'::jsonb);
  if jsonb_typeof(d) <> 'object' then d := '{}'::jsonb; end if;
  if jsonb_typeof(ans) <> 'object' then ans := '{}'::jsonb; end if;
  if jsonb_typeof(pre) <> 'object' then pre := '{}'::jsonb; end if;
  if jsonb_typeof(chk) <> 'object' then chk := '{}'::jsonb; end if;
  if jsonb_typeof(nt) <> 'object' then nt := '{}'::jsonb; end if;
  for k in select key from jsonb_each_text(pre) where value = 'inspection' loop
    if not (i.declaration ? k) and not public.is_confirmed(chk, k) then
      if k = 'tenanted' then d := d - 'tenanted'; else ans := ans - k; end if;
      pre := pre - k; nt := nt - k;
    end if;
  end loop;
  for k, v in select * from jsonb_each(i.declaration) loop
    cur := case when k = 'tenanted' then d->'tenanted' else ans->k end;
    tims := pre->>k = 'inspection' and not public.is_confirmed(chk, k);
    if k = 'tenanted' then
      if public.jblank(cur) or tims then
        if public.jblank(cur) then added := added + 1; elsif cur is distinct from (v->'a') then updated := updated + 1; end if;
        d := d || jsonb_build_object('tenanted', v->'a'); pre := pre || jsonb_build_object(k, 'inspection'); nt := nt || jsonb_build_object(k, v->'a'); chk := chk - k;
      elsif cur is distinct from (v->'a') then kept := kept || jsonb_build_array(jsonb_build_object('k', k, 'vendor', jsonb_build_object('a', cur), 'inspection', v));
      end if;
    else
      if public.jblank(cur) or (public.jblank(cur->'a') and coalesce(cur->>'d', '') = '') or tims then
        if public.jblank(cur) or (public.jblank(cur->'a') and coalesce(cur->>'d', '') = '') then added := added + 1; elsif cur is distinct from v then updated := updated + 1; end if;
        ans := ans || jsonb_build_object(k, v); pre := pre || jsonb_build_object(k, 'inspection'); nt := nt || jsonb_build_object(k, v); chk := chk - k;
      elsif coalesce(cur->>'a', '') is distinct from coalesce(v->>'a', '') or coalesce(cur->>'d', '') is distinct from coalesce(v->>'d', '') then
        kept := kept || jsonb_build_array(jsonb_build_object('k', k, 'vendor', cur, 'inspection', v));
      end if;
    end if;
  end loop;
  d := d || jsonb_build_object('answers', ans, 'pre', pre, 'noted', nt, 'checked', chk,
         'insp', jsonb_build_object('id', i.id, 'on', to_char((i.started_at at time zone 'Pacific/Auckland')::date, 'YYYY-MM-DD'), 'by', 'Tim McGuire'));
  if added + updated > 0 then d := d || jsonb_build_object('complete', false); end if;
  return jsonb_build_object('data', d, 'added', added, 'updated', updated, 'kept', kept);
end $function$
;
CREATE OR REPLACE FUNCTION public.appraisal_wording_problem(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with recursive w(v, fee) as (
    select coalesce(p, 'null'::jsonb), false
    union all
    select e.value, w.fee or coalesce(e.key in ('feeBlurb', 'feePreamble'), false)
      from w cross join lateral (select o.key, o.value from jsonb_each(case when jsonb_typeof(w.v) = 'object' then w.v else '{}'::jsonb end) o
                                 union all select null::text, a.value from jsonb_array_elements(case when jsonb_typeof(w.v) = 'array' then w.v else '[]'::jsonb end) a) e
  ), s as (
    select coalesce(string_agg(v #>> '{}', ' ') filter (where not fee), '') as t, coalesce(string_agg(v #>> '{}', ' ') filter (where fee), '') as f
      from w where jsonb_typeof(v) = 'string'
  )
  select case
    when s.t ~* '\mas[[:space:]-]+is\M' or s.f ~* '\mas[[:space:]-]+is\M' then 'Please write "current condition" rather than "as is".'
    when s.t ~* '\m(fees?|commissions?)\M' then 'Fees and commission are never shown on an appraisal.'
    when s.f ~ '[0-9$%]' or s.f ~* '\mper ?cent\M' or s.f ~* '\mpercent\M' then 'The closing words and the opening line of Your priorities can mention fees, but never a figure. Take out any numbers, dollar signs or percentages.'
    else '' end
  from s
$function$
;
CREATE OR REPLACE FUNCTION public.appraisal_link_like(p_link text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_link, '') ~* 'dunnerstunner\.co\.nz/+onboarding' and coalesce(p_link, '') ~* '[?&]appraisal='
$function$
;
CREATE OR REPLACE FUNCTION public.aml_lock_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if old.locked_at is not null and (new.data is distinct from old.data or new.locked_at is distinct from old.locked_at) then
    raise exception 'This AML file is locked. Add a dated note instead.';
  end if;
  new.updated_at := now();
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.aml_on_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.locked_at is not null and old.locked_at is null and new.person_id is not null then
    update public.agreement_people set id_verified_at = new.locked_at where id = new.person_id;
    insert into public.aml_events (aml_file_id, actor, message) values (new.id, coalesce(new.locked_by,'agent'), 'File completed and locked');
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_agreement_appr_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare nv jsonb := coalesce(new.config, '{}'::jsonb)->'apprUrl'; ov jsonb := case when tg_op = 'UPDATE' then coalesce(old.config, '{}'::jsonb)->'apprUrl' end;
begin
  if jsonb_typeof(nv) is distinct from 'string' or not public.appraisal_link_like(nv #>> '{}') then return new; end if;   -- free text, as today
  if nv is not distinct from ov then
    -- the same link: rechecked only when the agreement's property moves (it must still be a version sent for the new property)
    if tg_op = 'UPDATE' and new.property_id is distinct from old.property_id and not public.agreement_appr_link_ok(nv #>> '{}', new.property_id) then
      raise exception 'That isn''t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address';
    end if;
    return new;
  end if;
  if tg_op = 'UPDATE' and (old.status <> 'draft' or new.status <> 'draft'
      or exists (select 1 from public.agreement_people where agreement_id = old.id and signed_at is not null)) then
    raise exception 'An appraisal link can only be added on a draft agreement that hasn''t been sent or signed';
  end if;
  if tg_op = 'INSERT' and new.status <> 'draft' then raise exception 'An appraisal link can only be added on a draft agreement'; end if;
  if not public.agreement_appr_link_ok(nv #>> '{}', new.property_id) then
    raise exception 'That isn''t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_appraisal_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then raise exception 'Records in appraisal_events are kept'; end if;
  if (to_jsonb(new) - 'notified_at' - 'seen_at' - 'seen_by') is distinct from (to_jsonb(old) - 'notified_at' - 'seen_at' - 'seen_by')
     or (old.notified_at is not null and new.notified_at is distinct from old.notified_at)
     or (old.seen_at is not null and (new.seen_at is distinct from old.seen_at or new.seen_by is distinct from old.seen_by)) then
    raise exception 'Records in appraisal_events never change';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_appraisal_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then raise exception 'Records in % are kept', tg_table_name; end if;
  raise exception 'Records in % never change', tg_table_name;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_appraisal_report()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.appraisal_views v where v.id = old.appraisal_id) then raise exception 'A report''s reading is kept'; end if;
    return old;
  end if;
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then
    raise exception 'This appraisal has been sent, and a sent copy never changes';
  end if;
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - 'imported' - 'imported_by' - 'imported_at') is distinct from (to_jsonb(old) - 'imported' - 'imported_by' - 'imported_at') then
      raise exception 'A report''s reading never changes';
    end if;
    if old.imported_at is not null then raise exception 'What you ticked from this report is already recorded'; end if;
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_appraisal_view()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare prob text;
begin
  if tg_op in ('UPDATE', 'DELETE') and old.status = 'sent' then
    raise exception 'This appraisal has been sent, and a sent copy never changes';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  if new.status = 'sent' and coalesce(current_setting('app.appraisal_send', true), '') <> 'on' then
    raise exception 'An appraisal is marked sent only by sending it';
  end if;
  if tg_op = 'INSERT' or new.title is distinct from old.title or new.sections is distinct from old.sections
     or new.fields is distinct from old.fields or new.setup is distinct from old.setup
     or new.prepared_for is distinct from old.prepared_for or new.address is distinct from old.address then
    prob := public.appraisal_wording_problem(jsonb_build_array(new.title, new.sections, new.fields, new.setup, new.prepared_for, new.address));
    if prob <> '' then raise exception '%', prob; end if;
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_form_checks()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare direct boolean := current_user in ('authenticated', 'anon'); oa jsonb; na jsonb; chk jsonb; k text;
begin
  if tg_op = 'DELETE' then
    if old.kind = 'vendor_declaration' and direct then raise exception 'The Vendor Declaration is the vendors'' own record, so it can''t be removed here'; end if;
    return old;
  end if;
  if tg_op = 'UPDATE' and direct and new.kind is distinct from old.kind and 'vendor_declaration' in (new.kind, old.kind) then
    raise exception 'Only the vendors fill in their declaration';
  end if;
  if new.kind <> 'vendor_declaration' then return new; end if;
  if direct and ((tg_op = 'INSERT' and not public.jblank(new.data)) or (tg_op = 'UPDATE' and new.data is distinct from old.data)) then
    raise exception 'Only the vendors fill in their declaration';
  end if;
  if tg_op = 'UPDATE' and coalesce(current_setting('app.vendor_form_save', true), '') <> new.id::text then
    oa := coalesce(old.data->'answers', '{}'::jsonb); na := coalesce(new.data->'answers', '{}'::jsonb); chk := coalesce(new.data->'checked', '{}'::jsonb);
    if jsonb_typeof(oa) <> 'object' then oa := '{}'::jsonb; end if;
    if jsonb_typeof(na) <> 'object' then na := '{}'::jsonb; end if;
    if jsonb_typeof(chk) = 'object' then
      for k in select key from jsonb_object_keys(chk) key loop
        if (k = 'tenanted' and (new.data->'tenanted') is distinct from (old.data->'tenanted')) or (k <> 'tenanted' and (na->k) is distinct from (oa->k)) then chk := chk - k; end if;
      end loop;
      if chk is distinct from new.data->'checked' then new.data := jsonb_set(new.data, '{checked}', chk); end if;
    end if;
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_offer()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare fn boolean := coalesce(current_setting('offers.fn', true), '') = 'on'; free text[] := array['notes', 'expires_at', 'updated_at'];
begin
  if tg_op = 'DELETE' then raise exception 'Offers are never removed. Mark it withdrawn or lapsed instead.'; end if;
  if tg_op = 'INSERT' then
    if (new.source <> 'manual' or new.submission is not null or new.details is not null or new.suspected_spam) and not fn then raise exception 'Offers from the form are only added through the form'; end if;
    return new;
  end if;
  if new.submission is distinct from old.submission and old.submission is not null then raise exception 'What the buyer sent is kept as it was'; end if;
  if new.source is distinct from old.source or new.property_id is distinct from old.property_id or new.net_hash is distinct from old.net_hash then raise exception 'That cannot be changed'; end if;
  if old.source = 'manual' and (new.submission is distinct from old.submission or new.details is distinct from old.details or new.suspected_spam is distinct from old.suspected_spam) then
    raise exception 'Offers from the form are only added through the form';
  end if;
  if old.source <> 'manual' and not fn and (to_jsonb(new) - free) is distinct from (to_jsonb(old) - free) then
    raise exception 'Offers from the form are changed through the Offers tile, so there is a record';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_prelisting_appraisal()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if old.appraisal_id is not null and new.appraisal_id is distinct from old.appraisal_id then
    raise exception 'The appraisal these questions came from can''t change';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_pri_members()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.members is distinct from old.members or new.together is distinct from old.together or new.email is distinct from old.email then
    raise exception 'A shared set''s owners never change';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_report_document()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if old.kind = 'Comparables or market report' and (new.kind is distinct from old.kind or new.shared_at is not null) then
    raise exception 'A comparables or market report stays one, and is never shared';
  end if;
  if new.kind = 'Comparables or market report' and old.kind is distinct from new.kind then
    raise exception 'Add a comparables or market report from an appraisal''s Comparables screen';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.guard_vendor_plan()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then raise exception 'Records in appraisal_vendor_plans are kept'; end if;
  if (to_jsonb(new) - 'superseded_at') is distinct from (to_jsonb(old) - 'superseded_at') or old.superseded_at is not null then
    raise exception 'Records in appraisal_vendor_plans never change';
  end if;
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.inspection_prefill_form()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare i public.property_inspections;
begin
  if new.kind <> 'vendor_declaration' or coalesce(new.data, '{}'::jsonb) ? 'insp' then return new; end if;
  i := public.latest_inspection(new.property_id);
  if i.id is null or i.declaration = '{}'::jsonb then return new; end if;
  new.data := (public.inspection_merge_decl(coalesce(new.data, '{}'::jsonb), i)) -> 'data';
  return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.profile_from_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare k text; v jsonb;
begin
  if new.property_id is null or new.status in ('ended', 'cancelled') then return null; end if;
  begin
    foreach k in array public.desc_keys() loop
      v := coalesce(new.answers, '{}'::jsonb) -> k;
      if tg_op = 'UPDATE' and v is not distinct from (coalesce(old.answers, '{}'::jsonb) -> k) and new.property_id is not distinct from old.property_id then continue; end if;
      if public.jblank(v) and (tg_op = 'INSERT' or public.jblank(coalesce(old.answers, '{}'::jsonb) -> k)) then continue; end if;
      perform public.profile_record(new.property_id, k, v, 'agreement', new.id, to_char(coalesce(new.updated_at, now()) at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'), 'Agency agreement ' || coalesce(new.ref, ''), null, null, coalesce(auth.jwt()->>'email', 'agent'),
        case when new.status = 'draft' then 'agreement' else 'auto' end);
    end loop;
    foreach k in array public.desc_keys() loop
      perform public.profile_sync_file(new.property_id, k);
    end loop;
  exception when others then perform public.shared_note('profile_from_agreement', jsonb_build_object('agreement', new.id, 'error', sqlerrm)); end;
  return null;
end $function$
;
drop trigger if exists agreements_appr_link on public.agreements;
CREATE TRIGGER agreements_appr_link BEFORE INSERT OR UPDATE OF config, property_id ON public.agreements FOR EACH ROW EXECUTE FUNCTION guard_agreement_appr_link();
drop trigger if exists profile_from_agreement on public.agreements;
CREATE TRIGGER profile_from_agreement AFTER INSERT OR UPDATE OF answers, property_id, status ON public.agreements FOR EACH ROW EXECUTE FUNCTION profile_from_agreement();
drop trigger if exists aml_files_after_lock on public.aml_files;
CREATE TRIGGER aml_files_after_lock AFTER UPDATE ON public.aml_files FOR EACH ROW EXECUTE FUNCTION aml_on_lock();
drop trigger if exists aml_files_lock on public.aml_files;
CREATE TRIGGER aml_files_lock BEFORE UPDATE ON public.aml_files FOR EACH ROW EXECUTE FUNCTION aml_lock_guard();
drop trigger if exists appraisal_doc_opens_kept on public.appraisal_doc_opens;
CREATE TRIGGER appraisal_doc_opens_kept BEFORE DELETE OR UPDATE ON public.appraisal_doc_opens FOR EACH ROW EXECUTE FUNCTION guard_appraisal_kept();
drop trigger if exists appraisal_events_guard on public.appraisal_events;
CREATE TRIGGER appraisal_events_guard BEFORE DELETE OR UPDATE ON public.appraisal_events FOR EACH ROW EXECUTE FUNCTION guard_appraisal_event();
drop trigger if exists appraisal_priorities_members_kept on public.appraisal_priorities;
CREATE TRIGGER appraisal_priorities_members_kept BEFORE UPDATE ON public.appraisal_priorities FOR EACH ROW EXECUTE FUNCTION guard_pri_members();
drop trigger if exists appraisal_reports_guard on public.appraisal_reports;
CREATE TRIGGER appraisal_reports_guard BEFORE INSERT OR DELETE OR UPDATE ON public.appraisal_reports FOR EACH ROW EXECUTE FUNCTION guard_appraisal_report();
drop trigger if exists appraisal_vendor_plans_kept on public.appraisal_vendor_plans;
CREATE TRIGGER appraisal_vendor_plans_kept BEFORE DELETE OR UPDATE ON public.appraisal_vendor_plans FOR EACH ROW EXECUTE FUNCTION guard_vendor_plan();
drop trigger if exists appraisal_views_guard on public.appraisal_views;
CREATE TRIGGER appraisal_views_guard BEFORE INSERT OR DELETE OR UPDATE ON public.appraisal_views FOR EACH ROW EXECUTE FUNCTION guard_appraisal_view();
drop trigger if exists appraisal_views_touch on public.appraisal_views;
CREATE TRIGGER appraisal_views_touch BEFORE UPDATE ON public.appraisal_views FOR EACH ROW EXECUTE FUNCTION touch_updated();
drop trigger if exists prelisting_appraisal_kept on public.prelistings;
CREATE TRIGGER prelisting_appraisal_kept BEFORE UPDATE OF appraisal_id ON public.prelistings FOR EACH ROW EXECUTE FUNCTION guard_prelisting_appraisal();
drop trigger if exists guard_report_document on public.property_documents;
CREATE TRIGGER guard_report_document BEFORE UPDATE ON public.property_documents FOR EACH ROW EXECUTE FUNCTION guard_report_document();
drop trigger if exists guard_form_checks on public.property_forms;
CREATE TRIGGER guard_form_checks BEFORE INSERT OR DELETE OR UPDATE ON public.property_forms FOR EACH ROW EXECUTE FUNCTION guard_form_checks();
drop trigger if exists inspection_prefill_form on public.property_forms;
CREATE TRIGGER inspection_prefill_form BEFORE INSERT ON public.property_forms FOR EACH ROW EXECUTE FUNCTION inspection_prefill_form();
drop trigger if exists property_notes_touch on public.property_notes;
CREATE TRIGGER property_notes_touch BEFORE UPDATE ON public.property_notes FOR EACH ROW EXECUTE FUNCTION touch_updated();
drop trigger if exists guard_offer on public.property_offers;
CREATE TRIGGER guard_offer BEFORE INSERT OR DELETE OR UPDATE ON public.property_offers FOR EACH ROW EXECUTE FUNCTION guard_offer();
