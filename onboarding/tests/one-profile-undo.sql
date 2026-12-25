-- The undo of 105 and 106, once the old page is back. Keeps the columns, home_looks and its line in double_known, the bucket, its policies and files,
-- so nothing Tim picked or filed is lost, and both files can be applied again after it (tried on the local copy, 25 December 2026).
drop trigger if exists guard_photo_video on public.property_documents; drop trigger if exists person_card_look on public.crm_contacts;
do $$ declare f record; begin for f in select p.oid::regprocedure s from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_person_signups','agent_person_lead','property_people_all','agent_home_profile','agent_home_cards','agent_profile_kept',
 'guard_photo_video','agent_photo_video','person_card_look','pic_json','pic_clip_json','home_pic_fits','home_pics','person_pic_homes','person_circle','person_pics','agent_profile_pics','agent_profile_picture','agent_profile_circles') loop execute 'drop function ' || f.s; end loop; end $$;
