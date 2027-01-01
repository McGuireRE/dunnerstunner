// Run by agreement-pdf.test.js: deno run -A pdf-check.ts <repo root> <out dir> <phase 1 pdf.ts copy> <pdf.ts from before the inspection>
// Builds agreement PDFs with the phase 1 code and with today's code, and checks:
// - an agreement signed before phase 2 comes out the same (text of every page, page count);
// - an agreement signed on phase 2 has the Vendor Guide ($575), the Complaints procedure and the REA guide appended,
//   the REA guide pages unaltered, and the guide receipt with its version in the execution record;
// - with no guide files, nothing about them is appended, and the app and PDF wording match.
import { PDFDocument, StandardFonts } from "npm:pdf-lib@1.17.1";
const [root, out, oldPath, BEFORE_INSP, BEFORE_LINK] = Deno.args;   // BEFORE_LINK: pdf.ts from before the appraisal link (cef272c)
const NEW = await import("file://" + root + "/fn/pdf.ts");
const LOAD = await import("file://" + root + "/fn/pdfload.ts");
const OLD = await import("file://" + oldPath);
const errs: string[] = [];
const expect = (ok: boolean, msg: string) => { if (!ok) errs.push(msg); };
const asset = (n: string) => Deno.readFileSync(root + "/onboarding/assets/" + n);
const template = asset("agreement-v3.15-26102026.pdf"), font = asset("body.ttf"), bold = asset("bold.ttf");
const png = Uint8Array.from(atob("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII="), (c) => c.charCodeAt(0));

async function text(bytes: Uint8Array, name: string) {
  const f = `${out}/${name}.pdf`; Deno.writeFileSync(f, bytes);
  const r = await new Deno.Command("pdftotext", { args: ["-layout", f, "-"], stderr: "null" }).output();
  return new TextDecoder().decode(r.stdout);
}
const pages = async (b: Uint8Array) => (await PDFDocument.load(b)).getPageCount();
// the footer's "copy generated <time>" changes every run; everything else must match
const stable = (t: string) => t.replace(/copy generated .*? · page/g, "copy generated · page").replace(/generated [0-9].*? · page/g, "generated · page");

