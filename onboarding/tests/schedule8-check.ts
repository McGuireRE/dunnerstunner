// Run by agreement-schedule8.test.js: deno run -A schedule8-check.ts <repo root> <out dir> <pdf.ts from before Schedule 8 (cb072b7)>
// Schedule 8, Marketing Development, on the agreement's PDF: printed after Schedule 7 when the set-up holds it, said on page 1; and every
// agreement without it (signed, draft, with a campaign and its schedule, with the campaign left for later) byte for byte as before, with
// the clock held still. The campaign PDF never carries it. Invented people and home only.
import { PDFDocument } from "npm:pdf-lib@1.17.1";
const [root, out, BEFORE] = Deno.args;
const NEW = await import("file://" + root + "/fn/pdf.ts"), OLD = await import("file://" + BEFORE);
await import("file://" + root + "/onboarding/src/buyers-core.js"); const BUYD = (globalThis as any).BUYD;
const errs: string[] = [], expect = (ok: boolean, msg: string) => { if (!ok) errs.push(msg); };
const asset = (n: string) => Deno.readFileSync(root + "/onboarding/assets/" + n);
const template = asset("agreement-v3.15-26102026.pdf"), font = asset("body.ttf"), bold = asset("bold.ttf");
const png = Uint8Array.from(atob("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII="), (c) => c.charCodeAt(0));
async function text(bytes: Uint8Array, name: string) { const f = `${out}/${name}.pdf`; Deno.writeFileSync(f, bytes); const r = await new Deno.Command("pdftotext", { args: ["-layout", f, "-"], stderr: "null" }).output(); return new TextDecoder().decode(r.stdout).split("\f").map((x) => x.replace(/\s+/g, " ")); }
const campaign = { pkg: "premium", snapshot: { title: "Premium", lines: [{ name: "Photography", detail: "", sup: "", amount: 500 }], total: 500, itemsTotal: 500, included: ["Signage"], saving: 0 } };
const schedule = { phases: [{ title: "Preparation", start: "2026-12-01", items: ["Photos"] }], events: [{ title: "Open home", date: "2026-12-12", time: "11am" }] };
const mdev = { buyers: [{ name: "Someone like you", who: "A joiner who never had enough bench space.", uses: [{ space: "Garage", use: "A bench along the back wall." }] }, { name: "The weekend gardener", who: "Beds in the sun.", uses: [] }], summary: "A home for people who make things.", vision: "To find the person who will use that garage every day.", agreed_at: "2026-12-01T01:00:00Z" };
const answers = { capacity: "Owners", gst: "no", titleOk: true, pType: "House", pBed: "3", work: "no", wt: "no", meth: "no", def: "no", hazards: [], acks: ["0", "1"], guide: ["0"] };
const cfg = (o: any) => ({ appr: "done", ask: "875000", askBasis: "median", flat: "12000", thr: "250000", pct: "2.95", aml: "Manual", approach: "invited", method: "Deadline sale", start: "2026-10-20", pkg: "Campaign|500", ...o });
const people = [{ id: "P1", position: 1, legal_name: "Robin Rbmaker", email: "rb-maker@example.com", signed_at: "2026-12-02T02:00:00Z" }];
const inp = (config: any, signed: boolean) => ({ template, font, bold, people, variations: [], sigImages: { S1: png }, appendix: { set: NEW.APPENDIX_SET, reaGuide: null },
  ag: { id: "A1", ref: "RB-S8-1", address: "RB 8 Maker Street, Rbvale", status: signed ? "signed" : "draft", agreement_version: "v3.15-26102026", config: signed ? {} : config, answers: signed ? {} : answers, legal: { choice: "have" }, signed_at: signed ? "2026-12-02T02:00:00Z" : null, cooling_off_until: null },
  sigs: signed ? [{ id: "S1", agreement_id: "A1", person_id: "P1", signer_role: "client", signer_name: "Robin Rbmaker", image_path: "x.png", snapshot: { config, answers }, snapshot_sha256: "ab".repeat(32), signed_at: "2026-12-02T02:00:00Z" }] : [] });
