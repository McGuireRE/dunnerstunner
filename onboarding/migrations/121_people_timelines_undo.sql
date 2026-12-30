-- Undoes 121. Nothing is lost: it only read. The page notices by itself: the People and Property switch isn't offered, and Timeline is as 108 left it.
set local lock_timeout = '5s';
drop function if exists public.agent_lead_tracks();
