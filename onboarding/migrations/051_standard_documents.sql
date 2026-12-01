-- 051: Tim's standard documents, and an email to Tim when a vendor opens a document (Tim, 1 December 2026, 6:43pm). Builds on 050.
-- Additive only: three new tables, one new storage policy, new functions, and three functions replaced with only what must change. No
-- existing row, column, policy, trigger or signed-record protection is changed, and no copy already sealed changes (a copy sealed before
-- look 9 never holds a library document).
--
-- A. "My standard documents": Tim's own PDFs that aren't tied to a property (his selling guide, say). Each is a document with a title and
--    numbered versions; replacing it adds a version; archiving hides it; nothing is ever deleted. The files sit in the private
--    property-files bucket under library/<document>/v<n>-<name>.pdf (a new agent-only upload policy for library/), checked on Tim's
--    device by the same file checks and fingerprint as the property file's uploader (repo-core.js). An appraisal or template's Key
--    documents can hold one (kind "lib"). At Send the page copies the newest version into the property's own docs folder
--    (properties/<property>/docs/lib-<document>-v<n>.pdf, a path repo-link already serves: no change to repo-link), and the seal freezes
--    that copy in snapshot.paths, so replacing the library file later never changes a sent copy.
--      std_documents, std_document_versions (new tables) Tim reads; only the functions write; vendors nothing; never deleted, a version
--                           never changes.
--      agent_std_doc_add, agent_std_doc_version, agent_std_doc_rename, agent_std_doc_archive (new, Tim only)
--      ap_docs_items   (049's text) replaced with only: an item of kind "lib" (its document id; id g-<document>).
--      ap_docs_seal    (049's text, with 049's path rule) replaced with only: a "lib" item sealed as the Send-time copy of its newest version.
--      appraisal_snapshot_build (050's text) replaced with only: the content carries look 9.
-- B. An email to Tim when a vendor opens or downloads a document, batched: every open by the same person of the same copy is claimed
--    together once the first of them is 10 minutes old, and sent as one email (the notify function, type ap_doc_open from the vendor's
--    page, or ap_doc_sweep from Tim's Home). Tim's own opens are never recorded (049), so never emailed.
--      appraisal_doc_mail (new table) which opens each email covered; appraisal_doc_opens_claim, appraisal_doc_opens_due (new, the service
--      role only); vendor_doc_opens_mine (new, signed-in: may this person ask about this copy's opens).

create table public.std_documents (
  id uuid primary key,                                   -- made on Tim's device, so the file's folder is known before it is filed
  title text not null check (length(btrim(title)) between 1 and 120),
  created_at timestamptz not null default now(),
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  updated_at timestamptz not null default now(),
  archived_at timestamptz
);
create table public.std_document_versions (
  id uuid primary key default gen_random_uuid(),
  doc_id uuid not null references public.std_documents(id),
  version integer not null check (version between 1 and 1000),
  path text not null unique check (path ~ '^library/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/v[0-9]{1,4}-[A-Za-z0-9._-]{1,120}\.pdf$'),
  file_name text not null check (length(file_name) between 1 and 200),
  size_bytes bigint not null check (size_bytes > 0 and size_bytes <= 26214400),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  unique (doc_id, version)
);
alter table public.std_documents enable row level security;
alter table public.std_document_versions enable row level security;
create policy std_documents_agent_read on public.std_documents for select to authenticated using (public.is_agent());
create policy std_document_versions_agent_read on public.std_document_versions for select to authenticated using (public.is_agent());
revoke all on table public.std_documents, public.std_document_versions from public, anon;
revoke insert, update, delete, truncate, trigger, references on table public.std_documents, public.std_document_versions from authenticated;
grant select on table public.std_documents, public.std_document_versions to authenticated;
grant all on table public.std_documents, public.std_document_versions to service_role;
create function public.guard_std_doc_kept() returns trigger language plpgsql set search_path = public as $$
begin raise exception 'Standard documents are kept: archive one instead'; end $$;
revoke all on function public.guard_std_doc_kept() from public, anon, authenticated;
create trigger std_documents_kept before delete on public.std_documents for each row execute function public.guard_std_doc_kept();
create trigger std_document_versions_kept before update or delete on public.std_document_versions for each row execute function public.guard_appraisal_kept();
-- Tim uploads into library/ (the property-files bucket's other folders are unchanged)
create policy std_docs_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'property-files' and public.is_agent()
  and (storage.foldername(name))[1] = 'library');

-- a version as filed: its path in this document's folder with its number, a PDF in storage of the size stated, a fingerprint
create function public.std_doc_file_ok(p_id uuid, p_ver int, p_file jsonb) returns text
language plpgsql stable security definer set search_path = public as $$
declare o record;
begin
  if jsonb_typeof(p_file) is distinct from 'object' then return 'Choose a PDF'; end if;
  if coalesce(p_file->>'path', '') !~ ('^library/' || p_id || '/v' || p_ver || '-[A-Za-z0-9._-]{1,120}\.pdf$') then return 'That file isn''t where this document''s files go'; end if;
  if coalesce(p_file->>'sha256', '') !~ '^[0-9a-f]{64}$' then return 'The file''s fingerprint is missing'; end if;
  select (x.metadata->>'size')::bigint as size, x.metadata->>'mimetype' as mime into o from storage.objects x where x.bucket_id = 'property-files' and x.name = p_file->>'path';
  if not found then return 'The file hasn''t arrived yet. Try again in a moment'; end if;
  if coalesce(o.mime, '') <> 'application/pdf' then return 'Only a PDF can be a standard document'; end if;
  if o.size is distinct from (p_file->>'size')::bigint then return 'The file isn''t the size it should be. Upload it again'; end if;
  return '';
end $$;
revoke all on function public.std_doc_file_ok(uuid, int, jsonb) from public, anon, authenticated;
create function public.std_doc_title_problem(p_title text) returns text language sql stable set search_path = public as $$
  select case when length(btrim(regexp_replace(coalesce(p_title, ''), '\s+', ' ', 'g'))) not between 1 and 120 then 'Give it a title (up to 120 characters)'
    when public.appraisal_wording_problem(to_jsonb(p_title)) <> '' then public.appraisal_wording_problem(to_jsonb(p_title))
    when public.appraisal_contact_problem(p_title) then 'A title can''t hold a link, a phone number or an email' else '' end
$$;
revoke all on function public.std_doc_title_problem(text) from public, anon, authenticated;

create function public.agent_std_doc_add(p_id uuid, p_title text, p_file jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare prob text; t text := btrim(regexp_replace(coalesce(p_title, ''), '\s+', ' ', 'g'));
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_id is null or exists (select 1 from public.std_documents where id = p_id) then raise exception 'That document is already filed'; end if;
  prob := public.std_doc_title_problem(t); if prob <> '' then raise exception '%', prob; end if;
  prob := public.std_doc_file_ok(p_id, 1, p_file); if prob <> '' then raise exception '%', prob; end if;
  insert into public.std_documents (id, title) values (p_id, t);
  insert into public.std_document_versions (doc_id, version, path, file_name, size_bytes, sha256)
    values (p_id, 1, p_file->>'path', left(coalesce(nullif(btrim(p_file->>'name'), ''), 'document.pdf'), 200), (p_file->>'size')::bigint, p_file->>'sha256');
  return (select to_jsonb(d) from public.std_documents d where d.id = p_id);
end $$;
create function public.agent_std_doc_version(p_id uuid, p_file jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d public.std_documents; v int; prob text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into d from public.std_documents where id = p_id for update;
  if d.id is null then raise exception 'Not found'; end if;
  if d.archived_at is not null then raise exception 'Bring it back before replacing it'; end if;
  select coalesce(max(version), 0) + 1 into v from public.std_document_versions where doc_id = p_id;
  prob := public.std_doc_file_ok(p_id, v, p_file); if prob <> '' then raise exception '%', prob; end if;
  insert into public.std_document_versions (doc_id, version, path, file_name, size_bytes, sha256)
    values (p_id, v, p_file->>'path', left(coalesce(nullif(btrim(p_file->>'name'), ''), 'document.pdf'), 200), (p_file->>'size')::bigint, p_file->>'sha256');
  update public.std_documents set updated_at = now() where id = p_id;
  return jsonb_build_object('id', p_id, 'version', v);
end $$;
create function public.agent_std_doc_rename(p_id uuid, p_title text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t text := btrim(regexp_replace(coalesce(p_title, ''), '\s+', ' ', 'g')); prob text; d public.std_documents;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  prob := public.std_doc_title_problem(t); if prob <> '' then raise exception '%', prob; end if;
  update public.std_documents set title = t, updated_at = now() where id = p_id returning * into d;
  if d.id is null then raise exception 'Not found'; end if;
  return to_jsonb(d);
end $$;
create function public.agent_std_doc_archive(p_id uuid, p_archive boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d public.std_documents;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.std_documents set archived_at = case when coalesce(p_archive, true) then coalesce(archived_at, now()) end, updated_at = now() where id = p_id returning * into d;
  if d.id is null then raise exception 'Not found'; end if;
  return to_jsonb(d);
end $$;
revoke all on function public.agent_std_doc_add(uuid, text, jsonb), public.agent_std_doc_version(uuid, jsonb), public.agent_std_doc_rename(uuid, text), public.agent_std_doc_archive(uuid, boolean) from public, anon;
grant execute on function public.agent_std_doc_add(uuid, text, jsonb), public.agent_std_doc_version(uuid, jsonb), public.agent_std_doc_rename(uuid, text), public.agent_std_doc_archive(uuid, boolean) to authenticated;

create or replace function public.ap_docs_items(p jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare it jsonb; o jsonb := '[]'::jsonb; ids text[] := '{}'; id text; k text; ttl text; one jsonb; n int := 0;
  dflt constant jsonb := '{"rea_agency":"REA Agency Agreement Guide","rea_sale":"REA Sale and Purchase Agreement Guide","sample_agreement":"Sample agency agreement","packages":"Marketing packages"}'::jsonb;
begin
  if jsonb_typeof(p) is distinct from 'array' then
    p := '[{"kind":"std","std":"rea_agency"},{"kind":"std","std":"rea_sale"},{"kind":"std","std":"sample_agreement"},{"kind":"std","std":"packages"}]'::jsonb;
  end if;
  for it in select x from jsonb_array_elements(p) x loop
    exit when n >= 20;
    continue when jsonb_typeof(it) is distinct from 'object';
    k := it->>'kind';
    ttl := case when jsonb_typeof(it->'title') = 'string' then btrim(regexp_replace(it->>'title', '\s+', ' ', 'g')) else '' end;
    continue when length(ttl) > 120;
    if k = 'std' and jsonb_typeof(it->'std') = 'string' and dflt ? (it->>'std') then
      id := it->>'std'; if ttl = '' then ttl := dflt->>id; end if;
      one := jsonb_build_object('id', id, 'kind', 'std', 'std', id, 'title', ttl);
    elsif k = 'file' and coalesce(it->>'doc', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and ttl <> '' then
      id := 'd-' || (it->>'doc');
      one := jsonb_build_object('id', id, 'kind', 'file', 'doc', it->>'doc', 'title', ttl);
    -- 051: a document from Tim's standard documents library, by its id (sealed as a copy of one version at Send)
    elsif k = 'lib' and coalesce(it->>'lib', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and ttl <> '' then
      id := 'g-' || (it->>'lib');
      one := jsonb_build_object('id', id, 'kind', 'lib', 'lib', it->>'lib', 'title', ttl);
    elsif k = 'link' and jsonb_typeof(it->'url') = 'string' and (it->>'url') ~ '^https://[^[:space:]"''<>]+$' and length(it->>'url') <= 1000
          and coalesce(it->>'id', '') ~ '^l-[a-z0-9]{4,20}$' and ttl <> '' then
      id := it->>'id';
      one := jsonb_build_object('id', id, 'kind', 'link', 'url', it->>'url', 'title', ttl);
    else continue; end if;
    continue when id = any(ids);
    ids := ids || id; o := o || jsonb_build_array(one); n := n + 1;
  end loop;
  -- the Real Estate Authority guides: always given, so always there (they can be moved, never removed)
  if not ('rea_sale' = any(ids)) then o := jsonb_build_array(jsonb_build_object('id', 'rea_sale', 'kind', 'std', 'std', 'rea_sale', 'title', dflt->>'rea_sale')) || o; end if;
  if not ('rea_agency' = any(ids)) then o := jsonb_build_array(jsonb_build_object('id', 'rea_agency', 'kind', 'std', 'std', 'rea_agency', 'title', dflt->>'rea_agency')) || o; end if;
  return o;
end $$;
revoke all on function public.ap_docs_items(jsonb) from public, anon, authenticated;

create or replace function public.ap_docs_seal(p_items jsonb, p_property uuid, p_extras jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare it jsonb; items jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb; d record; sd jsonb; f text; v text; lv int; lb bigint; lp text;
begin
  for it in select x from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) x loop
    if it->>'kind' = 'std' and it->>'std' = 'packages' then
      items := items || jsonb_build_array(it || jsonb_build_object('url', 'https://packages.dunnerstunner.co.nz'));
    elsif it->>'kind' = 'std' then
      sd := case when jsonb_typeof(p_extras) = 'object' and jsonb_typeof(p_extras->'stdDocs') = 'object' and jsonb_typeof(p_extras->'stdDocs'->(it->>'std')) = 'object' then p_extras->'stdDocs'->(it->>'std') end;
      f := case when jsonb_typeof(sd->'file') = 'string' and (sd->>'file') ~ '^(guides/)?[A-Za-z0-9_-][A-Za-z0-9._-]{0,119}\.pdf$' and position('..' in sd->>'file') = 0
                 and ((it->>'std') in ('rea_agency', 'rea_sale')) = ((sd->>'file') like 'guides/%') then sd->>'file' end;
      v := case when f is not null and jsonb_typeof(sd->'version') = 'string' and length(btrim(sd->>'version')) between 1 and 40 then btrim(sd->>'version') end;
      if f is null then
        f := case it->>'std' when 'rea_agency' then 'guides/rea-agency-agreement-guide-2022-en.pdf' when 'rea_sale' then 'guides/rea-sale-purchase-guide-2022-en.pdf' else 'agreement-v3.15-26102026.pdf' end;
        v := case when (it->>'std') in ('rea_agency', 'rea_sale') then 'August 2022' end;
      end if;
      items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('file', f, 'version', v)));
    -- 051: a library document: its newest version, as the copy the page made at Send in this property's own docs folder
    -- (properties/<property>/docs/lib-<document>-v<version>.pdf, a path repo-link serves); never the library file itself, so replacing
    -- it later never changes a sent copy. Archived, or not copied: left out and listed.
    elsif it->>'kind' = 'lib' then
      select dv.version, dv.size_bytes into lv, lb from public.std_documents sd join public.std_document_versions dv on dv.doc_id = sd.id
       where sd.id = (it->>'lib')::uuid and sd.archived_at is null order by dv.version desc limit 1;
      lp := 'properties/' || p_property || '/docs/lib-' || (it->>'lib') || '-v' || lv || '.pdf';
      if lv is not null and exists (select 1 from storage.objects o where o.bucket_id = 'property-files' and o.name = lp) then
        items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('version', lv, 'path', lp, 'bytes', lb)));
        paths := paths || jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', lp));
      else
        left_out := left_out || jsonb_build_array(jsonb_build_object('what', 'document', 'title', it->>'title', 'why', case when lv is null then 'It is archived in your standard documents.' else 'It couldn''t be copied into the appraisal.' end));
      end if;
    elsif it->>'kind' = 'link' then
      items := items || jsonb_build_array(it);
    elsif it->>'kind' = 'file' then
      select pd.* into d from public.property_documents pd where pd.id = (it->>'doc')::uuid and pd.property_id = p_property and pd.archived_at is null
         and pd.bucket = 'property-files' and pd.mime_type = 'application/pdf' and public.repo_shareable(pd.kind, pd.source)
         -- only where repo-link serves a vendor's file from (fn/repo_link_handler.ts PATH_RE), so their Download always works
         and pd.path ~ '^properties/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(docs|photos)/[A-Za-z0-9._-]{1,200}$';
      if found then
        items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('path', d.path, 'bytes', d.size_bytes)));
        paths := paths || jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', d.path));
      else
        left_out := left_out || jsonb_build_array(jsonb_build_object('what', 'document', 'title', it->>'title', 'why', 'It isn''t a PDF on the property file that can be shared any more.'));
      end if;
    end if;
  end loop;
  return jsonb_build_object('items', items, 'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.ap_docs_seal(jsonb, uuid, jsonb) from public, anon, authenticated;

create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 043: the headings about the seller (Tim, 30 November 2026): an appraisal written from its set-up before then says "How I would
  -- sell it"; it is sealed with "Recommended marketing method", as its live page draws it (appraisal-core.js RENAMED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'how i would sell it'
        then jsonb_set(s, '{text}', to_jsonb('Recommended marketing method'::text)) else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 046: the wording about the seller (Tim, 1 December 2026): the words the set-up wrote before then are sealed with the new words, as
  -- the live page draws them (appraisal-core.js REWORDED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case
        when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'my opinion of price'
          then jsonb_set(s, '{text}', to_jsonb('The price opinion'::text))
        when s->>'type' = 'para' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'whichever way you choose, you should know how each one works. my recommendation is marked.'
          then jsonb_set(s, '{text}', to_jsonb('Whichever way you choose, you should know how each one works. The recommended method is marked.'::text))
        when s->>'type' = 'list' and jsonb_typeof(s->'items') = 'array' and jsonb_array_length(s->'items') > 0
          then jsonb_set(s, '{items}', (select jsonb_agg(case when jsonb_typeof(it) = 'string' and lower(regexp_replace(it #>> '{}', '^\s+|\s+$', '', 'g')) = 'offers any time: i bring every one to you'
              then to_jsonb('Offers any time: every one is brought to you'::text) else it end order by j) from jsonb_array_elements(s->'items') with ordinality as q(it, j)))
        when s->>'type' = 'home' and lower(regexp_replace(coalesce(s->>'label', ''), '^\s+|\s+$', '', 'g')) = 'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.'
          then jsonb_set(s, '{label}', to_jsonb('A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'::text))
        else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- 049: Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"): an appraisal written from its set-up with
  -- no list of its own gets the standard list (the two Real Estate Authority guides, the sample agency agreement and the marketing
  -- packages), at the end, as the live page draws it (appraisal-core.js docsDefault)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'docs') then
    secs := secs || jsonb_build_array(public.appraisal_section_clean(jsonb_build_object('type', 'docs')));
  end if;
  -- 050: the closing panel (Tim, 1 December 2026): an appraisal written from its set-up with none gets the panel with the standard words,
  -- last, as the live page draws it (appraisal-core.js CLOSER)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'closer') then
    secs := secs || jsonb_build_array(jsonb_build_object('type', 'closer'));
  end if;
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  -- 046: the recommended method's sentence exactly as the set-up wrote it, with the new words and the rest kept (appraisal-core.js REMETHOD)
  if coalesce(r.setup->>'v', '') <> '' and jsonb_typeof(flds->'method'->'text') = 'string' then
    x := btrim(flds->'method'->>'text');
    if x ~ '^I''d recommend a deadline sale, with offers due (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A deadline sale is recommended, ' || substr(x, length('I''d recommend a deadline sale, ') + 1);
    elsif x ~ '^I''d recommend a tender, closing (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A tender is recommended, ' || substr(x, length('I''d recommend a tender, ') + 1);
    elsif x ~ '^I''d recommend an auction (after the [a-z]+ open home|in (week|month) [0-9]+), while the first wave of buyers is at its strongest\.$' then
      x := 'An auction is recommended ' || substr(x, length('I''d recommend an auction ') + 1);
    elsif x ~ '^I''d recommend expressions of interest, closing (after the [a-z]+ open home|in (week|month) [0-9]+), so we can work with the best of the buyers on the terms\.$' then
      x := 'Expressions of interest are recommended, ' || substr(x, length('I''d recommend expressions of interest, ') + 1);
    elsif x = 'I''d recommend selling by negotiation, so buyers can make offers as soon as they are ready.' then
      x := 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.';
    else x := null; end if;
    if x is not null then flds := jsonb_set(flds, '{method,text}', to_jsonb(x)); end if;
    x := null;
  end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- 049: Key documents, frozen as they are now: a standard document by its versioned file on the site, a PDF on the property file by its
  -- path (sealed with the other files), a link as typed. A PDF that is no longer on the file, or can't be shared, is left out and listed.
  for di in 0 .. jsonb_array_length(secs) - 1 loop
    if secs->di->>'type' = 'docs' then
      dz := public.ap_docs_seal(secs->di->'items', r.property_id, p_extras);
      secs := jsonb_set(secs, array[di::text, 'items'], dz->'items');
      paths := paths || (dz->'paths'); left_out := left_out || (dz->'left_out');
    end if;
  end loop;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    -- how it compares: Tim's ticked wording only, and it must pass both checks
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    -- another agency's advertisement is a quote: shown only when it passes both checks, otherwise left out and listed for Tim
    ad := null;
    if btrim(c.ad_text) <> '' then
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- Public monthly figures only, never market_sales.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median, 'lower_quartile', mm.lower_quartile,
          'upper_quartile', mm.upper_quartile, 'sales', mm.sales, 'days_to_sell', mm.days_to_sell, 'bands', mm.bands, 'source', mm.source, 'gathered_at', mm.gathered_at)) order by mm.month), '[]'::jsonb)
        into months from public.market_months mm
       where mm.area = marea and mm.month >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role, 'bytes', a.size_bytes)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;
  -- 041: a header from the library: the byte-for-byte copy made at Send in the appraisal's own folder (ap_clip_copy), frozen by path, so
  -- a later change to the library never changes a sent copy. Not copied: left out, and listed for Tim.
  for x in select distinct s->>'clip' from jsonb_array_elements(secs) s
            where s->>'type' = 'header' and s->>'src' = 'clip' and (s->>'clip') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' loop
    cp := public.ap_clip_copy(r.id, x::uuid);
    if cp is null then
      left_out := left_out || jsonb_build_object('what', 'header', 'why', 'The header clip from your library couldn''t be copied into the appraisal.');
    else
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header',
        'bytes', (select hc.size_bytes from public.header_clips hc where hc.id = x::uuid))));
      paths := paths || jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path');
      if cp->>'still_path' is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', cp->>'still_path'); end if;
    end if;
  end loop;

  -- the mockup's photos: photos on this property's file, not removed, as chosen in the sections
  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  -- Tim's ticked Google reviews, newest first, as they are now: a review that fails either check is left out and listed
  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'reviews') then
    select greatest(1, least(12, coalesce((select (s->>'max')::int from jsonb_array_elements(secs) s where s->>'type' = 'reviews' and (s->>'max') ~ '^[0-9]{1,2}$' limit 1), 6))) into nmax;
    for rv in select * from public.tim_reviews where ticked and removed_at is null and rating between 1 and 5 order by reviewed_on desc, id loop
      exit when jsonb_array_length(reviews) >= nmax;
      if public.appraisal_wording_problem(jsonb_build_array(rv.body, rv.reviewer)) <> '' or public.appraisal_contact_problem(rv.body) then
        left_out := left_out || jsonb_build_object('what', 'review', 'reviewer', rv.reviewer, 'why', 'It mentions a fee or "as is", or holds a link, a phone number or an email.');
        continue;
      end if;
      reviews := reviews || jsonb_strip_nulls(jsonb_build_object('id', rv.id, 'reviewer', rv.reviewer, 'rating', rv.rating, 'reviewed_on', rv.reviewed_on, 'body', nullif(rv.body, ''),
        'url', case when rv.url ~ '^https://[^[:space:]"''<>]+$' then rv.url end, 'ticked', true));
    end loop;
  end if;

  -- ── what the look (038) also draws, frozen as it was at sending ──
  -- the vendor's own figures for the "Yours" column, only beside shown comparables (the live page works them out only then)
  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  -- everything that sold in their suburb in the past year, and in suburbs Tim has joined with it as one (039: appraisal_suburb_sales,
  -- the same function Tim's live page reads through agent_appraisal_suburb_sales, so the sealed copy draws what the live page drew)
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  -- Tim's About and contact as the public saw it at that moment (038 site_profile_public: off stays off), its drawn fields only, and his
  -- picture and About images from the copies made at Send (a picture not copied is left out, and listed for Tim)
  sp := public.site_profile_public();
  if jsonb_typeof(sp) = 'object' then
    for k, v in select e.key, e.value from jsonb_each(case when jsonb_typeof(sp->'about') = 'object' then sp->'about' else '{}'::jsonb end) as e where e.key in ('tim', 'agency') and jsonb_typeof(e.value) = 'object' loop
      img := public.ap_site_copy(r.id, v->>'image_path');
      if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
      elsif coalesce(v->>'image_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your About image', 'why', 'It couldn''t be copied into the appraisal.'); end if;
      about := about || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('heading', public.ap_s(v->'heading'), 'body', public.ap_s(v->'body'), 'image', img)));
    end loop;
    img := public.ap_site_copy(r.id, sp->>'photo_path');
    if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
    elsif coalesce(sp->>'photo_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your profile picture', 'why', 'It couldn''t be copied into the appraisal.'); end if;
    site := jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(sp->'name'), 'licence', public.ap_s(sp->'licence'), 'phone', public.ap_s(sp->'phone'), 'email', public.ap_s(sp->'email'),
      'photo', img, 'about', about,
      'channels', (select coalesce(jsonb_agg(jsonb_build_object('key', ch->>'key', 'value', coalesce(ch->>'value', '')) order by i), '[]'::jsonb)
                     from jsonb_array_elements(case when jsonb_typeof(sp->'channels') = 'array' then sp->'channels' else '[]'::jsonb end) with ordinality as e(ch, i)
                    where jsonb_typeof(ch) = 'object' and ch->>'key' in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal'))));
    extras := extras || jsonb_build_object('site', site);
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 9, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

-- ═══════════════ B. one email to Tim per batch of a vendor's opens ═══════════════
create table public.appraisal_doc_mail (
  id bigint generated always as identity primary key,
  snapshot_id uuid not null references public.appraisal_snapshots(id),
  actor text not null check (length(actor) between 3 and 254),
  open_ids bigint[] not null check (cardinality(open_ids) between 1 and 200),
  claimed_at timestamptz not null default now()
);
create index appraisal_doc_mail_idx on public.appraisal_doc_mail (snapshot_id, actor);
alter table public.appraisal_doc_mail enable row level security;
create policy appraisal_doc_mail_agent_read on public.appraisal_doc_mail for select to authenticated using (public.is_agent());
revoke all on table public.appraisal_doc_mail from public, anon;
revoke insert, update, delete, truncate, trigger, references on table public.appraisal_doc_mail from authenticated;
grant select on table public.appraisal_doc_mail to authenticated;
grant all on table public.appraisal_doc_mail to service_role;
create trigger appraisal_doc_mail_kept before update or delete on public.appraisal_doc_mail for each row execute function public.guard_appraisal_kept();

-- the opens of one person's copy not yet in an email, claimed together once the first of them is at least 10 minutes old (so opens
-- close together go in one email); one claim at a time per person and copy. Returns {opens: [{item, title, at}], address, appraisal_id,
-- version, who} or null when nothing is due.
create function public.appraisal_doc_opens_claim(p_snapshot uuid, p_actor text) returns jsonb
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
    'who', (select r->>'name' from jsonb_array_elements(s.recipients) r where lower(r->>'email') = em limit 1), 'email', em);
