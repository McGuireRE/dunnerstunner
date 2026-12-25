-- The real join of two files for one home (097, agent_home_double_join) with photos in an order on both, once 082 is on. LOCAL copy only: a
-- copy of dj_tpl (tests/data-care-build.sh) with 096, 097 and 082's section 3 up to vendor_repo_list on it (that side has no
-- appraisal_media, so the rest of 082 can't go there; tests/photos-rollback.sql checks it, and the guard's own part of a join, on
-- photos-standin.sql). It says true four times and "joined"; nothing is kept. Invented rows only.
begin;
do $t$ declare f1 uuid; f2 uuid; a uuid[] := '{}'; b uuid[] := '{}'; p uuid; dr uuid; j jsonb; l uuid[]; ag text; begin
 insert into public.agents (email) values ('rb-j@example.com') on conflict do nothing;
 perform set_config('request.jwt.claims','{"email":"rb-j@example.com","role":"authenticated","sub":"00000000-0000-4000-8000-0000000000e4"}',true);
 insert into public.properties (address) values ('16 Rbjn Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('16 Rbjn Rd, Rbvale, Dunedin') returning id into f2;
 for i in 1..3 loop
  insert into public.property_documents (property_id,kind,name,path,bucket,source,created_by,taken_at) values (f1,'Photo','a','properties/'||f1||'/photos/a'||i||'.jpg','property-files','uploaded','rb-j@example.com',now()-i*interval '1 day') returning id into p; a:=a||p;
  insert into public.property_documents (property_id,kind,name,path,bucket,source,created_by,taken_at) values (f2,'Photo','b','properties/'||f2||'/photos/b'||i||'.jpg','property-files','uploaded','rb-j@example.com',now()-i*interval '1 day') returning id into p; b:=b||p; end loop;
 insert into public.appraisal_views (property_id,address,title,setup) values (f2,'16 Rbjn Rd','RB',jsonb_build_object('v',1,'home',jsonb_build_object('photos',jsonb_build_array(b[1],b[3])))) returning id into dr;
 perform public.agent_photo_order_save(f1,array[a[2],a[1],a[3]]); perform public.agent_photo_order_save(f2,array[b[1],b[3],b[2]]);
 j:=public.agent_double_get('home',f1,f2); j:=public.agent_home_double_join(f1,f2,j->>'seen');
 select array_agg(h.id order by h.n) into l from public.home_photo_order(f1) h;
 raise notice 'join %, order right %', j->>'state', l=array[a[2],a[1],a[3],b[1],b[3],b[2]];
 update public.appraisal_views set setup=setup||'{"x":1}' where id=dr;
 raise notice 'moved draft keeps its order %, is on kept home %', (select setup->'home'->'photos' from public.appraisal_views where id=dr)=jsonb_build_array(b[1],b[3]), (select property_id=f1 from public.appraisal_views where id=dr);
 perform public.agent_photo_order_save(f1,array[b[3],a[1],b[1]]);
 raise notice 'then ordered together, draft follows %', (select setup->'home'->'photos' from public.appraisal_views where id=dr)=jsonb_build_array(b[3],b[1]);
end $t$; rollback;
