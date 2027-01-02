// Tell Claude, the real one: the deployed entry (onboarding/TELL-CLAUDE-PLAN.md, migration 111). Deployed as `tell-claude` by a tiny index.ts that
// imports this file's raw GitHub URL pinned to a commit, with the gateway's JWT check OFF: Claude has no portal sign-in. It has a pass of its own, which
// the database checks on every call (claude_do), and which opens nothing but the tools below. The sign-in steps and the words are in tell_claude_core.ts.
// What each tool may do is decided in the database, not here. Nothing said or read is ever logged.
import { createMcpHandler, McpServer } from "npm:@modelcontextprotocol/server@2.6.0";
import { z } from "npm:zod@4.6.7";
import { admin } from "./shared.ts";
import { HOW, makeDoor, tell } from "./tell_claude_core.ts";

const rpc = async (fn: string, args: Record<string, unknown>) => { const { data, error } = await admin().rpc(fn, args); return { data, error: error ? { message: error.message } : null }; };

const REF = z.string().max(60).describe("A ref from find, like lead:… person:… or home:…");
const DAY = z.string().max(10).describe("A date as YYYY-MM-DD, New Zealand time. Work it out from what Tim said");
const LOOK = { readOnlyHint: true, destructiveHint: false, openWorldHint: false }, ADD = { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false };
type Tool = [name: string, title: string, description: string, shape: Record<string, z.ZodTypeAny>, hints: typeof LOOK | typeof ADD];
const TOOLS: Tool[] = [
  ["find", "Find someone or somewhere", "Find a lead, person or home on Tim's portal by name, street or whole phone number. People who aren't leads are found by name or number, never by street, and only their name comes back (their home too if two share a name). Always do this before filing. If more than one could be the one Tim means, ask him which.", { words: z.string().max(100).describe("A name, a street, or a phone number") }, LOOK],
  ["read_lead", "Read a lead's basics", "Read back an open lead: name, address, phone, email, last note and next step. For a lead you started, only the phone and email Tim gave you come back; any other is on their page, so tell Tim to open it. If it says do not contact, tell Tim.", { lead: REF }, LOOK],
  ["due", "Who is due a call", "The open leads with a next step due by today, or within some days.", { days: z.number().int().min(0).max(60).optional().describe("How many days ahead. Leave out for today and overdue") }, LOOK],
  ["add_note", "Add a note", "Add a note to a person, a home or a lead. For something Tim knows or noticed. For a call, visit or message that happened, use log_entry.", { about: z.array(REF).min(1).max(8), words: z.string().min(1).max(4000).describe("The note, in Tim's words, tidied") }, ADD],
  ["add_contact", "Add a phone or email", "Add a new phone number or email beside the ones already there. It never replaces the old one.", { who: REF, how: z.enum(["phone", "email"]), value: z.string().max(200) }, ADD],
  ["add_step", "Add a next step", "Add a next step with a date to a lead. If the lead already has one, changing it waits for Tim's yes.", { who: REF, words: z.string().min(1).max(200), due_on: DAY }, ADD],
  ["new_lead", "Start a lead", "Start a new lead. It checks for someone or somewhere already on the portal and may ask you to check with Tim first. Leave out anything he didn't say.", {
    kind: z.enum(["seller", "buyer"]).describe("seller: might sell. buyer: wants to buy"), name: z.string().max(200).optional(), address: z.string().max(300).optional().describe("The home that might sell, or where a buyer is looking"),
    phone: z.string().max(40).optional(), email: z.string().max(200).optional(), how_met: z.string().max(200).optional(), notes: z.string().max(4000).optional(),
    person: REF.optional().describe("Only after Tim says it is someone already there: their ref"), new_person: z.boolean().optional().describe("Only after Tim says it is somebody else"), different_home: z.boolean().optional().describe("Only after Tim says it is a different home") }, ADD],
  ["log_entry", "Draft a Diary entry", "Write up a call, visit or message that has already happened, as a draft. Tim keeps it on his Home. It is not in the Diary until he does.", {
    about: z.array(REF).min(1).max(8), how: z.enum(["call", "meeting", "sms", "email", "open_home", "door_knock", "letter", "direct_message", "note", "other"]), words: z.string().min(1).max(10000), on: DAY.optional().describe("The day it happened. Leave out for today"),
    next_step: z.string().max(200).optional(), next_step_due: DAY.optional() }, ADD],
  ["add_listings", "File a listing alert", "Only for the job that reads the new listing alert emails from realestate.co.nz and Trade Me (onboarding/LISTINGS-RUN.md): files the new homes in one email, all at once. Facts only. Never the agent's name, a photo or the advert's words. Not for a home Tim tells you about: that is a lead or a note.", {
    site: z.enum(["realestate", "trademe"]), email_id: z.string().min(1).max(200).describe("The email's own id, so the same email is never filed twice"), received_at: z.string().max(40).describe("When the email came, with its time zone, like 2026-12-20T08:15:00+13:00"),
    said: z.number().int().min(0).max(999).optional().describe("How many new homes the subject says there are. Leave out if it doesn't say"),
    homes: z.array(z.strictObject({ address: z.string().min(1).max(300), suburb: z.string().min(1).max(100), agency: z.string().max(150).optional(), method: z.string().max(100).optional().describe("How it is being sold, in the email's words"), price: z.string().max(100).optional().describe("The price line, in the email's words"),
      type: z.string().max(60).optional(), beds: z.number().min(0).max(50).optional(), baths: z.number().min(0).max(50).optional(), link: z.string().max(2000).optional().describe("The advert's own page on that site") })).min(1).max(60).describe("Every new home in the email, never one under Featured properties or promoted") }, ADD],
  ["ask_tim", "Ask for Tim's yes", "For anything that isn't adding: remove or change a phone or email, change a next step, or prepare an email or text. It waits on Tim's portal for his yes. Nothing happens until then.", {
    what: z.enum(["remove_contact", "change_contact", "change_step", "message", "other"]), who: REF, value: z.string().max(200).optional().describe("The phone or email it is about, as it is now"), new_value: z.string().max(200).optional(),
    how: z.enum(["email", "text"]).optional().describe("For a message"), words: z.string().max(4000).optional().describe("The message, the new next step, or what Tim is to decide"), due_on: DAY.optional().describe("For a next step") }, ADD],
  ["photo_link", "Get a link for photos", "When Tim has photos for a home: gives a link that opens that home on his portal, ready to add them.", { home: REF }, LOOK],
  ["undo", "Undo", "Take back something you filed. With no filing id it takes back the last thing filed, and only that. For an older one, give its filing id.", { id: z.string().max(40).optional().describe("The filing id you were given") }, ADD],
];

const mcp = (req: Request, pass: string) => createMcpHandler(() => {
  const s = new McpServer({ name: "Tim's portal", version: "1.0.0" }, { instructions: HOW });
  for (const [name, title, description, shape, annotations] of TOOLS) {
    s.registerTool(name, { title, description, inputSchema: z.object(shape), annotations }, async (a: Record<string, unknown>) => {
      const p = Object.fromEntries(Object.entries(a).filter(([, v]) => v !== undefined && v !== null).map(([k, v]) => [k, Array.isArray(v) ? v : String(v)]));
      const r = await rpc("claude_do", { p_pass: pass, p_what: name, p });
      if (r.error) console.log(`tell-claude ${name} fault`);
      const t = tell(name, r.error ? { error: "refused", words: "The portal didn't answer, so check before trying again." } : r.data as Record<string, never>);
      return { content: [{ type: "text" as const, text: t.text }], isError: t.bad };
    });
  }
  return s;
}).fetch(req);

Deno.serve(makeDoor({ base: `${Deno.env.get("SUPABASE_URL")}/functions/v1/tell-claude`, rpc, mcp, log: (l) => console.log(l) }));
