// Each seller's copy of the agency agreement (Tim, 29 December 2026: "The sellers need a copy of the agency agreement sent to them").
//   'part'     as each one agrees or signs while others are still to: that person alone, the agreement as it stands
//   'all'      once every seller has: the email that has always gone, to all of them (agreements.copy_sent_at)
//   'finished' once Tim has signed too: the copy with everyone's signatures, to all of them
// Asked for whenever someone signs, and safe to ask again. The agreement's own history says what has gone (agreement_events: copy_started just before
// an email goes, then copy_emailed, copy_failed or copy_stood_aside; detail.stage, and detail.who.id for one person's), so two asks at once don't both send.
// No table of its own. Everything it touches is passed in, so it is tested as it is.
export type Person = { id: string; legal_name?: string; pref_name?: string; email?: string; signed_at?: string | null };
export type State = { ag: any; people: Person[]; events: any[] };
export type Unit = { stage: "part" | "all" | "finished"; person?: Person; left?: Person[] };
const HOLD = 7 * 60000;   // an ask that never came back holds others off this long: longer than a function is ever left running
// the finished copy is for agreements Tim signs from here on: never a late email to somebody whose agreement was signed before there was one
export const FINISHED_FROM = "2026-12-28T11:00:00Z";

const real = (people: Person[]) => (people || []).filter((p) => p.legal_name);
const first = (p: Person) => p.pref_name || String(p.legal_name || "").split(" ")[0];
const ms = (t: any) => new Date(t).getTime();
export const listed = (L: string[]) => L.length < 2 ? L.join("") : L.slice(0, -1).join(", ") + " and " + L[L.length - 1];

// this copy's own lines in the history. A copy sent before this signature was for an earlier one
const lines = (s: State, u: Unit) => (s.events || []).filter((e) => e.detail?.stage === u.stage && (!u.person || e.detail?.who?.id === u.person.id && ms(e.at) >= ms(u.person.signed_at)));
export function dueCopies(s: State): Unit[] {
  const { ag, people } = s, gone = (u: Unit) => lines(s, u).some((e) => e.kind === "copy_emailed");
  // 'all' is the one with the cooling-off time and how to cancel, so it is still owed if it never went and Tim has signed since
  const allU: Unit[] = ag.copy_sent_at || gone({ stage: "all" }) ? [] : [{ stage: "all" }];
  if (ag.status === "countersigned") return ms(ag.countersigned_at) >= ms(FINISHED_FROM) && !gone({ stage: "finished" }) ? [...allU, { stage: "finished" }] : allU;
  if (ag.status === "signed") return allU;
  if (!["draft", "sent", "parked"].includes(ag.status)) return [];
  const all = real(people), left = all.filter((p) => !p.signed_at); if (!left.length) return [];
  return all.filter((p) => p.signed_at && p.email).map((person) => ({ stage: "part" as const, person, left })).filter((u) => !gone(u));
}
// another ask is sending this one now: the earliest start still open, other than this ask's own
const held = (s: State, u: Unit, now: number, mine?: any) => {
  const L = lines(s, u), open = L.filter((e) => e.kind === "copy_started" && now - ms(e.at) < HOLD && !L.some((x) => ["copy_failed", "copy_stood_aside"].includes(x.kind) && x.detail?.of?.start === e.id));
  return open.some((e) => mine == null || Number(e.id) < Number(mine));
};

