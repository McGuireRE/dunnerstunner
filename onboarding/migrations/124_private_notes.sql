-- 124: Tim's private notes on an agency agreement, kept where only he can read them (Fix now, 31 December 2026).
-- "Private notes (only you see these)" sat in agreements.config, and an owner may read their own agreement's row, so their page was sent the notes. It never showed them.
-- The notes of a talk about a request to cancel had the same trouble: an owner may read their own request's row.
-- NOT applied. Tests: tests/private-notes-rollback.js. Undo: 124_private_notes_undo.sql. Goes live before the page. Needs nothing from 121, 122 or 123, nor they from it.
--
-- New: agreement_notes, one row an agreement, his alone (in the plan's Records map); and a trigger on agreements that keeps his notes out of config for good: a page
--   opened before this still saves them the old way, and they land in the new table.
-- Replaced, checked first: agent_process_cancellation, one assignment fewer. The notes were already in the history (agreement_events), which only he reads.
-- Nothing anybody signed is touched: guard_signed_agreement has always left agent_notes out of what is fixed, because it is no part of the terms. No signature row changes.
set local lock_timeout = '5s';

create table public.agreement_notes (
  agreement_id uuid primary key references public.agreements(id) on delete cascade,
  notes text not null check (length(notes) <= 50000),
  updated_at timestamptz not null default now());
alter table public.agreement_notes enable row level security;
revoke all on public.agreement_notes from public, anon, authenticated;
grant select, insert, update, delete on public.agreement_notes to authenticated;
create policy agreement_notes_agent on public.agreement_notes for all to authenticated using (public.is_agent()) with check (public.is_agent());

create function public.agreement_notes_apart() returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- a new agreement has no row to hang a note on yet, and no page writes one there: his notes start once everyone has signed
  if new.config ? 'agent_notes' then
    if tg_op = 'UPDATE' and btrim(coalesce(new.config->>'agent_notes', '')) <> '' then
      -- an old page shows an empty box even when there is a note, so what it sends goes under the note that is there, never over it
      insert into public.agreement_notes as n (agreement_id, notes) values (new.id, left(new.config->>'agent_notes', 50000))
        on conflict (agreement_id) do update set updated_at = now(), notes = case when btrim(n.notes) = '' or position(n.notes in excluded.notes) > 0 then excluded.notes
          when position(excluded.notes in n.notes) > 0 then n.notes else left(n.notes || E'\n\n' || excluded.notes, 50000) end; end if;
    new.config := new.config - 'agent_notes';
  end if;
  return new;
end $$;
revoke all on function public.agreement_notes_apart() from public, anon, authenticated;
create trigger agreement_notes_apart before insert or update of config on public.agreements for each row execute function public.agreement_notes_apart();
-- any there now go across the same way (there were none on 31 December 2026)
update public.agreements set config = config where config ? 'agent_notes';

do $x$ declare d text; a text := 'outcome = p_outcome, agent_notes = p_notes, processed_at'; begin
  if md5((select prosrc from pg_proc where oid = 'public.agent_process_cancellation(uuid,text,text)'::regprocedure)) <> '13f5c28113924d1b8701c23196df6c40' then
    raise exception 'agent_process_cancellation has changed since 124 was written. Bring its new lines in first'; end if;
  d := pg_get_functiondef('public.agent_process_cancellation(uuid,text,text)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '124: agent_process_cancellation isn''t as expected'; end if;
  execute replace(d, a, 'outcome = p_outcome, processed_at');
  -- the history has every one of these already; if one weren't there, stop rather than lose it (there were none at all on 31 December 2026)
  if exists (select 1 from public.cancellation_requests r where btrim(coalesce(r.agent_notes, '')) <> '' and not exists (select 1 from public.agreement_events e
    where e.agreement_id = r.agreement_id and e.kind in ('cancelled', 'cancellation_withdrawn') and e.detail->>'notes' = r.agent_notes)) then raise exception '124: a note about a request to cancel isn''t in the history'; end if;
  update public.cancellation_requests set agent_notes = null where agent_notes is not null;
end $x$;
