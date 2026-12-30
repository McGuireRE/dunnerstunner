// Migration 124 on the local stand-in: the rollback test, then 124 and its undo for real, on a copy. Needs local PostgreSQL with the template the signing tests use:
//   node onboarding/tests/private-notes-local.js [template, sl_tpl]
// The stand-in has no requests to cancel, so they are added first, as live has them (read 31 December 2026).
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), T = process.argv[2] || 'sl_tpl', DB = 'pn_local', M = f => fs.readFileSync(path.join(__dirname, '..', 'migrations', f), 'utf8');
const sh = (a, input) => execFileSync('runuser', ['-u', 'postgres', '--', ...a], { input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }), q = (s, ...x) => sh(['psql', '-d', DB, '-qAt', '-v', 'ON_ERROR_STOP=1', ...x, '-f', '-'], s).trim();
const need = (ok, what) => { if (!ok) { console.log('WRONG: ' + what); process.exitCode = 1; } };
const STAND = `create table public.cancellation_requests (id uuid primary key default gen_random_uuid(), agreement_id uuid not null references public.agreements(id) on delete cascade, person_id uuid not null references public.agreement_people(id) on delete cascade,
  requested_by text not null, reasons text, phone text, acks jsonb not null, user_agent text, requested_at timestamptz not null default now(), within_cooling_off boolean not null, status text not null default 'requested', agent_notes text, processed_at timestamptz, processed_by text, outcome text);
alter table public.cancellation_requests enable row level security; grant select, insert, update, delete on public.cancellation_requests to authenticated;
create policy cr_select on public.cancellation_requests for select using (public.is_agent() or public.is_party(agreement_id)); create policy cr_agent_update on public.cancellation_requests for update using (public.is_agent()) with check (public.is_agent());
CREATE OR REPLACE FUNCTION public.agent_process_cancellation(rid uuid, p_outcome text, p_notes text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.cancellation_requests;
begin
  if not public.is_agent() then raise exception 'Not allowed'; end if;
  if p_outcome not in ('cancelled','continuing') then raise exception 'Invalid outcome'; end if;
  select * into r from public.cancellation_requests where id = rid;
  if r.id is null or r.status = 'processed' then raise exception 'Request not found or already processed'; end if;
  update public.cancellation_requests set status = 'processed', outcome = p_outcome, agent_notes = p_notes, processed_at = now(), processed_by = auth.jwt()->>'email' where id = rid;
  if p_outcome = 'cancelled' then
    update public.agreements set status = 'cancelled', ended_at = now() where id = r.agreement_id;
    update public.aml_files set retain_until = (now() + interval '5 years')::date where agreement_id = r.agreement_id and retain_until is null;
    perform public.log_event(r.agreement_id, coalesce(auth.jwt()->>'email','agent'), 'cancelled', jsonb_build_object('reason', 'Vendor cancellation request processed', 'within_cooling_off', r.within_cooling_off, 'notes', p_notes));
  else
    perform public.log_event(r.agreement_id, coalesce(auth.jwt()->>'email','agent'), 'cancellation_withdrawn', jsonb_build_object('notes', p_notes));
  end if;
end $function$;`;
try { sh(['dropdb', '--if-exists', DB]); sh(['createdb', '-T', T, DB]);
  const look = `select md5(string_agg(x, '|' order by x)) from (select p.oid::regprocedure::text || md5(p.prosrc) x from pg_proc p where p.pronamespace = 'public'::regnamespace union all select tgrelid::regclass::text || tgname from pg_trigger where not tgisinternal union all select relname from pg_class where relnamespace = 'public'::regnamespace) t`;
  if (q("select to_regclass('public.cancellation_requests') is null") === 't') q(STAND);
  need(q("select md5(prosrc) from pg_proc where proname = 'agent_process_cancellation'") === '13f5c28113924d1b8701c23196df6c40', 'the stand-in\'s function isn\'t live\'s');
  let said = ''; try { q(execFileSync('node', [path.join(__dirname, 'private-notes-rollback.js')], { encoding: 'utf8' })); } catch (e) { said = String(e.stderr); } const m = said.match(/ROLLBACK[^]*?(?=\nCONTEXT|$)/); console.log(m ? m[0] : said); need(/ROLLBACK \d+ checks as expected/.test(said), 'the rollback test');
  const before = q(look), id = q("insert into public.agreements (ref, address, config, status) values ('RB-124', '9 Rbhome Street, Rbvale', '{\"agent_notes\":\"RB mine\",\"flat\":\"1\"}', 'draft') returning id");
  q(M('124_private_notes.sql'), '-1'); need(q(`select config || jsonb_build_object('n', (select notes from public.agreement_notes where agreement_id = '${id}')) from public.agreements where id = '${id}'`) === '{"n": "RB mine", "flat": "1"}', '124 for real');
  q(M('124_private_notes_undo.sql'), '-1'); need(q(look) === before, 'the undo puts every function, trigger and table back'); need(q(`select config from public.agreements where id = '${id}'`) === '{"flat": "1", "agent_notes": "RB mine"}', 'and his notes'); q(M('124_private_notes.sql'), '-1');
} catch (e) { console.log(String(e.stderr || e)); process.exitCode = 1; } finally { try { sh(['dropdb', '--if-exists', DB]); } catch (_) { } }
console.log(process.exitCode ? 'FAILED' : 'PASS');
