/* Portal security (P3, onboarding/SECURITY-PLAN.md): the lock that covers Tim's pages after 20 minutes, and the page that asks for his
   sign-in code. One file, used by the app (index.html and the portal bundle) and by the Quiet List's page (quiet/), so there is one of each.
   Nothing here runs, listens to anything that matters or is drawn until a page says the person signed in is Tim (MRELOCK.start), or that
   a code is due (MRELOCK.codeForm, MRELOCK.needCode). Vendors, buyers, lawyers and readers never see any of it.

   THE LOCK is a cover, not a sign-out: the page underneath stays exactly as it was (typed text, drawn signatures, scroll, uploads). It is a
   modal <dialog>, so it sits above every other layer, and the page below can't be reached by touch, keyboard or screen reader.
   Kept on this device only (localStorage, one set for each address):
     mreLock       { v, who, salt, hash, iter, made, cred }   the PIN as a salted, slow hash (PBKDF2), and the fingerprint or face key's public half
     mreLockAt     when Tim last touched any tab of this address (ms). 0: locked until it is unlocked, whatever the clock says
     mreLockFails  wrong PIN tries in a row
     mreLockLater  he said Not now: when (this visit; also in sessionStorage for the tab)
   Everything is judged by the clock, so a phone that slept, or a page opened again later, is covered before anything is drawn. */
