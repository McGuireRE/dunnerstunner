// Area reports' public door (migration 086, onboarding/AREA-REPORTS-PLAN.md). The deployed entry; the request handling is in
// area_report_handler.ts (tested without a network, database, storage or email). The person a report was made for has no account, so this
// function is deployed with the gateway's JWT verification OFF, like sales-report: the database functions it calls (area_report_public_*) can
// only be run by the service role, and they check the link's code and the limits.
// Deployed like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a commit, as `area-report`.
// Email: the one sender (shared.ts sendMail, logged in email_log), kind area_report_visit, to Tim only, once a visit. Nothing is ever sent
// to the person: Tim sends the link himself.
import { admin, corsFor, sendMail } from "./shared.ts";
import { makeHandler } from "./area_report_handler.ts";

const rt = (globalThis as any).EdgeRuntime;
Deno.serve(makeHandler({
  cors: corsFor,   // only the onboarding site (packages.dunnerstunner.co.nz) and the portal (portal.dunnerstunner.co.nz) call this
  rpc: async (fn, args) => { const { data, error } = await admin().rpc(fn, args); return { data, error: error ? { message: error.message } : null }; },
  sign: async (bucket, paths, seconds) => {
    const { data, error } = await admin().storage.from(bucket).createSignedUrls(paths, seconds);
    const out: Record<string, string> = {};
    if (!error && data) for (const x of data as any[]) if (x && x.path && x.signedUrl && !x.error) out[x.path] = x.signedUrl;
    return out;
  },
  mail: async (kind, msg) => { await sendMail(admin(), null, kind, msg); },
  ...(rt && typeof rt.waitUntil === "function" ? { background: (work: Promise<unknown>) => rt.waitUntil(work) } : {}),
}));
