# Photos bundle (bundle B): brief for the build

Tim's yes to the drawings: 18 December 2026, 9:18am ("yes to all"), 9:25am and 9:31am. The order inside the bundle: 20 December,
3:05pm (the uploader ahead of "select several"; the editor, AI reading and ready-made mockups stay parked). The share preview
chooser: "ok. build it", 19 December, 12:37pm, kept in its place after the uploader. The bundle: 25 December, 7:45am (by voice,
all the queued jobs built side by side, live steps one after another).
Drawings: https://claude.ai/artifact/KMyU3Vfaj4jUatEsLPYuxk (select several, previews) and
https://claude.ai/artifact/A9gDHq2hJwiA4SQCJS3Kjn (step 1, one uploader).

Live is READ ONLY for this build: no migration applied, no rollback block run on live, no function deployed, until Tim's own
"ready" and then "put it live". The migration is `080_photos.sql` for now; the number is settled at go-live, as other threads are
building too. One migration for the whole bundle, additive. Stay inside photos: other threads are changing Leads, the Send
function and the sales report at the same time, so keep every edit there as small as it can be.

## Part 1. Previews
- `appraisal_media` gains `thumb_path` (null allowed), with the same kind of check `property_documents.thumb_path` has: it sits
  beside its photo, in the same comparable's folder. The guard on a sent appraisal is NOT loosened: a sent appraisal's rows are
  left exactly as they are and its photos simply show at full size.
- Every new comparable photo is shrunk on the phone with the store's own shrinker (`rqImage`, never a second one), long side
  1,920 px, with the 400 px preview. That includes photos brought from the Sales library and the for-sale list.
- Photos already on a DRAFT: the first time its Comparables screen opens, the page makes the missing previews quietly, one at a
  time, and files them. The stored photo itself is never changed or replaced. If one can't be made, the full photo shows as now.
  The listing-link fetch (an edge function) is not changed: its photos get their preview the same way.
- Every tile grid draws previews (Comparables, the mockup chooser and its order, home photos). The full photo loads only when it is
  opened, and in print, the preview of the vendor's page, and what is sealed: those must never use a preview.
- Everything that removes, copies or clears a comparable photo treats its preview the same: remove a photo, remove a comparable,
  delete a draft, an updated version's copies, and the for-sale library's 12 month clear-out (REINZ's licence). List each in
  the report with the line that handles it. A preview left behind after a licence clear-out is a fault.
- Where a photo came from is kept: a photo brought from the Sales library or the for-sale list is marked apart from one Tim uploads
  (`source` gains a value). Those are never to be read by AI (Tim, 18 December, 9:31am). No AI is in this bundle. Say in the report
  whether older library photos can be told apart, and mark them on drafts only if that is certain.

## Part 2. One uploader
- One way to prepare a picture and one way to send a file, used by every place Tim adds a photo or a video: the store (as now),
  a comparable's photos (one by one, the folder drop, the library's), the appraisal's header photo and intro and header videos, the
  Header library's clips and stills, About Tim's pictures. No second shrinker or upload code left in those places.
- A comparable's photo joins the same queue on the phone, so with no signal it waits and sends itself later, never twice (the
  photo's own key makes a repeat harmless, as `agent_repo_add` does). Videos are sent straight away, not queued: say so on screen
  only if there is no signal.
- LEFT ALONE, on purpose: every signature pad, the vendors' own uploads (identity papers), signed and generated PDFs, standard
  documents, imports. Do not touch signing code.
- Limits, file types and wording on each screen stay as they are unless this brief says otherwise.

## Part 3. One order per home, and select several
- One order per home's photos, kept with the photos (Tim, 15 December, 7:55pm: "Yes, set uniformly and updated everywhere, from
  wherever the selection is found"): `property_documents` gains a place number. Never moved photos follow the moved ones, in the order
  taken; a new photo lands last.
- One all-or-nothing database function saves a home's order. In the same step it re-orders (never adds to or removes from) the
  chosen photo list on that home's UNSENT appraisals, so what is sealed later follows. The Send function is not changed. Sent
  appraisals keep the order they were sent with.
