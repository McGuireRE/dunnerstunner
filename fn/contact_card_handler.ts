// The contact-card edge function's request handling (fn/contact_card.ts is the deployed entry; migration 112). Tested by
// onboarding/tests/contact-card-fn.test.js with fakes.
//
//   GET or HEAD /contact-card/<any-name>.vcf    Tim's contact card (vCard 3.0, the one iPhones and Android phones both read)
//
// What is on it is what contact_card_public gives: what is switched on in About and contact, and nothing else. The name in the address is only
// what the phone calls the file. It takes nothing in, keeps nothing, and doesn't record who asked. Each network gets PER_MINUTE requests a
// minute from each running copy of this function.
//
// The message apps and the pages go on as web addresses with a name beside each ("WhatsApp"), as phones drop vCard's own social fields.
import { reportNet } from "./sales_report_handler.ts";   // the caller's network, IPv6 cut to its /64 (one rule for the public doors)

export const PATH_RE = /\/contact-card\/[A-Za-z0-9-]{1,80}\.vcf$/;
export const PER_MINUTE = 60;
export const MAX_NETS = 5000;
export const MAX_PHOTO = 400_000;   // bytes; his picture is made about 512 px square, well under this
export const PHOTO_MS = 4000;       // the card goes without his face sooner than keep a phone waiting

type Card = { name?: string; role?: string; company?: string; licence?: string; phone?: string; email?: string; photo_path?: string | null; office?: string; website?: string; facebook?: string; channels?: { key: string; value?: string }[] };
type Deps = { card: () => Promise<Card | null>; photo: (path: string) => Promise<Uint8Array | null>; now: () => number };

const str = (v: unknown) => String(v ?? "").replace(/[\u0000-\u001f\u007f\u2028\u2029]+/g, " ").trim();
const text = (v: unknown) => str(v).replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,");
// a New Zealand number as the rest of the world dials it (nzIntl in app.js)
export const intl = (v: unknown) => { const d = str(v).replace(/[^0-9+]/g, ""); return d.startsWith("+") ? d : d.startsWith("0") ? "+64" + d.slice(1) : d ? "+" + d : ""; };
// each message app's own address, the same as About and contact's buttons (CHANNELS in app.js)
const APPS: Record<string, [string, RegExp, (v: string) => string]> = {
  whatsapp: ["WhatsApp", /^\+?[0-9 ]{8,20}$/, (v) => "https://wa.me/" + intl(v).replace("+", "")],
  signal: ["Signal", /^\+?[0-9 ]{8,20}$/, (v) => "https://signal.me/#p/" + intl(v)],
  messenger: ["Messenger", /^[A-Za-z0-9.]{3,50}$/, (v) => "https://m.me/" + v],
  telegram: ["Telegram", /^[A-Za-z][A-Za-z0-9_]{4,31}$/, (v) => "https://t.me/" + v],
  discord: ["Discord", /^[A-Za-z0-9-]{2,32}$/, (v) => "https://discord.gg/" + v],
};
// "Ground Floor, 1 Example Street, Central Dunedin 9016" as street, town and postcode
export function place(v: unknown) {
  const parts = str(v).split(",").map((p) => p.trim()).filter(Boolean);
  if (parts.length < 2) return { street: parts[0] || "", town: "", code: "" };
  const last = parts.pop()!, m = /^(.*?)\s*(\d{4})$/.exec(last);
  return m && !m[1] && parts.length > 1 ? { street: parts.slice(0, -1).join(", "), town: parts[parts.length - 1], code: m[2] } : { street: parts.join(", "), town: m ? m[1] : last, code: m ? m[2] : "" };
}
// a line is 75 bytes at most; what is over goes on the next, after a space, and never in the middle of a letter
export function fold(line: string) {
  if (/^[\x20-\x7e]*$/.test(line)) return line.length <= 75 ? line : [line.slice(0, 75), ...(line.slice(75).match(/.{1,74}/g) || []).map((x) => " " + x)].join("\r\n");   // plain letters, so his picture is quick
  const enc = new TextEncoder(); if (enc.encode(line).length <= 75) return line;
  const out: string[] = []; let cur = "", size = 0;
  for (const ch of line) { const n = enc.encode(ch).length; if (size + n > 75) { out.push(cur); cur = " "; size = 1; } cur += ch; size += n; }
  return out.concat(cur).join("\r\n");
}
const base64 = (b: Uint8Array) => { let s = ""; for (let i = 0; i < b.length; i += 8190) s += btoa(String.fromCharCode(...b.subarray(i, i + 8190))); return s; };   // 8190 is a multiple of 3
const kindOf = (b: Uint8Array | null) => !b || b.length < 12 || b.length > MAX_PHOTO ? "" : b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff ? "JPEG" : b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47 ? "PNG" : "";

