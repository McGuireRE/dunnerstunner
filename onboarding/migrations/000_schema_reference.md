# Database reference (5 November 2026)

A snapshot of the live onboarding database (Supabase project hwpwyjxhdvlqrjwzxzqz), for builders. Read the live database
when in doubt. New changes go in numbered files beside this one (001_..., 002_...), each the exact SQL applied.

```
TABLE agents (email text, name text, created_at timestamptz)
TABLE agreement_events (id bigint, agreement_id uuid, at timestamptz, actor text, kind text, detail jsonb)
TABLE agreement_people (id uuid, agreement_id uuid, position integer, legal_name text, pref_name text, email text, phone text, user_id uuid, id_verified_at timestamptz, signed_at timestamptz, created_at timestamptz)
TABLE agreement_variations (id uuid, agreement_id uuid, number integer, status text, changes jsonb, summary jsonb, reason text, created_by text, created_at timestamptz, sent_at timestamptz, signing_mode text, signed_at timestamptz, withdrawn_at timestamptz, copy_sent_at timestamptz, copy_error text)
TABLE agreements (id uuid, ref text, address text, status text, agreement_version text, config jsonb, answers jsonb, legal jsonb, sent_at timestamptz, signed_at timestamptz, copy_sent_at timestamptz, cooling_off_until timestamptz, countersigned_at timestamptz, ended_at timestamptz, created_at timestamptz, updated_at timestamptz, copy_error text)
TABLE ai_calls (id bigint, at timestamptz, purpose text, model text, ok boolean, error text, input_tokens integer, output_tokens integer, files integer, agreement_id uuid, agent text)
TABLE aml_events (id bigint, aml_file_id uuid, at timestamptz, actor text, message text)
TABLE aml_files (id uuid, agreement_id uuid, person_id uuid, data jsonb, locked_at timestamptz, locked_by text, retain_until date, created_at timestamptz, updated_at timestamptz)
TABLE cancellation_requests (id uuid, agreement_id uuid, person_id uuid, requested_by text, reasons text, phone text, acks jsonb, user_agent text, requested_at timestamptz, within_cooling_off boolean, status text, agent_notes text, processed_at timestamptz, processed_by text, outcome text)
TABLE email_log (id bigint, agreement_id uuid, at timestamptz, kind text, recipients text, subject text, ok boolean, error text)
TABLE lawyer_links (id uuid, agreement_id uuid, token text, lawyer_name text, firm text, email text, sent_at timestamptz, first_opened_at timestamptz, last_opened_at timestamptz, open_count integer, expires_at timestamptz, emailed_at timestamptz, email_error text, sent_by text)
TABLE non_working_days (day date, label text)
TABLE prelisting_events (id bigint, prelisting_id uuid, at timestamptz, actor text, kind text, detail jsonb)
TABLE prelistings (id uuid, address text, contact_name text, contact_email text, status text, appraisal jsonb, answers jsonb, plan jsonb, question text, agreement_id uuid, user_id uuid, created_at timestamptz, updated_at timestamptz, invited_at timestamptz, proceeded_at timestamptz, submitted_at timestamptz, plan_published_at timestamptz, question_at timestamptz, accepted_at timestamptz)
TABLE prior_agency_notices (id uuid, agreement_id uuid, idx integer, agency text, agent_name text, email text, kind text, dated text, status text, reviewed_at timestamptz, sent_at timestamptz, sent_by text, sent_to text, sent_method text, send_error text, created_at timestamptz)
TABLE signatures (id uuid, agreement_id uuid, person_id uuid, signer_role text, signer_name text, image_path text, snapshot jsonb, snapshot_sha256 text, user_agent text, signed_at timestamptz)
TABLE variation_signatures (id uuid, variation_id uuid, agreement_id uuid, person_id uuid, signer_role text, signer_name text, image_path text, snapshot jsonb, snapshot_sha256 text, user_agent text, signed_at timestamptz)

FUNCTIONS (security definer unless marked)
agent_end_agency(a uuid, reason text) · agent_issue_variation(v, p_mode, p_image_path, p_snapshot, p_user_agent) · agent_new_variation(a) → uuid
agent_process_cancellation(rid, p_outcome, p_notes) · agent_send_to_lawyer(a, l_name, l_firm, l_email) → uuid · agent_set_legal(a, choice)
agent_sign_in_person(a, pid, p_image_path, p_snapshot, p_user_agent) → jsonb · agent_sign_variation_in_person(v, pid, ...) → jsonb · agent_withdraw_variation(v)
claim_my_agreements() → setof uuid (092: never a draft) · cooling_off_deadline(copy_given, unsolicited) [invoker] · is_agent() · is_party(a) · is_working_day(d) [invoker]
log_event(a, actor, kind, detail) · make_prior_notices(a) [internal] · on_agreement_signed() [trigger] · require_open(a)
pl_accept(p) → uuid · pl_mine(p) [internal] · pl_question(p, q) · pl_save(p, patch) · pl_signing_ready(p) → boolean · pl_submit(p, patch)
variation_after_sign(v) [internal] · vendor_forward_to_lawyer(a, l_name, l_firm, l_email) · vendor_request_cancellation(a, p_reasons, p_phone, p_acks, p_user_agent)
vendor_save(a, patch) · vendor_send_to_lawyer(a, ...) · vendor_set_legal(a, choice) · vendor_sign(a, p_image_path, p_snapshot, p_user_agent) → jsonb
vendor_sign_variation(v, ...) → jsonb · vendor_upsert_person(a, pid, p_legal, p_pref, p_email, p_phone) → uuid
Leftovers to tidy: is_prelisting_party(prelistings) is unused; on_agreement_signed() should have execute revoked from anon and authenticated.

ROW LEVEL SECURITY (every table has it on)
Agent (is_agent()) can read everything; writes go through the functions above or the agent policies.
Vendors (is_party(agreement_id)) read their own agreement, people, signatures, lawyer links, cancellation requests, prior notices, and issued variations.
Prelistings: the vendor reads their own by contact_email or user_id, while not closed. Writes only through pl_* functions.

TRIGGERS THAT PROTECT SIGNED RECORDS
guard_signed_agreement: once anyone has signed, address, answers and config can't change (except config.agent_notes).
guard_signed_person: a signed person's legal_name, email and position can't change.
guard_variation: an issued variation's terms can't change. guard_prior_notice: the signed notice text can't change.
signatures, agreement_events, aml_events: can't be updated or deleted. aml_files: locked files can't change.

STORAGE (bucket "private")
agreements/<agreement id>/signatures/... (vendors may upload their own signatures here) · imports/<batch uuid>/... (dropped-in documents, agent only)
```

## Added in phase 1 (migrations 001 to 003)
- `properties`: one record per property: address, title, owners on title, ownership, description, disclosures,
  `stage` (moves forward on its own; withdrawn when the last agreement ends or is cancelled), `cycle_at` (set when
  it starts again with new owners).
- `property_people`: the people on a property. `role` is owner (signs), contact (in touch, not a signer) or former
  (set aside: never deleted, never visible to vendors). `name_from` records where the legal name came from; a
  checked name (title, agreement, Tim) is never replaced by an informal one. Two people with different emails are
  never merged.
- `property_documents`: documents Tim drops in. Agent only.
- `prelistings.property_id`, `agreements.property_id`. Triggers keep the property current from the newest live
  agreement and from pre-listings; agreements are made from the owners only. Signed records are untouched.
- `agent_reopen_property(pid, new_owners)`: start a withdrawn or settled property again.
- Still to do with Tim's OK: drop the unused `is_prelisting_party(prelistings)`.

## Added in phase 2 (migration 005, written and tested in rollback blocks; to be applied with Tim's OK)
- `property_forms`: one per agreement and kind (`vendor_declaration`, `healthy_homes`), with `form_version`, `status`
  (draft, ready, signed), `data` (the vendors' answers), `agent_data` (Tim's Healthy Homes measurements),
  `countersigned_at` (the licensee signed the declaration), `filing_at` (the PDF is being made, claimed by one call),
  `document_id` (the filed PDF in `property_documents`, source 'generated') and `pdf_error`. Agent all; parties read.
- `form_signatures`: like `signatures`, can't be updated or deleted; `signer_role` client or agent (the licensee).
  The server adds the form's stored data to each snapshot before fingerprinting it.
- `guard_form`: once anyone has signed, the form's data can't change and it can't be removed. A direct write by a
  signed-in user can never set signed, countersigned, filed or being filed: only the functions below (and the edge
  function's service role, for filing) can.
- `guide_receipts`: the dated "Before you sell" receipt for the REA sale and purchase guide, with its version, file
  name (checked) and SHA-256. Permanent.
- Functions: `vendor_form_start(a, p_kind)`, `vendor_form_save(f, patch)` (declaration only, while unsigned),
  `vendor_form_sign(f, ...)`, `agent_form_sign_in_person(f, pid, ...)` (witnessed), `agent_form_countersign(f, ...)`
  (the licensee, after every vendor, declaration only), `vendor_guide_receipt(a, guide, version, file, sha256, ua)`.
  Signing needs the agreement still signed or countersigned, and a signature image uploaded for that form and signer.
- Form PDFs are printed from the stored form with the wording for its `form_version` (fn/pdf.ts FORM_TEXT).
- Agreement signatures from phase 2 carry `appendices` (Vendor Guide, Complaints, REA guide version and SHA-256) and,
  when the guide was shown, `rea_guides` (the receipt). No database change: they are part of the snapshot. Agreements
  whose first signature has no `appendices` print exactly as before. The server appends a guide only if it is
  listed in guides.json with that version and, when recorded, the same SHA-256.

## Added in phase 5 (migrations 009 and 010, written and tested in rollback blocks; to be applied with Tim's OK)
- `property_events`: a permanent record of stage changes on a property (`at`, `actor`, `kind` stage_changed or stage_back,
  `detail` with from, to and the reason). Agent reads; nobody writes directly; rows can't be changed or removed.
- `agent_set_stage(pid, p_stage, p_reason, p_confirmed)`: agent only. Needs `p_confirmed` true and an agreement that is
  countersigned. Moves signed to live, under_offer or sold; going back (sold to under_offer or live, under_offer to live) needs
  a reason; settled (from sold) and withdrawn end the agency by calling `agent_end_agency` on every agreement in force.
  Settled and withdrawn properties don't move (use `agent_reopen_property`). Logs to `property_events` and to the agreement's events.
- `campaign_stats`, `buyer_feedback`, `property_offers`: groundwork for the vendor reporting portal. Agent can read, add and
  correct; no vendor policy at all, so vendors see nothing; no delete. No screens use them yet.
- The review date is not stored as a field. It is worked out as the commencement (`config.start`, else the signing date) plus
  90 days, moved by any signed variation that changes `reviewUntil` (see `currentTerms` in app.js). Tim ticking a reminder off is an
  agreement event of kind `review_checked` with the date.

## Property inspection (migration 012, written and tested in a rollback block on the live project; to be applied with Tim's OK)
- `property_inspections`: Tim's walk-round of a property, before or after listing. `facts` (description and disclosure keys, as on
  the property file), `declaration` (Vendor Declaration keys to `{a, d}`, and `tenanted` to `{a}`), `notes` (one per section:
  outside, structure, inside, services, history, tenancy), `photos` (an empty list kept for later; nothing writes it yet),
  `applied` (what it wrote to the property file and what was there before), `conflicts` (facts an agreement in force holds
  differently, not written until Tim chooses), `resolved`, `sent_form_id` and `sent_at`, `status` (in_progress, finished),
  `created_by`, `started_at`, `finished_at`. Agent reads only; nobody writes directly; vendors have no policy, so they see nothing.
- Functions (agent only, revoked from public and anon): `agent_inspection_start(p_property, p_address)` (a new property at
  Appraisal from an address alone, refusing an address already on file, or an existing property; carries on an unfinished one),
  `agent_inspection_save(iid, p_facts, p_decl, p_notes)` (patches; a blank value clears; facts go to `properties` unless the newest
  agreement in force holds a different value), `agent_inspection_resolve(iid, p_key, p_use)` (inspection or agreement; an unsigned
  agreement is updated too, a signed one never), `agent_inspection_finish(iid)`, `agent_inspection_send(iid)` (after listing:
  starts or adds to the unsigned Vendor Declaration on the newest signed agreement; never replaces a vendor's answer, and returns
  those it kept so Tim sees the difference; refused once anyone has signed).
- Tim's notes in a declaration: `data.pre[k] = 'inspection'`, `data.noted[k]` (a copy of Tim's answer, for comparing),
  `data.insp = {id, on, by}`. Who dealt with each note is `data.checked[k] = {by, name, at, changed}` (the agreement person, their
  legal name, when, and whether the answer now differs from Tim's note, compared by value: choice and details, key order and an
  empty details field make no difference). Written only by `vendor_form_save`, never taken from the page: any change to the
  answer replaces whoever checked it with the person changing it; setting it back to Tim's answer is a check (`changed` false);
  ticking "This is right" checks the answer as it stands. A changed answer counts as dealt with for signing. Any other change to
  that answer (or to `tenanted`) clears it. On screen, in the locked view, in the signed snapshot and in the PDF each such answer
  reads "Noted by Timothy McGuire at the inspection on {date}; checked by {name}." or, if changed, "Timothy McGuire noted {his
  answer} at the inspection on {date}; changed by {name}." A Tenancy row is printed only when Tim noted the tenancy; declarations
  without notes print as before. Tim's own form page says the vendors check his notes on their own sign-in, with how many are left.
- `decl_same(x, y)`: two declaration answers compared by value (revoked from anon).
- `latest_inspection(pid)`: the newest inspection of this round of owners, with the declaration notes merged across all of them
  (newest answer per question, by the phone's time). `agent_inspection_save` takes `p_stamps` (the phone's time per answer): an
  older answer never replaces a newer one, and a refused answer is named in the error ("Not saved (d:pegs): ...").
- Replaced: `vendor_form_save` merges per key on the server (answers per question; only the vendor's own fields; `pre`, `insp`
  and confirmations never from the page; nothing unsent removed). `agreement_after` (002) is unchanged except that a blank
  answer on an agreement no longer wipes a value already on the property file (`pick_keep`).
- New triggers (additive; `guard_form` and the signature triggers are unchanged): `inspection_prefill_form` (a new Vendor
  Declaration, including one the vendors start with `vendor_form_start`, opens with the latest inspection of this round of owners),
  `guard_form_checks` (a direct write by a signed-in user, Tim included, can't add a declaration with answers, change its `data`
  at all, change a form to or from a declaration, or remove one; Healthy Homes `agent_data` is unaffected), and
  `form_sign_needs_checks` on `form_signatures` (a vendor signature is refused while any of Tim's notes is unconfirmed).

## Public council records (migration 013, written and tested in a rollback block on the live project; to be applied with Tim's OK)
- `council_lookups`: every public-records lookup (`asked`, `asked_norm` generated, `matched_address`, `council`, `status` ok, weak,
  choose, choose_unit, not_found, slow or unavailable, `result` jsonb as `fn/property_lookup_core.ts` returned it, `created_by`,
  `created_at`, `property_id` once tied). Written only by the `property-lookup` edge function (service role). Agent reads; nobody
  writes directly; vendors see nothing. Reused for 30 days; "Look again" makes a new one (at most one fresh lookup per address a minute).
- `council_use_log`: who used, removed or cleared which public-record values on which property, from which lookup, and when. Agent
  reads; nobody writes directly; vendors see nothing.
- `properties.found` (jsonb, per key: value, display, label, kind, note, source, source_name, source_url, as_of, as_of_label,
  fetched_at, field, written, matched_address, unit_address, council, used_at; never who used it or a lookup id) and
  `properties.provenance` (jsonb, per field title_ref, legal_description, pLand: where the value now on the file came from, its date
  label, and what the field held before, `was`). Written only by the functions below; `guard_found` refuses any other change.
  Readable by a party to the property (Tim's decision: rating information is public).
- Functions (agent only, revoked from public and anon): `agent_council_cached(p_asked, p_property)` (newest usable lookup under 30
  days that fits both the property's address and the address asked, never one tied to another property),
  `agent_council_accept(p_property, p_lookup, p_keys, p_replace, p_keep)` (values from the stored lookup only; refused when the
  lookup's address doesn't fit the property's; a different value on the file or the agreement waits for a choice; a draft agreement
  nobody has signed is brought into line, a sent or parked one is left alone, a signed one is never changed),
  `agent_council_remove(p_property, p_key)` (takes one value back out; the field gets back what it held before unless the agreement in
  force holds the public value). `agent_reopen_property` (replaced, same signature): new owners also start with no public-record
  values (cleared and logged). Helpers `council_norm`, `council_same`, `council_addr_key`, `council_addr_fits`, `council_lookup_fits`.

## ORC map server through the database (migration 015, written and tested in a rollback block on the live project; to be applied with Tim's OK)
- Why: maps.orc.govt.nz resets connections from the edge runtime; the database reaches it with pg_net (0.20.4, already installed).
- `orc_http_requests` (id = pg_net's request id, url, created_at): one small row per request made through `orc_http_start`. RLS on,
  no policy, revoked from anon and authenticated; only the two functions below touch it. Nothing removes its rows.
- `orc_http_start(p_url)` returns the request id: only `https://maps.orc.govt.nz/arcgis/rest/services/...` (no "..", plain URL
  characters, 2,000 at most); one GET queued with a 5 second timeout (sent once the call has committed).
- `orc_http_result(p_id)`: only for an id recorded by `orc_http_start`; `{pending: true}` until pg_net has the answer, then
  `{status, json}` with the parsed JSON object only, or `{status, error}` for a timeout, a network failure, a status outside 2xx,
  over 2,000,000 characters, or anything that isn't a JSON object.
- Both security definer, service role only (revoked from public, anon and authenticated). pg_net follows redirects and that can't be
  turned off; what comes back is still only accepted as a JSON object. The http extension was tested and is not used.

## Photos and documents on the property file (migration 016, written and tested in a rollback block on the live project; to be applied with Tim's OK)
- `repo_kinds` (kind, folder, position, shareable, exportable): the kinds of item, DwellHub's document type names and folders one to one
  (title, council, plans, reports, work, systems, insurance, photos, rental, valuation, other), plus folder `agency` (never exported;
  Appraisal, Offer, Identity document, AML record, CRM export and the Sale and purchase agreement are never shared). Read by any
  signed-in user; nobody writes it. The same list is `KINDS` in `src/repo-core.js` (the test compares them).
- `property_documents` gains `folder` (set by the database from the kind), `title`, `issued_on`, `mime_type`, `size_bytes`, `sha256`,
  `thumb_path`, `bucket` ('private' for everything before; 'property-files' for uploads), `client_key` (unique: the phone's key for the
  item), `inspection_id`, `room`, `caption`, `taken_at`, `width`, `height`, `shared_at`/`shared_by`, `archived_at`/`archived_by`, `updated_at`.
- `guard_property_document` (before insert, update, delete): no row is ever deleted (Remove archives); a generated document never
  changes; path, bucket, source, key, inspection, fingerprint, size and type never change once set; only a shareable kind, not
  archived and not generated, can be shared; removing unshares; a file in property-files sits under its own property.
- `property_document_events`: permanent (added, changed, shared, unshared, archived, restored, exported), written by the
  `log_property_document` trigger and the export; agent reads.
- Functions: `agent_repo_add(p_property, p_item)` (checks the stored file's size and type in storage, the path by key, the kind, a
  fingerprint; the same key returns the same row), `agent_repo_set(p_id, p_patch)` (kind, title, issued_on, room, caption),
  `agent_repo_share(p_id, p_on)` (only items in property-files), `agent_repo_archive(p_id, p_on)`,
  `agent_property_export(p_property, p_details default false)` (the "mre.property/1" JSON, `schema/mre.property-1.schema.json`; the
  vendors' written disclosure details only when p_details, otherwise named in `left_out.withheld`), `repo_party(pid)` (an owner on
  the property now, or a person on an agreement made in this round of owners; not contacts, not the pre-listing contact, not
  earlier rounds), `vendor_repo_list(p_property)` and `repo_vendor_can_read(name)` (items shared in this round, to `repo_party`
  only), `repo_shareable`, `repo_mime_ok`, `repo_object` (internal).
- `agent_reopen_property` replaced: the 013 body plus, for new owners, every shared item unshared (logged).
- Indexes on `path` and `thumb_path`; TRUNCATE revoked from anon and authenticated.
- Storage: bucket `property-files` (private, 25 MB, PDF, JPEG, PNG, WebP, Word, Excel, text and CSV). Agent reads and adds under
  `properties/<id>/docs|photos/`; no update or delete policy, and no vendor policy: vendors get a 600-second link from the
  `repo-link` edge function (`fn/repo_link.ts`, gateway JWT on), which asks `repo_vendor_can_read` with their own token.

## 017 Wellbeing (19 November 2026)
- `wellbeing_docs` (user_id, path, body jsonb, updated_at; primary key user_id + path). Tim's personal wellbeing app at
  `/wellbeing/`. `path` is `config/main` or `days/YYYY-MM-DD`. One policy, `wb_own`: the signed-in agent reads and writes
  only their own rows. Vendors and anon have no access. `wellbeing_touch` trigger sets `updated_at`.

## 018 The offer form (offers phase 1, 23 November 2026; written and tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project. The live rollback run must happen, with Tim's approval, before 018 is applied)
- `offer_links` (property_id, token 43 url-safe characters, open (default false), province (holidays for working days), chattels
  (the list Tim types; buyers see it), opened_at, closed_at, regenerated_at, updated_by). Agent reads; nobody writes directly.
- `offer_settings` (one row: ks_warn_working_days default 15, ai_daily_cap default 40, net_salt never readable by signed-in users).
- `offer_clauses` (Tim's own wording for electrical, technical, sale, sdd; REINZ conditions are never held). Agent reads.
- `offer_events`: permanent record (link made, opened, closed, regenerated, province, chattels; offer submitted, read, corrected with
  before, after and note, status, gap override). Agent reads; rows can't be changed or removed.
- `offer_hits`: rate limiting for the public door (hashed network address only). No policy at all; kept two days.
- `property_offers` gains source (manual, buyer, agent), submission (what was sent, never changed), details (as it stands),
  kiwisaver, lawyer_approval, needs_date_help, related_party, province, as_at, read_at/by, status_at/by, gap_override_reason/by/at,
  net_hash, notified_at, notify_error, suspected_spam (the form's hidden field was filled: kept, shown apart, nobody emailed).
  `guard_offer`: no offer is ever deleted; submission, source, property and net_hash never change; outside the functions a form
  offer may change only notes and expires_at; a 'manual' row (010) can't later be given a submission, details or the spam flag.
  `offer_events` and `property_offers` can't be truncated (statement triggers).
- Rate limits (offer_public_submit): 3 per network in 10 minutes and 10 a day; 60 per property in 10 minutes and 200 a day; 1000
  a day across all properties. Refusals name the limit (busy_network, busy_property, busy_site). Tokens that aren't live are
  counted per network (at most 30 an hour recorded) and never block a live token.
- Offer details (jsonb, `offer_clean`): email, phone (the buyer's own, never on the agreement), seen_docs, sign, price, settlement
  ({kind relative, days} or {kind date, date}), conditions ([{key, days or date, detail, wording, request, ai}]), lawyer_approval,
  sale_address, kiwisaver, entity, nominee, purchasers ([{first, last, email, phone}], 1 to 12), comments, lawyer ({firm, person,
  email, phone}, kept apart from the buyer's details), related, date_help, privacy, chattels_add, chattels_exclude,
  chattels_listed (from the link, never the page), gst_registered, gst_number, v.
- Public door, service role only (the offer-public edge function): `offer_public_info(token, net)`, `offer_public_submit(token,
  offer, net, spam)`, `offer_public_ai_claim(token, net)`, `offer_public_notified(offer, error)`. Anon and signed-in users can run none.
- Tim: `agent_offer_link(property, action get|open|close|regenerate|province, province)` (open only at signed, live or under
  offer), `agent_offer_add`, `agent_offer_correct(offer, details, note)`, `agent_offer_status(offer, withdrawn|lapsed|received, at,
  note)`, `agent_offer_read`, `agent_offer_gap(offer, reason)`, `agent_offer_settings(ks_days)`, `agent_offer_clause(key, wording)`,
  `agent_offer_chattels(property, items)`, `agent_offer_not_spam(offer)` (out of "Possible spam": a new unread offer, recorded). Vendors: no policy and no function: they see nothing.

## 019 Drafting offers onto the REINZ blank (offers phase 2, 23 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `repo_kinds` gains 'REINZ agreement blank' (agency, not shareable, not exported). `guard_blank_document`: a blank keeps its kind and
  is never shared; no other item becomes one. In `src/repo-core.js` it is in `SPECIAL_KINDS`, not the general uploader's list.
- `offer_blanks` (property_id, document_id unique, sha256 and size from the filed item, file_name, pages, sizes [[w,h]...], edition,
  edition_checked via `offer_edition_ok`). `offer_blank_maps` (blank_id, version, places, proposals with Tim's decisions, chattels,
  notes, missing, approved): every save a new version. `offer_blank_reads` (the AI's proposals, from the edge function).
- `offer_terms` (key, title, kind further_term or printed, clause number, wording (Tim's own only), wording_from (his offer_clauses
  key or custom), rule {when, strike_when_unused, where}, position, active) seeded with deposit_nzret 21.2, deposit_kiwisaver 21.3,
  lawyer_approval 22.0, electrical, technical, sale, sdd, custom, chattels. Switched off, never removed. `offer_term_changes`.
- `offer_drafts` (offer, property, number, blank and its sha256, map, details from the server, Tim's edits, placed, needs, path,
  sha256, size, note). `offer_draft_approvals` (draft unique, sha256, by, at). `offer_lawyer_lookups` (offer, firm, person, model,
  ok, result with each value's source).
- `offer_file_hashes` (path, sha256, size, confirmed_by, confirmed_at): the fingerprint of a stored blank or draft, worked out by the
  offer-draft edge function from the file itself (`offer_file_confirm`, service role). `agent_blank_add` and `agent_draft_add` accept
  only a fingerprint and size confirmed here. The edition, page sizes, places, what was placed and which items block come from Tim's
  screen and are trusted as such.
- All of these: agent read only; nobody writes directly; rows can't be changed or removed (`guard_offer_record`) or the tables
  emptied; vendors and anon see nothing.
- Functions (agent): `agent_blank_add(document, pages, sizes, edition)`, `agent_blank_map_save(blank, places, proposals, chattels,
  notes, missing, approve)` (approving sets the offer form's chattels), `agent_offer_term(key, title, wording, rule, position,
  active)`, `agent_draft_add(offer, map, path, sha256, size, placed, needs, edits, note)` (the newest approved map, the stored file
  checked), `agent_draft_approve(draft, sha256, checked)` (newest draft, the offer unchanged since, the newest approved
  places of the newest usable blank, nothing blocking except "ackable" items Tim ticked as checked, kept in `offer_draft_approvals.checked`), `agent_lawyer_use(lookup, keys)` (email and phone
  only, from the stored lookup). Service role (offer-draft): `offer_ai_read_save`, `offer_lawyer_save`, `offer_file_confirm`.

## 021 Condition timing (built as 022) and the review screen (24 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_clean` replaced: a condition may be `{key, after, days}` (within N working days, 1 to 250, of the date the condition `after`
  on the same offer is satisfied or waived); refused when it waits for itself or a condition not on the offer, loops, or runs more
  than three steps. `line_up: true` kept when the buyer asks for all conditions on the same day. Old `{days}`/`{date}` unchanged.
- `offer_box_ok(box, sizes, min)`, `offer_draft_edits_ok(edits, sizes)`: the shape of Tim's review-screen edits (marks, moves,
  added_terms, term_order, retired_numbers, term_timing); marks and moved places on a page of the blank. Not callable by users.
- `agent_draft_add` replaced: 019's, plus `offer_draft_edits_ok`.
- `offer_agent_ai_claim(actor, purpose)`: the daily cap (offer_settings.ai_daily_cap) for Tim's clause writer. One claim at a time
  (advisory transaction lock); counts ai_calls ('offer clause draft') since midnight NZ and, under the cap, inserts a reservation row
  (ok false, error 'pending') and returns its id. `offer_agent_ai_done(id, ok, error, in, out)` finishes that row after the model call.
  Both service role only.
- `offer_draft_edits_ok` also checks extra_terms (at most 60; a string up to 4,000, or {id, title up to 200, text up to 4,000, ai}),
  term_order entries (ids), items (id keys, text up to 4,000) and custom_wording.
- `agent_offer_correct(offer, details, note, expected)`: 018's correction, refused unless the offer's details are still `expected`
  (checked under the row lock). For corrections from the review screen.

## 022 Table privileges (24 November 2026, live)
- anon and authenticated lose TRUNCATE, TRIGGER and REFERENCES on every public table, and on tables made later by postgres. Revoke only.

## 023 Purchaser signing (offers phase 3, built as 020, 24 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_events` gains `chain` (the offer id, or `p:` and the property id), `seq`, `prev_hash`, `body` (the exact text fingerprinted) and
  `hash` = SHA-256 of prev_hash, a new line and body, set by the `offer_event_chain` trigger. Earlier events have none. `offer_chain_verify`.
- `offer_hits` kind check widened: also 'sign_code' and 'sign_try' (per-network limits on emailing and typing signing codes).
- `offer_signings` (draft, method in_person or link, pages, places and their SHA-256, cca_pages, status ready, signing, held, complete,
  locked, replaced or cancelled; one live signing per draft). `offer_signers` (per purchaser: name and own email from the draft's details; token, code and session as
  fingerprints only, never readable by signed-in users; consent, drawn signature and initials, ID type, witness, finished, seen_sha256,
  user agent, network fingerprint, void). `offer_sign_taps`, `offer_sign_receipts` (cca, sale_purchase), `offer_sign_marks` (note,
  strike, cross, reinstate), `offer_sign_reviews`, `offer_sign_asks`, `offer_rounds` (Round 1: path, server-confirmed SHA-256, execution
  record, chain_last). Agent read only; nothing written directly; signings and signers change only through the functions; everything
  else never changes; no table can be emptied; vendors and anon see nothing.
- Tim: `agent_signing_release`, `agent_signing_start`, `agent_signing_consent`, `agent_signing_receipt`, `agent_signing_marks`,
  `agent_signing_tap`, `agent_signing_finish` (ID type, or known_to_tim), `agent_signing_mark`, `agent_signing_review`,
  `agent_signing_cancel` (change the method before anyone starts), `agent_offer_chain_check`.
  Service role (offer-sign): `offer_sign_issue`, `offer_sign_open`, `offer_sign_code`, `offer_sign_verify`, `offer_sign_state`,
  `offer_sign_consent`, `offer_sign_receipt`, `offer_sign_marks`, `offer_sign_tap`, `offer_sign_ask`, `offer_sign_finish`,
  `offer_round_material`, `offer_round_lock`.

## 024 Presentation and counteroffers (offers phase 4, built as 021, 24 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_documents` (offer, number, draft and its sha256, status open, closed or agreed, closed_at/by/reason, agreed_at; one open per
  offer; changed only from open through the functions). Made when a Round 1 locks. `offer_agreements` (offer unique, document, round,
  path, sha256, size, agreement_date, date_text, accepted_at, record, chain_last, confirmed_by): never changed or removed.
- `offer_signings` gain round_no, side (purchaser or vendor), document_id, base_round_id (one live signing per draft and round).
  `offer_signers` gain person_id. `offer_rounds` gain document_id, doc_round, side, base_round_id, changes, lifted, outstanding (number
  keeps counting for the offer). `offer_sign_marks.kind` may be 'insert'; `offer_sign_receipts.guide` may be 'chattels'.
- Tim: `agent_round_present(offer, method, places, checked, note)`, `agent_round_change(signer, id, kind, page, geometry, target, places)`,
  `agent_offer_layers(offer, document)`, `agent_document_close(offer, reason)`, `agent_negotiation_withdraw(offer, side, at, note)`;
  `agent_offer_status` now stops signings in progress. Service role (offer-sign): `offer_sign_change`, `offer_agreement_material`,
  `offer_agreement_lock`; `offer_round_material` and `offer_round_lock` serve every round. Vendors: no policy and no agent function.
- After review: `offer_signings.status` may be 'withdrawn' (a side withdrew or declined). `offer_sign_reviews` gains `kind` (review or
  change) and `changed_by`; `reviewed_by` is for Tim's re-approvals only. `offer_hits.kind` may be 'sign_change'. `offer_settings` gains
  `resign_every_round` (default false; `agent_offer_negotiation_setting`). `offer_agreements` gains `round_sha256`, `draw_version` and
  `terms` (the agreed terms for later phases). `agent_offer_correct` refuses once agreed. `offer_private_hit` also checks
  `agreement_people`. Withdrawing, declining or lapsing closes the open document.
- Tim's answers: `offer_settings.link_changes_default` (default false, Tim, 24 November 2026; `agent_offer_link_changes_default`) and `offer_signings.link_changes`
  (set when Tim presents a round, `agent_round_present(..., p_link_changes)`); `offer_sign_change` refuses when it is off.
- Merged with main (branch `offers-live`): `offer_sign_state` also gives `signing.terms` (the newest draft's `term_last`, `retired_numbers`
  and further terms style; 23.0 style when the draft has no further terms), for a new further term in a counteroffer. 024's
  `agent_offer_correct(offer, details, note)` is the live 018 body plus the agreement refusal; 021's 4-argument version is unchanged.
- Emails as drafts (Tim, 24 November 2026; folded into 024): `offer_mail_drafts` (offer, signing, signer, agreement, kind sign_link,
  reopened, agreed_purchasers or agreed_vendors; to, cc, subject, body, attach; status draft, sent or void; reviewed, edited, sent and
  set-aside stamps; changed only through the functions and never once sent) and `offer_mail_log` (exactly what was sent, never changed).
  Tim: `agent_mail_draft_add`, `agent_mail_draft_edit`, `agent_mail_draft_review`, `agent_mail_draft_void`. Service role (offer-sign):
  `offer_mail_draft_sys` (reopened), `offer_mail_take` (a signing link's token is made here), `offer_mail_done`. Internal:
  `offer_mail_allowed`, `offer_mail_side_hit`, `offer_mail_check`. `link_changes_default` now defaults to false.
  `offer_sign_current` gives a party no reason beyond "no longer being signed". `agent_signing_release` refuses a draft without
  `term_last` or term boxes; `offer_sign_do_change` refuses a taken counteroffer term number. 023 adds `agent_signing_turn_ok`; its
  `agent_signing_finish` takes no identity choice as well; `offer_sign_places_ok` counts only block signatures.
- Second review (24 November 2026): a draft is 'sending' between `offer_mail_take` and `offer_mail_done`, and `offer_mail_log` rows go
  pending, then sent, failed or unconfirmed (only that outcome is ever filled in, once). `offer_mail_done(draft, log, actor, ok, error)`;
  `agent_mail_draft_unstick` (Tim checked a send that may have gone did not arrive). Sending refuses marked blanks. The vendors' agreed
  email may go only to this negotiation's vendor signers and the vendors' lawyer.
- Freeze and withdrawal (Tim, 24 November 2026): `offer_holds` (kind freeze | withdraw; side and person who directed a withdrawal;
  reason; told_at and told_how in_person | phone | email | link_request; request_id; made_by/at; a freeze lifted once with a note; a
  withdrawal never lifted; no delete) and `offer_requests` (a party's own request from their signing link: kind freeze | withdraw,
  reason_key from the list or 'other', reason, handled once as freeze | withdraw | carry_on). Both read by Tim only, written only by
  the functions (`guard_offer_hold`). `offer_hold_active(offer)`; `offer_sign_current` gives the neutral line while one is active, so
  every signer action, code, link and in-person turn stops; a requester alone is stopped by `offer_sign_ready` and `offer_sign_stop_for`
  ("Your request has gone to Tim. He will contact you straight away."). `agent_offer_freeze(offer, reason, asked_by, request)`,
  `agent_offer_unfreeze(offer, note)`, `agent_offer_withdraw_now(offer, side, person, reason, told_at, told_how, request)` (runs
  `agent_negotiation_withdraw`, then a permanent hold), `agent_offer_request_carry_on(request, note)`, and
  `offer_sign_request(token, session, kind, reason_key, reason, net)` (service role; the edge function then emails Tim at once).
  Presenting, releasing, the agreement and signing emails are refused while a hold is active. Mail kinds `withdraw_party` (the side
  that directed it and its lawyer) and `withdraw_lawyer` (the other side's lawyer only); `offer_mail_side(kind, signer, offer)`.
  023: `offer_sign_code` and `offer_sign_verify` refuse ('stopped') once `offer_sign_current` gives a reason.
- Deposit holder (Tim, 24 November 2026): `offer_deposit_holders` (append-only; holder nzret | vendor_lawyer | other with its text;
  recommended; kiwisaver; warned; by_default, true when the recommendation was used for the emails before Tim chose; with the
  agreement) and `agent_offer_deposit_holder(offer, holder, other, p_default)`. The newest row stands.
- Final review (25 November 2026): `withdraw_party` to the vendors goes only to this negotiation's vendor signers and the property's
  owners (`property_people.role = 'owner'`; never a contact or former owner). `offer_sign_request` locks the signer and allows one open
  request at a time. `offer_sign_ask` (and decline) refuses while frozen, withdrawn or with a request open; 023's `offer_sign_code` and
  `offer_sign_verify` use `offer_sign_stop_for` (023 defines it; 024 adds holds and requests). `offer_sign_do_finish` locks the offer,
  then the signing, then the signer, so a finish can't complete after a freeze. `agent_offer_withdraw_now` checks the request is this offer's.
- One lock order everywhere (25 November 2026): the offer row first, then the signing (or draft), then the signer. Party and service
  steps take the offer FOR KEY SHARE first (`offer_lock_by_signer`, `offer_lock_by_signing`, 023); Tim's functions that change the
  offer's state (present, close, status, withdraw, withdraw now, freeze, unfreeze, correct, release, round and agreement locks, new
  email drafts) take it FOR UPDATE first. `offer_sign_ready` and `offer_sign_stop_for` give the neutral line before "replaced" once a
  hold is active, since a withdrawal voids places too.
  `offer_sign_ask` (Ask Tim for a change, Decline) takes the offer first too, and 024 redefines 019's `agent_draft_approve` word for
  word (checked against the live body by fingerprint) with the offer FOR UPDATE first; `agent_offer_deposit_holder` takes it FOR UPDATE.


## 025 The agent's own contact details, and the agreed copy emailed to Tim (Offers fixes 2, 25 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_settings.agent_phone` (default 027 562 7207) and `offer_settings.agent_email` (default hello@timmcguire.co.nz): the phone and email
  Tim's emails carry, in one place in the database (src/mail-core.js `TIM_PHONE` and fn/shared.ts `TIM_EMAIL` hold the same; a test keeps
  mail-core's equal to the default).
- `offer_agent_own()` → (emails text[], nsn text): every email in `agents` plus `agent_email`, and `agent_phone` as its national significant
  number (`offer_nsn`). Service role and definer functions only.
- `offer_mail_side_hit(offer, forbid, text)` redefined: as 024, except that a party email or phone equal to the agent's own is skipped
  (Tim's sign-off in an email to the purchasers on a property where Tim is the vendor, and the other way round). A real party's own phone
  or email is still refused; everything else is identical.
- `offer_agreed_notice_material(offer)` → jsonb (service role only; read only): the agreement (date, date text, fingerprint, path, size,
  terms), the address, the province, KiwiSaver, the draft's price place, the document's layers up to the agreed round (with every change's
  shape), and the newest deposit holder. The offer-sign function uses it to email Tim the locked dated copy when he confirms the agreement
  (and again from "Email me the agreed copy again"). Never used for an email to a party.
- After review: `offer_agent_contact()` → { phone, email } (service role), so the offer-sign function's wording reads the row at run time
  (Tim's screen reads `offer_settings` itself); `offer_agreed_notice_material` also gives `agency_agreement_id` (the property's newest
  signed agency agreement), so the agreed-copy email_log rows are filed with it; `offer_integrity_alarm(offer, what, detail)` (service
  role) puts an `integrity_alarm` event on the offer's hash-chained timeline when a stored copy doesn't match its fingerprint.
- `grant select (agent_phone, agent_email) on public.offer_settings to authenticated` (column privileges; never the salt).
- Rollback test: `tests/offer-mail-own-rollback.sql` (built by `tests/offer-mail-own-rollback.js`). Local run 25 November 2026 on the
  stand-in (pg-standin, 010, 016 part A, 018, 019, 021, 022, 023, 024): every line as expected, no CAPITALS. `offer_agreed_notice_material`
  was also run against the agreement 024's own rollback test makes (one block: 024, its checks to the agreement, then 025): it returned
  the agreement, three layers with the vendors' two changes, and the province.

## 026 Undo, going back to the last sealed round, and Confirm held while frozen (Offers fixes 3, 26 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_sign_undos` (append only, guard_offer_record, no truncate): signing, signer (whose work), `tap_id` or `mark_id` (one of
  them), action `undo` | `redo` (a place tapped again), scope `last` | `turn` | `round` (Tim) | `tap` (a redo), by_name, at. Taps and
  changes are never changed or removed; 023's triggers are unchanged.
- `offer_sign_redraws` (append only): a signature and initials drawn again (both, or both null for "cleared"), only once every tap
  of that signer has been undone. The first drawing stays in `offer_signers` (023's guard unchanged). `offer_sign_ink(signer)` gives
  the drawing as it stands (the newest redraw, else the first).
- Views, security invoker (Tim's own read rights apply; select only): `offer_sign_taps_live` (taps whose newest undo row is not an
  undo; `at` is when it was last tapped), `offer_sign_marks_live` (changes not undone), `offer_sign_reviews_live` (initials places
  whose marks are not all undone).
- `offer_confirm_holds`: offer, property, document, round (the newest sealed round), the freeze it was held under, accepted_at,
  date_text, agreement_date, held_by, held_at; resolved once (resolved_at, resolved_by, resolved_as `completed` | `discarded` |
  `superseded`, resolve_note) by the functions or the settle trigger (`guard_offer_confirm_hold`). One unresolved per offer.
  Triggers `offer_agreements_settle_holds` (completed, or superseded) and `offer_holds_settle_confirm` (a withdrawal: discarded).
- `offer_requests`: kind gains `revert`, handled_as gains `revert`, reason_key gains `material_change` (checks widened, nothing
  removed).
- Redefined to read what stands (each otherwise as 023/024 has it): `offer_sign_required`, `offer_doc_layers` (ink as it stands),
  `offer_sign_do_tap` (a redo for a place undone), `offer_sign_do_marks` (a redraw once every tap is undone), `offer_sign_do_finish`,
  `agent_signing_review`, `offer_sign_do_change`, `agent_round_present`, `agent_signing_mark`, `offer_round_lock`, `offer_agreed_terms`,
  `offer_round_material`, `offer_sign_state` (adds the signer's `last` step, `ever_tapped`, each change's `mine`, and `revert` when a
  freeze on the round has been lifted), `offer_sign_request` (kind `revert`, offered only then). `offer_agreement_check` now calls
  `offer_agreement_check_core(offer, accepted, date, ignore_freeze)` with false: the same for every caller as before.
- New: `offer_sign_do_undo(signer, scope, clear, by)` (internal), `agent_signing_undo(signer, scope, clear)` (Tim's device),
  `offer_sign_undo(token, session, scope, clear)` (service role), `agent_signing_revert_round(signing, reason)`,
  `agent_offer_revert_sealed(offer, note, request, unfreeze)`, `agent_offer_confirm_hold(offer, accepted_at, date_text)`,
  `agent_offer_confirm_held(offer)`, `agent_offer_confirm_hold_discard(offer, note)`, `offer_revert_offered(signing)` (internal: an
  `offer_unfrozen` event after the round's release on the offer's timeline). Lock order as everywhere: the offer first, then the
  signing, then the signer.
- After review: `guard_offer_sign_open_work` (before insert on `offer_sign_undos` and `offer_sign_redraws`): refused for a sealed or
  stopped round, for a signer, tap or change not of that round, and (round complete) for anything but Tim's start-again rows.
  `offer_mail_void_stale_reopened(signing, actor)` (internal) sets aside unsent `reopened` drafts that no longer ask for anything, after
  a change is undone or Tim starts the round again. Caps: 30 undos (sign_undone events) and 30 redos an hour per signer.
- Before go-live: `guard_offer_sign_open_work` is security definer and takes the offer FOR KEY SHARE, then the signing FOR SHARE, so a
  write during a round's lock waits and is refused. Race test: `tests/offer-undo-race.js` (local only, 26 November 2026: no errors).
- `offer_sign_do_tap` and `offer_sign_do_marks` take the signing FOR UPDATE after the offer and before the signer (their redo and redraw
  rows' guard reads the signing), so the lock order is the offer, the signing, the signer on every path that writes undo or redraw rows.
  The race test's 128 same-signer pairs (re-tap with undo, finish or change) ran with no deadlock.
- Events: `sign_undone`, `sign_redrawn`, `round_reset`, `round_reverted` (with what was discarded), `agreement_held`,
  `agreement_hold_discarded`; `offer_unfrozen` may carry `reverted: true`.
- Rollback test: `tests/offer-undo-rollback.sql` (built by `tests/offer-undo-rollback.js`). Local run 26 November 2026 on the stand-in
  (pg-standin, 010, 016 part A, 018, 019, 021, 022, 023, 024, 025): every line as expected, no CAPITALS. Also run on the stand-in with
  026 applied straight after 024: 024's own rollback test (output identical apart from the new tables in its truncate notice), 025's
  rollback test (identical) and 024's race test (no errors).

## 029 Signing places, chattels initials and four more marks (26 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_sign_marks`: kinds widened (nothing removed) with `own_initials`, `own_name`, `own_signature`; new column `ink_png` (only on a
  signer's own initials or signature: the database copies in that signer's own ink as it stands, `offer_sign_ink`); `offer_sign_marks_live`
  gains the column. Typed words (`insert`) may now be a Round 1 mark too. By link in Round 1 every mark kind (note, strike, cross, reinstate
  too) goes through `offer_sign_mark` (with a reinstatement's target) and holds the round as on Tim's screen.
- Triggers, before insert: `guard_offer_mark_place` (typed words and a signer's own marks sit inside the page, off the date place and off
  other signers' places; a signer's own mark carries exactly their own ink or name), `guard_offer_signing_chattels` (a side signing the
  whole agreement has each signer's initials inside the map's chattels area; refused with a plain message when the map has none).
- Functions: `offer_sign_do_mark` (inner), `offer_sign_mark` (service role, a link), `agent_signing_release_edited` and
  `agent_round_present_edited` (Tim's own changes to the places, recorded as `sign_places_edited`); helpers `offer_own_kind`,
  `offer_own_ok`, `offer_mark_rect`, `offer_hits_date`, `offer_overlap`, `offer_chattels_rect`, `offer_places_edits_ok`. Replaced word for
  word apart from the named lines: `agent_signing_mark`, `agent_signing_review`, `offer_round_lock`, `agent_round_present`,
  `offer_agreed_terms`, `offer_doc_layers`, `offer_round_material`, `offer_sign_state`. A signer's own mark is not a change (not counted,
  not initialled by others, not in the agreed terms' changes).
- Events: `sign_marked` (now with `by_link` and `text`), `sign_own_mark`, `sign_places_edited`.
- Rollback test: `tests/signing-marks-rollback.sql` (built by `tests/signing-marks-rollback.js`). Local run 26 November 2026 on the
  stand-in through 026: every line as expected, no CAPITALS. `tests/signing-marks-with-026.js`: 026's own rollback test with 029 applied
  straight after it gives the same lines (the counts include the chattels initials).
- Identity (Tim, 26 November 2026): `agent_signing_finish_checked` (offers in person: a photo ID type and Tim's tick; event
  `sign_id_checked`; 023's `agent_signing_finish` now refuses), `offer_photo_id_ok`; trigger `guard_signature_identity` on `signatures`,
  `variation_signatures` and `form_signatures` (in person: `snapshot.id_check` with type, tick, by, time, optional AML file, never a number;
  by link: no one else on the agreement with the same email). Layers and round material carry each signer's `id_checked_at`.
  The stand-in needs `tests/pg-standin-signatures.sql` for these tables.
  An explicit choice after a warning, to sign in person without an identity check, also passes (offers: `no_id_warned`, event
  `sign_no_id_check`, `no_id_check_at` on layers and round material; the agreement's tables: `id_check.type` none with `warned` and the
  note). An empty choice is refused. A vendor with no email may sign on Tim's device; Tim's handing over of the copy is an
  `agreement_events` row of kind `copy_handed_over`.

## 030 The agreed emails' lawyer cc (Agreed emails filled in, 26 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
- `offer_mail_allowed` redefined: as 024 (checked against the live body 26 November 2026), except that the `agreed_purchasers` branch
  also allows the agreed draft's `pl_email` and `pl_service` (the purchasers' lawyer as the contract's contact page has them; only text
  holding an @), unless it is a vendor's own address. After review: in `agreed_vendors`, a vendors' lawyer address (on the agreed draft,
  or the agency agreement's lawyer link) that is a purchaser's own is no longer allowed. New internal `offer_vendor_own_emails(offer)`
  and `offer_purchaser_own_emails(offer)` (each side's own addresses as `offer_mail_side_hit` reads them; Tim's own never a party's;
  the offer's lawyer email not the purchasers'). Every other kind is unchanged; execute revoked from public, anon and authenticated.
- Part 2 (Tim, 26 November 2026): `lawyer_links.phone` (text, optional; check `^[0-9+()\-. ]{6,40}$`, as the offer form's phones).
  Five-argument `vendor_send_to_lawyer`, `vendor_forward_to_lawyer` and `agent_send_to_lawyer` (`l_phone`) beside the four-argument ones,
  which are kept word for word; each is the old body with the phone checked (`offer_phone_ok`), stored and logged. A call without
  `l_phone` runs the old function. Execute: authenticated and service_role, not anon (as the old ones). Tim's own forward from the
  agreement page inserts the row with the phone itself (his `agent_all_lawyer` policy).
- Rollback test: `tests/agreed-mail-rollback.sql` (built by `tests/agreed-mail-rollback.js`). Local run 26 November 2026 on the stand-in
  (pg-standin, 010, 016 part A, 018, 019, 021 to 026, pg-standin-signatures, 029, then `tests/pg-standin-agency.sql`): every line as
  expected, no CAPITALS. `pg-standin-agency.sql` brings the agency agreement's tables, auth.users and their triggers and functions to
  the live definitions (read 27 November 2026; 28 functions checked identical to live by fingerprint); the block itself makes only
  fixtures, including a made-up auth.users row for the vendor (live's agreement_people.user_id key), and has 029's guard: a fixture
  error shows in CAPITALS. The first live run (before this) stopped at that key, nothing kept. The second (efb0d3c) read the vendor's log
  as the vendor, which live's RLS on agreement_events doesn't allow; the stand-in now has live's RLS and policies on those four
  tables, and the test reads the log after the role is reset.

## 028 The shared records (LW0, 26 November 2026; tested in a rollback block, NOT yet on the live project)
One home for each fact. Every new table has RLS; nobody writes them directly; every trigger here catches its own errors and records them
in `shared_record_log` (agent reads), so this layer can never stop a vendor's questionnaire, a signing or an offer. Signed records,
signatures and fingerprints are not touched.
- Property profile: `profile_keys` (the facts once: page 1's description keys, title and legal description, the council values; `vendor`
  false for `owners_relab`; `ql_column` the Quiet List column for the same fact), `property_fact_values` (every value from every source:
  council, reinz, relab, inspection, agreement, tim, first_visit, questionnaire, quiet_list; with display, source name, `as_of`,
  `recorded_at`, `recorded_by`; never changed or removed, `guard_fact_value`), `property_profile` (per property and fact: the chosen value,
  `chosen_by` auto or tim, `ticked`). `profile_record` (internal) decides, with p_choose: `tim` (Tim chose it here: chosen and ticked);
  `check` (a disclosures check answer: Tim's own choice, chosen and ticked, the file following as 012 writes it, unless an official figure
  from the property's documents differs, which then stays chosen, on the file and on an unsigned draft agreement, with his answer
  beside it); `agreement` (Tim's edit to page 1 of a draft agreement: his choice, chosen and ticked,
  the file following as 002 copies it; only a fact he cleared, a ticked official figure, or a value he chose on the profile after the
  agreement had one hold, with the agreement's value beside; after any agreement edit the file is put back to the profile wherever the
  profile keeps another value); bedrooms (`pBed`) are Tim's judgement: only his own entries (file, check, draft edit, profile choice) are
  ever chosen, all other counts sit beside; `profile_sync_draft` (internal) writes the chosen value to an agreement still a draft with nobody signed (never sent,
  parked or signed) when an official figure is chosen or holds, and when Tim chooses with `agent_profile_choose`; `official` (a record of title, cross lease or
  unit title document, or survey plan among `property_documents`, source `title`, from the reader's `read_result.fields` for land area and
  title reference that Tim ticked in the import review (`ticked`, with the value he `used`), trigger `profile_from_document`: chosen and
  ticked over a check answer or an informal value whichever came first, never over a fact he cleared or a value he chose on the profile
  once an official figure was there, which it sits beside; figures he didn't tick are suggestions, source `reader` ("not checked"), listed
  only; an archived document's figures go); `property_profile.chosen_by` `profile` marks Tim's own choice on the profile or file; `beside` (the backfill's council values and check answers: chosen and ticked unless Tim ticked a
  different value from another source or the chosen value is the property file's own, including a fact Tim cleared there; that then
  stays, with this one beside it; the backfill only lists official figures); `auto` (chosen only when nothing ticked stands, never over the property file's own
  value, never a record over a person's entry); `never` (kept as a value only). A source clearing its chosen value hands over to what the
  property file still says, else the newest other value. Whatever is chosen is written back to the file (`profile_sync_file`, internal;
  never to an agreement; skipped during the backfill, so applying 028 changes no property file). `profile_file_value` (internal). Values that
  are the same in another type (640 and "640") are not shown as different. Triggers: `profile_from_found` (council values Tim used are his;
  one that waited is a value only), `profile_from_inspection` (answers offered; his choice on the check applied), `profile_from_agreement`
  (page 1 as an automatic value). Read: `agent_property_profile(p)`, `my_property_profile(p)` (a party to the property, never Relab). Write:
  `agent_profile_set(p, key, value)` (Tim's entry on the file; clearing records his empty entry as the chosen one, not ticked, so no
  later source refills it by itself; `profile_read` gives it as `cleared`, with other values beside it),
  `agent_profile_choose(p, key, value_id)`, `agent_profile_tick(p, keys or null, on)`.
- Person: `person_links` (source property_people, agreement_people, prelisting, offer_signer, lawyer_link, ql_listing or ql_seller_lead,
  and its row; contact; property; role; `matched_by` email, name, record, new or tim; `doubt` and `doubt_contact_id` for Tim). Matching
  (`person_find`, `person_link`, `person_name_fits`, `person_joint`, `person_nick_fits`, `person_short_same`, all internal): the same email
  and a name that fits; with no email, the same legal name on the same property (a similar name there is kept apart and flagged). A name
  fits a checked legal name if it is the same person's name (`same_person_name`, or the same surname with a first name that fits: "Tim" for
  "Timothy"); an informal name also fits as the preferred name or a first name alone. A contact known only informally is filled by a name
  only when nothing contradicts it ("Bron" and "Bronwyn McGuire", never "Timothy John Smith"). A name that doesn't fit is never joined: a
  separate person with a doubt for Tim. A name holding two people ("A and B", "A & B") is never stored as one legal name and is flagged to be
  split. One email (or one name on a property) is matched at a time (advisory lock), so rows written together never make two records of
  one person. Triggers: `person_link_pp` (before; fills `property_people.contact_id`), `person_unlink_pp` (after delete: the link goes and
  the role it gave ends), `person_link_ap` (before; fills `agreement_people.contact_id` only while unsigned), `person_link_after` on
  prelistings, offer_signers (insert), lawyer_links and ql_seller_leads; `aml_file_contact` (a new AML file gets its person's contact).
  `agent_person_link_resolve(link, same)`: joining moves the row's working list with it (property_people, an unsigned agreement person, the
  Quiet List listing, answers filed with the row; never a signed row), ends the old record's role and archives a record left with nothing.
- Property and person link: `crm_property_links` is the home (role check gains trustee, executor and contact). It follows the name lists
  one way: property_people (and the other lists) write it through `person_link`, `person_unlink_pp` and `agent_person_link_resolve`; nothing
  edits it directly yet (People, P4, must write through these functions). property_people stays the working list of this round's owners
  (signing and vendor access read it). View `property_person_roles` (security invoker, agent only).
- Question bank: `qa_questions` (27 questions: goals, timing, price, plans, home and area, agents, the old questionnaire's nine, own words,
  and four of Tim's own, `vendor_visible` false) and `qa_answers` (question, property, contact, value, source appointment_confirmation,
  first_visit, questionnaire, quiet_list_seller_form, quiet_list_listing, seller_profile or tim; `source_ref`; `by_vendor`; `answered_at`;
  unique per question, source and source_ref). Triggers `qa_from_prelisting` (every answer to the questions before we meet, as saved),
  `qa_from_seller_lead`, `qa_from_profile` (crm_profiles seller: motivation, timeframe, price) and the Quiet List listing's m_* notes.
  `agent_qa_answer(...)`. A vendor reads their own answers (`qa_mine`) to vendor-visible questions only.
- Quiet List: `ql_listings` gains `property_id`, `vendor_contact_id`, `photo_doc_ids`. `ql_listing_shared` (before: empty fact columns filled
  from the profile when tied to a property; vendor linked) and `ql_listing_shared_after` (its facts as Quiet List values; Tim's notes to
  the bank). Its existing columns keep working.
- Photos and documents: `agent_ql_set_photos(listing, docs)` (photos of the listing's property only), `ql_listing_photos(listing)`,
  `inspection_photos(inspection)`. `property_inspections.photos` is no longer used (commented); no files move.
- Backfill: every name list linked (signed agreement people through person_links only), unlocked AML files filed with their contact and
  locked files' summary copied to the contact; each property file's own values on the profile first (as Tim's, "Property file"), then
  council values, agreements and inspections (a different value shown beside the file's); questionnaire answers into the bank. No property
  file changes. Preview from a copy of the live records: `tests/lw0-backfill-preview.sql` (result in `tests/out`, not committed).
- Privileges: every new definer function is closed to PUBLIC and anon; `profile_vendor_key` and `qa_mine` (read inside the vendor
  policies) are open to signed-in users only; the internal helpers to nobody but the functions that call them.
- Rollback test: `tests/shared-records-rollback.sql` (built by `tests/shared-records-rollback.js`); quick local stand-in
  `tests/lw0-standin-030.sql` (run on the stand-in built through 030: brings every table, policy and helper 028 builds on to its live
  definition, including 012's own `agent_inspection_save` and the questionnaire's triggers). Applying 028 needs 030 first.

## 031 The First visit (LW1, 27 November 2026; tested in a rollback block on a local PostgreSQL stand-in through 028, NOT yet on the live project)
- `first_visits` (id made on the phone, property_id, started_from address/appointment/nothing, prelisting_id, notes, decision present_now/book,
  decision_at, next_note, started_at, created_by), `first_visit_people` (id made on the phone, first_visit_id, property_person_id, contact_id,
  decision_maker, here), `property_rooms` (id made on the phone, property_id, first_visit_id, base, label, position, notes, measurements,
  features, use_now, tim_class bedroom/study/office/living/studio/sleepout/flexible, tim_note, vendor_view, photo_keys (property_documents
  client keys), archived_at), `tap_list_extras` (list, item, archived_at). RLS on all four: Tim reads; nobody writes directly; vendors none.
- `profile_keys` gains rooms_summary, dwellings, living_dining, extra_spaces, ensuites, toilets, garaging, parking_spaces, cladding, roofing,
  insulation, flooring, glazing, levels, chattels_std, chattels_featured, chattels_removed, outdoor, outlook. `qa_questions` gains why_talk and
  client_heart (not vendor_visible), story_* (six), ib_* (eight) and ideal_for.
- Functions (agent only): `agent_fv_start(id, property, address, from, prelisting, started_at)`, `agent_fv_set(id, patch)`,
  `agent_fv_person(visit, key, name, email, phone, owner, decision_maker, here)`, `agent_fv_answer(visit, person, question, value)`,
  `agent_fv_room(visit, room)`, `agent_fv_fact(visit, key, value)`, `agent_tap_extra(list, item, on)`. Internal: `fv_rooms_profile`
  (pBed and rooms_summary from Tim's calls only), `fv_fact_keys`, `fv_today`, `room_class_ok`.
- One chattels list: `fv_chattels_profile` (from `agent_fv_fact`) writes the profile's `chattels` and `chatOther` from the first visit's lists
  (`fv_chattels_agreement`, `fv_chattel_map`, `fv_agreement_chattels`) and an unsigned draft through `profile_sync_draft`; Tim's later draft
  edit wins. Trigger `profile_fv_chattels` (after update of answers on agreements, drafts only, `fv_chattels_from_agreement`) brings the
  agreement's chips back to `chattels_std` and `chattels_featured`. Helpers `fv_chosen`, `fv_chattel_name`, `fv_chattel_count` are internal.
- The visit's own values go through `fv_record` (only when new; beside, not chosen, once something else was chosen after the visit first
  noted the fact) and `fv_clear` (only the visit's own chosen value, with the file and an unsigned draft that still says it). Both internal.

## 033 Appraisal set-up (LW3 phase A, 27 November 2026; tested in a rollback block on a local PostgreSQL stand-in, NOT yet on the live project)
Builds on 032 (`appraisal_views`, live: one presentable appraisal per row, sections and fields in JSON, Tim only). Additive:
- `appraisal_views.setup` jsonb object, default `{}`: Tim's choices on the set-up page (`v` 1, `tabs`, `preparedFor`, `suburb`, `suburbLink`,
  `note`, `campaign` {kind standard|larger|land|weeks, weeks}, `method` deadline|tender|auction|eoi|negotiation, `methodText`, `basis`,
  `plan` digital|premium|elite|custom, `header` claude|own). A row with no `setup.v` (the one loaded by hand) is drawn and edited as in 032.
- `appraisal_views.kind` text, default 'standard', check standard|bespoke (bespoke comes in phase D).
- `appraisal_views.private_notes` text, default '': Tim's own notes, weak points included; never drawn on the vendor's page.
- `appraisal_views.status` check now draft|presented|archived|ready|sent (values added only).
- `ai_calls.appraisal_id` uuid, nullable, references appraisal_views on delete set null.
- `appraisal_wording_problem(jsonb)` (not callable by users): every string in the value, checked for "as is", fee and commission.
- `agent_appraisal_create(p_property, p_address, p_kind)`: is_agent; from a property on file, or from an address (a new property file,
  refused if the address is already on file); returns appraisal_id, property_id, created_property.
- `agent_appraisal_save(p_id, p_setup, p_fields, p_sections, p_title, p_prepared_for, p_private_notes, p_status)`: is_agent; a null leaves that
  part alone; refuses a sent appraisal, setting 'sent', the wording guard's finds (not on private notes), and a range without both
  figures or with its low not below its high; sets prepared_on the first time.
Both agent functions: security definer, search_path public, revoked from public and anon, granted to authenticated.
Tests: tests/appraisal-setup-rollback.js/.sql on tests/appraisal-setup-standin.sql; browser test tests/appraisal-setup.test.js.

## 034 Appraisal comparables, photos, the never-mix list and the market store (LW3 phase C, 27 November 2026; tested in a rollback block on a local PostgreSQL stand-in built to live 033, NOT yet on the live project)
Builds on 033 (live). Additive, plus `agent_appraisal_create` replaced with the same signature. Row Level Security on every new table:
one `for all` policy each, `to authenticated`, `is_agent()` both ways; nothing for anon (revoked) or vendors; truncate, trigger and
references revoked from authenticated.
- `appraisal_comps`: appraisal_id (cascade), position, shown, status sold|listed|context, address (3 to 300), suburb, price, sold_on,
  listed_on, method, days_to_sell, days_on_market (065, 0 to 3650, a home for sale only), bedrooms, bathrooms (one decimal), living_areas (042, 0 to 9), floor_m2, land_m2, cv, agency, sold_by_tim, ad_hidden (091), ad_text (quoted listing
  words, up to 8,000), compare_text and compare_ticked (only ticked wording reaches a vendor), compare_step (066, -3 to 3 or empty: where
  the vendors' home sits against this one; sealed only with ticked wording), compare_lifted and compare_held (066, text[] of tapped chip
  labels, at most 24 each; Tim only, never sealed or drawn), private_note (Tim only, never drawn),
  ring suburb|750m|1500m|further, distance_m, source reinz|relab|listing|tim|other, source_ref (unique per appraisal and source),
  source_url (https only), gathered_at, photo_hints (jsonb list of {file, url} from a pack), created_by, created_at, updated_at.
  `guard_appraisal_comp`: nothing changes on a sent appraisal; a comparable stays on its appraisal; the wording guard on compare_text
  and method (ad_text is a quote: stored as given, shown only if it passes the guard).
- `appraisal_media`: appraisal_id (cascade), comp_id (cascade), path (unique, under appraisals/<appraisal>/comps/), file_name, mime_type
  and size_bytes (read from storage by the guard, never from the page), width, height, position, cover (the print photo), source
  upload|folder|url (and library, 080), source_url, thumb_path (080). `guard_appraisal_media`: not on a sent appraisal; the comparable belongs to the appraisal; the file is in
  storage already and is a JPEG, PNG or WebP; path, type, size and source never change.
- `suburb_groups` (Tim's never-mix list): name, kind never_mix, suburbs text[] (1 to 40), note.
- `market_months` (shared store): area, month (first of the month), median, lower_quartile, upper_quartile, sales, days_to_sell, bands
  (jsonb list of {from, to, count}), source, source_url, gathered_at; unique (area, month).
- `market_sales`: suburb, sold_on, price (public); address (Tim's screens, and the appraisal's suburb table on the vendor, present and print views; off every other screen); bedrooms, bathrooms, floor_m2, land_m2, property_type,
  days_to_sell, source, source_ref (unique with source), gathered_at.
- `guard_appraisal_view` on appraisal_views (before insert, update, delete): a 'sent' row never changes and is never removed; 'sent' is
  set only when `app.appraisal_send` is 'on' (phase E's send function, set_config(..., true) for its own transaction); the wording guard
  on every insert and on any update of title, sections, fields, setup, prepared_for or address. The 032 policies are unchanged.
- Functions (security definer, search_path public, revoked from public and anon, granted to authenticated; each checks is_agent):
  `agent_comps_import(p_appraisal, p_pack)` (pack mre.comps/1, APPRAISAL-PLAN.md; returns added, updated, kept_ticked, skipped, notes),
  `agent_comps_order(p_appraisal, p_ids)`, `agent_market_import(p_pack)` (pack mre.market/1; returns months_added, months_updated,
  sales_added, sales_updated, skipped). Internal (not callable by users): `appraisal_addr_parts`, `appraisal_addr_match` ('same', 'maybe'
  or ''), `appraisal_addr_same`,
  `appraisal_pack_text`, `_num`, `_date`, `_url`, `_ts`, and the three guards.
- `agent_appraisal_create(p_property, p_address, p_kind default 'standard', p_different default false)` (replaces the 033 three-argument
  function; existing calls work unchanged): the 033 body, plus a 'same' near-duplicate of an address on file (same number, street and
  suburb, or no suburb on either; no two different postcodes) is refused naming that property, unless p_different, when a new file is
  started and recorded in `property_events` (kind filed_as_different, detail {address, like: [{id, address}], appraisal_id}). A 'maybe'
  (one side names a suburb the other leaves out) is never refused: the page offers it.
- Storage: bucket `appraisal-media` (private, 15 MB, JPEG, PNG, WebP). Policies on storage.objects: `appraisal_media_agent_read`
  (select), `appraisal_media_agent_add` (insert under appraisals/<id>/comps/), `appraisal_media_agent_remove` (delete, not when the
  appraisal is sent). No vendor policy (phase E gives vendors short-lived links).
Tests: tests/appraisal-comps-rollback.js/.sql on tests/appraisal-comps-standin.sql (after appraisal-setup-standin.sql and 033); browser
test tests/appraisal-comps.test.js; address cases tests/files/addr-cases.json (both the SQL and the page run them).

## 035 Comparables from an uploaded report, photos from a listing page, case-by-case suburbs (LW3 phase C2, 27 November 2026; tested in a rollback block on a local PostgreSQL stand-in built to live 033 plus 034 and the live document store, NOT yet on the live project)
Builds on 034 (apply 034 first). Additive only: no existing column, row, policy, function or signed-record protection changes.
- `repo_kinds`: 'Comparables or market report' (agency, position 216, never shared, never exported). `guard_report_document` (before
  update on property_documents): such a report keeps its kind and is never shared; no other item becomes one.
- `appraisal_reports`: appraisal_id (cascade), document_id (property_documents), result (jsonb: report, comps and market, each item with
  its id and page), model, pages, read_by, read_at, imported (the ticked ids), imported_by, imported_at. Row Level Security: select for
  is_agent() only; insert, update, delete, truncate revoked from authenticated, everything from anon. `guard_appraisal_report`: a
  reading never changes, Tim's ticks are recorded once, nothing on a sent appraisal, kept unless its appraisal goes.
- `appraisal_buyer_checks`: appraisal_id (cascade), subject ({verdict owner|investor|unclear, reason}), comps ({comp id: {verdict,
  reason}}), model, checked_by, checked_at. Same access as appraisal_reports. `guard_buyer_check`: never changes, kept, none added once
  sent. Tim's only: never on a vendor page.
- `appraisal_media.page_url` (http or https, up to 1,000): the listing page a fetched photo came from; `guard_media_page_url` keeps it.
- `suburb_groups.mode` never_mix (default; every existing group) | case_by_case.
- Functions: `agent_report_imported(p_report, p_comps text[], p_months text[])` (security definer, is_agent, granted to authenticated).
  Service role only (revoked from public, anon and authenticated; granted to service_role), used by doc-prefill:
  `appraisal_report_source(p_appraisal, p_document)` (the appraisal from its set-up and not sent; the document a comparables report, a PDF
  in property-files, on the appraisal's property, not removed; returns its path), `appraisal_report_save(...)`, `appraisal_buyer_save(...)`.
Tests: tests/appraisal-reports-rollback.js/.sql on tests/appraisal-reports-standin.sql (after the 034 chain); browser test
tests/appraisal-c2.test.js; function tests tests/appraisal-fetch-fn.test.js and tests/appraisal-ai-fn.test.js.

## 036 The header, a video introduction, AI drafts and Google reviews (LW3 phase B, 28 November 2026; tested in a rollback block on a local PostgreSQL stand-in built to live 035, NOT yet on the live project)
Builds on 035 (live). Additive only: no existing column, row, policy, function, trigger or signed-record protection changes. The new
sections (header, intro, heard, home, buyers, reviews) are JSON in `appraisal_views.sections`, written by the portal from `setup`
(`headerOpt`, `intro`, `heard`, `home`, `buyers`, `reviews`); no column is added there.
- Storage: bucket `appraisal-video` (private, 50 MB to match the global upload limit, MP4, WebM, MOV; the header video is a 4 to 12
  second clip re-encoded in Tim's browser, so only the clip is stored). Policies on storage.objects: `appraisal_video_agent_read`,
  `appraisal_video_agent_add` (under appraisals/<id>/header/ or /intro/ of an appraisal that exists and isn't sent), `appraisal_video_agent_remove` (not once sent),
  `appraisal_media_agent_add_header` (header photos and still frames in appraisal-media under header/ or intro/, of an appraisal that
  exists and isn't sent).
- `appraisal_assets`: appraisal_id (cascade), role header|intro, kind image|video (intro is always video), bucket appraisal-media (photos)
  | appraisal-video (videos), path (unique), still_path (a video's still frame, in appraisal-media), file_name, mime_type, size_bytes and
  still_mime (read from storage by the guard), width, height, duration_s, created_by, created_at. RLS: select, insert and delete for
  is_agent(); update revoked. `guard_appraisal_asset`: its own appraisal's folder for its role, in storage in the right bucket, a JPEG, PNG
  or WebP photo or an MP4, WebM or MOV video up to 50 MB, a still only on a video; never updated; nothing added or removed once sent.
- `appraisal_drafts`: appraisal_id (cascade), part ad|heard|buyers, result (jsonb, up to 50,000), inputs (the question and fact keys sent,
  never values), model, made_by, made_at. RLS: select for is_agent() only; no direct writes. `guard_appraisal_draft`: never changes, kept
  with its appraisal, none added once sent. `appraisal_draft_save(p_appraisal, p_part, p_result, p_inputs, p_model, p_actor)`: service role
  only (doc-prefill); refuses a hand-loaded or sent appraisal, an unknown part, and inputs that list the client heart.
- `tim_reviews`: source google, profile (must be 'Tim McGuire'), ref (unique with source), reviewer (first name or initial only, checked),
  rating 1 to 5, reviewed_on, body (up to 4,000), url (https), ticked, ticked_at, ticked_by, removed_at, gathered_at, imported_at,
  updated_at. RLS: select for is_agent() only; no direct writes. `agent_reviews_import(p_pack)` (pack mre.reviews/1, APPRAISAL-PLAN.md;
  returns added, updated, unchanged, removed, skipped) and `agent_review_tick(p_id, p_on)` (refuses a removed review and one the wording
  guard refuses): security definer, is_agent, granted to authenticated only.
Tests: tests/appraisal-home-rollback.js/.sql on tests/appraisal-home-standin.sql (after the 035 chain; it checks the stand-in against
live's function definitions); browser test tests/appraisal-b.test.js; core test tests/appraisal-b-core.test.js (against a frozen copy of
the d012895 core); function test tests/appraisal-draft-fn.test.js.

## 037 Sending an appraisal to the vendor (LW3 phase E, 28 November 2026; tested in a rollback block on a local PostgreSQL stand-in built to live 036, NOT yet on the live project)
Builds on 036 (live). Additive only: no existing column, row, policy, function, trigger or signed-record protection changes.
- `appraisal_snapshots`: the frozen copy a vendor reads (appraisal_id unique, chain_id, property_id, version unique per chain, content,
  paths (the exact {bucket, path} files a vendor may open), recipients [{email, name}], left_out (another agency's advertisement or a
  review left out, and why), sent_by, sent_at, and the seal: sealed_at, files [{bucket, path, size, etag}] from storage.objects at sealing,
  seal_sha256 = sha256 of `appraisal_seal_text(version, sealed_at, content, files, recipients, sent_by)`, the jsonb text of {format
  'mre.appraisal-seal/1', version, sealed_at (UTC, to the microsecond), content, files, recipients, sent_by}). Never changes, never removed
  (`guard_appraisal_kept`). Storage keeps no sha256 of a file, so each file's size and eTag are sealed instead; a listed file missing from
  storage stops the send. Since the look (038, applied first): content also holds `subject` (the "Yours" figures passed at Send, `ap_subject`),
  `suburbSales` {suburb, month, rows} (market_sales of the latest full NZ month, drawn fields only), and `site` (site_profile_public as
  at Send, pictures as copies under appraisals/<id>/site/, `ap_site_copy`, listed in paths and sealed); sections keep `pvideo` and
  `opinion.wording`. `agent_appraisal_send(p_id, p_recipients, p_subject, p_body, p_extras default null)`. Policy
  `appraisal_media_agent_add_site` (Tim adds under appraisals/<id>/site/ of an unsent appraisal). Valid until `appraisal_expires_at(sealed_at)` (three months on the UTC calendar, clamped to the month's end; since 074 only for a copy with
  no `valid_until` in its content, see there),
  worked out at view time only.
- `appraisal_versions` (appraisal_id, previous_id, chain_id): "Make an updated version". `appraisal_mail` (snapshot_id, to_addr, subject,
  body with [the appraisal link], status queued|sending|sent|failed): the words never change; status only moves on (`guard_appraisal_mail`).
  `appraisal_events` (sent, opened (since 070: once per visit, a visit being all of one person's opens of the appraisal, any version, within an hour; detail {version, visit}), proceeded, plan_built, update_asked (once per person per copy), expiry_done (Tim ticked the expiry item Done, once per copy, seen and notified at once); notified_at and seen_at set once each; `guard_appraisal_event`).
  `appraisal_vendor_plans` (a plan the vendor built on the packages page; one current per person per appraisal, older ones superseded
  once, at most 10 saves per person per version; `guard_vendor_plan`). Unique indexes: opened once per person per copy (dropped by 070, see there), plan_built once per person per copy,
  proceeded once per person per appraisal. RLS on all five: select for is_agent() only; no direct
  writes for anyone; nothing for anon or vendors.
- `prelistings.appraisal_id`: the appraisal a Questions before we meet came from ("I'd like to proceed"); kept once set.
- Who a vendor is: the signed-in email is one of the copy's recipients and still an owner or contact on the property (not former), or
  the contact of its open Questions before we meet in this round. They read the newest copy sent to them in the chain, or any earlier
  version by its permanent link (?appraisal=<chain>&v=<n>, or a snapshot id), with the newest version named.
- Functions (security definer, search_path public). Tim (is_agent, granted to authenticated): `agent_appraisal_send(p_id, p_recipients,
  p_subject, p_body)` (sets 'sent' with set_config('app.appraisal_send','on',true) and puts it back at once), `agent_appraisal_new_version` (the draft names none of the sent version's files; `setup.copyPending` lists the photos and files the
  portal still has to copy),
  `agent_appraisal_events_seen`, `agent_appraisal_mail_unstick`, `agent_appraisal_seal_check(p_snapshot)` (works the fingerprint out
  again from the stored copy, compares each sealed file with storage now, and returns the exact seal text), `agent_appraisal_expiry_done(p_snapshot)`. Vendors (granted to authenticated, never anon): `vendor_appraisals_mine`,
  `vendor_appraisal_read(p_id, p_version default null)`, `appraisal_vendor_can_read(p_snapshot, p_bucket, p_path)` (asked by repo-link with the vendor's token),
  `vendor_appraisal_proceed(p_snapshot)`, `vendor_appraisal_plan_save(p_snapshot, p_plan)`, `vendor_appraisal_ask_update(p_snapshot)`
  (only once the copy is out of date (three months; since 074 its own `valid_until` when it has one), and not while a newer version sent to them is current), `appraisal_event_mine(p_event)`
  (asked by notify). Internal: `appraisal_seal_text`, `appraisal_seal_of`, `appraisal_expires_at`, `appraisal_link_like`, `agreement_appr_link_ok`.
- `agreements.config.apprUrl` (the Appraisal web address, clause 23.1; 037 makes it the one appraisal link): "Use the latest sealed
  appraisal" fills it with a sent version's permanent link, which then also prints on the front page. Trigger `agreements_appr_link`
  (before insert or update of config or property_id, so a link is rechecked when an agreement's property moves; named to run after agreement_property_before): a value that looks like our appraisal link
  (`appraisal_link_like`) must pass `agreement_appr_link_ok` (that form, a sent version of this property) and is added only on an
  unsigned draft; other typed text is left as before. Beside guard_signed_agreement, which is unchanged.
  Internal (callable by nobody): `appraisal_snapshot_build` (the whitelist: each section rebuilt by `appraisal_section_clean` from the
  keys its type draws, with `ap_s`, `ap_n`, `ap_b`, `ap_lines`, `ap_lines_opt` (column headings kept only when present), `ap_rows` (other cells blanked); market months for the drawn area's latest twelve only), `appraisal_contact_problem`, `appraisal_contact_find`,
  `appraisal_chain_of`, `appraisal_vendor_ok`, `appraisal_vendor_newest`, `appraisal_reach_off` (no way to reach Tim in a sealed contact:
  `agent_appraisal_send` refuses {{reach}} in the sealed sections, figures, comparables (ticked comparison text included) or set-up then, in the set-up page's REACH_OFF words), `appraisal_tim_reach` (how to reach Tim in words, as a contact's switches allow:
  "Call or text Tim on ...", "Call Tim on ...", "Text Tim on ...", "Email Tim at ...", or '' with every way off; the 11th plan save's
  refusal uses it with today's `site_profile_public()`, else "Get in touch with Tim"), and the guards.
- Edge functions: `repo-link` gains the appraisal mode ({snapshot, bucket, path}; 600-second links in appraisal-media, appraisal-video or
  property-files); `notify` gains `ap_send` (Tim's reviewed email, to exactly its people) and `ap_event` (Tim told once).
Tests: tests/appraisal-send-rollback.js/.sql on tests/appraisal-send-standin.sql (after the 036 chain; checks the stand-in against
live's function definitions); browser test tests/appraisal-send.test.js; function tests tests/appraisal-notify-fn.test.js and
tests/repo-link-fn.test.js; tests/mail-core.test.js (the email).

## 039 The past year's sales, and suburbs joined as one suburb (Tim, 29 November 2026; tested in a rollback block on a local PostgreSQL stand-in built to live 037, NOT yet on the live project)
Builds on 034, 035, 037 and 038 (all live). Additive only: no table, column, row, policy or signed-record protection changes.
- `suburb_groups.mode` gains 'one_suburb' ("One suburb: their sales count together"): the check `suburb_groups_mode_check` is
  widened to never_mix | case_by_case | one_suburb; existing rows keep their mode, and the default stays never_mix. The suburbs in a
  group are Tim's data, never in code. The comparables rule counts one-suburb sales like any other; the AI buyer check reads only
  case_by_case groups, as before.
- `ap_suburb_name(t)` (internal): how a suburb's name is matched: spaces, tabs, line breaks and non-breaking spaces run together as one
  space, trimmed, compared in lower case (appraisal-core.js `suburbName` is the same).
- `appraisal_suburb_sales(p_suburb)` (internal, callable by nobody directly): the one place the section is worked out, as one jsonb value
  (so the API's row limit never cuts it): {suburb, suburbs (the appraisal's own first, then every suburb in a one_suburb group with it,
  alphabetical, once each), area (their names in words: "A, B and C"), from, to ('YYYY-MM-DD': today in New Zealand less interval
  '12 months', and today), rows (market_sales in that window for those suburbs, newest first, same day by address, price, id, drawn
  fields only)}; null for a blank suburb.
- `agent_appraisal_suburb_sales(p_id)` (security definer, is_agent, granted to authenticated): Tim's live page reads the section
  through it, so it draws exactly what Send seals.
- `appraisal_snapshot_build` (037) replaced with only its "everything that sold" block changed: content.`suburbSales` is
  `appraisal_suburb_sales(setup.suburb)`. Grants, security definer, search_path and volatility unchanged (create or replace keeps
  them). The renderer still draws an older copy's {suburb, month, rows} the old way (none had been sent).
- The Comparables screen's list is headed "Your suburb groups" (never mix, case by case, or one suburb).
Tests: tests/appraisal-suburb-year-rollback.js/.sql on the 037 stand-in chain (tests/appraisal-send-standin.sql, then 037); browser
tests tests/appraisal-sealed-look.test.js (the live page and the sealed copy draw alike, window edges, joined suburbs, ten on screen,
every row in print), tests/appraisal-look.test.js, tests/appraisal-additions.test.js, tests/appraisal-c2.test.js and
tests/appraisal-comps.test.js.

## 040 Homes only, and Tim's "Leave out of appraisals" switch (Tim, 30 November 2026: "Agreed, res homes only"; tested in a rollback block on a local PostgreSQL stand-in built to live 039, NOT yet on the live project)
Builds on 034 and 039 (live). Additive only: three new columns with defaults, new functions, and 039's `appraisal_suburb_sales` replaced.
- `market_sales.left_out` (boolean, default false), `left_out_by`, `left_out_at`: Tim's switch on one sale. `agent_market_import`
  (034) names the columns it writes, so a newer pack never clears it.
- `ap_is_home(type)` (internal): the one rule for a home. A blank type is a home; a type naming lifestyle, section, land, farmland,
  farm, rural, grazing, dairy, horticulture, forestry, orchard, vineyard, commercial, industrial, retail, business, hospitality, car
  park(s) or vacant (whole words, case and spacing ignored) is not, nor a type that is an office ("office", "offices", "office
  building"); "dwelling with home office", "mixed use" and "retirement village unit" are homes.
- `appraisal_joined_suburbs(suburb)` (internal): 039's joined-suburb list, word for word, in its own function.
- `appraisal_suburb_sales` (039) replaced with only its sales filter changed: homes only (`ap_is_home`) and not `left_out`. The live
  page (`agent_appraisal_suburb_sales`) and Send (`appraisal_snapshot_build`) still both call it.
- `agent_market_sale_leave_out(p_id, p_left_out)` (security definer, is_agent, granted to authenticated): sets or clears the switch,
  with who and when.
- `agent_market_sales_review()` (security definer, is_agent, granted to authenticated): one jsonb value {stored (every sale stored),
  from, to, sales: the past 12 months' sales, newest first}: each with its fields, home, left_out (with who and when), area (its
  suburb and any joined with it), median (the past-year median of homes not left out in that area), low (a home under half that
  median: a flag, never a hiding) and same_as_left_out (no REINZ reference, and a sale Tim left out sold in the same suburb on the
  same day). Each area's joined suburbs and median are worked out once (3,000 sales in about 0.1 s on the stand-in). The Market
  figures screen.
Tests: tests/appraisal-suburb-homes-rollback.js/.sql on the stand-in chain with 037 and 039 applied (ends with Send sealing exactly the
live read); browser tests tests/appraisal-market-sales.test.js and tests/appraisal-sealed-look.test.js.

## 041 The header library (Tim, 30 November 2026: "i'd like them selectable for the header of my appraisals. default to the signal hill aerial one."; tested in a rollback block on a local PostgreSQL stand-in built to live 040, NOT yet on the live project)
Builds on 036 and 037 to 040 (live). Additive only: a private bucket and its policies, one table with its guard, new functions, and two
037 functions replaced with only what must change.
- Bucket `header-library` (private, 50 MB, video/mp4 and JPEG, PNG or WebP): `clips/` and `stills/` only. Tim reads and adds
  (`header_library_agent_read`, `header_library_agent_add`); a file is removed only once no clip names it (`header_library_agent_remove`).
  Vendors and anon: nothing. The Dunedin NZ Visual Library's terms restrict passing the files on and changing them: never in the repo,
  never public, never re-encoded.
- `header_clips` (id, title, asset_ref, credit default 'DunedinNZ', bucket, path, still_path, file_name, mime_type, size_bytes, still_mime,
  sort_order, is_default, archived_at, created_by, created_at). RLS: Tim only (`header_clips_agent`). At most one default
  (`header_clips_one_default`), never an archived one. Trigger `guard_header_clip`: the file and still in storage first (type and size
  read from there; MP4 only; a photo still); files never change; the first clip loaded becomes the default; a clip used on an appraisal
  (setup.headerOpt.clip, a header section, or a sealed copy's assets) is never deleted, nor the default while other clips remain.
- `agent_header_clip_default(p_id)`, `agent_header_clip_archive(p_id, p_archived)`: security definer, is_agent, granted to authenticated.
- `ap_clip_copy(p_aid, p_clip)` (internal): {path, still_path} of the byte-for-byte copy the page makes at Send
  (appraisals/<id>/header/library-<clip>.mp4 in appraisal-video, .jpg in appraisal-media), or null.
- `appraisal_section_clean` (037): a header also keeps `clip`. `appraisal_snapshot_build` (039's text): an appraisal written from its
  set-up with no header of its own, and not "Use my own", gets the library default as its first section ({type header, stage 1, src
  clip, clip, kind video, credit DunedinNZ, focus 50/50, zoom 1, bright 1, speed 0.6}, as appraisal-core.js defaultHeader); `clip` is
  left out of the contact check (an id, not wording); a clip header's copy is frozen in `assets` (bucket appraisal-video, still in
  appraisal-media) and listed in `paths`, or left out and listed for Tim. Grants and settings unchanged.
Tests: tests/header-library-rollback.js/.sql on the stand-in chain (037, 039 and 040 applied; ends with Send sealing the clip); browser
tests tests/appraisal-header-library.test.js and tests/appraisal-b.test.js.

## 042 Living areas on the comparables (Tim, 30 November 2026, high priority: "the properties are being compared on bathrooms, and little else. I would like to have bedrooms and living spaces included, at minimum"; tested in a rollback block on a local PostgreSQL stand-in built to live 041, NOT yet on the live project)
Builds on 034 to 041. Additive only: one nullable column, one internal helper, and four functions replaced with only what must change.
No existing row, policy, trigger or signed-record protection is changed; a sealed copy never changes.
- `appraisal_comps.living_areas` smallint, check 0 to 9 (`appraisal_comps_living_areas_check`), null when not known. Written by Tim on
  the comparable editor (the table's RLS and `guard_appraisal_comp` as for every figure).
- `appraisal_pack_int(v, lo, hi, what)` (internal): a whole number from a pack or null; a fraction or one outside lo to hi is refused.
- `agent_comps_import` (034): reads `living_areas` from an mre.comps/1 pack; a blank never clears what Tim typed.
- `agent_appraisal_new_version` (037): copies `living_areas` into the updated version's comparables.
- `appraisal_snapshot_build` (041's text): each sealed comparable carries `living_areas` (left out when null).
- `ap_subject` (037): the vendor's own figures may hold `living_areas`.
- The subject property's living areas are NOT a new column: the property record holds them once, as the profile fact `living_dining`
  ("Living and dining areas", a count since 031). The portal reads it for the "Yours" column (APPR.subjectOf, fn yoursOf), as it reads
  `pBath`; bedrooms come from Tim's room calls, else the profile's chosen `pBed` (only ever his own entry, 028).
Tests: tests/living-areas-rollback.js/.sql on the stand-in chain (037, 039, 040 and 041 applied; ends with Send and an updated version);
browser and Node test tests/appraisal-living-areas.test.js.

## 043 A sent copy looks exactly as sealed: the headings (the review of 64b8c24, 30 November 2026; tested in a rollback block on a local PostgreSQL stand-in built to 042, NOT yet on the live project)
Builds on 042. Additive only: one function replaced with only what must change; no sealed copy changes.
- `appraisal_snapshot_build` (042's text): an appraisal written from its set-up has a "How I would sell it" heading (case and the spaces
  round it ignored) sealed as "Recommended marketing method", as its live page draws it; the content carries `look` 2. The page draws a
  copy without look 2 (every copy sealed before 043) with the headings it was sealed with: "How I would sell it" as stored, and "The
  buyers I have in mind" over the ideal buyers (appraisal-core.js OLD_HEADINGS, `rec.oldLook`). A hand-loaded appraisal is never
  changed. Grants and settings unchanged. Apply 043 with the page that draws the new headings, so Send seals what the live page drew.
Tests: tests/sealed-headings-rollback.js/.sql on the stand-in chain (with 042 applied); browser test tests/appraisal-sealed-headings.test.js.

## 044 Header clips play as supplied (Tim, 30 November 2026: "the slowmo video is too jerky. the clips i have supplied are already slowed, so lets only slowmo and clip videos that are too bulky storage/loading wise"; tested in a rollback block on a local PostgreSQL stand-in built to 043, NOT yet on the live project)
Builds on 043. Additive only: one function replaced with only what must change; no sealed copy changes.
- `appraisal_snapshot_build` (043's text): each sealed header or video file in `assets` carries `bytes` (appraisal_assets.size_bytes, or
  for a library clip header_clips.size_bytes, its copy being byte for byte); the content carries `look` 3.
- The page (appraisal-core.js clipPlay) plays a header clip at 1x, whole, looped; a file over 12 MB plays only its first 8 seconds (a
  media fragment #t=0,8, looped by the page), still at 1x. Files are never re-encoded or changed. A copy with look 1 or 2 (sealed
  before 044) plays as it was sealed: its section's own slow speed (stored `speed`, 0.6 by default), whole. The Sections screen no
  longer offers a speed.
Tests: tests/header-clip-play-rollback.js/.sql on the stand-in chain (with 042 and 043 applied); browser and Node test
tests/appraisal-clip-play.test.js.

## 045 The price evidence as a scatter (Tim, 30 November 2026, superseding the 28 November decision that the range stays off this chart; tested in a rollback block on a local PostgreSQL stand-in built to 044, NOT yet on the live project)
Builds on 044. Additive only: one function replaced with only what must change; no sealed copy changes.
- `appraisal_snapshot_build` (044's text): the content carries `look` 4. Nothing else changes: everything the scatter draws (each
  shown comparable's status, price, sold_on and listed_on, fields.ranges, prepared_on) was already sealed.
- The page (appraisal-core.js evidence, market-core.js MKT.scatter) draws the price evidence from look 4 as a scatter: price up the side,
  date along the bottom, one numbered dot per shown comparable (sold round, on the market square, for context only a diamond), the
  range shaded across the full width ("The range"; two: "The ranges" in the key, each band by its name). An on-the-market home with
  no listing date sits at prepared_on. A copy with look 1 to 3 (sealed before 045) keeps the old numbered dots, with no range.
Tests: tests/scatter-look-rollback.js/.sql on the stand-in chain (with 041 to 044 applied); browser test tests/appraisal-scatter.test.js.

## 046 The wording about the seller, not about Tim (Tim, 1 December 2026: "1-11 suggestions are good. 12, keep 'My job is...'"; tested in a rollback block on a local PostgreSQL stand-in built to 045, NOT yet on the live project)
Builds on 045. Additive only: one function replaced with only what must change; no sealed copy changes.
- `appraisal_snapshot_build` (045's text): for an appraisal written from its set-up, the words the set-up wrote before 1 December are
  sealed with the new words, each matched whole (spaces round it and case ignored), as the live page draws them (appraisal-core.js
  REWORDED, REMETHOD): heading "My opinion of price" as "The price opinion"; the paragraph "... My recommendation is marked." as "...
  The recommended method is marked."; the step "Offers any time: I bring every one to you" as "Offers any time: every one is brought
  to you"; the home section's stored label ("to show how your home could be presented"); and fields.method.text exactly as
  methodSentence wrote it ("I'd recommend a deadline sale, ..." as "A deadline sale is recommended, ...", likewise tender, auction,
  expressions of interest and negotiation, the rest kept). Tim's own sentence and a hand-loaded appraisal's words never change. The
  content carries `look` 5.
- The page draws the rest from its own words, gated on the look: the price card's line and table head, the plans line, the suburb
  lede, the reviews heading and note, the video introduction's heading and alt text, the closing heading and the "Price opinion" chip.
  A copy with look 1 to 4 (sealed before 046) draws every old phrase, exactly as sealed. Kept everywhere: the price wording ("My job
  is..."), the letter, the contact line, "What I heard from you" and the valuation label.
Tests: tests/wording-look-rollback.js/.sql on the stand-in chain (with 041 to 045 applied); browser test tests/appraisal-wording.test.js.

## 047 Before you sell, and the "as it is" estimate (Tim, 1 December 2026; tested in a rollback block on a local PostgreSQL stand-in built to 046, NOT yet on the live project)
Builds on 046. Additive only: two functions replaced with only what must change; no table, and no sealed copy changes.
- Tim's recommendations are kept with the set-up, `appraisal_views.setup.prep` (each `{what, why, cost, who, tag: plan|rec}`, his
  own), and the set-up writes them into `sections` as one section `{type: 'prep', items}` directly above the price heading. With none,
  no section is written.
- `appraisal_section_clean` (041's text): a `prep` section keeps its items, each with what to do (required: an item without it is left
  out), why, cost and who as plain text, and its tag (`plan`, else `rec`). Nothing else of an item, and nothing of the set-up, is sealed.
- `appraisal_snapshot_build` (046's text): the content carries `look` 6. The two piles need nothing new sealed: both ranges, with their
  names, were already in fields.ranges.
- The page from look 6: "Before you sell" above the price (each item's tag "Your plan" or "Recommended", what to do, why, rough cost,
  who can do it; "The range below assumes this work is done." only with two ranges; no items, no section and no chip), and with two
  ranges the first ("As it is" when unnamed) as a smaller pile (the photo, or the fallback pyramid, at 70 per cent, its labels the
  same size) beside the second ("With the work done" when unnamed), each captioned with its name and figures, one screen-reader
  description of both. A copy with look 1 to 5 draws no Before you sell, and two ranges as two piles of the same size.
Tests: tests/before-you-sell-rollback.js/.sql on the stand-in chain (with 041 to 046 applied); browser test tests/appraisal-before-you-sell.test.js.

## 048 Appraisal templates (Tim, 1 December 2026; tested in a rollback block on a local PostgreSQL stand-in built to 047, NOT yet on the live project)
Builds on 047. Additive only: one new table, six new functions, `agent_appraisal_create` replaced with one more argument. No existing
column, row, policy or trigger changes; no sealed copy changes and no new look (a sealed copy takes only v, market and marketArea from
the set-up, and the seeded templates write exactly the sections written before templates).
- `appraisal_templates`: id, name (1 to 80 characters), suburbs text[] (up to 40), setup jsonb (set-up only), is_default (at most one,
  never an archived one), archived_at (archived, never deleted), created_at, updated_at (touch_updated). RLS on: Tim (is_agent) reads;
  signed-in users may only select; only the functions write; anon nothing.
- What a template holds (`appraisal_template_clean`, the same as the portal's `APPR.templateClean`): v, note, priceWording, method, plan,
  plansOff (plans not offered), basis, prep (default Before you sell items), order (the blocks: letter, intro, heard, home, buyers, prep,
  price, sell, methods, plans, panel, reviews, closing), off (sell, methods, plans or panel switched off), words (price, sell, methods,
  methodsBlurb, plans, panelTitle, panel lines, closing), dalmore (false leaves out where Tim lives; the line only ever shows in
  Pine Hill, Liberton and Dalmore), header ('claude' only), headerOpt (clip and framing only, never an upload), home {on}, reviews {on}.
  Never the suburb, who it is for, the range, comparables, photos, the lines heard, the vendor's details or private notes. The campaign
  length and Tim's own method sentence are asked on every appraisal, so a template never holds them. Inside prep, words, order and off
  only the known keys survive (a recommendation's what, why, cost, who, tag; the wording keys; the known blocks; sell, methods, plans,
  panel), and a wrong shape is left out.
- Functions (security definer, is_agent, search_path set, never anon): `agent_appraisal_templates_list(p_archived default false)`,
  `agent_appraisal_template_save(p_id, p_name, p_suburbs, p_setup)` (p_id null makes one; null arguments keep that part; the wording
  guard; an archived one refused), `agent_appraisal_template_duplicate(p_id)` ("Copy of ...", no suburbs),
  `agent_appraisal_template_archive(p_id, p_archive default true)` (archive or restore; the fallback can't be archived),
  `agent_appraisal_template_set_default(p_id)`.
- `agent_appraisal_create(p_property, p_address, p_kind, p_different, p_template default null)`: the 034 body; with a template, the new
  appraisal's setup is a copy of the template's (cleaned) plus `template: {id, name}`. An archived or missing template is refused and
  nothing is made. A later change to the template never reaches it.
- Seeded: "Pine Hill suburbs" (Pine Hill, Liberton, Dalmore), "Rest of Dunedin" (the fallback), "Bespoke" (home and reviews on), all
  dalmore true (the line shows only in the Pine Hill suburbs, so a Dalmore home started from the fallback still gets it), each from the built-in defaults in onboarding/src/appraisal-core.js (`APPR.TEMPLATE_SEEDS`).
- In the portal (no database part): switching an appraisal's template keeps its sale method, Tim's own method sentence, the recommended
  plan, its own Before you sell items and a letter Tim has changed; the confirm box lists what is replaced and what stays. The suggestion
  reads a property's suburb from Tim's latest appraisal of it before the address, and an address with no commas still names a Pine Hill
  suburb at its end.
Tests: tests/appraisal-templates-rollback.js/.sql on the stand-in chain (033 to 047 applied); browser test tests/appraisal-templates.test.js.

## 049_key_documents (Key documents, look 7; written and tested on the local stand-in chain only, not applied)
- `setup.docs` (an appraisal's or a template's): the list, each item {id, kind std|file|link, title, std|doc|url}. None kept: the standard
  four (REA Agency Agreement Guide, REA Sale and Purchase Agreement Guide, Sample agency agreement, Marketing packages). Written into the
  sections as one section of type `docs`, last. The two REA guides are always put back (moved, never removed).
- `ap_docs_items(jsonb)` (helper, nobody may call): the cleaning rule, the same as `APPR.docsItems` and the mock's `apDocsItems`.
- `ap_docs_seal(items, property, extras)` (helper): at Send, a standard PDF frozen by its versioned file under onboarding/assets
  (`file`, `version`; the page passes the files it served as `p_extras.stdDocs`, checked by pattern, else today's), the packages by
  their address, a PDF on the property file by its `path` and `bytes` (this property's, not removed, PDF, a shareable kind; listed in
  `paths`, so it is sealed by size and eTag and opened through repo-link; only at a path repo-link serves, properties/<id>/docs or photos/<name>), a link as typed. Anything else is left out (`left_out` what
  `document`).
- Replaced with only the 049 blocks: `appraisal_section_clean` (+ docs), `appraisal_snapshot_build` (+ the standard list when an
  appraisal written from its set-up has none; the contact check reads a docs section's titles only; the list frozen; look 7),
  `appraisal_template_clean` (+ docs, standard documents and links only; `docs` an orderable block).
- `appraisal_doc_opens` (id, snapshot_id, chain_id, property_id, item, title, actor, at): Tim reads; rows never change or go
  (`guard_appraisal_kept`). Written only by `vendor_appraisal_doc_open(p_snapshot, p_item)` (signed-in, `appraisal_vendor_ok`, an item in
  that copy; Tim's own opens never recorded; 60 an hour per person per copy).
Tests: tests/key-documents-rollback.js/.sql on the stand-in chain (to 048); browser test tests/appraisal-key-documents.test.js.

## 050_your_priorities (the closing panel and Your priorities, look 8; written and tested on the local stand-in chain only, not applied)
- `appraisal_wording_problem` (replaced): text under the keys `feeBlurb` (the closing panel's blurb) and `feePreamble` (Your priorities'
  opening line) may name the fee in words and is refused instead for any figure (a digit, $, %, "per cent"); "as is" refused everywhere;
  everything else exactly as before. Every caller (the set-up guard trigger, saving, templates, Send) reads it.
- `setup.closer` {heading, feeBlurb, button, signoff}; `setup.startDate` (an appraisal's, YYYY-MM-DD); `setup.priorities` {title,
  feePreamble, thanks, qs: [{key (stable: the nine standard pri_* keys or pri_c_xxxxxxxx), text, type text|choice|date|tick, choices,
  tick, help, off, counts time|motivation|price|none}]}, cleaned by `ap_pri_set` (the same as qa-core.js `QA.priSet`).
- Sections: one `closer` section, last (its four words and `start`), sealed at Send (`appraisal_section_clean`). The question set is never
  sealed; a vendor reads it from the sent appraisal's own set-up (`ap_pri_for`, contact-checked), without `counts`.
- `qa_answers.source` gains `appraisal_priorities`; `qa_questions` gains the nine standard `pri_*` keys (grp priorities); Tim's own
  questions join the bank on their first answer. Each answer: question_key, property_id, contact_id (from person_links when known),
  source_ref = the person's `appraisal_priorities` row, value {q (the wording they saw), type, text, choice, date, ticked, confirmed |
  from_suggestion}.
- `appraisal_priorities` (one row per person per chain: email, qset (the set they saw), started_at, finished_at, seen_at/seen_by (Needs
  you done), corners (Tim's ticks), suggestions {key: {answer, sources [{kind, question, text}], shown, at}}, suggested_at,
  suggest_model). Tim reads; nobody writes directly; vendors nothing.
- Vendor functions (signed in, `appraisal_vendor_ok`): `vendor_priorities_read(p_snapshot)` (the set, their own answers, the words of the
  suggestions Tim ticked for unanswered questions), `vendor_priorities_save(p_snapshot, p_key, p_value)`, `vendor_priorities_finish`.
- `qa_answers_priorities_own` (RESTRICTIVE select policy on qa_answers, with `qa_priorities_mine(source_ref)`): a Your priorities answer is
  read only by Tim or by the person whose row it is, never through a shared contact record; other sources read exactly as before.
  `vendor_priorities_save` refuses "confirmed" or "changed from a suggestion" unless Tim ticked a suggestion for that question for that
  person. `appraisal_priorities_inputs` is per person: their own Questions before we meet (contact email theirs) or answers they wrote
  themselves (recorded_by), never everything on a shared contact.
- Tim: `agent_priorities_corner(p_id, p_corner, p_on)`, `agent_priorities_show(p_id, p_key, p_on)`, `agent_priorities_seen(p_id)`.
- Service role (doc-prefill only): `appraisal_priorities_inputs(p_chain)` (per person: only their own written answers from the
  questions before we meet, the appointment confirmation and the Quiet List seller form, and the ticked What I heard lines),
  `appraisal_priorities_suggest_save(p_chain, p_email, p_suggestions, p_model)` (a suggestion kept only with an allowed source; ticked
  ones kept).
Tests: tests/priorities-rollback.js/.sql on the stand-in chain to 049 plus tests/priorities-standin.sql; browser test
tests/appraisal-priorities.test.js; fn test tests/priorities-fn.test.js.

## 051_standard_documents (Tim's standard documents and batched document-open emails, look 9; written and tested on the local stand-in chain only, not applied)
- `std_documents` (id made on Tim's device, title, created_at/by, updated_at, archived_at) and `std_document_versions` (doc_id, version,
  path library/<doc>/v<n>-<name>.pdf in the private property-files bucket, file_name, size_bytes, sha256). Tim reads; only the functions
  write; a document is never deleted (`guard_std_doc_kept`), a version never changes. Storage policy `std_docs_agent_add`: Tim may upload
  into property-files/library/.
- `agent_std_doc_add(p_id, p_title, p_file)`, `agent_std_doc_version(p_id, p_file)` (version n+1; not while archived),
  `agent_std_doc_rename(p_id, p_title)`, `agent_std_doc_archive(p_id, p_archive)`; each file checked in storage (PDF, the size stated, in
  its own folder with its number); titles pass the wording and contact checks.
- Key documents item kind `lib` {id g-<doc>, lib, title} (`ap_docs_items`, replaced). At Send the page copies the newest version to
  properties/<property>/docs/lib-<doc>-v<n>.pdf; `ap_docs_seal` (replaced) seals that copy (version, path, bytes; in paths), never the
  library file, so a later replace never changes a sent copy; archived or not copied: left out and listed. Snapshots carry look 9.
- `appraisal_doc_mail` (snapshot_id, actor, open_ids, claimed_at; kept): which opens each email covered. `appraisal_doc_opens_claim(p_snapshot,
  p_actor)` and `appraisal_doc_opens_due()` (service role only): a person's unemailed opens of a copy are claimed together once the first is
  ten minutes old. `vendor_doc_opens_mine(p_snapshot)` (signed in: a vendor of that copy, never Tim). The notify function sends Tim one
  email per batch (types ap_doc_open from the vendor's page, ap_doc_sweep from Tim's Home).
Tests: tests/standard-documents-rollback.js/.sql on the stand-in chain to 050; browser test tests/appraisal-standard-documents.test.js;
fn test tests/doc-open-notify-fn.test.js.

## 052_doc_sweep_cron (a five-minute cron job for document-open emails; written and tested on the local stand-in chain only, not applied)
- `app_secrets` (name, value, created_at): Row Level Security on, no policies, nothing granted to anon, authenticated or the service role.
  Holds `appraisal_doc_sweep_cron`, 64 hex characters made by the migration itself the first time it runs (kept if already there); it is
  never in the repo or a test.
- `appraisal_cron_secret()` (security definer; the service role only): the notify function reads the secret to check the cron job's call.
- pg_cron job `appraisal-doc-sweep`, every 5 minutes: when `appraisal_doc_opens_due()` has a batch, posts {type ap_doc_sweep, mode cron,
  secret} to the notify function (pg_net), which compares the secret in constant time and sends each due batch once. The page-triggered
  sweep stays as a fallback; `appraisal_doc_opens_claim` still takes each batch once, so nothing goes twice. Uses the existing pg_cron and
  pg_net (as the ql-owner-updates job does); the migration does not create them.
Tests: tests/doc-sweep-cron-rollback.js/.sql on the stand-in chain to 051 plus tests/cron-standin.sql (local stand-ins for pg_cron and pg_net);
fn test tests/doc-open-notify-fn.test.js (cron path, fake secret, nothing sent).

## 053_softer_blurb_in_person (item 2B: the softer standard blurb, look 10, and Your priorities answered with Tim in person; written and tested on the local stand-in chain only, not applied)
- `ap_blurb_old()`, `ap_blurb_new()`: the earlier and the softer standard closing-panel blurbs (the page's appraisal-core.js holds the same two).
  `appraisal_snapshot_build` (replaced): look 10; a closing panel holding the earlier standard blurb word for word is sealed with the new one.
  Data: templates, and appraisals not yet sent, whose set-up (and written panel) hold the earlier standard blurb word for word take the
  new one; edited blurbs, sent appraisals and sealed copies are untouched. A look 8 or 9 copy with no words draws the earlier blurb.
- `appraisal_priorities` gains `together`, `members`, `with_tim_at`, `with_tim_by`. A shared set ("All of us together") belongs to exactly the
  owners on file (role owner, with an email) when it was made: email 'together:' plus a hash of that group, so a different group of owners
  makes a new set, never merged. `members` never changes (trigger `appraisal_priorities_members_kept`, `guard_pri_members`); helpers
  `ap_pri_group`, `ap_pri_group_key`.
- Tim only (is_agent): `agent_priorities_people(p_appraisal)` (owners on the property file with an email: name and email),
  `agent_priorities_together_read(p_appraisal, p_who)`, `agent_priorities_in_person_save(p_appraisal, p_who, p_key, p_value)` (the answer
  marked `with_tim`, recorded_by Tim, by_vendor true, on the person's contact), `agent_priorities_in_person_finish(p_appraisal, p_who)`
  (finished and seen). p_who: an owner's email or 'together'. Helpers (no grants): `ap_pri_words`, `ap_pri_owners`, `ap_pri_view`,
  `ap_pri_chain`, `ap_pri_who`, `ap_pri_row_tim`.
- Privacy: `qa_priorities_mine` (replaced) also lets an owner in a shared set read it, only while they are still an owner of the property
  (removed: no access at once; added later: never an earlier set); new permissive policy `qa_answers_priorities_shared`
  (a shared set has no contact record). 050's restrictive policy still stops a co-owner reading another owner's answers.
- `appraisal_priorities_inputs` and `appraisal_priorities_suggest_save` (replaced): a person's own in-person answers are an allowed source
  (kind `in_person`); never a shared set's.
Tests: tests/in-person-rollback.js/.sql on the stand-in chain to 052; browser test tests/appraisal-in-person.test.js.

## 054_sales_library (SL1, the Sales library, Tim 2 December 2026; written and tested on the local stand-in chain to 053 only, not applied)
Applying it changes nothing anyone sees: no comparable is written or linked, every appraisal's past-year sales and the Market figures
list read exactly as before, and no stored sale changes (the rollback test checks each).
- `market_sales` is the one record per sale (no second sales table). New columns: `method`, `living_areas` (0 to 9), `listing_id` (unique when
  set), `photos` (up to 10 `{path, position}` in the private bucket `sales-library`, under `sales/`), `photos_earlier`, `field_sources`
  (`{field: {source, at}}`), `from_comps` (filed from an appraisal's comparable, not REINZ), `past_year_in` (Tim counts such a sale in the
  past year's sales), `created_at`, `updated_at`, and generated `addr_key` (the property key). `source` may also be relab, listing or tim.
  Trigger `market_sales_keep`: only Tim removes a sale, and never one that is a comparable on a sent appraisal. No job deletes anything.
- The property key: `sales_addr_key(address, suburb)`, `sales_prop_key(address)` (helpers `sales_addr_fold`, `sales_suburb_norm`,
  `sales_key_of`): "Flat 2, 14" and "Unit B, 14" folded to 2/14 and b/14, then 034's `appraisal_addr_parts`; "number street|suburb", always
  with the sale's own suburb; a suburb written at the end without a comma is taken off. No address: keyed "sale:<id>" until an import fills
  the address, when its notes and corrections move to the new key.
- `sale_corrections` (agent read only; written by `sales_correct_set` through `agent_sale_correct` or a figure typed on a comparable):
  facts about the home (address, suburb, bedrooms, bathrooms, living areas, floor, land, type) on the property key, applying to the sale
  corrected (`sold_on`) and every later sale, never an earlier one (Tim, 2 December 2026); the newest made on or before a sale's date wins.
  Facts about the sale (date, price, method, days to sell, listing id) on `sale_id` (no foreign key: kept if the sale is removed; taken up
  again by the same sale filed again). Each keeps `was`, `was_source`, `was_at`. Clearing keeps the row (`cleared_at`). Imports never touch it.
- `property_notes` (agent read only): notes on the property key, `audience` private or prospects; removing keeps the row. Restrictive policy
  `property_notes_private_tim_only`.
- `sales_library_read(audience, ids)` (internal): THE reader (corrections applied, Property record, `home`, left out, `from_comps`,
  `counts`, photos, notes for the audience; 'tim' also gets `corrections` and `raw`).
- Replaced through the reader, same arguments, results and grants: `appraisal_suburb_sales`, `agent_market_sales_review` (sales from
  comparables only when Tim counts them; `stored` the same), and `agent_market_import` (034: months word for word; its sales through
  `sales_file`, so a stored sale's suburb, address and date never change and sources are recorded). `appraisal_snapshot_build` unchanged.
- `sales_file(p, source, at, id, mode)` (internal): 'import' (a field only from a gathering at least as new; never the date once set, the
  suburb, or an address already there), 'comp' (a comparable's lookup: fills blanks only), 'tim' (figures typed on a comparable: Tim's
  corrections), 'backfill' (the migration: a new sale only).
- `appraisal_comps.sale_id`: set only by `agent_comp_from_sale` (Tim picks from the library). Trigger `appraisal_comps_a_library`: an
  unlinked sold comparable is filed into the library when its figures are new or changed, and never changes itself; a linked one takes the
  library's figures; a removed sale (link cleared) leaves the comparable its own figures and is not filed back. `sales_sync_comps(ids,
  except)` re-applies the library to linked comparables of unsent appraisals. The migration filed existing sold comparables not already
  stored (from_comps), and linked or changed none.
- Tim only (is_agent): `agent_sales_import(batch)` (format mre.sales/1; SL2 calls it), `agent_sales_library(filter)`, `agent_sale_get(id)`,
  `agent_sale_correct(id, field, value, note)`, `agent_sale_past_year(id, on)`, `agent_property_note_add/_set/_remove`, `agent_comp_from_sale`,
  `agent_storage_watch`, `agent_storage_alert_seen`, `agent_storage_settings_save`.
- Bucket `sales-library` (private, images, agent read and add, no delete). Storage watch: `storage_watch_settings` (Supabase Pro's included
  8 GB database disk and 100 GB file storage, alert at 80%), `storage_alerts` (one open per kind; after Done, at most weekly while still over),
  `storage_usage()`, `storage_watch_check()`, pg_cron job `storage-watch` daily at 19:41 UTC (database only, no secret).
- Every sale type REINZ records is kept (Tim, 2 December 2026). `sales_kind(type)`: home (040's ap_is_home), section, lifestyle or other;
  the reader returns `kind` and `changed_at` (the latest change to the sale or a correction that applies to it). Appraisals still count homes only.
- `sales_medians(suburbs, from, to)` (internal) and `agent_sales_medians(filter)` (Tim; suburb with its joined suburbs, or a group, past 12
  months unless given): per kind, how many and the median price. Homes always get a median; sections and lifestyle blocks only with more
  than two sales (two or fewer listed instead); other kinds are listed. A sale Tim left out ("Leave out of appraisals": not a true market
  sale; this is the non-market flag, no separate column) is listed under `non_market`, flagged, and in no median.
- `sale_corrections.updated_at` (made or cleared; touch trigger). `sales_export(since)` (internal, nothing calls it yet): each sale changed
  since a time, with corrections applied and no notes, raw values or corrections: the payload for the later DwellHub agent data feed.
- `sale_removals` (agent read only; written by `market_sales_keep` when Tim removes a sale): listing id, key, suburb, date, price and address
  of each removed sale. `sales_file` refuses to file a sale matching an unrestored removal (by listing id, or key and date, or for no address
  suburb, date and price), from a comparable or an import, with "You removed this sale, so it isn't filed again". `agent_sales_removed()`
  lists them; `agent_sale_restore(id)` lets one back in (the library screen lists them with "Let it back in").
- The key functions `sales_addr_fold`, `sales_suburb_norm`, `sales_key_of` and `sales_addr_key` are granted to authenticated (pure), and
  `sales_addr_key` is security definer, so Tim's direct writes to `market_sales` (034's market_sales_agent policy) still work.
  `sales_addr_fold` also folds "Flat 2/14" and "Unit 2/14" to 2/14 and leaves out a rural delivery number ("RD 2"), with or without a comma.
- An edit of an unlinked comparable Tim typed corrects only the figures that edit changed (`sales_file` takes them as p->'correct').
Tests: tests/sales-library-rollback.js/.sql on the stand-in chain to 053; browser test tests/sales-library.test.js.

## 055_address_letter_fold (a house number's letter with or without a space; written and tested on the local stand-in chain to 054 only, not applied)
- `sales_addr_fold` (054, replaced; same signature and grants): after 054's folding, a single letter after a house number is joined to it
  when another word follows ("19 B Esplanade" keys as "19B Esplanade", "344 C Highgate" as "344C Highgate", "2/14 B Highgate" as
  "2/14B Highgate"), whatever the street. Lot numbers, unit slashes and 14A against 14 stay apart. 034's `appraisal_addr_parts` is unchanged.
- On apply: the sales whose stored `addr_key` changes are touched (address set to itself) so the generated key is worked out again; their
  `updated_at` moves to now; no other sale is touched. Notes and corrections on an old key move to the new one; where two keys join and both
  hold an active correction of the same field from the same date, the newer stays and the older is cleared (cleared_by '055 joined two
  spellings', kept). `sale_removals.addr_key` is worked out again. Sales that then share a key and a date are kept, not merged.
- `tests/address-letter-check.sql`: read only, run before applying: the key changes, the pairs that would share a key and date, and the
  notes, corrections, removals and property-file keys involved.
Tests: tests/address-letter-rollback.js/.sql on the stand-in chain to 054; tests/sales-library.test.js (the mock folds the same way).

## Removals and the Healthy Homes start (migration 058, 4 December 2026; additive: no existing function, trigger or policy changes)
- `record_shelf` (`kind` appraisal or property, `record_id`, `state` archived or removed, `at`, `by`, `label`, `kept`): where a record
  sits, kept beside the records and never on them, so a sent appraisal's row is never written. Agent reads; only the functions below
  write. A property is only ever `removed`. `label` is what the Removed list calls it. `kept`: for a property, `address` (put back on
  restore); for an appraisal, `archived` (it goes back to Archived), `with_property` (it came off with that file and comes back only
  with it) and `held` (why the 30-day delete was refused; a held one is never deleted).
- `prop_agent_not_removed` on `properties` (restrictive, select, authenticated): Tim's own reads never return a file in Removed, so no
  list, picker or page shows one and he can't change one directly. Vendors' reads are untouched. Security-definer functions still see
  every row. `property_is_removed(id)` is the test (callable by a signed-in user, as the policy needs).
- A removed file's `address` is set to '' (and kept in `record_shelf.kept`), so the address matchers in `agent_inspection_start`,
  `agent_fv_start` and `agent_appraisal_create` no longer find it and the same address can be started as a new file. Restore puts the
  address back, and is refused while another file holds it (written the same, or the same by `appraisal_addr_same`).
- Two new triggers keep it that way (after the independent review): `removed_property_address` on `properties` (before update of
  address) leaves a removed file's address blank whatever writes to it (`agreement_after` and `prelisting_after` copy an address onto
  a property; the rest of their change still lands), and `removed_file_guard` (before insert on `first_visits`,
  `property_inspections`, `appraisal_views`, `agreements`, `prelistings`) refuses new work on a removed file: "This property file is
  in Removed. Bring it back first".
- `agent_appraisal_shelve(id, action)`: archive, unarchive, remove, restore. Archive: any appraisal. Remove: only when
  `appraisal_delete_block(id)` is '' (never sent, no sealed copy, not an update of a sent one, no vendor answers or opens, no Questions
  before we meet started from it). Restore: within 30 days; not while its property file is in Removed.
- `agent_appraisal_purge(id, dry)`: after 30 days in Removed. Dry says whether it may still go (and marks it `held` if not); the page
  then takes its files out of storage (`appraisal-media`, `appraisal-video`) and calls again, which deletes the `appraisal_views` row
  (its comparables, photo records, drafts and readings go by the existing cascades). Runs when Tim opens Appraisals (`apvSweep`).
- `agent_property_removable(id)` and `agent_property_shelve(id, action)` (remove, restore): `property_remove_block(id)` is '' only when
  nothing is signed, sent or filed: no agreement beyond a never-sent draft (and no signature, ID check, AML file, lawyer link or email on
  one), no Questions before we meet that were sent or answered, no client sign-in, no sent appraisal, nothing in any offer table, no
  form, no document other than photos (and no shared photo), no check sent to vendors, no property event other than
  filed_as_different, no listing, campaign figures or buyer feedback. Removing takes its never-sent appraisal drafts with it. Nothing
  is deleted: after 30 days a removed file can no longer be restored by the function and stays hidden.
- `agent_form_start(property, 'healthy_homes')`: Tim's own start, on the property's agreement in force (its newest that isn't ended or
  cancelled), which must be signed or countersigned (so not while a newer draft agreement is under way, as on the page); the
  same `property_forms` row `vendor_form_start` makes (`created_by` his email), logged as `form_started` with `by: agent`. One per
  agreement, as before. The Vendor Declaration can't be started this way.
Tests: tests/removals-rollback.js/.sql (on live, rolled back); tests/removals.test.js (the mock mirrors the functions and the policy).

## 059_leads (Leads pass 1, with full contact and property profiles, 6 December 2026; written and tested on the local stand-in chain only, NOT applied)
One table, new columns, two widened checks, one new document kind, new functions and triggers; two existing functions are replaced,
each tightened (never loosened) from its live definition with one change: `qa_mine` and `agent_person_link_resolve` (see below). No other
existing function, trigger or policy is changed. Applying it changes nothing anyone sees (every property stays a file, every person a contact, `leads` starts empty).
- `leads` (kind seller or buyer, status open or closed, place, property_id (a seller's always, a buyer's never), contact_id, came_from,
  link (http or https), told_by, told_by_contact_id, said, notes, connected_at, lockedon_added_at, became_file_at, closed_at,
  closed_reason sold_other, not_selling, no_reply or other, closed_note, created_at, updated_at, created_by). RLS: Tim reads; nobody writes.
- `properties.profile_only` (default false): a lead's property, or a place someone owns recorded on their profile. Trigger
  `profile_only_guard` (only the lead functions, through the transaction setting `app.lead_make`, make one; a file is never made profile
  only). Trigger `record_shelf_profile_only` (058's Removed never takes one). Trigger `lead_becomes_file` (after insert on first_visits,
  property_inspections, appraisal_views, agreements, prelistings): clears the mark and stamps the property's open leads `became_file_at`.
  No read policy hides it: the page leaves it out of its lists of files (LEADS-PLAN.md lists them).
- `crm_contacts.relationship` (lead, contact, customer, client; default contact) and `temperature` (dormant, warming, timeframe,
  in_transaction; default dormant). `crm_contact_methods.got` (given or found; null on existing rows), `found_where`, `found_on`.
- `person_links.source` gains 'lead'. `crm_communications.channel` gains door_knock, direct_message, sighting. `crm_communication_links.lead_id`.
  `crm_tasks.lead_id`, one open step per lead (`crm_tasks_one_open_per_lead`). `repo_kinds` gains 'Post or listing screenshot' (agency,
  never shared, never exported; in repo-core's SPECIAL_KINDS).
- Tim's functions (security definer, is_agent, closed to PUBLIC and anon): `agent_lead_create(p)`, `agent_lead_save(id, p)`,
  `agent_lead_person(id, p)` (person_find matching; a new person is a lead; never property_people, prelistings or agreement_people),
  `agent_contact_save(contact, p)` (notes, name shown; wants saved with no property, so qa_from_profile's answers carry none),
  `agent_contact_method(contact, p)`, `agent_contact_owns(contact, p)` (crm_property_links owner, source relab_tim),
  `agent_lead_touch`, `agent_lead_step`, `agent_lead_close`, `agent_lead_reopen`, `agent_lead_connect` (lead people become contacts,
  dormant), `agent_lead_lockedon`, `agent_lead_council(id, lookup)` (a fitting stored lookup's values onto the profile as council values,
  profile_record 'auto', never ticked; only while profile only), `agent_lead_note` (property_notes on the address key), reads
  `agent_leads`, `agent_lead_get`, `agent_person_get`, `agent_people`, `agent_lead_people_for(property)` (given emails only).
  Internal: `lead_text`, `lead_addr`, `lead_property_for` (exact address match, the first visit's lock), `lead_method`, `lead_person_json`.
- A contact avenue's mark only ever moves towards given (`lead_method`): found is set only on a row 059 makes as found; a row with no mark
  or marked given is never made found; a found one is never changed by a capture or an add, whatever is sent, and becomes given only by
  `agent_contact_method` with `given_now` (Tim's "They've given me this now" on that avenue). `agent_lead_person` and
  `agent_contact_method` say `kept_found` when an avenue sent was already found; `agent_lead_create` says `file` when the place is a file. Owner links from a lead are reopened only when the link
  came from a lead (a link a file ended stays ended). `agent_lead_note` refuses once the place is a property file.
- After the independent review: two existing functions are tightened, each replaced from its live definition with only one change:
  `qa_mine` ignores an email method marked found (so a found email never reads a vendor's answers); `agent_person_link_resolve` carries
  `got`, `found_where`, `found_on`. `agent_lead_council` records council values beside (`never`), never chosen or written onto the
  property row. `property_notes.lead_id` (notes written from a lead move with its property's address). `agent_lead_met(property,
  contact)` (a lead's person met at the First visit becomes a contact). `agent_lead_create` refuses a loose address match unless
  `different`, and stamps `became_file_at` at once at a file's address. A person with no name has `display_name` ''. `agent_people`
  adds only people from a lead; `agent_person_get` owns lists owner links only. "Instead" ends the first person's owner link.
Tests: tests/leads-standin.sql (the live crm tables and helpers 059 builds on), tests/leads-rollback.js/.sql (local stand-in: every check
passed; also the practice run on live); tests/leads.test.js (the mock mirrors the functions and triggers).

## 060_capture_key.sql (Works with no signal, 7 December 2026; written, NOT applied)
- `leads.client_key text` (nullable; `^[A-Za-z0-9_-]{8,64}$`), unique index `leads_client_key` where it is not null. Existing leads keep
  none. Quick capture makes a fresh key on the phone for every Save and sends it again unchanged from the phone's kept copy.
- `agent_lead_create(p)` replaced from its live definition (body md5 before 3710ea71a0191d261227b5bdd5a33010, the same as 059's file)
  with the lines marked 060 only: `p.client_key` checked; the key's advisory lock taken; a lead already holding the key is returned in the
  same shape as a fresh save plus `already_saved: true`, and nothing is made or changed; otherwise the key is stored on the new lead; a
  unique violation on the key (a write the lock never saw) undoes everything the call made and returns the existing lead. No key: as
  before. Same grants and security (Tim only, security definer, search_path public, closed to PUBLIC and anon).
- `agent_lead_met(uuid, uuid)` dropped (unused since the 7 December follow-up: "Here" at the First visit only marks a person present).
Tests: tests/capture-key-rollback.js/.sql (local stand-in chain with 059 applied), tests/capture-key-race.js (two connections),
tests/no-signal.test.js (the mock mirrors the key and the repeat).

## 061_several_leads.sql (Several leads, one contact, 8 December 2026; written and tested on the local stand-in chain only, NOT applied)
- New table `lead_people` (id, lead_id fk leads on delete cascade, contact_id fk crm_contacts on delete cascade, part in owner, co_owner,
  buyer, co_buyer, developer, neighbour, family, adviser, other; connect_first; created_at, updated_at; unique (lead_id, contact_id);
  partial unique index one connect_first per lead). RLS on, `is_agent()` reads, nobody writes directly, closed to anon. Backfilled with
  one connect-first row per lead with a person. `leads.contact_id` always equals the connect_first person.
- `person_links.source` gains `lead_person` (one row per lead_people row; how the First visit files a lead's people by their record).
- `crm_contacts.archived_by` (set only by `agent_person_archive`).
- Replaced from live with lines marked 061: `agent_lead_create`, `agent_lead_save`, `agent_lead_person`, `agent_lead_touch`,
  `agent_person_link_resolve` (one branch). Replaced with fields added: `agent_leads`, `agent_lead_get`, `agent_person_get`,
  `agent_lead_people_for`. Changed: `agent_lead_connect` (connect-first person only).
- New (Tim's, security definer, `is_agent()`): `agent_lead_people_add`, `agent_lead_people_set`, `agent_lead_use_record`,
  `agent_person_connect`, `agent_person_archive`, `agent_person_restore`, `agent_people_archived`. New helpers (nobody may call):
  `lead_people_put`, `lead_possible_same`, `lead_doubt_words`, `lead_connect_person`, `lead_person_join`, `lead_people_json`, `lead_doubts_json`.
- Not changed: person_find, person_link, the person_links unique rule, the First visit's functions, any trigger on signed records
  (guard fingerprint 760e3d102c39745128881f89f0bf8534 before and after in the rollback test).
Tests: tests/several-leads-rollback.js/.sql, tests/several-leads.test.js, tests/several-leads-screens.test.js. Notes: LEADS-PLAN.md.
- After the review (same file): `crm_profiles.lead_id` (fk leads, on delete cascade; unique where not null): a goal's own wants.
  New `agent_lead_want`, helper `lead_want_json`; `agent_contact_save` and `agent_lead_reopen` replaced from live with lines marked 061;
  `lead_possible_same` returns (contact_id, words); `lead_doubt_words` gone. Stand-in: tests/several-leads-standin.sql (crm_tags, crm_contact_tags).
- After the re-review (same file): `crm_contacts.contact_since` (backfilled from leads.connected_at); helper `lead_stamp_connected`;
  "Same person" never refused for a want (written into the kept person's notes); archived records out of people-around lists.

## 063_person_files.sql (Lead photos and documents, part 2: a buyer's files with the person, and picking the card picture, 11 December 2026; written, NOT applied)
- `property_documents.property_id` may be empty; new `contact_id` (fk crm_contacts); check: exactly one of the two. A person's file is
  only kind Photo, Post or listing screenshot or Other (`repo_person_kinds()`), uploaded by Tim, never shared, never read, never part of
  an inspection, stored exactly at `people/<contact>/photos/<name>` or `people/<contact>/docs/<name>` in `property-files` (storage policy
  `repo_agent_add_person`). Deleting one is refused in its own words. `property_document_events.contact_id` carries the person.
- `leads.card_doc_id` (fk property_documents): the goal's picked card picture, set and cleared only by `agent_lead_card(p_id, p_doc)`
  (a photo or post screenshot with a preview, not removed, on a seller goal's place or with a person on a buyer goal). `agent_leads`
  returns it only while it still fits (`lead_card_doc`); `agent_lead_get` returns the raw column (the page checks it).
- New (Tim's, security definer): `agent_repo_add_person(p_contact, p_item)` (as `agent_repo_add`; the same key again is the same row;
  a key used for another person's file is refused; a file for a person since joined follows them, `person_kept`), `agent_lead_card`.
  Helpers (nobody may call): `lead_card_fits`, `lead_card_doc`, `person_kept`.
- Replaced from live with lines marked 063: `guard_property_document`, `log_property_document`, `agent_repo_add` ("That item is filed
  with a person" for a person's key), `lead_person_join` ("Same person" moves the duplicate's files to the kept person), `agent_leads`.
Tests: tests/person-files-rollback.js/.sql; the page: tests/lead-photos-2.test.js. Notes: LEADS-PLAN.md.

## 064_market_spread.sql (The market band, 15 December 2026; written and tested on the local stand-in chain only, NOT applied)
Nothing new is stored: no table, column, trigger or row. The middle half of sales and the price bands are worked out each time they are
read, and one reader hands the merged months to Tim's draft page and to the sealing of a sent appraisal, so the two never differ.
- `ap_is_home(type)` (040, replaced from live with one word added): a type naming livestock ("Livestock - Finishing", "Livestock") is
  not a home (Tim, 16 December 2026: "Yes, farms are not homes"). Every reader of `home` and `sales_kind` follows (such a sale is kind 'other'),
  including the appraisal's "Every home sold in ..." and the buyer area report's medians.
- `market_spread(area)` (internal, security definer): for Dunedin or Dunedin City only (else `[]`, the library being Dunedin City sales),
  each month's `lower_quartile` and `upper_quartile` (percentile_cont 0.25 and 0.75, rounded) and `bands` (7 fixed bands: under $400,000,
  $100,000 steps to $800,000, $800,000 to $1,000,000, $1,000,000 and over; in the stored shape, no `from` on the first, no `to` on the
  last, every band even at 0) and `homes`, from `sales_library_read('prospects')` where not left out, a home and counted (054's
  appraisal_suburb_sales rule: Tim's corrected price, date and type). A month only when it has a `market_months` row for that exact
  area, at least 30 homes, homes at least half its stored `sales`, lower < upper, and the stored median inside them.
- `market_report_months(area)` (internal, security definer): THE reader of an area's months for the report. Each stored month as 053's
  sealing built it (jsonb_strip_nulls of area, month, median, lower_quartile, upper_quartile, sales, days_to_sell, bands, source,
  gathered_at), except: no stored pair of quartiles and the month in market_spread: the library's pair and `spread_from: 'library'`;
  no stored bands and the month in market_spread: the library's bands and `bands_from: 'library'`. A figure the source supplied wins.
- `agent_market_report_months()` (security definer, `is_agent()`, granted to authenticated): every area's months through the reader,
  ordered by area then month. The draft appraisal and the Market figures preview read it, falling back to the table if it fails.
- `appraisal_snapshot_build` (053's text, live body md5 87428d2dd711bc1ffc063742aaf1eec4) replaced with only the statement that fills
  the market report's `months` changed: the same area and twelve months, read through `market_report_months`. Same grants.
- market-core.js: a month marked from the library adds one sentence after the source line; an unmarked month (every copy sealed before)
  draws exactly as before. Vendors read the sealed content whole (037), so the marks reach their view unchanged.
Tests: tests/market-spread-rollback.js/.sql (local stand-in chain to 055 plus 062, with tests/market-spread-standin.sql; also meant for
the practice run on live), tests/market-spread.test.js (the mock mirrors the reader and the livestock word).

## 065_for_sale_homes.sql (Homes for sale now on an appraisal, look 11, 16 December 2026; written and tested on the local stand-in chain to 064 only, NOT applied)
Additive: one new nullable column and two functions replaced with only what must change. No row, policy, grant or trigger changes.
- `appraisal_comps.days_on_market` integer, check 0 to 3650 (`appraisal_comps_days_on_market_check`), null when not typed. Only used
  for a home for sale (status listed): the days on the market as Tim typed them; null means worked out from `listed_on` to the
  appraisal's date. Written by Tim on the Comparables screen through the existing agent policy. Not filed to the Sales library (054
  files status 'sold' only) and not in a comparables pack (a report's listing comes in with `listed_on`; the days are worked out).
- `appraisal_snapshot_build` (064's text, live body md5 6ce39f42426bf241941299616b7a9841) replaced: seals look 11; writes the shown
  comparables sold and for-context first, then listed, each group in position, created_at, id order; a listed one carries
  `days_on_market` (Tim's figure, else prepared_on, or today in New Zealand with no date, minus listed_on, never negative) and
  `days_at` (the date counted to), both fixed at sealing, both left out when neither is known. Same grants.
- `agent_appraisal_new_version` (042's text, live body md5 5c4468554d6018a4145674e81ac76ae8) replaced: copies `days_on_market` too.
- Look 11 (appraisal-core.js): "Recent sales" (sold and for-context) then "For sale now" (listed), numbered straight through on the
  cards, the scatter and its figures table, and "Comparable N" in the suburb's sales; no All / Sold / On the market buttons; a for-sale
  card is tagged "For sale now", its large line is the marketing method with the advertised price where the method carries one
  (none for deadline sale, auction, tender or by negotiation, and no square on the chart), then "Listed <date>, N days on the market at
  <date>". A copy sealed at look 10 or below draws exactly as before (tests/files/appraisal-core-1aa5ae3.js and market-core-1aa5ae3.js).
Tests: tests/for-sale-homes-rollback.js/.sql (local stand-in chain to 064; also meant for the practice run on live), tests/appraisal-for-sale-core.test.js,
tests/appraisal-for-sale.test.js (the mock seals look 11 in the two groups with the days fixed, and checks the column's range).

## 066_compare_scale.sql (The comparison scale and reason chips, look 12, 16 December 2026; written and tested on the local stand-in chain to 065 only, NOT applied)
Additive: three new columns and two functions replaced with only what must change. No row, policy, grant or trigger changes.
- `appraisal_comps.compare_step` smallint, check -3 to 3 (`appraisal_comps_compare_step_check`), null when not set: where the vendors'
  own home sits against this comparable, as Tim set it (-3 much inferior, 0 comparable, 3 much superior).
- `appraisal_comps.compare_lifted` and `compare_held` text[] not null default '{}', each at most 24 items and 2,000 characters in all
  (`appraisal_comps_compare_lifted_check`, `appraisal_comps_compare_held_check`): the reason chips Tim tapped (what lifted the other
  home, what held it back), stored as the chips' labels. Tim only: never sealed, never drawn for a vendor. The chips come from the tap
  lists `comp_lifted` and `comp_held` (src/property-lists.js); his own added chips are kept in `tap_list_extras` through
  `agent_tap_extra`, unchanged. All three are written by Tim on the Comparables screen through the existing agent policy.
- `appraisal_snapshot_build` (065's text, live body md5 a75d27aa754b62a4d7e38402333e56b3) replaced: seals look 12; a sealed comparable
  carries `compare_step` only when its wording is sealed too (ticked, not empty, passed both checks) and the step is set. The sealed key
  list stays explicit, so the chip lists never reach a vendor. Same grants.
- `agent_appraisal_new_version` (065's text, live body md5 8cbd37eb5483cdd73e49d69291493a58) replaced: copies the step and both chip
  lists too.
- Look 12 (appraisal-core.js): a comparable whose wording is shown and that carries a step draws one more pill after the others, from
  "This home has a clear edge" (-3) through "Much alike" (0) to "Yours has a clear edge" (3). A copy sealed at look 11 or below draws
  exactly as before (tests/files/appraisal-core-b34e535.js).
Tests: tests/compare-scale-rollback.js/.sql (local stand-in chain to 065; also meant for the practice run on live),
tests/appraisal-compare-scale.test.js (the mock seals look 12 with the same step rule, never the chips).

## 067_for_sale_library.sql (The For-sale list, 17 December 2026, revised the same day after three independent reviews, for Tim's 5:00pm ask to type in addresses and have their details loaded, and after a fifth and a sixth review; written and tested on the local stand-in chain to 066 only, NOT applied)
Additive: one new table, two new columns, internal helpers and triggers, twelve functions for Tim, and one function replaced with only
the two new columns. No existing row, policy, grant or trigger changes; sealing (`appraisal_snapshot_build`), `guard_appraisal_comp`,
signing and fingerprints untouched.
- `for_sale_homes`: one row per home for sale Tim has put on an appraisal (or typed in for one, or a pack offered for one). Address and suburb,
  `addr_key` (generated, `sales_addr_key`), `listing_id` (unique when set), `status` offered | for_sale | sold | withdrawn,
  `offered_for` (the appraisal a pack offered it for) and `offered_for_more` (uuid[]: other appraisals a later pack found it for), both
  only while offered, the listing's figures (method, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, agency,
  ad_text), source relab | reinz | report | tim | comp, `field_sources` ({field: {source, at, corrected}}: a figure Tim corrected, or
  typed on a comparable of his own, is never changed by a later pack; `sold`: {source tim, at, unmarked} when he said a sale wasn't this
  home's; `withdrawn`: {source tim | auto, at, why}: auto when the list itself kept an older listing as withdrawn, why sale_removed (Tim removed the sale) | no_longer_fits; tim with why
  removed when he removed a typed address from a panel), `photos` (paths of photos already filed on his appraisals, at most 30; never copied here), `note` (his), `sale_id`
  (market_sales, while sold; on delete set null), `sold_marked_at`, `not_sale_ids` (uuid[]: sales he said aren't this home's, never used
  to mark it again), `checked_on` (his last "Still for sale"), `fill_asked_at` (an address Tim typed, waiting for Claude to load its
  details: only while offered; cleared when they arrive (`field_sources.fill` {source, at, not_found false}: where they were loaded
  from), when Claude marks it not found (`field_sources.fill` {source, at, not_found true, why}), or when Tim ticks it or types it in). One open (offered or for sale) row per addr_key. RLS on: Tim reads; nobody
  writes except the functions and triggers below. Never in market_sales, so never in the Sales library, medians, market figures or the
  DwellHub send.
- `appraisal_comps.for_sale_id` (the list row, on delete set null) and `appraisal_comps.sold_seen_at` (Tim's "Leave it"). Never sealed.
- The rule for a home's sale (`for_sale_sale_fits`, one internal function both sides use; `for_sale_sold_match` picks the newest): the
  sale, read as Tim's Sales library corrections leave it (`for_sale_sales(ids)`: the corrected address, suburb, their addr_key, sold_on
  and listing_id, by the same rule as `sales_library_read`), has the row's listing number or its addr_key, sold on or after its
  listed_on (else the NZ date it joined the list), isn't in not_sale_ids, and isn't marked on another row. Only a row with status
  for_sale is matched, never one only offered. `for_sale_sold_match(h, sale)`: with no sale (a write to the home) its candidates are
  the sales under its address or listing number as filed, sales corrected to its listing number, and the sales of properties whose
  address or suburb Tim corrected; with a sale (the market side) that sale instead of the corrected ones.
- Triggers: `for_sale_homes_rules` (before insert or update on for_sale_homes, before its touch trigger): a for_sale row whose sale is
  already filed becomes sold, whichever way it got there (joined, ticked, corrected, back on the market); a sold row whose sale_id is
  cleared (the sale removed, or no longer fitting) goes back to for_sale and is matched afresh, or to withdrawn if the home is on the
  list again under a newer listing (field_sources.withdrawn source auto, why sale_removed when the sale is gone from market_sales, else
  no_longer_fits); a sold row whose address, suburb, listing_id, listed_on or
  not_sale_ids changes (on the list page or through a comparable) is checked against its sale again and loses it when it no longer
  fits; offered_for(_more) and fill_asked_at only while offered, sale_id only while sold. `for_sale_homes_released` (after update on for_sale_homes,
  when old.sale_id is set and sale_id changes; a plain after update, since the rules trigger clears sale_id without it in the SET list):
  runs `for_sale_sales_recheck` for the sale the row let go of, so Back on the market, or Tim correcting the home's address, listing
  number or listing date, gives it to another home for sale with its address or listing number at once. `appraisal_comps_b_forsale` (before
  insert or update on appraisal_comps; after 054's `appraisal_comps_a_library`, before the guard): a listed comparable on a draft joins
  the open row with its address (filling blanks) or makes one, figures from a comparable Tim typed marked as his; a linked one whose
  figures Tim changes passes them to the list as his corrections, and a changed address or suburb too unless another open row has it.
  `appraisal_media_for_sale` (after insert): a photo of a linked listed comparable is recorded on its row by path, one per file name.
  `market_sales_for_sale` (after insert or update of listing_id, addr_key, sold_on, address, suburb) and `sale_corrections_for_sale`
  (a constraint trigger after insert, update or delete on sale_corrections, deferred to the end of the transaction, so a correction
  replaced in one save is read once; for the sales the old and new correction apply to: its own sale, or every sale of the property
  from that sale on) both run `for_sale_sales_recheck(ids)`: a row each sale marked that it no longer fits loses it first, then each
  for_sale row with its corrected listing number or address takes its newest fitting sale (releases before matches, so a sale moving
  between homes reaches the second whatever the ids). The market trigger skips a sale with no correction and no home at its address or
  listing number. The recheck skips a home whose write meets a unique_violation (only possible when two saves land at the same moment),
  leaving it as it was, so the database's own message never reaches Tim: a sold home skipped this way keeps its sale until its address,
  suburb, listing number, listing date or not-this-home's sales change, or the sale is filed again; a home for sale skipped this way is
  matched at its next write, or when the sale is filed again. Neither writes market_sales or sale_corrections; `sales_correct_set` and `agent_sale_correct` are unchanged.
- Tim's functions (security definer, `is_agent()`, granted to authenticated only; each says a double tap's unique_violation plainly):
  `agent_for_sale_list(filter)` (status for_sale | to_check | sold | withdrawn | all, q, page: 50 rows a page; never an offered row nor
  one Tim removed from a panel; counts from the table's
  columns; the page's sales read in one `sales_library_read` call; to_check = for sale and 84+ days since the latest of listed_on,
  checked_on and the day it joined the list), `agent_for_sale_near(appraisal)` (offered for this appraisal, in offered_for or
  offered_for_more, then its suburb and the suburbs joined with it, then the rest of the homes for sale; never one on it, never one
  offered only for other appraisals), `agent_comp_from_for_sale(appraisal, ids)` (adds them as listed comparables with their figures,
  linked; returns the photos to copy, only one once the listing is over 12 months old: the cover, else the first; refused on a sent
  appraisal; a typed address still waiting for its details is skipped: "Its details are still loading"), `agent_for_sale_save(id, fields)` (his corrections, address and suburb included, refused plainly when another open row has
  that address; note; the answers still, withdrawn, back: from withdrawn, or from sold, which puts that sale in not_sale_ids; each
  row as drawn carries withdrawn_by tim | auto, withdrawn_why sale_removed | no_longer_fits for auto, and newer_open: the page then
  says "Its newer listing is on your list" and offers no Back on the market), `agent_for_sale_offer(appraisal, pack)` (an mre.comps/1 pack's homes for sale offered
  for that appraisal, or a known one's uncorrected figures updated; one already offered for another appraisal stays so and gains this
  one in offered_for_more; a home it can't read is reported in plain words, never the database's message; on the panel under the
  "Paste a pack instead" fold), `agent_for_sale_request(appraisal, addresses text[])` ("Type in the addresses": up to 20, 3 to 300
  characters, the suburb after the last comma (a city, postcode or country after it left off), else refused "Add the suburb, e.g. 14
  Sample Street, Saint Clair"; each filed as offered for the appraisal and waiting; one already for sale not added again (already, with
  on_this); one only offered with its figures (at least one number or date) offered here too and reported in already (offered true:
  the panel ticks it ready), never put back to waiting; one only offered and still waiting, not found, or with no figure at all asked
  again and offered here too; refused unless the
  appraisal is a draft or ready: "This appraisal isn't being prepared any more. Make an updated version to add homes"; returns {asked,
  already, refused}, each reason plainly), `agent_for_sale_waiting()` (for Claude's run, FOR-SALE-LOAD-RUN.md: every typed address still waiting on a draft or
  ready appraisal, oldest first: id, address, suburb, appraisal_id), `agent_for_sale_fill(id, fields, source)` (for Claude's run: one
  waiting address's method, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, agency, ad_text, listing_id,
  source_url from relab (reinz accepted for when REINZ has been checked as a source; the run reads Relab only), each marked with that
  source, fill_asked_at cleared, the source recorded in field_sources.fill; a field Tim corrected is kept; a listing number another row
  has is left off; refused when nothing was read (no number or date: price, listed_on, bedrooms, bathrooms, living_areas, floor_m2,
  land_m2 or cv; words, a link or a listing number alone are not a reading: "Nothing was read for it: mark it not found instead"),
  when the listing date is in the future ("The date listed can't be in the future") or over 12 months ago ("The date listed is over
  12 months ago, so it isn't a current listing: mark it not found instead"); or {not_found, why} (no why: "Not found on Relab"), and
  the panel says "Not found: why" for a not-found reason, "Couldn't load: why" for any other (e.g. "Relab's page has changed"),
  and offers "Type it in" and "Remove"; the same checks and plain words as
  agent_for_sale_offer; the row stays offered until Tim ticks it; each row as drawn carries fill waiting | not_found, fill_why, and
  fill_source relab | reinz once loaded or looked for, so the panel names only the source used, e.g. "Loaded from Relab"),
  `agent_for_sale_remove(appraisal, id)` ("Remove" on a typed address still waiting or not found: offered for another appraisal too,
  it only leaves this appraisal's panel; else withdrawn as Tim's removal, field_sources.withdrawn {source tim, at, why removed}, any
  listing number let go, never on the list page; refused unless the appraisal is a draft or ready, as typing, in its own words
  ("This appraisal isn't being prepared any more. Make an updated version to change its homes"; the panel shows no Remove then), and plainly on one with its figures, one already ticked, one removed already, or one not offered for
  this appraisal),
  `agent_for_sale_needs()` (appraisals with status draft or ready only: each listed comparable whose row has sold, until swapped or left;
  one `sales_library_read` call), `agent_comp_for_sale_swap(comp)` and `agent_comp_sold_seen(comp)` (draft or ready only, refused
  plainly otherwise).
- `agent_appraisal_new_version` (066's text, live body md5 9e0bd5320534e025ce64bf2ccf3d7324) replaced: copies for_sale_id and
  sold_seen_at too. Same grants.
- Not done: existing listed comparables are not backfilled (they join when next saved, or in an updated version). A home withdrawn or
  sold and listed again at the same address becomes a new row.
Tests: tests/for-sale-library-rollback.js/.sql (local stand-in chain to 066; also meant for the practice run on live),
tests/for-sale-library.test.js, tests/for-sale-library-fixes.test.js, tests/for-sale-library-fixes2.test.js and
tests/for-sale-library-fixes3.test.js, tests/for-sale-library-load.test.js, tests/for-sale-library-fixes5.test.js (the fifth review's
fixes on the panel) and tests/for-sale-library-run-note.test.js (the run note's own scripts against Relab-shaped pages) (the mock mirrors the table, triggers and functions, and reads the market side's candidates as the
SQL does).

## 068_sales_report.sql (The Dunedin Sales Report, walled, with its permalink, 17 December 2026; written and tested on the local stand-in chain to 063 only, NOT applied)
Additive: two new tables, one widened check, new functions, and `agent_leads` replaced from its live body with one line added. Edited
in place after the four independent reviews of 17 December 2026 (still not applied). No
signed-record guard, trigger or existing policy changes (the rollback test checks the guard's fingerprint before and after).
- `report_signups` (RLS on; agents read through `report_signups_agent_read`; anon nothing; authenticated read only): one row per email
  (unique, lower case, and one strict shape checked by the table:
  `` ^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$ ``, the same as
  report_public_signup, the door and the page, so no comma, semicolon, space, bracket or quote) that asked for the report. `first_name`, `last_name`, `email`, `mobile` as typed and `mobile_norm` (a NZ mobile
  02..., or + and a country code from overseas: shape only), optional `mainly` (buying | selling | curious), `wants_update` (the form's
  tick: they would like the market update; never consent, it only puts the question first on their report), `consent` (starts false;
  set only by their own tap on the button on their report) with `consent_at` and `consent_words` (the exact words shown with the
  button; all three set together or not at all), `via` print | online and `tag` (from `?from=` on the link), `net_hash` (a fingerprint
  only), `token_hash` (SHA-256 of the link's token; the token itself is never stored: it is base64url(hmac(id, offer_settings.net_salt)),
  so the same link can be sent again), `sent_count`, `last_sent_at`, `send_error`, `opened_at`, `last_opened_at`, `open_count`,
  `contact_id`, `lead_id`, `suburbs_viewed`, the optional `address` and `timing` (soon | year | watching) with `more_at`, and
  `call_asked_at`, `call_mailed_at`, `call_mail_error` (Tim is emailed once for each ask; from 078 they can ask again once it is finished) and `dismissed_at` (its lead is gone; never made again).
  Names are stored plain (curly apostrophes and other hyphens made ' and -). A row never opened is deleted 30 days after its last email
  (in report_public_signup's cleanup).
- `report_cache` (RLS on, no policies; anon and authenticated nothing): one row (id 1) with `to_on`, `built_at`, `teaser` (city figures
  and suburb counts) and `rows` (the report's rows), made fresh by `report_cache_fresh()` at most every five minutes and each new NZ day.
  The teaser reads only `teaser`, the report only `rows`.
- `offer_hits` (018) kind check gains report_info, report_signup, report_send, report_spam, report_bad, report_view, report_photos,
  report_more, report_cap (the site's daily cap reached: Tim told once), report_wide (a sign-up, or a robot's try, from an IPv6 /48). `person_links` is not changed.
- Helpers (internal, no grants): `report_consent_ask` (the button's words and the line under it), `report_consent_words` (the two
  joined: what a yes keeps), `report_suburb`, `report_token`, `report_token_hash`, `report_stamp`, `report_stamp_age`, `report_window`,
  `report_rows` (the last twelve months of `sales_library_read('prospects')`, homes only, not left out, farms excluded by `ap_is_home`),
  `report_groups`, `report_look` (header clip, Tim's picture and contact from `site_profile_public`), `report_hit`, `report_by_token`,
  `report_signup_join` (the person and lead, at the first open of the emailed link), `report_name_clean`, `report_cache_fresh`.
- Door functions, service role only (the `sales-report` edge function is the only way in for people with no account):
  `report_public_open(net)` (prunes report marks over two days old; teaser figures from the cache and a signed form stamp; no consent
  words), `report_public_signup(p, net, spam, wide)` (bot and rate guards: 5 a network in 10 minutes, 10 a day, 20 a day from one IPv6
  /48 when the door gives `wide`, 3 emails an address a day, 100 a day across the site with `tell_tim` and Tim's email the first time in a day; then the row with the form's tick as `wants_update`; a
  repeat only resends and never writes anything over; answers the token for the door's email), `report_public_mailed(id, kind, error)`,
  `report_public_report(token, net)` (first open joins the person and lead, later opens never; never changes consent; answers every home
  in the window from the cache, `consent_ask`, and `more` with address, timing, call, consent, wants and `off` when the lead is gone),
  `report_public_photos`, `report_public_more(token, net, p)` (address, timing, the market update yes (`consent`), "Ask Tim to call me":
  on an open lead that is not a file its step due now, named for the lead's `contact_id` (Tim's task on the lead, not data about the
  sign-up's person); `call_new` once an ask (078: again once the last is finished), Tim's email whatever the lead's state, with `person.step` (a step made or brought forward) and
  `person.connected` (the lead's `connected_at` is set) so the email says which). The yes, the owner link and the goal's want go only
  to the sign-up's own person, never to the lead's person to connect with first: `report_signups.contact_id` while that record is not
  archived; when it is archived (Tim's "Same person" join archives the record it joins away), the record the join kept, found by
  following `crm_contacts.custom->>'joined_to'` (written by lead_person_join on the archived record; at most 5 joins) to a record not
  archived that is in the lead's `lead_people` and whose `crm_contact_methods` hold the proven email (kind email, `value_norm` = the
  sign-up's email); `report_signups.contact_id` is repointed to it. Never another person on the lead who merely holds the email (a
  shared household email). With no pointer (archived by hand), no such record, or the person no longer in the lead's `lead_people`, no
  one is changed and a line goes in `leads.notes` ("their record was joined or removed" / "they are no longer one of the people on this
  lead"). The yes also changes no one (a line in `leads.notes`) when the person's `status` is not 'active' (the line then ends "Check
  who is using this email." instead of "Check with them."), when the email is no longer among their own `crm_contact_methods` (same
  ending), when any record's email method with that `value_norm` has `opted_out_at` or `bounced_at`, or when `marketing_consent` is
  opted_out. Locks (seventh review): report_public_more locks the sign-up (`for update`; it may wait there), then takes, in one
  `begin ... exception when lock_not_available` block and each `nowait`, the lead, its `lead_people` rows, their `person_links` rows
  (source 'lead' and 'lead_person'), the lead's open `crm_tasks` row and its `crm_profiles` row (all `for no key update`), the
  sign-up's own person and each record the joined_to pointer leads to (`for no key update`), the lead's `contact_id` person and its
  `property_id` place (`for key share`: a new step points at them), and, when an address is given, `pg_try_advisory_xact_lock` on
  lead_property_for's 'lw1-address:' key. If any is held by another transaction, the block's subtransaction rolls back, which lets go of
  everything it took; it pauses (0.05, 0.1, 0.2, then 0.4 s, each times 0.8 to 1.2) and tries again, 8 tries in all (at most about 2.4
  s of pauses); still busy, it answers `{ok: false, reason: 'busy'}` with none of the answers kept (the rate-limit mark is kept). After
  the block it locks again only rows it already holds (its `crm_profiles` and `crm_tasks` selects are `for no key update` on held rows)
  and otherwise writes only rows it holds or new rows (a new row could wait only on another uncommitted row with the same unique key:
  the lead's one open step or one want, which Tim's functions make only after taking the lead; lead_person_join can also move a
  person's own want onto the lead (setting `lead_id` on an existing `crm_profiles` row), but only inside agent_person_link_resolve,
  behind a `person_links` row of the lead that the steps already hold). So it never waits on a row lock while
  holding one of Tim's rows, whatever order Tim's taps take them in: agent_person_link_resolve takes a `person_links` row, then lead_person_join's people, then the lead's other rows and
  the lead; agent_lead_person, agent_lead_people_add (with agent_lead_people_set for connect first), agent_lead_people_set,
  agent_lead_use_record, agent_lead_step, agent_lead_want, agent_lead_save and agent_lead_connect (then lead_connect_person on the person)
  take the lead first. The sixth review's fixed order (`person_links` rows, then the person, then the lead) deadlocked with the lead-first
  taps, and the fifth review's (the person, then the lead) with "Same person": no fixed order agrees with both. report_public_report runs
  report_signup_join in the same kind of block (8 tries, 'busy' with nothing made); the join, after its sign-up lock and person_find's
  email lock, takes the person (`for no key update`), their email's `crm_contact_methods` row (`for update`) and their open sales
  report lead (`for no key update`) `nowait` before lead_method or anything else changes them (it used to hold the email's lock and
  row while it waited to change that lead, and deadlocked with Tim adding someone with the same email to it). Eighth review: person_find
  chose the person from an unlocked read, so once the person and the email's row are held, a person found by email (not one just made)
  must still be not archived and hold the email, and person_find is asked again (only reads: its email lock is already held); any
  other answer raises `lock_not_available`, so the block tries again and person_find chooses afresh (a person it made in that try is
  undone with it). The open sales report lead's id is read first without a lock, then that row is taken by id (`for no key update
  nowait`) with its conditions checked again (open, `became_file_at` null, `came_from` a sales report one, this person's), then checked
  to be still the newest such lead; a lead that drops out raises `lock_not_available`, so it is never followed by a second lead made in
  the same try. A lead can have more than
  one "Same person?" doubt: Tim himself puts one on a `lead_person` row when agent_lead_people_add, or agent_lead_person as another
  owner, adds someone who may be on record; the pattern needs no special case for that. The proof
  is tests/sales-report-race.js (two real sessions, below); the text checks in the rollback and fn tests only show the statements are
  written this way. The address reshapes the lead only
  while it is open, buyer-style with no property and `connected_at` is null; `place` is filled only when empty. The timing is always in
  the lead's `said`; the goal's `crm_profiles` want (seller, `timeframe`, which `qa_from_profile` turns into a timing answer for its
  `contact_id`) is made only for the sign-up's own person while they are in `lead_people` and the lead is a seller lead, open,
  `became_file_at` null and `connected_at` null, and an existing want on the goal is changed only when its `contact_id` is theirs.
  Eighth review: Tim's own timeframe is never written over. The report marks the timeframe it writes in the want's `criteria`
  (`timeframe_by` 'sales_report' and `timeframe`, the words it wrote); agent_lead_want sets a seller want's `criteria` to '{}'
  whenever Tim saves it (agent_contact_save does the same on a person's own want, which has no `lead_id`; lead_person_join moves wants
  to another person or onto the lead without touching `timeframe` or `criteria`), and nothing else writes `timeframe` or `criteria`
  (no page or edge function writes `crm_profiles` directly). The report changes `timeframe` only when it is empty or still equals
  `criteria->>'timeframe'` with `timeframe_by` 'sales_report'. `lead_want_json` and `agent_person_get` read only `criteria->>'note'`
  there, so the mark is never shown.
- `agent_report_signups(lead)` (is_agent, authenticated): the sign-up facts for the lead screen's "From the sales report" fold.
- `agent_leads` (063's text, live body md5 6046775ead8a5e16e2a75bec6a96b3c7) replaced: each lead also carries `came_from`. Same grants.
- Records per sign-up: ONE person, joined to someone on record ONLY by the proven email (person_find: the same email with a name that
  fits; the same email with another name is a separate person with a "Same person?" doubt); anyone else is a new relationship lead with
  the ordinary "Same person?" flag (lead_possible_same) when the name or mobile is shared, and nothing is written to that other record
  until Tim's own "Same person" joins them. The typed mobile is added to a NEW person only; a person found by the proven email gets
  "Gave the mobile ... on the form." in the lead's `said` instead (unless their record has that number). ONE lead (buyer, no place, came_from "Dunedin sales report, printed QR code | online (tag)",
  created_by 'sales report'; an open sales report lead of the same person is reused), stays a lead until Tim's "I've connected";
  nothing to LockedOn or ActivePipe. An address makes it a seller lead at a NEW profile-only place; an address already on record (a
  lead's place, a property file, Removed) is kept in the lead's words with no owner link. The market update yes (the button on their
  report, through "more" with their token) sets crm_contacts.marketing_consent opted_in with consent_source 'Dunedin sales report' and
  its time on the sign-up's own person (not the lead's connect-first person): never over opted_out, never onto a status other than
  active, never onto an email unsubscribed or bounced on any record, or no longer on their record (a line in leads.notes instead); the
  form's tick and opening the report never change consent.
Tests: tests/sales-report-rollback.js/.sql (local stand-in chain to 063 plus tests/sales-report-standin.sql, in which every function
and trigger the block reaches matches live (it differs in a few functions the block never reaches, the storage triggers and the agents
table), and which since the fifth review carries live's triggers on every table the block writes:
market_sales_keep, market_sales_for_sale, market_sales_touch, sale_corrections_for_sale, sale_corrections_touch, suburb_groups_touch,
guard_header_clip, with their functions and the for_sale_homes and sale_removals tables they read; also meant for the practice run on
live, as tests/sales-report-practice.sql: it stops at once unless guard_signed_agreement's md5 is 760e3d102c39745128881f89f0bf8534,
and never deletes a sale), tests/sales-report-race.js (run by hand on the local stand-in, two real sessions on the same lead at the
same moment, each way round: since the seventh review, report_public_more against agent_person_link_resolve, agent_lead_person "main",
agent_lead_people_add with connect first, agent_lead_people_set "remove", agent_lead_use_record and agent_lead_connect, and
report_public_report's first open against agent_lead_people_add of someone with the same email: no deadlock, both sides' changes kept;
Tim holding the lead 3.5 s: 'busy' with nothing kept, then the same steps land; copies with the earlier lock statements deadlock),
tests/sales-report-fn.test.js (the edge function's door, 'busy' passed on, and a text check of the lock pattern),
tests/sales-report.test.js (the public page), tests/sales-report-leads.test.js (Tim's side; the mock mirrors agent_report_signups and
came_from), tests/portal-app.test.js (the offline helper leaves sales-report/ alone).

## 069_report_follow_up.sql (The sales report follow-up, 19 December 2026; written and tested on the local stand-in chain to 063 plus 068 only, NOT applied)
Additive. No new table. Tim's approval: "1 yes 2 yes 3 yes 4 yes" (18 and 19 December 2026) and "build it" (19 December).
- `report_signups` (068) gains `relab_state` (null waiting, found, none), `relab_finds` jsonb (an array of at most 5 `{address, suburb,
  since}`, at most 2,000 characters), `relab_looked_at`, `relab_pick` smallint (-1 "None of these", or 0 to 4: a find), `relab_ticked_at`;
  check `report_signups_relab_check` keeps them consistent (state and its time together, pick and its time together, a pick only after
  a look and inside the finds, none means no finds, found means at least one). RLS unchanged; no grant changed.
- Helpers (no grants): `report_sub_key(text)` (immutable: lower case, punctuation as spaces, Mount as Mt), `report_suburb_lib()`
  (stable: the distinct `market_sales.suburb` names read once, as jsonb {key: the name through report_suburb}, keyed as written and
  through report_suburb; the first name in order when two share a key), `report_lib_name(text, jsonb)` (immutable: a name through
  report_suburb, in the library's spelling when its key is there), `report_addr_suburb(text, lib jsonb default null)` (stable: the last
  comma part, not the first, with letters and no digits once trailing postcodes and city, region or country words (Dunedin City, Otago,
  South Island, New Zealand, NZ, Aotearoa; Dunedin unless the part is North, South, East, West or Central Dunedin) are off, skipping a part
  that is only Dunedin, Dunedin City, Otago, South Island, New Zealand, NZ or Aotearoa, given through report_lib_name; else the longest run
  of up to 6 words at the end of the address, with or without those and a postcode at its end, that is a library key; "Saint" never
  "St"; lib null: the library read here, at most once), `report_addr_key(text)` (immutable: lower case, punctuation and spaces gone,
  street types in one form, Flat/Unit dropped, a trailing city, region, country or postcode off; two number groups keep a "/" between
  them, so 1/2 and 12, or Flat 21, 2 and 2/12, stay different), `report_lives_in(report_signups, lib jsonb default null)` ({source typed
  | relab | none | tick | wait | off, address, suburb, other}: the typed address wins; `other` is the ticked Relab home when its
  report_addr_key, with or without Relab's suburb, differs from the typed address's; Relab's suburb through report_lib_name). The agent
  functions that look at many sign-ups pass `(select report_suburb_lib())`, so the library is read once per call; agent_report_moves
  works out Lives in once per sign-up (a materialized CTE) before spreading it over the suburbs looked at.
- Tim's functions (is_agent, authenticated, closed to PUBLIC and anon): `agent_report_waiting()` (sign-ups never opened, name as typed,
  when, via and tag, `goes_at`; never email or mobile), `agent_report_relab_waiting()` (opened, lead open and not a file, `relab_state`
  null; at most 20, oldest open first), `agent_report_relab_fill(signup, finds)` (once only: a filled sign-up answers `already` and is
  never written over; refuses more than 5, any key but address, suburb and since, a bad year, markup, an unopened sign-up),
  `agent_report_relab_tick(signup, choice)` (once only; when no address was typed, 068's report_public_more address path exactly:
  lead_property_for, only a NEW profile-only place, only while the lead is open, buyer-style with no property, not connected and the
  sign-up's own person (068's joined_to rule) is on it: lead kind seller with that place, `person_links` property and owner role,
  `lead_people.part` owner, `crm_property_links` owner source 'lead', the open step's property; otherwise a dated line in `leads.notes`.
  Locks: 068's rule, every row it changes taken nowait in one block, 8 tries with jittered pauses, then `{ok: false, reason: 'busy'}`
  with nothing kept; proof tests/report-follow-up-race.js), `agent_report_follow()` (Lives in and suburbs looked at per sales report
  lead), `agent_report_moves()` (opened sign-ups of the last 90 days: lives-in suburb or 'Unknown' to each looked-at slug, counted, with
  who; at most 30). `agent_report_signups` (068, live md5 94483e0104e0e1289bf325abc20fb128) replaced: the same fields plus the five
  relab fields and `lives`.
- The follow-up trail, as the lead's one open `crm_tasks` step (source 'report_trail:1', ':7', ':30'): trigger `report_trail_start`
  (after update of `lead_id` on report_signups, null to set: only 068's report_signup_join does that, inside its nowait block) makes
  "Call <first name>" due in a day on an open, unconnected, not-file sales report lead with no open step, no trail before and no other
  sign-up on it (the lead's place taken `for key share nowait`, left null if held); constraint
  trigger `report_trail_next` (after update of `done_at` on crm_tasks, deferrable initially deferred, so it runs when Tim's tap ends)
  makes "Week check: call <first name>" due at the sign-up plus 7 days, then "Month check: call <first name>" at plus 30 days (never
  before now; the lead, person and place taken `for key share nowait` first: a person or place held elsewhere is left null on the new
  step, a lead held elsewhere means no next step), only while the lead is open, not a file, not connected and has no open step;
  constraint trigger `report_trail_stop` (after update of status, connected_at, became_file_at on leads, deferrable initially deferred)
  re-reads the lead at the end of the transaction and, if it is closed, a file or connected, ticks its open trail step done, taken
  `for no key update nowait` (8 tries, jittered 0.05 to 0.4 s pauses, then left); constraint trigger `report_trail_tidy` (after update on
  crm_tasks of an open trail step, deferrable initially deferred) ticks that step done at the end of the transaction that changed it if
  its lead is by then closed, a file or connected; `report_trail_sweep()` (run by report_trail_next and report_trail_stop) ticks done
  every open trail step on a lead closed, a file or connected, `for no key update of t skip locked` (never waits), the net for the two
  narrow cases where the stop and the tidy can both miss (a holder past the stop's tries that rolls back; a tidy that read the lead just
  before the stop's commit); trigger `report_trail_mine` (before update of `title` on crm_tasks, when the old source is 'report_trail:%',
  the source unchanged and the title changed) sets the source to 'lead' (what agent_lead_step gives a new step of Tim's) unless the new
  title is the old one up to spaces and capitals: a reworded trail step is Tim's own (never stopped, swept or followed). None of the trail
  triggers waits for a lock (the live lead_person_join takes the contacts and then every step naming the duplicate without the leads). A
  trail step is moved with agent_lead_step as any step (only the day moved: still the trail's); 068's "Ask Tim to call me" brings it
  forward. No email is ever sent by any of this.
- Applying 069 changes no other stored row; it inserts, once, the first trail step ("Call <first name>" of the first sign-up opened on
  it, due in a day, source 'report_trail:1', the lead's person and place) on each lead that has a sign-up and is open, not a file, not
  connected, a sales report lead, with no open step and no trail step ever. Existing opened sign-ups are waiting for Relab.
Tests: tests/report-follow-up-rollback.js/.sql (the block; the practice run on live reads tests/report-follow-up-practice.sql, built
from it; it stops unless guard_signed_agreement's md5 is 760e3d102c39745128881f89f0bf8534 and 068 is there),
tests/report-follow-up-race.js (local only: the tick against "Same person", a new person to connect with first, adding someone to
connect with first, taking a partner off, "I've connected", ticking the step off and a visitor's steps, both ways round; busy; a control
with plain waiting locks deadlocks; the trail across real transactions; the "Same person" join against "I've connected" and against
ticking the trail step on another lead whose step names the duplicate, both ways round, with controls showing the earlier stop and
next-step triggers deadlock; the sweep skipping a held step without waiting), tests/sales-report-follow-up.test.js (Tim's screens; the
Next step editor on a trail step: day only, new words then "I've connected", new words then ticked; odd suburbs and flats; the mock
mirrors the functions and the triggers).

## 070_appraisal_visits.sql (Every visit to a sent appraisal, 19 December 2026; written and tested on the local stand-in chain to 037 only, NOT applied)
Additive. No new table, column, policy or grant; no stored row changes. Tim: "every time they open a report, I get notified, or at least
it is logged and viewable under the leads or contact log" (19 December 2026, 8:46pm); "yes, as recommended" (8:52pm); "build it" (9:01pm).
- `vendor_appraisal_read(p_id, p_version default null)` replaced from its live body (md5 of prosrc 54f0109dab1f16678c7e637005cb3a22,
  the same as 037's) with only the lines marked 070 changed: when the signed-in person may read the copy, it takes
  `pg_advisory_xact_lock(hashtextextended('appraisal_visit:' || chain_id || ':' || lower(email), 0))`, then inserts an 'opened' row only
  if that person has no 'opened' row on the same chain (any version) with `at > now() - interval '1 hour'`; detail {version, visit},
  visit = that person's earlier 'opened' rows on the chain + 1. Returns event_id for a new visit, null otherwise (as before), so notify
  (ap_event) emails Tim once per visit. Security definer, search_path, owner and grants unchanged (create or replace).
- Index `appraisal_events_opened_once` (unique (snapshot_id, actor) where kind = 'opened') dropped (an index only; no row removed;
  nothing else used it); index `appraisal_events_opened_visit` (chain_id, actor, at) where kind = 'opened' added.
- `appraisal_event_mine` unchanged: it already lets a vendor ask about any of their own visit rows. Existing 'opened' rows keep
  detail {version}; a missing visit reads as a first visit in the portal and the email.
- The portal (no database change): Home's Needs you groups unseen 'opened' rows into one line per person and appraisal ("... opened the
  appraisal again", the visits since Tim last looked); Done marks the whole group seen with `agent_appraisal_events_seen`. The appraisal's
  "Sent to the vendor" card counts each recipient's visits. The lead and person pages read `appraisal_events` directly (Tim's select
  policy) by the lead's property and by the person's lower-cased email addresses, and show each visit among the touches, as theirs:
  nothing is written to crm_communications, and no lead or person field changes.
- The notify function's email for a visit after the first: "<who> came back to their appraisal: <address>" (mail-core.js
  appraisalEventNotice, visit from the row's detail); the function must be redeployed for this wording.
Tests: tests/appraisal-visits-rollback.js/.sql (the block, one summary line; the practice run on live reads
tests/appraisal-visits-practice.sql, built from it; it stops unless guard_signed_agreement's md5 is 760e3d102c39745128881f89f0bf8534 and
the unique index is still there), tests/appraisal-visits-standin.sql (live-shaped rows on the 037 stand-in), tests/appraisal-visits-race.js
(local only: two reads at the same moment make one visit, for the same copy, two versions and an email in capitals; eight together make
one; two people make two without waiting; a control without the lock makes two), tests/appraisal-visits.test.js (the screens and the
mock), tests/appraisal-notify-fn.test.js (the wording).

## 072_contact_profiles.sql (Contact profiles: every contact fully editable, every change kept with Undo, 21 December 2026; written and tested on the local stand-in chain to 071 only, NOT applied)
Additive. Plan: onboarding/CONTACT-PROFILES-PLAN.md (its "As built" section lists the choices made where the plan was silent).
- `crm_contacts`: new nullable `how_met` (checked list of nine), `met_on` date, `how_met_note` (200 at most).
- New `crm_contact_changes` (id, contact_id, at, by, what, target, label, before, after, copies, undo_of): one row per change Tim
  makes to a person. RLS on, agent select only, no writes for anon or authenticated, rows never change (no_change() trigger).
- Replaced from their live text (md5s in the file header), lines marked 072: `agent_contact_save` (names, temperature, how_met,
  consent; every change logged; name copies onto linked current property_people rows whose link has no open doubt; the link is held as
  matched_by 'tim' only while the copy is written, then its own match and doubt are put back),
  `agent_contact_method` (edit with the sign-in confirm and copies, and main and opt_out in the same call; main, opt_out; remove for any
  source except a sign-in email or an agreement in progress, a main one handing main to the oldest left; a person with qa_answers
  rows asks the same confirm for an email not marked found), `agent_contact_owns` (logged), `lead_person_json` and `agent_person_get`
  (full profile, is_primary, signin, answers and places per method, on_files, typed_name, changes, changes_total; can_undo is false
  where the Undo would be refused for an email now on someone else's record, a legal name a linked row would fill again, or someone
  taken off people around them who is archived now).
- Emptying a legal name is refused while a row linked to them would fill it again on its next save (contact_legal_on_file): a current
  property file row (a doubted one too) not from an appraisal, their lawyer details, or any agreement_people row linked to them through
  person_links (signed or not, whatever the agreement's status: person_link_ap and agreement_person_after run on those too),
  each with a name of one person (an empty legal name never counts); the refusal names the place ("the property file for", "the
  lawyer details on the agreement for" or "the agreement for" an address). An email added or edited (and an
  Undo giving one back) holds person_find's lock for that email ('lw0-person:' || email) with the person's rows, without waiting.
- New, Tim's: `agent_person_around(p_contact, p)` (a new person with the very name of someone in People is asked about unless
  p.new_anyway), `agent_person_change_undo(p_change, p_confirm default false)`, `agent_person_pick(p_q)` (read only: up to 20 people
  in People of every kind by part of any name). Internal helpers (named in tests/contact-profiles-rollback.sql's newfns; live already has
  its own contact_send and contact_mark_emailed, which 072 leaves alone) closed to everyone. Writers take their rows with nowait in one block (8 tries, about 2.4 s, then "Busy, try again").
- Never written: agreement_people, offer signers, lawyer links, report_signups. A prelisting's contact_email changes only with Tim's
  confirmed change of a sign-in email. No guard on signed records is touched.
Tests: tests/contact-profiles-rollback.js/.sql (the whole migration in one block, ending in a raise; the live practice run reads
tests/contact-profiles-practice.sql, built from it), tests/contact-profiles-standin.sql (live appraisal_snapshots and its guard, which the
chain lacks), tests/contact-profiles-race.js (two sessions against the property file page and the lead page; controls deadlock),
tests/contact-profiles.test.js (the screens and the mock).

## 073_property_timeline.sql (One timeline per property, job 2(a), 22 December 2026; live 23 December 2026. 075 below changes parts of it)
Tim's rules are in onboarding/TIMELINE-PLAN.md. Additive only: six new tables, their functions, two triggers, a seed of Tim's starting
templates and a backfill. No existing table, function, trigger, policy, signature or fingerprint changes; `properties.stage`, its
triggers and `agent_set_stage` are untouched.
- `property_timelines`: one per property per owner round (`cycle`, unique with property_id; one open at a time). `stage` 1 to 9
  (Capture, Warm, Appraise, List, Campaign, Negotiate, Conditions, Settle, Re-circle), `stage_at`, `target_kind` none/sold/settled,
  `target_date`, `open_ended` (no date yet), `template_key`, `segments` text[] (the template segments on it, and 'signed_schedule'),
  `snoozed` (the sign Not yet put aside), `closed_at` (an earlier round, kept read only by the guard trigger timeline_guard_closed:
  its rows can't be added, changed or deleted while it is there; a property's delete still cascades through it). A new round
  starts from this round's signs only: the legal stage (sold, settled, under offer, withdrawn) counts only when its stage_at is after
  cycle_at, and offers, agreements, questions, first visits, appraisals and connected leads only when made at or after it.
- `timeline_stages` (timeline_id, stage) nine rows each: starts_on, ends_on, start_confirmed, end_confirmed (unconfirmed = an
  estimate), note (Tim's only), hidden (stages 3 to 8). Check: Negotiate (6) never has a date; end not before start.
- `timeline_methods`: the sale-method runs in order (deadline, auction, tender, timed, priced, negotiation); finish_at and finish_basis
  (specified/proposed/agreed) only for the four ultimatum methods; ended_on/ended_how (no_sale/changed); pause_until; one open run.
- `timeline_steps`: stage, title, on_date (never on stage 6), at_time, done_at/by, hidden, segment (null = Tim's own), tpl_day and
  tpl_from (start/end) for dating template steps, edited (a changed template step stays when its segment comes off), position.
  When a stage's start or end really changes, the untouched template steps counted from it take their day from the bar again (none when
  the bar has none: timeline_date_steps, told which changed); a save that changes no date, an ordinary move out of a stage and a jump over
  one that had started leave them where they were. Undo sends the template steps' days back with the dates (agent_timeline_dates, a
  stage's `steps` [{id, on_date}]); a Campaign step a template puts in from Negotiate on (after_campaign, until the home goes back to Campaign or
  earlier) takes only a day after today, and the seller reads no time on a step with no date; a shift moves only Tim's own and changed steps (timeline_shift_steps). Clearing Campaign's end clears a
  proposed finish date (timeline_follow_finish); a specified or agreed one stays, and a run carrying one is kept (no longer tied to
  its segment) when the segment comes off, all steps are cleared or the template is swapped. Giving an undated Campaign an end gives
  a template's deadline, auction, tender or timed-sale run its proposed finish from the template, except that from Negotiate on (Campaign's
  end is then only the day it stopped) none is worked out for today; the running method takes
  Campaign's start when it had none or sat on the old one. A run ends ("next") on its finish day or today, never before it
  started; one not yet started can't be ended. The seller's read blanks step dates on a grey ghost. A forward move follows
  Campaign's changed dates the same way; moving into Campaign starts a run planned later (not a paused one) today and works a
  proposed finish already gone by out again from its template, or clears it. A forward jump ends today a skipped stage that had
  started and clears the dates of one that never did. A whole template's own method (a section's priced sale) carries the template's
  key as its segment, so a swap or Clear all steps takes it off unless its finish date was specified or agreed. Starting from the
  signed schedule takes a segment with no steps (and no open run) left off the list.
- `timeline_templates` (key): kind segment/whole, name, blurb, stages, parts (a whole home's segments), lengths {stage: days},
  steps [{stage, title, day, from, time, hidden}], method, position, archived_at. Seeded: nurture, sale_deadline (from PHASE_TEMPLATE),
  auction, conditions, settlement (the 21 Dec checklist), residential, larger, section. Seller-visible steps speak to the seller; Tim's
  own checklist items are seeded hidden.
- `timeline_comments`: the seller's comments (stage 3 to 8 or none, from_email, name, words, message_id of the contact_messages row
  made through contact_send, at, seen_at/by).
- RLS on all six: Tim (is_agent) reads; nobody writes directly (anon has nothing; authenticated select only). Every write is a
  security-definer function closed to PUBLIC and anon.
- Triggers: `timeline_on_property` (after insert, or update of cycle_at or profile_only: a file gets a timeline; new owners close the
  old one and start a fresh one), `timeline_on_lead` (a seller lead naming a place). A start writes no property_events row (058's
  removal rule is unchanged); every stage move writes one, kind 'timeline_stage', detail {timeline, cycle, from, to, direction,
  reason, sign}.
- Tim's functions: agent_timeline_get, agent_timelines_brief, agent_timeline_move, _snooze, _stage_set, _dates, _step, _method,
  _segment, _whole, _clear_steps, _from_schedule (copies a countersigned agreement's config.schedule in; the agreement is never
  written), _comments_seen (also marks the contact message done), _template_save, _template_archive. The seller's:
  vendor_timeline_read (timeline_party: is_property_party and this round's sellers only, so past owners who are still party to
  their own agreement never see it; stages 3 to 8 only, no notes, nothing hidden, no date on 6, Conditions and Settle dateless
  until there is an offer_agreements row in the round and the home is at Conditions or later (offer_accepted in what it returns means
  both), so an offer that fell over shows none of its dates once Tim moves the home back; with open_ended on, a later stage whose
  unconfirmed date has gone by reads dateless, its stored dates kept, except that at Conditions with an accepted offer Settle keeps an
  end today or still to come and its steps, without the days gone by of steps not done), vendor_timelines_mine, vendor_timeline_comment (10 a day; also calls contact_send, so
  Tim is emailed by the existing notify 'contact' path with no function change). Values of the wrong kind (a stage of 5.5, a hide
  or tick that isn't true or false) are refused in plain words (timeline_int, timeline_bool); a schedule that isn't a list is read
  safely (timeline_len).
Tests: tests/timeline-rollback.js/.sql (the whole migration in one block ending in a raise; the live practice run reads
tests/timeline-practice.sql, built from it), tests/timeline-standin.sql (live property_events, contact_messages and contact_send for the
stand-in), tests/timeline-core.test.js, tests/timeline.test.js and tests/timeline-seller.test.js (the screens and the mock).

## 074_appraisal_validity.sql (An appraisal is valid for six weeks unless Tim picks another date when he sends it, 22 December 2026; written and tested on the local stand-in chain to 070 only, NOT applied)
Additive: functions only, no table or column. Plan: onboarding/VALIDITY-PLAN.md. 073 is another job's.
- The sealed content gains `valid_until` ('YYYY-MM-DD'): the last New Zealand calendar day the copy is valid. The seal text functions are
  unchanged, so the date is under the fingerprint like the rest of the content. A copy without it (sent before 074) keeps the three
  months, and nothing about it or its fingerprint changes.
- New internal `appraisal_ends_at(p_sealed_at, p_content)` (callable by nobody): the moment a copy goes out of date, midnight in New
  Zealand as the day after `valid_until` starts, or `appraisal_expires_at(p_sealed_at)` without one. The only place the rule is written.
- `agent_appraisal_send` (from 037, same signature): `p_extras.validUntil` is the date Tim saw. Absent: today in New Zealand plus 42 days.
  Refused, with nothing sent: not a real date ('Choose the date this appraisal is valid until'), today or earlier ('The valid until date
  has to be after today. Choose a later date'), over 12 months away ('The valid until date can be at most 12 months away. Choose an
  earlier date'). It writes `content.valid_until` itself after `appraisal_snapshot_build`, which is unchanged and drops any other
  valid until it is handed.
- `vendor_appraisal_read` (from 070; `expires_at`, its own and the newest version's), `vendor_appraisal_ask_update` (from 037) and
  `agent_appraisal_seal_check` (from 037; `expires_at`) call `appraisal_ends_at` in place of `appraisal_expires_at`.
- The portal's matching rule is `apEndsAt` in app.js. Needs you reads `content->>valid_until` and starts two weeks before the end, never
  before half the time from sealing has gone.
- The notify function's `update_asked` email now reads "The one they have is out of date, ..." (mail-core.js): it needs a redeploy.
Tests: tests/appraisal-validity-rollback.js/.sql (the whole migration in one block, ending in a raise; the live practice run reads
tests/appraisal-validity-practice.sql, built from it), tests/appraisal-validity.test.js (the screens and the mock),
tests/appraisal-expiry-dates.test.js (both rules on the page).

## 075_timeline_preparation.sql (The timeline, second pass, the database half, 23 December 2026; written and tested on the local stand-in only, NOT applied)
Plan: onboarding/TIMELINE-2-PLAN.md. Needs 073. Additive: three columns, one small trigger, five functions for Tim, five internal ones;
seven of 073's functions replaced with the same arguments and grants. `agent_set_stage`, agreements, offers, signatures, policies and
`properties.stage` are untouched.
- Stage 4 is Preparation (the pre-marketing period; its number and the page's key `list` stay). `timeline_signs`: a drafted agreement and
  Questions before we meet point to 3; a countersigned agreement to 4; `properties.stage = 'live'` reached in this round to 5 (sign
  `live:<epoch>`, "On the market since D Mon"); under offer 7, sold 8, settled 9 as before. An offer, Under offer or Sold from before
  `offer_fell_at` points nowhere. `timeline_suggestion`: of several signs for the furthest stage, the newest speaks.
- `property_timelines.offer_fell_at`: when an accepted offer last fell over. An `offer_agreements` row accepted at or before it no longer
  counts as accepted for the timeline (timeline_json's `accepted`, the seller's view). The offer's own record is never touched.
- `property_timelines.removed_batch`: the last batch of steps taken off: {at, by, why 'removed' or 'offer_fell', steps [whole rows],
  segments [keys that came off with them]}, with `fell` beside it after "Offer fell over": {at, by, from, to, file, before (the
  whole timeline as it was: timeline_state), batch (the batch kept before it), after (the fingerprint of the timeline it left)}. With
  no steps chosen, an earlier batch stays as it was. timeline_json leaves it out and gives `removed` {at, why, steps: how many} or null, and
  `fell` {at, from, to, file, clean: nothing has changed since} or null. A batch taken off before the offer fell over (or by it) goes back
  with old_offer on its dated Conditions and Settle steps.
- `timeline_steps.old_offer`: its day belongs to an offer that fell over: Tim sees it, the seller never does (stages 7 and 8). The trigger
  `timeline_steps_redated` clears it when the step gets another day.
- `timeline_seller_view(timeline)` (internal): the one rule for what a seller may see, 073's vendor_timeline_read body.
  `vendor_timeline_read(p_property)` keeps its checks and answer; `agent_timeline_show(p_property)` gives Tim the same answer (Show the
  campaign), null with no timeline.
- `agent_timeline_steps_remove(p_timeline, p_ids uuid[])` -> {ok, removed}: any steps, all or nothing, ids not on that open timeline
  refused. `agent_timeline_steps_restore(p_timeline)` -> {ok, restored}: the last batch, every step as it was, once. Neither writes an event.
- `agent_timeline_offer_fell(p_timeline, p_to 5|6, p_remove uuid[], p_words, p_file_live)` -> {ok, stage, removed, kept, file {from, to} or
  null}: at Conditions or Settle only. In one go: the move back through agent_timeline_move, reason "Offer fell over" or "Offer fell
  over: <words>"; those Conditions and Settle steps off, as a batch; both stages' dates cleared, with the days of the steps he keeps there (a
  ticked one keeps its day for him, old_offer); the segments that hold only Conditions and Settle steps off the list; with p_file_live
  and the file Under offer, `agent_set_stage(..., 'live', 'Offer fell over', true)`. Any refusal, that one included, leaves everything as it was.
- `agent_timeline_offer_fell_undo(p_timeline)` -> {ok, stage, file}: "It didn't fall over: put it all back". Stage, stage_at, dates, steps, segments,
  methods, "Not yet", offer_fell_at and the earlier batch exactly as they were, and one timeline_stage event. Refused once anything on the
  timeline has changed or a new offer has been accepted (steps_restore still works). Never touches `properties.stage`.
- Templates: `sale_deadline` and `auction` have "Photos and media" and "Your listing words and proofs" at stage 4, counted from its end
  (-5, -2); changed only where the row was still exactly 073's. From Negotiate on, a Preparation step a template puts in takes only a day
  still to come (after_campaign covers stages 4 and 5; back at Campaign each is dated from its own stage). `agent_timeline_from_schedule`:
  entries before the campaign starts go to stage 4, the rest to 5; the untouched stage 4 steps of a template that brought Campaign
  steps make way too.
- Correction in the migration: a home at stage 4 with no countersigned agreement in this round and no timeline_stage event goes back to 3,
  Appraise open again, stage 4 not started; only the dates 073's start wrote come off; no event is written.
Tests: tests/timeline2-rollback.js/.sql (the live practice run reads tests/timeline2-practice.sql, built from it),
tests/timeline-second.test.js (the functions against the mock), tests/timeline2-standin.sql (agent_set_stage, agent_end_agency, appraisal_expires_at and email_log for the stand-in).

## 076_settings_where.sql (Five settings updates that now say which row, 23 December 2026; applied to live 23 December 2026)
Functions only, no table, column or stored row. 075 is another job's. Supabase loads the safeupdate extension for every call through the
site's API: an UPDATE or DELETE with no WHERE is refused there ("UPDATE requires a WHERE clause"), inside a security definer function
too, but not in the SQL editor, a migration or a practice run. `report_texts_replies_state` (071, 'clean' and 'starved'),
`agent_offer_settings` (018), `agent_offer_negotiation_setting` and `agent_offer_link_changes_default` (024) update `offer_settings` (one
row, `id` always true) and left it out; each now ends in `where id`. So a clean read of the replies is kept and lifts the texts' hold, and
the three offer settings save. RULE: every UPDATE and DELETE in a function has a WHERE of its own.
Tests: tests/sql-where.test.js (every function's newest body), tests/settings-where-rollback.js/.sql (the live practice run reads
tests/settings-where-practice.sql, built from it).

## 077_texts_suburbs.sql (Sale alert texts: a confirmation first, no price, several suburbs, 23 December 2026; applied to live 23 December 2026, 8:36pm NZDT, version 20261223073118)
- `report_texts.suburbs text[]`: every suburb entry chosen, in order; `suburb` stays and is always the first (check `report_texts_suburbs_check`
  keeps them in step: write both). Both may hold an area's whole name (120). `text_log.lands`: the suburb a text's link opens the report on.
- New, called only by other functions: `report_text_subs_all`, `report_text_hit`, `report_text_names`, `report_text_confirm` (the first text: the
  sign-up confirmed, no sale), `report_text_sales` (address and an invitation, never a price). `report_text_sold` (071) is DROPPED.
- Changed from 071: `report_texts_ask` (card line, consent words), `report_texts_state` and `agent_report_signups` (also `suburbs`),
  `report_public_texts` (`suburbs`, a list, or the older `suburb`), `report_public_text_open` (also `suburb`, to open on), `report_texts_run`
  (one text a day covering every suburb chosen).
- Undo: drop `report_texts_suburbs_check` first, then the six functions (as create or replace) and `report_text_sold` (with its revoke) from
  071; the columns can stay. Before 077 is applied again, set `suburbs = array[suburb]` on every request with a suburb.
- `text_log.sale_ids uuid[]`: the sales a sale text covered (from 129, none that was over 35 days old when it was filed). A number is never texted the same sale twice, from any sign-up
  (one taken out of the library and added again counts as new); 071's shortcut (a
  second sign-up's mark moved on by the first one's text) is gone.
Tests: tests/texts-suburbs-rollback.js/.sql (the live practice run reads tests/texts-suburbs-practice.sql, built from it; `--all-of-071` runs
071's whole rollback test with 077 on top, local only), tests/sales-report.test.js, sales-report-texts-fn.test.js, sales-report-leads.test.js.

## 078_text_signup.sql (The sale texts' own sign-up: a name and a mobile, no email; one home per link, and the full report by email; 23 December 2026; applied to live 24 December 2026, 9:32pm NZDT, version 20261224083158)
- `report_signups.way_in`: `report` (the emailed report, every sign-up before 078), `texts_page` (/sale-texts/), `texts_panel` (the panel on
  the public report). `via` (print, online) is as it was. `report_signups.email` MAY BE EMPTY, only with a mobile and one of the two new ways
  in (check `report_signups_reach_check`): every reader must allow for none. One a mobile among those that have proven no email either
  (`report_signups_mobile_no_email`). To ask "has this sign-up an email?", ask `report_signup_wall`, never `email is null`: one that proved an
  email another sign-up holds has `email` empty.
- `report_public_text_signup` (service role only; the door's `text_signup`): the guards, the sign-up, its 'sold' request (waiting) and the
  first text (077's `report_text_confirm`), in one step. An anonymous form never changes anything on record and its answer is the same for
  every number: the table at the top of the migration says what happens for a new, waiting, on or stopped number. A number still waiting gets
  one more first text once the last is a day old, at most 3 in 30 days (`report_text_first_ok`, asked by the morning's run too). A number
  already on gets at most one text in 7 days with its own link (`report_text_already`, purpose `report_again`; `text_log_result` leaves the
  request alone for it).
- `report_call_open` (078): `report_signups.call_asked_at` is the LAST ask to be called, and counts while the lead's step made no later than it
  is open (on an open lead that is not a file), or for 14 days with no such step; ticked done, it is finished and they can ask again (a new
  time, step and email; `call_mailed_at` and `call_mail_error` are about that last ask). `more.call` on every page is this, not the time.
- The first open (`report_signup_join`) with no email always makes a NEW person with the checked mobile and asks "Same person?"
  (`lead_possible_same`). The lead's `came_from` is `Dunedin sales report, sale texts page` or `..., sale texts panel` (then `, printed QR
  code`, then the tag in brackets): it must keep starting `Dunedin sales report`, which agent_leads, the trail and the portal look for.
  After a "Same person", the record kept is found by the proven email, or the proven mobile when there is none (`report_signup_reach`).
- The day's limit: `report_texts_limit()` = 200 in 24 hours, the only place it is written. `report_text_cap(window)` asks it; the morning's
  run asks over 23 and a half hours, so yesterday's run never counts against today's. `report_texts_tell` (service role only; the door asks
  after it sends) tells Tim once a day at 160 (mark `report_text_warn`) and once at 200 (`report_text_cap`, shared with the first refusal).
- A text the texting company refused (`text_log.status` failed): `report_texts_refused` (service role only) tells Tim once a day at most
  (mark `report_text_refused`, read over 23 and a half hours, as the morning's run goes at the same minute; the count only). `agent_report_waiting`
  gives `first_text`: null, `owed`, `refused`, `gave_up` (3 refusals) or `stopped` (the number has stopped since, so none goes).
  A send lost midway is `unknown`, may have gone, and is never sent again by itself.
- `report_text_link` (071's) gives https://portal.dunnerstunner.co.nz/sales-report/?s= from 078. Links sent to packages work as before.
- `report_text_page_stopped(number)`: a stop on a page holds the number for everyone only when that request had checked it. A STOP reply
  (`text_stopped`) always does. A waiting sign-up with an email is used again only when the name is the same; else they get their own.
- Over the limit a sign-up is kept and `report_texts_run` sends its first text before that day's sale texts (`purpose: report_first` in its
  answer). `report_text_first` starts its clocks (`asked_at` 7 days, `last_sent_at` 30 days) when the text is queued.
- 068's, 071's and 077's checks are shared, moved out word for word: `report_signup_guard`, `report_names_check`, `report_tag_clean`,
  `report_text_pick`. The site's 100 sign-ups a day (068) counts both ways in together.
- THE WALL (second part): a sign-up with no email of theirs (`report_signup_wall`: `email` and `email_proven_at` both empty) never gets the
  report. `report_public_report` answers it with `limited` and no sales, `report_public_photos` gives only the first home of a sale text
  sent to it in the last 30 days, `report_public_more` keeps
  their own answers and says nothing of any sale, and a call is asked for on the mobile their text proved. Every new door
  action that takes a report link must ask `report_signup_wall`.
- What a text's link opens (`report_texts_page`, in `report_public_text_open`'s answer, for every reader): the first home it names in full,
  the others by address only, or "Your texts are on" when the text named no home or the home is gone. `text_log.sale_ids` keeps the text's
  own order, so the first is the home.
- "Email me the report": `email_ask`, `email_token_hash` (only the hash is kept), `email_asked_at`. `report_public_text_email` (service role
  only; the door's `text_email`) gives the emailed link's own code (`report_email_token`), never the phone's. The last email asked for wins,
  for 30 days. Its first open (`report_email_proven`, called by `report_public_report`) sets `email_proven_at` and, when no other sign-up
  holds that email, `email`. When another does, it stays theirs and this one is only marked proven. The lead's person gets the email added
  (`lead_method`) while they are still on the lead; a second person with the same email asks "Same person?", and nothing joins by itself.
  `report_signup_email` is the one way to read "the email they have shown is theirs". With the emailed code no mobile is ever shown, and one typed is not looked at (no number change); a stop is honoured and never undone
  with it (`report_public_texts` answers `phone_only`).
- `report_public_report_kept` (service role only; the door's `report`, when the page sends `mine`, the code that browser kept before): the report
  as `report_public_report` gives it, and `mine: true` with the phone's own texts when that code is this same sign-up's own. The page then goes
  on with the phone's code. Any other code: nothing said, nothing changed.
- `agent_report_text_start(signup, stop)` (is_agent): Tim's "Turn texts back on" on the lead, for a stopped 'sold' request whose number was checked. It
  writes a `stop_lifted` note for the number (who and when), sets the request `checked` with `seen_to` now, and sends nothing. A number never
  checked is refused. Other sign-ups stopped with that number stay stopped. `stop` is the `stop_mark` his page was given: compared once every
  lock is held, and refused when it differs or is missing. The note's `created_at` is a microsecond after the stop it lifts, not the time of
  the tap (that is in `body`), so a STOP begun before the tap and kept after it is still the newest. The answer's `going` is false while texts
  are off or held.
- `agent_report_signups` also gives `email_asked_at` while it waits to be opened (never the address), and `texts.stop_mark` while the sold
  request is stopped (`report_text_stop_mark`: a hash of `stopped_at` and the ids of the number's stop notes and STOP replies)
  and `texts.last_stop_at` (`report_text_last_stop`: when the newest of them came). A stop on their report while stopped already renews `stopped_at`.
- LOCK ORDER: the number's advisory lock (`report-text-signup:<number>`), the sign-up row, `report-texts:<sign-up>`, the request rows, the log
  rows, then `report-text-cap` last. The form never waits for a sign-up or request row. The two opened links (`report_public_text_open`,
  `report_email_proven`) take leads, people and links with nowait inside a block, try again up to 8 times, then answer `busy`.
Tests: tests/text-signup-rollback.js/.sql (the live practice run reads tests/text-signup-practice.sql, built from it; `--all-of-071`,
`--all-of-077`, `--since-068` and `--since-069` run the older jobs' own tests with 078 on top, local only), tests/text-signup-race.js,
tests/text-signup.test.js, text-signup-fn.test.js.

## Directory: lawyers and agents (part 1, DIRECTORY-PLAN.md; written and tested on the local stand-in only, NOT yet on the live project)
Migration `*_directory.sql`. Additive: no existing object is touched. `agents` (who may sign in) is a different thing and is not used here.
- `law_firms` (one per folded name) and `lawyers` (firm_id, areas, property_section, accredited, phone, email, addresses); `agencies` (one per
  folded agency + office, with `company`; `own` marks McGuire Real Estate Limited) and `licensees` (agency_id, licence_number). Each row: `source`
  (nzls, rea, tim), `first_seen`, `last_seen`, `gone_at`. The columns hold the REGISTER's values. Nothing is ever deleted.
- `directory_corrections`: Tim's values, one open per (kind, record_id, field), with what the register said then. `directory_runs`: one row a refresh.
- RLS on all six: `is_agent()` reads; nobody, the service role included, writes a table directly.
- `agent_directory_refresh(p_batch)`: files one register (`mre.directory/1`, see DIRECTORY-RUN.md). One advisory lock, `public.directory`, for
  refreshes and corrections. Everything is matched before anything is written: lawyers by the same email with a name that fits, at any firm, when one
  record and one row have it; then by name at the firm (email, then phone, telling two apart), then a sole name anywhere, never a record with another
  email while someone else of that name is about, or once that record is off the register; licensees by licence number with a name that fits, then name at the agency, then a sole name with no other licence
  number. In each step the record that already says what the row says is tried first, and the very same rows as the last
  batch for that list go to the records they were filed to (`directory_runs.batch_key`, `batch_ids`), so the same batch again changes nobody, in any order (the rows are
  taken in one fixed order). An agent's row with no office never names one: `directory_at_agency` says whether they stay where they are.
  At most 2,000 rows. A full batch marks gone only people from its own source, so never those Tim added (`tim`); one the register lists becomes the register's.
- `agent_directory(p_list, p_q, p_opts)`: the one reader for pages; `last` is the last whole register filed, else the last run of any kind. `agent_directory_correct` / `agent_directory_uncorrect`.
- Everything else that needs a lawyer or an agent reads `directory_lawyers_read()` or `directory_licensees_read()` (internal, corrections applied, gone
  left out unless asked), never the tables.
Tests: tests/directory-rollback.js/.sql (the live practice block, tests/directory-practice.sql, is made from them: make it again after any change to
either), tests/directory-race.js, tests/directory-parity.js (the mock held to the real functions; both local only), tests/directory.test.js.

## 085_buyer_development.sql (Buyer development, first pass, 24 December 2026; APPLIED as 20261225051012)
Who is likely to buy a home and how they'd use it, entered once and read by the appraisal, the advertisement draft and the agency agreement.
- `buyer_plans` (one row per property): `summary`, `headline`, `ad_line`, `vision`, `agreed_at`/`agreed_by` ("Agreed together", never a
  signature), the campaign lists `shots`, `tips`, `targets`, `spaces` (what Tim added to the home's rooms), `private_note`, `version`, `last_save`.
- `buyer_profiles` (one row per buyer): `kind` mirror (the person the seller had in mind; one per home), ai or tim; `name`, `who`, `why`,
  `uses` ([{space, use}]), `chosen`, `position`, `premium` and `premium_why`, `note` (private), `removed_at`. The mirror holds no copy of the
  seller's words.
- The seller's words: question `wd_in_mind` (group `story`) in `qa_answers`, filed with the latest first visit (and its person) as the story
  answers are, or source `tim` with the person or the property as its ref when there is none. One answer for each person, changed where it is.
- Tim only: `agent_buyers_get(property)`, `agent_buyers_save(property, version, save, plan, buyers)` (a stale version saves nothing and answers
  `{ok: false, stale: true}` with what is on record; the same `save` id twice counts once; `agreed` holds the very line that was agreed, so
  another line clears the tick), `agent_buyers_words(property, person, words, was)` (words another device changed since are not written over). RLS: is_agent() reads; nobody writes the tables directly.
- No `property_events` row for the agreement: `property_remove_block` keeps a file with any recorded history.
- `appraisal_section_clean` (050) replaced word for word but for its `buyers` line: `people` ([{name, who, uses}]), `summary` and `vision` may
  now be sealed. A section without them comes out as before.
- An agreement's Schedule 8 is `agreements.config.mdev` ({buyers: [{name, who, uses}], summary, vision, agreed_at}), a copy made by the
  page when Tim ticks it. No column, function or guard changed: it is part of `config`, so it is in the signing snapshot and locked with it.
Tests: tests/buyer-development-rollback.js/.sql (practice run: tests/buyer-development-practice.sql), tests/buyer-development*.test.js.

## 079_address_questions.sql (The address questions for text sign-ups; 25 December 2026; applied to live 25 December 2026, 8:19am NZDT, version 20261224191925)
From onboarding/ADDRESS-QUESTIONS-PLAN.md. Someone behind 078's wall is asked, before the email, whether they own a home. Additive.
- `report_signups.own_home`: empty until answered, then `in <suburb>` (the one they were asked about, by the Sales library's own name; `in Dunedin`
  when there was none or it isn't one of the library's), `elsewhere` (in Dunedin) or `no`. `own_away`: `yes` or `no`, a home outside Dunedin,
  asked only after `no`. Each has a check. A changed answer replaces the last, and an older `own_away` stays when `own_home` becomes a yes (the lead
  page then shows only the home here).
- `report_public_more` also takes `own` (here, elsewhere, no), `own_in` (the suburb asked about) and `away` (yes, no). The suburb is looked for in
  `report_text_entries` of the report's copy as it stands, and in the suburbs they chose; it is never kept as typed. A new or changed answer adds one line to the
  lead's `said`. Nothing else about the lead changes for either: not its kind, status, step or order. The address keeps 068's path (that does make
  the lead a seller's, as it always has). Locks as in 078, none added.
- What the page is told, `more` in both `report_public_more` and `report_texts_page`: `own` (here, elsewhere, no, null) and `away`, and from
  `report_texts_page` `address` (true or false). Never the suburb or the address.
- `agent_report_signups` also gives `own_home` and `own_away`.
Tests: tests/address-questions-rollback.js/.sql (the live practice run reads tests/address-questions-practice.sql, built from it; `--all-of-071`,
`--all-of-077` and `--all-of-078` run the older jobs' own tests with 079 on top, local only), tests/text-signup-race.js (cases r and s),
tests/text-signup.test.js, text-signup-fn.test.js, sales-report-leads.test.js.

## 110_report_ways_in.sql (The sales report's ways in, 27 December 2026; written and tested on the local stand-in only, NOT applied)
Goes on after 105: it also replaces 105's `agent_person_signups`, so a person's page lists the rows kept beside their sign-up (`repeat_of`).
The brief is `REPORT-WAYS-IN-PLAN.md`; the migration's own header has the model. After 079 (and after 078, whose emailed code it reuses).
- `report_signups` gains `instant_at` (an email was given on the form or on a sale text's pages, and the report opened at once; empty on every row
  from before), `repeat_of` (the sign-up that already had the email typed: this row is one phone's only, never a person or a lead), `phone_says` (the email
  was confirmed on another device: what the phone that typed it has answered itself, which is all it is told, and `tx_suburbs`, its texts' suburbs as it knows them once the link has
  changed them; emptied when it opens the link), `texts_row` (the companion: the repeat row that holds that phone's own number and texts once the link has given a number,
  `report_texts_apart`; its code is never given out; kept for good) and `tell_tim`
  (confirmed on a lead Tim had closed, he is not emailed yet). `report_texts` gains `by_mail` (this number was given through the emailed link).
- A CODE NEVER MOVES BETWEEN ROWS, and a sign-up whose report is open never changes its email: `report_public_text_email` answers a different one `other_email`, whatever is so of either.
  "Use a different email" is `report_public_signup` again, with the phone's old code as `p.old` (the door passes a code's shape only): `report_phone_moved` leaves a line on the old
  lead and "Same person?" on the new one. Nothing in the answer depends on it. "Send it again" counts as a `report_signup` hit for the network's 10 a day. The phone's is `report_token(id)`; the emailed link's is `report_mail_code(s)`, which for a repeat is the known sign-up's. What a code may
  be told goes through `report_seen(token, s)` (answers) and `report_texts_shown(token, s)` (texts): never read the row straight into an answer.
- A known email (`report_signup_known`) is one whose lead is OPEN. A closed lead's email is new again.
- A FORM SIGN-UP MAY NOW HAVE NO EMAIL: `email` is empty and `email_ask` is what was typed until `report_email_proven`. Never read `email_ask` as
  someone's email, match on it or send to it (only the door does, with their own link). `report_signup_wall` still answers "is the report
  open"; `report_signup_email(s)` is the confirmed email or null. `report_signups_reach_check` allows it with `instant_at`;
  `report_signups_mobile_no_email` leaves out rows with `instant_at` (their mobile is typed, not proven).
- A reader of `report_signups` that means "a person" or "a lead" leaves out `repeat_of is not null` (their `lead_id` and `contact_id` are always empty).
- `report_signup_join` for a form row not confirmed yet always makes a NEW person, with no email on their record. `report_email_proven` puts it there, and
  asks "Same person?" when someone else has it. What a repeat's phone gives stays on its own row, with a dated "not confirmed" line in the known lead's notes
  (`report_known_note`: 10 a day, never past the notes' length) and, for a call, a step due now (`report_known_step`), and nothing else, until
  that phone opens the emailed link: `report_repeat_join` then puts it on the sign-up and lead (such a repeat has `email_proven_at`; only texts the sign-up had no room for are left on it).
- TWO NAMES ON ONE EMAIL ARE TWO PEOPLE (`report_other(s)`, by `report_name_key`: capitals, spaces and accents don't count, but where the first name ends does). A repeat under another name is noted on the lead at once,
  keeps everything on its own row for good, confirmed or not, and may hold its own market update yes: never copy it to the lead's person. `report_joined(s)` is a confirmed repeat under the
  same name. `report_greet(token, s)` is the only name to greet with: null once an email has two.
- A STOP IS NEVER LOST: never delete or write over a `report_texts` row that has one. A number given in place of a stopped, checked one leaves a `page_stop` note in `text_log` (with the old yes and its
  time), which `report_text_page_stopped` counts until a later checked request for that number. A stop on the page ends every row in `report_texts_rows(token, s)`: the sign-up, its companion and the
  person's other confirmed phones (a phone that only typed the email, or another name: its own). Which row a card is about is `report_texts_row(token, s, call)`: never assume it is the sign-up's.
- A STOPPED NUMBER TYPED BY SOMEONE ELSE is sent nothing (`report_text_quiet`): `text_log` gets a `note` row with purpose `report_first` or `report_call` in its place (`report_text_unsent`), which counts as a
  text only while the number is stopped. So `text_log` rows of those purposes are not all texts: leave out `status = 'note'`.
- LIMITS BY NETWORK are in one place, `report_net_full(n, nw)`: the forms' 5 in 10 minutes, 10 a day and 20 a day a /48. A text to a number typed on the card or with a call counts in the same
  `report_signup` and `report_wide` hits (`report_net_text`; the door passes `p.wide` for IPv6), but for the first on a sign-up made from that network that day, which is that form's own.
- LOCKS: `report-net:<net>` first (forms, card), then `report-signup:<email>`, then rows. `report_public_text_email` takes the email's before its row.
- `report_public_report` gives `notice: true` when there is an email confirmed on a closed lead to tell Tim of: THE DOOR TAKES IT OFF, asks `report_public_notice(token)` (service role
  only: id, name, lead_name when it was opened under another name, email, lead_id, tim_email) and records the send with `report_public_mailed(id, 'closed', error)`.
- Clean-up (`report_signup_guard`): no row that was ever opened is deleted, and an email given on the form has no 30 day end.
- `report_public_signup` also gives `phone` (this phone's own code); `token` stays the emailed link's, for the email only: THE DOOR MUST NEVER RETURN `token`.
  `report_public_text_email` gives `now: true` when the report opened, and `phone`: this phone's own code (the door returns it as `token`). `report_public_report` gives `mail` (`to`, `failed`) to the phone until it opens the link itself; opened
  elsewhere it is not told.
- Service role only: `report_public_open_from(p_net, p_tag)` (the whole report for a reader of Tim's emails: no sign-up, nothing kept; 240 an hour a
  network, then the form) and `report_public_photos_from(p_net, p_tag, p_ids)` (600 an hour, 24 at a time). `report_tag_reader(t)` is the one list
  of tags: email, newsletter, activepipe, email-..., activepipe-.... `offer_hits.kind` takes `report_reader` and `report_reader_photos`.
- Tim: `agent_report_signups` and `agent_report_follow` give `email_typed` (typed, not confirmed; null once it is, on this sign-up or another of the lead's). Show it as text only.
  `agent_report_signups` also lists repeats, last, that have another name or gave anything: `another: true`, `other_name`, `confirmed` when that phone has opened the link, `same` when it did under the same name; `companion`: no other phone, but a second number from the one that signed up; `email_elsewhere`: the email is confirmed on
  another sign-up of the lead. `agent_report_text_stop` and `_start` work on their ids. In a call's answer, `person.repeat` is what became of its step: step, file, closed or busy;
  `person.phone`: asked on the phone that signed up, its email confirmed elsewhere.
Tests: tests/report-ways-in-rollback.js/.sql (the practice run reads tests/report-ways-in-practice.sql, built from it), report-ways-in-door.js (the real door on the real functions), report-ways-in-race.js,
report-ways-in-older.js (068, 069, 078 and 079's own checks with 110 on top, and the undo note's claims), sales-report-ways-in.test.js, sales-report-fn.test.js,
sales-report-leads.test.js.

## Outreach: letters and flyer drops (Prospecting, PROSPECTING-PLAN.md; written and tested on the local stand-in only, NOT yet on the live project)
Migration `103_outreach.sql`, after `099_leads_cards.sql` and then `101_contact_chips.sql` (and so after 083, 097, 098 and the directory); it stops by itself when one is missing. New tables and
functions, and eight functions that join two records replaced with only lines marked 103 added (JOINS, below). Nothing here emails, texts or leaves the portal.
- `outreach_batches` (`batch_key` unique; kind letter or flyer; `finished_at` worked out by `outreach_settle`) and `outreach_rows` (one per address per
  batch, `addr_key` from `sales_addr_key`). A row makes no property, person, lead or timeline: `lead_id` and `contact_id` are filled only by
  `agent_outreach_next`. `send` (send, check, left_out) and `why` are worked out from `flags`, `send_choice` and `name_choice` by `outreach_send_set`; `names` is the
  title, `names_on_letter` is what is printed. The delivered, came back and later-on dates are worked out from the events (`outreach_fold_row`).
  `aside`: the names on the title a "do not contact" isn't for unless Tim ticks them, each with why (`outreach_aside`: company, a lawyer named with two others, agent).
  `outreach_askers` works out the rest (everyone, when nobody else is named; the lawyer too once `name_choice` is all), given in every answer as `askers`.
  Still to walk is `outreach_to_walk` (a reply ends it, ticked or not). `outreach_not_sent`: closed without going (the tracker's `not_sent`), left out of every count.
- `outreach_events`: append only (`no_change`). `at` is when it was tapped, so ticks may come late, twice or out of order; `client_key` unique.
  `device` and `tap_no` are the phone's own count of its taps: with the newest tap the page had seen, they set the order whatever its clock says (`outreach_tap_at`).
- `outreach_stops`: do not contact. Lifted (`lifted_at`), never deleted. `kind`: asked (somebody asked, or Tim said so), status (People
  says do not contact) or died (People says they have died). `from_stop`: put on only because that stop was linked to a person; it comes off when the link does. `unmarked_at`: on one from People, when that person was found marked no longer. `asked_again_at`: the last time they asked again (a reply, the button, or Tim's own entry; never a filing or a mark) while this
  one still held, so no second was put on; empty until then. Holds for the name at any address and for the row that asked, whatever a row's state:
  each match is a flag on the row (`stop`: left out; `maybe` and `died`: to check; all with the stop's id), and "Different person" answers one of them (`ok`).
  A flag from People has `marked: true`. A `died` flag is never a request: it only holds the letter to check, "Send anyway" answers it, and no join carries it to another name.
  One on a looser match (an initial, the same address) has `maybe: true`. What is said of a letter held only by People's mark says "marked", never "asked" (`outreach_held_words`).
  `outreach_stop_level` is the one place that says what matches; `folds` and `name_words` on the row, and
  on the stop, are kept only to make it quick: `outreach_words` holds each word and each whole name, also with surnames joined and with no spaces, so two
  spellings of one name always share one.
- PEOPLE MARKED (`crm_contacts.status` do_not_contact or deceased): the sweep puts on one stop, with no address, for each time a person is marked (`outreach_status_left`), so
  what Tim lifts stays lifted while they stay marked. While one still holds, any name they have come to go by since gets one too, dated as the first. Marked no longer, the sweep sets
  `unmarked_at` (`outreach_status_gone`): a "do not contact" still holds until Tim lifts it, a death comes off and its letters are settled, as nobody asked; marked again, they get a
  new one. A death stays when they are only put away in People (that writes over the status), or when "Same person" brought a record into theirs.
  `outreach_status_put` writes the stops, `outreach_status_run(ids)` puts them on or takes them off every letter, `outreach_status_sweep()` is that with the lock. `agent_outreach_file` does it
  before it screens, and the page calls `agent_outreach_sweep()` before it reads the list and the letters to check, waiting four seconds at most; nothing new, no lock. A join runs it first for its
  two people. No trigger on `crm_contacts`: a save there holds the person, and this lock comes first. A name of one word can't be matched, so isn't swept (nor asked about again).
- WHOSE a stop is (`outreach_whose`): the letter's `contact_id`, only when that person's name fits somebody who asked (`outreach_theirs`) and nobody on the title who isn't one of those asking
  (`outreach_not_theirs`). Otherwise it is nobody's, however few are on the title and whoever has asked before: one owner with their tenant's record, an initial, a married name, a short form
  ("Jo" for "John"), a company, a title with no names, a record that could be either of two; `agent_outreach_row` marks it `ask`, unless they are plainly another one on the title, and the page asks "Is this ... in People?" of the letter's own person first. A stop with a person also goes on
  for their other names (`outreach_person_cover`), those of records joined into theirs included; unlinking one covers them again from the others that are theirs.
  A name Tim lifted stays lifted (`outreach_names_left`), until that person asks again under any of their names: one put on for another name is dated as the last request on the one it came from
  (`asked_again_at`, or `created_at`), so it is no new request. A yes that comes late goes by that time too: it holds a name lifted before she last asked, not one lifted since.
  HIS YES IS REMEMBERED: when a stop for exactly the names now asking, at this address, still holds and is on the letter's person (or it is this letter's own, or the letter has no person), it is
  that person asking again. Once that stop is lifted or unlinked he is asked again, and a yes for one name never answers for another, nor for more or fewer names.
- TWO LETTERS TO ONE ADDRESS, KEPT AS TWO PEOPLE: `outreach_stop_put` uses a stop that holds already only when it is this letter's own, or on this letter's person, or not on anybody and
  its letter was kept as the same person (a letter with no person uses any, as does Tim's own entry one that is on nobody). Otherwise this letter gets its own, so its person is asked about too. Both hold every letter they fit, so
  lifting such a request takes two taps. In `agent_outreach_row`, `twin` marks the ones a page doesn't ask about, because another for the same names and address is on this letter's person, or asks: one question a page.
- RLS on all four: `is_agent()` reads; nobody, the service role included, writes a table directly.
- `agent_outreach_file(p_batch)`: files a batch (`mre.outreach/1`, see PROSPECTING-RUN.md), all or none, and again changes nothing. Screens new letters against
  `directory_licensees_read()` (own people aside), `directory_lawyers_read()` (three or more names on the title), stops, and letters to that address in the last six months
  or still to go in another batch. `one_word` in its answer names the rows whose name is one word only, which can't be screened.
- `agent_outreach(p_q, p_opts)`, `agent_outreach_batch(p_id)`, `agent_outreach_row(p_id)`, `agent_outreach_results(p_kind)`: the readers.
- `agent_outreach_mark(p)`: ticks and "mark the rest" (its answer's `skipped` names each letter it didn't mark, and why). `agent_outreach_reply(p)`, `agent_outreach_decide(p_row, p)`, `agent_outreach_stop(p)` (add or lift).
- `agent_outreach_next(p_row, p)`: lead (through `agent_lead_create`), contact, or close. Twice does nothing. `outreach_reach` puts the reply's number and
  email (through `agent_contact_method`) on the record of whoever got in touch (`name`): the person used or anyone on the lead whose name fits, or the person used
  when the title names one ordinary person. Not when somebody else on the title has it already; then, and when nobody fits, it stays on the row.
- LOCK ORDER: the advisory lock `public.outreach` (filing, a stop, lifting one, a reply that is a stop), rows by id, the leads side's own locks, batches by id.
  A stop takes the asking row and every row it matches first, in id order (`outreach_stop_hold`). A tick takes no advisory lock.
  A join has the people or goals first and these after, the other way round, so it NEVER WAITS for them: `outreach_join_take` (called by `double_take` and
  `person_join_take`) holds everything the join writes here or lets go of it all and tries again, then "Busy, try again".
- JOINS (103). `double_known` has `outreach_rows.contact_id`, `outreach_stops.contact_id` (person) and `outreach_rows.lead_id` (goal), all "moves". Replaced, each from
  its latest text: `double_known`, `double_take` (097), `double_side`, `double_plan` (098), `agent_person_double_join`, `agent_goal_double_join` (099), `person_join_take`,
  `agent_person_link_resolve` (101, its own lines kept). The migration stops when the body of one is not the text it was written from.
  `outreach_person_join(go, keep, gone)` is the one place a join of people writes here, for the check for doubles and for EVERY kind of "Same person" question,
  one about somebody met (101) included: `met_person_join` and `met_carry` move everything else, then `agent_person_link_resolve` does the letters, once, at its end.
  The newer record archived: its letters and every stop (lifted ones too) go to the one kept. Still needed by something else: its letters stay on it, but for one whose
  lead moved, and each of the two pages has its own stop when either had one (the added one's page says "Asked as ..." and opens the other). No stop is changed, merged or lifted. A stop goes by names, so when neither
  record's stops cover a name either goes by (a married name, a legal name) one more is put on for it, same day, "The same person as ..., who asked not
  to be contacted". So lifting one person's request may take two taps. Only a stop whose names fit one of the two is carried on; every stop still moves.
  A name whose own stop was lifted on either record gets none, unless that person has asked since, under any of their names. Someone marked in People and not swept yet is swept as the join starts. A record saved under a joint name gives only the names in it that fit
  the other record. A stop with no `contact_id` holds by its names as before, and no join links it; linking it to a person later covers their other names
  too (`from_stop`), and unlinking takes those off.
  `custom.outreach_to` on a record "Same person" archived says where it went, when 063's `joined_to` doesn't. A letter or a stop saved while a join runs
  follows it (`outreach_person_now`, `outreach_lead_now`). Events are never touched: `data.lead_id` and `data.contact_id` are the ids of the day.
- UNDOING 103: put back `double_side` and `double_plan` from 098, `double_known` and `double_take` from 097, `agent_person_double_join` and
  `agent_goal_double_join` from 099, and `person_join_take` and `agent_person_link_resolve` from 101, BEFORE dropping anything here.
  Then drop every function named `outreach_*` or `agent_outreach*` and the four tables (stops, events, rows, batches, in that order), in one transaction. `asked_again_at` goes with its table. Tried on the
  stand-in on 26 December 2026: the schema is then the same as with 099 and 101 alone. It takes the letters, ticks, replies and every "do not contact" with it, so copy those out first. The sweep changes nothing
  in `crm_contacts`; joins leave `custom.outreach_to` on records "Same person" archived, which nothing else reads. The page needs its version from before Prospecting too.
  Running 097, 098, 099 or 101's own text of those eight again once 103 is live takes the 103 lines out without a word: run 103's "joining, replaced" part straight after.
  Undoing 101 comes after undoing 103, never before: 101's undo puts 099's `person_join_take` and `agent_person_link_resolve` back, and 103's text of them calls `met_person_join`.
- A lead made from a flyer has `source` other (099's list has no flyer), and a letter's has letter; `came_from` says "Flyer drop" or "Golden Letter" and the batch.
Tests: tests/outreach-rollback.js/.sql (the four live practice files, tests/outreach-practice.sql and outreach-practice-2.sql to -4.sql, are made from them, each a share of the checks: make all four again after any change to either),
tests/outreach-race.js, tests/outreach-parity.js (the mock held to the real functions, joins, links and marked people included; both local only), tests/prospecting.test.js, prospecting-joins.test.js,
tests/doubles.test.js. All on tests/outreach-db.js (the stand-in of tests/leads-cards-build.sh with 099, 101 and 103); `node tests/outreach-db.js 097` runs 097's own checks on
top of 103, `node tests/outreach-db.js 101` runs 101's, `SR_ALSO=101_contact_chips.sql,103_outreach.sql` runs 099's races on top of it, and `SR_ALSO=103_outreach.sql` 101's. `tests/outreach-db.js` runs both practice files, says how long each takes and whether they are current. The practice run on live needs 099 and 101 live first; run the two one after the other; they try a sample of the names.

## The nightly portal copy (080)
The job is in the private repository McGuireRE/dunnerstunner-copy; this is the portal's side. Notes: onboarding/NIGHTLY-COPY-PLAN.md.
- Role `portal_copy`: reads everything (`pg_read_all_data`, bypassrls), changes nothing, and can't sign in except while a copy runs.
  `copy_open` gives it a one-time password's SCRAM verifier for three hours; `copy_finish`, or the morning check, shuts it again.
- `copy_runs`: one row per run (`kind` copy or test, GitHub's `run_id` and `attempt`), `ok`, `keeper_ok` (the clean-up in Auckland is
  reporting), `detail` (counts only, never a name or an address). `copy_alerts`: one open row a kind (copy, test, keeper) until `seen_at`.
  Tim reads both; only the functions write.
- `copy_open`, `copy_running`, `copy_finish`, `copy_mail_claim`, `copy_mail_undo`, `copy_cron_secret`: service role only (the `portal-copy`
  function). `agent_copy_alert_seen(id)`: Tim's Done. `copy_role_close` and `copy_watch_check` are nobody's (cron runs the check as owner).
- Cron `portal-copy-watch` (:07 and :37) calls `portal-copy` only when an email is due; its secret is `app_secrets.portal_copy_cron`.
Tests: tests/portal-copy-rollback.js/.sql (builds portal-copy-practice.sql), tests/portal-copy-fn.test.js, tests/portal-copy.test.js.

## 099_leads_cards.sql (Leads and People as picture tiles, part A1, 25 December 2026; written and tested on a local stand-in with every job that goes live before it, NOT applied)
Every job before it is live (082, 098 and 081_directory included), so 099 is next. It needs 083 and 097; the other three it neither needs nor touches. Its `agent_person_link_resolve` is 083's text (body md5 `501e2fee05ad478c982b1d7bc99fd665`) with two lines
marked 099, and its three joins of doubles are 097's (`agent_person_double_join` `06f44a8468555540368ac159210fdee7`, `agent_home_double_join`
`dc94219d4841d5512f27982ec17e6874`, `agent_goal_double_join` `7b5664891f554a8f5b9885aadea9adb4`) with two or three lines each. It stops by itself, in
words, when 083 or 097 is not there or one of the four has changed since. None of those jobs replaces another function of 099's (098 replaces 097's
`double_side` and `double_plan`, which 099 leaves alone). No key 098, 081_directory or 099 adds points at a person, home or goal that `double_known`
doesn't know, so none of the three adds a line there; a job that adds such a key adds its own line. Tim approved the storyboard 22 December 2026. Refuses to run if
anyone's `how_met` is `letter`.
- `crm_sources()` is the one source list (spotted, letter, door_knocking, event, community_group, referral, relationship, online,
  sales_report, phone, open_home, other): `leads.source` and `crm_contacts.how_met` both check against it. Words: `contact_how_word`
  (letter reads "Golden Letters"), and `TILES.SOURCES` in `src/tiles-core.js`.
- `leads.source` (null or on the list) and `leads.signs` (what tipped Tim off, `lead_sign_keys()`: vacant, skip, tidy, garden, building,
  scaffolding, painting, other; no repeats). `came_from` stays beside them as his own words. `agent_lead_create` and `agent_lead_save` take
  both. A lead whose `came_from` starts "Dunedin sales report" READS as sales_report while its own source is null (`lead_source_read`, in
  `agent_leads` and `agent_lead_get`): the report's own functions are unchanged. Someone made NEW on a lead as the person to connect with or
  an owner takes its source as `how_met`; anyone already on record, and people around them (a lawyer, who told you), never do.
- `agent_lead_sources([{id, source}])`: the suggested sources Tim ticks, all or nothing, only onto leads with none.
- Tags: `crm_tags` is unique on `crm_tag_fold(name)` (lower case of `crm_tag_clean`: every Unicode space, the non-breaking one included, is
  one ordinary space, whatever the database's locale; what nobody can see is taken out: U+200B to U+200D, U+2060, U+FEFF, the soft hyphen
  U+00AD and the direction marks U+200E, U+200F, U+202A to U+202E and U+2066 to U+2069; accents are stored one way, NFC), 1 to 40 characters. Both are immutable, as the index needs. `TILES.tagClean` and `TILES.tagFold` in
  `src/tiles-core.js` do the same on the page. `agent_tags()` lists them with how many people; `agent_person_tag(contact, name, on)` is the
  ONE way to tag a person (Contact chips saves through it too).
- Interested in: `crm_property_links` with role enquirer (Enquired), open_home_attendee (Open home) or viewing (Private viewing, new), the
  date in `started_on`, source `tim`. `agent_person_interest(contact, {how: enquired|open_home|viewing, on, property_id|address|for_sale_id,
  different} | {remove, id})`. It holds the home's own row (for key share) before it reads whether the home is in Removed and before the person's rows,
  and so does the Undo of an interest or an owner taken off: one saved or put back while its home is being joined into another (097) waits, then is
  refused, instead of landing on the home that went. One record per place: a loose match is refused with detail `property:<id>` until Tim chooses it or says it is
  different. INTEREST IS NOT OWNING: any new reader of `crm_property_links` must name the roles it means. `agent_person_archive` leaves
  these roles out; `agent_lead_use_record` carries them (the later date kept). A removed interest can't be undone once its place
  is gone, in Removed, or has no address (`agent_lead_use_record` empties the old place's).
- "Same person": `person_join_carry(dup, target)` (internal) carries tags, interests (the later date for the same how and home) and the
  picked picture to the person kept. `agent_person_link_resolve` calls it once for EVERY kind of question (a file, an agreement, an offer,
  a lawyer's link, a lead), when the duplicate has nothing left and is archived, before its links end, and after 083's `person_carry_no` (a no
  comes across on every join, the newer record archived or not; the rest only when it is archived).
  LOCKS, one rule: ONE JOIN AT A TIME, THEN EVERYTHING AT ONCE OR NOTHING. (1) 083's `person-same` lock, waited for while nothing else is held.
  (2) `person_join_take(link)` (internal) takes every row the join is about to write or point at, for each kind of question, in one block that
  never waits: the question's row; both people FOR UPDATE; their links and the open questions naming the newer one; ways to reach them,
  property links, wants and answers; the newer one's rows on files and Questions before we meet; the row the question is about; for an
  agreement the file's rows, whoever those are linked to, their property links and the home's open timeline (098's `campaign_person_off` notes there); for a goal the leads, their people, who it is connected
  with, and what goes with the duplicate; and `person_find`'s lock for their emails. If any is held elsewhere it lets go of all of it and tries
  again, about 2 s, then "Busy, try again" with nothing kept. (3) The join: every lock it asks for is one it holds already, 083's own takes
  (the questions, `contact_take` on both) included. Those are left in on purpose: they protect the no by themselves if (2) is ever changed.
  Anything new the join writes must be taken in (2) too. With 099 on, some of what 083's section lists as left is closed: a save that has written
  a question naming the newer record is waited for, a file save of both people can't deadlock with a join, and answers to Questions before
  we meet sent during a join wait for it. 083's undo steps are for before 099 goes on: after it they would take 099's two lines out of the
  join as well. 097's undo can go on after 099 (tried: 099's own join is left as it is), but PUTTING 097 BACK afterwards needs four more things, or later
  jobs are undone without a word: see 097's section. `lead_person_join` is 097's, not touched by 099; its last part,
  `person_join_rest`, now moves area reports, so (2) takes those too. Photos are moved only by
  `lead_person_join` and the check for doubles: on the other kinds of question they stay with the archived record, as before 099, so the kept person's picture is left alone there.
  A save that waited for a join: most land on the person kept. Some are refused: one made on the newer record's own page (a tag, an interest, a
  number) says "Person not found", as that record is archived. One matched only by a name, or saved against the newer record while the join
  runs, can still land on the archived one, as on live today.
- The check for doubles (097), the second road to a join. `agent_person_double_join` calls `person_join_carry` too: an interest in a home both have, the
  same how, keeps the later date (097 alone kept the earlier), and the picked picture comes across even when no question links the two.
  Tags came across already. `agent_home_double_join`: someone interested in both homes the same way has one interest on the home kept, with the
  later date. `agent_goal_double_join`: the kept goal's empty source is filled, the signs of both are kept once each, and a source that differs goes in its
  notes as "source: ...", beside the other goal's note. All three go by what the goal READS as (`lead_source_read`): one that is the sales report's only by its
  words leaves the kept goal's source empty when those words come across too (they read by themselves), and sets `sales_report` when the kept goal has
  words of its own, which stay. `double_plan` doesn't count tags, the picked picture, source and signs, so with nothing else to move the page that
  compares two people or two goals says "Only small details are left" and which, never that nothing moves. Removing a file (096) deletes no row 099 adds: an interest in a removed home is hidden until the home is put back.
- `crm_contacts.card_doc_id`: the picture picked for them (`agent_person_card`), read through `person_card_doc` only while it is still a
  picture filed with them.
- `agent_leads()` also gives source, signs, last_touch, tasks_open, tasks_overdue, task_ids, task_late_ids, tags, interests,
  person_card_doc_id and `find` (lower-case search text; numbers as digits only). `agent_people_cards()`: everyone not archived and not only
  on removed files, leads included. `agent_people()` is as it was.
- `crm_contact_changes.what` gains tag_add, tag_remove, interest_add, interest_remove, picture, each with Undo.
Tests: tests/leads-cards-build.sh makes the local copies (every job before 099, in go-live order). tests/leads-cards-rollback.js/.sql (the live
practice run reads tests/leads-cards-practice.sql, built from it), tests/leads-cards-race.js (both roads to a join),
tests/leads-cards-same-person.js (083's own tests again with 095 to 097, 082 and 099 on top, and what may differ).

## 082 Photos on the appraisal (the photos bundle, December 2026; APPLIED to live 26 December 2026, 9:03am NZDT, as 20261225200328, from commit ef31fd4; page live as main 6a295e9)
One migration for the bundle, in sections; each part adds its own here. It gives up after 5 seconds if it can't have its locks (`lock_timeout`).
Undoing any of it starts with the old page; the wider `source` check stays for good, as sent photos may say `library`.
- Section 1, previews. `appraisal_media.thumb_path` (null allowed, up to 500): the photo's small copy (400 px, JPEG), always
  `<the photo's path without its ending>.thumb.jpg`. Null: the tile shows the photo itself. Only Tim's own tiles read it: the appraisal, print
  and `appraisal_snapshot_build` read `path`, so a preview is never sealed and no vendor can be given a link to one.
- `appraisal_media.source` gains `library`: brought from the Sales library, or from another appraisal through the For-sale list. `upload` and
  `folder` are Tim's own, `url` a listing page's. `library` photos are never to be read by AI.
- `guard_appraisal_media` (from live's own body; every refusal kept, a sent appraisal first): also refuses a preview anywhere but beside its
  photo, not in storage or not a JPEG; a preview changed once filed; a preview filed as a photo; and any change of `source` except `upload` or
  `folder` to `library`, on an unsent appraisal.
- Once, in the migration: photos on drafts that certainly came from the library are marked (by the library's own file name on that sale, or the same
  file filed earlier on another appraisal for that home on the For-sale list). Sent rows are never written to.
- Whatever removes a photo's file removes `<photo>.thumb.jpg` with it (`cmpFiles` in app.js), whether or not a preview was ever filed.
- Section 2, one uploader. `agent_appraisal_photo_add(p_appraisal, p_comp, p_item)` (Tim only, `authenticated`): files one comparable's photo sent
  from the phone's queue (the property file's, `mre-repo` in the browser), once. `p_item`: key, path, thumb_path, name, mime_type, size_bytes,
  width, height, source (upload|folder|library). The path is `appraisals/<appraisal>/comps/<comparable>/<key>.(jpg|png|webp)`, so the same key
  again finds the row and adds nothing (also once sent: it only says it is there). It goes last on its comparable. A library photo already
  there under the same file name is answered with that one. Refuses a sent appraisal, another appraisal's comparable, a file not in storage or
  not the size and type the phone sent; `guard_appraisal_media` checks the row as for any insert. Answers `{ id, path, existing }`.
- One shrinker (`rqImage`, with `rqDraw` and `rqFrame`) and one uploader (`rqUpload`) in app.js for every picture or video Tim adds. A
  comparable's photos wait on the phone with no signal; videos are sent straight away.
- Section 3, one order per home. `property_documents.position` (empty, or 1 and up): a home's photo's place, removed photos among them so a restored one
  goes back to its place. Empty: never moved, and it follows the moved ones in the order taken (`taken_at`, else `created_at`). The page's
  `homePhotoSort` is the same rule. Set only by `agent_photo_order_save`: `guard_property_document` (from 097's body, three lines added, so 097 goes first; photos a join of two files moves keep their own order, after the kept home's: `home_photo_join_place` numbers the kept home's from 1 and gives the ones that come 1,000,001 on, until the home is next put in order; a home never ordered starts from its latest draft's own choice, else its newest sent one's, never a removed one's, `home_photo_list`; where neither is ordered nothing is given a place)
  refuses it from anything else, on a person's file, on anything but a Photo and on a signed record. A move alone writes no
  `property_document_events` row and leaves `updated_at`.
- `agent_photo_order_save(p_property, p_ids)` (Tim only): the photos sent, in that order, then any the page didn't know of in the order they are in now;
  an id that isn't a live photo of the home is passed over. In the same step the chosen photos on the home's unsent appraisals (`setup.home.photos`
  and the mockup section's `photos`) take the order with exactly the same members. Never a sent one. A draft whose wording no longer passes
  the wording check keeps its list until it is next saved. Answers `{ ids, appraisals, not_followed }`.
- Trigger `appraisal_views_photo_order` (before insert, or update of `setup` or `sections`; `appraisal_photo_order()`): whatever saves an unsent appraisal
  keeps those lists in the home's order, so a screen left open can't put an older one back. A home with no order set leaves lists as they are.
- `agent_photos_do(p_property, p_ids, p_do, p_room)` (Tim only; `room`, `share`, `remove`, `restore`): several photos through `agent_repo_set`,
  `agent_repo_share` and `agent_repo_archive`, all of them or none. Answers `{ n, were_shared }`. Each photo gets its own event row; nothing is emailed.
- `agent_appraisal_photo_order(p_appraisal, p_comp, p_ids)` (every place, and the old `cover` mark cleared) and `agent_appraisal_photos_remove(p_appraisal,
  p_comp, p_ids)` (answers `{ n, paths }`; the page removes the files): one step each, Tim only, drafts only.
- `vendor_repo_list`: photos in the home's order, everything else newest first as before; the same columns and the same rows.
- Internal (no one may call them): `home_photo_order`, `home_photos_sorted`, `appraisal_photos_sorted`.
- Once, in the migration: each home's order is taken from its unsent appraisal saved last that has photos chosen, else its newest sent one (only read).
- Locks, always in this order: the home's row, its unsent appraisals, its photos.
- Section 4, the sales report's link picture. `site_profile.site_photos` (jsonb list, `[]` by default, 60 at most, newest first): Tim's small library of
  Dunedin photos. Each entry: `key`, `credit`, `name`, `width`, `height`, `added_at`, `used_at` (on the one the saved picture was made from).
  `site_profile_public` does not give it out. Written only by `agent_site_photo(p_op, p_item)` (Tim only, `authenticated`): `add` (once per key,
  both files in storage and JPEG, a credit of 1 to 60 letters), `credit`, `remove`, `used` (no key: the original was put back). It answers with the list.
  The photos: private bucket `header-library`, `photos/<key>.jpg` and `photos/<key>.thumb.jpg` (policy `header_library_agent_add_photo`).
  The finished 1200 x 630 JPEG: public bucket `site-public`, the one name `share/sales-report.jpg` (policies `site_public_share_add`,
  `site_public_share_update`, `site_public_share_read`), replaced where it stands, `max-age=60`. The report's page names it only when
  `SHARE_PICTURE` in build.py is 1 or more; at 0 it names its own `sales-report/share.jpg`.
Tests: tests/photos-rollback.js/.sql (built into tests/photos-practice.sql, the practice run) on tests/photos-standin.sql; tests/photos-race.js (two
connections at once, on a local copy); tests/photos-previews.test.js, tests/photos-uploader.test.js, tests/photos-order.test.js, tests/photos-select.test.js, tests/photos-review.test.js (tests/photos-kit.js), tests/share-picture.test.js; tests/share-picture-check.js says whether the public picture is really there.

## 083_same_person_no.sql ("Same person" never loses a no; 25 December 2026; APPLIED to live 25 December 2026, 9:27pm NZDT, as 20261225082712)
The fault: `agent_person_link_resolve` archived the newer record with its no to emails still on it, and the record Tim already had could go on
saying Yes. No table, trigger or policy changes, and nothing stored changes when it is applied. A join made before it is not looked at again.
- `person_carry_no(newer, kept)` (internal, nobody may call it): run on every "Same person", whatever the question's source, just before the
  newer record is archived, and also when it is not archived because another link or an AML file still names it (they are one person, so the
  no holds on the record he keeps; the newer one keeps its own answer too). A no always wins over a yes; a yes is never carried.
  - An address or number both have (a mobile may be saved as a phone), opted out on the newer: opted out on the kept one, with the first date.
  - `do_not_contact` goes onto an active or inactive record. An archived or deceased one keeps its status, and its answer becomes no instead.
  - `marketing_consent` becomes `opted_out` when the newer said so (its words and date come too), or when the kept one said yes and the newer
    is do not contact or has an email address opted out ("From the record joined on <date>: ..."). A no to a number alone leaves a yes to emails.
  - The change is a `consent` line in `crm_contact_changes`, so Undo works. True only when a yes became a no.
- `agent_person_link_resolve`: its live text (md5 of pg_get_functiondef `70b29adf85abc6e517bb1e750478bc95`; the migration stops if it is another)
  with the lines marked 083 added. The answer gains `said: {emails_no: true}` only when a yes became a no; otherwise it is as before.
- Questions about the record just archived (`person_links` with `doubt` not null and `doubt_contact_id` naming it; only when the join archives
  it): each now names the kept record, so a no said later in a chain (C asks about B, B about A) lands there and Tim is told. One the kept
  record itself had about it is the same pair, so it is marked answered as the function marks an answer (`matched_by` tim); but a "This name looks like more than one person" question stays open, naming nobody. When the newer
  record stays (something else names it, or it has an AML file), its questions are left alone. `person_links` has one unique rule, on
  (`source`, `source_id`), and no trigger, so a new name in `doubt_contact_id` breaks nothing, an archived kept record included.
- Locks: joins run one at a time (`pg_advisory_xact_lock(hashtext('person-same'))`, taken before anything is read), because two taps at once could
  deadlock in `lead_person_join` before 083. Then the questions naming the newer record, then both records by `contact_take` (072), without waiting: 8 tries each, then "Busy, try again"
  and nothing kept. The records are taken before the newer one's answer is read, so a No being saved at that moment is waited for. The questions
  come after everything in the function that can wait, so holding them can't make a deadlock.
  Left: a question written by a save that is still running when a join ends can name the archived record. A file save of both people at the same
  moment as a join can still deadlock, as before 083 (099 closes that). A split question is deleted, as before 083, when
  both people are on one goal and the kept one was added to it (`lead_person_join`). A join that waits holds up other joins, never anything else. And a chain is only followed through
  a record the join archives: when the middle one stays, a later no reaches that one, not the first. A question keeps its old sentence, which can
  name the archived record by name.
- Not changed: a yes on a newer record that stays (not archived) is left as it is, though the kept one says no.
- What it doesn't do: Undo on the person's page puts back the answer to emails only (its words and date with it), never do not contact or the
  address or number opted out, which stay. A no saved on a newer record that stayed, after the join, doesn't reach the kept one. A mobile opted
  out on the kept record can appear again as a phone, not opted out, from the newer one's copy of the same number, as before 083.
- Undo: (1) run the `CREATE OR REPLACE FUNCTION public.agent_person_link_resolve` statement in 061_several_leads.sql again (its md5 must read
  `70b29adf85abc6e517bb1e750478bc95`; the grants stay); (2) then `drop function public.person_carry_no(uuid, uuid);`. In that order. Answers already
  carried stay as they are, each with its own Undo on the person's page, and so do questions that name the kept record. The screen needs no change: with no `said` it shows no extra line.
- Any later migration that replaces `agent_person_link_resolve` must start from this text once 083 is live (085 on the contact chips branch expects the one before it).
Tests: tests/same-person-no-rollback.js/.sql (`--without-083` runs the same checks on the function as it was; the practice run reads
tests/same-person-no-practice.sql, built from it), tests/same-person-no-race.js, tests/same-person-no.test.js.

## 086_area_reports.sql (Area reports, made from a lead, a person or a property, 25 December 2026; APPLIED as 20261225073920)

Brief: AREA-REPORTS-PLAN.md. Additive: three tables, two columns, new functions. No existing function, trigger, policy or stored row
changes. Needs 068, 070 and 077 (all live). Nothing here sends anything.

- `area_reports`: one row a report. `kind` seller | buyer, `contact_id`, `lead_id`, `property_id` (each optional, at least one to make it),
  `for_name`, `subject` (address, bedrooms, floor_m2, land_m2), `typed` (the facts Tim typed here that aren't on the property yet), `gave` (the ones this report put there), `own_listing`
  (null until he answers; a seller's is false), `suburbs` (the main one first, at most 16), `choose_by`
  price | floor, `price_low`/`price_high` (Tim types them, never suggested), `floor_tol` 10 | 20 | 30 | 40, `left_out` (sale ids with no photo
  tile), `clip_id`, `review_id`, `status` draft | ready | sent | off, `slug`, `token_hash`, `sent_at`, `sent_how`, `sent_touch`, `sent_prev`,
  `changed_at`. A check refuses a price range on a row with `own_listing`.
- `area_report_copies`: one sealed copy a "Make the report" or "Update it": `version`, `content` (exactly what the page is given), `media` (the
  clip's path), `photos` ({row: [paths]}), `sale_ids`, `sha256` of the content. `no_change()` trigger: never changed, never deleted.
- `area_report_visits`: one row a visit (070's rule: opens within an hour of the last recorded one are one), `told_at`, `tell_error`.
- `leads.prospective_seller_at`: the first send still standing of the lead's seller reports (`area_report_mark`). `site_profile.booking_url`:
  Tim's booking link (https only, '' for none), put on sellers' reports made from then on, never on a buyer's.
- RLS on all three tables: agents read, nobody writes; the service role has no table rights either, only the three door functions.
- The link: https://portal.dunnerstunner.co.nz/area/<words>-<code>. `area_report_code(id)`: 14 letters and numbers of an hmac of the row's id with
  `offer_settings.net_salt`; only its hash is kept. Changing `net_salt` would stop every area link (as it does the sales report's).
- `area_report_sales` reads sales only through `sales_library_read('prospects', ...)`; `area_report_lines` says which are ticked, sections and
  acreage labelled; `area_report_units` groups suburbs by `report_groups`; medians need three homes on residential sections.
- `area_report_build` is the only maker of a copy and names every field it takes. The preview, a copy and the screens all read a report through
  `area_report_settled` (a home found among his listings is one; his own listing is by floor area with no range), so a preview is exactly
  what is sealed. `area_report_own` finds a listing by the property or its whole address, `area_report_like` names one with the same number
  and street only, `area_report_ask` says the question is still open (the build refuses then).
- For Tim (is_agent): `agent_area_report_new(p)`, `_get(id)`, `_save(id, p)`, `_preview(id)`, `_copy(id, version)`, `_make(id)`,
  `_sent(id, how, on)`, `_link(id, on)`, `_discard(id)` (drafts only), `agent_area_reports(contact, lead, property)`, `agent_area_suburbs()`,
  `agent_area_booking_save(url)`. `_make` puts the facts in `typed` that the
  profile still lacks on it by `agent_profile_set`, once; `_save` never writes to the property.
- `agent_area_report_sent` writes a `crm_communications` row (`source` 'area_report') with its link to the person, place and lead, moves the
  person's `last_contacted_at`, and marks a seller's lead. With `on` false it takes back all three (the last contact only if nothing came after;
  else its `sent_prev` goes to the later standing report of the same person that pointed at it). From 116 the last contact is worked out from the entries, not `sent_prev`.
  From migration 100 (the Diary, not applied yet) the touch is not deleted: a correction, "Not sent after all.", goes under it. People are followed by `person_kept` (063).
- The door's (service role only): `area_report_public_open(code, net)` (records the visit, answers the newest copy and its version, or `{ok: false}`),
  `area_report_public_photos(code, net, version, tiles)` (that copy of that report only; no such version: closed), `area_report_public_told(visit, error)`. Limits: 068's `report_hit`, kinds report_view,
  report_bad and report_photos, counted together with the sales report's.
- LOCK ORDER: the report's row, then lead, person, the later report an undo changes, and place (for update when `_make` has a fact to put on
  it), together with nowait (`area_report_take`: 8 tries, then "Busy, try again"). `_new` takes `area_report_new:<record it starts from>` before
  anything else; a visit's advisory lock (`area_report_visit:<id>`) is taken alone.
Tests: tests/area-reports-rollback.js/.sql (the live practice run reads tests/area-reports-practice.sql, built from it: rebuild after any change to
086), tests/area-reports-race.js, tests/area-reports.test.js, area-report-page.test.js, area-report-fn.test.js.

## 101_contact_chips.sql (Contact chips: who he met, in a few taps, 25 December 2026; written and tested on a local copy holding everything to 099, NOT applied)
It goes live AFTER 099 (Pipeline views): it calls `agent_person_tag(uuid, text, boolean)` and needs 099's wider `how_met` check. It opens with a guard that
stops when that function is missing, or when any of the nine functions it replaces is not the text it was written from (md5 of `prosrc`); if another job
has changed one of the nine, rebase 101 on the new text and change the md5. It makes no table and no key to people, homes or goals, so 097's `double_known` is as it was.
- `tap_list_extras.hidden` (default false): a STANDARD chip he has hidden is a row with hidden true. His own chips are rows with hidden false.
  Readers leave out `archived_at` rows, then take hidden rows as "leave this standard chip off". `agent_tap_hide(list, item, on)`,
  `agent_tap_rename(list, from, to)` (his own only: the old row is set aside, the new one added or brought back; nothing deleted). The four
  `met_who` chips can't be hidden. Lists `met_how`, `met_who`, `met_sit` (property-lists.js).
  Part 2: the same panel edits `comp_lifted`, `comp_held`, `room_features`, `ideal_for` and every First visit fact with chips, by its profile key,
  but `property_type` for `pType` (list names are small letters only). Homes, rooms and visits keep the words tapped; no saved row is rewritten.
- `crm_communications`: channel gains `event`; `client_key` (unique where set, as `leads.client_key`); `met` jsonb, the chips exactly as tapped at
  that meeting (`how`, `who`, `sit`, `run`, `run_kind`, `street`, `place`, `owns`), never changed after; `met_said` jsonb, what the save had to tell
  him (`consent`, `potential_seller`, `kept_found`, `new_person`, `file_ended`, `ended_since`, `onto`), so the same key sent again says the same; `met_tidied_at`. `source` is `met`.
- `person_links.source` gains `met` (`source_id` = the touch): made for everyone saved WITHOUT a lead, and carries their "Same person?" question. A
  Might sell keeps the lead's own row (`lead`) and question. A `met` row has no role: living somewhere is not a part on a property.
- `crm_property_links`: `occupier` with source `met` is where they live (never an owner, never logged as a change, never stops an archive). "They own
  it" is `owner` with source `relab_tim` and the note "Told you when you met, ...", so he can remove it as any he typed.
- `met_lives_end(contact)` (internal; called by `agent_met_save` and `met_person_join`): where they are the current owner, their `occupier` link from a
  meeting is ended with today's date and kept. `agent_met_about`'s `lives` also leaves out any home they own now.
- `agent_met_save(p)`: one meeting, one transaction. The same `client_key` again answers with the same meeting and `already_saved`. Might sell goes
  through `agent_lead_create`; everyone else through `person_find` and `lead_possible_same`. Saves the touch, the chips as tags, how they met (only
  when none), the home link, and "Happy to get updates" as a yes. Sends nothing. The answer's `onto` is the name of the record he already had
  (null for someone new).
- A name already at that address with a number that is not one of theirs (`met_name_here`) is a new person with a "Same person?", for Might sell too
  (the question is then on the lead). The one who has the number is that person. `person_find` and quick capture are as they were.
- A yes is never recorded over a no (`met_consent`, answering `consent: 'kept_out'`). A no (`met_no`) is `marketing_consent` opted_out, `status`
  do_not_contact, or any way to reach them with `opted_out_at`: on them, on the person asked about, on every live record with their name, or on
  any record, archived too, sharing their number, email or handle.
- `agent_met_add(touch, {name, sit})`, `agent_met_tidy()`, `agent_met_tidied(touch, on)`: To tidy on Home (the last 30 days, no name or nothing on
  where things stand). Done (`on` true) takes off every meeting of that person; false puts back the ones that Done took off. `agent_met_doubts(contact default null)`, `agent_met_about(contact)`: "Same person?" for Home, and what the person's page adds.
- "Same person" about someone saved from a meeting (a `met` question, or a lead's question when that person has any meeting) is all or nothing:
  099's `person_join_take(link)` takes every row, the meeting's included, at once and without waiting; `met_person_join(new, kept, file link)` refuses, before
  anything moves, when either is archived, or when the new record is on a property file, an agreement, an offer, a Questions before we meet, a lawyer link, an AML file or The
  Quiet List, then moves every meeting, where they live and every lead (`lead_person_join` for each, else 097's `person_join_rest`), clears or repoints the questions, and
  `met_carry` brings how they met (when the kept record has none) and a no in any of its three ways (a yes only when nothing there says no).
  Not from the check for doubles (097): it has set `custom.joined_to` first, so each question it answers is answered as 099 does.
  This goes for a question from ANY source about someone with a meeting (review 2); a file's own row moves first, so its words are then "is also on ...".
  Homes: each one the new record owns now is owned by the kept one, an ended link opened again (kept as an `owns_add` change; a `lead` link becomes
  `relab_tim` when that is what he was told), with two exceptions that stay ended: `met_file_ended(contact, property)`, the ended link came from a
  file, or the file lists them as `former`; and (review 3) one not older than what the newer record says, `met_owned_at(new, property)` not after
  `met_ended_at(link)`. "Potential seller" isn't carried when only meetings about such homes gave it and neither record owns another home now.
  A no goes across by 083's `person_carry_no`, the one rule (called by `met_carry`, and by the answer itself for everyone). The answer for these has
  `said`: `file_ended` and `ended_since` (addresses), `tag_off`, `emails_no`.
- `met_owned_at(contact, property)` (review 3): when they were last said to own it. The latest of: a meeting there with `owns`, or a Might sell (its
  `occurred_at`, never when it arrived); an `owns_add`/`owns_remove` change Tim made by hand that left it current; a seller lead there with no meeting
  (`created_at`). Records joined into this one count (`custom.joined_to`). With none of those, the earliest `created_at` of the link.
- `met_ended_at(link)`: the `at` of the link's last `owns_*` change when that left it ended (exact); for a `lead` link, or with no such line, the row's
  `updated_at` (never earlier than the truth, so what can't be told stays ended). An `ended_on` still to come counts as that day.
- `crm_contact_changes.copies` on an `owns_add` written by a meeting or a join says where it came from: `[{table: crm_communications | crm_contacts, id}]`.
  `met_owned_at` leaves those out (they are dated when they were saved), so keep the marker if you write one. Undo ignores it.
- `agent_met_save` uses the same test before it opens an ended link: a meeting kept on the phone and sent after he ended it changes nothing, and
  `ended_since` says so. A home a file's own question says they own is the file's: always opened, by the file's word, and with no `owns_add` change
  (nor is one kept when either link's source is a file), so Undo can't end a link a file holds.
- A refusal undoes the whole answer, and its words say why. A question about someone archived is not listed (`agent_met_doubts`,
  `agent_met_about`, the save's answer, and `lead_doubts_json` for a lead from a meeting) but is kept, so it is asked again once they are back.
- Internal: `met_no`, `met_name_here`, `met_consent`, `met_answer`, `met_person_join`, `met_carry`, `met_known`, `met_lives_end`, `met_file_ended`, `met_owned_at`, `met_ended_at`.
- Replaced from 099's texts (or live's), each changed line marked 101: `agent_tap_extra` (adding a hidden chip shows it again), `agent_person_link_resolve`
  (anyone saved from a meeting, whatever the question's source, above; every other question exactly as before), `person_join_take` (a meeting's rows too),
  `agent_people` and `agent_people_cards` (people saved from a meeting; one with no name also has `met_known`'s `how`, `met_on`, `place` and `number`, and is
  found by the place and by "name not known"), `agent_person_archive` (`met` links don't hold them), `lead_doubts_json` (a lead from a meeting doesn't ask
  about someone archived), `lead_tile_json` (`last_touch` leaves out anything internal: only told about, or seen online), `lead_possible_same` (words for
  someone with no name). Someone he met stays on People when the file at that address is removed.
  They can then be archived; if the file is brought back later they stay archived (their owner link is there), until he brings them back from the foot of People.
  On a database with JIT on, `agent_people_cards` slows above about 3,000 people; live has it off (checked 26 December 2026).
- A Might sell's lead has `source` (099) from how they met. Every tag goes through 099's `agent_person_tag`, so each is in the person's changes, with Undo.
- LOCK ORDER: `met-key:<key>` first, then as quick capture and 072: people are taken with `contact_take` (nowait, 8 tries, then "Busy, try again").
Tests: tests/contact-chips-rollback.js/.sql (local), contact-chips-practice.sql (built from them, for the live practice run), contact-chips-race.js
(both on the copy leads-cards-build.sh makes, with 099 on), contact-chips.test.js, contact-chips-signal.test.js,
contact-chips-edit.test.js, contact-chips-lists.test.js (part 2), contact-chips-review.test.js, contact-chips-review2.test.js, contact-chips-review3.test.js (set-up shared in contact-chips-kit.js).

## 108_pipeline_timelines.sql (Every home's timeline at once, touch points and homes tied together, part B, 25 December 2026; written and tested on the local stand-in only, NOT applied)
From onboarding/PIPELINE-PLAN.md, part B. Goes on after 107_pipeline_map (so after 099, 101 Contact chips and 103 Outreach too), and stops by itself without it. Additive. Gives up after 5 seconds, with nothing changed, when a table it needs is busy (`lock_timeout`). No date is kept here: stages, target and steps are read from
073's tables, and changed only through its own functions.
- `property_ties`: Tim's own "these two are tied", for what no record says. `property_id`, `other_id`, `words` (his, 1 to 300), `made_at`, `made_by`,
  `ended_at`, `ended_by`. One row a pair whichever way round (a unique index on the two in order); ended, never deleted; tied again uses the
  same row with the new words. Tim reads it; only `agent_home_tie` and the trigger below write. A home deleted takes its ties.
- `agent_home_timelines()`: one call for all. `homes`: each open home (`property_homes_open`, by `agent_pipeline`'s own rule,
  its colour too: a file by its agreement, a lead by the stage chosen for LockedOn's word) with its open round's
  stage, target, dated stages and touch points from today on (open tasks of the home, its leads and its people; steps not done); `ties`:
  pairs of those homes; `lengths`: the templates', for the ghosts; `today`: New Zealand's.
- `agent_home_ties(property)`: one home's `ties`, each with `why` (`hand` his words, `wants` an owner of one is interested in the other, `owns` one
  person owns both, `told` the owner of one told him of the lead at the other, `people` two owners linked in `crm_relationships`), its
  `ended` ones, its open `tasks`, and what was `made`: calls, meetings, door knocks and open homes since the file was last reopened, the newest 60.
  `same`: any other open home at the same address (107's `map_key`), with its timeline's dated steps; the page asks for that one's tasks and calls itself.
- Whose: an owner is on the file (`property_people`) or a current owner or vendor link. Once the file is at `settled` they tie it to nothing (that rule is
  in `property_tie_rows` only), and its own touch points stay. A person's own tasks,
  calls and visits count at a home for its owners and for the `owner` and `co_owner` on its open seller lead, and only when they name no home or lead.
- A tie taken off is offered back, and put back, only while both homes are on record: a lead joined to another record can leave its old place empty with an ended tie on it.
- `agent_home_tie({do: add|remove|undo, ...})`: add locks both homes and gives up at once ("being changed just now. Try again") if either is
  held, so it cannot deadlock with a lead being joined to another record.
- `property_ties_follow` (trigger on `leads`, after `property_id` changes): a lead joined to the record already at its address takes its ties along.
  It never stops the save: a fault goes to `shared_record_log`.
- `property_ties_move(old, new)`: every tie of one home onto another, ended ones too: one row a pair (the row on the new one stands, or opens again with the
  words that came if it was off), and a tie between the two ends. The trigger uses it, and so does a join on the doubles page.
- 097's doubles know of it, by lines marked `-- 108` in three functions: `double_known` (both columns move, so a join locks them, sees one changed, and
  keeps which it moved in the shelf row's `joined.moved`), `double_plan` (how many move, the words that come off where both are tied to one home) and
  `agent_home_double_join`. The migration stops if any of the three is not the one before it (`double_plan` 103's, the other two 107's), so a later migration that replaces any of them must start from 108's text.
- Internal, called by no one: `property_ties_move`, `property_owners_now`, `property_touch_people`, `property_homes_open`, `property_place_key`, `property_tie_rows`.
- `property_ties` points at homes only, so joining two people or two goals moves none of it; what the records say of the one kept (`owns`, `people` and the rest) is read afresh.
- A tie counts as something added to a home, whichever home it was written on and also once it is taken off, so an import that made the home (`agent_lockedon_undo`) then refuses to come out.
- What earlier jobs save shows only by the rules above. Contact chips (101): someone met by a door knock, at an open home or by a phone call is one of `made`, at the home noted with them, or with none at the homes they own; an event, a portal
  enquiry, someone told of or spotted, and any other way are not. Outreach (103): a letter or flyer is not a touch point; a reply made a lead is a lead with a step, so that step is.
Tests: tests/pipeline-time-rollback.js/.sql (the live practice run reads tests/pipeline-time-practice.sql, built from it), tests/pipeline-time-race.js;
tests/pipeline-time.test.js, pipeline-time-home.test.js, pipeline-time-campaign.test.js (beside Your campaign), pipeline-time-finds.test.js, pipeline-time-review.test.js and pipeline-time-core.test.js in the browser.

## 107_pipeline_map.sql (the pipeline on a map, suburbs, What's nearby and LockedOn, part A2, 25 December 2026; written and tested on the local stand-in only, NOT applied)
Tim's go-ahead to build 25 December 2026, 9:56am. Goes on after 099, 101 (Contact chips) and 103 (Outreach); 101 and 103 left `person_join_take`, and 103 left `double_known`, `double_take` and `agent_goal_double_join`, with lines of their own, all kept. Replaces eight functions, each its own
text with only the lines marked `-- 107` added: `person_join_carry`, `person_join_take` (099), `person_carry_no` (083), `double_known`,
`double_take`, `agent_home_double_join`, `agent_goal_double_join` (097) and `agent_lead_people_for` (061). It stops by itself, with nothing
changed, when any is not as the migration before left it. Adds one trigger to `council_lookups`, `lockedon_wins` to `crm_contacts` and `crm_contact_methods`, `lockedon_back` and `lockedon_renamed` to `crm_contacts` and `lockedon_added` to `crm_contact_methods`. Gives up after 5 seconds, with nothing changed, when a table it needs is busy (`lock_timeout`). A later migration that replaces any of them must start from 107's text.
- `map_key(address)`: one home's key, from the portal's own address matching. The same words as `sales_prop_key` with a space for the bar,
  and an address written without a comma has one too. Null with no number or no street. `map_key_street`: the number and street alone.
- `map_points`: one row per address (`addr_key`): `lon`, `lat` (wkid 4326), `came_from` (lookup, finder, hand), `matched`, `state` (found,
  check: `options` to pick from, none), `looked_at`. A pin by hand is never overwritten by anything but another by hand; an unsure or empty
  answer never takes away a point kept. A lookup is `found` only at the same house number (`map_same_house`; 14A is not 14), else `check`.
  Filled first from `council_lookups` (ok, 4326), then by the trigger `map_point_from_lookup` on each
  new lookup, which can never stop the lookup being kept. Tim's writes: `agent_map_point({address, state, lon, lat, from, matched, options}
  | {address, forget})`. The finder's answers come through the edge function property-lookup in mode `point`, as him.
- `lockedon_records`: one row per LockedOn id and `kind` (property, client, inspection): `fields` (the few used; a name, email, number or
  address is here only while `state` is check), LockedOn's own `status` word, `stage` (Tim's choice for that word: lead, appr, list, out),
  `said_at`, `state` (matched, added, check, out; new only on a `look:` row, below), `asks` (what Tim must answer), the home, lead and person,
  `run_id` (the import that first made the row; null once Tim has settled it). A file with no id column uses `key:<code>`, a
  code of the home's key, which gives way to LockedOn's id when one comes. No id holds an address. `digest` tells a repeat from news: it holds
  the person's details, as a code, only for someone in the portal or a row that waits; someone not in the portal leaves none. A row whose home
  and lead are both gone is read afresh.
- `lockedon_code(text)`: a code for what has to be known again and never read: HMAC with `app_secrets.lockedon_codes`, made by this migration.
  Never change that key: the marks held by an email or number could not be found again. A copy of the database moved without it has the same loss.
- `lockedon_runs`: one row per import that changed anything: `n` (the order they came in), `at`, `rows`, `leads`, `made` (what each row made
  or filled, and LockedOn's row as it was before), `undone_at`. `his`: the leads, people and homes of earlier imports that Tim had changed
  before this one, or its Undo, wrote on them (`lockedon_his`), so what he did still holds the earlier import. It never holds a name, email, number or address: what a blank was filled with
  is kept as a code, and a row that waited says only that.
- A LockedOn property id is trusted only with no address, with that home's own address, or with one Tim has said is that home. The same id
  with another address waits in To check with the property question, and the home it was on is left as it was.
- `lockedon_property_put` is the one place a property row is worked out and done. `agent_lockedon_check` runs the import and undoes it, so
  the check list is what will happen; `agent_lockedon_import` refuses unless its `mark` still matches; 100 rows at a time
  (a call has 8 seconds; tests/pipeline-map-speed.js keeps each under 4 with 3,000 people, 2,000 homes and 200 questions waiting, and 200 names sent on).
  `agent_lockedon_undo(run)` takes out one run by itself. It refuses, in plain words: when a later run still standing names the same row, home,
  lead or person (that one goes first); when anything has been added to what the run made (`lockedon_touched` reads every table that points at
  it from the catalogue); when an email or number it filled is not as it left it (value, label, main, opted out, found or given); when it
  answered a question that was waiting in To check, whose words are gone; and when a mark it brought has only a name to be held by. A row that
  waited before still waits, and a mark this run left waiting in a row that was here before is held before the row goes back. The stop on letters that 103's own trigger makes when somebody is marked never holds an Undo by itself: the stop stays. A home question whose
  homes have all gone reads "The home this was like is not here any more", with nothing to pick. `agent_lockedon_settle(id, answers)` answers a waiting row; on a marked one `{mark: [person ids]}` puts the mark on
  each, archived people too. `agent_lockedon()` lists what waits, with everyone who holds the row's email or number and either person of a
  couple to pick from (`lockedon_who`; `likely` when the name fits; archived people only for a mark), and every run that can be undone.
- LockedOn fills blanks only. `lockedon_never(status)`: sold, settled, live, for sale, on the market, under offer or contract, conditional
  or unconditional never makes a lead. A new prospect is a seller lead on a profile-only place, "LockedOn" in its note, `lockedon_added_at`
  set; never a property file. `lockedon_person_is` decides the person: the LockedOn number, else the one holder of the email or number with
  a name that fits; anything less is check. A row's first email and number are looked at, and its others (`more`: `{email: [], phone: []}`) only for a
  marked row when neither of those is here. Details it adds are marked found, in LockedOn, so nothing is sent on the strength of them.
- Do not contact, one rule: a mark is always in at least one of three places, and no message and no Undo takes it out of the last of them.
  On a person (`lockedon_no_contact`: `crm_contacts.status` do_not_contact, `marketing_consent` opted_out, every method opted out; an archived
  person too, who is still marked when brought back). Waiting in To check, when there is someone here to ask about. Or held
  (`lockedon_mark_hold`) as a `client` row with only the flag, by each thing it came with: the LockedOn id, `email:<code>`, `phone:<code>`.
  `lockedon_mark` looks for the person first, before any choice or early answer, and counts one Tim has already matched to that LockedOn id,
  however old the message; `lockedon_mark_put` finds the mark its place; `lockedon_mark_move` does the same for a waiting row before it goes.
  `lockedon_flagged(row)` reads the held ones, and `lockedon_person_fill` and `lockedon_person_make` mark from it. A mark that came with a name
  alone is on a person or waiting: when its row next names someone else, is deleted or is answered, it becomes a `client` question of its own
  (`lockedon_mark_own`), and it goes only with an answer that says `{gone: true}`, sent once the page has told him (`checks[].alone`). From the feed
  with nobody here of that name it is held, known again by just that name; in a file the check list counts it as none, and says so.
  Flagged too: someone whose mark still waits on another row (by the LockedOn id, or by the email or number when the name fits or nobody here has
  it), and someone Tim left out (`fields.by`, codes of the email and of the number, with whose name it was). A marked person is also held by every way to
  reach them (`lockedon_mark_ways`), read once nobody here has that email or number any more, or by someone whose name fits. A mark is anything but a blank, a dash, no, n, false, f or 0 (`lockedon_marked`). The answer's
  `marks` counts found, carried, waits, asks, kept and none.
- Whose mark it is. A held mark keeps whose name it was as codes (`fields.nm`; `any` when it came with none). A name fits (`lockedon_fit`,
  `lockedon_fits`) when the surname is the same and the first names are the same or one is a short form, three letters or more, at the start of the
  other; a first name alone fits. `lockedon_flag(row)` answers yes (LockedOn's number, just these details, or the email or number with a name that
  fits), ask (the email or number is a marked one and the name is somebody else's, or only the name is the same) or nothing. On yes the person is marked. On
  ask they are brought in with emails off and To check asks about them (`lockedon_ask`). Two people in one name, or no name, are never marked by a
  shared number: it is looked at when he says who the row is. Under a home's number that has moved to another address, nobody at the first home is
  known by the name alone.
- The mark on a person is a `lockedon_records` row of kind `mark`, `lockedon_id` the person's id: `matched` (on them), `check` (he is being
  asked, `asks` [{ask: marked}]) or `out`. `fields`: `closed` (each email and number it closed, and when), `was` (their status), `change` (the line on
  their page that holds what they had said about emails), `ways` (what he is asked about, as codes). `agent_lockedon_settle(id, {same: true | false})`
  answers one. "Not them" is remembered in rows `not:email:<code>`, `not:phone:<code>`, `not:name:<code>` and `not:number:<LockedOn number>`, by the name it was said of.
- Emails and calls are off while he is asked whether somebody is the marked one. Letters stop only in the marked name, so one to them under
  another name still goes until they are marked, and the pages say so ("Letters stop only in the marked name.").
- Letters stop for everybody LockedOn marks, in the portal or not (`lockedon_letters_take`, `lockedon_letters_put`, called by the import, the feed and the import's Undo). Whoever
  is marked in People has 103's own stop. For anybody else a row in `outreach_stops` is put on: kind `asked`, no person, why `LockedOn: do not contact`, names ending "(marked in
  LockedOn)", with the home's address when the row has one (never the home somebody visited). A first name alone holds only the address. Only a mark the row itself
  says counts. It outlives an import's Undo, the answers in To check and the mark; he lifts it in Prospecting, and once lifted it is not put on again for the same name, unless both give a home and they are different ones (so somebody else of that name, marked later with no address, is not stopped by name: they wait in To check or are held by email and phone).
  One marked first and brought into People later has both, and he lifts each. While somebody is marked in People, letters to their home in another name still go; so do those to a second person's home, as the file's second person is sent without it. In "Ann Sample and Ben" only Ann is read. The page sends no more than 20 marks in a part, as each is looked for in every letter filed.
  Prospecting's lock is taken before LockedOn's. Speed: 500 letters and 100 marks in one part is in `tests/pipeline-map-speed.js`; it grows with both.
- Somebody marked is stopped in Prospecting too, by 103's own trigger. Taking the mark off leaves that stop: letters start again only when he lifts it
  there, or with "Let letters go again" on their page.
- `look:<person>:<id>` rows (kind `mark`, state `new`; `fields`: `look` who, `way` the email or number, `was` the names before, as codes): somebody Tim saved while
  an import or message had LockedOn's lock, so not looked at then (`lockedon_look_now`). Each import and message looks at them once its own work is done (`lockedon_looks`), and the row goes. No row holds a detail.
- DNC (Tim, 27 December 2026). `agent_contact_dnc(person, on, how many waiting rows he was told of)` is his own switch, on anybody's page. On: the same mark, kept and
  carried the same way (status do_not_contact, every way to reach them closed, 103's stop on their letters), only the words say it was him: `fields.hand` true, why
  `Do not contact, marked by you`. When LockedOn already marks them nothing changes. Off: `agent_lockedon_lift`, and a do not contact with no mark behind it goes back to active.
  Refused while a question about them waits in To check, and for somebody archived. Nothing is ever sent to LockedOn. The page shows a red DNC beside anybody whose status is
  do_not_contact: People, Leads, the lead and their own page. `lockedon_ours(words)` says whether a No to emails is one of these marks' and not the person's own.
- `agent_lockedon_mark(person)`: `{on, ask, own, ways, waits}` (and `hand`, when Tim marked them himself; `too`, when LockedOn has said it since as well) for their page, null with none. `waits` lists the rows in To check that say the same of
  them (`lockedon_waiting`). `agent_lockedon_lift(person, how many of those he was told of)` refuses when the number has changed, and takes the mark off them
  and off those rows: just what it closed opens, their answer to emails goes back to what it was, and nothing kept here puts it back. Their own no to
  emails (any no whose words are not LockedOn's) stays a no, though the phone the mark closed opens. LockedOn saying "do not contact" of them again puts
  it back; a message that says nothing of it does not.
- While a mark or its question is on somebody it wins (trigger `lockedon_wins` on `crm_contacts` and `crm_contact_methods`, for Tim's own taps): a yes to
  emails, or opening an address, is refused, in words that say how to take the mark off.

**The rule, as a table.** A do-not-contact mark from LockedOn is always on a person, waiting in To check, or held by keyed codes. It never goes unless Tim
says so after being told, and nobody it does not belong to is marked without him being asked. "Fits" is the name rule below; "ways" are a LockedOn number,
an email or a phone number.

| What arrives | What is on record | What happens | Where |
|---|---|---|---|
| A row that says do not contact | One person: their LockedOn number, or their email or phone with a name that fits | The mark goes on them; everything of theirs closes | `lockedon_person_is`, `lockedon_mark`, `lockedon_no_contact` |
| The same | More than one person its emails and phones reach (one has the email, another the phone, or any other in the row), and the name fits | On each of them, and the answer names them all | `lockedon_mark_others` |
| The same | It goes on somebody whose name fits, and somebody of another name has another of its emails or phones | That one is closed and asked about in To check, unless the marked person has that very email or phone too, or he has said it is not them | `lockedon_mark_others` |
| The same | More than one email or phone in the row | Each counts, for finding, closing and holding (`more`) | `lockedon_all`, `lockedon_each` |
| The same | An email or phone somebody here has, who he has said is not them | It is held beside them, for the marked name | `lockedon_not_theirs`, `lockedon_mark_hold` |
| The same | A LockedOn number Tim has said is somebody's, under another name | Theirs only when the number holds a mark that is not somebody else's by name, or the row gives an email or phone of theirs; else the mark is kept apart from them | `lockedon_mark` |
| The same, under a LockedOn number that is somebody of another name's here | Somebody else has its email or phone, in the name it gives | The mark goes on them as well, also when he had taken one off them before: LockedOn has said it again | `lockedon_mark`, `lockedon_mark_others` |
| The same, for two people in one name, or under another name than theirs | It goes on one person here by their LockedOn number | The other one it names is marked too, when they are here with an email or phone it gives; if not, it is held for them by those, beside whoever else here has them. A name a number's mark was given for is always kept on the number | `lockedon_mark_others`, `lockedon_mark_done`, `lockedon_no_contact` |
| The same, with a LockedOn number and no name | Whoever has the number, and the number's mark was given for another name | They are asked about, not marked, and the other name's mark stays | `lockedon_mark` |
| The same | Somebody shares the email or phone under another name, or has only the same name, or the name is two people's | It waits in To check, with everyone it could be to pick from | `lockedon_who`, `lockedon_client_put` |
| The same | Nobody | Held by each way it gave, with the name as a code. With only a name: a question of its own, or, new in a file, said to be nowhere | `lockedon_mark_put`, `lockedon_mark_hold`, `lockedon_mark_own` |
| The same | The very same row still waits | The row is marked again, even if Tim had taken it off that row | `lockedon_property_put` |
| The same | Nothing but do not contact: no name and no way | It waits with its home's row while that row says no more; it is nobody's, so it is passed to nobody | `lockedon_property_put` |
| A row that says nothing of it | A mark held or waiting, by the LockedOn number, an email or a phone with a name that fits, or with no name on it and nobody else here | The row counts as marked | `lockedon_flag` |
| The same | A marked LockedOn number, email or phone, under another name, or a person here with no name | They come in closed, and To check asks if it is them. Whose name a number's mark was given for is kept whenever a mark goes on it (`gave`), also when it came by an email or phone and by what was held beside that | `lockedon_flag`, `lockedon_number`, `lockedon_whose`, `lockedon_gave`, `lockedon_ask` |
| The same, with no name | Whoever it is known by has no mark, and what it gives brings to mind another name's | They are asked about, not marked | `lockedon_mark`, `lockedon_would` |
| The same | A mark Tim took off this very person | Nothing: it stays off. If the row also gives an email or phone marked under another name, he is asked | `lockedon_not_for`, `lockedon_off_them` |
| A row naming somebody else | A marked row that waited there | The mark finds its own place first | `lockedon_mark_move` |
| A LockedOn number now under another name | It held a mark | The mark goes to the email or phone it came with; it stays on the number as well when it was given for somebody else too (`gave`) | `lockedon_number_moved`, from `lockedon_feed`, `lockedon_client_put` and `lockedon_property_put` |
| A later row with that LockedOn number in one of the two names | A marked question in two people's names waits on it, and nobody here is them now | Both names are held by what it gave | `lockedon_client_put` |
| A later row with that LockedOn number that gives less | A marked question waits on it, about an email or phone the later row leaves out | It goes on asking. An email or phone given in another's place goes on waiting beside it (`more`), and is held as well. If it can only be one person now (two records were joined, say), they are marked | `lockedon_client_put` |
| The same, and says nothing of a mark | The number's mark was given for another name | That one's email and phone are not held: they are not the marked one's. A row with no name brings its email and phone in the marked name | `lockedon_client_put` |
| The same, with no name | A marked question in a name waits on it | The mark goes on whoever the later row is, and on the one the question names too, when they are here; else it is held for them. When the question said nothing of a mark itself, and the number was marked for one name alone, only that one is marked | `lockedon_mark_done`, `lockedon_mark_others` |
| A LockedOn number now under another name, marked | He left the first name's question out | The new name's mark is a question of its own | `lockedon_client_put` |
| Tim adds somebody, or an email or phone to them, or Undo puts one back | They are marked or being asked about | It is closed with the rest, and opens with the rest when the mark comes off | `lockedon_added` |
| Tim adds somebody, or an email or phone to them, by any page, or Undo puts one back | A mark held by it, in a name that fits | The mark goes on them, and the page says "Added with emails off" with the way to take it off. Under another name nothing happens | `lockedon_added`, `lockedon_look` |
| Tim gives somebody a name, or changes it (`display_name`, `legal_name`, `preferred_name`) | A mark held by an email, phone or LockedOn number of theirs, in the new name | The same. Not when he has taken the mark off them, or said it is not them; what he said of them in the old name holds in the new one, unless that is the marked one's | `lockedon_renamed`, `lockedon_look` |
| Either, while an import or message is running | A mark held, or one just brought | Saved at once, and looked at when that has done its work | `lockedon_look_now`, `lockedon_looks` |
| Tim archives a marked person | The mark | Archived (`archived_at`), and `status` stays do_not_contact, so a letter batch filed after still leaves them out | `lockedon_back` |
| A marked person brought back from the archive | The mark | They come back do not contact. It can be taken off once they are back, not before | `lockedon_back` |
| Tim says who a row is, or Keep just yours | The row, or something kept, is a mark for them | He is told before (`says`, `dnc`) and after (`marked`, `asking`) | `agent_lockedon`, `agent_lockedon_settle` |
| Tim marks somebody himself (`Mark DNC`) | Nothing, or LockedOn's mark already | The same mark, in his name; LockedOn's stays as it is. LockedOn isn't told | `agent_contact_dnc` |
| Tim takes it off | Other rows wait that say the same | Refused until he has been told of them; then off all, or he leaves the mark on | `lockedon_waiting`, `agent_lockedon_lift` |
| The same | A row it came off was a question about somebody else too: two people in one name, or another name on their number | The other one keeps it: marked, when they are here with that email or phone; else held by it, beside whoever else here has it, or a question of its own | `agent_lockedon_lift`, `lockedon_look` |
| The same | The row that marked them marked somebody else too, by another of its ways | That one stays marked, and is known by the email or phone it gave from now on | `agent_lockedon_lift` |
| The same | It is somebody else's too, or came with no name and is on somebody else, or was only met on an email or phone this person never had | It stays for them, and is not this person's any more (`not:` rows, `who`) | `agent_lockedon_lift`, `lockedon_marks_of` |
| Tim records a yes, or opens an address | The mark, or its question, is on them | Refused: the mark wins, and he is told how to take it off | `lockedon_wins` |
| Undo, a delete in LockedOn, or a join | A mark on what goes | It finds its place first, or the Undo is refused. Nobody he has taken it off is marked again by an Undo, and a mark a row was only lent by its LockedOn number (`lent`) goes on nobody else; a join carries it to the one kept, and what he has taken off one of them stays off the one kept | `agent_lockedon_undo`, `lockedon_feed`, `lockedon_carry` |

Fields that hold it: `dnc`; `nm` (whose name, as codes), `any` (it came with none), `m` (which mark brought which name), `by` (what said it, on the person's
own mark row; and what he left out), `left`, `gave` (on a LockedOn number: the names its mark was given for, as codes; `lockedon_gave_rest` is what is left of them without one person, so lifting for one keeps another's, and keeps the email or phone it brought in that name), and on `not:` rows `nm` (names it is
not) or `who` (people it is not).

**Known, and left as they are.** What he says of somebody with no name ("Not them", or taking the mark off) holds once he names them, even with the marked name. After taking off a mark that came in another form of their name (Ana, Anahera), he can be asked once more by that name. A mark with no name, taken off somebody with no name who shares its email, goes with it. An answer about a home's row that gives a marked person's email can mark somebody already being asked about, whose name fits: the page says so after, not before. Somebody waiting in To check under another name than the marked one can still be sent a letter. A record in two people's names that Tim adds, sharing an email or phone with one of them who is marked, is neither marked nor asked about: only one of the two is known to be the marked one. Such a record that LockedOn's mark Somebody who comes from a property file is not looked at, nor when a lead with the same email then joins them: the mark stays held until LockedOn's next word of them. Somebody saved at the very moment another save, import or message holds the lock waits for the next import or message. A mark taken off somebody with no name also comes off a waiting question in another's name that shares their number (he is shown that name first). A name and a yes to emails sent in one call are refused when the name is what marks them (no page sends both). Speed at 3,000 people and 1,300 marks: `tests/pipeline-map-speed.js`, every call under 4 seconds locally, 100 rows a part.
is on is a marked record like any other: somebody added later with one of its two names and its phone is marked. A record in two people's names with another record joined
into it may still be sent a letter, by 103's own rule for joined names (`outreach_person_names`). When a mark waited in two people's names, and he takes it off somebody with no name, it
is taken as his answer for the row. A father and son with one name and one landline are one person to every rule here: both are marked, and he is told both. A mark with
no name and no details at all is nobody's. A yes on a public form is turned back by LockedOn's next message that says do not contact. A mark held by a name alone does not
find somebody again after they have been archived. The feed (`fn/lockedon_feed_handler.ts`) reads one email and one phone from a message; only the file has more.

**A smaller shape, proposed and not built.** Most of the faults found came from one mark being kept in several rows (number, email, phone, details, the
person's own, the waiting row's flag) that must change together. One row per mark, holding every way it was given and the one person it is on, with the waiting row
only pointing at it, would make taking off, moving and joining one change each. It changes how every function here finds a mark, so it is a job of its own.
- A mark with only a name is looked at again at the end of its part, and in each later part of the file (the page sends `marks`, the last 200 names
  nobody had; the answer's `earlier` says what became of each): somebody of that name by then is a question.
- `agent_lead_people_for` gives the email of someone who said no to marketing emails, or whose email LockedOn's mark closed, with `no`: `contact` (do not
  contact), `ask` (LockedOn may mean them) or `emails` (no to marketing emails). First visit shows it beside the address: a no to marketing is not a no to
  an agreement. An address closed any other way (bounced, or closed by itself) stays hidden, as before 107.
- Someone new is never given an email or number someone else has, an archived person included; `why` says whose it is.
- `lockedon_feed(secret, message)`: the service role only (edge function lockedon-feed). The secret is `app_secrets.lockedon_feed`, made by
  this migration. The message's fields are listed in `fn/lockedon_feed_handler.ts`.
- `agent_pipeline(near)`: the property files at Appraisal (no countersigned agreement) or Coming to market (countersigned, not live), with
  each file's next step, its lead's tasks and its last touch, each open lead's key, timing, LockedOn stage and recorded suburbs, the points, the suburbs (Sales library and `suburb_groups`)
  and the address keys on streets (Sales library) that Buyer-safe may name, and the background map's setting (`app_secrets.map_tiles`, JSON:
  `{"url": "https://.../{z}/{x}/{y}...", "attribution": "...", "attribution_url": "https://...", "max_zoom": 18}`; none until the map goes live).
- A join, on either road. `lockedon_carry`, from `person_carry_no`, so whether or not the newer record is put away and on the doubles page too: a mark or
  a question on either is on the one kept, everything there closed, and it can still be taken off. The doubles page moves LockedOn's rows for a home
  or a goal with `lockedon_repoint`. The rest (`lockedon_join`, from `person_join_carry`) when the newer record is put away: LockedOn's rows and questions about it are
  about the one kept; its LockedOn number goes across when the one kept has none; a mark of LockedOn's on either is on the one kept, on every way
  to reach them; and each standing import names the one kept, so Undo takes off there what it had filled on the other. When the newer record is
  still used somewhere else it stays, with its rows, and only the no and the mark go across. An import whose person or home has been joined can't be undone when the import made it. While an import runs, "Same person" says "Busy, try again".
Tests: tests/pipeline-map-rollback.js/.sql (the live practice run reads its nine pieces, one after the other: tests/pipeline-map-practice.sql, -2 to -9, built from it), tests/pipeline-map-race.js,
tests/pipeline-map-random.js (random sequences from fixed seeds, joins, people met, names added later, archives and letter batches included: no mark lost, nobody wrongly marked, nobody left open whose name and email or phone are a marked one's, a marked person all closed), tests/pipeline-map-speed.js.

## 090_sale_wording.sql (Honest wording for sale texts; applied 25 December 2026 as 20261224235918, from commit 6a06e0f)
From onboarding/SALE-WORDING-PLAN.md. A sale is known once it is published, not the moment it sells, so no text or page says otherwise. Two
functions, each word for word from 078 but for the lines marked `-- 090`; no table, column, trigger, policy or grant.
- `report_text_sales`: "Sale published in Roslyn: 12 Sample Street, sold 14 December." or "3 sales published in Roslyn: 12 Sample Street, sold 14
  December; ... and 1 more.", then 078's tail. The date is the row's own `sold_on` (element 3 of `p_sales`); its year is given when it isn't this
  year's in New Zealand. At most 306 plain characters still: two homes, then one, then that one without its date, then only the count and suburb.
- `report_texts_ask`: the heading, line and button, and a new key `note` (the small line: a text can come days or weeks after the sold sign). The
  consent words (`words`) and `call_words` are 078's. The pages use `note`, or the same words of their own when it is missing.
Undo: the pages back first, then the two functions again from 078_text_signup.sql.
Tests: tests/sale-wording-rollback.js/.sql (the live practice run reads tests/sale-wording-practice.sql, built from it; `--all-of-071`, `--all-of-077`,
`--all-of-078` and `--all-of-079` run the older jobs' own tests with 090 on top, local only), tests/text-signup.test.js, sales-report.test.js.

## 089_pale_dots.sql (Pale dots for every suburb sale on the price evidence graph, look 13, December 2026; APPLIED to live 25 December 2026 as 20261225080057)
- `appraisal_snapshot_build` (066's text, body md5 43372a2ceff559e1019a6612ae256cd0) replaced: seals look 13, nothing else. No table, column
  or row changes: the dots are the `suburbSales` rows every copy already holds (`appraisal_suburb_sales`, 039 and 040).
- From look 13 the page draws every other home sold in the suburb in the past year as a small pale dot (a comparable's own sale once, as its
  number), and keeps a numbered dot within 37 days of its true date. A copy sealed at look 12 or below draws exactly as before
  (tests/files/appraisal-core-9f596e8.js and market-core-9f596e8.js).
Tests: tests/pale-dots-rollback.js/.sql (the live practice run reads tests/pale-dots-practice.sql, built from it), tests/appraisal-pale-dots-core.test.js,
tests/appraisal-pale-dots.test.js (the mock seals look 13).

## 091_comparable_adverts.sql (How a comparable was advertised, 24 December 2026; APPLIED to live 25 December 2026 as 20261225080103)
- `market_sales.ad_text` (at most 8,000, '' when none): filed by `sales_file` like the other fields (`field_sources.ad_text`; a batch without it
  changes nothing; an older gathering never wins). Read it with `sale_advert(id)` (internal): Tim's correction first. A correction is about
  the sale (`sale_corrections`, both checks widened; `agent_sale_correct` takes `ad_text`). `sales_library_read` is unchanged and does not return it;
  `agent_sale_get` adds `ad_text` and `raw.ad_text`.
- `agent_sales_import`: an entry holding an advert and otherwise only what names the sale (`sales_advert_only`; a key that is null, empty text or an
  empty list doesn't count), or any entry of a batch with
  `adverts_only: true`, goes through `sales_file_advert`: matched by listing number (062's same-sale rule), else exactly address key, date and
  price as REINZ gave them, one sale only. A number on one sale with exactly another's address, date and price is unmatched and touches neither (an
  earlier sale of the same home apart). Never adds a sale, touches nothing else. Its answer adds `adverts` (how many were put on) and `unmatched` (their
  places in the batch, with the reason in `skipped`).
- `appraisal_comps.ad_hidden` (default false): Tim's tick. `appraisal_snapshot_build` (089's text) never seals a hidden advert and does not
  list it as left out; `agent_appraisal_new_version` (067's text) copies the tick. `agent_comp_from_sale` copies the sale's advert once.
- `dwellhub_link.send_adverts` (default false), set by `agent_dwellhub_adverts(on)` (Tim), given by `agent_dwellhub_status`. On: `dwellhub_current` adds
  `advert` to a sale that has one. Off: what is sent, and each fingerprint, is exactly as before.
Tests: tests/comparable-adverts-rollback.js/.sql (the live practice run reads tests/comparable-adverts-practice.sql, built from it),
tests/comparable-adverts.test.js.
- The monthly Dunedin figures (Part 4 of the appraisals bundle) needed no database change: the run files them through `agent_market_import` (054), which
  already lets a newer gathering replace a month and never an older one. Home's Needs you reads `market_months`. Test: tests/market-behind.test.js.

## 092_appraisal_sharing.sql (Share, update and withdraw a sent appraisal, 24 December 2026; APPLIED to live 25 December 2026 as 20261225080110)
Plan, and the table of who gets what: onboarding/APPRAISAL-SHARING-PLAN.md. Needs 074 (and goes on after 089 and 091). Additive: three
tables, new event kinds and one new `person_links` source; no stored appraisal, seal, agreement or signature is changed by it. It does not
replace `appraisal_snapshot_build`.
- `named_shares`: one person given one thing to read, by name. `kind` ('appraisal'), `subject_id` (the appraisal's chain), `copies` (the exact
  sealed copies), who they are, `shared_by_email`/`_name` (the seller whose access it follows), `made_by`, `expires_at` (midnight here after the
  30th day; moves later only when a newer copy is added to a live share), `stopped_at`/`_by`, `filed_at` (in People). Tim reads; only functions write; never deleted.
- `appraisal_withdrawals`: `chain_id`, `up_to_version`, `reason`, `message` (what they read), `private_note` (Tim only), `agreements` (taken
  back), `held` (the figures taken out of Questions before we meet). Never changed or deleted.
- `appraisal_share_mail`: one email to one person (`share`, `share_note`, `updated`, `change`, `withdrawn`): queued, sending, sent or failed.
  `body` is what was typed (the note, or the changes asked for), `by_name` who shared it this time.
- `appraisal_events.kind` adds shared, share_stopped, change_asked, withdrawn; a shared person's opened, change_asked and update_asked rows
  carry `share_id`, `name`, `as`, `by` in `detail`. `person_links.source` adds named_share.
- Internal, callable by nobody: `appraisal_owner_ok(snapshot, email)` (037's rule for any email), `appraisal_withdrawn`, `appraisal_signed_ok`
  (the one exception after a withdrawal: their own signature on this property's agreement whose config.apprUrl is that version's permanent
  link, made before that version was withdrawn), `appraisal_share_of`, `named_share_opens` (the newest version a person can open now, and until when), `appraisal_reader_ok` (seller, exception or live share: reading only), `share_until`, `share_hold`,
  `named_share_file`, `named_share_make`. `appraisal_vendor_ok` stays the one gate for everything a seller can do, and is closed by a withdrawal.
- Sellers and shared persons: `vendor_appraisal_share`, `vendor_appraisal_shares`, `appraisal_share_stop` (Tim too),
  `vendor_appraisal_change_ask`, `share_mail_mine`. Tim: `agent_appraisal_share`, `agent_appraisal_withdraw`, `agent_named_shares_file`,
  `agent_appraisal_shares_open` (what each live share opens now), `agent_share_mail_unstick`. The notify function (service role): `share_mail_take`, `share_mail_done`.
- Replaced, same arguments and grants, lines marked 092: `appraisal_vendor_ok` (037), `agreement_appr_link_ok` (037: never a withdrawn
  version), `vendor_appraisals_mine` (037), `vendor_appraisal_read` (074: `role`, `earlier`, `shared`, or the withdrawn notice),
  `appraisal_vendor_can_read` (037), `vendor_appraisal_doc_open` (049), `vendor_doc_opens_mine` and `appraisal_doc_opens_claim` (051),
  `vendor_appraisal_ask_update` (074), `agent_appraisal_send` (074: `whatChanged`, sealed as `content.whats_changed`; `shares`).
- Replaced too: `claim_my_agreements` (never claims a draft), `require_open` (now volatile: holds the agreement's row and looks at its status
  again; everything a seller changes on an agreement starts with it), `vendor_sign` (006), `agent_sign_in_person` (007: refused if it was taken
  back while waiting) and `vendor_appraisal_proceed` (037: takes `share_hold`, then checks access again). Lock order: `share_hold` of the
  appraisal, the seller's own hold, then rows; an agreement before its people.
- Edge functions: notify (`ap_share_mail`, and `ap_event` for the new kinds). repo-link asks `appraisal_vendor_can_read`, so it needs no change.
Tests: tests/appraisal-sharing-rollback.js/.sql (the live practice run reads tests/appraisal-sharing-practice.sql, built from it),
tests/appraisal-sharing-chain.sh and -standin.sql (local only), tests/appraisal-sharing-race.js, tests/appraisal-sharing.test.js,
tests/appraisal-share-notify-fn.test.js.

## 095 Data care, bundle A (APPLIED as 20261225090414)
No new table or column. `DATA-CARE-PLAN.md` is the brief, with how to undo it.
- ONE SPELLING PER SUBURB: `report_suburb` (068) is the only rule ("St Clair", "St. Clair" and "Saint Clair" are all "Saint Clair"). Triggers
  `market_sales_one_spelling` and `suburb_groups_one_spelling` store it so, whoever writes. Any new function that finds a sale by its
  suburb compares `lower(report_suburb(...))` on both sides. `ap_suburb_name` is not that rule (it only tidies spaces) and stays as it is:
  the generated `addr_key` leans on it. "Mount" and "Mt" are not folded, only reported.
- `agent_sales_suburb_names(p_since)` (is_agent): `{since, lookalikes: [[{name, sales}]], new_names: [{name, sales}]}`, for the update's message.
- `agent_sales_import`: a sale may carry `sale_id` (which stored sale it is: REINZ may then move its date), `blanks_only` (fill what is empty,
  change nothing) and `looked` (`bathrooms`, `photos`: REINZ has none, kept in `field_sources.looked`). The batch may carry `dry_run: true`: the same
  work, undone before it answers. Each outcome has `fields` (`[{field, from, to, corrected}]`) and, when skipped, `why`. A held sale's address
  and suburb never change here, its id and `created_at` stay when its date moves (so a sale text never counts it as new), and Tim's
  corrections move with it. Skipped, never filed as new: "That sale isn't stored", "The sale_id isn't a stored sale's id", "That sale is in this
  batch twice", "Another sale of that home is already held on that date, so nothing was changed on this one", "Two sales of that home are held on
  the old date, with your corrections on it, so nothing was changed on this one".
- `agent_sales_gaps(p_limit default 200)` (is_agent): `{left: {sales, bathrooms, photos}, months, sales: [{id, address, suburb, sold_on, price, needs}]}`,
  newest first: homes with no bathroom count, any sale with no photos, less what was looked at.
- `agent_sales_run_start`: `from_month` is the earlier of last month and the last month a finished update reached, so failed updates leave no gap. (129: three months back, not last month.)
- `agent_appraisal_send` refuses an advertisement (the sealed `home` section's `ad`) that holds `{{reach}}`, in the page's own words.
- `appraisal_media_library_once`: a unique index on (`comp_id`, `file_name`) for a Sales library photo's name (`reinz_<number>_<hex>.jpg`) only. The
  refusal is code 23505, `duplicate key value violates unique constraint "appraisal_media_library_once"`; the page reads the index's name
  (`cmpThere`) as "already there".
Tests: tests/data-care-build.sh (makes the local copy), data-care-rollback.js/.sql (the practice run on live reads data-care-practice.sql, built
from it: rebuild it after any change to 095), data-care-race.js, data-care-undo.js and data-care-undo-check.js, data-care.test.js.

## 096 Removing a property file that has guff on it (APPLIED as 20261225090425)
No new table or column. `DATA-CARE-PLAN.md`, Part 3, is the brief. A removed file is hidden, never wiped (058's `record_shelf`, 30 days).
- `property_doc_block(document)`: '' when a document or photo is Tim's own and nobody else has seen it, or why it keeps the file. His own:
  `created_by` is one of `agents` and so is the "added" line of its history. Never shared (now or ever), never exported since, not `generated`,
  not a formal paper by kind or by name, not used by a form, an offer, a sent appraisal or a listing. If it can't be told, it keeps the file.
- `property_remove_block(property)` (replaced, from 058): documents ask the function above, and only the kinds of history named in it
  (`filed_as_different`; `timeline_stage` by an agent with no agreement) are let go. Any other kind, or a new one, keeps the file. Also checked now: a
  client's timeline comment, a client's answers, and what a client did on an appraisal. Every reason names the thing, with its date. A
  JOB THAT ADDS A TABLE a client can write to, or a new kind of history that is only Tim's own, adds its line here.
- `property_goes_with(property)`: `{goes: [{key, n, text, short, names}], touches, goals, reports, seen}`. Touches are never in `goes`. `buyer_plan_there(property)`: a
  buyer plan (085) with something in it, counted here and held to its home by a join (097). `reports`: its area reports (086) with a link, which stay.
- `agent_property_removable(property)` (is_agent): `{ok, removed, why}`, and the list when ok.
- `agent_property_remove(property, seen)` (is_agent): what the page calls. If anything was added or taken away since `seen`, nothing changes and it
  answers `{state: 'changed', now}`. `agent_property_shelve(property, 'remove')` still works for a page left open and keeps the list as `kept.went`.
- `pd_agent_not_removed`: a restrictive read policy on `property_documents`, so a removed file's documents and photos are off every page.
Tests: tests/data-care-build.sh (the local copy, `dj_tpl`), data-care-2-rollback.js 096 (remove-file-rollback.sql; `--applied` for one that has it),
remove-file-practice.sql (the run for live, built from it: rebuild it after any change to 096), data-care-2-undo.js and data-care-2-undo-check.js,
remove-file.test.js, removals.test.js.

## 097 The check for doubles (APPLIED as 20261225090434)
`DATA-CARE-PLAN.md`, Part 4, is the brief. The same person, home or goal on record twice: found, shown side by side, joined only when Tim says.
- `doubles_told_apart` (new table: `kind` person, home or goal, `a` < `b`, `told_at`, `told_by`): pairs Tim said to leave as two. Agent read only;
  written only by `agent_double_tell`. No keys to the three tables, so nothing about removing a record changes.
- `leads.joined` (new column, jsonb `{to, at, by, moved}`), and `closed_reason` may now be `joined`. A joined goal can't be reopened.
- `double_known(kind)`: EVERY column that names a person (25 keys), a home (51) or a goal (7), and what a join does with it: `moves`, `stays` or
  `stops` (that record must be the one kept). A JOB THAT ADDS A KEY to `crm_contacts`, `properties` or `leads` adds its line here:
  `double_strangers` finds any key not on the list and a record it names can't be the one that goes, so a new table is never lost by a join.
- `doubles_pairs()`: people with the same number or email, or the same name at the same home; homes at the same address, or the same street and
  number when one has no suburb (never two filed as different); open goals of one kind for one person at one home, or both looking to buy.
- `agent_doubles()`: the list and those told apart. `agent_double_get(kind, a, b)`: what is on each, what a join would move, what stays, the emails
  on the one kept, `stop` when neither may go, and `seen`, a mark of every row a join would touch.
- `agent_person_double_join`, `agent_home_double_join`, `agent_goal_double_join (keep, go, seen)`: lock both, check the mark again, then join in one
  go; `{state: joined | changed | gone}`. The person goes to the archive (`custom.joined_to`, 063's words), the home to Removed
  (`record_shelf.kept.joined_to`, `joined_address`, `joined`), the goal closes. Nothing is wiped and nothing is sent.
- Signed and sealed records are never written to: an agreement sent or signed, an ID check, a sign-in, an offer or anything a client was sent makes
  that one the one to keep, and two such records can't be joined.
- `guard_property_document` and `log_property_document` (from 063): a document may change home only inside a join (`app.home_join`, set only there), its
  history line says from where to where, and a new one for a joined file is refused in words. `agent_property_shelve` (from 096) won't bring back a
  joined file; `agent_lead_reopen` (from 061) won't reopen a joined goal; `lead_person_join` (from 063) shares its tail with the new join.
- Needs 083: `agent_person_double_join` takes its `person-same` lock before any row and calls `person_carry_no` once, so a no to emails follows the
  one rule, linked or not. A "This name looks like more than one person" question stays open on the person kept, asking about nobody else.
- PUTTING 097 BACK after an undo, once later jobs are live, brings back its own text of six functions they changed. Straight after it, in this order:
  082's `guard_property_document`, 098's `double_side` and `double_plan`, 099's section 7b (the three joins), 101's `person_join_take` and `agent_person_link_resolve` and, once 103 is live, 103's "joining,
  replaced" part (not tried). Tried locally, before 103: then every
  function, trigger, check and policy is as it was. The undo steps are in DATA-CARE-PLAN.md, "Migration 097".
Tests: data-care-2-rollback.js 097 (doubles-rollback.sql), doubles-practice.sql (the run for live, built from it; needs 096 on first), doubles-race.js,
data-care-2-undo.js and data-care-2-undo-check.js, doubles.test.js.

## 098 (provisional number, built 24 December 2026, NOT applied): Your campaign (CAMPAIGN-PAGE-PLAN.md, job 2c)

One new table, for the calendar link's key. Goes on after 092, 095, 096 and 097. Rollback test `tests/campaign-rollback.js` (+ `.sql`; output kept as `tests/campaign-practice.sql`), on the local copy `tests/campaign-build.sh` makes. `property_goes_with` (096) names a marketing package too, and so do 097's `double_side` and `double_plan`, through `campaign_package_there(property)`. When 097's join brings a person to a home, `campaign_person_off` notes the arrival on that home's open timeline, so an earlier owner's shot list stays held from them.

- `qa_answers.value.comment` (source `appraisal_priorities`): a short comment beside an answer, up to 500 letters; a comment alone counts as an answer.
- `property_timelines.campaign_package` (jsonb {pkg, band, items, extras [{name, price}], quoted, override}; the agreement's own campaign shape),
  `campaign_shared_at`, `campaign_shared_by`, `campaign_buyers_ok_at`, `campaign_undo` (jsonb {id, part, before, after}: the timeline before the last
  pick, for `agent_campaign_part_undo`) and `campaign_owner_new` (jsonb {property_people id: {name, email, owner, came}}, times only; `came` is when 097's join brought them here: when that row's name
  and its email were each given to someone else, and when a helper was made an owner): one set for each round of owners. `timeline_state` leaves
  all six out, so an Undo isn't spoiled; `timeline_json` leaves `campaign_undo` and `campaign_owner_new` out. The campaign's functions never touch `removed_batch`.
- `qa_answers.first_at`: when an answer was first given (default now(); null on answers from before 098). The ten minutes run from it.
- `timeline_segment_put` (075) now puts its steps in by `timeline_segment_steps`: a template gives this time round all its steps, once
  each, for the timeline's Templates sheet, whole-home templates and Clear all steps too. A step is here already when it carries its stage's `time_round`
  and is the same one (stage, words and day; or, changed since, its place in the template; or left ticked, changed or hidden by a template that has come
  off). A step he hid never comes back. The pages say how many were there already. No date is compared. A template that is on already gives a stage that has started again its steps; otherwise 0, as before.
- `timeline_stages.time_round`, `timeline_steps.time_round` (smallint, null: the first): which time round of the stage. Not the round of owners (`cycle`).
  It goes up for a whole group: 1 and 2; 3; 4, 5 and 6 (a campaign); 7 and 8 (an offer); 9. Trigger `timeline_round_moved` (`property_timelines`,
  after a move back): what it goes back over that it had been in before today; back to 5 or 6 is the same campaign; 7 and 8 always when the offer fell
  over. `timeline_round_open` (as a template goes on): the campaign's end gone by with the home still at 5, or a stage's new start after `ran_to`.
  Steps not ticked and not changed go along. Trigger `timeline_round_day` (`timeline_steps`): so does one given a new day.
  `timeline_stages.ran_to` (date): the last day the bar had been running to before its dates moved (trigger `timeline_round_dates`; not for one that only
  started today); `infinity`: the next campaign has its steps and waits for its dates (moved back, it has run once one of its steps On the market is ticked). `round_was` (jsonb array, both tables): what these were before the dates last moved, so dates put back by
  the page's Undo leave no trace. `timeline_state` has them only where set, so an "Offer fell over" kept from before 098 still matches; `timeline_json`
  leaves them out. Homes that moved back before 098 are read from `property_events` (`timeline_stage`), once, by the migration.
- `timeline_templates.part`: prep, photos, market, settle or null: which picker on Your campaign offers it. Eleven segments added
  (updated_by `your campaign`): light_tidy, declutter_style, repairs_first, day_shoot, twilight, drone_3d, deadline_4wk, negotiation,
  section_campaign, settlement_4wk, settlement_long.
- `appraisal_events.kind` gains `answer_changed`: actor the seller, detail {version, key, question}, never the answer. A first answer, or
  finishing it off within ten minutes of first giving it, is not a change. `appraisal_event_mine` refuses this kind. `notified_at` is set by `appraisal_changes_claim(p_snapshot, p_actor)` (service role
  only), ten minutes after the first; `appraisal_doc_opens_due()` names those people too, so 052's job carries both.
- Tim: `agent_campaign_part(p_timeline, p_part, p_key)`, `agent_campaign_part_undo(p_timeline, p_pick)` (p_pick: `undo` from the
  pick's own answer, so one device never takes back another's; exact, or refused once anything has changed),
  `agent_campaign_package(p_timeline, p_package, p_was)` (p_was: the package as the screen last had it; `{ok:false, stale:true, package}` when another
  device has saved a different one since), `agent_campaign_buyers_ok(p_timeline, p_on)`, `agent_campaign_calendar_told(p_timeline)`, `agent_campaign_share(p_timeline, p_on)`,
  `agent_campaign_show(p_property)`, `agent_timeline_template_part(p_key, p_part)`. Sellers: `vendor_campaign_read(p_property)` (this round's
  sellers, only while shared), `vendor_timelines_mine` (now with `campaign`), `vendor_priorities_read` (now with `places`, `shared` and `campaign`).
  Both campaign reads answer from `campaign_seller_view`: the seller's timeline, the shot list and the package's items, never a price, the band,
  a Trade Me line's own id (it comes as `tm`) or an extra whose name reads like a price (`campaign_extra_priced`: a money sign or word, or any number that isn't
  plainly a count, size, length of time or date; a year only straight after its month or season; the names it is tested on are in `tests/campaign-extras-cases.js`). The shot list is empty while
  `campaign_buyers_before` says the buyer plan (085, one for each property) was started with earlier owners and Tim hasn't said it is right for
  these: before this round began, or none of today's owners (role owner, never a contact) was an owner then. A row whose name and email have both
  been given to someone else since is a new owner; a slip put right (`campaign_same_or_slip`), or a middle name added or left out, is not (`campaign_same_owner`: in a trust's or company's name every word has to match, and any numbers always do). `agent_campaign_show` adds `tim` (buyers_before, buyers_ok, shots_held, extras_held, link_off_at), for his own page only.
- `campaign_calendars` (timeline_id key, key unique, made_at, off_at): the calendar link's key (plan section 5), 43 URL-safe characters from 256 random
  bits (`offer_token`). The key itself, not its hash, because Tim and the sellers must be able to copy the link again. RLS on, no policies,
  nothing granted to anyone, the service role included. `agent_campaign_share` makes it on sharing and deletes it when sharing stops;
  `agent_campaign_calendar_new(p_timeline)` replaces it (event `campaign_calendar_new`, never the key). Both campaign reads give it as `calendar`, null
  unless shared. `campaign_calendar_read(p_key)` (service role only) gives exactly `timeline_seller_view`, or null for anything that isn't the
  live key of an open, shared timeline.
- Trigger `campaign_person_off` on `property_people` (after delete, or update of role, email, legal_name, property_id): someone set aside, deleted or
  replaced changes the key at once and sets `off_at` (event `campaign_calendar_new` with why `owner_off`), and clears `campaign_buyers_ok_at`. It also keeps
  `campaign_owner_new`. Its own
  errors go to `shared_record_log`, so it never stops a countersigning. `agent_timelines_brief` gives `link_off_at` for Tim's Home.
  Our code never logs the key; Supabase's own request logs may hold the address asked for.
- Edge function `campaign-calendar` (`fn/campaign_calendar.ts`, handler and `tests/campaign-calendar-fn.test.js`): GET or HEAD
  `/campaign-calendar/<key>.ics`, deployed with the gateway's sign-in check OFF. The calendar is written by `TLC.calItems` and `TLC.ics` (`src/timeline-core.js`).
- `appraisal_snapshot_build` (091's text) seals look 14, and the closing panel's earlier standard button as "Let's plan your campaign".
- Email: `fn/notify.ts` (`appraisal_notify_handler.ts`) claims changed answers in the same five-minute sweep (`appraisal_changes_claim`): deploy it after the migration.

## Portal security (P3; migration 100_portal_security.sql, a provisional number, built 25 December 2026, NOT applied to live yet)
Undo: 100_portal_security_undo.sql (is_agent() word for word as before, and the grants). No new table, column, policy or trigger.
- `is_agent()`: the token's email is in `agents` AND (the token's `aal` is `aal2` OR this user has no verified row in `auth.mfa_factors`).
  Same signature, language, stability, search_path, owner and grants. With no code set up nothing changes. Once Tim's code is set up, a
  sign-in that has not given it reads nothing of his and every agent function answers "Agent only". A token with an email and no user id
  (practice blocks) counts as having no code. Unverified factors don't count. Everything that decides "is this Tim" goes through this
  function (row policies, storage rules, agent functions, edge functions with the caller's own token, the Quiet List, the wellbeing app).
- Internal helpers of the Quiet List, called only from inside other functions: `ql_early_ok`, `ql_is_owner`, `ql_member_sees`,
  `ql_share_json`, `ql_qualifies`, `ql_listing_ref` now carry execute for service_role (and the owner) only. The functions a page, a
  policy, an edge function or the GitHub Action calls keep theirs.
- The page: src/lock-core.js (the lock, pure logic and the cover; the code form), the "portal security (100)" section of src/app.js,
  quiet/ql.js. The PIN's salted hash, the fingerprint's public key and the last-touched time are in the browser only (`mreLock*`).
Tests: tests/portal-security-rollback.js/.sql with portal-security-standin.sql (stand-in only; `timing` prints the speed of a large read
before and after), tests/lock-basics.test.js, lock-signing-out.test.js, sign-in-code.test.js (shared: portal-security-rig.js), and the lock on a
purchaser's turn in offers-portal.test.js.

## 112_small_bundle.sql (Save my contact, the reminder's words, "Same person" keeps "I've connected"; built 28 December 2026, NOT applied; SMALL-BUNDLE-PLAN.md)
- `site_profile` gains `role`, `company`, `office` (the office address's one home), `website`, `facebook` (the page's name): text, not null, default '', with
  length checks. `agent_site_profile_save(p)` saves them, and leaves alone any that `p` doesn't name (a page from before 112).
- `contact_card_public()` (service role only): what the `contact-card` function puts on the card, with off meaning off as in `site_profile_public()`, which
  is unchanged; null when there is no name, or neither a phone nor an email. `site_card_line(text)`: one tidy line of text. `report_look()` gives
  `contact.card` = `{role, company, office: bool, whatsapp: bool}`, or null.
- `double_plan`: a sales report reminder on the goal that goes is said to be ticked off. `lead_person_join`: the higher relationship and the earlier
  `contact_since` go to the one kept, and their other goals' `connected_at` follow. `person_join_take`: the kept one's goals are held in the "met" part too.

## 113_autosave.sql (saving as you type; built 28 December 2026, NOT applied; AUTOSAVE-PLAN.md). Undo: 113_autosave_undo.sql
Only new things, and one line added to 097's `double_known`: `crm_keep_visits.contact_id` 'stays', so an open visit never stops two people being joined.
- `crm_keep_visits`: a person's page being typed on, one row for each `(contact_id, visit, what)`, with the words before the visit and as last left. RLS on, no
  policies, no foreign key (Tell Claude's Undo reads every row that points at a person). A row goes once its one line is in `crm_contact_changes`:
  as he leaves, or, cut short for more than half an hour, at the end of the next `agent_person_keep` or `agent_person_keep_done` for anyone (`keep_visits_old`). Within the half hour another device or a page opened again carries it on (`keep_visits_end`).
- `agent_lead_keep(p_id, p, p_was)`, `agent_person_keep(p_contact, p, p_was, p_visit)`, `agent_person_keep_done(p_contact, p_visit)`, `agent_profile_keep(...)`: some boxes, each with
  what it held when he began. Answers `{ok: true, now}` or `{ok: false, stale: {box: its words}}`, and then nothing is written.
- `agent_appraisal_keep`, `agent_appraisal_template_keep`, `agent_agreement_keep`: the whole draft, with the `updated_at` last seen; `{ok: false, moved: true}` when it has
  changed since. Refused once sent, signed, or with a lawyer. All seven check `is_agent()`; the `keep_...` helpers can't be called from outside.

## 114 (provisional number, built 28 December 2026, NOT applied): one search bar (SEARCH-PLAN.md)
Additive and read only: five `stable` or `immutable` functions, no table, index, trigger or policy, and nothing already here replaced. Undo: tests/search-undo.sql.
- `agent_search(p_q text, p_opts jsonb default '{}')`: Tim only (`is_agent()` first), granted to authenticated. `p_opts` is `{person: id}` or `{home: id}` for only
  that one. Answers `{q, only, total: {h, p, o}, found: [{k, id, name, sub, stage, to, top, n, lines: [{k, a, w, at, to, private, t}]}]}`, and when it searches
  everything `people: {n, rows}` (lawyers and agents) and `also: {letters, sales}` (counts). Plain text: the page escapes and marks it (src/search-core.js, src/search-ui.js).
- `search_rows()` is the only thing that reads his records for it, so what it doesn't name can't be found: a new table with words in it goes there, with a planted
  word in tests/search-rollback.sql. `search_words`, `search_walk` (an appraisal's words, by an allow-list of names) and `search_snip` help it. Nobody may call these four.
- Tests: tests/search-build.sh (the local copy, se_tpl), search-rollback.js and .sql (builds search-practice.sql, which undoes itself), search-seed.sql (timing), search-core.test.js, search.test.js.

## 115_professionals.sql (Professionals: starred lawyers, agents' details, recommended trades; built 28 December 2026, NOT applied; after 112 and 114; PROFESSIONALS-PLAN.md)
Four new tables, each with row security on, read by the agent only and written only through the functions below. No stored row changes.
- `professionals`: one row a person (`contact_id`), exactly one of `lawyer_id`, `licensee_id` or `trades`; `why`, `starred_at`, `position`, `firm_seen`, `gone_seen`. The table refuses a star on an agent.
- `licensee_details`: an agent's work `phone` and `email` with `page_url`, `read_on` and the agency they were at then; `own_phone` and `own_email` are what Tim typed, and win.
- `lawyer_area_ideas`: specialities read on a firm's website, waiting for his tick. `professional_sites`: whose terms were read and what they said; starts with the sites that say no.
- For the page, Tim only: `agent_professionals()`, `agent_professional(contact)`, `agent_professional_make(kind, register, p)`, `agent_professional_save(contact, p)` (gives `before`; Undo is
  `{undo: before}`), `agent_professional_order(contacts)`, `agent_trade_rename(from, to)`, `agent_details_set(licensee, p)`, `agent_area_idea(id, yes)`. For loading: `agent_details_file(p)`,
  `agent_area_ideas_file(p)`, `agent_professional_site(site, ok, read_on, note)`.
- Changed in place: `person_join_carry`, `double_known`, `double_plan` (one line each, so a join takes the star and trades along) and `search_rows`, `agent_search` (one result for a professional).
- Tests: professionals-build.sh (pro_tpl), professionals-rollback.js, professionals-race.js, professionals-undo.sql and -undo-check.sh, pros-core, professionals and professionals-signal.

## 116 (holding number, built 28 December 2026, NOT applied): Diary entries stay open until Tim seals them (DIARY-PLAN.md, "Sealing by hand")
- `crm_communications` gains `sealed_at`, `sealed_by` (both or neither), `edited_at`, `edited_visit`. Null `sealed_at` is open. Rows already there stay open.
- `diary_earlier`: what an entry said before, one row each time a visit takes over from another (a visit has several when two devices take turns), and before a wording an account was written on is changed. RLS on, Tim reads, only `agent_diary_edit` writes, never changed or deleted.
- `guard_diary_entry` (109's trigger, replaced) lets through: 101's two meeting notes; sealing, once; and while open, new words, how or when, only from the visit
  that changed it last, or with an exact copy of the wording being replaced already in `diary_earlier`; and, never sealed, being deleted or put back with nothing else changed. Never unsealed, never dropped, whoever writes.
- `agent_diary_edit(p_id, p, p_was, p_visit)`: boxes `words`, `how`, `day`, `time`, each with what it held: `{ok: true, now, entry}`, or `{ok: false, stale}` and nothing
  written. Moves "last in touch" on its people when it came from this entry. `agent_diary_seal(p_items [{id, seen}])`: `{sealed, changed}`.
- `agent_diary_seal_offers(p_home)`: sold or settled files with open entries. `agent_diary_seal_later(p_home)`: "Not now", a `property_events` row of kind
  `diary_seal_later` (no from or to, so the stage history leaves it out).
- Replaced as well: `diary_basis` (the same print unless changed since), `diary_json` (sealed_at, edited_at, editable, homes, to_seal, seen, earlier), `agent_diary_list`
  (filter `open`), `agent_diary_account_approve` (its sentence), `diary_ai_inputs` (no deleted corrections). It stops if any of the six isn't 109's. `search_rows` (114, 115) gets one
  condition put into it as it stands, `agent_area_report_sent` (109) one sum changed the same way (undoing a send works out "last in touch" from the entries). Nobody may call `diary_seen`, `diary_boxes`, `diary_open_count`, `diary_under`, `diary_last_touch`, `diary_link_back`, `diary_touches`.
- Deleting: `removed_at`, `removed_by`, `removed_kept` ({links, names, tags, step}) on `crm_communications`, all or none, never with `sealed_at`.
  `agent_diary_delete(p_id, p_seen)`: `{deleted, changed, entry}`; `changed` when it isn't as he saw it, and nothing is done. Takes its open corrections with it (the
  same `removed_at`), its links, and its `crm_tasks` row while still to do and as written. `agent_diary_put_back(p_id)`: `{back, entry}`; follows a person, home or lead
  joined to another since, and keeps the name of one gone for good. `diary_not_removed` (before insert on the entry's links, answers, accounts, private notes, tag
  changes, earlier wordings and corrections) refuses anything new on a deleted one. `diary_under(entry)`: its corrections, less the deleted. `agent_diary_list`
  gains the filter `deleted` and the count `deleted`; `diary_json` gains `deleted_at`, `deletable`, and `seen` on each correction.

## 117_tenure.sql (tenure in the comparison; built 28 December 2026, NOT applied). Undo: 117_tenure_undo.sql; read its top first, it stops once a look 15 copy has been sent
- `market_sales`, `for_sale_homes`, `appraisal_comps` gain `tenure` (Freehold, Leasehold, Cross-lease, Unit title, Company share) and `tenure_source` (`linz` or `tim`): both or neither.
  Null is not known. The sellers' own home keeps its tenure where it was: the property profile's `title_type`.
- `agent_comp_tenure(p_comp, p_tenure, p_source default 'tim', p_address, p_suburb)` answers `{id, tenure, tenure_source, compare_ticked, kept, unticked_on}`. `linz` never replaces `tim`, and is
  left out when the address it was read for isn't the comparable's. His tap also reaches the same home on his other unsent appraisals, unless he tapped a different one there. Refused once sent.
- It is kept with the home (`tenure_give`): the linked sale or home for sale, the sale that home was sold as, and any other with the same address (`tenure_same_home`, by
  `tenure_key`: `sales_addr_key` where it is plainly one home, else word for word). `tenure_known` reads it back, Tim's word first.
- `appraisal_comps_c_tenure` (after the library's a_ and b_ triggers): a comparable that is new, or whose link or address changed, takes what is known; new, or with its link changed, it
  gives what it has. Ticked wording that mentions how a home is owned is unticked when the tenure known for this home changes or is let go. `market_sales_tenure`, `for_sale_homes_s_tenure` and this one let a `linz` tenure go when the
  address changes. Nobody may call these six from outside.
- Replaced, one or two lines each: `ap_subject` (lets `tenure` through, one of the five only), `agent_appraisal_new_version` (carries both), `appraisal_snapshot_build` (seals `tenure`, never
  `tenure_source`; look 15). It stops if any of the three isn't the text it was written against.
- The look-up: `property-lookup` with `{mode: 'tenure', address}`. It saves nothing and answers `found` only when every title there says the same and the address is matched exactly.
- Tests: tests/tenure-rollback.sql and .js (builds tenure-practice.sql, which undoes itself), tenure-core.test.js, tenure.test.js.

## 118: the sellers' marketing plan on their appraisal (look 16)

No new table. `site_profile.example_pictures` (jsonb, `{kind: {path, at}}`) is Tim's one set of example pictures, files in `site-public/about/example-<kind>-<random>`; `agent_example_picture(kind, path)` adds one or takes it off (path null). At Send the page makes a copy in the appraisal's own `site/` folder and `appraisal_snapshot_build` seals `examples: {kind: path}` beside `look: 16`.

`appraisal_vendor_plans.plan` may now also hold `base` (the plan it started from), `prep` (work from "Before you sell" in that copy) and, on Tim's only, `quoted`. Tim's settled plan is a row with the email `from-tim`. `appraisal_plan_clean` rebuilds every plan from the keys it may hold.

- `vendor_appraisal_plan_save(snapshot, plan)`: a seller's own list. `plan.was` is the id of the list the page had read: a newer one gives `{stale: true}` and nothing is saved. The same list again gives the one that is there. Refused once an agreement for this round of owners has gone to be signed (`appraisal_plan_closed`).
- `vendor_appraisal_plan(snapshot)`: a seller's own list, the settled one, their ids and times, and `closed`. Owners only; never another owner's list.
- `agent_appraisal_plan_settle(snapshot, plan, seen, package, package_was, checked)`: keeps the settled plan and writes the same thing to the home's marketing package (`agent_campaign_package`). `{ok: false, stale: 'plans' | 'package'}` when something is newer than he saw. Refused for an appraisal sent before this round of owners.

Undo: `118_seller_plans_undo.sql`, before 117's. Practice run: `tests/seller-plans-practice.sql`.

## 121_people_timelines.sql (Leads, Timeline, one row a person; built 30 December 2026, NOT applied; after 120; LEADS-CHART-PLAN.md)

No table, no column, no change to anything there. One read, `agent_lead_tracks()` (Tim only): `{today, leads: {<lead id>: {stage, stage_at, touches: [[day, channel]], connected, target, target_on, words, words_on, warm_on}}}` for every open selling goal, what is not known left out, days New Zealand's. Which diary entries are a goal's follows `agent_home_ties` (108), so the days can differ from `last_touch` on a tile; the file's own comment says how. The four steps (New, Reaching out, In touch, Timing given) are worked out on the page (`src/people-time-core.js`) and never stored. A target date has no change log, so `target_on` is the day its timeline was made.

Undo: `121_people_timelines_undo.sql`. Practice run: `tests/people-time-practice.sql`, which undoes itself. Without 121 the page doesn't offer People and Timeline is as 108 left it.

## 122_quick_listing.sql (the quick listing; built 30 December 2026, NOT applied; needs 120, nothing from 121). Undo: 122_quick_listing_undo.sql, which stops once a basic appraisal has been sent
No new table, and no stored row changes. QUICK-LISTING-PLAN.md, part A.
- `agent_quick_list(p_key, p_property, p_address, p_different, p_people [{legal_name, pref_name, email, phone}])` answers `{property_id, agreement_id, appraisal_id, appraisal_sent}`, everything or
  nothing. Tim only. The same key gives the same answer (it is kept on the agreement's own `created` or `quick_list` event, `detail.key` and `detail.answer`). It locks the draft agreement, its people, then the home (the order autosave and signing use), and looks again once all are held. A new home goes through
  `agent_appraisal_create`, so its rules about an address already on file hold here too. This round's unsigned draft agreement is used as it is: nobody twice, an empty email filled, a different one
  refused, and another name with an email somebody there has refused too ("... is already on this agreement with that email. Check the owners"), both with `agreement <id>` as the detail. One sent, parked, signed or countersigned is refused, with `agreement <id>` as the error's detail. `appraisal_sent` is `{snapshot_id, chain_id, version, sent_at}` when the newest one sent is
  still valid, not withdrawn and not put away: then no new appraisal is made. It never sets the four questions, `titleOk`, `guide`, `acks` or the legal choice.
- `agreements.config.quick` is `{v: 1, appraisal}`; `config.apprHow` (`printed`, `relab`, `reinz`, `other`) is how they got an appraisal that wasn't given from here.
- `appraisal_views.setup.basic` (true) marks a basic appraisal, `setup.inspected` (`person` or `video`) and `setup.noSales` (why there are no comparable sales) go with it.
  `appraisal_views_basic` refuses to send one that doesn't say how the home was inspected, or shows neither a sold home nor why there are none. It reads the sections about to be sealed, so the two sentences
  ("Inspected in person." and "Inspected by video link.") are the same here and in appraisal-core.js. On insert (an updated version, copied by `agent_appraisal_new_version`) it takes `inspected` and those words out: he says it again.
- `appraisal_snapshot_build`: a basic appraisal is sealed with no closing panel (one condition; still look 18).
- `vendor_set_legal`, both `vendor_send_to_lawyer` and `vendor_upsert_person` have one more refusal each: once anyone has signed this agreement, a different legal advice answer (the same again is accepted), a send to a lawyer, and a new or changed person are refused. Put in
  against a fingerprint of the text they were written for; the undo takes them out the same way. `agent_set_legal` and `agent_send_to_lawyer` are as they were.
- Tests: tests/quick-listing-rollback.js and .sql (builds quick-listing-practice.sql, which undoes itself), quick-listing-race.js, quick-core.test.js, quick-listing.test.js, quick-listing-paths.test.js, quick-listing-review.test.js (the full pages' signed copy against the short ones').

## 123_doc_signer.sql (Doc signer, parts B1 and B2; built 30 and 31 December 2026, NOT applied; needs 120, nothing from 121 or 122). Undo: 123_doc_signer_undo.sql: it stops while any other document (`any`) is open or has a signing or a round; nothing made with it is lost, and a column stays while anything is kept in it. After that 123 can't simply be put on again
One new table (`doc_forms`, part B2), and no stored row changes. QUICK-LISTING-PLAN.md, part B.
- `property_offers.doc` (jsonb, null on every offer there is): null is an ordinary offer. `{v: 1, kind: 'sale' | 'any', by, at, key, legal, title, lawyer: {firm, person, email, phone}, holder: 'nzret' | 'vendor_lawyer'}`: made in Doc signer.
  `guard_offer` lets it be put on once, by `agent_doc_offer`, and never lets `kind` change. An `any` is made by `agent_doc_start` (below).
- `properties.doc_draft`: the same words while one is being got ready, before its offer is filled in. Emptied when the offer is added, or by `agent_doc_drop`.
- `agent_doc_home(p_property, p_address)`: the home on file, or `lead_property_for`'s (only on record, no lead). `agent_doc_read(p_property, p_offer)`: `{property_id, offer_id, profile_only, listed, readdress, sent, agreed, now: {address, legal, title,
  lawyer, holder, sellers: [{id, name, email}]}, print}`, or null. `agent_doc_save(p_property, p_offer, p, p_was)`: the boxes he changed; `{ok: false, stale: {box: value}}` when something else changed one first, and nothing is saved. A legal
  description or title goes on the home's profile too (`agent_profile_set`); a seller taken off who was on file already is kept as `former`. `agent_doc_offer(p_property, p_offer, p_key)`: `agent_offer_add`, then the words moved onto it;
  the same key gives the same offer. `agent_doc_drop(p_property)`. All Tim's only (`offer_agent`).
- Inside only: `doc_listed` (a countersigned agency agreement in this round of owners), `doc_facts_now`, `doc_print`, `doc_row`.
- `guard_doc_facts`, before insert on `offer_draft_approvals` and on round 1 of `offer_signings`: an agreement made here goes no further when `doc_print` differs from the one its draft carries (`edits.items.doc_print`).
- `is_property_party`: false for a home that is only on record (`profile_only`), whoever its owner's email is. It only takes access away. It is read by the vendor policies on `properties`, `property_people`, `property_fact_values` and
  `property_profile`, and by `timeline_party` and `my_property_profile`.
- `timeline_signs`: an agreement made here for a home not listed with him isn't its first offer.
- A listed home's owners can read their own `properties` row, `doc_draft` with it (their lawyer, title and deposit holder; nothing of a buyer's). Joining doubles doesn't carry a `doc_draft` across.
- New event kind on an offer: `doc_changed` (`{before, after}`).
- **Any other document (part B2)**: a `property_offers` row like the rest, with `buyer_ref` its name and `doc` = `{v: 1, kind: 'any', key, name, blank_id, print, remember, known, sides: [[{id, name, email}], ...], boxes: [{id, who, kind: 'signature' | 'date' | 'initial', page, x, y, w, h}], by, at}`.
  Points from the bottom left of an upright page. The first side is kept as `purchaser`, the second as `vendor`; nobody is shown those words. Its PDF is an `offer_blanks` row with no edition and `edition_checked` false.
- `doc_forms`: `print` (unique; page count and sizes with a hash of the words, never the words), `name`, `pages`, `sizes`, `boxes` (`{side, pos, kind, page, x, y, w, h}`, by who signs 1st, 2nd ...), `used_at`, `away_at`. Tim reads it (`is_agent`); only `agent_doc_release` writes it.
- `agent_doc_home(..., p_any)`: true leaves no `doc_draft` on the home. `agent_doc_start(p_property, p_key, p)`: `{offer_id, existing}`; p `{name, document_id, sizes, print, sides}`. `agent_doc_places(p_offer, p, p_was)`: name, sides, boxes, remember; `{ok: true, doc}` or
  `{ok: false, stale}`. `agent_doc_release(p_offer, p_method, p_seen, p_again)`: Round 1; `{ok: true, id, existing}` or `{ok: false, started}`. `agent_doc_present(p_offer, p_method, p_places, p_checked, p_changes, p_again)`: the next round, for the other side. All Tim's only.
- **While a signing of it is out** (`doc_out`: ready, signing, held or complete, its round not locked), `agent_doc_places` keeps the new name, sides and boxes in `doc.next` and leaves the live ones alone. `agent_doc_release` and `agent_doc_present` check and
  promote `next` as they replace the signing. `agent_doc_leave(p_offer)` drops it (Tim's only), and so does the round locking. `doc_as_changed` is the document with `next` over it. `doc_signed_as`: the people who signed a round are that side's
  people in `doc`; `doc_any_final` doesn't finish and `agent_doc_present` refuses when they aren't.
- `agent_doc_save` refuses an empty sellers list. Except on a home only on record it never makes an owner on file `former` or deletes one, and leaves the name and email of one that is held (a sign-in, a listed home, an agency agreement out or signed) unless the email was
  empty. `doc_row` answers `kept`: `{id: 'held' | 'on'}`; `doc_owner_kept` decides it.
- Inside only: `doc_out`, `doc_as_changed`, `doc_signed_as`, `doc_keep`, `doc_owner_kept`, `doc_any`, `doc_any_json`, `doc_init_needed`, `doc_place_initials`, `doc_dated`, `doc_date_taps`, `doc_places`, `doc_due`, `doc_sides_clean`, `doc_boxes_clean`, `doc_ready`, `doc_signing_put`; `offer_sign_doc(p_token)`, the offer-sign function's alone.
- `doc_any_final`, after insert on `offer_rounds`: when every side has signed the same version (or the only side has), the round's own file is the agreement: `offer_agreements` row, document `agreed`, offer `accepted`. It does nothing for a sale.
- 18 shared functions have one more branch each, for `any` only (section 6 lists the words before and after): no guides, chattels reminder or chattels initials; initials drawn only where there is a place for them; no numbered further terms; no buyer's-figures check; a `date`
  place is never tapped, and is filled with the NZ day its person finished; copies go to that signer alone; signers get no `person_links`; not on a timeline; `search_rows` gives `a` = `document` and its own address; `diary_tags_json` and `property_remove_block` say what it is.
- 25 functions are checked by fingerprint before anything is changed (comments and spaces aside): 123 stops, with nothing done, if one isn't the text it was written against.
- Tests: tests/doc-signer-rollback.js and .sql (builds doc-signer-practice.sql, which undoes itself), doc-signer-race.js, doc-signer-run.js and .sql (whole signings through the real functions, on the local copy), and the browser tests named in the plan.

## 124: Tim's private notes on an agency agreement, kept apart (LIVE 31 December 2026, 20261230223035 private_notes)

`agreement_notes` (agreement_id uuid primary key, notes text, updated_at): what "Private notes (only you see these)" says on an agreement. `is_agent()` only. It was `agreements.config.agent_notes`, which an owner could
read, because a party may read their agreement's row. Trigger `agreement_notes_apart` on `agreements` moves any `agent_notes` that still arrives in `config` to the table and takes it out, so it can never be there.
`cancellation_requests.agent_notes` is no longer written: what Tim wrote about the talk is in `agreement_events` (`cancelled` or `cancellation_withdrawn`, `detail.notes`, the same moment as `processed_at`), which only he reads.

Undo: `124_private_notes_undo.sql`, after the old page is back. Practice run: `tests/private-notes-practice.sql`. Local: `node onboarding/tests/private-notes-local.js`.

## 125: an area report counts every suburb it names (built 31 December 2026, not live)

`area_report_lines` reads the sales of every suburb in `area_report_units(suburbs)`, not only the ones saved, so a report saved before its suburb was joined to others (a `one_suburb` group) counts all that its heading
names: on his screen, in the preview and in a new copy. `agent_area_report_make` then keeps them all in `area_reports.suburbs`, his own first (left as saved if that would pass 16; its copies still count them all, but sales in the ones not kept never show as "since"). `area_report_since` and
`agent_area_reports` are unchanged: until it is updated, "N sales since" is about the suburbs its copy covers. Nothing stored changes when it is applied, and sealed copies never do. No page change.

Undo: `125_area_report_joined_undo.sql`. Practice run: `tests/area-joined-practice.sql`. Local: `node onboarding/tests/area-joined-local.js`.

## 126: the signing check (built 31 December 2026, NOT applied; needs 119). Undo: 126_signing_check_undo.sql

Trigger `signatures_same` (before insert on `signatures`, function `guard_signature_same`): a client's signature is refused unless its `snapshot` is what the agreement says at that moment: `address`, `legal_choice` (against
`legal.choice`), `config` and `answers` (each through `signed_terms(jsonb)`: an empty box is the same as none, and names beginning with `_` and `agent_notes` are left out), `people` (names and emails, in any order), and the
signer's name. `vendor_sign` and `agent_sign_in_person` aren't changed: both already hold the agreement's row, and the trigger holds its people's rows, so neither moves between the look and the signature (an owner added at that very moment counts as added after). Refused with the hint `agreement_moved` (the page then shows the
agreement as it is now), or `signing_page_old` for a page that doesn't send `address` and `legal_choice`, so the page goes live first. Not looked at: Tim's own countersignature (the terms are fixed by then), and a signature made by
tapping (119, `snapshot.tap`, which only `vendor_signup_agree` can make and which has its own check). `agreement_version` isn't compared: a change of version needs a plan for the agreements still open.
Practice run: `tests/signing-check-practice.sql`. Local: `node onboarding/tests/signing-check-local.js` (with two connections at once, and 119's own test with 126 on top).

## 127: how a page ends (built 31 December 2026, NOT applied; needs 122, nothing from 125 or 126)

`appraisal_snapshot_build` seals look 19 (it was 18), and nothing else changes. From look 19 the page draws the key documents, as one quiet list, above each page's last step, and page one's button says "Customising Your Campaign".
No stored row changes: a copy already sent keeps its look and draws exactly as it was sent (tests/page-endings-core.test.js checks looks 1 to 18 letter for letter against 94d1e8b). The page goes live first, then 127.

Undo: `127_page_endings_undo.sql`; it stops once an appraisal has been sent at look 19. Practice run: `tests/page-endings-practice.sql` (from `page-endings-rollback.js`). Local: `node onboarding/tests/page-endings-local.js`.

## 128: the questions between an appraisal's pages (built 31 December 2026, NOT applied; needs 127). Undo: 128_appraisal_questions_undo.sql (before 127's)

No new table. Rules: `src/asks-core.js`, the same as the database's (`tests/asks-local.js` compares them). Notes: `APPRAISAL-QUESTIONS-PLAN.md`.
- `signup_settings.asks`: Tim's default questions ({} = the standard ones). `appraisal_views.asks`: one appraisal's own, null = the defaults, filled in when it is sent (trigger `appraisal_views_asks`).
- `appraisal_priorities.gates`: what was skipped, who was there, ready or not, a change of mind. `quote_at`, `quote_done_at`: a quote he owes, until he ticks it off. A row for the room may now have no members.
- New `qa_questions` rows; answers stay in `qa_answers`.
- Functions: `ask_std`, `ask_set`, `ask_problem`, `ask_face`, `ask_answer`, `ask_defaults`, `ask_for`, `ask_flat`, `ask_gate_put`, `ask_look`, `ask_gates_of`, `ask_fee_asked` (nobody can call these), `agent_ask_defaults`, `agent_ask_defaults_save`,
  `agent_ask_save`, `agent_ask_read`, `agent_ask_answer`, `agent_ask_gate`, `agent_ask_quote_done` (the agent), `vendor_ask_gate` (a recipient).
- Changed: `appraisal_snapshot_build` (look 20), `ap_pri_for`, `ap_pri_answer`, `ap_pri_who`, `vendor_priorities_read`, `vendor_fee_ask`, `agent_appraisal_new_version`.
- Go-live: the page first, then this. The `notify` function after it (mail-core.js). Tests: `asks-local.js`, `asks-practice.sql` (made by `asks-rollback.js`), `asks*.test.js`.

## 129 The Sales library update looks back three months (NOT APPLIED)
No new table, column or function. `agent_sales_run_start`: `from_month` is three months before this month (or, 095, the last month a finished
update reached when that is longer ago). `agent_sales_run_finish`: after the 7th, the month three back closes off, once, if the run read it.
Going on, it opens again any month closed under the old rule that is still being re-read (one row of `sales_runs`: November 2026); no sale is
touched. `report_texts_run`: a sale more than 35 days old on the NZ day it was filed (`market_sales.created_at` less the date the text gives,
which is the corrected one where Tim corrected it) is left out of the sale texts; it stays in the library, the report and its counts. A sale
filed in time but texted a few days later still goes. It stops if any of the three functions has changed. Undo: 129_sales_look_back_undo.sql
(puts all three back, and closes those months again as the old rule had).
Tests: tests/sales-look-back-rollback.js/.sql (the practice run reads sales-look-back-practice.sql, built from it), sales-look-back.test.js
(the run's scripts on a pretend REINZ page), sales-runs.test.js.

## 130: the sale texts go once a week, Saturday 11am NZ time (built 1 January 2027, NOT applied; needs 129)

No table or column. New `report_texts_weekly(at)`: is it the week's hour? The one place that says so. `report_texts_run` sends sale texts only then, one a number in six days (it was one in 20 hours), with the suburbs of every sign-up that
number has; the rest of the run (first texts held back, unconfirmed requests) is as it was, daily. `report_text_sales`: every home while they all fit in 306 characters, otherwise a count for each chosen suburb. `report_text_confirm` and
`report_texts_ask`: the words say Saturday. The job `report-texts-daily` is called at 22:00, 22:30, 23:00 and 23:30 UTC and goes on only at 11:00 here (and 11:30 on a Saturday).
Undo: `130_saturday_texts_undo.sql`. Practice run: `tests/saturday-texts-practice.sql`. Notes: `SATURDAY-TEXTS-PLAN.md`.

## 131: readers choose the time of their Saturday Sales Summary (built 1 January 2027, NOT applied; needs 130)
`report_texts.text_hour` (9, 11, 13, 15 or 17; null: never chosen, so 11) and `text_hour_at`. `report_text_hour(number)` is the newest choice of any sign-up with the number. `report_texts_weekly(at)` is now any
of the five Saturday hours and `report_texts_weekly(at, hour)` one of them. `report_texts_reply` takes a whole reply of 9, 11, 1, 3 or 5 to one of the sale texts (after the stop rule) and marks its row `TIME: n`;
the door then calls `report_text_time_send(reply row)` for the answer (purpose `report_time`, which never moves a request's marks). `report_public_texts` takes `{hour}`; the page's state has `hour` and `hours`; the
lead's texts have `hour`. The job runs `0,30 0-5,20-23 * * *` UTC behind its own condition. Undo: `131_text_time_undo.sql` (the columns stay). Practice run: `tests/text-time-practice.sql`.

## 132: the marketing list, open, at new prices (built 1 January 2027, NOT applied). Undo: 132_marketing_list_undo.sql, after the older page is back
No table or column. Goes on BEFORE the page, never after: the new page on the old database would lose which price list a copy was sent at.
- `book` (1 to 99): which price list in `catalogue.js` a choice was made from. Kept with a seller's list, the plan Tim settles, a home's marketing package and a sealed copy's packages. None: before 1 January 2027.
- `start`: the ticks he recommends when he has changed a package, in the sealed copy.
- New: `price_book`, `plan_ticks`, `copy_book` (nobody can call these). Changed: `agent_appraisal_send` (look 21 when the page names its price list, 20 when it doesn't), `vendor_appraisal_plan_save`, `appraisal_section_clean`, `appraisal_plan_clean`, `agent_campaign_package`.
- The undo stops once anything has been sent or saved at the new prices. Tests: `marketing-list-practice.sql`, `marketing-list*.test.js`.

## 133: insulation, heating and windows on the agency agreement (built 1 January 2027, NOT applied; needs 057, nothing from 129 to 132). Undo: 133_heating_questions_undo.sql, after the older page is back
- `agreements.home_questions` (boolean): true when the agreement is asked the questions. False for every agreement sent, signed or ended before; true for drafts never sent, and for every new one. The page holds people to the questions, not the
  database, as with the four Yes or No questions, so nothing already out can be stopped.
- Five more keys in `agreements.answers`, `properties.description` and the home's profile (`profile_keys`), each plain words in the one form `src/warm-core.js` writes and reads: `hCeil`, `hUnder`, `hWalls`, `hHeat`, `hWin`.
  `pHeat` stays, as "Anything else?" (its profile label is now "Heating and insulation notes"). Nothing typed before is moved or changed.
- Functions: `warm_keys`, `warm_line` (the one line for the export), `fv_warm` (a First visit's taps in the same words as the page: `tests/warm-local.js` compares 4,000 made-up visits). Nobody can call these from outside.
- Changed: `desc_keys`, `fv_composed_keys`, `fv_compose` (five facts, each with its rooms, in place of the one joined line), `agent_property_export`, and `profile_sync_draft` (none of the five goes onto a draft that isn't asked them).
- No backfill: a home visited before gets the five when a room or a tap on that visit is next saved.
- Go-live: this first (the older page takes no notice of it), then every function that builds the agreement's PDF (`notify` and `agreement-pdf`, whose own index.ts pins both `shared.ts` and `pdfload.ts`) and `doc-prefill`, then the page. Tim makes and sends no agreement in between. Once the page is out, look (read only) for any agreement
  sent or signed after this went on and before the page did: one of those has never shown the questions, so `home_questions` goes to false on it, by its id, and it can be signed as it was sent.
  Tests: `warm-local.js`, `warm-practice.sql` (made by `warm-rollback.js`), `warm-core.test.js`, `heating-questions.test.js`.

## 134: each question on an appraisal is required or can be skipped (built 1 January 2027, NOT applied; needs 128). Undo: 134_required_questions_undo.sql, after the older page is back and before 128's
No table, column or row. Changed: `ask_set` and `ask_face` learn `must` (true or false) on each question. A set without it takes its old `mode`. Goes on before the page; then Tim's devices are reloaded, as a tab still on the older page saves without his choices.
Tests: `asks-local.js`, `required-practice.sql` (made by `required-rollback.js`).

## 135: the appraisal in the agency agreement (built 1 January 2027, NOT applied; needs 037 and 126). Undo: 135_appraisal_evidence_undo.sql (after the page before this one is back; it takes `apprOn` off agreements nobody has signed)

The permanent link of a sent appraisal (`agreements.config.apprUrl`, clause 23.1) goes in by itself, with the New Zealand day that version was sent beside it in `config.apprOn`. Until someone signs it follows the newest version of that
appraisal; the first signature fixes both with the rest of the terms (`guard_signed_agreement`, not changed). No new table. An agreement someone has signed is never touched, and who can open an appraisal doesn't change.

- `appraisal_link_of(chain, version)`, `appraisal_link_on(link)` (nobody can call these): the link of a version, and its day or null.
- `guard_agreement_appr_link` (037's trigger on `agreements`): works out `apprOn` itself on every write until someone signs, so it is never typed; and a sent or parked agreement nobody has signed may move to a newer version of the same appraisal, and to nothing else.
- `agreement_appraisal_for(property)` (the agent): `{link, on, version}` of the newest one sealed for these owners, once its email has gone (`appraisal_reached(snapshot)`, which nobody can call). Null when that one hasn't reached them, was withdrawn, archived or removed: an older one is never put in its place by itself. For a new agreement.
- `agent_agreement_appraisal(agreement)` (the agent, as he opens one): puts that in an empty draft, or moves one of ours to its newest version. On one that is out to be signed it only moves one of ours on, for when that was missed as the email went. Null when there is nothing to do: a typed address, given another way (`apprHow`), "Not yet", a draft with a lawyer, one anybody has signed, or an agreement from an earlier sale of the home.
- Trigger `appraisal_mail_follow` (on `appraisal_mail`, when an email becomes `sent`; function `appraisal_link_follows`): a newer version that has reached them moves every unsigned agreement that names an earlier one. It never stops the email being recorded as sent. Each is noted in `agreement_events` as `appraisal_link`.
- `agreement_after` (copies an agreement's details on to the home's file) gains one line: when only `appr`, `apprUrl` or `apprOn` moved, it copies nothing. Otherwise opening an old draft would put back what the file has since had put right.
- Go-live: this first, then the functions that bundle `fn/pdf.ts` or `fn/shared.ts` (`notify`, `agreement-pdf`), then the page. Tests: `node onboarding/tests/appraisal-evidence-local.js` (with two connections at once, and the undo), `appraisal-evidence-practice.sql` (made by `appraisal-evidence-rollback.js`), `appraisal-evidence.test.js`.

## 136: the line beside the kicker (built 1 January 2027, NOT applied; needs 119). Undo: 136_kicker_beside_undo.sql, at any time
No table, column or row. `vendor_kicker_beside(snapshot)` hands his usual percentage, and nothing else of his settings, to a seller whose last page is open to them now (`signup_live`), and only with a kicker on it; null otherwise. Without it the graph shows the one fee.
The page keeps a filled-in kicker as `by2` (the percentage it comes from) and `alt` (his saved second rate) in place of `pct2`, and the page before it can't read those: it asks for the second percentage again.
Tests: `kicker-beside-local.js`, `kicker-beside-practice.sql` (made by `sign-up-rollback.js 136_kicker_beside.sql kicker-beside-rollback.sql`), `sign-up.test.js`, `fee-start.test.js`.

## 137: when a lead was last updated (built 1 January 2027, NOT applied; needs 121, nothing from 122 to 136). Undo: 137_last_updated_undo.sql
- For Leads, Arrange by "Last updated, newest" and "oldest". Updated = something done on it by Tim, or filed for him by Claude. Never an automatic change, so never `leads.updated_at`, which `touch_updated` moves for everything.
- `agent_lead_updates()`: `{leads: {<lead id>: time}, homes: {<property id>: time}}` (homes: the property files). Reads what already keeps its own day and writer: entries (the day written down), changes to a person, notes on a place, facts about a home, ties, steps set and ticked, photos and files,
  Claude's filings (in or done), first visits, appraisals, and property, appraisal and agreement events where he was the one acting (never `appraisal_link`, which 135 notes under his name when the link goes in by itself). So it is right for what was done before 137 too, as far as that was kept.
- `lead_worked (id, at)`: a stamp for what keeps no day of its own. Written only by the trigger `lead_worked_on()` on `leads`, `crm_tasks`, `crm_profiles`, `lead_people`, `properties`, `property_timelines` and `timeline_steps`, and only when `is_agent()`. LockedOn never counts, even a file he brings in himself (`app.lockedon_run`, and the labels its changes carry: a new label there must be left out in `agent_lead_updates`). A save that changed nothing, and the sales report's own follow-up steps, don't count. RLS on, no policy, no grants.
  No foreign key, on purpose: `claude_seen` (111) and `double_strangers` (097) read every table that points at a lead. It never waits for a lock. Not counted: deleting an entry, renaming or archiving a file.
- A new table about leads that keeps its own day and writer: add it to the read in `agent_lead_updates`. One that doesn't: give it the trigger.
- Without 137 the page doesn't offer the two choices. Tests: `last-updated.test.js`; `last-updated-practice.sql` (made by `people-time-rollback.js 137_last_updated.sql last-updated-rollback.sql`).

## 141: new listings from his alert emails, and the doors round them (built 3 January 2027, NOT applied; number provisional; needs 111, 138 and 139). Undo: 141_listings_undo.sql, after the older page and functions are back
An alert's home is a row of `for_sale_homes` (067) with `source` `alert` (new value). A home with a sighting that wasn't taken back is FOLLOWED (`listing_followed`); one only alerts gave is `listing_only_alert`.
- `listing_settings`: one row. The suburbs he works (spelt by `report_suburb`), and when he last looked.
- `listing_alerts`: one an email: site, the email's own id, `received_at`, `said`, `listed` (homes read from it), `refused` (each home it couldn't keep: its place and why, never its words), `undone_at`. Nothing else of the email is kept. `listing_sightings`: which email said which home, its link, price in words, type; `alert_id` empty for one he typed; append only.
- `door_runs`: the doors as worked out when it started, one unfinished a listing. `door_knocks`: each tap, append only (`no_change`), once by `client_key`; the newest by when it was tapped is that door's. `met_key` is the meeting's `crm_communications.client_key`, as a meeting has no id yet with no signal.
  None of these point at a person, a lead or a home's file, so `double_known` (097) is as it was. RLS on all five: the agent reads, only functions write.
- **`door_marks(doors, suburb)` is the one place that says who is left out** (nobody can call it; through `agent_door_marks`, `agent_door_run`, `agent_door_run_start`, `agent_listings`). It reads `outreach_stops` by address and by name, anybody tied to the home who is marked do not contact or has died (`door_person_no`), LockedOn's mark, waiting LockedOn rows and held letters.
  `door_read` is the one reader of an address: every door it covers ("14 & 16", "14 to 16", "2/14 - 16", "14A & 14B"), the street without its apostrophes, hyphens and spaces, and whether it could be read for certain. `door_fits` and `door_might` compare two.
  A mark that can't be read for certain leaves out every door with one of its numbers on a street of that name; a door that can't be read for certain is always left out. Joined records (`replaced_by`) count too. `doors-core.js` reads the same forms: `tests/door-spellings.json` is run through both, so a new spelling goes there first.
  It goes by number and street whatever the suburb, so it may leave out too many, never too few. `listing_out(ids)` asks it once for a whole list. It answers `out` with no reason. A new kind of "do not contact" must be read here too.
- Claude's way in: `claude_do('add_listings')` to `claude_listings(p)`. One email; a home it can't read is left out and named in `refused`, the rest are filed, and an email with none that could be kept files nothing; the same email twice is `already`. Its undo takes back homes only alerts put there, once every email that said them is undone, and nobody has touched (`listing_alert_undo`, and `listing_alert_back` for putting it back). Nothing is deleted.
- Never touched by an alert: a figure he corrected, a sold row, or one he marked withdrawn unless the alert is a fresh listing after that mark: a link not seen before, or 14 days on. A home `offered` to a buyer stays offered and only gets the sighting.
- The same home (`listing_same`): the address key. A link joins two addresses only when he corrected that home's address himself. Two with no house number on one road stay two; the second's own `address` ends "(B)", as 067 allows one open row a key. The same number and street under another suburb is `maybe` on `agent_listing`, and `agent_listing_same(id, other, back)` is his one tap: the other row is marked withdrawn with `field_sources.withdrawn.same`, and later alerts for it go to the one he kept.
- His 14: `agent_listings_home` (`open`: every run not ended), `agent_listings`, `agent_listings_looked`, `agent_listing_suburbs`, `agent_listing`, `agent_listing_same`, `agent_listing_add`, `agent_listing_answer` (still, off, sold, not_now, back), `agent_door_marks`, `agent_door_run_start`, `agent_door_run`, `agent_door_tick`, `agent_door_run_end`, `agent_door_runs`.
- CHANGED, each found by its md5 first: `for_sale_json`, `agent_for_sale_list` (`from`: mine or alert), `agent_for_sale_near` (near `alert`, last, only near the home), `agent_for_sale_offer`, `agent_for_sale_request`, `claude_add`, `claude_do`, `claude_undo_do`, `agent_claude_undo`. Work that changes one of these must go before 141, or 141's md5 be taken again.
- Go-live: this first, then `tell-claude` and `property-lookup` (mode `doors`: a street's house numbers from the council's rates records, no owner and no value), then the page. Without 141 the page shows nothing of it on Home.
- Tests: `node onboarding/tests/listings-local.js` (with two connections at once, and the undo), `listings-practice.sql` (made by `listings-rollback.js`), `listings.test.js`, `listings-signal.test.js`, `listings-doors-core.test.js`, `council-doors.test.js`, `tell-claude-fn.test.js`.
