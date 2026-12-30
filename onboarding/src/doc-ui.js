// Doc signer (migration 123; onboarding/QUICK-LISTING-PLAN.md, part B): a sale and purchase agreement for any address, listed with Tim or not. These are its own pages: the list
// under Documents, Start, and Home and sellers. The offer form, the draft, the signing and the sealing are the offers' own (app.js); an agreement begun here goes back here from
// them. Nothing here sends anything. Rules and words: doc-core.js
//   const DOCUI = window.DOCUI(H)
//     .list()                      Documents: every sale and purchase agreement
//     .start()                     put in the PDF (this agreement's form, or any other document: doc-any.js), or type the address
//     .home(pid)                   a home's own page here: the one being got ready (Home and sellers), else its agreements
//     .facts(pid, oid)             Home and sellers of an offer already filled in
//     .mark(o) .is(oid)            the offers known to have been made here: their way back is here
//     .way(path)                   the way up from an offer's page, or null
//     .leaves(bid, to) .left(bid) .after(b)   the places on a blank: where to go once they are approved
//     .checkHTML(X) .checkWire(X)  the top of a draft: Ready to check          .roundsHTML(X) .roundsWire(X)   the top of a signing page
(function () {
  window.DOCUI = function (H) {
    const D = window.DOC, { $, $$, esc, sb } = H, nm = s => `<span translate="no">${esc(s)}</span>`, KEEP = () => H.keep(), MADE = {};
    const why = (e, t) => H.netErr(e) ? `${t} Check you have signal, then try again.` : `${t ? t + ' ' : ''}${String((e && e.message) || 'Try again').replace(/\.?$/, '.')}`, soft = async (q, none) => { try { const { data, error } = await q; return error ? none : data; } catch (_) { return none; } };
    const call = async (n, a) => { try { const r = await sb.rpc(n, a); return r; } catch (e) { return { error: e }; } }, tidy = s => String(s || '').replace(/\s+/g, ' ').trim();
    const go = (path, instead) => { if (!instead) return H.portalNav(path); H.clean(); H.setAddr(path, 'replace'); return H.portalOpen(path); };
    const loading = t => { H.header(t || 'Doc signer', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>'; };

    // any other document's own pages
    const OTHERS = {}, AWAY = {}, ANY = window.DOCANY(Object.assign({}, H, { go: (p, i) => go(p, i), call, why, share: (b, f) => share(b, f), known: oid => { if (!OTHERS[oid]) { OTHERS[oid] = true; H.chrome(); } } }));
    // the agreement form filed, and the file as it came beside it where a form on it was drawn on
    const saveForm = async (pid, R, btn) => { if (R.original && !R.kept) { await ANY.asItCame(pid, R.original, R.file.name, 'Agreement blank'); R.kept = true; } return H.blankSave(pid, R, t => H.atBtn(btn, t, 'busy')); };

    /* ── what was made here ── */
    const mark = o => { if (o && o.id && o.doc && o.doc.kind === 'sale' && MADE[o.id] !== o.property_id) { MADE[o.id] = o.property_id; H.chrome(); } return o; };
    const is = oid => !!MADE[oid];
    let LEFT = null; const leaves = (bid, to) => { LEFT = { bid, to }; };
    const left = bid => !!LEFT && LEFT.bid === bid;
    const way = path => { const m = /^properties\/([^/]+)\/offers\/([^/]+)(?:\/([^/]+))?$/.exec(path || ''); if (!m) return null;
      if (m[2] === 'blank') return LEFT && LEFT.bid === m[3] ? [LEFT.to, LEFT.to.startsWith('doc-signer') ? 'Home and sellers' : 'Offer'] : null; return !m[3] && MADE[m[2]] ? ['doc-signer', 'Doc signer'] : null; };
    // the blank's places are approved, or left: back to the page he came from; a home that is only on record always comes back here
    const after = async b => { if (LEFT && LEFT.bid === b.id) { const to = LEFT.to; LEFT = null; return go(to), true; }
      const p = ((await soft(sb.from('properties').select('id,profile_only').eq('id', b.property_id), [])) || [])[0]; if (!p || !p.profile_only) return false; go('doc-signer/' + p.id); return true; };

    /* ── the list ── */
    async function read(pid) {
      const at = q => pid ? q.eq('property_id', pid) : q, by = (t, c, o) => H.must(o ? at(sb.from(t).select(c)).order(o, { ascending: false }) : at(sb.from(t).select(c)));
      const [props, offers, drafts, signings, rounds, agreed, ags, gone] = await Promise.all([H.must(pid ? sb.from('properties').select('id,address,profile_only,cycle_at,updated_at,doc_draft').eq('id', pid) : sb.from('properties').select('id,address,profile_only,cycle_at,updated_at,doc_draft')),
        by('property_offers', 'id,property_id,doc,buyer_ref,source,status,suspected_spam,received_at', 'received_at'), by('offer_drafts', 'id,offer_id,number,created_at', 'created_at'), by('offer_signings', 'id,offer_id,side,status,round_no,released_at', 'released_at'),
        by('offer_rounds', 'id,offer_id,doc_round,side,changes,outstanding,signing_id,locked_at', 'locked_at'), by('offer_agreements', 'id,offer_id'), by('agreements', 'id,property_id,status,created_at'), H.propsGone().catch(() => new Set())]);
      const live = (signings || []).filter(g => ['ready', 'signing', 'held'].includes(g.status)).map(g => g.id), signers = live.length ? (await soft(sb.from('offer_signers').select('id,signing_id,position,name,finished_at,void_at').in('signing_id', live), [])) || [] : [];
      return { props: props || [], offers: offers || [], drafts: drafts || [], signings: signings || [], rounds: rounds || [], agreed: agreed || [], ags: ags || [], signers, gone };
    }
    const li = r => `<li>${H.plink(r.to, `<span><strong translate="no">${esc(r.any ? `${r.name}, ${r.address}` : r.address)}</strong><span class="small">${esc(r.paper)}${r.buyer ? `, ${nm(r.buyer)}` : ''}${r.any || r.listed ? '' : `. ${D.NOT_LISTED}.`}</span></span><span class="qk-st${r.hot ? ' hot' : ''}">${esc(r.text)}</span>`, 'qk-ag')}</li>`;
    async function list() {
      const seq = H.seq(); loading('Documents'); const L = D.rows(await read()); if (seq !== H.seq()) return;
      H.main().innerHTML = `<div class="view-pad qk" id="dsList"><div class="p-head"><h1>Documents</h1>${H.plink('doc-signer/new', '+ New', 'btn primary')}</div>${H.repTabs('doc-signer')}
        ${L.length ? `<ul class="qk-ags" id="dsRows">${L.map(li).join('')}</ul>` : '<p class="small" id="dsRows" style="margin-top:12px">Nothing here yet. Tap + New to put in a document.</p>'}</div>`; H.top();
    }

    /* ── Start ── */
    async function start() {
      const seq = H.seq(), S = { pid: '', file: null, pick: null }; H.header('Doc signer', '', 0); H.actions(false);
      H.main().innerHTML = `<div class="view-pad qk" id="dsStart"><h1>Doc signer</h1>
        <button class="ds-drop" type="button" id="dsPut"><b>Put in a document</b><span class="small">PDF from your phone or computer</span></button><input type="file" id="dsFile" accept="application/pdf,.pdf" hidden><p class="small" id="dsFileSay" role="status"></p>
        <div class="card tight" id="dsNextUp"><p class="qk-h">What it does next</p><p style="margin:0"><b>${D.PAPER}</b><br><span class="small">Fills it in with you</span></p><p style="margin:10px 0 0"><b>${D.OTHER}</b><br><span class="small">You place the boxes</span></p></div>
        <div class="card tight"><label class="f" for="dsAddr" style="margin-top:0" id="dsAddrL">Or start with an address</label><input type="text" id="dsAddr" autocomplete="off" maxlength="300"><div id="dsMatch"></div><p class="small" id="dsOn" role="status" hidden>On file.</p></div><div id="dsAny" hidden></div>
        <div class="toolbar"><button class="btn primary" type="button" id="dsNext">Next</button></div></div>`;
      const page = $('#dsStart'), addr = $('#dsAddr'), btn = $('#dsNext'), inp = $('#dsFile'), put = $('#dsPut'), say = $('#dsFileSay'), here = () => page.isConnected && seq === H.seq();
      const onFile = () => { $('#dsOn').hidden = !S.pid; $('#dsMatch').hidden = !!S.pid; };
      addr.addEventListener('input', () => { S.pid = ''; onFile(); });
      const ready = (async () => { const props = (await H.markLeadProps((await soft(sb.from('properties').select('id,address,stage,updated_at,profile_only').order('updated_at', { ascending: false }), [])) || [])) || [];
        if (here()) { S.pick = H.addrPicker({ input: addr, box: $('#dsMatch'), props, attr: 'ds-prop', pick: 'Use this home', differId: 'dsDiffer', onPick: id => { S.pid = id; addr.value = (props.find(p => p.id === id) || {}).address || addr.value; onFile(); owners(); } }); onFile(); } })();
      // any other document: who owns the home it is about, to put in with a tap rather than type
      const owners = async () => { const box = $('#dsOwners'); if (!box) return; box.innerHTML = ''; if (!S.any || !S.pid) return; const pid = S.pid, l = ((await soft(sb.from('property_people').select('id,legal_name,email,role,position').eq('property_id', pid).order('position'), [])) || []).filter(p => (p.role || 'owner') === 'owner' && tidy(p.legal_name)).slice(0, 4); if (!here() || pid !== S.pid || !box.isConnected) return;
        box.innerHTML = l.map((p, i) => `<button class="btn link" type="button" data-dsown="${i}">+ ${nm(p.legal_name)}</button>`).join(''); $$('[data-dsown]', box).forEach(b => b.addEventListener('click', () => { const p = l[+b.dataset.dsown]; S.ask.fill([{ name: tidy(p.legal_name), email: tidy(p.email).toLowerCase() }]); b.remove(); })); };
      const any = P => { S.any = P; const box = $('#dsAny'); box.hidden = !P; $('#dsNextUp').hidden = !!P; $('#dsAddrL').textContent = P ? 'Address' : 'Or start with an address'; box.innerHTML = P ? ANY.askHTML(P) : ''; S.ask = P ? ANY.askWire(P) : null; if (P) owners(); };
      const take = async f => { if (!f) return; put.disabled = btn.disabled = true; S.file = null; any(null); say.className = 'small'; say.textContent = 'Reading it...';
        try { await ANY.check(f); let R = await H.blankRead(f); if (!here()) return;
          if (!R.edition) { const P = await ANY.prepare(R); if (!here()) return; say.innerHTML = `<b>${esc(D.OTHER)}</b><br>${nm(f.name)}`; any(P); return; }
          R = await ANY.flatSale(R); if (!here()) return;
          if (!R.known) { say.textContent = `This is the ${R.edition} edition, which hasn't been checked yet, so it can't be filled in.`; return; }
          S.file = R; const said = D.print(R.places); S.names = said.names; $('#dsNextUp').hidden = true; $('#dsAddrL').textContent = 'Address';
          say.innerHTML = `<b>${esc(D.PAPER)}</b><br>${nm(f.name)}`; if (said.address && !S.pid) { addr.value = said.address; addr.dispatchEvent(new Event('input', { bubbles: true })); } if (!tidy(addr.value)) addr.focus(); }
        catch (e) { if (here()) { say.className = 'small err'; say.textContent = e.message || 'That didn\'t load.'; } }
        finally { put.disabled = btn.disabled = false; } };
      put.addEventListener('click', () => inp.click()); inp.addEventListener('change', () => { const f = (inp.files || [])[0]; inp.value = ''; take(f); });
      ['dragenter', 'dragover'].forEach(t => put.addEventListener(t, e => { e.preventDefault(); put.classList.add('over'); })); ['dragleave', 'drop'].forEach(t => put.addEventListener(t, e => { e.preventDefault(); put.classList.remove('over'); })); put.addEventListener('drop', e => take(((e.dataTransfer && e.dataTransfer.files) || [])[0]));
      btn.addEventListener('click', async () => {
        const a = tidy(addr.value), stop = t => { btn.disabled = false; H.atBtn(btn, t, 'err'); }; if (!S.pid && a.length < 5) { addr.focus(); return stop('Add the address.'); }
        btn.disabled = true; await ready; if (!here()) return; const block = S.pid ? '' : H.pickBlock(S.pick ? S.pick.state() : {}); if (block) return stop(block);
        const no = S.any && S.ask.bad(); if (no) { const i = $(no[0]); if (i) i.focus(); return stop(no[1]); } H.atBtn(btn, 'Starting...', 'busy');
        const r = await call('agent_doc_home', Object.assign({ p_property: S.pid || null, p_address: a }, S.any ? { p_any: true } : {})); if (r.error || !r.data) return stop(why(r.error, 'Not started yet.')); const h = r.data, pid = h.property_id; S.pid = pid;
        if (S.any) { try { const oid = await ANY.begin(pid, S.any, S.ask.read(), t => H.atBtn(btn, t, 'busy')); return here() && go(`doc-signer/${pid}/${oid}`, true); } catch (e) { return here() && stop(e.message || 'It didn\'t save. Tap Next again.'); } }
        // who the form says is selling, only where nobody is on this home yet. He checks them on the next page
        if (S.file && S.names.length && !(h.now.sellers || []).length) await call('agent_doc_save', { p_property: pid, p_offer: null, p: { sellers: S.names.map(n => ({ id: crypto.randomUUID(), name: n, email: '' })) }, p_was: { sellers: [] } });
        if (!S.file) return here() && go('doc-signer/' + pid, true);
        try { const b = await saveForm(pid, S.file, btn); if (!here()) return; leaves(b.id, 'doc-signer/' + pid); return go(`properties/${pid}/offers/blank/${b.id}`, true); } catch (e) { return here() && stop(e.message || 'The form didn\'t save. Tap Next again.'); } });
      H.top();
    }

    /* ── a home's own page here ── */
    // a home in Removed: the file's own notice, with a way to bring it back, and nothing to work on
    const gone = async pid => { try { return (await H.propsGone()).has(pid) && await H.goneShow(pid); } catch (_) { return false; } };
    async function home(pid) {
      const seq = H.seq(); loading(); if (await gone(pid) || seq !== H.seq()) return; const r = await call('agent_doc_read', { p_property: pid, p_offer: null }); if (seq !== H.seq()) return; if (r.error) throw r.error; if (r.data) return draw(r.data, seq);
      const X = await read(pid), p = X.props[0]; if (seq !== H.seq()) return; if (!p || X.gone.has(p.id)) return H.missing(); const L = D.rows(X);
      H.main().innerHTML = `<div class="view-pad qk" id="dsHome"><h1 translate="no">${esc(p.address || 'No address yet')}</h1>${D.listed(p, X.ags) ? '' : `<p class="small">${D.NOT_LISTED}.</p>`}${L.length ? `<ul class="qk-ags" id="dsRows">${L.map(li).join('')}</ul>` : '<p class="small" id="dsRows">No agreements here yet.</p>'}
        <div class="toolbar"><button class="btn ${L.length ? 'ghost' : 'primary'}" type="button" id="dsAgain">Start ${L.length ? 'another' : 'one'}</button>${p.profile_only ? '' : H.plink('properties/' + p.id, 'Property file', 'btn ghost')}</div></div>`; H.top();
      $('#dsAgain').addEventListener('click', async e => { const b = e.currentTarget; b.disabled = true; const q = await call('agent_doc_home', { p_property: pid, p_address: null }); if (seq !== H.seq()) return; if (q.error || !q.data) { b.disabled = false; return H.atBtn(b, why(q.error, 'Not started yet.'), 'err'); } go('doc-signer/' + pid, true); });
    }
    async function facts(pid, oid) { const seq = H.seq(); loading(); AWAY[oid] = await gone(pid); if (AWAY[oid]) return H.chrome(); if (seq !== H.seq()) return; const o = ((await soft(sb.from('property_offers').select('id,doc').eq('id', oid), [])) || [])[0]; if (seq !== H.seq()) return; if (D.isAny(o)) return ANY.open(pid, oid); const r = await call('agent_doc_read', { p_property: pid, p_offer: oid }); if (seq !== H.seq()) return; if (r.error) throw r.error; if (!r.data) return H.missing(); mark({ id: oid, property_id: pid, doc: { kind: 'sale' } }); return draw(r.data, seq); }

    /* ── Home and sellers: it saves as he goes ── */
    async function draw(X, seq) {
      const pid = X.property_id, oid = X.offer_id || null, kid = oid ? `${pid}/${oid}` : pid, path = 'doc-signer/' + kid, now = X.now, had = X.agreed ? {} : KEEP().peek('docs', kid) || {}, v = k => (!X.sent || k === 'sellers') && k in had && had[k] != null ? had[k] : now[k];
      const S = { sellers: JSON.parse(JSON.stringify(v('sellers') || [])) }; if (!S.sellers.length) S.sellers = [{ id: crypto.randomUUID(), name: '', email: '' }]; const KEPT = X.kept || {}, saved = new Set(now.sellers.map(s => s.id));
      // an owner on file isn't taken off here, and one with something signed or sent hanging on them has their name and email put right on the property file. What is still empty can be filled in
      const was = s => now.sellers.find(x => x.id === s.id) || {}, firm = (s, k) => KEPT[s.id] === 'held' && !!tidy(was(s)[k]); now.sellers.filter(s => KEPT[s.id] && !S.sellers.some(x => x.id === s.id)).forEach(s => S.sellers.unshift(Object.assign({}, s))); S.sellers.forEach(s => ['name', 'email'].forEach(k => { if (firm(s, k)) s[k] = was(s)[k]; })); const lw = v('lawyer') || {}, hasL = D.bad('lawyer', lw) || Object.keys(lw).some(k => lw[k]), off = X.sent ? ' disabled' : '', mails = X.sent && !X.agreed, offE = X.sent && !mails ? ' disabled' : '';
      const [blanks, file] = await Promise.all([H.blanks(pid), hasL ? null : H.fileLawyer(pid)]); if (seq !== H.seq()) return; const usable = H.blankUse(blanks), wait = !usable && blanks.find(b => b.edition_checked);
      H.header(now.address, '', 0); H.main().innerHTML = `<div class="view-pad qk" id="dsFacts"><h1>Home and sellers</h1>${X.listed ? '' : `<p class="small" id="dsNot">${D.NOT_LISTED}.</p>`}${X.sent ? '<div class="card note tight" id="dsSent"><p class="small" style="margin:0">This has gone to be signed, so the home and the sellers can\'t change.' + (mails ? ' A seller\'s email still can.' : '') + '</p></div>' : ''}<div id="dsTop" hidden></div>
        <div class="card tight">${X.readdress && !X.sent ? `<label class="f" for="dsAddress" style="margin-top:0">Address</label><input type="text" id="dsAddress" autocomplete="off" maxlength="300" value="${esc(v('address') || '')}">` : `<p class="qk-h">Address</p><p id="dsAddress" translate="no" style="margin:0">${esc(now.address)}</p>`}
          <label class="f" for="dsLegal">Legal description</label><input type="text" id="dsLegal" autocomplete="off" maxlength="1000" value="${esc(v('legal') || '')}"${off}><label class="f" for="dsTitle">Title</label><input type="text" id="dsTitle" autocomplete="off" maxlength="200" value="${esc(v('title') || '')}"${off}><p class="small" id="dsLook" role="status"></p></div>
        <div class="card tight" id="dsSellersCard"><p class="qk-h">Sellers' full legal names</p><div id="dsSellers"></div>${X.sent ? '' : '<button class="btn link" type="button" id="dsAdd">+ Add another seller</button>'}</div>
        <div class="card tight" id="dsLawyerCard"><p class="qk-h">Sellers' lawyer</p>${hasL || X.sent ? '' : file ? `<p class="small" id="dsFileLawyer">${nm([file.person, file.firm].filter(Boolean).join(', '))}, from your agency agreement.</p>` : ''}
          ${X.sent ? '' : '<details class="sg-fold" id="dsPick"><summary>Choose from Lawyers</summary><label class="sr" for="dsFind">Name or firm</label><input type="text" id="dsFind" autocomplete="off" placeholder="Name or firm" data-nodirty><div id="dsFound"></div></details>'}
          <details class="sg-fold" id="dsLawyer"${hasL ? ' open' : ''}><summary>${hasL ? 'Their details' : 'Type them in'}</summary>${[['person', 'Lawyer', 200], ['firm', 'Firm', 200], ['email', 'Email', 254], ['phone', 'Phone', 40]].map(([k, l, n]) => `<label class="f" for="dsL_${k}">${l}</label><input type="${k === 'email' ? 'email' : k === 'phone' ? 'tel' : 'text'}" id="dsL_${k}" autocomplete="off" maxlength="${n}" value="${esc(lw[k] || '')}"${off}>`).join('')}</details></div>
        <div class="card tight" id="dsHolder" role="radiogroup" aria-labelledby="dsHolderH"><p class="qk-h" id="dsHolderH">Who holds the deposit?</p><div class="choices">${D.HOLDERS.map(([k, l]) => `<label class="choice"><input type="radio" name="dsHolder" value="${k}"${v('holder') === k ? ' checked' : ''}${off}><span class="mark"></span><span><span class="ct">${esc(l)}</span></span></label>`).join('')}</div></div>
        <div class="card tight" id="dsBlank"><p class="qk-h">The agreement form</p>${usable ? `<p style="margin:0" id="dsBlankOk">${nm(usable.file_name)}</p>` : `<div class="toolbar" style="margin:0"><button class="btn ghost" type="button" id="dsBlankGo">${wait ? 'Check the places on it' : 'Put in the REINZ form'}</button></div>`}${usable || wait ? '<button class="btn link" type="button" id="dsBlankNew">Put in another</button>' : ''}<input type="file" id="dsFile" accept="application/pdf,.pdf" hidden></div>
        <div id="dsSlot"></div><div class="toolbar"><button class="btn primary" type="button" id="dsGo">${oid ? X.sent ? 'Back to the offer' : 'Make the draft' : 'Next'}</button>${oid ? '' : '<button class="btn link" type="button" id="dsDrop">Take it off the list</button>'}</div></div>`;
      const page = $('#dsFacts'), here = () => page.isConnected && seq === H.seq(), val = q => { const e = $(q); return e && 'value' in e ? e.value : ''; }, btn = $('#dsGo');
      const pull = () => { $$('[data-dsp]', page).forEach(c => { const s = S.sellers[+c.dataset.dsp]; s.name = $('[data-k=name]', c).value; s.email = $('[data-k=email]', c).value; }); return D.sellers(S.sellers, saved); };
      const drawS = () => { $('#dsSellers').innerHTML = S.sellers.map((s, i) => `<div class="qk-owner" data-dsp="${i}"><label class="f" for="dsN${i}">${S.sellers.length > 1 ? `Seller ${i + 1}: full legal name` : 'Full legal name'}</label><input type="text" id="dsN${i}" data-k="name" autocomplete="off" maxlength="200" value="${esc(s.name || '')}"${off}${firm(s, 'name') ? ' readonly style="background:var(--bg)"' : ''}><label class="f" for="dsE${i}">Email</label><input type="email" id="dsE${i}" data-k="email" autocomplete="off" maxlength="254" value="${esc(s.email || '')}"${offE}${firm(s, 'email') ? ' readonly style="background:var(--bg)"' : ''}>${KEPT[s.id] ? `<p class="small" data-dskept="${i}" style="margin:6px 0 0">On file as an owner. ${KEPT[s.id] === 'held' ? 'Change or take them off' : 'Take them off'} on ${H.plink('properties/' + pid, 'the property file')}.</p>` : ''}${S.sellers.length > 1 && !X.sent && !KEPT[s.id] ? `<button class="btn link" type="button" data-dsrm="${i}">Remove</button>` : ''}</div>`).join('');
        $$('[data-dsrm]', page).forEach(b => b.addEventListener('click', () => { pull(); S.sellers.splice(+b.dataset.dsrm, 1); drawS(); })); };
      const lawyer = () => { const l = {}; ['firm', 'person', 'email', 'phone'].forEach(k => { const t = tidy(val('#dsL_' + k)); if (t) l[k] = k === 'email' ? t.toLowerCase() : t; }); return l; }, holder = () => ($('[name=dsHolder]:checked', page) || {}).value || '';
      const readIt = () => { if (X.sent) return { sellers: pull() }; const o = { legal: tidy(val('#dsLegal')), title: tidy(val('#dsTitle')), sellers: pull(), lawyer: lawyer(), holder: holder() }; if (X.readdress) o.address = tidy(val('#dsAddress')); return o; };
      drawS(); H.top(); if (X.sent) btn.addEventListener('click', () => go(`properties/${pid}/offers/${oid}`)); if (X.agreed) return;
      const srv = X.sent ? { sellers: now.sellers } : { legal: now.legal, title: now.title, sellers: now.sellers, lawyer: now.lawyer, holder: now.holder }; if (X.readdress && !X.sent) srv.address = now.address;
      KEEP().mount({ kind: 'docs', id: kid, name: now.address, path, srv, slot: '#dsSlot', area: '#dsFacts', top: '#dsTop', bare: true, at: X.sent ? { sellers: '#dsSellers' } : Object.assign({ legal: '#dsLegal', title: '#dsTitle', sellers: '#dsSellers', lawyer: '#dsLawyer', holder: '#dsHolder' }, X.readdress ? { address: '#dsAddress' } : {}), read: readIt, saved: v => (v.sellers || []).forEach(s => saved.add(s.id)), draw: () => { if (here()) (oid ? facts(pid, oid) : home(pid)); } }); if (X.sent) return;
      $('#dsAdd').addEventListener('click', () => { pull(); S.sellers.push({ id: crypto.randomUUID(), name: '', email: '' }); drawS(); $(`#dsN${S.sellers.length - 1}`).focus(); });
      picker(page); if (!oid) dropWire();
      // what the public record says, only into a box still empty. He checks it
      (async () => { const look = $('#dsLook'), L = $('#dsLegal'), T = $('#dsTitle'), empty = !tidy(L.value) || !tidy(T.value), a = now.address; if (!/\d/.test(a)) return; if (empty) look.textContent = 'Looking it up...';
        let r = null; try { r = await H.crFetch(a, pid, false, !empty); } catch (_) { } if (!here()) return; const got = f => String((((r && r.result && r.result.status === 'ok' && r.result.values) || []).find(x => x.field === f) || {}).value || '').trim(), g = { legal_description: got('legal_description'), title_ref: got('title_ref') };
        let put = 0; [[L, 'legal_description'], [T, 'title_ref']].forEach(([el, f]) => { if (g[f] && !tidy(el.value)) { el.value = g[f]; put++; } }); const same = [[L, 'legal_description'], [T, 'title_ref']].some(([el, f]) => g[f] && tidy(el.value) === tidy(g[f]));
        look.textContent = same ? 'Looked up. Check it before you use it.' : empty && !put ? 'Not found on the public record. Type them in.' : ''; if (put) page.dispatchEvent(new Event('change')); })();
      // the form itself
      const inp = $('#dsFile'), bgo = $('#dsBlankGo'), bnew = $('#dsBlankNew'), to = b => { leaves(b, path); go(`properties/${pid}/offers/blank/${b}`); };
      if (bgo) bgo.addEventListener('click', () => wait ? to(wait.id) : inp.click()); if (bnew) bnew.addEventListener('click', () => inp.click());
      inp.addEventListener('change', async () => { const f = (inp.files || [])[0], b = bgo || bnew; inp.value = ''; if (!f) return; b.disabled = true; H.atBtn(b, 'Reading it...', 'busy');
        try { const R = await ANY.flatSale(await H.blankRead(f)); if (!R.known) throw new Error(R.edition ? `This is the ${R.edition} edition, which hasn't been checked yet, so it can't be filled in.` : 'That isn\'t the REINZ sale and purchase agreement.'); const x = await saveForm(pid, R, b); if (here()) to(x.id); } catch (e) { b.disabled = false; if (here()) H.atBtn(b, e.message || 'That didn\'t load.', 'err'); } });
      btn.addEventListener('click', async () => {
        const f = Object.assign({ address: now.address }, readIt()), hole = D.bad('sellers', f.sellers), no = D.short(f) || (hole ? { box: 'sellers', text: hole } : null), el = no && $({ address: '#dsAddress', sellers: '#dsSellers', lawyer: '#dsLawyer', holder: '#dsHolder' }[no.box]);
        if (no) { H.atBtn(btn, no.text, 'err'); if (no.box === 'lawyer') el.open = true; el.scrollIntoView({ block: 'center' }); const i = el.matches('input') ? el : $('input', el); if (i) i.focus({ preventScroll: true }); return; }
        if (!oid) return go(path + '/offer'); btn.disabled = true; H.atBtn(btn, 'Making the draft...', 'busy'); await KEEP().flushAll(); if (!here()) return;
        if (Object.keys(KEEP().peek('docs', kid) || {}).length) { btn.disabled = false; return H.atBtn(btn, 'Not saved yet. See the top of the page.', 'err'); }
        try { const d = await H.redraft(oid); if (here()) go(`properties/${pid}/offers/${oid}/draft/${d}`, true); } catch (e) { btn.disabled = false; if (here()) H.atBtn(btn, e.message || 'That didn\'t draft.', 'err'); } });
      function dropWire() { const b = $('#dsDrop'); b.addEventListener('click', async () => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = 'Tap again to take it off'; return; } b.disabled = true; const r = await call('agent_doc_drop', { p_property: pid }); if (r.error) { b.disabled = false; return H.atBtn(b, why(r.error, 'Not taken off.'), 'err'); } KEEP().drop('docs', kid); if (here()) go('doc-signer', true); }); }
    }
    // the Lawyers list (Professionals), a few at a time as he types
    function picker(page) {
      const box = $('#dsPick'), find = $('#dsFind'), out = $('#dsFound'); let rows = null;
      const show = () => { if (!rows) return; const L = D.lawyers(rows, find.value).slice(0, 8); out.innerHTML = L.length ? L.map((l, i) => `<button class="of-row" type="button" data-dsl="${i}"><span class="of-r1"><strong translate="no">${esc(l.person || l.firm)}</strong></span>${l.person && l.firm ? `<span class="small" translate="no">${esc(l.firm)}</span>` : ''}</button>`).join('') : '<p class="small">Nobody by that name. Type them in below.</p>';
        $$('[data-dsl]', out).forEach(b => b.addEventListener('click', () => { const l = L[+b.dataset.dsl]; ['person', 'firm', 'email', 'phone'].forEach(k => { $('#dsL_' + k).value = l[k] || ''; }); $('#dsLawyer').open = true; $('#dsLawyer > summary').textContent = 'Their details'; const f = $('#dsFileLawyer'); if (f) f.remove(); box.open = false; page.dispatchEvent(new Event('change')); })); };
      box.addEventListener('toggle', async () => { if (!box.open) return; find.focus(); if (rows) return; out.innerHTML = '<p class="small">Loading...</p>'; const r = await call('agent_professionals', {}); if (!page.isConnected) return; if (r.error || !r.data) { out.innerHTML = '<p class="small">The list didn\'t load. Type them in below.</p>'; return; } rows = r.data.rows || []; show(); });
      find.addEventListener('input', e => { e.stopPropagation(); show(); });
    }

    /* ── the top of a draft: Ready to check ── */
    const row = (k, t) => t ? `<div class="qk-row"><span class="ds-k">${esc(k)}</span><span class="ds-v" translate="no">${esc(t)}</span></div>` : '';
    // X: { o, d, p, facts, price, settle, approved, can, why }
    const checkHTML = X => { const dd = X.o.details || {}, b = dd.entity || D.and((dd.purchasers || []).map(p => tidy(`${p.first || ''} ${p.last || ''}`)).filter(Boolean)), s = D.and(D.sellers(((X.facts || {}).now || {}).sellers).map(x => x.name));
      return `<div class="card qk-rows" id="dsReady"><h2 style="margin-top:0">Agreement for sale and purchase</h2>${row('Home', X.p.address)}${row('Sellers', s)}${row('Buyers', b)}${row('Price', X.price)}${row('Settlement', X.settle)}</div>
        <div class="toolbar no-print" id="dsReadyBar"><button class="btn primary" type="button" id="dsSend">Send it to sign</button><button class="btn ghost" type="button" id="dsShare">Save or share the PDF</button><button class="btn ghost" type="button" id="dsChange" aria-expanded="false" aria-controls="dsChangeBox">Change something</button></div>
        <div class="toolbar no-print" id="dsChangeBox" hidden>${H.plink(`doc-signer/${X.o.property_id}/${X.o.id}`, 'Home and sellers', 'btn ghost')}${H.plink(`properties/${X.o.property_id}/offers/${X.o.id}/correct`, 'The offer', 'btn ghost')}</div>`; };
    function checkWire(X) {
      const c = $('#dsChange'); c.addEventListener('click', () => { const b = $('#dsChangeBox'); b.hidden = !b.hidden; c.setAttribute('aria-expanded', String(!b.hidden)); });
      const s = $('#dsShare'); s.addEventListener('click', () => share(s, X.file)); const b = $('#dsSend');
      b.addEventListener('click', async () => { if (X.approved && !X.stale) return X.sign(); const no = X.why(); if (no) { H.atBtn(b, no, 'err'); const n = $('#drNeeds'); if (n && !X.stale) n.scrollIntoView({ block: 'start' }); return; }
        b.disabled = true; H.atBtn(b, 'Approving...', 'busy'); try { await X.approve(); X.sign(); } catch (e) { b.disabled = false; H.atBtn(b, e.message || 'That didn\'t save.', 'err'); } });
    }
    // the phone's own Share where it has one for a file, else a saved copy. file: async () => ({ bytes, name })
    async function share(btn, file) {
      btn.disabled = true; try { const f = await file(), F = new File([f.bytes], f.name, { type: 'application/pdf' }); if (navigator.canShare && navigator.canShare({ files: [F] })) { try { await navigator.share({ files: [F] }); return; } catch (e) { if (e && e.name === 'AbortError') return; } } H.saveFile(f.bytes, f.name); }
      catch (e) { H.atBtn(btn, e.message || 'That didn\'t open.', 'err'); } finally { btn.disabled = false; } }

    /* ── the top of a signing page: every round of this agreement, and what is next ── */
    // X: { o, g, rounds, signings, signers, agreement, price(n), next: { text, go }, remind: { text, go }, file }
    const LIVE = ['ready', 'signing', 'held', 'complete'], WHO = { vendor: 'seller', purchaser: 'buyer' };
    function roundsHTML(X) {
      const out = [], seen = new Set(), of = (X.rounds || []).find(r => r.signing_id === X.g.id), docId = X.g.document_id || (of && of.document_id) || null;   // this document's own rounds: an earlier one closed for a fresh copy isn't among them
      const card = (n, g, r) => { const P = (X.signers || []).filter(s => g && s.signing_id === g.id && !s.void_at).sort((a, b) => a.position - b.position), side = (r || g).side; return `<div class="card qk-rows" data-dsround="${n}"><h2 style="margin-top:0">Round ${n}${n > 1 && r && r.changes ? ', counteroffer' : ''}</h2>${P.map(s => `<div class="qk-row"><span>${nm(s.name)}, ${WHO[side]}</span><span class="${r || s.finished_at ? 'qk-ok' : 'small'}">${r || s.finished_at ? 'Signed' : LIVE.includes(g.status) ? 'Waiting' : 'Stopped'}</span></div>`).join('')}${row('Price', X.price(n))}${r ? '<p class="small" style="margin:8px 0 0">Sealed. It can\'t change now.</p>' : ''}</div>`; };
      (X.rounds || []).filter(r => docId && r.document_id === docId).sort((a, b) => a.doc_round - b.doc_round).forEach(r => { seen.add(r.signing_id); out.push(card(r.doc_round, (X.signings || []).find(g => g.id === r.signing_id), r)); });
      (X.signings || []).filter(g => !seen.has(g.id) && (g.id === X.g.id || (docId && g.document_id === docId && ['ready', 'signing', 'held', 'complete'].includes(g.status)))).forEach(g => out.push(card(g.round_no || 1, g, null)));
      return `<div id="dsRounds">${out.join('')}</div><div class="toolbar no-print" id="dsRoundsBar">${X.next ? `<button class="btn primary" type="button" id="dsNextStep">${esc(X.next.text)}</button>` : ''}${X.remind ? `<button class="btn ${X.next ? 'ghost' : 'primary'}" type="button" id="dsRemind" translate="no">${esc(X.remind.text)}</button>` : ''}<button class="btn ghost" type="button" id="dsShare">Save or share the PDF</button>${H.plink('doc-signer', 'Back to Documents', 'btn ghost')}</div>`;
    }
    function roundsWire(X) { const n = $('#dsNextStep'), r = $('#dsRemind'), s = $('#dsShare'); if (n) n.addEventListener('click', () => X.next.go()); if (r) r.addEventListener('click', () => X.remind.go(r)); s.addEventListener('click', () => share(s, X.file)); }

    // is this home here because of an agreement made here (and nothing else)?
    const made = async pid => { const [a, b] = await Promise.all([soft(sb.from('properties').select('id,doc_draft').eq('id', pid), []), soft(sb.from('property_offers').select('id,doc').eq('property_id', pid), [])]); return ((a || [])[0] || {}).doc_draft || (b || []).some(o => o.doc && !D.isAny(o)) ? 'sale' : (b || []).some(D.isAny) ? 'any' : ''; };
    return { other: oid => !!(OTHERS[oid] || AWAY[oid]), list, start, home, facts, mark, is, leaves, left, after, way, made, checkHTML, checkWire, roundsHTML, roundsWire, anyKeeps: ANY.keeps };
  };
})();