// with it, on a draft and as signed (read from what was sealed, never from the set-up)
for (const signed of [false, true]) {
  const t = await text(await NEW.buildAgreementPdf(inp(cfg({ campaign, schedule, mdev }), signed)), "schedule8-" + (signed ? "signed" : "draft")), at = (s: string) => t.findIndex((x) => x.includes(s) && !/Marketing itemised/.test(x)), i8 = at("Schedule 8: Marketing Development"), p = t[i8] || "";
  expect(i8 > 0 && i8 === at("Schedule 7: Campaign Schedule") + 1 && t.findIndex((x) => x.includes("Execution Record")) === i8 + 1, (signed ? "signed" : "draft") + ": Schedule 8 comes straight after Schedule 7, before the execution record: " + i8);
  expect(["Someone like you", "A joiner who never had enough bench space.", "Garage: A bench along the back wall.", "The weekend gardener", "A home for people who make things.", "Our shared vision", "To find the person who will use that garage every day.", "Agreed together on 1 Dec 2026.", BUYD.GUIDE].every((x) => p.includes(x)), "it holds the buyers, their uses, the summary, the vision, the day and the guide line, in the same words as the screen: " + p.slice(0, 700));
  expect(t[0].includes("Marketing itemised in Schedule 6. Campaign timeline in Schedule 7.") && t[0].includes("Marketing development in Schedule 8."), "page 1 says where to find it");
}
const later = await text(await NEW.buildAgreementPdf(inp(cfg({ mdev, pkg: "Later|0" }), false)), "schedule8-later"); expect(later.some((x) => x.includes("Schedule 8: Marketing Development")) && later[0].includes("Marketing development in Schedule 8."), "with the campaign left for later it still prints");
const long = { ...mdev, buyers: Array.from({ length: 6 }, (_, i) => ({ name: "Buyer " + i, who: "Someone who builds. ".repeat(50), uses: Array.from({ length: 12 }, (_, k) => ({ space: "Space " + k, use: "A long way of using it. ".repeat(12) })) })) };
expect((await PDFDocument.load(await NEW.buildAgreementPdf(inp(cfg({ mdev: long }), false)))).getPageCount() > 10, "a long one runs on to more pages");
const camp = await text(await NEW.buildCampaignPdf(inp(cfg({ campaign, schedule, mdev }), false)), "schedule8-campaign"); expect(!camp.join(" ").includes("Marketing Development") && !camp.join(" ").includes("joiner"), "the campaign PDF never carries it");
// without it: byte for byte as before
const RealDate = Date, FIXED = RealDate.parse("2026-12-22T08:00:00Z"); class Still extends RealDate { constructor(...a: any[]) { if (a.length) super(...(a as [any])); else super(FIXED); } static now() { return FIXED; } }
let n = 0; (globalThis as any).Date = Still;
try {
  const same = (a: Uint8Array, b: Uint8Array) => a.length === b.length && a.every((v, k) => v === b[k]);
  for (const signed of [false, true]) for (const [nm, c] of [["plain", {}], ["campaign and schedule", { campaign, schedule }], ["schedule only", { schedule }], ["later", { schedule, pkg: "Later|0" }], ["an empty mdev", { schedule, mdev: { buyers: [], summary: "", vision: "", agreed_at: null } }]] as [string, any][]) {
    for (const f of ["buildAgreementPdf", "buildCampaignPdf"]) { n++; expect(same(await NEW[f](inp(cfg(c), signed)), await OLD[f](inp(cfg(c), signed))), `${f} without Schedule 8 is byte for byte as before: ${nm}${signed ? ", signed" : ""}`); } }
  expect(!same(await NEW.buildAgreementPdf(inp(cfg({ schedule, mdev }), true)), await OLD.buildAgreementPdf(inp(cfg({ schedule, mdev }), true))), "and the comparison bites");
} finally { (globalThis as any).Date = RealDate; }
expect(!/[\u2014]/.test(Deno.readTextFileSync(root + "/fn/pdf.ts")), "no em dashes");
console.log(JSON.stringify({ compared: n, errs }));
