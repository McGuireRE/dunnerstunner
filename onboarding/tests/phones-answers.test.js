// Sent to their phones from the appointment with something only they can say still to come (who owns it, or the property questions): they start at the page that asks, not
// past it, so nobody signs without answering. With everything answered they start where they did before. Invented data only.
const K = require('./quick-kit.js'), { P } = K, sellers = require('fs').readFileSync(require('path').join(__dirname, '..', 'index.html'), 'utf8');
(async () => {
  const errs = [], b = await K.chromium.launch(), out = {};
  const run = async (name, o) => { const mine = [], Q = await K.quick(b, mine, { tag: name + ' ' }), { p, k, expect } = Q, pick = v => p.click(`label:has(> input${v})`);
    try {
      await Q.begin(); await k.go(`properties/${P.FILE}/agreement/new`, 2000); await p.locator('#tPeople [data-pk="legal_name"]').first().waitFor(); await pick('[data-c="appr"][value="pending"]'); if (o.owns) await pick('[data-an="titleOk"]'); for (const q of o.says || []) await pick(`[data-an="${q}"][value="no"]`); if (o.two) { await p.click('#tAddP'); await p.fill('#tPeople [data-i="1"] [data-pk=legal_name]', 'Pat Rbtest Sample'); await p.fill('#tPeople [data-i="1"] [data-pk=email]', 'pat@example.com'); } await p.click('#next');
      if (await p.locator('#t_vNotice').count() === 0) await p.waitForSelector('#t_vNotice', { timeout: 9000 }); await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'whole'); await p.fill('#t_pct', '1.11'); await pick('[data-c="mktMode"][value="later"]'); await p.click('#next'); await p.waitForSelector('[data-signnow]', { timeout: 9000 });
      await p.click('[data-tickall="guide"]'); await p.click('[data-tickall="acks"]'); if (o.lawyer) { await pick('[name="tLegal"][value="send"]'); await p.fill('#tLawN', 'Rb Lawyer'); await p.fill('#tLawE', 'lawyer@example.com'); await p.click('#tLawGo'); } else { await pick('[name="tLegal"][value="waive"]');
        if (o.two) { await p.selectOption('[data-idtype]', 'passport'); await p.locator('label:has([data-idok])').first().click(); await Q.sign('canvas[id^="pad_"]'); await p.locator('[data-signnow]').first().click(); await p.waitForFunction(() => document.querySelectorAll('[data-signnow]').length === 1, null, { timeout: 15000 }); await k.wait(400); }
        await p.click('#tSendPhones'); } await k.wait(2500);
      const g = (await k.db()).agreements.find(x => x.property_id === P.FILE && x.status === (o.lawyer ? 'parked' : 'sent')); expect(g && (o.lawyer || o.two || +g.answers._step === o.step), `starts at ${g && g.answers._step}, not ${o.step}: ` + await Q.errText()); if (!g) return;
      await p.evaluate(who => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-sam', email: who } })), o.two ? 'pat@example.com' : 'sam@example.com'); await k.ctx.route('https://packages.dunnerstunner.co.nz/onboarding/', r => r.fulfill({ contentType: 'text/html', body: sellers })); await p.goto('https://packages.dunnerstunner.co.nz/onboarding/'); await k.wait(1500); if (o.lawyer) { expect(/Paused/.test(await k.text('#main h1')), 'paused: ' + await k.text('#main h1')); await p.click('#next'); await k.wait(400); } const h = await k.text('#main h1'); expect(o.sees.test(h), 'they see: ' + h);
      if (o.step < 3) { await p.click('#next'); await k.wait(400); expect(o.asks.test(await k.text('#main')) && !(await k.db()).signatures.length, 'and can\'t go past it: ' + (await k.text('#main .err'))); }
      if (o.two) { await p.click('#next'); await k.wait(400); await p.click('#next'); await k.wait(500); expect(/Review and sign/.test(await k.text('#main h1')), 'on to signing: ' + await k.text('#main h1')); await Q.sign('#sig0'); await p.click('#next'); await k.wait(3500); const D = await k.db(); expect(D.signatures.length === 2 && D.agreements.find(x => x.id === g.id).status === 'signed', 'the second one signs on their own phone: ' + D.signatures.length + ' ' + await Q.errText()); }
    } catch (e) { mine.push(name + ' stopped: ' + String(e.stack || e).slice(0, 500) + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300)); }
    out[name] = mine.length ? 'WRONG' : 'right'; errs.push(...mine); await k.ctx.close(); };
  const all = ['work', 'wt', 'meth', 'def'];
  await run('who owns it', { says: all, step: 1, sees: /About you/, asks: /confirm the ownership/ });
  await run('one question', { owns: true, says: all.slice(0, 3), step: 2, sees: /Your property/, asks: /answer each Yes or No/ });
  await run('back from their lawyer', { says: all, lawyer: true, step: 1, sees: /About you/, asks: /confirm the ownership/ });
  await run('back from their lawyer, one question', { owns: true, says: all.slice(1), lawyer: true, step: 2, sees: /Your property/, asks: /answer each Yes or No/ });
  await run('the second owner', { owns: true, says: all, two: true, step: 9, sees: /Before you sign/ });
  await run('everything', { owns: true, says: all, step: 9, sees: /./ });
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
