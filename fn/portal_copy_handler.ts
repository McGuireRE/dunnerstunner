// The portal-copy edge function's request handling (fn/portal_copy.ts is the deployed entry; migration 080). Tested by
// onboarding/tests/portal-copy-fn.test.js with fakes.
//
// Actions (POST, JSON):
//   open    the job says it is starting. A copy gets a one-time password for the read-only role portal_copy; a test restore gets nothing.
//   links   one-hour links to uploaded files, for a copy that is running now.
//   finish  the job says how it went. This shuts the role again.
//   watch   the morning check's email to Tim, by its own secret.
// The first three need GitHub's signed identity token, and it must be from the one private repository, its main branch, and the
// workflow that does that kind of run, started by its schedule or by hand. Every refusal says the same thing.
export const AUDIENCE = "dunnerstunner-portal-copy";
export const ISSUER = "https://token.actions.githubusercontent.com";
export const REPO = { name: "McGuireRE/dunnerstunner-copy", id: "1510528777", owner: "192574038" };
export const FLOWS: Record<string, "copy" | "test"> = { "nightly.yml": "copy", "test-restore.yml": "test" };
export const MAX_LINKS = 200;

type Deps = {
  rpc: (name: string, args?: Record<string, unknown>) => Promise<any>;
  keys: () => Promise<any[]>;                       // GitHub's public signing keys
  now: () => number;
  random: (bytes: number) => Uint8Array;
  links: (bucket: string, names: string[]) => Promise<{ name: string; url: string | null }[]>;
  cronSecret: () => Promise<string | null>;
  mail: (subject: string, inner: string) => Promise<unknown>;
  when: (iso: string) => string;
};
type Run = { kind: "copy" | "test"; run: number; attempt: number };

const enc = new TextEncoder();
const b64 = (b: Uint8Array) => { let s = ""; for (const x of b) s += String.fromCharCode(x); return btoa(s); };
const unb64url = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - s.length % 4) % 4)), (c) => c.charCodeAt(0));
const same = (a: string, b: string) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

// what PostgreSQL keeps instead of a password (RFC 5803), so the password itself never reaches the database or its logs
export async function scramVerifier(password: string, salt: Uint8Array): Promise<string> {
  const hmac = async (key: Uint8Array, text: string) => new Uint8Array(await crypto.subtle.sign("HMAC",
    await crypto.subtle.importKey("raw", key as BufferSource, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]), enc.encode(text)));
  const base = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
  const salted = new Uint8Array(await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: salt as BufferSource, iterations: 4096 }, base, 256));
  const stored = new Uint8Array(await crypto.subtle.digest("SHA-256", await hmac(salted, "Client Key") as BufferSource));
  return `SCRAM-SHA-256$4096:${b64(salt)}$${b64(stored)}:${b64(await hmac(salted, "Server Key"))}`;
}

