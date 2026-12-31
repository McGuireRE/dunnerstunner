-- 126: what someone signs is what the agreement says at that moment (Tim, 31 December 2026: "yes to all 3", to "shall I build the final check that what
-- someone signs matches the agreement at that moment?").
-- The page reads the agreement again just before a signature goes on it. A second or two then passes while the signature is saved, and a change made in that
-- time, on another phone or on Tim's device, went unnoticed: the signed copy said one thing and the agreement another. Now the database compares the two as
-- the signature lands. Both ways of signing (vendor_sign and agent_sign_in_person, neither of them changed) already hold the agreement still while they
-- work, and this holds its people still as well, so neither can move between this look and the signature. A signature made by tapping (119) is put together by the database itself, and has its own
-- check. Nothing already signed is read or changed, and only new signatures of clients are looked at.
-- The page goes live FIRST: this asks for two things an older page doesn't send (the address, and the answer about legal advice).
-- Undo: 126_signing_check_undo.sql.

set local lock_timeout = '5s';   -- never queue behind a long piece of work, with signers queuing behind this

-- the terms or the answers with what means nothing taken out: an empty box is the same as no box, a name beginning with _ is how far someone has got, and
-- Tim's private notes (124) are no part of an agreement. Everything else must be exactly the same
create function public.signed_terms(j jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) from jsonb_each(case when jsonb_typeof(j) = 'object' then j else '{}'::jsonb end) e(k, v)
   where left(e.k, 1) <> '_' and e.k <> 'agent_notes' and e.v not in ('null'::jsonb, '""'::jsonb, '[]'::jsonb, '{}'::jsonb) $$;

create function public.guard_signature_same() returns trigger language plpgsql security definer set search_path = public as $$
declare ag public.agreements; s jsonb := new.snapshot; who jsonb; said jsonb;
begin
  if new.signer_role is distinct from 'client' or s ? 'tap' then return new; end if;   -- 'tap': only 119's own page can say so (signatures_tapped refuses it from any other)
  if jsonb_typeof(s->'address') is distinct from 'string' or jsonb_typeof(s->'legal_choice') is distinct from 'string' or jsonb_typeof(s->'people') is distinct from 'array' then
    raise exception 'This page is out of date, so nothing was signed. Close it, open the agreement again, then sign.' using hint = 'signing_page_old'; end if;
  select * into ag from public.agreements where id = new.agreement_id;
  perform 1 from public.agreement_people where agreement_id = new.agreement_id order by id for no key update;   -- a name being changed at this moment: waited for, then seen
  select coalesce(jsonb_agg(x order by x), '[]'::jsonb) into who from (select jsonb_build_array(btrim(coalesce(p.legal_name, '')), lower(btrim(coalesce(p.email, '')))) x
    from public.agreement_people p where p.agreement_id = new.agreement_id) w where x <> '["", ""]'::jsonb;
  select coalesce(jsonb_agg(x order by x), '[]'::jsonb) into said from (select jsonb_build_array(btrim(coalesce(p->>'legal_name', '')), lower(btrim(coalesce(p->>'email', '')))) x
    from jsonb_array_elements(s->'people') p) w where x <> '["", ""]'::jsonb;
  if ag.id is null or btrim(s->>'address') is distinct from btrim(coalesce(ag.address, '')) or s->>'legal_choice' is distinct from coalesce(ag.legal->>'choice', '')
     or public.signed_terms(s->'config') is distinct from public.signed_terms(ag.config) or public.signed_terms(s->'answers') is distinct from public.signed_terms(ag.answers)
     or who is distinct from said or btrim(coalesce(s->'signer'->>'name', '')) is distinct from btrim(coalesce(new.signer_name, '')) then
    raise exception 'This agreement changed just now, so nothing was signed. Read it again, then sign.' using hint = 'agreement_moved'; end if;
  return new;
end $$;
revoke execute on function public.signed_terms(jsonb) from public, anon, authenticated;
revoke execute on function public.guard_signature_same() from public, anon, authenticated;
create trigger signatures_same before insert on public.signatures for each row execute function public.guard_signature_same();
