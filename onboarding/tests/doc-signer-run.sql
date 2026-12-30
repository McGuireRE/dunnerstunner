-- Whole signings through the real functions, with 123 in place: agent_draft_add, agent_draft_approve, agent_signing_release, agent_round_present, the taps, the marks,
-- the changes, finishing, offer_round_lock and offer_agreement_lock, and agent_doc_start to agent_doc_present. Nothing is put into a signing table by hand. Only what the
-- edge function alone can do is stood in for: drawing the PDF (an invented file and fingerprint, confirmed as the function confirms one) and saying what a change lifted.
-- Run by tests/doc-signer-run.js on a local copy, never on live. Invented homes, people and figures only. A line in CAPITALS means something was wrong.
\set ON_ERROR_STOP 1
\pset tuples_only on
create temp table res (n serial, ok boolean, what text);
create function pg_temp.ck(t text, c boolean) returns void language sql as $$ insert into res (ok, what) values (coalesce(c, false), t) $$;
create function pg_temp.no(t text, q text, w text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then insert into res (ok, what) values (position(w in sqlerrm) > 0, t || case when position(w in sqlerrm) > 0 then '' else ' (FAILED IN OTHER WORDS: ' || sqlerrm || ')' end); return; end;
  insert into res (ok, what) values (false, t || ' WAS ALLOWED');
end $$;
create function pg_temp.tim() returns void language sql as $$ select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000f6","email":"dr-agent@example.com","role":"authenticated","aal":"aal2"}', false) $$;
create function pg_temp.png(c text, n int) returns text language sql as $$ select 'data:image/png;base64,' || repeat(c, n) $$;
create function pg_temp.sha(t text) returns text language sql as $$ select public.offer_sha(t) $$;
-- a file as the browser and the function leave one: in the store, and its fingerprint confirmed
create function pg_temp.put(p_path text, p_sha text) returns void language plpgsql as $$ begin
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', p_path, '{"size":1000,"mimetype":"application/pdf"}'); perform public.offer_file_confirm(p_path, p_sha, 1000, 'dr'); end $$;
create function pg_temp.filed(p uuid, k text, nm text) returns uuid language plpgsql as $$ declare key uuid := gen_random_uuid(); pth text := 'properties/' || p || '/docs/' || key || '-' || nm; s text := pg_temp.sha(key::text); begin
  perform pg_temp.put(pth, s);
  return (public.agent_repo_add(p, jsonb_build_object('key', key, 'kind', k, 'name', nm, 'title', nm, 'path', pth, 'mime_type', 'application/pdf', 'size_bytes', 1000, 'sha256', s))->>'id')::uuid; end $$;
-- one person's turn on Tim's device, as the page takes them: agree, the guides where there are any, draw, tap every place, and he finishes for them
create function pg_temp.turn(p_signer uuid, p_guides boolean, p_init boolean, p_draw boolean default true) returns jsonb language plpgsql as $$
declare s public.offer_signers; g public.offer_signings; x text;
begin
  select * into s from public.offer_signers where id = p_signer; select * into g from public.offer_signings where id = s.signing_id;
  if s.consent_at is null then perform public.agent_signing_consent(s.id, 'test'); end if;
  if p_guides and g.round_no = 1 then perform public.agent_signing_receipt(s.id, 'sale_purchase', '2022', 'guide.pdf', null, null); end if;
  if p_guides and g.side = 'vendor' then perform public.agent_signing_receipt(s.id, 'chattels', null, null, null, null); end if;
  if p_draw then perform public.agent_signing_marks(s.id, pg_temp.png('A', 300 + s.position), case when p_init then pg_temp.png('B', 200 + s.position) end); end if;
  for x in select r from public.offer_sign_required(g.id, s.position) r where r not in (select place_id from public.offer_sign_taps_live l where l.signer_id = s.id) loop perform public.agent_signing_tap(s.id, x); end loop;
  return public.agent_signing_finish_checked(s.id, 'passport', true, 'test');
end $$;
create function pg_temp.lock(p_signing uuid, p_lifted jsonb default '[]', p_out jsonb default '[]') returns jsonb language plpgsql as $$
declare m jsonb := public.offer_round_material(p_signing); s text := pg_temp.sha(p_signing::text || 'round'); pth text;
begin
  pth := 'properties/' || (m->>'property_id') || '/docs/offer-round-' || (m->>'offer_id') || '-' || (m->>'number') || '-' || left(s, 12) || '.pdf'; perform pg_temp.put(pth, s);
  return public.offer_round_lock(p_signing, pth, s, 1000, jsonb_build_object('draw_version', 'nego-draw-1', 'check', jsonb_build_object('lifted', p_lifted, 'outstanding', p_out)), 'dr');
end $$;
create function pg_temp.who(p_signing uuid, p int) returns uuid language sql as $$ select id from public.offer_signers where signing_id = p_signing and position = p $$;
create function pg_temp.seen(o uuid) returns jsonb language sql as $$ select jsonb_build_object('name', d->'name', 'sides', d->'sides', 'boxes', d->'boxes') from (select public.doc_as_changed(doc) d from public.property_offers where id = o) q $$;   -- as Tim has it now
create function pg_temp.went(o uuid) returns jsonb language sql as $$ select jsonb_build_object('name', doc->'name', 'sides', doc->'sides', 'boxes', doc->'boxes') from public.property_offers where id = o $$;   -- as it went out
create function pg_temp.box(p_id text, p_who text, p_kind text, p_y numeric) returns jsonb language sql as $$ select jsonb_build_object('id', p_id, 'who', p_who, 'kind', p_kind, 'page', 1, 'x', 60, 'y', p_y, 'w', case p_kind when 'initial' then 24 else 120 end, 'h', case p_kind when 'initial' then 14 else 22 end) $$;
-- a sale's own places: a signature each, the foot of both pages, and the chattels box
create function pg_temp.sale_places(n int, x0 int) returns jsonb language sql as $$
  select jsonb_agg(e) from generate_series(1, n) s, lateral (values
    (jsonb_build_object('id', 'sig:block:s' || s, 'signer', s, 'kind', 'signature', 'why', 'block', 'page', 2, 'x', x0, 'y', 100 + 30 * s, 'w', 100, 'h', 20)),
    (jsonb_build_object('id', 'foot:p1:s' || s, 'signer', s, 'kind', 'initial', 'why', 'foot', 'page', 1, 'x', x0 + 30 * s, 'y', 20, 'w', 24, 'h', 14)),
    (jsonb_build_object('id', 'foot:p2:s' || s, 'signer', s, 'kind', 'initial', 'why', 'foot', 'page', 2, 'x', x0 + 30 * s, 'y', 20, 'w', 24, 'h', 14)),
    (jsonb_build_object('id', 'filled:chattels_box:s' || s, 'signer', s, 'kind', 'initial', 'why', 'filled', 'ref', 'chattels_box', 'page', 1, 'x', x0 + 30 * s, 'y', 300, 'w', 24, 'h', 14))) v(e) $$;
insert into public.agents (email, name) values ('dr-agent@example.com', 'DR Agent');
select pg_temp.tim() \g /dev/null

-- ═══ 1. A sale agreement: both sides, one counteroffer, to the lock. Once made in Doc signer on a home that isn't listed (marked 'sale'), once an ordinary offer (no mark) ═══
create function pg_temp.sale(p_doc boolean) returns void language plpgsql as $t$
declare j jsonb; pid uuid; q uuid; bl uuid; mp uuid; o uuid; dr uuid; s text; pth text; g uuid; g2 uuid; g3 uuid; c uuid := gen_random_uuid(); r jsonb; pl jsonb; sel uuid := gen_random_uuid(); det jsonb; ag jsonb; ap text; aps text; T text := case when p_doc then 'sale: ' else 'ordinary offer: ' end;
begin
  if not p_doc then insert into public.properties (address) values ('8 Drrun Road, Drvale') returning id into pid; insert into public.property_people (id, property_id, position, legal_name, email, role) values (sel, pid, 1, 'Robin Drowner', '', 'owner');
  else j := public.agent_doc_home(null, '1 Drrun Road, Drvale'); pid := (j->>'property_id')::uuid;
  perform public.agent_doc_save(pid, null, jsonb_build_object('title', 'DR1/1', 'holder', 'nzret', 'sellers', jsonb_build_array(jsonb_build_object('id', sel, 'name', 'Robin Drowner', 'email', ''))), j->'now'); end if;
  det := '{"email":"dr-buyer@example.com","phone":"021 555 0100","seen_docs":"yes","sign":"digital","price":"500000","settlement":{"kind":"relative","days":20},"conditions":[],"purchasers":[{"first":"Ana","last":"Drbuyer","email":"dr-buyer@example.com","phone":"021 555 0100"},{"first":"Ben","last":"Drbuyer","email":"dr-buyer2@example.com","phone":"021 555 0101"}],"kiwisaver":false,"related":false,"lawyer_approval":false,"nominee":false,"privacy":true}';
  o := case when p_doc then public.agent_doc_offer(pid, det, gen_random_uuid()) else public.agent_offer_add(pid, det) end; perform pg_temp.ck(T || 'its mark', (select doc->>'kind' is not distinct from case when p_doc then 'sale' end from public.property_offers where id = o));
  bl := (public.agent_blank_add(pg_temp.filed(pid, 'REINZ agreement blank', 'blank.pdf'), 2, '[[595,842],[595,842]]', 'Eleventh Edition 2022 (4)')->>'id')::uuid;
  mp := (public.agent_blank_map_save(bl, '[{"id":"chattels","key":"chattels","kind":"block","page":1,"x":40,"y":290,"w":500,"h":60},{"id":"date","key":"date","kind":"date","page":1,"x":400,"y":780,"w":100,"h":10}]', '[]', '[]', '[]', '[]', true)->>'id')::uuid;
  s := pg_temp.sha(T || 'draft'); pth := 'properties/' || pid || '/docs/offer-draft-' || o || '-1-' || left(s, 12) || '.pdf'; perform pg_temp.put(pth, s);
  dr := (public.agent_draft_add(o, mp, pth, s, 1000, '[]', '[]', jsonb_build_object('term_last', 20, 'items', jsonb_build_object('doc_print', coalesce(public.agent_doc_read(pid, o)->>'print', '-'))), null)->>'id')::uuid;
  perform public.agent_draft_approve(dr, s, '{}');
  -- what a sale still can't do, with the looser rules beside it
  pl := pg_temp.sale_places(2, 60);
  perform pg_temp.no(T || 'no signature box', format('select public.agent_signing_release(%L, ''in_person'', ''[[595,842],[595,842]]'', %L, ''{}'')', dr, (select jsonb_agg(e) from jsonb_array_elements(pl) e where e->>'why' <> 'block')), 'every purchaser needs a signature');
  perform pg_temp.no(T || 'no initials at the foot', format('select public.agent_signing_release(%L, ''in_person'', ''[[595,842],[595,842]]'', %L, ''{}'')', dr, (select jsonb_agg(e) from jsonb_array_elements(pl) e where e->>'why' <> 'foot')), 'initials at the foot of every page');
  perform pg_temp.no(T || 'no initials on the chattels', format('select public.agent_signing_release(%L, ''in_person'', ''[[595,842],[595,842]]'', %L, ''{}'')', dr, (select jsonb_agg(e) from jsonb_array_elements(pl) e where e->>'why' <> 'filled')), 'everyone initials the chattels');
  perform pg_temp.no(T || 'a date box', format('select public.agent_signing_release(%L, ''in_person'', ''[[595,842],[595,842]]'', %L, ''{}'')', dr, pl || '[{"id":"date:x:s1","signer":1,"kind":"date","why":"block","page":1,"x":60,"y":500,"w":100,"h":14}]'), 'check the signing places');
  perform pg_temp.no(T || 'sent as any other document', format('select public.agent_doc_release(%L, ''in_person'', ''{}'')', o), 'No such document');
  g := (public.agent_signing_release(dr, 'in_person', '[[595,842],[595,842]]', pl, '{}')->>'id')::uuid; perform public.agent_signing_start(g);
  perform public.agent_signing_consent(pg_temp.who(g, 1), 'test');
  perform pg_temp.no(T || 'signed before the guide', format('select public.agent_signing_tap(%L, ''sig:block:s1'')', pg_temp.who(g, 1)), 'read and tick the guides');
  perform public.agent_signing_receipt(pg_temp.who(g, 1), 'sale_purchase', '2022', 'guide.pdf', null, null);
  perform pg_temp.no(T || 'signed before anything is drawn', format('select public.agent_signing_tap(%L, ''sig:block:s1'')', pg_temp.who(g, 1)), 'Draw your signature and initials first');
  perform pg_temp.no(T || 'drawn with no initials', format('select public.agent_signing_marks(%L, %L, null)', pg_temp.who(g, 1), pg_temp.png('A', 300)), 'draw your initials');
  perform pg_temp.no(T || 'locked before both have signed', format('select public.offer_round_material(%L)', g), 'Not everyone has finished');
  r := pg_temp.turn(pg_temp.who(g, 1), false, true); perform pg_temp.ck(T || 'one of two', not (r->>'complete')::boolean);
  perform public.agent_signing_consent(pg_temp.who(g, 2), 'test'); perform public.agent_signing_receipt(pg_temp.who(g, 2), 'sale_purchase', '2022', 'guide.pdf', null, null);
  perform public.agent_signing_marks(pg_temp.who(g, 2), pg_temp.png('A', 302), pg_temp.png('B', 202)); perform public.agent_signing_tap(pg_temp.who(g, 2), 'sig:block:s2');
  perform pg_temp.no(T || 'other initials after the first box', format('select public.agent_signing_marks(%L, %L, %L)', pg_temp.who(g, 2), pg_temp.png('A', 302), pg_temp.png('C', 202)), 'kept as you first used them');
  perform pg_temp.ck(T || 'its signers are its buyers, as before', exists (select 1 from public.person_links l where l.source = 'offer_signer' and l.source_id = pg_temp.who(g, 1) and l.role = 'purchaser'));
  r := pg_temp.turn(pg_temp.who(g, 2), false, true, false); perform pg_temp.ck(T || 'Round 1 signed by both', (r->>'complete')::boolean);
  j := public.offer_round_material(g); perform pg_temp.ck(T || 'nothing new in what its copy is drawn from', not j ? 'doc' and not j ? 'doc_sides' and j->'places' = (select places from public.offer_signings where id = g) and jsonb_array_length(j->'taps') = 8);
  perform pg_temp.lock(g); perform pg_temp.ck(T || 'one side alone doesn''t make the agreement', not exists (select 1 from public.offer_agreements where offer_id = o) and (select status from public.property_offers where id = o) = 'received');
  perform pg_temp.no(T || 'confirmed after one side', format('select public.offer_agreement_check(%L, now(), %L)', o, to_char(now() at time zone 'Pacific/Auckland', 'FMDD FMMonth YYYY')), 'Both sides sign');
  -- the sellers answer: they cross out a figure
  perform pg_temp.no(T || 'presented as any other document', format('select public.agent_doc_present(%L, ''in_person'', ''[]'', true)', o), 'No such document');
  perform pg_temp.no(T || 'the sellers with no chattels initials', format('select public.agent_round_present(%L, ''in_person'', %L, true)', o, (select jsonb_agg(e) from jsonb_array_elements(pg_temp.sale_places(1, 300)) e where e->>'why' <> 'filled')), 'everyone initials the chattels');
  g2 := (public.agent_round_present(o, 'in_person', pg_temp.sale_places(1, 300), true)->>'id')::uuid; perform public.agent_signing_start(g2);
  perform pg_temp.ck(T || 'the sellers are the owners', (select name = 'Robin Drowner' and person_id = sel from public.offer_signers where signing_id = g2));
  perform public.agent_signing_consent(pg_temp.who(g2, 1), 'test'); perform public.agent_signing_marks(pg_temp.who(g2, 1), pg_temp.png('A', 310), pg_temp.png('B', 210));
  perform pg_temp.no(T || 'a seller before the chattels reminder', format('select public.agent_signing_tap(%L, ''sig:block:s1'')', pg_temp.who(g2, 1)), 'reminder about chattels');
  perform pg_temp.no(T || 'a further term out of order', format('select public.agent_round_change(%L, gen_random_uuid(), ''insert'', 1, ''{"x":100,"y":600,"size":9,"text":"40.0 A term"}'', null, ''[]'')', pg_temp.who(g2, 1)), 'already taken or out of order');
  perform pg_temp.no(T || 'a buyer''s own phone typed on it', format('select public.agent_round_change(%L, gen_random_uuid(), ''insert'', 1, ''{"x":100,"y":600,"size":9,"text":"Call 021 555 0100"}'', null, ''[]'')', pg_temp.who(g2, 1)), 'own phone or email');
  perform public.agent_round_change(pg_temp.who(g2, 1), c, 'cross', 1, '{"x":100,"y":600,"w":40,"h":12}', null, jsonb_build_array(jsonb_build_object('id', 'chg:' || c || ':s1', 'signer', 1, 'kind', 'initial', 'why', 'change', 'ref', c, 'page', 1, 'x', 145, 'y', 600, 'w', 24, 'h', 14)));
  r := pg_temp.turn(pg_temp.who(g2, 1), true, true, false); perform pg_temp.lock(g2, '[]', '[{"side":"purchaser"}]');
  perform pg_temp.ck(T || 'a counteroffer', (select status from public.property_offers where id = o) = 'countered' and not exists (select 1 from public.offer_agreements where offer_id = o));
  -- the buyers accept it
  perform pg_temp.no(T || 'the change not initialled', format('select public.agent_round_present(%L, ''in_person'', ''[]'', true)', o), 'initials each change');
  pl := (select jsonb_agg(jsonb_build_object('id', 'chg:' || c || ':s' || n, 'signer', n, 'kind', 'initial', 'why', 'change', 'ref', c, 'page', 1, 'x', 90 + 30 * n, 'y', 582, 'w', 24, 'h', 14)) from generate_series(1, 2) n);
  g3 := (public.agent_round_present(o, 'in_person', pl, true)->>'id')::uuid; perform public.agent_signing_start(g3);
  perform pg_temp.turn(pg_temp.who(g3, 1), false, true); perform pg_temp.turn(pg_temp.who(g3, 2), false, true); perform pg_temp.lock(g3);
  perform pg_temp.ck(T || 'accepted, and still not final until Tim confirms it with its date', not exists (select 1 from public.offer_agreements where offer_id = o) and (select status from public.offer_documents where offer_id = o) = 'open');
  aps := pg_temp.sha(T || 'agreed'); ap := 'properties/' || pid || '/docs/offer-agreement-' || o || '-' || left(aps, 12) || '.pdf'; perform pg_temp.put(ap, aps);
  ag := public.offer_agreement_lock(o, (select id from public.offer_rounds where signing_id = g3), ap, aps, 1000, now(), to_char(now() at time zone 'Pacific/Auckland', 'FMDD FMMonth YYYY'),
    jsonb_build_object('draw_version', 'nego-draw-1', 'base', jsonb_build_object('sha256', (select sha256 from public.offer_rounds where signing_id = g3))), 'dr');
  perform pg_temp.ck(T || 'the agreement, as before', (select path = ap and confirmed_by = 'dr' and terms->>'price' = '500000' from public.offer_agreements where offer_id = o) and (select status from public.property_offers where id = o) = 'accepted' and (select status from public.offer_documents where offer_id = o) = 'agreed');
  perform pg_temp.ck(T || 'its history adds up', (select count(*) = max(seq) and max(seq) > 20 from public.offer_events where offer_id = o) and not exists (select 1 from public.offer_events a join public.offer_events b on b.chain = a.chain and b.seq = a.seq + 1 where a.offer_id = o and b.prev_hash <> a.hash));
  perform pg_temp.ck(T || 'found as an offer', exists (select 1 from public.search_rows() x where x.rid = o and x.k = 'offer' and x.a = '' and x.t[1] = 'Offer from Ana Drbuyer and Ben Drbuyer'));
  perform pg_temp.ck(T || 'the file is kept for its offer', public.property_remove_block(pid) = 'This file has an offer, or its offer form has been set up, so this file can''t be removed');
  perform pg_temp.no(T || 'its agreed copy to somebody who isn''t on that side', format('select public.agent_mail_draft_add(%L, ''agreed_purchasers'', null, array[''dr-other@example.com''], ''{}'', ''x'', ''y'', (select jsonb_build_object(''path'', path, ''sha256'', sha256, ''name'', ''Agreement.pdf'') from public.offer_agreements where offer_id = %L))', o, o), 'can only go to');
end $t$;
select pg_temp.sale(true) \g /dev/null
select pg_temp.sale(false) \g /dev/null

-- ═══ 2. Any other document, two sides, a change, a signature put back, to the lock ═══
do $t$
declare j jsonb; pid uuid; d uuid; o uuid; g uuid; g2 uuid; g3 uuid; g4 uuid; k uuid := gen_random_uuid(); a1 uuid := gen_random_uuid(); a2 uuid := gen_random_uuid(); b1 uuid := gen_random_uuid(); c uuid := gen_random_uuid(); r jsonb; p jsonb; was jsonb; sz jsonb := '[[595,842],[842,595]]'; f jsonb; n0 int; doc_ jsonb; lf jsonb; sel jsonb;
begin
  select count(*) into n0 from public.crm_property_links;
  j := public.agent_doc_home(null, '2 Drrun Road, Drvale', true); pid := (j->>'property_id')::uuid;
  perform pg_temp.ck('any: the home, with no agreement got ready on it', (j->>'made')::boolean and (select doc_draft is null and profile_only from public.properties where id = pid));
  d := pg_temp.filed(pid, 'Other', 'access.pdf');
  p := jsonb_build_object('name', '  Access   form ', 'document_id', d, 'sizes', sz, 'print', pg_temp.sha('words'), 'sides', jsonb_build_array(jsonb_build_array(jsonb_build_object('id', a1, 'name', 'Sam Drsigner', 'email', 'Sam@Example.com'), jsonb_build_object('id', a2, 'name', 'Kit Drsigner', 'email', '')), jsonb_build_array(jsonb_build_object('id', b1, 'name', 'Robin Drother', 'email', 'dr-other@example.com'))));
  perform pg_temp.no('any: no name', format('select public.agent_doc_start(%L, %L, %L)', pid, k, p || '{"name":" "}'), 'a name for the document');
  perform pg_temp.no('any: nobody to sign', format('select public.agent_doc_start(%L, %L, %L)', pid, k, p || '{"sides":[]}'), 'who signs');
  perform pg_temp.no('any: a file that isn''t on this home', format('select public.agent_doc_start(%L, %L, %L)', pid, k, p || jsonb_build_object('document_id', gen_random_uuid())), 'hasn''t arrived');
  o := (public.agent_doc_start(pid, k, p)->>'offer_id')::uuid; perform pg_temp.ck('any: tapped twice, one', (public.agent_doc_start(pid, k, p)->>'offer_id')::uuid = o and (select count(*) = 1 from public.property_offers where property_id = pid));
  select doc into doc_ from public.property_offers where id = o;
  perform pg_temp.ck('any: kept as it was given, tidy', doc_->>'name' = 'Access form' and doc_#>>'{sides,0,0,email}' = 'sam@example.com' and doc_->'boxes' = '[]' and (doc_->>'remember')::boolean and (select buyer_ref = 'Access form' and source = 'agent' and read_at is not null and amount is null from public.property_offers where id = o));
  perform pg_temp.no('any: sent with no boxes', format('select public.agent_doc_release(%L, ''in_person'', %L)', o, pg_temp.seen(o)), 'Place a signature box for Sam Drsigner and Kit Drsigner and Robin Drother');
  -- the boxes
  p := jsonb_build_array(pg_temp.box('sigsam1', a1::text, 'signature', 300), pg_temp.box('datsam1', a1::text, 'date', 270), pg_temp.box('sigkit1', a2::text, 'signature', 230), pg_temp.box('inikit1', a2::text, 'initial', 200), pg_temp.box('sigrob1', b1::text, 'signature', 120), pg_temp.box('datrob1', b1::text, 'date', 90));
  was := pg_temp.seen(o);
  perform pg_temp.no('any: a box off the page', format('select public.agent_doc_places(%L, %L, %L)', o, jsonb_build_object('boxes', jsonb_build_array(pg_temp.box('sigsam1', a1::text, 'signature', 830))), was), 'off the page');
  perform pg_temp.no('any: a date box too small for a date', format('select public.agent_doc_places(%L, %L, %L)', o, jsonb_build_object('boxes', jsonb_build_array(pg_temp.box('datsam1', a1::text, 'date', 270) || '{"w":60}')), was), 'too small');
  r := public.agent_doc_places(o, jsonb_build_object('boxes', p || jsonb_build_array(pg_temp.box('nobody1', gen_random_uuid()::text, 'signature', 400))), was); perform pg_temp.ck('any: the boxes saved, one that was nobody''s left out', (r->>'ok')::boolean and jsonb_array_length(r#>'{doc,boxes}') = 6);
  r := public.agent_doc_places(o, '{"boxes":[]}', was); perform pg_temp.ck('any: from an older page, nothing saved', not (r->>'ok')::boolean and jsonb_array_length(r#>'{stale,boxes}') = 6);
  -- a sale's own functions leave it alone, whatever they are given
  perform pg_temp.no('any: its details changed as an offer', format('select public.agent_offer_correct(%L, ''{"email":"x@example.com","phone":"021 555 0100","seen_docs":"yes","sign":"digital","price":"1","settlement":{"kind":"relative","days":20},"conditions":[],"purchasers":[{"first":"A","last":"B","email":"x@example.com","phone":"021 555 0100"}],"kiwisaver":false,"related":false,"lawyer_approval":false,"nominee":false,"privacy":true}'', ''By phone'')', o), 'cannot be changed');
  perform set_config('offers.fn', 'on', true); perform pg_temp.no('any: its details changed, even inside', format('update public.property_offers set details = ''{}'' where id = %L', o), 'cannot be changed'); perform set_config('offers.fn', '', true);
  perform pg_temp.no('any: sent as he saw it, not as it is', format('select public.agent_doc_release(%L, ''in_person'', %L)', o, was), 'has changed since you opened it');
  -- by link for one with no email
  perform pg_temp.no('any: by link with no email', format('select public.agent_doc_release(%L, ''link'', %L)', o, pg_temp.seen(o)), 'Kit Drsigner has no email');
  g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid;
  perform pg_temp.ck('any: sent once however often it is tapped', (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid = g and (select count(*) = 1 from public.offer_signings where offer_id = o) and (select count(*) = 1 from public.offer_drafts where offer_id = o));
  perform pg_temp.ck('any: what is signed is the file itself', (select x.path = q.path and x.sha256 = q.sha256 from public.offer_drafts x join public.offer_blanks y on y.id = x.blank_id join public.property_documents q on q.id = y.document_id where x.offer_id = o));
  perform pg_temp.ck('any: signers are nobody''s owner and nobody''s buyer', not exists (select 1 from public.offer_signers s join public.offer_signings z on z.id = s.signing_id where z.offer_id = o and s.person_id is not null) and not exists (select 1 from public.property_people where property_id = pid)
    and n0 = (select count(*) from public.crm_property_links) and not exists (select 1 from public.person_links l where l.property_id = pid));
  perform pg_temp.ck('any: the places are remembered, by who signs, and none of its words', (select name = 'Access form' and away_at is null and jsonb_array_length(boxes) = 6 and boxes->0->>'side' = '0' and boxes->0->>'pos' = '1' and not boxes::text like '%Sam%' and not boxes::text like '%' || a1 || '%' from public.doc_forms where print = pg_temp.sha('words')));
  perform public.agent_signing_start(g);
  -- Sam: a signature and a date, no initials asked for, no guides
  perform pg_temp.no('any: tapped before anything is drawn', format('select public.agent_signing_tap(%L, ''sig:sigsam1:s1'')', pg_temp.who(g, 1)), 'Agree to sign');
  perform public.agent_signing_consent(pg_temp.who(g, 1), 'test'); perform pg_temp.no('any: nothing drawn', format('select public.agent_signing_tap(%L, ''sig:sigsam1:s1'')', pg_temp.who(g, 1)), 'Draw your signature');
  perform pg_temp.ck('any: one place for Sam, the date isn''t tapped', (select array_agg(x) from public.offer_sign_required(g, 1) x) = array['sig:sigsam1:s1']);
  r := pg_temp.turn(pg_temp.who(g, 1), false, false); perform pg_temp.ck('any: signed with no initials', not (r->>'complete')::boolean and (select init_png is null and finished_at is not null from public.offer_signers where id = pg_temp.who(g, 1)));
  perform public.agent_signing_consent(pg_temp.who(g, 2), 'test'); perform pg_temp.no('any: Kit has an initials box, so initials are needed', format('select public.agent_signing_marks(%L, %L, null)', pg_temp.who(g, 2), pg_temp.png('A', 300)), 'draw your initials');
  r := pg_temp.turn(pg_temp.who(g, 2), false, true); perform pg_temp.ck('any: the first side has signed', (r->>'complete')::boolean);
  j := public.offer_round_material(g);
  perform pg_temp.ck('any: the copy is told its name, and the date is filled with the day, New Zealand time', j->>'doc' = 'Access form' and j->>'doc_sides' = '2' and (select e->>'kind' = 'name' and e->>'name' = to_char(now() at time zone 'Pacific/Auckland', 'FMDD FMMonth YYYY') from jsonb_array_elements(j->'places') e where e->>'id' = 'date:datsam1:s1')
    and exists (select 1 from jsonb_array_elements(j->'taps') t where t->>'place_id' = 'date:datsam1:s1') and jsonb_array_length(j->'taps') = 4 and (select places from public.offer_signings where id = g) @> '[{"id":"date:datsam1:s1","kind":"date"}]');
  perform pg_temp.lock(g); perform pg_temp.ck('any: two sides, so not final yet', not exists (select 1 from public.offer_agreements where offer_id = o));
  perform pg_temp.no('any: sent again after they signed', format('select public.agent_doc_release(%L, ''in_person'', %L)', o, pg_temp.seen(o)), 'already signed');
  -- a sale's own release and presentation can't be used on one, even on a home with an owner on file
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 1, 'Owen Drowner', '', 'owner');
  perform pg_temp.no('any: a sale''s presentation', format('select public.agent_round_present(%L, ''in_person'', %L, true)', o, pg_temp.sale_places(1, 300)), 'sent from its own page');
  perform pg_temp.no('any: a sale''s release', format('select public.agent_signing_release((select id from public.offer_drafts where offer_id = %L), ''in_person'', ''[[595,842]]'', ''[]'', ''{}'')', o), 'made before signing was added');
  -- a side that has signed is as it was; the other can still be put right
  was := pg_temp.seen(o);
  perform pg_temp.no('any: a signed box moved', format('select public.agent_doc_places(%L, %L, %L)', o, jsonb_build_object('boxes', (select jsonb_agg(case when e->>'id' = 'sigsam1' then e || '{"x":70}' else e end) from jsonb_array_elements(was->'boxes') e)), was), 'They have signed this');
  perform pg_temp.no('any: its name changed', format('select public.agent_doc_places(%L, ''{"name":"Other"}'', %L)', o, was), 'They have signed this');
  perform pg_temp.no('any: the other side taken off', format('select public.agent_doc_places(%L, %L, %L)', o, jsonb_build_object('sides', jsonb_build_array(was#>'{sides,0}')), was), 'They have signed this');
  r := public.agent_doc_places(o, jsonb_build_object('sides', jsonb_set(was->'sides', '{1,0,name}', '"Robin Drowen"')), was); perform pg_temp.ck('any: the other side''s name put right', (r->>'ok')::boolean and r#>>'{doc,sides,1,0,name}' = 'Robin Drowen');
  -- the other side, by link, and they change it
  perform pg_temp.no('any: on without looking', format('select public.agent_doc_present(%L, ''link'', ''[]'', false)', o), 'Look at Round 1');
  perform pg_temp.no('any: a signature put in from outside', format('select public.agent_doc_present(%L, ''link'', ''[{"id":"sig:x:s1","signer":1,"kind":"signature","why":"block","page":1,"x":1,"y":1,"w":50,"h":20}]'', true)', o), 'check the signing places');
  g2 := (public.agent_doc_present(o, 'link', '[]', true, true)->>'id')::uuid; perform pg_temp.ck('any: the same again', (public.agent_doc_present(o, 'link', '[]', true, true)->>'id')::uuid = g2);
  perform pg_temp.ck('any: Round 2 is their own boxes', (select round_no = 2 and side = 'vendor' and jsonb_array_length(places) = 2 and link_changes from public.offer_signings where id = g2) and (select person_id is null and email = 'dr-other@example.com' from public.offer_signers where signing_id = g2));
end $t$;
do $t$   -- their own link, as offer_mail_take makes it and offer-sign uses it
declare o uuid; g2 uuid; m uuid; t jsonb; tok text; ses text; r jsonb; c uuid := gen_random_uuid(); w uuid; st jsonb; ini jsonb;
begin
  select id into o from public.property_offers where buyer_ref = 'Access form'; select id into g2 from public.offer_signings where offer_id = o and round_no = 2; w := pg_temp.who(g2, 1);
  m := public.agent_mail_draft_add(o, 'sign_link', w, array['dr-other@example.com'], '{}', 'For you to sign: Access form', 'Hi Robin [the signing link]', null); perform public.agent_mail_draft_review(m, true);
  t := public.offer_mail_take(m, 'dr'); tok := t->>'token';
  r := public.offer_sign_open(tok, '192.0.2.1', 'test'); perform pg_temp.ck('link: opened, with the document''s name', (r->>'ok')::boolean and r->>'doc' = 'Access form' and r->>'first' = 'Robin');
  perform pg_temp.ck('link: its name for Tim''s notices, by a real link only', public.offer_sign_doc(tok) = 'Access form' and public.offer_sign_doc(repeat('x', 43)) is null and not has_function_privilege('authenticated', 'public.offer_sign_doc(text)', 'execute') and not has_function_privilege('anon', 'public.offer_sign_doc(text)', 'execute'));
  r := public.offer_sign_code(tok, '192.0.2.1'); ses := public.offer_sign_verify(tok, r->>'code', '192.0.2.1', 'test')->>'session'; perform public.offer_sign_consent(tok, ses, '192.0.2.1', 'test');
  st := public.offer_sign_state(tok, ses);
  perform pg_temp.ck('link: what they are given', st#>>'{signing,doc}' = 'Access form' and st#>>'{signing,doc_sides}' = '2' and jsonb_array_length(st#>'{signing,places}') = 2 and st#>'{signing,places}' @> '[{"kind":"date"}]' and st#>'{signing,layers,0,places}' @> '[{"id":"date:datsam1:s1","kind":"name"}]' and st#>'{signing,parties,purchasers}' = '[]' and not st::text like '%sam@example.com%');
  perform public.offer_sign_marks(tok, ses, pg_temp.png('A', 320), ''); perform public.offer_sign_tap(tok, ses, 'sig:sigrob1:s1');
  -- a change, beside Sam's signature. A phone number and a numbered line are only words here
  ini := jsonb_build_array(jsonb_build_object('id', 'chg:' || c || ':s1', 'signer', 1, 'kind', 'initial', 'why', 'change', 'ref', c, 'page', 1, 'x', 330, 'y', 300, 'w', 24, 'h', 14));
  r := public.offer_sign_change(tok, ses, '192.0.2.1', c, 'insert', 1, '{"x":190,"y":302,"size":9,"text":"4. Call 021 555 0177"}', null, ini); perform pg_temp.ck('link: changed', r->>'id' = c::text and r->>'doc' = 'Access form');
  perform pg_temp.no('link: the change needs initials, and none are drawn', format('select public.offer_sign_tap(%L, %L, %L)', tok, ses, 'chg:' || c || ':s1'), 'initials first');
  perform pg_temp.no('link: another signature', format('select public.offer_sign_marks(%L, %L, %L, %L)', tok, ses, pg_temp.png('C', 320), pg_temp.png('B', 200)), 'kept as you first used them');
  perform public.offer_sign_marks(tok, ses, pg_temp.png('A', 320), pg_temp.png('B', 200)); perform public.offer_sign_tap(tok, ses, 'chg:' || c || ':s1');
  r := public.offer_sign_finish(tok, ses, '192.0.2.1', 'test'); perform pg_temp.ck('link: finished', (r->>'complete')::boolean);
  -- the change lifted Sam's signature and its date
  perform pg_temp.lock(g2, '[{"side":"purchaser","signer":1,"who":"Sam Drsigner","kind":"signature","why":"block","page":1,"round":1},{"side":"purchaser","signer":1,"who":"Sam Drsigner","kind":"name","why":"block","page":1,"round":1}]', '[{"side":"purchaser","signer":1,"what":"signature"}]');
  perform pg_temp.ck('any: changed, so it goes back', not exists (select 1 from public.offer_agreements where offer_id = o) and (select status from public.property_offers where id = o) = 'countered' and (select array_agg(x) from public.doc_due((select document_id from public.offer_rounds where signing_id = g2), 'purchaser') x) = array[1]);
end $t$;
do $t$
declare o uuid; g3 uuid; c uuid; r jsonb; pl jsonb; pid uuid; k uuid := gen_random_uuid(); a1 uuid := gen_random_uuid(); d uuid; o2 uuid; m uuid;
begin
  select id, property_id into o, pid from public.property_offers where buyer_ref = 'Access form'; select m1.id into c from public.offer_sign_marks m1 join public.offer_signings g on g.id = m1.signing_id where g.offer_id = o;
  perform pg_temp.no('any: the change not initialled', format('select public.agent_doc_present(%L, ''in_person'', ''[]'', true)', o), 'initials each change');
  pl := (select jsonb_agg(jsonb_build_object('id', 'chg:' || c || ':s' || n, 'signer', n, 'kind', 'initial', 'why', 'change', 'ref', c, 'page', 1, 'x', 300 + 30 * n, 'y', 320, 'w', 24, 'h', 14)) from generate_series(1, 2) n);
  perform pg_temp.no('any: initials away from the change', format('select public.agent_doc_present(%L, ''in_person'', %L, true)', o, (select jsonb_agg(e || '{"y":700}') from jsonb_array_elements(pl) e)), 'go beside it');
  g3 := (public.agent_doc_present(o, 'in_person', pl, true)->>'id')::uuid;
  perform pg_temp.ck('any: Round 3, Sam signs and dates it again, Kit only initials the change', (select array_agg(e->>'id' order by e->>'id') from public.offer_signings g, jsonb_array_elements(g.places) e where g.id = g3) = array(select x from unnest(array['chg:' || c || ':s1', 'chg:' || c || ':s2', 'date:datsam1:s1', 'sig:sigsam1:s1']) x order by x));
  perform public.agent_signing_start(g3); perform pg_temp.turn(pg_temp.who(g3, 1), false, true); perform pg_temp.turn(pg_temp.who(g3, 2), false, true); perform pg_temp.lock(g3);
  perform pg_temp.ck('any: every side has signed the same version: final, and the signed document is that round''s own file', (select a.path = r3.path and a.sha256 = r3.sha256 and a.terms = '{}' and a.date_text = to_char(now() at time zone 'Pacific/Auckland', 'FMDD FMMonth YYYY') from public.offer_agreements a join public.offer_rounds r3 on r3.id = a.round_id where a.offer_id = o and r3.signing_id = g3)
    and (select status from public.property_offers where id = o) = 'accepted' and (select status from public.offer_documents where offer_id = o) = 'agreed' and (select status from public.offer_signings where id = g3) = 'locked');
  perform pg_temp.no('any: nothing more after it is final', format('select public.agent_doc_present(%L, ''in_person'', ''[]'', true)', o), 'Everyone has signed');
  perform pg_temp.no('any: nor withdrawn', format('select public.agent_offer_status(%L, ''withdrawn'', now())', o), 'has been made');
  -- a copy to each who signed, and to nobody else
  m := public.agent_mail_draft_add(o, 'agreed_purchasers', pg_temp.who(g3, 1), array['sam@example.com'], '{}', 'Signed: Access form', 'Here it is', (select jsonb_build_object('path', path, 'sha256', sha256, 'name', 'Access form.pdf') from public.offer_agreements where offer_id = o)); perform pg_temp.ck('any: the copy to Sam', m is not null);
  perform pg_temp.no('any: Sam''s copy to the other side', format('select public.agent_mail_draft_add(%L, ''agreed_purchasers'', %L, array[''dr-other@example.com''], ''{}'', ''x'', ''y'', (select jsonb_build_object(''path'', path, ''sha256'', sha256, ''name'', ''Access form.pdf'') from public.offer_agreements where offer_id = %L))', o, pg_temp.who(g3, 1), o), 'can only go to');
  -- not part of a sale, and found by its name
  perform pg_temp.ck('any: no sign of an offer on the timeline', not exists (select 1 from public.timeline_signs(pid)) and exists (select 1 from public.search_rows() x where x.rid = o and x.k = 'offer' and x.a = 'document' and x.go = 'doc-signer/{pid}/' || o and x.t[1] = 'Access form'));
  perform pg_temp.ck('any: the file can''t be removed, in its own words', public.property_remove_block(pid) = 'A document for signing was made for this file, so this file can''t be removed');
  -- the next one with the same print
  d := pg_temp.filed(pid, 'Other', 'access2.pdf');
  o2 := (public.agent_doc_start(pid, k, jsonb_build_object('name', 'Access form', 'document_id', d, 'sizes', '[[595,842],[842,595]]'::jsonb, 'print', pg_temp.sha('words'), 'sides', jsonb_build_array(jsonb_build_array(jsonb_build_object('id', a1, 'name', 'Pat Drnext', 'email', '')))))->>'offer_id')::uuid;
  perform pg_temp.ck('remembered: the boxes of whoever signs in the same place, and none for the others', (select (doc->>'known')::boolean and jsonb_array_length(doc->'boxes') = 2 and not exists (select 1 from jsonb_array_elements(doc->'boxes') e where e->>'who' <> a1::text) from public.property_offers where id = o2));
  r := public.agent_doc_places(o2, '{"remember":false}', '{"remember":true}'); r := public.agent_doc_release(o2, 'in_person', pg_temp.seen(o2)); perform pg_temp.ck('not remembered: put away, not offered again', (select away_at is not null from public.doc_forms where print = pg_temp.sha('words')));
end $t$;

-- ═══ 3. Any other document, one signer; sent, changed and sent again ═══
do $t$
declare j jsonb; pid uuid; o uuid; g uuid; g2 uuid; a1 uuid := gen_random_uuid(); r jsonb; was jsonb;
begin
  j := public.agent_doc_home(null, '3 Drrun Road, Drvale', true); pid := (j->>'property_id')::uuid;
  o := (public.agent_doc_start(pid, gen_random_uuid(), jsonb_build_object('name', 'Key receipt', 'document_id', pg_temp.filed(pid, 'Other', 'keys.pdf'), 'sizes', '[[595,842]]'::jsonb, 'print', null, 'sides', jsonb_build_array(jsonb_build_array(jsonb_build_object('id', a1, 'name', 'Lee Drkeys', 'email', 'lee@example.com')))))->>'offer_id')::uuid;
  perform pg_temp.ck('one: nothing to know it by, so it isn''t remembered', (select not (doc->>'remember')::boolean from public.property_offers where id = o));
  was := pg_temp.seen(o); perform public.agent_doc_places(o, jsonb_build_object('boxes', jsonb_build_array(pg_temp.box('siglee1', a1::text, 'signature', 300), pg_temp.box('datlee1', a1::text, 'date', 270))), was);
  g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g); perform public.agent_signing_consent(pg_temp.who(g, 1), 'test');
  was := pg_temp.seen(o); perform public.agent_doc_places(o, jsonb_build_object('boxes', jsonb_build_array(pg_temp.box('siglee1', a1::text, 'signature', 320), pg_temp.box('datlee1', a1::text, 'date', 270))), was);
  r := public.agent_doc_release(o, 'in_person', pg_temp.seen(o)); perform pg_temp.ck('one: somebody has begun, so he is asked first', not (r->>'ok')::boolean and r->>'started' = 'Lee Drkeys' and (select status from public.offer_signings where id = g) = 'signing');
  r := public.agent_doc_release(o, 'in_person', pg_temp.seen(o), true); g2 := (r->>'id')::uuid; perform pg_temp.ck('one: sent again, the old one stopped and kept', g2 <> g and (select status from public.offer_signings where id = g) = 'cancelled' and (select void_at is not null from public.offer_signers where signing_id = g) and (select count(*) = 1 from public.offer_drafts where offer_id = o));
  perform public.agent_signing_start(g2); perform public.agent_signing_consent(pg_temp.who(g2, 1), 'test'); perform public.agent_signing_marks(pg_temp.who(g2, 1), pg_temp.png('A', 300), null); perform public.agent_signing_tap(pg_temp.who(g2, 1), 'sig:siglee1:s1');
  -- starting the turn again: the drawing is kept with initials from then on, as it is on an agreement
  perform public.agent_signing_undo(pg_temp.who(g2, 1), 'turn', true); perform pg_temp.no('one: drawn again with no initials', format('select public.agent_signing_marks(%L, %L, null)', pg_temp.who(g2, 1), pg_temp.png('A', 300)), 'draw your initials');
  perform pg_temp.turn(pg_temp.who(g2, 1), false, true); perform pg_temp.lock(g2);
  perform pg_temp.ck('one: final after their round', (select a.sha256 = r1.sha256 from public.offer_agreements a join public.offer_rounds r1 on r1.id = a.round_id where a.offer_id = o) and (select status from public.property_offers where id = o) = 'accepted');
  perform pg_temp.no('one: on to another side', format('select public.agent_doc_present(%L, ''in_person'', ''[]'', true)', o), 'Everyone has signed');
  perform pg_temp.no('one: the signed record changed', format('update public.offer_agreements set path = ''x'' where offer_id = %L', o), ''); perform pg_temp.no('one: the round changed', format('update public.offer_rounds set path = ''x'' where offer_id = %L', o), '');
  -- stopped before anyone signs
  o := (public.agent_doc_start(pid, gen_random_uuid(), jsonb_build_object('name', 'Not wanted', 'document_id', pg_temp.filed(pid, 'Other', 'no.pdf'), 'sizes', '[[595,842]]'::jsonb, 'sides', jsonb_build_array(jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'name', 'Lee Drkeys', 'email', '')))))->>'offer_id')::uuid;
  perform public.agent_offer_status(o, 'withdrawn', now()); perform pg_temp.no('stopped: not sent', format('select public.agent_doc_release(%L, ''in_person'', %L)', o, pg_temp.seen(o)), 'was stopped');
end $t$;

-- ═══ 4. Changed while it is out: what went out is what is read, signed and sealed, until it is sent again ═══
create function pg_temp.mk(addr text, nm text, sides jsonb, boxes jsonb) returns uuid language plpgsql as $$ declare pid uuid; o uuid; begin
  pid := (public.agent_doc_home(null, addr, true)->>'property_id')::uuid;
  o := (public.agent_doc_start(pid, gen_random_uuid(), jsonb_build_object('name', nm, 'document_id', pg_temp.filed(pid, 'Other', 'f.pdf'), 'sizes', '[[595,842]]'::jsonb, 'sides', sides))->>'offer_id')::uuid;
  perform public.agent_doc_places(o, jsonb_build_object('boxes', boxes), pg_temp.seen(o)); return o; end $$;
create function pg_temp.p(i uuid, n text, e text default '') returns jsonb language sql as $$ select jsonb_build_object('id', i, 'name', n, 'email', e) $$;
do $t$
declare o uuid; g uuid; g2 uuid; g3 uuid; s uuid := gen_random_uuid(); k uuid := gen_random_uuid(); t1 uuid := gen_random_uuid(); was jsonb; went jsonb; pl jsonb; r jsonb; c uuid := gen_random_uuid(); ini jsonb; one jsonb; bx jsonb; m jsonb;
begin
  one := jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Sam Drout'))); bx := jsonb_build_array(pg_temp.box('sigsam1', s::text, 'signature', 300), pg_temp.box('datsam1', s::text, 'date', 270));
  -- somebody added to the side that is signing
  o := pg_temp.mk('11 Drrun Road, Drvale', 'Out form', one, bx); g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g);
  went := pg_temp.went(o); was := pg_temp.seen(o);
  r := public.agent_doc_places(o, jsonb_build_object('name', 'Other name', 'sides', jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Sam Drout'), pg_temp.p(k, 'Kit Drout')), jsonb_build_array(pg_temp.p(t1, 'Robin Drafter')))), was);
  perform pg_temp.ck('out: kept, beside what went out', (r->>'ok')::boolean and r#>>'{doc,next,name}' = 'Other name' and jsonb_array_length(r#>'{doc,next,sides,0}') = 2 and pg_temp.went(o) = went and (select buyer_ref from public.property_offers where id = o) = 'Out form');
  perform pg_temp.ck('out: what a signer''s page is told is what went out', public.doc_any_json(o) = '{"doc":"Out form","doc_sides":1}');
  r := public.agent_doc_places(o, '{"name":"Third name"}', was); perform pg_temp.ck('out: a page that hasn''t seen the change is told', not (r->>'ok')::boolean and r->'stale' = '{"name":"Other name"}');
  r := public.agent_doc_places(o, went, pg_temp.seen(o)); perform pg_temp.ck('out: put back as it went, there is no change waiting', (r->>'ok')::boolean and not r->'doc' ? 'next');
  perform public.agent_doc_places(o, '{"name":"Other name"}', went); r := public.agent_doc_leave(o); perform pg_temp.ck('left as it went out: the change has gone', not (r->'doc') ? 'next' and not (select doc ? 'next' from public.property_offers where id = o) and pg_temp.went(o) = went);
  perform pg_temp.ck('left twice: the same', (public.agent_doc_leave(o)->>'ok')::boolean);
  perform public.agent_doc_places(o, jsonb_build_object('sides', jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Sam Drout'), pg_temp.p(k, 'Kit Drout')))), went);
  perform pg_temp.no('out: sent with somebody who has no box', format('select public.agent_doc_release(%L, ''in_person'', %L)', o, pg_temp.seen(o)), 'signature box for Kit Drout');
  perform pg_temp.no('out: sent as it went, not as he has it', format('select public.agent_doc_release(%L, ''in_person'', %L)', o, went), 'since you opened it');
  perform pg_temp.turn(pg_temp.who(g, 1), false, false); m := public.offer_round_material(g);
  perform pg_temp.ck('everyone has signed, not locked yet: a change still waits beside it', (public.agent_doc_places(o, '{"name":"Too late"}', pg_temp.seen(o))->>'ok')::boolean and public.offer_round_material(g) = m and m->>'doc' = 'Out form' and m->'doc_sides' = '1');
  perform pg_temp.lock(g);
  perform pg_temp.ck('final as it went out, with the people who signed, and the unsent change gone, which he is told', (select doc->'left' = 'true' from public.property_offers where id = o) and exists (select 1 from public.offer_agreements a where a.offer_id = o and a.record->>'doc' = 'Out form') and pg_temp.went(o) = went and not (select doc ? 'next' from public.property_offers where id = o)
    and (select jsonb_agg(name) from public.offer_signers where signing_id = g) = (select jsonb_agg(x->>'name') from jsonb_array_elements(went#>'{sides,0}') x));
  -- the second side taken off while the first is signing: it still goes to them
  o := pg_temp.mk('12 Drrun Road, Drvale', 'Two form', one || jsonb_build_array(jsonb_build_array(pg_temp.p(t1, 'Robin Drafter'))), bx || jsonb_build_array(pg_temp.box('sigrob1', t1::text, 'signature', 100)));
  g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g); perform public.agent_doc_places(o, jsonb_build_object('sides', one), pg_temp.seen(o));
  perform pg_temp.turn(pg_temp.who(g, 1), false, false); perform pg_temp.lock(g); perform pg_temp.ck('not final without the second side', not exists (select 1 from public.offer_agreements where offer_id = o) and jsonb_array_length((select doc->'sides' from public.property_offers where id = o)) = 2);
  -- what he put right for the second side while the first was signing is still there once they have, and he is told only about what couldn't stay
  o := pg_temp.mk('13 Drrun Road, Drvale', 'Kept form', one || jsonb_build_array(jsonb_build_array(pg_temp.p(t1, 'Robin Drafter', 'wrong@example.com'))), bx || jsonb_build_array(pg_temp.box('sigrob1', t1::text, 'signature', 100)));
  g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g); went := pg_temp.went(o);
  perform public.agent_doc_places(o, jsonb_build_object('sides', jsonb_set(went->'sides', '{1}', jsonb_build_array(pg_temp.p(t1, 'Robin Drafter', 'right@example.com'), pg_temp.p(k, 'Kit Drout'))), 'boxes', jsonb_build_array(pg_temp.box('sigkit1', k::text, 'signature', 60)) || (went->'boxes')), pg_temp.seen(o)); was := pg_temp.seen(o);
  perform pg_temp.turn(pg_temp.who(g, 1), false, false); perform pg_temp.lock(g); select doc into r from public.property_offers where id = o;
  perform pg_temp.ck('sealed: what he put right for the second side stays, just as he had it', pg_temp.seen(o) = was and not r ? 'next' and not r ? 'left' and r#>>'{sides,1,0,email}' = 'right@example.com' and r#>>'{sides,1,1,name}' = 'Kit Drout');
  r := public.agent_doc_places(o, jsonb_build_object('sides', jsonb_set(was->'sides', '{1,0,email}', '"third@example.com"')), was); perform pg_temp.ck('and a page still open on it carries on', (r->>'ok')::boolean);
  o := pg_temp.mk('14 Drrun Road, Drvale', 'Left form', one || jsonb_build_array(jsonb_build_array(pg_temp.p(t1, 'Robin Drafter', 'wrong@example.com'))), bx || jsonb_build_array(pg_temp.box('sigrob1', t1::text, 'signature', 100)));
  g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g); went := pg_temp.went(o);
  perform public.agent_doc_places(o, jsonb_build_object('name', 'New name', 'sides', jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Sam Married', 'sam@example.com'), pg_temp.p(k, 'Kit Drout')), jsonb_build_array(pg_temp.p(t1, 'Robin Drafter', 'right@example.com'))), 'boxes', jsonb_build_array(pg_temp.box('sigkit1', k::text, 'signature', 60), pg_temp.box('sigsam1', s::text, 'signature', 500), pg_temp.box('sigrob1', t1::text, 'signature', 120))), pg_temp.seen(o));
  perform pg_temp.turn(pg_temp.who(g, 1), false, false); perform pg_temp.lock(g); select doc into r from public.property_offers where id = o;
  perform pg_temp.ck('sealed: what they signed is as they signed it, the rest stays, and he is told', r->>'name' = 'Left form' and jsonb_array_length(r#>'{sides,0}') = 1 and r#>>'{sides,0,0,name}' = 'Sam Drout' and r#>>'{sides,0,0,email}' = went#>>'{sides,0,0,email}' and r#>>'{sides,1,0,email}' = 'right@example.com' and r->'left' = 'true' and not r ? 'next'
    and public.doc_places(r, 'purchaser') = public.doc_places(went, 'purchaser') and (public.doc_places(r, 'vendor')#>>'{0,y}')::numeric = 120 and jsonb_array_length(r->'boxes') = 3);
  r := public.agent_doc_present(o, 'link', '[]', true); perform pg_temp.ck('sent on: to the address he put right, and nothing more to say', (r->>'ok')::boolean and (select email = 'right@example.com' from public.offer_signers where signing_id = (r->>'id')::uuid) and (select not doc ? 'left' from public.property_offers where id = o));
  -- final with only an address put right: nothing to say, and their copy goes to the address he has now
  o := pg_temp.mk('15 Drrun Road, Drvale', 'Mail form', jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Sam Drout', 'old@example.com'))), bx); g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g); went := pg_temp.went(o);
  perform public.agent_doc_places(o, jsonb_build_object('sides', jsonb_set(went->'sides', '{0,0,email}', '"new@example.com"')), pg_temp.seen(o)); perform pg_temp.turn(pg_temp.who(g, 1), false, false); perform pg_temp.lock(g); select doc into r from public.property_offers where id = o;
  perform pg_temp.ck('final with only an address put right: kept, and nothing to tell him', exists (select 1 from public.offer_agreements where offer_id = o) and not r ? 'left' and not r ? 'next' and r#>>'{sides,0,0,email}' = 'new@example.com');
  perform pg_temp.ck('and their copy goes to the address he has now, not the old one', public.offer_mail_allowed(o, 'agreed_purchasers', pg_temp.who(g, 1)) = array['new@example.com'] and public.offer_mail_allowed(o, 'agreed_vendors', pg_temp.who(g, 1)) = '{}');
  -- somebody else typed over them on the same row and never sent: the one who signed gets their copy at their own address, and the other never does
  o := pg_temp.mk('16 Drrun Road, Drvale', 'Swap form', jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Sam Drout', 'sam@example.com'))), bx); g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g);
  perform public.agent_doc_places(o, jsonb_build_object('sides', jsonb_build_array(jsonb_build_array(pg_temp.p(s, 'Zed Drother', 'zed@example.com')))), pg_temp.seen(o)); perform pg_temp.turn(pg_temp.who(g, 1), false, false); perform pg_temp.lock(g); select doc into r from public.property_offers where id = o;
  perform pg_temp.ck('somebody else typed over them: the copy is still only for the one who signed', r#>>'{sides,0,0,name}' = 'Sam Drout' and r#>>'{sides,0,0,email}' = 'sam@example.com' and r->'left' = 'true' and public.offer_mail_allowed(o, 'agreed_purchasers', pg_temp.who(g, 1)) = array['sam@example.com']);
  o := (select p.id from public.property_offers p where p.doc->>'name' = 'Two form');
  -- Round 2 is out: the same
  g2 := (public.agent_doc_present(o, 'in_person', '[]', true)->>'id')::uuid; perform public.agent_signing_start(g2); went := pg_temp.went(o);
  perform pg_temp.no('Round 2 out: the first side still can''t change', format('select public.agent_doc_places(%L, %L, %L)', o, jsonb_build_object('sides', jsonb_set(went->'sides', '{0,0,name}', '"Someone Else"')), pg_temp.seen(o)), 'They have signed this');
  r := public.agent_doc_places(o, jsonb_build_object('sides', jsonb_set(went->'sides', '{1}', jsonb_build_array(pg_temp.p(t1, 'Robin Drafter'), pg_temp.p(k, 'Kit Drout'))), 'boxes', went->'boxes' || jsonb_build_array(pg_temp.box('sigkit1', k::text, 'signature', 60))), pg_temp.seen(o));
  perform pg_temp.ck('Round 2 out: somebody added waits beside it', (r->>'ok')::boolean and pg_temp.went(o) = went);
  r := public.agent_doc_present(o, 'in_person', '[]', true); g3 := (r->>'id')::uuid; perform pg_temp.ck('sent again: what waited is the document now, and both are asked', (r->>'ok')::boolean and not (r->>'existing')::boolean and g3 <> g2 and (select count(*) = 2 from public.offer_signers where signing_id = g3) and (select not doc ? 'next' and jsonb_array_length(doc#>'{sides,1}') = 2 from public.property_offers where id = o) and (select status = 'cancelled' from public.offer_signings where id = g2));
  -- while it is out the other side's email changes: nobody signs again for that
  perform public.agent_doc_places(o, jsonb_build_object('sides', jsonb_set(went->'sides', '{0,0,email}', '"sam-new@example.com"') #- '{1}' || jsonb_build_array(pg_temp.went(o)#>'{sides,1}')), pg_temp.seen(o)); r := public.agent_doc_present(o, 'in_person', '[]', true);
  perform pg_temp.ck('an email of the side that isn''t signing: the same signing, and it is kept', (r->>'existing')::boolean and (r->>'id')::uuid = g3 and (select not doc ? 'next' and doc#>>'{sides,0,0,email}' = 'sam-new@example.com' from public.property_offers where id = o));
  perform public.agent_signing_start(g3); perform pg_temp.turn(pg_temp.who(g3, 1), false, false); perform pg_temp.turn(pg_temp.who(g3, 2), false, false); perform pg_temp.lock(g3); perform pg_temp.ck('and final with all three', exists (select 1 from public.offer_agreements where offer_id = o));
  -- sent again with only another name: it is on what they signed under, so they sign again
  o := pg_temp.mk('13 Drrun Road, Drvale', 'Name one', one, bx); g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_doc_places(o, '{"name":"Name two"}', pg_temp.seen(o)); r := public.agent_doc_release(o, 'in_person', pg_temp.seen(o));
  perform pg_temp.ck('a new name is a new signing', not (r->>'existing')::boolean and (select doc->>'name' = 'Name two' and buyer_ref = 'Name two' and not doc ? 'next' from public.property_offers where id = o));
  -- stopped while a change waits: what he has is the change
  perform public.agent_doc_places(o, '{"name":"Name three"}', pg_temp.seen(o)); perform public.offer_stop_signings(o, null, 'dr', 'stopped'); r := public.agent_doc_places(o, '{"remember":false}', '{"remember":false}'); perform pg_temp.ck('nothing out: the change is the document', r#>>'{doc,name}' = 'Name three' and not (r->'doc') ? 'next');
  -- belt and braces: who signed isn't who is named (put so by hand here; nothing above can)
  o := pg_temp.mk('14 Drrun Road, Drvale', 'Belt form', one, bx); g := (public.agent_doc_release(o, 'in_person', pg_temp.seen(o))->>'id')::uuid; perform public.agent_signing_start(g); perform pg_temp.turn(pg_temp.who(g, 1), false, false);
  perform set_config('offers.fn', 'on', true); update public.property_offers set doc = jsonb_set(doc, '{sides,0,0,name}', '"Someone Else"') where id = o; perform set_config('offers.fn', '', true); perform pg_temp.lock(g);
  perform pg_temp.ck('never final under somebody else''s name', not exists (select 1 from public.offer_agreements where offer_id = o) and exists (select 1 from public.offer_rounds where offer_id = o)); perform pg_temp.no('nor sent on', format('select public.agent_doc_present(%L, ''in_person'', ''[]'', true)', o), 'aren''t the ones named');
  -- nothing here on an ordinary offer
  perform pg_temp.no('an agreement has nothing to leave', format('select public.agent_doc_leave(%L)', (select id from public.property_offers where doc->>'kind' = 'sale' limit 1)), 'No such document');
end $t$;

-- ═══ 5. Somebody else ═══
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000f7","email":"dr-owner@example.com","role":"authenticated","aal":"aal1"}', false) \g /dev/null
select pg_temp.no('someone else: ' || f, format('select public.%s', f), 'Only Tim') from unnest(array['agent_doc_start(gen_random_uuid(), gen_random_uuid(), ''{}'')', 'agent_doc_places(gen_random_uuid(), ''{"name":"x"}'', ''{}'')', 'agent_doc_leave(gen_random_uuid())', 'agent_doc_release(gen_random_uuid(), ''in_person'', ''{}'')', 'agent_doc_present(gen_random_uuid(), ''in_person'', ''[]'', true)']) f \g /dev/null
grant all on res, res_n_seq to authenticated; set role authenticated;
do $t$ begin perform pg_temp.ck('someone else: no form to read', not exists (select 1 from public.doc_forms)); perform pg_temp.no('nor to write', 'insert into public.doc_forms (print, name, pages, sizes, boxes, created_by) values (repeat(''a'', 64), ''x'', 1, ''[[1,1]]'', ''[]'', ''x'')', 'permission denied'); end $t$;
reset role;
select case when ok then '' else 'WRONG: ' || upper(what) end from res where not ok;
select 'checks ' || count(*) filter (where ok) || ' of ' || count(*) from res;
