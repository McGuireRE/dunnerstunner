// The top of a person's or a property's page (106; Tim, 25 December 2026, 2:38pm: a circle picture beside the name and a header the full width
// of the page, "in the same manner as the appraisal header. Make it image and video compatible"). What shows is decided by the database
// (agent_profile_pics), never here: this draws it, plays it, and is where Tim picks another. The header is drawn by the appraisal's own engine
// (APPR.heroPreview), with its focus, zoom, brightness, still and credit. Nothing here is ever on a client's page.
//   const PF = window.PROFILE(H)
//     .headHTML({ kind: 'person' | 'home', id, name, sub })   the header, the circle with initials, the name and Pictures. sub: HTML under the name
//     .mount({ kind, id, name, changed })                     reads the two pictures and draws them in; wires the picker. Never waited on. changed(pics): he picked another
//     .again()                                                the pictures read again, when one was picked elsewhere on the page
//     .circles()                                              every circle at once, for the tiles: { people: Map, homes: Map } or null
// H: { $, $$, esc, sb, atBtn, toast, netErr, links(list) -> Map(path -> url), clips(ids), clipList(), play(root), still(file), add(files, ctx), settled(items), upload(path, blob, mime, bucket) }
(function () {
  'use strict';
  const DOCS = 'property-files', VIDEO = 'profile-video', CLIPS = 'header-library', MAX = 50 * 1024 * 1024;
  const EXT = { 'video/mp4': 'mp4', 'video/webm': 'webm', 'video/quicktime': 'mov' };
  const LOOK = [['x', 'Left and right', 0, 100, 1, 50], ['y', 'Up and down', 0, 100, 1, 50], ['zoom', 'Closer', 1, 3, 0.05, 1], ['bright', 'Brightness', 0.5, 1.5, 0.05, 1]];
  const CAM = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 8h3l1.5-2h7L17 8h3v11H4z"/><circle cx="12" cy="13.5" r="3.5"/></svg>';

  window.PROFILE = function (H) {
    const { $, $$, esc, sb, atBtn, toast, netErr } = H;
    const HOUSE = '<svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 11 12 4l8 7v9H4z"/><path d="M10 20v-5h4v5"/></svg>';
    const calm = () => !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
    const blank = o => o.kind === 'home' ? HOUSE : esc(window.TILES.initials(o.name) || '?');
    const args = o => ({ p_contact: o.kind === 'person' ? o.id : null, p_property: o.kind === 'home' ? o.id : null });
    const read = async (name, a) => { try { const { data, error } = await sb.rpc(name, a); return error ? null : data; } catch (_) { return null; } };

    function headHTML(o) {
      return `<header class="pf-head" data-pf-head data-kind="${o.kind}" data-id="${esc(o.id)}"><div class="pf-hbg" data-pf-bg></div>
        <div class="pf-hin"><button class="pf-circle" type="button" data-pf-circle aria-label="Change ${o.kind === 'home' ? 'its' : 'their'} pictures" aria-controls="pfPics">${blank(o)}</button>
          <div class="pf-ht"><h1 data-pf-name translate="no">${esc(o.name || (o.kind === 'home' ? 'No address yet' : 'Name not known'))}</h1>${o.sub ? `<p class="pf-hs">${o.sub}</p>` : ''}</div></div>
        <div class="pf-hb no-print"><button type="button" data-pf-pause hidden>Pause</button><button type="button" data-pf-pictures aria-expanded="false" aria-controls="pfPics" hidden>${CAM} Pictures</button></div></header>
        <div id="pfPics" class="card tight pf-pics no-print" hidden></div>`;
    }

    // one picture as the appraisal's engine draws it. U: links by path
    function mediaHTML(j, U) {
      if (!j) return ''; const video = !!(j.clip || j.video), url = U.get(j.clip || !j.video ? j.path : j.video), still = U.get(j.clip ? j.still : j.path) || ''; if (!url && !still) return '';
      const num = (v, d) => typeof v === 'number' ? v : d, moving = video && !!url && !calm();
      const sec = { src: 'asset', asset: 'x', kind: moving ? 'video' : 'image', credit: j.credit ? (video ? 'Video: ' : 'Photo: ') + j.credit : '', focus: { x: num(j.x, 50), y: num(j.y, 50) }, zoom: num(j.zoom, 1), bright: num(j.bright, 1) };
      return moving || still || !video ? window.APPR.heroPreview(sec, { assets: { x: { url: moving ? url : still || url, still, mime: j.video_mime || '', bytes: j.video_bytes } } }) : '';
    }
    const paths = j => !j ? [] : j.clip ? [{ b: CLIPS, p: j.path }, j.still && { b: CLIPS, p: j.still }] : [{ b: DOCS, p: j.path }, j.video && { b: VIDEO, p: j.video }];
    // the store may refuse one of several links asked for together; then each is asked for alone, so one lost file never blanks the rest
    async function linksOf(list) { const want = list.filter(x => x && x.p), U = new Map(); if (!want.length) return U;
      const by = new Map(); want.forEach(x => { if (!by.has(x.b)) by.set(x.b, []); by.get(x.b).push(x); });
      await Promise.all([...by.values()].map(async part => { try { (await H.links(part)).forEach((u, p) => U.set(p, u)); } catch (_) { await Promise.all(part.map(async x => { try { (await H.links([x])).forEach((u, p) => U.set(p, u)); } catch (_) { } })); } }));
      return U; }

    let WATCH = null;   // the page's one watcher: off screen, or the page put away, and nothing plays
    function wirePlay(head) {
      const vids = $$('video', head), b = $('[data-pf-pause]', head); if (WATCH) { WATCH(); WATCH = null; }
      b.hidden = !vids.length; if (!vids.length) return; H.play(head);
      let held = false, seen = true; const go = () => { if (!head.isConnected) return; const on = !held && seen && !document.hidden; vids.forEach(v => { if (!v.isConnected) return; if (on) { delete v.dataset.held; const r = v.play(); if (r && r.catch) r.catch(() => { }); } else { v.dataset.held = '1'; v.pause(); } }); };
      b.textContent = 'Pause'; b.onclick = () => { held = !held; b.textContent = held ? 'Play' : 'Pause'; go(); };
      // one that can't be played here (an iPhone's MOV on some computers) shows its still instead, never a black box
      vids.forEach(v => { const src = $('source', v), off = () => { const f = v.closest('.apv-hero'), s = f && $('.apv-hero-still', f); v.remove(); if (s) s.className = 'apv-hero-m'; if (f) f.classList.remove('vid'); if (!$$('video', head).length) b.hidden = true; }; if (src) src.addEventListener('error', off); v.addEventListener('error', off); });
      const io = 'IntersectionObserver' in window ? new IntersectionObserver(es => { seen = es[es.length - 1].isIntersecting; go(); }) : null; if (io) io.observe(head);
      document.addEventListener('visibilitychange', go); WATCH = () => { if (io) io.disconnect(); document.removeEventListener('visibilitychange', go); };
    }

    // what shows now, in place
    function paint(o, S) {
      const head = $('[data-pf-head]'); if (!head || head.dataset.id !== o.id) return;
      const c = $('[data-pf-circle]', head), cm = mediaHTML(S.pics.circle, S.U), hm = mediaHTML(S.pics.header, S.U);
      c.innerHTML = cm || blank(o); c.classList.toggle('has', !!cm); $('[data-pf-bg]', head).innerHTML = hm; head.classList.toggle('has', !!hm);
      wirePlay(head);
    }

    let SEQ = 0, KEPT = null, LAST = null, OFF = null;   // KEPT: the pictures last read, so a page drawn again after a save never blinks to its plain band
    async function mount(o) {
      const my = ++SEQ, head = $('[data-pf-head]'), here = () => my === SEQ && !!head && head.isConnected; if (!head) return; LAST = o; if (OFF) OFF.abort(); OFF = new AbortController(); const once = { signal: OFF.signal };
      if (KEPT && KEPT.id === o.id && Date.now() - KEPT.at < 600000) paint(o, KEPT.S);
      const pics = await read('agent_profile_pics', args(o)); if (!pics || !here()) return;   // a database without 106: the name, on its plain band
      const S = { pics, U: await linksOf(paths(pics.circle).concat(paths(pics.header))) }; if (!here()) return;
      const sig = JSON.stringify([pics.circle, pics.header]); if (!KEPT || KEPT.id !== o.id || KEPT.sig !== sig || Date.now() - KEPT.at >= 600000) { KEPT = { id: o.id, S, sig, at: Date.now() }; paint(o, S); } else KEPT.S.pics.none = pics.none;
      const btn = $('[data-pf-pictures]', head), box = $('#pfPics'); btn.hidden = false; let slot = 'header', opts = null, wait = null;
      const take = async p => { S.pics = Object.assign({}, S.pics, p); const U = await linksOf(paths(S.pics.circle).concat(paths(S.pics.header))); if (!here()) return; U.forEach((u, k) => S.U.set(k, u)); paint(o, S); if (!box.hidden) draw(); KEPT = { id: o.id, S: { pics: Object.assign({}, S.pics), U: S.U }, sig: JSON.stringify([S.pics.circle, S.pics.header]), at: Date.now() }; if (o.changed) o.changed(S.pics); };
      const save = async (b, p, said) => { if (b) atBtn(b, 'Saving...', 'busy'); let r; try { r = await sb.rpc('agent_profile_picture', Object.assign(args(o), { p_slot: slot, p })); } catch (e) { r = { error: e }; }
        if (!here()) return false; if (r.error || !r.data) { const say = netErr(r.error) ? 'Not saved. Check you have signal, then try again.' : (r.error && r.error.message) || 'Not saved. Try again.'; if (b && b.isConnected) atBtn(b, say, 'err'); else toast(say, 'err'); return false; }
        S.pics.none = Object.assign({}, S.pics.none, { [slot]: p.none === true }); await take(r.data); const at = $('#pfPicsSaid'); if (at) at.textContent = said; return true; };

      // what there is to pick from: their own photos, then (for a person's header) their homes', then the Header library's clips
      async function load() {
        const get = async (col, ids) => { if (!ids.length) return []; try { const { data, error } = await sb.from('property_documents').select('id,property_id,contact_id,kind,path,thumb_path,video_path,title,position,taken_at,archived_at,created_at,source').in(col, ids).order('created_at', { ascending: false }); return error ? [] : (data || []).filter(d => !d.archived_at && d.thumb_path && ['Photo', 'Post or listing screenshot'].includes(d.kind)); } catch (_) { return []; } };
        const homes = o.kind === 'person' ? S.pics.homes || [] : [o.id], [mine, theirs, clips] = await Promise.all([o.kind === 'person' ? get('contact_id', [o.id]) : [], get('property_id', homes), H.clipList()]);
        const U = await linksOf(mine.concat(theirs).map(d => ({ b: DOCS, p: d.thumb_path })).concat((clips || []).map(c => ({ b: CLIPS, p: c.still_path })))); opts = { mine, theirs, clips: clips || [], U };
      }
      function draw() {
        const now = S.pics[slot], none = (S.pics.none || {})[slot], person = o.kind === 'person', picked = now && !now.auto;
        const tile = (v, on, img, words, tag) => `<label class="hl-thumb${on ? ' on' : ''}"><input type="radio" name="pfPick" data-nodirty value="${esc(v)}"${on ? ' checked' : ''}><span class="hl-img">${img ? `<img src="${esc(img)}" alt="" loading="lazy">` : '<span class="hl-noimg">No preview</span>'}</span><span class="hl-t">${words}</span>${tag ? `<span class="hl-def">${tag}</span>` : ''}</label>`;
        const doc = (d, words) => tile('doc:' + d.id, picked && now.doc === d.id, opts.U.get(d.thumb_path), words, d.video_path ? 'Video' : '');
        const group = (h, list) => list.length ? `<h3>${h}</h3><div class="hl-pick">${list.join('')}</div>` : '', own = opts ? (person ? opts.mine : opts.theirs) : [];
        const word = d => `<span translate="no">${esc(d.title || (d.kind === 'Photo' ? 'Photo' : 'Screenshot'))}</span>`;
        box.innerHTML = `<div class="p-head"><h2>Pictures</h2><button class="btn ghost" type="button" data-pf-done>Done</button></div>
          <div class="chip-row" role="group" aria-label="Which picture"><button class="chip lt-chip" type="button" data-pf-slot="header" aria-pressed="${slot === 'header'}">Across the top</button><button class="chip lt-chip" type="button" data-pf-slot="circle" aria-pressed="${slot === 'circle'}">In the circle</button></div>
          <p class="small" id="pfPicsSaid" role="status">${slot === 'header' && person && now && now.home ? 'Showing their home, as you haven\'t picked one.' : ''}</p>
          <div class="toolbar"><label class="btn primary file-btn">Add a photo or video<input type="file" id="pfPicAdd" data-nodirty accept="image/*,video/mp4,video/webm,video/quicktime"></label><button class="btn ghost" type="button" data-pf-auto aria-pressed="${!picked && !none}">Choose for me</button><button class="btn ghost" type="button" data-pf-none aria-pressed="${!!none}">Show none</button></div>
          <p class="small" id="pfPicWait" role="status">${wait ? 'The video didn\'t send. Its still picture is filed. <button class="btn link" type="button" data-pf-again>Send the video again</button>' : ''}</p>
          ${now ? `<details class="pf-edit" id="pfMove"${box.dataset.move ? ' open' : ''}><summary>Move it</summary><div class="pf-move">${LOOK.map(([k, t, lo, hi, st, d]) => `<label><span class="small">${t}</span><input type="range" data-nodirty data-pf-look="${k}" min="${lo}" max="${hi}" step="${st}" value="${typeof now[k] === 'number' ? now[k] : d}"></label>`).join('')}</div><div class="toolbar"><button class="btn primary" type="button" id="pfMoveSave">Save where it sits</button></div></details>` : ''}
          ${!opts ? '<p class="small">Loading the pictures...</p>' : `${group(person ? 'Filed with them' : 'Photos of this home', own.map(d => doc(d, word(d))))}${slot === 'header' && person ? group('Their homes', opts.theirs.map(d => doc(d, word(d)))) : ''}${slot === 'header' ? group('Your Header library', opts.clips.map(c => tile('clip:' + c.id, picked && now.clip === c.id, opts.U.get(c.still_path), esc(c.title), 'Video'))) : ''}
          ${own.length ? '' : `<p class="small">No photos ${person ? 'filed with them' : 'of this home'} yet. Add one above.</p>`}`}`;
      }
      const shut = () => { box.hidden = true; btn.setAttribute('aria-expanded', 'false'); btn.focus({ preventScroll: true }); if (S.moved) { S.moved = false; paint(o, S); } };
      const open = async which => { slot = which; const first = !opts; box.hidden = false; btn.setAttribute('aria-expanded', 'true'); draw(); box.scrollIntoView({ block: 'nearest' }); if (first) { await load(); if (here() && !box.hidden) draw(); } };
      btn.addEventListener('click', () => box.hidden ? open('header') : shut(), once);
      $('[data-pf-circle]', head).addEventListener('click', () => box.hidden || slot !== 'circle' ? open('circle') : shut(), once);

      // the video goes under its still's own name; "already there" when sent again means it arrived
      async function sendVideo(w) { try { await H.upload(w.path, w.file, w.mime, VIDEO); const { error } = await sb.rpc('agent_photo_video', { p_doc: w.doc, p_path: w.path }); if (error) throw error; return true; } catch (_) { return false; } }
      async function add(file) {
        const say = (t, bad) => { const w = here() && $('#pfPicWait'); if (w) w.textContent = t; else if (bad) toast(here() ? t : `${o.name || 'The other page'}: ${t}`, 'err'); }, which = slot, sig = p => JSON.stringify((p.none || {})[which] ? 'none' : p[which] && !p[which].auto ? [p[which].doc || '', p[which].clip || ''] : 'auto'), had = sig(S.pics), video = /^video\//.test(file.type) || /\.(mp4|webm|mov)$/i.test(file.name);
        const mime = file.type in EXT ? file.type : /\.mp4$/i.test(file.name) ? 'video/mp4' : /\.webm$/i.test(file.name) ? 'video/webm' : /\.mov$/i.test(file.name) ? 'video/quicktime' : '';
        if (navigator.onLine === false) return say('This needs signal. Nothing has changed.', true);
        let photo = file; if (video) { if (!mime) return say('Videos must be MP4, WebM or MOV.', true); if (file.size > MAX) return say('That video is over 50 MB. Trim it on your phone first, then add it.', true);
          say('Taking a still from the video...'); let st = null; try { st = await H.still(file); } catch (_) { }
          if (!st || !st.blob) return say('A still couldn\'t be taken from that video on this device. Try it on your phone, or save it as MP4.', true);
          photo = new File([st.blob], file.name.replace(/\.[^.]+$/, '') + '.jpg', { type: 'image/jpeg', lastModified: file.lastModified || Date.now() }); }
        say(video ? 'Sending the video...' : 'Sending the photo...');
        const r = await H.add([photo], o.kind === 'person' ? { cid: o.id, kind: 'Photo' } : { pid: o.id, kind: 'Photo' }), it = r && (r.items || [])[0]; if (!it) return say((r && r.refused && r.refused[0]) || 'Not added. Try again.', true);
        // from here on it is filed whether or not this page is still up: a tap that draws the page again, or a move to another, must never lose the video
        await H.settled([it]); if (!it.doc_id) return say(it.error || (video ? 'A still of it is kept on this phone and sends by itself. The video isn\'t: add it again when you have signal.' : 'It is kept on this phone and sends by itself. Pick it here once it has.'), true);
        wait = null; let ok = true; if (video) { const w = { doc: it.doc_id, path: it.path.replace(/\.jpg$/i, '.' + EXT[mime]), file, mime }; ok = await sendVideo(w); if (!ok) wait = w; }
        // the page has been drawn again, or he has gone to another: it is still his pick, unless he has picked something else since
        if (!here()) { const nowP = await read('agent_profile_pics', args(o)); let r2; try { r2 = !nowP ? { error: true } : sig(nowP) !== had ? {} : await sb.rpc('agent_profile_picture', Object.assign(args(o), { p_slot: which, p: { doc: it.doc_id } })); } catch (e) { r2 = { error: e }; }
          if (!ok) toast(`The video for ${o.name || 'that page'} didn't send. Its still picture is filed. Add the video again under Pictures.`, 'err'); else if (r2.error) toast(`Filed for ${o.name || 'that page'}, but not picked. Pick it under Pictures.`, 'err');
          if (LAST && LAST.id === o.id && ($('#pfPics') || {}).hidden) mount(LAST); return; }
        const same = sig(S.pics) === had, on = slot; opts = null;   // something else picked while it was going: that stays
        if (same) { slot = which; await save(null, { doc: it.doc_id }, ok ? 'Saved.' : 'Its still picture is showing.'); } else { slot = on; const at = $('#pfPicsSaid'); if (at) at.textContent = 'Filed. What you picked since is still showing.'; } await load(); if (here() && !box.hidden) { const was = ($('#pfPicsSaid') || {}).textContent; draw(); const p = $('#pfPicsSaid'); if (p) p.textContent = was || ''; }
      }
      box.addEventListener('change', async e => { const i = e.target;
        if (i.id === 'pfPicAdd') { const f = i.files && i.files[0]; i.value = ''; if (f) await add(f); return; }
        if (i.name === 'pfPick') { const [k, v] = i.value.split(':'); box.dataset.move = ''; await save(null, { [k]: v }, 'Saved.'); const f = $('input[name="pfPick"]:checked', box); if (f) f.focus({ preventScroll: true }); } }, once);
      const look = () => Object.fromEntries($$('[data-pf-look]', box).map(x => [x.dataset.pfLook, +x.value]));
      box.addEventListener('input', e => { if (!e.target.dataset.pfLook) return; const l = look(); S.moved = true;
        const st = `object-position:${l.x}% ${l.y}%;transform-origin:${l.x}% ${l.y}%;transform:scale(${l.zoom});filter:brightness(${l.bright})`; $$('.apv-hero-m, .apv-hero-still', slot === 'header' ? $('[data-pf-bg]', head) : $('[data-pf-circle]', head)).forEach(m => m.setAttribute('style', st)); }, once);
      box.addEventListener('click', async e => { const t = q => e.target.closest(q); let b;
        if (t('[data-pf-done]')) return shut();
        if ((b = t('[data-pf-slot]'))) { slot = b.dataset.pfSlot; box.dataset.move = ''; if (S.moved) { S.moved = false; paint(o, S); } draw(); const f = $(`[data-pf-slot="${slot}"]`, box); if (f) f.focus({ preventScroll: true }); return; }
        if ((b = t('[data-pf-auto]'))) return save(b, {}, 'Chosen for you from what is filed.');
        if ((b = t('[data-pf-none]'))) return save(b, { none: true }, 'Nothing shows there now.');
        if ((b = t('#pfMoveSave'))) { const now = S.pics[slot]; box.dataset.move = '1'; S.moved = false; return save(b, Object.assign(now.clip ? { clip: now.clip } : { doc: now.doc }, look()), 'Saved where it sits.'); }
        if ((b = t('[data-pf-again]')) && wait) { b.disabled = true; atBtn(b, 'Sending...', 'busy'); const ok = await sendVideo(wait); if (!here()) return; if (!ok) { b.disabled = false; return atBtn(b, 'Not sent. Check you have signal, then try again.', 'err'); } wait = null; const p = await read('agent_profile_pics', args(o)); if (p && here()) { opts = null; await take(p); await load(); if (here() && !box.hidden) draw(); } } }, once);
    }

    async function circles() { const r = await read('agent_profile_circles'); if (!r) return null; const m = x => new Map(Object.entries(x || {}).map(([id, j]) => [id, { id: j.doc, thumb_path: j.thumb, path: j.path, bucket: DOCS }])); return { people: m(r.people), homes: m(r.homes) }; }
    // a picture was picked somewhere else on the page: read again
    const again = () => { const head = $('[data-pf-head]'); if (LAST && head && head.dataset.id === LAST.id) return mount(LAST); };
    return { headHTML, mount, again, circles };
  };
})();