(function (root) {
  'use strict';
  const LIMIT = 20 * 60000, SLACK = 1500, TRIES = 5, ITER = 600000;   // SLACK: the shared time is written about once a second, so it is never early
  const K = { set: 'mreLock', at: 'mreLockAt', bad: 'mreLockFails', later: 'mreLockLater', why: 'mreLockWhy', factor: 'mreCodeFactor' };
  const get = k => { try { return localStorage.getItem(k); } catch (_) { return null; } };
  const put = (k, v) => { try { if (v == null) localStorage.removeItem(k); else localStorage.setItem(k, String(v)); } catch (_) { } };
  const sget = k => { try { return sessionStorage.getItem(k); } catch (_) { return null; } };
  const sput = (k, v) => { try { if (v == null) sessionStorage.removeItem(k); else sessionStorage.setItem(k, String(v)); } catch (_) { } };
  const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const within = (p, ms, d) => Promise.race([Promise.resolve(p), new Promise(r => setTimeout(() => r(d), ms))]);

  /* ───────── the plain logic ───────── */
  // last: when this address was last touched; 0 is "locked until unlocked", null is "not known". A time more than a minute ahead of the clock is not believed.
  const isDue = (now, last) => !last || now - last >= LIMIT + SLACK || last - now > 60000;
  const b64 = u => btoa(String.fromCharCode(...new Uint8Array(u))), unb = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));
  const u64 = u => b64(u).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  const same = (a, b) => { a = new Uint8Array(a); b = new Uint8Array(b); if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i]; return d === 0; };
  const rnd = n => crypto.getRandomValues(new Uint8Array(n));
  const canHash = () => !!(root.crypto && crypto.subtle);
  async function pinHash(pin, salt, iter) {
    const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(pin), 'PBKDF2', false, ['deriveBits']);
    return new Uint8Array(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt, iterations: iter }, k, 256));
  }
  // what the sign-in token says of itself (never trusted for more than deciding which page to show: the database decides the rest)
  const claims = t => { try { return JSON.parse(new TextDecoder().decode(unb(String(t).split('.')[1].replace(/-/g, '+').replace(/_/g, '/')))) || {}; } catch (_) { return {}; } };
  const verified = list => (list || []).filter(f => f && f.status === 'verified' && (f.factor_type || 'totp') === 'totp');
  // a code is due: the account has one set up, and this sign-in has not given it. Read from the sign-in itself: no call is made
  const codeDue = (s, factors) => !!(s && s.access_token && claims(s.access_token).aal !== 'aal2' && verified(factors || (s.user && s.user.factors)).length);

  /* ───────── fingerprint or face: the device's own check, made for this address and checked here ───────── */
  const CD = buf => { try { return JSON.parse(new TextDecoder().decode(buf)); } catch (_) { return {}; } };
  const bioCan = async () => { try { return !!(root.PublicKeyCredential && canHash() && await within(PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable(), 3000, false)); } catch (_) { return false; } };
  async function bioMake(who, signal) {
    const challenge = rnd(32);
    const c = await navigator.credentials.create({ signal, publicKey: { challenge, rp: { id: location.hostname, name: 'McGuire portal' }, user: { id: rnd(16), name: who || 'Tim', displayName: 'Portal lock on this device' },
      pubKeyCredParams: [{ type: 'public-key', alg: -7 }, { type: 'public-key', alg: -257 }], attestation: 'none', timeout: 60000,
      authenticatorSelection: { authenticatorAttachment: 'platform', userVerification: 'required', residentKey: 'discouraged', requireResidentKey: false } } });
    const r = c && c.response, cd = r && CD(r.clientDataJSON), key = r && r.getPublicKey && r.getPublicKey();
    if (!key || cd.type !== 'webauthn.create' || cd.challenge !== u64(challenge) || cd.origin !== location.origin) throw new Error('not made');
    if (r.getAuthenticatorData && !(new Uint8Array(r.getAuthenticatorData())[32] & 4)) throw new Error('not checked');   // the device must have checked it was him
    return { id: b64(c.rawId), key: b64(key), alg: r.getPublicKeyAlgorithm() };
  }
  // an ECDSA answer comes as ASN.1; the browser's own checker wants the two numbers side by side
  function derToRaw(sig) { const s = new Uint8Array(sig); let i = s[1] & 0x80 ? 2 + (s[1] & 0x7f) : 2; const out = new Uint8Array(64);
    for (let n = 0; n < 2; n++) { const len = s[i + 1]; let v = s.slice(i + 2, i + 2 + len); while (v.length > 32) v = v.slice(1); out.set(v, n * 32 + 32 - v.length); i += 2 + len; } return out; }
  async function bioAsk(cred, signal) {
    const challenge = rnd(32);
    const a = await navigator.credentials.get({ signal, publicKey: { challenge, rpId: location.hostname, userVerification: 'required', timeout: 60000, allowCredentials: [{ type: 'public-key', id: unb(cred.id), transports: ['internal'] }] } });
    const r = a && a.response, cd = r && CD(r.clientDataJSON), ad = r && new Uint8Array(r.authenticatorData); if (!r) return false;
    if (b64(a.rawId) !== cred.id || cd.type !== 'webauthn.get' || cd.challenge !== u64(challenge) || cd.origin !== location.origin) return false;
    if (!same(ad.slice(0, 32), await crypto.subtle.digest('SHA-256', new TextEncoder().encode(location.hostname))) || !(ad[32] & 1) || !(ad[32] & 4)) return false;
    const signed = new Uint8Array(ad.length + 32); signed.set(ad); signed.set(new Uint8Array(await crypto.subtle.digest('SHA-256', r.clientDataJSON)), ad.length);
    const es = cred.alg === -7, imp = es ? { name: 'ECDSA', namedCurve: 'P-256' } : { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
    const key = await crypto.subtle.importKey('spki', unb(cred.key), imp, false, ['verify']);
    return crypto.subtle.verify(es ? { name: 'ECDSA', hash: 'SHA-256' } : imp, key, es ? derToRaw(r.signature) : r.signature, signed);
  }

  /* ───────── state ───────── */
  const settings = () => { try { const s = JSON.parse(get(K.set) || 'null'); return s && s.hash && s.salt ? s : null; } catch (_) { return null; } };
  const save = s => put(K.set, JSON.stringify(s));
  const S = { on: false, o: {}, last: 0, wrote: 0, up: false, locked: false, pane: '', pin: '', pin1: '', msg: '', busy: false, flow: '', dlg: null, back: null, title: null, code: null, waiting: false, eat: 0, keys: 0, held: false, fresh: false, checking: false };
  const doc = root.document, html = doc.documentElement;
  // came here from the link in the sign-in email: the token in the address, matched later with the sign-in it became
  const FROM_LINK = (/[#&]access_token=([^&]+)/.exec(root.location.hash) || [])[1] || '';
  const holding = () => { try { return !!S.o.hold(); } catch (_) { return false; } };
  const lastSeen = () => { const v = get(K.at); if (v === '0') return 0; return Math.max(+v || 0, S.last) || null; };
  const stamp = now => { S.last = now; if (get(K.at) !== '0') { S.wrote = now; put(K.at, now); } };

  /* ───────── the look (the page's own colours and type, wherever it is) ───────── */
  const CSS = `
.lk-cover { position: fixed; inset: 0; width: 100%; max-width: none; height: 100%; height: 100dvh; max-height: none; margin: 0; padding: 0; border: 0; overflow-y: auto; overscroll-behavior: contain; background: var(--bg, #F7F5F2); color: var(--ink, #2B2A28); font-family: var(--body, var(--sans, system-ui, sans-serif)); font-size: 17px; line-height: 1.5; }
.lk-cover::backdrop { background: var(--bg, #F7F5F2); }
.lk-in { min-height: calc(100% + 1px); box-sizing: border-box; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; padding: calc(28px + env(safe-area-inset-top, 0px)) 16px calc(28px + env(safe-area-inset-bottom, 0px)); }
.lk-in > * { max-width: 420px; }
.lk-mark { font-family: var(--display, var(--serif, Georgia, serif)); font-size: 30px; font-weight: 600; line-height: 1.1; margin: 0 0 10px; }
.lk-in h1, .lk-form h1 { font-family: var(--display, var(--serif, Georgia, serif)); font-weight: 500; font-size: 34px; line-height: 1.1; margin: 0 0 10px; }
.lk-in h1:focus, .lk-form h1:focus { outline: none; }
.lk-in p { margin: 0 0 10px; }
.lk-small { font-size: 15px; color: var(--muted, #6E6A65); }
.lk-btns { display: flex; flex-direction: column; gap: 10px; width: 100%; max-width: 260px; margin-top: 10px; }
.lk-b { font: inherit; font-weight: 600; font-size: 16px; min-height: 48px; padding: 8px 16px; border-radius: 10px; border: 1px solid var(--line, #E4E0DA); background: transparent; color: var(--ink, #2B2A28); cursor: pointer; }
.lk-b.go { background: var(--accent-fill, #C23A25); color: var(--on-accent, #fff); border-color: transparent; }
.lk-b[disabled] { opacity: .55; cursor: default; }
.lk-b.txt { border-color: transparent; font-weight: 500; text-decoration: underline; text-underline-offset: 3px; min-height: 44px; }
.lk-b:focus-visible, .lk-k:focus-visible { outline: 2px solid var(--accent, #D9432C); outline-offset: 2px; }
.lk-dots { display: flex; gap: 12px; justify-content: center; margin: 14px 0 18px; }
.lk-dots i { width: 14px; height: 14px; border-radius: 50%; border: 2px solid var(--accent, #D9432C); box-sizing: border-box; }
.lk-dots i.on { background: var(--accent, #D9432C); }
.lk-keys { display: grid; grid-template-columns: repeat(3, 64px); gap: 10px; justify-content: center; margin-bottom: 8px; }
.lk-k { width: 64px; height: 64px; border-radius: 50%; border: 1px solid var(--line, #E4E0DA); background: var(--surface, #fff); color: var(--ink, #2B2A28); font: inherit; font-size: 22px; cursor: pointer; display: grid; place-items: center; padding: 0; touch-action: manipulation; }
.lk-k.del { border-color: transparent; background: transparent; font-size: 15px; }
.lk-msg { min-height: 24px; color: var(--accent, #C23A25); font-size: 15.5px; margin: 0 0 6px !important; }
.lk-form { max-width: 440px; margin: 0 auto; text-align: left; }
.lk-code { position: relative; display: grid; grid-template-columns: repeat(6, minmax(0, 1fr)); gap: 6px; margin: 14px 0 6px; max-width: 360px; }
.lk-code span { border: 1px solid var(--line, #E4E0DA); border-radius: 8px; height: 52px; display: grid; place-items: center; font-size: 24px; background: var(--surface, #fff); font-variant-numeric: tabular-nums; }
.lk-code span.at { border-color: var(--line, #E4E0DA); }
.lk-code:focus-within span.at { border-color: var(--accent, #D9432C); box-shadow: inset 0 0 0 1px var(--accent, #D9432C); }
.lk-code input { position: absolute; inset: 0; width: 100%; height: 100%; min-height: 0; margin: 0; padding: 0; border: 0; opacity: 0; font-size: 24px; background: transparent; }
.lk-form .lk-b.go { width: 100%; margin-top: 10px; }
html.lk-on body > *:not(.lk-cover), html.lk-veil body > *:not(.lk-cover), html.lk-veil body :fullscreen { opacity: 0 !important; transition: none !important; }
@media print { html.lk-on body > *:not(.lk-cover) { display: none !important; } }
@media (max-height: 600px) { .lk-in { justify-content: flex-start; } .lk-k { height: 52px; } }`;
  function css() { if (doc.getElementById('lkCss')) return; const s = doc.createElement('style'); s.id = 'lkCss'; s.textContent = CSS; doc.head.appendChild(s); }

  /* ───────── the cover ───────── */
  const B = (act, text, cls) => `<button class="lk-b ${cls || ''}" type="button" data-lk="${act}"${S.busy && !(S.ac && !/^bio(yes)?$/.test(act)) ? ' disabled' : ''}>${text}</button>`;   // while the device asks for a finger, every other way on stays open
  const pad = () => `<div class="lk-dots" role="img" aria-label="${S.pin.length} of 6 numbers typed">${[0, 1, 2, 3, 4, 5].map(i => `<i class="${i < S.pin.length ? 'on' : ''}"></i>`).join('')}</div>
    <p class="lk-msg" role="alert">${esc(S.msg)}</p>
    <div class="lk-keys" translate="no">${[1, 2, 3, 4, 5, 6, 7, 8, 9].map(n => `<button class="lk-k" type="button" data-lk-n="${n}">${n}</button>`).join('')}<span></span><button class="lk-k" type="button" data-lk-n="0">0</button><button class="lk-k del" type="button" data-lk="del" aria-label="Delete the last number">Delete</button></div>`;
  const PANES = {
    lock: () => `<p class="lk-mark" translate="no">dunnerstunner</p><h1 tabindex="-1">Locked</h1>${S.msg ? `<p class="lk-msg" role="alert">${esc(S.msg)}</p>` : ''}
      <div class="lk-btns">${B('bio', 'Unlock with fingerprint or face', 'go')}${B('pin', 'Use my PIN')}</div>`,
    pin: () => `<p class="lk-mark" translate="no">dunnerstunner</p><h1 tabindex="-1">Type your PIN</h1>${pad()}
      <div class="lk-btns" style="margin-top:0">${hasBio() ? B('bio', 'Use fingerprint or face') : ''}${B('forgot', 'Forgotten your PIN?', 'txt')}</div>`,
    forgot: () => `<h1 tabindex="-1">Forgotten your PIN?</h1><p>Sign in again with your email, then choose a new one. This needs signal.</p>
      <p class="lk-small">Answers, captures and photos still waiting on this device stay here, and send once you have signed in. Anything typed on a page and not saved is lost.</p>
      <div class="lk-btns">${B('forgotgo', 'Sign in again', 'go')}${B('pinback', 'Back')}</div>`,
    out: () => `<h1 tabindex="-1">Signing out</h1><p>${S.why === 'tries' ? 'That was five wrong tries, so this device is being signed out.' : S.why === 'ended' ? 'A code was typed on another device, which ended this sign-in.' : 'This device is being signed out.'} What is waiting on it stays here.</p>`,
    first: () => `<h1 tabindex="-1">Lock this device</h1><p>After 20 minutes without a touch, your pages here are covered until you unlock them. Nothing underneath is lost.</p><p>${'Choose a six-number PIN.'}</p>${pad()}
      ${B('later', 'Not now', 'txt')}<p class="lk-small">Not now means this device has no lock for this visit.</p>`,
    now: () => `<h1 tabindex="-1">Your PIN now</h1><p>Type the PIN you have, to change it.</p>${pad()}${B('cancel', 'Cancel', 'txt')}`,
    fresh: () => `<h1 tabindex="-1">Choose a new PIN</h1><p>Six numbers.</p>${pad()}${B('cancel', 'Cancel', 'txt')}`,
    again: () => `<h1 tabindex="-1">Type it again</h1><p>To be sure it is the one you meant.</p>${pad()}${B('restart', 'Start again', 'txt')}`,
    bio: () => `<h1 tabindex="-1">Unlock with your fingerprint or face?</h1><p>Your PIN stays as the backup.</p>${S.msg ? `<p class="lk-msg" role="alert">${esc(S.msg)}</p>` : ''}
      <div class="lk-btns">${B('bioyes', 'Yes, set it up', 'go')}${B('biono', 'Just the PIN')}</div>`,
    code: () => '<div class="lk-form" id="lkCodeBox"></div>',
  };
  const hasBio = () => { const s = settings(); return !!(s && s.cred && root.PublicKeyCredential); };
  function draw(pane, keep) {
    const was = S.pane; if (pane && pane !== was) { S.pane = pane; if (!keep) { S.pin = ''; S.msg = ''; } }
    if (!S.dlg) return;
    const f = doc.activeElement, fk = !pane && f && S.dlg.contains(f) ? (f.dataset.lkN != null ? `[data-lk-n="${f.dataset.lkN}"]` : f.dataset.lk ? `[data-lk="${f.dataset.lk}"]` : '') : '';
    S.dlg.innerHTML = `<div class="lk-in" id="lkPane" data-pane="${S.pane}">${PANES[S.pane]()}</div>`;
    const h = S.dlg.querySelector('h1'); if (h) { h.id = 'lkH'; S.dlg.setAttribute('aria-labelledby', 'lkH'); }
    if (S.pane === 'code' && S.code) formIn(S.dlg.querySelector('#lkCodeBox'), S.code);
    const to = (fk && S.dlg.querySelector(fk)) || (S.pane === 'code' ? S.dlg.querySelector('input') : S.dlg.querySelector('h1'));
    if (to) to.focus({ preventScroll: true });
    if (pane) S.dlg.scrollTop = 0;
    titled();
  }
  // the dots and the line under them alone, so a quick second tap never lands on a key that has just been drawn again
  function dots() { if (!S.dlg) return; const d = S.dlg.querySelector('.lk-dots'), m = S.dlg.querySelector('.lk-msg'); if (d) { d.setAttribute('aria-label', `${S.pin.length} of 6 numbers typed`); [...d.children].forEach((x, i) => { x.className = i < S.pin.length ? 'on' : ''; }); } if (m && m.textContent !== S.msg) m.textContent = S.msg; }
  const caret = e => { try { return e && e.selectionStart != null ? [e.selectionStart, e.selectionEnd] : null; } catch (_) { return null; } };
  function cover(pane) {
    css(); wire();
    if (!S.up) {
      S.back = { el: doc.activeElement, sel: caret(doc.activeElement), x: root.scrollX, y: root.scrollY, url: location.href, state: history.state };
      S.up = true; html.classList.add('lk-on'); S.dlg = raise();
      clearInterval(S.t1); S.t1 = setInterval(hold1, 1000);
    }
    if (S.ac) { S.ac.abort(); S.ac = null; }
    S.busy = false; S.pane = ''; draw(pane);
  }
  function raise() {
    const d = doc.createElement('dialog'); d.className = 'lk-cover'; d.id = 'lkCover'; d.setAttribute('closedby', 'none');
    d.addEventListener('cancel', e => e.preventDefault());
    // whatever closes it (some phones' Back closes a dialog without asking), it goes straight back up
    d.addEventListener('close', () => { if (S.up && S.dlg === d) { try { d.showModal(); } catch (_) { } } });
    doc.body.appendChild(d); try { d.showModal(); } catch (_) { d.setAttribute('open', ''); d.style.zIndex = 2147483647; }
    return d;
  }
  // once a second while covered: still on the page, still on top, and the address to come back to
  function hold1() {
    if (!S.up) return clearInterval(S.t1);
    if (!S.dlg.isConnected) { S.dlg = raise(); draw(); }
    S.back.url = location.href; S.back.state = history.state;
    if (!S.locked) check();
  }
  // the browser tab's own name: "Locked" while it is locked, whatever the page underneath sets meanwhile, and then what the page last set
  let titleWatch = null;
  function titled() {
    const hide = S.up && S.locked;
    if (hide && S.title == null) { S.title = doc.title; doc.title = 'Locked'; titleWatch = new MutationObserver(() => { if (S.title != null && doc.title !== 'Locked') { S.title = doc.title; doc.title = 'Locked'; } }); titleWatch.observe(doc.head, { childList: true, subtree: true, characterData: true }); }
    else if (!hide && S.title != null) { const t = S.title; S.title = null; titleWatch.disconnect(); doc.title = t; }
  }
  function uncover() {
    if (!S.up) return;
    if (S.ac) { S.ac.abort(); S.ac = null; }
    const b = S.back, d = S.dlg; S.up = false; S.locked = false; S.busy = false; S.dlg = null; S.pane = ''; S.pin = S.pin1 = S.msg = ''; clearInterval(S.t1); titled();
    html.classList.remove('lk-on'); try { d.close(); } catch (_) { } d.remove();
    if (root.scrollX !== b.x || root.scrollY !== b.y) root.scrollTo(b.x, b.y);
    // the cursor too: the dialog hands the focus back while the page is still out of reach, and what he types would then go nowhere
    if (b.el && b.el.isConnected && b.el !== doc.body) { try { if (doc.activeElement === b.el) b.el.blur(); b.el.focus({ preventScroll: true }); if (b.sel) b.el.setSelectionRange(b.sel[0], b.sel[1]); } catch (_) { } }
  }
  // what comes after a lock is opened or a set-up is finished: a code that is due, or the page
  function next() { S.locked = false; if (S.code && !holding()) cover('code'); else uncover(); }
  function lockUp() { S.locked = true; cover(hasBio() ? 'lock' : 'pin'); if ((+get(K.bad) || 0) >= TRIES) signOut('tries'); }

  // the one judgement: made on opening, on every touch, every few seconds, and whenever the page comes back to the front
  function check() {
    if (!S.on || S.checking || S.pane === 'out') return;
    S.checking = true;
    try {
      if (!S.locked && settings()) {
        if (isDue(Date.now(), lastSeen())) {
          if (get(K.at) !== '0') put(K.at, 0);   // from here only an unlock clears it, in every tab
          if (holding()) return watch(true);   // someone is signing on this device: it covers when that page is left
          watch(false); return lockUp();
        }
      }
      if (S.code && !S.up) { if (holding()) return watch(true); watch(false); return cover('code'); }
      watch(false);
    } finally { S.checking = false; }
  }
  // while it waits for a signing page to be left, every change of the page is looked at before it is drawn on the screen
  let watcher = null;
  function watch(on) {
    S.waiting = on;
    if (!on) { if (watcher) { watcher.disconnect(); watcher = null; } return; }
    if (!watcher) { watcher = new MutationObserver(() => check()); watcher.observe(doc.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['hidden', 'class'] }); }
  }
  function unlock() { put(K.bad, null); put(K.at, Date.now()); S.last = S.wrote = Date.now(); next(); }

  /* ───────── the PIN ───────── */
  function press(n) {
    if (S.ac) stopBio(); if (S.busy || S.pin.length >= 6 || !/^(pin|first|now|fresh|again)$/.test(S.pane)) return;
    if (S.msg) S.msg = '';
    S.pin += n; dots(); if (S.pin.length === 6) { S.busy = true; setTimeout(pinDone, 60); }   // the sixth dot is seen before the check
  }
  async function pinDone() {
    const p = S.pin, pane = S.pane;
    if (pane === 'first' || pane === 'fresh') { S.pin1 = p; S.busy = false; return draw('again'); }
    if (pane === 'again') {
      if (p !== S.pin1) { S.busy = false; S.pin1 = ''; draw(S.flow === 'change' ? 'fresh' : 'first'); S.msg = 'Those two weren\'t the same. Choose your PIN again.'; return dots(); }
      const salt = rnd(16); let hash; try { hash = await pinHash(p, salt, ITER); } catch (_) { S.busy = false; S.pin = ''; S.msg = 'That wasn\'t saved. Type it again.'; return dots(); }
      const old = S.flow === 'change' ? settings() : null;
      save({ v: 1, who: S.o.who || '', salt: b64(salt), hash: b64(hash), iter: ITER, made: new Date().toISOString(), cred: old ? old.cred || null : null });
      put(K.bad, null); put(K.at, Date.now()); S.last = Date.now(); S.pin1 = S.pin = ''; S.busy = false; put(K.later, null); sput(K.later, null);
      if (S.flow !== 'change' && await bioCan()) return S.up && !S.locked ? draw('bio') : null;
      return setDone();
    }
    // the PIN now: counted before it is checked, so a page reloaded in the middle still counts it
    const n = (+get(K.bad) || 0) + 1; put(K.bad, n);
    const s = settings(); let ok = false; try { ok = !!s && same(await pinHash(p, unb(s.salt), s.iter), unb(s.hash)); } catch (_) { }
    if (S.pane !== pane) return;
    S.busy = false; S.pin = '';
    if (ok) { if (pane === 'now') { put(K.bad, null); return draw('fresh'); } return unlock(); }
    if (n >= TRIES) return signOut('tries');
    S.msg = `That isn't it. ${TRIES - n} ${TRIES - n === 1 ? 'try' : 'tries'} left, then this device is signed out.`; dots();
  }
  function setDone(bio) { const ch = S.flow === 'change'; S.flow = ''; S.o.toast && S.o.toast(ch ? 'Your PIN is changed' : bio ? 'This device now locks. Fingerprint or face opens it.' : 'This device now locks'); next(); changed(); }
  const changed = () => { try { S.o.changed && S.o.changed(); } catch (_) { } };
  function later() { S.flow = ''; sput(K.later, 1); put(K.later, Date.now()); S.o.toast && S.o.toast('No lock on this device for this visit'); next(); }
  // Not now lasts for the visit: this tab, and any other opened within 20 minutes of the last one
  const isLater = () => { const l = +get(K.later) || 0, on = !!sget(K.later) || (l && Date.now() - l < LIMIT); if (on) put(K.later, Date.now()); return on; };

  /* ───────── fingerprint or face ───────── */
  // The browser's own time limit on the prompt is only a request, so there is one here too; and choosing the PIN ends the prompt.
  const BIO_MS = 65000;
  function stopBio() { const a = S.ac; S.ac = null; S.busy = false; if (a) a.abort(); if (S.up) draw(); }
  async function bioGo() {
    const s = settings(); if (!s || !s.cred || S.busy) return;
    const ac = S.ac = new AbortController(); S.busy = true; S.msg = ''; draw(); let ok = false, why = '';
    try { ok = await within(bioAsk(s.cred, ac.signal), BIO_MS, false); } catch (e) { why = String((e && e.name) || ''); }
    if (S.ac !== ac) return;
    S.ac = null; ac.abort(); S.busy = false; if (ok) return unlock();
    S.msg = why === 'InvalidStateError' || why === 'NotFoundError' ? 'This device no longer has that fingerprint or face key. Use your PIN.' : 'That didn\'t open it. Try again, or use your PIN.'; draw();
  }
  async function bioAdd(signal) { const s = settings(); if (!s) return false; const cred = await bioMake(s.who, signal); if (signal && signal.aborted) return false; save(Object.assign(settings() || s, { cred })); changed(); return true; }
  async function bioYes() {
    if (S.busy) return; const ac = S.ac = new AbortController(); S.busy = true; S.msg = ''; draw(); let ok = false;
    try { ok = await within(bioAdd(ac.signal), BIO_MS, false); } catch (_) { }
    if (S.ac !== ac) return;
    S.ac = null; ac.abort(); S.busy = false; if (S.pane !== 'bio') return; if (ok) return setDone(true);
    S.msg = 'That wasn\'t set up. Try again, or carry on with just the PIN.'; draw();
  }

  /* ───────── signing this device out (five wrong tries, a forgotten PIN, or his choice at the code) ─────────
     The page signs out its own way and keeps everything waiting on the device; the lock's settings go only after the sign-in has gone. */
  async function signOut(why) {
    if (S.pane === 'out') return; if (!S.up) cover('out'); S.why = why; S.locked = S.locked || !!settings(); draw('out'); sput(K.why, why);
    try { await S.o.signOut(why); } catch (e) { console.error(e); }
    if (why !== 'ended') forget(); S.on = false; S.o.leave();
  }
  function forget() { [K.at, K.bad, K.later, K.set].forEach(k => put(k, null)); sput(K.later, null); S.last = 0; }
  // the sign-in has gone and the sign-in page is drawn: nothing left to cover
  function stop() { S.on = false; S.code = null; watch(false); html.classList.remove('lk-veil'); S.locked = false; uncover(); }
  const whyNote = () => { const w = sget(K.why); return w === 'tries' ? 'This device was signed out after five wrong PIN tries. Sign in again, then choose a new PIN. Anything waiting to send is still here.' : w === 'forgot' ? 'Sign in again, then choose a new PIN. Anything waiting to send is still here.' : w === 'ended' ? 'This sign-in ended, because a code was typed on another device. Sign in again. Anything waiting to send is still here.' : w === 'gone' ? 'This sign-in has ended. Sign in again to carry on.' : ''; };
  // Typing a code on one device ends every sign-in on the account that hasn't given one. No code can bring such a sign-in back: only a new link does.
  const isEnded = e => !!e && (e.name === 'AuthSessionMissingError' || /^session_(not_found|expired)$/.test(e.code || '') || /session missing|session_id claim/i.test(String(e.message || '')));
  function ended(ctx) { sput(K.why, 'ended'); if (S.up && S.on) { S.code = null; return signOut('ended'); } if (ctx.onEnded) return ctx.onEnded(); location.reload(); }

  /* ───────── the sign-in code: one form, on a page of its own or on the cover ─────────
     ctx: { sb, session, factors, onOk, onOut, onEnded }. Each of his devices has its own code, so what he types is tried against each in turn. */
  const boxes = id => { css(); return `<div class="lk-code" translate="no">${[0, 1, 2, 3, 4, 5].map(i => `<span aria-hidden="true" class="${i ? '' : 'at'}"></span>`).join('')}<input id="${id}" type="text" inputmode="numeric" autocomplete="one-time-code" aria-label="Six-number code" data-nodirty></div>`; };
  function paint(inp) { const v = inp.value.replace(/\D/g, '').slice(0, 6); if (v !== inp.value) inp.value = v; const sp = inp.parentNode.querySelectorAll('span'); sp.forEach((x, i) => { x.textContent = v[i] || ''; x.className = i === Math.min(v.length, 5) ? 'at' : ''; }); return v; }
  const FORM = { ctx: null, el: null, busy: false };
  function formIn(el, ctx) {
    css(); FORM.ctx = ctx; FORM.el = el; FORM.busy = false; el.classList.add('lk-form');
    el.innerHTML = `<h1 tabindex="-1">One more step</h1><p>Open the code app on your phone and type the six numbers it shows.</p>${boxes('lkCode')}
      <p class="lk-msg" role="alert" id="lkCodeMsg"></p><button class="lk-b go" type="button" data-lk="codego" id="lkCodeGo">Continue</button>
      <p class="lk-small" style="margin-top:14px">${verified(ctx.factors || (ctx.session && ctx.session.user && ctx.session.user.factors)).length > 1 ? 'Lost your phone? Use your second device.' : 'The numbers change every 30 seconds. Any set still showing will do.'}</p>
      ${ctx.onOut ? '<p class="lk-small" id="lkCodeKeep">What is on this page stays as it is, and anything waiting sends once the code is in.</p><button class="lk-b txt" type="button" data-lk="codeout">Sign out on this device</button>' : ''}`;
  }
  const say = m => { const el = FORM.el && FORM.el.querySelector('#lkCodeMsg'); if (el) el.textContent = m; };
  const isNet = e => /failed to fetch|network|load failed|timeout|no signal/i.test(String((e && (e.message || e.name)) || e || '')) || (e && e.name === 'AuthRetryableFetchError');
  function codeWords(e) {
    if (isEnded(e)) return 'This sign-in has ended. Sign in again with your email.';
    if (isNet(e)) return 'No signal. The code needs signal to be checked: try again when you have it.';
    if (e && (e.status === 429 || /rate limit/i.test(String(e.message || '')))) return 'Too many tries just now. Wait a minute, then type the newest numbers.';
    return 'Those numbers didn\'t match. Type the newest ones the app shows.';
  }
  async function verify(sb, factorId, code) {
    try {
      const c = await within(sb.auth.mfa.challenge({ factorId }), 20000, { error: { message: 'timeout' } }); if (c.error) return c.error;
      const v = await within(sb.auth.mfa.verify({ factorId, challengeId: c.data.id, code }), 20000, { error: { message: 'timeout' } }); return v.error || null;
    } catch (e) { return e || { message: 'timeout' }; }
  }
  async function codeGo() {
    const ctx = FORM.ctx, inp = FORM.el && FORM.el.querySelector('#lkCode'); if (!ctx || !inp || FORM.busy) return;
    const code = paint(inp); if (code.length !== 6) return say('Type all six numbers.');
    const go = FORM.el.querySelector('#lkCodeGo'); FORM.busy = true; say(''); go.disabled = true; go.textContent = 'Checking...';
    let list = verified(ctx.factors || (ctx.session && ctx.session.user && ctx.session.user.factors)), err = null, ok = false;
    const fav = get(K.factor); list = list.slice().sort((a, b) => (b.id === fav) - (a.id === fav));
    for (const f of list) { err = await verify(ctx.sb, f.id, code); if (!err) { ok = true; put(K.factor, f.id); break; } if (isNet(err) || isEnded(err) || err.status === 429) break; }
    // a device taken off since this sign-in was made: the list is read again, once
    if (!ok && err && /not found/i.test(String(err.message || '')) && !ctx.again) { ctx.again = true; try { const u = await ctx.sb.auth.getUser(); if (u && u.data && u.data.user) { ctx.factors = u.data.user.factors || []; FORM.busy = false; if (verified(ctx.factors).length) return codeGo(); await ctx.sb.auth.refreshSession(); ok = true; } } catch (_) { } }
    FORM.busy = false; if (FORM.ctx !== ctx) return;
    if (!ok && isEnded(err)) return ended(ctx);
    if (ok) { if (!S.on) S.fresh = true; ctx.onOk(); return; }
    go.disabled = false; go.textContent = 'Continue'; say(codeWords(err)); if (!isNet(err)) { inp.value = ''; paint(inp); } inp.focus({ preventScroll: true });
  }
  // a code fell due while he was working: the same form on the cover, over the page as it is (after the lock, when that is up too)
  function needCode(ctx) { if (S.code || !S.on) return; S.code = ctx; if (!S.up) check(); }
  function codeDone() { const was = S.code; S.code = null; if (S.up && S.pane === 'code') uncover(); return !!was; }

  /* ───────── hands on the page ───────── */
  function act(name) {
    if (S.ac && !/^bio(yes)?$/.test(name)) stopBio(); if (S.busy) return;   // a PIN being checked: its answer first
    if (name === 'bio') return bioGo(); if (name === 'pin' || name === 'pinback') { S.msg = ''; return draw('pin'); }
    if (name === 'del') { if (!S.busy && S.pin) { S.pin = S.pin.slice(0, -1); dots(); } return; }
    if (name === 'forgot') return draw('forgot'); if (name === 'forgotgo') { if (navigator.onLine === false) { S.msg = 'No signal. Signing in again needs signal: try when you have it.'; return draw('pin', true); } return signOut('forgot'); }
    if (name === 'later') return later(); if (name === 'cancel') { S.flow = ''; return next(); } if (name === 'restart') { S.pin1 = ''; return draw(S.flow === 'change' ? 'fresh' : 'first'); }
    if (name === 'bioyes') return bioYes(); if (name === 'biono') { S.busy = false; return setDone(); }
    if (name === 'codego') return codeGo(); if (name === 'codeout' && S.code) { S.code = null; return signOut('code'); }
  }
  function ours(e) {
    const t = e.target && e.target.closest ? e.target : null;
    if (e.type === 'click' && t) { const b = t.closest('[data-lk],[data-lk-n]'); if (b && !b.disabled) { if (b.dataset.lkN != null) press(b.dataset.lkN); else act(b.dataset.lk); } }
    if (e.type === 'input' && t && t.id === 'lkCode') { if (paint(t).length === 6) codeGo(); }
    if (e.type === 'keydown') {
      if (e.key === 'Escape') return e.preventDefault();
      if (t && t.id === 'lkCode') { if (e.key === 'Enter') { e.preventDefault(); codeGo(); } return; }
      // typing that was under way when the cover came up is not a try at the PIN: keys count after a short pause, and never from one held down
      if (S.keys) { const now = performance.now(); if (now - S.keys < 700) { S.keys = now; return e.preventDefault(); } S.keys = 0; }
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      if (/^[0-9]$/.test(e.key)) { e.preventDefault(); return e.repeat ? undefined : press(e.key); }
      if (e.key === 'Backspace') { e.preventDefault(); return act('del'); }
      if (/^(Arrow|Page|Home|End)/.test(e.key) || (e.key === ' ' && !(t && t.closest('button')))) e.preventDefault();
    }
  }
  // Heard before any page's own handlers. Uncovered: a touch is noted (or, if the 20 minutes have already gone, covers instead of landing).
  // Covered: nothing pressed or typed reaches the page underneath. A file chosen from a window that was already open still arrives.
  const HAND = ['pointerdown', 'pointermove', 'touchstart', 'touchmove', 'wheel', 'keydown', 'click'];
  const REST = ['pointerup', 'pointercancel', 'touchend', 'mousedown', 'mouseup', 'mousemove', 'dblclick', 'contextmenu', 'keyup', 'keypress', 'beforeinput', 'input', 'change', 'focusin', 'focusout', 'paste', 'copy', 'cut', 'drop', 'dragover'];
  const SCROLL = /^(touch|wheel)/;   // listened to without holding up a scroll
  let mx = null, my = null;
  function touched(e) {
    if (!e.isTrusted || !S.on || S.locked || !settings()) return false;
    if (e.type === 'pointermove') { if (e.screenX === mx && e.screenY === my) return false; mx = e.screenX; my = e.screenY; }
    const now = Date.now();
    if (isDue(now, lastSeen())) { check(); return S.locked; }
    S.last = now; if (now - S.wrote > 1000 || now < S.wrote) stamp(now);
    return false;
  }
  // his own hand brought the cover up: S.held is that touch, until the next one begins; S.keys is typing that was under way
  const raised = e => { S.eat = performance.now(); if (e.type === 'keydown') S.keys = S.eat; else S.held = true; };
  function heard(e) {
    const hand = HAND.includes(e.type); if (hand && html.classList.contains('lk-veil')) look();
    if (!S.up) { if (hand && touched(e)) { if (e.cancelable && !SCROLL.test(e.type)) e.preventDefault(); e.stopImmediatePropagation(); raised(e); } return; }
    if (hand && !S.locked && touched(e)) { e.stopImmediatePropagation(); raised(e); return; }
    // the touch that brought the cover up ends on it: the rest of that same touch, or a click begun as it came up, never presses a key of the cover
    if (e.type === 'pointerdown') S.held = false; else if (S.held && /^(pointerup|touchend)$/.test(e.type)) S.eat = performance.now();   // held for a while: counted from when it lets go
    if ((e.type === 'pointerdown' || e.type === 'keydown') && performance.now() - S.eat > 400) S.eat = 0; else if (S.eat && e.type === 'click' && performance.now() - S.eat < 700) { e.preventDefault(); e.stopImmediatePropagation(); return; }
    const inside = e.target instanceof Node && S.dlg && S.dlg.contains(e.target);
    if (inside || e.type === 'keydown') ours(e);
    else if ((e.type === 'change' || e.type === 'input') && !inside) return;
    else if (e.cancelable && !SCROLL.test(e.type)) e.preventDefault();
    e.stopImmediatePropagation();
  }
  // Back and forward while covered: he stays where he is (the page underneath never hears of it)
  ['popstate', 'hashchange'].forEach(t => root.addEventListener(t, e => { if (!S.up) return; e.stopImmediatePropagation(); if (location.href !== S.back.url) { try { history.pushState(S.back.state, '', S.back.url); } catch (_) { } } }, true));
  // Everything else listens only once a page has said it is Tim (or that a code is due): a vendor's page has none of it
  let wired = false;
  const veil = () => { if (doc.visibilityState === 'hidden') { if (!S.on || !settings()) return; if (S.last && !S.locked && get(K.at) !== '0') { S.wrote = S.last; put(K.at, Math.max(S.last, +get(K.at) || 0)); } if (!S.up && !holding()) html.classList.add('lk-veil'); } else look(); };
  // looked at again: covered if it is due, and never left blank (a phone may miss the event that says the page is back)
  const look = () => { check(); if (doc.visibilityState !== 'hidden') html.classList.remove('lk-veil'); };
  function wire() {
    if (wired) return; wired = true;
    HAND.concat(REST).forEach(t => root.addEventListener(t, heard, { capture: true, passive: SCROLL.test(t) }));
    doc.addEventListener('visibilitychange', veil);
    root.addEventListener('pagehide', () => { if (S.on && settings() && S.last && !S.locked && get(K.at) !== '0') put(K.at, Math.max(S.last, +get(K.at) || 0)); });
    ['pageshow', 'focus', 'beforeprint', 'online'].forEach(t => root.addEventListener(t, look));
    setInterval(() => { if (S.on) look(); }, 5000);
    root.addEventListener('storage', e => {
      if (!S.on) return;
      if (e.key === K.at || e.key === null) {
        if (S.locked && S.pane !== 'out' && e.newValue && e.newValue !== '0' && !isDue(Date.now(), +e.newValue)) { S.last = +e.newValue; next(); }   // opened in another tab
        else check();
      }
      if (e.key === K.set && e.newValue && S.up && !S.locked && /^(first|again|bio)$/.test(S.pane) && S.flow !== 'change') { S.flow = ''; S.last = Date.now(); next(); }   // set up in another tab
      if ((e.key === K.set || e.key === null) && !settings() && S.o.gone) S.o.gone();   // signed out in another tab
    });
    // the browser's own questions can't be covered: an answer given after the 20 minutes have gone counts as No, and the page is covered
    ['confirm', 'prompt', 'alert'].forEach(n => { const f = root[n]; if (typeof f !== 'function') return; root[n] = function (...a) { const r = f.apply(root, a); if (S.on && !S.up && settings()) { check(); if (S.locked) return n === 'confirm' ? false : n === 'prompt' ? null : undefined; } return r; }; });
  }

  /* ───────── what a page calls ─────────
     start({ who, hold, signOut, leave, toast, gone, changed, session, offer }): the person signed in is Tim. Call it before anything of his is
     drawn; calling it again is harmless. hold(): someone is signing on this device. signOut(): sign this device out, keeping what waits. leave():
     draw or load the sign-in page. */
  function start(o) {
    S.o = Object.assign({ hold: () => false, signOut: async () => { }, leave: () => location.reload() }, o);
    const s = settings(), t = o.session && o.session.access_token, iat = t ? +claims(t).iat || 0 : 0;
    if (s && s.who && o.who && s.who !== o.who) forget();   // another agent's lock, on a device handed over
    if ((FROM_LINK && FROM_LINK === t && (!iat || Date.now() - iat * 1000 < 600000)) || S.fresh) { S.fresh = false; if (settings()) { put(K.bad, null); put(K.at, Date.now()); S.last = Date.now(); } }   // just signed in: that is him
    S.on = true; wire(); sput(K.why, null);
    if (settings()) return check();
    if (o.offer !== false && canHash() && root.HTMLDialogElement && !S.up && !isLater()) { S.flow = 'first'; cover('first'); }
  }
  root.MRELOCK = {
    start, stop, check, forget, whyNote, codeDue, needCode, codeDone, codeForm: (el, ctx) => { formIn(el, ctx); if (!el._lk) { el._lk = true; ['click', 'input', 'keydown'].forEach(n => el.addEventListener(n, ours)); } const i = el.querySelector('input'); if (i) i.focus({ preventScroll: true }); },
    boxes, paint, verify, codeWords, isEnded, ended, because: w => sput(K.why, w), verified, bioCan, covered: () => S.up, locked: () => S.locked, waiting: () => S.waiting,
    state: () => { const s = settings(); return { set: !!s, bio: !!(s && s.cred), can: canHash() && !!root.HTMLDialogElement }; },
    setUp: () => { S.flow = 'first'; cover('first'); }, change: () => { S.flow = 'change'; cover('now'); }, bioAdd: () => bioAdd(), bioRemove: () => { const s = settings(); if (s) { s.cred = null; save(s); changed(); } },
    lockNow: () => { if (!settings()) return; put(K.at, 0); check(); },
    core: { LIMIT, SLACK, TRIES, isDue, claims, pinHash, b64, unb, K },
  };
})(window);
