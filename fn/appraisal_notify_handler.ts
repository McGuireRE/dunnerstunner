// The notify function's appraisal emails (LW3 phase E, migration 037). fn/notify.ts hands every request whose type starts "ap_" here.
// Tested by onboarding/tests/appraisal-notify-fn.test.js with fakes for the database and the mail server (nothing is sent).
//
//   ap_send   Tim only. Sends the email Tim reviewed on the appraisal's Send page (appraisal_mail, written by agent_appraisal_send):
//             exactly its subject and words, to exactly its people, with [the appraisal link] made into their button to
//             packages.dunnerstunner.co.nz/onboarding/?appraisal=<the appraisal> (they sign in with the email code). Taken once
//             (queued or failed to sending); the outcome recorded (sent, or failed with the reason). A copy to Tim.
//   ap_doc_open   051: a vendor asks, with their own token, for their opens of a copy to be told: when the first of them not yet emailed is
//             ten minutes old, all of them are claimed together and Tim gets ONE email listing them (subject "<first name> opened
//             <title>"). Never to the vendor; Tim's own opens are never recorded, so never emailed.
//   ap_doc_sweep  051: Tim's Home asks (his token) for every batch that is due, so a batch goes even after the vendor has left the page.
//             052: or the database's five-minute cron job asks, with mode "cron" and the secret only the database and this function know
//             (compared in constant time). Either way each batch is claimed once, so it can never go twice.
//             098: the same list names the people whose changed answers (Your priorities) are due, so the same call claims those too and
//             sends Tim one email for each: the questions changed and where to look, never an answer.
//   ap_event  A vendor's own event (opened, proceeded, plan_built), asked with their own token (appraisal_event_mine): Tim is
//             emailed once (notified_at is taken first, so a second call sends nothing). Only ever to Tim. 070: an 'opened' row is a
//             visit (one per person per appraisal per hour); a later visit (detail.visit > 1) reads "came back to their appraisal".
//   ap_share_mail   092: the emails about sharing, updating and withdrawing a sent appraisal (appraisal_share_mail), one person each. body.ids:
//             up to 30. The person's own token is asked which are theirs to set going (share_mail_mine: Tim any; anyone else only one
//             they made themselves, once). Each is claimed once (share_mail_take), which also refuses one whose share has stopped.
//   ap_code   119: a code for the sign-up page, asked for by the owner it is open for, or by Tim with them beside him (signup_code_claim, on the
//             asker's own token, says who it goes to and refuses the rest). The sign-in service makes the code; it goes in that owner's email and
//             nowhere else: not in the answer, the subject or a log.
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export type ApDeps = {
  json: (body: unknown, status?: number) => Response;
  appUrl: string;                    // the onboarding app (https://packages.dunnerstunner.co.nz/onboarding/)
  portalUrl: string;                 // Tim's portal (https://portal.dunnerstunner.co.nz/)
  timEmail: string;
  MAIL: any;                         // onboarding/src/mail-core.js
  isAgent: (authorization: string) => Promise<boolean>;
  eventMine: (authorization: string, id: number) => Promise<boolean>;
  // the service role's reads and writes
  takeMail: (id: string) => Promise<any | null>;                       // queued or failed to sending, returning the row; null if not
  finishMail: (id: string, ok: boolean, error: string | null) => Promise<boolean>;
  snapshot: (id: string) => Promise<any | null>;
  takeEvent: (id: number) => Promise<any | null>;                       // notified_at set where it was null, returning the row
  send: (kind: string, msg: { to: string | string[]; bcc?: string; subject: string; html: string }) => Promise<void>;
  // 051: whose token this is; may they ask about this copy's opens (vendor_doc_opens_mine); claim a due batch (service role); every due batch
  callerEmail?: (authorization: string) => Promise<string>;
  docMine?: (authorization: string, snapshotId: string) => Promise<boolean>;
  claimDocOpens?: (snapshotId: string, email: string) => Promise<any | null>;
  dueDocOpens?: () => Promise<{ snapshot_id: string; actor: string }[]>;
  // 098: claim one person's changed answers on one copy, when due (appraisal_changes_claim, service role)
  claimChanges?: (snapshotId: string, email: string) => Promise<any | null>;
  // 092: the sharing emails: may this person set it going; claim one with what it says ({skip} when it shouldn't go); record how it went
  shareMailMine?: (authorization: string, id: string) => Promise<boolean>;
  takeShareMail?: (id: string) => Promise<any | null>;
  finishShareMail?: (id: string, ok: boolean, error: string | null) => Promise<boolean>;
  // 119: who an open sign-up page's code goes to ({ email, name, address }, or { error } in the database's own words), and a fresh sign-in code for them
  claimCode?: (authorization: string, openId: string) => Promise<{ email?: string; name?: string; address?: string; error?: string }>;
  makeCode?: (email: string) => Promise<string>;
  // 052: the cron job's secret (appraisal_cron_secret, service role only); "" if it can't be read
  cronSecret?: () => Promise<string>;
};

