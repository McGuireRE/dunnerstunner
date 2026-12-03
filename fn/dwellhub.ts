// The portal's side of the DwellHub connection (migration 056). The deployed entry; the request handling is in dwellhub_handler.ts
// (tested without a network or database). Deployed like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a
// commit, as `dwellhub`. The gateway's JWT verification is OFF, because the daily cron job (056, "dwellhub-sweep") calls it with its
// own secret and no sign-in; the handler itself refuses every other action unless the caller's own token is the agent's
// (agent_dwellhub_ok, asked as them, which checks is_agent()). Browsers on any site but the portal and the onboarding pages are
// refused by CORS. No secret of DwellHub's is in the code or the environment: the tokens live in Supabase Vault (056).
import { admin, corsFor } from "./shared.ts";
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import { makeHandler } from "./dwellhub_handler.ts";

const rpc = async (name: string, args?: Record<string, unknown>) => {
  const { data, error } = await admin().rpc(name, args || {});
  if (error) throw new Error("database");
  return data;
};

Deno.serve(makeHandler({
  corsFor,
  agent: async (authorization) => {
    const uc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } });
    const { data: u, error: ue } = await uc.auth.getUser();
    if (ue || !u?.user?.email) return null;
    const { data, error } = await uc.rpc("agent_dwellhub_ok");   // a quick check (the status reads the whole library)
    if (data !== true) return null;
    return error ? null : u.user.email;
  },
  rpc,
  http: (url, init) => fetch(url, Object.assign({}, init, { signal: AbortSignal.timeout(30000) })),
  random: (n) => crypto.getRandomValues(new Uint8Array(n)),
  sha256: async (text) => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text))),
  cronSecret: async () => { const v = await rpc("dwellhub_cron_secret"); return typeof v === "string" && v.length >= 32 ? v : null; },
  sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
}));
