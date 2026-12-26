// The Dunedin Sales Report's link picture (082 section 4; Tim, 18 December 2026: design C, "the photo only: the words don't change"). Tim
// picks one of his Dunedin photos, sees the finished 1200 x 630 picture, and saves it to one fixed public address, which the report's link
// preview names once build.py's SHARE_PICTURE says so (its note there says when). The words, logo, rule and button are one ready-drawn
// picture with the photo's place left clear (onboarding/assets/share/sales-report-frame.png, drawn by share-frame.js), so no phone draws
// them in another font. Only the photo and its credit are drawn here.
//
//   SHAREPIC.view(k)   the screen, at settings/report-picture. k holds what app.js already has and this file never makes again: main (the
//        page's element), sb, esc, atBtn, netErr, uuid, image and upload (the one shrinker and the one uploader), edge (a photo's longest
//        side), lib and pub (the two storage buckets), saved (called once a picture is saved), site (the address the report and its assets are served from) and page (the report's)
//   SHAREPIC.draw(canvas, { photo, frame, credit })   the finished picture, drawn; crop and credit are its two sums, on their own
// Kept: the photos privately, in header-library under photos/ (only Tim can open them); what is known of each (its credit, its size) on the
// one site_profile row, written only by agent_site_photo; the finished picture in site-public at PATH. A save replaces that one file and
// nothing is removed first, so a save that fails leaves the last picture there.
(function (root) {
  'use strict';
  const W = 1200, H = 630, PATH = 'share/sales-report.jpg', MAX = 60, CREDIT = 60, ORIG = 'original';
  // where a photo goes: it fills the right half (600 x 630), 42% along when it is wider, the middle when it is taller, as in design C
  function crop(w, h) { const s = Math.max(600 / w, H / h), dw = w * s, dh = h * s; return { x: 600 + (600 - dw) * 0.42, y: (H - dh) / 2, w: dw, h: dh }; }
  // a credit as it is kept: one line, without the "Photo:" the picture puts before it
  const credit = s => String(s == null ? '' : s).replace(/\s+/g, ' ').trim().replace(/^photo\s*:\s*/i, '').slice(0, CREDIT).trim();
  function draw(c, o) {
    c.width = W; c.height = H; const g = c.getContext('2d'), p = crop(o.photo.naturalWidth || o.photo.width, o.photo.naturalHeight || o.photo.height);
    g.fillStyle = '#f6f1ea'; g.fillRect(0, 0, W, H);
    g.save(); g.beginPath(); g.rect(600, 0, 600, H); g.clip(); g.imageSmoothingQuality = 'high'; g.drawImage(o.photo, p.x, p.y, p.w, p.h); g.restore();
    g.drawImage(o.frame, 0, 0, W, H);
    if (o.credit) { g.save(); g.font = '400 15px Barlow'; g.textAlign = 'right'; g.textBaseline = 'alphabetic'; g.globalAlpha = 0.85; g.fillStyle = '#fff';
      g.shadowColor = 'rgba(0,0,0,.6)'; g.shadowBlur = 3; g.shadowOffsetY = 1; g.fillText('Photo: ' + o.credit, 1178, 33, 556); g.restore(); }
  }
  async function picture(blob) {
    const u = URL.createObjectURL(blob);
    try { return await new Promise((res, rej) => { const im = new Image(); im.onload = () => res(im); im.onerror = () => rej(new Error('That photo couldn\'t be opened.')); im.src = u; }); }
    finally { setTimeout(() => URL.revokeObjectURL(u), 1000); }
  }
  const get = async (u, o) => { const r = await fetch(u, o); if (!r.ok) throw new Error('Failed to fetch'); return r; };
  let FRAME = null;

  async function view(k) {
    const main = k.main, $ = s => main.querySelector(s), esc = k.esc, ORIG_URL = k.site + 'sales-report/share.jpg';
    const address = (k.sb.storage.from(k.pub).getPublicUrl(PATH).data || {}).publicUrl || '';
    main.innerHTML = '<div class="loading">Loading...</div>';
    // names: whether the report's page, as it is served now, gives the saved picture's address (null: couldn't tell)
    const names = async () => { const a = new AbortController(), t = setTimeout(() => a.abort(), 4000); try { return (await (await get(k.page, { cache: 'no-store', signal: a.signal })).text()).includes(PATH); } catch (_) { return null; } finally { clearTimeout(t); } };
    const read = async () => { try { const { data, error } = await k.sb.from('site_profile').select('site_photos'); if (error) return null; const r = Array.isArray(data) ? data[0] : data; return r ? r.site_photos || [] : null; } catch (_) { return null; } };
    let [list, live] = await Promise.all([read(), names()]);
    if (!$('.loading')) return;
    let urls = {}, sel = '', shown = null, turn = 0, busy = false, orig = null;
    const here = () => !!$('#shPage'), of = key => (list || []).find(x => x.key === key), say = (b, m, d) => { if (b && b.isConnected) k.atBtn(b, m, d); };
    const why = (e, start) => k.netErr(e) ? start + '. Check you have signal, then try again.' : start + ': ' + String((e && e.message) || 'try again.');
    const call = async (op, item) => { const { data, error } = await k.sb.rpc('agent_site_photo', { p_op: op, p_item: item || {} }); if (error) throw error; if (Array.isArray(data)) list = data; };
    // one thing at a time: nothing else starts while a photo is being added, removed or saved
    const only = async (b, words, fn) => { if (busy) return; busy = true; const off = Array.from(main.querySelectorAll('button, input')).filter(x => !x.disabled); off.forEach(x => { x.disabled = true; }); say(b, words, 'busy'); try { await fn(); } finally { busy = false; off.forEach(x => { x.disabled = false; }); } };

    main.innerHTML = `<div class="view-pad" id="shPage"><span class="agent-flag af-plain">Only you see this</span><h1>Sales report picture</h1>
      <p class="lede">What people see when your Dunedin Sales Report is shared on Facebook or in a message. Pick a photo, then save. The words stay the same.</p>
      ${list ? '' : '<div class="card warnc tight"><p class="small" style="margin:0">Your photos didn\'t load. Check you have signal, then open this page again.</p></div>'}
      <figure class="sh-fig"><img class="sh-pic" id="shNow" alt="The picture people see now"><canvas class="sh-pic" id="shNew" width="${W}" height="${H}" role="img" aria-label="The new picture" hidden></canvas><figcaption class="small" id="shCap" role="status" aria-live="polite"></figcaption></figure>
      <div class="toolbar"><button class="btn primary" type="button" id="shSave" hidden>Save this picture</button><button class="btn ghost" type="button" id="shBack" hidden>Cancel</button><a class="btn ghost" id="shFb" href="https://developers.facebook.com/tools/debug/?q=${encodeURIComponent(k.page)}" target="_blank" rel="noopener">Refresh on Facebook</a></div>
      <p class="small">Facebook keeps its own copy. After you save, tap Refresh on Facebook, then Scrape Again there. If it still shows the old photo, the report page needs a small update: ask for help. Posts already up don't change.</p>
      ${live === false ? '<div class="card note tight" id="shWait"><p class="small" style="margin:0">The report still uses its original picture. One you save here is kept ready, and takes over once the report page has been updated.</p></div>' : ''}
      <h2>Your Dunedin photos</h2><div id="shLib"></div>
      <div class="card tight"><label class="f" for="shCredit" style="margin-top:0">Who took them</label><input type="text" id="shCredit" maxlength="${CREDIT}" placeholder="DunedinNZ" autocomplete="off" data-nodirty>
        <p class="small" style="margin:4px 0 0">It goes on the picture, such as "Photo: DunedinNZ".</p>
        <div class="toolbar"><label class="btn ghost" id="shAdd">Add photos<input type="file" id="shFiles" accept="image/jpeg,image/png,image/webp" multiple hidden></label></div></div></div>`;
    $('#shCredit').value = (list && list[0] && list[0].credit) || '';

    // the picture there now; nothing at the address yet, or the report not using it yet: the original
    const now = () => { sel = ''; shown = null; turn++; const im = $('#shNow'); im.onerror = () => { im.onerror = null; im.src = ORIG_URL; }; im.src = live === false || !address ? ORIG_URL : address + '?t=' + Date.now();
      im.hidden = false; $('#shNew').hidden = true; $('#shSave').hidden = $('#shBack').hidden = true; $('#shCap').textContent = 'What people see now.'; say($('#shSave'), ''); };
    const paint = () => { if (shown && sel !== ORIG) draw($('#shNew'), { photo: shown.photo, frame: FRAME, credit: credit($('#shCr') ? $('#shCr').value : shown.credit) }); };
    async function pick(key) {
      const mine = ++turn; sel = key; shown = null; library(); $('#shSave').hidden = true; $('#shBack').hidden = false; say($('#shSave'), ''); $('#shCap').textContent = 'Getting the photo...';
      try {
        let photo, cr = '';
        if (key === ORIG) { orig = orig || await (await get(ORIG_URL)).blob(); photo = await picture(orig); if (photo.naturalWidth !== W || photo.naturalHeight !== H || orig.type !== 'image/jpeg') throw new Error('The original isn\'t the picture expected.'); }
        else {
          const { data, error } = await k.sb.storage.from(k.lib).download('photos/' + key + '.jpg'); if (error || !data) throw error || new Error('Failed to fetch');
          cr = (of(key) || {}).credit || ''; photo = await picture(data); FRAME = FRAME || await picture(await (await get(k.site + 'onboarding/assets/share/sales-report-frame.png')).blob());
          await document.fonts.load('400 15px Barlow', 'Photo: ' + cr);
        }
        if (mine !== turn || !here()) return;
        shown = { photo, credit: cr }; const c = $('#shNew'); if (key === ORIG) c.getContext('2d').drawImage(photo, 0, 0, W, H); else paint();
        c.hidden = false; $('#shNow').hidden = true; $('#shSave').hidden = false; $('#shCap').textContent = 'The new picture. Nobody sees it until you save it.';
        $('.sh-fig').scrollIntoView({ block: 'nearest' });
      } catch (e) { if (mine === turn && here()) { now(); library(); $('#shCap').textContent = why(e, 'That photo didn\'t open'); } }
    }
    // the photos, as a group of radio buttons: the original first, then his own, the newest first
    function library() {
      const box = $('#shLib'); if (!box) return; const tile = (key, src, words, tag) => `<label class="hl-thumb"><input type="radio" name="shPick" value="${esc(key)}"${sel === key ? ' checked' : ''}><span class="hl-img">${src ? `<img src="${esc(src)}" alt="" loading="lazy">` : '<span class="hl-noimg">No preview</span>'}</span><span class="hl-t">${esc(words)}</span>${tag ? `<span class="hl-def">${tag}</span>` : ''}</label>`;
      const x = of(sel);
      box.innerHTML = `<div class="hl-pick" role="radiogroup" aria-label="Photo for the sales report picture">${tile(ORIG, ORIG_URL, 'The original picture', '')}${(list || []).map(p => tile(p.key, urls[p.key], p.credit, p.used_at ? 'Saved' : '')).join('')}</div>
        ${x ? `<div class="card tight" id="shOne" style="margin-top:10px"><label class="f" for="shCr" style="margin-top:0">Credit on this photo</label><input type="text" id="shCr" maxlength="${CREDIT}" value="${esc(x.credit)}" autocomplete="off" data-nodirty>
          <div class="toolbar"><button class="btn ghost" type="button" id="shCrSave">Save credit</button><button class="btn link" type="button" id="shRm">Remove photo</button></div></div>` : ''}`;
      box.querySelectorAll('input[name="shPick"]').forEach(r => r.addEventListener('change', async () => { if (busy) return; await pick(r.value); const f = $('input[name="shPick"]:checked'); if (f) f.focus({ preventScroll: true }); }));
      if (!x) return;
      $('#shCr').addEventListener('input', paint);
      $('#shCrSave').addEventListener('click', e => only(e.currentTarget, 'Saving...', async () => { const b = $('#shCrSave'); try { await keep(x); say(b, 'Credit saved. It goes on the picture when you save the picture.', 'ok'); } catch (err) { say(b, why(err, 'Not saved'), 'err'); } }));
      $('#shRm').addEventListener('click', () => { if (busy || !confirm('Remove this photo from your library? A picture already saved from it stays as it is.')) return;
        only($('#shRm'), 'Removing...', async () => { const b = $('#shRm'); try { await call('remove', { key: x.key }); } catch (err) { return say(b, why(err, 'Not removed'), 'err'); }
          try { await k.sb.storage.from(k.lib).remove(['photos/' + x.key + '.jpg', 'photos/' + x.key + '.thumb.jpg']); } catch (_) { }   // off the list first: a file that stays is private and shows nowhere
          if (here()) { now(); library(); $('#shCap').textContent = 'Photo removed. What people see now is above.'; } }); });
    }
    // the credit typed for a photo, kept if it has changed
    async function keep(x) { const c = credit($('#shCr').value); if (!c) throw new Error('type who took the photo.'); $('#shCr').value = c; if (c !== x.credit) { await call('credit', { key: x.key, credit: c }); x.credit = c; if (shown) shown.credit = c; } return c; }
    async function save() {
      if (!shown || !sel) return; const b = $('#shSave'), x = of(sel); let blob = orig;
      if (x) {
        try { await keep(x); await document.fonts.load('400 15px Barlow', 'Photo: ' + x.credit); paint(); } catch (e) { return say(b, why(e, 'Not saved'), 'err'); }
        blob = await new Promise(r => $('#shNew').toBlob(r, 'image/jpeg', 0.9)); if (!blob || blob.type !== 'image/jpeg') return say(b, 'Not saved: this device couldn\'t make the picture. Try another.', 'err');
      }
      // replaced where it stands, never removed first: until this arrives, people see the last one
      try { await k.upload(PATH, blob, 'image/jpeg', k.pub, { upsert: true, cacheControl: '60' }); }
      catch (e) { return say(b, k.netErr(e) ? 'We couldn\'t tell if that saved. Check you have signal, then press Save again. Until it saves, people see the last picture.' : 'Not saved: ' + String((e && e.message) || 'try again').replace(/\.$/, '') + '. People still see the last picture.', 'err'); }
      let noted = true; try { await call('used', x ? { key: x.key } : {}); } catch (_) { noted = false; }
      if (!here()) return; if (noted && k.saved) k.saved(); library(); $('#shBack').hidden = true; $('#shSave').hidden = noted;
      $('#shCap').textContent = live === false ? 'Saved, and kept ready for the report.' : 'Saved. This is what people see now.';
      say(b, (live === false ? 'Saved. It takes over once the report page has been updated.' : 'Saved. It shows on new shares within a few minutes. For Facebook, tap Refresh on Facebook.') + (noted ? '' : ' Your library didn\'t mark which photo it was. Press Save again to mark it.'), 'ok');
    }
    async function add(files) {
      const b = $('#shAdd'), cr = credit($('#shCredit').value); let n = 0, small = 0, bad = '', lost = 0; $('#shCredit').value = cr;
      for (const f of files) {
        if (!here()) return;
        say(b, files.length > 1 ? `Adding ${n + 1} of ${files.length}...` : 'Adding...', 'busy');
        if (!['image/jpeg', 'image/png', 'image/webp'].includes(f.type)) { bad = 'choose JPEG, PNG or WebP photos.'; continue; }
        if ((list || []).length >= MAX) { bad = 'your library holds ' + MAX + ' photos. Remove one first.'; break; }
        let r = null; try { r = await k.image(f, k.edge); } catch (_) { } if (!r) { bad = 'a photo couldn\'t be read. Try another.'; continue; }
        const key = k.uuid(), p = 'photos/' + key, item = { key, credit: cr, name: String(f.name || '').slice(0, 200), width: r.width, height: r.height }; let asked = false;
        try {
          await k.upload(p + '.jpg', r.blob, 'image/jpeg', k.lib); await k.upload(p + '.thumb.jpg', r.thumb, 'image/jpeg', k.lib);
          // an answer lost on the way back: asked once more, and the photo's own key means it is never there twice
          asked = true; try { await call('add', item); } catch (e) { if (!k.netErr(e)) throw e; await call('add', item); }
        } catch (e) {
          // what the library itself holds decides: only a photo that isn't there is said not to be added (or a second try would file it twice)
          const back = asked ? await read() : null; if (back) list = back;
          if (!of(key)) {
            if (asked && !back) { lost = 1; bad = 'check you have signal, then try again.'; break; }
            if (k.netErr(e)) { bad = 'check you have signal, then try again.'; break; }
            bad = String((e && e.message) || 'try again.'); try { await k.sb.storage.from(k.lib).remove([p + '.jpg', p + '.thumb.jpg']); } catch (_) { } continue; } }
        n++; if (Math.min(r.w0 / 600, r.h0 / H) < 1) small++;
      }
      await previews(); if (!here()) return; library();
      const left = files.length - n - lost; say(b, ((n ? `${n} photo${n > 1 ? 's' : ''} added.` : '') + (small ? ` ${small === 1 ? 'One is' : small + ' are'} small, so ${small === 1 ? 'it' : 'they'} may look soft.` : '') + (lost ? ` We couldn't tell if ${files.length > 1 ? 'the last photo sent' : 'it'} was added. Check you have signal, then open this page again and look for it first.` : '') + (left ? ` ${left} not added: ${bad}` : '')).trim(), left || lost ? 'err' : 'ok');
    }
    async function previews() {
      const need = (list || []).filter(x => !urls[x.key]).map(x => 'photos/' + x.key + '.thumb.jpg'); if (!need.length) return;
      try { const { data } = await k.sb.storage.from(k.lib).createSignedUrls(need, 3600); (data || []).forEach(d => { if (d.signedUrl) urls[d.path.slice(7, 43)] = d.signedUrl; }); } catch (_) { }
    }
    $('#shSave').addEventListener('click', e => only(e.currentTarget, 'Saving...', save));
    $('#shBack').addEventListener('click', () => { if (busy) return; now(); library(); });
    $('#shAdd').addEventListener('click', e => { if (!busy && !credit($('#shCredit').value)) { e.preventDefault(); say($('#shAdd'), 'Type who took the photos first.', 'err'); $('#shCredit').focus(); } });
    $('#shFiles').addEventListener('change', e => { const files = Array.from(e.target.files || []); e.target.value = ''; if (files.length) only($('#shAdd'), 'Adding...', () => add(files)); });
    now(); library(); await previews(); if (here() && !sel) library();
  }
  root.SHAREPIC = { W, H, PATH, CREDIT, crop, credit, draw, view };
  if (typeof module !== 'undefined' && module.exports) module.exports = root.SHAREPIC;
})(typeof window !== 'undefined' ? window : globalThis);
