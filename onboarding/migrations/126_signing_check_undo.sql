-- Takes 126 off again. The page can stay as it is: it only sends two things more than the database then looks at. No signature is touched.
set local lock_timeout = '5s';
drop trigger signatures_same on public.signatures;
drop function public.guard_signature_same();
drop function public.signed_terms(jsonb);
