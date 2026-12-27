// Tell Claude, the test only: the deployed entry (onboarding/TELL-CLAUDE-PLAN.md). Deployed as `tell-claude-test` by a tiny index.ts that
// imports this file's raw GitHub URL pinned to a commit. The gateway's JWT check is OFF, because the test has no sign-in: it reads no
// secret, opens no database and keeps nothing, so there is nothing behind the door. The real one signs in as Tim. The words and rules are
// in tell_claude_test_tools.ts (tested without a network); the protocol is the official SDK, both versions pinned.
import { createMcpHandler, McpServer } from "npm:@modelcontextprotocol/server@2.6.0";
import { z } from "npm:zod@4.6.7";
import { makeDoor, makeTools, MAX_NOTE } from "./tell_claude_test_tools.ts";

const tools = makeTools({ random: Math.random, log: (line) => console.log(line) });
const out = (text: string) => ({ content: [{ type: "text" as const, text }] });
const look = { readOnlyHint: true, destructiveHint: false, openWorldHint: false };

const mcp = createMcpHandler(() => {
  const s = new McpServer({ name: "Portal test", version: "0.1.0" });
  s.registerTool("find_person", {
    title: "Find a person (test)",
    description: "TEST of Tim's portal, made-up people only. Finds a person or home by name or address. Call this before add_note.",
    inputSchema: z.object({ name: z.string().max(80).describe("A name or street, for example Pat") }),
    annotations: look,
  }, (a) => out(tools.find_person(a)));
  s.registerTool("add_note", {
    title: "Add a note (test)",
    description: "TEST of Tim's portal, made-up people only. Pretends to add a note to one person. Nothing is saved.",
    inputSchema: z.object({
      person: z.string().max(80).describe("The full name, exactly as find_person gave it"),
      note: z.string().max(MAX_NOTE).describe("The note in the user's words"),
    }),
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
  }, (a) => out(tools.add_note(a)));
  s.registerTool("photo_link", {
    title: "Get a link for photos (test)",
    description: "TEST of Tim's portal. Gives a link for the user to tap when they have photos to add.",
    inputSchema: z.object({}),
    annotations: look,
  }, () => out(tools.photo_link()));
  return s;
});

Deno.serve(makeDoor({ now: () => Date.now(), mcp: (req) => mcp.fetch(req) }));
