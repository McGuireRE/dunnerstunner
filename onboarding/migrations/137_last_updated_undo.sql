-- Undoes 137. The stamps go with it (only the days things were last touched; nothing else reads them). The page notices by itself: "Last updated" isn't offered.
set local lock_timeout = '5s';
drop function if exists public.agent_lead_updates();
drop trigger if exists lead_worked_on on public.leads;
drop trigger if exists lead_worked_on on public.crm_tasks;
drop trigger if exists lead_worked_on on public.crm_profiles;
drop trigger if exists lead_worked_on on public.lead_people;
drop trigger if exists lead_worked_on on public.properties;
drop trigger if exists lead_worked_on on public.property_timelines;
drop trigger if exists lead_worked_on on public.timeline_steps;
drop function if exists public.lead_worked_on();
drop table if exists public.lead_worked;
