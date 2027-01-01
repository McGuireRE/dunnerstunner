// List a home (migration 122; Tim, 30 December 2026: "I need to get things going straight away"): the whole way through with one owner at the table, from Home to both
// signatures, at 390 px light and dark and at 360 px. 17 taps or fewer. Nothing that is legally theirs is ever filled in for them, and what is signed and kept is what the
// full pages keep. The other ways through are quick-listing-paths.test.js. Invented people, homes and figures only. Set SHOTS_DIR to write pictures.
const K = require('./quick-kit.js'), { P } = K;
(async () => {
  const errs = [], b = await K.chromium.launch(), out = {};
  for (const o of [{ scheme: 'light', width: 390 }, { scheme: 'dark', width: 390 }, { scheme: 'light', width: 360 }]) {
    const Q = await K.quick(b, errs, o), { p, k, expect } = Q, tag = `${o.scheme}_${o.width}`;
    try {
      await Q.begin(); await k.go(''); expect((await k.text('#phList')) === 'List a home', 'the button on Home: ' + await k.text('#phList')); await Q.look('home');
      await Q.list(); let D = await k.db(), ag = D.agreements.find(x => x.address === P.NEW), av = D.appraisal_views[0], pr = D.properties.find(x => x.address === P.NEW);
      expect(ag && pr && av && ag.property_id === pr.id && av.property_id === pr.id && av.setup.basic === true && ag.config.quick.appraisal === av.id, 'one home, its agreement and its appraisal');
      expect(ag.status === 'draft' && ag.config.appr === 'pending' && ag.config.mktMode === 'later' && ag.config.aml === 'Manual' && ag.config.approach === 'invited' && ag.config.aboveType === 'whole' && ag.config.pct === '1.11' && ag.config.min === '7777', 'what it starts with: ' + JSON.stringify(ag.config));
      expect(!Object.keys(ag.answers).some(x => /titleOk|^work|^wt|^meth|^def|guide|acks/.test(x)) && !Object.keys(ag.legal || {}).length, 'nothing of theirs is answered: ' + JSON.stringify(ag.answers));
      expect(!(await p.locator('[name=qaSaw]:checked').count()) && !(await p.inputValue('#qaLow')) && !(await p.inputValue('#qaHigh')), 'no range suggested, and how he saw it isn\'t chosen');
      expect((await k.text('#qaN')) === 'Backed by 3 recent sales' && (await p.$$eval('[data-qas]:checked', l => l.map(x => x.dataset.qas))).join() === 'S1,S2,S3' && await p.locator('[data-qas]').count() === 8, 'the best three of eight: ' + await k.text('#qaList'));
      expect(!/22 Trial|Other Street|Section Road/.test(await k.text('#qaList')), 'never the home itself, another suburb, or a section'); await p.waitForFunction(() => !document.querySelector('#qaFacts').hidden); expect(/^540 m² of land\. Rating valuation \$590,000\. Looked up$/i.test(await k.text('#qaFacts')), 'what the council holds: ' + await k.text('#qaFacts'));
      await Q.look('1 basic');
      // each thing that is needed is asked for, and nothing goes until it is there
      if (tag === 'light_390') { await p.click('#qaGive'); await k.wait(200); expect(/Add your range/.test(await Q.errText()), 'the range first: ' + await Q.errText()); await Q.range(); await p.click('#qaGive'); await k.wait(200); expect(/how you inspected it/.test(await Q.errText()), 'then how he saw it: ' + await Q.errText()); expect(!(await k.db()).appraisal_snapshots.length, 'nothing went');
        await p.click('#qaMail summary'); const m = await p.inputValue('#qaBody'); expect(/^Hello Alex,/.test(m) && !/\{\{|page two/.test(m.replace(/\{\{link\}\}|\{\{appraisal link\}\}/gi, '')), 'the email he can change: ' + m.slice(0, 200)); }
      else await Q.range();
      await Q.choose('[name="qaSaw"][value="person"]'); await Q.tap('#qaGive'); await p.waitForSelector('#qaOn'); expect((await k.text('#qaGiven')) === 'Given to Alex by email', 'given: ' + await k.text('#qaGiven')); await Q.look('2 given');
      D = await k.db(); ag = D.agreements.find(x => x.id === ag.id); const sn = D.appraisal_snapshots[0], six = new Date(Date.now() + 42 * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
      expect(D.appraisal_snapshots.length === 1 && sn.content.valid_until === six && sn.recipients.map(x => x.email).join() === 'alex@example.com', 'sent once, for six weeks, to the owner: ' + JSON.stringify([sn.content.valid_until, sn.recipients]));
      expect(/Inspected in person\./.test(JSON.stringify(sn.content)) && !/"closer"/.test(JSON.stringify(sn.content)) && (sn.content.comps || []).length === 3, 'what they were sent: ' + JSON.stringify(Object.keys(sn.content)));
      expect(ag.config.appr === 'done' && ag.config.ask === '630000' && ag.config.askBasis === 'median' && /^https:\/\/\S+$/.test(ag.config.apprUrl), 'the agreement knows it: ' + JSON.stringify([ag.config.appr, ag.config.ask, ag.config.apprUrl]));
      await Q.tap('#qaOn'); await Q.at(/\/table$/); await p.waitForSelector('#qkPage [data-qkrow="fee"]'); await k.wait(300);
      const fee = await k.text('[data-qkrow="fee"]'); expect(/1\.11% of the sale price/.test(fee) && /never less than \$7,777/.test(fee) && /At \$630,000: \$7,777 plus GST/.test(fee), 'his fee, in its own words: ' + fee);
      expect(/LIM \$425, administration fee \$575/.test(await k.text('[data-qkrow="costs"]')) && /Agree later/.test(await k.text('[data-qkrow="mkt"]')) && /None/.test(await k.text('[data-qkrow="prior"]')) && /They contacted you about an appraisal and selling/.test(await k.text('[data-qkrow="how"]')) && /Given/.test(await k.text('[data-qkrow="appr"]')) && /Curtains/i.test(await k.text('[data-qkrow="stays"]')), 'the rows');
      expect(!(await p.locator('[data-an="titleOk"]:checked, .qk-qs input:checked').count()), 'who owns it and the four questions are theirs to answer'); await Q.look('3 table');
      if (tag === 'light_390') { const next = async re => { await p.click('#next'); await k.wait(400); const t = await k.text('#main .err'); expect(re.test(t) && !/page \d/.test(t) && /table$/.test(await k.where()), 'stopped in words that fit: ' + t); };
        await next(/Tick who owns it/); await p.click('.choice:has([data-an="titleOk"])'); await next(/all four questions/); for (const q of ['work', 'wt', 'meth', 'def']) await p.click(`label:has(> [data-an="${q}"][value="${q === 'wt' ? 'yes' : 'no'}"])`); await next(/details for anything answered Yes/); expect(await p.locator('[data-an="wtDetail"]').isVisible(), 'a Yes opens its box'); await p.click('label:has(> [data-an="wt"][value="no"])'); Q.taps += 5; }
      else await Q.table();
      await Q.tap('#next'); await Q.at(/\/sign$/); await p.waitForSelector('#qsGuide');
      expect(!(await p.locator('#main input:checked:not([type=hidden])').count()), 'nothing on the signing page is ticked for them: ' + await p.$$eval('#main input:checked', l => l.map(x => x.id || x.name || JSON.stringify(x.dataset)).join())); expect(await p.locator('[data-tmulti="guide"]').count() === 8 && await p.locator('[data-tmulti="acks"]').count() === 11 && await p.locator('#qsList').isVisible(), 'eight parts, and the eleven things on show'); await Q.look('4 sign');
      expect((await p.$eval('canvas[id^="pad_"]', c => { const s = getComputedStyle(c), w = getComputedStyle(c.parentElement); return [s.backgroundColor, w.backgroundColor].join(); })).includes('rgb(255, 255, 255)'), 'the pad is white');
      if (tag === 'light_390') { await Q.sign('canvas[id^="pad_"]'); await p.click('[data-signnow]'); await k.wait(700); expect(!(await k.db()).signatures.length, 'a signature alone isn\'t enough: ' + await Q.errText()); await p.click('#qsParts summary'); await p.click('label:has(> [data-tmulti="guide"]) >> nth=0'); await k.wait(200); expect((await k.text('#tGuideCount')) === '1 of 8' && !(await p.isChecked('#qsGuide')), 'one by itself is counted: ' + await k.text('#tGuideCount')); await p.click('#qsParts summary'); }
      await Q.tap('label:has(#qsGuide)'); expect((await k.text('#tGuideCount')) === '8 of 8', 'all eight'); await Q.tap('label:has(#qsAcks)'); await Q.tap('label:has([name="tLegal"][value="waive"])');
      if (tag !== 'light_390') await Q.sign('canvas[id^="pad_"]'); if (tag === 'dark_390') { await p.click('[data-signnow]'); await k.wait(700); expect(!(await k.db()).signatures.length, 'not without the photo ID tick: ' + await Q.errText()); }
      await Q.tap('label:has([data-idok])'); await Q.look('5 ready'); await Q.tap('[data-signnow]'); await p.waitForSelector('#qkMine canvas', { timeout: 15000 }); await k.wait(400); expect(/Alex Rbtest Sample signed/.test(await k.text('#qkPage')), 'the owner has signed'); await Q.look('6 mine');
      D = await k.db(); ag = D.agreements.find(x => x.id === ag.id); const sg = D.signatures.filter(x => x.agreement_id === ag.id); expect(ag.status === 'signed' && sg.length === 1 && (ag.answers.guide || []).length === 8 && (ag.answers.acks || []).length === 11 && /nz_driver_licence/.test(JSON.stringify(sg[0])), 'what was signed is kept whole: ' + JSON.stringify([ag.status, sg.length, Object.keys(sg[0] || {})]));
      await Q.sign('#qkMine canvas'); await Q.tap('#doCounter'); await p.waitForFunction(() => /You signed/.test(document.querySelector('#main').textContent), null, { timeout: 15000 }); await Q.look('7 done');
      D = await k.db(); ag = D.agreements.find(x => x.id === ag.id); expect(ag.status === 'countersigned' && ag.countersigned_at && D.signatures.filter(x => x.agreement_id === ag.id).length === 2, 'both signatures: ' + ag.status);
      expect(Q.taps <= 17, `${Q.taps} taps from Home to both signatures`); out[tag] = Q.taps; expect((await k.text('#main .toolbar')).includes('Open the agreement'), 'what is next'); expect(D.agreements.filter(x => x.address === P.NEW).length === 1 && D.appraisal_views.length === 1 && D.properties.filter(x => x.address === P.NEW).length === 1, 'one of each');
      // the countersign event is the one the agreement's own page writes
      expect(D.agreement_events.some(e => e.agreement_id === ag.id && /countersign/.test(e.kind)), 'recorded: ' + D.agreement_events.map(e => e.kind).join());
    } catch (e) { errs.push(tag + ' stopped: ' + String(e.stack || e).slice(0, 700) + ' | ' + await k.where().catch(() => '') + ' | ' + (await k.text('#main').catch(() => '')).slice(0, 300)); if (process.env.SHOTS_DIR) await p.screenshot({ path: process.env.SHOTS_DIR + '/stop.png' }).catch(() => 0); }
    await k.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ taps: out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
