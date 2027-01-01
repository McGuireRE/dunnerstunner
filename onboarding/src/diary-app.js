  /* ───────── 109: the Diary (onboarding/DIARY-PLAN.md; Tim, 25 December 2026: "Yes to 1 2 3 4 6. No to 5.") ─────────
     What was said or done, in Tim's own words, with when it happened and when it was recorded. He can change it until he seals it (116). A diary entry IS a touch. The shared
     rules (days and times, headings, who and where from his words) are in diary-core.js (window.DY).
     His words are never lost: what he types is kept on this phone as he types it (a draft, one for each place he started from); "Save"
     puts the entry in the phone's one queue (IndexedDB 'mre-capture', beside the quick captures) before the box is cleared, then it
     is sent, oldest first. Its key is made once, with the draft, and goes with every try, so a retry or a second tap is never a second
     entry. A refused one stays with its reason until he opens it, sends it again or says not to keep it. A photo waits in the one uploader
     ('mre-repo'), held ('diary:<key>') until its entry is saved, then files itself with the place, or the person, ticked.
     by is 'diary:<email>': an entry belongs to the sign-in that wrote it, and is only ever sent by it.
     Only Tim sees any of this, and nothing here sends anything to anyone. Nothing the AI writes counts until he approves it. */
  const dyMe = () => 'diary:' + capMe();
  const dyLS = { get(k) { try { return JSON.parse(localStorage.getItem(k) || 'null'); } catch (_) { return null; } }, put(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch (_) { return false; } }, del(k) { try { localStorage.removeItem(k); } catch (_) { } } };
  const dyOff = () => OFF.on || navigator.onLine === false;
  const dyLbl = t => String((t && t.label) || '').trim() || { person: 'This person', property: 'This place', lead: 'This lead', offer: 'This offer' }[t && t.kind] || 'Someone';
  const dyAsk = async (name, args) => { if (OFF.on) return offAns(); let r; try { r = await bgRpc(name, args); } catch (e) { r = { data: null, error: e }; } if (r.error) lkRefused(r.error); return r; };   // 100: refused only because his code is due: it is asked for
  const dySaid = e => { const m = String((e && e.message) || e || ''); return netErr(e) ? 'No signal just now. Try again when you have it.' : m || 'Something went wrong. Try again.'; };
  const dyWordsHTML = t => { const x = DY.excerpt(t, 320); return x.more ? `<span class="dy-w" translate="no">${esc(x.text)}...</span>` : x.text ? `<span class="dy-w" translate="no">${esc(x.text)}</span>` : ''; };
  const dyHeadHTML = (e, tags) => { const h = DY.head(Object.assign({}, e, { tags })); return `<strong>${esc(h.how)}</strong>${h.rest ? `<span translate="no">${esc(h.rest)}</span>` : ''}`; };
  const dyMetHTML = e => { const c = DY.chips(e); return c.length ? `<span class="dy-met">${c.map(x => `<span class="pill" translate="no">${esc(x)}</span>`).join('')}</span>` : ''; };   // the chips tapped at a meeting
  const dyPlaces = tags => { const p = (tags || []).filter(t => t.kind === 'property'), l = (tags || []).filter(t => t.kind === 'lead'); return (p.length ? p : l).map(dyLbl); };
  const dyWhere = (e, tags) => { const pl = dyPlaces(tags), w = String((e.met || {}).place || '').trim(); return pl.length ? pl : w ? [w] : []; };   // someone met with only a suburb: the suburb

  // ── the queue: an entry kept on this phone and sent
  async function dyAll() { return (await capRead()).filter(c => c.type === 'diary' && c.by === dyMe()).sort((a, b) => a.at < b.at ? -1 : 1); }
  const DY_WAIT = new Map();   // someone on the page waiting to hear how a send went: key -> [tell]
  function dyTell(key, r) { const L = DY_WAIT.get(key); if (!L) return; DY_WAIT.delete(key); L.forEach(f => f(r)); }
  function dyHear(key, ms) { return new Promise(res => { const L = DY_WAIT.get(key) || []; L.push(res); DY_WAIT.set(key, L); setTimeout(() => res({ net: true }), ms); }); }
  async function dySendNow(c) { if (dyOff()) return { net: true }; const w = dyHear(c.key, 12000); capSendAll(); return w; }
  async function dyQueue(p, tags, shots) {
    const c = { key: p.client_key, by: dyMe(), type: 'diary', at: new Date().toISOString(), p: JSON.parse(JSON.stringify(p)), tags: (tags || []).map(t => ({ kind: t.kind, id: t.id, label: t.label || '', sub: t.sub || '' })), shots: shots || [], state: 'waiting', reason: '' };
    try { if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => { }); } catch (_) { }
    await capPut(c); dyPaint(); return c;
  }
  // one send; 'net' stops the round. Only ever as the sign-in that wrote it: asked of the sign-in itself, just before it goes
  async function dySend(c) {
    const g = await within(sb.auth.getSession(), 8000, null), who = String((((g && g.data && g.data.session) || {}).user || {}).email || '').toLowerCase();
    if (!who || c.by !== 'diary:' + who || c.by !== dyMe()) return 'net';
    c.state = 'sending'; c.reason = ''; dyPaint();
    const r = await dyAsk('agent_diary_add', { p: Object.assign({}, c.p, { sent_at: new Date().toISOString() }) }), d = r.data || {};   // sent_at: so a phone whose clock is out can be told, and put right
    if (r.error) {
      const m = String(r.error.message || r.error || '');
      if (netErr(r.error) || authErr(r.error)) { c.state = 'waiting'; c.reason = netErr(r.error) ? '' : 'Sign in again to send it. It sends by itself once you have.'; await capPut(c); dyPaint(); return 'net'; }
      // the records were busy, or the server stumbled: nothing is wrong with the entry, so it waits and goes again by itself
      if (/busy, try again|bad gateway|service unavailable|gateway|\b50[0234]\b|too many (requests|connections)|statement timeout|deadlock/i.test(m)) { c.state = 'waiting'; c.reason = 'Your records were busy. It tries again by itself.'; await capPut(c); dyPaint(); dyTell(c.key, { net: true }); return 'fail'; }
      c.state = 'refused'; c.reason = m || 'Something went wrong'; await capPut(c); dyPaint(); dyTell(c.key, { refused: c.reason }); return 'fail';
    }
    if (!okId(d.id)) { c.state = 'refused'; c.reason = 'The answer from your records wasn\'t right.'; await capPut(c); dyPaint(); dyTell(c.key, { refused: c.reason }); return 'fail'; }
    // the same key already kept with other words (written again in a second tab): what is saved stays, and these words are not dropped (116: changed on its own page since is no clash)
    if (d.existing && (d.differs || !d.edited_at && String(d.words || '') !== String(c.p.words || ''))) { c.state = 'refused'; c.savedId = d.id; c.reason = 'This entry is already saved, and not quite as it is here. Open it to add this as a correction.'; await capPut(c); dyPaint(); dyTell(c.key, { refused: c.reason }); return 'fail'; }
    await dyShotsGo(c);        // the photos first: the entry leaves the phone only once they can send by themselves
    await capDel(c.key); dyPaint(); dyTell(c.key, { id: d.id, entry: d }); dySavedOne(c, d);
    return 'ok';
  }
  // a photo waiting on this phone: this tab read the queue once, so one added in another tab is looked for in the phone's own store
  async function dyShot(key) {
    await rqLoad(); if (RQ.items.has(key)) return RQ.items.get(key); let r = null; try { r = await rqStore('readonly', x => x.get(key)); } catch (_) { }
    if (r && !RQ.items.has(key)) { if (r.state === 'uploading') r.state = 'waiting'; RQ.items.set(key, r); } return RQ.items.get(key) || null;
  }
  // the photo, only if it is still held for this note: another tab may have sent it on since this one last looked
  async function dyShotHeld(key, hold) {
    const it = await dyShot(key); if (!it || it.hold !== hold) return null; if (it.memOnly) return it;
    let r = it; try { r = await rqStore('readonly', x => x.get(key)); } catch (_) { } if (!r || r.hold !== hold) { RQ.items.delete(key); return null; } return it;
  }
  async function dyShotsGo(c) {
    if (!(c.shots || []).length) return;
    for (const s of c.shots) { const it = okId(s.id) && await dyShotHeld(s.key, 'diary:' + c.key); if (!it) continue;
      if (s.to === 'property') await rqRehome(it, s.id); else await rqRehomePerson(it, s.id); }
    rqPaint(); rqPump();
  }
  async function dyShotDrop(key, hold) { if (await dyShotHeld(key, hold)) { RQ.items.delete(key); try { await rqDel(key); } catch (_) { } } }
  // an entry sent while a page that lists entries is open: the list is read again (never one with something being typed on it)
  function dySavedOne(c) { clearTimeout(dySavedOne.t); dySavedOne.t = setTimeout(() => { if (OFF.on) return; if ((CUR === '' || CUR === 'diary') && $('#dyList')) return dyListLoad(true); if (DYB.key && $('[data-dyblock]')) dyBlockLoad(); if (c && c.p.corrects && CUR === 'diary/' + c.p.corrects && $('#dyEntry') && !(document.activeElement || {}).matches?.('#dyEntry textarea')) viewDiaryEntry(c.p.corrects, true); }, 350); }

  // ── the ones still on this phone, wherever they belong: data-dykept = '' (all), 'person:<id>' and so on, 'corrects:<id>', or 'line'
  const dyWhenOf = p => p.on ? DY.dayText(p.on) : p.at ? DY.when(p.at) : '';
  function dyKeptHTML(c) {
    const bad = c.state === 'refused', e = { channel: c.p.channel, corrects: c.p.corrects, direction: c.p.direction }, x = DY.excerpt(c.p.words, 320), n = (c.shots || []).length;
    const where = [dyWhenOf(c.p)].concat(dyPlaces(c.tags)).filter(Boolean).join(', '), k = esc(c.key);
    return `<li class="dy-kept${bad ? ' bad' : ''}" data-dykey="${k}"><div>${dyHeadHTML(e, c.tags)}</div>
      ${x.more ? `<details class="dy-all"><summary>${dyWordsHTML(c.p.words)}<span class="small">Show all of it</span></summary><span class="dy-w" translate="no">${esc(c.p.words)}</span></details>` : dyWordsHTML(c.p.words)}
      ${where || n ? `<span class="small" translate="no">${esc(where)}${n ? `${where ? ' · ' : ''}${n} photo${n === 1 ? '' : 's'}` : ''}</span>` : ''}
      <span class="pill ${bad ? 'warnp' : ''}">${bad ? 'On this phone, didn\'t save' : c.state === 'sending' ? 'Sending' : 'On this phone, not sent yet'}</span>
      ${c.reason ? `<span class="small${bad ? ' rq-err' : ''}">${esc(c.reason)}</span>` : ''}
      ${bad ? `<div class="toolbar"><button class="btn primary" type="button" id="dyOpen_${k}" data-dy-open="${k}">Open it</button>${c.savedId ? '' : `<button class="btn ghost" type="button" id="dyTry_${k}" data-dy-try="${k}">Try again</button>`}<button class="btn link" type="button" id="dyDrop_${k}" data-dy-drop="${k}">Don't keep</button></div>` : ''}</li>`;
  }
  function dyPaint() {
    const boxes = $$('[data-dykept]'); if (!boxes.length || !IS_AGENT) return;
    (async () => {
      const all = await dyAll();
      boxes.forEach(box => {
        const f = box.dataset.dykept, i = f.indexOf(':'), kind = f.slice(0, i), id = f.slice(i + 1);
        const L = i < 0 ? all : all.filter(c => kind === 'corrects' ? c.p.corrects === id : (c.tags || []).some(t => t.kind === kind && t.id === id));
        const wait = L.filter(c => c.state === 'waiting').length;
        const line = `${L.length} ${L.length === 1 ? 'entry is' : 'entries are'} on this phone, not sent yet.${wait ? ` ${wait === 1 ? 'It sends' : 'They send'} by ${wait === 1 ? 'itself' : 'themselves'} when you have signal.` : ''}`;
        const html = !L.length ? '' : f === 'line' ? `<p class="small dy-line" role="status">${esc(line)} ${plink('diary', 'Open the Diary')}</p>`
          : `<section class="card tight dy-keptbox" aria-label="Entries on this phone"><p class="small" role="status" style="margin:0">${esc(line)}${wait && !dyOff() && !CAP.running ? ' <button class="btn link" type="button" data-dy-sendnow>Send now</button>' : ''}${CAP.noStore ? ' This browser can\'t keep them if the page closes, so keep it open until they are sent.' : ''}</p><ul class="dy-rows">${L.map(dyKeptHTML).join('')}</ul></section>`;
        if (box._h !== html) { box._h = html; box.innerHTML = html; }
      });
    })();
  }
  document.addEventListener('click', async e => {
    const t = e.target.closest && e.target.closest('[data-dy-sendnow],[data-dy-open],[data-dy-try],[data-dy-drop]'); if (!t || !IS_AGENT) return;
    if (t.dataset.dySendnow !== undefined) return capSendAll();
    const key = t.dataset.dyOpen || t.dataset.dyTry || t.dataset.dyDrop, c = CAP.mem.get(key); if (!c || c.by !== dyMe() || c.state !== 'refused') return;
    if (t.dataset.dyOpen) { DY_OPEN = 'kept-' + c.key; if (!dyDraftGet(DY_OPEN)) { const n = dyFromKept(c); dyDraftPut(n); DY_OPEN = n.origin; } if (CUR === 'diary/new') return viewDiaryNew(); return portalNav('diary/new'); }
    if (t.dataset.dyDrop) {
      if (!window.confirm('Don\'t keep this entry? Its words are taken off this phone and are not saved anywhere.')) return;
      await capDel(key); const dr = dyDraftGet('kept-' + key); if (dr) dyLS.del(dyDraftK(dr.origin)), DY_MEM.delete(dyDraftK(dr.origin));
      for (const s of c.shots || []) await dyShotDrop(s.key, 'diary:' + key); return dyPaint(); }
    if (dyOff()) return atBtn(t, 'This needs signal. It stays here until you have it.', 'err');
    c.state = 'waiting'; c.reason = ''; await capPut(c); dyPaint(); capSendAll();
  });

  // the signal is back while the Diary is open and its list never came: read it now
  window.addEventListener('online', () => setTimeout(() => { if ((CUR === '' || CUR === 'diary') && $('#dyListOff')) dyListLoad(); }, 1500));

  // ── drafts: what he is typing, kept on this phone as he types. One for each place he starts from (origin: '', 'person:<id>', ...)
  let DY_OPEN = null, DY_SEED = null, DY_LIVE = null;   // DY_LIVE: the note on the page now, { d, draw }
  const DY_PREP = new Map();   // photos still being got ready: the note's key -> { n, done }
  // a photo ready now goes on its note as it stands: he may have moved on, or closed it and come back, while the phone was shrinking it
  function dyShotOn(d, key) { const t = DY_LIVE && DY_LIVE.d.key === d.key ? DY_LIVE.d : dyDrafts().find(x => x.key === d.key) || d; t.photos.push({ key }); dyTouched(t); dyDraftPut(t); if (DY_LIVE && DY_LIVE.d === t) DY_LIVE.draw(); }
  const DY_MEM = new Map();   // where the browser won't keep it, at least while this page is open
  const dyDraftK = o => 'mreDiaryDraft:' + capMe() + ':' + (o || 'blank');
  const dyEmpty = d => !DY.clean(d.words) && !d.photos.length && !(d.step && String(d.step.title || '').trim());
  function dyDraftGet(o) { const k = dyDraftK(o), d = DY_MEM.get(k) || dyLS.get(k); return d && d.key && Array.isArray(d.photos) && Array.isArray(d.tags) ? d : null; }
  // another note may be in this place already, begun in another tab: that one is never written over or taken away, this one is kept beside it
  const dyTheirs = d => { const x = dyDraftGet(d.origin); return !!x && x.key !== d.key; };
  // an unfinished note moved out of its place, still under "Not finished" with the time he last typed in it
  function dyAside(d) { dyMerge(d); if (!dyTheirs(d)) dyDraftGone(d.origin); d.origin = 'aside-' + d.key; dyMerge(d); dyDraftWrite(d); }
  // the same note was written to in another tab since this one last did: what it holds there and not here is kept as a note of its own (the
  // same one again while he goes back and forth), and its photos stay with this one
  const dyMoved = (d, x) => !!x && x.key === d.key && x.saved !== d.saved, dyStepT = d => String((d.step || {}).title || '').trim(), DY_COPY = new Map();
  const dyHolds = (d, x) => String(d.words || '').includes(DY.clean(x.words)) && (!dyStepT(x) || dyStepT(x) === dyStepT(d));   // d has all that x has
  function dyKeepTheirs(d, x) {
    if (dyHolds(d, x)) return; const was = DY_COPY.get(d.key), c = was && dyDraftGet(was.origin), again = c && c.key === was.key && c.saved === was.saved && dyHolds(x, c), n = again ? was.key : crypto.randomUUID();
    const y = Object.assign({}, x, { key: n, origin: 'aside-' + n, photos: [], replaces: undefined }); dyDraftWrite(y); DY_COPY.set(d.key, y);
  }
  function dyMerge(d) { const x = dyDraftGet(d.origin); if (!dyMoved(d, x)) return; dyKeepTheirs(d, x); x.photos.forEach(p => { if (!d.photos.some(q => q.key === p.key)) d.photos.push(p); }); }
  function dyDraftPut(d) {
    let x = dyDraftGet(d.origin);
    if (!x || x.key !== d.key) {   // not where this tab left it: another tab moved it (follow it), or has a note of its own there (sit beside it)
      const y = dyDrafts().find(z => z.key === d.key); if (y) d.origin = y.origin; else if (x && !dyEmpty(d)) d.origin = 'aside-' + d.key; x = dyDraftGet(d.origin); }
    if (dyEmpty(d)) return dyMoved(d, x) ? undefined : dyDraftDrop(d);
    dyMerge(d); d.saved = new Date().toISOString(); dyDraftWrite(d);
  }
  function dyDraftWrite(d) {
    const k = dyDraftK(d.origin); d.noStore = !dyLS.put(k, d); if (d.noStore) DY_MEM.set(k, JSON.parse(JSON.stringify(d))); else DY_MEM.delete(k);
  }
  function dyDraftGone(o) { const k = dyDraftK(o); dyLS.del(k); DY_MEM.delete(k); }
  function dyDraftDrop(d) { if (dyTheirs(d)) return; dyMerge(d); dyDraftGone(d.origin); }
  function dyDrafts() {
    const pre = dyDraftK('').replace(/blank$/, ''), ks = new Set([...DY_MEM.keys()].filter(k => k.startsWith(pre)));
    try { for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k && k.startsWith(pre)) ks.add(k); } } catch (_) { }
    return [...ks].map(k => DY_MEM.get(k) || dyLS.get(k)).filter(d => d && d.key && Array.isArray(d.photos) && !dyEmpty(d)).sort((a, b) => (a.saved || '') < (b.saved || '') ? 1 : -1);
  }
  const dyDraftPath = d => { const m = /^(person|property|lead|corrects):([A-Za-z0-9_-]{1,64})$/.exec(d.origin || ''); return m ? `diary/new?${m[1]}=${m[2]}` : 'diary/new'; };
  // an entry his records refused, opened to be put right: the same key, so it is still the one entry
  function dyFromKept(c) {
    const p = c.p, day = p.on || (p.at ? DY.day(p.at) : ''), other = !!c.savedId;
    return { key: other ? crypto.randomUUID() : c.key, origin: 'kept-' + c.key, replaces: c.key, left: other ? (c.shots || []).length : 0, source: p.source || 'diary', words: p.words || '', how: p.channel, corrects: other ? c.savedId : p.corrects || null,
      when: { mode: day === DY.day(Date.now()) ? 'today' : 'day', day, time: p.on || !p.at ? '' : DY.clock(p.at) }, step: p.step ? { title: p.step.title, due: p.step.due_on } : null, photos: other ? [] : (c.shots || []).map(s => ({ key: s.key })), tags: (c.tags || []).map(t => Object.assign({ on: true }, t)), began: p.at || null };
  }

  // ── when it happened, from what he chose: { on: day } with no time, or { at: moment }, or { err }
  function dyWhen(d) {
    const w = d.when, now = Date.now(), today = DY.day(now);
    if (w.mode === 'now') { const at = d.began || new Date(now).toISOString(); return { at, text: DY.when(at) }; }
    if (!DY.okDay(w.day) || w.day < '1990-01-01') return { err: 'Choose the day.' };
    if (w.day > today) return { err: 'That day is still to come.' };
    if (!w.time) return { on: w.day, text: DY.dayText(w.day) + ', no time noted' };
    const at = DY.at(w.day, w.time); if (!at) return { err: 'Check the time.' };
    if (DY.clock(at) !== w.time) return { err: 'The clocks went forward that morning, so that time was skipped. Check the time.' };
    if (Date.parse(at) > now + 60000) return { err: 'That time is still to come. Check the day and the time.' };
    return { at, text: DY.when(at) };
  }
  // ── Add a note: his words first, then how and when; then who and where, and "Save"
  async function viewDiaryNew(kind, id) {
    const origin = DY_OPEN || (kind && okId(id) ? kind + ':' + id : ''), here = CUR; DY_OPEN = null;
    const seed = DY_SEED && DY_SEED.origin === origin ? DY_SEED : null; DY_SEED = null;
    header('Diary', '', 0); actions(false);
    // a line he had typed on the page he came from starts a note of its own, now: one left unfinished there is put beside it, never added to
    let d = dyDraftGet(origin); const line = DY.clean(seed && seed.words); if (d && line) { dyAside(d); d = null; }
    if (!d) d = { key: crypto.randomUUID(), origin, source: ['person', 'property', 'lead'].includes(kind) ? kind : 'diary', words: '', how: '', when: { mode: 'now', day: '', time: '' }, step: null, photos: [], began: null, corrects: kind === 'corrects' ? id : null,
      tags: (seed ? seed.tags : ['person', 'property', 'lead'].includes(kind) ? [{ kind, id, label: '' }] : []).filter(t => okId(t.id)).map(t => Object.assign({ on: true }, t)) };
    if (d.corrects) return dyCorrectShow(d, seed && seed.entry);
    if (line) { d.words = line; dyTouched(d); dyDraftPut(d); if (seed.took && !d.noStore) seed.took(); }   // kept here now, so the page he came from can let go of it
    const back = kind === 'person' ? 'people/' + id : kind === 'property' ? 'properties/' + id : kind === 'lead' ? 'leads/' + id : 'diary';
    const st = { d, back, here, old: d.saved && Date.now() - Date.parse(d.saved) > 600000 && !d.replaces ? d.saved : '' }; await rqLoad(); for (const x of d.photos) await dyShot(x.key); if (CUR !== here) return;
    dyWriteShow(st);
  }
  const dyTouched = d => { if (!d.began && !dyEmpty(d)) d.began = new Date().toISOString(); };
  function dyWriteShow(st) {
    const d = st.d, hold = 'diary:' + d.key;
    // a page left open past midnight: "Earlier today" stays the day it was tapped on
    const roll = () => { if (d.when.mode === 'today' && d.when.day && d.when.day !== DY.day(Date.now())) d.when.mode = 'day'; }; roll();
    main().innerHTML = `<div class="view-pad dy-pad" id="dyNew" data-nodirty><div class="p-head dy-top"><h1>New entry</h1><button class="btn link" type="button" id="dyClose">Close</button></div>
      ${st.old ? `<p class="small" id="dyOldSay">You started this ${esc(DY.when(st.old))}. <button class="btn link" type="button" id="dyFresh">Start a new one instead</button></p>` : ''}
      <div class="wc"><div>
      <label class="f" for="dyWords">What was said or done</label>
      <textarea id="dyWords" rows="6" autocapitalize="sentences" aria-describedby="dyHint">${esc(d.words)}</textarea>
      <p class="small dy-hint" id="dyHint">Type it, or tap the microphone on your keyboard and talk.</p><p class="small rq-err" id="dyKeepErr" role="alert" hidden></p>
      </div><div>
      <fieldset class="dy-set"><legend class="f">How</legend><div class="chip-row">${DY.HOW.concat(d.how && !DY.HOW.includes(d.how) ? [d.how] : []).map(k => `<label class="chip"><input type="radio" name="dyHow" value="${k}"${d.how === k ? ' checked' : ''}>${esc(DY.how(k))}</label>`).join('')}</div></fieldset>
      <fieldset class="dy-set"><legend class="f">When it happened</legend><div class="chip-row">${[['now', 'Just now'], ['today', 'Earlier today'], ['day', 'Another day']].map(([k, t]) => `<label class="chip"><input type="radio" name="dyWhen" value="${k}"${d.when.mode === k ? ' checked' : ''}>${t}</label>`).join('')}</div>
        <div class="row2 dy-when" id="dyWhenBox"><div id="dyDayBox"><label class="f" for="dyDay">Day</label><input type="date" id="dyDay" min="1990-01-01" value="${esc(d.when.day)}"></div>
        <div><label class="f" for="dyTime">Time <span class="opt">(if you know it)</span></label><input type="time" id="dyTime" value="${esc(d.when.time)}"></div></div>
        <p class="small" id="dyWhenSay" role="status"></p></fieldset>
      <fieldset class="dy-set"><legend class="f">Add if you want</legend><div class="chip-row"><label class="chip file-btn dy-file">Photo or screenshot<input type="file" id="dyPhoto" accept="image/*" multiple></label><button class="chip" type="button" id="dyStepGo" aria-expanded="${!!d.step}" aria-controls="dyStepBox">Next step</button></div>
        <div id="dyShots"></div><p class="small rq-err" id="dyShotErr" role="alert"></p>
        <div class="row2 stack" id="dyStepBox"${d.step ? '' : ' hidden'}><div><label class="f" for="dyStepT">What</label><input type="text" id="dyStepT" value="${esc((d.step || {}).title || '')}" placeholder="Send the market report"></div>
        <div><label class="f" for="dyStepD">Which day</label><input type="date" id="dyStepD" min="${DY.day(Date.now())}" value="${esc((d.step || {}).due || '')}"></div></div></fieldset>
      </div></div>
      <div class="err" id="dyErr" role="alert"></div>
      <button class="btn primary dy-go" type="button" id="dyNext">Next: who and where</button></div>`;
    const keep = () => { dyTouched(d); dyDraftPut(d); const n = $('#dyKeepErr'); if (n) { n.hidden = !d.noStore; if (d.noStore) n.textContent = 'This browser can\'t keep a draft, so finish and save this before you close the page.'; } };
    const say = () => { if (!$('#dyWhenBox')) return; roll(); const m = d.when.mode; $('#dyWhenBox').hidden = m === 'now'; $('#dyDayBox').hidden = m !== 'day'; $('#dyDay').max = DY.day(Date.now()); const c = $(`input[name="dyWhen"][value="${m}"]`); if (c) c.checked = true;
      const w = dyWhen(d); $('#dyWhenSay').textContent = w.err ? '' : m === 'now' && dyEmpty(d) ? '' : 'Kept as ' + w.text + '.'; };
    const shots = () => { const box = $('#dyShots'); if (!box) return; box.innerHTML = d.photos.length ? `<ul class="dy-shots">${d.photos.map((x, i) => { const it = RQ.items.get(x.key), th = it ? rqThumb(it) : ''; return `<li>${th ? `<img src="${esc(th)}" alt="Photo ${i + 1}">` : '<span class="small">No longer on this phone</span>'}<button class="btn link" type="button" data-dyshot="${esc(x.key)}" aria-label="Take photo ${i + 1} off">Take off</button></li>`; }).join('')}</ul>` : ''; const pr = DY_PREP.get(d.key); if (pr) box.insertAdjacentHTML('beforeend', `<p class="small" id="dyPrep" role="status">Getting ${pr.n === 1 ? 'the photo' : pr.n + ' photos'} ready...</p>`);
      $$('[data-dyshot]', box).forEach(b => b.addEventListener('click', async () => { keep(); d.photos = d.photos.filter(x => x.key !== b.dataset.dyshot); keep(); await dyAll(); const c = CAP.mem.get(d.key); if (!c || c.state === 'refused') await dyShotDrop(b.dataset.dyshot, hold); shots(); })); };
    $('#dyWords').addEventListener('input', () => { d.words = $('#dyWords').value; keep(); say(); });
    $$('input[name="dyHow"]').forEach(r => r.addEventListener('change', () => { d.how = r.value; keep(); }));
    $$('input[name="dyWhen"]').forEach(r => r.addEventListener('change', () => { d.when.mode = r.value; if (r.value === 'today') d.when.day = DY.day(Date.now()); if (r.value === 'day' && d.when.day === DY.day(Date.now())) d.when.day = ''; $('#dyDay').value = d.when.day; keep(); say(); }));
    $('#dyDay').addEventListener('change', () => { d.when.day = $('#dyDay').value; keep(); say(); });
    $('#dyTime').addEventListener('change', () => { d.when.time = $('#dyTime').value; keep(); say(); });
    const okd = () => { $('#dyErr').textContent = ''; }; $('#dyNew').addEventListener('input', okd); $('#dyNew').addEventListener('change', okd);
    const step = () => { d.step = { title: $('#dyStepT').value, due: $('#dyStepD').value }; keep(); };
    $('#dyStepGo').addEventListener('click', () => { const b = $('#dyStepBox'); b.hidden = !b.hidden; $('#dyStepGo').setAttribute('aria-expanded', String(!b.hidden)); if (b.hidden) { d.step = null; keep(); } else { if ($('#dyStepT').value || $('#dyStepD').value) step(); $('#dyStepT').focus(); } });
    ['dyStepT', 'dyStepD'].forEach(x => $('#' + x).addEventListener('input', step));
    DY_LIVE = { d, draw: () => { shots(); say(); } };
    $('#dyPhoto').addEventListener('change', () => { const inp = $('#dyPhoto'), fs = Array.from(inp.files || []); inp.value = ''; const bad = m => { const e = $('#dyShotErr'); if (e && DY_LIVE && DY_LIVE.d.key === d.key) e.textContent = m; }; bad(''); if (!fs.length) return;
      const pr = DY_PREP.get(d.key) || { n: 0, done: Promise.resolve() }; pr.n += fs.length; DY_PREP.set(d.key, pr);
      pr.done = pr.done.then(async () => { for (const f of fs) {
        try {
          if (((DY_LIVE && DY_LIVE.d.key === d.key ? DY_LIVE.d : dyDrafts().find(x => x.key === d.key)) || d).photos.length >= 20) { bad('Up to 20 photos on one entry.'); continue; }
          const job = rqAdd([f], { pid: null, kind: /png$/i.test(f.type) ? 'Other' : 'Photo', caption: 'From the diary', hold }), r = await within(job, 30000, null);
          if (!r) { job.then(x => (x.keys || []).forEach(k => dyShotDrop(k, hold))).catch(() => { }); bad('That picture took too long to get ready. Try it again.'); continue; }   // never left holding him up
          const k = (r.keys || [])[0], it = k && RQ.items.get(k);
          if (it && !it.thumb) { await dyShotDrop(k, hold); bad('Only a photo or a screenshot can go on an entry.'); } else if (!k) bad((r.refused || [])[0] || 'That picture couldn\'t be added.'); else dyShotOn(d, k);
        } catch (_) { bad('That picture couldn\'t be added. Try it again.'); }
        finally { pr.n--; if (!pr.n) DY_PREP.delete(d.key); if (DY_LIVE && DY_LIVE.d.key === d.key) DY_LIVE.draw(); }
      } });
      shots(); });
    $('#dyClose').addEventListener('click', () => portalNav(st.back));
    // the old one stays under "Not finished" in the Diary
    const fresh = $('#dyFresh'); if (fresh) fresh.addEventListener('click', () => { const o = d.origin; dyAside(d);
      DY_SEED = { origin: o, tags: d.tags.map(t => ({ kind: t.kind, id: t.id, label: t.label, sub: t.sub })) }; const m = /^(person|property|lead):(.+)$/.exec(o); if (!m) DY_SEED = null; viewDiaryNew(m && m[1], m && m[2]); });
    $('#dyNext').addEventListener('click', async () => { const b = $('#dyNext');
      if (DY_PREP.has(d.key)) { b.disabled = true; atBtn(b, 'Getting the photo ready...', 'busy'); while (DY_PREP.has(d.key)) await DY_PREP.get(d.key).done; if (!b.isConnected) return; b.disabled = false; atBtn(b, '', 'ok'); if ($('#dyShotErr').textContent) return; }   // never on without it
      const bad = dyCheck(d); if (bad) { $('#dyErr').textContent = bad[0]; const f = $(bad[1]); if (f) f.focus(); return; } $('#dyErr').textContent = ''; keep(); dyWhoShow(st); });
    shots(); say(); top(); if (!d.words) $('#dyWords').focus();
  }
  function dyCheck(d) {
    if (DY.len(DY.clean(d.words)) > DY.MAX) return [`That is ${DY.len(DY.clean(d.words)).toLocaleString('en-NZ')} characters. One entry holds 20,000, so save it as two.`, '#dyWords'];
    if (!d.how) return ['Choose how it happened.', 'input[name="dyHow"]'];
    if (!DY.clean(d.words) && ['note', 'other'].includes(d.how)) return ['Write a few words first.', '#dyWords'];
    const w = dyWhen(d); if (w.err) return [w.err, d.when.mode === 'day' && !/time/i.test(w.err) ? '#dyDay' : '#dyTime'];
    if (d.step && (d.step.title.trim() || d.step.due)) { if (!d.step.title.trim()) return ['Say what the next step is, or take it off.', '#dyStepT']; if (DY.len(d.step.title.trim()) > 200) return ['Keep the next step under 200 characters.', '#dyStepT']; if (!DY.okDay(d.step.due)) return ['Choose the day for the next step.', '#dyStepD']; }
    return null;
  }
  // the people and places on his records, to suggest from: what the People, Properties and Leads pages already read. Never kept on the phone
  let DY_POOL = null;
  async function dyPool() {
    if (DY_POOL && DY_POOL.me === capMe() && (dyOff() || Date.now() - DY_POOL.at < 120000)) return DY_POOL.list;
    if (dyOff()) return null;
    const from = async q => { try { const { data, error } = await q; return error || !Array.isArray(data) ? null : data; } catch (_) { return null; } }, ask = async n => { const r = await dyAsk(n); return r.error || !Array.isArray(r.data) ? null : r.data; };
    const [people, leads, props, pp, gone] = await Promise.all([ask('agent_people'), ask('agent_leads'), from(sb.from('properties').select('id,address,profile_only,stage')), from(sb.from('property_people').select('property_id,contact_id,legal_name,pref_name,role')), propsGone()]);
    if (!people && !leads && !props) return null;
    const M = new Map(), P = (id, label, names) => { if (!okId(id)) return null; const k = 'person:' + id; if (!M.has(k)) M.set(k, { kind: 'person', id, label: '', sub: '', names: [], links: [] }); const o = M.get(k); if (!o.label) o.label = String(label || '').trim(); names.forEach(n => { n = String(n || '').trim(); if (n && !o.names.includes(n)) o.names.push(n); }); return o; };
    (people || []).forEach(x => { const o = P(x.id, x.name, [x.name, x.legal_name, x.preferred_name]); if (o) o.sub = LEAD_REL[x.relationship] || 'Contact'; });
    (props || []).filter(p => okId(p.id) && !p.profile_only && !gone.has(p.id) && String(p.address || '').trim()).forEach(p => { const s = (STAGES.find(x => x[0] === p.stage) || [])[1]; M.set('property:' + p.id, { kind: 'property', id: p.id, label: String(p.address).trim(), address: p.address, sub: 'Property file' + (s ? ', ' + String(s).toLowerCase() : ''), names: [], links: [] }); });
    (pp || []).filter(x => M.has('property:' + x.property_id)).forEach(x => { const nm = String(x.legal_name || '').trim() || String(x.pref_name || '').trim(); if (!nm) return; const o = P(x.contact_id, nm, [x.legal_name, x.pref_name]); if (!o) return; o.links.push('property:' + x.property_id); if (x.role !== 'former') o.sub = `${x.role === 'contact' ? 'Contact' : 'Owner'}, ${M.get('property:' + x.property_id).label}`; });
    (leads || []).filter(l => okId(l.id) && l.status !== 'closed').forEach(l => { const pl = String(l.address || l.place || '').trim(), kd = l.kind === 'buyer' ? 'Buyer lead' : 'Seller lead', k = 'lead:' + l.id, who = (l.people || []).map(x => x.name).filter(Boolean), L = { kind: 'lead', id: l.id, label: pl || kd, address: pl, sub: [pl ? kd : ''].concat(who.length ? 'with ' + joinNames(who) : []).filter(Boolean).join(', '), names: pl && l.kind !== 'buyer' ? [pl] : [], links: [] }; M.set(k, L);
      (l.people || (okId(l.contact_id) ? [{ contact_id: l.contact_id, name: l.name }] : [])).forEach(x => { const o = P(x.contact_id, x.name, [x.name]); if (!o) return; L.links.push('person:' + x.contact_id); if (!o.sub || o.sub === 'Lead') o.sub = kd + (pl ? ', ' + pl : ''); }); });
    const list = [...M.values()].filter(x => x.label); DY_POOL = { me: capMe(), at: Date.now(), list }; return list;
  }
  // who and where: st { words, tags [{kind, id, label, sub, on}] }. What is on already comes first; the suggestions are never ticked for him
  function dyPicker(host, st, changed) {
    host.innerHTML = `<div id="dyOn"></div><section class="card tight dy-pick" id="dySug" aria-label="Suggested from your words"></section>
      <label class="sr" for="dyFind">Search for another person or property</label><input type="search" id="dyFind" autocomplete="off" placeholder="Search for another person or property"><div id="dyFound" role="status"></div>`;
    let pool = null, loading = true, sug = [], base = st.tags.slice(); const on = t => (st.tags.find(x => DY.keyOf(x) === DY.keyOf(t)) || {}).on;
    const row = t => `<label class="dy-tick"><span class="dy-tk"><strong translate="no">${esc(dyLbl(t))}</strong>${t.sub ? `<span class="small" translate="no">${esc(t.sub)}</span>` : ''}</span><input type="checkbox" data-dytag="${esc(DY.keyOf(t))}"${on(t) ? ' checked' : ''}></label>`;
    const flip = (t, v) => { const x = st.tags.find(y => DY.keyOf(y) === DY.keyOf(t)); if (x) x.on = v; else st.tags.push({ kind: t.kind, id: t.id, label: t.label, sub: t.sub || '', on: v }); changed(); };
    const draw = () => {
      $('#dyOn').innerHTML = base.length ? `<section class="card tight dy-pick" aria-label="Already ticked"><h2>Already ticked</h2>${base.map(row).join('')}</section>` : '';
      const s = $('#dySug'); s.hidden = !!pool && !sug.length && !!base.length;
      s.innerHTML = '<h2>Suggested from your words</h2>' + (sug.length ? sug.map(row).join('') : `<p class="small" role="status">${loading ? 'Looking through your people and places...' : pool ? 'Nobody and nowhere on your records matches your words. Search below, or save it as it is.' : 'Your people and places need signal. Save it now: you can add who and where later with "Fix the tags".'}</p>`);
      $$('[data-dytag]', host).forEach(c => c.addEventListener('change', () => { const t = base.concat(sug).find(x => DY.keyOf(x) === c.dataset.dytag); if (t) flip(t, c.checked); }));
    };
    const find = () => { const q = $('#dyFind').value, F = $('#dyFound'), L = pool ? DY.find(q, pool, base) : []; if (!q.trim()) { F.innerHTML = ''; return; }
      F.innerHTML = L.length ? `<ul class="card tight dy-found">${L.map(t => `<li><button type="button" data-dyfind="${esc(DY.keyOf(t))}"><strong translate="no">${esc(dyLbl(t))}</strong>${t.sub ? `<span class="small" translate="no">${esc(t.sub)}</span>` : ''}</button></li>`).join('')}</ul>` : `<p class="small">${pool ? 'No one and nowhere matches.' : 'The search needs signal.'}</p>`;
      $$('[data-dyfind]', F).forEach(b => b.addEventListener('click', () => { const t = pool.find(x => DY.keyOf(x) === b.dataset.dyfind); if (!t) return; flip(t, true); base.push(st.tags.find(x => DY.keyOf(x) === DY.keyOf(t))); sug = sug.filter(x => DY.keyOf(x) !== DY.keyOf(t)); $('#dyFind').value = ''; find(); draw(); $('#dyFind').focus(); })); };
    $('#dyFind').addEventListener('input', find);
    draw();
    dyPool().then(L => { if (!host.isConnected || !$('#dySug', host)) return; pool = L; loading = false;
      if (L) st.tags.forEach(t => { const x = L.find(y => DY.keyOf(y) === DY.keyOf(t)); if (x) { if (!t.label) t.label = x.label; if (!t.sub) t.sub = x.sub; } });
      sug = L ? DY.suggest(st.words, L, base) : []; draw(); find(); changed(); });
  }
  // a photo sits with the place it is of; with no place ticked, with the person
  const dyPhotoHome = tags => tags.find(t => t.on && t.kind === 'property') || tags.find(t => t.on && t.kind === 'person') || null;
  function dyWhoShow(st) {
    const d = st.d;
    main().innerHTML = `<div class="view-pad dy-pad" id="dyWho" data-nodirty><div class="p-head dy-top"><h1>Who is it about?</h1><button class="btn link" type="button" id="dyBack">Back</button></div>
      <div id="dyPick"></div><p class="small" id="dyPhotoSay" role="status"></p>
      <p class="small">Start from someone's page, or a property's, and it's already ticked.</p>
      <div class="err" id="dyErr" role="alert"></div>
      <button class="btn primary dy-go" type="button" id="dySave">Save</button><p class="small dy-mid">You can change it until you seal it.</p></div>`;
    const changed = () => { if (st.done) return; dyDraftPut(d); $('#dyErr').textContent = ''; const s = $('#dyPhotoSay'), h = dyPhotoHome(d.tags), n = d.photos.length; if (s) s.hidden = !n; if (s) s.textContent = !n ? '' : h ? `${n === 1 ? 'The photo goes' : 'The photos go'} with ${dyLbl(h)}.` : `Tick a person or a property for the photo${n === 1 ? '' : 's'} to sit with.`; };
    DY_LIVE = { d, draw: changed }; dyPicker($('#dyPick'), d, changed); changed();
    $('#dyBack').addEventListener('click', () => { if (!st.done) dyWriteShow(st); });   // not while it is being saved
    $('#dySave').addEventListener('click', () => { if (st.done) return; dyDraftPut(d);   // a photo added to it in another tab comes along
      const h = dyPhotoHome(d.tags); if (d.photos.length && !h) { $('#dyErr').textContent = `Tick a person or a property first. A photo needs somewhere to sit.`; return; }
      const bad = dyCheck(d); if (bad) { $('#dyErr').textContent = bad[0]; return; } $('#dyErr').textContent = '';
      dyPress($('#dySave'), st, d.photos.map(x => ({ key: x.key, to: h.kind, id: h.id })));
    });
    top();
  }
  async function dyCorrectShow(d, entry) {
    const here = CUR, st = { d, back: 'diary/' + d.corrects, here };
    main().innerHTML = `<div class="view-pad dy-pad" id="dyFix" data-nodirty><div class="p-head dy-top"><h1>Add a correction</h1><button class="btn link" type="button" id="dyClose">Close</button></div>
      <p class="small">Your first words stay as they are. This is kept under them, with today's date.</p>${d.replaces ? `<p class="small" id="dyLeft">Only these words go in. The day, the tags and any next step stay as they were first saved.${d.left ? ` ${d.left === 1 ? 'The photo is' : 'The photos are'} still filed with the property or person.` : ''}</p>` : ''}<div id="dyWas"></div>
      <label class="f" for="dyWords">What is right</label><textarea id="dyWords" rows="5" autocapitalize="sentences">${esc(d.words)}</textarea><p class="small dy-hint">Type it, or tap the microphone on your keyboard and talk.</p>
      <div class="err" id="dyErr" role="alert"></div><button class="btn primary dy-go" type="button" id="dySave">Save</button><p class="small dy-mid">You can change it until you seal it.</p></div>`;
    const was = e => { if (e && $('#dyWas')) $('#dyWas').innerHTML = `<div class="dy-said"><span class="k">${dyWhose(e)}${e.sealed_at ? ', sealed' : ''}</span><div class="dy-full" translate="no">${esc(e.words || 'No words were written.')}</div></div>`; };
    if (entry) was(entry); else dyAsk('agent_diary_get', { p_id: d.corrects }).then(r => { if (CUR === here) was(r.data); });
    $('#dyWords').addEventListener('input', () => { d.words = $('#dyWords').value; dyTouched(d); dyDraftPut(d); });
    $('#dyClose').addEventListener('click', () => portalNav(st.back));
    $('#dySave').addEventListener('click', () => { const w = DY.clean(d.words); if (!w) { $('#dyErr').textContent = 'Write a few words first.'; return $('#dyWords').focus(); } if (DY.len(w) > DY.MAX) { $('#dyErr').textContent = 'That is too long for one entry (20,000 characters). Save it as two.'; return; } $('#dyErr').textContent = ''; dyPress($('#dySave'), st, []); });
    top(); $('#dyWords').focus();
  }
  function dyBuild(d) {
    const saved = new Date().toISOString(), p = { client_key: d.key, channel: d.corrects ? 'note' : d.how, words: DY.clean(d.words), source: d.source || 'diary', phone_at: saved };
    if (d.corrects) return Object.assign(p, { corrects: d.corrects, at: saved, at_clock: true });   // no tags: it takes the first entry's
    const w = dyWhen(d); if (w.on) p.on = w.on; else p.at = w.at; if (d.when.mode === 'now') p.at_clock = true;
    p.tags = d.tags.filter(t => t.on).map(t => ({ kind: t.kind, id: t.id, label: t.label || '' })); p.files = d.photos.map(x => x.key);
    if (d.step && d.step.title.trim()) p.step = { title: d.step.title.trim(), due_on: d.step.due };
    return p;
  }
  // a second copy put in as a correction: its photos still go to the property or person he ticked, then it leaves the phone
  async function dyReplaced(d) { const o = CAP.mem.get(d.replaces); if (o) await dyShotsGo(o); await capDel(d.replaces); }
  // "Save": the phone has it first, then the box is cleared, then it is sent
  async function dyPress(btn, st, shots) {
    if (st.done) return; st.done = true; btn.disabled = true; atBtn(btn, 'Saving...', 'busy');
    const d = st.d, held = []; await dyAll();
    if (CAP.mem.has(d.key) && d.replaces !== d.key) { st.done = false; btn.disabled = false; return atBtn(btn, 'This note is already saved in another tab, and waiting to send. What you have here is kept under "Not finished".', 'err'); }   // never written over
    for (const x of d.photos) if (await dyShotHeld(x.key, 'diary:' + d.key)) held.push(x); d.photos = held; shots = shots.filter(s => held.some(x => x.key === s.key));   // one taken off in another tab isn't promised
    const c = await dyQueue(dyBuild(d), d.tags.filter(t => t.on), shots);
    if (!c.memOnly) { dyDraftDrop(d); if (d.replaces && d.replaces !== d.key) { await dyReplaced(d); dyPaint(); } }
    const r = await dySendNow(c);
    if (c.memOnly && !r.id) {   // this browser can't keep it: his words stay in the box until his records have them
      CAP.mem.delete(c.key); st.done = false; btn.disabled = false; dyDraftPut(d);
      return atBtn(btn, r.refused ? r.refused : 'Not saved yet. This browser can\'t keep it without signal, so your words are still here. Try again when you have signal.', 'err'); }
    if (c.memOnly) { dyDraftDrop(d); if (d.replaces && d.replaces !== d.key) await dyReplaced(d); }
    if (CUR !== st.here) return;   // he has moved on
    const go = p => { try { history.replaceState({ portal: p }, '', PORTAL_BASE + p); } catch (_) { } return portalOpen(p); };
    if (r.id) { if (d.corrects) { await go('diary/' + ((r.entry || {}).corrects || d.corrects)); return toastOnly('Correction saved.'); }
      if (DY.isLong(d.words)) { DY_AUTO = r.id; return go(`diary/${r.id}/gaps`); }
      await go('diary/' + r.id); return toastOnly('Saved.'); }
    await go('diary'); toastOnly(r.refused ? 'It didn\'t save. The reason is at the top, and your words are kept.' : 'Kept on this phone. It sends by itself when you have signal.');
  }

  // ── the Diary tab: by day, newest first
  const DYL = { filter: '', q: '', entries: [], more: false, n: 0, seq: 0, busy: false };
  const DY_FILTERS = [['', 'All'], ['calls', 'Calls'], ['in_person', 'In person'], ['to_approve', 'To approve']];
  // the Diary and Home are one page (viewPortalHome in app.js): this is its Diary side, drawn and wired there
  function viewDiary() { return viewPortalHome(); }
  const dyColHTML = () => `<section class="ph-col ph-diary dy-pad" id="dyPage" aria-labelledby="d-diary"><div class="ph-head"><h2 id="d-diary">Diary</h2>${plink('diary/new', 'Write a note', 'btn primary')}</div>
      ${DYL.q ? `<p class="small" id="dyOnly" style="margin:6px 0">Only entries that say <b translate="no">${esc(DYL.q)}</b>. <button class="btn link" type="button" id="dyAll">Show all</button></p>` : ''}
      <div class="chip-row ld-tabs dy-tabs" role="group" aria-label="Show">${DY_FILTERS.map(([k, t]) => `<button class="chip" type="button" data-dyf="${k}" aria-pressed="${DYL.filter === k}">${t}</button>`).join('')}</div>
      <div data-dykept=""></div><div id="dyDrafts"></div><div id="dyList"><div class="loading">Loading...</div></div><div id="dyMore"></div><div id="dyDeleted"></div></section>`;
  // gives back the list's own loading
  function dyColWire() {
    const all = $('#dyAll'); if (all) all.addEventListener('click', () => { DYL.q = ''; $('#dyOnly').remove(); dyListLoad(); });   // 114: its words come from a page that opened it, never a box here: Home's one bar searches
    $$('[data-dyf]').forEach(b => b.addEventListener('click', () => { DYL.filter = b.dataset.dyf; $$('[data-dyf]').forEach(x => x.setAttribute('aria-pressed', String(x === b))); dyListLoad(); }));
    dyPaint(); dyDraftsDraw(); return dyListLoad();
  }
  async function dyDraftsDraw() {
    await dyAll(); const box = $('#dyDrafts'); if (!box) return; const L = dyDrafts().filter(d => !(d.replaces && CAP.mem.has(d.replaces)));   // one being put right shows with its entry above
    box.innerHTML = L.length ? `<section class="card tight" aria-label="Not finished"><h2>Not finished</h2><ul class="dy-rows">${L.map((d, i) => `<li>${d.corrects ? '<strong>Correction</strong>' : d.how ? `<strong>${esc(DY.how(d.how))}</strong>` : '<strong>Note</strong>'}${dyWordsHTML(DY.clean(d.words))}<span class="small">Last typed ${esc(DY.when(d.saved))}${d.photos.length ? ` · ${d.photos.length} photo${d.photos.length === 1 ? '' : 's'}` : ''}</span><div class="toolbar"><button class="btn ghost" type="button" id="dyCarry${i}" data-dycarry="${i}">Carry on</button><button class="btn link" type="button" id="dyBin${i}" data-dybin="${i}">Don't keep</button></div></li>`).join('')}</ul></section>` : '';
    $$('[data-dycarry]', box).forEach(b => b.addEventListener('click', () => { const d = L[+b.dataset.dycarry]; DY_OPEN = d.origin; portalNav(dyDraftPath(d)); }));
    $$('[data-dybin]', box).forEach(b => b.addEventListener('click', async () => { const d = L[+b.dataset.dybin]; if (!window.confirm('Don\'t keep this note? Its words are taken off this phone and are not saved anywhere.')) return; while (DY_PREP.has(d.key)) await DY_PREP.get(d.key).done; const at = dyDraftGet(d.origin), x0 = at && at.key === d.key ? at : dyDrafts().find(x => x.key === d.key) || d; dyDraftDrop(x0); await dyAll(); if (!CAP.mem.has(d.key)) for (const x of x0.photos) await dyShotDrop(x.key, 'diary:' + d.key);   // never a photo an entry still waiting to go is holding
      dyDraftsDraw(); }));
  }
  const dyListArgs = x => ({ p: Object.assign({ limit: 40 }, DYL.filter ? { filter: DYL.filter } : {}, DYL.q ? { q: DYL.q } : {}, x) });
  async function dyListLoad(quiet) {
    const s = ++DYL.seq, box = $('#dyList'); if (!box) return; if (!quiet) { box.innerHTML = '<div class="loading">Loading...</div>'; $('#dyMore').innerHTML = ''; }
    const r = await dyAsk('agent_diary_list', dyListArgs(quiet && DYL.entries.length > 40 ? { limit: Math.min(100, DYL.entries.length + 1) } : {})); if (s !== DYL.seq || !$('#dyList')) return;
    if (r.error || !r.data) { if (quiet) return; DYL.entries = []; box.innerHTML = `<div class="card note tight" id="dyListOff"><p class="small" style="margin:0">${dyOff() || netErr(r.error) ? 'The entries already saved need signal to show. A new one can be written now.' : 'The entries didn\'t load: ' + esc(dySaid(r.error))}</p><div class="toolbar"><button class="btn ghost" type="button" id="dyAgain">Try again</button></div></div>`; $('#dyAgain').addEventListener('click', () => dyListLoad()); return; }
    DYL.entries = r.data.entries || []; DYL.more = !!r.data.more; DYL.n = +r.data.to_approve || 0; DYL.gone = +r.data.deleted || 0; dyListDraw();
  }
  async function dyListMore() {
    if (DYL.busy || !DYL.more || !DYL.entries.length) return; DYL.busy = true; const s = DYL.seq, last = DYL.entries[DYL.entries.length - 1], b = $('#dyOlder'); if (b) b.disabled = true;
    const r = await dyAsk('agent_diary_list', dyListArgs({ before: { at: last.happened_at, id: last.id } })); DYL.busy = false; if (s !== DYL.seq || !$('#dyList')) return;
    if (r.error || !r.data) { if (b) { b.disabled = false; atBtn(b, dySaid(r.error), 'err'); } return; }
    const have = new Set(DYL.entries.map(e => e.id)); DYL.entries = DYL.entries.concat((r.data.entries || []).filter(e => !have.has(e.id))); DYL.more = !!r.data.more; dyListDraw();
  }
  function dyListDraw() {
    const box = $('#dyList'), today = DY.day(Date.now()), days = []; if (!box) return;
    DYL.entries.forEach(e => { const k = DY.day(e.happened_at), g = days[days.length - 1]; if (g && g.k === k) g.L.push(e); else days.push({ k, L: [e] }); });
    const ap = $('[data-dyf="to_approve"]'); if (ap) ap.innerHTML = 'To approve' + (DYL.n ? ` <span class="dy-n">${DYL.n}</span>` : '');
    const row = e => { const meta = [e.day_only ? '' : DY.time(e.happened_at)].concat(dyWhere(e, e.tags)).filter(Boolean).join(', '), n = (e.files || []).filter(f => !f.removed).length;
      return `<li data-dy="${esc(e.id)}">${plink('diary/' + e.id, dyHeadHTML(e, e.tags), 'dy-row')}${e.met && e.words === DY.kind(e) ? '' : dyWordsHTML(e.words)}${dyMetHTML(e)}<span class="small" translate="no">${esc(meta)}${n ? `${meta ? ' · ' : ''}${n} photo${n === 1 ? '' : 's'}` : ''}</span>${e.to_approve ? '<span class="pill lead-pill">Account to approve</span>' : ''}${e.sealed_at && !e.to_seal ? '<span class="pill">Sealed</span>' : ''}${e.pre_diary ? '<span class="pill">From before the diary</span>' : ''}</li>`; };
    box.innerHTML = days.length ? days.map(g => `<h2 class="dy-day">${esc(DY.dayHead(g.k, today))}</h2><section class="card tight" aria-label="${esc(DY.dayHead(g.k, today))}"><ul class="dy-rows">${g.L.map(row).join('')}</ul></section>`).join('')
      : `<div class="card note tight"><p class="small" style="margin:0">${DYL.q ? 'Nothing matches those words.' : DYL.filter === 'to_approve' ? 'No accounts to approve.' : DYL.filter === 'deleted' ? 'Nothing is deleted.' : DYL.filter ? 'Nothing here yet.' : 'Nothing in the diary yet. Tap "Write a note" to write the first.'}</p></div>`;
    $('#dyMore').innerHTML = DYL.more ? '<div class="toolbar dy-older"><button class="btn ghost" type="button" id="dyOlder">Show older entries</button></div>' : '';
    // the ones he deleted: out of the way at the foot, and only when there are some
    const D = $('#dyDeleted'), on = DYL.filter === 'deleted'; D.innerHTML = '';
    if (on) box.insertAdjacentHTML('afterbegin', '<p class="small" id="dyGoneSay">These are deleted. Open one to put it back. <button class="btn link" type="button" id="dyGoneGo">Show the diary</button></p>'); else D.innerHTML = DYL.gone ? `<p class="small"><button class="btn link" type="button" id="dyGoneGo">Deleted entries (${DYL.gone})</button></p>` : '';
    const gb = $('#dyGoneGo'); if (gb) gb.addEventListener('click', async () => { DYL.filter = on ? '' : 'deleted'; $$('[data-dyf]').forEach(x => x.setAttribute('aria-pressed', String(x.dataset.dyf === DYL.filter))); await dyListLoad(); const pg = $('#dyPage'); if (pg) pg.scrollIntoView({ block: 'start' }); });
    const b = $('#dyOlder'); if (b) { b.addEventListener('click', dyListMore); if (window.IntersectionObserver) { const o = new IntersectionObserver(x => { if (x.some(y => y.isIntersecting) && window.scrollY > 0 && !window.matchMedia('(min-width: 900px)').matches) { /* two columns: only the button loads more */ o.disconnect(); dyListMore(); } }, { rootMargin: '200px' }); o.observe(b); } }
  }

  // ── one entry
  const DY_SAY = {};   // a line to say on an entry when its page opens (why there are no questions, for one)
  let DY_AUTO = null;  // the entry whose questions opened by themselves (40 words or more)
  // an entry for a page; null when it isn't there or there is no signal (the page then says so itself)
  async function dyEntry(id, here) {
    const r = await dyAsk('agent_diary_get', { p_id: id }); if (CUR !== here) return null;
    if (r.data && okId(r.data.id)) { if (!r.data.deleted_at) return r.data; dyGoneShow(r.data, here); return null; }   // deleted: every page of it says so, and offers it back
    if (r.error && /entry not found|invalid input syntax/i.test(r.error.message || '')) { viewPortalMissing(); return null; }
    main().innerHTML = `<div class="view-pad dy-pad" id="dyNoGo"><h1>Diary entry</h1><div class="card note tight"><p class="small" style="margin:0">${esc(dySaid(r.error))}</p><div class="toolbar"><button class="btn primary" type="button" id="dyAgain">Try again</button>${plink('diary/new', 'Write a note', 'btn ghost')}</div></div>${dyLateHTML({ id, editable: true })}</div>`;   // what he changed here is on this device, so it shows all the same
    $('#dyAgain').addEventListener('click', () => portalOpen(here)); top(); return null;
  }
  const dyTagHTML = t => { const n = `<span translate="no">${esc(dyLbl(t))}</span>`, to = { person: 'people/', property: 'properties/', lead: 'leads/' }[t.kind]; return t.removed || !okId(t.id) ? `${n} <span class="small">(file removed)</span>` : to ? plink(to + t.id, n) : n; };
  // an area report marked sent files itself (086): those words are the portal's, not his
  const dyWhose = e => e.source === 'area_report' ? 'Filed for you by the portal' : 'Your words';
  const dySaidHTML = (title, words) => `<div class="dy-said"><span class="k">${title}</span><div class="dy-full" translate="no">${words ? esc(words) : '<span class="small">No words were written.</span>'}</div></div>`;
  const dyApproved = e => (e.versions || []).find(v => v.approved_at) || null;
  async function viewDiaryEntry(id, stay) {
    const here = 'diary/' + id; header('Diary', '', 0); actions(false); if (!stay) main().innerHTML = '<div class="loading">Loading...</div>';
    const e = await dyEntry(id, here); if (!e) return;
    const T = e.tags || [], people = T.filter(t => t.kind === 'person'), rest = T.filter(t => t.kind !== 'person'), h = DY.head(e, people.length ? '\u0001' : ''), phone = DY.phoneSaved(e), late = DY.late(e.days_late), v = (e.versions || [])[0], ap = dyApproved(e);
    const pj = people.map(dyTagHTML), who = pj.length < 2 ? pj.join('') : pj.slice(0, -1).join(', ') + ' and ' + pj[pj.length - 1], ans = (e.answers || []).filter(a => a.answer), skip = (e.answers || []).length - ans.length, say = DY_SAY[id]; delete DY_SAY[id];
    main().innerHTML = `<div class="view-pad dy-pad" id="dyEntry" data-nodirty><div class="p-head dy-top"><h1>Diary entry</h1><span class="pill" id="dyState">${e.sealed_at ? 'Sealed' : 'Not sealed'}</span></div>
      ${say ? `<div class="card note tight" id="dySayBox" role="status"><p class="small" style="margin:0">${esc(say)}</p></div>` : ''}
      ${dyLateHTML(e)}
      <section class="card tight dy-card"><p class="dy-h"><strong>${esc(h.how)}</strong>${h.rest ? h.rest.split('\u0001').map(esc).join(who) : ''}</p>
        ${rest.length ? `<p class="small dy-places">${rest.map(dyTagHTML).join(' · ')}</p>` : dyWhere(e, []).length ? `<p class="small dy-places" translate="no">${esc(dyWhere(e, [])[0])}</p>` : ''}
        ${e.corrects ? `<p class="small">This corrects an earlier entry. ${plink('diary/' + e.corrects, 'Open the first entry')}</p>` : ''}
        ${dySaidHTML(dyWhose(e), e.words)}${dyMetHTML(e)}
        <dl class="dy-facts"><dt>Happened</dt><dd>${esc(DY.happened(e))}</dd><dt>Recorded</dt><dd>${esc(DY.when(e.recorded_at))}</dd>${e.edited_at ? `<dt>Last changed</dt><dd>${esc(DY.when(e.edited_at))}</dd>` : ''}${e.sealed_at ? `<dt>Sealed</dt><dd>${esc(DY.when(e.sealed_at))}</dd>` : ''}${phone ? `<dt>Saved on your phone</dt><dd>${esc(phone)}</dd>` : ''}${e.step ? `<dt>Next step</dt><dd><span translate="no">${esc(e.step.title)}</span>, ${esc(DY.dayText(e.step.due_on))}${e.step.done_at ? ' <span class="pill okp">Done</span>' : e.step.changed ? ' <span class="small">(the reminder has changed since)</span>' : ''}</dd>` : ''}</dl>${e.clock_off ? `<p class="small" id="dyClock">${esc(DY.clockOff(e.clock_off))}</p>` : ''}
        ${late ? `<span class="pill lead-pill">${esc(late)}</span>` : ''}${e.pre_diary ? '<span class="pill">From before the diary</span>' : ''}
        ${(e.files || []).length ? '<ul class="dy-shots" id="dyFiles"></ul>' : ''}</section>
      ${(e.corrections || []).map(c => `<section class="card tight dy-corr" data-dycorr="${esc(c.id)}"><strong>Correction added ${esc(DY.when(c.recorded_at))}</strong><div class="dy-full" translate="no">${esc(c.words)}</div>${c.editable ? `<div data-dydel="${esc(c.id)}"><div class="toolbar">${plink(`diary/${c.id}/edit`, 'Edit', 'btn link')}<button class="btn link" type="button" data-dydelgo>Delete</button></div></div>` : ''}</section>`).join('')}
      ${dyEarlierHTML(e)}
      <div data-dykept="corrects:${esc(id)}"></div>
      ${(e.answers || []).length ? `<section class="card tight" id="dyAns"><h2>Your answers</h2>${ans.map(a => `<div class="dy-qa"><span class="small">${esc(a.question)}</span><div class="dy-full" translate="no">${esc(a.answer)}</div></div>`).join('')}${skip ? `<p class="small">${skip} question${skip === 1 ? '' : 's'} skipped.</p>` : ''}</section>` : ''}
      ${v ? `<section class="card tight" id="dyAccCard"><div class="p-head"><h2>Account</h2><span class="pill ${v.approved_at ? 'okp' : 'lead-pill'}">${v.approved_at ? 'Approved' : 'Not approved'}</span></div>${!v.approved_at && ap ? '<p class="small">An earlier version is approved.</p>' : ''}${e.approved_stale ? '<p class="small" id="dyApStale">You have added to this entry, or changed it, since the account was approved.</p>' : ''}<div class="toolbar">${plink(`diary/${id}/account`, v.approved_at ? 'Open the account' : 'Check this account', 'btn ' + (v.approved_at ? 'ghost' : 'primary'))}</div></section>` : ''}
      <div class="dy-two">${e.editable ? plink(`diary/${id}/edit`, 'Edit', 'btn primary') : ''}${e.editable && !e.corrects ? '' : plink('diary/new?corrects=' + (e.corrects || id), 'Add a correction', 'btn ghost')}${plink(`diary/${id}/tags`, 'Fix the tags', 'btn ghost')}</div>
      ${e.to_seal && !e.corrects ? '<div id="dySealBox"><div class="toolbar"><button class="btn ghost" type="button" id="dySeal">Seal this entry</button></div></div>' : ''}
      ${e.words && !e.corrects && e.source !== 'area_report' ? `<div class="toolbar">${plink(`diary/${id}/gaps`, 'Fill the gaps', 'btn link')}${v ? '' : '<button class="btn link" type="button" id="dyWrite" data-busy="Writing it up...">Write it up</button>'}</div>` : ''}
      ${dyPersonalHTML(e)}
      ${e.deletable ? `<div data-dydel="${esc(id)}"><div class="toolbar"><button class="btn ghost" type="button" data-dydelgo>Delete this ${e.corrects ? 'correction' : 'entry'}</button></div></div>` : ''}
      ${(e.tag_changes || []).length ? `<p class="small" id="dyTagLog">Tags fixed. ${esc(e.tag_changes.map(x => `Until ${DY.when(x.at)}: ${(x.before || []).map(t => t.label).filter(Boolean).join(', ') || 'none'}`).join('. '))}.</p>` : ''}</div>`;
    $$(`[data-plink="diary/new?corrects=${e.corrects || id}"]`).forEach(a => a.addEventListener('click', () => { if (!e.corrects) DY_SEED = { origin: 'corrects:' + id, tags: [], entry: e }; }));
    const w = $('#dyWrite'); if (w) w.addEventListener('click', () => dyWriteUp(w, id));
    dySealWire(e); dyLateWire(); dyDelWire(e);
    dyFilesDraw(e); dyPersonalWire(e, () => viewDiaryEntry(id, true)); dyPaint(); if (!stay) top();
  }
  // ── deleting one that isn't sealed (Tim, 28 December 2026: a call tapped by mistake). It asks first, and he can put it back
  // one try. e: { id, seen } as he was shown it. Answers { gone } (the entry as it is now), { changed }, or { err }
  async function dyDelete(e) {
    const r = await dyAsk('agent_diary_delete', { p_id: e.id, p_seen: e.seen }); if (r.error || !r.data) return { err: dySaid(r.error) }; if (!r.data.deleted) return { changed: true };
    [r.data.entry].concat(r.data.entry.corrections || []).forEach(x => KEEP.drop('diary', x.id)); return { gone: r.data.entry };   // what was still on its way to it has nowhere to go now
  }
  function dyDelWire(e) {
    $$('[data-dydel]').forEach(box => { const c = (e.corrections || []).find(x => x.id === box.dataset.dydel), x = c || e, was = box.innerHTML, what = c || e.corrects ? 'correction' : 'entry', wire = () => $('[data-dydelgo]', box).addEventListener('click', ask);
      const redo = say => { DY_SAY[e.id] = say; return viewDiaryEntry(e.id); };
      async function ask() {
        // words still on their way go first, so what he reads here is what he deletes. Any that can't go (he emptied the box, say) don't stop it
        if (dyWaits(e)) { await KEEP.flushAll(); if (!box.isConnected) return; if (!dyWaits(e)) return redo('What you had just changed is saved. Delete it now if you still want to.'); }
        const n = c ? 0 : (e.corrections || []).length, step = !c && e.step && e.step.id && !e.step.done_at && !e.step.changed, k = [x].concat(c ? [] : e.corrections || []).some(y => KEEP.peek('diary', y.id));
        const also = [n ? n === 1 ? 'the correction under it' : `the ${n} corrections under it` : '', step ? 'its next step' : ''].filter(Boolean), stays = c ? '' : e.met ? ' The person you met stays, with their tags, home and lead. Your note about the meeting goes with it.' : (e.files || []).length ? ' Its photos stay with their files.' : '';
        box.innerHTML = `<section class="card warnc tight" aria-label="Delete this ${what}"><p style="margin:0" tabindex="-1" data-dydelask><strong>Delete this ${what}?</strong></p><p class="small">It comes off the Diary and every page it shows on${also.length ? `, with ${also.join(' and ')}` : ''}. You can put it back later from Deleted entries, at the foot of the Diary.${k ? ' What you typed here that hasn\'t saved goes for good.' : ''}${stays}</p><div class="toolbar"><button class="btn primary" type="button" data-dydelyes>Delete it</button><button class="btn ghost" type="button" data-dydelno>Keep it</button></div></section>`;
        $('[data-dydelask]', box).focus();   // not "Delete it": a key held down would press it
        // a try whose answer never came may have gone through: "Keep it" then reads the entry again, never just closes
        let tried = false; const no = $('[data-dydelno]', box); no.addEventListener('click', () => { if (tried) return viewDiaryEntry(e.id, true); box.innerHTML = was; wire(); dyPaint(); $('[data-dydelgo]', box).focus(); });
        const g = $('[data-dydelyes]', box); g.addEventListener('click', async () => { g.disabled = no.disabled = tried = true; atBtn(g, 'Deleting...', 'busy'); const r = await dyDelete(x); if (!g.isConnected) return CUR === 'diary/' + e.id && r.gone ? viewDiaryEntry(e.id, true) : undefined; g.disabled = no.disabled = false;
          if (r.err) return atBtn(g, r.err, 'err'); if (r.changed) return redo('This changed while you had it open, so it wasn\'t deleted. Read it again, then delete it.');
          if (c) { await viewDiaryEntry(e.id, true); return toastOnly('Correction deleted.'); } dyGoneShow(r.gone, 'diary/' + e.id); });
      }
      wire(); });
  }
  // a deleted entry, whichever of its pages he opens: what it was, and the way back
  function dyGoneShow(e, here) {
    header('Diary', '', 0); actions(false); const h = DY.head(e, DY.names(e.tags)), pl = dyWhere(e, e.tags);
    main().innerHTML = `<div class="view-pad dy-pad" id="dyGone" data-nodirty><div class="p-head dy-top"><h1>${e.corrects ? 'Correction' : 'Diary entry'}</h1><span class="pill" id="dyState">Deleted</span></div>
      <section class="card tight dy-card"><p class="dy-h"><strong>${esc(h.how)}</strong><span translate="no">${esc(h.rest || '')}</span></p>${pl.length ? `<p class="small dy-places" translate="no">${esc(pl.join(' · '))}</p>` : ''}
        ${dySaidHTML('Your words', e.words)}${dyMetHTML(e)}<dl class="dy-facts"><dt>Happened</dt><dd>${esc(DY.happened(e))}</dd><dt>Recorded</dt><dd>${esc(DY.when(e.recorded_at))}</dd><dt>Deleted</dt><dd>${esc(DY.when(e.deleted_at))}</dd></dl></section>
      ${(e.corrections || []).map(c => `<section class="card tight dy-corr"><strong>Correction added ${esc(DY.when(c.recorded_at))}</strong><div class="dy-full" translate="no">${esc(c.words)}</div></section>`).join('')}${dyLateHTML(e)}
      <div class="dy-two"><button class="btn primary" type="button" id="dyBack">Put it back</button>${plink('diary', 'Go to the Diary', 'btn ghost')}</div></div>`;
    $$('#dyGone .dy-two a').forEach(a => a.addEventListener('click', () => { if (DYL.filter === 'deleted') DYL.filter = ''; })); dyLateWire(); dyPaint(); top();
    const b = $('#dyBack'); b.addEventListener('click', async () => { b.disabled = true; atBtn(b, 'Putting it back...', 'busy'); const r = await dyAsk('agent_diary_put_back', { p_id: e.id }); if (!b.isConnected || CUR !== here) return; b.disabled = false; if (r.error) return atBtn(b, dySaid(r.error), 'err'); if (DYL.filter === 'deleted') DYL.filter = '';   // he looks for it in the Diary next
      if (here !== 'diary/' + e.id) await portalNav('diary/' + e.id); else await viewDiaryEntry(e.id); toastOnly('Put back.'); });
  }
  // ── 116: changing an entry, and sealing it. Nothing is ever sealed but by his own tap
  // what it said before each visit he changed it on
  const dyEarlierHTML = e => { const L = e.earlier || []; return !L.length ? '' : `<details class="card tight" id="dyEarlier"><summary>Earlier wordings <span class="small">${L.length}</span></summary>${L.map(x => `<div class="dy-qa"><span class="small">Until ${esc(DY.when(x.until))}${x.channel !== e.channel || x.happened_at !== e.happened_at || x.day_only !== e.day_only ? `. ${esc(DY.how(x.channel))}, ${esc(DY.happened(x))}` : ''}</span><div class="dy-full" translate="no">${x.words ? esc(x.words) : '<span class="small">No words were written.</span>'}</div></div>`).join('')}</details>`; };
  const dySealItems = L => L.map(e => ({ id: e.id, seen: e.seen })), DY_SEALED = 'Once sealed, it stays sealed: the words, how it happened and when can\'t be changed. You can still add a correction.';
  // what he changed here that his records haven't got yet: it goes first, so what is sealed is what he wrote
  const dyWaits = e => [e].concat(e.corrections || []).some(x => x.editable && KEEP.peek('diary', x.id));
  // asked as the page is drawn, and again at the tap itself: he may have typed since, here or in another tab. Answers those still waiting
  const dyStill = async L => { await KEEP.flushAll(); return L.filter(dyWaits); };
  const DY_STILL = 'What you changed here hasn\'t reached your records yet. Open Edit, and seal it once that is saved.';
  // changes made here that his records haven't got: still to go, or, where it was sealed on his other device first, never to go. Shown, never dropped
  const dyLateHTML = e => [e].concat(e.corrections || []).map(x => { const v = KEEP.peek('diary', x.id), del = !!e.deleted_at; if (!v) return '';
    const L = [v.words != null ? v.words : '', [v.how ? DY.how(v.how) : '', v.day ? DY.dayText(v.day) : '', v.time || ''].filter(Boolean).join(', ')].filter(Boolean);
    return `<section class="card warnc tight" data-dylate="${esc(x.id)}"><p class="small" style="margin:0"><strong>${x.editable ? 'Changed here, and not saved yet' : `Changed here, but ${del ? 'deleted' : 'sealed'} before this was saved`}</strong></p>${L.map(t => `<div class="dy-full" translate="no">${esc(t)}</div>`).join('')}<p class="small">${x.editable ? 'It saves by itself when you have signal, or open Edit to see why it hasn\'t.' : del ? 'Put the entry back, then open Edit to save it. Or let it go.' : 'It can\'t go in now. If you still need it, copy it into a correction.'}</p><div class="toolbar">${x.editable ? plink(`diary/${x.id}/edit`, 'Open Edit', 'btn ghost') : '<button class="btn link" type="button" data-dylet>Let it go</button>'}</div></section>`; }).join('');
  function dyLateWire() { $$('[data-dylet]').forEach(b => b.addEventListener('click', () => { if (b.dataset.sure !== '1') { b.dataset.sure = '1'; b.textContent = 'Tap again to remove these words'; return; } const c = b.closest('[data-dylate]'); KEEP.drop('diary', c.dataset.dylate); c.remove(); })); }
  function dySealWire(e) {
    const b = $('#dySeal'), box = $('#dySealBox'); if (!b) return;
    b.addEventListener('click', async () => {
      const w = await dyStill([e]); if (!b.isConnected) return; if (w.length) return atBtn(b, DY_STILL, 'err');
      box.innerHTML = `<section class="card warnc tight" aria-label="Seal this entry"><p style="margin:0" tabindex="-1" id="dySealAsk"><strong>Seal this entry?</strong></p><p class="small">${e.sealed_at ? 'It seals the correction you added.' : ''} ${DY_SEALED}</p><div class="toolbar"><button class="btn primary" type="button" id="dySealGo">Seal it</button><button class="btn ghost" type="button" id="dySealNo">Not yet</button></div></section>`;
      let tried = false; const no = $('#dySealNo'); no.addEventListener('click', () => { if (tried) return viewDiaryEntry(e.id, true); box.innerHTML = '<div class="toolbar"><button class="btn ghost" type="button" id="dySeal">Seal this entry</button></div>'; dySealWire(e); $('#dySeal').focus(); });
      $('#dySealAsk').focus();   // not "Seal it": a key held down on the first button would press it
      const g = $('#dySealGo'); g.addEventListener('click', async () => { g.disabled = no.disabled = true; atBtn(g, 'Sealing...', 'busy'); const w = await dyStill([e]); if (!g.isConnected) return; if (w.length) { g.disabled = no.disabled = false; return atBtn(g, DY_STILL, 'err'); }
        tried = true; const r = await dyAsk('agent_diary_seal', { p_items: dySealItems([e]) }); g.disabled = no.disabled = false;
        if (r.error) return atBtn(g, dySaid(r.error), 'err'); if (CUR !== 'diary/' + e.id) return;
        if ((r.data.changed || []).length) { DY_SAY[e.id] = 'This changed while you had it open, so it wasn\'t sealed. Read it again, then seal it.'; return viewDiaryEntry(e.id); }
        await viewDiaryEntry(e.id, true); toastOnly(+r.data.sealed ? 'Sealed.' : 'It was sealed already.'); });
    });
  }
  // its words, how and when: saved as he types by the shared keeper (113), one line in its history for each visit
  // Known to the keeper as the app opens, not only on the Edit page, so words typed with no signal go by themselves whenever there is some
  KEEP.kind('diary', { fields: { words: { label: 'What was said or done' }, how: { label: 'How' }, day: { label: 'The day', type: 'fig' }, time: { label: 'The time', type: 'fig' } },
    check: (f, v, a) => { v = v == null ? '' : String(v); const w = DY.clean(a.words == null ? '' : a.words);
      if (f === 'words') return DY.len(v) > DY.MAX ? 'that is too long for one entry (20,000 characters).' : !w && (!('how' in a) || ['note', 'other'].includes(a.how)) ? 'write a few words first.' : '';
      if (f === 'how') return !w && ['note', 'other'].includes(v) ? 'write a few words first.' : '';
      // the day and the time together, whichever he changed: one his records would refuse never goes, so it never holds his words back.
      // a.top: when that entry was written down, kept with it, so it is judged by its own whatever page is open. It can't have happened later
      if (f === 'day' || f === 'time') { const d = f === 'day' ? v : a.day, t = String((f === 'time' ? v : a.time) || ''); if (!DY.okDay(d) || d < '1990-01-01') return f === 'day' ? 'choose the day.' : ''; const top = Math.min(Date.parse(a.top) || Date.now(), Date.now());
        if (d > DY.day(Date.now())) return 'that day is still to come.'; if (d > DY.day(top)) return 'that is after you wrote this down. Write a new entry for it.'; if (!t) return '';
        const at = DY.at(d, t); return !at ? 'check the time.' : DY.clock(at) !== t ? 'the clocks went forward that morning, so that time was skipped.' : Date.parse(at) > Date.now() + 60000 ? 'that time is still to come.' : Date.parse(at) > top + 60000 ? 'that is after you wrote this down. Write a new entry for it.' : ''; }
      return ''; },
    // his records were busy for a moment (a person being joined): tried twice more before he is told
    send: async (id, s) => { let r; for (let i = 0; i < 3; i++) { if (i) await new Promise(x => setTimeout(x, 700)); r = await dyAsk('agent_diary_edit', { p_id: id, p: s.p, p_was: s.was, p_visit: s.visit }); if (!r.error || !/busy, try again/i.test(r.error.message || '')) break; } return r; } });
  async function viewDiaryEdit(id) {
    const here = `diary/${id}/edit`; header('Diary', '', 0); actions(false); main().innerHTML = '<div class="loading">Loading...</div>';
    const e = await dyEntry(id, here); if (!e) return; const back = 'diary/' + (e.corrects || id), only = !!e.met || !!e.corrects;
    if (!e.editable) { const kept = (KEEP.peek('diary', id) || {}).words;
      main().innerHTML = `<div class="view-pad dy-pad" id="dyEditNo"><h1>${e.sealed_at ? 'This entry is sealed' : 'The portal filed this line'}</h1><div class="card note tight"><p class="small" style="margin:0">Its words stay as they are. You can add a correction under them.</p><div class="toolbar">${plink('diary/new?corrects=' + (e.corrects || id), 'Add a correction', 'btn primary')}${plink(back, 'Back to the entry', 'btn ghost')}</div></div>${kept ? dySaidHTML('What you typed here, not saved', kept) : ''}</div>`; return top(); }
    main().innerHTML = `<div class="view-pad dy-pad" id="dyEdit"><div class="p-head dy-top"><h1>${e.corrects ? 'Edit the correction' : 'Edit entry'}</h1>${plink(back, 'Done', 'btn link')}</div>
      <p class="small">It saves as you type. What it said before is kept under the entry.</p>
      <label class="f" for="dyWords">${e.corrects ? 'What is right' : 'What was said or done'}</label><textarea id="dyWords" rows="8" autocapitalize="sentences"></textarea><p class="small dy-hint">Type it, or tap the microphone on your keyboard and talk.</p>
      ${only ? '' : `<label class="f" for="dyHowS">How</label><select id="dyHowS">${DY.HOW.concat(DY.HOW.includes(e.channel) ? [] : [e.channel]).map(k => `<option value="${esc(k)}">${esc(DY.how(k))}</option>`).join('')}</select>
      <div class="row2 dy-when"><div><label class="f" for="dyDay">Day</label><input type="date" id="dyDay" min="1990-01-01" max="${DY.day(e.recorded_at)}"></div><div><label class="f" for="dyTime">Time <span class="opt">(if you know it)</span></label><input type="time" id="dyTime"></div></div>`}
      <div id="dyKeep"></div></div>`;
    const srv = { words: e.words, top: e.recorded_at }, boxes = { words: '#dyWords' }; if (!only) { Object.assign(srv, { how: e.channel, day: DY.day(e.happened_at), time: e.day_only ? '' : DY.clock(e.happened_at) }); Object.assign(boxes, { how: '#dyHowS', day: '#dyDay', time: '#dyTime' }); }
    KEEP.mount({ kind: 'diary', id, name: 'Diary: ' + (e.corrects ? 'a correction' : dyNameOf(e)), path: here, srv, boxes, slot: '#dyKeep' }); top();
  }
  const dyNameOf = e => { const h = DY.head(e, DY.names(e.tags)); return h.how + h.rest; };
  // the entries of one home, once it has sold (or whenever he opens it): the likely ones ticked, his tap seals them
  const DY_SEAL_SAY = o => `${o.stage === 'settled' ? 'It has settled' : 'It has sold'}, and ${o.open === 1 ? '1 entry isn\'t' : `${o.open} entries aren't`} sealed`;
  let DY_TURN = 0;   // each drawing of the page below: a slow one never lands over a newer one, with ticks that aren't his
  async function viewDiarySeal(pid, said, keep) {   // keep, when it is drawn again: { on: the ids he had ticked, seen: each entry as it was shown to him }. Nothing is ticked for him then but what he had ticked and has seen as it now stands
    const here = 'diary/seal/' + pid, turn = ++DY_TURN, gone = () => CUR !== here || turn !== DY_TURN; header('Diary', '', 0); actions(false); main().innerHTML = '<div class="loading">Loading...</div>';
    let L = [], more = true, err = null, before; const seen = new Set();
    const o = await dyAsk('agent_diary_seal_offers', { p_home: pid }), of = (Array.isArray(o.data) ? o.data : [])[0];
    for (let i = 0; i < 5 && more && !err; i++) { const r = await dyAsk('agent_diary_list', { p: Object.assign({ limit: 100, filter: 'open', property: pid }, before ? { before } : {}) }); err = r.error; if (err || !r.data) { err = err || {}; break; }
      const E = r.data.entries || []; E.forEach(e => { if (!seen.has(e.id)) { seen.add(e.id); L.push(e); } }); more = !!r.data.more && E.length > 0; if (more) before = { at: E[E.length - 1].happened_at, id: E[E.length - 1].id }; }
    if (gone()) return;
    if (err) { main().innerHTML = `<div class="view-pad dy-pad" id="dyNoGo"><h1>Seal the diary</h1><div class="card note tight"><p class="small" style="margin:0">${esc(dySaid(err))}</p><div class="toolbar"><button class="btn primary" type="button" id="dyAgain">Try again</button></div></div></div>`; $('#dyAgain').addEventListener('click', () => viewDiarySeal(pid, said, keep)); return top(); }
    const home = (of && of.address) || (L.flatMap(e => e.homes || []).find(h => h.id === pid) || {}).address || '';
    const also = e => (e.homes || []).filter(h => h.id !== pid).map(h => h.address), moved = e => !!keep && keep.seen.has(e.id) && keep.seen.get(e.id) !== e.seen,
      on = new Set(L.filter(e => !dyWaits(e) && (keep ? keep.on.has(e.id) && !moved(e) : !also(e).length)).map(e => e.id));
    main().innerHTML = `<div class="view-pad dy-pad" id="dySealPage" data-nodirty><div class="p-head dy-top"><h1>Seal the diary</h1>${plink('properties/' + pid, 'Close', 'btn link')}</div>${home ? `<p><strong translate="no">${esc(home)}</strong></p>` : ''}
      ${said ? `<div class="card note tight" role="status" id="dySayBox"><p class="small" style="margin:0">${esc(said)}</p></div>` : ''}
      ${!L.length ? '<div class="card okc tight"><p class="small" style="margin:0">Every entry about this home is sealed.</p></div>' : `<p class="small">${of ? DY_SEAL_SAY(of) + '. ' : ''}Tick the ones to seal. ${DY_SEALED}</p>
      <div class="toolbar"><button class="btn link" type="button" id="dyTickAll">Tick all</button><button class="btn link" type="button" id="dyTickNone">Tick none</button></div>
      <section class="card tight" aria-label="Entries not sealed">${L.map(e => { const x = also(e), w = dyWaits(e); return `<label class="dy-tick" data-dyseal="${esc(e.id)}"><span class="dy-tk"><strong translate="no">${esc(dyNameOf(e))}</strong><span class="small">${esc(DY.happened(e))}</span>${e.words ? `<span class="dy-full" translate="no">${esc(e.words)}</span>` : ''}${(e.corrections || []).map(c => `<span class="small">Correction: <span translate="no">${esc(c.words)}</span></span>`).join('')}${x.length ? `<span class="pill lead-pill">Also about ${esc(joinNames(x))}</span>` : ''}${w ? '<span class="pill lead-pill">You have changes here still to save</span>' : moved(e) ? '<span class="pill lead-pill">Changed: read it again</span>' : ''}</span><input type="checkbox" value="${esc(e.id)}"${on.has(e.id) ? ' checked' : ''}${w ? ' disabled' : ''}></label>`; }).join('')}</section>
      <button class="btn primary dy-go" type="button" id="dySealGo"></button>${of && !of.later ? '<div class="toolbar"><button class="btn link" type="button" id="dySealLater">Not now</button></div>' : ''}`}</div>`;
    const g = $('#dySealGo'), C = $$('[data-dyseal] input'), T = C.filter(c => !c.disabled).concat([$('#dyTickAll'), $('#dyTickNone')]); if (!g) return top();
    const say = () => { const n = C.filter(c => c.checked).length; g.textContent = !n ? 'Tick the ones to seal' : n === 1 ? 'Seal 1 entry' : `Seal ${n} entries`; g.disabled = !n; }; say(); C.forEach(c => c.addEventListener('change', say));
    const all = v => { C.forEach(c => { if (!c.disabled) c.checked = v; }); say(); }; $('#dyTickAll').addEventListener('click', () => all(true)); $('#dyTickNone').addEventListener('click', () => all(false));
    g.addEventListener('click', async () => { const P = L.filter(e => C.some(c => c.checked && c.value === e.id)), mine = { on: new Set(P.map(e => e.id)), seen: new Map(L.map(e => [e.id, e.seen])) }; g.disabled = true; T.forEach(c => { c.disabled = true; });   // what goes is what was ticked at the tap
      atBtn(g, 'Sealing...', 'busy');
      const w = await dyStill(P); if (gone()) return; if (w.length) return viewDiarySeal(pid, `Nothing is sealed yet: ${w.length === 1 ? 'one you ticked has' : `${w.length} you ticked have`} changes here still to save. Open this page again once they're saved.`, mine);
      const r = await dyAsk('agent_diary_seal', { p_items: dySealItems(P) }); g.disabled = false; T.forEach(c => { c.disabled = false; });
      if (r.error) return atBtn(g, dySaid(r.error), 'err'); if (gone()) return; const n = +r.data.sealed || 0, x = (r.data.changed || []).length, t = !n ? 'Sealed already.' : n === 1 ? '1 entry sealed.' : `${n} entries sealed.`;
      if (x) return viewDiarySeal(pid, `${n ? t + ' ' : ''}${x === 1 ? 'One changed while this was open, so it wasn\'t sealed. Read it again, then tick it.' : `${x} changed while this was open, so they weren't sealed. Read them again, then tick them.`}`, mine);
      await portalNav('properties/' + pid); toastOnly(t); });
    const l = $('#dySealLater'); if (l) l.addEventListener('click', async () => { l.disabled = true; const r = await dyAsk('agent_diary_seal_later', { p_home: pid }); l.disabled = false; if (r.error) return atBtn(l, dySaid(r.error), 'err'); await portalNav('properties/' + pid); toastOnly(dyLaterSay(of)); });
    top();
  }
  const dyLaterSay = o => 'Left open. ' + (o.stage === 'settled' ? 'You can seal them from the property\'s page.' : 'You\'ll be asked once more when it settles.');
  // its photos: filed ones, and any still on this phone (with Try again when one was refused)
  async function dyFilesDraw(e) {
    const box = $('#dyFiles'); if (!box) return; for (const f of e.files || []) if (!f.id) await dyShot(f.key); if (!box.isConnected) return;
    box.innerHTML = (e.files || []).map((f, i) => { const it = RQ.items.get(f.key), th = it ? rqThumb(it) : '';
      if (f.id) return f.removed ? '<li><span class="small">Photo removed</span></li>' : `<li><button type="button" class="dy-ph" data-dyphoto="${i}" aria-label="Open photo ${i + 1}"><img alt="" ${f.thumb_path ? `data-th="${esc(f.thumb_path)}" data-bk="${RBUCKET}"` : ''}></button></li>`;
      return `<li>${th ? `<img src="${esc(th)}" alt="Photo ${i + 1}">` : ''}<span class="small${it && it.error ? ' rq-err' : ''}">${it ? esc(it.error || (it.state === 'uploading' ? 'Uploading' : it.state === 'saved' ? 'Saved' : 'On this phone, not sent yet')) : 'Still to come from the phone it was taken on'}</span>${it && (it.state === 'failed' || it.error) ? `<button class="btn link" type="button" data-rq-retry="${esc(f.key)}">Try again</button>` : ''}</li>`; }).join('');
    $$('[data-dyphoto]', box).forEach(b => b.addEventListener('click', () => repoOpen({ bucket: RBUCKET, path: e.files[+b.dataset.dyphoto].path })));
    repoThumbs();
  }
  // what he types on an entry's own pages is kept on the phone as he goes; where the browser won't keep it, in this page's memory, and it says so
  const DY_BOX = new Map(), dyGot = k => DY_BOX.get(k) || dyLS.get(k), dyLet = k => { dyLS.del(k); DY_BOX.delete(k); };
  const dyHold = (k, v) => { if (dyLS.put(k, v)) return DY_BOX.delete(k); if (!DY_BOX.size) toastOnly('This browser can\'t keep what you type here, so save it before you close the page.'); DY_BOX.set(k, v); };
  // ── personal: kept apart. Shown only on the entry's own pages, folded; never in a list, a search or the account, and never read by the AI
  const dyPersK = id => `mreDiaryPers:${capMe()}:${id}`;
  function dyPersonalHTML(e) {
    const L = e.personal || [], dr = dyGot(dyPersK(e.id)) || {};
    return `<details class="card tight dy-pers" id="dyPers"${dr.body ? ' open' : ''}><summary>Personal, kept apart${L.length ? ` <span class="small">${L.length}</span>` : ''}</summary><p class="small">Family, health, money worries. Only here: never in the account, the list or the search.</p>
      ${L.map(p => `<div class="dy-qa"><div class="dy-full" translate="no">${esc(p.body)}</div><span class="small">${esc(DY.when(p.at))}</span></div>`).join('')}
      <label class="f" for="dyPersT">Add a personal note</label><textarea id="dyPersT" rows="3">${esc(dr.body || '')}</textarea><div class="toolbar"><button class="btn ghost" type="button" id="dyPersGo">Keep it apart</button></div></details>`;
  }
  function dyPersonalWire(e, redraw) {
    const t = $('#dyPersT'), b = $('#dyPersGo'), k = dyPersK(e.id); if (!t) return; let dr = dyGot(k) || { key: crypto.randomUUID(), body: '' };
    t.addEventListener('input', () => { dr.body = t.value; if (DY.clean(dr.body)) dyHold(k, dr); else dyLet(k); });
    b.addEventListener('click', async () => {
      const w = DY.clean(t.value); if (!w) return atBtn(b, 'Write a few words first.', 'err'); if (DY.len(w) > 10000) return atBtn(b, 'That is too long (10,000 characters at most).', 'err');
      b.disabled = true; atBtn(b, 'Saving...', 'busy'); let r;
      for (let i = 0; i < 2; i++) { r = await dyAsk('agent_diary_personal', { p_id: e.id, p_key: dr.key, p_body: w }); if (r.error || (r.data.personal || []).some(p => p.body === w)) break; dr.key = crypto.randomUUID(); dyHold(k, dr); }   // that key was used for other words, whose answer never came back
      b.disabled = false; if (r.error) return atBtn(b, dySaid(r.error) + ' Your words are still here.', 'err');
      dyLet(k); await redraw(); const p = $('#dyPers'); if (p) p.open = true; toastOnly('Kept apart.');
    });
  }
  // ── Fix the tags, sealed or not; what the tags were is kept
  async function viewDiaryTags(id) {
    const here = `diary/${id}/tags`; header('Diary', '', 0); actions(false); main().innerHTML = '<div class="loading">Loading...</div>';
    const e = await dyEntry(id, here); if (!e) return; const gone = (e.tags || []).filter(t => !okId(t.id)), d = { words: e.words, tags: (e.tags || []).filter(t => okId(t.id)).map(t => ({ kind: t.kind, id: t.id, label: t.label, sub: t.removed ? 'File removed' : '', on: true })) };
    main().innerHTML = `<div class="view-pad dy-pad" id="dyTags" data-nodirty><div class="p-head dy-top"><h1>Fix the tags</h1><button class="btn link" type="button" id="dyBack">Back</button></div><p class="small">Who and where can be put right, sealed or not.</p><div id="dyPick"></div>
      ${gone.length ? `<p class="small">${gone.map(dyTagHTML).join(', ')} stays: it is part of the history.</p>` : ''}<button class="btn primary dy-go" type="button" id="dyTagSave">Save the tags</button></div>`;
    dyPicker($('#dyPick'), d, () => { }); $('#dyBack').addEventListener('click', () => portalNav('diary/' + id));
    const b = $('#dyTagSave'); b.addEventListener('click', async () => { b.disabled = true; atBtn(b, 'Saving...', 'busy');
      const r = await dyAsk('agent_diary_tags', { p_id: id, p_tags: d.tags.filter(t => t.on).map(t => ({ kind: t.kind, id: t.id })) }); b.disabled = false;
      if (r.error) return atBtn(b, dySaid(r.error), 'err'); await portalNav('diary/' + id); toastOnly('Tags saved.'); });
    top();
  }
  // ── A few gaps: questions about what he didn't cover. Every one can be skipped, and his answers are his own words
  const dyGapK = id => `mreDiaryGaps:${capMe()}:${id}`;
  async function dyAI(mode, id) { let r; try { r = await sb.functions.invoke('doc-prefill', { body: { mode, entry_id: id } }); } catch (x) { r = { error: x }; } const o = await fnJson(r.data, r.error); return o && typeof o === 'object' ? o : { ok: false, message: netErr(r.error) || !r.error ? 'The AI needs signal. Your words are safe. Try again when you have it.' : 'The AI didn\'t answer this time. Your words are safe. Try again in a minute.' }; }
  async function viewDiaryGaps(id) {
    const here = `diary/${id}/gaps`, auto = DY_AUTO === id; DY_AUTO = null; header('Diary', '', 0); actions(false);
    main().innerHTML = `<div class="view-pad dy-pad" id="dyGapWait"><h1>A few gaps</h1><p class="small" role="status">Your words are saved. Reading them for anything not covered...</p><div class="toolbar"><button class="btn ghost" type="button" id="dyGapOut">Leave it there</button></div></div>`;
    const out = m => { if (m) DY_SAY[id] = m; try { history.replaceState({ portal: 'diary/' + id }, '', PORTAL_BASE + 'diary/' + id); } catch (_) { } return portalOpen('diary/' + id); };
    $('#dyGapOut').addEventListener('click', () => out(auto ? 'Saved.' : ''));
    const k = dyGapK(id); let g = dyGot(k);
    if (!g || !Array.isArray(g.items) || !g.items.length) {
      const r = await dyAI('diary_questions', id); if (CUR !== here || !$('#dyGapWait')) return;
      const qs = (r.ok && Array.isArray(r.questions) ? r.questions : []).map(q => String((q && q.question) || q || '').trim()).filter(q => q && DY.len(q) <= 400).slice(0, 20);
      if (!qs.length) return out(r.ok ? (auto ? 'Saved. ' : '') + 'Nothing stood out as missing.' : (auto ? 'Saved. ' : '') + (r.message || r.error || 'The AI didn\'t answer this time. Your words are safe.'));
      g = { batch: crypto.randomUUID(), items: qs.map(q => ({ q, a: '', skip: false })) };
    }
    const keep = () => dyHold(k, g);
    const draw = () => {
      main().innerHTML = `<div class="view-pad dy-pad" id="dyGaps" data-nodirty><div class="p-head dy-top"><h1>A few gaps</h1><button class="btn link" type="button" id="dySkipAll">Skip all</button></div><p>Your words are saved. These weren't covered:</p>
        ${g.items.map((x, i) => `<section class="card tight dy-gap" data-dygap="${i}"><label class="f" for="dyA${i}">${esc(x.q)}</label>${x.skip ? `<p class="small">Skipped. <button class="btn link" type="button" data-dyunskip="${i}">Answer it</button></p>` : `<textarea id="dyA${i}" rows="2" autocapitalize="sentences" placeholder="Type or talk">${esc(x.a)}</textarea><button class="btn link" type="button" data-dyskip="${i}">Skip this one</button>`}</section>`).join('')}
        <p class="small">Answers are saved in your words.</p><button class="btn primary dy-go" type="button" id="dyDone">Done</button></div>`;
      $$('textarea', main()).forEach(t => t.addEventListener('input', () => { g.items[+t.id.slice(3)].a = t.value; keep(); }));
      $$('[data-dyskip]').forEach(b => b.addEventListener('click', () => { g.items[+b.dataset.dyskip].skip = true; keep(); draw(); const u = $(`[data-dyunskip="${b.dataset.dyskip}"]`); if (u) u.focus(); }));
      $$('[data-dyunskip]').forEach(b => b.addEventListener('click', () => { g.items[+b.dataset.dyunskip].skip = false; keep(); draw(); const u = $('#dyA' + b.dataset.dyunskip); if (u) u.focus(); }));
      const send = async (b, all) => {
        const val = x => all || x.skip ? '' : DY.clean(x.a), long = g.items.find(x => DY.len(val(x)) > 5000); if (long) return atBtn(b, 'One answer is too long (5,000 characters at most).', 'err');
        b.disabled = true; atBtn(b, 'Saving...', 'busy'); let items = g.items.map(x => ({ question: x.q, answer: val(x) })), r;
        for (let i = 0; i < 2 && items.length; i++) { r = await dyAsk('agent_diary_answer', { p_id: id, p_batch: g.batch, p_items: items }); if (r.error) break;
          items = items.filter(x => x.answer && !(r.data.answers || []).some(a => a.question === x.question && a.answer === x.answer)); if (items.length) { g.batch = crypto.randomUUID(); keep(); } }   // sent once already, then added to: only what is missing goes again
        b.disabled = false; if (r.error) return atBtn(b, dySaid(r.error) + ' Your answers are still here.', 'err');
        dyLet(k); out(all || g.items.every(x => !val(x)) ? 'Skipped. Your words stand as they are.' : 'Your answers are saved in your words.');
      };
      $('#dyDone').addEventListener('click', ev => send(ev.currentTarget));
      $('#dySkipAll').addEventListener('click', ev => { if (g.items.some(x => DY.clean(x.a)) && !window.confirm('Skip them all? What you typed on this page isn\'t kept.')) return; send(ev.currentTarget, true); });
    };
    draw(); top();
  }
  // ── the account: his words, tidied. It counts only once he approves it
  const dyAccK = id => `mreDiaryAcc:${capMe()}:${id}`;
  async function dyWriteUp(b, id) {
    b.disabled = true; atBtn(b, 'Writing it up. It can take half a minute...', 'busy'); const at = CUR, r = await dyAI('diary_account', id); b.disabled = false; if (CUR !== at) return;
    if (!r.ok) return atBtn(b, r.message || r.error || 'The AI didn\'t answer this time. Your words are safe. Try again in a minute.', 'err');
    if (CUR === `diary/${id}/account`) return viewDiaryAccount(id); return portalNav(`diary/${id}/account`);
  }
  const dyGapText = g => { const t = String((g && (g.text || g.what)) || g || '').trim().replace(/\.$/, ''); return /\bnot (recorded|noted|mentioned|said|covered)\b/i.test(t) ? t : 'Not recorded: ' + t; };
  const dyBy = v => v.made_by === 'tim' ? 'Your own version' : 'Tidied from your words only';
  async function viewDiaryAccount(id, edit) {
    const here = `diary/${id}/account`; header('Diary', '', 0); actions(false); if (!edit) main().innerHTML = '<div class="loading">Loading...</div>';
    const e = await dyEntry(id, here); if (!e) return; const V = e.versions || [], v = V[0], k = dyAccK(id); let dr = dyGot(k); if (dr && !DY.clean(dr.body)) dr = null;
    const ans = (e.answers || []).filter(a => a.answer), open = !!v && (edit || !!dr), moved = open && dr && dr.from !== v.id;
    main().innerHTML = `<div class="view-pad dy-pad" id="dyAcc" data-nodirty><div class="p-head dy-top"><h1>${v && v.approved_at ? 'The account' : 'Check this account'}</h1>${v ? `<span class="pill ${v.approved_at ? 'okp' : 'lead-pill'}">${v.approved_at ? 'Approved' : 'Not approved'}</span>` : ''}</div>
      ${v ? `${v.stale ? `<div class="card warnc tight" id="dyStale"><p class="small" style="margin:0">${v.approved_at ? 'You have added to this entry, or changed it, since you approved this.' : 'You have added to this entry, or changed it, since this was written, so it can\'t be approved as it is.'} Write it up again, edit it, or if it still stands, say so.</p><div class="toolbar"><button class="btn ghost" type="button" id="dyStands">It still stands</button></div></div>` : ''}
      ${open ? `<section class="card tight" id="dyEditBox">${moved ? '<p class="small" id="dyMoved">There is a newer version than the one you were editing. Yours is still here, and the newer one is below.</p>' : ''}<label class="f" for="dyBody">Your version</label><textarea id="dyBody" rows="10">${esc(dr ? dr.body : v.body)}</textarea><div class="toolbar"><button class="btn primary" type="button" id="dyEditSave">Save my version</button><button class="btn link" type="button" id="dyEditNo">Leave it as it was</button></div></section>` : ''}
      ${!open || moved ? `<section class="card tight" id="dyBodyBox"><p class="small">${dyBy(v)}</p><div class="dy-full" translate="no">${esc(v.body)}</div>${(v.gaps || []).map(g => `<span class="pill lead-pill dy-gappill">${esc(dyGapText(g))}</span>`).join('')}</section>` : ''}
      ${(v.flags || []).length ? `<section class="card warnc tight" id="dyFlags"><h2>Check against your words</h2><ul>${v.flags.map(f => `<li>${esc(String((f && f.text) || f || ''))}</li>`).join('')}</ul></section>` : ''}` : '<div class="card note tight"><p class="small" style="margin:0">Nothing written up yet. The AI tidies your own words and adds nothing. It counts only once you approve it.</p></div>'}
      ${v && !v.approved_at ? '<p class="small" id="dyReadBoth">Read it beside your words before you approve it. The AI can muddle who said what, and not every slip can be spotted for you.</p>' : ''}
      ${dySaidHTML(dyWhose(e) + (e.sealed_at ? ', sealed' : ''), e.words)}
      ${ans.map(a => dySaidHTML(esc(a.question), a.answer)).join('')}${(e.corrections || []).map(c => dySaidHTML('Correction added ' + esc(DY.when(c.recorded_at)), c.words)).join('')}
      ${open ? '' : `<div class="dy-two">${v ? '<button class="btn ghost" type="button" id="dyEdit">Edit</button>' : ''}${!v || v.stale ? `<button class="btn primary" type="button" id="dyWrite" data-busy="Writing it up...">${v ? 'Write it up again' : 'Write it up'}</button>` : v.approved_at ? '' : '<button class="btn primary" type="button" id="dyApprove">Approve</button>'}</div>`}
      ${v && !v.stale && !open ? '<div class="toolbar"><button class="btn link" type="button" id="dyWrite" data-busy="Writing it up...">Write it up again</button></div>' : ''}
      ${dyPersonalHTML(e).replace('Only here: never in the account, the list or the search.', 'Not mentioned in the account above.')}
      ${V.length > 1 ? `<details class="card tight" id="dyOld"><summary>Earlier versions <span class="small">${V.length - 1}</span></summary>${V.slice(1).map(x => `<div class="dy-qa"><span class="small">Version ${esc(x.version)}, ${x.made_by === 'tim' ? 'yours' : 'the AI\'s'}, ${esc(DY.when(x.made_at))}${x.approved_at ? ', approved ' + esc(DY.when(x.approved_at)) : ', not approved'}</span><div class="dy-full" translate="no">${esc(x.body)}</div></div>`).join('')}</details>` : ''}</div>`;
    const w = $('#dyWrite'); if (w) w.addEventListener('click', () => dyWriteUp(w, id));
    const ed = $('#dyEdit'); if (ed) ed.addEventListener('click', async () => { await viewDiaryAccount(id, true); const t = $('#dyBody'); if (t) t.focus(); });
    // what the entry held when he began this version: words that come in while he writes leave it out of date, never looking covered
    const basis = () => dr && dr.from === v.id && dr.basis || e.basis, stands = $('#dyStands');
    if (stands) stands.addEventListener('click', async () => { stands.disabled = true; atBtn(stands, 'Saving...', 'busy'); const r = await dyAsk('agent_diary_account_edit', { p_id: id, p_from: v.id, p_body: v.body, p_basis: e.basis }); stands.disabled = false;
      if (r.error) return atBtn(stands, dySaid(r.error), 'err'); await viewDiaryAccount(id); toastOnly('Kept as it was. Approve it when you are ready.'); });
    const t = $('#dyBody'); if (t) { const was = v.body; t.addEventListener('input', () => { if (t.value === was) dyLet(k); else dyHold(k, { from: v.id, basis: basis(), body: t.value }); });
      $('#dyEditNo').addEventListener('click', () => { if (t.value !== was && !window.confirm('Leave it as it was? What you changed isn\'t kept.')) return; dyLet(k); viewDiaryAccount(id); });
      $('#dyEditSave').addEventListener('click', async ev => { const b = ev.currentTarget, x = DY.clean(t.value); if (!x) return atBtn(b, 'Write a few words first.', 'err'); if (DY.len(x) > DY.MAX) return atBtn(b, 'That is too long (20,000 characters at most).', 'err');
        if (x.replace(/^[ \n\t]+|[ \n\t]+$/g, '') === v.body) return atBtn(b, 'Nothing has changed yet.', 'err');
        b.disabled = true; atBtn(b, 'Saving...', 'busy'); const r = await dyAsk('agent_diary_account_edit', { p_id: id, p_from: v.id, p_body: x, p_basis: basis() }); b.disabled = false;
        if (r.error && /newer version/i.test(r.error.message || '')) { dyHold(k, { from: v.id, basis: basis(), body: t.value }); return viewDiaryAccount(id, true); }
        if (r.error) return atBtn(b, dySaid(r.error) + ' Your version is still here.', 'err'); dyLet(k); await viewDiaryAccount(id); toastOnly('Your version is saved. Approve it when it is right.'); }); }
    const a = $('#dyApprove'); if (a) a.addEventListener('click', async () => { a.disabled = true; atBtn(a, 'Approving...', 'busy'); const r = await dyAsk('agent_diary_account_approve', { p_account: v.id }); a.disabled = false;
      if (r.error) { if (/newer version|added to this entry|changed it/i.test(r.error.message || '')) { await viewDiaryAccount(id); toastOnly(r.error.message + '.'); return; } return atBtn(a, dySaid(r.error), 'err'); } await viewDiaryAccount(id); toastOnly('Approved.'); });
    dyPersonalWire(e, () => viewDiaryAccount(id)); if (!edit) top();
  }

  // ── the Diary on a person's, a lead's and a property's page, where Touches were. One read for each (agent_diary_list), so nothing shows twice
  const DYB = { key: null, o: null };
  async function dyRead(filters) {
    const rs = await Promise.all(filters.map(f => dyAsk('agent_diary_list', { p: Object.assign({ limit: 100 }, f) }))), M = new Map();
    rs.forEach(r => ((r.data || {}).entries || []).forEach(e => M.set(e.id, e)));
    return { err: (rs.find(r => r.error) || {}).error || null, more: rs.some(r => r.data && r.data.more), entries: [...M.values()].sort((a, b) => Date.parse(b.happened_at) - Date.parse(a.happened_at) || (a.id < b.id ? 1 : -1)) };
  }
  // o: { key 'person:<id>', filters, visits, vo (leadTouchesHTML's options), all (every name shown: a lead page) }
  function dyListHTML(o) {
    const D = o.res || { entries: [] }, me = o.key.slice(o.key.indexOf(':') + 1);
    const line = e => { const T = (e.tags || []).filter(t => t.id !== me && !(o.known || []).includes(t.id)),   // known: what the page is about already says
       h = o.all ? dyHeadHTML(e, T) : `<strong>${esc(e.corrects ? 'Correction' : DY.kind(e))}</strong>`, others = o.all ? [] : T.filter(t => t.kind === 'person').map(dyLbl), pl = dyWhere(e, T);
      return `<li data-dy="${esc(e.id)}">${plink('diary/' + e.id, h, 'dy-row')}<span class="small">, ${esc(o.known ? DY.dayText(DY.day(e.happened_at)) : DY.happened(e))}${others.length ? `, with <span translate="no">${esc(joinNames(others))}</span>` : ''}</span>${e.met && e.words === DY.kind(e) ? '' : dyWordsHTML(e.words)}${dyMetHTML(e)}${pl.length ? `<span class="small" translate="no">${esc(pl.join(', '))}</span>` : ''}${e.to_approve ? '<span class="pill lead-pill">Account to approve</span>' : e.approved_at ? e.approved_stale ? '<span class="pill lead-pill">Account approved, changed since</span>' : '<span class="pill okp">Account approved</span>' : ''}${e.sealed_at && !e.to_seal ? '<span class="pill">Sealed</span>' : ''}${e.pre_diary ? '<span class="pill">From before the diary</span>' : ''}</li>`; };
    const fail = !D.err ? '' : `<p class="small" data-dyfail>${netErr(D.err) ? 'The diary needs signal to show.' : 'The diary didn\'t load.'} <button class="btn link" type="button" data-dyreload>Try again</button></p>`;
    if (!o.res) return '<p class="small" role="status">Loading...</p>'; if (fail && !D.entries.length && !(o.visits || []).length) return fail;
    const of = D.offer; return fail + (of ? `<div class="card note tight" data-dyoffer><p class="small" style="margin:0">${DY_SEAL_SAY(of)}.</p><div class="toolbar">${plink('diary/seal/' + of.id, 'Choose what to seal', 'btn ghost')}</div></div>` : '') + leadTouchesHTML(D.entries.map(e => ({ at: e.happened_at, h: line(e) })), o.visits || [], o.vo) + (D.more ? `<p class="small"><button class="btn link" type="button" data-dyolder>Older entries are in the Diary</button></p>` : '');
  }
  function dyBlockDraw() { const el = $('[data-dyblock]'), o = DYB.o; if (!el || !o || el.dataset.dyblock !== o.key) return; el.innerHTML = dyListHTML(o); if (o.drawn) o.drawn(o.res);
    $$('[data-dyreload]', el).forEach(b => b.addEventListener('click', dyBlockLoad)); $$('[data-dyolder]', el).forEach(b => b.addEventListener('click', () => { DYL.filter = ''; DYL.q = o.label || ''; portalNav('diary'); })); }
  async function dyBlockLoad() { const o = DYB.o; if (!o) return; const [r, f] = await Promise.all([dyRead(o.filters), o.home ? dyAsk('agent_diary_seal_offers', { p_home: o.home }) : null]); if (DYB.o !== o) return; if (o.keep) r.entries = r.entries.filter(o.keep); r.offer = f && Array.isArray(f.data) ? f.data[0] || null : null; o.res = r; dyBlockDraw(); }
  function dyBlockSet(o) { DYB.o = o; DYB.key = o.key; dyBlockDraw(); dyPaint(); }
  // the one-tap chips. Each is an entry with no words needed; it is kept on the phone first, so a tap works with no signal
  const DY_TAPS = [['call', 'Call'], ['letter', 'Letter'], ['door_knock', 'Door knock'], ['sms', 'Text']];
  const dyTapsHTML = () => `<div class="chip-row ld-touch dy-taps">${DY_TAPS.map(([k, t]) => `<button class="chip" type="button" data-dytap="${k}">${t}</button>`).join('')}<button class="chip dy-write" type="button" data-dynote>Write a note</button></div>`;
  const DY_TAPPED = new Map();
  // tapped by mistake (Tim, 28 December 2026): Undo under the chips themselves, for as long as that page stays as it was drawn. After that, Delete on the entry
  function dyJust(e, nm, sent, chips, again) {
    $$('[data-dyjust]').forEach(x => x.remove()); const row = $(chips), on = CUR; if (!row || !e || !e.deletable) return;
    row.insertAdjacentHTML('afterend', `<div class="toolbar" data-dyjust><span class="small">${esc(nm)} logged.</span><button class="btn link" type="button" data-dyundo>Undo</button></div>`);
    const b = $('[data-dyundo]'); b.addEventListener('click', async () => { b.disabled = true; atBtn(b, 'Taking it off...', 'busy'); const r = await dyDelete(e); if (!b.isConnected || CUR !== on) return; b.disabled = false;
      if (r.err) return atBtn(b, r.err, 'err'); if (r.changed) return portalNav('diary/' + e.id);   // changed since, on another device: he reads it first
      $$('[data-dyjust]').forEach(x => x.remove()); again(); await sent(nm + ' taken off.');
      const t = $('#ldPage #ldTouchSum'); if (e.words && t && !t.value && CUR === on) { t.value = e.words; t.dispatchEvent(new Event('input', { bubbles: true })); } });   // a line he had typed for it is back in its box
  }
  // ctx { source, tags, words, clear(), sent(name) }
  async function dyTap(b, ch, ctx) {
    const k = CUR + '|' + ch, now = Date.now(); if (now - (DY_TAPPED.get(k) || 0) < 2000) return; const w = DY.clean(ctx.words || ''), nm = b.textContent.trim();
    if (!w && ['note', 'other'].includes(ch)) return atBtn(b, 'Write a few words first.', 'err'); if (DY.len(w) > DY.MAX) return atBtn(b, 'That is too long for one entry.', 'err');
    DY_TAPPED.set(k, now); b.disabled = true; atBtn(b, 'Logging...', 'busy'); const at = new Date(now).toISOString(), here = CUR, chips = b.closest('.dy-taps') ? '.dy-taps' : '#ldPage .ld-touch';
    const c = await dyQueue({ client_key: crypto.randomUUID(), channel: ch, words: w, source: ctx.source, at, at_clock: true, phone_at: at, tags: ctx.tags.map(t => ({ kind: t.kind, id: t.id, label: t.label || '' })), files: [] }, ctx.tags, []);
    if (!c.memOnly && ctx.clear) ctx.clear();
    const r = await dySendNow(c); if (c.memOnly && !r.id) CAP.mem.delete(c.key); else if (c.memOnly && ctx.clear) ctx.clear();
    DY_TAPPED.set(k, Date.now()); if (CUR !== here) return; b.disabled = false;
    if (r.id) { atBtn(b, nm + ' logged.', 'ok'); await ctx.sent(nm + ' logged.'); if (CUR === here) dyJust(r.entry, nm, ctx.sent, chips, () => DY_TAPPED.delete(k)); return; }
    if (c.memOnly) return atBtn(b, (r.refused || 'Not logged. This browser can\'t keep it without signal.') + ' Try again when you have signal.', 'err');
    atBtn(b, r.refused ? 'It didn\'t save. The reason is with it below.' : 'Kept on this phone. It sends by itself when you have signal.', r.refused ? 'err' : 'ok');
  }
  // "Write a note" from a page: who or where he came from is ticked already
  function dyNoteFrom(kind, id, tags, words, took) { DY_SEED = { origin: `${kind}:${id}`, tags, words, took }; const s = DY_SEED; Promise.resolve(portalNav(`diary/new?${kind}=${id}`)).then(() => { if (DY_SEED === s) DY_SEED = null; }); }   // he may choose to stay: then it is not kept for later
  // 105: a home's Diary, on its one page, whether it is a file or not: what is about it, its goals, and the people on those goals (written once on a
  // person, shown on their home; the property's own read has its goals' and offers'). An entry of a person's that names another place and not this one, or another goal, stays off it. goals: homeGoals
  function dyHomeSet(pid, label, goals, o) {
    const L = (goals || []).filter(g => okId(g.id)), ids = new Set(L.map(g => g.id)), who = [...new Set(L.flatMap(g => (g.people || []).map(x => x.contact_id || x.id)).filter(okId))];
    const other = e => { const T = e.tags || [], has = (k, f) => T.some(t => t.kind === k && f(t.id)); return !has('property', x => x === pid) && !has('lead', x => ids.has(x)) && (has('property', () => true) || has('lead', () => true)); };
    dyBlockSet(Object.assign({ key: 'property:' + pid, home: pid, label: label || '', all: true, vo: { who: true }, visits: [], filters: [{ property: pid }].concat(who.map(x => ({ person: x }))), keep: e => !other(e) }, o));
    dyBlockLoad();
  }
  function dyPageWire(kind, id, tags, redraw) {
    $$('[data-dytap]').forEach(b => b.addEventListener('click', () => dyTap(b, b.dataset.dytap, { source: kind, tags, words: '', sent: redraw })));
    $$('[data-dynote]').filter(b => !b.closest('#ldPage')).forEach(b => b.addEventListener('click', () => dyNoteFrom(kind, id, tags)));   // 105: an open goal's own says which goal it is about
  }
  // a page that couldn't reach his records still lets him write: who or where, from its address
  const dyCtx = path => { const m = /^(people|properties|leads)\/([A-Za-z0-9_-]{1,64})(?:\/|$)/.exec(path || ''); return m && m[2] !== 'new' ? `?${{ people: 'person', properties: 'property', leads: 'lead' }[m[1]]}=${m[2]}` : ''; };
  function dyMissing() { const m = $('#pMissing'); if (!m || m.querySelector('[data-dymiss]') || navigator.onLine !== false && !OFF.on) return; m.insertAdjacentHTML('beforeend', `<p class="small" data-dymiss>You can still write a note. It waits on this phone and sends when the signal returns.</p><div class="toolbar">${plink('diary/new' + dyCtx(CUR), 'Write a note', 'btn ghost')}</div>`); }
  // Home's Needs you: accounts to approve (one line), a sold home's diary to seal, the diary's next steps due today or earlier, and an entry that didn't save
  async function dyNeeds() {
    const [a, s, z] = await Promise.all([dyAsk('agent_diary_list', { p: { limit: 1, filter: 'to_approve' } }), dyAsk('agent_diary_steps'), dyAsk('agent_diary_seal_offers', {})]), out = [], n = +((a.data || {}).to_approve) || 0, today = DY.day(Date.now());
    if (n) out.push({ what: n === 1 ? '1 diary account to approve' : `${n} diary accounts to approve`, where: '', sub: 'Tidied from your words. Nothing counts until you approve it', go: () => { DYL.filter = 'to_approve'; DYL.q = ''; portalNav('diary'); } });
    (Array.isArray(s.data) ? s.data : []).filter(x => DY.day(x.due_at) <= today).forEach(x => out.push({ what: x.title, where: (x.tags || []).map(dyLbl).join(', '), sub: 'Diary, ' + (DY.day(x.due_at) < today ? 'was due ' : 'due ') + shortDay(x.due_at), diaryStep: x.id,
      go: () => portalNav('diary/' + x.entry_id), done: async () => { await must(sb.rpc('agent_diary_step_done', { p_task: x.id })); } }));
    (Array.isArray(z.data) ? z.data : []).forEach(x => out.push({ what: 'Seal this home\'s diary?', where: x.address || '', sub: DY_SEAL_SAY(x), diarySeal: x.id, goText: 'Choose', go: () => portalNav('diary/seal/' + x.id),
      acts: [{ label: 'Not now', said: dyLaterSay(x), run: async () => { await must(sb.rpc('agent_diary_seal_later', { p_home: x.id })); } }] }));   // 116: offered once it has sold, never done by itself
    return out;
  }

