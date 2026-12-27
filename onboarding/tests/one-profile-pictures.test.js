// 105 and 106: Leads as a filter, Properties with its Leads chip and search, and the pictures: picking the circle and the header, moving one, a video
// in the header (still first, muted, looped, one Pause, sent again when it didn't go), the home they own when nothing is picked, calm motion, and a
// database without 106. The invented world is tiles-help's: Ana (C1) with D1 and D2, Ben (C2) on R5 whose photo is D5. The video is drawn here.
const { chromium } = require('playwright'); const { open, seed, PB } = require('./tiles-help.js');
const errs = [], out = {}, ok = (c, m) => { if (!c) errs.push(m); };
(async () => {
  const b = await chromium.launch();
  for (const [width, scheme] of [[390, 'light'], [390, 'dark'], [1280, 'light']]) {
    const T = await open(b, { width, scheme, errs, seed }), p = T.p, S = `${width} ${scheme}: `, at = () => new URL(p.url()).pathname.replace(/^.*?\/portal\//, '');
    const pics = a => T.rpc('agent_profile_pics', Object.assign({ p_contact: null, p_property: null }, a)).then(r => r && r.data ? r.data : r), head = sel => p.$eval('[data-pf-bg] ' + sel, e => e.getAttribute('src') || (e.querySelector('source') || {}).src || '').catch(() => '');
    try {
      // ── Leads is a filter: "I've connected" takes the person off it, and the page is the same page ──
      await T.go('leads', 1200); ok(await T.has('#ldRows [data-person="C6"]'), S + 'a buyer who is a lead is on Leads'); await T.go('people/C6', 1200); await p.click('#pfConnect'); await p.waitForSelector('#pfUndo'); ok(at().startsWith('people/C6'), S + 'connecting stays on their page');
      await T.go('leads', 1200); ok(!(await T.has('#ldRows [data-person="C6"]')), S + 'connected: off Leads'); await T.go('people', 1200); ok(await T.has('#pPeopleList [data-contact="C6"]'), S + 'and still in People');
      await T.go('people/C6', 1200); await p.evaluate(() => { document.querySelector('#ppAgain').open = true; }); await p.click('#ppAgainGo'); await p.waitForSelector('#pfConnect'); await T.go('leads', 1200); ok(await T.has('#ldRows [data-person="C6"]'), S + 'made a lead again: back on Leads');
      // connecting with an owner leaves the home on Leads, under its own name
      await T.go('people/C1/goals/L1', 1200); await p.click('#pfConnect'); await p.waitForSelector('#pfUndo'); await T.go('leads', 1200); ok(!(await T.has('#ldRows [data-person="C1"]')) && await T.has('#ldRows [data-lead="L1"]'), S + 'an owner connected with leaves; the home is still to chase');

      // ── Properties: the homes with a lead are here too, under their own chip, and any other is found by searching ──
      await T.go('properties', 1300); const kinds = () => p.$$eval('li[data-prop]', l => l.filter(x => !x.hidden && x.offsetParent).map(x => [x.dataset.prop, (x.querySelector('.lt-kind') || {}).textContent || '']));
      out.kinds = await kinds(); ok(out.kinds.some(x => x[0] === 'R3' && x[1] === 'Lead') && out.kinds.some(x => x[0] === 'P1' && x[1] !== 'Lead'), S + 'files and leads side by side: ' + JSON.stringify(out.kinds)); ok(!(await T.side()), S + 'Properties: no sideways scroll');
      await p.click('#main [data-filter="lead"]'); await T.wait(300); const only = await kinds(); ok(only.length && only.every(x => x[1] === 'Lead'), S + 'the Leads chip shows only those: ' + JSON.stringify(only));
      await p.click('#main [data-filter="all"]').catch(() => null); await p.fill('#pPropQ', 'sample road'); await T.wait(700); ok((await kinds()).map(x => x[0]).join() === 'R3', S + 'searching finds one: ' + JSON.stringify(await kinds())); await p.fill('#pPropQ', 'zzz'); await T.wait(700); ok(!(await kinds()).length && await p.isVisible('#pPropNone'), S + 'and says when nothing matches');

      // ── the pictures: chosen for him, then his pick, moved, none, and chosen for him again ──
      await T.go('people/C2', 1500); ok(/D5|R5/.test(JSON.stringify((await pics({ p_contact: 'C2' })).header)) && await T.has('[data-pf-head].has'), S + 'none picked: their home is across the top');
      await p.click('[data-pf-pictures]'); await T.wait(900); ok(/Showing their home, as you haven't picked one/.test(await T.txt('#pfPics')), S + 'and the picker says so'); ok(!(await T.side()), S + 'the picker: no sideways scroll'); await p.click('[data-pf-done]');
      await T.go('people/C1', 1500); ok((await pics({ p_contact: 'C1' })).circle.doc === 'D1' && await T.has('[data-pf-circle].has'), S + 'the newest photo of them is in the circle');
      await p.click('[data-pf-circle]'); await T.wait(900); ok(await p.getAttribute('[data-pf-slot="circle"]', 'aria-pressed') === 'true', S + 'a tap on the circle opens the picker on it'); await p.click('label:has(input[value="doc:D2"])'); await T.wait(800); ok((await pics({ p_contact: 'C1' })).circle.doc === 'D2' && /Saved/.test(await T.txt('#pfPicsSaid')), S + 'the older one picked');
      await T.go('people', 1300); ok((await p.$eval('#pPeopleList [data-contact="C1"] img.lt-img', e => e.dataset.doc).catch(() => '')) === 'D2', S + 'and it is on their tile');
      await T.go('people/C1', 1500); await p.click('[data-pf-circle]'); await T.wait(900); await p.click('[data-pf-none]'); await T.wait(700); ok(!(await T.has('[data-pf-circle].has')) && /AS/.test(await T.txt('[data-pf-circle]')), S + 'Show none: their initials'); await p.click('[data-pf-auto]'); await T.wait(700); ok(await T.has('[data-pf-circle].has'), S + 'Choose for me: a photo again');
      await p.click('[data-pf-slot="header"]'); await T.wait(300); await p.click('label:has(input[value="doc:D1"])'); await T.wait(800); await p.click('#pfMove > summary'); await p.$eval('[data-pf-look="zoom"]', e => { e.value = 2; e.dispatchEvent(new Event('input', { bubbles: true })); }); ok(/scale\(2\)/.test(await p.$eval('[data-pf-bg] img', e => e.getAttribute('style') || '')), S + 'moved as he drags');
      await p.click('#pfMoveSave'); await T.wait(800); ok((await pics({ p_contact: 'C1' })).header.zoom === 2 && (await pics({ p_contact: 'C1' })).header.doc === 'D1', S + 'and kept'); await p.click('[data-pf-done]');
      await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await T.ctx.setOffline(true); await p.click('[data-pf-pictures]'); await T.wait(300); await p.click('[data-pf-none]'); await T.wait(600); ok(/Not saved\. Check you have signal/.test(await T.txt('#pfPics')) && await T.has('[data-pf-head].has'), S + 'with no signal it says so and nothing changes'); await T.ctx.setOffline(false); await p.evaluate(() => localStorage.removeItem('mockOffline'));

      // ── a video across the top of a home ──
      await T.go('properties/R3', 1600);
      const clip = Buffer.from(await p.evaluate(async () => { const c = document.createElement('canvas'); c.width = 320; c.height = 180; const g = c.getContext('2d'), r = new MediaRecorder(c.captureStream(20), { mimeType: 'video/webm' }), parts = []; r.ondataavailable = e => parts.push(e.data); let n = 0; const t = setInterval(() => { g.fillStyle = n++ % 2 ? '#5A7F9C' : '#9C7F5A'; g.fillRect(0, 0, 320, 180); }, 50);
        r.start(); await new Promise(x => setTimeout(x, 900)); await new Promise(x => { r.onstop = x; r.stop(); }); clearInterval(t); return [...new Uint8Array(await new Blob(parts).arrayBuffer())]; }));
      const was = (await T.db()).property_documents.length, big = { name: 'long.txt', mimeType: 'text/plain', buffer: Buffer.from('x') };
      await p.click('[data-pf-pictures]'); await T.wait(900); await p.setInputFiles('#pfPicAdd', { name: 'front.webm', mimeType: 'video/webm', buffer: clip });
      await p.waitForSelector('[data-pf-bg] video', { timeout: 15000 }).catch(() => errs.push(S + 'the video never showed: ' )); await T.wait(700);
      const V = await p.evaluate(() => { const v = document.querySelector('[data-pf-bg] video'); return v && { muted: v.muted, loop: v.loop, inline: v.playsInline, n: document.querySelectorAll('[data-pf-bg] video').length, ring: document.querySelectorAll('[data-pf-circle] video').length, still: [...document.querySelectorAll('[data-pf-head] video')].every(x => x.muted && x.loop && x.playsInline), pause: !document.querySelector('[data-pf-pause]').hidden, words: document.querySelector('[data-pf-pause]').textContent, paused: v.paused }; });
      ok(V && V.muted && V.loop && V.inline && V.n === 1 && V.ring === 1 && V.still && V.pause && V.words === 'Pause', S + 'the video across the top and in the circle, muted, looped, in the page, with one Pause: ' + JSON.stringify(V));
      const d = (await T.db()).property_documents.slice(was); ok(d.length === 1 && d[0].kind === 'Photo' && d[0].property_id === 'R3' && !!d[0].video_path && !d[0].shared_at, S + 'filed once, as a photo of the home with its video beside it, not shared: ' + JSON.stringify(d.map(x => [x.kind, x.video_path])));
      await p.click('[data-pf-done]'); await p.click('[data-pf-pause]'); ok(await p.evaluate(() => [...document.querySelectorAll('[data-pf-head] video')].every(v => v.paused) && document.querySelector('[data-pf-pause]').textContent === 'Play'), S + 'Pause stops it'); ok(!(await T.side()), S + 'the video: no sideways scroll');
      for (const list of ['properties', 'leads']) { await T.go(list, 1300); ok(!(await T.has('video')), S + list + ' shows stills only'); }
      // asked for calm motion: the still, never the video
      await p.emulateMedia({ reducedMotion: 'reduce' }); await T.go('properties/R3', 1500); ok(!(await T.has('[data-pf-head] video')) && !!(await head('img')) && await p.isHidden('[data-pf-pause]'), S + 'calm motion: the still, with no Pause'); await p.emulateMedia({ reducedMotion: 'no-preference' });
      // the file is not one it can take
      await p.click('[data-pf-pictures]'); await T.wait(900); await p.setInputFiles('#pfPicAdd', Object.assign(big, { name: 'clip.avi', mimeType: 'video/x-msvideo' })); await T.wait(400); ok(/Videos must be MP4, WebM or MOV/.test(await T.txt('#pfPicWait')), S + 'a kind it can\'t take is said: ' + await T.txt('#pfPicWait'));
      // the still went, the video didn't: it says so, and Send again finishes it
      await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_photo_video'));
      const n2 = (await T.db()).property_documents.length; await p.setInputFiles('#pfPicAdd', { name: 'back.webm', mimeType: 'video/webm', buffer: Buffer.concat([clip, Buffer.from([0])]) }); await p.waitForSelector('[data-pf-again]', { timeout: 15000 }).catch(() => errs.push(S + 'no "Send the video again"')); await T.wait(500);
      ok(/The video didn't send\. Its still picture is filed\./.test(await T.txt('#pfPicWait')) && !(await T.has('[data-pf-head] video')), S + 'the video didn\'t go: the still shows, and it says so'); await p.evaluate(() => localStorage.removeItem('mockFailRpc'));
      await p.click('[data-pf-again]').catch(() => null); await p.waitForSelector('[data-pf-bg] video', { timeout: 10000 }).catch(() => errs.push(S + 'sent again, the video never showed')); ok((await T.db()).property_documents.length === n2 + 1, S + 'and it is still one photo');

      // ── a database without 106: the page, on its plain band, with nothing to pick ──
      await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_profile_pics')); await T.go('people/C1', 1400); ok((await T.txt('[data-pf-name]')) === 'Ana Sample' && await p.isHidden('[data-pf-pictures]') && !(await T.has('[data-pf-head].has')), S + 'without 106: the name on its plain band');
    } catch (e) { errs.push(S + String(e.message || e).split('\n').slice(0, 3).join(' ') + ' ' + ((e.stack || '').match(/pictures\.test\.js:\d+/) || [''])[0]); }
    await T.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1));
})();
