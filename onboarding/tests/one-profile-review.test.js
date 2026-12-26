// 105 and 106, what the independent review found: Call, Text and Email never offered to someone who said no; an old goal of an archived person still opens;
// something saved in a goal keeps what is half typed elsewhere on the page; a video still going when the page changes is never lost.
// The invented world is tiles-help's: Ana (C1) sells R1 (L1) and buys (L2), C6 buys (L7), L10 is Dev's (C4) goal on the file R8.
const { chromium } = require('playwright'); const { open, seed, PB, pic } = require('./tiles-help.js');
const errs = [], out = { errs }, ok = (c, m) => { if (!c) errs.push(m); };
const world = () => { const s = seed(), m = (id, contact_id, kind, value) => ({ id, contact_id, kind, value, value_norm: value.replace(/\s/g, ''), is_primary: true, source: 'tim', created_at: s.leads[0].created_at });
  s.crm_contact_methods = [m('M1', 'C1', 'mobile', '021 555 0101'), m('M2', 'C1', 'email', 'ana@example.com'), m('M3', 'C2', 'mobile', '021 555 0102'), m('M4', 'C2', 'email', 'ben@example.com')]; return s; };
(async () => {
  const b = await chromium.launch();
  for (const [width, scheme] of [[390, 'light'], [1280, 'dark']]) {
    const T = await open(b, { width, scheme, errs, seed: world }), p = T.p, S = `${width}: `, at = () => new URL(p.url()).pathname.replace(/^.*?\/portal\//, '');
    const edit = (fn, a) => p.evaluate(([f, x]) => { const d = JSON.parse(localStorage.getItem('mockdb')); (0, eval)('(' + f + ')')(d, x); localStorage.setItem('mockdb', JSON.stringify(d)); }, [String(fn), a]);
    const reach = async c => { await T.go('people/' + c, 1300); return (await T.all('#pfReach a')).join(); };
    try {
      // ── the quick buttons ──
      ok(await reach('C1') === 'Call,Text,Email', S + 'all three for someone who has said nothing: ' + await reach('C1'));
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').marketing_consent = 'opted_out'; }); ok(await reach('C1') === 'Call,Text', S + 'no to emails: no Email');
      await edit(d => { d.text_log = [{ id: 'TX1', to_norm: '+64215550101', status: 'note', purpose: 'stop', created_at: new Date().toISOString() }]; }); ok(await reach('C1') === 'Call', S + 'a number that asked the texts to stop: no Text');
      ok(await reach('C2') === 'Call,Text,Email', S + 'and nobody else changes');
      await edit(d => { d.outreach_stops = [{ id: 'OS1', contact_id: 'C2', lifted_at: null }]; }); ok(await reach('C2') === '', S + 'a letter answered "do not contact": none of them');
      await edit(d => { d.outreach_stops[0].lifted_at = new Date().toISOString(); }); ok(await reach('C2') === 'Call,Text,Email', S + 'lifted: back');
      await edit(d => { d.crm_contacts.find(x => x.id === 'C2').status = 'do_not_contact'; }); ok(await reach('C2') === '', S + 'marked do not contact: none of them'); await edit(d => { d.crm_contacts.find(x => x.id === 'C2').status = 'active'; });
      await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_person_reach')); ok(await reach('C2') === '' && await T.has('[data-pf-name]'), S + 'not known: none of them, and the page still opens'); await p.evaluate(() => localStorage.removeItem('mockFailRpc'));

      // ── a goal whose person is archived ──
      await edit(d => { const t = new Date().toISOString(); d.crm_contacts.find(x => x.id === 'C6').archived_at = t; d.leads.filter(l => l.id === 'L7').forEach(l => { l.status = 'closed'; l.closed_reason = 'no_reply'; l.closed_at = t; }); });
      await T.go('leads/L7', 1400); ok(await T.has('#ldAlone #ldPage') && /Closed/.test(await T.txt('#ldAlone')), S + 'a buyer\'s goal by itself: ' + at() + ' ' + (await T.txt('#main')).slice(0, 80)); ok(!(await T.side()), S + 'no sideways scroll');
      await edit(d => { const t = new Date().toISOString(); d.crm_contacts.filter(x => ['C2', 'C5'].includes(x.id)).forEach(x => { x.archived_at = t; }); d.leads.filter(l => l.id === 'L6').forEach(l => { l.status = 'closed'; l.closed_reason = 'no_reply'; l.closed_at = t; }); });
      await T.go('leads/L6', 1400); ok(/^properties\/R5/.test(at()) && await T.has('[data-pf-name]'), S + 'a seller\'s goal on its home: ' + at());

      // ── half typed elsewhere on the page ──
      const half = async () => p.evaluate(() => { const x = [...document.querySelectorAll('#main textarea, #main input')].find(e => !e.closest('#ldPage') && !e.hasAttribute('data-nodirty') && (e.tagName === 'TEXTAREA' || e.type === 'text') && !e.value); if (!x) return ''; x.value = 'half typed words'; x.dataset.half = '1'; x.dispatchEvent(new Event('input', { bubbles: true })); return x.id || x.name || 'a box'; });
      const kept = () => p.$eval('[data-half]', e => e.value).catch(() => 'gone');
      for (const [page, goal] of [['people/C1/goals/L1', 'L1'], ['leads/L10', 'L10']]) {
        await T.go(page, 1500); const box = await half(); ok(box, S + page + ': nothing to type in'); await p.$eval('#ldStepT', e => { for (let d = e.closest('details'); d; d = d.parentElement.closest('details')) d.open = true; e.value = 'Drop in a card'; });
        await p.$eval('#ldStepSave', e => e.click()); await T.wait(1300);
        ok(await kept() === 'half typed words', `${S}${page}: ${box} is kept: ${await kept()}`); ok(/Drop in a card/.test(await T.txt('#ldPage')) && await p.locator('#ldPage').count() === 1, S + page + ': and the goal shows its new step');
        const line = await T.txt(`[data-goal="${goal}"] > summary`); ok(goal === 'L10' || /Drop in a card/.test(line), S + page + ': and on its line: ' + line);
        await p.$eval('[data-half]', e => { e.value = ''; }); await p.$eval('#ldStepT', e => { e.value = 'Ring in the morning'; }); await p.$eval('#ldStepSave', e => e.click()); await T.wait(1500); ok(!(await T.has('[data-half]')) && /Ring in the morning/.test(await T.txt('#ldPage')), S + page + ': nothing half typed: the whole page is drawn again');
      }

      // ── a video still going when the page is drawn again, and when he goes to another ──
      await T.go('properties/R3', 1500);
      const clip = Buffer.from(await p.evaluate(async () => { const c = document.createElement('canvas'); c.width = 320; c.height = 180; const g = c.getContext('2d'), r = new MediaRecorder(c.captureStream(20), { mimeType: 'video/webm' }), parts = []; r.ondataavailable = e => parts.push(e.data); let n = 0; const t = setInterval(() => { g.fillStyle = n++ % 2 ? '#5A7F9C' : '#9C7F5A'; g.fillRect(0, 0, 320, 180); }, 50);
        r.start(); await new Promise(x => setTimeout(x, 700)); await new Promise(x => { r.onstop = x; r.stop(); }); clearInterval(t); return [...new Uint8Array(await new Blob(parts).arrayBuffer())]; }));
      const send = async (page, n) => { await T.go(page, 1500); await p.click('[data-pf-pictures]'); await T.wait(800); await p.evaluate(() => localStorage.setItem('mockUploadDelay', '1500')); await p.setInputFiles('#pfPicAdd', { name: `clip${n}.webm`, mimeType: 'video/webm', buffer: Buffer.concat([clip, Buffer.alloc(n)]) }); await T.wait(700); };
      const got = async own => (await T.db()).property_documents.filter(x => Object.keys(own).every(k => x[k] === own[k]) && x.video_path).length, header = a => T.rpc('agent_profile_pics', Object.assign({ p_contact: null, p_property: null }, a)).then(r => r.data.header || {});
      await send('people/C1', 1); await p.$eval('#pfConnect', e => e.click()); await p.waitForSelector('#pfUndo'); await T.wait(5500);
      ok(await got({ contact_id: 'C1' }) === 1, S + 'drawn again: the video is filed'); ok(!!(await header({ p_contact: 'C1' })).video, S + 'and picked: ' + JSON.stringify(await header({ p_contact: 'C1' }))); await p.waitForSelector('[data-pf-bg] video', { timeout: 5000 }).catch(() => errs.push(S + 'and shows on the page he is on'));
      await send('properties/R3', 2); await p.evaluate(() => { const a = document.createElement('a'); a.href = 'https://packages.dunnerstunner.co.nz/portal/people'; a.dataset.link = 'people'; document.body.appendChild(a); }); await p.evaluate(() => { history.pushState(null, '', '/portal/people'); dispatchEvent(new PopStateEvent('popstate')); }); await T.wait(6000);
      ok(at() === 'people', S + 'on another page: ' + at()); ok(await got({ property_id: 'R3' }) === 1 && !!(await header({ p_property: 'R3' })).video, S + 'gone to another page: the video is filed and picked');
      // it didn't go, and he has moved on: he is told
      await send('properties/R2', 3); await p.evaluate(() => { localStorage.setItem('mockFailRpc', 'agent_photo_video'); history.pushState(null, '', '/portal/people'); dispatchEvent(new PopStateEvent('popstate')); });
      await p.waitForFunction(() => /didn't send\. Its still picture is filed/.test(document.body.textContent), null, { timeout: 8000 }).catch(() => errs.push(S + 'moved on, and not told that the video didn\'t send')); await p.evaluate(() => { localStorage.removeItem('mockFailRpc'); localStorage.removeItem('mockUploadDelay'); });
    } catch (e) { errs.push(S + String(e.message || e).split('\n').slice(0, 3).join(' ') + ' ' + ((e.stack || '').match(/review\.test\.js:\d+/) || [''])[0]); }
    await T.ctx.close();
  }
  await b.close(); console.log(JSON.stringify(out, null, 1));
})();
