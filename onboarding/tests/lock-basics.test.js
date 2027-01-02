// The lock (100, SECURITY-PLAN.md part A), on the portal and on packages, against the mock database with invented sample data. Covers: setting it up
// (offered as the portal opens, the PIN typed twice, never kept or sent as typed), Not now; 20 minutes and never sooner, by the clock; covering
// before anything of Tim's is drawn on opening again; nothing of the page reachable or readable while covered (screen, keyboard, screen
// reader, tab title, toast, photo viewer, another dialog, full screen, print); everything back as it was after (typed text, a drawn signature, scroll, focus);
// fingerprint or face with a virtual reader; Lock now; two tabs sharing one time; Back; the browser's own question; vendors meeting none of it.
require('./portal-security-rig.js')(async (S, step) => {
  const { out, expect, wait, mk, PB, ON, pane, pin, pass, ls } = S;
  const nets = p => { const l = []; p.on('request', r => l.push(r.url() + ' ' + (r.postData() || ''))); return l; };

  // ── 1. first set-up: offered as the portal opens, over a page that is already covered ──
  await step('1 set-up', async () => {
    const ctx = await mk(), p = await ctx.newPage(), sent = nets(p); await S.signIn(p, { offer: true, also: { watchLeaks: '1' } }); await p.goto(PB); await S.until(p, () => document.querySelector('#pHome'));
    out.offer = await S.text(p, '#lkPane'); expect((await pane(p)) === 'first' && /Lock this device/.test(out.offer) && /no lock for this visit/.test(out.offer), '1: offered, and Not now says what it means: ' + out.offer);
    expect(!(await S.side(p)), '1: no sideways scroll at 390');
    out.small = await p.$$eval('#lkCover button', l => l.filter(x => x.getBoundingClientRect().height < 44 || x.getBoundingClientRect().width < 44).map(x => x.textContent)); expect(!out.small.length, '1: every button at least 44 px: ' + out.small);
    await pin(p, '482615'); await wait(p, 200); expect((await pane(p)) === 'again', '1: asked to type it again'); await pin(p, '482616'); await wait(p, 200);
    expect((await pane(p)) === 'first' && /weren't the same/.test(await S.text(p, '#lkCover .lk-msg')), '1: two different ones: start again');
    await p.keyboard.type('482615'); await wait(p, 200); await p.keyboard.type('48261'); await p.keyboard.press('Backspace'); await p.keyboard.type('15');   // a keyboard works too, and Delete
    expect(await S.until(p, () => !document.querySelector('#lkCover')), '1: set, and the page is there'); expect(/now locks/.test(await S.text(p, '#toast')), '1: said: ' + await S.text(p, '#toast'));
    const all = await p.evaluate(() => JSON.stringify(Object.assign({}, localStorage)) + JSON.stringify(Object.assign({}, sessionStorage))); const k = JSON.parse(await ls(p, 'mreLock'));
    expect(!/482615/.test(all) && !sent.some(x => /482615/.test(x)), '1: the PIN is nowhere on the device as typed, and never sent'); expect(k.iter >= 600000 && k.hash.length === 44 && k.salt.length === 24, '1: a salted, slow hash: ' + k.iter);
    expect(!(await p.evaluate(() => window.__leaks.length && localStorage.getItem('mreLock') == null)), '1: nothing drawn before the offer'); await ctx.close();
    // Not now: no lock this visit, and it is not asked again in it
    const c2 = await mk(), q = await c2.newPage(); await S.signIn(q, { offer: true }); await q.goto(PB); await S.until(q, () => document.querySelector('#lkCover')); await q.click('#lkCover [data-lk="later"]'); await wait(q, 300);
    expect(!(await pane(q)) && /No lock on this device for this visit/.test(await S.text(q, '#toast')), '1: Not now: said, and the page opens'); await pass(q, 30); expect(!(await pane(q)), '1: no lock: nothing covers');
    await S.set(q, { shift: '0' }); await q.reload(); await wait(q, 900); expect(!(await pane(q)), '1: not asked again in this visit');
    const q2 = await c2.newPage(); await q2.goto(PB); await wait(q2, 900); expect(!(await pane(q2)), '1: nor in another tab of it');
    await S.set(q, { shift: '45' }); const q3 = await c2.newPage(); await q3.goto(PB); await wait(q3, 900); expect((await pane(q3)) === 'first', '1: a later visit is asked'); await c2.close();
  });

  // ── 2. twenty minutes, never sooner; what is covered, and what comes back ──
  await step('2 cover', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await S.lockSet(p, { ms: 1000 }); await p.click('#pNav a[data-plink="prospecting"]'); await wait(p, 700); await p.click('a[data-plink="leads/new"]'); await S.until(p, () => document.querySelector('#ldNotes')); await wait(p, 900);
    await p.fill('#ldNotes', 'Half typed sample'); await p.evaluate(() => { const n = document.querySelector('#ldNotes'); n.focus(); n.setSelectionRange(4, 4); window.__keys = 0; ['keydown', 'click', 'pointerdown', 'wheel', 'input', 'focusin'].forEach(t => document.addEventListener(t, () => { window.__keys++; }, true));
      // things that sit above a page: a dialog of the page's own, the photo viewer's kind of layer, a toast
      const d = document.createElement('dialog'); d.id = 'tDlg'; d.textContent = 'Vera Sample in a dialog'; document.body.appendChild(d); d.showModal(); const l = document.createElement('div'); l.id = 'tTop'; l.style.cssText = 'position:fixed;inset:0;z-index:2147483647;background:red'; l.textContent = 'Vera Sample on top'; document.body.appendChild(l);
      const t = document.querySelector('#toast'); t.textContent = 'Vera Sample saved'; t.hidden = false; document.title = 'Vera Sample file'; document.querySelector('#ldNotes').focus(); d.querySelector('x'); });
    const was = await p.evaluate(() => ({ el: document.activeElement.id || document.activeElement.tagName, y: scrollY, url: location.href }));
    await p.mouse.click(5, 5); await wait(p, 1200); const at0 = +(await ls(p, 'mreLockAt'));
    await p.evaluate(a => { localStorage.setItem('shift', String((a + 20 * 60000 - 1500 - new Date().getTime()) / 60000)); window.dispatchEvent(new Event('focus')); }, at0); expect(!(await pane(p)), '2: not before 20 minutes');
    await p.evaluate(a => { localStorage.setItem('shift', String((a + 20 * 60000 + 1600 - new Date().getTime()) / 60000)); }, at0); const nav0 = await p.evaluate(() => performance.timeOrigin);
    expect(await S.until(p, () => document.querySelector('#lkCover'), null, 6000), '2: covered by itself within a few seconds of 20 minutes, with nothing touched');
    expect((await pane(p)) === 'pin' && (await p.title()) === 'Locked', '2: the PIN page, and the tab says Locked: ' + await p.title());
    out.points = await p.evaluate(() => { const c = document.querySelector('#lkCover'), bad = []; for (let x = 2; x < innerWidth; x += 24) for (let y = 2; y < innerHeight; y += 24) { const e = document.elementFromPoint(x, y); if (!e || !c.contains(e)) bad.push([x, y]); } return bad.length; }); expect(out.points === 0, '2: the cover is on top everywhere: ' + out.points);
    out.see = await p.evaluate(() => [...document.body.children].filter(e => e.id !== 'lkCover' && getComputedStyle(e).opacity !== '0' && getComputedStyle(e).display !== 'none' && !/SCRIPT|STYLE/.test(e.tagName)).map(e => e.id || e.tagName)); expect(!out.see.length, '2: and nothing underneath is drawn: ' + out.see);
    const ax = await (await ctx.newCDPSession(p)).send('Accessibility.getFullAXTree'); out.ax = ax.nodes.filter(n => !n.ignored).map(n => n.name && n.name.value).filter(x => x && /Sample|lead|Home/i.test(x)); expect(!out.ax.length, '2: a screen reader finds none of the page: ' + out.ax);
    await p.evaluate(() => { document.title = 'Vera Sample file, changed'; document.querySelector('#toast').hidden = false; }); await wait(p, 100); expect((await p.title()) === 'Locked', '2: the page underneath can\'t put its title back');
    // keys: Tab stays in the cover, Escape does nothing, and nothing typed reaches the page
    const k0 = await p.evaluate(() => window.__keys); const seen = new Set(); for (let i = 0; i < 20; i++) { await p.keyboard.press('Tab'); seen.add(await p.evaluate(() => { const a = document.activeElement, c = document.querySelector('#lkCover'); return a === document.body || a === document.documentElement ? 'browser' : c.contains(a) ? 'cover' : 'PAGE ' + a.id; })); }
    expect(![...seen].some(x => /PAGE/.test(x)), '2: Tab never reaches the page: ' + [...seen]); for (const k of ['Escape', 'Escape', 'Escape', 'a', 'PageDown', 'End', 'Enter']) await p.keyboard.press(k); await p.mouse.click(200, 30); await p.mouse.wheel(0, 500).catch(() => null);
    expect((await pane(p)) && (await p.evaluate(() => window.__keys)) === k0, '2: Escape doesn\'t close it, and the page hears nothing: ' + await p.evaluate(k => window.__keys - k, k0));
    await p.evaluate(() => document.querySelector('#lkCover').close()); await wait(p, 100); expect(!!(await pane(p)), '2: closed by anything else, it goes back up');
    await p.emulateMedia({ media: 'print' }); out.print = await p.evaluate(() => [...document.body.children].filter(e => e.id !== 'lkCover' && getComputedStyle(e).display !== 'none' && !/SCRIPT|STYLE/.test(e.tagName)).map(e => e.id || e.tagName)); expect(!out.print.length, '2: a print shows none of it: ' + out.print);
    const pdf = await p.pdf().catch(() => null); out.pdfPages = pdf ? (pdf.toString('latin1').match(/\/Type \/Page\b/g) || []).length : 'n/a'; await p.emulateMedia({ media: null });
    await p.evaluate(() => { document.querySelector('#tDlg').close(); document.querySelector('#tDlg').remove(); document.querySelector('#tTop').remove(); });
    // Back: he stays where he is
    await p.evaluate(() => history.back()); await wait(p, 500); expect((await pane(p)) && (await p.evaluate(() => location.href)) === was.url, '2: Back while covered goes nowhere');
    for (let i = 0; i < 6; i++) await p.click('#lkCover [data-lk="del"]'); await pin(p, '482615'); expect(await S.until(p, () => !document.querySelector('#lkCover')), '2: the PIN opens it');
    out.back = await p.evaluate(() => ({ v: document.querySelector('#ldNotes').value, t: document.title, y: scrollY, url: location.href, on: document.documentElement.className, same: performance.timeOrigin }));
    expect(out.back.v === 'Half typed sample' && out.back.t === 'Vera Sample file, changed' && out.back.y === was.y && out.back.url === was.url && out.back.same === nav0 && !/lk-/.test(out.back.on), '2: the page is as it was, not loaded again: ' + JSON.stringify(out.back)); await ctx.close();
  });

  // ── 3. focus and scroll come back; a signature drawn and not saved is still there; the first touch after a sleep covers and does nothing else ──
  await step('3 kept', async () => {
    const ctx = await mk({ h: 520 }), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB + 'properties/P1/forms/F2'); await wait(p, 900); await S.lockSet(p, { ms: 1500 });
    await p.locator('#fSigA').scrollIntoViewIfNeeded(); const bx = await p.locator('#fSigA').boundingBox(); await p.mouse.move(bx.x + 20, bx.y + 30); await p.mouse.down(); await p.mouse.move(bx.x + 120, bx.y + 60, { steps: 6 }); await p.mouse.up();
    const ink = () => p.evaluate(() => { const c = document.querySelector('#fSigA'); return c.toDataURL().length + ':' + c.toDataURL().slice(-60) + !!document.querySelector('#main .sig-wrap .unsaved'); }); const i0 = await ink(), y0 = await p.evaluate(() => scrollY); expect(/true$/.test(i0) && y0 > 0, '3: a signature is drawn, scrolled down: ' + y0);
    await S.set(p, { shift: '25' }); await p.evaluate(() => { window.__hit = 0; document.addEventListener('click', () => { window.__hit++; }); }); await p.mouse.click(200, 400); await wait(p, 600); expect((await p.$$eval('#lkCover .lk-dots i.on', l => l.length)) === 0, '3: that touch presses no key of the cover either');
    expect((await pane(p)) === 'pin' && (await p.evaluate(() => window.__hit)) === 0, '3: the first touch after 25 minutes covers, and presses nothing'); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover'));
    expect((await ink()) === i0 && (await p.evaluate(() => scrollY)) === y0, '3: the signature and the place on the page are as they were');
    // focus, and where the cursor was
    await p.goto(PB + 'leads/new'); await wait(p, 900); await p.fill('#ldNotes', 'Sample words'); await p.evaluate(() => { const n = document.querySelector('#ldNotes'); n.focus(); n.setSelectionRange(3, 3); }); await pass(p, 21); expect(!!(await pane(p)), '3: covered'); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover')); await p.keyboard.type('X');
    expect((await p.inputValue('#ldNotes')) === 'SamXple words', '3: focus and cursor back where they were: ' + await p.inputValue('#ldNotes')); await ctx.close();
  });

  // ── 4. opened again later: covered before anything of Tim's is drawn; with no signal too ──
  await step('4 opening', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await S.lockSet(p); expect(!(await pane(p)), '4: just used: no cover on a reload');
    await S.set(p, { shift: '21', watchLeaks: '1' }); await p.goto(PB + 'properties/P1'); expect(await S.until(p, () => /Sample Hill/.test(document.querySelector('#main').textContent)), '4: the page loads underneath');
    out.leaks = await p.evaluate(() => window.__leaks); expect((await pane(p)) === 'pin' && !out.leaks.length, '4: covered before a frame of it was drawn: ' + JSON.stringify(out.leaks.slice(0, 2)));
    await S.set(p, { fakeOffline: '1', mockOffline: '1' }); await p.goto(PB); await S.until(p, () => document.querySelector('#pHome')); out.leaksOff = await p.evaluate(() => window.__leaks);
    expect((await pane(p)) === 'pin' && !out.leaksOff.length && !!(await p.$('#offBar')), '4: opened with no signal: covered first there too: ' + JSON.stringify(out.leaksOff.slice(0, 2)));
    await S.set(p, { watchLeaks: null }); await p.click('#lkCover [data-lk="forgot"]'); await p.click('#lkCover [data-lk="forgotgo"]'); expect(/needs signal/.test(await S.text(p, '#lkCover .lk-msg')), '4: a forgotten PIN with no signal: says it needs signal'); await pin(p, '482615'); expect(await S.until(p, () => !document.querySelector('#lkCover')), '4: the PIN opens it with no signal');
    // a stored time that can't be right (ahead of the clock), or none at all, is covered
    for (const v of [String(Date.now() + 9e8), null, 'x']) { await p.goto('about:blank'); const z = await ctx.newPage(); await z.goto(S.PK + '/robots.txt'); await S.set(z, { mreLockAt: v }); await z.close(); await p.goto(PB); await wait(p, 700); expect((await pane(p)) === 'pin', '4: a time of ' + v + ' is not believed'); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover')); }
    // the phone puts the page away: what it keeps a picture of is blank, and on waking late it is covered at once
    await p.evaluate(() => { window.__vis = 'hidden'; Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => window.__vis }); document.dispatchEvent(new Event('visibilitychange')); }); expect(await p.evaluate(() => getComputedStyle(document.querySelector('#main').closest('body > *')).opacity === '0'), '4: put away: nothing left on the picture');
    await p.evaluate(() => { window.__vis = 'visible'; document.dispatchEvent(new Event('visibilitychange')); }); expect(await p.evaluate(() => !document.documentElement.classList.contains('lk-veil')) && !(await pane(p)), '4: back soon: straight in');
    await p.evaluate(() => { window.__vis = 'hidden'; document.dispatchEvent(new Event('visibilitychange')); localStorage.setItem('shift', '60'); window.__vis = 'visible'; document.dispatchEvent(new Event('visibilitychange')); }); expect((await pane(p)) === 'pin', '4: back late: covered at once'); await ctx.close();
  });

  // ── 5. fingerprint or face, with a virtual reader ──
  await step('5 fingerprint', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p, { offer: true }); await p.goto(PB); const f = await S.finger(ctx, p); await S.until(p, () => document.querySelector('#lkCover'));
    await pin(p, '482615'); await wait(p, 200); await pin(p, '482615'); expect(await S.until(p, () => (document.querySelector('#lkPane') || { dataset: {} }).dataset.pane === 'bio'), '5: offered once the PIN is set');
    await p.click('#lkCover [data-lk="bioyes"]'); expect(await S.until(p, () => !document.querySelector('#lkCover')), '5: set up'); const c = await f.creds(); expect(c.length === 1 && c[0].rpId === 'packages.dunnerstunner.co.nz', '5: one key, for this address: ' + JSON.stringify(c.map(x => x.rpId)));
    await pass(p, 21); expect((await pane(p)) === 'lock' && /Unlock with fingerprint or face.*Use my PIN/.test(await S.text(p, '#lkPane')), '5: the cover as drawn'); await p.click('#lkCover [data-lk="bio"]'); expect(await S.until(p, () => !document.querySelector('#lkCover')), '5: it opens the lock');
    await f.verified(false); await pass(p, 21); await p.click('#lkCover [data-lk="bio"]'); await S.until(p, () => /didn't open it/.test(document.querySelector('#lkCover').textContent)); expect((await pane(p)) === 'lock' && (await ls(p, 'mreLockFails')) == null, '5: a finger that isn\'t his: still locked, not counted as a PIN try');
    await p.click('#lkCover [data-lk="pin"]'); await pin(p, '482615'); expect(await S.until(p, () => !document.querySelector('#lkCover')), '5: the PIN still opens it');
    // an answer that isn't signed by this device's own key opens nothing
    await f.verified(true); await p.evaluate(async () => { const s = JSON.parse(localStorage.getItem('mreLock')); const k = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']); s.cred.key = window.MRELOCK.core.b64(await crypto.subtle.exportKey('spki', k.publicKey)); localStorage.setItem('mreLock', JSON.stringify(s)); });
    await pass(p, 21); await p.click('#lkCover [data-lk="bio"]'); await wait(p, 700); expect((await pane(p)) === 'lock', '5: a key that doesn\'t match opens nothing');
    // a prompt that never answers: the PIN stays open to him, by button and by typing, and what he typed underneath is still there
    await p.click('#lkCover [data-lk="pin"]'); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover')); await p.goto(PB + 'leads/new'); await S.until(p, () => document.querySelector('#ldNotes')); await wait(p, 500); await p.fill('#ldNotes', 'Half typed sample');
    await p.evaluate(() => { window.__asked = 0; window.__ended = 0; navigator.credentials.get = o => new Promise(() => { window.__asked++; o.signal.addEventListener('abort', () => { window.__ended++; }); }); });
    await pass(p, 21); await p.click('#lkCover [data-lk="bio"]'); await wait(p, 200); expect(!(await p.isDisabled('#lkCover [data-lk="pin"]')) && (await p.isDisabled('#lkCover [data-lk="bio"]')), '5: while the device asks, "Use my PIN" stays open'); await p.click('#lkCover [data-lk="pin"]'); expect((await pane(p)) === 'pin', '5: and works');
    await p.click('#lkCover [data-lk="bio"]'); await wait(p, 200); await pin(p, '482615'); expect(await S.until(p, () => !document.querySelector('#lkCover')) && (await p.inputValue('#ldNotes')) === 'Half typed sample', '5: a prompt that never answers: the PIN opens it, nothing lost'); expect((await p.evaluate(() => [window.__asked, window.__ended].join())) === '2,2', '5: and the prompt is ended each time'); await ctx.close();
  });

  // ── 5b. pressed by a screen reader or by voice (a click with no touch before it), and a phone that misses the event saying the page is back ──
  await step('5b clicks alone, and the blank screen', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await S.lockSet(p); await S.set(p, { shift: '25' }); await p.mouse.click(200, 400); await S.until(p, () => document.querySelector('#lkCover')); await wait(p, 900);
    await p.evaluate(() => { for (const n of '482615') document.querySelector(`#lkCover [data-lk-n="${n}"]`).click(); }); expect(await S.until(p, () => !document.querySelector('#lkCover')), '5b: clicks alone press the keys');
    const blank = () => p.evaluate(() => document.documentElement.classList.contains('lk-veil')), away = () => p.evaluate(() => { let v = 'hidden'; Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => v }); document.dispatchEvent(new Event('visibilitychange')); v = 'visible'; });
    await away(); expect(await blank(), '5b: put away: blank'); await p.evaluate(() => window.dispatchEvent(new Event('pageshow'))); expect(!(await blank()), '5b: back, though the usual event never came'); await away(); await p.mouse.click(5, 300); expect(!(await blank()), '5b: or at a touch'); await ctx.close();
  });

  // ── 5c. hands already busy when the cover comes up: a long touch, a key held down or typing under way press nothing on it; and nothing is pressed while a PIN is checked ──
  await step('5c busy hands', async () => {
    const dots = p => p.evaluate(() => document.querySelectorAll('#lkCover .lk-dots i.on').length);
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await S.lockSet(p); await pass(p, 21); const k = await p.locator('#lkCover [data-lk-n="5"]').boundingBox(); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover'));
    const c = await ctx.newCDPSession(p); for (const held of [60, 950]) { await S.set(p, { shift: String(held) }); await c.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: k.x + 30, y: k.y + 30 }] }); await wait(p, held); await c.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await wait(p, 300); expect((await pane(p)) === 'pin' && (await dots(p)) === 0, '5c: a touch held ' + held + ' ms where a key comes up presses nothing: ' + await dots(p)); await wait(p, 700); await pin(p, '482615'); expect(await S.until(p, () => !document.querySelector('#lkCover')), '5c: and the PIN then opens it'); }
    await pass(p, 21); await p.evaluate(async () => { for (const n of '482615') document.querySelector(`#lkCover [data-lk-n="${n}"]`).click(); await new Promise(r => setTimeout(r, 65)); const b = document.querySelector('#lkCover [data-lk="forgot"]'); if (b) b.click(); }); expect(await S.until(p, () => !document.querySelector('#lkCover')), '5c: Forgotten tapped while the PIN is checked: the PIN\'s answer comes first'); await ctx.close();
    const c2 = await mk({ w: 1200 }), q = await c2.newPage(); await S.signIn(q); await q.goto(PB); await wait(q, 900); await S.lockSet(q); await q.goto(PB + 'leads/new'); await S.until(q, () => document.querySelector('#ldNotes')); await wait(q, 400); await q.click('#ldNotes'); await S.set(q, { shift: '25' }); await q.keyboard.type('call the sample on 0210001111 thanks', { delay: 110 }); await wait(q, 900); expect((await pane(q)) === 'pin' && (await dots(q)) === 0 && (await ls(q, 'mreLockFails')) == null, '5c: a phone number being typed as it covers is not a try at the PIN'); await q.keyboard.down('5'); for (let i = 0; i < 8; i++) { await q.keyboard.down('5'); await wait(q, 40); } await q.keyboard.up('5'); expect((await dots(q)) === 1, '5c: a key held down counts once: ' + await dots(q)); await q.keyboard.press('Backspace'); await q.keyboard.type('482615', { delay: 60 }); expect(await S.until(q, () => !document.querySelector('#lkCover')), '5c: the PIN typed on the keyboard opens it');
    // and it never swallows a PIN given quickly: a mouse move brings the cover up and he types at once; a tap does, and quick taps follow
    await q.mouse.move(300, 300); await S.pass(q, 0); await S.set(q, { shift: '60' }); await q.mouse.move(320, 330); await S.until(q, () => document.querySelector('#lkCover')); await wait(q, 250); await q.keyboard.type('482615', { delay: 110 }); expect(await S.until(q, () => !document.querySelector('#lkCover')), '5c: typed straight after a mouse move'); await c2.close();
    const c3 = await mk(), r = await c3.newPage(); await S.signIn(r); await r.goto(PB); await wait(r, 900); await S.lockSet(r); await S.set(r, { shift: '25' }); await r.touchscreen.tap(200, 300); await S.until(r, () => document.querySelector('#lkCover')); await wait(r, 450); for (const n of '482615') { const b = await r.locator(`#lkCover [data-lk-n="${n}"]`).boundingBox(); await r.touchscreen.tap(b.x + 30, b.y + 30); await wait(r, 90); } expect(await S.until(r, () => !document.querySelector('#lkCover')), '5c: quick taps straight after the one that brought it up: ' + await dots(r)); await c3.close();
  });

  // ── 6. settings/security, before and after; Lock now; two tabs; the browser's own question; signing out ──
  await step('6 settings', async () => {
    const ctx = await mk(); await ctx.addInitScript(() => { const c = window.confirm; window.confirm = m => /25 minutes/.test(m) ? (localStorage.setItem('shift', String((+localStorage.getItem('shift') || 0) + 25)), true) : c.call(window, m); });   // a question he answers Yes to 25 minutes later
    const p = await ctx.newPage(); await S.signIn(p); await p.goto(PB); await wait(p, 900); await p.click('#acctBtn'); await p.click('#acctMenu a[data-plink="settings/security"]'); await S.until(p, () => document.querySelector('#secPage')); expect((await p.evaluate(() => location.pathname)) === '/portal/settings/security' && (await p.getAttribute('#pUp', 'href')) === '/portal/', '6: linked from Home, its own address, up to Home');
    const f = await S.finger(ctx, p); await p.click('#secSet'); await pin(p, '482615'); await wait(p, 200); await pin(p, '482615'); await S.until(p, () => document.querySelector('[data-lk="biono"]')); await p.click('[data-lk="biono"]'); await S.until(p, () => document.querySelector('#secPin'));
    expect(/PIN ?Set/.test(await S.text(p, '#secLock')) && !!(await p.$('#secBioOn')), '6: set: PIN, and fingerprint can be added'); await p.click('#secBioOn'); expect(await S.until(p, () => document.querySelector('#secBioOff')) && (await f.creds()).length === 1, '6: added'); await p.click('#secBioOff'); expect(await S.until(p, () => document.querySelector('#secBioOn')), '6: and removed');
    expect(!(await S.side(p)), '6: no sideways scroll'); out.short = await p.$$eval('#secPage .btn', l => l.filter(x => x.getBoundingClientRect().height < 44).map(x => x.textContent)); expect(!out.short.length, '6: 44 px targets: ' + out.short);
    // change the PIN: the one he has first
    await p.click('#secPin'); await pin(p, '000000'); await S.until(p, () => /isn't it/.test(document.querySelector('#lkCover').textContent)); await pin(p, '482615'); await S.until(p, () => (document.querySelector('#lkPane') || { dataset: {} }).dataset.pane === 'fresh'); await pin(p, '739104'); await wait(p, 200); await pin(p, '739104'); expect(await S.until(p, () => !document.querySelector('#lkCover')) && /PIN is changed/.test(await S.text(p, '#toast')), '6: the PIN is changed');
    // two tabs of this address: a touch in one keeps both open; Lock now covers both; one unlock opens both
    const q = await ctx.newPage(); await q.goto(PB); await wait(q, 900); await pass(p, 15); await q.bringToFront(); await q.mouse.click(5, 5); await wait(q, 200); await pass(p, 15); expect(!(await pane(p)) && !(await pane(q)), '6: 30 minutes on, but one tab was touched 15 minutes ago: neither covers');
    await p.bringToFront(); await p.click('#secNow'); await wait(p, 300); expect((await pane(p)) === 'pin' && (await pane(q)) === 'pin', '6: Lock now covers every tab'); await pass(p, 1); expect(!!(await pane(p)), '6: and stays'); await pin(p, '482615'); await S.until(p, () => /isn't it/.test(document.querySelector('#lkCover').textContent)); await pin(p, '739104'); await S.until(p, () => !document.querySelector('#lkCover')); await wait(q, 300); expect(!(await pane(p)) && !(await pane(q)), '6: the new PIN opens both, the old one doesn\'t');
    // the browser's own question, answered after 20 minutes: No, and covered
    const a = await p.evaluate(() => confirm('Delete this sample? (25 minutes)')); expect(a === false && !!(await pane(p)), '6: a question left open for 25 minutes: the answer counts as No, and the page is covered'); await pin(p, '739104'); await S.until(p, () => !document.querySelector('#lkCover'));
    expect((await p.evaluate(() => confirm('Quick one?'))) === true, '6: an answer in good time counts');
    // his own Sign out takes the lock off this device
    await p.click('#acctBtn'); await p.click('#acctOut'); await S.until(p, () => document.querySelector('#loginEmail')); await wait(p, 300); out.left = await p.evaluate(() => Object.keys(localStorage).filter(k => /^mreLock/.test(k))); expect(!out.left.length, '6: Sign out removes the lock\'s settings: ' + out.left); await ctx.close();
  });

  // ── 7. packages: the same for Tim; vendors have none of it: no cover, no styles, no listeners, no extra call ──
  await step('7 packages', async () => {
    const ctx = await mk(), p = await ctx.newPage(); await S.signIn(p, { offer: true }); await p.goto(ON); await S.until(p, () => document.querySelector('#lkCover')); expect((await pane(p)) === 'first', '7: offered on packages too'); await pin(p, '482615'); await wait(p, 200); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover')); expect(!!(await p.$('#homeSec')), '7: his home there, with the way to its settings'); await p.click('#homeSec'); await S.until(p, () => document.querySelector('#secPin'));
    await pass(p, 21); expect((await pane(p)) === 'pin', '7: covers there'); await p.evaluate(() => { location.hash = '#how-we-sell'; }); await wait(p, 300); expect((await pane(p)) === 'pin' && !/how-we-sell/.test(p.url()), '7: an address change goes nowhere'); await pin(p, '482615'); await S.until(p, () => !document.querySelector('#lkCover')); await ctx.close();
    const c2 = await mk(), v = await c2.newPage(); await v.addInitScript(() => { window.__on = []; const f = window.addEventListener; window.addEventListener = function (t) { window.__on.push(t); return f.apply(this, arguments); }; });
    await S.signIn(v, { vendor: S.VENDOR, offer: true, also: { mockRpcLog: '1' } }); await v.goto(ON); await wait(v, 1500); out.vendorCalls = JSON.parse(await ls(v, 'mockRpcCalls') || '[]'); out.vendorAuth = await ls(v, 'mockAuthLog');
    expect(!(await v.$('#lkCover')) && !(await v.$('#lkCss')) && !(await v.evaluate(() => window.__on.some(t => /pointermove|touchmove|wheel/.test(t)))), '7: a vendor: no cover, no styles, no listening to every touch'); expect(out.vendorCalls.filter(x => x === 'is_agent').length === 1 && out.vendorAuth == null, '7: a vendor: one is_agent as before, and no call to the sign-in server: ' + JSON.stringify(out.vendorCalls) + out.vendorAuth);
    await S.set(v, { shift: '300' }); await v.evaluate(() => window.dispatchEvent(new Event('focus'))); await wait(v, 200); expect(!(await v.$('#lkCover')), '7: a vendor is never covered'); await c2.close();
  });
});
