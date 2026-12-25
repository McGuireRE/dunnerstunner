// The calendar link of Your campaign (migration 086, CAMPAIGN-PAGE-PLAN.md section 5). The deployed entry; the request handling is in
// campaign_calendar_handler.ts (tested without a network or database). Deployed like the others: a tiny index.ts imports this file's raw
// GitHub URL pinned to a commit, as `campaign-calendar`. The gateway's JWT verification is OFF, because a calendar app (Google, Apple,
// Outlook) fetches the address with no sign-in: the long random key in the address is what lets it in, and campaign_calendar_read, which
// only the service role can call, decides what it opens.
import { admin } from "./shared.ts";
import { makeHandler } from "./campaign_calendar_handler.ts";

Deno.serve(makeHandler({
  read: async (key) => {
    const { data, error } = await admin().rpc("campaign_calendar_read", { p_key: key });
    if (error) throw new Error("database");   // never the database's own words
    return data;
  },
  now: () => Date.now(),
}));
