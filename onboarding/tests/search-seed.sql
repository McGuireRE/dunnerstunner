-- Fills a throwaway LOCAL copy to about live's size, all made up, to time 114. Never live. How:
--   DB=se_time WITH114=1 SKIP_BASE=1 bash onboarding/tests/search-build.sh && psql -d se_time -f onboarding/tests/search-seed.sql
-- As it is: live's size on 27 December 2026 (120,000 letters of notes and appraisals). With -v k=8 before -f: eight times that.
\set ON_ERROR_STOP 1
\if :{?k}
\else
\set k 1
\endif
begin;
create function pg_temp.w(n int, s int) returns text language sql as $$ select string_agg((array['heat', 'pump', 'garden', 'kitchen', 'sunny', 'section', 'fence', 'tenant', 'builder', 'roof', 'lawn', 'coming', 'back', 'spring', 'thinking', 'about', 'selling', 'their', 'home', 'the', 'and', 'with', 'views', 'over', 'harbour', 'before', 'summer', 'grandchildren', 'quiet', 'street'])[1 + (abs(hashtext(s || '.' || x)) % 30)], ' ' order by x) from generate_series(1, n) x $$;
insert into public.properties (address, stage) select x || ' Example Street, Sampleville', 'appraisal' from generate_series(1, 60) x;
insert into public.properties (address) select '' from generate_series(1, 17);
insert into public.crm_contacts (display_name, first_name, last_name, notes) select 'Jo Sample ' || x, 'Jo', 'Sample ' || x, pg_temp.w(60, x) from generate_series(1, 60) x;
insert into public.crm_contact_methods (contact_id, kind, value) select id, 'mobile', '021 555 0' || lpad((row_number() over ())::text, 3, '0') from public.crm_contacts;
insert into public.crm_property_links (contact_id, property_id, role, is_current) select c.id, p.id, 'owner', true from (select id, row_number() over (order by id) n from public.crm_contacts) c join (select id, row_number() over (order by id) n from public.properties where address <> '') p using (n);
insert into public.property_fact_values (property_id, key, value, display, label, source) select p.id, k.key, to_jsonb(pg_temp.w(6, 3)), pg_temp.w(6, 3), k.label, 'council' from public.properties p cross join public.profile_keys k where p.address <> '';
insert into public.first_visits (id, property_id, notes) select gen_random_uuid(), id, pg_temp.w(120, 4) from public.properties limit 3 * :k;
insert into public.property_rooms (id, property_id, base, label, notes, first_visit_id) select gen_random_uuid(), v.property_id, 'lounge', 'Lounge ' || x, pg_temp.w(25, x), v.id from public.first_visits v, generate_series(1, 10) x;
insert into public.crm_communications (channel, summary, subject, occurred_at) select 'call', pg_temp.w(50, 1000 + x), '', now() - x * interval '1 day' from generate_series(1, 40 * :k) x;
insert into public.crm_communication_links (communication_id, contact_id) select m.id, c.id from (select id, row_number() over (order by id) n from public.crm_communications) m join (select id, row_number() over (order by id) n from public.crm_contacts) c on c.n = 1 + m.n % 60;
insert into public.crm_communication_links (communication_id, property_id) select m.id, c.id from (select id, row_number() over (order by id) n from public.crm_communications) m join (select id, row_number() over (order by id) n from public.properties) c on c.n = 1 + m.n % 60;
insert into public.appraisal_views (property_id, title, address, sections, fields, private_notes) select id, 'Appraisal', address, (select jsonb_agg(case when x % 5 = 0 then jsonb_build_object('type', 'heading', 'text', pg_temp.w(3, x)) else jsonb_build_object('type', 'para', 'text', pg_temp.w(70, x)) end) from generate_series(1, 25) x), '{}', pg_temp.w(20, 9) from public.properties where address <> '' limit 7 * :k;
insert into public.appraisal_comps (appraisal_id, address, suburb, ad_text) select a.id, x || ' Comp Road', 'Sampleville', pg_temp.w(150, x) from public.appraisal_views a, generate_series(1, 5) x;
insert into public.crm_tasks (title, contact_id, due_at) select pg_temp.w(6, x), (select id from public.crm_contacts order by id offset x % 60 limit 1), now() from generate_series(1, 25 * :k) x;
insert into public.lawyers (name, email, source, first_seen, last_seen) select 'Lee Solicitor ' || x, 'l' || x || '@example.com', 'nzls', current_date, current_date from generate_series(1, 167) x;
insert into public.licensees (name, licence_number, source, first_seen, last_seen) select 'Max Agentson ' || x, (20000000 + x)::text, 'rea', current_date, current_date from generate_series(1, 286) x;
insert into public.outreach_batches (batch_key, name, kind, created_by) values ('qz-1', 'Sample letters', 'letter', 'tim');
insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key) select (select id from public.outreach_batches limit 1), x, x || ' Sample Road', 'Sampleville', x || ' sample road' from generate_series(1, 522) x;
insert into public.market_sales (suburb, sold_on, price, address, source, source_ref, ad_text) select 'Sampletown ' || x % 40, current_date - x % 700, 500000 + x, x || ' Sale Street', 'other', 'QZ-' || x, pg_temp.w(120, x) from generate_series(1, 2947) x;
commit; analyze;
