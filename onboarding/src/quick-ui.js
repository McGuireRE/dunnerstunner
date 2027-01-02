// One short process for every home (138; Tim, 2 January 2027, on the quick listing: "it would be better working on optimising the existing process"). Every home starts at
// "Which home?", then a short appraisal, the agreement, and signing. What an appraisal can say beyond its one page is added, one thing at a time, on "Add more".
// It grew from the quick listing (122; Tim, 30 December 2026: "I need to get things going straight away"), and is a shorter way through what is there already: the appraisal
// is an ordinary one (setup.basic, with setup.extras for what is added), sent by the one send step, and Agreement and Sign are the ordinary appointment (T, in app.js) laid
// out short, with its own checks, its own saving and its own signing. Rules and words: quick-core.js, and appraisal-core.js for the extras
//   const QKU = window.QUICKUI(H)
//     .list(pid)           which home: an address and its owners, or a home on file, and its appraisal is started
//     .appraisal(p, a)     the short appraisal, on the way to an agreement      .basic(id, open, given)   the same page by the appraisal's own address; open() when it isn't a short draft. given: one he has sent is shown too
//     .more(id)            what can be added to it                              .agree(id)   from an appraisal to its home's agreement, started if there is none
//     .onward(rec)         where a short appraisal's last button goes while he presents it, or ''
//     .agreements()        Documents: every agency agreement
//     .fresh(id) .opened(id)   whether an agreement has just been come on to from its appraisal, until it has opened
//     .start(T) .path(T) .short(T) .show(T) .signHTML(parts) .idHTML(key, name)   the appointment's two short pages, called by app.js
(function () {
  window.QUICKUI = function (H) {
    const Q = window.QL, A = window.APPR, F = window.FEE, { $, $$, esc, sb } = H, nm = s => `<span translate="no">${esc(s)}</span>`, cash = n => '$' + Number(n || 0).toLocaleString('en-NZ'), KEEP = () => H.keep();
    const one = async (t, id) => { const d = await H.must(sb.from(t).select('*').eq('id', id)); return (Array.isArray(d) ? d[0] : d) || null; }, soft = async q => { try { const { data, error } = await q; return error ? null : data; } catch (_) { return null; } };
    const why = (e, t) => H.netErr(e) ? `${t} Check you have signal, then try again.` : `${t} ${String((e && e.message) || 'Try again').replace(/\.?$/, '.')}`, dayOf = t => H.shortDay(t), shut = o => o ? ' open' : '', cp = x => JSON.parse(JSON.stringify(x));
    // two devices at the same agreement at the same moment: the database lets one of them go, and says so in its own words
    const busy = e => ['40P01', '55P03', '40001', '57014'].includes(String((e || {}).code || '')) || /deadlock|lock timeout|could not obtain lock|statement timeout/i.test((e || {}).message || '');
    const go = (path, instead) => { if (!instead) return H.portalNav(path); H.clean(); H.setAddr(path, 'replace'); return H.portalOpen(path); };

    const STEPS = ['Appraisal', 'Agreement', 'Sign'], strip = n => `<ol class="qk-strip" aria-label="The steps">${STEPS.map((t, i) => `<li${i < n ? ' class="done"' : i === n ? ' class="on" aria-current="step"' : ''}>${t}</li>`).join('')}</ol>`;
    const START = 'Appraise or list a home', wait = t => { H.header(t, '', 0); H.actions(false); document.body.classList.remove('apv-present'); H.main().innerHTML = '<div class="loading">Loading...</div>'; };
    // the page a database refusal points to: the agreement already there, or the home whose owners need a look
    const at = e => /^(agreement|property) ([A-Za-z0-9-]+)$/.exec((e || {}).details || '') || [], fixLink = (e, pid) => { const [, k, id] = at(e); return k === 'property' ? H.plink(`properties/${id}`, 'Open the home\'s page', 'btn ghost') : k && pid ? H.plink(`properties/${pid}/agreement/${id}`, 'Open the agreement', 'btn ghost') : ''; };

    /* ── which home ── */
    // the owners on a home's file, or for a lead's home with none, the people on the lead
    async function fileOf(id) {
      const pf = await H.portalPF(id); let L = pf.people.filter(x => x.legal_name || x.email); const own = L.some(x => String(x.legal_name || '').trim());
      if (!L.length) L = ((await soft(sb.rpc('agent_lead_people_for', { p_property: id }))) || []).filter(x => !x.part || ['owner', 'co_owner'].includes(x.part)).map(x => ({ legal_name: x.name, email: x.email, phone: x.phone }));
      return { pf, own, L: L.map(x => ({ legal_name: x.legal_name || '', email: x.email || '', pref_name: x.pref_name || '', phone: x.phone || '', on: true })) };
    }
    // its appraisal, started from the template for its suburb: the one on its newest appraisal, else the one in its address. o: { key, pid, address, differ, people, another }
    async function begin(o) {
      const [L, rows] = await Promise.all([H.tpls().catch(() => null), o.pid ? soft(sb.from('appraisal_views').select('setup,updated_at').eq('property_id', o.pid).order('updated_at', { ascending: false })) : []]);
      const sub = (rows || []).map(r => String((r.setup || {}).suburb || '').trim()).find(Boolean) || A.suburbOf(o.address), t = A.suggestTemplate(L || [], sub);
      try { return await sb.rpc('agent_home_start', { p_key: o.key, p_property: o.pid || null, p_address: o.address, p_different: !!o.differ, p_people: o.people || [], p_template: t ? t.id : null, p_another: !!o.another }); } catch (e) { return { error: e }; }
    }
    const notYet = (e, typed) => H.netErr(e) ? `Not started yet: no signal. ${typed ? 'What you typed is kept here. Tap Next again when you have it.' : 'Try again when you have it.'}` : busy(e) ? 'Not started yet: this home is being saved on your other device. Try again.' : why(e, '').trim();
    async function list(pid) {
      if (!pid) return form({}); const seq = H.seq(); wait(START); const p = await one('properties', pid); if (seq !== H.seq()) return; if (!p) return H.missing();
      const [f, rows, off] = await Promise.all([fileOf(pid), H.must(sb.from('appraisal_views').select('id,title,status,created_at,updated_at,setup').eq('property_id', pid).order('updated_at', { ascending: false })), H.shelf()]); if (seq !== H.seq()) return;
      // only this round's: one from before the home changed hands can't go on to an agreement
      const mine = (rows || []).filter(r => r.status !== 'archived' && !off.has(r.id) && !(p.cycle_at && r.created_at < p.cycle_at)); if (mine.length) return have(p, mine, f);
      return f.own ? straight({ key: crypto.randomUUID(), pid, address: p.address || '' }) : form({ pid, address: p.address || '', people: f.L });
    }
    // nothing to ask: the home and its owners are on file
    async function straight(o) {
      const seq = H.seq(), r = await begin(o); if (seq !== H.seq()) return; if (!r.error && r.data) return go(`appraisals/${r.data.appraisal_id}/basic`, true);
      H.main().innerHTML = `<div class="view-pad qk" id="qlBad"><h1 translate="no">${esc(o.address)}</h1><p role="status">${esc(notYet(r.error))}</p><div class="toolbar"><button class="btn primary" type="button" id="qlAgain">Try again</button>${fixLink(r.error, o.pid)}</div></div>`;
      $('#qlAgain').addEventListener('click', e => { e.currentTarget.disabled = true; straight(o); }); H.top();
    }
    // a home with appraisals already: carry on with one, or start another
    function have(p, mine, f) {
      const sent = mine.find(r => r.status === 'sent'), to = r => r.status === 'sent' || !(r.setup || {}).v ? '' : A.isBasic(r.setup) ? '/basic' : '/steps';
      H.header(START, '', 0); H.main().innerHTML = `<div class="view-pad qk" id="qlHave"><h1 translate="no">${esc(p.address || 'This home')}</h1><ul class="qk-ags" id="apsMine">${mine.map(r => `<li>${H.plink(`appraisals/${r.id}${to(r)}`, `<span><strong translate="no">${esc(r.title || 'Appraisal')}</strong><span class="small">${r.status === 'sent' ? 'Sent' : 'Not given yet'}, updated ${esc(dayOf(r.updated_at))}</span></span><span class="qk-st${r.status === 'sent' ? '' : ' hot'}">${r.status === 'sent' ? 'Open' : 'Carry on'}</span>`, 'qk-ag')}</li>`).join('')}</ul>
        <div class="toolbar">${sent ? H.plink(`appraisals/${sent.id}/agree`, 'On to the agreement', 'btn primary') : ''}<button class="btn ${sent ? 'ghost' : 'primary'}" type="button" id="qlAnother">Start another appraisal</button></div></div>`;
      const b = $('#qlAnother'), key = crypto.randomUUID(); b.addEventListener('click', async () => { if (!f.own) return form({ pid: p.id, address: p.address || '', people: f.L, another: true });   // no owner on file yet: that is asked first
        b.disabled = true; H.atBtn(b, 'Starting...', 'busy'); const r = await begin({ key, pid: p.id, address: p.address || '', another: true });
        if (r.error || !r.data) { b.disabled = false; return H.atBtn(b, notYet(r.error), 'err'); } if (b.isConnected) go(`appraisals/${r.data.appraisal_id}/basic`, true); }); H.top();
    }
    // from: the home he came from, when its file has no owner yet. What he has typed here already comes first
    async function form(from) {
      const slot = from.pid || 'new', seq = H.seq(), had = KEEP().peek('qlist', slot) || {}, S = { pid: had.pid || from.pid || '', key: had.key || '', sig: had.sig || '', people: (had.people || []).length ? cp(had.people) : (from.people || []).length ? cp(from.people) : [{}], pick: null };
      H.header(START, '', 0); H.actions(false); document.body.classList.remove('apv-present');
      H.main().innerHTML = `<div class="view-pad qk" id="qlPage"><h1>Which home?</h1><div id="qlTop" hidden></div>
        <label class="f" for="qlAddr">Address</label><input type="text" id="qlAddr" autocomplete="off" maxlength="300" value="${esc(had.address || from.address || '')}"><div id="qlMatch"></div><p class="small" id="qlOn" role="status" hidden>On file. Check the owners below.</p>
        <div id="qlPeople" class="wg"></div><button class="btn link" type="button" id="qlAdd">+ Add another owner</button>
        <div class="toolbar"><button class="btn primary" type="button" id="qlNext">Next</button></div><div id="qlSays" class="small" role="status"></div></div>`;
      const page = $('#qlPage'), addr = $('#qlAddr'), here = () => page.isConnected && seq === H.seq(), tidy = s => String(s || '').replace(/\s+/g, ' ').trim();
      const pull = () => { $$('[data-qlp]', page).forEach(c => { const p = S.people[+c.dataset.qlp], n = $('[data-k=legal_name]', c).value; if (tidy(n) !== tidy(p.legal_name) && p.on) S.people[+c.dataset.qlp] = { legal_name: n, email: $('[data-k=email]', c).value }; else { p.legal_name = n; p.email = $('[data-k=email]', c).value; } }); return S.people; };
      const draw = () => { $('#qlPeople').innerHTML = S.people.map((p, i) => `<div class="qk-owner" data-qlp="${i}"><label class="f" for="qlN${i}">${S.people.length > 1 ? `Owner ${i + 1}: full legal name` : 'Owner\'s full legal name'}</label><input type="text" id="qlN${i}" data-k="legal_name" autocomplete="off" maxlength="200" value="${esc(p.legal_name || '')}">
          <label class="f" for="qlE${i}">Email</label><input type="email" id="qlE${i}" data-k="email" autocomplete="off" maxlength="200" value="${esc(p.email || '')}">${S.people.length > 1 ? `<button class="btn link" type="button" data-qlrm="${i}">Remove</button>` : ''}</div>`).join('');
        $$('[data-qlrm]', page).forEach(b => b.addEventListener('click', () => { pull(); S.people.splice(+b.dataset.qlrm, 1); draw(); })); };
      const onFile = () => { $('#qlOn').hidden = !S.pid; $('#qlMatch').hidden = !!S.pid; }; draw(); onFile();
      addr.addEventListener('input', () => { S.pid = ''; onFile(); });
      $('#qlAdd').addEventListener('click', () => { pull(); S.people.push({}); draw(); $(`#qlN${S.people.length - 1}`).focus(); });
      KEEP().mount({ kind: 'qlist', id: slot, name: START, path: from.pid ? `appraisals/new/${from.pid}` : 'appraisals/new', srv: { address: null, pid: null, people: null, key: null, sig: null }, slot: '#qlNone', area: '#qlPage', top: '#qlTop', at: { address: '#qlAddr', people: '#qlPeople' }, bare: true, draw: () => { },
        read: () => cp({ address: addr.value.trim(), pid: S.pid, people: pull(), key: S.key, sig: S.sig }) });
      // a home on file brings its owners, for him to check; a lead's home with none on file brings the people on the lead. What he typed that isn't one of them stays
      const pick = async (id, b) => { b.disabled = true; let pf, L = []; try { ({ pf, L } = await fileOf(id)); }
        catch (e) { b.disabled = false; return H.atBtn(b, why(e, 'Not opened.'), 'err'); }
        if (!here()) return; const low = s => tidy(s).toLowerCase(), typed = pull().filter(p => (tidy(p.legal_name) || tidy(p.email)) && !p.on && !L.some(x => low(x.legal_name) === low(p.legal_name) || (low(p.email) && low(x.email) === low(p.email))));
        S.pid = id; addr.value = pf.p.address || ''; S.people = L.concat(typed); if (!S.people.length) S.people = [{}];
        draw(); onFile(); $('#qlSays').innerHTML = ''; page.dispatchEvent(new Event('change')); };
      const ready = (async () => { const props = await H.markLeadProps((await soft(sb.from('properties').select('id,address,stage,updated_at,profile_only').order('updated_at', { ascending: false }))) || []);
        if (here()) { S.pick = H.addrPicker({ input: addr, box: $('#qlMatch'), props, attr: 'ql-prop', pick: 'Use this home', differId: 'qlDiffer', onPick: pick }); onFile(); } })();
      const btn = $('#qlNext'), says = (t, el) => { H.atBtn(btn, t, 'err'); if (el) el.focus(); };
      btn.addEventListener('click', async () => {
        const a = tidy(addr.value); if (a.length < 3) return says('Add the address.', addr); btn.disabled = true; await ready; if (!here()) return; btn.disabled = false;
        const st = S.pick ? S.pick.state() : {}, block = S.pid ? '' : H.pickBlock(st), asked = !!S.key && S.sig === JSON.stringify([S.pid, a, !!st.differ, Q.people(pull()).people]); if (block && !asked) return says(block);   // asked already: the home on file may be the one that tap made
        const w = Q.people(pull()); if (w.bad) return says(w.bad, $(`#ql${/email/i.test(w.bad) ? 'E' : 'N'}${Math.max(0, w.at)}`));
        // the same home and people keep the same key, so a tap whose answer was lost, or a second tap, is answered with what the first one made
        const sig = JSON.stringify([S.pid, a, !!st.differ, w.people]); if (!S.key || S.sig !== sig) { S.key = crypto.randomUUID(); S.sig = sig; } page.dispatchEvent(new Event('change'));
        btn.disabled = true; $('#qlSays').innerHTML = ''; H.atBtn(btn, 'Starting...', 'busy'); const r = await begin({ key: S.key, pid: S.pid, address: a, differ: st.differ, people: w.people, another: !!from.another && S.pid === from.pid });
        if (r.error || !r.data) { btn.disabled = false; H.atBtn(btn, notYet(r.error, true), 'err'); if (here()) $('#qlSays').innerHTML = fixLink(r.error, S.pid); return; }
        KEEP().drop('qlist', slot); if (here()) go(`appraisals/${r.data.appraisal_id}/basic`, true); });
      H.top();
    }

    /* ── the short appraisal ── */
    const chainOf = sd => [...new Set(sd.snaps.map(s => s.appraisal_id))], live = g => g && !['ended', 'cancelled'].includes(g.status);
    // the version they hold: the newest one sent and not withdrawn, whichever one the agreement was started with. An updated version not sent yet is never shown in its
    // place: it is a link on the page. The one the agreement names, when it isn't sent itself, stays unless they hold one that is still in date
    async function appraisal(p, a) {
      const seq = H.seq(), ag = await one('agreements', a), aid = ((ag || {}).config || {}).quick && ag.config.quick.appraisal; if (seq !== H.seq()) return; if (!ag || ag.property_id !== p || !aid) return H.missing();
      let [rec, people, sd, evs] = await Promise.all([one('appraisal_views', aid), H.must(sb.from('agreement_people').select('*').eq('agreement_id', a).order('position')), H.sentData(aid), givenOf(ag)]); if (seq !== H.seq()) return; if (!rec) return H.missing();
      const s = sd.snaps.find(x => !H.withdrawn(sd, x)); if (s && s.appraisal_id !== rec.id && (rec.status === 'sent' || !H.expired(s))) { rec = await one('appraisal_views', s.appraisal_id); if (seq !== H.seq()) return; if (!rec) return H.missing(); }
      return draw({ rec, ag, people: people || [], sd, given: evs, path: `properties/${p}/quick/${a}/appraisal` });
    }
    // signed while the appraisal was still to come: the day it was given, if he has recorded one
    const waits = g => !!g && ['signed', 'countersigned'].includes(g.status) && (g.config || {}).appr === 'pending', givenOf = async g => waits(g) ? H.given(await H.must(sb.from('agreement_events').select('kind,detail,at').eq('agreement_id', g.id).eq('kind', 'appraisal_given'))) : '';
    async function basic(id, open, given) {
      const seq = H.seq(), rec = ((await soft(sb.from('appraisal_views').select('*').eq('id', id))) || [])[0]; if (seq !== H.seq()) return;
      if (given && rec && rec.status !== 'sent' && !A.isBasic(rec.setup) && (rec.setup || {}).v) return go(`appraisals/${id}/steps`, true); if (!rec || (rec.status === 'sent' ? !given : !A.isBasic(rec.setup))) return open();
      const [sd, ags] = await Promise.all([H.sentData(id), rec.property_id ? H.must(sb.from('agreements').select('*').eq('property_id', rec.property_id).order('created_at', { ascending: false })) : []]), ids = [id].concat(chainOf(sd)), ag = (ags || []).find(g => live(g) && ids.includes(((g.config || {}).quick || {}).appraisal)) || null;
      const people = ag ? await H.must(sb.from('agreement_people').select('*').eq('agreement_id', ag.id).order('position')) : rec.property_id ? ((await H.must(sb.from('property_people').select('*').eq('property_id', rec.property_id).order('position'))) || []).filter(x => (x.role || 'owner') === 'owner') : [];
      const gave = await givenOf(ag); if (seq !== H.seq()) return; H.setAddr(`appraisals/${id}/basic`, 'replace'); return draw({ rec, ag, people: people || [], sd, given: gave, path: `appraisals/${id}/basic` });
    }
    // the home's own agreement, started if there is none (138): the home's file and its owners go onto it, and no fee. P.ag and P.people once it is there; { bad, err } when it can't be
    // come on to from its appraisal, and not opened yet: it takes the package in Your campaign as it opens (tCampIn, in app.js). Kept on this device until then, so a refresh, or the app closed after no signal, still does
    const FK = 'qkFresh', freshL = () => { try { return JSON.parse(localStorage.getItem(FK)) || []; } catch (_) { return []; } }, freshPut = l => { try { localStorage.setItem(FK, JSON.stringify(l.slice(-20))); } catch (_) { } };
    async function ensure(P) {
      if (P.ag) return {}; let r; try { r = await sb.rpc('agent_home_agree', { p_appraisal: P.rec.id }); } catch (e) { r = { error: e }; }
      if (r.error || !r.data) return { err: r.error || {}, bad: busy(r.error) ? 'This home is being changed on your other device. Try again.' : H.netErr(r.error) ? 'The agreement isn\'t started yet: no signal. Try again when you have it.' : why(r.error, '').trim() };
      try { P.people = (await H.must(sb.from('agreement_people').select('*').eq('agreement_id', r.data.agreement_id).order('position'))) || []; P.ag = await one('agreements', r.data.agreement_id); freshPut(freshL().filter(x => x !== r.data.agreement_id).concat(r.data.agreement_id)); } catch (e) { return { err: e, bad: why(e, 'The agreement didn\'t open.') }; } return P.ag ? {} : { err: {}, bad: 'The agreement didn\'t open. Try again.' };
    }
    const noAg = (b, P, q) => { b.disabled = false; H.atBtn(b, q.bad, 'err'); const s = $('#qaSays'); if (s) s.innerHTML = fixLink(q.err, P.rec.property_id); };
    // the copy they hold: sent, its email gone, in date, and not withdrawn
    const held = sd => sd.snaps.find(s => { const m = sd.mails.find(x => x.snapshot_id === s.id); return !H.withdrawn(sd, s) && !H.expired(s) && m && m.status === 'sent'; });
    // from any appraisal to its home's agreement: started if there is none, with the appraisal they hold on it, and open at the page it was up to
    async function agree(id) {
      const seq = H.seq(); wait('Agreement'); const rec = await one('appraisal_views', id); if (seq !== H.seq()) return; if (!rec) return H.missing(); const P = { rec, ag: null, people: [], sd: await H.sentData(id) }; if (seq !== H.seq()) return;
      let q = await ensure(P); if (seq !== H.seq()) return; const [, k, a] = at(q.err); if (k === 'agreement') return go(`properties/${rec.property_id}/agreement/${a}`, true); const s = !q.bad && held(P.sd); if (s) q = await settle(P, s); if (seq !== H.seq()) return;
      if (!q.bad) return go(`properties/${P.ag.property_id}/quick/${P.ag.id}/${Q.where(P.ag, P.people)}`, true);
      H.main().innerHTML = `<div class="view-pad qk" id="qgBad"><h1>Agreement</h1><p role="status">${esc(q.bad)}</p><div class="toolbar"><button class="btn primary" type="button" id="qgAgain">Try again</button>${fixLink(q.err, rec.property_id)}${rec.property_id ? H.plink(`appraisals/new/${rec.property_id}`, 'Start a new appraisal', 'btn ghost') : ''}</div></div>`; $('#qgAgain').addEventListener('click', () => agree(id)); H.top();
    }
    // presenting a short appraisal: its last button goes on to the agreement, unless the one they have is out to be signed, or signed
    async function onward(rec) {
      if (!rec.property_id || !A.isBasic(rec.setup)) return ''; const [L, p] = await Promise.all([H.must(sb.from('agreements').select('id,status,created_at').eq('property_id', rec.property_id)), one('properties', rec.property_id)]), now = (L || []).filter(g => live(g) && !((p || {}).cycle_at && g.created_at < p.cycle_at));
      if (now.some(g => g.status !== 'draft')) return ''; const ps = now.length ? (await H.must(sb.from('agreement_people').select('id,signed_at').in('agreement_id', now.map(g => g.id)))) || [] : []; return ps.some(x => x.signed_at) ? '' : `appraisals/${rec.id}/agree`;
    }
    // put: what goes on, or how to work it out from the agreement as it is now
    // an agreement nobody has signed or been sent takes what is put here, one part at a time, as the appointment's own pages save it. { ok }, { no } (it can't take it), or { bad }
    async function agSet(P, put) {
      const g = P.ag && await one('agreements', P.ag.id); if (!g) return { no: true }; P.ag = g; if (g.status !== 'draft' || P.people.some(x => x.signed_at)) return { no: true }; if (typeof put === 'function') put = put(g);
      const p = {}, was = {}; Object.keys(put).forEach(k => { const a = (g.config || {})[k]; if (JSON.stringify(a === undefined ? null : a) === JSON.stringify(put[k])) return; p['c:' + k] = put[k]; was['c:' + k] = a === undefined ? null : a; }); if (!Object.keys(p).length) return { ok: true };
      const r = await H.agKeep(g.id, { p, was }); if (r.error || !r.data) return { bad: why(r.error, 'The agreement didn\'t save.') }; if (!r.data.ok) return { bad: 'The agreement was changed on your other device just now. Try again.' }; P.ag = r.data.row; return { ok: true };
    }
    const quickOf = (P, later) => { const q = Object.assign({}, (P.ag.config || {}).quick); if (later) q.later = true; else delete q.later; return q; }, midOf = P => { const r = ((P.rec.fields || {}).ranges || [])[0] || {}; return Q.mid(r.low, r.high); };
    // which version of this appraisal the agreement holds now; 0 for none of them
    const holds = (g, s) => { const c = g.config || {}, m = /[?&]appraisal=([^&#]+)&v=(\d+)/.exec(c.apprUrl || ''); return c.appr === 'done' && m && decodeURIComponent(m[1]) === String(s.chain_id) ? +m[2] : 0; };
    // it is theirs: the agreement says so, with the sent copy's permanent link and the middle of the range. On it already: his own example price stays as he has it, and a newer version is never taken back to an older one
    // 135: the link may be on this version already, moved there by the database as it was sent, with the example still from the one before
    const settle = (P, s) => agSet(P, g => { const c = g.config || {}, v = holds(g, s), same = v === s.version && (c.quick || {}).appraisal === s.appraisal_id && String(c.ask || '').trim(), quick = Object.assign(quickOf(P), { appraisal: s.appraisal_id }); return v > s.version ? {} : same ? { quick }
      : Object.assign({ appr: 'done', apprUrl: H.versionUrl(s.chain_id, s.version), apprHow: null, quick }, midOf(P) ? { ask: midOf(P), askBasis: 'median' } : {}); });
    const on = P => P.ag.status === 'draft' ? go(`properties/${P.ag.property_id}/quick/${P.ag.id}/table`) : (P.ag.config || {}).appr === 'pending' ? H.agentDetail(P.ag.id, false, 'varPanel') : go(`properties/${P.ag.property_id}/agreement/${P.ag.id}`);   // signed while it was still to come: its date is recorded where it always is
    const owners = P => P.people.filter(x => String(x.legal_name || x.email || '').trim() && x.role !== 'former'), mailTo = P => owners(P).filter(x => Q.EMAIL.test(String(x.email || '').trim()));
    const goes = P => P.ag ? P.ag.status === 'draft' : !!P.rec.property_id, SAYS = '<div id="qaSays" class="small" role="status"></div>';   // goes: the agreement can still take it, or there is none yet
    const otherHTML = P => { if (!goes(P)) return ''; const h = ((P.ag || {}).config || {}).apprHow || ''; return `<div class="choices"><label class="choice cb"><input type="checkbox" id="qaOther"${h ? ' checked' : ''}><span class="mark"></span><span><span class="ct">I've given them an appraisal another way</span></span></label></div>
      <div class="card" id="qaHow" hidden><div class="ct qk-h" id="qaHowH">How they got it</div><div class="ipick" role="radiogroup" aria-labelledby="qaHowH">${Q.HOW.map(([k, t]) => `<label class="ichip"><input type="radio" name="qaHow" value="${k}"${h === k ? ' checked' : ''}><span>${t}</span></label>`).join('')}</div>
        <label class="f" for="qaLink">Link to it, if there is one</label><input type="url" id="qaLink" maxlength="1000" autocomplete="off" value="${esc(h ? P.ag.config.apprUrl || '' : '')}"></div>`; };
    const laterHTML = P => goes(P) ? '<button class="btn link" type="button" id="qaLater">Give it later</button>' : '';
    // signed already, and someone on it can't be emailed: the day they got it, recorded as Needs you records it (it starts the agreement)
    const gaveHTML = P => !waits(P.ag) ? '' : P.given ? `<p class="qk-ok" id="qaGaveOn">Recorded as given ${esc(H.longDay(P.given))}</p>` : owners(P).length > mailTo(P).length ? `<div class="card" id="qaGave"><div class="ct qk-h">Given it another way?</div><label class="f" for="qaGaveDay">The day they got it</label><input type="date" id="qaGaveDay" data-nodirty value="${esc(H.nzDay(H.now()))}"><div class="toolbar"><button class="btn primary" type="button" id="qaGaveGo">Written appraisal given</button></div></div>` : '';
    function gaveWire(P) {
      const b = $('#qaGaveGo'); if (!b) return; b.addEventListener('click', async () => { const d = $('#qaGaveDay').value; if (!d || d > H.nzDay(H.now())) return H.atBtn(b, 'Choose the day it was given: today or earlier.', 'err');
        b.disabled = true; try { await KEEP().flushAll(); await H.givenPut(P.ag.id, d); } catch (e) { b.disabled = false; return H.atBtn(b, why(e, 'Not recorded.'), 'err'); } H.toast('Recorded. The review date is now 90 days on.'); H.clean(); go(`properties/${P.ag.property_id}/agreement/${P.ag.id}`); });
    }
    // a tick for "another way" takes the place of giving it from here
    function otherWire(P, range) {
      const o = $('#qaOther'), l = $('#qaLater'), sync = () => { const y = !!o && o.checked; if ($('#qaHow')) $('#qaHow').hidden = !y; $$('[data-qagive]').forEach(e => { e.hidden = y; }); if ($('#qaOn2')) $('#qaOn2').hidden = !y; }; if (o) { o.addEventListener('change', sync); sync(); }
      const b = $('#qaOn2'); if (b) b.addEventListener('click', async () => { const how = ($('[name=qaHow]:checked') || {}).value, link = $('#qaLink').value.trim(), no = Q.linkBad(link), r = range(); if (!how) return H.atBtn(b, 'Say how they got it.', 'err'); if (no) return H.atBtn(b, no, 'err'); if (r.bad) return H.atBtn(b, r.none ? 'Add your range. The agreement\'s dollar example uses the middle of it.' : r.bad, 'err');
        b.disabled = true; await KEEP().flushAll(); const e = await ensure(P); if (e.bad) return noAg(b, P, e); const q = await agSet(P, () => ({ appr: 'done', apprHow: how, apprUrl: link || null, ask: Q.mid(r.low, r.high), askBasis: 'median', quick: quickOf(P) })); b.disabled = false; if (q.bad) return H.atBtn(b, q.bad, 'err'); H.clean(); on(P); });
      if (l) l.addEventListener('click', async () => { l.disabled = true; await KEEP().flushAll(); const e = await ensure(P); if (e.bad) return noAg(l, P, e); const q = await agSet(P, () => ({ appr: 'pending', apprHow: null, apprUrl: null, quick: quickOf(P, true) })); l.disabled = false; if (q.bad) return H.atBtn(l, q.bad, 'err'); H.clean(); on(P); });
    }
    const rangeSaid = l => (l || []).filter(r => +r.low > 0 && +r.high > 0).map(r => `${cash(r.low)} to ${cash(r.high)}`).join(', ');
    async function draw(P, focus) {
      const { rec } = P, isB = A.isBasic(rec.setup), s = P.sd.snaps.find(x => x.appraisal_id === rec.id); H.header(rec.address || 'Appraisal', '', 0); H.actions(false); document.body.classList.remove('apv-present');
      if (rec.status === 'sent' && s) return drawSent(P, s, isB, focus);
      if (!isB) { H.main().innerHTML = `<div class="view-pad qk" id="qaPage"><h1>Appraisal</h1><div class="card"><p>You've started the full appraisal for this home.</p>${H.plink(`appraisals/${rec.id}/steps`, 'Carry on with it', 'btn primary')}</div>${otherHTML(P)}${gaveHTML(P)}<div class="toolbar"><button class="btn primary" type="button" id="qaOn2" hidden>On to the agreement</button>${laterHTML(P)}</div>${SAYS}</div>`;
        gaveWire(P); otherWire(P, () => { const r = ((rec.fields || {}).ranges || [])[0] || {}; return Q.range(r.low, r.high); }); return H.top(); }
      return drawBasic(P);
    }
    // sent: given to them, or sealed with its email still to go
    function drawSent(P, s, isB, focus) {
      const m = P.sd.mails.find(x => x.snapshot_id === s.id), gone = H.withdrawn(P.sd, s), late = H.expired(s), who = Q.and((s.recipients || []).map(r => String(r.name || '').trim().split(/\s+/)[0] || r.email)), ok = !gone && !late && !!m && m.status === 'sent', again = !gone && m && ['failed', 'queued'].includes(m.status);
      const words = gone ? 'You\'ve withdrawn this appraisal.' : ok ? `Given to ${nm(who)} by email` : again ? 'The email didn\'t go. The appraisal is sealed, and they don\'t have it yet.' : late ? 'This appraisal is out of date.' : m ? 'The email may have gone. Check your sent mail before you send it again.' : 'Whether the email went couldn\'t be read just now. Open this page again.';
      const canOther = !ok && goes(P), next = P.sd.draft && P.sd.draft.id !== P.rec.id ? P.sd.draft.id : '';   // next: an updated version he has begun and not sent
      H.main().innerHTML = `<div class="view-pad qk" id="qaPage">${strip(0)}<h1>Appraisal</h1><div class="card"><div class="ct qk-h">Your range</div><p translate="no">${esc(rangeSaid((P.rec.fields || {}).ranges)) || 'See the appraisal'}</p>
          <p class="${ok ? 'qk-ok' : 'qk-no'}" id="qaGiven" role="status" tabindex="-1">${words}</p><p class="small">Sent ${esc(dayOf(s.sent_at))}${s.valid_until && !late ? `, valid until ${esc(H.longDay(s.valid_until))}` : ''}.</p><div id="qaOut"></div></div>
        ${canOther ? otherHTML(P) : ''}${gaveHTML(P)}<div class="toolbar">${again ? '<button class="btn primary" type="button" id="qaAgain" data-qagive>Send the email again</button>' : ''}${ok && P.rec.property_id ? '<button class="btn primary" type="button" id="qaOn">On to the agreement</button>' + H.plink(`properties/${P.rec.property_id}`, 'Leave it there for now', 'btn ghost') : ''}${canOther ? '<button class="btn primary" type="button" id="qaOn2" hidden>On to the agreement</button>' + laterHTML(P) : ''}${next ? H.plink(`appraisals/${next}/steps`, 'Carry on with the updated version', ok ? 'btn ghost' : 'btn primary') : ''}${H.plink(`appraisals/${P.rec.id}`, 'Open the appraisal', 'btn link')}</div>${SAYS}</div>`; gaveWire(P); H.outNote(P.rec, s.chain_id, s.version).then(h => { const o = $('#qaOut'); if (o && h) o.innerHTML = h; });
      const b = $('#qaOn'); if (b) b.addEventListener('click', async () => { b.disabled = true; const e = await ensure(P); if (e.bad) return noAg(b, P, e); const q = await settle(P, s); b.disabled = false; if (q.bad) return H.atBtn(b, q.bad, 'err'); on(P); });
      const a = $('#qaAgain'); if (a) a.addEventListener('click', async () => { a.disabled = true; H.atBtn(a, 'Sending...', 'busy'); const r = await H.sendMail(m.id); if (!r.ok) { a.disabled = !!r.maybe; return H.atBtn(a, r.msg, 'err'); } m.status = 'sent'; if (P.ag) await settle(P, s); if (a.isConnected) draw(P, true); });
      if (canOther) otherWire(P, () => { const r = ((P.rec.fields || {}).ranges || [])[0] || {}; return Q.range(r.low, r.high); }); H.top(); if (focus) $('#qaGiven').focus({ preventScroll: true });
    }
    // a comparable is known by its sale in the library. An updated version's copy has no link to it (agent_appraisal_new_version), so it is matched to the same address sold
    // on the same day (link, below), and by itself until that sale is on the page
    const keyOf = c => c.sale_id || c.at || 'c:' + c.id, shows = c => !!c.shown && c.status === 'sold', dayIs = x => String(x || '').slice(0, 10);
    const saleLine = r => [`${cash(r.price)}`, r.bedrooms ? r.bedrooms + ' bed' : '', r.floor_m2 ? Math.round(r.floor_m2) + ' m²' : '', r.sold_on ? 'sold ' + dayOf(r.sold_on + 'T12:00:00+12:00') : ''].filter(Boolean).join(', ');
    async function drawBasic(P) {
      const seq = H.seq(); if (P.comps === undefined) P.comps = (await H.must(sb.from('appraisal_comps').select('id,sale_id,address,price,sold_on,bedrooms,floor_m2,shown,status,compare_text,private_note').eq('appraisal_id', P.rec.id).order('position'))) || []; if (seq !== H.seq()) return;
      const db = P.rec, rec = H.apsPut(db, KEEP().peek('appr', db.id) || {}), S = rec.setup || {}, r0 = ((rec.fields || {}).ranges || [])[0] || {}, last = P.sd.snaps[0] || null, up = !!last, to = mailTo(P), no = owners(P).filter(x => !to.includes(x)), who = Q.names(to), fig = v => typeof v === 'number' && v ? v.toLocaleString('en-NZ') : v || '', rest = ((rec.fields || {}).ranges || []).slice(1), extras = A.extrasOf(S);
      if (P.on === undefined) { P.on = new Set(P.comps.filter(shows).map(keyOf)); P.as = new Map(); P.auto = !P.comps.length && !String(S.noSales || '').trim() && !up; P.known = new Map(P.comps.map(c => [keyOf(c), Object.assign({}, c, { id: keyOf(c) })])); P.shown = Q.SHOW; P.jobs = Promise.resolve(); P.q = ''; }
      H.main().innerHTML = `<div class="view-pad qk" id="qaPage">${strip(0)}<h1>${up ? 'Updated version' : 'Appraisal'}</h1><div id="qaTop" hidden></div><div id="qaKeep">
        <div class="card" id="qaRange"><div class="ct qk-h">Your range</div><div class="row2"><div><label class="f" for="qaLow">From</label><input type="text" inputmode="numeric" id="qaLow" maxlength="14" autocomplete="off" value="${esc(fig(r0.low))}"></div><div><label class="f" for="qaHigh">To</label><input type="text" inputmode="numeric" id="qaHigh" maxlength="14" autocomplete="off" value="${esc(fig(r0.high))}"></div></div>${rest.length ? `<p class="small" id="qaRest"><span translate="no">${esc(rest.map(r => `${r.option || 'Another'}: ${rangeSaid([r]) || 'no range yet'}`).join('. '))}.</span> ${H.plink(`appraisals/${rec.id}/add/price`, 'Change', 'btn link')}</p>` : ''}</div>
        <div class="card" id="qaSales"><div class="ct qk-h" id="qaN" role="status"></div><div id="qaList" role="group" aria-labelledby="qaN"></div><div id="qaMore"></div><div id="qaNoneBox" hidden><label class="f" for="qaNone">Why there are no comparable sales</label><textarea id="qaNone" rows="3" maxlength="1000">${esc(S.noSales || '')}</textarea></div><p class="small" id="qaFacts" hidden></p></div>
        <div class="choices" id="qaSaw">${[['person', 'I\'ve inspected it in person'], ['video', 'I\'ve inspected it via video link']].map(([k, t]) => `<label class="choice"><input type="radio" name="qaSaw" value="${k}"${S.inspected === k ? ' checked' : ''}><span class="mark"></span><span><span class="ct">${t}</span></span></label>`).join('')}</div></div>
        ${H.plink(`appraisals/${rec.id}/add`, `<span>Add more</span><span class="small">${extras.length ? `${extras.length} added` : 'Marketing, how it sells, your note and more'}</span>`, 'btn ghost qk-lead')}
        ${up ? '' : otherHTML(P)}${gaveHTML(P)}
        ${no.length ?`<p class="small" data-qagive>${nm(Q.names(no))} ${no.length > 1 ? 'have' : 'has'} no email. Give ${to.length ? 'theirs' : 'it'} another way.</p>` : ''}
        ${up ? '<label class="f" for="qaChg">What\'s changed <span class="opt">(optional)</span></label><textarea id="qaChg" rows="3" maxlength="1500"></textarea>' : ''}
        <div class="toolbar">${to.length ? `<button class="btn primary" type="button" id="qaGive" data-qagive>${up ? 'Send the update' : 'Give it'} to ${nm(who)}</button>` : ''}<button class="btn primary" type="button" id="qaOn2" hidden>On to the agreement</button>${up ? '' : laterHTML(P)}</div>${SAYS}
        ${to.length ? `<details class="sg-fold" data-qagive id="qaMail"><summary>The email</summary><label class="f" for="qaSub">Subject</label><input type="text" id="qaSub" maxlength="300"><label class="f" for="qaBody">Email</label><textarea id="qaBody" rows="12"></textarea></details>` : ''}
        ${up ? `<div class="card" id="qaWas"><strong>Sent ${esc(dayOf(last.sent_at))}</strong><p class="small"><span translate="no" id="qaWasR"></span>Kept as it was.</p></div>` : ''}
        <div class="toolbar">${H.plink(`appraisals/${rec.id}/present`, 'See it as they will', 'btn link')}</div><div id="qaKept"></div></div>`;
      const page = $('#qaPage'), here = () => page.isConnected, ticked = () => P.on.size, range = () => Q.range($('#qaLow').value, $('#qaHigh').value);
      const read = () => { const l = $('#qaLow').value.trim(), h = $('#qaHigh').value.trim(); return cp({ ranges: [{ key: r0.key || 'A', option: r0.option || 'Your home', low: l, high: h }].concat(rest), inspected: ($('[name=qaSaw]:checked') || {}).value || null, noSales: ticked() ? null : $('#qaNone').value.trim() || null, preparedFor: Q.names(owners(P)) || null }); };
      KEEP().mount({ kind: 'appr', id: rec.id, name: 'Appraisal: ' + (rec.address || ''), path: P.path, srv: H.apsRaw(db), slot: '#qaKept', area: '#qaKeep', top: '#qaTop', at: { ranges: '#qaRange', inspected: '#qaSaw', noSales: '#qaNone' }, bare: ['ranges'], read, saved: (v, ks, srv, data) => { P.rec = data.row; }, draw: () => { if (here()) { const y = scrollY; drawBasic(P).then(() => scrollTo(0, y)); } } });
      if (up && last.appraisal_id) soft(sb.from('appraisal_views').select('id,fields').eq('id', last.appraisal_id)).then(d => { const t = rangeSaid((((d || [])[0] || {}).fields || {}).ranges); if (here() && t) $('#qaWasR').textContent = t + '. '; });

      /* the sales behind it */
      const home = () => { const d = (P.prop || {}).description || {}; return { id: rec.property_id, address: rec.address, bedrooms: d.pBed, floor_m2: d.pFloor, land_m2: d.pLand, kind: d.pType }; };
      const ask = async f => { const { data, error } = await sb.rpc('agent_sales_library', { p_filter: f }); if (error || !data) throw error || new Error('Try again'); return data; }, all = async f => { let L = []; for (let pg = 0; pg < 4; pg++) { const d = await ask(Object.assign({ page: pg }, f)); L = L.concat(d.rows || []); if (L.length >= d.total || !(d.rows || []).length) break; } return L; };
      const sub = A.oneSuburb(String(S.suburb || '').trim() || A.suburbOf(rec.address) || ''), low = s => String(s || '').toLowerCase(), same = (a, b) => A.addrMatch(a, b) === 'same';
      const link = rows => (rows || []).forEach(r => { if (P.comps.some(c => keyOf(c) === r.id)) return; const c = P.comps.find(x => !x.sale_id && !x.at && dayIs(r.sold_on) && dayIs(x.sold_on) === dayIs(r.sold_on) && same(x.address, r.address)); if (!c) return;
        const k = keyOf(c), was = P.known.get(k); c.at = r.id; P.as.set(k, r.id); P.known.delete(k); P.known.set(r.id, Object.assign({}, was || r, { id: r.id })); if (P.on.delete(k)) P.on.add(r.id); });
      const find = async () => { P.bad = null; P.busy = true; list(); try {
          if (P.prop === undefined) P.prop = rec.property_id ? ((await soft(sb.from('properties').select('id,description').eq('id', rec.property_id))) || [])[0] || null : null;
          for (const m of [12, 24]) { P.months = m; P.lib = sub ? Q.suggest(home(), (await all({ q: sub, from: Q.since(H.nzDay(H.now()), m), type: 'homes' })).filter(r => low(A.oneSuburb(r.suburb)) === low(sub)), { same }) : []; link(P.lib); if (P.lib.length >= Q.PICK) break; }
          if (P.auto && here()) { P.auto = false; P.lib.slice(0, Q.PICK).forEach(r => tick(r, true)); } } catch (e) { P.bad = e; P.lib = P.lib || []; }
        P.busy = false; if (here()) list(); };
      const list = () => { if (!here()) return; const n = ticked(), L = P.found || P.lib || [], top = L.slice(0, P.shown), more = L.length - top.length, held = [...P.on].filter(id => !top.some(r => r.id === id)).map(id => P.known.get(id)).filter(Boolean), y = document.activeElement && document.activeElement.dataset.qas;
        $('#qaN').textContent = P.busy && !n ? 'Finding recent sales...' : n ? `Backed by ${n} recent sale${n === 1 ? '' : 's'}` : 'No recent sales ticked';
        $('#qaList').innerHTML = held.concat(top).map(r => `<label class="qk-sale"><input type="checkbox" data-qas="${esc(r.id)}"${P.on.has(r.id) ? ' checked' : ''}><span><strong translate="no">${esc(r.address)}</strong><span class="small">${esc(saleLine(r))}</span></span></label>`).join('');
        if (!$('#qaFind')) { $('#qaMore').innerHTML = '<div id="qaBtns"></div><input type="search" id="qaFind" data-nodirty placeholder="Search your sales" aria-label="Search your Sales library" autocomplete="off">'; let t; $('#qaFind').addEventListener('input', () => { clearTimeout(t); t = setTimeout(search, 350); }); }
        $('#qaBtns').innerHTML = `${P.bad ? '<p class="small">Your Sales library couldn\'t be read just now. <button class="btn link" type="button" data-qatry>Try again</button></p>' : P.found && !P.found.length ? '<p class="small">No sales found.</p>' : ''}${more > 0 ? '<button class="btn link" type="button" data-qamore>Show more</button>' : ''}`;
        $$('[data-qamore]', page).forEach(b => b.addEventListener('click', () => { P.shown += Q.SHOW; list(); })); $$('[data-qatry]', page).forEach(b => b.addEventListener('click', () => { if (P.q) search(); else find(); }));
        $$('[data-qas]', page).forEach(c => c.addEventListener('change', () => tick(held.concat(top).find(r => r.id === c.dataset.qas), c.checked))); if (y) { const c = $(`[data-qas="${CSS.escape(y)}"]`); if (c) c.focus({ preventScroll: true }); }
        $('#qaNoneBox').hidden = !!n || !!P.busy; };
      const search = async () => { const q = $('#qaFind').value.trim(); P.q = q; P.shown = Q.SHOW; if (q.length < 2) { P.found = null; return list(); } try { const d = await ask({ q, type: 'homes' }); if (P.q !== q) return; P.found = (d.rows || []).filter(r => !r.left_out && r.property_id !== rec.property_id && !same(r.address, rec.address)); link(P.found); P.bad = null; } catch (e) { P.bad = e; P.found = []; } if (here()) list(); };
      // one he had hidden, or has written on, is hidden again when it is unticked: his words stay with it. Any other is taken off
      const kept = c => !!(c && (c.was || String(c.compare_text || '').trim() || String(c.private_note || '').trim()));
      // a tick puts the sale on the appraisal, and off it again, one at a time. One that couldn't be done is put back as it was, and said
      const tick = (r, yes) => { if (!r) return; if (P.as.has(r.id)) r = Object.assign({}, r, { id: P.as.get(r.id) }); P.known.set(r.id, r); if (yes) P.on.add(r.id); else P.on.delete(r.id); if (here()) { list(); page.querySelector('#qaKeep').dispatchEvent(new Event('change')); }
        P.jobs = P.jobs.then(async () => { const id = P.as.get(r.id) || r.id; let has = P.comps.find(c => keyOf(c) === id), q; if (P.on.has(id) !== yes || yes === (!!has && (!yes || shows(has)))) return;
          // on the appraisal already, and hidden: it is shown again, with everything he wrote on it
          const again = c => sb.from('appraisal_comps').update({ shown: true, status: 'sold' }).eq('id', c.id).eq('appraisal_id', rec.id);
          try { q = !yes ? kept(has) ? await sb.from('appraisal_comps').update({ shown: false }).eq('id', has.id).eq('appraisal_id', rec.id) : await sb.from('appraisal_comps').delete().eq('id', has.id).eq('appraisal_id', rec.id) : has ? await again(has) : await sb.rpc('agent_comp_from_sale', { p_appraisal: rec.id, p_sale: id });
            if (yes && !has && q.error && /already a comparable/.test(q.error.message || '')) { has = ((await H.must(sb.from('appraisal_comps').select('id,sale_id,address,price,sold_on,bedrooms,floor_m2,shown,status,compare_text,private_note').eq('appraisal_id', rec.id))) || []).find(c => c.sale_id === id); if (has) { P.comps.push(has); q = shows(has) ? {} : await again(has); } } } catch (e) { q = { error: e }; }
          if (q.error) { if (yes) P.on.delete(id); else P.on.add(id); if (here()) { list(); H.atBtn($('#qaFind'), why(q.error, `${r.address}: not ${yes ? 'added' : 'taken off'}.`), 'err'); } return; }
          if (!yes) { if (kept(has)) has.shown = false; else P.comps = P.comps.filter(c => c !== has); } else if (has) Object.assign(has, { shown: true, status: 'sold', was: true }); else P.comps.push({ id: ((q.data || {}).id) || null, sale_id: id, shown: true, status: 'sold' }); }); };
      if (P.lib) list(); else find();
      // what the council holds, for him to see. It never holds the page up, and goes nowhere by itself
      if (P.facts === undefined) { P.facts = ''; H.crFetch(rec.address, rec.property_id).then(d => { const v = ((d || {}).result || {}).status === 'ok' ? d.result.values || [] : [], g = k => (v.find(x => x.key === k) || {}).display || ''; P.facts = [g('land_area') ? `${g('land_area')} of land.` : '', g('capital_value') ? `Rating valuation ${g('capital_value')}.` : ''].filter(Boolean).join(' '); facts(); }, () => { }); }
      const facts = () => { const f = $('#qaFacts'); if (f && P.facts) { f.hidden = false; f.innerHTML = `${esc(P.facts)} <span class="src-badge">Looked up</span>`; } }; facts();

      /* giving it */
      let edited = false; if (to.length) { ['#qaSub', '#qaBody'].forEach(q => $(q).addEventListener('input', () => { edited = true; })); (async () => { try { await H.agentLoad(); await H.siteReady(); } catch (_) { } if (!here() || edited) return; const w = window.MAIL.appraisalDraft({ first: to.map(Q.first).filter(Boolean), address: rec.address, update: up, contact: A.contactFor(H.site() || {}), basic: !A.shortPages(S).all }); $('#qaSub').value = w.subject; $('#qaBody').value = w.body; })(); }
      otherWire(P, range); gaveWire(P);
      const b = $('#qaGive'); if (b) b.addEventListener('click', async () => {
        const no = (t, el) => { b.disabled = false; H.atBtn(b, t, 'err'); if (el) el.focus(); }, rg = range(); if (rg.bad) return no(rg.bad, $('#qaLow')); if (P.busy) return no('Your recent sales are still being found. One moment.');
        if (!ticked() && !$('#qaNone').value.trim()) return no('Tick a recent sale, or say why there are no comparable sales.', $('#qaNone')); if (!$('[name=qaSaw]:checked')) return no('Say how you inspected it first.', $('[name=qaSaw]'));
        b.disabled = true; H.atBtn(b, up ? 'Sending...' : 'Giving it to them...', 'busy'); const want = ticked(); await P.jobs; if (!here()) return; if (ticked() !== want) return no('Not sent. Check the sales, then try again.');
        let r; try { await KEEP().flushAll(); if (KEEP().clash('appr', rec.id)) return no('You changed something here on two devices. Choose which to keep first.'); const p = read(), raw = H.apsRaw(P.rec); r = await H.apsKeep(rec.id, { p, was: Object.fromEntries(Object.keys(p).map(k => [k, raw[k]])) }); } catch (e) { r = { error: e }; }
        if (!here()) return; if (r.error || !r.data) return no(why(r.error, 'Not sent.')); if (!r.data.ok) return no('This was changed on your other device while it was open here. Open the page again to see it.'); P.rec = r.data.row;
        const bad = A.checkSetup(P.rec.setup, (P.rec.fields || {}).ranges || [], { sales: want }) || (r.data.written ? '' : 'The appraisal isn\'t complete yet.'); if (bad) { const k = A.extrasOf(P.rec.setup).find(x => bad.startsWith(A.extraName(x))); $('#qaSays').innerHTML = k ? H.plink(`appraisals/${rec.id}/add/${k}`, 'Fill it in', 'btn ghost') : ''; return no(bad); } try { await H.siteReady(); } catch (_) { } const off = A.reachOffProblem(P.rec.setup, [P.rec.sections, P.rec.fields]); if (off) return no(off);
        const sub = $('#qaSub').value.trim(), body = $('#qaBody').value, chg = up ? $('#qaChg').value.trim() : '', eb = H.sendBad(sub, body, chg); if (eb) { if (!/^What's changed/.test(eb)) $('#qaMail').open = true; return no(eb); }
        const ems = to.map(x => x.email.trim().toLowerCase()), shares = up ? (P.sd.shares || []).filter(n => H.shareLive(n) && ems.includes(String(n.shared_by_email || '').toLowerCase())).map(n => n.id) : [];   // someone they shared it with gets this version too, as the Send page has it to begin with
        const g = await H.sendNow(P.rec, { to: ems, sub, body, day: H.addDays(H.nzDay(H.now()), 42), chg, shares }); if (g.bad) return no(g.bad);
        KEEP().drop('appr', rec.id); H.clean(); if ((g.data.share_mail_ids || []).length) await H.shareMail(g.data.share_mail_ids);
        try { P.rec = (await one('appraisal_views', rec.id)) || P.rec; P.sd = await H.sentData(rec.id); const s = P.sd.snaps.find(x => x.appraisal_id === rec.id); if (g.mail.ok && s && P.ag) { const q = await settle(P, s); if (q.bad) H.toast(q.bad, 'err'); } } catch (_) { return page.isConnected && H.portalOpen(P.path); }
        if (here()) draw(P, true); });
      H.top();
    }

    /* ── Add more: what a short appraisal can grow by, in the order they read it. Each opens its own boxes on a screen of its own (steps-ui.js, extra) ── */
    async function more(id) {
      const seq = H.seq(); wait('Appraisal'); const [rec, L] = await Promise.all([one('appraisal_views', id), H.tpls().catch(() => [])]); if (seq !== H.seq()) return; if (!rec) return H.missing();
      if (rec.status === 'sent' || !(rec.setup || {}).v || !A.isBasic(rec.setup)) return go(`appraisals/${id}/basic`, true); drawMore({ rec, tpls: L || [] });
    }
    const packsHTML = S => { if (typeof PACKAGES === 'undefined') return ''; const p = A.planPick(S), off = (S.plansOff || []).map(String), L = Object.keys(PACKAGES).filter(k => k === p.plan || !off.includes(k)), own = p.plan === 'custom' ? 'You recommend a list of your own.' : p.sel && PACKAGES[p.plan] ? `You recommend ${PACKAGES[p.plan].name}, with changes.` : '';
      return `<div class="pk-packs${L.length > 3 ? ' pk-four' : ''}" role="group" aria-label="The marketing you recommend">${L.map(k => `<button type="button" data-qxpk="${esc(k)}" aria-pressed="${k === p.plan && !p.sel}">${esc(PACKAGES[k].name)}<small>${esc(cash(window.APL.button(k)))}</small></button>`).join('')}</div>${own ? `<p class="small">${esc(own)}</p>` : ''}`; };
    function drawMore(M, at) {
      const { rec } = M, id = rec.id, S = rec.setup || {}, on = A.extrasOf(S), to = k => `appraisals/${id}/add/${k}`, tpl = S.template || {}, usual = A.usualExtras(S, (M.tpls.find(t => t.id === tpl.id) || {}).setup), all = on.length > 0 && usual.every(k => on.includes(k));
      const fee = S.fee && /\d/.test(JSON.stringify(S.fee)) ? F.missing(S.fee) ? 'Not finished' : 'Set for them' : 'Your usual';   // never the figures: he may have this page open beside them
      const line = (name, val, k) => `<div class="qk-row" data-qkrow="${k}"><span><span class="small">${name}</span><strong>${val}</strong></span>${H.plink(to(k), 'Change', 'btn link').replace('<a ', `<a aria-label="Change: ${esc(name)}" `)}</div>`;
      const item = ([k, name]) => { const y = on.includes(k), need = y ? A.extraNeeds(S, k) : '', none = y && !need && A.extraEmpty(S, k);
        return `<div class="qk-row qk-x" data-qx="${k}"><span><strong>${esc(name)}</strong>${need ? `<span class="small qk-need">Still needs ${esc(need)}</span>` : none ? '<span class="small">Nothing in it yet, so it isn\'t on their page</span>' : ''}</span><span class="qk-xb">${y ? H.plink(to(k), need || none ? 'Fill it in' : 'Change', 'btn link').replace('<a ', `<a aria-label="${need || none ? 'Fill in' : 'Change'}: ${esc(name)}" `) : ''}<button class="btn ghost" type="button" data-qxadd="${k}" aria-pressed="${y}" aria-label="${y ? 'Added' : 'Add'}: ${esc(name)}">${y ? 'Added' : 'Add'}</button></span></div>${k === 'mkt' && y ? packsHTML(S) : ''}`; };
      H.header(rec.address || 'Appraisal', '', 0); H.actions(false);
      H.main().innerHTML = `<div class="view-pad qk" id="qxPage">${strip(0)}<h1>Add more</h1><div class="toolbar"><button class="btn ${all ? 'ghost' : 'primary'}" type="button" id="qxAll">${all ? 'Take them all off' : 'Add my usual extras'}</button></div>
        <div class="card qk-rows">${line('Filled from your template', nm(tpl.name || 'None'), 'tpl')}${line('Your fee for them. Only you see this.', fee, 'fee')}</div>
        ${A.EXTRAS.map(g => `<div class="card qk-rows"><div class="ct qk-h">${esc(g.page)}</div>${g.items.map(item).join('')}</div>`).join('')}
        <details class="sg-fold"><summary>Anything else</summary><div class="qk-wait">${['price', 'comps', 'docs', 'words'].map(k => H.plink(to(k), window.APST.XNAME[k], 'btn link')).join('')}</div></details>
        <div class="toolbar">${H.plink(`appraisals/${id}/present`, 'See it as they will', 'btn primary')}${H.plink(`appraisals/${id}/basic`, 'Back to the appraisal', 'btn ghost')}</div></div>`;
      const page = $('#qxPage'), here = () => page.isConnected, lock = y => $$('button', page).forEach(b => { b.disabled = y; }), no = (b, t) => { lock(false); H.atBtn(b, t, 'err'); };
      // the questions he adds are asked: a set that said "ask nothing" goes back to how he usually asks them
      const asks = async r => { if (((r || {}).asks || {}).mode !== 'none') return; const d = await sb.rpc('agent_ask_defaults'); if (d.error) throw d.error; const m = (d.data || {}).mode, s = await sb.rpc('agent_ask_save', { p_appraisal: id, p: Object.assign({}, r.asks, { mode: m && m !== 'none' ? m : 'skip' }) }); if (s.error) throw s.error; };
      const put = async (b, f, k) => { lock(true); H.atBtn(b, 'Saving...', 'busy'); let q; try { q = await H.extras(id, f); if (!q.bad && !on.includes('ask') && A.hasExtra(q.row.setup, 'ask')) await asks(q.row); } catch (e) { q = { bad: why(e, 'Not saved.') }; } if (!here()) return; if (q.bad) return no(b, q.bad);
        M.rec = q.row; const s = q.row.setup; if (k && k !== 'mkt' && A.hasExtra(s, k) && (A.extraNeeds(s, k) || A.extraEmpty(s, k))) return H.portalNav(to(k)); const y = scrollY; drawMore(M, k ? `[data-qxadd="${k}"]` : '#qxAll'); scrollTo(0, y); };
      $('#qxAll').addEventListener('click', e => put(e.currentTarget, L => all ? [] : [...new Set(L.concat(usual))]));
      $$('[data-qxadd]', page).forEach(b => b.addEventListener('click', () => { const k = b.dataset.qxadd, y = !on.includes(k); put(b, L => y ? [...new Set(L.concat(k))] : L.filter(x => x !== k), k); }));
      $$('[data-qxpk]', page).forEach(b => b.addEventListener('click', async () => { const k = b.dataset.qxpk, raw = H.apsRaw(M.rec), p = { plan: k, planSel: { plan: k, book: window.APL.now(), sel: null } }; lock(true); let r; try { r = await H.apsKeep(id, { p, was: { plan: raw.plan, planSel: raw.planSel } }); } catch (e) { r = { error: e }; } if (!here()) return;
        if (r.error || !r.data) return no(b, why(r.error, 'Not saved.')); if (!r.data.ok) return no(b, 'This was changed on your other device just now. Open the page again to see it.'); M.rec = r.data.row; const y = scrollY; drawMore(M, `[data-qxpk="${k}"]`); scrollTo(0, y); }));
      if (at) { const f = $(at, page); if (f) f.focus({ preventScroll: true }); } else H.top();
    }

    /* ── the appointment, laid out short ── */
    const path = T => `properties/${T.ag.property_id}/quick/${T.id}/${T.page === 'sign' ? 'sign' : 'table'}`, short = T => !!(T.c.quick && T.ag.status === 'draft' && !T.people.some(p => p.signed_at)), named = T => T.people.filter(p => String(p.legal_name || '').trim());
    // what the full pages would put on the agreement by themselves, where nothing has been said yet. Never an answer of theirs: not who owns it, the four questions, the guide, what happened, or legal advice
    function start(T) {
      if (T.locked || (T.ag.status || 'draft') !== 'draft') return; const put = (o, d) => Object.keys(d).forEach(k => { if (o[k] === undefined) o[k] = cp(d[k]); });
      put(T.an, { chattels: H.chattels, prior: 'none', vQuotes: true, vSales: false, vNotify: true, vNotice: 'Same day is fine' }); put(T.c, { lim: '425', adminOn: true, admin: '575' }); if (!T.c.aboveType && !T.c.flat && !T.c.pct) T.c.aboveType = 'whole';
    }
    const row = (k, name, val, sub) => `<div class="qk-row" data-qkrow="${k}"><span><span class="small">${name}</span><strong>${val}</strong>${sub ? `<span class="small">${sub}</span>` : ''}</span><button class="btn link" type="button" data-qkchg="${k}" aria-label="Change: ${esc(name)}">Change</button></div>`;
    const QS = [['work', 'Any building work?', 'Renovations, additions or repairs, especially anything needing a building consent', 'What was done, roughly when, and was it consented?'], ['wt', 'Any leaks?', 'Leaks or weathertightness issues', 'Tell us what you know'], ['meth', 'Any meth?', 'Methamphetamine use, manufacture or contamination', 'Tell us what you know'], ['def', 'Any other defects?', 'Defects, council notices or requirements from anyone', 'Tell us what you know']];
    const FULL = { costs: [1, '#t_lim'], prior: [1, '[data-an="prior"]'], how: [0, '[data-c="approach"]'], stays: [0, '[data-tmulti="chattels"]'], haz: [0, '[data-tmulti="hazards"]'], visits: [1, '[data-an="vQuotes"]'], rooms: [0, '#t_pBed'], title: [0, '#t_title'], buyers: [1, '#tAddB'], access: [1, '#t_vNotes'] };
    function tableHTML(T) {
      const c = T.c, an = T.an, fp = H.front(), who = Q.names(named(T)) || 'They', two = named(T).length > 1, miss = !T.offered && F.missing(c), other = an.prior === 'yes' ? Q.and((an.priorAgencies || []).map(x => x.agency).filter(Boolean)) || 'Yes' : 'None', stays = (an.chattels || []).concat(an.chatOther ? [an.chatOther] : []);
      const held = H.feeHeld(T), limOf = parseFloat(String(c.lim || '').replace(/[^0-9.]/g, '')) || 425, lims = c.limOn !== false ? 'tim' : c.limOwn === true ? 'own' : '', radio = (k, v, t) => `<label class="ichip"><input type="radio" name="t_an_${k}" data-an="${k}" value="${v}"${an[k] === v ? ' checked' : ''}><span>${t}</span></label>`, act = (an.capacity || 'Owners') !== 'Owners' || an.gst === 'yes';
      return `${strip(1)}<h1>Agreement</h1><div class="ttabs" hidden></div><div class="wc"><div><div class="card qk-rows">
          ${row('appr', 'Appraisal', c.appr === 'pending' ? 'Not given yet' : c.apprHow ? 'Given another way' : 'Given', c.apprHow ? esc(Q.howName(c.apprHow)) : esc(window.EVID.words(c)))}
          <div class="qk-row" data-qkrow="fee"><span><span class="small">Your fee</span><strong id="qtFee"></strong><span class="small" id="qtEx"></span></span>${held ? '<button class="btn ghost" type="button" id="qtQuote">Proceed to quote</button>' : ''}<button class="btn link" type="button" data-qkchg="fee" aria-expanded="${!!T.qFee}" aria-label="Change: Your fee"${held || miss || T.offered ? ' hidden' : ''}>Change</button></div><div id="qtFeeBox"${!held && (miss || T.offered || T.qFee) ? '' : ' hidden'}>${H.feePart()}</div>
          ${row('costs', 'Costs on signing', '<span id="qtCosts"></span>', '<span id="qtCostsS"></span>')}
          <div class="qk-row" data-qkrow="mkt"><span><span class="small">Marketing</span><strong id="qtMkt"></strong></span><button class="btn link" type="button" data-qkchg="mkt" aria-expanded="${!!T.qMkt}" aria-label="Change: Marketing">Change</button></div>
          <div id="qtMktBox"${T.qMkt ? '' : ' hidden'}><div class="choices two">${H.TF.radio('c', 'mktMode', 'build', 'Agree it now', '', 'build')}${H.TF.radio('c', 'mktMode', 'later', 'Agree it later', 'Nothing is booked or spent until they approve it in writing', 'build')}</div><div data-treveal="c:mktMode:build"><div id="campBox"></div></div></div>
          ${row('prior', 'Another agent', nm(other), '')}
          ${row('how', 'How it came about', c.approach === 'unsolicited' ? 'You approached them, or they only asked for an appraisal' : 'They contacted you about an appraisal and selling', '')}
          ${row('stays', 'What stays with the house', nm(stays.join(', ') || 'Nothing listed'), '')}
          ${row('haz', 'Hazards for visitors', nm(Q.hazards(an)), '')}
          ${row('visits', 'Visits to the home', esc(Q.visits(an)), an.vNotes ? nm(an.vNotes) : '')}</div>
        <div class="card" id="qtLim" role="radiogroup" aria-labelledby="qtLimH"><div class="ct qk-h" id="qtLimH">LIM report</div><div class="choices">${[['tim', `You arrange it, ${cash(limOf)}`], ['own', 'They\'ll supply it']].map(([k, t]) => `<label class="choice"><input type="radio" name="qtLim" value="${k}" data-nodirty${lims === k ? ' checked' : ''}><span class="mark"></span><span><span class="ct">${t}</span></span></label>`).join('')}</div></div>
        </div><div>
        <h2>For ${who === 'They' ? 'them' : nm(who)} to answer</h2><div class="choices">${H.TF.check('an', 'titleOk', `${nm(who)} ${two ? 'own' : 'owns'} it and can sell it`, 'They\'re the registered owners or authorised to sell, and no one else has an interest (such as a mortgagee sale, estate or relationship property claim). Clause 9.1.1')}</div>
        <details class="sg-fold"${shut(act)}><summary>A trust or company, someone acting for them, or GST</summary><div class="choices">${[['Owners', 'They own it personally'], ['Trustee', 'As trustees of a trust'], ['Director', 'As directors of a company'], ['Authorised signatory, agent or attorney', 'On someone else\'s behalf']].map(([v, t]) => H.TF.radio('an', 'capacity', v, t, '', 'Owners')).join('')}</div>
          <div data-treveal="an:capacity:Trustee|Director|Authorised signatory, agent or attorney">${H.TF.text('an', 'entity', 'Name of the trust, company or person they act for')}</div><div class="f">GST registered for this sale?</div><div class="choices two">${H.TF.radio('an', 'gst', 'no', 'No', '', 'no')}${H.TF.radio('an', 'gst', 'yes', 'Yes', '', 'no')}</div><div data-treveal="an:gst:yes">${H.TF.text('an', 'gstNo', 'GST number', { im: 'numeric' })}</div></details>
        <div class="card qk-qs">${QS.map(([k, q, more, dl]) => `<div class="qk-q" role="radiogroup" aria-labelledby="qq_${k}"><span id="qq_${k}"><strong>${q}</strong><span class="small">${more}</span></span><div class="ipick two choices">${radio(k, 'no', 'No')}${radio(k, 'yes', 'Yes')}</div></div><div data-treveal="an:${k}:yes">${H.TF.area('an', k + 'Detail', dl)}</div>`).join('')}</div>
        </div></div>
        ${window.WARMUI.on(T.ag, an) ? `<details class="sg-fold" id="qtWarm"${shut(T.qWarm)}><summary><span><strong>Heating, insulation and windows</strong><span class="small" id="qtWarmS"></span></span></summary><div class="wm-two">${window.WARMUI.html('an', an)}</div></details>` : ''}<div id="tPump"></div>
        <details class="sg-fold" id="qtWait"><summary>Add more</summary><div class="qk-wait">${[['rooms', 'Rooms and sizes'], ['title', 'Title reference'], ['buyers', 'Interested buyers'], ['access', 'Access notes']].map(([k, t]) => `<button class="btn link" type="button" data-qkchg="${k}">${t}</button>`).join('')}${H.plink(`properties/${T.ag.property_id}`, 'Photos', 'btn link')}${H.plink(`properties/${T.ag.property_id}/appraisal/new`, 'Questionnaire', 'btn link')}${H.plink(`properties/${T.ag.property_id}/campaign/calendar`, 'Campaign dates', 'btn link')}</div></details>`;
    }
    function tableBind(T) {
      H.warm(() => { T.an.chattels = (T.an.chattels || []).filter(x => x !== 'Heat pump'); $('[data-qkrow="stays"] strong').textContent = T.an.chattels.concat(T.an.chatOther ? [T.an.chatOther] : []).join(', ') || 'Nothing listed'; });
      const fee = () => { const cfg = Object.assign({}, T.c); $$('#tFeeBoxes [data-c]').forEach(i => { cfg[i.dataset.c] = i.value.trim(); }); const m = T.offered ? F.missing(T.c) : F.missing(cfg), ask = parseFloat(String(cfg.ask || '').replace(/[^0-9.]/g, '')) || 0;
        const h = H.feeHeld(T); $('#qtFee').textContent = h ? 'To talk through' : m ? T.offered ? 'Still being chosen' : 'Not filled in yet' : F.full(T.offered ? T.c : cfg); $('#qtEx').textContent = m || h ? '' : cfg.appr === 'pending' || !ask ? 'The dollar example comes with the appraisal' : `At ${cash(ask)}: ${cash(F.at(T.offered ? T.c : cfg, ask))} plus GST`; };
      fee(); ['input', 'change'].forEach(e => $('#qtFeeBox').addEventListener(e, fee)); H.feeShape(fee); const page = $('#qkPage'), here = () => page.isConnected;
      // his fee shows once he says so, filled in from the appraisal or his usual one. Its boxes open only when there is something to fill in
      const qt = $('#qtQuote'); if (qt) qt.addEventListener('click', async () => { qt.disabled = true; $('#qtFee').textContent = 'Filling it in...'; await H.feeQuote(); if (!here() || !$('#qtQuote')) return; qt.remove(); fee(); T.qFee = !!F.missing(T.c); $('#qtFeeBox').hidden = !T.qFee; const c = $('[data-qkchg="fee"]', page); c.hidden = false; c.setAttribute('aria-expanded', String(T.qFee)); (T.qFee ? $('#tFeeBoxes input') || c : c).focus({ preventScroll: true }); });
      const costs = () => { const c = T.c, l = H.limAmt(c), a = H.adminAmt(c); $('#qtCosts').textContent = l || a ? [l ? `LIM ${cash(l)}` : '', a ? `administration fee ${cash(a)}` : ''].filter(Boolean).join(', ') : 'None'; $('#qtCostsS').textContent = [l || a ? 'Including GST' : '', c.limOn === false && c.limOwn === true ? 'They supply the LIM' : ''].filter(Boolean).join('. '); }; costs();
      // the packages open here, under their own row, and he is asked who supplies the LIM once, on the page: the two places say the same
      const mkt = () => { const r = $('[data-c="mktMode"]:checked', page); $('#qtMkt').textContent = (r ? r.value : T.c.mktMode) === 'later' ? 'Agree later' : H.campSay() || 'Nothing chosen yet'; }; let drawn = false; mkt();
      const limSay = () => { const o = T.c.limOn === false; $$('[name=qtLim]', page).forEach(x => { x.checked = x.value === (o ? 'own' : 'tim'); }); costs(); mkt(); }, camp = () => { if ($('#qtMktBox').hidden || ($('[data-c="mktMode"]:checked', page) || {}).value === 'later') return; if (!drawn) { drawn = true; H.campBox($('#campBox'), { lim: limSay }); } };
      const mine = () => { if (!(T.c.quick || {}).mk) T.c.quick = Object.assign({}, T.c.quick, { mk: true }); setTimeout(() => { if (here()) mkt(); }, 0); }; ['change', 'click', 'input'].forEach(e => $('#qtMktBox').addEventListener(e, x => { if (e === 'click' ? x.target.closest('#campBox button') : true) mine(); if (e === 'change' && x.target.dataset.c === 'mktMode') camp(); })); camp();
      $$('[name=qtLim]', page).forEach(x => x.addEventListener('change', () => { H.limTo(x.value === 'own'); drawn = false; $('#campBox').innerHTML = ''; camp(); costs(); mkt(); }));
      const w = $('#qtWarm'), warm = () => { const s = $('#qtWarmS'); if (s) { const m = window.WARMUI.gap(T.ag, Object.assign({}, T.an, Object.fromEntries($$('[data-wm] > input[data-an]', w).map(i => [i.dataset.an, i.value])))); s.textContent = m ? 'To answer' : 'Answered'; } }; if (w) { warm(); ['change', 'input'].forEach(e => w.addEventListener(e, () => setTimeout(() => { if (here()) warm(); }, 0))); w.addEventListener('toggle', () => { T.qWarm = w.open; }); }
      $$('[data-qkchg]').forEach(b => b.addEventListener('click', async () => { const k = b.dataset.qkchg, open = (f, q) => { T[f] = !T[f]; $(q).hidden = !T[f]; b.setAttribute('aria-expanded', String(T[f])); }; if (k === 'fee') return open('qFee', '#qtFeeBox'); if (k === 'mkt') { open('qMkt', '#qtMktBox'); return camp(); } if (k === 'appr') return go(`properties/${T.ag.property_id}/quick/${T.id}/appraisal`);
        const [n, at] = FULL[k]; H.collect(); if (!(await H.save())) return; T.quick = false; H.show(n); const el = $(at); if (el) { const x = el.closest('.choices, .chip-row, .choice') || el; x.scrollIntoView({ block: 'center' }); } }));
    }
    // the same type and the same tick as on every signing page, with the licence chosen to begin with: it says nothing until he ticks it
    const LIC = 'nz_driver_licence', ID = { [LIC]: 'driver licence', passport: 'passport', nz_firearms_licence: 'firearms licence', kiwi_access_card: 'Kiwi Access Card', other_photo_id: 'other photo ID' }, idName = k => ID[k] || 'choose which';
    const idSay = w => { $('[data-idsay]', w).textContent = `Photo ID checked: ${idName($('[data-idtype]', w).value)}`; };
    const idHTML = (key, name) => `<div class="id-check" data-idc="${esc(key)}"><label class="choice cb"><input type="checkbox" data-idok="${esc(key)}"><span class="mark"></span><span><span class="ct" data-idsay="${esc(name)}">Photo ID checked: ${idName(LIC)}</span><span class="cd">Tim: I checked ${esc(name)}'s ID and watched them sign</span></span></label>
      <label class="f" for="idt_${esc(key)}">Photo ID <span class="opt">(the type only; no number is kept)</span></label><select id="idt_${esc(key)}" data-idtype="${esc(key)}"><option value="">Choose</option>${H.ID_PHOTO.map(([k, l]) => `<option value="${k}"${k === LIC ? ' selected' : ''}>${l}</option>`).join('')}</select>
      <div class="toolbar"><button class="btn link" type="button" data-noid="${esc(key)}" data-noname="${esc(name)}">Sign without an ID check</button></div></div>`;
    const allTick = (id, k, t, n, of) => `<label class="choice cb"><input type="checkbox" id="${id}" data-qkall="${k}"${of && n >= of ? ' checked' : ''}><span class="mark"></span><span><span class="ct">${t}</span><span class="cd" data-qkn="${k}"${k === 'guide' ? ' id="tGuideCount"' : ''}>${n} of ${of}</span></span></label>`;
    const signHTML = o => `${strip(2)}<h1>Sign</h1><div class="ttabs" hidden></div>${o.paused}<div class="wc"><div>${o.front}<div class="toolbar">${o.pdf}</div>
      </div><div>
      <div class="card qk-tick">${allTick('qsGuide', 'guide', `We've been through the ${o.guides} parts`, o.guided, o.guides)}<details class="sg-fold" id="qsParts"><summary>See each part</summary>${o.guideRows}</details></div>
      <div class="card qk-tick">${allTick('qsAcks', 'acks', `All ${o.acks} things happened, guides given`, o.acked, o.acks)}<div id="qsList">${o.ackRows}</div></div>
      <h2>Legal advice</h2>${o.lawPick}
      </div></div>${o.cancels}<h2>Signatures</h2>${o.signers}
      ${o.toSign ? '<div class="toolbar"><button class="btn ghost" type="button" id="tSendPhones">Send to their phone instead</button></div>' : ''}`;
    // one tick for the whole list, kept in step with each one. Every one of them is the same box, with the same answer kept, as on the full page
    function signBind() {
      $$('[data-qkall]').forEach(a => { const k = a.dataset.qkall, L = () => $$(`[data-tmulti="${k}"]`), sync = () => { const l = L(), n = l.filter(x => x.checked).length; a.checked = !!l.length && n === l.length; const c = $(`[data-qkn="${k}"]`); if (c) c.textContent = `${n} of ${l.length}`; };
        a.addEventListener('change', () => { const to = a.checked; L().forEach(x => { if (x.checked !== to) { x.checked = to; x.dispatchEvent(new Event('change', { bubbles: true })); } }); sync(); }); L().forEach(x => x.addEventListener('change', sync)); sync(); });
      $$('[data-idtype]').forEach(s => s.addEventListener('change', () => { const w = s.closest('.id-check'); idSay(w); $('[data-idok]', w).checked = false; }));   // another ID is another tick
      // "Sign without an ID check" is only taken with no type chosen (idCheckRead): his second tap lets go of the one filled in for him, before anything reads it
      $$('[data-noid]').forEach(b => b.addEventListener('click', () => { const w = b.closest('.id-check'), s = $('[data-idtype]', w); if (b.dataset.confirmed === '1') s.value = LIC; else if (b.dataset.armed === '1') { s.value = ''; $('[data-idok]', w).checked = false; } idSay(w); }));
      // and a tick, or a type chosen, after that is an ID check again: his "without" doesn't stand beside it
      $$('.id-check').forEach(w => ['[data-idok]', '[data-idtype]'].forEach(q => $(q, w).addEventListener('change', () => { const b = $('[data-noid]', w); if (b.dataset.armed !== '1') return; const was = b.dataset.confirmed === '1'; delete b.dataset.confirmed; delete b.dataset.armed; b.textContent = 'Sign without an ID check'; H.atBtn(b, was ? 'The ID check is needed again.' : '', 'ok'); })));
    }
    async function show(T) {
      const st = T.ag.status; if (['ended', 'cancelled'].includes(st)) { T.quick = false; return H.agentDetail(T.id); }
      if (T.page === 'table' && T.people.some(p => p.signed_at)) return H.viewTable(T.id, null, 'sign');   // someone has signed: what they agreed to can't change, so the only page left is this one
      const last = ['signed', 'countersigned'].includes(st); if (T.locked && !last) { T.quick = false; return H.agentDetail(T.id); }
      H.inPerson(!last); H.at(path(T)); H.header(T.ag.address || 'Agreement', '', 0);
      if (last) return finish(T);
      H.main().innerHTML = `<div class="view-pad qk" id="qkPage">${T.page === 'table' ? tableHTML(T) : H.page3()}<div class="err"></div><div id="tKeepSlot"></div></div>`;
      if (T.page === 'table') tableBind(T); else { H.bind3(); signBind(); } H.reveals(); if (!T.people.some(p => p.signed_at)) H.tKeep();
      const saved = async f => { H.collect(); if (await H.save()) f(); };
      if (T.page === 'table') { H.actions(true, 'Save and close', 'Next'); H.steer(() => { H.collect(); const g = H.feeGap(); if (g) return H.err(g); saved(() => { H.saved(); H.agentDetail(T.id); }); }, async () => { H.collect(); const e = H.validate(0) || H.validate(1) || H.filled(T); if (e) { const w = $('#qtWarm'); if (w && /heating|insulation|glazing|windows/i.test(e)) w.open = true; return H.err(Q.missing(e)); } saved(() => H.show('sign')); }); }
      else if (T.people.some(p => p.signed_at)) { H.actions(true, '', 'Close'); H.steer(null, () => H.agentDetail(T.id)); }
      else { H.actions(true, 'Back', 'Save and close'); H.steer(() => saved(() => H.show('table')), () => saved(() => { H.saved(); H.agentDetail(T.id); })); }
      H.top();
    }
    // what a quick start left out, and where each goes now it is signed: onto the home's own file and its campaign, never into what they signed. Anything that couldn't be read isn't listed
    async function toAdd(ag) {
      const pid = ag.property_id, [prop, docs, tl] = await Promise.all([soft(sb.from('properties').select('id,title_ref,description').eq('id', pid)), soft(sb.from('property_documents').select('id,kind,archived_at').eq('property_id', pid)), soft(sb.from('property_timelines').select('id,campaign_package').eq('property_id', pid).is('closed_at', null))]);
      const p = (prop || [])[0], t = (tl || [])[0], st = t ? await soft(sb.from('timeline_stages').select('stage,starts_on').eq('timeline_id', t.id)) : tl ? [] : null, home = `properties/${pid}`;
      return [(ag.config || {}).mktMode === 'later' && tl && !(t || {}).campaign_package && ['Marketing', home + '/campaign'], docs && !docs.some(d => d.kind === 'Photo' && !d.archived_at) && ['Photos', home], p && !String((p.description || {}).pBed || '').trim() && ['Rooms and sizes', home], p && !String(p.title_ref || '').trim() && ['Title reference', home], st && !st.some(s => +s.stage === 5 && s.starts_on) && ['Campaign dates', home + '/campaign/calendar']].filter(Boolean);
    }
    // the owners have all signed: his own signature, on the same page, then what is next
    async function finish(T) {
      H.actions(false); const seq = H.seq(); H.main().innerHTML = '<div class="loading">Loading...</div>';
      const [ag, people, sigs] = await Promise.all([one('agreements', T.id), H.must(sb.from('agreement_people').select('*').eq('agreement_id', T.id).order('position')), H.must(sb.from('signatures').select('*').eq('agreement_id', T.id).order('signed_at'))]), left = ag && ag.status === 'countersigned' ? await toAdd(ag) : []; if (seq !== H.seq()) return;
      const who = people.filter(p => p.signed_at), done = ag.status === 'countersigned', pend = (ag.config || {}).appr === 'pending', q = (ag.config || {}).quick || {};
      H.main().innerHTML = `<div class="view-pad qk" id="qkPage">${strip(done ? 3 : 2)}<h1>${done ? 'Signed' : 'Sign'}</h1><div class="card">${who.map(p => `<p class="qk-ok">${nm(p.legal_name)} signed ${esc(H.fmtDT(p.signed_at))}</p>`).join('')}${done ? `<p class="qk-ok">You signed ${esc(H.fmtDT(ag.countersigned_at))}</p>` : ''}</div>
        ${done ? `<div class="toolbar">${H.plink(`properties/${ag.property_id}/agreement/${ag.id}`, 'Open the agreement', 'btn primary')}${q.appraisal ? H.plink(pend ? `properties/${ag.property_id}/quick/${ag.id}/appraisal` : `appraisals/${q.appraisal}`, pend ? 'Give them the appraisal' : 'Update the appraisal', 'btn ghost') : ''}</div>${left.length ? `<h2>Still to add</h2><div class="card qk-rows" id="qkLeft">${left.map(([t, to]) => `<div class="qk-row"><span><strong>${esc(t)}</strong></span>${H.plink(to, 'Add', 'btn link').replace('<a ', `<a aria-label="Add: ${esc(t)}" `)}</div>`).join('')}</div>` : ''}` : '<div id="qkMine"></div>'}</div>`;
      if (!done) H.counterDraw($('#qkMine'), { ag, sigs, mailed: people.filter(p => p.legal_name && p.email), where: 'the agreement', done: () => { if (seq === H.seq()) { T.ag.status = 'countersigned'; finish(T); } } }); H.top();
    }

    /* ── Documents: every agency agreement ── */
    async function agreements() {
      const seq = H.seq(); H.header('Documents', '', 0); H.actions(false); H.main().innerHTML = '<div class="loading">Loading...</div>';
      const [ags, ppl, gone] = await Promise.all([H.must(sb.from('agreements').select('id,property_id,address,status,config,answers,created_at').order('created_at', { ascending: false })), H.must(sb.from('agreement_people').select('agreement_id,legal_name,position,signed_at').order('position')), H.propsGone().catch(() => new Set())]); if (seq !== H.seq()) return;
      const li = g => { const P = (ppl || []).filter(p => p.agreement_id === g.id), q = (g.config || {}).quick && g.status === 'draft' && !P.some(p => p.signed_at), to = q ? `properties/${g.property_id}/quick/${g.id}/${Q.where(g, P)}` : g.property_id ? `properties/${g.property_id}/agreement/${g.id}` : '';
        return `<li>${H.plink(to, `<span><strong translate="no">${esc(g.address || 'No address yet')}</strong><span class="small" translate="no">${esc(Q.and(P.map(p => p.legal_name).filter(Boolean)) || 'No owners yet')}</span></span><span class="qk-st${g.status === 'signed' ? ' hot' : ''}">${esc(Q.status(g))}</span>`, 'qk-ag')}</li>`; };
      const L = (ags || []).filter(g => !gone.has(g.property_id)), now = L.filter(g => !Q.ended(g)), old = L.filter(Q.ended);
      H.main().innerHTML = `<div class="view-pad qk" id="agPageList"><div class="p-head"><h1>Documents</h1>${H.plink('appraisals/new', '+ New', 'btn primary')}</div>${H.repTabs('agreements')}
        ${now.length ? `<ul class="qk-ags" id="qkAgs">${now.map(li).join('')}</ul>` : '<p class="small" id="qkAgs">No agency agreements yet. Tap + New to appraise or list a home.</p>'}${old.length ? `<details class="sg-fold" id="qkOld"><summary>Ended (${old.length})</summary><ul class="qk-ags">${old.map(li).join('')}</ul></details>` : ''}</div>`; H.top();
    }
    return { fresh: id => freshL().includes(id), opened: id => { const l = freshL(); if (l.includes(id)) freshPut(l.filter(x => x !== id)); }, list, appraisal, basic, more, agree, onward, agreements, start, path, short, show, signHTML, idHTML };
  };
})();
