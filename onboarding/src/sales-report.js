// The Dunedin Sales Report's page (068, onboarding/SALES-REPORT-PLAN.md). Built by build.py into sales-report/index.html, with the
// shared photo viewer (LBX, lightbox-core.js) and charts (MKT, market-core.js) inline. It talks only to the sales-report edge function
// (window.SR_CONF.fn): never to a table or a database function.
//   No link yet: the open teaser (city figures, the suburbs and their sale counts, no address, price or photo) and the sign-up wall.
//   The emailed link (#r=<token>): kept on this device (localStorage mreSalesReport) and taken out of the address bar, then the whole
//   report, read live from the Sales library each time: a suburb picker with a link per suburb (#saint-clair, #pine-hill-suburbs),
//   per suburb its figures, a year of sales on a chart, tiles with photos, by bedrooms, and every sale; then the optional steps.
// Where they came in: ?from=print (the printed QR code) or any other tag (?from=newsletter), online when there is none.
// (071, onboarding/SALES-TEXTS-PLAN.md) The form asks no mobile; each name needs 2 letters, and a name that looks like initials is
// asked about once ("Just checking"). Their report carries "Know what's sold near you" (texts of sales in their suburb),
// a text's link (?s=<code>) checks the number, and "Ask Tim to call me" asks for a mobile when none is checked.
// (078, onboarding/TEXT-SIGNUP-PLAN.md) What a text's link opens: one home with its price, or "Your texts are on", then "see more": their
// report at once when their email is proven, else the email step. The door decides what each may see (with no proven email, never a row of
// the report). The code is kept only in this tab's history, never in the address bar, so a reload shows the same home and Back works.
// (110, onboarding/REPORT-WAYS-IN-PLAN.md) The ways in. From Tim's emails (the door has the list of ?from= tags): the report, nothing to fill
// in, with "Want this for next time?" under it. Everyone else: a name and an email, and the report opens at once on this phone, with a code of
// its own; the emailed link proves the email and gets them back in later. "You're in" at the top says where the link went. The email step of a
// sale text's pages opens it at once too. The tag leaves the address bar once the report is open.
// (079, onboarding/ADDRESS-QUESTIONS-PLAN.md) Before the email step: do they own a home here, then their address, or one somewhere else.
(function () {
  'use strict';
  const C = window.SR_CONF || {}, MK = window.MKT, LB = window.LBX;
  // (078) shared with the sale texts' page (sale-texts-form.js): the calls, where they came in, names, mobiles, suburbs, the picker, the sign-up
  const X = window.TXF, { esc, slug, kept, via, tag, call, cleanName, nameMiss, initials, nzMobile, MOBILE_BAD, sorry, freshStamp, plainWords, findWords, andList } = X;
  const $ = id => document.getElementById(id);
  const money = n => '$' + Math.round(+n || 0).toLocaleString('en-NZ');
  const short = n => MK.short(n);
  const nz = (d, o) => { const x = new Date(String(d).slice(0, 10) + 'T12:00:00'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', o); };
  const longDate = d => nz(d, { day: 'numeric', month: 'long', year: 'numeric' });
  // (090) "14 December", and its year when it isn't this year's, as the text says it
  const soldOn = d => nz(d, { day: 'numeric', month: 'long', year: String(d).slice(0, 4) === new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }).slice(0, 4) ? undefined : 'numeric' });
  const date = d => nz(d, { day: 'numeric', month: 'short', year: 'numeric' });
  const med = a => { const s = a.slice().sort((x, y) => x - y), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
  const qtl = (a, q) => { const s = a.slice().sort((x, y) => x - y); return s[Math.min(s.length - 1, Math.max(0, Math.round(q * (s.length - 1))))]; };
  const land = v => v ? (v >= 10000 ? (v / 10000).toFixed(2) + ' ha' : Math.round(v).toLocaleString('en-NZ') + ' m²') : 'n/a';
  const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many);
  // the person's own link: kept on this device, and taken out of the address bar (so a screenshot or a shared address never carries it)
  // before: the link this device held before an emailed one was opened (078), kept with this tab: put back if the new one is closed, or if
  // the door says it is the same sign-up's own (mine: only the phone's own can turn texts back on)
  let token = kept.get(), before = (history.state || {}).b || '';
  // (071) a code from a text (?s=<code>): taken out of the address bar at once; start() swaps it for their own link
  // landOn (077): the suburb the text was about
  // (078) this tab's history says which of a text's pages is showing: {s: the code, v: the page, em: the email just asked for}
  let landOn = '';
  const CODE = /^[A-Za-z0-9_-]{12}$/, here = () => { const s = history.state || {}; return { s: CODE.test(s.s || '') ? s.s : '', v: String(s.v || ''), em: String(s.em || '') }; };
  const place = (o, push) => history[push ? 'pushState' : 'replaceState'](o, '', location.pathname + location.search);
  { const m = /^#r=([A-Za-z0-9_-]{43})$/.exec(location.hash); if (m) { before = token === m[1] ? '' : token; token = m[1]; kept.set(token); place({ b: before }); } }
  { const q = new URLSearchParams(location.search), s = q.get('s');
    if (s !== null) { q.delete('s'); const rest = q.toString(); history.replaceState(CODE.test(s) ? { s } : null, '', location.pathname + (rest ? '?' + rest : '') + location.hash); } }

  // (110) this phone came from one of Tim's emails: kept under its own name (never the link's), so it goes straight in next time
  const reader = { key: 'mreSalesReader', get() { try { return localStorage.getItem(this.key) || ''; } catch (e) { return ''; } }, set(v) { try { localStorage.setItem(this.key, v); } catch (e) { } } };
  const myTag = () => (X.from ? tag : reader.get());   // where a sign-up came from: this visit's tag; with none, the email they first came from
  // the tag leaves the address bar once a report is open, so a copied address asks the next person for their email. This tab keeps it (TXF)
  function dropFrom() {
    const q = new URLSearchParams(location.search); if (!q.has('from')) return;
    q.delete('from'); const rest = q.toString(); history.replaceState(history.state, '', location.pathname + (rest ? '?' + rest : '') + location.hash);
  }
  const TOKEN = /^[A-Za-z0-9_-]{43}$/;

  // one strict email shape, the same as the door's (fn/sales_report_handler.ts EMAIL_RE) and the database's (068), on the lower-cased email
  const EMAIL_OK = /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$/;
  let D = null, mode = '', E = [], bySlug = new Map(), cur = null, sel = null, bands = [], showAll = false, DMED = 0, cutISO = '';
  const P = {}, askedPhotos = new Set(), seenSuburb = new Set();
  const main = $('main');

  /* ───────── around the report: header, review, about, footer ───────── */
  // the look switch (Tim, 19 Dec 2026; look.js, built in): elegant is the page as it was, with the header video; fun is the poster look, a flat
  // band in the sky of the hour (New Zealand clock, as on the front page: 5am to noon, noon to 9pm, 9pm to 5am) with that hour's scene at its
  // foot. In fun the video is not loaded at all, and one already loading is stopped and taken out.
  let HDR = null;
  const skyNow = () => { const h = Number(new Intl.DateTimeFormat('en-NZ', { hour: 'numeric', hourCycle: 'h23', timeZone: 'Pacific/Auckland' }).format(new Date())) % 24; return h >= 21 || h < 5 ? 2 : h < 12 ? 0 : 1; };
  const isFun = () => !!window.DS_LOOK && window.DS_LOOK.get() === 'fun';
  // The Riviera weather in the header (Tim, 20 Dec 2026, 7:48am: "Any way the same animations and changing scenes can be incorporated into
  // the header too?"): the whole drawing of each scene sits in #poster, and the one of the hour is laid exactly over the crop #heroScene keeps
  // room for (240 190 800 430 of the 1280 x 800 drawing), so the front page's weather layer (front/weather.js, loaded from the front page's folder once in fun)
  // works on it as it does on the front page. Left open past 5am, noon or 9pm, the band and its scene follow the clock.
  function placeScene() {
    const hero = $('hero'), po = $('poster'), hs = document.querySelector('#heroScene .hs');
    if (!isFun() || !hs) return;
    const r = hs.getBoundingClientRect(), h = hero.getBoundingClientRect(), k = r.width / 800;
    if (!k) return;
    po.querySelectorAll('.scene').forEach(s => {
      s.style.left = (r.left - h.left - 240 * k) + 'px'; s.style.top = (r.top - h.top - 190 * k) + 'px';
      s.style.width = (1280 * k) + 'px'; s.style.height = (800 * k) + 'px';
    });
    // the strip of band above the drawing, darkened with it when a squall passes
    po.style.setProperty('--gap', Math.max(0, r.top - h.top - 190 * k) + 'px');
  }
  function heroScene() {
    const hero = $('hero'), po = $('poster'), n = skyNow();
    po.querySelectorAll('.scene').forEach((s, i) => s.classList.toggle('on', i === n));
    if (isFun()) { hero.setAttribute('data-sky', String(n)); placeScene(); } else hero.removeAttribute('data-sky');
    po.setAttribute('data-scene', String(n));
  }
  setInterval(() => { if ($('poster').getAttribute('data-scene') !== String(skyNow())) heroScene(); }, 60000);
  window.addEventListener('resize', placeScene);
  // the heading changes height (a suburb's name, the fonts arriving): the drawing moves with the band, and the weather measures again
  if (window.ResizeObserver) { const heroRO = new ResizeObserver(() => { placeScene(); window.dispatchEvent(new Event('resize')); }); heroRO.observe($('hero')); }
  // the weather layer is asked for the first time the page is in fun (never in elegant), then follows the look by itself
  let wxAsked = false;
  function wxLoad() {
    // 078: the pages a text opens have no header
    if (wxAsked || !isFun() || !C.wx || document.body.classList.contains('early')) return;
    wxAsked = true;
    const sc = document.createElement('script'); sc.src = C.wx; sc.async = true;
    sc.onload = () => {
      const po = $('poster'), dim = po.querySelector('.wxs > rect');
      if (!dim) return;
      const dimMO = new MutationObserver(() => po.style.setProperty('--dim', dim.getAttribute('opacity') || 0));
      dimMO.observe(dim, { attributes: true, attributeFilter: ['opacity'] });
    };
    document.body.appendChild(sc);
  }
  function heroMedia() {
    const hero = $('hero'), v = hero.querySelector('video'), h = HDR;
    if (isFun() || !(h && h.video)) {
      if (v) { v.pause(); v.removeAttribute('src'); v.removeAttribute('poster'); v.load(); }
      hero.querySelectorAll('video, .poster, .credit, .vbtn').forEach(e => e.remove());
      return;
    }
    if (!v) {
      const still = h.still ? `<img class="poster" src="${esc(h.still)}" alt="Dunedin from the air">` : '';
      const quiet = matchMedia('(prefers-reduced-motion: reduce)').matches;
      hero.insertAdjacentHTML('afterbegin', still + `<video id="heroVid" src="${esc(h.video)}"${h.still ? ` poster="${esc(h.still)}"` : ''}${quiet ? '' : ' autoplay'} muted loop playsinline preload="metadata" aria-hidden="true"></video>`);
      hero.insertAdjacentHTML('beforeend', `<span class="credit">Video: ${esc(h.credit || 'DunedinNZ')}</span><button class="vbtn" type="button" id="vidBtn">Pause video</button>`);
      const v = $('heroVid'), b = $('vidBtn'), lab = () => { b.textContent = v.paused ? 'Play video' : 'Pause video'; };
      b.addEventListener('click', () => { if (v.paused) v.play().catch(() => { }); else v.pause(); });
      v.addEventListener('play', lab); v.addEventListener('pause', lab); lab();
    }
  }
  document.addEventListener('ds-look', () => { heroMedia(); heroScene(); wxLoad(); });
  // 078: no header to flash by while a text's link is opened
  if (here().s) document.body.classList.add('early');
  heroScene(); wxLoad();
  function look(l) {
    l = l || {};
    const h = HDR = l.header || null; heroMedia();
    const r = l.review;
    if (r && r.body) {
      $('review').innerHTML = `<figure class="tq"><div class="stars" role="img" aria-label="Rated 5 out of 5">★★★★★</div><blockquote>“${esc(r.body)}”</blockquote><figcaption><strong>${esc(r.reviewer)}</strong> · Google review${r.on ? ', ' + esc(nz(r.on, { month: 'long', year: 'numeric' })) : ''}</figcaption></figure>`;
      $('reviewBand').hidden = false;
    }
    const c = l.contact || {}, ab = c.about || {};
    const pic = /^(profile|about)\/[A-Za-z0-9._-]{1,80}$/.test(String(ab.image_path || c.photo_path || '')) ? C.pub + (ab.image_path || c.photo_path) : '';
    const reach = X.reach(c);
    $('aboutMe').innerHTML = `<h2>${esc(ab.heading || 'A bit about me')}</h2>${pic ? `<img class="me-pic" src="${esc(pic)}" alt="${esc(c.name || 'Tim')}" width="84" height="84">` : ''}`
      + String(ab.body || '').split(/\n\s*\n/).map(t => t.trim()).filter(Boolean).map(t => `<p>${esc(t)}</p>`).join('')
      + (reach ? `<p>Any questions? ${reach}.</p>` : '') + '<div id="svFoot"></div>';
    $('aboutBand').hidden = false; contactBar(c);
    $('foot').textContent = 'Sale figures from REINZ, as held in McGuire Real Estate\'s records' + (D && D.latest ? ', to ' + longDate(D.latest) : '') + '. Homes only. Floor and land areas are as recorded at sale or by the council, and some were not recorded.'
      + (h ? ' Header video: ' + (h.credit || 'DunedinNZ') + '.' : '') + ' Prepared by ' + (c.name || 'Tim McGuire') + ', McGuire Real Estate Limited' + (c.licence ? ', ' + c.licence.replace(/\.$/, '') : '') + '.';
    privacyName = c.name || 'Tim McGuire';
  }
  let privacyName = 'Tim McGuire';

  /* ───────── the suburbs (one entry per suburb, or per area that opens as one) ───────── */
  function entries(counts, rows) {
    const groups = (D.groups || []).filter(g => g && g.name && Array.isArray(g.suburbs));
    const names = rows ? Array.from(new Set(rows.map(x => x.s))) : Object.keys(counts || {}).filter(n => +counts[n] > 0);
    const list = X.entries(D.groups, names).map(e => rows ? Object.assign(e, { R: rows.filter(x => e.subs.includes(x.s)) }) : Object.assign(e, { n: e.subs.reduce((a, s) => a + (+counts[s] || 0), 0) }));
    bySlug = new Map(list.map(e => [e.slug, e]));
    groups.forEach(g => { const e = bySlug.get(slug(g.name)); if (e) g.suburbs.forEach(s => bySlug.set(slug(s), e)); });
    // "st-clair" opens Saint Clair too
    list.forEach(e => { if (e.slug.startsWith('saint-')) bySlug.set('st-' + e.slug.slice(6), e); });
    $('pick').innerHTML = '<option value="">All suburbs</option>' + list.map(e => `<option value="${esc(e.slug)}">${esc(e.name)}</option>`).join('');
    $('whoBox').hidden = false;
    return list;
  }
  const subList = line => `<div class="find"><label for="q" class="small">Find a suburb</label><input id="q" type="search" placeholder="Start typing a suburb" autocomplete="off"></div>
    <ul class="subs" id="subList">${E.map(e => `<li data-n="${esc(findWords(e))}"><a href="#${esc(e.slug)}"><b>${esc(e.name)}</b><span>${line(e)}</span></a></li>`).join('')}</ul>
    <p class="small" id="noMatch" hidden>No suburb matches that. Suburbs with no home sales in the past year are not listed.</p>`;
  function wireFind() {
    const q = $('q'); if (!q) return;
    q.addEventListener('input', () => { const v = plainWords(q.value.trim()); let n = 0; document.querySelectorAll('#subList li').forEach(li => { const ok = !v || li.dataset.n.includes(v); li.hidden = !ok; n += ok; }); $('noMatch').hidden = n > 0; });
  }

  /* ───────── the teaser and the wall ───────── */
  function teaser(note) {
    mode = 'teaser'; E = entries(D.suburbs, null);
    $('kick').textContent = 'Dunedin Sales Report'; $('h1').textContent = 'What sold in Dunedin this year';
    const figs = [[(+D.homes || 0).toLocaleString('en-NZ'), 'homes sold across Dunedin'], [D.median ? money(D.median) : 'n/a', 'home median across Dunedin'], [D.days != null ? D.days + ' days' : 'n/a', 'median time to sell']];
    main.innerHTML = `<section class="band"><div class="wrap">
      ${note ? `<p class="err" role="status">${esc(note)}</p>` : ''}
      <p class="lede">Every home sold in every Dunedin suburb over the 12 months to ${esc(longDate(D.to))}, with prices, photos and a chart for your suburb. Free, from ${esc(privacyName)}.</p>
      <div class="figs">${figs.map(([v, k]) => `<div class="fg"><div class="v">${esc(v)}</div><div class="k">${esc(k)}</div></div>`).join('')}</div>
      <h2 style="margin-top:28px">Pick your suburb</h2>${subList(e => plural(e.n, 'home sale', 'home sales') + (e.note ? ' · ' + esc(e.note) : ''))}
    </div></section>
    <section class="band alt" id="wallBand"><div class="wrap"><div class="wall" id="wall"></div><div class="wall txt" id="txPanel" hidden></div></div></section>`;
    wireFind();
    // (078) under the emailed-report form: the sale texts on their own (a name and a mobile, no email). Only while texts are on and the
    // door takes the sign-up (signup), and never on a device that already holds a report link: they have the card in their own report.
    const T = D.texts || {};
    if (T.on === true && T.signup === true && T.ask && T.ask.button && E.length && !kept.get()) {
      panel = X.signup($('txPanel'), { E, ask: T.ask, panel: true, contact: (D.look || {}).contact, off: () => { panel = null; $('txPanel').innerHTML = `<p class="err" role="alert">${esc(X.PAUSED)}</p><p style="margin:0">The emailed report above is still open to you.</p>`; } });
      $('txPanel').hidden = false;
    }
  }
  let lastForm = null, panel = null;
  // (110) the name typed on this phone, for "Use a different email" on another day
  const NAME = 'mreSalesName', nameGet = () => { try { return JSON.parse(localStorage.getItem(NAME)) || {}; } catch (e) { return {}; } }, nameSet = v => { try { if (v) localStorage.setItem(NAME, JSON.stringify(v)); else localStorage.removeItem(NAME); } catch (e) { } };
  // other: (110) "Use a different email", in the message at the top of a report (o: em, one typed already). The form again, like any other time
  function wall(focus, other) {
    const e = cur, box = $(other ? 'inWall' : 'wall'); if (!box) return;
    // a suburb chosen while typing keeps what was typed
    const was = $('wallForm'); if (other) lastForm = Object.assign({ first_name: D.first_name }, nameGet(), { email: other.em }); else if (was) lastForm = Object.assign({}, lastForm, { first_name: was.elements.first_name.value, last_name: was.elements.last_name.value, email: was.elements.email.value });
    // (110) next: under the report of someone from Tim's emails, for next time
    const next = !!D.reader, GO = next ? 'Email me my link' : 'Show me the report';
    box.innerHTML = (other ? `<h2 id="wallH">Use a different email</h2><p class="small">Your report starts afresh with it. Anything you've asked for already still stands, but won't show here.</p>` : next ? `<h2 id="wallH">Want this for next time?</h2><p class="small">Leave your name and email and we'll send you a link of your own. You can have texts about sales near you, too.</p>`
      : `<div class="lockline"><b>${e ? esc(plural(e.n, 'home sale', 'home sales') + ' in ' + e.name) : 'Every sale, suburb by suburb'}</b><br>Addresses, prices and photos, all free.</div>
      <h2 id="wallH">See the full report now</h2><p class="small">It opens as soon as you tap. We'll email you the link too.</p>`) + `
      <form id="wallForm" novalidate>
        <div class="split"><div><label class="f" for="fn">First name</label><input class="t" id="fn" name="first_name" autocomplete="given-name" required maxlength="60"></div>
        <div><label class="f" for="ln">Last name</label><input class="t" id="ln" name="last_name" autocomplete="family-name" required maxlength="60"></div></div>
        <label class="f" for="em">Email</label><input class="t" id="em" name="email" type="email" autocomplete="email" inputmode="email" required maxlength="254">
        ${next ? '' : `<fieldset><legend>I'm mainly (optional)</legend><div class="seg">${[['buying', 'Buying'], ['selling', 'Selling'], ['curious', 'Just curious']].map(([v, t]) => `<label><input type="radio" name="mainly" value="${v}">${t}</label>`).join('')}</div></fieldset>
        <div class="chk"><input type="checkbox" id="ok" name="wants"><label for="ok" id="okWords">I'd also like ${tim1()}'s monthly Dunedin market update. You can say yes to it on your report.</label></div>`}
        <div class="hp" aria-hidden="true"><label for="website">Leave this empty</label><input type="text" id="website" name="website" tabindex="-1" autocomplete="off"></div>
        <p class="err" id="wallErr" role="alert" hidden></p>
        <div class="ask" id="nameAsk" hidden><p id="nameQ"></p><div class="row"><button class="btn ghost" type="button" id="nameFix">Fix my name</button><button class="btn" type="button" id="nameYes">Yes, that's my name</button></div></div>
        <button class="btn" type="submit" id="wallGo" style="width:100%">${GO}</button>${other ? '<button class="btn ghost" type="button" id="inNo" style="width:100%;margin-top:8px">Cancel</button>' : ''}
        <p class="small" style="margin-top:10px">${esc(privacyName)} at McGuire Real Estate keeps your details to send you this report and to follow up about it.${next ? '' : ' The market update is only sent if you say yes to it on your report.'}</p>
      </form>`;
    if (lastForm) { const f = $('wallForm'); ['first_name', 'last_name', 'email'].forEach(k => { f.elements[k].value = lastForm[k] || ''; }); }
    // (071) the name question: asked once a send, when a name looks like initials. "Yes" sends the names as typed.
    let nameOk = '';
    $('nameFix').addEventListener('click', () => { $('nameAsk').hidden = true; $('fn').focus(); });
    // (review) the send itself, so "Yes, that's my name" works where requestSubmit() is missing (iOS Safari before 16)
    const send = async () => {
      const f = $('wallForm'), err = $('wallErr'), go = $('wallGo');
      const v = { action: 'signup', first_name: cleanName(f.elements.first_name.value), last_name: cleanName(f.elements.last_name.value), email: f.elements.email.value.trim(),
        mainly: (f.querySelector('input[name="mainly"]:checked') || {}).value || '', wants: !!(f.elements.wants && f.elements.wants.checked), via, tag: myTag(), stamp: '', now: true, old: other ? token : undefined,   // 110: now: this page can open the report at once; old: the code it had, for Tim's notes only
         website: f.elements.website.value };
      const miss = nameMiss(v.first_name, v.last_name) || (v.email.length > 254 || !EMAIL_OK.test(v.email.toLowerCase()) ? 'Please check your email address' : '');
      $('nameAsk').hidden = true;
      if (miss) { err.textContent = miss; err.hidden = false; return; }
      err.hidden = true;
      if ((initials(v.first_name) || initials(v.last_name)) && nameOk !== v.first_name + '\n' + v.last_name) {
        $('nameQ').innerHTML = `<b>Just checking: is "${esc(v.first_name + ' ' + v.last_name)}" your full name?</b>`;
        $('nameAsk').hidden = false; $('nameYes').focus();
        return;
      }
      nameOk = '';
      go.disabled = true; go.textContent = next ? 'One moment…' : 'Opening your report…';
      v.stamp = await freshStamp(); lastForm = v;
      let j = await call(v);
      if (j && j.reason === 'busy') { await pause(1500); j = await call(v); }
      if (j && j.ok === true && !TOKEN.test(j.token || '')) { if (other) { D.mail = { to: v.email.toLowerCase() }; welcome(); } else sent(v); return; }   // a door from before 110: the link is only in the email
      if (j && j.ok === true) { const t = j.token; j = await goIn(t); if (token === t) nameSet({ first_name: v.first_name, last_name: v.last_name }); }
      if (j === true) return;
      // (drawn again meanwhile, when they chose a suburb: it is said on the form that is there now)
      const b = $('wallGo'), e = $('wallErr'); if (!b) return;
      b.disabled = false; b.textContent = GO; e.textContent = sorry(j); e.hidden = false;
    };
    $('wallForm').addEventListener('submit', ev => { ev.preventDefault(); send(); });
    $('nameYes').addEventListener('click', () => { const f = $('wallForm'); nameOk = cleanName(f.elements.first_name.value) + '\n' + cleanName(f.elements.last_name.value); $('nameAsk').hidden = true; send(); });
    if (focus) { $('wallBand').scrollIntoView({ block: 'start' }); }
  }
  // (110) in at once, with this phone's own code. True when they are in; else why not (the form is still there, as they filled it in)
  async function goIn(t) {
    const ask = { action: 'report', token: t };
    let j = await call(ask);
    if (j && j.reason === 'busy') { await pause(1500); j = await call(ask); }
    // taken for a robot (a page left open for days, say), so nothing was kept: a new stamp, and they tap again
    if (j && j.reason === 'closed') { const o = await call({ action: 'open' }); if (o && o.ok === true) X.setStamp(o.stamp); return { ok: false, reason: 'error' }; }
    token = t; before = ''; kept.set(t); panel = null; txDone(); txStoppedNow = txAlready = false; history.replaceState(null, '', location.pathname + location.search + location.hash);   // the suburb they chose stays
    if (!j || j.ok !== true) { failed(j); return true; }   // the report itself didn't load just now: "Try again" opens it
    D = j; look(j.look); report(); hello();
    return true;
  }
  function hello() { const b = $('inBand'); if (!b) { window.scrollTo(0, 0); return; } b.scrollIntoView({ block: 'start' }); $('inH').focus({ preventScroll: true }); }
  function sent(v) {
    // (078) one way in at a time: their own report has the texts card
    if ($('txPanel')) $('txPanel').hidden = true;
    $('wall').innerHTML = `<div class="sent" role="status"><h2 tabindex="-1" id="sentH">Check your email, ${esc(v.first_name)}</h2>
      <p>We've sent your link to <b>${esc(v.email)}</b>. It opens the full report on any device, and it keeps working, so you can come back any time.</p>
      <p class="small">It can take a minute or two. If it isn't there, check your spam or promotions folder.</p>
      <p><button class="btn ghost" type="button" id="again">Send it again</button> <button class="btn ghost" type="button" id="other">Use a different email</button></p><p class="small" id="againMsg" role="status"></p></div>`;
    $('sentH').focus();
    $('again').addEventListener('click', async () => { $('again').disabled = true; lastForm.stamp = await freshStamp(); const j = await call(lastForm); $('againMsg').textContent = j && j.ok ? 'Sent again.' : sorry(j); });
    $('other').addEventListener('click', () => { if ($('txPanel')) $('txPanel').hidden = !panel; wall(); });
  }

  /* ───────── the report ───────── */
  const isRecent = x => x.d > cutISO;
  const inSel = x => sel.type === 'recent' ? isRecent(x) : x.p >= sel.lo && x.p <= sel.hi;
  function scale(e) {
    const ps = e.R.map(x => x.p), span = qtl(ps, .97) - qtl(ps, .03);
    const step = span <= 900000 ? 100000 : span <= 2200000 ? 200000 : 500000;
    let lo = Math.floor(qtl(ps, .03) / step) * step, hi = Math.ceil(qtl(ps, .97) / step) * step; if (hi <= lo) hi = lo + step;
    const nb = Math.min(Math.round((hi - lo) / step), 7);
    bands = Array.from({ length: nb }, (_, i) => { const a = lo + i * step, b = a + step, first = i === 0, last = i === nb - 1;
      return { lo: first ? 0 : a, hi: last ? Infinity : b, label: nb === 1 ? 'All prices' : first ? 'Up to ' + short(b) : last ? short(a) + ' and over' : short(a) + ' to ' + short(b),
        long: nb === 1 ? 'at any price' : first ? 'for up to ' + money(b) : last ? 'for ' + money(a) + ' or more' : 'for between ' + money(a) + ' and ' + money(b) }; })
      .map(b => Object.assign(b, { n: e.R.filter(x => x.p >= b.lo && x.p <= b.hi).length })).filter(b => b.n);
  }
  function report() {
    mode = 'report';
    const rows = (D.rows || []).filter(r => Array.isArray(r) && r.length >= 10 && +r[4] > 0);
    const R = rows.map(r => ({ id: String(r[0]), a: String(r[1] || ''), s: String(r[2] || ''), d: String(r[3] || '').slice(0, 10), p: +r[4], b: r[5] == null ? null : +r[5], f: r[6] == null ? null : +r[6], l: r[7] == null ? null : +r[7], t: r[8] == null ? null : +r[8], ph: +r[9] || 0 }));
    D.R = R; D.latest = R.length ? R[0].d : D.to;
    const c = new Date(D.to + 'T12:00:00'); c.setMonth(c.getMonth() - 3); cutISO = c.toISOString().slice(0, 10);
    E = entries(null, R); DMED = R.length ? med(R.map(x => x.p)) : 0;
    // (077) from a text: open on the suburb it was about (a #suburb in the address wins)
    if (landOn) { const e = E.find(x => x.name === landOn); if (e && !hashSlug()) history.replaceState(null, '', location.pathname + location.search + '#' + e.slug); landOn = ''; }
    dropFrom(); welcome();
    route();
    moreSteps(); partTwo();
  }
  // (140) part two, "The market" (market-report/, a page of its own beside this one): two tabs under the top bar, while Tim has it on. It opens with what
  // this phone already holds (their link, or the tag of one of Tim's emails), on the suburb they are looking at
  let twoAsked = false;
  async function partTwo() {
    if (twoAsked) { $('parts').hidden = !$('parts').dataset.on; return; } twoAsked = true;
    let t = null; try { const r = await fetch(C.fn.replace(/sales-report$/, 'market-report'), { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: C.key }, body: '{"action":"part"}' }); t = await r.json(); } catch (e) { }
    if (!t || t.on !== true || mode !== 'report') return;
    $('parts').dataset.on = '1'; $('parts').hidden = false;
    $('partM').addEventListener('click', () => { try { if (cur) sessionStorage.setItem('mreMarketSuburb', cur.name); else sessionStorage.removeItem('mreMarketSuburb'); } catch (e) { } });
  }
  /* ───────── (110) "You're in": at the top of the report on the phone that gave the email, until it is closed or this phone opens the emailed link ───────── */
  const HI = 'mreSalesHi', hiKey = m => token.slice(0, 8) + ':' + m.to;
  const hiShut = m => { try { return localStorage.getItem(HI) === hiKey(m); } catch (e) { return false; } };
  // o: again (asked for once more), other (the form for a different email; em, one typed already), err. What it says is so whether or not that
  // address has had its 3 for today: the door doesn't say, as that would tell a stranger the email is known
  function welcome(o) {
    o = o || {}; const m = D.mail; let b = $('inBand');
    if (!m || !m.to || (!o.other && hiShut(m))) { if (b) b.remove(); return; }
    if (!b) { main.insertAdjacentHTML('beforebegin', '<section class="band" id="inBand"><div class="wrap"><div class="in-box" id="inBox"></div></div></section>'); b = $('inBand'); }
    if (o.other) { $('inBox').innerHTML = '<div id="inWall"></div>'; wall(false, o); $('inNo').addEventListener('click', () => { welcome(); if ($('inOther')) $('inOther').focus(); }); $('em').focus(); return; }
    const to = `<b>${esc(m.to)}</b>`, name = D.first_name ? ', ' + esc(D.first_name) : '';
    $('inBox').innerHTML = `<button class="in-x" type="button" id="inX" aria-label="Close this message">×</button><h2 tabindex="-1" id="inH">You're in${name}. Here's your report.</h2>
      ${m.failed ? `<p class="err" role="status">The email with your link to ${to} didn't go. Send it again, so you can come back any time.</p>`
        : `<p role="status">${o.again ? `Another is on its way to ${to}, unless it has had 3 from us today.` : `Your link to come back any time goes to ${to}.`}</p><p class="small">If it isn't there in a few minutes, look in junk, spam or promotions.</p>`}
      <div class="row"><button class="btn ghost" type="button" id="inAgain">Send it again</button><button class="btn ghost" type="button" id="inOther">Use a different email</button></div>
      <p class="err" id="inErr" role="alert"${o.err ? '' : ' hidden'}>${esc(o.err || '')}</p>`;
    $('inX').addEventListener('click', () => { try { localStorage.setItem(HI, hiKey(m)); } catch (e) { } b.remove(); });
    $('inAgain').addEventListener('click', async () => {
      const btn = $('inAgain'), ask = { action: 'text_email', token, email: m.to };
      btn.disabled = true; btn.textContent = 'Sending…';
      let j = await call(ask);
      if (j && j.reason === 'busy') { await pause(1500); j = await call(ask); }
      if ($('inAgain') !== btn) return;
      if (!j || j.ok !== true) return welcome({ err: sorry(j) });
      // no "now": this phone itself has opened the emailed link (in another tab, say), so there is nothing to send. Opened anywhere else, the
      // door answers as it always did: a phone that only typed the email is never told
      D.mail = j.now === true ? { to: m.to, failed: j.mailed === false } : null; welcome({ again: true });
    });
    $('inOther').addEventListener('click', () => welcome({ other: true }));
  }
  // (110) a reader from Tim's emails: a line to the form under the report
  const nextLink = () => D.reader ? '<p class="small" id="nextP" style="margin:14px 0 0">Want this for next time? <button class="linkbtn" type="button" id="nextGo">Get a link of your own</button></p>' : '';
  document.addEventListener('click', ev => { if (ev.target.closest('#nextGo') && $('wall')) { $('wall').scrollIntoView({ block: 'start' }); $('fn').focus({ preventScroll: true }); } });
  /* ───────── Tim's contact details: always in view in the bar along the foot (contact-bar.js, Tim, 30 Dec 2026: never under the suburb's figures,
     where they read as his), and "Save my contact" (112) again beside his photo. The file comes from the contact-card door, which reads it from
     About and contact each time. Nobody is told of a tap ───────── */
  function contactBar(c) {
    const k = c.card, foot = $('svFoot'), root = /\/sales-report$/.test(C.fn || '') && k ? C.fn.replace(/\/sales-report$/, '') : '', href = root ? window.CBAR.href(root, c.name) : '';
    const pic = /^profile\/[A-Za-z0-9._-]{1,80}$/.test(String(c.photo_path || '')) ? C.pub + c.photo_path : '';
    window.CBAR.show({ name: c.name, company: (k && k.company) || 'McGuire Real Estate', phone: c.phone, email: c.email, pic, href });
    foot.innerHTML = href ? `<div class="row"><a class="btn ghost" id="svGo2" href="${esc(href)}">Save my contact</a></div><p class="small sv-how" id="svHow" role="status" hidden></p>` : '';
    if (href) $('svGo2').addEventListener('click', () => setTimeout(() => { $('svHow').textContent = window.CBAR.how(); $('svHow').hidden = false; }, 400));
  }
  function landing() {
    cur = null; $('pick').value = '';
    $('kick').textContent = 'Dunedin Sales Report'; $('h1').textContent = 'A year of home sales, suburb by suburb';
    const days = D.R.filter(x => x.t != null).map(x => x.t);
    const figs = [[D.R.length.toLocaleString('en-NZ'), 'homes sold across Dunedin in the past year'], [money(DMED), 'home median across Dunedin'], [String(E.length), 'suburbs and areas with sales'], [days.length ? Math.round(med(days)) + ' days' : 'n/a', 'median time to sell']];
    main.innerHTML = `<section class="band"><div class="wrap"><p class="lede">${D.first_name ? 'Hi ' + esc(D.first_name) + '. ' : ''}Pick a suburb to see every home that sold there over the 12 months to ${esc(longDate(D.to))}: the key figures, a chart of prices, the most recent sales with photos, and the full list.</p>
      <div class="figs">${figs.map(([v, k]) => `<div class="fg"><div class="v">${esc(v)}</div><div class="k">${esc(k)}</div></div>`).join('')}</div>
      <div id="txCard"></div>${nextLink()}
      ${subList(e => plural(e.R.length, 'sale', 'sales') + (e.R.length > 2 ? ' · median ' + money(med(e.R.map(x => x.p))) : '') + (e.note ? ' · ' + esc(e.note) : ''))}</div></section>`;
    wireFind(); textsCard();
  }
  function suburb(e) {
    cur = e; showAll = false; scale(e); sel = { type: 'recent', key: 'recent' }; $('pick').value = e.slug;
    const R = e.R, multi = e.subs.length > 1, nm = e.name, days = R.filter(x => x.t != null).map(x => x.t), rec = R.filter(isRecent);
    $('kick').textContent = 'Dunedin Sales Report · ' + nm; $('h1').textContent = 'A year of home sales in ' + nm;
    const figs = [[String(R.length), R.length === 1 ? 'home sold in the past year' : 'homes sold in the past year'], [R.length > 2 ? money(med(R.map(x => x.p))) : 'n/a', R.length > 2 ? 'home median' : 'home median (too few sales)'],
      [days.length > 2 ? Math.round(med(days)) + ' days' : 'n/a', 'median time to sell'], [money(DMED), 'home median across Dunedin']];
    const tr = (label, h, me) => { const dy = h.filter(x => x.t != null).map(x => x.t); return `<tr${me ? ' class="me"' : ''}><td>${label}</td><td class="n">${h.length}</td><td class="n">${h.length > 2 ? money(med(h.map(x => x.p))) : 'n/a'}</td><td class="n">${dy.length > 2 ? Math.round(med(dy)) : 'n/a'}</td></tr>`; };
    const th = c => `<thead><tr><th>${c}</th><th class="n">Homes sold</th><th class="n">Median</th><th class="n">Days to sell</th></tr></thead><tbody>`;
    const side = multi ? th('Suburb') + e.subs.map(s => tr(esc(s), R.filter(x => x.s === s))).join('') + tr('The area', R, true) + '</tbody>'
      : th('Bedrooms') + [[1, '1 bedroom'], [2, '2 bedrooms'], [3, '3 bedrooms'], [4, '4 bedrooms'], [5, '5 or more']].map(([n, l]) => [l, R.filter(x => x.b != null && (n === 5 ? x.b >= 5 : x.b === n))]).filter(([, h]) => h.length).map(([l, h]) => tr(l, h)).join('')
        + (R.some(x => x.b == null) ? tr('Not recorded', R.filter(x => x.b == null)) : '') + tr('All homes', R, true) + '</tbody>';
    const ps = R.map(x => x.p);
    main.innerHTML = `<section class="band"><div class="wrap">
      <p class="lede">Every home that sold in ${esc(nm)} over the 12 months to ${esc(longDate(D.to))}${multi ? ' (' + esc(e.subs.join(', ')) + ', counted together because buyers treat them as one market)' : ''}. The most recent sales are picked out, and you can switch to any price band.</p>
      <div class="figs">${figs.map(([v, k]) => `<div class="fg"><div class="v">${esc(v)}</div><div class="k">${esc(k)}</div></div>`).join('')}</div>
      <div id="txCard"></div>${nextLink()}
      <div id="chart" style="margin-top:22px"></div><p class="saleat" id="saleAt" role="status" aria-live="polite"></p>
    </div></section>
    <section class="band alt"><div class="wrap">
      <h2 id="tilesH">The most recent sales</h2>
      <p class="small" style="max-width:44em">Choose the last three months, or a price band, and the tiles and the chart follow. Condition, outlook, sun and layout vary a great deal from home to home, so read these as a guide to the market and not as a match for any one home.</p>
      <div class="chips" id="chips" role="group" aria-label="Which sales to show">${`<button type="button" data-k="recent">Last 3 months<small>${rec.length}</small></button>` + bands.map((b, i) => `<button type="button" data-k="${i}">${esc(b.label)}<small>${b.n}</small></button>`).join('')}</div>
      <p class="small" id="tilesNote"></p><div class="tiles" id="tiles"></div><button class="btn ghost" type="button" id="moreTiles" hidden style="margin-top:16px"></button>
    </div></section>
    <section class="band"><div class="wrap two">
      <div><h2>How ${esc(nm)} ${multi ? 'have' : 'has'} been selling</h2>
        ${days.length > 2 ? `<p>Half of the homes with a recorded selling time sold within ${Math.round(med(days))} days of being listed, and ${days.filter(d => d <= 21).length} of those ${days.length} sold within three weeks.</p>` : ''}
        <p>${rec.length ? `${plural(rec.length, 'home', 'homes')} sold in the last three months, against ${R.length} over the whole year.` : 'No home has sold here in the last three months.'}</p>
        ${R.length > 2 ? `<p>The home median here is ${money(med(ps))}, against ${money(DMED)} across Dunedin.</p>` : ''}
        ${ps.length > 1 ? `<p>Homes sold for between ${money(Math.min(...ps))} and ${money(Math.max(...ps))}. That spread reflects how much size, outlook and presentation vary from one home to the next.</p>` : ''}</div>
      <div><h2>${multi ? 'Suburb by suburb' : 'By bedrooms'}</h2><p class="small">A median is shown once more than two have sold.</p><div class="scroll"><table class="t">${side}</table></div></div>
    </div></section>
    <section class="band alt"><div class="wrap"><h2>Every home sold in the past year</h2>
      <p class="small" style="max-width:44em">Newest first. The sales picked out above carry a red edge.</p>
      <details id="allD"${R.length <= 60 ? ' open' : ''}><summary>All ${R.length} sales</summary><div class="scroll"><table class="t" id="tAll"></table></div></details>
    </div></section>`;
    feature(); textsCard();
    // the suburb looked at is noted on their sign-up (Tim's "Suburbs looked at"), once a visit
    if (!seenSuburb.has(e.slug)) { seenSuburb.add(e.slug); photos([], e.slug); }
  }
  const tileHtml = x => {
    const urls = P[x.id];
    const ph = x.ph && urls && urls.length ? `<button type="button" class="ph" data-id="${esc(x.id)}" aria-label="${esc('See the ' + plural(urls.length, 'photo', 'photos') + ' of ' + x.a)}"><img src="${esc(urls[0])}" alt="${esc(x.a)}" loading="lazy"></button>`
      : `<div class="ph none" data-id="${esc(x.id)}">${x.ph ? 'Loading the photo…' : 'No photo'}</div>`;
    return `<article class="tile">${ph}<div class="in"><h3>${esc(x.a)}</h3><div class="small">${cur.subs.length > 1 ? esc(x.s) + ' · ' : ''}sold ${esc(date(x.d))}</div><div class="p">${money(x.p)}</div>`
      + `<div class="small">${x.t != null ? 'Sold in ' + x.t + ' days' : 'Days to sell not recorded'}${urls && urls.length > 1 ? ' · ' + urls.length + ' photos' : ''}</div>`
      + `<dl><dt>Bedrooms</dt><dd>${x.b ?? 'n/a'}</dd><dt>Floor</dt><dd>${x.f ? Math.round(x.f) + ' m²' : 'n/a'}</dd><dt>Land</dt><dd>${land(x.l)}</dd></dl></div></article>`;
  };
  function feature() {
    const recent = sel.type === 'recent';
    const F = cur.R.filter(inSel).sort(recent ? ((a, b) => a.d < b.d ? 1 : a.d > b.d ? -1 : 0) : ((a, b) => a.p - b.p || (a.d < b.d ? 1 : -1)));
    $('tilesH').textContent = recent ? 'The most recent sales' : 'Sales ' + sel.long.replace(/^for /, '');
    $('tilesNote').textContent = F.length ? `${plural(F.length, 'home', 'homes')} sold ${recent ? 'in the last three months, newest first' : sel.long + ' in the past year, from the lowest price to the highest'}.` : 'No home has sold here in the last three months. Choose a price band to see the year\'s sales.';
    const lim = showAll ? F.length : 12, shown = F.slice(0, lim);
    $('tiles').innerHTML = shown.map(tileHtml).join('');
    $('moreTiles').hidden = F.length <= lim; $('moreTiles').textContent = 'Show all ' + F.length;
    document.querySelectorAll('#chips button').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.k === sel.key)));
    $('chart').innerHTML = MK.yearSales(cur.R.map(x => ({ id: x.id, price: x.p, date: x.d, label: x.a + (cur.subs.length > 1 ? ', ' + x.s : ''), on: inSel(x) })),
      { from: D.from, to: D.to, shade: recent ? { from: cutISO } : { lo: sel.lo, hi: sel.hi === Infinity ? null : sel.hi }, onWords: recent ? 'Sold in the last three months' : 'Sold ' + sel.long, restWords: 'Every other home sold' });
    $('saleAt').textContent = '';
    const head = '<thead><tr><th>Address</th><th class="n">Sold</th><th class="n">Price</th><th class="n">Floor</th><th class="n hide-s">Land</th><th class="n hide-s">Beds</th><th class="n hide-s">Days</th></tr></thead>';
    $('tAll').innerHTML = head + '<tbody>' + cur.R.map(x => `<tr${inSel(x) ? ' class="hl"' : ''}><td>${esc(x.a)}${cur.subs.length > 1 ? `<div class="small">${esc(x.s)}</div>` : ''}</td><td class="n">${esc(date(x.d))}</td><td class="n">${money(x.p)}</td><td class="n">${x.f ? Math.round(x.f) + ' m²' : 'n/a'}</td><td class="n hide-s">${land(x.l)}</td><td class="n hide-s">${x.b ?? 'n/a'}</td><td class="n hide-s">${x.t ?? 'n/a'}</td></tr>`).join('') + '</tbody>';
    const want = shown.filter(x => x.ph && !P[x.id] && !askedPhotos.has(x.id)).map(x => x.id);
    for (let i = 0; i < want.length; i += 24) photos(want.slice(i, i + 24), cur.slug);
  }
  async function photos(ids, sub) {
    ids.forEach(id => askedPhotos.add(id));
    if (D.reader && !ids.length) return;   // 110: nothing is kept about a reader, so there is nothing to note
    const j = await call(D.reader ? { action: 'photos', from: D.reader, ids } : { action: 'photos', token, ids, suburb: sub });
    if (!j || j.ok !== true) { ids.forEach(id => { P[id] = []; }); }
    else ids.forEach(id => { P[id] = Array.isArray(j.photos && j.photos[id]) ? j.photos[id] : []; });
    if (cur && ids.length) ids.forEach(id => { const el = document.querySelector(`#tiles [data-id="${CSS.escape(id)}"]`), x = cur.R.find(r => r.id === id); if (el && x) el.closest('.tile').outerHTML = tileHtml(x); });
  }

  /* ───────── (071) "Know what's sold near you" ───────── */
  // The card under the headline figures: not asked (their suburbs, their mobile, the button and the consent words the database keeps),
  // waiting (texted, the link in the text turns it on), on (with "Change suburbs" and "Stop texts"), stopped (the button again).
  // Shown only when the door says texts are on (the switch, and texting set up). Nothing here is ever sent without their tap.
  // (second review) While texts are off, someone whose texts are on or waiting still sees the card's "Stop texts" (only that). A first
  // text that didn't go (texted false): the form again, with "We couldn't send the text. Please try again." A number this request
  // texted before (already texted): no second text, "We've already texted that number. Tap the link in that text to turn it on." A number
  // that asked us to stop says so on the card.
  const TX_RETRY = 'We couldn\'t send the text. Please try again.', TX_AGAIN = 'We\'ve already texted that number. Tap the link in that text to turn it on.';
  // (077) One or more suburbs: the one looked at is chosen to start with; the rest are ticked under "Add more suburbs". txPick: chosen and
  // not sent yet (null: nothing touched); txList: the list is open; txMob: the mobile typed so far, kept after a change or a message.
  let txEdit = false, txAlready = false, txStoppedNow = false, txPick = null, txList = false, txMob = null;
  const txHas = T => (Array.isArray(T.suburbs) && T.suburbs.length ? T.suburbs : T.suburb ? [T.suburb] : []);
  // (131) the time of the Saturday text: the times come from the door (none from an older one, and then nothing is offered). One tap keeps it
  const txAt = h => h > 12 ? h - 12 + 'pm' : h + 'am', txHour = T => T.hour || 11;
  const txTimes = (T, kept) => !T.hours ? '' : `<p class="small" id="txTL" style="margin:14px 0 6px">What time on Saturday suits you?</p><div class="chips" id="txTimes" role="group" aria-labelledby="txTL">${T.hours.map(h => `<button type="button" data-hour="${h}" aria-pressed="${h === txHour(T)}">${txAt(h)}</button>`).join('')}</div><p class="small" role="status" style="margin:0">${kept ? 'Saved.' : ''}</p>`;
  const txTimed = go => document.querySelectorAll('#txTimes button').forEach(b => b.addEventListener('click', () => go({ hour: b.dataset.hour }, b)));
  const txFocus = () => { const b = document.querySelector('#txTimes [aria-pressed="true"]'); if (b) b.focus({ preventScroll: true }); };
  const txDone = () => { txEdit = false; txPick = null; txList = false; txMob = null; };
  function textsCard(msg, kept) {
    const box = $('txCard'), T = D.texts || {};
    if (!box) return;
    if (D.reader) { box.innerHTML = ''; return; }   // 110: asked once they have a link of their own
    const st = T.state;
    if (T.on !== true) {
      const h = T.ask && T.ask.heading ? `<h3>${esc(T.ask.heading)}</h3>` : '';
      if (h && (st === 'on' || st === 'waiting')) {
        box.innerHTML = `<div class="card txt" id="txBox">${h}${msg ? `<p class="err" role="alert">${esc(msg)}</p>` : ''}<div class="row"><button class="btn ghost" type="button" id="txStop">Stop texts</button></div></div>`;
        $('txStop').addEventListener('click', async () => {
          $('txStop').disabled = true;
          const j = await call({ action: 'texts', token, stop: true });
          if (j && j.texts) D.texts = j.texts;
          if (!j || j.ok !== true) return textsCard(sorry(j));
          txStoppedNow = true; textsCard();
        });
      } else box.innerHTML = h && txStoppedNow && st === 'stopped' ? `<div class="card txt" id="txBox">${h}<p class="ok" role="status">Texts are off.</p></div>` : '';
      return;
    }
    if (!T.ask || !T.ask.button) { box.innerHTML = ''; return; }
    const A = T.ask, failed = st === 'waiting' && T.texted === false;
    if (failed && !msg) msg = TX_RETRY;
    // (second review) one with no sale left in the year stays chosen until they take it off
    const had = txHas(T);
    const pick = txPick || (had.length ? had : cur ? [cur.name] : []), PK = X.picker(E, pick, txList), select = PK.html;
    // (078) opened with the emailed link of a sale texts' sign-up (hidden): the page isn't told the mobile, and can't change it
    const own = T.hidden === true, ask = (more) => `${select}
      ${own ? '<p class="small" id="txOwn">Texts go to the mobile that signed up. To change it, open the link in one of our texts on that phone.</p>' : `<label class="f" for="txMo">Your mobile</label><input class="t" id="txMo" type="tel" autocomplete="tel" inputmode="tel" maxlength="20" placeholder="021 123 4567" value="${esc(txMob != null ? txMob : T.mobile || '')}">`}
      ${more || ''}<p class="err" id="txErr" role="alert"${msg ? '' : ' hidden'}>${esc(msg || '')}</p>
      <div class="row"><button class="btn" type="button" id="txGo">${esc(A.button)}</button></div>
      <p class="fine">${esc(A.words)}</p>`;
    let inner;
    if (st === 'on' && !txEdit) {
      inner = `<p class="ok" role="status">Texts on for ${esc(andList(txHas(T)))}.</p>${msg ? `<p class="err" role="alert">${esc(msg)}</p>` : ''}${txTimes(T, kept)}
        <div class="row"><button class="btn ghost" type="button" id="txChange">Change suburbs</button><button class="btn ghost" type="button" id="txStop">Stop texts</button></div>`;
    } else if (st === 'on') {
      inner = `${select}<p class="err" id="txErr" role="alert"${msg ? '' : ' hidden'}>${esc(msg || '')}</p>
        <div class="row"><button class="btn" type="button" id="txSave">Save</button><button class="btn ghost" type="button" id="txCancel">Cancel</button></div>
        <p class="fine">${esc(A.words)}</p>`;
    } else if (st === 'waiting' && !txEdit && !failed) {
      inner = `<p class="ok" role="status">${txAlready ? esc(TX_AGAIN) : 'We\'ve texted you. Tap the link in the text to turn it on.'}</p>${msg ? `<p class="err" role="alert">${esc(msg)}</p>` : ''}
        ${own ? '' : '<p class="small">Not the right number? <button class="linkbtn" type="button" id="txAgain">Use a different number</button></p>'}`;
    } else if (own && st === 'stopped') {
      // (078) the emailed link can stop the texts, never turn them back on
      inner = `<p class="small" role="status" id="txOff">Texts are off. This link can't turn them back on: ${X.reach((D.look || {}).contact) || 'get in touch with ' + tim1()}.</p>`;
    } else {
      inner = (st === 'stopped' ? `<p class="small" role="status">${T.number_stopped ? 'That number has asked us to stop texting it.' : 'Texts are off.'}</p>` : `<p>${esc(A.line)}</p><p class="small">${esc(X.note(A))}</p>`) + ask();
    }
    box.innerHTML = `<div class="card txt" id="txBox"><h3>${esc(A.heading)}</h3>${inner}</div>`;
    const go = async (body, btn) => {
      if (btn) btn.disabled = true;
      const j = await call(Object.assign({ action: 'texts', token }, body));
      if (j && j.texts) D.texts = j.texts;
      txAlready = !!(j && j.ok === true && j.already_texted === true);
      // (review) a first text that didn't go: only the failure, with the form to try again (never "We've texted you" above it)
      if (!j || j.ok !== true) { if (btn) btn.disabled = false; if (D.texts && D.texts.state === 'waiting') txEdit = true; textsCard(sorry(j)); return; }
      txDone(); textsCard('', body.hour); if (body.hour) return txFocus();
      const h = $('txBox'); if (h) h.querySelector('[role="status"]')?.setAttribute('tabindex', '-1');
    };
    // (077) the picker: a tick or a chip changes only what is chosen here; nothing is sent before the button
    // (review) kept when they open another suburb too
    if ($('txMo')) $('txMo').addEventListener('input', () => { txMob = $('txMo').value; });
    const keepMo = () => { if ($('txMo')) txMob = $('txMo').value; };
    PK.wire((next, open) => { txPick = next; txList = open; textsCard(); }, keepMo);
    const some = () => { if (pick.length) return true; const e = $('txErr'); e.textContent = 'Please choose at least one suburb.'; e.hidden = false; return false; };
    // suburb: the first, for a door that takes only one (the moment between this page and the door going live)
    const chosen = () => { keepMo(); txPick = pick; return { suburb: pick[0], suburbs: pick }; };
    if ($('txGo')) $('txGo').addEventListener('click', () => {
      if (!some()) return;
      const mo = own ? '' : $('txMo').value.trim();
      if (!own && !nzMobile(mo)) { const e = $('txErr'); e.textContent = MOBILE_BAD; e.hidden = false; $('txMo').focus(); return; }
      go(Object.assign(chosen(), { mobile: mo }), $('txGo'));
    });
    if ($('txSave')) $('txSave').addEventListener('click', () => { if (some()) go(Object.assign(chosen(), { mobile: '' }), $('txSave')); });
    if ($('txChange')) $('txChange').addEventListener('click', () => { txEdit = true; txList = true; textsCard(); ($('txFind') || $('txList').querySelector('input')).focus(); });
    if ($('txCancel')) $('txCancel').addEventListener('click', () => { txDone(); textsCard(); });
    if ($('txAgain')) $('txAgain').addEventListener('click', () => { txEdit = true; textsCard(); $('txMo').focus(); });
    if ($('txStop')) $('txStop').addEventListener('click', () => go({ stop: true }, $('txStop')));
    txTimed(go);
  }

  /* ───────── the optional steps ───────── */
  function moreSteps() {
    let band = $('moreBand');
    if (!band) { main.insertAdjacentHTML('afterend', '<section class="band" id="moreBand"><div class="wrap more-steps" id="moreSteps"></div></section>'); band = $('moreBand'); }
    // (110) a reader from Tim's emails: "Want this for next time?" (the same sign-up), and nothing else
    if (D.reader) { $('moreSteps').innerHTML = '<div class="wall" id="wall"></div>'; wall(); return; }
    const m = D.more || {};
    // on a shared device: forget the link here and go back to the open page
    const forget = `<p class="small forget">Not ${esc(D.first_name || 'you')}? <button class="linkbtn" type="button" id="forget">Forget this link on this device</button></p>`;
    if (m.off) { $('moreSteps').innerHTML = forget; wireForget(); return; }
    // (078) none on file (the sale texts' own way in): the monthly email isn't offered.
    // the market update: asked here only (this page is reached through their own emailed link), with the door's exact words; first
    // when they ticked "I'd also like" on the form. Their tap is the yes ("more" with consent), never the form's tick.
    const ask = D.consent_ask || {}, tim = tim1();
    const upd = m.consent ? `<div class="card" id="updCard"><h3>${tim}'s monthly market update</h3><p class="ok" role="status">Thanks. ${tim} has your yes to the monthly Dunedin market update.</p></div>`
      : ask.button && m.email !== false ? `<div class="card${m.wants ? ' soft upd-first' : ''}" id="updCard"><h3>Would you like ${tim}'s monthly Dunedin market update?</h3>
        <button class="btn" type="button" id="updYes">${esc(ask.button)}</button><p class="small" id="updNote" style="margin-top:8px">${esc(ask.note || '')}</p><p class="err" id="updErr" role="alert" hidden></p></div>`
      // (110) it is an email, so it waits until theirs is confirmed; said only to someone who ticked for it
      : m.wants && D.mail ? `<div class="card soft upd-first" id="updCard"><h3>${tim}'s monthly market update</h3><p>One more step: open the link in the email we've sent you, and say yes there.</p></div>` : '';
    $('moreSteps').innerHTML = (m.wants && !m.consent ? upd : '') + `<div class="card soft"><h3>Want it about your own street?</h3>
      ${m.address ? `<p class="ok" role="status">Thanks. ${esc(privacyName)} has your address.</p>` : `<p>Add your address and when you might move, and ${tim1()} can pick out the sales most like your home for you.</p>`}
      <form id="moreForm" novalidate>${m.address ? '' : '<label class="f" for="ad">Your address</label><input class="t" id="ad" autocomplete="street-address" maxlength="300" placeholder="12 Sample Street, Mornington">'}
      <label class="f" for="wh">Thinking of moving?</label><select class="t" id="wh"><option value="">Choose one</option>${[['soon', 'In the next 6 months'], ['year', 'In 6 to 12 months'], ['watching', 'Just keeping an eye on things']].map(([v, t]) => `<option value="${v}"${m.timing === v ? ' selected' : ''}>${t}</option>`).join('')}</select>
      <p class="err" id="moreErr" role="alert" hidden></p><p class="ok" id="moreOk" role="status" hidden></p>
      <button class="btn" type="submit" id="moreGo" style="margin-top:12px">Save</button></form></div>
      <div class="card"><h3>Prefer a proper written appraisal?</h3><p>${tim1()} will come and see the home. No cost.</p>
      ${m.call ? `<p class="ok" role="status">Thanks. ${tim1()} will call you soon.</p>` : `<button class="btn ghost" type="button" id="callMe">Ask ${tim1()} to call me</button><p class="err" id="callErr" role="alert" hidden></p>`}</div>${m.wants && !m.consent ? '' : upd}${forget}`;
    wireForget();
    $('moreForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      const ad = $('ad') ? $('ad').value.trim() : '', wh = $('wh').value, err = $('moreErr');
      if (!ad && !wh) { err.textContent = 'Add your address or choose when you might move.'; err.hidden = false; return; }
      err.hidden = true; $('moreGo').disabled = true;
      const j = await more({ address: ad || undefined, timing: wh || undefined });
      $('moreGo').disabled = false;
      if (!j.ok) { err.textContent = sorry(j); err.hidden = false; return; }
      D.more = j.more || D.more; moreSteps(); const ok = $('moreOk'); ok.textContent = 'Saved. Thank you.'; ok.hidden = false;
    });
    if ($('updYes')) $('updYes').addEventListener('click', async () => {
      $('updYes').disabled = true; const j = await more({ consent: true });
      if (!j.ok) { $('updYes').disabled = false; $('updErr').textContent = sorry(j); $('updErr').hidden = false; return; }
      D.more = j.more || D.more; moreSteps();
    });
    // (071) with no checked mobile, the button first asks for one (Tim gets it, and it is texted once with their report's link)
    const callGo = async (mobile) => {
      const btn = $('callGo') || $('callMe'); btn.disabled = true;
      const j = await more(mobile === undefined ? { call: true } : { call: true, mobile });
      if (!j.ok) { btn.disabled = false; $('callErr').textContent = sorry(j); $('callErr').hidden = false; return; }
      // (second review) the call's own number: never the sold texts' (the card is not changed by a call)
      if (j.mobile && D.texts) { D.texts.call_mobile = j.mobile.mobile; D.texts.call_checked = j.mobile.checked === true; }
      D.more = j.more || D.more; moreSteps();
    };
    if ($('callMe')) $('callMe').addEventListener('click', () => {
      const T = D.texts || {};
      // 078: hidden, a mobile typed here is not looked at
      if (T.call_checked === true || T.hidden === true) return callGo();
      $('callMe').outerHTML = `<label class="f" for="callMo">Your mobile, so ${tim1()} can call you</label>
        <input class="t" id="callMo" type="tel" autocomplete="tel" inputmode="tel" maxlength="20" placeholder="021 123 4567" value="${esc(T.call_mobile || T.mobile || '')}">
        ${T.on === true && T.ask && T.ask.call_words ? `<p class="fine" id="callWords">${esc(T.ask.call_words)}</p>` : ''}
        <button class="btn" type="button" id="callGo" style="margin-top:12px">Ask ${tim1()} to call me</button>`;
      $('callMo').focus();
      $('callGo').addEventListener('click', () => {
        const mo = $('callMo').value.trim();
        if (!nzMobile(mo)) { $('callErr').textContent = MOBILE_BAD; $('callErr').hidden = false; $('callMo').focus(); return; }
        $('callErr').hidden = true; callGo(mo);
      });
    });
  }
  // (seventh review) "busy": the rows of Tim's records it changes were in use just then (Tim working on the same lead), and nothing was
  // kept. Tried once more by itself after a moment; still busy, they are asked to try again, with their answers still on the form.
  const pause = ms => new Promise(r => setTimeout(r, ms));
  const more = async p => {
    const body = Object.assign({ action: 'more', token }, p);
    let j = await call(body);
    if (j && j.reason === 'busy') { await pause(1500); j = await call(body); }
    return j;
  };
  function wireForget() {
    if (!$('forget')) return;
    $('forget').addEventListener('click', () => { kept.set(''); nameSet(); token = ''; place(null); location.reload(); });
  }

  /* ───────── (078, second part) the pages a text opens ───────── */
  // Y: what the door gave (a text's link, or a kept link with no report behind it yet). Its views: home (one home with its price, and the
  // text's other homes by address only), on ("Your texts are on", also with the texts stopped or paused), own, addr, away (079), email and sent.
  let Y = null, chEdit = false, chPick = null, chList = false;
  const tim1 = () => esc(privacyName.split(' ')[0]);
  const step = (v, em, push) => { place({ s: here().s || undefined, v, em }, push); early(v, { em, focus: true }); };
  // (079, onboarding/ADDRESS-QUESTIONS-PLAN.md) between "see more" and the email, for someone with no proven email, one question at a time
  // and none of them needed: own (do they own a home here), then addr (their address) or away (one outside Dunedin). A: what was answered or
  // skipped in this visit (this tab only); Y.more says what the door has kept from before. With their lead gone there is nothing to keep an
  // answer on, so they go straight to the email.
  const STEP = /^(own|addr|away|email|sent)$/;
  // drawn, soon: a second tap of a double tap lands on the page just drawn, so for half a second its buttons take none
  let A = {}, unsaved = {}, saving = Promise.resolve(), drawn = 0;
  const soon = () => performance.now() - drawn < 500;
  const askKey = () => 'mreAsk' + token.slice(0, 8);
  const mark = (k, v) => { A[k] = v; try { sessionStorage.setItem(askKey(), JSON.stringify(A)); } catch (e) { } };
  function nextQ() {
    const m = Y.more || {}, own = A.own || m.own;
    step(m.off ? 'email' : !own ? 'own' : own === 'no' ? (A.away || m.away ? 'email' : 'away') : A.addr || m.address ? 'email' : 'addr', undefined, true);
  }
  // one answer at a time, in the order given. One that didn't save goes again with the next,
  // a skip or the email (again); nobody waits for it, or is told (it is an aside)
  const keep = (p, aside) => saving = saving.then(async () => {
    const b = Object.assign({}, unsaved, p);
    if (!Object.keys(b).length) return;
    const j = await more(b), ok = !!j && j.ok === true;
    if (ok) { unsaved = {}; if (Y) Y.more = Object.assign({}, Y.more, j.more); } else if (aside) Object.assign(unsaved, p);
    return j;
  });
  const again = () => keep({}, true);
  const orList = a => a.length < 2 ? a.join('') : a.length > 5 ? a.slice(0, 4).join(', ') + ' and ' + (a.length - 4) + ' more suburbs' : a.slice(0, -1).join(', ') + ' or ' + a[a.length - 1];
  // the suburb they are looking at: the one the text was about, else the first they chose
  const inSub = () => Y.suburb || txHas(Y.texts || {})[0] || '';
  function leaveEarly() { document.body.classList.remove('early'); document.title = TITLE; heroMedia(); heroScene(); wxLoad(); }
  const TITLE = document.title;
  // "Ask Tim for a free appraisal": the same "Ask Tim to call me" as on the report, one tap with the mobile their text checked. With no
  // lead to keep it on any more (Tim removed it), Tim's public phone and email instead.
  function invite(ask) {
    const m = Y.more || {}, c = (Y.look || {}).contact || {};
    if (m.off) { const r = X.reach(c); return r ? `<p class="small inv">Thinking about your own home? Ask ${tim1()} for a free appraisal: ${r}.</p>` : ''; }
    return `<div class="small inv" id="inv">${m.call ? `<p class="ok" role="status">Thanks. ${tim1()} will call you soon.</p>` : `${ask || 'Thinking about your own home?'} <button class="linkbtn" type="button" id="invGo">Ask ${tim1()} for a free appraisal</button><p class="err" id="invErr" role="alert" hidden></p>`}</div>`;
  }
  function wireInvite() {
    if ($('invGo')) $('invGo').addEventListener('click', async () => {
      $('invGo').disabled = true; $('invErr').hidden = true;
      const j = await more({ call: true, about: 'appraisal' });
      if (!j || j.ok !== true) { $('invGo').disabled = false; $('invErr').textContent = sorry(j); $('invErr').hidden = false; return; }
      Y.more = Object.assign({}, Y.more, j.more || {}, { call: true });
      $('inv').outerHTML = invite();
    });
  }
  function early(view, o) {
    o = o || {}; mode = 'early'; cur = null; document.body.classList.add('early');
    if (view === 'home' && !Y.home) view = 'on';
    const T = Y.texts || {}, name = Y.first_name ? ', ' + esc(Y.first_name) : '', sub = inSub(), note = o.note ? `<p class="err" role="status">${esc(o.note)}</p>` : '';
    const card = Y.others && Y.others.length && view === 'home' ? '' : `<div class="card soft"><h2 class="h3">Would you like to see more?</h2><p>${sub ? `Every home sold in ${esc(sub)} in the past year, with prices. The rest of Dunedin too.` : 'Every home sold in Dunedin in the past year, with prices.'}</p><button class="btn wide" type="button" id="seeMore">Yes, show me more</button></div>`;
    let html = '';
    if (view === 'home') {
      const h = Y.home, n = (Y.others || []).length, same = Y.others.every(x => x.suburb === h.s), show = n > 7 ? Y.others.slice(0, 6) : Y.others;
      html = `<p class="small" style="margin:0 0 4px">Sold in ${esc(h.s)} on ${soldOn(h.d)}</p>${homeTile(h)}`
        + (n ? `<div class="card" id="others"><h2 class="h3">${n} more sold${same ? ' in ' + esc(h.s) : ''}</h2><p>${show.map(x => esc(x.address + (same || !x.suburb ? '' : ', ' + x.suburb))).join('<br>')}${n > show.length ? '<br>and ' + (n - show.length) + ' more' : ''}</p><button class="btn wide" type="button" id="seeMore">See these and more</button></div>` : card)
        + (T.state === 'on' && T.on === true && T.hours ? '<p class="small"><button class="linkbtn" type="button" id="txTime">Change my text time</button></p>' : '');
      document.title = h.a + ', ' + h.s + ' · McGuire Real Estate';
    } else if (view === 'own' || view === 'away') {
      const mine = view === 'own', at = 'in ' + (esc(sub) || 'Dunedin'), b = (v, t) => `<button class="btn ghost wide" type="button" data-own="${v}">${t}</button>`;
      html = mine ? `<h1 tabindex="-1">Do you own a home ${at}?</h1><p class="lede">Tell us and we'll set your report up to suit.</p>` + (sub ? b('here', 'Yes, ' + at) + b('elsewhere', 'Yes, somewhere else in Dunedin') : b('here', 'Yes')) + b('no', 'I don\'t own a home in Dunedin')
        : `<h1 tabindex="-1">Do you own a home somewhere else?</h1><p class="lede">Outside Dunedin, in New Zealand or overseas.</p>${b('yes', 'Yes') + b('no', 'No')}<p class="skip"><button class="linkbtn" type="button" id="skip">Skip</button></p>`;
    } else if (view === 'addr') {
      html = `<h1 tabindex="-1">What's your address?</h1>` + ((Y.more || {}).address ? `<p class="ok" role="status">Thanks. ${esc(privacyName)} has your address.</p><button class="btn wide" type="button" id="skip">Next</button>`
        : `<p class="lede">${tim1()} can pick out the sales most like your home.</p><form class="card" id="adForm" novalidate><label class="f" for="adIn" style="margin-top:0">Your address</label><input class="t" id="adIn" autocomplete="street-address" maxlength="300" placeholder="12 Sample Street, Roslyn">
        <p class="err" id="adErr" role="alert" style="margin-top:10px" hidden></p><button class="btn wide" type="submit" id="adGo">Next</button><p class="skip"><button class="linkbtn" type="button" id="skip">Skip for now</button></p></form>`);
    } else if (view === 'email') {
      html = `<h1 tabindex="-1">See the full report now</h1><p class="lede">Every home sold ${sub ? `in ${esc(sub)} and across Dunedin` : 'across Dunedin'} in the past year, with prices. It opens as soon as you tap, and we'll email you the link too.</p>${note}
        <form class="card" id="mailForm" novalidate><label class="f" for="mailEm" style="margin-top:0">Email</label><input class="t" id="mailEm" type="email" autocomplete="email" inputmode="email" required maxlength="254" value="${esc(o.em || '')}">
        <p class="err" id="mailErr" role="alert" style="margin-top:10px" hidden></p><button class="btn wide" type="submit" id="mailGo">Show me the report</button><p class="fine">We already have your name and mobile.</p></form>`;
    } else if (view === 'sent') {
      html = `<div role="status"><h1 tabindex="-1">Check your email${name}</h1><p class="lede">Your link is on its way${o.em ? ` to <b>${esc(o.em)}</b>` : ''}. It opens the full report on any device, and it keeps working, so you can come back any time.</p></div>
        <p class="small" style="margin:12px 0 0">It can take a minute or two. If it isn't there, check your spam or promotions folder.</p>
        <div class="row">${o.em ? '<button class="btn ghost" type="button" id="mailAgain">Send it again</button>' : ''}<button class="btn ghost" type="button" id="mailOther">Use a different email</button></div><p class="small" id="mailMsg" role="status" style="margin:10px 0 0"></p>`;
      document.title = 'Check your email · McGuire Real Estate';
    } else {
      const has = txHas(T), on = T.state === 'on', A = T.ask || {}, gone = Y.gone ? `<p class="small" style="margin:0 0 10px" id="gone">Sorry, that home isn't on our list any more, so we can't show it.</p>` : '';
      if (on && chEdit) {
        const pick = chPick || has, pk = X.picker(E, pick, chList);
        html = `<h1 tabindex="-1">Change your suburbs</h1><div class="card" id="chCard">${pk.html}<p class="err" id="txErr" role="alert" style="margin-top:10px"${o.err ? '' : ' hidden'}>${esc(o.err || '')}</p>
          <div class="row"><button class="btn" type="button" id="txSave">Save</button><button class="btn ghost" type="button" id="txCancel">Cancel</button></div><p class="fine">${esc(A.words || '')}</p></div>`;
        o.wire = () => pk.wire((next, open) => { chPick = next; chList = open; early('on'); }, () => { });
        o.pick = pick;
      } else {
        const paused = on && T.on !== true;
        html = gone + `<h1 tabindex="-1">${paused ? 'Your texts are paused' : on ? 'Your texts are on' : 'Your texts are off'}${name}</h1>
          <p class="lede">${paused ? `Texts are paused for everyone just now. Yours${has.length ? ' for ' + esc(andList(has)) : ''} start again by themselves.` : on ? `Your Saturday Sales Summary comes at about ${txAt(txHour(T))} if there are new sales published in ${esc(orList(has))}. Each text opens one home, with its price.`
            : T.number_stopped ? `Your number asked us to stop texting it. To turn your texts back on, ${X.reach((Y.look || {}).contact || {}) || 'get in touch with ' + tim1()}.` : 'We won\'t text you about sales.'}</p>${o.err ? `<p class="err" role="alert" style="margin:12px 0 0">${esc(o.err)}</p>` : ''}${on && !paused ? txTimes(T, o.kept) : ''}
          <div class="row">${on && !paused ? '<button class="btn ghost" type="button" id="txChange">Change suburbs</button>' : ''}${on ? '<button class="btn ghost" type="button" id="txStop">Stop texts</button>' : ''}${!on && !T.number_stopped && T.on === true && has.length && A.words ? `<button class="btn ghost" type="button" id="txStart">Turn my texts back on</button>` : ''}</div>
          ${!on && !T.number_stopped && T.on === true && has.length && A.words ? `<p class="fine">For ${esc(andList(has))}. ${esc(A.words)}</p>` : ''}${note}${card}`;
      }
      document.title = 'Your home sale texts · McGuire Real Estate';
    }
    if (/^(own|addr|away|email)$/.test(view)) document.title = 'Your Dunedin Sales Report · McGuire Real Estate';
    // on a shared device, opened with the link kept here (not a text just tapped): a way to put it away, as on the report
    const away = view === 'on' && !here().s && !chEdit ? `<p class="small forget" style="margin-top:14px">Not ${esc(Y.first_name || 'you')}? <button class="linkbtn" type="button" id="forget">Forget this link on this device</button></p>` : '';
    drawn = performance.now();
    main.innerHTML = `<section class="band own"><div class="wrap"><div class="page" id="own" data-view="${view}">${html}${view === 'own' || view === 'away' ? '' : invite(view === 'addr' && 'Want to know what it could sell for?')}${away}</div></div></section>`;
    wireInvite(); wireForget(); if (o.wire) o.wire();
    if ($('seeMore')) $('seeMore').addEventListener('click', seeMore);
    const texts = async (body, btn) => {
      btn.disabled = true;
      const j = await call(Object.assign({ action: 'texts', token }, body));
      if (j && j.texts) Y.texts = j.texts;
      if (!j || j.ok !== true) return early('on', { err: sorry(j) });
      chEdit = false; chPick = null; chList = false; early('on', { focus: !body.hour, kept: body.hour }); if (body.hour) txFocus();
    };
    txTimed(texts);
    if ($('txTime')) $('txTime').addEventListener('click', () => early('on', { focus: true }));
    if ($('txStop')) $('txStop').addEventListener('click', () => texts({ stop: true }, $('txStop')));
    if ($('txStart')) $('txStart').addEventListener('click', () => { const h = txHas(Y.texts); texts({ suburb: h[0], suburbs: h, mobile: '' }, $('txStart')); });
    if ($('txChange')) $('txChange').addEventListener('click', () => { chEdit = true; chList = true; chPick = null; early('on', { focus: true }); });
    if ($('txCancel')) $('txCancel').addEventListener('click', () => { chEdit = false; chPick = null; chList = false; early('on', { focus: true }); });
    if ($('txSave')) $('txSave').addEventListener('click', () => {
      if (!o.pick.length) { $('txErr').textContent = 'Please choose at least one suburb.'; $('txErr').hidden = false; return; }
      chPick = o.pick; texts({ suburb: o.pick[0], suburbs: o.pick, mobile: '' }, $('txSave'));
    });
    main.querySelectorAll('[data-own]').forEach(b => b.addEventListener('click', () => { if (soon()) return; const v = b.dataset.own; mark(view, v); keep(view === 'away' ? { away: v } : { own: v, own_in: v === 'here' && sub || undefined }, true); nextQ(); }));
    if ($('skip')) $('skip').addEventListener('click', () => { if (soon()) return; again(); mark(view, 1); nextQ(); });
    if ($('adForm')) $('adForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      const ad = $('adIn').value.trim(), err = $('adErr'), go = $('adGo'), bad = m => { err.textContent = m; err.hidden = false; };
      if (!ad) { bad('Add your address, or tap Skip for now.'); $('adIn').focus(); return; }
      err.hidden = true; go.disabled = true; go.textContent = 'Saving…';
      const j = await keep({ address: ad });
      // they skipped, or went back, meanwhile
      if ($('adGo') !== go) return;
      if (!j || j.ok !== true) { go.disabled = false; go.textContent = 'Next'; return bad(sorry(j)); }
      mark(view, 1); nextQ();
    });
    if ($('mailForm')) $('mailForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      if (soon()) return;
      const em = $('mailEm').value.trim(), err = $('mailErr'), go = $('mailGo');
      if (em.length > 254 || !EMAIL_OK.test(em.toLowerCase())) { err.textContent = 'Please check your email address'; err.hidden = false; $('mailEm').focus(); return; }
      err.hidden = true; go.disabled = true; go.textContent = 'Opening your report…';
      again();
      let j = await call({ action: 'text_email', token, email: em });
      if (j && j.reason === 'busy') { await pause(1500); j = await call({ action: 'text_email', token, email: em }); }
      // they went back meanwhile
      if (mode !== 'early' || !$('mailGo')) return;
      if (j && j.ok === true && j.open === true) { Y.open = true; await showReport(); if (mode === 'report') hello(); return; }
      // (110) back on this page after the report opened: that one keeps its email, and a different one is the form again
      if (j && j.reason === 'other_email') { await showReport(); if (mode === 'report') welcome({ other: true, em }); return; }
      if (!j || j.ok !== true) { go.disabled = false; go.textContent = 'Show me the report'; err.textContent = sorry(j); err.hidden = false; return; }
      step('sent', em);
    });
    if ($('mailAgain')) $('mailAgain').addEventListener('click', async () => {
      $('mailAgain').disabled = true;
      const j = await call({ action: 'text_email', token, email: o.em });
      if (j && j.ok === true && j.open === true) { Y.open = true; return showReport(); }
      if ($('mailMsg')) $('mailMsg').textContent = j && j.ok === true ? 'On its way again.' : sorry(j);
    });
    if ($('mailOther')) $('mailOther').addEventListener('click', () => { step('email', o.em); });
    if (o.focus) { window.scrollTo(0, 0); const h = $('own').querySelector('h1[tabindex]'); if (h) h.focus({ preventScroll: true }); }
    if (view === 'home') homePhoto();
  }
  // one home, as a tile of the report is drawn, with the time to sell in its list
  function homeTile(x) {
    const urls = P[x.id];
    return `<article class="tile" id="oneHome">${x.ph && urls && urls.length ? `<button type="button" class="ph" data-id="${esc(x.id)}" aria-label="${esc('See the ' + plural(urls.length, 'photo', 'photos') + ' of ' + x.a)}"><img src="${esc(urls[0])}" alt="${esc(x.a)}"></button>`
      : x.ph && !urls ? '<div class="ph none">Loading the photo…</div>' : '<div class="ph none">No photo</div>'}<div class="in"><h1 tabindex="-1">${esc(x.a)}, ${esc(x.s)}</h1><div class="p">${money(x.p)}</div><div class="small">Sold ${esc(date(x.d))}${urls && urls.length > 1 ? ' · ' + urls.length + ' photos' : ''}</div>
      <dl><dt>Bedrooms</dt><dd>${x.b ?? 'n/a'}</dd><dt>Floor</dt><dd>${x.f ? Math.round(x.f) + ' m²' : 'n/a'}</dd><dt>Land</dt><dd>${land(x.l)}</dd><dt>Time to sell</dt><dd>${x.t != null ? plural(x.t, 'day', 'days') : 'n/a'}</dd></dl></div></article>`;
  }
  async function homePhoto() {
    const h = Y.home;
    if (P[h.id] || askedPhotos.has(h.id)) return;
    askedPhotos.add(h.id);
    const j = await call({ action: 'photos', token, ids: h.ph ? [h.id] : [], suburb: slug(inSub() || h.s) });
    P[h.id] = j && j.ok === true && j.photos && Array.isArray(j.photos[h.id]) ? j.photos[h.id] : [];
    if (!$('oneHome')) return;
    // the heading, after Back: kept on it as the photo arrives
    const at = $('oneHome').contains(document.activeElement);
    $('oneHome').outerHTML = homeTile(h); if (at) $('oneHome').querySelector('h1').focus({ preventScroll: true });
  }
  // "Yes, show me more": their report at once, on that suburb, when it is open to them; else the email step
  function seeMore() {
    if (Y.open) { showReport(true); return; }
    nextQ();
  }
  async function showReport(push) {
    const was = Y.suburb || '';
    main.innerHTML = '<div class="band"><div class="wrap busy" id="loading">Loading the sales…</div></div>';
    place(null, push); landOn = was; await load();
  }


  /* ───────── moving about ───────── */
  // a broken link (#%, #%E0) is read as no suburb, never a page error (fourth review)
  function hashSlug() { try { return decodeURIComponent(location.hash.replace(/^#/, '')); } catch (_) { return ''; } }
  function route(first) {
    const e = bySlug.get(hashSlug());
    if (mode === 'report') { if (e) suburb(e); else landing(); if (!first) window.scrollTo(0, 0); }
    else if (mode === 'teaser') { cur = e || null; if (panel) panel.suggest(e ? e.name : ''); wall(!!e); }
  }
  addEventListener('hashchange', () => route(false));
  $('pick').addEventListener('change', ev => { location.hash = ev.target.value; });
  document.addEventListener('click', ev => {
    const b = ev.target.closest('#chips button');
    if (b) { showAll = false; sel = b.dataset.k === 'recent' ? { type: 'recent', key: 'recent' } : Object.assign({ type: 'band', key: b.dataset.k }, bands[+b.dataset.k]); feature(); return; }
    if (ev.target.closest('#moreTiles')) { showAll = true; feature(); return; }
    // 078: also the one home a text opens
    const ph = ev.target.closest('#tiles .ph[data-id], #oneHome .ph[data-id]');
    if (ph && P[ph.dataset.id] && P[ph.dataset.id].length && LB) {
      const x = ph.closest('#oneHome') ? Y && Y.home : cur.R.find(r => r.id === ph.dataset.id);
      if (x) LB.open({ items: P[ph.dataset.id].map((src, i) => ({ src, alt: x.a + ', photo ' + (i + 1), caption: x.a + ', ' + money(x.p) + ', sold ' + date(x.d) })), start: 0, label: 'Photos of ' + x.a, opener: ph });
      return;
    }
    const dot = ev.target.closest('#chart .mk-sale');
    if (dot) showSale(dot);
  });
  document.addEventListener('focusin', ev => { const dot = ev.target.closest && ev.target.closest('#chart .mk-sale'); if (dot) showSale(dot); });
  function showSale(dot) {
    const x = cur && cur.R.find(r => r.id === dot.dataset.id); if (!x) return;
    document.querySelectorAll('#chart .mk-sale.at').forEach(d => d.classList.remove('at')); document.querySelectorAll(`#chart .mk-sale[data-id="${CSS.escape(x.id)}"]`).forEach(d => d.classList.add('at'));
    $('saleAt').innerHTML = `<b>${esc(x.a)}</b>${cur.subs.length > 1 ? ', ' + esc(x.s) : ''}: ${money(x.p)}, sold ${esc(date(x.d))}${x.b != null ? ', ' + plural(x.b, 'bedroom', 'bedrooms') : ''}${x.f ? ', ' + Math.round(x.f) + ' m² floor' : ''}`;
  }

  /* ───────── start ───────── */
  async function start() {
    // (071) a code from a text: swapped for their own link, kept on this device as the emailed link is. A code that isn't live any
    // more: the link already kept here, or the open page.
    // (078) it opens one of a text's own pages (view). A link this device already holds is not replaced by one with no report behind it.
    let note = '';
    const st = here();
    if (st.s) {
      let j = await call({ action: 'text_open', code: st.s });
      if (j && j.reason === 'busy') { await pause(1500); j = await call({ action: 'text_open', code: st.s }); }
      if (j && j.ok === true && /^[A-Za-z0-9_-]{43}$/.test(j.token || '')) {
        const own = kept.get();
        token = j.token; if (!own || j.open !== false) kept.set(token);
        if (j.view === 'home' || j.view === 'on') { showEarly(j, st); return; }
        landOn = typeof j.suburb === 'string' ? j.suburb : ''; place(null);
      } else if (j && j.reason === 'closed') { place(null); if (!token) note = TX_OLD; }
      // the code stays with this tab, so "Try again" tries the same text
      else return failed(j);
    }
    if (token) return load();
    document.body.classList.remove('early'); wxLoad();
    open(note);
  }
  const failed = j => { main.innerHTML = `<div class="band"><div class="wrap"><p class="err" role="alert">${esc(sorry(j))}</p><p><button class="btn" type="button" onclick="location.reload()">Try again</button></p></div></div>`; };
  // the report itself, with the link this device has
  async function load() {
    const st = here();
    const ask = { action: 'report', token, mine: before };
    let j = await call(ask);
    // (seventh review) as the steps do
    if (j && j.reason === 'busy') { await pause(1500); j = await call(ask); }
    if (j && j.mine === true) { token = before; kept.set(token); }
    // (078) texts only, so far
    if (j && j.ok === true && j.limited === true) { showEarly(Object.assign({ view: 'on', open: false }, j), st, BEFORE); return; }
    if (j && j.ok === true) { D = j; Y = null; look(j.look); leaveEarly(); report(); return; }
    // (078) an emailed link that is closed, on a device that held another before it: that one is put back, and says so if it can
    if (j && j.reason === 'closed' && before) { token = before; before = ''; kept.set(token); BEFORE = 'That emailed link isn\'t working any more. Give your email again and the report opens.'; return load(); }
    document.body.classList.remove('early'); wxLoad();
    if (j && j.reason === 'closed') { kept.set(''); token = ''; place(null); return open('That link isn\'t working any more. Give your name and email below and the report opens again.'); }
    failed(j);
  }
  let BEFORE = '';
  // (078) one of a text's pages, from what the door gave; a reload shows the page that was showing
  function showEarly(j, st, note) {
    Y = j; const h = j.home; A = {}; try { A = JSON.parse(sessionStorage.getItem(askKey())) || {}; } catch (e) { }
    Y.home = Array.isArray(h) && h.length >= 10 && +h[4] > 0 ? { id: String(h[0]), a: String(h[1] || ''), s: String(h[2] || ''), d: String(h[3] || '').slice(0, 10), p: +h[4], b: h[5] == null ? null : +h[5], f: h[6] == null ? null : +h[6], l: h[7] == null ? null : +h[7], t: h[8] == null ? null : +h[8], ph: +h[9] || 0 } : null;
    Y.others = Array.isArray(j.others) ? j.others.filter(x => x && x.address) : [];
    const n = j.suburbs || {}; E = X.entries(j.groups, Object.keys(n).filter(k => +n[k] > 0));
    D = { texts: j.texts, more: j.more, first_name: j.first_name, to: j.to }; look(j.look);
    // opened on another device since
    if (Y.open && STEP.test(st.v)) return showReport();
    const v = STEP.test(st.v) ? st.v : Y.home ? 'home' : 'on';
    place({ s: st.s || undefined, v, em: st.em || undefined }); early(v, { em: st.em, note });
  }
  // Back and forward between a text's pages, and between them and the report
  addEventListener('popstate', () => {
    const st = here();
    if (st.s || st.v) {
      if (!Y) { document.body.classList.add('early'); main.innerHTML = '<div class="band"><div class="wrap busy">Loading…</div></div>'; start(); return; }
      // a screen reader is taken to the page's heading, as on the way there
      chEdit = false; early(STEP.test(st.v) ? st.v : Y.home ? 'home' : 'on', { em: st.em, focus: true });
    // forward to the report again
    } else if (mode === 'early') location.reload();
  });
  // a text's link that isn't live: it may have expired, or its number may have stopped our texts, which signing up again doesn't undo. The
  // page can't tell which, and doesn't say.
  const TX_OLD = 'That text link has expired or been turned off. Give your name and email below and your report opens straight away.';
  async function open(note) {
    // (110) with where they came in: the door answers a reader of Tim's emails with the report itself (reader), and this phone remembers it
    const from = reader.get() || X.from, j = await call(from ? { action: 'open', from } : { action: 'open' });
    if (!j || j.ok !== true) return failed(j);
    D = j; X.setStamp(j.stamp); look(j.look);
    if (j.reader === true && Array.isArray(j.rows)) { D.reader = from; reader.set(from); report(); return; }
    if (note === TX_OLD && D.texts && D.texts.on === true) {
      const c = (D.look || {}).contact || {}, nm = String(c.name || 'Tim').split(' ')[0];
      note += (D.texts.signup === true ? ' For home sale texts, sign up under it.' : '') + ' If you\'ve stopped our texts, signing up won\'t turn them back on: ' + (c.phone ? 'call or text ' + nm + ' on ' + c.phone : 'get in touch with ' + nm) + '.';
    }
    teaser(note); route(true);
  }
  // the pinned bar: shown only once the header has scrolled out of view
  (function () { const pin = $('pin'), hd = document.querySelector('header.top'); if (!pin || !hd || !('IntersectionObserver' in window)) return;
    new IntersectionObserver(es => { pin.hidden = es[es.length - 1].isIntersecting; }).observe(hd); })();
  start();
})();
