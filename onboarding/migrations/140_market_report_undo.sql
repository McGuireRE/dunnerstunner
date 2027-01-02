-- Undo of 140 (the Dunedin market report). Take the page and the market-report function away first. Tim's commentary goes with the tables:
-- copy market_report_notes out first if he wants his words kept. People and leads made by "Ask Tim to call me" are ordinary ones and stay.
drop function public.agent_market_report_link(text), public.agent_market_report_show(text, text), public.agent_market_report_note(text, text, text), public.agent_market_report(),
  public.market_report_public_ok(text), public.market_report_public_open(text, text),
  public.market_report_public_part(text, text, text), public.market_report_public_on(), public.market_report_page(), public.market_report_fresh(), public.market_report_figures(), public.market_report_window();
drop table public.market_report_cache, public.market_report_notes, public.market_report;
drop function public.market_report_new_code();
