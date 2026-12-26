# Share, update and withdraw a sent appraisal (migration 092)

Technical notes for Part 5 of APPRAISALS-BUNDLE-PLAN.md. The migration number is provisional.

## The rule
- `appraisal_vendor_ok` stays the one gate for sellers. Its rule is unchanged (sent to this email, and still an owner or contact on the
  property), moved word for word into `appraisal_owner_ok(copy, email)`. It now also says no to a withdrawn copy. A shared person never passes it.
- `appraisal_share_of(copy, email)` finds a live named share for that exact copy: not stopped, not past its 30 days, the seller who shared it
  still passes the seller's rule, the person is not a former owner, the copy is not withdrawn.
- `appraisal_signed_ok(copy, email, user)` is the one exception after a withdrawal: a seller who passes the seller's rule AND has signed an
  agency agreement on that property whose `config.apprUrl` is exactly this version's permanent link, their own signature made BEFORE that
  version was withdrawn. An agreement signed afterwards opens nothing, so a withdrawn price can't be reopened by signing.
- `appraisal_reader_ok(copy)` = any of the three. READING only: used by `vendor_appraisal_read`, `appraisal_vendor_can_read`,
  `vendor_appraisal_doc_open` and `vendor_doc_opens_mine`, and nothing else. No reader but a seller can act.
- Every refusal is the same "Not found", whatever the reason.

## Does a signed agreement reliably name its appraisal?
Yes, when the link was put there by "Use the latest sealed appraisal". `agreements.config.apprUrl` holds the exact permanent link
(chain and version); `guard_agreement_appr_link` (037) lets one of our links on only while the agreement is an unsigned draft, and only a
version really sent for that property; `guard_signed_agreement` freezes the config from the first signature. So the exception reads that one
value and compares it whole. It fails closed: free text, a link in any other form, a link without a version, a draft or cancelled
agreement, or one whose appraisal was "not yet given" (`appr` pending) opens nothing. 092 never writes to a signed agreement.

## Who gets what
People: **Seller** (sent this copy, still an owner or contact), **Shared** (a live share of this copy), **Stopped** (stopped, or past its 30
days; also a person whose seller has become a former owner), **Former** (a former owner), **Stranger** (anyone else signed in, including
someone who was passed the link). "Refused" is "Not found" or an empty answer, with nothing said about why.

| What returns or acts on a sealed appraisal | Seller | Shared | Stopped / run out | Former | Stranger | After a withdrawal: seller | ...a seller who signed an agreement naming it before the withdrawal | ...anyone it was shared with |
|---|---|---|---|---|---|---|---|---|
| `vendor_appraisals_mine` (the list) | listed | listed, "shared by" | not listed | not listed | not listed | listed as withdrawn: address only | listed as withdrawn | listed as withdrawn while their share would still be live |
| `vendor_appraisal_read`, the plain link | newest copy, own plan and questions | newest copy given to them, no plan, no questions, no word of a newer one | refused | refused | refused | notice only | notice, and which version their agreement names | notice only |
| `vendor_appraisal_read`, a version's own link or a copy's id | that copy | only a copy given to them | refused | refused | refused | notice only | the copy, read only: no plan, no questions | notice only |
| `appraisal_vendor_can_read` (repo-link: every photo, video, header) | files in that copy | files in that copy | no | no | no | no | files in that copy | no |
| `vendor_appraisal_doc_open`, `vendor_doc_opens_mine` (key and standard documents) | logged | logged, by name | refused | refused | refused | refused | logged | refused |
| `vendor_priorities_read`, `_save`, `_finish` | own answers | refused | refused | refused | refused | refused | refused | refused |
| `vendor_appraisal_proceed` (waits for a withdrawal under way, then looks again) | yes, newest only | refused | refused | refused | refused | refused | refused | refused |
| `vendor_appraisal_plan_save` | yes, newest only | refused | refused | refused | refused | refused | refused | refused |
| `vendor_appraisal_ask_update` (returns no content) | once out of date | once out of date | refused | refused | refused | yes | yes | yes |
| `vendor_appraisal_change_ask` ("Anything you'd like changed?") | refused | yes, capped | refused | refused | refused | refused | refused | refused |
| `vendor_appraisal_share`, `vendor_appraisal_shares` | yes | refused | refused | refused | refused | refused | refused | refused |
| `appraisal_share_stop` (closes every live share that person has of this appraisal) | any share of it | refused | refused | refused | refused | refused (it is closed already) | refused | refused |
| `prelistings` read directly, `pl_mine`, `pl_save` (Questions before we meet, which proceed fills with the price, method and campaign) | own row | no row | no row | as today | no row | own row, those three taken out | the same | no row |
| `qa_answers` read directly (priorities answers) | own answers only, never appraisal content | none | none | as today | none | own answers | own answers | none |
| `agreements` and what hangs off it (its people, lawyer links, files, forms) read directly, `lawyer-view` | their own agreement; holds the link, never the appraisal | none | none | as today | none | one taken back is a draft: they no longer read it or anything on it, and its lawyer links are closed; one signed is untouched | untouched | none |
| `claim_my_agreements` (runs each time they sign in) | ties them to agreements sent to their email, never to a draft | none | none | as today | none | one taken back is not claimed again; sent again, it is | the same | none |
| `vendor_sign`, `agent_sign_in_person`, `vendor_save`, `vendor_send_to_lawyer` and the rest behind `require_open` | their own sent agreement | refused | refused | as today | refused | one taken back: refused, even if they pressed at the same moment | the signed one stands | refused |
| `agreement_appr_link_ok` (putting a link on an agreement) | Tim only | - | - | - | - | a withdrawn version is refused | the signed one stands | - |
| `appraisal_event_mine`, `share_mail_mine` (which emails they may set going) | only what they did | only what they did | only what they did | only what they did | none | only what they did | only what they did | only what they did |
| Tables `appraisal_snapshots`, `_versions`, `_mail`, `_events`, `_vendor_plans`, `_doc_opens`, `_doc_mail`, `_priorities`, `named_shares`, `appraisal_withdrawals`, `appraisal_share_mail` | no rows | no rows | no rows | no rows | no rows | no rows | no rows | no rows |
| Storage buckets `appraisal-media`, `appraisal-video`, `property-files`, `header-library` read directly | no | no | no | no | no | no | no | no |
| `agent_*` functions (send, share, `agent_appraisal_shares_open`, withdraw, seal check, priorities in person, seen, unstick) | refused | refused | refused | refused | refused | refused | refused | refused |