type Deps = {
  read: () => Promise<State>; pdf: () => Promise<{ filename: string; bytes: Uint8Array }>;
  send: (kind: string, msg: any) => Promise<void>;
  log: (kind: string, detail: any) => Promise<number | string>;   // adds a line to the history and gives its id; throws when it isn't written
  mark: (row: any) => Promise<void>;
  esc: (s: any) => string; wrap: (html: string) => string; allMail: (s: State) => string; tim: string; now?: () => number;
};
export async function sendCopies(d: Deps): Promise<{ ok: boolean; sent: number; error?: string; note?: string }> {
  const now = d.now || Date.now, e = d.esc, tried = new Set<string>(), key = (u: Unit) => u.stage + (u.person?.id || "");
  const looks = (s: State) => JSON.stringify([s.ag.status, real(s.people).map((p) => [p.id, p.signed_at || ""])]);
  let sent = 0, error = "", file: { filename: string; bytes: Uint8Array } | null = null, made = "";
  const next = (s: State) => dueCopies(s).find((u) => !tried.has(key(u)) && !held(s, u, now()));
  let s = await d.read();
  for (let turn = 0, u = next(s); u && turn < 20; turn++, u = next(s)) {
    let start: any = null;
    const who = u.person ? { who: { id: u.person.id } } : {}, addressed = (x: State) => u!.person ? u!.person.email! : real(x.people).filter((p) => p.email).map((p) => p.email!);
    let to = addressed(s); if (!to.length) return { ok: false, sent, error: "No seller on this agreement has an email address" };
    try {
      if (!file || made !== looks(s)) {
        made = looks(s); file = null; file = await d.pdf();
        // someone may have signed while it was being made: look again, so the email and what is attached agree
        s = await d.read(); if (made !== looks(s)) { file = null; continue; }
        const again = next(s); if (!again || key(again) !== key(u)) continue;
        u = again;
      }
      start = await d.log("copy_started", { stage: u.stage, ...who });
      // the last look: another ask got there first, or the agreement has moved on since. Said so, so that this start holds nobody off
      s = await d.read(); const other = held(s, u, now(), start), still = dueCopies(s).find((x) => key(x) === key(u!));
      if (other || !still || made !== looks(s)) { if (other) tried.add(key(u)); await d.log("copy_stood_aside", { stage: u.stage, ...who, of: { start } }).catch(() => null); s = await d.read(); continue; }
      u = still; to = addressed(s);
      const attachments = [{ filename: file.filename, content: file.bytes, contentType: "application/pdf" }], home = `<strong>${e(s.ag.address)}</strong>`;
      if (u.stage === "part") {
        const names = u.left!.map(first);
        await d.send("part_copy", { to, bcc: d.tim, subject: `Your copy of the agency agreement: ${s.ag.address}`, attachments,
          html: d.wrap(`<p>Kia ora ${e(first(u.person!))},</p><p>Thank you for agreeing to the agency agreement for ${home}. Your copy is attached.</p><p>${e(listed(names))} ${names.length > 1 ? "are" : "is"} still to agree. Once everyone has, I'll sign too and send you the finished copy.</p>`) });
      } else if (u.stage === "all") {
        await d.send("signed_copy", { to, bcc: d.tim, subject: `Your signed agency agreement: ${s.ag.address}`, html: d.allMail(s), attachments });
      } else {
        await d.send("finished_copy", { to, bcc: d.tim, subject: `Your finished agency agreement: ${s.ag.address}`, attachments,
          html: d.wrap(`<p>Kia ora ${e(listed(real(s.people).map(first)))},</p><p>I've now signed the agency agreement for ${home} too. Your finished copy, with everyone's signatures, is attached.</p>`) });
      }
    } catch (x: any) {
      error = String(x?.message || x); tried.add(key(u));
      await d.log("copy_failed", { stage: u.stage, ...who, ...(start == null ? {} : { of: { start } }), error }).catch(() => null);
      if (u.stage !== "part") await d.mark({ copy_error: error }).catch(() => null);
      continue;
    }
    // it has gone: from here nothing says it failed. Written down with a few tries, because this is what stops it going again
    sent++; tried.add(key(u)); const again = async (f: () => Promise<any>) => { for (const w of [0, 200, 1000]) { if (w) await new Promise((z) => setTimeout(z, w)); try { await f(); return; } catch (_) { /* tried again */ } } };
    await again(() => d.log("copy_emailed", { to: [to].flat().join(", "), stage: u!.stage, ...who }));
    if (u.stage === "all") await again(() => d.mark({ copy_error: null, copy_sent_at: new Date(now()).toISOString() })); else if (u.stage === "finished" && !dueCopies(s).some((x) => x.stage === "all")) await again(() => d.mark({ copy_error: null }));
    s = await d.read().catch(() => s);
  }
  return error ? { ok: false, sent, error } : { ok: true, sent, ...(sent ? {} : { note: "nothing due" }) };
}

// Who may ask. The agreement is one they can read (Tim, or an owner whose sign-in is on it); or, on the sign-up page, where it stays a draft the owners
// can't read until the last has agreed, they have agreed to it themselves: vendor_signup_state, asked with their own sign-in, says so for their sent copy.
export async function mayAsk(agreementId: any, snapshotId: any, d: { readable: () => Promise<boolean>; state: (snapshot: string) => Promise<any> }) {
  if (await d.readable()) return true;
  const U = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i; if (!U.test(String(agreementId || "")) || !U.test(String(snapshotId || ""))) return false;
  const s = await d.state(String(snapshotId)).catch(() => null);
  return !!s?.agreed && s.agreed.agreement_id === agreementId;
}
