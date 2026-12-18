// The Dunedin Sales Report's public door (migration 068, onboarding/SALES-REPORT-PLAN.md). The deployed entry; the request handling is in
// sales_report_handler.ts (tested without a network, database, storage or email). People who ask for the report have no account, so this
// function is deployed with the gateway's JWT verification OFF, like offer-public: the database functions it calls (report_public_*) can
// only be run by the service role, and they check the form stamp, the limits, the person's own link and every field.
// Deployed like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a commit, as `sales-report`.
// Email: the one sender (shared.ts sendMail, logged in email_log): the person's link, and Tim's one email when someone asks him to call
// (to the email on his profile, read from site_profile at run time).
import { admin, corsFor, sendMail } from "./shared.ts";
import { makeHandler } from "./sales_report_handler.ts";

Deno.serve(makeHandler({
  cors: corsFor,   // only the onboarding site (packages.dunnerstunner.co.nz) and the portal (portal.dunnerstunner.co.nz) call this
  rpc: async (fn, args) => { const { data, error } = await admin().rpc(fn, args); return { data, error: error ? { message: error.message } : null }; },
  sign: async (bucket, paths, seconds) => {
    const { data, error } = await admin().storage.from(bucket).createSignedUrls(paths, seconds);
    if (error || !data) return {};
    const out: Record<string, string> = {};
    for (const x of data as any[]) if (x && x.path && x.signedUrl && !x.error) out[x.path] = x.signedUrl;
    return out;
  },
  mail: async (kind, msg) => { await sendMail(admin(), null, kind, msg); },
}));
