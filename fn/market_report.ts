// The Dunedin market report's public door (migration 140, onboarding/MARKET-REPORT-PLAN.md). The deployed entry; the request handling is in
// market_report_handler.ts. Readers have no account, so it is deployed as `market-report` with the gateway's JWT verification OFF, like
// sales-report: the database functions it calls can only be run by the service role, and check the link's code and the limits.
// Email: the one sender (shared.ts sendMail, logged in email_log), to Tim only.
import { admin, corsFor, sendMail } from "./shared.ts";
import { makeHandler } from "./market_report_handler.ts";

Deno.serve(makeHandler({
  cors: corsFor,
  rpc: async (fn, args) => { const { data, error } = await admin().rpc(fn, args); return { data, error: error ? { message: error.message } : null }; },
  mail: async (kind, msg) => { await sendMail(admin(), null, kind, msg); },
}));
