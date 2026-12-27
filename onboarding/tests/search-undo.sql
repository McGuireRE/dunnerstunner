-- Undo for migration 114 (one search bar): drops the five functions it made. It made nothing else and changed nothing, so nothing else goes back.
begin;
drop function if exists public.agent_search(text, jsonb);
drop function if exists public.search_rows();
drop function if exists public.search_snip(text, text[]);
drop function if exists public.search_walk(jsonb);
drop function if exists public.search_words(text);
commit;
