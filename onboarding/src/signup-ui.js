// The appraisal's last page, "The finer details" (119; Tim, 28 December 2026: "essentially a sign up page", signed "through tapping a button", his fee
// typed in while he sits with them). The rules and words are signup-core.js's (SGN), the fee's figures fee-core.js's (FEE), and the agreement is
// the home's ordinary one: its own draft, its own fee, the same checks as signing by hand. The database decides who may see any of it, every time.
//   const SGU = window.SIGNUI(H)
//     .feeBox(host, o)   the fee's boxes and what it comes to. o: { id, fee, prices, changed(fee) }. Returns { read() }
//     .settings()        "Your usual fee and the summaries": his private usual figures, and the short summary of each part of the terms, for him to tick
//     .usual()           Promise of his usual figures ({} when there are none, or they can't be read)
//     .card(host, rec, sd)   his card on a sent appraisal: who asked, the fee, and opening the page for one owner at a distance
//     .present(rec, o)   the page while he presents: his fee typed in there, the terms, and each owner's own code and tap. o: { doc, names }
//     .vendor(o)         a seller's own link: locked until he opens it. o: { doc, sid, d, c, ranges, reach }
//     .ask(o)            "Request a fee discussion" at the foot of page two: the four questions. o: { doc, sid, names(), send(p), reach, tim, open() }
(function () {
  window.SIGNUI = function (H) {
    const S = window.SGN, F = window.FEE, { $, $$, esc, sb } = H, nm = s => `<span translate="no">${esc(s)}</span>`;
    const cash = n => '$' + Number(n).toLocaleString('en-NZ', Number.isInteger(n) ? {} : { minimumFractionDigits: 2, maximumFractionDigits: 2 }), first = p => String((p && (p.pref_name || p.legal_name)) || '').trim().split(/\s+/)[0] || 'they';
    const and = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1], said = e => String((e && e.message) || 'try again').replace(/\.?$/, '.'), has = f => Object.keys(F.pick(f)).some(k => k !== 'aboveType');
    const nosignal = (e, t) => H.netErr(e) ? `${t} There's no signal. Try again when you have it.` : `${t} ${said(e)}`;

    /* ── the fee's boxes: his alone, on every page that has them ── */
    // every figure can be changed for one seller, below the usual one too, and nothing blocks it
    function feeBox(host, o) {
      let f = Object.assign({ aboveType: 'pct' }, F.pick(o.fee)); const id = k => `${o.id}_${k}`;
      let two = +String(f.thr2 || '').replace(/[^0-9.]/g, '') > 0 || !!f.pct2, least = !!f.min;
      const box = (k, label, ph) => `<div><label class="f" for="${id(k)}">${label}</label><input type="text" id="${id(k)}" data-fee="${k}" inputmode="decimal" maxlength="20" autocomplete="off" placeholder="${ph}" value="${esc(f[k] || '')}"${o.quiet ? ' data-nodirty' : ''}></div>`;
      const read = () => { host.querySelectorAll('[data-fee]').forEach(i => { f[i.dataset.fee] = i.value.trim(); }); const g = Object.assign({}, f); if (g.aboveType === 'none') ['thr', 'pct', 'aboveAmt', 'thr2', 'pct2'].forEach(k => delete g[k]); else if (g.aboveType === 'amount') ['pct', 'thr2', 'pct2'].forEach(k => delete g[k]); else { delete g.aboveAmt; if (!two) { delete g.thr2; delete g.pct2; } } if (!least) delete g.min; return F.pick(g); };
      const comes = () => { const g = read(), miss = F.missing(g), at = host.querySelector('[data-fee-out]'), P = (o.prices && o.prices.length ? o.prices : [500000, 750000, 1200000]);
        at.innerHTML = miss ? `<p class="small">${has(g) ? `Still to fill in: ${esc(miss)}.` : 'Fill these in to see what it comes to at a few sale prices.'}</p>` : `<p class="small" style="margin:0 0 4px"><strong>What it comes to</strong></p><ul class="sg-rows">${P.map(p => `<li><span>${cash(p)} sale</span><span>${cash(F.at(g, p))} + GST</span></li>`).join('')}</ul>`; };
      const draw = focus => {
        const flat = f.aboveType === 'none', amt = f.aboveType === 'amount';
        host.innerHTML = `<div class="sg-fee"><div class="${flat ? '' : 'row2'}">${box('flat', flat ? 'The fee' : 'Fee', '$')}${flat ? '' : box('thr', 'For a price up to', '$')}</div>${flat ? '' : amt ? box('aboveAmt', 'Then, above that price, a further', '$') : box('pct', 'Then, percentage of the part above that', 'For example 2')}
          ${flat || amt || !two ? '' : `<div class="row2">${box('thr2', 'Up to', '$')}${box('pct2', 'Then, percentage above that', 'For example 1.5')}</div>`}${least ? box('min', 'Never less than', '$') : ''}
          <div class="sg-acts">${flat || amt ? `<button type="button" class="btn link" data-fee-do="pct">Use a rate above a price instead</button>` : `${two ? '<button type="button" class="btn link" data-fee-do="one">Take the second rate off</button>' : H.pill('data-fee-do="two"', 'Add another rate')}<button type="button" class="btn link" data-fee-do="flat">Use one flat fee instead</button>`}</div><div data-fee-out role="status"></div></div>`;
        host.querySelectorAll('[data-fee]').forEach(i => i.addEventListener('input', () => { comes(); if (o.changed) o.changed(read()); }));
        host.querySelectorAll('[data-fee-do]').forEach(b => b.addEventListener('click', () => { read(); const d = b.dataset.feeDo; if (d === 'two') two = true; if (d === 'one') two = false; if (d === 'flat') f.aboveType = 'none'; if (d === 'pct') f.aboveType = 'pct'; draw(d === 'two' ? 'thr2' : d === 'one' ? 'pct' : 'flat'); if (o.changed) o.changed(read()); host.dispatchEvent(new Event('change', { bubbles: true })); }));
        comes(); if (focus) { const i = host.querySelector(`[data-fee="${focus}"]`); if (i) i.focus(); }
      };
      draw(); return { read };
    }
    let USUAL = null;
    async function usualRead() { const d = await H.must(sb.from('signup_settings').select('*')); const r = Array.isArray(d) ? d[0] : d; return { usual: F.pick((r || {}).usual || {}), kicker: (r || {}).kicker || {} }; }
    const usual = async () => { try { USUAL = (await usualRead()).usual; } catch (_) { USUAL = USUAL || {}; } return USUAL; };

    /* ── the agreement's own words ── */
    const TEXT = {};
    // null when this version's wording isn't there: then nothing can be agreed on this page
    const textOf = v => TEXT[v] = TEXT[v] || (async () => { if (!/^[A-Za-z0-9._-]+$/.test(String(v))) return null; const r = await fetch(new URL(`agreement-${v}.json`, H.assets())); if (!r.ok) throw new Error('No answer'); const t = await r.json(); return t && t.version === v && Array.isArray(t.clauses) ? t : null; })().catch(e => { delete TEXT[v]; throw e; });
    const exact = (part, text) => S.clausesOf(part, text).map(c => `<h5>${esc(c.n)} ${esc(c.title)}</h5>${c.items.map(i => `<p>${i.n ? `<b>${esc(i.n)}</b> ` : ''}${esc(i.t)}</p>`).join('')}`).join('');

    /* ── his private page: the usual fee, and the summaries ── */
    async function settings() {
      H.header('Your usual fee', '', 0); H.actions(false); document.body.classList.remove('apv-present'); H.main().innerHTML = '<div class="loading">Loading...</div>'; const seq = H.seq(), ver = H.version, flag = '<span class="agent-flag af-plain">Only you see this</span>';
      let U, rows, text = null, bad = null; try { [U, rows, text] = await Promise.all([usualRead(), H.must(sb.from('agreement_summaries').select('*').eq('agreement_version', ver)), textOf(ver)]); } catch (e) { bad = e; } if (seq !== H.seq()) return;
      if (bad || !text) { H.main().innerHTML = `<div class="view-pad" id="sgSet">${flag}<h1>This didn't open</h1><p class="lede">${H.netErr(bad) ? 'This needs signal. Try again when you have it.' : 'Try again.'}</p></div>`; return H.top(); }
      const G = H.guide(), had = n => (rows || []).find(r => r.part === n), ticked = () => (rows || []).filter(r => r.checked_at).length;
      H.main().innerHTML = `<div class="view-pad" id="sgSet">${flag}<h1>Your usual fee</h1><p class="lede">Each new appraisal starts with these, in step 7, and you can change any of them for one seller. Before GST.</p>
        <section class="card"><div id="sgUsual"></div><p class="small" id="sgUsualNote" role="status"></p></section>
        <h2 id="sgSumH">The agreement, in short</h2><p class="small">What sellers read on the last page, before they open the exact wording. They see a summary only once you've ticked it. One you haven't ticked shows the exact wording alone. These belong to agreement ${esc(ver.split('-')[0])}. <strong id="sgCount">${ticked()} of ${S.PARTS.length} ticked.</strong></p>
        ${S.PARTS.map(p => { const r = had(p.n), d = r || S.draftOf(p, G); return `<section class="card sg-sum" data-sum="${p.n}"><h3>${esc(S.titleOf(p, text))}</h3><p class="small">${esc(S.clauseWords(p))}</p><label class="f" for="sgG${p.n}">In one line</label><textarea id="sgG${p.n}" data-gist rows="2" maxlength="400" data-nodirty>${esc(d.gist)}</textarea><label class="f" for="sgM${p.n}">More <span class="opt">(each line is its own point)</span></label><textarea id="sgM${p.n}" data-more rows="4" maxlength="4000" data-nodirty>${esc(d.more)}</textarea>
          <details class="sg-fold"><summary>The exact wording</summary><div class="sg-exact">${exact(p, text)}</div></details><label class="aps-show"><input type="checkbox" data-ok data-nodirty${r && r.checked_at ? ' checked' : ''}> I've checked this. Sellers can see it.</label><p class="small" data-note role="status">${r && r.checked_at ? `Ticked ${esc(H.when(r.checked_at))}` : r ? 'Not ticked' : p.n < 8 ? 'A draft, from your plain-English guide' : 'A draft. Check it against the exact wording.'}</p></section>`; }).join('')}</div>`;
      let t = null, going = Promise.resolve(), last = JSON.stringify(U.usual);
      const save = () => { clearTimeout(t); going = going.then(async () => { const v = box.read(), s = JSON.stringify(v), n = $('#sgUsualNote'); if (s === last || !n) return; n.textContent = 'Saving...'; let e = null; try { e = (await sb.rpc('agent_signup_settings_save', { p_usual: v, p_kicker: U.kicker })).error; } catch (x) { e = x; }
        if (e) { n.textContent = nosignal(e, 'Not saved yet.'); n.dataset.kind = 'err'; return; } last = s; USUAL = v; n.dataset.kind = ''; n.textContent = `Saved ${H.now()}`; }); return going; };
      const box = feeBox($('#sgUsual'), { id: 'sgu', fee: U.usual, quiet: true, changed: () => { clearTimeout(t); t = setTimeout(save, 900); } }); $('#sgUsual').addEventListener('change', save);
      $$('.sg-sum').forEach(c => { const n = +c.dataset.sum, g = c.querySelector('[data-gist]'), m = c.querySelector('[data-more]'), ok = c.querySelector('[data-ok]'), note = c.querySelector('[data-note]');
        const put = async () => { if (!g.value.trim()) { ok.checked = false; note.textContent = 'Write the one line first.'; return; } note.textContent = 'Saving...'; const want = ok.checked; let e = null, r = null; try { const x = await sb.rpc('agent_agreement_summary', { p_version: ver, p_part: n, p_gist: g.value, p_more: m.value, p_checked: want }); e = x.error; r = x.data; } catch (x) { e = x; }
          if (e || !r) { note.textContent = nosignal(e, 'Not saved yet.'); note.dataset.kind = 'err'; if (want) ok.checked = false; return; } rows = (rows || []).filter(x => x.part !== n).concat(r); note.dataset.kind = ''; note.textContent = r.checked_at ? `Ticked ${H.now()}. Sellers can see it.` : `Saved ${H.now()}. Not ticked, so sellers don't see it.`; $('#sgCount').textContent = `${ticked()} of ${S.PARTS.length} ticked.`; };
        // a change to the words takes his tick off, so nothing he hasn't read again is ever shown
        [g, m].forEach(x => { x.addEventListener('input', () => { if (ok.checked) { ok.checked = false; note.textContent = 'Changed, so the tick is off. Tick it again when it reads right.'; } }); x.addEventListener('change', put); }); ok.addEventListener('change', put); });
      H.top();
    }

    /* ── the page itself, the same for a seller and while he presents. V: what vendor_signup_read gives. text: the agreement's wording ── */
    // the price the dollars are shown at: the one on the agreement's own front page
    const atPrice = V => parseFloat(String(V.agreement.config.ask || '').replace(/[^0-9.]/g, '')) || 0;
    const feeWords = V => { const c = V.agreement.config, x = F.shown(c, atPrice(V)); return `<p data-fee-words>${esc(F.words(c))}.</p>${x.price ? `<p data-fee-dollars>At a sale price of ${cash(x.price)}, that's <strong>${cash(x.fee)} plus GST</strong>, or ${cash(x.total)} in total.</p>` : ''}<p class="apv-note">You only pay it once a sale is unconditional.</p>`; };
    const facts = V => { const a = V.agreement, p = H.front(a, V.people), an = a.answers || {}, R = [['Selling', p.property], ['Owners', p.client], ['Starts', p.starts], ['Costs', p.costs], ['GST registered', p.gst], p.condition ? ['Condition', p.condition] : null, H.prior(an).length ? ['Another agency', H.priorText(an)] : null,
      ['The home', [an.pBed && `${an.pBed} bed`, an.pBath && `${an.pBath} bath`, String(an.pType || '').toLowerCase()].filter(Boolean).join(', ')], ['Visits', `McGuire present at every visit, ${!an.vNotice || an.vNotice === 'Same day is fine' ? 'and same day notice is fine' : `with ${an.vNotice} notice`}`]].filter(x => x && x[1]);
      return `<dl class="sg-facts">${R.map(([k, v]) => `<div><dt>${k}</dt><dd>${['Selling', 'Owners', 'Another agency'].includes(k) ? nm(v) : esc(v)}</dd></div>`).join('')}</dl><p class="apv-note">Marketing and other costs are separate from commission, and are invoiced through List Now.</p>`; };
    const length = V => { const p = H.front(V.agreement, V.people); return `<section class="apv-card"><h3 class="apv-h3">How long it runs</h3><p>${p.condition ? 'It starts once you\'ve received Tim\'s written appraisal' : /^on /i.test(p.starts) ? 'It starts when everyone has agreed' : `It starts on ${esc(p.starts)}`}, and keeps going until it's ended. For the first 90 days we're both committed. After that, either of us can end it with 7 days' written notice.</p><p>You can also cancel by 5pm on the working day after you get your copy, no questions asked.</p></section>`; };
    const TWO = '<section class="apv-card"><h3 class="apv-h3">If you\'ve signed with another agent</h3><p>You could owe two commissions if another agency agreement is still running, or if another agent introduced your buyer. Tell Tim before you agree.</p></section>';
    const folds = (V, text) => `<h3 class="apv-h3 sg-terms-h">The rest of the terms, in short</h3><p class="apv-note">Tap any point to read more, and the exact wording. If a summary and the agreement ever differ, the agreement's wording is what counts.</p><div class="apv-card sg-terms">${S.PARTS.map(p => { const s = (V.summaries || []).find(x => x.part === p.n), full = `<div class="sg-exact">${exact(p, text)}</div>`, more = s && String(s.more || '').split('\n').map(x => x.trim()).filter(Boolean);
      return `<details class="sg-fold" data-part="${p.n}"><summary><span><strong>${esc(S.titleOf(p, text))}</strong>${s ? `<span class="small">${esc(s.gist)}</span>` : `<span class="small">${esc(S.clauseWords(p))}</span>`}</span></summary>${s ? `${more.length ? `<ul>${more.map(x => `<li>${esc(x)}</li>`).join('')}</ul>` : ''}<details class="sg-fold sg-in"><summary>The exact wording, ${esc(S.clauseWords(p).toLowerCase())}</summary>${full}</details>` : full}</details>`; }).join('')}</div>
      <div class="toolbar no-print"><button type="button" class="btn ghost" data-sg-all>Open all</button><button type="button" class="btn ghost" data-sg-print>Print it all</button></div>`;
    function foldWire(host) {
      const all = host.querySelector('[data-sg-all]'), D = () => [...host.querySelectorAll('.sg-terms details')];
      if (all) all.addEventListener('click', () => { const open = D().some(d => !d.open); D().forEach(d => { d.open = open; }); all.textContent = open ? 'Close all' : 'Open all'; });
      const pr = host.querySelector('[data-sg-print]'); if (pr) pr.addEventListener('click', () => { D().forEach(d => { d.open = true; }); if (all) all.textContent = 'Close all'; const r = document.documentElement; r.classList.add('sg-print'); const off = () => { r.classList.remove('sg-print'); window.removeEventListener('afterprint', off); }; window.addEventListener('afterprint', off); window.print(); });
    }
    // what is ticked before agreeing, then the button: one owner, on their own sign-in. o: { host, V, text, db (the client signed in as them), sid, tim, done() }
    function agreePart(o) {
      const { host, V, db } = o, a = V.agreement, an = a.answers = a.answers || {}, me = V.people.find(p => p.id === V.person_id) || {}, who = first(me), fixed = V.people.some(p => p.agreed), acks = H.acks(a.config), prior = H.prior(an), top = S.PARTS.filter(p => p.n < 8).length;
      const st = { legal: (a.legal || {}).choice || '', guide: (an.guide || []).length >= top, acks: new Set((an.acks || []).map(String)) }, id = `sg${String(V.person_id).slice(0, 8)}`, other = and(V.people.filter(p => p.agreed).map(first));
      const LAW = [['have', 'I\'ve had it'], ['waive', 'Go ahead without it'], ['wait', 'I\'d like to get it first']];
      host.innerHTML = `<section class="apv-card sg-before"><h3 class="apv-h3" tabindex="-1">Before you agree</h3>${fixed ? `<p class="apv-note">${nm(other)} went through these before agreeing. Read them too. If anything here didn't happen, don't agree, and tell Tim.</p>` : '<p>The law asks Tim to do certain things before you agree. Please only tick each one if he has actually done it.</p>'}
        ${fixed ? '' : '<div class="toolbar" style="margin:0 0 6px"><button type="button" class="btn ghost" data-sg-tickall>Tick all: these all happened</button></div>'}
        ${acks.map((k, i) => `<div class="ack"><input type="checkbox" id="${id}k${i}" data-nodirty data-ack="${i}"${st.acks.has(String(i)) ? ' checked' : ''}${fixed ? ' disabled' : ''}><label for="${id}k${i}"><span class="what">${esc(k[0])}</span>${k[1] ? `<div class="how">${k[1]}</div>` : ''}</label>${k[2] ? `<div class="ack-more">${k[2]}</div>` : ''}</div>`).join('')}
        <div class="ack"><input type="checkbox" id="${id}g" data-nodirty data-guide${st.guide ? ' checked' : ''}${fixed ? ' disabled' : ''}><label for="${id}g"><span class="what">I've been through the terms above, and could open the exact wording of each</span></label></div>
        <h4 class="sg-law">Legal advice</h4><p>Tim recommends you get legal advice before you agree. Take all the time you need.</p><div class="apl-from" role="group" aria-label="Legal advice">${LAW.map(([k, t]) => `<button type="button" class="apl-chip" data-law="${k}" aria-pressed="${st.legal === k}"${fixed && k !== 'wait' ? ' disabled' : ''}>${t}</button>`).join('')}</div></section>
        <section class="apv-card sg-tap"><h3 class="apv-h3">${nm(me.legal_name || '')}</h3><div data-sg-wait hidden><p>That's no problem. Nothing is agreed. Tim can send your lawyer this agreement, and this page can be opened again when you're ready.</p></div><div data-sg-go>
          ${prior.length ? `${H.noticeHTML(a, V.people)}<div class="ack"><input type="checkbox" id="${id}n" data-nodirty data-notice><label for="${id}n"><span class="what">I also agree to the notice${prior.length > 1 ? 's' : ''} cancelling my agency with ${nm(and(prior.map(x => x.agency)))}</span></label></div>` : ''}
          <p>${o.tim ? 'This was opened with a code sent to your own email, so we know it\'s you.' : 'You opened this with a code sent to you, so we know it\'s you.'} Your agreement includes the terms above, the property description and the verification of ownership.</p>
          <button type="button" class="apv-cp-btn" data-sg-agree>I'm ${nm(who)}, and I agree to this agreement</button><p class="apv-note">Rather sign by hand? Tell Tim, and you can do that instead.</p></div><p data-sg-note role="status"></p></section>`;
      const q = s => host.querySelector(s), note = (t, k) => { const n = q('[data-sg-note]'); n.textContent = t; n.dataset.kind = k || ''; }, saved = {};
      let line = Promise.resolve();
      // kept as they go, one after another, so what they ticked is there if the page locks part way
      const keep = (what, value) => { const v = JSON.stringify(value); if (fixed || saved[what] === v) return line; return line = line.catch(() => null).then(async () => { const { error } = await db.rpc('vendor_signup_tick', { p_snapshot: o.sid, p_what: what, p_value: value }); if (error) throw error; saved[what] = v; }); };
      const ticks = () => [...host.querySelectorAll('[data-ack]:checked')].map(x => x.dataset.ack), guides = () => q('[data-guide]').checked ? S.PARTS.filter(p => p.n < 8).map(p => String(p.n)).sort() : [];
      const quiet = p => { p.catch(() => null); };
      host.querySelectorAll('[data-ack]').forEach(c => c.addEventListener('change', () => { if (c.checked) { if (c.dataset.ack === '1') an._reaAgencyAt = new Date().toISOString(); if (c.dataset.ack === '2') an._reaSaleAt = new Date().toISOString(); } quiet(keep('acks', ticks())); }));
      const ta = q('[data-sg-tickall]'); if (ta) ta.addEventListener('click', () => { host.querySelectorAll('[data-ack]').forEach(c => { c.checked = true; }); quiet(keep('acks', ticks())); });
      q('[data-guide]').addEventListener('change', () => quiet(keep('guide', guides())));
      const law = () => { host.querySelectorAll('[data-law]').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.law === st.legal))); q('[data-sg-wait]').hidden = st.legal !== 'wait'; q('[data-sg-go]').hidden = st.legal === 'wait'; };
      host.querySelectorAll('[data-law]').forEach(b => b.addEventListener('click', () => { st.legal = b.dataset.law === 'wait' && st.legal === 'wait' && fixed ? (a.legal || {}).choice : b.dataset.law; law(); if (st.legal !== 'wait') quiet(keep('legal', st.legal)); })); law(); if (H.rea) H.rea();
      const go = q('[data-sg-agree]');
      go.addEventListener('click', async () => {
        const left = acks.map((k, i) => i).filter(i => !ticks().includes(String(i)));
        if (left.length) { note(left.length === acks.length ? 'Tick each thing under "Before you agree" first.' : `Still to tick: "${acks[left[0]][0]}"${left.length > 1 ? `, and ${left.length - 1} more` : ''}. If it didn't happen, tell Tim.`, 'err'); return; }
        if (!q('[data-guide]').checked) return note('Tick that you\'ve been through the terms first.', 'err');
        if (!['have', 'waive'].includes(st.legal)) return note('Let us know about legal advice first.', 'err');
        const n = q('[data-notice]'); if (n && !n.checked) return note('Tick the box for the cancellation notice too. If you don\'t want to cancel your other agency, talk to Tim before you agree.', 'err');
        go.disabled = true; note('Saving...'); let e = null, r = null;
        try { quiet(keep('acks', ticks())); quiet(keep('guide', guides())); await keep('legal', st.legal); await line;
          const now = Object.assign({}, an, fixed ? {} : { acks: ticks(), guide: guides() }), shown = Object.assign({ button: go.textContent.trim(), front_page: H.front(Object.assign({}, a, { legal: Object.assign({}, a.legal, { choice: st.legal }) }), V.people), notices: H.notices(a, V.people), shown_at: V.shown_at, signed_at_client: new Date().toISOString() }, await H.extras(a.id, now));
          const x = await db.rpc('vendor_signup_agree', { p_snapshot: o.sid, p_fee: V.fee, p_shown: shown, p_user_agent: navigator.userAgent }); e = x.error; r = x.data; } catch (x) { e = x; }
        if (e && /already agreed/i.test(String(e.message))) { e = null; r = { remaining: null }; }
        if (e || !r) { go.disabled = false; return note(H.netErr(e) ? 'We couldn\'t tell if that went through. Check you have signal, then tap again. It only ever counts once.' : `Not agreed yet. ${said(e)}`, 'err'); }
        if (r.remaining === 0) H.signed(a.id);
        o.done(r);
      });
    }
    const agreedHTML = (V, r) => { const left = V.people.filter(p => !p.agreed && p.id !== V.person_id), all = r && r.remaining === 0 || !left.length; return `<section class="apv-card sg-done"><h3 class="apv-h3" tabindex="-1">You've agreed</h3><p>${all ? 'Everyone has agreed. Tim signs next, then you each get your own copy by email.' : `Still to agree: ${nm(and(left.map(first)))}. Once everyone has, Tim signs, and you each get your own copy by email.`}</p></section>`; };
    const lockedHTML = t => `<div class="apv-card"><h3 class="apv-h3" tabindex="-1">Tim will open this with you</h3><p>${t || 'This page is for when you\'re talking it through together, in person or on a call.'}</p></div>`;
    const codeForm = (id, to) => `<label class="f" for="${id}">The code in the email</label><div class="sg-code"><input type="text" id="${id}" data-nodirty inputmode="numeric" autocomplete="one-time-code" maxlength="12" data-sg-code><button type="button" class="apv-cp-btn" data-sg-check>Check it</button></div><button type="button" class="btn link" data-sg-again>Send another code</button><p data-sg-note role="status">${to}</p>`;
    // what the email says went wrong, in words
    const sendCode = async id => { let d = null, e = null; try { const x = await sb.functions.invoke('notify', { body: { type: 'ap_code', open_id: id } }); d = x.data; e = x.error; } catch (x) { e = x; } const j = await H.fnJson(d, e); return j && j.ok ? '' : (j && j.error) || (H.netErr(e) ? 'There\'s no signal. Try again when you have it.' : 'The email didn\'t go. Try again in a moment.'); };
    const codeOf = v => String(v || '').replace(/\D/g, '');
    const codeSaid = e => H.netErr(e) ? 'There\'s no signal. Try again when you have it.' : 'That code didn\'t work. Check it, or send another one. Only the newest code works.';

    /* ── a seller's own link ── */
    function vendor(o) {
      const doc = o.doc.querySelector('.apv-doc') || o.doc; let box = doc.querySelector('[data-signup-box]'), state = null, mode = '', timer = null, until = Date.now() + 36e5, busy = false, told = false;
      const alive = () => o.doc.isConnected, showing = () => alive() && !document.hidden && (!doc.dataset.on || doc.dataset.on === '3');
      // an appraisal sent before this page was part of it: it gets one the first time Tim opens it
      const make = () => { if (box) return; const pg = document.createElement('div'); pg.className = 'apv-page no-print'; pg.dataset.page = '3'; pg.innerHTML = '<h2 class="apv-page-h">The finer details</h2><div data-signup-box></div>'; doc.appendChild(pg); box = pg.firstElementChild.nextElementSibling;
        const tabs = doc.querySelector('.apv-pages'); if (tabs) tabs.insertAdjacentHTML('beforeend', '<button type="button" class="apv-pagetab" data-apv-nav data-apv-page="3" aria-pressed="false">The finer details</button>'); };
      const say = t => { const n = box && box.querySelector('[data-sg-note]'); if (n) n.textContent = t; };
      const tell = open => { const was = $('#sgOpen'); if (!open) { if (was) was.remove(); return; } if (was) return; o.doc.insertAdjacentHTML('beforebegin', '<div class="card okc tight no-print" id="sgOpen" role="status"><p style="margin:0 0 8px"><strong>Tim has opened the last page for you.</strong></p><button type="button" class="btn primary" id="sgOpenGo">Open it</button></div>'); $('#sgOpenGo').addEventListener('click', () => { told = true; tell(false); until = Date.now() + 36e5; if (doc.dataset.on) { H.openPage(doc, 3, true); look(); } else { const p = box.closest('.apv-page') || box; p.scrollIntoView({ block: 'start' }); } }); };
      async function look(fresh) {
        if (busy || !alive()) return; busy = true; let s = null; try { const { data, error } = await sb.rpc('vendor_signup_state', { p_snapshot: o.sid }); if (!error) s = data; } catch (_) { } busy = false; if (!alive() || !s) return;
        state = s; if (s.open) make(); if (doc.dataset.on === '3') told = true; tell(s.open && !told && mode !== 'agreed'); if (!box || mode === 'agreed') return;
        if (!s.open) { if (mode === 'page' || mode === 'code') { box.innerHTML = lockedHTML('This page has locked again. Tim can open it when you\'re next talking it through.'); } mode = 'locked'; told = false; return; }
        if (doc.dataset.on && doc.dataset.on !== '3') return;   // read only once they go there: he is told when they have
        if (s.code) { if (mode !== 'code' || fresh) askCode(); } else if (mode !== 'page' || fresh) await page();
      }
      function askCode() {
        mode = 'code'; box.innerHTML = `<div class="apv-card"><h3 class="apv-h3">One quick check first</h3><p>Tim has opened this page for you. We'll email a code to ${nm(o.email)}, so we know it's you.</p><div data-sg-host><button type="button" class="apv-cp-btn" data-sg-send>Email me a code</button><p data-sg-note role="status"></p></div></div>`;
        const h = box.querySelector('[data-sg-host]'), send = async b => { b.disabled = true; say('Sending...'); const bad = await sendCode(state.id); if (!h.isConnected) return; b.disabled = false; if (bad) return say(bad); if (!h.querySelector('[data-sg-code]')) { h.innerHTML = codeForm('sgCode', ''); wire(); h.querySelector('[data-sg-code]').focus(); } say('Sent. It can take a minute. Look in your junk folder too.'); };
        const wire = () => { const i = h.querySelector('[data-sg-code]'), c = h.querySelector('[data-sg-check]'); h.querySelector('[data-sg-again]').addEventListener('click', e => send(e.currentTarget)); i.addEventListener('keydown', e => { if (e.key === 'Enter') c.click(); });
          c.addEventListener('click', async () => { const t = codeOf(i.value); if (t.length < 6) return say('Type the whole code from the email.'); c.disabled = true; say('Checking...'); let e = null; try { e = (await sb.auth.verifyOtp({ email: o.email, token: t, type: 'email' })).error; } catch (x) { e = x; } if (!h.isConnected) return; c.disabled = false; if (e) return say(codeSaid(e)); await look(true); }); };
        h.querySelector('[data-sg-send]').addEventListener('click', e => send(e.currentTarget));
      }
      async function page() {
        let V = null, text = null, bad = null; try { const { data, error } = await sb.rpc('vendor_signup_read', { p_snapshot: o.sid }); if (error) throw error; V = data; [text] = await Promise.all([textOf(V.agreement.agreement_version), H.guides()]); } catch (e) { bad = e; } if (!alive()) return;
        if (bad || !V || !text) { mode = 'wait'; box.innerHTML = `<div class="apv-card"><h3 class="apv-h3">This didn't open</h3><p>${H.netErr(bad) ? 'Check you have signal, then try again.' : 'Try again. If it still doesn\'t open, tell Tim.'}</p><button type="button" class="apv-cp-btn" data-sg-retry>Try again</button></div>`; box.querySelector('[data-sg-retry]').addEventListener('click', () => look(true)); return; }
        V.shown_at = new Date().toISOString();
        if (V.agreed) { mode = 'agreed'; box.innerHTML = agreedHTML(V); return; }
        mode = 'page'; box.innerHTML = `<p class="apl-said">Open for you until ${esc(H.clock(V.ends_at))}, while you're talking with Tim.</p><p>Everything in one place, ready to agree when you are.</p><section class="apv-card"><h3 class="apv-h3">At a glance</h3>${facts(V)}</section><section class="apv-card" data-sg-fee><h3 class="apv-h3">Commission</h3>${feeWords(V)}</section>${length(V)}${TWO}${folds(V, text)}<div data-sg-turn class="no-print"></div>`;
        foldWire(box); agreePart({ host: box.querySelector('[data-sg-turn]'), V, text, db: sb, sid: o.sid, done: r => { mode = 'agreed'; box.innerHTML = agreedHTML(V, r); const h = box.querySelector('h3'); h.focus(); h.scrollIntoView({ block: 'center' }); } });
      }
      // asked again while they're on it, so it opens as he taps, and locks when it should. The database refuses everything on its own anyway
      const tick = () => { clearTimeout(timer); if (!alive() || mode === 'agreed') return; timer = setTimeout(async () => { if (showing() && Date.now() < until) await look(); tick(); }, mode === 'page' ? 20000 : 8000); };
      o.doc.addEventListener('click', e => { if (e.target.closest('[data-apv-page="3"]')) { until = Date.now() + 36e5; look(); } }); document.addEventListener('visibilitychange', function f() { if (!alive()) return document.removeEventListener('visibilitychange', f); if (!document.hidden) look(); });
      const names = async () => { if (!state) await look(); return (state && state.names) || []; };
      look().then(tick, tick); return { names, look };
    }

    /* ── "Request a fee discussion", at the foot of page two ── */
    function ask(o) {
      const b = o.doc.querySelector('[data-fee-ask]'); if (!b) return; const A = { here: [], more: [] }; let host = null, step = 0, names = [];
      const again = () => { step = 0; host.remove(); host = null; b.hidden = false; b.focus(); };
      const act = b.closest('.apv-cp-act') || b; act.insertAdjacentHTML('beforebegin', `<p class="apv-cp-blurb no-print" data-fee-line>Four quick questions first, to work out the right next step.</p>`);
      b.addEventListener('click', async e => { e.stopImmediatePropagation(); if (host) return; b.disabled = true; try { names = await o.names(); } catch (_) { names = []; } b.disabled = false; b.hidden = true; host = document.createElement('div'); host.className = 'sg-ask no-print'; host.dataset.nodirty = '1'; act.insertAdjacentElement('afterend', host); step = 1; draw(); });
      const opts = (k, L) => `<div class="apl-from">${L.map(([v, t]) => `<button type="button" class="apl-chip" data-a="${esc(k)}" data-v="${esc(v)}" aria-pressed="${String(A[k]) === String(v)}">${esc(t)}</button>`).join('')}</div>`, yn = no => [['true', 'Yes'], ['false', no]];
      const all = () => names.concat(A.more), everyone = () => all().length > 0 && all().every((_, i) => A.here[i]);
      function draw(say) {
        const q = (t, x) => `<p class="small">Question ${step} of 4</p><h3 class="apv-h3" tabindex="-1">${t}</h3>${x}`;
        host.innerHTML = step === 1 ? q('When would you like to be on the market?', opts('when', S.WHEN.map(x => [x, x]))) : step === 2 ? q('Is Tim the agent you\'d choose?', opts('choice', yn('We\'re still choosing')))
          : step === 3 ? q(o.tim ? 'Who\'s here today?' : 'Who\'s deciding, and can they all be there?', `<p>${o.tim ? 'Tick everyone who\'s with us.' : 'Tick everyone who can be there.'}</p>${all().map((n, i) => `<label class="aps-show"><input type="checkbox" data-nodirty data-pp="${i}"${A.here[i] ? ' checked' : ''}> ${n ? nm(n) : 'The other owner'}</label>`).join('')}<label class="f" for="sgMore">Is anyone else deciding?</label><div class="sg-code"><input type="text" id="sgMore" data-nodirty maxlength="60" autocomplete="off" placeholder="Their name"><button type="button" class="btn ghost" data-add>Add</button></div><button type="button" class="apv-cp-btn" data-next>Next</button>`)
          : step === 4 ? q('If it all looks right, are you ready to sign with Tim that day?', `${opts('ready', yn('Not yet'))}<p>Tim recommends getting legal advice before you sign. He can send a sample agreement for your lawyer to read before you meet, and you can always take more time.</p><label class="aps-show"><input type="checkbox" data-nodirty data-sample${A.sample ? ' checked' : ''}> We'd like the sample agreement first</label>`)
          : step === 5 ? '<p role="status" tabindex="-1">Sending...</p>'
          : A.yes ? `<h3 class="apv-h3" tabindex="-1">Next step: ${o.tim ? 'the finer details' : 'sit down with Tim'}</h3><p>You'll go through the fee and the terms together, and settle it ${o.tim ? 'today' : 'that day'} if it all looks right.</p>${o.tim ? '<button type="button" class="apv-cp-btn" data-open3>Open the last page</button>' : `<p>Tim has been told, and will be in touch to find a time that suits everyone.${A.sample ? ' He\'ll send the sample agreement for your lawyer.' : ''}${o.reach ? ` ${o.reach}.` : ''}</p>${o.proceed ? '<button type="button" class="apv-cp-btn" data-proceed>Answer a few questions before we meet</button><p data-sg-note role="status"></p>' : ''}`}`
          : `<h3 class="apv-h3" tabindex="-1">A note from Tim</h3><p>${esc(S.NOT_YET)}</p>${o.reach && !o.tim ? `<p class="small">${o.reach}.</p>` : ''}<button type="button" class="btn ghost" data-changed>Something has changed</button>`;
        if (say) host.insertAdjacentHTML('beforeend', `<p data-sg-note role="status" data-kind="err">${esc(say)}</p>`); if (step > 1 && step < 5) host.insertAdjacentHTML('beforeend', '<p><button type="button" class="btn link" data-back>Back</button></p>');
        const f = host.querySelector('[tabindex="-1"]'); if (f) f.focus({ preventScroll: true }); if (host.getBoundingClientRect().top < 120 || host.getBoundingClientRect().bottom > innerHeight) host.scrollIntoView({ block: 'center' });
      }
      const next = async () => { step++; if (step < 5) return draw(); draw(); const p = { when: A.when, choice: A.choice === 'true', ready: A.ready === 'true', everyone: everyone(), here: names.map((_, i) => i).filter(i => A.here[i]), other: A.more.map((n, i) => `${n}${A.here[names.length + i] ? '' : ' (can\'t be there)'}`).join(', ').slice(0, 200), sample: !!A.sample };
        let r = null, e = null; try { r = await o.send(p); } catch (x) { e = x; } if (!host) return; if (e || !r) { step = 4; return draw(nosignal(e, 'That didn\'t go.')); } A.yes = r.yes === true; step = 6; draw(); };
      o.doc.addEventListener('click', e => { if (!host || !host.contains(e.target)) return; const t = e.target.closest('button'); if (!t) return; const d = t.dataset;
        if (d.a) { A[d.a] = d.v; const s = host.querySelector('[data-sample]'); if (s) A.sample = s.checked; next(); } else if ('add' in d) { const i = host.querySelector('#sgMore'), n = i.value.replace(/\s+/g, ' ').trim(); if (n && A.more.length < 4) { A.more.push(n); draw(); host.querySelector('#sgMore').focus(); } }
        else if ('next' in d) { const i = host.querySelector('#sgMore'), n = i.value.replace(/\s+/g, ' ').trim(); if (n && A.more.length < 4) { A.more.push(n); return draw('Tick them too if they can be there.'); } next(); } else if ('back' in d) { step--; draw(); } else if ('changed' in d) again(); else if ('open3' in d) o.open(); else if ('proceed' in d) o.proceed(t, x => { const m = host.querySelector('[data-sg-note]'); if (m) m.textContent = x; }); });
      o.doc.addEventListener('change', e => { if (!host || !host.contains(e.target)) return; if (e.target.dataset.pp) A.here[+e.target.dataset.pp] = e.target.checked; if ('sample' in e.target.dataset) A.sample = e.target.checked; });
    }

    /* ── Tim's side: the home's own draft agreement, and its fee ── */
    // the newest agreement of this round of owners: a draft, or one out to be signed, or the signed one
    async function agreementOf(pid) {
      const [ags, ps] = await Promise.all([H.must(sb.from('agreements').select('*').eq('property_id', pid)), H.must(sb.from('properties').select('id,cycle_at').eq('id', pid))]), cyc = ((ps || [])[0] || {}).cycle_at;
      const L = (ags || []).filter(a => ['draft', 'sent', 'parked', 'signed', 'countersigned'].includes(a.status) && (!cyc || a.created_at >= cyc)).sort((a, b) => a.created_at < b.created_at ? 1 : -1), ag = L[0] || null;
      const people = ag ? ((await H.must(sb.from('agreement_people').select('*').eq('agreement_id', ag.id).order('position'))) || []).filter(p => String(p.legal_name || '').trim()) : []; return { ag, people };
    }
    // the fee goes on the agreement, and nowhere else. seen: the agreement as this page read it, so a change made elsewhere is never written over
    async function putFee(ag, fee) {
      const f = F.pick(fee), c = Object.assign({}, ag.config); F.KEYS.forEach(k => { delete c[k]; }); Object.assign(c, f);
      const r = await sb.from('agreements').update({ config: c }).eq('id', ag.id).eq('updated_at', ag.updated_at).select('*'); if (r.error) throw r.error; const row = (r.data || [])[0]; if (!row) throw new Error('The agreement was changed somewhere else while this was open. Open this page again to see it'); return row;
    }
    // what the agreement still needs, his fee aside: that is filled in on these pages
    const gapOf = (ag, people) => H.ready(F.missing(ag.config) ? Object.assign({}, ag, { config: Object.assign({}, ag.config, { flat: '1', aboveType: 'none' }) }) : ag, people);
    const agLink = (rec, ag, text, cls) => H.plink(ag ? `properties/${rec.property_id}/agreement/${ag.id}/edit` : `properties/${rec.property_id}/agreement/new`, text, cls || 'btn ghost');
    const same = (a, b) => JSON.stringify(Object.entries(F.pick(a)).filter(([k, v]) => !(k === 'aboveType' && v === 'pct'))) === JSON.stringify(Object.entries(F.pick(b)).filter(([k, v]) => !(k === 'aboveType' && v === 'pct')));

    /* ── his card on a sent appraisal ── */
    async function card(host, rec, sd) {
      const snap = sd.snaps[0], live = () => host.isConnected; if (!snap || !H.okId(rec.property_id) || H.withdrawn(sd, snap)) { host.remove(); return; }
      let X, opens, U, bad = null; try { [X, opens, U] = await Promise.all([agreementOf(rec.property_id), H.must(sb.from('signup_opens').select('*').eq('chain_id', sd.chain).is('ended_at', null)), usual()]); } catch (e) { bad = e; } if (!live()) return;
      const head = '<h2>The last page: fee and agreement</h2>';
      if (bad) { host.innerHTML = `${head}<p class="small">${H.netErr(bad) ? 'This needs signal. Try again when you have it.' : 'This didn\'t load. Open the page again.'}</p>`; return; }
      const { ag, people } = X, asks = []; sd.evs.filter(e => e.kind === 'fee_asked').forEach(e => { if (!asks.some(a => a.actor === e.actor)) asks.push(e); }); const offered = (em, at) => sd.evs.find(e => e.kind === 'fee_offered' && (e.detail || {}).to === em && e.at > at);
      const isOpen = p => (opens || []).find(x => x.person_id === p.id && ag && x.agreement_id === ag.id && x.snapshot_id === snap.id && new Date(x.ends_at) > Date.now()), agreed = people.some(p => p.signed_at), out = ag && ['signed', 'countersigned'].includes(ag.status);
      const cfg = (ag && ag.config) || {}, own = !F.missing(cfg), gap = ag && !out ? gapOf(ag, people) : '', notReady = gap || (ag && !own ? 'fee' : ''), set = has((rec.setup || {}).fee) ? rec.setup.fee : null, start = own ? cfg : set || U || {}, R = S.prices((rec.fields || {}).ranges);
      host.innerHTML = `${head}<p class="small">It stays locked unless you're presenting, or you open it here for one owner while you're on a call with them.</p>
        ${asks.map(e => { const d = e.detail || {}, who = H.who(snap, e.actor), of = offered(e.actor, e.at); return `<div class="card note tight" data-ask="${esc(e.id)}"><p style="margin:0"><strong>${nm(who)} asked for a fee discussion</strong>, ${esc(H.when(e.at))}</p><p class="small" style="margin:4px 0 0">${esc(S.says(d))}${d.when ? ` On the market: ${esc(String(d.when).toLowerCase())}.` : ''}${d.other ? ` Also deciding: ${nm(d.other)}.` : ''}${d.sample ? ' They\'d like the sample agreement for their lawyer first.' : ''}</p>${d.yes ? '' : of ? `<p class="small" style="margin:4px 0 0">You offered a fee chat yourself, ${esc(H.when(of.at))}.</p>` : `<p class="small" style="margin:4px 0 0">They got your note about when you go through it.</p><button type="button" class="btn ghost" data-offer="${esc(e.actor)}">Offer a fee chat anyway</button>`}</div>`; }).join('')}
        ${!ag ? `<p>There's no agreement for this home yet. The last page shows the home's own draft agreement, so start that first.</p><div class="toolbar">${agLink(rec, null, 'Start the agreement', 'btn primary')}</div>`
          : out ? `<p>The agreement is ${ag.status === 'signed' ? 'signed by everyone, and waiting for you' : 'signed'}.</p><div class="toolbar">${H.plink(`properties/${rec.property_id}/agreement/${ag.id}`, 'Open the agreement', 'btn ghost')}</div>`
          : `<h3>Your fee for them</h3>${agreed ? `<p>${esc(F.words(cfg))}.</p><p class="small">Someone has agreed, so the fee is fixed. To change it, withdraw the agreement and start a new one.</p>` : `<p class="small">${own ? 'This is on the agreement now.' : set ? 'From step 7. It isn\'t on the agreement yet.' : has(start) ? `From ${H.plink('settings/fee', 'your usual fee', 'btn link')}. It isn't on the agreement yet.` : `Set ${H.plink('settings/fee', 'your usual fee', 'btn link')} once, and it fills in here.`}</p><div data-sg-feebox></div><div class="toolbar"><button type="button" class="btn ${own ? 'ghost' : 'primary'}" data-sg-put>Put it on the agreement</button></div><p class="small" data-sg-putnote role="status"></p>`}
          <h3>Open it for one owner</h3>${notReady && !gap ? '<p class="small" data-sg-notready>Put your fee on the agreement first.</p>' : gap ? `<p class="small" data-sg-notready>The agreement needs a little more first: ${esc(gap.charAt(0).toLowerCase() + gap.slice(1))}</p><div class="toolbar">${agLink(rec, ag, 'Finish the agreement')}</div>` : `<p class="small">A code goes to that owner's own email, so a passed on link won't open it. It locks itself after an hour.</p>`}
          ${people.map(p => { const o = isOpen(p), em = String(p.email || '').trim(); return `<div class="sg-owner" data-owner="${esc(p.id)}"><span><strong>${nm(p.legal_name)}</strong><span class="small">${p.signed_at ? `Agreed ${esc(H.when(p.signed_at))}` : o ? `Open until ${esc(H.clock(o.ends_at))}. ${o.first_read_at ? `They opened it at ${esc(H.clock(o.first_read_at))}.` : o.code_at ? 'Their code has been sent.' : 'They haven\'t opened it yet.'}` : em ? 'Locked' : 'Add their email to the agreement first'}</span></span>${p.signed_at ? '' : o ? `<button type="button" class="btn ghost" data-lock="${esc(o.id)}">Lock it now</button>` : em ? `<button type="button" class="btn primary" data-unlock="${esc(p.id)}"${notReady ? ' disabled' : ''}>Open it for ${nm(first(p))}</button>` : ''}</div>`; }).join('')}<p class="small" data-sg-onote role="status"></p>
          <p class="small">Once someone has seen your fee they can remember it or take a picture. Locking the page can't undo that.</p>`}`;
      const say = (sel, t, k) => { const n = host.querySelector(sel); if (n) { n.textContent = t; n.dataset.kind = k || ''; } }, again = async () => { let s = sd; try { s = await H.sentData(rec.id); } catch (_) { } if (live()) await card(host, rec, s); };
      const fb = host.querySelector('[data-sg-feebox]'), box = fb && feeBox(fb, { id: 'sgc', fee: start, prices: R, changed: () => say('[data-sg-putnote]', '') });
      const put = host.querySelector('[data-sg-put]'); if (put) put.addEventListener('click', async () => { const f = box.read(), m = F.missing(f); if (m) return say('[data-sg-putnote]', `Fill in ${m} first.`, 'err'); put.disabled = true; say('[data-sg-putnote]', 'Saving...'); try { await putFee(ag, f); } catch (e) { put.disabled = false; return say('[data-sg-putnote]', nosignal(e, 'Not saved.'), 'err'); } await again(); if (live()) say('[data-sg-putnote]', `On the agreement now: ${F.words(f)}.${(opens || []).length ? ' Anyone who had the page open needs it opened again.' : ''}`); });
      host.querySelectorAll('[data-unlock]').forEach(b => b.addEventListener('click', async () => {
        // what is typed and not on the agreement yet would not be what they see: say so, and open nothing
        if (box && !same(box.read(), cfg)) return say('[data-sg-onote]', 'The fee above isn\'t on the agreement yet. Tap "Put it on the agreement" first, so they see the fee you talked about.', 'err');
        const p = people.find(x => x.id === b.dataset.unlock); if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = `Yes, show ${first(p)} this fee`; return say('[data-sg-onote]', `${first(p)} will see: ${F.words(cfg)}. Tap again to open it.`); }
        b.disabled = true; say('[data-sg-onote]', 'Opening...'); let e = null; try { e = (await sb.rpc('agent_signup_open', { p_snapshot: snap.id, p_agreement: ag.id, p_person: p.id, p_mode: 'distance', p_fee: F.pick(cfg) })).error; } catch (x) { e = x; } if (e) { b.disabled = false; return say('[data-sg-onote]', nosignal(e, 'Not opened.'), 'err'); } await again(); if (live()) say('[data-sg-onote]', `Open for ${first(p)}. On their own link, they tap "The finer details" and we email them a code.`); }));
      host.querySelectorAll('[data-lock]').forEach(b => b.addEventListener('click', async () => { b.disabled = true; let e = null; try { e = (await sb.rpc('agent_signup_close', { p_id: b.dataset.lock })).error; } catch (x) { e = x; } if (e) { b.disabled = false; return say('[data-sg-onote]', nosignal(e, 'Not locked.'), 'err'); } await again(); if (live()) say('[data-sg-onote]', 'Locked.'); }));
      host.querySelectorAll('[data-offer]').forEach(b => b.addEventListener('click', async () => { b.disabled = true; let e = null; try { e = (await sb.rpc('agent_fee_offer', { p_snapshot: snap.id, p_email: b.dataset.offer })).error; } catch (x) { e = x; } if (e) { b.disabled = false; return H.toast(nosignal(e, 'Not saved.'), 'err'); } H.toast('Noted. Nothing has been sent, so give them a call.'); await again(); }));
    }

    /* ── presenting: the same page on his own device ── */
    function present(rec, o) {
      const doc = o.doc.querySelector('.apv-doc'), box = doc && doc.querySelector('[data-signup-box]'); if (!box) return; const live = () => box.isConnected; let drawn = false;
      const typedKey = id => 'sgTyped:' + id, typed = ag => { try { return sessionStorage.getItem(typedKey(ag.id)) === JSON.stringify(F.pick(ag.config)); } catch (_) { return false; } }, markTyped = ag => { try { sessionStorage.setItem(typedKey(ag.id), JSON.stringify(F.pick(ag.config))); } catch (_) { } };
      async function load() {
        let X, snaps, sums, text, bad = null;
        try { if (!H.okId(rec.property_id)) throw new Error('home'); X = await agreementOf(rec.property_id); snaps = X.ag ? (await H.sentData(rec.id)) : null; if (X.ag) { [sums, text] = await Promise.all([H.must(sb.from('agreement_summaries').select('*').eq('agreement_version', X.ag.agreement_version)), textOf(X.ag.agreement_version), H.guides()]); } } catch (e) { bad = e; }
        if (!live()) return; if (bad || !X.ag || !text) { box.innerHTML = `<div class="apv-card"><h3 class="apv-h3">${X && !X.ag ? 'The agreement comes next' : 'This didn\'t open'}</h3><p>${X && !X.ag ? 'Tim starts your agreement, then you go through it together here.' : H.netErr(bad) ? 'This needs signal. Try again when you have it.' : 'Try again in a moment.'}</p>${X && !X.ag ? agLink(rec, null, 'Start the agreement') : '<button type="button" class="btn ghost" data-sg-retry>Try again</button>'}</div>`; const r = box.querySelector('[data-sg-retry]'); if (r) r.addEventListener('click', load); return; }
        const s0 = snaps.snaps[0], snap = s0 && s0.appraisal_id === rec.id && !H.withdrawn(snaps, s0) ? s0 : null; draw(X.ag, X.people, (sums || []).filter(x => x.checked_at), text, snap);
      }
      function draw(ag, people, sums, text, snap) {
        const agreed = people.some(p => p.signed_at), on = (typed(ag) || agreed) && !F.missing(ag.config), V = { agreement: ag, people: people.map(p => ({ id: p.id, legal_name: p.legal_name, pref_name: p.pref_name, agreed: !!p.signed_at })), summaries: sums }, gap = gapOf(ag, people), out = ['signed', 'countersigned'].includes(ag.status);
        const blank = Object.assign({}, V, { agreement: Object.assign({}, ag, { config: Object.assign({}, ag.config) }) });
        box.innerHTML = `<p>Everything in one place, ready to agree when you are.</p><section class="apv-card"><h3 class="apv-h3">At a glance</h3>${facts(blank)}</section>
          <section class="apv-card" data-sg-fee><h3 class="apv-h3">Commission</h3>${on ? `${feeWords(V)}${agreed ? '' : '<button type="button" class="btn link no-print" data-sg-change>Change it</button>'}` : '<p>Tim talks this through with you, then types it here.</p><div data-sg-feebox></div><button type="button" class="apv-cp-btn" data-sg-put>Put it in the agreement</button><p data-sg-note role="status"></p>'}</section>
          ${length(V)}${TWO}${folds(V, text)}<div data-sg-owners class="no-print">${out ? '<section class="apv-card"><h3 class="apv-h3">Everyone has agreed</h3><p>Tim signs next, then you each get your own copy by email.</p></section>' : !on ? '<p class="apv-note">Nobody can agree until Tim has filled in the fee.</p>' : gap ? `<section class="apv-card"><h3 class="apv-h3">Nearly there</h3><p>Tim has a little more to fill in on the agreement: ${esc(gap.charAt(0).toLowerCase() + gap.slice(1))}</p>${agLink(rec, ag, 'Fill it in')}</section>`
            : !snap ? `<section class="apv-card"><h3 class="apv-h3">One thing first</h3><p>Each of you needs Tim's appraisal in writing before you agree. Once it's sent, you can agree here.</p>${H.plink(`appraisals/${rec.id}/send`, 'Send the appraisal', 'btn ghost')}</section>`
            : people.map(p => `<section class="apv-card sg-turn" data-turn="${esc(p.id)}"><h3 class="apv-h3">${nm(p.legal_name)}</h3>${p.signed_at ? `<p class="sg-ok">Agreed, ${esc(H.when(p.signed_at))}</p>` : String(p.email || '').trim() ? `<p>A code goes to ${nm(first(p))}'s own email. ${nm(first(p))} types it here, then goes through the last few points and taps to agree.</p><button type="button" class="apv-cp-btn" data-turn-go="${esc(p.id)}">Email ${nm(first(p))} a code</button><p data-sg-note role="status"></p>` : `<p>Tim needs ${nm(first(p))}'s email on the agreement first.</p>${agLink(rec, ag, 'Add it')}`}</section>`).join('') + (agreed ? '' : `<p class="apv-note">Rather sign by hand? ${H.plink(`properties/${rec.property_id}/agreement/${ag.id}/edit/3`, 'Sign on the agreement instead', 'btn link')}</p>`)}</div>`;
        foldWire(box); const say = (h, t) => { const n = h && h.querySelector('[data-sg-note]'); if (n) n.textContent = t; };
        const fc = box.querySelector('[data-sg-fee]'), fb = fc.querySelector('[data-sg-feebox]');
        // the space starts empty, always: no usual figure, and nothing already on the agreement, ever shows here
        if (fb) { const f = feeBox(fb, { id: 'sgp', fee: {}, quiet: true, prices: S.prices((rec.fields || {}).ranges) }), b = fc.querySelector('[data-sg-put]'); b.addEventListener('click', async () => { const v = f.read(), m = F.missing(v); if (m) return say(fc, `Fill in ${m} first.`); b.disabled = true; say(fc, 'Saving...'); let row; try { row = await putFee(ag, v); } catch (e) { b.disabled = false; return say(fc, nosignal(e, 'Not saved.')); } markTyped(row); if (!live()) return; draw(row, people, sums, text, snap); const w = box.querySelector('[data-fee-words]'); if (w) w.scrollIntoView({ block: 'center' }); }); }
        const ch = box.querySelector('[data-sg-change]'); if (ch) ch.addEventListener('click', () => { try { sessionStorage.removeItem(typedKey(ag.id)); } catch (_) { } draw(ag, people, sums, text, snap); const i = box.querySelector('[data-fee="flat"]'); if (i) i.focus(); });
        box.querySelectorAll('[data-turn-go]').forEach(b => b.addEventListener('click', () => turn(b.closest('[data-turn]'), people.find(p => p.id === b.dataset.turnGo), ag, snap, text)));
      }
      // one owner's turn: their code, on a second connection that is never kept, so he stays signed in and the database hears from them, not him
      async function turn(host, p, ag, snap, text) {
        const say = t => { const n = host.querySelector('[data-sg-note]'); if (n) n.textContent = t; }; let open = null, db = null; const em = String(p.email).trim().toLowerCase();
        const send = async b => { b.disabled = true; say('Sending...'); if (!open) { let e = null; try { const x = await sb.rpc('agent_signup_open', { p_snapshot: snap.id, p_agreement: ag.id, p_person: p.id, p_mode: 'in_person', p_fee: F.pick(ag.config) }); open = x.data; e = x.error; } catch (x) { e = x; } if (e || !open) { open = null; b.disabled = false; return say(nosignal(e, 'Not opened.')); } }
          const bad = await sendCode(open.id); if (!host.isConnected) return; b.disabled = false; if (bad) return say(bad);
          if (!host.querySelector('[data-sg-code]')) { host.innerHTML = `<h3 class="apv-h3">${nm(p.legal_name)}</h3>${codeForm('sgT' + p.id.slice(0, 6), '')}`; host.querySelector('[data-sg-again]').addEventListener('click', e => send(e.currentTarget)); const c = host.querySelector('[data-sg-check]'), i = host.querySelector('[data-sg-code]'); i.addEventListener('keydown', e => { if (e.key === 'Enter') c.click(); }); c.addEventListener('click', () => check(c, i)); i.focus(); } say(`Sent to ${first(p)}'s own email. It can take a minute.`); };
        const check = async (c, i) => { const t = codeOf(i.value); if (t.length < 6) return say('Type the whole code from the email.'); c.disabled = true; say('Checking...'); let e = null, V = null; db = db || H.second(); try { e = (await db.auth.verifyOtp({ email: em, token: t, type: 'email' })).error; if (!e) { const x = await db.rpc('vendor_signup_read', { p_snapshot: snap.id }); if (x.error) { if (host.isConnected) { c.disabled = false; say(`Not opened. ${said(x.error)}`); } return; } V = x.data; } } catch (x) { e = x; } if (!host.isConnected) return; if (e || !V) { c.disabled = false; return say(codeSaid(e)); }
          V.shown_at = new Date().toISOString(); agreePart({ host, V, text, db, sid: snap.id, tim: true, done: async () => { try { await db.auth.signOut({ scope: 'local' }); } catch (_) { } if (live()) await load(); } }); const h = host.querySelector('h3'); if (h) { h.focus({ preventScroll: true }); h.scrollIntoView({ block: 'center' }); } };
        await send(host.querySelector('[data-turn-go]'));
      }
      // read when it is opened, not before: he may never go there
      o.doc.addEventListener('click', e => { if (e.target.closest('[data-apv-page="3"]') && !drawn) { drawn = true; box.innerHTML = '<div class="loading">Loading...</div>'; load(); } });
      return { open: () => { H.openPage(doc, 3, true); if (!drawn) { drawn = true; load(); } } };
    }

    return { feeBox, settings, usual, card, present, vendor, ask, usualNow: () => USUAL };
  };
})();
