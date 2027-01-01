// An appraisal's set-up, and a template's, save as Tim types (113, AUTOSAVE-PLAN.md), at 390 px in light and dark, against the mock database.
// Made-up homes. The set-up itself: appraisal-setup.test.js.
const K = require('./diary-kit.js'), { ID } = K;
const errs = [];
(async () => {
  const b = await K.chromium.launch();
  await Promise.all(['light', 'dark'].map(async scheme => {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    const line = () => k.text('#pKeepLine'), val = s => p.inputValue(s), pick = (n, v) => p.click(n === 'apsPlan' ? `#apsPlan [data-pkg="${v}"]` : `label:has(input[name="${n}"][value="${v}"])`);
    const fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const s = K.seed(); await k.signIn(s); await k.go('', 800); const made = await k.rpc('agent_appraisal_create', { p_property: ID.P14, p_address: null, p_kind: 'standard' }), id = made.data.appraisal_id, at = `appraisals/${id}/setup`;
    const av = async () => (await k.db()).appraisal_views.find(x => x.id === id), type = async (sel, t) => { await p.click(sel); await p.keyboard.press('Control+End'); await p.keyboard.type(t); };
    // not complete yet: the set-up is kept all the same, and nothing is written from it
    await k.go(at, 2000); expect(await p.locator('#pKeepLine').isHidden() && !(await av()).setup.note, 'opening it changes nothing'); await type('#apsNote', ' Lovely light.'); await k.wait(2300);
    let r = await av(); expect(/Lovely light\.$/.test(r.setup.note || '') && !r.sections.length, 'kept, not written: ' + JSON.stringify([r.setup.note, r.sections.length])); expect(/^Saved \d+:\d\d[ap]m$/.test(await line()), 'the line: ' + await line());
    // a range goes once he leaves the box; half of one is kept, and said not to be used
    await p.fill('#apsLo0', '520000'); await p.click('#apsNote'); await k.wait(700); expect(/Not used yet: Each range needs a low and a high figure/.test(await k.text('#apsPage')) && !(await av()).fields.ranges, 'half a range: ' + await line());
    await p.fill('#apsHi0', '$575,000'); await p.click('#apsNote'); await k.wait(700); r = await av(); expect((r.fields.ranges || [])[0] && r.fields.ranges[0].low === 520000 && r.fields.ranges[0].high === 575000 && !/Not used yet/.test(await k.text('#apsPage')), 'the range: ' + JSON.stringify(r.fields.ranges));
    await pick('apsCamp', 'standard'); await pick('apsPlan', 'premium'); await k.wait(1500); r = await av(); expect(r.sections.length > 5 && r.setup.plan === 'premium', 'complete, so the appraisal is written: ' + r.sections.length + ' ' + await line());
    expect(r.sections.some(x => /Lovely light/.test(x.text || '')), 'with his words'); await p.locator('#apsLo0').scrollIntoViewIfNeeded(); await fine('the set-up'); await p.screenshot({ path: __dirname + '/out/keep_aps_' + scheme + '.png' });
    // words that can't go on an appraisal: kept in the box, never sent
    await type('#apsNote', ' My fee is fair.'); await k.wait(2300); expect(!/fee is fair/.test((await av()).setup.note) && /Not used yet/.test(await k.text('#apsPage')) && /Kept, not used yet/.test(await line()), 'a fee: ' + await line());
    await p.click(`#apsAfter [data-plink="appraisals/${id}"]`); await k.wait(2000); expect(/isn't in this appraisal yet/.test(await k.text('#apsKept')), 'and the appraisal says so'); await k.go(`appraisals/${id}/send`, 1500); expect(await p.locator('#apsKept').count() === 1, 'so does Send'); await k.go(at, 2000); expect(/fee is fair/.test(await val('#apsNote')), 'still in the box');
    // no signal, and the page closed: the words are there when he is back, and go once they can
    await p.fill('#apsNote', 'A new letter.'); await k.signal(false); await type('#apsNote', ' More.'); await k.wait(1900); expect(/No signal\. Kept on this phone/.test(await line()), 'no signal: ' + await line()); expect(!/More/.test((await av()).setup.note), 'not sent');
    await k.set({ fakeOffline: null, mockOffline: null, mockFailRpc: 'agent_appraisal_keep' }); await k.go(at, 2500); expect(await val('#apsNote') === 'A new letter. More.', 'drawn with his words: ' + await val('#apsNote')); expect(/Not saved|No signal/.test(await line()), 'refused: ' + await line());
    await k.set({ mockFailRpc: null }); await type('#apsNote', ' Done.'); await k.wait(2300); expect((await av()).setup.note === 'A new letter. More. Done.', 'then saved: ' + (await av()).setup.note);
    // a part moved, and undo
    await k.go(at, 2000); await p.click('#apsAddPrep'); await p.fill('#apsPrepWhat0', 'Paint the door'); await k.wait(2300); expect((await av()).setup.prep.length === 1 && (await av()).setup.prep[0].what === 'Paint the door', 'a recommendation'); await p.click('#apsKeep [data-kpundo]'); await k.wait(2500);
    expect(!((await av()).setup.prep || []).length && await p.locator('#apsPrepWhat0').count() === 0, 'undone, and off the page'); expect(/Put my changes back/.test(await k.text('#apsKeep')), 'put back is offered: ' + await k.text('#apsKeep')); await p.click('#apsKeep [data-kpundo]'); await k.wait(2500); expect((await av()).setup.prep.length === 1 && await val('#apsPrepWhat0') === 'Paint the door', 'and back');
    // two devices: another part of it changed there is kept; the same box is his choice
    await k.go(at, 2000); r = await av(); await k.rpc('agent_appraisal_keep', { p_id: id, p_seen: r.updated_at, p_setup: Object.assign({}, r.setup, { heard: { on: true }, preparedFor: 'Ari and Jo', note: 'From the laptop.' }), p_prepared_for: 'Ari and Jo' });
    await p.fill('#apsMethodText', 'A quiet launch.'); await k.wait(2300); r = await av(); expect(r.setup.methodText === 'A quiet launch.' && r.setup.preparedFor === 'Ari and Jo' && r.setup.heard && r.setup.note === 'From the laptop.', 'both kept: ' + JSON.stringify([r.setup.methodText, r.setup.preparedFor, r.setup.note]));
    await p.fill('#apsNote', 'From the phone.'); await k.wait(2300); expect((await av()).setup.note === 'From the laptop.' && /You also changed this/.test(await k.text('.kp-clash')) && /From the laptop/.test(await k.text('.kp-clash')), 'two letters: ' + await line()); await p.locator('.kp-clash').scrollIntoViewIfNeeded(); await fine('two versions'); await p.screenshot({ path: __dirname + '/out/keep_aps_two_' + scheme + '.png' });
    await p.click('.kp-clash [data-how="theirs"]'); await k.wait(2500); expect(await val('#apsNote') === 'From the laptop.' && await p.locator('.kp-clash').count() === 0, 'the other one: ' + await val('#apsNote'));
    // cut off, and Home
    await type('#apsNote', ' And'); await p.evaluate(() => { Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => 'hidden' }); document.dispatchEvent(new Event('visibilitychange')); }); await k.wait(700); await k.go('', 1500);
    expect(/Appraisal: 14 Example Street/.test(await k.text('#pKeep')), 'on Home: ' + await k.text('#pKeep')); await p.click('#pKeep .rowgo'); await k.wait(2500); expect(/You were part way through this at/.test(await k.text('[data-kpcut]')) && /And$/.test(await val('#apsNote')), 'back at it'); await p.click('[data-kpgo]'); expect(await p.evaluate(() => document.activeElement.id) === 'apsNote', 'Carry on'); await p.click('[data-kpfin]');
    // leaving straight after typing never asks, and the next page waits for his words
    k.asked.length = 0; await type('#apsNote', ' so on.'); await p.click(`#apsAfter [data-plink="appraisals/${id}"]`); await k.wait(2500); expect(!k.asked.length && /And so on\./.test(await k.text('#main')), 'the appraisal shows them: ' + k.asked.join());
    // its Sections page: Save stays there (it also moves the home's photos everywhere), and his words are kept on the device until then
    const sec = `appraisals/${id}/sections`; await k.go(sec, 2500); await p.fill('#absAdBody', 'To the sun.'); await p.click('#absHeardAdd'); await k.wait(300); await p.locator('#absLines textarea').last().fill('You want a quick move'); await k.wait(300); expect(/Kept on this phone until you save/.test(await line()), 'kept: ' + await line()); expect(!/To the sun/.test(JSON.stringify((await av()).setup)), 'not saved');
    await k.go('', 1500); expect(/Appraisal sections: 14 Example Street/.test(await k.text('#pKeep')), 'on Home: ' + await k.text('#pKeep')); await p.click('#pKeep .rowgo'); await k.wait(2800); expect(await val('#absAdBody') === 'To the sun.' && await p.locator('#absLines textarea').last().inputValue() === 'You want a quick move', 'still there'); await fine('Sections'); await p.screenshot({ path: __dirname + '/out/keep_sec_' + scheme + '.png' });
    await p.click('#absSave'); await k.wait(1500); expect(/To the sun/.test(JSON.stringify((await av()).setup)) && await p.locator('#pKeepLine').isHidden(), 'saved with his tap: ' + await line() + await k.text('#bn-absSave')); await k.go('', 1200); expect(await p.locator('#pKeep [data-kp]').count() === 0, 'and Home lets it go');
    // a template
    const t = (await k.db()).appraisal_templates[0], tp = async () => (await k.db()).appraisal_templates.find(x => x.id === t.id); await k.go('appraisals/templates/' + t.id, 2000); await p.fill('#aptName', ''); await k.wait(2300); expect((await tp()).name === t.name && /Not used yet: Give the template a name/.test(await k.text('#apsPage')), 'a blank name isn\'t used');
    await p.fill('#aptName', 'Hill homes'); await type('#apsNote', ' For the hills.'); await k.wait(2300); expect((await tp()).name === 'Hill homes' && /For the hills\.$/.test((await tp()).setup.note), 'a template saves: ' + (await tp()).name); await fine('a template');
    expect(!(await p.evaluate(() => Object.keys(localStorage).some(x => /^mre-keep:/.test(x) && Object.keys(JSON.parse(localStorage[x]).v).length))), 'nothing left waiting');
    await k.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