end $$;
revoke all on function public.appraisal_doc_opens_claim(uuid, text) from public, anon, authenticated;
grant execute on function public.appraisal_doc_opens_claim(uuid, text) to service_role;
-- every person and copy with opens due an email (Tim's Home sweeps these, so a batch goes even if the vendor has left the page)
create function public.appraisal_doc_opens_due() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('snapshot_id', q.snapshot_id, 'actor', q.actor)), '[]'::jsonb) from (
    select o.snapshot_id, o.actor from public.appraisal_doc_opens o
     where not exists (select 1 from public.appraisal_doc_mail m where m.snapshot_id = o.snapshot_id and m.actor = o.actor and o.id = any(m.open_ids))
     group by o.snapshot_id, o.actor having min(o.at) <= now() - interval '10 minutes' limit 50) q
$$;
revoke all on function public.appraisal_doc_opens_due() from public, anon, authenticated;
grant execute on function public.appraisal_doc_opens_due() to service_role;
-- may the signed-in person ask for their own opens of this copy to be emailed (a vendor who may read it; never Tim)
create function public.vendor_doc_opens_mine(p_snapshot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_snapshot is not null and public.appraisal_vendor_ok(p_snapshot) and not public.is_agent()
$$;
revoke all on function public.vendor_doc_opens_mine(uuid) from public, anon;
grant execute on function public.vendor_doc_opens_mine(uuid) to authenticated;
