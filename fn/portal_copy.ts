// The nightly copy's door into the portal (migration 080). The deployed entry; the request handling is in portal_copy_handler.ts (tested
// without a network or database). Deployed like the others: a tiny index.ts imports this file's raw GitHub URL pinned to a commit, as
// `portal-copy`. The gateway's JWT verification is OFF, because its two callers don't sign in as a person: the nightly job proves which
// GitHub repository and workflow it is with GitHub's own signed identity token (no key is stored anywhere), and the morning check calls
// with its own secret. The handler refuses everyone else. No browser ever calls it, so it sends no CORS headers.
import { admin, sendMail, TIM_EMAIL, wrap, fmtDT } from "./shared.ts";
import { makeHandler } from "./portal_copy_handler.ts";

const rpc = async (name: string, args?: Record<string, unknown>) => {
  const { data, error } = await admin().rpc(name, args || {});
  if (error) throw new Error("database");
  return data;
};

Deno.serve(makeHandler({
  rpc,
  keys: async () => {
    const r = await fetch("https://token.actions.githubusercontent.com/.well-known/jwks", { signal: AbortSignal.timeout(10000), redirect: "error" });
    if (!r.ok) throw new Error("keys");
    return (await r.json()).keys;
  },
  now: () => Date.now(),
  random: (n) => crypto.getRandomValues(new Uint8Array(n)),
  links: async (bucket, names) => {
    const { data, error } = await admin().storage.from(bucket).createSignedUrls(names, 3600);
    if (error || !data) throw new Error("storage");
    return data.map((x: any) => ({ name: String(x.path ?? ""), url: x.error ? null : x.signedUrl }));
  },
  cronSecret: async () => { const v = await rpc("copy_cron_secret"); return typeof v === "string" && v.length >= 32 ? v : null; },
  mail: (subject, inner) => sendMail(admin(), null, "copy_watch", { to: TIM_EMAIL, subject, html: wrap(inner) }),
  when: fmtDT,
}));
