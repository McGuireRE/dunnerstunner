// "Save my contact" (migration 112, SMALL-BUNDLE-PLAN.md): Tim's contact card, as a file a phone offers to keep. The deployed entry; the
// request handling and the card's own text are in contact_card_handler.ts (tested without a network or database). Deployed like the others: a
// tiny index.ts imports this file's raw GitHub URL pinned to a commit, as `contact-card`. The gateway's JWT verification is OFF, because a
// phone opens the address like any link. Nothing on the card is private: it is what About and contact already shows the public, read each time.
import { admin } from "./shared.ts";
import { makeHandler } from "./contact_card_handler.ts";

Deno.serve(makeHandler({
  card: async () => {
    const { data, error } = await admin().rpc("contact_card_public");
    if (error) throw new Error("database");   // never the database's own words
    return data;
  },
  photo: async (path) => {
    const { data, error } = await admin().storage.from("site-public").download(path);
    if (error || !data) return null;
    return new Uint8Array(await data.arrayBuffer());
  },
  now: () => Date.now(),
}));