// 052: equal in constant time: both sides are hashed first, so the comparison always walks 32 bytes whatever was sent
async function sameSecret(given: string, kept: string): Promise<boolean> {
  if (!kept || kept.length < 32 || typeof given !== "string" || !given) return false;
  const enc = new TextEncoder();
  const [a, b] = await Promise.all([crypto.subtle.digest("SHA-256", enc.encode(given)), crypto.subtle.digest("SHA-256", enc.encode(kept))]);
  const x = new Uint8Array(a), y = new Uint8Array(b);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

export function makeAppraisalNotify(d: ApDeps) {
  return async (req: Request, body: any): Promise<Response> => {
    const auth = req.headers.get("Authorization") || "";
    if (body.type === "ap_send") {
      if (!(await d.isAgent(auth).catch(() => false))) return d.json({ error: "Not allowed" }, 403);
      const id = String(body.mail_id || "");
      if (!UUID_RE.test(id)) return d.json({ error: "Bad request" }, 400);
      const m = await d.takeMail(id);
      if (!m) return d.json({ ok: false, error: "This email is already being sent, or has gone." }, 409);
      const s = await d.snapshot(m.snapshot_id);
      if (!s) { await d.finishMail(id, false, "The appraisal copy couldn't be read"); return d.json({ ok: false, error: "The appraisal copy couldn't be read. Nothing went." }, 500); }
      const link = d.appUrl + "?appraisal=" + encodeURIComponent(s.chain_id);
      const html = d.MAIL.toHtml(m.body, link, { token: d.MAIL.APPRAISAL_LINK, label: "Open my appraisal" });
      try { await d.send("appraisal_sent", { to: m.to_addr, bcc: d.timEmail, subject: m.subject, html }); }
      catch (e: any) { await d.finishMail(id, false, String(e?.message || e).slice(0, 500)).catch(() => false); return d.json({ ok: false, error: "It didn't send: " + String(e?.message || e).slice(0, 200) + ". Nothing went. Try again." }); }
      const done = await d.finishMail(id, true, null).catch(() => false);
      if (!done) return d.json({ ok: false, maybe_sent: true, error: "It went, but that couldn't be recorded. Check your sent mail before sending again." });
      return d.json({ ok: true });
    }
    // 051: one email to Tim per batch of a vendor's document opens
    const sendDocBatch = async (b: any) => {
      const n = d.MAIL.appraisalDocNotice({ who: b.who || b.email, address: b.address || "", docs: b.opens || [], portalUrl: d.portalUrl + "appraisals/" + (b.appraisal_id || "") });
      await d.send("appraisal_doc_open", { to: d.timEmail, subject: n.subject, html: d.MAIL.toHtml(n.body) });
    };
    // 098: one email to Tim per batch of a seller's changed answers
    const sendChanges = async (c: any) => {
      const n = d.MAIL.appraisalChangesNotice({ who: c.who || c.email, address: c.address || "", questions: c.questions || [], portalUrl: d.portalUrl + "appraisals/" + (c.appraisal_id || "") });
      await d.send("appraisal_answer_changed", { to: d.timEmail, subject: n.subject, html: d.MAIL.toHtml(n.body) });
    };
    if (body.type === "ap_doc_open") {
      const sid = String(body.snapshot_id || "");
      if (!UUID_RE.test(sid) || !d.docMine || !d.callerEmail || !d.claimDocOpens) return d.json({ error: "Bad request" }, 400);
      if (!(await d.docMine(auth, sid).catch(() => false))) return d.json({ error: "Not allowed" }, 403);
      const em = String(await d.callerEmail(auth).catch(() => "")).toLowerCase();
      if (!em) return d.json({ error: "Not allowed" }, 403);
      const b = await d.claimDocOpens(sid, em);
      if (!b) return d.json({ ok: true, note: "nothing due yet" });
      try { await sendDocBatch(b); } catch (_) { return d.json({ ok: false, note: "Tim wasn't emailed" }); }
      return d.json({ ok: true, sent: (b.opens || []).length });
    }
    if (body.type === "ap_doc_sweep") {
      const allowed = body.mode === "cron"
        ? (!!d.cronSecret && await sameSecret(String(body.secret || ""), String(await d.cronSecret().catch(() => "")) || ""))
        : await d.isAgent(auth).catch(() => false);
      if (!allowed) return d.json({ error: "Not allowed" }, 403);
      if (!d.dueDocOpens || !d.claimDocOpens) return d.json({ error: "Bad request" }, 400);
      let sent = 0;
      for (const x of (await d.dueDocOpens().catch(() => [])).slice(0, 50)) {
        const b = await d.claimDocOpens(x.snapshot_id, x.actor).catch(() => null);
        if (b) try { await sendDocBatch(b); sent++; } catch (_) { }
        const c = d.claimChanges ? await d.claimChanges(x.snapshot_id, x.actor).catch(() => null) : null;
        if (c) try { await sendChanges(c); sent++; } catch (_) { }
      }
      return d.json({ ok: true, sent });
    }
    if (body.type === "ap_share_mail") {
      const ids = [...new Set((Array.isArray(body.ids) ? body.ids : []).map((x: any) => String(x || "")))];
      if (!ids.length || ids.length > 30 || ids.some((x: any) => !UUID_RE.test(x)) || !d.shareMailMine || !d.takeShareMail || !d.finishShareMail) return d.json({ error: "Bad request" }, 400);
      let sent = 0, refused = 0; const failed: { id: string; error: string }[] = [];
      for (const id of ids as string[]) {
        if (!(await d.shareMailMine(auth, id).catch(() => false))) { refused++; continue; }
        const m = await d.takeShareMail(id).catch(() => null);
        if (!m) continue;   // already going, or gone
        if (m.skip) { failed.push({ id, error: String(m.skip) }); continue; }
        let went = false;
        try {
          const t = d.MAIL.appraisalShareMail(m);
          const html = d.MAIL.toHtml(t.body, d.appUrl + "?appraisal=" + encodeURIComponent(m.chain_id), { token: d.MAIL.APPRAISAL_LINK, label: t.label });
          await d.send("appraisal_" + m.kind, { to: m.to, bcc: m.kind === "updated" || m.kind === "withdrawn" ? d.timEmail : undefined, subject: t.subject, html }); went = true;
        } catch (e: any) {
          await d.finishShareMail(id, false, String(e?.message || e).slice(0, 500)).catch(() => false);
          failed.push({ id, error: String(e?.message || e).slice(0, 200) });
        }
        if (went) { sent++; await d.finishShareMail(id, true, null).catch(() => false); }
      }
      if (refused === ids.length) return d.json({ error: "Not allowed" }, 403);
      // the reasons only to Tim: anyone else is told it didn't go, no more
      const tim = failed.length ? await d.isAgent(auth).catch(() => false) : false;
      return d.json(failed.length ? { ok: false, sent, failed: tim ? failed : failed.map((f) => ({ id: f.id })) } : { ok: true, sent });
    }
    if (body.type === "ap_code") {
      const id = String(body.open_id || "");
      if (!UUID_RE.test(id) || !d.claimCode || !d.makeCode) return d.json({ error: "Bad request" }, 400);
      const c = await d.claimCode(auth, id).catch(() => ({ error: "" } as any));
      if (!c || !c.email) return d.json({ ok: false, error: (c && c.error) || "Not allowed" }, 403);
      try {
        const code = await d.makeCode(c.email); if (!/^\d{6,10}$/.test(code)) throw new Error("No code");
        const m = d.MAIL.signupCodeMail({ name: c.name, address: c.address, code });
        await d.send("signup_code", { to: c.email, subject: m.subject, html: d.MAIL.toHtml(m.body) });
      } catch (_) { return d.json({ ok: false, error: "The code didn't send. Try again in a moment." }, 500); }
      return d.json({ ok: true });
    }
    if (body.type === "ap_event") {
      const id = Number(body.event_id);
      if (!Number.isInteger(id) || id <= 0) return d.json({ error: "Bad request" }, 400);
      if (!(await d.eventMine(auth, id).catch(() => false))) return d.json({ error: "Not allowed" }, 403);
      const e = await d.takeEvent(id);
      if (!e) return d.json({ ok: true, note: "already told" });
      const s = await d.snapshot(e.snapshot_id);
      const who = ((s?.recipients || []).find((r: any) => String(r.email || "").toLowerCase() === String(e.actor || "").toLowerCase()) || {}).name || e.detail?.name || e.actor;
      const n = d.MAIL.appraisalEventNotice({ kind: e.kind, who, address: s?.content?.address || "", version: s?.version, total: e.detail?.total, visit: e.detail?.visit, detail: e.detail || {}, portalUrl: d.portalUrl + "appraisals/" + (s?.appraisal_id || e.chain_id) });
      try { await d.send("appraisal_" + e.kind, { to: d.timEmail, subject: n.subject, html: d.MAIL.toHtml(n.body) }); }
      catch (_) { return d.json({ ok: false, note: "Tim wasn't emailed; it shows on his Needs you list" }); }
      return d.json({ ok: true });
    }
    return d.json({ error: "Unknown type" }, 400);
  };
}