Tim reads everything always: the sealed copy, its fingerprint check, the withdrawal and its private note.

Service only, called by the notify function: `appraisal_doc_opens_claim`, `appraisal_doc_opens_due`, `share_mail_take`, `share_mail_done`.
They return an address, names and Tim's or the seller's own words for an email, never the appraisal's content.

Other places checked: `repo_vendor_can_read` (016) and `vendor_timeline_read` (073) read the property's own files and dates, not a copy, and
a shared person is never a party to the property. `fn/repo_link_handler.ts` needs no change: it asks `appraisal_vendor_can_read` with the
person's own token. `fn/pdf.ts`, `appraisal_ai_handler.ts` and the reading functions are Tim's or work from agreements.

## Known limits
- A photo's link already handed out lasts up to 10 minutes after a stop or a withdrawal (`LINK_SECONDS`, as for sellers today). What is
  already on someone's screen, saved or printed can't be taken back.
- We can't tell that an email belongs to another real estate agent, so the page says it plainly instead.

## The records
- `named_shares`: one person, one thing. `kind` is 'appraisal' for now; `subject_id` is the thing (its chain) and `copies` the exact sealed
  copies. A sale and purchase agreement or an offer round is another `kind` with its own reading gate.
- `appraisal_withdrawals`: beside the seal. Covers every version up to `up_to_version`; a later one opens normally.
- `appraisal_share_mail`: one row per email, claimed once.
- `appraisal_events` gains shared, share_stopped, change_asked, withdrawn. A shared person's visits are ordinary 'opened' rows with their name.
- People: `person_links.source` gains 'named_share'.

## Which copy a shared person has
- A share holds exact copies. Someone left unticked when an updated version goes keeps the older one only, and both lists say so ("Can open
  version 1 until 15 February, not this one"), worked out by `named_share_opens` from the same rule that opens it.
- Sharing it with them again puts the newest copy on the share they already have, runs it for 30 days from then, and emails them. One row per
  person; it counts once towards the caps. Only a person who can already open this very copy is refused as "can already open this".
- `guard_named_share` lets the end date move later only together with a new copy, and only while the share is live.

## An agreement taken back
- Being a party is `agreement_people.user_id`, and `is_party` is what every policy on an agreement and its children asks. Taking one back
  clears it (and closes the lawyer links) on every agreement Tim leaves ticked, a draft of his own included.
- `claim_my_agreements` is the only thing that sets it, on every sign-in. 092 stops it touching a draft. Sent again, it is claimed again.
- Signing, saving, sending to a lawyer, signing in person and claiming each hold the agreement's row and look at its status again after any
  wait, so none can land on an agreement being taken back at that moment. Every other check in the signing functions is as it was.

## Caps
Per appraisal: 6 people with a live share, 20 shares ever. Per seller, over all their appraisals: 5 people in 24 hours. Per shared person: 3 change requests in 24 hours, 10 in all.

## Go-live order
0. Run tests/appraisal-sharing-practice.sql first. It says STOPPED, and runs nothing, if live's `claim_my_agreements`, `require_open`, `vendor_sign`,
   `agent_sign_in_person` or `vendor_appraisal_proceed` is not the text 092 was written from.
1. 089 and 091 first (they replace `appraisal_snapshot_build`; 092 doesn't touch it), then 092.
2. The notify function (it knows the new emails; the old page never asks for them).
3. The page. An older page still open keeps working: it sends no `whatChanged` or `shares`, and shows "This appraisal isn't here" for a notice
   it can't draw. So publish the page before Tim first withdraws anything.

## Notes on the withdrawal
- Questions before we meet: the price, method and campaign come out of every set tied to the appraisal: from "I'd like to proceed", linked to
  it, or made by Tim with its link in the link box. A set Tim typed with no link and no tie to the appraisal is left alone: the database can't
  know where its figures came from. What was taken out is kept in `appraisal_withdrawals.held` and shown on Tim's card.
- The screens are in app.js, in one block marked 092. Tim's: the Sent to the vendor card, Send, and appraisals/<id>/withdraw.
