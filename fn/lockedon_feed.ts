// What LockedOn tells the portal, called by Tim's Zaps (onboarding/PIPELINE-PLAN.md, part A2): the deployed entry. The request handling, and the
// fields each Zap sends, are in lockedon_feed_handler.ts (tested without a network or database); the matching is lockedon_feed in migration 082.
// Deployed as "lockedon-feed" like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a commit. JWT verification is off for
// the gateway, because a Zap has no sign-in: the database checks the secret in the x-lockedon-secret header before anything else.
// It sends nothing to anyone and writes nothing back to LockedOn.
import { admin } from "./shared.ts";
import { makeHandler } from "./lockedon_feed_handler.ts";

Deno.serve(makeHandler({ save: async (secret, message) => await admin().rpc("lockedon_feed", { p_secret: secret, p: message }) as any }));
