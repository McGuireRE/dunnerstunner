// What LockedOn tells the portal, called by Tim's Zaps (onboarding/PIPELINE-PLAN.md, part A2): the deployed entry. The request handling, and the
// fields each Zap sends, are in lockedon_feed_handler.ts (tested without a network or database); the matching is lockedon_feed in migration 101.
// Deployed as "lockedon-feed" like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a commit. JWT verification is off for
// the gateway, because a Zap has no sign-in: the database checks the secret in the x-lockedon-secret header before anything else is looked at,
// and until it says the secret is right every answer is 401. An empty message is how it is asked: it looks at the secret first, then says
// "fields", and keeps nothing.
// It sends nothing to anyone and writes nothing back to LockedOn.
import { admin } from "./shared.ts";
import { makeHandler } from "./lockedon_feed_handler.ts";

const ask = async (secret: string, message: Record<string, unknown>) => await admin().rpc("lockedon_feed", { p_secret: secret, p: message }) as any;
Deno.serve(makeHandler({ known: async (secret) => { const { data, error } = await ask(secret, {}); return !error && data?.refused === "fields"; }, save: ask }));
