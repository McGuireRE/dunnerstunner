// The Dunedin Sales Report's public door (migration 068, onboarding/SALES-REPORT-PLAN.md). The deployed entry; the request handling is in
// sales_report_handler.ts (tested without a network, database, storage or email). People who ask for the report have no account, so this
// function is deployed with the gateway's JWT verification OFF, like offer-public: the database functions it calls (report_public_*) can
// only be run by the service role, and they check the form stamp, the limits, the person's own link and every field.
// Deployed like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a commit, as `sales-report`.
// Email: the one sender (shared.ts sendMail, logged in email_log): the person's link, and Tim's one email when someone asks him to call
// (to the email on his profile, read from site_profile at run time).
// Texts (071): the Texting engine (texts.ts), with the secrets MESSAGENET_API_KEY, MESSAGENET_API_SECRET and MESSAGENET_BASE set by
// Tim in Supabase. Every text is logged in text_log through text_log_queue and text_log_result.
import { admin, corsFor, sendMail } from "./shared.ts";
import { makeHandler } from "./sales_report_handler.ts";
import { confirmReplies, readReplies, readReplyPage, sendText, sendTexts, textsReady, type TextClient } from "./texts.ts";

const textClient: TextClient = {
  env: (name) => Deno.env.get(name),
  db: {
    queue: async (row) => { const { data, error } = await admin().rpc("text_log_queue", { p: row }); if (error) throw new Error(error.message); return data as string; },
    result: async (id, providerId, err, unknown) => { const { error } = await admin().rpc("text_log_result", { p_id: id, p_provider: providerId, p_error: err, p_unknown: unknown === true }); if (error) throw new Error(error.message); },
  },
};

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
  // (078) only where the runtime can carry work on after the answer (EdgeRuntime.waitUntil); otherwise the handler waits for it
  ...(((globalThis as any).EdgeRuntime && typeof (globalThis as any).EdgeRuntime.waitUntil === "function") ? { background: (work: Promise<unknown>) => (globalThis as any).EdgeRuntime.waitUntil(work) } : {}),
  texts: {
    ready: () => textsReady(textClient.env),
    send: (m) => sendText(textClient, m),
    sendMany: (ms) => sendTexts(textClient, ms),   // (second review) the daily run: up to 100 in one POST
    replies: () => readReplies(textClient),
    replyPage: () => readReplyPage(textClient),   // (second review) page after page
    confirm: (ids) => confirmReplies(textClient, ids),
  },
}));