const config = { appr: "done", ask: "875000", askBasis: "median", flat: "12000", thr: "250000", pct: "2.95", aml: "Manual", approach: "invited", method: "Price by negotiation", start: "2026-10-20" };
const answers = { capacity: "Owners", gst: "no", titleOk: true, pType: "House", pBed: "3", pBath: "1", pFloor: "140", pLand: "612", pYear: "1958", work: "no", wt: "no", meth: "no", def: "no", hazards: [], acks: ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"], guide: ["0", "1", "2", "3", "4", "5", "6", "7"], prior: "none" };
const people = [{ id: "P1", position: 1, legal_name: "Jane Mary Smith", email: "jane@example.com", signed_at: "2026-10-20T02:00:00Z" }, { id: "P2", position: 2, legal_name: "Robert Smith", email: "rob@example.com", signed_at: "2026-10-20T02:05:00Z" }];
const ag = { id: "A1", ref: "MRE-2026-1001", address: "22 Queens Drive, Belleknowes, Dunedin", status: "countersigned", agreement_version: "v3.15-26102026", config, answers, legal: { choice: "have" }, signed_at: "2026-10-20T02:05:00Z", cooling_off_until: "2026-10-21T04:00:00Z" };
const sig = (id: string, pid: string, name: string, at: string, extra: any = {}) => ({ id, agreement_id: "A1", person_id: pid, signer_role: "client", signer_name: name, image_path: "x.png", snapshot: Object.assign({ config, answers }, extra), snapshot_sha256: "ab".repeat(32), signed_at: at, user_agent: "Test" });
const agent = { id: "S3", agreement_id: "A1", person_id: null, signer_role: "agent", signer_name: "Timothy McGuire", image_path: "a.png", snapshot: {}, snapshot_sha256: "cd".repeat(32), signed_at: "2026-10-21T05:00:00Z" };
const images = { S1: png, S2: png, S3: png };

// 1. Signed before phase 2: the same as the phase 1 code, page for page
const oldSigs = [sig("S1", "P1", "Jane Mary Smith", "2026-10-20T02:00:00Z"), sig("S2", "P2", "Robert Smith", "2026-10-20T02:05:00Z"), agent];
const base = { template, font, bold, ag, people, sigs: oldSigs, sigImages: images, variations: [] };
expect((await LOAD.appendixFor(oldSigs)) === undefined, "an agreement signed before phase 2 keeps the old format");
const before = await OLD.buildAgreementPdf(base);
const after = await NEW.buildAgreementPdf({ ...base, appendix: await LOAD.appendixFor(oldSigs) });
const tb = await text(before, "old-signed-before"), ta = await text(after, "old-signed-after");
expect(await pages(before) === await pages(after), `old agreement page count changed (${await pages(before)} vs ${await pages(after)})`);
expect(stable(tb) === stable(ta), "old agreement text changed");
expect(tb.includes("$500 administration fee (including GST); the"), "the old agreement still ends with the template's own guide page");

// 2. Signed on phase 2, with the REA guide received (a made-up two-page test file, not the real guide)
const fake = await PDFDocument.create(); const hv = await fake.embedFont(StandardFonts.Helvetica);
for (const n of [1, 2]) fake.addPage([595, 842]).drawText(`TEST FIXTURE GUIDE PAGE ${n}`, { x: 60, y: 700, size: 14, font: hv });
const fakeBytes = await fake.save();
const appx = { set: NEW.APPENDIX_SET, vendor_guide: NEW.VENDOR_GUIDE.id, complaints: NEW.COMPLAINTS.id, rea_agency_guide: { version: "TEST-1", file: "test-guide.pdf" } };
const rg = [{ guide: "agency", version: "TEST-1", file: "test-guide.pdf", shown: "On screen before signing", acknowledged_at: "2026-11-02T01:00:00Z" }];
const newSigs = [sig("S1", "P1", "Jane Mary Smith", "2026-11-02T02:00:00Z", { appendices: appx, rea_guides: rg }), sig("S2", "P2", "Robert Smith", "2026-11-02T02:05:00Z", { appendices: appx, rea_guides: rg }), agent];
const realFetch = globalThis.fetch;
const fakeSha = await LOAD.sha256Hex(fakeBytes);
appx.rea_agency_guide = Object.assign(appx.rea_agency_guide, { sha256: fakeSha });
const serve = (list: any, files: Record<string, Uint8Array>) => (globalThis.fetch = (async (u: any) => { const url = String(u); if (url.endsWith("guides/guides.json")) return list ? new Response(JSON.stringify(list), { status: 200 }) : new Response("missing", { status: 404 }); for (const [f, b] of Object.entries(files)) if (url.endsWith("guides/" + f)) return new Response(b, { status: 200 }); return new Response("missing", { status: 404 }); }) as any);
serve({ agency: { file: "test-guide-2.pdf", version: "TEST-2", earlier: [{ file: "test-guide.pdf", version: "TEST-1" }] } }, { "test-guide.pdf": fakeBytes });
const ap2 = await LOAD.appendixFor(newSigs);
expect(!!ap2 && ap2.reaGuide?.version === "TEST-1" && !!ap2.reaGuide?.bytes, "a phase 2 agreement appends the guide version it was signed with");
const p2 = await NEW.buildAgreementPdf({ ...base, sigs: newSigs, appendix: ap2 });
const t2 = (await text(p2, "phase2-signed")).replace(/\s+/g, " ");
expect(t2.includes(NEW.VENDOR_GUIDE.title) && t2.includes("$575 administration fee (including GST)"), "Vendor Guide appended, with the $575 fee");
expect(t2.includes("given with Agency Agreement MRE-2026-1001, not part of it"), "the guide pages say they are not part of the agreement");
expect(!/\$500 administration fee \(including GST\); the/.test(t2), "the template's old guide page ($500) is not used");
expect(t2.includes("Step 6") && t2.includes("0800 367 7322 or 04 471 8930") && t2.includes("personalised process"), "Complaints procedure appended, tidied");
expect(t2.includes("version TEST-1") && /given on screen before signing/.test(t2), "the guide receipt and version are in the execution record");
const p2doc = await PDFDocument.load(p2), n2 = p2doc.getPageCount();
const lastTwo = (await text(p2.slice(), "phase2-check")).split("\f").slice(n2 - 2, n2).map((x) => x.trim());
expect(lastTwo[0] === "TEST FIXTURE GUIDE PAGE 1" && lastTwo[1] === "TEST FIXTURE GUIDE PAGE 2", "the REA guide pages are appended last, unaltered (no footer or stamp): " + JSON.stringify(lastTwo));
expect(n2 === await pages(before) - 1 + 3 + 2 || n2 === await pages(before) - 1 + 2 + 2, `phase 2 page count ${n2}`);
// only a guide Tim listed, by name and version, and the same file the client was shown
const withGuide = (g: any) => [Object.assign({}, newSigs[0], { snapshot: Object.assign({}, newSigs[0].snapshot, { appendices: Object.assign({}, appx, { rea_agency_guide: g }) }) })];
expect((await LOAD.appendixFor(withGuide({ version: "TEST-1", file: "../../fn/shared.ts" })))?.reaGuide === null, "a ../ guide name is rejected");
expect((await LOAD.appendixFor(withGuide({ version: "TEST-1", file: "other.pdf" })))?.reaGuide === null, "a guide file Tim didn't list is rejected");
expect((await LOAD.appendixFor(withGuide({ version: "TEST-9", file: "test-guide.pdf" })))?.reaGuide === null, "a listed file with a different version is rejected");
const wrongSha = await LOAD.appendixFor(withGuide({ version: "TEST-1", file: "test-guide.pdf", sha256: "0".repeat(64) }));
expect(!!wrongSha?.reaGuide?.received && !wrongSha?.reaGuide?.bytes, "a file that isn't the one they were shown is not attached");
const tamper = (await text(await NEW.buildAgreementPdf({ ...base, sigs: withGuide({ version: "TEST-1", file: "../x.pdf" }).concat(newSigs.slice(1)), appendix: await LOAD.appendixFor(withGuide({ version: "TEST-1", file: "../x.pdf" })) }), "phase2-tampered")).replace(/\s+/g, " ");
expect(!/guide to agency agreements \(version/.test(tamper) && !tamper.includes("TEST FIXTURE"), "with an unlisted guide, no receipt line and no guide pages");
// the Vendor Guide states the agreement's own administration fee
const fee = (await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, config: { ...config, admin: "650" } }, sigs: [], appendix: { set: NEW.APPENDIX_SET, reaGuide: null } }), "fee-650")).replace(/\s+/g, " ");
expect(fee.includes("a $650 administration fee (including GST)") && !fee.includes("a $575 administration fee"), "the Vendor Guide uses the agreement's fee");
const nofee = (await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, config: { ...config, adminOn: false } }, sigs: [], appendix: { set: NEW.APPENDIX_SET, reaGuide: null } }), "fee-none")).replace(/\s+/g, " ");
expect(nofee.includes("marketing costs; no administration fee applies to your agreement."), "no administration fee: the Vendor Guide says so");
// 133: insulation, heating and windows, each answer on its own line of Schedule 1, and what was typed before kept under them. Without them the one line stands as it always did
const warmAg = { ...ag, answers: { ...ag.answers, hCeil: "Yes; blanket or segments; about 2016; certificate or invoice", hUnder: "Concrete floor", hWalls: "Not sure", hHeat: "Central heating (runs on diesel; radiators; lounge) · Wood burner (lounge)", hWin: "A mix: triple (main bedroom), double (lounge); frames: thermally broken aluminium", pHeat: "RBOLDWORDS" } };
const warmT = (await text(await NEW.buildAgreementPdf({ ...base, ag: warmAg, sigs: [], appendix: { set: NEW.APPENDIX_SET, reaGuide: null } }), "warm")).replace(/\s+/g, " ");
for (const w of ["Ceiling: insulated (blanket or segments, about 2016). The Client has a certificate or invoice.", "Underfloor: concrete floor.", "Walls: not known to the Client.", "Central heating (runs on diesel; radiators; lounge).", "Wood burner (lounge).", "Triple glazed (main bedroom).", "Double glazed (lounge).", "Thermally broken aluminium frames.", "RBOLDWORDS"]) expect(warmT.includes(w), "the agreement says: " + w);
expect(!/Heating and insulation [^n]/.test(warmT) && /Heating and insulation /.test(nofee), "the one line only where the questions weren't asked");