- The order already on a draft is carried across once, in the migration. Two drafts on one home: the latest saved wins.
- A second all-or-nothing function saves a comparable's photo order and clears the old print mark in the same step (it replaces the
  page's separate writes, whose part-saved cases are noted on the plan, 16 December). Drafts only.
- The property file's photos show as the shared numbered tiles, by room, drag to order; tap one to open it, with Details, Share and
  Remove still reachable for one photo. The mockup, the first visit, the vendors' list and a lead's strip all read the one order. A
  lead's card shows the home's main photo unless Tim picked another (16 December, "5. yes"); with no order set, as today.
- Select: added once to DRAGORD's shared tiles, never a second chooser. Select, tick, "Select all" per room, a bar at the foot with the
  count, the actions and Done. Dragging is off while selecting. Reachable by keyboard, ticks announced.
  - A home's photos: Use on the mockup (only when the home has one unsent appraisal; more than one, ask which), Move to a room, Share with
    the vendors (asks once, with the count), Remove. Remove puts them in the Removed fold as now and shows Undo for a few seconds.
  - A comparable's photos, drafts only: Move to the front, Remove. A sent appraisal has no Select.
  - The mockup chooser: the same tiles with Select, "Add 3 to the mockup". Ones already on it carry a green label. They take their
    place in the home's one order (this follows 15 December; the drawing said tap order).
  - Several at once is one all-or-nothing database call that goes through the store's existing per-photo functions, so every rule they
    hold (what can be shared, generated records, whose file) still holds.
- Not the Sales library (16 December, "3. no"). Not the Quiet List (16 December, "4. yes"). A person's (buyer's) files stay as rows.

## Part 4. The sales report's share preview
- On the portal, Tim picks from a small Dunedin photo library (his own photos, added through the one uploader, marked as site photos;
  no new table) and sees it in the agreed layout C. Save makes the 1200 x 630 picture and puts it at one fixed public address, which the
  report's link preview names. The photo only: the words don't change. A "refresh on Facebook" link.
- Until he saves one, the preview stays exactly as it is now (`sales-report/share.jpg`). Changing the page's preview address must not
  leave a moment with a broken picture. Only Tim can write there; the public can only read that one picture.
- The photo credit is typed with each library photo and drawn on the picture.
- As built: the list of photos sits on `site_profile` (a photo in Photos and documents must belong to a property or a person, and that rule is not
  loosened); the photos are private, in `header-library` under `photos/`; the finished picture is `site-public/share/sales-report.jpg`.
- Go-live order for this part (a link preview can't try a second picture, so the page must never name an address with nothing at it):
  1. Apply 080. Nothing changes for the public. 2. Put the portal live with `SHARE_PICTURE = 0` (as committed): the report still names its own
  picture, and the new screen says so. 3. Tim opens Appraisals, Libraries and settings, Sales report picture, and saves one (or the original).
  4. `node onboarding/tests/share-picture-check.js` must say YES. 5. Only then set `SHARE_PICTURE = 1` in build.py, build, test, and publish
  `sales-report/index.html` here and in McGuireRE/portal. 6. Open the report in Facebook's checker and press Scrape Again.
- Facebook says it keeps a picture by its address and won't update one replaced at the same address. If it holds on to an old photo: add 1
  to `SHARE_PICTURE`, build, and publish the page in both places again. The picture's own address stays the same.
- Undo: `SHARE_PICTURE = 0`, build, publish the page in both places first; the database part can then come out, or stay unused.

## Every part
- Phone first: nothing scrolls sideways at 390 px; light and dark; laptop width too. Plain NZ English, no em dashes. Tests for each part,
  with the mock behaving as the database does. Update `000_schema_reference.md`. A practice block in `onboarding/tests/photos-practice.sql`
  that ends in `raise exception 'ROLLBACK ...'`, with a WHERE on every update, no scan of storage in a loop, done well inside 20 seconds.
- Nothing about a real client in code, tests or notes. `mock.js` and `app.js` can only be changed with the Edit tool.
- Commit each part on its own on this branch. Do not push.
