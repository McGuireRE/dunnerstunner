// The five working days to cancel (Fair Trading Act 1986, ss 36L and 36M), when the owners didn't ask Tim to talk about selling. Before this, what they read before signing
// still gave only the one day, and the front page never gave the five. Covers, for both answers to "How this listing came about": what Tim reads from and the reminder to say it
// out loud; the ticks that come off when the answer changes; what is signed; the same on the owners' own phones; the quick listing's Sign page; and the PDF. An agreement where
// they asked him reads exactly as it always did. Invented data only.
const K = require('./quick-kit.js'), { P } = K, fs = require('fs'), path = require('path'), { execFileSync } = require('child_process'), C = require('../src/cool-core.js'), sellers = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const ONE = /By law you can cancel by 5pm on the working day after you receive your copy/, FIVE = /By law you can cancel within 5 working days after you receive your copy, no questions asked/, RIGHT = /Your right to cancel\s*By law you can cancel this agreement within 5 working days after you receive your copy, for any reason\. Tell us in writing, in person or by phone/;
const TOLD = /I was told when this agreement ends, and that I can cancel within 5 working days after I get my copy/, PHONE = 'https://packages.dunnerstunner.co.nz/onboarding/';
(async () => {
  const errs = [], ok = (c, m) => { if (!c) errs.push(m); };
  // ── the rules ──
  const G = [['a', 'b', ['x', C.ONE, 'y']], ['c', 'd', ['z']]]; ok(C.guide(G, { approach: 'invited' }) === G && C.guide(G, {}) === G && C.guide(G, null) === G, 'asked, or not said: the guide itself');
  ok(JSON.stringify(C.guide(G, { approach: 'unsolicited' })) === JSON.stringify([['a', 'b', ['x', C.FIVE, 'y']], ['c', 'd', ['z']]]) && G[0][2][1] === C.ONE, 'not asked: one line changes, and the guide itself doesn\'t');
  ok(C.right({ approach: 'invited' }) === '' && C.told({}) === C.TOLD && C.TOLD === 'I was told when this agreement ends' || C.told({}) === 'I was told when this agreement ends', 'asked: no notice, and the same tick');
  ok(C.line('You can cancel by 5pm the next working day.', { approach: 'unsolicited' }) === C.FIVE && C.line('You can cancel by 5pm the next working day.', { approach: 'invited' }).includes('5pm') && C.line('It runs for 90 days.', { approach: 'unsolicited' }) === 'It runs for 90 days.', 'his own summaries');

  const b = await K.chromium.launch();
  const run = async (how, scheme) => {
    const five = how === 'unsolicited', mine = [], Q = await K.quick(b, mine, { tag: how + ' ', scheme }), { p, k, expect } = Q, pick = v => p.click(`label:has(> input${v})`), g = async () => (await k.db()).agreements.filter(x => x.property_id === P.FILE).slice(-1)[0];
    const words = async (w, guide, front) => { const gt = await p.evaluate(s => [...document.querySelectorAll(s)].map(e => e.textContent).join(' '), guide), ft = front && await k.text(front); expect((five ? FIVE : ONE).test(gt) && !(five ? ONE : FIVE).test(gt), w + ': the guide has the right period: ' + gt.slice(0, 200)); if (front) expect(RIGHT.test(ft.replace(/\s+/g, ' ')) === five, w + ': the front page: ' + ft.slice(0, 400)); };
    try {
      await Q.begin(); await k.go(`properties/${P.FILE}/agreement/new`, 1500); await p.locator('#tPeople [data-pk="legal_name"]').first().waitFor(); await pick('[data-c="appr"][value="pending"]'); expect(/How this listing came about.{0,4}The vendor contacted me about an appraisal and selling.*I approached them offering an appraisal\/assessment.*Choose this too if they only asked for an appraisal/.test((await k.text('#main')).replace(/\s+/g, ' ')), 'the two choices, in his words'); if (five) await Q.look('five days came about'); await pick(`[data-c="approach"][value="${how}"]`); await pick('[data-an="titleOk"]'); for (const q of ['work', 'wt', 'meth', 'def']) await pick(`[data-an="${q}"][value="no"]`);
      await p.click('#next'); await p.waitForSelector('#t_vNotice', { timeout: 15000 }); await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'whole'); await p.fill('#t_pct', '1.11'); await pick('[data-c="mktMode"][value="later"]'); await p.click('#next'); await p.waitForSelector('[data-signnow]', { timeout: 15000 });
      await words('signing together', '.tguide', '#tFrontDv'); expect(!!(await p.$('#tTell')) === five, 'the reminder to say it out loud, only then'); expect(TOLD.test(await k.text('#main')) === five, 'what they tick'); await Q.look('five days signing ' + how);
      await p.click('[data-tickall="guide"]'); await p.click('[data-tickall="acks"]'); await pick('[name="tLegal"][value="waive"]'); await k.wait(1500);
      // the other answer after all, and back again: what was ticked about cancelling is ticked again each time
      const id = (await g()).id; await k.go(`properties/${P.FILE}/agreement/${id}/edit/1`, 1500); await pick(`[data-c="approach"][value="${five ? 'invited' : 'unsolicited'}"]`); await k.wait(1500); { const a = (await g()).answers; expect(a.guide.length === 7 && !a.guide.includes('1') && a.acks.length === 10 && !a.acks.includes('5'), 'the answer changes, and those two ticks come off: ' + JSON.stringify([a.guide, a.acks])); }
      await pick(`[data-c="approach"][value="${how}"]`); await k.wait(1500); await k.go(`properties/${P.FILE}/agreement/${id}/edit/3`, 1500); await p.waitForSelector('[data-signnow]', { timeout: 15000 }); expect(await p.locator('[data-tmulti="guide"]:checked').count() === 7 && !(await p.isChecked('#tak5')), 'still off on the signing page'); await words('opened again', '.tguide', '#tFrontDv');
      await p.click('[data-tickall="guide"]'); await p.click('[data-tickall="acks"]'); if (await p.$('[name="tLegal"][value="waive"]')) await pick('[name="tLegal"][value="waive"]');
      if (!scheme) {   // on his device
        const c = p.locator('[data-signer]').filter({ has: p.locator('canvas') }).first(); await c.locator('[data-idtype]').selectOption('passport'); await c.locator('label:has([data-idok])').first().click(); await Q.sign('#' + await c.locator('canvas').getAttribute('id')); await c.locator('[data-signnow]').click(); await k.wait(3500);
        const s = (await k.db()).signatures; expect(s.length === 1 && (five ? s[0].snapshot.front_page.cancel === C.RIGHT : !('cancel' in s[0].snapshot.front_page)) && s[0].snapshot.config.approach === how, 'what is signed has it: ' + JSON.stringify(s.map(x => x.snapshot.front_page)) + await Q.errText());
      } else {   // on their own phone
        await p.click('#tSendPhones'); await k.wait(2000); await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-sam', email: 'sam@example.com' } }))); await k.ctx.route(PHONE, r => r.fulfill({ contentType: 'text/html', body: sellers })); await p.goto(PHONE); await p.waitForSelector('#main h1'); await k.wait(900);
        let guide = false, told = false; const h1 = () => k.text('#main h1'), on = async re => re.test(await h1()); expect(await on(/Review and sign/), 'their page opens: ' + await h1()); { const ft = (await k.text('#main')).replace(/\s+/g, ' '); expect(RIGHT.test(ft) === five, 'the front page on their own phone: ' + ft.slice(0, 900)); } await Q.look('five days phone sign ' + how);
        for (let i = 0; i < 5 && !(await p.$('.gcard')); i++) { await p.click('#back'); await k.wait(400); } for (let i = 0; i < 9 && !(await on(/Review and sign/)); i++) { if (await p.$('.gcard')) { guide = true; await words('their own phone', '.gcard'); await Q.look('five days phone guide ' + how); } if (TOLD.test(await k.text('#main'))) told = true; await p.click('#next'); await k.wait(400); }
        expect(guide && told === five, 'the guide and the tick on their phone: ' + [guide, told, await h1(), await Q.errText()]);
      }
    } catch (e) { mine.push('stopped: ' + String(e.stack || e).slice(0, 600) + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300) + ' | ' + await Q.errText().catch(() => '')); }
    errs.push(...mine.map(m => `${how} ${scheme || ''}: ${m}`)); await k.ctx.close();
  };
  await run('unsolicited'); await run('unsolicited', 'dark'); await run('invited'); await run('invited', 'dark'); await b.close();

  // ── the PDF ── one builder run: both answers, before and after this, and the office's address
  try {
    const root = path.join(__dirname, '..', '..'), out = path.join(__dirname, 'out'); fs.mkdirSync(out, { recursive: true });
    const was = path.join(root, 'fn', '.five_was.ts'); fs.writeFileSync(was, execFileSync('git', ['-C', root, 'show', '705f4989:fn/pdf.ts'], { encoding: 'utf8', maxBuffer: 1 << 26 }));
    const js = path.join(root, 'fn', '.five_run.ts'); fs.writeFileSync(js, `const N = await import('./pdf.ts'), W = await import('./.five_was.ts'), a = n => Deno.readFileSync('${root}/onboarding/assets/' + n);
      const base = h => ({ template: a('agreement-v3.15-26102026.pdf'), font: a('body.ttf'), bold: a('bold.ttf'), people: [{ id: 'P1', position: 1, legal_name: 'Robin Rbtest' }], sigs: [], sigImages: {}, variations: [], office: '1 Made Up Street, Rbvale', appendix: { set: N.APPENDIX_SET, reaGuide: null },
        ag: { id: 'A1', ref: 'RB-1', address: '7 Sample Street, Rbvale', status: 'draft', agreement_version: 'v3.15-26102026', config: { appr: 'pending', flat: '1', pct: '1', approach: h, method: '' }, answers: { capacity: 'Owners', acks: ['5'] }, legal: {} } });
      for (const [n, M, h] of [['five', N, 'unsolicited'], ['asked', N, 'invited'], ['unsaid', N, undefined], ['asked_was', W, 'invited'], ['unsaid_was', W, undefined]]) Deno.writeFileSync('${out}/five_' + n + '.pdf', await M.buildAgreementPdf(base(h)));`);
    try { execFileSync('deno', ['run', '-A', js], { encoding: 'utf8', timeout: 240000, stdio: ['ignore', 'pipe', 'pipe'] }); } finally { fs.rmSync(was, { force: true }); fs.rmSync(js, { force: true }); }
    const text = n => execFileSync('pdftotext', ['-layout', path.join(out, `five_${n}.pdf`), '-'], { encoding: 'utf8', maxBuffer: 1 << 26, stdio: ['ignore', 'pipe', 'ignore'] }).replace(/copy generated .*? · page/g, 'page'), flat = t => t.replace(/\s+/g, ' ');
    const t = text('five'), one = flat(t.split('\f')[0]); ok(/Your right to cancel By law you can cancel this agreement within 5 working days after you receive your copy, for any reason\./.test(one) && /applies whatever clause 2\.1 says\. McGuire Real Estate Limited, 1 Made Up Street, Rbvale\. Fair Trading Act 1986, section 36M/.test(one), 'on the PDF\'s front page: ' + one.slice(-500));
    ok(/Cooling-off: by law, you can cancel within 5 working days/.test(flat(t)) && !/Cooling-off: by law, you can also cancel by 5pm/.test(flat(t)) && TOLD.test(flat(t)), 'and in its guide and what they ticked');
    for (const n of ['asked', 'unsaid']) ok(text(n) === text(n + '_was'), `${n}: the PDF is word for word as it was`);
  } catch (e) { errs.push('the PDF check could not run: ' + String(e.stderr || e.message).slice(-900)); }
  console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exitCode = 1;
})();
