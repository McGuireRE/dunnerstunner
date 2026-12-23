// The Dunedin Sales Report's page (068, onboarding/SALES-REPORT-PLAN.md). Built by build.py into sales-report/index.html, with the
// shared photo viewer (LBX, lightbox-core.js) and charts (MKT, market-core.js) inline. It talks only to the sales-report edge function
// (window.SR_CONF.fn): never to a table or a database function.
//   No link yet: the open teaser (city figures, the suburbs and their sale counts, no address, price or photo) and the sign-up wall.
//   The emailed link (#r=<token>): kept on this device (localStorage mreSalesReport) and taken out of the address bar, then the whole
//   report, read live from the Sales library each time: a suburb picker with a link per suburb (#saint-clair, #pine-hill-suburbs),
//   per suburb its figures, a year of sales on a chart, tiles with photos, by bedrooms, and every sale; then the optional steps.
// Where they came in: ?from=print (the printed QR code) or any other tag (?from=newsletter), online when there is none.
// (071, onboarding/SALES-TEXTS-PLAN.md) The form asks no mobile; each name needs 2 letters, and a name that looks like initials is
// asked about once ("Just checking"). Their report carries "Know the moment a home sells near you" (texts of sales in their suburb),
// a text's link (?s=<code>) opens their report and checks the number, and "Ask Tim to call me" asks for a mobile when none is checked.
(function () {
  'use strict';
  const C = window.SR_CONF || {}, MK = window.MKT, LB = window.LBX;
  const $ = id => document.getElementById(id);
  const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const money = n => '$' + Math.round(+n || 0).toLocaleString('en-NZ');
  const short = n => MK.short(n);
  const nz = (d, o) => { const x = new Date(String(d).slice(0, 10) + 'T12:00:00'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', o); };
  const longDate = d => nz(d, { day: 'numeric', month: 'long', year: 'numeric' });
  const date = d => nz(d, { day: 'numeric', month: 'short', year: 'numeric' });
  const med = a => { const s = a.slice().sort((x, y) => x - y), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
  const qtl = (a, q) => { const s = a.slice().sort((x, y) => x - y); return s[Math.min(s.length - 1, Math.max(0, Math.round(q * (s.length - 1))))]; };
  const slug = s => String(s).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  const land = v => v ? (v >= 10000 ? (v / 10000).toFixed(2) + ' ha' : Math.round(v).toLocaleString('en-NZ') + ' m²') : 'n/a';
  const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many);
  const KEY = 'mreSalesReport';
  const kept = { get() { try { return localStorage.getItem(KEY) || ''; } catch (e) { return ''; } }, set(v) { try { if (v) localStorage.setItem(KEY, v); else localStorage.removeItem(KEY); } catch (e) { } } };

  // where they came in: the tag on the link, kept for this visit so a suburb link keeps it
  let from = (new URLSearchParams(location.search).get('from') || '').toLowerCase().replace(/[^a-z0-9-]/g, '').slice(0, 30);
  try { if (from) sessionStorage.setItem('mreSalesFrom', from); else from = sessionStorage.getItem('mreSalesFrom') || ''; } catch (e) { }
  const via = /^print/.test(from) ? 'print' : 'online', tag = from === 'print' || from === 'online' ? '' : from;
  // the person's own link: kept on this device, and taken out of the address bar (so a screenshot or a shared address never carries it)
  let token = kept.get();
  { const m = /^#r=([A-Za-z0-9_-]{43})$/.exec(location.hash); if (m) { token = m[1]; kept.set(token); history.replaceState(null, '', location.pathname + location.search); } }
  // (071) a code from a text (?s=<code>): read once, and taken out of the address bar at once; start() swaps it for their own link
  let textCode = '', landOn = '';   // landOn (077): the suburb the text was about
  { const q = new URLSearchParams(location.search), s = q.get('s');
    if (s !== null) { if (/^[A-Za-z0-9_-]{12}$/.test(s)) textCode = s; q.delete('s'); const rest = q.toString(); history.replaceState(null, '', location.pathname + (rest ? '?' + rest : '') + location.hash); } }

  async function call(body) {
    try {
      const r = await fetch(C.fn, { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: C.key }, body: JSON.stringify(body) });
      let j = null; try { j = await r.json(); } catch (_) { }
      return j && typeof j === 'object' ? j : { ok: false, reason: 'network' };
    } catch (_) { return { ok: false, reason: 'network' }; }
  }
  // a name as a phone types it: curly apostrophes, other hyphens and a non-breaking space made plain (the database does the same)
  const cleanName = v => String(v || '').replace(/[\u2019\u2018\u02BC]/g, "'").replace(/[\u2010\u2011\u2013]/g, '-').replace(/\u00A0/g, ' ').replace(/\s+/g, ' ').trim();
  const NAME_OK = /^\p{L}[\p{L} .'-]{0,59}$/u;
  // (071) each name at least 2 letters (letters counted, not characters), as the door and the database count them
  const letters = v => (String(v).match(/\p{L}/gu) || []).length;
  // (071) looks like initials (a soft check, asked once a send): two or three capitals and no lower case ("TJ", "A J B"), or a full stop
  const initials = v => /^\p{Lu}{2,3}$/u.test(String(v).replace(/ /g, '')) || String(v).includes('.');
  // (071) a NZ mobile, as the door and the database read one: 02x with 7 to 9 more digits, or +642...
  const nzMobile = v => { const d = String(v).replace(/[ ().-]/g, ''); return /^[0-9 +().-]{1,20}$/.test(String(v)) && (/^02[0-9]{7,9}$/.test(d) || /^\+642[0-9]{7,9}$/.test(d)); };
  const MOBILE_BAD = 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)';
  // one strict email shape, the same as the door's (fn/sales_report_handler.ts EMAIL_RE) and the database's (068), on the lower-cased email
  const EMAIL_OK = /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$/;
  const sorry = j => j && j.error ? j.error : ({ error: 'Something went wrong. Please try again.', busy_network: 'There have been a lot of requests from your network just now. Please try again in a few minutes.',
    busy_site: 'The report is very busy just now. Please try again later today.',
    off: 'Texts are not available just now.', too_many_texts: 'That is a lot of changes for one day. Please try again tomorrow.',
    texted_today: 'We can only text a number once a day. Please try again tomorrow.', number_stopped: 'That number has asked us to stop texting it.', busy_texts: 'Texts are very busy just now. Please try again tomorrow.', busy: 'That didn\'t go through because it was busy for a moment. Please try again.', network: 'We couldn\'t reach the report. Check your connection and try again.' }[j && j.reason] || 'Something went wrong. Please try again in a minute.');

  // the form stamp from "open": a page left open more than 12 hours asks for a fresh one first (the door takes one up to a day old).
  // The door also turns away a form sent under 3 seconds after its stamp was given out (a robot's speed), and a phone's autofill can
  // be that quick, so the form always waits until at least 3.5 seconds have passed since its stamp arrived.
  let stampAt = 0;
  async function freshStamp() {
    if (!(D && D.stamp && Date.now() - stampAt < 12 * 3600e3)) {
      const j = await call({ action: 'open' });
      if (j && j.ok === true && j.stamp) { D.stamp = j.stamp; stampAt = Date.now(); }
    }
    const wait = stampAt + 3500 - Date.now();
    if (wait > 0) await new Promise(r => setTimeout(r, wait));
    return (D && D.stamp) || '';
  }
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
    if (wxAsked || !isFun() || !C.wx) return;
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
    const reach = [c.phone ? `call or text <a href="tel:${esc(String(c.phone).replace(/[^0-9+]/g, ''))}">${esc(c.phone)}</a>` : '', c.email ? `email <a href="mailto:${esc(c.email)}">${esc(c.email)}</a>` : ''].filter(Boolean);
    $('aboutMe').innerHTML = `<h2>${esc(ab.heading || 'A bit about me')}</h2>${pic ? `<img class="me-pic" src="${esc(pic)}" alt="${esc(c.name || 'Tim')}" width="84" height="84">` : ''}`
      + String(ab.body || '').split(/\n\s*\n/).map(t => t.trim()).filter(Boolean).map(t => `<p>${esc(t)}</p>`).join('')
      + (reach.length ? `<p>Any questions? ${reach.join(', or ')}.</p>` : '');
    $('aboutBand').hidden = false;
    $('foot').textContent = 'Sale figures from REINZ, as held in McGuire Real Estate\'s records' + (D && D.latest ? ', to ' + longDate(D.latest) : '') + '. Homes only. Floor and land areas are as recorded at sale or by the council, and some were not recorded.'
      + (h ? ' Header video: ' + (h.credit || 'DunedinNZ') + '.' : '') + ' Prepared by ' + (c.name || 'Tim McGuire') + ', McGuire Real Estate Limited' + (c.licence ? ', ' + c.licence.replace(/\.$/, '') : '') + '.';
    privacyName = c.name || 'Tim McGuire';
  }
  let privacyName = 'Tim McGuire';

  /* ───────── the suburbs (one entry per suburb, or per area that opens as one) ───────── */
  function entries(counts, rows) {
    const groups = (D.groups || []).filter(g => g && g.name && Array.isArray(g.suburbs) && g.suburbs.length);
    const inGroup = new Set(groups.flatMap(g => g.suburbs));
    const names = rows ? Array.from(new Set(rows.map(x => x.s))) : Object.keys(counts || {});
    const list = groups.map(g => ({ name: g.name, note: g.suburbs.join(', '), subs: g.suburbs, slug: slug(g.name) }))
      .concat(names.filter(n => !inGroup.has(n)).map(n => ({ name: n, subs: [n], slug: slug(n) })))
      .map(e => rows ? Object.assign(e, { R: rows.filter(x => e.subs.includes(x.s)) }) : Object.assign(e, { n: e.subs.reduce((a, s) => a + (+counts[s] || 0), 0) }))
      .filter(e => rows ? e.R.length : e.n > 0).sort((a, b) => a.name.localeCompare(b.name));
    bySlug = new Map(list.map(e => [e.slug, e]));
    groups.forEach(g => { const e = bySlug.get(slug(g.name)); if (e) g.suburbs.forEach(s => bySlug.set(slug(s), e)); });
    list.forEach(e => { if (e.slug.startsWith('saint-')) bySlug.set('st-' + e.slug.slice(6), e); });   // "st-clair" opens Saint Clair too
    $('pick').innerHTML = '<option value="">All suburbs</option>' + list.map(e => `<option value="${esc(e.slug)}">${esc(e.name)}</option>`).join('');
    $('whoBox').hidden = false;
    return list;
  }
  const plainWords = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();   // "maori" finds a name with a macron
  const findWords = e => plainWords(e.name + ' ' + e.subs.join(' ') + (e.name.startsWith('Saint ') ? ' st ' + e.name.slice(6) : ''));   // "st clair" finds Saint Clair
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
    <section class="band alt" id="wallBand"><div class="wrap"><div class="wall" id="wall"></div></div></section>`;
    wireFind();
  }
  let lastForm = null;
  function wall(focus) {
    const e = cur, box = $('wall'); if (!box) return;
    // a suburb chosen while typing keeps what was typed
    const was = $('wallForm'); if (was) lastForm = Object.assign({}, lastForm, { first_name: was.elements.first_name.value, last_name: was.elements.last_name.value, email: was.elements.email.value });
    box.innerHTML = `<div class="lockline"><b>${e ? esc(plural(e.n, 'home sale', 'home sales') + ' in ' + e.name) : 'Every sale, suburb by suburb'}</b><br>Addresses, prices and photos are free. Tell us where to send your link.</div>
      <h2 id="wallH">Where should we send your report?</h2><p class="small">It takes 20 seconds. Your link arrives by email.</p>
      <form id="wallForm" novalidate>
        <div class="split"><div><label class="f" for="fn">First name</label><input class="t" id="fn" name="first_name" autocomplete="given-name" required maxlength="60"></div>
        <div><label class="f" for="ln">Last name</label><input class="t" id="ln" name="last_name" autocomplete="family-name" required maxlength="60"></div></div>
        <label class="f" for="em">Email</label><input class="t" id="em" name="email" type="email" autocomplete="email" inputmode="email" required maxlength="254">
        <fieldset><legend>I'm mainly (optional)</legend><div class="seg">${[['buying', 'Buying'], ['selling', 'Selling'], ['curious', 'Just curious']].map(([v, t]) => `<label><input type="radio" name="mainly" value="${v}">${t}</label>`).join('')}</div></fieldset>
        <div class="chk"><input type="checkbox" id="ok" name="wants"><label for="ok" id="okWords">I'd also like ${esc(privacyName.split(' ')[0])}'s monthly Dunedin market update. You can say yes to it on your report.</label></div>
        <div class="hp" aria-hidden="true"><label for="website">Leave this empty</label><input type="text" id="website" name="website" tabindex="-1" autocomplete="off"></div>
        <p class="err" id="wallErr" role="alert" hidden></p>
        <div class="ask" id="nameAsk" hidden><p id="nameQ"></p><div class="row"><button class="btn ghost" type="button" id="nameFix">Fix my name</button><button class="btn" type="button" id="nameYes">Yes, that's my name</button></div></div>
        <button class="btn" type="submit" id="wallGo" style="width:100%">Email me the report</button>
        <p class="small" style="margin-top:10px">${esc(privacyName)} at McGuire Real Estate keeps your details to send you this report and to follow up about it. The market update is only sent if you say yes to it on your report.</p>
      </form>`;
    if (lastForm) { const f = $('wallForm'); ['first_name', 'last_name', 'email'].forEach(k => { f.elements[k].value = lastForm[k] || ''; }); }
    // (071) the name question: asked once a send, when a name looks like initials. "Yes" sends the names as typed.
    let nameOk = '';
    $('nameFix').addEventListener('click', () => { $('nameAsk').hidden = true; $('fn').focus(); });
    // (review) the send itself, so "Yes, that's my name" works where requestSubmit() is missing (iOS Safari before 16)
    const send = async () => {
      const f = $('wallForm'), err = $('wallErr'), go = $('wallGo');
      const v = { action: 'signup', first_name: cleanName(f.elements.first_name.value), last_name: cleanName(f.elements.last_name.value), email: f.elements.email.value.trim(),
        mainly: (f.querySelector('input[name="mainly"]:checked') || {}).value || '', wants: f.elements.wants.checked, via, tag, stamp: '', website: f.elements.website.value };
      const miss = !v.first_name || !v.last_name ? 'Please add your first and last name' : !NAME_OK.test(v.first_name) || !NAME_OK.test(v.last_name) ? 'Please check your name: letters only'
        : letters(v.first_name) < 2 || letters(v.last_name) < 2 ? 'Please write your first and last name in full'
        : (v.email.length > 254 || !EMAIL_OK.test(v.email.toLowerCase())) ? 'Please check your email address' : '';
      $('nameAsk').hidden = true;
      if (miss) { err.textContent = miss; err.hidden = false; return; }
      err.hidden = true;
      if ((initials(v.first_name) || initials(v.last_name)) && nameOk !== v.first_name + '\n' + v.last_name) {
        $('nameQ').innerHTML = `<b>Just checking: is "${esc(v.first_name + ' ' + v.last_name)}" your full name?</b>`;
        $('nameAsk').hidden = false; $('nameYes').focus();
        return;
      }
      nameOk = '';
      go.disabled = true; go.textContent = 'Sending…';
      v.stamp = await freshStamp();
      const j = await call(v);
      go.disabled = false; go.textContent = 'Email me the report';
      if (!j || j.ok !== true) { err.textContent = sorry(j); err.hidden = false; return; }
      lastForm = v; sent(v);
    };
    $('wallForm').addEventListener('submit', ev => { ev.preventDefault(); send(); });
    $('nameYes').addEventListener('click', () => { const f = $('wallForm'); nameOk = cleanName(f.elements.first_name.value) + '\n' + cleanName(f.elements.last_name.value); $('nameAsk').hidden = true; send(); });
    if (focus) { $('wallBand').scrollIntoView({ block: 'start' }); }
  }
  function sent(v) {
    $('wall').innerHTML = `<div class="sent" role="status"><h2 tabindex="-1" id="sentH">Check your email, ${esc(v.first_name)}</h2>
      <p>We've sent your link to <b>${esc(v.email)}</b>. It opens the full report on any device, and it keeps working, so you can come back any time.</p>
      <p class="small">It can take a minute or two. If it isn't there, check your spam or promotions folder.</p>
      <p><button class="btn ghost" type="button" id="again">Send it again</button> <button class="btn ghost" type="button" id="other">Use a different email</button></p><p class="small" id="againMsg" role="status"></p></div>`;
    $('sentH').focus();
    $('again').addEventListener('click', async () => { $('again').disabled = true; lastForm.stamp = await freshStamp(); const j = await call(lastForm); $('againMsg').textContent = j && j.ok ? 'Sent again.' : sorry(j); });
    $('other').addEventListener('click', () => wall());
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
    route();
    moreSteps();
  }
  function landing() {
    cur = null; $('pick').value = '';
    $('kick').textContent = 'Dunedin Sales Report'; $('h1').textContent = 'A year of home sales, suburb by suburb';
    const days = D.R.filter(x => x.t != null).map(x => x.t);
    const figs = [[D.R.length.toLocaleString('en-NZ'), 'homes sold across Dunedin in the past year'], [money(DMED), 'home median across Dunedin'], [String(E.length), 'suburbs and areas with sales'], [days.length ? Math.round(med(days)) + ' days' : 'n/a', 'median time to sell']];
    main.innerHTML = `<section class="band"><div class="wrap"><p class="lede">${D.first_name ? 'Hi ' + esc(D.first_name) + '. ' : ''}Pick a suburb to see every home that sold there over the 12 months to ${esc(longDate(D.to))}: the key figures, a chart of prices, the most recent sales with photos, and the full list.</p>
      <div class="figs">${figs.map(([v, k]) => `<div class="fg"><div class="v">${esc(v)}</div><div class="k">${esc(k)}</div></div>`).join('')}</div>
      <div id="txCard"></div>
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
      <div id="txCard"></div>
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
    const j = await call({ action: 'photos', token, ids, suburb: sub });
    if (!j || j.ok !== true) { ids.forEach(id => { P[id] = []; }); }
    else ids.forEach(id => { P[id] = Array.isArray(j.photos && j.photos[id]) ? j.photos[id] : []; });
    if (cur && ids.length) ids.forEach(id => { const el = document.querySelector(`#tiles [data-id="${CSS.escape(id)}"]`), x = cur.R.find(r => r.id === id); if (el && x) el.closest('.tile').outerHTML = tileHtml(x); });
  }

  /* ───────── (071) "Know the moment a home sells near you" ───────── */
  // The card under the headline figures: not asked (their suburbs, their mobile, the button and the consent words the database keeps),
  // waiting (texted, the link in the text turns it on), on (with "Change suburbs" and "Stop texts"), stopped (the button again).
  // Shown only when the door says texts are on (the switch, and texting set up). Nothing here is ever sent without their tap.
  // (second review) While texts are off, someone whose texts are on or waiting still sees the card's "Stop texts" (only that). A first
  // text that didn't go (texted false): the form again, with "We couldn't send the text. Please try again." A number this request
  // texted before (already texted): no second text, "We've already texted that number. Tap the link in that text to turn it on." A number
  // that asked us to stop says so on the card.
  const TX_RETRY = 'We couldn\'t send the text. Please try again.', TX_AGAIN = 'We\'ve already texted that number. Tap the link in that text to turn it on.';
  // (077) One or more suburbs: the one looked at is chosen to start with; the rest are ticked in a list that opens under "Add more
  // suburbs". txPick: what they have chosen so far and not sent yet (null: nothing touched); txList: the list is open; txMob: the mobile
  // typed so far, so it is still there after a change or a message.
  let txEdit = false, txAlready = false, txStoppedNow = false, txPick = null, txList = false, txMob = null;
  const txHas = T => (Array.isArray(T.suburbs) && T.suburbs.length ? T.suburbs : T.suburb ? [T.suburb] : []);
  const andList = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
  const txDone = () => { txEdit = false; txPick = null; txList = false; txMob = null; };
  function textsCard(msg) {
    const box = $('txCard'), T = D.texts || {};
    if (!box) return;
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
    const had = txHas(T);   // (second review) one with no sale left in the year stays chosen until they take it off
    const pick = txPick || (had.length ? had : cur ? [cur.name] : []), listOpen = txList || !pick.length;
    const select = `<div role="group" aria-labelledby="txSubH"><div class="tx-top"><span class="f" id="txSubH">Your suburbs</span><span class="small" id="txN">${pick.length} chosen${pick.length > 1 ? ' <button class="linkbtn" type="button" id="txClear">Clear</button>' : ''}</span></div>
      ${pick.length ? `<div class="chips tx-got" id="txGot">${pick.map(n => `<button type="button" data-off="${esc(n)}" aria-label="${esc('Take off ' + n)}">${esc(n)}<span class="x" aria-hidden="true">×</span></button>`).join('')}</div>` : ''}
      ${listOpen ? `${E.length > 15 ? '<input class="t" id="txFind" type="search" aria-label="Find a suburb" placeholder="Find a suburb" autocomplete="off">' : ''}
        <ul class="tx-list" id="txList">${E.map(e => `<li data-n="${esc(findWords(e))}"><label><input type="checkbox" value="${esc(e.name)}"${pick.includes(e.name) ? ' checked' : ''}>${esc(e.name)}</label></li>`).join('')}</ul><p class="small" id="txNone" hidden>No suburb matches that.</p>`
        : '<button class="linkbtn" type="button" id="txAdd">Add more suburbs</button>'}</div>`;
    const ask = (more) => `${select}
      <label class="f" for="txMo">Your mobile</label><input class="t" id="txMo" type="tel" autocomplete="tel" inputmode="tel" maxlength="20" placeholder="021 123 4567" value="${esc(txMob != null ? txMob : T.mobile || '')}">
      ${more || ''}<p class="err" id="txErr" role="alert"${msg ? '' : ' hidden'}>${esc(msg || '')}</p>
      <div class="row"><button class="btn" type="button" id="txGo">${esc(A.button)}</button></div>
      <p class="fine">${esc(A.words)}</p>`;
    let inner;
    if (st === 'on' && !txEdit) {
      inner = `<p class="ok" role="status">Texts on for ${esc(andList(txHas(T)))}.</p>${msg ? `<p class="err" role="alert">${esc(msg)}</p>` : ''}
        <div class="row"><button class="btn ghost" type="button" id="txChange">Change suburbs</button><button class="btn ghost" type="button" id="txStop">Stop texts</button></div>`;
    } else if (st === 'on') {
      inner = `${select}<p class="err" id="txErr" role="alert"${msg ? '' : ' hidden'}>${esc(msg || '')}</p>
        <div class="row"><button class="btn" type="button" id="txSave">Save</button><button class="btn ghost" type="button" id="txCancel">Cancel</button></div>
        <p class="fine">${esc(A.words)}</p>`;
    } else if (st === 'waiting' && !txEdit && !failed) {
      inner = `<p class="ok" role="status">${txAlready ? esc(TX_AGAIN) : 'We\'ve texted you. Tap the link in the text to turn it on.'}</p>${msg ? `<p class="err" role="alert">${esc(msg)}</p>` : ''}
        <p class="small">Not the right number? <button class="linkbtn" type="button" id="txAgain">Use a different number</button></p>`;
    } else {
      inner = (st === 'stopped' ? `<p class="small" role="status">${T.number_stopped ? 'That number has asked us to stop texting it.' : 'Texts are off.'}</p>` : `<p>${esc(A.line)}</p>`) + ask();
    }
    box.innerHTML = `<div class="card txt" id="txBox"><h3>${esc(A.heading)}</h3>${inner}</div>`;
    const go = async (body, btn) => {
      if (btn) btn.disabled = true;
      const j = await call(Object.assign({ action: 'texts', token }, body));
      if (j && j.texts) D.texts = j.texts;
      txAlready = !!(j && j.ok === true && j.already_texted === true);
      // (review) a first text that didn't go: only the failure, with the form to try again (never "We've texted you" above it)
      if (!j || j.ok !== true) { if (btn) btn.disabled = false; if (D.texts && D.texts.state === 'waiting') txEdit = true; textsCard(sorry(j)); return; }
      txDone(); textsCard();
      const h = $('txBox'); if (h) h.querySelector('[role="status"]')?.setAttribute('tabindex', '-1');
    };
    // (077) the picker: a tick or a chip changes only what is chosen here; nothing is sent before the button
    if ($('txMo')) $('txMo').addEventListener('input', () => { txMob = $('txMo').value; });   // (review) kept when they open another suburb too
    const keepMo = () => { if ($('txMo')) txMob = $('txMo').value; };
    const redraw = (next, focus, ticked) => { keepMo(); txPick = next; const l = $('txList'), at = l ? l.scrollTop : 0, top = l ? l.getBoundingClientRect().top : null, q = $('txFind') ? $('txFind').value : '', got = $('txGot') ? $('txGot').scrollTop : 0, more = next.length > pick.length; textsCard();
      if ($('txGot')) $('txGot').scrollTop = more ? $('txGot').scrollHeight : got;   // (second review) one added is in view; one taken off leaves the rest where they were
      if ($('txFind') && q) { $('txFind').value = q; find(); } if ($('txList')) { $('txList').scrollTop = at;
        // (review) the chosen ones above it may take one more line or one less: the page moves with it, so the list stays under the thumb
        if (top != null && ticked) window.scrollBy(0, $('txList').getBoundingClientRect().top - top); }
      if (focus) { const f = focus(); if (f) f.focus({ preventScroll: true }); } };
    const find = () => { const v = plainWords($('txFind').value.trim()); let n = 0; $('txList').querySelectorAll('li').forEach(li => { const ok = !v || li.dataset.n.includes(v); li.hidden = !ok; n += ok; }); $('txNone').hidden = n > 0; };
    if ($('txFind')) $('txFind').addEventListener('input', find);
    if ($('txList')) $('txList').addEventListener('change', ev => { const n = ev.target.value; txList = true;
      redraw(ev.target.checked ? pick.concat(n) : pick.filter(x => x !== n), () => $('txList').querySelector(`input[value="${CSS.escape(n)}"]`), true); });
    if ($('txGot')) $('txGot').addEventListener('click', ev => { const b = ev.target.closest('button[data-off]'); if (!b) return; const i = pick.indexOf(b.dataset.off); redraw(pick.filter(x => x !== b.dataset.off), () => { const bs = document.querySelectorAll('#txGot button'); return bs[Math.min(i, bs.length - 1)] || $('txFind') || $('txList').querySelector('input'); }); });
    if ($('txClear')) $('txClear').addEventListener('click', () => redraw([], () => $('txFind') || $('txList').querySelector('input')));
    if ($('txAdd')) $('txAdd').addEventListener('click', () => { txList = true; redraw(pick, () => $('txFind') || $('txList').querySelector('input')); });
    const some = () => { if (pick.length) return true; const e = $('txErr'); e.textContent = 'Please choose at least one suburb.'; e.hidden = false; return false; };
    // suburb: the first, for a door that takes only one (the moment between this page and the door going live)
    const chosen = () => { keepMo(); txPick = pick; return { suburb: pick[0], suburbs: pick }; };
    if ($('txGo')) $('txGo').addEventListener('click', () => {
      if (!some()) return;
      const mo = $('txMo').value.trim();
      if (!nzMobile(mo)) { const e = $('txErr'); e.textContent = MOBILE_BAD; e.hidden = false; $('txMo').focus(); return; }
      go(Object.assign(chosen(), { mobile: mo }), $('txGo'));
    });
    if ($('txSave')) $('txSave').addEventListener('click', () => { if (some()) go(Object.assign(chosen(), { mobile: '' }), $('txSave')); });
    if ($('txChange')) $('txChange').addEventListener('click', () => { txEdit = true; txList = true; textsCard(); ($('txFind') || $('txList').querySelector('input')).focus(); });
    if ($('txCancel')) $('txCancel').addEventListener('click', () => { txDone(); textsCard(); });
    if ($('txAgain')) $('txAgain').addEventListener('click', () => { txEdit = true; textsCard(); $('txMo').focus(); });
    if ($('txStop')) $('txStop').addEventListener('click', () => go({ stop: true }, $('txStop')));
  }

  /* ───────── the optional steps ───────── */
  function moreSteps() {
    let band = $('moreBand');
    if (!band) { main.insertAdjacentHTML('afterend', '<section class="band" id="moreBand"><div class="wrap more-steps" id="moreSteps"></div></section>'); band = $('moreBand'); }
    const m = D.more || {};
    // on a shared device: forget the link here and go back to the open page
    const forget = `<p class="small forget">Not ${esc(D.first_name || 'you')}? <button class="linkbtn" type="button" id="forget">Forget this link on this device</button></p>`;
    if (m.off) { $('moreSteps').innerHTML = forget; wireForget(); return; }
    // the market update: asked here only (this page is reached through their own emailed link), with the door's exact words; first
    // when they ticked "I'd also like" on the form. Their tap is the yes ("more" with consent), never the form's tick.
    const ask = D.consent_ask || {}, tim = esc(privacyName.split(' ')[0]);
    const upd = m.consent ? `<div class="card" id="updCard"><h3>${tim}'s monthly market update</h3><p class="ok" role="status">Thanks. ${tim} has your yes to the monthly Dunedin market update.</p></div>`
      : ask.button ? `<div class="card${m.wants ? ' soft upd-first' : ''}" id="updCard"><h3>Would you like ${tim}'s monthly Dunedin market update?</h3>
        <button class="btn" type="button" id="updYes">${esc(ask.button)}</button><p class="small" id="updNote" style="margin-top:8px">${esc(ask.note || '')}</p><p class="err" id="updErr" role="alert" hidden></p></div>` : '';
    $('moreSteps').innerHTML = (m.wants && !m.consent ? upd : '') + `<div class="card soft"><h3>Want it about your own street?</h3>
      ${m.address ? `<p class="ok" role="status">Thanks. ${esc(privacyName)} has your address.</p>` : `<p>Add your address and when you might move, and ${esc(privacyName.split(' ')[0])} can pick out the sales most like your home for you.</p>`}
      <form id="moreForm" novalidate>${m.address ? '' : '<label class="f" for="ad">Your address</label><input class="t" id="ad" autocomplete="street-address" maxlength="300" placeholder="12 Sample Street, Mornington">'}
      <label class="f" for="wh">Thinking of moving?</label><select class="t" id="wh"><option value="">Choose one</option>${[['soon', 'In the next 6 months'], ['year', 'In 6 to 12 months'], ['watching', 'Just keeping an eye on things']].map(([v, t]) => `<option value="${v}"${m.timing === v ? ' selected' : ''}>${t}</option>`).join('')}</select>
      <p class="err" id="moreErr" role="alert" hidden></p><p class="ok" id="moreOk" role="status" hidden></p>
      <button class="btn" type="submit" id="moreGo" style="margin-top:12px">Save</button></form></div>
      <div class="card"><h3>Prefer a proper written appraisal?</h3><p>${esc(privacyName.split(' ')[0])} will come and see the home. No cost.</p>
      ${m.call ? `<p class="ok" role="status">Thanks. ${esc(privacyName.split(' ')[0])} will call you soon.</p>` : `<button class="btn ghost" type="button" id="callMe">Ask ${esc(privacyName.split(' ')[0])} to call me</button><p class="err" id="callErr" role="alert" hidden></p>`}</div>${m.wants && !m.consent ? '' : upd}${forget}`;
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
      if (T.call_checked === true) return callGo();
      $('callMe').outerHTML = `<label class="f" for="callMo">Your mobile, so ${esc(privacyName.split(' ')[0])} can call you</label>
        <input class="t" id="callMo" type="tel" autocomplete="tel" inputmode="tel" maxlength="20" placeholder="021 123 4567" value="${esc(T.call_mobile || T.mobile || '')}">
        ${T.on === true && T.ask && T.ask.call_words ? `<p class="fine" id="callWords">${esc(T.ask.call_words)}</p>` : ''}
        <button class="btn" type="button" id="callGo" style="margin-top:12px">Ask ${esc(privacyName.split(' ')[0])} to call me</button>`;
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
    $('forget').addEventListener('click', () => { kept.set(''); token = ''; history.replaceState(null, '', location.pathname + location.search); location.reload(); });
  }

  /* ───────── moving about ───────── */
  // a broken link (#%, #%E0) is read as no suburb, never a page error (fourth review)
  function hashSlug() { try { return decodeURIComponent(location.hash.replace(/^#/, '')); } catch (_) { return ''; } }
  function route(first) {
    const e = bySlug.get(hashSlug());
    if (mode === 'report') { if (e) suburb(e); else landing(); if (!first) window.scrollTo(0, 0); }
    else if (mode === 'teaser') { cur = e || null; wall(!!e); }
  }
  addEventListener('hashchange', () => route(false));
  $('pick').addEventListener('change', ev => { location.hash = ev.target.value; });
  document.addEventListener('click', ev => {
    const b = ev.target.closest('#chips button');
    if (b) { showAll = false; sel = b.dataset.k === 'recent' ? { type: 'recent', key: 'recent' } : Object.assign({ type: 'band', key: b.dataset.k }, bands[+b.dataset.k]); feature(); return; }
    if (ev.target.closest('#moreTiles')) { showAll = true; feature(); return; }
    const ph = ev.target.closest('#tiles .ph[data-id]');
    if (ph && P[ph.dataset.id] && P[ph.dataset.id].length && LB) {
      const x = cur.R.find(r => r.id === ph.dataset.id);
      LB.open({ items: P[ph.dataset.id].map((src, i) => ({ src, alt: x.a + ', photo ' + (i + 1), caption: x.a + ', ' + money(x.p) + ', sold ' + date(x.d) })), start: 0, label: 'Photos of ' + x.a, opener: ph });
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
    let note = '';
    if (textCode) {
      const j = await call({ action: 'text_open', code: textCode });
      if (j && j.ok === true && /^[A-Za-z0-9_-]{43}$/.test(j.token || '')) { token = j.token; kept.set(token); landOn = typeof j.suburb === 'string' ? j.suburb : ''; }
      else if (!token) note = j && j.reason === 'closed' ? 'That text link has expired. Ask for your report below and it comes straight to your email.' : sorry(j);
    }
    if (token) {
      let j = await call({ action: 'report', token });
      if (j && j.reason === 'busy') { await pause(1500); j = await call({ action: 'report', token }); }   // (seventh review) as the steps do
      if (j && j.ok === true) { D = j; look(j.look); report(); return; }
      if (j && j.reason === 'closed') { kept.set(''); token = ''; return open('That link isn\'t working any more. Ask for a new one below and it comes straight to your email.'); }
      main.innerHTML = `<div class="band"><div class="wrap"><p class="err" role="alert">${esc(sorry(j))}</p><p><button class="btn" type="button" onclick="location.reload()">Try again</button></p></div></div>`;
      return;
    }
    open(note);
  }
  async function open(note) {
    const j = await call({ action: 'open' });
    if (!j || j.ok !== true) { main.innerHTML = `<div class="band"><div class="wrap"><p class="err" role="alert">${esc(sorry(j))}</p><p><button class="btn" type="button" onclick="location.reload()">Try again</button></p></div></div>`; return; }
    D = j; stampAt = Date.now(); look(j.look); teaser(note); route(true);
  }
  // the pinned bar: shown only once the header has scrolled out of view
  (function () { const pin = $('pin'), hd = document.querySelector('header.top'); if (!pin || !hd || !('IntersectionObserver' in window)) return;
    new IntersectionObserver(es => { pin.hidden = es[es.length - 1].isIntersecting; }).observe(hd); })();
  start();
})();
