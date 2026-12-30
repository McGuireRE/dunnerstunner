// Sent to their phones from the appointment with something only they can say still to come (who owns it, or the property questions): they start at the page that asks, not
// past it, so nobody signs without answering. With everything answered they start where they did before. Invented data only.
const K = require('./quick-kit.js'), { P } = K, sellers = require('fs').readFileSync(require('path').join(__dirname, '..', 'index.html'), 'utf8');
(async () => {
  const errs = [], b = await K.chromium.launch(), out = {};
  const run = async (name, o) => { const mine = [], Q = await K.quick(b, mine, { tag: name + ' ' }), { p, k, expect } = Q, pick = v => p.click(`label:has(> input${v})`);
    try {
      await Q.begin(); await k.go(`properties/${P.FILE}/agreement/new`, 2000); await p.locator('#tPeople [data-pk="legal_name"]').first().waitFor(); await pick('[data-c="appr"][value="pending"]'); if (o.owns) await pick('[data-an="titleOk"]'); for (const q of o.says || []) await pick(`[data-an="${q}"][value="no"]`); await p.click('#next');
      if (await p.locator('#t_vNotice').count() === 0) await p.waitForSelector('#t_vNotice', { timeout: 9000 }); await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'whole'); await p.fill('#t_pct', '1.11'); await pick('[data-c="mktMode"][value="later"]'); await p.click('#next'); await p.waitForSelector('[data-signnow]', { timeout: 9000 });
      await p.click('[data-tickall="guide"]'); await p.click('[data-tickall="acks"]'); await pick('[name="tLegal"][value="waive"]'); await p.click('#tSendPhones'); await k.wait(2500);
      const g = (await k.db()).agreements.find(x => x.property_id === P.FILE && x.status === 'sent'); expect(g && +g.answers._step === o.step, `starts at ${g && g.answers._step}, not ${o.step}: ` + await Q.errText()); if (!g) return;
      await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-sam', email: 'sam@example.com' } }))); await k.ctx.route('https://packages.dunnerstunner.co.nz/onboarding/', r => r.fulfill({ contentType: 'text/html', body: sellers })); await p.goto('https://packages.dunnerstunner.co.nz/onboarding/'); await k.wait(1500); const h = await k.text('#main h1'); expect(o.sees.test(h), 'they see: ' + h);
      if (o.step < 3) { await p.click('#next'); await k.wait(400); expect(o.asks.test(await k.text('#main')) && !(await k.db()).signatures.length, 'and can\'t go past it: ' + (await k.text('#main .err'))); }
    } catch (e) { mine.push(name + ' stopped: ' + String(e.stack || e).slice(0, 500) + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300)); }
    out[name] = mine.length ? 'WRONG' : 'right'; errs.push(...mine); await k.ctx.close(); };
  const all = ['work', 'wt', 'meth', 'def'];
  await run('who owns it', { says: all, step: 1, sees: /./, asks: /confirm the ownership/ });
  await run('one question', { owns: true, says: all.slice(0, 3), step: 2, sees: /Your property/, asks: /answer each Yes or No/ });
  await run('everything', { owns: true, says: all, step: 9, sees: /./ });
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