export function makeHandler(d: Deps) {
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
  const refuse = () => json({ error: "Not allowed" }, 403);
  let keys: any[] | null = null, keysAt = 0;
  const keyFor = async (kid: string) => {
    const find = () => (keys || []).find((k) => k && k.kid === kid && k.kty === "RSA");
    // GitHub changes its keys now and then: look again for one not known here, at most once a minute
    if ((!find() || d.now() - keysAt > 3600000) && (!keys || d.now() - keysAt > 60000)) { keys = await d.keys(); keysAt = d.now(); }
    return find();
  };

  // whose run is this? null unless every part is right
  const who = async (token: unknown): Promise<Run | null> => {
    try {
      if (typeof token !== "string" || token.length > 8000) return null;
      const p = token.split("."); if (p.length !== 3) return null;
      const dec = (s: string) => JSON.parse(new TextDecoder().decode(unb64url(s)));
      const head = dec(p[0]), c = dec(p[1]);
      if (head.alg !== "RS256" || typeof head.kid !== "string") return null;
      const jwk = await keyFor(head.kid); if (!jwk) return null;
      const key = await crypto.subtle.importKey("jwk", { kty: "RSA", n: jwk.n, e: jwk.e, alg: "RS256", ext: true }, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
      if (!await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, unb64url(p[2]), enc.encode(p[0] + "." + p[1]))) return null;
      const now = d.now() / 1000;
      if (c.iss !== ISSUER || c.aud !== AUDIENCE) return null;
      if (!(typeof c.exp === "number" && c.exp > now - 30) || !(typeof c.iat === "number" && c.iat < now + 60 && c.iat > now - 900) || (c.nbf !== undefined && !(c.nbf < now + 60))) return null;
      if (String(c.repository_id) !== REPO.id || String(c.repository_owner_id) !== REPO.owner || c.repository_visibility !== "private") return null;
      if (c.ref !== "refs/heads/main" || c.ref_type !== "branch" || !["schedule", "workflow_dispatch"].includes(c.event_name)) return null;
      const m = /^([^/]+\/[^/]+)\/\.github\/workflows\/([a-z-]+\.yml)@refs\/heads\/main$/.exec(String(c.workflow_ref));
      if (!m || m[1].toLowerCase() !== REPO.name.toLowerCase() || !Object.hasOwn(FLOWS, m[2])) return null;
      const run = Number(c.run_id), attempt = Number(c.run_attempt);
      if (!Number.isSafeInteger(run) || run < 1 || !Number.isSafeInteger(attempt) || attempt < 1) return null;
      return { kind: FLOWS[m[2]], run, attempt };
    } catch (_) { return null; }
  };
  const args = (r: Run) => ({ p_kind: r.kind, p_run: r.run, p_attempt: r.attempt });

  const open = async (r: Run) => {
    if (r.kind === "test") { await d.rpc("copy_open", { ...args(r), p_verifier: null }); return json({ ok: true, kind: r.kind }); }
    const password = b64(d.random(33)).replace(/\+/g, "-").replace(/\//g, "_");
    await d.rpc("copy_open", { ...args(r), p_verifier: await scramVerifier(password, d.random(16)) });
    return json({ ok: true, kind: r.kind, user: "portal_copy", password });
  };
  const links = async (r: Run, b: any) => {
    const names = b.names;
    if (r.kind !== "copy" || typeof b.bucket !== "string" || !/^[a-z0-9-]{1,63}$/.test(b.bucket) || !Array.isArray(names) || !names.length || names.length > MAX_LINKS
      || names.some((n: unknown) => typeof n !== "string" || !n || n.length > 1024)) return json({ error: "Bad request" }, 400);
    if (await d.rpc("copy_running", args(r)) !== true) return refuse();
    return json({ ok: true, links: await d.links(b.bucket, names) });
  };
  const finish = async (r: Run, b: any) => {
    const x = b.detail && typeof b.detail === "object" && !Array.isArray(b.detail) ? b.detail : {};
    if (typeof b.ok !== "boolean" || JSON.stringify(x).length > 3500) return json({ error: "Bad request" }, 400);
    await d.rpc("copy_finish", { ...args(r), p_ok: b.ok, p_keeper_ok: typeof b.keeper_ok === "boolean" ? b.keeper_ok : null, p_detail: x });
    return json({ ok: true });
  };

  const LINES: Record<string, (at: string) => string> = {
    copy: (at) => `Last night's copy of the portal didn't finish, or had a problem with some files. The last good copy is from ${at}.`,
    test: (at) => at ? `The monthly test restore of the portal's copy didn't pass, or is overdue. The last one that passed was ${at}.` : "The monthly test restore of the portal's copy hasn't passed yet.",
    keeper: (at) => `Last night's copy worked (${at}), but the clean-up that keeps the older copies locked in Auckland has stopped.`,
  };
  const watch = async () => {
    const due = await d.rpc("copy_mail_claim") as { id: string; kind: string; last_good_at: string | null }[];
    if (!due.length) return json({ ok: true, sent: 0 });
    const lines = due.map((a) => `<p>${LINES[a.kind](a.last_good_at ? d.when(a.last_good_at) : "")}</p>`).join("");
    try {
      await d.mail(due.some((a) => a.kind === "copy") ? "Last night's copy of the portal needs a look" : "The portal's nightly copy needs a look",
        `<p>Hi Tim</p>${lines}<p>Older copies are kept until it is fixed. Tell Claude: "check the nightly copy".</p>`);
    } catch (e) { await d.rpc("copy_mail_undo", { p_ids: due.map((a) => a.id) }); throw e; }
    return json({ ok: true, sent: due.length });
  };

  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json({ error: "Not allowed" }, 405);
    let b: any; try { const t = await req.text(); if (t.length > 300000) return json({ error: "Bad request" }, 413); b = JSON.parse(t); } catch (_) { return json({ error: "Bad request" }, 400); }
    if (!b || typeof b !== "object") return json({ error: "Bad request" }, 400);
    try {
      if (b.action === "watch") {
        const s = await d.cronSecret();
        return s && typeof b.secret === "string" && same(b.secret, s) ? await watch() : refuse();
      }
      const act = ({ open, links, finish } as Record<string, (r: Run, b: any) => Promise<Response>>)[String(b.action)];
      if (!act || !["open", "links", "finish"].includes(String(b.action))) return json({ error: "Bad request" }, 400);
      const r = await who(b.token);
      return r ? await act(r, b) : refuse();
    } catch (e) {
      console.error("portal-copy", String(b.action).slice(0, 20), e instanceof Error ? e.message : "error");
      return json({ error: "It didn't work" }, 500);
    }
  };
}
