-- 090: honest wording for sale texts (Tim, 25 December 2026: a sale is known "once the sale is published", "not the moment it sells"; "Build it",
-- 9:06am NZDT). NOT applied. Written and tested on the local stand-in only (tests/sale-wording-rollback.js, sale-wording-practice.sql). The
-- brief: SALE-WORDING-PLAN.md. 090 is a holding number: other jobs are building at once.
--
-- Changed, everything else word for word from 078 but the lines marked "-- 090" (create or replace keeps owner, grants, volatility and
-- search_path):
--   report_text_sales   "Sale published in Roslyn: 12 Sample Street, sold 14 December." or "3 sales published in Roslyn: ...", each named home
--                       with its sold date (the row's own, element 3), and its year when it isn't this year's. Still at most 306 plain
--                       characters: a home is dropped first, then the date, then the last address. Still never a price.
--   report_texts_ask    the heading, the line and the button, and one new key, note: the small line under them. The consent words
--                       and the call's words are the same.
-- No new function, table, column, trigger, policy or grant.
--
-- Half-way states: today's pages ignore the new key and show the new words; the new pages on today's functions show the small line from their
-- own words. Undo: the pages back first, then the two functions again from 078_text_signup.sql, as they stand there.

create or replace function public.report_text_sales(p_entries text[], p_sales jsonb, p_link text) returns text language plpgsql stable set search_path = public as $$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; ad text[] := '{}';
  d date; sold text[] := '{}';   -- 090
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
  for i in 0 .. least(n, 2) - 1 loop
    ad := ad || left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090
    sold := sold || coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');   -- 090
  end loop;
  foreach k in array case when n = 1 then array[1, -1, 0] else array[2, 1, -1, 0] end loop   -- 090: two homes, one, one without its date (-1), none
    t := case when n = 1 then 'Sale' else n || ' sales' end || ' published in ' || en || case when k = 0 then '.' else ': ' || ad[1] || case when k > 0 then sold[1] else '' end   -- 090
      || case when k = 2 then '; ' || ad[2] || sold[2] else '' end || case when n > abs(k) then ' and ' || (n - abs(k)) || ' more.' else '.' end end;   -- 090
    exit when length(t || tail) <= 306;
  end loop;
  return t || tail;
end $$;

create or replace function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'A short text when a sale is published in the suburbs you choose, with a link to see the home and its price.',   -- 090
    'note', 'Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 090
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;
