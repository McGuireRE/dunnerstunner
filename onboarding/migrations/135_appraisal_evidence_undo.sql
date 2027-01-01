-- Takes 135 off again, and puts 037's guard back as it was. The page before this one goes back first (today's asks for two functions that go with this).
-- A link already on an agreement stays, signed or not. The day beside it (config.apprOn) comes off one nobody has signed, as nothing keeps it right any more; a signed one
-- keeps it, with the rest of its terms, and it means nothing to the older page or PDF.
set local lock_timeout = '5s';
drop trigger appraisal_mail_follow on public.appraisal_mail;
drop function public.appraisal_link_follows();
drop function public.agent_agreement_appraisal(uuid);
drop function public.agreement_appraisal_for(uuid);
create or replace function public.guard_agreement_appr_link() returns trigger
language plpgsql security definer set search_path = public as $$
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
end $$;
drop function public.appraisal_reached(uuid);
drop function public.appraisal_link_on(text);
drop function public.appraisal_link_of(uuid, int);
update public.agreements g set config = g.config - 'apprOn' where g.config ? 'apprOn' and g.status in ('draft', 'sent', 'parked') and not exists (select 1 from public.agreement_people p where p.agreement_id = g.id and p.signed_at is not null);
-- last, on purpose: put back any sooner, the line above would copy every old draft's title, owners and answers over what the home's file has since had put right
do $x$ declare d text := pg_get_functiondef('public.agreement_after()'::regprocedure); a text := $a$  if tg_op = 'UPDATE' and new.config is distinct from old.config and (new.config - '{appr,apprUrl,apprOn}'::text[]) is not distinct from (old.config - '{appr,apprUrl,apprOn}'::text[])
     and row(new.property_id, new.status, new.address, new.answers) is not distinct from row(old.property_id, old.status, old.address, old.answers) then return new; end if;   -- only the appraisal's link moved (135): nothing else was said on the agreement, so the home's file keeps what it has
$a$; b text := $b$$b$; begin
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> '9fc919656afb9193d2b1cd5b4430e9e0' then raise exception 'agreement_after has changed since 135 was written. Bring its new lines in first'; end if;
  execute replace(d, a, b);
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> 'f6b153715727784e5d52e2445693536c' then raise exception '135 undo: agreement_after did not come out as written'; end if;
end $x$;