// 3. Guide files missing: an unsigned draft gets the Vendor Guide and Complaints, and nothing about the REA guide
serve({ agency: { file: "test-guide.pdf", version: "TEST-1" } }, {});
expect((await LOAD.appendixFor([]))?.reaGuide === null, "draft: a listed guide whose file isn't there is not mentioned");
globalThis.fetch = (async () => new Response("missing", { status: 404 })) as any;
expect(Object.keys(await LOAD.guideList()).length === 0, "no guide list while the files are missing");
const ap3 = await LOAD.appendixFor([]);
expect(!!ap3 && ap3.reaGuide === null, "unsigned draft: phase 2 format, no REA guide");
const draft = await NEW.buildAgreementPdf({ ...base, ag: { ...ag, status: "sent", signed_at: null, cooling_off_until: null }, sigs: [], appendix: ap3 });
const t3 = (await text(draft, "draft-no-guides")).replace(/\s+/g, " ");
expect(t3.includes("Step 6") && !t3.includes("TEST FIXTURE") && !/guide to agency agreements \(version/.test(t3), "draft without guide files: appendices only");
// the first of two has signed (their own copy goes then): it says so on every page, and is neither a draft nor finished
const t4 = (await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, status: "sent", signed_at: null, cooling_off_until: null }, sigs: [oldSigs[0]], appendix: ap3 }), "part-signed")).replace(/\s+/g, " ");
expect(t4.includes("PART SIGNED: OTHERS STILL TO SIGN") && t4.includes("PART SIGNED, OTHERS STILL TO SIGN ·") && !/DRAFT FOR REVIEW|SIGNED COPY/.test(t4) && t4.includes("Not yet signed: Robert Smith"), "part signed: said so");
const t5 = await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, status: "cancelled" }, appendix: ap3 }), "cancelled");
expect(t5.includes("CANCELLED AGREEMENT") && !/PART SIGNED|DRAFT FOR REVIEW|SIGNED COPY/.test(t5), "cancelled: said so, whoever had signed");
const t6 = await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, status: "ended" }, sigs: [oldSigs[0]], appendix: ap3 }), "ended-part"), t7 = await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, status: "ended" }, appendix: ap3 }), "ended-all");
expect(t6.includes("ENDED: NOT SIGNED BY EVERYONE") && !t6.includes("SIGNED COPY") && t7.includes("SIGNED COPY") && !t7.includes("ENDED:"), "ended before everyone signed: said so; after, the signed copy as before");
expect(t3.includes("DRAFT FOR REVIEW: NOT SIGNED") && !t3.includes("PART SIGNED"), "a draft nobody has signed still says draft");
// a guide list without a version is ignored (a version is never made up)
globalThis.fetch = (async (u: any) => String(u).endsWith("guides.json") ? new Response(JSON.stringify({ agency: { file: "a.pdf" }, sale_purchase: { file: "b.pdf", version: " " } }), { status: 200 }) : new Response("", { status: 404 })) as any;
expect(Object.keys(await LOAD.guideList()).length === 0, "guide entries without a version are ignored");