export function vcard(c: Card, photo: Uint8Array | null) {
  const name = str(c.name), cut = name.lastIndexOf(" "), L = ["BEGIN:VCARD", "VERSION:3.0"];
  L.push(`N:${text(cut > 0 ? name.slice(cut + 1) : "")};${text(cut > 0 ? name.slice(0, cut) : name)};;;`, "FN:" + text(name));
  if (str(c.company)) L.push("ORG:" + text(c.company));
  if (str(c.role)) L.push("TITLE:" + text(c.role));
  if (intl(c.phone)) L.push("TEL;TYPE=CELL,VOICE:" + intl(c.phone));
  if (/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(str(c.email))) L.push("EMAIL;TYPE=INTERNET,WORK:" + text(c.email));
  if (str(c.office)) { const a = place(c.office); L.push(`ADR;TYPE=WORK:;;${text(a.street)};${text(a.town)};;${text(a.code)};New Zealand`); }
  const links: [string, string][] = [];
  if (str(c.website)) links.push(["Website", /^https?:\/\//i.test(str(c.website)) ? str(c.website) : "https://" + str(c.website)]);
  for (const ch of Array.isArray(c.channels) ? c.channels : []) { const a = APPS[ch?.key], v = str(ch?.value); if (a && a[1].test(v)) links.push([a[0], a[2](v)]); }
  if (/^[A-Za-z0-9.]{3,50}$/.test(str(c.facebook))) links.push(["Facebook", "https://www.facebook.com/" + str(c.facebook)]);
  links.forEach(([label, url], i) => L.push(`item${i + 1}.URL:${url}`, `item${i + 1}.X-ABLabel:${label}`));
  if (str(c.licence)) L.push("NOTE:" + text(c.licence));
  const kind = kindOf(photo); if (kind) L.push(`PHOTO;ENCODING=b;TYPE=${kind}:` + base64(photo!));
  L.push("END:VCARD");
  return L.map(fold).join("\r\n") + "\r\n";
}

export function makeHandler(d: Deps) {
  const always = { "X-Robots-Tag": "noindex, nofollow, noarchive", "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer" };
  const say = (words: string, status: number, more: Record<string, string> = {}) =>
    new Response(words, { status, headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store", ...always, ...more } });
  let minute = 0, asked = new Map<string, number>();
  const busy = (net: string) => {
    const m = Math.floor(d.now() / 60000);
    if (m !== minute) { minute = m; asked = new Map(); }
    const n = (asked.get(net) || 0) + 1;
    if (asked.has(net) || asked.size < MAX_NETS) asked.set(net, n);
    return n > PER_MINUTE;
  };
  const face = async (path: unknown) => {
    if (!/^profile\/[A-Za-z0-9._-]{1,80}$/.test(String(path || ""))) return null;
    let t: ReturnType<typeof setTimeout> | undefined;
    try { return await Promise.race([d.photo(String(path)), new Promise<null>((r) => { t = setTimeout(() => r(null), PHOTO_MS); })]); }
    catch (_) { return null; } finally { clearTimeout(t); }
  };
  const answer = async (req: Request): Promise<Response> => {
    if (req.method !== "GET" && req.method !== "HEAD") return say("Not allowed", 405, { Allow: "GET, HEAD" });
    if (busy(reportNet(req))) return say("Too many requests. Try again in a minute.", 429, { "Retry-After": "60" });
    if (!PATH_RE.test(new URL(req.url).pathname)) return say("Not found", 404);
    let c: Card | null;
    try { c = await d.card(); } catch (_) { console.error("contact-card: the database didn't answer"); return say("Try again in a minute", 503, { "Retry-After": "60" }); }
    if (!c || !str(c.name)) return say("Not found", 404);
    const file = str(c.name).normalize("NFD").replace(/[\u0300-\u036f]+/g, "").replace(/[^A-Za-z0-9]+/g, " ").trim() || "Contact";
    // inline, not attachment: an iPhone then shows the card itself, with its own button to keep it
    // no-cache: what is switched off in About and contact is off the next card, not five minutes later
    return new Response(req.method === "HEAD" ? null : vcard(c, await face(c.photo_path)), { headers: { "Content-Type": "text/vcard; charset=utf-8", "Content-Disposition": `inline; filename="${file}.vcf"`, "Cache-Control": "no-cache", ...always } });
  };
  return async (req: Request): Promise<Response> => {
    const r = await answer(req);
    return req.method === "HEAD" ? new Response(null, { status: r.status, headers: r.headers }) : r;
  };
}
