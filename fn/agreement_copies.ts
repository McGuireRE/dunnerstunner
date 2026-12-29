// Each seller's copy of the agency agreement (Tim, 29 December 2026: "The sellers need a copy of the agency agreement sent to them").
//   'part'     as each one agrees or signs while others are still to: that person alone, the agreement as it stands
//   'all'      once every seller has: the email that has always gone, to all of them (agreements.copy_sent_at)
//   'finished' once Tim has signed too: the copy with everyone's signatures, to all of them
// Asked for whenever someone signs, and safe to ask again: what has gone is read from the agreement's own history (agreement_events,
// kind copy_emailed, detail.stage), so nothing goes twice. No table of its own. Everything it touches is passed in, so it is tested as it is.
export type Person = { id: string; legal_name?: string; pref_name?: string; email?: string; signed_at?: string | null };
type Due = { stage: "part"; person: Person; left: Person[] } | { stage: "all" | "finished" };

const real = (people: Person[]) => (people || []).filter((p) => p.legal_name);
const first = (p: Person) => p.pref_name || String(p.legal_name || "").split(" ")[0];
export const listed = (L: string[]) => L.length < 2 ? L.join("") : L.slice(0, -1).join(", ") + " and " + L[L.length - 1];

export function dueCopies(ag: any, people: Person[], events: any[]): Due[] {
  const all = real(people), sent = (events || []).filter((e) => e.kind === "copy_emailed");
  if (ag.status === "countersigned") return sent.some((e) => e.detail?.stage === "finished") ? [] : [{ stage: "finished" }];
  if (ag.status === "signed") return ag.copy_sent_at ? [] : [{ stage: "all" }];
  if (!["draft", "sent", "parked"].includes(ag.status)) return [];
  const left = all.filter((p) => !p.signed_at); if (!left.length) return [];
  // a copy sent before this signature was for an earlier one
  const had = (p: Person) => sent.some((e) => e.detail?.stage === "part" && e.detail?.who?.id === p.id && new Date(e.at).getTime() >= new Date(p.signed_at!).getTime());
  return all.filter((p) => p.signed_at && p.email && !had(p)).map((person) => ({ stage: "part", person, left }));
}

type Deps = {
  events: () => Promise<any[]>; pdf: () => Promise<{ filename: string; bytes: Uint8Array }>;
  send: (kind: string, msg: any) => Promise<void>; log: (detail: any) => Promise<void>; mark: (row: any) => Promise<void>;
  esc: (s: any) => string; wrap: (html: string) => string; allMail: () => string; tim: string;
};
export async function sendCopies(ag: any, people: Person[], d: Deps): Promise<{ ok: boolean; sent: number; error?: string; note?: string }> {
  const due = dueCopies(ag, people, await d.events()); if (!due.length) return { ok: true, sent: 0, note: "not ready or already sent" };
  const everyone = real(people), to = everyone.filter((p) => p.email).map((p) => p.email!);
  if (due[0].stage !== "part" && !to.length) return { ok: false, sent: 0, error: "No seller on this agreement has an email address" };
  let sent = 0, error = "", file: { filename: string; bytes: Uint8Array } | null = null; const e = d.esc;
  for (const x of due) {
    try {
      file = file || await d.pdf(); const attachments = [{ filename: file.filename, content: file.bytes, contentType: "application/pdf" }];
      if (x.stage === "part") {
        const names = x.left.map(first);
        await d.send("part_copy", { to: x.person.email, bcc: d.tim, subject: `Your copy of the agency agreement: ${ag.address}`, attachments,
          html: d.wrap(`<p>Kia ora ${e(first(x.person))},</p><p>Thank you for agreeing to the agency agreement for <strong>${e(ag.address)}</strong>. Your copy is attached.</p><p>${e(listed(names))} ${names.length > 1 ? "are" : "is"} still to agree. Once everyone has, I'll sign too and send you the finished copy.</p>`) });
        await d.log({ to: x.person.email, stage: "part", who: { id: x.person.id } });
      } else if (x.stage === "all") {
        await d.send("signed_copy", { to, bcc: d.tim, subject: `Your signed agency agreement: ${ag.address}`, html: d.allMail(), attachments });
        await d.mark({ copy_sent_at: new Date().toISOString(), copy_error: null }); await d.log({ to: to.join(", "), stage: "all" });
      } else {
        await d.send("finished_copy", { to, bcc: d.tim, subject: `Your finished agency agreement: ${ag.address}`, attachments,
          html: d.wrap(`<p>Kia ora ${e(listed(everyone.map(first)))},</p><p>I've now signed the agency agreement for <strong>${e(ag.address)}</strong> too. Your finished copy, with everyone's signatures, is attached.</p>`) });
        await d.log({ to: to.join(", "), stage: "finished" }); await d.mark({ copy_error: null, ...(ag.copy_sent_at ? {} : { copy_sent_at: new Date().toISOString() }) });
      }
      sent++;
    } catch (x2: any) { error = String(x2?.message || x2); if (x.stage !== "part") await d.mark({ copy_error: error }).catch(() => null); }
  }
  return error ? { ok: false, sent, error } : { ok: true, sent };
}