// A copy that is emailed once (whole): it stops, to be tried again, rather than go out with something missing. An ordinary download is as it was.
{
  const list = { agency: { file: "test-guide.pdf", version: "TEST-1" }, sale_purchase: { file: "sale.pdf", version: "S-1" } }, OK = () => new Response(JSON.stringify(list), { status: 200 }), G = () => new Response(fakeBytes, { status: 200 }), down = () => new Response("", { status: 503 }), none = () => new Response("", { status: 404 }), cutOff = () => { throw new Error("no network"); };
  let asked = 0;
  const net = (json: () => Response, guide: () => Response) => { asked = 0; globalThis.fetch = (async (u: any) => { const url = String(u); if (url.endsWith("guides/guides.json")) { asked++; return json(); } if (url.includes("/guides/")) { asked++; return guide(); } return new Response(asset(url.split("/").pop()!), { status: 200 }); }) as any; };
  const fdb = (o: any = {}) => ({ from: (t: string) => { const data: any = { agreements: ag, agreement_people: people, signatures: o.sigs || newSigs, agreement_variations: [] }[t], res = { data: o.fail === t ? null : data, error: o.fail === t ? { message: "no" } : null }, q: any = { select: () => q, eq: () => q, order: async () => res, single: async () => res }; return q; }, storage: { from: () => ({ download: async (p: string) => o.lost === p ? { data: null, error: {} } : { data: new Blob([png]), error: null } }) } });
  const make = async (whole: boolean, o: any = {}) => { try { return await pages((await LOAD.makeAgreementPdf(fdb(o), "A1", undefined, whole)).bytes); } catch (x: any) { return String(x.message); } };
  net(OK, G); const full = await make(true); expect(typeof full === "number" && full === await make(false), "whole: with everything there, the same PDF as a download: " + full);
  for (const [n, j, g] of [["the guide list is down", down, G], ["the guide list can't be reached", cutOff, G], ["the guide list is cut short", () => new Response('{"agency":', { status: 200 }), G], ["the guide file is down", OK, down], ["the guide file can't be reached", OK, cutOff]] as any) {
    net(j, g); const w = await make(true); expect(/guide/i.test(String(w)) && /wasn't made/.test(String(w)), `whole: ${n}, so no PDF: ${w}`); net(j, g); expect(typeof await make(false) === "number", `a download still opens when ${n}`);
  }
  let n = 0; net(() => n++ ? OK() : down(), G); expect(await make(true) === full, "whole: a hiccup is tried again there and then");
  net(OK, none); expect(typeof await make(true) === "number" && asked === 3, "whole: a guide file that is gone for good doesn't hold the copy up, or get asked for again: " + asked);
  net(none, none); expect(typeof await make(true) === "number", "whole: nor does having no guide list");
  net(() => new Response(JSON.stringify({ agency: { file: "newer.pdf", version: "N" } }), { status: 200 }), G); expect(typeof await make(true) === "number", "whole: nor does a guide no longer listed");
  net(OK, () => new Response(png, { status: 200 })); expect(typeof await make(true) === "number", "whole: nor does a guide that isn't the file they were shown");
  net(OK, G);
  for (const [o, m] of [[{ fail: "agreement_variations" }, "changes to the agreement"], [{ fail: "signatures" }, "couldn't be read"], [{ fail: "agreement_people" }, "couldn't be read"], [{ lost: "a.png" }, "signature didn't load"]] as any) { expect(String(await make(true, o)).includes(m), "whole: stops, and says why: " + m); expect(typeof await make(false, o) === "number", "a download is as it was: " + m); }
  expect(typeof await make(true, { sigs: newSigs.map((s: any) => ({ ...s, image_path: null })) }) === "number", "whole: signatures with no picture (tapped) are fine");
  net(cutOff, cutOff); expect(typeof await make(true, { sigs: oldSigs }) === "number", "whole: an agreement from before the guides asks for none");
}
globalThis.fetch = realFetch;

// 4. A signed form prints from the stored record, with the wording fixed by its version, not the page's copy
const stored = { pegs: { a: "yes", d: "Pegs at all four corners" } };
const form = { id: "F1", kind: "vendor_declaration", form_version: "VD-2026-11", status: "signed", data: { fileOk: true, facts: [["Type", "House"]], answers: stored, notes: "" } };
const forged = { title: "Vendor Declaration", pages: [{ title: "Vendor Declaration", sections: [{ title: "X", rows: [["Can the Vendor identify the location of ALL boundary pegs?", "No", "FORGED ANSWER"]] }] }] };
const fsigs = [{ id: "FS1", signer_role: "client", signer_name: "Jane Mary Smith", snapshot: { doc: forged, signer: { email: "jane@example.com" } }, snapshot_sha256: "ef".repeat(32), signed_at: "2026-11-03T01:00:00Z" },
  { id: "FS2", signer_role: "client", signer_name: "Robert Smith", snapshot: { doc: forged, signing_method: "In person, on the licensee's device", witnessed_by: "Timothy McGuire" }, snapshot_sha256: "01".repeat(32), signed_at: "2026-11-03T01:05:00Z" },
  { id: "FS3", signer_role: "agent", signer_name: "Timothy McGuire", snapshot: { doc: forged }, snapshot_sha256: "02".repeat(32), signed_at: "2026-11-03T02:00:00Z" }];
const tf = (await text(await NEW.buildFormPdf({ font, bold, ag, people, form, fsigs, images: { FS1: png, FS2: png, FS3: png } }), "vendor-declaration")).replace(/\s+/g, " ");
expect(tf.includes("Can the Vendor identify the location of ALL boundary pegs? Yes. Pegs at all four corners") && !tf.includes("FORGED ANSWER"), "form PDF prints the stored answers, not the snapshot's copy");
expect(tf.includes("Is the Vendor aware of any Dux Qest plumbing, Weatherside cladding, or Monolithic cladding?") && tf.includes("vii. We have provided the Agent"), "form PDF has the server's wording for VD-2026-11");
expect(tf.includes("Witnessed by: Timothy McGuire (Licensee)") && tf.includes("ef".repeat(32)), "form PDF has each signature's witness and fingerprint");
expect(tf.includes("Timothy McGuire (Licensee, REA#20117983, for McGuire Real Estate Limited)") && tf.includes("02".repeat(32)), "the licensee's countersignature is in the PDF");
const tf2 = (await text(await NEW.buildFormPdf({ font, bold, ag, people, form, fsigs: fsigs.slice(0, 2), images: {} }), "vendor-declaration-uncountersigned")).replace(/\s+/g, " ");
expect(tf2.includes("Not yet signed by the Licensee."), "before Tim countersigns, the PDF says so");
// a declaration with Tim's inspection notes: pegs left as he noted it and checked by Jane; water changed by Rob (so it says what
// Tim noted, and who changed it); an older form (above) prints no such line
const formI = { ...form, data: { ...form.data, answers: { ...stored, pegs: { a: "yes", d: "" }, water: { a: "no", d: "Tank water" } }, pre: { pegs: "inspection", water: "inspection", meth: true }, insp: { id: "I1", on: "2026-11-18", by: "Tim McGuire" },
  noted: { pegs: { a: "yes", d: "" }, water: { a: "yes", d: "Town supply" } },
  checked: { pegs: { by: "P1", name: "Jane Mary Smith", at: "2026-11-19T01:00:00Z", changed: false }, water: { by: "P2", name: "Robert Smith", at: "2026-11-19T02:00:00Z", changed: true } } } };
const ti = (await text(await NEW.buildFormPdf({ font, bold, ag, people, form: formI, fsigs, images: {} }), "vendor-declaration-inspection")).replace(/\s+/g, " ");
expect(ti.includes("Noted by Timothy McGuire at the inspection on Wed, 18 November 2026; checked by Jane Mary Smith."), "an answer left as Tim noted it: noted by Timothy McGuire, checked by Jane");
expect(ti.includes("Timothy McGuire noted Yes (Town supply) at the inspection on Wed, 18 November 2026; changed by Robert Smith."), "a changed answer: what Timothy McGuire noted, and who changed it");
expect(!/Noted by Timothy McGuire[^.]*changed by|checked by Jane Mary Smith[^.]*Tank water/.test(ti) && !ti.includes("Noted by Tim McGuire"), "a changed answer never says noted by Tim and checked by someone else");
expect(!tf.includes("McGuire at the inspection") && !tf.includes("McGuire noted"), "a declaration without inspection notes prints as before");
expect(!ti.includes("Is the property tenanted, or will it be before settlement?"), "no Tenancy row unless Tim noted the tenancy");
// Tim noted "It will be tenanted"; Rob changed it to tenanted now
const formT = { ...formI, data: { ...formI.data, tenanted: "now", pre: { ...formI.data.pre, tenanted: "inspection" }, noted: { ...formI.data.noted, tenanted: "will" }, checked: { ...formI.data.checked, tenanted: { by: "P2", name: "Robert Smith", at: "2026-11-19T02:00:00Z", changed: true } } } };
const tt = (await text(await NEW.buildFormPdf({ font, bold, ag, people, form: formT, fsigs, images: {} }), "vendor-declaration-tenancy")).replace(/\s+/g, " ");
expect(/Is the property tenanted, or will it be before settlement\? Yes, it's tenanted now\.? Timothy McGuire noted It will be tenanted at the inspection on Wed, 18 November 2026; changed by Robert Smith\./.test(tt), "the tenancy: what Timothy McGuire noted and who changed it");
// against the form builder from before the inspection: declarations without Tim's notes (a plain one, and an older one whose
// answers came from the property file, pre: true) print exactly the same, page for page
if (BEFORE_INSP) {
  const B = await import("file://" + BEFORE_INSP);
  const formF = { ...form, data: { ...form.data, tenanted: "now", pre: { pegs: true }, answers: { ...stored, water: { a: "yes", d: "Town supply" } } } };
  for (const [nm, f] of [["plain", form], ["from-file", formF]] as [string, any][]) {
    const args = { font, bold, ag, people, form: f, fsigs, images: { FS1: png, FS2: png, FS3: png } };
    const nb = await NEW.buildFormPdf(args), ob = await B.buildFormPdf(args);
    expect(stable(await text(nb, "vd-now-" + nm)) === stable(await text(ob, "vd-before-" + nm)) && (await pages(nb)) === (await pages(ob)), "a declaration without inspection notes prints exactly as before (" + nm + ")");
  }
} else expect(false, "the form builder from before the inspection was not given");
let threw = false; try { await NEW.buildFormPdf({ font, bold, ag, people, form: { ...form, form_version: "VD-1999" }, fsigs, images: {} }); } catch (_) { threw = true; }
expect(threw, "an unknown form version is refused, never guessed");
const hh = (await text(await NEW.buildFormPdf({ font, bold, ag, people, form: { id: "F2", kind: "healthy_homes", form_version: "HH-2026-11", status: "signed", agent_data: { c: { ins3: { a: "N", n: "No underfloor insulation" } }, res: { req: "3.6" } } }, fsigs: fsigs.slice(0, 1), images: {} }), "healthy-homes")).replace(/\s+/g, " ");
expect(hh.includes("Underfloor insulation ≥R1.3 nationwide Compliant: N. No underfloor insulation") && hh.includes("Required: 3.6") && !hh.includes("Not yet signed by the Licensee"), "Healthy Homes PDF from Tim's stored measurements, no licensee line");

// 4b. The appraisal's permanent link (Tim, 28 November 2026: "Just the permalink", then "Make them one"): the one field is config.apprUrl
// (clause 23.1). When it holds our permanent link it prints on the front page too, in full, beside the appraisal basis; clause 23.1 prints
// the same value as it always has. Anything typed by hand prints in clause 23.1 only, as before. Every agreement without our link prints
// exactly as before: byte for byte against cef272c's builder with the clock held still.
const LINK = "https://packages.dunnerstunner.co.nz/onboarding/?appraisal=11111111-aaaa-4aaa-8aaa-000000000001&v=2";
const TYPED = "https://rbappraisals.example.com/robin";
const draftAg = (cfg: any) => ({ ...ag, status: "draft", signed_at: null, cooling_off_until: null, config: { ...config, ...cfg } });
const dArgs = (cfg: any) => ({ ...base, ag: draftAg(cfg), sigs: [], appendix: { set: NEW.APPENDIX_SET, reaGuide: null } });
const pagesOf = (t: string) => t.split("\f").map((x) => x.replace(/\s+/g, " "));
const withLink = pagesOf(await text(await NEW.buildAgreementPdf(dArgs({ apprUrl: LINK })), "draft-appr-link"));
expect(withLink[0].includes("Written appraisal (permanent link):") && withLink[0].includes("https://packages.dunnerstunner.co.nz/onboarding/") && withLink[0].includes("?appraisal=11111111-aaaa-4aaa-8aaa-000000000001&v=2"), "the front page prints the appraisal's permanent link in full");
expect(withLink.filter((x) => x.includes("?appraisal=11111111-aaaa-4aaa-8aaa-000000000001&v=2")).length === 2 && withLink[6].includes(LINK) && !withLink[6].includes("…"), "the same link prints in clause 23.1 (page 7) in full, and nowhere else");
const typed = pagesOf(await text(await NEW.buildAgreementPdf(dArgs({ apprUrl: TYPED })), "draft-appr-typed"));
expect(!typed[0].includes("Written appraisal (permanent link)") && !typed[0].includes("rbappraisals") && typed[6].includes(TYPED), "a typed address: clause 23.1 only, as before");
for (const [nm, cfg] of [["blank", { apprUrl: "" }], ["pending", { appr: "pending", apprUrl: LINK }], ["old key", { apprLink: LINK }]] as [string, any][]) {
  const t = pagesOf(await text(await NEW.buildAgreementPdf(dArgs(cfg)), "draft-link-" + nm.replace(/ /g, "-")));
  expect(!t[0].includes("Written appraisal (permanent link)"), "no link on the front page (" + nm + ")");
}
if (BEFORE_LINK) {
  const L = await import("file://" + BEFORE_LINK);
  const RealDate = Date, FIXED = RealDate.parse("2026-11-28T08:00:00Z");
  // the clock held still for both builders, so the creation date and the footer's time are the same
  class Still extends RealDate { constructor(...a: any[]) { if (a.length) super(...(a as [any])); else super(FIXED); } static now() { return FIXED; } }
  const typedSigs = oldSigs.map((x: any) => x.signer_role === "client" ? { ...x, snapshot: { ...x.snapshot, config: { ...config, apprUrl: TYPED } } } : x);
  const cases: [string, any][] = [["signed", base], ["signed-phase2", { ...base, sigs: newSigs, appendix: ap2 }], ["signed-typed-apprUrl", { ...base, sigs: typedSigs }],
    ["draft", dArgs({})], ["draft-typed-apprUrl", dArgs({ apprUrl: TYPED })]];
  (globalThis as any).Date = Still;
  try {
    for (const [nm, args] of cases) {
      const nb = await NEW.buildAgreementPdf(args), ob = await L.buildAgreementPdf(args);
      expect(nb.length === ob.length && nb.every((v: number, k: number) => v === ob[k]), "without our link, the agreement PDF is byte-identical to before (" + nm + ")");
    }
    // and the comparison bites: with our link the front page differs
    const nl = await NEW.buildAgreementPdf(dArgs({ apprUrl: LINK })), ol = await L.buildAgreementPdf(dArgs({ apprUrl: LINK }));
    expect(!(nl.length === ol.length && nl.every((v: number, k: number) => v === ol[k])), "the byte comparison notices the front page link");
  } finally { (globalThis as any).Date = RealDate; }
} else expect(false, "the agreement builder from before the appraisal link was not given");
// the emailed front page (fn/shared.ts frontPageTable, notify): our link in full beside "Given", nothing new otherwise
const SH = await import("file://" + root + "/fn/shared.ts");
expect(String(SH.APPR_LINK_RE) === String(NEW.APPR_LINK_RE), "the email and the PDF accept the same link");
const fpWith = SH.frontPageTable(draftAg({ apprUrl: LINK }), people), fpNone = SH.frontPageTable(draftAg({}), people);
expect(fpWith.includes(`Given. Asking price or median appraised value $875,000<br>Written appraisal: <a href="${LINK.replace(/&/g, "&amp;")}" style="color:#2B2A28;word-break:break-all">${LINK.replace(/&/g, "&amp;")}</a>`), "the emailed front page shows the link in full");
expect(fpNone.includes("Given. Asking price or median appraised value $875,000</td>") && !fpNone.includes("Written appraisal"), "without a link, the emailed front page is as before");
for (const cfg of [{ apprUrl: TYPED }, { appr: "pending", apprUrl: LINK }, { apprLink: LINK }]) expect(!SH.frontPageTable(draftAg(cfg), people).includes("Written appraisal"), "no link in the email: " + JSON.stringify(cfg));

// 5. The app shows the same Complaints procedure the PDF appends, and no em dashes anywhere
const app = Deno.readTextFileSync(root + "/onboarding/src/app.js");
const m = app.match(/const COMPLAINTS = (\{[\s\S]*?\n  \});/);
expect(!!m && JSON.stringify(new Function("return " + m![1])()) === JSON.stringify(NEW.COMPLAINTS), "app and PDF Complaints wording match");
const ft = app.match(/const FORM_TEXT = (\{[\s\S]*?\n  \});/);
expect(!!ft && JSON.stringify(new Function("return " + ft![1])()) === JSON.stringify(NEW.FORM_TEXT), "app and PDF form wording match");
for (const f of ["onboarding/src/app.js", "fn/pdf.ts", "fn/pdfload.ts", "fn/notify.ts"]) expect(!Deno.readTextFileSync(root + "/" + f).includes("—"), `no em dashes in ${f}`);
// 119: a second rate and a minimum print in section D and count in the example; agreed by tapping prints as that, with no drawn signature
{
  const cfg = Object.assign({}, config, { flat: "1000", thr: "100000", pct: "2", thr2: "600000", pct2: "1.5", min: "9000" });
  const tapSig = (id: string, pid: string, name: string) => ({ ...sig(id, pid, name, "2026-11-02T02:00:00Z", { config: cfg, signing_method: "Agreed by tapping", tap: { button: "I'm Test, and I agree to this agreement", code_used_at: "2026-11-02T01:50:00Z", where: "From their own link" } }), image_path: null });
  const t = (await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, config: cfg }, sigs: [tapSig("S1", "P1", "Jane Mary Smith"), oldSigs[1], agent], sigImages: { S2: png, S3: png } }), "tapped")).replace(/\s+/g, " ");
  expect(t.includes("The 2% applies up to $600,000, then 1.5% on any portion above that. The fee is never less than $9,000."), "the second rate and the minimum are on the front page");
  expect(t.includes("15,125.00"), "and in its example");
  expect(t.includes("Agreed by tapping, 2 Nov 2026") && t.includes('Tapped: "I\'m Test, and I agree to this agreement". From their own link, after a code sent to that email address'), "agreed by tapping is said, on the front page and in the execution record");
  expect(t.includes("Each client signed or agreed electronically") && (t.match(/Agreed by tapping/g) || []).length === 2, "only for the one who tapped");
}
// a rate on the whole price, and the kicker's two rows, on the printed form
for (const [name, fee, says, sum] of [["fee-whole", { aboveType: "whole", pct: "3", min: "9000", flat: "", thr: "" }, ["Not applicable", "The fee is never less than $9,000."], 0.03], ["fee-split", { aboveType: "split", pct: "1", thr: "400,000", pct2: "10", flat: "", min: "" }, ["1% of the first $400,000"], 0]] as [string, any, string[], number][]) {
  const cfg = Object.assign({}, config, fee, { ask: "650000" }), t = (await text(await NEW.buildAgreementPdf({ ...base, ag: { ...ag, config: cfg }, sigs: [], sigImages: {} }), name)).replace(/\s+/g, " ");
  for (const w of says) expect(t.replace(/ /g, "").includes(w.replace(/ /g, "")), `${name}: ${w}`); expect(t.includes(sum ? "19,500.00" : "29,000.00"), `${name}: the example`); expect(!t.includes("NaN") && !t.includes("undefined"), `${name}: nothing stray`);
}
console.log(JSON.stringify({ pagesBefore: await pages(before), pagesPhase2: n2, errs }, null, 1));
